extends Node3D
## Salvaged Aster field equipment and old pasture fencing. All dimensions are in metres.
const OFFSET := Vector3(-2.25,0,-1.4)
const Model = preload("res://night_field_model.gd")
var ground: Node3D
var anchor: Vector3
var lamp := OmniLight3D.new()
var optics: StandardMaterial3D
var ready_signal := false
var elapsed := 0.0
var service_gate := Node3D.new()
var gate_released := false
var pasture_gate := Node3D.new()
var pasture_open := false

func build(terrain: Node3D, spawn: Vector3) -> void:
	ground = terrain
	var station := Node3D.new()
	add_child(station)
	var p := spawn + OFFSET
	anchor = at_ground(p)
	station.position = anchor
	station.rotation.y = 0.8
	build_station(station)
	for posts in [
		[Vector2(-6.4,171),Vector2(-3.6,170.7),Vector2(-1,170.4)],
		[Vector2(-10.5,138),Vector2(-13.4,138.3),Vector2(-16,138.7)],
		[Vector2(-2.8,114.4),Vector2(-.2,114.0),Vector2(2.6,114.3)],
		[Vector2(-14.0,30.5),Vector2(-14.4,27.5),Vector2(-14.2,24.5),Vector2(-13.8,21.8),Vector2(-13.3,19.0)],
		[Vector2(1.4,20.3),Vector2(3.4,18.4),Vector2(6.0,17.0),Vector2(8.6,16.0)],
		[Vector2(-4.0,-6.8),Vector2(-2.8,-9.3),Vector2(-1.6,-12.2)],
		[Vector2(16,-13),Vector2(18.6,-13.7),Vector2(21.3,-14.3),Vector2(24.0,-14.2)]
	]:
		build_fence(posts)
	build_cable_posts()
	build_service_gate()
	build_pasture_gate()

func build_pasture_gate() -> void:
	add_child(pasture_gate)
	pasture_gate.position = at_ground(Vector3(-10.5,0,138))
	var m := Model.new(pasture_gate)
	var wood := m.textured("res://assets/night_field/timber","8b775c",Vector3(.7,.4,.7))
	var chain_metal := m.paint("777970",.73)
	for h in [.36,.82]: m.box(Vector3(1.22,h,0),Vector3(2.45,.12,.095),wood)
	m.beam(Vector3(.09,.31,0),Vector3(2.34,.86,0),.085,.09,wood)
	m.box(Vector3(2.36,.59,0),Vector3(.09,.8,.13),wood)
	var link := TorusMesh.new()
	link.inner_radius = .022
	link.outer_radius = .030
	link.rings = 10
	link.ring_segments = 5
	for i in 7:
		var frame := Basis.from_euler(Vector3(PI*.5,i*PI*.5,0)).scaled_local(Vector3(1,1,1.45))
		m.add(link,chain_metal,Transform3D(frame,Vector3(2.35,.82-i*.055,.084)))
	m.collider(Vector3(1.22,.60,0),Vector3(2.44,.74,.12))
	m.finish()

func push_pasture_gate(viewer: Vector3) -> bool:
	if pasture_open: return false
	var approach := pasture_gate.to_local(viewer)
	if approach.x<.24 or approach.x>2.77 or absf(approach.z)>1.18: return false
	pasture_open = true
	return true

func build_service_gate() -> void:
	build_fence([Vector2(-13.3,19),Vector2(-10.65,18.8)])
	build_fence([Vector2(-7.95,18.8),Vector2(-7.15,19.2)])
	add_child(service_gate)
	service_gate.position = at_ground(Vector3(-10.65,0,18.8))
	var gate := Model.new(service_gate)
	var pipe := gate.paint("746e60",.52)
	for y in [.33,.68,1.04]:
		gate.beam(Vector3(0,y,0),Vector3(2.62,y,0),.048,.048,pipe,true)
	for x in [0,1.33,2.62]:
		gate.beam(Vector3(x,.23,0),Vector3(x,1.10,0),.051,.051,pipe,true)
	gate.beam(Vector3(.05,.31,0),Vector3(2.56,1.02,0),.038,.038,pipe,true)
	gate.collider(Vector3(1.31,.64,0),Vector3(2.62,.90,.085))
	gate.finish()

func release_gate() -> void:
	gate_released = true

func at_ground(p: Vector3) -> Vector3:
	return Vector3(p.x,ground.elevation(p),p.z)

func sign_text(parent: Node3D, caption: String, p: Vector3, pixel: float, tint: String) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = 48
	label.pixel_size = pixel
	label.modulate = Color(tint)
	label.outline_size = 0
	label.double_sided = false
	label.shaded = true
	label.position = p
	parent.add_child(label)

func build_station(parent: Node3D) -> void:
	var m := Model.new(parent)
	var steel := m.textured("res://assets/materials/steel","a9aa96",Vector3.ONE*1.3,0.48)
	var chassis := m.paint("394944",0.56)
	var rubber := m.paint("202627")
	var brass := m.paint("ae8b54",0.57)
	var warning := m.paint("ba8b43")
	optics = m.paint("c48c45",0.04,1.0)
	# Outriggers, bolted footplates and telescoping signal mast.
	for side in [-1,1]:
		for depth in [-1,1]:
			var foot := Vector3(side*0.58,0.055,depth*0.42)
			m.box(foot,Vector3(0.24,0.09,0.22),rubber)
			m.beam(foot,Vector3(side*0.25,0.44,depth*0.17),0.10,0.08,steel)
			m.beam(foot+Vector3.UP*.05,foot+Vector3.UP*.08,.08,.08,brass,true)
	m.box(Vector3(0,.82,0),Vector3(.83,.96,.54),chassis)
	m.collider(Vector3(0,.75,0),Vector3(.88,1.5,.58))
	for x in [-.39,.39]:
		m.box(Vector3(x,.82,.285),Vector3(.055,.94,.055),steel)
	for y in [.38,1.28]:
		m.box(Vector3(0,y,0),Vector3(.9,.072,.61),steel)
	for j in 6:
		m.box(Vector3(-.19+j*.076,.53,.283),Vector3(.038,.12,.024),rubber)
	m.box(Vector3(0,1.02,.293),Vector3(.66,.29,.034),rubber)
	sign_text(parent,"ASTER",Vector3(0,1.07,.316),.0016,"b4cbc1")
	sign_text(parent,"FIELD RELAY",Vector3(0,.965,.317),.0009,"d2b981")
	for x in [-.27,.27]:
		m.box(Vector3(x,.745,.288),Vector3(.067,.052,.04),optics)
	m.beam(Vector3(0,1.29,0),Vector3(0,2.18,0),.085,.085,steel,true)
	m.beam(Vector3(0,1.34,0),Vector3(0,1.77,0),.13,.13,chassis,true)
	for y in [1.61,1.67,2.13]:
		m.beam(Vector3(0,y,0),Vector3(0,y+.033,0),.16,.16,warning,true)
	# Ribbed beacon lens inside four protective wires.
	for j in 7:
		var y := 2.20+j*.035
		m.beam(Vector3(0,y,0),Vector3(0,y+.033,0),.225 if j%2 else .245,.225 if j%2 else .245,optics,true)
	for y in [2.15,2.46]:
		m.beam(Vector3(0,y,0),Vector3(0,y+.05,0),.33,.33,chassis,true)
	for i in 4:
		var offset := Vector3(cos(i*PI*.5),0,sin(i*PI*.5))*.148
		m.beam(offset+Vector3.UP*2.18,offset+Vector3.UP*2.47,.015,.015,steel,true)
	# A worn concrete pad, battery case and a draped lead anchor the mast in the meadow.
	var concrete := m.textured("res://assets/materials/floor","9c9b8e",Vector3.ONE*1.7)
	m.box(Vector3(0,-.017,0),Vector3(1.51,.09,1.19),concrete)
	var case_pos := Vector3(.98,.23,-.06)
	m.box(case_pos,Vector3(.63,.42,.49),chassis)
	m.box(case_pos+Vector3.UP*.22,Vector3(.66,.065,.51),rubber)
	for x in [-.23,.23]:
		m.box(case_pos+Vector3(x,.011,.254),Vector3(.049,.35,.025),steel)
		m.box(case_pos+Vector3(x,.16,.266),Vector3(.077,.072,.031),brass)
	m.beam(case_pos+Vector3(-.10,.27,0),case_pos+Vector3(-.10,.32,0),.033,.033,rubber)
	m.beam(case_pos+Vector3(.10,.27,0),case_pos+Vector3(.10,.32,0),.033,.033,rubber)
	m.beam(case_pos+Vector3(-.10,.32,0),case_pos+Vector3(.10,.32,0),.033,.033,rubber)
	m.collider(case_pos,Vector3(.63,.44,.49))
	var lead := [Vector3(.40,.68,.03),Vector3(.51,.39,.04),Vector3(.54,.075,.06),
		Vector3(.66,.044,.16),Vector3(.80,.065,.17),case_pos+Vector3(-.16,0,.13)]
	for i in range(1,lead.size()): m.beam(lead[i-1],lead[i],.024,.024,rubber,true)
	m.finish()
	parent.add_child(lamp)
	lamp.position = Vector3(0,2.36,0)
	lamp.light_color = optics.albedo_color
	lamp.light_energy = 0.65
	lamp.omni_range = 5.5

func build_fence(points: Array) -> void:
	var m := Model.new(self)
	var timber := m.textured("res://assets/night_field/timber","9c9078",Vector3(.8,.45,.8))
	var head := m.paint("756a57")
	var previous := Vector3.ZERO
	for i in points.size():
		var p := at_ground(Vector3(points[i].x,0,points[i].y))
		var top := p+Vector3(sin(i*2.9)*.09,1.16+sin(i*2.24)*.13,cos(i*3.2)*.08)
		m.beam(p-Vector3.UP*.1,top,.17,.21,timber)
		for y in [.44,.86]:
			if i>0:
				var broken: bool = i==points.size()-1 and y>.8
				var end: Vector3 = previous.lerp(p,.80)+Vector3.UP*.06 if broken else p+Vector3.UP*y
				m.beam(previous+Vector3.UP*y,end,.10,.14,timber)
			m.box(p+Vector3(0,y,.108),Vector3(.038,.038,.018),head)
		m.collider(p+Vector3.UP*.53,Vector3(.18,1.10,.22))
		if i>0:
			var span := p-previous
			m.collider((p+previous)*.5+Vector3.UP*.47,Vector3(.11,.25,Vector2(span.x,span.z).length()),atan2(span.x,span.z))
		previous = p
	m.finish()

func build_cable_posts() -> void:
	# Short utility service entering the chapel, with visibly sagging insulated lines.
	var m := Model.new(self)
	var wood := m.textured("res://assets/night_field/timber","94816a",Vector3(.7,.32,.7))
	var metal := m.paint("514e45",.62)
	var ceramic := m.paint("a1aa9b",.18)
	var wire := m.paint("262a28")
	var anchors: Array[Vector3] = []
	for xz in [Vector2(25,8),Vector2(21,-5),Vector2(16,-18)]:
		var p := at_ground(Vector3(xz.x,0,xz.y))
		m.beam(p-Vector3.UP*.12,p+Vector3.UP*6.25,.22,.21,wood,true)
		m.box(p+Vector3.UP*5.94,Vector3(1.37,.15,.15),wood)
		m.beam(p+Vector3.UP*5.41,p+Vector3(.52,5.91,0),.04,.04,metal)
		for x in [-.52,.52]:
			for k in 3:
				var y := 6.05+k*.055
				m.beam(p+Vector3(x,y,0),p+Vector3(x,y+.05,0),.11,.11,ceramic,true)
		m.collider(p+Vector3.UP*1.8,Vector3(.23,3.6,.23))
		anchors.append(p+Vector3.UP*6.21)
	anchors.append(Vector3(13.67,4,-22.5))
	for i in range(1,anchors.size()):
		for offset in [-.52,.52]:
			var from: Vector3 = anchors[i-1]+Vector3.RIGHT*offset
			var to: Vector3 = anchors[i]+Vector3.RIGHT*(offset if i<anchors.size()-1 else offset*.3)
			var last: Vector3 = from
			for j in range(1,13):
				var t := j/12.0
				var next: Vector3 = from.lerp(to,t)-Vector3.UP*(4*t*(1-t)*.57)
				m.beam(last,next,.023,.023,wire)
				last = next
	m.finish()

func _process(dt: float) -> void:
	if gate_released:
		service_gate.rotation.y = move_toward(service_gate.rotation.y,-1.48,dt*.67)
	if pasture_open:
		pasture_gate.rotation.y = move_toward(pasture_gate.rotation.y,1.45,dt*2.2)
	if ready_signal and optics.albedo_color!=Color("8adbae"):
		optics.albedo_color = Color("8adbae")
		optics.emission = optics.albedo_color
		lamp.light_color = optics.albedo_color
	elapsed += dt
	var strength := .5+.5*cos(elapsed*(3.4 if ready_signal else 1.25))
	optics.emission_energy_multiplier = 1.6+strength*(2.8 if ready_signal else .55)
	lamp.light_energy = .55+strength*(.95 if ready_signal else .25)
