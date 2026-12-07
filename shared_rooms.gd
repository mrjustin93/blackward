extends Node

# Menu-only status requests never enter the game or occupy one of its slots.
signal changed(map: String)
const MAPS := ["wards", "field"]
const URLS := {"wards":"wss://blackward.saganweb.com/rooms/wards", "field":"wss://blackward.saganweb.com/rooms/field"}
var active := false
var refresh_in := 0.0
var statuses: Dictionary = {}
var probes: Dictionary = {}

static func endpoint(map: String) -> String:
	var override := OS.get_environment("BLACKWARD_%s_ROOM_URL" % map.to_upper()).strip_edges()
	return override if not override.is_empty() else str(URLS.get(map,""))

func info(map: String) -> Dictionary:
	return statuses.get(map,{"online":false,"checking":true,"players":-1,"capacity":3,"phase":"waiting","progress":"Checking the room…","error":""})

func set_active(value: bool) -> void:
	if value == active: return
	active = value
	if active:
		refresh_in = 5.0
		for map: String in MAPS: request(map)
	else:
		for probe in probes.values():
			probe.cancel()
			probe.queue_free()
		probes.clear()

func _process(delta: float) -> void:
	if not active: return
	refresh_in -= delta
	if refresh_in <= 0:
		refresh_in = 5.0
		for map: String in MAPS: request(map)

func request(map: String) -> void:
	if not active or probes.has(map) or not MAPS.has(map): return
	var status := info(map).duplicate()
	status.checking = true
	statuses[map] = status
	changed.emit(map)
	var probe: Node = load("res://room_probe.gd").new()
	probes[map] = probe
	add_child(probe)
	probe.completed.connect(received.bind(map),CONNECT_ONE_SHOT)
	probe.start(endpoint(map),map)

func received(result: Dictionary, map: String) -> void:
	if not active or not probes.has(map): return
	var probe: Node = probes[map]
	probes.erase(map)
	probe.queue_free()
	var status := result.duplicate()
	status.checking = false
	status.capacity = 3
	if bool(status.get("online",false)):
		status.players = clampi(int(status.get("players",0)),0,3)
	else:
		status.players = -1
	statuses[map] = status
	changed.emit(map)

func _exit_tree() -> void:
	set_active(false)
