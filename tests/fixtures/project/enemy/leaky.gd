extends Node


func _ready() -> void:
	var fs := EditorInterface.get_resource_filesystem()  # editor-only at runtime
	print(fs)
