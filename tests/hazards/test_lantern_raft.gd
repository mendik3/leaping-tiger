extends RefCounted
## Lantern Raft: the rocking deck.

const ID := "lantern_raft"

var t: RuleTests


func _tilt(sim: RoundSim) -> Vector2:
	return Vector2(float(sim.hazard.to_array()[0]), float(sim.hazard.to_array()[1]))


## Runs the hazard's server tick n times without moving anyone.
func _lean(sim: RoundSim, ticks: int) -> void:
	for i in ticks:
		sim.hazard.round_step(sim)


func test_raft_tips_toward_a_lone_fighter_and_caps() -> void:
	print("lantern raft: the deck tips toward a lone fighter, up to a cap")
	var sim := t.fight_on(ID, Vector3(8, 0, 0), Vector3(-5, 0, 0))
	(sim.fighters[2] as Fighter).eliminate()
	check_level(sim, "the deck starts level")
	_lean(sim, 30)
	var early := _tilt(sim)
	_lean(sim, 30)
	var later := _tilt(sim)
	t.check(early.x > 0.0 and is_zero_approx(early.y), "it leans toward the fighter (+x)")
	t.check(later.x > early.x, "the lean grows over time")
	t.check(early.x <= Rules.RAFT_TILT_RATE * 30.0 * Rules.DT + 0.0001, "the lean grows at a limited rate")
	_lean(sim, 600)
	var capped := _tilt(sim)
	t.check(capped.length() <= 1.0 + 0.0001 and capped.length() > 0.99, "it stops at full tilt")
	t.check(is_equal_approx(sim.hazard.drift(Vector3.ZERO).length(), Rules.RAFT_DRIFT_MAX),
		"full tilt drifts at RAFT_DRIFT_MAX")
	t.check(Rules.RAFT_DRIFT_MAX < Rules.archetype("heavy")["speed"] * Rules.CHARGE_MOVE_MULT,
		"full drift is slower than the slowest charging walk")
	t.done()


func check_level(sim: RoundSim, msg: String) -> void:
	t.check(_tilt(sim) == Vector2.ZERO, msg)


func test_raft_heavy_tips_more_than_light() -> void:
	print("lantern raft: a heavy tips the deck more than a light")
	var heavy := t.fight_on(ID, Vector3(0, 0, 4), Vector3(-5, 0, 0))
	(heavy.fighters[2] as Fighter).eliminate()
	var light := t.fight_on(ID, Vector3(0, 0, 4), Vector3(-5, 0, 0))
	(light.fighters[1] as Fighter).archetype = "light"
	(light.fighters[2] as Fighter).eliminate()
	var th: Vector2 = heavy.hazard.target_tilt(heavy)
	var tl: Vector2 = light.hazard.target_tilt(light)
	t.check(th.y > tl.y and tl.y > 0.0, "same spot, the heavy's target lean is larger")
	t.done()


func test_raft_balanced_by_equal_fighters() -> void:
	print("lantern raft: two equal fighters on opposite sides keep it level")
	var sim := t.fight_on(ID, Vector3(5, 0, 0), Vector3(-5, 0, 0))
	for i in 300:
		sim.step({1: t.frame(), 2: t.frame()})
	t.check(_tilt(sim).length() < 0.01, "tilt stays near zero (%s)" % _tilt(sim))
	t.check(sim.phase == RoundSim.Phase.FIGHT, "nobody slid off")
	t.done()


func test_raft_tips_through_the_round() -> void:
	print("lantern raft: round_step runs in the real sim and tips toward the crowd")
	var sim := t.fight_on(ID, Vector3(3, 0, 2), Vector3(3, 0, -2))
	for i in 60:
		sim.step({1: t.frame(), 2: t.frame()})
	var tl := _tilt(sim)
	t.check(tl.x > 0.0 and absf(tl.y) < 0.001, "both on +x: deck leans +x (%s)" % tl)
	t.check((sim.fighters[1] as Fighter).pos.x > 3.0, "idle fighters slide downhill")
	t.done()


func test_raft_drift_pushes_downhill_and_syncs() -> void:
	print("lantern raft: drift pushes downhill and a synced client drifts the same")
	var sim := t.fight_on(ID, Vector3(-3, 0, 6), Vector3(-6, 0, 0))
	(sim.fighters[2] as Fighter).eliminate()
	_lean(sim, 90)
	var server: Hazard = sim.hazard
	var down := _tilt(sim)
	t.check(down.y > 0.0 and down.x < 0.0, "the deck leans toward the fighter")
	var client := Hazard.make(ID)
	client.apply_array(server.to_array())
	var same := true
	for p: Vector3 in [Vector3.ZERO, Vector3(4, 0, -3), Vector3(-8, 0, 1)]:
		same = same and client.drift(p) == server.drift(p)
	t.check(same, "client drift equals server drift exactly")
	t.check(server.drift(Vector3.ZERO).normalized().is_equal_approx(down.normalized()),
		"drift points downhill")
	var a := t.fighter("medium", Vector3(1, 0, 1))
	var b := t.fighter("medium", Vector3(1, 0, 1))
	for i in 30:
		a.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, server)
		b.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, client)
	var moved := Vector2(a.pos.x - 1.0, a.pos.z - 1.0)
	t.check(a.pos == b.pos, "an idle fighter slides to exactly the same spot")
	t.check(moved.normalized().is_equal_approx(down.normalized()) and moved.length() > 0.1,
		"it slid downhill")
	t.done()


func test_raft_prediction_replay_on_tilted_deck() -> void:
	print("lantern raft: client replay matches the server on a tilted deck")
	var sim := t.fight_on(ID, Vector3(6, 0, 3), Vector3(-6, 0, 0))
	(sim.fighters[2] as Fighter).eliminate()
	_lean(sim, 200)
	var hz: Hazard = sim.hazard
	var inputs := t.random_inputs(90, 11)
	var server := t.fighter("light", Vector3(1, 0, 1))
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
		if i == 39:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ID)
	client_hz.apply_array(hz.to_array())
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	t.done()


func test_raft_heavy_can_climb_while_charging() -> void:
	print("lantern raft: a charging heavy can still walk uphill")
	var hz := Hazard.make(ID)
	hz.apply_array([1.0, 0.0])
	var f := t.fighter("heavy", Vector3(5, 0, 0))
	for i in 30:
		f.step(t.frame(Vector2(-1, 0), Vector2(-1, 0), true), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(f.state == Fighter.State.CHARGING, "it is charging")
	t.check(f.pos.x < 5.0 - 0.3, "it still makes headway uphill (x = %.2f)" % f.pos.x)
	t.done()


func test_raft_idle_fighter_slides_off() -> void:
	print("lantern raft: on a fully tipped deck an idle fighter slides to a ring-out")
	var hz := Hazard.make(ID)
	hz.apply_array([0.0, 1.0])
	var f := t.fighter("medium", Vector3(0, 0, 7))
	for i in 240:
		f.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(not f.is_in(), "it fell off the downhill edge")
	t.done()


func test_raft_levels_when_nobody_stands() -> void:
	print("lantern raft: with nobody standing the deck eases back to level")
	var sim := t.fight_on(ID, Vector3(7, 0, 0), Vector3(-6, 0, 0))
	(sim.fighters[2] as Fighter).eliminate()
	_lean(sim, 200)
	var leaning := _tilt(sim).length()
	(sim.fighters[1] as Fighter).eliminate()
	_lean(sim, 30)
	var easing := _tilt(sim).length()
	t.check(easing < leaning and easing > 0.0, "it eases back, not snaps (%.3f -> %.3f)" % [leaning, easing])
	_lean(sim, 600)
	check_level(sim, "it ends level")
	var airborne := t.fight_on(ID, Vector3(7, 0, 0), Vector3(-6, 0, 0))
	(airborne.fighters[2] as Fighter).eliminate()
	(airborne.fighters[1] as Fighter).launch(Vector3(0, 8, 0))
	(airborne.fighters[1] as Fighter).pos.y = 0.5
	t.check(airborne.hazard.target_tilt(airborne) == Vector2.ZERO, "a fighter in the air does not weigh on the deck")
	t.done()
