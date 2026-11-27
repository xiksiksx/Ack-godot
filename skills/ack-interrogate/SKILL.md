---
name: ack-interrogate
description: Multi-model adversarial review of the current task branch (costly; for complex changes, ask first)
---
Extends `/ack-review-branch`: the same read-only review, run by several reviewers with different models, then synthesized.

1. Confirm with the user (AskUserQuestion) before anything runs. Warn that it costs one full review per model. Default panel: `haiku`, `sonnet`, `opus`. The user may change the panel for this run.
2. Launch one `ack-reviewer` per panel model in parallel (one turn, several Agent calls, each with its `model` parameter). Run `.claude/ack/tools/ack-git review-diff`, `ack-editor-refs` and `ack-scene-check --changed` once and give every brief the diff-file path, head sha, stat and tool output (at most 5 extra file reads per reviewer); run `ack-git review-diff --clean` when the panel is done. Give each reviewer a different lens (logic/physics-units, scenes and node paths, rules and architecture drift) so work is not duplicated. Brief each like `/ack-review-branch` plus: be adversarial, look for what the change breaks, and check it against `@ack/local/lessons.md` if it exists.
3. Treat every finding as evidence: re-check it against the code yourself. Drop what you cannot confirm; merge duplicates; note which models agreed (agreement is a hint, not proof).
4. Present one verdict and the confirmed findings ordered by severity, each with `path:line`. Fix nothing unless asked.

Recommend this (with the reason) only for complex changes: cross-cutting or physics work, large scene changes, guard/tool changes. Never run it automatically.

Project extension: if `@ack/local/skills/ack-interrogate.md` exists, read and apply it; project rules win over kit defaults.
