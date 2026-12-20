extends RefCounted
## One clearance map per arena. Only the physical geometry blocks a hunter.
## A direct pursuit never calls A*, and routes are kept as long as the goal
## remains nearby. The ghost deliberately ignores this map.

const BOUNDS := Rect2i(-83,-161,235,373)
var grid := AStarGrid2D.new()

func _init(world: Node) -> void:
	grid.region = BOUNDS
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for body: Node in world.find_children("*","StaticBody3D",true,false):
		if (body.collision_layer & 1) == 0: continue
		for owner_id: int in body.get_shape_owners():
			if body.is_shape_owner_disabled(owner_id): continue
			var pose: Transform3D = body.global_transform*body.shape_owner_get_transform(owner_id)
			for i in body.shape_owner_get_shape_count(owner_id):
				mark(pose,body.shape_owner_get_shape(owner_id,i))

func mark(pose: Transform3D, shape: Shape3D) -> void:
	var half: Vector3
	var radial := false
	if shape is BoxShape3D:
		half = shape.size*.5
	elif shape is CylinderShape3D or shape is CapsuleShape3D:
		half = Vector3(shape.radius,shape.height*.5,shape.radius)
		radial = true
	elif shape is SphereShape3D:
		half = Vector3.ONE*shape.radius
		radial = true
	else:
		return
	var bounds := pose*AABB(-half,half*2.)
	# Asphalt, curbs, sloped ditch banks and overhead signs are traversable.
	if bounds.end.y <= .18 or bounds.position.y >= 1.95: return
	var margin := .53
	var lo := Vector2i(floori(bounds.position.x-margin),floori(bounds.position.z-margin))
	var hi := Vector2i(ceili(bounds.end.x+margin),ceili(bounds.end.z+margin))
	var inv := pose.affine_inverse()
	for x in range(maxi(BOUNDS.position.x,lo.x),mini(BOUNDS.end.x,hi.x+1)):
		for z in range(maxi(BOUNDS.position.y,lo.y),mini(BOUNDS.end.y,hi.y+1)):
			var p := inv * Vector3(x,pose.origin.y,z)
			if radial:
				if Vector2(p.x,p.z).length() > half.x+margin: continue
			elif absf(p.x)>half.x+margin or absf(p.z)>half.z+margin:
				continue
			grid.set_point_solid(Vector2i(x,z))

func nearest(p: Vector3) -> Vector2i:
	var at := Vector2i(roundi(p.x),roundi(p.z))
	if BOUNDS.has_point(at) and not grid.is_point_solid(at): return at
	var best := at
	var distance := INF
	for r in range(1,7):
		for x in range(at.x-r,at.x+r+1):
			for z in range(at.y-r,at.y+r+1):
				if abs(x-at.x)<r and abs(z-at.y)<r: continue
				var cell := Vector2i(x,z)
				if not BOUNDS.has_point(cell) or grid.is_point_solid(cell): continue
				var d := Vector2(x-p.x,z-p.z).length_squared()
				if d < distance:
					distance = d
					best = cell
		if distance < INF: break
	return best

func path(start: Vector3, end: Vector3) -> PackedVector2Array:
	var a := nearest(start)
	var b := nearest(end)
	if not BOUNDS.has_point(a) or not BOUNDS.has_point(b): return PackedVector2Array()
	if grid.is_point_solid(a) or grid.is_point_solid(b): return PackedVector2Array()
	# Split long trips at the RAZ wall. Searching the entire cul-de-sac for
	# every hunter in a wave causes an avoidable frame hitch.
	if (a.x<80) != (b.x<80) and absi(a.y)<91 and absi(b.y)<91:
		var north := Vector2i(80,-92)
		var south := Vector2i(80,92)
		var via := north if a.distance_to(north)+north.distance_to(b)<a.distance_to(south)+south.distance_to(b) else south
		if not grid.is_point_solid(via):
			var front := grid.get_point_path(a,via)
			var back := grid.get_point_path(via,b)
			if not front.is_empty() and not back.is_empty():
				front.append_array(back)
				return front
	return grid.get_point_path(a,b)
