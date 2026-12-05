extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game: Node3D = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var represented := {}
	for e in game.enemies:
		var v: Node3D = e.parts.get_meta("infected_visual")
		assert(v.skeleton.get_bone_count() == 66)
		for clip in ["Idle","Walk","Run","Attack","Bite","Hit","Death","Scream"]:
			assert(v.animator.has_animation(clip))
			assert(v.animator.get_animation(clip).get_track_count() > 40)
		assert(v.animator.get_animation("Walk").loop_mode == Animation.LOOP_LINEAR)
		assert(v.animator.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL)
		represented[v.asset_name] = e
	assert(represented.size() == 5 and game.enemies.size() == 66)
	print("ASSET PASS: all 66 infected have 66-bone rigs and eight real clips; all five character roles are represented.")
	for asset: String in represented:
		var e: CharacterBody3D = represented[asset]
		var v: Node3D = e.parts.get_meta("infected_visual")
		var arm: int = v.skeleton.find_bone("mixamorig_LeftUpLeg")
		var head: int = v.skeleton.find_bone("mixamorig_Head")
		var before: Quaternion = v.skeleton.get_bone_pose_rotation(arm)
		for step in 8: v.tick("move",0.05,3.8)
		assert(v.current_clip == "Run")
		assert(before.angle_to(v.skeleton.get_bone_pose_rotation(arm)) > 0.01,"Run must actually animate bones")
		v.reaction_left = 0
		v.tick("move",0.2,1.0)
		assert(v.current_clip == "Walk")
		v.attack()
		assert(v.current_clip in ["Attack","Bite"] and v.reaction_left > 0)
		var old_hp: float = e.hp
		e.damage(1)
		assert(e.hp == old_hp-1 and v.current_clip == "Hit")
		game.state = "pause"
		e.active = true
		var animation_pos: float = v.animator.current_animation_position
		e._physics_process(0.4)
		assert(v.animator.current_animation_position == animation_pos,"Pause must freeze the rig")
		v.reaction_left = 0
		v.tick("stun",0.2,0)
		assert(v.current_clip == "Scream")
		v.current_clip = ""
		v.play_clip("Idle",1.0,0)
		v.animator.advance(0.1)
		var upright: float = v.skeleton.get_bone_global_pose(head).origin.y
		var old_kills: int = game.kills
		e.damage(9999)
		assert(e.dead and e.collision_layer == 0 and game.kills == old_kills+1)
		assert(v.current_clip == "Death")
		for step in 60: v.advance_death(0.04)
		assert(v.skeleton.get_bone_global_pose(head).origin.y < upright-0.2,"Death must lower the actual skeleton")
		print("ANIMATION PASS: ",asset," run/walk, attack, hit, stun, pause and skeletal death.")
	game.queue_free()
	await process_frame
	await process_frame
	# Let the audio mixer release the five death voices after their owners exit.
	await create_timer(.25).timeout
	print("ALL INFECTED VISUAL CHECKS PASSED.")
	quit()
