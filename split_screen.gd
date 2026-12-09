extends Control

const LocalField := preload("res://split_field.gd")
var game := LocalField.new()
var panes: Array[TextureRect] = []
var views: Array[SubViewport] = []
var second_camera := Camera3D.new()
var second_models: Array[Node3D] = []
var second_gun := Node3D.new()
var second_optic := preload("res://rifle_optic.gd").new()
var second_ads := 0.
var crosshair := Label.new()
var second_status := Label.new()
var status_box := PanelContainer.new()
var split_visible := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		var view := SubViewport.new()
		view.size = Vector2i(640,360)
		view.audio_listener_enable_3d = i==0
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		views.append(view)
		var pane := TextureRect.new()
		pane.texture = view.get_texture()
		pane.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pane)
		panes.append(pane)
	views[0].own_world_3d = true
	views[1].world_3d = views[0].find_world_3d()
	game.field_mode = true
	views[0].add_child(game)
	views[1].add_child(second_camera)
	second_camera.attributes = game.camera.attributes
	second_camera.near = game.camera.near
	second_camera.far = game.camera.far
	second_camera.set_cull_mask_value(2,false)
	second_camera.set_cull_mask_value(4,false)
	game.camera.set_cull_mask_value(5,false)
	second_camera.add_child(second_gun)
	second_gun.transform = game.gun.transform
	second_models = game.Visuals.guns(game,second_gun)
	var flamer := game.Flamer.model()
	second_gun.add_child(flamer)
	second_models.append(flamer)
	for mesh: MeshInstance3D in second_gun.find_children("*","MeshInstance3D",true,false):
		mesh.layers = game.P2_GUN
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fill := OmniLight3D.new()
	fill.light_cull_mask = game.P2_GUN
	fill.omni_range = 1.3
	fill.light_energy = 1.6
	fill.light_volumetric_fog_energy = 0
	second_camera.add_child(fill)
	var hud := CanvasLayer.new()
	views[1].add_child(hud)
	hud.add_child(second_optic)
	second_optic.setup(second_camera,second_models[1],game,true)
	hud.add_child(status_box)
	status_box.position = Vector2(16,14)
	status_box.add_child(second_status)
	second_status.add_theme_font_override("font",preload("res://ui_theme.gd").BODY)
	second_status.add_theme_font_size_override("font_size",17)
	hud.add_child(crosshair)
	crosshair.text = "+"
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	resized.connect(layout)
	layout()

func layout() -> void:
	var full := Vector2i(size).max(Vector2i(2,2))
	split_visible = game.state=="run"
	var first := full
	if split_visible:
		if full.x > full.y*2: first.x = full.x/2
		else: first.y = full.y/2
	panes[0].size = first
	views[0].size = first
	panes[1].visible = split_visible
	views[1].render_target_update_mode = SubViewport.UPDATE_ALWAYS if split_visible else SubViewport.UPDATE_DISABLED
	if split_visible:
		var offset := Vector2i(first.x+1,0) if first.y==full.y else Vector2i(0,first.y+1)
		panes[1].position = offset
		panes[1].size = (full-offset).max(Vector2i.ONE)
		views[1].size = Vector2i(panes[1].size)
		views[1].scaling_3d_scale = views[0].scaling_3d_scale

func _input(event: InputEvent) -> void:
	if views.is_empty() or not game.joined: return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.device==game.second_pad:
			if event is InputEventJoypadButton and event.pressed: game.second_button(event.button_index)
			get_viewport().set_input_as_handled()
			return
	views[0].push_input(event,true)
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if views.is_empty() or not game.teammates.has(game.SECOND): return
	if split_visible!=(game.state=="run"): layout()
	if not split_visible:
		second_ads = 0.
		if second_optic.visible: second_optic.update_view(0.,false)
		return
	var m: Dictionary = game.teammates[game.SECOND]
	second_camera.global_transform = m.body.global_transform * Transform3D(Basis(Vector3.RIGHT,m.pitch),Vector3.UP*(.52 if m.hp<=0 else (.96 if m.low else 1.65)))
	var rifle_aim: bool = m.slow and m.weapon==1 and m.hp>0 and m.dash<=0
	second_ads = move_toward(second_ads,1. if rifle_aim else 0.,delta*6.5)
	second_camera.fov = lerpf(88.,second_optic.AIM_FOV,second_ads) if m.weapon==1 else (62. if m.slow else 88.)
	second_gun.position = Vector3(.24,-.27,-.48).lerp(second_optic.AIM_POSITION,second_ads if m.weapon==1 else 0.)
	for i in second_models.size(): second_models[i].visible = i==m.weapon and m.hp>0
	second_optic.update_view(second_ads if m.weapon==1 and m.hp>0 else 0.,not game.preferences.field_daylight,m.light)
	crosshair.visible = not second_optic.visible
	var stats := "P2    HP %d    %s  %d    Battery %d%%" % [ceili(m.hp),["Shotgun","Rifle","Flamer"][m.weapon],m.ammo[m.weapon],roundi(100.*m.battery/game.BATTERY_SECONDS)]
	if game.second_pad<0: stats = "P2    Connect an Xbox controller to play"
	elif m.hp<=0: stats = "P2    "+game.revive_status(game.revive_time.get(game.SECOND,0.))
	else: stats += "\nLB  %s    RB  %s" % [game.ability_names[game.second_ability],game.grenade_names[game.second_grenade]]
	second_status.text = stats
