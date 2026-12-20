extends CanvasLayer
## One isolated, real-time stage. Closing the journal releases the whole viewport.
const Style = preload("res://ui_theme.gd")
const Creature = preload("res://raz/creature.gd")
const FILES = [
	["brute","The Carrier","INCUBATING","A heavy footfall. A second heartbeat.","Bring him down before his bones begin to shift."],
	["wolf","The Hunger","TRANSFORMED","Listen for the crack of bone.","A kill restores its health. For eight seconds after feeding, it hits harder."],
	["police","Night Patrol","ARMORED","The first strike takes your footing.","A shock pins you and strips protection. Keep out of reach of the baton."],
	["drunk","Last Call","WANDERING","An unsteady gait hides a steady grip.","Watch your flanks when the crowd closes in."],
	["meth","The Rush","BURST PURSUIT","The stillness between jolts is a warning.","Fragile at range. Sidestep the sprint and fire as it slows."],
	["ghost","The Witness","BOUND TO THE WOODS","It remembers the face of everyone it sees.","Gunfire cannot kill it. A touch drains life and slows your escape. Cross the treeline."]
]
var stage: SubViewport
var rig: Node3D
var lens: Camera3D
var plate: TextureRect
var panel: ColorRect
var dossier: VBoxContainer
var actor
var selected := 0
var view_time := 0.
var focus := Vector3.ZERO
var controller := false

func _ready() -> void:
	layer = 85
	visible = false

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	var key := 0
	if event is InputEventKey:
		key = event.keycode if event.keycode else event.physical_keycode
		controller = false
	elif event is InputEventJoypadButton:
		var game := get_parent()
		if "gamepads" in game and not game.gamepads.accepts(event.device): return
		match event.button_index:
			JOY_BUTTON_LEFT_STICK: key = KEY_B
			JOY_BUTTON_B: key = KEY_ESCAPE
			JOY_BUTTON_DPAD_LEFT: key = KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT: key = KEY_RIGHT
			_: return
		controller = true
	if key==KEY_B:
		if visible: close()
		else: open(selected)
	elif not visible: return
	elif key in [KEY_ESCAPE,KEY_BACKSPACE]: close()
	elif key in [KEY_LEFT,KEY_UP]: select_file(selected-1)
	elif key in [KEY_RIGHT,KEY_DOWN]: select_file(selected+1)
	else: return
	get_viewport().set_input_as_handled()

func open(index := 0) -> void:
	if visible:
		select_file(index)
		return
	visible = true
	panel = ColorRect.new()
	panel.color = Color("090e10")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = SubViewport.new()
	stage.size = Vector2i(832,1024)
	stage.own_world_3d = true
	stage.transparent_bg = false
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.msaa_3d = Viewport.MSAA_2X
	panel.add_child(stage)
	rig = Node3D.new()
	stage.add_child(rig)
	lens = Camera3D.new()
	rig.add_child(lens)
	lens.fov = 30.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = panel.color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("90a9ad")
	env.ambient_light_energy = .18
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	lens.environment = env
	illuminate(Vector3(-1.4,1.63,-1.2),Color("ffe3cc"),1.7)
	illuminate(Vector3(.76,.8,1.25),Color("83d9df"),1.9)
	illuminate(Vector3(.7,-.47,-1.1),Color("ba7764"),.65)
	plate = TextureRect.new()
	panel.add_child(plate)
	plate.texture = stage.get_texture()
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plate.anchor_right = .5
	plate.anchor_bottom = 1.
	dossier = VBoxContainer.new()
	panel.add_child(dossier)
	dossier.anchor_left = .54
	dossier.anchor_right = .935
	dossier.anchor_bottom = 1.
	dossier.alignment = BoxContainer.ALIGNMENT_CENTER
	dossier.add_theme_constant_override("separation",16)
	select_file(index)

func illuminate(direction: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	rig.add_child(light)
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = energy==1.7
	light.directional_shadow_max_distance = 5.
	light.look_at_from_position(direction,Vector3.ZERO,Vector3.UP)

func line(words: String, font: Font, size: int, ink: Color) -> void:
	var label := Label.new()
	dossier.add_child(label)
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",ink)

func select_file(index: int) -> void:
	selected = posmod(index,FILES.size())
	var file: Array = FILES[selected]
	if actor: actor.free()
	actor = Creature.new()
	rig.add_child(actor)
	actor.configure(file[0])
	actor.phase = 0.0
	actor.animator.seek([.01,.92,1.7,2.4,3.15,1.35][selected],true)
	actor.animate(0.,0.,0.,false,.01)
	view_time = 0.
	for label in dossier.get_children(): label.free()
	line("BLACKWARD     /     FIELD NOTES      %02d   –   06" % (selected+1),Style.HUD,16,Style.TEAL)
	line(file[1],Style.MENU_TITLE,62,Style.INK)
	line(file[2],Style.HUD,18,Style.AMBER)
	var rule := ColorRect.new()
	rule.color = Color("455451")
	rule.custom_minimum_size.y = 1.
	dossier.add_child(rule)
	line(file[3],Style.TITLE,29,Style.INK)
	line(file[4],Style.BODY,18,Color("a9b4b1"))
	line("\nD-PAD      BROWSE             B      CLOSE" if controller else "\n←    →      BROWSE             B      CLOSE",Style.HUD,15,Style.AMBER)
	var sk: Skeleton3D = actor.skeleton
	var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_Head")).origin
	focus = head+Vector3(0.,-.192,0.)
	if selected==1: focus.y += .07
	frame(0.)

func frame(t: float) -> void:
	var distance := [2.15,2.75,1.99,1.81,1.70,2.02][selected] as float
	var angle: float = [.012,.32,-.12,.23,-.28,.02][selected]+.115*sin(t*.56)
	lens.look_at_from_position(focus+Vector3(sin(angle)*distance,.106,-cos(angle)*distance),focus,Vector3.UP)

func _process(delta: float) -> void:
	if not visible or not actor: return
	var dt := minf(delta,.067)
	view_time += dt
	actor.animate(0.,0.,0.,false,dt)
	frame(view_time)

func close() -> void:
	visible = false
	actor = null
	if panel: panel.queue_free()
