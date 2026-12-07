extends Node
## Isolated, lightweight status connection. Never constructs a world or admits a player.
signal completed(info: Dictionary)
const Room := preload("res://shared_room.gd")
var scope: Node
var room: Node3D
var deadline := 0
var requested_map := ""
var finished := false

func start(url: String,map: String) -> void:
	cancel()
	finished = false
	requested_map = map
	scope = Node.new()
	add_child(scope)
	get_tree().set_multiplayer(SceneMultiplayer.new(),scope.get_path())
	room = Room.new()
	room.name = "SharedRoom"
	room.status_probe = true
	room.local_options = {"map":map,"url":url}
	room.probe_completed.connect(finish)
	deadline = Time.get_ticks_msec()+6500
	scope.add_child(room)
	set_process(true)

func _process(_dt: float) -> void:
	if not finished and deadline>0 and Time.get_ticks_msec()>deadline:
		finish({"online":false,"players":0,"capacity":3,"phase":"offline","progress":"","restart_in":0.,"error":"Room offline","map":requested_map})

func finish(info: Dictionary) -> void:
	if finished: return
	finished = true
	set_process(false)
	completed.emit(info)
	call_deferred("cancel")

func cancel() -> void:
	set_process(false)
	deadline = 0
	if is_instance_valid(scope):
		# Remove the custom API before deleting its subtree.
		get_tree().set_multiplayer(null,scope.get_path())
		scope.queue_free()
	scope = null
	room = null

func _exit_tree() -> void:
	if is_instance_valid(scope) and is_inside_tree(): get_tree().set_multiplayer(null,scope.get_path())
