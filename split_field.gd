extends "res://friends_field.gd"

const SECOND := 2
const P1_BODY := 4
const P2_BODY := 8
const P2_GUN := 16
var second_pad := -1
var second_ability := 0
var second_grenade := 0
var second_restart_hold := 0.
var host_avatar: CharacterBody3D

func open_network() -> void:
	hosting = true
	joined = true
	add_member(SECOND)
	select_devices()

func select_devices() -> void:
	var pads := gamepads.eligible_devices()
	if second_pad not in pads:
		second_pad = -1
		for device in pads:
			if device!=active_pad or not controller_active:
				second_pad = device
				break
	if active_pad == second_pad:
		active_pad = -1
		set_input_scheme(false)

func pad_connection(device: int, connected: bool) -> void:
	if not connected and (device==second_pad or (controller_active and device==active_pad)):
		if state=="run": pause_run()
		if device==active_pad:
			active_pad=-1
			set_input_scheme(false)
	select_devices()

func team_capacity() -> int:
	return 2

func show_team() -> void:
	network_label.text = "Local co-op"

func add_member(id: int) -> void:
	super(id)
	# Give the second camera a third-person view of player one.
	host_avatar = make_avatar(1,false)
	host_avatar.get_node("Aim/Torch").hide()
	mark_body(host_avatar,P1_BODY)
	mark_body(teammates[id].body,P2_BODY)
	camera.set_cull_mask_value(3,false)
	for light in [lamp,lamp_spill]:
		light.light_cull_mask |= P2_BODY
	teammates[id].body.get_node("Aim/Torch").light_cull_mask = 1 | P1_BODY
	update_host_pose()

func mark_body(body: CharacterBody3D,layer: int) -> void:
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		mesh.layers = layer

func update_host_pose() -> void:
	host_avatar.transform = player.transform
	host_avatar.scale.y = .49 if health<=0 else (.72 if crouched else 1.)
	host_avatar.get_node("Aim").rotation.x = pitch

func _physics_process(dt: float) -> void:
	if not teammates.has(SECOND): return
	var m: Dictionary = teammates[SECOND]
	m.last = Time.get_ticks_msec()
	m.move = Vector2.ZERO
	m.firing = false
	m.slow = false
	if second_pad>=0 and state in ["pause","run"] and Input.is_joy_button_pressed(second_pad,JOY_BUTTON_Y):
		var previous := second_restart_hold
		second_restart_hold += dt
		if previous<1. and second_restart_hold>=1.:
			restart_run()
			return
	else:
		second_restart_hold = 0.
	if state=="run" and second_pad>=0:
		var motion := Vector2(Input.get_joy_axis(second_pad,JOY_AXIS_LEFT_X),Input.get_joy_axis(second_pad,JOY_AXIS_LEFT_Y))
		var look := Vector2(Input.get_joy_axis(second_pad,JOY_AXIS_RIGHT_X),Input.get_joy_axis(second_pad,JOY_AXIS_RIGHT_Y))
		m.move = stick_vector(motion)
		m.slow = Input.get_joy_axis(second_pad,JOY_AXIS_TRIGGER_LEFT)>.25
		var turn := stick_vector(look)*look_speed*dt*(.55 if m.slow else 1.)
		m.yaw -= turn.x
		m.pitch = clampf(m.pitch+turn.y*(1 if invert_y else -1),-1.35,1.35)
		m.firing = Input.get_joy_axis(second_pad,JOY_AXIS_TRIGGER_RIGHT)>.35
	super(dt)
	update_host_pose()

func stick_vector(value: Vector2) -> Vector2:
	var amount := clampf((value.length()-dead_zone)/(1.-dead_zone),0,1)
	return value.normalized()*amount

func second_button(button: int) -> void:
	if state in ["win","dead"] and button==JOY_BUTTON_Y:
		restart_run()
		return
	if button == JOY_BUTTON_START:
		pause_run()
		return
	if state!="run" or not teammates.has(SECOND): return
	var m: Dictionary = teammates[SECOND]
	if m.hp<=0: return
	match button:
		JOY_BUTTON_A:
			if level.can_use_breaker_at(m.body.position): use_member_breaker(SECOND)
			else: m.jump = true
		JOY_BUTTON_B: m.low = not m.low
		JOY_BUTTON_X: m.light = not m.light and m.battery>0
		JOY_BUTTON_RIGHT_STICK: m.yaw += PI
		JOY_BUTTON_LEFT_SHOULDER: use_member_equipment(SECOND,false,second_ability)
		JOY_BUTTON_RIGHT_SHOULDER: use_member_equipment(SECOND,true,second_grenade)
		JOY_BUTTON_DPAD_LEFT: second_ability = (second_ability+1)%3
		JOY_BUTTON_DPAD_RIGHT: second_grenade = (second_grenade+1)%3
		JOY_BUTTON_DPAD_UP: m.weapon = 0
		JOY_BUTTON_DPAD_DOWN: m.weapon = 2 if m.weapon==1 and m.ammo.size()>2 else 1
		JOY_BUTTON_BACK: toggle_fullscreen()

func _input(event: InputEvent) -> void:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.device==second_pad: return
	if state=="run" and health<=0 and event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE:
		pause_run()
		return
	super(event)
