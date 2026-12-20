extends SceneTree
## Exercise the real map renderer with live shared-room/host roster shapes.
const Map := preload("res://hud_map.gd")
const Shared := preload("res://shared_room.gd")
const Friends := preload("res://friends_field.gd")
const Solo := preload("res://game.gd")
var failures := 0

class MapLevel:
	extends Node3D
	var powered := false
	var relay := {"anchor":Vector3(0,0,160)}
	var cells := {}
	var blocked := {}
	var rooms := []
	func _init() -> void:
		for z in range(-9,10):
			for x in range(-7,8): cells[Vector2i(x,z)] = true
		for i in 10: rooms.append({"center":Vector2i(0,i-5),"trigger":Vector3(0,0,-18)})
	func cell_to_world(cell: Vector2i) -> Vector3:
		return Vector3(cell.x*Map.CELL,0,cell.y*Map.CELL)

class MapCanvas:
	extends Control
	var field: Node3D
	var wards: Node3D
	var visible_strings: Array[String] = []
	func _draw() -> void:
		visible_strings.clear()
		draw_rect(Rect2(Vector2.ZERO,size),Color("0a1115"))
		Map.text(self,Vector2(24,28),"THE FIELD / BOTH TEAMMATES SPAWN 1.2 M BESIDE YOU",18)
		Map.draw_to(self,field,Rect2(24,48,696,390),true,true)
		Map.draw_to(self,field,Rect2(800,160,106,106),true,false)
		Map.text(self,Vector2(760,292),"MINIMAP / adjacent teammates",14)
		Map.text(self,Vector2(24,478),"THE WARDS / BLUE TEAMMATE, RED DOWNED TEAMMATE",18)
		Map.draw_to(self,wards,Rect2(24,498,696,390),false,true)
		Map.draw_to(self,wards,Rect2(800,610,106,106),false,false)
		Map.text(self,Vector2(760,742),"MINIMAP / player-centered",14)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func prepare(game: Node3D,field: bool) -> void:
	# Keep gameplay nodes out of the tree, so no network connections or world
	# simulation start. The renderer uses the actual gameplay script properties.
	game.field_mode = field
	game.player = CharacterBody3D.new()
	game.add_child(game.player)
	game.level = MapLevel.new()
	game.add_child(game.level)
	game.current_ward = 0
	game.joined = true
	game.add_child(game.network_label)

func add_remote(game: Node3D,id: int,position: Vector3,hp: float=100.) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = position
	game.add_child(body)
	game.avatars[id] = body
	game.remote_people[id] = [position,0.,hp]
	return body

func run() -> void:
	root.size = Vector2i(1100,920)
	var field := Shared.new()
	prepare(field,true)
	field.player.position = Vector3(0,0,110)
	var distant := add_remote(field,30,Vector3(0,0,-10))
	var nearby := add_remote(field,20,Vector3(2,0,109))
	var rows := Map.teammates(field)
	check(rows.size()==2,"Shared room map includes both other players")
	check(rows[0].id==20 and rows[0].number==1 and rows[1].number==2,"Map numbers match the HUD's sorted teammate roster")
	nearby.position.x += 3
	check(Map.teammates(field)[0].position==Vector2(5,109),"Map follows the live avatar between snapshots")
	field.joined = false
	check(Map.teammates(field).is_empty(),"Disconnected sessions have no phantom markers")
	field.joined = true
	distant.queue_free()
	check(Map.teammates(field).size()==1,"Queued departure disappears before its last snapshot is removed")
	await process_frame
	check(Map.teammates(field).size()==1,"Freed avatars cannot retain a marker")
	field.remote_people.erase(30)
	field.avatars.erase(30)
	add_remote(field,30,Vector3(-1.2,0,110))
	nearby.position = Vector3(1.2,0,110)
	var wards := Friends.new()
	prepare(wards,false)
	wards.hosting = true
	for row in [[12,Vector3(3,0,-2),100.],[22,Vector3(-20,0,32),0.]]:
		var body := CharacterBody3D.new()
		body.position = row[1]
		wards.add_child(body)
		wards.teammates[row[0]] = {"body":body,"hp":row[2]}
	check(Map.teammates(wards).size()==2,"Host sees both guests on its map")
	check(Map.teammates(wards)[1].hp==0.,"Downed teammates remain locatable")
	var solo := Solo.new()
	check(Map.teammates(solo).is_empty(),"Solo maps do not invent team markers")
	solo.free()
	var area := Rect2(10,20,100,80)
	for point in [Vector2(60,60),Vector2(-400,60),Vector2(600,600),Vector2(60,-400)]:
		var edge := Map.edge_position(point,area)
		check(area.grow(-6).has_point(edge),"Offscreen teammates stay visible inside the map")
		check(absf((point-area.get_center()).cross(edge-area.get_center()))<.001,"Edge markers preserve the teammate direction")
	check(Map.edge_position(Vector2(60,60),area)==Vector2(60,60),"Onscreen positions are not displaced")
	var mini := Rect2(0,0,106,106).grow(-7)
	var local_marker := mini.get_center()
	var occupied := [local_marker]
	for offset in [1.2,-1.2]:
		var true_point := local_marker+Vector2(offset,0)*(mini.size.x/48.)
		var marker := Map.separate_marker(true_point,mini,occupied,11.)
		check(marker.distance_to(local_marker)>=15.,"Adjacent guest marker is readable beside YOU")
		for previous: Vector2 in occupied: check(marker.distance_to(previous)>=15.,"Both adjacent guests have distinct markers")
		check(mini.grow(-10).has_point(marker),"Separated markers remain inside the minimap")
		occupied.append(marker)
	var guest := Friends.new()
	prepare(guest,true)
	guest.hosting = false
	add_remote(guest,1,Vector3(11,0,12))
	check(Map.teammates(guest)[0].position==Vector2(11,12),"Guests see the host from their own viewpoint")
	guest.free()
	var canvas := MapCanvas.new()
	canvas.size = root.size
	canvas.field = field
	canvas.wards = wards
	root.add_child(canvas)
	for frame in 4: await process_frame
	check("BLUE / TEAM" in "\n".join(canvas.visible_strings),"Full map explains the teammate marker color")
	var capture_dir := OS.get_environment("BLACKWARD_MAP_CAPTURE_DIR")
	if not capture_dir.is_empty() and DisplayServer.get_name()!="headless":
		DirAccess.make_dir_recursive_absolute(capture_dir)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture_dir+"/teammate-maps.png")==OK,"Save map capture")
	canvas.queue_free()
	field.free()
	wards.free()
	await process_frame
	if failures==0: print("MAP TEAMMATE PASS: shared/host/guest positions, live movement, downed/departed players, solo exclusion, map/minimap rendering, and offscreen directions.")
	quit(int(failures>0))
