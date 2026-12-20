extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _initialize() -> void:
	call_deferred("run")

func button(screen: Control, key: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.device = screen.game.second_pad
	e.button_index = key
	e.pressed = true
	screen._input(e)

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var menu = current_scene
	menu.ui_action("controls")
	menu.menu_ui.refresh()
	check(not menu.menu_ui.show_keyboard_layout,"Controller diagram available without a pad")
	menu.menu_ui.activate("switch_layout")
	check(menu.menu_ui.show_keyboard_layout,"Keyboard layout remains accessible")
	menu.ui_action("back")
	menu.ui_action("multiplayer")
	menu.menu_ui.refresh()
	var actions: Array = menu.menu_ui.items.filter(func(item): return item.get_meta("action","")=="split_field")
	check(actions.size()==1,"Local Field entry in multiplayer menu")
	if actions.is_empty(): quit(1); return
	actions[0].pressed.emit()
	await scene_changed
	var screen = current_scene
	var game = screen.game
	var member: Dictionary = game.teammates[2]
	check(screen.views[0].find_world_3d()==screen.views[1].find_world_3d(),"Players share one physics world")
	check(game.wire==null and game.hosting and game.joined,"Local session starts offline")
	check(screen.views[0].get_camera_3d()==game.camera and screen.views[1].get_camera_3d()==screen.second_camera,"Independent cameras")
	check(not screen.second_camera.get_cull_mask_value(4) and not game.camera.get_cull_mask_value(3),"First-person bodies culled independently")
	member.slow = true
	screen._process(.2)
	check(screen.second_optic.visible and not game.rifle_optic.visible,"Player two can aim the rifle sight independently")
	check(screen.second_camera.environment==null and game.camera.environment==null,"Night vision leaves both cameras on normal scene lighting")
	check(screen.second_optic.material.get_shader_parameter("night_vision"),"Only the aiming player's lens intensifies the night scene")
	var first_lamp: bool = game.lamp.visible
	member.light = false
	screen._process(.016)
	check(not screen.second_optic.material.get_shader_parameter("flashlight_on") and game.lamp.visible==first_lamp,"The second lens uses its own flashlight")
	member.light = true
	screen._process(.016)
	check(screen.second_optic.material.get_shader_parameter("flashlight_on"),"The second lens lowers gain with the beam on")
	var hare = game.level.hares.residents[1]
	var hare_pose: Transform3D = hare.body.global_transform
	var lens_center: Vector2 = (screen.second_optic.corners[0] + screen.second_optic.corners[2]) * .5
	var in_lens: Vector3 = screen.second_camera.project_position(lens_center, 7.)
	hare.body.global_position = in_lens - hare.body.global_basis.y * .30
	screen.second_optic._physics_process(1.)
	check(hare.body.scope_views == 2 and not hare.body.heat_surfaces.is_empty(),"Player two can spot a bunny at its live 3D position")
	hare.body.global_position += screen.second_camera.global_basis.x * 6.
	screen.second_optic._physics_process(1.)
	check(hare.body.scope_views == 0,"A bunny loses its highlight when it leaves the sight")
	hare.body.global_transform = hare_pose
	var rig: Node3D = game.enemies[0].parts.get_meta("infected_visual")
	rig.set_scope_highlight(1,true)
	rig.set_scope_highlight(2,true)
	var surface: Dictionary = rig.heat_surfaces[0]
	rig.set_scope_highlight(1,false)
	check(surface.mesh.get_surface_override_material(surface.surface)==surface.warm,"Player two retains the silhouette when player one lowers the rifle")
	rig.set_scope_highlight(2,false)
	check(surface.mesh.get_surface_override_material(surface.surface)==surface.original,"The original material returns when both scopes disengage")
	check(screen.second_optic.polygon.size()==4 and screen.second_camera.fov==screen.second_optic.AIM_FOV,"Second viewport uses the rifle zoom and aperture")
	game.preferences.field_daylight = true
	screen._process(.016)
	check(not screen.second_optic.material.get_shader_parameter("night_vision"),"Daylight uses a clear sight")
	check(screen.second_camera.environment==null,"Daylight uses the Field's regular lighting")
	game.preferences.field_daylight = false
	member.slow = false
	screen._process(.2)
	check(not screen.second_optic.visible,"Releasing aim restores the second viewport")
	game.second_pad = 22 # Inject controller button events without depending on physical devices.
	var host_lit: bool = game.lamp.visible
	button(screen,JOY_BUTTON_X)
	check(not member.light and game.lamp.visible==host_lit and not game.controller_active,"Independent input and flashlights")
	button(screen,JOY_BUTTON_DPAD_UP)
	check(member.weapon==0 and game.weapon==1,"Independent inventory")
	var rounds: int = member.ammo[0]
	game.teammate_shot(member)
	check(member.ammo[0]==rounds-1 and game.ammo[0]==40,"Player two can fire")
	game.shoot()
	check(game.ammo[1]==179,"Player one can fire")
	button(screen,JOY_BUTTON_START)
	await process_frame
	check(game.state=="pause","Either player can pause")
	screen.layout()
	check(not screen.panes[1].visible,"Pause menu uses full window")
	button(screen,JOY_BUTTON_START)
	check(game.state=="run","Second controller can resume")
	member.body.position = game.player.position+Vector3.RIGHT
	member.hp=0
	game.update_revives(2.1)
	check(member.hp==40,"Shared-world revive")
	var zombie = game.enemies[0].parts.get_meta("infected_visual")
	for group in [game.enemies,game.level.reserve[0],game.level.reserve[1]]:
		var styles := {}
		for enemy in group:
			var visual = enemy.parts.get_meta("infected_visual")
			styles[enemy.student_style] = true
			check(visual.model.scene_file_path==visual.STUDENT_MODELS[enemy.student_style],"Selected student model is actually rendered")
			check(visual.asset_name=="student" and visual.head_bone>=0 and visual.gaze_bone>=0,"Field students have working head and neck bones")
			check(visual.animator.has_animation("field/Crawl")==(enemy.kind==1),"Only crawlers use the crawling pose")
		check(styles.size()==mini(group.size(),zombie.STUDENT_MODELS.size()),"Each group uses as many distinct student appearances as it can hold")
	for name in ["Idle","Walk","Attack","Hit","Death"]:
		check(zombie.animator.has_animation(name),"Student animation "+name)
	member.body.position=game.level.BREAKER
	button(screen,JOY_BUTTON_A)
	check(game.level.powered,"Player two can operate church breaker")
	game.restart_run()
	check(game.teammates.size()==1 and game.teammates[2].hp==100 and not game.level.powered,"Local restart rebuilds both avatars")
	game.return_to_menu()
	await scene_changed
	check(current_scene.state=="multiplayer","Exit returns to multiplayer")
	print("SPLIT FIELD CHECKS / ",failures," failures")
	current_scene.queue_free()
	await process_frame
	await create_timer(.35).timeout
	quit(1 if failures else 0)
