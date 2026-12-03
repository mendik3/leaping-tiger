extends RefCounted
## Tea House Roof: sloped tiles. The ridge runs along x at z = 0 and each side
## drifts fighters down the slope, toward its eave.

const ARENA := "tea_house_roof"

var t: RuleTests


func _stand(f: Fighter, hz: Hazard, ticks: int, input: InputFrame = null) -> void:
	var inp := input if input != null else t.frame()
	for i in ticks:
		f.step(inp, Rules.DT, Rules.ARENA_RADIUS, hz)


func test_roof_standing_still_drifts_away_from_ridge() -> void:
	print("tea house roof: standing still slides you down the slope")
	var hz := Hazard.make(ARENA)
	var front := t.fighter("medium", Vector3(1, 0, 3))
	var back := t.fighter("medium", Vector3(-1, 0, -3))
	_stand(front, hz, Rules.TICK_RATE)
	_stand(back, hz, Rules.TICK_RATE)
	t.check(front.pos.z > 3.0 + 0.8, "front slope drifts toward +z (z = %.2f after 1s)" % front.pos.z)
	t.check(back.pos.z < -3.0 - 0.8, "back slope drifts toward -z (z = %.2f after 1s)" % back.pos.z)
	t.check(is_equal_approx(front.pos.x, 1.0) and is_equal_approx(back.pos.x, -1.0),
		"drift runs straight down the slope, not along the ridge")
	t.done()


func test_roof_idle_fighter_slides_off_in_a_round() -> void:
	print("tea house roof: a fighter who never moves slides off the eave")
	var sim := t.fight_on(ARENA, Vector3(0, 0, 3), Vector3(0, 0, -0.2))
	for i in 10 * Rules.TICK_RATE:
		sim.step({})
	t.check(sim.ringout_times.has(1), "the idle fighter on the slope is rung out")
	t.check((sim.fighters[2] as Fighter).is_in(), "the fighter on the ridge strip stays in")
	t.done()


func test_roof_brace_stops_drift() -> void:
	print("tea house roof: bracing holds you in place")
	var hz := Hazard.make(ARENA)
	var f := t.fighter("medium", Vector3(2, 0, 5))
	_stand(f, hz, Rules.TICK_RATE, t.frame(Vector2.ZERO, Vector2.ZERO, false, false, true))
	t.check(f.state == Fighter.State.BRACE, "fighter is bracing")
	t.check(f.pos.is_equal_approx(Vector3(2, 0, 5)), "a braced fighter does not drift (at %s)" % f.pos)
	t.done()


func test_roof_uphill_slower_than_downhill() -> void:
	print("tea house roof: walking up the slope is slower than walking down")
	var hz := Hazard.make(ARENA)
	var up := t.fighter("medium", Vector3(0, 0, 4))
	var down := t.fighter("medium", Vector3(0, 0, 4))
	_stand(up, hz, 10, t.frame(Vector2(0, -1)))
	_stand(down, hz, 10, t.frame(Vector2(0, 1)))
	var d_up := 4.0 - up.pos.z
	var d_down := down.pos.z - 4.0
	t.check(d_up > 0.0 and d_down > d_up * 1.3,
		"uphill %.2fm vs downhill %.2fm in 10 ticks" % [d_up, d_down])
	t.done()


func test_roof_ridge_strip_does_not_drift() -> void:
	print("tea house roof: the flat ridge strip has no drift")
	var hz := Hazard.make(ARENA)
	for z: float in [0.0, Rules.ROOF_RIDGE_HALF_WIDTH * 0.9, -Rules.ROOF_RIDGE_HALF_WIDTH * 0.9]:
		var f := t.fighter("heavy", Vector3(-3, 0, z))
		_stand(f, hz, Rules.TICK_RATE)
		t.check(f.pos.is_equal_approx(Vector3(-3, 0, z)), "standing on the ridge at z = %.2f stays put" % z)
	t.done()


func test_roof_drift_never_forces_anyone_off() -> void:
	print("tea house roof: drift grows toward the eave but anyone can still climb")
	var hz := Hazard.make(ARENA)
	var near := hz.drift(Vector3(0, 0, Rules.ROOF_RIDGE_HALF_WIDTH + 0.1)).length()
	var eave := hz.drift(Vector3(0, 0, -Rules.ARENA_RADIUS)).length()
	t.check(near > 0.0 and eave > near, "drift %.2f m/s near the ridge, %.2f m/s at the eave" % [near, eave])
	var slowest := float(Rules.archetype("heavy")["speed"]) * Rules.CHARGE_MOVE_MULT
	t.check(eave < slowest * 0.75, "strongest drift %.2f is well under a charging heavy's %.2f" % [eave, slowest])
	# A heavy charging a swing at the eave still makes it back up.
	var f := t.fighter("heavy", Vector3(0, 0, 8.5))
	f.step(t.frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, Rules.ARENA_RADIUS, hz)
	_stand(f, hz, 10, t.frame(Vector2(0, -1), Vector2.ZERO, true))
	t.check(f.state == Fighter.State.CHARGING and f.pos.z < 8.5, "charging heavy climbs from the eave (z = %.2f)" % f.pos.z)
	t.done()


func test_roof_prediction_replay_matches_server() -> void:
	print("tea house roof: client replay matches the server on the slopes")
	for start: Vector3 in [Vector3(0, 0, 4), Vector3(2, 0, -4), Vector3(-1, 0, 0.3)]:
		var inputs := t.random_inputs(90, 11)
		var sim := t.fight_on(ARENA, start, Vector3(-8, 0, 0))
		var server: Fighter = sim.fighters[1]
		server.archetype = "light"
		var snapshot: Array = []
		var hz_state: Array = []
		for i in inputs.size():
			sim.step({1: inputs[i]})
			if i == 39:
				snapshot = server.to_array()
				hz_state = sim.hazard.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(ARENA)
		client_hz.apply_array(hz_state)
		for i in range(40, inputs.size()):
			client.step(inputs[i], Rules.DT, sim.arena_radius, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"from %s: replayed %s equals server %s" % [start, client.pos, server.pos])
	t.done()
