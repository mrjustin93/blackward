extends Node3D
## Presentation only. Damage, fuse, radius and recharge stay in game.gd/grenade.gd.
## Parent every transient object to the world so scene changes also remove effects.
const GROUP := "frag_visual_effects"
const MAX_ACTIVE := 6
const FLASH_LIFETIME := 0.14
const LIGHT_LIFETIME := 0.18
const SMOKE_LIFETIME := 1.65
const MARK_LIFETIME := 3.8
static var resources: Dictionary = {}

var game: Node3D
var age := 0.0
var flash: MeshInstance3D
var flash_light: OmniLight3D
var ground_mark: MeshInstance3D
var mark_material: StandardMaterial3D
var emitters: Array[CPUParticles3D] = []
var surface_hit: Dictionary = {}

static func spawn(owner_game: Node3D, at: Vector3) -> Node3D:
	var active: Array[Node] = []
	for effect in owner_game.get_tree().get_nodes_in_group(GROUP):
		if effect.get_parent() == owner_game.world and not effect.is_queued_for_deletion():
			active.append(effect)
	while active.size() >= MAX_ACTIVE:
		var oldest: Node3D = active.pop_front()
		oldest.hide()
		oldest.queue_free()
	var effect = load("res://frag_visual.gd").new()
	effect.game = owner_game
	effect.name = "FragVisual"
	owner_game.world.add_child(effect)
	effect.global_position = at
	effect.add_to_group(GROUP)
	effect.build()
	return effect

static func soft_texture(seed_value: int, scorch := false) -> ImageTexture:
	var image := Image.create(64,64,false,Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.11
	noise.fractal_octaves = 3
	for y in 64:
		for x in 64:
			var uv := (Vector2(x,y)-Vector2(31.5,31.5))/30.0
			var grain := noise.get_noise_2d(float(x),float(y))*0.5+0.5
			var edge := maxf(0.0,1.0-uv.length()+0.16*(grain-0.5))
			var alpha := pow(edge,1.4)*(0.40+grain*0.60)
			if scorch: alpha *= 0.60+0.40*sin(float(x)*0.8+float(y)*0.23)*sin(float(y)*0.7)
			image.set_pixel(x,y,Color(1.0,1.0,1.0,alpha))
	return ImageTexture.create_from_image(image)

static func material(color: Color, texture: Texture2D = null, billboard := false, glow := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.vertex_color_use_as_albedo = true
	result.roughness = 1.0
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	if texture:
		result.albedo_texture = texture
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if billboard:
		result.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		result.billboard_keep_scale = true
	if glow > 0.0:
		result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = glow
	return result

static func prepare_resources() -> void:
	if not resources.is_empty(): return
	resources.dust_texture = soft_texture(8124)
	resources.flash_texture = soft_texture(4178)
	resources.scorch_texture = soft_texture(1141,true)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	resources.quad = quad
	var chip := SphereMesh.new()
	chip.radius = 0.045
	chip.height = 0.065
	chip.radial_segments = 4
	chip.rings = 2
	resources.chip = chip
	var spark := BoxMesh.new()
	spark.size = Vector3(0.012,0.11,0.012)
	resources.spark = spark
	var grass := BoxMesh.new()
	grass.size = Vector3(0.018,0.14,0.035)
	resources.grass = grass
	resources.field_dust = material(Color("968571"),resources.dust_texture,true)
	resources.ward_dust = material(Color("b4ada0"),resources.dust_texture,true)
	resources.field_chip = material(Color("514833"))
	resources.ward_chip = material(Color("a8a294"))
	resources.grass_material = material(Color("535339"))
	resources.spark_material = material(Color("e6b77c"),null,false,1.2)
	resources.flash_material = material(Color("f9e5bc"),resources.flash_texture,true,2.3)
	resources.burst_material = material(Color.WHITE,resources.flash_texture,true,0.7)
	var scorch := PlaneMesh.new()
	scorch.size = Vector2(1.05,0.85)
	resources.scorch_mesh = scorch

func build() -> void:
	prepare_resources()
	var field: bool = game.field_mode
	var query := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*0.12,global_position+Vector3.DOWN*0.85,1)
	surface_hit = get_world_3d().direct_space_state.intersect_ray(query)
	if not surface_hit.is_empty() and surface_hit.normal.y > 0.72:
		add_ground_mark()
	else:
		surface_hit = {}
	flash = MeshInstance3D.new()
	flash.mesh = resources.quad
	flash.material_override = resources.flash_material
	flash.scale = Vector3(1.25,1.0,1.0)
	flash.position.y = 0.28
	flash.rotation.z = 0.27
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color("ffe1b5")
	flash_light.light_energy = 5.5
	flash_light.omni_range = 8.0
	flash_light.position.y = 0.3
	flash_light.shadow_enabled = false
	add_child(flash_light)
	# A short, irregular hot burst breaks into dust rather than a smooth fireball.
	var burst := emitter("Blast",11,0.24,resources.quad,resources.burst_material)
	burst.direction = Vector3.UP
	burst.spread = 88.0
	burst.initial_velocity_min = 3.5
	burst.initial_velocity_max = 6.5
	burst.gravity = Vector3(0,0.3,0)
	burst.damping_min = 7.0
	burst.damping_max = 12.0
	burst.scale_amount_min = 0.55
	burst.scale_amount_max = 0.95
	burst.scale_amount_curve = scale_curve([Vector2(0,0.55),Vector2(0.3,1.0),Vector2(1,1.6)])
	burst.color_ramp = Gradient.new()
	burst.color_ramp.offsets = PackedFloat32Array([0.0,0.12,0.38,0.75,1.0])
	burst.color_ramp.colors = PackedColorArray([Color(1.0,.94,.79,.90),Color(1.0,.72,.34,.85),Color(.74,.40,.16,.56),Color(.24,.21,.17,.18),Color(.12,.11,.10,0)])
	burst.position.y = 0.2
	var dust := emitter("Dust",24,SMOKE_LIFETIME,resources.quad,resources.field_dust if field else resources.ward_dust)
	dust.direction = Vector3.UP
	dust.spread = 82.0
	dust.initial_velocity_min = 2.0
	dust.initial_velocity_max = 4.8
	dust.gravity = Vector3(0,0.25,0)
	dust.damping_min = 2.5
	dust.damping_max = 4.0
	dust.scale_amount_min = 0.55
	dust.scale_amount_max = 1.05
	dust.scale_amount_curve = scale_curve([Vector2(0,0.5),Vector2(0.2,1.0),Vector2(1,2.0)])
	dust.color_ramp = fade_curve([Vector2(0,0),Vector2(0.04,0.40),Vector2(0.20,0.32),Vector2(0.72,0.10),Vector2(1,0)])
	dust.position.y = 0.08
	var chips := emitter("Debris",28,0.82,resources.chip,resources.field_chip if field else resources.ward_chip)
	chips.direction = Vector3.UP
	chips.spread = 78.0
	chips.initial_velocity_min = 3.8
	chips.initial_velocity_max = 8.2
	chips.gravity = Vector3.DOWN*16.0
	chips.scale_amount_min = 0.7
	chips.scale_amount_max = 1.7
	chips.angular_velocity_min = -230.0
	chips.angular_velocity_max = 230.0
	chips.scale_amount_curve = scale_curve([Vector2(0,1),Vector2(0.65,1),Vector2(1,0)])
	var sparks := emitter("Sparks",12,0.42,resources.spark,resources.spark_material)
	sparks.direction = Vector3.UP
	sparks.spread = 82.0
	sparks.initial_velocity_min = 6.0
	sparks.initial_velocity_max = 10.5
	sparks.gravity = Vector3.DOWN*17.0
	sparks.damping_min = 2.0
	sparks.damping_max = 4.0
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = 0.4
	sparks.scale_amount_max = 1.1
	sparks.scale_amount_curve = scale_curve([Vector2(0,1),Vector2(0.35,0.7),Vector2(1,0)])
	if field and not surface_hit.is_empty():
		var grass := emitter("Grass",10,0.82,resources.grass,resources.grass_material)
		grass.direction = Vector3.UP
		grass.spread = 76.0
		grass.initial_velocity_min = 3.2
		grass.initial_velocity_max = 6.0
		grass.gravity = Vector3.DOWN*13.0
		grass.angular_velocity_min = -260.0
		grass.angular_velocity_max = 260.0
		grass.scale_amount_curve = chips.scale_amount_curve
	for particles in emitters:
		particles.emitting = true
		particles.restart()

func emitter(label: String, count: int, life: float, mesh: Mesh, mat: Material) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = label
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = count
	particles.lifetime = life
	particles.mesh = mesh
	particles.material_override = mat
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.local_coords = false
	add_child(particles)
	emitters.append(particles)
	return particles

static func scale_curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.max_value = 2.0
	for point: Vector2 in points: curve.add_point(point)
	return curve

static func fade_curve(points: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.set_color(0,Color(1,1,1,points[0].y))
	gradient.set_color(1,Color(1,1,1,points[-1].y))
	for i in range(1,points.size()-1):
		var point: Vector2 = points[i]
		gradient.add_point(point.x,Color(1,1,1,point.y))
	return gradient

func add_ground_mark() -> void:
	# Reject uneven/missing support under the patch instead of leaving a floating disk.
	var center: Vector3 = surface_hit.position
	var normal: Vector3 = surface_hit.normal
	var basis := Basis(Quaternion(Vector3.UP,normal))
	for offset: Vector3 in [Vector3(0.4,0,0),Vector3(-0.4,0,0),Vector3(0,0,0.32),Vector3(0,0,-0.32)]:
		var point := center+basis*offset
		var ray := PhysicsRayQueryParameters3D.create(point+normal*0.16,point-normal*0.16,1)
		var support := get_world_3d().direct_space_state.intersect_ray(ray)
		if support.is_empty() or support.normal.dot(normal)<0.9 or support.position.distance_to(point)>0.055: return
	ground_mark = MeshInstance3D.new()
	ground_mark.name = "GroundScorch"
	ground_mark.mesh = resources.scorch_mesh
	mark_material = material(Color(0.07,0.06,0.045,0.40),resources.scorch_texture)
	ground_mark.material_override = mark_material
	ground_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_mark)
	ground_mark.global_transform = Transform3D(basis,center+normal*0.012)

func _process(delta: float) -> void:
	if not is_instance_valid(game):
		queue_free()
		return
	var paused: bool = game.state in ["pause","settings","controls"]
	for particles in emitters:
		particles.speed_scale = 0.0 if paused else 1.0
	if paused: return
	age += delta
	if is_instance_valid(flash):
		var flash_progress := clampf(age/FLASH_LIFETIME,0,1)
		flash.scale.x = lerpf(1.25,2.55,flash_progress)
		flash.scale.y = lerpf(1.0,2.0,flash_progress)
		flash.transparency = flash_progress*flash_progress
		if age >= FLASH_LIFETIME:
			flash.queue_free()
			flash = null
	if is_instance_valid(flash_light):
		flash_light.light_energy = 5.5*maxf(0.0,1.0-age/LIGHT_LIFETIME)
		if age >= LIGHT_LIFETIME:
			flash_light.queue_free()
			flash_light = null
	if ground_mark:
		mark_material.albedo_color.a = 0.40*(1.0-clampf((age-1.2)/(MARK_LIFETIME-1.2),0,1))
	if age >= (MARK_LIFETIME if ground_mark else SMOKE_LIFETIME+0.15): queue_free()
