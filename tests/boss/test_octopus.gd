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
	var b := o.base(k)
	t.check(o.act == OctopusBoss.Act.PRACTICE and b.distance_to(Vector2(7, -6)) < 9.0,
		"a tentacle shifts along the rail to its target and practice-swings")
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


## Puts fighters by the swinging tentacle's end, inside its arc, facing it.
static func by_the_club(s: RoundSim, who: Array) -> Vector2:
	var o := oct(s)
	var k := o.swings[0]
	var tp := o.tip(k)
	var aim := o.sw_aim[0]
	var side := Vector2(-aim.y, aim.x)
	for j in who.size():
		var at := tp + aim * 1.0 + side * (0.8 if j == 0 else -0.8)
		(s.fighters[who[j]] as Fighter).pos = Vector3(at.x, 0, at.y)
	return -aim


func test_club_clash_knocks_the_club_away() -> void:
	print("octopus: a charged Swing on the tentacle as its club lands wins the Club clash")
	var s := octo_sim([Vector3(7, 0, -6)])
	var o := oct(s)
	o._start_swing(s, ids([1]))
	var k := o.swings[0]
	var dir := by_the_club(s, [1])
	var evs := swing_after(s, [1], [dir], land_ticks(o) - 1)
	var clash := Kit.of(evs, "octopus_clash")
	t.check(clash.size() == 1 and int(clash[0]["by"]) == 1, "CLANG: a Club clash")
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
	var evs := swing_after(s, [1], [dir], land_ticks(o) - 18)
	evs.append_array(Kit.run(s, {}, 22))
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


func test_bare_tentacle_is_severed() -> void:
	print("octopus: a bare tentacle is a Part that strikes sever; an armed one barely feels them")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	var f: Fighter = s.fighters[1]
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
	o.t_state[1] = OctopusBoss.Grip.BARE
	o.t_regrip[1] = 99.0
	var severed := false
	for n in 12:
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


func test_all_bare_stuns_it() -> void:
	print("octopus: every tentacle bare or severed at once: Stunned, its head on the deck, full damage")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	var h0 := o.head_point()
	o.spare_clubs = 0
	for k in 4:
		o.t_state[k] = OctopusBoss.Grip.BARE if k < 3 else OctopusBoss.Grip.SEVERED
	var evs := Kit.run(s, {}, 30)
	t.check(not Kit.of(evs, "octopus_stunned").is_empty() and o.act == OctopusBoss.Act.STUNNED, "Stunned")
	var h := o.head_point()
	t.check(h.length() < h0.length() - Rules.OCTOPUS_HEAD_FLOP + 0.1, "its head flops onto the deck")
	var f: Fighter = s.fighters[1]
	var at := h - h.normalized() * (Rules.OCTOPUS_HEAD_RADIUS + 1.0)
	f.pos = Vector3(at.x, 0, at.y)
	var hit := Kit.of(swing_after(s, [1], [(h - at).normalized()], 40), "boss_hit")
	t.check(hit.size() == 1 and bool(hit[0]["stun"]) and absf(float(hit[0]["dmg"]) - Boss.strike_damage(1.0, 1.0)) < 0.01,
		"a strike on its head does full damage")
	Kit.run(s, {}, roundi((Rules.OCTOPUS_STUN_TIME + Rules.OCTOPUS_RECOVER_TIME) * Rules.TICK_RATE))
	t.check(not o.is_stunned() and o.stun_cool > 0.0, "it lifts its head, and is not Stunned again at once")
	t.done()


func test_regrip_from_the_caddy_bag() -> void:
	print("octopus: a bare tentacle re-grips a spare club, until the bag is empty")
	var s := octo_sim([Vector3(0, 0, 5)])
	var o := oct(s)
	o.t_state[0] = OctopusBoss.Grip.BARE
	o.t_regrip[0] = 0.5
	var evs := Kit.run(s, {}, 20)
	t.check(Kit.of(evs, "octopus_regrip").size() == 1 and o.t_state[0] == OctopusBoss.Grip.ARMED
		and o.spare_clubs == Rules.OCTOPUS_SPARE_CLUBS - 1, "it re-grips and the bag has one fewer")
	o.spare_clubs = 0
	o.t_state[0] = OctopusBoss.Grip.BARE
	o.t_regrip[0] = 0.1
	Kit.run(s, {}, 20)
	t.check(o.t_state[0] == OctopusBoss.Grip.BARE, "an empty bag: it stays bare")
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


func test_ink_fairway_slows() -> void:
	print("octopus: its Ink fairway (the rough) slows whoever stands in it")
	var s := octo_sim([Vector3(0, 0, 4)])
	var o := oct(s)
	o._start_ink(s, ids([1]))
	var evs := Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_WINDUP * Rules.TICK_RATE) + 2)
	t.check(not Kit.of(evs, "octopus_ink").is_empty() and o.ink.size() == 1, "it squirts a lane of ink")
	t.check((s.fighters[1] as Fighter).slow_time > 0.0, "the fighter in it is slowed")
	t.check(not o.in_ink(Vector2(8, 4), 0.3), "beside it is dry")
	Kit.run(s, {}, roundi(Rules.OCTOPUS_INK_TIME * Rules.TICK_RATE) + 2)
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
	t.check(o.swings.size() == 2 and is_equal_approx(o.act_len, Rules.OCTOPUS_RAGE_PRACTICE_TIME),
		"two tentacles swing after a shorter Telegraph")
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
