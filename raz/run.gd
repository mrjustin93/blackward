extends "res://friends_field.gd"
const EXIT := Vector3(-64,0,113)
const BOSS_WAVE := 6
var actors:Array = []
var bottles
var wave := 0
var stage := "ready"
var rest := 7.
var pending := []
var entry_bag := []
var last_entry := -1
var interval := 0.
var credits := 0
var choice := ""
var accounting := {}
var marker:Node3D
var encounter_rng := RandomNumberGenerator.new()
var gallery

func build_world() -> void:
	level = preload("res://raz/district.gd").new()
	add_child(level)
	world = level
	for section in ["world","forest"]:
		world.add_child(load("res://raz/"+section+".gd").new())

func _ready() -> void:
	super()
	selected_level = RAZ_MAP
	player.position = Vector3(0,.15,0)
	player.rotation.y = 0
	camera.far = 515
	player.platform_floor_layers = 1
	hud.set_script(preload("res://raz/overlay.gd"))
	hud.game = self
	enemies = actors
	bottles = load("res://raz/bottles.gd").new()
	add_child(bottles)
	bottles.setup(self)
	marker = Node3D.new()
	world.add_child(marker)
	marker.position = EXIT
	var flare := OmniLight3D.new()
	flare.position.y = 2.
	flare.light_color = Color("f95928")
	flare.light_energy = 10
	flare.omni_range = 13
	marker.add_child(flare)
	var sign := Label3D.new()
	sign.text = "EXTRACT  /  X"
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position.y = 3
	sign.pixel_size = .012
	sign.modulate = Color("ffd9a9")
	marker.add_child(sign)
	marker.hide()
	banner_time = 0.
	if hosting and joined: reset_match()
	gallery = preload("res://raz/portrait.gd").new()
	add_child(gallery)

func open_network() -> void:
	var args := OS.get_cmdline_user_args()
	var options:Dictionary = get_tree().get_meta("raz_options",{})
	if not options.is_empty(): get_tree().remove_meta("raz_options")
	var mode:int = options.get("mode",1 if "--host-raz" in args else (2 if "--join-raz" in args else 0))
	if mode:
		var host := mode==1
		var address := OS.get_environment("BLACKWARD_TEAM_URL")
		if host:
			hosting = true
			var server := WebSocketMultiplayerPeer.new()
			var port := OS.get_environment("BLACKWARD_TEAM_PORT").to_int()
			if not port: port = DEFAULT_PORT
			var bind_ip:String = options.get("ip",OS.get_environment("RAZ_BIND").strip_edges())
			if bind_ip.is_empty(): bind_ip = "127.0.0.1"
			if server.create_server(port,bind_ip)!=OK:
				disconnected("Cannot open RAZ host")
				return
			install_peer(server)
		else:
			if options.has("ip"):
				var port := OS.get_environment("BLACKWARD_TEAM_PORT").to_int()
				address = "ws://%s:%d" % [options.ip,port if port else DEFAULT_PORT]
			get_tree().set_meta("friends_options",{"host":false,"url":address})
			super()
	else:
		hosting = true
		joined = true

func clear_local_enemies() -> void:
	for unit in actors: unit.queue_free()
	actors.clear()

func reset_match() -> void:
	clear_local_enemies()
	for item in pickups: item.node.queue_free()
	pickups.clear()
	for zone in burn_zones: zone.node.queue_free()
	burn_zones.clear()
	for child in world.get_children():
		if child is RigidBody3D: child.queue_free()
	encounter_rng.randomize()
	pending.clear()
	entry_bag.clear()
	last_entry = -1
	accounting.clear()
	wave = 0
	banner_time = 0.
	headshots = 0
	kills = 0
	elapsed = 0
	credits = 0
	stage = "ready"
	rest = 7.
	interval = 0.
	choice = ""
	marker.hide()
	health = 100
	battery_charge = BATTERY_SECONDS
	player.position = Vector3(0,.15,0)
	player.velocity = Vector3.ZERO
	set_crouch(false)
	set_flashlight(true)
	shot_cd = 0
	pickup_flash = 0
	hurt_flash = 0
	throw_time = 0
	player.rotation.y = 0
	pitch = 0
	ammo = [40,180]
	weapon = 1
	ability_cd = 0
	grenade_cd = 0
	dash_time = 0
	state = "run"
	revive_time.clear()
	var ids := teammates.keys()
	teammates.clear()
	for id in ids:
		remove_avatar(id)
		add_member(id)
	for spot in [Vector3(-54,.45,12),Vector3(86,.45,57),Vector3(71,.45,-115),Vector3(-59,.45,124)]:
		spawn_pickup(spot,"battery")
		spawn_pickup(spot+Vector3.RIGHT*2,"ammo")
	spawn_pickup(Vector3(86,.45,67),"flamethrower")
	spawn_unit("ghost",Vector3(-57,.1,131))
	sync_cursor()

func restart_run() -> void:
	if not hosting or not joined or state not in ["pause","dead","win"]: return
	generation += 1
	bottles.setup(self)
	reset_match()
	if wire: round_reset.rpc(generation)

@rpc("authority","call_remote","reliable")
func round_reset(value:int) -> void:
	generation = value
	spawn_sync = true
	pending_jump = false
	weapon = Field.STARTING_WEAPON
	ammo = [40,180]
	player.position = Vector3(0,.15,0)
	player.rotation.y = 0.
	pitch = 0.
	set_crouch(false)
	shot_cd = 0.
	throw_time = 0.
	hurt_flash = 0.
	pickup_flash = 0.
	accounting.clear()
	clear_local_enemies()
	player.velocity = Vector3.ZERO
	ability_cd = 0
	grenade_cd = 0
	dash_time = 0
	banner_time = 0
	state = "run"
	host_phase = "run"
	bottles.setup(self)
	sync_cursor()

func spawn_unit(species:String,point:Vector3,boss:=false):
	var unit = load("res://raz/hunter.gd").new()
	# Register at the gate, never at the player's origin for one physics tick.
	unit.position = point
	unit.platform_floor_layers = 1
	world.add_child(unit)
	unit.setup(self,species)
	if boss: unit.elite()
	actors.append(unit)
	return unit

func start_wave() -> void:
	wave += 1
	stage = "fight"
	choice = ""
	interval = 0.
	var pool := ["drunk","meth","drunk"]
	if wave>=2: pool.append("police")
	if wave>=3: pool.append("brute")
	if wave%BOSS_WAVE==0: pending.append("alpha")
	for i in mini(5+wave*2+teammates.size()*3,55):
		pending.append(pool[encounter_rng.randi_range(0,pool.size()-1)])
	play_sound("slam",-10)

# The outer streets, drainage channel and forest trail are the only entry
# points. Shuffle all four sides on the host, then vary the exact position.
func perimeter_position(side:int) -> Vector3:
	var r := encounter_rng
	match side:
		0: return Vector3(r.randf_range(65.,106.),.22,-157.)
		1:
			var z := r.randf_range(53.,87.)
			return Vector3(147.,.12,z if r.randf()>.5 else -z)
		2:
			var z := r.randf_range(206.,208.)
			return Vector3(preload("res://raz/forest.gd").trail_x(z)+r.randf_range(-1.65,1.65),.12,z)
		_: return Vector3(-79.,-.53,r.randf_range(-76.,80.))

func valid_entry(point:Vector3) -> bool:
	for body in party_bodies():
		if point.distance_squared_to(body.position)<24.*24.: return false
	for unit in actors:
		if point.distance_squared_to(unit.position)<2.25: return false
	var shape := CapsuleShape3D.new()
	shape.height = 2.6
	shape.radius = .55
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY,point+Vector3.UP*1.3)
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func spawn_next() -> void:
	if pending.is_empty(): return
	if entry_bag.is_empty(): entry_bag = [0,1,2,3]
	for pass_index in 2:
		var options := entry_bag.duplicate() if pass_index==0 else [0,1,2,3]
		while not options.is_empty():
			var side:int = options.pop_at(encounter_rng.randi_range(0,options.size()-1))
			if side==last_entry and not options.is_empty():
				options.push_front(side)
				side = options.pop_back()
			for attempt in 5:
				var point := perimeter_position(side)
				if not valid_entry(point): continue
				entry_bag.erase(side)
				last_entry = side
				var species:String = pending.pop_front()
				var unit = spawn_unit("brute" if species=="alpha" else species,point,species=="alpha")
				unit.approaching = true
				return
	# If every approach is occupied, leave the enemy queued for the next tick.

func blast_area(pos: Vector3,radius: float,damage_value: float,stun: float) -> void:
	# Field ordinarily retains dead enemies. Waves release them immediately,
	# so give its shared blast implementation a stable iteration list.
	enemies = actors.filter(func(unit): return unit.kind!="ghost")
	super(pos,radius,damage_value,stun)
	enemies = actors

func slain(unit) -> void:
	if not actors.has(unit): return
	actors.erase(unit)
	unit.fall()
	kills += 1
	credits += 2 if unit.kind=="wolf" else 1
	if encounter_rng.randf()<.42 and pickups.size()<40:
		spawn_pickup(unit.position+Vector3.UP*.45,"ammo" if encounter_rng.randf()<.65 else "health")
	unit.queue_free()

func advance_level(dt:float) -> void:
	update_flashlight(dt)
	if not hosting or state!="run": return
	if health>0: update_pickups(dt)
	else:
		elapsed += dt
		update_powers(dt)
	bottles.tick(dt)
	for unit in actors.duplicate():
		if actors.has(unit): unit.tick(dt)
	if stage=="fight":
		interval -= dt
		if pending.size() and interval<=0 and actors.size()<18:
			spawn_next()
			interval = maxf(.45,1.8-wave*.14)
		if pending.is_empty() and actors.size()==1:
			stage = "extract" if wave==BOSS_WAVE else "trade"
			marker.visible = stage=="extract"
			rest = 18
			choice = ["armor","ammo","aid"][encounter_rng.randi_range(0,2)]
			for body in party_bodies(): stats(body).taken = false
	elif stage!="extract":
		rest -= dt
		if rest<=0: start_wave()
	for body in party_bodies():
		if body.position.y < -6: body.position = Vector3(0,1,0)
		var s := stats(body)
		s.time = maxf(0,s.time-dt)

func party_bodies() -> Array:
	var bodies := [player]
	for m in teammates.values(): bodies.append(m.body)
	return bodies

func stats(body) -> Dictionary:
	if not accounting.has(body): accounting[body] = {"time":0.,"shock":false,"armor":0.,"taken":false}
	return accounting[body]

func afflict(body,seconds:float,taze:bool) -> void:
	var s := stats(body)
	if taze:
		s.armor = 0.
		if body==player: dash_time = 0
		else:
			for m in teammates.values():
				if m.body==body: m.dash = 0.
	if taze or s.time<=0 or not s.shock:
		if s.shock!=taze: s.time = 0.
		s.shock = taze
		s.time = maxf(s.time,seconds)

func hurt_target(body:CharacterBody3D,amount:float) -> void:
	var s := stats(body)
	var saved := minf(amount*.65,s.armor)
	s.armor -= saved
	super(body,amount-saved)

func movement(body) -> float:
	var s := stats(body)
	return 1. if s.time<=0 else (0. if s.shock else .43)

func guest_controls_enabled() -> bool:
	return super() and not spawn_sync and not (gallery and gallery.visible)

func guest_motion() -> Vector2:
	# Send the unscaled stick. The authoritative simulation applies fear once.
	return Vector2.ZERO if gallery and gallery.visible else super.move_input()

func move_input() -> Vector2:
	return guest_motion()*movement(player)
func jump() -> void:
	if movement(player)>0: super()
func execute_ability() -> void:
	if movement(player)>0 or ability_index!=0: super()
func use_member_equipment(id:int,throwing:bool,index:int) -> void:
	if teammates.has(id) and not throwing and index==0 and movement(teammates[id].body)==0: return
	super(id,throwing,index)
func move_teammate(member:Dictionary,dt:float) -> void:
	var old:Vector2 = member.move
	member.move *= movement(member.body)
	if movement(member.body)==0: member.jump = false
	super(member,dt)
	member.move = old
func make_avatar(id:int,solid:bool) -> CharacterBody3D:
	var body := super(id,solid)
	body.platform_floor_layers = 1
	return body

func limit_member(body:CharacterBody3D) -> void:
	if body.position.y < -6: body.position = Vector3(0,1,0)
func enemy_aim_height(_enemy:CharacterBody3D) -> float: return 1.32
func bullet_hit(query:PhysicsRayQueryParameters3D) -> Dictionary:
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider in actors:
		hit.headshot = hit.position.y-hit.collider.position.y>1.52
	return hit

func wave_objective() -> String:
	match stage:
		"ready": return "First contact in %d" % ceili(rest)
		"trade": return "%ds    /    X  Take %s    ·    Z  Buy armor (4)    C  Ammo (2)" % [ceili(rest),choice]
		"extract": return "X  Extract at SW trail     /     Host  N  Continue endless"
		_: return "%s   ·   %d remaining" % ["HUNT THE ALPHA" if wave%BOSS_WAVE==0 else "HOLD THE LOT",pending.size()+maxi(0,actors.size()-1)]

func _input(event:InputEvent) -> void:
	if gallery and gallery.visible: return
	if event is InputEventJoypadButton and state=="run" and joined and gamepads.accepts(event.device):
		if event.button_index==JOY_BUTTON_BACK: return
		if event.pressed and Input.is_joy_button_pressed(event.device,JOY_BUTTON_BACK):
			var shortcuts := {JOY_BUTTON_LEFT_SHOULDER:KEY_T,JOY_BUTTON_RIGHT_SHOULDER:KEY_V,JOY_BUTTON_A:KEY_X,JOY_BUTTON_DPAD_LEFT:KEY_Z,JOY_BUTTON_DPAD_RIGHT:KEY_C,JOY_BUTTON_X:KEY_N}
			if shortcuts.has(event.button_index):
				if hosting: interact(1,shortcuts[event.button_index])
				else: request_action.rpc_id(1,shortcuts[event.button_index])
				return
	if event is InputEventKey and event.pressed and not event.echo and state=="run" and joined:
		var key:int = event.physical_keycode
		if key==KEY_F8: return
		if key in [KEY_T,KEY_V,KEY_X,KEY_Z,KEY_C,KEY_N]:
			if hosting: interact(1,key)
			else: request_action.rpc_id(1,key)
			return
	super(event)

@rpc("any_peer","call_remote","reliable")
func request_action(key:int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if hosting and teammates.has(id): interact(id,key)

func interact(id:int,key:int) -> void:
	if not hosting or state!="run": return
	var local := id==1
	var body:CharacterBody3D = player if local else teammates[id].body
	var life:float = health if local else teammates[id].hp
	if life<=0: return
	var s := stats(body)
	if key in [KEY_T,KEY_V]:
		var aim:Basis = camera.global_basis if local else body.basis*Basis(Vector3.RIGHT,teammates[id].pitch)
		bottles.use_item(body,aim,key==KEY_V)
	elif stage=="extract":
		if key==KEY_X and body.position.distance_to(EXIT)<6:
			state = "win"
			sync_cursor()
		elif key==KEY_N and local:
			stage = "trade"
			rest = 15
			marker.hide()
	elif stage=="trade":
		var offer := ""
		if key==KEY_X and not s.taken:
			offer = choice
			s.taken = true
		elif key==KEY_Z and credits>=4 and s.armor<90:
			credits -= 4
			offer = "armor"
		elif key==KEY_C and credits>=2:
			credits -= 2
			offer = "ammo"
		match offer:
			"ammo":
				var stock:Array = ammo if local else teammates[id].ammo
				stock[0] += 12
				stock[1] += 50
			"armor": s.armor = minf(90,s.armor+30)
			"aid":
				if local: health = minf(100,health+50)
				else: teammates[id].hp = minf(100,life+50)

func broadcast_world() -> void:
	var people := {1:[player.position,player.rotation.y,health,pitch,lamp.visible]}
	for id in teammates:
		var m:Dictionary = teammates[id]
		people[id] = [m.body.position,m.body.rotation.y,m.hp,m.pitch,m.light,m.battery]
	var mobs := []
	for unit in actors: mobs.append(unit.snapshot())
	var supplies := []
	for p in pickups: supplies.append([Vector3(p.node.position.x,p.base,p.node.position.z),p.kind])
	var glass:Array = bottles.snapshot()
	for id in teammates:
		receive_raz.rpc_id(id,generation,people,mobs,supplies,teammates[id].ammo,glass,stats(teammates[id].body),[state,stage,wave,rest,choice,credits,kills,elapsed,pending.size()])

@rpc("authority","call_remote","unreliable_ordered")
func receive_raz(round_number:int,people:Dictionary,mobs:Array,supplies:Array,stock:Array,glass:Array,effects:Dictionary,progress:Array) -> void:
	if hosting or not joined or round_number!=generation: return
	host_phase = progress[0]
	stage = progress[1]
	wave = progress[2]
	rest = progress[3]
	choice = progress[4]
	credits = progress[5]
	kills = progress[6]
	elapsed = progress[7]
	pending.resize(progress[8])
	marker.visible = stage=="extract"
	accounting[player] = effects
	if movement(player)==0: dash_time = 0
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
	# Never slide another hunter into a dead actor's animation or audio state.
	var previous := {}
	for actor in actors: previous[actor.remote_id] = actor
	for row in mobs:
		var actor = previous.get(row[18])
		if not actor: actor = spawn_unit(row[0],row[1])
		actor.sync(row)
		previous.erase(row[18])
	for actor in previous.values():
		actors.erase(actor)
		actor.fall()
		actor.queue_free()
	bottles.sync(glass)
	if supplies!=pickup_layout:
		pickup_layout = supplies
		for item in pickups: item.node.queue_free()
		pickups.clear()
		for item in supplies: spawn_pickup(item[0],item[1])
	if host_phase in ["win","dead"] and state!=host_phase:
		state = host_phase
		sync_cursor()

func sync_cursor() -> void:
	if gallery and gallery.visible and state!="run": gallery.close()
	super()

func _process(dt:float) -> void:
	if not hosting and joined:
		super(dt)
		if host_phase=="run":
			for actor in actors: actor.remote_tick(dt)

func peer_left(id:int) -> void:
	if teammates.has(id): accounting.erase(teammates[id].body)
	super(id)

func draw_survey(canvas:Control,rect:Rect2) -> void:
	preload("res://raz/survey.gd").draw(canvas,self,rect,true)

func fire_held() -> bool:
	return false if gallery and gallery.visible else super()

func return_to_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().set_meta("ui_selected_level",RAZ_MAP)
	get_tree().set_meta("ui_open_map_select",true)
	if controller_active: get_tree().set_meta("field_pad",active_pad)
	get_tree().change_scene_to_file("res://main.tscn")
