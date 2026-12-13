extends RefCounted
## Static prop builder. Repeated trim, rafters, fence rails, and lamp fittings
## share geometry and a draw call per material, following Blackward's prop scale.

var parent: Node3D
var batches: Dictionary = {}
var unit_box := BoxMesh.new()
var unit_tube := CylinderMesh.new()
var materials: Dictionary = {}

func _init(owner_node: Node3D) -> void:
	parent = owner_node
	unit_tube.radial_segments = 12
	unit_tube.rings = 0
	unit_tube.height = 1
	unit_tube.top_radius = 0.5
	unit_tube.bottom_radius = 0.5

func paint(color: String, metal := 0.0, emission := 0.0) -> StandardMaterial3D:
	var key := "%s-%s-%s" % [color, metal, emission]
	if materials.has(key): return materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.87 if metal < 0.3 else 0.53
	mat.metallic = metal
	if emission > 0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = emission
	materials[key] = mat
	return mat

func textured(stem: String, tint: String, repeat: Vector3, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.metallic = metal
	mat.roughness = 0.85
	mat.albedo_texture = load(stem + ".jpg")
	mat.normal_enabled = true
	mat.normal_texture = load(stem + "-normal.png")
	mat.normal_scale = 0.55
	for ext in [".jpg",".png"]:
		var rough := stem + "-rough" + str(ext)
		if ResourceLoader.exists(rough):
			mat.roughness_texture = load(rough)
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			break
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = repeat
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func add(mesh: Mesh, mat: Material, transform: Transform3D) -> void:
	if not batches.has(mat): batches[mat] = {}
	if not batches[mat].has(mesh): batches[mat][mesh] = []
	batches[mat][mesh].append(transform)

func box(pos: Vector3, size: Vector3, mat: Material, angles := Vector3.ZERO) -> void:
	add(unit_box, mat, Transform3D(Basis.from_euler(angles) * Basis.from_scale(size), pos))

func beam(a: Vector3, b: Vector3, width: float, depth: float, mat: Material, round_profile := false) -> void:
	var axis := b-a
	var up := axis.normalized()
	var right := up.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001: right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var frame := Basis(right, up, right.cross(up))
	add(unit_tube if round_profile else unit_box, mat, Transform3D(frame * Basis.from_scale(Vector3(width, axis.length(), depth)), (a+b)*0.5))

func face(points: PackedVector3Array, mat: Material) -> void:
	# Convex infill panels, with both faces so they read from inside the nave.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, points.size()-1):
		for j in [0,i,i+1,0,i+1,i]:
			st.add_vertex(points[j])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	parent.add_child(node)

func collider(pos: Vector3, extent: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = extent
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	body.position = pos
	body.rotation.y = yaw

func finish(unshadowed: Array = []) -> void:
	for mat: Material in batches:
		for mesh: Mesh in batches[mat]:
			var transforms: Array = batches[mat][mesh]
			var group := MultiMesh.new()
			group.transform_format = MultiMesh.TRANSFORM_3D
			group.mesh = mesh
			group.instance_count = transforms.size()
			for i in transforms.size():
				group.set_instance_transform(i, transforms[i])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = group
			instance.material_override = mat
			if mat in unshadowed: instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(instance)
	batches.clear()
