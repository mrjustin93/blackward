extends SceneTree
## Match mobile auto-fire to the real Field flame damage cone and real actors.
const Flamer := preload("res://field_flamer.gd")
var game: Node3D

func _initialize() -> void:
	call_deferred("run")

func aim_hit() -> Dictionary:
	var eye: Vector3 = game.camera.global_position
	return game.bullet_hit(PhysicsRayQueryParameters3D.create(eye,eye-game.camera.global_basis.z*Flamer.RANGE,11,[game.player.get_rid()]))

func auto_attempt() -> void:
	if game.fire_held(): game.shoot()

func settle() -> void:
	await physics_frame
	await physics_frame

func run() -> void:
	change_scene_to_file("res://night_field.tscn")
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	game.level.hares.set_suspended(true)
	for enemy in game.enemies: enemy.set_physics_process(false)
	game.player.position = Vector3(0,100,0)
	game.player.rotation = Vector3.ZERO
	game.camera.rotation = Vector3.ZERO
	game.capture_guard_until = 0
	game.touch_portrait = false
	game.activate_touch()
	game.weapon = 2
	game.ammo = [40,180,50]
	game.shot_cd = 0
	var eye: Vector3 = game.camera.global_position
	game.spawn_enemy(0,Vector3(0,eye.y-1.1,eye.z-6),0)
	var enemy: CharacterBody3D = game.enemies.back()
	enemy.set_physics_process(false)
	enemy.visible = true
	await settle()
	assert(aim_hit().get("collider")==enemy,"The sights must hit a real infected")
	assert(Flamer.can_hit(game,eye,Vector3.FORWARD,enemy))
	var hp: float = enemy.hp
	var fuel: int = game.ammo[2]
	auto_attempt()
	assert(enemy.hp==hp-17 and game.ammo[2]==fuel-1,"Real mobile flame fire consumes one fuel and damages a real enemy")

	# Capsule front is inside eight metres; its actual damage point is outside.
	enemy.position = Vector3(0,eye.y-1.1,eye.z-8.1)
	game.shot_cd = 0
	await physics_frame
	assert(aim_hit().get("collider")==enemy,"Range-edge case must still hit the capsule")
	assert(not Flamer.can_hit(game,eye,Vector3.FORWARD,enemy))
	hp = enemy.hp
	fuel = game.ammo[2]
	auto_attempt()
	assert(enemy.hp==hp and game.ammo[2]==fuel,"Capsule edges beyond flame damage range must not waste fuel")
	enemy.position.z = eye.z-7.9
	await physics_frame
	assert(Flamer.can_hit(game,eye,Vector3.FORWARD,enemy))
	auto_attempt()
	assert(enemy.hp==hp-17 and game.ammo[2]==fuel-1,"A damage point just within range must receive real flame damage")

	# Aim at the actual rig's head at close range, above the narrower chest cone.
	enemy.position = Vector3(0,eye.y-1.65,eye.z-.7)
	game.shot_cd = 0
	await physics_frame
	var view: Node3D = enemy.parts.get_meta("infected_visual")
	var rig: Skeleton3D = view.skeleton
	var bone := rig.find_bone("J_Bip_C_Head")
	assert(bone>=0)
	var pose := rig.global_transform*rig.get_bone_global_pose(bone)
	var head := pose.origin+pose.basis.y.normalized()*.09
	game.camera.look_at(head,Vector3.UP)
	await physics_frame
	var head_hit := aim_hit()
	assert(head_hit.get("collider")==enemy and head_hit.get("headshot",false),"A shot at the student's animated head must count as a headshot")
	assert(not Flamer.can_hit(game,eye,-game.camera.global_basis.z,enemy),"Close head ray must be outside the flame's chest cone")
	hp = enemy.hp
	fuel = game.ammo[2]
	auto_attempt()
	assert(enemy.hp==hp and game.ammo[2]==fuel,"A visible head outside the damage cone must not waste fuel")

	game.camera.rotation = Vector3.ZERO
	enemy.position = Vector3(0,eye.y-1.1,eye.z-6)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE
	collider.shape = box
	wall.add_child(collider)
	game.world.add_child(wall)
	wall.position = eye+Vector3.FORWARD*3
	await physics_frame
	assert(not Flamer.can_hit(game,eye,Vector3.FORWARD,enemy),"Cover must block the flame damage point")
	fuel = game.ammo[2]
	auto_attempt()
	assert(game.ammo[2]==fuel)
	wall.queue_free()
	enemy.position.x = 5
	await physics_frame

	# Hare hitboxes have no dead property; the resident owns death and damage.
	var hare = game.level.hares.residents[1]
	hare.body.position = eye+Vector3(0,-.3,-4)
	hare.player.pause()
	game.camera.rotation = Vector3.ZERO
	game.shot_cd = 0
	await physics_frame
	assert(aim_hit().get("collider")==hare.hitbox,"The real hare hitbox must be in the sights")
	assert(Flamer.can_hit(game,eye,Vector3.FORWARD,hare.hitbox))
	fuel = game.ammo[2]
	var kills: int = game.bunny_kills
	auto_attempt()
	assert(hare.dead and game.bunny_kills==kills+1 and game.ammo[2]==fuel-1,"Real hare damage must flow through its hitbox signal")
	assert(not Flamer.can_hit(game,eye,Vector3.FORWARD,hare.hitbox),"Dead hares must not be eligible flame targets")
	print("MOBILE FLAME PASS: real infected/hare damage, capsule range edge, actual head outside cone, cover and dead hare agreement")
	game.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()
