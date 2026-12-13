extends Node3D

var rng := RandomNumberGenerator.new()
var gust_time := -1.0
var grass_cells := {}
var ground_fires := {}
var st: SurfaceTool
var oats := ShaderMaterial.new()
var meadow_material := ShaderMaterial.new()
var mobile_lod := false

func build(ground: Node3D, relay_at: Vector2,mobile := false) -> void:
	mobile_lod = mobile
	rng.seed = 43914
	meadow_material.shader = preload("res://assets/night_field/meadow.gdshader")
	oats.shader = preload("res://assets/night_field/oat_head.gdshader")
	oats.set_shader_parameter("panicle",preload("res://assets/night_field/wild-oats.png"))
	for material in [meadow_material,oats]:
		material.set_shader_parameter("mobile_fade_range",Vector2(37,45) if mobile else Vector2.ZERO)
	var variants: Array[ArrayMesh] = []
	for species in 3: variants.append(clump(species))
	var saved_rng := rng.state
	var distant: Array[ArrayMesh] = []
	for species in 3: distant.append(clump(species,true))
	rng.state = saved_rng
	var density := FastNoiseLite.new()
	density.seed = 8091
	density.frequency = 0.16
	# Keep spatial batches small enough for useful frustum culling.
	for ix in range(-5,5):
		for iz in range(-3,24):
			var buckets := [[],[],[]]
			for i in 235:
				var p := Vector3(ix*9+rng.randf()*9,0,iz*9+rng.randf()*9)
				var d: float = ground.path_distance(p)
				var patch := density.get_noise_2d(p.x,p.z)
				var meadow := smoothstep(1.0,10.0,p.z)
				if rng.randf()>0.21+meadow*0.67+patch*.34: continue
				if absf(p.x-9)<6.0 and absf(p.z+23)<7.7: continue
				var species := rng.randi_range(0,2)
				if patch<0 and species==2: species = 0
				var height := rng.randf_range(0.68,1.25)*(0.54+meadow*0.58)
				height *= 1.-.82*preload("res://night_terrain.gd").cart_ruts(p)
				height *= lerpf(.34,.92,smoothstep(-.4,.24,patch))
				height *= smoothstep(1.05,2.10,Vector2(p.x,p.z).distance_to(relay_at))
				var lookout_strip := Vector2(p.x+7.1,p.z-clampf(p.z,169.0,181.0)).length()
				height *= lerpf(.12,1,smoothstep(.9,2.4,lookout_strip))
				var arena := Vector2(p.x,p.z).distance_to(relay_at+Vector2(1.8,-3))
				height *= lerpf(.28,1,smoothstep(3.5,8,arena))
				if height < 0.13: continue
				p.y = ground.elevation(p,d)-0.03
				if height>.30:
					grass_cells[Vector2i(floori(p.x),floori(p.z))] = p
				var scale_xz := rng.randf_range(0.72,1.16)
				var basis := Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(scale_xz,height,scale_xz))
				buckets[species].append(Transform3D(basis,p))
			for species in 3:
				var positions: Array = buckets[species]
				if positions.is_empty(): continue
				grass_batch(positions,variants[species],0,12 if mobile else 24)
				grass_batch(positions,distant[species],12 if mobile else 24,45 if mobile else 76)

func ignite_near(point: Vector3) -> void:
	var cell := Vector2i(floori(point.x),floori(point.z))
	if not grass_cells.has(cell): return
	var base: Vector3 = grass_cells[cell]
	if point.y<base.y-.12 or point.y>base.y+.85: return
	if not ground_fires.has(cell):
		if ground_fires.size()>=40: return
		var effect := preload("res://field_flamer.gd").flames(self,base+Vector3.UP*.23,.32)
		ground_fires[cell] = [effect,0.]
	ground_fires[cell][1] = 3.5

func _physics_process(dt: float) -> void:
	if ground_fires.is_empty(): return
	for cell in ground_fires.keys():
		var patch: Array = ground_fires[cell]
		patch[1] -= dt
		patch[0].emitting = patch[1]>.55
		if patch[1]<=0:
			patch[0].queue_free()
			ground_fires.erase(cell)

func grass_batch(positions: Array, mesh: ArrayMesh, near_distance: float,far_distance: float) -> void:
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.mesh = mesh
	plants.instance_count = positions.size()
	for i in positions.size(): plants.set_instance_transform(i,positions[i])
	var group := MultiMeshInstance3D.new()
	group.multimesh = plants
	group.visibility_range_begin = near_distance
	# A batch spans a nine-metre cell. Give the last batch enough padding for
	# every individual plant to finish its shader fade before the batch culls.
	group.visibility_range_end = far_distance+(7.0 if mobile_lod and near_distance>0 else 0.0)
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)

func vertex(p: Vector3, h: float, side: float, is_seed: float) -> void:
	st.set_color(Color(is_seed,0,0))
	st.set_uv(Vector2(side,h))
	st.add_vertex(p)

func ribbon(a: Vector3,b: Vector3,edge: Vector3,w0: float,w1: float,h0: float,h1: float,seed := 0.0) -> void:
	vertex(a-edge*w0,h0,0,seed)
	vertex(b-edge*w1,h1,0,seed)
	vertex(a+edge*w0,h0,1,seed)
	vertex(a+edge*w0,h0,1,seed)
	vertex(b-edge*w1,h1,0,seed)
	vertex(b+edge*w1,h1,1,seed)

func clump(species: int,distant := false) -> ArrayMesh:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(meadow_material)
	var heads: Array[Vector3] = []
	for i in (6 if distant else 22):
		var theta := rng.randf()*TAU
		var dir := Vector3(cos(theta),0,sin(theta))
		var edge := Vector3(-dir.z,0,dir.x)
		var base := dir*rng.randf_range(0.04,0.47)
		var h := rng.randf_range(0.39,1.22)
		var middle := base + Vector3.UP*h*0.62+dir*0.11
		var tip := base+Vector3.UP*h+dir*rng.randf_range(0.24,0.58)
		var width := rng.randf_range(0.012,0.031)*(1.65 if distant else 1.)
		ribbon(base,middle,edge,width*0.6,width,0,0.55)
		ribbon(middle,tip,edge,width,0.001,0.55,1.0)
	if species>0:
		for i in (2 if distant else (4 if species==1 else 7)):
			var theta := rng.randf()*TAU
			var dir := Vector3(cos(theta),0,sin(theta))
			var edge := dir.cross(Vector3.UP)
			var base := dir*rng.randf_range(0.05,0.44)
			var h := rng.randf_range(1.0,1.6)
			var stem := base+Vector3.UP*h+dir*0.19
			ribbon(base,stem,edge,0.008,0.006,0,0.94)
			heads.append(stem)
	st.generate_normals()
	var mesh := st.commit()
	if not heads.is_empty():
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(oats)
		for base in heads:
			var turn := rng.randf()*TAU
			for offset in [0.0,PI*.5]:
				var edge := Vector3(cos(turn+offset),0,sin(turn+offset))*rng.randf_range(.065,.099)
				var top := base+Vector3.UP*.205+Vector3(.035,0,.021)
				var points := [base-edge,base+edge,top-edge,top+edge]
				var tex := [Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,0)]
				for idx in [0,2,1,1,2,3]:
					st.set_uv(tex[idx])
					st.add_vertex(points[idx])
		st.generate_normals()
		st.commit(mesh)
	return mesh

func disturb(p: Vector2) -> void:
	gust_time = 0.0
	for material in [meadow_material,oats]: material.set_shader_parameter("rush_origin",p)

func track_crawlers(crawlers: Array[CharacterBody3D],viewer: Vector3) -> void:
	var trails := Vector4(10000,10000,10000,10000)
	for i in mini(2,crawlers.size()):
		var crawler := crawlers[i]
		if crawler.dead or not crawler.active or crawler.position.distance_squared_to(viewer)>625: continue
		var tip := crawler.position + crawler.velocity.limit_length(1)*.48
		if i==0:
			trails.x = tip.x
			trails.y = tip.z
		else:
			trails.z = tip.x
			trails.w = tip.z
	for material in [meadow_material,oats]: material.set_shader_parameter("crawler_tips",trails)

func update_gust(dt: float) -> void:
	if gust_time<0.0: return
	gust_time += dt
	for material in [meadow_material,oats]: material.set_shader_parameter("rush_time",gust_time)
	if gust_time>=3.4:
		gust_time = -1.0
		for material in [meadow_material,oats]: material.set_shader_parameter("rush_time",-1.0)
