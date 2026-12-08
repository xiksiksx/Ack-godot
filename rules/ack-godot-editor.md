---
paths:
  - "addons/**"
  - "**/editor/**"
---
# Godot editor tooling (ACK kit)

- Editor plugins live under `addons/<name>/` with a `plugin.cfg`; enabling one means adding it to `[editor_plugins]` in `project.godot`; do that only when the user asked for the plugin (it runs editor code), then run `ack-godot-check`.
- Editor scripts start with `@tool`; guard editor-only behaviour with `if Engine.is_editor_hint():` so the same script also works at runtime.
- Runtime scripts must not reference editor classes (`EditorInterface`, `EditorPlugin`, `EditorUndoRedoManager`, ...): exported games do not contain them. Check with `.claude/ack/tools/ack-editor-refs`.
- Use `EditorUndoRedoManager` for changes to edited scenes so the user can undo them.
- Third-party addons (installed from the Asset Library or a git submodule) are not edited by agents; patch requests go to the user.
- Running `@tool` code or an `EditorScript` changes the open project: ask the user first.
- After edits, run the verification loop from `CLAUDE.md`.

Project extension: if `@ack/local/rules/ack-godot-editor.md` exists, read and apply it; project rules win over kit defaults.
