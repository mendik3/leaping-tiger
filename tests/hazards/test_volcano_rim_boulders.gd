extends RefCounted
## Volcano Rim: boulders that crack and burst.

const ID := "volcano_rim"
const VolcanoRim := preload("res://scripts/shared/hazards/volcano_rim.gd")

var t: RuleTests


func _spot(i: int) -> Vector2:
	return Rules.VOLCANO_ROCK_SPOTS[i]


func _watch(sim: RoundSim, n: int, kind: String, inputs := {}) -> Array:
	var seen: Array = []
	for k in n:
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == kind:
				seen.append(ev)
	return seen


## Fighter 1 1.3m on the centre side of boulder i, fighter 2 far away.
func _at_rock(i: int) -> RoundSim:
	var c := _spot(i)
	var from := c - c.normalized() * 1.3
	return t.fight_on(ID, Vector3(from.x, 0, from.y), Vector3(-c.x, 0, -c.y))


func _chop(sim: RoundSim, i: int) -> void:
	t.swing_at(sim, 6, _spot(i).normalized())
	t.run(sim, int(Rules.SWING_RECOVERY * Rules.TICK_RATE) + 2)


func test_boulders_are_placed_clear() -> void:
	print("volcano rim boulders: clear of spawns, spawn lanes and cracks")
	var ok := true
	for i in Rules.VOLCANO_ROCK_SPOTS.size():
		var c := _spot(i)
		if VolcanoRim.crack_distance(c) < Rules.VOLCANO_POOL_RADIUS + 0.2:
			ok = false
		for players in [2, 3, 4]:
			for k in players:
				var ang := TAU * float(k) / float(players)
				var spawn := Vector2(cos(ang), sin(ang)) * Rules.SPAWN_RADIUS
				if Geometry2D.get_closest_point_to_segment(c, spawn, Vector2.ZERO).distance_to(c) < Rules.VOLCANO_ROCK_RADIUS + 0.75:
					ok = false
				if c.distance_to(spawn) < Rules.VOLCANO_POOL_RADIUS + 1.0:
					ok = false
	t.check(ok, "%d boulders" % Rules.VOLCANO_ROCK_SPOTS.size())
	t.done()


func test_boulder_is_solid_and_cover() -> void:
	print("volcano rim boulders: solid to walk into, and a swing cannot pass")
	var hz := Hazard.make(ID)
	var c := _spot(1)
	var dir := c.normalized()
	var start := c - dir * 3.0
	var f := t.fighter("medium", Vector3(start.x, 0, start.y))
	for k in 30:
		f.step(t.frame(dir), Rules.DT, Rules.ARENA_RADIUS, hz)
	var d := Vector2(f.pos.x, f.pos.z).distance_to(c)
	t.check(is_equal_approx(d, Rules.VOLCANO_ROCK_RADIUS + f.stat("radius")), "stopped at its edge (%.3f)" % d)
	var back := c - dir * 1.3
	var past := c + dir * 1.3
	var sim := t.fight_on(ID, Vector3(back.x, 0, back.y), Vector3(past.x, 0, past.y))
	t.swing_at(sim, 6, dir)
	t.check((sim.fighters[2] as Fighter).state != Fighter.State.KNOCKBACK, "the fighter behind it is sheltered")
	t.done()


func test_cracked_boulder_glows_then_bursts() -> void:
	print("volcano rim boulders: %d cracks, a fuse, then a burst that throws everyone near" % Rules.VOLCANO_ROCK_HITS)
	var sim := _at_rock(1)
	var hz := sim.hazard
	var f1: Fighter = sim.fighters[1]
	for k in Rules.VOLCANO_ROCK_HITS - 1:
		_chop(sim, 1)
	t.check(not hz.call("is_fusing", 1), "one crack short: no fuse yet")
	t.swing_at(sim, 6, _spot(1).normalized())
	t.check(hz.call("is_fusing", 1) and not hz.call("has_burst", 1), "the last crack lights the fuse")
	var bursts := _watch(sim, int(Rules.VOLCANO_ROCK_FUSE * Rules.TICK_RATE) - 3, "rock_burst")
	t.check(bursts.is_empty(), "the fuse burns for %.1fs" % Rules.VOLCANO_ROCK_FUSE)
	var before := f1.balance
	bursts = _watch(sim, 5, "rock_burst")
	t.check(bursts.size() == 1, "then it bursts")
	t.check(f1.state == Fighter.State.KNOCKBACK, "the swinger, still beside it, is thrown")
	var out := Vector2(f1.vel.x, f1.vel.z).dot(-_spot(1).normalized())
	t.check(out > 1.0, "outward from the boulder (%.1f m/s)" % out)
	t.check(f1.balance < before - 10.0, "and shaken (%.0f -> %.0f)" % [before, f1.balance])
	var inside := Vector3(_spot(1).x, 0, _spot(1).y)
	t.check(hz.resolve_solid(inside, 0.5) == inside, "no longer solid")
	t.done()


func test_running_from_the_fuse_is_safe() -> void:
	print("volcano rim boulders: a fighter who runs from the glow is not caught")
	var sim := _at_rock(0)
	for k in Rules.VOLCANO_ROCK_HITS:
		_chop(sim, 0)
	var f1: Fighter = sim.fighters[1]
	var away := -_spot(0).normalized()
	_watch(sim, int(Rules.VOLCANO_ROCK_FUSE * Rules.TICK_RATE) + 5, "rock_burst", {1: t.frame(away)})
	t.check(f1.state != Fighter.State.KNOCKBACK, "it got clear in time")
	t.done()


func test_lava_pool_drains() -> void:
	print("volcano rim boulders: a burst boulder leaves a lava pool that drains")
	var sim := _at_rock(2)
	sim.hazard.set("burst_mask", 1 << 2)
	var f1: Fighter = sim.fighters[1]
	f1.pos = Vector3(_spot(2).x, 0, _spot(2).y)
	t.run(sim, 30)
	t.check(f1.balance < Rules.BALANCE_MAX - 15.0, "a second in the pool: balance %.0f" % f1.balance)
	t.done()


func test_slammed_fighter_cracks_a_boulder() -> void:
	print("volcano rim boulders: a fighter knocked into a boulder cracks it, once")
	var c := _spot(1)
	var dir := c.normalized()
	var start := c - dir * 2.0
	var sim := t.fight_on(ID, Vector3(start.x, 0, start.y), Vector3(6, 0, 6))
	(sim.fighters[1] as Fighter).launch(Vector3(dir.x * 8.0, 2.0, dir.y * 8.0))
	_watch(sim, 30, "rock_crack")
	t.check((sim.hazard.get("cracks") as Array)[1] == Rules.VOLCANO_ROCK_CRACK_BODY, "one crack")
	t.done()


func test_prediction_with_boulders() -> void:
	print("volcano rim boulders: client replay matches the server around boulders, standing and burst")
	for burst in [0, 1 << 1]:
		var hz := Hazard.make(ID)
		hz.set("burst_mask", burst)
		var c := _spot(1)
		var server := t.fighter("heavy", Vector3(c.x + 1.4, 0, c.y))
		var inputs := t.random_inputs(150, 41)
		for k in 40:
			inputs[k] = t.frame(Vector2(-1, 0))
		var snap: Array = []
		for k in inputs.size():
			server.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, hz)
			if k == 19:
				snap = server.to_array()
		var client := Fighter.new()
		client.archetype = "heavy"
		client.apply_array(snap)
		var chz := Hazard.make(ID)
		chz.apply_array(hz.to_array())
		for k in range(20, inputs.size()):
			client.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, chz)
		t.check(client.pos.is_equal_approx(server.pos), "burst mask %d: replay equals server" % burst)
	t.done()


func test_boulders_back_next_round() -> void:
	print("volcano rim boulders: whole again next Round; outer ones fall with sudden death")
	var sim := _at_rock(1)
	sim.hazard.set("burst_mask", 7)
	var next := _at_rock(1)
	t.check(int(next.hazard.get("burst_mask")) == 0, "every boulder stands next Round")
	next.fight_time = Rules.SUDDEN_DEATH_AT + Rules.SUDDEN_DEATH_DURATION
	var falls := _watch(next, 1, "rock_fall")
	t.check(falls.size() == Rules.VOLCANO_ROCK_SPOTS.size(), "sudden death takes the boulders past its edge")
	t.done()
