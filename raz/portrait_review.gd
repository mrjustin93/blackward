extends SceneTree
## Run with --script res://raz/portrait_review.gd on a graphical display.

func _initialize() -> void:
	review.call_deferred()

func review() -> void:
	var folder := OS.get_environment("RAZ_PORTRAITS")
	if folder.is_empty(): folder = "user://raz-portraits"
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var p := preload("res://raz/portrait.gd").new()
	root.add_child(p)
	for idx in p.FILES.size():
		p.open(idx)
		for i in 3: await RenderingServer.frame_post_draw
		var filename := "%02d-%s.png" % [idx+1,p.FILES[idx][0]]
		var image := p.stage.get_texture().get_image()
		var screen := root.get_texture().get_image()
		if image.save_png(folder.path_join(filename)) != OK or screen.save_png(folder.path_join("record-"+filename)) != OK:
			quit(1)
			return
		print("Saved ",filename)
	quit()
