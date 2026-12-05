extends Control

# All menus share a centered 16:9 design surface. The controls themselves scale
# with the drawing, so their focus and pointer regions remain aligned.
const Ui = preload("res://ui_theme.gd")
const Map = preload("res://hud_map.gd")
const MainHeading = preload("res://assets/ui/fonts/menu-heading.tres")
const TitleWear = preload("res://assets/ui/menu-typewear.gdshader")
const INK := Color("e5dfce")
const MUTED := Color("a39e91")
const AMBER := Color("d9aa6b")
const TEAL := Color("83c4b0")
const DIM := Color("696e6b")
const DESIGN := Vector2(1280,720)
const MENU_STATES := ["menu","map_select","pause","settings","controls","join","friends","dead","win"]
var game: Node3D
var surface := Control.new()
var items: Array[Control] = []
var tabs: Array[Button] = []
var url: LineEdit
var code: LineEdit
var join_error := ""
var visible_strings: Array[String] = []
var cached_state := ""
var cached_level := -1
var cached_device := false
var settings_page := "Video"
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
var saved_code := ""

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
	if ResourceLoader.exists("res://assets/ui/menu_wards.png"):
		wards_background = load("res://assets/ui/menu_wards.png")
	if ResourceLoader.exists("res://assets/ui/menu_field.png"):
		field_background = load("res://assets/ui/menu_field.png")
	refresh()

func _process(_delta: float) -> void:
	if game == null: return
	refresh()
	queue_redraw()

func refresh() -> void:
	if not is_instance_valid(game) or not is_inside_tree(): return
	visible = game.state in MENU_STATES
	if not visible: return
	scale_factor = minf(size.x/DESIGN.x,size.y/DESIGN.y)
	design_origin = (size-DESIGN*scale_factor)*.5
	surface.position = design_origin
	surface.scale = Vector2.ONE*scale_factor
	if cached_state != game.state or cached_level != game.selected_level:
		var same_state: bool = cached_state == game.state
		if not same_state and not cached_state.is_empty(): saved_focus[cached_state] = focus_index
		cached_state = game.state
		cached_level = game.selected_level
		build_controls(focus_index if same_state else int(saved_focus.get(game.state,0)))
	if cached_device != game.controller_active:
		cached_device = game.controller_active
		if game.state == "controls": build_controls(focus_index)
	if game.state == "settings": update_settings()

func build_controls(preferred: int = 0) -> void:
	if is_instance_valid(url): saved_url = url.text
	if is_instance_valid(code): saved_code = code.text
	url = null
	code = null
	for child in surface.get_children():
		surface.remove_child(child)
		child.queue_free()
	calibration = null
	sliders.clear()
	items.clear()
	tabs.clear()
	match game.state:
		"menu","map_select":
			var title := WornHeading.new()
			title.font = MainHeading
			title.caption = "THE FIELD" if game.selected_level == 1 else "THE WARDS"
			title.position = Vector2(86,188)
			title.scale = Vector2(.66,1.5)
			title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var weathered := ShaderMaterial.new()
			weathered.shader = TitleWear
			title.material = weathered
			surface.add_child(title)
			for i in 2:
				var tab := make_button(["THE WARDS","THE FIELD"][i],Vector2(94+i*174,218),Vector2(163,43),25)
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
			add_action("CONTROLS","controls",Vector2(100,395),32)
			add_action("SETTINGS","preferences",Vector2(100,453),32)
			add_action("QUIT","quit",Vector2(100,511),32)
			for item in items: item.add_theme_font_override("font",Ui.MENU_TITLE)
			for item in items: item.add_theme_color_override("font_color",INK.darkened(.09))
		"pause":
			var disconnected: bool = is_coop() and not game.joined
			if not disconnected:
				add_action("RESUME","resume",Vector2(64,194),25)
				add_action("CONTROLS","controls",Vector2(64,258),23)
				add_action("SETTINGS","preferences",Vector2(64,318),23)
				if can_restart(): add_action("RESTART RUN","restart",Vector2(64,402),21)
			add_action("MAIN MENU","level_select",Vector2(64,457),21)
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
		"join","friends":
			url = make_edit(Vector2(100,285),Vector2(660,48),saved_url,"Host address",false)
			code = make_edit(Vector2(100,389),Vector2(660,48),saved_code,"Invite code",true)
			url.text_submitted.connect(func(_value: String): code.grab_focus())
			code.text_submitted.connect(func(_value: String): submit_join())
			items.append(url)
			items.append(code)
			add_action("JOIN CO-OP","join_submit",Vector2(100,491),25)
			add_action("BACK","back",Vector2(100,553),20)
		"dead","win":
			if can_restart():
				var retry := "RETRY FROM JAPANESE CHURCH EXIT" if has_checkpoint() and game.state == "dead" else "RESTART RUN"
				add_action(retry,"restart",Vector2(100,531),23)
			add_action("MAIN MENU","level_select",Vector2(100,585),21)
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

func make_edit(at: Vector2, extent: Vector2, value: String, hint: String, secret: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.position = at
	edit.size = extent
	edit.text = value
	edit.placeholder_text = hint
	edit.secret = secret
	edit.max_length = 256 if not secret else 128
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
	if action == "join_submit":
		submit_join()
		return
	game.ui_action(action)
	refresh()

func submit_join() -> void:
	if not is_instance_valid(url) or not is_instance_valid(code): return
	var endpoint := url.text.strip_edges()
	var invite := code.text.strip_edges()
	if endpoint.is_empty():
		join_error = "Enter the host address."
		url.grab_focus()
	elif not (endpoint.begins_with("wss://") or endpoint.begins_with("ws://127.0.0.1:") or endpoint.begins_with("ws://localhost:")):
		join_error = "Use a secure wss:// host address (or a local test address)."
		url.grab_focus()
	elif invite.is_empty():
		join_error = "Enter the invite code from your host."
		code.grab_focus()
	else:
		saved_url = endpoint
		saved_code = invite
		join_error = ""
		game.ui_start_friends(false,endpoint,invite)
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
	if game.state in ["menu","map_select"]: choose_map(posmod(game.selected_level+direction,2))
	elif game.state == "settings" and focus_index < SETTINGS_ROWS[settings_page].size(): adjust_setting(focus_index,direction)

func confirm_focus() -> void:
	if items.is_empty(): return
	var item := items[focus_index]
	if item is Button: item.pressed.emit()
	elif item is LineEdit:
		if item == url: code.grab_focus()
		else: submit_join()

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
	return game.has_method("show_team")

func can_restart() -> bool:
	return not is_coop() or (game.hosting and game.joined)

func has_checkpoint() -> bool:
	return game.field_mode and is_instance_valid(game.level) and not game.level.checkpoint.is_empty()

func objective() -> String:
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
	var live_view: bool = game.state=="settings" and settings_page=="Video" and game.settings_from=="pause"
	if not live_view: draw_rect(Rect2(Vector2.ZERO,size),Color("070c10"))
	draw_set_transform(design_origin,0,Vector2.ONE*scale_factor)
	var field: bool = game.field_mode if game.state in ["pause","dead","win"] else game.selected_level == 1
	var texture := field_background if field else wards_background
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
	var map_title := "THE FIELD" if game.selected_level == 1 else "THE WARDS"
	visible_strings.append(map_title)
	for i in tabs.size():
		var selected: bool = game.selected_level == i
		tabs[i].add_theme_color_override("font_color",INK if selected else MUTED.darkened(.25))
		if selected: scratch_line(Vector2(91+i*174,261),154,AMBER)

func draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.009,.018,.022,.35))
	spaced(Vector2(64,77),"THE FIELD" if game.field_mode else "THE WARDS",15,INK,4)
	var disconnected: bool = is_coop() and not game.joined
	text_at(Vector2(60,139),"DISCONNECTED" if disconnected else "PAUSED",43,INK)
	draw_line(Vector2(64,160),Vector2(330,160),AMBER,1.5)
	draw_line(Vector2(480,48),Vector2(480,640),Color(.55,.57,.52,.35),1)
	draw_line(Vector2(64,377),Vector2(340,377),Color(.55,.57,.52,.35),1)
	spaced(Vector2(520,77),"FIELD SURVEY" if game.field_mode else "WARD FLOOR PLAN",15,INK,3)
	Map.draw_to(self,game,Rect2(520,101,696,390),game.field_mode,true)
	spaced(Vector2(520,530),"CURRENT OBJECTIVE",13,MUTED,3)
	text_at(Vector2(520,563),objective(),24,INK)
	draw_line(Vector2(520,587),Vector2(1216,587),AMBER,1)
	text_at(Vector2(520,619),"TIME  "+game.format_time(game.elapsed),18,INK)
	text_at(Vector2(783,619),"INFECTED NEUTRALIZED  %d" % game.kills,17,INK)
	if disconnected:
		wrapped_text(Vector2(64,205),game.network_label.text,350,18,MUTED)
		text_at(Vector2(64,320),"Return to level select to reconnect.",16,MUTED)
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
	spaced(Vector2(101,85),"THE FIELD" if game.selected_level == 1 else "THE WARDS",13,MUTED,3)
	text_at(Vector2(97,143),"CONTROLS",46,INK)
	spaced(Vector2(101,182),"XBOX CONTROLLER" if game.controller_active else "KEYBOARD AND MOUSE",13,AMBER,3)
	var hints: Dictionary = game.controls()
	var sections := [["MOVEMENT / AIM",hints.move],["ACTIONS",hints.actions],["EQUIPMENT",hints.extra],["OTHER",hints.more]]
	for i in sections.size():
		spaced(Vector2(101,243+i*75),sections[i][0],12,MUTED,2)
		text_at(Vector2(101,272+i*75),sections[i][1],20,INK)
	text_at(Vector2(101,538),"Use the current input device to switch these prompts automatically.",15,MUTED)

func draw_join() -> void:
	text_at(Vector2(88,131),"BLACKWARD",78,INK,true)
	spaced(Vector2(101,164),"THE FIELD CO-OP",14,MUTED,4)
	text_at(Vector2(99,223),"JOIN THE HOST",29,INK)
	spaced(Vector2(101,269),"HOST ADDRESS",12,MUTED,3)
	spaced(Vector2(101,373),"INVITE CODE",12,MUTED,3)
	text_at(Vector2(101,465),join_error if not join_error.is_empty() else "Get the address and invite code from the host.",16,AMBER if not join_error.is_empty() else MUTED)
	text_at(Vector2(824,291),"THE FIELD",21,INK)
	text_at(Vector2(824,326),"Up to 3 players",18,MUTED)
	text_at(Vector2(824,356),"Each player runs the PC game.",16,MUTED)
	text_at(Vector2(824,386),"The host must keep the game open.",16,MUTED)

func draw_result() -> void:
	draw_rect(Rect2(Vector2.ZERO,DESIGN),Color(.006,.013,.018,.56))
	spaced(Vector2(101,85),"THE FIELD" if game.field_mode else "THE WARDS",14,MUTED,4)
	var title := "SIGNAL LOST" if game.state == "dead" else ("RELAY ONLINE" if game.field_mode else "QUARANTINE BROKEN")
	text_at(Vector2(96,155),title,48,AMBER if game.state == "dead" else INK)
	var stats := "TIME  %s     /     ZOMBIE KILLS  %d" % [game.format_time(game.elapsed),game.kills]
	if game.field_mode: stats += "     /     BUNNY KILLS  %d" % game.bunny_kills
	stats += "     /     HEADSHOTS  %d" % game.headshots
	text_at(Vector2(101,207),stats,20,INK)
	draw_line(Vector2(101,233),Vector2(1175,233),Color(.55,.57,.52,.35),1)
	if game.field_mode:
		if game.state == "dead" and has_checkpoint(): text_at(Vector2(101,287),"Japanese Church exit checkpoint available.",20,MUTED)
		elif game.state == "win": text_at(Vector2(101,287),"The signal is restored.",20,MUTED)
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
		footer = "A  Level select       B  Back" if pad else "ENTER  Level select       ESC  Back"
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
