extends RefCounted
## Zen Garden: the sacred stone awakened by a dash (PropAwakening, LooseProps
## "roll"), and the shared dash detection every awakened prop uses.

const ID := "zen_garden"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _stone(s: RoundSim) -> LooseProps:
	return s.hazard.get("stones") as LooseProps


func _c() -> Vector2:
	return Rules.ZEN_STONE_SPOTS[0]


## Fighter 1 1.6 m before the stone on the +x line, fighter 2 `beyond` metres
## past it on that line, more fighters at `more`.
func _lined(beyond := 4.0, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_what_counts_as_a_dash() -> void:
	print("awakened props: a dodge or a dash Signature counts as dashing, walking and leaping do not")
	var f := Fighter.new()
	f.set_animal("panda")
	t.check(not PropAwakening.is_dashing(f), "standing is not dashing")
	f.state = Fighter.State.DODGE
	t.check(PropAwakening.is_dashing(f), "a dodge roll is")
	f.state = Fighter.State.SIGNATURE
	t.check(PropAwakening.is_dashing(f), "Panda's Rolling Ball is")
	f.set_animal("rhino")
	t.check(PropAwakening.is_dashing(f), "Rhino's Stampede is")
	f.set_animal("tiger")
	t.check(not PropAwakening.is_dashing(f), "Tiger's Pounce (a leap) is not")
	f.state = Fighter.State.KNOCKBACK
	t.check(not PropAwakening.is_dashing(f), "flying from a hit is not")
	f.state = Fighter.State.FLASH_CUT
	t.check(PropAwakening.is_dashing(f), "a Flash Cut is")
	f.state = Fighter.State.FLASH_CUT_RECOVERY
	f.cutting = true
	t.check(PropAwakening.is_dashing(f), "so is the tick a solid stopped the Flash Cut (cutting)")
	f.cutting = false
	t.check(not PropAwakening.is_dashing(f), "but not the recovery after it")
	t.done()


func test_a_fast_dash_cannot_skip_a_prop() -> void:
	print("awakened props: the whole path since last tick is swept")
	var s := _lined()
	var w := PropAwakening.new()
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(_c().x - 2.0, 0, _c().y)
	w.remember(s)
	f.pos = Vector3(_c().x + 2.0, 0, _c().y)  # 4 m in one tick: jumped right over it
	t.check(w.passed(f, _c(), Rules.ZEN_STONE_RADIUS), "a path through the stone counts though neither end touches it")
	w.remember(s)
	f.pos = Vector3(_c().x + 5.0, 0, _c().y)
	t.check(not w.passed(f, _c(), Rules.ZEN_STONE_RADIUS), "a path moving away from it does not")
	f.pos = Vector3(_c().x - 2.0, 0, _c().y + 2.0)
	w.remember(s)
	f.pos = Vector3(_c().x + 2.0, 0, _c().y + 2.0)
	t.check(not w.passed(f, _c(), Rules.ZEN_STONE_RADIUS), "a path 2 m to the side does not")
	t.done()


func test_dodge_through_wakes_the_stone() -> void:
	print("zen garden stone: dodging through it wakes it, and the dodge goes straight through")
	var s := _lined()
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 12)
	var wakes := Kit.of(evs, "prop_wake", "stone")
	t.check(wakes.size() == 1 and int(wakes[0]["by"]) == 1 and int(wakes[0]["to"]) == 2,
		"one prop_wake by fighter 1 at fighter 2 (%s)" % [wakes])
	var f1: Fighter = s.fighters[1]
	t.check(f1.pos.x > _c().x + 0.5, "the dodge carried on through the stone (x %.2f)" % f1.pos.x)
	t.check(Kit.of(evs, "prop_bump").is_empty(), "nobody bumped the stone")
	t.check(_stone(s).is_awake(0) or not Kit.of(evs, "prop_hit").is_empty(), "the stone is awake (or already struck)")
	t.done()


func test_walking_into_it_does_not_wake_it() -> void:
	print("zen garden stone: walking into it only shoves it")
	var s := _lined()
	var evs := Kit.run(s, {}, 0)
	for k in 40:
		s.step({1: Kit.frame(Vector2(1, 0))})
		evs.append_array(s.events)
	t.check(Kit.of(evs, "prop_wake").is_empty() and not _stone(s).is_awake(0), "no awakening from a walk")
	t.done()


func test_signature_dash_through_wakes_the_stone() -> void:
	print("zen garden stone: Panda's Rolling Ball through the stone wakes it")
	var s := _lined(4.0, [], [], {})
	(s.fighters[2] as Fighter).pos = Vector3(-5, 0, -4)  # out of the Rolling Ball's path
	var evs := Kit.signature(s, 1, Vector2(1, 0), 10)
	var wakes := Kit.of(evs, "prop_wake", "stone")
	t.check(wakes.size() == 1 and int(wakes[0]["by"]) == 1, "the Rolling Ball woke it (%s)" % [wakes])
	t.done()


func test_awake_stone_rolls_at_and_bowls_the_opponent() -> void:
	print("zen garden stone: awake, it rolls at the nearest opponent and bowls them over")
	var s := _lined(4.0)
	var f2: Fighter = s.fighters[2]
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 60)
	var hits := Kit.of(evs, "prop_hit", "stone")
	t.check(hits.size() >= 1 and int(hits[0]["to"]) == 2 and bool(hits[0].get("wake", false)),
		"an awakened hit on fighter 2 (%s)" % [hits])
	t.check(f2.balance <= Rules.BALANCE_MAX - Rules.ZEN_STONE_WAKE_DRAIN + 0.01,
		"fighter 2 lost the stone's balance (%.1f)" % f2.balance)
	t.check(f2.pos.x > _c().x + 4.5, "and was bowled away from it (x %.2f)" % f2.pos.x)
	t.check(not _stone(s).is_awake(0), "the glow ends on impact")
	t.check((s.fighters[1] as Fighter).balance == Rules.BALANCE_MAX, "the dasher was never touched")
	t.done()


func test_awake_stone_homes_but_not_perfectly() -> void:
	print("zen garden stone: it turns toward a target off to the side, gently")
	var s := _lined(0.0, [], [], {})
	(s.fighters[2] as Fighter).pos = Vector3(_c().x, 0, _c().y + 4.0)  # off to the side
	Kit.dodge(s, 1, Vector2(1, 0), 3)
	var st := _stone(s)
	t.check(st.is_awake(0), "awake")
	var v := st.vel[0]
	t.check(v.y > 0.5, "it heads toward fighter 2 (%.2f, %.2f)" % [v.x, v.y])
	var heading := v.angle()
	Kit.run(s, {}, 1)
	var turned := absf(angle_difference(heading, st.vel[0].angle()))
	t.check(turned <= Rules.ZEN_STONE_WAKE_TURN * Rules.DT + 0.001, "it turns at most %.3f rad a tick (%.3f)" % [Rules.ZEN_STONE_WAKE_TURN * Rules.DT, turned])
	t.done()


func test_awake_stone_targets_opponent_not_teammate() -> void:
	print("zen garden stone: Teams: it goes for the nearest opponent, passing a nearer teammate")
	# Fighter 3, the dasher's teammate, stands right in the way; fighter 2 is the opponent.
	var mate := Vector3(_c().x + 1.8, 0, _c().y)
	var s := _lined(4.0, [], [mate], {1: 0, 2: 1, 3: 0})
	var f3: Fighter = s.fighters[3]
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 60)
	var wakes := Kit.of(evs, "prop_wake", "stone")
	t.check(not wakes.is_empty() and int(wakes[0]["to"]) == 2, "it is sent at fighter 2, not teammate 3")
	t.check(f3.balance == Rules.BALANCE_MAX and f3.state != Fighter.State.KNOCKBACK, "the teammate it rolled through is untouched")
	var hits := Kit.of(evs, "prop_hit", "stone")
	t.check(not hits.is_empty() and int(hits[0]["to"]) == 2, "fighter 2 is bowled over")
	t.done()


func test_dodge_and_parry_against_an_awake_stone() -> void:
	print("zen garden stone: the target can dodge through it, or parry it back at the dasher")
	var s := _lined(3.0)
	Kit.dodge(s, 1, Vector2(1, 0), 4)
	var f2: Fighter = s.fighters[2]
	var st := _stone(s)
	# Fighter 2 parries as the stone arrives.
	var parried := false
	for k in 40:
		var close := st.pos[0].distance_to(Kit.flat(f2)) < 1.9
		s.step({2: Kit.frame(Vector2.ZERO, Vector2(-1, 0), false, false) if not close else _parry()})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "prop_parry":
				parried = true
		if parried:
			break
	t.check(parried, "fighter 2 parried the stone")
	t.check(st.is_awake(0) and st.wake_by[0] == 2 and st.wake_to[0] == 1, "now it rolls for fighter 2, at fighter 1")
	t.done()


func _parry() -> InputFrame:
	var f := InputFrame.new()
	f.parry = true
	return f


func test_stone_cooldown() -> void:
	print("zen garden stone: it cannot wake again until its cooldown is over")
	var s := _lined(4.0)
	Kit.dodge(s, 1, Vector2(1, 0), 60)
	var st := _stone(s)
	t.check(not st.is_awake(0) and st.wake_cd[0] > 0.0, "asleep after the hit, cooling down (%.2f s)" % st.wake_cd[0])
	# Fighter 2 may have been bowled clean off: stand it back up, out of the way.
	var f2: Fighter = s.fighters[2]
	f2.state = Fighter.State.NORMAL
	f2.vel = Vector3.ZERO
	f2.pos = Vector3(-5, 0, -4)
	s.phase = RoundSim.Phase.FIGHT
	# Dash through it again straight away, toward the middle.
	var f1: Fighter = s.fighters[1]
	f1.pos = Vector3(st.pos[0].x + 1.6, 0, st.pos[0].y)
	f1.dodge_cooldown = 0.0
	var again := Kit.dodge(s, 1, Vector2(-1, 0), 8)
	t.check(Kit.of(again, "prop_wake").is_empty(), "a second dash during the cooldown does nothing")
	st.wake_cd[0] = 0.0
	st.vel[0] = Vector2.ZERO
	st.state[0] = LooseProps.REST
	f1.pos = Vector3(st.pos[0].x + 1.6, 0, st.pos[0].y)
	f1.dodge_cooldown = 0.0
	f1.state = Fighter.State.NORMAL
	var later := Kit.dodge(s, 1, Vector2(-1, 0), 8)
	t.check(Kit.of(later, "prop_wake").size() == 1, "after it, the next dash wakes it again")
	t.done()


func test_awake_stone_syncs_and_resets() -> void:
	print("zen garden stone: the awakening rides in the snapshot and is gone next Round")
	var s := _lined(6.0)
	Kit.dodge(s, 1, Vector2(1, 0), 4)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	var cs := client.get("stones") as LooseProps
	t.check(cs.is_awake(0) and is_equal_approx(cs.wake_left[0], _stone(s).wake_left[0]) and cs.wake_to[0] == 2,
		"the client sees it awake, after fighter 2")
	var old := client.to_array().slice(0, LooseProps.STRIDE)
	var older := Hazard.make(ID)
	older.apply_array(old)
	t.check(not (older.get("stones") as LooseProps).is_awake(0), "an older, shorter array reads as asleep")
	var next := _lined()
	t.check(not _stone(next).is_awake(0) and _stone(next).wake_cd[0] == 0.0, "next Round it sleeps, ready")
	t.done()


func test_awakening_leaves_prediction_alone() -> void:
	print("zen garden stone: the dasher's own replayed dodge matches the server's")
	var s := _lined(6.0)
	var f1: Fighter = s.fighters[1]
	var snap := f1.to_array()
	var hz := s.hazard.to_array()
	var inputs: Array[InputFrame] = [Kit.frame(Vector2(1, 0), Vector2(1, 0), true)]
	for k in 10:
		inputs.append(Kit.frame())
	for k in inputs.size():
		s.step({1: inputs[k]})
	var client := Fighter.new()
	client.set_animal("panda")
	client.apply_array(snap)
	var chz := Hazard.make(ID)
	chz.apply_array(hz)
	for k in inputs.size():
		client.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, chz)
	t.check(client.pos.is_equal_approx(f1.pos), "replayed %.2f, server %.2f: the stone no longer shoves the dasher" % [client.pos.x, f1.pos.x])
	t.done()


func test_bots_dash_through_props_lined_up() -> void:
	print("bots: a bot with the stone between it and its opponent dashes through it now and then")
	var woke := 0
	for seed_value in [11, 22, 33]:
		var s := _lined(3.0)
		var brain := BotBrain.new(seed_value)
		for k in 120:
			s.step({1: brain.think_in_sim(s, 1)})
			if not Kit.of(s.events, "prop_wake").is_empty():
				woke += 1
				break
	t.check(woke >= 2, "%d of 3 bots woke the stone within 4 s" % woke)
	var none := Kit.sim(ID, [Vector3(-4, 0, -4), Vector3(-4, 0, 1)])
	var brain2 := BotBrain.new(5)
	var ev: Array = []
	for k in 60:
		none.step({1: brain2.think_in_sim(none, 1)})
		ev.append_array(none.events)
	t.check(Kit.of(ev, "prop_wake").is_empty(), "with nothing lined up it just fights")
	t.done()


func test_flash_cut_through_wakes_the_stone() -> void:
	print("zen garden stone: a Flash Cut slices straight through the stone and wakes it")
	var s := _lined(0.0)
	(s.fighters[2] as Fighter).pos = Vector3(-5, 0, -4)
	var evs := Kit.flash_cut(s, 1, Vector2(1, 0), 10)
	t.check(not Kit.of(evs, "flash_cut").is_empty(), "the Flash Cut ran")
	var wakes := Kit.of(evs, "prop_wake", "stone")
	t.check(wakes.size() == 1 and int(wakes[0]["by"]) == 1, "and woke the stone (%s)" % [wakes])
	t.check((s.fighters[1] as Fighter).pos.x > _c().x + 1.0, "passing through it")
	t.done()
