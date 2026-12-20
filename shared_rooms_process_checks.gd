extends SceneTree
const Map := preload("res://hud_map.gd")
## Local multi-process QA driver. Excluded from releases; commands are files,
## never gameplay RPCs. Use only with the isolated check-shared-rooms.py runner.
var game: Node3D
var folder := ""
var role := "client"
var map_name := "wards"
var endpoint := ""
var last_command := -1
var report_time := 0.0
var target_index := -1

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--check-folder="): folder = argument.trim_prefix("--check-folder=")
		elif argument.begins_with("--check-role="): role = argument.trim_prefix("--check-role=")
		elif argument.begins_with("--check-map="): map_name = argument.trim_prefix("--check-map=")
		elif argument.begins_with("--check-url="): endpoint = argument.trim_prefix("--check-url=")
	assert(not folder.is_empty())
	call_deferred("run")

func run() -> void:
	if role == "client":
		set_meta("shared_room_options",{"map":map_name,"url":endpoint})
	change_scene_to_file("res://shared_room.tscn")
	await scene_changed
	game = current_scene
	while true:
		game = current_scene
		if not is_instance_valid(game) or not game.is_inside_tree():
			await process_frame
			continue
		var file := FileAccess.open(folder+"/command.json",FileAccess.READ)
		if file:
			var command = JSON.parse_string(file.get_as_text())
			file.close()
			if command is Dictionary and int(command.get("seq",-1)) > last_command:
				last_command = int(command.seq)
				if command.get("action","") == "stop": break
				if command.get("action","") == "leave":
					await game.return_to_menu()
					break
				apply_command(command)
		if is_instance_valid(game) and game.is_inside_tree(): write_report()
		await create_timer(.15).timeout
	if is_instance_valid(game): game.queue_free()
	await process_frame
	await create_timer(.3).timeout
	quit()

func vector(value: Array) -> Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

func packed(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func apply_command(command: Dictionary) -> void:
	match str(command.action):
		"move":
			key(KEY_W,bool(command.get("forward",false)))
			key(KEY_S,bool(command.get("back",false)))
			key(KEY_A,bool(command.get("left",false)))
			key(KEY_D,bool(command.get("right",false)))
		"fire":
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = bool(command.pressed)
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		"aim":
			var at := vector(command.position)
			var offset: Vector3 = at-game.camera.global_position
			game.player.rotation.y = atan2(-offset.x,-offset.z)
			game.pitch = atan2(offset.y,Vector2(offset.x,offset.z).length())
			game.weapon = 1
		"pause": game.pause_run()
		"reconnect": game.reconnect_room()
		"disconnect":
			game.wire.close()
			game.disconnected("Test connection interruption")
		"use":
			key(KEY_E,true)
			key(KEY_E,false)
		"freeze":
			for enemy in game.enemies:
				enemy.set_physics_process(false)
				enemy.active = false
			if game.field_mode: game.level.hares.set_suspended(true)
		"position":
			var member: Dictionary = game.teammates[int(command.peer)]
			member.body.position = vector(command.position)
			member.body.velocity = Vector3.ZERO
		"down":
			game.teammates[int(command.peer)].hp = 0.
		"inventory":
			var member: Dictionary = game.teammates[int(command.peer)]
			member.ammo = [17,83]
			member.hp = 63.0
		"target":
			var member: Dictionary = game.teammates[int(command.peer)]
			var at: Vector3 = member.body.position-member.body.basis.z*4
			game.spawn_enemy(game.current_ward,at,0)
			target_index = game.enemies.size()-1
			var enemy: CharacterBody3D = game.enemies.back()
			enemy.active = false
			enemy.set_physics_process(false)
			enemy.hp = 25.0
		"clear_ward":
			for enemy in game.enemies:
				if enemy.ward == game.current_ward and not enemy.dead: enemy.damage(9999)
		"wipe":
			for member: Dictionary in game.teammates.values(): member.hp = 0.0

func write_report() -> void:
	var report := {"role":role,"command":last_command,"joined":bool(game.get("joined")),"state":game.state,
		"peer":game.multiplayer.get_unique_id(),"ward":game.current_ward,"kills":game.kills,
		"ammo":game.ammo,"health":game.health,"elapsed":game.elapsed,"position":packed(game.player.position),
		"message":game.network_label.text,"generation":game.generation,"avatars":game.avatars.keys(),
		"powered":bool(game.level.powered) if game.field_mode else false,"members":{},"target":{}}
	var map_teammates := []
	for marker: Dictionary in Map.teammates(game):
		map_teammates.append({"id":marker.id,"number":marker.number,"position":[marker.position.x,marker.position.y],"hp":marker.hp})
	report.map_teammates = map_teammates
	report.revive = game.hud.revive_feedback() if not game.dedicated else {}
	for id: int in game.teammates:
		var member: Dictionary = game.teammates[id]
		report.members[str(id)] = {"position":packed(member.body.position),"hp":member.hp,"ammo":member.ammo}
	if target_index >= 0 and target_index < game.enemies.size():
		var enemy: CharacterBody3D = game.enemies[target_index]
		report.target = {"position":packed(enemy.position+Vector3.UP*1.2),"dead":enemy.dead,"hp":enemy.hp}
	if not game.field_mode:
		report.trigger = packed(game.level.rooms[game.current_ward].trigger)
		report.gates = game.gates.map(func(gate): return gate.position.y)
	else:
		report.breaker = packed(game.level.BREAKER+Vector3(0,0,1))
	var file := FileAccess.open(folder+"/report.json",FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(report))
