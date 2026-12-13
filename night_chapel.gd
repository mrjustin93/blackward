extends Node3D
## An original timber chapel for Night Field. Coordinates in this model are
## relative to the nave centre. The porch faces +Z.

const CABINET := Vector3(-2.56,1.35,-5.62)
const Builder = preload("res://night_field_model.gd")
var art: RefCounted
var siding: StandardMaterial3D
var timber: StandardMaterial3D
var slate: StandardMaterial3D
var stone: StandardMaterial3D
var iron: StandardMaterial3D
var trim: StandardMaterial3D
var brass: StandardMaterial3D
var amber: StandardMaterial3D
var glass: Array[StandardMaterial3D] = []
var fixtures: Array[OmniLight3D] = []
var lever := Node3D.new()
var hanging_bell := Node3D.new()
var clapper := Node3D.new()
var power_age := -1.0
var window_shadow := ShaderMaterial.new()
var shadow_pane: MeshInstance3D

func build() -> void:
	art = Builder.new(self)
	siding = art.textured("res://assets/night_field/clapboard","eee5cc",Vector3(0.66,0.59,0.66))
	timber = art.textured("res://assets/night_field/timber","b2a395",Vector3(0.52,0.37,0.52))
	slate = art.textured("res://assets/materials/steel","797c81",Vector3.ONE*0.3,0.48)
	stone = art.textured("res://assets/materials/floor","a7a496",Vector3.ONE*0.55)
	iron = art.paint("333d3d",0.69)
	trim = art.paint("b7ad92")
	brass = art.paint("a38e61",0.65)
	amber = art.paint("e1a45f",0.05,0.27)
	for texture in [preload("res://assets/night_field/oat-glass.jpg"),preload("res://assets/night_field/star-glass.jpg")]:
		var pane := StandardMaterial3D.new()
		pane.albedo_texture = texture
		pane.roughness = 0.37
		pane.cull_mode = BaseMaterial3D.CULL_DISABLED
		pane.emission_enabled = true
		pane.emission_texture = texture
		pane.emission = Color.BLACK
		pane.emission_energy_multiplier = 0.14
		glass.append(pane)
	shell()
	bell_tower()
	porch()
	furnish()
	abandoned_shoes()
	electrical_cabinet()
	art.finish()

func wall(pos: Vector3, size: Vector3) -> void:
	art.box(pos,size,siding)
	art.collider(pos,size)

func shell() -> void:
	# Continuous low plinth and projecting corners give the walls real thickness.
	for side in [-1,1]:
		var x: float = side*4.55
		wall(Vector3(x,0.62,0),Vector3(0.25,1.24,12))
		wall(Vector3(x,3.88,0),Vector3(0.25,0.44,12))
		for z in [-4.5,-1.5,1.5,4.5]:
			# Window modules alternate solid posts and an opening.
			for edge in [-1,1]:
				wall(Vector3(x,2.45,z+edge*1.03),Vector3(0.25,2.42,0.94))
			window(Vector3(x,1.24,z),Vector3(0,0,side),Vector3(side,0,0),1.1,2.42)
		art.box(Vector3(x,0.18,0),Vector3(0.4,0.36,12.14),stone)
		for z in [-5.95,5.95]:
			art.box(Vector3(x,2.1,z),Vector3(0.34,4.0,0.25),trim)
		art.box(Vector3(x,4.02,0),Vector3(0.36,0.22,12.4),trim)
	# Front frame around a real open doorway. Back wall supports the small chancel.
	wall(Vector3(0,2.05,-6),Vector3(9.15,4.1,0.28))
	for side in [-1,1]:
		var x: float = side*2.82
		wall(Vector3(x,.51,6),Vector3(3.49,1.02,.28))
		wall(Vector3(x,3.64,6),Vector3(3.49,.92,.28))
		for edge in [-1,1]:
			wall(Vector3(x+edge*1.14,2.09,6),Vector3(1.22,2.14,.28))
		window(Vector3(x,1.02,6),Vector3.RIGHT,Vector3.BACK,1.08,2.16)
		art.box(Vector3(x,.93,6.13),Vector3(1.34,.13,.34),trim)
		art.box(Vector3(x,.15,6.12),Vector3(3.5,.28,.27),stone)
	wall(Vector3(0,3.56,6),Vector3(2.18,1.08,0.28))
	for z in [-6.0,6.0]:
		art.face(PackedVector3Array([Vector3(-4.64,4,z),Vector3(4.64,4,z),Vector3(0,6.63,z)]),siding)
	for side in [-1,1]:
		var pitch: float = -side*atan2(2.74,4.85)
		art.box(Vector3(2.4*side,5.33,0),Vector3(5.67,0.18,13.0),slate,Vector3(0,0,pitch))
		for r in range(20):
			var z: float = -6.38+r*0.67
			art.beam(Vector3(0,6.78,z),Vector3(side*4.86,4.03,z),0.055,0.055,iron)
		for z in [-6.54,6.54]:
			art.beam(Vector3(0,6.73,z),Vector3(side*4.9,3.95,z),0.16,0.21,trim)
		art.beam(Vector3(side*4.85,3.97,-6.52),Vector3(side*4.85,3.97,6.52),0.17,0.16,iron,true)
	# A suspended plank floor with visible seams, running the length of the nave.
	for i in 36:
		art.box(Vector3(-4.38+i*0.25,0.075,0),Vector3(0.247,0.15,11.87),timber)
	art.collider(Vector3(0,0.075,0),Vector3(9,0.15,12))
	# The threshold slopes down onto the porch so a walking capsule clears the sill.
	var sill := StaticBody3D.new()
	var ramp := ConvexPolygonShape3D.new()
	var corners := PackedVector3Array()
	for x in [-1.08,1.08]:
		for z in [5.85,6.95]:
			corners.append(Vector3(x,-0.12,z))
			corners.append(Vector3(x,0.15 if z<6 else -0.015,z))
	ramp.points = corners
	var collision := CollisionShape3D.new()
	collision.shape = ramp
	sill.add_child(collision)
	add_child(sill)
	art.box(Vector3(0,0.03,6.43),Vector3(2.1,0.08,1.1),timber,Vector3(0.149,0,0))
	for z in [-4.8,-1.6,1.6,4.8]:
		art.beam(Vector3(-4.46,3.86,z),Vector3(4.46,3.86,z),0.16,0.18,timber)
		art.beam(Vector3(0,3.86,z),Vector3(0,6.49,z),0.13,0.13,timber)
		for side in [-1,1]:
			art.beam(Vector3(side*4.46,3.86,z),Vector3(0,6.49,z),0.16,0.18,timber)
			art.beam(Vector3(side*3.85,3.86,z),Vector3(side*2.5,5.02,z),0.11,0.11,timber)

func window(base: Vector3, across: Vector3, outward: Vector3, width: float, height: float) -> void:
	var half := width/2
	var shoulder := height*0.70
	var outline := PackedVector2Array([Vector2(-half,0),Vector2(half,0),Vector2(half,shoulder),
		Vector2(half*0.82,height*0.84),Vector2(0,height),Vector2(-half*0.82,height*0.84),Vector2(-half,shoulder)])
	var polygon := PackedVector3Array()
	for p in outline: polygon.append(base+across*p.x+Vector3.UP*p.y)
	var uv := PackedVector2Array()
	for v in outline: uv.append(Vector2(v.x/width+.5,1.0-v.y/height))
	glazing(polygon,uv,glass[0])
	if base.x<0 and is_equal_approx(base.z,-4.5):
		window_shadow.shader = preload("res://assets/night_field/window_shadow.gdshader")
		var inside := PackedVector3Array()
		for v in polygon: inside.append(v-outward*.009)
		shadow_pane = glazing(inside,uv,window_shadow)
		shadow_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadow_pane.hide()
	# Solid spandrels between the arch and the rectangular timber opening.
	for side in [-1,1]:
		var edge: Vector3 = across*half*side
		var rim := PackedVector3Array([base+edge+Vector3.UP*shoulder,
			base+edge+Vector3.UP*height,base+Vector3.UP*height,
			base+edge*.82+Vector3.UP*height*.84])
		for direction in [-1,1]:
			var skin := PackedVector3Array()
			for v in rim: skin.append(v+outward*.126*direction)
			art.face(skin,siding)
	for face_side in [-1,1]:
		var offset: Vector3 = outward*.13*face_side
		for i in polygon.size():
			art.beam(polygon[i]+offset,polygon[(i+1)%polygon.size()]+offset,.072,.085,trim)
		var centre := base+offset+Vector3.UP*height*.32
		art.beam(centre-across*half,centre+across*half,.021,.023,iron)

func glazing(poly: PackedVector3Array, uv: PackedVector2Array, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,poly.size()-1):
		for j in [0,i,i+1]:
			st.set_uv(uv[j])
			st.add_vertex(poly[j])
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = mat
	add_child(n)
	return n

func bell_tower() -> void:
	var z := 4.05
	art.box(Vector3(0,6.2,z),Vector3(2.05,2.5,2.15),siding)
	art.box(Vector3(0,7.47,z),Vector3(2.38,0.22,2.48),trim)
	for x in [-0.93,0.93]:
		for dz in [-0.97,0.97]:
			art.box(Vector3(x,8.29,z+dz),Vector3(0.18,1.52,0.18),trim)
	add_child(hanging_bell)
	hanging_bell.position = Vector3(0,8.85,z)
	var moving := Builder.new(hanging_bell)
	moving.beam(Vector3(-.71,.03,0),Vector3(.71,.03,0),.12,.12,timber)
	var profile := [Vector2(.10,0),Vector2(.18,-.09),Vector2(.21,-.27),Vector2(.25,-.48),
		Vector2(.35,-.66),Vector2(.44,-.74),Vector2(.45,-.79),Vector2(.39,-.80),
		Vector2(.32,-.69),Vector2(.22,-.48),Vector2(.17,-.24)]
	var casting := SurfaceTool.new()
	casting.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(profile.size()-1):
		for i in 24:
			for corner in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]:
				var az: float = TAU*(i+corner.x)/24
				var part: Vector2 = profile[j+corner.y]
				casting.add_vertex(Vector3(cos(az)*part.x,part.y,sin(az)*part.x))
	casting.generate_normals()
	var cast_metal := brass.duplicate() as StandardMaterial3D
	cast_metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	moving.add(casting.commit(),cast_metal,Transform3D.IDENTITY)
	moving.finish()
	hanging_bell.add_child(clapper)
	var striker := Builder.new(clapper)
	striker.beam(Vector3(0,-.08,0),Vector3(0,-.80,0),.055,.055,iron,true)
	striker.beam(Vector3(0,-.75,0),Vector3(0,-.86,0),.135,.135,iron,true)
	striker.finish()
	for side in [-1,1]:
		art.beam(Vector3(side*.91,8.06,z+1),Vector3(side*.51,8.97,z+1),.09,.13,timber)
		art.beam(Vector3(side*.91,8.06,z-1),Vector3(side*.51,8.97,z-1),.09,.13,timber)
	art.box(Vector3(0,9.1,z),Vector3(2.46,0.22,2.46),trim)
	var steeple := CylinderMesh.new()
	steeple.top_radius = 0.075
	steeple.bottom_radius = 1.82
	steeple.height = 3.46
	steeple.radial_segments = 4
	steeple.rings = 0
	art.add(steeple,slate,Transform3D(Basis(Vector3.UP,PI*0.25),Vector3(0,10.9,z)))
	art.box(Vector3(0,13.05,z),Vector3(0.13,1.23,0.14),brass)
	art.box(Vector3(0,13.24,z),Vector3(0.76,0.13,0.14),brass)

func porch() -> void:
	for side in [-1,1]:
		var x: float = side*1.48
		art.box(Vector3(x,1.4,7.47),Vector3(0.15,2.8,0.15),trim)
		art.collider(Vector3(x,1.4,7.47),Vector3(.15,2.8,.15))
		art.box(Vector3(x,0.18,7.47),Vector3(0.28,0.36,0.28),stone)
		art.beam(Vector3(x,2.2,7.47),Vector3(x-side*0.53,2.78,7.47),0.11,0.11,trim)
		art.box(Vector3(side*0.82,3.14,6.92),Vector3(1.94,0.15,2.0),slate,Vector3(0,0,-side*0.42))
		art.box(Vector3(side*1.1,1.48,6.17),Vector3(0.13,2.96,0.15),trim)
		art.box(Vector3(side*1.02,1.42,5.62),Vector3(0.1,2.83,0.95),timber)
		for y in [0.5,2.26]:
			art.box(Vector3(side*0.96,y,5.69),Vector3(0.05,0.12,0.66),iron)
	# Bargeboards and a projecting drip edge give the porch roof a readable silhouette.
	for side in [-1,1]:
		art.beam(Vector3(0,3.56,7.95),Vector3(side*1.76,2.78,7.95),.13,.16,trim)
		art.beam(Vector3(side*1.67,2.76,5.95),Vector3(side*1.67,2.76,8.02),.1,.12,iron)
	# A leaded star rose faces the open field.
	var centre := Vector3(0,4.94,6.06)
	var poly := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in 32:
		var dir := Vector2(cos(TAU*i/32),sin(TAU*i/32))
		poly.append(centre+Vector3(dir.x,dir.y,0)*.68)
		uv.append(Vector2(.5+dir.x*.5,.5-dir.y*.5))
	glazing(poly,uv,glass[1])
	for i in poly.size():
		art.beam(poly[i]+Vector3.BACK*.018,poly[(i+1)%poly.size()]+Vector3.BACK*.018,.065,.08,trim)
	add_lamp(Vector3(1.42,2.13,6.32),true)

func furnish() -> void:
	for z in [-3.45,-1.55,0.35,2.25,4.15]:
		for side in [-1,1]:
			var x: float = side*2.57
			art.box(Vector3(x,0.56,z),Vector3(2.54,0.11,0.49),timber)
			art.box(Vector3(x,0.34,z+.17),Vector3(2.46,.065,.12),timber)
			if (side<0 and z>1) or (side>0 and z<0):
				var book := Vector3(x+.31,.642,z-.02)
				art.box(book,Vector3(.19,.04,.25),art.paint("544441"),Vector3(0,.16,0))
				art.box(book+Vector3.UP*.020,Vector3(.17,.012,.224),art.paint("b6ae91"),Vector3(0,.16,0))
				art.box(book+Vector3.UP*.030,Vector3(.19,.012,.25),art.paint("544441"),Vector3(0,.16,0))
			art.box(Vector3(x,0.87,z+0.24),Vector3(2.54,0.58,0.10),timber,Vector3(0.10,0,0))
			art.box(Vector3(x,1.18,z+0.27),Vector3(2.61,0.09,0.15),trim)
			for end in [-1,1]:
				art.box(Vector3(x+end*1.2,0.54,z),Vector3(0.13,0.80,0.65),timber)
			art.collider(Vector3(x,0.62,z),Vector3(2.55,0.96,0.62))
	for side in [-1,1]:
		add_lamp(Vector3(side*4.22,2.6,-2.85))
		add_lamp(Vector3(side*4.22,2.6,3.10))
	art.box(Vector3(0,0.95,-5.0),Vector3(2.5,0.16,0.85),timber)
	for x in [-0.94,0.94]:
		art.box(Vector3(x,0.51,-5.0),Vector3(0.24,0.72,0.54),timber)
	art.box(Vector3(0,1.045,-4.96),Vector3(0.68,0.028,0.49),art.paint("928d78"))
	art.box(Vector3(0,2.6,-5.8),Vector3(0.16,1.49,0.12),timber)
	art.box(Vector3(0,2.86,-5.8),Vector3(0.92,0.15,0.12),timber)

func add_lamp(p: Vector3, porch_lamp := false) -> void:
	art.box(p,Vector3(0.21,0.32,0.2),amber)
	for dx in [-0.115,0.115]:
		for dz in [-0.11,0.11]:
			art.box(p+Vector3(dx,0,dz),Vector3(0.022,0.38,0.022),iron)
	for dy in [-0.20,0.20]:
		art.box(p+Vector3.UP*dy,Vector3(0.31,0.065,0.30),iron)
	var bulb := OmniLight3D.new()
	add_child(bulb)
	bulb.position = p + (Vector3.BACK*0.36 if porch_lamp else Vector3.ZERO)
	bulb.omni_range = 5.5
	bulb.light_cull_mask = 1
	bulb.light_color = Color("ffc582")
	bulb.light_energy = 0.34 if porch_lamp else 0.0
	fixtures.append(bulb)

func abandoned_shoes() -> void:
	var mud: Material = art.paint("493c30")
	var leather: Material = art.paint("322a27",.12)
	var sole: Material = art.paint("171819")
	var oval := SphereMesh.new()
	oval.radius = .5
	oval.height = 1
	oval.radial_segments = 12
	oval.rings = 5
	for i in 8:
		var t := float(i)/7
		var side := -1.0 if i%2==0 else 1.0
		var mark := Vector3(.15+1.45*t*t+.09*side,.154,5.83-3.33*t)
		var heading := Basis(Vector3.UP,-.48*t+side*.09)
		for part: Vector3 in [Vector3(0,0,.075),Vector3(.008*side,0,-.051)]:
			var size := Vector3(.070,.004,.081) if part.z>0 else Vector3(.094,.004,.117)
			art.add(oval,mud,Transform3D(heading.scaled_local(size),mark+heading*part))
		for toe in 5:
			var offset := Vector3((toe-2)*.018*side,0,-.121+.004*toe)
			var width := .024-.002*toe
			art.add(oval,mud,Transform3D(heading.scaled_local(Vector3(width,.004,width*1.22)),mark+heading*offset))
	for side: float in [-1.,1.]:
		var shoe := Vector3(1.82+side*.084,.177,2.15)
		art.add(oval,sole,Transform3D(Basis.from_scale(Vector3(.109,.046,.253)),shoe))
		art.add(oval,leather,Transform3D(Basis.from_scale(Vector3(.105,.084,.235)),shoe+Vector3.UP*.030))
		art.add(oval,sole,Transform3D(Basis.from_scale(Vector3(.068,.013,.081)),shoe+Vector3(0,.067,-.038)))

func electrical_cabinet() -> void:
	var p := CABINET
	art.box(p,Vector3(0.66,1.34,0.48),slate)
	art.collider(p,Vector3(0.66,1.34,0.48))
	art.box(p+Vector3(0,0.02,0.258),Vector3(0.51,1.10,0.035),iron)
	for x in [-0.2,0.2]:
		for y in [-0.43,0.47]:
			art.beam(p+Vector3(x,y,0.27),p+Vector3(x,y,0.30),0.04,0.04,brass,true)
	for i in 5:
		art.box(p+Vector3(-0.14+i*0.07,0.30,0.29),Vector3(0.023,0.14,0.035),trim)
	for x in [-.23,.22]:
		art.beam(p+Vector3(x,.69,-.11),p+Vector3(x,2.32,-.11),.046,.046,iron,true)
		for y in [1.15,1.89]:
			art.box(p+Vector3(x,y,-.13),Vector3(.14,.045,.11),brass)
	var pilot: StandardMaterial3D = art.paint("d8843d",.07,.9)
	art.beam(p+Vector3(.154,.43,.28),p+Vector3(.154,.43,.31),.064,.064,pilot,true)
	for y in [-.48,-.36]:
		art.box(p+Vector3(0,y,.29),Vector3(.36,.032,.024),brass)
	var label := Label3D.new()
	label.text = "MAIN  /  01"
	label.font_size = 36
	label.pixel_size = .00105
	label.shaded = true
	label.double_sided = false
	label.outline_size = 0
	label.modulate = Color("c1bba5")
	add_child(label)
	label.position = p+Vector3(0,.14,.30)
	add_child(lever)
	lever.position = p+Vector3(0,-0.08,0.31)
	var moving := Builder.new(lever)
	for x in [-0.13,0.13]:
		moving.beam(Vector3(x,0,0),Vector3(x,0.07,0.19),0.045,0.045,brass)
	moving.beam(Vector3(-0.19,0.07,0.19),Vector3(0.19,0.07,0.19),0.085,0.085,art.paint("b24f31"),true)
	moving.finish()

func restore_power() -> void:
	power_age = 0.0
	lever.rotation.x = -1.28

func update(dt: float) -> void:
	if power_age<0 or power_age>=5: return
	power_age = minf(5,power_age+dt)
	shadow_pane.visible = power_age>1.58 and power_age<3.18
	if shadow_pane.visible: window_shadow.set_shader_parameter("crossing",(power_age-1.58)/1.60)
	var warm := smoothstep(.04,.73,power_age)
	amber.emission_energy_multiplier = lerpf(.27,2.8,warm)
	for pane in glass: pane.emission_energy_multiplier = lerpf(.14,1.05,warm)
	for i in fixtures.size():
		var start := .09+i*.085
		fixtures[i].light_energy = lerpf(.34 if i==0 else 0.0,1.08,smoothstep(start,start+.29,power_age))
	var ring_age := maxf(0,power_age-1.13)
	var decay := exp(-ring_age*1.16)*(1.0-smoothstep(4.2,5.0,power_age))
	hanging_bell.rotation.z = .39*sin(ring_age*6.2)*decay
	clapper.rotation.z = -.31*sin(ring_age*6.2-.22)*decay*smoothstep(0,.10,ring_age)
