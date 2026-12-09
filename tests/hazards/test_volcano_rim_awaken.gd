extends RefCounted
## Volcano Rim: a dash into a boulder lights its fuse and knocks it loose, to
## roll at the dasher's nearest opponent and burst.

const ID := "volcano_rim"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _c() -> Vector2:
	return Rules.VOLCANO_ROCK_SPOTS[0]


## Fighter 1 1.6 m before boulder 0 on the +x line, fighter 2 `beyond` past it.
func _lined(beyond := 3.4, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_dash_into_a_boulder_sends_it_rolling() -> void:
	print("volcano rim boulder: a dodge into it stops there and knocks it loose, rolling at the opponent")
	var s := _lined()
	var f1: Fighter = s.fighters[1]
	var f2: Fighter = s.fighters[2]
	var hz: Hazard = s.hazard
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 4)
	var wakes := Kit.of(evs, "prop_wake", "rock")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "the boulder woke, aimed at fighter 2")
	t.check(f1.pos.x < _c().x - Rules.VOLCANO_ROCK_RADIUS - 0.3, "the dodge stopped against it (x %.2f)" % f1.pos.x)
	t.check(hz.call("is_rolling", 0) and not hz.call("is_solid", 0), "it is loose: no longer solid")
	evs.append_array(Kit.run(s, {}, 40))
	var bursts := Kit.of(evs, "rock_burst")
	t.check(bursts.size() == 1 and bool(bursts[0]["wake"]), "it burst")
	t.check(Vector2(float(bursts[0]["x"]), float(bursts[0]["z"])).distance_to(_c()) > 1.0, "away from its spot, at fighter 2")
	t.check(not Kit.of(evs, "burst_hit").filter(func(ev: Dictionary) -> bool: return int(ev["id"]) == 2).is_empty(),
		"fighter 2 is caught in the burst")
	t.check(f1.balance == Rules.BALANCE_MAX or f1.balance > Rules.BALANCE_MAX - 5.0, "the dasher is spared the burst")
	t.check(hz.call("in_pool", Vector3(float(bursts[0]["x"]), 0, float(bursts[0]["z"]))), "the lava pool is left where it burst")
	t.check(not hz.call("in_pool", Vector3(_c().x, 0, _c().y)), "not on the old spot")
	t.check(f2.state == Fighter.State.KNOCKBACK or f2.balance < Rules.BALANCE_MAX, "fighter 2 is thrown")
	t.done()


func test_fuse_runs_out_without_a_target_in_reach() -> void:
	print("volcano rim boulder: an awakened boulder bursts when its fuse runs out")
	var s := _lined(3.4)
	(s.fighters[2] as Fighter).pos = Vector3(-6.0, 0, -3.0)
	var evs := Kit.dodge(s, 1, Vector2(1, 0), int(Rules.VOLCANO_ROCK_WAKE_FUSE * Rules.TICK_RATE) + 6)
	t.check(Kit.of(evs, "prop_wake").size() == 1, "woken")
	t.check(Kit.of(evs, "rock_burst").size() + Kit.of(evs, "rock_fall").size() == 1, "and gone by the end of the fuse")
	t.done()


func test_parry_returns_boulder_to_last_sender() -> void:
	var bystander := Vector3(_c().x, 0, _c().y - 4.0)
	var s := _lined(3.4, [], [bystander])
	var f1: Fighter = s.fighters[1]
	var f2: Fighter = s.fighters[2]
	var f3: Fighter = s.fighters[3]
	var rock_positions: Array = s.hazard.get("rock_pos")
	var contact := Rules.VOLCANO_ROCK_RADIUS + f2.stat("radius")
	Kit.dodge(s, 1, Vector2.RIGHT, 4)
	for k in 40:
		if Kit.flat(f2).distance_to(rock_positions[0]) <= contact + 0.6:
			break
		s.step({})
	# Closer than the sender, but clear of the boulder's line.
	f3.pos = f2.pos + Vector3(0, 0, -2.0)
	var incoming: RoundSim = SimState.restore(SimState.capture(s)) as RoundSim
	var evs := Kit.run(s, {2: Kit.parry()}, 6)
	var returns := Kit.of(evs, "prop_parry", "rock")
	t.check(returns.size() == 1 and int(returns[0]["to"]) == 1, "the boulder returns to its sender over the nearer bystander")
	t.check(Kit.of(evs, "rock_burst").is_empty(), "the boulder keeps rolling on contact with a Parry")
	t.check(f2.state == Fighter.State.NORMAL, "the defender completes the Parry")
	Kit.run(incoming, {2: Kit.parry()}, 6)
	t.check(SimState.checksum(SimState.capture(s)) == SimState.checksum(SimState.capture(incoming)),
		"rollback across a boulder Parry reproduces the same state")
	for k in 40:
		if Kit.flat(f1).distance_to(rock_positions[0]) <= contact + 0.6:
			break
		s.step({})
	evs = Kit.run(s, {1: Kit.parry()}, 45)
	returns = Kit.of(evs, "prop_parry", "rock")
	t.check(returns.size() == 1 and int(returns[0]["to"]) == 2, "a second Parry sends it back to the last parrier")
	var hits := Kit.of(evs, "burst_hit")
	t.check(hits.any(func(ev: Dictionary) -> bool: return int(ev["id"]) == 2), "the boulder reaches and bursts on fighter 2")
	t.check(not hits.any(func(ev: Dictionary) -> bool: return int(ev["id"]) == 1), "the burst spares its current sender")
	t.done()


func test_signature_dash_and_teammates_spared() -> void:
	print("volcano rim boulder: a Stampede into it wakes it; Teams: its burst spares the teammate")
	var mate := Vector3(_c().x + 3.4, 0, _c().y - 1.0)
	var s := _lined(3.4, ["rhino", "panda", "panda"], [mate], {1: 0, 2: 1, 3: 0})
	var evs := Kit.signature(s, 1, Vector2(1, 0), 40)
	t.check(Kit.of(evs, "prop_wake", "rock").size() == 1, "the Stampede woke it")
	t.check(Kit.of(evs, "burst_hit").all(func(ev: Dictionary) -> bool: return int(ev["id"]) == 2), "only fighter 2 is hit")
	t.check((s.fighters[3] as Fighter).balance == Rules.BALANCE_MAX, "teammate 3, right by the burst, is untouched")
	t.done()


func test_awakened_boulder_syncs_for_prediction() -> void:
	print("volcano rim boulder: roll_mask and its spot ride in the snapshot, so prediction sees it loose")
	var s := _lined(4.5)
	Kit.dodge(s, 1, Vector2(1, 0), 6)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	t.check(client.call("is_rolling", 0), "the client sees it rolling")
	t.check((client.get("rock_pos") as Array)[0] == (s.hazard.get("rock_pos") as Array)[0], "at the same spot")
	var at := Vector3(_c().x, 0, _c().y)
	t.check(client.resolve_solid(at, 0.5) == at, "its old spot is no longer solid for the client either")
	var fresh := Hazard.make(ID)
	t.check(fresh.resolve_solid(at, 0.5) != at, "a new Round stands it up, solid, again")
	t.done()


func test_flash_cut_into_a_boulder_wakes_it() -> void:
	print("volcano rim boulder: a Flash Cut stops dead at a boulder and wakes it")
	var s := _lined(4.5)
	var f1: Fighter = s.fighters[1]
	var evs := Kit.flash_cut(s, 1, Vector2(1, 0), 8)
	t.check(Kit.of(evs, "prop_wake", "rock").size() == 1, "the boulder woke")
	t.check(f1.pos.x < _c().x - Rules.VOLCANO_ROCK_RADIUS, "the cut stopped against it (x %.2f)" % f1.pos.x)
	t.done()
