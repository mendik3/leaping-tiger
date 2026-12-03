extends RefCounted
## Tea House Roof: sloped tiles. Run through tests/test_rules.gd.

const ID := "tea_house_roof"

var t: RuleTests


func test_roof_drift_direction_and_strength() -> void:
	print("tea house roof: the slope pushes toward the low edge")
	var hz := Hazard.make(ID)
	t.check(hz.drift(Vector3.ZERO) == Vector2.ZERO, "no drift on the ridge")
	t.check(hz.drift(Vector3(Rules.ROOF_RIDGE_HALF_WIDTH * 0.9, 0, 4)) == Vector2.ZERO,
		"no drift anywhere on the flat ridge cap")
	var right := hz.drift(Vector3(5, 0, 0))
	var left := hz.drift(Vector3(-5, 0, 0))
	t.check(right.is_equal_approx(Vector2(Rules.ROOF_DRIFT, 0)), "right half: full drift toward +x (%s)" % right)
	t.check(left.is_equal_approx(Vector2(-Rules.ROOF_DRIFT, 0)), "left half: full drift toward -x (%s)" % left)
	t.check(hz.drift(Vector3(5, 0, -6)).is_equal_approx(right), "drift does not depend on z (along the ridge)")
	var near := hz.drift(Vector3(Rules.ROOF_RIDGE_HALF_WIDTH + Rules.ROOF_DRIFT_RAMP * 0.5, 0, 0)).x
	t.check(near > 0.0 and near < Rules.ROOF_DRIFT, "drift eases in just below the ridge (%.2f)" % near)
	t.check(Rules.ROOF_DRIFT < float(Rules.archetype("heavy")["speed"]) * Rules.CHARGE_MOVE_MULT,
		"drift is slower than the slowest charging walk")
	t.done()


func test_roof_idle_fighter_slides_off() -> void:
	print("tea house roof: a fighter standing still drifts off the low edge")
	# Fighter 2 waits on the ridge, where nothing pushes.
	var sim := t.fight_on(ID, Vector3(1, 0, 0), Vector3(0, 0, 5))
	var f: Fighter = sim.fighters[1]
	for i in Rules.TICK_RATE:
		sim.step({})
	t.check(f.pos.x > 1.5 and is_equal_approx(f.pos.z, 0.0), "after 1s it has drifted toward +x (x = %.2f)" % f.pos.x)
	for i in Rules.TICK_RATE * 8:
		sim.step({})
	t.check(sim.ringout_times.has(1), "left idle long enough, it rings out")
	t.check(not sim.ringout_times.has(2), "the fighter on the ridge stays put")
	t.check((sim.fighters[2] as Fighter).pos.is_equal_approx(Vector3(0, 0, 5)), "ridge fighter did not move")

	var sim2 := t.fight_on(ID, Vector3(-2, 0, 0), Vector3(0, 0, 5))
	for i in Rules.TICK_RATE:
		sim2.step({})
	t.check((sim2.fighters[1] as Fighter).pos.x < -3.0, "on the left half it drifts toward -x")
	t.done()


func test_roof_walking_uphill_makes_progress() -> void:
	print("tea house roof: walking uphill still makes progress")
	var hz := Hazard.make(ID)
	var heavy := t.fighter("heavy", Vector3(6, 0, 0))
	for i in Rules.TICK_RATE:
		heavy.step(t.frame(Vector2(-1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
	var climbed := 6.0 - heavy.pos.x
	var expected: float = float(Rules.archetype("heavy")["speed"]) - Rules.ROOF_DRIFT
	t.check(absf(climbed - expected) < 0.05, "heavy climbs %.2f m in 1s (walk minus drift %.2f)" % [climbed, expected])
	var charging := t.fighter("heavy", Vector3(6, 0, 0))
	for i in Rules.TICK_RATE:
		charging.step(t.frame(Vector2(-1, 0), Vector2(-1, 0), true), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(charging.state == Fighter.State.CHARGING and charging.pos.x < 5.5,
		"heavy still climbs while charging a swing (x = %.2f)" % charging.pos.x)
	var down := t.fighter("heavy", Vector3(2, 0, 0))
	for i in Rules.TICK_RATE:
		down.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(down.pos.x - 2.0 > float(Rules.archetype("heavy")["speed"]), "walking downhill is faster than on flat ground")
	t.done()


func test_roof_parry_still_slides() -> void:
	print("tea house roof: a parrying fighter slides like a standing one")
	var hz := Hazard.make(ID)
	var standing := t.fighter("medium", Vector3(5, 0, 0))
	var parrying := t.fighter("medium", Vector3(5, 0, 0))
	parrying.step(t.frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, Rules.ARENA_RADIUS, hz)
	standing.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(parrying.state == Fighter.State.PARRY, "tapping parry enters PARRY")
	for i in 15:
		parrying.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
		standing.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(parrying.state == Fighter.State.PARRY and parrying.pos.x > 5.4,
		"still parrying and slid downhill (x = %.2f)" % parrying.pos.x)
	# The tick parry is pressed skips drift (it enters PARRY instead of walking).
	t.check(absf(parrying.pos.x - standing.pos.x) <= Rules.ROOF_DRIFT * Rules.DT + 0.001,
		"same slide as standing still, within one tick (%.2f vs %.2f)" % [parrying.pos.x, standing.pos.x])
	t.done()


func test_roof_prediction_replay_on_slope() -> void:
	print("tea house roof: client replay matches the server on the slope")
	var inputs := t.random_inputs(120, 11)
	for start: Vector3 in [Vector3(4, 0, -2), Vector3(-3, 0, 3), Vector3(0.2, 0, 0)]:
		var hz := Hazard.make(ID)
		var server := t.fighter("heavy", start)
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
			if i == 49:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "heavy"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(ID)
		client_hz.apply_array(hz.to_array())
		for i in range(50, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"from %s: replayed state equals server state" % start)
	t.done()
