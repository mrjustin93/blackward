extends SceneTree
var errors := 0
func check(ok:bool,label:String):
	if not ok:
		errors += 1
		push_error(label)
	else: print("PASS  ",label)
func _initialize(): call_deferred("test")
func test():
	var g = load("res://raz/razzle.tscn").instantiate()
	root.add_child(g)
	for i in 30: await physics_frame
	check(g.player.is_on_floor(),"spawn on lot")
	check(g.bottles.objects.size()==32,"scattered glass")
	g.add_member(2)
	var m:Dictionary = g.teammates[2]
	m.body.position = Vector3(70,.2,-115)
	g.move_teammate(m,.016)
	check(m.body.position.z< -100,"guest outside Field bounds")
	g.stats(m.body).armor = 50.
	g.afflict(m.body,1.65,true)
	check(m.hp==100 and g.stats(m.body).armor==0 and g.movement(m.body)==0,"nonlethal shock strips defense")
	g.afflict(g.player,1.,false)
	check(g.movement(g.player)>0 and g.movement(g.player)<1,"fear slows")
	var ghost = g.actors[0]
	ghost.damage(99999)
	check(not ghost.dead,"immortal forest ghost")
	for i in 6:
		g.start_wave()
		var boss := false
		for slot in g.pending.size():
			g.spawn_next()
			if g.actors.size()<2:
				check(false,"wave spawn deferred unexpectedly")
				break
			var e = g.actors.back()
			boss = boss or e.boss
			e.tick(.016)
			e.damage(99999)
		g.advance_level(.01)
		check(g.stage==("trade" if i<5 else "extract"),"wave %d cleared"%(i+1))
		if i==0:
			g.interact(2,KEY_X)
			check(g.stats(m.body).taken,"guest takes reward")
			g.interact(1,KEY_Z)
			check(g.stats(g.player).armor==30,"purchase armor")
		if i==5: check(boss,"alpha spawned")
	g.interact(1,KEY_N)
	g.start_wave()
	check(g.wave==7 and g.stage=="fight","endless continuation")
	g.stage="extract"
	g.player.position=g.EXIT
	g.interact(1,KEY_X)
	check(g.state=="win","extraction")
	g.add_member(3)
	g.set_crouch(true)
	g.state="dead"
	g.restart_run()
	check(g.wave==0 and g.actors.size()==1 and g.teammates.size()==2,"reset team")
	check(g.teammates[2].body.position.distance_to(g.teammates[3].body.position)>1,"separate guest spawns after restart")
	check(not g.crouched and g.player_collider.shape.height>1.7,"restart restores standing collider")
	g.gallery.open()
	check(not g.guest_controls_enabled(),"bestiary blocks guest firing")
	g.pause_run()
	check(not g.gallery.visible,"menu closes journal")
	g.queue_free()
	for i in 10: await process_frame
	print("RAZ CHECKS  ",errors," failed")
	quit(errors)
