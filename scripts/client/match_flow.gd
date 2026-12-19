class_name MatchFlow
extends Node
## The one door between the menus and the network: every way into a Room and
## out of it goes through here, on top of the Net API (ADR 0011). Client only.
##
## - host_match: host a Room in this game (Net.host_match); friends join this
##   machine's address;
## - join_match: join by address: a player's hosted Room ("1.2.3.4[:port]"), or
##   with a 4-letter code a Room on a dedicated server ("CODE@1.2.3.4[:port]");
## - create_room: a new Room on the dedicated server at an address (bots, tests);
## - quick_match: host a Room in this game and fill it with bots (played by
##   this game, the host); no other program runs;
## - training: host a training Room in this game with a dummy (ADR 0012);
## - leave: leave the Room (a hosted one closes for everyone);
## - vote_rematch: after a match, ask for another with the same group;
## - end_match: stop the running match for the whole Room (back to fighter select).
##
## Once in a Room the client hears about it through Net.room_state_received;
## Room settings (fighter, Arena, bots, Start) still go straight to Net.

signal status_changed(text: String)  ## progress for the menu's status line
signal failed(text: String)  ## could not get into a Room
signal disconnected  ## the connection dropped after we were in

const LOCAL_PORT := 7787  ## the port a quick match hosts on (clear of the default 7777)
const LOCAL_PORT_TRIES := 8  ## the next ports tried when it is taken

var address := "127.0.0.1"  ## the last host or server address, "host" or "host:port"
var port_override := 0  ## --port: hosting listens on it, and joins without a port go to it
var local_port := LOCAL_PORT  ## --local-port

var _bots_wanted := 0  ## bots still to add to the new Room (quick match)
var _bot_level: String = Rules.BOT_DEFAULT_LEVEL  ## the quick match's bots' level (Rules.BOT_LEVEL_NAMES)
var _dummy_wanted := ""  ## the dummy's mode, once the new Room exists (training)
var _in_room := false
var _local := false


func _ready() -> void:
	Net.room_state_received.connect(_on_room_state)
	Net.connected.connect(func() -> void: status_changed.emit("Connected."))
	Net.disconnected.connect(_on_disconnected)


## Hosts a match in this game; others join it by this machine's address.
## opts: name, animal.
func host_match(opts: Dictionary) -> void:
	_reset()
	var o := _net_opts(opts)
	o["port"] = port_override if port_override > 0 else Rules.DEFAULT_PORT
	var err := Net.host_match(o)
	if err != OK:
		failed.emit("Could not host on port %d (in use?): %s" % [int(o["port"]), error_string(err)])
		return
	status_changed.emit("Hosting on port %d…" % int(o["port"]))


## Joins a match by address: a player's hosted match, or with a code a Room on
## a dedicated server. opts: name, animal, address. Returns "" or why it
## cannot try.
func join_match(code: String, opts: Dictionary) -> String:
	var clean := code.strip_edges().to_upper()
	if clean != "" and clean.length() != 4:
		return "A Room code has 4 letters (leave it empty to join a player's match)."
	if not _take_address(opts):
		return "Enter the host's address."
	_reset()
	var err := Net.join_match("%s@%s" % [clean, address] if clean != "" else address, _net_opts(opts))
	if err != OK:
		failed.emit("Could not connect: %s" % error_string(err))
		return ""
	status_changed.emit("Connecting to %s…" % address)
	return ""


## Makes a new Room on the dedicated server at opts.address. opts: name, animal, address.
func create_room(opts: Dictionary) -> void:
	if not _take_address(opts):
		failed.emit("Enter the server's address.")
		return
	_reset()
	var err := Net.create_room_on(address, _net_opts(opts))
	if err != OK:
		failed.emit("Could not connect: %s" % error_string(err))
		return
	status_changed.emit("Connecting to %s…" % address)


## A match against bots, hosted in this game. opts: name, animal, bots (1–3),
## level (Rules.BOT_LEVEL_NAMES, the same for every bot; default Normal).
func quick_match(opts: Dictionary) -> void:
	if not _host_local(opts):
		return
	_bots_wanted = clampi(int(opts.get("bots", 1)), 1, Rules.MAX_PLAYERS - 1)
	var level := String(opts.get("level", Rules.BOT_DEFAULT_LEVEL))
	_bot_level = level if Rules.BOT_LEVEL_NAMES.has(level) else Rules.BOT_DEFAULT_LEVEL
	status_changed.emit("Setting up the training ground…")


## Training against a dummy, hosted in this game. opts: name, animal, dummy
## (one of Rules.DUMMY_MODES).
func training(opts: Dictionary) -> void:
	if not _host_local(opts):
		return
	var mode := String(opts.get("dummy", Rules.DUMMY_MODES[0]))
	_dummy_wanted = mode if Rules.DUMMY_MODES.has(mode) else Rules.DUMMY_MODES[0]
	status_changed.emit("Setting up the courtyard…")


## Hosts a Room in this game on the first free local port. Returns whether it did.
func _host_local(opts: Dictionary) -> bool:
	_reset()
	var o := _net_opts(opts)
	var err: Error = ERR_CANT_CREATE
	for i in LOCAL_PORT_TRIES:
		o["port"] = local_port + i
		err = Net.host_match(o)
		if err == OK:
			break
	if err != OK:
		failed.emit("Could not start a local match.")
		return false
	_local = true
	return true


## Leaves the Room (a match this game hosts closes for everyone).
func leave() -> void:
	_reset()
	Net.leave()


## After a match: ready (or not) for another with the same group and settings.
func vote_rematch(on: bool) -> void:
	Net.vote_rematch(on)


## Ends the running match for the whole Room, back to fighter select.
func end_match() -> void:
	Net.end_match()


## Whether this is a quick match on this machine (no code to share).
func is_local() -> bool:
	return _local


func _reset() -> void:
	_bots_wanted = 0
	_bot_level = Rules.BOT_DEFAULT_LEVEL
	_dummy_wanted = ""
	_in_room = false
	_local = false


func _net_opts(opts: Dictionary) -> Dictionary:
	var o := {"name": String(opts.get("name", "")), "animal": String(opts.get("animal", Rules.DEFAULT_ANIMAL))}
	if port_override > 0:
		o["port"] = port_override
	return o


func _take_address(opts: Dictionary) -> bool:
	var where := String(opts.get("address", "")).strip_edges()
	if where != "":
		address = where
	return address != ""


func _on_disconnected(text: String) -> void:
	var was_in := _in_room
	_reset()
	if was_in:
		disconnected.emit()
	else:
		failed.emit(text)


func _on_room_state(data: Dictionary) -> void:
	_in_room = true
	# A training Room gets its dummy once it exists.
	if _dummy_wanted != "" and String(data.get("phase", "")) == "lobby":
		Net.set_training(_dummy_wanted)
		_dummy_wanted = ""
	# A quick match fills its new Room with bots, one per state, until it has them all.
	if _bots_wanted > 0 and String(data.get("phase", "")) == "lobby":
		_bots_wanted -= 1
		Net.add_bot(_bot_level)
