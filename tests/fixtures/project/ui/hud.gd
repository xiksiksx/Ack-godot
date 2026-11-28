extends CanvasLayer


func _ready() -> void:
	if Engine.is_editor_hint():
		EditorInterface.get_editor_settings()
	$Score.text = str(Game.score)
