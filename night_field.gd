extends Node3D


const PLAYER_START := Vector3(-8,0,180)
const STARTING_WEAPON := 1 # Automatic rifle
const START := Vector3(-8, 0, 28)
const EXTRACTION := Vector3(-8,0,154)
const CHAPEL_ORIGIN := Vector3(9,0,-23)
const BREAKER := CHAPEL_ORIGIN + preload("res://night_chapel.gd").CABINET
const TRACK: Array[Vector3] = [Vector3(-8,0,28), Vector3(-5,0,15), Vector3(-11,0,6), Vector3(-6,0,-3), Vector3(5,0,-9), Vector3(9,0,-17)]
const OUTBOUND := [Vector3(-5,0,10),Vector3(-13,0,4),Vector3(-6,0,-5),Vector3(4,0,-8),Vector3(8,0,-13)]
const RETURN_GROUP := [Vector3(-16,0,7),Vector3(-4,0,2),Vector3(-1,0,11),Vector3(7,0,5)]
const MEADOW_GROUP := [Vector3(-16,0,23),Vector3(5,0,24),Vector3(3,0,31)]
var blood := preload("res://field_blood.gd").new()
var hares := preload("res://night_hares.gd").new()
var sound := preload("res://night_field_sound.gd").new()
var meadow := preload("res://night_meadow.gd").new()
var ground := preload("res://night_terrain.gd").new()
var air := preload("res://night_field_air.gd").new()
var encounters := preload("res://field_encounters.gd").new()
var relay := preload("res://night_field_props.gd").new()
var game: Node3D
var actor: CharacterBody3D
var chapel_light := OmniLight3D.new()
var chapel := preload("res://night_chapel.gd").new()
var powered := false
var samurai: CharacterBody3D
var guard_seen := false
var crawlers: Array[CharacterBody3D] = []
var checkpoint := {}
var watcher: CharacterBody3D
var beam_time := 0.0
var sleepers: Array[CharacterBody3D] = []
var finished := false
var scare_played := false

func build() -> void:
	add_child(blood)
	add_child(encounters)
	encounters.setup(self)
	build_lighting(self,air,game.preferences.field_daylight,game.mobile_device)
	add_child(ground)
	ground.build(TRACK)
	add_child(meadow)
	var station := EXTRACTION+preload("res://night_field_props.gd").OFFSET
	meadow.build(ground,Vector2(station.x,station.z),game.mobile_device)
	add_child(relay)
	relay.build(ground,EXTRACTION)
	grow_woods()
	var understory := preload("res://night_understory.gd").new()
	add_child(understory)
	understory.build(ground)
	build_chapel()
	add_child(hares)
	hares.build(ground,game)
	add_child(sound)
	sound.build(self,CHAPEL_ORIGIN,BREAKER)
	var outbound_first: int = game.enemies.size()
	spawn_group(OUTBOUND,true,true)
	encounters.prepare_outbound(outbound_first)
	var hidden_tool := CHAPEL_ORIGIN+Vector3(2.5,0,-8.2)
	hidden_tool.y = ground.elevation(hidden_tool)+.4
	game.spawn_pickup(hidden_tool,"flamethrower")
	for point: Vector3 in [Vector3(-7,0,116),CHAPEL_ORIGIN+Vector3(-2.8,0,2)]:
		point.y = ground.elevation(point)+.4
		game.spawn_pickup(point,"battery")
	for spot in [Vector3(-6,0,15),Vector3(7,0,-13)]:
		spot.y = ground.elevation(spot)+0.4
		game.spawn_pickup(spot,"ammo" if spot.z>0 else "health")
	prepare_reserve()

static func build_lighting(parent: Node3D,air_node: Node3D,daylight := false,mobile := false) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://assets/night_field/night_sky.gdshader")
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.06
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = environment
	parent.add_child(air_node)
	air_node.build(environment,CHAPEL_ORIGIN+Vector3(1.42,2.13,6.69))
	parent.add_child(atmosphere)
	var moon := DirectionalLight3D.new()
	moon.shadow_bias = 0.10
	moon.shadow_normal_bias = 2.5
	moon.directional_shadow_max_distance = 55.0
	moon.shadow_enabled = true
	parent.add_child(moon)
	air_node.configure_lighting(environment,moon,daylight,mobile)

# Keep the first crossing's enemy rigs ready before the player reaches a spawn band.
var reserve := {}

func prepare_reserve() -> void:
	var prepared := {0:[],1:[]}
	for band: int in SOUTH_BANDS:
		for i in SOUTH_SITES[band].size():
			var kind := int(i==SOUTH_SITES[band].size()-1 and band!=43)
			game.spawn_enemy(0,Vector3.ZERO,kind,prepared[kind].size())
			var enemy: CharacterBody3D = game.enemies.pop_back()
			enemy.hide()
			enemy.set_physics_process(false)
			enemy.collision_layer = 0
			enemy.collision_mask = 0
			prepared[kind].append(enemy)
	reserve = prepared

var south_groups := {}
const SOUTH_SITES := {
	169:[Vector3(-17,0,153),Vector3(7,0,149),Vector3(-4,0,156)],
	151:[Vector3(-6,0,131),Vector3(6,0,130),Vector3(-18,0,134),Vector3(1,0,138)],
	125:[Vector3(-11,0,109),Vector3(5,0,104),Vector3(-19,0,101),Vector3(-4,0,113)],
	76:[Vector3(-4,0,61),Vector3(-14,0,64),Vector3(2,0,58),Vector3(12,0,53),Vector3(-17,0,51),Vector3(-8,0,62)],
	43:[Vector3(-13,0,30),Vector3(-3,0,31),Vector3(7,0,25),Vector3(-18,0,22)]}
const SOUTH_BANDS := [169,151,125,76,43]

func populate_south() -> void:
	for z: int in SOUTH_BANDS:
		if south_groups.has(z) or absf(actor.position.z-z)>5: continue
		south_groups[z] = true
		var first: int = game.enemies.size()
		spawn_group(SOUTH_SITES[z],z in [169,151,125,76])
		encounters.prepare_south(z,first)
		if z==151:
			watcher = game.enemies[first]
			watcher.active = false
			watcher.rotation.y = -PI*.45

func spawn_group(sites: Array, with_crawler := false, wait_in_cover := false) -> void:
	for i in sites.size():
		var spot: Vector3 = sites[i]
		spot.y = ground.elevation(spot)+0.12
		var kind := 1 if with_crawler and i==sites.size()-1 else 0
		game.spawn_enemy(0,spot,kind)
		if kind==1: crawlers.append(game.enemies.back())
		if wait_in_cover: sleepers.append(game.enemies.back())
		elif game.state=="run": game.enemies.back().active = true

func grow_woods() -> void:
	var trees := preload("res://night_woods.gd").new()
	add_child(trees)
	trees.build(self,game.mobile_device)

func watch_flashlight(dt: float) -> void:
	if watcher==null or watcher.dead or watcher.active: return
	var face := watcher.position+Vector3.UP*1.65
	var delta: Vector3 = face-game.camera.global_position
	if delta.length_squared()<3.5*3.5 or watcher.hp<95:
		watcher.active = true
		return
	var lit := false
	if game.lamp.visible and delta.length_squared()<27*27 and -game.camera.global_basis.z.dot(delta.normalized())>.955:
		var ray := PhysicsRayQueryParameters3D.create(game.camera.global_position,face,1)
		lit = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	beam_time = clampf(beam_time+(dt if lit else -dt*1.8),0,1.6)
	var turn := angle_difference(watcher.rotation.y,atan2(-delta.x,-delta.z))
	watcher.parts.get_meta("infected_visual").watch_light(dt,turn,beam_time)
	if beam_time>.95:
		watcher.rotation.y = lerp_angle(watcher.rotation.y,atan2(-delta.x,-delta.z),dt*1.25)
	if beam_time>=1.6: watcher.active = true

func build_chapel() -> void:
	add_child(chapel)
	chapel.position = CHAPEL_ORIGIN
	chapel.build()
	add_child(chapel_light)
	chapel_light.position = Vector3(9,3,-21)
	chapel_light.light_color = Color("#ffc579")
	chapel_light.omni_range = 10
	chapel_light.visible = false

func can_use_breaker() -> bool:
	return can_use_breaker_at(actor.position)

func can_use_breaker_at(spot: Vector3) -> bool:
	var local := spot-CHAPEL_ORIGIN
	return not powered and absf(local.x)<4.44 and local.z> -5.93 and local.z<5.9 and spot.distance_to(BREAKER)<2.65

func use_breaker() -> void:
	if can_use_breaker(): power_on()

func power_on() -> void:
	if powered: return
	powered = true
	chapel_light.visible = true
	chapel.restore_power()
	relay.release_gate()
	sound.switch_on()
	encounters.on_power()
	for hare in hares.residents: hares.revive(hare)
	for enemy in game.enemies.duplicate():
		if enemy.dead and enemy.kind!=3:
			spawn_group([enemy.get_meta("spawn_point",enemy.position)],enemy.kind==1,true)
	encounters.edge_rushes.clear()
	var cache := Vector3(-14.8,0,19.1)
	cache.y = ground.elevation(cache)+.40
	game.spawn_pickup(cache,"ammo")

# Dictionary insertion order gives waiting pursuers the next available turns.
const REPLANS_PER_TICK := 2
var pending_routes := {}
var route_frame := -1
var replans_this_tick := 0

func refresh_route_budget() -> void:
	var frame := Engine.get_physics_frames()
	if frame!=route_frame:
		route_frame = frame
		replans_this_tick = 0

func request_heading(enemy: CharacterBody3D,goal: Vector3) -> void:
	refresh_route_budget()
	if replans_this_tick<REPLANS_PER_TICK and pending_routes.is_empty():
		plan_heading(enemy,goal)
	else:
		pending_routes[enemy] = goal

func advance_routes() -> void:
	refresh_route_budget()
	while replans_this_tick<REPLANS_PER_TICK and not pending_routes.is_empty():
		var enemy = pending_routes.keys()[0]
		var goal: Vector3 = pending_routes[enemy]
		pending_routes.erase(enemy)
		if is_instance_valid(enemy) and enemy.active and not enemy.dead:
			plan_heading(enemy,goal)

func plan_heading(enemy: CharacterBody3D,goal: Vector3) -> void:
	replans_this_tick += 1
	var heading := direction_to(enemy.position,goal,enemy)
	enemy.route_direction = heading if enemy.returning_to_relay else spread_pack(enemy,heading)

func direction_to(a: Vector3,b: Vector3,enemy: CharacterBody3D = null) -> Vector3:
	var encounter_route = encounters.direction_to(a,b,enemy)
	if encounter_route!=null: return encounter_route
	# Bring distant infected back onto the open trail around the woodland props.
	var target := b
	if enemy!=null and enemy.kind==3 and enemy.returning_to_relay and b.z>130:
		if a.z<26: return direction_to(a,START)
		if a.z<142: target = Vector3(-6,0,minf(a.z+8.,144.))
	if target==b and maxf(a.z,b.z)<32 and b.distance_to(a)>8.0:
		var best := INF
		var cursor := 0
		for i in ground.trail.size():
			var distance := a.distance_squared_to(ground.trail[i])
			if distance<best:
				best = distance
				cursor = i
		var toward := 2 if b.z<a.z else -2
		target = ground.trail[clampi(cursor+toward,0,ground.trail.size()-1)]
		if target.distance_squared_to(b)>a.distance_squared_to(b): target = b
	var flat := target-a
	flat.y = 0
	return flat.normalized()

func spread_pack(enemy: CharacterBody3D,heading: Vector3) -> Vector3:
	var space := Vector3.ZERO
	for other in game.enemies:
		if enemy==other or not other.active or other.dead: continue
		var gap: Vector3 = enemy.position-other.position
		gap.y = 0
		var squared := gap.length_squared()
		if squared>=1.10: continue
		if squared<.0001:
			gap = Vector3.RIGHT if enemy.get_instance_id()>other.get_instance_id() else Vector3.LEFT
		space += gap.normalized()*(1.-smoothstep(.10,1.10,squared))
	return (heading+space.limit_length(1.)*.80).normalized()

func tick(dt: float) -> void:
	actor.position.x = clampf(actor.position.x,-40,40)
	actor.position.z = clampf(actor.position.z,-40,ground.SOUTH_LIMIT)
	populate_south()
	if powered:
		for band: int in [32,72,110,142]:
			var key := "return_%d" % band
			if south_groups.has(key) or absf(actor.position.z-band)>6: continue
			south_groups[key] = true
			spawn_group([Vector3(-19,0,band+11),Vector3(5,0,band+13),Vector3(-5,0,band+16)],true)
	if relay.push_pasture_gate(actor.position):
		sound.gate_rattle(relay.pasture_gate.global_position+Vector3(2.3,.65,0))
		if watcher!=null and not watcher.dead: watcher.active = true
	watch_flashlight(dt)
	encounters.update(dt)
	hares.try_opening_scare(actor.position)
	for index in range(sleepers.size()-1,-1,-1):
		var sleeper := sleepers[index]
		if sleeper.dead or sleeper.active:
			sleepers.remove_at(index)
		elif encounters.managed(sleeper):
			continue
		elif actor.position.distance_squared_to(sleeper.position)<(110 if sleeper.kind==1 else 230):
			sleeper.active = true
			sleepers.remove_at(index)
	if powered and not scare_played and actor.position.z>5:
		scare_played = true
		hares.cross_trail()
		spawn_group(MEADOW_GROUP,false,true)
		var rush_at := actor.position + actor.basis.x*2.5
		sound.disturb(rush_at)
		meadow.disturb(Vector2(rush_at.x,rush_at.z))
	var local := actor.position-CHAPEL_ORIGIN
	if powered and samurai==null and local.z>6.5:
		if checkpoint.is_empty(): save_checkpoint()
		var guard_spot := relay.anchor+Vector3(1.8,0,-3.0)
		guard_spot.y = ground.elevation(guard_spot)+.12
		game.spawn_enemy(0,guard_spot,3)
		samurai = game.enemies.back()
		samurai.rotation.y = -PI*.70
	if samurai!=null:
		if samurai.dead and not relay.ready_signal:
			relay.ready_signal = true
			sound.relay_response(relay.anchor)
		elif not samurai.dead:
			var distance := actor.position.distance_to(samurai.position)
			if distance<16: hares.flee_relay(samurai.position)
			if distance<9: samurai.active = true
			if not guard_seen and distance<16:
				var eye := actor.position+Vector3.UP*1.55
				var chest := samurai.position+Vector3.UP*1.5
				var bearing := (chest-eye).normalized()
				if -actor.basis.z.dot(bearing)>.44:
					var sight := PhysicsRayQueryParameters3D.create(eye,chest,1)
					guard_seen = get_world_3d().direct_space_state.intersect_ray(sight).is_empty()
			if samurai.hp<900: guard_seen = true
	var indoors := absf(local.x)<4.5 and absf(local.z)<6.0
	sound.update(dt,indoors)
	meadow.update_gust(dt)
	meadow.track_crawlers(crawlers,actor.position)
	hares.update(dt,actor.position)
	air.update(dt,powered)
	chapel.update(dt)
	if relay.ready_signal and game.state=="run" and actor.position.distance_to(relay.anchor)<2.85:
		finished = true
		sound.extract(relay.anchor)
		hares.set_suspended(true)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		game.state = "win"
		game.sync_cursor()

func save_checkpoint() -> void:
	var mobs := []
	for enemy in game.enemies:
		if not enemy.dead: mobs.append([enemy.kind,enemy.transform,enemy.hp,enemy.active,enemy==watcher,encounters.save_enemy(enemy),enemy.student_style])
	var supplies := []
	for item in game.pickups:
		var spot: Vector3 = item.node.position
		spot.y = item.base
		supplies.append([spot,item.kind])
	var lost_hares := []
	for i in hares.residents.size():
		if hares.residents[i].dead: lost_hares.append(i)
	checkpoint = {"pose":actor.transform,"ammo":game.ammo.duplicate(),"health":game.health,
		"weapon":game.weapon,"ability":game.ability_index,"grenade":game.grenade_index,
		"kills":game.kills,"bunny_kills":game.bunny_kills,"headshots":game.headshots,"elapsed":game.elapsed,"mobs":mobs,"supplies":supplies,
		"bands":south_groups.duplicate(),"lost_hares":lost_hares,"lamp":game.lamp.visible,
		"battery":game.battery_charge,
		"pasture":relay.pasture_open,"lookout":hares.lookout_fled,"encounters":encounters.save_state(),"hare_encounters":hares.save_encounter_state()}
	game.banner = "CHECKPOINT / JAPANESE CHURCH EXIT"
	game.banner_time = 2.2

func restore_checkpoint(saved: Dictionary) -> void:
	pending_routes.clear()
	checkpoint = saved
	powered = true
	chapel.restore_power()
	relay.release_gate()
	relay.service_gate.rotation.y = -1.48
	relay.pasture_open = saved.pasture
	if relay.pasture_open: relay.pasture_gate.rotation.y = 1.45
	hares.lookout_fled = saved.lookout
	chapel.update(5)
	chapel_light.visible = true
	sound.mains.play()
	actor.transform = saved.pose
	hares.restore_encounter_state(saved.get("hare_encounters",{}))
	encounters.restore_state(saved.get("encounters",{}))
	game.ammo = saved.ammo.duplicate()
	game.health = saved.health
	game.kills = saved.kills
	game.bunny_kills = saved.get("bunny_kills",0)
	game.headshots = saved.get("headshots",0)
	game.elapsed = saved.elapsed
	game.weapon = saved.weapon
	game.ability_index = saved.ability
	game.grenade_index = saved.grenade
	game.battery_charge = clampf(saved.get("battery",game.BATTERY_SECONDS),0.,game.BATTERY_SECONDS)
	game.set_flashlight(saved.lamp)
	south_groups = saved.bands.duplicate()
	for enemy in game.enemies:
		enemy.get_parent().remove_child(enemy)
		enemy.queue_free()
	game.enemies.clear()
	crawlers.clear()
	sleepers.clear()
	watcher = null
	for mob: Array in saved.mobs:
		game.spawn_enemy(0,mob[1].origin,mob[0],mob[6] if mob.size()>6 else -1)
		var enemy: CharacterBody3D = game.enemies.back()
		enemy.transform = mob[1]
		enemy.hp = mob[2]
		enemy.active = mob[3]
		if mob.size()>5: encounters.restore_enemy(enemy,mob[5])
		if mob[4]: watcher = enemy
		elif not enemy.active and not encounters.managed(enemy): sleepers.append(enemy)
		if enemy.kind==1: crawlers.append(enemy)
	for item in game.pickups: item.node.queue_free()
	game.pickups.clear()
	for item: Array in saved.supplies: game.spawn_pickup(item[0],item[1])
	for index: int in saved.lost_hares:
		var hare = hares.residents[index]
		hares.apply_dead_visuals(hare)
		hare.body.hide()
	game.banner = "JAPANESE CHURCH EXIT / RETURN TO THE RELAY"
	game.banner_time = 2


