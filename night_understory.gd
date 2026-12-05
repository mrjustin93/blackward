extends Node3D
## Distinct understory silhouettes for the forest section. Build a few mesh
## variants once, then dress the trail with spatially batched instances.
const Model = preload("res://night_field_model.gd")
var rng := RandomNumberGenerator.new()
var ground: Node3D
var leaves := StandardMaterial3D.new()
var fern_card := StandardMaterial3D.new()
var stone := StandardMaterial3D.new()
var st: SurfaceTool

func build(terrain: Node3D) -> void:
	ground = terrain
	rng.seed = 39175
	for mat in [leaves,stone]:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = .96
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	fern_card.albedo_texture = preload("res://assets/night_field/sword-fern.png")
	fern_card.albedo_color = Color("a9b29c")
	fern_card.cull_mode = BaseMaterial3D.CULL_DISABLED
	fern_card.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fern_card.alpha_scissor_threshold = .31
	fern_card.roughness = .95
	var ferns: Array[ArrayMesh] = [fern(),sword_fern(),sword_fern()]
	var stones: Array[ArrayMesh] = [boulder(),boulder(),boulder(),boulder()]
	# Fern banks grow on the shady shoulder; damp boulders break up the treeline.
	for x in range(-3,3):
		for z in range(-2,2):
			var m := Model.new(self)
			for i in 23:
				var p := Vector3((x+rng.randf())*8,0,(z+rng.randf())*8)
				var distance: float = ground.path_distance(p)
				if distance<1.18 or p.z < -14.0 and absf(p.x-9.0)<6.0: continue
				p.y = ground.elevation(p,distance)-.025
				var size := rng.randf_range(.60,1.30)
				var turn := Basis(Vector3.UP,rng.randf()*TAU)
				if rng.randf()<.17:
					var dims := Vector3(rng.randf_range(.4,1.2),rng.randf_range(.18,.55),rng.randf_range(.40,1.15))*size
					m.add(stones[rng.randi_range(0,3)],stone,Transform3D(turn*Basis.from_scale(dims),p))
				elif p.z<8.5:
					var fern_id := rng.randi_range(0,2)
					m.add(ferns[fern_id],leaves if fern_id==0 else fern_card,Transform3D(turn*Basis.from_scale(Vector3.ONE*size),p))
			m.finish([leaves,fern_card])
	fallen_cedar(Vector2(-15,4.7),Vector2(-11,-.3))
	fallen_cedar(Vector2(4,4.1),Vector2(8.2,2.5))
	fallen_cedar(Vector2(15,-11.2),Vector2(19,-9.7))

func begin(mat: Material) -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)

func tri(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	st.set_color(tint)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func fern() -> ArrayMesh:
	begin(leaves)
	var base_color := Color("54714d")
	var light := Color("829467")
	for i in 10:
		var theta := i*2.39996+rng.randf_range(-.28,.28)
		var out := Vector3(cos(theta),0,sin(theta))
		var side := out.cross(Vector3.UP)
		var reach := rng.randf_range(.43,.82)
		var lift := rng.randf_range(.32,.68)
		var last := Vector3.ZERO
		for j in range(1,12):
			var t := j/11.0
			var stem := out*pow(t,1.38)*reach+Vector3.UP*(sin(t*2.14)*lift)
			var tint := base_color.lerp(light,t*.45+rng.randf()*.24)
			tri(last-side*.004,stem,last+side*.004,tint)
			for sign_side in [-1,1]:
				var width := sin(pow(t,.77)*PI)*reach*.21+.009
				var end: Vector3 = stem+side*width*sign_side+out*(.03+.05*t)+Vector3.UP*(.018+width*.12)
				var mid := stem.lerp(end,.52)+Vector3.UP*.012
				var margin := out*(width*.24+.004)
				tri(stem,mid+margin,mid,tint)
				tri(mid,mid+margin,end,tint.lightened(.04))
				tri(stem,mid,mid-margin,tint.darkened(.22))
				tri(mid, end,mid-margin,tint.darkened(.14))
			last = stem
	st.generate_normals()
	return st.commit()

func sword_fern() -> ArrayMesh:
	begin(fern_card)
	for i in 12:
		var angle := i*2.39996+rng.randf_range(-.25,.25)
		var out := Vector3(cos(angle),0,sin(angle))
		var side := out.cross(Vector3.UP)
		var h := rng.randf_range(.36,.71)
		var reach := rng.randf_range(.45,.88)
		var rows := []
		for j in 5:
			var t := j/4.0
			var centre := out*(pow(t,1.26)*reach)+Vector3.UP*h*sin(t*2.14)
			var w := .116*(1.0-.20*t)
			rows.append([centre-side*w,centre+Vector3.UP*(.023*sin(PI*t)),centre+side*w])
		for j in 4:
			for col in 2:
				for pair in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,1)]:
					st.set_uv(Vector2((col+pair.x)*.5,1.0-(j+pair.y)*.25))
					st.add_vertex(rows[j+pair.y][col+pair.x])
	st.generate_normals()
	return st.commit()

func boulder() -> ArrayMesh:
	begin(stone)
	var rings := []
	var count := 9
	var wobble := PackedFloat32Array()
	for i in count: wobble.append(rng.randf_range(.83,1.13))
	for ring in 4:
		var points := PackedVector3Array()
		var radius: float = [.76,1.0,.82,.45][ring]
		var y: float = [-.25,.19,.56,.83][ring]
		for i in count:
			var a := TAU*i/count+ring*.09
			points.append(Vector3(cos(a)*wobble[i]*radius,y+rng.randf_range(-.08,.08),sin(a)*wobble[i]*radius))
		rings.append(points)
	for r in 3:
		for i in count:
			var j := (i+1)%count
			var a: Vector3 = rings[r][i]
			var b: Vector3 = rings[r][j]
			var c: Vector3 = rings[r+1][i]
			var d: Vector3 = rings[r+1][j]
			var tint := Color("656661").lerp(Color("66714c"),clampf((c.y-.27)*1.7,0,1)*rng.randf_range(.58,1.0))
			tri(a,b,c,tint)
			tri(c,b,d,tint.darkened(rng.randf()*.09))
	for i in count:
		tri(rings[3][i],rings[3][(i+1)%count],Vector3(.07,.96,-.08),Color("68744d"))
	st.generate_normals()
	return st.commit()

func fallen_cedar(a: Vector2,b: Vector2) -> void:
	var start := Vector3(a.x,0,a.y)
	var end := Vector3(b.x,0,b.y)
	start.y = ground.elevation(start)+.25
	end.y = ground.elevation(end)+.23
	var m := Model.new(self)
	var bark := m.textured("res://assets/night_field/timber","736451",Vector3(.87,.6,.87))
	var core := m.paint("a18b69")
	var moss := m.paint("59634a")
	var axis := (end-start).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	m.beam(start,end,.55,.52,bark,true)
	m.collider((start+end)*.5,Vector3(.42,.38,start.distance_to(end)),atan2(axis.x,axis.z))
	m.beam(end,end+axis*.025,.46,.43,core,true)
	for i in 8:
		var joint := start.lerp(end,.08+i*.113)
		var tip := joint+side*rng.randf_range(-.6,.6)+Vector3.UP*rng.randf_range(.21,.62)
		m.beam(joint,tip,.07,.078,bark,true)
		var root := joint+Vector3.UP*.232
		m.beam(root,root+axis*rng.randf_range(.24,.65),.12,.12,moss,true)
	m.finish()
