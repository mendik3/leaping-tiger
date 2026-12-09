extends RefCounted
## Frozen Pond: dashing across thin ice sends a frost crack racing at the
## dasher's nearest opponent, freezing their feet.

const ID := "frozen_pond"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _c() -> Vector2:
	return Rules.ICE_THIN_SPOTS[0]


func _lined(beyond := 3.5, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_dodge_across_thin_ice_freezes_the_opponent() -> void:
	print("frozen pond thin ice: a dodge across it sends a frost crack that freezes the opponent")
	var s := _lined()
	var f2: Fighter = s.fighters[2]
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 30)
	var wakes := Kit.of(evs, "prop_wake", "ice")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "the patch woke, at fighter 2")
	var frozen := Kit.of(evs, "ice_freeze")
	t.check(frozen.size() == 1 and int(frozen[0]["id"]) == 2, "fighter 2 is frozen")
	t.check(is_equal_approx(f2.balance, Rules.BALANCE_MAX - Rules.ICE_WAKE_DRAIN) or f2.balance < Rules.BALANCE_MAX - Rules.ICE_WAKE_DRAIN,
		"and lost %.0f balance (%.1f)" % [Rules.ICE_WAKE_DRAIN, f2.balance])
	t.check(absf(f2.pos.x - (_c().x + 3.5)) < 0.05, "popped straight up, not pushed (x %.2f)" % f2.pos.x)
	var hz: Hazard = s.hazard
	t.check((hz.get("cracks") as Array)[0] == 0, "the patch itself is not cracked")
	t.check(float((hz.get("wake_cd") as Array)[0]) > 0.0, "it rests before it can wake again")
	t.done()


func test_walking_and_dodging_target() -> void:
	print("frozen pond thin ice: walking across does nothing; the target can roll over the crack")
	var s := _lined()
	var evs: Array = []
	for k in 30:
		s.step({1: Kit.frame(Vector2(1, 0))})
		evs.append_array(s.events)
	t.check(Kit.of(evs, "prop_wake").is_empty(), "no wake from a walk")
	var d := _lined()
	Kit.dodge(d, 1, Vector2(1, 0), 4)
	var e := Kit.run(d, {2: Kit.frame(Vector2(0, 1), Vector2(0, 1), true)}, 6)
	t.check(Kit.of(e, "ice_freeze").is_empty(), "a dodge skims the crack while it lasts")
	t.done()


func test_parry_sends_frost_crack_back() -> void:
	var s := _lined()
	var f2: Fighter = s.fighters[2]
	Kit.dodge(s, 1, Vector2.RIGHT, 4)
	var tip_positions: Array = s.hazard.get("run_pos")
	var contact := Rules.ICE_WAKE_REACH + f2.stat("radius") * 0.5
	for k in 30:
		if Kit.flat(f2).distance_to(tip_positions[0]) <= contact + 0.75:
			break
		s.step({})
	var evs := Kit.run(s, {2: Kit.parry()}, 40)
	var returns := Kit.of(evs, "prop_parry", "ice")
	t.check(returns.size() == 1 and int(returns[0]["to"]) == 1, "the Parry sends the frost crack back at the sender")
	var frozen := Kit.of(evs, "ice_freeze")
	t.check(frozen.size() == 1 and int(frozen[0]["id"]) == 1 and int(frozen[0]["by"]) == 2,
		"only the sender is frozen by the returned crack")
	t.done()


func test_signature_dash_teammate_and_cooldown() -> void:
	print("frozen pond thin ice: a Rolling Ball wakes it; Teams: the crack passes the teammate; cooldown")
	var mate := Vector3(_c().x + 1.8, 0, _c().y)
	var s := _lined(3.5, [], [mate], {1: 0, 2: 1, 3: 0})
	var evs := Kit.signature(s, 1, Vector2(1, 0), 6)
	t.check(Kit.of(evs, "prop_wake", "ice").size() == 1, "the Rolling Ball woke the patch")
	evs.append_array(Kit.run(s, {}, 40))
	var frozen := Kit.of(evs, "ice_freeze")
	t.check(not frozen.is_empty() and frozen.all(func(ev: Dictionary) -> bool: return int(ev["id"]) == 2),
		"only opponent 2 is frozen (%s)" % [frozen])
	t.check((s.fighters[3] as Fighter).balance == Rules.BALANCE_MAX, "teammate 3 is untouched")
	var f1: Fighter = s.fighters[1]
	f1.pos = Vector3(_c().x - 1.6, 0, _c().y)
	f1.state = Fighter.State.NORMAL
	f1.dodge_cooldown = 0.0
	t.check(Kit.of(Kit.dodge(s, 1, Vector2(1, 0), 6), "prop_wake").is_empty(), "no second wake while it rests")
	t.done()


func test_frost_crack_syncs_and_resets() -> void:
	print("frozen pond thin ice: the racing crack rides in the snapshot; fresh next Round")
	var s := _lined(6.0)
	Kit.dodge(s, 1, Vector2(1, 0), 4)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	var left := float((client.get("run_left") as Array)[0])
	var at: Vector2 = (client.get("run_pos") as Array)[0]
	t.check(left > 0.0 and at.distance_to((s.hazard.get("run_pos") as Array)[0]) < 0.001, "the client sees the crack at %s" % at)
	t.check(float((Hazard.make(ID).get("run_left") as Array)[0]) == 0.0, "a new Round has none")
	t.done()
