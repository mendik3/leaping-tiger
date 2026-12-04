class_name MatchFlow
extends Node
## The one door between the menus and the network: every way into a Room and
## out of it goes through here, so swapping today's dedicated server (ADR 0002)
## for player-hosted matches is a change to this file alone. Client only.
##
## Today:
## - host_match: connect to the dedicated server at `address` and create a Room;
## - join_match: connect to it and join the Room with that 4-letter code;
## - quick_match: start a private headless server on this machine (a child
##   process that closes itself when this client goes), create a Room there
##   and fill it with server-run bots;
## - leave: disconnect (the server drops us from our Room; a local server is
##   stopped);
## - vote_rematch: after a match, ask for another with the same group;
## - end_match: stop the running match for the whole Room (back to fighter select).
##
## Once in a Room the client hears about it through Net.room_state_received
## as before; Room settings (fighter, Arena, bots, Start) still go straight
## to Net.

signal status_changed(text: String)  ## progress for the menu's status line
signal failed(text: String)  ## could not get into a Room
signal disconnected  ## the connection dropped after we were in

const LOCAL_PORT := 7787  ## the quick match's own server (clear of the default 7777)
const CONNECT_TRIES := 12  ## a local server takes a moment to start listening
const RETRY_WAIT := 0.5

var address := "127.0.0.1"  ## the dedicated server, "host" or "host:port"
var port_override := 0  ## --port: every connection goes to this port
var local_port := LOCAL_PORT  ## --local-port

var _pending := ""  ## "create" or "join", sent once connected
var _code := ""
var _name := ""
var _animal := Rules.DEFAULT_ANIMAL
var _bots_wanted := 0  ## bots still to add to the new Room (quick match)
var _in_room := false
var _local_pid := -1
var _tries := 0
var _host := ""
var _port := 0


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	Net.room_state_received.connect(_on_room_state)


## Hosts a match others can join by its code. opts: name, animal, address.
func host_match(opts: Dictionary) -> void:
	_start("create", "", opts)


## Joins a friend's match by its 4-letter code. opts: name, animal, address.
## Returns "" or why it cannot try (a bad code).
func join_match(code: String, opts: Dictionary) -> String:
	var clean := code.strip_edges().to_upper()
	if clean.length() != 4:
		return "Enter the 4-letter room code."
	_start("join", clean, opts)
	return ""


## A match against bots on this machine. opts: name, animal, bots (1–3).
func quick_match(opts: Dictionary) -> void:
	leave()
	_bots_wanted = clampi(int(opts.get("bots", 1)), 1, Rules.MAX_PLAYERS - 1)
	_name = String(opts.get("name", ""))
	_animal = String(opts.get("animal", Rules.DEFAULT_ANIMAL))
	_pending = "create"
	_local_pid = _spawn_local_server(local_port)
	if _local_pid < 0:
		failed.emit("Could not start a local match.")
		return
	_host = "127.0.0.1"
	_port = local_port
	_tries = CONNECT_TRIES
	status_changed.emit("Setting up the training ground…")
	_try_connect()


## Leaves the Room and the server (and stops a local one).
func leave() -> void:
	_pending = ""
	_bots_wanted = 0
	_in_room = false
	_tries = 0
	Net.leave()
	if _local_pid >= 0:
		OS.kill(_local_pid)
		_local_pid = -1


## After a match: ready (or not) for another with the same group and settings.
func vote_rematch(on: bool) -> void:
	if _connected():
		Net.vote_rematch.rpc_id(1, on)


## Ends the running match for the whole Room, back to fighter select.
func end_match() -> void:
	if _connected():
		Net.end_match.rpc_id(1)


## Whether this is a quick match on this machine (no code to share).
func is_local() -> bool:
	return _local_pid >= 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _local_pid >= 0:
			OS.kill(_local_pid)
			_local_pid = -1


func _start(action: String, code: String, opts: Dictionary) -> void:
	leave()
	_pending = action
	_code = code
	_name = String(opts.get("name", ""))
	_animal = String(opts.get("animal", Rules.DEFAULT_ANIMAL))
	var where := String(opts.get("address", address)).strip_edges()
	if where != "":
		address = where
	_host = address
	_port = Rules.DEFAULT_PORT
	if _host.contains(":"):
		_port = int(_host.get_slice(":", 1))
		_host = _host.get_slice(":", 0)
	if port_override > 0:
		_port = port_override
	_tries = 1
	_try_connect()


func _try_connect() -> void:
	_tries -= 1
	Net.leave()
	var err := Net.join(_host, _port)
	if err != OK:
		_pending = ""
		failed.emit("Could not connect: %s" % error_string(err))
		return
	status_changed.emit("Connecting to %s:%d…" % [_host, _port])


func _on_connected() -> void:
	if _pending == "":
		return
	if _pending == "create":
		Net.create_room.rpc_id(1, _name, _animal)
	else:
		Net.join_room.rpc_id(1, _code, _name, _animal)
	_pending = ""
	status_changed.emit("Connected.")


func _on_connection_failed() -> void:
	if _tries > 0 and _pending != "":
		get_tree().create_timer(RETRY_WAIT).timeout.connect(func() -> void:
			if _pending != "" and _tries > 0:
				_try_connect())
		return
	_pending = ""
	failed.emit("Could not reach the server.")


func _on_server_disconnected() -> void:
	_in_room = false
	disconnected.emit()


func _on_room_state(data: Dictionary) -> void:
	_in_room = true
	# A quick match fills its new Room with bots, one per state, until it has them all.
	if _bots_wanted > 0 and String(data.get("phase", "")) == "lobby":
		_bots_wanted -= 1
		Net.add_bot.rpc_id(1)


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Starts this same game as a headless server on `port`, watching this
## process so it closes with it. Returns its pid, or -1.
func _spawn_local_server(port: int) -> int:
	var args: PackedStringArray = ["--headless"]
	if not OS.has_feature("template"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--server", "--port", str(port), "--parent-pid", str(OS.get_process_id()),
		"--playtest-log", "user://local_playtest_log.jsonl"])
	return OS.create_process(OS.get_executable_path(), args)
