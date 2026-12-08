# ACK safety rules (guest and incognito installs)

Installed only in guest and incognito mode, where ACK does not touch the project's `CLAUDE.md`. Standard installs carry the same rules in the kit block of `CLAUDE.md`.

- **Never run plain `git`.** Use `.claude/ack/tools/ack-git` (`--help` lists commands). A PreToolUse hook denies raw `git`; never bypass it or edit `.claude/ack/`, `.claude/settings*.json` or the kit directory.
- `main` is **untouchable by agents**: never commit, merge, rebase, reset, force-push or check it out for edits. Never push.
- Never edit `.godot/`, `*.import`, `*.uid` or `export_presets.cfg` directly (export presets: `.claude/ack/tools/ack-export`). `project.godot` is editable (input map, main scene, autoloads after the user's OK, layers, settings): keep Godot's format and run `ack-godot-check` after each change.
- `.tscn`/`.tres` edits follow `.claude/rules/ack-godot-scenes.md` and end with `ack-scene-check` and `ack-godot-check`.
- **Setup health.** If a hook is denied with no clear reason, `.claude/ack/tools` is missing, or `ack-git` reports a setup problem, run `.claude/ack/tools/ack-doctor`, report its verdict to the user and stop.
- Never touch the project's own Claude Code files (`CLAUDE.md`, non-`ack-*` agents, skills, rules); only `ack-*` files belong to ACK.
- Keep changes surgical; do not touch unrelated files.

Project extension: if `@ack/local/rules/ack-safety.md` exists, read and apply it; project rules win over kit defaults.
