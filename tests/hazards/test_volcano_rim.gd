extends RefCounted
## Volcano Rim: lava cracks drain the Balance of fighters standing on them.

const Lava := preload("res://scripts/shared/hazards/volcano_rim.gd")
const ARENA := "volcano_rim"

var t: RuleTests


## A point on the middle of the first piece of the centre crack.
func _on_crack() -> Vector3:
	var crack: Array = Rules.LAVA_CRACKS[0]
	var p: Vector2 = ((crack[0] as Vector2) + (crack[1] as Vector2)) * 0.5
	return Vector3(p.x, 0, p.y)


## A spot well clear of every crack, near the middle of the arena.
func _off_crack() -> Vector3:
	return Vector3(0, 0, 2.5)


## A spot just past the crack's edge, beside the same piece as _on_crack().
func _beside_crack() -> Vector3:
	var crack: Array = Rules.LAVA_CRACKS[0]
	var a: Vector2 = crack[0]
	var b: Vector2 = crack[1]
	var side := (b - a).orthogonal().normalized()
	var p := (a + b) * 0.5 + side * (Rules.LAVA_CRACK_HALF_WIDTH + 0.3)
	return Vector3(p.x, 0, p.y)


func _seconds(sim: RoundSim, secs: float) -> void:
	for i in int(secs * Rules.TICK_RATE):
		sim.step({})


func test_lava_layout_is_sane() -> void:
	print("volcano rim: the crack layout")
	t.check(Hazard.make(ARENA).get_script() == Lava, "the arena loads its lava hazard")
	t.check(Lava.is_on_crack(_on_crack()), "the test spot on a crack is on it")
	t.check(not Lava.is_on_crack(_beside_crack()), "the test spot beside a crack is off it")
	t.check(not Lava.is_on_crack(_off_crack()), "the test spot in the clear is off it")
	var inside := true
	for crack: Array in Rules.LAVA_CRACKS:
		for p: Vector2 in crack:
			inside = inside and p.length() < Rules.ARENA_RADIUS - 1.0
	t.check(inside, "every crack ends at least 1 m inside the rim")
	t.done()


func test_lava_cracks_clear_of_spawn_points() -> void:
	print("volcano rim: cracks are clear of every spawn point")
	var widest := 0.0
	for arch: String in Rules.ARCHETYPES:
		widest = maxf(widest, float(Rules.archetype(arch)["radius"]))
	var margin := Rules.LAVA_CRACK_HALF_WIDTH + widest + 0.5
	for n in range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS + 1):
		var entries: Array = []
		for i in n:
			entries.append({"id": i + 1, "animal": "panda"})
		var sim := RoundSim.new()
		sim.setup(entries, ARENA)
		var nearest := INF
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			nearest = minf(nearest, Lava.distance_to_crack(Vector2(f.pos.x, f.pos.z)))
		t.check(nearest >= margin, "%d players: nearest spawn is %.2f m from a crack (need %.2f)" % [n, nearest, margin])
	t.done()


func test_standing_on_lava_drains_balance() -> void:
	print("volcano rim: standing on a crack drains balance over time")
	var sim := t.fight_on(ARENA, _on_crack(), _off_crack())
	var f: Fighter = sim.fighters[1]
	_seconds(sim, 1.0)
	var after_1s := f.balance
	t.check(after_1s <= Rules.BALANCE_MAX - Rules.LAVA_DRAIN * 0.9, "1 s on a crack drains %.1f" % (Rules.BALANCE_MAX - after_1s))
	_seconds(sim, 2.0)
	t.check(f.balance < after_1s - Rules.LAVA_DRAIN, "it keeps draining (%.1f after 3 s)" % f.balance)
	t.check(f.since_hit < Rules.DT * 1.5, "standing on lava pauses balance recovery like a hit")
	t.check(is_equal_approx((sim.fighters[2] as Fighter).balance, Rules.BALANCE_MAX), "the fighter in the clear is not drained")
	t.done()


func test_standing_beside_lava_is_safe() -> void:
	print("volcano rim: standing beside a crack does not drain")
	var sim := t.fight_on(ARENA, _beside_crack(), _off_crack())
	_seconds(sim, 3.0)
	t.check(is_equal_approx((sim.fighters[1] as Fighter).balance, Rules.BALANCE_MAX), "full balance after 3 s beside a crack")
	t.done()


func test_airborne_over_lava_is_safe() -> void:
	print("volcano rim: a fighter in the air over a crack is not drained")
	var sim := t.fight_on(ARENA, _on_crack(), _off_crack())
	var f: Fighter = sim.fighters[1]
	f.launch(Vector3(0, 12.0, 0))  # straight up: lands back on the crack
	var airborne_ticks := 0
	var drained_in_air := false
	for i in 120:
		sim.step({})
		if f.pos.y <= 0.0:
			break
		airborne_ticks += 1
		drained_in_air = drained_in_air or f.balance < Rules.BALANCE_MAX
	t.check(airborne_ticks > 10, "the fighter was in the air over the crack for %d ticks" % airborne_ticks)
	t.check(not drained_in_air, "no balance lost while in the air")
	t.check(f.balance >= Rules.BALANCE_MAX - Rules.LAVA_PEAK_DRAIN * Rules.DT * 1.01,
		"balance %.2f after the whole jump (at most the landing tick)" % f.balance)
	_seconds(sim, 1.0)
	t.check(f.balance < Rules.BALANCE_MAX - 5.0, "after landing on the crack the drain starts")
	t.done()


func test_knocked_across_lava_costs_little() -> void:
	print("volcano rim: being knocked across a crack barely drains")
	var start := _beside_crack()
	var crack: Array = Rules.LAVA_CRACKS[0]
	var across := ((crack[1] as Vector2) - (crack[0] as Vector2)).orthogonal().normalized() * -1.0
	var sim := t.fight_on(ARENA, start, _off_crack())
	sim.arena_radius = 100.0
	var f: Fighter = sim.fighters[1]
	f.launch(Vector3(across.x * 7.0, 0.0, across.y * 7.0))  # sliding along the ground
	for i in 60:
		sim.step({})
	t.check(not Lava.is_on_crack(f.pos), "the fighter slid right across the crack")
	t.check(f.balance > Rules.BALANCE_MAX - 3.0, "sliding across cost only %.1f balance" % (Rules.BALANCE_MAX - f.balance))
	t.done()


## Horizontal distance fighter 2 travels from a full swing by fighter 1.
func _launch_distance(sim: RoundSim) -> float:
	var target: Fighter = sim.fighters[2]
	var start := target.pos
	var attacker: Fighter = sim.fighters[1]
	var aim := Vector2(target.pos.x - attacker.pos.x, target.pos.z - attacker.pos.z).normalized()
	sim.arena_radius = 100.0
	for i in 40:
		sim.step({1: t.frame(Vector2.ZERO, aim, true)})
	sim.step({1: t.frame(Vector2.ZERO, aim, false)})
	if target.state != Fighter.State.KNOCKBACK:
		return 0.0
	for i in 300:
		sim.step({})
		if target.state == Fighter.State.NORMAL:
			break
	return Vector2(target.pos.x - start.x, target.pos.z - start.z).length()


func test_drained_fighter_flies_further() -> void:
	print("volcano rim: a fighter drained by lava is launched further")
	var spot := _on_crack()
	var crack: Array = Rules.LAVA_CRACKS[0]
	var side := ((crack[1] as Vector2) - (crack[0] as Vector2)).orthogonal().normalized()
	var attacker := spot + Vector3(side.x, 0, side.y) * 1.6
	# Fighter 2 waits on the crack, then fighter 1 swings at it.
	var lava := t.fight_on(ARENA, attacker, spot)
	_seconds(lava, 3.0)
	var drained := (lava.fighters[2] as Fighter).balance
	var d_lava := _launch_distance(lava)
	# The same swing on the plain dojo, where nothing drained the target.
	var plain := t.fight_on("dojo", attacker, spot)
	_seconds(plain, 3.0)
	var d_plain := _launch_distance(plain)
	t.check(drained < Rules.BALANCE_MAX * 0.6, "3 s on the crack left %.0f balance" % drained)
	t.check(d_plain > 0.5, "the swing launched the fresh fighter %.1f m" % d_plain)
	t.check(d_lava > d_plain * 1.3, "drained fighter flew %.1f m vs %.1f m fresh" % [d_lava, d_plain])
	t.done()


func test_lava_pulse_is_timed_and_stronger_at_peak() -> void:
	print("volcano rim: the pulse follows fight_time and drains more at its peak")
	var period := Rules.LAVA_PULSE_PERIOD
	t.check(is_equal_approx(Lava.drain_rate(0.0), Rules.LAVA_DRAIN), "low point drains %.0f/s" % Rules.LAVA_DRAIN)
	t.check(is_equal_approx(Lava.drain_rate(period * 0.5), Rules.LAVA_PEAK_DRAIN), "peak drains %.0f/s" % Rules.LAVA_PEAK_DRAIN)
	t.check(is_equal_approx(Lava.pulse(1.3), Lava.pulse(1.3 + period * 3.0)), "the pulse repeats every period")
	var a := t.fight_on(ARENA, _on_crack(), _off_crack())
	var b := t.fight_on(ARENA, _on_crack(), _off_crack())
	b.fight_time = period * 0.5 - 0.5  # one second around the peak
	_seconds(a, 1.0)
	_seconds(b, 1.0)
	var lost_low := Rules.BALANCE_MAX - (a.fighters[1] as Fighter).balance
	var lost_peak := Rules.BALANCE_MAX - (b.fighters[1] as Fighter).balance
	t.check(lost_peak > lost_low * 1.5, "1 s at the peak drains %.1f vs %.1f at the low" % [lost_peak, lost_low])
	t.done()


func test_lava_event_once_per_step_on() -> void:
	print("volcano rim: one lava event when a fighter steps onto a crack")
	var start := _beside_crack()
	var sim := t.fight_on(ARENA, start, _off_crack())
	var f: Fighter = sim.fighters[1]
	var p := _on_crack()
	var toward := Vector2(p.x - start.x, p.z - start.z).normalized()
	var events := 0
	for i in 60:
		var walk := toward if not Lava.is_on_crack(f.pos) and events == 0 else Vector2.ZERO
		sim.step({1: t.frame(walk)})
		for ev: Dictionary in sim.events:
			if ev.get("t") == "lava" and int(ev["id"]) == 1:
				events += 1
	t.check(Lava.is_on_crack(f.pos), "the fighter walked onto the crack and stayed")
	t.check(events == 1, "exactly one lava event in 2 s on the crack (got %d)" % events)
	t.done()


func test_prediction_replay_matches_server_on_volcano_rim() -> void:
	print("volcano rim: client replay matches the server while walking over cracks")
	var inputs := t.random_inputs(90, 11)
	var server := t.fight_on(ARENA, _on_crack(), Vector3(0, 0, -7.0))
	var f: Fighter = server.fighters[1]
	var snapshot: Array = []
	var hz_state: Array = []
	for i in inputs.size():
		server.step({1: inputs[i]})
		if i == 39:
			snapshot = f.to_array()
			hz_state = server.hazard.to_array()
	var client := Fighter.new()
	client.archetype = f.archetype
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ARENA)
	client_hz.apply_array(hz_state)
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, server.arena_radius, client_hz)
	t.check(client.pos.is_equal_approx(f.pos) and client.state == f.state,
		"replayed position and state equal the server's")
	t.done()
