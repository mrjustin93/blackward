extends RefCounted
## Bone-mounted sailor collar, piping, neckerchief and pleated overskirt.
static var skirt: ArrayMesh
static var blouse_trim: ArrayMesh
static var clouded_eye: StandardMaterial3D

static func dress(actor: Node3D) -> void:
	if skirt == null:
		var cloth := StandardMaterial3D.new()
		cloth.vertex_color_use_as_albedo = true
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloth.roughness = .94
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(cloth)
		for i in 48:
			var a := TAU*i/48
			var b := TAU*(i+1)/48
			var shade := Color("293349") if i%3==1 else Color("3d4961")
			quad(st,fold(a,i,true),fold(b,i+1,true),fold(b,i+1,false),fold(a,i,false),shade)
		st.generate_normals()
		skirt = st.commit()
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(cloth)
		for side: float in [-1.0,1.0]:
			var neck := Vector3(.054*side,.159,.042)
			var seam := Vector3(.174*side,.121,.026)
			var tip := Vector3(.014*side,-.004,.155)
			var knot := Vector3(.010*side,.040,.145)
			quad(st,neck,seam,tip,knot,Color("283752"))
			quad(st,seam.lerp(neck,.18),seam.lerp(neck,.23),tip.lerp(knot,.23),tip.lerp(knot,.18),Color("cbcebf"))
			var back := Vector3(.147*side,.011,-.125)
			quad(st,neck,seam,back,Vector3(0,.014,-.137),Color("303e54"))
			quad(st,knot,Vector3(.043*side,.014,.164),Vector3(.048*side,-.087,.162),Vector3(.016*side,-.056,.172),Color("884147"))
		st.generate_normals()
		blouse_trim = st.commit()
	attach(actor,"mixamorig_Hips",skirt)
	attach(actor,"mixamorig_Spine2",blouse_trim)
	var head: Node3D = actor.bone_attachment("mixamorig_Head")
	var clip: MeshInstance3D = actor.game.bevel_box(head,Vector3(.081,.103,.052),Vector3(.014,.018,.071),actor.game.materials.red,.005)
	clip.rotation.x = -.30
	if clouded_eye == null:
		clouded_eye = StandardMaterial3D.new()
		clouded_eye.albedo_color = Color("bac4bc")
		clouded_eye.roughness = .32
	actor.game.sphere(head,Vector3(.030,.083,.091),Vector3(.020,.014,.012),clouded_eye)

static func dress_swordsman(actor: Node3D) -> void:
	var robe := Color("373841")
	var chest: Node3D = actor.bone_attachment("mixamorig_Spine2")
	cloth_panel(chest,.196,.165,.154,-.17,robe)
	var hips: Node3D = actor.bone_attachment("mixamorig_Hips")
	cloth_panel(hips,.166,.197,.11,-.185,robe)
	cloth_panel(hips,.176,.171,.14,.037,Color("532c2d"))
	cloth_panel(hips,.179,.178,.088,.074,Color("95816a"))
	for side in ["Left","Right"]:
		var leg: Node3D = actor.bone_attachment("mixamorig_"+side+"UpLeg")
		cloth_panel(leg,.120,.141,.015,-.565,Color("262c36"))
		var shoulder: Node3D = actor.bone_attachment("mixamorig_"+side+"Arm")
		var sleeve := Node3D.new()
		shoulder.add_child(sleeve)
		sleeve.rotation.z = PI/2 if side=="Left" else -PI/2
		cloth_panel(sleeve,.087,.118,.024,-.254,robe)
	var lapel: MeshInstance3D = actor.game.box(chest,Vector3(.014,.016,.123),Vector3(.054,.288,.012),actor.game.materials.dark)
	lapel.rotation.z = -.50
	var under: MeshInstance3D = actor.game.box(chest,Vector3(-.043,.081,.125),Vector3(.038,.165,.011),actor.game.materials.dark)
	under.rotation.z = .61
	var sheath := Node3D.new()
	hips.add_child(sheath)
	sheath.position = Vector3(.181,.067,-.018)
	sheath.rotation.x = PI*.39
	actor.game.cylinder(sheath,Vector3(0,-.34,0),.022,.69,actor.game.materials.dark)
	actor.game.cylinder(sheath,Vector3.ZERO,.024,.023,actor.game.materials.brass)
	var grip: Node3D = actor.bone_attachment("mixamorig_RightHand")
	var sword := Node3D.new()
	sword.name = "Katana"
	grip.add_child(sword)
	sword.position = Vector3(-.058,0,.021)
	sword.rotation.x = -PI*.42
	actor.game.cylinder(sword,Vector3.ZERO,.016,.17,actor.game.materials.dark)
	actor.game.cylinder(sword,Vector3(0,.09,0),.048,.013,actor.game.materials.metal)
	var blade := SurfaceTool.new()
	blade.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge_light := StandardMaterial3D.new()
	edge_light.albedo_color = Color("bdc7cc")
	edge_light.metallic = .72
	edge_light.roughness = .24
	edge_light.emission_enabled = true
	edge_light.emission = Color("394958")
	edge_light.emission_energy_multiplier = .12
	blade.set_material(edge_light)
	for i in 8:
		var t := float(i)/8
		var u := float(i+1)/8
		var base := Vector3(.066*t*t,.098+.70*t,0)
		var tip := Vector3(.066*u*u,.098+.70*u,0)
		var a := Vector3(.019*(1-.42*t),0,0)
		var b := Vector3(.019*(1-.42*u) if i<7 else 0.,0,0)
		for face: float in [-1.,1.]:
			var ridge := Vector3(0,0,.004*face)
			for edge: float in [-1.,1.]:
				var strip := [base+a*edge,tip+b*edge,tip+ridge,base+ridge]
				if edge*face<0: strip.reverse()
				quad(blade,strip[0],strip[1],strip[2],strip[3],Color.WHITE)
	blade.generate_normals()
	var steel := MeshInstance3D.new()
	steel.mesh = blade.commit()
	sword.add_child(steel)

static func cloth_panel(parent: Node3D, top_radius: float, hem_radius: float, top: float, hem: float, dye: Color) -> void:
	var st := SurfaceTool.new()
	var fabric := StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo = true
	fabric.vertex_color_is_srgb = true
	fabric.roughness = .92
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(fabric)
	for i in 24:
		var a := TAU*i/24
		var b := TAU*(i+1)/24
		var left := Vector3(sin(a),0,.82*cos(a))*(.94 if i%3==1 else 1.)
		var right := Vector3(sin(b),0,.82*cos(b))*(.94 if (i+1)%3==1 else 1.)
		quad(st,left*top_radius+Vector3.UP*top,right*top_radius+Vector3.UP*top,
			right*hem_radius+Vector3.UP*(hem+.012*cos(b*7)),left*hem_radius+Vector3.UP*(hem+.012*cos(a*7)),dye.darkened(.075*(i%3)))
	st.generate_normals()
	var cloth := MeshInstance3D.new()
	cloth.mesh = st.commit()
	parent.add_child(cloth)

static func fold(angle: float,index: int,waist: bool) -> Vector3:
	var inset := .025 if index%3==1 else 0.0
	if waist: return Vector3(sin(angle)*.157,.064,cos(angle)*.122)
	return Vector3(sin(angle)*(.246-inset),-.35+.008*cos(angle*3),cos(angle)*(.206-inset))

static func quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	for point in [a,b,c,a,c,d]:
		st.set_color(color)
		st.add_vertex(point)

static func attach(actor: Node3D,bone: String,mesh: ArrayMesh) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	actor.bone_attachment(bone).add_child(part)
