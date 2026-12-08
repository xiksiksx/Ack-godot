# CLAUDE.md (ack-godot kit repo)

This repo **is** the kit, not a project using it. To run the orchestrator here, link it to itself (`bin/ack-link`); `.claude/*` then points at its own `agents/`, `skills/`, `tools/`, …

## Maintainer mode
- Enabled only by the user: `git config ack.maintainer true` (local, never committed). Agents must never set it.
- Effect (`hooks/ack-git-guard.py`, `maintainer_mode()`): when the repo top-level is the kit, kit files become editable **except guardrails**: `tools/`, `hooks/`, `.git/`, `.githooks/`, `.claude/ack/`, `.claude/settings*.json` and the kit root itself. Without the flag the whole kit stays read-only for agents, as in every linked project.
- Guardrail edits need explicit user approval at the time, every time.
- The bootstrap gate does not apply to the kit; the user waives it once: `git config ack.bootstrapWaived true`.

## Rules
- Git: `.claude/ack/tools/ack-git` only; task branches from `develop` (`ack/<type>/<slug>`); merge only on explicit user request via `.claude/ack/tools/ack-integrate --user-requested`. Plans: `.claude/ack/tools/ack-plan`.
- Every kit change reaches all linked projects at once: bump `VERSION` (semver; breaking = major), add a migration note to `README.md` when projects need an action, and try it on a scratch Godot project before real ones.
- Kit design decisions live in `@ack/DECISIONS.md`.
- Agent, skill and rule texts are English; keep them short and imperative. New tools get a test in `tests/` and an entry in `tests/run-all.sh`.

## Verification gate
```bash
tests/run-all.sh    # agents, guard, plan, arch, review-diff, worktree, install, godot-tools, godot-check, project-settings + bash -n + py_compile
```
