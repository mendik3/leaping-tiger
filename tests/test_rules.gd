extends SceneTree
## Rule tests for the shared simulation. Run with:
##   godot --headless --path . --script res://tests/test_rules.gd

var _failures := 0
var _finished := 0
var _done := 0


func _init() -> void:
	var tests: Array[Callable] = [
		test_walk_off_edge_is_ringout,
		test_low_balance_flies_further,
		test_parry_turns_swing_back,
		test_late_parry_gets_hit,
		test_missed_parry_locks_then_cools_down,
		test_parry_cancels_charge,
		test_dodge_avoids_hit,
		test_swing_hits_in_front_only,
		test_hit_drains_balance_and_it_recovers,
		test_last_standing_wins_after_window,
		test_simultaneous_ringout_is_draw,
		test_sudden_death_shrinks_arena,
		test_heavier_fighter_wins_shove,
		test_animals_set_archetype,
		test_prediction_replay_matches_server,
		test_input_queue_order_gaps_and_repeat,
	]
	for t in tests:
		t.call()
		_finished += 1
	# A script error aborts a test function silently, so also require that
	# every test reached its final check.
	if _done != tests.size():
		_failures += 1
		printerr("  FAIL only %d of %d tests ran to the end (script error above?)" % [_done, tests.size()])
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("%d CHECK(S) FAILED" % _failures)
		quit(1)


func done() -> void:
	_done += 1


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FAIL ", msg)


# --- helpers ----------------------------------------------------------------

func fighter(arch: String, pos: Vector3) -> Fighter:
	var f := Fighter.new()
	f.archetype = arch
	f.pos = pos
	return f


func frame(move := Vector2.ZERO, aim := Vector2.ZERO, swing := false, dodge := false, parry := false) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	f.aim = aim
	f.swing = swing
	f.dodge = dodge
	f.parry = parry
	return f


## A round already in the FIGHT phase with fighters 1 and 2 at the given spots.
func fight(p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "panda"}])
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## How far a fighter travels from a hit before it stands up again.
func knockback_distance(f: Fighter, charge: float) -> float:
	var start := f.pos
	f.apply_hit(Vector2(1, 0), charge, 1.0)
	for i in 300:
		f.step(frame(), Rules.DT, 1000.0)
		if f.state == Fighter.State.NORMAL:
			break
	return Vector2(f.pos.x - start.x, f.pos.z - start.z).length()


# --- tests ------------------------------------------------------------------

func test_walk_off_edge_is_ringout() -> void:
	print("walking off the edge is a ring-out")
	var sim := fight(Vector3(8.5, 0, 0), Vector3(-3, 0, 0))
	for i in 30:
		sim.step({1: frame(Vector2(1, 0))})
	var f: Fighter = sim.fighters[1]
	check(sim.ringout_times.has(1), "ring-out recorded")
	check(not f.is_in(), "fighter is no longer in the round")
	for i in 60:
		sim.step({})
	check(f.state == Fighter.State.OUT, "fighter ends up OUT after falling")
	done()


func test_low_balance_flies_further() -> void:
	print("low balance means more knockback")
	var steady := fighter("medium", Vector3.ZERO)
	var wobbly := fighter("medium", Vector3.ZERO)
	wobbly.balance = 20.0
	var d1 := knockback_distance(steady, 1.0)
	var d2 := knockback_distance(wobbly, 1.0)
	check(d2 > d1 * 1.5, "balance 20 flies %.1fm vs %.1fm at full balance" % [d2, d1])
	done()


## Fighter 1 charges a swing at fighter 2, who taps parry `early_ticks` before
## the release. Returns the round after the release tick.
func parry_duel(early_ticks: int) -> RoundSim:
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	var aim := Vector2(0, -1)
	var parry_from := 12 - early_ticks
	for i in 12:
		sim.step({1: frame(Vector2.ZERO, aim, true), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, i >= parry_from)})
	sim.step({1: frame(Vector2.ZERO, aim, false), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	return sim


func test_parry_turns_swing_back() -> void:
	print("a parry in time turns the swing back on the attacker")
	var sim := parry_duel(2)
	var attacker: Fighter = sim.fighters[1]
	var parrier: Fighter = sim.fighters[2]
	check(attacker.state == Fighter.State.KNOCKBACK and attacker.vel.z > 0.0, "attacker is pushed back, away from the parrier")
	check(attacker.balance < Rules.BALANCE_MAX, "attacker loses balance")
	check(parrier.state == Fighter.State.NORMAL and is_equal_approx(parrier.balance, Rules.BALANCE_MAX),
		"parrier is untouched and free to act")
	var kinds: Array = sim.events.map(func(e: Dictionary) -> String: return String(e["t"]))
	check(kinds.has("parry") and not kinds.has("hit"), "the round reports a parry, not a hit")
	done()


func test_late_parry_gets_hit() -> void:
	print("a parry pressed too early has closed by the time the swing lands")
	var sim := parry_duel(int(Rules.PARRY_WINDOW * Rules.TICK_RATE) + 3)
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "parrier is hit")
	check((sim.fighters[1] as Fighter).state == Fighter.State.SWING, "attacker is unaffected")
	done()


func test_missed_parry_locks_then_cools_down() -> void:
	print("a missed parry locks the fighter, then has a cooldown")
	var f := fighter("medium", Vector3.ZERO)
	var parry := frame(Vector2(1, 0), Vector2.ZERO, false, false, true)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY, "tapping parry starts a parry")
	check(f.pos == Vector3.ZERO, "cannot walk while parrying")
	for i in int((Rules.PARRY_WINDOW + Rules.PARRY_RECOVERY) * Rules.TICK_RATE) + 1:
		f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "parry ends after window + recovery, even when held")
	f.step(frame(), Rules.DT, 100.0)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "cannot parry again during the cooldown")
	for i in int(Rules.PARRY_COOLDOWN * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 100.0)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY, "can parry again after the cooldown")
	done()


func test_parry_cancels_charge() -> void:
	print("parrying mid-charge cancels the swing (a feint)")
	var f := fighter("medium", Vector3.ZERO)
	for i in 5:
		f.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
	f.step(frame(Vector2.ZERO, Vector2.ZERO, true, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY and f.charge == 0.0, "charge is dropped for the parry")
	f.step(frame(), Rules.DT, 100.0)
	check(f.released_swing < 0.0, "releasing the button afterwards swings nothing")
	done()


func test_dodge_avoids_hit() -> void:
	print("dodge avoids a hit")
	var f := fighter("medium", Vector3.ZERO)
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.DODGE, "pressing dodge starts a dodge")
	check(not f.apply_hit(Vector2(1, 0), 1.0, 1.0), "hit during dodge is ignored")
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	for i in 30:
		f.step(frame(Vector2.ZERO, Vector2.ZERO, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "holding dodge does not chain dodges")
	done()


func swing_at(sim: RoundSim, hold_ticks: int, aim: Vector2) -> void:
	for i in hold_ticks:
		sim.step({1: frame(Vector2.ZERO, aim, true)})
	sim.step({1: frame(Vector2.ZERO, aim, false)})


func test_swing_hits_in_front_only() -> void:
	print("a swing hits only in front, within reach")
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	swing_at(sim, 10, Vector2(0, -1))
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "target in front is launched")
	var behind := fight(Vector3.ZERO, Vector3(0, 0, 1.5))
	swing_at(behind, 10, Vector2(0, -1))
	check((behind.fighters[2] as Fighter).state == Fighter.State.NORMAL, "target behind is not hit")
	var far := fight(Vector3.ZERO, Vector3(0, 0, -4.0))
	swing_at(far, 10, Vector2(0, -1))
	check((far.fighters[2] as Fighter).state == Fighter.State.NORMAL, "target out of reach is not hit")
	done()


func test_hit_drains_balance_and_it_recovers() -> void:
	print("hits drain balance, which slowly recovers")
	var f := fighter("medium", Vector3.ZERO)
	f.apply_hit(Vector2(1, 0), 1.0, 1.0)
	var after_hit := f.balance
	check(is_equal_approx(after_hit, Rules.BALANCE_MAX - Rules.DRAIN_MAX), "full swing drains %.0f" % Rules.DRAIN_MAX)
	for i in int(1.0 * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 1000.0)
	check(is_equal_approx(f.balance, after_hit), "no recovery right after a hit")
	for i in int(3.0 * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 1000.0)
	check(f.balance > after_hit, "balance recovers later")
	done()


func test_last_standing_wins_after_window() -> void:
	print("last fighter standing wins once the draw window passes")
	var sim := fight(Vector3(8.95, 0, 0), Vector3(-3, 0, 0))
	sim.step({1: frame(Vector2(1, 0))})
	check(sim.phase == RoundSim.Phase.FIGHT, "round not decided at the instant of the ring-out")
	for i in int(Rules.DRAW_WINDOW * Rules.TICK_RATE) + 2:
		sim.step({})
	check(sim.phase == RoundSim.Phase.OVER and sim.winner == 2 and not sim.is_draw, "fighter 2 wins")
	done()


func test_simultaneous_ringout_is_draw() -> void:
	print("ring-outs within the draw window are a draw")
	var sim := fight(Vector3(8.95, 0, 0), Vector3(-8.0, 0, 0))
	sim.step({1: frame(Vector2(1, 0))})
	for i in 8:  # fighter 2 walks off ~0.27s later
		sim.step({2: frame(Vector2(-1, 0))})
	check(sim.phase == RoundSim.Phase.OVER and sim.is_draw, "round is a draw")
	check(sim.winner == RoundSim.NO_WINNER, "nobody wins a draw")
	done()


func test_sudden_death_shrinks_arena() -> void:
	print("sudden death shrinks the arena")
	var sim := fight(Vector3(1, 0, 0), Vector3(-1, 0, 0))
	sim.fight_time = Rules.SUDDEN_DEATH_AT - Rules.DT
	sim.step({})
	check(sim.sudden_death, "sudden death starts at %.0fs" % Rules.SUDDEN_DEATH_AT)
	for i in int(Rules.SUDDEN_DEATH_DURATION * Rules.TICK_RATE / 2.0):
		sim.step({})
	check(sim.arena_radius < Rules.ARENA_RADIUS - 2.0, "radius shrank to %.1f" % sim.arena_radius)
	done()


func test_heavier_fighter_wins_shove() -> void:
	print("sumo shove: the heavier fighter moves less")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "rabbit"}])
	sim.phase = RoundSim.Phase.FIGHT
	var heavy: Fighter = sim.fighters[1]
	var light: Fighter = sim.fighters[2]
	heavy.pos = Vector3(-0.4, 0, 0)
	light.pos = Vector3(0.4, 0, 0)
	for i in 30:
		sim.step({1: frame(Vector2(1, 0)), 2: frame(Vector2(-1, 0))})
	check(heavy.pos.x > 0.0, "heavy pushed the light fighter back (heavy x = %.2f)" % heavy.pos.x)
	done()


func test_animals_set_archetype() -> void:
	print("each animal fights as its archetype")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "rabbit"}, {"id": 3, "animal": "dragon"}])
	check((sim.fighters[1] as Fighter).archetype == "heavy", "panda is heavy")
	check((sim.fighters[2] as Fighter).archetype == "light", "rabbit is light")
	check((sim.fighters[3] as Fighter).archetype == Rules.archetype_of(Rules.DEFAULT_ANIMAL),
		"an unknown animal falls back to the default")
	check(Rules.animal("panda")["club"] == "bamboo" and Rules.animal("rabbit")["club"] == "guitar",
		"panda swings bamboo, rabbit swings a guitar")
	done()


func test_prediction_replay_matches_server() -> void:
	print("client replay of unacknowledged inputs matches the server")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var inputs: Array[InputFrame] = []
	for i in 60:
		inputs.append(frame(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0),
			Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			rng.randf() < 0.5, rng.randf() < 0.1, rng.randf() < 0.2))
	var server := fighter("light", Vector3.ZERO)
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if i == 29:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	for i in range(30, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
	check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	done()


func test_input_queue_order_gaps_and_repeat() -> void:
	print("server input queue")
	var q := InputQueue.new()
	for s in [5, 6, 7]:
		var f := InputFrame.new()
		f.seq = s
		q.push(f)
	check(q.pop().seq == 5 and q.pop().seq == 6, "frames come out in order")
	var dup := InputFrame.new()
	dup.seq = 6
	q.push(dup)
	check(q.pop().seq == 7, "re-sent old frames are ignored")
	check(q.pop().seq == 7 and q.ack == 7, "nothing new: last frame repeats, ack unchanged")
	var later := InputFrame.new()
	later.seq = 10
	q.push(later)
	check(q.pop().seq == 10 and q.ack == 10, "lost frames are skipped")
	done()
