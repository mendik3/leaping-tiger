extends RefCounted
## Mayhem mode (glossary: Twist): with Twists on, every Twist in turn, back to
## back, one every MAYHEM_EVERY seconds. Run by tests/test_rules.gd.

var t: RuleTests


func test_mayhem_runs_every_twist_in_turn() -> void:
	print("mayhem mode: every Twist in turn, one every MAYHEM_EVERY seconds")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], Rules.DEFAULT_ARENA, true, false, 9)
	m.mayhem = true
	m.use_demo_twist("")
	var seen: Array[String] = []
	var starts: Array[float] = []
	var last := ""
	var n := Rules.TWISTS.size()
	for i in int((Rules.COUNTDOWN + Rules.MAYHEM_FIRST + Rules.MAYHEM_EVERY * n + 2.0) * Rules.TICK_RATE):
		m.step({})
		if m.sim == null or m.sim.phase != RoundSim.Phase.FIGHT:
			continue
		var k := m.sim.twists.kind
		if k != "" and k != last:
			seen.append(k)
			starts.append(m.sim.fight_time)
		last = k
		if seen.size() >= n:
			break
	var distinct := {}
	for k in seen:
		distinct[k] = true
	t.check(seen.size() >= n and distinct.size() == n, "every Twist ran once in the first %d, turns carrying over between rounds (%s)" % [n, ", ".join(seen)])
	t.check(not starts.is_empty() and absf(starts[0] - Rules.MAYHEM_FIRST) < 0.1,
		"the first at MAYHEM_FIRST (%.2f)" % (starts[0] if not starts.is_empty() else -1.0))
	var even := true
	for i in range(1, starts.size()):
		if starts[i] > starts[i - 1]:  # same round (a new round starts its clock again)
			even = even and absf(starts[i] - starts[i - 1] - Rules.MAYHEM_EVERY) < 0.1
	t.check(even, "one every MAYHEM_EVERY seconds (%s)" % str(starts))
	t.done()


func test_mayhem_off_leaves_twists_random() -> void:
	print("mayhem mode off: Twists keep their random gaps")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], Rules.DEFAULT_ARENA, true, false, 9)
	m.use_demo_twist("")
	t.check(m.sim.twists.only == "" and m.sim.twists.next_at == Rules.TWIST_FIRST, "no Twist forced, the first at TWIST_FIRST")
	t.done()
