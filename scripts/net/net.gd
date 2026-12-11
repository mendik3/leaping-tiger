extends Node
## Autoload at /root/Net: the game's whole connection to a Match (ADR 0011).
## Every RPC lives here so every peer shares one node path.
##
## The API the menus use:
##   Net.host_match({"name", "animal", "port"})  host a Room in this game
##   Net.join_match("1.2.3.4[:port]" | "CODE@1.2.3.4[:port]", {"name", "animal"})
##   Net.create_room_on("1.2.3.4[:port]", {"name", "animal"})  a Room on a dedicated server
##   Net.leave()
##   Net.set_animal(a), set_arena(a), set_twists(on), set_teams(on),
##   set_team(id, team), add_bot(), remove_bot(), set_training(mode), set_dummy(mode), start_match(),
##   end_match(), vote_rematch(on), leave_room()                  (Room requests)
## and listens to room_state_received, error_received, match_started and
## disconnected. During a Match it calls Net.push_input(frame) every physics
## tick and draws Net.session (a RollbackSession) as Net.my_id.
##
## Topology: a star. Every player talks only to the host (the hosting player's
## game, or a dedicated server), which relays inputs. A relay service for
## players behind NAT would sit between them and forward the same packets.

signal room_state_received(data: Dictionary)
signal error_received(text: String)
## The Match is running: Net.session is ready to draw.
signal match_started
## Connected to the host (join_match / create_room_on).
signal connected
## The host could not be reached, or was lost (text says which).
signal disconnected(text: String)

const ServerScript := preload("res://scripts/server/server.gd")

## The Server node of this game: the dedicated server's, or the one made by
## host_match. Null in a game that joined someone else's.
var server: Node = null
## The running Match's simulation on this machine, or null.
var session: RollbackSession = null
## This player's fighter id (its peer id).
var my_id: int = 0
## The Room's code, once in one.
var room_code: String = ""
## A joined player's rollback driver (null on the host).
var link: ClientLink = null
## Debugging (--net-debug): print the joined player's rollback numbers every 5 s.
var debug: bool = false
var _pending: Dictionary = {}  ## the create/join request to send once connected


func _ready() -> void:
	process_physics_priority = 100  # after the client has read this tick's input
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- The API ------------------------------------------------------------------

## Hosts a Room in this game: others join it by this machine's address
## (join_match). opts: "name", "animal", "port" (Rules.DEFAULT_PORT).
func host_match(opts: Dictionary = {}) -> Error:
	leave()
	var s: Node = ServerScript.new()
	s.name = "Server"
	s.set("local_peer", 1)  # the ENet server's own peer id
	add_child(s)
	if not s.call("start", int(opts.get("port", Rules.DEFAULT_PORT)), Rules.MAX_PLAYERS - 1):
		s.queue_free()
		server = null
		return ERR_CANT_CREATE
	my_id = 1
	_request("create_room", [String(opts.get("name", "")), String(opts.get("animal", Rules.DEFAULT_ANIMAL))])
	return OK


## Joins a hosted Room: "address", "address:port" or "CODE@address[:port]"
## (a Room on a dedicated server). opts: "name", "animal", "port".
func join_match(code_or_address: String, opts: Dictionary = {}) -> Error:
	var text := code_or_address.strip_edges()
	var code := ""
	if text.contains("@"):
		code = text.get_slice("@", 0).strip_edges().to_upper()
		text = text.get_slice("@", 1).strip_edges()
	return _connect_to(text, {"action": "join", "code": code, "name": String(opts.get("name", "")),
		"animal": String(opts.get("animal", Rules.DEFAULT_ANIMAL))}, opts)


## Makes a new Room on a dedicated server at address[:port].
func create_room_on(address: String, opts: Dictionary = {}) -> Error:
	return _connect_to(address.strip_edges(), {"action": "create", "name": String(opts.get("name", "")),
		"animal": String(opts.get("animal", Rules.DEFAULT_ANIMAL))}, opts)


## Leaves the Room (and, if this game hosts it, closes it for everyone).
func leave() -> void:
	session = null
	link = null
	room_code = ""
	_pending = {}
	if server != null and is_instance_valid(server) and server.get_parent() == self:
		server.queue_free()
		server = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null


## Whether this game hosts the Room it is in.
func is_host() -> bool:
	return server != null and int(server.get("local_peer")) != 0


func set_animal(animal: String) -> void:
	_request("set_animal", [animal])


func set_arena(arena: String) -> void:
	_request("set_arena", [arena])


func set_twists(on: bool) -> void:
	_request("set_twists", [on])


func set_teams(on: bool) -> void:
	_request("set_teams", [on])


func set_mode(mode: String) -> void:
	_request("set_mode", [mode])


func set_stocks(count: int) -> void:
	_request("set_stocks", [count])


## Boss Rush: the Boss the Room takes on (Rules.BOSSES).
func set_boss(boss: String) -> void:
	_request("set_boss", [boss])


## Moves fighter id (yourself, or a bot) to team 0 or 1 (glossary: Team).
func set_team(id: int, team: int) -> void:
	_request("set_team", [id, team])


## Ends the running Match for the whole Room, no winner, and returns everyone
## to fighter select (a player pressed Esc in a Match). The host decides it.
func end_match() -> void:
	_request("end_match", [])


## A bot fighter, played by the host, joins the Room (Room.add_bot).
func add_bot() -> void:
	_request("add_bot", [])


## Makes the Room a training Room with a dummy that does `mode`
## (Rules.DUMMY_MODES); only in a Room this game hosts (Room.set_training).
func set_training(mode: String) -> void:
	_request("set_training", [mode])


## A training Room's dummy changes mode, even mid-Match (Room.set_dummy).
func set_dummy(mode: String) -> void:
	_request("set_dummy", [mode])


## The most recently added bot leaves the Room.
func remove_bot() -> void:
	_request("remove_bot", [])


func start_match() -> void:
	_request("start_match", [])


## After a Match: votes for (or takes back) a rematch with the same group
## and settings (Room.vote_rematch).
func vote_rematch(on: bool) -> void:
	_request("vote_rematch", [on])


## Leaves the Room but stays connected to its server (a dedicated server's
## other Rooms stay open to join).
func leave_room() -> void:
	_request("leave_room_request", [])


## The player's input this physics tick, during a Match.
func push_input(f: InputFrame) -> void:
	if link != null:
		link.set_input(f)
	elif is_host():
		server.call("set_local_input", f)


func _physics_process(_delta: float) -> void:
	if link != null:
		link.physics_tick()
		if debug and link.ticks_run > 0 and Engine.get_physics_frames() % (5 * Rules.TICK_RATE) == 0:
			var s := link.session
			print("[net] tick %d, confirmed %d, rtt %.1f ticks, ahead %.1f, delay %d, rollbacks %d (deepest %d), waited %d, resyncs %d" % [
				s.tick, s.confirmed_tick(), link.rtt, link.skew, link.input_delay, s.rollbacks, s.max_depth,
				link.ticks_waited, s.resyncs])


# --- Connecting ---------------------------------------------------------------

## ENet server for the Server node.
func host(port: int, max_clients: int = 64) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func _connect_to(address: String, pending: Dictionary, opts: Dictionary) -> Error:
	leave()
	var port := int(opts.get("port", Rules.DEFAULT_PORT))
	var host_name := address
	if address.contains(":"):
		host_name = address.get_slice(":", 0)
		port = int(address.get_slice(":", 1))
	if host_name.is_empty():
		host_name = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_name, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_pending = pending
	return OK


func _on_connected() -> void:
	my_id = multiplayer.get_unique_id()
	var p := _pending
	_pending = {}
	if String(p.get("action", "")) == "create":
		_request("create_room", [String(p["name"]), String(p["animal"])])
	elif String(p.get("action", "")) == "join":
		_request("join_room", [String(p["code"]), String(p["name"]), String(p["animal"])])
	connected.emit()


func _on_connection_failed() -> void:
	leave()
	disconnected.emit(tr("Could not reach the host."))


func _on_server_disconnected() -> void:
	leave()
	disconnected.emit(tr("Lost connection to the host."))


# --- Host → players -------------------------------------------------------------

## Sends a player one message (Room's transport): kind "room_state", "error",
## "match_start" (reliable), "relay" (unreliable, sent every tick) or
## "resync" (reliable). To the hosting player itself it is handed over here.
func send_to(peer: int, kind: String, data: Variant) -> void:
	if server != null and peer == int(server.get("local_peer")) and peer != 0:
		_deliver.call_deferred(kind, data)
		return
	if not _connected(peer):
		return
	match kind:
		"room_state":
			_room_state.rpc_id(peer, data)
		"error":
			_error.rpc_id(peer, data)
		"match_start":
			_match_start.rpc_id(peer, data)
		"relay":
			_relay.rpc_id(peer, data)
		"resync":
			_resync.rpc_id(peer, data)


func send_error(peer: int, text: String) -> void:
	send_to(peer, "error", text)


## The host's messages with a value in them (Room, Server): what local_text()
## matches a message against to translate it with its value kept.
const HOST_FORMATS: Array[String] = ["Room %s is in the middle of a match", "Room %s is full",
	"Need at least %d players to start", "No room with code %s"]


## A message from the host (always English: the host never translates for its
## players) in this player's language (ADR 0018). A message with a value
## ("Room ABCD is full") is matched against HOST_FORMATS and translated with
## the value put back.
static func local_text(text: String) -> String:
	var plain := TranslationServer.translate(text)
	if plain != text:
		return plain
	for f in HOST_FORMATS:
		var rx := RegEx.create_from_string("^" + _escape(f).replace("%s", "(.+)").replace("%d", "(\\d+)") + "$")
		var m := rx.search(text)
		if m == null:
			continue
		var args: Array = []
		var kinds := RegEx.create_from_string("%[sd]").search_all(f)
		for i in kinds.size():
			var v := m.get_string(i + 1)
			args.append(int(v) if kinds[i].get_string() == "%d" else v)
		return TranslationServer.translate(f) % args
	return text


static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if ch in ".^$*+?()[]{}|\\" else ch
	return out


## A peer can vanish between two sends (e.g. several quit at once).
func _connected(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or not multiplayer.get_peers().has(peer):
		return false
	var conn := enet.get_peer(peer)
	return conn != null and conn.get_state() == ENetPacketPeer.STATE_CONNECTED


func _deliver(kind: String, data: Variant) -> void:
	match kind:
		"room_state":
			_on_room_state(data)
		"error":
			error_received.emit(local_text(String(data)))
		"match_start":
			_on_match_start(data)


@rpc("authority", "call_remote", "reliable")
func _room_state(data: Dictionary) -> void:
	_on_room_state(data)


@rpc("authority", "call_remote", "reliable")
func _error(text: String) -> void:
	error_received.emit(local_text(text))


@rpc("authority", "call_remote", "reliable")
func _match_start(data: Dictionary) -> void:
	_on_match_start(data)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _relay(data: Dictionary) -> void:
	if link != null:
		link.receive_relay(data)


@rpc("authority", "call_remote", "reliable", 2)
func _resync(data: Dictionary) -> void:
	if link != null:
		link.receive_resync(data)
		print("[net] resynced to the host's state at tick %d" % int(data["t"]))


func _on_room_state(data: Dictionary) -> void:
	room_code = String(data.get("code", ""))
	if String(data.get("phase", "")) != "match":
		session = null
		link = null
	room_state_received.emit(data)


func _on_match_start(data: Dictionary) -> void:
	if is_host():
		var room: Room = server.call("local_room")
		session = room.session if room != null else null
		link = null
	else:
		link = ClientLink.new(Room.match_from(data), my_id, int(data.get("delay", Rules.NET_INPUT_DELAY)))
		link.send = _send_to_host
		session = link.session
	if session != null:
		match_started.emit()


# --- Players → host -------------------------------------------------------------

func _send_to_host(kind: String, data: Variant) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	match kind:
		"inputs":
			_inputs.rpc_id(1, data)
		"checksum":
			_checksum.rpc_id(1, int(data[0]), int(data[1]))


## A Room request (create_room, join_room or a setting) to the host: to the
## Server node in this game when it hosts, else over the network.
func _request(method: String, args: Array) -> void:
	if is_host():
		_dispatch.call_deferred(int(server.get("local_peer")), method, args)
	elif multiplayer.multiplayer_peer != null:
		_room_request.rpc_id(1, method, args)


@rpc("any_peer", "call_remote", "reliable")
func _room_request(method: String, args: Array) -> void:
	_dispatch(multiplayer.get_remote_sender_id(), method, args)


## Runs a Room request on the Server, checking its name and arguments (they
## come from the network).
func _dispatch(peer: int, method: String, args: Array) -> void:
	if server == null:
		return
	var n := args.size()
	match method:
		"create_room":
			if n == 2:
				server.call("create_room", peer, str(args[0]), str(args[1]))
		"join_room":
			if n == 3:
				server.call("join_room", peer, str(args[0]), str(args[1]), str(args[2]))
		"set_animal", "set_arena", "set_training", "set_dummy", "set_mode", "set_boss":
			if n == 1:
				server.call(method, peer, str(args[0]))
		"set_twists", "set_teams":
			if n == 1:
				server.call(method, peer, bool(args[0]))
		"set_stocks":
			if n == 1 and args[0] is int:
				server.call(method, peer, int(args[0]))
		"set_team":
			if n == 2:
				server.call("set_team", peer, int(args[0]), int(args[1]))
		"vote_rematch":
			if n == 1:
				server.call("vote_rematch", peer, bool(args[0]))
		"add_bot", "remove_bot", "start_match", "end_match", "leave_room_request":
			server.call(method, peer)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _inputs(data: Dictionary) -> void:
	if server != null:
		server.call("receive_inputs", multiplayer.get_remote_sender_id(), data)


@rpc("any_peer", "call_remote", "reliable")
func _checksum(t: int, h: int) -> void:
	if server != null:
		server.call("receive_checksum", multiplayer.get_remote_sender_id(), t, h)
