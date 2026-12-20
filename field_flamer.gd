extends RefCounted

const RANGE := 8.0
const INTERVAL := .12
const FUEL := 65
static var plume_mesh: QuadMesh
static var flame_colors: Gradient
static var plume_scale: Curve

static func model() -> Node3D:
	prepare_particles()
	var root := Node3D.new()
	var art := preload("res://night_field_model.gd").new(root)
	var steel := art.paint("596167",.75)
	var dark := art.paint("262c31",.5)
	var orange := art.paint("a74b2e",.44)
	var brass := art.paint("bc9456",.65)
	var ember := art.paint("ff8936",.15,2.4)
	var ceramic := art.paint("d2c4a3",.18)
	art.box(Vector3(0,.015,-.25),Vector3(.19,.15,.44),dark)
	art.box(Vector3(0,.022,-.025),Vector3(.16,.115,.018),steel)
	for i in 4:
		art.box(Vector3(0,.092,-.12-i*.045),Vector3(.145,.016,.015),steel)
	for i in 3:
		art.box(Vector3(-.052+i*.029,.043,-.012),Vector3(.019,.012,.008),ember)
	art.box(Vector3(0,-.09,-.30),Vector3(.095,.19,.105),steel,Vector3(-.22,0,0))
	art.beam(Vector3(0,.065,-.38),Vector3(0,.065,-.91),.095,.095,dark,true)
	for i in 6:
		var z := -.51-i*.063
		art.beam(Vector3(0,.065,z),Vector3(0,.065,z-.031),.147,.147,brass if i in [0,5] else ceramic,true)
	for side: int in [-1,1]:
		var x := side*.11
		art.beam(Vector3(x,.025,-.07),Vector3(x,.025,-.42),.108,.108,orange,true)
		for z in [-.09,-.32,-.41]:
			art.beam(Vector3(x,.025,z),Vector3(x,.025,z-.018),.116,.116,steel,true)
		art.beam(Vector3(x,.082,-.33),Vector3(side*.048,.105,-.51),.025,.025,brass,true)
	art.beam(Vector3(-.065,.008,-.80),Vector3(-.043,.014,-.91),.022,.022,ember,true)
	art.beam(Vector3(0,.065,-.90),Vector3(0,.065,-.94),.17,.17,steel,true)
	art.finish()
	return root

static func prepare_particles() -> void:
	if plume_mesh==null:
		var image := Image.create(96,96,false,Image.FORMAT_RGBA8)
		var curl := FastNoiseLite.new()
		curl.frequency = .073
		curl.seed = 2387
		for y in 96:
			for x in 96:
				var uv := (Vector2(x,y)-Vector2(48,48))/48.
				var turbulence := curl.get_noise_2d(x,y)
				var heat := 1.-Vector2(uv.x*1.2+turbulence*.35,uv.y).length()+turbulence*.47
				var alpha := smoothstep(.1,.52,heat)*(1.-smoothstep(.78,.99,uv.length()))
				image.set_pixel(x,y,Color(1.,lerpf(.38,1.,smoothstep(.22,.8,heat)),lerpf(.08,.88,smoothstep(.4,.93,heat)),alpha))
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = ImageTexture.create_from_image(image)
		plume_mesh = QuadMesh.new()
		plume_mesh.material = mat
		flame_colors = Gradient.new()
		flame_colors.offsets = PackedFloat32Array([0,.16,.53,.84,1])
		flame_colors.colors = PackedColorArray([Color(1,.94,.63,.95),Color(1,.74,.18,.93),Color(1,.31,.045,.82),Color(.58,.10,.025,.50),Color(.22,.12,.10,0)])

		plume_scale = Curve.new()
		plume_scale.add_point(Vector2(0,.22))
		plume_scale.add_point(Vector2(.55,.92))
		plume_scale.add_point(Vector2(1,1))

static func flames(parent: Node3D, at: Vector3, radius: float) -> CPUParticles3D:
	prepare_particles()
	var fire := CPUParticles3D.new()
	fire.amount = 18
	fire.lifetime = .55
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = radius
	fire.direction = Vector3.UP
	fire.spread = 16
	fire.gravity = Vector3.UP*.8
	fire.initial_velocity_min = .7
	fire.initial_velocity_max = 1.6
	fire.scale_amount_min = .22
	fire.scale_amount_max = .48
	fire.mesh = plume_mesh
	fire.color_ramp = flame_colors
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fire)
	fire.position = at
	return fire

static func puff(world: Node3D,start: Vector3,end: Vector3) -> void:
	var reach := start.distance_to(end)
	if reach<.08: return
	prepare_particles()
	var jet := CPUParticles3D.new()
	jet.emitting = false
	jet.one_shot = true
	jet.explosiveness = .48
	jet.amount = 28
	jet.lifetime = maxf(.045,reach/22.)
	jet.direction = start.direction_to(end)
	jet.spread = 5
	jet.gravity = Vector3.UP*2.2
	jet.initial_velocity_min = 17
	jet.initial_velocity_max = 22
	jet.scale_amount_min = .26
	jet.scale_amount_max = .64
	jet.scale_amount_curve = plume_scale
	jet.color_ramp = flame_colors
	jet.mesh = plume_mesh
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(jet)
	jet.global_position = start
	jet.finished.connect(jet.queue_free)
	jet.emitting = true

static func fire(game: Node3D,eye: Vector3,forward: Vector3,nozzle: Vector3,damage: bool) -> void:
	var space := game.get_world_3d().direct_space_state
	var end := eye+forward*RANGE
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,end,1))
	if not wall.is_empty(): end = wall.position
	puff(game.world,nozzle,end)
	var length := eye.distance_to(end)
	for i in range(1,ceili(length)+1):
		game.level.meadow.ignite_near(eye+forward*minf(i,length))
	if not damage: return
	var victims: Array = []
	for enemy in game.enemies:
		if not enemy.dead: victims.append([enemy,enemy_point(enemy)])
	for hare in game.level.hares.residents:
		if not hare.dead: victims.append([hare.hitbox,hare_point(hare)])
	for pair in victims:
		if point_in_flame(space,eye,forward,pair[1]):
			pair[0].damage(17.)
			if pair[0].has_method("ignite") and not pair[0].dead: pair[0].ignite()

static func enemy_point(enemy: Node3D) -> Vector3:
	return enemy.position+Vector3.UP*(.5 if typeof(enemy.kind)==TYPE_INT and enemy.kind==1 else 1.1)

static func hare_point(hare) -> Vector3:
	return hare.body.position+Vector3.UP*.3

static func point_in_flame(space: PhysicsDirectSpaceState3D,eye: Vector3,forward: Vector3,point: Vector3) -> bool:
	var offset := point-eye
	var along := offset.dot(forward)
	if along<0 or along>RANGE or (offset-forward*along).length()>.38+along*.14: return false
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,point,1)).is_empty()

static func can_hit(game: Node3D,eye: Vector3,forward: Vector3,target: Object) -> bool:
	# Mobile auto-fire must agree with the actual damage cone, including the
	# victim's damage point and cover. It must not use a capsule-edge distance.
	if not is_instance_valid(target): return false
	var space := game.get_world_3d().direct_space_state
	for enemy in game.enemies:
		if enemy==target:
			return not enemy.dead and point_in_flame(space,eye,forward,enemy_point(enemy))
	for hare in game.level.hares.residents:
		if hare.hitbox==target:
			return not hare.dead and point_in_flame(space,eye,forward,hare_point(hare))
	return false
