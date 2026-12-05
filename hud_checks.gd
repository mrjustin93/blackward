extends SceneTree
## Exercise live HUD state in both actual map scenes and optionally save native captures.
var game: Node3D
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func redraw() -> String:
	game.hud.queue_redraw()
	for frame in 4: await process_frame
	return "\n".join(game.hud.visible_strings)

func capture(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")==OK)

func run() -> void:
	capture_dir = OS.get_environment("BLACKWARD_HUD_CAPTURE_DIR")
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	for field in [false,true]:
		root.size = Vector2i(1280,720)
		game = load("res://night_field.tscn" if field else "res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		game.state = "photo"
		game.smoke_test = true
		game.set_physics_process(false)
		game.banner_time = 0.
		game.health = 86.
		game.elapsed = 143.
		game.weapon = 0
		game.ammo[0] = 40
		game.grenade_cd = 3.
		game.ability_cd = .7
		game.hud.flashlight_notice = 0.
		if field:
			game.player.position = Vector3(0,0,5)
			game.player.position.y = game.level.ground.elevation(game.player.position)+.12
			game.camera.look_at(game.level.CHAPEL_ORIGIN+Vector3(0,3.3,0))
		for resolution in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1080)]:
			root.size = resolution
			var text := await redraw()
			for essential in ["86","HP","40","SHELLS","02:23"]:
				assert(essential in text,"Missing live HUD value: "+essential)
			for clutter in ["MAP / PAUSE","BREACH-8 SHOTGUN","READY","CYCLE"]:
				assert(not clutter in text,"Persistent HUD clutter returned: "+clutter)
			await capture(("field" if field else "wards")+"-hud-%dx%d" % [resolution.x,resolution.y])
		root.size = Vector2i(1280,720)
		game.health = 25.
		assert("LOW HEALTH" in await redraw(),"Critical health needs a text cue as well as color")
		await capture(("field" if field else "wards")+"-low-health")
		game.health = 0.
		assert("DOWN" in await redraw())
		game.health = 86.
		game.weapon = 1
		game.ammo[1] = 137
		var ammo_text := await redraw()
		assert("137" in ammo_text and "ROUNDS" in ammo_text and not "SHELLS" in ammo_text)
		game.toggle_flashlight()
		assert("FLASHLIGHT "+("ON" if game.lamp.visible else "OFF") in await redraw())
		game.hud.flashlight_notice = 0.
		assert(not "FLASHLIGHT" in await redraw(),"Flashlight status should be contextual")
		game.state = "run"
		game.cycle_ability()
		assert("ABILITY / NEURAL PULSE" in await redraw(),"Selected equipment must still be identified briefly")
		game.cycle_grenade()
		assert("GRENADE / SHOCK" in await redraw())
		game.banner_time = 0.
		game.state = "photo"
		if field:
			game.level.powered = true
			game.level.guard_seen = false
			game.level.relay.ready_signal = false
			assert("Return to the field relay" in await redraw())
			game.level.relay.ready_signal = true
			assert("Reach the relay to extract" in await redraw())
		else:
			game.current_ward = 2
			assert("NEURAL THERAPY" in await redraw(),"Wards progression must remain visible")
		game.queue_free()
		game = null
		for frame in 4: await process_frame
	print("HUD PASS: live health/ammo/time, critical/down state, flashlight and equipment context, map progression, both maps and three screen sizes.")
	call_deferred("quit")
