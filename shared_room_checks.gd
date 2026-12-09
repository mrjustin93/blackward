extends SceneTree
## Gameplay lifecycle checks; real transport/admission covered by the process suite.
const Room := preload("res://shared_room.gd")

class TestRoom extends Room:
	func open_network() -> void:
		joined = true
	func broadcast_world() -> void:
		pass

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for map_name: String in ["wards","field"]:
		var room := TestRoom.new()
		room.name = "SharedRoom"
		room.dedicated = true
		room.local_options = {"map":map_name,"url":"ws://127.0.0.1:19999"}
		root.add_child(room)
		room.set_physics_process(false)
		assert(room.player.collision_layer==0,"Dedicated camera must not block players")
		assert(room.player.position.y< -100,"Dedicated camera must not act as a player")
		assert(room.teammates.is_empty(),"Dedicated process consumes no player slot")
		assert(room.valid_token("a".repeat(48)))
		assert(not room.valid_token("a".repeat(47)))
		assert(not room.valid_token("z".repeat(48)))
		for id in [2,3,4]: room.add_member(id,str(id).repeat(48))
		assert(room.teammates.size()==3)
		assert(room.status_info().players==3 and room.status_info().phase=="full")
		var first: Dictionary = room.teammates[2]
		assert(room.combat_target(first.body.position)==first.body,"Nearest living human is the AI target")
		room.state = "run"
		room.hurt_target(first.body,1000.)
		assert(first.hp==0)
		room.teammates[3].body.position = first.body.position+Vector3.RIGHT
		room.update_revives(2.1)
		assert(first.hp==40.,"Two seconds near a teammate revives to 40 HP")
		first.ammo = [17,83]
		first.hp = 63.
		var token: String = first.token
		room.peer_left(2)
		assert(room.reservations.has(token) and room.reservations[token].member.ammo==[17,83])
		assert(room.status_info().phase=="full","Reconnect reservation occupies the third slot")
		var saved: Dictionary = room.reservations[token].member
		room.reservations.erase(token)
		room.add_member(5,token,saved)
		assert(room.teammates[5].hp==63. and room.teammates[5].ammo==[17,83])
		if map_name=="wards":
			for enemy in room.enemies:
				enemy.set_physics_process(false)
				if enemy.ward==0: enemy.dead = true
			room.teammates[3].body.position = room.level.rooms[0].trigger
			room.advance_level(.016)
			assert(room.current_ward==1 and room.ward_checkpoint==1)
			assert(room.gates[0].position.y>5.)
			var stock: Array = room.teammates[5].ammo.duplicate()
			room.reset_room(true)
			assert(room.current_ward==1 and room.teammates[5].ammo==stock,"Wards wipe restores the current ward and inventory")
		else:
			# All Field mutation comes from authoritative members; no host avatar exists.
			room.level.actor = room.teammates[3].body
			room.level.actor.position = room.level.CHAPEL_ORIGIN+Vector3(0,.2,8)
			room.level.power_on()
			room.level.save_checkpoint()
			room.field_checkpoint = room.level.checkpoint.duplicate(true)
			var styles := room.enemies.map(func(e): return e.student_style)
			room.save_team_checkpoint()
			room.reset_room(true)
			assert(room.level.powered and not room.field_checkpoint.is_empty(),"Field checkpoint power survives a wipe")
			assert(styles==room.enemies.map(func(e): return e.student_style),"Surviving students keep their appearance through a checkpoint")
		assert(room.teammates.size()==3 and room.generation==1)
		for member: Dictionary in room.teammates.values(): assert(member.hp>=40)
		room.reset_room(false)
		assert(room.current_ward==0 and room.generation==2)
		assert(room.field_checkpoint.is_empty() and room.ward_checkpoint==0)
		for member: Dictionary in room.teammates.values(): assert(member.ammo==[40,180])
		print("PASS shared room ",map_name,": three human slots, target authority, revive, reserved reconnect, checkpoint and fresh reset")
		room.queue_free()
		await process_frame
		await create_timer(.35).timeout
	quit()
