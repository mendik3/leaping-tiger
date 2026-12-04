extends RefCounted
## Hot Spring: steam vents that erupt on a timer and lift fighters.

const HotSpring := preload("res://scripts/shared/hazards/hot_spring.gd")
const ID := "hot_spring"

var t: RuleTests


# --- helpers ----------------------------------------------------------------

func vent_pos(i: int) -> Vector3:
	var v: Vector2 = Rules.HS_VENTS[i]
	return Vector3(v.x, 0.0, v.y)


## A spot on the arena that is over no vent.
func dry_spot() -> Vector3:
	return Vector3(0.0, 0.0, 6.5)


## Steps the round with idle inputs until fight_time reaches `until`.
## Returns every event seen on the way.
func run_until(sim: RoundSim, until: float) -> Array:
	var seen: Array = []
	var inputs := {1: t.frame()}
	# A finished round stops the clock, so also stop at the end of the round.
	while sim.fight_time < until - 0.0001 and sim.phase == RoundSim.Phase.FIGHT:
		sim.step(inputs)
		seen.append_array(sim.events)
	return seen


func lifts_of(events: Array, id: int) -> int:
	var n := 0
	for ev: Dictionary in events:
		if String(ev["t"]) == "steam_lift" and int(ev["id"]) == id:
			n += 1
	return n


# --- tests ------------------------------------------------------------------

func test_hot_spring_vent_lifts_fighter_on_it() -> void:
	print("hot spring: an erupting vent lifts the fighter on it, not one elsewhere")
	var sim := t.fight_on(ID, vent_pos(0), dry_spot())
	var start := HotSpring.first_eruption(0)
	var events := run_until(sim, start + 2.0 * Rules.DT)
	var on: Fighter = sim.fighters[1]
	var off: Fighter = sim.fighters[2]
	t.check(on.state == Fighter.State.KNOCKBACK and on.pos.y > 0.0, "fighter on the vent is in the air")
	t.check(lifts_of(events, 1) == 1, "one steam_lift event for it")
	t.check(off.state == Fighter.State.NORMAL and is_zero_approx(off.pos.y), "fighter off the vents stays put")
	t.check(lifts_of(events, 2) == 0, "no steam_lift for the other fighter")
	var steam := events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == "steam")
	t.check(steam.size() == 1 and int(steam[0]["v"]) == 0, "one steam event, for vent 0")
	t.done()


func test_hot_spring_warning_does_nothing() -> void:
	print("hot spring: bubbling before an eruption is only a warning")
	var sim := t.fight_on(ID, vent_pos(0), dry_spot())
	var start := HotSpring.first_eruption(0)
	var warned := 0
	var moved := false
	while sim.fight_time < start - 0.5 * Rules.DT and sim.phase == RoundSim.Phase.FIGHT:
		sim.step({})
		if HotSpring.warning(0, sim.fight_time) >= 0.0:
			warned += 1
		var f: Fighter = sim.fighters[1]
		if f.state != Fighter.State.NORMAL or not f.pos.is_equal_approx(vent_pos(0)):
			moved = true
	t.check(warned >= int(Rules.HS_WARN * Rules.TICK_RATE) - 1, "the vent warns for about HS_WARN (%d ticks)" % warned)
	t.check(not moved, "nobody is lifted while it only bubbles")
	t.check(not HotSpring.is_erupting(0, start - 0.5), "not erupting half a second before")
	t.check(HotSpring.warning(0, start - 0.5) > 0.4 and HotSpring.warning(0, start - 0.5) < 0.6,
		"warning progress is halfway half a second before")
	t.done()


func test_hot_spring_schedule_is_pure_and_staggered() -> void:
	print("hot spring: the schedule is a pure function of fight_time, one vent at a time")
	var n := Rules.HS_VENTS.size()
	var overlap := false
	var repeats := true
	var counts: Array[int] = []
	counts.resize(n)
	var prev: Array[bool] = []
	prev.resize(n)
	var tick := 0
	var ft := 0.0
	while ft < 60.0:
		tick += 1
		ft = tick * Rules.DT
		var erupting := 0
		for i in n:
			var e := HotSpring.is_erupting(i, ft)
			if e:
				erupting += 1
			if e and not prev[i]:
				counts[i] += 1
			prev[i] = e
			# Mid-tick, away from float rounding at the exact edges.
			var mid := ft - 0.5 * Rules.DT
			if mid >= HotSpring.first_eruption(i) and HotSpring.is_erupting(i, mid) != HotSpring.is_erupting(i, mid + Rules.HS_PERIOD):
				repeats = false
		if erupting > 1:
			overlap = true
	t.check(not overlap, "never two vents erupt at once")
	t.check(repeats, "every vent repeats exactly each HS_PERIOD")
	var expect := int((60.0 - Rules.HS_FIRST) / Rules.HS_PERIOD)
	var even := true
	for c in counts:
		if c < expect or c > expect + 1:
			even = false
	t.check(even, "each vent erupts once per period over a minute (%s)" % str(counts))
	t.check(not HotSpring.is_erupting(0, 0.0) and HotSpring.warning(0, 0.0) < 0.0,
		"quiet at the start of the fight")

	# Two separate rounds see exactly the same eruptions and lifts.
	var a := t.fight_on(ID, vent_pos(1), vent_pos(2))
	var b := t.fight_on(ID, vent_pos(1), vent_pos(2))
	var same := true
	for i in int(20.0 * Rules.TICK_RATE):
		a.step({})
		b.step({})
		if str(a.events) != str(b.events):
			same = false
	t.check(same, "two rounds produce the same hazard events tick for tick")
	t.done()


func test_hot_spring_lift_is_up_with_a_little_outward() -> void:
	print("hot spring: lift goes mostly up, a little outward")
	var mid := t.fight_on(ID, vent_pos(2), dry_spot())
	var mf: Fighter = mid.fighters[1]
	mf.set_animal("rabbit")  # lightest, flies furthest
	mf.pos = Vector3(Rules.HS_VENT_RADIUS - 0.05, 0.0, 0.0)
	run_until(mid, HotSpring.first_eruption(2) + 2.0 * Rules.DT)
	t.check(mf.state == Fighter.State.KNOCKBACK and mf.vel.y > absf(mf.vel.x) * 2.0, "mostly upward")
	run_until(mid, mid.fight_time + 2.0)
	t.check(mf.is_in() and Vector2(mf.pos.x, mf.pos.z).length() > Rules.HS_VENT_RADIUS,
		"the middle vent pushes outward but never rings anyone out")

	var ring := t.fight_on(ID, vent_pos(0), dry_spot())
	var rf: Fighter = ring.fighters[1]
	var r0 := Vector2(rf.pos.x, rf.pos.z).length()
	run_until(ring, HotSpring.first_eruption(0) + 2.0)
	t.check(rf.is_in() and Vector2(rf.pos.x, rf.pos.z).length() > r0 + 0.75,
		"from an outer vent's centre, a heavy fighter drifts outward but stays in")

	var light := t.fight_on(ID, vent_pos(0), dry_spot())
	var lf: Fighter = light.fighters[1]
	lf.set_animal("rabbit")
	run_until(light, HotSpring.first_eruption(0) + 2.0)
	t.check(lf.is_in(), "even a light fighter at an outer vent's centre stays in")

	var edge := t.fight_on(ID, vent_pos(0), dry_spot())
	var ef: Fighter = edge.fighters[1]
	ef.set_animal("rabbit")
	var out := Vector2(Rules.HS_VENTS[0]).normalized() * (Rules.HS_VENT_RADIUS - 0.05)
	ef.pos += Vector3(out.x, 0.0, out.y)
	run_until(edge, HotSpring.first_eruption(0) + 2.0)
	t.check(ef.is_in() and Vector2(ef.pos.x, ef.pos.z).length() > Rules.ARENA_RADIUS - 1.0,
		"a light fighter on the outer edge of an outer vent is thrown to the very rim, but stays in")
	t.done()


func test_hot_spring_dodge_air_and_once() -> void:
	print("hot spring: dodging and airborne fighters pass over; a standing one is caught once per eruption")
	var start := HotSpring.first_eruption(0)
	var sim := t.fight_on(ID, vent_pos(0) + Vector3(-1.0, 0, 0), dry_spot())
	run_until(sim, start - 3.0 * Rules.DT)
	var f: Fighter = sim.fighters[1]
	# Dodge right across the vent while it erupts.
	var seen: Array = []
	var dodge := {1: t.frame(Vector2(1, 0), Vector2.ZERO, false, true)}
	for i in 8:
		sim.step(dodge if i < 3 else {})
		seen.append_array(sim.events)
		if f.state != Fighter.State.DODGE:
			break
	t.check(lifts_of(seen, 1) == 0, "a dodging fighter is not lifted")

	var air := t.fight_on(ID, vent_pos(0), dry_spot())
	run_until(air, start - Rules.DT)
	var af: Fighter = air.fighters[1]
	af.launch(Vector3(0, 12, 0))
	af.pos.y = 1.0
	var air_events := run_until(air, start + Rules.HS_ERUPT * 0.5)
	t.check(lifts_of(air_events, 1) == 0, "a fighter flying over the vent is not lifted again")

	var standing := t.fight_on(ID, vent_pos(0), dry_spot())
	var stand_events := run_until(standing, start + Rules.HS_ERUPT + Rules.DT)
	t.check(lifts_of(stand_events, 1) == 1, "a standing fighter is caught once per eruption")
	t.done()


func test_hot_spring_vents_in_sudden_death() -> void:
	print("hot spring: only vents still on the shrinking arena matter")
	var final_radius := Rules.SUDDEN_DEATH_MIN_RADIUS
	t.check(HotSpring.vent_active(2, final_radius), "the middle vent survives sudden death")
	t.check(not HotSpring.vent_active(0, final_radius), "an outer vent off the shrunk arena is gone")
	t.check(HotSpring.vent_active(0, Rules.ARENA_RADIUS), "every vent is live at full size")
	var sim := t.fight_on(ID, vent_pos(2), Vector3(0, 0, 2.5))
	var late := Rules.SUDDEN_DEATH_AT + Rules.SUDDEN_DEATH_DURATION
	var k := ceili((late - HotSpring.first_eruption(2)) / Rules.HS_PERIOD)
	sim.fight_time = HotSpring.first_eruption(2) + k * Rules.HS_PERIOD - 0.5
	var events := run_until(sim, sim.fight_time + 0.5 + 2.0 * Rules.DT)
	t.check(sim.arena_radius < Rules.SUDDEN_DEATH_MIN_RADIUS + 0.01, "the arena is fully shrunk")
	t.check(lifts_of(events, 1) == 1, "the middle vent still lifts at the end of sudden death")

	var light := t.fight_on(ID, Vector3(Rules.HS_VENT_RADIUS - 0.05, 0, 0), Vector3(0, 0, 2.5))
	var lf: Fighter = light.fighters[1]
	lf.set_animal("rabbit")
	light.fight_time = sim.fight_time - 0.5 - 2.0 * Rules.DT
	var light_events := run_until(light, light.fight_time + 0.5 + 2.0 * Rules.DT)
	run_until(light, light.fight_time + 2.0)
	t.check(lifts_of(light_events, 1) == 1 and lf.is_in(),
		"a light fighter at the middle vent's edge is lifted but not rung out at the final radius")
	t.done()


## Random inputs that keep a fighter wandering near where it started: slow
## moves and a rare dodge, so it is still around when the vents fire.
func wander_inputs(count: int, seed_value: int) -> Array[InputFrame]:
	var out := t.random_inputs(count, seed_value)
	for i in out.size():
		out[i].move *= 0.35
		out[i].dodge = i % 60 == 0
		# Only an occasional parry tap: random presses would keep it locked.
		out[i].parry = i % 90 == 45
	return out


func test_hot_spring_prediction_replay_matches_server() -> void:
	print("hot spring: client replay of the own fighter matches the server between vent lifts")
	const W := 12
	var windows := 0
	var lifts_total := 0
	var landings := 0
	var ok := true
	# Fighter 1 is put back on vent 2 shortly before each of its eruptions, so
	# every run includes several lifts and the landings after them.
	var period_ticks := roundi(Rules.HS_PERIOD / Rules.DT)
	var reset_tick := roundi(HotSpring.first_eruption(2) / Rules.DT) - 12
	for seed_value in [11, 12, 13]:
		var sim := t.fight_on(ID, vent_pos(2), Vector3(6.5, 0, -2.0))
		var inputs := wander_inputs(600, seed_value)
		var snaps: Array = []  # fighter 1's state before each tick
		var skip: Array[bool] = []  # a vent lift, a reset or a sumo shove: not predictable
		for i in inputs.size():
			# Snapshot first: the reset is not an input, so a replay window must
			# not span it (marked in skip below).
			snaps.append((sim.fighters[1] as Fighter).to_array())
			var reset := i % period_ticks == reset_tick % period_ticks
			if reset:
				(sim.fighters[1] as Fighter).pos = vent_pos(2)
			sim.step({1: inputs[i]})
			var lifted := lifts_of(sim.events, 1) > 0
			if lifted:
				lifts_total += 1
			var a: Fighter = sim.fighters[1]
			var b: Fighter = sim.fighters[2]
			# Bumping a bucket is a server-side shove too.
			skip.append(reset or lifted or Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length() < 2.0
				or _near_bucket(sim, a))
			if sim.phase != RoundSim.Phase.FIGHT:
				break
		snaps.append((sim.fighters[1] as Fighter).to_array())
		var start := 0
		while start + W <= skip.size():
			if not skip.slice(start, start + W).has(true):
				windows += 1
				if int(snaps[start][9]) == Fighter.State.KNOCKBACK:
					landings += 1
				var client := Fighter.new()
				client.set_animal("panda")
				client.apply_array(snaps[start])
				var hz := Hazard.make(ID)
				hz.apply_array(sim.hazard.to_array())
				for i in range(start, start + W):
					client.step(inputs[i], Rules.DT, sim.arena_radius, hz)
				var server := Fighter.new()
				server.set_animal("panda")
				server.apply_array(snaps[start + W])
				if not (client.pos.is_equal_approx(server.pos) and client.state == server.state):
					ok = false
			start += W
	t.check(lifts_total >= 6, "the vents lifted the replayed fighter during the run (%d times)" % lifts_total)
	t.check(landings >= 3, "replay windows that start in the air after a lift (%d)" % landings)
	t.check(windows > 60, "plenty of replay windows (%d)" % windows)
	t.check(ok, "every replay matches the server, landing from a lift included")
	t.done()


## Whether f touches (or nearly touches) one of the buckets.
func _near_bucket(sim: RoundSim, f: Fighter) -> bool:
	var b := sim.hazard.get("buckets") as LooseProps
	for i in b.count():
		if b.is_on(i) and b.pos[i].distance_to(Vector2(f.pos.x, f.pos.z)) < b.radius + f.stat("radius") + 0.3:
			return true
	return false
