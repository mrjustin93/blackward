extends Node3D

const MODELS := {
	"walker":preload("res://assets/infected/walker.glb"),
	"nurse":preload("res://assets/infected/nurse.glb"),
	"runner":preload("res://assets/infected/runner.glb"),
	"soldier":preload("res://assets/infected/soldier.glb"),
	"brute":preload("res://assets/infected/brute.glb")
}
static var material_cache: Dictionary = {}
var game: Node3D
var model: Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var asset_name := "walker"
var reaction_left := 0.0
var death_left := -1.0
var current_clip := ""
var last_phase := ""
var animation_time := 0.0
var kind := 0
var live_actor := false

func setup(owner_game: Node3D, actor_kind: int, chosen_asset: String, live: bool) -> void:
	game = owner_game
	kind = actor_kind
	asset_name = chosen_asset
	live_actor = live
	model = MODELS[asset_name].instantiate()
	add_child(model)
	find_components(model)
	assert(animator != null and skeleton != null,"Infected model must contain a rig and animations")
	var heights := {"walker":1.796,"nurse":1.70,"runner":1.71,"soldier":1.85,"brute":2.07}
	var desired := 2.45 if kind == 3 else (1.83 if asset_name == "nurse" else 1.88)
	model.scale = Vector3.ONE*(desired/float(heights[asset_name]))
	prepare_materials(model,int(game.enemies.size())%3)
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Idle","Walk","Run"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	attach_implants()
	play_clip("Idle",1.0,0)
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
			var key := "%s/%d/%d" % [asset_name,palette,i]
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

func attack() -> void:
	if death_left >= 0: return
	if current_clip in ["Attack","Bite"] and reaction_left > 0: return
	var clip := "Bite" if kind == 1 else "Attack"
	react(clip,2.0 if clip == "Bite" else 1.7,0.82)

func hit() -> void:
	if death_left < 0: react("Hit",2.8,0.31)

func die() -> void:
	reaction_left = 0
	current_clip = ""
	play_clip("Death",1.65,0.08)
	death_left = animator.get_animation("Death").length/1.65

func advance_death(dt: float) -> bool:
	if death_left <= 0: return true
	animator.advance(minf(dt,death_left))
	death_left = maxf(0,death_left-dt)
	return death_left <= 0

func tick(phase: String, dt: float, speed: float) -> void:
	animation_time += dt
	if phase == "stun" and last_phase != "stun": react("Scream",2.4,1.0)
	last_phase = phase
	if reaction_left > 0:
		reaction_left = maxf(0,reaction_left-dt)
	else:
		var moving := speed > 0.2 and phase != "stun"
		var clip := "Run" if moving and speed > 2.5 else ("Walk" if moving else "Idle")
		var rate := clampf(speed/3.5,0.8,1.65) if clip == "Run" else (1.0 if clip == "Idle" else 1.25)
		play_clip(clip,rate)
	animator.advance(dt)
