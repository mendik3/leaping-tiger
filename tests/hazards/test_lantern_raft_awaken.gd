extends RefCounted
## Lantern Raft: a crate awakened by a dash becomes a golden battering ram
## (LooseProps "roll").

const ID := "lantern_raft"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _crates(s: RoundSim) -> LooseProps:
	return s.hazard.get("crates") as LooseProps


func _c() -> Vector2:
	return Rules.RAFT_CRATE_SPOTS[0]


func _lined(beyond := 3.5, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_dodge_through_rams_the_opponent() -> void:
	print("lantern raft crate: dodged through, it rams the nearest opponent")
	var s := _lined()
	var f2: Fighter = s.fighters[2]
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 40)
	var wakes := Kit.of(evs, "prop_wake", "crate")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "the crate woke, aimed at fighter 2")
	var hits := Kit.of(evs, "prop_hit", "crate")
	t.check(not hits.is_empty() and int(hits[0]["to"]) == 2 and bool(hits[0].get("wake", false)), "it rammed fighter 2")
	t.check(f2.balance <= Rules.BALANCE_MAX - Rules.RAFT_CRATE_WAKE_DRAIN + 0.01, "fighter 2 lost balance (%.1f)" % f2.balance)
	t.check(not _crates(s).is_awake(0) and _crates(s).wake_cd[0] > 0.0, "the glow ends on impact; it cools down")
	t.done()


func test_signature_dash_and_teammate() -> void:
	print("lantern raft crate: a Rolling Ball wakes it; Teams: it skips the teammate")
	var mate := Vector3(_c().x + 1.6, 0, _c().y + 0.3)
	var s := _lined(3.5, [], [mate], {1: 0, 2: 1, 3: 0})
	var evs := Kit.signature(s, 1, Vector2(0.995, 0.0995).normalized(), 3)
	var wakes := Kit.of(evs, "prop_wake", "crate")
	t.check(wakes.size() == 1 and int(wakes[0]["to"]) == 2, "woken by the Rolling Ball, aimed at fighter 2, not teammate 3")
	evs.append_array(Kit.run(s, {}, 40))
	for ev: Dictionary in Kit.of(evs, "prop_hit"):
		t.check(int(ev["to"]) != 3, "the crate never hits teammate 3")
	t.check((s.fighters[3] as Fighter).balance == Rules.BALANCE_MAX, "teammate 3 keeps full balance")
	t.done()


func test_crate_syncs_and_resets() -> void:
	print("lantern raft crate: the awakening rides after the tilt in the snapshot")
	var s := _lined(6.0)
	Kit.dodge(s, 1, Vector2(1, 0), 4)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	t.check((client.get("crates") as LooseProps).is_awake(0), "the client sees the crate awake")
	t.check((client.get("tilt") as Vector2).is_equal_approx(s.hazard.get("tilt")), "and the same tilt")
	t.check(not _crates(_lined()).is_awake(0), "next Round it sleeps")
	t.done()
