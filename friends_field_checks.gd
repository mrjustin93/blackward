extends SceneTree
const Friends := preload("res://friends_field.gd")
## Launch one copy with --host-friends and two without for a real three-process test.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var menu = current_scene.menu_ui
	menu.activate("multiplayer")
	var host := "--host-friends" in OS.get_cmdline_user_args()
	for button in menu.items:
		if button.get_meta("action","")==("host" if host else "join"):
			button.pressed.emit()
			break
	if not host:
		assert(current_scene.state=="join" and menu.items.size()==3)
		var endpoint := OS.get_environment("BLACKWARD_TEAM_URL").strip_edges()
		if endpoint.is_empty():
			var port := OS.get_environment("BLACKWARD_TEAM_PORT").strip_edges()
			endpoint = "ws://127.0.0.1:"+(str(Friends.DEFAULT_PORT) if port.is_empty() else port)
		menu.url.text = endpoint
		menu.url.text_submitted.emit(menu.url.text)
	await scene_changed
	var g = current_scene
	var until := Time.get_ticks_msec()+45000
	if g.hosting:
		while g.teammates.size()<2 and Time.get_ticks_msec()<until: await physics_frame
		if g.teammates.size()!=2:
			printerr("FAIL: two guests did not join")
			quit(1)
			return
		var first: Dictionary = g.teammates.values()[0]
		var origin: Vector3 = first.body.position
		while first.body.position.distance_to(origin)<1.1 and Time.get_ticks_msec()<until: await physics_frame
		if first.body.position.distance_to(origin)<1.1:
			printerr("FAIL: guest movement")
			quit(1)
			return
		var spawn: Vector3 = g.player.position+Vector3(0,0,-5.2)
		spawn.y = g.level.ground.elevation(spawn)+.05
		g.spawn_enemy(0,spawn,0)
		var enemy: CharacterBody3D = g.enemies.back()
		enemy.active = false
		while not enemy.dead and Time.get_ticks_msec()<until: await physics_frame
		if not enemy.dead:
			printerr("FAIL: authoritative guest shots")
			quit(1)
			return
		print("PASS: three teammates, guest movement, host-confirmed shared kill")
		await create_timer(.60).timeout
	else:
		while not g.joined and Time.get_ticks_msec()<until: await physics_frame
		if not g.joined:
			printerr("FAIL: guest admission")
			quit(1)
			return
		# Supply synthetic controls through the same RPC as the native player.
		g.set_physics_process(false)
		while g.avatars.size()<2 and Time.get_ticks_msec()<until: await physics_frame
		var start: int = Time.get_ticks_msec()
		while g.kills==0 and Time.get_ticks_msec()<until:
			var move := Vector2(0,.65) if Time.get_ticks_msec()-start<700 else Vector2.ZERO
			var yaw := 0.
			var tilt := 0.
			if g.enemies.size()>5:
				var aim: Vector3 = g.enemies.back().position+Vector3.UP*1.18-(g.player.position+Vector3.UP*1.65)
				yaw = atan2(-aim.x,-aim.z)
				tilt = atan2(aim.y,Vector2(aim.x,aim.z).length())
			g.controls_from_guest.rpc_id(1,move,yaw,tilt,1,g.enemies.size()>5,false)
			await create_timer(.045).timeout
		if g.kills!=1 or not g.enemies.back().dead:
			printerr("FAIL: guest replicated kill")
			quit(1)
			return
		print("PASS: guest observed the shared kill")
	current_scene.queue_free()
	await process_frame
	await create_timer(.35).timeout
	quit()
