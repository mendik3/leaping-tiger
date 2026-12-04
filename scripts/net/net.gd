extends Node
## Autoload at /root/Net. Every RPC lives here so client and server share one
## node path. Client→server calls are "any_peer" and are handed to `server`;
## server→client calls are "authority" and come out as signals.

signal room_state_received(data: Dictionary)
signal snapshot_received(data: Dictionary)
signal error_received(text: String)

## Set on the server only: the node that handles client requests.
var server: Node = null


func host(port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 64)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func join(address: String, port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null


# --- Server → client --------------------------------------------------------

func send_room_state(peer: int, data: Dictionary) -> void:
	if _connected(peer):
		_room_state.rpc_id(peer, data)


func send_snapshot(peer: int, data: Dictionary) -> void:
	if _connected(peer):
		_snapshot.rpc_id(peer, data)


func send_error(peer: int, text: String) -> void:
	if _connected(peer):
		_error.rpc_id(peer, text)


## A peer can vanish between two sends (e.g. several quit at once).
func _connected(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or not multiplayer.get_peers().has(peer):
		return false
	var conn := enet.get_peer(peer)
	return conn != null and conn.get_state() == ENetPacketPeer.STATE_CONNECTED


@rpc("authority", "call_remote", "reliable")
func _room_state(data: Dictionary) -> void:
	room_state_received.emit(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(data: Dictionary) -> void:
	snapshot_received.emit(data)


@rpc("authority", "call_remote", "reliable")
func _error(text: String) -> void:
	error_received.emit(text)


# --- Client → server --------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func create_room(player_name: String, animal: String) -> void:
	if server:
		server.create_room(multiplayer.get_remote_sender_id(), player_name, animal)


@rpc("any_peer", "call_remote", "reliable")
func join_room(code: String, player_name: String, animal: String) -> void:
	if server:
		server.join_room(multiplayer.get_remote_sender_id(), code, player_name, animal)


@rpc("any_peer", "call_remote", "reliable")
func set_animal(animal: String) -> void:
	if server:
		server.set_animal(multiplayer.get_remote_sender_id(), animal)


@rpc("any_peer", "call_remote", "reliable")
func set_arena(arena: String) -> void:
	if server:
		server.set_arena(multiplayer.get_remote_sender_id(), arena)


@rpc("any_peer", "call_remote", "reliable")
func set_twists(on: bool) -> void:
	if server:
		server.set_twists(multiplayer.get_remote_sender_id(), on)


@rpc("any_peer", "call_remote", "reliable")
func set_teams(on: bool) -> void:
	if server:
		server.set_teams(multiplayer.get_remote_sender_id(), on)


## Moves fighter id (yourself, or a bot) to team 0 or 1 (glossary: Team).
@rpc("any_peer", "call_remote", "reliable")
func set_team(id: int, team: int) -> void:
	if server:
		server.set_team(multiplayer.get_remote_sender_id(), id, team)


## A server-run bot fighter joins the Room (Room.add_bot).
@rpc("any_peer", "call_remote", "reliable")
func add_bot() -> void:
	if server:
		server.add_bot(multiplayer.get_remote_sender_id())


## The most recently added bot leaves the Room.
@rpc("any_peer", "call_remote", "reliable")
func remove_bot() -> void:
	if server:
		server.remove_bot(multiplayer.get_remote_sender_id())


## Ends the running match for the whole Room and returns everyone to fighter
## select (a player pressed Esc in a match).
@rpc("any_peer", "call_remote", "reliable")
func end_match() -> void:
	if server:
		server.end_match(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func start_match() -> void:
	if server:
		server.start_match(multiplayer.get_remote_sender_id())


## Votes for (or takes back) a rematch after a match (Room.vote_rematch).
@rpc("any_peer", "call_remote", "reliable")
func vote_rematch(on: bool) -> void:
	if server:
		server.vote_rematch(multiplayer.get_remote_sender_id(), on)


## Leaves the current Room without disconnecting.
@rpc("any_peer", "call_remote", "reliable")
func leave_room() -> void:
	if server:
		server.leave_room_request(multiplayer.get_remote_sender_id())


## The last few input frames, oldest first, each from InputFrame.to_array().
## Frames are re-sent so one lost packet does not lose an input.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func send_inputs(frames: Array) -> void:
	if server:
		server.receive_inputs(multiplayer.get_remote_sender_id(), frames)
