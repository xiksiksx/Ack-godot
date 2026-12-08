# ack-godot (ACK: Agentic Coding Kit for Godot)

Reusable agentic-coding setup for **Godot 4 / GDScript** projects, used with **Claude Code**: subagents, skills, path-scoped rules, PreToolUse guard hooks, a guarded git workflow with per-branch plans, and offline/headless Godot tools. A port of ACK for Unity (1.15) to Godot and Claude Code. It lives outside any project; each project links its components (or copies them). Every component carries the `ack-` prefix.

> **Status: 0.4.1.** The kit's own test suite passes (`tests/run-all.sh`) and the Godot gate was tried on Godot 4.4.1 (headless, Linux) on a small 2D project. See "Not verified yet" below.

## Layout

| Dir | Content | Lands in a project as |
| --- | --- | --- |
| `agents/` | `ack-orchestrator`, `ack-explorer`, `ack-implementer`, `ack-scene-author`, `ack-reviewer`, `ack-architect` | `.claude/agents/ack-*.md` |
| `skills/` | `ack-bootstrap`, `ack-verify`, `ack-plan`, `ack-review-branch`, `ack-map-usages`, `ack-prototype`, `ack-interrogate`, `ack-arch-audit`, `ack-input-map`, `ack-export` | `.claude/skills/ack-*/` (`/ack-verify`, ...) |
| `rules/` | `ack-gdscript` (`**/*.gd`), `ack-godot-scenes` (`**/*.tscn`, `**/*.tres`), `ack-godot-editor` (`addons/**`), `ack-safety` (guest/incognito only) | `.claude/rules/ack-*.md` |
| `hooks/` | `ack-git-guard.py`, `ack-asset-guard.py` (Claude Code PreToolUse hooks) | `.claude/ack/hooks/`, registered in `.claude/settings*.json` |
| `tools/` | git: `ack-git`, `ack-integrate`, `ack-plan`, `ack-arch`, `ack-main-branch`, `ack-doctor`; Godot: `ack-godot-check`, `ack-scene-tree`, `ack-scene-check`, `ack-godot-refs`, `ack-editor-refs`, `ack-project-settings`, `ack-export` | `.claude/ack/tools/` (agent-callable) |
| `bin/` | `ack-install`, `ack-link`, `ack-update`, `ack-doctor`, `ack-settings.py`, `ack-main-branch.sh` | user-run only, never linked |
| `templates/` | `CLAUDE.md`, kit block, `@ack/` docs, plans | copied once by `ack-install`; `.claude/ack/templates/` for `ack-plan` |
| `tests/` | kit self-tests (`tests/run-all.sh`) | not linked |

## Use in a project

Requirements: git, bash, python3 (3.8+), Claude Code, and a Godot 4 binary for the gate (the editor does not need to be open).

0. Starting from nothing? Create the project in the Godot editor first (Project Manager > Create), then continue; `ack-install` needs `project.godot`.
1. The project is a git repo with a `develop` branch (`ack-install` offers to create it and an initial commit).
2. From the project root: `<kit>/bin/ack-install`. It links the kit into `.claude/`, registers the hooks in `.claude/settings.local.json`, adds `.godot/` to `.gitignore` if needed, creates `ack/chore/ack-bootstrap` from `develop`, copies the templates (`CLAUDE.md`, `@ack/*`, configuration plan) with the Godot version filled in, and stamps the kit version. Existing files are kept (an existing `CLAUDE.md` gets the kit block appended). A fresh clone of an installed project only needs `<kit>/bin/ack-link`.
3. Tell the gate where Godot is: `export GODOT=/path/to/godot` (shell profile) or `git config ack.godot /path/to/godot`.
4. Start Claude Code in the project root: `claude --agent ack-orchestrator` (or plain `claude`; the kit block in `CLAUDE.md` points the main session at the orchestrator rules), then `/ack-bootstrap`. It scans the project, interviews you (`skills/ack-bootstrap/questions.md`), fills `CLAUDE.md` and `@ack/`, and offers to merge the bootstrap branch. Real work is blocked until `@ack/bootstrap-done` is on `develop`.
5. After kit updates: `<kit>/bin/ack-update` (re-links, refreshes the kit block in `CLAUDE.md`, records `@ack/.kit-version`). Restart Claude Code afterwards.

**Install modes.** *Linked* (default): symlinks listed in `.git/info/exclude`, hooks in the per-clone `.claude/settings.local.json`. *Copied* (`ack-install --copy`): real files in `.claude/`, hooks in the shared `.claude/settings.json`; commit them. `.ack/kit.lock` records a sha256 per copied file, so `ack-update` overwrites only files you did not edit (`--force` overwrites). **Profiles:** *standard*; *guest* (`--guest`, leaves `CLAUDE.md` alone, ships the rules as `.claude/rules/ack-safety.md`); *incognito* (`--incognito`, guest with nothing committed and the bootstrap gate waived).

**Project extensions.** Every `ack-*` agent, skill and rule ends with a line telling it to read `@ack/local/<kind>/<name>.md` when present; project rules win over kit defaults. `@ack/local/models.md` can override models per role.

## Godot specifics

- **Gate:** `.claude/ack/tools/ack-godot-check` runs `godot --headless --path <project> --import`, then loads the changed `.gd`/`.tscn`/`.tres` through `tools/godot/ack_load_check.gd` (scripts compile, scenes load and instantiate without entering the tree). It collects the engine's `ERROR:` / `SCRIPT ERROR:` / `Parse Error` lines and prints one `PASS` / `FAIL` / `SKIP` line. `ack-godot-check begin` records a baseline so pre-existing errors do not fail later checks. `--tests` also runs GUT or gdUnit4 when installed (`git config ack.godotTest '<godot args>'` for another runner). Full log: `.ack/godot-check.log`.
- **Protected (guard + commit check):** `.godot/`, `*.import`, `*.uid`, `export_presets.cfg`. Added sidecars, pure renames, and deleting a sidecar whose asset is gone are allowed (like Unity `.meta`).
- **Project settings:** agents edit `project.godot` (input map, `run/main_scene`, autoloads, layers, project settings) in Godot's format and run the gate after each change; adding an autoload needs the user's OK. `ack-project-settings` (skill `/ack-input-map`) writes input actions safely (`input add jump key:Space joy:a`, keyboard/mouse/gamepad). Lock it per project (user): `git config ack.projectSettings readonly`.
- **Exports (`ack-export`, skill `/ack-export`):** `ack-export add windows|linux|macos|web|android` writes a preset, `ack-export run <preset>|all` runs `godot --headless --export-release` into `build/` (must be git-ignored) and prints `PASS`/`FAIL` per preset. Export templates (Editor > Manage Export Templates), signing and Android keystores stay user steps.
- **Scenes:** `.tscn`/`.tres` are text and editable, but only through `ack-scene-author` following `rules/ack-godot-scenes.md`, and every edit ends with `ack-scene-check` (undeclared `ExtResource`/`SubResource` ids, missing parents, broken `res://` paths, uid drift, broken `[connection]`s) and `ack-godot-check`. This replaces the Unity CLI asset tier of ACK for Unity.
- **Offline helpers:** `ack-scene-tree` (node tree, `--has Type`), `ack-godot-refs` (who references a path or `uid://`, incl. `project.godot` autoloads and relative `preload`s), `ack-editor-refs` (editor-only API in runtime scripts).
- Project in a subdirectory: `git config ack.godotProject <dir>` (`ack-install` sets it when `project.godot` is one level down).

## Mapping from ACK for Unity

| ACK for Unity (Copilot) | ack-godot (Claude Code) |
| --- | --- |
| `.github/agents/*.agent.md`, `task` tool | `.claude/agents/*.md`, Agent tool (`subagent_type`) |
| `.github/skills/*/SKILL.md` | `.claude/skills/*/SKILL.md` |
| `.github/instructions/*.instructions.md` (`applyTo`) | `.claude/rules/*.md` (`paths:`) |
| `.github/hooks/*.json` (`preToolUse`) | `.claude/settings*.json` `hooks.PreToolUse` |
| `AGENTS.md` + kit block | `CLAUDE.md` + kit block |
| `ask_user` | AskUserQuestion |
| Unity CLI gate (`recompile`, `console_status`) | `ack-godot-check` (headless import + load) |
| `ack-asset-author(-pro)` via Unity CLI | `ack-scene-author` via text edits + `ack-scene-check` |
| `ack-cli-prefab-components`, `ack-cli-asset-refs`, `ack-cli-asset-check` | `ack-scene-tree`, `ack-godot-refs`, `ack-scene-check` |
| `Library/`, `ProjectSettings/`, `*.meta` | `.godot/`, `export_presets.cfg`, `*.import`, `*.uid` (`project.godot` is agent-editable) |
| `Co-authored-by: Copilot` refused | `Co-authored-by: Claude/Copilot` refused (opt-in: `git config ack.allowCoAuthor true`) |

Not ported in 0.1: `ack-migrate` (no older versions), the Unity CLI tools (`ack-cli-*`), the Copilot plugin manifest.

## Not verified yet

- The gate on Godot versions other than 4.4.1 and on Windows/macOS. Checked on 4.4.1: `--import`, the load check, parse and type errors, broken `ext_resource` paths and autoload names (since 0.2.0) are caught; errors that only happen at runtime (`_ready`, `_process`) are not.
- GUT / gdUnit4 command lines (`-gexit`, `--ignoreHeadlessMode -a res://test`).
- `claude --agent ack-orchestrator` and `.claude/rules/` path scoping in the user's Claude Code version.
- `ack-project-settings` and `ack-export` on Godot versions other than 4.4.1 and on Windows/macOS hosts. Checked on 4.4.1 (Linux, headless): the engine reads the written input actions (keys, mouse, gamepad), autoload, main scene and layer names; Windows .exe, Linux, Web and macOS (.zip, ad-hoc signed) exports pass and the Linux build starts. Android not tried (needs SDK and keystore).
- The hooks inside a live Claude Code session (payload shape and deny output follow the documented PreToolUse protocol; tested by feeding payloads to the scripts).

## Changes and migration

- **0.4.1** (2026-12-08): Windows fixes from the `fix/windows-gate` branch: kit tools that call other kit scripts run them through their shebang interpreter (WinError 193), the git guard also covers PowerShell commands, copied installs are guarded on Windows. The load check keeps the first-frame autoload fix from 0.2.0. **Action:** run `<kit>/bin/ack-update`, restart Claude Code.

- **0.4.0** (2026-12-08): agents may edit `project.godot` directly (input map, `run/main_scene`, autoloads, layers, project settings), keeping Godot's format and running `ack-godot-check` after each change; adding an autoload still needs the user's OK. The hook no longer denies `project.godot`; `ack-git commit` / `ack-integrate` accept any `project.godot` change except deleting it. Still protected: `.godot/`, `*.import`, `*.uid`, `export_presets.cfg`. `git config ack.projectSettings readonly` locks `project.godot` again (hook and commit check). **Action:** run `<kit>/bin/ack-update` in each project, restart Claude Code.

- **0.3.0** (2026-12-08): agents may change the input map, autoloads, layer names and main scene (`tools/ack-project-settings`, skill `/ack-input-map`) and export builds (`tools/ack-export`, skill `/ack-export`); `ack-git commit` / `ack-integrate` accept `project.godot` changes inside that allowlist and `export_presets.cfg` without secrets; the hook still denies direct edits and names the tools. **Action:** run `<kit>/bin/ack-update` in each project (links the new skills, adds the two tools to the settings allowlist), add `/build/` to `.gitignore`, restart Claude Code. `ack-export add macos|android` also sets `import_etc2_astc=true` (required by those exports); macOS presets get a placeholder bundle id `com.example.<game>` to replace. To keep the old behaviour: `git config ack.projectSettings readonly`.

- **0.2.0** (2026-12-03): the load check runs on the first frame, so scripts using autoloads no longer fail with "Identifier not found"; a task given before the bootstrap is kept and resumed after it, and Fully automatic bootstrap asks once for write, commit and merge; the orchestrator turns needed project settings (main scene, input map, autoloads) into a user plan step with exact editor steps; `ack-plan` reports an empty decisions file as a note on `check` only; `ack-integrate` no longer claims "plan marked done" without a plan file; `ack-git add|commit` and `ack-plan new|body|ready|activate` need no permission prompt. **Action:** run `<kit>/bin/ack-update` in each project (refreshes the settings allowlist), then restart Claude Code.

## Kit development

`CLAUDE.md` in this repo is for working on the kit itself (maintainer mode, verification gate: `tests/run-all.sh`). Kit decisions: `@ack/DECISIONS.md`.

## Po polsku (skrót)

Kit dla projektów Godot 4 (GDScript) i Claude Code. W katalogu projektu (repo git z gałęzią `develop`): `<kit>/bin/ack-install`, ustaw `GODOT=/ścieżka/do/godot`, uruchom `claude --agent ack-orchestrator` i wpisz `/ack-bootstrap`. Agenci nie używają zwykłego `git` (tylko `.claude/ack/tools/ack-git`), nie ruszają `main`, `.godot/` ani plików `*.import`/`*.uid`; `project.godot` edytują sami (sterowanie, scena główna, warstwy, ustawienia; autoload po zgodzie użytkownika), a buildy (.exe, Linux, Web, ...) robią przez `ack-export` (szablony eksportu instaluje użytkownik); sceny `.tscn` edytuje `ack-scene-author` i każdą zmianę sprawdza `ack-scene-check` oraz `ack-godot-check`.
