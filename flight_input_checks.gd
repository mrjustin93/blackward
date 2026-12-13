extends SceneTree
const Filter = preload("res://gamepad_filter.gd")
var game: Node3D
var catalog := {
	0:{"name":"Logitech G Saitek Pro Flight Throttle Quadrant","info":{"vendor_id":1133,"product_id":49677},"known":true},
	1:{"name":"Logitech Extreme 3D Pro Joystick","info":{"vendor_id":1133,"product_id":49685},"known":true}
}
func _initialize() -> void: call_deferred("run")

func send_button(device: int, button: int, pressed := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)
	await process_frame

func send_axis(device: int, axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await process_frame

func run() -> void:
	assert(Filter.accepts_descriptor("Generic Controller",{},false,true))
	assert(not Filter.accepts_descriptor("Flight Throttle",{},false,true))
	assert(not Filter.accepts_descriptor("Logitech Extreme 3D Pro",{},true))
	assert(not Filter.accepts_descriptor("Logitech X56 H.O.T.A.S. Throttle",{},true))
	assert(not Filter.accepts_descriptor("Generic Controller",{},true),"Mapping alone does not make a flight device a gamepad")
	assert(not Filter.accepts_descriptor("XInput Controller",{"xinput_index":0,"raw_name":"Logitech Flight Throttle"},true))
	assert(Filter.accepts_descriptor("XInput Controller",{"xinput_index":0},true))
	assert(Filter.accepts_descriptor("Xbox Wireless Controller",{},true))
	assert(Filter.accepts_descriptor("Logitech F310 Gamepad",{"xinput_index":1},true))
	print("POLICY PASS: Logitech flight controls rejected; Xbox/XInput and compatible gamepads accepted.")
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.gamepads.list_devices = func(): return PackedInt32Array(catalog.keys())
	game.gamepads.get_name = func(device): return catalog[device].name
	game.gamepads.get_info = func(device): return catalog[device].info
	game.gamepads.is_known = func(device): return catalog[device].known
	game.set_input_scheme(false)
	game.active_pad = -1
	game.load_controller_settings()
	assert(game.active_pad == -1 and not game.controller_active,"Flight-only startup must stay on keyboard/mouse")
	for device in [0,1]:
		game.pad_connection(device,true)
		await send_button(device,JOY_BUTTON_A)
		await send_button(device,JOY_BUTTON_A,false)
		await send_axis(device,JOY_AXIS_LEFT_X,1.0)
		assert(game.state == "menu" and not game.controller_active and game.active_pad == -1,"Flight events cannot start the game or hot swap")
	game.begin_run()
	for enemy in game.enemies: enemy.active = false
	await physics_frame
	await physics_frame
	var before: Vector3 = game.player.position
	var yaw: float = game.player.rotation.y
	var pitch: float = game.pitch
	for device in [0,1]:
		for button in range(0,16):
			await send_button(device,button)
			await send_button(device,button,false)
		for axis in range(0,6): await send_axis(device,axis,1.0)
	for frame in 8: await physics_frame
	assert(game.state == "run" and not game.controller_active and game.active_pad == -1)
	assert(Vector2(game.player.position.x-before.x,game.player.position.z-before.z).length() < 0.02)
	assert(game.player.rotation.y == yaw and game.pitch == pitch)
	assert(not game.crouched and game.weapon == 0 and game.ability_index == 0 and game.grenade_index == 0)
	assert(game.ability_cd == 0 and game.grenade_cd == 0 and game.ammo[0] == 40)
	assert(game.pad_axis(JOY_AXIS_TRIGGER_RIGHT) == 0 and not game.pad_button(JOY_BUTTON_Y))
	print("FLIGHT INPUT PASS: menu, movement, look, firing, crouch, weapon selection, powers, grenades, restart and UI ignore both simulated Logitech devices, including held axes.")
	catalog[7] = {"name":"XInput Controller","info":{"xinput_index":0},"known":true}
	game.pad_connection(7,true)
	assert(game.active_pad == 7 and not game.controller_active,"Connecting a gamepad preserves keyboard mode until use")
	await send_button(7,JOY_BUTTON_B)
	await send_button(7,JOY_BUTTON_B,false)
	assert(game.crouched and game.controller_active and game.active_pad == 7)
	await send_axis(0,JOY_AXIS_RIGHT_X,-1.0)
	await send_button(1,JOY_BUTTON_DPAD_DOWN)
	await send_button(1,JOY_BUTTON_DPAD_DOWN,false)
	assert(game.controller_active and game.active_pad == 7 and game.weapon == 0,"Flight input cannot steal an Xbox session")
	await send_button(7,JOY_BUTTON_DPAD_DOWN)
	await send_button(7,JOY_BUTTON_DPAD_DOWN,false)
	assert(game.weapon == 1)
	catalog.erase(7)
	game.pad_connection(7,false)
	assert(game.state == "pause" and game.active_pad == -1 and not game.controller_active,"Xbox disconnect cannot fall back to a flight device")
	game.pad_connection(0,false)
	assert(game.state == "pause" and game.active_pad == -1)
	print("XBOX PASS: hot plug, B crouch, weapon selection and hot swap work; disconnect pauses and never selects flight hardware.")
	game.queue_free()
	await process_frame
	await process_frame
	print("ALL FLIGHT INPUT FILTER CHECKS PASSED.")
	quit()
