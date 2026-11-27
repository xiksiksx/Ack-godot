---
name: ack-plan
description: Create, list, activate, pause, finish or archive plans (plan lifecycle) with the ack-plan tool
---
Use `.claude/ack/tools/ack-plan` (run it with `--help` first). The active plan is the plan of the current branch; plans are headers in `@ack/plans/<slug>.plan.md`.
- "new plan X": ask for type (`feature|fix|chore`), the base branch (default `develop`) and the integration preference (`ask|squash|merge`), then `ack-plan new <type>/<slug> --base <b> --integration <i> --title "<title>"`. It creates the branch and a `draft` plan plus a decisions file; fill the Goal and Steps, then `ack-plan ready` or `activate`.
- "what plans exist": `ack-plan list` (headers only; do not open the plan files).
- "work on X": `ack-plan activate X` (switches to its branch, sets `active`), then read that plan only.
- stopping: `ack-plan pause`, or `ack-plan block` with the blocker written in the plan.
- finished: tick the checklist, then `ack-plan done` (also set by `ack-integrate`). Integrate only when the user asks, and ask squash or merge.
- archive (only on request): the plan must be `done` and integrated; switch to the plan's base branch first (`ack-git switch develop`, or the plan's `base`; never a task branch, never main). Ask the user (AskUserQuestion) which archivization date to use, recommending today's date (any reasonable format is accepted; numeric `d/m/y` is day-first), then run `ack-plan archive <slug> -m "<message>" --date "<answer>"`. The tool folds the decisions into the plan, moves it to `@ack/plans/archive/YYYYMMDD.N.<slug>.plan.md` (`N` = 0-based index among that day's archives) and commits exactly those paths itself: no branch, no `ack-git add`/`commit`, no integration. `ack-plan reindex` (run automatically by `ack-integrate` and `archive`) fixes duplicate day prefixes after bases merge; `ack-plan check` warns about them. Never read the archive unless the user asks; use `ack-explorer` for that.
Commit plan-file changes with `ack-git`, like any other change.

Project extension: if `@ack/local/skills/ack-plan.md` exists, read and apply it; project rules win over kit defaults.
