extends CharacterBody3D

var game: Node3D
var hp := 90.0
var burn_left := 0.
var burn_tick := .5
var burn_effect: CPUParticles3D
var speed := 3.5
var ward := 0
var kind := 0
var student_style := -1
var cooldown := 0.0
var age := 0.0
var active := false
var parts: Node3D
var limbs: Array[Node3D] = []
var blood_tick := -1
var stagger := 0.0
var stun_time := 0.0
var dead := false
var path_timer := 0.0
var route_direction := Vector3.ZERO
var visual: Node3D
var swing_time := -1.0
var returning_to_relay := false
var sprint_time := 0.0
var sprint_recovery := 0.0
const SWORD_RATE := 2.0
const STRIKE := .72/SWORD_RATE
const RECOVERED := 1.75/SWORD_RATE
const SWORD_COOLDOWN := .20
const SPRINT_SPEED := 8.0
const SPRINT_DURATION := .72
const SPRINT_RECOVERY := 1.05
const LEASH_REENGAGE_RANGE := 40.0
const LEASH_RETURN_RANGE := 55.0

func show_burn(on_fire: bool) -> void:
	if on_fire and not is_instance_valid(burn_effect):
		burn_effect = preload("res://field_flamer.gd").flames(self,Vector3.UP*(.35 if kind==1 else .94),.24)
	if is_instance_valid(burn_effect): burn_effect.emitting = on_fire

func ignite() -> void:
	burn_left = 3.
	show_burn(true)

func _physics_process(dt: float) -> void:
	if game.state != "run": return
	if visual == null: visual = parts.get_meta("infected_visual")
	if burn_left>0 and not dead:
		burn_left = maxf(0,burn_left-dt)
		burn_tick -= dt
		if burn_tick<=.0001:
			burn_tick += .5
			damage(4.)
		if burn_left==0:
			burn_tick = .5
			show_burn(false)
	if dead:
		if visual.advance_death(dt): set_physics_process(false)
		return
	if not active: return
	if stun_time > 0:
		swing_time = -1.0
		if game.field_mode and kind==3: stop_sprint()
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
	var target: CharacterBody3D = game.combat_target(global_position)
	var toward: Vector3 = target.global_position-global_position
	toward.y = 0
	var dist := toward.length()
	var swordsman: bool = game.field_mode and kind==3
	if swordsman: sprint_recovery = maxf(0,sprint_recovery-dt)
	if swordsman and return_to_relay(dt,target.position): return
	if swordsman and (swing_time>=0 or (dist<2.65 and cooldown<=0)):
		sword_attack(dt,toward,target)
		return
	if dist > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(toward.x, toward.z), dt*8)
	var dir := toward.normalized()
	path_timer -= dt
	if path_timer <= 0:
		path_timer = 0.16
		if dist<=2.0:
			route_direction = toward.normalized()
		elif game.field_mode:
			game.level.request_heading(self,target.global_position)
		else:
			route_direction = game.level.direction_to(global_position,target.global_position)
	dir = route_direction
	var movement_speed := chase_speed(dt,dist) if swordsman else speed
	velocity.x = dir.x*movement_speed*(0.25 if stagger > 0 else 1.0) if dist > 1.25 else 0.0
	velocity.z = dir.z*movement_speed*(0.25 if stagger > 0 else 1.0) if dist > 1.25 else 0.0
	velocity.y -= 22*dt
	move_and_slide()
	if not swordsman and dist < 2.6 and cooldown <= 0 and visual.reaction_left <= 0: visual.attack()
	visual.tick("move",dt,Vector2(velocity.x,velocity.z).length())
	if not swordsman and dist < 1.85 and cooldown <= 0 and absf(target.position.y-position.y) < 2:
		var query := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP, target.global_position+Vector3.UP, 5, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider == target:
			game.hurt_target(target,22 if kind == 2 else 12)
			cooldown = 1.0
			visual.attack()
func stop_sprint() -> void:
	if sprint_time>0: sprint_recovery = SPRINT_RECOVERY
	sprint_time = 0

func chase_speed(dt: float,dist: float) -> float:
	# Short bursts close distance; braking leaves a readable, committed sword wind-up.
	if sprint_time>0:
		sprint_time = maxf(0,sprint_time-dt)
		if sprint_time<=0:
			sprint_recovery = SPRINT_RECOVERY
		elif dist<3.15 or stagger>0:
			stop_sprint()
	elif sprint_recovery<=0 and stagger<=0 and dist>=4 and dist<=LEASH_RETURN_RANGE:
		sprint_time = SPRINT_DURATION
	return SPRINT_SPEED if sprint_time>0 else speed

func sword_attack(dt: float,toward: Vector3,target: CharacterBody3D) -> void:
	if swing_time<0:
		stop_sprint()
		swing_time = 0
		rotation.y = atan2(toward.x,toward.z)
		visual.react("field/Sword",SWORD_RATE,RECOVERED)
	var previous := swing_time
	swing_time += dt
	velocity.x = 0
	velocity.z = 0
	velocity.y -= 22*dt
	move_and_slide()
	visual.tick("strike",dt,0)
	if previous<STRIKE and swing_time>=STRIKE:
		var victim := to_local(target.global_position)
		if absf(victim.y)<2 and victim.z>0 and victim.z<2.85 and absf(victim.x)<.92:
			var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP,target.global_position+Vector3.UP,5,[get_rid()])
			if get_world_3d().direct_space_state.intersect_ray(ray).get("collider")==target:
				game.hurt_target(target,28)
	if swing_time>=RECOVERED:
		swing_time = -1
		cooldown = SWORD_COOLDOWN

func return_to_relay(dt: float,victim: Vector3) -> bool:
	var post: Vector3 = game.level.relay.anchor+Vector3(1.8,0,-3)
	var range_to_post := Vector2(victim.x-post.x,victim.z-post.z).length()
	# Keep the pursuit alive along the whole relay-to-chapel trail.
	if range_to_post<LEASH_REENGAGE_RANGE: returning_to_relay = false
	elif range_to_post>LEASH_RETURN_RANGE: returning_to_relay = true
	if not returning_to_relay: return false
	stop_sprint()
	if swing_time>=0: visual.reaction_left = 0
	swing_time = -1
	var delta := post-position
	delta.y = 0
	if delta.length()<.6:
		active = false
		returning_to_relay = false
		rotation.y = -PI*.70
		velocity = Vector3.ZERO
		visual.play_clip("Idle",1)
		return true
	path_timer -= dt
	if path_timer<=0:
		path_timer = .16
		game.level.request_heading(self,post)
	var heading := route_direction
	rotation.y = lerp_angle(rotation.y,atan2(heading.x,heading.z),minf(1,dt*5))
	velocity.x = heading.x*2.3
	velocity.z = heading.z*2.3
	velocity.y -= 22*dt
	move_and_slide()
	visual.tick("move",dt,2.3)
	return true

func damage(amount: float) -> void:
	if dead:
		return
	if visual == null: visual = parts.get_meta("infected_visual")
	hp -= amount
	if game.field_mode:
		active = true
		if kind==3: returning_to_relay = false
	if game.field_mode and (blood_tick != Engine.get_physics_frames() or hp<=0):
		blood_tick = Engine.get_physics_frames()
		var chest := global_position+Vector3.UP*(.64 if kind==1 else 1.25)
		game.level.blood.burst(chest,chest-game.camera.global_position,hp<=0,false)
	stagger = 0.18
	if game.field_mode and kind==3: stop_sprint()
	game.hit_confirm = 0.12
	if hp <= 0:
		dead = true
		burn_left = 0.
		show_burn(false)
		if game.field_mode and kind==3: swing_time = -1
		active = false
		collision_layer = 0
		collision_mask = 0
		game.kills += 1
		game.play_sound("death", -15)
		visual.die(game.enemies.find(self) if game.field_mode else 0)
		if not game.field_mode: game.add_stain(global_position+Vector3(0,0.02,0),0.7 if kind != 3 else 1.2)
		var supply := "ammo" if game.kills % 3 != 0 else "health"
		if game.field_mode and game.kills%5==0: supply = "battery"
		game.spawn_pickup(global_position+Vector3(0,0.4,0),supply)
	elif swing_time<0:
		visual.hit()
