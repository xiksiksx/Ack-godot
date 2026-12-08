---
name: ack-export
description: Export the game headlessly (Windows .exe, Linux, macOS, Web, Android) with export presets managed by the kit tool
---
Exports go only through `.claude/ack/tools/ack-export` (never raw `godot --export-*`, never Edit/Write on `export_presets.cfg`).

1. Pre-checks: `.claude/ack/tools/ack-godot-check` passes (a broken script exports a broken game). `/build/` is in `.gitignore` (add it on the task branch if missing).
2. Templates: `.claude/ack/tools/ack-export templates`. `missing` is a **user** step (Editor > Manage Export Templates > Download and Install); stop and tell the user. Never download templates or Godot yourself. `SKIP` = no Godot binary: tell the user, as for the gate.
3. Presets: `.claude/ack/tools/ack-export list`. Add missing ones: `ack-export add windows` (also `linux`, `macos`, `web`, `android`; `--name`, `--path build/<platform>/<file>`). Desktop presets embed the .pck in the binary. Commit `export_presets.cfg` (it holds no secrets; Godot keeps passwords in `.godot/export_credentials.cfg`).
4. Build: `ack-export run <preset>` or `ack-export run all` (`--debug` for a debug build). Each preset prints `PASS` with the file and size, or `FAIL` with the first errors (full log `.ack/export-<preset>.log`). Fix project errors; preset problems the tool cannot set (signing, icons, Android SDK/keystore, macOS notarization) are **user** steps in the editor's Export dialog.
5. Never commit `build/`. Report each build as "exported, not play-tested" with its path; the user runs it.

Project extension: if `@ack/local/skills/ack-export.md` exists, read and apply it; project rules win over kit defaults.
