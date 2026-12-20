extends Node3D
## Original reshaping, pelage, material work and animation direction for RAZ.
## Skeletons, source topology, maps & animation clips by vinish.dev, CC BY 4.0.
## See CREDITS.txt at project root for original notices and license.

const RIG = {
	"brute":preload("res://assets/infected/brute.glb"),
	"wolf":preload("res://assets/infected/brute.glb"),
	"police":preload("res://assets/infected/soldier.glb"),
	"drunk":preload("res://assets/infected/walker.glb"),
	"meth":preload("res://assets/infected/runner.glb"),
	"ghost":preload("res://assets/infected/nurse.glb")
}
const SCALE = {"brute":1.04,"wolf":1.04,"police":1.05,"drunk":1.02,"meth":1.01,"ghost":1.12}
const EYES = {"brute":1.942,"police":1.708,"drunk":1.671,"meth":1.586,"ghost":1.578}
const FABRIC = {
	"brute":{"Tank_Grey":"997765","Denim_Dark":"3b4145"},
	"police":{"Camo":"293855","Vest_Tan":"212938","Strap":"191a24","Helmet":"283044"},
	"drunk":{"Shirt_Blue":"855938","Denim":"343635","Hair_Dark":"423324"},
	"meth":{"Sport_Top":"afb8ab","Leggings":"34202b","Hair_Dark":"c8a46a","Stripe":"ab4833"},
	"ghost":{"Hair_Dark":"1d2936","Scrub":"d7e6e2"}
}
const HIDE = preload("res://raz/creature.gdshader")
const VEIL = preload("res://raz/creature_veil.gdshader")
static var skins := {}
static var tonfa: ArrayMesh
static var grain: ImageTexture
static var patch: ImageTexture
var kind := ""
var model: Node3D
var animator: AnimationPlayer
var body: MeshInstance3D
var skeleton: Skeleton3D
var morph_materials: Array[ShaderMaterial] = []
var phase := 0.0
var wound := 0.0
var dying := -1.0
var previous := ""
var weight := -1.0
var flash: StandardMaterial3D

func configure(which: String) -> void:
	if model:
		if which == kind: return
		model.free()
		morph_materials.clear()
		previous = ""
		wound = 0.
		dying = -1.
		weight = -1.
	kind = which
	var base := "brute" if kind == "wolf" else kind
	model = RIG[base].instantiate()
	add_child(model)
	model.rotation.y = PI
	model.scale = Vector3.ONE * float(SCALE[base])
	animator = model.find_children("*","AnimationPlayer",true,false)[0]
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Idle","Walk","Run","Bite"]:
		animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	body = model.find_children("*","MeshInstance3D",true,false)[0]
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	body.custom_aabb = AABB(Vector3(-1.7,-.7,-1.6),Vector3(3.4,3.8,3.2))
	if not skins.has(base):
		skins[base] = sculpt(body.mesh,base)
	body.mesh = skins[base]
	if base == "brute":
		# Each foe owns the material transition, sharing the much larger rigged mesh.
		for i in body.mesh.get_surface_count():
			var mat: Material = body.mesh.surface_get_material(i)
			if mat is ShaderMaterial:
				var unique: ShaderMaterial = mat.duplicate()
				body.set_surface_override_material(i,unique)
				morph_materials.append(unique)
	if base == "police": fit_baton()
	phase = fmod(get_instance_id() * .00047,TAU)
	animate(0.,0.,0.,false,0.)
	animator.advance(phase * .17)

func hit() -> void:
	wound = .22
	if not flash:
		flash = StandardMaterial3D.new()
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.albedo_color = Color(.85,.22,.09,.25)
	body.material_overlay = flash

func die() -> void:
	dying = 0.

func animate(speed: float, attack: float, change: float, feeding: bool, delta: float) -> void:
	if not model: return
	phase += delta
	if wound > 0.:
		wound = maxf(0.,wound-delta)
		flash.albedo_color.a = maxf(0.,(wound-.12)*2.5)
		if wound <= .12: body.material_overlay = null
	var shape := 1. if kind == "wolf" else smoothstep(.03,.98,change)
	var changing := kind == "brute" and change > 0. and change < 1.
	if kind in ["brute","wolf"] and weight != shape:
		weight = shape
		body.set_blend_shape_value(0,shape)
		model.scale = Vector3.ONE * (1.04 + .196 * shape)
		for m in morph_materials: m.set_shader_parameter("turn",shape)
	var action := "Run" if speed>2.8 else ("Walk" if speed>.15 else "Idle")
	var rate := clampf(speed/3.8,.87,2.05) if action=="Run" else (1.22 if action=="Walk" else .91)
	if kind == "ghost":
		action = "Idle"
		rate = .23
		model.position.y = .22+.08*sin(phase*1.9)
		model.rotation.z = .067*sin(phase*1.24)
	if kind == "drunk": model.rotation.z = .059*sin(phase*2.72)+.023*cos(phase*4.)
	if kind == "meth": model.rotation.z = .029*sin(phase*15.)*pow(absf(sin(phase*2.)),5.)
	if feeding: action = "Bite"
	elif attack > 0.: action = "Bite" if shape>.65 else "Attack"
	elif wound > 0. and not changing: action = "Hit"
	elif changing: action = "Scream"
	if dying>=0.:
		action = "Death"
		dying += delta
		rate = 1.47
	if action != previous:
		animator.play(action,.09 if previous!="" else 0.)
		previous = action
	if action == "Scream": animator.seek(change*animator.current_animation_length,true)
	elif action == "Hit": animator.seek((.22-wound)*2.9,true)
	elif attack>0. and not feeding and action in ["Bite","Attack"]:
		animator.seek(clampf(attack,0.,.999)*animator.current_animation_length,true)
	else: animator.advance(delta*rate)
	if dying>=0.: return
	if shape>.0 or feeding:
		bend("Spine",Vector3(.39*shape+(.58 if feeding else 0.),0.,0.))
		bend("Head",Vector3(-.62*shape,.07*sin(phase*3.),0.))
	elif kind == "ghost":
		bend("Head",Vector3(-.38,sin(phase*.8)*.16,.66+.045*cos(phase*7.)))
	elif kind == "drunk":
		bend("Head",Vector3(-.18,.14*sin(phase*1.5),.19))
	elif kind=="police":
		bend("Spine2",Vector3(-.21,0.,0.))
		bend("Head",Vector3(-.16,.11,-.13))
	elif kind=="meth":
		bend("Head",Vector3(-.24,.026+.08*sin(phase*7.),-.29))
	else:
		bend("Head",Vector3(-.24,-.19,-.11))

func bend(part: String, offset: Vector3) -> void:
	var id := skeleton.find_bone("mixamorig_"+part)
	if id >= 0:
		skeleton.set_bone_pose_rotation(id,skeleton.get_bone_pose_rotation(id)*Quaternion.from_euler(offset))

# All anatomical changes operate in bind space. The same skin weights, skeleton
# and topology are preserved through the entire transformation.
static func anatomy(p: Vector3, base: String, surface: String) -> Vector3:
	var x := absf(p.x)
	var eye: float = EYES[base]
	var d := p.y-eye
	var head := smoothstep(-.185,-.102,d)
	var nose := smoothstep(.014,.082,p.z)
	var jaw := nose*head*(1.-smoothstep(-.072,-.031,d))
	var q := p
	match base:
		"brute":
			var upper := smoothstep(1.12,1.7,p.y)
			q.x *= 1.+.21*upper*(1.-smoothstep(.21,.52,x))
			q.z *= 1.+.39*upper
			# Lengthen snout from the nasion down. Both jaws and the gums
			# travel together, with a second falloff to reveal the canines.
			var snout := smoothstep(.005,.10,p.z)*(1.-smoothstep(-.041,-.016,d))*head*(1.-smoothstep(.018,.088,x))
			q.z += .139*snout + head*.075
			q.x += p.x*.32*snout
			q.y -= jaw*.054
			q.y += .04*snout
			var ear := smoothstep(.051,.09,x)*head*smoothstep(-.081,.004,d)*(1.-smoothstep(.005,.084,p.z))
			# Lift the temples along with the ears, sweeping the crown backward.
			var crown := smoothstep(.004,.065,d)
			q.z -= .043*crown
			q.y -= .032*crown
			q.y += .028*smoothstep(.076,.125,p.z)*smoothstep(-.071,-.037,d)*(1.-smoothstep(-.028,-.014,d))
			q.y += .026*smoothstep(-.081,-.068,d)*(1.-smoothstep(-.066,-.052,d))*nose
			q.x *= 1.-.18*snout
			q.y += ear*.168
			q.x += signf(p.x)*ear*.047
			q.z -= ear*.052
			if surface == "Teeth":
				var fang := exp(-pow((x-.017)/.004,2.))
				if p.y >= 1.869:
					q.y -= (.005+.041*fang)*(1.-smoothstep(1.872,1.885,p.y))
				else: q.y += .016*smoothstep(1.854,1.865,p.y)
				q.z += .012
				q.x *= 1.28
				q.z += fang*.007
			var claws := smoothstep(1.083,1.22,x)
			q.x += signf(p.x)*.102*claws
			q.y -= .091*claws
			q.z += .087*claws
		"ghost":
			# Pulled down into the mist, with a ragged hem lifted by the wind.
			var skirt := 1.-smoothstep(.18,.88,p.y)
			q.x *= 1.+.44*skirt
			q.z -= skirt*(.22+.12*cos(p.x*25.))
			q.y -= .104*jaw
			q.x *= 1.-.22*jaw
			if surface=="Hair_Dark":
				q.y -= (.09+.045*sin(p.x*191.))*(1.-smoothstep(-.012,.1,d))
			if x>.53: q.x += signf(p.x)*.19*smoothstep(.53,.84,x)
		"meth":
			q.x *= 1.-.14*(1.-head)*(1.-smoothstep(.12,.29,x))
			if surface=="Sport_Top": q.x *= 1.-.10*smoothstep(1.25,1.42,p.y)
			q.z *= .84+.16*head
			q.x += .014*jaw
			q.y -= .016*jaw
			q.z += smoothstep(.6,.82,x)*.076
		"drunk":
			var belly := exp(-pow((p.y-1.081)/.255,2.))
			q.z += belly*smoothstep(-.07,.124,p.z)*.075
			q.x *= 1.+.11*belly
			q.y += .018*jaw
			q.x *= 1.+.22*head*(1.-smoothstep(-.064,.014,d))
			if surface=="Hair_Dark":
				q.y -= .09*(1.-smoothstep(-.04,.04,d))
			if surface=="Shirt_Blue":
				q.y -= (.027+.02*sin(p.x*67.))*(1.-smoothstep(.91,1.05,p.y))
		"police":
			q.y += .022*jaw
			q.x *= 1.+.06*(1.-head)*(1.-smoothstep(.18,.39,x))
			q.z *= 1.12-.12*head
			if surface=="Helmet":
				q.z += .018*smoothstep(.038,.12,p.z)
				q.y -= .01*smoothstep(.04,.11,p.z)
	return q

static func normals_for(points: PackedVector3Array, ids: PackedInt32Array, original: PackedVector3Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for t in range(0,ids.size(),3):
		var i := ids[t]
		var j := ids[t+1]
		var k := ids[t+2]
		var n := (points[k]-points[i]).cross(points[j]-points[i])
		normals[i] += n
		normals[j] += n
		normals[k] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared()>1e-18 else original[i]
	return normals

static func sculpt(source: Mesh, base: String) -> ArrayMesh:
	var new_mesh := ArrayMesh.new()
	var lycan := base=="brute"
	if lycan:
		new_mesh.add_blend_shape("Rupture")
		new_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for i in source.get_surface_count():
		var a := source.surface_get_arrays(i)
		var old: StandardMaterial3D = source.surface_get_material(i)
		var label := old.resource_name
		var src: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var target := src.duplicate()
		var coordinates := PackedVector2Array()
		coordinates.resize(target.size())
		for j in target.size():
			var v := src[j]
			target[j] = anatomy(v,base,label)
			coordinates[j] = Vector2(v.x,v.y)
		var ns := normals_for(target,a[Mesh.ARRAY_INDEX],a[Mesh.ARRAY_NORMAL])
		a[Mesh.ARRAY_TEX_UV2] = coordinates
		var shapes: Array[Array] = []
		if lycan:
			var dst := []
			dst.resize(Mesh.ARRAY_MAX)
			dst[Mesh.ARRAY_VERTEX] = target
			dst[Mesh.ARRAY_NORMAL] = ns
			dst[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
			shapes.append(dst)
		else:
			a[Mesh.ARRAY_VERTEX] = target
			a[Mesh.ARRAY_NORMAL] = ns
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,shapes)
		new_mesh.surface_set_material(i,treatment(old,base))
		if lycan and i==0: new_mesh.set_meta("fur",fur_data(a,target,ns))
	if lycan:
		var fur: Array = new_mesh.get_meta("fur")
		new_mesh.remove_meta("fur")
		var shapes: Array[Array] = [fur[1]]
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,fur[0],shapes)
		var tufts := StandardMaterial3D.new()
		tufts.vertex_color_use_as_albedo = true
		tufts.cull_mode = BaseMaterial3D.CULL_DISABLED
		tufts.roughness = .97
		new_mesh.surface_set_material(new_mesh.get_surface_count()-1,tufts)
	return new_mesh

# Swept guard hairs grow from the same weighted vertices as the skin. Each
# strand is fully collapsed in human form and follows the underlying bone mix.
static func fur_data(a: Array, target: PackedVector3Array, ns: PackedVector3Array) -> Array:
	var roots: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var wt: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var vs := PackedVector3Array()
	var ends := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3491
	for i in roots.size():
		var v := roots[i]
		var mane := v.y>1.66 and absf(v.x)<.42
		if v.y<1.31 or (v.y>1.79 and v.y<1.99 and v.z>.033 and absf(v.x)<.061): continue
		if rng.randf()>(.96 if mane else .21): continue
		var n := ns[i]
		var tangent := n.cross(Vector3(.13,-1.,-.48)).normalized()
		var width := rng.randf_range(.002,.006)
		var length := rng.randf_range(.018,.09) if mane else rng.randf_range(.012,.046)
		var start := target[i]-n*.001
		var tip := start + (n*.47+Vector3(rng.randf_range(-.29,.29),rng.randf_range(-1.,-.48),rng.randf_range(-.71,-.28)))*length
		var tone := Color("1a1212").lerp(Color("574943"),rng.randf()*.76)
		for j in 3:
			vs.append(v)
			ends.append([start-width*tangent,start+width*tangent,tip][j])
			normals.append(n)
			colors.append(tone.darkened(.5) if j!=2 else tone.lightened(.04))
			for b in 4:
				bones.append(ids[i*4+b])
				weights.append(wt[i*4+b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var dst := []
	dst.resize(Mesh.ARRAY_MAX)
	dst[Mesh.ARRAY_VERTEX] = ends
	dst[Mesh.ARRAY_NORMAL] = normals
	return [arrays,dst]

static func treatment(old: StandardMaterial3D, base: String) -> Material:
	if not grain:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = .042
		noise.fractal_octaves = 5
		var tex := noise.get_seamless_image(256,256)
		tex.generate_mipmaps()
		grain = ImageTexture.create_from_image(tex)
		patch = insignia()
	var label := old.resource_name
	var tint := old.albedo_color
	if label in FABRIC[base]: tint = Color(FABRIC[base][label])
	var skin := label.begins_with("Skin")
	if skin: tint = Color({"brute":"bca18f","police":"846957","drunk":"bd8773","ghost":"c7d6d4","meth":"bcc8c0"}[base])
	if label=="Teeth" and base!="ghost":
		var enamel: StandardMaterial3D = old.duplicate()
		enamel.albedo_color = Color("a88965")
		enamel.emission_enabled = true
		enamel.emission = Color("664633")
		enamel.emission_energy_multiplier = .29 if base=="brute" else .09
		return enamel
	if label == "Eye" and base=="ghost":
		var eye: StandardMaterial3D = old.duplicate()
		eye.emission_enabled = true
		eye.emission = Color("9acaca")
		eye.emission_energy_multiplier = .78
		eye.roughness = .17
		return eye
	var m := ShaderMaterial.new()
	m.shader = VEIL if base=="ghost" else HIDE
	m.set_shader_parameter("tint",tint)
	m.set_shader_parameter("grain",grain)
	if old.albedo_texture: m.set_shader_parameter("base_map",old.albedo_texture)
	if base=="ghost": return m
	if old.normal_texture: m.set_shader_parameter("pores",old.normal_texture)
	m.set_shader_parameter("living",skin)
	m.set_shader_parameter("iris",label=="Eye")
	m.set_shader_parameter("beard",base=="drunk")
	m.set_shader_parameter("gaunt",base=="meth")
	m.set_shader_parameter("officer",base=="police")
	m.set_shader_parameter("salt",float(EYES[base])*57.)
	m.set_shader_parameter("eye_level",EYES[base])
	m.set_shader_parameter("badge",patch)
	m.set_shader_parameter("is_uniform",label=="Vest_Tan")
	m.set_shader_parameter("checkered",label=="Shirt_Blue")
	m.set_shader_parameter("clothing",label in ["Shirt_Blue","Tank_Grey","Sport_Top"])
	m.set_shader_parameter("metal",old.metallic)
	m.set_shader_parameter("finish",clampf(old.roughness,.32,.91))
	return m

static func insignia() -> ImageTexture:
	var im := Image.create(132,36,false,Image.FORMAT_RGB8)
	im.fill(Color("101322"))
	var ink := Color("d4ceaf")
	for y in [1,33]: im.fill_rect(Rect2i(1,y,130,2),ink)
	var glyphs := [[30,17,17,30,16,16,16],[14,17,17,17,17,17,14],[16,16,16,16,16,16,31],[31,4,4,4,4,4,31],[15,16,16,16,16,16,15],[31,16,16,30,16,16,31]]
	for i in glyphs.size():
		for y in 7:
			for x in 5:
				if glyphs[i][y] & (16 >> x): im.fill_rect(Rect2i(6+i*21+x*3,y*4+4,3,4),ink)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func fit_baton() -> void:
	if not tonfa:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var profile := [Vector2(-.12,.018),Vector2(-.117,.023),Vector2(-.107,.023),Vector2(-.101,.017)]
		for i in 15:
			profile.append(Vector2(-.097+i*.009,.0175))
			profile.append(Vector2(-.094+i*.009,.0185))
		profile.append_array([Vector2(.044,.018),Vector2(.049,.024),Vector2(.057,.024),Vector2(.062,.019),Vector2(.19,.018),Vector2(.194,.014),Vector2(.33,.014),Vector2(.334,.012),Vector2(.48,.012),Vector2(.481,.014),Vector2(.491,.014),Vector2(.497,.001)])
		for i in profile.size()-1:
			for j in 16:
				for offset: Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]:
					var point: Vector2 = profile[i+offset.x]
					var angle := TAU*(j+offset.y)/16.
					st.set_color(Color("1c2027") if point.x<.19 else Color("999790"))
					st.add_vertex(Vector3(cos(angle)*point.y,sin(angle)*point.y,point.x))
		st.generate_normals()
		st.index()
		tonfa = st.commit()
		var steel := StandardMaterial3D.new()
		steel.vertex_color_use_as_albedo = true
		steel.metallic = .75
		steel.roughness = .28
		steel.cull_mode = BaseMaterial3D.CULL_DISABLED
		tonfa.surface_set_material(0,steel)
	var grip := BoneAttachment3D.new()
	skeleton.add_child(grip)
	grip.bone_name = "mixamorig_RightHand"
	var rod := MeshInstance3D.new()
	rod.mesh = tonfa
	grip.add_child(rod)
	rod.position = Vector3(-.069,-.019,.01)
	rod.rotation = Vector3(-.32,-.24,0.)
