extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var endpoint := ""
	var map_name := "wards"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--check-url="): endpoint = argument.trim_prefix("--check-url=")
		if argument.begins_with("--check-map="): map_name = argument.trim_prefix("--check-map=")
	var probe = load("res://room_probe.gd").new()
	root.add_child(probe)
	probe.start(endpoint,map_name)
	var status: Dictionary = await probe.completed
	print("PROBE "+JSON.stringify(status))
	probe.queue_free()
	await process_frame
	quit()
