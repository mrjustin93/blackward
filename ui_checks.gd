extends SceneTree

var game: Node3D
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func capture(name: String) -> void:
	game.menu_ui.refresh()
	await process_frame
	await process_frame
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(capture_dir+"/"+name+".png") == OK)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)
	await process_frame

func click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = true
	root.push_input(event,true)
	await process_frame
	event.pressed = false
	root.push_input(event,true)
	await process_frame

func freeze_game() -> void:
	game = current_scene
	game.smoke_test = true
	game.controller_active = false
	game.set_physics_process(false)

func check_main_menu() -> void:
	assert(game.state == "menu")
	var actions: Array = []
	for item in game.menu_ui.items: actions.append(item.get_meta("action",""))
	assert(actions == ["play","multiplayer","controls","preferences","quit"])
	assert(game.menu_ui.tabs.size() == 3,"All three maps remain selectable on the main screen")
	var text := "\n".join(game.menu_ui.visible_strings)
	for forbidden in ["SELECT MAP","CHOOSE A MAP","Restore power.","Some things should","BLACKWARD","NEURAL QUARANTINE","SOLO","CO-OP","HOST","JOIN","players","BACK"]:
		assert(not forbidden in text,"Unexpected main menu detail: "+forbidden)

func run() -> void:
	capture_dir = OS.get_environment("BLACKWARD_UI_CAPTURE_DIR")
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	root.size = Vector2i(1280,720)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	freeze_game()
	await capture("main-wards")
	check_main_menu()
	await key(KEY_LEFT)
	assert(game.selected_level==2)
	await capture("main-raz")
	await key(KEY_RIGHT)
	assert(game.selected_level==0)
	game.menu_ui.activate("multiplayer")
	await capture("shared-rooms-checking")
	assert(game.state=="multiplayer" and game.menu_ui.room_buttons.size()==2)
	assert(game.menu_ui.rooms.active,"Only the room selector starts status probes")
	await key(KEY_RIGHT)
	assert(game.menu_ui.focus_index==1)
	if not OS.has_feature("web"):
		await key(KEY_DOWN)
		await key(KEY_RIGHT)
		assert(game.menu_ui.items[game.menu_ui.focus_index].get_meta("action")=="split_field")
		await key(KEY_RIGHT)
		assert(game.menu_ui.items[game.menu_ui.focus_index].get_meta("action")=="host")
		await key(KEY_RIGHT)
		await key(KEY_ENTER)
		assert(game.state=="join" and game.menu_ui.items.size()==3)
		assert(game.menu_ui.url.text=="wss://blackward.saganweb.com/team")
		await capture("join-field-host")
		await key(KEY_ESCAPE)
		assert(game.state=="multiplayer" and game.menu_ui.items[game.menu_ui.focus_index].get_meta("action")=="join")
	await key(KEY_ESCAPE)
	assert(game.state=="menu" and not game.menu_ui.rooms.active)
	game.menu_ui.activate("preferences")
	assert(game.menu_ui.settings_page=="Video" and is_instance_valid(game.menu_ui.calibration))
	var old_brightness: int = game.preferences.brightness
	game.menu_ui.adjust_setting(0,1)
	assert(is_equal_approx(game.camera.attributes.exposure_multiplier,game.preferences.brightness/100.0))
	assert(game.menu_ui.calibration.camera.attributes.exposure_multiplier==game.camera.attributes.exposure_multiplier)
	game.menu_ui.set_slider(old_brightness,0)
	await capture("video-settings")
	game.menu_ui.switch_page("Audio")
	var old_music: int = game.preferences.volumes[1]
	game.menu_ui.set_slider(0,1)
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	game.menu_ui.set_slider(old_music,1)
	game.ui_action("back")
	await capture("main-restored")
	await key(KEY_RIGHT)
	assert(game.selected_level == 1 and game.state == "menu","Changing the map must not start it")
	await capture("main-field")
	check_main_menu()
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	assert(game.state == "controls" and game.controls_from == "menu")
	await capture("keyboard-controls")
	await key(KEY_ENTER)
	assert(game.state == "settings","Controller settings must be reachable through Controls")
	var before: float = game.look_speed
	await key(KEY_RIGHT)
	assert(game.look_speed > before)
	await capture("controller-settings")
	await key(KEY_ESCAPE)
	assert(game.state == "controls","Settings returns to Controls")
	await key(KEY_ESCAPE)
	assert(game.state == "menu" and game.selected_level == 1 and game.menu_ui.focus_index == 2,"Controls returns to the same map and action focus")
	await key(KEY_ESCAPE)
	assert(game.state == "menu","Escape on the root menu must not start or exit the game")
	await key(KEY_LEFT)
	await key(KEY_UP)
	await key(KEY_UP)
	await key(KEY_ENTER)
	assert(game.state == "run" and not game.field_mode,"Play starts The Wards directly")
	await key(KEY_ESCAPE)
	assert(game.state == "pause")
	await capture("wards-pause")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	assert(game.state == "controls" and game.controls_from == "pause")
	await key(KEY_ESCAPE)
	assert(game.state == "pause" and game.menu_ui.focus_index == 1)
	await key(KEY_ESCAPE)
	assert(game.state == "run")
	game.state = "dead"
	await capture("wards-death")
	game.ui_action("level_select")
	await scene_changed
	freeze_game()
	assert(game.state == "menu" and game.selected_level == 0)
	root.size = Vector2i(1720,720)
	await capture("main-menu-ultrawide")
	# Real viewport pointer events must hit the translated controls, not drawn text.
	await click(Vector2(535,239))
	assert(game.state == "menu" and game.selected_level == 1,"Ultrawide map tab hit region must align")
	await click(Vector2(360,476))
	assert(game.state == "controls","Ultrawide Controls hit region must align")
	await key(KEY_ESCAPE)
	assert(game.selected_level == 1)
	root.size = Vector2i(1920,1080)
	await capture("main-menu-1080")
	await click(Vector2(220,357))
	assert(game.selected_level == 0,"1080p map tab hit region must scale")
	root.size = Vector2i(1280,720)
	await process_frame
	await key(KEY_RIGHT)
	await key(KEY_UP)
	await key(KEY_UP)
	# Launch The Field through the same real main-menu action.
	var enter := InputEventKey.new()
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	game._input(enter)
	await scene_changed
	freeze_game()
	assert(game.field_mode and game.state == "run")
	game.state = "pause"
	await capture("field-pause")
	game.menu_ui.activate("preferences")
	assert(game.settings_from=="pause" and game.menu_ui.calibration==null)
	var original_cap: int = game.preferences.cap
	var original_resolution: int = game.preferences.resolution
	game.menu_ui.adjust_setting(4,1)
	var changed_resolution: int = game.preferences.resolution
	assert(changed_resolution!=original_resolution)
	var original_fx: int = game.preferences.volumes[2]
	game.menu_ui.adjust_setting(3,1)
	var changed_cap: int = game.preferences.cap
	assert(Engine.max_fps==changed_cap and changed_cap!=original_cap)
	game.menu_ui.switch_page("Audio")
	game.menu_ui.set_slider(35,2)
	assert(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")),linear_to_db(.35)))
	game.menu_ui.activate("back")
	var reloaded := preload("res://player_settings.gd").new()
	reloaded.load_preferences()
	assert(reloaded.volumes[2]==35 and reloaded.cap==changed_cap and game.state=="pause")
	assert(reloaded.resolution==changed_resolution)
	game.preferences.resolution = original_resolution
	game.preferences.volumes[2] = original_fx
	game.preferences.cap = original_cap
	game.preferences.apply_volume(2)
	game.preferences.apply_display()
	game.preferences.save()
	game.state = "dead"
	await capture("field-death")
	game.state = "controls"
	game.controller_active = true
	await capture("controller-controls")
	game.ui_action("level_select")
	await scene_changed
	freeze_game()
	await capture("returned-field-menu")
	check_main_menu()
	assert(game.selected_level == 1,"Returning from The Field keeps its map selection")
	print("MENU CHECK PASS: direct solo launches, shared-room selector and probe lifecycle, controls/settings/back focus, both pause/results, pointer scaling at 720p/1080p/ultrawide, and return-to-map selection.")
	current_scene.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()

