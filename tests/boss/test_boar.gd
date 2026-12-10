extends RefCounted
## Boss Rush and the Giant Boar (ADR 0014). Run by tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## A Boss Rush Round against the boar, already fighting: fighter k + 1 at
## spots[k] (pandas unless animals says), the boar at boar_at facing `facing`.
static func boss_sim(spots: Array, boar_at := Vector3(0, 0, -7), facing := Vector2(0, 1),
		animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	var s := RoundSim.new()
	s.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "boar")
	s.boss.seed_with(1234)
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.boss.pos = boar_at
	s.boss.facing = facing.normalized()
	s.phase = RoundSim.Phase.FIGHT
	return s


static func boar_of(s: RoundSim) -> BoarBoss:
	return s.boss as BoarBoss


## Steps until the boar's act is `act` (at most n ticks); every event.
static func until_act(s: RoundSim, act: int, n: int, inputs: Dictionary = {}) -> Array:
	var out: Array = []
	for k in n:
		if boar_of(s).act == act:
			break
		s.step(inputs)
		out.append_array(s.events)
	return out


## A full-charge Swing by fighter `who` facing dir: every event of it.
static func full_swing(s: RoundSim, who: int, dir: Vector2) -> Array:
	var f: Fighter = s.fighters[who]
	var hold := Kit.frame(Vector2.ZERO, dir)
	hold.swing = true
	var out: Array = []
	for k in int(ceilf(f.stat("charge_time") * Rules.TICK_RATE)) + 1:
		s.step({who: hold})
		out.append_array(s.events)
	out.append_array(Kit.run(s, {who: Kit.frame(Vector2.ZERO, dir)}, 3))
	return out


func test_boss_rush_starts_from_the_room() -> void:
	print("boss rush: the Room starts one team against the boar on its own big arena")
	var room := Room.new("BOAR")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	t.check(room.can_start() == "", "one player may take on the boar alone")
	room.add_player(2, "Pal", "panda")
	t.check(room.start_match().is_empty(), "Boss Rush starts from the Room")
	var m := room.session.match_sim
	var s := m.sim
	t.check(m.boss_id == "boar" and s.boss is BoarBoss and not m.twists_on, "a Boss Rush fights the boar, no Twists")
	t.check(s.hazard is GroveShrine and is_equal_approx(s.arena_radius, float(Rules.BOSSES["boar"]["radius"])),
		"on the bigger Bamboo Grove shrine (radius %.1f)" % s.arena_radius)
	t.check(s.team_stocks == Rules.BOSS_TEAM_STOCKS, "the team starts with its shared Stock pool")
	t.check(s.is_ally(s.fighters[1], s.fighters[2]), "every fighter is on the one team: no friendly fire")
	var f1: Fighter = s.fighters[1]
	var f2: Fighter = s.fighters[2]
	t.check(f1.pos.z > 5.0 and f2.pos.z > 5.0 and s.boss.pos.z < -5.0, "the team and the boar start on opposite sides")
	var snap := m.snapshot(1)
	t.check((snap["boss"] as Array).size() >= 9 and int(snap["pool"]) == Rules.BOSS_TEAM_STOCKS,
		"the snapshot carries the boar and the pool")
	s.phase = RoundSim.Phase.FIGHT
	s.fight_time = Rules.SUDDEN_DEATH_AT + 10.0
	s.step({})
	t.check(not s.sudden_death and is_equal_approx(s.arena_radius, float(Rules.BOSSES["boar"]["radius"])),
		"no Sudden death against a Boss")
	t.done()


func test_stumps_spread_wide_clear_of_spawns() -> void:
	print("boss rush: the stumps stand well apart round the outer ring, clear of every spawn")
	var spots := Rules.STUMP_SPOTS
	var radius := float(Rules.BOSSES["boar"]["radius"])
	t.check(spots.size() >= 6 and spots.size() <= 8, "%d stumps" % spots.size())
	var nearest := INF
	var inner := INF
	var outer := 0.0
	for i in spots.size():
		inner = minf(inner, spots[i].length())
		outer = maxf(outer, spots[i].length())
		for j in range(i + 1, spots.size()):
			nearest = minf(nearest, spots[i].distance_to(spots[j]))
	t.check(nearest > 6.0, "no two closer than %.1f m" % nearest)
	t.check(inner > 7.0, "none in the middle (nearest the centre: %.1f m)" % inner)
	t.check(outer + Rules.STUMP_RADIUS < radius - 2.0, "all well inside the edge, room to bait behind them")
	var clear := true
	for n in range(1, Rules.MAX_PLAYERS + 1):
		var s := RoundSim.new()
		var entries: Array = []
		for k in n:
			entries.append({"id": k + 1, "animal": "panda"})
		s.setup(entries, "", 1, "boar")
		for id: int in s.fighters:
			var p := Kit.flat(s.fighters[id] as Fighter)
			for c: Vector2 in spots:
				if p.distance_to(c) - Rules.STUMP_RADIUS < Rules.STUMP_SPAWN_CLEARANCE:
					clear = false
		var b := Vector2(s.boss.pos.x, s.boss.pos.z)
		for c: Vector2 in spots:
			if b.distance_to(c) - Rules.STUMP_RADIUS < Rules.BOAR_HALF_LENGTH + 1.0:
				clear = false
	t.check(clear, "every spawn (1 to 4 fighters) and the boar's start are clear of the stumps")
	t.done()


func test_boar_charges_straight_and_rams_fighters() -> void:
	print("boar: winds up at its target, then charges straight and knocks it flying")
	var s := boss_sim([Vector3(0, 0, 2)])
	var boar := boar_of(s)
	var f: Fighter = s.fighters[1]
	var evs := until_act(s, BoarBoss.Act.WINDUP, 60)
	t.check(Kit.of(evs, "boar_windup").size() == 1 and boar.target == 1, "it picks the only fighter")
	var start := Kit.flat(boar)
	evs = until_act(s, BoarBoss.Act.CHARGE, 120)
	var waited := float(Kit.of(evs, "boar_charge").size())
	t.check(waited == 1.0, "a long wind-up (%.2f s) before the charge" % boar.windup)
	t.check(boar.windup >= Rules.BOAR_WINDUP_TIME - 0.01, "at full health it winds up for the full time")
	t.check(Kit.flat(boar).distance_to(start) < 0.01, "it does not move while winding up")
	var lane := boar.lane_end - boar.lane_from
	evs = []
	var flung := Vector3.ZERO
	for k in 25:
		s.step({})
		evs.append_array(s.events)
		if not Kit.of(s.events, "boar_hit").is_empty():
			flung = f.vel
	var hits := Kit.of(evs, "boar_hit")
	t.check(hits.size() == 1 and int(hits[0]["id"]) == 1, "it runs into the fighter once")
	t.check(flung.z > 8.0 and flung.y > 0.0, "the fighter flies on along the charge (%.1f m/s)" % flung.z)
	t.check(f.balance <= Rules.BALANCE_MAX - Rules.BOAR_HIT_DRAIN + 0.5, "and loses Balance")
	var moved := Kit.flat(boar) - start
	t.check(absf(moved.normalized().cross(lane.normalized())) < 0.01, "the charge runs straight down its lane")
	t.done()


func test_boar_crashes_into_a_stump_and_is_stunned() -> void:
	print("boar: a charge into a stump Crashes it and leaves it Stunned; the stump takes a crash")
	var stump: Vector2 = Rules.STUMP_SPOTS[0]
	var boar_at := Vector3(stump.x - 7.0, 0, stump.y)
	var behind := Vector3(stump.x + Rules.STUMP_RADIUS + 1.4, 0, stump.y)
	var s := boss_sim([behind], boar_at, Vector2.RIGHT)
	var boar := boar_of(s)
	var shrine := s.hazard as GroveShrine
	until_act(s, BoarBoss.Act.CHARGE, 150)
	t.check(boar.lane_stump == 0, "its lane ends at the stump in the way")
	var evs := until_act(s, BoarBoss.Act.CRASH, 60)
	t.check(Kit.of(evs, "boar_crash").size() == 1 and Kit.of(evs, "stump_crash").size() == 1, "it crashes")
	t.check(shrine.crashes[0] == 1 and shrine.is_standing(0), "the stump took one crash and still stands")
	t.check(Kit.of(evs, "boar_hit").is_empty() and (s.fighters[1] as Fighter).state == Fighter.State.NORMAL,
		"the fighter behind the stump is safe")
	var nose := Kit.flat(boar) + boar.facing * Rules.BOAR_HALF_LENGTH
	t.check(nose.distance_to(stump) < Rules.STUMP_RADIUS + Rules.BOAR_HALF_WIDTH + 0.6, "it stopped against the stump")
	t.check(boar.is_stunned(), "Crashed counts as stunned")
	evs = until_act(s, BoarBoss.Act.BACKOFF, 200)
	var stunned := float(Kit.of(evs, "boar_stunned").size())
	t.check(stunned == 1.0, "then it is Stunned")
	t.check(not boar.is_stunned(), "until the stun wears off (%.1f s)" % Rules.BOAR_STUN_TIME)
	until_act(s, BoarBoss.Act.IDLE, 60)
	t.check(Kit.flat(boar).distance_to(stump) > Rules.STUMP_RADIUS + Rules.BOAR_HALF_LENGTH,
		"it backs off the stump before going again")
	t.done()


func test_no_run_up_only_bumps_the_stump() -> void:
	print("boar: charging a stump from right beside it only bumps it: no stun, the stump unhurt")
	var stump: Vector2 = Rules.STUMP_SPOTS[0]
	# Its nose a metre short of the stump.
	var gap := Rules.STUMP_RADIUS + Rules.BOAR_HALF_LENGTH + 1.0
	var s := boss_sim([Vector3(stump.x + 3.0, 0, stump.y)], Vector3(stump.x - gap, 0, stump.y), Vector2.RIGHT)
	var boar := boar_of(s)
	var shrine := s.hazard as GroveShrine
	until_act(s, BoarBoss.Act.CHARGE, 150)
	var evs := Kit.run(s, {}, 20)
	t.check(Kit.of(evs, "boar_bump").size() == 1 and Kit.of(evs, "boar_crash").is_empty(), "it bumps the stump")
	t.check(not boar.is_stunned() and shrine.crashes[0] == 0, "neither stunned nor the stump hurt")
	until_act(s, BoarBoss.Act.IDLE, 90)
	t.check(Kit.flat(boar).distance_to(stump) > gap - 1.0 + Rules.BOAR_BACKOFF - 0.1,
		"it backs off, so its next charge has a run-up")
	t.done()


func test_stumps_splinter_after_crashes() -> void:
	print("stumps: solid until they have taken their crashes, then gone for the Round")
	var s := boss_sim([Vector3(0, 0, 5)])
	var shrine := s.hazard as GroveShrine
	var c: Vector2 = Rules.STUMP_SPOTS[2]
	var inside := Vector3(c.x + 0.3, 0, c.y)
	t.check(Vector2(shrine.resolve_solid(inside, 0.5).x, shrine.resolve_solid(inside, 0.5).z).distance_to(c)
		>= Rules.STUMP_RADIUS + 0.5 - 0.001, "a standing stump pushes fighters out")
	var split := false
	for k in Rules.STUMP_CRASHES:
		split = shrine.crash(s, 2, Vector2.UP)
	t.check(split and not shrine.is_standing(2), "it splinters on its last crash")
	t.check(shrine.resolve_solid(inside, 0.5) == inside, "a splintered stump is no longer solid")
	var copy := GroveShrine.new()
	copy.apply_array(shrine.to_array())
	t.check(not copy.is_standing(2) and copy.is_standing(0), "crashes ride the snapshot")
	var lane: Array = shrine.first_stump_on(Vector2(c.x, c.y - 6.0), Vector2(0, 1), 1.0, 20.0)
	t.check(int(lane[1]) != 2, "a charge runs through where it stood")
	t.done()


func test_damage_lands_in_full_only_while_stunned() -> void:
	print("boar: strikes barely scratch it, until it is Stunned")
	var s := boss_sim([Vector3(0, 0, -4.4)], Vector3(0, 0, -7), Vector2(0, 1))
	var boar := boar_of(s)
	boar.rest = 999.0  # it stands still for the test
	var before := boar.health
	var evs := full_swing(s, 1, Vector2(0, -1))
	var hits := Kit.of(evs, "boss_hit")
	t.check(hits.size() == 1, "a Swing reaches it")
	var guarded := before - boar.health
	t.check(guarded > 0.0 and guarded <= Rules.DRAIN_MAX * Rules.BOAR_GUARD_MULT + 0.01,
		"outside a stun, a full Swing deals only %.1f" % guarded)
	t.check(boar.pos.is_equal_approx(Vector3(0, 0, -7)), "and never moves it")
	Kit.run(s, {}, 30)  # the Swing's follow-through
	boar.act = BoarBoss.Act.STUNNED
	boar.act_time = 0.0
	before = boar.health
	evs = full_swing(s, 1, Vector2(0, -1))
	var full := before - boar.health
	t.check(Kit.of(evs, "boss_hit").size() == 1 and bool(Kit.of(evs, "boss_hit")[0]["stun"]), "Stunned, it is struck")
	t.check(full >= Rules.DRAIN_MAX * Rules.BOAR_STUN_DAMAGE_MULT * 0.99, "a full Swing deals %.1f" % full)
	# A Signature (the panda's) and a projectile land in full too.
	before = boar.health
	t.check(s._strike(s.fighters[1], boar, Vector2(0, -1), 0.5, 1.0, 1.0, 1.0, true) == RoundSim.STRUCK,
		"a Signature strike reaches it")
	t.check(is_equal_approx(before - boar.health, Boss.strike_damage(0.5, 1.0)), "in full")
	t.done()


func test_signatures_and_projectiles_reach_it() -> void:
	print("boar: Signatures and projectiles strike it like a fighter, teammates are still spared")
	var s := boss_sim([Vector3(0, 0, -4.2), Vector3(0.0, 0, 3.0)], Vector3(0, 0, -7), Vector2(0, 1),
		["rhino", "tiger"])
	var boar := boar_of(s)
	boar.rest = 999.0
	boar.act = BoarBoss.Act.STUNNED
	var evs := Kit.signature(s, 1, Vector2(0, -1), 40)
	t.check(not Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return int(e["by"]) == 1).is_empty(),
		"the rhino's Iron Wall Charge strikes it")
	t.check(Kit.of(evs, "hit").filter(func(e: Dictionary) -> bool: return int(e["to"]) == 2).is_empty(),
		"and not its teammate")
	var shot := boss_sim([Vector3(0, 0, 1.0)], Vector3(0, 0, -7), Vector2(0, 1), ["tiger"])
	var b2 := boar_of(shot)
	b2.rest = 999.0
	b2.act = BoarBoss.Act.STUNNED
	var tiger: Fighter = shot.fighters[1]
	var hold := Kit.frame(Vector2.ZERO, Vector2(0, -1))
	hold.swing = true
	var ticks := 0
	while not Rules.projectile_ready(tiger.charge, tiger.stat("charge_time")) and ticks < 60:
		shot.step({1: hold})
		ticks += 1
	evs = Kit.run(shot, {1: Kit.frame(Vector2.ZERO, Vector2(0, -1))}, 40)
	t.check(Kit.of(evs, "projectile_cast").size() == 1, "a halfway release fires the projectile")
	t.check(Kit.of(evs, "boss_hit").size() == 1, "which strikes the boar")
	t.done()


func test_boar_skids_to_a_stop_at_the_edge() -> void:
	print("boar: a charge with no stump in the way skids to a stop inside the edge; it never falls off")
	var dir := Vector2.from_angle(deg_to_rad(24.0))
	var s := boss_sim([Vector3(dir.x * 5.0, 0, dir.y * 5.0)], Vector3.ZERO, dir)
	var boar := boar_of(s)
	var radius := s.arena_radius
	until_act(s, BoarBoss.Act.CHARGE, 120)
	t.check(boar.lane_stump == -1, "its lane runs to the edge")
	var furthest := 0.0
	var evs: Array = []
	for k in 120:
		s.step({})
		evs.append_array(s.events)
		furthest = maxf(furthest, (Kit.flat(boar) + boar.facing * Rules.BOAR_HALF_LENGTH).length())
		if boar.act == BoarBoss.Act.IDLE:
			break
	t.check(Kit.of(evs, "boar_skid").size() == 1 and Kit.of(evs, "boar_stop").size() == 1, "it skids, then stops")
	t.check(furthest <= radius - Rules.BOAR_EDGE_MARGIN + 0.01,
		"its nose stays %.2f m inside the rim" % (radius - furthest))
	t.check(furthest > radius - Rules.BOAR_EDGE_MARGIN - 0.5, "having run right up to it")
	t.check(boar.is_in() and boar.speed == 0.0, "still in the arena, at rest")
	var copy := SimState.restore(SimState.capture(s)) as RoundSim
	for k in 200:
		s.step({})
		copy.step({})
	t.check(boar_of(copy).pos.is_equal_approx(boar.pos) and boar_of(copy).act == boar.act,
		"it turns and goes again, the same after a save and restore")
	t.done()


func test_it_speeds_up_as_its_health_drops() -> void:
	print("boar: the lower its health, the shorter its wind-up and the faster its charge")
	var s := boss_sim([Vector3(0, 0, 4)])
	var boar := boar_of(s)
	var slow := [boar.windup_time(), boar.charge_speed()]
	boar.health = boar.max_health * 0.1
	t.check(boar.windup_time() < float(slow[0]) - 0.5, "the wind-up shortens")
	t.check(boar.charge_speed() > float(slow[1]) + 3.0, "the charge quickens")
	t.check(boar.charge_speed() * Rules.DT < 2.0 * Rules.ARCHETYPES["light"]["radius"],
		"never so fast it could skip past a fighter in one tick")
	t.done()


func test_team_wins_when_the_boar_is_defeated() -> void:
	print("boss rush: the team wins when the boar is Defeated")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], "", false, false, 77, false, 3,
		false, false, "boar")
	var s := m.sim
	s.phase = RoundSim.Phase.FIGHT
	var boar := boar_of(s)
	boar.pos = Vector3(0, 0, -4.4)
	(s.fighters[1] as Fighter).pos = Vector3(0, 0, -1.8)
	boar.rest = 999.0
	boar.act = BoarBoss.Act.STUNNED
	boar.health = 5.0
	var hold := Kit.frame(Vector2.ZERO, Vector2(0, -1))
	hold.swing = true
	var evs: Array = []
	for k in 40:
		m.step({1: hold})
		evs.append_array(m.events)
	for k in 10:
		m.step({})
		evs.append_array(m.events)
	t.check(Kit.of(evs, "boss_defeated").size() == 1 and boar.is_defeated(), "the last blow Defeats it")
	t.check(Kit.of(evs, "win").size() == 1 and s.phase == RoundSim.Phase.OVER, "the Round is won")
	t.check(not boar.is_in() and s._combat_targets(s.fighters[1]).find(boar) < 0, "a Defeated boar is struck no more")
	for k in int(Rules.MATCH_OVER_TIME * Rules.TICK_RATE) + 2:
		m.step({})
		evs.append_array(m.events)
	var over := Kit.of(evs, "match_over")
	t.check(over.size() == 1 and String(over[0]["boss"]) == "won" and m.match_winner != MatchSim.NO_ONE,
		"and with it the Match (one Round)")
	t.done()


func test_team_loses_when_the_pool_runs_out() -> void:
	print("boss rush: every Ring-out spends a Stock from the team pool; the team loses when it is spent")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], "", false, false, 78, false, 3,
		false, false, "boar")
	var s := m.sim
	s.phase = RoundSim.Phase.FIGHT
	boar_of(s).rest = 999.0
	var evs: Array = []
	var pools: Array[int] = []
	for k in 2000:
		for id: int in s.fighters:
			var f: Fighter = s.fighters[id]
			if f.state == Fighter.State.NORMAL and f.respawn_protection <= 0.0:
				f.pos = Vector3(s.arena_radius + 2.0, 0, 0)  # walked off the edge
		m.step({})
		evs.append_array(m.events)
		for ev: Dictionary in m.events:
			if String(ev["t"]) == "ringout":
				pools.append(int(ev["pool"]))
		if m.finished:
			break
	t.check(pools.size() == Rules.BOSS_TEAM_STOCKS + 2,
		"%d Ring-outs: one per spare Stock, plus both fighters' last" % pools.size())
	t.check(pools[0] == Rules.BOSS_TEAM_STOCKS - 1 and pools.back() == 0, "the pool counts down to empty (%s)" % str(pools))
	t.check(Kit.of(evs, "respawn").size() == Rules.BOSS_TEAM_STOCKS, "each spent Stock brings a fighter back")
	t.check(Kit.of(evs, "boss_win").size() == 1, "with nobody left, the boar wins")
	var over := Kit.of(evs, "match_over")
	t.check(over.size() == 1 and String(over[0]["boss"]) == "lost" and m.match_winner == MatchSim.NO_ONE,
		"the Match is lost")
	t.done()


func test_one_fighter_left_fights_on_while_another_waits() -> void:
	print("boss rush: a fighter still in keeps the team alive after the pool is spent")
	var s := boss_sim([Vector3(-3, 0, 6), Vector3(3, 0, 6)])
	boar_of(s).rest = 999.0
	s.team_stocks = 0
	(s.fighters[1] as Fighter).pos = Vector3(s.arena_radius + 2.0, 0, 0)
	var evs := Kit.run(s, {}, 150)
	t.check(Kit.of(evs, "ringout").size() == 1 and s.phase == RoundSim.Phase.FIGHT, "the other one fights on")
	t.check(int(s.stocks[1]) == 0, "the rung-out one is out for good")
	t.done()


func test_its_body_is_solid() -> void:
	print("boar: fighters cannot walk through it")
	var s := boss_sim([Vector3(0, 0, -3.0)], Vector3(0, 0, -7), Vector2(0, 1))
	boar_of(s).rest = 999.0
	var f: Fighter = s.fighters[1]
	for k in 60:
		s.step({1: Kit.frame(Vector2(0, -1))})
	var spine := boar_of(s).spine()
	var near := Geometry2D.get_closest_point_to_segment(Kit.flat(f), spine[0], spine[1])
	t.check(Kit.flat(f).distance_to(near) >= Rules.BOAR_HALF_WIDTH + f.stat("radius") - 0.01,
		"walking into it, the fighter stops at its hide")
	t.done()


func test_dodge_passes_through_the_charge() -> void:
	print("boar: a Dodge aside as the charge arrives is not hit")
	var s := boss_sim([Vector3(0, 0, 0)], Vector3(0, 0, -7), Vector2(0, 1))
	var boar := boar_of(s)
	until_act(s, BoarBoss.Act.CHARGE, 120)
	var evs: Array = []
	var dodged := false
	for k in 40:
		var f: Fighter = s.fighters[1]
		var gap := Kit.flat(f).distance_to(Kit.flat(boar)) - Rules.BOAR_HALF_LENGTH - f.stat("radius")
		var input := InputFrame.new()
		if not dodged and gap < 1.2:
			input = Kit.frame(Vector2(1, 0), Vector2(1, 0), true)  # a roll aside
			dodged = true
		s.step({1: input})
		evs.append_array(s.events)
	t.check(dodged and Kit.of(evs, "boar_hit").is_empty(), "rolled clear untouched")
	t.done()


func test_prediction_replay_on_the_boss_arena() -> void:
	print("grove shrine: a fighter's replay among the stumps matches the original")
	var inputs := t.random_inputs(120, 9)
	var hz := Hazard.make("grove_shrine")
	(hz as GroveShrine).crashes[1] = 1
	var radius := float(Rules.BOSSES["boar"]["radius"])
	var server := t.fighter("light", Vector3(9.6 - 1.5, 0, 0.8))
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, radius, hz)
		if i == 39:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	var client_hz := Hazard.make("grove_shrine")
	client_hz.apply_array(hz.to_array())
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, radius, client_hz)
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state, "replayed state equals the original")
	t.done()


func test_bots_bait_the_boar_and_hit_it_while_stunned() -> void:
	print("boss rush bots: they dodge its lane, bait it into stumps and strike it while Stunned")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "", false, false, 91, false, 3,
		false, false, "boar")
	var brains := {1: BotBrain.new(501), 2: BotBrain.new(502)}
	var evs: Array = []
	for k in 90 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		evs.append_array(m.events)
		if m.finished:
			break
	var charges := Kit.of(evs, "boar_charge").size()
	var crashes := Kit.of(evs, "boar_crash").size()
	var rams := Kit.of(evs, "boar_hit").size()
	var full := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e["stun"])).size()
	print("    %d charges, %d crashes, %d fighters rammed, %d strikes while stunned, boar at %.0f / %.0f, %s" % [
		charges, crashes, rams, full, m.sim.boss.health, m.sim.boss.max_health, m.boss_result])
	t.check(charges >= 5, "the boar keeps charging")
	t.check(crashes >= 1, "the bots bait it into a stump")
	t.check(full >= 3, "and strike it while it is Stunned")
	t.check(rams < charges, "they get out of its way more often than not")
	t.done()


func test_grabs_never_hold_the_boar() -> void:
	print("boar: the Frog's tongue, the Bear's hook and the Panda's roll strike it but never hold it")
	for animal: String in ["frog", "bear", "panda"]:
		var s := boss_sim([Vector3(0, 0, -2.0)], Vector3(0, 0, -7), Vector2(0, 1), [animal])
		var boar := boar_of(s)
		boar.rest = 999.0
		boar.act = BoarBoss.Act.STUNNED
		var evs := Kit.signature(s, 1, Vector2(0, -1), 60)
		t.check(not Kit.of(evs, "boss_hit").is_empty(), "%s: its Signature strikes the boar" % animal)
		t.check(boar.pos.is_equal_approx(Vector3(0, 0, -7)) and s._lashed.is_empty() and s._hooked.is_empty()
			and s._carried.is_empty(), "%s: the boar is not moved or held" % animal)
	t.done()


func test_a_player_leaving_spends_nothing_from_the_pool() -> void:
	print("boss rush: a player who leaves is out without spending the team pool; the rest play on")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], "", false, false, 79, false, 3,
		false, false, "boar")
	m.sim.phase = RoundSim.Phase.FIGHT
	var quit := InputFrame.new()
	quit.quit = true
	m.step({2: quit})
	t.check(m.sim.team_stocks == Rules.BOSS_TEAM_STOCKS and int(m.sim.stocks[2]) == 0, "the pool is untouched")
	t.check(not m.finished and m.sim.phase == RoundSim.Phase.FIGHT, "one fighter alone fights on")
	m.step({1: quit})
	t.check(m.finished, "with nobody left the Match ends")
	t.done()


func test_boss_view_builds_from_the_model_or_the_code_model() -> void:
	print("boss view: the boar loads from its .glb with its clips, and falls back to a code model")
	var s := boss_sim([Vector3(0, 0, 4)])
	var snap := s.boss.to_snapshot()
	for kind: String in ["boar", "no_such_boss"]:
		var v := BossView.make(kind)
		t.root.add_child(v)
		snap[0] = kind
		v.update_view(snap, snap, 0.5, Rules.DT)
		for ev: Dictionary in [{"t": "boar_crash", "x": 0.0, "z": 0.0, "fx": 0.0, "fz": 1.0, "split": true},
				{"t": "boss_hit", "dmg": 20.0, "stun": true}]:
			v.on_event(ev)
		v.update_view(snap, snap, 0.5, Rules.DT)
		var glb := v.find_child("AnimationPlayer", true, false) != null
		t.check(glb == (kind == "boar"), "%s: %s" % [kind, "the .glb with its clips" if glb else "the code model"])
		t.check(v.visible, "%s: drawn" % kind)
		v.free()
	t.done()


func test_a_ram_at_zero_balance_is_a_smash() -> void:
	print("boar: a fighter it runs into at zero Balance is Smashed: flung far, no Recovery")
	var s := boss_sim([Vector3(0, 0, 2)])
	var f: Fighter = s.fighters[1]
	f.respawn_protection = 0.0
	until_act(s, BoarBoss.Act.CHARGE, 200)
	var smash := false
	for k in 40:
		f.balance = 0.0  # held drained, as if just hit (no Balance coming back)
		f.since_hit = 0.0
		s.step({})
		var hits := Kit.of(s.events, "boar_hit")
		if not hits.is_empty():
			smash = bool(hits[0]["smash"])
			break
	t.check(smash and f.smashed and f.recovery_time >= Rules.RECOVERY_SPENT, "a Smash, its Recovery gone")
	t.done()


func test_its_grove_crumbles_as_it_weakens() -> void:
	print("boar: as its health falls the Grove's rim crumbles in, never past a Stump")
	var s := boss_sim([Vector3(0, 0, 3)])
	var boar := boar_of(s)
	t.check(is_equal_approx(s.arena_radius, Rules.BOAR_FLOOR[0]), "it starts at %.1f m" % s.arena_radius)
	boar.health = boar.max_health * Rules.BOAR_FLOOR_AT[0] - 1.0
	var evs := Kit.run(s, {}, int((Rules.BOSS_FLOOR_WARN + 4.0) / Rules.DT))
	t.check(is_equal_approx(s.arena_radius, Rules.BOAR_FLOOR[1]), "below %.0f%%: %.1f m" % [Rules.BOAR_FLOOR_AT[0] * 100.0,
		s.arena_radius])
	boar.health = boar.max_health * Rules.BOAR_FLOOR_AT[1] - 1.0
	evs.append_array(Kit.run(s, {}, int((Rules.BOSS_FLOOR_WARN + 4.0) / Rules.DT)))
	t.check(not Kit.of(evs, "boss_floor").is_empty(), "warned")
	t.check(is_equal_approx(s.arena_radius, Rules.BOAR_FLOOR[2]), "then down to %.1f m" % s.arena_radius)
	var far := 0.0
	for p: Vector2 in Rules.STUMP_SPOTS:
		far = maxf(far, p.length() + Rules.STUMP_RADIUS)
	t.check(Rules.BOAR_FLOOR[Rules.BOAR_FLOOR.size() - 1] > far, "every Stump still stands on it (%.1f m out)" % far)
	# A boar standing by the old rim steps in with it.
	var s2 := boss_sim([Vector3(0, 0, 3)], Vector3(0, 0, -(Rules.BOAR_FLOOR[0] - Rules.BOAR_EDGE_MARGIN - Rules.BOAR_HALF_LENGTH)))
	var b2 := boar_of(s2)
	b2.rest = 9999.0
	b2.health = b2.max_health * Rules.BOAR_FLOOR_AT[1] - 1.0
	Kit.run(s2, {}, int((Rules.BOSS_FLOOR_WARN + 8.0) / Rules.DT))
	var nose := Kit.flat(b2).length() + Rules.BOAR_HALF_LENGTH
	t.check(nose < s2.arena_radius, "a boar by the rim steps in (nose %.1f m, floor %.1f m)" % [nose, s2.arena_radius])
	t.done()


## Steps a fighter-less wait: the boar rests forever once its current move is done.
static func hold(s: RoundSim, n: int, inputs: Dictionary = {}) -> Array:
	var out: Array = []
	for k in n:
		s.step(inputs)
		out.append_array(s.events)
		if boar_of(s).act == BoarBoss.Act.IDLE:
			boar_of(s).rest = 9999.0
	return out


func test_its_first_move_is_a_plain_charge() -> void:
	print("boar: whatever its dice say, it opens with a plain charge")
	for seed_value in [1, 2, 3, 4, 5, 6]:
		var s := boss_sim([Vector3(0, 0, 2)])
		s.boss.seed_with(seed_value)
		var evs := until_act(s, BoarBoss.Act.CHARGE, 300)
		t.check(Kit.of(evs, "boar_pound_windup").is_empty() and Kit.of(evs, "boar_feint").is_empty()
			and boar_of(s).act == BoarBoss.Act.CHARGE, "seed %d: a charge" % seed_value)
	t.done()


func test_ground_pound_rolls_a_quake_ring_out() -> void:
	print("boar: a Ground Pound rears up (its Telegraph), slams, and a Quake ring rolls out hitting fighters once")
	var s := boss_sim([Vector3(0, 0, 0), Vector3(6, 0, -7)], Vector3(0, 0, -7))
	var boar := boar_of(s)
	boar._start_pound(s)
	var evs := hold(s, int((Rules.BOAR_POUND_WINDUP - 0.1) / Rules.DT))
	t.check(boar.act == BoarBoss.Act.POUND_WINDUP and Kit.of(evs, "boar_pound").is_empty(), "rearing up, nothing yet")
	evs = hold(s, int(4.0 / Rules.DT))
	t.check(Kit.of(evs, "boar_pound").size() == 1, "then the slam")
	var hits := Kit.of(evs, "boar_ring_hit")
	var on_1 := hits.filter(func(e: Dictionary) -> bool: return int(e["id"]) == 1)
	t.check(on_1.size() == 1 and hits.size() == 2, "each fighter is hit once (%d hits)" % hits.size())
	var f: Fighter = s.fighters[1]
	t.check(f.balance <= Rules.BALANCE_MAX - Rules.BOAR_RING_DRAIN + 0.5, "and loses Balance")
	t.check(boar.rings.is_empty(), "the ring is gone past the floor")
	t.done()


func test_a_dodge_rolled_into_the_ring_clears_it() -> void:
	print("boar: a Dodge rolled in through a Quake ring clears it")
	var s := boss_sim([Vector3(0, 0, 0)], Vector3(0, 0, -7))
	var boar := boar_of(s)
	var f: Fighter = s.fighters[1]
	f.respawn_protection = 0.0
	boar._start_pound(s)
	var hit := false
	var dodged := false
	for k in int(5.0 / Rules.DT):
		var inputs := {}
		var coming := BotBrain._ring_coming(Kit.flat(f), boar)
		if coming != Vector2.ZERO and not dodged:
			inputs[1] = Kit.frame((coming - Kit.flat(f)).normalized(), Vector2.ZERO, true)
			dodged = true
		s.step(inputs)
		if boar.act == BoarBoss.Act.IDLE:
			boar.rest = 9999.0
		hit = hit or not Kit.of(s.events, "boar_ring_hit").is_empty()
	t.check(dodged and not hit, "rolled through it untouched")
	t.done()


func test_rage_pounds_three_rings_a_dodge_apart() -> void:
	print("boar: in its Rage a Ground Pound sends three rings, each a Dodge apart")
	var s := boss_sim([Vector3(0, 0, 3)])
	var boar := boar_of(s)
	boar.raging = true
	boar._start_pound(s)
	var evs := hold(s, int((Rules.BOAR_RAGE_POUND_WINDUP + 0.05) / Rules.DT))
	t.check(boar.rings.size() == Rules.BOAR_RAGE_RINGS, "%d rings" % boar.rings.size())
	t.check(Rules.BOAR_RING_GAP >= Rules.DODGE_COOLDOWN + Rules.DODGE_TIME + 0.15,
		"%.2f s apart, time for the Dodge to come back" % Rules.BOAR_RING_GAP)
	t.done()


func test_a_feint_lurches_then_charges_quickly() -> void:
	print("boar: a Feint ends its wind-up in a short lurch, then a quick second wind-up and the real charge")
	var s := boss_sim([Vector3(0, 0, 2)])
	var boar := boar_of(s)
	boar.moves = 1
	boar._pick_target(s, Rules.BOAR_WINDUP_TIME, true)
	var start := Kit.flat(boar)
	var evs := until_act(s, BoarBoss.Act.FEINT, 300)
	t.check(Kit.of(evs, "boar_charge").is_empty() and boar.act == BoarBoss.Act.FEINT, "no charge: a Feint")
	evs = until_act(s, BoarBoss.Act.WINDUP, 60)
	var lurch := Kit.flat(boar).distance_to(start)
	t.check(lurch > 0.5 and lurch < Rules.BOAR_FEINT_SPEED * Rules.BOAR_FEINT_TIME + 0.1, "a lurch of %.1f m" % lurch)
	t.check(Kit.of(evs, "boar_hit").is_empty(), "that hits nobody")
	t.check(is_equal_approx(boar.windup, Rules.BOAR_FEINT_WINDUP), "then a quick wind-up (%.2f s)" % boar.windup)
	evs = until_act(s, BoarBoss.Act.CHARGE, 120)
	t.check(boar.act == BoarBoss.Act.CHARGE, "and the charge")
	t.done()


func test_its_rage_rampages_and_flings_mud() -> void:
	print("boar: below 30% it Rages: charges in a row, mud flung at every wind-up, mud that slows")
	var s := boss_sim([Vector3(-4, 0, 4), Vector3(4, 0, 4)])
	var boar := boar_of(s)
	boar.moves = 1
	boar.health = boar.max_health * Rules.BOAR_RAGE_AT + 2.0
	var evs := s.events
	boar.take_damage(s, s.fighters[1], 4.0 / Rules.BOAR_GUARD_MULT)
	t.check(boar.raging and not Kit.of(s.events, "boar_rage").is_empty(), "its Rage")
	# No stumps in the way: every charge ends in a skid at the edge.
	(s.hazard as GroveShrine).crashes.fill(Rules.STUMP_CRASHES)
	boar._pick_target(s, Rules.BOAR_WINDUP_TIME)
	evs = []
	var charges := 0
	var stops := 0
	for k in int(14.0 / Rules.DT):
		s.step({})
		evs.append_array(s.events)
		charges += Kit.of(s.events, "boar_charge").size()
		stops += Kit.of(s.events, "boar_stop").size()
		for id: int in s.fighters:
			(s.fighters[id] as Fighter).respawn_protection = 1.0  # nothing lands: only its moves count
		if stops >= Rules.BOAR_RAMPAGE_CHARGES:
			break
	var windups := Kit.of(evs, "boar_windup")
	t.check(charges == Rules.BOAR_RAMPAGE_CHARGES, "a Rampage of %d charges" % charges)
	t.check(windups.size() >= Rules.BOAR_RAMPAGE_CHARGES - 1 and is_equal_approx(float(windups[0]["w"]),
		Rules.BOAR_RAMPAGE_WINDUP), "each after the first wound up in %.2f s" % Rules.BOAR_RAMPAGE_WINDUP)
	t.check(Kit.of(evs, "boar_mud").size() >= Rules.BOAR_RAMPAGE_CHARGES - 1, "mud flung at every wind-up")
	t.check(not boar.mud.is_empty(), "mud on the floor (%d puddles)" % boar.mud.size())
	# A fighter standing in mud is slowed.
	var m: Dictionary = boar.mud[0]
	var f: Fighter = s.fighters[1]
	f.respawn_protection = 0.0
	f.state = Fighter.State.NORMAL
	f.pos = Vector3(float(m["x"]), 0.0, float(m["z"]))
	f.slow_time = 0.0
	boar.rest = 9999.0
	boar.act = BoarBoss.Act.IDLE
	s.step({})
	t.check(f.slow_time > 0.0, "and a fighter in it is slowed")
	t.done()


func test_a_mud_glob_hits_where_it_lands() -> void:
	print("boar: a mud glob lands where its fighter stood: still there, it is hit")
	var s := boss_sim([Vector3(0, 0, 4)])
	var boar := boar_of(s)
	var f: Fighter = s.fighters[1]
	f.respawn_protection = 0.0
	boar.rest = 9999.0
	var ids: Array[int] = [1]
	boar._fling_mud(s, ids)
	var evs := Kit.run(s, {}, int((Rules.BOAR_MUD_FLIGHT + 0.1) / Rules.DT))
	t.check(Kit.of(evs, "boar_mud_hit").size() == 1 and Kit.of(evs, "boar_mud_land").size() == 1, "hit, and mud left")
	t.check(boar.globs.is_empty() and boar.mud.size() == 1, "one puddle")
	t.done()
