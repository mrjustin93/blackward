# SPDX-License-Identifier: CC0-1.0
extends Node3D
## The south end of RAZ. The wood is deterministic so the host and each
## independent client see the same occluders, including the tree line.
const Model = preload("res://night_field_model.gd")
const Woods = preload("res://night_woods.gd")
const Brush = preload("res://night_understory.gd")
const FIELD := "res://assets/night_field/"
const HOUSES := [-38., -21., 21., 40., 61., 92., 112., 134.]
const WEST := -82.
const EAST := 150.
const CENTER := (WEST+EAST)*.5
var rng := RandomNumberGenerator.new()
var art := Model.new(self)
var timber: StandardMaterial3D
var rail: StandardMaterial3D
var iron: StandardMaterial3D
var charcoal: StandardMaterial3D
var concrete: StandardMaterial3D
var trunk_positions := PackedVector3Array()
var ground_mat := ShaderMaterial.new()
var groan: AudioStreamPlayer3D
var until_groan := 3.

static func trail_x(z: float) -> float:
	var distance := z-105.
	return -68. + distance*.27 + 5.5*sin(distance*.083)

func _ready() -> void:
	rng.seed = 731109
	timber = art.textured(FIELD+"timber","978476",Vector3(.47,.38,.47))
	rail = art.textured(FIELD+"timber","e4ded0",Vector3(.63,.45,.63))
	iron = art.paint("394044",.64)
	charcoal = art.paint("181a1b")
	concrete = art.textured(FIELD+"loam","777d81",Vector3.ONE*.36)
	_ground()
	_street()
	_wood()
	_moonbreaks()
	_boundary()
	art.finish()
	if DisplayServer.get_name()!="headless":
		_ambience()

func _ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(EAST-WEST+40.,140.)
	var material := ground_mat
	material.shader = preload("res://raz/forest_ground.gdshader")
	for sample in ["loam","duff"]:
		material.set_shader_parameter(sample,load(FIELD+sample+".jpg"))
		material.set_shader_parameter(sample+"_normal",load(FIELD+sample+"-normal.png"))
		material.set_shader_parameter(sample+"_rough",load(FIELD+sample+"-rough.jpg"))
	plane.material = material
	ground.mesh = plane
	ground.position = Vector3(CENTER,0,160)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	art.collider(Vector3(CENTER,-.5,150),Vector3(EAST-WEST,1,120))

func _boundary() -> void:
	art.collider(Vector3(CENTER,6,210.25),Vector3(EAST-WEST,12,.5))
	for x in [WEST-.25,EAST+.25]:
		art.collider(Vector3(x,6,150),Vector3(.5,12,120))
		# A washed-out bridge at either end of the residential street.
		for i in 6:
			var p := Vector3(x,0,91+i*3)
			art.box(p+Vector3.UP*.39,Vector3(.64,.78,2.94),concrete)
			art.box(p+Vector3.UP*.93,Vector3(.29,.31,2.93),concrete)
			for side in [-1,1]:
				art.box(p+Vector3(.16*side,.92,0),Vector3(.035,.19,.29),art.paint("c98237",.2,.4))
	for side in [WEST,EAST]:
		_fence(Vector3(side,0,109),Vector3(side,0,210))
	_fence(Vector3(WEST,0,210),Vector3(EAST,0,210))

func _fence(a: Vector3, b: Vector3) -> void:
	var steps := ceili(a.distance_to(b)/3.4)
	for j in range(steps+1):
		var p := a.lerp(b,float(j)/steps)
		art.beam(p,p+Vector3.UP*rng.randf_range(1.7,2.1),.13,.12,timber)
	for i in 5:
		var lift := Vector3.UP*(.27+i*.34)
		art.beam(a+lift,b+lift,.032,.029,iron)

func _street() -> void:
	for k in HOUSES.size():
		_house(Vector3(HOUSES[k],0,rng.randf_range(112.8,116.2)),k)
	var prev := Vector3.ZERO
	for j in 10:
		var pole := Vector3(-76+j*24.3,0,106.7)
		var top := pole+Vector3(rng.randf_range(-.22,.22),9.2,.13)
		art.beam(pole,top,.24,.24,timber,true)
		art.collider(pole+Vector3.UP*4,Vector3(.25,8,.25))
		art.box(top,Vector3(.14,.16,2.62),timber)
		for n in [-1,0,1]:
			var ins := Vector3(0,.24,n*1.13)
			art.beam(top+ins-Vector3.UP*.2,top+ins,.12,.12,iron,true)
			if j == 0: continue
			var a := prev+ins
			for i in range(1,11):
				var t := i*.1
				var b: Vector3 = prev.lerp(top,t)+ins-Vector3.UP*4.*t*(1.-t)*(.97+.14*n)
				art.beam(a,b,.032,.032,charcoal)
				a = b
		prev = top
		if j%2 == 0 or j==1:
			var point := pole+Vector3(0,6.7,-2.1)
			art.beam(pole+Vector3.UP*6,point,.095,.095,iron,true)
			art.box(point,Vector3(.42,.17,.94),iron)
			if j!=4:
				art.box(point-Vector3.UP*.1,Vector3(.36,.06,.8),art.paint("ffc582",0,3.7))
				var light := SpotLight3D.new()
				light.position = point-Vector3.UP*.19
				light.rotation.x = -1.36
				light.spot_range = 19.
				light.spot_angle = 59.
				light.light_energy = 3.6
				light.light_color = Color("ffc48c")
				add_child(light)
	# Short reflector guides disappear around the first curve.
	for i in range(0,24):
		var z := 107.+i*4.3
		var p := Vector3(trail_x(z)+(3.36 if i%2 else -3.36),0,z)
		art.box(p+Vector3.UP*.4,Vector3(.1,.8,.1),timber)
		art.box(p+Vector3.UP*.725,Vector3(.11,.084,.11),art.paint("e0cca1",.3,.29))

func _house(p: Vector3, index: int) -> void:
	var floors := 1 if index%3==0 else 2
	var height := 3.05*floors+.34
	var half := rng.randf_range(4.15,5.77)
	var pitch := rng.randf_range(.49,.72)
	var rise := half*tan(pitch)
	var siding := art.textured(FIELD+"clapboard",["b9b8aa","968777","829692","b4af9e"][index%4],Vector3(.28,.34,.28))
	var shale := art.textured(FIELD+"bark","525c60",Vector3(.32,.47,.32))
	art.box(p+Vector3(0,height*.5,4),Vector3(half*2,height,8),siding)
	art.collider(p+Vector3(0,height*.5,4),Vector3(half*2,height,8))
	art.box(p+Vector3(0,.19,4),Vector3(half*2+.18,.38,8.18),concrete)
	for end in [0.,8.]:
		var peak := p+Vector3(0,height,end)
		art.face(PackedVector3Array([peak-Vector3.RIGHT*half,peak+Vector3.UP*rise,peak+Vector3.RIGHT*half]),siding)
		for i in 5:
			art.box(peak+Vector3(0,.54*rise+i*.13,signf(end-4)*.05),Vector3(.86,.061,.085),charcoal)
	for side in [-1.,1.]:
		var outer: float = (half+.42)*side
		var apex := p+Vector3(0,height+rise,4)
		var edge := p+Vector3(outer,height-.42*tan(pitch),4)
		art.box(edge.lerp(apex,.5),Vector3(absf(outer)/cos(pitch),.19,8.96),shale,Vector3(0,0,-side*pitch))
		for end in [-4.49,4.49]:
			var off := Vector3(0,0,end)
			art.beam(edge+off,apex+off,.2,.26,rail)
		art.box(edge,Vector3(.18,.21,9),iron)
		for end in [.07,7.93]:
			art.box(p+Vector3(side*half,height*.5,end),Vector3(.21,height,.21),rail)
		for f in floors:
			var base := p+Vector3(side*half*.6,1.87+f*3.02,-.057)
			_window(base, f==1 and index%3==1 and side<0,index%2==0 and f==0)
			_window(base+Vector3(0,0,8.114),false,false)
		for z in [1.75,5.7]:
			for f in floors:
				var win := p+Vector3(side*(half+.05),1.87+f*3.02,z)
				art.box(win,Vector3(.1,1.62,1.3),rail)
				art.box(win,Vector3(.12,1.46,1.14),charcoal)
				art.box(win,Vector3(.15,.083,1.26),rail)
		art.box(p+Vector3(1.63*side,1.44,-1.52),Vector3(.15,2.84,.15),rail)
	var door := p+Vector3(0,1.44,-.073)
	art.box(door,Vector3(1.38,2.32,.14),rail)
	art.box(door+Vector3.FORWARD*.09,Vector3(1.19,2.2,.07),art.paint("3e322d"))
	art.box(door+Vector3(0,.46,-.14),Vector3(.85,.76,.05),charcoal)
	for side in [-1,1]:
		art.box(door+Vector3(side*.214,-.52,-.136),Vector3(.365,.69,.038),timber)
	art.box(door+Vector3(0,.46,-.174),Vector3(.035,.78,.034),timber)
	art.box(door+Vector3(0,.46,-.174),Vector3(.86,.047,.034),timber)
	art.box(door+Vector3(.46,-.12,-.155),Vector3(.1,.1,.1),iron)
	# Each missing resident left a box at the same approach to their porch.
	var post := Vector3(p.x+1.47,0,106.32)
	art.box(post+Vector3.UP*.52,Vector3(.128,1.04,.128),timber)
	art.box(post+Vector3.UP*1.14,Vector3(.31,.27,.55),iron)
	art.box(post+Vector3(0,1.14,-.285),Vector3(.29,.25,.021),charcoal)
	art.box(post+Vector3(.165,1.28,.06),Vector3(.024,.28,.043),art.paint("a33528"))
	art.box(post+Vector3(.165,1.416,.014),Vector3(.024,.09,.135),art.paint("a33528"))
	if index%3==1:
		var spill := OmniLight3D.new()
		spill.position = p+Vector3(-half*.6,4.89,-.54)
		spill.omni_range = 4.7
		spill.light_color = Color("ffb476")
		spill.light_energy = .54
		add_child(spill)
	if index==0 or index==3 or index==6:
		var sconce := p+Vector3(1.04,2.28,-.23)
		art.box(sconce,Vector3(.14,.245,.17),art.paint("ffc592",.1,2.15))
		art.box(sconce+Vector3.UP*.14,Vector3(.235,.061,.23),iron)
		var pool := OmniLight3D.new()
		pool.position = sconce+Vector3.FORWARD*.29
		pool.omni_range = 6.1
		pool.light_energy = 1.3
		pool.light_color = Color("ffac67")
		add_child(pool)
	art.box(p+Vector3(0,2.88,-.85),Vector3(3.86,.19,2.06),shale,Vector3(-.14,0,0))
	for j in 3:
		art.box(p+Vector3(0,.055+.11*j,-1.12+.12*j),Vector3(3.8,.11,2.24-.24*j),timber)
	art.box(p+Vector3(2.4,height+rise*.4,5.44),Vector3(.89,rise*1.35,1.14),concrete)
	var depth := p.z-2.24-105.
	art.box(Vector3(p.x,.012,105.+depth*.5),Vector3(1.57,.03,depth),concrete)

func _window(p: Vector3, lit: bool, boarded: bool) -> void:
	var glass := art.paint("e0a86e",0,.71) if lit else art.paint("111a21",.49)
	art.box(p,Vector3(1.51,1.85,.12),rail)
	art.box(p,Vector3(1.33,1.68,.17),glass)
	art.box(p,Vector3(.065,1.71,.21),rail)
	art.box(p,Vector3(1.41,.075,.21),rail)
	art.box(p-Vector3.UP*.95,Vector3(1.73,.1,.34),rail)
	if boarded:
		for s in [-1,1]:
			art.box(p+Vector3(0,s*.21,-.15+.03*s),Vector3(2.14,.21,.05),timber,Vector3(0,0,s*.41))

func _clear(p: Vector3, margin: float) -> bool:
	if absf(p.x-trail_x(p.z)) < margin: return false
	if p.z < 127:
		for x in HOUSES:
			if absf(x-p.x) < 5.8+margin*.53: return false
	return true

func _foliage(texture: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = .38
	mat.roughness = .96
	mat.backlight_enabled = true
	mat.backlight = Color("272f1c")
	return mat

func _wood() -> void:
	var trees := Woods.new()
	add_child(trees)
	trees.rng.seed = 24903
	trees.bark = art.textured(FIELD+"bark","c7baa6",Vector3(.45,.29,.45))
	trees.needles = _foliage(preload("res://assets/night_field/cedar-spray.png"))
	trees.fir_needles = _foliage(preload("res://assets/night_field/fir-tip.png"))
	var near: Array[ArrayMesh] = []
	var far: Array[ArrayMesh] = []
	var groups: Array[Dictionary] = []
	for i in 5:
		var state := trees.rng.state
		near.append(trees.cedar(i))
		trees.rng.state = state
		far.append(trees.cedar(i,true))
		groups.append({})
	for i in 2:
		near.append(_widow(trees))
		far.append(near.back())
		groups.append({})
	# Tree roots use one continuous fluted form for all seven silhouettes.
	var base := _buttress(trees)
	var bases := {}
	for i in 2700:
		var p := Vector3(rng.randf_range(WEST-15.,EAST+15.),-.095,rng.randf_range(110.,229.))
		if not _clear(p,4.4) or absf(p.x)<2.7 and p.z<132.: continue
		var viable := true
		for other in trunk_positions:
			if p.distance_squared_to(other)<21.:
				viable = false
				break
		if not viable: continue
		trunk_positions.append(p)
		var variant := rng.randi_range(0,6)
		var size := rng.randf_range(1.75,3.92)
		var height := size*(1.47 if p.z<128. or absf(p.x-trail_x(p.z))<14. else 1.24)
		var frame := Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(size*.81,height,size*.81))
		var cell := Vector2i(floori(p.x/31.),floori(p.z/31.))
		if not groups[variant].has(cell): groups[variant][cell] = []
		groups[variant][cell].append(Transform3D(frame,p))
		if p.x<WEST or p.x>EAST or p.z>210.: continue
		if not bases.has(cell): bases[cell] = []
		bases[cell].append(Transform3D(frame,p))
		var shape := CylinderShape3D.new()
		shape.radius = size*.244
		shape.height = size*4.5
		var col := CollisionShape3D.new()
		col.shape = shape
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.add_child(col)
		body.position = p+Vector3.UP*shape.height*.5
		add_child(body)
	for variant in groups.size():
		var shadow := _shadow_crown(trees,variant)
		for cell in groups[variant]:
			var stand: Array = groups[variant][cell]
			if variant<5:
				trees.add_stand(near[variant],stand,0,42)
				trees.get_child(-1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				trees.add_stand(far[variant],stand,42,215)
			else:
				trees.add_stand(near[variant],stand,0,215)
			trees.get_child(-1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			trees.add_stand(shadow,stand,0.,145.)
			trees.get_child(-1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for cell in bases:
		trees.add_stand(base,bases[cell],0,74)
	_brush()

func _shadow_crown(trees: Woods,variant: int) -> ArrayMesh:
	# Opaque tapered crowns give moving cameras stable dappled shade without
	# drawing every translucent needle into the sun's four shadow cascades.
	trees.woody = trees.begin_surface(charcoal)
	var height := 9.+variant*.73 if variant<5 else 9.
	trees.twig(Vector3.ZERO,Vector3.UP*height,.308,.032,7)
	for i in 18:
		var theta := i*2.4
		var t := .22+i*.041
		var root := Vector3.UP*(height*t)
		var span := Vector3(cos(theta),-.14 if variant<5 else .69,sin(theta))
		var width := .7 if variant<5 else .08
		trees.twig(root,root+span*(1.-t)*4.3,width*(1.-t),.04,4)
	trees.woody.generate_normals()
	return trees.woody.commit()

func _widow(trees: Woods) -> ArrayMesh:
	# Endlessly forking bare crown, with leeward tips clawing back down.
	trees.woody = trees.begin_surface(trees.bark)
	var a := Vector3.ZERO
	for i in 9:
		var b := a+Vector3(rng.randf_range(-.17,.17),1.,rng.randf_range(-.15,.15))
		var r := .33-.034*i
		trees.twig(a,b,r,r-.034,10)
		if i>=2:
			for j in 2:
				var theta := 2.4*i+j*2.87
				var dir := Vector3(cos(theta),rng.randf_range(.18,.82),sin(theta))
				_bough(trees,a,dir,1.38-.07*i,.086-.005*i,3)
		a = b
	trees.woody.generate_normals()
	return trees.woody.commit()

func _bough(trees: Woods,a: Vector3,dir: Vector3,span: float,r: float,depth: int) -> void:
	var b := a+dir*span
	trees.twig(a,b,r,r*.58,5)
	if depth == 0: return
	for s in [-1.,1.]:
		var d := dir.rotated(Vector3.UP,s*rng.randf_range(.18,.85))
		d.y += rng.randf_range(-.76,.62)
		_bough(trees,b,d,span*rng.randf_range(.5,.84),r*.59,depth-1)

func _buttress(trees: Woods) -> ArrayMesh:
	trees.woody = trees.begin_surface(trees.bark)
	for i in 8:
		var angle := i*TAU/8. + rng.randf_range(-.2,.2)
		var out := Vector3(sin(angle),0,cos(angle))
		var a := out*.224+Vector3.UP*rng.randf_range(.23,.45)
		var b := out*.381+Vector3.UP*.061
		var c := out.rotated(Vector3.UP,rng.randf_range(-.31,.31))*rng.randf_range(.56,.86)
		trees.twig(a,b,.066,.09,7)
		trees.twig(b,c,.09,.026,7)
		trees.twig(c,c+out*.18-Vector3.UP*.065,.03,.008,5)
	trees.woody.generate_normals()
	return trees.woody.commit()

func _brush() -> void:
	var f := Brush.new()
	f.rng.seed = 59924
	f.stone.vertex_color_use_as_albedo = true
	f.stone.vertex_color_is_srgb = true
	f.fern_card = _foliage(preload("res://assets/night_field/sword-fern.png"))
	var rock := f.boulder()
	var grass := _sedge(f)
	var shadow := Image.create(544,280,false,Image.FORMAT_L8)
	shadow.fill(Color.WHITE)
	for p in trunk_positions:
		_contact(shadow,p,5.5,.74)
	var fern := f.sword_fern()
	for x in range(-5,8):
		for z in range(5,11):
			var cell := Node3D.new()
			add_child(cell)
			var scatter := Model.new(cell)
			for j in 74:
				var p := Vector3((x+rng.randf())*20,-.024,(z+rng.randf())*20)
				if p.z<108. or not _clear(p,2.44): continue
				var turn := Basis(Vector3.UP,rng.randf()*TAU)
				var s := rng.randf_range(.54,1.6)
				_contact(shadow,p,.93*s,.39)
				if j%5==0:
					var scale_rock := Vector3(.52,.29,.36)*s
					scatter.add(rock,f.stone,Transform3D(turn*Basis.from_scale(scale_rock),p))
				else:
					scatter.add(fern,f.fern_card,Transform3D(turn.scaled(Vector3.ONE*s),p))
			for j in 127:
				var p := Vector3((x+rng.randf())*20,-.018,(z+rng.randf())*20)
				if p.z<108. or not _clear(p,2.08): continue
				var span := rng.randf_range(.36,1.43)
				var turn := Basis(Vector3.UP,rng.randf()*TAU)
				scatter.add(grass,f.leaves,Transform3D(turn.scaled(Vector3.ONE*span),p))
			scatter.finish([f.fern_card,f.leaves])
			for item: MultiMeshInstance3D in cell.get_children():
				item.visibility_range_end = 59
				item.visibility_range_end_margin = 4
	ground_mat.set_shader_parameter("contact",ImageTexture.create_from_image(shadow))
	f.free()

func _contact(map: Image,p: Vector3, radius: float, weight: float) -> void:
	var center := Vector2((p.x-WEST+20.)*2.,(p.z-90.)*2.)
	var r := ceili(radius*2.)
	for x in range(maxi(0,int(center.x)-r),mini(map.get_width(),int(center.x)+r+1)):
		for y in range(maxi(0,int(center.y)-r),mini(map.get_height(),int(center.y)+r+1)):
			var k := center.distance_squared_to(Vector2(x,y))/(4.*radius*radius)
			if k>1.: continue
			var value := minf(map.get_pixel(x,y).r,1.-weight*pow(1.-k,3.))
			map.set_pixel(x,y,Color(value,value,value))

func _sedge(f: Brush) -> ArrayMesh:
	f.leaves.vertex_color_use_as_albedo = true
	f.leaves.vertex_color_is_srgb = true
	f.leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	f.begin(f.leaves)
	for i in 27:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*2.398)
		var blade := dir.cross(Vector3.UP)*rng.randf_range(.007,.021)
		var root := dir*rng.randf_range(.03,.51)
		var reach := rng.randf_range(.18,.55)
		var mid := root+(dir*.25+Vector3.UP*.74)*reach
		var tip := mid+(dir*.63+Vector3.UP*rng.randf_range(-.21,.62))*reach
		var tint := Color("55582d").lerp(Color("a99869"),rng.randf())
		f.tri(root-blade,root+blade,mid-blade,tint.darkened(.42))
		f.tri(mid-blade,root+blade,mid+blade,tint.darkened(.34))
		f.tri(mid-blade,mid+blade,tip,tint)
	f.st.generate_normals()
	return f.st.commit()

func _moonbreaks() -> void:
	var mist := ShaderMaterial.new()
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		mist.shader = load("res://assets/night_field/ground_mist.gdshader")
	for z in [116.,139.,159.,181.,202.]:
		var target := Vector3(trail_x(z),0,z)
		_pool(target,mist)
	for p in [Vector3(0,0,120),Vector3(38,0,166),Vector3(81,0,142),Vector3(134,0,190)]:
		_pool(p,mist)

func _pool(target: Vector3,mist: Material) -> void:
	var ray := SpotLight3D.new()
	ray.position = target+Vector3(5.,11.,-6.5)
	ray.light_color = Color("9bd6ef")
	ray.light_energy = 5.4
	ray.light_volumetric_fog_energy = 2.2
	ray.spot_range = 24.
	ray.spot_angle = 27.
	ray.spot_angle_attenuation = 1.26
	ray.distance_fade_enabled = true
	ray.distance_fade_begin = 64.
	ray.distance_fade_length = 27.
	add_child(ray)
	ray.look_at(target)
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		var bank := FogVolume.new()
		bank.position = target+Vector3.UP*.56
		bank.size = Vector3(21.,3.67,19.)
		bank.material = mist
		add_child(bank)

func _ambience() -> void:
	# A stressed cedar in wind. Slow flex, then brief ratcheting snaps as
	# the strain releases. Vary pitch, delay and source on every event.
	const RATE := 22050
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	var pcm := PackedByteArray()
	pcm.resize(6*RATE)
	var phase := 0.
	var grain := 0.
	for i in RATE*3:
		var t := float(i)/RATE
		var flex := sin(PI*t/3.)
		phase += TAU*(89.+flex*36.+3.*sin(12.*t)+1.6*cos(39.*t))/RATE
		var snap := pow(maxf(0.,sin(9.*t+t*t*28.)),13.)
		grain = lerpf(grain,rng.randf_range(-1.,1.),.18)
		var harmonics := sin(phase)+.36*sin(2.04*phase)+.21*sin(3.94*phase)
		var value := flex*flex*(harmonics*(.21+.15*snap)+grain*(.16+.27*snap))
		pcm.encode_s16(i*2,roundi(29000.*value))
	wave.data = pcm
	groan = AudioStreamPlayer3D.new()
	groan.stream = wave
	groan.max_distance = 49.
	groan.unit_size = 8.
	groan.bus = "Effects"
	groan.volume_db = -11.
	add_child(groan)

func _process(delta: float) -> void:
	if groan==null or not is_visible_in_tree(): return
	until_groan -= delta
	if until_groan>0.: return
	var camera := get_viewport().get_camera_3d()
	if camera==null or camera.global_position.z<84.: return
	var listener := to_local(camera.global_position)
	var local_trees := PackedVector3Array()
	for p in trunk_positions:
		var d := p.distance_squared_to(listener)
		if d>55. and d<1050.: local_trees.append(p)
	if local_trees.is_empty():
		until_groan = 1.
		return
	until_groan = rng.randf_range(8.7,20.)
	groan.position = local_trees[rng.randi_range(0,local_trees.size()-1)]+Vector3.UP*4.1
	groan.pitch_scale = rng.randf_range(.68,1.48)
	groan.play()
