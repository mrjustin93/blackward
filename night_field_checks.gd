extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func controller_button(button: JoyButton, device: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = true
	return event

func simulate_gamepad(field: Node3D) -> void:
	field.gamepads.list_devices = func(): return [2,3]
	field.gamepads.get_name = func(device): return "Xbox Controller" if device==2 else "Flight Joystick"
	field.gamepads.get_info = func(_device): return {}
	field.gamepads.is_known = func(_device): return true
	field._input(controller_button(JOY_BUTTON_X,3))
	assert(field.lamp.visible)
	field._input(controller_button(JOY_BUTTON_X,2))
	assert(not field.lamp.visible and field.controller_active)
	field._input(controller_button(JOY_BUTTON_X,2))
	field._input(controller_button(JOY_BUTTON_START,2))
	assert((field.state=="pause") and field.level.sound.air.stream_paused)
	assert(field.level.sound.music.stream_paused)
	field._input(controller_button(JOY_BUTTON_START,2))
	assert(not (field.state=="pause") and not field.level.sound.air.stream_paused)
	assert(field.level.sound.music.playing and not field.level.sound.music.stream_paused and field.level.sound.music.stream.loop)
	field.pad_connection(2,false)
	assert((field.state=="pause"))
	field._input(controller_button(JOY_BUTTON_START,2))
	assert(not (field.state=="pause"))
	field.set_input_scheme(false)

func check_sword(game: Node3D) -> void:
	var boss: CharacterBody3D = game.level.samurai
	var saved: Transform3D = game.player.transform
	var start := Vector3(3,0,24)
	start.y = game.level.ground.elevation(start)+.08
	boss.position = start
	boss.set_physics_process(false)
	boss.visual = boss.parts.get_meta("infected_visual")
	var toward := Vector3.BACK*2
	game.player.position = start+toward
	var hp: float = game.health
	boss.swing_time = -1
	boss.sword_attack(boss.STRIKE*.5,toward,game.player)
	assert(game.health==hp and boss.visual.current_clip=="field/Sword")
	game.player.position.x += 1.4
	boss.sword_attack(boss.STRIKE*.5+.01,toward,game.player)
	assert(game.health==hp,"Stepping aside during the wind-up must clear the blade")
	boss.sword_attack(boss.RECOVERED,toward,game.player)
	boss.position = start
	game.player.position = start+toward
	await physics_frame
	hp = game.health
	boss.sword_attack(boss.STRIKE*.5,toward,game.player)
	boss.sword_attack(boss.STRIKE*.5+.01,toward,game.player)
	assert(game.health==hp-28,"A player in the committed swing must take one hit")
	boss.sword_attack(.20,toward,game.player)
	assert(game.health==hp-28)
	game.player.transform = saved

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var select := InputEventKey.new()
	select.physical_keycode = KEY_RIGHT
	select.pressed = true
	current_scene._input(select)
	assert(current_scene.selected_level==1 and current_scene.state=="menu")
	select.physical_keycode = KEY_ENTER
	current_scene._input(select)
	await scene_changed
	var game = current_scene
	var field = game.level
	assert(game.scene_file_path == "res://night_field.tscn")
	assert(game.weapon==1 and game.gun_models[1].visible and not game.gun_models[0].visible)
	field.use_breaker()
	assert(not field.powered)
	assert(field.actor.position.z==field.PLAYER_START.z and field.actor.position.y>=field.ground.elevation(field.PLAYER_START))
	var spawn: Vector3 = field.START+Vector3.UP*.12
	field.actor.position = field.BREAKER + Vector3(0,-1.35,-1.05)
	field.use_breaker()
	assert(not field.powered)
	field.actor.position = spawn
	simulate_gamepad(game)
	assert(game.remaining()>=5 and game.gun_models.size()==3)
	var tool: Dictionary = game.pickups.filter(func(p): return p.kind=="flamethrower")[0]
	assert(tool.node.position.z<field.CHAPEL_ORIGIN.z-6)
	var previous_pose: Transform3D = game.player.transform
	game.player.position = tool.node.position
	game.update_pickups(0.)
	assert(game.weapon==2 and game.ammo[2]==game.Flamer.FUEL)
	game.shoot()
	assert(game.ammo[2]==game.Flamer.FUEL-1)
	game.player.transform = previous_pose
	assert(game.ability_names.size()==3 and game.grenade_names.size()==3)
	var initial_count: int = game.enemies.size()
	assert(game.enemies.all(func(e): return e.kind!=3))
	var crawler = game.enemies[field.OUTBOUND.size()-1]
	var rig = crawler.parts.get_meta("infected_visual")
	assert(rig.animator.current_animation=="field/Crawl")
	var hip := int(rig.skeleton.find_bone("mixamorig_Hips"))
	assert(rig.skeleton.get_bone_global_pose(hip).origin.y<.60)
	var drops: int = game.pickups.size()
	for enemy in game.enemies: enemy.damage(1200.0)
	assert(game.remaining()==0 and game.pickups.size()==drops+initial_count)
	# Exercise the wind-up, midair sidestep and landing before walking the full trail.
	var rabbits = field.hares
	assert(rabbits.residents.size()==83)
	# Isolate each combat assertion from unrelated nearby pursuers.
	var all_hares: Array = rabbits.residents.duplicate()
	var rabbit = all_hares[8]
	rabbits.residents.assign([rabbit])
	for clip in ["Listen","Coil","Bound"]: assert(rabbit.player.has_animation(clip))
	var before: float = game.health
	rabbits.threaten(rabbit,rabbit.point+Vector2(0,3.5))
	var committed: Vector2 = rabbit.land
	rabbits.update(.16,field.START)
	assert(rabbit.windup>0 and not rabbit.running)
	rabbits.update(rabbits.WARNING_TIME-.15,field.START)
	assert(rabbit.lunging and rabbit.land==committed)
	rabbits.update(.3,field.START+Vector3.RIGHT*2)
	assert(rabbit.body.position.y-rabbits.on_ground(rabbit.point).y>1)
	rabbits.update(.31,field.START+Vector3.RIGHT*3)
	assert(not rabbit.lunging and rabbit.running)
	assert(game.health==before,"A sidestep must dodge the bite")
	var biter = all_hares[1]
	rabbits.residents.assign([biter])
	var victim: Vector3 = rabbits.on_ground(biter.point+Vector2(0,2))
	rabbits.threaten(biter,Vector2(victim.x,victim.z))
	rabbits.update(rabbits.WARNING_TIME+.01,victim)
	for frame in 40: rabbits.update(1.0/60,victim)
	assert(game.health==before-4,"A connected leap must deal damage exactly once")
	rabbits.residents.assign(all_hares)
	# The remaining section checks navigation/progression; aggression has its own suite.
	for resident in rabbits.residents: resident.recovery = 999.0
	await physics_frame
	await physics_frame
	var camera_pose: Transform3D = game.camera.transform
	for gun in 2:
		var target = rabbits.residents[6+gun]
		var aim: Vector3 = target.body.global_position+Vector3.UP*.30
		game.camera.global_position = aim+Vector3.UP*2+Vector3.BACK*.2
		game.camera.look_at(aim)
		game.weapon = gun
		game.shot_cd = 0
		game.shoot()
		assert(target.dead and target.hitbox.collision_layer==0,"Both guns must hit hares")
	game.camera.transform = camera_pose
	# Sample the continuous terrain collider throughout the extension.
	for z in range(35,201,5):
		var probe := PhysicsRayQueryParameters3D.create(Vector3(0,12,z),Vector3(0,-8,z),1)
		var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(probe)
		assert(not hit.is_empty() and absf(hit.position.y-field.ground.elevation(Vector3(0,0,z)))<.24)
	game.player.position = Vector3(0,4,206)
	field.tick(.016)
	assert(game.player.position.z==200)
	game.player.position = spawn
	var forward := InputEventKey.new()
	forward.physical_keycode = KEY_W
	forward.pressed = true
	Input.parse_input_event(forward)
	var route: Array = field.TRACK.duplicate()
	route.pop_front()
	route.append(Vector3(9,0,-27.4))
	route.append(Vector3(7.4,0,-27.35))
	var back := route.duplicate()
	back.reverse()
	back.append(field.START)
	# Test map collisions on the full return walk independently of crowd blocking.
	field.actor.set_collision_mask_value(2,false)
	game.health = 10000
	for z in [56,90,124,146]: back.append(Vector3(-6,0,z))
	back.append(field.relay.anchor+Vector3(1.5,0,0))
	for leg in [route,back]:
		for target: Vector3 in leg:
			for step in 500:
				var delta: Vector3 = target-field.actor.position
				if Vector2(delta.x,delta.z).length()<0.45 or field.finished: break
				field.actor.rotation.y = atan2(-delta.x,-delta.z)
				await physics_frame
			if not field.finished and Vector2(field.actor.position.x-target.x,field.actor.position.z-target.z).length()>0.7:
				printerr("Trail blocked at ",field.actor.position," heading for ",target)
				quit(1)
				return
		if not field.powered:
			game._input(controller_button(JOY_BUTTON_A,2))
			game.set_input_scheme(false)
			field.tick(.016)
			assert(field.powered and field.samurai==null)
			assert(not rabbits.residents[6].dead and rabbits.residents[6].hitbox.collision_layer==8)
			assert(game.enemies.filter(func(e): return not e.dead).size()>=initial_count+5)
	forward.pressed = false
	Input.parse_input_event(forward)
	assert(field.samurai!=null and not field.finished)
	assert(field.relay.anchor.z>field.START.z+100)
	game.player.position = field.relay.anchor
	field.tick(.016)
	assert(field.samurai.active)
	assert(game.enemies.filter(func(e): return e.kind==3).size()==1)
	assert(not field.checkpoint.is_empty() and field.relay.gate_released)
	game.health = 100
	await check_sword(game)
	field.samurai.damage(1200)
	field.tick(.016)
	if not field.finished or not field.chapel_light.visible or not field.scare_played:
		printerr("Outdoor objective failed")
		quit(1)
		return
	assert(field.hares.crossing and field.hares.relay_flight)
	for z: int in field.SOUTH_BANDS:
		field.actor.position.z = z
		field.populate_south()
	assert(game.enemies.filter(func(e): return e.kind==1).size()>=5)
	var saved: Dictionary = field.checkpoint
	game.state = "dead"
	game.ammo[0] = 0
	game.restart_run()
	await scene_changed
	game = current_scene
	field = game.level
	assert(field.powered and game.ammo==saved.ammo and game.health==saved.health)
	assert(game.pickups.size()==saved.supplies.size() and game.enemies.size()==saved.mobs.size())
	field.tick(.016)
	assert(field.samurai!=null and not field.samurai.dead and not field.relay.ready_signal)
	game.player.position = field.relay.anchor
	field.samurai.damage(1200)
	field.tick(.016)
	assert(field.finished)
	print("PASS: map entry, controller filtering and actions, hare wind-up, dodgeable bound, walkable trail, power, return crossing and extraction.")
	var leave := InputEventKey.new()
	leave.physical_keycode = KEY_ESCAPE
	leave.pressed = true
	game._input(leave)
	await scene_changed
	assert(current_scene.scene_file_path=="res://main.tscn")
	assert(current_scene.state=="menu" and current_scene.selected_level==1)
	current_scene.queue_free()
	await create_timer(.25).timeout
	quit()
