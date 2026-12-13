extends SceneTree
## Runtime checks with the shipped hare rig, actual physics queries and attack
## updates. Only the player damage receiver and flat test terrain are fixtures.
const Hares := preload("res://night_hares.gd")

class FlatGround extends Node3D:
	const SOUTH_LIMIT := 220.0
	func elevation(_point: Vector3) -> float: return 0.0

class Blood extends Node3D:
	func burst(_point: Vector3,_direction: Vector3,_large: bool,_hare: bool) -> void: pass

class Level extends Node3D:
	var actor := CharacterBody3D.new()
	var blood := Blood.new()

class Game extends Node3D:
	var level := Level.new()
	var camera := Node3D.new()
	var crouched := false
	var bunny_kills := 0
	var hit_confirm := 0.0
	var damage := 0.0
	var hits := 0
	var state := "run"
	var health := 100.0
	var drops: Array = []
	func spawn_pickup(position: Vector3,kind: String) -> void:
		drops.append({"position":position,"kind":kind})
	func hurt_target(_target: Node3D,amount: float) -> void:
		damage += amount
		hits += 1

var game := Game.new()
var hares := Hares.new()
var ground := FlatGround.new()
var pool: Array = []

func _initialize() -> void:
	call_deferred("run")

func box(at: Vector3,size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	body.position = at
	return body

func choose(indices: Array) -> void:
	hares.residents.clear()
	for index: int in indices: hares.residents.append(pool[index])
	hares.lunge_cooldown = 0.0
	hares.attack_cooldown = 0.0
	game.damage = 0.0
	game.hits = 0

func place(hare,point: Vector2) -> void:
	hares.cancel_attack(hare)
	hare.home = point
	hare.point = point
	hare.start = point
	hare.land = point
	hare.destination = point
	hare.body.position = hares.on_ground(point)
	hare.body.rotation = Vector3.ZERO
	hare.engaged = false
	hare.recovery = 0.0
	hare.wait = 0.0
	hare.leap_decision = 999.0
	hare.lost_sight = 0.0

func advance(seconds: float,viewer: Vector3) -> void:
	var elapsed := 0.0
	while elapsed<seconds:
		var dt := minf(1.0/60.0,seconds-elapsed)
		hares.update(dt,viewer)
		elapsed += dt

func emitting_surfaces(hare) -> int:
	var count := 0
	for mesh: MeshInstance3D in hare.body.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			if material!=null and material.emission_enabled and material.emission_energy_multiplier>0: count += 1
	return count

func run() -> void:
	root.add_child(game)
	game.add_child(game.level)
	game.level.add_child(game.level.actor)
	game.level.add_child(game.level.blood)
	game.add_child(game.camera)
	root.add_child(ground)
	root.add_child(hares)
	box(Vector3(0,-.1,90),Vector3(400,.2,400))
	hares.build(ground,game)
	pool = hares.residents.duplicate()
	assert(pool.size()==83)
	await physics_frame
	await physics_frame

	await opening_checks()
	loot_checks()

	# Ordinary trail and meadow residents both actively close the gap.
	for index: int in [6,42]:
		choose([index])
		var hare = pool[index]
		place(hare,Vector2(-3,40))
		advance(1.0,Vector3(0,0,40))
		assert(hare.engaged and hare.point.distance_to(Vector2(0,40))<1.7,"Ordinary hares must pursue nearby players")
	choose([6])
	var hare = pool[6]
	place(hare,Vector2(0,40))
	advance(1.0,Vector3(0,0,70))
	assert(not hare.engaged and not hare.running,"Distant hares must not join a whole-map swarm")
	# A scripted crossing must finish all of its bounds before reacting.
	place(hare,Vector2(0,40))
	hare.story_route = true
	hares.run_to(hare,Vector2(0,46))
	advance(1.2,Vector3(0,0,42))
	assert(hare.story_route and hare.running and not hare.engaged and hare.point.y>42,"Initial story routes must survive more than their first bound")
	advance(3.0,Vector3(0,0,70))
	assert(not hare.story_route and hare.point.distance_to(Vector2(0,46))<.15)

	# Contact bites have a readable wind-up, deal four once, then recover.
	choose([6])
	place(hare,Vector2(0,40))
	var victim := Vector3(.7,0,40)
	hares.update(.01,victim)
	assert(hare.bite_time>0)
	advance(.26,victim)
	assert(game.hits==0,"A contact bite must not hit before its wind-up")
	advance(.05,victim)
	assert(game.hits==1 and game.damage==4.0)
	advance(.6,victim)
	assert(game.hits==1,"One bite animation cannot inflict repeated damage")
	advance(2.0,victim)
	assert(game.hits>=2,"A nearby hare must remain a threat after recovering")
	choose([6])
	place(hare,Vector2(0,40))
	hares.update(.01,victim)
	advance(.5,Vector3(3,0,40))
	assert(game.hits==0,"Walking away during a bite wind-up must avoid it")

	# Natural decisions include both pursuit and occasional leaps, including a
	# meadow resident that was previously harmless (outside TERRITORIAL).
	var leaped := 0
	hares.surprise.seed = 9125
	for trial in 30:
		choose([42])
		var meadow = pool[42]
		place(meadow,Vector2(0,40))
		meadow.leap_decision = 0.0
		hares.update(.01,Vector3(0,0,43))
		if meadow.windup>0: leaped += 1
	assert(leaped>0 and leaped<30,"Leaps should sometimes replace pursuit, rather than every approach")

	# An ordinary meadow hare can attack a player already moving across its path.
	for trial in 30:
		choose([42])
		var meadow = pool[42]
		place(meadow,Vector2(0,40))
		meadow.leap_decision = 0.0
		game.level.actor.velocity = Vector3.RIGHT*3.5
		var moving := Vector3(0,0,43)
		hares.update(.01,moving)
		if meadow.windup<=0: continue
		for frame in 63:
			moving += game.level.actor.velocity/60.0
			hares.update(1./60.,moving)
		break
	assert(game.hits==1 and game.damage==4.0,"A pouncing meadow hare should bite a moving player once")
	game.level.actor.velocity = Vector3.ZERO

	choose([6])
	place(hare,Vector2(0,40))
	victim = Vector3(0,0,42)
	hares.threaten(hare,Vector2(victim.x,victim.z))
	var committed: Vector2 = hare.land
	hares.update(.4,victim)
	assert(hare.windup>0 and not hare.running)
	var sidestep := victim+Vector3.RIGHT*2
	hares.update(.25,sidestep)
	assert(hare.lunging and hare.land==committed)
	hares.update(.3,sidestep)
	assert(hare.point.distance_to(Vector2(victim.x,victim.z))<.02,"The committed arc should cross the original target at its apex")
	assert(hare.body.position.y+.3>1.7,"The teeth should reach standing face height")
	hares.update(.3,sidestep)
	assert(hare.point.distance_to(committed)<.001 and game.hits==0,"Leaps must land where announced, so they can be dodged")
	choose([6])
	place(hare,Vector2(0,40))
	hares.threaten(hare,Vector2(victim.x,victim.z))
	hares.update(.65,victim)
	advance(.95,victim)
	assert(game.hits==1 and game.damage==4.0,"A connected leap deals four damage exactly once")

	# Crowded patches stay bounded, including after several recovery cycles.
	choose([6,7,8,9,10,11])
	var peak_pursuers := 0
	for i in hares.residents.size():
		place(hares.residents[i],Vector2(0,40)+Vector2.from_angle(i*TAU/5)*3)
		hares.residents[i].leap_decision = 0.0
	for frame in 360:
		hares.update(1.0/60,Vector3(0,0,40))
		var pursuers := 0
		var attacks := 0
		for resident in hares.residents:
			if resident.engaged: pursuers += 1
			if resident.windup>0 or resident.lunging or resident.bite_time>0: attacks += 1
		peak_pursuers = maxi(peak_pursuers,pursuers)
		assert(pursuers<=hares.MAX_PURSUERS and attacks<=hares.MAX_ATTACKERS)
	assert(peak_pursuers==5,"Five hares can pursue together in a crowded patch")
	choose([6])
	place(hare,Vector2(0,40))
	hare.engaged = true
	hare.home = Vector2(0,20)
	advance(.1,Vector3(0,0,40.5))
	assert(not hare.engaged,"Hares must release pursuit beyond their home leash")

	# Real collision geometry blocks detection, contact damage and animated
	# movement. A wall appearing during the tell cancels the committed leap.
	choose([6])
	place(hare,Vector2(0,40))
	hares.threaten(hare,Vector2(0,42))
	assert(hare.windup>0)
	var wall := box(Vector3(0,1.5,41),Vector3(6,3,.3))
	await physics_frame
	await physics_frame
	hares.update(.65,Vector3(0,0,42))
	assert(not hare.lunging and not hare.running,"A blocked landing path must cancel a wind-up")
	place(hare,Vector2(0,40))
	advance(.5,Vector3(0,0,42))
	assert(not hare.engaged,"Solid props must block hare aggro")
	hares.threaten(hare,Vector2(0,42))
	assert(hare.windup==0)
	hares.run_to(hare,Vector2(0,42))
	advance(.35,Vector3(0,0,70))
	assert(hare.point.y<40.6,"A ground bound must not pass through the wall")
	place(hare,Vector2(0,40))
	hare.land = Vector2(0,42)
	hares.launch(hare)
	hares.update(.3,Vector3(0,0,42))
	assert(not hare.lunging and hare.point.y<40.6,"A flying hare must not tunnel through a solid prop")
	place(hare,Vector2(0,40.55))
	hares.start_bite(hare,Vector2(0,41.35))
	advance(.4,Vector3(0,0,41.35))
	assert(game.hits==0,"Hares must not bite through walls")
	wall.queue_free()
	await physics_frame
	await physics_frame

	# Pausing cancels queued hits in all three attack phases; resuming cannot
	# deliver an old bite instantly.
	for phase in ["bite","windup","flight"]:
		choose([6])
		place(hare,Vector2(0,40))
		if phase=="bite": hares.start_bite(hare,Vector2(0,40.6))
		else:
			hares.threaten(hare,Vector2(0,42))
			if phase=="flight": hares.update(.65,victim)
		hares.set_suspended(true)
		var frozen: Vector3 = hare.body.position
		advance(2.0,Vector3(0,0,40.6))
		assert(hare.body.position==frozen and game.hits==0)
		assert(not hare.lunging and hare.windup==0 and hare.bite_time==0)
		hares.set_suspended(false)
		hares.update(.05,Vector3(0,0,40.6))
		assert(game.hits==0)

	# Both emissive GLB surfaces and sprite glints die only on this instance.
	choose([6])
	place(hare,Vector2(0,40))
	var living = pool[20]
	var living_emission := emitting_surfaces(living)
	assert(living_emission>=2 and emitting_surfaces(hare)>=2)
	hares.threaten(hare,Vector2(0,42))
	hares.update(.65,victim)
	hare.body.set_scope_highlight(1,true)
	hare.body.set_scope_highlight(2,true)
	hares.hit_hare(1,hare)
	assert(hare.body.scope_views==0,"A bunny killed under both scopes loses its outline immediately")
	assert(hare.dead and hare.hitbox.collision_layer==0 and not hare.player.active)
	assert(not hare.lunging and hare.windup==0 and hare.bite_time==0)
	assert(emitting_surfaces(hare)==0 and hare.eyes.all(func(eye): return not eye.visible))
	assert(emitting_surfaces(living)==living_emission and living.eyes.all(func(eye): return eye.visible))
	assert(not hares.try_bite(hare,hare.body.position,2.0))
	advance(2.0,victim)
	assert(game.hits==0,"Dead hares must never finish a queued attack")
	hares.set_suspended(true)
	hares.set_suspended(false)
	assert(not hare.player.active and emitting_surfaces(hare)==0)
	# The deferred guest sync calls this same idempotent death transition.
	hares.apply_dead_visuals(living)
	hares.apply_dead_visuals(living)
	assert(living.dead and emitting_surfaces(living)==0 and living.eyes.all(func(eye): return not eye.visible))
	assert(emitting_surfaces(pool[21])==living_emission)
	print("PASS: forward-only opening face leap, committed dodge, obstruction/pause/death cancellation, checkpoint encounter and loot state, rare grounded one-roll drops; ordinary and meadow pursuit, bounded aggression, contact bites, occasional dodgeable leaps, one-hit damage, home leash, solid-prop blocking, pause/death cancellation, and per-instance dead-eye emission/glints.")
	hares.rasp.stop()
	hares.scuff.stop()
	await create_timer(.06).timeout
	pool.clear()
	hares.residents.clear()
	for child in root.get_children(): child.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()

func reset_opening(hare) -> void:
	choose([66])
	place(hare,Hares.OPENING_HOME)
	hares.opening_spent = false
	hares.lookout_fled = false
	game.state = "run"
	game.health = 100.0
	game.level.actor.position = Vector3(-8,.12,180)
	game.level.actor.velocity = Vector3.ZERO

func opening_checks() -> void:
	var lookout = pool[66]
	var target := Vector3(-8,.12,177)
	reset_opening(lookout)
	for position: Vector3 in [Vector3(-8,.12,180),Vector3(-8,.12,178),Vector3(-11,.12,180),Vector3(-8,.12,183)]:
		assert(not hares.try_opening_scare(position),"Standing, side steps and back steps must not trigger the opening")
		advance(.1,position)
	assert(lookout.point==Hares.OPENING_HOME and not lookout.running)
	game.health = 0
	assert(not hares.try_opening_scare(target),"No opening attack after player death")
	game.health = 100
	game.state = "pause"
	assert(not hares.try_opening_scare(target))
	game.state = "run"
	assert(hares.try_opening_scare(target),"Three forward metres must trigger the opening")
	assert(hares.opening_spent and lookout.windup>0 and not lookout.lunging)
	var committed: Vector2 = lookout.land
	var saved: Dictionary = hares.save_encounter_state()
	advance(Hares.OPENING_TELL+.01,target)
	assert(lookout.lunging)
	# At the midpoint the visible rig crosses the player's face, not their feet.
	advance(lookout.duration*.5,target)
	assert(lookout.point.distance_to(Vector2(target.x,target.z))>.30 and lookout.point.distance_to(Vector2(target.x,target.z))<.55,"The face pass must leave room for the camera")
	assert(absf(lookout.body.position.y+.3-(target.y+1.65))<.06)
	assert(game.hits==1 and game.damage==4.0,"The opening can bite once if the player stands still")
	advance(lookout.duration*.5+.05,target)
	assert(game.hits==1 and not hares.try_opening_scare(target))
	game.level.actor.position = target
	hares.restore_encounter_state(saved)
	assert(not hares.try_opening_scare(target),"A consumed scare cannot replay after restore")
	reset_opening(lookout)
	assert(hares.try_opening_scare(target))
	var dodged := target+Vector3(2,0,0)
	advance(1.2,dodged)
	assert(game.hits==0,"Opening leap must not track a sidestep")
	# Preserve the exact landing target through windup and flight.
	reset_opening(lookout)
	assert(hares.try_opening_scare(target))
	committed = lookout.land
	advance(.18,dodged)
	assert(lookout.land==committed and game.hits==0)
	for phase: String in ["windup","flight"]:
		reset_opening(lookout)
		assert(hares.try_opening_scare(target))
		if phase=="flight": advance(.15,target)
		hares.set_suspended(true)
		var frozen: Vector3 = lookout.body.position
		advance(1.5,target)
		assert(lookout.body.position==frozen and game.hits==0 and not lookout.lunging)
		hares.set_suspended(false)
		assert(not hares.try_opening_scare(target),"Pause must not re-arm the consumed scare")
	# A held forward input uses the real game speed. Prediction is committed
	# at trigger time, so ordinary movement meets the face pass as intended.
	reset_opening(lookout)
	game.level.actor.velocity = Vector3(0,0,-9.8)
	assert(hares.try_opening_scare(target))
	committed = lookout.land
	var elapsed := 0.0
	while elapsed<.36:
		elapsed += 1.0/60.0
		hares.update(1.0/60.0,target+game.level.actor.velocity*elapsed)
	assert(game.hits==1 and game.damage==4.0,"Holding normal forward movement must meet the opening leap")
	assert(lookout.land==committed,"Velocity prediction must never become in-flight homing")
	reset_opening(lookout)
	game.level.actor.velocity = Vector3(0,0,-9.8)
	assert(hares.try_opening_scare(target))
	advance(.36,target)
	assert(game.hits==0,"Stopping after the tell must dodge the predicted pass")
	reset_opening(lookout)
	var wall := box(Vector3(-7.6,1.5,175.5),Vector3(6,3,.3))
	await physics_frame
	await physics_frame
	assert(not hares.try_opening_scare(target) and not hares.opening_spent,"An occluded opening waits without spending its trigger")
	wall.queue_free()
	await physics_frame
	await physics_frame
	assert(hares.try_opening_scare(target))
	wall = box(Vector3(-7.6,1.5,175.5),Vector3(6,3,.3))
	await physics_frame
	await physics_frame
	advance(.6,target)
	assert(not lookout.lunging and game.hits==0,"A wall appearing during the tell cancels flight")
	wall.queue_free()
	await physics_frame
	await physics_frame
	reset_opening(lookout)
	game.level.actor.position = Vector3(-8,.12,35)
	hares.restore_encounter_state({})
	assert(hares.opening_spent and not hares.try_opening_scare(target),"Older checkpoints far beyond spawn suppress the opening")
	reset_opening(lookout)
	assert(hares.try_opening_scare(target))
	hares.hit_hare(1,lookout)
	advance(1.2,target)
	assert(lookout.dead and not lookout.lunging and game.hits==0 and not hares.try_opening_scare(target))
	assert(emitting_surfaces(lookout)==0)

func loot_resident():
	# Lightweight death recipient: the loot path is tested through hit_hare,
	# while the shipped GLB's death appearance is tested separately below.
	var hare := Hares.Resident.new()
	hare.body = Hares.ScopeTarget.new()
	hares.add_child(hare.body)
	hare.player = AnimationPlayer.new()
	hare.body.add_child(hare.player)
	hare.hitbox = Hares.Hitbox.new()
	hare.body.add_child(hare.hitbox)
	hare.point = Vector2(20,70)
	hare.body.position = hares.on_ground(hare.point)+Vector3.UP*2
	return hare

func loot_checks() -> void:
	hares.loot_rng.seed = 20261205
	game.drops.clear()
	var no_kill = loot_resident()
	var before: int = hares.loot_rng.state
	hares.hit_hare(0,no_kill)
	assert(hares.loot_rng.state==before and game.drops.is_empty())
	hares.apply_dead_visuals(no_kill)
	hares.hit_hare(1,no_kill)
	assert(hares.loot_rng.state==before and game.drops.is_empty(),"Guest/restore deaths must not roll loot")
	no_kill.body.queue_free()
	for _i in 1000:
		var hare = loot_resident()
		hares.hit_hare(1,hare)
		before = hares.loot_rng.state
		var count := game.drops.size()
		hares.hit_hare(99,hare)
		assert(hares.loot_rng.state==before and game.drops.size()==count,"Repeated corpse hits cannot reroll loot")
		hare.body.queue_free()
	var health_count := 0
	var ammo_count := 0
	for drop: Dictionary in game.drops:
		assert(drop.position==Vector3(20,.4,70),"Drops use terrain height even when the hare dies in flight")
		if drop.kind=="health": health_count += 1
		elif drop.kind=="ammo": ammo_count += 1
		else: assert(false,"Only health and ammunition may drop")
	assert(game.drops.size()>=70 and game.drops.size()<=135,"Loot must remain rare")
	assert(health_count>=20 and health_count<=50 and ammo_count>=45 and ammo_count<=100)
	assert(ammo_count>health_count,"Ammo drops should be more common than health")
	print("Loot sample: ",game.drops.size()," / 1000 kills; ",health_count," health, ",ammo_count," ammo")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(hares.save_encounter_state()))
	game.drops.clear()
	for _i in 80:
		var hare = loot_resident()
		hares.hit_hare(1,hare)
		hare.body.queue_free()
	var expected: Array = game.drops.duplicate(true)
	var expected_state: int = hares.loot_rng.state
	game.drops.clear()
	hares.restore_encounter_state(saved)
	for _i in 80:
		var hare = loot_resident()
		hares.hit_hare(1,hare)
		hare.body.queue_free()
	assert(game.drops==expected and hares.loot_rng.state==expected_state,"Checkpoint restore preserves the loot sequence")
