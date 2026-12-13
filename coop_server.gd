extends SceneTree

const Session := preload("res://coop_session.gd")

func _initialize() -> void:
	var session := Session.new()
	root.add_child(session)
	var result := session.listen(8777)
	if result != OK:
		printerr("Could not start Blackward session: ", error_string(result))
		quit(1)
	else:
		print("Blackward co-op connection prototype listening on 127.0.0.1:8777")
