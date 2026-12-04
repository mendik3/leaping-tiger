extends Node
## The headless dedicated server (ADR 0002). Owns every room and steps every
## running round at Rules.TICK_RATE. It has the final say on everything.

var rooms: Dictionary = {}      ## code -> Room
var peer_room: Dictionary = {}  ## peer id -> room code
var _rng := RandomNumberGenerator.new()


func start(port: int) -> void:
	Net.server = self
	var err := Net.host(port)
	if err != OK:
		printerr("[server] cannot listen on port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[server] listening on UDP port %d" % port)


## Quits once process `pid` (the client that started this server) is gone.
func watch_parent(pid: int) -> void:
	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if not _alive(pid):
			print("[server] parent %d is gone, closing" % pid)
			get_tree().quit(0))
	add_child(timer)


## OS.is_process_running only knows this process's own children, so on
## macOS and Linux ask the system instead (kill -0 just checks the pid).
static func _alive(pid: int) -> bool:
	if OS.get_name() == "Windows":
		return OS.is_process_running(pid)
	return OS.execute("kill", ["-0", str(pid)]) == 0


func _physics_process(_delta: float) -> void:
	for code in rooms.keys():
		(rooms[code] as Room).tick()


func create_room(peer: int, player_name: String, animal: String) -> void:
	leave_room(peer)
	var room := Room.new(_new_code())
	rooms[room.code] = room
	print("[server] room %s created" % room.code)
	_join(peer, room, player_name, animal)


func join_room(peer: int, code: String, player_name: String, animal: String) -> void:
	leave_room(peer)
	var clean := code.strip_edges().to_upper()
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


func set_teams(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room:
		room.set_teams(on)


func set_team(peer: int, id: int, team: int) -> void:
	var room := _room_of(peer)
	if room:
		room.set_team(peer, id, team)


func add_bot(peer: int) -> void:
	var room := _room_of(peer)
	if room:
		var err := room.add_bot()
		if err != "":
			Net.send_error(peer, err)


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


func receive_inputs(peer: int, frames: Array) -> void:
	var room := _room_of(peer)
	if room:
		room.receive_inputs(peer, frames)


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
