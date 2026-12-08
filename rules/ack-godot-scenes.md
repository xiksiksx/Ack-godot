---
paths:
  - "**/*.tscn"
  - "**/*.tres"
---
# Godot text scenes and resources (ACK kit)

`.tscn`/`.tres` (format=3, Godot 4) are text, but the editor owns them. Edit them only for a narrow slice (normally through `ack-scene-author`), and verify every edit with `.claude/ack/tools/ack-scene-check <files>` and `.claude/ack/tools/ack-godot-check <files>`.

File layout, in this order:
1. Header: `[gd_scene format=3 uid="uid://..."]` or `[gd_resource type="Resource" script_class="X" format=3 uid="uid://..."]`. Keep the existing `uid`; `load_steps` is optional, leave it as is (do not add it to new files).
2. `[ext_resource type="Script" uid="uid://..." path="res://player.gd" id="1_abcde"]` lines: files the scene uses.
3. `[sub_resource type="CircleShape2D" id="CircleShape2D_abcde"]` blocks: embedded resources, declared before the nodes that use them, each followed by its properties.
4. `[node ...]` sections: the root first (no `parent`), then children; a node's `parent` must be declared above it. `parent="."` means the root; deeper parents are paths from the root (`parent="Body/Arm"`).
5. `[connection signal="pressed" from="Button" to="." method="_on_button_pressed"]` lines at the end.
6. A `.tres` has `[resource]` with the properties after its ext/sub resources.

Rules:
- Ids: every `ExtResource("id")`/`SubResource("id")` must be declared in the same file. New ids: any unique string; follow the file's style (`"3_k2x9a"` for ext, `"BoxShape3D_k2x9a"` for sub). Never renumber existing ids.
- uids: never invent `uid://` values. On a new `[ext_resource]`, copy the uid from the target (its scene header, or its `.uid`/`.import` sidecar, or `ack-godot-refs` output); if there is none, omit `uid=` and keep `path=` (Godot fills it in on the next save). A new scene file gets no `uid` in its header; the editor assigns one.
- Values use Godot's text syntax: `Vector2(1, 2)`, `Vector3(0, 1, 0)`, `Color(1, 0.5, 0, 1)`, `Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)`, `NodePath("../Target")`, `&"StringName"`, `PackedStringArray("a", "b")`, `ExtResource("1_abcde")`. Properties equal to their default are omitted by the editor; do not add them.
- Node properties: `script = ExtResource("1_abcde")`, `groups=["enemies"]` in the header, `unique_name_in_owner = true` for `%Name` access. Instanced scenes: `[node name="Enemy" parent="." instance=ExtResource("2_xyz")]` without `type`; overrides of the instance's properties go below it.
- Inherited scenes (`[node name="X" instance=ExtResource(...)]` as root) and editable children are fragile: change only overridden properties; anything structural goes to the user.
- Renaming or moving a node breaks `$Path`/`get_node` in scripts, `NodePath` properties, `[connection]` lines and AnimationPlayer tracks: find them (`ack-godot-refs`, Grep for the old path) and fix them in the same slice, or do not rename.
- Never edit binary `.scn`/`.res`, `.import`/`.uid` sidecars or `.godot/`. `project.godot` follows the orchestrator rules (Godot format, `ack-godot-check` after each change).

Minimal new scene (root Node2D with a script):
```
[gd_scene format=3]

[ext_resource type="Script" path="res://enemy/enemy.gd" id="1_enemy"]

[node name="Enemy" type="CharacterBody2D"]
script = ExtResource("1_enemy")
```

Project extension: if `@ack/local/rules/ack-godot-scenes.md` exists, read and apply it; project rules win over kit defaults.
