extends RefCounted
## Bamboo Grove: a dash into a standing cluster fells it toward the dasher's
## nearest opponent, whacking whoever of them is under it.

const ID := "bamboo_grove"
const Kit := preload("res://tests/hazards/wake_kit.gd")
const INNER := 4  ## an inner cluster, clear of the edge

var t: RuleTests


func _c() -> Vector2:
	return Rules.STALK_SPOTS[INNER]


func _lined(beyond := 2.5, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_dash_fells_the_stalks_onto_the_opponent() -> void:
	print("bamboo grove: a dodge into a cluster fells it onto the opponent")
	var s := _lined()
	var f1: Fighter = s.fighters[1]
	var f2: Fighter = s.fighters[2]
	var bamboo := s.hazard
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 4)
	var wakes := Kit.of(evs, "prop_wake", "stalk")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "it woke, falling toward fighter 2")
	t.check(f1.pos.x < _c().x - Rules.STALK_RADII[INNER] - 0.3, "the dodge stopped against it (x %.2f)" % f1.pos.x)
	t.check(not bamboo.call("is_standing", INNER), "the cluster is down (no longer solid)")
	var hits := Kit.of(evs, "stalk_hit")
	t.check(not hits.is_empty() and float(hits[0]["dx"]) > 0.9, "it topples toward fighter 2")
	evs.append_array(Kit.run(s, {}, int(Rules.STALK_WAKE_DELAY * Rules.TICK_RATE) + 2))
	var whacks := Kit.of(evs, "stalk_whack")
	t.check(whacks.size() == 1 and int(whacks[0]["id"]) == 2, "the stalks land on fighter 2")
	t.check(f2.balance <= Rules.BALANCE_MAX - Rules.STALK_WAKE_DRAIN + 0.01 and f2.state == Fighter.State.KNOCKBACK,
		"knocked flat, %.1f balance" % f2.balance)
	t.check(f1.balance == Rules.BALANCE_MAX, "the dasher is untouched")
	t.done()


func test_walking_into_stalks_does_nothing() -> void:
	print("bamboo grove: walking into a cluster does not fell it")
	var s := _lined()
	var evs: Array = []
	for k in 30:
		s.step({1: Kit.frame(Vector2(1, 0))})
		evs.append_array(s.events)
	t.check(Kit.of(evs, "prop_wake").is_empty() and s.hazard.call("is_standing", INNER), "still standing")
	t.done()


func test_parry_sends_falling_stalks_back() -> void:
	var s := _lined()
	Kit.dodge(s, 1, Vector2.RIGHT, 4)
	var fall_times: Array = s.hazard.get("fall_at")
	for k in 20:
		if float(fall_times[INNER]) - s.fight_time <= Rules.DT * 2.0:
			break
		s.step({})
	var evs := Kit.run(s, {2: Kit.parry()}, 20)
	var returns := Kit.of(evs, "prop_parry", "stalk")
	t.check(returns.size() == 1 and int(returns[0]["to"]) == 1, "the Parry redirects the fall toward the sender")
	var hits := Kit.of(evs, "stalk_whack")
	t.check(hits.size() == 1 and int(hits[0]["id"]) == 1 and int(hits[0]["by"]) == 2,
		"only the sender is whacked by the returned stalks")
	t.done()


func test_stampede_fells_and_teammate_spared() -> void:
	print("bamboo grove: a Rhino's Stampede into a cluster fells it; Teams: the teammate under it is spared")
	var mate := Vector3(_c().x + 1.5, 0, _c().y + 0.2)
	var s := _lined(2.8, ["rhino", "panda", "panda"], [mate], {1: 0, 2: 1, 3: 0})
	var evs := Kit.signature(s, 1, Vector2(1, 0), 25)
	var wakes := Kit.of(evs, "prop_wake", "stalk")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "the Stampede felled it toward fighter 2")
	t.check(Kit.of(evs, "stalk_whack").all(func(ev: Dictionary) -> bool: return int(ev["id"]) == 2), "only fighter 2 is whacked")
	t.check((s.fighters[3] as Fighter).balance == Rules.BALANCE_MAX, "teammate 3 under the fall is untouched")
	t.done()


func test_felled_cluster_syncs_for_prediction() -> void:
	print("bamboo grove: a dash-felled cluster is synced, so the client walks through where it stood")
	var s := _lined(5.0)
	Kit.dodge(s, 1, Vector2(1, 0), 4)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	var at := Vector3(_c().x, 0, _c().y)
	t.check(client.resolve_solid(at, 0.5) == at, "the client no longer sees it solid")
	t.check(Hazard.make(ID).resolve_solid(at, 0.5) != at, "a new Round stands it up again")
	t.done()


func test_flash_cut_fells_stalks() -> void:
	print("bamboo grove: a Flash Cut into a cluster stops there and fells it")
	var s := _lined(3.0)
	var evs := Kit.flash_cut(s, 1, Vector2(1, 0), 4)
	t.check(Kit.of(evs, "prop_wake", "stalk").size() == 1 and not s.hazard.call("is_standing", INNER), "felled")
	t.done()
