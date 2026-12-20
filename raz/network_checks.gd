extends SceneTree
func _initialize(): call_deferred("test")
func test():
	var game = load("res://raz/razzle.tscn").instantiate()
	root.add_child(game)
	if game.hosting and game.joined: print("HOST_READY")
	var until := Time.get_ticks_msec()+35000
	var seen := false
	var reset := false
	while Time.get_ticks_msec()<until:
		await physics_frame
		if game.hosting:
			if not game.teammates.is_empty():
				var m = game.teammates.values()[0]
				if not seen:
					seen = true
					game.start_wave()
					game.credits = 42
					game.stats(m.body).armor = 17.
					m.hp = 88
				if not reset and m.weapon==0 and m.last>0 and game.actors.size()>1:
					print("PASS host received guest equipment")
					reset = true
					game.state = "dead"
					game.restart_run()
				elif reset and m.weapon==0:
					print("PASS host heard guest after restart")
					await create_timer(.7).timeout
					await cleanup(game)
					quit()
					return
		elif game.joined and game.generation==1 and not game.spawn_sync and game.health==100 and game.wave==0 and game.actors.size()==1:
			print("PASS guest synchronized team restart")
			game.weapon = 0
			await create_timer(.4).timeout
			await cleanup(game)
			quit()
			return
		elif not seen and game.joined and game.wave>0 and game.actors.size()>1 and game.credits==42 and game.stats(game.player).armor==17 and game.health==88 and game.bottles.visuals.size()==32:
			print("PASS guest received enemies, glass, armor, credits, health")
			seen = true
			game.weapon = 0
	push_error("Multiplayer check timed out")
	quit(1)

func cleanup(game):
	for node in game.find_children("*","AudioStreamPlayer*",true,false): node.stop()
	game.queue_free()
	for i in 8: await process_frame
