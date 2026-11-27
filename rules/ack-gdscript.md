---
paths:
  - "**/*.gd"
---
# GDScript conventions (ACK kit)

- Static typing everywhere the project uses it: typed variables (`var speed: float = 4.0`, `:=` when the type is obvious), typed parameters and return types (`-> void`). Typed arrays/dictionaries (`Array[Node2D]`) for collections of one type.
- Inspector values: `@export` (with `@export_range(min, max, step, "suffix:m/s")` or `@export_group` where it helps); no public mutable state other code pokes at. Constants in `UPPER_SNAKE_CASE`, files and functions in `snake_case`, classes (`class_name`) in `PascalCase`.
- Node references: `@onready var x: Type = $Path` or `%UniqueName`, cached once; never `get_node()`/`$Path`/`find_child()` inside `_process`/`_physics_process`.
- Physics: movement and forces in `_physics_process(delta)`; `CharacterBody*` moves with `velocity` + `move_and_slide()`; `RigidBody*` is driven by forces/impulses or `_integrate_forces`, never by setting `position`. Read input in `_unhandled_input`/`_input` or poll with `Input.is_action_*` using actions from the input map, never hard-coded keys.
- `delta` is seconds; multiply rates by it. Keep units explicit in names or export hints (`speed_mps`, `angle_rad`; `deg_to_rad()` at the boundary).
- No per-frame allocations in hot loops (no new arrays/dictionaries/strings, no `str()` formatting for logs) when avoidable.
- Signals: declare with typed parameters (`signal health_changed(new_value: int)`), connect in code with callables (`button.pressed.connect(_on_pressed)`), emit with `health_changed.emit(v)`. Prefer signals up, calls down.
- Lifetime: `queue_free()` for nodes in the tree; check `is_instance_valid()` after `await` when the node may be gone.
- Editor-only API (`EditorInterface`, `EditorPlugin`, ...) only in `@tool` scripts guarded by `Engine.is_editor_hint()` or under `addons/`; check with `.claude/ack/tools/ack-editor-refs`.
- Prefer built-in nodes (Timer, Tween via `create_tween()`, AnimationPlayer, NavigationAgent) over hand-rolled equivalents.
- `##` doc comments for `class_name` scripts and exported properties; no comments that restate the code.
- Keep code in the folder/version it belongs to; do not edit older versions (see `CLAUDE.md`).
- After edits, run the verification loop from `CLAUDE.md` (`.claude/ack/tools/ack-godot-check`).

Project extension: if `@ack/local/rules/ack-gdscript.md` exists, read and apply it; project rules win over kit defaults.
