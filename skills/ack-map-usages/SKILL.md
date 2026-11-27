---
name: ack-map-usages
description: Map where a symbol or concept is used with the explorer agent
---
Delegate a read-only search to the `ack-explorer` agent. Ask the user which symbol or concept to map if it was not given. Brief the explorer inline with: goal, search scope (default: the Godot project without `addons/` and `.godot/`; respect any version layout described in `CLAUDE.md`), the kit tools to use (`ack-godot-refs` for who references a script/scene/resource, `ack-scene-tree --has` for node types), and the report format (direct answer first, `path:line` for every claim, under 300 words). Remind it that literal matches miss signal connections in `.tscn` `[connection]` lines, `call()`/`callv()`/`has_method()` string calls, `NodePath`s and AnimationPlayer method tracks, and ask it to say what it could not find.

Project extension: if `@ack/local/skills/ack-map-usages.md` exists, read and apply it; project rules win over kit defaults.
