extends RigidBody3D

var game: Node3D
var kind := 0
var fuse := 1.1
var age := 0.0
var saved_velocity := Vector3.ZERO
var saved_spin := Vector3.ZERO

func _ready() -> void:
	mass = 0.35
	gravity_scale = 1.6
	linear_damp = 0.15
	angular_damp = 0.6
	continuous_cd = true
	collision_layer = 8
	collision_mask = 3
	var physics := PhysicsMaterial.new()
	physics.bounce = 0.45
	physics.friction = 0.7
	physics_material_override = physics
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	col.shape = shape
	add_child(col)
	game.sphere(self,Vector3.ZERO,Vector3(0.23,0.26,0.23),game.materials.gunmetal)
	game.cylinder(self,Vector3(0,0.10,0),0.065,0.09,game.materials.metal)
	var material: Material = [game.materials.amber,game.materials.cyan,game.materials.red][kind]
	for y in [-0.065,0.035]: game.cylinder(self,Vector3(0,y,0),0.121,0.025,material)
	game.box(self,Vector3(0.06,0.17,0),Vector3(0.17,0.025,0.045),game.materials.metal)
	fuse = [1.1,0.8,1.0][kind]

func _physics_process(dt: float) -> void:
	if game.state != "run":
		if not freeze:
			saved_velocity = linear_velocity
			saved_spin = angular_velocity
			freeze = true
		return
	if freeze:
		freeze = false
		linear_velocity = saved_velocity
		angular_velocity = saved_spin
	age += dt
	if age >= fuse:
		game.detonate_grenade(global_position,kind)
		queue_free()
