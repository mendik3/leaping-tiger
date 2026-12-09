extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	print(("PASS " if condition else "FAIL ") + message)
	if not condition:
		failures += 1

func duel(team := false) -> RoundSim:
	var sim := RoundSim.new()
	var a := {"id": 1, "animal": "tiger"}
	var b := {"id": 2, "animal": "tiger"}
	if team:
		a["team"] = 0
		b["team"] = 0
	sim.setup([a, b], "dojo")
	sim.phase = RoundSim.Phase.FIGHT
	var f: Fighter = sim.fighters[1]
	var g: Fighter = sim.fighters[2]
	f.pos = Vector3(-2, 0, 0)
	g.pos = Vector3(2, 0, 0)
	f.state = Fighter.State.CHARGING
	g.state = Fighter.State.CHARGING
	f.charge = 1.0
	g.charge = 1.0
	f.facing = Vector2.RIGHT
	g.facing = Vector2.LEFT
	f.prev_swing = true
	g.prev_swing = true
	return sim

func cut(aim: Vector2) -> InputFrame:
	var f := InputFrame.new()
	f.aim = aim
	f.swing = true
	f.dodge = true
	return f

func _initialize() -> void:
	var sim := duel()
	var frames := {1: cut(Vector2.RIGHT), 2: cut(Vector2.LEFT)}
	sim.step(frames)
	var saved := SimState.capture(sim)
	var replay := SimState.restore(saved) as RoundSim
	var clashed := false
	for tick in 8:
		sim.step(frames)
		replay.step(frames)
		check(SimState.checksum(SimState.capture(sim)) == SimState.checksum(SimState.capture(replay)), "rollback replay matches")
		for ev in sim.events:
			if ev.get("t", "") == "flash_cut_clash":
				clashed = true
				var a: Fighter = sim.fighters[1]
				var b: Fighter = sim.fighters[2]
				check(a.state == Fighter.State.KNOCKBACK and b.state == Fighter.State.KNOCKBACK, "both dashes stop")
				check(a.vel.x < 0 and b.vel.x > 0, "both fighters are knocked backwards")
				check(a.balance == Rules.BALANCE_MAX and b.balance == Rules.BALANCE_MAX, "clash does not drain balance")
				break
		if clashed: break
	check(clashed, "head-on cuts clash")
	var final_tick := duel()
	var late_a: Fighter = final_tick.fighters[1]
	var late_b: Fighter = final_tick.fighters[2]
	late_a.pos = Vector3(-1, 0, 0)
	late_b.pos = Vector3(1, 0, 0)
	for fighter: Fighter in [late_a, late_b]:
		fighter.state = Fighter.State.FLASH_CUT
		fighter.state_time = Rules.FLASH_CUT_TIME - Rules.DT
		fighter.vel = Vector3(fighter.facing.x, 0, fighter.facing.y) * Rules.FLASH_CUT_DISTANCE / Rules.FLASH_CUT_TIME
	final_tick.step({})
	check(late_a.state == Fighter.State.KNOCKBACK and late_b.state == Fighter.State.KNOCKBACK,
		"cuts can clash on their final travel tick")
	var allies := duel(true)
	var ally_clash := false
	for tick in 8:
		allies.step(frames)
		for ev in allies.events:
			ally_clash = ally_clash or ev.get("t", "") == "flash_cut_clash"
	check(not ally_clash, "teammates pass through each other")
	var miss := duel()
	(miss.fighters[2] as Fighter).pos.z = 2.0
	var missed := false
	for tick in 8:
		miss.step(frames)
		for ev in miss.events:
			missed = missed or ev.get("t", "") == "flash_cut_clash"
	check(not missed, "cuts in separate lanes do not clash")
	var one := duel()
	var idle := InputFrame.new()
	var one_clashed := false
	for tick in 8:
		one.step({1: cut(Vector2.RIGHT), 2: idle})
		for ev in one.events:
			one_clashed = one_clashed or ev.get("t", "") == "flash_cut_clash"
	check(not one_clashed, "one Flash Cut against a non-dashing fighter does not clash")
	quit(1 if failures else 0)
