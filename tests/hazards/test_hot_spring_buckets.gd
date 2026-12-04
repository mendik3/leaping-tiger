extends RefCounted
## Hot Spring: wooden buckets (LooseProps) fighters knock about.

const ID := "hot_spring"

var t: RuleTests


func _buckets(sim: RoundSim) -> LooseProps:
	return sim.hazard.get("buckets") as LooseProps


func _spot(i: int) -> Vector2:
	return Rules.HS_BUCKET_SPOTS[i]


func _events(sim: RoundSim, n: int, kind: String, inputs := {}) -> Array:
	var seen: Array = []
	for k in n:
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == kind:
				seen.append(ev)
	return seen


## A round with fighter 1 just left of bucket i (aiming +x at it) and fighter
## 2 `beyond` metres past the bucket on the same line.
func _lined_up(i: int, beyond: float) -> RoundSim:
	var c := _spot(i)
	return t.fight_on(ID, Vector3(c.x - 1.2, 0, c.y), Vector3(c.x + beyond, 0, c.y))


func test_buckets_sit_clear_of_spawns_and_vents() -> void:
	print("hot spring buckets: on the platform, clear of every spawn and vent")
	var ok := true
	for i in Rules.HS_BUCKET_SPOTS.size():
		var c := _spot(i)
		if c.length() + Rules.HS_BUCKET_RADIUS > Rules.SUDDEN_DEATH_MIN_RADIUS + 1.0 and c.length() > Rules.ARENA_RADIUS - 1.0:
			ok = false
		for v: Vector2 in Rules.HS_VENTS:
			if c.distance_to(v) < Rules.HS_VENT_RADIUS + Rules.HS_BUCKET_RADIUS:
				ok = false
		for players in [2, 3, 4]:
			for k in players:
				var ang := TAU * float(k) / float(players)
				var spawn := Vector2(cos(ang), sin(ang)) * Rules.SPAWN_RADIUS
				if c.distance_to(spawn) < 1.5 + Rules.HS_BUCKET_RADIUS:
					ok = false
	t.check(ok, "%d buckets placed" % Rules.HS_BUCKET_SPOTS.size())
	t.done()


func test_swing_sends_a_bucket_into_a_fighter() -> void:
	print("hot spring buckets: a swing knocks a bucket into the fighter beyond it")
	var sim := _lined_up(0, 2.0)
	var b := _buckets(sim)
	var f1: Fighter = sim.fighters[1]
	var f2: Fighter = sim.fighters[2]
	t.swing_at(sim, 10, Vector2(1, 0))
	var kicked := false
	for ev: Dictionary in sim.events:
		if String(ev["t"]) == "prop_kick" and int(ev["i"]) == 0 and String(ev["k"]) == "bucket":
			kicked = true
	t.check(kicked and b.vel[0].x > 8.0, "the swing kicks the bucket away (%.1f m/s)" % b.vel[0].x)
	t.check(f2.state == Fighter.State.NORMAL, "the fighter beyond is out of the swing's own reach")
	var hits := []
	var knocked := false
	for k in 15:
		hits.append_array(_events(sim, 1, "prop_hit"))
		if hits.size() == 1 and not knocked:
			knocked = f2.state == Fighter.State.KNOCKBACK and f2.vel.x > 2.0
			t.check(b.vel[0].x < 0.0, "the bucket bounces back off fighter 2")
	t.check(hits.size() == 1 and int(hits[0]["to"]) == 2 and int(hits[0]["by"]) == 1,
		"the bucket bonks fighter 2 (and nobody else), credited to fighter 1")
	t.check(knocked, "fighter 2 is knocked on, the bucket's way")
	t.check(f2.balance < Rules.BALANCE_MAX, "and loses some balance (%.0f)" % f2.balance)
	t.check(f1.state != Fighter.State.KNOCKBACK, "the swinger is not bonked by its own bucket")
	t.done()


func test_walking_dribbles_a_bucket() -> void:
	print("hot spring buckets: walking into a bucket pushes it along")
	var c := _spot(0)
	var sim := t.fight_on(ID, Vector3(c.x - 1.5, 0, c.y), Vector3(-6, 0, 0))
	var b := _buckets(sim)
	var f1: Fighter = sim.fighters[1]
	var start_x := f1.pos.x
	var bonks := _events(sim, 30, "prop_hit", {1: t.frame(Vector2(1, 0))})
	t.check(b.pos[0].x > c.x + 1.0, "the bucket was pushed %.2fm" % (b.pos[0].x - c.x))
	t.check(b.pos[0].x - f1.pos.x >= b.radius + f1.stat("radius") - 0.05, "and stays ahead of the fighter")
	t.check(f1.pos.x - start_x > 3.5, "the fighter barely slows (walked %.2fm)" % (f1.pos.x - start_x))
	t.check(bonks.is_empty() and f1.state == Fighter.State.NORMAL, "a dribbled bucket bonks nobody")
	t.done()


func test_steam_throws_a_bucket_onto_a_head() -> void:
	print("hot spring buckets: a vent throws a bucket up; it comes down on whoever stands there")
	var sim := t.fight_on(ID, Vector3(0, 0, 6.5), Vector3(0, 0, -6.5))
	var b := _buckets(sim)
	var vent: Vector2 = Rules.HS_VENTS[2]
	b.pos[0] = vent + Vector2(0.3, 0.0)
	var pops := []
	while pops.is_empty() and sim.fight_time < 30.0:
		pops.append_array(_events(sim, 1, "prop_pop"))
	t.check(pops.size() == 1 and int(pops[0]["i"]) == 0, "the eruption pops the bucket (at %.1fs)" % sim.fight_time)
	t.check(b.vy[0] > 10.0, "straight up, fast")
	# Fighter 2 wanders under it once the steam has stopped.
	var f2: Fighter = sim.fighters[2]
	var hits := []
	for k in 60:
		# Coming down, after the steam has stopped.
		if b.vy[0] < 0.0 and b.height[0] < 2.0 and f2.pos.z < 0.0:
			f2.pos = Vector3(b.pos[0].x + 0.3, 0, b.pos[0].y)
		hits.append_array(_events(sim, 1, "prop_hit"))
		if not hits.is_empty():
			break
	t.check(hits.size() == 1 and bool(hits[0].get("head", false)) and int(hits[0]["to"]) == 2, "the bucket lands on fighter 2")
	t.check(f2.state == Fighter.State.KNOCKBACK and f2.balance < Rules.BALANCE_MAX - 10.0,
		"bonk: knocked off its feet, balance %.0f" % f2.balance)
	t.done()


func test_parry_sends_a_bucket_back() -> void:
	print("hot spring buckets: a parry turns a flying bucket back at its kicker")
	var sim := _lined_up(0, 2.0)
	var b := _buckets(sim)
	var f2: Fighter = sim.fighters[2]
	for k in 10:
		sim.step({1: t.frame(Vector2.ZERO, Vector2(1, 0), true)})
	sim.step({1: t.frame(Vector2.ZERO, Vector2(1, 0), false), 2: t.frame(Vector2.ZERO, Vector2(-1, 0), false, false, true)})
	var parried := []
	for k in 6:
		parried.append_array(_events(sim, 1, "prop_parry", {2: t.frame(Vector2.ZERO, Vector2(-1, 0), false, false, true)}))
		if not parried.is_empty():
			break
	t.check(parried.size() == 1, "fighter 2's parry catches the bucket")
	t.check(f2.state != Fighter.State.KNOCKBACK, "and it is not bonked")
	t.check(b.vel[0].x < -5.0 and b.owner[0] == 2, "the bucket flies back, now fighter 2's (%.1f m/s)" % b.vel[0].x)
	var back := _events(sim, 10, "prop_hit")
	t.check(back.size() == 1 and int(back[0]["to"]) == 1, "and bonks its kicker")
	t.done()


func test_bucket_over_the_edge_is_gone_until_next_round() -> void:
	print("hot spring buckets: a bucket knocked off the edge is gone for the Round")
	var c := _spot(0)
	var sim := t.fight_on(ID, Vector3(c.x - 1.2, 0, c.y), Vector3(-6, 0, 0))
	var b := _buckets(sim)
	var full := int(ceilf((sim.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	t.swing_at(sim, full, Vector2(1, 0))
	var falls := _events(sim, 60, "prop_fall").filter(func(ev: Dictionary) -> bool: return int(ev["i"]) == 0)
	t.check(falls.size() == 1 and not b.is_on(0), "a spin sends it over the edge")
	var client := Hazard.make(ID)
	client.apply_array(sim.hazard.to_array())
	t.check(not (client.get("buckets") as LooseProps).is_on(0), "the client learns it is gone")
	var next := t.fight_on(ID, Vector3(c.x - 1.2, 0, c.y), Vector3(-6, 0, 0))
	var nb := _buckets(next)
	t.check(nb.is_on(0) and nb.pos[0] == c, "the next Round puts it back")
	client.apply_array(next.hazard.to_array())
	t.check((client.get("buckets") as LooseProps).pos[0] == c, "and the client's first snapshot too")
	t.done()


func test_buckets_are_deterministic() -> void:
	print("hot spring buckets: the same inputs knock the buckets the same way")
	var states: Array = []
	for run_no in 2:
		var c := _spot(0)
		var sim := t.fight_on(ID, Vector3(c.x - 1.2, 0, c.y), Vector3(c.x + 2.5, 0, c.y))
		var inputs := t.random_inputs(300, 21)
		var walk := t.random_inputs(300, 22)
		for k in inputs.size():
			sim.step({1: inputs[k], 2: walk[k]})
		states.append(sim.hazard.to_array())
	t.check(states[0] == states[1], "same inputs, same buckets")
	t.check(states[0] != Hazard.make(ID).to_array(), "and the buckets did move")
	t.done()
