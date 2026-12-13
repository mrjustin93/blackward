extends SceneTree
const STEP := 1.0/60.0
var game: Node3D
var field: Node3D

func _initialize() -> void: call_deferred("run")

func hold_scene() -> void:
	game = current_scene
	field = game.level
	game.smoke_test = true
	game.bot_run = true
	game.state = "run"
	game.health = 10000
	game.set_physics_process(false)
	field.hares.set_suspended(true)
	for enemy in game.enemies: enemy.set_physics_process(false)

func roles(role: String) -> Array:
	return game.enemies.filter(func(enemy): return enemy.get_meta("field_encounter",{}).get("role","")==role)

func check_route_budget() -> void:
	var group := roles("tree").slice(0,7)
	var previous_heading := Vector3.FORWARD
	for enemy in group:
		enemy.active = true
		enemy.route_direction = previous_heading
		field.request_heading(enemy,enemy.position+Vector3.RIGHT*3)
	assert(field.replans_this_tick==2 and field.pending_routes.size()==5)
	assert(group.back().route_direction==previous_heading)
	for remaining in [3,1,0]:
		await physics_frame
		field.advance_routes()
		assert(field.replans_this_tick<=2 and field.pending_routes.size()==remaining)
	assert(group.back().route_direction.dot(Vector3.RIGHT)>.9)
	for enemy in group:
		enemy.active = false
		enemy.route_direction = Vector3.ZERO

func step_enemies(enemies: Array,frames: int) -> void:
	for frame in frames:
		field.encounters.update(STEP)
		for enemy in enemies: enemy._physics_process(STEP)
		field.sound.update(STEP,false)
		await physics_frame

func check_step_voices() -> void:
	var steps = field.sound.steps
	assert(steps.voices.size()==3)
	# Isolate real actors above the level so existing pursuers cannot take a slot.
	var origin := Vector3(0,50,0)
	game.player.position = origin
	var walkers := []
	for i in 5:
		game.spawn_enemy(0,origin+Vector3.RIGHT*(i+1),int(i==1))
		var enemy: CharacterBody3D = game.enemies.back()
		enemy.active = true
		enemy.set_physics_process(false)
		walkers.append(enemy)
	for frame in 6:
		for e in walkers: e.position.z-=.32
		field.sound.update(.10,false)
	for voice in steps.voices:
		assert(voice.zombie in walkers.slice(0,3) and voice.playing,"Exactly the nearest three movers sound")
		var clip = steps.SCRAPE if voice.zombie.kind==1 else steps.GRASS
		assert(voice.stream==clip and voice.global_position.distance_to(voice.zombie.position)<.2)
	# The closest stops, another dies. The two farther walkers take the free slots.
	walkers[2].damage(9999.)
	for frame in 5:
		for i in [1,3,4]: walkers[i].position.z-=.32
		field.sound.update(.10,false)
	for voice in steps.voices: assert(voice.zombie in [walkers[1],walkers[3],walkers[4]])
	# A network correction or a fresh spawn must not produce a footfall.
	game.player.position = field.CHAPEL_ORIGIN+Vector3.UP*50
	for enemy in walkers: enemy.position+=field.CHAPEL_ORIGIN
	field.sound.update(.10,true)
	assert(steps.voices.all(func(v): return v.zombie==null and not v.playing))
	for frame in 5:
		walkers[0].position.z-=.23
		field.sound.update(.10,true)
	assert(steps.voices.any(func(v): return v.zombie==walkers[0] and v.stream==steps.BOARDS and v.playing))
	field.sound.set_suspended(true)
	assert(steps.voices.all(func(v): return v.zombie==null and not v.playing))
	field.sound.set_suspended(false)
	field.sound.update(.10,true)
	assert(steps.voices.all(func(v): return v.zombie==null))
	print("FIELD AUDIO PASS: three closest movers, grass/boards/scrapes, replacement, pause and teleport")

func obstruction(a: Vector3,b: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(5,3,.3)
	collision.shape = shape
	body.add_child(collision)
	field.add_child(body)
	body.position = (a+b)*.5+Vector3.UP
	body.rotation.y = atan2(b.x-a.x,b.z-a.z)
	return body

func run() -> void:
	change_scene_to_file("res://night_field.tscn")
	await scene_changed
	hold_scene()
	await physics_frame
	await physics_frame
	field.encounters.update(STEP)
	assert(roles("tree").size()==52,"Both edges should be populated before the player approaches")
	await check_route_budget()
	for side: int in [-1,1]:
		var covered := 0
		for z in range(-38,199,2):
			var x := side*(preload("res://night_woods.gd").side_edge(z)-1.)
			var point: Vector3 = field.encounters.ground_at(Vector3(x,0,z))
			for sentry in roles("tree"):
				if sentry.position.distance_to(point)>=field.encounters.TREE_RADIUS: continue
				var eye: Vector3 = sentry.position+Vector3.UP*(.5 if sentry.kind==1 else 1.)
				var ray := PhysicsRayQueryParameters3D.create(eye,point+Vector3.UP,1)
				if field.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					covered += 1
					break
		print("Treeline coverage on side ",side,": ",covered,"/119")
		assert(covered>=84,"Most of each treeline should be within sight and ambush range")
	var tree: CharacterBody3D = roles("tree")[0]
	game.player.position = tree.position+Vector3.UP+Vector3.BACK*10
	field.encounters.update(.1)
	assert(not tree.active,"Tree cover must remain dormant outside close range")
	var found := false
	for offset: Vector3 in [Vector3.RIGHT*4,Vector3.LEFT*4,Vector3.BACK*4,Vector3.FORWARD*4]:
		var at: Vector3 = tree.position+offset
		at.y = field.ground.elevation(at)+.18
		var ray := PhysicsRayQueryParameters3D.create(tree.position+Vector3.UP,at+Vector3.UP,1)
		if field.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			game.player.position = at
			found = true
			break
	assert(found,"A real collision-free sightline must exist beside the woodland pocket")
	var wall := obstruction(tree.position,game.player.position)
	await physics_frame
	field.encounters.update(.1)
	assert(not tree.active,"Ambusher cannot wake through a solid prop")
	field.sound.update(.10,false)
	assert(field.sound.steps.voices.all(func(v): return v.zombie==null))
	wall.queue_free()
	await physics_frame
	field.encounters.update(.01)
	assert(tree.active and tree.speed>5,"Close visible approach should wake the physical rush")
	field.sound.update(.10,false)
	assert(not field.sound.rush.playing and field.sound.steps.voices.all(func(v): return v.zombie==null),"Waking in the trees is silent until actual movement")
	var before: Vector3 = tree.position
	await step_enemies([tree],20)
	assert(tree.position.distance_to(before)>.7,"The treeline rush must physically move")
	assert(field.sound.steps.voices.any(func(v): return v.zombie==tree and v.stream==field.sound.steps.GRASS),"Actual movement in the trees starts footsteps")
	field.encounters.update(1.3)
	assert(is_equal_approx(tree.speed,3.8),"The short rush must settle to normal chase speed")
	for band in [125,76]:
		game.player.position = Vector3(-8,0,band)
		field.populate_south()
		field.populate_south()
	assert(roles("tree").size()==54,"South pockets must reuse band actors without duplicate spawns")
	assert(roles("tree").filter(func(e): return e.kind==1).size()==25,"Both edges must include crawling sentries")
	for side in [-1,1]:
		var before_edge := roles("tree").size()
		field.encounters.check_treeline(Vector3(side*18,0,175))
		assert(roles("tree").size()==before_edge)
		field.encounters.check_treeline(Vector3(side*33,0,175))
		var rusher: CharacterBody3D = game.enemies.back()
		assert(rusher.active and rusher.speed>5 and side*rusher.position.x>33)
		field.encounters.check_treeline(Vector3(side*34,0,175))
		assert(roles("tree").size()==before_edge+1)
	print("ENCOUNTER TREE PASS: close LOS activation, real rush, recovery and both bounded south pockets")
	game.player.position = field.BREAKER+Vector3(.6,-1.2,.7)
	assert(field.can_use_breaker())
	var old_count: int = game.enemies.size()
	field.power_on()
	field.power_on()
	assert(game.enemies.size()==old_count+5,"Repeated switch use must create only three entrants and two flankers")
	var entrants := roles("entry")
	var flankers := roles("flank")
	assert(entrants.size()==3 and flankers.size()==2)
	for enemy in game.enemies: enemy.set_physics_process(false)
	assert(entrants.all(func(e): return not e.active) and flankers.all(func(e): return not e.active))
	field.encounters.update(.6)
	assert(entrants.filter(func(e): return e.active).is_empty())
	field.encounters.update(.2)
	assert(entrants.filter(func(e): return e.active).size()==1,"First entrant should arrive alone")
	field.encounters.update(.8)
	assert(entrants.filter(func(e): return e.active).size()==2)
	field.encounters.update(.9)
	assert(entrants.all(func(e): return e.active) and flankers.all(func(e): return not e.active))
	await physics_frame
	await step_enemies(entrants,720)
	for enemy in entrants:
		var local: Vector3 = enemy.position-field.CHAPEL_ORIGIN
		assert(field.encounters.inside(enemy.position) and local.z< -2.5,"Every real entrant must clear the doorway and reach the rear aisle: "+str(local))
	assert(not field.encounters.exit_started,"Inside combat must not prematurely release the rear ambush")
	print("ENCOUNTER CHURCH PASS: three staggered actors physically passed the doorway and pews")
	game.player.position = field.CHAPEL_ORIGIN+Vector3(0,.18,6.8)
	field.tick(STEP)
	assert(field.encounters.exit_started and flankers.all(func(e): return e.active))
	assert(not field.checkpoint.is_empty() and field.samurai!=null)
	var saved: Dictionary = field.checkpoint.duplicate(true)
	assert(saved.encounters.exit and saved.encounters.church)
	assert(saved.mobs.filter(func(row): return row.size()>5 and row[5].get("role","")=="flank").size()==2)
	var expected: int = game.enemies.size()
	field.tick(STEP)
	field.power_on()
	assert(game.enemies.size()==expected,"Repeated exit/power ticks must never duplicate waves or boss")
	game.player.position = Vector3(9,.18,-7)
	await physics_frame
	for frame in 480:
		field.encounters.update(STEP)
		for enemy in flankers:
			enemy._physics_process(STEP)
			var local: Vector3 = enemy.position-field.CHAPEL_ORIGIN
			assert(not (absf(local.x)<4.45 and local.z<5.8 and local.z> -5.9),"Flankers must physically round the outside, not cross chapel walls")
		await physics_frame
	assert(flankers.all(func(e): return int(e.get_meta("field_encounter").route)==2 and e.position.z> -14),"Both far-side ambushers must reach the player's return path")
	print("ENCOUNTER EXIT PASS: rear ambushers physically rounded both chapel sides without wall crossing")
	game.state = "dead"
	game.restart_run()
	await scene_changed
	hold_scene()
	assert(field.encounters.church_started and field.encounters.exit_started)
	assert(roles("entry").size()==3 and roles("flank").size()==2)
	assert(game.enemies.size()==saved.mobs.size())
	assert(game.pickups.size()==saved.supplies.size())
	field.tick(STEP)
	var restored_count: int = game.enemies.size()
	for i in 8: field.tick(STEP)
	field.power_on()
	assert(game.enemies.size()==restored_count and game.enemies.filter(func(e): return e.kind==3).size()==1)
	assert(roles("flank").all(func(e): return e.active),"Checkpoint must resume the armed ambush without another spawn")
	print("ENCOUNTER CHECKPOINT PASS: wave state, roles, inventories and exactly one boss survive retry")
	check_step_voices()
	game.queue_free()
	await process_frame
	await create_timer(.25).timeout
	print("ALL FIELD ENCOUNTER CHECKS PASSED")
	quit()
