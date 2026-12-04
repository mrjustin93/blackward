extends Node3D

const Figures = preload("res://visuals.gd")

const CELL := 1.2
const HEIGHT := 2.85
const ROOM_SCALE := Vector3(0.6,1.0,0.6)
var game: Node3D
var cells: Dictionary = {}
var blocked: Dictionary = {}
var rooms: Array[Dictionary] = []
var nav := AStarGrid2D.new()
var floor_material: Material
var finish := Vector3.ZERO
var reachable: Dictionary = {}
var nav_ready := false

func build() -> void:
	var centers := [Vector2i(0,0),Vector2i(20,0),Vector2i(20,-23),Vector2i(-3,-23),Vector2i(-3,-44),Vector2i(19,-44),Vector2i(19,-66),Vector2i(42,-66),Vector2i(42,-89),Vector2i(19,-89)]
	var entries := [Vector2i(0,5),Vector2i(-7,0),Vector2i(0,7),Vector2i(8,0),Vector2i(0,7),Vector2i(-7,0),Vector2i(0,7),Vector2i(-8,0),Vector2i(0,8),Vector2i(8,0)]
	var exits := [Vector2i(7,0),Vector2i(0,-7),Vector2i(-7,0),Vector2i(0,-6),Vector2i(7,0),Vector2i(0,-7),Vector2i(7,0),Vector2i(0,-8),Vector2i(-8,0),Vector2i(0,-8)]
	var directions := [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.UP,Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.UP]
	for i in 10:
		var r: Dictionary = {"center":centers[i],"entry":centers[i]+entries[i],"exit":centers[i]+exits[i],"dir":directions[i],"id":i}
		rooms.append(r)
		match i:
			0: add_rect(i,Rect2i(-7,-6,15,13))
			1: add_rect(i,Rect2i(-7,-7,15,15))
			2:
				add_rect(i,Rect2i(-7,-3,15,7))
				add_rect(i,Rect2i(-3,-7,7,15))
			3: add_rect(i,Rect2i(-8,-6,17,13))
			4:
				add_rect(i,Rect2i(-7,-7,15,15))
				cut_rect(i,Rect2i(-3,-3,7,7))
			5:
				add_rect(i,Rect2i(-7,-3,11,7))
				add_rect(i,Rect2i(-1,-7,5,8))
			6: add_rect(i,Rect2i(-7,-7,15,15))
			7: add_rect(i,Rect2i(-8,-8,17,17))
			8: add_rect(i,Rect2i(-8,-8,17,17))
			9:
				add_rect(i,Rect2i(-8,-6,17,13))
				add_rect(i,Rect2i(-6,-8,13,17))
	for i in 9:
		corridor(rooms[i].exit,rooms[i+1].entry)
	corridor(rooms[9].exit,rooms[9].exit+Vector2i(0,-5))
	finish = cell_to_world(rooms[9].exit+Vector2i(0,-4))
	build_shell()
	for i in 10:
		decorate(i)
		enclose(i)
		build_gate(i)
	for i in 9:
		var mid: Vector3 = (cell_to_world(rooms[i].exit)+cell_to_world(rooms[i+1].entry))*0.5
		fixture(mid+Vector3(0,2.16,0),i,true)
		var forward := Vector3(rooms[i].dir.x,0,rooms[i].dir.y)
		var angle := atan2(-forward.x,-forward.z)
		var portal := Node3D.new()
		add_child(portal)
		portal.position = mid
		portal.rotation.y = angle
		for side in [-1,1]:
			game.box(portal,Vector3(side*1.70,1.14,0),Vector3(0.10,2.28,0.3),game.materials.metal)
			game.box(portal,Vector3(side*1.61,1.30,0.18),Vector3(0.035,1.5,0.04),game.materials.amber)
		game.box(portal,Vector3(0,2.28,0),Vector3(3.5,0.18,0.3),game.materials.metal)
		game.sign_at(portal,Vector3(0,2.05,0.20),"DECONTAMINATION / %02d" % [i+2],16,Color("dabf8b"))
	game.sign_at(self,finish+Vector3(0,2.05,-1.5),"SURFACE ACCESS\nEVACUATION LIFT",34)
	game.light_at(finish+Vector3(0,2.1,0),Color("8ef0c6"),1.8,8)
	build_navigation()
	for i in 10:
		populate(i)
	print("LAYOUT: %d floor cells, ten distinct wards, nine turning links" % cells.size())

func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(c.x*CELL,0,c.y*CELL)

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))

func add_rect(i: int, rect: Rect2i) -> void:
	for z in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			cells[rooms[i].center+Vector2i(x,z)] = i

func cut_rect(i: int, rect: Rect2i) -> void:
	for z in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			cells.erase(rooms[i].center+Vector2i(x,z))

func corridor(a: Vector2i, b: Vector2i) -> void:
	var p := a
	var d := Vector2i(signi(b.x-a.x),signi(b.y-a.y))
	var perp := Vector2i(-d.y,d.x)
	for _k in 100:
		for side in [-1,0,1]:
			var c: Vector2i = p+perp*side
			if not cells.has(c): cells[c] = -1
		if p == b: break
		p += d

func build_shell() -> void:
	var rows: Dictionary = {}
	var horizontal: Dictionary = {}
	var vertical: Dictionary = {}
	for c: Vector2i in cells:
		if not rows.has(c.y): rows[c.y] = []
		rows[c.y].append(c.x)
		for side in [-1,1]:
			if not cells.has(c+Vector2i(0,side)):
				var edge: int = c.y*2+side
				if not horizontal.has(edge): horizontal[edge] = []
				horizontal[edge].append(c.x)
			if not cells.has(c+Vector2i(side,0)):
				var edge: int = c.x*2+side
				if not vertical.has(edge): vertical[edge] = []
				vertical[edge].append(c.y)
	for z: int in rows:
		for span: Vector2i in spans(rows[z]):
			var p := Vector3((span.x+span.y)*CELL/2,0,z*CELL)
			var size := Vector3((span.y-span.x+1)*CELL,0.3,CELL)
			game.box(self,p-Vector3(0,0.15,0),size,game.materials.floor,true)
			game.box(self,p+Vector3(0,HEIGHT+0.1,0),size,game.materials.ceiling,true)
	for c: Vector2i in cells:
		if cells[c] in [-1,5]:
			game.box(self,cell_to_world(c)+Vector3(0,2.43,0),Vector3(CELL,0.14,CELL),game.materials.ceiling,true)
	for z: int in horizontal:
		for span: Vector2i in spans(horizontal[z]):
			wall(Vector3((span.x+span.y)*CELL/2,HEIGHT/2,float(z)*CELL/2),Vector3((span.y-span.x+1)*CELL,HEIGHT,0.3))
	for x: int in vertical:
		for span: Vector2i in spans(vertical[x]):
			wall(Vector3(float(x)*CELL/2,HEIGHT/2,(span.x+span.y)*CELL/2),Vector3(0.3,HEIGHT,(span.y-span.x+1)*CELL))

func spans(values: Array) -> Array[Vector2i]:
	values.sort()
	var result: Array[Vector2i] = []
	var a: int = values[0]
	var b := a
	for j in range(1,values.size()):
		var v: int = values[j]
		if v > b+1:
			result.append(Vector2i(a,b))
			a = v
		b = v
	result.append(Vector2i(a,b))
	return result

func wall(p: Vector3, dimensions: Vector3) -> void:
	game.box(self,p,dimensions,game.materials.wall,true)
	var trim := dimensions
	trim.y = 1.15
	trim.x += 0.025
	trim.z += 0.025
	game.box(self,Vector3(p.x,0.58,p.z),trim,game.materials.lower)
	trim.y = 0.055
	trim.x += 0.03
	trim.z += 0.03
	game.box(self,Vector3(p.x,1.18,p.z),trim,game.materials.metal)
	trim.y = 0.16
	game.box(self,Vector3(p.x,0.08,p.z),trim,game.materials.dark)

func block(parent: Node3D, p: Vector3, size: Vector3, material: Material) -> void:
	game.box(parent,p,size,material,true)
	var global_p := parent.position+p*parent.scale
	size *= parent.scale
	var low := global_p-size*0.5-Vector3(0.65,0,0.65)
	var high := global_p+size*0.5+Vector3(0.65,0,0.65)
	var a := Vector2i(ceili(low.x/CELL),ceili(low.z/CELL))
	var b := Vector2i(floori(high.x/CELL),floori(high.z/CELL))
	for z in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			blocked[Vector2i(x,z)] = true

func fixture(p: Vector3, ward: int, warm := false) -> void:
	game.box(self,p,Vector3(2.1,0.12,0.45),game.materials.dark)
	game.box(self,p-Vector3(0,0.105,0),Vector3(1.8,0.035,0.29),game.materials.warm_light if warm else game.materials.white_light)
	for x in [-0.85,0.85]:
		game.box(self,p+Vector3(x,0.10,0),Vector3(0.02,0.2,0.02),game.materials.metal)
	var lamp := SpotLight3D.new()
	lamp.position = p-Vector3(0,0.16,0)
	lamp.rotation.x = -PI/2
	lamp.spot_angle = 68
	lamp.spot_range = 10
	lamp.spot_attenuation = 0.7
	lamp.light_color = Color("f3c88c") if warm else Color("b6d3cd")
	lamp.light_energy = 0.95
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.04
	add_child(lamp)
	game.room_lights.append({"light":lamp,"room":ward,"base":0.95,"phase":float(ward)+p.x*0.3})
	game.light_at(p-Vector3(0,0.8,0),lamp.light_color,0.035,8)

func decorate(i: int) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = cell_to_world(rooms[i].center)
	root.scale = ROOM_SCALE
	rooms[i].root = root
	var center := root.position
	for p in [Vector3(-7,2.57,-6),Vector3(7,2.57,6),Vector3(0,2.57,0)]:
		if cells.has(world_to_cell(center+p*ROOM_SCALE)):
			fixture(center+p*ROOM_SCALE,i,i in [0,3,7])
	# Entrance sign is aligned to the direction the player actually enters.
	var inward: Vector2 = Vector2(rooms[i].center-rooms[i].entry).normalized()
	var entry_p := cell_to_world(rooms[i].entry-rooms[i].center)/ROOM_SCALE
	var marker := Node3D.new()
	root.add_child(marker)
	marker.position = entry_p+Vector3(inward.x,0,inward.y)*3
	marker.rotation.y = atan2(-inward.x,-inward.y)
	game.box(marker,Vector3(0,2.52,0),Vector3(5.8,0.45,0.2),game.materials.dark)
	game.sign_at(marker,Vector3(0,2.55,0.13),"%02d   %s" % [i+1,game.names[i]],31,Color("c4d6ca"))
	for side in [-1,1]:
		game.box(marker,Vector3(side*2.8,2.2,0),Vector3(0.12,0.35,0.25),game.materials.amber)
	# Floor route markings are short paint dashes, not continuous neon rails.
	for j in 3:
		var p := entry_p+Vector3(inward.x,0.013,inward.y)*(2+j*1.5)
		var mark: MeshInstance3D = game.box(root,p,Vector3(0.16,0.014,0.55),game.materials.route_paint)
		mark.rotation.y = marker.rotation.y
	match i:
		0:
			block(root,Vector3(0,0.65,-1),Vector3(8,1.3,2.2),game.materials.wood)
			game.box(root,Vector3(0,1.36,-1),Vector3(8.3,0.14,2.4),game.materials.steel)
			for x in [-2.5,0,2.5]: terminal(root,Vector3(x,1.45,-1),false)
			for x in [-10,10]:
				for z in [-7,1,7]: chair(root,Vector3(x,0,z))
			game.box(root,Vector3(0,2.1,-12.78),Vector3(10,1.0,0.08),game.materials.dark)
			game.sign_at(root,Vector3(0,2.2,-12.7),"ASTER NEUROMEDICAL",49,Color("c9b78d"))
			game.sign_at(root,Vector3(0,1.85,-12.68),"REHABILITATION / SINCE 2086",20,Color("778e8a"))
			for x in [-8,8]: pillar(root,Vector3(x,0,-6))
			for z in [-8,8]:
				game.box(root,Vector3(0,2.68,z),Vector3(28,0.25,0.6),game.materials.lower)
		1:
			for z in [-6,6]:
				block(root,Vector3(0,HEIGHT/2,z),Vector3(13,HEIGHT,0.35),game.materials.wall)
			for x in [-10,10]:
				for z in [-10,0,10]: bed(root,Vector3(x,0,z))
			for x in [-6,6]: cabinet(root,Vector3(x,0,-12),false)
		2:
			for p in [Vector3(-9,0,-2),Vector3(9,0,2),Vector3(-2,0,-10),Vector3(2,0,10)]: pod(root,p)
			terminal(root,Vector3(0,0,-2),true)
			game.sign_at(root,Vector3(0,2.1,-14.8),"NEURAL SYNCHRONIZATION\nDO NOT INTERRUPT THE CYCLE",28,Color("cf9f85"))
		3:
			for x in [-10,-3,5,12]:
				for z in [-6,5]: table(root,Vector3(x,0,z))
			for x in [-10,-5,0,5]: cabinet(root,Vector3(x,0,-11),true)
			block(root,Vector3(13,1.2,-9),Vector3(2,2.4,4),game.materials.steel)
		4:
			for side in [-1,1]:
				for k in [-10,-4,4,10]:
					var p := Vector3(side*14.65,0,k)
					cell_door(root,p,side*PI/2)
			game.sign_at(root,Vector3(0,2.05,7.18),"NO CONTACT\nISOLATION PROTOCOL",30,Color("df9d8f"))
		5:
			for x in [-12,-8,-4]: cabinet(root,Vector3(x,0,-4),true)
			for z in [-10,-6,0,4]:
				game.cylinder(root,Vector3(5.7,1.3,z),0.18,2.6,game.materials.rust)
			for z in [-2,2]:
				var duct: MeshInstance3D = game.cylinder(root,Vector3(-3,2.62,z),0.30,22,game.materials.metal)
				duct.rotation.z = PI/2
			game.sign_at(root,Vector3(-4,2.05,-6.7),"PLANT / COOLANT SYSTEMS",24,Color("d8b675"))
		6:
			for x in [-8,8]:
				for z in [-8,8]:
					bed(root,Vector3(x,0,z),true)
					game.cylinder(root,Vector3(x,2.55,z),0.8,0.15,game.materials.metal)
					game.cylinder(root,Vector3(x,2.46,z),0.65,0.04,game.materials.white_light)
			for x in [-3,3]: block(root,Vector3(x,1.2,-10),Vector3(2,2.4,2),game.materials.steel)
		7:
			for x in [-9,9]:
				for z in [-9,9]: pillar(root,Vector3(x,0,z))
			# Low observation windows replace the former open overhead galleries.
			for x in [-16.6,16.6]:
				game.box(root,Vector3(x,1.8,0),Vector3(0.08,1.0,20),game.materials.black)
				for z in range(-9,10,2): game.box(root,Vector3(x,1.8,z),Vector3(0.12,1.0,0.05),game.materials.metal)
			for x in [-5,5]: table(root,Vector3(x,0,3))
		8:
			block(root,Vector3(-4,HEIGHT/2,6),Vector3(21,HEIGHT,0.4),game.materials.steel)
			block(root,Vector3(4,HEIGHT/2,-6),Vector3(21,HEIGHT,0.4),game.materials.steel)
			for p in [Vector3(12,0,-12),Vector3(-12,0,12)]: pod(root,p)
			for x in [-6,0,6]:
				game.box(root,Vector3(x,1.8,6.25),Vector3(0.08,1.3,0.04),game.materials.red)
		9:
			for x in [-9,9]:
				for z in [-9,9]: pillar(root,Vector3(x,0,z))
			for x in [-6,6]: pod(root,Vector3(x,0,-8))
			game.sign_at(root,Vector3(0,2.1,-16.8),"THE ASCENDANT\nNEURAL INTEGRATION CORE",40,Color("d57d69"))
			for x in [-3,0,3]:
				game.box(root,Vector3(x,2.65,-4),Vector3(0.2,0.2,7),game.materials.red)
	# Small, varied details: ceiling pipes, discarded charts, stains, litter.
	for j in 9:
		var p := random_floor(i)
		if j < 4:
			game.add_stain(p+Vector3(0,0.017,0),1.0+game.rng.randf()*1.2)
		else:
			var paper: MeshInstance3D = game.box(self,p+Vector3(0,0.02,0),Vector3(0.22,0.012,0.31),game.materials.paper)
			paper.rotation.y = game.rng.randf()*TAU
	for p in [Vector3(-5,0,4),Vector3(5,0,-4)]:
		var c := world_to_cell(center+p*ROOM_SCALE)
		if cells.has(c) and not blocked.has(c): game.spawn_pickup(center+p*ROOM_SCALE+Vector3(0,0.5,0),"health" if p.x < 0 else "ammo")

func pillar(parent: Node3D, p: Vector3) -> void:
	block(parent,p+Vector3(0,HEIGHT/2,0),Vector3(1.1,HEIGHT,1.1),game.materials.lower)
	game.box(parent,p+Vector3(0,0.18,0),Vector3(1.35,0.36,1.35),game.materials.dark)
	game.box(parent,p+Vector3(0,HEIGHT-0.25,0),Vector3(1.3,0.35,1.3),game.materials.metal)

func chair(parent: Node3D, p: Vector3) -> void:
	game.box(parent,p+Vector3(0,0.52,0),Vector3(1,0.16,0.8),game.materials.leather)
	game.box(parent,p+Vector3(0,1.0,-0.38),Vector3(1,0.9,0.12),game.materials.leather)
	for x in [-0.4,0.4]:
		for z in [-0.3,0.3]: game.cylinder(parent,p+Vector3(x,0.25,z),0.025,0.5,game.materials.metal)

func table(parent: Node3D, p: Vector3) -> void:
	block(parent,p+Vector3(0,1,0),Vector3(3.8,0.15,2),game.materials.wood)
	for x in [-1.5,1.5]:
		game.box(parent,p+Vector3(x,0.5,0),Vector3(0.07,1,1.5),game.materials.metal)
	for x in [-1,1]:
		chair(parent,p+Vector3(x,0,1.7))
		game.cylinder(parent,p+Vector3(x,1.09,0),0.25,0.025,game.materials.white)

func bed(parent: Node3D, p: Vector3, surgery := false) -> void:
	block(parent,p+Vector3(0,0.62,0),Vector3(1.6,0.3,3.0),game.materials.metal)
	game.bevel_box(parent,p+Vector3(0,0.88,0),Vector3(1.45,0.25,2.75),game.materials.leather if surgery else game.materials.cloth,0.10)
	if not surgery:
		game.bevel_box(parent,p+Vector3(0,1.05,-0.85),Vector3(1.0,0.18,0.5),game.materials.cloth,0.08)
		for side in [-1,1]:
			game.box(parent,p+Vector3(side*0.85,1.1,0),Vector3(0.04,0.04,2.8),game.materials.metal)
			for z in [-1.2,-0.4,0.4,1.2]: game.box(parent,p+Vector3(side*0.85,0.9,z),Vector3(0.035,0.4,0.035),game.materials.metal)
	for x in [-0.6,0.6]:
		for z in [-1.1,1.1]:
			game.cylinder(parent,p+Vector3(x,0.3,z),0.04,0.6,game.materials.metal)
			game.sphere(parent,p+Vector3(x,0.12,z),Vector3(0.16,0.16,0.10),game.materials.dark)
	game.box(parent,p+Vector3(0,1.02,0.35),Vector3(1.5,0.035,0.16),game.materials.leather)
	game.add_stain(parent.to_global(p+Vector3(0,1.02,-0.3)),0.45)

func terminal(parent: Node3D, p: Vector3, standing := true) -> void:
	if standing: block(parent,p+Vector3(0,0.75,0),Vector3(0.75,1.5,0.6),game.materials.dark)
	var top := p+Vector3(0,1.6 if standing else 0.35,0)
	game.bevel_box(parent,top,Vector3(1.1,0.75,0.12),game.materials.steel,0.08)
	game.box(parent,top+Vector3(0,0,0.07),Vector3(0.95,0.59,0.015),game.materials.screen)
	game.sign_at(parent,top+Vector3(0,0.12,0.084),"ASTER / N-LINK\nCONNECTION LOST",12,Color("8cbfa8"))
	for j in 3: game.box(parent,top+Vector3(-0.26+j*0.26,-0.19,0.083),Vector3(0.16,0.015,0.01),game.materials.cyan)

func cabinet(parent: Node3D, p: Vector3, industrial: bool) -> void:
	block(parent,p+Vector3(0,1.2,0),Vector3(1.8,2.4,0.8),game.materials.steel if industrial else game.materials.lower)
	for j in 4:
		game.box(parent,p+Vector3(0,0.35+j*0.55,0.42),Vector3(1.65,0.035,0.035),game.materials.dark)
		game.box(parent,p+Vector3(0,0.5+j*0.55,0.46),Vector3(0.35,0.035,0.08),game.materials.metal)
	if industrial:
		game.box(parent,p+Vector3(0.6,1.8,0.43),Vector3(0.08,0.2,0.035),game.materials.amber)

func pod(parent: Node3D, p: Vector3) -> void:
	block(parent,p+Vector3(0,1.225,0),Vector3(1.75,2.45,1.4),game.materials.steel)
	game.box(parent,p+Vector3(0,1.45,0.72),Vector3(1.35,1.95,0.035),game.materials.glass)
	for x in [-0.8,0.8]:
		game.box(parent,p+Vector3(x,1.35,0.75),Vector3(0.06,2.3,0.06),game.materials.cyan)
	var occupant := Node3D.new()
	parent.add_child(occupant)
	occupant.position = p+Vector3(0,0.42,0.77)
	occupant.scale = Vector3(0.85,0.82,0.45)
	Figures.infected(game,occupant,0)
	for y in [0.95,1.4,2.2]: game.box(parent,p+Vector3(0,y,0.85),Vector3(1.4,0.06,0.05),game.materials.dark)

func cell_door(parent: Node3D, p: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = p
	root.rotation.y = yaw
	game.box(root,Vector3(0,1.225,0),Vector3(2.3,2.45,0.16),game.materials.steel)
	game.box(root,Vector3(0,1.8,0.10),Vector3(1.1,0.7,0.04),game.materials.black)
	for x in [-0.4,-0.13,0.13,0.4]: game.box(root,Vector3(x,1.8,0.14),Vector3(0.035,0.75,0.035),game.materials.metal)
	game.box(root,Vector3(0.85,1.4,0.16),Vector3(0.1,0.3,0.07),game.materials.red)

func build_gate(i: int) -> void:
	var r: Dictionary = rooms[i]
	var direction := Vector3(r.dir.x,0,r.dir.y)
	var root := Node3D.new()
	add_child(root)
	root.position = cell_to_world(r.exit)+direction*0.48
	root.scale = Vector3(0.6,0.48,0.6)
	root.rotation.y = atan2(-direction.x,-direction.z)
	for side in [-1,1]:
		game.box(root,Vector3(side*2.85,2.6,0),Vector3(0.3,5.2,0.7),game.materials.metal,true)
	game.box(root,Vector3(0,5.2,0),Vector3(6,0.35,0.7),game.materials.dark,true)
	game.sign_at(root,Vector3(0,4.7,0.4),"EXIT / QUARANTINE %02d" % [i+1],27,Color("dbb990"))
	var door := Node3D.new()
	root.add_child(door)
	game.box(door,Vector3(0,2.3,0),Vector3(5.5,4.6,0.3),game.materials.steel,true)
	for side in [-1,1]:
		game.box(door,Vector3(side*2.3,2.3,0.18),Vector3(0.045,3.8,0.025),game.materials.red)
	game.sign_at(door,Vector3(0,2.5,0.18),"BIOHAZARD\nLOCKDOWN",27,Color("c28475"))
	game.gates.append(door)
	rooms[i].trigger = finish if i == 9 else cell_to_world(rooms[i+1].entry)

func build_navigation() -> void:
	var rect := Rect2i(-15,-105,75,118)
	nav.region = rect
	nav.cell_size = Vector2(CELL,CELL)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	nav.fill_solid_region(rect,true)
	for c: Vector2i in cells:
		if nav.is_in_boundsv(c): nav.set_point_solid(c,blocked.has(c))
	var queue: Array[Vector2i] = [rooms[0].entry]
	reachable[rooms[0].entry] = true
	var index := 0
	while index < queue.size():
		var c := queue[index]
		index += 1
		for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var n: Vector2i = c+direction
			if nav.is_in_boundsv(n) and not nav.is_point_solid(n) and not reachable.has(n):
				reachable[n] = true
				queue.append(n)
	nav_ready = true
	for i in 10:
		var path := path_between(cell_to_world(rooms[i].entry),cell_to_world(rooms[i].exit))
		assert(path.size() > 0,"Ward entry and exit must connect: %d" % [i+1])
		rooms[i].scare = Vector3(path[path.size()/2].x,0,path[path.size()/2].y)

func nearest_cell(p: Vector3) -> Vector2i:
	var c := world_to_cell(p)
	if reachable.has(c): return c
	for radius in range(1,6):
		for z in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				var n := c+Vector2i(x,z)
				if reachable.has(n): return n
	return c

func path_between(a: Vector3, b: Vector3) -> PackedVector2Array:
	return nav.get_point_path(nearest_cell(a),nearest_cell(b),true)

func direction_to(a: Vector3, b: Vector3) -> Vector3:
	var path := path_between(a,b)
	if path.is_empty(): return Vector3.ZERO
	var index := 1 if path.size() > 1 else 0
	var target := Vector3(path[index].x,a.y,path[index].y)
	return (target-a).normalized()

func random_floor(i: int) -> Vector3:
	var available: Array[Vector2i] = []
	for c: Vector2i in cells:
		if cells[c] == i and not blocked.has(c) and (not nav_ready or reachable.has(c)): available.append(c)
	return cell_to_world(available[game.rng.randi_range(0,available.size()-1)])

func populate(i: int) -> void:
	var selected: Array[Vector2i] = []
	var entry := cell_to_world(rooms[i].entry)
	for j in 3+mini(i,5):
		var p := random_floor(i)
		for _attempt in 80:
			if p.distance_to(entry) > 5.5 and not selected.has(world_to_cell(p)): break
			p = random_floor(i)
		selected.append(world_to_cell(p))
		game.spawn_enemy(i,p,1 if j%3 == 1 else (2 if i > 3 and j%4 == 0 else 0))
	if i == 9: game.spawn_enemy(i,cell_to_world(rooms[i].center),3)


func enclose(i: int) -> void:
	var root: Node3D = rooms[i].root
	match i:
		0:
			for x in [-8,8]: block(root,Vector3(x,HEIGHT/2,-8.0),Vector3(10,HEIGHT,0.35),game.materials.wall)
			block(root,Vector3(-7,HEIGHT/2,3),Vector3(0.35,HEIGHT,8),game.materials.wall)
		2:
			block(root,Vector3(4,HEIGHT/2,3.5),Vector3(0.3,HEIGHT,5),game.materials.lower)
		6:
			for x in [-5,5]:
				for z in [-8,8]: block(root,Vector3(x,1.2,z),Vector3(0.25,2.4,5),game.materials.gown)
		7:
			for z in [-8,8]: block(root,Vector3(0,HEIGHT/2,z),Vector3(0.3,HEIGHT,9),game.materials.wall)
			for x in [-8,8]: block(root,Vector3(x,HEIGHT/2,0),Vector3(9,HEIGHT,0.3),game.materials.wall)
		9:
			for x in [-5,5]: block(root,Vector3(x,HEIGHT/2,2),Vector3(0.3,HEIGHT,8),game.materials.steel)
	# Repeated close overhead ribs make the ceiling height obvious during movement.
	var center := cell_to_world(rooms[i].center)
	for z in [-5,5]:
		var p := center+Vector3(0,2.72,z*0.6)
		if cells.has(world_to_cell(p)):
			game.box(self,p,Vector3(6.5,0.16,0.22),game.materials.dark)
