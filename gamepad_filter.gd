extends RefCounted

# Device metadata is queried on demand, so unplugging cannot leave an old ID trusted.
var list_devices: Callable = Input.get_connected_joypads
var get_name: Callable = Input.get_joy_name
var get_info: Callable = Input.get_joy_info
var is_known: Callable = Input.is_joy_known

static func accepts_descriptor(name: String, info: Dictionary, known: bool, web_standard := false) -> bool:
	var description := (name+" "+str(info.get("raw_name",""))).to_lower()
	for word in ["throttle","joystick","flight","hotas","h.o.t.a.s","yoke","pedal","rudder","extreme 3d","extreme3d","x52","x56","x-52","x-56"]:
		if word in description: return false
	# Windows supplies this index for real/virtual XInput gamepads, not raw flight devices.
	if web_standard: return true
	if info.has("xinput_index"):
		var index := int(info.xinput_index)
		if index >= 0 and index < 4: return true
	# Keep mapped Xbox pads usable on backends that omit the Windows-only metadata.
	return known and ("xbox" in description or "xinput" in description)

func accepts(device: int) -> bool:
	if device < 0 or not device in list_devices.call(): return false
	var web_standard := OS.has_feature("web") and Input.get_joy_guid(device) == "standard"
	return accepts_descriptor(str(get_name.call(device)),get_info.call(device),bool(is_known.call(device)),web_standard)

func eligible_devices() -> Array[int]:
	var accepted: Array[int] = []
	for device: int in list_devices.call():
		if accepts(device): accepted.append(device)
	return accepted

func display_name(device: int) -> String:
	return str(get_name.call(device)) if accepts(device) else "No supported Xbox gamepad connected"

static func preferences() -> Dictionary:
	var config := ConfigFile.new()
	config.load("user://controller.cfg")
	return {
		"look_speed":clampf(float(config.get_value("pad","look_speed",2.4)),.6,4),
		"dead_zone":clampf(float(config.get_value("pad","deadzone",.18)),.06,.35),
		"aim_assist":bool(config.get_value("pad","aim_assist",true)),
		"invert_y":bool(config.get_value("pad","invert_y",false)),
		"rumble":bool(config.get_value("pad","rumble",true))}
