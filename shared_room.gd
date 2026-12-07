extends "res://game.gd"
## One unattended authoritative room. All three player slots belong to clients.
signal probe_completed(info: Dictionary)
const ROOM_VERSION := 2
const TEAM_SIZE := 3
const RECONNECT_SECONDS := 30.0
const EMPTY_SECONDS := 35.0
const RESET_SECONDS := 8.0
var room_map := "field"
var dedicated := false
var hosting := false
var joined := false
var connecting := false
var leaving := false
var leave_acknowledged := false
var status_probe := false
var local_options: Dictionary = {}
var wire: MultiplayerPeer
var network_label := Label.new()
var teammates := {}
var avatars := {}
var reservations := {}
var token_by_peer := {}
var pending_peers := {}
var remote_people := {}
var remote_mobs := []
var remote_hares := []
var pickup_layout := []
var revive_time := {}
var team_checkpoint := {}
var field_checkpoint := {}
var ward_checkpoint := 0
var ward_checkpoint_stats := {}
var generation := 0
var host_phase := "waiting"
var spawn_sync := true
var pending_jump := false
var snapshot_time := 0.0
var reset_countdown := 0.0
var empty_elapsed := 0.0
var had_players := false
var reconnect_token := ""
var room_url := ""
var room_port := 18777
var breaker_operator: CharacterBody3D
var connection_started := 0
var room_stop_file := ""
var stop_poll := 0.0

func _ready() -> void:
	var options := local_options.duplicate()
	if options.is_empty() and not status_probe:
		options = get_tree().get_meta("shared_room_options",{})
		get_tree().remove_meta("shared_room_options")
	room_map = str(options.get("map",room_map))
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shared-room="):
			room_map = arg.get_slice("=",1)
			dedicated = true
		elif arg.begins_with("--room-stop-file="): room_stop_file = arg.substr(17)
	if room_map not in ["field","wards"]:
		push_error("Unknown shared room map: "+room_map)
		if dedicated: get_tree().quit(2)
		return
	field_mode = room_map=="field"
	room_port = 18777 if field_mode else 18778
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--room-port="): room_port = arg.get_slice("=",1).to_int()
	room_url = str(options.get("url","wss://blackward.saganweb.com/rooms/"+room_map))
	reconnect_token = str(options.get("token",get_tree().get_meta(token_key(),"")))
	hosting = dedicated
	if not status_probe:
		super()
		network_label.hide()
		add_child(network_label)
		begin_run()
		if dedicated:
			player.hide()
			player.collision_layer = 0
			player.collision_mask = 0
			player.position = Vector3(0,-1000,0)
			set_process_input(false)
			hud.hide()
			menu_ui.hide()
			state = "waiting"
		else:
			clear_local_enemies()
			state = "pause"
			sync_cursor()
	else:
		# The probe still owns its status label; keep no orphan CanvasItem alive.
		network_label.hide()
		add_child(network_label)
	open_network()

func token_key() -> String:
	return "shared_token_"+room_url.sha256_text()

func open_network() -> void:
	connecting = not dedicated
	var socket := WebSocketMultiplayerPeer.new()
	var result: Error
	if dedicated:
		if room_port<1 or room_port>65535:
			get_tree().quit(2)
			return
		result = socket.create_server(room_port,"127.0.0.1")
	else:
		result = socket.create_client(room_url)
	if result!=OK:
		disconnected("Room unavailable. Check your connection and try again.")
		if dedicated: get_tree().quit(2)
		return
	install_peer(socket)
	if dedicated: print("ROOM READY map=%s port=%d capacity=%d" % [room_map,room_port,TEAM_SIZE])

func install_peer(peer: MultiplayerPeer) -> void:
	wire = peer
	multiplayer.multiplayer_peer = peer
	# Godot's default forbids decoding remote Object instances; retain that default.
	multiplayer.allow_object_decoding = false
	multiplayer.peer_disconnected.connect(peer_left)
	if dedicated:
		joined = true
		multiplayer.peer_connected.connect(wait_for_guest)
	else:
		multiplayer.connected_to_server.connect(request_entry)
		multiplayer.connection_failed.connect(disconnected.bind("Room offline. Try again."))
		multiplayer.server_disconnected.connect(connection_lost)
		connection_started = Time.get_ticks_msec()
		network_label.text = "Connecting to "+room_title()+"…"

func room_title() -> String:
	return "The Field" if field_mode else "The Wards"

func request_entry() -> void:
	if status_probe: request_status.rpc_id(1,ROOM_VERSION,room_map)
	else: enter_room.rpc_id(1,ROOM_VERSION,room_map,reconnect_token)

func wait_for_guest(id: int) -> void:
	if pending_peers.size()>=12:
		wire.disconnect_peer(id)
		return
	pending_peers[id] = Time.get_ticks_msec()

func status_info() -> Dictionary:
	var phase := "waiting" if teammates.is_empty() else "run"
	if reset_countdown>0: phase = "restarting"
	elif teammates.size()+reservations.size()>=TEAM_SIZE: phase = "full"
	var progress := "Fresh run"
	if field_mode:
		if is_instance_valid(level) and level.powered: progress = "Return to the relay"
		elif had_players: progress = "Restore church power"
	elif had_players: progress = "Ward %d / 10" % [current_ward+1]
	return {"online":true,"players":teammates.size(),"capacity":TEAM_SIZE,"reserved":reservations.size(),"phase":phase,"progress":progress,"restart_in":reset_countdown,"error":"","map":room_map}

@rpc("any_peer","call_remote","reliable")
func request_status(version: int,map_name: String) -> void:
	if not dedicated: return
	var id := multiplayer.get_remote_sender_id()
	if not pending_peers.has(id): return
	var info := status_info()
	if version!=ROOM_VERSION: info.error = "Update required"
	elif map_name!=room_map: info.error = "Wrong room address"
	room_status.rpc_id(id,info)
	# The probe closes after receiving this response. It never enters teammates.

@rpc("authority","call_remote","reliable")
func room_status(info: Dictionary) -> void:
	if not status_probe: return
	probe_completed.emit(info)
	if wire!=null: wire.close()

func valid_token(value: String) -> bool:
	if value.length()!=48: return false
	for character in value:
		if not character in "0123456789abcdef": return false
	return true

@rpc("any_peer","call_remote","reliable")
func enter_room(version: int,map_name: String,token: String) -> void:
	if not dedicated: return
	var id := multiplayer.get_remote_sender_id()
	if not pending_peers.has(id) or teammates.has(id): return
	if version!=ROOM_VERSION:
		decline.rpc_id(id,"Update required. Download or reload the current Blackward build.")
		return
	if map_name!=room_map:
		decline.rpc_id(id,"Wrong room address for this map.")
		return
	if not token.is_empty() and not valid_token(token):
		decline.rpc_id(id,"Invalid reconnect information. Return to the room menu.")
		return
	prune_reservations()
	var returning: bool = not token.is_empty() and reservations.has(token)
	if not returning and teammates.size()+reservations.size()>=TEAM_SIZE:
		decline.rpc_id(id,"Room full. Three places are occupied or briefly reserved.")
		return
	var saved: Dictionary = reservations[token].member if returning else {}
	if returning: reservations.erase(token)
	else: token = Crypto.new().generate_random_bytes(24).hex_encode()
	add_member(id,token,saved)
	pending_peers.erase(id)
	empty_elapsed = 0
	had_players = true
	if state=="waiting": state = "run"
	accepted.rpc_id(id,generation,token)
	broadcast_world()

func add_member(id: int,token: String,saved: Dictionary = {}) -> void:
	var body := make_avatar(id,true)
	body.position = safe_spawn()
	teammates[id] = {"body":body,"token":token,"move":Vector2.ZERO,"yaw":-.08 if field_mode else 0.,"pitch":0.,"jump":false,"firing":false,"weapon":Field.STARTING_WEAPON if field_mode else 0,"hp":100.,"ammo":[40,180],"cooldown":0.,"ability":0.,"grenade":0.,"dash":0.,"dash_dir":Vector3.ZERO,"slow":false,"low":false,"light":true,"battery":BATTERY_SECONDS,"last":Time.get_ticks_msec()}
	if not saved.is_empty():
		for key in ["hp","ammo","weapon","battery","light","ability","grenade"]:
			if saved.has(key): teammates[id][key] = saved[key].duplicate() if saved[key] is Array else saved[key]
		# Resume only the same run, at a nearby verified safe spawn, never a client coordinate.
		teammates[id].hp = maxf(1.,teammates[id].hp)
	token_by_peer[id] = token

func safe_spawn() -> Vector3:
	var at: Vector3
	if field_mode:
		at = Field.PLAYER_START
		if not field_checkpoint.is_empty(): at = field_checkpoint.pose.origin
		for member: Dictionary in teammates.values():
			if member.hp>0:
				at = member.body.position
				break
	else:
		at = level.cell_to_world(level.rooms[current_ward].entry)
	# Test capsule overlap against scenery and enemies before selecting an offset.
	var shape := CapsuleShape3D.new()
	shape.radius = .33
	shape.height = 1.8
	for offset: Vector3 in [Vector3(1.2,0,0),Vector3(-1.2,0,0),Vector3(0,0,1.2),Vector3(0,0,-1.2),Vector3.ZERO]:
		var spot := at+offset
		spot.y = level.ground.elevation(spot)+.12 if field_mode else .12
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform.origin = spot+Vector3.UP*.94
		query.collision_mask = 7
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return spot
	return at+Vector3.UP*.15

@rpc("authority","call_remote","reliable")
func accepted(round_number: int,token: String) -> void:
	if dedicated or status_probe: return
	connecting = false
	connection_started = 0
	generation = round_number
	reconnect_token = token
	get_tree().set_meta(token_key(),token)
	joined = true
	spawn_sync = true
	state = "run"
	sync_cursor()
	network_label.text = "Joined "+room_title()
	print("ROOM JOINED ",room_map)

@rpc("authority","call_remote","reliable")
func decline(reason: String) -> void:
	print("ROOM DECLINED ",reason)
	disconnected(reason)
	if wire!=null: wire.close()

func disconnected(reason: String) -> void:
	connecting = false
	connection_started = 0
	joined = false
	network_label.text = reason
	if status_probe:
		probe_completed.emit({"online":false,"players":0,"capacity":TEAM_SIZE,"phase":"offline","progress":"","restart_in":0.,"error":reason,"map":room_map})
	else:
		state = "pause"
		sync_cursor()

func connection_lost() -> void:
	# Closing after a deliberate rejection also emits server_disconnected.
	# Preserve its useful room-full/version/map reason instead of replacing it.
	if not leaving and (joined or connecting): disconnected("Connection lost. Your place is held briefly; reconnect.")

func reconnect_room() -> void:
	if dedicated or status_probe or joined: return
	get_tree().set_meta("shared_room_options",{"map":room_map,"url":room_url,"token":reconnect_token})
	get_tree().reload_current_scene()

func save_member(member: Dictionary) -> Dictionary:
	var saved := {}
	for key in ["hp","ammo","weapon","battery","light","ability","grenade"]:
		saved[key] = member[key].duplicate() if member[key] is Array else member[key]
	return saved

func peer_left(id: int) -> void:
	pending_peers.erase(id)
	if dedicated and teammates.has(id):
		var token: String = token_by_peer.get(id,"")
		if not token.is_empty(): reservations[token] = {"expires":Time.get_ticks_msec()+int(RECONNECT_SECONDS*1000),"member":save_member(teammates[id])}
		if teammates[id].body==breaker_operator: breaker_operator = null
	revive_time.erase(id)
	teammates.erase(id)
	token_by_peer.erase(id)
	remove_avatar(id)
	if dedicated and teammates.is_empty(): state = "waiting"

@rpc("any_peer","call_remote","reliable")
func leave_room() -> void:
	if not dedicated: return
	var id := multiplayer.get_remote_sender_id()
	# Deliberate leaving releases the slot immediately; interruption reserves it.
	token_by_peer.erase(id)
	peer_left(id)
	leave_confirmed.rpc_id(id)
	await get_tree().create_timer(.3).timeout
	if is_inside_tree() and wire!=null and id in multiplayer.get_peers(): wire.disconnect_peer(id)

@rpc("authority","call_remote","reliable")
func leave_confirmed() -> void:
	leave_acknowledged = true
	joined = false

func return_to_menu() -> void:
	if leaving: return
	leaving = true
	if not dedicated and joined and wire!=null:
		leave_room.rpc_id(1)
		get_tree().remove_meta(token_key())
		var deadline := Time.get_ticks_msec()+900
		while not leave_acknowledged and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
	super()

func prune_reservations() -> void:
	var now := Time.get_ticks_msec()
	for token: String in reservations.keys():
		if reservations[token].expires<=now: reservations.erase(token)
	for id: int in pending_peers.keys():
		if now-int(pending_peers[id])>10000:
			pending_peers.erase(id)
			wire.disconnect_peer(id)

func combat_target(source: Vector3) -> CharacterBody3D:
	var target: CharacterBody3D
	var best := INF
	for member: Dictionary in teammates.values():
		var distance := source.distance_squared_to(member.body.position)
		if member.hp>0 and distance<best:
			best = distance
			target = member.body
	# Enemy processing is suspended whenever no living member exists.
	if target==null and not teammates.is_empty(): target = teammates.values()[0].body
	return target

func hurt_target(target: CharacterBody3D,amount: float) -> void:
	if not dedicated: return
	for member: Dictionary in teammates.values():
		if member.body==target:
			member.hp = maxf(0.,member.hp-amount)
			if teammates.values().all(func(m): return m.hp<=0): state = "dead"
			return

func hurt(_amount: float) -> void:
	pass # Clients never decide damage; the dedicated camera is not a player.

func _physics_process(dt: float) -> void:
	if status_probe: return
	if not dedicated:
		if not joined:
			if connection_started>0 and Time.get_ticks_msec()-connection_started>12000:
				connection_started = 0
				disconnected("Room connection timed out. Try again.")
				wire.close()
			return
		if host_phase=="run" and health>0: super(dt)
		snapshot_time -= dt
		if snapshot_time<=0:
			snapshot_time = .045
			var playing := state=="run" and health>0 and host_phase=="run"
			controls_from_guest.rpc_id(1,move_input() if playing else Vector2.ZERO,player.rotation.y,pitch,weapon,playing and fire_held(),playing and pending_jump,crouched,focus_held(),lamp.visible)
			pending_jump = false
		return
	stop_poll -= dt
	if stop_poll<=0:
		stop_poll = 1.
		if not room_stop_file.is_empty() and FileAccess.file_exists(room_stop_file):
			get_tree().quit()
			return
	prune_reservations()
	if teammates.is_empty():
		state = "waiting"
		empty_elapsed += dt
		if had_players and empty_elapsed>=EMPTY_SECONDS:
			reset_room(false)
			had_players = false
		return
	empty_elapsed = 0
	if state in ["dead","win"]:
		if reset_countdown<=0: reset_countdown = RESET_SECONDS
		reset_countdown = maxf(.001,reset_countdown-dt)
		if reset_countdown<=.001: reset_room(state=="dead")
	elif state=="run":
		elapsed += dt
		age += dt
		for member: Dictionary in teammates.values(): move_teammate(member,dt)
		update_revives(dt)
		if state=="run":
			update_powers(dt)
			advance_level(dt)
	snapshot_time -= dt
	if snapshot_time<=0:
		snapshot_time = .08
		broadcast_world()

func update_revives(dt: float) -> void:
	if teammates.is_empty(): return
	if teammates.values().all(func(m): return m.hp<=0):
		state = "dead"
		return
	for id: int in teammates:
		var member: Dictionary = teammates[id]
		if member.hp>0: continue
		var nearby := teammates.values().any(func(other): return other.hp>0 and other.body.position.distance_squared_to(member.body.position)<4)
		revive_time[id] = float(revive_time.get(id,0))+dt if nearby else 0.
		if revive_time[id]>=2:
			member.hp = 40.
			revive_time.erase(id)

func advance_level(dt: float) -> void:
	if not dedicated:
		update_flashlight(dt)
		if field_mode:
			var local := player.position-Field.CHAPEL_ORIGIN
			level.sound.update(dt,absf(local.x)<4.5 and absf(local.z)<6.)
			level.meadow.update_gust(dt)
			level.meadow.track_crawlers(level.crawlers,player.position)
			level.air.update(dt,level.powered)
			level.chapel.update(dt)
		return
	if field_mode:
		var objective: Vector3 = level.relay.anchor if level.powered else level.BREAKER
		var lead := combat_target(objective)
		if lead==null: return
		if level.powered and level.samurai==null and is_instance_valid(breaker_operator): lead = breaker_operator
		level.actor = lead
		for member: Dictionary in teammates.values():
			if member.hp>0: level.encounters.check_treeline(member.body.position)
			if member.body==lead:
				health = member.hp
				ammo = member.ammo
				weapon = member.weapon
				battery_charge = member.battery
				# Existing Field observation/checkpoint code reads the local camera.
				# Mirror the authoritative lead's eyes without creating a host body.
				camera.global_transform = Transform3D(lead.basis*Basis(Vector3.RIGHT,member.pitch),lead.position+Vector3.UP*(.96 if member.low else 1.65))
				lamp.visible = member.light
		var had_checkpoint: bool = not level.checkpoint.is_empty()
		level.tick(dt)
		if not had_checkpoint and not level.checkpoint.is_empty():
			field_checkpoint = level.checkpoint.duplicate(true)
			save_team_checkpoint()
	else:
		var room: Dictionary = level.rooms[current_ward]
		if remaining()==0: gates[current_ward].position.y = 5.2
		for member: Dictionary in teammates.values():
			if member.hp<=0: continue
			if member.body.position.distance_to(room.trigger)<1.3 and remaining()==0:
				if current_ward==9: state = "win"
				else:
					activate_ward(current_ward+1)
					ward_checkpoint = current_ward
					ward_checkpoint_stats = {"kills":kills,"headshots":headshots,"elapsed":elapsed}
					for person: Dictionary in teammates.values():
						person.hp = minf(100.,maxf(40.,person.hp)+15.)
						person.ammo[0] += 8
						person.ammo[1] += 30
					save_team_checkpoint()
				break

func save_team_checkpoint() -> void:
	team_checkpoint.clear()
	for member: Dictionary in teammates.values(): team_checkpoint[member.token] = save_member(member)

func update_pickups(_dt: float) -> void:
	pass # Host move_teammate owns collection. Clients only display replicated supplies.

func _input(event: InputEvent) -> void:
	if dedicated or status_probe: return
	if not joined:
		if state=="pause": super(event)
		return
	if field_mode and state=="run" and level.can_use_breaker():
		if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_E) or (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A and gamepads.accepts(event.device)):
			use_shared_breaker()
			return
	super(event)

func use_shared_breaker() -> void:
	if joined and field_mode and health>0: guest_breaker.rpc_id(1)

@rpc("any_peer","call_remote","reliable")
func guest_breaker() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not dedicated or not field_mode or state!="run" or not teammates.has(id) or teammates[id].hp<=0: return
	if not level.can_use_breaker_at(teammates[id].body.position): return
	breaker_operator = teammates[id].body
	level.actor = breaker_operator
	level.power_on()

func restart_run() -> void:
	pass # Room lifecycle is automatic, never controlled by a client pause menu.

func clear_local_enemies() -> void:
	for enemy in enemies:
		enemy.get_parent().remove_child(enemy)
		enemy.queue_free()
	enemies.clear()
	pickup_layout = [null] # Force the first full snapshot, including an empty list.
	if field_mode:
		level.crawlers.clear()
		level.sleepers.clear()
		level.hares.set_suspended(true)

func rebuild_world() -> void:
	var previous := level
	remove_child(previous)
	previous.queue_free()
	avatars.clear()
	teammates.clear()
	revive_time.clear()
	remote_people.clear()
	remote_mobs.clear()
	remote_hares.clear()
	pickup_layout.clear()
	enemies.clear()
	pickups.clear()
	burn_zones.clear()
	gates.clear()
	room_lights.clear()
	scares.clear()
	splits.clear()
	current_ward = 0
	breaker_operator = null
	health = 100.
	ammo = [40,180]
	weapon = Field.STARTING_WEAPON if field_mode else 0
	kills = 0
	bunny_kills = 0
	headshots = 0
	elapsed = 0.
	ability_cd = 0.
	grenade_cd = 0.
	dash_time = 0.
	shot_cd = 0.
	battery_charge = BATTERY_SECONDS
	build_world()
	if field_mode: level.actor = player
	begin_run()
	if not dedicated: clear_local_enemies()
	else:
		player.position = Vector3(0,-1000,0)
		player.collision_layer = 0

func reset_room(checkpoint: bool) -> void:
	var members := {}
	for id: int in teammates: members[id] = teammates[id].token
	var saved_field := field_checkpoint.duplicate(true) if checkpoint else {}
	var saved_ward := ward_checkpoint if checkpoint else 0
	var saved_stats := ward_checkpoint_stats.duplicate() if checkpoint else {}
	var saved_team := team_checkpoint.duplicate(true) if checkpoint else {}
	generation += 1
	reset_countdown = 0.
	reservations.clear()
	field_checkpoint.clear()
	team_checkpoint.clear()
	ward_checkpoint = 0
	ward_checkpoint_stats.clear()
	rebuild_world()
	if field_mode and not saved_field.is_empty():
		level.restore_checkpoint(saved_field)
		field_checkpoint = saved_field
	elif not field_mode and saved_ward>0:
		for enemy in enemies:
			if enemy.ward<saved_ward:
				enemy.dead = true
				enemy.collision_layer = 0
				enemy.set_physics_process(false)
		for i in saved_ward: gates[i].position.y = 5.2
		activate_ward(saved_ward)
		ward_checkpoint = saved_ward
		ward_checkpoint_stats = saved_stats
		kills = int(saved_stats.get("kills",0))
		headshots = int(saved_stats.get("headshots",0))
		elapsed = float(saved_stats.get("elapsed",0.))
	team_checkpoint = saved_team
	for id: int in members:
		var token: String = members[id]
		var inventory: Dictionary = saved_team.get(token,{})
		if not inventory.is_empty(): inventory.hp = maxf(40.,inventory.hp)
		add_member(id,token,inventory)
	state = "run" if not members.is_empty() else "waiting"
	if dedicated: player.position = Vector3(0,-1000,0)
	broadcast_world()


func make_avatar(id: int,solid: bool) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	world.add_child(body)
	body.collision_layer = 4 if solid else 0
	body.collision_mask = 3 if solid else 0
	var shell := CapsuleShape3D.new()
	shell.radius = .31
	shell.height = 1.80
	var col := CollisionShape3D.new()
	col.shape = shell
	col.position.y = .9
	body.add_child(col)
	sphere(body,Vector3(0,1.15,0),Vector3(.59,.77,.39),materials.gunmetal)
	sphere(body,Vector3(0,1.67,0),Vector3(.37,.38,.36),materials.dark)
	box(body,Vector3(0,1.68,-.16),Vector3(.26,.07,.055),materials.cyan)
	for side: float in [-1.,1.]:
		cylinder(body,Vector3(.15*side,.48,0),.105,.76,materials.dark)
		cylinder(body,Vector3(.29*side,1.18,-.06),.085,.41,materials.gunmetal)
	var aim := Node3D.new()
	aim.name = "Aim"
	body.add_child(aim)
	aim.position = Vector3(.22,1.20,0)
	box(aim,Vector3(0,0,-.31),Vector3(.08,.11,.43),materials.metal)
	var torch := SpotLight3D.new()
	torch.name = "Torch"
	aim.add_child(torch)
	torch.position = Vector3(0,.04,-.55)
	torch.spot_range = 17
	torch.spot_angle = 21
	torch.light_color = Color("e4e5ce")
	torch.light_energy = 2.8
	torch.shadow_enabled = true
	torch.distance_fade_enabled = true
	torch.distance_fade_begin = 21
	torch.distance_fade_shadow = 15
	torch.distance_fade_length = 6
	torch.light_volumetric_fog_energy = .25
	var flash := OmniLight3D.new()
	flash.name = "Flash"
	aim.add_child(flash)
	flash.position = Vector3(0,0,-.57)
	flash.light_color = Color("ffb67a")
	flash.light_energy = 0
	flash.omni_range = 3.2
	avatars[id] = body
	return body

func remove_avatar(id: int) -> void:
	remote_people.erase(id)
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)

@rpc("any_peer","call_remote","unreliable_ordered")
func controls_from_guest(motion: Vector2,yaw: float,look: float,gun_slot: int,firing: bool,leap: bool,low := false,slow := false,light := true) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting or state!="run" or not teammates.has(id) or not motion.is_finite() or not is_finite(yaw) or not is_finite(look): return
	var member: Dictionary = teammates[id]
	member.move = motion.limit_length()
	member.yaw = wrapf(yaw,-PI,PI)
	member.pitch = clampf(look,-1.35,1.35)
	member.weapon = clampi(gun_slot,0,member.ammo.size()-1)
	member.firing = firing
	member.jump = member.jump or leap
	member.low = low
	member.slow = slow
	member.light = light and (not field_mode or member.battery>0)
	member.last = Time.get_ticks_msec()

func move_teammate(member: Dictionary,dt: float) -> void:
	var body: CharacterBody3D = member.body
	var capsule: CollisionShape3D = body.get_child(0)
	capsule.shape.height = 1.1 if member.low else 1.8
	capsule.position.y = .55 if member.low else .9
	var live: bool = member.hp>0 and Time.get_ticks_msec()-int(member.last)<400
	var motion: Vector2 = member.move if live else Vector2.ZERO
	body.rotation.y = member.yaw
	body.get_node("Aim").rotation.x = member.pitch
	if field_mode and live and member.light:
		member.battery = maxf(0.,member.battery-dt)
		if member.battery<=0: member.light = false
	body.get_node("Aim/Torch").visible = member.light and live
	member.ability = maxf(0,member.ability-dt)
	member.grenade = maxf(0,member.grenade-dt)
	member.dash = maxf(0,member.dash-dt)
	var speed := body.basis*Vector3(motion.x,0,motion.y)*(4.8 if member.low else (6.4 if member.slow else 9.8))
	if live and member.dash>0: speed = member.dash_dir*25
	body.velocity.x = speed.x
	body.velocity.z = speed.z
	if live and member.jump and body.is_on_floor(): body.velocity.y = 7.5
	member.jump = false
	body.velocity.y -= dt*24
	body.move_and_slide()
	if field_mode:
		body.position.x = clampf(body.position.x,-40,40)
		body.position.z = clampf(body.position.z,-40,level.ground.SOUTH_LIMIT)
	member.cooldown = maxf(0,member.cooldown-dt)
	if live and member.firing and member.cooldown<=0: teammate_shot(member)
	if not live: return
	for i in range(pickups.size()-1,-1,-1):
		var item: Dictionary = pickups[i]
		if body.position.distance_squared_to(item.node.position)>=1.96: continue
		if item.kind=="health":
			if member.hp>=100: continue
			member.hp = minf(100,member.hp+24)
		elif item.kind=="battery":
			if member.battery>=BATTERY_SECONDS: continue
			member.battery = minf(BATTERY_SECONDS,member.battery+BATTERY_REFILL)
		elif item.kind=="flamethrower":
			if member.ammo.size()==2: member.ammo.append(0)
			member.ammo[2] += Flamer.FUEL
			member.weapon = 2
		else:
			member.ammo[0] += 6
			member.ammo[1] += 25
		item.node.queue_free()
		pickups.remove_at(i)

func teammate_shot(member: Dictionary) -> void:
	var slot: int = member.weapon
	if member.ammo[slot]<=0:
		member.weapon = loaded_slot(slot,member.ammo)
		return
	member.ammo[slot] -= 1
	member.weapon = loaded_slot(slot,member.ammo)
	member.cooldown = .58 if slot==0 else .105
	var body: CharacterBody3D = member.body
	var eye := body.position+Vector3.UP*(.96 if member.low else 1.65)
	var aim := body.basis*Basis(Vector3.RIGHT,member.pitch)
	if slot==2:
		member.cooldown = Flamer.INTERVAL
		Flamer.fire(self,eye,-aim.z,body.get_node("Aim/Flash").global_position,true)
	var spread := [Vector2.ZERO,Vector2(-.025,0),Vector2(.025,0),Vector2(0,.022),Vector2(0,-.022),Vector2(-.018,.016),Vector2(.018,-.016)] if slot==0 else ([] if slot==2 else [Vector2.ZERO])
	var hit_head := false
	for offset: Vector2 in spread:
		var ray := PhysicsRayQueryParameters3D.create(eye,eye+aim*Vector3(offset.x,offset.y,-1).normalized()*65,11,[body.get_rid()])
		var hit := bullet_hit(ray)
		if hit and hit.collider.has_method("damage"):
			hit_head = hit_head or hit.get("headshot",false)
			hit.collider.damage(19 if slot==0 else 25)
	if hit_head: headshots += 1
	var shooter: int = int(avatars.find_key(body))
	teammate_flash(shooter,slot)
	for id: int in teammates:
		if id!=shooter: teammate_flash.rpc_id(id,shooter,slot)

@rpc("authority","call_remote","unreliable_ordered")
func teammate_flash(shooter: int,slot: int) -> void:
	if not avatars.has(shooter): return
	var flash: OmniLight3D = avatars[shooter].get_node("Aim/Flash")
	if slot==2:
		if not hosting: Flamer.fire(self,flash.global_position,-flash.global_basis.z,flash.global_position,false)
		return
	flash.light_energy = 3.6
	flash.create_tween().tween_property(flash,"light_energy",0.,.075)
	play_spatial("shot" if slot==0 else "auto",flash.global_position,-16 if slot==0 else -21)

func shoot() -> void:
	if hosting:
		var fired_slot := weapon
		var previous: int = ammo[fired_slot]
		super()
		if ammo[fired_slot]<previous:
			for id: int in teammates: teammate_flash.rpc_id(id,1,fired_slot)
	elif ammo[weapon]<=0:
		weapon = loaded_slot(weapon,ammo)
	elif shot_cd<=0 and ammo[weapon]>0:
		if weapon==2:
			flame_pulse(false)
			return
		shot_cd = .58 if weapon==0 else .105
		recoil = .8 if weapon==0 else .25
		muzzle.light_energy = 6
		play_sound("shot" if weapon==0 else "auto",-16)

func jump() -> void:
	if not hosting: pending_jump = true
	super()

func execute_ability() -> void:
	if hosting:
		super()
	elif joined and state=="run" and health>0 and ability_cd<=0:
		guest_equipment.rpc_id(1,false,ability_index)
		ability_recharge = [2.,8.,12.][ability_index]
		ability_cd = ability_recharge

func throw_grenade() -> RigidBody3D:
	if hosting: return super()
	if joined and state=="run" and health>0 and grenade_cd<=0:
		guest_equipment.rpc_id(1,true,grenade_index)
		grenade_recharge = [6.,7.,8.][grenade_index]
		grenade_cd = grenade_recharge
		throw_time = .28
	return null

@rpc("any_peer","call_remote","reliable")
func guest_equipment(throwing: bool,index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting or state!="run" or not teammates.has(id) or index<0 or index>2: return
	var m: Dictionary = teammates[id]
	if m.hp<=0: return
	var body: CharacterBody3D = m.body
	if throwing:
		if m.grenade>0: return
		m.grenade = [6.,7.,8.][index]
		launch_grenade(body.position+Vector3.UP*(.96 if m.low else 1.65),body.basis*Basis(Vector3.RIGHT,m.pitch),index)
		return
	if m.ability>0: return
	match index:
		0:
			var direction: Vector2 = m.move
			if direction.length()<.1: direction = Vector2.UP
			m.dash_dir = body.basis*Vector3(direction.x,0,direction.y).normalized()
			m.dash = .17
		1:
			blast_area(body.position+Vector3.UP,5,30,2)
			radial_effect(body.position+Vector3.UP*.4,5,materials.cyan)
		2:
			if m.hp>=100: return
			m.hp = minf(100,m.hp+30)
	m.ability = [2.,8.,12.][index]

func detonate_grenade(pos: Vector3,kind: int) -> void:
	super(pos,kind)
	if hosting:
		for id: int in teammates: blast_seen.rpc_id(id,pos,kind)

@rpc("authority","call_remote","reliable")
func blast_seen(pos: Vector3,kind: int) -> void:
	play_spatial("blast",pos,-10)
	if kind == 0:
		frag_effect(pos)
	else:
		radial_effect(pos,[5.2,5.5,3.3][kind],[materials.amber,materials.cyan,materials.red][kind])

func revive_status(seconds: float) -> String:
	if seconds>0: return "Being revived  %d%%" % clampi(roundi(seconds*50),0,100)
	return "Down / a teammate can revive you"


func broadcast_world() -> void:
	if not dedicated or teammates.is_empty(): return
	var people := {}
	for id: int in teammates:
		var m: Dictionary = teammates[id]
		people[id] = [m.body.position,m.body.rotation.y,m.hp,m.pitch,m.light,m.battery,m.weapon]
	var mobs := []
	for e in enemies:
		mobs.append([e.kind,e.position,e.rotation.y,e.dead,e.velocity.length(),e.swing_time,e.active,e.hp,e.burn_left>0,e.ward,e.visible])
	var rabbits := []
	var field := {}
	if field_mode:
		for h in level.hares.residents: rabbits.append([h.body.transform,h.dead,h.player.current_animation])
		field = {"powered":level.powered,"ready":level.relay.ready_signal,"pasture":level.relay.pasture_open,"seen":level.guard_seen,"service_rotation":level.relay.service_gate.rotation.y,"pasture_rotation":level.relay.pasture_gate.rotation.y}
	var supplies := []
	for p in pickups: supplies.append([Vector3(p.node.position.x,p.base,p.node.position.z),p.kind])
	var doors := []
	if not field_mode:
		for gate in gates: doors.append(gate.position.y)
	var packet := {"generation":generation,"people":people,"mobs":mobs,"rabbits":rabbits,"supplies":supplies,"field":field,"ward":current_ward,"doors":doors,"kills":kills,"bunnies":bunny_kills,"headshots":headshots,"clock":elapsed,"phase":state,"reset":reset_countdown}
	for id: int in teammates:
		packet.ammo = teammates[id].ammo
		packet.ability = teammates[id].ability
		packet.grenade = teammates[id].grenade
		packet.reviving = float(revive_time.get(id,0))
		world_frame.rpc_id(id,packet)

@rpc("authority","call_remote","reliable")
func world_frame(frame: Dictionary) -> void:
	if dedicated or status_probe or not joined: return
	var round_number: int = frame.generation
	if round_number<generation: return
	if round_number>generation:
		var personal_menu: String = state if state in ["pause","controls","settings"] else "run"
		generation = round_number
		rebuild_world()
		state = personal_menu
		spawn_sync = true
		sync_cursor()
	host_phase = frame.phase
	reset_countdown = frame.reset
	var people: Dictionary = frame.people
	var own := multiplayer.get_unique_id()
	for id: int in people:
		var p: Array = people[id]
		if id==own:
			battery_charge = p[5]
			if spawn_sync or battery_charge<=0: set_flashlight(p[4])
			var correction: Vector3 = p[0]-player.position
			if spawn_sync or correction.length()>2.: player.position = p[0]
			elif correction.length()>.22: player.position += correction*.22
			spawn_sync = false
			if health>p[2]: hurt_flash = .75
			health = p[2]
			continue
		var new_avatar := not avatars.has(id)
		var body: CharacterBody3D = make_avatar(id,false) if new_avatar else avatars[id]
		if new_avatar or body.position.distance_squared_to(p[0])>16:
			body.position = p[0]
			body.rotation.y = p[1]
		remote_people[id] = p
		body.scale.y = 1. if p[2]>0 else .4
		body.get_node("Aim").rotation.x = p[3]
		body.get_node("Aim/Torch").visible = p[4] and p[2]>0
	for id: int in avatars.keys():
		if not people.has(id): remove_avatar(id)
	ammo = frame.ammo
	weapon = clampi(weapon,0,ammo.size()-1)
	if ammo[weapon]<=0: weapon = loaded_slot(weapon,ammo)
	ability_cd = frame.ability
	grenade_cd = frame.grenade
	kills = frame.kills
	bunny_kills = frame.bunnies
	headshots = frame.headshots
	elapsed = frame.clock
	var next_ward: int = frame.ward
	if next_ward!=current_ward:
		current_ward = next_ward
		banner = "%02d / %s" % [current_ward+1,names[current_ward]]
		banner_time = 3.
	if field_mode:
		var field: Dictionary = frame.field
		level.guard_seen = field.seen
		if field.powered and not level.powered:
			level.powered = true
			level.chapel.restore_power()
			level.chapel_light.visible = true
			level.relay.release_gate()
			level.sound.switch_on()
		level.relay.pasture_open = field.pasture
		level.relay.pasture_gate.rotation.y = field.pasture_rotation
		level.relay.service_gate.rotation.y = field.service_rotation
		if field.ready and not level.relay.ready_signal: level.sound.relay_response(level.relay.anchor)
		level.relay.ready_signal = field.ready
	else:
		for i in mini(gates.size(),frame.doors.size()): gates[i].position.y = frame.doors[i]
	remote_mobs = frame.mobs
	for i in remote_mobs.size():
		var row: Array = remote_mobs[i]
		if i>=enemies.size():
			spawn_enemy(row[9],row[1],row[0])
			enemies.back().set_physics_process(false)
			if field_mode and row[0]==1: level.crawlers.append(enemies.back())
		var enemy: CharacterBody3D = enemies[i]
		if field_mode and enemy.kind==3: level.samurai = enemy
		var previous_pose: Transform3D = enemy.parts.global_transform
		enemy.position = row[1]
		enemy.rotation.y = row[2]
		if not row[3] and previous_pose.origin.distance_squared_to(row[1])<9: enemy.parts.global_transform = previous_pose
		else: enemy.parts.transform = Transform3D.IDENTITY
		enemy.active = row[6]
		enemy.hp = row[7]
		enemy.ward = row[9]
		enemy.visible = row[10]
		enemy.show_burn(row[8] and not row[3])
		var view: Node3D = enemy.parts.get_meta("infected_visual")
		if row[3] and not enemy.dead:
			enemy.dead = true
			enemy.collision_layer = 0
			view.die()
		elif field_mode and row[5]>=0:
			view.play_clip("field/Sword",1)
			view.animator.seek(row[5],true)
	remote_hares = frame.rabbits
	if field_mode:
		for i in mini(remote_hares.size(),level.hares.residents.size()):
			var h = level.hares.residents[i]
			if h.body.position.distance_squared_to(remote_hares[i][0].origin)>9: h.body.transform = remote_hares[i][0]
			if remote_hares[i][1]: level.hares.apply_dead_visuals(h)
			elif h.dead: level.hares.revive(h)
			elif h.player.current_animation!=remote_hares[i][2] and h.player.has_animation(remote_hares[i][2]): h.player.play(remote_hares[i][2])
	var supplies: Array = frame.supplies
	if supplies!=pickup_layout:
		pickup_layout = supplies.duplicate(true)
		for p in pickups: p.node.queue_free()
		pickups.clear()
		for p in supplies: spawn_pickup(p[0],p[1])
	if host_phase in ["win","dead"] and state not in ["pause","settings","controls"]:
		state = host_phase
		sync_cursor()
	network_label.text = "%s  ·  %d / %d players" % [room_title(),people.size(),TEAM_SIZE]
	if reset_countdown>0: network_label.text += "  ·  New run in %ds" % ceili(reset_countdown)
	elif health<=0: network_label.text += "  ·  "+revive_status(float(frame.reviving))

func room_roster() -> Array:
	var rows := []
	if joined and not dedicated: rows.append({"id":multiplayer.get_unique_id(),"hp":health,"local":true})
	for id: int in remote_people: rows.append({"id":id,"hp":remote_people[id][2],"local":false})
	return rows

func _process(dt: float) -> void:
	if dedicated or status_probe or not joined: return
	var blend := 1.-exp(-dt*24)
	for id: int in remote_people:
		if not avatars.has(id): continue
		var body: CharacterBody3D = avatars[id]
		body.position = body.position.lerp(remote_people[id][0],blend)
		body.rotation.y = lerp_angle(body.rotation.y,remote_people[id][1],blend)
	for i in mini(remote_mobs.size(),enemies.size()):
		var e: CharacterBody3D = enemies[i]
		e.parts.transform = e.parts.transform.interpolate_with(Transform3D.IDENTITY,blend)
		var visual: Node3D = e.parts.get_meta("infected_visual")
		if e.dead: visual.advance_death(dt)
		elif field_mode and remote_mobs[i][5]>=0: visual.animator.advance(dt)
		else: visual.tick("move",dt,remote_mobs[i][4])
	if not field_mode: return
	for i in mini(remote_hares.size(),level.hares.residents.size()):
		var hare = level.hares.residents[i]
		var pose: Transform3D = remote_hares[i][0]
		hare.body.transform = hare.body.transform.interpolate_with(pose,blend)
		hare.player.active = not hare.dead and pose.origin.distance_squared_to(player.position)<1024

func _exit_tree() -> void:
	if wire!=null: wire.close()
	if multiplayer!=null and multiplayer.multiplayer_peer==wire: multiplayer.multiplayer_peer = null
