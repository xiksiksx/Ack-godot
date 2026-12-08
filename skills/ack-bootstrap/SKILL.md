---
name: ack-bootstrap
description: Bootstrap the agentic coding setup (CLAUDE.md, @ack docs, configuration plan) for this Godot project from the linked kit
---
Bootstrap the agentic setup for this project. The mechanical part is a script; you do the scan, interview and content. Follow `CLAUDE.md`.

## 0. Scripted setup
If `@ack/.kit-version` is missing, or `CLAUDE.md` / `@ack/ARCHITECTURE.md` do not exist, stop and ask the user to run `<kit>/bin/ack-install` from the project root (it is user-run only and not linked into `.claude/`; never run it yourself), then resume. It links the kit, registers the hooks, creates `ack/chore/ack-bootstrap` from `develop` (if `develop` is missing, it asks), copies the templates with deterministic placeholders filled, and stamps the kit version. It never overwrites existing files. Its last section lists what is left for you: the `{{placeholders}}` and the instruction comment blocks. Do not recreate those files by hand or run `ack-link`/`ack-update` yourself afterwards.

## 1. Preflight (read-only)
Collect and summarise, without changing anything:
- Godot version (`config/features` in `project.godot`, read only), main scene, autoloads, enabled plugins, rendering method, 2D/3D, C# (`.csproj`) present or not.
- Project layout two levels deep, file counts by type (`.gd`, `.tscn`, `.tres`, `.gdshader`), `addons/` (which are third-party), existing tests (GUT `addons/gut`, gdUnit4 `addons/gdUnit4`, `test/`), versioned experiment folders.
- Existing `CLAUDE.md`, `AGENTS.md`, `@ack/`, `.claude/` content (never overwrite; see step 4).
- Branches (`develop` present?), editor hints (external editor settings, `.vscode/`), Godot binary for the gate (`.claude/ack/tools/ack-doctor` notes it; `ack-godot-check --no-import --all` prints SKIP when missing). If no binary is reachable, say so prominently in the hand-off and in the plan's open items (the user must set `GODOT` or `git config ack.godot`; never download it).
- `.godot/` ignored by git (`ack-git status` must not list it).
- The kit version (`@ack/.kit-version`).

Show the findings in a short list and mark each as detected or unknown.

## 2. Assess maturity
From the preflight evidence classify the project and show the classification with its evidence:
- **Clean slate**: few or no scripts and scenes, no tests, short or empty git history, no existing docs, default layout.
- **Mature**: clear structure and addons, substantial code, history with visible conventions (branches, commit style), existing docs or tests.
- **Mixed**: anything between.
Ask the user to confirm or override ("Clean slate" / "Mature" / "Mixed") with AskUserQuestion; the override wins.

## 3. Interview
Questions and options come from `questions.md` (next to this file); follow its rules exactly (verbatim wording, only the Recommended option adapts, at most 3 "Extra:" questions after the standard set).

First question, always:
- **Clean slate** -> "How would you like to approach the bootstrap?": "Semi-automatic: defaults, I confirm only the key choices (Recommended)" / "Fully automatic: defaults, open items for the rest" / "Full interview". When the user is waiting on a task (the orchestrator kept one), recommend "Fully automatic" instead.
- **Mature / Mixed** -> show a bulleted pre-scan overview (Godot version, addons, architecture, code style, tests, git practices, forbidden areas, each marked detected or unknown; policy items per the rule below), then ask: "Record this as the architecture guidelines?": "Record as is (Recommended)" / "Customise section by section" / "Full interview".

Modes:
- **Full interview**: ask every question in `questions.md`.
- **Customise section by section**: per section show the detected value and ask confirm / edit / skip; use the bank's options for "edit".
- **Topics (Mature / Mixed only).** From the scan, propose candidate capability topics (e.g. `npc-ai`, `camera-work`, `dialogues`, `character-navigation`, `save-system`, `gfx-shaders`) inferred from addons, autoloads, `class_name`s and folder names; name capabilities, never technologies. Ask once: "Create architecture topic files?": "None (Recommended for small projects)" / "Selected" / "All detected". Clean-slate projects get none.
- **Policy items are never inferred.** Forbidden areas, canonical version/location and test scope are choices, not facts. In the overview show them as "not detected; kit defaults only" (candidates such as a third-party folder may be mentioned as a question, never recorded as a rule).
- **Record as is** writes only items marked detected. Anything unknown or "needs confirm" becomes an open item, except policy items that affect agent behaviour (forbidden areas, canonical version): ask those as one-off questions from `questions.md`.
- **Semi-automatic / Record as is**: ask only the **always** questions (`Q-purpose`, `Q-verified`) plus any question whose answer is unknown after the scan.
- **Fully automatic**: ask only the **always** questions; use the Recommended option for the rest and list them as assumptions in the plan.

Whatever the mode, finish with a confirmation screen summarising what will be written (placeholders and assumptions) and wait for approval before step 4. Never write without it. In Fully automatic mode the screen asks once for everything: "Write, commit and merge the bootstrap?" ("Yes (Recommended)" / "Write and commit, do not merge" / "Let me review first"); "Yes" covers step 4 and the commit and merge in step 6.

## 4. Fill in
The files already exist from step 0. Edit them in place; never overwrite user content without showing a diff and asking. Each generated file that still has an instruction comment block: follow it exactly (including its scan method), then delete the block.
- `@ack/ARCHITECTURE.md` (scan the code base as the comment describes; the preflight is only the start).
- `@ack/architecture/<topic>.md` for each chosen topic (copy `.claude/ack/templates/architecture-topic.md.tmpl`; follow its instruction block; unknowns stay `TODO`, never guessed), then `.claude/ack/tools/ack-arch index --write` to fill the Topics block of `@ack/ARCHITECTURE.md`. Keep `ARCHITECTURE.md` to the project-wide map; move per-capability detail into topics.
- `@ack/DECISIONS.md` (harvest decisions from the listed evidence sources, mark unconfirmed ones, confirm with the user at the end of the interview).
- `CLAUDE.md`: replace `{{purpose}}`, `{{ide}}`, `{{language}}`, `{{test_policy}}`, `{{project_rules}}` (and `{{godot_version}}` if the installer could not read it) from the interview (or recorded assumptions) and delete the leading comment. Leave the kit block untouched.
- `@ack/plans/agentic-configuration.plan.md`: replace `{{open_questions}}` (and `{{godot_version}}` if left).
- project-specific rules in `@ack/local/rules/<kit-rule>.md` (extends a kit rule) or `.claude/rules/<name>.md` (new, path-scoped) only if the project needs rules beyond the kit's (keep them in the project, never in the kit).
- Finish by confirming no `{{...}}` or instruction comment remains (grep for `{{`, `INSTRUCTIONS FOR THE AGENT`, `Populate from preflight`, and lines starting with a `<...>` template placeholder such as `<One paragraph` in `@ack/`; on a clean slate write what is true, e.g. "No scripts yet."). `.claude/ack/templates/plan.md.tmpl` is the format for future feature plans.

## 5. Constraints
- Do not touch `project.godot`, `.godot/`, `*.import`, `*.uid`, `addons/`, or the kit directory (bootstrap changes no settings; later tasks use `ack-project-settings`).
- Do not run the game or `@tool` code; the gate (`ack-godot-check`) is fine.
- Do not merge or push; commit to the task branch only if the user agrees.

## 6. Hand-off
Bootstrap counts as done only when `@ack/bootstrap-done` is on `develop`. After the user confirms the result: create `@ack/bootstrap-done` (one line: kit version and date), commit everything on `ack/chore/ack-bootstrap` if the user agrees, then **offer** the merge (skip the offer when the user already said "Yes" on the Fully automatic screen): `.claude/ack/tools/ack-integrate --user-requested --strategy squash -m "<end-result summary>"` (run it only if the user says yes). If the user declines, tell them that `ack-git` refuses all other work until the branch is merged. Then run `.claude/ack/tools/ack-doctor` and report its verdict.

If the orchestrator kept a task from the user, continue with it now (plan per `CLAUDE.md`). End by pointing the user to `@ack/plans/agentic-configuration.plan.md` and report what is verified versus assumed. If a verification gate ran, report it as "loads and compiles, not play-tested".

Project extension: if `@ack/local/skills/ack-bootstrap.md` exists, read and apply it; project rules win over kit defaults.
