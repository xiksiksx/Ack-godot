#!/usr/bin/env python3
"""ack-settings.py <settings.json> add|remove — merge the ACK hooks and read-only tool permissions into a Claude Code
settings file (USER-RUN via bin/ack-link; never linked into a project). Idempotent: entries that point at
.claude/ack/ are replaced, everything else in the file is kept as is."""
import json
import os
import sys

MARK = "/.claude/ack/hooks/"
MATCHER = "Bash|PowerShell|Edit|Write|MultiEdit|NotebookEdit"
HOOKS = [
    {"type": "command", "command": 'python3 "$CLAUDE_PROJECT_DIR/.claude/ack/hooks/ack-git-guard.py"', "timeout": 10},
    {"type": "command", "command": 'python3 "$CLAUDE_PROJECT_DIR/.claude/ack/hooks/ack-asset-guard.py"', "timeout": 10},
]
# Kit tools that may run without a permission prompt: read-only ones, plus writes the guards already limit.
ALLOW = [
    "Bash(.claude/ack/tools/ack-doctor)",
    "Bash(.claude/ack/tools/ack-git status:*)", "Bash(.claude/ack/tools/ack-git diff:*)",
    "Bash(.claude/ack/tools/ack-git log:*)", "Bash(.claude/ack/tools/ack-git show:*)",
    "Bash(.claude/ack/tools/ack-git current)", "Bash(.claude/ack/tools/ack-git review-diff:*)",
    "Bash(.claude/ack/tools/ack-plan list:*)", "Bash(.claude/ack/tools/ack-plan show:*)",
    "Bash(.claude/ack/tools/ack-plan check:*)", "Bash(.claude/ack/tools/ack-arch check:*)",
    "Bash(.claude/ack/tools/ack-scene-tree:*)", "Bash(.claude/ack/tools/ack-scene-check:*)",
    "Bash(.claude/ack/tools/ack-godot-refs:*)", "Bash(.claude/ack/tools/ack-editor-refs:*)",
    "Bash(.claude/ack/tools/ack-godot-check:*)",
    "Bash(.claude/ack/tools/ack-git add:*)", "Bash(.claude/ack/tools/ack-git commit:*)",
    "Bash(.claude/ack/tools/ack-plan new:*)", "Bash(.claude/ack/tools/ack-plan body:*)",
    "Bash(.claude/ack/tools/ack-plan ready)", "Bash(.claude/ack/tools/ack-plan activate:*)",
    # project.godot / export_presets.cfg writes limited to an allowlist; ack-git re-checks every commit.
    "Bash(.claude/ack/tools/ack-project-settings:*)", "Bash(.claude/ack/tools/ack-export:*)",
]


def main(path, action):
    data = {}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            text = f.read().strip()
        if text:
            try:
                data = json.loads(text)
            except ValueError as e:
                print("ack-settings: %s is not valid JSON (%s); fix it and rerun" % (path, e), file=sys.stderr)
                return 1
    hooks = data.setdefault("hooks", {})
    groups = [grp for grp in hooks.get("PreToolUse", [])
              if not any(MARK in str(h.get("command", "")) for h in grp.get("hooks", []))]
    perms = data.setdefault("permissions", {})
    allow = [a for a in perms.get("allow", []) if not str(a).startswith("Bash(.claude/ack/tools/")]
    if action == "add":
        groups.append({"matcher": MATCHER, "hooks": HOOKS})
        allow += ALLOW
    hooks["PreToolUse"] = groups
    if not groups:
        hooks.pop("PreToolUse")
    if not hooks:
        data.pop("hooks")
    perms["allow"] = allow
    if not allow:
        perms.pop("allow")
    if not perms:
        data.pop("permissions")
    new = json.dumps(data, indent=2) + "\n"
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
    if new == old:
        print("ok       %s (ACK hooks)" % path)
        return 0
    if action == "remove" and old is None:
        return 0
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(new)
    print("%s %s (ACK hooks and read-only tool permissions)" % ("updated " if action == "add" else "removed ", path))
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[2] not in ("add", "remove"):
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    sys.exit(main(sys.argv[1], sys.argv[2]))
