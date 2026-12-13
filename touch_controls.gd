extends Control
## Two independent fingers: left thumb moves, right thumb aims. The game owns
## automatic firing; this overlay only adds weapon switching and contextual use.
const UI := preload("res://ui_theme.gd")
const INK := Color("e6e8dc")
const TEAL := Color("8dc6b7")
const AMBER := Color("dfb477")
const PANEL := Color(.025,.055,.06,.62)
var game: Node3D
var enabled := false:
	set(value):
		if enabled == value: return
		enabled = value
		clear()
var movement := Vector2.ZERO
# Retained for the input interface. Touch play never holds fire or zoom.
var firing := false
var aiming := false
## Optional CSS safe-area insets in viewport pixels: left, top, right, bottom.
var safe_insets := Vector4.ZERO
var contacts: Dictionary = {}
var move_id := -1
var look_id := -1
var move_origin := Vector2.ZERO
var move_tip := Vector2.ZERO
var buttons: Dictionary = {}
var layout_scale := 1.0
var layout_origin := Vector2.ZERO
var canvas := Vector2(844,390)
var stick_center := Vector2.ZERO
var stick_radius := 53.0
var cached_size := Vector2.ZERO
var cached_insets := Vector4.ZERO
var cached_state := ""
var cached_weapon := -1
var cached_use := false
var elapsed := 0.0
var hint_visible := true
var panel_styles: Dictionary = {}

func setup(owner_game: Node3D) -> void:
	game = owner_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not resized.is_connected(layout_changed): resized.connect(layout_changed)
	refresh_layout()

func layout_changed() -> void:
	clear()
	refresh_layout()

func _process(dt: float) -> void:
	if not is_instance_valid(game): return
	if cached_state != game.state:
		cached_state = game.state
		clear()
	if cached_size != size or cached_insets != safe_insets:
		clear()
		refresh_layout()
	visible = enabled and game.state == "run"
	if not visible: return
	if cached_weapon != game.weapon:
		cached_weapon = game.weapon
		queue_redraw()
	refresh_context()
	if hint_visible:
		elapsed += dt
		if elapsed >= 8.:
			hint_visible = false
			queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		clear()

func clear() -> void:
	contacts.clear()
	move_id = -1
	look_id = -1
	movement = Vector2.ZERO
	firing = false
	aiming = false
	move_tip = Vector2.ZERO
	queue_redraw()

func refresh_layout() -> void:
	cached_size = size
	cached_insets = safe_insets
	layout_origin = Vector2(safe_insets.x,safe_insets.y)
	var available := size-layout_origin-Vector2(safe_insets.z,safe_insets.w)
	layout_scale = maxf(1.,minf(available.x/844.,available.y/390.))
	canvas = available/layout_scale
	stick_center = Vector2(89.,canvas.y-100.)
	buttons = {
		"pause": Rect2(canvas.x-62.,14.,48.,48.),
		"weapon": Rect2(canvas.x-150.,canvas.y-80.,122.,52.)
	}
	cached_use = false
	refresh_context()
	queue_redraw()

func refresh_context() -> void:
	var available := is_instance_valid(game) and can_use()
	if available == cached_use: return
	cached_use = available
	if available:
		buttons["use"] = Rect2(canvas.x-114.,canvas.y-154.,72.,52.)
	else:
		buttons.erase("use")
	queue_redraw()

func is_landscape() -> bool:
	return size.x >= size.y

func local_touch(point: Vector2) -> Vector2:
	return (point-layout_origin)/layout_scale

func handle_input(event: InputEvent) -> bool:
	if not enabled or not is_instance_valid(game): return false
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return false
	if cached_size != size or cached_insets != safe_insets:
		clear()
		refresh_layout()
	if cached_state != game.state:
		cached_state = game.state
		clear()
	if game.state != "run":
		clear()
		return false
	if not is_landscape():
		clear()
		return true
	refresh_context()
	var point := local_touch(event.position)
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			release_contact(event.index,point,event.canceled)
		else:
			press_contact(event.index,point)
	else:
		drag_contact(event.index,point)
	return true

func press_contact(index: int, point: Vector2) -> void:
	if contacts.has(index): return
	for action: String in buttons:
		var rect: Rect2 = buttons[action]
		if not rect.has_point(point): continue
		if action_is_held(action):
			contacts[index] = {"role":"ignored","last":point}
			return
		contacts[index] = {"role":action,"last":point}
		if action == "pause":
			game.pause_run()
			clear()
		else:
			queue_redraw()
		return
	if point.x < canvas.x*.40 and point.y > canvas.y*.30:
		if move_id != -1:
			contacts[index] = {"role":"ignored","last":point}
			return
		move_id = index
		move_origin = point
		move_tip = point
		contacts[index] = {"role":"move","last":point}
		queue_redraw()
	elif look_id == -1:
		look_id = index
		contacts[index] = {"role":"look","last":point}
	else:
		contacts[index] = {"role":"ignored","last":point}

func drag_contact(index: int, point: Vector2) -> void:
	if not contacts.has(index): return
	var contact: Dictionary = contacts[index]
	var delta: Vector2 = point-contact.last
	contact.last = point
	match str(contact.role):
		"move":
			var offset := point-move_origin
			# Small dead zone suppresses thumb tremor while retaining analog speed.
			var magnitude := clampf((offset.length()-5.)/(stick_radius-5.),0.,1.)
			movement = offset.normalized()*magnitude
			move_tip = move_origin+offset.limit_length(stick_radius)
			queue_redraw()
		"look": apply_look(delta)

func release_contact(index: int, point: Vector2, canceled := false) -> void:
	if not contacts.has(index): return
	var action: String = contacts[index].role
	contacts.erase(index)
	match action:
		"move":
			move_id = -1
			movement = Vector2.ZERO
			queue_redraw()
		"look": look_id = -1
		"weapon","use":
			if not canceled and buttons.has(action):
				var target: Rect2 = buttons[action]
				if target.has_point(point): activate(action)
			queue_redraw()

func apply_look(delta: Vector2) -> void:
	if not is_instance_valid(game.player): return
	var gain := .008*float(game.touch_sensitivity)
	game.player.rotation.y -= delta.x*gain
	game.pitch = clampf(game.pitch-delta.y*gain,-1.35,1.35)

func can_use() -> bool:
	return game.field_mode and is_instance_valid(game.level) and game.level.has_method("can_use_breaker") and game.level.can_use_breaker()

func activate(action: String) -> void:
	match action:
		"weapon": game.weapon = posmod(game.weapon+1,game.ammo.size())
		"use":
			if can_use():
				if game.has_method("use_shared_breaker"): game.use_shared_breaker()
				else: game.level.use_breaker()
	refresh_context()

func action_is_held(action: String) -> bool:
	for contact: Dictionary in contacts.values():
		if contact.role == action: return true
	return false

func caption(point: Vector2, text: String, font_size := 12, color := INK) -> void:
	var width := UI.BODY.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	draw_string(UI.BODY,point-Vector2(width*.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func panel(rect: Rect2, active := false, tint := TEAL) -> void:
	var key := tint.to_html()+str(active)
	if not panel_styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(tint,.21) if active else PANEL
		style.border_color = Color(tint,.95 if active else .40)
		style.set_border_width_all(1)
		style.set_corner_radius_all(10)
		panel_styles[key] = style
	draw_style_box(panel_styles[key],rect)

func _draw() -> void:
	if not enabled or not is_instance_valid(game) or game.state != "run": return
	draw_set_transform(layout_origin,0,Vector2.ONE*layout_scale)
	if not is_landscape():
		draw_rect(Rect2(Vector2.ZERO,canvas),Color(.02,.035,.04,.95))
		caption(canvas*.5-Vector2(0,12),"TURN YOUR PHONE",20)
		caption(canvas*.5+Vector2(0,18),"Play in landscape",14,TEAL)
		return
	var center := move_origin if move_id != -1 else stick_center
	var tip := move_tip if move_id != -1 else center
	draw_circle(center,stick_radius,Color(.04,.09,.09,.35))
	draw_arc(center,stick_radius,0,TAU,64,Color(TEAL,.40),1.2,true)
	draw_circle(tip,24.,Color(TEAL,.27 if move_id != -1 else .13))
	draw_arc(tip,23.,0,TAU,40,Color(TEAL,.85 if move_id != -1 else .45),1.4,true)
	if move_id == -1: caption(center+Vector2(0,4),"MOVE",11,Color(INK,.75))
	var pause: Rect2 = buttons.pause
	panel(pause,action_is_held("pause"))
	for x in [-4.,4.]:
		draw_line(pause.get_center()+Vector2(x,-7),pause.get_center()+Vector2(x,7),INK,3.,true)
	var weapon: Rect2 = buttons.weapon
	panel(weapon,action_is_held("weapon"))
	caption(weapon.get_center()-Vector2(0,2),"SWITCH GUN",12)
	var weapons := ["SHOTGUN","RIFLE","FLAMER"]
	caption(weapon.get_center()+Vector2(0,15),weapons[clampi(game.weapon,0,2)],10,Color(INK,.65))
	if buttons.has("use"):
		var interact: Rect2 = buttons.use
		panel(interact,action_is_held("use"),AMBER)
		caption(interact.get_center()+Vector2(0,4),"USE",13,AMBER)
	if hint_visible:
		caption(Vector2(canvas.x*.56,canvas.y-42.),"AIM AT ENEMIES TO FIRE",11,Color(INK,.65))
