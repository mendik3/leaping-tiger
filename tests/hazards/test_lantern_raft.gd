extends RefCounted
## Lantern Raft: rocking deck. Run through tests/test_rules.gd.

const ID := "lantern_raft"

var t: RuleTests


func _flat(f: Fighter) -> Vector2:
	return Vector2(f.pos.x, f.pos.z)


func _tilt(sim: RoundSim) -> Vector2:
	var a: Array = sim.hazard.to_array()
	return Vector2(float(a[0]), float(a[1]))


func _idle() -> InputFrame:
	return t.frame()


func _crates(sim: RoundSim) -> LooseProps:
	return sim.hazard.get("crates") as LooseProps


func _clear_crates(sim: RoundSim) -> void:
	var c := _crates(sim)
	for i in c.count():
		c.state[i] = LooseProps.GONE


func test_raft_tilts_toward_heavier_side_and_is_rate_limited() -> void:
	print("lantern raft: the deck tips toward the heavier side, at a limited rate")
	var sim := t.fight_on(ID, Vector3(6, 0, 0), Vector3(-6, 0, 0))
	(sim.fighters[2] as Fighter).set_animal("mouse")
	var max_step := 0.0
	var prev := _tilt(sim)
	for i in 90:
		sim.step({1: _idle(), 2: _idle()})
		var now := _tilt(sim)
		max_step = maxf(max_step, now.distance_to(prev))
		prev = now
	t.check(max_step <= Rules.RAFT_TILT_RATE * Rules.DT + 0.0001,
		"tilt changes at most %.3f per tick (saw %.3f)" % [Rules.RAFT_TILT_RATE * Rules.DT, max_step])
	var tilt := _tilt(sim)
	t.check(tilt.x > 0.25 and absf(tilt.y) < 0.1, "panda vs mouse tips toward the panda (tilt %s)" % tilt)
	var sim2 := t.fight_on(ID, Vector3(8, 0, 0), Vector3(0, 0, 0))
	sim2.step({1: _idle()})
	t.check(_tilt(sim2).length() <= Rules.RAFT_TILT_RATE * Rules.DT + 0.0001,
		"one tick after a fighter reaches the edge the deck has barely moved (it rocks, not snaps)")
	t.done()


func test_raft_equal_weights_opposite_stay_level() -> void:
	print("lantern raft: equal fighters on opposite sides keep the deck near level")
	var sim := t.fight_on(ID, Vector3(7, 0, 0), Vector3(-7, 0, 0))
	var biggest := 0.0
	for i in 300:
		sim.step({})
		biggest = maxf(biggest, _tilt(sim).length())
	var f1: Fighter = sim.fighters[1]
	var f2: Fighter = sim.fighters[2]
	t.check(biggest < Rules.RAFT_GRIP, "tilt stays below grip (max %.3f)" % biggest)
	t.check(f1.is_in() and f2.is_in() and f1.pos.is_equal_approx(Vector3(7, 0, 0)) and f2.pos.is_equal_approx(Vector3(-7, 0, 0)),
		"neither fighter slides after 10 s standing still")
	t.done()


func test_raft_lone_fighter_at_edge_tips_and_slides() -> void:
	print("lantern raft: a lone fighter at the edge tips the deck and slides a bit")
	var sim := t.fight_on(ID, Vector3(7, 0, 0), Vector3.ZERO)
	for i in 45:
		sim.step({})
	var f1: Fighter = sim.fighters[1]
	var tilt := _tilt(sim)
	var slid := _flat(f1).length() - 7.0
	t.check(tilt.x > 0.4, "deck tips toward the lone fighter (tilt %s after 1.5 s)" % tilt)
	t.check(slid > 0.05 and slid < 1.5 and f1.is_in(), "fighter slid %.2fm outward and is still in" % slid)
	# Walking uphill beats the slide.
	var start := _flat(f1).length()
	for i in 30:
		sim.step({1: t.frame(Vector2(-1, 0))})
	t.check(_flat(f1).length() < start - 2.0, "walking back toward the centre outpaces the slide")
	t.done()


func test_raft_standing_near_centre_is_safe() -> void:
	print("lantern raft: standing still near the centre never slides")
	var setups := [
		[Vector3(1, 0, 0), Vector3(1, 0, 0.2), "panda", "panda"],
		[Vector3(1, 0, 0), Vector3(0, 0, 1), "panda", "mouse"],
		[Vector3(0, 0, 0), Vector3(-1, 0, 0), "mouse", "elephant"],
		[Vector3(0.7, 0, 0.7), Vector3(0.7, 0, 0.7), "rhino", "rhino"],
	]
	for s: Array in setups:
		var sim := t.fight_on(ID, s[0], s[1])
		(sim.fighters[1] as Fighter).set_animal(String(s[2]))
		(sim.fighters[2] as Fighter).set_animal(String(s[3]))
		var f1: Fighter = sim.fighters[1]
		var f2: Fighter = sim.fighters[2]
		# Fighters on one spot first shove apart; that is not a slide.
		for i in 5:
			sim.step({})
		var p1 := f1.pos
		var p2 := f2.pos
		var biggest := 0.0
		for i in 900:
			sim.step({})
			biggest = maxf(biggest, _tilt(sim).length())
		var moved := f1.pos.distance_to(p1) + f2.pos.distance_to(p2)
		t.check(biggest < Rules.RAFT_GRIP and moved < 0.001 and f1.is_in() and f2.is_in(),
			"%s at %s, %s at %s: max tilt %.3f, nobody slides in 30 s" % [s[2], s[0], s[3], s[1], biggest])
	t.done()


func test_raft_airborne_fighters_weigh_nothing() -> void:
	print("lantern raft: a fighter in the air does not tip the deck")
	var sim := t.fight_on(ID, Vector3(8, 0, 0), Vector3(-1, 0, 0))
	var f1: Fighter = sim.fighters[1]
	f1.pos.y = 2.0
	var target: Vector2 = sim.hazard.call("target_tilt", sim)
	t.check(target.x < 0.0, "only the grounded fighter counts (target %s)" % target)
	t.done()


func test_raft_drift_follows_tilt() -> void:
	print("lantern raft: drift slides fighters downhill in proportion to the tilt")
	var hz := Hazard.make(ID)
	hz.apply_array([0.2, 0.0])
	t.check(hz.drift(Vector3.ZERO) == Vector2.ZERO, "below grip there is no slide")
	hz.apply_array([0.0, -1.0])
	var full := hz.drift(Vector3(3, 0, 3))
	t.check(full.is_equal_approx(Vector2(0, -Rules.RAFT_DRIFT_SPEED)), "full tilt slides at full speed downhill (%s)" % full)
	t.check(hz.drift(Vector3(-5, 0, 1)) == full, "the slide is the same everywhere on the deck")
	hz.apply_array([0.6, 0.0])
	var half := hz.drift(Vector3.ZERO)
	t.check(half.x > 0.0 and half.x < Rules.RAFT_DRIFT_SPEED and is_zero_approx(half.y), "a partial tilt slides partly (%s)" % half)
	var f := t.fighter("medium", Vector3.ZERO)
	for i in 30:
		f.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(f.pos.x > 0.3 and is_zero_approx(f.pos.z), "a standing fighter slides toward the low side")
	var p := t.fighter("medium", Vector3.ZERO)
	p.step(t.frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, Rules.ARENA_RADIUS, hz)
	for i in 10:
		p.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(p.state == Fighter.State.PARRY and p.pos.x > 0.1, "a parrying fighter slides too (x = %.2f)" % p.pos.x)
	t.done()


func test_raft_sync_round_trip() -> void:
	print("lantern raft: tilt survives to_array / apply_array")
	var sim := t.fight_on(ID, Vector3(6, 0, 3), Vector3.ZERO)
	for i in 40:
		sim.step({})
	var copy := Hazard.make(ID)
	copy.apply_array(sim.hazard.to_array())
	t.check(copy.to_array() == sim.hazard.to_array() and _tilt(sim) != Vector2.ZERO, "round trip keeps the tilt %s" % _tilt(sim))
	copy.apply_array([])
	t.check(copy.drift(Vector3.ZERO) == Vector2.ZERO, "an empty array means a level deck")
	t.done()


func test_raft_is_deterministic() -> void:
	print("lantern raft: the same round rocks the same way")
	var a := t.fight_on(ID, Vector3(5, 0, -2), Vector3(-1, 0, 3))
	var b := t.fight_on(ID, Vector3(5, 0, -2), Vector3(-1, 0, 3))
	var inputs := t.random_inputs(200, 11)
	var same := true
	for i in inputs.size():
		a.step({1: inputs[i]})
		b.step({1: inputs[i]})
		same = same and a.hazard.to_array() == b.hazard.to_array()
	t.check(same, "tilt sequence is identical")
	t.done()


func test_raft_prediction_replay_with_synced_tilt() -> void:
	print("lantern raft: client replay with the synced tilt equals the server")
	var inputs := t.random_inputs(90, 23)
	var hz := Hazard.make(ID)
	hz.apply_array([0.55, -0.62])
	var server := t.fighter("light", Vector3(1, 0, -1))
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
		"replayed state equals server state on a tilted deck")
	t.done()


## Worst case for ADR 0003: the deck rocks at full rate while the client replays
## its unacknowledged inputs against the latest synced tilt, as client.gd does.
## Measures how far the prediction ends up from the server, and how far it
## jumps when the next snapshot arrives.
func test_raft_prediction_error_while_rocking() -> void:
	print("lantern raft: prediction error while the deck rocks at full rate")
	var ticks := 360
	var sim := t.fight_on(ID, Vector3(1.5, 0, 0), Vector3(7, 0, 0))
	# Only the deck's rocking here: the crates (shoved by the server, like a
	# sumo shove, which no prediction foresees) go overboard first.
	_clear_crates(sim)
	var f1: Fighter = sim.fighters[1]
	var f2: Fighter = sim.fighters[2]
	var inputs: Array[InputFrame] = [t.frame()]
	var states: Array = [f1.to_array()]
	var hzs: Array = [sim.hazard.to_array()]
	var spots := [Vector3(7, 0, 0), Vector3(-7, 0, 0), Vector3(0, 0, 7), Vector3(0, 0, -7)]
	var peak_tilt := 0.0
	for k in range(1, ticks + 1):
		if k % 75 == 0:
			f2.pos = spots[(k / 75) % spots.size()]
		# Wander in a circle, pulled back toward the centre against the slide.
		var circle := Vector2(cos(k * 0.05), sin(k * 0.05)) * 0.4
		var mv := (circle - _flat(f1) * 0.3).limit_length(1.0)
		var inp := t.frame(mv)
		inputs.append(inp)
		sim.step({1: inp, 2: _idle()})
		states.append(f1.to_array())
		hzs.append(sim.hazard.to_array())
		peak_tilt = maxf(peak_tilt, _tilt(sim).length())
	t.check(peak_tilt > 0.6 and f1.is_in(), "the deck really rocked (peak tilt %.2f)" % peak_tilt)
	for lag in [3, 6, 9]:
		var worst_err := 0.0
		var worst_jump := 0.0
		for n in range(1, ticks - lag):
			var now := _predict(states, hzs, inputs, n, n + lag)
			var truth := Vector3(float(states[n + lag][1]), float(states[n + lag][2]), float(states[n + lag][3]))
			worst_err = maxf(worst_err, now.distance_to(truth))
			worst_jump = maxf(worst_jump, now.distance_to(_predict(states, hzs, inputs, n - 1, n + lag)))
		print("    %d ticks unacknowledged (%d ms): max prediction error %.1f mm, max jump per snapshot %.2f mm"
			% [lag, lag * 1000 / Rules.TICK_RATE, worst_err * 1000.0, worst_jump * 1000.0])
		if lag == 6:
			t.check(worst_err < 0.03 and worst_jump < 0.01,
				"at 200 ms the error stays under 3 cm and each snapshot moves it under 1 cm")
	t.done()


## The client's predicted position at tick `upto`, from the snapshot of tick
## `snap` (fighter and hazard state) plus the inputs the server had not seen.
func _predict(states: Array, hzs: Array, inputs: Array[InputFrame], snap: int, upto: int) -> Vector3:
	var f := Fighter.new()
	f.set_animal("panda")
	f.apply_array(states[snap])
	var hz := Hazard.make(ID)
	hz.apply_array(hzs[snap])
	for k in range(snap + 1, upto + 1):
		f.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, hz)
	return f.pos
