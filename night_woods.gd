extends Node3D
## Seeded tree models with tapered trunks, exposed limbs, and forked cedar sprays.
## Each species variant is built once, then placed in instance batches.

const Builder = preload("res://night_field_model.gd")
var rng := RandomNumberGenerator.new()
var art: RefCounted
var bark: Material
var needles := StandardMaterial3D.new()
var fir_needles: StandardMaterial3D
var woody: SurfaceTool
var leafy: SurfaceTool

static func side_edge(z: float) -> float:
	return 31.0+4.5*sin(z*.046) if z>34 else 30.0

func build(field: Node3D,mobile := false) -> void:
	rng.seed = 115728
	art = Builder.new(self)
	bark = art.textured("res://assets/night_field/bark","ece3ce",Vector3(0.75,0.53,0.75))
	needles.albedo_texture = preload("res://assets/night_field/cedar-spray.png")
	needles.cull_mode = BaseMaterial3D.CULL_DISABLED
	needles.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	needles.alpha_scissor_threshold = 0.35
	needles.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	needles.roughness = 0.94
	needles.backlight_enabled = true
	needles.backlight = Color("303c27")
	fir_needles = needles.duplicate()
	fir_needles.albedo_texture = preload("res://assets/night_field/fir-tip.png")
	if mobile:
		# Fade distant silhouettes within the fog instead of removing an entire
		# tree cluster at once. These materials belong to this woodland instance.
		for material: BaseMaterial3D in [bark,needles,fir_needles]:
			material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			material.distance_fade_max_distance = 68.0
			material.distance_fade_min_distance = 80.0
	var trees: Array[ArrayMesh] = []
	var variant_states: Array[int] = []
	for i in 5:
		variant_states.append(rng.state)
		trees.append(cedar(i))
	var bare := snag()
	var accepted: Array[Vector3] = []
	for i in 1450:
		var p := Vector3(rng.randf_range(-59,59),0,rng.randf_range(-58,58))
		if i>=850: p.z = rng.randf_range(58,215)
		if p.z>34:
			var margin := side_edge(p.z)
			if absf(p.x)<margin and p.z<198: continue
		var beyond := absf(p.x)>39 or p.z< -39 or p.z>200
		if not beyond:
			var border := absf(p.x)>30 or p.z>35
			var copse := p.z < 8 and p.z > -15
			if not border and not copse: continue
			if field.ground.path_distance(p) < 3.5: continue
			if p.distance_to(Vector3(8,0,-16))<10: continue
			# A narrow break in the canopy frames the tower from the field.
			var opening := lerpf(-8,9,(28.0-p.z)/47.0)
			if absf(p.x-opening)<4.3: continue
			var south_view := lerpf(-8,9,clampf((180.-p.z)/203.,0.,1.))
			if p.z>=-19 and absf(p.x-south_view)<2.6: continue
		var close := false
		for other in accepted:
			if other.distance_squared_to(p)<12:
				close = true
				break
		if close: continue
		p.y = field.ground.elevation(p)-0.08
		accepted.append(p)
		var factor := rng.randf_range(0.68,1.35)
		var mesh: ArrayMesh = bare if rng.randf()<0.10 else trees[rng.randi_range(0,4)]
		# Group by mesh below; their surfaces carry distinct bark/needle materials.
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*factor)
		var transforms: Array = mesh.get_meta("placements",[])
		transforms.append(Transform3D(basis,p))
		mesh.set_meta("placements",transforms)
		if not beyond: art.collider(p+Vector3.UP*1.6,Vector3(0.44,3.2,0.44)*factor)
	trees.append(bare)
	for variant in trees.size():
		var mesh := trees[variant]
		var placements: Array = mesh.get_meta("placements",[])
		mesh.remove_meta("placements")
		var clusters := {}
		for transform: Transform3D in placements:
			var cell := Vector2i(floori(transform.origin.x/25),floori(transform.origin.z/25))
			if not clusters.has(cell): clusters[cell] = []
			clusters[cell].append(transform)
		var far_mesh := bare
		if mesh!=bare:
			# Use the same trunk, branch angles and gaps across the LOD transition.
			rng.state = variant_states[variant]
			far_mesh = cedar(variant,true)
		for cell in clusters:
			var positions: Array = clusters[cell]
			var split := 24.0 if mobile else 42.0
			var horizon := 80.0 if mobile else 120.0
			add_stand(mesh,positions,0.0,split if mesh!=bare else horizon,mobile)
			if mesh!=bare: add_stand(far_mesh,positions,split,horizon,mobile)
	art.finish()

func add_stand(mesh: ArrayMesh, placements: Array, near: float, far: float,mobile := false) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	for i in placements.size(): batch.set_instance_transform(i,placements[i])
	var stand := MultiMeshInstance3D.new()
	stand.multimesh = batch
	stand.visibility_range_begin = near
	# Clusters cover 25m cells; padded culling avoids cutting off the near
	# edge of a cluster before the materials have faded out at 80m.
	stand.visibility_range_end = far+(24.0 if mobile and far>=80.0 else 0.0)
	stand.visibility_range_begin_margin = 2.0
	stand.visibility_range_end_margin = 2.0
	add_child(stand)

func begin_surface(mat: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	return st

func vertex(st: SurfaceTool, p: Vector3, uv: Vector2) -> void:
	st.set_uv(uv)
	st.add_vertex(p)

func twig(a: Vector3,b: Vector3,r0: float,r1: float,sides: int) -> void:
	var axis := (b-a).normalized()
	var right := axis.cross(Vector3.FORWARD)
	if right.length_squared()<0.001: right = axis.cross(Vector3.RIGHT)
	right = right.normalized()
	var across := axis.cross(right)
	for i in sides:
		var t := TAU*i/sides
		var tt := TAU*(i+1)/sides
		var d := right*cos(t)+across*sin(t)
		var e := right*cos(tt)+across*sin(tt)
		for point in [a+d*r0,b+e*r1,a+e*r0,a+d*r0,b+d*r1,b+e*r1]:
			vertex(woody,point,Vector2(point.x,point.y))

func spray(origin: Vector3, end: Vector3, width: float, sag: float) -> void:
	var axis := end-origin
	var side := axis.cross(Vector3.UP).normalized()*width
	var mid := origin+axis*0.56-Vector3.UP*sag
	var ridge := Vector3.UP*width*.33
	var points := [
		origin-side*.43,origin+ridge*.45,origin+side*.43,
		mid-side-Vector3.UP*sag*.21,mid+ridge,mid+side-Vector3.UP*sag*.35,
		end-side*.48,end+ridge*.16,end+side*.48]
	var uv := [Vector2(0,1),Vector2(.5,1),Vector2(1,1),Vector2(0,.51),Vector2(.5,.51),Vector2(1,.51),Vector2(0,0),Vector2(.5,0),Vector2(1,0)]
	for idx in [0,3,1,1,3,4,1,4,2,2,4,5,3,6,4,4,6,7,4,7,5,5,7,8]:
		vertex(leafy,points[idx],uv[idx])

func cedar(variant: int, distant := false) -> ArrayMesh:
	woody = begin_surface(bark)
	leafy = begin_surface(fir_needles if variant%2 else needles)
	var height := 9.0+variant*0.73
	var lean := Vector3(rng.randf_range(-.6,.6),0,rng.randf_range(-.6,.6))
	for i in 7:
		var t := i/7.0
		var u := (i+1)/7.0
		twig(lean*t*t+Vector3.UP*height*t,lean*u*u+Vector3.UP*height*u,0.32*(1-t)+0.016,0.32*(1-u)+0.016,8)
	var branch_count := 61
	for i in branch_count:
		var t := lerpf(0.15,0.99,i/float(branch_count-1))
		var angle := i*2.39996+rng.randf_range(-0.25,0.25)
		var out := Vector3(cos(angle),0,sin(angle))
		var side := out.cross(Vector3.UP)
		var origin := lean*t*t+Vector3.UP*height*t
		var length := (1.0-t)*3.75*rng.randf_range(0.78,1.21)+0.24
		var elbow := origin+out*length*0.49+Vector3.DOWN*length*(0.11 if variant%2 else 0.21)
		var end := origin+out*length+Vector3.UP*length*rng.randf_range(-0.20,0.07)
		if not distant:
			twig(origin,elbow,0.055*(1-t)+0.013,0.028,5)
			twig(elbow,end,0.028,0.008,4)
		if t < 0.22 and rng.randf()<0.74: continue
		if distant and i%2==1: continue
		for j in (1 if distant else 3):
			var joint := elbow.lerp(end,j*0.29)
			for sign_side in [-1,1]:
				var lobe: Vector3 = (out*0.55+side*sign_side*0.43)*length*(1-j*0.17)
				spray(joint,joint+lobe-Vector3.UP*0.26,length*(0.58 if distant else 0.25),0.18)
		spray(elbow,end+out*0.2,length*(0.42 if distant else 0.21),0.13)
	woody.generate_normals()
	leafy.generate_normals()
	var mesh := woody.commit()
	leafy.commit(mesh)
	return mesh

func snag() -> ArrayMesh:
	woody = begin_surface(bark)
	var bend := Vector3(0.32,4.1,-0.17)
	twig(Vector3.ZERO,bend,0.33,0.21,9)
	twig(bend,Vector3(0.09,6.9,0.4),0.21,0.063,7)
	for i in 10:
		var a := i*2.40
		var root := Vector3(0.22,1.8+i*0.44,0)
		var elbow := root+Vector3(cos(a),0.28,sin(a))*rng.randf_range(.8,1.6)
		twig(root,elbow,.084,.039,6)
		twig(elbow,elbow+Vector3(cos(a)*.4,.7,sin(a)*.45),.039,.006,4)
	woody.generate_normals()
	return woody.commit()
