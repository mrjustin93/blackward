extends SceneTree
## Godot 4.7.2 --headless --fixed-fps 60 --script res://raz/world_checks.gd
## Exercise the integrated district using Field's capsule and movement speed.
const PROBES := [
	[Vector3(71,.1,-79),Vector3.FORWARD,423,Vector3(71,0,-148)],
	[Vector3(72,.1,-95),Vector3.BACK,120,Vector3(72,0,-75.4)],
	[Vector3(-71,.1,0),Vector3.LEFT,56,Vector3(-80.1,-.59,0)],
	[Vector3(-79,-.62,0),Vector3.RIGHT,56,Vector3(-70.1,0,0)],
	[Vector3(30,.1,36),Vector3.RIGHT,62,Vector3(40,0,36)],
	[Vector3(-79,-.62,86),Vector3.BACK,55,Vector3(-79,0,94.85)],
	[Vector3(-79,-.62,-86),Vector3.FORWARD,55,Vector3(-79,-.65,-89.63)],
	[Vector3(73,.1,-95),Vector3.RIGHT,130,Vector3(94.23,0,-95)],
	[Vector3(89,.1,0),Vector3.RIGHT,200,Vector3(91.25,0,0)],
	[Vector3(0,.1,-81),Vector3.FORWARD,146,Vector3(0,0,-102.68)],
	[Vector3(72,.1,11),Vector3.RIGHT,96,Vector3(79,0,11)],
	[Vector3(88,.1,83),Vector3.BACK,100,Vector3(88,0,99.3)],
]
var player := CharacterBody3D.new()
var step := 0
var probe := 0
var failed := 0

func _initialize() -> void:
	root.add_child(preload("res://raz/world.gd").new())
	root.add_child(preload("res://raz/forest.gd").new())
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = .32
	s.height = 1.8
	c.shape = s
	c.position.y = .9
	player.add_child(c)
	root.add_child(player)

func _physics_process(dt: float) -> bool:
	if probe == PROBES.size(): return false
	var test: Array = PROBES[probe]
	if step == 0:
		player.position = test[0]
		player.velocity = Vector3.ZERO
	var motion: Vector3 = test[1]*9.8
	motion.y = player.velocity.y-24*dt
	player.velocity = motion
	player.move_and_slide()
	step += 1
	if step == test[2]:
		if player.position.distance_to(test[3])>.42:
			push_error("Travel from %s ended at %s. Expected %s." % [test[0],player.position,test[3]])
			failed += 1
		probe += 1
		step = 0
		if probe == PROBES.size():
			print("District travel: %d/%d passed" % [probe-failed,probe])
			quit(int(failed>0))
	return false
