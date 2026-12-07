extends SceneTree

# Run against an actual local server; BLACKWARD_UI_MAP selects wards or field.
var game: Node3D
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func wait_for(predicate: Callable, seconds := 10.0) -> void:
	var until := Time.get_ticks_msec()+int(seconds*1000)
	while not predicate.call() and Time.get_ticks_msec()<until:
		await process_frame
	assert(predicate.call(),"Timed out waiting for room UI state")

func capture(name: String) -> void:
	game.menu_ui.refresh()
	await process_frame
	await process_frame
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")==OK)

func run() -> void:
	create_timer(45).timeout.connect(func(): push_error("Shared UI test timeout"); quit(1))
	var map := OS.get_environment("BLACKWARD_UI_MAP")
	if map.is_empty(): map = "wards"
	assert(map in ["wards","field"])
	capture_dir = OS.get_environment("BLACKWARD_UI_CAPTURE_DIR")
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	game.ui_action("multiplayer")
	game.menu_ui.refresh()
	await wait_for(func(): return game.menu_ui.rooms.info(map).get("online",false))
	var status: Dictionary = game.menu_ui.rooms.info(map)
	assert(status.players>=0 and status.players<=3 and status.capacity==3)
	await capture("shared-rooms-live-"+map)
	# Unit guard: the live room status handler must refuse a full-room click.
	var saved := status.duplicate()
	game.menu_ui.rooms.statuses[map] = {"online":true,"players":3,"capacity":3,"phase":"full"}
	game.menu_ui.activate_room(map)
	assert(current_scene==game and game.state=="multiplayer")
	game.menu_ui.rooms.statuses[map] = saved
	game.menu_ui.activate_room(map)
	await scene_changed
	game = current_scene
	await wait_for(func(): return game.joined)
	assert(game.is_shared_session() and game.field_mode==(map=="field"))
	assert(game.state=="run" and game.room_roster().size()>=1)
	await create_timer(.5).timeout
	await capture("shared-gameplay-"+map)
	game.pause_run()
	await capture("shared-personal-menu-"+map)
	var actions: Array = []
	for item in game.menu_ui.items: actions.append(item.get_meta("action",""))
	assert(actions==["resume","controls","preferences","level_select"])
	assert(not game.menu_ui.can_restart() and not "restart" in str(game.controls().more).to_lower())
	var generation: int = game.generation
	game.restart_run()
	await process_frame
	assert(current_scene==game and game.generation==generation,"Personal menu cannot restart the room")
	game.ui_action("level_select")
	await scene_changed
	game = current_scene
	assert(game.state=="multiplayer","Leaving returns directly to the shared room selector")
	game.menu_ui.refresh()
	assert(game.menu_ui.rooms.active)
	game.ui_action("back")
	game.menu_ui.refresh()
	assert(not game.menu_ui.rooms.active)
	current_scene.queue_free()
	await process_frame
	await create_timer(.25).timeout
	print("SHARED UI PASS ",map,": real room count, full click guard, direct join, personal pause, no restart controls, leave-to-selector, probe cleanup.")
	quit()
