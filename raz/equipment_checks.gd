extends SceneTree
var failures := 0
func check(result:bool,label:String):
	if result: print("PASS ",label)
	else:
		failures += 1
		push_error(label)
func _initialize(): call_deferred("test")
func frames(n:int):
	for i in n: await physics_frame
func test():
	change_scene_to_file("res://main.tscn")
	await scene_changed
	current_scene.menu_ui.choose_map(2)
	current_scene.menu_ui.activate("play")
	await scene_changed
	var g = current_scene
	await frames(5)
	var enemy = g.spawn_unit("police",Vector3(0,.1,-4))
	await frames(3)
	check(g.player.position.distance_to(Vector3.ZERO)<.2,"spawning a hunter does not launch player")
	g.pitch = -.15
	g.camera.rotation.x = g.pitch
	g.weapon = 0
	g.shoot()
	check(enemy.hp<enemy.max_hp and g.ammo[0]==39,"shotgun hit")
	g.spawn_pickup(g.player.position+Vector3.UP*.45,"flamethrower")
	await frames(45)
	check(g.ammo.size()==3 and g.weapon==2,"flamethrower pickup")
	var old_hp:float = enemy.hp
	g.shoot()
	check(enemy.hp<old_hp and enemy.burn_left>0,"flame damage and ignite")
	g.execute_ability()
	g.throw_grenade()
	g.pause_run()
	var now:float = g.elapsed
	var rest:float = g.rest
	await frames(15)
	check(g.elapsed==now and g.rest==rest,"pause stops gameplay")
	g.pause_run()
	await frames(80)
	check(g.elapsed>now and g.grenade_cd>0,"resume and grenade")
	g.hurt(1000)
	await frames(3)
	check(g.state=="dead","solo death")
	g.ui_action("restart")
	await frames(5)
	check(g.state=="run" and g.ammo.size()==2 and g.health==100 and g.wave==0,"solo retry")
	g.ui_action("level_select")
	await scene_changed
	check(current_scene.scene_file_path=="res://main.tscn" and current_scene.selected_level==2,"return to Blackward with RAZ selected")
	current_scene.menu_ui.choose_map(2)
	current_scene.menu_ui.activate("play")
	await scene_changed
	await frames(5)
	check(current_scene.state=="run" and current_scene.joined,"second launch")
	current_scene.queue_free()
	await frames(8)
	quit(failures)
