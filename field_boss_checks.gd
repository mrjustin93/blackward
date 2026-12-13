extends SceneTree

const STEP := 1.0/60.0
const START := Vector3(0,50.08,120)
var failures := 0
var game: Node3D
var boss: CharacterBody3D
var actual_relay: Vector3

func _initialize() -> void:
	call_deferred("run")

func expect(condition: bool,message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ",message)

func solid(at: Vector3,size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	game.world.add_child(body)
	body.position = at
	return body

func reset_boss(distance := 10.0) -> void:
	game.state = "run"
	game.health = 100
	boss.position = START
	boss.rotation = Vector3.ZERO
	boss.velocity = Vector3.ZERO
	boss.active = true
	boss.stun_time = 0
	boss.stagger = 0
	boss.cooldown = 0
	boss.swing_time = -1
	boss.sprint_time = 0
	boss.sprint_recovery = 0
	boss.path_timer = 0
	boss.returning_to_relay = false
	boss.visual.reaction_left = 0
	boss.visual.last_phase = ""
	boss.visual.animator.stop()
	boss.visual.current_clip = ""
	boss.visual.play_clip("Idle",1,0)
	boss.visual.animator.advance(0)
	game.player.position = START+Vector3.BACK*distance
	game.player.velocity = Vector3.ZERO

func step_actor(actor: CharacterBody3D,frames: int) -> void:
	for frame in frames:
		actor._physics_process(STEP)
		await physics_frame

func check_sprints() -> void:
	reset_boss(14)
	await physics_frame
	await step_actor(boss,12)
	var fast_distance: float = boss.position.z-START.z
	expect(fast_distance>1.50 and fast_distance<1.70,"Sprint must physically cover about 1.6 m in .2 s")
	expect(boss.visual.current_clip=="Run" and boss.visual.animator.speed_scale>2.2,"Sprint must use accelerated running animation")
	var frames := 12
	while boss.sprint_time>0 and frames<60:
		await step_actor(boss,1)
		frames += 1
	expect(frames>=43 and frames<=46,"Sprint burst must last about .72 s")
	expect(boss.sprint_recovery>.99,"Burst must enter recovery")
	var before: Vector3 = boss.position
	await step_actor(boss,30)
	expect(absf(boss.position.z-before.z-2.1)<.12,"Recovery movement must return to the original 4.2 m/s")
	expect(boss.sprint_time==0 and boss.sprint_recovery>.45,"A second sprint must wait for recovery")
	game.player.position = boss.position+Vector3.BACK*8
	await step_actor(boss,36)
	expect(boss.sprint_time>0,"A new chase burst must become available after recovery")
	# The sprint uses the real CharacterBody collider rather than teleporting forward.
	reset_boss(10)
	var wall := solid(START+Vector3(0,1,2.1),Vector3(8,4,.3))
	await physics_frame
	await step_actor(boss,30)
	expect(boss.position.z<START.z+1.5,"Sprint must stop at level collision")
	wall.queue_free()
	await physics_frame
	reset_boss(4.2)
	await physics_frame
	await step_actor(boss,20)
	expect(boss.sprint_time==0 and boss.swing_time>=0,"Boss must brake before starting a stationary sword swing")
	print("CHECK: physical sprint distance, recovery, restart, wall collision and braking")

func check_long_pursuit() -> void:
	reset_boss(30)
	await physics_frame
	await step_actor(boss,12)
	expect(boss.active and not boss.returning_to_relay and boss.sprint_time>0,"A triggered boss must sprint toward a player beyond the old 19 m boundary")
	expect(boss.position.z-START.z>1.5,"Long-range pursuit must preserve the 8 m/s burst")
	# Crossing the old boundary must not cancel an already-close sword attack.
	reset_boss(24)
	boss.position = START+Vector3.BACK*22
	await physics_frame
	await step_actor(boss,1)
	expect(boss.swing_time>=0 and not boss.returning_to_relay,"Boss must still slash outside the old extraction-area leash")
	reset_boss(50)
	boss.active = false
	var hp_before: float = boss.hp
	boss.damage(1)
	expect(boss.active and boss.hp==hp_before-1,"Shooting the spawned Field boss must trigger pursuit from farther away")
	await physics_frame
	await step_actor(boss,20)
	expect(not boss.returning_to_relay and boss.position.z>START.z+.5,"A distant shot must lead to physical pursuit")
	boss.hp = hp_before
	reset_boss(30)
	await physics_frame
	await step_actor(boss,12)
	game.player.position = START+Vector3.BACK*(boss.LEASH_RETURN_RANGE+3)
	await step_actor(boss,1)
	expect(boss.returning_to_relay and boss.sprint_time==0,"Beyond the new outer range the guard must return without sprinting")
	game.player.position = START+Vector3.BACK*(boss.LEASH_RETURN_RANGE-1)
	await step_actor(boss,1)
	expect(boss.returning_to_relay,"The inner/outer gap must prevent rapid chase/return toggling")
	game.player.position = START+Vector3.BACK*(boss.LEASH_REENGAGE_RANGE-1)
	await step_actor(boss,1)
	expect(not boss.returning_to_relay and boss.active and boss.velocity.z>0,"Entering the inner range must resume pursuit")
	print("CHECK: extended pursuit, distant-shot activation, old-boundary sword and leash hysteresis")

func check_navigated_return() -> void:
	reset_boss(30)
	game.level.relay.anchor = actual_relay
	game.level.relay.release_gate()
	game.level.relay.service_gate.rotation.y = -1.48
	var post: Vector3 = actual_relay+Vector3(1.8,0,-3)
	boss.position = Vector3(9,0,-15)
	boss.position.y = game.level.ground.elevation(boss.position)+.08
	boss.velocity = Vector3.ZERO
	game.player.position = post+Vector3.BACK*(boss.LEASH_RETURN_RANGE+5)
	game.player.position.y = game.level.ground.elevation(game.player.position)+.08
	await physics_frame
	boss.returning_to_relay = true
	var expected: Vector3 = game.level.direction_to(boss.position,post,boss)
	await step_actor(boss,1)
	var heading := Vector3(boss.velocity.x,0,boss.velocity.z).normalized()
	expect(heading.dot(expected)>.98,"Returning boss must follow the Field route rather than walking straight through props")
	var frames := 0
	while boss.active and frames<4800:
		await step_actor(boss,1)
		frames += 1
	var gap := Vector2(boss.position.x-post.x,boss.position.z-post.z).length()
	expect(not boss.active and gap<.7,"Guard must physically return from the chapel approach to its relay post")
	expect(boss.hp==900,"Returning must not heal or reset boss health")
	game.level.relay.anchor = START-Vector3(1.8,0,-3)
	reset_boss(10)
	print("CHECK: physical chapel-to-relay return along Field navigation (",frames," frames)")

func check_sword() -> void:
	reset_boss(2)
	await physics_frame
	boss.sword_attack(boss.STRIKE-.01,Vector3.BACK*2,game.player)
	expect(game.health==100,"Sword must not hit before the blade arrives")
	expect(boss.visual.current_clip=="field/Sword" and boss.visual.animator.speed_scale==boss.SWORD_RATE,"Sword clip must play at the same doubled rate as damage timing")
	expect(absf(boss.visual.animator.current_animation_position-(boss.STRIKE-.01)*boss.SWORD_RATE)<.025,"Animation clock must match the accelerated hit window (got %.3f)" % boss.visual.animator.current_animation_position)
	boss.sword_attack(.02,Vector3.BACK*2,game.player)
	expect(game.health==72,"Sword must deal exactly 28 at the accelerated strike time")
	boss.sword_attack(.10,Vector3.BACK*2,game.player)
	expect(game.health==72,"One stroke must only damage once")
	boss.sword_attack(boss.RECOVERED-boss.swing_time+.001,Vector3.BACK*2,game.player)
	expect(boss.swing_time<0 and is_equal_approx(boss.cooldown,boss.SWORD_COOLDOWN),"Recovery must finish at .875 s with .20 s between strokes")
	await step_actor(boss,10)
	expect(boss.swing_time<0,"Sword cannot restart before its cooldown")
	await step_actor(boss,4)
	expect(boss.swing_time>=0,"Sword must restart after its short cooldown")
	# A committed slash cannot turn to follow a sidestep during the wind-up.
	reset_boss(2)
	await physics_frame
	boss.sword_attack(boss.STRIKE*.5,Vector3.BACK*2,game.player)
	game.player.position.x += 1.4
	await physics_frame
	boss.sword_attack(boss.STRIKE*.5+.01,game.player.position-boss.position,game.player)
	expect(game.health==100 and absf(boss.rotation.y)<.001,"Sidestep must dodge a swing whose direction is already committed")
	reset_boss(2)
	var wall := solid(START+Vector3(0,1,1),Vector3(3,3,.12))
	await physics_frame
	boss.sword_attack(boss.STRIKE+.01,Vector3.BACK*2,game.player)
	expect(game.health==100,"Sword must not hit through a wall")
	wall.queue_free()
	await physics_frame
	print("CHECK: synchronized sword clip, one hit, short cooldown, sidestep and line of sight")

func check_interruptions() -> void:
	reset_boss(30)
	await physics_frame
	await step_actor(boss,3)
	game.state = "pause"
	var paused_at: Vector3 = boss.position
	var remaining: float = boss.sprint_time
	var animation_at: float = boss.visual.animator.current_animation_position
	await step_actor(boss,20)
	expect(boss.position==paused_at and boss.sprint_time==remaining and boss.visual.animator.current_animation_position==animation_at,"Pause must freeze sprint movement, timer and animation")
	game.state = "run"
	boss.stun_time = .20
	await step_actor(boss,1)
	expect(boss.sprint_time==0 and boss.sprint_recovery>0 and boss.swing_time<0,"Stun must cancel sprint and require recovery")
	expect(Vector2(boss.velocity.x,boss.velocity.z)==Vector2.ZERO,"Stun must stop horizontal movement")
	reset_boss(2)
	await physics_frame
	await step_actor(boss,10)
	expect(boss.swing_time>0 and game.health==100,"Stun fixture must begin before the sword hit")
	game.state = "pause"
	remaining = boss.swing_time
	await step_actor(boss,20)
	expect(boss.swing_time==remaining and game.health==100,"Pause must also freeze the sword hit window")
	game.state = "run"
	boss.stun_time = .6
	await step_actor(boss,30)
	expect(boss.swing_time<0 and game.health==100 and boss.visual.current_clip=="Scream","Stun must interrupt the sword clip without delayed damage")
	reset_boss(12)
	await physics_frame
	await step_actor(boss,2)
	game.player.position = START+Vector3.BACK*(boss.LEASH_RETURN_RANGE+3)
	await step_actor(boss,1)
	expect(boss.sprint_time==0 and boss.swing_time<0,"Relay leash must cancel a chase burst")
	expect(Vector2(boss.velocity.x,boss.velocity.z).length()<=2.31,"Returning guard must retain its original walking pace")
	print("CHECK: pause, stun and relay leash interrupt sprint and sword safely")

func check_other_enemies() -> void:
	boss.active = false
	game.field_mode = false
	game.spawn_enemy(0,START,3)
	var ward_boss: CharacterBody3D = game.enemies.back()
	ward_boss.set_physics_process(false)
	ward_boss.visual = ward_boss.parts.get_meta("infected_visual")
	ward_boss.active = true
	game.player.position = START+Vector3.BACK*12
	game.health = 100
	await physics_frame
	await step_actor(ward_boss,12)
	expect(absf(ward_boss.position.z-START.z-.84)<.10,"Wards brute must retain 4.2 m/s chase speed")
	expect(ward_boss.sprint_time==0 and ward_boss.swing_time<0 and not ward_boss.visual.animator.has_animation("field/Sword"),"Wards brute must never acquire Field sprint or sword behavior")
	ward_boss.position = START
	ward_boss.velocity = Vector3.ZERO
	ward_boss.cooldown = 0
	game.player.position = START+Vector3.BACK*1.6
	await physics_frame
	await step_actor(ward_boss,1)
	expect(game.health==88 and is_equal_approx(ward_boss.cooldown,1.0),"Wards brute must retain its original melee damage and cooldown")
	ward_boss.active = false
	ward_boss.damage(1)
	expect(not ward_boss.active,"Shooting must not change the original Wards activation rules")
	ward_boss.collision_layer = 0
	game.field_mode = true
	game.spawn_enemy(0,START,0)
	var walker: CharacterBody3D = game.enemies.back()
	walker.set_physics_process(false)
	walker.active = true
	game.player.position = START+Vector3.BACK*12
	await physics_frame
	await step_actor(walker,12)
	expect(absf(walker.position.z-START.z-.76)<.10 and walker.sprint_time==0,"Ordinary Field infected must retain their original chase speed")
	walker.active = false
	print("CHECK: Wards brute movement/melee and ordinary Field infected unchanged")

func run() -> void:
	change_scene_to_file("res://night_field.tscn")
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	game.hud.hide()
	game.bot_run = true
	game.state = "run"
	for enemy in game.enemies:
		enemy.active = false
		enemy.set_physics_process(false)
	# A clear elevated platform isolates actual physics and rays from terrain slopes.
	solid(Vector3(0,49.5,150),Vector3(40,1,150))
	actual_relay = game.level.relay.anchor
	game.level.relay.anchor = START-Vector3(1.8,0,-3)
	game.spawn_enemy(0,START,3)
	boss = game.enemies.back()
	boss.set_physics_process(false)
	boss.visual = boss.parts.get_meta("infected_visual")
	expect(boss.hp==900,"Field boss health must stay 900")
	await check_sprints()
	await check_long_pursuit()
	await check_navigated_return()
	await check_sword()
	await check_interruptions()
	await check_other_enemies()
	reset_boss(2)
	await physics_frame
	await step_actor(boss,5)
	var drops: int = game.pickups.size()
	boss.damage(900)
	await step_actor(boss,30)
	expect(boss.dead and boss.swing_time<0 and boss.sprint_time==0 and game.health==100,"Death must cancel a pending sword hit and sprint")
	expect(game.pickups.size()==drops+1,"Boss must still produce its normal death pickup")
	if failures==0: print("PASS: Field boss extended pursuit, navigated return, sprint, sword, interruptions, death and Wards regression checks")
	game.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit(0 if failures==0 else 1)
