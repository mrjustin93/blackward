extends SceneTree

var game: Node3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.state = "run"
	game.health = 10000
	await physics_frame
	await physics_frame
	for r: Dictionary in game.level.rooms:
		var origin: Vector3 = game.level.cell_to_world(r.entry)+Vector3.UP*1.2
		var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+Vector3.UP*4,1))
		assert(not hit.is_empty() and hit.position.y <= 2.9,"All entry spaces must have low physical ceilings")
	print("ENCLOSURE PASS: all ten entry spaces have physical ceilings below 2.9 metres.")
	assert(game.set_crouch(true))
	var low_ceiling: MeshInstance3D = game.box(game.world,game.player.position+Vector3(0,1.5,0),Vector3(1.6,0.2,1.6),game.materials.dark,true)
	await physics_frame
	await physics_frame
	assert(not game.set_crouch(false) and game.crouched,"Cannot stand inside a low obstruction")
	low_ceiling.queue_free()
	await physics_frame
	await physics_frame
	assert(game.set_crouch(false) and not game.crouched)
	print("CROUCH PASS: real capsule resizing and safe standing clearance.")
	var target: CharacterBody3D = game.enemies[0]
	for e in game.enemies: e.active = false
	target.active = true
	target.speed = 0
	target.cooldown = 999
	target.hp = 1000
	target.global_position = game.player.global_position+Vector3(0,0,-2)
	await physics_frame
	await physics_frame
	game.ability_index = 1
	game.ability_cd = 0
	game.execute_ability()
	assert(target.hp == 970 and target.stun_time > 1.9,"Neural Pulse must damage and stun a visible infected")
	assert(game.ability_cd == 8 and game.ability_charge() == 0)
	game.cycle_ability()
	assert(game.ability_cd == 8,"Cycling cannot reset ability recharge")
	game.execute_ability()
	assert(game.ability_cd == 8)
	game.update_powers(4)
	assert(absf(game.ability_charge()-0.5) < 0.01)
	game.ability_cd = 0
	game.health = 20
	game.execute_ability()
	assert(game.health == 50 and game.ability_cd == 12,"Field Patch heals thirty health")
	game.health = 10000
	print("ABILITY PASS: damage/stun pulse, field patch, shared recharge and charge fraction.")
	target.hp = 1000
	target.stun_time = 0
	game.grenade_cd = 0
	game.grenade_index = 0
	var grenade: RigidBody3D = game.throw_grenade()
	assert(grenade != null and grenade.kind == 0 and game.grenade_cd == 6)
	assert(game.throw_grenade() == null,"No duplicate throw before recharge")
	game.cycle_grenade()
	assert(game.grenade_index == 1 and game.grenade_cd == 6,"Grenade type cycling preserves shared recharge")
	grenade.global_position = target.global_position+Vector3(0,0.3,0.5)
	grenade.linear_velocity = Vector3.ZERO
	game.pause_run()
	var before_fuse: float = grenade.age
	var before_ability: float = game.ability_cd
	var before_grenade: float = game.grenade_cd
	await create_timer(0.15).timeout
	assert(grenade.age == before_fuse and game.ability_cd == before_ability and game.grenade_cd == before_grenade,"Pause must freeze fuses and recharge")
	game.pause_run()
	await create_timer(1.3).timeout
	assert(not is_instance_valid(grenade) and target.hp <= 850,"Thrown frag must physically fuse and deal area damage")
	print("GRENADE PASS: thrown projectile, frag fuse/damage, shared recharge and pause-safe fuse/recharge.")
	target.stun_time = 0
	var old_hp: float = target.hp
	game.detonate_grenade(target.position+Vector3.UP*0.3,1)
	assert(target.hp == old_hp-55 and target.stun_time >= 3.4,"Shock must damage and stun")
	old_hp = target.hp
	game.detonate_grenade(target.position+Vector3.UP*0.3,2)
	await create_timer(0.6).timeout
	assert(target.hp < old_hp-35,"Incendiary must continue burning after initial damage")
	var wall_pos: Vector3 = (game.player.position+target.position)*0.5+Vector3.UP
	var blocker: MeshInstance3D = game.box(game.world,wall_pos,Vector3(1.5,2.0,0.15),game.materials.wall,true)
	await physics_frame
	await physics_frame
	old_hp = target.hp
	game.blast_area(game.player.position+Vector3.UP,5.0,100,0)
	assert(target.hp == old_hp,"Area damage must respect solid walls")
	blocker.queue_free()
	print("EFFECTS PASS: shock stun, persistent incendiary damage and wall-blocked area damage.")
	game.state = "menu"
	await create_timer(0.7).timeout
	game.queue_free()
	await process_frame
	await process_frame
	print("ALL NEW MECHANICS CHECKS PASSED.")
	quit()
