extends SceneTree
## Close a menu while status requests are active or finishing. No server needed.
const Probe := preload("res://room_probe.gd")
const Rooms := preload("res://shared_rooms.gd")
const LOCAL_ENDPOINT := "ws://127.0.0.1:1"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func check_released(paths: Array, fallback: MultiplayerAPI) -> void:
	for path: NodePath in paths:
		check(get_multiplayer(path)==fallback,"Removed probe scope must use the default API: "+str(path))

func run() -> void:
	var fallback := get_multiplayer()
	var probe = Probe.new()
	root.add_child(probe)
	probe.start(LOCAL_ENDPOINT,"field")
	var first_path: NodePath = probe.scope.get_path()
	check(get_multiplayer(first_path)!=fallback,"Active probe must have an isolated API")
	probe.cancel()
	probe.cancel()
	check_released([first_path],fallback)
	probe.start(LOCAL_ENDPOINT,"wards")
	var second_path: NodePath = probe.scope.get_path()
	check(get_multiplayer(second_path)!=fallback,"Restarted probe must register its new scope")
	root.remove_child(probe)
	probe.cancel()
	check_released([first_path,second_path],fallback)
	probe.free()
	await process_frame

	var previous_field := OS.get_environment("BLACKWARD_FIELD_ROOM_URL")
	var previous_wards := OS.get_environment("BLACKWARD_WARDS_ROOM_URL")
	OS.set_environment("BLACKWARD_FIELD_ROOM_URL",LOCAL_ENDPOINT)
	OS.set_environment("BLACKWARD_WARDS_ROOM_URL",LOCAL_ENDPOINT)
	for finish_first in [false,true]:
		var owner := Node.new()
		owner.name = "ProbeMenu"
		root.add_child(owner)
		var rooms = Rooms.new()
		owner.add_child(rooms)
		rooms.set_active(true)
		var paths: Array = []
		check(rooms.probes.size()==2,"Both room status probes start")
		for active_probe in rooms.probes.values():
			var path: NodePath = active_probe.scope.get_path()
			paths.append(path)
			check(get_multiplayer(path)!=fallback,"Each menu probe has an isolated API")
		if finish_first:
			# Completion queues probe deletion and deferred cancel. Close the
			# parent before either runs, matching an immediate menu transition.
			rooms.probes["field"].finish({"online":true,"players":0,"capacity":3,"phase":"waiting"})
		root.remove_child(owner)
		rooms.set_active(false)
		check_released(paths,fallback)
		owner.free()
		await process_frame
		check_released(paths,fallback)
	OS.set_environment("BLACKWARD_FIELD_ROOM_URL",previous_field)
	OS.set_environment("BLACKWARD_WARDS_ROOM_URL",previous_wards)
	await process_frame
	if failures==0:
		print("PROBE LIFECYCLE PASS: repeated cancellation, restart, parent removal, completion race, no stale multiplayer scopes.")
	quit(int(failures>0))
