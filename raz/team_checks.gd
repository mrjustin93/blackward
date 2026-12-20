extends SceneTree
## Three simultaneous processes. Start the host first and wait for HOST_READY.
var g
func _initialize(): call_deferred("test")
func test():
	var host := "--host-raz" in OS.get_cmdline_user_args()
	change_scene_to_file("res://main.tscn")
	await scene_changed
	current_scene.menu_ui.choose_map(2)
	current_scene.menu_ui.activate("multiplayer")
	current_scene.menu_ui.activate("host" if host else "join")
	current_scene.menu_ui.activate("join_submit")
	await scene_changed
	g = current_scene
	if host and g.joined: print("HOST_READY")
	var phase := 0
	var until := Time.get_ticks_msec()+72000
	while Time.get_ticks_msec()<until:
		await physics_frame
		if not g.joined: continue
		if host:
			if g.teammates.size()!=2: continue
			var members:Array = g.teammates.values()
			match phase:
				0:
					if not members.all(func(m): return m.weapon==0): continue
					g.hurt_target(g.player,150)
					if g.health!=0 or g.state!="run": break
					phase = 1
				1:
					if g.health!=40: continue
					print("PASS downed host revived")
					for m in members: g.hurt_target(m.body,150)
					g.hurt_target(g.player,150)
					phase = 2
				2:
					if g.state!="dead": continue
					await create_timer(.6).timeout
					g.restart_run()
					if members[0].body==g.teammates.values()[0].body: break
					phase = 3
				3:
					if not members.all(func(m): return m.body.position.z < -2.): continue
					if members[0].body.position.distance_to(members[1].body.position)<1.: break
					print("PASS both guests moved after wipe and restart")
					await create_timer(1.).timeout
					await finish(0)
					return
		elif not g.spawn_sync and g.remote_people.size()==2:
			if g.generation==0:
				g.weapon = 0
				if g.state=="dead": phase = 1
			elif phase==1:
				if g.health!=100 or g.state!="run": break
				var e := InputEventKey.new()
				e.pressed = true
				e.physical_keycode = KEY_W
				e.keycode = KEY_W
				Input.parse_input_event(e)
				phase = 2
			elif phase==2 and g.player.position.z < -3:
				print("PASS guest saw wipe, recovered controls and moved")
				await create_timer(.35).timeout
				await finish(0)
				return
	push_error("team check failed at %d, state %s, players %d, hp %f" % [phase,g.state,g.teammates.size(),g.health])
	await finish(1)
func finish(code:int):
	g.queue_free()
	for i in 8: await process_frame
	quit(code)
