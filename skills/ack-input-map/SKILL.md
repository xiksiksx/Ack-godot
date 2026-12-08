---
name: ack-input-map
description: Add or change input actions (keyboard, mouse, gamepad), autoloads, layer names or the main scene in project.godot
---
`project.godot` is editable; for these settings prefer `.claude/ack/tools/ack-project-settings`, which writes Godot's format (input events especially). Direct edits are fine for simple keys; keep `[section]` order and `key=value` without spaces.

1. Read the current state: `.claude/ack/tools/ack-project-settings input list` (and `show autoload`, `show application`).
2. Input actions: one named action per gameplay verb (`move_left`, `jump`, `fire`), `snake_case`. Give each keyboard and gamepad events, e.g.
   `ack-project-settings input add move_left key:A key:Left joyaxis:lx- joy:dpad_left`
   `ack-project-settings input add jump key:Space joy:a`
   `key:` is the physical key (layout independent, right for WASD); `keylabel:` only for keys chosen by their printed letter (shortcuts like `keylabel:Z` for undo). Stick actions get `--deadzone 0.2` unless the plan says otherwise. Do not redefine built-in `ui_*` actions unless asked: that replaces their defaults.
3. Code reads actions by name (`Input.get_axis("move_left", "move_right")`, `event.is_action_pressed("jump")`); no raw keycodes in gameplay code.
4. Autoloads need the user's OK first. Then: `ack-project-settings autoload add GameState res://autoload/game_state.gd` (the file must exist; use the PascalCase name the code uses). Main scene: `ack-project-settings main-scene res://main.tscn`. Physics/render layer names: `ack-project-settings layer 2d_physics 1 player`.
5. Run `.claude/ack/tools/ack-godot-check` (scripts using the new autoload or actions must load), then commit `project.godot` with the slice that uses it.
6. Hand-off: list the actions with their keys/buttons so the user knows the controls.

If the project is locked (`git config ack.projectSettings readonly`), every step above is a user step.

Project extension: if `@ack/local/skills/ack-input-map.md` exists, read and apply it; project rules win over kit defaults.
