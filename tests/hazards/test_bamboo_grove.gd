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
		f.balance = 1.0  # all but empty: the fastest knockback, but not a Smash (a Smash always goes out)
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


# --- Chopping ---------------------------------------------------------------

## Fighter 1 swings at aim with a short (not full) charge, then recovers.
func _chop(sim: RoundSim, aim: Vector2, hold_ticks := 10) -> void:
	t.swing_at(sim, hold_ticks, aim)
	t.run(sim, int(Rules.SWING_RECOVERY * Rules.TICK_RATE) + 2)


func _cuts(hz: Hazard, i: int) -> int:
	return Rules.STALK_HITS - int(hz.call("hits_left", i))


func test_bamboo_swings_chop_a_cluster_down() -> void:
	print("bamboo grove: %d swings chop a cluster down, then it blocks nothing" % Rules.STALK_HITS)
	var c := _spot(4)
	var sim := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x + 1.3, 0, c.y))
	var hz := sim.hazard
	var target: Fighter = sim.fighters[2]
	var events := 0
	for k in Rules.STALK_HITS - 1:
		_chop(sim, Vector2(1, 0))
		t.check(hz.call("is_standing", 4) and _cuts(hz, 4) == k + 1, "swing %d: cut %d, still standing" % [k + 1, k + 1])
		t.check(target.state == Fighter.State.NORMAL, "swing %d: the fighter behind is sheltered" % [k + 1])
	t.swing_at(sim, 10, Vector2(1, 0))
	for ev: Dictionary in sim.events:
		if String(ev["t"]) == "stalk_hit" and int(ev["i"]) == 4:
			events += 1
			t.check(int(ev["left"]) == 0, "the last cut is reported with none left")
	t.check(events == 1, "the chopping blow is an event for the client")
	t.check(not hz.call("is_standing", 4) and hz.call("is_chopped", 4), "swing %d chops it down" % Rules.STALK_HITS)
	t.check(target.state == Fighter.State.NORMAL, "the chopping swing itself was still stopped by the stalks")
	t.run(sim, int(Rules.SWING_RECOVERY * Rules.TICK_RATE) + 2)
	# No longer solid: not for swings, not for feet.
	t.check(not hz.blocks_swing((sim.fighters[1] as Fighter).pos, target.pos), "the stump does not stop a swing")
	t.swing_at(sim, 10, Vector2(1, 0))
	t.check(target.state == Fighter.State.KNOCKBACK, "the next swing reaches the fighter behind")
	var inside := Vector3(c.x, 0, c.y)
	t.check(hz.resolve_solid(inside, 0.5) == inside, "a fighter can stand where the cluster was")
	var walker := t.fighter("heavy", Vector3(c.x - 3.0, 0, c.y))
	for k in 30:
		walker.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(walker.pos.x > c.x + 1.0, "and walk straight through it (x %.2f)" % walker.pos.x)
	t.check(hz.call("is_standing", 5), "the other clusters still stand")
	t.done()


func test_bamboo_only_swept_clusters_are_cut() -> void:
	print("bamboo grove: a swing cuts only the clusters in its reach and arc")
	var c := _spot(4)
	var away := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x - 1.3, 0, c.y - 3.0))
	_chop(away, Vector2(-1, 0))
	t.check(_cuts(away.hazard, 4) == 0, "a swing facing away leaves the cluster behind alone")
	var far := t.fight_on(ARENA, Vector3(c.x - 4.0, 0, c.y), Vector3(c.x - 4.0, 0, c.y - 3.0))
	_chop(far, Vector2(1, 0))
	t.check(_cuts(far.hazard, 4) == 0, "a swing out of reach does not cut it")
	# The edge of the arc catching the edge of the cluster is enough.
	var edge := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y - 1.0), Vector3(c.x - 1.3, 0, c.y - 4.0))
	_chop(edge, Vector2(1, -0.3).normalized())
	t.check(_cuts(edge.hazard, 4) == 1, "a swing whose arc clips the cluster cuts it")
	var cut_any := false
	for i in Rules.STALK_SPOTS.size():
		if i != 4 and _cuts(edge.hazard, i) > 0:
			cut_any = true
	t.check(not cut_any, "and no other cluster")
	t.done()


func test_bamboo_spins_and_signatures_cut_deeper() -> void:
	print("bamboo grove: a spin or a Signature cuts %d, a Shockwave %d" % [Rules.STALK_CUT_SPIN, Rules.STALK_CUT_SHOCKWAVE])
	var c := _spot(4)
	var spin := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x - 1.3, 0, c.y - 4.0))
	var full := int(ceilf((spin.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	_chop(spin, Vector2(1, 0), full)
	t.check(_cuts(spin.hazard, 4) == Rules.STALK_CUT_SPIN, "a full-charge spin cuts %d" % _cuts(spin.hazard, 4))
	# Rhino's stomp: its strike cuts what it reaches, its tremor chips what
	# lies beyond, and no cluster is cut by both.
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "rhino"}, {"id": 2, "animal": "tiger"}], ARENA)
	var rhino: Fighter = sim.fighters[1]
	rhino.pos = Vector3(2.0, 0, -1.5)
	(sim.fighters[2] as Fighter).pos = Vector3(-6.5, 0, 6.0)
	sim.phase = RoundSim.Phase.FIGHT
	t.rhino_stomp(sim)
	var slam := float(Rules.signature("rhino")["stomp_range"])
	var wave := float(Rules.shockwave("rhino")["range"])
	var seen := {Rules.STALK_CUT_SIGNATURE: 0, Rules.STALK_CUT_SHOCKWAVE: 0}
	for i in Rules.STALK_SPOTS.size():
		var d := Vector2(rhino.pos.x, rhino.pos.z).distance_to(_spot(i))
		var want := 0
		if d < slam + _radius(i):
			want = Rules.STALK_CUT_SIGNATURE
		elif d < wave + _radius(i):
			want = Rules.STALK_CUT_SHOCKWAVE
		if seen.has(want):
			seen[want] = int(seen[want]) + 1
		t.check(_cuts(sim.hazard, i) == want, "cluster %d, %.1fm away: %d cut(s), want %d" % [i, d, _cuts(sim.hazard, i), want])
	t.check(int(seen[Rules.STALK_CUT_SIGNATURE]) > 0 and int(seen[Rules.STALK_CUT_SHOCKWAVE]) > 0,
		"the stomp reached some clusters and the tremor others")
	t.done()


func test_bamboo_chopped_cluster_stands_again_next_round() -> void:
	print("bamboo grove: a chopped cluster stands again in the next Round")
	var c := _spot(4)
	var sim := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x - 1.3, 0, c.y - 4.0))
	for k in Rules.STALK_HITS:
		_chop(sim, Vector2(1, 0))
	t.check(sim.hazard.call("is_chopped", 4), "chopped this Round")
	# The client has seen it go down.
	var client := Hazard.make(ARENA)
	client.apply_array(sim.hazard.to_array())
	t.check(not client.call("is_standing", 4), "the client learns it is down")
	# The next Round is a new RoundSim with a new hazard.
	var next := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x - 1.3, 0, c.y - 4.0))
	var all_up := true
	for i in Rules.STALK_SPOTS.size():
		if not next.hazard.call("is_standing", i) or _cuts(next.hazard, i) != 0:
			all_up = false
	t.check(all_up, "every cluster stands uncut in the next Round")
	client.apply_array(next.hazard.to_array())
	t.check(client.call("is_standing", 4) and _cuts(client, 4) == 0, "and the client's first snapshot puts it back")
	t.check(client.resolve_solid(Vector3(c.x, 0, c.y), 0.5) != Vector3(c.x, 0, c.y), "solid again for prediction")
	t.done()


func test_bamboo_cuts_are_server_only_and_deterministic() -> void:
	print("bamboo grove: only the server cuts stalks, the same way every time")
	var c := _spot(4)
	# Fighter.step (the part the client replays) never cuts, swing or not.
	var hz := _hz()
	var f := t.fighter("heavy", Vector3(c.x - 1.3, 0, c.y))
	for k in 3:
		for i in 10:
			f.step(t.frame(Vector2.ZERO, Vector2(1, 0), true), Rules.DT, Rules.ARENA_RADIUS, hz)
		f.step(t.frame(Vector2.ZERO, Vector2(1, 0), false), Rules.DT, Rules.ARENA_RADIUS, hz)
	t.check(_cuts(hz, 4) == 0, "stepping a fighter alone cuts nothing")
	# Two servers fed the same inputs end with the same stalks.
	var states: Array = []
	for run_no in 2:
		var sim := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x + 1.3, 0, c.y))
		var inputs := t.random_inputs(240, 11)
		for frame: InputFrame in inputs:
			frame.move = Vector2.ZERO  # stays by the cluster: taps are Combos now, which step less than walking
			sim.step({1: frame})
		states.append(sim.hazard.to_array())
	t.check(states[0] == states[1], "same inputs, same cuts: %s" % str(states[0]))
	t.check(states[0].slice(1).max() > 0, "and the random swings did cut something")
	t.done()


func test_bamboo_prediction_replay_through_chopped_cluster() -> void:
	print("bamboo grove: client replay matches the server walking through a chopped cluster")
	var c := _spot(4)
	var sim := t.fight_on(ARENA, Vector3(c.x - 1.3, 0, c.y), Vector3(c.x - 1.3, 0, c.y - 4.0))
	for k in Rules.STALK_HITS:
		_chop(sim, Vector2(1, 0))
	var hz := sim.hazard
	for seed_value in [4, 5, 6]:
		var inputs := t.random_inputs(150, seed_value)
		# Walk straight through first, then wander about the stump.
		for i in 40:
			inputs[i] = t.frame(Vector2(1, 0))
		var server := t.fighter("heavy", Vector3(c.x - 2.0, 0, c.y))
		var snapshot: Array = []
		var crossed := false
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
			if _flat_dist(server.pos, c) < _radius(4):
				crossed = true
			if i == 19:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "heavy"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(ARENA)
		client_hz.apply_array(hz.to_array())
		for i in range(20, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"seed %d: replayed state equals server state (crossed the stump: %s)" % [seed_value, crossed])
	t.done()
