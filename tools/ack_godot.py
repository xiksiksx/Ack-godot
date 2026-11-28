"""Shared helpers for the ACK Godot tools: project discovery, res:// mapping and a small parser for the
Godot 4 text formats (.tscn / .tres). Offline and read-only. Not a full parser: it reads section headers
([gd_scene], [ext_resource], [sub_resource], [node], [connection], [resource]) and `key = value` lines."""
import os
import re
import shutil
import subprocess
import sys

TEXT_EXT = (".tscn", ".tres", ".gd", ".gdshader", ".gdshaderinc", ".cfg", ".godot")
HEADER_RE = re.compile(r"^\[(\w+)(.*)\]\s*$")
ATTR_RE = re.compile(r'(\w+)=("(?:[^"\\]|\\.)*"|[^\s\]]+)')
EXT_REF_RE = re.compile(r'ExtResource\(\s*"?([^")\s]+)"?\s*\)')
SUB_REF_RE = re.compile(r'SubResource\(\s*"?([^")\s]+)"?\s*\)')
RES_PATH_RE = re.compile(r'res://[^"\'\s)\]]+')
UID_RE = re.compile(r'uid://[a-z0-9]+')


def tool_cmd(path, *args):
    """argv to run a kit script. Windows cannot exec a shebang script directly (WinError 193), so the
    interpreter from its shebang goes in front: python -> this Python, bash/sh -> bash on PATH."""
    if os.name != "nt":
        return [path, *args]
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            first = f.readline()
    except OSError:
        first = ""
    if first.startswith("#!") and "python" in first:
        return [sys.executable, path, *args]
    if first.startswith("#!") and ("bash" in first or first.rstrip().endswith("/sh")):
        return [shutil.which("bash") or "bash", path, *args]
    return [path, *args]


def git_top():
    r = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else os.getcwd()


def project_root(start=None):
    """Directory holding project.godot: git config ack.godotProject, the repo root, or one level below it."""
    top = start or git_top()
    r = subprocess.run(["git", "config", "--get", "ack.godotProject"], capture_output=True, text=True, cwd=top)
    cfg = r.stdout.strip()
    if cfg:
        p = cfg if os.path.isabs(cfg) else os.path.join(top, cfg)
        if os.path.isfile(os.path.join(p, "project.godot")):
            return os.path.realpath(p)
    if os.path.isfile(os.path.join(top, "project.godot")):
        return os.path.realpath(top)
    for d in sorted(os.listdir(top)):
        if not d.startswith(".") and os.path.isfile(os.path.join(top, d, "project.godot")):
            return os.path.realpath(os.path.join(top, d))
    return None


def to_res(path, root):
    """File path (absolute or relative to cwd) or res:// path -> res:// path."""
    if path.startswith(("res://", "uid://")):
        return path
    rel = os.path.relpath(os.path.realpath(path), root).replace(os.sep, "/")
    return "res://" + rel


def to_fs(res, root):
    return os.path.join(root, res[len("res://"):]) if res.startswith("res://") else res


def unquote(v):
    v = v.strip()
    if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
        return v[1:-1].replace('\\"', '"')
    return v


def iter_project_files(root, exts=TEXT_EXT, skip_addons=False):
    for d, dirs, files in os.walk(root):
        dirs[:] = sorted(x for x in dirs if not x.startswith(".") and not (skip_addons and d == root and x == "addons"))
        for f in sorted(files):
            if f.endswith(exts):
                yield os.path.join(d, f)


class Section:
    def __init__(self, kind, attrs, line):
        self.kind, self.attrs, self.line, self.props = kind, attrs, line, []  # props: (key, value, line)

    def get(self, key, default=None):
        return self.attrs.get(key, default)


def parse_text_resource(path):
    """List of Section for a .tscn/.tres file. Multi-line values are joined onto their key."""
    sections = []
    cur = None
    pending = None  # (key, [lines], start line, depth)
    with open(path, encoding="utf-8", errors="replace") as f:
        for n, raw in enumerate(f, 1):
            line = raw.rstrip("\n")
            if pending:
                pending[1].append(line)
                pending[3] += _depth(line)
                if pending[3] <= 0:
                    cur.props.append((pending[0], "\n".join(pending[1]), pending[2]))
                    pending = None
                continue
            m = HEADER_RE.match(line)
            if m and (cur is None or not line.startswith("[ ")):
                attrs = {k: unquote(v) for k, v in ATTR_RE.findall(m.group(2))}
                cur = Section(m.group(1), attrs, n)
                sections.append(cur)
                continue
            if cur is None or "=" not in line or line.startswith(";"):
                continue
            key, val = line.split("=", 1)
            key, val = key.strip(), val.strip()
            depth = _depth(val)
            if depth > 0:
                pending = [key, [val], n, depth]
            else:
                cur.props.append((key, val, n))
    if pending and cur is not None:
        cur.props.append((pending[0], "\n".join(pending[1]), pending[2]))
    return sections


def _depth(s):
    s = re.sub(r'"(?:[^"\\]|\\.)*"', "", s)
    return s.count("{") + s.count("[") + s.count("(") - s.count("}") - s.count("]") - s.count(")")


def uid_of(fs_path):
    """uid:// of a resource: header uid= in .tscn/.tres, else the <file>.uid sidecar, else uid= in <file>.import."""
    if fs_path.endswith((".tscn", ".tres")) and os.path.isfile(fs_path):
        with open(fs_path, encoding="utf-8", errors="replace") as f:
            m = HEADER_RE.match(f.readline().rstrip("\n"))
        if m:
            u = dict((k, unquote(v)) for k, v in ATTR_RE.findall(m.group(2))).get("uid")
            if u:
                return u
    for side in (fs_path + ".uid", fs_path + ".import"):
        if os.path.isfile(side):
            with open(side, encoding="utf-8", errors="replace") as f:
                m = UID_RE.search(f.read())
            if m:
                return m.group(0)
    return None


def uid_index(root):
    """uid:// -> res:// for every resource in the project that declares one."""
    idx = {}
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if not x.startswith(".")]
        for f in files:
            p = os.path.join(d, f)
            if f.endswith((".uid", ".import")):
                asset = p[: -len(".uid")] if f.endswith(".uid") else p[: -len(".import")]
            elif f.endswith((".tscn", ".tres")):
                asset = p
            else:
                continue
            u = uid_of(asset) if f.endswith((".tscn", ".tres")) else _uid_in(p)
            if u:
                idx.setdefault(u, to_res(asset, root))
    return idx


def _uid_in(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        m = UID_RE.search(f.read())
    return m.group(0) if m else None
