extends SceneTree
## One-shot real WebSocket clients for protocol rejection and acknowledged leaving.
const Room := preload("res://shared_room.gd")
class CheckClient extends Room:
	var check_mode := "leave"
	func request_entry() -> void:
		var version := ROOM_VERSION-1 if check_mode=="version" else ROOM_VERSION
		var requested_map := ("wards" if room_map=="field" else "field") if check_mode=="map" else room_map
		enter_room.rpc_id(1,version,requested_map,"")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var options := {"map":"wards","url":"ws://127.0.0.1:19177"}
	var mode := "leave"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--check-map="): options.map = arg.get_slice("=",1)
		if arg.begins_with("--check-url="): options.url = arg.trim_prefix("--check-url=")
		if arg.begins_with("--check-mode="): mode = arg.get_slice("=",1)
	var room := CheckClient.new()
	room.name = "SharedRoom"
	room.local_options = options
	room.check_mode = mode
	root.add_child(room)
	current_scene = room
	var deadline := Time.get_ticks_msec()+15000
	while room.connecting and Time.get_ticks_msec()<deadline: await process_frame
	if mode=="leave":
		assert(room.joined,"One-shot client must join before leaving")
		await create_timer(.2).timeout
		await room.return_to_menu()
		assert(room.leave_acknowledged,"Deliberate leave must receive server acknowledgement")
		print("EDGE PASS acknowledged leave")
	else:
		var expected := "Update required" if mode=="version" else "Wrong room"
		if room.joined or not room.network_label.text.begins_with(expected):
			printerr("EDGE FAIL ",mode," joined=",room.joined," connecting=",room.connecting," url=",room.room_url," message=",room.network_label.text)
			quit(1)
			return
		await create_timer(.4).timeout
		assert(room.network_label.text.begins_with(expected),"Close signal must not replace rejection")
		print("EDGE PASS ",mode," rejection: ",room.network_label.text)
	if is_instance_valid(current_scene): current_scene.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()
