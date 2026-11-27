---
name: ack-arch-audit
description: Re-verify architecture topic files against the code and draft updates for stale ones
---
Keep `@ack/architecture/<topic>.md` files in sync with the code.
1. Run `.claude/ack/tools/ack-arch check`. It lists topics whose anchors are missing or changed since `last-verified`. If the user named topics, use those instead; if nothing is flagged, report that and stop.
2. For each topic, delegate a read-only check to `ack-explorer` with an inline brief: the topic file path, its anchors, and the question "which statements no longer match the code, with `path:line`?". Report format: direct answer first, under 300 words.
3. Draft the updated topic text yourself (code wins; keep the file at most 80 lines; mark unverifiable statements "Unverified: ..."). Show a diff per topic and apply it only after the user agrees. Ask via AskUserQuestion about intent the code cannot answer.
4. For each confirmed topic update `anchors` and `last-verified`, then run `.claude/ack/tools/ack-arch index --write` and `.claude/ack/tools/ack-arch check`.
5. Record lasting design reasons in `@ack/DECISIONS.md`, not in the topic. Edits go on a task branch (`ack/chore/<slug>`); never merge unasked.

Project extension: if `@ack/local/skills/ack-arch-audit.md` exists, read and apply it; project rules win over kit defaults.
