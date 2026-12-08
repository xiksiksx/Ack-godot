#!/usr/bin/env python3
"""Claude Code PreToolUse hook: agents must not modify Godot-managed files.

Denies edits (file tools or write-like shell commands) that target `.godot/` (editor cache), `*.import` and `*.uid`
sidecars and `export_presets.cfg` (presets go through `.claude/ack/tools/ack-export`). `project.godot` is editable by
agents (input map, main scene, autoloads, layers, project settings), keeping Godot's text format; the user can lock it
again per project with `git config ack.projectSettings readonly`.
Scenes and resources (`.tscn`, `.tres`) are text and stay editable, under the rules in `.claude/rules/ack-godot-scenes.md`.
Best-effort guard against mistakes, not a sandbox.
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import ack_hook  # noqa: E402

PROTECTED_RE = re.compile(r"(?:(?:^|[\\/])\.godot(?:[\\/]|$))|(?:\.(?:import|uid)$)|(?:(?:^|[\\/])export_presets\.cfg$)")
SHELL_PROTECTED_RE = re.compile(r"(?:(?<![\w-])\.godot(?:[\\/]|(?![\w.-])))|(?:\.(?:import|uid)(?![\w-]))|"
                                r"(?:(?<![\w.-])export_presets\.cfg(?![\w-]))")
# Only when the user locked project settings (git config ack.projectSettings readonly).
PROJECT_RE = re.compile(r"(?:^|[\\/])project\.godot$")
SHELL_PROJECT_RE = re.compile(r"(?<![\w.-])project\.godot(?![\w-])")
# Read-only tools that mention protected paths in their arguments are fine.
SAFE_PREFIXES = (".claude/ack/tools/ack-git", "./.claude/ack/tools/ack-git", ".claude/ack/tools/ack-godot-check",
                 "./.claude/ack/tools/ack-godot-check")

REASON = ("Godot-managed files (.godot/, *.import, *.uid, export_presets.cfg) may not be edited directly. "
          "Export presets: .claude/ack/tools/ack-export. Import options and editor caches: ask the user.")
READONLY_REASON = ("project.godot is locked in this project (git config ack.projectSettings readonly); "
                   "ask the user to change project settings in the editor.")


def project_locked():
    r = subprocess.run(["git", "config", "--get", "ack.projectSettings"], capture_output=True, text=True)
    return r.stdout.strip() == "readonly"


def main():
    loaded = ack_hook.load()
    if not loaded:
        return
    name, args, _ = loaded
    command = ack_hook.command_of(name, args)
    if command is not None:
        if command.lstrip().startswith(SAFE_PREFIXES):
            return
        if ack_hook.is_write_command(command):
            if SHELL_PROTECTED_RE.search(command):
                ack_hook.deny(REASON)
            if SHELL_PROJECT_RE.search(command) and project_locked():
                ack_hook.deny(READONLY_REASON)
        return
    for t in ack_hook.write_targets(name, args):
        if PROTECTED_RE.search(t):
            ack_hook.deny(REASON)
        if PROJECT_RE.search(t) and project_locked():
            ack_hook.deny(READONLY_REASON)


if __name__ == "__main__":
    main()
