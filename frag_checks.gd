extends SceneTree
## Tests runtime lifecycle and real ground projection; damage/fuse checks remain in mechanics_checks.gd.
const Frag = preload("res://frag_visual.gd")

class Fixture extends Node3D:
	var world := Node3D.new()
	var field_mode := false
	var state := "run"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game := Fixture.new()
	root.add_child(game)
	game.add_child(game.world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6,0.2,6)
	collision.shape = shape
	floor_body.add_child(collision)
	game.world.add_child(floor_body)
	floor_body.position.y = -0.1
	await physics_frame
	await physics_frame
	var floor_blast = Frag.spawn(game,Vector3(0,0.18,0))
	assert(is_instance_valid(floor_blast.ground_mark),"A nearby flat floor must support the temporary mark")
	assert(absf(floor_blast.ground_mark.global_position.y-0.012)<0.02,"Mark must sit on actual ground, not explosion height")
	var air_blast = Frag.spawn(game,Vector3(0,2.2,0))
	assert(not is_instance_valid(air_blast.ground_mark),"Airbursts must not leave floating marks")
	var edge_blast = Frag.spawn(game,Vector3(2.95,0.18,0))
	assert(not is_instance_valid(edge_blast.ground_mark),"A patch must not hang over a floor edge")
	print("FRAG SURFACE PASS: grounded, airborne and unsupported edge cases.")
	game.state = "pause"
	var paused_age: float = floor_blast.age
	await create_timer(0.12).timeout
	assert(floor_blast.age == paused_age,"Effect timing must freeze with pause")
	for emitter in floor_blast.emitters:
		assert(emitter.speed_scale == 0.0,"Particles must freeze with pause")
	game.state = "run"
	await create_timer(Frag.LIGHT_LIFETIME+0.05).timeout
	assert(floor_blast.age > paused_age,"Effect must resume after unpause")
	assert(not is_instance_valid(floor_blast.flash) and not is_instance_valid(floor_blast.flash_light),"Flash and its light must clear promptly")
	print("FRAG PAUSE PASS: particles and fade timing freeze, resume and clear flash.")
	for i in Frag.MAX_ACTIVE+4:
		Frag.spawn(game,Vector3(0,0.18,0))
	var count := 0
	for effect in get_nodes_in_group(Frag.GROUP):
		if not effect.is_queued_for_deletion(): count += 1
	assert(count <= Frag.MAX_ACTIVE,"Overlapping explosions must stay bounded")
	await create_timer(Frag.MARK_LIFETIME+0.2).timeout
	assert(get_nodes_in_group(Frag.GROUP).is_empty(),"No dust, lights or marks may leak after lifetime")
	print("FRAG CLEANUP PASS: overlapping effects are bounded and expire completely.")
	game.field_mode = true
	var field_blast = Frag.spawn(game,Vector3(0,0.18,0))
	assert(field_blast.has_node("Grass"),"Grounded Field blast should scatter a few grass fragments")
	game.queue_free()
	await process_frame
	await process_frame
	assert(get_nodes_in_group(Frag.GROUP).is_empty(),"Scene reset must remove active transient effects")
	print("ALL FRAG VISUAL CHECKS PASSED.")
	quit()
