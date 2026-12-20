extends SceneTree
func _initialize(): call_deferred("test")
func test():
	var game = load("res://raz/razzle.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	game.set_physics_process(false)
	game.encounter_rng.seed = 1804
	var routes := preload("res://raz/hunter_routes.gd").new(game)
	var bad := 0
	for side in 4:
		var good := 0
		for i in 32:
			var p:Vector3 = game.perimeter_position(side)
			if not game.valid_entry(p): continue
			if minf(minf(p.x+82,150-p.x),minf(p.z+160,210-p.z))>4.1: bad += 1
			if routes.path(p,Vector3.ZERO).is_empty(): bad += 1
			else: good += 1
		print("side ",side," open paths ",good)
		if good<28: bad += 1
	var origins := {}
	for i in 8:
		game.pending.append("drunk")
		game.spawn_next()
		if game.pending.size(): bad += 1; break
		var unit = game.actors.back()
		origins[unit] = game.last_entry
		if i<4 and origins.values().count(game.last_entry)!=1: bad += 1
	var arrivals := [0,0,0,0]
	for tick in 4800:
		await physics_frame
		for unit in origins.keys():
			unit.tick(1./60.)
			if unit.position.length()<12:
				arrivals[origins[unit]] += 1
				origins.erase(unit)
				game.actors.erase(unit)
				unit.queue_free()
		if origins.is_empty(): break
	for unit in origins: print("STUCK side ",origins[unit]," ",unit.position)
	bad += origins.size()
	print("Reached center ",arrivals," failures ",bad)
	game.queue_free()
	await create_timer(.3).timeout
	quit(1 if bad else 0)
