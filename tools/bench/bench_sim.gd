extends SceneTree
## Headless benchmark of the rollback simulation (ADR 0011): per arena, four
## bot Fighters for `ticks` ticks, timing MatchSim.step, SimState.capture,
## SimState.restore_into, SimState.checksum and MatchSim.snapshot, plus a
## full rollback window (restore NET_ROLLBACK_WINDOW ticks back and simulate
## forward again, saving each tick as RollbackSession does). Also prints a hash
## of every tick's state checksum, so a change can be checked to leave the
## simulation bit-identical.
##   godot --headless --path . --script res://tools/bench/bench_sim.gd [-- --ticks N --reps R]

const KEYS := ["step", "capture", "restore", "checksum", "snapshot", "window"]

var ticks := 1800
var reps := 3


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--ticks" and i + 1 < args.size():
			ticks = int(args[i + 1])
		elif args[i] == "--reps" and i + 1 < args.size():
			reps = int(args[i + 1])
	var animals: Array = Rules.ANIMALS.keys()
	var arenas: Array = Rules.ARENAS.keys()
	var tot := {}
	for k: String in KEYS:
		tot[k] = 0.0
	var all_hash := 0
	print("arena                step_us capt_us rest_us csum_us snap_us window_ms  hash")
	for ai in arenas.size():
		var picks: Array = []
		for k in 4:
			picks.append(animals[(ai * 4 + k) % animals.size()])
		# Record the inputs once: the bots are not part of the rollback cost.
		var rec := _make(picks, arenas[ai], 100 + ai)
		var brains := {}
		for id: int in rec.ids():
			brains[id] = BotBrain.new(ai * 31 + id + 1000)
		var inputs: Array = []
		for i in ticks:
			var p := {}
			for id: int in rec.ids():
				p[id] = (brains[id] as BotBrain).think_in_sim(rec.sim, id).pack()
			inputs.append(p)
			rec.step(_frames(p))
		var best := {}
		for k: String in KEYS:
			best[k] = INF
		var h := 0
		for r in reps:
			var m := _make(picks, arenas[ai], 100 + ai)
			var acc := {}
			for k: String in KEYS:
				acc[k] = 0
			var states: Array = []
			var windows := 0
			h = 0
			for i in ticks:
				var t0 := Time.get_ticks_usec()
				var st := SimState.capture(m)
				var t1 := Time.get_ticks_usec()
				var cs := SimState.checksum(st)
				var t2 := Time.get_ticks_usec()
				acc["capture"] += t1 - t0
				acc["checksum"] += t2 - t1
				h = hash([h, cs])
				states.append(st)
				var t3 := Time.get_ticks_usec()
				m.step(_frames(inputs[i]))
				var t4 := Time.get_ticks_usec()
				acc["step"] += t4 - t3
				m.snapshot(1, m.events)
				var t5 := Time.get_ticks_usec()
				acc["snapshot"] += t5 - t4
				# Restore this tick's start and step it again (the same result).
				SimState.restore_into(m, st)
				acc["restore"] += Time.get_ticks_usec() - t5
				m.step(_frames(inputs[i]))
				# Every 60 ticks: a full rollback window.
				if i % 60 == 59:
					var w0 := Time.get_ticks_usec()
					var from := i + 1 - Rules.NET_ROLLBACK_WINDOW
					SimState.restore_into(m, states[from])
					for k in range(from, i + 1):
						if k > from:
							SimState.capture(m)
						m.step(_frames(inputs[k]))
					acc["window"] += Time.get_ticks_usec() - w0
					windows += 1
			for k: String in KEYS:
				var per: float = float(acc[k]) / (maxi(windows, 1) if k == "window" else ticks)
				best[k] = minf(best[k], per)
		all_hash = hash([all_hash, h])
		print("%-20s %7.1f %7.1f %7.1f %7.1f %7.1f %9.3f  %d" % [arenas[ai], best["step"], best["capture"],
			best["restore"], best["checksum"], best["snapshot"], best["window"] / 1000.0, h])
		for k: String in KEYS:
			tot[k] += best[k]
	var n := float(arenas.size())
	print("%-20s %7.1f %7.1f %7.1f %7.1f %7.1f %9.3f" % ["MEAN", tot["step"] / n, tot["capture"] / n,
		tot["restore"] / n, tot["checksum"] / n, tot["snapshot"] / n, tot["window"] / n / 1000.0])
	print("STATE HASH ", all_hash)
	quit(0)


func _make(picks: Array, arena: String, seed_value: int) -> MatchSim:
	var entries: Array = []
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i], "team": i % 2})
	var m := MatchSim.new()
	m.setup(entries, arena, true, false, seed_value)
	return m


func _frames(packed: Dictionary) -> Dictionary:
	var out := {}
	for id: int in packed:
		out[id] = InputFrame.unpack(int(packed[id]))
	return out
