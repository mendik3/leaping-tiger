class_name RuleTests
extends SceneTree
## Rule tests for the shared simulation. Run with:
##   godot --headless --path . --script res://tests/test_rules.gd
##
## Each arena's hazard tests live in tests/hazards/test_<arena id>.gd: a
## RefCounted script with `var t: RuleTests`, whose test_* methods are found and
## run here. They use t.check(), t.frame(), t.fight_on() and the other helpers,
## and must call t.done() at the end of every test.

const HAZARD_TESTS := "res://tests/hazards"

## Keeps hazard suites alive: a Callable alone does not hold its object.
var _suites: Array[Object] = []

var _failures := 0
var _finished := 0
var _done := 0


func _init() -> void:
	var tests: Array[Callable] = [
		test_walk_off_edge_is_ringout,
		test_low_balance_flies_further,
		test_brace_reduces_knockback,
		test_full_charge_breaks_brace,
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
		test_plain_arena_changes_nothing,
		test_prediction_replay_on_every_arena,
		test_hazard_can_block_a_swing,
		test_hazard_launch_and_drain,
		test_every_arena_view_builds,
	]
	tests.append_array(_hazard_tests())
	for t in tests:
		if not t.is_valid():
			_failures += 1
			printerr("  FAIL test %s has no object to run on" % t.get_method())
			continue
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


## Every test_* method of every script in tests/hazards/.
func _hazard_tests() -> Array[Callable]:
	var out: Array[Callable] = []
	if not DirAccess.dir_exists_absolute(HAZARD_TESTS):
		return out
	var files := Array(DirAccess.get_files_at(HAZARD_TESTS))
	files.sort()
	for file: String in files:
		if not file.ends_with(".gd"):
			continue
		var suite: Object = (load("%s/%s" % [HAZARD_TESTS, file]) as GDScript).new()
		suite.set("t", self)
		_suites.append(suite)
		for m in suite.get_method_list():
			var method_name := String(m["name"])
			if method_name.begins_with("test_"):
				out.append(Callable(suite, method_name))
	return out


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


func frame(move := Vector2.ZERO, aim := Vector2.ZERO, swing := false, dodge := false, brace := false) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	f.aim = aim
	f.swing = swing
	f.dodge = dodge
	f.brace = brace
	return f


## A round already in the FIGHT phase with fighters 1 and 2 at the given spots.
func fight(p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "panda"}])
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## Like fight(), on the given arena (its hazard is live).
func fight_on(arena_id: String, p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "panda"}], arena_id)
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## Random but repeatable inputs, for prediction tests.
func random_inputs(count: int, seed_value: int) -> Array[InputFrame]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var inputs: Array[InputFrame] = []
	for i in count:
		inputs.append(frame(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0),
			Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			rng.randf() < 0.5, rng.randf() < 0.1, rng.randf() < 0.2))
	return inputs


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


func test_brace_reduces_knockback() -> void:
	print("brace greatly reduces knockback")
	var open := fighter("medium", Vector3.ZERO)
	var braced := fighter("medium", Vector3.ZERO)
	braced.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, 100.0)
	check(braced.state == Fighter.State.BRACE, "holding brace enters BRACE")
	var d_open := knockback_distance(open, 0.6)
	var d_brace := knockback_distance(braced, 0.6)
	check(d_brace < d_open * 0.5, "braced slides %.1fm vs %.1fm open" % [d_brace, d_open])
	braced.balance = 100.0
	var b2 := fighter("medium", Vector3.ZERO)
	b2.step(frame(Vector2(1, 0), Vector2.ZERO, false, false, true), Rules.DT, 100.0)
	check(b2.pos == Vector3.ZERO, "a bracing fighter cannot walk")
	done()


func test_full_charge_breaks_brace() -> void:
	print("a fully charged swing breaks a brace")
	var braced := fighter("medium", Vector3.ZERO)
	braced.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, 100.0)
	var d_half := knockback_distance(braced, 0.5)
	var open := fighter("medium", Vector3.ZERO)
	open.balance = braced.balance
	var d_open := knockback_distance(open, 1.0)
	var braced2 := fighter("medium", Vector3.ZERO)
	braced2.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, 100.0)
	braced2.balance = open.balance + Rules.DRAIN_MAX
	var d_full := knockback_distance(braced2, 1.0)
	check(d_half < 1.0, "half-charged swing barely moves a brace (%.1fm)" % d_half)
	check(is_equal_approx(d_full, d_open), "full charge launches a braced fighter like an open one (%.1fm)" % d_full)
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


class WallHazard extends Hazard:
	func blocks_swing(_from: Vector3, _to: Vector3) -> bool:
		return true


func test_plain_arena_changes_nothing() -> void:
	print("the dojo has no hazard")
	var a := fighter("medium", Vector3.ZERO)
	var b := fighter("medium", Vector3.ZERO)
	for i in 20:
		a.step(frame(Vector2(1, 0)), Rules.DT, 100.0)
		b.step(frame(Vector2(1, 0)), Rules.DT, 100.0, Hazard.make("dojo"))
	check(a.pos.is_equal_approx(b.pos), "walking on the dojo is the same as no hazard")
	check(Hazard.make("no_such_arena").arena_id == Rules.DEFAULT_ARENA, "an unknown arena falls back to the dojo")
	done()


func test_prediction_replay_on_every_arena() -> void:
	print("client replay matches the server on every arena")
	var inputs := random_inputs(90, 7)
	for id: String in Rules.ARENAS:
		var hz := Hazard.make(id)
		var server := fighter("light", Vector3(1, 0, 1))
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
			if i == 39:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(id)
		client_hz.apply_array(hz.to_array())
		for i in range(40, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
		check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%s: replayed state equals server state" % id)
	done()


func test_hazard_can_block_a_swing() -> void:
	print("a hazard can stand between swing and target")
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	sim.hazard = WallHazard.new()
	swing_at(sim, 10, Vector2(0, -1))
	check((sim.fighters[2] as Fighter).state == Fighter.State.NORMAL, "blocked swing does not launch")
	done()


func test_hazard_launch_and_drain() -> void:
	print("hazards can launch fighters and drain balance")
	var f := fighter("medium", Vector3.ZERO)
	check(f.launch(Vector3(0, 10, 0)), "launch works on a standing fighter")
	check(f.state == Fighter.State.KNOCKBACK, "a launched fighter is in knockback")
	for i in 120:
		f.step(frame(), Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL and is_zero_approx(f.pos.y), "it lands and stands up")
	f.drain_balance(30.0)
	check(is_equal_approx(f.balance, Rules.BALANCE_MAX - 30.0) and f.since_hit == 0.0, "drain lowers balance and pauses recovery")
	done()


func test_every_arena_view_builds() -> void:
	print("every arena's view loads and builds")
	for id: String in Rules.ARENAS:
		var view := ArenaView.make(id)
		var holder := Node3D.new()
		root.add_child(holder)
		holder.add_child(view)
		view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
		view.update_view(Hazard.make(id), 80.0, 5.0, Rules.DT)
		check(view.get_script() != null, "%s: view built (%d nodes)" % [id, view.get_child_count()])
		holder.free()
	done()
