#!/usr/bin/env python3
"""Claude Code PreToolUse hook: agents must use .claude/ack/tools/ack-git instead of plain git, and must not
modify the guardrails (.claude/ack/, .claude/settings*.json, git hooks/config, the kit directory).

Also enforces the bootstrap gate for file edits. Best-effort guard against mistakes, not a sandbox
(obfuscated commands can bypass it).
"""
import os
import re
import shlex
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import ack_hook  # noqa: E402

PROTECTED = (".claude/ack/", ".claude/ack", ".claude/settings.json", ".claude/settings.local.json",
             ".githooks/", ".git/hooks", ".git/config", "ack-godot/")
GUARD_REASON = ("Guardrail files (.claude/ack/, .claude/settings*.json, git hooks and config, the kit directory) may not be "
                "modified by agents. Ask the user; do not try to work around this.")

# `git` as a command word or path ending in /git, but not ack-git, .git/, .gitignore, git-lfs
GIT_RE = re.compile(r"(?:(?<![\w.-])|(?<=/))git(?![\w.-])")

# Maintainer mode (kit repo only): kit files are editable except guardrails (paths relative to the kit).
MAINTAINER_PROTECTED = tuple(p for p in PROTECTED if p != "ack-godot/")
KIT_GUARDED = ("tools/", "hooks/", ".git/", ".githooks/", ".claude/ack/", ".claude/settings.json", ".claude/settings.local.json")


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, timeout=5)


def native_path(p):
    """On Windows, turn a Git Bash path (/c/Users/..., /tmp/...) into a Windows one; elsewhere unchanged."""
    if os.name != "nt" or not p.startswith("/") or p.startswith("//"):
        return p
    m = re.match(r"^/([a-zA-Z])(?=/|$)", p)
    if m:
        return m.group(1).upper() + ":" + (p[2:] or "/")
    cyg = shutil.which("cygpath")
    if cyg:
        try:
            r = subprocess.run([cyg, "-m", p], capture_output=True, text=True, timeout=5)
            if r.returncode == 0 and r.stdout.strip():
                return r.stdout.strip()
        except (OSError, subprocess.SubprocessError):
            pass
    return p


def kit_dir():
    """Directory of the kit: the target of the .claude/ack/tools/ack-git link, else (copied install, or Windows
    where links become copies) the kit= path recorded in .ack/kit.lock. None when ACK is not installed."""
    try:
        top = git("rev-parse", "--show-toplevel").stdout.strip()
    except Exception:
        top = ""
    link = os.path.join(top or ".", ".claude", "ack", "tools", "ack-git")
    real = os.path.realpath(link)
    if os.path.isfile(real) and os.path.normcase(real) != os.path.normcase(os.path.abspath(link)):
        return os.path.dirname(os.path.dirname(real))
    try:
        with open(os.path.join(top or ".", ".ack", "kit.lock"), encoding="utf-8") as f:
            for ln in f:
                if ln.startswith("kit="):
                    kit = os.path.realpath(os.path.expanduser(native_path(ln[4:].strip())))
                    if os.path.isdir(os.path.join(kit, "hooks")):
                        return kit
    except OSError:
        pass
    return None


def maintainer_mode():
    """True when the user set `git config ack.maintainer true` in the repo that IS the kit."""
    kit = kit_dir()
    if not kit:
        return False
    try:
        top = git("rev-parse", "--show-toplevel").stdout.strip()
        flag = git("config", "--bool", "ack.maintainer").stdout.strip()
        return flag == "true" and bool(top) and os.path.normcase(os.path.realpath(top)) == os.path.normcase(kit)
    except Exception:
        return False


def _real(t):
    """Normalised real path for comparisons (case-folded and backslashed on Windows)."""
    if not t or len(t) > 1024 or "\n" in t:
        return None
    try:
        return os.path.normcase(os.path.realpath(os.path.expanduser(native_path(t))))
    except (OSError, ValueError):
        return None


def in_kit(candidates, kit):
    kit = os.path.normcase(kit)
    return any((r := _real(t)) and (r == kit or r.startswith(kit + os.sep)) for t in candidates)


def kit_guarded(candidates, kit):
    kit = os.path.normcase(kit)
    guarded = tuple(os.path.normcase(p) for p in KIT_GUARDED)
    for t in candidates:
        real = _real(t)
        if not real:
            continue
        if real == kit:
            return True  # the kit root itself (e.g. `rm -rf .`) contains the guardrails
        rel = real[len(kit) + 1:].replace(os.sep, "/") + "/"
        if real.startswith(kit + os.sep) and rel.startswith(tuple(p.replace(os.sep, "/") for p in guarded)):
            return True
    return False


KIT_TOOL_RE = re.compile(r"^\s*(?:\./)?\.claude/ack/tools/ack-[\w-]+(?:\s|$)")


def only_kit_tool(command):
    """True for a single kit tool call (e.g. `ack-git commit -m "fix git ignore"`): the word git inside its
    quoted arguments is not a git call. Any shell operator, substitution or second command disqualifies it."""
    if not KIT_TOOL_RE.match(command) or "$(" in command or "`" in command or "\n" in command:
        return False
    try:
        lex = shlex.shlex(command, posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        tokens = list(lex)
    except ValueError:
        return False
    return not any(tok and set(tok) <= set("();<>|&") for tok in tokens)


def shell_tokens(command):
    try:
        return shlex.split(command)
    except ValueError:
        return command.split()


def plan_base(branch, top):
    m = re.match(r"^(?:ack/)?(?:feature|fix|chore)/([a-z0-9][a-z0-9._-]*)$", branch)
    if not m or not top:
        return "develop"
    try:
        with open(os.path.join(top, "@ack", "plans", m.group(1) + ".plan.md"), encoding="utf-8") as f:
            head = f.read(4096).split("\n---", 1)[0]
    except OSError:
        return "develop"
    b = re.search(r"^base:\s*[\"']?([^\s\"']+)", head, re.M)
    return b.group(1) if b else "develop"


def bootstrap_missing():
    """True when /ack-bootstrap is unmerged: no marker on the plan's base (default develop), not on the bootstrap branch, no waiver."""
    try:
        if git("rev-parse", "--git-dir").returncode != 0:
            return False
        if git("config", "--bool", "ack.bootstrapWaived").stdout.strip() == "true":
            return False
        if not kit_dir():
            return False  # ACK not installed here
        branch = git("symbolic-ref", "--short", "-q", "HEAD").stdout.strip()
        if branch in ("ack/chore/ack-bootstrap", "chore/ack-bootstrap"):
            return False
        base = plan_base(branch, git("rev-parse", "--show-toplevel").stdout.strip())
        if git("rev-parse", "--verify", "-q", base).returncode != 0:
            return False  # no base yet: ack-install has not finished; do not block
        return git("cat-file", "-e", base + ":@ack/bootstrap-done").returncode != 0
    except Exception:
        return False


BOOTSTRAP_REASON = ("Bootstrap is not merged into the plan's base branch (default develop) yet, so real work is blocked. "
                    "Run `.claude/ack/tools/ack-doctor`, tell the user, and offer /ack-bootstrap. "
                    "(User-only waiver: git config ack.bootstrapWaived true)")


def main():
    loaded = ack_hook.load()
    if not loaded:
        return
    name, args, _ = loaded
    command = ack_hook.command_of(name, args)
    if command is not None:
        if GIT_RE.search(command) and not only_kit_tool(command):
            ack_hook.deny("Plain git is not allowed for agents. Use .claude/ack/tools/ack-git (run "
                          "`.claude/ack/tools/ack-git --help`). Do not try to work around this.")
        if not ack_hook.is_write_command(command):
            return
        maint = maintainer_mode()
        protected = MAINTAINER_PROTECTED if maint else PROTECTED
        # PowerShell / cmd paths use backslashes: compare and tokenize with forward slashes (shlex eats backslashes)
        slashed = command.replace("\\", "/")
        if any(p in slashed for p in protected):
            ack_hook.deny(GUARD_REASON)
        kit = kit_dir()
        if kit:
            tokens = shell_tokens(slashed)
            if kit_guarded(tokens, kit) if maint else in_kit(tokens, kit):
                ack_hook.deny(GUARD_REASON)
        return
    targets = ack_hook.write_targets(name, args)
    if not targets:
        return
    maint = maintainer_mode()
    protected = MAINTAINER_PROTECTED if maint else PROTECTED
    norm = [t.replace("\\", "/") for t in targets]
    if any(p in t for t in norm for p in protected):
        ack_hook.deny(GUARD_REASON)
    kit = kit_dir()
    if kit and (kit_guarded(targets, kit) if maint else in_kit(targets, kit)):
        ack_hook.deny(GUARD_REASON)
    if bootstrap_missing():
        ack_hook.deny(BOOTSTRAP_REASON)


if __name__ == "__main__":
    main()
