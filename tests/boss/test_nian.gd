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
	t.check((snap["boss"] as Array).size() >= 27, "the snapshot carries the Nian (%d)" % (snap["boss"] as Array).size())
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


func test_bots_win_and_lose() -> void:
	print("nian bots: a full bot team can beat it, and a lone bot loses")
	# A full team wins about 3 fights in 5 (tools/boss_bench.gd), so it gets
	# up to three seeded fights to show it can.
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
			{"t": "boss_hit", "dmg": 20.0, "stun": true}, {"t": "nian_eye", "n": 0}]:
		v.on_event(ev)
	n.string_hp[0] = 0.0
	snap = n.to_snapshot()
	v.update_view(snap, snap, 0.5, Rules.DT)
	t.check(v is NianBossView and v.visible, "drawn by its own view")
	t.check(stage.find_child("PaperScreen", true, false) != null, "the arena has its paper screen")
	t.check((v as NianBossView).shadow_drawn(), "its shadow is on the paper screen")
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
