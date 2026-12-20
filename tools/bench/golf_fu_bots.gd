extends SceneTree
## Golf-Fu bot bench: how long each animal's lone bot takes to hole out on
## each hole, and how long four bots take over the whole course as a Match.
## Deterministic (seeded bots), so before/after runs compare like for like.
##   godot --headless --path . --script res://tools/bench/golf_fu_bots.gd -- [--holes a,b] [--match] [--budget S] [--out file.json]
## Prints one line per hole (seconds per animal, INF if not holed in budget)
## and writes JSON {hole: {animal: s}, "match": s} to --out if given.

var budget := 150.0
## Ticks a bot's input takes to reach its fighter, as in a real Room
## (Rules.NET_INPUT_DELAY): the bot thinks on the state it sees now.
var delay := Rules.NET_INPUT_DELAY
## Runs per animal and hole, each starting STAGGER ticks later than the last
## (the bot stands idle meanwhile; not counted), so moving obstacles meet it
## at other times: the mean is less luck.
var reps := 1
const STAGGER := 23


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var holes: Array = Rules.GOLF_FU_COURSES.keys()
	holes.append_array(Rules.GOLF_FU_TEST_COURSES.keys())
	var match_too := false
	var solo_too := true
	var out_path := ""
	for i in args.size():
		if args[i] == "--holes" and i + 1 < args.size():
			holes = Array(args[i + 1].split(","))
		elif args[i] == "--match":
			match_too = true
		elif args[i] == "--match-only":
			match_too = true
			solo_too = false
		elif args[i] == "--budget" and i + 1 < args.size():
			budget = float(args[i + 1])
		elif args[i] == "--reps" and i + 1 < args.size():
			reps = int(args[i + 1])
		elif args[i] == "--delay" and i + 1 < args.size():
			delay = int(args[i + 1])
		elif args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
	var result := {}
	if solo_too:
		for hole: String in holes:
			var row := {}
			var line := "%-22s" % hole
			for animal: String in Rules.ANIMALS:
				var took := 0.0
				for r in reps:
					took += _solo(hole, animal, r * STAGGER) / reps
				row[animal] = took
				line += " %s:%s" % [animal.left(4), "INF" if took == INF else "%.0f" % took]
			result[hole] = row
			print(line)
	if match_too:
		var m := _match()
		result["match"] = m
		print("four-bot match over the course: %.0f s" % m)
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(result, "  "))
	quit(0)


func _solo(hole: String, animal: String, idle := 0) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	for i in idle:
		s.step({})
	var brain := BotBrain.new(1)
	var queue: Array = []
	for i in delay:
		queue.append(InputFrame.new().pack())
	for i in ceili(budget / Rules.DT):
		queue.append(brain.think_in_sim(s, 1).pack())
		s.step({1: InputFrame.unpack(int(queue.pop_front()))})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return s.fight_time - idle * Rules.DT if course.holed else INF


func _match() -> float:
	var m := MatchSim.new()
	var entries: Array = []
	for animal: String in ["panda", "elephant", "mouse", "duck"]:
		entries.append({"id": entries.size() + 1, "animal": animal})
	m.setup(entries, Rules.GOLF_FU_COURSES.keys()[0], false, false, 7, false, 1, false, true)
	var brains := {}
	var queues := {}
	for id: int in m.ids():
		brains[id] = BotBrain.new(id * 7919 + 3)
		queues[id] = []
		for i in delay:
			(queues[id] as Array).append(InputFrame.new().pack())
	var hits := 0
	var charged := 0
	var combos := 0
	var outs := 0
	for i in ceili(1800.0 / Rules.DT):
		var frames := {}
		for id: int in m.ids():
			(queues[id] as Array).append((brains[id] as BotBrain).think_in_sim(m.sim, id).pack())
			frames[id] = InputFrame.unpack(int((queues[id] as Array).pop_front()))
		m.step(frames)
		for ev: Dictionary in m.events:
			if ev.get("t", "") == "hit" and m.ids().has(int(ev.get("to", -1))):
				hits += 1
				charged += 1 if float(ev.get("c", 0.0)) >= 0.5 else 0
			elif ev.get("t", "") == "combo":
				combos += 1
			elif ev.get("t", "") == "ringout":
				outs += 1
			if ev.get("t", "") == "golf_fu_cup":
				print("  hole holed at %.1f s (by %d, fight time %.1f s)" % [m.tick * Rules.DT, int(ev["id"]), m.sim.fight_time])
		if m.finished:
			print("  blows on fighters %d (%d charged half or more), Combo hits %d, Ring-outs %d" % [hits, charged, combos, outs])
			return m.tick * Rules.DT
	return INF
