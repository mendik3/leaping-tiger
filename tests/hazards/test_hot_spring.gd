extends RefCounted
## Hot Spring: steam vents that burst on a schedule and launch whoever stands
## on them.

const HotSpring := preload("res://scripts/shared/hazards/hot_spring.gd")
const ARENA := "hot_spring"

var t: RuleTests


## Steps the sim and returns how many "vent" events vent i sent meanwhile.
func _run(sim: RoundSim, ticks: int, vent: int) -> int:
	var n := 0
	for k in ticks:
		sim.step({})
		for ev: Dictionary in sim.events:
			if ev.get("t") == "vent" and int(ev.get("i", -1)) == vent:
				n += 1
	return n


func _vent3(i: int) -> Vector3:
	return HotSpring.vent_pos(i)


func test_vent_launches_fighter_once() -> void:
	print("a fighter on a vent is launched once when it bursts")
	var on := _vent3(0) + Vector3(0.3, 0, 0)
	var sim := t.fight_on(ARENA, on, Vector3(0, 0, -3))
	var f: Fighter = sim.fighters[1]
	var burst := HotSpring.next_burst(0, 0.0)
	sim.fight_time = burst - Rules.DT * 0.5
	var fired := _run(sim, 1, 0)
	t.check(fired == 1, "the vent sends one event as it bursts")
	t.check(f.state == Fighter.State.KNOCKBACK, "the fighter on it is launched")
	t.check(is_equal_approx(f.vel.y, Rules.VENT_LAUNCH_UP - Rules.GRAVITY * Rules.DT) or is_equal_approx(f.vel.y, Rules.VENT_LAUNCH_UP),
		"launched upward at VENT_LAUNCH_UP (vel.y %.2f)" % f.vel.y)
	t.check(f.vel.x > 0.0 and absf(f.vel.z) < 0.01, "pushed away from the vent centre")
	var launches := 0
	var was_knockback := true
	var more := 0
	for k in 45:
		sim.step({})
		for ev: Dictionary in sim.events:
			if ev.get("t") == "vent" and int(ev.get("i", -1)) == 0:
				more += 1
		var kb := f.state == Fighter.State.KNOCKBACK
		if kb and not was_knockback:
			launches += 1
		was_knockback = kb
	t.check(more == 0 and launches == 0, "the burst fires once, not every tick of the steam")
	t.check(f.state == Fighter.State.NORMAL and f.is_in(), "the fighter lands on the arena and stands up")
	t.done()


func test_fighter_beside_vent_is_not_launched() -> void:
	print("a fighter beside a vent is not launched")
	var beside := _vent3(0) + Vector3(Rules.VENT_RADIUS + 0.3, 0, 0)
	var sim := t.fight_on(ARENA, beside, Vector3(0, 0, -3))
	var f: Fighter = sim.fighters[1]
	sim.fight_time = HotSpring.next_burst(0, 0.0) - Rules.DT * 0.5
	var fired := _run(sim, 1, 0)
	t.check(fired == 1, "the vent still bursts")
	t.check(f.state == Fighter.State.NORMAL, "the fighter beside it stays on its feet")
	t.done()


func test_dodging_fighter_rides_through() -> void:
	print("a dodging fighter is not launched")
	var sim := t.fight_on(ARENA, _vent3(0), Vector3(0, 0, -3))
	var f: Fighter = sim.fighters[1]
	f.state = Fighter.State.DODGE
	f.state_time = 0.0
	sim.fight_time = HotSpring.next_burst(0, 0.0) - Rules.DT * 0.5
	_run(sim, 1, 0)
	t.check(f.state != Fighter.State.KNOCKBACK, "dodge avoids the burst")
	t.done()


func test_nothing_fires_during_warning() -> void:
	print("nothing fires while a vent is bubbling")
	var sim := t.fight_on(ARENA, _vent3(0), Vector3(0, 0, -3))
	var f: Fighter = sim.fighters[1]
	var burst := HotSpring.next_burst(0, 0.0)
	sim.fight_time = burst - Rules.VENT_WARN_TIME
	var warned := true
	var fired := 0
	while sim.fight_time + Rules.DT < burst - 0.01:
		fired += _run(sim, 1, 0)
		warned = warned and HotSpring.warning(0, sim.fight_time) > 0.0
	t.check(warned, "the vent reports its warning the whole second before the burst")
	t.check(fired == 0, "no vent event during the warning")
	t.check(f.state == Fighter.State.NORMAL, "nobody is launched during the warning")
	t.check(HotSpring.warning(0, burst - Rules.VENT_WARN_TIME - 0.2) < 0.0, "no warning well before it")
	t.check(HotSpring.warning(0, burst + 0.2) < 0.0 and HotSpring.steam(0, burst + 0.2) >= 0.0,
		"after the burst it steams instead of bubbling")
	t.done()


func test_schedule_is_deterministic() -> void:
	print("the vent schedule depends only on fight time")
	var same := true
	for i in HotSpring.vent_count():
		for k in 400:
			var ft := k * 0.37
			same = same and HotSpring.bursts_by(i, ft) == HotSpring.bursts_by(i, ft)
			same = same and HotSpring.warning(i, ft) == HotSpring.warning(i, ft)
			same = same and HotSpring.next_burst(i, ft) == HotSpring.next_burst(i, ft)
	t.check(same, "same fight time, same schedule")
	var a := t.fight_on(ARENA, Vector3(5, 0, 0), Vector3(-5, 0, 0))
	var b := t.fight_on(ARENA, Vector3(5, 0, 0), Vector3(-5, 0, 0))
	var log_a: Array = []
	var log_b: Array = []
	for k in 900:
		a.step({})
		b.step({})
		for ev: Dictionary in a.events:
			if ev.get("t") == "vent":
				log_a.append([k, ev["i"]])
		for ev: Dictionary in b.events:
			if ev.get("t") == "vent":
				log_b.append([k, ev["i"]])
	t.check(log_a == log_b and log_a.size() >= HotSpring.vent_count() * 3,
		"two rounds burst on the same ticks (%d bursts in 30 s)" % log_a.size())
	var periods_ok := true
	for i in HotSpring.vent_count():
		var p := float(Rules.VENT_PERIODS[i])
		periods_ok = periods_ok and p >= 6.0 and p <= 8.0 and float(Rules.VENT_OFFSETS[i]) >= Rules.VENT_WARN_TIME
	t.check(periods_ok, "every vent erupts every 6 to 8 s, first warning after the fight starts")
	t.done()


func test_vents_clear_of_spawn_points() -> void:
	print("no vent sits on a spawn point")
	var n := HotSpring.vent_count()
	t.check(n >= 3 and n <= 5, "3 to 5 vents (%d)" % n)
	var max_r := 0.0
	for arch: String in Rules.ARCHETYPES:
		max_r = maxf(max_r, float(Rules.ARCHETYPES[arch]["radius"]))
	var clear := true
	for players in range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS + 1):
		var sim := RoundSim.new()
		var entries: Array = []
		for p in players:
			entries.append({"id": p + 1, "animal": "panda"})
		sim.setup(entries, ARENA)
		for id in sim.fighters:
			var fp := (sim.fighters[id] as Fighter).pos
			for i in n:
				var d := Vector2(fp.x, fp.z).distance_to(Vector2(_vent3(i).x, _vent3(i).z))
				if d < Rules.VENT_RADIUS + max_r + 0.5:
					clear = false
					print("    vent %d is %.2f m from a spawn of %d players" % [i, d, players])
	t.check(clear, "every spawn point is clear of every vent")
	var inside := true
	for i in n:
		inside = inside and Vector2(_vent3(i).x, _vent3(i).z).length() + Rules.VENT_RADIUS < Rules.ARENA_RADIUS
	t.check(inside, "every vent lies on the arena")
	t.done()


func test_centre_burst_alone_is_no_ringout() -> void:
	print("a burst is dangerous near the edge, not from the middle")
	# Worst case for the centre vent: standing on its rim.
	var sim := t.fight_on(ARENA, _vent3(0) + Vector3(Rules.VENT_RADIUS * 0.95, 0, 0), Vector3(0, 0, -3))
	sim.fight_time = HotSpring.next_burst(0, 0.0) - Rules.DT * 0.5
	_run(sim, 60, 0)
	var f: Fighter = sim.fighters[1]
	var r := Vector2(f.pos.x, f.pos.z).length()
	t.check(f.is_in() and r < Rules.ARENA_RADIUS - 3.0, "launched from the centre vent, lands well inside (r %.1f)" % r)
	# The outer vent nearest the edge, standing on its outer rim.
	var v := _vent3(4)
	var out := Vector3(v.x, 0, v.z).normalized()
	var sim2 := t.fight_on(ARENA, v + out * Rules.VENT_RADIUS * 0.9, Vector3(0, 0, -3))
	sim2.fight_time = HotSpring.next_burst(4, 0.0) - Rules.DT * 0.5
	_run(sim2, 60, 4)
	t.check(not (sim2.fighters[1] as Fighter).is_in(), "launched outward from the rim vent, it rings out")
	t.done()


func test_prediction_replay_matches_server_on_hot_spring() -> void:
	print("client replay matches the server on the Hot Spring, walking over vents")
	var hz := Hazard.make(ARENA)
	t.check(hz.get_script() == HotSpring, "hot_spring loads its own hazard")
	var inputs := t.random_inputs(120, 31)
	var server := t.fighter("heavy", _vent3(0))
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
		if i == 39:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "heavy"
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ARENA)
	client_hz.apply_array(hz.to_array())
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	t.done()
