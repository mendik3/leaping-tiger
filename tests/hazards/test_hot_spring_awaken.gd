extends RefCounted
## Hot Spring: a bucket awakened by a dash hops onto an opponent's head
## (LooseProps "hat").

const ID := "hot_spring"
const Kit := preload("res://tests/hazards/wake_kit.gd")

var t: RuleTests


func _buckets(s: RoundSim) -> LooseProps:
	return s.hazard.get("buckets") as LooseProps


func _c() -> Vector2:
	return Rules.HS_BUCKET_SPOTS[0]


## Fighter 1 1.6 m before bucket 0 on the +x line, fighter 2 `beyond` past it.
func _lined(beyond := 3.0, animals: Array = [], more: Array = [], teams := {}) -> RoundSim:
	var spots: Array = [Vector3(_c().x - 1.6, 0, _c().y), Vector3(_c().x + beyond, 0, _c().y)]
	spots.append_array(more)
	return Kit.sim(ID, spots, animals, teams)


func test_dodge_through_puts_the_bucket_on_a_head() -> void:
	print("hot spring bucket: dodged through, it hops onto the opponent's head")
	var s := _lined()
	var f2: Fighter = s.fighters[2]
	var b := _buckets(s)
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 30)
	t.check(Kit.of(evs, "prop_wake", "bucket").size() == 1, "the bucket woke")
	var hats := Kit.of(evs, "prop_hat", "bucket")
	t.check(hats.size() == 1 and int(hats[0]["to"]) == 2, "it landed on fighter 2's head (%s)" % [hats])
	t.check(b.wake_hat[0] > 0.0 and b.pos[0].distance_to(Kit.flat(f2)) < 0.01, "and rides along on it")
	t.check(f2.balance < Rules.BALANCE_MAX - Rules.HS_BUCKET_WAKE_DRAIN + 0.01, "fighter 2 is shaken (%.1f)" % f2.balance)
	var before := f2.balance
	Kit.run(s, {}, int(Rules.HS_BUCKET_WAKE_HAT_TIME * Rules.TICK_RATE) + 5)
	t.check(f2.balance < before - 5.0, "scalding drips keep draining (%.1f -> %.1f)" % [before, f2.balance])
	t.check(not b.is_awake(0) and b.height[0] < 0.5 and b.wake_cd[0] > 0.0, "then it falls off and rests")
	t.check((s.fighters[1] as Fighter).balance == Rules.BALANCE_MAX, "the dasher is untouched")
	t.done()


func test_signature_dash_wakes_the_bucket() -> void:
	print("hot spring bucket: a Rhino's Stampede through it wakes it")
	var s := _lined(3.0, ["rhino", "panda"])
	(s.fighters[2] as Fighter).pos = Vector3(-4, 0, -4)
	var evs := Kit.signature(s, 1, Vector2(1, 0), 6)
	t.check(Kit.of(evs, "prop_wake", "bucket").size() == 1, "the Stampede woke it")
	t.done()


func test_a_dodge_ducks_the_bucket() -> void:
	print("hot spring bucket: the target can roll out from under it")
	var s := _lined()
	Kit.dodge(s, 1, Vector2(1, 0), 12)
	# Fighter 2 rolls away as it comes down (it steers only on the way up).
	var evs := Kit.run(s, {2: Kit.frame(Vector2(0, 1), Vector2(0, 1), true)}, 30)
	t.check(Kit.of(evs, "prop_hat").is_empty(), "no hat")
	t.check(not _buckets(s).is_awake(0), "the bucket landed and went back to sleep")
	t.done()


func test_bucket_skips_the_teammate() -> void:
	print("hot spring bucket: Teams: aimed at the opponent, never the teammate")
	var mate := Vector3(_c().x + 1.5, 0, _c().y)
	var s := _lined(3.5, [], [mate], {1: 0, 2: 1, 3: 0})
	var evs := Kit.dodge(s, 1, Vector2(1, 0), 30)
	var hats := Kit.of(evs, "prop_hat")
	t.check(not hats.is_empty() and int(hats[0]["to"]) == 2, "it lands on fighter 2")
	t.check((s.fighters[3] as Fighter).balance == Rules.BALANCE_MAX, "teammate 3 is untouched")
	t.done()


func test_bucket_cooldown_sync_and_reset() -> void:
	print("hot spring bucket: cooldown, snapshot and next Round")
	var s := _lined()
	Kit.dodge(s, 1, Vector2(1, 0), 20)
	var client := Hazard.make(ID)
	client.apply_array(s.hazard.to_array())
	var cb := client.get("buckets") as LooseProps
	t.check(cb.wake_hat[0] > 0.0 and cb.wake_to[0] == 2, "the client sees the bucket on fighter 2's head")
	Kit.run(s, {}, 60)
	var b := _buckets(s)
	t.check(b.wake_cd[0] > 0.0, "cooling down after it falls off")
	var f1: Fighter = s.fighters[1]
	f1.pos = Vector3(b.pos[0].x - 1.6, 0, b.pos[0].y)
	f1.state = Fighter.State.NORMAL
	f1.dodge_cooldown = 0.0
	t.check(Kit.of(Kit.dodge(s, 1, Vector2(1, 0), 6), "prop_wake").is_empty(), "no second wake during the cooldown")
	t.check(not _buckets(_lined()).is_awake(0), "next Round every bucket sleeps")
	t.done()
