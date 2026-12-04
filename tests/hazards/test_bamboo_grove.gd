extends RefCounted
## Bamboo Grove: solid bamboo stalk clusters.

const ARENA := "bamboo_grove"

var t: RuleTests


func _hz() -> Hazard:
	return Hazard.make(ARENA)


## Centre (x, z) of cluster i.
func _spot(i: int) -> Vector2:
	return Rules.STALK_SPOTS[i]


func _radius(i: int) -> float:
	return Rules.STALK_RADII[i]


func _flat_dist(p: Vector3, c: Vector2) -> float:
	return Vector2(p.x - c.x, p.z - c.y).length()


func test_bamboo_layout_is_sane() -> void:
	print("bamboo grove: 5-8 clusters on the platform, apart from each other")
	var n := Rules.STALK_SPOTS.size()
	t.check(n >= 5 and n <= 8, "%d stalk clusters" % n)
	t.check(Rules.STALK_RADII.size() == n, "one radius per cluster")
	var ok := true
	for i in n:
		if _spot(i).length() + _radius(i) > Rules.ARENA_RADIUS - 1.0:
			ok = false
		for j in range(i + 1, n):
			# Room for the biggest fighter to walk between any two clusters.
			if _spot(i).distance_to(_spot(j)) < _radius(i) + _radius(j) + 2.0 * 0.7 + 0.2:
				ok = false
	t.check(ok, "clusters sit on the platform with lanes between them")
	var inner := 0
	for i in n:
		if _spot(i).length() < Rules.SUDDEN_DEATH_MIN_RADIUS:
			inner += 1
	t.check(inner >= 1, "%d cluster(s) stay for sudden death" % inner)
	t.done()


func test_bamboo_spawn_points_are_clear() -> void:
	print("bamboo grove: every spawn point is clear of stalks")
	for players in [2, 3, 4]:
		var entries: Array = []
		for k in players:
			entries.append({"id": k + 1, "animal": "panda"})
		var sim := RoundSim.new()
		sim.setup(entries, ARENA)
		var worst := INF
		for id in sim.fighters:
			var f: Fighter = sim.fighters[id]
			for i in Rules.STALK_SPOTS.size():
				worst = minf(worst, _flat_dist(f.pos, _spot(i)) - _radius(i))
			# The straight lane from a spawn to the centre is open too.
			var mid := Vector3(f.pos.x * 0.5, 0, f.pos.z * 0.5)
			check_lane(sim.hazard, f.pos, mid, players)
		t.check(worst >= Rules.STALK_SPAWN_CLEARANCE,
			"%d players: nearest stalk edge %.2fm from a spawn" % [players, worst])
	t.done()


func check_lane(hz: Hazard, a: Vector3, b: Vector3, players: int) -> void:
	if hz.blocks_swing(a, b):
		t.check(false, "%d players: spawn lane %s blocked" % [players, a])


func test_bamboo_walking_into_stalk_stops_at_edge() -> void:
	print("bamboo grove: walking into a stalk stops at its edge")
	var hz := _hz()
	var c := _spot(0)
	var dir := c.normalized()  # walk from the centre side straight at it
	var start := c - dir * 3.0
	var f := t.fighter("heavy", Vector3(start.x, 0, start.y))
	for i in 30:
		f.step(t.frame(dir), Rules.DT, Rules.ARENA_RADIUS, hz)
	var d := _flat_dist(f.pos, c)
	var edge := _radius(0) + f.stat("radius")
	t.check(is_equal_approx(d, edge), "stopped %.3fm from the centre (edge %.3f)" % [d, edge])
	t.check(f.state == Fighter.State.NORMAL, "still standing")
	var plain := t.fighter("heavy", Vector3(start.x, 0, start.y))
	for i in 30:
		plain.step(t.frame(dir), Rules.DT, Rules.ARENA_RADIUS)
	t.check((Vector2(plain.pos.x, plain.pos.z) - c).dot(dir) > 0.0, "without the hazard it walks on through")
	t.done()


func test_bamboo_walking_past_slides_around() -> void:
	print("bamboo grove: a fighter brushing a stalk slides around it")
	var hz := _hz()
	var c := _spot(4)
	var f := t.fighter("light", Vector3(c.x - 3.0, 0, c.y + 0.2))
	for i in 30:
		f.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(f.pos.x > c.x + 1.0, "got past the cluster (x %.2f)" % f.pos.x)
	t.done()


func test_bamboo_knockback_does_not_pass_through() -> void:
	print("bamboo grove: a knocked-back fighter does not pass through a stalk")
	for i in Rules.STALK_SPOTS.size():
		var hz := _hz()
		var c := _spot(i)
		var dir := c.normalized() if c.length() > 0.01 else Vector2(1, 0)
		# The lightest fighter at zero balance, hit by the hardest swing,
		# starting just outside the cluster on the side nearer the centre.
		var f := t.fighter("light", Vector3.ZERO)
		var start := c - dir * (_radius(i) + f.stat("radius") + 0.01)
		f.pos = Vector3(start.x, 0, start.y)
		f.balance = 0.0
		f.apply_hit(dir, 1.0, Rules.archetype("heavy")["power"])
		var edge := _radius(i) + f.stat("radius")
		var inside := false
		var tunnelled := false
		for k in 120:
			var before := Vector2(f.pos.x, f.pos.z)
			f.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
			var after := Vector2(f.pos.x, f.pos.z)
			if after.distance_to(c) < edge - 0.001:
				inside = true
			# Did this tick's path cross the stalks themselves?
			if Geometry2D.get_closest_point_to_segment(c, before, after).distance_to(c) < _radius(i):
				tunnelled = true
		var travelled := Vector2(f.pos.x - start.x, f.pos.z - start.y).length()
		t.check(not inside and not tunnelled,
			"cluster %d: never inside or through the stalks (slid %.2fm along them)" % [i, travelled])
	t.done()


func test_bamboo_swing_through_stalk_is_blocked() -> void:
	print("bamboo grove: a swing through a stalk is blocked, one beside it hits")
	var c := _spot(4)
	# Panda reach is 2.3 + radius 0.7: targets 2.6m away are in reach. The
	# cluster sits right between swinger and target.
	var blocked := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x + 1.3, 0, c.y))
	t.check(blocked.hazard.blocks_swing((blocked.fighters[1] as Fighter).pos, (blocked.fighters[2] as Fighter).pos),
		"the hazard reports the stalk in the way")
	t.swing_at(blocked, 10, Vector2(1, 0))
	t.check((blocked.fighters[2] as Fighter).state != Fighter.State.KNOCKBACK, "swing through the stalk does not launch")
	# Same swing, shifted sideways clear of the cluster.
	var side := c.y + _radius(4) + 0.8
	var open := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, side), Vector3(c.x + 1.3, 0, side))
	t.swing_at(open, 10, Vector2(1, 0))
	t.check((open.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "swing beside the stalk hits")
	t.done()


func test_bamboo_outer_stalks_fall_with_sudden_death() -> void:
	print("bamboo grove: clusters fall away once the crumbling edge passes them")
	var sim := t.fight_on(ARENA, Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0))
	var hz := sim.hazard
	var outer := 0
	for i in Rules.STALK_SPOTS.size():
		if _spot(i).length() > Rules.SUDDEN_DEATH_MIN_RADIUS:
			outer = i
			break
	t.check(hz.call("is_standing", outer), "outer cluster stands at the start")
	sim.fight_time = Rules.SUDDEN_DEATH_AT + Rules.SUDDEN_DEATH_DURATION
	sim.step({})
	t.check(not hz.call("is_standing", outer), "outer cluster gone once the edge passes it")
	var inner_standing := true
	for i in Rules.STALK_SPOTS.size():
		if _spot(i).length() < Rules.SUDDEN_DEATH_MIN_RADIUS and not hz.call("is_standing", i):
			inner_standing = false
	t.check(inner_standing, "inner clusters still stand")
	var c := _spot(outer)
	var inside := Vector3(c.x, 0, c.y)
	t.check(hz.resolve_solid(inside, 0.5) == inside, "a fallen cluster is no longer solid")
	var client := Hazard.make(ARENA)
	client.apply_array(hz.to_array())
	t.check(not client.call("is_standing", outer), "the client learns which clusters fell")
	t.check(client.resolve_solid(inside, 0.5) == inside, "and predicts with them gone")
	t.done()


func test_bamboo_prediction_replay_matches_server() -> void:
	print("bamboo grove: client replay matches the server while weaving through stalks")
	for seed_value in [1, 2, 3]:
		var inputs := t.random_inputs(150, seed_value)
		var hz := _hz()
		# Start beside a cluster so the random walk keeps bumping into it.
		var c := _spot(4)
		var server := t.fighter("heavy", Vector3(c.x + 1.3, 0, c.y))
		var snapshot: Array = []
		var touched := false
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
			if _flat_dist(server.pos, c) < _radius(4) + server.stat("radius") + 0.01:
				touched = true
			if i == 59:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "heavy"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(ARENA)
		client_hz.apply_array(hz.to_array())
		for i in range(60, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"seed %d: replayed state equals server state (touched a stalk: %s)" % [seed_value, touched])
	t.done()


func test_bamboo_head_on_knockback_is_pinned() -> void:
	print("bamboo grove: a fighter knocked straight into a stalk stops against it")
	for i in Rules.STALK_SPOTS.size():
		var hz := _hz()
		var c := _spot(i)
		var dir := c.normalized() if c.length() > 0.01 else Vector2(1, 0)
		var f := t.fighter("light", Vector3.ZERO)
		var start := c - dir * (_radius(i) + f.stat("radius") + 0.01)
		f.pos = Vector3(start.x, 0, start.y)
		f.balance = 0.0
		f.apply_hit(dir, 1.0, Rules.archetype("heavy")["power"])
		for k in 120:
			f.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
		var slid := Vector2(f.pos.x - start.x, f.pos.z - start.y).length()
		t.check(f.is_in() and slid < 0.5, "cluster %d: pinned (moved %.2fm)" % [i, slid])
	t.done()


func test_bamboo_no_knockback_skips_a_stalk_in_one_tick() -> void:
	print("bamboo grove: the fastest knockback cannot skip past a stalk in one tick")
	# Knockback speed is capped (a Smash would be far faster otherwise).
	var fastest := minf(Rules.KNOCKBACK_MAX * float(Rules.archetype("heavy")["power"])
		* (1.0 + Rules.LOW_BALANCE_BONUS) * Rules.SMASH_MULT / float(Rules.archetype("light")["weight"]),
		Rules.KNOCKBACK_SPEED_MAX)
	var per_tick := fastest * Rules.DT
	var thinnest := 999.0
	for r: float in Rules.STALK_RADII:
		thinnest = minf(thinnest, r)
	var smallest_fighter := 999.0
	for a: String in Rules.ARCHETYPES:
		smallest_fighter = minf(smallest_fighter, float(Rules.archetype(a)["radius"]))
	t.check(per_tick < thinnest + smallest_fighter,
		"fastest knockback moves %.2fm a tick, thinnest stalk plus fighter is %.2fm" % [per_tick, thinnest + smallest_fighter])
	t.done()
