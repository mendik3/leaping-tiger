extends RefCounted
## Boss Rush's ladder (ADR 0021): the Bosses of Rules.BOSS_ORDER in one Match,
## a Round a rung, the team Stock pool carried between rungs, a starting rung,
## the between-rungs screen every player can skip, and a single Boss kept for
## practice. Run by tests/test_rules.gd.

var t: RuleTests


## A ladder Match of `ids` (pandas) from rung `start`.
static func ladder(ids: Array, start := 0, seed_value := 7) -> MatchSim:
	var entries: Array = []
	for id: int in ids:
		entries.append({"id": id, "animal": "panda"})
	var m := MatchSim.new()
	m.setup(entries, "", false, false, seed_value, false, 3, false, false, Rules.BOSS_LADDER, start)
	return m


## Steps m with these inputs (fighter id -> InputFrame) until its Round fights.
static func to_fight(m: MatchSim, inputs: Dictionary = {}) -> void:
	var guard := 0
	while m.sim.phase != RoundSim.Phase.FIGHT and guard < 3000:
		m.step(inputs)
		guard += 1


## Defeats the Boss of m's Round outright and steps until the Round is over;
## every event on the way.
static func beat_boss(m: MatchSim) -> Array:
	var s := m.sim
	var f: Fighter = s.fighters[s.fighters.keys()[0]]
	s.boss.health = 0.0
	s.boss._defeat(s, f)
	var out: Array = []
	var guard := 0
	while s.phase != RoundSim.Phase.OVER and guard < 3000:
		m.step({})
		out.append_array(m.events)
		guard += 1
	return out


## Spends the team's every Stock and rings every fighter out; steps until the
## Round is over.
static func lose_rung(m: MatchSim) -> void:
	var s := m.sim
	s.team_stocks = 0
	var guard := 0
	while s.phase != RoundSim.Phase.OVER and guard < 3000:
		for id: int in s.fighters:
			var f: Fighter = s.fighters[id]
			if f.is_in():
				f.pos = Vector3(s.arena_radius + 5.0, 0.0, 0.0)
		m.step({})
		guard += 1


static func of(events: Array, type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == type)


static func press() -> InputFrame:
	var f := InputFrame.new()
	f.swing = true
	return f


func test_room_offers_the_ladder_and_a_starting_rung() -> void:
	print("ladder: the Room offers the ladder (its default) or one Boss alone, and a starting rung")
	var room := Room.new("LADR")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	t.check(room.boss_choice == Rules.BOSS_LADDER and room.boss_rung == 0, "a Room starts on the ladder, at its first rung")
	room.set_rung(99)
	t.check(room.boss_rung == Rules.BOSS_ORDER.size() - 1, "a rung past the top is the last one (%d)" % room.boss_rung)
	room.set_rung(-3)
	t.check(room.boss_rung == 0, "a rung below the bottom is the first")
	room.set_rung(1)
	t.check(room.start_match().is_empty(), "the ladder starts")
	var m := room.session.match_sim
	t.check(m.ladder and m.first_rung == 1 and m.rung == 1 and m.boss_id == Rules.BOSS_ORDER[1],
		"from the chosen rung, against %s" % m.boss_id)
	t.check(m.sim.boss != null and m.sim.boss.kind == Rules.BOSS_ORDER[1] and m.sim.team_stocks == Rules.BOSS_TEAM_STOCKS,
		"its Round fights that Boss with the whole team pool (%d)" % m.sim.team_stocks)
	var snap := m.snapshot(1)
	t.check(snap.get("lad", []) == [1, 1] and not snap.has("brk"), "the snapshot carries the rung, no break yet")
	t.check(Rules.clean_boss("no_such_boss") == Rules.BOSS_LADDER and Rules.clean_boss("boar") == "boar",
		"an unknown choice is the ladder; a Boss id stays a single Boss")
	t.done()


func test_a_won_rung_carries_the_pool_up_the_ladder() -> void:
	print("ladder: a won rung keeps the team pool, adds a Stock, shows the between-rungs screen, then the next Boss")
	if Rules.BOSS_ORDER.size() < 2:
		t.check(false, "the ladder needs two Bosses")
		t.done()
		return
	var m := ladder([1, 2])
	to_fight(m)
	m.sim.team_stocks = 2  # two spent on this rung
	var evs := beat_boss(m)
	var over := of(evs, "round_over")
	t.check(over.size() == 1 and String(over[0]["boss"]) == "won" and int(over[0]["rung"]) == 0,
		"the rung is won (%s)" % str(over))
	t.check(m.team_pool == 2 + Rules.BOSS_LADDER_WIN_STOCKS and int(over[0]["pool"]) == m.team_pool,
		"the pool carries over plus %d for the win: %d" % [Rules.BOSS_LADDER_WIN_STOCKS, m.team_pool])
	t.check(m.boss_result == "" and m.match_winner == MatchSim.NO_ONE and not m.finished,
		"the Match goes on: no result yet")
	# Swing held through the result does not count; pressed on the screen it does.
	for k in int(Rules.ROUND_OVER_TIME * Rules.TICK_RATE) - 5:
		m.step({1: press(), 2: press()})
	t.check(m.break_votes.is_empty() and m.round_number == 1, "no votes while the rung's result shows")
	var snap := m.snapshot(1)
	var brk: Array = snap.get("brk", [])
	t.check(brk.size() == 4 and float(brk[0]) < 0.0 and int(brk[3]) == m.team_pool,
		"the snapshot carries the break to come (%s)" % str(brk))
	for k in 30:
		m.step({1: press(), 2: press()})
	snap = m.snapshot(1)
	brk = snap.get("brk", [])
	t.check(brk.size() == 4 and float(brk[0]) >= 0.0 and int(brk[2]) == 2, "the between-rungs screen is up (%s)" % str(brk))
	t.check(m.break_votes.is_empty(), "a Swing held from the fight onto the screen is no vote")
	m.step({})
	m.step({1: press()})
	t.check(m.break_votes.size() == 1 and m.round_number == 1, "one player's fresh press waits for the other")
	m.step({2: press()})
	t.check(m.round_number == 2 and m.rung == 1 and m.boss_id == Rules.BOSS_ORDER[1], "every vote in: the next rung starts")
	var start := of(m.events, "round_start")
	t.check(start.size() == 1 and String(start[0]["boss"]) == Rules.BOSS_ORDER[1] and int(start[0]["rung"]) == 1,
		"its round_start names the Boss and the rung")
	var arena := String(Rules.BOSSES[Rules.BOSS_ORDER[1]]["arena"])
	t.check(m.sim.boss.kind == Rules.BOSS_ORDER[1] and m.sim.hazard.arena_id == arena,
		"on the next Boss's own arena (%s)" % m.sim.hazard.arena_id)
	t.check(m.sim.team_stocks == 2 + Rules.BOSS_LADDER_WIN_STOCKS, "starting with the carried pool (%d)" % m.sim.team_stocks)
	t.check(int(m.sim.stocks[1]) == 1 and int(m.sim.stocks[2]) == 1, "every fighter stands again with its own Stock")
	t.check(int(m.wins[1]) == 1, "the wins count the Bosses beaten this run")
	# The press that went on is still held into the next rung's countdown:
	# it must not also skip that Boss's speech, if it has one.
	if m.sim.intro_time() > 0.0:
		for k in 20:
			m.step({1: press(), 2: press()})
		t.check(m.sim.votes_in(m.sim.skip_votes) == 0 and m.sim.phase_time < m.sim.intro_time(),
			"a press held from the between-rungs screen does not skip the next Boss's speech")
	t.done()


func test_a_leaver_takes_their_vote_along() -> void:
	print("ladder: a player who leaves between rungs takes their vote along")
	var m := ladder([1, 2, 3])
	to_fight(m)
	beat_boss(m)
	for k in int(Rules.ROUND_OVER_TIME * Rules.TICK_RATE) + 2:
		m.step({})
	m.step({1: press()})
	var quit := InputFrame.new()
	quit.quit = true
	m.step({1: quit})
	t.check(m.sim.gone.has(1) and m.sim.humans() == 2 and m.sim.votes_in(m.break_votes) == 0, "the leaver's vote is gone")
	m.step({2: press()})
	t.check(m.round_number == 1, "one vote of the two still in: the screen stays (%s)" % str(m.snapshot(2).get("brk")))
	m.step({3: press()})
	t.check(m.round_number == 2, "both still in voted: the next rung starts")
	t.done()


func test_the_break_times_out_without_humans() -> void:
	print("ladder: bots alone wait out the between-rungs screen")
	var m := ladder([Rules.BOT_ID_BASE - 1])
	to_fight(m)
	beat_boss(m)
	var ticks := 0
	while m.round_number == 1 and ticks < 2000:
		m.step({Rules.BOT_ID_BASE - 1: press()})
		ticks += 1
	var want := (Rules.ROUND_OVER_TIME + Rules.BOSS_LADDER_BREAK_TIME) * Rules.TICK_RATE
	t.check(m.round_number == 2 and absf(float(ticks) - want) <= 2.0,
		"the next rung after %d ticks (%.0f)" % [ticks, want])
	t.done()


func test_a_lost_rung_ends_the_ladder() -> void:
	print("ladder: a rung lost ends the Match there")
	var m := ladder([1])
	to_fight(m)
	lose_rung(m)
	t.check(m.boss_result == "lost" and m.match_winner == MatchSim.NO_ONE, "the team lost (%s)" % m.boss_result)
	var ended: Array = []
	for k in int(Rules.MATCH_OVER_TIME * Rules.TICK_RATE) + 5:
		m.step({1: press()})
		ended.append_array(of(m.events, "match_over"))
	t.check(m.finished and m.round_number == 1 and ended.size() == 1 and String(ended[0]["boss"]) == "lost"
		and int(ended[0]["rung"]) == 0, "the Match is over on rung 1 (%s)" % str(ended))
	t.done()


func test_beating_the_last_boss_wins_the_ladder() -> void:
	print("ladder: beating the last Boss wins the Match")
	var last := Rules.BOSS_ORDER.size() - 1
	var m := ladder([1, 2], last)
	t.check(m.boss_id == Rules.BOSS_ORDER[last], "a run started at the top fights %s" % m.boss_id)
	to_fight(m)
	beat_boss(m)
	t.check(m.boss_result == "won" and m.match_winner != MatchSim.NO_ONE, "the ladder is won")
	t.check(not m.snapshot(1).has("brk"), "no between-rungs screen after the last")
	for k in int(Rules.MATCH_OVER_TIME * Rules.TICK_RATE) + 5:
		m.step({})
	t.check(m.finished and m.round_number == 1, "the Match ends")
	t.done()


func test_a_single_boss_is_still_one_round() -> void:
	print("ladder: one Boss alone (practice) is still a one-Round Match")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}], "", false, false, 3, false, 3, false, false, Rules.BOSS_ORDER[0])
	t.check(not m.ladder and m.boss_id == Rules.BOSS_ORDER[0] and not m.snapshot(1).has("lad"), "no ladder")
	to_fight(m)
	beat_boss(m)
	t.check(m.boss_result == "won" and m.match_winner == 1, "won on its one Round")
	for k in int(Rules.MATCH_OVER_TIME * Rules.TICK_RATE) + 5:
		m.step({})
	t.check(m.finished and m.round_number == 1, "and the Match is over")
	var g := MatchSim.new()
	g.setup([{"id": 1, "animal": "panda"}], "", false, false, 3, true, 3, false, false, Rules.BOSS_LADDER)
	t.check(not g.ladder and g.boss_id == "", "Training never climbs the ladder")
	t.done()
