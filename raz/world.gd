# SPDX-License-Identifier: CC0-1.0
# RAZzle-dazzle. North is -Z. Metre-scale geography is shared by each peer.
extends Node3D

const TYPE = preload("res://ui_theme.gd")
const SURFACE = preload("res://raz/world_surface.gdshader")
const FABRIC = preload("res://raz/world_fence.gdshader")
const SKY = preload("res://assets/night_field/night_sky.gdshader")
const SODIUM := Color("ffc488")
const COLD := Color("a1eddf")
const BLOOD := Color("ee4535")
var grain: Texture2D
var finishes: Dictionary = {}
var batches: Dictionary = {}
var physics := StaticBody3D.new()
var rng := RandomNumberGenerator.new()
var rotor := Node3D.new()
var failing: OmniLight3D
var ballast := StandardMaterial3D.new()
var elapsed := 0.
var unit_box := BoxMesh.new()
var unit_rod := CylinderMesh.new()
var coach_mesh: ArrayMesh

func _ready() -> void:
	rng.seed = 661678
	unit_rod.radial_segments = 16
	unit_rod.rings = 1
	unit_rod.height = 1.
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 57087
	noise.frequency = .057
	noise.fractal_octaves = 6
	var image := noise.get_seamless_image(512,512)
	image.generate_mipmaps()
	grain = ImageTexture.create_from_image(image)
	add_child(physics)
	physics.name = "DistrictCollision"
	_night()
	_lot()
	_drainage()
	_strip()
	_station()
	_flush()
	_marquee()

func _process(delta: float) -> void:
	elapsed += delta
	rotor.rotation.y = -PI*.5 + elapsed*.175
	var cycle := fmod(elapsed,8.4)
	failing.light_energy = .06 if cycle<.065 or (cycle>.11 and cycle<.23) else 2.4+.13*sin(elapsed*37.)
	ballast.emission_energy_multiplier = failing.light_energy

func _night() -> void:
	var env := Environment.new()
	var wrapper := WorldEnvironment.new()
	var sky := ShaderMaterial.new()
	sky.shader = SKY
	sky.set_shader_parameter("moon_direction",Vector3(.37,.31,-.86))
	sky.set_shader_parameter("horizon",Color("405462"))
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a2bdcb")
	env.ambient_light_energy = .18
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = .96
	env.fog_enabled = true
	env.fog_light_color = Color("344651")
	env.fog_light_energy = .72
	env.fog_density = .0061
	env.fog_sky_affect = .17
	env.fog_height = 1.
	env.fog_height_density = .021
	env.glow_enabled = true
	env.glow_intensity = .46
	env.glow_bloom = .03
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 1.35
		env.ssao_intensity = 1.9
		env.ssr_enabled = true
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = .00072
		env.volumetric_fog_length = 90.
		env.volumetric_fog_sky_affect = 0.
		var mist := ShaderMaterial.new()
		mist.shader = preload("res://assets/night_field/ground_mist.gdshader")
		for center in [Vector3(-77,.07,18),Vector3(-24,.2,-79),Vector3(69,.7,24),Vector3(42,.25,83),Vector3(-41,.35,105)]:
			var bank := FogVolume.new()
			bank.position = center
			bank.size = Vector3(27,2.2,39)
			bank.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
			bank.material = mist
			add_child(bank)
	wrapper.environment = env
	add_child(wrapper)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18,157,0)
	sun.light_color = Color("b6d7ff")
	sun.light_energy = .27
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 105.
	sun.light_angular_distance = 1.7
	add_child(sun)

func _mat(code: String) -> Material:
	if finishes.has(code): return finishes[code]
	var mat: Material
	if code.begins_with("+"):
		var lit := StandardMaterial3D.new()
		lit.albedo_color = Color(code.substr(1))
		lit.emission_enabled = true
		lit.emission = lit.albedo_color
		lit.emission_energy_multiplier = 3.5
		mat = lit
	else:
		var paint := ShaderMaterial.new()
		paint.shader = SURFACE
		paint.set_shader_parameter("pigment",Color(code.substr(1)))
		paint.set_shader_parameter("finish",int(code[0]))
		paint.set_shader_parameter("grain",grain)
		mat = paint
	finishes[code] = mat
	return mat

func _hit(p: Vector3,size: Vector3,angle:=Vector3.ZERO) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var node := CollisionShape3D.new()
	node.shape = box
	node.position = p
	node.rotation = angle
	physics.add_child(node)

# Render instances are batched spatially. Collision never includes trim.
func _batch(code: String,t: Transform3D,round_part:=false) -> void:
	var key := Vector3i(floori(t.origin.x/50.),floori(t.origin.z/50.),int(round_part))
	if not batches.has(key): batches[key] = {}
	var section: Dictionary = batches[key]
	if not section.has(code): section[code] = []
	section[code].append(t)

func _flush() -> void:
	for key: Vector3i in batches:
		for code: String in batches[key]:
			var list: Array = batches[key][code]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = unit_rod if key.z else unit_box
			mm.instance_count = list.size()
			for i in list.size(): mm.set_instance_transform(i,list[i])
			var draw := MultiMeshInstance3D.new()
			draw.multimesh = mm
			draw.material_override = _mat(code)
			add_child(draw)
	batches.clear()

func _box(p: Vector3,s: Vector3,code: String,solid:=false,angle:=Vector3.ZERO) -> void:
	_batch(code,Transform3D(Basis.from_euler(angle)*Basis.from_scale(s),p))
	if solid: _hit(p,s,angle)

func _pipe(a: Vector3,b: Vector3,d: float,code: String) -> void:
	var spin := Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	_batch(code,Transform3D(spin*Basis.from_scale(Vector3(d,a.distance_to(b),d)),(a+b)*.5),true)

func _light(p: Vector3,c: Color,reach: float,power: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = c
	l.light_energy = power
	l.light_size = .43
	l.omni_range = reach
	l.omni_attenuation = .94
	l.distance_fade_enabled = true
	l.distance_fade_begin = 105.
	l.distance_fade_length = 35.
	add_child(l)
	return l

func _type(p: Vector3,words: String,width: float,yaw:=0.,ink:=Color("eee9cf"),parent:Node3D=self) -> void:
	var label := Label3D.new()
	label.text = words
	label.font = TYPE.HUD
	label.font_size = 96
	label.pixel_size = width / maxf(1.,label.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x)
	label.outline_size = 0
	label.modulate = ink
	label.shaded = true
	label.double_sided = false
	label.rotation.y = yaw
	label.position = p
	parent.add_child(label)

func _fence(x0: float,x1: float,z: float) -> void:
	var count := ceili((x1-x0)/3.35)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(x1-x0,2.35)
	var panel := MeshInstance3D.new()
	panel.mesh = mesh
	panel.position = Vector3((x0+x1)*.5,1.2,z)
	var chain := ShaderMaterial.new()
	chain.shader = FABRIC
	panel.material_override = chain
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.visibility_range_end = 59.
	add_child(panel)
	_hit(panel.position,Vector3(x1-x0,2.4,.09))
	for i in count+1:
		var x := lerpf(x0,x1,float(i)/count)
		_pipe(Vector3(x,0,z),Vector3(x,2.48,z),.082,"4525f5f")
		_pipe(Vector3(x,2.38,z),Vector3(x,2.86,z+.32),.04,"4525f5f")
	for h in [.1,2.38,2.57,2.71,2.85]:
		var side := z+maxf(0.,h-2.38)*.68
		_pipe(Vector3(x0,h,side),Vector3(x1,h,side),.054 if h<2.5 else .013,"4525f5f")

func _lot() -> void:
	_box(Vector3(37,-.25,0),Vector3(226,.5,180),"15d5c59",true)
	_box(Vector3(34,-.25,-125),Vector3(232,.5,70),"15d5c59",true)
	_hit(Vector3(150,6,-35),Vector3(1,14,250))
	_hit(Vector3(34,6,-160),Vector3(232,14,1))
	# The monolithic west elevation continues outside the district.
	_box(Vector3(-128,25,-109),Vector3(92,52,398),"3787168",true)
	_box(Vector3(-81.95,50.86,-109),Vector3(.54,.42,398),"4424140")
	_box(Vector3(-81.95,.65,-109),Vector3(.15,1.8,398),"3595046")
	for z in range(-160,90,27):
		_pipe(Vector3(-81.81,0,z),Vector3(-81.81,51,z),.21,"457534e")
		for y in range(2,50,5):
			_pipe(Vector3(-81.81,y,z),Vector3(-81.81,y+.09,z),.255,"432312f")
	for side in [-1.,1.]:
		# The top corners meet the road at grade.
		var alpha: float = side*atan(.65/2.)
		var orthogonal := Basis(Vector3.BACK,alpha)*Vector3.UP
		_box(Vector3(-79+side*2.,-.325,0)-orthogonal*.10,Vector3(sqrt(4.+.65*.65),.2,180),"35b5240",true,Vector3(0,0,alpha))
	# A poured apron lets players climb straight out to the residential street.
	var pitch := -atan(.65/4.)
	var up := Basis(Vector3.RIGHT,pitch)*Vector3.UP
	_box(Vector3(-79,-.325,88)-up*.1,Vector3(6,.2,sqrt(16.+.65*.65)),"3646157",true,Vector3(pitch,0,0))
	_box(Vector3(-79,-.77,0),Vector3(2,.24,180),"343372a",true)
	_box(Vector3(-79,-.60,0),Vector3(2.28,.04,180),"52a3e39")
	for z in [-80.,14.,66.]:
		_pipe(Vector3(-81.8,.64,z),Vector3(-80.6,.64,z),.61,"4534232")
		_pipe(Vector3(-80.59,.64,z),Vector3(-80.58,.64,z),.51,"0090e10")
	for pos: Vector3 in [Vector3(-41,0,-46),Vector3(34,0,38),Vector3(52,0,-56)]:
		_box(pos+Vector3(0,.028,0),Vector3(2.1,.056,8),"341392a")
		for x in [-1.,1.]:
			_box(pos+Vector3(x,.035,0),Vector3(.19,.07,8),"38d887d",true)
			_box(pos+Vector3(0,.035,x*4.),Vector3(2.18,.07,.19),"38d887d",true)
		_lamp(pos,7.5,pos.x<40.)
	# Subdivision survey notice marks the south-west approach.
	for x in [-1.2,1.2]:
		_box(Vector3(-53+x,1.43,74),Vector3(.12,2.86,.12),"36a5441")
	_box(Vector3(-53,1.85,74),Vector3(3.38,1.94,.14),"3ccbb91",true)
	_box(Vector3(-53,2.42,73.91),Vector3(3.3,.62,.05),"02b3d36")
	_type(Vector3(-53,2.42,73.87),"PUBLIC NOTICE",2.31,PI)
	_type(Vector3(-53,1.79,73.90),"R3  /  RESIDENTIAL",2.76,PI,Color("34271e"))
	_type(Vector3(-53,1.26,73.90),"HEARING   11   •   08      /      OCCUPANCY   0",2.32,PI,Color("593227"))

func _lamp(o: Vector3,height: float,active: bool) -> void:
	var top := o+Vector3.UP*height
	_pipe(o,top,.146,"43b4140")
	_pipe(o,o+Vector3.UP*.81,.43,"3827569")
	_hit(o+Vector3.UP*height*.5,Vector3(.34,height,.34))
	_pipe(top,top+Vector3(.54,.39,0),.08,"43b4140")
	_pipe(top+Vector3(.54,.39,0),top+Vector3(1.56,.39,0),.08,"43b4140")
	_box(top+Vector3(1.6,.39,0),Vector3(.95,.17,.38),"43b4140")
	_box(top+Vector3(1.63,.28,0),Vector3(.76,.08,.32),"+ffd09c" if active else "347453d")
	if active: _light(top+Vector3(1.63,.16,0),SODIUM,22.,2.1)

func _strip() -> void:
	_fence(-82,-3,-90)
	_fence(3,66,-90)
	_fence(74,80,-90)
	for i in 10:
		var x := -74.75+14.5*i
		var h := rng.randf_range(8.,10.1)
		var o := Vector3(x,0,-103)
		_box(o+Vector3(0,h*.5,-18),Vector3(14.5,h,36),"3958776" if i%3 else "3797d79",true)
		_box(o+Vector3(0,h,-18),Vector3(14.51,.22,36.52),"43c403d")
		_box(o+Vector3(0,h+.72,-4),Vector3(3,1.44,2),"4676861")
		_box(o+Vector3(0,1.1,.05),Vector3(14.5,2.2,.13),"36b6256")
		_pipe(o+Vector3(-6.97,.21,.27),o+Vector3(-6.97,h,.27),.19,"450514c")
		_box(o+Vector3(2,1.31,.17),Vector3(1.55,2.62,.16),"421201e")
		_box(o+Vector3(2,1.28,.25),Vector3(1.36,2.51,.06),"44a5349")
		_box(o+Vector3(2.45,1.03,.34),Vector3(.23,.06,.14),"4acaba0")
		_type(o+Vector3(2,1.9,.29),"R–%02d" % (i+1),.76)
		_box(o+Vector3(2,3.12,.57),Vector3(2.42,.16,1.56),"439443f")
		_box(o+Vector3(2,2.93,.51),Vector3(.67,.12,.32),"+d9a570" if i%3 else "3626561")
		if i%3: _light(o+Vector3(2,2.63,1.12),SODIUM,10.,2.6)
		for j in 6:
			_box(o+Vector3(5,4.62+j*.105,.25),Vector3(1.35,.08,.29),"432373a",false,Vector3(.41,0,0))
		if i%3!=1: _dumpster(o+Vector3(-2.8,0,1.67),i%2==1)
		# The north street has shuttered shopfronts.
		_box(o+Vector3(0,1.83,-36.12),Vector3(13.6,3.66,.22),"419282e")
		for j in 7:
			_box(o+Vector3(-6.6+2.2*j,1.82,-36.27),Vector3(.12,3.67,.12),"451574f")
		_box(o+Vector3(0,3.77,-36.79),Vector3(14.4,.23,1.82),"4453530")
	_box(Vector3(71,.035,-116),Vector3(15.8,.07,51.8),"3847f70",true)
	for z in [-97,-112,-127,-142]:
		_lamp(Vector3(77,0,z),4.7,z!=-112)
	for x in range(-80,150,8):
		_box(Vector3(x,.013,-150),Vector3(3,.023,.12),"3b2a57f")
	_box(Vector3(34,.07,-158),Vector3(232,.14,4),"36b665f",true)
	for x in range(-82,155,19):
		_box(Vector3(x,5,-167),Vector3(18,10,14),"34c504f")
		_box(Vector3(x,3.8,-159.95),Vector3(12,2,.18),"411191b")
		_box(Vector3(x,1.7,-159.7),Vector3(4,3.4,.48),"4393937")
	for x in [-69,-34,1,36,71,106,141]:
		_lamp(Vector3(x,0,-156),6.7,x!=36)

func _dumpster(o: Vector3,ajar: bool) -> void:
	_box(o+Vector3(0,.74,0),Vector3(2.42,1.19,1.46),"433534c",true)
	for y in [.22,1.28]:
		_box(o+Vector3(0,y,0),Vector3(2.58,.094,1.56),"432352e")
	for x in [-1.,1.]:
		for z in [-.49,.49]:
			_pipe(o+Vector3(x-.06,.11,z),o+Vector3(x+.06,.11,z),.22,"01b1f22")
		_box(o+Vector3(x*1.27,.78,0),Vector3(.27,.22,1.47),"4424d40")
	for x in [-.6,.6]:
		var angle := -.65 if x>0 and ajar else 0.
		var pivot := o+Vector3(x,1.38,-.75)
		_box(pivot+Vector3(0,0,.75).rotated(Vector3.RIGHT,angle),Vector3(1.18,.08,1.56),"01f2527",false,Vector3(angle,0,0))
		for j in 5:
			_box(pivot+Vector3(-.42+.21*j,.06,.75).rotated(Vector3.RIGHT,angle),Vector3(.041,.05,1.42),"02e3030",false,Vector3(angle,0,0))
	_type(o+Vector3(0,.79,.736),"REFUSE   ONLY",.95)

func _station() -> void:
	_box(Vector3(80,5.4,0),Vector3(1.3,10.8,180),"2948475",true)
	for z in range(-90,90,2):
		_box(Vector3(80,10.92,z+.99),Vector3(1.66,.24,1.98),"375766f")
	for z in range(-89,90,15):
		_box(Vector3(80,5.45,z),Vector3(1.84,10.9,1.8),"26f6759",true)
		_box(Vector3(80,11,z),Vector3(2.08,.42,2.12),"382786a")
	# Open concourse and glass dispatch counter.
	_box(Vector3(128,6.7,-2),Vector3(30,.72,84),"36c6d65",true)
	_box(Vector3(141,3,-2),Vector3(.56,6.1,82),"386796b",true)
	for z in [-42.,38.]:
		_box(Vector3(132,3,z),Vector3(18,6.3,.56),"37f7770",true)
	for z in range(-40,39,6):
		_box(Vector3(116,3.2,z),Vector3(.48,6.4,.48),"374776e",true)
		_box(Vector3(123,6.39,z),Vector3(21,.37,.33),"43e4548")
		_box(Vector3(124,6.13,z),Vector3(9,.13,.26),"+a7dbdb")
		_light(Vector3(125,5.91,z),COLD,10.,1.)
	for z in [-28.,-19.,11.,20.,29.]:
		for x in [121.,130.]:
			_box(Vector3(x,.47,z),Vector3(.64,.12,4.7),"4575f63",true)
			_box(Vector3(x+.28,.79,z),Vector3(.09,.52,4.7),"4575f63",true)
			for j in range(-2,3):
				_pipe(Vector3(x,0,z+j),Vector3(x,.77,z+j),.058,"4323b3f")
	_box(Vector3(136,1,-2),Vector3(8,2,15),"347534f",true)
	_box(Vector3(136,2.78,-2),Vector3(8,1.52,15),"4192a31",true)
	_box(Vector3(136,3.96,-2),Vector3(8.42,1.01,15.3),"32b3b38",true)
	_box(Vector3(131.85,2,-2),Vector3(.81,.09,15.38),"4888272")
	_type(Vector3(131.77,3.93,-2),"R A Z      /      D I S P A T C H",9.,-PI*.5)
	for z in [-8,-5,-2,1,4]:
		_box(Vector3(131.94,2.79,z),Vector3(.14,1.6,.1),"480715a")
		_box(Vector3(131.61,3.51,z),Vector3(.22,.06,1.35),"+ffd9ac")
		_light(Vector3(130.84,3.18,z),SODIUM,4.,.95)
	# Saw-tooth platform canopy.
	_box(Vector3(106,5,1),Vector3(18,.31,84),"3445152",true,Vector3(0,0,-.068))
	for z in range(-39,42,8):
		_pipe(Vector3(111,0,z),Vector3(111,4.58,z),.37,"4465651")
		_hit(Vector3(111,2.22,z),Vector3(.4,4.44,.4))
		_pipe(Vector3(111,2.56,z),Vector3(103,5,z),.17,"4465651")
		_pipe(Vector3(98,5.28,z),Vector3(114,4.23,z),.31,"4465651")
		_box(Vector3(103,4.71,z),Vector3(2.4,.07,.27),"+d3b382")
		_light(Vector3(104,3.79,z),SODIUM,10.,1.25)
		_box(Vector3(110,3.6,z),Vector3(.14,1.18,1.23),"32c4346")
		_type(Vector3(109.91,3.64,z),"%02d" % (1+(z+39)/8),.77,-PI*.5)
	for z in [-35.,-19.,-3.,21.,37.]:
		_coach(Vector3(101,0,z),z==-3.)
	_pipe(Vector3(92,0,0),Vector3(92,23,0),.84,"4434948")
	_hit(Vector3(92,11,0),Vector3(.86,22,.86))
	_light(Vector3(92,13,1),BLOOD,17.,3.15)
	_box(Vector3(149,1,-35),Vector3(.38,2,249),"35f6862")
	_fence(82,150,-128)

# Swept, rounded coach profile. Material bands share the same cross sections.
func _shell() -> ArrayMesh:
	var sections := [[.32,1.11,5.67],[.48,1.24,5.91],[.74,1.28,5.96],[1.46,1.28,5.95],[1.66,1.278,5.93],[1.83,1.27,5.9],[3.19,1.21,5.64],[3.35,1.18,5.58],[3.46,1.03,5.47],[3.51,.01,.01]]
	var palette := ["423292b","48d9087","3d6d4c0","39d2e29","4b99759","42a4247","4313632","4a29e8e","4a29e8e"]
	var result := ArrayMesh.new()
	for k in sections.size()-1:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := []
		for section in [sections[k],sections[k+1]]:
			var points := PackedVector3Array()
			for quadrant in 4:
				for step in 7:
					var a := (quadrant+step/6.)*PI*.5
					var u := (quadrant+.5)*PI*.5
					var radius := minf(.31,section[1])
					points.append(Vector3((section[1]-radius)*signf(cos(u))+radius*cos(a),section[0],(section[2]-radius)*signf(sin(u))+radius*sin(a)))
			rings.append(points)
		for i in 28:
			var j := (i+1)%28
			for p: Vector3 in [rings[0][i],rings[0][j],rings[1][j],rings[0][i],rings[1][j],rings[1][i]]:
				tool.add_vertex(p)
		tool.generate_normals()
		tool.set_material(_mat(palette[k]))
		tool.commit(result)
	return result

func _coach(o: Vector3,lit: bool) -> void:
	if not coach_mesh: coach_mesh = _shell()
	var body := MeshInstance3D.new()
	body.mesh = coach_mesh
	body.position = o
	add_child(body)
	_hit(o+Vector3.UP*1.73,Vector3(2.57,3.43,11.8))
	for side in [-1.,1.]:
		for z in [-4.15,-2.97,3.9]:
			var axis := o+Vector3(0,.51,z)
			_pipe(axis+Vector3(side*1.18,0,0),axis+Vector3(side*1.33,0,0),1.05,"0131718")
			_pipe(axis+Vector3(side*1.32,0,0),axis+Vector3(side*1.35,0,0),.63,"48f8880")
			_pipe(axis+Vector3(side*1.35,0,0),axis+Vector3(side*1.38,0,0),.29,"4434345")
			for j in 8:
				var stud := axis+Vector3(side*1.35,.239*cos(j*PI*.25),.239*sin(j*PI*.25))
				_pipe(stud,stud+Vector3(.032*side,0,0),.061,"4323635")
		for z in range(-5,6):
			_box(o+Vector3(side*1.25,2.52,z),Vector3(.052,1.46,.061),"4262e32",false,Vector3(0,0,side*.046))
			if abs(z)<3:
				_box(o+Vector3(side*1.287,.94,z),Vector3(.018,1.02,.017),"4313937")
		_pipe(o+Vector3(side*1.16,2.97,5.23),o+Vector3(side*1.53,2.89,5.95),.062,"4232627")
		_box(o+Vector3(side*1.53,2.64,5.95),Vector3(.21,.55,.17),"4232627")
		_box(o+Vector3(side*.91,.72,5.956),Vector3(.46,.22,.047),"+e1d8af" if lit else "4737e7d")
		_box(o+Vector3(side*.98,.84,-5.957),Vector3(.24,.59,.045),"+e22d17" if lit else "462281b")
		_type(o+Vector3(side*1.29,1.12,.19),"RAZ    •    COACHLINES",3.36,side*PI*.5,Color("53372b"))
	_box(o+Vector3(0,3.55,-.55),Vector3(1.72,.24,3.8),"48c8d88")
	for i in 6:
		_box(o+Vector3(0,.64+i*.08,5.97),Vector3(1.18,.034,.05),"4212729")
	_box(o+Vector3(0,3.02,5.85),Vector3(1.95,.36,.075),"0181a1a")
	_type(o+Vector3(0,3.03,5.90),"OUT    OF    SERVICE",1.56,0,SODIUM)
	_light(o+Vector3(-3.93,3.78,2.),COLD,10.,1.75)
	if lit: _light(o+Vector3(0,.8,6.89),SODIUM,7.,1.12)

func _marquee() -> void:
	add_child(rotor)
	rotor.name = "NightExpress"
	rotor.position = Vector3(92,22,0)
	rotor.rotation.y = -PI*.5
	# Oval steel raceway with two rows of wired bulbs.
	var plate := CylinderMesh.new()
	plate.radial_segments = 96
	plate.top_radius = 1.
	plate.bottom_radius = 1.
	var panel := MeshInstance3D.new()
	panel.mesh = plate
	panel.material_override = _mat("4213837")
	panel.transform = Transform3D(Basis(Vector3.RIGHT,PI*.5)*Basis.from_scale(Vector3(14.55,.53,6.9)),Vector3.ZERO)
	rotor.add_child(panel)
	for side in [-1.,1.]:
		var front := Basis(Vector3.UP,0. if side>0 else PI)
		var letters := TextMesh.new()
		letters.font = TYPE.HUD
		letters.text = "RAZ"
		letters.font_size = 180
		letters.pixel_size = .064
		letters.depth = .42
		var sign := MeshInstance3D.new()
		sign.mesh = letters
		sign.material_override = _mat("+ff5636")
		sign.transform = Transform3D(front*Basis.from_scale(Vector3(1.21,1.,1.)),Vector3(0,.12,side*.83))
		rotor.add_child(sign)
		for wing in [-1.,1.]:
			for j in range(3):
				var fin := MeshInstance3D.new()
				fin.mesh = unit_box
				fin.material_override = _mat("+ebad68")
				var size := Vector3(3.85-.73*j,.22,.16)
				fin.transform = Transform3D(Basis.from_scale(size),Vector3(wing*(10.03-.365*j),.76-.73*j,.66*side))
				rotor.add_child(fin)
		var nodes := MultiMesh.new()
		nodes.transform_format = MultiMesh.TRANSFORM_3D
		nodes.instance_count = 112
		var bulb := SphereMesh.new()
		bulb.radial_segments = 8
		bulb.rings = 4
		bulb.radius = .136
		bulb.height = .272
		nodes.mesh = bulb
		for i in nodes.instance_count:
			var a := i*TAU/nodes.instance_count
			nodes.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(13.93*cos(a),6.52*sin(a),.55*side)))
		var rim := MultiMeshInstance3D.new()
		rim.multimesh = nodes
		rim.material_override = _mat("+ffd89a")
		rotor.add_child(rim)
	failing = _light(Vector3(-1.,2.3,-96),SODIUM,9.,2.)
	_pipe(Vector3(-1.6,0,-96),Vector3(-1.6,2.77,-96),.094,"4414943")
	_box(Vector3(-1.35,2.72,-96),Vector3(.79,.16,.28),"4414943")
	ballast.albedo_color = Color("ab976d")
	ballast.emission_enabled = true
	ballast.emission = SODIUM
	finishes["+ffcc92"] = ballast
	_box(Vector3(-1.19,2.57,-96),Vector3(.42,.14,.18),"+ffcc92")
	_hit(Vector3(-1.6,1.38,-96),Vector3(.14,2.76,.14))
	_flush()

# Ditch rushes bend away from the bank. Low patches leave bottles visible.
func _drainage() -> void:
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dry := Color("9c8342")
	var wet := Color("3f482d")
	var grass := StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo = true
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.roughness = .87
	leaves.set_material(grass)
	for patch in 160:
		var side := -1. if rng.randf()<.5 else 1.
		var center := Vector3(-79+side*rng.randf_range(1.28,2.85),0,rng.randf_range(-89,89))
		var stalk := rng.randf_range(.21,1.29)
		for k in 28:
			var base := center+Vector3(rng.randf_range(-.23,.23),0,rng.randf_range(-.74,.74))
			base.y = -.7+maxf(0.,absf(base.x+79.)-1.)*.325
			var angle := rng.randf_range(0.,TAU)
			var curl := Vector3(cos(angle),0,sin(angle))
			var w := Vector3(-curl.z,0,curl.x)*rng.randf_range(.007,.021)
			var rise := stalk*rng.randf_range(.45,1.1)
			var knee := base+Vector3.UP*rise*.61+curl*.08
			var tip := base+Vector3.UP*rise+curl*rng.randf_range(.18,.4)
			var color := wet.lerp(dry,rng.randf())
			for v: Vector3 in [base-w,base+w,knee+w*.57,knee+w*.57,knee-w*.57,base-w,knee-w*.57,knee+w*.57,tip]:
				leaves.set_color(color.darkened(clampf(.55-.7*(v.y-base.y),0.,.55)))
				leaves.add_vertex(v)
	leaves.generate_normals()
	var draw := MeshInstance3D.new()
	draw.mesh = leaves.commit()
	add_child(draw)
	for z in [-80.,14.,66.]:
		# Outlet strainer and rusted sill.
		for j in range(-2,3):
			var y := sqrt(.26*.26-.01*j*j)
			_pipe(Vector3(-80.56,.64-y,z+j*.10),Vector3(-80.56,.64+y,z+j*.10),.022,"4434036")
		_box(Vector3(-80.44,-.49,z),Vector3(1.42,.16,1.32),"3615a46")
