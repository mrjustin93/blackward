extends Node3D
## One continuous terrain and collider. The same height function places props,
## grass, and trees so their bases follow the ground rather than a flat plane.

const SOUTH_LIMIT := 200.0
var trail := PackedVector3Array()
var undulation := FastNoiseLite.new()
var detail := FastNoiseLite.new()

func build(points: Array[Vector3]) -> void:
	undulation.seed = 443
	undulation.frequency = 0.042
	detail.seed = 78237
	detail.frequency = 0.48
	var curve := Curve3D.new()
	curve.bake_interval = 1.8
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]) * 0.125
		curve.add_point(points[i],-tangent if i else Vector3.ZERO,tangent if i+1<points.size() else Vector3.ZERO)
	trail = curve.get_baked_points()
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	const COUNT := 176
	const EDGE := 55.0
	const SOUTH_ROWS := 64 # 160 additional metres at 2.5 m spacing.
	for z in COUNT+SOUTH_ROWS+1:
		for x in COUNT+1:
			var px := lerpf(-EDGE,EDGE,x/float(COUNT))
			var pz := lerpf(-EDGE,EDGE,mini(z,COUNT)/float(COUNT))+maxi(z-COUNT,0)*2.5
			var p := Vector3(px,0,pz)
			var distance := path_distance(p)
			var texture_noise := detail.get_noise_2d(px,pz)
			var porch := Vector2((px-9.0)*.73,(pz+15.0)*1.25).length()
			var worn := (1.0-smoothstep(1.1,2.9,porch+texture_noise*.4))*.83
			worn = maxf(worn,cart_ruts(p)*(.68+texture_noise*.20))
			var patch := clampf(0.52+undulation.get_noise_2d(px*1.6,pz*1.6)*0.68,0,1)
			var forest := (1-smoothstep(3,11,pz))*smoothstep(-19,-11,pz)
			ground.set_color(Color(worn,patch,forest))
			ground.set_uv(Vector2(px,pz))
			ground.add_vertex(Vector3(px,elevation(p,distance),pz))
	for z in COUNT+SOUTH_ROWS:
		for x in COUNT:
			var a := z*(COUNT+1)+x
			var c := a+COUNT+1
			for idx in [a,a+1,c,c,a+1,c+1]: ground.add_index(idx)
	ground.generate_normals()
	ground.generate_tangents()
	var mesh := MeshInstance3D.new()
	mesh.mesh = ground.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/night_field/terrain.gdshader")
	mat.set_shader_parameter("loam",preload("res://assets/night_field/loam.jpg"))
	mat.set_shader_parameter("loam_normal",preload("res://assets/night_field/loam-normal.png"))
	mat.set_shader_parameter("duff",preload("res://assets/night_field/duff.jpg"))
	mat.set_shader_parameter("duff_normal",preload("res://assets/night_field/duff-normal.png"))
	mat.set_shader_parameter("trail_roughness",preload("res://assets/night_field/loam-rough.jpg"))
	mat.set_shader_parameter("duff_roughness",preload("res://assets/night_field/duff-rough.jpg"))
	mesh.material_override = mat
	add_child(mesh)
	mesh.create_trimesh_collision()

func path_distance(p: Vector3) -> float:
	var point := Vector3(p.x,0,p.z)
	if p.z>35: return point.distance_to(trail[0])
	var nearest := INF
	for i in range(1,trail.size()):
		nearest = minf(nearest,point.distance_squared_to(Geometry3D.get_closest_point_to_segment(point,trail[i-1],trail[i])))
	return sqrt(nearest)

static func cart_ruts(p: Vector3) -> float:
	if p.z<26 or p.z>186: return 0.
	var centre := -8.+1.65*sin((p.z-28)*.047)+.70*sin((p.z-28)*.113)
	var wheel := absf(absf(p.x-centre)-.84)
	return (1.-smoothstep(.16,.68,wheel))*smoothstep(26,34,p.z)*(1.-smoothstep(181,186,p.z))

func elevation(p: Vector3,distance := -1.0) -> float:
	var apron := Vector2(maxf(absf(p.x-9.0)-5.6,0),maxf(absf(p.z+23.0)-7.4,0)).length()
	var edge := smoothstep(0.2,3.7,apron)
	var trail_d := distance if distance>=0 else path_distance(p)
	var bank := smoothstep(0.5,5.5,trail_d)
	var rim := smoothstep(32.0,47.0,maxf(absf(p.x),absf(p.z)))
	return rim*(2.4+undulation.get_noise_2d(p.x*.8,p.z*.8)*1.8)+edge*((undulation.get_noise_2d(p.x,p.z)*1.65+0.40)*bank+detail.get_noise_2d(p.x,p.z)*0.08)
