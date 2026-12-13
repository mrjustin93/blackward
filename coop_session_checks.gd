extends SceneTree

const Session := preload("res://coop_session.gd")

func _initialize() -> void:
	call_deferred("run")

func pump(clients: Array[WebSocketMultiplayerPeer]) -> void:
	var until := Time.get_ticks_msec() + 400
	while Time.get_ticks_msec() < until:
		for client in clients:
			if client.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				client.poll()
		await process_frame

func run() -> void:
	var server := Session.new()
	root.add_child(server)
	var result := server.listen(18777)
	if result != OK:
		printerr("Loopback listener failed: ", error_string(result))
		quit(1)
		return
	var clients: Array[WebSocketMultiplayerPeer] = []
	for i in 4:
		var peer := WebSocketMultiplayerPeer.new()
		if peer.create_client("ws://127.0.0.1:18777") != OK:
			quit(1)
			return
		clients.append(peer)
		await pump(clients)
	if server.members.size() != 3 or clients[3].get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		printerr("Capacity check failed. Members: ", server.members, " client states: ", clients.map(func(p): return p.get_connection_status()))
		quit(1)
		return
	clients[0].close()
	await pump(clients)
	var replacement := WebSocketMultiplayerPeer.new()
	replacement.create_client("ws://127.0.0.1:18777")
	clients.append(replacement)
	await pump(clients)
	var passed := server.members.size() == 3 and replacement.get_unique_id() in server.members
	for client in clients: client.close()
	print("Three-player capacity and rejoin: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)

