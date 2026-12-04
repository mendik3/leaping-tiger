extends RefCounted
## Volcano Rim: lava cracks drain the balance of fighters standing on them.

const VolcanoRim := preload("res://scripts/shared/hazards/volcano_rim.gd")
const ID := "volcano_rim"

var t: RuleTests


## The middle of the first crack's second segment, and the unit vector across it.
func _crack_spot() -> Vector3:
	var crack: Array = Rules.VOLCANO_CRACKS[0]
	var mid: Vector2 = ((crack[1] as Vector2) + (crack[2] as Vector2)) * 0.5
	return Vector3(mid.x, 0, mid.y)


func _across() -> Vector2:
	var crack: Array = Rules.VOLCANO_CRACKS[0]
	return ((crack[2] as Vector2) - (crack[1] as Vector2)).normalized().orthogonal()


## A spot well away from every crack, for the fighter that is not under test.
const AWAY := Vector3(-5, 0, -5)


func test_volcano_crack_data_is_sane() -> void:
	print("volcano rim: cracks sit inside the disc and miss every spawn spot")
	var ok_inside := true
	for crack: Array in Rules.VOLCANO_CRACKS:
		for p: Vector2 in crack:
			ok_inside = ok_inside and p.length() < Rules.ARENA_RADIUS - 0.5
	t.check(ok_inside, "every crack point is inside the arena")
	var ok_spawn := true
	for n in range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS + 1):
		var sim := RoundSim.new()
		var entries: Array = []
		for i in n:
			entries.append({"id": i + 1, "animal": "tiger"})
		sim.setup(entries, ID)
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			ok_spawn = ok_spawn and VolcanoRim.crack_distance(Vector2(f.pos.x, f.pos.z)) > 1.5
	t.check(ok_spawn, "no fighter spawns within 1.5 m of a crack")
	t.check(VolcanoRim.crack_distance(Vector2(AWAY.x, AWAY.z)) > 2.0, "the test's away spot is off the cracks")
	t.done()


func test_volcano_standing_on_crack_drains_at_rate() -> void:
	print("volcano rim: standing on a crack drains balance at the tuned rate")
	var sim := t.fight_on(ID, _crack_spot(), AWAY)
	var f: Fighter = sim.fighters[1]
	t.check(VolcanoRim.on_crack(f.pos), "the test spot is on a crack")
	sim.step({})
	t.check(sim.events.any(func(e: Dictionary) -> bool: return e["t"] == "lava" and e["id"] == 1),
		"stepping onto a crack sends a lava event")
	sim.step({})
	t.check(not sim.events.any(func(e: Dictionary) -> bool: return e["t"] == "lava"), "no repeat lava event while staying on it")
	for i in Rules.TICK_RATE - 2:
		sim.step({})
	var expected := Rules.BALANCE_MAX - Rules.VOLCANO_DRAIN_PER_SEC
	t.check(absf(f.balance - expected) < 0.01, "1 s on a crack: balance %.2f, expected %.2f" % [f.balance, expected])
	var other: Fighter = sim.fighters[2]
	t.check(other.balance == Rules.BALANCE_MAX, "the fighter off the cracks keeps full balance")
	# Lingering ~2.5 s in total takes a fighter to low balance.
	for i in int(1.5 * Rules.TICK_RATE):
		sim.step({})
	t.check(f.balance <= 31.0, "2.5 s on a crack leaves balance low (%.1f)" % f.balance)
	t.done()


func test_volcano_beside_crack_does_not_drain() -> void:
	print("volcano rim: standing beside a crack does not drain")
	var a := _across()
	var beside := _crack_spot() + Vector3(a.x, 0, a.y) * (Rules.VOLCANO_CRACK_HALF_WIDTH + 0.3)
	t.check(not VolcanoRim.on_crack(beside), "the spot beside the crack is off it")
	var sim := t.fight_on(ID, beside, AWAY)
	for i in Rules.TICK_RATE * 2:
		sim.step({})
	t.check((sim.fighters[1] as Fighter).balance == Rules.BALANCE_MAX, "balance stays full beside a crack")
	t.done()


func test_volcano_walking_across_costs_little() -> void:
	print("volcano rim: walking across a crack costs little balance")
	var a := _across()
	var start := _crack_spot() - Vector3(a.x, 0, a.y) * 1.5
	var sim := t.fight_on(ID, start, AWAY)
	var f: Fighter = sim.fighters[1]
	var crossed := false
	for i in Rules.TICK_RATE:
		sim.step({1: t.frame(a)})
		var past := Vector2(f.pos.x, f.pos.z) - Vector2(_crack_spot().x, _crack_spot().z)
		if past.dot(a) > 1.0:
			crossed = true
			break
	t.check(crossed, "the fighter walked across the crack")
	var lost := Rules.BALANCE_MAX - f.balance
	t.check(lost > 0.0 and lost < 8.0, "crossing a crack cost %.1f balance" % lost)
	t.done()


func test_volcano_airborne_not_drained() -> void:
	print("volcano rim: airborne and rung-out fighters are not drained")
	var sim := t.fight_on(ID, _crack_spot(), AWAY)
	var f: Fighter = sim.fighters[1]
	f.launch(Vector3(0, 10, 0))
	for i in 10:
		sim.step({})
	t.check(f.pos.y > Rules.VOLCANO_GROUND_HEIGHT and f.state == Fighter.State.KNOCKBACK, "the fighter is in the air above the crack")
	t.check(f.balance == Rules.BALANCE_MAX, "no drain while airborne")
	for i in 40:
		sim.step({})
	t.check(is_zero_approx(f.pos.y) and f.balance < Rules.BALANCE_MAX, "draining starts again on landing on the crack")
	# Rung out (OUT) or falling over a crack: no drain either.
	var sim2 := t.fight_on(ID, _crack_spot(), _crack_spot())
	var g: Fighter = sim2.fighters[1]
	var h: Fighter = sim2.fighters[2]
	g.eliminate()
	h.state = Fighter.State.FALLING
	sim2.hazard.round_step(sim2)
	t.check(g.balance == Rules.BALANCE_MAX and h.balance == Rules.BALANCE_MAX, "no drain once out or falling")
	t.done()


func test_volcano_pulse_drains_harder() -> void:
	print("volcano rim: cracks flare on a fixed fight-time cycle and drain harder")
	t.check(not VolcanoRim.is_pulsing(0.0) and not VolcanoRim.is_pulsing(Rules.VOLCANO_PULSE_PERIOD - Rules.VOLCANO_PULSE_TIME - 0.01),
		"calm before the flare")
	t.check(VolcanoRim.is_pulsing(Rules.VOLCANO_PULSE_PERIOD - Rules.VOLCANO_PULSE_TIME + 0.01)
		and not VolcanoRim.is_pulsing(Rules.VOLCANO_PULSE_PERIOD + 0.01), "flares at the end of each cycle")
	var sim := t.fight_on(ID, _crack_spot(), AWAY)
	sim.fight_time = Rules.VOLCANO_PULSE_PERIOD - Rules.VOLCANO_PULSE_TIME
	for i in Rules.TICK_RATE:
		sim.step({})
	var expected := Rules.BALANCE_MAX - Rules.VOLCANO_DRAIN_PER_SEC * Rules.VOLCANO_PULSE_MULT
	var f: Fighter = sim.fighters[1]
	t.check(absf(f.balance - expected) < 0.01, "1 s during a flare: balance %.2f, expected %.2f" % [f.balance, expected])
	t.done()


func test_volcano_prediction_replay_matches_server() -> void:
	print("volcano rim: client replay of its own fighter matches the server")
	# The server runs the whole round (with lava drain); the client replays only
	# its own fighter's inputs from a snapshot, as in ADR 0003.
	# The hazard's synced state reaches the client in every snapshot, so it
	# replays each tick with the boulders as they stood (one of them is dashed
	# into and knocked loose during this run, so stops being solid).
	var sim := t.fight_on(ID, _crack_spot(), AWAY)
	var inputs := t.random_inputs(120, 31)
	var snapshot: Array = []
	var hz_states: Array = []
	for i in inputs.size():
		hz_states.append(sim.hazard.to_array())
		sim.step({1: inputs[i]})
		if i == 49:
			snapshot = (sim.fighters[1] as Fighter).to_array()
	var client := Fighter.new()
	client.set_animal("panda")
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ID)
	for i in range(50, inputs.size()):
		client_hz.apply_array(hz_states[i])
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
	var server: Fighter = sim.fighters[1]
	t.check(server.balance < Rules.BALANCE_MAX, "the server fighter lost balance to lava during the run")
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed position and state equal the server's")
	t.done()
