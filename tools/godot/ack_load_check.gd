# ACK load check, run by ack-godot-check:
#   godot --headless --path <project> --script res://.godot/ack/ack_load_check.gd -- [--no-instantiate] <res://path>...
# Loads every given script/scene/resource. For scenes it also instantiates them (without adding them to the
# tree, so _ready does not run) and frees the instance. Prints one ACK-OK/ACK-FAIL line per path and quits
# with exit code 1 when anything failed. Engine errors (parse errors, missing dependencies) appear on stderr and
# are collected by the wrapper.
extends SceneTree


# _initialize, not _init: autoload singletons are registered after _init, so checking there reports
# false "Identifier not found: <Autoload>" errors for every script that uses an autoload.
func _initialize() -> void:
	var paths: PackedStringArray = OS.get_cmdline_user_args()
	var instantiate := true
	var failed := 0
	for p in paths:
		if p == "--no-instantiate":
			instantiate = false
			continue
		failed += _check(p, instantiate)
	print("ACK-DONE checked=%d failed=%d" % [paths.size(), failed])
	quit(1 if failed > 0 else 0)


func _check(path: String, instantiate: bool) -> int:
	if not ResourceLoader.exists(path):
		print("ACK-FAIL %s does not exist" % path)
		return 1
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if res == null:
		print("ACK-FAIL %s did not load" % path)
		return 1
	# Script parse/compile errors are printed by the engine (SCRIPT ERROR / Parse Error) and counted by the wrapper.
	if res is PackedScene and instantiate:
		var node: Node = (res as PackedScene).instantiate()
		if node == null:
			print("ACK-FAIL %s did not instantiate" % path)
			return 1
		node.free()
	print("ACK-OK %s" % path)
	return 0

