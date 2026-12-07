extends SceneTree
var game: Node3D
var output := ""

class Target extends StaticBody3D:
	var hp := 200.0
	var dead := false
	func damage(amount: float) -> void:
		hp -= amount
		dead = hp <= 0

func solid(body: StaticBody3D, at: Vector3, layer: int) -> void:
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE
	shape.shape = box
	body.add_child(shape)
	game.world.add_child(body)
	body.global_position = at

func check_auto_fire() -> void:
	# Exercise real physics queries and shoot(), away from existing map geometry.
	var saved: Transform3D = game.player.transform
	game.player.position = Vector3(0,100,0)
	game.player.rotation = Vector3.ZERO
	game.pitch = 0
	game.camera.rotation = Vector3.ZERO
	game.capture_guard_until = 0
	game.weapon = 1
	game.shot_cd = 0
	var eye: Vector3 = game.camera.global_position
	var victim := Target.new()
	solid(victim,eye+Vector3(0,0,-6),2)
	await physics_frame
	assert(game.fire_held(),"An enemy centered in the sights fires without an extra finger")
	var rounds: int = game.ammo[1]
	game.shoot()
	assert(game.ammo[1]==rounds-1 and victim.hp<200,"Auto-fire uses real ammo and damage")
	assert(not game.fire_held(),"Existing weapon cooldown must still apply")
	game.shot_cd = 0
	victim.hide()
	assert(not game.fire_held(),"Hidden enemies in future wards must not trigger fire")
	victim.show()
	victim.position.x += 3
	await physics_frame
	assert(not game.fire_held(),"Aiming away must stop shooting immediately")
	victim.position.x -= 3
	var wall := StaticBody3D.new()
	solid(wall,eye+Vector3(0,0,-3),1)
	await physics_frame
	assert(not game.fire_held(),"Cover must block auto-fire")
	wall.queue_free()
	await physics_frame
	victim.dead = true
	assert(not game.fire_held(),"Dead targets must not consume ammunition")
	victim.dead = false
	game.state = "pause"
	assert(not game.fire_held(),"Pause must block auto-fire")
	game.state = "run"
	game.touch_portrait = true
	assert(not game.fire_held(),"Portrait must block auto-fire")
	game.touch_portrait = false
	game.capture_guard_until = Time.get_ticks_msec()+1000
	assert(not game.fire_held(),"Resume has an input guard")
	game.capture_guard_until = 0
	victim.position.z = eye.z-70
	await physics_frame
	assert(not game.fire_held(),"Rifle must not fire beyond its effective range")
	victim.position.z = eye.z-6
	await physics_frame
	victim.collision_layer = 8
	await physics_frame
	assert(game.fire_held(),"Field hare hitboxes must also trigger auto-fire")
	game.ammo = [0,0,0]
	assert(not game.fire_held(),"No ammunition must not trigger fire")
	game.ammo = [40,180]
	game.weapon = 0
	victim.queue_free()
	game.player.transform = saved
	await physics_frame

func _initialize() -> void:
	call_deferred("run")

func touch(id: int, point: Vector2, pressed := true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func click_button(action: String) -> void:
	for button in game.menu_ui.items:
		if button.get_meta("action","") == action:
			var at: Vector2 = button.get_global_rect().get_center()
			touch(0,at)
			await process_frame
			touch(0,at,false)
			await process_frame
			return
	assert(false,"Missing button: "+action)

func capture(name: String) -> void:
	await process_frame
	await process_frame
	if output.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(output+"/"+name+".png")==OK)

func freeze() -> void:
	game = current_scene
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(844,390)
	game.set_physics_process(false)
	game.health = 1000
	for enemy in game.enemies:
		enemy.set_physics_process(false)
		enemy.active = false
	game.update_web_resolution()

func run() -> void:
	output = OS.get_environment("BLACKWARD_MOBILE_CAPTURE_DIR")
	if not output.is_empty(): DirAccess.make_dir_recursive_absolute(output)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	freeze()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(844,390)
	await process_frame
	assert(game.touch_mode)
	await capture("wards-menu")
	await click_button("play")
	assert(game.state=="run","A real screen touch must start the run through the GUI")
	assert(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Touch play never requests pointer lock")
	await physics_frame
	var overlay = game.touch_controls
	var start: Vector3 = game.player.position
	touch(1,Vector2(85,280))
	drag(1,Vector2(85,220))
	assert(game.move_input().y < -.9,"Movement: %s / mode %s / overlay %s / contacts %s" % [game.move_input(),game.touch_mode,overlay.size,overlay.contacts])
	var look := Vector2(650,230)
	touch(2,look)
	var yaw: float = game.player.rotation.y
	drag(2,look+Vector2(25,-8))
	assert(not is_equal_approx(yaw,game.player.rotation.y) and game.pitch>0)
	assert(game.move_input().length()>.9 and overlay.look_id==2,"Move + look must work together")
	game._physics_process(.016)
	assert(game.player.position.distance_to(start)>.01,"The real movement code must use the touch stick")
	touch(2,look,false)
	touch(1,Vector2(85,220),false)
	assert(overlay.look_id==-1 and game.move_input()==Vector2.ZERO)
	await check_auto_fire()
	touch(4,Vector2(85,280))
	game.set_input_scheme(false)
	touch(4,Vector2(85,280),false)
	assert(not game.touch_mode and not game.fire_held(),"An old finger release must not steal keyboard/controller focus")
	touch(5,Vector2(85,280))
	touch(5,Vector2(85,280),false)
	assert(game.touch_mode,"A fresh touch restores touch input")
	game.health = 100
	await capture("wards-game")
	touch(2,look)
	game.browser_suspend()
	assert(game.state=="pause" and not overlay.firing and overlay.contacts.is_empty())
	await capture("wards-pause")
	await click_button("resume")
	assert(game.state=="run")
	root.size = Vector2i(390,844)
	await process_frame
	game.update_web_resolution()
	assert(game.state=="pause" and game.touch_portrait,"Portrait must pause")
	root.size = Vector2i(844,390)
	await process_frame
	game.update_web_resolution()
	game.ui_action("level_select")
	await scene_changed
	freeze()
	game.selected_level = 1
	game.menu_ui.refresh()
	# Scene switching begins on release; inspect once the new scene is ready.
	game.ui_action("play")
	await scene_changed
	freeze()
	await process_frame
	assert(game.field_mode and game.touch_mode and game.state=="run")
	await capture("field-game")
	game.player.position = game.level.BREAKER+Vector3(0,0,1)
	await physics_frame
	assert(game.touch_controls.can_use())
	# process_frame resumes before Control._process; allow its context refresh.
	for frame in 4:
		if game.touch_controls.buttons.has("use"): break
		await process_frame
	assert(game.touch_controls.buttons.has("use"),"Context button must appear beside the breaker")
	var use_at: Vector2 = game.touch_controls.buttons.use.get_center()*game.touch_controls.layout_scale+game.touch_controls.layout_origin
	touch(3,use_at)
	touch(3,use_at,false)
	assert(game.level.powered,"Contextual USE must restore the Field power")
	game.battery_charge = 10
	game.set_flashlight(false)
	game.update_flashlight(.016)
	assert(game.lamp.visible,"Touch flashlight is automatic when battery remains")
	game.battery_charge = 0
	game.update_flashlight(.016)
	assert(not game.lamp.visible,"An empty battery still switches off the flashlight")
	game.battery_charge = 18
	game.update_flashlight(.016)
	assert(game.lamp.visible,"Refilled battery automatically relights the flashlight")
	assert(not game.lamp_spill.shadow_enabled and not game.muzzle.shadow_enabled and game.lamp.shadow_enabled)
	assert(root.scaling_3d_scale<=.851,"Mobile reduces world resolution, not UI resolution: %s" % root.scaling_3d_scale)
	print("MOBILE GAME PASS: real touch launch, move/aim, automatic gunfire/damage, cover, cooldown, dead targets, range, pause, Field USE, automatic flashlight and mobile rendering")
	current_scene.queue_free()
	await process_frame
	# Let the audio mixer release stopped Field streams before shutting down.
	await create_timer(.25).timeout
	quit()
