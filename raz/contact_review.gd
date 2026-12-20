extends SceneTree
## Fixed combat line-up for consistent visual regression checks.
func _initialize(): call_deferred("show")
func capture_view(label:String):
	for i in 3: await RenderingServer.frame_post_draw
	var folder := OS.get_environment("RAZ_CAPTURES")
	if folder.is_empty(): folder = "user://raz-captures"
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join(label+".png"))
	print("Captured ",label)
func show():
	var menu = load("res://raz/launch.tscn").instantiate()
	root.add_child(menu)
	await capture_view("launch")
	menu.queue_free()
	await process_frame
	var run = load("res://raz/razzle.tscn").instantiate()
	root.add_child(run)
	for i in 4: await physics_frame
	run.start_wave()
	run.set_physics_process(false)
	var j := 0
	for kind in ["drunk","police","brute","meth"]:
		var actor = run.spawn_unit(kind,Vector3(-4+j*2.4,.02,-7-abs(j-2)))
		actor.rotation.y = PI
		actor.tick(.016)
		j += 1
	await capture_view("contact")
	run.pause_run()
	await capture_view("pause")
	run.pause_run()
	run.bottles.bags[run.player].count.y = 1
	run.camera.rotation.x = -.29
	run.interact(1,KEY_V)
	for i in 70: run.bottles.tick(1./60.)
	run.camera.rotation.x = -.1
	await capture_view("fire")
	run.queue_free()
	for frame in 4: await process_frame
	quit()
