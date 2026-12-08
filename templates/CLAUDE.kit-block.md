<!-- kit:begin (managed by ack-godot `ack-update`; do not edit here) -->
## Safety rules (kit)
- **Never run plain `git`.** Use `.claude/ack/tools/ack-git` (`--help` lists commands). A PreToolUse hook denies raw `git`; never bypass it or edit `.claude/ack/`, `.claude/settings*.json` or the kit directory.
- `main` is **untouchable by agents**: never commit, merge, rebase, reset, force-push or check it out for edits. Never push.
- Never edit Godot-managed files directly: `.godot/`, `*.import`, `*.uid`, `export_presets.cfg`. `ack-asset-guard.py` denies such edits and `ack-git commit` refuses them (added sidecars and pure renames are fine). Export presets and builds only through `.claude/ack/tools/ack-export` (`/ack-export`); import options: ask the user.
- `project.godot` is editable by agents (input map, `run/main_scene`, autoloads, layers, project settings): keep Godot's format, prefer `.claude/ack/tools/ack-project-settings` for input actions (`/ack-input-map`), ask the user before adding an autoload, run `ack-godot-check` after each change.
- `.tscn`/`.tres` are text but fragile: only `ack-scene-author` (or the orchestrator, for a one-line change) edits them, following `.claude/rules/ack-godot-scenes.md`, and every such edit ends with `ack-scene-check` and `ack-godot-check`.
- **Setup health.** If a hook is denied with no clear reason, `.claude/ack/tools` is missing, or `ack-git` says "bootstrap not merged", run `.claude/ack/tools/ack-doctor`, report its verdict to the user and stop. Do not work around it. No real work starts before `/ack-bootstrap` is finished and merged into `develop`.
- Keep changes surgical; do not touch unrelated files.
- **Simplicity.** Write the smallest complete change. Reuse in this order: existing project script, scene or autoload; Godot built-in nodes and classes; an already installed addon. Never add an addon for a few lines.
  - No unrequested abstractions, options or config. If a requirement is ambiguous, state the assumption or ask; do not pick silently.
  - Never cut validation, error handling, null checks or units. Finish the callers and tests your change breaks.
  - Fix a bug at its root: find all callers (`ack-godot-refs`, grep), fix the shared code once. New non-trivial logic gets a test or an `assert`.
  - End the report with what you skipped or did not check, and any risk.
- **Plans.** The active plan is the plan of the current branch (`@ack/plans/<slug>.plan.md`); read only that one (and its `<slug>.decisions.md` on demand). Other plans: `.claude/ack/tools/ack-plan list`. Never read `@ack/plans/archive/` unless the user says so.
- **Delegation (main session = orchestrator; subagents are leaf workers and never delegate).** Delegate by default with the Agent tool: investigation to `ack-explorer`, mechanical GDScript slices to `ack-implementer`, scene/resource authoring to `ack-scene-author`, review to `ack-reviewer`, architecture analysis to `ack-architect` (only after the user agreed). Non-trivial work gets a plan from `ack-plan new` (steps with owner, files, Done when), approved by the user before implementation; then one step at a time with gate and commit; handoffs revise the plan in place.
- The full orchestrator workflow (git, plans, delegation, merge rules) is in `.claude/agents/ack-orchestrator.md`. Read it at the start of every session unless you were started as that agent (`claude --agent ack-orchestrator`).
<!-- kit:end -->
