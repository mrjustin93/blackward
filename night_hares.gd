extends Node3D
## Nearby hares stalk and bite, with occasional committed leaps. Story animals
## keep their first crossing; the rest defend a small area around their burrows.
const HARE := preload("res://assets/night_field/reed_hare.glb")
const ScopeTarget := preload("res://scope_target.gd")
const SITES := [
	Vector2(-6.65,21.6),Vector2(-2.4,19.0),Vector2(-13.15,13.3),
	Vector2(2.1,26.3),Vector2(-14.2,9.4),Vector2(-17.2,19.3),Vector2(-10.5,31.2),
	Vector2(6.8,16.5),Vector2(3.6,11.8),Vector2(-1.5,8.1),Vector2(8.8,29.7),
	Vector2(-24,13),Vector2(-22,17),Vector2(-25,27),Vector2(-20,30),
	Vector2(-18,24),Vector2(-12,34),Vector2(-7,16),Vector2(-3,24),
	Vector2(1,32),Vector2(11,21),Vector2(15,18),Vector2(18,26),
	Vector2(22,29),Vector2(24,24),Vector2(21,13),Vector2(14,10)]
const CROSSER := 4
const LOOKOUT := 66
const RELAY_PAIR := [0,5]
const WARNING_TIME := .44
const POUNCE_FLIGHT := .60
const AGGRO_RANGE := 7.0
const DISENGAGE_RANGE := 11.0
const HOME_LEASH := 15.0
const MAX_PURSUERS := 5
const MAX_ATTACKERS := 3
const BITE_WINDUP := .28
const BITE_DURATION := .68
const ATTACK_DAMAGE := 4.0
const OPENING_HOME := Vector2(-7.2,174.2)
const OPENING_TELL := .06
const OPENING_FLIGHT := .34
const LOOT_CHANCE := .10
class Hitbox extends StaticBody3D:
	signal struck(amount: float)
	func damage(amount: float) -> void:
		struck.emit(amount)

class Resident:
	var identity := -1
	var body: ScopeTarget
	var player: AnimationPlayer
	var home: Vector2
	var point: Vector2
	var start: Vector2
	var land: Vector2
	var destination: Vector2
	var progress := 1.0
	var duration := .5
	var wait := 0.0
	var running := false
	var height := .24
	var hitbox: Hitbox
	var dead := false
	var bit := false
	var recovery := 0.0
	var windup := 0.0
	var lunging := false
	var escape: Vector2
	var base_scale := 1.0
	var engaged := false
	var story_route := false
	var bite_time := 0.0
	var leap_decision := 0.0
	var lost_sight := 0.0
	var eyes: Array[Sprite3D] = []
	var dead_visuals_applied := false
	var live_surfaces := []
	var fall: Tween
	var opening_leap := false
	var flight_start: Vector3
	var flight_end: Vector3
	var opening_height := 1.35
	var opening_yaw := 0.0

var ground: Node3D
var residents: Array[Resident] = []
var rng := RandomNumberGenerator.new()
var crossing := false
var lookout_fled := false
var opening_spent := false
var loot_rng := RandomNumberGenerator.new()
var relay_flight := false
var surprise := RandomNumberGenerator.new()
var lunge_cooldown := 0.0
var attack_cooldown := 0.0
var suspended := false
var movement_probe := SphereShape3D.new()
var game: Node3D
var rasp := AudioStreamPlayer3D.new()
var scuff := AudioStreamPlayer3D.new()
var eye_glint := GradientTexture2D.new()

func build(terrain: Node3D,owner_game: Node3D) -> void:
	game = owner_game
	ground = terrain
	movement_probe.radius = .27
	rng.seed = 53910
	eye_glint.width = 32
	eye_glint.height = 32
	eye_glint.fill = GradientTexture2D.FILL_RADIAL
	eye_glint.fill_from = Vector2(.5,.5)
	eye_glint.fill_to = Vector2(1,.5)
	var glow := Gradient.new()
	glow.offsets = PackedFloat32Array([0,.28,.54,1])
	glow.colors = PackedColorArray([Color(.85,.025,.012,.85),Color(.59,.012,.006,.55),Color(.36,0,0,.08),Color(.3,0,0,0)])
	eye_glint.gradient = glow
	surprise.randomize()
	loot_rng.randomize()
	rasp.bus = "Effects"
	scuff.bus = "Effects"
	add_child(rasp)
	rasp.stream = preload("res://audio/night_field/hare-rasp.wav")
	rasp.volume_db = -10.5
	rasp.unit_size = 1.55
	rasp.max_distance = 9
	add_child(scuff)
	scuff.stream = preload("res://audio/night_field/field-step.wav")
	scuff.volume_db = -15
	scuff.unit_size = 3.3
	var sites := SITES.duplicate()
	for band in 10:
		var center := Vector2(0,40.0+band*16.5)
		for i in 4:
			sites.append(center+Vector2(-27+i*17+rng.randf_range(-3,3),rng.randf_range(-4,4)))
	# Append companions so checkpoints keep the original residents' identities.
	for band in 8:
		var burrow: Vector2 = sites[SITES.size()+band*4+1]
		sites.append(burrow+Vector2(2.4,1.6))
		sites.append(burrow+Vector2(-1.8,-2.2))
	var dim_eyes := {}
	for i in sites.size():
		var hare := Resident.new()
		hare.identity = i
		var model := HARE.instantiate()
		model.set_script(ScopeTarget)
		hare.body = model as ScopeTarget
		add_child(hare.body)
		for mesh: MeshInstance3D in hare.body.find_children("*","MeshInstance3D",true,false):
			for surface in mesh.mesh.get_surface_count():
				var original := mesh.get_active_material(surface) as BaseMaterial3D
				if original==null or not original.emission_enabled: continue
				if not dim_eyes.has(original):
					var dim := original.duplicate() as BaseMaterial3D
					dim.emission = Color(.65,.009,.004)
					dim.emission_energy_multiplier = .30
					dim_eyes[original] = dim
				mesh.set_surface_override_material(surface,dim_eyes[original])
		var head := hare.body.find_child("Skull",true,false)
		for side: float in [-1.,1.]:
			var eye := Sprite3D.new()
			eye.texture = eye_glint
			eye.pixel_size = .0015
			eye.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.add_child(eye)
			eye.position = Vector3(side*.101,.077,-.141)
			hare.eyes.append(eye)
		hare.player = hare.body.find_child("AnimationPlayer",true,false) as AnimationPlayer
		hare.player.get_animation("Listen").loop_mode = Animation.LOOP_LINEAR
		hare.player.play("Listen")
		hare.player.seek(rng.randf_range(.1,3),true)
		hare.home = sites[i]
		if i==LOOKOUT: hare.home = OPENING_HOME
		elif hare.home.distance_squared_to(OPENING_HOME)<81: hare.home.x -= 13
		hare.point = hare.home
		hare.body.position = on_ground(hare.point)
		hare.base_scale = 1.28*[1.12,.90,1.06,.94,1.13][i%5]
		hare.body.scale = Vector3.ONE*hare.base_scale
		hare.body.rotation.y = PI + rng.randf_range(-.45,.45)
		hare.wait = rng.randf_range(4.6,12.0)
		hare.leap_decision = 0.0
		hare.hitbox = Hitbox.new()
		hare.hitbox.collision_layer = 8
		hare.hitbox.collision_mask = 0
		hare.body.add_child(hare.hitbox)
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(.46,.58,.75)
		collider.shape = shape
		collider.position.y = .30
		hare.hitbox.add_child(collider)
		hare.hitbox.struck.connect(hit_hare.bind(hare))
		residents.append(hare)

func hit_hare(amount: float,hare: Resident) -> void:
	if hare.dead or amount<=0: return
	game.bunny_kills += 1
	apply_dead_visuals(hare)
	# Exactly one independent roll per kill, including misses. Guest/restore
	# death visuals never consume this stream or create duplicate supplies.
	var roll := loot_rng.randf()
	if roll<LOOT_CHANCE:
		var drop := on_ground(hare.point)
		drop.y = ground.elevation(drop)+.4
		game.spawn_pickup(drop,"health" if roll<LOOT_CHANCE/3.0 else "ammo")
	var impact := hare.body.global_position+Vector3.UP*.30
	game.level.blood.burst(impact,impact-game.camera.global_position,true,true)
	game.hit_confirm = .12
	var fall := create_tween().set_parallel(true)
	hare.fall = fall
	fall.tween_property(hare.body,"rotation:z",1.4,.17)
	fall.tween_property(hare.body,"position:y",on_ground(hare.point).y+.13,.22)

func cancel_attack(hare: Resident) -> void:
	hare.opening_leap = false
	hare.windup = 0.0
	hare.bite_time = 0.0
	hare.lunging = false
	hare.running = false
	hare.story_route = false
	hare.bit = true
	hare.body.scale = Vector3.ONE*hare.base_scale

func apply_dead_visuals(hare: Resident) -> void:
	# Both the billboard glints and two GLB eye surfaces emit light. Surface
	# overrides belong to this instance, so surviving hares retain their eyes.
	hare.dead = true
	if hare.identity==LOOKOUT:
		opening_spent = true
		lookout_fled = true
	hare.engaged = false
	cancel_attack(hare)
	hare.hitbox.collision_layer = 0
	hare.player.pause()
	hare.player.active = false
	if hare.dead_visuals_applied: return
	hare.dead_visuals_applied = true
	# Restore the live materials before saving the eyes for a later revive.
	hare.body.set_scope_highlight(hare.body.scope_views, false)
	for eye in hare.eyes: eye.hide()
	for mesh: MeshInstance3D in hare.body.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as BaseMaterial3D
			if original==null or not original.emission_enabled: continue
			hare.live_surfaces.append([mesh,surface,original])
			var dead_eye := original.duplicate() as BaseMaterial3D
			dead_eye.emission_enabled = false
			dead_eye.emission = Color.BLACK
			dead_eye.emission_energy_multiplier = 0.0
			dead_eye.albedo_color = Color(.075,.065,.055,original.albedo_color.a)
			mesh.set_surface_override_material(surface,dead_eye)

func revive(hare: Resident) -> void:
	if not hare.dead: return
	if hare.fall: hare.fall.kill()
	for entry in hare.live_surfaces: entry[0].set_surface_override_material(entry[1],entry[2])
	hare.live_surfaces.clear()
	hare.dead = false
	hare.dead_visuals_applied = false
	hare.body.show()
	hare.body.rotation.z = 0
	hare.point = hare.home
	hare.hitbox.collision_layer = 8
	for eye in hare.eyes: eye.show()
	stop_bound(hare)
	hare.player.active = not suspended
	hare.recovery = 1.

func on_ground(p: Vector2) -> Vector3:
	var v := Vector3(p.x,0,p.y)
	v.y = ground.elevation(v)+.007
	return v

func line_clear(from: Vector2,to: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(on_ground(from)+Vector3.UP*.42,on_ground(to)+Vector3.UP*.42,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func movement_clear(from: Vector3,to: Vector3) -> bool:
	# Sweep a body-width volume, including during flight, instead of allowing
	# the animated Node3D to pass through a fence, gravestone or wall.
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = movement_probe
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY,from+Vector3.UP*.35)
	query.motion = to-from
	var fractions := get_world_3d().direct_space_state.cast_motion(query)
	if not fractions.is_empty() and fractions[0]<.999: return false
	query.transform.origin = to+Vector3.UP*.35
	query.motion = Vector3.ZERO
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func story_waiting(hare: Resident) -> bool:
	return hare.story_route or (hare.identity==CROSSER and not crossing) or (hare.identity in RELAY_PAIR and not relay_flight) or (hare.identity==LOOKOUT and not lookout_fled)

func attack_slots_available() -> bool:
	if attack_cooldown>0: return false
	var active := 0
	for hare in residents:
		if not hare.dead and (hare.windup>0 or hare.lunging or hare.bite_time>0): active += 1
	return active<MAX_ATTACKERS

func stop_bound(hare: Resident) -> void:
	hare.running = false
	hare.player.speed_scale = 1.0
	hare.player.play("Listen",.10)
	hare.body.position = on_ground(hare.point)

func next_bound(hare: Resident) -> void:
	var delta := hare.destination-hare.point
	if delta.length()<.15:
		hare.story_route = false
		stop_bound(hare)
		hare.wait = rng.randf_range(3.5,8)
		return
	hare.start = hare.point
	var length := minf(delta.length(),rng.randf_range(.88,1.45))
	hare.land = hare.start+delta.normalized()*length
	if not movement_clear(on_ground(hare.start),on_ground(hare.land)):
		# A short side step gets around small props without homing through them.
		var found := false
		for angle: float in [.75,-.75,1.3,-1.3]:
			var alternate := hare.start+delta.normalized().rotated(angle)*minf(length,.85)
			if movement_clear(on_ground(hare.start),on_ground(alternate)):
				hare.land = alternate
				found = true
				break
		if not found:
			hare.story_route = false
			stop_bound(hare)
			hare.wait = .35
			return
	hare.duration = .32+length*.115
	hare.height = .11+length*.16
	hare.progress = 0.0
	hare.player.speed_scale = .52/hare.duration
	hare.player.play("Bound",.04)
	hare.player.seek(0,true)

func run_to(hare: Resident, to: Vector2) -> void:
	if hare.dead or suspended: return
	hare.destination = to
	hare.running = true
	next_bound(hare)

func update(dt: float, viewer: Vector3) -> void:
	if suspended: return
	lunge_cooldown = maxf(0.0,lunge_cooldown-dt)
	attack_cooldown = maxf(0.0,attack_cooldown-dt)
	var observer := Vector2(viewer.x,viewer.z)
	var pursuers := 0
	for hare in residents:
		if hare.dead: continue
		if hare.engaged and (hare.point.distance_to(observer)>DISENGAGE_RANGE or hare.point.distance_to(hare.home)>HOME_LEASH):
			hare.engaged = false
			if not hare.lunging and hare.windup<=0 and hare.bite_time<=0: run_to(hare,hare.home)
		if hare.engaged: pursuers += 1
	for i in residents.size():
		var hare := residents[i]
		if hare.dead: continue
		hare.player.active = hare.point.distance_squared_to(observer)<1024
		if not hare.player.active: continue
		hare.recovery = maxf(0,hare.recovery-dt)
		hare.leap_decision = maxf(0,hare.leap_decision-dt)
		var distance := hare.point.distance_to(observer)
		if not hare.engaged and not story_waiting(hare) and distance<AGGRO_RANGE and hare.home.distance_to(observer)<HOME_LEASH and pursuers<MAX_PURSUERS and line_clear(hare.point,observer):
			hare.engaged = true
			hare.lost_sight = 0.0
			hare.wait = 0.0
			pursuers += 1
		if hare.bite_time>0:
			hare.bite_time = maxf(0.0,hare.bite_time-dt)
			if not hare.bit and hare.bite_time<=BITE_DURATION-BITE_WINDUP:
				hare.bit = true
				try_bite(hare,viewer,.95)
			if hare.bite_time<=0: stop_bound(hare)
			continue
		if hare.windup>0:
			hare.windup = maxf(0.0,hare.windup-dt)
			var squash := 1.0-hare.windup/(OPENING_TELL if hare.opening_leap else WARNING_TIME)
			hare.body.scale = Vector3(1.0+squash*.09,1.0-squash*.21,1.0+squash*.12)*hare.base_scale
			if hare.windup<=0:
				if line_clear(hare.point,hare.land): launch(hare)
				else:
					cancel_attack(hare)
					stop_bound(hare)
			continue
		if hare.running:
			hare.progress = minf(1.0,hare.progress+dt/hare.duration)
			var t := hare.progress
			var next_point := hare.start.lerp(hare.land,t)
			var flight_base := hare.flight_start.lerp(hare.flight_end,t) if hare.lunging else on_ground(next_point)
			var next_position := flight_base+Vector3.UP*(4.0*t*(1.0-t)*hare.height)
			if not movement_clear(hare.body.position,next_position):
				cancel_attack(hare)
				stop_bound(hare)
				hare.wait = .35
				continue
			hare.point = next_point
			var travel := hare.land-hare.start
			var yaw := hare.opening_yaw if hare.opening_leap else atan2(-travel.x,-travel.y)
			hare.body.rotation.y = lerp_angle(hare.body.rotation.y,yaw,1.0-exp(-dt*19))
			hare.body.position = next_position
			if hare.lunging:
				var teeth := hare.body.position+Vector3.UP*.3
				rasp.position = teeth
				if not hare.bit and try_bite(hare,viewer,.57): hare.bit = true
			if t>=1.0:
				if hare.lunging:
					scuff.position = hare.body.position
					scuff.pitch_scale = .78
					scuff.play()
					hare.lunging = false
					hare.opening_leap = false
					run_to(hare,hare.escape)
				else:
					# Re-evaluate the player at each short bound, not on every frame
					# of a leap. Leap landings stay fixed and can be dodged.
					if hare.engaged: stop_bound(hare)
					else: next_bound(hare)
			continue
		if distance>21: continue
		hare.wait -= dt
		if distance<8.0 and distance>2.7:
			var toward := observer-hare.point
			hare.body.rotation.y = lerp_angle(hare.body.rotation.y,atan2(-toward.x,-toward.y),1-exp(-dt*1.7))
		# Keep the return animal near its grass pocket until the power comes on.
		if hare.identity==CROSSER and not crossing: continue
		if hare.identity==LOOKOUT and not lookout_fled: continue
		if hare.identity in RELAY_PAIR and not relay_flight: continue
		if hare.engaged:
			if not line_clear(hare.point,observer):
				hare.lost_sight += dt
				if hare.lost_sight>1.2:
					hare.engaged = false
					pursuers -= 1
					run_to(hare,hare.home)
				continue
			hare.lost_sight = 0.0
			if hare.recovery<=0 and attack_slots_available():
				if distance<.85:
					start_bite(hare,observer)
					continue
				if distance>=1.1 and distance<5.0 and lunge_cooldown<=0 and hare.leap_decision<=0:
					hare.leap_decision = rng.randf_range(.55,1.0)
					if surprise.randf()<.72:
						var velocity: Vector3 = game.level.actor.velocity
						var lead := Vector2(velocity.x,velocity.z)*(WARNING_TIME+POUNCE_FLIGHT*.5)
						threaten(hare,observer+lead.limit_length(3.0))
						continue
			if distance>.72 and hare.wait<=0:
				var toward := (observer-hare.point).normalized()
				run_to(hare,observer-toward*.62)
			continue
		if hare.wait<0 and distance>5.5:
			var target := hare.home+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.8,2.1)
			run_to(hare,target)

func try_bite(hare: Resident, viewer: Vector3, reach: float) -> bool:
	if hare.dead or suspended: return false
	var teeth := hare.body.position+Vector3.UP*.3
	var high := 1.0 if game.crouched else 1.8
	var target := viewer+Vector3.UP*clampf(teeth.y-viewer.y,.2,high)
	if teeth.distance_to(target)>reach: return false
	var ray := PhysicsRayQueryParameters3D.create(teeth,target+Vector3.UP*.001,1)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return false
	game.hurt_target(game.level.actor,ATTACK_DAMAGE)
	return true

func start_bite(hare: Resident, observer: Vector2) -> void:
	if hare.dead or suspended: return
	var toward := observer-hare.point
	hare.body.rotation.y = atan2(-toward.x,-toward.y)
	hare.running = false
	hare.bite_time = BITE_DURATION
	hare.bit = false
	hare.recovery = 1.1
	attack_cooldown = .22
	hare.player.speed_scale = 1.35
	hare.player.play("Coil",.05)
	rasp.position = hare.body.position+Vector3.UP*.3
	rasp.pitch_scale = rng.randf_range(1.02,1.12)
	rasp.play()

func threaten(hare: Resident, observer: Vector2) -> void:
	if hare.dead or suspended or not line_clear(hare.point,observer): return
	# Commit to a landing point before the wind-up. Stepping aside works.
	var toward := (observer-hare.point).normalized()
	var flank := Vector2(-toward.y,toward.x)*(-1 if surprise.randf()<.5 else 1)
	# Cross the predicted player position at the apex, then land beyond it.
	hare.land = observer+(observer-hare.point)
	hare.escape = hare.land+toward*1.5+flank*2.7
	hare.body.rotation.y = atan2(-toward.x,-toward.y)
	hare.windup = WARNING_TIME
	hare.player.play("Coil",.055)
	hare.bit = false
	hare.running = false
	hare.recovery = 2.1
	lunge_cooldown = .75
	attack_cooldown = .22
	scuff.position = hare.body.position
	scuff.pitch_scale = 1.37
	scuff.play()

func launch(hare: Resident) -> void:
	if hare.dead or suspended: return
	hare.start = hare.point
	hare.running = true
	hare.lunging = true
	hare.duration = OPENING_FLIGHT if hare.opening_leap else POUNCE_FLIGHT
	hare.progress = 0.0
	hare.flight_start = on_ground(hare.start)
	hare.flight_end = on_ground(hare.land)
	var middle_ground := (hare.flight_start.y+hare.flight_end.y)*.5
	var face_y := on_ground(hare.start.lerp(hare.land,.5)).y+(.85 if game.crouched else 1.48)
	hare.height = hare.opening_height if hare.opening_leap else maxf(.55,face_y-middle_ground)
	rasp.position = hare.body.position+Vector3.UP*.3
	rasp.pitch_scale = rng.randf_range(.92,1.04)
	rasp.play()
	hare.body.scale = Vector3.ONE*hare.base_scale
	hare.player.speed_scale = .52/hare.duration
	hare.player.play("Bound",.045)
	hare.player.seek(0,true)

func cross_trail() -> void:
	if crossing: return
	crossing = true
	var hare := residents[CROSSER]
	if hare.dead: return
	hare.story_route = true
	run_to(hare,Vector2(-6.1,10.8))
	scuff.position = hare.body.position
	scuff.play()

func flee_relay(origin: Vector3) -> void:
	if relay_flight: return
	relay_flight = true
	for index: int in RELAY_PAIR:
		var hare := residents[index]
		if hare.dead: continue
		hare.story_route = true
		var away := (hare.point-Vector2(origin.x,origin.z)).normalized()
		run_to(hare,hare.point+away*6)

func set_suspended(value: bool) -> void:
	suspended = value
	for hare in residents:
		if value and not hare.dead and (hare.windup>0 or hare.lunging or hare.bite_time>0):
			cancel_attack(hare)
			stop_bound(hare)
			hare.recovery = maxf(hare.recovery,1.0)
		hare.player.active = not value and not hare.dead
	scuff.stream_paused = value
	rasp.stream_paused = value

func try_opening_scare(viewer: Vector3) -> bool:
	if suspended or opening_spent or game.state!="run" or game.health<=0: return false
	# A few forward steps from spawn, not merely moving sideways/backwards.
	if viewer.z>177.0 or viewer.z<172.0 or absf(viewer.x+8.0)>4.5: return false
	var hare: Resident
	for resident in residents:
		if resident.identity==LOOKOUT:
			hare = resident
			break
	if hare==null or hare.dead or not attack_slots_available(): return false
	var observer := Vector2(viewer.x,viewer.z)
	var distance := hare.point.distance_to(observer)
	if distance<1.6 or distance>4.8 or not line_clear(hare.point,observer): return false
	var pursuers := 0
	for resident in residents:
		if not resident.dead and resident.engaged: pursuers += 1
	if pursuers>=MAX_PURSUERS: return false
	opening_spent = true
	lookout_fled = true
	hare.engaged = true
	hare.opening_leap = true
	# Predict the face once, then pass just beside it. The short lead catches
	# forward movement; a changed direction dodges without any camera control.
	var velocity: Vector3 = game.level.actor.velocity
	var lead := (Vector2(velocity.x,velocity.z)*(OPENING_TELL+OPENING_FLIGHT*.5)).limit_length(2.4)
	var approach := (observer-hare.point).normalized()
	var face_point := observer+lead+Vector2(-approach.y,approach.x)*.42
	var travel := face_point-hare.point
	hare.land = face_point+travel
	hare.escape = hare.land+travel.normalized()*1.8
	var middle_ground := (on_ground(hare.point).y+on_ground(hare.land).y)*.5
	hare.opening_height = maxf(.8,viewer.y+1.35-middle_ground)
	hare.opening_yaw = atan2(-approach.x,-approach.y)
	hare.body.rotation.y = hare.opening_yaw
	hare.windup = OPENING_TELL
	hare.player.play("Coil",.04)
	hare.bit = false
	hare.running = false
	hare.recovery = 2.1
	lunge_cooldown = .75
	attack_cooldown = .22
	return true

func save_encounter_state() -> Dictionary:
	# A string preserves the RNG's full 64 bits even if saved through JSON.
	return {"opening_spent":opening_spent,"loot_state":str(loot_rng.state)}

func restore_encounter_state(saved: Dictionary) -> void:
	var actor_position: Vector3 = game.level.actor.position
	var outside_opening := actor_position.z<172.0 or actor_position.z>182.0 or absf(actor_position.x+8.0)>6.0
	opening_spent = bool(saved.get("opening_spent",false)) or outside_opening
	lookout_fled = lookout_fled or opening_spent
	if saved.has("loot_state"): loot_rng.state = int(saved.loot_state)
	for hare in residents:
		if hare.opening_leap:
			cancel_attack(hare)
			stop_bound(hare)
			# A consumed opening leap is never reconstructed from a checkpoint.
			hare.recovery = 1.0
