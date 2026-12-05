extends Node

const CAPACITY := 3
var transport := WebSocketMultiplayerPeer.new()
var members: Array[int] = []

func listen(port: int) -> Error:
	var result := transport.create_server(port, "127.0.0.1")
	if result == OK:
		transport.peer_connected.connect(admit)
		transport.peer_disconnected.connect(depart)
	return result

func admit(id: int) -> void:
	if members.size() >= CAPACITY:
		transport.disconnect_peer(id)
		return
	members.append(id)
	print("Joined: %d (%d/%d)" % [id, members.size(), CAPACITY])

func depart(id: int) -> void:
	members.erase(id)

func _process(_delta: float) -> void:
	if transport.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		transport.poll()

func _exit_tree() -> void:
	transport.close()
