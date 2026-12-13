extends "res://scope_target.gd"

const MODELS := {
	"walker":preload("res://assets/infected/walker.glb"),
	"nurse":preload("res://assets/infected/nurse.glb"),
	"runner":preload("res://assets/infected/runner.glb"),
	"soldier":preload("res://assets/infected/soldier.glb"),
	"brute":preload("res://assets/infected/brute.glb")
}
static var material_cache: Dictionary = {}
static var crawl_library: AnimationLibrary
const STUDENT_MODELS := [
	"res://assets/night_field/infected_student.glb",
	"res://assets/night_field/infected_shino.glb",
	"res://assets/night_field/infected_darkness.glb",
	"res://assets/night_field/infected_uniform_vita.glb",
	"res://assets/night_field/infected_uniform_shino.glb",
	"res://assets/night_field/infected_uniform_shibu.glb",
]
static var student_scenes: Dictionary[int,PackedScene] = {}
const STUDENT_FALLS := preload("res://assets/night_field/student_falls.res")
const STANDING_FALLS := ["falls/Back","falls/Knees","falls/Left","falls/Right"]
const CRAWLING_FALLS := ["falls/CrawlProne","falls/CrawlLeft","falls/CrawlRight"]
var game: Node3D
var model: Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var asset_name := "walker"
var reaction_left := 0.0
var death_left := -1.0
var fall_duration := 0.0
var floor_tilt := Quaternion.IDENTITY
var floor_offset := 0.0
var current_clip := ""
var last_phase := ""
var animation_time := 0.0
var kind := 0
var live_actor := false
var gaze_bone := -1
var head_bone := -1

func setup(owner_game: Node3D, actor_kind: int, chosen_asset: String, live: bool,student_style := 0) -> void:
	game = owner_game
	kind = actor_kind
	asset_name = chosen_asset
	live_actor = live
	if asset_name=="student":
		if not student_scenes.has(student_style):
			student_scenes[student_style] = load(STUDENT_MODELS[student_style])
		model = student_scenes[student_style].instantiate()
		model.rotation.y = PI
	else:
		model = MODELS[asset_name].instantiate()
	add_child(model)
	find_components(model)
	assert(animator != null and skeleton != null,"Infected model must contain a rig and animations")
	head_bone = skeleton.find_bone("J_Bip_C_Head" if asset_name=="student" else "mixamorig_Head")
	gaze_bone = skeleton.find_bone("J_Bip_C_Neck" if asset_name=="student" else "mixamorig_Neck")
	if asset_name=="student": animator.add_animation_library("falls",STUDENT_FALLS)
	var heights := {"walker":1.796,"nurse":1.70,"runner":1.71,"soldier":1.85,"brute":2.07,"student":1.60}
	var desired := 2.45 if kind == 3 else (1.83 if asset_name in ["nurse","student"] else 1.88)
	model.scale = Vector3.ONE*(desired/float(heights[asset_name]))
	if asset_name!="student": prepare_materials(model,int(game.enemies.size())%3)
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Idle","Walk","Run"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if game.field_mode and live_actor:
		if kind == 3:
			preload("res://field_uniform.gd").dress_swordsman(self)
			add_sword_swing()
		elif kind == 1:
			add_crawl()
	else:
		attach_implants()
	play_clip("field/Crawl" if animator.has_animation("field/Crawl") else "Idle",1.0,0)
	animator.advance(0.05+float(game.enemies.size()%7)*0.09)

func find_components(node: Node) -> void:
	if node is AnimationPlayer: animator = node
	if node is Skeleton3D: skeleton = node
	for child in node.get_children(): find_components(child)

func prepare_materials(node: Node, palette: int) -> void:
	if node is MeshInstance3D:
		node.custom_aabb = AABB(Vector3(-1.5,-0.2,-1.7),Vector3(3,3.2,3.4))
		for i in node.mesh.get_surface_count():
			var original: StandardMaterial3D = node.mesh.surface_get_material(i)
			if original == null: continue
			var uniform: bool = game.field_mode and live_actor
			var key := "%s/%d/%d/%s" % [asset_name,palette,i,uniform]
			if not material_cache.has(key):
				var m: StandardMaterial3D = original.duplicate()
				var label := original.resource_name.to_lower()
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				if "skin" in label:
					m.roughness = 0.64
					m.normal_scale = 0.55
				elif "eye" in label:
					m.roughness = 0.12
				elif "gum" in label:
					m.roughness = 0.36
				elif "teeth" in label:
					m.roughness = 0.48
				else:
					m.roughness = 0.88
					m.normal_scale = 0.45
				if "shirt" in label:
					m.albedo_color *= [Color(0.78,0.94,0.86),Color(0.88,0.90,0.81),Color(0.67,0.84,0.78)][palette]
				if "sport_top" in label or "stripe" in label:
					m.albedo_color *= Color(0.55,0.67,0.63)
				if "camo" in label or "vest" in label or "helmet" in label:
					m.albedo_color *= Color(0.67,0.78,0.83)
				if uniform and label=="scrub": m.albedo_color = Color("303951")
				if uniform and label=="tee_white": m.albedo_color = Color("bdc1ac")
				if uniform and asset_name=="walker":
					if "shirt" in label:
						m.albedo_texture = null
						m.albedo_color = Color("252a32")
					elif "denim" in label or "sneaker" in label:
						m.albedo_color = Color("494650")
				material_cache[key] = m
			node.set_surface_override_material(i,material_cache[key])
	for child in node.get_children(): prepare_materials(child,palette)

func bone_attachment(bone: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	skeleton.add_child(attachment)
	attachment.bone_name = bone
	return attachment

func attach_implants() -> void:
	var neck := bone_attachment("mixamorig_Neck")
	var collar := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.057 if kind != 3 else 0.083
	ring.outer_radius = 0.073 if kind != 3 else 0.10
	ring.rings = 24
	ring.ring_segments = 8
	collar.mesh = ring
	collar.material_override = game.materials.gunmetal
	neck.add_child(collar)
	collar.position = Vector3(0,0.018,0)
	game.bevel_box(neck,Vector3(0,0.017,0.065 if kind != 3 else 0.095),Vector3(0.035,0.026,0.018),game.materials.metal,0.005)
	game.box(neck,Vector3(0,0.017,0.076 if kind != 3 else 0.106),Vector3(0.014,0.006,0.004),game.materials.cyan)
	var chest := bone_attachment("mixamorig_Spine2")
	if asset_name in ["walker","nurse"]:
		game.bevel_box(chest,Vector3(-0.10,0.015,0.115),Vector3(0.065,0.09,0.012),game.materials.white,0.006)
		game.box(chest,Vector3(-0.10,0.027,0.123),Vector3(0.05,0.014,0.005),game.materials.dark)
		game.box(chest,Vector3(-0.10,0.0,0.123),Vector3(0.045,0.006,0.005),game.materials.blood)
	if kind == 3:
		game.bevel_box(chest,Vector3(0,0.05,-0.23),Vector3(0.42,0.43,0.14),game.materials.gunmetal,0.045)
		for x_pos in [-0.13,0,0.13]:
			game.cylinder(chest,Vector3(x_pos,0.08,-0.32),0.026,0.29,game.materials.metal)
			game.cylinder(chest,Vector3(x_pos,0.09,-0.35),0.012,0.17,game.materials.red)

func play_clip(clip: String, rate := 1.0, blend := 0.12) -> void:
	if current_clip == clip:
		animator.speed_scale = rate
		return
	current_clip = clip
	animator.speed_scale = rate
	animator.play(clip,blend)

func react(clip: String, rate: float, duration: float) -> void:
	current_clip = ""
	play_clip(clip,rate,0.06)
	reaction_left = duration

func watch_light(dt: float,angle: float,attention: float) -> void:
	tick("watch",dt,0)
	if gaze_bone<0: return
	var base := skeleton.get_bone_rest(gaze_bone).basis.get_rotation_quaternion()
	var turn := Vector3(.06,clampf(angle,-.9,.9),-.235)*smoothstep(.15,1.15,attention)
	if asset_name=="student": turn *= Vector3(-1,1,-1)
	skeleton.set_bone_pose_rotation(gaze_bone,base*Quaternion.from_euler(turn))

func attack() -> void:
	if death_left >= 0: return
	if current_clip in ["Attack","Bite"] and reaction_left > 0: return
	var clip := "Bite" if kind == 1 else "Attack"
	if animator.has_animation("field/Crawl"): clip = "field/Crawl"
	react(clip,2.0 if clip == "Bite" else 1.7,0.82)

func hit() -> void:
	if animator.has_animation("field/Crawl"):
		react("field/Crawl",.45,.31)
		return
	if death_left < 0: react("Hit",2.8,0.31)

func die(slot := 0) -> void:
	reaction_left = 0
	if asset_name=="student":
		# Replicas receive the same enemy index and final position from the host.
		var spot := global_position
		var seed_value := slot+5*floori(spot.x/3.)+7*floori(spot.z/3.)
		var choices := CRAWLING_FALLS if kind==1 else STANDING_FALLS
		var clip: String = choices[posmod(seed_value,choices.size())]
		play_clip(clip,1.,.12 if kind!=1 else .10)
		fall_duration = animator.get_animation(clip).length
		# Open the standing gait immediately on impact, even mid-stride.
		var lead_in := .075 if kind!=1 else 0.
		animator.advance(lead_in)
		death_left = fall_duration-lead_in
		# Sample the surface once, including the floor inside the church.
		var ray := PhysicsRayQueryParameters3D.create(spot+Vector3.UP*.35,spot+Vector3.DOWN*.75,1)
		var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not floor_hit.is_empty() and floor_hit.normal.y>.65:
			var local_normal: Vector3 = get_parent_node_3d().global_basis.inverse()*floor_hit.normal
			floor_tilt = Quaternion(Vector3.UP,local_normal.normalized())
			floor_offset = floor_hit.position.y-spot.y
		return
	current_clip = ""
	play_clip("Death",1.65,0.08)
	death_left = animator.get_animation("Death").length/1.65

func advance_death(dt: float) -> bool:
	if death_left <= 0: return true
	animator.advance(minf(dt,death_left))
	death_left = maxf(0,death_left-dt)
	if fall_duration>0:
		var settle := smoothstep(.12,.76,1.-death_left/fall_duration)
		quaternion = Quaternion.IDENTITY.slerp(floor_tilt,settle)
		position.y = floor_offset*settle
	return death_left <= 0

func tick(phase: String, dt: float, speed: float) -> void:
	animation_time += dt
	if phase == "stun" and last_phase != "stun":
		if animator.has_animation("field/Crawl"): react("field/Crawl",.15,1.0)
		else: react("Scream",2.4,1.0)
	last_phase = phase
	if reaction_left > 0:
		reaction_left = maxf(0,reaction_left-dt)
	else:
		var moving := speed > 0.2 and phase != "stun"
		var clip := "Run" if moving and speed > 2.5 else ("Walk" if moving else "Idle")
		if animator.has_animation("field/Crawl"): clip = "field/Crawl"
		var run_limit := 2.3 if game.field_mode and live_actor and kind==3 else 1.65
		var rate := clampf(speed/3.5,0.8,run_limit) if clip == "Run" else (1.0 if clip == "Idle" else 1.25)
		play_clip(clip,rate)
	animator.advance(dt)

func add_sword_swing() -> void:
	var clip := Animation.new()
	clip.length = 1.75
	var poses := {
		"Spine2":[Vector3(0,-10,0),Vector3(-11,-40,-8),Vector3(19,34,8)],
		"RightArm":[Vector3(0,0,59),Vector3(40,12,-60),Vector3(-48,35,50)],
		"RightForeArm":[Vector3(0,28,14),Vector3(0,74,-32),Vector3(0,14,12)],
		"LeftArm":[Vector3(0,0,-64),Vector3(15,-24,-55),Vector3(0,15,-68)]}
	var rig := animator.get_node(animator.root_node).get_path_to(skeleton)
	for bone: String in poses:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath("%s:mixamorig_%s" % [rig,bone]))
		var keys := [0,.45,.62,.77,1.22,1.75]
		var sequence := [0,1,1,2,2,0]
		for i in keys.size():
			clip.rotation_track_insert_key(track,keys[i],Quaternion.from_euler(poses[bone][sequence[i]]*PI/180))
	var library := AnimationLibrary.new()
	library.add_animation("Sword",clip)
	animator.add_animation_library("field",library)

func add_crawl() -> void:
	if crawl_library:
		animator.add_animation_library("field",crawl_library)
		return
	var crawl := Animation.new()
	crawl.length = .72
	crawl.loop_mode = Animation.LOOP_LINEAR
	var rig := animator.get_node(animator.root_node).get_path_to(skeleton)
	# Student models face -Z in their authored skeleton, before the model's half-turn.
	var bones := {"J_Bip_C_Hips":Vector3(-64,0,0),"J_Bip_C_Spine":Vector3.ZERO,"J_Bip_C_Chest":Vector3.ZERO,
		"J_Bip_C_UpperChest":Vector3.ZERO,"J_Bip_C_Neck":Vector3(30,0,0),"J_Bip_C_Head":Vector3(29,0,-5)}
	for side in ["L","R"]:
		for joint in ["Shoulder","UpperArm","LowerArm","Hand","UpperLeg","LowerLeg","Foot"]:
			bones["J_Bip_"+side+"_"+joint] = Vector3.ZERO
	for bone: String in bones:
		var path := NodePath("%s:%s" % [rig,bone])
		var track := crawl.add_track(Animation.TYPE_ROTATION_3D)
		crawl.track_set_path(track,path)
		for step in 9:
			var sign_side := -1.0 if "_R_" in bone else 1.0
			var stride := sin(TAU*step/8.0)*sign_side
			var angles: Vector3 = bones[bone]
			if bone.ends_with("UpperLeg"): angles.x = 85-24*stride
			elif bone.ends_with("LowerLeg"): angles.x = -110+18*stride
			elif bone.ends_with("Foot"): angles.x = 55
			elif bone.ends_with("LowerArm"): angles.z = 14*sign_side
			elif bone.ends_with("UpperArm"): angles = Vector3(63+21*stride,0,74*sign_side)
			crawl.rotation_track_insert_key(track,.09*step,Quaternion.from_euler(angles*PI/180))
	var hips := crawl.add_track(Animation.TYPE_POSITION_3D)
	crawl.track_set_path(hips,NodePath("%s:J_Bip_C_Hips" % rig))
	for step in 9:
		crawl.position_track_insert_key(hips,.09*step,Vector3(0,.47+.025*cos(PI*step/2),0))
	crawl_library = AnimationLibrary.new()
	crawl_library.add_animation("Crawl",crawl)
	animator.add_animation_library("field",crawl_library)
