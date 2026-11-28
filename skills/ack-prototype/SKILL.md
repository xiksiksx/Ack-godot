---
name: ack-prototype
description: Settle an empirical Godot question (API semantics, physics behaviour, a performance guess) with a throwaway headless sketch instead of guessing or asking
---
Use when the answer to a question is observable rather than a decision for the user.

1. State the question and the observation that would answer it.
2. Write the smallest sketch that produces that observation, outside the feature code: one script in `.ack/sketch/` (ignored by git) that `extends SceneTree` (or `MainLoop`), does the work in `_init()` or over a few frames in `_process`, `print`s the result and calls `quit()`. Never touch feature scripts or scenes.
3. Ask the user once before running it (running code is a "ask first" tier), then run it headless: `"$GODOT" --headless --path <project> --script <absolute path to the sketch>` (binary as in `ack-godot-check`; if the engine refuses a path outside the project, copy the sketch to `<project>/.godot/ack/` and use `res://.godot/ack/<name>.gd`). Read the answer from the output.
4. Report the answer as "sketch-observed, not play-tested", with the evidence (the printed lines). Delete the sketch afterwards; keep it out of the branch unless the user asks to commit it.

If the question is a preference or design choice, ask the user instead.

Project extension: if `@ack/local/skills/ack-prototype.md` exists, read and apply it; project rules win over kit defaults.
