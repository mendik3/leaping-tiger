extends RefCounted
## Firecracker String (Twist "firecrackers"): a little Nian runs across the
## arena along a lane, bumping fighters once; the string it lays pops cracker
## by cracker as the fuse spark chases it. Run by tests/test_rules.gd.

var t: RuleTests


## A round with fighters at p1 and p2 and the Firecracker String just begun on
## a lane along x through z = lane_z, from the left edge to the right. A
## single run unless `runs` says otherwise.
func _string(p1: Vector3, p2: Vector3, lane_z := 0.0, runs := 1) -> RoundSim:
	var sim := t.fight(p1, p2)
	sim.twists.enabled = true
	sim.twists.next_at = 1000.0
	sim.twists.begin(sim, "firecrackers")
	sim.twists.runs_left = runs - 1
	var half := sqrt(sim.arena_radius * sim.arena_radius - lane_z * lane_z)
	sim.twists.set_lane(Vector2(-half, lane_z), Vector2(half, lane_z))
	return sim


## Steps until the twist is over (at most `cap` seconds), collecting events.
func _run_out(sim: RoundSim, cap := 10.0, each := Callable()) -> Array:
	var seen: Array = []
	for i in int(cap * Rules.TICK_RATE):
		if each.is_valid():
			each.call()
		sim.step({})
		seen.append_array(sim.events)
		if sim.twists.kind == "":
			break
	return seen


static func _of(events: Array, t_kind: String, k := "") -> Array:
	var out: Array = []
	for ev: Dictionary in events:
		if String(ev["t"]) == t_kind and (k == "" or String(ev.get("k", "")) == k):
			out.append(ev)
	return out


static func _hits_on(events: Array, id: int) -> int:
	var n := 0
	for ev: Dictionary in _of(events, "hit"):
		if int(ev["to"]) == id:
			n += 1
	return n


func test_lane_is_a_chord_of_the_arena() -> void:
	print("firecrackers: the lane is a chord across the arena, near enough the middle, and differs by seed")
	var ok := true
	var lanes: Array[Vector2] = []
	for s in 6:
		var sim := t.fight(Vector3(-3, 0, 0), Vector3(3, 0, 0))
		sim.twists.enabled = true
		sim.twists.seed_with(77 + s)
		sim.twists.begin(sim, "firecrackers")
		var tw := sim.twists
		var r := sim.arena_radius
		ok = ok and absf(tw.lane_from.length() - r) < 0.01 and absf(tw.lane_to.length() - r) < 0.01
		var mid := (tw.lane_from + tw.lane_to) * 0.5
		ok = ok and mid.length() <= Rules.FC_LANE_OFFSET * r + 0.01
		ok = ok and tw.time_left <= float(Rules.TWISTS["firecrackers"]["time"])
		lanes.append(tw.lane_from)
	t.check(ok, "both ends on the rim, the middle within %.0f%% of the radius" % (Rules.FC_LANE_OFFSET * 100.0))
	t.check(lanes[0].distance_to(lanes[1]) > 0.01, "another seed, another lane")
	# The longest lane (through the middle) still pops its last cracker within the cap.
	var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7))
	var pops := _of(_run_out(sim), "twist_fx", "pop")
	t.check(pops.size() == sim.twists.cracker_count(), "every cracker of the longest string pops (%d)" % pops.size())
	t.done()


func test_nian_bumps_a_fighter_once() -> void:
	print("firecrackers: the Nian bumps a fighter in its lane once, aside and along its run")
	var sim := _string(Vector3(0, 0, 0.3), Vector3(0, 0, -7))
	var f: Fighter = sim.fighters[1]
	var bumps: Array = []
	var knocked := Vector3.ZERO
	var put_back := false
	for i in int(4.0 * Rules.TICK_RATE):
		sim.step({})
		var now := _of(sim.events, "twist_fx", "nian_bump")
		if not now.is_empty() and knocked == Vector3.ZERO:
			knocked = f.vel
		bumps.append_array(now)
		# Struck once: stood back up in the lane ahead of it, it is left alone.
		if not bumps.is_empty() and not put_back and f.state == Fighter.State.NORMAL:
			put_back = true
			f.pos = Vector3(sim.twists.lane_from.x + sim.twists.nian_s() + 2.0, 0, 0)
			f.vel = Vector3.ZERO
	t.check(bumps.size() == 1 and int(bumps[0]["id"]) == 1, "bumped once (%d bumps)" % bumps.size())
	t.check(knocked.z > 0.0 and knocked.x > 0.0, "knocked out of the lane to its own side and along the run")
	t.check(put_back, "and stood back in the lane ahead of it")
	t.check((sim.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "the fighter far from the lane is untouched")
	t.done()


func test_nian_waits_through_the_telegraph() -> void:
	print("firecrackers: during the Telegraph the Nian stands at the edge and bumps nobody")
	var sim := _string(Vector3(-8.4, 0, 0), Vector3(0, 0, -7))
	for i in int(Rules.FC_TELEGRAPH * Rules.TICK_RATE) - 1:
		sim.step({})
	t.check(sim.twists.nian_s() == 0.0 and (sim.fighters[1] as Fighter).state == Fighter.State.NORMAL,
		"not yet off, nobody struck")
	for i in 6:
		sim.step({})
	t.check((sim.fighters[1] as Fighter).state == Fighter.State.KNOCKBACK, "then it sets off and bumps")
	t.done()


func test_crackers_pop_in_order_and_the_twist_ends() -> void:
	print("firecrackers: the crackers pop one by one from the entry end, then the twist ends")
	var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7), 2.0)
	var count := sim.twists.cracker_count()
	var order: Array[int] = []
	var behind := true
	var ended_with_last := false
	for i in int(10.0 * Rules.TICK_RATE):
		sim.step({})
		for ev: Dictionary in _of(sim.events, "twist_fx", "pop"):
			order.append(int(ev["i"]))
			# The spark never overtakes the Nian: a popping cracker was laid long ago.
			behind = behind and sim.twists.nian_s() > sim.twists.cracker_s(int(ev["i"])) + 1.0
			var at := sim.twists.cracker_at(int(ev["i"]))
			behind = behind and is_equal_approx(float(ev["x"]), at.x) and is_equal_approx(float(ev["z"]), at.y)
		if sim.twists.kind == "":
			ended_with_last = order.size() == count and not _of(sim.events, "twist_end").is_empty() \
				and not _of(sim.events, "twist_fx", "pop").is_empty()
			break
	var in_order := order.size() == count
	for k in order.size():
		in_order = in_order and order[k] == k
	t.check(count >= 8, "a string of %d crackers" % count)
	t.check(in_order, "popped 0..%d in order (%s)" % [count - 1, str(order)])
	t.check(behind, "each pops at its own spot, well behind the Nian")
	t.check(ended_with_last, "the twist ends on the tick its last cracker pops")
	t.done()


func test_a_cracker_strikes_a_fighter_once() -> void:
	print("firecrackers: a cracker pops a fighter standing by it, outward, and never twice")
	var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7))
	var tw := sim.twists
	var f: Fighter = sim.fighters[1]
	var spot := tw.cracker_at(5)
	var stepped := false
	var struck_by_5 := false
	var at_most_once := true
	var charge_ok := true
	for i in int(10.0 * Rules.TICK_RATE):
		# Steps onto the string beside cracker 5 after the Nian has gone by.
		if not stepped and tw.nian_s() > tw.cracker_s(5) + 2.0:
			stepped = true
			f.pos = Vector3(spot.x + 0.2, 0, spot.y + 0.35)
		sim.step({})
		var pops := _of(sim.events, "twist_fx", "pop")
		var hits := _hits_on(sim.events, 1)
		at_most_once = at_most_once and hits <= pops.size()  # each pop strikes it at most once
		for ev: Dictionary in _of(sim.events, "hit"):
			charge_ok = charge_ok and is_equal_approx(float(ev["c"]), Rules.FC_POP_CHARGE)
		for ev: Dictionary in pops:
			if int(ev["i"]) == 5:
				struck_by_5 = hits == 1 and f.vel.z > 0.0 and f.vel.x > 0.0
		if tw.kind == "":
			break
	t.check(stepped and struck_by_5, "cracker 5 struck it, pushing it away from the cracker")
	t.check(charge_ok, "struck at the pop's charge")
	t.check(at_most_once, "never struck twice by one pop")
	t.done()


func test_airborne_and_untouchable_fighters_are_spared() -> void:
	print("firecrackers: a fighter in the air, or untouchable, is neither bumped nor popped")
	var sim := _string(Vector3(-2, 0, 0), Vector3(2, 0, 0.2))
	var high: Fighter = sim.fighters[1]
	var safe: Fighter = sim.fighters[2]
	var seen := _run_out(sim, 10.0, func() -> void:
		high.pos.y = Rules.SWING_MAX_HEIGHT_DIFF + 0.5  # jumping over it all
		high.vel = Vector3.ZERO
		safe.respawn_protection = 1.0)
	t.check(_hits_on(seen, 1) == 0, "the fighter in the air is never struck")
	t.check(_hits_on(seen, 2) == 0, "the untouchable one is never struck")
	t.check(not _of(seen, "twist_end").is_empty(), "the twist still ran to its end")
	t.done()


func test_sudden_death_ends_it_early() -> void:
	print("firecrackers: sudden death ends the string at once")
	var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7))
	sim.step({})
	sim.sudden_death = true
	sim.step({})
	t.check(sim.twists.kind == "", "gone")
	t.done()


func test_state_survives_the_snapshot() -> void:
	print("firecrackers: lane, run time and pops survive to_array()/apply_array()")
	var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7), 1.5)
	for i in int(3.0 * Rules.TICK_RATE):
		sim.step({})
	var copy := Twists.new()
	copy.apply_array(sim.twists.to_array())
	var a := sim.twists
	t.check(copy.kind == "firecrackers" and copy.lane_from.is_equal_approx(a.lane_from) and copy.lane_to.is_equal_approx(a.lane_to),
		"the same lane")
	t.check(is_equal_approx(copy.fc_time, a.fc_time) and copy.popped == a.popped and a.popped > 0,
		"the same moment and pops (%d)" % a.popped)
	t.check(is_equal_approx(copy.fuse_s(), a.fuse_s()) and is_equal_approx(copy.nian_s(), a.nian_s()), "so the spark and the Nian are drawn where they are")
	t.done()


func test_a_bot_steps_out_of_the_lane() -> void:
	print("firecrackers: a bot standing in the Nian's lane steps out of it")
	var sim := _string(Vector3(1, 0, 0.3), Vector3(-5, 0, 0.3))
	var brain := BotBrain.new(5)
	var f := brain.think_in_sim(sim, 1)
	t.check(f.move.y > 0.3, "it steps toward its own side of the lane (move %s)" % str(f.move))
	brain.twist_heed = 0.0
	f = brain.think_in_sim(sim, 1)
	t.check(absf(f.move.y) < 0.1, "a bot that heeds nothing just walks at its opponent (move %s)" % str(f.move))
	t.done()


## Rollback (ADR 0011): on every arena, a whole Match with the Firecracker
## String forced mid-fight, bots playing, gives the same checksums on two
## simulations, and a state saved mid-run carries on exactly like the original.
func test_deterministic_on_every_arena() -> void:
	print("firecrackers: deterministic on every arena, saved and restored mid-run")
	var arenas: Array = Rules.ARENAS.keys()
	var differ := 0
	var restored_ok := true
	var popped_all := 0
	for ai in arenas.size():
		var a := _match(String(arenas[ai]), 300 + ai)
		var b := _match(String(arenas[ai]), 300 + ai)
		var brains := {}
		for id: int in a.ids():
			brains[id] = BotBrain.new(ai * 31 + id + 7)
		var started := false
		var saved: Array = []
		var replay: Array[Dictionary] = []
		var sums: Array[int] = []
		var since := -1
		for i in 1200:
			if not started and a.sim.phase == RoundSim.Phase.FIGHT:
				started = true
				since = 0
				for m: MatchSim in [a, b]:
					m.sim.twists.next_at = 1000.0
					m.sim.twists.begin(m.sim, "firecrackers")
			var inp := {}
			for id: int in a.ids():
				inp[id] = (brains[id] as BotBrain).think_in_sim(a.sim, id).pack()
			if since == 45:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			a.step(_frames(inp))
			b.step(_frames(inp))
			if since >= 45 and since < 345:  # spans the turn onto the second run
				replay.append(inp)
				sums.append(_sum(a))
			if since >= 0:
				since += 1
				for ev: Dictionary in a.events:
					if String(ev["t"]) == "twist_end":
						popped_all += 1
			if _sum(a) != _sum(b):
				differ += 1
			if since > 400:
				break
		if saved.is_empty():
			restored_ok = false
			continue
		var c := SimState.restore(saved) as MatchSim
		for i in replay.size():
			c.step(_frames(replay[i]))
			if _sum(c) != sums[i]:
				restored_ok = false
	t.check(differ == 0, "%d arenas, checksums never differ (%d ticks did)" % [arenas.size(), differ])
	t.check(restored_ok, "restored mid-run, it carries on exactly like the original")
	t.check(popped_all >= arenas.size(), "the string ran out on every arena (%d)" % popped_all)
	t.done()


func test_it_runs_twice_coming_back() -> void:
	print("firecrackers: the Nian makes FC_RUNS runs, the next from near where the last left")
	# Over many seeds, so the second lane's random draw can't pass or fail by luck.
	var bad_runs := 0
	var bad_ends := 0
	var bad_side := 0
	for s in 40:
		var sim := _string(Vector3(0, 0, -7), Vector3(0, 0, 7), 0.0, Rules.FC_RUNS)
		var tw := sim.twists
		tw.seed_with(1000 + s)
		var first_exit := tw.lane_to
		var lanes: Array[Vector2] = [tw.lane_from]
		var ends := 0
		for i in int(30.0 * Rules.TICK_RATE):
			sim.step({})
			if tw.kind != "" and not tw.lane_from.is_equal_approx(lanes[-1]):
				lanes.append(tw.lane_from)
			ends += _of(sim.events, "twist_end").size()
			if tw.kind == "":
				break
		if lanes.size() != Rules.FC_RUNS:
			bad_runs += 1
		# A pop that knocks a fighter off ends the Round, and the Twist with it.
		if ends != 1 and sim.phase == RoundSim.Phase.FIGHT:
			bad_ends += 1
		if lanes.size() > 1 and lanes[1].distance_to(first_exit) > lanes[1].distance_to(-first_exit):
			bad_side += 1
	t.check(bad_runs == 0, "%d runs every time (%d seeds didn't)" % [Rules.FC_RUNS, bad_runs])
	t.check(bad_ends == 0, "one twist_end, after the last run (%d seeds didn't)" % bad_ends)
	t.check(bad_side == 0, "the second run starts on the side the first one left by (%d of 40 didn't)" % bad_side)
	t.done()


func _match(arena: String, seed_value: int) -> MatchSim:
	var entries: Array = []
	var animals: Array = Rules.ANIMALS.keys()
	for i in 4:
		entries.append({"id": i + 1, "animal": animals[(seed_value + i) % animals.size()], "team": i % 2})
	var m := MatchSim.new()
	m.setup(entries, arena, true, false, seed_value)
	return m


static func _frames(packed: Dictionary) -> Dictionary:
	var out := {}
	for id: int in packed:
		out[id] = InputFrame.unpack(int(packed[id]))
	return out


static func _sum(m: MatchSim) -> int:
	return SimState.checksum(SimState.capture(m))
