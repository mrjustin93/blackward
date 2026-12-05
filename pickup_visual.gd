extends RefCounted
## Reusable supply-drop art. All meshes/materials are built once per process.
## build() has no gameplay or physics; the returned geometry starts at local y=0.
## The caller may offset this visual child without moving the collection root.

static var _models: Dictionary = {}
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
static var _textures: Dictionary = {}

static func glow(kind: String) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "PickupLight"
	light.light_color = {"ammo":Color("67e8df"),"health":Color("ffad68"),"battery":Color("c2ef76"),"flamethrower":Color("ff8953")}[kind]
	light.light_energy = 0.75
	light.omni_range = 1.65
	light.omni_attenuation = 1.4
	light.light_volumetric_fog_energy = 0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 22
	light.distance_fade_length = 8
	match kind:
		"ammo": light.position = Vector3(.17,.28,.16)
		"health": light.position = Vector3(-.13,.28,.034)
		"battery": light.position = Vector3(0,.14,0)
		"flamethrower": light.position = Vector3(-.045,.05,-.87)
	return light

static func build(kind: String) -> Node3D:
	var key := kind if kind in ["health","battery"] else "ammo"
	if not _models.has(key):
		match key:
			"health": _models[key] = _health_model()
			"battery": _models[key] = _battery_model()
			_: _models[key] = _ammo_model()
	var root := Node3D.new()
	root.name = "BatteryPack" if key=="battery" else ("MedicalPouch" if key=="health" else "AmmunitionCase")
	var model := MeshInstance3D.new()
	model.name = "SupplyMesh"
	model.mesh = _models[key]
	model.position.y = -model.mesh.get_aabb().position.y
	root.add_child(model)
	return root

static func _material(key: String, color: Color, metallic := 0.0, roughness := 0.85, texture_kind := "", emission := 0.0) -> StandardMaterial3D:
	if _materials.has(key): return _materials[key]
	var material := StandardMaterial3D.new()
	material.resource_name = "Pickup / " + key
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if not texture_kind.is_empty():
		material.albedo_texture = _surface_texture(texture_kind)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	_materials[key] = material
	return material

static func _surface_texture(kind: String) -> Texture2D:
	if _textures.has(kind): return _textures[kind]
	var image := Image.create(128,128,false,Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var grain := fposmod(sin(float(x*71+y*293))*43758.5453,1.0)
			var value := 0.82 + grain*0.18
			if kind == "cloth":
				var woven := (x%4 < 2) != (y%4 < 2)
				value *= 0.90 if woven else 1.0
				if grain < 0.018: value *= 0.68
			else:
				if grain > 0.989 and (x+y)%7 < 3: value = 1.0
				elif grain < 0.025: value *= 0.74
			image.set_pixel(x,y,Color(value,value,value))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	texture.resource_name = "Pickup / " + kind + " grain"
	_textures[kind] = texture
	return texture

static func _part(groups: Dictionary, mesh: Mesh, material: Material, position := Vector3.ZERO, rotation := Vector3.ZERO, scale := Vector3.ONE) -> void:
	if not groups.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups[material] = tool
	var transform := Transform3D(Basis.from_euler(rotation).scaled(scale),position)
	groups[material].append_from(mesh,0,transform)

static func _finish(groups: Dictionary, label: String) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = label
	for material: Material in groups:
		var tool: SurfaceTool = groups[material]
		tool.index()
		tool.commit(result)
		result.surface_set_material(result.get_surface_count()-1,material)
	return result

static func _box(size: Vector3) -> BoxMesh:
	var key := "box" + str(size)
	if _meshes.has(key): return _meshes[key]
	var mesh := BoxMesh.new()
	mesh.size = size
	_meshes[key] = mesh
	return mesh

static func _cylinder(radius: float, height: float, top_radius := -1.0, segments := 12) -> CylinderMesh:
	var upper := radius if top_radius < 0.0 else top_radius
	var key := "cylinder/%s/%s/%s/%s" % [radius,height,upper,segments]
	if _meshes.has(key): return _meshes[key]
	var mesh := CylinderMesh.new()
	mesh.top_radius = upper
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	_meshes[key] = mesh
	return mesh

static func _rounded_box(size: Vector3, radius: float, soft := false) -> ArrayMesh:
	var key := "round/%s/%s/%s" % [size,radius,soft]
	if _meshes.has(key): return _meshes[key]
	var half := size*0.5
	var core := half-Vector3.ONE*radius
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Each face follows a small bevel-aware grid. Shared edge positions/normals
	# keep the silhouette rounded without subdivision-heavy spheres or CSG.
	for axis in 3:
		var u_axis := (axis+1)%3
		var v_axis := (axis+2)%3
		var us := _bevel_steps(half[u_axis],radius,soft)
		var vs := _bevel_steps(half[v_axis],radius,soft)
		for sign_value: float in [-1.0,1.0]:
			var start := vertices.size()
			for v in vs:
				for u in us:
					var point := Vector3.ZERO
					point[axis] = half[axis]*sign_value
					point[u_axis] = u
					point[v_axis] = v
					var nearest := point.clamp(-core,core)
					var normal := (point-nearest).normalized()
					vertices.append(nearest+normal*radius)
					normals.append(normal)
					uvs.append(Vector2(u/size[u_axis]+0.5,v/size[v_axis]+0.5))
			for y in vs.size()-1:
				for x in us.size()-1:
					var a := start+y*us.size()+x
					var b := a+1
					var c := a+us.size()
					var d := c+1
					if sign_value > 0.0: indices.append_array(PackedInt32Array([a,c,b,b,c,d]))
					else: indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_meshes[key] = mesh
	return mesh

static func _bevel_steps(half: float, radius: float, soft: bool) -> PackedFloat32Array:
	if soft: return PackedFloat32Array([-half,-half+radius*0.3,-half+radius,half-radius,half-radius*0.3,half])
	return PackedFloat32Array([-half,-half+radius,half-radius,half])

static func _outline(width: float, height: float, radius: float, center: Vector3, steps := 5) -> PackedVector3Array:
	var points := PackedVector3Array()
	var centers := [Vector2(width*0.5-radius,height*0.5-radius),Vector2(-width*0.5+radius,height*0.5-radius),Vector2(-width*0.5+radius,-height*0.5+radius),Vector2(width*0.5-radius,-height*0.5+radius)]
	for corner in 4:
		for step in steps+1:
			var angle := float(corner)*PI*0.5+float(step)/steps*PI*0.5
			var p: Vector2 = centers[corner]+Vector2(cos(angle),sin(angle))*radius
			points.append(center+Vector3(p.x,p.y,0))
	points.append(points[0])
	return points

static func _tube(points: PackedVector3Array, radius: float, sides := 5) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var side := tangent.cross(Vector3.FORWARD).normalized()
		if side.length_squared() < 0.1: side = Vector3.RIGHT
		var across := tangent.cross(side).normalized()
		for j in sides:
			var angle := TAU*float(j)/sides
			var normal := side*cos(angle)+across*sin(angle)
			vertices.append(points[i]+normal*radius)
			normals.append(normal)
			uvs.append(Vector2(float(j)/sides,float(i)/maxi(1,points.size()-1)))
	for i in points.size()-1:
		for j in sides:
			var a := i*sides+j
			var b := i*sides+(j+1)%sides
			var c := a+sides
			var d := b+sides
			indices.append_array(PackedInt32Array([a,c,b,b,c,d]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func _handle(width: float, rise: float, depth: float, thickness: float, base: float) -> ArrayMesh:
	var key := "handle/%s/%s/%s/%s/%s" % [width,rise,depth,thickness,base]
	if _meshes.has(key): return _meshes[key]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var segments := 12
	for face in 4:
		var start := vertices.size()
		for i in segments+1:
			var t := float(i)/segments
			var p := Vector3(lerpf(-width*0.5,width*0.5,t),base+sin(t*PI)*rise,0)
			var tangent := Vector3(width,cos(t*PI)*PI*rise,0).normalized()
			var up := Vector3(-tangent.y,tangent.x,0)
			for j in 2:
				var section := [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)][(face+j)%4] as Vector2
				vertices.append(p+up*(section.x*thickness*0.5)+Vector3.BACK*(section.y*depth*0.5))
				var normal := [-Vector3.BACK,up,Vector3.BACK,-up][face] as Vector3
				normals.append(normal)
				uvs.append(Vector2(t*2,float(j)))
		for i in segments:
			var a := start+i*2
			indices.append_array(PackedInt32Array([a,a+2,a+1,a+1,a+2,a+3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_meshes[key] = mesh
	return mesh

static func _health_model() -> ArrayMesh:
	var parts := {}
	var canvas := _material("burgundy canvas",Color("6c3e43"),0,0.96,"cloth")
	var flap := _material("faded pouch flap",Color("7e4d50"),0,0.96,"cloth")
	var seam := _material("pouch piping",Color("a5756a"),0,0.91,"cloth",.22)
	var webbing := _material("olive webbing",Color("6c6750"),0,0.94,"cloth")
	var thread := _material("canvas stitching",Color("b2a28a"),0,0.94)
	var patch := _material("medical canvas patch",Color("e0d6b8"),0,0.94,"cloth",.12)
	var zip := _material("aged zip metal",Color("817e71"),0.55,0.72,"metal")
	var shadow := _material("zip backing",Color("302e2b"),0,0.95)
	var marker := _material("warm medical marker",Color("f0c286"),0.05,0.55,"",1.0)
	_part(parts,_rounded_box(Vector3(.48,.25,.25),.052,true),canvas,Vector3(0,.13,0))
	_part(parts,_rounded_box(Vector3(.43,.198,.032),.015,true),flap,Vector3(0,.143,.127))
	_part(parts,_tube(_outline(.438,.208,.045,Vector3(0,.14,.144)),.004),shadow)
	_part(parts,_tube(_outline(.449,.219,.049,Vector3(0,.139,.137)),.0032),seam)
	_part(parts,_tube(_outline(.453,.218,.047,Vector3(0,.138,-.121)),.0028),seam)
	# Cross is a raised canvas patch, not a glowing icon.
	_part(parts,_rounded_box(Vector3(.115,.034,.006),.002),patch,Vector3(.025,.156,.147))
	_part(parts,_rounded_box(Vector3(.034,.117,.006),.002),patch,Vector3(.025,.156,.148))
	# Quiet reinforcing seams on the front pouch.
	for x in [-.17,.175]:
		_part(parts,_tube(PackedVector3Array([Vector3(x,.075,.146),Vector3(x,.208,.146)]),.0009,4),thread)
	# Zipper teeth are batched into a single cached surface.
	var zipper := _outline(.438,.208,.045,Vector3(0,.14,.148),6)
	for i in zipper.size()-1:
		var a := zipper[i]
		var b := zipper[i+1]
		var count := maxi(1,ceili(a.distance_to(b)/.012))
		var direction := b-a
		var rotation := Vector3(0,0,atan2(direction.y,direction.x))
		for n in count:
			_part(parts,_box(Vector3(.0035,.005,.002)),zip,a.lerp(b,(float(n)+.5)/count),rotation)
	_part(parts,_rounded_box(Vector3(.012,.032,.009),.003),zip,Vector3(.211,.088,.151),Vector3(0,0,-.2))
	_part(parts,_tube(PackedVector3Array([Vector3(.213,.075,.154),Vector3(.211,.053,.156),Vector3(.222,.049,.156),Vector3(.226,.071,.154)]),.0015),zip)
	_part(parts,_handle(.23,.075,.045,.012,.25),webbing)
	for x in [-.115,.115]:
		_part(parts,_rounded_box(Vector3(.066,.009,.069),.003),webbing,Vector3(x,.253,0))
		_part(parts,_tube(PackedVector3Array([Vector3(x-.022,.259,-.024),Vector3(x+.022,.259,.024)]),.0009,4),thread)
		_part(parts,_tube(PackedVector3Array([Vector3(x+.022,.259,-.024),Vector3(x-.022,.259,.024)]),.0009,4),thread)
	# A readable cloth bandage roll in the side retaining strap.
	_part(parts,_cylinder(.027,.142,-1,16),patch,Vector3(-.252,.125,.012))
	for ring in 3:
		var points := PackedVector3Array()
		for i in 25:
			var a := float(i)*TAU/24
			points.append(Vector3(-.252+cos(a)*(.006+ring*.007),.197,.012+sin(a)*(.006+ring*.007)))
		_part(parts,_tube(points,.0009,4),thread)
	_part(parts,_box(Vector3(.059,.035,.012)),webbing,Vector3(-.252,.129,.043))
	_part(parts,_box(Vector3(.012,.035,.064)),webbing,Vector3(-.282,.129,.011))
	_part(parts,_box(Vector3(.017,.005,.009)),marker,Vector3(-.13,.263,.034),Vector3(-.12,0,0))
	return _finish(parts,"Medical pouch / shared supply art")

static func _battery_model() -> ArrayMesh:
	var parts := {}
	var sleeve := _material("battery sleeve",Color("73683f"),.32,.65)
	var contacts := _material("battery contacts",Color("c2ab73"),.7,.5)
	var strip := _material("battery charge marker",Color("a8cf82"),.1,.6,"",.45)
	for x: float in [-.072,.072]:
		_part(parts,_cylinder(.071,.26),sleeve,Vector3(x,.15,0))
		_part(parts,_cylinder(.069,.018),contacts,Vector3(x,.289,0))
		_part(parts,_cylinder(.026,.019),contacts,Vector3(x,.307,0))
	_part(parts,_rounded_box(Vector3(.283,.083,.144),.014),sleeve,Vector3(0,.14,0))
	for x: float in [-.065,0.,.065]:
		_part(parts,_box(Vector3(.044,.024,.005)),strip,Vector3(x,.14,.074))
	return _finish(parts,"Flashlight battery pack")

static func _ammo_model() -> ArrayMesh:
	var parts := {}
	var painted := _material("olive case paint",Color("5b6052"),0.33,0.85,"metal")
	var lid := _material("gunmetal case lid",Color("646966"),0.55,0.72,"metal")
	var guard := _material("case corner guards",Color("738c85"),0.6,0.74,"metal",.24)
	var seal := _material("rubber case seal",Color("272d2b"),0,0.93)
	var hardware := _material("case latch hardware",Color("929287"),0.75,0.58,"metal")
	var webbing := _material("olive webbing",Color("6c6750"),0,0.94,"cloth")
	var brass := _material("aged cartridge brass",Color("b09a64"),0.7,0.59,"metal")
	var shell := _material("shotgun shell casing",Color("804849"),0.05,0.83,"cloth")
	var symbol := _material("ammo stencil",Color("c7c1a4"),0.05,0.90,"cloth",.14)
	var marker := _material("teal ammunition marker",Color("74c7bb"),0.05,0.55,"",1.0)
	_part(parts,_rounded_box(Vector3(.50,.20,.27),.018),painted,Vector3(0,.11,0))
	_part(parts,_rounded_box(Vector3(.507,.012,.277),.005),seal,Vector3(0,.208,0))
	_part(parts,_rounded_box(Vector3(.52,.063,.29),.018),lid,Vector3(0,.243,0))
	for x in [-.225,.225]:
		for z in [-.124,.124]:
			_part(parts,_rounded_box(Vector3(.077,.059,.056),.012),guard,Vector3(x,.031,z))
			_part(parts,_rounded_box(Vector3(.071,.048,.057),.012),guard,Vector3(x,.249,z))
	# Two mechanical clasps bridge the lid and case body.
	for x in [-.16,.16]:
		_part(parts,_rounded_box(Vector3(.048,.077,.017),.005),hardware,Vector3(x,.213,.148))
		_part(parts,_box(Vector3(.032,.024,.004)),seal,Vector3(x,.215,.158))
		_part(parts,_cylinder(.008,.048,-1,10),hardware,Vector3(x,.249,.158),Vector3(0,0,PI*.5))
		for y in [.185,.237]:
			_part(parts,_cylinder(.003,.003,-1,8),seal,Vector3(x,y,.158),Vector3(PI*.5,0,0))
	_part(parts,_handle(.24,.06,.044,.011,.274),webbing)
	for x in [-.12,.12]:
		_part(parts,_rounded_box(Vector3(.071,.008,.062),.003),webbing,Vector3(x,.277,0))
	_part(parts,_rounded_box(Vector3(.030,.014,.007),.003),seal,Vector3(.171,.266,.15))
	_part(parts,_box(Vector3(.020,.007,.003)),marker,Vector3(.171,.268,.155))
	# External samples make the shared shell + rifle-round pickup legible.
	for x in [-.208,-.174]:
		_part(parts,_cylinder(.013,.071,-1,12),shell,Vector3(x,.101,.156))
		_part(parts,_cylinder(.014,.015,-1,12),brass,Vector3(x,.058,.156))
		_part(parts,_cylinder(.011,.002,-1,12),seal,Vector3(x,.137,.156))
	for x in [-.137,-.109]:
		_part(parts,_cylinder(.009,.077,-1,10),brass,Vector3(x,.104,.157))
		_part(parts,_cylinder(.006,.027,0,10),brass,Vector3(x,.156,.157))
		_part(parts,_cylinder(.010,.006,-1,10),brass,Vector3(x,.062,.157))
	_part(parts,_rounded_box(Vector3(.14,.037,.012),.004),webbing,Vector3(-.159,.09,.173))
	# Subtle embossed shell/round silhouettes on the front face.
	_part(parts,_tube(_outline(.174,.139,.013,Vector3(.075,.117,.138),3),.0008,4),guard)
	_part(parts,_box(Vector3(.024,.061,.0015)),symbol,Vector3(.047,.115,.139))
	_part(parts,_box(Vector3(.029,.006,.0015)),symbol,Vector3(.047,.082,.14))
	_part(parts,_box(Vector3(.026,.003,.0015)),symbol,Vector3(.047,.147,.14))
	_part(parts,_box(Vector3(.013,.076,.0015)),symbol,Vector3(.101,.12,.139))
	_part(parts,_cylinder(.0065,.025,0,8),symbol,Vector3(.101,.17,.139),Vector3.ZERO,Vector3(1,1,.12))
	_part(parts,_box(Vector3(.019,.005,.0015)),symbol,Vector3(.101,.08,.14))
	# Modest edge chips; these are surface wear, not glowing decorations.
	for chip in [[-.075,.267,.142,.016],[.032,.021,.137,.023],[.217,.108,.138,.013],[-.04,.023,.137,.011]]:
		_part(parts,_box(Vector3(chip[3],.0013,.001)),hardware,Vector3(chip[0],chip[1],chip[2]),Vector3(0,0,-.2))
	return _finish(parts,"Ammunition case / shared supply art")
