extends Node3D

const Enemy = preload("res://infected.gd")
const Hud = preload("res://hud.gd")
const MenuUi = preload("res://menu_ui.gd")
const PickupVisual = preload("res://pickup_visual.gd")
const Hints = preload("res://control_hints.gd")
const GamepadFilter = preload("res://gamepad_filter.gd")
const Grenade = preload("res://grenade.gd")
const FragVisual = preload("res://frag_visual.gd")
const Level = preload("res://level.gd")
const Visuals = preload("res://visuals.gd")
const Field = preload("res://night_field.gd")
const Flamer = preload("res://field_flamer.gd")
const HEADSHOT_MULTIPLIER := 2
enum BulletContact { MISS, BODY, HEAD }
const Mobile = preload("res://mobile_platform.gd")
const TouchControls = preload("res://touch_controls.gd")
var touch_controls: Control
var touch_mode := false
var mobile_device := false
var touch_sensitivity := 1.0
var touch_portrait := false
var web_suspend_callback: JavaScriptObject
var web_resize_callback: JavaScriptObject
var mouse_suppressed_after_touch := false
@export var field_mode := false
const RAZ_MAP := 2
var selected_level := 0
var hosting_raz := false
var names := ["ADMISSIONS","PATIENT WARD","NEURAL THERAPY","REFECTORY","ISOLATION","MAINTENANCE","SURGICAL WING","RECREATION","CONTAINMENT","ASSEMBLY"]
var state := "menu"
var player: CharacterBody3D
var player_collider: CollisionShape3D
var crouched := false
var ads_blend := 0.0
var rifle_optic: Visuals.RifleOptic
var ability_index := 0
var ability_names := ["DASH","NEURAL PULSE","FIELD PATCH"]
var ability_cd := 0.0
var ability_recharge := 2.0
var grenade_index := 0
var grenade_names := ["FRAG","SHOCK","INCENDIARY"]
var grenade_cd := 0.0
var grenade_recharge := 6.0
var throw_time := 0.0
var burn_zones: Array[Dictionary] = []
var blackout_time := 0.0
const BATTERY_SECONDS := 45.0
const BATTERY_REFILL := 18.0
var battery_charge := BATTERY_SECONDS
var ward_age := 0.0
var breath_played := false
var camera: Camera3D
var gun: Node3D
var muzzle: OmniLight3D
var lamp: SpotLight3D
var lamp_spill: SpotLight3D
var mouse_intent := Vector2.ZERO
var mouse_intent_since := 0
var capture_guard_until := 0
var last_pad_input := 0
var displayed_weapon := 0
var weapon_change := 0.0
var hud: Control
var menu_ui: Control
var preferences := preload("res://player_settings.gd").new()
var controls_from := "menu"
var pickup_message := ""
var pickup_flash := 0.0
var world: Node3D
var level: Node3D
var gun_models: Array[Node3D] = []
var controller_active := false
var active_pad := -1
var gamepads := GamepadFilter.new()
var look_speed := 2.4
var dead_zone := 0.18
var aim_assist := true
var invert_y := false
var rumble := true
var smooth_look := Vector2.ZERO
var restart_hold := 0.0
var bot_direction := Vector3.ZERO
var enemies: Array = []
var gates: Array[Node3D] = []
var pickups: Array = []
var room_lights: Array = []
var scares: Dictionary = {}
var materials: Dictionary = {}
var sounds: Dictionary = {}
var health := 100.0
var ammo := [40,180]
var weapon := 0
var current_ward := 0
var elapsed := 0.0
var best := 0.0
var splits: Array[float] = []
var kills := 0
var bunny_kills := 0
var headshots := 0
var shot_cd := 0.0
var dash_cd := 0.0
var dash_time := 0.0
var dash_dir := Vector3.ZERO
var hurt_flash := 0.0
var hit_confirm := 0.0
var scare_flash := 0.0
var recoil := 0.0
var pitch := 0.0
var age := 0.0
var banner := ""
var banner_time := 0.0
var rng := RandomNumberGenerator.new()
var smoke_test := false
var capture := false
var bot_run := false
var bot_wait := 0.0
var bot_report := 20.0
var debug_tick := 0
var test_stage := 0

func _ready() -> void:
	mobile_device = Mobile.touch_device()
	touch_mode = mobile_device
	var touch_prefs := ConfigFile.new()
	if touch_prefs.load("user://touch.cfg") == OK:
		touch_sensitivity = clampf(float(touch_prefs.get_value("touch","sensitivity",1.0)),.3,2.5)
	get_viewport().size_changed.connect(update_web_resolution)
	rng.seed = 481516
	smoke_test = "--smoke-test" in OS.get_cmdline_user_args()
	capture = "--capture" in OS.get_cmdline_user_args()
	bot_run = "--bot-run" in OS.get_cmdline_user_args()
	make_materials()
	for key in ["shot","auto","hit","death","scare","door","hum","pickup","breath","slam","blast"]:
		sounds[key] = load("res://audio/"+key+".wav")
	if field_mode:
		sounds["bullet_impact"] = preload("res://audio/night_field/bullet-impact.wav")
		for key in ["shot","auto","bullet_impact"]:
			var variations := AudioStreamRandomizer.new()
			variations.random_pitch = 1.07 if key=="bullet_impact" else 1.035
			variations.add_stream(0,sounds[key])
			sounds[key] = variations
	var cfg := ConfigFile.new()
	if cfg.load("user://records-v04.cfg") == OK:
		best = float(cfg.get_value("run","best",0.0))
	preferences.load_preferences()
	update_web_resolution()
	load_controller_settings()
	Input.joy_connection_changed.connect(pad_connection)
	if not field_mode: setup_environment()
	build_world()
	build_player()
	camera.attributes.exposure_multiplier = preferences.brightness/100.0
	var layer := CanvasLayer.new()
	add_child(layer)
	rifle_optic = Visuals.RifleOptic.new()
	layer.add_child(rifle_optic)
	rifle_optic.setup(camera,gun_models[1],self)
	hud = Control.new()
	hud.set_script(Hud)
	hud.game = self
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	menu_ui = MenuUi.new()
	layer.add_child(menu_ui)
	menu_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_ui.setup(self)
	touch_controls = TouchControls.new()
	layer.add_child(touch_controls)
	touch_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_controls.setup(self)
	touch_controls.enabled = touch_mode
	selected_level = 1 if field_mode else int(get_tree().get_meta("ui_selected_level",0))
	if get_tree().has_meta("ui_selected_level"): get_tree().remove_meta("ui_selected_level")
	if not field_mode and get_tree().has_meta("ui_open_map_select"):
		get_tree().remove_meta("ui_open_map_select")
		state = "menu"
		sync_cursor()
	if not field_mode and get_tree().has_meta("ui_open_shared_rooms"):
		get_tree().remove_meta("ui_open_shared_rooms")
		state = "multiplayer"
		sync_cursor()
	var ambience := AudioStreamPlayer.new()
	ambience.bus = "Effects"
	ambience.stream = sounds.hum
	ambience.volume_db = -23
	add_child(ambience)
	if DisplayServer.get_name() != "headless":
		ambience.play()
	if get_tree().has_meta("field_pad"):
		set_input_scheme(true,int(get_tree().get_meta("field_pad")))
		get_tree().remove_meta("field_pad")
	if field_mode or smoke_test or capture or bot_run or get_tree().has_meta("restart_run"):
		if get_tree().has_meta("restart_run"): get_tree().remove_meta("restart_run")
		begin_run()
		if field_mode and get_tree().has_meta("chapel_retry"):
			level.restore_checkpoint(get_tree().get_meta("chapel_retry"))
			get_tree().remove_meta("chapel_retry")
	if smoke_test:
		print("CHECK: world built, %d wards, %d infected, %d gates" % [names.size(),enemies.size(),gates.size()])
		assert(gates.size() == 10 and enemies.size() > 35)
	if bot_run:
		health = 10000
		ammo = [1000,1000]
	if capture:
		capture_sequence()
	if OS.has_feature("web"):
		web_suspend_callback = JavaScriptBridge.create_callback(browser_suspend)
		JavaScriptBridge.get_interface("window").blackwardSuspend = web_suspend_callback
		web_resize_callback = JavaScriptBridge.create_callback(browser_resize)
		JavaScriptBridge.get_interface("window").blackwardResize = web_resize_callback
		JavaScriptBridge.eval("if (window.blackwardGameReady) window.blackwardGameReady()")

func browser_resize(args: Array) -> void:
	if args.size() < 2: return
	var target := Vector2i(maxi(1,int(args[0])),maxi(1,int(args[1])))
	if get_window().size != target: get_window().size = target
	update_web_resolution()

func browser_suspend(_args: Array = []) -> void:
	if is_instance_valid(touch_controls): touch_controls.clear()
	if touch_mode and state == "run": pause_run()



func update_web_resolution() -> void:
	var viewport := get_viewport()
	var pixels := Vector2(get_window().size)
	if pixels.x > 0 and pixels.y > 0:
		var target: Vector2i = preferences.RESOLUTIONS[preferences.resolution]
		if target!=Vector2i.ZERO and (preferences.fullscreen or OS.has_feature("web")):
			viewport.scaling_3d_scale = clampf(minf(target.x/pixels.x,target.y/pixels.y),.25,1.)
		else:
			viewport.scaling_3d_scale = 1.
		if mobile_device:
			# Render the world a little smaller while keeping menus and controls crisp.
			viewport.scaling_3d_scale = minf(viewport.scaling_3d_scale,minf(.85,sqrt(360000. / (pixels.x*pixels.y))))
		var portrait: bool = touch_mode and pixels.y > pixels.x
		if portrait != touch_portrait:
			touch_portrait = portrait
			if is_instance_valid(touch_controls): touch_controls.clear()
			if portrait and state == "run": pause_run()
		if is_instance_valid(touch_controls): touch_controls.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_instance_valid(touch_controls): touch_controls.clear()
		if touch_mode and state == "run": pause_run()

func activate_touch() -> void:
	if touch_mode: return
	touch_mode = true
	controller_active = false
	smooth_look = Vector2.ZERO
	if is_instance_valid(touch_controls): touch_controls.enabled = true
	sync_cursor()
	update_web_resolution()

func capture_sequence() -> void:
	state = "photo"
	set_input_scheme(true,0)
	banner_time = 0
	# Stage the real gameplay actors in Admissions under the actual renderer.
	for e in enemies: e.visible = false
	var chosen: Array = []
	for asset in ["walker","nurse","runner","soldier","brute"]:
		for e in enemies:
			var v: Node3D = e.parts.get_meta("infected_visual")
			if v.asset_name == asset:
				chosen.append(e)
				break
	assert(chosen.size() == 5)
	var lineup := [Vector3(-3.2,0.01,2.4),Vector3(-1.6,0.01,2.4),Vector3(0,0.01,2.4),Vector3(1.6,0.01,2.4),Vector3(3.2,0.01,2.4)]
	for i in 5:
		chosen[i].visible = true
		chosen[i].position = lineup[i]
		chosen[i].rotation = Vector3.ZERO
		var v: Node3D = chosen[i].parts.get_meta("infected_visual")
		v.animator.advance(0.6)
	player.position = Vector3(0,0.01,6.0)
	player.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	camera.position.y = 1.4
	camera.fov = 70
	gun.visible = false
	hud.visible = false
	for label in world.find_children("*","Label3D",true,false):
		if "01   ADMISSIONS" in label.text: label.visible = false
	lamp.visible = false
	lamp_spill.visible = false
	# Soft inspection lighting exposes modelling quality without replacing game light.
	var key := light_at(Vector3(-3,2.1,5.2),Color("c8d7cd"),1.2,9)
	var rim := light_at(Vector3(3,2.1,1.0),Color("b58c68"),0.65,8)
	await capture_frame("res://Infected-Lineup.png")
	for i in 5:
		for e in chosen: e.visible = false
		var actor: CharacterBody3D = chosen[i]
		actor.visible = true
		actor.position = Vector3(0,0.01,3.2)
		player.position = Vector3(0,0.01,4.5)
		camera.position.y = 1.75 if i != 4 else 2.1
		camera.fov = 58
		await capture_frame("res://Infected-%s.png" % actor.parts.get_meta("infected_visual").asset_name)
		var v: Node3D = actor.parts.get_meta("infected_visual")
		v.react("Attack",1.0,1.4)
		for frame in 12: v.animator.advance(0.05)
		await capture_frame("user://Infected-%s-attack.png" % v.asset_name)
		if i == 0: await capture_frame("res://Infected-Attack.png")
	key.queue_free()
	rim.queue_free()
	for e in chosen: e.visible = false
	player.position = Vector3(0,0.01,4.8)
	camera.position.y = 1.65
	camera.fov = 88
	gun.visible = true
	hud.visible = true
	lamp.visible = true
	lamp_spill.visible = true
	var patient: CharacterBody3D = chosen[0]
	patient.position = Vector3(1.7,0.01,1.6)
	patient.rotation.y = atan2(player.position.x-patient.position.x,player.position.z-patient.position.z)
	patient.visible = true
	var patient_visual: Node3D = patient.parts.get_meta("infected_visual")
	patient_visual.current_clip = ""
	patient_visual.play_clip("Run",1.0,0)
	patient_visual.animator.advance(0.22)
	await capture_frame("res://Preview.png")
	state = "menu"
	await capture_frame("res://Title.png")
	get_tree().quit()

func capture_frame(path: String) -> void:
	for _frame in 8: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func mat(color: Color, metal: float = 0.0, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.86
	m.metallic = metal
	if emit > 0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	return m


func make_materials() -> void:
	materials.wall = surface("tile",Color("b7c1b1"),0.12,0.22)
	materials.floor = surface("floor",Color("a2aaad"),0.08,0.20)
	materials.steel = surface("steel",Color("a3aeb2"),0.65,0.32)
	materials.ceiling = surface("plaster",Color("777b71"),0.0,0.20)
	materials.dark = mat(Color("151c20"),0.6)
	materials.metal = mat(Color("879394"),0.72)
	materials.lower = surface("plaster",Color("3d5752"),0.1,0.25)
	materials.white = mat(Color("a8b3a1"))
	materials.skin = mat(Color("8b9180"))
	materials.gown = mat(Color("77847b"))
	materials.cloth = mat(Color("a9aca0"))
	materials.leather = mat(Color("222a2a"))
	materials.blood = mat(Color("38201c"))
	materials.eye_socket = mat(Color("292322"))
	materials.eye = mat(Color("c1b5a0"),0.1)
	materials.eye.roughness = 0.18
	materials.teeth = mat(Color("9a977c"))
	materials.red = mat(Color("d44731"),0.0,1.0)
	materials.cyan = mat(Color("68b2a1"),0.0,0.55)
	materials.amber = mat(Color("dfac65"),0.0,0.65)
	materials.white_light = mat(Color("c3d4bd"),0.0,1.6)
	materials.warm_light = mat(Color("dfbc86"),0.0,1.3)
	materials.black = mat(Color("070b0d"))
	materials.paper = mat(Color("9d9a81"))
	materials.route_paint = mat(Color("b8a871"))
	materials.screen = mat(Color("152c25"),0.0,0.3)
	materials.gunmetal = surface("steel",Color("626d70"),0.70,2.0)
	materials.gunmetal.uv1_world_triplanar = false
	materials.gunmetal.roughness = 0.64
	materials.gun_polymer = mat(Color("29302e"),0.1)
	materials.gun_polymer.roughness = 0.78
	materials.brass = mat(Color("b39659"),0.75)
	materials.recoil_pad = mat(Color("121715"))
	materials.sight = mat(Color("6bccc0"),0,1.5)
	materials.flash = mat(Color("ffc476"),0,7.0)
	materials.flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	materials.weapon_steel = mat(Color("697c80"),0.80)
	materials.weapon_steel.roughness = 0.34
	materials.wood = surface("plaster",Color("5e4c3a"),0.0,0.35)
	materials.rust = surface("steel",Color("8e6650"),0.55,0.35)
	materials.glass = mat(Color("1d3835"),0.4)
	materials.glass.roughness = 0.14
	var noise := FastNoiseLite.new()
	noise.seed = 184
	noise.frequency = 0.06
	var image := Image.create(256,256,false,Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var n := noise.get_noise_2d(x,y)*0.22+0.75
			var vein := 0.7 if absf(noise.get_noise_2d(x*2,y*0.6)) < 0.025 else 1.0
			image.set_pixel(x,y,Color(n*vein,n*vein,n*vein))
	materials.skin.albedo_texture = ImageTexture.create_from_image(image)
	materials.gown.albedo_texture = ImageTexture.create_from_image(image)
	materials.cloth.albedo_texture = ImageTexture.create_from_image(image)

func surface(name: String, color: Color, metallic: float, scale_value: float) -> StandardMaterial3D:
	var material := mat(color,metallic)
	material.albedo_texture = load("res://assets/materials/"+name+".jpg")
	material.normal_enabled = true
	material.normal_texture = load("res://assets/materials/"+name+"-normal.png")
	material.normal_scale = 0.65
	material.roughness_texture = load("res://assets/materials/"+name+"-rough.png")
	material.roughness = 1.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE*scale_value
	return material

func box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, solid := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = material
	parent.add_child(mesh)
	mesh.position = pos
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		col.shape = bounds
		mesh.add_child(body)
		body.add_child(col)
	return mesh

func sphere(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1
	shape.radial_segments = 24
	shape.rings = 12
	mesh.mesh = shape
	mesh.material_override = material
	parent.add_child(mesh)
	mesh.position = pos
	mesh.scale = size
	return mesh

func sign_at(parent: Node3D, pos: Vector3, value: String, size: int = 50, color: Color = Color("80e5dd"), yaw: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = value
	l.font_size = size
	l.pixel_size = 0.008
	l.modulate = color
	l.outline_size = 4
	parent.add_child(l)
	l.position = pos
	l.rotation.y = yaw
	return l

func light_at(pos: Vector3, color: Color, energy: float, radius: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 1.3
	world.add_child(l)
	l.position = pos
	return l


func setup_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("10171b")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9bb1b6")
	e.ambient_light_energy = 0.055
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.glow_enabled = not mobile_device
	e.glow_intensity = 0.45
	e.glow_bloom = 0.05
	e.ssao_enabled = not mobile_device
	e.ssao_radius = 1.7
	e.ssao_intensity = 1.7
	e.ssil_enabled = not Mobile.compatibility()
	e.ssil_intensity = 0.55
	e.fog_enabled = true
	e.fog_light_color = Color("1a2529")
	e.fog_density = 0.009
	e.volumetric_fog_enabled = not Mobile.compatibility()
	e.volumetric_fog_density = 0.008
	e.volumetric_fog_albedo = Color("6e8582")
	e.volumetric_fog_length = 45
	env.environment = e
	add_child(env)

func build_world() -> void:
	level = Node3D.new()
	level.set_script(Field if field_mode else Level)
	level.game = self
	add_child(level)
	world = level
	level.build()


func spawn_enemy(ward: int, pos: Vector3, kind: int,student_style := -1) -> void:
	if field_mode and level.reserve.has(kind) and not level.reserve[kind].is_empty():
		var pool: Array = level.reserve[kind]
		var index := pool.size()-1 if student_style<0 else pool.find_custom(func(e): return e.student_style==student_style)
		if index>=0:
			var ready: CharacterBody3D = pool.pop_at(index)
			ready.ward = ward
			ready.position = pos
			ready.set_meta("spawn_point",pos)
			ready.collision_layer = 2
			ready.collision_mask = 5
			ready.visible = ward==current_ward
			ready.set_physics_process(true)
			enemies.append(ready)
			return
	var e := CharacterBody3D.new()
	e.set_script(Enemy)
	e.game = self
	e.ward = ward
	e.kind = kind
	if field_mode and kind!=3:
		e.student_style = (enemies.size() if student_style<0 else student_style)%Visuals.ActorVisual.STUDENT_MODELS.size()
	e.hp = [95.0,60.0,170.0,900.0][kind]
	e.speed = [3.8,6.5,2.9,4.2][kind]
	e.collision_layer = 2
	e.collision_mask = 5
	world.add_child(e)
	e.position = pos
	if field_mode: e.set_meta("spawn_point",pos)
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32 if kind != 3 else 0.50
	capsule.height = 1.9 if kind != 3 else 2.55
	if field_mode and kind == 1: capsule.height = 0.96
	col.shape = capsule
	e.add_child(col)
	col.position.y = capsule.height/2
	var body := Node3D.new()
	e.add_child(body)
	e.parts = body
	e.limbs = Visuals.infected(self,body,kind)
	e.visible = ward == current_ward
	enemies.append(e)


func build_player() -> void:
	player = CharacterBody3D.new()
	player.collision_layer = 4
	player.collision_mask = 3
	add_child(player)
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	player.add_child(col)
	player_collider = col
	camera = Camera3D.new()
	camera.position.y = 1.65
	camera.fov = 88
	camera.far = 225 if field_mode else 80
	camera.near = 0.055
	camera.attributes = CameraAttributesPractical.new()
	player.add_child(camera)
	if field_mode:
		level.actor = player
		player.position = Field.PLAYER_START+Vector3.UP*(level.ground.elevation(Field.PLAYER_START)+.12)
		player.rotation.y = -.08
	else:
		player.position = level.cell_to_world(level.rooms[0].entry)-Vector3(0,0,1.2)

	lamp = SpotLight3D.new()
	lamp.name = "FlashlightCore"
	lamp.light_color = Color("f2ead5")
	lamp.light_energy = 9.0
	lamp.spot_range = 32
	lamp.spot_angle = 29
	lamp.spot_angle_attenuation = 1.7
	lamp.spot_attenuation = 0.65
	lamp.light_volumetric_fog_energy = 0.22
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.025
	lamp.shadow_normal_bias = 0.7
	lamp.light_cull_mask = 1
	lamp.shadow_caster_mask = 1
	if not Mobile.compatibility(): lamp.light_projector = Visuals.flashlight_pattern()
	camera.add_child(lamp)
	lamp.position = Vector3(0.04,-0.025,-0.07)
	lamp_spill = SpotLight3D.new()
	lamp_spill.name = "FlashlightSpill"
	lamp_spill.light_color = Color("cbd4ce")
	lamp_spill.light_energy = 0.65
	lamp_spill.spot_range = 12
	lamp_spill.spot_angle = 46
	lamp_spill.spot_angle_attenuation = 2.0
	lamp_spill.spot_attenuation = 0.7
	lamp_spill.light_cull_mask = 1
	lamp_spill.shadow_enabled = not mobile_device
	lamp_spill.shadow_caster_mask = 1
	lamp_spill.light_volumetric_fog_energy = 0
	camera.add_child(lamp_spill)
	lamp_spill.position = lamp.position
	gun = Node3D.new()
	camera.add_child(gun)
	gun.scale = Vector3.ONE*0.72
	gun.position = Vector3(0.24,-0.27,-0.48)
	gun_models = Visuals.guns(self,gun)
	if field_mode:
		var tool := Flamer.model()
		gun.add_child(tool)
		gun_models.append(tool)
	set_viewmodel_layer(gun)
	muzzle = OmniLight3D.new()
	muzzle.light_color = Color("ffb75a")
	muzzle.omni_range = 9
	muzzle.light_energy = 0
	muzzle.shadow_enabled = not mobile_device
	muzzle.light_cull_mask = 1
	muzzle.shadow_caster_mask = 1
	gun.add_child(muzzle)
	muzzle.position = Vector3(0,0.065,-0.94)
	var fill := OmniLight3D.new()
	fill.light_color = Color("98b2bb")
	fill.light_energy = 1.6
	fill.light_cull_mask = 2
	fill.light_volumetric_fog_energy = 0
	fill.omni_range = 1.3
	camera.add_child(fill)
	fill.position = Vector3(-0.2,0.1,-0.25)

func spawn_pickup(pos: Vector3, kind: String) -> void:
	var n := Node3D.new()
	world.add_child(n)
	n.position = pos
	var visual := Flamer.model() if kind=="flamethrower" else PickupVisual.build(kind)
	n.add_child(visual)
	visual.position.y = -0.4
	if kind=="flamethrower":
		visual.position.y += .12
		visual.rotation.z = PI*.48
	visual.rotation.y = pos.x*1.7+pos.z*0.9
	visual.add_child(PickupVisual.glow(kind))
	pickups.append({"node":n,"kind":kind,"base":pos.y})

func begin_run() -> void:
	if field_mode:
		weapon = Field.STARTING_WEAPON
		displayed_weapon = weapon
		animate_weapon(0.0,Vector2.ZERO)
	state = "run"
	sync_cursor()
	capture_guard_until = Time.get_ticks_msec()+120
	activate_ward(0)

func activate_ward(i: int) -> void:
	current_ward = i
	ward_age = 0
	breath_played = false
	blackout_time = 0
	for entry in room_lights: entry.light.light_energy = entry.base
	for e in enemies:
		e.visible = e.ward == i or (e.dead and e.ward == i-1)
		if e.ward == i:
			e.active = not field_mode
	banner = "THE FIELD / RESTORE POWER" if field_mode else "%02d / %s" % [i+1,names[i]]
	banner_time = 3.0
	if i > 0:
		ammo[0] += 8
		ammo[1] += 30
		health = 10000.0 if bot_run else minf(100,health+15)

func remaining() -> int:
	var count := 0
	for e in enemies:
		if e.ward == current_ward and not e.dead:
			count += 1
	return count

func format_time(t: float) -> String:
	return "%02d:%05.2f" % [int(t)/60,fmod(t,60)]


func exit_hint() -> String:
	var target: Vector3 = level.rooms[current_ward].trigger
	var offset := target-player.position
	var angle := wrapf(atan2(-offset.x,-offset.z)-player.rotation.y,-PI,PI)
	var direction := "AHEAD" if absf(angle) < 0.6 else ("TURN AROUND" if absf(angle) > 2.4 else ("LEFT" if angle > 0 else "RIGHT"))
	return "EXIT %s / %dm" % [direction,roundi(Vector2(offset.x,offset.z).length())]

func _input(event: InputEvent) -> void:
	if capture or bot_run: return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			mouse_suppressed_after_touch = true
			activate_touch()
		elif not touch_mode:
			return
		if touch_portrait:
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(touch_controls) and touch_controls.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	# Godot also emits a mouse event for the first finger. Let menus receive it,
	# but never let that emulation fire a gun or rotate a captured pointer.
	if event is InputEventMouse and event.device == -1: return
	if event is InputEventMouseButton: mouse_suppressed_after_touch = false
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not gamepads.accepts(event.device): return
	route_input_device(event)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		toggle_fullscreen()
		return
	if state not in ["run","photo","capture"] and is_instance_valid(menu_ui):
		var viewport := get_viewport()
		if menu_ui.handle_input(event) and is_instance_valid(viewport): viewport.set_input_as_handled()
		return
	if state == "menu":
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var point: Vector2 = event.position * Vector2(1280,720) / get_viewport().get_visible_rect().size
			for i in RAZ_MAP+1:
				if hud.level_row(i).has_point(point):
					selected_level = i
					confirm()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
				selected_level = posmod(selected_level+(-1 if event.physical_keycode in [KEY_UP,KEY_W] else 1),RAZ_MAP+1)
				return
			if event.physical_keycode == KEY_M:
				selected_level = 1
				confirm()
				return
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			selected_level = posmod(selected_level+(-1 if event.button_index==JOY_BUTTON_DPAD_UP else 1),RAZ_MAP+1)
			return
	if state == "pause" and ((event is InputEventKey and event.pressed and event.physical_keycode == KEY_M) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_DPAD_DOWN)):
		return_to_menu()
		return
	if state == "run" and field_mode and level.can_use_breaker():
		if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
			level.use_breaker()
			return
	if event is InputEventMouseMotion and not controller_active and Time.get_ticks_msec() >= capture_guard_until:
		if state == "run" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			player.rotation.y -= event.relative.x*0.0023
			pitch = clampf(pitch-event.relative.y*0.0023,-1.35,1.35)
	if event is InputEventKey and event.pressed and not event.echo:
		if OS.has_feature("web") and event.physical_keycode == KEY_F2:
			preferences.resolution = 1 if preferences.resolution==0 else 0
			update_web_resolution()
			return
		if state == "settings":
			match event.physical_keycode:
				KEY_ESCAPE, KEY_ENTER: close_settings()
				KEY_LEFT: adjust_look(-0.2)
				KEY_RIGHT: adjust_look(0.2)
				KEY_UP: adjust_deadzone(0.02)
				KEY_DOWN: adjust_deadzone(-0.02)
				KEY_X: aim_assist = not aim_assist
				KEY_Y: invert_y = not invert_y
				KEY_V: rumble = not rumble
			return
		match event.physical_keycode:
			KEY_ENTER: confirm()
			KEY_ESCAPE: pause_run()
			KEY_R: restart_run()
			KEY_C:
				if state in ["menu","pause"]: open_settings()
			KEY_1: weapon = 0
			KEY_2: weapon = 1
			KEY_3:
				if ammo.size()>2: weapon = 2
			KEY_F: toggle_flashlight()
			KEY_F11:
				toggle_fullscreen()
			KEY_SPACE: jump()
			KEY_SHIFT: execute_ability()
			KEY_CTRL: toggle_crouch()
			KEY_Q: cycle_ability()
			KEY_E: cycle_grenade()
			KEY_G: throw_grenade()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			weapon = posmod(weapon+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),ammo.size())
	if event is InputEventJoypadButton and event.pressed:
		if state == "settings":
			match event.button_index:
				JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_START: close_settings()
				JOY_BUTTON_DPAD_LEFT: adjust_look(-0.2)
				JOY_BUTTON_DPAD_RIGHT: adjust_look(0.2)
				JOY_BUTTON_DPAD_UP: adjust_deadzone(0.02)
				JOY_BUTTON_DPAD_DOWN: adjust_deadzone(-0.02)
				JOY_BUTTON_X: aim_assist = not aim_assist
				JOY_BUTTON_Y: invert_y = not invert_y
				JOY_BUTTON_LEFT_SHOULDER: rumble = not rumble
			return
		match event.button_index:
			JOY_BUTTON_BACK:
				toggle_fullscreen()
			JOY_BUTTON_Y:
				if state in ["dead","win"]: restart_run()
			JOY_BUTTON_A:
				if state == "run": jump()
				else: confirm()
			JOY_BUTTON_B:
				if state == "run": toggle_crouch()
				elif state == "pause": pause_run()
			JOY_BUTTON_START: pause_run()
			JOY_BUTTON_LEFT_SHOULDER: execute_ability()
			JOY_BUTTON_RIGHT_SHOULDER:
				if state == "run": throw_grenade()
			JOY_BUTTON_X:
				if state in ["menu","pause"]: open_settings()
				else: toggle_flashlight()
			JOY_BUTTON_RIGHT_STICK:
				if state == "run": player.rotation.y += PI
			JOY_BUTTON_DPAD_LEFT: cycle_ability()
			JOY_BUTTON_DPAD_RIGHT: cycle_grenade()
			JOY_BUTTON_DPAD_UP: weapon = 0
			JOY_BUTTON_DPAD_DOWN: weapon = 2 if weapon==1 and ammo.size()>2 else 1

var settings_from := "menu"

func toggle_fullscreen() -> void:
	preferences.fullscreen = not preferences.fullscreen
	preferences.apply_display()
	update_web_resolution()
	preferences.save()

func open_settings() -> void:
	settings_from = state
	state = "settings"
	sync_cursor()

func close_settings() -> void:
	preferences.save()
	save_controller_settings()
	if not smoke_test and not "--touch-test" in OS.get_cmdline_user_args():
		var touch_prefs := ConfigFile.new()
		touch_prefs.set_value("touch","sensitivity",touch_sensitivity)
		touch_prefs.save("user://touch.cfg")
	state = settings_from
	sync_cursor()

func adjust_look(amount: float) -> void:
	look_speed = clampf(look_speed+amount,0.6,4.0)

func adjust_deadzone(amount: float) -> void:
	dead_zone = clampf(dead_zone+amount,0.06,0.35)

func load_controller_settings() -> void:
	var pads := gamepads.eligible_devices()
	if not pads.is_empty():
		active_pad = pads[0]
		set_input_scheme(true,active_pad)
	capture_guard_until = Time.get_ticks_msec()+600
	var prefs := GamepadFilter.preferences()
	look_speed = prefs.look_speed
	dead_zone = prefs.dead_zone
	aim_assist = prefs.aim_assist
	invert_y = prefs.invert_y
	rumble = prefs.rumble

func save_controller_settings() -> void:
	var cfg := ConfigFile.new()
	for item in [["look_speed",look_speed],["deadzone",dead_zone],["aim_assist",aim_assist],["invert_y",invert_y],["rumble",rumble]]:
		cfg.set_value("pad",item[0],item[1])
	if not smoke_test and not "--controller-test" in OS.get_cmdline_user_args(): cfg.save("user://controller.cfg")


func pad_connection(device: int, connected: bool) -> void:
	if capture or bot_run: return
	if connected:
		# Connecting a second device must not steal an active keyboard session.
		if not gamepads.accepts(device): return
		if not gamepads.accepts(active_pad): active_pad = device
	elif device == active_pad:
		if controller_active and state == "run": pause_run()
		var pads := gamepads.eligible_devices()
		if pads.is_empty():
			active_pad = -1
			set_input_scheme(false)
		else:
			active_pad = pads[0]
		banner = "CONTROLLER DISCONNECTED / RUN PAUSED" if state == "pause" else "CONTROLLER DISCONNECTED"
		banner_time = 4

func sync_cursor() -> void:
	if field_mode and is_instance_valid(level):
		level.sound.set_suspended(state in ["pause","settings","controls","dead"] and not is_shared_session())
		level.hares.set_suspended(state != "run" and not is_shared_session())
	if is_instance_valid(touch_controls) and state != "run": touch_controls.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch_mode else (Input.MOUSE_MODE_CAPTURED if state == "run" else (Input.MOUSE_MODE_HIDDEN if controller_active else Input.MOUSE_MODE_VISIBLE))

func set_input_scheme(controller: bool, device: int = -1) -> void:
	var was_touch := touch_mode
	if controller:
		var candidate := device if device >= 0 else active_pad
		if not gamepads.accepts(candidate): return
		active_pad = candidate
	if touch_mode:
		touch_mode = false
		if is_instance_valid(touch_controls):
			touch_controls.clear()
			touch_controls.enabled = false
	if controller_active == controller:
		if was_touch: sync_cursor()
		return
	controller_active = controller
	sync_cursor()
	mouse_intent = Vector2.ZERO
	smooth_look = Vector2.ZERO
	restart_hold = 0
	if controller: capture_guard_until = Time.get_ticks_msec()+120

func route_input_device(event: InputEvent) -> void:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not gamepads.accepts(event.device): return
	var now := Time.get_ticks_msec()
	if event is InputEventJoypadButton and event.pressed:
		last_pad_input = now
		set_input_scheme(true,event.device)
	elif event is InputEventJoypadMotion:
		var trigger: bool = event.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]
		var meaningful: bool = event.axis_value > 0.22 if trigger else absf(event.axis_value) > maxf(dead_zone+0.025,0.20)
		if meaningful:
			last_pad_input = now
			mouse_intent = Vector2.ZERO
			set_input_scheme(true,event.device)
	elif event is InputEventKey and event.pressed and not event.echo:
		set_input_scheme(false)
	elif event is InputEventMouseButton and event.pressed:
		set_input_scheme(false)
	elif event is InputEventMouseMotion and controller_active:
		if now < capture_guard_until or now-last_pad_input < 120: return
		if now-mouse_intent_since > 200:
			mouse_intent = Vector2.ZERO
			mouse_intent_since = now
		mouse_intent += event.relative
		if mouse_intent.length() >= 14: set_input_scheme(false)

func controls() -> Dictionary:
	var hints: Dictionary = Hints.for_device(controller_active)
	if is_shared_session():
		hints.more = "X flashlight / RS click quick turn / Start personal menu" if controller_active else "F flashlight / ESC personal menu / F11 fullscreen"
		hints.restart = ""
		hints.hold_restart = ""
	return hints

func vibrate(weak: float, strong: float, duration: float) -> void:
	if rumble and controller_active and gamepads.accepts(active_pad):
		Input.start_joy_vibration(active_pad,weak,strong,duration)

func focus_held() -> bool:
	if touch_mode: return false
	return pad_axis(JOY_AXIS_TRIGGER_LEFT) > 0.25 if controller_active else Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

func fire_held() -> bool:
	if touch_mode: return mobile_auto_fire()
	if not controller_active and mouse_suppressed_after_touch: return false
	return pad_axis(JOY_AXIS_TRIGGER_RIGHT) > .35 if controller_active else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func mobile_auto_fire() -> bool:
	# Use the same center ray as a real shot: cover and head hitboxes agree with
	# combat, and looking away immediately stops fire. No target locking or snap.
	if state != "run" or health <= 0 or touch_portrait or shot_cd > 0:
		return false
	if not is_instance_valid(touch_controls) or not touch_controls.enabled:
		return false
	if Time.get_ticks_msec() < capture_guard_until: return false
	var selected := loaded_slot(weapon,ammo)
	if ammo[selected] <= 0: return false
	var reach := Flamer.RANGE if selected == 2 else 65.0
	var origin := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin,origin-camera.global_basis.z*reach,11,[player.get_rid()])
	var hit := bullet_hit(query)
	var target: Object = hit.get("collider")
	if not is_instance_valid(target) or not target.has_method("damage"): return false
	if target is Node3D and not target.is_visible_in_tree(): return false
	# Dead infected can remain visible; living Field hare hitboxes use layer 8.
	if "dead" in target and target.dead: return false
	if not (target is CollisionObject3D) or (target.collision_layer & 10) == 0: return false
	if selected == 2: return Flamer.can_hit(self,origin,-camera.global_basis.z,target)
	return true

func update_controller(dt: float) -> void:
	if not controller_active or not gamepads.accepts(active_pad):
		smooth_look = Vector2.ZERO
		return
	var raw := Vector2(stick(JOY_AXIS_RIGHT_X),stick(JOY_AXIS_RIGHT_Y))
	var curve := Vector2(signf(raw.x)*pow(absf(raw.x),1.55),signf(raw.y)*pow(absf(raw.y),1.55))
	smooth_look = smooth_look.lerp(curve,1.0-exp(-dt*24))
	var friction := 1.0
	var assist_target: CharacterBody3D = null
	var best_angle := 0.14
	if controller_active and aim_assist:
		for e in enemies:
			if not e.active or e.dead: continue
			var offset: Vector3 = e.global_position+Vector3.UP*enemy_aim_height(e)-camera.global_position
			if offset.length() > 30: continue
			var angle := (-camera.global_basis.z).angle_to(offset)
			if angle < best_angle:
				var q := PhysicsRayQueryParameters3D.create(camera.global_position,camera.global_position+offset,3,[player.get_rid()])
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if hit and hit.collider == e:
					assist_target = e
					best_angle = angle
		if assist_target:
			friction = 0.62
	var speed := look_speed*(0.52 if focus_held() else 1.0)
	player.rotation.y -= smooth_look.x*dt*speed*friction
	pitch = clampf(pitch+smooth_look.y*dt*speed*0.8*friction*(1 if invert_y else -1),-1.35,1.35)
	if assist_target and raw.length() > 0.06 and focus_held():
		var delta: Vector3 = assist_target.global_position+Vector3.UP*enemy_aim_height(assist_target)-camera.global_position
		var yaw := atan2(-delta.x,-delta.z)
		player.rotation.y = lerp_angle(player.rotation.y,yaw,minf(dt*1.1,0.04))

func enemy_aim_height(enemy: CharacterBody3D) -> float:
	if field_mode and enemy.kind==1: return .60
	return 1.55 if enemy.kind==3 else 1.25

func ui_action(action: String, value = 0) -> void:
	match action:
		"choose_map": selected_level = clampi(int(value),0,RAZ_MAP)
		"play","solo":
			if selected_level == RAZ_MAP:
				start_raz(0)
			elif selected_level == 1:
				if controller_active: get_tree().set_meta("field_pad",active_pad)
				get_tree().change_scene_to_file("res://night_field.tscn")
			else: begin_run()
		"quit": get_tree().quit()
		"multiplayer": state = "multiplayer"
		"split_field":
			menu_ui.rooms.set_active(false)
			get_tree().change_scene_to_file("res://split_field.tscn")
			return
		"reconnect_room":
			if is_shared_session(): call("reconnect_room")
		"host","join":
			hosting_raz = selected_level==RAZ_MAP and action=="host"
			if selected_level!=RAZ_MAP and action=="host": ui_start_friends(true)
			else: state = "join"
		"resume":
			if "joined" in self and not get("joined"): return
			pause_run()
		"settings","preferences":
			menu_ui.settings_page = "Video" if action=="preferences" else "Controls"
			open_settings()
		"layout":
			controls_from = "settings"
			state = "controls"
		"controls":
			controls_from = state
			state = "controls"
		"restart": restart_run()
		"level_select":
			get_tree().set_meta("ui_open_map_select",true)
			get_tree().set_meta("ui_selected_level",1 if field_mode else selected_level)
			return_to_menu()
		"back":
			match state:
				"settings": close_settings()
				"controls": state = controls_from
				"join","friends": state = "multiplayer"
				"map_select","multiplayer": state = "menu"
				"pause":
					if "joined" in self and not get("joined"): ui_action("level_select")
					else: pause_run()
				"dead","win": ui_action("level_select")
	sync_cursor()

func is_shared_session() -> bool:
	return "room_map" in self

func ui_start_shared_room(map: String, address: String) -> void:
	if map not in ["wards","field"]: return
	get_tree().set_meta("shared_room_options",{"map":map,"url":address})
	if controller_active: get_tree().set_meta("field_pad",active_pad)
	get_tree().change_scene_to_file("res://shared_room.tscn")

func ui_start_friends(host: bool, address := "") -> void:
	if OS.has_feature("web"): return
	menu_ui.rooms.set_active(false)
	get_tree().set_meta("friends_options",{"host":host,"url":address.strip_edges()})
	if controller_active: get_tree().set_meta("field_pad",active_pad)
	get_tree().change_scene_to_file("res://friends_field.tscn")

func start_raz(mode:int, address:="") -> void:
	menu_ui.rooms.set_active(false)
	if controller_active: get_tree().set_meta("field_pad",active_pad)
	get_tree().set_meta("raz_options",{"mode":mode,"ip":address})
	get_tree().change_scene_to_file("res://raz/razzle.tscn")

func confirm() -> void:
	if state == "menu":
		if selected_level == RAZ_MAP: start_raz(0)
		elif selected_level == 1:
			if controller_active: get_tree().set_meta("field_pad",active_pad)
			get_tree().change_scene_to_file("res://night_field.tscn")
		else: begin_run()
	elif state in ["win","dead"]:
		return_to_menu()
	elif state == "pause":
		pause_run()

func return_to_menu() -> void:
	if "joined" in self: get_tree().set_meta("ui_open_shared_rooms",true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://main.tscn")

func restart_run() -> void:
	if is_shared_session(): return
	if state=="dead" and field_mode and not level.checkpoint.is_empty():
		get_tree().set_meta("chapel_retry",level.checkpoint)
	get_tree().set_meta("restart_run",true)
	get_tree().reload_current_scene()

func pause_run() -> void:
	if state == "run":
		state = "pause"
		sync_cursor()
	elif state == "pause":
		state = "run"
		sync_cursor()
		capture_guard_until = Time.get_ticks_msec()+120

func stick(axis: int) -> float:
	var v := pad_axis(axis)
	return 0.0 if absf(v) < dead_zone else signf(v)*(absf(v)-dead_zone)/(1.0-dead_zone)


func move_input() -> Vector2:
	if capture: return Vector2.ZERO
	if touch_mode: return touch_controls.movement if is_instance_valid(touch_controls) else Vector2.ZERO
	if controller_active:
		return Vector2(stick(JOY_AXIS_LEFT_X),stick(JOY_AXIS_LEFT_Y)).limit_length()
	return Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).limit_length()

func jump() -> void:
	if state == "run" and player.is_on_floor():
		if crouched:
			if not set_crouch(false): return
		player.velocity.y = 7.5

func dash() -> void:
	if state != "run" or ability_cd > 0:
		return
	var v := move_input()
	if v.length() < 0.1:
		v = Vector2(0,-1)
	dash_dir = player.basis*Vector3(v.x,0,v.y)
	dash_time = 0.17
	dash_cd = 2.0
	ability_cd = 2.0
	ability_recharge = 2.0
	play_sound("door",-22,1.8)

func _physics_process(dt: float) -> void:
	debug_tick += 1
	if smoke_test:
		run_checks()
	if controller_active and not is_shared_session() and state in ["run","pause"] and pad_button(JOY_BUTTON_Y):
		restart_hold += dt
		if restart_hold >= 1.0:
			restart_run()
			return
	else:
		restart_hold = 0.0
	if state != "run":
		if bot_run and state == "win":
			print("BOT PASS: 66 infected defeated; all ten distinct wards and turning links physically traversed. Run time: ",format_time(elapsed))
			state = "menu"
			get_tree().quit()
		return
	if bot_run:
		update_bot(dt)
	elapsed += dt
	age += dt
	update_powers(dt)
	update_horror(dt)
	ads_blend = move_toward(ads_blend,1.0 if focus_held() and dash_time <= 0 and throw_time <= 0 else 0.0,dt*6.5)
	shot_cd = maxf(0,shot_cd-dt)
	dash_cd = maxf(0,dash_cd-dt)
	dash_time = maxf(0,dash_time-dt)
	hurt_flash = maxf(0,hurt_flash-dt*2)
	hit_confirm = maxf(0,hit_confirm-dt)
	scare_flash = maxf(0,scare_flash-dt*1.7)
	banner_time = maxf(0,banner_time-dt)
	pickup_flash = maxf(0,pickup_flash-dt)
	recoil = move_toward(recoil,0,dt*2.5)
	if not capture and not bot_run: update_controller(dt)
	var input := move_input()
	if bot_run:
		input = Vector2.ZERO
	var dir := player.basis*Vector3(input.x,0,input.y)
	var move_speed := 4.8 if crouched else lerpf(9.8,6.4,ads_blend)
	player.velocity.x = dir.x*move_speed
	player.velocity.z = dir.z*move_speed
	if bot_run:
		player.velocity.x = bot_direction.x*9.8
		player.velocity.z = bot_direction.z*9.8
	if dash_time > 0:
		player.velocity.x = dash_dir.x*25
		player.velocity.z = dash_dir.z*25
	player.velocity.y -= 24*dt
	player.move_and_slide()
	camera.rotation.x = pitch+recoil*lerpf(0.14,0.045,ads_blend)
	camera.rotation.z = -input.x*0.012*(1.0-ads_blend)
	var eye := 0.96 if crouched else 1.65
	var bob := sin(age*14)*0.025*input.length()*(1.0-ads_blend)*float(player.is_on_floor())
	camera.position.y = lerpf(camera.position.y,eye+bob,minf(1.0,dt*15))
	var aim_fov := Visuals.RifleOptic.AIM_FOV if weapon == 1 else (74. if weapon == 0 else 68.)
	camera.fov = lerpf(camera.fov,98 if dash_time > 0 else lerpf(88,aim_fov,ads_blend),dt*10)
	animate_weapon(dt,input)
	muzzle.light_energy = maxf(0,muzzle.light_energy-dt*90)
	if fire_held():
		shoot()
	advance_level(dt)
	for entry in room_lights:
		if entry.room == current_ward:
			var flicker := 0.78 if sin(age*19+entry.phase)*sin(age*7.2) > 0.72 else 1.0
			entry.light.light_energy = entry.base*flicker*(0.02 if blackout_time > 0 else 1.0)

func advance_level(dt: float) -> void:
	update_flashlight(dt)
	if field_mode: level.tick(dt)
	else: update_progress()
	update_pickups(dt)

func update_flashlight(dt: float) -> void:
	# The simplified touch layout manages the flashlight instead of a button.
	if touch_mode: set_flashlight(not field_mode or battery_charge > 0)
	if field_mode and health>0 and state=="run" and lamp.visible:
		battery_charge = maxf(0.,battery_charge-dt)
		if battery_charge<=0: set_flashlight(false)

func combat_target(_source: Vector3) -> CharacterBody3D:
	return player

func hurt_target(_target: CharacterBody3D,amount: float) -> void:
	hurt(amount)

func loaded_slot(selected: int, stock: Array) -> int:
	for offset in stock.size():
		var slot := (selected+offset)%stock.size()
		if stock[slot]>0: return slot
	return selected

func shoot() -> void:
	if shot_cd > 0 or state != "run":
		return
	if ammo[weapon] <= 0:
		var fallback := loaded_slot(weapon,ammo)
		if fallback!=weapon:
			weapon = fallback
			return
		shot_cd = 0.3
		banner = "EMPTY / COLLECT AMMO"
		banner_time = 1
		return
	ammo[weapon] -= 1
	if weapon==2:
		flame_pulse(true)
		weapon = loaded_slot(weapon,ammo)
		return
	shot_cd = 0.58 if weapon == 0 else 0.105
	recoil = 0.8 if weapon == 0 else 0.25
	muzzle.light_energy = 6
	eject_shell()
	vibrate(0.4,0.65 if weapon == 0 else 0.2,0.12 if weapon == 0 else 0.06)
	play_sound("shot" if weapon == 0 else "auto",-13 if weapon == 0 else -19)
	# Fixed pellet pattern keeps speedrun shots reproducible.
	var pattern := [Vector2.ZERO,Vector2(-0.025,0),Vector2(0.025,0),Vector2(0,0.022),Vector2(0,-0.022),Vector2(-0.018,0.016),Vector2(0.018,-0.016)] if weapon == 0 else [Vector2.ZERO]
	var contact: int = BulletContact.MISS
	for spread in pattern:
		var dir: Vector3 = (camera.global_basis*Vector3(spread.x,spread.y,-1)).normalized()
		var origin := camera.global_position
		var q := PhysicsRayQueryParameters3D.create(origin,origin+dir*65,11,[player.get_rid()])
		var hit := bullet_hit(q)
		if hit:
			contact = maxi(contact,apply_bullet_hit(hit,weapon))
			var spark := sphere(world,hit.position,Vector3.ONE*0.07,materials.red if hit.collider.has_method("damage") else materials.amber)
			var tween := create_tween()
			tween.tween_property(spark,"scale",Vector3.ZERO,0.13)
			tween.tween_callback(spark.queue_free)
	finish_bullet_shot(contact)
	weapon = loaded_slot(weapon,ammo)

func apply_bullet_hit(hit: Dictionary,slot: int) -> int:
	var target: Object = hit.get("collider")
	if target==null or not target.has_method("damage"): return BulletContact.MISS
	var headshot: bool = hit.get("headshot",false)
	var damage := 19 if slot==0 else 25
	target.damage(damage*HEADSHOT_MULTIPLIER if headshot else damage)
	return BulletContact.HEAD if headshot else BulletContact.BODY

func finish_bullet_shot(contact: int, remote_shooter := 0) -> void:
	if contact==BulletContact.HEAD: headshots += 1
	if not field_mode or contact==BulletContact.MISS: return
	if remote_shooter:
		play_bullet_impact.rpc_id(remote_shooter)
	else:
		play_bullet_impact()

@rpc("authority","call_remote","unreliable")
func play_bullet_impact() -> void:
	play_sound("bullet_impact",-19)

func bullet_hit(query: PhysicsRayQueryParameters3D) -> Dictionary:
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var origin := query.from
	var direction := origin.direction_to(query.to)
	var limit := origin.distance_to(hit.position if hit else query.to)
	var body: Object = hit.get("collider")
	var best := INF
	for enemy in enemies:
		if enemy.dead: continue
		var delta: Vector3 = enemy.global_position-origin
		var along := delta.dot(direction)
		if along < -3. or along > limit+3. or (delta-direction*along).length_squared()>9.: continue
		var view: Node3D = enemy.parts.get_meta("infected_visual")
		var rig: Skeleton3D = view.skeleton
		var bone: int = view.head_bone
		if bone<0: continue
		var pose := rig.global_transform*rig.get_bone_global_pose(bone)
		var center := pose.origin+pose.basis.y.normalized()*(.12 if enemy.kind==3 else .09)
		var radius := .19 if enemy.kind==3 else .145
		var to_head := center-origin
		var depth := to_head.dot(direction)
		var perpendicular := (to_head-direction*depth).length_squared()
		if perpendicular>radius*radius: continue
		var entry := depth-sqrt(maxf(0.,radius*radius-perpendicular))
		if entry<0 or entry>=best or entry>origin.distance_to(query.to): continue
		if entry>limit:
			if body!=enemy: continue
			# The movement capsule can enclose the face. Cover still stops the shot.
			var cover := PhysicsRayQueryParameters3D.create(origin,origin+direction*entry,1)
			if not get_world_3d().direct_space_state.intersect_ray(cover).is_empty(): continue
		best = entry
		hit = {"collider":enemy,"position":origin+direction*entry,"headshot":true}
	return hit

func flame_pulse(deal_damage: bool) -> void:
	shot_cd = Flamer.INTERVAL
	recoil = .08
	muzzle.light_energy = 4.0
	Flamer.fire(self,camera.global_position,-camera.global_basis.z,gun.to_global(Vector3(0,.065,-.94)),deal_damage)

func hurt(amount: float) -> void:
	if state != "run":
		return
	health -= amount
	hurt_flash = 0.8
	vibrate(0.6,0.8,0.22)
	play_sound("hit",-17)
	if health <= 0:
		health = 0
		state = "dead"
		sync_cursor()


func update_progress() -> void:
	var r: Dictionary = level.rooms[current_ward]
	if player.position.distance_to(r.scare) < 2.6 and not scares.has(current_ward):
		scares[current_ward] = true
		trigger_scare()
	if remaining() == 0 and gates[current_ward].position.y < 4.5:
		gates[current_ward].position.y = 5.2
		play_sound("door",-17)
		banner = "WARD CLEAR / FOLLOW EXIT MARKERS"
		banner_time = 2
	if player.position.distance_to(r.trigger) < 1.3 and remaining() == 0:
		splits.append(elapsed)
		if current_ward == 9:
			state = "win"
			sync_cursor()
			if best <= 0 or elapsed < best:
				best = elapsed
				if not smoke_test and not bot_run:
					var cfg := ConfigFile.new()
					cfg.set_value("run","best",best)
					cfg.save("user://records-v04.cfg")
		else:
			activate_ward(current_ward+1)

func update_pickups(dt: float) -> void:
	for j in range(pickups.size()-1,-1,-1):
		var p: Dictionary = pickups[j]
		if player.position.distance_to(p.node.position) < 1.4:
			if p.kind == "health" and health >= 100:
				continue
			if p.kind == "health":
				var received := minf(24,100-health)
				health = 10000.0 if bot_run else minf(100,health+24)
				pickup_message = "+%d HEALTH" % roundi(received)
			elif p.kind=="battery":
				if battery_charge>=BATTERY_SECONDS: continue
				battery_charge = minf(BATTERY_SECONDS,battery_charge+BATTERY_REFILL)
				pickup_message = "FLASHLIGHT BATTERY"
			elif p.kind=="flamethrower":
				if ammo.size()==2: ammo.append(0)
				ammo[2] += Flamer.FUEL
				weapon = 2
				pickup_message = "FLAMETHROWER   /   +%d FUEL" % Flamer.FUEL
			else:
				ammo[0] += 6
				ammo[1] += 25
				pickup_message = "+6 SHELLS   /   +25 ROUNDS"
			pickup_flash = 2.0
			play_sound("pickup",-23)
			p.node.queue_free()
			pickups.remove_at(j)

func play_sound(key: String, volume: float, rate: float = 1.0) -> void:
	if bot_run:
		return
	var p := AudioStreamPlayer.new()
	p.bus = "Effects"
	p.stream = sounds[key]
	p.volume_db = volume
	p.pitch_scale = rate
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null


func update_bot(dt: float) -> void:
	bot_wait += dt
	bot_direction = Vector3.ZERO
	if bot_wait > bot_report:
		bot_report += 20
		print("ROUTE: ",current_ward+1," remaining ",remaining()," at ",player.position)
	if bot_wait > 600:
		for e in enemies:
			if e.active and not e.dead: print("BLOCKED ENEMY: ",e.position," / ",level.world_to_cell(e.position))
		push_error("BOT FAIL: timeout in ward %d with %d enemies at %s" % [current_ward+1,remaining(),player.position])
		get_tree().quit(1)
		return
	if remaining() == 0:
		var target: Vector3 = level.rooms[current_ward].trigger
		bot_direction = level.direction_to(player.position,target)
		if bot_direction.length() > 0.01:
			player.rotation.y = atan2(-bot_direction.x,-bot_direction.z)
		camera.rotation = Vector3.ZERO
		pitch = 0
	else:
		var nearest: CharacterBody3D = null
		var dist := INF
		for e in enemies:
			if e.active and not e.dead:
				var d: float = player.position.distance_to(e.position)
				if d < dist:
					dist = d
					nearest = e
		if nearest:
			var target: Vector3 = nearest.global_position+Vector3(0,1.1 if nearest.kind != 3 else 1.8,0)
			var q := PhysicsRayQueryParameters3D.create(camera.global_position,target,1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				camera.look_at(target)
				pitch = camera.rotation.x
				shoot()
			else:
				bot_direction = level.direction_to(player.position,nearest.position)

func run_checks() -> void:
	if debug_tick == 10:
		assert(player.is_on_floor(),"Player must stand on collision floor")
		assert(remaining() == 3,"Admissions enemy count")
		# Face the first infected and exercise the real hitscan path.
		var target: CharacterBody3D = enemies[0]
		player.position = target.position+Vector3(0,0,3)
		camera.look_at(target.position+Vector3(0,1.3,0))
		var before: float = target.hp
		shoot()
		assert(target.hp < before,"Hitscan must damage infected")
		print("CHECK: floor collision and shotgun ray damage passed")
	if debug_tick == 20:
		var old := player.position
		dash()
		assert(dash_cd > 0 and dash_time > 0)
		health = 50
		spawn_pickup(player.position+Vector3(0,0.3,0),"health")
		update_pickups(0)
		assert(health > 50,"Health pickup")
		print("CHECK: dash and health pickup passed at ",old)
	if debug_tick == 30:
		state = "run"
		health = 100
		dash_time = 0
		for e in enemies:
			if e.ward == current_ward and not e.dead:
				e.damage(9999)
		update_progress()
		assert(gates[current_ward].position.y > 5,"Clear must open gate")
		player.position = level.rooms[current_ward].trigger
		update_progress()
		assert(current_ward == 1 and splits.size() == 1)
		print("CHECK: gate clearance and ward transition passed")
	if debug_tick == 40:
		for i in range(1,10):
			assert(current_ward == i)
			for e in enemies:
				if e.ward == i and not e.dead:
					e.damage(9999)
			player.position = level.rooms[i].trigger
			update_progress()
		assert(state == "win" and splits.size() == 10,"Ten-ward victory")
		print("CHECK: all ten ward transitions, final boss and win state passed")
		state = "run"
		health = 1
		hurt(2)
		assert(state == "dead")
		state = "run"
		pause_run()
		assert(state == "pause")
		pause_run()
		assert(state == "run")
		print("PASS: death, pause, resume. All gameplay smoke checks passed.")
		state = "menu"
		await get_tree().create_timer(1.2).timeout
		get_tree().quit()


func cylinder(parent: Node3D, pos: Vector3, radius: float, length: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 20
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	node.position = pos
	return node

func bevel_box(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material, bevel: float) -> MeshInstance3D:
	var half := dimensions*0.5
	var b := minf(bevel,minf(half.x,half.y)*0.8)
	var points := [Vector2(-half.x+b,-half.y),Vector2(half.x-b,-half.y),Vector2(half.x,-half.y+b),Vector2(half.x,half.y-b),Vector2(half.x-b,half.y),Vector2(-half.x+b,half.y),Vector2(-half.x,half.y-b),Vector2(-half.x,-half.y+b)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 8:
		var a: Vector2 = points[j]
		var c: Vector2 = points[(j+1)%8]
		triangle(st,Vector3(a.x,a.y,-half.z),Vector3(c.x,c.y,-half.z),Vector3(c.x,c.y,half.z))
		triangle(st,Vector3(a.x,a.y,-half.z),Vector3(c.x,c.y,half.z),Vector3(a.x,a.y,half.z))
		triangle(st,Vector3(0,0,-half.z),Vector3(c.x,c.y,-half.z),Vector3(a.x,a.y,-half.z))
		triangle(st,Vector3(0,0,half.z),Vector3(a.x,a.y,half.z),Vector3(c.x,c.y,half.z))
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = material
	parent.add_child(n)
	n.position = pos
	return n

func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for p in [a,b,c]:
		st.set_uv(Vector2(p.x,p.y))
		st.add_vertex(p)

func ring_mesh(parent: Node3D, pos: Vector3, rings: Array, material: Material, segments: int = 20, torn := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in range(rings.size()-1):
		var a: Vector4 = rings[j]
		var b: Vector4 = rings[j+1]
		for k in segments:
			var t := float(k)/segments*TAU
			var u := float(k+1)/segments*TAU
			var v1 := Vector3(cos(t)*a.y,a.x+(sin(t*7)*0.04 if torn and j == 0 else 0),sin(t)*a.z+a.w)
			var v2 := Vector3(cos(u)*a.y,a.x+(sin(u*7)*0.04 if torn and j == 0 else 0),sin(u)*a.z+a.w)
			var v3 := Vector3(cos(t)*b.y,b.x,sin(t)*b.z+b.w)
			var v4 := Vector3(cos(u)*b.y,b.x,sin(u)*b.z+b.w)
			triangle(st,v1,v3,v2)
			triangle(st,v2,v3,v4)
	st.index()
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material
	parent.add_child(node)
	node.position = pos
	return node

func add_stain(pos: Vector3, stain_size: float) -> void:
	var image := Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x-32,y-32).length()/32
			var alpha := clampf((0.8-d+0.14*sin(x*0.8)*cos(y*0.6))*5,0,1)
			image.set_pixel(x,y,Color(0.18,0.035,0.025,alpha*0.83))
	var decal := Decal.new()
	decal.texture_albedo = ImageTexture.create_from_image(image)
	decal.size = Vector3(stain_size,0.12,stain_size*1.35)
	decal.albedo_mix = 0.85
	decal.upper_fade = 0.1
	decal.lower_fade = 0.1
	world.add_child(decal)
	decal.position = pos
	decal.rotation.y = rng.randf()*TAU


func toggle_flashlight() -> void:
	set_flashlight(not lamp.visible)

func set_flashlight(enabled: bool) -> void:
	lamp.visible = enabled and (not field_mode or battery_charge>0)
	lamp_spill.visible = lamp.visible

func set_viewmodel_layer(node: Node) -> void:
	if node is GeometryInstance3D:
		node.layers = 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children(): set_viewmodel_layer(child)

func animate_weapon(dt: float, input: Vector2) -> void:
	if displayed_weapon != weapon:
		displayed_weapon = weapon
		weapon_change = 1.0
	weapon_change = maxf(0,weapon_change-dt*5.5)
	for i in gun_models.size():
		gun_models[i].visible = i == weapon
		if i==2: continue
		var pump: Node3D = gun_models[i].get_meta("pump") if gun_models[i].has_meta("pump") else null
		if pump:
			var cycle := clampf((0.58-shot_cd-0.06)/0.36,0,1)
			pump.position.z = sin(cycle*PI)*0.13
		var bolt: Node3D = gun_models[i].get_meta("bolt",null)
		if bolt: bolt.position.z = recoil*0.065
		var flash: Node3D = gun_models[i].get_meta("flash",null)
		if flash:
			flash.visible = muzzle.light_energy > 2.0
			flash.rotation.z = age*37
	var hip := Vector3(0.24+sin(age*7)*0.006*input.length(),-0.27+sin(age*14)*0.005*input.length(),-0.48)
	var sight := Vector3(0,-0.143*0.72 if weapon == 0 else -0.217*0.72,-0.42)
	if weapon == 1: sight = Visuals.RifleOptic.AIM_POSITION
	gun.position = hip.lerp(sight,ads_blend)+Vector3(0,-weapon_change*0.20-throw_time*0.3,recoil*lerpf(0.095,0.025,ads_blend))
	gun.rotation = Vector3(recoil*lerpf(0.12,0.025,ads_blend)-weapon_change*0.15,0,-input.x*0.012*(1.0-ads_blend))

func eject_shell() -> void:
	if smoke_test or bot_run: return
	var shell := RigidBody3D.new()
	world.add_child(shell)
	shell.mass = 0.02
	shell.collision_layer = 0
	shell.collision_mask = 1
	shell.position = gun.global_position+camera.global_basis.x*0.10
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.025
	col.shape = shape
	shell.add_child(col)
	var casing := cylinder(shell,Vector3.ZERO,0.018,0.085,materials.brass if weapon == 1 else materials.red)
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cylinder(shell,Vector3(0,-0.043,0),0.020,0.012,materials.brass)
	shell.linear_velocity = camera.global_basis.x*2.0+Vector3.UP*1.4-camera.global_basis.z*0.3
	shell.angular_velocity = Vector3(8,11,6)
	var timer := get_tree().create_timer(2)
	timer.timeout.connect(shell.queue_free)


func toggle_crouch() -> void:
	if state == "run": set_crouch(not crouched)

func set_crouch(value: bool) -> bool:
	if value == crouched: return true
	if not value:
		var probe := CapsuleShape3D.new()
		probe.radius = 0.30
		probe.height = 1.72
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform = Transform3D(Basis.IDENTITY,player.global_position+Vector3(0,0.94,0))
		query.collision_mask = 1
		query.exclude = [player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return false
	crouched = value
	player_collider.shape.height = 1.1 if crouched else 1.8
	player_collider.position.y = 0.55 if crouched else 0.9
	return true

func cycle_ability() -> void:
	if state != "run": return
	ability_index = (ability_index+1)%ability_names.size()
	banner = "ABILITY / "+ability_names[ability_index]
	banner_time = 1.2

func cycle_grenade() -> void:
	if state != "run": return
	grenade_index = (grenade_index+1)%grenade_names.size()
	banner = "GRENADE / "+grenade_names[grenade_index]
	banner_time = 1.2

func execute_ability() -> void:
	if state != "run" or ability_cd > 0: return
	match ability_index:
		0:
			dash()
			return
		1:
			blast_area(player.position+Vector3.UP,5.0,30,2.0)
			radial_effect(player.position+Vector3(0,0.4,0),5.0,materials.cyan)
			ability_recharge = 8.0
			play_sound("blast",-23,1.8)
		2:
			if health >= 100: return
			health = minf(100,health+30)
			ability_recharge = 12.0
			radial_effect(player.position+Vector3(0,0.2,0),1.0,materials.cyan)
			play_sound("pickup",-18)
	ability_cd = ability_recharge
	dash_cd = ability_cd
	vibrate(0.2,0.4,0.15)

func throw_grenade() -> RigidBody3D:
	if state != "run" or grenade_cd > 0: return null
	var grenade := launch_grenade(camera.global_position,camera.global_basis,grenade_index)
	grenade_recharge = [6.0,7.0,8.0][grenade_index]
	grenade_cd = grenade_recharge
	throw_time = 0.28
	vibrate(0.18,0.25,0.12)
	play_sound("door",-27,1.9)
	return grenade

func launch_grenade(origin: Vector3,aim: Basis,kind: int) -> RigidBody3D:
	var grenade := RigidBody3D.new()
	grenade.set_script(Grenade)
	grenade.game = self
	grenade.kind = kind
	var start := origin-aim.z*0.6+aim.x*0.14-Vector3.UP*0.08
	var query := PhysicsRayQueryParameters3D.create(origin,start,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit: start = hit.position+hit.normal*0.16
	world.add_child(grenade)
	grenade.global_position = start
	grenade.linear_velocity = -aim.z*12.0+Vector3.UP*2.7
	grenade.angular_velocity = Vector3(8,5,3)
	return grenade

func detonate_grenade(pos: Vector3, kind: int) -> void:
	play_spatial("blast",pos,-10)
	match kind:
		0:
			blast_area(pos,5.2,150,0)
			frag_effect(pos)
		1:
			blast_area(pos,5.5,55,3.5)
			radial_effect(pos,5.5,materials.cyan)
		2:
			blast_area(pos,3.3,35,0)
			var root := Node3D.new()
			world.add_child(root)
			root.position = pos
			for i in 7:
				var a := i*TAU/7
				sphere(root,Vector3(cos(a)*1.2,0.15,sin(a)*1.2),Vector3(0.28,0.65,0.28),materials.amber)
			burn_zones.append({"pos":pos,"time":5.0,"tick":0.0,"node":root})
			radial_effect(pos,3.3,materials.red)

func blast_area(pos: Vector3, radius: float, damage_value: float, stun: float) -> void:
	for e in enemies:
		if e.dead or not e.active: continue
		var target: Vector3 = e.global_position+Vector3(0,1.0,0)
		if target.distance_to(pos) > radius: continue
		var query := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.12,target,1)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): continue
		e.damage(damage_value)
		if not e.dead: e.stun_time = maxf(e.stun_time,stun)

func frag_effect(pos: Vector3) -> void:
	FragVisual.spawn(self,pos)

func radial_effect(pos: Vector3, radius: float, material: Material) -> void:
	var root := Node3D.new()
	world.add_child(root)
	root.position = pos
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.90
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 8
	ring.mesh = mesh
	ring.material_override = material
	root.add_child(ring)
	root.scale = Vector3.ONE*0.2
	var light := OmniLight3D.new()
	light.light_color = Color("ffbd7f") if material != materials.cyan else Color("7bd4dd")
	light.light_energy = 4
	light.omni_range = radius*1.5
	root.add_child(light)
	var tween := create_tween()
	tween.tween_property(root,"scale",Vector3(radius,0.3,radius),0.24)
	tween.parallel().tween_property(light,"light_energy",0.0,0.32)
	tween.tween_callback(root.queue_free)

func update_powers(dt: float) -> void:
	ability_cd = maxf(0,ability_cd-dt)
	grenade_cd = maxf(0,grenade_cd-dt)
	throw_time = maxf(0,throw_time-dt)
	for i in range(burn_zones.size()-1,-1,-1):
		var zone: Dictionary = burn_zones[i]
		zone.time -= dt
		zone.tick -= dt
		if zone.tick <= 0:
			blast_area(zone.pos,3.3,4.5,0)
			zone.tick += 0.25
		zone.node.scale.y = 0.75+sin(age*21)*0.15
		if zone.time <= 0:
			zone.node.queue_free()
			burn_zones.remove_at(i)

func ability_charge() -> float:
	return clampf(1.0-ability_cd/maxf(0.01,ability_recharge),0,1)

func grenade_charge() -> float:
	return clampf(1.0-grenade_cd/maxf(0.01,grenade_recharge),0,1)

func play_spatial(key: String, pos: Vector3, volume: float) -> void:
	if bot_run: return
	var sound := AudioStreamPlayer3D.new()
	sound.bus = "Effects"
	sound.stream = sounds[key]
	sound.volume_db = volume
	sound.max_distance = 20
	sound.unit_size = 2.5
	world.add_child(sound)
	sound.global_position = pos
	sound.finished.connect(sound.queue_free)
	sound.play()

func trigger_scare() -> void:
	blackout_time = 1.1
	scare_flash = 0.35
	var behind := player.position+camera.global_basis.z*1.8+Vector3.UP
	play_spatial("slam",behind,-8)
	if current_ward%2 == 0:
		var origin := camera.global_position
		var end := origin-camera.global_basis.z*2.1+camera.global_basis.x*0.7
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,end,1))
		if hit: end = hit.position+hit.normal*0.45
		var apparition := Node3D.new()
		world.add_child(apparition)
		apparition.position = Vector3(end.x,player.position.y,end.z)
		apparition.rotation.y = player.rotation.y+PI
		Visuals.infected(self,apparition,1)
		var tween := create_tween()
		tween.tween_property(apparition,"scale",Vector3.ZERO,0.08).set_delay(0.20)
		tween.tween_callback(apparition.queue_free)
	else:
		banner = "N-LINK / MOVEMENT BEHIND YOU"
		banner_time = 1.0

func update_horror(dt: float) -> void:
	ward_age += dt
	blackout_time = maxf(0,blackout_time-dt)
	lamp.light_energy = 1.0 if blackout_time > 0.82 and sin(age*79) > 0 else 9.0
	if ward_age > 7.0 and not breath_played:
		breath_played = true
		play_spatial("breath",player.position+camera.global_basis.z*2.2+Vector3.UP,-16)

func pad_axis(axis: int) -> float:
	return Input.get_joy_axis(active_pad,axis) if gamepads.accepts(active_pad) else 0.0

func pad_button(button: int) -> bool:
	return Input.is_joy_button_pressed(active_pad,button) if gamepads.accepts(active_pad) else false
