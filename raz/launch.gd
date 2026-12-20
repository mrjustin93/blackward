extends Control

# Keep older scene shortcuts pointing to the normal map selector.
func _ready() -> void:
	get_tree().set_meta("ui_selected_level",2)
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")
