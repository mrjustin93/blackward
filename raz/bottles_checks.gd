# SPDX-License-Identifier: CC0-1.0
extends SceneTree
var actors := []
var teammates := {}
var player := CharacterBody3D.new()
var health := 100.
var crouched := false
var state := "run"
var hits := 0
func play_sound(_key,_level,_rate):
	hits += 1
class Target extends CharacterBody3D:
	var hp := 200.
	func damage(dmg):
		hp -= dmg

func _initialize():
	call_deferred("run")
func run():
	root.add_child(preload("res://raz/world.gd").new())
	root.add_child(preload("res://raz/forest.gd").new())
	root.add_child(player)
	var system := preload("res://raz/bottles.gd").new()
	root.add_child(system)
	system.setup(self)
	system.rng.seed = 5741
	var remote := preload("res://raz/bottles.gd").new()
	root.add_child(remote)
	remote.setup(self)
	await physics_frame
	await physics_frame
	system.tick(.016)
	var liquor := 0
	for item in system.objects.values():
		if item.kind==system.LIQUOR: liquor += 1
	print("spawned ",system.objects.size()," bottles, liquor ",liquor)
	assert(liquor==4)
	assert(system.objects.size()==32)
	remote.sync(system.snapshot())
	assert(remote.visuals.size()==32)
	for kind in [0,1]:
		for item in system.objects.values():
			if item.kind == kind:
				player.position = item.p
				system.tick(.016)
				break
	assert(hits==2)
	# The offline test viewport has peer ID 1. Emulate that guest's stock.
	teammates[1] = {"body":player,"hp":health,"low":false}
	remote.sync(system.snapshot())
	assert(remote.status(player)==system.status(player))
	teammates.clear()
	var victim := Target.new()
	root.add_child(victim)
	victim.collision_layer = 2
	var vc := CollisionShape3D.new()
	vc.shape = BoxShape3D.new()
	vc.shape.size = Vector3(2,2.6,1.)
	vc.position.y = 1.3
	victim.add_child(vc)
	victim.position = Vector3(0,0,-5)
	actors.append(victim)
	player.position = Vector3.ZERO
	await physics_frame
	await physics_frame
	for i in [false,true]:
		system.use_item(player,Basis.IDENTITY,i)
		for j in 70:
			system.tick(.016)
			if j%5==0: remote.sync(system.snapshot())
		assert(system.bags[player].count[int(i)]==0)
		if not i: assert(victim.hp==145.)
		else: assert(victim.hp<90.)
	for j in 410: system.tick(.016)
	remote.sync(system.snapshot())
	assert(system.objects.size()==30)
	assert(remote.visuals.size()==30)
	system.setup(self)
	assert(system.objects.is_empty())
	for node in root.get_children(): node.queue_free()
	# Let the real-time audio mixer finish the four simulated glass impacts.
	for i in 32:
		await process_frame
		OS.delay_msec(10)
	print("RAZ BOTTLES PASS  /  scatter, pickup, peer inventory, glass, fire, cleanup and round reset")
	quit()
