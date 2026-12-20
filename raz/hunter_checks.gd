extends SceneTree
## Run with Godot 4.7.2 --headless -s res://raz/hunter_checks.gd.

class Arena extends Node3D:
	var actors: Array = []
	var player := CharacterBody3D.new()
	var health := 100.
	var teammates := {}
	var shock := 0.
	var fear := 0.

	func afflict(_body,seconds:float,taze:bool):
		if taze: shock = seconds
		else: fear = seconds

	func combat_target(_at): return player
	func hurt_target(_body,amount): health -= amount
	func slain(actor):
		actors.erase(actor)
		actor.queue_free()

	func add(kind: String, at: Vector3):
		var unit = preload("res://raz/hunter.gd").new()
		add_child(unit)
		unit.position = at
		unit.setup(self,kind)
		actors.append(unit)
		return unit

	func wall(pos: Vector3, size: Vector3):
		var body := StaticBody3D.new()
		add_child(body)
		body.position = pos
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
		body.add_child(shape)
		return body

var scene := Arena.new()
var failed := false

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	if not ok:
		push_error(description)
		failed = true

func run():
	root.add_child(scene)
	scene.add_child(scene.player)
	scene.wall(Vector3(0,-.5,0),Vector3(300,1,440))
	scene.wall(Vector3(0,2,-20),Vector3(15,4,.3))
	await physics_frame
	await physics_frame
	var cop = scene.add("police",Vector3(0,0,2))
	for i in 39: cop.tick(1./60.)
	check(scene.shock>0. and scene.health==100.,"Stun must not deal damage")
	for i in 120: cop.tick(1./60.)
	check(scene.health<100.,"Police must follow up with a melee attack")
	cop.set_scope_highlight(1,true)
	cop.set_scope_highlight(1,false)
	cop.damage(9999.)
	var brute = scene.add("brute",Vector3(0,0,10))
	brute.elite()
	brute.age = 13.1
	brute.tick(.1)
	check(brute.transforming and brute.change>0.,"Missing transformation phase")
	brute.age = 15.5
	brute.tick(.1)
	check(brute.kind=="wolf" and brute.max_hp==1360.,"Boss lost transformation bonus")
	brute.damage(200.)
	var meal = scene.add("drunk",Vector3(0,0,8.9))
	brute.scan = 0.
	for i in 49: brute.tick(1./60.)
	check(meal.dead and brute.hp==brute.max_hp and brute.boost>7.95,"Feed must heal and confer an eight-second boost")
	var remote = scene.add("brute",Vector3.ZERO)
	remote.sync(brute.snapshot())
	check(remote.kind=="wolf" and remote.boost==brute.boost and remote.boss,"Wolf snapshot mismatch")
	remote.sync(brute.snapshot())
	remote.damage(9999.)
	brute.stun_time = 10.
	for i in 481: brute.tick(1./60.)
	check(brute.boost==0.,"Wolf damage boost did not expire")
	brute.damage(9999.)
	var spirit = scene.add("ghost",Vector3(0,0,118))
	spirit.damage(9999.)
	check(not spirit.dead,"Ghost was killed")
	scene.player.position = Vector3(0,0,117)
	spirit.tick(.02)
	check(spirit.haunted==scene.player and scene.fear>0.,"Ghost did not acquire and drain")
	scene.player.position.z = 109.
	spirit.tick(.02)
	check(not spirit.haunted,"Ghost tracked outside its territory")
	var runner = scene.add("meth",Vector3(0,0,-14))
	scene.player.position = Vector3(0,0,-26)
	var passed := false
	var fastest := 0.
	for i in 600:
		await physics_frame
		runner.tick(1./60.)
		fastest = maxf(fastest,runner.speed)
		if runner.position.distance_to(scene.player.position)<2.:
			passed = true
			break
	check(passed and fastest>12.,"Fast runner failed to navigate around a wall")
	if not failed: print("RAZ HUNTERS PASS: stun, baton, morph, feed, eight-second buff, guest pose, immortal territorial ghost, burst and detour")
	scene.queue_free()
	await process_frame
	quit(1 if failed else 0)
