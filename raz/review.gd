extends SceneTree
# Reproducible in-engine scouting camera. Run with --script res://raz/review.gd
func _initialize():
	call_deferred("tour")

func tour():
	var run = load("res://raz/razzle.tscn").instantiate()
	root.add_child(run)
	await physics_frame
	await physics_frame
	run.set_physics_process(false)
	run.player.hide()
	run.hud.hide()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.far = 650
	cam.fov = 79
	cam.current = true
	var shots := {
		"north":[0,1.65,0,0,3,-90],
		"west":[0,1.65,0,-80,15,0],
		"east":[0,1.65,0,80,6,0],
		"south":[0,1.65,0,0,8,100],
		"plaza":[18,1.65,-94,9,3,-107],
		"walk":[71,1.65,-107,65,2,-145],
		"station":[92,1.65,8,103,2.5,-2],
		"dispatch":[122,1.7,-6,131,2.4,-2],
		"ditch":[-74,1.65,30,-80,2,4],
		"street":[-30,1.7,98,-30,4,114],
		"trail":[-68,1.65,102,-61,4,132],
		"forest":[-59,1.65,155,-51,5,177],
		"survey":[34,324,89,34,0,25]}
	var folder := OS.get_environment("RAZ_CAPTURES")
	if folder.is_empty(): folder = "user://raz-captures"
	DirAccess.make_dir_recursive_absolute(folder)
	for shot in shots:
		if OS.get_environment("RAZ_SHOT") not in ["",shot]: continue
		if shot=="survey":
			# Review-only overhead plate. Remove aerial extinction and show distant LODs.
			var env:Environment = run.get_world_3d().environment.duplicate()
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			env.ambient_light_energy = 1.05
			cam.environment = env
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 423.
			for mesh in run.world.find_children("*","MultiMeshInstance3D",true,false):
				if mesh.visibility_range_end>=200: mesh.visibility_range_end = 0
		var row:Array = shots[shot]
		cam.position = Vector3(row[0],row[1],row[2])
		cam.look_at(Vector3(row[3],row[4],row[5]))
		for frame in 2: await RenderingServer.frame_post_draw
		var err := root.get_texture().get_image().save_png(folder.path_join(shot+".png"))
		print(shot," ",err)
	quit()
