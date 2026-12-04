extends CharacterBody3D

var game: Node3D
var hp := 90.0
var speed := 3.5
var ward := 0
var kind := 0
var cooldown := 0.0
var age := 0.0
var active := false
var parts: Node3D
var limbs: Array[Node3D] = []
var stagger := 0.0
var stun_time := 0.0
var dead := false
var path_timer := 0.0
var route_direction := Vector3.ZERO
var visual: Node3D

func _physics_process(dt: float) -> void:
	if game.state != "run": return
	if visual == null: visual = parts.get_meta("infected_visual")
	if dead:
		if visual.advance_death(dt): set_physics_process(false)
		return
	if not active: return
	if stun_time > 0:
		stun_time = maxf(0,stun_time-dt)
		visual.tick("stun",dt,0)
		velocity.x = 0
		velocity.z = 0
		velocity.y -= 22*dt
		move_and_slide()
		return
	age += dt
	cooldown -= dt
	stagger = maxf(0, stagger-dt)
	var toward: Vector3 = game.player.global_position-global_position
	toward.y = 0
	var dist := toward.length()
	if dist > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(toward.x, toward.z), dt*8)
	var dir := toward.normalized()
	path_timer -= dt
	if path_timer <= 0:
		path_timer = 0.16
		route_direction = game.level.direction_to(global_position,game.player.global_position) if dist > 2.0 else toward.normalized()
	dir = route_direction
	velocity.x = dir.x*speed*(0.25 if stagger > 0 else 1.0) if dist > 1.25 else 0.0
	velocity.z = dir.z*speed*(0.25 if stagger > 0 else 1.0) if dist > 1.25 else 0.0
	velocity.y -= 22*dt
	move_and_slide()
	if dist < 2.6 and cooldown <= 0 and visual.reaction_left <= 0: visual.attack()
	visual.tick("move",dt,Vector2(velocity.x,velocity.z).length())
	if dist < 1.85 and cooldown <= 0 and absf(game.player.position.y-position.y) < 2:
		var query := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP, game.player.global_position+Vector3.UP, 5, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider == game.player:
			game.hurt(22 if kind == 2 else 12)
			cooldown = 1.0
			visual.attack()

func damage(amount: float) -> void:
	if dead:
		return
	if visual == null: visual = parts.get_meta("infected_visual")
	hp -= amount
	stagger = 0.18
	game.hit_confirm = 0.12
	if hp <= 0:
		dead = true
		active = false
		collision_layer = 0
		collision_mask = 0
		game.kills += 1
		game.play_sound("death", -15)
		visual.die()
		game.add_stain(global_position+Vector3(0,0.02,0),0.7 if kind != 3 else 1.2)
		game.spawn_pickup(global_position+Vector3(0,0.4,0), "ammo" if game.kills % 3 != 0 else "health")
	else:
		visual.hit()
