extends SceneTree
## Exercise the real team scenes, RPC serialization and authority checks in one process.
## The packet transport is in memory so this suite also runs on offline build machines.
const Friends := preload("res://friends_field.gd")

class LocalPeer extends MultiplayerPeerExtension:
	var id := 1
	var target := 1
	var peers: Dictionary
	var inbox := []
	var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var channel := 0
	var closed := false
	func _get_unique_id() -> int: return id
	func _is_server() -> bool: return id==1
	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return MultiplayerPeer.CONNECTION_DISCONNECTED if closed else MultiplayerPeer.CONNECTION_CONNECTED
	func _get_available_packet_count() -> int: return inbox.size()
	func _get_max_packet_size() -> int: return 1048576
	func _set_target_peer(value: int) -> void: target = value
	func _set_transfer_mode(value: MultiplayerPeer.TransferMode) -> void: mode = value
	func _get_transfer_mode() -> MultiplayerPeer.TransferMode: return mode
	func _set_transfer_channel(value: int) -> void: channel = value
	func _get_transfer_channel() -> int: return channel
	func _get_packet_channel() -> int: return inbox[0][2] if not inbox.is_empty() else 0
	func _get_packet_mode() -> MultiplayerPeer.TransferMode: return inbox[0][3] if not inbox.is_empty() else mode
	func _get_packet_peer() -> int: return inbox[0][0] if not inbox.is_empty() else 0
	func _get_packet_script() -> PackedByteArray: return inbox.pop_front()[1]
	func _put_packet_script(packet: PackedByteArray) -> Error:
		for recipient: int in peers:
			if recipient!=id and (target==recipient or target==0 or (target<0 and recipient!=-target)):
				peers[recipient].inbox.append([id,packet.duplicate(),channel,mode])
		return OK
	func _poll() -> void: pass
	func _is_refusing_new_connections() -> bool: return false
	func _set_refuse_new_connections(_enabled: bool) -> void: pass
	func _is_server_relay_supported() -> bool: return false
	func _close() -> void: closed = true
	func _disconnect_peer(peer: int,_force: bool) -> void: peer_disconnected.emit(peer)

class LocalGame extends Friends:
	var local_peer: LocalPeer
	func open_network() -> void:
		hosting = local_peer.id==1
		install_peer(local_peer)

var peers := {}
var games := []
var stages := []

func _initialize() -> void:
	call_deferred("run")

func hare_emission(hare) -> int:
	var count := 0
	for mesh: MeshInstance3D in hare.body.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			if material!=null and material.emission_enabled and material.emission_energy_multiplier>0: count += 1
	return count

func run() -> void:
	for id in [1,2,3]:
		var stage := SubViewport.new()
		stage.name = "Stage%d" % id
		stage.own_world_3d = true
		root.add_child(stage)
		stages.append(stage)
		set_multiplayer(SceneMultiplayer.new(),stage.get_path())
		var peer := LocalPeer.new()
		peer.id = id
		peer.peers = peers
		peers[id] = peer
		var game := LocalGame.new()
		game.field_mode = true
		game.name = "Field"
		game.local_peer = peer
		stage.add_child(game)
		games.append(game)
	for id in [2,3]:
		peers[1].peer_connected.emit(id)
		peers[id].peer_connected.emit(1)
	for i in 18: await physics_frame
	var host: LocalGame = games[0]
	if host.teammates.size()!=2 or not games[1].joined or not games[2].joined:
		printerr("FAIL: admission ",host.teammates.keys())
		quit(1)
		return
	var guest: LocalGame = games[1]
	guest.set_physics_process(false)
	# Death snapshots must remove both GLB emission and billboard eye glints
	# on every guest, without darkening the shared materials of living hares.
	var host_hare = host.level.hares.residents[20]
	if hare_emission(host_hare)<2 or hare_emission(guest.level.hares.residents[20])<2:
		printerr("FAIL: hare eye material fixture must start emissive")
		quit(1)
		return
	host.level.hares.hit_hare(1.0,host_hare)
	for i in 14: await physics_frame
	for game: LocalGame in games:
		var corpse = game.level.hares.residents[20]
		var living = game.level.hares.residents[21]
		if not corpse.dead or corpse.hitbox.collision_layer!=0 or hare_emission(corpse)!=0 or not corpse.eyes.all(func(eye): return not eye.visible):
			printerr("FAIL: a replicated dead hare retained glowing eyes or a hitbox")
			quit(1)
			return
		if hare_emission(living)<2 or not living.eyes.all(func(eye): return eye.visible):
			printerr("FAIL: a dead hare changed the eyes of a living instance")
			quit(1)
			return
	var member: Dictionary = host.teammates[2]
	var start: Vector3 = member.body.position
	for i in 25:
		guest.controls_from_guest.rpc_id(1,Vector2(0,-1),0.,0.,1,false,false)
		await physics_frame
	if member.body.position.distance_to(start)<1:
		printerr("FAIL: host did not move guest")
		quit(1)
		return
	var spawn: Vector3 = member.body.position+Vector3(0,0,-4)
	spawn.y = host.level.ground.elevation(spawn)+.08
	host.spawn_enemy(0,spawn,0)
	var target: CharacterBody3D = host.enemies.back()
	target.active = false
	for i in 100:
		var view = target.parts.get_meta("infected_visual")
		var pose: Transform3D = view.skeleton.global_transform*view.skeleton.get_bone_global_pose(view.head_bone)
		var aim: Vector3 = pose.origin+pose.basis.y.normalized()*.09-(member.body.position+Vector3.UP*1.65)
		guest.controls_from_guest.rpc_id(1,Vector2.ZERO,atan2(-aim.x,-aim.z),atan2(aim.y,Vector2(aim.x,aim.z).length()),1,true,false)
		await physics_frame
		if target.dead and games[2].kills==1: break
	if not target.dead or target.hp!=-5 or games[2].headshots!=2 or not games[2].enemies.back().dead:
		printerr("FAIL: shared combat ",target.hp)
		quit(1)
		return
	var fall: String = target.visual.current_clip
	for client in [guest,games[2]]:
		for index in host.enemies.size():
			if host.enemies[index].student_style!=client.enemies[index].student_style:
				printerr("FAIL: student appearance must match the host")
				quit(1)
				return
		var corpse = client.enemies.back().parts.get_meta("infected_visual")
		if not fall.begins_with("falls/") or corpse.current_clip!=fall:
			printerr("FAIL: clients must see the same Field death pose as the host")
			quit(1)
			return
	host.hurt_target(member.body,110)
	host.player.position = member.body.position+Vector3.RIGHT*.97
	for i in 50: await physics_frame
	if not guest.network_label.text.contains("Being revived"):
		printerr("FAIL: reviving guest did not receive progress")
		quit(1)
		return
	for i in 85: await physics_frame
	if member.hp!=40:
		printerr("FAIL: teammate revive")
		quit(1)
		return
	member.body.position = host.level.BREAKER+Vector3(0,-1.1,.8)
	member.body.velocity = Vector3.ZERO
	guest.guest_breaker.rpc_id(1)
	for i in 15: await physics_frame
	if not host.level.powered or not games[2].level.powered or host.level.samurai!=null:
		printerr("FAIL: breaker replication or early boss")
		quit(1)
		return
	member.body.position = host.level.CHAPEL_ORIGIN+Vector3(0,.2,8)
	for i in 15: await physics_frame
	if host.level.samurai==null or games[2].level.samurai==null:
		printerr("FAIL: shared chapel-exit boss")
		quit(1)
		return
	host.level.samurai.damage(1200)
	member.body.position = host.level.relay.anchor+Vector3(1,.1,.3)
	for i in 20: await physics_frame
	if host.state!="win" or games[2].state!="win" or guest.state!="win":
		printerr("FAIL: shared extraction")
		quit(1)
		return
	host.state = "dead"
	host.restart_run()
	for i in 20: await physics_frame
	if host.generation!=1 or guest.generation!=1 or games[2].generation!=1 or not guest.joined or not host.level.powered or guest.state!="run":
		printerr("FAIL: connected checkpoint retry")
		quit(1)
		return
	print("PASS: three peers moved, fought, revived, restored power, spawned one boss after exit, extracted and retried the checkpoint together")
	for stage in stages: stage.queue_free()
	var audio_deadline := Time.get_ticks_msec()+350
	while Time.get_ticks_msec()<audio_deadline: await process_frame
	peers.clear()
	quit()
