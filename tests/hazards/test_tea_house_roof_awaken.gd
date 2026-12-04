extends RefCounted
## Tea House Roof: dashing over a loose tile wakes a volley of tiles that skid
## at the dasher's opponents (LooseProps "roll" with a volley).

const ID := "tea_house_roof"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _tiles(s: RoundSim) -> LooseProps:
	return s.hazard.get("tiles") as LooseProps


func _c() -> Vector2:
	return Rules.ROOF_TILE_SPOTS[0]


func test_dodge_over_a_tile_looses_a_volley() -> void:
	print("tea house roof tiles: a dodge over one wakes a volley at the opponent")
	var s := Kit.sim(ID, [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + 3.5, 0, _c().y - 1.0)])
	var f2: Fighter = s.fighters[2]
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 45)
	var wakes := Kit.of(evs, "prop_wake", "tile")
	t.check(wakes.size() == Rules.ROOF_TILE_WAKE_VOLLEY, "%d tiles woke together" % wakes.size())
	t.check(wakes.all(func(ev: Dictionary) -> bool: return int(ev["to"]) == 2), "all of them at fighter 2")
	var hits := Kit.of(evs, "prop_hit", "tile")
	t.check(not hits.is_empty() and int(hits[0]["to"]) == 2 and bool(hits[0]["break"]), "a tile shatters on fighter 2")
	t.check(f2.balance <= Rules.BALANCE_MAX - Rules.ROOF_TILE_WAKE_DRAIN + 0.01, "fighter 2 lost balance (%.1f)" % f2.balance)
	t.check((s.fighters[1] as Fighter).balance == Rules.BALANCE_MAX, "the dasher is untouched")
	t.done()


func test_volley_spreads_over_opponents_and_skips_teammates() -> void:
	print("tea house roof tiles: with two opponents the volley splits; a teammate is skipped")
	var s := Kit.sim(ID, [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + 3.0, 0, _c().y), Vector3(-1.0, 0, -3.0),
		Vector3(_c().x + 1.6, 0, _c().y - 1.2)], [], {1: 0, 2: 1, 3: 1, 4: 0})
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 4)
	var to := {}
	for ev: Dictionary in Kit.of(evs, "prop_wake", "tile"):
		to[int(ev["to"])] = true
	t.check(to.has(2) and to.has(3) and not to.has(4), "tiles go at fighters 2 and 3, never teammate 4 (%s)" % [to.keys()])
	evs.append_array(Kit.run(s, {}, 45))
	t.check((s.fighters[4] as Fighter).balance == Rules.BALANCE_MAX, "teammate 4 is untouched")
	t.done()


func test_signature_dash_cooldown_sync_reset() -> void:
	print("tea house roof tiles: a Rolling Ball wakes them; synced; rested tiles only; fresh next Round")
	var s := Kit.sim(ID, [Vector3(_c().x - 1.6, 0, _c().y), Vector3(-3.0, 0, -4.0)])
	var evs := Kit.signature(s, 1, Vector2(1, 0), 3)
	t.check(not Kit.of(evs, "prop_wake", "tile").is_empty(), "the Rolling Ball woke tiles")
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	var woke := 0
	for i in (client.get("tiles") as LooseProps).count():
		if (client.get("tiles") as LooseProps).is_awake(i):
			woke += 1
	t.check(woke >= 1, "the client sees %d awake tiles" % woke)
	t.check(not _tiles(Kit.sim(ID, [Vector3(5, 0, 5), Vector3(-5, 0, -5)])).is_awake(0), "next Round they sleep")
	t.done()
