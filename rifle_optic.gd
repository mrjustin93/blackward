extends Polygon2D
## The lens samples the finished view, including fog and transparent objects.
## Each local camera owns its lens and projects the corners of its own rifle.

const CENTER := Vector3(0, .22175, -.035)
const HALF_SIZE := Vector2(.045, .0415)
const RIM_WIDTH := .009
const RIM_DEPTH := .026
const AIM_POSITION := Vector3(0, -.217 * .72, -.42)
const AIM_FOV := 68.0
const MAGNIFICATION := 1.22
const SHADER := preload("res://assets/ui/rifle_optic.gdshader")
const ScopeTarget := preload("res://scope_target.gd")
var game: Node3D
var eye: Camera3D
var rifle: Node3D
var highlighted: Array[Node3D] = []
var view_bit := 1
var window_uniform := &"rifle_window_p1"
var passive_uniform := &"rifle_passive_p1"
var scan_delay := 0.0
var corners := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
const CORNER_SIGNS := [Vector2(-1,1), Vector2(1,1), Vector2(1,-1), Vector2(-1,-1)]

func setup(camera: Camera3D, model: Node3D, owner_game: Node3D, second_player := false) -> void:
	game = owner_game
	eye = camera
	rifle = model
	if second_player:
		view_bit = 2
		window_uniform = &"rifle_window_p2"
		passive_uniform = &"rifle_passive_p2"
	var lens := ShaderMaterial.new()
	lens.shader = SHADER
	lens.set_shader_parameter("magnification", MAGNIFICATION)
	material = lens
	hide()
	set_physics_process(false)

func update_view(aim: float, night: bool, flashlight_on := false) -> void:
	var engaged := aim > .72 and rifle.is_visible_in_tree()
	if not engaged:
		if visible:
			hide()
			clear_highlights()
			set_physics_process(false)
		scan_delay = 0.0
		return
	show()
	set_physics_process(true)
	for i in CORNER_SIGNS.size():
		var xy: Vector2 = CORNER_SIGNS[i] * HALF_SIZE
		# The far rim defines the clear aperture when looking along the rifle.
		corners[i] = eye.unproject_position(rifle.to_global(CENTER + Vector3(xy.x, xy.y, -RIM_DEPTH * .5)))
	polygon = corners
	var strength := smoothstep(.72, 1., aim)
	material.set_shader_parameter("engagement", strength)
	material.set_shader_parameter("night_vision", night)
	material.set_shader_parameter("flashlight_on", flashlight_on)
	RenderingServer.global_shader_parameter_set(passive_uniform, night and not flashlight_on)
	# Only shade the portion of the scene actually sampled through the lens.
	var frame_size := get_viewport_rect().size
	var lo := Vector2(maxf(corners[0].x,corners[3].x),maxf(corners[0].y,corners[1].y))
	var hi := Vector2(minf(corners[1].x,corners[2].x),minf(corners[2].y,corners[3].y))
	var zoom := lerpf(1., MAGNIFICATION, strength)
	lo = Vector2(.5,.5) + ((lo + Vector2.ONE) / frame_size - Vector2(.5,.5)) / zoom
	hi = Vector2(.5,.5) + ((hi - Vector2.ONE) / frame_size - Vector2(.5,.5)) / zoom
	RenderingServer.global_shader_parameter_set(window_uniform, Vector4(lo.x,lo.y,hi.x,hi.y))

func _physics_process(delta: float) -> void:
	scan_delay -= delta
	if scan_delay > 0.: return
	scan_delay = .08
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for point in corners: bounds = bounds.expand(point)
	var candidates: Array[Node3D] = []
	for enemy: CharacterBody3D in game.enemies:
		if not is_instance_valid(enemy) or enemy.dead or not enemy.is_visible_in_tree(): continue
		var chest := enemy.global_position + Vector3.UP * float(game.enemy_aim_height(enemy))
		if in_sight(chest, 1.5, bounds):
			candidates.append(enemy.parts.get_meta("infected_visual") if "parts" in enemy else enemy)
	if game.field_mode:
		for hare in game.level.hares.residents:
			if hare.dead or not hare.body.is_visible_in_tree(): continue
			var center: Vector3 = hare.body.to_global(Vector3.UP * .30)
			if in_sight(center, .65 * hare.base_scale, bounds):
				candidates.append(hare.body)
	for rig in candidates:
		rig.set_scope_highlight(view_bit, true)
	for rig in highlighted:
		if is_instance_valid(rig) and not candidates.has(rig): rig.set_scope_highlight(view_bit, false)
	highlighted = candidates

func in_sight(center: Vector3, radius: float, bounds: Rect2) -> bool:
	var reach := ScopeTarget.HIGHLIGHT_RANGE + radius
	if eye.global_position.distance_squared_to(center) > reach * reach or eye.is_position_behind(center): return false
	var point := eye.unproject_position(center)
	var screen_radius := point.distance_to(eye.unproject_position(center + eye.global_basis.y * radius))
	return bounds.grow(screen_radius).has_point(point)

func clear_highlights() -> void:
	RenderingServer.global_shader_parameter_set(window_uniform, Vector4.ZERO)
	for rig in highlighted:
		if is_instance_valid(rig): rig.set_scope_highlight(view_bit, false)
	highlighted.clear()

func _exit_tree() -> void:
	if visible and eye != null: clear_highlights()
