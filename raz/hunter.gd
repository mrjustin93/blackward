extends CharacterBody3D
## Host-simulated. A guest only animates poses and effects from sync().
const ROUTES = preload("res://raz/hunter_routes.gd")
const BLOOD = preload("res://field_blood.gd")
const FOREST := 110.
const CHANGE_AT := 13.
const CHANGE_LENGTH := 2.4
const HEALTH := {"brute":190., "wolf":340., "police":265., "drunk":72., "meth":43., "ghost":1.}
const HEIGHT := {"brute":2.15,"wolf":2.22,"police":1.94,"drunk":1.82,"meth":1.72,"ghost":2.15}
const STRIDE := {"brute":4.9,"wolf":9.1,"police":3.7,"drunk":3.1,"meth":4.3,"ghost":6.4}
const HIT := {"brute":21., "wolf":26., "police":17., "drunk":12., "meth":9., "ghost":5.}
var game
var kind := ""
var hp := 0.
var max_hp := 0.
var active := true
var dead := false
var boss := false
var stun_time := 0.
var burn_left := 0.
var burn_tick := .5
var boost := 0.
var age := 0.
var approaching := false
var change := 0.
var attack := 0.
var feeding := false
var transforming := false
var speed := 0.
var visual
var torso := CollisionShape3D.new()
var victim: CharacterBody3D
var prey: CharacterBody3D
var haunted: CharacterBody3D
var lair: Vector3
var strike := ""
var cooldown := 0.
var scan := 0.
var hunger := 0.
var charge := 0.
var spark := 0.
var bolt_target := Vector3.ZERO
var burst := 0.
var sprint_cd := 0.
var turn := 0.
var fire: CPUParticles3D
var bolt: MeshInstance3D
var light: OmniLight3D
var path := PackedVector2Array()
var step := 0
var path_goal := Vector3.INF
var rethink := 0.
var direct := true
var snared := 0.
var scope_views := 0
static var heat: ShaderMaterial
var remote_id := 0
var remote_pos := Vector3.ZERO
var remote_yaw := 0.
var remote_attack := 0.
var remote_change := 0.
var cue := 0
var cue_key := ""
var cue_pitch := 1.

func setup(arena, species: String) -> void:
	game = arena
	collision_layer = 2
	collision_mask = 7
	floor_snap_length = .45
	floor_max_angle = 1.
	add_child(torso)
	turn = randf()*TAU
	sprint_cd = randf_range(.3,1.6)
	set_form(species)
	hp = max_hp

func set_form(species: String) -> void:
	kind = species
	max_hp = HEALTH[kind]*(4. if boss else 1.)
	var shape := CapsuleShape3D.new()
	shape.radius = .44 if kind in ["wolf","brute"] else .34
	shape.height = HEIGHT[kind]
	torso.shape = shape
	torso.scale = Vector3.ONE*(1.13 if boss else 1.)
	torso.position.y = shape.height*.5*torso.scale.y
	if kind=="ghost":
		collision_mask = 0
		collision_layer = 0
	if visual != null:
		visual.queue_free()
	visual = load("res://raz/creature.gd").new()
	add_child(visual)
	visual.configure(kind)

func elite() -> void:
	if boss or kind=="ghost": return
	boss = true
	max_hp *= 4.
	hp *= 4.
	visual.scale = Vector3.ONE*1.13
	torso.scale = visual.scale
	torso.position.y *= 1.13

func sound(key: String, pitch: float) -> void:
	cue += 1
	cue_key = key
	cue_pitch = pitch
	local_sound()

func local_sound() -> void:
	if not ("sounds" in game) or not game.sounds.has(cue_key): return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = game.sounds[cue_key]
	voice.pitch_scale = cue_pitch
	voice.volume_db = -10.
	voice.unit_size = 6.
	voice.max_distance = 48.
	voice.bus = "Effects"
	game.add_child(voice)
	voice.global_position = global_position + Vector3.UP
	voice.finished.connect(voice.queue_free)
	voice.play()

func blood(fatal: bool) -> void:
	var fx = game.get_node_or_null("RazBlood")
	if not fx:
		fx = BLOOD.new()
		fx.name = "RazBlood"
		game.add_child(fx)
	fx.burst(global_position+Vector3.UP*torso.position.y,global_basis.z,fatal,kind=="meth")

func damage(amount: float) -> void:
	if dead or kind=="ghost" or amount<=0.: return
	hp = maxf(0.,hp-amount)
	dead = hp<=0.
	blood(dead)
	if dead:
		active = false
		collision_layer = 0
		collision_mask = 0
		game.slain(self)
	elif visual.has_method("hit"):
		visual.hit()

class Remains extends Node3D:
	var rig
	var progress := 0.
	var life := 0.
	func _process(dt: float) -> void:
		life += dt
		if life<2.1: rig.animate(0.,0.,progress,false,dt)
		if life>4.: position.y -= dt*1.8
		if life>5.4: queue_free()

func fall() -> void:
	if kind=="ghost" or not is_instance_valid(visual): return
	if remote_id!=0: blood(true)
	var body := Remains.new()
	get_parent().add_child(body)
	body.global_transform = global_transform
	body.progress = change
	body.rig = visual
	visual.reparent(body)
	visual.die()
	visual = null

func ignite() -> void:
	if not dead and kind!="ghost": burn_left = 3.

func sight(target: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*1.35,target.global_position+Vector3.UP,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func lane_open(goal: Vector3) -> bool:
	var pos := global_position
	var side := (goal-pos).cross(Vector3.UP).normalized()*.45
	var space := get_world_3d().direct_space_state
	for offset: Vector3 in [side,-side,Vector3.ZERO]:
		var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.63+offset,goal+Vector3.UP*.63+offset,1)
		if not space.intersect_ray(ray).is_empty(): return false
	return true

func heading(goal: Vector3, dt: float) -> Vector3:
	var pos := global_position
	var straight := (goal-pos).slide(Vector3.UP).normalized()
	rethink -= dt
	if rethink<=0. or snared>.55:
		rethink = .19+absf(cos(turn))*.07
		direct = snared<.55 and lane_open(goal)
		if direct: path.clear()
		elif path.is_empty() or goal.distance_squared_to(path_goal)>36. or snared>.55:
			if not game.has_meta("raz_routes"): game.set_meta("raz_routes",ROUTES.new(game))
			path = game.get_meta("raz_routes").path(pos,goal)
			step = 0
			path_goal = goal
		if snared>.55: snared = 0.
	if not direct:
		while step<path.size():
			var delta := Vector3(path[step].x-pos.x,0,path[step].y-pos.z)
			if delta.length()>.26: return delta.normalized()
			step += 1
		path.clear()
	return straight

func face(toward: Vector3, dt: float) -> void:
	if toward.length_squared()>.001:
		rotation.y = lerp_angle(rotation.y,atan2(-toward.x,-toward.z),minf(1.,dt*11.))

func walk(dir: Vector3, pace: float, dt: float) -> void:
	velocity.x = dir.x*pace
	velocity.z = dir.z*pace
	velocity.y = maxf(-28.,velocity.y-24.*dt)
	var from := global_position
	move_and_slide()
	speed = (global_position-from).slide(Vector3.UP).length()/maxf(dt,.0001)
	if speed<pace*.22: snared += dt
	else: snared = 0.

func hunt_prey() -> void:
	if kind!="wolf" or hunger>0.: return
	var distance := 16.*16.
	prey = null
	for other in game.actors:
		if other==self or not is_instance_valid(other) or other.dead or other.kind in ["wolf","ghost"]: continue
		var d := global_position.distance_squared_to(other.global_position)
		if d<distance and sight(other):
			prey = other
			distance = d

func begin(action: String, target: CharacterBody3D) -> void:
	strike = action
	victim = target
	attack = .001
	feeding = action=="feed"
	if action=="taze":
		charge = 7.
		sound("hum",1.8)
	elif feeding: sound("breath",.65)

func impact() -> void:
	if not is_instance_valid(victim) or victim.is_queued_for_deletion(): return
	var offset := victim.global_position-global_position
	var reach := 10. if strike=="taze" else (2.55 if kind=="wolf" else 2.03)
	if offset.length()>reach or not sight(victim): return
	if offset.normalized().dot(-global_basis.z)<.35: return
	if strike=="feed":
		if victim.dead: return
		victim.damage(victim.hp)
		prey = null
		hunger = 10.
		hp = minf(max_hp,hp+max_hp*.32)
		boost = 8.
		sound("slam",.53)
	elif strike=="taze":
		bolt_target = victim.global_position+Vector3.UP
		spark = .34
		game.afflict(victim,1.65,true)
		sound("hit",1.9)
	else:
		game.hurt_target(victim,HIT[kind]*(1.55 if boost>0. else 1.)*(1.18 if boss else 1.))
		sound("hit",.84 if kind=="police" else 1.05)

func advance_strike(dt: float) -> void:
	if attack<.35 and is_instance_valid(victim):
		face((victim.global_position-global_position).slide(Vector3.UP),dt)
	var previous := attack
	var duration := 1.32 if feeding else (.84 if strike=="taze" else (.44 if kind=="meth" else .68))
	attack += dt/duration
	if previous<.6 and attack>=.6: impact()
	if attack>=1.:
		cooldown = .13 if strike=="taze" else (.36 if kind=="wolf" else .62)
		cancel()

func cancel() -> void:
	attack = 0.
	feeding = false
	victim = null
	strike = ""

func living_in_woods(body: CharacterBody3D) -> bool:
	if not is_instance_valid(body) or body.global_position.z<=FOREST: return false
	if body==game.player: return game.health>0.
	for member in game.teammates.values():
		if member.body==body: return member.hp>0.
	return false

func haunt(dt: float) -> void:
	if not living_in_woods(haunted): haunted = null
	if not haunted and scan<=0.:
		scan = .2
		var candidates := [game.player]
		for member in game.teammates.values(): candidates.append(member.body)
		var best := 68.*68.
		for body: CharacterBody3D in candidates:
			if not living_in_woods(body): continue
			var distance := global_position.distance_squared_to(body.global_position)
			if distance<best and sight(body):
				best = distance
				haunted = body
		if haunted: sound("scare",.61)
	var goal := lair+Vector3(sin(age*.12)*19.,0.,cos(age*.19)*9.)
	goal.z = maxf(FOREST+2.,goal.z)
	if haunted: goal = haunted.global_position
	var toward := (goal-global_position).slide(Vector3.UP)
	face(toward,dt)
	speed = (STRIDE.ghost if haunted else 1.55)*(.34 if stun_time>0. else 1.)
	global_position += toward.limit_length(speed*dt)
	global_position.y = lair.y+.14*sin(age*2.2)
	attack = maxf(0.,attack-dt*2.)
	if haunted and toward.length()<1.6 and cooldown<=0. and sight(haunted):
		game.afflict(haunted,2.3,false)
		game.hurt_target(haunted,HIT.ghost)
		cooldown = .5
		attack = .65

func pursue(dt: float) -> void:
	if stun_time>0. or transforming:
		cancel()
		walk(Vector3.ZERO,0.,dt)
		return
	if attack>0.:
		advance_strike(dt)
		walk(Vector3.ZERO,0.,dt)
		return
	if scan<=0.:
		scan = .48
		hunt_prey()
	if is_instance_valid(prey) and prey.dead: prey = null
	var target: CharacterBody3D = prey if is_instance_valid(prey) else game.combat_target(global_position)
	if not is_instance_valid(target):
		walk(Vector3.ZERO,0.,dt)
		return
	var offset := target.global_position-global_position
	var distance := offset.length()
	var reach := 2.12 if kind=="wolf" else 1.65
	var visible_target := distance<9. and sight(target)
	if visible_target and cooldown<=0.:
		if kind=="police" and charge<=0. and distance<=6.4:
			begin("taze",target)
		elif distance<=reach:
			begin("feed" if is_instance_valid(prey) else "melee",target)
	if attack>0. or (distance<reach*.8 and visible_target):
		face(offset,dt)
		walk(Vector3.ZERO,0.,dt)
		return
	var dir := heading(target.global_position,dt)
	var pace: float = STRIDE[kind]
	if approaching:
		if distance<=58. and sight(target):
			approaching = false
			age = 0.
		elif distance>65.:
			pace = maxf(8.5,pace)
	if kind=="meth":
		if sprint_cd<=0. and distance>3. and direct:
			sprint_cd = 2.9
			burst = .79
			sound("breath",1.65)
		if burst>0.: pace = 15.5
	elif kind=="drunk":
		pace *= .95+.24*sin(turn+age*3.6)
		if direct and distance>3.: dir = dir.rotated(Vector3.UP,.28*sin(turn+age*2.65))
	face(dir,dt)
	walk(dir,pace,dt)

func tick(dt: float) -> void:
	if dead or not active: return
	if age==0.: lair = global_position
	age += dt
	scan -= dt
	cooldown -= dt
	sprint_cd -= dt
	burst -= dt
	hunger -= dt
	charge -= dt
	spark = maxf(0.,spark-dt)
	boost = maxf(0.,boost-dt)
	stun_time = maxf(0.,stun_time-dt)
	if burn_left>0.:
		burn_left = maxf(0.,burn_left-dt)
		burn_tick -= dt
		if burn_tick<=0.:
			burn_tick += .5
			damage(4.)
			if dead: return
	if kind=="brute" and not approaching and age>=CHANGE_AT:
		if not transforming:
			sound("scare",.59)
			transforming = true
		change = minf(1.,(age-CHANGE_AT)/CHANGE_LENGTH)
		if change>=1.:
			var fraction := hp/max_hp
			set_form("wolf")
			hp = max_hp*fraction
			change = 0.
			transforming = false
			scan = 0.
			if boss: visual.scale = Vector3.ONE*1.13
	if kind=="ghost": haunt(dt)
	else: pursue(dt)
	display(dt)

func set_scope_highlight(view_bit: int, enabled: bool) -> void:
	scope_views = (scope_views | view_bit) if enabled else (scope_views & ~view_bit)
	if not visual: return
	if not heat:
		heat = ShaderMaterial.new()
		heat.shader = preload("res://assets/ui/rifle_heat.gdshader")
		heat.set_shader_parameter("fade_end",18.)
	for mesh: MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
		if scope_views and mesh.material_overlay==null: mesh.material_overlay = heat
		elif not scope_views and mesh.material_overlay==heat: mesh.material_overlay = null

func display(dt: float) -> void:
	visual.animate(speed,attack,change,feeding,dt)
	if scope_views and visual.body.material_overlay==null: visual.body.material_overlay = heat
	if burn_left>0. and fire==null:
		fire = preload("res://field_flamer.gd").flames(self,Vector3.UP,.3)
	if fire: fire.emitting = burn_left>0.
	if bolt: bolt.visible = spark>0.
	if light: light.visible = spark>0. or boost>0. or strike=="taze"
	if spark<=0. and boost<=0. and strike!="taze": return
	if not light:
		light = OmniLight3D.new()
		add_child(light)
		light.position = Vector3(.19,1.48,-.68)
		light.omni_range = 2.4
	light.light_color = Color("f8321d") if boost>0. else Color("71cfff")
	light.light_energy = (1.8 if boost>0. else 4.)+.48*sin(age*24.)
	if spark<=0.: return
	if not bolt:
		bolt = MeshInstance3D.new()
		add_child(bolt)
		bolt.mesh = ImmediateMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.4,2.4,3.9)
		bolt.material_override = mat
	var line: ImmediateMesh = bolt.mesh
	line.clear_surfaces()
	line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 19:
		var p := light.position.lerp(to_local(bolt_target),i/18.)
		if i>0 and i<18: p += Vector3(sin(i*48.+spark*178.),cos(i*16.+spark*99.),0.)*.073
		line.surface_add_vertex(p)
	line.surface_end()

func snapshot() -> Array:
	return [kind,global_position,rotation.y,hp,max_hp,speed,attack,change,feeding,boost,burn_left,spark,bolt_target,strike,boss,cue,cue_key,cue_pitch,get_instance_id()]

func sync(data: Array) -> void:
	var first := remote_id!=int(data[18])
	var was_hit: bool = not first and kind==data[0] and data[3]<hp
	remote_id = data[18]
	if kind!=data[0]: set_form(data[0])
	collision_layer = 0
	collision_mask = 0
	remote_pos = data[1]
	remote_yaw = data[2]
	if first or global_position.distance_squared_to(remote_pos)>16.:
		global_position = remote_pos
		rotation.y = remote_yaw
	hp = data[3]
	max_hp = data[4]
	speed = data[5]
	remote_attack = data[6]
	remote_change = data[7]
	if first or remote_attack<attack: attack = remote_attack
	if first or remote_change<change: change = remote_change
	feeding = data[8]
	boost = data[9]
	burn_left = data[10]
	spark = data[11]
	bolt_target = data[12]
	strike = data[13]
	boss = data[14]
	visual.scale = Vector3.ONE*(1.13 if boss else 1.)
	cue_key = data[16]
	cue_pitch = data[17]
	if not first and cue!=data[15]: local_sound()
	cue = data[15]
	if was_hit:
		blood(false)
		if visual.has_method("hit"): visual.hit()
	if first: display(0.)

func remote_tick(dt: float) -> void:
	if not remote_id: return
	var blend := 1.-exp(-24.*dt)
	global_position = global_position.lerp(remote_pos,blend)
	rotation.y = lerp_angle(rotation.y,remote_yaw,blend)
	change = lerpf(change,remote_change,blend)
	attack = lerpf(attack,remote_attack,blend)
	age += dt
	display(dt)
