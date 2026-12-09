extends SceneTree

var game: Node3D
const PAD := 7

func _initialize() -> void:
	call_deferred("run")

func joy_button(index: int, pressed := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = index
	e.pressed = pressed
	Input.parse_input_event(e)
	await process_frame

func joy_axis(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await process_frame

func tap(index: int) -> void:
	await joy_button(index)
	await joy_button(index,false)

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.gamepads.list_devices = func(): return PackedInt32Array([PAD])
	game.gamepads.get_name = func(_device): return "XInput Controller"
	game.gamepads.get_info = func(_device): return {"xinput_index":0}
	game.gamepads.is_known = func(_device): return true
	game.health = 10000
	await process_frame
	await tap(JOY_BUTTON_DPAD_RIGHT)
	assert(game.state == "menu" and game.controller_active and game.active_pad == PAD,"Map input selects the event device on the main menu")
	assert(game.selected_level == 1,"Right previews The Field without launching")
	await tap(JOY_BUTTON_DPAD_LEFT)
	assert(game.state == "menu" and game.selected_level == 0,"Left previews The Wards without launching")
	await tap(JOY_BUTTON_A)
	assert(game.state == "run","A on Play starts the selected map directly")
	await joy_axis(JOY_AXIS_LEFT_X,0.05)
	assert(game.stick(JOY_AXIS_LEFT_X) == 0,"Dead zone must reject drift")
	var before: Vector3 = game.player.position
	await joy_axis(JOY_AXIS_LEFT_X,0.8)
	await create_timer(0.12).timeout
	assert(game.player.position.x > before.x+0.2,"LS must move the player")
	await joy_axis(JOY_AXIS_LEFT_X,0)
	var yaw: float = game.player.rotation.y
	await joy_axis(JOY_AXIS_RIGHT_X,0.7)
	await create_timer(0.12).timeout
	assert(game.player.rotation.y < yaw,"RS must turn the camera")
	await joy_axis(JOY_AXIS_RIGHT_X,0)
	await joy_axis(JOY_AXIS_TRIGGER_LEFT,0.8)
	await create_timer(0.28).timeout
	assert(game.focus_held() and game.ads_blend > 0.95,"LT must raise the weapon into ADS")
	var sight_point: Vector3 = game.camera.to_local(game.gun.to_global(Vector3(0,0.143,-0.035)))
	assert(absf(sight_point.x) < 0.01 and absf(sight_point.y) < 0.01,"Shotgun irons must align to the camera")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await create_timer(0.32).timeout
	sight_point = game.camera.to_local(game.gun.to_global(game.Visuals.RifleOptic.CENTER))
	assert(game.weapon == 1 and absf(sight_point.x) < 0.01 and absf(sight_point.y) < 0.01,"D-down rifle optic alignment")
	assert(game.rifle_optic.visible and game.rifle_optic.material.get_shader_parameter("night_vision"),"Aiming the rifle enables its low-light optic")
	await tap(JOY_BUTTON_DPAD_UP)
	assert(game.weapon == 0,"D-up shotgun")
	assert(not game.rifle_optic.visible,"Switching to shotgun disengages the rifle optic")
	await tap(JOY_BUTTON_B)
	assert(game.crouched and is_equal_approx(game.player_collider.shape.height,1.1),"B must crouch, not dash")
	await tap(JOY_BUTTON_B)
	assert(not game.crouched,"B must stand when clear")
	await joy_axis(JOY_AXIS_TRIGGER_LEFT,0)
	var ammo_before: int = game.ammo[game.weapon]
	await joy_axis(JOY_AXIS_TRIGGER_RIGHT,0.8)
	await create_timer(0.08).timeout
	for frame in 6: await physics_frame
	await joy_axis(JOY_AXIS_TRIGGER_RIGHT,0)
	# A close-range kill can immediately return an ammo pickup, so net ammo is not a firing counter.
	assert(ammo_before > 0 and game.shot_cd > 0,"RT must fire and start its weapon cooldown")
	var weapon_before: int = game.weapon
	await tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert(game.weapon == weapon_before and game.grenade_cd > 0,"RB throws a grenade without switching weapons")
	var grenade_cooldown: float = game.grenade_cd
	await tap(JOY_BUTTON_DPAD_RIGHT)
	assert(game.grenade_index == 1 and game.grenade_cd <= grenade_cooldown,"Right cycles grenade types without refreshing recharge")
	await tap(JOY_BUTTON_DPAD_LEFT)
	assert(game.ability_index == 1,"Left cycles abilities")
	await tap(JOY_BUTTON_DPAD_LEFT)
	await tap(JOY_BUTTON_DPAD_LEFT)
	assert(game.ability_index == 0)
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	assert(game.dash_cd > 0,"LB dash")
	await tap(JOY_BUTTON_START)
	assert(game.state == "pause")
	var stopped: float = game.elapsed
	await create_timer(0.1).timeout
	assert(game.elapsed == stopped,"Pause freezes timer")
	await tap(JOY_BUTTON_X)
	assert(game.state == "settings")
	var sensitivity: float = game.look_speed
	await tap(JOY_BUTTON_DPAD_RIGHT)
	assert(game.look_speed > sensitivity)
	var assist: bool = game.aim_assist
	await tap(JOY_BUTTON_X)
	assert(game.aim_assist != assist)
	var inverted: bool = game.invert_y
	await tap(JOY_BUTTON_Y)
	assert(game.invert_y != inverted)
	var rumble: bool = game.rumble
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	assert(game.rumble != rumble)
	await tap(JOY_BUTTON_B)
	assert(game.state == "pause","B returns from setup")
	await tap(JOY_BUTTON_START)
	assert(game.state == "run")
	await joy_button(JOY_BUTTON_Y)
	await create_timer(0.12).timeout
	await joy_button(JOY_BUTTON_Y,false)
	assert(game.state == "run" and game.restart_hold < 0.2,"Brief Y press must not restart")
	game.pad_connection(PAD,false)
	assert(game.state == "pause","Disconnect must pause a controller run")

	# Inspect the actual strings drawn on every UI screen, not just a mode flag.
	for mode in ["menu","run","pause","settings","controls","dead","win"]:
		await verify_controller_ui(mode)
	game.state = "run"
	game.set_input_scheme(true,PAD)
	game.capture_guard_until = 0
	game.last_pad_input = 0
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(2,0)
	game._input(mouse)
	assert(game.controller_active,"Mouse jitter must not steal controller prompts")
	# A deliberate mouse movement switches all screens back to keyboard.
	mouse.relative = Vector2(20,0)
	game._input(mouse)
	assert(not game.controller_active,"Intentional mouse movement must hot swap")
	game.state = "pause"
	await process_frame
	await process_frame
	var pause_text := "\n".join(game.menu_ui.visible_strings)
	assert("ESC  Resume" in pause_text and not "B / START  Resume" in pause_text,"Pause must show keyboard bindings after swap")
	# A small but intentional stick tilt must activate controller prompts.
	await joy_axis(JOY_AXIS_LEFT_X,0.24)
	assert(game.controller_active and game.active_pad == PAD,"Low-speed stick input must hot swap")
	await joy_axis(JOY_AXIS_LEFT_X,0)
	await verify_controller_ui("pause")
	# Button releases, neutral axes and drift must not switch back from keyboard.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	game._input(key)
	assert(not game.controller_active)
	await joy_axis(JOY_AXIS_LEFT_X,0.05)
	await joy_axis(JOY_AXIS_TRIGGER_LEFT,-1.0)
	await joy_button(JOY_BUTTON_A,false)
	assert(not game.controller_active,"Idle gamepad events must not steal keyboard prompts")
	await joy_axis(JOY_AXIS_TRIGGER_LEFT,0.8)
	assert(game.controller_active,"Trigger use must hot swap immediately")
	await joy_axis(JOY_AXIS_TRIGGER_LEFT,0)
	game.state = "run"
	var flashlight_before: bool = game.lamp.visible
	await tap(JOY_BUTTON_X)
	assert(game.lamp.visible != flashlight_before and game.lamp_spill.visible == game.lamp.visible,"X must toggle both flashlight components")
	var f := InputEventKey.new()
	f.physical_keycode = KEY_F
	f.pressed = true
	game._input(f)
	assert(not game.controller_active and game.lamp.visible == flashlight_before,"F must hot swap and toggle flashlight")
	assert(game.lamp.light_cull_mask == 1 and game.lamp.shadow_caster_mask == 1)
	var mesh_count := check_weapon_layers(game.gun)
	assert(mesh_count > 100,"Both detailed weapons must be built")
	print("HOT SWAP PASS: controller-only rendered text on the combined main menu, gameplay, pause, setup, controls, death and victory; mouse-jitter rejection; deliberate mouse and keyboard switching; low-stick and trigger switching; idle-pad rejection; correct active device.")
	print("FLASHLIGHT PASS: controller and keyboard toggles synchronize core/spill; world-only lighting/shadow masks; %d viewmodel meshes excluded from flashlight shadows." % mesh_count)
	print("CONTROLLER PASS: combined map/Play navigation, LS movement/deadzone, RS aim, LT aligned ADS, B crouch, D-pad selectors, RT fire, RB grenade, LB selected ability, pause/resume, settings/toggles, brief-Y protection and disconnect pause.")
	print("Physical controller feel and rumble strength still need user testing.")
	game.queue_free()
	await process_frame
	await process_frame
	quit()


func verify_controller_ui(mode: String) -> void:
	game.state = mode
	game.set_input_scheme(true,PAD)
	await process_frame
	await process_frame
	await process_frame
	var strings: Array[String] = game.hud.visible_strings if mode == "run" else game.menu_ui.visible_strings
	# The controller diagram also offers a button to open the other layout.
	# Its label describes a menu action, not an instruction to use a mouse.
	var checked_strings := strings.duplicate()
	if mode=="controls" and not game.menu_ui.show_keyboard_layout:
		checked_strings.erase("KEYBOARD AND MOUSE")
	var text := "\n".join(checked_strings)
	assert(not text.is_empty(),"Actual active UI must contain text for "+mode)
	for forbidden in ["WASD","MOUSE","LMB","RMB","SHIFT","ENTER","ESC ]","F11","ARROW","[ R ]","[ C ]","[ F ]","KEYBOARD"]:
		assert(not forbidden in text,"Keyboard hint leaked into controller UI (%s): %s" % [mode,forbidden])
	var hints: Dictionary = game.controls()
	assert(hints.switch == "[ D-UP / DOWN ]" and hints.light == "[ X ] LIGHT")

func check_weapon_layers(node: Node) -> int:
	var count := 0
	if node is GeometryInstance3D:
		assert(node.layers == 2 and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		count += 1
	for child in node.get_children(): count += check_weapon_layers(child)
	return count
