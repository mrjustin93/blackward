extends SceneTree
## Real GUI hit tests at phone viewport sizes, without constructing a 3D level.
const Menu := preload("res://menu_ui.gd")
const Hud := preload("res://hud.gd")

class TestGame extends Node3D:
	var state := "menu"
	var touch_mode := true
	var touch_sensitivity := 1.0
	var controller_active := false
	var selected_level := 0
	var field_mode := false
	var settings_from := "menu"
	var controls_from := "menu"
	var preferences := preload("res://player_settings.gd").new()
	var camera := Camera3D.new()
	var level: Node3D
	var player := CharacterBody3D.new()
	var lamp := SpotLight3D.new()
	var health := 82.0
	var weapon := 1
	var ammo := [40,126]
	var current_ward := 0
	var names := ["ADMISSIONS"]
	var elapsed := 83.0
	var kills := 7
	var headshots := 3
	var splits: Array = []
	var best := 0.0
	var crouched := false
	var pickup_flash := 0.0
	var pickup_message := ""
	var hurt_flash := 0.0
	var scare_flash := 0.0
	var ads_blend := 0.0
	var hit_confirm := 0.0
	func _ready() -> void:
		camera.attributes = CameraAttributesPractical.new()
		add_child(camera)
		add_child(player)
		add_child(lamp)
	func ui_action(action: String,value = 0) -> void:
		match action:
			"choose_map": selected_level = int(value)
			"play","resume","restart": state = "run"
			"level_select": state = "menu"
			"controls":
				controls_from = state
				state = "controls"
			"settings","preferences":
				settings_from = state
				state = "settings"
			"layout":
				controls_from = "settings"
				state = "controls"
			"back": state = settings_from if state=="settings" else controls_from
	func update_web_resolution() -> void: pass
	func remaining() -> int: return 4
	func exit_hint() -> String: return "EXIT AHEAD"
	func format_time(_value: float) -> String: return "01:23.00"

var game: TestGame
var menu: Control
var hud: Control
var captures := ""

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	await process_frame
	await process_frame

func tap(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event,true)
	await frame()
	event.pressed = false
	root.push_input(event,true)
	await frame()

func action(name: String) -> Button:
	for child in menu.surface.get_children():
		if child is Button and child.get_meta("action","")==name: return child
	return null

func assert_targets() -> void:
	var viewport := Rect2(Vector2.ZERO,Vector2(root.size))
	var buttons: Array[Control] = []
	for child in menu.surface.get_children():
		if child is Button:
			var area: Rect2 = child.get_global_rect()
			assert(area.size.x>=44 and area.size.y>=44,"Mobile target must be at least 44 pixels")
			assert(viewport.encloses(area),"Mobile target must stay in the viewport")
			for other in buttons:
				assert(not area.intersects(other.get_global_rect()),"Mobile targets cannot overlap")
			buttons.append(child)

func capture(label: String) -> void:
	await frame()
	if captures.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(captures+"/"+label+".png")==OK)

func run() -> void:
	captures = OS.get_environment("BLACKWARD_MOBILE_UI_CAPTURE_DIR")
	if not captures.is_empty(): DirAccess.make_dir_recursive_absolute(captures)
	game = TestGame.new()
	root.add_child(game)
	var layer := CanvasLayer.new()
	game.add_child(layer)
	hud = Hud.new()
	hud.game = game
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu = Menu.new()
	layer.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.setup(game)
	for extent in [Vector2i(844,390),Vector2i(667,375)]:
		root.size = extent
		game.state = "menu"
		await frame()
		assert_targets()
		await capture("main-"+str(extent.x))
		await tap(menu.tabs[1])
		assert(game.selected_level==1)
		await tap(action("controls"))
		assert(game.state=="controls")
		assert_targets()
		await capture("controls-"+str(extent.x))
		await tap(action("back"))
		await tap(action("preferences"))
		assert(game.state=="settings")
		menu.switch_page("Video")
		await frame()
		assert_targets()
		await capture("video-"+str(extent.x))
		menu.switch_page("Audio")
		await frame()
		assert_targets()
		menu.switch_page("Controls")
		await frame()
		assert_targets()
		var before: float = game.touch_sensitivity
		await tap(menu.mobile_setting_buttons[0])
		assert(game.touch_sensitivity>before,"Touch sensitivity must change through the actual button")
		await tap(action("back"))
		await tap(action("play"))
		assert(game.state=="run")
		await capture("hud-"+str(extent.x))
		game.state = "pause"
		await frame()
		assert_targets()
		await capture("pause-"+str(extent.x))
		await tap(action("resume"))
		assert(game.state=="run")
		game.state = "dead"
		await frame()
		assert_targets()
		await tap(action("restart"))
		assert(game.state=="run")
	print("MOBILE UI PASS: 844x390 and 667x375 targets, pointer map/play/help/settings/back/retry, sensitivity, and resize layout")
	quit()
