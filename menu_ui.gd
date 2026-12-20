extends Control

# All menus share a centered 16:9 design surface. The controls themselves scale
# with the drawing, so their focus and pointer regions remain aligned.
const Ui = preload("res://ui_theme.gd")
const Map = preload("res://hud_map.gd")
const Rooms = preload("res://shared_rooms.gd")
const MainHeading = preload("res://assets/ui/fonts/menu-heading.tres")
const TitleWear = preload("res://assets/ui/menu-typewear.gdshader")
const INK := Color("e5dfce")
const MUTED := Color("a39e91")
const AMBER := Color("d9aa6b")
const TEAL := Color("83c4b0")
const DIM := Color("696e6b")
const DESIGN := Vector2(1280,720)
const MAP_NAMES := ["THE WARDS","THE FIELD","RAZzle-dazzle"]
const RAZ_ART := preload("res://raz/night.png")
var lan_ip := "127.0.0.1"
const MENU_STATES := ["menu","map_select","multiplayer","pause","settings","controls","join","friends","dead","win"]
var game: Node3D
var rooms: Node
var room_buttons: Dictionary = {}
var cached_joined := false
var cached_connecting := false
var surface := Control.new()
var items: Array[Control] = []
var tabs: Array[Button] = []
var url: LineEdit
var join_error := ""
var visible_strings: Array[String] = []
var cached_state := ""
var cached_level := -1
var cached_device := false
var settings_page := "Video"
var show_keyboard_layout := false
var calibration: SubViewportContainer
var sliders: Dictionary = {}
const SETTINGS_ROWS := {
	"Video":["BRIGHTNESS","FULLSCREEN","VSYNC","FRAME RATE LIMIT","RESOLUTION","FIELD DAY MODE"],
	"Audio":["MASTER","MUSIC","EFFECTS"],
	"Controls":["LOOK SPEED","STICK DEADZONE","AIM ASSIST","INVERT VERTICAL","RUMBLE"]}
var focus_index := 0
var saved_focus: Dictionary = {}
var axis_x := 0
var axis_y := 0
var axis_repeat_at := 0
var scale_factor := 1.0
var design_origin := Vector2.ZERO
var wards_background: Texture2D
var field_background: Texture2D
var saved_url := "wss://blackward.saganweb.com/team"
var cached_mobile := false
var cached_mobile_size := Vector2.ZERO
var mobile_setting_buttons: Dictionary = {}
const MOBILE_ROWS := {
	"Video":["BRIGHTNESS","RESOLUTION","FRAME RATE","FIELD DAY MODE"],
	"Audio":["MASTER","MUSIC","EFFECTS"],
	"Controls":["TOUCH SENSITIVITY"]}

class WornHeading extends Control:
	var font: Font
	var caption := ""
	func _draw() -> void:
		draw_string(font,Vector2.ZERO,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,99,Color("e5dfce"))

func setup(game_node: Node3D) -> void:
	game = game_node
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.size = DESIGN
	add_child(surface)
	rooms = Rooms.new()
	add_child(rooms)
	rooms.changed.connect(room_changed)
	if ResourceLoader.exists("res://assets/ui/menu_wards.png"):
		wards_background = load("res://assets/ui/menu_wards.png")
	if ResourceLoader.exists("res://assets/ui/menu_field.png"):
		field_background = load("res://assets/ui/menu_field.png")
	refresh()

func _process(_delta: float) -> void:
	if game == null: return
	refresh()
	# Mobile menus are static between state, size and focus changes. Their
	# controls already request redraws when those change.
	if visible and not is_touch(): queue_redraw()

func refresh() -> void:
	if not is_instance_valid(game) or not is_inside_tree(): return
	var was_visible := visible
	visible = game.state in MENU_STATES
	rooms.set_active(game.state == "multiplayer")
	if not visible: return
	if not was_visible: queue_redraw()
	var mobile := is_touch()
	scale_factor = 1.0 if mobile else minf(size.x/DESIGN.x,size.y/DESIGN.y)
	design_origin = Vector2.ZERO if mobile else (size-DESIGN*scale_factor)*.5
	surface.position = design_origin
	surface.scale = Vector2.ONE*scale_factor
	surface.size = size if mobile else DESIGN
	var joined: bool = bool(game.get("joined")) if is_coop() else false
	var connecting: bool = is_shared() and bool(game.get("connecting"))
	if cached_state != game.state or cached_level != game.selected_level or cached_mobile != mobile or (mobile and cached_mobile_size != size) or cached_joined != joined or cached_connecting != connecting:
		var same_state: bool = cached_state == game.state
		if not same_state and not cached_state.is_empty(): saved_focus[cached_state] = focus_index
		cached_state = game.state
		cached_level = game.selected_level
		cached_mobile = mobile
		cached_mobile_size = size
		cached_joined = joined
		cached_connecting = connecting
		build_controls(focus_index if same_state else int(saved_focus.get(game.state,0)))
	if cached_device != game.controller_active:
		cached_device = game.controller_active
		if game.state == "controls": build_controls(focus_index)
	if game.state == "settings": update_settings()

func build_controls(preferred: int = 0) -> void:
	if is_instance_valid(url):
		if url.has_meta("raz_address"): lan_ip = url.text
		else: saved_url = url.text
	url = null
	for child in surface.get_children():
		surface.remove_child(child)
		child.queue_free()
	calibration = null
	sliders.clear()
	items.clear()
	tabs.clear()
	mobile_setting_buttons.clear()
	room_buttons.clear()
	if is_touch():
		build_mobile_controls()
		finish_controls(preferred)
		return
	match game.state:
		"menu","map_select":
			var title := WornHeading.new()
			title.font = MainHeading
			title.caption = MAP_NAMES[game.selected_level]
			title.position = Vector2(86,188)
			title.scale = Vector2(.60 if game.selected_level==2 else .66,1.5)
			title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var weathered := ShaderMaterial.new()
			weathered.shader = TitleWear
			title.material = weathered
			surface.add_child(title)
			for i in MAP_NAMES.size():
				var tab := make_button(MAP_NAMES[i],Vector2(94+i*174,218),Vector2(209 if i==2 else 163,43),25)
				tab.add_theme_font_override("font",Ui.MENU_TITLE)
				tab.focus_mode = Control.FOCUS_NONE
				tab.pressed.connect(choose_map.bind(i))
				tabs.append(tab)
			add_action("PLAY","play",Vector2(116,288),61)
			items[-1].size.y = 79
			var play_wear := ShaderMaterial.new()
			play_wear.shader = TitleWear
			play_wear.set_shader_parameter("wear",0.04)
			items[-1].material = play_wear
			add_action("MULTIPLAYER","multiplayer",Vector2(100,395),32)
			add_action("CONTROLS","controls",Vector2(100,453),32)
			add_action("SETTINGS","preferences",Vector2(100,511),32)
			add_action("QUIT","quit",Vector2(100,569),32)
			for item in items: item.add_theme_font_override("font",Ui.MENU_TITLE)
			for item in items: item.add_theme_color_override("font_color",INK.darkened(.09))
		"multiplayer":
			for i in 2:
				var map: String = Rooms.MAPS[i]
				var card := make_button("",Vector2(96+i*562,179),Vector2(526,403),20)
				card.set_meta("room",map)
				card.pressed.connect(activate_room.bind(map))
				items.append(card)
				room_buttons[map] = card
				room_changed(map)
			add_action("BACK TO MAIN MENU","back",Vector2(96,608),18)
			items[-1].size.x = 215
			if not OS.has_feature("web"):
				add_action("SPLIT-SCREEN FIELD","split_field",Vector2(383,608),18)
				items[-1].size.x = 218
				var raz:bool = game.selected_level==2
				add_action("HOST RAZ LAN" if raz else "HOST THE FIELD","host",Vector2(664,608),18)
				items[-1].size.x = 194
				add_action("JOIN RAZ LAN" if raz else "JOIN FIELD HOST","join",Vector2(933,608),18)
				items[-1].size.x = 260
				if raz and preferred==0: preferred = items.size()-2
		"pause":
			var disconnected: bool = is_coop() and not game.joined
			if not disconnected:
				add_action("RESUME","resume",Vector2(64,194),25)
				add_action("CONTROLS","controls",Vector2(64,258),23)
				add_action("SETTINGS","preferences",Vector2(64,318),23)
				if can_restart(): add_action("RESTART RUN","restart",Vector2(64,402),21)
			if disconnected and is_shared() and not game.connecting: add_action("RECONNECT","reconnect_room",Vector2(64,367),23)
			var leave := "CANCEL" if is_shared() and game.connecting else ("LEAVE ROOM" if is_shared() else "MAIN MENU")
			add_action(leave,"level_select",Vector2(64,457),21)
		"settings":
			for i: int in SETTINGS_ROWS[settings_page].size():
				var y := 221+i*(51 if settings_page=="Video" else 56)
				var row := make_button("",Vector2(100,y),Vector2(560,44),21)
				row.pressed.connect(adjust_setting.bind(i,1))
				items.append(row)
				if settings_page=="Audio" or (settings_page=="Video" and i==0):
					var slider := HSlider.new()
					slider.position = Vector2(399,y+12)
					slider.size = Vector2(210,24)
					slider.focus_mode = Control.FOCUS_NONE
					slider.min_value = 50 if settings_page=="Video" else 0
					slider.max_value = 180 if settings_page=="Video" else 100
					slider.step = 1
					slider.value_changed.connect(set_slider.bind(i))
					surface.add_child(slider)
					sliders[i] = slider
				elif settings_page=="Controls" and i<2:
					for step_dir in [-1,1]:
						var step_button := make_button("−" if step_dir<0 else "+",Vector2(512+step_dir*28,y),Vector2(44,44),24)
						step_button.focus_mode = Control.FOCUS_NONE
						step_button.pressed.connect(adjust_setting.bind(i,step_dir))
			add_action("SAVE AND BACK","back",Vector2(100,540),22)
			for i in 3:
				var page: String = ["Video","Audio","Controls"][i]
				var tab := make_button(page.to_upper(),Vector2(100+i*158,151),Vector2(142,44),21)
				tab.add_theme_color_override("font_color",AMBER if page==settings_page else MUTED)
				tab.pressed.connect(switch_page.bind(page))
				items.append(tab)
			if settings_page=="Video" and game.settings_from!="pause":
				calibration = preload("res://settings_preview.gd").new()
				calibration.position = Vector2(716,213)
				surface.add_child(calibration)
				calibration.set_brightness(game.preferences.brightness)
				calibration.set_daylight(game.preferences.field_daylight)
			elif settings_page=="Controls" and game.settings_from!="controls":
				add_action("BUTTON LAYOUT","layout",Vector2(718,223),21)
			update_settings()
		"controls":
			if game.controls_from!="settings": add_action("CONTROLLER SETTINGS","settings",Vector2(100,555),22)
			add_action("BACK","back",Vector2(100,610),22)
			add_action("XBOX CONTROLLER" if show_keyboard_layout else "KEYBOARD AND MOUSE","switch_layout",Vector2(856,555),20)
		"join","friends":
			join_error = ""
			var raz:bool = game.selected_level==2
			url = make_edit(Vector2(100,285),Vector2(660,48),lan_ip if raz else saved_url,"Host address")
			if raz: url.set_meta("raz_address",true)
			url.text_submitted.connect(func(_value: String): submit_join())
			items.append(url)
			add_action("HOST GAME" if raz and game.hosting_raz else "JOIN GAME","join_submit",Vector2(100,391),25)
			add_action("BACK","back",Vector2(100,453),20)
		"dead","win":
			if can_restart():
				var retry := "RETRY FROM JAPANESE CHURCH EXIT" if has_checkpoint() and game.state == "dead" else "RESTART RUN"
				add_action(retry,"restart",Vector2(100,531),23)
			add_action("LEAVE ROOM" if is_shared() else "MAIN MENU","level_select",Vector2(100,585),21)
	finish_controls(preferred)

func finish_controls(preferred: int) -> void:
	for i in items.size():
		var item := items[i]
		item.focus_entered.connect(focused.bind(i))
		item.mouse_entered.connect(hover_item.bind(i))
	focus_index = clampi(preferred,0,maxi(0,items.size()-1))
	if not items.is_empty(): items[focus_index].grab_focus()
	queue_redraw()

func make_button(label: String, at: Vector2, extent: Vector2, points: int) -> Button:
	var button := Button.new()
	button.text = label
	button.position = at
	button.size = extent
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font",Ui.BODY)
	button.add_theme_font_size_override("font_size",points)
	button.add_theme_color_override("font_color",MUTED)
	button.add_theme_color_override("font_hover_color",INK)
	button.add_theme_color_override("font_pressed_color",AMBER)
	button.add_theme_color_override("font_focus_color",INK)
	for style in ["normal","hover","pressed","focus","disabled"]:
		button.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	surface.add_child(button)
	return button

func add_action(label: String, action: String, at: Vector2, points: int) -> void:
	var button := make_button(label,at,Vector2(390,44),points)
	button.set_meta("action",action)
	button.pressed.connect(activate.bind(action))
	items.append(button)

func make_edit(at: Vector2, extent: Vector2, value: String, hint: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.position = at
	edit.size = extent
	edit.text = value
	edit.placeholder_text = hint
	edit.max_length = 256
	edit.add_theme_font_override("font",Ui.BODY)
	edit.add_theme_font_size_override("font_size",22)
	edit.add_theme_color_override("font_color",INK)
	edit.add_theme_color_override("font_placeholder_color",DIM)
	edit.add_theme_color_override("caret_color",AMBER)
	for style in ["normal","focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(.015,.024,.029,.6)
		box.border_width_bottom = 1
		box.border_color = AMBER if style == "focus" else Color("485453")
		box.content_margin_left = 12
		box.content_margin_right = 12
		edit.add_theme_stylebox_override(style,box)
	edit.text_changed.connect(func(_text: String): join_error = "")
	surface.add_child(edit)
	return edit

func focused(index: int) -> void:
	focus_index = index
	queue_redraw()

func hover_item(index: int) -> void:
	if not game.controller_active: items[index].grab_focus()

func choose_map(index: int) -> void:
	game.ui_action("choose_map",index)
	refresh()
	if not items.is_empty(): items[focus_index].grab_focus()

func activate(action: String) -> void:
	if not is_instance_valid(game) or not is_inside_tree(): return
	if action == "switch_layout":
		show_keyboard_layout = not show_keyboard_layout
		build_controls(focus_index)
		queue_redraw()
		return
	if action == "join_submit":
		submit_join()
		return
	game.ui_action(action)
	refresh()

func room_changed(map: String) -> void:
	if room_buttons.has(map):
		var status: Dictionary = rooms.info(map)
		var full: bool = bool(status.get("online",false)) and (int(status.get("players",0))>=3 or status.get("phase","")=="full")
		var button: Button = room_buttons[map]
		# A full room remains focusable so keyboard users can read its state.
		button.tooltip_text = "Room full" if full else ("Join the "+map if status.get("online",false) else "Retry connection")
	queue_redraw()

func activate_room(map: String) -> void:
	var status: Dictionary = rooms.info(map)
	if not bool(status.get("online",false)):
		rooms.request(map)
		return
	if int(status.get("players",0))>=3 or status.get("phase","")=="full": return
	rooms.set_active(false)
	game.ui_start_shared_room(map,Rooms.endpoint(map))

func submit_lan(mode:int) -> void:
	var address := url.text.strip_edges()
	if not address.is_valid_ip_address() or ":" in address or address=="0.0.0.0":
		join_error = "Enter the host’s LAN IPv4 address."
		url.grab_focus()
		queue_redraw()
		return
	game.start_raz(mode,address)

func submit_join() -> void:
	if game.selected_level==2:
		submit_lan(1 if game.hosting_raz else 2)
		return
	if not is_instance_valid(url): return
	var endpoint := url.text.strip_edges()
	if endpoint.is_empty():
		join_error = "Enter the host address."
		url.grab_focus()
	elif not (endpoint.begins_with("wss://") or endpoint.begins_with("ws://127.0.0.1:") or endpoint.begins_with("ws://localhost:")):
		join_error = "Use a secure wss:// host address (or a local test address)."
		url.grab_focus()
	else:
		saved_url = endpoint
		join_error = ""
		game.ui_start_friends(false,endpoint)
	queue_redraw()

func switch_page(page: String) -> void:
	settings_page = page
	build_controls(0)

func set_slider(value: float,index: int) -> void:
	if settings_page=="Video":
		game.preferences.brightness = roundi(value)
		game.camera.attributes.exposure_multiplier = value/100.0
		if is_instance_valid(calibration): calibration.set_brightness(roundi(value))
	else:
		game.preferences.volumes[index] = roundi(value)
		game.preferences.apply_volume(index)
	update_settings()

func update_settings() -> void:
	if is_touch():
		update_mobile_settings()
		return
	var values: Array = []
	var prefs = game.preferences
	match settings_page:
		"Video":
			var target: Vector2i = prefs.RESOLUTIONS[prefs.resolution]
			var native := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
			values = [str(prefs.brightness)+"%","ON" if prefs.fullscreen else "OFF","ON" if prefs.vsync else "OFF",str(prefs.cap)+" FPS" if prefs.cap else "UNLIMITED","NATIVE (%d × %d)" % [native.x,native.y] if target==Vector2i.ZERO else "%d × %d" % [target.x,target.y],"ON" if prefs.field_daylight else "OFF"]
		"Audio":
			for volume in prefs.volumes: values.append(str(volume)+"%")
		"Controls":
			values = ["%.1f" % game.look_speed,"%d%%" % roundi(game.dead_zone*100),"ON" if game.aim_assist else "OFF","ON" if game.invert_y else "OFF","ON" if game.rumble else "OFF"]
	for i in values.size():
		(items[i] as Button).text = SETTINGS_ROWS[settings_page][i]+"    /    "+values[i]
		if sliders.has(i): sliders[i].set_value_no_signal(prefs.brightness if settings_page=="Video" else prefs.volumes[i])

func adjust_setting(index: int, direction: int) -> void:
	if index>=SETTINGS_ROWS[settings_page].size(): return
	var prefs = game.preferences
	if sliders.has(index):
		var slider: HSlider = sliders[index]
		slider.value += direction*5
	elif settings_page=="Video":
		match index:
			1: prefs.fullscreen = not prefs.fullscreen
			2: prefs.vsync = not prefs.vsync
			3: prefs.cap = prefs.FPS_LIMITS[posmod(prefs.FPS_LIMITS.find(prefs.cap)+direction,prefs.FPS_LIMITS.size())]
			4: prefs.resolution = posmod(prefs.resolution+direction,prefs.RESOLUTIONS.size())
			5:
				prefs.field_daylight = not prefs.field_daylight
				if game.field_mode: game.level.air.set_daylight(prefs.field_daylight)
				if is_instance_valid(calibration): calibration.set_daylight(prefs.field_daylight)
		if index!=5:
			prefs.apply_display()
			game.update_web_resolution()
	elif settings_page=="Controls":
		match index:
			0: game.adjust_look(direction*.1)
			1: game.adjust_deadzone(direction*.01)
			2: game.aim_assist = not game.aim_assist
			3: game.invert_y = not game.invert_y
			4: game.rumble = not game.rumble
	update_settings()

func navigate(direction: int) -> void:
	if items.is_empty(): return
	focus_index = posmod(focus_index+direction,items.size())
	items[focus_index].grab_focus()

func move_horizontal(direction: int) -> void:
	if game.state in ["menu","map_select"]: choose_map(posmod(game.selected_level+direction,MAP_NAMES.size()))
	elif game.state == "multiplayer":
		if focus_index < 2:
			focus_index = posmod(focus_index+direction,2)
		else:
			focus_index = 2+posmod(focus_index-2+direction,items.size()-2)
		items[focus_index].grab_focus()
	elif game.state == "settings" and focus_index < SETTINGS_ROWS[settings_page].size(): adjust_setting(focus_index,direction)

func confirm_focus() -> void:
	if items.is_empty(): return
	var item := items[focus_index]
	if item is Button and not item.disabled: item.pressed.emit()
	elif item is LineEdit:
		submit_join()

func handle_input(event: InputEvent) -> bool:
	refresh()
	if not visible: return false
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if not game.gamepads.accepts(event.device): return true
	if event is InputEventJoypadMotion:
		if not event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]: return false
		var direction := int(signf(event.axis_value)) if absf(event.axis_value) > .55 else 0
		var old := axis_x if event.axis == JOY_AXIS_LEFT_X else axis_y
		if event.axis == JOY_AXIS_LEFT_X: axis_x = direction
		else: axis_y = direction
		var now := Time.get_ticks_msec()
		if direction != 0 and (old != direction or now >= axis_repeat_at):
			axis_repeat_at = now+220
			if event.axis == JOY_AXIS_LEFT_X: move_horizontal(direction)
			else: navigate(direction)
		return true
	if event is InputEventJoypadButton:
		if not event.pressed: return true
		match event.button_index:
			JOY_BUTTON_A: confirm_focus()
			JOY_BUTTON_B: activate("back")
			JOY_BUTTON_START:
				if game.state == "pause": activate("resume")
				elif game.state in ["settings","controls"]: activate("back")
			JOY_BUTTON_DPAD_UP: navigate(-1)
			JOY_BUTTON_DPAD_DOWN: navigate(1)
			JOY_BUTTON_DPAD_LEFT: move_horizontal(-1)
			JOY_BUTTON_DPAD_RIGHT: move_horizontal(1)
			JOY_BUTTON_X:
				if game.state == "settings" and settings_page=="Controls": adjust_setting(2,1)
				elif game.state in ["menu","pause"]: activate("settings")
			JOY_BUTTON_Y:
				if game.state == "settings" and settings_page=="Controls": adjust_setting(3,1)
				elif game.state in ["dead","win"] and can_restart(): activate("restart")
			JOY_BUTTON_LEFT_SHOULDER:
				if game.state == "settings" and settings_page=="Controls": adjust_setting(4,1)
			JOY_BUTTON_BACK:
				game.toggle_fullscreen()
		return true
	if not event is InputEventKey or not event.pressed: return false
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_ESCAPE:
		activate("back")
		return true
	if key == KEY_F11: return false
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	if key == KEY_TAB:
		navigate(-1 if event.shift_pressed else 1)
		return true
	if typing: return false
	if event.echo and key not in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]: return true
	match key:
		KEY_UP: navigate(-1)
		KEY_DOWN: navigate(1)
		KEY_LEFT: move_horizontal(-1)
		KEY_RIGHT: move_horizontal(1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: confirm_focus()
		KEY_C:
			if game.state in ["menu","pause"]: activate("settings")
		KEY_M:
			if game.state == "pause": activate("level_select")
		KEY_R:
			if game.state in ["pause","dead","win"] and can_restart(): activate("restart")
		KEY_X:
			if game.state == "settings" and settings_page=="Controls": adjust_setting(2,1)
		KEY_Y:
			if game.state == "settings" and settings_page=="Controls": adjust_setting(3,1)
		KEY_V:
			if game.state == "settings" and settings_page=="Controls": adjust_setting(4,1)
		_:
			return false
	return true

func is_coop() -> bool:
	return is_shared() or game.has_method("show_team")

func is_shared() -> bool:
	return "room_map" in game

func can_restart() -> bool:
	return not is_shared() and (not is_coop() or (game.hosting and game.joined))

func has_checkpoint() -> bool:
	return game.field_mode and is_instance_valid(game.level) and not game.level.checkpoint.is_empty()

func objective() -> String:
	if game.has_method("wave_objective"): return game.wave_objective()
	if game.field_mode:
		if game.level.guard_seen and is_instance_valid(game.level.samurai) and not game.level.samurai.dead:
			return "Defeat the samurai at the field relay"
		return "Return to the field relay" if game.level.powered else "Restore power at the Japanese Church"
	return "Neutralize %d remaining hostiles" % game.remaining() if game.remaining() > 0 else game.exit_hint()

func text_at(at: Vector2, value: String, points: int = 18, color: Color = INK, title: bool = false) -> void:
	visible_strings.append(value)
	draw_string(Ui.TITLE if title else Ui.BODY,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,points,color)

func spaced(at: Vector2, value: String, points: int = 13, color: Color = MUTED, spacing: float = 3.0) -> void:
	visible_strings.append(value)
	var x := at.x
	for character in value:
		draw_string(Ui.BODY,Vector2(x,at.y),character,HORIZONTAL_ALIGNMENT_LEFT,-1,points,color)
		x += Ui.BODY.get_string_size(character,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x+spacing

func _draw() -> void:
	visible_strings.clear()
	if game == null or not visible: return
	if is_touch():
		draw_mobile()
		return
	var live_view: bool = game.state=="settings" and settings_page=="Video" and game.settings_from=="pause"
	if not live_view: draw_rect(Rect2(Vector2.ZERO,size),Color("070c10"))
	draw_set_transform(design_origin,0,Vector2.ONE*scale_factor)
	var field: bool = game.field_mode if game.state in ["pause","dead","win"] else game.selected_level == 1
	var texture := RAZ_ART if game.selected_level==2 else (field_background if field else wards_background)
	if texture != null and not live_view:
		draw_texture_rect(texture,Rect2(Vector2.ZERO,DESIGN),false)
	if live_view:
		draw_rect(Rect2(0,0,672,720),Color(.012,.020,.025,.94))
		draw_settings()
		draw_selection()
		draw_footer()
		return
	var main_menu: bool = game.state in ["menu","map_select"]
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.015,.023,.027,.03 if main_menu else .19))
	for x in range(0,1280,8):
		var shade := (.14 if main_menu else .77)*(1.0-smoothstep(230,1040,float(x)))
		draw_rect(Rect2(x,0,8,720),Color(.012,.020,.025,shade))
	for y in range(0,720,6):
		var shade := (.12 if main_menu else .55)*smoothstep(470,720,float(y))
		draw_rect(Rect2(0,y,1280,6),Color(.008,.014,.018,shade))
	match game.state:
		"menu","map_select": draw_title_screen()
		"multiplayer": draw_multiplayer()
		"pause": draw_pause()
		"settings": draw_settings()
		"controls": draw_controls()
		"join","friends": draw_join()
		"dead","win": draw_result()
	draw_selection()
	draw_footer()
	for child in surface.get_children():
		if child is Button and child.visible: visible_strings.append(child.text)
		elif child is LineEdit and child.visible:
			visible_strings.append(child.placeholder_text)
			if not child.secret: visible_strings.append(child.text)

func draw_title_screen() -> void:
	var map_title: String = MAP_NAMES[game.selected_level]
	visible_strings.append(map_title)
	for i in tabs.size():
		var selected: bool = game.selected_level == i
		tabs[i].add_theme_color_override("font_color",INK if selected else MUTED.darkened(.25))
		if selected: scratch_line(Vector2(91+i*174,261),182 if i==2 else 154,AMBER)

func draw_multiplayer() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.014,.026,.029,.83))
	spaced(Vector2(98,58),"SHARED CO-OP ROOMS",13,TEAL,3)
	text_at(Vector2(94,112),"MULTIPLAYER",48,INK,true)
	text_at(Vector2(98,146),"Choose a map. Join the game already running.",19,MUTED)
	for i in 2:
		var map: String = Rooms.MAPS[i]
		var status: Dictionary = rooms.info(map)
		var online: bool = status.get("online",false)
		var checking: bool = status.get("checking",false)
		var full: bool = online and (int(status.get("players",0))>=3 or status.get("phase","")=="full")
		var at := Vector2(96+i*562,179)
		var rect := Rect2(at,Vector2(526,403))
		draw_rect(rect,Color("152322"))
		var texture := wards_background if i==0 else field_background
		if texture:
			var art := Rect2(at+Vector2.ONE,Vector2(524,181))
			var source := Vector2(texture.get_width(),texture.get_height())
			var cropped := Vector2(source.x,source.x*art.size.y/art.size.x)
			draw_texture_rect_region(texture,art,Rect2((source-cropped)*.5,cropped))
			for row in range(0,70,5):
				draw_rect(Rect2(at+Vector2(1,112+row),Vector2(524,5)),Color(.082,.137,.133,float(row)/70.))
		spaced(at+Vector2(24,31),"THE WARDS" if i==0 else "THE FIELD",12,INK,3)
		text_at(at+Vector2(24,215),"THE WARDS" if i==0 else "THE FIELD",30,INK,true)
		var count := "%d / 3 PLAYERS" % int(status.get("players",0)) if online else "— / 3 PLAYERS"
		var count_width := Ui.BODY.get_string_size(count,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		text_at(at+Vector2(502-count_width,213),count,15,TEAL if online else MUTED)
		var phase := "Checking connection…" if checking and not online else "Room offline"
		if online:
			phase = "Room full" if full else "Run underway"
			if status.get("phase","")=="waiting": phase = "Ready for a new run"
			elif status.get("phase","")=="restarting": phase = "New run in %ds" % maxi(0,ceili(float(status.get("restart_in",0))))
		draw_circle(at+Vector2(27,247),3,TEAL if online and not full else (AMBER if full else DIM))
		text_at(at+Vector2(39,252),phase,17,INK)
		var detail := str(status.get("progress","")) if online else ("Contacting the shared room." if checking else "Could not reach this room. Retry to check again.")
		if full: detail = "All three places are occupied. Check back shortly."
		wrapped_text(at+Vector2(24,284),detail,478,16,MUTED)
		var action := "JOIN THE WARDS" if i==0 else "JOIN THE FIELD"
		if full: action = "ROOM FULL"
		elif not online: action = "CHECKING…" if checking else "RETRY CONNECTION"
		var action_rect := Rect2(at+Vector2(24,337),Vector2(478,45))
		var available := online and not full
		draw_rect(action_rect,AMBER if available else Color("293a37"))
		if not available: draw_rect(action_rect,Color("53615a"),false,1)
		var action_width := Ui.BODY.get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
		text_at(action_rect.position+Vector2((478-action_width)*.5,29),action,18,Color("172521") if available else MUTED)
		draw_rect(rect,AMBER if focus_index==i else Color("44514a"),false,2 if focus_index==i else 1)

func draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.009,.018,.022,.35))
	spaced(Vector2(64,77),"RAZzle-dazzle" if game.has_method("wave_objective") else ("THE FIELD" if game.field_mode else "THE WARDS"),15,INK,4)
	var disconnected: bool = is_coop() and not game.joined
	var connecting: bool = is_shared() and game.connecting
	text_at(Vector2(60,139),"JOINING ROOM" if connecting else ("DISCONNECTED" if disconnected else ("ROOM MENU" if is_shared() else "PAUSED")),43,INK)
	draw_line(Vector2(64,160),Vector2(330,160),AMBER,1.5)
	draw_line(Vector2(480,48),Vector2(480,640),Color(.55,.57,.52,.35),1)
	draw_line(Vector2(64,377),Vector2(340,377),Color(.55,.57,.52,.35),1)
	spaced(Vector2(520,77),"DISTRICT SURVEY" if game.has_method("wave_objective") else ("FIELD SURVEY" if game.field_mode else "WARD FLOOR PLAN"),15,INK,3)
	if game.has_method("wave_objective"): game.draw_survey(self,Rect2(520,101,696,390))
	else: Map.draw_to(self,game,Rect2(520,101,696,390),game.field_mode,true)
	spaced(Vector2(520,530),"CURRENT OBJECTIVE",13,MUTED,3)
	text_at(Vector2(520,563),objective(),24,INK)
	draw_line(Vector2(520,587),Vector2(1216,587),AMBER,1)
	text_at(Vector2(520,619),"TIME  "+game.format_time(game.elapsed),18,INK)
	text_at(Vector2(783,619),("KILLS  %d" if game.has_method("wave_objective") else "INFECTED NEUTRALIZED  %d") % game.kills,17,INK)
	if disconnected:
		wrapped_text(Vector2(64,205),game.network_label.text,350,18,MUTED)
		if connecting: wrapped_text(Vector2(64,281),"Loading the current shared run…",350,18,TEAL)
		if not is_shared(): text_at(Vector2(64,320),"Return to level select to reconnect.",16,MUTED)
	elif is_shared():
		text_at(Vector2(64,545),"The room keeps running.",17,TEAL)
		wrapped_text(Vector2(64,577),"Your character stays in the world while this menu is open.",340,16,MUTED)
	elif is_coop() and not game.hosting:
		text_at(Vector2(64,555),"Only the host can restart the team.",15,MUTED)
		if game.host_phase != "run": text_at(Vector2(64,582),"The host has paused the run.",15,AMBER)

func draw_settings() -> void:
	if settings_page!="Video" or game.settings_from!="pause": draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.006,.013,.018,.5))
	text_at(Vector2(97,112),"SETTINGS",44,INK)
	var page_index := ["Video","Audio","Controls"].find(settings_page)
	draw_line(Vector2(100+158*page_index,192),Vector2(218+158*page_index,192),AMBER,2)
	if settings_page=="Video" and game.settings_from!="pause":
		spaced(Vector2(716,193),"DAY FIELD" if game.preferences.field_daylight else "NIGHT FIELD",14,INK,2)
		if not game.preferences.field_daylight: text_at(Vector2(716,522),"Adjust until you can just make out the treeline.",16,MUTED)
	elif settings_page=="Controls":
		text_at(Vector2(718,311),"Look speed adjusts controller aiming sensitivity.",16,MUTED)
		text_at(Vector2(718,345),"Increase the deadzone to reduce stick drift.",16,MUTED)

func draw_controls() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.006,.013,.018,.58))
	spaced(Vector2(101,85),MAP_NAMES[game.selected_level],13,MUTED,3)
	text_at(Vector2(97,143),"CONTROLS",46,INK)
	spaced(Vector2(101,182),"KEYBOARD AND MOUSE" if show_keyboard_layout else "XBOX CONTROLLER",13,AMBER,3)
	if not show_keyboard_layout:
		preload("res://controller_diagram.gd").draw(self)
		return
	var hints: Dictionary = preload("res://control_hints.gd").for_device(false)
	var sections := [["MOVEMENT / AIM",hints.move],["ACTIONS",hints.actions],["EQUIPMENT",hints.extra],["OTHER",hints.more]]
	for i in sections.size():
		spaced(Vector2(101,243+i*75),sections[i][0],12,MUTED,2)
		text_at(Vector2(101,272+i*75),sections[i][1],20,INK)

func draw_join() -> void:
	if game.selected_level==2:
		text_at(Vector2(88,131),"RAZzle-dazzle",76,INK,true)
		spaced(Vector2(101,164),"LAN CO-OP    /    UP TO 3 PLAYERS",14,TEAL,3)
		text_at(Vector2(100,225),"Enter the host’s LAN IP on every computer.",22,INK)
		spaced(Vector2(101,269),"HOST IPv4 ADDRESS",12,MUTED,3)
		if not join_error.is_empty(): text_at(Vector2(101,368),join_error,16,AMBER)
		text_at(Vector2(101,602),"Use 127.0.0.1 only when playing on the same computer.",16,MUTED)
		return
	text_at(Vector2(88,131),"BLACKWARD",78,INK,true)
	spaced(Vector2(101,164),"THE FIELD CO-OP",14,MUTED,4)
	text_at(Vector2(99,223),"JOIN THE HOST",29,INK)
	spaced(Vector2(101,269),"HOST ADDRESS",12,MUTED,3)
	if not join_error.is_empty(): text_at(Vector2(101,368),join_error,16,AMBER)
	text_at(Vector2(824,291),"THE FIELD",21,INK)
	text_at(Vector2(824,326),"Up to 3 players",18,MUTED)
	text_at(Vector2(824,356),"Each player runs the PC game.",16,MUTED)
	text_at(Vector2(824,386),"The host must keep the game open.",16,MUTED)

func draw_result() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.006,.013,.018,.56))
	spaced(Vector2(101,85),"RAZzle-dazzle" if game.has_method("wave_objective") else ("THE FIELD" if game.field_mode else "THE WARDS"),14,MUTED,4)
	var title := "SIGNAL LOST" if game.state == "dead" else ("RELAY ONLINE" if game.field_mode else "QUARANTINE BROKEN")
	if game.has_method("wave_objective") and game.state=="win": title = "EXTRACTED"
	text_at(Vector2(96,155),title,48,AMBER if game.state == "dead" else INK)
	var stats := "TIME  %s     /     ZOMBIE KILLS  %d" % [game.format_time(game.elapsed),game.kills]
	if game.has_method("wave_objective"): stats = "TIME  %s     /     KILLS  %d     /     WAVE  %d" % [game.format_time(game.elapsed),game.kills,game.wave]
	elif game.field_mode: stats += "     /     BUNNY KILLS  %d" % game.bunny_kills
	stats += "     /     HEADSHOTS  %d" % game.headshots
	text_at(Vector2(101,207),stats,20,INK)
	draw_line(Vector2(101,233),Vector2(1175,233),Color(.55,.57,.52,.35),1)
	if is_shared():
		text_at(Vector2(101,287),"The shared run has ended.",23,INK)
		text_at(Vector2(101,331),"A new run starts in %d seconds." % maxi(0,ceili(game.reset_countdown)),21,TEAL)
		text_at(Vector2(101,374),"Stay in the room to play again together.",18,MUTED)
		return
	if game.field_mode:
		if game.state == "dead" and has_checkpoint(): text_at(Vector2(101,287),"Japanese Church exit checkpoint available.",20,MUTED)
		elif game.state == "win": text_at(Vector2(101,287),"You made it past the treeline." if game.has_method("wave_objective") else "The signal is restored.",20,MUTED)
		if not can_restart(): text_at(Vector2(101,331),"Waiting for the host to restart the team.",19,AMBER)
	else:
		for i in game.splits.size():
			var at := Vector2(101+(i/5)*535,281+(i%5)*39)
			text_at(at,"%02d   %-18s   %s" % [i+1,game.names[i],game.format_time(game.splits[i])],18,MUTED)
		text_at(Vector2(101,494),"BEST COMPLETE RUN  "+game.format_time(game.best) if game.best > 0 else "Complete all ten wards to record a best time.",16,TEAL)

func draw_selection() -> void:
	if items.is_empty(): return
	var item := items[focus_index]
	if item is LineEdit: return
	if game.state=="multiplayer" and item.has_meta("room"): return
	var y: float = item.position.y+item.size.y*.5
	var tint := AMBER
	draw_line(Vector2(item.position.x-25,y),Vector2(item.position.x-9,y),tint,2)
	if game.state in ["menu","map_select"]:
		draw_colored_polygon(PackedVector2Array([Vector2(item.position.x-29,y-3),Vector2(item.position.x-5,y),Vector2(item.position.x-29,y+3)]),tint)
		scratch_line(Vector2(item.position.x-22,item.position.y+item.size.y+3),256 if focus_index == 0 else 190,tint)

func scratch_line(at: Vector2, width: float, color: Color) -> void:
	var points := PackedVector2Array([at,at+Vector2(width*.19,-1),at+Vector2(width*.21,-2.4),at+Vector2(width*.23,-.6),at+Vector2(width*.59,-.5),at+Vector2(width*.62,-2),at+Vector2(width*.64,-.4),at+Vector2(width,0),at+Vector2(width*.7,1),at+Vector2(width*.46,2),at+Vector2(width*.4,.8),at+Vector2(width*.17,1.5)])
	draw_colored_polygon(points,color)

func draw_footer() -> void:
	var pad: bool = game.controller_active
	var footer := "D-PAD / LS  Navigate       A  Select       B  Back" if pad else "↑ / ↓  Navigate       ENTER  Select       ESC  Back"
	if game.state in ["menu","map_select"]: footer = "← / →  Map       ↑ / ↓  Action       A  Select" if pad else "← / →  Map       ↑ / ↓  Action       ENTER  Select"
	elif game.state == "settings": footer = "↑ / ↓  Row       ← / →  Adjust       A  Toggle       B  Save and back" if pad else "↑ / ↓  Row       ← / →  Adjust       ENTER  Toggle       ESC  Save and back"
	elif game.state in ["join","friends"]: footer = "D-PAD  Navigate       A  Select       B  Back" if pad else "TAB  Next field       ENTER  Continue       ESC  Back"
	elif game.state == "pause": footer = "A  Select       B / START  Resume" if pad else "↑ / ↓  Navigate       ENTER  Select       ESC  Resume"
	if game.state == "pause" and is_coop() and not game.joined:
		footer = "A  Select       B  Leave room" if pad else "↑ / ↓  Navigate       ENTER  Select       ESC  Leave room"
	text_at(Vector2(64,681),footer,14,MUTED)
	if game.state not in ["menu","map_select"]: text_at(Vector2(1140,681),Ui.VERSION,13,DIM)

func wrapped_text(at: Vector2, value: String, width: float, points: int, color: Color) -> void:
	var line := ""
	var y := at.y
	for word in value.split(" "):
		var candidate := line+" "+word if not line.is_empty() else word
		if Ui.BODY.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > width and not line.is_empty():
			text_at(Vector2(at.x,y),line,points,color)
			y += points+10
			line = word
		else: line = candidate
	if not line.is_empty(): text_at(Vector2(at.x,y),line,points,color)

func is_touch() -> bool:
	return is_instance_valid(game) and bool(game.get("touch_mode"))

func mobile_button(label: String, at: Vector2, extent: Vector2, primary := false) -> Button:
	var button := make_button(label,at,extent,16)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_color_override("font_color",INK)
	for state_name in ["normal","hover","pressed","focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(.10,.16,.16,.92) if primary else Color(.035,.055,.06,.86)
		box.border_color = TEAL if primary else Color(.38,.43,.42,.6)
		if state_name in ["pressed","focus"]: box.border_color = AMBER
		box.set_border_width_all(1)
		box.set_corner_radius_all(7)
		box.content_margin_left = 9
		box.content_margin_right = 9
		button.add_theme_stylebox_override(state_name,box)
	return button

func mobile_action(label: String, action: String, at: Vector2, extent: Vector2, primary := false) -> void:
	var button := mobile_button(label,at,extent,primary)
	button.set_meta("action",action)
	button.pressed.connect(activate.bind(action))
	items.append(button)

func build_mobile_controls() -> void:
	var left := 30.0
	var panel_width := minf(310,size.x*.46)
	match game.state:
		"menu","map_select":
			for i in MAP_NAMES.size():
				var tab := mobile_button(["WARDS","FIELD","RAZ"][i],Vector2(left+i*(panel_width+6)/3.,92),Vector2((panel_width-12)/3.,48),game.selected_level==i)
				tab.pressed.connect(choose_map.bind(i))
				tabs.append(tab)
			mobile_action("PLAY","play",Vector2(left,154),Vector2(panel_width,56),true)
			mobile_action("CONTROLS","controls",Vector2(left,222),Vector2(panel_width*.5-4,48))
			mobile_action("SETTINGS","preferences",Vector2(left+panel_width*.5+4,222),Vector2(panel_width*.5-4,48))
		"pause":
			var labels := [["RESUME","resume"],["SETTINGS","preferences"],["CONTROLS","controls"]]
			if can_restart(): labels.append(["RESTART RUN","restart"])
			labels.append(["MAIN MENU","level_select"])
			for i in labels.size():
				mobile_action(labels[i][0],labels[i][1],Vector2(left,70+i*55),Vector2(235,48),i==0)
		"settings":
			mobile_action("SAVE & BACK","back",Vector2(size.x-182,16),Vector2(152,48))
			for i in 3:
				var page: String = ["Video","Audio","Controls"][i]
				var tab := mobile_button(page.to_upper(),Vector2(left+i*132,76),Vector2(124,48),page==settings_page)
				tab.pressed.connect(switch_page.bind(page))
				items.append(tab)
			var width := (size.x-72)*.5
			for i in MOBILE_ROWS[settings_page].size():
				var at := Vector2(left+(i%2)*(width+12),140+(i/2)*68)
				var stepped: bool = settings_page!="Video" or i!=3
				var row := mobile_button("",at+Vector2(52 if stepped else 0,0),Vector2(width-104 if stepped else width,56))
				row.add_theme_font_size_override("font_size",13)
				row.pressed.connect(adjust_mobile_setting.bind(i,1))
				mobile_setting_buttons[i] = row
				items.append(row)
				if stepped:
					for step_dir in [-1,1]:
						var step_button := mobile_button("−" if step_dir<0 else "+",at+Vector2(0 if step_dir<0 else width-48,0),Vector2(48,56))
						step_button.pressed.connect(adjust_mobile_setting.bind(i,step_dir))
						items.append(step_button)
			if settings_page=="Controls" and game.settings_from!="controls":
				mobile_action("TOUCH CONTROLS","layout",Vector2(left,220),Vector2(250,48))
			update_mobile_settings()
		"controls":
			mobile_action("BACK","back",Vector2(size.x-142,16),Vector2(112,48))
			if game.controls_from!="settings":
				mobile_action("TOUCH SETTINGS","settings",Vector2(left,size.y-68),Vector2(205,48))
		"dead","win":
			var y := size.y-80
			if can_restart():
				mobile_action("RETRY CHECKPOINT" if has_checkpoint() and game.state=="dead" else "RESTART RUN","restart",Vector2(left,y),Vector2(246,52),true)
			mobile_action("MAIN MENU","level_select",Vector2(left+262,y),Vector2(210,52))
		_:
			mobile_action("BACK","back",Vector2(left,size.y-70),Vector2(160,48))

func update_mobile_settings() -> void:
	if mobile_setting_buttons.is_empty(): return
	var prefs = game.preferences
	var values: Array = []
	match settings_page:
		"Video":
			var resolution: Vector2i = prefs.RESOLUTIONS[prefs.resolution]
			values = [str(prefs.brightness)+"%","AUTO" if resolution==Vector2i.ZERO else "%d × %d" % [resolution.x,resolution.y],str(prefs.cap)+" FPS" if prefs.cap else "AUTO","ON" if prefs.field_daylight else "OFF"]
		"Audio":
			for volume in prefs.volumes: values.append(str(volume)+"%")
		"Controls": values = ["%.1f" % game.touch_sensitivity]
	for i in mobile_setting_buttons:
		mobile_setting_buttons[i].text = MOBILE_ROWS[settings_page][i]+"\n"+str(values[i])

func adjust_mobile_setting(index: int, direction: int) -> void:
	var prefs = game.preferences
	match settings_page:
		"Video":
			match index:
				0:
					prefs.brightness = clampi(prefs.brightness+direction*5,50,180)
					game.camera.attributes.exposure_multiplier = prefs.brightness/100.0
				1:
					prefs.resolution = posmod(prefs.resolution+direction,prefs.RESOLUTIONS.size())
					game.update_web_resolution()
				2:
					prefs.cap = prefs.FPS_LIMITS[posmod(prefs.FPS_LIMITS.find(prefs.cap)+direction,prefs.FPS_LIMITS.size())]
					Engine.max_fps = prefs.cap
				3:
					prefs.field_daylight = not prefs.field_daylight
					if game.field_mode: game.level.air.set_daylight(prefs.field_daylight)
		"Audio":
			prefs.volumes[index] = clampi(prefs.volumes[index]+direction*5,0,100)
			prefs.apply_volume(index)
		"Controls": game.touch_sensitivity = clampf(game.touch_sensitivity+direction*.1,.3,2.5)
	update_mobile_settings()

func draw_mobile() -> void:
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO,size),Color("070c10"))
	var field: bool = game.field_mode if game.state in ["pause","dead","win"] else game.selected_level==1
	var texture := RAZ_ART if game.selected_level==2 else (field_background if field else wards_background)
	if texture!=null:
		var image_scale := maxf(size.x/texture.get_width(),size.y/texture.get_height())
		var image_size := texture.get_size()*image_scale
		draw_texture_rect(texture,Rect2((size-image_size)*.5,image_size),false)
	var main: bool = game.state in ["menu","map_select"]
	draw_rect(Rect2(Vector2.ZERO,size),Color(.009,.016,.020,.28 if main else .86))
	if main:
		for x in range(0,int(size.x),8):
			var shade := .82*(1.-smoothstep(140,size.x*.8,float(x)))
			draw_rect(Rect2(x,0,8,size.y),Color(.009,.016,.020,shade))
		text_at(Vector2(29,62),MAP_NAMES[game.selected_level],43,INK,true)
		text_at(Vector2(31,300),"Move left. Aim right.",14,MUTED)
		text_at(Vector2(31,323),"Aim at an enemy to fire automatically.",14,MUTED)
	elif game.state=="pause":
		text_at(Vector2(30,43),"PAUSED",29,INK)
		var map_rect := Rect2(292,70,maxf(100,size.x-322),maxf(110,size.y-180))
		if game.has_method("draw_survey"): game.draw_survey(self,map_rect)
		else: Map.draw_to(self,game,map_rect,game.field_mode,true)
		wrapped_text(Vector2(292,map_rect.end.y+28),objective(),map_rect.size.x,14,INK)
	elif game.state=="settings":
		text_at(Vector2(30,47),"SETTINGS",28,INK)
		if settings_page=="Controls":
			wrapped_text(Vector2(30,306),"Lower sensitivity for precise aiming. Higher sensitivity turns faster.",size.x-60,14,MUTED)
		elif settings_page=="Video":
			wrapped_text(Vector2(30,304),"AUTO keeps the phone render resolution modest. Lower resolution can improve frame rate.",size.x-60,13,MUTED)
	elif game.state=="controls":
		text_at(Vector2(30,47),"TOUCH CONTROLS",28,INK)
		var column := (size.x-72)*.5
		var sections := [
			["MOVE","Drag anywhere in the lower left to move."],
			["AIM & AUTO-FIRE","Drag the right side to aim. Your weapon fires automatically when an enemy is in your sights."],
			["SWITCH WEAPON","Tap the weapon button to cycle through the guns you have collected."],
			["PAUSE & INTERACT","Tap pause to take a break or change settings. USE appears beside the power switch."]]
		for i in sections.size():
			var at := Vector2(30+(i%2)*(column+12),100+(i/2)*105)
			text_at(at,sections[i][0],14,AMBER)
			wrapped_text(at+Vector2(0,25),sections[i][1],column,14,INK)
	elif game.state in ["dead","win"]:
		text_at(Vector2(30,56),"SIGNAL LOST" if game.state=="dead" else ("RELAY ONLINE" if field else "QUARANTINE BROKEN"),32,AMBER if game.state=="dead" else INK)
		text_at(Vector2(30,104),"TIME  "+game.format_time(game.elapsed)+"     KILLS  "+str(game.kills),17,INK)
		if game.state=="dead" and has_checkpoint():
			wrapped_text(Vector2(30,150),"Your checkpoint at the Japanese Church exit is ready.",size.x-60,16,MUTED)
		elif game.state=="win": text_at(Vector2(30,150),"You made it out.",17,MUTED)
	for child in surface.get_children():
		if child is Button and child.visible: visible_strings.append(child.text)
