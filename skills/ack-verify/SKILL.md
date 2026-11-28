---
name: ack-verify
description: Run the Godot verification gate (headless import + load check, optional tests) and report the result
---
Run the verification loop from `CLAUDE.md`:
0. If `.claude/ack/tools/ack-godot-check` prints `SKIP` (no Godot binary), stop: tell the user to set `GODOT=/path/to/godot` or `git config ack.godot /path/to/godot`. Do not download Godot and do not retry.
1. `.claude/ack/tools/ack-godot-check` (changed files vs the plan base). Add `--tests` when tests are in scope (`CLAUDE.md` test policy) and `--all` when the user asks for the whole project.
2. If scenes or resources changed: `.claude/ack/tools/ack-scene-check --changed`.

Pass only when every tool prints `PASS`. Errors listed as pre-existing (baseline from `ack-godot-check begin`) do not fail the gate; report them with the first error text.

On failure report the printed error lines verbatim (the full log is `.ack/godot-check.log`; read it by range only if the lines are not enough). Do not fix anything unless asked. Report as "loads and compiles, not play-tested".

Project extension: if `@ack/local/skills/ack-verify.md` exists, read and apply it; project rules win over kit defaults.
