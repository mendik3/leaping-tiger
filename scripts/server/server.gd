extends Node
## Hosts Rooms (ADR 0011): the headless dedicated server, with any number of
## Rooms, or, in the game of a player who hosts (Net.host_match), just that
## player's one Room. Each running Room is the host of its Match: it decides
## and relays every input and keeps time, stepping at Rules.TICK_RATE.

var rooms: Dictionary = {}      ## code -> Room
var peer_room: Dictionary = {}  ## peer id -> room code
## The peer id of the player whose game this server runs in (1, the ENet
## server's own id), or 0 for the dedicated server.
var local_peer: int = 0
## --quit-when-empty (tests): the dedicated server quits once its last Room closes.
var quit_when_empty: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_physics_priority = 100  # after the client has read this tick's input


## Starts listening (the dedicated server: --server). Returns whether it could.
func start(port: int, max_clients: int = 64) -> bool:
	Net.server = self
	var err := Net.host(port, max_clients)
	if err != OK:
		printerr("[server] cannot listen on port %d: %s" % [port, error_string(err)])
		return false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[server] listening on UDP port %d" % port)
	return true


func _physics_process(_delta: float) -> void:
	for code in rooms.keys():
		if rooms.has(code):
			(rooms[code] as Room).tick()


func create_room(peer: int, player_name: String, animal: String) -> void:
	leave_room(peer)
	if local_peer != 0 and peer != local_peer:
		Net.send_error(peer, "Only the host can make a Room here")
		return
	var room := Room.new(_new_code())
	room.clock = func() -> float: return Time.get_ticks_msec() * Engine.time_scale
	if peer == local_peer:
		room.local_id = peer
	rooms[room.code] = room
	print("[server] room %s created" % room.code)
	_join(peer, room, player_name, animal)


func join_room(peer: int, code: String, player_name: String, animal: String) -> void:
	leave_room(peer)
	var clean := code.strip_edges().to_upper()
	if clean.is_empty() and local_peer != 0 and rooms.size() == 1:
		clean = String(rooms.keys()[0])  # joined by address: the host's one Room
	if not rooms.has(clean):
		Net.send_error(peer, "No room with code %s" % clean)
		return
	_join(peer, rooms[clean], player_name, animal)


func leave_room(peer: int) -> void:
	if not peer_room.has(peer):
		return
	var code: String = peer_room[peer]
	peer_room.erase(peer)
	if not rooms.has(code):
		return
	var room: Room = rooms[code]
	room.remove_player(peer)
	if room.human_count() <= 0:  # bots alone do not keep a Room open
		rooms.erase(code)
		print("[server] room %s closed" % code)
		if quit_when_empty and rooms.is_empty() and local_peer == 0:
			print("[server] no rooms left, quitting")
			get_tree().quit(0)
	else:
		room.broadcast_state()


func set_animal(peer: int, animal: String) -> void:
	var room := _room_of(peer)
	if room:
		room.set_animal(peer, animal)


func set_arena(peer: int, arena: String) -> void:
	var room := _room_of(peer)
	if room:
		room.set_arena(arena)


func set_twists(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room:
		room.set_twists(on)


func set_mayhem(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room:
		room.set_mayhem(on)


func set_teams(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room:
		room.set_teams(on)


func set_mode(peer: int, mode: String) -> void:
	var room := _room_of(peer)
	if room:
		room.set_mode(mode)


func set_boss(peer: int, boss: String) -> void:
	var room := _room_of(peer)
	if room:
		room.set_boss(boss)


func set_hole(peer: int, hole: String) -> void:
	var room := _room_of(peer)
	if room:
		room.set_hole(hole)


func set_rung(peer: int, rung: int) -> void:
	var room := _room_of(peer)
	if room:
		room.set_rung(rung)


func set_stocks(peer: int, count: int) -> void:
	var room := _room_of(peer)
	if room:
		room.set_stocks(count)


func set_team(peer: int, id: int, team: int) -> void:
	var room := _room_of(peer)
	if room:
		room.set_team(peer, id, team)


func add_bot(peer: int, level: String = Rules.BOT_DEFAULT_LEVEL) -> void:
	var room := _room_of(peer)
	if room:
		var err := room.add_bot(level)
		if err != "":
			Net.send_error(peer, err)


## One bot's difficulty level (Room.set_bot_level decides who may).
func set_bot_level(peer: int, id: int, level: String) -> void:
	var room := _room_of(peer)
	if room:
		var err := room.set_bot_level(peer, id, level)
		if err != "":
			Net.send_error(peer, err)


## Training (ADR 0012) is for the player whose own game hosts the Room.
func set_training(peer: int, mode: String) -> void:
	var room := _room_of(peer)
	if room == null:
		return
	if local_peer == 0 or peer != local_peer:
		Net.send_error(peer, "Only the host can make this a training Room")
		return
	var err := room.set_training(mode)
	if err != "":
		Net.send_error(peer, err)


## The training dummy's mode, mid-Match too (the Tutorial); host only.
func set_dummy(peer: int, mode: String) -> void:
	var room := _room_of(peer)
	if room != null and local_peer != 0 and peer == local_peer:
		room.set_dummy(mode)


func remove_bot(peer: int) -> void:
	var room := _room_of(peer)
	if room:
		var err := room.remove_bot()
		if err != "":
			Net.send_error(peer, err)


func end_match(peer: int) -> void:
	var room := _room_of(peer)
	if room and room.in_match:
		print("[room %s] match ended early by a player" % room.code)
		room.end_match_early()


func start_match(peer: int) -> void:
	var room := _room_of(peer)
	if room:
		var err := room.start_match()
		if err != "":
			Net.send_error(peer, err)


func vote_rematch(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room:
		room.vote_rematch(peer, on)


## A player goes back to the menu but stays connected: they leave their Room.
func leave_room_request(peer: int) -> void:
	leave_room(peer)


func receive_inputs(peer: int, data: Dictionary) -> void:
	var room := _room_of(peer)
	if room:
		room.receive_inputs(peer, data)


func receive_checksum(peer: int, t: int, h: int) -> void:
	var room := _room_of(peer)
	if room:
		room.receive_checksum(peer, t, h)


## The hosting player's input this tick (Net.push_input).
func set_local_input(f: InputFrame) -> void:
	var room := _room_of(local_peer)
	if room:
		room.set_local_input(f)


## The Room the hosting player is in, or null.
func local_room() -> Room:
	return _room_of(local_peer)


func _join(peer: int, room: Room, player_name: String, animal: String) -> void:
	var err := room.add_player(peer, player_name, animal)
	if err != "":
		Net.send_error(peer, err)
		if room.players.is_empty():
			rooms.erase(room.code)
		return
	peer_room[peer] = room.code
	print("[server] peer %d joined room %s" % [peer, room.code])
	room.broadcast_state()


func _room_of(peer: int) -> Room:
	if not peer_room.has(peer):
		return null
	return rooms.get(peer_room[peer]) as Room


func _new_code() -> String:
	while true:
		var code := ""
		for i in 4:
			code += Room.CODE_CHARS[_rng.randi_range(0, Room.CODE_CHARS.length() - 1)]
		if not rooms.has(code):
			return code
	return ""


func _on_peer_connected(peer: int) -> void:
	print("[server] peer %d connected" % peer)


func _on_peer_disconnected(peer: int) -> void:
	print("[server] peer %d disconnected" % peer)
	leave_room(peer)
