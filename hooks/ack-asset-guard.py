#!/usr/bin/env python3
"""Claude Code PreToolUse hook: agents must not modify Godot-managed files.

Denies edits (file tools or write-like shell commands) that target `.godot/` (editor cache), `*.import` and `*.uid`
sidecars, `project.godot` and `export_presets.cfg`. The editor writes those; agents change the input map, autoloads,
layer names, main scene and export presets only through `.claude/ack/tools/ack-project-settings` and `ack-export`.
Scenes and resources (`.tscn`, `.tres`) are text and stay editable, under the rules in `.claude/rules/ack-godot-scenes.md`.
Best-effort guard against mistakes, not a sandbox.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import ack_hook  # noqa: E402

PROTECTED_RE = re.compile(r"(?:(?:^|[\\/])\.godot(?:[\\/]|$))|(?:\.(?:import|uid)$)|(?:(?:^|[\\/])(?:project\.godot|export_presets\.cfg)$)")
SHELL_PROTECTED_RE = re.compile(r"(?:(?<![\w-])\.godot(?:[\\/]|(?![\w.-])))|(?:\.(?:import|uid)(?![\w-]))|"
                                r"(?:(?<![\w.-])(?:project\.godot|export_presets\.cfg)(?![\w-]))")
# Read-only tools that mention protected paths in their arguments are fine.
SAFE_PREFIXES = (".claude/ack/tools/ack-git", "./.claude/ack/tools/ack-git", ".claude/ack/tools/ack-godot-check",
                 "./.claude/ack/tools/ack-godot-check")

REASON = ("Godot-managed files (.godot/, *.import, *.uid, project.godot, export_presets.cfg) may not be edited directly. "
          "Input map, autoloads, layer names, main scene: .claude/ack/tools/ack-project-settings. Export presets: "
          ".claude/ack/tools/ack-export. Anything else (import options, other settings): ask the user.")


def main():
    loaded = ack_hook.load()
    if not loaded:
        return
    name, args, _ = loaded
    command = ack_hook.command_of(name, args)
    if command is not None:
        if command.lstrip().startswith(SAFE_PREFIXES):
            return
        if SHELL_PROTECTED_RE.search(command) and ack_hook.is_write_command(command):
            ack_hook.deny(REASON)
        return
    for t in ack_hook.write_targets(name, args):
        if PROTECTED_RE.search(t):
            ack_hook.deny(REASON)


if __name__ == "__main__":
    main()
