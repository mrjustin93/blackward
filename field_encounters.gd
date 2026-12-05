extends Node3D
## Authored Field encounters. Runs only from the authoritative mission tick.
const META := "field_encounter"
const TREE_RADIUS := 6.0
const TREE_RUSH_SPEED := 5.6
const TREE_RUSH_TIME := 1.1
const WALK_SPEED := 3.8
const TREE_OUTBOUND := {1:Vector3(-15,0,4),2:Vector3(0,0,-8)}
const SOUTH_POCKETS := {125:[0,Vector3(-29.5,0,112)],76:[1,Vector3(-34,0,64)]}
var field: Node3D
var game: Node3D
var edge_rushes := {}
var church_started := false
var exit_started := false
var inside_seen := false
var settled := false
# Clockwise walking circuit: porch, east wall, rear, west wall, back to porch.
const PORCH := Vector2(0,9)
const CIRCUIT := [PORCH,Vector2(6.3,9),Vector2(6.3,-8),Vector2(-6.3,-8),Vector2(-6.3,9)]
# Expanded by a walking capsule's radius. The porch posts sit outside the walls.
const WALLS := Rect2(-5.03,-6.49,10.06,12.98)
const POST_WEST := Rect2(-1.91,7.04,.86,.86)
const POST_EAST := Rect2(1.05,7.04,.86,.86)
var circuit_distances := PackedFloat32Array([0.])
var perimeter := 0.

func setup(owner_field: Node3D) -> void:
	field = owner_field
	game = field.game
	for i in range(1,CIRCUIT.size()):
		perimeter += CIRCUIT[i-1].distance_to(CIRCUIT[i])
		circuit_distances.append(perimeter)
	perimeter += CIRCUIT.back().distance_to(PORCH)

func ground_at(point: Vector3) -> Vector3:
	point.y = field.ground.elevation(point)+.18
	return point

func assign(enemy: CharacterBody3D,role: String,extra := {}) -> void:
	var data := {"role":role,"delay":0.0,"rush":0.0,"route":0}
	data.merge(extra,true)
	enemy.set_meta(META,data)
	enemy.active = false

func prepare_outbound(first: int) -> void:
	for index: int in TREE_OUTBOUND:
		var enemy: CharacterBody3D = game.enemies[first+index]
		enemy.position = ground_at(TREE_OUTBOUND[index])
		assign(enemy,"tree",{"settle":true})

	# Single sentries alternate with pairs along the playable forest boundary.
	for side: int in [-1,1]:
		for pocket in 19:
			var z := -37.+pocket*12.8+side*1.4+1.2*sin(pocket*1.9+side)
			var lead_kind := (pocket+int(side>0))%2
			place_tree_sentry(side,z,lead_kind)
			if pocket%3==1:
				place_tree_sentry(side,z+4.2,1-lead_kind)

func place_tree_sentry(side: int,z: float,kind: int) -> void:
	var edge := preload("res://night_woods.gd").side_edge(z)
	var site := ground_at(Vector3(side*(edge+1.1+kind*.6),0,z))
	game.spawn_enemy(0,site,kind)
	var enemy: CharacterBody3D = game.enemies.back()
	assign(enemy,"tree",{"settle":true})
	if kind==1: field.crawlers.append(enemy)

func tree_speed(kind: int,rushing: bool) -> float:
	if kind==1: return 7.5 if rushing else 6.5
	return TREE_RUSH_SPEED if rushing else WALK_SPEED

func prepare_south(band: int,first: int) -> void:
	if not SOUTH_POCKETS.has(band): return
	var plan: Array = SOUTH_POCKETS[band]
	var enemy: CharacterBody3D = game.enemies[first+int(plan[0])]
	enemy.position = safe_site(plan[1])
	assign(enemy,"tree")

func safe_site(point: Vector3) -> Vector3:
	var shape := CapsuleShape3D.new()
	shape.radius = .36
	shape.height = 1.9
	for offset: Vector2 in [Vector2.ZERO,Vector2(1,0),Vector2(-1,0),Vector2(0,1),Vector2(0,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1)]:
		var candidate := ground_at(point+Vector3(offset.x,0,offset.y))
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = 1
		query.transform.origin = candidate+Vector3.UP*1.03
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return candidate
	return ground_at(point)

func managed(enemy: CharacterBody3D) -> bool:
	return enemy.has_meta(META)

func inside(point: Vector3) -> bool:
	var local: Vector3 = point-field.CHAPEL_ORIGIN
	return absf(local.x)<4.4 and local.z> -5.9 and local.z<5.9

func on_power() -> void:
	if church_started: return
	church_started = true
	inside_seen = inside(field.actor.position)
	# All five are placed once, behind the chapel walls / outside the doorway.
	# Delayed entry uses real actors and the aisle, never an interior teleport.
	for i in 3:
		var point: Vector3 = field.CHAPEL_ORIGIN+Vector3([-.55,.55,0.][i],0,10.1+i*1.4)
		game.spawn_enemy(0,safe_site(point),0)
		assign(game.enemies.back(),"entry",{"delay":.7+i*.85})
	for side in [-1,1]:
		game.spawn_enemy(0,safe_site(field.CHAPEL_ORIGIN+Vector3(side*6.3,0,-4.5)),0)
		assign(game.enemies.back(),"flank",{"side":side})

func on_exit() -> void:
	if exit_started or not church_started: return
	exit_started = true
	for enemy in game.enemies:
		if enemy.dead or not managed(enemy): continue
		var data: Dictionary = enemy.get_meta(META)
		if data.role=="flank":
			enemy.active = true
			field.sound.disturb(enemy.position)

func check_treeline(point: Vector3) -> void:
	var side := "east" if point.x>0 else "west"
	if edge_rushes.has(side): return
	var edge := preload("res://night_woods.gd").side_edge(point.z)
	if absf(point.x)<edge-4.0: return
	edge_rushes[side] = true
	var origin := Vector3(signf(point.x)*(maxf(edge,absf(point.x))+3.0),0,clampf(point.z-4.,-39.,198.))
	game.spawn_enemy(0,safe_site(origin),0)
	var enemy: CharacterBody3D = game.enemies.back()
	assign(enemy,"tree",{"rush":2.2})
	enemy.active = true
	enemy.speed = TREE_RUSH_SPEED
	field.sound.disturb(enemy.position)

func update(dt: float) -> void:
	field.advance_routes()
	check_treeline(field.actor.position)
	if inside(field.actor.position): inside_seen = true
	for enemy in game.enemies:
		if enemy.dead or not managed(enemy): continue
		var data: Dictionary = enemy.get_meta(META)
		if data.get("settle",false):
			enemy.position = safe_site(enemy.position)
			data.erase("settle")
		match data.role:
			"tree":
				var target: CharacterBody3D = game.combat_target(enemy.position)
				if not enemy.active and enemy.position.distance_squared_to(target.position)<TREE_RADIUS*TREE_RADIUS:
					var ray := PhysicsRayQueryParameters3D.create(enemy.position+Vector3.UP*(.5 if enemy.kind==1 else 1.),target.position+Vector3.UP,1)
					if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
						enemy.active = true
						data.rush = TREE_RUSH_TIME
						field.sound.disturb(enemy.position)
				if enemy.active:
					data.rush = maxf(0.,float(data.rush)-dt)
					enemy.speed = tree_speed(enemy.kind,data.rush>0)
			"entry":
				if not enemy.active:
					data.delay = maxf(0.,float(data.delay)-dt)
					if data.delay<=0: enemy.active = true
			"flank":
				if exit_started: enemy.active = true
	var local: Vector3 = field.actor.position-field.CHAPEL_ORIGIN
	if church_started and inside_seen and not exit_started and local.z>6.5 and absf(local.x)<3.0:
		on_exit()

func save_state() -> Dictionary:
	return {"edge_rushes":edge_rushes.duplicate(),"church":church_started,"exit":exit_started,"inside":inside_seen}

func restore_state(saved: Dictionary) -> void:
	edge_rushes = saved.get("edge_rushes",{}).duplicate()
	church_started = bool(saved.get("church",field.powered))
	exit_started = bool(saved.get("exit",field.powered))
	inside_seen = bool(saved.get("inside",field.powered))

func save_enemy(enemy: CharacterBody3D) -> Dictionary:
	return enemy.get_meta(META,{}).duplicate(true)

func restore_enemy(enemy: CharacterBody3D,saved: Dictionary) -> void:
	if saved.is_empty(): return
	enemy.set_meta(META,saved.duplicate(true))
	if saved.role=="tree": enemy.speed = tree_speed(enemy.kind,float(saved.get("rush",0.))>0)

# Clip a flat segment against the church footprint using native box intersection.
func crosses_box(a: Vector2,b: Vector2,box: Rect2) -> bool:
	var bounds := AABB(Vector3(box.position.x,-1,box.position.y),Vector3(box.size.x,2,box.size.y))
	return bounds.intersects_segment(Vector3(a.x,0,a.y),Vector3(b.x,0,b.y))!=null

func exterior_clear(a: Vector2,b: Vector2) -> bool:
	return not (crosses_box(a,b,WALLS) or crosses_box(a,b,POST_WEST) or crosses_box(a,b,POST_EAST))

func outside_walls(p: Vector2) -> Vector2:
	if not WALLS.has_point(p): return p
	var gap := WALLS.end-p.abs()
	if gap.x<gap.y: p.x = signf(p.x)*(WALLS.end.x+.01)
	else: p.y = signf(p.y)*(WALLS.end.y+.01)
	return p

func exterior_waypoint(start: Vector2,goal: Vector2) -> Vector2:
	var a := outside_walls(start)
	var b := outside_walls(goal)
	if exterior_clear(a,b): return goal
	# Join and leave the authored circuit wherever there is a straight approach.
	var exits := PackedFloat32Array()
	for corner: Vector2 in CIRCUIT:
		exits.append(corner.distance_to(b) if exterior_clear(corner,b) else INF)
	var best := INF
	var next := goal
	for i in CIRCUIT.size():
		var corner: Vector2 = CIRCUIT[i]
		var approach := a.distance_to(corner)
		if approach<.45 or not exterior_clear(a,corner): continue
		for j in CIRCUIT.size():
			var arc := absf(circuit_distances[i]-circuit_distances[j])
			var cost := approach+minf(arc,perimeter-arc)+exits[j]
			if cost<best:
				best = cost
				next = corner
	return next

func aisle_waypoint(a: Vector2,b: Vector2) -> Vector2:
	# Pew rows run across the nave. Move across a row gap, then along the aisle.
	if absf(a.y-b.y)<.28 or (absf(a.x)<.85 and absf(b.x)<.85): return b
	if absf(a.x)>.55: return Vector2(0,a.y)
	return Vector2(0,b.y)

func direction_to(a: Vector3,b: Vector3,enemy: CharacterBody3D):
	if enemy!=null and managed(enemy):
		var data: Dictionary = enemy.get_meta(META)
		if data.role=="flank" and int(data.route)<2:
			var points := [field.CHAPEL_ORIGIN+Vector3(int(data.side)*6.3,0,8.7),field.CHAPEL_ORIGIN+Vector3(int(data.side)*3.3,0,9.4)]
			var target: Vector3 = ground_at(points[int(data.route)])
			if Vector2(a.x-target.x,a.z-target.z).length()<.8:
				data.route = int(data.route)+1
				if int(data.route)>=2: return null
				target = ground_at(points[int(data.route)])
			var heading := target-a
			heading.y = 0
			return heading.normalized()
	if a.distance_squared_to(field.CHAPEL_ORIGIN)>30.*30.: return null
	var start := Vector2(a.x-field.CHAPEL_ORIGIN.x,a.z-field.CHAPEL_ORIGIN.z)
	var goal := Vector2(b.x-field.CHAPEL_ORIGIN.x,b.z-field.CHAPEL_ORIGIN.z)
	var from_nave := inside(a) or (absf(start.x)<.85 and start.y>5. and start.y<8.5)
	var to_nave := inside(b) or (absf(goal.x)<.85 and goal.y>5. and goal.y<8.5)
	var next: Vector2
	if from_nave:
		next = aisle_waypoint(start,goal if to_nave else PORCH)
	elif to_nave:
		if absf(start.x)<.75 and start.y>=8. and start.y<=10.:
			next = Vector2(0,5.)
		else:
			next = exterior_waypoint(start,PORCH)
	elif goal.length_squared()<18.*18. or not exterior_clear(start,goal):
		next = exterior_waypoint(start,goal)
	else:
		return null
	var flat := next-start
	return Vector3(flat.x,0,flat.y).normalized()
