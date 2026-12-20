extends SceneTree
## Run with godot --headless --script res://raz/portrait_checks.gd

func _initialize() -> void:
	test.call_deferred()

func test() -> void:
	var journal := preload("res://raz/portrait.gd").new()
	root.add_child(journal)
	for i in journal.FILES.size():
		journal.open(i)
		var actor = journal.actor
		assert(actor.skeleton and actor.body.mesh.get_surface_count()>=8)
		assert(actor.animator.has_animation("Attack"))
		actor.hit()
		for step in 24:
			actor.animate(2.4,0.,step/23. if i==0 else 0.,false,.08)
		if i<=1:
			assert(is_equal_approx(actor.body.get_blend_shape_value(0),1.))
			actor.animate(.1,.4,1.,true,.06)
			assert(actor.previous=="Bite")
		actor.animate(3.,.65,0.,false,.06)
		actor.die()
		actor.animate(.0,.0,0.,false,.04)
		assert(actor.previous=="Death")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_RIGHT
	pad.pressed = true
	journal._input(pad)
	assert(journal.selected==0)
	pad.button_index = JOY_BUTTON_B
	journal._input(pad)
	assert(not journal.visible)
	pad.button_index = JOY_BUTTON_LEFT_STICK
	journal._input(pad)
	assert(journal.visible)
	journal.close()
	await process_frame
	print("All six portraits, transformation, animation and bestiary navigation passed.")
	quit()
