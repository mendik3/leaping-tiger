extends RefCounted

var t: RuleTests


func _match(stocks := 5) -> MatchSim:
	return Room.match_from({"seed": 17, "arena": "dojo", "twists": true, "teams": false,
		"entries": [{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}],
		"mode": Rules.MODE_BOSS_RUSH, "stocks": stocks})


func _fight(m: MatchSim) -> void:
	for i in ceili(Rules.COUNTDOWN / Rules.DT) + 2:
		m.step({})


func test_boss_rush_stumps_open_team_damage_window() -> void:
	print("Boss Rush: a steady lane into a stump, armor outside the opening, everyone can hit")
	var m := _match()
	_fight(m)
	var sim := m.sim
	var boss := sim.boss
	var one: Fighter = sim.fighters[1]
	var two: Fighter = sim.fighters[2]
	var stump := BossEncounter.STUMPS[1]
	var bait := stump.move_toward(Vector2.ZERO, 1.27)
	var clear := Vector2(-stump.y, stump.x).normalized()
	one.pos = Vector3(bait.x, 0, bait.y)
	two.pos = Vector3(-2.5, 0, 3.2)
	t.check(sim.hazard.arena_id == "bamboo_grove" and not m.twists_on and sim.is_ally(one, two),
		"Bamboo Grove starts with one co-op team")
	t.check(not boss.damage(sim, one, 20.0) and boss.hp == boss.max_hp, "armor prevents early damage")
	var locked := false
	var crashed := false
	for i in 200:
		var frames := {}
		if boss.phase == BossEncounter.Phase.WINDUP and boss.elapsed >= BossEncounter.BOAR_WINDUP - 0.30 and not locked:
			locked = true
			var dodge := InputFrame.new()
			dodge.dodge = true
			dodge.move = clear
			frames[one.id] = dodge
		m.step(frames)
		crashed = crashed or m.events.any(func(e: Dictionary) -> bool: return e["t"] == "boss_crash")
		if boss.phase == BossEncounter.Phase.STUNNED:
			break
	t.check(locked and crashed and boss.phase == BossEncounter.Phase.STUNNED, "charge stays on the marked lane, hits the stump and stuns")
	t.check(one.state != Fighter.State.KNOCKBACK, "bait fighter can move clear after locking the route")
	one.pos = boss.target_position() + Vector3(clear.x, 0, clear.y) * 0.9
	two.pos = boss.target_position() - Vector3(clear.x, 0, clear.y) * 0.9
	one.facing = -clear
	two.facing = clear
	one.released_swing = 0.8
	two.released_swing = 0.8
	sim._swing(one)
	var after_first := boss.hp
	sim._swing(two)
	t.check(after_first < boss.max_hp and boss.hp < after_first, "both teammates' normal swings hit the stunned boar")
	t.done()


func test_boss_rush_shared_stock_and_defeat() -> void:
	print("Boss Rush: two ring-outs contest the same stock")
	var m := _match(1)
	_fight(m)
	for id: int in m.ids():
		var fighter: Fighter = m.sim.fighters[id]
		fighter.pos = Vector3(30, 0, 0)
		fighter._enter(Fighter.State.FALLING)
		fighter.just_fell = true
	m.sim._record_ringouts()
	var boss := m.sim.boss
	t.check(boss.reserves == 0 and boss.returning.size() == 1, "the last reserve funds one fighter even on the same tick")
	m.sim._check_boss_wipe()
	t.check(m.sim.phase == RoundSim.Phase.FIGHT, "a reserved respawn keeps the team alive")
	m.sim.fight_time += Rules.STOCK_RESPAWN_TIME
	m.sim._respawn_due()
	t.check((m.sim.fighters[1] as Fighter).is_in() and boss.returning.is_empty(), "only the funded fighter returns")
	m.sim.eliminate(1)
	for i in ceili(Rules.MATCH_OVER_TIME / Rules.DT) + 3:
		m.step({})
	t.check(m.finished and m.bosses_defeated == 0 and m.match_winner == MatchSim.NO_ONE,
		"the wipe ends the rush without replaying the encounter")
	t.done()


func test_boss_rush_final_volley_and_resync() -> void:
	print("Boss Rush: three telegraphed beats, personal shots and rollback")
	var m := _match(4)
	_fight(m)
	m.sim.boss.reserves = 2
	m.sim.boss.hp = 0.0
	for i in ceili(Rules.ROUND_OVER_TIME / Rules.DT) + 2:
		m.step({})
	var sim := m.sim
	var boss := sim.boss
	t.check(boss.stage == BossEncounter.COMPUTER and boss.reserves == 2, "the second boss inherits the team's reserves")
	_fight(m)
	boss._launch_volley(sim)
	var calls: Array[int] = []
	var launches: Array[int] = []
	var resynced := false
	var parry := InputFrame.new()
	parry.parry = true
	for i in 300:
		var frames := {}
		for shot: Dictionary in boss.shots.values():
			var fighter: Fighter = sim.fighters[int(shot["target"])]
			shot["pos"] = Vector2(fighter.pos.x, fighter.pos.z)
			if int(shot["beat"]) != 2 or fighter.id == 1:
				frames[fighter.id] = parry
		var copy: MatchSim
		if not resynced and boss.beat_index == 1 and not boss.shots.is_empty():
			copy = SimState.restore(SimState.capture(m)) as MatchSim
		m.step(frames)
		if copy != null:
			copy.step(frames)
			resynced = SimState.checksum(SimState.capture(m)) == SimState.checksum(SimState.capture(copy))
		for event: Dictionary in m.events:
			if event["t"] == "boss_beat_tell":
				calls.append(i)
			if event["t"] == "boss_volley":
				launches.append(i)
		if boss.phase != BossEncounter.Phase.VOLLEY:
			break
	t.check(calls.size() == 3 and launches.size() == 3, "the complete rhythm has three separate screen tells and launches")
	var lead_time_ok := calls.size() == 3 and launches.size() == 3
	if lead_time_ok:
		for i in launches.size():
			lead_time_ok = lead_time_ok and absi(launches[i] - calls[i] - roundi(BossEncounter.BEAT_TELL / Rules.DT)) <= 1
		lead_time_ok = lead_time_ok and launches[2] - launches[1] > launches[1] - launches[0]
	t.check(lead_time_ok, "the tells lead their shots and the third beat has an extra pause")
	t.check(resynced, "a resynced in-flight beat advances to the same state")
	t.check(boss.volleys_parried == 5 and not boss.volley_reflected and boss.hp == boss.max_hp,
		"missing one of six personal Parries leaves the boss armored")

	for fighter: Fighter in sim.fighters.values():
		fighter._enter(Fighter.State.NORMAL)
		fighter.prev_parry = false
		fighter.parry_cooldown = 0.0
	boss._launch_volley(sim)
	for i in 300:
		var frames := {}
		for shot: Dictionary in boss.shots.values():
			var fighter: Fighter = sim.fighters[int(shot["target"])]
			shot["pos"] = Vector2(fighter.pos.x, fighter.pos.z)
			frames[fighter.id] = parry
		m.step(frames)
		if boss.phase != BossEncounter.Phase.VOLLEY:
			break
	t.check(boss.volleys_parried == 6 and boss.phase == BossEncounter.Phase.STUNNED and boss.hp < boss.max_hp,
		"three clean beats damage and expose the computer")
	t.done()


func test_boss_rush_bots_clear_the_full_run() -> void:
	print("Boss Rush: the normal input path clears both stages and reaches the team result")
	var m := _match()
	var a := BotBrain.new(894)
	var b := BotBrain.new(311)
	var saw_sweep := false
	for i in 90 * Rules.TICK_RATE:
		m.step({1: a.think_in_sim(m.sim, 1), 2: b.think_in_sim(m.sim, 2)})
		saw_sweep = saw_sweep or m.sim.boss.phase == BossEncounter.Phase.PULSE
		if m.finished:
			break
	t.check(saw_sweep and m.finished and m.bosses_defeated == 2 and m.match_winner != MatchSim.NO_ONE,
		"fighters dodge the sweep, Parry the shots and finish the full fight")
	t.done()
