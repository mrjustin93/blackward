# SPDX-License-Identifier: CC0-1.0
extends Node3D
## Glass is finite per run. Only the host advances physics and awards pickups.
## Each bottle keeps its id from the ground through flight, impact and fire.
const FX = preload("res://frag_visual.gd")
enum {GROUND, FLIGHT, SHARDS, FIRE}
enum {BEER, LIQUOR, LIT}
const BURN_TIME := 5.5
const RADIUS := 3.2
var game
var rng := RandomNumberGenerator.new()
var objects := {}
var bags := {}
var visuals := {}
var serial := 0
var scatter_pending := true
var models: Array[Mesh] = []
var glass_sound: AudioStreamWAV
var last_burn := 0.0
var guest_bag := Vector2i.ZERO
var incoming := {}

func setup(g) -> void:
	game = g
	for n in get_children():
		n.hide()
		n.queue_free()
	objects.clear()
	incoming.clear()
	visuals.clear()
	bags.clear()
	serial = 0
	last_burn = 0
	guest_bag = Vector2i.ZERO
	scatter_pending = true
	rng.randomize()
	if models.is_empty():
		models = [_glass(false),_glass(true)]
		glass_sound = _break_sound()
		FX.prepare_resources()

func _ray(a: Vector3,b: Vector3,mask := 1) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func _scatter() -> void:
	for region in 4:
		var liquor_slot := rng.randi_range(0,7)
		for index in 8:
			# Stratified across each route. Reject walls, trees and rooftops.
			for attempt in 12:
				var u := (index+rng.randf_range(.08,.92))/8.
				var p := Vector3.ZERO
				match region:
					0: p = Vector3(rng.randf_range(-79.5,-78.5),0,170*u-85)
					1: p = Vector3(rng.randf_range(85,90),0,160*u-80)
					2: p = Vector3(rng.randf_range(68,75),0,-90-60*u)
					3:
						p.z = 111+89*u
						p.x = -68+(p.z-105)*.27+5.5*sin((p.z-105)*.083)+rng.randf_range(-1.4,1.4)
				var floor_hit := _ray(p+Vector3.UP*3,p-Vector3.UP*2)
				if floor_hit.is_empty() or floor_hit.normal.y < .76 or floor_hit.position.y > .55: continue
				_add(GROUND,LIQUOR if index==liquor_slot else BEER,floor_hit.position+Vector3.UP*.018)
				break

func _add(phase: int,kind: int,p: Vector3,v := Vector3.ZERO) -> void:
	serial += 1
	var row := {"id":serial,"phase":phase,"kind":kind,"p":p,"v":v,"age":0.0,"yaw":rng.randf_range(-PI,PI)}
	objects[serial] = row
	_draw_item(row)

func _drop(id: int) -> void:
	objects.erase(id)
	incoming.erase(id)
	if visuals.has(id):
		visuals[id].hide()
		visuals[id].queue_free()
		visuals.erase(id)

func _alive(body: CharacterBody3D) -> bool:
	if body == game.player: return game.health > 0
	for member in game.teammates.values():
		if member.body == body: return member.hp > 0
	return false

func _gather(body: CharacterBody3D,dt: float) -> void:
	if not _alive(body): return
	if not bags.has(body): bags[body] = {"count":Vector2i.ZERO,"cool":0.0}
	var bag: Dictionary = bags[body]
	bag.cool = maxf(0,bag.cool-dt)
	for id in objects.keys():
		var item: Dictionary = objects[id]
		if item.phase != GROUND or body.global_position.distance_squared_to(item.p)>3.61: continue
		if bag.count[item.kind] >= (3 if item.kind==BEER else 1): continue
		if not _ray(body.global_position+Vector3.UP,item.p+Vector3.UP*.13).is_empty(): continue
		bag.count[item.kind] += 1
		_drop(id)
		if body == game.player: game.play_sound("pickup",-21,1.4)

func use_item(body: CharacterBody3D,aim: Basis,ignite: bool) -> void:
	if not bags.has(body) or not _alive(body) or not aim.is_finite(): return
	var bag: Dictionary = bags[body]
	if bag.cool>0: return
	var kind := LIQUOR if ignite or bag.count.x==0 else BEER
	if bag.count[kind]<=0: return
	bag.count[kind] -= 1
	bag.cool = .58
	var low := false
	if body == game.player: low = game.crouched
	else:
		for member in game.teammates.values():
			if member.body == body: low = member.low
	var origin := body.global_position+Vector3.UP*(.88 if low else 1.45)
	_add(FLIGHT,LIT if ignite else kind,origin,-aim.z.normalized()*24+Vector3.UP*3.1)

func status(body: CharacterBody3D) -> String:
	var count: Vector2i = bags[body].count if bags.has(body) else guest_bag
	return "T  GLASS ×%d    V  MOLOTOV ×%d" % [count.x,count.y]

func tick(dt: float) -> void:
	if scatter_pending:
		_scatter()
		scatter_pending = false
	for body in bags.keys():
		if not is_instance_valid(body): bags.erase(body)
	_gather(game.player,dt)
	for member in game.teammates.values(): _gather(member.body,dt)
	last_burn -= dt
	for id in objects.keys():
		var item: Dictionary = objects[id]
		if item.phase==GROUND: continue
		item.age += dt
		if item.phase==FLIGHT:
			item.v.y -= 14*dt
			var dest: Vector3 = item.p+item.v*dt
			var hit := _ray(item.p,dest,3)
			if hit.is_empty():
				item.p = dest
				if item.age>8: _drop(id); continue
			else:
				item.p = hit.position + hit.normal*.055
				item.age = 0.
				item.phase = FIRE if item.kind==LIT else SHARDS
				if item.phase==FIRE and hit.collider.has_method("ignite"): hit.collider.ignite()
				if hit.collider.has_method("damage"): hit.collider.damage(55)
				if item.phase==FIRE:
					var floor_hit := _ray(item.p,item.p-Vector3.UP*3)
					if floor_hit: item.p = floor_hit.position+Vector3.UP*.055
		elif item.age>(BURN_TIME if item.phase==FIRE else 1.3):
			_drop(id)
			continue
		if item.phase==FIRE and last_burn<=0:
			for actor in game.actors.duplicate():
				if not is_instance_valid(actor) or actor.is_queued_for_deletion(): continue
				if actor.global_position.distance_squared_to(item.p)>RADIUS*RADIUS: continue
				if _ray(item.p,actor.global_position+Vector3.UP).is_empty():
					if actor.has_method("ignite"): actor.ignite()
					actor.damage(8)
		_draw_item(item)
	if last_burn<=0: last_burn = .25

func snapshot() -> Array:
	var rows := []
	for item in objects.values():
		rows.append([item.id,item.phase,item.kind,item.p,item.age,item.yaw,item.v if item.phase==FLIGHT else null])
	var stock := {}
	for id in game.teammates:
		var body = game.teammates[id].body
		if bags.has(body): stock[id] = bags[body].count
	return [rows,stock]

func sync(data: Array) -> void:
	if data.size()!=2: return
	var ids := {}
	for row in data[0]:
		ids[row[0]] = true
		var item := {"id":row[0],"phase":row[1],"kind":row[2],"p":row[3],"age":row[4],"yaw":row[5],"v":row[6],"lead":0.}
		if item.phase == FLIGHT: incoming[item.id] = item
		else: incoming.erase(item.id)
		_draw_item(item)
	for id in visuals.keys():
		if not ids.has(id): _drop(id)
	var count: Vector2i = data[1].get(multiplayer.get_unique_id(),Vector2i.ZERO)
	if count.x>guest_bag.x or count.y>guest_bag.y: game.play_sound("pickup",-21,1.4)
	guest_bag = count

# Between 80 ms host updates predict the airborne art only. The next
# snapshot reconciles wall impacts, inventory, shattering and fire.
func _process(dt: float) -> void:
	if incoming.is_empty() or game.state!="run": return
	for item in incoming.values():
		var step := minf(dt,.08-item.lead)
		if step<=0: continue
		item.lead += step
		item.age += step
		item.v.y -= 14*step
		item.p += item.v*step
		_draw_item(item)

func _draw_item(item: Dictionary) -> void:
	var n: Node3D = visuals.get(item.id)
	if n and n.get_meta("phase") != item.phase:
		n.hide()
		n.queue_free()
		n = null
	if not n:
		n = Node3D.new()
		n.set_meta("phase",item.phase)
		add_child(n)
		visuals[item.id] = n
		n.global_position = item.p
		if item.phase<=FLIGHT:
			var model := MeshInstance3D.new()
			model.mesh = models[mini(item.kind,LIQUOR)]
			n.add_child(model)
			if item.phase==FLIGHT: model.position.y = -.16
			if item.kind==LIT: _flames(n,true)
			elif item.phase==GROUND:
				var glint := _particles(n,FX.resources.quad,FX.resources.spark_material,3,.9,.025)
				glint.position.y = .3
				glint.gravity = Vector3.UP*.22
				glint.material_override = FX.material(Color("ffc269" if item.kind==LIQUOR else "91dfb8"),FX.resources.flash_texture,true,3.)
		else:
			if item.age<.35: _shatter(n)
			if item.phase==FIRE: _flames(n,false)
	n.global_position = item.p
	if item.phase==GROUND: n.rotation.y = item.yaw
	if item.phase==FLIGHT: n.rotation = Vector3(item.age*11,item.yaw,.5)
	if n.has_node("Ember"):
		n.get_node("Ember").light_energy = (1.4+.22*sin(item.age*21)+.13*sin(item.age*37))*(.24 if item.phase==FLIGHT else 1.)

func _particles(n: Node3D,m: Mesh,mat: Material,count: int,life: float,size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = m
	p.material_override = mat
	p.amount = count
	p.lifetime = life
	p.scale_amount_min = size*.55
	p.scale_amount_max = size
	p.direction = Vector3.UP
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(p)
	return p

func _flames(n: Node3D,wick: bool) -> void:
	var light := OmniLight3D.new()
	light.name = "Ember"
	light.position.y = .24 if wick else .72
	light.light_color = Color("ff802f")
	light.omni_range = 1.8 if wick else 6.3
	n.add_child(light)
	for smoke in [false,true]:
		var mat := FX.material(Color.WHITE,FX.resources.dust_texture,true)
		var p := _particles(n,FX.resources.quad,mat,12 if wick else (34 if smoke else 120),1.65 if smoke else .76,.12 if wick else (1.2 if smoke else .85))
		p.position.y = .18 if wick else .08
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = .018 if wick else 2.8
		p.emission_ring_inner_radius = .001
		p.emission_ring_height = .035
		p.gravity = Vector3(.15,.65 if wick else 1.45,0)
		p.initial_velocity_min = .14 if wick else .55
		p.initial_velocity_max = .46 if wick else 1.6
		p.spread = 15
		p.angular_velocity_max = 90
		p.angular_velocity_min = -90
		var color := Gradient.new()
		color.offsets = PackedFloat32Array([0,.18,.52,1])
		color.colors = PackedColorArray([Color("31282100"),Color("261e1866"),Color("211d1d48"),Color("17151b00")]) if smoke else PackedColorArray([Color("ffd89900"),Color(3,1.6,.35,1),Color(2,.18,.012,.95),Color("63050000")])
		p.color_ramp = color
		p.preprocess = .32

func _shatter(n: Node3D) -> void:
	var shard := PrismMesh.new()
	shard.size = Vector3(.018,.045,.006)
	var mat := FX.material(Color("86ad93"))
	mat.roughness = .1
	var p := _particles(n,shard,mat,32,.7,1.4)
	p.one_shot = true
	p.explosiveness = 1
	p.spread = 82
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 4.7
	p.angular_velocity_max = 550
	p.angular_velocity_min = -550
	p.restart()
	var sound := AudioStreamPlayer3D.new()
	sound.stream = glass_sound
	sound.unit_size = 7
	sound.max_distance = 40
	n.add_child(sound)
	sound.play()

# A cascade of short, inharmonic glass resonances. No third-party recordings.
func _break_sound() -> AudioStreamWAV:
	var a := AudioStreamWAV.new()
	a.mix_rate = 22050
	a.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedFloat32Array()
	samples.resize(18000)
	var r := RandomNumberGenerator.new()
	r.seed = 1452
	for i in 52:
		var start := int(pow(r.randf(),3)*9200)
		var freq := r.randf_range(1050,7800)*TAU
		for j in 4500:
			var t := j/22050.
			samples[start+j] += (.6*sin(freq*t)+.4*r.randf_range(-1,1))*exp(-t*34.)*(1-start/11000.)
	var data := PackedByteArray()
	data.resize(samples.size()*2)
	for i in samples.size(): data.encode_s16(2*i,int(tanh(samples[i]*.38)*22000))
	a.data = data
	return a

# Revolve a single cross section from the heel to the inside of the mouth.
# Each UV strip shares the same distressed embossed label atlas.
func _glass(spirit: bool) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(0,.006),Vector2(.039,0),Vector2(.046,.003),Vector2(.05,.013),
		Vector2(.05,.025),Vector2(.048,.03),Vector2(.048,.175),Vector2(.046,.194),
		Vector2(.042,.208),Vector2(.027,.232),Vector2(.019,.25),Vector2(.016,.314),
		Vector2(.019,.318),Vector2(.019,.328),Vector2(.017,.331),Vector2(.012,.331),
		Vector2(.012,.308),Vector2(0,.304)]
	if spirit:
		profile[8] = Vector2(.042,.201)
		profile[9] = Vector2(.025,.21)
		profile[10] = Vector2(.018,.22)
	for h in range(profile.size()-1):
		for i in 32:
			var corners := [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]
			if h==0: corners = corners.slice(3)
			if h==profile.size()-2: corners = corners.slice(0,3)
			for offset: Vector2i in corners:
				var v: Vector2 = profile[h+offset.y]
				var u: float = (i+offset.x)/32.
				var radius := v.x*(1.28 if spirit and h+offset.y<9 else 1.)
				surface.set_uv(Vector2(u,v.y/.332))
				surface.add_vertex(Vector3(radius*cos(u*TAU),v.y,radius*sin(u*TAU)))
	surface.index()
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	var image := Image.create(256,256,false,Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 258
	var glass := Color("773308" if spirit else "124428")
	var trim := Color("ffd27e" if spirit else "97e1b9")
	for y in 256:
		for x in 256:
			var c := glass
			if y in [244,245,251,252] or (y>=196 and y<213):
				c = trim*.65
			if y>33 and y<128:
				var d := Vector2(absf(x%128-64),absf(y-80))
				c = Color("42150e" if spirit else "11211d")
				if d.y>42 or absf(d.y-36)<1.5 or absf(d.x*.8+d.y-30)<2: c = trim
				if (d.x<3 and d.y<18) or (d.x<13 and absf(y-86)<2): c = trim
				if r.randf()<.04: c = glass
			image.set_pixel(x,y,c*r.randf_range(.83,1.0))
	image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = .17
	material.metallic_specular = .86
	material.emission_enabled = true
	material.emission_texture = material.albedo_texture
	material.emission = Color.WHITE
	material.emission_energy_multiplier = .38
	surface.set_material(material)
	return surface.commit()
