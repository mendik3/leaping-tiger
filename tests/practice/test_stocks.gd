extends RefCounted

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


func test_default_stocks_respawn_until_final_ringout() -> void:
	var room := _room()
	t.check(room.stock_count == 3 and room.start_match().is_empty(), "a new Room starts with three Stocks")
	var s := room.sim
	s.phase = RoundSim.Phase.FIGHT
	var delay := roundi(Rules.STOCK_RESPAWN_TIME * Rules.TICK_RATE)
	for count in [2, 1]:
		var fighter: Fighter = s.fighters[2]
		fighter.balance = 12.0
		fighter.pos = Vector3(Rules.ARENA_RADIUS + 1.0, Rules.RECOVERY_MIN_Y - 1.0, 0)
		var evs := Kit.run(s, {}, delay)
		t.check(Kit.of(evs, "ringout").size() == 1 and int(s.stocks[2]) == count, "Ring-out spends one Stock")
		t.check(s.phase == RoundSim.Phase.FIGHT and Kit.of(evs, "respawn").is_empty(),
			"the Round continues during the respawn delay")
		s.step({})
		t.check(Kit.of(s.events, "respawn").size() == 1 and (s.fighters[2] as Fighter).balance == Rules.BALANCE_MAX,
			"the fighter respawns with full Balance")
	(s.fighters[2] as Fighter).pos = Vector3(Rules.ARENA_RADIUS + 1.0, Rules.RECOVERY_MIN_Y - 1.0, 0)
	var end := Kit.run(s, {}, delay + 2)
	t.check(int(s.stocks[2]) == 0 and s.winner == 1 and Kit.of(end, "respawn").is_empty(),
		"the last Stock eliminates the fighter and awards the Round")
	t.done()


func test_custom_stock_count_is_shared_by_host_and_peers() -> void:
	var room := _room()
	var starts: Array[Dictionary] = []
	room.send = func(_peer: int, kind: String, data: Dictionary) -> void:
		if kind == "match_start":
			starts.append(data)
	room.set_stocks(5)
	room.start_match()
	t.check(starts.size() == 2, "both clients receive the match settings")
	if not starts.is_empty():
		var peer := Room.match_from(starts[0])
		t.check(peer.sim.stocks == {1: 5, 2: 5} and room.sim.stocks == peer.sim.stocks,
			"the selected number of Stocks applies to each fighter on the host and peer")
	t.done()


func test_returning_fighter_is_protected_for_two_seconds() -> void:
	var room := _room()
	room.start_match()
	var s := room.sim
	s.phase = RoundSim.Phase.FIGHT
	(s.fighters[2] as Fighter).pos = Vector3(Rules.ARENA_RADIUS + 1.0, Rules.RECOVERY_MIN_Y - 1.0, 0)
	Kit.run(s, {}, roundi(Rules.STOCK_RESPAWN_TIME * Rules.TICK_RATE))
	t.check(room.session.match_sim.snapshot(1)["ringouts"].has(2), "the countdown can be drawn from the Ring-out tick")
	s.step({})
	var fighter: Fighter = s.fighters[2]
	t.check(fighter.is_untouchable() and not fighter.apply_hit(Vector2.LEFT, 1.0, 1.0), "the returning fighter is protected")
	fighter.drain_balance(40.0)
	t.check(fighter.balance == Rules.BALANCE_MAX and not fighter.launch(Vector3(0, 8, 0)), "hazards cannot hurt or launch it")
	var protection_ticks := roundi(Rules.STOCK_RESPAWN_PROTECTION * Rules.TICK_RATE)
	Kit.run(s, {}, protection_ticks - 1)
	t.check(fighter.is_untouchable(), "protection covers the whole two-second window")
	s.step({})
	t.check(not fighter.is_untouchable() and fighter.apply_hit(Vector2.LEFT, 1.0, 1.0), "hits work again after two seconds")
	t.done()


func test_sprint_moves_faster_and_round_trips_through_input_packing() -> void:
	var walk := Fighter.new()
	var runner := Fighter.new()
	var input := Kit.frame(Vector2.RIGHT)
	walk.step(input, Rules.DT, Rules.ARENA_RADIUS)
	input.sprint = true
	runner.step(input.quantized(), Rules.DT, Rules.ARENA_RADIUS)
	t.check(is_equal_approx(runner.pos.x, walk.pos.x * Rules.SPRINT_MOVE_MULT), "a packed Sprint moves faster")
	input.swing = true
	runner.pos = Vector3.ZERO
	walk.pos = Vector3.ZERO
	runner.step(input, Rules.DT, Rules.ARENA_RADIUS)
	input.sprint = false
	walk.step(input, Rules.DT, Rules.ARENA_RADIUS)
	t.check(is_equal_approx(runner.pos.x, walk.pos.x), "charging uses charge movement even if Sprint is held")
	t.done()


func test_only_a_round_ending_splat_uses_the_center() -> void:
	var victim := Fighter.new()
	victim.id = 1
	var rival := Fighter.new()
	rival.id = 2
	var data := {"f": [victim.to_array(), rival.to_array()], "stocks": {1: 2, 2: 1}}
	t.check(not SplatCue.ends_round(1, data), "a victim with a reserve Stock splats in a corner")
	data["stocks"][1] = 1
	t.check(SplatCue.ends_round(1, data), "a final-Stock elimination can use the center splat")
	var waiting := Fighter.new()
	waiting.id = 3
	waiting.state = Fighter.State.OUT
	data["stocks"][3] = 1
	data["f"].append(waiting.to_array())
	t.check(not SplatCue.ends_round(1, data), "a third fighter awaiting respawn keeps the Round going")
	t.done()


func _room() -> Room:
	var room := Room.new("STOCKS")
	room.add_player(1, "One", "panda")
	room.add_player(2, "Two", "tiger")
	room.set_arena("dojo")
	room.set_twists(false)
	return room
