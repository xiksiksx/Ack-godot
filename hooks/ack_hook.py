"""Shared helpers for the ACK PreToolUse hooks (Claude Code hook protocol).

Claude Code sends a JSON payload on stdin: {"tool_name": "Bash"|"Edit"|"Write"|"MultiEdit"|"NotebookEdit"|...,
"tool_input": {...}, "cwd": "...", "hook_event_name": "PreToolUse", ...}. A deny is printed as
{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny", "permissionDecisionReason": "..."}}
with exit code 0. Anything unparseable gives no decision (fail open): the hooks are mistake guards, not a sandbox.
"""
import json
import os
import re
import sys

SHELL_TOOLS = {"bash", "powershell", "shell"}
WRITE_TOOLS = {"edit", "write", "multiedit", "notebookedit"}
PATH_KEYS = {"file_path", "notebook_path", "path"}

# Shell commands that look like they write files.
WRITE_HINT_RE = re.compile(r"(>|\bsed\s+-i|\btee\b|\brm\b|\bmv\b|\bcp\b|\bchmod\b|\bperl\s+-i|\bpython3?\b|\bnode\b|"
                           r"\bed\b|\binstall\b|\bln\b|\btouch\b|\brsync\b|\bdd\b|\btruncate\b)")
# PowerShell (Claude Code's PowerShell tool on Windows): cmdlets and their default aliases that write or delete.
# Whole words only: not inside a path or file name (README.md, x/copy).
PS_WRITE_RE = re.compile(r"(?<![\w.\\/-])(?:(?:Set|Add|Clear)-Content|Out-File|(?:Remove|Move|Copy|New|Rename)-Item(?:Property)?|"
                         r"Set-ItemProperty|Expand-Archive|Compress-Archive|Invoke-WebRequest|Start-Process|"
                         r"ri|del|erase|rd|rmdir|sc|ac|clc|ni|mi|move|cpi|copy|ren|rni|md|mkdir|iwr|"
                         r"pwsh|powershell|cmd)(?![\w.-])|\[(?:System\.)?IO\.(?:File|Directory)\]::", re.I)
# fd duplication (2>&1) and discards (>/dev/null, > $null, > NUL) are not writes to files
HARMLESS_REDIRECT_RE = re.compile(r"\d*>&\d+|\d*>>?\s*(?:/dev/null|\$null\b|NUL\b)", re.I)


def load():
    """(tool name lowercased, tool_input dict, payload) or None when the payload is unusable."""
    try:
        payload = json.load(sys.stdin)
    except Exception:
        return None
    if not isinstance(payload, dict):
        return None
    name = str(payload.get("tool_name") or payload.get("toolName") or "").lower()
    args = payload.get("tool_input", payload.get("toolArgs"))
    if isinstance(args, str):
        try:
            args = json.loads(args)
        except Exception:
            args = {"command": args} if name in SHELL_TOOLS else {"file_path": args}
    if not isinstance(args, dict):
        args = {}
    cwd = payload.get("cwd")
    if isinstance(cwd, str) and os.path.isdir(cwd):
        try:
            os.chdir(cwd)
        except OSError:
            pass
    return name, args, payload


def command_of(name, args):
    """The shell command of a shell tool call, else None. Only `command` is scanned: `description` is prose."""
    if name in SHELL_TOOLS or "command" in args:
        cmd = args.get("command")
        return cmd if isinstance(cmd, str) else None
    return None


def write_targets(name, args):
    """Paths a file-writing tool touches (never file content)."""
    if name not in WRITE_TOOLS:
        return []
    out = []
    for k, v in args.items():
        if str(k).lower() in PATH_KEYS and isinstance(v, str) and v.strip():
            out.append(v.strip())
    return out


def is_write_command(command):
    cmd = HARMLESS_REDIRECT_RE.sub(" ", command)
    return bool(WRITE_HINT_RE.search(cmd) or PS_WRITE_RE.search(cmd))


def deny(reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                             "permissionDecision": "deny",
                                             "permissionDecisionReason": reason}}))
    sys.exit(0)
