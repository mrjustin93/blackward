extends SceneTree
## Optional real-time level soak. Runs a fresh Night Field route in each cycle.
## Pass -- --seconds=60 for a short sample. Output uses wall time, not game time.
var seconds := 10800
var deadline: int
var cycles := 0
var errors := 0
var last_report := 0
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): seconds = maxi(1,arg.trim_prefix("--seconds=").to_int())
	deadline = Time.get_ticks_msec()+seconds*1000
	rng.seed = 95704
	call_deferred("run")

func run() -> void:
	while Time.get_ticks_msec()<deadline:
		change_scene_to_file("res://night_field.tscn")
		await scene_changed
		var g = current_scene
		var f = g.level
		g.health = 100000
		var route: Array = [Vector3(-8,0,170),Vector3(-8,0,149),Vector3(-7,0,123),
			Vector3(-6,0,95),Vector3(-8,0,73),Vector3(-6,0,45)]
		route.append_array(f.TRACK)
		route.append(Vector3(9,0,-27.4))
		route.append(Vector3(7.4,0,-27.35))
		var returning: Array = f.TRACK.duplicate()
		returning.reverse()
		returning.append(f.START)
		var travelled := true
		for destination: Vector3 in route:
			if not await approach(g,destination):
				travelled = false
				break
		if travelled:
			f.use_breaker()
			travelled = f.powered
		if travelled:
			for destination: Vector3 in returning:
				if not await approach(g,destination):
					travelled = false
					break
		if travelled and f.samurai!=null:
			f.samurai.damage(1200)
			f.tick(.016)
			travelled = f.finished
		if Time.get_ticks_msec()>=deadline: break
		cycles += 1
		if not travelled:
			errors += 1
			print("ROUTE INTERRUPTION ",cycles," at ",g.player.position)
		print("CYCLE ",cycles," extracted=",travelled," damage=",100000-g.health,
			" mobs=",g.enemies.size()," objects=",Performance.get_monitor(Performance.OBJECT_COUNT),
			" orphans=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		set_forward(false)
	set_forward(false)
	print("ENDURANCE COMPLETE seconds=",seconds," cycles=",cycles," interruptions=",errors)
	if current_scene!=null: current_scene.queue_free()
	await process_frame
	quit(0 if errors==0 else 1)

func approach(g: Node3D,target: Vector3) -> bool:
	set_forward(true)
	var closest := INF
	var last_progress := Time.get_ticks_msec()
	var side := -1.0 if rng.randf()<.5 else 1.0
	while Time.get_ticks_msec()<deadline:
		var offset: Vector3 = target-g.player.position
		var distance := Vector2(offset.x,offset.z).length()
		if distance<.48 or g.level.finished: return true
		var now := Time.get_ticks_msec()
		if distance<closest-.18:
			closest = distance
			last_progress = now
		if now-last_progress>8000: return false
		g.player.rotation.y = atan2(-offset.x,-offset.z)
		if now-last_progress>700:
			g.player.rotation.y += .64*side
			if g.player.is_on_floor(): g.jump()
		if now-last_report>60000:
			last_report = now
			print("PROGRESS cycles=",cycles," seconds_left=",int((deadline-now)/1000.)," position=",g.player.position)
		await physics_frame
	return false

func set_forward(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = pressed
	Input.parse_input_event(key)
