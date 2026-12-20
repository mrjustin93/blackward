extends RefCounted
## Server-owned nearby spawn selection, shared by dedicated rooms and Field hosts.
const CLEARANCE := .08
const RADIUS := .33
const HEIGHT := 1.8
const DIRECTIONS := [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD,Vector3(1,0,1),Vector3(-1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]

static func find_spot(game: Node3D,anchors: Array[Vector3],fallback: Vector3,occupied: Array[Vector3],excluded: Array[RID] = []) -> Vector3:
	# A fresh round builds and admits players in the same call. Publish newly
	# placed collision transforms before asking physics for floor/clearance.
	for body: CollisionObject3D in game.find_children("*","CollisionObject3D",true,false):
		body.force_update_transform()
		for shape: CollisionShape3D in body.find_children("*","CollisionShape3D",true,false):
			shape.force_update_transform()
	var space := game.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	for anchor: Vector3 in anchors:
		var found := search(space,capsule,anchor,occupied,excluded,true)
		if not found.is_empty(): return found.position
	var found := search(space,capsule,fallback,occupied,excluded,false)
	if not found.is_empty(): return found.position
	# If no nearby location is usable, retain the server-owned checkpoint/start.
	return fallback

static func search(space: PhysicsDirectSpaceState3D,capsule: CapsuleShape3D,anchor: Vector3,occupied: Array[Vector3],excluded: Array[RID],beside: bool) -> Dictionary:
	var offsets: Array[Vector3] = []
	if not beside: offsets.append(Vector3.ZERO)
	for distance: float in [1.2,2.,3.]:
		for direction: Vector3 in DIRECTIONS: offsets.append(direction.normalized()*distance)
	for offset: Vector3 in offsets:
		var floor := supported_floor(space,anchor+offset,excluded)
		if floor.is_empty(): continue
		var spot: Vector3 = floor.position+Vector3.UP*CLEARANCE
		var taken := false
		for person: Vector3 in occupied:
			if absf(person.y-spot.y)<HEIGHT and Vector2(person.x-spot.x,person.z-spot.z).length_squared()<.81:
				taken = true
				break
		if taken: continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = spot+Vector3.UP*(HEIGHT*.5)
		query.collision_mask = 7
		query.exclude = excluded
		if not space.intersect_shape(query,1).is_empty(): continue
		if beside and not clear_route(space,anchor,spot,excluded): continue
		return {"position":spot}
	return {}

static func supported_floor(space: PhysicsDirectSpaceState3D,at: Vector3,excluded: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.65,at-Vector3.UP*3.,1,excluded)
	var floor := space.intersect_ray(query)
	if floor.is_empty() or floor.normal.y<.7: return {}
	# Do not place a capsule with its centre on solid ground but its feet hanging
	# off a ledge, or bridge a gap by choosing an offset on the far side.
	for offset: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		var foot: Vector3 = floor.position+offset*(RADIUS*.8)
		query.from = foot+Vector3.UP*.4
		query.to = foot-Vector3.UP*.4
		var support := space.intersect_ray(query)
		if support.is_empty() or support.normal.y<.7: return {}
	return floor

static func clear_route(space: PhysicsDirectSpaceState3D,anchor: Vector3,spot: Vector3,excluded: Array[RID]) -> bool:
	# Sweep the torso to avoid spawning across a wall/closed door. Raising the
	# sweep above the feet lets nearby sloped ground and low steps remain valid.
	var torso := CapsuleShape3D.new()
	torso.radius = RADIUS
	torso.height = 1.2
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = torso
	query.collision_mask = 1
	query.exclude = excluded
	query.transform.origin = anchor+Vector3.UP*1.05
	query.motion = spot-anchor
	if not space.intersect_shape(query,1).is_empty(): return false
	var travel := space.cast_motion(query)
	if travel.size()<2 or travel[0]<.999: return false
	# A clear torso path alone can cross a hole. Require floor along the short
	# route too; an airborne teammate may still join on the ground below them.
	for weight: float in [.25,.5,.75]:
		if supported_floor(space,anchor.lerp(spot,weight),excluded).is_empty(): return false
	return true
