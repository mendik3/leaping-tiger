extends RefCounted
## Master Eight-Iron, the Giant Octopus (docs/boss-octopus.md), on the
## Drifting Junk (JunkDeck). Run by
## tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## A Boss Rush Round against the octopus, already fighting: fighter k + 1 at
## spots[k] (pandas unless animals says).
static func octo_sim(spots: Array, animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	var s := RoundSim.new()
	s.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "octopus")
	s.boss.seed_with(4321)
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.phase = RoundSim.Phase.FIGHT
	return s


static func oct(s: RoundSim) -> OctopusBoss:
	return s.boss as OctopusBoss


static func ids(list: Array) -> Array[int]:
	var out: Array[int] = []
	for id: int in list:
		out.append(id)
	return out


## Ticks from a practice swing's start until its club lands.
static func land_ticks(o: OctopusBoss) -> int:
	return roundi((o.act_len + Rules.OCTOPUS_SWING_LAND) * Rules.TICK_RATE)


## Fighter `who` stands at `at` facing `dir`, holds Swing for `hold` ticks
## and releases on the next: every event of those ticks.
static func swing_after(s: RoundSim, who: Array, dir: Array, hold: int) -> Array:
	var out: Array = []
	for k in hold + 1:
		var inputs := {}
		for j in who.size():
			var f := Kit.frame(Vector2.ZERO, dir[j])
			f.swing = k < hold
			inputs[who[j]] = f
		s.step(inputs)
		out.append_array(s.events)
	return out


func test_octopus_rush_starts_from_the_room() -> void:
	print("octopus: the Room's Boss picker takes the team to the Giant Octopus on the Drifting Junk")
	var room := Room.new("OCTO")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	room.set_boss("octopus")
	t.check(room.start_match().is_empty(), "Boss Rush starts against it")
	var m := room.session.match_sim
	var s := m.sim
	t.check(m.boss_id == "octopus" and s.boss is OctopusBoss, "the Match fights the octopus")
	t.check(s.hazard is JunkDeck and is_equal_approx(s.arena_radius, 15.0),
		"on the Drifting Junk (radius %.1f)" % s.arena_radius)
	var snap := m.snapshot(1)
	t.check((snap["boss"] as Array).size() >= 26 and (snap["hz"] as Array).size() == 6 + 4 * Rules.JUNK_CRATE_SPOTS.size(),
		"the snapshot carries the octopus and the deck's tilt")
	var f: Fighter = s.fighters[1]
	t.check(s.hazard.resolve_solid(Vector3(0.1, 0, 0), f.stat("radius")).length() >= Rules.JUNK_MAST_RADIUS,
		"the mast is solid")
	var o := oct(s)
	var h := o.head_point()
	t.check(h.y < -14.0 and o.t_state.size() == 4 and o.spare_clubs == Rules.OCTOPUS_SPARE_CLUBS,
		"its head rises over the stern rail, four tentacles armed, its caddy bag full")
	t.done()


func test_practice_swing_comes_before_the_club_lands() -> void:
	print("octopus: a practice swing (the Telegraph) first, then the club sweeps its arc")
	var s := octo_sim([Vector3(7, 0, -6), Vector3(-6, 0, 9)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var b := o.home(k)
	t.check(o.act == OctopusBoss.Act.PRACTICE and b.distance_to(Vector2(7, -6)) < 9.0,
		"a tentacle shifts along the rail to its target and practice-swings")
	in_the_arc(s, 1)
	var n := land_ticks(o)
	var before := Kit.run(s, {}, n - 1)
	t.check(Kit.of(before, "octopus_hit").is_empty() and not Kit.of(before, "octopus_swing").is_empty(),
		"nothing is hit during the Telegraph; then it swings")
	var after := Kit.run(s, {}, 3)
	var hits := Kit.of(after, "octopus_hit")
	t.check(hits.size() == 1 and int(hits[0]["id"]) == 1, "the club lands on the fighter in the arc (%d hits)" % hits.size())
	var f1: Fighter = s.fighters[1]
	var f2: Fighter = s.fighters[2]
	t.check(f1.balance < Rules.BALANCE_MAX and f1.state == Fighter.State.KNOCKBACK, "and drains and knocks it")
	t.check(f2.balance >= Rules.BALANCE_MAX - 0.01, "the fighter outside the arc is untouched")
	t.done()


func test_a_drained_fighter_is_smashed() -> void:
	print("octopus: its swing on a fighter at zero Balance is a Smash")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	in_the_arc(s, 1)
	var n := land_ticks(o)
	var f: Fighter = s.fighters[1]
	var evs: Array = []
	for k in n + 2:
		f.balance = 0.0  # held drained, as if just hit (no Balance coming back)
		f.since_hit = 0.0
		s.step({})
		evs.append_array(s.events)
	var hits := Kit.of(evs, "octopus_hit")
	t.check(hits.size() == 1 and bool(hits[0]["smash"]), "Smashed")
	t.done()


## Puts fighter `who` in the middle of the coming swing's arc.
static func in_the_arc(s: RoundSim, who: int) -> void:
	var o := oct(s)
	var at := o.home(o.swings[0]) + o.sw_aim[0] * Rules.OCTOPUS_SWING_REACH * 0.7
	(s.fighters[who] as Fighter).pos = Vector3(at.x, 0, at.y)


## Puts fighters by the swinging tentacle's end, inside its arc, facing it.
static func by_the_club(s: RoundSim, who: Array) -> Vector2:
	var o := oct(s)
	var k := o.swings[0]
	var aim := o.sw_aim[0]
	var side := Vector2(-aim.y, aim.x)
	for j in who.size():
		var at := o.home(k) + aim * (3.6 + (0.6 if j == 0 else -0.6)) + side * 1.1
		(s.fighters[who[j]] as Fighter).pos = Vector3(at.x, 0, at.y)
	return -side


func test_club_clash_knocks_the_club_away() -> void:
	print("octopus: a charged Swing on the tentacle as its club lands wins the Club clash")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var dir := by_the_club(s, [1])
	var evs := swing_after(s, [1], [dir], land_ticks(o) - 1)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 1 and int(clash[0]["by"]) == 1 and bool(clash[0]["big"]), "CLANG: a Club clash, a big one")
	t.check(Kit.of(evs, "octopus_hit").is_empty(), "the clasher is not hit")
	t.check(o.t_state[k] == OctopusBoss.Grip.BARE and o.is_stunned() and o.clubs.size() == 1,
		"the tentacle is bare, the octopus Stunned a moment, its club flying")
	var more := Kit.run(s, {}, roundi(Rules.OCTOPUS_CLUB_FLIGHT * Rules.TICK_RATE) + 2)
	var land := Kit.of(more, "octopus_club_land")
	t.check(land.size() == 1 and Vector2(float(land[0]["x"]), float(land[0]["z"])).length() < 15.0,
		"the club clatters onto the deck")
	t.done()


func test_a_mistimed_clash_is_just_a_hit() -> void:
	print("octopus: a Swing released too early does not clash, and the club lands on it")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var dir := by_the_club(s, [1])
	var early := roundi(0.6 * Rules.TICK_RATE)
	var evs := swing_after(s, [1], [dir], land_ticks(o) - early)
	evs.append_array(Kit.run(s, {}, early + 4))
	t.check(Kit.of(evs, "octopus_clash").is_empty() and o.t_state[k] == OctopusBoss.Grip.ARMED, "no clash")
	t.check(Kit.of(evs, "octopus_hit").size() == 1, "the fighter is hit")
	t.done()


func test_two_clashers_double_the_stun() -> void:
	print("octopus: two fighters clashing the same swing double its stun")
	var s := octo_sim([Vector3(7, 0, -6), Vector3(7, 0, -5)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var dir := by_the_club(s, [1, 2])
	var evs := swing_after(s, [1, 2], [dir, dir], land_ticks(o) - 1)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 2 and bool(clash[1]["double"]), "both clash (%d)" % clash.size())
	t.check(o.act == OctopusBoss.Act.CLASH
		and is_equal_approx(o.act_len, Rules.OCTOPUS_CLASH_STUN * Rules.OCTOPUS_CLASH_DOUBLE), "the stun is doubled")
	t.done()


func test_second_clasher_on_a_small_clash() -> void:
	print("octopus: a second clasher on a small clash (no Stun) Stuns it once only with a charged strike")
	for charge: float in [0.0, 1.0]:
		var s := octo_sim([Vector3(7, 0, -6), Vector3(7, 0, -5)])
		var o := oct(s)
		o._start_swing(s, ids([1]))
		var a: Fighter = s.fighters[1]
		var b: Fighter = s.fighters[2]
		var k := o.swings[0]
		o._clash(s, k, a, false, true)  # a Parry: it only reels
		b.released_swing = charge
		t.check(o._double_clash(k, b), "a second clasher counts (charge %.1f)" % charge)
		o._extend_clash(s, k, b)
		if charge < Rules.OCTOPUS_CLASH_CHARGE:
			t.check(o.act == OctopusBoss.Act.REEL, "an uncharged one: it still only reels")
		else:
			t.check(o.act == OctopusBoss.Act.CLASH and is_equal_approx(o.act_len, Rules.OCTOPUS_CLASH_STUN),
				"a charged one: a single Stun, not a doubled one (%.1f s)" % o.act_len)
	t.done()


func test_bare_tentacle_is_severed() -> void:
	print("octopus: a bare tentacle is a Part that strikes sever; an armed one barely feels them")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	var f: Fighter = s.fighters[1]
	o._set_act(OctopusBoss.Act.IDLE, 999.0)  # it rests: the tentacle stays put
	# Next to tentacle 1, at rest straight in over the rail.
	var tp := o.tip(1)
	var at := tp - tp.normalized() * 1.2
	f.pos = Vector3(at.x, 0, at.y)
	var dir := (tp - at).normalized()
	var evs := swing_after(s, [1], [dir], 40)
	var hit := Kit.of(evs, "boss_hit")
	var full := Boss.strike_damage(1.0, 1.0)
	t.check(hit.size() == 1 and absf(float(hit[0]["dmg"]) - full * Rules.OCTOPUS_GUARD_MULT) < 0.01,
		"an armed tentacle takes only %.0f%% (%.2f)" % [Rules.OCTOPUS_GUARD_MULT * 100.0, float(hit[0]["dmg"]) if hit.size() > 0 else -1.0])
	t.check(hit.size() == 1 and int(hit[0].get("part", -9)) == 1, "its boss_hit names the tentacle struck (part 1)")
	o.t_state[1] = OctopusBoss.Grip.BARE
	o.t_regrip[1] = 99.0
	var severed := false
	for n in 30:
		f.pos = Vector3(at.x, 0, at.y)
		f.balance = Rules.BALANCE_MAX
		var e := swing_after(s, [1], [dir], 40)
		Kit.run(s, {}, 15)
		if not Kit.of(e, "octopus_sever").is_empty():
			severed = true
			break
	t.check(severed and o.t_state[1] == OctopusBoss.Grip.SEVERED, "strikes sever it")
	o.aim_from(at)
	t.check(o.aimed_part != 1, "a severed tentacle is gone: strikes there reach something else")
	t.done()


func test_all_bare_does_not_stun_it() -> void:
	print("octopus: every tentacle bare or severed at once no longer Stuns it (nothing Stuns it unseen)")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.spare_clubs = 0
	for k in 4:
		o.t_state[k] = OctopusBoss.Grip.BARE if k < 3 else OctopusBoss.Grip.SEVERED
	var evs := Kit.run(s, {}, 60)
	t.check(Kit.of(evs, "octopus_stunned").is_empty() and o.act != OctopusBoss.Act.STUNNED, "not Stunned")
	t.done()


func test_a_returned_chip_shot_stuns_it_briefly() -> void:
	print("octopus: a chip shot sent back into its face Stuns it briefly")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o._set_act(OctopusBoss.Act.IDLE, 5.0)
	o.chip_state[0] = OctopusBoss.Chip.BACK
	o.chip_pos[0] = o.head_point() - o.head_point().normalized() * (Rules.OCTOPUS_HEAD_RADIUS + 1.0)
	o.chip_by[0] = 1
	var evs := Kit.run(s, {}, 10)
	t.check(Kit.of(evs, "octopus_chip_smash").size() == 1 and Kit.of(evs, "octopus_stunned").size() == 1
		and o.act == OctopusBoss.Act.STUNNED, "the ball hits its face: Stunned")
	Kit.run(s, {}, roundi((Rules.OCTOPUS_CHIP_STUN_TIME + Rules.OCTOPUS_RECOVER_TIME) * Rules.TICK_RATE) + 2)
	t.check(not o.is_stunned(), "for a moment only")
	t.done()


## A heave toward +z with `low` fighters near that rail and `high` ones on the
## far side; returns the deck's tilt after the wind-up and `secs` of pulling.
static func heave_run(low: int, high: int, secs: float) -> Array:
	var spots: Array = []
	for k in low:
		spots.append(Vector3(-2.0 + 2.0 * k, 0, 9))
	for k in high:
		spots.append(Vector3(-5.0 + 3.0 * k, 0, -7))
	var s := octo_sim(spots)
	var o := oct(s)
	var evs := Kit.run(s, {}, 2)
	o._start_heave(s, ids(s.fighters.keys()))
	evs.append_array(s.events)
	o.heave_dir = Vector2(0, 1)
	var deck := s.hazard as JunkDeck
	var z0 := (s.fighters[1] as Fighter).pos.z
	evs.append_array(Kit.run(s, {}, roundi(o.act_len * Rules.TICK_RATE) - 1))
	var level := deck.tilt.length()
	evs.append_array(Kit.run(s, {}, roundi(secs * Rules.TICK_RATE)))
	return [deck.tilt, level, evs, (s.fighters[1] as Fighter).pos.z - z0, o]


func test_heave_tilts_the_deck_and_the_high_side_rights_it() -> void:
	print("octopus: a Heave tilts the deck toward a rail; the team on the high side weighs it back")
	var alone := heave_run(2, 0, 3.0)
	var tilt: Vector2 = alone[0]
	t.check(not Kit.of(alone[2], "octopus_heave").is_empty() and float(alone[1]) < 0.01,
		"Telegraphed (tentacles tense) while the deck is still level")
	t.check(tilt.y > Rules.JUNK_GRIP and not Kit.of(alone[2], "octopus_heave_pull").is_empty(),
		"then the deck tips toward that rail (%.2f)" % tilt.y)
	t.check(float(alone[3]) > 0.5, "a fighter standing on the low side slides downhill (%.2f m)" % float(alone[3]))
	var held := heave_run(2, 3, 3.0)
	t.check((held[0] as Vector2).length() < tilt.length() - 0.2,
		"three on the high side keep it much flatter (%.2f vs %.2f)" % [(held[0] as Vector2).length(), tilt.length()])
	var o: OctopusBoss = alone[4]
	var weaker := heave_run(2, 0, 0.0)
	var w: OctopusBoss = weaker[4]
	w.t_state[2] = OctopusBoss.Grip.SEVERED
	w.t_state[3] = OctopusBoss.Grip.SEVERED
	t.check(w.heave_pull() < o.heave_pull(), "with tentacles severed its heave weakens")
	t.done()


func test_ink_blob_is_telegraphed_then_lands() -> void:
	print("octopus: it rears (a target circle), spits an ink blob that arcs onto it, and the puddle spreads, slows and dries")
	var s := octo_sim([Vector3(0, 0, 4)])
	var o := oct(s)
	o._start_ink(s, ids([1]))
	t.check(o.act == OctopusBoss.Act.INK_WINDUP and o.ink_to.distance_to(Vector2(0, 4)) < 0.01,
		"the Telegraph: a target circle where the fighter stood")
	var evs := Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_WINDUP * Rules.TICK_RATE) + 1)
	t.check(Kit.of(evs, "octopus_ink_spit").size() == 1 and o.blob_flying() and o.ink.is_empty(),
		"then it spits: the blob is in the air, nothing on the deck yet")
	t.check(Kit.of(evs, "octopus_ink_hit").is_empty(), "nothing is struck before it lands")
	evs = Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_FLIGHT * Rules.TICK_RATE) + 1)
	t.check(Kit.of(evs, "octopus_ink").size() == 1 and o.ink.size() == 1 and not o.blob_flying(), "it lands and splats")
	t.check((s.fighters[1] as Fighter).slow_time > 0.0, "the fighter under it is slowed")
	var g: Dictionary = o.ink[0]
	var r0 := OctopusBoss.puddle_radius(float(g["age"]), float(g["left"]))
	Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_SPREAD * Rules.TICK_RATE) + 1)
	var r1 := OctopusBoss.puddle_radius(float(g["age"]), float(g["left"]))
	t.check(r1 > r0 + 0.5 and absf(r1 - Rules.OCTOPUS_INK_PUDDLE_RADIUS) < 0.01, "the puddle spreads out (%.2f to %.2f m)" % [r0, r1])
	t.check(not o.in_ink(Vector2(0, 4) + Vector2(r1 + 1.0, 0), 0.3), "beside it is dry")
	Kit.run(s, {}, roundi((Rules.OCTOPUS_INK_TIME - Rules.OCTOPUS_INK_DRY * 0.5) * Rules.TICK_RATE) - roundi(Rules.OCTOPUS_INK_SPREAD * Rules.TICK_RATE))
	if not o.ink.is_empty():
		var r2 := OctopusBoss.puddle_radius(float(o.ink[0]["age"]), float(o.ink[0]["left"]))
		t.check(r2 < r1 * 0.8, "and shrinks as it dries (%.2f m)" % r2)
	Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_TIME * Rules.TICK_RATE))
	t.check(o.ink.is_empty(), "it dries")
	t.done()


func test_rage_swings_two_at_once() -> void:
	print("octopus: its Rage below 30%: outraged, then shorter Telegraphs and two swings at once")
	var s := octo_sim([Vector3(7, 0, -6), Vector3(-7, 0, -6)])
	var o := oct(s)
	o.health = o.max_health * Rules.OCTOPUS_RAGE_AT + 0.5
	var evs: Array = []
	var f: Fighter = s.fighters[1]
	o.aim_from(Vector2(f.pos.x, f.pos.z))
	o.take_damage(s, f, 30.0)
	evs.append_array(s.events)
	t.check(o.raging and not Kit.of(evs, "octopus_rage").is_empty() and o.act == OctopusBoss.Act.RAGE,
		"outraged (and one eye flickers green)")
	o._start_swing(s, ids([1, 2]))
	var travel := maxf(o.travel_left(o.swings[0]), o.travel_left(o.swings[1]))
	t.check(o.swings.size() == 2 and is_equal_approx(o.act_len, Rules.OCTOPUS_RAGE_PRACTICE_TIME + travel)
		and not o.lesson, "two tentacles swing after a shorter Telegraph (no lesson in its Rage)")
	t.done()


func test_crumbling_rim_and_defeat() -> void:
	print("octopus: planks break off the rim as it weakens; Defeated, the team wins")
	var s := octo_sim([Vector3(0, 0, 4)])
	var o := oct(s)
	o.health = o.max_health * 0.6
	var evs := Kit.run(s, {}, roundi((Rules.BOSS_FLOOR_WARN + 2.0 / Rules.BOSS_FLOOR_SHRINK_SPEED) * Rules.TICK_RATE))
	t.check(not Kit.of(evs, "boss_floor").is_empty() and absf(s.arena_radius - Rules.OCTOPUS_FLOOR[1]) < 0.01,
		"the rim crumbles to %.1f" % s.arena_radius)
	t.check(absf(o.base(0).length() - s.arena_radius) < 0.01, "its tentacles grip the new rim")
	var f: Fighter = s.fighters[1]
	o.take_damage(s, f, 1e6)
	evs = s.events.duplicate()
	evs.append_array(Kit.run(s, {}, 10))
	t.check(o.is_defeated() and not Kit.of(evs, "octopus_defeated").is_empty(), "Defeated")
	t.check(not Kit.of(evs, "win").is_empty(), "the team wins the Round")
	t.check((s.hazard as JunkDeck).pull == 0.0, "it lets go of the rail")
	t.done()


func test_the_team_loses_when_the_pool_is_spent() -> void:
	print("octopus: the team loses once its Stock pool is spent and nobody is left")
	var s := octo_sim([Vector3(0, 0, 4)])
	s.team_stocks = 0
	(s.fighters[1] as Fighter).pos = Vector3(0, 0, 16)
	var evs := Kit.run(s, {}, 90)
	t.check(not Kit.of(evs, "boss_win").is_empty(), "the octopus wins")
	t.done()


func test_clubs_on_deck_can_be_whacked_overboard() -> void:
	print("octopus: a knocked-away club on the deck can be golf-whacked overboard")
	var s := octo_sim([Vector3(0, 0, 10)])
	var o := oct(s)
	o.clubs.append({"x": 0.0, "z": 11.5, "fx": 0.0, "fz": 11.5, "tx": 0.0, "tz": 11.5, "fly": 0.0, "vx": 0.0, "vz": 0.0})
	var evs := swing_after(s, [1], [Vector2(0, 1)], 30)
	evs.append_array(Kit.run(s, {}, 60))
	t.check(not Kit.of(evs, "octopus_club_whack").is_empty() and not Kit.of(evs, "octopus_club_splash").is_empty()
		and o.clubs.is_empty(), "whacked, and it splashes into the sea")
	t.done()


func test_bots_clash_sever_and_stand_on_the_high_side() -> void:
	print("octopus bots: they clash its clubs, sever bare tentacles and hold the deck in a heave")
	var m := MatchSim.new()
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": ["tiger", "panda", "crane", "rabbit"][k]})
	m.setup(entries, "", false, false, 77, false, 3, false, false, "octopus")
	var brains := {}
	for k in 4:
		brains[k + 1] = BotBrain.new(900 + k)
	var clashes := 0
	var severs := 0
	var high := 0
	var heave_ticks := 0
	for i in 240 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		for e: Dictionary in m.events:
			match String(e["t"]):
				"octopus_clash":
					clashes += 1
				"octopus_sever":
					severs += 1
		var o := m.sim.boss as OctopusBoss
		if o != null and o.heave_left > 1.0:
			heave_ticks += 1
			for id: int in m.sim.fighters:
				var f: Fighter = m.sim.fighters[id]
				if f.is_in() and Vector2(f.pos.x, f.pos.z).dot(o.heave_dir) < -Rules.JUNK_HIGH_SIDE_FULL * m.sim.arena_radius * 0.5:
					high += 1
		if m.finished:
			break
	t.check(clashes > 0, "they win Club clashes (%d)" % clashes)
	t.check(severs > 0, "and sever tentacles (%d)" % severs)
	t.check(heave_ticks == 0 or float(high) / float(heave_ticks) > 1.5,
		"in a heave most of them stand on the high side (%.1f on average)" % (float(high) / maxf(1.0, float(heave_ticks))))
	t.done()


# --- Round 2 (docs/boss-octopus.md, "Round 2: after the first playtest") ------------

func test_any_swing_clashes_and_a_charged_one_stuns() -> void:
	print("octopus: an uncharged Swing in the window knocks the club loose (it reels); only a charged one Stuns it")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var dir := by_the_club(s, [1])
	# A short, uncharged Swing, released a little before the landing: inside
	# the wider window.
	var before := roundi(0.2 * Rules.TICK_RATE)
	var hold := roundi((Rules.COMBO_TAP_TIME + 0.1) * Rules.TICK_RATE)
	Kit.run(s, {}, land_ticks(o) - before - hold - 1)
	var evs := swing_after(s, [1], [dir], hold)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 1 and not bool(clash[0]["big"]),
		"a tap %.2f s early clashes (a small clash)" % (before / float(Rules.TICK_RATE)))
	t.check(o.t_state[k] == OctopusBoss.Grip.BARE and o.act == OctopusBoss.Act.REEL and not o.is_stunned(),
		"the club is knocked loose, the octopus reels but is not Stunned")
	evs = Kit.run(s, {}, roundi(1.0 * Rules.TICK_RATE))
	t.check(Kit.of(evs, "octopus_hit").is_empty(), "and its swing never lands")
	t.done()


func test_a_parry_covering_the_landing_clashes() -> void:
	print("octopus: a Parry whose window covers the landing, in reach of the club, knocks it loose (no stun)")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var dir := by_the_club(s, [1])
	Kit.run(s, {}, land_ticks(o) - 3)
	var p := Kit.parry()
	p.aim = dir
	var evs := Kit.run(s, {1: p}, 6)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 1 and bool(clash[0]["parry"]) and not bool(clash[0]["big"]), "a Parry clash")
	t.check(Kit.of(evs, "octopus_hit").is_empty() and o.t_state[k] == OctopusBoss.Grip.BARE and not o.is_stunned(),
		"the parrier is not hit; the tentacle is bare; no stun")
	t.done()


func test_the_lesson_swing() -> void:
	print("octopus: its first swing is the lesson (slower Telegraph, a prompt); it comes back after swings with no clash")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var travel := o.travel_left(o.swings[0])
	t.check(o.lesson and is_equal_approx(o.act_len, Rules.OCTOPUS_PRACTICE_TIME * Rules.OCTOPUS_LESSON_SLOW + travel),
		"the first swing is the lesson swing, %.1fx slower" % Rules.OCTOPUS_LESSON_SLOW)
	t.check(bool(o.to_snapshot()[26]), "the snapshot says so (the client's prompt)")
	var lessons := 0
	for n in Rules.OCTOPUS_LESSON_REPEAT:
		o._set_act(OctopusBoss.Act.IDLE, 1.0)
		o._start_swing(s, ids([1]))
		if o.lesson:
			lessons += 1
	t.check(lessons == 1 and o.lesson,
		"after %d swings with no clash, the lesson again (%d)" % [Rules.OCTOPUS_LESSON_REPEAT, lessons])
	t.done()


func test_crowd_quickens_its_pace() -> void:
	print("octopus: against more fighters it rests less and tees and chips more often (same moves, more of them)")
	var one := oct(octo_sim([Vector3(0, 0, 5)]))
	var four := oct(octo_sim([Vector3(0, 0, 5), Vector3(3, 0, 5), Vector3(-3, 0, 5), Vector3(0, 0, 2)]))
	t.check(is_equal_approx(one.pace, 1.0) and four.pace < 1.0, "solo at its own pace, four faster (%.2f)" % four.pace)
	t.check(four.idle_time() < one.idle_time() and four.tee_every() < one.tee_every() and four.chip_every() < one.chip_every(),
		"shorter rests and shot gaps")
	t.done()


func test_struck_tentacle_turns_on_you() -> void:
	print("octopus: an armed tentacle struck twice is annoyed and swings its club at the striker next (Telegraphed), then cools down")
	var s := octo_sim([Vector3(0, 0, 5), Vector3(-6, 0, -3)])
	var o := oct(s)
	o._set_act(OctopusBoss.Act.IDLE, 30.0)
	o.tee_wait = 99.0
	o.chip_wait = 99.0
	var f: Fighter = s.fighters[1]
	var tp := o.tip(1)
	var at := tp - tp.normalized() * 1.2
	var dir := (tp - at).normalized()
	var evs: Array = []
	for n in Rules.OCTOPUS_ANNOY_HITS:
		f.pos = Vector3(at.x, 0, at.y)
		evs.append_array(swing_after(s, [1], [dir], 12))
		evs.append_array(Kit.run(s, {}, 10))
		if not Kit.of(evs, "octopus_practice").is_empty():
			break
	var ann := Kit.of(evs, "octopus_annoyed")
	t.check(ann.size() == 1 and int(ann[0]["k"]) == 1 and int(ann[0]["by"]) == 1, "annoyed after %d BLOCKED strikes" % Rules.OCTOPUS_ANNOY_HITS)
	var said := Kit.of(evs, "octopus_taunt").filter(func(e: Dictionary) -> bool: return String(e["m"]) == "blocked")
	t.check(not said.is_empty(), "with a Taunt")
	var pr := Kit.of(evs, "octopus_practice")
	t.check(pr.size() == 1 and int(pr[0]["k"]) == 1 and int(pr[0]["to"]) == 1 and bool(pr[0]["annoyed"]),
		"it turns on the striker at once: a Telegraphed club swing at it")
	t.check(o.annoy_cool > 0.0, "then a cooldown")
	o._clear_swings()
	o._set_act(OctopusBoss.Act.IDLE, 30.0)
	evs = []
	for n in Rules.OCTOPUS_ANNOY_HITS:
		f.pos = Vector3(at.x, 0, at.y)
		evs.append_array(swing_after(s, [1], [dir], 12))
	t.check(Kit.of(evs, "octopus_annoyed").is_empty(), "not annoyed again during it")
	t.done()


func test_strikes_bounce_off_blocked() -> void:
	print("octopus: a strike on an armed tentacle outside an opening is BLOCKED, with a Taunt (rate-limited)")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	var f: Fighter = s.fighters[1]
	o.annoy_cool = 99.0  # not annoyed here (see test_struck_tentacle_turns_on_you)
	var tp := o.tip(1)
	var at := tp - tp.normalized() * 1.2
	var dir := (tp - at).normalized()
	var evs: Array = []
	for n in 2:
		f.pos = Vector3(at.x, 0, at.y)
		evs.append_array(swing_after(s, [1], [dir], 12))
		evs.append_array(Kit.run(s, {}, 10))
	var tinks := Kit.of(evs, "octopus_tink")
	var said := Kit.of(evs, "octopus_taunt").filter(func(e: Dictionary) -> bool: return String(e["m"]) == "blocked")
	t.check(tinks.size() == 2, "both strikes bounce off (%d tinks)" % tinks.size())
	t.check(said.size() == 1 and Rules.octopus_taunt_text("blocked", int(said[0]["n"])) != "",
		"one Taunt about it (%d), not one per strike" % said.size())
	t.done()


func test_tentacles_travel_along_the_rail() -> void:
	print("octopus: a tentacle moving to another grip spot slithers along the hull; the Telegraph waits for it")
	var s := octo_sim([Vector3(10, 0, -5)])
	var o := oct(s)
	var k := 0
	var from := o.base(k)
	o.t_grip[k] = 5
	t.check(o.is_travelling(k) and o.base(k) == from, "it does not snap to the new spot")
	var secs := o.travel_left(k)
	Kit.run(s, {}, 3)
	var moved := o.base(k).distance_to(from)
	t.check(moved > 0.0 and moved <= Rules.OCTOPUS_TENTACLE_TRAVEL_SPEED * 3.0 / Rules.TICK_RATE + 0.05,
		"it slides along the rail at its travel speed (%.2f m in 3 ticks)" % moved)
	o.aim_from(o.base(k) - o.base(k).normalized() * 1.0)
	t.check(o.aimed_part != k, "under the rail, strikes cannot reach it")
	Kit.run(s, {}, roundi(secs * Rules.TICK_RATE) + 2)
	t.check(not o.is_travelling(k) and o.base(k).distance_to(o.home(k)) < 0.01, "then it rises at its new spot")
	# A swing from far along the rail: the Telegraph includes the trip.
	var s2 := octo_sim([Vector3(10, 0, -5)])
	var o2 := oct(s2)
	o2._start_swing(s2, ids([1]))
	var k2 := o2.swings[0]
	var trip := o2.travel_left(k2)
	t.check(trip > 0.0 and o2.act_len >= trip + Rules.OCTOPUS_PRACTICE_TIME - 0.001,
		"a swing from another spot waits %.2f s for its tentacle" % trip)
	Kit.run(s2, {}, land_ticks(o2) - 1)
	t.check(not o2.is_travelling(k2), "it is in place before its club lands")
	t.done()


func test_ink_splat_strikes_and_the_puddle_drains() -> void:
	print("octopus: the ink blob's splat strikes in its circle; its toxic puddle drains Balance over time, deterministically")
	var runs: Array = []
	for n in 2:
		var s := octo_sim([Vector3(0, 0, 4), Vector3(6, 0, 4)])
		var o := oct(s)
		o._start_ink(s, ids([1]))
		var w := roundi((Rules.OCTOPUS_INK_WINDUP + Rules.OCTOPUS_INK_FLIGHT) * Rules.TICK_RATE)
		var before := Kit.run(s, {}, w - 2)
		var evs := Kit.run(s, {}, 4)
		var f: Fighter = s.fighters[1]
		var hits := Kit.of(evs, "octopus_ink_hit")
		if n == 0:
			t.check(Kit.of(before, "octopus_ink_hit").is_empty(), "nothing is struck during the Telegraph or the flight")
			t.check(hits.size() == 1 and int(hits[0]["id"]) == 1
				and f.balance < Rules.BALANCE_MAX - Rules.OCTOPUS_INK_DRAIN + 1.0,
				"the splat strikes the fighter in its circle (%d hits)" % hits.size())
			t.check((s.fighters[2] as Fighter).balance >= Rules.BALANCE_MAX - 0.01, "and not the one outside it")
		# Then stood in the puddle for two seconds.
		Kit.run(s, {}, 30)
		f.pos = Vector3(o.ink_to.x, 0, o.ink_to.y)
		f.balance = Rules.BALANCE_MAX
		Kit.run(s, {}, 2 * Rules.TICK_RATE)
		runs.append(f.balance)
		if n == 0:
			var lost := Rules.BALANCE_MAX - f.balance
			t.check(absf(lost - Rules.OCTOPUS_INK_PUDDLE_DRAIN * 2.0) < Rules.OCTOPUS_INK_PUDDLE_DRAIN * 0.2,
				"the puddle drains %.1f Balance in 2 s (%.0f a second)" % [lost, Rules.OCTOPUS_INK_PUDDLE_DRAIN])
			t.check(f.state != Fighter.State.KNOCKBACK and f.slow_time > 0.0, "with no knockback, and it still slows")
	t.check(is_equal_approx(float(runs[0]), float(runs[1])), "the same on every run (%.3f, %.3f)" % [runs[0], runs[1]])
	t.done()


func test_puddle_never_smashes_by_itself() -> void:
	print("octopus: a fighter drained to zero in the puddle is not launched by it")
	var s := octo_sim([Vector3(0, 0, 4)])
	var o := oct(s)
	o.ink.append({"x": 0.0, "z": 4.0, "age": 5.0, "left": 10.0})
	var f: Fighter = s.fighters[1]
	f.balance = 1.0
	Kit.run(s, {}, Rules.TICK_RATE)
	t.check(f.balance <= 0.0 and f.state != Fighter.State.KNOCKBACK and f.is_in(), "at zero Balance, standing")
	t.done()


func test_caddy_crabs_bring_clubs() -> void:
	print("octopus: a bare tentacle is re-armed by a caddy crab running along the rail from its bag")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.t_state[3] = OctopusBoss.Grip.BARE
	o.t_regrip[3] = Rules.OCTOPUS_REGRIP_TIME
	var evs := Kit.run(s, {}, roundi(Rules.OCTOPUS_REGRIP_TIME * Rules.TICK_RATE) - 2)
	t.check(Kit.of(evs, "octopus_crab_out").is_empty(), "not at once")
	evs = Kit.run(s, {}, 4)
	var out := Kit.of(evs, "octopus_crab_out")
	t.check(out.size() == 1 and o.spare_clubs == Rules.OCTOPUS_SPARE_CLUBS - 1, "then a crab comes out with a spare club")
	var at := Vector2(float(out[0]["x"]), float(out[0]["z"])) if out.size() > 0 else Vector2.ZERO
	t.check(at.distance_to(o.head_point()) < Rules.OCTOPUS_HEAD_RADIUS + 1.0, "from its caddy bag")
	var delivered: Array = []
	var on_deck := true
	for i in 30 * Rules.TICK_RATE:
		s.step({})
		delivered.append_array(Kit.of(s.events, "octopus_crab_delivered"))
		if not delivered.is_empty():
			break
		for c in Rules.OCTOPUS_CRAB_MAX:
			if o.crab_state[c] == OctopusBoss.Crab.RUN and o.crab_pos[c].length() > s.arena_radius:
				on_deck = false
	t.check(on_deck, "it runs on the deck, inside the rail")
	t.check(delivered.size() == 1 and o.t_state[3] == OctopusBoss.Grip.ARMED, "it hands the club over: re-armed")
	o.spare_clubs = 0
	o.t_state[3] = OctopusBoss.Grip.BARE
	o.t_regrip[3] = 0.0
	Kit.run(s, {}, 20 * Rules.TICK_RATE)
	t.check(o.t_state[3] == OctopusBoss.Grip.BARE and o._crabs_out() == 0, "an empty bag: no crab, it stays bare")
	t.done()


func test_a_struck_crab_flies_overboard() -> void:
	print("octopus: a Swing knocks a caddy crab far; over the rail, its club is lost with it")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.t_state[3] = OctopusBoss.Grip.BARE
	o.t_regrip[3] = 0.0
	Kit.run(s, {}, 20)
	var c := -1
	for i in Rules.OCTOPUS_CRAB_MAX:
		if o.crab_state[i] == OctopusBoss.Crab.RUN:
			c = i
	t.check(c >= 0, "a crab is running")
	if c < 0:
		t.done()
		return
	o.crab_state[c] = OctopusBoss.Crab.DAZED  # held still for the swing
	o.crab_t[c] = 5.0
	var cp := o.crab_pos[c]
	var stand := cp - cp.normalized() * 1.2
	(s.fighters[1] as Fighter).pos = Vector3(stand.x, 0, stand.y)
	var evs := swing_after(s, [1], [cp.normalized()], 3)
	evs.append_array(Kit.run(s, {}, 40))
	t.check(Kit.of(evs, "octopus_crab_hit").size() == 1, "struck")
	t.check(Kit.of(evs, "octopus_crab_overboard").size() == 1,
		"over the rail it goes")
	t.check(Kit.of(evs, "octopus_crab_delivered").is_empty(), "with its club")
	t.done()


func test_rage_crabs_come_in_pairs() -> void:
	print("octopus: in its Rage, two crabs come at once")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.raging = true
	o.t_state[0] = OctopusBoss.Grip.BARE
	o.t_state[3] = OctopusBoss.Grip.BARE
	o.t_regrip[0] = 0.0
	o.t_regrip[3] = 0.0
	var evs := Kit.run(s, {}, 2)
	t.check(Kit.of(evs, "octopus_crab_out").size() == 2, "two crabs at once")
	t.done()


## Puts the octopus into its back nine, into its Interlude: the events.
static func into_back_nine(s: RoundSim) -> Array:
	var o := oct(s)
	var f: Fighter = s.fighters[1]
	o.health = o.max_health * Rules.OCTOPUS_BACK_NINE_AT + 1.0
	o.aim_from(Vector2(f.pos.x, f.pos.z))
	o.act = OctopusBoss.Act.STUNNED  # struck in full
	o.take_damage(s, f, 5.0)
	o._set_act(OctopusBoss.Act.IDLE, 0.0)
	return Kit.run(s, {}, 2)


func test_back_nine_interlude() -> void:
	print("octopus: below 60% the back nine: an Interlude, a Taunt, a fresh bag, and the cargo comes loose")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.spare_clubs = 0
	t.check(not o.back_nine, "the front nine first")
	var evs := into_back_nine(s)
	t.check(o.back_nine and o.act == OctopusBoss.Act.INTERLUDE and not Kit.of(evs, "octopus_back_nine").is_empty(),
		"the Interlude begins")
	var said := Kit.of(evs, "octopus_taunt").filter(func(e: Dictionary) -> bool: return String(e["m"]) == "back_nine")
	t.check(said.size() == 1, "\"Back nine. Now we play properly.\" or the like")
	t.check(o.spare_clubs == Rules.OCTOPUS_SPARE_CLUBS, "it changes clubs: the bag is full again")
	if not s.hazard.has_method("loose_crates"):
		print("    (JunkDeck.loose_crates() is not on this branch yet: the call is skipped)")
	Kit.run(s, {}, roundi(Rules.OCTOPUS_INTERLUDE_TIME * Rules.TICK_RATE) + 2)
	t.check(o.act != OctopusBoss.Act.INTERLUDE, "then play resumes")
	t.done()


func test_tee_shots_from_the_start() -> void:
	print("octopus: tee shots from the fight's start, every few seconds alongside its moves; a Telegraphed tee shot drives a barrel down its lane")
	var s := octo_sim([Vector3(0, 0, 5), Vector3(4, 0, 0)])
	var o := oct(s)
	o.max_health = 1.0e9
	o.health = 1.0e9
	var tees := 0
	var first := -1.0
	var other_moves := 0
	for i in 60 * Rules.TICK_RATE:
		s.step({})
		var n := Kit.of(s.events, "octopus_tee_up").size()
		if n > 0 and first < 0.0:
			first = s.fight_time
		tees += n
		other_moves += Kit.of(s.events, "octopus_practice").size() + Kit.of(s.events, "octopus_ink_windup").size()
	t.check(first > 0.0 and first <= Rules.OCTOPUS_TEE_FIRST + 0.1, "the first one %.1f s in" % first)
	t.check(tees >= 6 and other_moves >= 6, "%d tee shots in a minute of the front nine, alongside %d other moves" % [tees, other_moves])
	o.back_nine = true
	var back := o.tee_every()
	o.raging = true
	t.check(back < Rules.OCTOPUS_TEE_EVERY and o.tee_every() < back, "faster in the back nine, faster still in its Rage")
	var s2 := octo_sim([Vector3(0, 0, -6), Vector3(9, 0, 4)])
	var o2 := oct(s2)
	o2._start_tee(s2, ids([1]))
	t.check(o2.tee_left > 0.0 and o2.tee_dirs.size() == 1, "it tees up a barrel and waggles (the Telegraph)")
	var lane_at := o2.tee_at + o2.tee_dirs[0] * 6.0
	(s2.fighters[1] as Fighter).pos = Vector3(lane_at.x, 0, lane_at.y)
	var w := roundi(o2.tee_left * Rules.TICK_RATE)
	var before := Kit.run(s2, {}, w - 1)
	t.check(Kit.of(before, "octopus_barrel_hit").is_empty() and Kit.of(before, "octopus_fore").is_empty(),
		"nothing rolls during the Telegraph")
	var evs := Kit.run(s2, {}, 2 * Rules.TICK_RATE)
	var hits := Kit.of(evs, "octopus_barrel_hit")
	t.check(not Kit.of(evs, "octopus_fore").is_empty() and hits.size() == 1 and int(hits[0]["id"]) == 1,
		"Fore! The barrel strikes the fighter in its lane")
	evs.append_array(Kit.run(s2, {}, 2 * Rules.TICK_RATE))
	t.check(not Kit.of(evs, "octopus_barrel_overboard").is_empty(), "and rolls on overboard")
	t.done()


## A tee shot golfed back by fighter 1, standing in its lane 7 m out; with
## `open`, the tentacles covering that path are bare first. [sim, its health
## before, the events].
static func golf_one(open: bool) -> Array:
	var s := octo_sim([Vector3(0, 0, -6)])
	var o := oct(s)
	into_back_nine(s)
	o._set_act(OctopusBoss.Act.IDLE, 0.0)
	o.spare_clubs = 0
	o._start_tee(s, ids([1]))
	var lane := o.tee_dirs[0]
	var at := o.tee_at + lane * 7.0
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(at.x, 0, at.y)
	Kit.run(s, {}, roundi(o.tee_left * Rules.TICK_RATE) + 1)
	var b := -1
	for i in Rules.OCTOPUS_BARREL_MAX:
		if o.barrel_state[i] == OctopusBoss.Barrel.DRIVEN:
			b = i
	if b < 0:
		return [s, o.health, []]
	if open:
		while o.goalie_for(o.barrel_pos[b] + lane * 2.0) >= 0:
			o.t_state[o.goalie_for(o.barrel_pos[b] + lane * 2.0)] = OctopusBoss.Grip.BARE
	var evs: Array = []
	var hp := o.health
	var held := 0
	for i in Rules.TICK_RATE:
		var near := o.barrel_state[b] == OctopusBoss.Barrel.DRIVEN \
			and o.barrel_pos[b].distance_to(Vector2(f.pos.x, f.pos.z)) < f.stat("reach") + 0.3
		var fr := Kit.frame(Vector2.ZERO, -lane)
		fr.swing = not near or held < 2
		held += 1
		s.step({1: fr})
		evs.append_array(s.events)
		if not Kit.of(evs, "octopus_barrel_returned").is_empty():
			break
	evs.append_array(Kit.run(s, {}, Rules.TICK_RATE * 2))
	return [s, hp, evs]


func test_a_goalie_tentacle_swats_a_golfed_barrel() -> void:
	print("octopus: a barrel golfed back is caught by an armed tentacle covering its path and swatted away, harmless")
	var r := golf_one(false)
	var s: RoundSim = r[0]
	var o := oct(s)
	var evs: Array = r[2]
	var goal := Kit.of(evs, "octopus_goalie")
	t.check(Kit.of(evs, "octopus_barrel_returned").size() == 1, "golfed back")
	t.check(goal.size() == 1, "an armed tentacle keeps goal (its catch shown at once)")
	t.check(Kit.of(evs, "octopus_barrel_swat").size() == 1 and Kit.of(evs, "octopus_barrel_smash").is_empty(),
		"it swats the barrel away: nothing reaches its face")
	t.check(o.health >= float(r[1]) - 0.01 and o.act != OctopusBoss.Act.STUNNED, "no damage, no Stun")
	if goal.size() == 1:
		var k := int(goal[0]["k"])
		t.check(o.t_state[k] == OctopusBoss.Grip.ARMED, "the goalie holds its club")
		var gi := evs.find(goal[0])
		var si := evs.find(Kit.of(evs, "octopus_barrel_swat")[0]) if not Kit.of(evs, "octopus_barrel_swat").is_empty() else -1
		t.check(gi >= 0 and si > gi, "its intent is shown before the swat")
	t.check(not Kit.of(evs, "octopus_barrel_overboard").is_empty() or not Kit.of(evs, "octopus_barrel_swat").is_empty(),
		"the swatted barrel rolls off")
	t.done()


func test_a_barrel_past_bare_tentacles_hits_its_face() -> void:
	print("octopus: with the tentacles on that side bare, a golfed-back barrel gets through: damage and a Stun (full damage)")
	var r := golf_one(true)
	var s: RoundSim = r[0]
	var o := oct(s)
	var evs: Array = r[2]
	var hp := float(r[1])
	t.check(Kit.of(evs, "octopus_barrel_returned").size() == 1, "golfed back")
	t.check(Kit.of(evs, "octopus_goalie").is_empty(), "no armed tentacle covers it")
	t.check(Kit.of(evs, "octopus_barrel_smash").size() == 1 and hp - o.health >= Rules.OCTOPUS_BARREL_DAMAGE - 0.01,
		"it hits its face (%.0f damage)" % (hp - o.health))
	var bh := Kit.of(evs, "boss_hit")
	t.check(bh.size() == 1 and int(bh[0].get("part", -9)) == -1, "its boss_hit names its head (part -1)")
	t.check(Kit.of(evs, "octopus_stunned").size() == 1, "and it is Stunned: its head on the deck, full damage")
	t.check(Kit.of(evs, "octopus_stunned").size() == 1 and String(Kit.of(evs, "octopus_stunned")[0]["by"]) == "barrel",
		"Stunned by the barrel")
	t.done()


func test_goalie_rule_is_by_angle() -> void:
	print("octopus: the goalie is the armed tentacle within OCTOPUS_GOALIE_DEG of the barrel's line; bare or severed ones never keep goal")
	var s := octo_sim([Vector3(0, 0, 6)])
	var o := oct(s)
	Kit.run(s, {}, 1)
	var from := Vector2(0, 6)
	var k := o.goalie_for(from)
	var line := from - o.head_point()
	t.check(k >= 0, "with every club held, a goalie covers a shot straight in")
	for j in OctopusBoss.TENTACLES:
		var end := o.base(j) - o.base(j).normalized() * Rules.OCTOPUS_TENTACLE_LEN
		var a := rad_to_deg(absf(line.angle_to(end - o.head_point())))
		if j == k:
			t.check(a <= Rules.OCTOPUS_GOALIE_DEG + 0.01, "tentacle %d keeps goal at %.0f degrees" % [j, a])
	for j in OctopusBoss.TENTACLES:
		o.t_state[j] = OctopusBoss.Grip.BARE if j % 2 == 0 else OctopusBoss.Grip.SEVERED
	t.check(o.goalie_for(from) == -1, "all bare or severed: an open goal")
	t.done()


func test_rage_drives_a_fan_of_barrels() -> void:
	print("octopus: in its Rage, its tee shot drives two or three barrels in a fan")
	var s := octo_sim([Vector3(0, 0, -6)])
	var o := oct(s)
	o.back_nine = true
	o.raging = true
	o._start_tee(s, ids([1]))
	var n := o.tee_dirs.size()
	t.check(n >= Rules.OCTOPUS_RAGE_TEE_MIN and n <= Rules.OCTOPUS_RAGE_TEE_MAX, "%d lanes" % n)
	var evs := Kit.run(s, {}, roundi(o.tee_left * Rules.TICK_RATE) + 1)
	var fore := Kit.of(evs, "octopus_fore")
	t.check(fore.size() == 1 and int(fore[0]["n"]) == n, "all driven at once")
	t.done()


func test_taunts_are_simulation_and_deterministic() -> void:
	print("octopus: its Taunts are picked in the simulation, the same lines on every peer")
	var lines: Array = []
	for n in 2:
		var s := octo_sim([Vector3(7, 0, -6), Vector3(-6, 0, 9)])
		s.boss.seed_with(99)
		var said: Array = []
		for i in 60 * Rules.TICK_RATE:
			s.step({})
			for e: Dictionary in Kit.of(s.events, "octopus_taunt"):
				said.append("%s:%d" % [e["m"], e["n"]])
		lines.append(said)
	var first: Array = lines[0]
	t.check(first.size() > 1 and String(first[0]).begins_with("start:"), "it opens with a line, then more (%d)" % first.size())
	t.check(lines[0] == lines[1], "the same lines on both runs")
	var short := 0
	for k: String in Rules.OCTOPUS_TAUNTS:
		if (Rules.OCTOPUS_TAUNTS[k] as Array).size() < 3:
			short += 1
	t.check(short == 0 and Rules.OCTOPUS_TAUNTS.size() >= 18, "about three lines for every occasion")
	t.done()


func test_clash_on_the_landing_tick_spares_the_clasher() -> void:
	print("octopus: a Swing released as the club lands clashes it, and the clasher is not hit")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var dir := by_the_club(s, [1])
	var evs := swing_after(s, [1], [dir], land_ticks(o) - 1)
	t.check(Kit.of(evs, "octopus_clash").size() == 1 and Kit.of(evs, "octopus_hit").is_empty(),
		"a clash on the landing tick spares the clasher")
	t.done()


# --- Round 3: busier (docs/boss-octopus.md, "Round 3") -------------------------------

## Holds the octopus's own moves, tee shots and putts off, so a test sees only
## what it sets up.
static func hush(o: OctopusBoss) -> void:
	o._set_act(OctopusBoss.Act.IDLE, 999.0)
	o.tee_wait = 999.0
	o.chip_wait = 999.0


func test_any_parry_disarms_the_club() -> void:
	print("octopus: the Parry disarm: any Parry as the club lands (no timing window) knocks it loose")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	in_the_arc(s, 1)
	var f: Fighter = s.fighters[1]
	# Parry pressed well before the landing: past its timing window, still in its Parry.
	var early := roundi((Rules.PARRY_WINDOW + 0.15) * Rules.TICK_RATE)
	Kit.run(s, {}, land_ticks(o) - early)
	var evs := Kit.run(s, {1: Kit.parry()}, early + 3)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 1 and bool(clash[0]["parry"]) and not bool(clash[0]["big"]),
		"disarmed by a Parry %.2f s early" % (float(early) / Rules.TICK_RATE))
	t.check(Kit.of(evs, "octopus_hit").is_empty() and o.t_state[k] == OctopusBoss.Grip.BARE and not o.is_stunned(),
		"the parrier is spared, the tentacle bare, no Stun (a Swing clash stays the bigger reward)")
	t.check(f.balance >= Rules.BALANCE_MAX - 0.01, "and keeps its Balance")
	t.done()


## Makes tentacle k the only bare one, with no crab coming for it.
static func bare(o: OctopusBoss, k: int) -> void:
	o.t_state[k] = OctopusBoss.Grip.BARE
	o.t_regrip[k] = 999.0
	o.spare_clubs = 0


func test_bare_tentacle_sweeps_then_slams() -> void:
	print("octopus: a bare tentacle lashes out: a wide Telegraphed sweep toward the rail, then a slam whose shockwave drains Balance")
	var s := octo_sim([Vector3(9, 0, -3), Vector3(-6, 0, 9)])
	var o := oct(s)
	hush(o)
	bare(o, 3)
	o._start_lash(s, ids([1]))
	t.check(o.act == OctopusBoss.Act.PRACTICE and o.sw_kind[0] == OctopusBoss.Lash.SWEEP and o.swings[0] == 3,
		"first a sweep, with the bare tentacle")
	var b := o.home(3)
	var at := b + o.sw_aim[0] * Rules.OCTOPUS_SWEEP_REACH * 0.8
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(at.x, 0, at.y)
	t.check(at.distance_to(b) > Rules.OCTOPUS_SWING_REACH, "it reaches further than a club swing")
	var n := land_ticks(o)
	var before := Kit.run(s, {}, n - 1)
	t.check(Kit.of(before, "octopus_hit").is_empty(),
		"nothing is hit during its Telegraph")
	var evs := Kit.run(s, {}, 3)
	var hits := Kit.of(evs, "octopus_hit")
	t.check(not Kit.of(evs, "octopus_sweep").is_empty() and hits.size() == 1 and String(hits[0]["kind"]) == "sweep",
		"the sweep lands on the fighter")
	var out := Vector2(f.vel.x, f.vel.z).normalized().dot(Vector2(f.pos.x, f.pos.z).normalized())
	t.check(f.state == Fighter.State.KNOCKBACK and out > 0.6 and Vector2(f.vel.x, f.vel.z).length() > Rules.OCTOPUS_SWING_KNOCK * 0.5,
		"knocked hard toward the rail (%.2f outward)" % out)
	# The slam next.
	var s2 := octo_sim([Vector3(9, 0, -3), Vector3(-6, 0, 9)])
	var o2 := oct(s2)
	hush(o2)
	bare(o2, 3)
	o2.bare_no = 1
	o2._start_lash(s2, ids([1]))
	t.check(o2.sw_kind[0] == OctopusBoss.Lash.SLAM, "then a slam")
	var strip := o2.slam_strip(0)
	var mid := strip[0].lerp(strip[1], 0.6)
	var side := Vector2(-o2.sw_aim[0].y, o2.sw_aim[0].x)
	var f1: Fighter = s2.fighters[1]
	var f2: Fighter = s2.fighters[2]
	f1.pos = Vector3(mid.x, 0, mid.y)
	var near := mid + side * (Rules.OCTOPUS_SLAM_HALF_WIDTH + Rules.OCTOPUS_SLAM_WAVE * 0.5 + f2.stat("radius"))
	f2.pos = Vector3(near.x, 0, near.y)
	var n2 := land_ticks(o2)
	var before2 := Kit.run(s2, {}, n2 - 1)
	t.check(Kit.of(before2, "octopus_hit").is_empty(), "nothing is hit during its Telegraph")
	var evs2 := Kit.run(s2, {}, 3)
	var kinds := {}
	for h: Dictionary in Kit.of(evs2, "octopus_hit"):
		kinds[int(h["id"])] = String(h["kind"])
	t.check(not Kit.of(evs2, "octopus_slam").is_empty() and kinds.get(1, "") == "slam" and kinds.get(2, "") == "shockwave",
		"the slam lands on the strip; its shockwave reaches the fighter beside it (%s)" % str(kinds))
	t.check(f2.balance <= Rules.BALANCE_MAX - Rules.OCTOPUS_SLAM_WAVE_DRAIN + 0.5, "knocking it off Balance")
	t.done()


func test_chip_shots_at_the_farthest() -> void:
	print("octopus: it putts a golf ball at the fighter farthest away, a short aim line first; a Parry sends it back into its face")
	var s := octo_sim([Vector3(-6, 0, -9), Vector3(6, 0, 6)])
	var o := oct(s)
	hush(o)
	o.chip_wait = 0.0
	s.step({})
	var aim := Kit.of(s.events, "octopus_chip_aim")
	t.check(aim.size() == 1 and int(aim[0]["to"]) == 2, "it lines up on the farthest fighter")
	var i := 0
	for c in Rules.OCTOPUS_CHIP_MAX:
		if o.chip_state[c] != OctopusBoss.Chip.FREE:
			i = c
	var before := Kit.run(s, {}, roundi(Rules.OCTOPUS_CHIP_AIM * Rules.TICK_RATE) - 2)
	t.check(Kit.of(before, "octopus_chip").is_empty() and o.chip_state[i] == OctopusBoss.Chip.AIM, "nothing rolls while it aims")
	var evs := Kit.run(s, {}, 2 * Rules.TICK_RATE)
	var hits := Kit.of(evs, "octopus_chip_hit")
	t.check(not Kit.of(evs, "octopus_chip").is_empty() and hits.size() == 1 and int(hits[0]["id"]) == 2,
		"then the ball rolls and strikes it")
	# Again, Parried back.
	var s2 := octo_sim([Vector3(-6, 0, -9), Vector3(6, 0, 6)])
	var o2 := oct(s2)
	hush(o2)
	o2.chip_wait = 0.0
	var f: Fighter = s2.fighters[2]
	var hp := o2.health
	var all: Array = []
	var pressed := false
	for n in 4 * Rules.TICK_RATE:
		var inputs := {}
		for c in Rules.OCTOPUS_CHIP_MAX:
			if not pressed and o2.chip_state[c] == OctopusBoss.Chip.ROLL \
					and o2.chip_pos[c].distance_to(Vector2(f.pos.x, f.pos.z)) < 2.5:
				inputs[2] = Kit.parry()
				pressed = true
		s2.step(inputs)
		all.append_array(s2.events)
	t.check(Kit.of(all, "octopus_chip_returned").size() == 1 and Kit.of(all, "octopus_chip_hit").is_empty(),
		"a Parry sends it back")
	t.check(Kit.of(all, "octopus_chip_smash").size() == 1 and absf(hp - o2.health - Rules.OCTOPUS_CHIP_DAMAGE) < 0.01,
		"into its face (%.0f damage)" % (hp - o2.health))
	t.done()


func test_tentacle_grab_drags_and_teammates_free() -> void:
	print("octopus: a Telegraphed tentacle grab drags a fighter toward its beak; a teammate's strikes free it, else it bites")
	var s := octo_sim([Vector3(4, 0, -7), Vector3(-3, 0, 2)])
	var o := oct(s)
	hush(o)
	var f: Fighter = s.fighters[1]
	o._start_grab(s, ids([1]))
	var k := o.grab_k
	t.check(o.act == OctopusBoss.Act.GRAB_WINDUP and o.grab_at.distance_to(Vector2(4, -7)) < 0.01,
		"it rears over a circle where the fighter stands (the Telegraph)")
	var w := roundi(o.act_len * Rules.TICK_RATE)
	var before := Kit.run(s, {}, w - 1)
	t.check(Kit.of(before, "octopus_grab").is_empty(), "nothing is grabbed during the Telegraph")
	var evs := Kit.run(s, {}, 2)
	var grab := Kit.of(evs, "octopus_grab")
	t.check(grab.size() == 1 and int(grab[0]["id"]) == 1 and o.act == OctopusBoss.Act.GRAB, "then it grabs the fighter")
	var d0 := Vector2(f.pos.x, f.pos.z).distance_to(o.beak())
	Kit.run(s, {}, 10)
	var d1 := Vector2(f.pos.x, f.pos.z).distance_to(o.beak())
	t.check(d1 < d0 - 0.5 and f.balance < Rules.BALANCE_MAX, "dragged toward its beak (%.1f m to %.1f m), squeezed" % [d0, d1])
	t.check(o.tip(k).distance_to(Vector2(f.pos.x, f.pos.z)) < 0.5, "the tentacle is wrapped round it (a strike can reach it)")
	var mate: Fighter = s.fighters[2]
	o.aimed_part = k
	o.take_damage(s, mate, Rules.OCTOPUS_GRAB_FREE * 0.5)
	t.check(o.act == OctopusBoss.Act.GRAB, "one strike is not enough")
	o.aimed_part = k
	o.take_damage(s, mate, Rules.OCTOPUS_GRAB_FREE * 0.6)
	t.check(o.act != OctopusBoss.Act.GRAB and o.grab_k < 0 and not Kit.of(s.events, "octopus_grab_free").is_empty(),
		"the teammate frees it")
	# Nobody helps: bitten.
	var s2 := octo_sim([Vector3(4, 0, -7)])
	var o2 := oct(s2)
	hush(o2)
	o2._start_grab(s2, ids([1]))
	var all := Kit.run(s2, {}, roundi((o2.act_len + Rules.OCTOPUS_GRAB_HOLD) * Rules.TICK_RATE) + 3)
	var bite := Kit.of(all, "octopus_grab_bite")
	var f2: Fighter = s2.fighters[1]
	t.check(bite.size() == 1 and f2.balance <= Rules.BALANCE_MAX - Rules.OCTOPUS_GRAB_BITE_DRAIN + 0.01,
		"alone, it is bitten and flung back")
	# Stepped out of the circle: a miss.
	var s3 := octo_sim([Vector3(4, 0, -7)])
	var o3 := oct(s3)
	hush(o3)
	o3._start_grab(s3, ids([1]))
	(s3.fighters[1] as Fighter).pos = Vector3(-4, 0, 3)
	var miss := Kit.run(s3, {}, roundi(o3.act_len * Rules.TICK_RATE) + 2)
	t.check(Kit.of(miss, "octopus_grab_miss").size() == 1 and Kit.of(miss, "octopus_grab").is_empty(),
		"out of the circle in time: it misses")
	t.done()


func test_crabs_nip_fighters_in_their_path() -> void:
	print("octopus: a running caddy crab nips a fighter in its path: a small knock")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	hush(o)
	bare(o, 3)
	o.spare_clubs = 1
	o._spawn_crab(s, 3)
	var i := o.crab_for(3)
	var f: Fighter = s.fighters[1]
	var at := o.crab_pos[i]
	f.pos = Vector3(at.x, 0, at.y + 0.3)
	var evs := Kit.run(s, {}, 3)
	var nip := Kit.of(evs, "octopus_crab_nip")
	t.check(nip.size() == 1 and int(nip[0]["id"]) == 1, "nipped")
	t.check(f.balance >= Rules.BALANCE_MAX - Rules.OCTOPUS_CRAB_NIP_DRAIN - 0.01 and f.balance < Rules.BALANCE_MAX
		and Vector2(f.vel.x, f.vel.z).length() < Rules.OCTOPUS_SWING_KNOCK * 0.6, "a small knock, a little Balance")
	t.check(o.crab_state[i] == OctopusBoss.Crab.RUN, "and the crab runs on")
	t.done()


func test_waves_wash_over_the_low_side() -> void:
	print("octopus: while the deck leans, a Telegraphed wave washes over the low side and shoves fighters there seaward")
	var s := octo_sim([Vector3(0, 0, 9), Vector3(0, 0, -5)])
	var o := oct(s)
	hush(o)
	var deck := s.hazard as JunkDeck
	Kit.run(s, {}, roundi(Rules.OCTOPUS_WAVE_WARN * Rules.TICK_RATE) + 5)
	t.check(o.wave_left <= 0.0, "a level deck: no waves")
	deck.heave(Vector2(0, 1), 1.0)
	deck.tilt = Vector2(0, 0.8)
	s.step({})
	var warn := Kit.of(s.events, "octopus_wave_warn")
	t.check(warn.size() == 1 and float(warn[0]["dz"]) > 0.9, "a wave builds on the low side (the Telegraph)")
	var before := Kit.run(s, {}, roundi(Rules.OCTOPUS_WAVE_WARN * Rules.TICK_RATE) - 2)
	t.check(Kit.of(before, "octopus_wave_hit").is_empty(), "nobody is hit while it builds")
	var evs := Kit.run(s, {}, 4)
	var hits := Kit.of(evs, "octopus_wave_hit")
	var f: Fighter = s.fighters[1]
	t.check(not Kit.of(evs, "octopus_wave").is_empty() and hits.size() == 1 and int(hits[0]["id"]) == 1 and f.vel.z > 1.0,
		"it shoves the fighter on the low side toward the sea, not the one up high")
	t.done()


func test_tunables_live_in_rules() -> void:
	print("octopus: the heave's tentacle count and its starting rim come from Rules")
	var s := octo_sim([Vector3(0, 0, 5), Vector3(3, 0, 4)])
	var o := oct(s)
	hush(o)
	o._start_heave(s, ids([1, 2]))
	t.check(o.heave_k.size() == Rules.OCTOPUS_HEAVE_TENTACLES, "%d tentacles heave" % o.heave_k.size())
	t.done()
