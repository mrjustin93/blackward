extends Node3D
## The player carries an Aster inspection light, built from the same machined
## surfaces, rubber ribs, gloved fingers, and isolated lighting as the ward viewmodels.
const Model = preload("res://night_field_model.gd")
var indicator: StandardMaterial3D
var camera_motion := Vector2.ZERO
var bob_phase := 0.0
var stride := 0.0
var base := Vector3(.260,-.236,-.423)

func casing(m: RefCounted, start: float, finish: float, r0: float, r1: float, mat: Material) -> void:
	var part := CylinderMesh.new()
	part.radial_segments = 16
	part.rings = 0
	part.height = absf(finish-start)
	part.bottom_radius = r0
	part.top_radius = r1
	m.add(part,mat,Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,0,(start+finish)*.5)))

func housing(m: RefCounted, pos: Vector3, size: Vector3, radius: float, mat: Material) -> void:
	var h := size*.5
	var perimeter := [Vector2(-h.x+radius,h.y),Vector2(h.x-radius,h.y),Vector2(h.x,h.y-radius),
		Vector2(h.x,-h.y+radius),Vector2(h.x-radius,-h.y),Vector2(-h.x+radius,-h.y),
		Vector2(-h.x,-h.y+radius),Vector2(-h.x,h.y-radius)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a: Vector2 = perimeter[i]
		var b: Vector2 = perimeter[(i+1)%8]
		var af := Vector3(a.x,a.y,-h.z)
		var bf := Vector3(b.x,b.y,-h.z)
		var ar := Vector3(a.x,a.y,h.z)
		var br := Vector3(b.x,b.y,h.z)
		for v in [af,bf,br,af,br,ar,Vector3(0,0,-h.z),bf,af,Vector3(0,0,h.z),ar,br]:
			st.set_uv(Vector2(v.x+v.z,v.y+v.z)*4.0)
			st.add_vertex(v)
	st.generate_normals()
	m.add(st.commit(),mat,Transform3D(Basis.IDENTITY,pos))

func build() -> void:
	var m := Model.new(self)
	var shell := m.textured("res://assets/materials/steel","9e987a",Vector3.ONE*3.8,.38)
	shell.uv1_world_triplanar = false
	var steel := m.paint("757b78",.66)
	var rubber := m.paint("2c3333")
	var glove := m.paint("535550")
	var fabric := m.paint("4d5754")
	var amber := m.paint("ab8e55",.30)
	indicator = m.paint("8dc6ad",0.0,.68)
	# Chamfered battery housing and shallow reflector at the front.
	housing(m,Vector3(0,-.002,-.029),Vector3(.127,.122,.216),.022,shell)
	housing(m,Vector3(0,-.002,.083),Vector3(.134,.128,.024),.024,rubber)
	housing(m,Vector3(0,-.002,.098),Vector3(.117,.110,.009),.018,steel)
	casing(m,-.127,-.156,.063,.077,amber)
	casing(m,-.155,-.180,.077,.078,rubber)
	casing(m,-.180,-.189,.078,.076,steel)
	for x in [-.052,.052]:
		m.box(Vector3(x,.061,-.038),Vector3(.009,.008,.166),amber)
	# Raised carry handle. The gloved fingers curl over it.
	for z in [-.10,.061]:
		m.beam(Vector3(0,.056,z),Vector3(0,.107,z+.014),.039,.037,steel)
	housing(m,Vector3(0,.105,-.007),Vector3(.047,.034,.176),.010,rubber)
	for j in 6:
		m.box(Vector3(0,.120,-.067+j*.021),Vector3(.045,.006,.007),glove)
	housing(m,Vector3(0,.066,-.107),Vector3(.056,.012,.034),.004,rubber)
	m.box(Vector3(0,.073,-.107),Vector3(.029,.004,.018),indicator)
	for z in [-.090,-.065,-.040,-.015]:
		m.box(Vector3(-.065,-.018,z),Vector3(.005,.047,.010),rubber,Vector3(-.25,0,0))
	# Side latch, keeper screw and an olive fabric cuff provide a readable near end.
	m.box(Vector3(-.069,.022,.057),Vector3(.011,.024,.044),amber)
	var knuckle := SphereMesh.new()
	knuckle.radius = .5
	knuckle.height = 1
	knuckle.radial_segments = 16
	knuckle.rings = 8
	for i in 4:
		var finger := Vector3(-.007,.115,-.048+i*.030)
		m.add(knuckle,glove,Transform3D(Basis(Vector3.FORWARD,-.32)*Basis.from_scale(Vector3(.070,.039,.032)),finger))
		m.add(knuckle,glove,Transform3D(Basis(Vector3.FORWARD,-.24)*Basis.from_scale(Vector3(.029,.048,.031)),finger+Vector3(-.023,-.019,0)))
	m.add(knuckle,glove,Transform3D(Basis(Vector3.RIGHT,-.24)*Basis.from_scale(Vector3(.094,.087,.151)),Vector3(.041,.105,.012)))
	m.add(knuckle,glove,Transform3D(Basis(Vector3.RIGHT,-.36)*Basis.from_scale(Vector3(.034,.044,.083)),Vector3(.038,.077,-.048)))
	m.beam(Vector3(.047,.099,.044),Vector3(.13,-.065,.23),.096,.106,fabric,true)
	m.beam(Vector3(.057,.081,.064),Vector3(.075,.049,.104),.107,.117,rubber,true)
	m.finish()
	for child in get_children():
		if child is GeometryInstance3D:
			child.layers = 2
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scale = Vector3.ONE*.82
	position = base

func animate(dt: float, moving: float, enabled: bool) -> void:
	stride = lerpf(stride,moving,1-exp(-dt*8.0))
	bob_phase += dt*(1.4+stride*7.7)
	camera_motion = camera_motion.lerp(Vector2.ZERO,1-exp(-dt*7.0))
	position = base + Vector3(sin(bob_phase)*.004*stride,cos(bob_phase*2.0)*.003*stride,0)
	rotation = Vector3(-.05+camera_motion.y,.20+camera_motion.x,.09+sin(bob_phase)*.013*stride)
	indicator.emission_energy_multiplier = .75 if enabled else 0.0
