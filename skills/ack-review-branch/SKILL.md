---
name: ack-review-branch
description: Review the current task branch with the ack-reviewer agent (one cheap pass, findings verified)
---
Delegate a review of the current task branch to ONE `ack-reviewer` run on its pinned cheap model (Agent tool, `subagent_type: ack-reviewer`, no `model` override; escalate with `model: sonnet` only when the cheap pass has blocking findings you cannot confirm, or the user asks).

Before the run, once: `.claude/ack/tools/ack-git review-diff` (writes the code-only `-U25` diff to `.ack/review/*.patch`, prints path, size, head sha and stat incl. excluded scenes/resources; warns above 60 KB: narrow with `--paths`), `.claude/ack/tools/ack-editor-refs` if runtime scripts changed, and `.claude/ack/tools/ack-scene-check --changed` if scenes or resources changed. Put the path, head sha, stat and tool output in the brief so the reviewer does not repeat them (diffs under about 200 lines may be pasted inline).

Brief it inline with: goal (find real bugs and rule violations in the diff against the plan's base), scope (files changed in that diff), constraints (read-only, cite `path:line`, no style nits), what not to touch (everything), one lens, "blocking findings only", a cap of about 15 tool calls and at most 5 extra file reads. Name `@ack/local/lessons.md` in the brief if it exists. When the review ends, run `.claude/ack/tools/ack-git review-diff --clean`.

Then treat its report as evidence: re-check each finding against the code yourself and present only the confirmed ones, ordered by severity. Do not fix anything unless asked.

Project extension: if `@ack/local/skills/ack-review-branch.md` exists, read and apply it; project rules win over kit defaults.
