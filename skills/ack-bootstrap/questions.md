# Bootstrap question bank

Used by `SKILL.md` step 3. Rules:

- Ask each question with AskUserQuestion, **verbatim**: do not reword the question or the option labels.
- The agent may change only the **Recommended** option (and add its evidence in parentheses), based on the scan. Put it first and mark it "(Recommended)".
- The UI adds a free-form answer itself; never add "Other".
- Ask one at a time. Skip a question only if its mode rule (see `SKILL.md`) says so.
- Never infer policy answers (forbidden areas, canonical version, test scope) from folder names or the scan; the scan may only suggest which option to recommend.
- Never guess: an unanswered question becomes an open item (`{{open_questions}}`).
- Extra, project-specific questions: at most 3, asked after the standard set, each prefixed "Extra:".
- Questions marked **always** are asked in every mode, including automatic.

## Q-purpose (always) -> `{{purpose}}`
Question: "What is this project for?"
Options: the agent's one-line guess from the scan (Recommended) / "Experiments and prototypes" / "A product in development" / "A reusable library or package"

## Q-verified (always) -> `{{test_policy}}`, plan verification
Question: "What counts as 'verified' for a change?"
Options:
1. "Load/compile gate only; I play-test myself" (default Recommended; agent reports "loads and compiles, not play-tested")
2. "Gate plus GUT/gdUnit4 tests"
3. "Gate plus tests, plus a play-test checklist I follow"

## Q-tests -> `{{test_policy}}`
Question: "Are tests in scope for agent work?"
Options: "Out of scope for now" (Recommended when none exist) / "In scope: add and run tests" (Recommended when tests exist) / "Existing tests only: run, do not add"

## Q-arch -> ARCHITECTURE.md, `{{project_rules}}`
Question: "Which architecture style should agents follow?"
Options: the detected style (Recommended) / "Scene composition with small scripts" / "Autoload services plus signals" / "Custom Resources for data" / "No fixed style"

## Q-canonical -> `{{project_rules}}`
Question: "Is there a canonical version or location agents must build on?"
Options: the detected one, e.g. newest versioned folder (Recommended) / "No, treat all code equally" 

## Q-style -> `{{language}}`, `{{project_rules}}`
Question: "Which code style should agents follow?"
Options: "Match existing code (Recommended)" / "Official GDScript style guide, static typing" / "gdtoolkit (gdformat/gdlint) as configured"

## Q-forbidden -> `{{project_rules}}`
Question: "Which areas must agents never edit?"
Options: "Only the kit defaults (.godot, *.import, *.uid, project.godot, export_presets.cfg, third-party addons)" (Recommended) / "Kit defaults plus folders I will name" / "Kit defaults, and no scene/resource edits by agents"

## Q-settings -> `{{project_rules}}`
Question: "May agents change input actions, autoloads, the main scene and export presets, and build exports (only through the kit tools)?"
Options: "Yes, through ack-project-settings and ack-export" (Recommended) / "No: project.godot and exports stay user-only"
If "No": add a **user** step to the plan: `git config ack.projectSettings readonly`.

## Q-git -> CLAUDE.md project rules (git)
Question: "Which git model does this project use?"
Options: the detected model (Recommended; `develop` present means gitflow-lite) / "Gitflow-lite" / "Trunk-based"

## Q-ide -> `{{ide}}`
Question: "Which IDE do you use?"
Options: the detected one (Recommended) / "Godot built-in script editor" / "VS Code (godot-tools)" / "JetBrains Rider"

## Q-models
Question: "Which models should the kit's agents use?"
Options: "Kit defaults (Recommended)" / "Use the current session model for all roles" / "Custom per role"
Note: the kit defaults are the `model:` aliases in `.claude/agents/ack-*.md` (haiku for implementer/reviewer, sonnet for orchestrator/explorer/scene-author, opus for architect). Record a non-default answer in `@ack/local/models.md` (`<agent>: <model>` lines); the orchestrator passes it as the Agent tool's `model`.

## Q-decisions (last, except in automatic mode)
Question: "Confirm the decisions harvested from the repo?"
Options: "Record all, mark unconfirmed ones" (Recommended) / "Review them one by one" / "Skip DECISIONS for now"
