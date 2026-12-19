extends RefCounted
## The Marionette Nian (docs/boss-nian.md), on the Shadow Puppet Stage
## (PuppetStage, a stub until arena-puppet_stage). Run by tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## A Boss Rush Round against the Nian, already fighting: fighter k + 1 at
## spots[k] (pandas unless animals says).
static func nian_sim(spots: Array, animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	var s := RoundSim.new()
	s.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "nian")
	s.boss.seed_with(2468)
	(s.hazard as PuppetStage).seed_with(1357)
	(s.hazard as PuppetStage).next_at = 1.0e9  # no firecrackers unless a test lays one
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.phase = RoundSim.Phase.FIGHT
	return s


static func nian(s: RoundSim) -> NianBoss:
	return s.boss as NianBoss


static func v3(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)


## The tick each of `types` first shows up in evs, run tick by tick: -1 if never.
static func first_ticks(s: RoundSim, types: Array, n: int) -> Dictionary:
	var at := {}
	for type: String in types:
		at[type] = -1
	for k in n:
		s.step({})
		for ev: Dictionary in s.events:
			var ty := String(ev["t"])
			if at.has(ty) and int(at[ty]) < 0:
				at[ty] = k
	return at


## Fighter 1 swings once (held `hold` ticks) facing dir; the events.
static func swing(s: RoundSim, dir: Vector2, hold: int) -> Array:
	var out: Array = []
	for k in hold + 1:
		var f := Kit.frame(Vector2.ZERO, dir)
		f.swing = k < hold
		s.step({1: f})
		out.append_array(s.events)
	return out


func test_nian_rush_starts_from_the_room() -> void:
	print("nian: the Room's Boss picker takes the team to the Marionette Nian on the Shadow Puppet Stage")
	var room := Room.new("NIAN")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	room.set_boss("nian")
	t.check(room.start_match().is_empty(), "Boss Rush starts against it")
	var m := room.session.match_sim
	var s := m.sim
	t.check(m.boss_id == "nian" and s.boss is NianBoss, "the Match fights the Nian")
	t.check(s.hazard is PuppetStage and is_equal_approx(s.arena_radius, 16.0),
		"on the Shadow Puppet Stage (radius %.1f)" % s.arena_radius)
	var snap := m.snapshot(1)
	t.check((snap["boss"] as Array).size() >= 30, "the snapshot carries the Nian (%d)" % (snap["boss"] as Array).size())
	var n := nian(s)
	t.check(n.strings_left() == 5 and n.string_hp.size() == Rules.NIAN_STRINGS.size(), "five strings, all on")
	var at := Rules.BOSS_ORDER.find("nian")
	t.check(at > Rules.BOSS_ORDER.find("octopus") and at < Rules.BOSS_ORDER.find("ai"),
		"on the ladder after the octopus and before the Giant AI")
	t.done()


func test_each_move_shows_its_shadow_before_it_strikes() -> void:
	print("nian: every move's shadow Telegraph comes first, the pose a beat later, then the hit")
	var cases := [
		[NianBoss.Move.SWIPE, NianBoss.FL, "nian_swipe", Vector3(1.5, 0, 0.5)],
		[NianBoss.Move.STOMP, NianBoss.HL, "nian_stomp", Vector3(1.5, 0, -11.0)],
		[NianBoss.Move.HORN, NianBoss.HEAD, "nian_horn_charge", Vector3(0, 0, 4.0)],
		[NianBoss.Move.DANCE, -1, "nian_dance", Vector3(3.0, 0, -5.0)],
	]
	for c: Array in cases:
		var s := nian_sim([c[3]])
		var n := nian(s)
		var f: Fighter = s.fighters[1]
		n.target = 1
		n._start(s, int(c[0]), int(c[1]), Kit.flat(f))
		var tell := n.shadow_ticks
		var pose := n.shadow_pose
		var at := first_ticks(s, ["nian_pose", String(c[2]), "nian_hit"], 120)
		var strike_tick := int(at[String(c[2])])
		t.check(pose != "" and tell > 0, "%s: its shadow strikes the pose first (%d ticks ahead)" % [pose, tell])
		t.check(int(at["nian_pose"]) > 0 and int(at["nian_pose"]) < strike_tick,
			"%s: the puppet snaps into it (tick %d) before it strikes (tick %d)" % [pose, int(at["nian_pose"]), strike_tick])
		t.check(absi(strike_tick + 1 - tell) <= 1, "%s: it strikes when its shadow said (%d vs %d)" % [pose, strike_tick + 1, tell])
		t.check(int(at["nian_hit"]) >= strike_tick, "%s: the fighter is hit (tick %d), never before" % [pose, int(at["nian_hit"])])
	t.done()


func test_a_dodge_or_distance_beats_the_dance() -> void:
	print("nian: backing off out of the dance's reach keeps a fighter safe")
	var s := nian_sim([Vector3(0, 0, Rules.NIAN_START.y + Rules.NIAN_DANCE_REACH + 2.5)])
	var n := nian(s)
	n.target = 1
	n._start(s, NianBoss.Move.DANCE, -1, Kit.flat(s.fighters[1] as Fighter))
	var evs := Kit.run(s, {}, roundi((n.act_len + Rules.NIAN_POSE_TIME + Rules.NIAN_DANCE_TIME) * Rules.TICK_RATE) + 5)
	t.check(not Kit.of(evs, "nian_dance").is_empty() and Kit.of(evs, "nian_hit").is_empty(), "it danced, nobody hit")
	t.done()


func test_a_burst_near_it_makes_it_flinch() -> void:
	print("nian: a firecracker burst near it is its opening; strikes then do full damage")
	var s := nian_sim([Vector3(0, 0, 3)])
	var n := nian(s)
	var f: Fighter = s.fighters[1]
	n.aim_from(Vector2(0, 3))
	var guarded := n.damage_mult()
	n.notice_burst(v3(n.centre + Vector2(Rules.NIAN_FLINCH_RADIUS + Rules.NIAN_HALF_WIDTH + 2.0, 0)))
	n.act_len = 99.0
	s.step({})
	t.check(n.act != NianBoss.Act.FLINCH, "a burst far off does nothing")
	n.target = 1
	n._start(s, NianBoss.Move.SWIPE, NianBoss.FL, Kit.flat(f))
	n.notice_burst(v3(n.centre + Vector2(Rules.NIAN_HALF_WIDTH + 1.0, 0)))
	s.step({})
	t.check(n.act == NianBoss.Act.FLINCH and n.is_stunned() and not Kit.of(s.events, "nian_flinch").is_empty(),
		"a burst beside it: it flinches, dropping its swipe")
	t.check(n.move == NianBoss.Move.NONE and n.shadow_pose == "", "its move is gone")
	t.check(is_equal_approx(n.damage_mult(), Rules.NIAN_FLINCH_DAMAGE_MULT) and guarded < n.damage_mult(),
		"full damage while it flinches (%.2f, %.2f otherwise)" % [n.damage_mult(), guarded])
	Kit.run(s, {}, roundi(Rules.NIAN_FLINCH_TIME * Rules.TICK_RATE) + 2)
	t.check(n.act != NianBoss.Act.FLINCH and n.flinch_cool > 0.0, "it recovers, and cannot flinch again at once")
	n.notice_burst(v3(n.centre))
	s.step({})
	t.check(n.act != NianBoss.Act.FLINCH, "a burst right after does nothing")
	t.done()


func test_a_golfed_firecracker_bursts_on_it() -> void:
	print("nian: a charged Swing golfs a firecracker into it; it bursts there and the Nian flinches")
	var c := Rules.NIAN_START
	var s := nian_sim([Vector3(c.x, 0, c.y + 9.0)])
	var n := nian(s)
	n.act_len = 99.0  # it dangles
	var stage := s.hazard as PuppetStage
	var b := Firecracker.new()
	b.id = Rules.PUPPET_FC_ID_BASE
	b.pos = Vector3(c.x, 0, c.y + 8.0)
	stage.bundles.append(b)
	var f: Fighter = s.fighters[1]
	var evs := swing(s, Vector2(0, -1), int(f.stat("charge_time") * Rules.TICK_RATE * 0.8))
	evs.append_array(Kit.run(s, {}, 40))
	t.check(not Kit.of(evs, "firecracker_hit").is_empty(), "golfed")
	var burst := Kit.of(evs, "firecracker_burst")
	t.check(not burst.is_empty() and n.body_distance(Vector2(float(burst[0]["x"]), float(burst[0]["z"]))) < 1.5,
		"it bursts on the Nian")
	t.check(not Kit.of(evs, "nian_flinch").is_empty(), "and the Nian flinches")
	t.check(n.health == n.max_health, "the burst itself does not hurt it")
	t.done()


func test_strings_are_parts_and_a_cut_kills_that_limbs_attack() -> void:
	print("nian: a strike at a limb hurts its string in full; cut, that limb's attack is gone for good")
	var s := nian_sim([Vector3(0, 0, 3)])
	var n := nian(s)
	var f: Fighter = s.fighters[1]
	var leg := n.limb_point(NianBoss.FL)
	var out := (leg - n.centre).normalized()
	n.aim_from(leg + out * 1.5)
	t.check(n.aimed_part == NianBoss.FL, "a strike beside its front left leg reaches that string")
	var h := n.health
	var dealt := n.take_damage(s, f, 20.0)
	t.check(is_equal_approx(n.string_hp[NianBoss.FL], n.string_max - 20.0), "the string takes it in full")
	t.check(dealt < 20.0 and n.health > h - 20.0, "its body only a scratch (%.1f)" % dealt)
	n.target = 1
	n._start(s, NianBoss.Move.SWIPE, NianBoss.FL, Kit.flat(f))
	n.aim_from(leg + out * 1.5)
	n.take_damage(s, f, n.string_max)
	t.check(not n.string_on(NianBoss.FL) and not Kit.of(s.events, "nian_string_cut").is_empty(), "cut")
	t.check(n.act == NianBoss.Act.IDLE and n.move == NianBoss.Move.NONE, "the swipe it was making drops")
	t.check(n.health < h - n.max_health * Rules.NIAN_CUT_HEALTH * 0.99, "the cut jolts some health off it too")
	n.aim_from(leg + out * 1.5)
	t.check(n.aimed_part == -1, "a cut string cannot be struck again")
	# From now on it never swipes with that leg.
	var swipes_fl := 0
	var swipes := 0
	for spot: Vector3 in [Vector3(3, 0, -2), Vector3(-3, 0, -2), Vector3(4, 0, -4), Vector3(-4, 0, -4)]:
		for k in 6:
			f.pos = spot
			n.facing = Vector2(0, 1)
			n.centre = Rules.NIAN_START
			n._rest()
			n.act_len = 0.0
			s.step({})
			if n.move == NianBoss.Move.SWIPE:
				swipes += 1
				if n.limb == NianBoss.FL:
					swipes_fl += 1
	t.check(swipes > 0 and swipes_fl == 0, "it swipes (%d) but never with the limp leg" % swipes)
	t.done()


func test_all_five_strings_cut_is_its_defeat() -> void:
	print("nian: all five strings cut, it collapses, Defeated whatever its health; then the green eye")
	var s := nian_sim([Vector3(0, 0, 3)])
	var n := nian(s)
	var f: Fighter = s.fighters[1]
	n.max_health = 1.0e7
	n.health = 1.0e7
	var evs: Array = []
	for k in NianBoss.STRINGS:
		var at := n.limb_point(k)
		n.aim_from(at + (at - n.centre).normalized() * 1.2)
		t.check(n.aimed_part == k, "string %s within reach" % Rules.NIAN_STRINGS[k])
		n.take_damage(s, f, n.string_max + 1.0)
	evs = s.events.duplicate()  # no step between: they all wait in this tick's events
	t.check(Kit.of(evs, "nian_string_cut").size() == 5, "five cuts")
	t.check(n.is_defeated() and n.health > 0.0, "Defeated with health to spare")
	t.check(not Kit.of(evs, "nian_collapse").is_empty() and not Kit.of(evs, "boss_defeated").is_empty(), "it collapses")
	var at := first_ticks(s, ["nian_eye", "win"], roundi((Rules.NIAN_COLLAPSE_TIME + Rules.NIAN_EYE_TIME) * Rules.TICK_RATE) + 10)
	t.check(absi(int(at["nian_eye"]) + 1 - roundi(Rules.NIAN_COLLAPSE_TIME * Rules.TICK_RATE)) <= 1,
		"the green eye opens after its collapse (tick %d)" % int(at["nian_eye"]))
	t.check(n.eye_line >= 0 and n.eye_line < Rules.NIAN_EYE_LINES.size(), "and types a line of LAO-9000's")
	t.check(int(at["win"]) > int(at["nian_eye"]), "the team wins once the eye has had its say")
	t.done()


func test_health_runs_out_too() -> void:
	print("nian: health worn down in its flinches defeats it as well")
	var s := nian_sim([Vector3(0, 0, 3)])
	var n := nian(s)
	n.notice_burst(v3(n.centre))
	s.step({})
	t.check(n.is_stunned(), "it flinches")
	n.aim_from(n.centre - n.facing * 4.0)  # its rump: no string there
	t.check(n.aimed_part == -1, "a strike at its rump reaches no string")
	n.take_damage(s, s.fighters[1] as Fighter, n.max_health + 1.0)
	t.check(n.is_defeated() and n.strings_left() == 5, "Defeated with its strings on")
	t.done()


func test_rage_from_health_or_strings() -> void:
	print("nian: its Rage, below 30% or with two strings left: shorter shadows, Cable lashes, faster firecrackers")
	for by_strings: bool in [false, true]:
		var s := nian_sim([Vector3(0, 0, 5)])
		var n := nian(s)
		var f: Fighter = s.fighters[1]
		var calm := n.shadow_time()
		if by_strings:
			for k in 3:
				n.string_hp[k] = 1.0
				var at := n.limb_point(k)
				n.aim_from(at + (at - n.centre).normalized() * 1.2)
				n.take_damage(s, f, 5.0)
		else:
			n.health = n.max_health * Rules.NIAN_RAGE_AT + 1.0
			n.aim_from(n.centre - n.facing * 4.0)
			n.take_damage(s, f, 20.0)
		t.check(n.raging and n.shadow_time() < calm, "%s: Rage, shorter shadows" % ("strings" if by_strings else "health"))
		var at := first_ticks(s, ["nian_lash_warn", "nian_cable_lash"], roundi((Rules.NIAN_LASH_FIRST + Rules.NIAN_LASH_WARN + 1.0) * Rules.TICK_RATE))
		t.check(int(at["nian_lash_warn"]) >= 0 and int(at["nian_cable_lash"]) - int(at["nian_lash_warn"]) >= roundi(Rules.NIAN_LASH_WARN * Rules.TICK_RATE) - 1,
			"%s: a Cable lash is marked (%d) before it lands (%d)" % ["strings" if by_strings else "health", int(at["nian_lash_warn"]), int(at["nian_cable_lash"])])
		t.check((s.hazard as PuppetStage).boss_raging, "the arena hears of its Rage")
	t.done()


func test_a_cable_lash_hits_the_lane() -> void:
	print("nian: a Cable lash knocks whoever stands in its marked lane")
	var s := nian_sim([Vector3(0, 0, 6), Vector3(6, 0, 10)])
	var n := nian(s)
	n.raging = true
	n.act_len = 99.0
	n.lash_from = Vector2(-16, 6)
	n.lash_to = Vector2(16, 6)
	n.lash_warn = Rules.DT * 2.0
	var evs := Kit.run(s, {}, 4)
	var hits := Kit.of(evs, "nian_hit")
	t.check(hits.size() == 1 and int(hits[0]["id"]) == 1 and String(hits[0]["what"]) == "lash",
		"the one in the lane is hit, the other not")
	t.done()


func test_crumbling_rim() -> void:
	print("nian: boards drop away at two thirds and one third of its health")
	var s := nian_sim([Vector3(0, 0, 4)])
	var n := nian(s)
	n.health = n.max_health * 0.3
	n.act_len = 99.0
	var evs := Kit.run(s, {}, roundi((Rules.BOSS_FLOOR_WARN + 3.0 / Rules.BOSS_FLOOR_SHRINK_SPEED) * Rules.TICK_RATE) + 30)
	t.check(not Kit.of(evs, "boss_floor").is_empty() and absf(s.arena_radius - Rules.PUPPET_FLOOR[2]) < 0.01,
		"the arena crumbles to %.1f" % s.arena_radius)
	t.done()


func test_the_team_loses_when_the_pool_is_spent() -> void:
	print("nian: the team loses once its Stock pool is spent and nobody is left")
	var s := nian_sim([Vector3(0, 0, 4)])
	s.team_stocks = 0
	(s.fighters[1] as Fighter).pos = Vector3(0, 0, 17)
	var evs := Kit.run(s, {}, 90)
	t.check(not Kit.of(evs, "boss_win").is_empty(), "the Nian wins")
	t.done()


func test_its_body_is_solid() -> void:
	print("nian: fighters are pushed out of its body and head")
	var s := nian_sim([v3(Rules.NIAN_START + Vector2(0.2, 0.0)), v3(Rules.NIAN_START + Vector2(0, Rules.NIAN_HEAD_FORWARD))])
	var n := nian(s)
	n.act_len = 99.0
	s.step({})
	for id: int in [1, 2]:
		var f: Fighter = s.fighters[id]
		t.check(n.body_distance(Kit.flat(f)) >= f.stat("radius") - 0.01, "fighter %d stands clear of it" % id)
	t.done()


func test_bots_golf_cut_and_back_off() -> void:
	print("nian bots: they golf firecrackers at it, cut strings, and keep out of its dance")
	var m := MatchSim.new()
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": ["tiger", "panda", "crane", "rabbit"][k]})
	m.setup(entries, "", false, false, 77, false, 3, false, false, "nian")
	var brains := {}
	for k in 4:
		brains[k + 1] = BotBrain.new(900 + k)
	var golfs := 0
	var flinches := 0
	var cuts := 0
	var dance_ticks := 0
	var in_reach := 0
	for i in 240 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		for e: Dictionary in m.events:
			match String(e["t"]):
				"firecracker_hit":
					golfs += 1
				"nian_flinch":
					flinches += 1
				"nian_string_cut":
					cuts += 1
		var n := m.sim.boss as NianBoss
		if n != null and n.act == NianBoss.Act.DANCE:
			dance_ticks += 1
			for id: int in m.sim.fighters:
				var f: Fighter = m.sim.fighters[id]
				if f.is_in() and Kit.flat(f).distance_to(n.centre) < Rules.NIAN_DANCE_REACH:
					in_reach += 1
		if m.finished:
			break
	t.check(golfs > 0 and flinches > 0, "they golf firecrackers (%d) and make it flinch (%d)" % [golfs, flinches])
	t.check(cuts > 0, "they cut strings (%d)" % cuts)
	t.check(dance_ticks == 0 or float(in_reach) / float(dance_ticks) < 1.0,
		"in a dance fewer than one stands in its reach on average (%.2f)" % (float(in_reach) / maxf(1.0, float(dance_ticks))))
	t.done()


func test_a_routine_is_acted_out_on_the_shadow_first() -> void:
	print("nian routine: its shadow acts out every pose of a Puppet routine first, then the puppet strikes them back to back")
	var s := nian_sim([Vector3(0, 0, 9)])
	var n := nian(s)
	n.target = 1
	var plan := PackedInt32Array([NianBoss.Move.SWIPE, NianBoss.FL, NianBoss.Move.SWIPE, NianBoss.FR,
		NianBoss.Move.STOMP, NianBoss.HL])
	n.start_routine(s, plan, Vector2(0, 9))
	var poses := n.routine_poses()
	t.check(poses == PackedStringArray(["swipe_fl", "swipe_fr", "stomp_hl"]), "the routine's poses (%s)" % [poses])
	var said := n.routine_ticks()
	var snap := n.to_snapshot()
	t.check(snap.size() == 34 and snap[27] == poses and snap[28] == said and float(snap[29]) == 0.0,
		"the snapshot carries the routine's poses, ticks until each, and no flicker")
	var shown: Array[String] = [n.shadow_pose]
	var strikes: Array[int] = []
	var struck: Array[String] = []
	var posed_at := -1
	var pose_before_each := true
	for k in 400:
		s.step({})
		if shown[shown.size() - 1] != n.shadow_pose and n.shadow_pose != "" and strikes.is_empty():
			shown.append(n.shadow_pose)
		for ev: Dictionary in s.events:
			var ty := String(ev["t"])
			if ty == "nian_pose":
				posed_at = k
			elif ty in ["nian_swipe", "nian_stomp"]:
				pose_before_each = pose_before_each and posed_at >= 0 and k - posed_at >= roundi(n.pose_time() * Rules.TICK_RATE) - 1
				posed_at = -1
				strikes.append(k + 1)
				struck.append(("swipe_" if ty == "nian_swipe" else "stomp_") + Rules.NIAN_STRINGS[int(ev["k"])])
		if not n.in_routine:
			break
	t.check(shown == ["swipe_fl", "swipe_fr", "stomp_hl", "swipe_fl"],
		"before the first blow the shadow showed each pose in turn, then the first again (%s)" % [shown])
	t.check(struck == ["swipe_fl", "swipe_fr", "stomp_hl"], "the puppet struck them in that order (%s)" % [struck])
	t.check(pose_before_each, "each blow came a pose beat after its pose snap")
	var close := strikes.size() == 3
	for i in mini(strikes.size(), said.size()):
		close = close and absi(strikes[i] - said[i]) <= 2
	t.check(close, "each struck when the routine said (%s vs %s)" % [strikes, said])
	t.check(strikes.size() == 3 and strikes[1] - strikes[0] < roundi((Rules.NIAN_IDLE_TIME + Rules.NIAN_SHADOW_TIME) * Rules.TICK_RATE),
		"back to back: much sooner than a lone move after a rest")
	t.check(n.act == NianBoss.Act.IDLE and n.routine_poses().is_empty(), "then it rests")
	t.done()


func test_routines_respect_cut_strings() -> void:
	print("nian routine: only moves whose strings are still on, and a cut drops what that string would strike")
	var s := nian_sim([Vector3(0, 0, 9)])
	var n := nian(s)
	var f: Fighter = s.fighters[1]
	n.target = 1
	n.string_hp[NianBoss.FR] = 0.0
	n.start_routine(s, PackedInt32Array([NianBoss.Move.SWIPE, NianBoss.FL, NianBoss.Move.SWIPE, NianBoss.FR,
		NianBoss.Move.STOMP, NianBoss.HL, NianBoss.Move.HORN, NianBoss.HEAD]), Vector2(0, 9))
	t.check(n.routine_poses() == PackedStringArray(["swipe_fl", "stomp_hl", "horn"]),
		"a cut string's move is left out (%s)" % [n.routine_poses()])
	# Cutting a queued move's string mid-routine drops that move.
	n.string_hp[NianBoss.HL] = 1.0
	var hl := n.limb_point(NianBoss.HL)
	n.aim_from(hl + (hl - n.centre).normalized() * 1.2)
	n.take_damage(s, f, 5.0)
	t.check(n.routine_poses() == PackedStringArray(["swipe_fl", "horn"]), "cut mid-routine, its stomp drops (%s)" % [n.routine_poses()])
	# Cutting the string of the move under way ends the routine.
	n.string_hp[NianBoss.FL] = 1.0
	var fl := n.limb_point(NianBoss.FL)
	n.aim_from(fl + (fl - n.centre).normalized() * 1.2)
	n.take_damage(s, f, 5.0)
	t.check(not n.in_routine and n.move == NianBoss.Move.NONE and n.routine_poses().is_empty(), "cut the limb that was striking: the routine is over")
	# Picked on its own: only strings still on ever appear.
	var s2 := nian_sim([Vector3(0, 0, 9)])
	var n2 := nian(s2)
	n2.target = 1
	n2.moves = 5
	n2.string_hp[NianBoss.FL] = 0.0
	n2.string_hp[NianBoss.HEAD] = 0.0
	var routines := 0
	var only_on := true
	for k in 300:
		n2._begin(s2, NianBoss.Move.STOMP, NianBoss.HL, Vector2(0, 9))
		if n2.in_routine:
			routines += 1
			for p: String in n2.routine_poses():
				only_on = only_on and p in ["swipe_fr", "stomp_hl", "stomp_hr"]
		n2._rest()
	t.check(routines > 30 and routines < 150, "a routine about %d%% of the time (%d of 300)" % [roundi(Rules.NIAN_ROUTINE_CHANCE * 100.0), routines])
	t.check(only_on, "never a swipe or horn on a cut string, never the dance")
	t.done()


func test_lies_only_in_rage() -> void:
	print("nian lie: its shadow lies only in its Rage, and only about moves its strings can still strike")
	var s := nian_sim([Vector3(0, 0, 9)])
	var n := nian(s)
	n.target = 1
	n.moves = 5
	var calm_lies := 0
	for k in 300:
		n._begin(s, NianBoss.Move.STOMP, NianBoss.HL, Vector2(0, 9))
		if n.lying():
			calm_lies += 1
		n._rest()
	t.check(calm_lies == 0, "calm: it never lies (%d)" % calm_lies)
	n.raging = true
	n.string_hp[NianBoss.FR] = 0.0
	var lies := 0
	var fair := true
	for k in 300:
		n._begin(s, NianBoss.Move.STOMP, NianBoss.HL, Vector2(0, 9))
		if n.lying():
			lies += 1
			fair = fair and n.shadow_pose != "stomp_hl" and n.shadow_pose != "swipe_fr" and not n.in_routine
		n._rest()
	t.check(lies > 50 and lies < 140, "raging: it lies about %d%% of the time (%d of 300)" % [roundi(Rules.NIAN_LIE_CHANCE * 100.0), lies])
	t.check(fair, "the lie is another pose, never one on a cut string, never in a routine")
	t.done()


func test_no_lie_ever_reveals_a_dance() -> void:
	print("nian lie: a lie never turns into the dance (its reach can't be walked out of in the reveal)")
	var s := nian_sim([Vector3(0, 0, 9)])
	var n := nian(s)
	n.target = 1
	n.moves = 5
	n.raging = true
	var lies := 0
	var honest_dances := 0
	var dance_hidden := false
	for k in 400:
		var m := NianBoss.Move.DANCE if k % 2 == 0 else NianBoss.Move.STOMP
		n._begin(s, m, -1 if m == NianBoss.Move.DANCE else NianBoss.HL, Vector2(0, 9))
		if n.lying():
			lies += 1
			dance_hidden = dance_hidden or n.true_move == NianBoss.Move.DANCE
		elif m == NianBoss.Move.DANCE and n.move == NianBoss.Move.DANCE:
			honest_dances += 1
		n._rest()
	n.start_lie(s, NianBoss.Move.SWIPE, NianBoss.FL, NianBoss.Move.DANCE, -1, Vector2(0, 9))
	t.check(not dance_hidden and lies > 0, "of %d lies, none hid a dance" % lies)
	t.check(honest_dances == 200, "every dance it picked was told honestly (%d of 200)" % honest_dances)
	t.check(not n.lying() and n.move == NianBoss.Move.DANCE and n.shadow_pose == "dance",
		"asked to lie about a dance, it tells the dance instead")
	t.done()


func test_a_lie_shows_the_true_pose_before_the_strike() -> void:
	print("nian lie: the shadow switches to the true pose with a green flicker, NIAN_LIE_REVEAL before the blow")
	var s := nian_sim([Vector3(1.5, 0, -11.0)])
	var n := nian(s)
	n.raging = true
	n.target = 1
	n.start_lie(s, NianBoss.Move.SWIPE, NianBoss.FL, NianBoss.Move.STOMP, NianBoss.HL, Vector2(1.5, -11.0))
	var snap := n.to_snapshot()
	t.check(n.shadow_pose == "swipe_fl" and int(snap[10]) == NianBoss.Move.SWIPE and int(snap[11]) == NianBoss.FL,
		"its shadow and its whole tell show the lie (%s)" % n.shadow_pose)
	var lie_at := -1
	var strike_at := -1
	var swiped := false
	var flickered := false
	var true_pose := ""
	var snapped := ""
	for k in 120:
		s.step({})
		for ev: Dictionary in s.events:
			match String(ev["t"]):
				"nian_lie":
					lie_at = k
					true_pose = n.shadow_pose
					flickered = float(n.to_snapshot()[29]) > 0.0 and String(ev["was"]) == "swipe_fl"
				"nian_pose":
					snapped = String(ev["pose"])
				"nian_stomp":
					strike_at = k
				"nian_swipe":
					swiped = true
		if strike_at >= 0:
			break
	t.check(lie_at >= 0 and true_pose == "stomp_hl" and flickered, "it flickers green and shows the true pose (%s)" % true_pose)
	t.check(strike_at - lie_at >= roundi(Rules.NIAN_LIE_REVEAL * Rules.TICK_RATE),
		"the true pose shows %d ticks before the stomp (at least %d)" % [strike_at - lie_at, roundi(Rules.NIAN_LIE_REVEAL * Rules.TICK_RATE)])
	t.check(snapped == "stomp_hl" and not swiped, "the puppet snaps only into the true pose, and never swipes")
	t.check(Rules.NIAN_LIE_REVEAL >= Rules.NIAN_RAGE_POSE_TIME and Rules.NIAN_LIE_REVEAL < Rules.NIAN_RAGE_SHADOW_TIME + Rules.NIAN_RAGE_POSE_TIME,
		"the reveal falls inside the tell, before the pose snap")
	t.done()


func test_routines_and_lies_survive_save_and_restore() -> void:
	print("nian: a routine mid-rehearsal and a lie before its reveal carry on exactly after a save and restore")
	for lie: bool in [false, true]:
		var s := nian_sim([Vector3(0, 0, 9), Vector3(4, 0, 6)])
		var n := nian(s)
		n.target = 1
		if lie:
			n.raging = true
			n.start_lie(s, NianBoss.Move.HORN, NianBoss.HEAD, NianBoss.Move.SWIPE, NianBoss.FR, Vector2(0, 9))
		else:
			n.start_routine(s, PackedInt32Array([NianBoss.Move.SWIPE, NianBoss.FR, NianBoss.Move.STOMP,
				NianBoss.HR, NianBoss.Move.HORN, NianBoss.HEAD]), Vector2(0, 9))
		Kit.run(s, {}, 5)
		var c := SimState.restore(SimState.capture(s)) as RoundSim
		var same := (c.boss as NianBoss).lying() == lie and (c.boss as NianBoss).in_routine == not lie
		for k in 240:
			s.step({})
			c.step({})
			same = same and SimState.checksum(SimState.capture(s)) == SimState.checksum(SimState.capture(c)) \
				and str(s.events) == str(c.events)
		t.check(same, "%s: restored, it carries on tick for tick" % ("a lie" if lie else "a routine"))
	t.done()


## String jerk: a panda (heavy) standing `gap` m off the front left leg's
## centre, the Nian dangling (nothing else coming). Returns [sim, Nian].
static func jerk_sim(gap: float, animal := "panda") -> Array:
	var s := nian_sim([Vector3.ZERO], [animal])
	var n := nian(s)
	n._rest(100.0)
	var leg := n.limb_point(NianBoss.FL)
	(s.fighters[1] as Fighter).pos = v3(leg + Vector2(gap, 0.0))
	return [s, n]


## Fighter 1 swings once at the leg on its left (held `hold` ticks), then
## follows plan(tick after the release) -> InputFrame (null: stands still)
## for `n` ticks. The first tick each event type shows up (-1 never), and
## whether fighter 1 was hit by the jerk.
static func jerk_run(s: RoundSim, hold: int, n: int, plan: Callable) -> Dictionary:
	var at := {"nian_string_hit": -1, "nian_jerk_warn": -1, "nian_string_jerk": -1, "nian_jerk_parried": -1, "hit": -1}
	for k in hold + 1 + n:
		var f := Kit.frame(Vector2.ZERO, Vector2(-1, 0))
		if k < hold:
			f.swing = true
		elif k > hold:
			var g: InputFrame = plan.call(k - hold - 1)
			if g != null:
				f = g
		s.step({1: f})
		for ev: Dictionary in s.events:
			var ty := String(ev["t"])
			if ty == "nian_hit" and String(ev["what"]) == "jerk" and int(ev["id"]) == 1:
				ty = "hit"
			if at.has(ty) and int(at[ty]) < 0:
				at[ty] = k
	return at


## Seconds left of limb k's twitch, as a test's plan reads it (the twitch's
## length is drawn from the Nian's RNG).
static func twitch_left(s: RoundSim, k: int) -> float:
	return (s.boss as NianBoss).jerk_tell[k]


func test_a_struck_string_jerks_back_after_its_twitch() -> void:
	print("nian string jerk: a struck string's limb twitches (its Telegraph), then jerks at fighters near it")
	var still := func(_k: int) -> InputFrame: return null
	var sn := jerk_sim(2.2)
	var n: NianBoss = sn[1]
	var at := jerk_run(sn[0], 8, 40, still)
	var tell := roundi(n.jerk_len[NianBoss.FL] * Rules.TICK_RATE)
	t.check(int(at["nian_string_hit"]) >= 0 and int(at["nian_jerk_warn"]) == int(at["nian_string_hit"]),
		"the strike on its string sets the limb twitching at once (tick %d)" % int(at["nian_jerk_warn"]))
	t.check(n.jerk_len[NianBoss.FL] >= Rules.NIAN_JERK_TELL_MIN - 0.0001 and n.jerk_len[NianBoss.FL] <= Rules.NIAN_JERK_TELL_MAX + 0.0001,
		"its twitch lasts %.2f s, within its seeded range" % n.jerk_len[NianBoss.FL])
	t.check(absi(int(at["nian_string_jerk"]) - int(at["nian_jerk_warn"]) - tell) <= 1,
		"it jerks %d ticks after the twitch (%d)" % [int(at["nian_string_jerk"]) - int(at["nian_jerk_warn"]), tell])
	t.check(int(at["hit"]) == int(at["nian_string_jerk"]), "and the fighter standing there is hit as it jerks, never before")
	# Its length varies from one twitch to the next (no fixed Parry rhythm).
	var lens := {}
	var f: Fighter = (sn[0] as RoundSim).fighters[1]
	for k in 12:
		n.jerk_cool[NianBoss.HR] = 0.0
		n.jerk_tell[NianBoss.HR] = 0.0
		n.aim_from(n.limb_point(NianBoss.HR) + Vector2(-1.5, 0))
		n.take_damage(sn[0], f, 1.0)
		lens[snappedf(n.jerk_len[NianBoss.HR], 0.01)] = true
	t.check(lens.size() >= 4, "its twitch's length varies (%d lengths in 12)" % lens.size())
	t.done()


func test_a_string_jerk_is_beaten_by_leaving_a_dodge_or_a_parry() -> void:
	print("nian string jerk: striking once and walking off, a Dodge or a Parry beats it; swinging on does not")
	var away := func(_k: int) -> InputFrame: return Kit.frame(Vector2(1, 0), Vector2(1, 0))
	for c: Array in [["panda", 2.4], ["tiger", 2.2], ["rabbit", 2.0]]:
		var sn := jerk_sim(float(c[1]), String(c[0]))
		var at := jerk_run(sn[0], 8, 40, away)
		t.check(int(at["nian_string_jerk"]) >= 0 and int(at["hit"]) < 0,
			"%s: one Swing from %.1f m, then walking off: clear" % [c[0], c[1]])
	var sn2 := jerk_sim(2.2)
	var swing_on := func(k: int) -> InputFrame:
		var f := Kit.frame(Vector2.ZERO, Vector2(-1, 0))
		f.swing = k % 12 < 8
		return f
	var at2 := jerk_run(sn2[0], 8, 40, swing_on)
	t.check(int(at2["hit"]) >= 0, "swinging on at the string: hit")
	var sn3 := jerk_sim(1.8)
	var s3: RoundSim = sn3[0]
	var pressed := [false]
	var dodge := func(_k: int) -> InputFrame:
		var left := twitch_left(s3, NianBoss.FL)
		var go: bool = left > 0.0 and left < 0.14 and not pressed[0]
		if go:
			pressed[0] = true
		return Kit.frame(Vector2(0, 1), Vector2(-1, 0), go)
	var at3 := jerk_run(s3, 8, 40, dodge)
	t.check(int(at3["nian_string_jerk"]) >= 0 and int(at3["hit"]) < 0, "a Dodge as it jerks: clear")
	var sn4 := jerk_sim(2.2)
	var s4: RoundSim = sn4[0]
	var n4: NianBoss = sn4[1]
	var parry := func(_k: int) -> InputFrame:
		var f := Kit.frame(Vector2.ZERO, Vector2(-1, 0))
		var left := twitch_left(s4, NianBoss.FL)
		f.parry = left > 0.0 and left < 0.14
		return f
	var at4 := jerk_run(s4, 8, 40, parry)
	var lost := n4.string_max - n4.string_hp[NianBoss.FL]
	t.check(int(at4["nian_jerk_parried"]) >= 0 and int(at4["hit"]) < 0, "a Parry as it jerks turns it back")
	t.check(lost >= Rules.NIAN_JERK_PARRY_DAMAGE - 0.01 and lost < Rules.NIAN_JERK_PARRY_DAMAGE + 30.0,
		"into its own string, about one charged Swing's worth (lost %.0f with the Swing)" % lost)
	t.check(s4.fighters[1].state != Fighter.State.KNOCKBACK, "and the parrying fighter stays on its feet")
	# A fighter already reeling from a blow is not struck again by the jerk.
	var sn5 := jerk_sim(2.2)
	var s5: RoundSim = sn5[0]
	var n5: NianBoss = sn5[1]
	var f5: Fighter = s5.fighters[1]
	n5.aim_from(n5.limb_point(NianBoss.FL) + Vector2(1.5, 0))
	n5.take_damage(s5, f5, 5.0)
	n5.jerk_tell[NianBoss.FL] = Rules.DT * 1.5  # it jerks next tick
	Boss.hit_fighter(s5, f5, Vector2(0, 1), 6.0, 0.0, 0.0)  # a blow just before: reeling, still in the ring
	s5.step({})
	var reeling := f5.state == Fighter.State.KNOCKBACK
	s5.step({})
	t.check(reeling and not Kit.of(s5.events, "nian_string_jerk").is_empty()
		and Kit.of(s5.events, "nian_hit").is_empty(),
		"a fighter already in Knockback is not struck again")
	t.done()


func test_a_string_jerk_strikes_the_marked_spot() -> void:
	print("nian string jerk: it strikes the ring marked as the twitch began, even if the Nian turns or charges")
	# It turns: a bystander outside the ring the whole twitch, where the leg swings to.
	var s := nian_sim([Vector3.ZERO, Vector3.ZERO])
	var n := nian(s)
	n._rest(100.0)
	var striker: Fighter = s.fighters[1]
	var by: Fighter = s.fighters[2]
	var leg := n.limb_point(NianBoss.HL)
	striker.pos = v3(leg + Vector2(10.0, 0.0))  # it struck from afar (a shot), and stepped off
	n.aim_from(leg + Vector2(1.5, 0))
	n.take_damage(s, striker, 5.0)
	var mark := n.jerk_spot(NianBoss.HL)
	n.facing = Vector2(0, -1)  # snaps round: its hind left leg is now on the far side
	by.pos = v3(n.limb_point(NianBoss.HL))
	t.check(Kit.flat(by).distance_to(mark) > Rules.NIAN_JERK_REACH, "the bystander stands outside the ring")
	var evs := Kit.run(s, {}, 30)
	var jerk := Kit.of(evs, "nian_string_jerk")
	t.check(not jerk.is_empty() and Vector2(float(jerk[0]["x"]), float(jerk[0]["z"])).distance_to(mark) < 0.01,
		"it jerks at the marked spot, not where the leg went")
	t.check(Kit.of(evs, "nian_hit").filter(func(e: Dictionary) -> bool: return int(e["id"]) == 2).is_empty(),
		"the bystander by the leg's new place is not hit")
	# A horn charge: the head's twitch rides along, but strikes where it was marked.
	var s2 := nian_sim([Vector3.ZERO, Vector3.ZERO])
	var n2 := nian(s2)
	n2._rest(100.0)
	var head := n2.limb_point(NianBoss.HEAD)
	(s2.fighters[1] as Fighter).pos = v3(head + Vector2(12.0, 0.0))
	n2.target = 1
	n2._start(s2, NianBoss.Move.HORN, NianBoss.HEAD, Vector2(0, 12))
	n2.act_time = n2.act_len - Rules.DT  # the tell all but done: it charges next tick
	n2.aim_from(head + Vector2(0, 1.5))
	n2.take_damage(s2, s2.fighters[1], 5.0)
	var mark2 := n2.jerk_spot(NianBoss.HEAD)
	var side: Fighter = s2.fighters[2]
	side.pos = v3(Vector2(Rules.NIAN_HALF_WIDTH + 0.9 + side.stat("radius"), mark2.y + 3.5))
	var clear := true
	var hits2: Array = []
	for k in 40:
		s2.step({})
		clear = clear and Kit.flat(side).distance_to(mark2) > Rules.NIAN_JERK_REACH
		hits2.append_array(Kit.of(s2.events, "nian_hit").filter(func(e: Dictionary) -> bool:
			return int(e["id"]) == 2 and String(e["what"]) == "jerk"))
	t.check(clear and n2.act != NianBoss.Act.TELL, "a fighter beside the lane, outside the ring all along, as it charges")
	t.check(hits2.is_empty(), "is never struck by the head's jerk")
	t.done()


func test_a_string_jerk_rests_and_never_comes_from_a_cut_string() -> void:
	print("nian string jerk: each limb rests after answering, a cut string or a flinch calls it off")
	var sn := jerk_sim(2.2)
	var s: RoundSim = sn[0]
	var n: NianBoss = sn[1]
	var f: Fighter = s.fighters[1]
	var leg := n.limb_point(NianBoss.FL)
	var strike := func() -> int:
		n.aim_from(leg + Vector2(1.5, 0))
		n.take_damage(s, f, 5.0)
		return Kit.of(s.events, "nian_jerk_warn").size()
	s.events.clear()
	t.check(strike.call() == 1, "struck: it twitches")
	s.events.clear()
	t.check(strike.call() == 0, "struck again while twitching: no second twitch")
	Kit.run(s, {}, roundi(n.jerk_len[NianBoss.FL] * Rules.TICK_RATE) + 2)
	s.events.clear()
	t.check(strike.call() == 0, "struck just after it jerked: it rests (no twitch)")
	Kit.run(s, {}, roundi((Rules.NIAN_JERK_COOLDOWN - 0.3) * Rules.TICK_RATE))
	s.events.clear()
	t.check(strike.call() == 0, "struck late in its rest: still resting")
	Kit.run(s, {}, roundi(0.3 * Rules.TICK_RATE) + 2)
	s.events.clear()
	t.check(strike.call() == 1, "struck once its rest is over: it twitches again")
	# A cut while it twitches: no jerk.
	n.aim_from(leg + Vector2(1.5, 0))
	n.take_damage(s, f, n.string_max)
	var evs := Kit.run(s, {}, 30)
	t.check(not n.string_on(NianBoss.FL) and n.jerk_tell[NianBoss.FL] == 0.0 and Kit.of(evs, "nian_string_jerk").is_empty(),
		"cut while it twitched: that limb never jerks")
	# A flinch calls off a twitch, and nothing twitches while it flinches.
	var sn2 := jerk_sim(2.2)
	var s2: RoundSim = sn2[0]
	var n2: NianBoss = sn2[1]
	n2.aim_from(n2.limb_point(NianBoss.FR) + Vector2(-1.5, 0))
	n2.take_damage(s2, s2.fighters[1], 5.0)
	n2.burst_due = true
	n2.burst_at = n2.centre + Vector2(0, 2)
	n2._take_fright(s2)
	t.check(n2.act == NianBoss.Act.FLINCH and n2.jerk_tell[NianBoss.FR] == 0.0, "a flinch calls off the twitch")
	n2.aim_from(n2.limb_point(NianBoss.HL) + Vector2(1.5, 0))
	s2.events.clear()
	n2.take_damage(s2, s2.fighters[1], 5.0)
	t.check(Kit.of(s2.events, "nian_jerk_warn").is_empty() and n2.jerk_tell[NianBoss.HL] == 0.0,
		"struck while it flinches: no limb answers")
	t.done()


func test_a_parry_that_cuts_the_string_ends_the_jerk() -> void:
	print("nian string jerk: a Parry that cuts its string ends the jerk, whichever slot parries; nobody is hit")
	for parrier: int in [1, 2]:
		var s := nian_sim([Vector3.ZERO, Vector3.ZERO])
		var n := nian(s)
		n._rest(100.0)
		var leg := n.limb_point(NianBoss.FL)
		(s.fighters[1] as Fighter).pos = v3(leg + Vector2(2.0, 0.0))
		(s.fighters[2] as Fighter).pos = v3(leg + Vector2(0.0, 2.0))
		n.aim_from(leg + Vector2(1.5, 0))
		n.take_damage(s, s.fighters[1], 5.0)
		n.string_hp[NianBoss.FL] = Rules.NIAN_JERK_PARRY_DAMAGE * 0.5
		var evs: Array = []
		for k in 40:
			var f := Kit.frame(Vector2.ZERO, Vector2(-1, 0))
			var left := n.jerk_tell[NianBoss.FL]
			f.parry = left > 0.0 and left < 0.14
			s.step({parrier: f})
			evs.append_array(s.events)
		t.check(not Kit.of(evs, "nian_jerk_parried").is_empty() and not n.string_on(NianBoss.FL),
			"fighter %d Parries: the turn-back cuts the string" % parrier)
		t.check(Kit.of(evs, "nian_hit").is_empty() and n.jerk_show[NianBoss.FL] == 0.0,
			"fighter %d Parries: the limp limb hits nobody" % parrier)
	t.done()


func test_a_string_jerk_survives_save_and_restore() -> void:
	print("nian string jerk: saved and restored mid-twitch, it jerks exactly as the original")
	var sn := jerk_sim(2.2)
	var s: RoundSim = sn[0]
	var n: NianBoss = sn[1]
	n.aim_from(n.limb_point(NianBoss.FL) + Vector2(1.5, 0))
	n.take_damage(s, s.fighters[1], 5.0)
	Kit.run(s, {}, 7)
	t.check(n.jerk_tell[NianBoss.FL] > 0.0, "mid-twitch")
	var c := SimState.restore(SimState.capture(s)) as RoundSim
	var same := (c.boss as NianBoss).jerk_tell[NianBoss.FL] == n.jerk_tell[NianBoss.FL]
	var jerked := false
	for k in 90:
		s.step({})
		c.step({})
		jerked = jerked or not Kit.of(s.events, "nian_string_jerk").is_empty()
		same = same and SimState.checksum(SimState.capture(s)) == SimState.checksum(SimState.capture(c)) \
			and str(s.events) == str(c.events)
	t.check(jerked and same, "restored, it jerks and carries on tick for tick")
	var snap := n.to_snapshot()
	t.check(snap.size() == 34 and (snap[30] as PackedFloat32Array).size() == NianBoss.STRINGS
		and (snap[31] as PackedFloat32Array).size() == NianBoss.STRINGS and (snap[32] as PackedFloat32Array).size() == NianBoss.STRINGS * 2
		and (snap[33] as PackedFloat32Array).size() == NianBoss.STRINGS, "the snapshot carries each limb's twitch, jerk, spot and length")
	t.done()


func test_bots_win_and_lose() -> void:
	print("nian bots: a full bot team can beat it, and a lone bot loses")
	# A full team wins about 3 fights in 5 (tools/boss_bench.gd), so three
	# seeded fights are enough to show it can.
	var four := ""
	for tries in 3:
		four = _bot_fight(4, tries)
		if four == "won":
			break
	t.check(four == "won", "four bots beat it (%s)" % four)
	var one := _bot_fight(1, 0)
	t.check(one == "lost", "one bot alone loses (%s)" % one)
	t.done()


func test_boss_view_and_stage_view_build() -> void:
	print("nian view: the Nian draws from its .glb or the code model, its strings and shadow on the paper screen")
	var s := nian_sim([Vector3(0, 0, 4)])
	var n := nian(s)
	n.target = 1
	n._start(s, NianBoss.Move.HORN, NianBoss.HEAD, Vector2(0, 4))
	var stage := ArenaView.make("puppet_stage")
	t.root.add_child(stage)
	stage.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var v := BossView.make("nian")
	t.root.add_child(v)
	var snap := n.to_snapshot()
	v.update_view(snap, snap, 0.5, Rules.DT)
	for ev: Dictionary in [{"t": "nian_string_cut", "k": 0, "x": 0.0, "z": 0.0}, {"t": "nian_flinch", "x": 0.0, "z": 0.0},
			{"t": "boss_hit", "dmg": 20.0, "stun": true}, {"t": "nian_eye", "n": 0},
			{"t": "nian_jerk_warn", "k": 1, "w": 0.6, "x": 0.0, "z": 0.0}, {"t": "nian_string_jerk", "k": 1, "x": 0.0, "z": 0.0},
			{"t": "nian_jerk_parried", "k": 1, "by": 1, "x": 0.0, "z": 0.0}]:
		v.on_event(ev)
	n.string_hp[0] = 0.0
	n.jerk_tell[NianBoss.FR] = n.jerk_len[NianBoss.FR] * 0.5  # mid-twitch
	n.jerk_show[NianBoss.HL] = Rules.NIAN_JERK_SHOW
	snap = n.to_snapshot()
	v.update_view(snap, snap, 0.5, Rules.DT)
	t.check(v is NianBossView and v.visible, "drawn by its own view")
	t.check(stage.find_child("PaperScreen", true, false) != null, "the arena has its paper screen")
	t.check((v as NianBossView).shadow_drawn(), "its shadow is on the paper screen")
	n.string_hp[0] = 1.0
	n.start_routine(s, PackedInt32Array([NianBoss.Move.SWIPE, NianBoss.FR, NianBoss.Move.STOMP, NianBoss.HL]), Vector2(0, 4))
	n.flicker = Rules.NIAN_LIE_FLICKER
	snap = n.to_snapshot()
	v.update_view(snap, snap, 0.5, Rules.DT)
	var row := stage.find_child("NianRoutine", true, false) as MeshInstance3D
	t.check(row != null and row.mesh != null and (row.mesh as ImmediateMesh).get_surface_count() > 0,
		"the routine's poses and a lie's flicker are drawn on the paper")
	v.free()
	stage.free()
	t.done()


func _bot_fight(team: int, tries: int) -> String:
	var m := MatchSim.new()
	var entries: Array = []
	for k in team:
		entries.append({"id": k + 1, "animal": ["tiger", "panda", "crane", "rabbit"][k]})
	m.setup(entries, "", false, false, 901 + team * 31 + tries * 7, false, 3, false, false, "nian")
	var brains := {}
	for k in team:
		brains[k + 1] = BotBrain.new(500 + k + tries * 10)
	for i in 600 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		if m.finished:
			break
	return m.boss_result
