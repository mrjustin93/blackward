extends Node
## Isolated, lightweight status connection. Never constructs a world or admits a player.
signal completed(info: Dictionary)
const Room := preload("res://shared_room.gd")
var scope: Node
var room: Node3D
var registered_tree: SceneTree
var registered_path := NodePath()
var deadline := 0
var requested_map := ""
var finished := false

func start(url: String,map: String) -> void:
	cancel()
	finished = false
	requested_map = map
	scope = Node.new()
	add_child(scope)
	registered_tree = get_tree()
	registered_path = scope.get_path()
	registered_tree.set_multiplayer(SceneMultiplayer.new(),registered_path)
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
	# Children may already be detached when a parent closes its menu. Release
	# the original registration without asking a detached node for its tree/path.
	var tree := registered_tree
	var path := registered_path
	registered_tree = null
	registered_path = NodePath()
	if is_instance_valid(tree) and not path.is_empty():
		tree.set_multiplayer(null,path)
	if is_instance_valid(scope) and not scope.is_queued_for_deletion():
		scope.queue_free()
	scope = null
	room = null

func _exit_tree() -> void:
	cancel()
