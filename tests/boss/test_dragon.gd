extends RefCounted
## Lady Lung, the Pearl Dragon (docs/boss-pearl-dragon.md), over the Sea of
## Clouds (CloudSea). Run by tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## A Boss Rush Round against the dragon, already fighting: fighter k + 1 at
## spots[k] (pandas).
static func dragon_sim(spots: Array, animal := "panda") -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animal})
	var s := RoundSim.new()
	s.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "dragon")
	s.boss.seed_with(4321)
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.phase = RoundSim.Phase.FIGHT
	return s


static func dr(s: RoundSim) -> DragonBoss:
	return s.boss as DragonBoss


## The Pearl lying still at `at`, struck (armed) or not.
static func lay_pearl(d: DragonBoss, at: Vector2, struck: bool) -> void:
	d.held = false
	d.pearl.pos = Vector3(at.x, 0.0, at.y)
	d.pearl.vel = Vector3.ZERO
	d.armed = struck
	d.pearl_rest = 1.0
	d.pearl_idle = 0.0


## Steps until an event of type `type` (at most n ticks): [tick it came on
## (-1: never), every event so far].
static func until(s: RoundSim, type: String, n: int, inputs: Dictionary = {}) -> Array:
	var evs: Array = []
	for k in n:
		s.step(inputs)
		evs.append_array(s.events)
		if not Kit.of(s.events, type).is_empty():
			return [k, evs]
	return [-1, evs]


## Fighter `who` aims along dir, holds Swing for `hold` ticks and releases.
static func swing(s: RoundSim, who: int, dir: Vector2, hold: int) -> Array:
	var out: Array = []
	for k in hold + 1:
		var f := Kit.frame(Vector2.ZERO, dir)
		f.swing = k < hold
		s.step({who: f})
		out.append_array(s.events)
	return out


## Crashes it on a Pearl sunk in Pearl hole 1 (at 90 degrees, 0, 13.5 on the
## full floor), made her target hole: the events.
static func crash(s: RoundSim) -> Array:
	var d := dr(s)
	d.target_hole = 1
	lay_pearl(d, Vector2(0, 13.5), true)
	var r := until(s, "dragon_crash", 6 * Rules.TICK_RATE)
	return r[1]


func test_dragon_rush_starts_from_the_room() -> void:
	print("dragon: the Room's Boss picker takes the team to the Pearl Dragon over the Sea of Clouds")
	t.check(Rules.BOSS_ORDER.find("dragon") == 2, "the dragon is the ladder's third rung")
	var room := Room.new("LUNG")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	room.set_boss("dragon")
	t.check(room.start_match().is_empty(), "Boss Rush starts against it")
	var m := room.session.match_sim
	var s := m.sim
	t.check(m.boss_id == "dragon" and s.boss is DragonBoss, "the Match fights the dragon")
	t.check(s.hazard is CloudSea and is_equal_approx(s.arena_radius, 16.0),
		"over the Sea of Clouds (radius %.1f)" % s.arena_radius)
	var snap := m.snapshot(1)
	t.check((snap["boss"] as Array).size() == 37, "the snapshot carries the dragon (%d)" % (snap["boss"] as Array).size())
	var d := dr(s)
	t.check(d.alt >= Rules.DRAGON_FLY_ALT - 0.01 and d.pearl.pos.y == 0.0 and not d.held,
		"it circles high, its Pearl lying on the floor")
	t.done()


func test_the_pearl_is_struck_like_the_gong_ball() -> void:
	print("dragon: a Swing sends the Pearl golf-style, through the Gong Golf ball's code")
	var s := dragon_sim([Vector3(0, 0, 3.4)])
	var d := dr(s)
	lay_pearl(d, Vector2(0, 2), false)
	var evs := swing(s, 1, Vector2(0, -1), 12)
	evs.append_array(Kit.run(s, {}, 3))
	var hits := Kit.of(evs, "dragon_pearl_hit")
	t.check(hits.size() == 1 and int(hits[0]["by"]) == 1 and Kit.of(evs, "gong_ball_hit").is_empty(),
		"a dragon_pearl_hit, not a gong ball's")
	t.check(d.pearl.vel.z < -3.0 and d.armed, "the Pearl flies off along the aim (%.1f m/s), its landing armed" % d.pearl.vel.z)
	t.done()


func test_high_in_the_sky_no_strike_reaches_it() -> void:
	print("dragon: circling high, no strike reaches it")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	for k in d.imp_state.size():
		d.imp_state[k] = DragonBoss.Imp.OFF  # an imp would be the nearest thing to strike
	d.aim_from(d.head + Vector2(1, 0))
	t.check(d.take_damage(s, s.fighters[1], 50.0) < 0.0 and d.health == d.max_health, "nothing lands")
	t.done()


func test_dive_telegraph_then_grab_in_the_open() -> void:
	print("dragon: a struck Pearl at rest in the open: its lane glows first, then it dives, hits, grabs and flies off")
	var s := dragon_sim([Vector3(0, 0, -1.5)])
	var d := dr(s)
	d.act_len = 99.0  # no other move meanwhile
	lay_pearl(d, Vector2(0, -3), true)
	var r := until(s, "dragon_dive_windup", 30)
	t.check(int(r[0]) >= 0, "the Telegraph (its landing lane) shows")
	var w := Kit.of(r[1], "dragon_dive_windup")[0] as Dictionary
	t.check(not bool(w["crash"]) and absf(float(w["w"]) - Rules.DRAGON_DIVE_WARN) < 0.001, "a dive in the open, no crash")
	var start := int(r[0])
	var lane_on := Geometry2D.get_closest_point_to_segment(Vector2(0, -1.5), d.lane_from, d.lane_to).distance_to(Vector2(0, -1.5))
	t.check(lane_on < d.lane_half, "the fighter stands in the lane")
	var r2 := until(s, "dragon_hit", 4 * Rules.TICK_RATE)
	var waited := (int(r2[0]) + 1) * Rules.DT
	t.check(int(r2[0]) >= 0 and waited >= Rules.DRAGON_DIVE_WARN - 0.05 and not Kit.of(r2[1], "dragon_dive").is_empty(),
		"the dive hits only after its Telegraph (%.2f s)" % waited)
	var evs: Array = r2[1]
	evs.append_array(Kit.run(s, {}, 30))
	t.check(d.held and not d.lying and Kit.of(evs, "dragon_crash").is_empty() and not Kit.of(evs, "dragon_grab").is_empty(),
		"it grabs the Pearl and climbs away, no opening")
	t.check(start >= 0, "done")
	t.done()


func test_a_drained_fighter_is_smashed_by_the_dive() -> void:
	print("dragon: its dive on a fighter at zero Balance is a Smash")
	var s := dragon_sim([Vector3(0, 0, -5)])
	var d := dr(s)
	d.act_len = 99.0
	lay_pearl(d, Vector2(0, -3), true)
	var f: Fighter = s.fighters[1]
	var evs: Array = []
	for k in 4 * Rules.TICK_RATE:
		f.balance = 0.0
		f.since_hit = 0.0
		s.step({})
		evs.append_array(s.events)
		if not Kit.of(s.events, "dragon_hit").is_empty():
			break
	var hits := Kit.of(evs, "dragon_hit")
	t.check(hits.size() == 1 and bool(hits[0]["smash"]), "Smashed")
	t.done()


func test_pearl_holes_lie_near_the_rim_and_follow_it_in() -> void:
	print("dragon: Pearl holes, evenly spaced just inside the main floor's rim, follow the Crumbling rim in")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	s.step({})
	var n := DragonBoss.hole_count()
	t.check(n >= 8 and n <= 12, "%d holes, all round the rim" % n)
	var ok := true
	for k in range(1, n + 1):
		var h := d.hole_at(k)
		ok = ok and absf(h.length() - (s.arena_radius - Rules.DRAGON_HOLE_IN)) < 0.01
		var next := d.hole_at(k % n + 1)
		ok = ok and absf(absf(h.angle_to(next)) - TAU / n) < 0.01
	t.check(ok, "each %.1f m inside the rim, %.0f degrees apart" % [Rules.DRAGON_HOLE_IN, 360.0 / n])
	t.check(Rules.DRAGON_HOLE_RADIUS > Rules.GONG_BALL_RADIUS and Rules.DRAGON_HOLE_RADIUS < Rules.GONG_BALL_RADIUS * 1.5,
		"a hole is a little bigger than the Pearl")
	t.check(is_equal_approx(DragonBoss.hole_point(1, 13.0).length(), 13.0 - Rules.DRAGON_HOLE_IN),
		"on a crumbled floor the holes sit as far inside its new rim")
	t.done()


func test_a_struck_pearl_rolls_into_a_hole_and_stays() -> void:
	print("dragon: a struck Pearl rolling slowly over a Pearl hole drops in and stays; no one can strike it there")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	s.step({})
	d.target_hole = 2
	var h := d.hole_at(2)
	var from := h * 0.7
	lay_pearl(d, from, true)
	d.pearl_rest = 0.0
	var v := sqrt(2.0 * Rules.DRAGON_PEARL_FRICTION * from.distance_to(h))
	d.pearl.vel = Vector3((h - from).normalized().x * v, 0.0, (h - from).normalized().y * v)
	var r := until(s, "dragon_pearl_sunk", 4 * Rules.TICK_RATE)
	t.check(int(r[0]) >= 0 and d.sunk == 2, "it drops into hole 2")
	Kit.run(s, {}, 5)
	t.check(d.sunk == 2 and d.pearl_at().distance_to(h) < 0.01 and d.pearl.pos.y < 0.0, "it stays down in it")
	t.check(d.ball() == null, "no strike reaches it there")
	t.done()


func test_a_fast_or_unstruck_pearl_does_not_sink() -> void:
	print("dragon: a Pearl rolling too fast skips over a hole; one nobody struck never sinks")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	s.step({})
	d.target_hole = 1
	var h := d.hole_at(1)
	var from := h * 0.75
	lay_pearl(d, from, true)
	d.pearl_rest = 0.0
	var dir := (h - from).normalized()
	var v := Rules.DRAGON_HOLE_CATCH_SPEED + 3.0
	d.pearl.vel = Vector3(dir.x * v, 0.0, dir.y * v)
	var evs := Kit.run(s, {}, Rules.TICK_RATE)
	t.check(Kit.of(evs, "dragon_pearl_sunk").is_empty() and d.sunk == 0, "too fast: it skips over")
	var s2 := dragon_sim([Vector3(-6, 0, 2)])
	var d2 := dr(s2)
	d2.act_len = 99.0
	s2.step({})
	d2.target_hole = 1
	lay_pearl(d2, d2.hole_at(1), false)
	var evs2 := Kit.run(s2, {}, 10)
	t.check(Kit.of(evs2, "dragon_pearl_sunk").is_empty() and d2.sunk == 0, "unstruck: it lies over the hole")
	t.done()


func test_a_hole_lip_draws_a_struck_pearl_in() -> void:
	print("dragon: a struck Pearl stopping near a hole's lip creeps in")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	d.target_hole = 3
	var h := d.hole_at(3)
	lay_pearl(d, h + (h.normalized().orthogonal() * (Rules.DRAGON_HOLE_PULL_R - 0.3)), true)
	d.pearl_rest = 0.0
	var r := until(s, "dragon_pearl_sunk", 2 * Rules.TICK_RATE)
	t.check(int(r[0]) >= 0 and d.sunk == 3, "it is drawn into hole 3 (%.2f s)" % ((int(r[0]) + 1) * Rules.DT))
	t.check(Kit.of(r[1], "dragon_dive_windup").is_empty(), "before she could dive at it in the open")
	t.done()


func test_a_sunk_pearl_makes_her_crash_into_a_bridge() -> void:
	print("dragon: she dives for a sunk Pearl, misses, crashes past the rim, and her body lies across the void as floor")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	var evs := crash(s)
	var sunk := Kit.of(evs, "dragon_pearl_sunk")
	var w := Kit.of(evs, "dragon_dive_windup")
	t.check(not sunk.is_empty() and not w.is_empty() and bool((w[0] as Dictionary)["crash"]),
		"it sinks, then her Telegraph says she will crash")
	t.check(evs.find(sunk[0]) < evs.find(w[0]) and evs.find(w[0]) < evs.find(Kit.of(evs, "dragon_crash")[0]),
		"sunk, Telegraph, crash, in that order")
	t.check(Kit.of(evs, "dragon_grab").is_empty(), "she misses the Pearl")
	t.check(not Kit.of(evs, "dragon_crash").is_empty() and d.lying and d.is_stunned(), "it crashes, Stunned")
	var sea := s.hazard as CloudSea
	t.check(sea.bridge.size() == Rules.DRAGON_SEGMENTS + 1 and sea.bridge[sea.bridge.size() - 1] == d.head,
		"its body is the bridge, tail to head")
	t.check(d.head.length() > s.arena_radius + 2.0, "its head rests out past the rim (%.1f m out)" % d.head.length())
	var mid := d.head - d.lane_dir * 2.5
	var beside := mid + Vector2(-d.lane_dir.y, d.lane_dir.x) * 3.0
	t.check(mid.length() > s.arena_radius and sea.on_floor(mid, s.arena_radius), "out over the void its body is floor")
	t.check(sea.cloud_under(beside) != 0 and not (sea.cloud_under(beside) < 0 and sea.on_floor(beside, s.arena_radius)),
		"beside it is not")
	t.check(d.sunk == 0 and not d.armed and d.pearl.vel.length() > 1.0 and d.pearl.vel.z < 0.0,
		"the Pearl pops out of its hole, rolling back inward")
	Kit.run(s, {}, 2 * Rules.TICK_RATE)
	t.check(d.sunk == 0 and d.ball() != null and d.pearl_at().length() < s.arena_radius - 1.0,
		"and lies free on the floor to golf again")
	t.done()


func test_an_open_pearl_by_the_rim_is_grabbed() -> void:
	print("dragon: a struck Pearl by the rim but not in a hole: she grabs it, no crash")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	lay_pearl(d, Vector2.from_angle(deg_to_rad(36.0)) * 14.5, true)
	var evs := Kit.run(s, {}, 4 * Rules.TICK_RATE)
	t.check(Kit.of(evs, "dragon_crash").is_empty() and d.held, "she takes it")
	t.done()


func test_head_takes_full_damage_body_barely_scratches() -> void:
	print("dragon: lying there, its head takes strikes in full; its body barely")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	d.act_len = 99.0
	crash(s)
	var f: Fighter = s.fighters[1]
	d.aim_from(d.head - d.lane_dir * 2.0)
	t.check(d.aimed_part == DragonBoss.Part.HEAD and d.pos.y == 0.0, "a strike from in front of its head reaches the head")
	var full := d.take_damage(s, f, 20.0)
	d.aim_from(d.body[8] + Vector2(-d.lane_dir.y, d.lane_dir.x) * 1.5)
	t.check(d.aimed_part == DragonBoss.Part.BODY, "from beside its middle, its body")
	var scratch := d.take_damage(s, f, 20.0)
	t.check(is_equal_approx(full, 20.0) and scratch < 3.0, "full %.1f, scratch %.1f" % [full, scratch])
	t.done()


func test_whiskers_are_parts() -> void:
	print("dragon: its whiskers break: one makes its dives wider and slower, both make it let go of the Pearl sooner")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	d.act_len = 99.0
	crash(s)
	var f: Fighter = s.fighters[1]
	var w0 := d.whisker_point(0)
	d.aim_from(w0 + (w0 - d.head).normalized() * 1.2)
	t.check(d.aimed_part == DragonBoss.Part.WHISKER_L, "a strike at its left whisker reaches it")
	d.take_damage(s, f, Rules.DRAGON_WHISKER_HEALTH)
	t.check(not Kit.of(s.events, "dragon_whisker_break").is_empty() and d.whiskers_broken() == 1, "it breaks")
	t.check(d.lane_half_now() > Rules.DRAGON_LANE_HALF and d.dive_speed() < Rules.DRAGON_DIVE_SPEED,
		"its lane is wider (%.1f) and its dive slower (%.1f)" % [d.lane_half_now(), d.dive_speed()])
	d.aimed_part = DragonBoss.Part.WHISKER_R
	d.take_damage(s, f, Rules.DRAGON_WHISKER_HEALTH)
	t.check(d.whiskers_broken() == 2 and d.grip_max() < Rules.DRAGON_CLAW_GRIP, "both broken: its grip is weaker")
	t.done()


func test_liftoff_telegraph_then_riders_fall() -> void:
	print("dragon: it lies Stunned, shows its lift-off, then rises; anyone still on its body falls")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	d.act_len = 99.0
	crash(s)
	var f: Fighter = s.fighters[1]
	var spot := d.head - d.lane_dir * 3.0
	f.pos = Vector3(spot.x, 0, spot.y)
	var r := until(s, "dragon_liftoff", 10 * Rules.TICK_RATE)
	var waited := (int(r[0]) + 1) * Rules.DT
	t.check(int(r[0]) >= 0 and waited >= Rules.DRAGON_CRASH_TIME + Rules.DRAGON_STUN_TIME - 0.1,
		"Stunned %.1f s, then its lift-off Telegraph" % waited)
	t.check(f.state == Fighter.State.NORMAL and f.is_in(), "the rider still stands on it while it glows")
	var r2 := until(s, "dragon_rise", 3 * Rules.TICK_RATE)
	t.check(absf((int(r2[0]) + 1) * Rules.DT - Rules.DRAGON_LIFTOFF_WARN) < 0.05, "it rises after the Telegraph")
	Kit.run(s, {}, 3)
	t.check(not d.lying and (s.hazard as CloudSea).bridge.is_empty(), "the bridge is gone")
	t.check(f.state == Fighter.State.KNOCKBACK or f.state == Fighter.State.FALLING, "the rider falls")
	t.done()


func test_left_alone_it_swoops_and_takes_it() -> void:
	print("dragon: a Pearl nobody strikes: it swoops and takes it anyway, even by the edge, then fires bolts")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	lay_pearl(d, Vector2(0, 13.5), false)
	d.pearl_idle = Rules.DRAGON_SWOOP_AFTER - 0.1
	var r := until(s, "dragon_dive_windup", 30)
	var w := Kit.of(r[1], "dragon_dive_windup")
	t.check(not w.is_empty() and bool((w[0] as Dictionary)["swoop"]) and not bool((w[0] as Dictionary)["crash"]),
		"a swoop, never a crash")
	var evs := Kit.run(s, {}, 4 * Rules.TICK_RATE)
	t.check(d.held and Kit.of(evs, "dragon_crash").is_empty(), "it has the Pearl")
	evs = Kit.run(s, {}, 5 * Rules.TICK_RATE)
	t.check(not Kit.of(evs, "dragon_bolt").is_empty(), "and fires Pearl bolts")
	t.done()


## It holds the Pearl at the rim nearest -z, fighter 1 at `at`.
static func holding(at: Vector3) -> RoundSim:
	var s := dragon_sim([at])
	var d := dr(s)
	d.held = true
	d.grip = d.grip_max()
	d._start_hold()
	return s


func test_bolt_telegraph_then_hit() -> void:
	print("dragon: holding the Pearl, it Telegraphs, then fires a bolt that drains")
	var s := holding(Vector3(0, 0, -6))
	var d := dr(s)
	var f: Fighter = s.fighters[1]
	var warn_ticks := 0
	var fired := -1
	for k in 6 * Rules.TICK_RATE:
		s.step({})
		if d.act == DragonBoss.Act.BOLT_WINDUP:
			warn_ticks += 1
		if not Kit.of(s.events, "dragon_bolt").is_empty():
			fired = k
			break
	t.check(fired >= 0 and warn_ticks * Rules.DT >= Rules.DRAGON_BOLT_WARN - 0.05,
		"its Telegraph (%.2f s) comes before the bolt" % (warn_ticks * Rules.DT))
	var r := until(s, "dragon_hit", 4 * Rules.TICK_RATE)
	t.check(int(r[0]) >= 0 and f.balance < Rules.BALANCE_MAX, "the bolt lands and drains Balance (%.0f)" % f.balance)
	t.done()


## Steps until a bolt is within `near` m of fighter 1, then gives it `input`
## once, then idles: every event.
static func meet_bolt(s: RoundSim, near: float, input: InputFrame, hold_swing := 0) -> Array:
	var d := dr(s)
	var f: Fighter = s.fighters[1]
	var evs: Array = []
	var charging := 0
	for k in 8 * Rules.TICK_RATE:
		var close := false
		var toward := input.aim
		for i in Rules.DRAGON_BOLT_MAX:
			if d.bolt_kind[i] == DragonBoss.Bolt.FLYING:
				toward = (d.bolt_pos[i] - Kit.flat(f)).normalized()
				if d.bolt_pos[i].distance_to(Kit.flat(f)) < near:
					close = true
		input.aim = toward
		var inp := {}
		if hold_swing > 0 and d.bolt_count() > 0 and charging < hold_swing:
			var c := Kit.frame(Vector2.ZERO, toward)
			c.swing = not close
			charging += 1 if c.swing else 0
			inp = {1: c}
			if close:
				hold_swing = 0
		elif close and hold_swing == 0:
			inp = {1: input}
		s.step(inp)
		evs.append_array(s.events)
		if close:
			evs.append_array(Kit.run(s, {}, 30))
			return evs
	return evs


func test_parry_sends_a_bolt_back_into_it() -> void:
	print("dragon: a Parry sends a Pearl bolt back into it, and it hurts")
	var s := holding(Vector3(0, 0, -6))
	var d := dr(s)
	var p := Kit.parry()
	p.aim = Vector2(0, -1)
	var evs := meet_bolt(s, 1.3, p)
	var back := Kit.of(evs, "dragon_bolt_back")
	var hurt := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("bolt", false)))
	t.check(back.size() == 1 and not bool(back[0]["bat"]), "Parried back")
	t.check(hurt.size() == 1 and is_equal_approx(float(hurt[0]["dmg"]), Rules.DRAGON_BOLT_BACK_DAMAGE)
		and d.health < d.max_health, "it takes %.0f" % Rules.DRAGON_BOLT_BACK_DAMAGE)
	t.done()


func test_a_charged_swing_bats_a_bolt() -> void:
	print("dragon: a charged Swing Bats a Pearl bolt back (a little)")
	# Released a little before the bolt arrives (the Swing needs its moment):
	# the first release distance that times it right.
	var evs: Array = []
	for near: float in [1.8, 2.1, 2.4, 2.7, 3.0]:
		var s := holding(Vector3(0, 0, -6))
		evs = meet_bolt(s, near, Kit.frame(Vector2.ZERO, Vector2(0, -1)), 60)
		if not Kit.of(evs, "dragon_bolt_back").is_empty():
			break
	var back := Kit.of(evs, "dragon_bolt_back")
	var hurt := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("bat", false)))
	t.check(back.size() == 1 and bool(back[0]["bat"]), "Batted")
	t.check(hurt.size() == 1 and is_equal_approx(float(hurt[0]["dmg"]), Rules.DRAGON_BOLT_BAT_DAMAGE), "it takes a little")
	t.done()


func test_strikes_on_the_claw_knock_the_pearl_out() -> void:
	print("dragon: strikes on its claw shake the Pearl loose, back onto the floor; it sulks")
	var s := holding(Vector3(0, 0, -6))
	var d := dr(s)
	Kit.run(s, {}, 20)
	var f: Fighter = s.fighters[1]
	var c := d.claw_point()
	t.check(c.length() < s.arena_radius, "its claw hangs over the floor")
	d.aim_from(c * 0.85)
	t.check(d.aimed_part == DragonBoss.Part.CLAW and d.pos.y <= Rules.DRAGON_REACH_Y, "a strike there reaches the claw")
	d.take_damage(s, f, Rules.DRAGON_CLAW_GRIP * 0.5)
	t.check(d.held, "one strike is not enough")
	d.take_damage(s, f, Rules.DRAGON_CLAW_GRIP * 0.5)
	t.check(not d.held and d.act == DragonBoss.Act.SULK and not Kit.of(s.events, "dragon_pearl_hit").is_empty(),
		"the Pearl is out, and it sulks")
	Kit.run(s, {}, 60)
	t.check(not d.held and d.pearl.pos.y == 0.0 and d.pearl_at().length() < s.arena_radius, "the Pearl lies on the floor")
	t.done()


func test_it_drops_the_pearl_to_show_off() -> void:
	print("dragon: held long enough, it drops the Pearl itself, laughing")
	var s := holding(Vector3(0, 0, 4))
	var d := dr(s)
	d.hold_time = Rules.DRAGON_HOLD_TIME - 0.05
	var evs := Kit.run(s, {}, 4)
	t.check(not d.held and d.act == DragonBoss.Act.LAUGH and not Kit.of(evs, "dragon_laugh").is_empty(), "dropped, laughing")
	Kit.run(s, {}, 30)
	t.check(d.pearl.pos.y == 0.0 and d.pearl_at().length() < s.arena_radius, "it lands inside the rim")
	t.done()


func test_tail_sweep_telegraph_then_hit_and_rage_fire() -> void:
	print("dragon: the tail sweep's arc shows, then it sweeps; in its Rage it leaves fire clouds")
	var s := dragon_sim([Vector3(0, 0, 10)])
	var d := dr(s)
	d._start_tail(s)
	var w := Kit.of(s.events, "dragon_tail_windup")
	var r := until(s, "dragon_hit", 4 * Rules.TICK_RATE)
	var waited := (int(r[0]) + 1) * Rules.DT
	var sweep := Kit.of(r[1], "dragon_tail_sweep")
	t.check(w.size() == 1, "its arc shows (dragon_tail_windup)")
	t.check(int(r[0]) >= 0 and waited >= Rules.DRAGON_TAIL_WARN - 0.05 and not sweep.is_empty(),
		"the tail hits %.2f s after its arc showed" % waited)
	t.check(d.fire.is_empty(), "no fire outside its Rage")
	var s2 := dragon_sim([Vector3(0, 0, 4)])
	var d2 := dr(s2)
	d2.raging = true
	d2._start_tail(s2)
	Kit.run(s2, {}, roundi((Rules.DRAGON_RAGE_TAIL_WARN + Rules.DRAGON_TAIL_TIME) * Rules.TICK_RATE) + 2)
	t.check(d2.fire.size() == Rules.DRAGON_FIRE_COUNT, "in its Rage, %d fire clouds" % d2.fire.size())
	var at := Vector2(float(d2.fire[2]["x"]), float(d2.fire[2]["z"]))
	var f: Fighter = s2.fighters[1]
	f.pos = Vector3(at.x, 0, at.y)
	var evs := Kit.run(s2, {}, 3)
	t.check(Kit.of(evs, "dragon_hit").filter(func(e: Dictionary) -> bool: return e["w"] == "fire").size() == 1,
		"a fire cloud burns a fighter in it once")
	t.done()


func test_cloud_puff_blows_a_ridden_cloud_away() -> void:
	print("dragon: it Telegraphs a Cloud puff at a ridden cloud, then blows it away from the floor")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	var sea := s.hazard as CloudSea
	s.step({})
	var c := sea.cloud_center(1)
	(s.fighters[1] as Fighter).pos = Vector3(c.x, 0, c.y)
	d._start_puff(s, 1)
	var r := until(s, "dragon_puff", 3 * Rules.TICK_RATE)
	var waited := (int(r[0]) + 1) * Rules.DT
	t.check(int(r[0]) >= 0 and waited >= Rules.DRAGON_PUFF_WARN - 0.05, "puffed %.2f s after its Telegraph" % waited)
	Kit.run(s, {}, 30)
	t.check(sea.puff_off[0].dot(c.normalized()) > 1.0, "the cloud is sent off away from the floor (%.1f m)" % sea.puff_off[0].length())
	t.done()


func test_rage_dives_twice_per_landing() -> void:
	print("dragon: below 30% it Rages, and dives twice for each landing: a pass, then the real one")
	var s := dragon_sim([Vector3(-6, 0, 6)])
	var d := dr(s)
	d.aimed_part = DragonBoss.Part.HEAD
	d.lying = true  # only so the strike counts
	d.pos.y = 0.0
	d.take_damage(s, s.fighters[1], d.max_health * 0.75 / Rules.DRAGON_GUARD_MULT)
	d.lying = false
	t.check(d.raging and not Kit.of(s.events, "dragon_rage").is_empty(), "Raging")
	d._set_act(DragonBoss.Act.CIRCLE, 99.0)
	lay_pearl(d, Vector2(0, -3), true)
	var evs := Kit.run(s, {}, 6 * Rules.TICK_RATE)
	var dives := Kit.of(evs, "dragon_dive")
	t.check(dives.size() >= 2 and bool(dives[0]["pass"]) and not bool(dives[1]["pass"]), "a pass, then the real dive")
	t.check(d.held, "the second one takes the Pearl")
	t.done()


func test_pearl_off_the_edge_is_caught() -> void:
	print("dragon: a Pearl that falls into the void: it catches it below")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	var sea := s.hazard as CloudSea
	s.step({})
	var spot := Vector2.ZERO
	for k in 36:
		var p := Vector2.from_angle(TAU * k / 36.0) * 17.0
		if sea.cloud_under(p) < 0 and not sea.on_floor(p, s.arena_radius):
			spot = p
			break
	d.pearl.pos = Vector3(spot.x, 0.0, spot.y)
	var evs := Kit.run(s, {}, Rules.TICK_RATE)
	t.check(d.held and not Kit.of(evs, "dragon_grab").is_empty(), "it has it again")
	t.done()


func test_crumbling_rim_and_defeat() -> void:
	print("dragon: the main floor's rim crumbles as it weakens; Defeated, the team wins")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	d.health = d.max_health * 0.6
	var evs := Kit.run(s, {}, roundi((Rules.BOSS_FLOOR_WARN + 2.0 / Rules.BOSS_FLOOR_SHRINK_SPEED) * Rules.TICK_RATE))
	t.check(not Kit.of(evs, "boss_floor").is_empty() and absf(s.arena_radius - Rules.CLOUD_SEA_FLOOR[1]) < 0.01,
		"the rim crumbles to %.1f" % s.arena_radius)
	d.aimed_part = DragonBoss.Part.CLAW
	d.pos.y = 0.0
	d.take_damage(s, s.fighters[1], 1e9)
	evs = s.events.duplicate()
	evs.append_array(Kit.run(s, {}, 10))
	t.check(d.is_defeated() and not Kit.of(evs, "dragon_defeated").is_empty(), "Defeated")
	t.check(not Kit.of(evs, "win").is_empty(), "the team wins the Round")
	t.done()


func test_the_team_loses_when_the_pool_is_spent() -> void:
	print("dragon: the team loses once its Stock pool is spent and nobody is left")
	var s := dragon_sim([Vector3(0, 0, 4)])
	s.team_stocks = 0
	var sea := s.hazard as CloudSea
	s.step({})
	for k in 36:
		var p := Vector2.from_angle(TAU * k / 36.0) * 19.0
		if not sea.on_floor(p, s.arena_radius):
			(s.fighters[1] as Fighter).pos = Vector3(p.x, 0, p.y)
			break
	var evs := Kit.run(s, {}, 120)
	t.check(not Kit.of(evs, "boss_win").is_empty(), "the dragon wins")
	t.done()


func test_bots_golf_the_pearl_and_strike_the_head() -> void:
	print("dragon bots: they golf the Pearl into its holes, hit its head on the bridge and get off at lift-off")
	var m := MatchSim.new()
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": ["tiger", "panda", "crane", "rabbit"][k]})
	m.setup(entries, "", false, false, 77, false, 3, false, false, "dragon")
	var brains := {}
	for k in 4:
		brains[k + 1] = BotBrain.new(900 + k)
	var golfed := 0
	var crashes := 0
	var sunk := 0
	var head_hits := 0
	var rides := 0
	var riders := 0
	for i in 200 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		var d := m.sim.boss as DragonBoss
		for e: Dictionary in m.events:
			match String(e["t"]):
				"dragon_pearl_hit":
					golfed += 1
				"dragon_crash":
					crashes += 1
				"dragon_pearl_sunk":
					sunk += 1
				"boss_hit":
					if bool(e["stun"]) and float(e["dmg"]) > 5.0:
						head_hits += 1
				"dragon_rise":
					rides += 1
					for id: int in m.sim.fighters:
						var f: Fighter = m.sim.fighters[id]
						if f.is_in() and Vector2(f.pos.x, f.pos.z).length() > m.sim.arena_radius + 0.5 \
								and (m.sim.hazard as CloudSea).cloud_under(Vector2(f.pos.x, f.pos.z)) < 0:
							riders += 1
		if d == null or m.finished:
			break
	t.check(golfed >= 5 and sunk >= 3 and crashes >= 3, "they golf it (%d strikes) into holes (%d) and crashes (%d)" % [
		golfed, sunk, crashes])
	t.check(head_hits >= 10, "and strike its head while it lies there (%d)" % head_hits)
	t.check(rides > 0 and riders <= rides / 2, "few are left on it as it rises (%d in %d lift-offs)" % [riders, rides])
	t.done()


func test_a_stunned_bridge_lies_still_as_its_cloud_drifts_away() -> void:
	print("dragon: lying Stunned with her head on a drifting cloud, her body stays put as the cloud drifts on under it")
	var s := dragon_sim([Vector3(0, 0, 4)])
	var d := dr(s)
	var sea := s.hazard as CloudSea
	s.step({})
	var c := sea.cloud_center(1)
	d.lane_dir = c.normalized()
	d.lane_from = c - d.lane_dir * Rules.DRAGON_DIVE_RUN
	d.lane_to = c
	d.dive_cloud = 1
	d._crash(s)
	d._set_act(DragonBoss.Act.STUNNED, 999.0)
	t.check(sea.cloud_under(d.head) == 1, "it crashed with its head on cloud 1")
	var head := d.head
	var body := d.body.duplicate()
	var from := sea.cloud_center(1)
	var still := true
	for k in 4 * Rules.TICK_RATE:
		s.step({})
		still = still and d.head == head and d.body == body and sea.bridge == d.bridge_points()
	t.check(sea.cloud_center(1).distance_to(from) > 0.5,
		"the cloud drifts on (%.2f m)" % sea.cloud_center(1).distance_to(from))
	t.check(still and d.lying, "every point of her body stays where it landed")
	t.done()


func test_no_one_falls_off_the_sides_of_the_bridge() -> void:
	print("dragon: walked, Dodged or knocked sideways over the open sea, a fighter on her body stays on it")
	var s := still_bridge([Vector3(0, 0, 4)], false)
	var d := dr(s)
	var sea := s.hazard as CloudSea
	var k := -1
	for i in d.body.size():
		var across := Vector2(-d.heading.y, d.heading.x)
		var q := d.body[i]
		if sea.cloud_under(q) < 0 and sea.cloud_under(q + across * 3.0) < 0 and sea.cloud_under(q - across * 3.0) < 0:
			k = i
			break
	t.check(k >= 0, "a point of her body lies over the open sea")
	var across := Vector2(-d.heading.y, d.heading.x)
	var f: Fighter = s.fighters[1]
	var spot := d.body[k]
	# Walking straight off the side.
	f.pos = Vector3(spot.x, 0, spot.y)
	for n in 2 * Rules.TICK_RATE:
		s.step({1: Kit.frame(across, across)})
	t.check(f.is_in() and sea.on_bridge(Kit.flat(f)), "walking off its side, it stays on her body")
	# Dodging off the other side.
	f.pos = Vector3(spot.x, 0, spot.y)
	s.step({1: Kit.frame(-across, -across, true)})
	for n in Rules.TICK_RATE:
		s.step({1: Kit.frame(-across, -across)})
	t.check(f.is_in() and sea.on_bridge(Kit.flat(f)), "Dodging off its side, it stays on her body")
	# Knocked hard sideways.
	f.pos = Vector3(spot.x, 0, spot.y)
	f.launch(Vector3(across.x, 0.0, across.y) * Rules.KNOCKBACK_MAX * 2.0)
	var off := false
	for n in 2 * Rules.TICK_RATE:
		s.step({})
		off = off or not f.is_in()
	t.check(not off and f.is_in() and sea.on_bridge(Kit.flat(f)),
		"knocked sideways over the sea, it stays on her body (%.2f m from its line)" % Kit.flat(f).distance_to(sea.bridge_nearest(Kit.flat(f))))
	t.done()


## She lies Stunned as a still bridge (its head on cloud 1 if `on_cloud`, else
## wherever the crash put it), for good, the imps away: the sim.
static func still_bridge(spots: Array, on_cloud: bool, animal := "panda") -> RoundSim:
	var s := dragon_sim(spots, animal)
	var d := dr(s)
	var sea := s.hazard as CloudSea
	if on_cloud:
		s.step({})
		var c := sea.cloud_center(1)
		d.lane_dir = c.normalized()
		d.lane_from = c - d.lane_dir * Rules.DRAGON_DIVE_RUN
		d.lane_to = c
		d.dive_cloud = 1
		d._crash(s)
	else:
		d.act_len = 99.0
		crash(s)
	d._set_act(DragonBoss.Act.STUNNED, 999.0)
	for k in d.imp_state.size():
		d.imp_state[k] = DragonBoss.Imp.OFF
		d.imp_time[k] = 999.0
	return s


## How far along the bridge toward her head (0 at its centre, negative behind).
static func along_head(d: DragonBoss, f: Fighter) -> float:
	return (Kit.flat(f) - d.head).dot(d.heading)


func test_a_cloud_drifting_under_the_bridge_does_not_carry_its_riders() -> void:
	print("dragon: a drifting cloud sliding under her body lying as a bridge leaves those standing on the body where they are")
	var s := still_bridge([Vector3(0, 0, 4)], true)
	var d := dr(s)
	var sea := s.hazard as CloudSea
	var spot := Vector2.INF
	for k in d.body.size():
		var p := d.body[k]
		if sea.cloud_under(p) == 1 and p.distance_to(d.head) > Rules.DRAGON_HEAD_WALL + 1.0:
			spot = p
			break
	t.check(spot != Vector2.INF, "a point of her body lies over cloud 1")
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(spot.x, 0, spot.y)
	var from := sea.cloud_center(1)
	var still := true
	for k in 60:
		s.step({})
		still = still and Kit.flat(f).distance_to(spot) < 0.01
	t.check(sea.cloud_center(1).distance_to(from) > 0.3,
		"the cloud drifts on (%.2f m)" % sea.cloud_center(1).distance_to(from))
	t.check(still and f.is_in() and f.state == Fighter.State.NORMAL and sea.on_bridge(Kit.flat(f)),
		"the fighter on her body keeps its place (%.2f m off)" % Kit.flat(f).distance_to(spot))
	t.done()


func test_her_head_is_a_wall_at_the_bridge_end() -> void:
	print("dragon: walking along her body toward her head stops at her head; it never walks off through it")
	for on_cloud: bool in [false, true]:
		var s := still_bridge([Vector3(0, 0, 4)], on_cloud)
		var d := dr(s)
		var f: Fighter = s.fighters[1]
		var start := d.body[4]
		f.pos = Vector3(start.x, 0, start.y)
		var stop := Rules.DRAGON_HEAD_WALL + f.stat("radius")
		var past := 0.0
		for k in 3 * Rules.TICK_RATE:
			s.step({1: Kit.frame(d.heading, d.heading)})
			past = maxf(past, along_head(d, f) + stop)
		var sea := s.hazard as CloudSea
		t.check(past < 0.01 and absf(along_head(d, f) + stop) < 0.05,
			"%s: it stops %.2f m short of her head's centre (%.3f past)" % [
				"on a cloud" if on_cloud else "over the sea", -along_head(d, f), past])
		t.check(f.is_in() and f.state == Fighter.State.NORMAL and sea.on_bridge(Kit.flat(f)),
			"and still stands on her body")
	t.done()


func test_a_combo_at_her_head_stays_on_the_bridge() -> void:
	print("dragon: three-hit Combos at her head never carry the striker past it and off the bridge")
	for animal: String in ["rhino", "panda", "tiger"]:
		var s := still_bridge([Vector3(0, 0, 4)], false, animal)
		var d := dr(s)
		var f: Fighter = s.fighters[1]
		var stop := Rules.DRAGON_HEAD_WALL + f.stat("radius")
		var start := d.head - d.heading * (stop + 0.3)
		f.pos = Vector3(start.x, 0, start.y)
		f.facing = d.heading
		var hp := d.health
		var past := -99.0
		var off := false
		for k in 4 * 3 * 8 + 30:
			var press := k < 4 * 3 * 8 and k % 8 < 2
			var fr := Kit.frame(d.heading if k % 24 >= 20 else Vector2.ZERO, d.heading)
			fr.swing = press
			s.step({1: fr})
			past = maxf(past, along_head(d, f) + stop)
			off = off or not f.is_in() or f.state == Fighter.State.FALLING
		t.check(d.health < hp, "%s: its Combos strike her head (%.0f off)" % [animal, hp - d.health])
		t.check(past < 0.01 and not off and (s.hazard as CloudSea).on_bridge(Kit.flat(f)),
			"%s: it stays on her body, never past her head (%.3f past)" % [animal, past])
	t.done()


# --- Thunder imps ---------------------------------------------------------------------

## Steps n ticks with her circling and doing nothing else (no move, no swoop):
## every event.
static func calm(s: RoundSim, n: int, inputs: Dictionary = {}) -> Array:
	var d := dr(s)
	var evs: Array = []
	for k in n:
		d.act_len = 99.0
		d.pearl_idle = 0.0
		s.step(inputs)
		evs.append_array(s.events)
	return evs


## Only imp `keep` stays on its cloud (the others knocked off for long).
static func one_imp(d: DragonBoss, keep: int) -> void:
	for k in d.imp_state.size():
		if k != keep:
			d.imp_state[k] = DragonBoss.Imp.OFF
			d.imp_time[k] = 999.0


func test_imps_telegraph_then_throw_an_orb() -> void:
	print("dragon: a Thunder imp on a drifting cloud Telegraphs, then throws a slow lightning orb that drains")
	var s := dragon_sim([Vector3(0, 0, 0)])
	var d := dr(s)
	t.check(d.imp_state.size() == CloudSea.drifting_cloud_count() and d.imps_up() == d.imp_state.size(),
		"one imp rides each drifting cloud (%d)" % d.imp_state.size())
	one_imp(d, 0)
	var f: Fighter = s.fighters[1]
	var windup := -1
	var thrown := -1
	var hit := -1
	for k in 16 * Rules.TICK_RATE:
		var evs := calm(s, 1)
		if windup < 0 and not Kit.of(evs, "dragon_imp_windup").is_empty():
			windup = k
		if thrown < 0 and not Kit.of(evs, "dragon_imp_orb").is_empty():
			thrown = k
		if hit < 0 and not Kit.of(evs, "dragon_hit").filter(func(e: Dictionary) -> bool: return String(e["w"]) == "imp_orb").is_empty():
			hit = k
			break
	var sea := s.hazard as CloudSea
	t.check(sea.cloud_under(d.imp_at[0]) == 1, "the imp perches on its cloud")
	t.check(windup >= 0 and thrown > windup and float(thrown - windup) * Rules.DT >= Rules.DRAGON_IMP_WARN - 0.05,
		"its Telegraph (%.2f s) comes before the throw" % (float(thrown - windup) * Rules.DT))
	t.check(hit > thrown and f.balance < Rules.BALANCE_MAX, "the orb lands later and drains Balance (%.0f)" % f.balance)
	t.done()


func test_a_swing_knocks_an_imp_off_until_she_flies_again() -> void:
	print("dragon: a Swing knocks an imp off its cloud; it stays silent while she lies Stunned, back once she has flown a while")
	var s := dragon_sim([Vector3(0, 0, 0)])
	var d := dr(s)
	calm(s, 1)
	var f: Fighter = s.fighters[1]
	var at := d.imp_at[0]
	var stand := at - at.normalized() * 1.0
	f.pos = Vector3(stand.x, 0, stand.y)
	var evs := swing(s, 1, at.normalized(), 10)
	var knocked := Kit.of(evs, "dragon_imp_knocked")
	t.check(knocked.size() == 1 and int(knocked[0]["i"]) == 0 and int(knocked[0]["by"]) == 1,
		"the Swing knocks imp 0 off")
	t.check(d.imp_state[0] == DragonBoss.Imp.OFF and d.health < d.max_health,
		"it is off, and she feels it a little (%.0f)" % (d.max_health - d.health))
	f.pos = Vector3.ZERO
	d._set_act(DragonBoss.Act.STUNNED, 999.0)
	var quiet := 0
	for k in int((Rules.DRAGON_IMP_RETURN + 2.0) * Rules.TICK_RATE):
		d.pearl_idle = 0.0
		s.step({})
		quiet += Kit.of(s.events, "dragon_imp_windup").size() + Kit.of(s.events, "dragon_imp_return").size()
	t.check(quiet == 0 and d.imp_state[0] == DragonBoss.Imp.OFF, "while she is Stunned no imp throws or comes back")
	d._set_act(DragonBoss.Act.CIRCLE, 99.0)
	var back := calm(s, int((Rules.DRAGON_IMP_RETURN + 0.5) * Rules.TICK_RATE))
	t.check(Kit.of(back, "dragon_imp_return").filter(func(e: Dictionary) -> bool: return int(e["i"]) == 0).size() == 1,
		"after she has flown DRAGON_IMP_RETURN s it comes back")
	t.done()


func test_a_parried_orb_knocks_its_imp_off() -> void:
	print("dragon: a Parry sends an imp's orb back, knocking that imp off its cloud")
	var s := dragon_sim([Vector3(0, 0, 0)])
	var d := dr(s)
	one_imp(d, 1)
	var f: Fighter = s.fighters[1]
	var evs: Array = []
	for k in 16 * Rules.TICK_RATE:
		var inp := {}
		for i in Rules.DRAGON_IMP_ORB_MAX:
			if d.orb_kind[i] == DragonBoss.Bolt.FLYING and d.orb_pos[i].distance_to(Kit.flat(f)) < 1.3:
				var p := Kit.parry()
				p.aim = (d.orb_pos[i] - Kit.flat(f)).normalized()
				inp = {1: p}
		evs.append_array(calm(s, 1, inp))
		if not inp.is_empty():
			evs.append_array(calm(s, 2 * Rules.TICK_RATE))
			break
	t.check(Kit.of(evs, "dragon_imp_orb_back").size() == 1, "the orb is Parried back")
	var knocked := Kit.of(evs, "dragon_imp_knocked")
	t.check(knocked.size() == 1 and int(knocked[0]["i"]) == 1 and int(knocked[0]["by"]) == 1 and d.imps_up() == 0,
		"it flies home and knocks its imp off")
	t.done()


func test_imps_quicken_in_her_rage_and_flee_at_defeat() -> void:
	print("dragon: in her Rage the imps' Telegraph is shorter; Defeated, they and their orbs are gone")
	var s := dragon_sim([Vector3(0, 0, 0)])
	var d := dr(s)
	d.raging = true
	var r := until(s, "dragon_imp_windup", 10 * Rules.TICK_RATE)
	var w := Kit.of(r[1], "dragon_imp_windup")
	t.check(not w.is_empty() and is_equal_approx(float(w[0]["w"]), Rules.DRAGON_RAGE_IMP_WARN), "a Rage Telegraph")
	t.check(Rules.DRAGON_RAGE_IMP_EVERY < Rules.DRAGON_IMP_EVERY and Rules.DRAGON_RAGE_REST < Rules.DRAGON_REST,
		"they throw more often and she rests less")
	calm(s, 2 * Rules.TICK_RATE)
	d._lose(s, s.fighters[1], d.health + 1.0)
	t.check(d.is_defeated() and d.imps_up() == 0 and d.orb_count() == 0, "Defeated: no imps, no orbs")
	t.done()


func test_tail_sweep_sends_a_cloud_wave_across_the_floor() -> void:
	print("dragon: the tail sweep ends in a Cloud wave rolling across the whole main floor; a Dodge lets it pass")
	var s := dragon_sim([Vector3(0, 0, 10), Vector3(0, 0, 0), Vector3(0, 0, 0)])
	var d := dr(s)
	d._start_tail(s)
	var inward := -d.tail_c.normalized()
	var side := Vector2(-inward.y, inward.x)
	var far := d.tail_c + inward * (s.arena_radius * 2.0 - 2.0)
	var mid := d.tail_c + inward * (s.arena_radius + 1.0) + side * 3.0
	(s.fighters[2] as Fighter).pos = Vector3(far.x, 0, far.y)
	(s.fighters[3] as Fighter).pos = Vector3(mid.x, 0, mid.y)
	var r := until(s, "dragon_wave", 4 * Rules.TICK_RATE)
	var sweep_at := -1
	for k in (r[1] as Array).size():
		if String((r[1] as Array)[k]["t"]) == "dragon_tail_sweep":
			sweep_at = k
	t.check(int(r[0]) >= 0 and sweep_at >= 0 and d.wave_count() == 1, "the sweep came first, then one Cloud wave rolls out")
	d.act_len = 999.0  # she circles on, no new move while it rolls
	var far_m := far.distance_to(d.tail_c)
	# Fighter 3 Dodges into the front just before it arrives; fighter 2 stands.
	var evs: Array = []
	var dodged := false
	for k in 5 * Rules.TICK_RATE:
		var inputs := {}
		var p3 := Vector2((s.fighters[3] as Fighter).pos.x, (s.fighters[3] as Fighter).pos.z)
		var eta := (p3.distance_to(d.wave_c[0]) - 0.55 - Rules.DRAGON_WAVE_HALF - d.wave_r[0]) / Rules.DRAGON_WAVE_SPEED
		if not dodged and d.wave_on[0] != 0 and eta <= 0.05:
			var fr := Kit.frame(-inward, -inward)
			fr.dodge = true
			inputs[3] = fr
			dodged = true
		s.step(inputs)
		evs.append_array(s.events)
		if d.wave_count() == 0:
			break
	var hits := Kit.of(evs, "dragon_hit").filter(func(e: Dictionary) -> bool: return e["w"] == "wave")
	t.check(hits.any(func(e: Dictionary) -> bool: return int(e["id"]) == 2),
		"it knocks over a fighter standing far across the floor (%.1f m from her tail)" % far_m)
	t.check(dodged and not hits.any(func(e: Dictionary) -> bool: return int(e["id"]) == 3), "a well-timed Dodge lets it roll past")
	t.check(d.wave_count() == 0, "it is gone once it has crossed the floor")
	var sea := s.hazard as CloudSea
	t.check(not DragonBoss._on_main_floor(s, sea.cloud_center(1)), "a drifting cloud stands above it")
	var s2 := dragon_sim([Vector3(0, 0, 4)])
	var d2 := dr(s2)
	d2.raging = true
	d2._start_tail(s2)
	until(s2, "dragon_wave", 4 * Rules.TICK_RATE)
	t.check(d2.wave_count() == 2, "in her Rage two waves roll, one behind the other")
	t.done()


func test_lock_on_dash_marks_then_dashes_edge_to_edge() -> void:
	print("dragon: the Streak marks a fighter, shows each lane through it, then dashes edge to edge")
	var s := dragon_sim([Vector3(3, 0, 2), Vector3(-6, 0, -6)])
	var d := dr(s)
	d._start_dash(s)
	var lock := Kit.of(s.events, "dragon_lock")
	var mark := d.dash_target
	var spot: Vector3 = (s.fighters[mark] as Fighter).pos
	var r := until(s, "dragon_dash_windup", 3 * Rules.TICK_RATE)
	var waited := (int(r[0]) + 1) * Rules.DT
	t.check(lock.size() == 1 and int(r[0]) >= 0 and waited >= Rules.DRAGON_LOCK_WARN - 0.05,
		"she marks a fighter, and its first lane shows %.2f s later" % waited)
	var off := absf(d.lane_dir.cross(Vector2(spot.x, spot.z) - d.lane_from))
	t.check(off < 0.2, "the lane runs through her mark (%.2f m off)" % off)
	t.check(d.lane_from.length() > s.arena_radius and d.lane_to.length() > s.arena_radius,
		"it runs edge to edge, past the rim at both ends")
	var r2 := until(s, "dragon_dash", 2 * Rules.TICK_RATE)
	var w2 := (int(r2[0]) + 1) * Rules.DT
	t.check(int(r2[0]) >= 0 and w2 >= Rules.DRAGON_DASH_WARN - 0.05, "the dash runs %.2f s after its lane showed" % w2)
	var r3 := until(s, "dragon_hit", 2 * Rules.TICK_RATE)
	t.check(int(r3[0]) >= 0 and String(Kit.of(r3[1], "dragon_hit")[0]["w"]) == "dash", "it hits the fighter standing in its lane")
	var evs: Array = []
	evs.append_array(lock)
	var dirs: Array[Vector2] = [d.lane_dir]
	for k in 20 * Rules.TICK_RATE:
		s.step({})
		evs.append_array(s.events)
		if not Kit.of(s.events, "dragon_dash").is_empty():
			dirs.append(d.lane_dir)
		if d.act != DragonBoss.Act.DASH_WINDUP and d.act != DragonBoss.Act.DASH:
			break
	var passes := 1 + Kit.of(evs, "dragon_dash").size()
	t.check(passes == Rules.DRAGON_DASH_PASSES, "%d passes" % passes)
	var least := PI
	for k in range(1, dirs.size()):
		var turn := absf(dirs[k].angle_to(dirs[k - 1]))
		least = minf(least, minf(turn, PI - turn))  # between the lines, whichever way run
	t.check(dirs.size() == passes and least >= minf(Rules.DRAGON_DASH_TURN_MIN, PI - Rules.DRAGON_DASH_TURN_MAX) - 0.01,
		"each pass crosses at a new angle, never back along the last line (the least turn %.0f degrees)" % rad_to_deg(least))
	var s2 := dragon_sim([Vector3(3, 0, 2), Vector3(-6, 0, -6)])
	var d2 := dr(s2)
	d2.raging = true
	d2._start_dash(s2)
	var n := 0
	for k in 25 * Rules.TICK_RATE:
		s2.step({})
		n += Kit.of(s2.events, "dragon_dash").size()
		if d2.act == DragonBoss.Act.LIFT:
			break
	t.check(n == Rules.DRAGON_RAGE_DASH_PASSES, "in her Rage, %d passes" % n)
	t.done()


func test_her_moves_rarely_repeat() -> void:
	print("dragon: her moves are mixed, the same move rarely twice in a row")
	var s := dragon_sim([Vector3(0, 0, 4), Vector3(4, 0, 0)])
	var d := dr(s)
	s.step({})
	d.moves = 1
	var seen := {}
	var repeats := 0
	var prev := -1
	for k in 300:
		d._next_move(s)
		seen[d.last_move] = true
		if d.last_move == prev:
			repeats += 1
		prev = d.last_move
	t.check(seen.has(DragonBoss.Move.TAIL) and seen.has(DragonBoss.Move.DASH), "she sweeps her tail and dashes")
	t.check(repeats < 300 / 5, "the same move twice running %d times in 300" % repeats)
	t.done()


func test_her_health_follows_the_team_still_fighting() -> void:
	print("dragon: a fighter out for good takes its share of her health off, the same share left")
	var s := dragon_sim([Vector3(0, 0, 4), Vector3(4, 0, 0)])
	var d := dr(s)
	var two := Rules.DRAGON_HEALTH + Rules.DRAGON_HEALTH_PER_FIGHTER * 2.0
	t.check(is_equal_approx(d.max_health, two), "her health is for two fighters")
	d.health = d.max_health * 0.5
	s.step({})
	s.eliminate(2)
	s.step({})
	var one := Rules.DRAGON_HEALTH + Rules.DRAGON_HEALTH_PER_FIGHTER
	t.check(is_equal_approx(d.max_health, one) and absf(d.health / d.max_health - 0.5) < 0.01,
		"now for one: %.0f of %.0f" % [d.health, d.max_health])
	t.done()


# --- The target hole ----------------------------------------------------------------

func test_her_target_hole_is_drawn_from_her_seed() -> void:
	print("dragon: only one Pearl hole counts, drawn from her seed: the same seed, the same hole; never the one by the Pearl")
	var picks := {}
	for seed in 12:
		var a := dragon_sim([Vector3(-6, 0, 2)])
		var b := dragon_sim([Vector3(-6, 0, 2)])
		a.boss.seed_with(seed * 7919)
		b.boss.seed_with(seed * 7919)
		var ka := dr(a).target_hole
		t.check(ka == dr(b).target_hole, "seed %d: the same target hole on every machine" % seed)
		t.check(ka >= 1 and ka <= DragonBoss.hole_count() and ka != dr(a).nearest_hole(Rules.DRAGON_PEARL_START),
			"seed %d: hole %d, not the one nearest the Pearl" % [seed, ka])
		picks[ka] = true
	t.check(picks.size() >= 4, "different seeds pick different holes (%d of them)" % picks.size())
	var s := dragon_sim([Vector3(-6, 0, 2)])
	t.check(int(dr(s).to_snapshot()[36]) == dr(s).target_hole, "the client sees it (snapshot 36)")
	t.done()


func test_a_wrong_hole_spits_the_pearl_out() -> void:
	print("dragon: a struck Pearl rolling into any other hole is spat back out, harmless, and lies free to golf again")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	d.target_hole = 5
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(d.hole_at(2).x * 0.8 + 1.0, 0.0, d.hole_at(2).y * 0.8)
	var balance := f.balance
	var h := d.hole_at(2)
	var from := h * 0.7
	lay_pearl(d, from, true)
	d.pearl_rest = 0.0
	var v := sqrt(2.0 * Rules.DRAGON_PEARL_FRICTION * from.distance_to(h))
	d.pearl.vel = Vector3((h - from).normalized().x * v, 0.0, (h - from).normalized().y * v)
	var r := until(s, "dragon_pearl_rejected", 4 * Rules.TICK_RATE)
	var rej := Kit.of(r[1], "dragon_pearl_rejected")
	t.check(int(r[0]) >= 0 and rej.size() == 1 and int(rej[0]["k"]) == 2
		and Vector2(float(rej[0]["x"]), float(rej[0]["z"])).distance_to(h) < 0.01, "hole 2 spits it out (x, z on the event)")
	t.check(Kit.of(r[1], "dragon_pearl_sunk").is_empty() and d.sunk == 0, "it never sinks")
	t.check(d.pearl.vel.y > 0.0 and Vector2(d.pearl.vel.x, d.pearl.vel.z).dot(-h) > 0.0, "it pops up, rolling back inward")
	var evs := Kit.run(s, {}, 3 * Rules.TICK_RATE)
	t.check(Kit.of(evs, "dragon_pearl_rejected").is_empty() and Kit.of(evs, "dragon_pearl_sunk").is_empty(),
		"spat out once: the hole does not take it back")
	t.check(d.ball() != null and d.pearl_resting() and d.pearl_at().distance_to(h) > Rules.DRAGON_HOLE_RADIUS
		and d.pearl_at().distance_to(h) < 4.0 and d.pearl_at().length() < s.arena_radius,
		"it lies free a little way in from the hole (%.1f m)" % d.pearl_at().distance_to(h))
	t.check(is_equal_approx(f.balance, balance) and Kit.of(evs, "dragon_hit").is_empty(), "no harm to anyone")
	t.done()


func test_the_target_hole_still_makes_her_crash() -> void:
	print("dragon: a Pearl rolling into the target hole sinks, and she crashes into a bridge")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	d.target_hole = 4
	var h := d.hole_at(4)
	lay_pearl(d, h * 0.7, true)
	d.pearl_rest = 0.0
	var v := sqrt(2.0 * Rules.DRAGON_PEARL_FRICTION * (h * 0.7).distance_to(h))
	d.pearl.vel = Vector3((h * 0.3).normalized().x * v, 0.0, (h * 0.3).normalized().y * v)
	var r := until(s, "dragon_crash", 6 * Rules.TICK_RATE)
	t.check(int(r[0]) >= 0 and not Kit.of(r[1], "dragon_pearl_sunk").is_empty()
		and Kit.of(r[1], "dragon_pearl_rejected").is_empty(), "it sinks in hole 4 and she crashes")
	t.done()


func test_she_picks_a_new_target_hole_each_time_she_rises() -> void:
	print("dragon: each time she rises from a bridge she picks a new target hole, never the last one twice running")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	crash(s)
	t.check(d.lying, "she lies as a bridge")
	var before := d.target_hole
	var r := until(s, "dragon_rise", 10 * Rules.TICK_RATE)
	t.check(int(r[0]) >= 0 and d.target_hole != before and d.target_hole >= 1, "she rises: hole %d, not %d" % [d.target_hole, before])
	var repeats := 0
	var by_pearl := 0
	for k in 200:
		var last := d.target_hole
		d.pearl.pos = Vector3(d.hole_at(last).x * 0.9, 0.0, d.hole_at(last).y * 0.9)
		d._rise(s)
		if d.target_hole == last:
			repeats += 1
		if d.target_hole == d.nearest_hole(d.pearl_at()):
			by_pearl += 1
	t.check(repeats == 0 and by_pearl == 0, "in 200 rises: never the last hole (%d), never the Pearl's (%d)" % [repeats, by_pearl])
	t.done()


func test_a_pearl_sunk_in_the_old_target_is_spat_out_as_she_rises() -> void:
	print("dragon: a Pearl sunk while she lies as a bridge is in the old target: it is spat out as she rises")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	crash(s)
	d.sink(s, d.target_hole)
	var old := d.target_hole
	var r := until(s, "dragon_rise", 10 * Rules.TICK_RATE)
	var rej := Kit.of(r[1], "dragon_pearl_rejected")
	t.check(int(r[0]) >= 0 and d.sunk == 0 and rej.size() == 1 and int(rej[0]["k"]) == old,
		"hole %d spits it out as hole %d becomes the target" % [old, d.target_hole])
	t.done()


func test_her_target_hole_survives_a_rollback() -> void:
	print("dragon: her target hole and its draws are saved and restored with the rest of the Match (rollback)")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	var saved := SimState.capture(d)
	var first: Array[int] = []
	for k in 5:
		d._rise(s)
		first.append(d.target_hole)
	SimState.restore_into(d, saved)
	var again: Array[int] = []
	for k in 5:
		d._rise(s)
		again.append(d.target_hole)
	t.check(first == again, "the same holes after a restore: %s" % str(first))
	t.done()


## Steps s with a bot for fighter 1 for n ticks: every event.
static func bot_run(s: RoundSim, brain: BotBrain, n: int) -> Array:
	var evs: Array = []
	for k in n:
		s.step({1: brain.think_in_sim(s, 1)})
		evs.append_array(s.events)
	return evs


## A putt that stopped short, the golfer bot at its spot behind the Pearl, as
## her dive's Telegraph starts: [sim, brain].
static func short_putt() -> Array:
	var s := dragon_sim([Vector3(0, 0, -1)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	d.target_hole = 1
	lay_pearl(d, Vector2.ZERO, true)
	var u := d.hole_at(1).normalized()
	var me: Fighter = s.fighters[1]
	var back := -u * (me.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.DRAGON_BOT_GOLF_GAP)
	me.pos = Vector3(back.x, 0.0, back.y)
	d._start_dive(s, false)
	return [s, BotBrain.new(11)]


func test_a_bot_putts_again_in_her_dive_telegraph() -> void:
	print("dragon bots: a putt that stopped short is struck again in her dive's Telegraph, calling the dive off")
	var r := short_putt()
	var s: RoundSim = r[0]
	var d := dr(s)
	var evs := bot_run(s, r[1], roundi(Rules.DRAGON_DIVE_WARN * Rules.TICK_RATE))
	var hit := Kit.of(evs, "dragon_pearl_hit")
	t.check(not hit.is_empty() and Kit.of(evs, "dragon_dive").is_empty() and d.act != DragonBoss.Act.DIVE_WINDUP,
		"struck again (%d), she calls her dive off" % hit.size())
	t.check(Kit.of(evs, "dragon_hit").is_empty(), "and nobody is hit")
	t.done()


func test_a_bot_putting_again_still_dodges_a_cloud_wave() -> void:
	print("dragon bots: a golfer putting again in her dive's Telegraph still Dodges a Cloud wave about to reach it")
	var r := short_putt()
	var s: RoundSim = r[0]
	var d := dr(s)
	var me: Fighter = s.fighters[1]
	var p := Vector2(me.pos.x, me.pos.z)
	var c := p + Vector2(8.0, 0.0)
	var front := 8.0 - me.stat("radius") - Rules.DRAGON_WAVE_HALF - Rules.DRAGON_WAVE_SPEED * Rules.DRAGON_BOT_WAVE_DODGE_AT * 0.5
	d._spawn_wave(c, Vector2.LEFT, front, 30.0)
	var f := (r[1] as BotBrain).think_in_sim(s, 1)
	t.check(d.act == DragonBoss.Act.DIVE_WINDUP and f.dodge, "it Dodges into the wave's front")
	t.done()


func test_a_forced_spit_is_deterministic_through_a_rollback() -> void:
	print("dragon: a wrong hole spitting the Pearl out plays out the same after a save and restore (rollback)")
	var s := dragon_sim([Vector3(-6, 0, 2)])
	var d := dr(s)
	d.act_len = 99.0
	d.since_move = -99.0
	s.step({})
	d.target_hole = 6
	var h := d.hole_at(3)
	lay_pearl(d, h * 0.7, true)
	d.pearl_rest = 0.0
	var v := sqrt(2.0 * Rules.DRAGON_PEARL_FRICTION * (h * 0.7).distance_to(h))
	d.pearl.vel = Vector3((h * 0.3).normalized().x * v, 0.0, (h * 0.3).normalized().y * v)
	var saved := SimState.capture(s)
	var sums: Array[int] = []
	var spits := 0
	for k in 3 * Rules.TICK_RATE:
		s.step({})
		spits += Kit.of(s.events, "dragon_pearl_rejected").size()
		sums.append(SimState.checksum(SimState.capture(s)))
	t.check(spits == 1 and d.sunk == 0, "hole 3 spits it out once")
	var c := SimState.restore(saved) as RoundSim
	var again: Array[int] = []
	var spits2 := 0
	for k in 3 * Rules.TICK_RATE:
		c.step({})
		spits2 += Kit.of(c.events, "dragon_pearl_rejected").size()
		again.append(SimState.checksum(SimState.capture(c)))
	t.check(spits2 == 1 and sums == again, "restored, the same spit and the same checksum every tick")
	# Forced straight in: the Pearl leaves the hole, armed, and that hole ignores it.
	d._spit(s, 2)
	t.check(d.spat == 2 and d.armed and d.sunk == 0 and not Kit.of(s.events, "dragon_pearl_rejected").is_empty(),
		"_spit: out of hole 2, still struck, hole 2 ignoring it")
	t.done()
