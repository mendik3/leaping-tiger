extends Node
## Entry point. One build is both server and client:
##   godot --headless -- --server [--port 7777]   dedicated server
##   godot                                         game client (menu)
##   godot --headless -- --bot --create|--join CODE  test bot client
##   godot -- --connect HOST[:PORT]               client, straight to the Play menu
##   godot -- --settings PATH                     client, settings kept in PATH (tests)
## Running headless without --bot starts the server.

const ServerScript := preload("res://scripts/server/server.gd")
const ClientScript := preload("res://scripts/client/client.gd")


func _ready() -> void:
	var opts := parse_args(OS.get_cmdline_user_args())
	if opts.has("demo-smash"):
		Rules.demo_smash = true  # debug only: every landed hit is a Smash
	if opts.has("speed"):
		Engine.time_scale = float(opts["speed"])  # tests only: run rounds faster
	var headless := DisplayServer.get_name() == "headless"
	if opts.has("server") or (headless and not opts.has("bot")):
		Engine.max_fps = 120  # don't spin the CPU between ticks
		var log_opt: Variant = opts.get("playtest-log", PlaytestLog.DEFAULT_PATH)
		PlaytestLog.path = String(log_opt) if log_opt is String else PlaytestLog.DEFAULT_PATH
		var server: Node = ServerScript.new()
		add_child(server)
		server.start(int(opts.get("port", Rules.DEFAULT_PORT)))
		# --parent-pid P: a local server a client started for itself (MatchFlow's
		# quick match) closes when that client is gone.
		if opts.has("parent-pid"):
			server.call("watch_parent", int(opts["parent-pid"]))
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
