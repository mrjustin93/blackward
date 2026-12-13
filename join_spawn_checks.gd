extends SceneTree
## Real physics queries exercise nearby admission without starting room servers.
const Spawn := preload("res://join_spawn.gd")
const Room := preload("res://shared_room.gd")
const Friends := preload("res://friends_field.gd")
var failures := 0

class FlatGround extends RefCounted:
	func elevation(_spot: Vector3) -> float: return 0.

class SpawnLevel extends Node3D:
	var ground := FlatGround.new()
	var checkpoint := {}
	var rooms := [{"entry":Vector2i.ZERO}]
	func cell_to_world(_cell: Vector2i) -> Vector3: return Vector3(-30,0,15)

class TestRoom extends Room:
	func _ready() -> void: add_child(network_label)
	func make_avatar(_id: int,_solid: bool) -> CharacterBody3D:
		var body := CharacterBody3D.new()
		add_child(body)
		return body

class TestHost extends Friends:
	func _ready() -> void: add_child(network_label)
	func make_avatar(_id: int,_solid: bool) -> CharacterBody3D:
		var body := CharacterBody3D.new()
		add_child(body)
		return body

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func block(parent: Node3D,at: Vector3,size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	body.collision_layer = 1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body

func nearby(spot: Vector3,anchor: Vector3) -> bool:
	return spot.distance_to(anchor)<3.2 and Vector2(spot.x-anchor.x,spot.z-anchor.z).length()>.85

func run() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	block(fixture,Vector3(0,-.25,0),Vector3(150,.5,450))
	block(fixture,Vector3(.6,1.5,0),Vector3(.18,3,8))
	block(fixture,Vector3(20,3.8,0),Vector3(12,.4,12))
	block(fixture,Vector3(-30,7.8,0),Vector3(1,.4,4))
	block(fixture,Vector3(-28.8,7.8,0),Vector3(.8,.4,4))
	block(fixture,Vector3(40,1.5,0),Vector3(8,3,8))
	var immediate: Array[Vector3] = []
	for i in 3:
		var start := Spawn.find_spot(fixture,[],Vector3(-30,.08,15),immediate)
		for other: Vector3 in immediate: check(start.distance_to(other)>.9,"Three synchronous reset spawns remain distinct before physics publishes the floor")
		immediate.append(start)
	await physics_frame
	await physics_frame
	for start: Vector3 in immediate:
		var floor := Spawn.supported_floor(fixture.get_world_3d().direct_space_state,start,[])
		check(not floor.is_empty() and start.distance_to(floor.position+Vector3.UP*.08)<.01,"Pre-physics reset positions match the published floor")
	var fallback := Vector3(-30,.08,15)
	var anchor := Vector3(0,.08,0)
	var spot := Spawn.find_spot(fixture,[anchor],fallback,[anchor])
	check(nearby(spot,anchor) and spot.x<.27,"Joining player stays beside the teammate on the same side of a wall")
	check(absf(spot.y-.08)<.01,"Spawn feet rest above the actual floor")
	var next := Spawn.find_spot(fixture,[anchor],fallback,[anchor,spot])
	check(nearby(next,anchor) and next.distance_to(spot)>.9,"Consecutive joins cannot occupy the same spot before the next physics tick")
	var raised := Vector3(20,4.08,0)
	spot = Spawn.find_spot(fixture,[raised],fallback,[raised])
	check(nearby(spot,raised) and absf(spot.y-4.08)<.01,"A teammate on a raised floor keeps the joiner on that floor")
	var island := Vector3(-30,8.08,0)
	spot = Spawn.find_spot(fixture,[island],fallback,[island])
	check(absf(spot.x-island.x)<.2 and absf(spot.z-island.z)>.9 and spot.y>8.,"Adjacent placement cannot cross a gap or hang off its edge")
	spot = Spawn.find_spot(fixture,[Vector3(40,.08,0)],fallback,[])
	check(spot.distance_to(fallback)<.01,"An obstructed teammate uses the checked checkpoint fallback")
	spot = Spawn.find_spot(fixture,[],fallback,[])
	check(spot.distance_to(fallback)<.01,"An empty room uses its checkpoint/start")
	await check_admission(fixture)
	fixture.queue_free()
	await process_frame
	if failures==0:
		print("JOIN SPAWN PASS: nearby admission, both maps, hosted Field, reconnect inventory, floor height, walls, gaps, occupied spots and checkpoint fallback.")
	quit(int(failures>0))

func check_admission(fixture: Node3D) -> void:
	for field: bool in [false,true]:
		var room := TestRoom.new()
		room.field_mode = field
		fixture.add_child(room)
		room.set_physics_process(false)
		room.set_process(false)
		room.level = SpawnLevel.new()
		room.add_child(room.level)
		# One dead member must not override a living teammate far from the start.
		var dead := CharacterBody3D.new()
		room.add_child(dead)
		dead.position = Vector3(-10,.08,15)
		var live := CharacterBody3D.new()
		room.add_child(live)
		live.position = Vector3(15,.08,20)
		room.teammates[2] = {"body":dead,"hp":0.}
		room.teammates[3] = {"body":live,"hp":100.}
		room.field_checkpoint = {"pose":Transform3D(Basis.IDENTITY,Vector3(-30,.08,15))}
		room.add_member(4,"a".repeat(48),{"hp":63.,"ammo":[17,83],"battery":22.})
		var member: Dictionary = room.teammates[4]
		check(nearby(member.body.position,live.position),"Field and Wards admissions prioritize a living teammate over the checkpoint")
		check(member.hp==63. and member.ammo==[17,83] and member.battery==22.,"Reconnect inventory survives the new spawn selection")
		room.queue_free()
		await process_frame
	var host := TestHost.new()
	fixture.add_child(host)
	host.set_process(false)
	host.set_physics_process(false)
	host.level = SpawnLevel.new()
	host.add_child(host.level)
	host.player = CharacterBody3D.new()
	host.add_child(host.player)
	host.player.position = Vector3(15,.08,20)
	host.health = 100.
	host.add_member(2)
	check(nearby(host.teammates[2].body.position,host.player.position),"Hosted Field places a guest next to its living host")
	host.health = 0.
	var survivor: CharacterBody3D = host.teammates[2].body
	survivor.position = Vector3(20,4.08,0)
	host.add_member(3)
	check(nearby(host.teammates[3].body.position,survivor.position),"A downed host does not prevent joining beside a living guest")
	host.queue_free()
	await process_frame
