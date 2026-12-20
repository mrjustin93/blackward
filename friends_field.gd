extends "res://game.gd"
## Listen-server The Field. Guests send controls; the host owns combat and objectives.
const TEAM_SIZE := preload("res://coop_session.gd").CAPACITY
const JoinSpawn := preload("res://join_spawn.gd")
const VERSION := 1
const DEFAULT_PORT := 18779
const PUBLIC_TEAM_URL := "wss://blackward.saganweb.com/team"
var wire: MultiplayerPeer
var hosting := false
var joined := false
var teammates := {}
var avatars := {}
var snapshot_time := 0.0
var network_label := Label.new()
var host_phase := "run"
var spawn_sync := true
var pickup_layout := []
var pending_jump := false
var breaker_operator: CharacterBody3D
var revive_time := {}
var local_revive_seconds := 0.0
var remote_people := {}
var remote_mobs := []
var remote_hares := []
var generation := 0
var team_checkpoint := {}

func _ready() -> void:
	super()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(network_label)
	network_label.position = Vector2(30,218)
	network_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The shared HUD/menu renders this status with the rest of the interface.
	network_label.hide()
	open_network()

func open_network() -> void:
	var socket := WebSocketMultiplayerPeer.new()
	hosting = "--host-friends" in OS.get_cmdline_user_args()
	var options: Dictionary = get_tree().get_meta("friends_options",{})
	if not options.is_empty():
		hosting = options.host
		get_tree().remove_meta("friends_options")
	var result: Error
	var configured_port := OS.get_environment("BLACKWARD_TEAM_PORT")
	var port := DEFAULT_PORT if configured_port.is_empty() else configured_port.to_int()
	if port<1 or port>65535:
		disconnected("Invalid team port")
		return
	if hosting:
		result = socket.create_server(port,"127.0.0.1")
	else:
		var endpoint: String = options.get("url",OS.get_environment("BLACKWARD_TEAM_URL").strip_edges())
		if endpoint.is_empty(): endpoint = "ws://127.0.0.1:%d" % port
		result = socket.create_client(endpoint)
	if result!=OK:
		if hosting:
			printerr("The Field host could not bind 127.0.0.1:%d: %s" % [port,error_string(result)])
			disconnected("Cannot host on port %d. Close another Field host and retry." % port)
		else:
			disconnected("Could not open team connection: "+error_string(result))
		return
	if hosting: print("The Field team host listening on loopback port ",port)
	install_peer(socket)

func install_peer(peer: MultiplayerPeer) -> void:
	wire = peer
	# Guests communicate through the host, including when another guest leaves.
	if hosting: multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(peer_left)
	if hosting:
		joined = true
		multiplayer.peer_connected.connect(wait_for_guest)
		show_team()
	else:
		clear_local_enemies()
		multiplayer.connected_to_server.connect(request_entry)
		multiplayer.connection_failed.connect(disconnected.bind("Connection failed"))
		multiplayer.server_disconnected.connect(disconnected.bind("Host disconnected"))
		network_label.text = "Joining The Field…"

func request_entry() -> void:
	print("Connected to The Field host")
	# Keep the existing RPC shape so older builds receive a normal admission reply.
	admit.rpc_id(1,VERSION,"")

func wait_for_guest(id: int) -> void:
	await get_tree().create_timer(10).timeout
	if is_inside_tree() and not teammates.has(id) and id in multiplayer.get_peers(): wire.disconnect_peer(id)

@rpc("any_peer","call_remote","reliable")
func admit(version: int,_legacy_code: String) -> void:
	if not hosting: return
	var id := multiplayer.get_remote_sender_id()
	if teammates.has(id): return
	if version!=VERSION:
		decline.rpc_id(id,"Game versions differ. Use the same build as the host.")
		return
	if teammates.size()>=TEAM_SIZE-1:
		decline.rpc_id(id,"This team is full.")
		return
	add_member(id)
	accepted.rpc_id(id,generation)
	show_team()

func add_member(id: int) -> void:
	var body := make_avatar(id,true)
	body.position = safe_join_spawn(body)
	teammates[id] = {"body":body,"move":Vector2.ZERO,"yaw":player.rotation.y,"pitch":0.,
		"jump":false,"firing":false,"weapon":Field.STARTING_WEAPON,"hp":100.,"ammo":[40,180],"cooldown":0.,
		"ability":0.,"grenade":0.,"dash":0.,"dash_dir":Vector3.ZERO,"slow":false,"low":false,"light":true,"battery":BATTERY_SECONDS,"last":Time.get_ticks_msec()}

func safe_join_spawn(joining: CharacterBody3D) -> Vector3:
	var anchors: Array[Vector3] = []
	var occupied: Array[Vector3] = [player.position]
	if health>0: anchors.append(player.position)
	for member: Dictionary in teammates.values():
		if not is_instance_valid(member.body): continue
		occupied.append(member.body.position)
		if member.hp>0: anchors.append(member.body.position)
	var fallback: Vector3 = Field.PLAYER_START
	fallback.y = level.ground.elevation(fallback)+.12
	if not level.checkpoint.is_empty(): fallback = level.checkpoint.pose.origin
	return JoinSpawn.find_spot(self,anchors,fallback,occupied,[joining.get_rid()])

@rpc("authority","call_remote","reliable")
func accepted(round_number: int) -> void:
	generation = round_number
	joined = true
	print("Joined The Field team")
	network_label.text = "The Field / teammate"

@rpc("authority","call_remote","reliable")
func decline(reason: String) -> void:
	disconnected(reason)
	wire.close()

func disconnected(reason: String) -> void:
	print(reason)
	joined = false
	state = "pause"
	sync_cursor()
	network_label.text = reason

func peer_left(id: int) -> void:
	if teammates.has(id) and teammates[id].body==breaker_operator: breaker_operator = null
	revive_time.erase(id)
	teammates.erase(id)
	remove_avatar(id)
	if hosting: show_team()

func show_team() -> void:
	network_label.text = "Team %d / %d   ·   F8 to copy host address" % [1+teammates.size(),TEAM_SIZE]

func team_capacity() -> int:
	return TEAM_SIZE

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

func combat_target(source: Vector3) -> CharacterBody3D:
	var target := player
	var best := source.distance_squared_to(player.position) if health>0 else INF
	for member: Dictionary in teammates.values():
		var distance := source.distance_squared_to(member.body.position)
		if member.hp>0 and distance<best:
			target = member.body
			best = distance
	return target

func hurt_target(target: CharacterBody3D,amount: float) -> void:
	if target==player:
		hurt(amount)
		return
	for member: Dictionary in teammates.values():
		if member.body==target:
			member.hp = maxf(0,member.hp-amount)
			return

func _physics_process(dt: float) -> void:
	if not joined: return
	if hosting:
		if state=="run":
			for member: Dictionary in teammates.values(): move_teammate(member,dt)
			update_revives(dt)
		if health>0 or state!="run": super(dt)
		else: advance_level(dt)
		snapshot_time -= dt
		if wire!=null and snapshot_time<=0 and not teammates.is_empty():
			snapshot_time = .08
			broadcast_world()
	else:
		if host_phase=="run" and health>0: super(dt)
		snapshot_time -= dt
		if snapshot_time<=0:
			snapshot_time = .045
			var playing := guest_controls_enabled()
			var firing := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or (controller_active and pad_axis(JOY_AXIS_TRIGGER_RIGHT)>.35)
			controls_from_guest.rpc_id(1,guest_motion() if playing else Vector2.ZERO,player.rotation.y,pitch,weapon,playing and firing,playing and pending_jump,crouched,focus_held(),lamp.visible)
			pending_jump = false

func guest_controls_enabled() -> bool:
	return state=="run" and health>0 and host_phase=="run"

func guest_motion() -> Vector2:
	return move_input()

@rpc("any_peer","call_remote","unreliable_ordered")
func controls_from_guest(motion: Vector2,yaw: float,look: float,gun_slot: int,firing: bool,leap: bool,low := false,slow := false,light := true) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting or not teammates.has(id) or not motion.is_finite() or not is_finite(yaw) or not is_finite(look): return
	var member: Dictionary = teammates[id]
	member.move = motion.limit_length()
	member.yaw = wrapf(yaw,-PI,PI)
	member.pitch = clampf(look,-1.35,1.35)
	member.weapon = clampi(gun_slot,0,member.ammo.size()-1)
	member.firing = firing
	member.jump = member.jump or leap
	member.low = low
	member.slow = slow
	member.light = light and member.battery>0
	member.last = Time.get_ticks_msec()

func move_teammate(member: Dictionary,dt: float) -> void:
	var body: CharacterBody3D = member.body
	var live: bool = member.hp>0 and Time.get_ticks_msec()-int(member.last)<400
	var motion: Vector2 = member.move if live else Vector2.ZERO
	body.rotation.y = member.yaw
	body.get_node("Aim").rotation.x = member.pitch
	if live and member.light:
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
	limit_member(body)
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

func limit_member(body: CharacterBody3D) -> void:
	body.position.x = clampf(body.position.x,-40,40)
	body.position.z = clampf(body.position.z,-40,level.ground.SOUTH_LIMIT)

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
	var contact: int = BulletContact.MISS
	for offset: Vector2 in spread:
		var ray := PhysicsRayQueryParameters3D.create(eye,eye+aim*Vector3(offset.x,offset.y,-1).normalized()*65,11,[body.get_rid()])
		var hit := bullet_hit(ray)
		contact = maxi(contact,apply_bullet_hit(hit,slot))
	var shooter: int = avatars.find_key(body)
	teammate_flash(shooter,slot)
	finish_bullet_shot(contact,shooter if wire!=null else 0)
	if wire!=null:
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

func advance_level(dt: float) -> void:
	if hosting:
		var lead := player
		if level.powered and level.samurai==null and is_instance_valid(breaker_operator):
			lead = breaker_operator
		elif not teammates.is_empty():
			var objective: Vector3 = level.relay.anchor if level.powered else level.BREAKER
			lead = combat_target(objective)
		if player!=lead and health>0: level.encounters.check_treeline(player.position)
		for member: Dictionary in teammates.values():
			if member.body!=lead and member.hp>0: level.encounters.check_treeline(member.body.position)
		level.actor = lead
		var had_checkpoint: bool = not level.checkpoint.is_empty()
		super(dt)
		if not had_checkpoint and not level.checkpoint.is_empty():
			for id: int in teammates:
				var member: Dictionary = teammates[id]
				team_checkpoint[id] = [member.ammo.duplicate(),maxf(40,member.hp),member.battery,member.light]
		level.actor = player
	else:
		var local := player.position-Field.CHAPEL_ORIGIN
		var inside := absf(local.x)<4.5 and absf(local.z)<6.
		level.sound.update(dt,inside)
		level.meadow.update_gust(dt)
		level.meadow.track_crawlers(level.crawlers,player.position)
		level.air.update(dt,level.powered)
		level.chapel.update(dt)

func shoot() -> void:
	if hosting:
		var fired_slot := weapon
		var previous: int = ammo[fired_slot]
		super()
		if wire!=null and ammo[fired_slot]<previous:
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
	use_member_equipment(multiplayer.get_remote_sender_id(),throwing,index)

func use_member_equipment(id: int,throwing: bool,index: int) -> void:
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
	if hosting and wire!=null:
		for id: int in teammates: blast_seen.rpc_id(id,pos,kind)

@rpc("authority","call_remote","reliable")
func blast_seen(pos: Vector3,kind: int) -> void:
	play_spatial("blast",pos,-10)
	if kind == 0:
		frag_effect(pos)
	else:
		radial_effect(pos,[5.2,5.5,3.3][kind],[materials.amber,materials.cyan,materials.red][kind])

func _input(event: InputEvent) -> void:
	if hosting and wire!=null and joined and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F8:
		var endpoint := OS.get_environment("BLACKWARD_TEAM_URL").strip_edges()
		DisplayServer.clipboard_set(PUBLIC_TEAM_URL if endpoint.is_empty() else endpoint)
		network_label.text = "Host address copied"
		get_viewport().set_input_as_handled()
		return
	if not joined:
		if state == "pause": super(event)
		elif event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE: return_to_menu()
		return
	if state=="run" and health<=0: return
	if hosting and joined and level!=null and level.can_use_breaker(): breaker_operator = player
	if state=="run" and not hosting and joined and level!=null and level.can_use_breaker():
		if (event is InputEventKey and event.pressed and event.keycode==KEY_E) or (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A):
			guest_breaker.rpc_id(1)
			return
	super(event)

@rpc("any_peer","call_remote","reliable")
func guest_breaker() -> void:
	use_member_breaker(multiplayer.get_remote_sender_id())

func use_member_breaker(id: int) -> void:
	if not hosting or not teammates.has(id) or state!="run" or teammates[id].hp<=0: return
	var spot: Vector3 = teammates[id].body.position
	if not level.can_use_breaker_at(spot): return
	breaker_operator = teammates[id].body
	level.power_on()

func hurt(amount: float) -> void:
	if not hosting or health<=0: return
	super(amount)
	if state=="dead" and teammates.values().any(func(m): return m.hp>0):
		state = "run"
		sync_cursor()
		network_label.text = "Down / a teammate can revive you"

func revive_status(seconds: float) -> String:
	if seconds>0: return "Being revived  %d%%" % clampi(roundi(seconds*50),0,100)
	return "Down / a teammate can revive you"

func update_revives(dt: float) -> void:
	var party := {1:{"body":player,"hp":health}}
	party.merge(teammates)
	if party.values().all(func(m): return m.hp<=0):
		state = "dead"
		sync_cursor()
		return
	for id: int in party:
		var member: Dictionary = party[id]
		if member.hp>0: continue
		var nearby := party.values().any(func(other): return other.hp>0 and other.body.position.distance_squared_to(member.body.position)<4)
		revive_time[id] = float(revive_time.get(id,0))+dt if nearby else 0.
		if id==1: network_label.text = revive_status(revive_time[id])
		if revive_time[id]>=2:
			member.hp = 40.
			if id==1:
				health = 40.
				show_team()
			revive_time.erase(id)

func restart_run() -> void:
	if not hosting:
		network_label.text = "The host can restart the team"
		return
	var saved: Dictionary = level.checkpoint.duplicate(true) if state=="dead" else {}
	var inventory := team_checkpoint.duplicate(true)
	var ids := teammates.keys()
	generation += 1
	if wire!=null:
		for id: int in ids: new_round.rpc_id(id,generation)
	reset_world()
	if not saved.is_empty():
		level.restore_checkpoint(saved)
		health = maxf(40,health)
		team_checkpoint = inventory
	for id: int in ids:
		add_member(id)
		if not saved.is_empty() and inventory.has(id):
			teammates[id].ammo = inventory[id][0].duplicate()
			teammates[id].hp = inventory[id][1]
			if inventory[id].size()>3:
				teammates[id].battery = inventory[id][2]
				teammates[id].light = inventory[id][3]
	show_team()

@rpc("authority","call_remote","reliable")
func new_round(round_number: int) -> void:
	generation = round_number
	reset_world()
	clear_local_enemies()
	spawn_sync = true

func clear_local_enemies() -> void:
	for enemy in enemies:
		enemy.get_parent().remove_child(enemy)
		enemy.queue_free()
	enemies.clear()
	level.crawlers.clear()
	level.sleepers.clear()

func reset_world() -> void:
	battery_charge = BATTERY_SECONDS
	set_flashlight(true)
	var previous := level
	remove_child(previous)
	previous.queue_free()
	avatars.clear()
	teammates.clear()
	team_checkpoint.clear()
	revive_time.clear()
	remote_people.clear()
	remote_mobs.clear()
	remote_hares.clear()
	pickup_layout.clear()
	enemies.clear()
	pickups.clear()
	burn_zones.clear()
	breaker_operator = null
	health = 100
	ammo = [40,180]
	kills = 0
	bunny_kills = 0
	headshots = 0
	elapsed = 0
	ability_cd = 0
	grenade_cd = 0
	dash_time = 0
	shot_cd = 0
	hurt_flash = 0
	pickup_flash = 0
	pickup_message = ""
	scare_flash = 0
	recoil = 0
	pitch = 0
	ads_blend = 0
	crouched = false
	player_collider.shape.height = 1.8
	player_collider.position.y = .9
	build_world()
	level.actor = player
	player.position = Field.PLAYER_START+Vector3.UP*(level.ground.elevation(Field.PLAYER_START)+.12)
	player.rotation.y = -.08
	player.velocity = Vector3.ZERO
	host_phase = "run"
	begin_run()

func broadcast_world() -> void:
	var people := {1:[player.position,player.rotation.y,health,pitch,lamp.visible,battery_charge,weapon,float(revive_time.get(1,0.))]}
	for id: int in teammates:
		var m: Dictionary = teammates[id]
		people[id] = [m.body.position,m.body.rotation.y,m.hp,m.pitch,m.light,m.battery,m.weapon,float(revive_time.get(id,0.))]
	var mobs := []
	for e in enemies: mobs.append([e.kind,e.position,e.rotation.y,e.dead,e.velocity.length(),e.swing_time,e.active,e.hp,e.burn_left>0,e.student_style])
	var rabbits := []
	for h in level.hares.residents: rabbits.append([h.body.transform,h.dead,h.player.current_animation])
	var supplies := []
	for p in pickups: supplies.append([Vector3(p.node.position.x,p.base,p.node.position.z),p.kind])
	for id: int in teammates:
		world_frame.rpc_id(id,people,mobs,rabbits,supplies,teammates[id].ammo,level.powered,level.relay.ready_signal,kills,bunny_kills,headshots,elapsed,state,level.relay.pasture_open,level.guard_seen,generation,float(revive_time.get(id,0)))

@rpc("authority","call_remote","unreliable_ordered")
func world_frame(people: Dictionary,mobs: Array,rabbits: Array,supplies: Array,stock: Array,powered: bool,ready: bool,total_kills: int,total_bunnies: int,total_headshots: int,clock: float,phase: String,pasture_open: bool,seen: bool,round_number: int,reviving: float) -> void:
	if hosting or not joined or round_number!=generation: return
	host_phase = phase
	local_revive_seconds = reviving
	var own := multiplayer.get_unique_id()
	for id: int in people:
		var p: Array = people[id]
		if id==own:
			if p.size()>5:
				if p[5]>battery_charge+1. and not spawn_sync:
					pickup_message = "FLASHLIGHT BATTERY"
					pickup_flash = 2.
				battery_charge = p[5]
				if spawn_sync or battery_charge<=0: set_flashlight(p[4])
			var delta: Vector3 = p[0]-player.position
			if spawn_sync or delta.length()>2.0: player.position = p[0]
			elif delta.length()>.22: player.position += delta*.22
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
		body.scale.y = 1.0 if p[2]>0 else .4
		body.get_node("Aim").rotation.x = p[3]
		body.get_node("Aim/Torch").visible = p[4] and p[2]>0
	for id: int in avatars.keys():
		if not people.has(id): remove_avatar(id)
	if stock.size()>ammo.size():
		weapon = 2
		pickup_message = "FLAMETHROWER"
		pickup_flash = 2.
	elif weapon>=stock.size(): weapon = Field.STARTING_WEAPON
	elif ammo[weapon]>0 and stock[weapon]<=0:
		weapon = loaded_slot(weapon,stock)
	ammo = stock
	kills = total_kills
	bunny_kills = total_bunnies
	headshots = total_headshots
	elapsed = clock
	level.guard_seen = seen
	if pasture_open and not level.relay.pasture_open:
		level.relay.pasture_open = true
		level.sound.gate_rattle(level.relay.pasture_gate.global_position)
	if powered and not level.powered:
		level.powered = true
		level.chapel.restore_power()
		level.chapel_light.visible = true
		level.relay.release_gate()
		level.sound.switch_on()
	if ready and not level.relay.ready_signal: level.sound.relay_response(level.relay.anchor)
	level.relay.ready_signal = ready
	remote_mobs = mobs
	for i in mobs.size():
		var row: Array = mobs[i]
		if i>=enemies.size():
			spawn_enemy(0,row[1],row[0],row[9] if row.size()>9 else -1)
			enemies.back().set_physics_process(false)
			if row[0]==1: level.crawlers.append(enemies.back())
		var enemy: CharacterBody3D = enemies[i]
		if enemy.kind==3: level.samurai = enemy
		var previous_pose: Transform3D = enemy.parts.global_transform
		enemy.position = row[1]
		enemy.rotation.y = row[2]
		if not row[3] and previous_pose.origin.distance_squared_to(row[1])<9:
			enemy.parts.global_transform = previous_pose
		else: enemy.parts.transform = Transform3D.IDENTITY
		enemy.active = row[6]
		enemy.hp = row[7]
		enemy.show_burn(row.size()>8 and row[8] and not row[3])
		var view: Node3D = enemy.parts.get_meta("infected_visual")
		if row[3]:
			if not enemy.dead:
				enemy.dead = true
				enemy.collision_layer = 0
				view.die(i)
		elif row[5]>=0:
			view.play_clip("field/Sword",1)
			view.animator.seek(row[5],true)
	remote_hares = rabbits
	for i in mini(rabbits.size(),level.hares.residents.size()):
		var h = level.hares.residents[i]
		if h.body.position.distance_squared_to(rabbits[i][0].origin)>9:
			h.body.transform = rabbits[i][0]
		if rabbits[i][1]: level.hares.apply_dead_visuals(h)
		elif h.dead: level.hares.revive(h)
		elif h.player.current_animation!=rabbits[i][2] and h.player.has_animation(rabbits[i][2]): h.player.play(rabbits[i][2])
	if supplies!=pickup_layout or (supplies.is_empty() and not pickups.is_empty()):
		pickup_layout = supplies
		for p in pickups: p.node.queue_free()
		pickups.clear()
		for p in supplies: spawn_pickup(p[0],p[1])
	if phase in ["win","dead"] and state!=phase:
		state = phase
		sync_cursor()
	network_label.text = "Team %d / %d" % [people.size(),TEAM_SIZE]
	if health<=0 and phase=="run": network_label.text += "  /  "+revive_status(reviving)
	elif phase=="pause": network_label.text += "  /  Host paused"

func _process(dt: float) -> void:
	if hosting or not joined or host_phase!="run": return
	var blend := 1.-exp(-dt*24)
	for id: int in remote_people:
		var body: CharacterBody3D = avatars[id]
		body.position = body.position.lerp(remote_people[id][0],blend)
		body.rotation.y = lerp_angle(body.rotation.y,remote_people[id][1],blend)
	for i in mini(remote_mobs.size(),enemies.size()):
		var e: CharacterBody3D = enemies[i]
		e.parts.transform = e.parts.transform.interpolate_with(Transform3D.IDENTITY,blend)
		var visual: Node3D = e.parts.get_meta("infected_visual")
		if e.dead: visual.advance_death(dt)
		elif remote_mobs[i][5]>=0: visual.animator.advance(dt)
		else: visual.tick("move",dt,remote_mobs[i][4])
	for i in mini(remote_hares.size(),level.hares.residents.size()):
		var hare = level.hares.residents[i]
		var pose: Transform3D = remote_hares[i][0]
		if pose.origin.distance_squared_to(player.position)>1024:
			hare.body.transform = pose
			hare.player.active = false
		else:
			hare.body.transform = hare.body.transform.interpolate_with(pose,blend)
			hare.player.active = not hare.dead

func _exit_tree() -> void:
	if wire!=null and wire.get_connection_status()!=MultiplayerPeer.CONNECTION_DISCONNECTED: wire.close()
	if multiplayer!=null and multiplayer.multiplayer_peer==wire: multiplayer.multiplayer_peer = null
	super()
