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


# --- ConfigFile text (project.godot, export_presets.cfg): round-trip editing -------------------------------------
CFG_HEADER_RE = re.compile(r"^\[([^\[\]\s]+)\]\s*$")


class Cfg:
    """Godot ConfigFile text kept line-exact: unchanged entries are written back byte for byte.
    preamble: raw lines before the first section; sections: list of [name, items], item = [key or None, raw text]
    (key None = blank line or comment). A multi-line value stays one item."""

    def __init__(self, text=""):
        self.preamble, self.sections = [], []
        cur, pending = self.preamble, None
        for line in text.splitlines():
            if pending is not None:
                pending[1] += "\n" + line
                pending[2] += _depth(line)
                if pending[2] <= 0:
                    cur.append(pending[:2])
                    pending = None
                continue
            m = CFG_HEADER_RE.match(line)
            if m:
                sec = [m.group(1), []]
                self.sections.append(sec)
                cur = sec[1]
                continue
            if cur is self.preamble or "=" not in line or line.lstrip().startswith(";"):
                cur.append([None, line])
                continue
            key = line.split("=", 1)[0].strip()
            d = _depth(line.split("=", 1)[1])
            if d > 0:
                pending = [key, line, d]
            else:
                cur.append([key, line])
        if pending is not None:
            cur.append(pending[:2])

    @classmethod
    def load(cls, path):
        with open(path, encoding="utf-8") as f:
            return cls(f.read())

    def text(self):
        out = list(self.preamble and [l for _, l in self.preamble])
        for name, items in self.sections:
            out.append("[%s]" % name)
            out.extend(raw for _, raw in items)
        return "\n".join(out).rstrip("\n") + "\n"

    def save(self, path):
        tmp = path + ".ack-tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            f.write(self.text())
        os.replace(tmp, path)

    def section(self, name, create=False):
        for sec in self.sections:
            if sec[0] == name:
                return sec[1]
        if not create:
            return None
        items = [[None, ""]]
        # Godot writes sections sorted by name; keep that order for new ones (preset.N sections stay appended).
        pos = len(self.sections)
        if not name.startswith("preset."):
            for i, sec in enumerate(self.sections):
                if not sec[0].startswith("preset.") and sec[0] > name:
                    pos = i
                    break
        if pos > 0 or self.preamble:
            prev = self.sections[pos - 1][1] if pos > 0 else self.preamble
            if not prev or prev[-1][1].strip():
                prev.append([None, ""])
        if pos < len(self.sections):
            items.append([None, ""])
        self.sections.insert(pos, [name, items])
        return items

    def get(self, section, key):
        """Raw value text (right of '=') or None."""
        for k, raw in self.section(section) or []:
            if k == key:
                return raw.split("=", 1)[1]
        return None

    def keys(self, section):
        return [k for k, _ in self.section(section) or [] if k is not None]

    def set(self, section, key, value):
        """Set key to raw value text; new keys go after the section's last entry."""
        items = self.section(section, create=True)
        line = "%s=%s" % (key, value)
        for it in items:
            if it[0] == key:
                it[1] = line
                return
        last = max([i for i, it in enumerate(items) if it[0] is not None] or [0])
        items.insert(last + 1, [key, line])

    def remove(self, section, key):
        items = self.section(section)
        if items is None:
            return False
        n = len(items)
        items[:] = [it for it in items if it[0] != key]
        if not any(it[0] for it in items):
            self.sections = [s for s in self.sections if s[0] != section]
        return len(items) != n

    def entries(self):
        """{(section, key): normalized value} for comparisons."""
        out = {}
        for name, items in self.sections:
            for k, raw in items:
                if k is not None:
                    out[(name, k)] = re.sub(r"\s+", " ", raw.split("=", 1)[1]).strip()
        for k, raw in self.preamble:
            if raw.strip() and not raw.lstrip().startswith(";") and "=" in raw:
                out[("", raw.split("=", 1)[0].strip())] = raw.split("=", 1)[1].strip()
        return out


def split_top(s, sep=","):
    """Split s at sep characters that are outside strings and brackets."""
    parts, depth, cur, i, n = [], 0, [], 0, len(s)
    while i < n:
        c = s[i]
        if c == '"':
            j = i + 1
            while j < n and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
            cur.append(s[i:j + 1])
            i = j + 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        if c == sep and depth == 0:
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(c)
        i += 1
    if "".join(cur).strip():
        parts.append("".join(cur))
    return parts


def quote(s):
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"')


def godot_bin():
    """Godot binary: $GODOT, git config ack.godot, then godot4 / godot on PATH."""
    import shutil
    r = subprocess.run(["git", "config", "--get", "ack.godot"], capture_output=True, text=True)
    for c in (os.environ.get("GODOT", ""), r.stdout.strip()):
        if c and (os.path.isfile(c) or shutil.which(c)):
            return shutil.which(c) or c
    for c in ("godot4", "godot", "godot-4", "Godot"):
        if shutil.which(c):
            return shutil.which(c)
    return None
