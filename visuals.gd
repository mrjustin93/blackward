extends RefCounted


const ActorVisual = preload("res://infected_visual.gd")
const RifleOptic = preload("res://rifle_optic.gd")

static func infected(game: Node3D, body: Node3D, kind: int) -> Array[Node3D]:
	var actor := body.get_parent()
	var live := actor is CharacterBody3D and actor.has_method("damage")
	var chosen := "walker"
	match kind:
		0: chosen = "nurse" if int(game.enemies.size())%3 == 1 else "walker"
		1: chosen = "runner"
		2: chosen = "soldier"
		3: chosen = "brute"
	if game.field_mode and live: chosen = "walker" if kind == 3 else "student"
	var visual := Node3D.new()
	visual.set_script(ActorVisual)
	body.add_child(visual)
	visual.setup(game,kind,chosen,live,actor.student_style if chosen=="student" else 0)
	body.set_meta("infected_visual",visual)
	return []

static func guns(game: Node3D, root: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for index in 2:
		var g := Node3D.new()
		root.add_child(g)
		result.append(g)
		var metal: Material = game.materials.gunmetal
		var steel: Material = game.materials.weapon_steel
		var polymer: Material = game.materials.gun_polymer
		var rubber: Material = game.materials.recoil_pad
		# Machined receiver, distinct upper assembly and recessed side panels.
		game.bevel_box(g,Vector3(0,0.015,0.035),Vector3(0.165,0.19,0.43),metal,0.035)
		game.bevel_box(g,Vector3(0,0.095,-0.045),Vector3(0.13,0.065,0.38),steel,0.018)
		game.bevel_box(g,Vector3(-0.084,0.02,0.055),Vector3(0.012,0.115,0.25),polymer,0.005)
		game.box(g,Vector3(-0.092,0.040,-0.02),Vector3(0.006,0.027,0.11),rubber)
		for z in [-0.035,0.15]:
			var pin = game.cylinder(g,Vector3(-0.095,-0.005,z),0.012,0.012,steel)
			pin.rotation.z = PI/2
			game.box(g,Vector3(-0.103,-0.005,z),Vector3(0.003,0.003,0.013),rubber)
		game.sign_at(g,Vector3(-0.097,0.015,0.075),"ASTER\nB-08" if index == 0 else "ASTER\nN-14",4,Color("a3ad9d"),-PI/2)
		# Angled pistol grip and curved trigger guard.
		var grip := Node3D.new()
		g.add_child(grip)
		grip.position = Vector3(0,-0.105,0.12)
		grip.rotation.x = -0.18
		game.bevel_box(grip,Vector3(0,-0.075,0),Vector3(0.105,0.21,0.13),polymer,0.03)
		for k in 5: game.box(grip,Vector3(0,-0.025-k*0.032,0.067),Vector3(0.092,0.012,0.012),rubber)
		game.bevel_box(g,Vector3(0,-0.148,-0.006),Vector3(0.065,0.018,0.14),metal,0.008)
		game.box(g,Vector3(0,-0.117,-0.072),Vector3(0.055,0.07,0.018),metal)
		var trigger = game.box(g,Vector3(0,-0.105,-0.015),Vector3(0.018,0.075,0.025),steel)
		trigger.rotation.x = -0.2
		# Compact shoulder stock; the back stays in front of the near plane.
		game.bevel_box(g,Vector3(0,-0.012,0.32),Vector3(0.12,0.13,0.18),metal,0.025)
		game.bevel_box(g,Vector3(0,-0.035,0.43),Vector3(0.14,0.19,0.06),polymer,0.025)
		game.bevel_box(g,Vector3(0,-0.035,0.47),Vector3(0.145,0.19,0.025),rubber,0.02)
		# Separate cycling bolt, visible through the right-side ejection port.
		game.box(g,Vector3(0.085,0.07,0.005),Vector3(0.008,0.06,0.18),rubber)
		var bolt := Node3D.new()
		g.add_child(bolt)
		game.bevel_box(bolt,Vector3(0.088,0.07,-0.015),Vector3(0.012,0.046,0.10),steel,0.004)
		game.cylinder(bolt,Vector3(0.12,0.07,0.01),0.015,0.04,metal).rotation.z = PI/2
		g.set_meta("bolt",bolt)
		if index == 0:
			# Pump shotgun: exposed barrel, magazine tube, ribbed moving fore-end.
			barrel(game,g,Vector3(0,0.065,-0.57),0.036,0.70,steel)
			barrel(game,g,Vector3(0,-0.027,-0.48),0.027,0.56,metal)
			barrel(game,g,Vector3(0,0.065,-0.945),0.043,0.065,metal)
			barrel(game,g,Vector3(0,0.065,-0.979),0.025,0.004,rubber)
			var pump := Node3D.new()
			g.add_child(pump)
			g.set_meta("pump",pump)
			game.bevel_box(pump,Vector3(0,-0.045,-0.43),Vector3(0.15,0.15,0.29),polymer,0.045)
			for k in 9:
				game.bevel_box(pump,Vector3(0,-0.04,-0.31-k*0.029),Vector3(0.158,0.137,0.011),rubber,0.025)
			game.box(g,Vector3(0,0.11,-0.66),Vector3(0.023,0.028,0.46),metal)
			game.box(g,Vector3(0,0.139,-0.87),Vector3(0.014,0.026,0.025),game.materials.sight)
			game.bevel_box(g,Vector3(0,0.12,0.10),Vector3(0.08,0.025,0.075),metal,0.008)
			for side in [-1,1]: game.box(g,Vector3(side*0.026,0.143,0.10),Vector3(0.012,0.035,0.045),steel)
			# Shell carrier on the side visible to the player.
			game.bevel_box(g,Vector3(-0.106,-0.014,0.055),Vector3(0.03,0.09,0.17),rubber,0.008)
			for k in 3:
				game.cylinder(g,Vector3(-0.131,-0.007,0.0+k*0.05),0.017,0.07,game.materials.brass)
				game.cylinder(g,Vector3(-0.131,0.032,0.0+k*0.05),0.019,0.012,steel)
			left_hand(game,pump,Vector3(-0.04,-0.118,-0.41))
		else:
			# Automatic: ventilated handguard, longer magazine and reflex optic.
			game.bevel_box(g,Vector3(0,0.035,-0.40),Vector3(0.145,0.17,0.44),metal,0.035)
			for side in [-1,1]:
				for k in 7:
					game.bevel_box(g,Vector3(side*0.075,0.05,-0.23-k*0.052),Vector3(0.008,0.054,0.026),rubber,0.003)
			barrel(game,g,Vector3(0,0.065,-0.75),0.024,0.30,steel)
			barrel(game,g,Vector3(0,0.065,-0.94),0.035,0.09,metal)
			barrel(game,g,Vector3(0,0.065,-0.987),0.013,0.004,rubber)
			for side in [-1,1]:
				for k in 3: game.box(g,Vector3(side*0.034,0.063,-0.91-k*0.022),Vector3(0.005,0.020,0.009),rubber)
			var magazine := Node3D.new()
			g.add_child(magazine)
			magazine.position = Vector3(0,-0.11,-0.12)
			magazine.rotation.x = 0.10
			game.bevel_box(magazine,Vector3(0,-0.13,0),Vector3(0.09,0.27,0.17),polymer,0.018)
			for k in 4: game.box(magazine,Vector3(-0.047,-0.05-k*0.05,0),Vector3(0.006,0.012,0.14),rubber)
			game.bevel_box(magazine,Vector3(0,-0.26,0),Vector3(0.105,0.025,0.18),metal,0.005)
			for k in 12: game.box(g,Vector3(0,0.132,0.17-k*0.055),Vector3(0.09,0.013,0.023),steel)
			var center := RifleOptic.CENTER
			var opening := RifleOptic.HALF_SIZE
			var rim := RifleOptic.RIM_WIDTH
			var depth := RifleOptic.RIM_DEPTH
			var mount_top := center.y - opening.y - rim
			game.bevel_box(g,Vector3(0,mount_top-.017,center.z),Vector3(.09,.034,.075),metal,.004)
			for side in [-1,1]:
				game.bevel_box(g,center+Vector3(side*(opening.x+rim*.5),0,0),Vector3(rim,opening.y*2,depth),metal,.002)
				game.bevel_box(g,center+Vector3(0,side*(opening.y+rim*.5),0),Vector3((opening.x+rim)*2,rim,depth),metal,.002)
			left_hand(game,g,Vector3(-0.035,-0.095,-0.41))
		# Trigger hand with individual glove fingers and a restrained sleeve.
		game.sphere(g,Vector3(0.015,-0.17,0.13),Vector3(0.14,0.14,0.18),polymer)
		for k in 4:
			game.sphere(g,Vector3(-0.055,-0.13-k*0.025,0.12),Vector3(0.04,0.027,0.13),rubber)
		game.bevel_box(g,Vector3(0.075,-0.25,0.29),Vector3(0.15,0.15,0.28),polymer,0.05)
		game.bevel_box(g,Vector3(0.082,-0.24,0.23),Vector3(0.16,0.16,0.035),rubber,0.04)
		# Short visible muzzle flare; world lighting is handled separately.
		var flash := Node3D.new()
		g.add_child(flash)
		flash.position = Vector3(0,0.065,-1.0)
		for k in 3:
			var shard: MeshInstance3D = game.bevel_box(flash,Vector3(0,0,-0.06),Vector3(0.022,0.10 if k > 0 else 0.17,0.16),game.materials.flash,0.008)
			shard.rotation.z = k*PI/3
		flash.visible = false
		g.set_meta("flash",flash)
		g.visible = index == 0
	return result

static func barrel(game: Node3D, parent: Node3D, p: Vector3, radius: float, length: float, material: Material) -> void:
	var mesh = game.cylinder(parent,p,radius,length,material)
	mesh.rotation.x = PI/2

static func left_hand(game: Node3D, parent: Node3D, p: Vector3) -> void:
	game.sphere(parent,p,Vector3(0.14,0.14,0.23),game.materials.gun_polymer)
	for k in 4:
		game.sphere(parent,p+Vector3(-0.035,0.032,-0.065+k*0.037),Vector3(0.09,0.05,0.028),game.materials.recoil_pad)
	game.bevel_box(parent,p+Vector3(-0.065,-0.07,0.14),Vector3(0.14,0.14,0.23),game.materials.gun_polymer,0.045)

static func flashlight_pattern() -> ImageTexture:
	var image := Image.create(256,256,false,Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var d := Vector2(x-127.5,y-127.5).length()/127.5
			var halo := exp(-d*d*4.2)*0.24
			var core := exp(-pow(d/0.42,4))*0.76
			var rim := clampf((1.0-d)*6,0,1)
			var value := (core+halo)*rim
			image.set_pixel(x,y,Color(value,value,value))
	return ImageTexture.create_from_image(image)
