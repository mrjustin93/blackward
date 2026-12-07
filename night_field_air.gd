extends Node3D
## Native Forward+ can pick up narrow banks of mist in the flashlight. A few
## pale moths mark the working porch lamp once the circuit is restored.
var moths: Array[Node3D] = []
var wing_pairs: Array = []
var time := 0.0
var ufo := Sprite3D.new()
var trail := MeshInstance3D.new()
var ribbon := ImmediateMesh.new()
const TRAIL_SECONDS := .48
const TRAIL_STEPS := 8
var flight_time := 0.0
# Horizontal offsets from the zenith. Uneven legs alternate drifts and quick turns.
const FLIGHT_PATH := [Vector2(.18,-.40),Vector2(.35,-.31),Vector2(.29,-.39),
	Vector2(-.03,-.34),Vector2(.04,-.19),Vector2(.19,-.29)]
const LEG_SECONDS := [5.0,1.35,6.2,2.0,4.6,2.5]
var flight_leg := 0

var atmosphere: Environment
var sunlight: DirectionalLight3D
var night_sky: Material
var day_sky := ProceduralSkyMaterial.new()
var mobile_lighting := false

func configure_lighting(env: Environment,light: DirectionalLight3D,daylight: bool,mobile := false) -> void:
	atmosphere = env
	sunlight = light
	mobile_lighting = mobile
	night_sky = env.sky.sky_material
	day_sky.sky_top_color = Color("688eb8")
	day_sky.sky_horizon_color = Color("c6d1d3")
	day_sky.ground_horizon_color = day_sky.sky_horizon_color
	set_daylight(daylight)

func set_daylight(enabled: bool) -> void:
	atmosphere.sky.sky_material = day_sky if enabled else night_sky
	atmosphere.tonemap_exposure = .96 if enabled else .44
	atmosphere.ambient_light_color = Color("cbdded") if enabled else Color("8a9fb8")
	atmosphere.ambient_light_energy = .55 if enabled else .008
	atmosphere.background_energy_multiplier = .95 if enabled else .32
	atmosphere.fog_density = .004 if enabled else .016
	atmosphere.fog_light_color = Color("bdcbd2") if enabled else Color("0a111b")
	atmosphere.fog_light_energy = .72 if enabled else .45
	sunlight.rotation_degrees = Vector3(-46,132,0) if enabled else Vector3(-24,155,0)
	sunlight.light_color = Color("ffebcb") if enabled else Color("c2d8ff")
	sunlight.light_energy = 1.05 if enabled else .018
	sunlight.light_volumetric_fog_energy = .08 if enabled else .24
	# The faint moon does not need a second shadow pass on a phone. Keep
	# nearby sun shadows when daylight is selected, including mid-run changes.
	sunlight.shadow_enabled = enabled or not mobile_lighting
	sunlight.directional_shadow_max_distance = 24.0 if mobile_lighting else 55.0

func build(env: Environment, porch: Vector3) -> void:
	var glow := GradientTexture2D.new()
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(.5,.5)
	glow.fill_to = Vector2(1,.5)
	glow.gradient = Gradient.new()
	glow.gradient.offsets = PackedFloat32Array([0,.13,.23,.54,1])
	glow.gradient.colors = PackedColorArray([Color(1,.83,.42),Color(1,.65,.20),Color(1,.35,.055,.85),Color(1,.22,.015,.19),Color(1,.18,.01,0)])
	ufo.texture = glow
	ufo.pixel_size = .063
	ufo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ufo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_texture = glow
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ufo.material_override = material
	add_child(ufo)
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.disable_fog = true
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_material.vertex_color_use_as_albedo = true
	trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail.material_override = trail_material
	trail.mesh = ribbon
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	update_ufo(0.)
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		env.volumetric_fog_enabled = true
		env.volumetric_fog_length = 47
		env.volumetric_fog_density = 0.0012
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_ambient_inject = .16
		var medium := ShaderMaterial.new()
		medium.shader = preload("res://assets/night_field/ground_mist.gdshader")
		for patch in [
			[Vector3(2,.66,19),Vector3(16,1.45,9)],
			[Vector3(-15,.62,16),Vector3(13,1.40,8)],
			[Vector3(-2,.75,1),Vector3(14,1.75,10)],
			[Vector3(15,.52,-10),Vector3(11,1.10,7)]]:
			var fog := FogVolume.new()
			fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
			fog.size = patch[1]
			fog.material = medium
			add_child(fog)
			fog.position = patch[0]
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3.ZERO,Vector3(.027,.005,.014),Vector3(.019,0,-.019)]:
		shape.add_vertex(v)
	shape.generate_normals()
	var mesh := shape.commit()
	var scales := StandardMaterial3D.new()
	scales.cull_mode = BaseMaterial3D.CULL_DISABLED
	scales.albedo_color = Color("b3a488")
	mesh.surface_set_material(0,scales)
	var pool := Node3D.new()
	add_child(pool)
	pool.position = porch
	for i in 4:
		var insect := Node3D.new()
		pool.add_child(insect)
		var wings := []
		for side in [-1,1]:
			var wing := MeshInstance3D.new()
			wing.mesh = mesh
			wing.scale.x = side
			wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			insect.add_child(wing)
			wings.append(wing)
		moths.append(insect)
		wing_pairs.append(wings)
		insect.visible = false

func update_ufo(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	flight_time += dt
	while flight_time>=LEG_SECONDS[flight_leg]:
		flight_time -= LEG_SECONDS[flight_leg]
		flight_leg = (flight_leg+1)%FLIGHT_PATH.size()
	var strength := ufo_strength(flight_leg,flight_time)
	ufo.visible = strength>0.
	ufo.material_override.albedo_color = Color(1,1,1,strength)
	ufo.global_position = camera.global_position+sky_offset(flight_leg,flight_time)
	trail.global_position = camera.global_position
	ribbon.clear_surfaces()
	if strength==0. and ufo_strength(flight_leg,flight_time-TRAIL_SECONDS)==0.: return
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in TRAIL_STEPS+1:
		var age := float(i)/TRAIL_STEPS
		var leg := flight_leg
		var t := flight_time-age*TRAIL_SECONDS
		if t<0.:
			leg = posmod(leg-1,FLIGHT_PATH.size())
			t += LEG_SECONDS[leg]
		var point := sky_offset(leg,t)
		var tangent: Vector2 = FLIGHT_PATH[(leg+1)%FLIGHT_PATH.size()]-FLIGHT_PATH[leg]
		var width := point.cross(Vector3(tangent.x,0,tangent.y)).normalized()*.24*(1.-age)
		ribbon.surface_set_color(Color(1,.30,.045,.68*(1.-age)*ufo_strength(leg,t)))
		ribbon.surface_add_vertex(point-width)
		ribbon.surface_add_vertex(point+width)
	ribbon.surface_end()

func sky_offset(leg: int,t: float) -> Vector3:
	var progress := smoothstep(0.,1.,t/float(LEG_SECONDS[leg]))
	var bearing: Vector2 = FLIGHT_PATH[leg].lerp(FLIGHT_PATH[(leg+1)%FLIGHT_PATH.size()],progress)
	return Vector3(bearing.x,1.,bearing.y).normalized()*155.

func ufo_strength(leg: int,t: float) -> float:
	if leg==2: return 1.-smoothstep(1.8,2.05,t)+smoothstep(4.35,4.7,t)
	if leg==4: return 1.-smoothstep(.8,1.,t)+smoothstep(2.,2.25,t)
	return 1.

func update(dt: float, powered: bool) -> void:
	update_ufo(dt)
	if not powered: return
	time += dt
	for i in moths.size():
		var t := time*(1+i*.16)+i*2.34
		var insect := moths[i]
		insect.visible = true
		insect.position = Vector3(sin(t*2.4)*.22+cos(t*3.7)*.13,sin(t*2.9)*.27,cos(t*2.4)*.24)
		insect.rotation.y = -t*2.4
		var flap := sin(t*38.0)*.88
		wing_pairs[i][0].rotation.z = -flap
		wing_pairs[i][1].rotation.z = flap
