extends Node
## Entry point. One build is both server and client:
##   godot --headless -- --server [--port 7777]   dedicated server
##   godot --headless -- --server --quit-when-empty  ... that quits when its last Room closes (tests)
##   godot                                         game client (menu)
##   godot --headless -- --bot --create|--join CODE  test bot client (on a dedicated server)
##   godot --headless -- --bot --host [--port N]     test bot that hosts a Match itself
##   godot --headless -- --bot --connect IP --join-host  test bot joining a hosting bot
##   godot -- --connect HOST[:PORT]               client, straight to the Play menu
##   godot -- --settings PATH                     client, settings kept in PATH (tests)
## Running headless without --bot starts the server.

const ServerScript := preload("res://scripts/server/server.gd")
const ClientScript := preload("res://scripts/client/client.gd")


func _ready() -> void:
	var opts := parse_args(OS.get_cmdline_user_args())
	Rules.demo_recovery = opts.has("recovery-demo")
	if Rules.demo_recovery:
		opts["animal"] = "duck"
		opts["training"] = "still"
	if opts.has("demo-smash"):
		Rules.demo_smash = true  # debug only: every landed hit is a Smash
	if opts.has("test-holes"):
		Rules.test_holes = true  # debug only: a Room may pick a test hole (--hole proving_ground)
	if opts.has("twist"):
		Rules.demo_twist = String(opts["twist"])  # debug only: every Twist is this one, the first early
	if opts.has("speed"):
		Engine.time_scale = float(opts["speed"])  # tests only: run rounds faster
	var headless := DisplayServer.get_name() == "headless"
	# Whoever hosts a Room (the dedicated server, or a player's game) logs its Rounds.
	var log_opt: Variant = opts.get("playtest-log", PlaytestLog.DEFAULT_PATH)
	PlaytestLog.path = String(log_opt) if log_opt is String else PlaytestLog.DEFAULT_PATH
	if opts.has("server") or (headless and not opts.has("bot")):
		Engine.max_fps = 120  # don't spin the CPU between ticks
		var server: Node = ServerScript.new()
		server.set("quit_when_empty", opts.has("quit-when-empty"))
		add_child(server)
		if not server.start(int(opts.get("port", Rules.DEFAULT_PORT))):
			get_tree().quit(1)
	else:
		if headless:
			Engine.max_fps = 120
		var client: Node = ClientScript.new()
		client.opts = opts
		add_child(client)


## "--key value", "--key=value" and bare "--flag" (true).
static func parse_args(args: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < args.size():
		var a := args[i]
		if a.begins_with("--"):
			var key := a.substr(2)
			if key.contains("="):
				var parts := key.split("=", true, 1)
				out[parts[0]] = parts[1]
			elif i + 1 < args.size() and not args[i + 1].begins_with("--"):
				out[key] = args[i + 1]
				i += 1
			else:
				out[key] = true
		i += 1
	return out
