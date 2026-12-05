extends Node3D

const MAX_STAINS := 48
const MAX_SPRAYS := 16
var stains: Array[MeshInstance3D] = []
var sprays: Array[CPUParticles3D] = []
var drop := SphereMesh.new()
var pool := ArrayMesh.new()
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 9817
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color("ad2630")
	wet.roughness = .24
	drop.radius = .039
	drop.height = .14
	drop.radial_segments = 6
	drop.rings = 2
	drop.material = wet
	var dark: StandardMaterial3D = wet.duplicate()
	dark.albedo_color = Color("741622")
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(dark)
	blot(surface,Vector2.ZERO,Vector2(.44,.31))
	for i in 11:
		var offset := Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.32,.67)
		blot(surface,offset,Vector2.ONE*rng.randf_range(.025,.095))
	pool = surface.commit()

func blot(surface: SurfaceTool,center: Vector2,radius: Vector2) -> void:
	var rim := PackedVector2Array()
	for i in 18:
		rim.append(center+Vector2.from_angle(TAU*i/18)*radius*rng.randf_range(.77,1.13))
	for i in rim.size():
		for p: Vector2 in [center,rim[i],rim[(i+1)%rim.size()]]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(p.x,0,p.y))

func burst(pos: Vector3, direction: Vector3, fatal: bool, small: bool) -> void:
	while sprays.size()>=MAX_SPRAYS:
		sprays.pop_front().queue_free()
	var spray := CPUParticles3D.new()
	spray.emitting = false
	spray.one_shot = true
	spray.explosiveness = 1
	spray.amount = (14 if fatal else 7) if small else (34 if fatal else 16)
	spray.lifetime = .43
	spray.mesh = drop
	spray.direction = (direction.normalized()+Vector3.UP*.65).normalized()
	spray.spread = 42
	spray.initial_velocity_min = 1.6
	spray.initial_velocity_max = 4.4
	spray.gravity = Vector3.DOWN*11
	spray.particle_flag_align_y = true
	spray.scale_amount_min = .45
	spray.scale_amount_max = 1.3
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	spray.global_position = pos
	sprays.append(spray)
	spray.finished.connect(func():
		sprays.erase(spray)
		spray.queue_free())
	spray.emitting = true
	if fatal: stain_below(pos,.6 if small else 1.45)

func stain_below(pos: Vector3,width: float) -> void:
	var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.1,pos+Vector3.DOWN*6,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<.4: return
	if stains.size()>=MAX_STAINS: stains.pop_front().queue_free()
	var stain := MeshInstance3D.new()
	stain.mesh = pool
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stain)
	var normal: Vector3 = hit.normal
	var frame := Basis(Quaternion(Vector3.UP,normal)).rotated(normal,rng.randf()*TAU)
	stain.global_transform = Transform3D(frame.scaled(Vector3.ONE*width),hit.position+normal*.017)
	stains.append(stain)
