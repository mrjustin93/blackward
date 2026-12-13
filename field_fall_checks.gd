extends SceneTree
## Check Field student rigs through horde deaths, final poses and aimed gunfire.

var errors := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL: ",message)

func animated_head(actor: CharacterBody3D) -> Vector3:
	var view = actor.parts.get_meta("infected_visual")
	var rig: Skeleton3D = view.skeleton
	var pose := rig.global_transform*rig.get_bone_global_pose(view.head_bone)
	return pose.origin+pose.basis.y.normalized()*.09

func fire_at(game: Node3D,point: Vector3,slot: int) -> void:
	game.camera.look_at(point,Vector3.UP)
	game.shot_cd = 0
	game.weapon = slot
	game.shoot()

func check_gunfire(game: Node3D) -> void:
	var impact_count := [0]
	game.child_entered_tree.connect(func(child: Node):
		if child is AudioStreamPlayer and child.stream == game.sounds.bullet_impact:
			impact_count[0] += 1)
	game.player.position = Vector3(0,60,0)
	var spot := Vector3(0,60,-6)
	for style in game.Visuals.ActorVisual.STUDENT_MODELS.size():
		for kind in [0,1]:
			game.spawn_enemy(0,spot,kind,style)
			var actor: CharacterBody3D = game.enemies.back()
			actor.set_physics_process(false)
			await physics_frame
			var count: int = game.headshots
			var initial: float = actor.hp
			fire_at(game,animated_head(actor),1)
			check(not actor.dead and actor.hp==initial-50 and game.headshots==count+1,"First rifle headshot deals double body damage")
			fire_at(game,animated_head(actor),1)
			check(actor.dead and actor.hp==initial-100 and game.headshots==count+2,"Second rifle headshot kills a full-health walker or crawler of every style")
	game.spawn_enemy(0,spot,0)
	var walker: CharacterBody3D = game.enemies.back()
	walker.set_physics_process(false)
	await physics_frame
	var count: int = game.headshots
	for shot in 4:
		var previous: int = impact_count[0]
		fire_at(game,spot+Vector3.UP*.95,1)
		check(impact_count[0]==previous+1,"A rifle hit plays one impact")
		check(walker.hp==95-25*(shot+1) and walker.dead==(shot==3),"Four body shots kill a regular walker")
	check(game.headshots==count,"Body shots must not count as headshots")
	game.spawn_enemy(0,Vector3(0,60,-2),0)
	var close: CharacterBody3D=game.enemies.back()
	close.set_physics_process(false)
	close.hp=600
	await physics_frame
	var previous: int = impact_count[0]
	fire_at(game,animated_head(close),0)
	check(close.hp==600-7*38 and game.headshots==count+1,"Seven close shotgun head pellets each do 38 and count as one headshot")
	check(impact_count[0]==previous+1,"Seven shotgun pellets play one impact")
	fire_at(game,game.camera.global_position+Vector3.RIGHT*20,1)
	check(impact_count[0]==previous+1,"A missed shot plays no impact")

func run() -> void:
	change_scene_to_file("res://night_field.tscn")
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	var cohort := []
	for i in 24:
		var spot := Vector3(8.1+.13*(i%4),0,-14.6+.15*(i/4))
		spot.y = game.level.ground.elevation(spot)+.02
		game.spawn_enemy(0,spot,int(i>=16))
		cohort.append(game.enemies.back())
	await physics_frame
	await physics_frame
	var drops: int = game.pickups.size()
	var kills: int = game.kills
	for i in cohort.size():
		var actor = cohort[i]
		var view = actor.parts.get_meta("infected_visual")
		for frame in 6+i*2:
			view.tick("move",1./60.,[0.,1.5,3.5][i%3])
		actor.damage(1000.)
	check(game.kills==kills+24 and game.pickups.size()==drops+24,"One kill and drop per enemy")
	var seen := {}
	for actor in cohort:
		var view = actor.parts.get_meta("infected_visual")
		seen[view.current_clip]=true
		check(view.death_left>0 and actor.collision_layer==0,"Fall starts as soon as the hitbox turns off")
	check(seen.size()==7,"All four standing falls and three crawler falls are reachable")
	var reported := {}
	for step in 78:
		await physics_frame
		for actor in cohort:
			var view = actor.parts.get_meta("infected_visual")
			var rig: Skeleton3D = view.skeleton
			var hips := rig.get_bone_global_pose(rig.find_bone("J_Bip_C_Hips"))
			for joint in ["LowerLeg","Foot"]:
				var left := rig.get_bone_global_pose(rig.find_bone("J_Bip_L_"+joint)).origin
				var right := rig.get_bone_global_pose(rig.find_bone("J_Bip_R_"+joint)).origin
				var spacing := (hips.basis.inverse()*(right-left)).x
				# During the blend the feet may still be close together in the walking stride.
				var minimum := .01 if step<10 else .075
				if spacing<minimum and not reported.has(view.current_clip):
					reported[view.current_clip]=true
					check(false,"%s leg spacing %.3f at frame %d in %s"%[joint,spacing,step,view.current_clip])
	for actor in cohort:
		var view = actor.parts.get_meta("infected_visual")
		check(view.death_left==0 and not actor.is_physics_processing(),"Settled bodies stop processing")
		var rig: Skeleton3D=view.skeleton
		var chest:=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("J_Bip_C_UpperChest"))
		var head:=rig.global_transform*rig.get_bone_global_pose(view.head_bone)
		check(head.origin.y-actor.position.y<.57,"Head comes to ground level in "+view.current_clip)
		if view.current_clip=="falls/Back":
			check(-chest.basis.z.normalized().y>.75,"Backward fall finishes face up")
		if view.current_clip in ["falls/Knees","falls/CrawlProne"]:
			check(-chest.basis.z.normalized().y<-.72,"Forward fall finishes face down")
		if view.current_clip.ends_with("Left") or view.current_clip.ends_with("Right"):
			check(absf(chest.basis.x.normalized().y)>.75,"Side fall lands on the shoulder")
	print("FIELD FALL CHECKS: 24 enemies, ",seen.keys(),", ",errors," failures")
	await check_gunfire(game)
	print("FIELD GUNFIRE CHECKS: ",game.Visuals.ActorVisual.STUDENT_MODELS.size()," student styles, walkers and crawlers, shotgun and rifle, ",errors," failures")
	game.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit(int(errors>0))
