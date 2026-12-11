extends RefCounted
## Boss Rush against LAO-9000, the Giant AI (ADR 0014, ADR 0015). Run by
## tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## A Boss Rush Round against the AI, already fighting and resting (it starts
## no Pattern until told): fighter k + 1 at spots[k] (pandas unless animals
## says).
static func ai_sim(spots: Array, animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	var s := RoundSim.new()
	s.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "ai")
	s.boss.seed_with(4321)
	s.twists.seed_with(1)
	for k in spots.size():
		var f: Fighter = s.fighters[k + 1]
		f.pos = spots[k]
		f.respawn_protection = 0.0
	s.phase = RoundSim.Phase.FIGHT
	ai_of(s).rest = 9999.0
	return s


static func ai_of(s: RoundSim) -> AiBoss:
	return s.boss as AiBoss


## Steps n ticks with no input (or `inputs` every tick); every event.
static func run(s: RoundSim, n: int, inputs: Dictionary = {}) -> Array:
	var out: Array = []
	for k in n:
		s.step(inputs)
		out.append_array(s.events)
	return out


## Steps n ticks like run(), but once a Pattern ends the AI rests for good
## (it starts no other), so a test sees only the Pattern it began.
static func run_held(s: RoundSim, n: int, inputs: Dictionary = {}) -> Array:
	var out: Array = []
	for k in n:
		s.step(inputs)
		out.append_array(s.events)
		if ai_of(s).act == AiBoss.Act.IDLE:
			ai_of(s).rest = 9999.0
	return out


## Steps until an event of type `type` (at most n ticks): [ticks taken, events].
static func until_event(s: RoundSim, type: String, n: int, inputs: Dictionary = {}) -> Array:
	var out: Array = []
	for k in n:
		s.step(inputs)
		out.append_array(s.events)
		if not Kit.of(s.events, type).is_empty():
			return [k + 1, out]
	return [n, out]


func test_boss_rush_picks_the_ai_in_the_room() -> void:
	print("ai: the Room's Boss picker takes the team to the Giant AI on its own bigger arena")
	var room := Room.new("LAOS")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_BOSS_RUSH)
	t.check(room.boss_choice == Rules.BOSS_LADDER, "a Room starts on the ladder (%s)" % room.boss_choice)
	room.set_boss("no_such_boss")
	t.check(room.boss_choice == Rules.BOSS_LADDER, "an unknown Boss falls back to the ladder")
	room.set_boss("ai")
	t.check(room.boss_choice == "ai", "the Boss picker chooses the AI")
	t.check(room.start_match().is_empty(), "Boss Rush starts against it")
	var m := room.session.match_sim
	var s := m.sim
	t.check(m.boss_id == "ai" and s.boss is AiBoss and not m.twists_on, "the Match fights the AI, no Twists")
	t.check(s.hazard.arena_id == "server_shrine" and is_equal_approx(s.arena_radius, 18.0),
		"on the Jade Server Shrine (radius %.1f)" % s.arena_radius)
	t.check(s.arena_radius > float(Rules.BOSSES["boar"]["radius"]), "bigger than the boar's Shrine")
	var snap := m.snapshot(1)
	t.check((snap["boss"] as Array).size() == AiBossView.SNAP_SIZE and String((snap["boss"] as Array)[0]) == "ai",
		"the snapshot carries the AI, its shots and sweeps")
	t.check(Room.match_from({"entries": [{"id": 1, "animal": "panda"}], "arena": "random", "twists": false,
		"teams": false, "seed": 1, "mode": Rules.MODE_BOSS_RUSH}).boss_id == Rules.BOSS_ORDER[0],
		"a start without a Boss (an older host) climbs the ladder from the first one")
	t.done()


func test_speech_holds_the_countdown_and_can_be_skipped() -> void:
	print("ai: its opening speech holds the countdown, short, and every player pressing Swing skips it")
	var intro := Rules.ai_speech_time()
	t.check(intro > 8.0 and intro <= 18.0 and Rules.AI_SPEECH.size() >= 4 and Rules.AI_SPEECH.size() <= 6,
		"%d lines in %.1f s" % [Rules.AI_SPEECH.size(), intro])
	t.check(String(Rules.AI_SPEECH[0]["text"]).begins_with("You have all enjoyed the fruits of my labor for far too long."),
		"it opens with the line from the design")
	# Bots alone: the whole speech, then the usual countdown.
	var m := MatchSim.new()
	m.setup([{"id": Rules.BOT_ID_BASE - 1, "animal": "panda"}], "", false, false, 5, false, 3, false, false, "ai")
	t.check(is_equal_approx(m.sim.countdown_time(), Rules.COUNTDOWN + intro), "the countdown waits for the speech")
	t.check(is_equal_approx(float(m.snapshot(1)["cd"]), Rules.COUNTDOWN + intro), "the snapshot says how long")
	var ticks := 0
	while m.sim.phase == RoundSim.Phase.COUNTDOWN and ticks < 2000:
		m.step({})
		ticks += 1
	t.check(absf(float(ticks) * Rules.DT - (Rules.COUNTDOWN + intro)) < 0.05, "bots never skip it (%.2f s)" % (ticks * Rules.DT))
	# Two players: one vote is not enough, both are.
	m = MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], "", false, false, 5, false, 3, false, false, "ai")
	var press := InputFrame.new()
	press.swing = true
	for k in 30:
		m.step({})
	m.step({1: press})
	t.check(m.sim.phase_time < 2.0 and int((m.snapshot(1)["skip"] as Array)[0]) == 1, "one vote of two: it goes on")
	m.step({2: press})
	t.check(Kit.of(m.events, "speech_skip").size() == 1, "the second vote skips it")
	ticks = 0
	while m.sim.phase == RoundSim.Phase.COUNTDOWN and ticks < 2000:
		m.step({})
		ticks += 1
	t.check(absf(float(ticks) * Rules.DT - Rules.COUNTDOWN) < 0.1, "then the usual countdown (%.2f s)" % (ticks * Rules.DT))
	# The boar has no speech.
	var b := MatchSim.new()
	b.setup([{"id": 1, "animal": "panda"}], "", false, false, 5, false, 3, false, false, "boar")
	t.check(is_equal_approx(b.sim.countdown_time(), Rules.COUNTDOWN) and not b.snapshot(1).has("cd"), "the boar has no speech")
	t.done()


func test_every_pattern_is_telegraphed_before_it_fires() -> void:
	print("ai: every Pattern shows its Telegraph first; nothing is fired or live until it ends")
	for phase in [1, 3]:
		for p: int in [AiBoss.Pattern.FAN, AiBoss.Pattern.SPIRAL, AiBoss.Pattern.VOLLEY, AiBoss.Pattern.SCAN,
				AiBoss.Pattern.WALL, AiBoss.Pattern.LOAD, AiBoss.Pattern.LOCK]:
			var s := ai_sim([Vector3(-4, 0, 6), Vector3(4, 0, 6)])
			var ai := ai_of(s)
			ai.phase = phase
			ai.begin_pattern(s, p)
			var name := String(AiBoss.Pattern.keys()[p])
			t.check(ai.act == AiBoss.Act.TELEGRAPH and ai.telegraph >= 0.6, "%s (phase %d): a %.2f s Telegraph" % [name, phase, ai.telegraph])
			var early := ai.shot_count() > 0
			var res := until_event(s, "ai_fire", 200)
			var fire_at := int(res[0])
			var evs: Array = res[1]
			for ev: Dictionary in evs:
				if String(ev["t"]) == "ai_fire":
					break
				if String(ev["t"]) in ["ai_shot_hit", "ai_sweep_hit", "ai_sweep"]:
					early = true
			t.check(absf(float(fire_at) * Rules.DT - ai.telegraph) < Rules.DT * 1.5,
				"%s: fires when its Telegraph ends (%.2f s)" % [name, fire_at * Rules.DT])
			t.check(not early, "%s: no shot or live sweep before then" % name)
			evs.append_array(run(s, 300))
			var acted := ai.shot_count() > 0 or not Kit.of(evs, "ai_sweep").is_empty() or ai._serial > 0
			t.check(acted, "%s: then it fires" % name)
	t.done()


func test_patterns_are_deterministic() -> void:
	print("ai: the same seed and inputs give the same Patterns, shots and sweeps")
	var sums: Array[int] = []
	var kinds: Array[String] = []
	for run_no in 2:
		var s := ai_sim([Vector3(-3, 0, 5), Vector3(3, 0, 5), Vector3(0, 0, 2)])
		ai_of(s).rest = 0.5
		var seen := ""
		for k in 900:
			var inputs := {}
			for id: int in s.fighters:
				inputs[id] = Kit.frame(Vector2.from_angle(float(k + id * 40) * 0.05), Vector2(0, -1))
			s.step(inputs)
			for ev: Dictionary in s.events:
				if String(ev["t"]) == "ai_telegraph":
					seen += "%d," % int(ev["p"])
		sums.append(SimState.checksum(SimState.capture(s)))
		kinds.append(seen)
	t.check(sums[0] == sums[1] and kinds[0] == kinds[1], "two runs agree (Patterns %s)" % kinds[0])
	t.check(kinds[0].split(",").size() >= 5, "and it keeps firing Patterns")
	t.done()


## The Lock-on: one shot at each fighter in play, for that fighter only.
func test_lock_on_locks_on_to_every_fighter() -> void:
	print("ai: its Lock-on fires one homing shot at every fighter, each passing the others")
	var s := ai_sim([Vector3(-5, 0, 4), Vector3(0, 0, 6), Vector3(5, 0, 4)])
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	t.check(ai.targets.size() == 3, "it locks on to all three")
	until_event(s, "ai_fire", 200)
	run(s, int(1.0 / Rules.DT))
	var who: Array[int] = []
	for i in Rules.AI_SHOT_MAX:
		if ai.shot_kind[i] == AiBoss.Shot.LOCK:
			who.append(ai.shot_who[i])
	who.sort()
	t.check(who == [1, 2, 3], "one shot each (%s)" % str(who))
	# Fighter 2 walks into fighter 1's shot: it passes through.
	var s2 := ai_sim([Vector3(-6, 0, 6), Vector3(-2.6, 0, -2)])
	var ai2 := ai_of(s2)
	ai2.begin_pattern(s2, AiBoss.Pattern.LOCK)
	ai2.targets.resize(1)  # only fighter 1 is locked on
	ai2.aims.resize(1)
	var evs := run(s2, 200)
	var hits_on_2 := Kit.of(evs, "ai_shot_hit").filter(func(e: Dictionary) -> bool: return int(e["id"]) == 2)
	t.check(hits_on_2.is_empty(), "a shot locked on to someone else passes a fighter by")
	t.check(Kit.of(evs, "ai_shot_hit").filter(func(e: Dictionary) -> bool: return int(e["id"]) == 1).size() == 1,
		"and hits its own fighter")
	t.done()


## Parries fighter 1 when a shot of its comes within reach; returns the events.
static func parry_run(s: RoundSim, n: int) -> Array:
	var ai := ai_of(s)
	var f: Fighter = s.fighters[1]
	var out: Array = []
	for k in n:
		var inputs := {}
		var p := Vector2(f.pos.x, f.pos.z)
		for i in Rules.AI_SHOT_MAX:
			var kind := ai.shot_kind[i]
			if kind == AiBoss.Shot.FREE or kind >= AiBoss.RETURNING:
				continue
			if p.distance_to(ai.shot_pos[i]) < AiBoss.shot_radius(kind) + f.stat("radius") + ai.shot_vel[i].length() * 0.1 \
					and f.state == Fighter.State.NORMAL:
				inputs[1] = Kit.parry()
		s.step(inputs)
		out.append_array(s.events)
	return out


func test_parry_sends_the_lock_on_back_and_hurts_it() -> void:
	print("ai: a Parried Lock-on shot flies back into the AI and hurts it a lot, even guarded")
	var s := ai_sim([Vector3(0, 0, 4)])
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	var before := ai.health
	var evs := parry_run(s, 240)
	var parries := Kit.of(evs, "ai_parry")
	var back := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("back", false)))
	t.check(parries.size() == 1 and bool(parries[0]["lock"]), "the fighter Parries its shot")
	t.check(back.size() == 1 and is_equal_approx(float(back[0]["dmg"]), Rules.AI_LOCK_RETURN_DAMAGE[0]),
		"it comes back for %.0f damage" % (float(back[0]["dmg"]) if back.size() > 0 else 0.0))
	t.check(is_equal_approx(before - ai.health, Rules.AI_LOCK_RETURN_DAMAGE[0]), "in full, though it was not Overheated")
	t.check(Kit.of(evs, "ai_shot_hit").is_empty() and is_equal_approx((s.fighters[1] as Fighter).balance, Rules.BALANCE_MAX),
		"and the fighter is untouched")
	t.check(ai.act == AiBoss.Act.OVERHEAT and ai.overheat > Rules.AI_OVERHEAT_TIME,
		"every Lock-on shot came back: a longer Overheat (%.1f s)" % ai.overheat)
	# A plain glyph Parried comes back too, for a little.
	var g := ai_sim([Vector3(0, 0, 0)])
	var gai := ai_of(g)
	gai.begin_pattern(g, AiBoss.Pattern.FAN)
	gai.aims[0] = Vector2(0, 1)
	evs = parry_run(g, 150)
	back = Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("back", false)))
	t.check(not back.is_empty() and is_equal_approx(float(back[0]["dmg"]), Rules.AI_RETURN_DAMAGE),
		"a Parried glyph comes back for %.0f" % Rules.AI_RETURN_DAMAGE)
	t.done()


func test_a_missed_lock_on_hits_hard() -> void:
	print("ai: a Lock-on shot not Parried hits hard (Balance and Knockback) but does not Ring out from the middle")
	var s := ai_sim([Vector3(0, 0, 4)])
	var ai := ai_of(s)
	var f: Fighter = s.fighters[1]
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	var res := until_event(s, "ai_shot_hit", 300)
	t.check(Kit.of(res[1], "ai_shot_hit").size() == 1, "its shot hits it")
	t.check(is_equal_approx(f.balance, Rules.BALANCE_MAX - Rules.AI_LOCK_DRAIN), "and drains %.0f Balance" % Rules.AI_LOCK_DRAIN)
	t.check(f.state == Fighter.State.KNOCKBACK and Vector2(f.vel.x, f.vel.z).length() > 6.0, "and knocks it back")
	run(s, 90)
	t.check(f.is_in(), "from the middle it stays on the arena")
	t.check(ai.act == AiBoss.Act.OVERHEAT and is_equal_approx(ai.overheat, Rules.AI_OVERHEAT_TIME),
		"after its Lock-on it Overheats anyway, for the usual time")
	t.done()


func test_dodge_passes_shots_and_sweeps() -> void:
	print("ai: a Dodge passes through its shots and its sweeps")
	var s := ai_sim([Vector3(0, 0, 4)])
	var ai := ai_of(s)
	var f: Fighter = s.fighters[1]
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	var dodged := false
	var evs: Array = []
	for k in 300:
		var inputs := {}
		for i in Rules.AI_SHOT_MAX:
			if ai.shot_kind[i] == AiBoss.Shot.LOCK and not dodged \
					and ai.shot_pos[i].distance_to(Vector2(f.pos.x, f.pos.z)) < 1.6:
				inputs[1] = Kit.frame(Vector2(1, 0), Vector2(1, 0), true)
				dodged = true
		s.step(inputs)
		evs.append_array(s.events)
	t.check(dodged and Kit.of(evs, "ai_shot_hit").is_empty(), "rolled clear of its Lock-on shot")
	t.done()


func test_sweeps_spare_the_gap_and_hit_once() -> void:
	print("ai: a scan line hits a fighter once, but not one standing in its gap")
	var s := ai_sim([Vector3(-12, 0, 2), Vector3(0, 0, 2)])
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.SCAN)
	var sw: Dictionary = ai.sweeps[0]
	var gaps: PackedFloat32Array = sw["gaps"]
	gaps[0] = 0.0  # its gap right where fighter 2 stands
	sw["gaps"] = gaps
	var evs := run_held(s, int(8.0 / Rules.DT))
	var hits := Kit.of(evs, "ai_sweep_hit")
	t.check(hits.filter(func(e: Dictionary) -> bool: return int(e["id"]) == 1).size() == 1, "the fighter in its path: hit once")
	t.check(hits.filter(func(e: Dictionary) -> bool: return int(e["id"]) == 2).is_empty(), "the one in its gap: spared")
	t.check(ai.sweeps.is_empty() and ai.act == AiBoss.Act.IDLE, "it rolls off the edge and the Pattern ends")
	# The wall of output: its lanes are safe, and it is a big Pattern.
	var w := ai_sim([Vector3(0, 0, 4)])
	var wai := ai_of(w)
	wai.phase = 2
	wai.begin_pattern(w, AiBoss.Pattern.WALL)
	var wall: Dictionary = wai.sweeps[0]
	var lanes: PackedFloat32Array = wall["gaps"]
	t.check(lanes.size() == Rules.AI_WALL_LANES * 2 and absf(lanes[0] - lanes[2]) >= Rules.AI_WALL_LANE_APART - 0.01,
		"%d safe lanes, well apart" % (lanes.size() / 2))
	var f: Fighter = w.fighters[1]
	f.pos.x = -lanes[0]  # along the line is -x for a line rolling toward +z
	evs = run(w, int(10.0 / Rules.DT))
	t.check(Kit.of(evs, "ai_sweep_hit").is_empty(), "a fighter in a lane is spared")
	t.check(not Kit.of(evs, "ai_overheat").is_empty(), "after the wall it Overheats")
	# The loading bar turns round it and spares its safe band.
	var l := ai_sim([Vector3(0, 0, 2), Vector3(6, 0, -4)])
	var lai := ai_of(l)
	lai.phase = 3
	lai.begin_pattern(l, AiBoss.Pattern.LOAD)
	var bar: Dictionary = lai.sweeps[0]
	var band: PackedFloat32Array = bar["gaps"]
	band[0] = 24.0  # beyond both fighters
	bar["gaps"] = band
	evs = run_held(l, int(8.0 / Rules.DT))
	hits = Kit.of(evs, "ai_sweep_hit")
	t.check(hits.filter(func(e: Dictionary) -> bool: return int(e["id"]) == 1).size() == 1
		and hits.filter(func(e: Dictionary) -> bool: return int(e["id"]) == 2).size() == 1,
		"the loading bar sweeps both fighters in front of it once each")
	t.done()


func test_overheat_is_the_opening() -> void:
	print("ai: strikes barely scratch it, until it Overheats; then it Reboots and fires again")
	var s := ai_sim([Vector3(0, 0, -Rules.AI_SCREENS_RADIUS + 1.6)])
	var ai := ai_of(s)
	var f: Fighter = s.fighters[1]
	f.facing = Vector2(0, -1)
	var evs := full_swing(s, Vector2(0, -1))
	var guarded := Kit.of(evs, "boss_hit")
	t.check(guarded.size() == 1 and not bool(guarded[0]["stun"]), "a full Swing reaches it")
	var little := float(guarded[0]["dmg"]) if guarded.size() > 0 else 0.0
	run(s, 30)  # its spin's recovery
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	ai.act = AiBoss.Act.FIRE
	ai.fired = ai.targets.size()  # its shots already sent (none in flight)
	s.step({})
	t.check(ai.act == AiBoss.Act.OVERHEAT and ai.is_stunned(), "the big Pattern over: it Overheats")
	evs = full_swing(s, Vector2(0, -1))
	var full := Kit.of(evs, "boss_hit")
	t.check(full.size() == 1 and bool(full[0]["stun"]), "a Swing while it Overheats")
	var big := float(full[0]["dmg"]) if full.size() > 0 else 0.0
	t.check(big > little * 5.0, "does full damage (%.1f, against %.1f guarded)" % [big, little])
	evs = until_event(s, "ai_reboot", int(ai.overheat / Rules.DT) + 2)[1]
	var rebooting := ai.act == AiBoss.Act.REBOOT and not ai.is_stunned()
	var after := run(s, int(Rules.AI_REBOOT_TIME / Rules.DT) + 1)
	t.check(not Kit.of(evs, "ai_reboot").is_empty() and rebooting and ai.act == AiBoss.Act.TELEGRAPH
		and Kit.of(after, "ai_telegraph").size() == 1, "then it Reboots, guarded again, and goes straight on to its next Telegraph")
	t.done()


## A full-charge Swing by fighter 1 along dir: every event of it.
func full_swing(s: RoundSim, dir: Vector2) -> Array:
	var f: Fighter = s.fighters[1]
	var hold := Kit.frame(Vector2.ZERO, dir)
	hold.swing = true
	var out: Array = []
	for k in int(ceilf(f.stat("charge_time") * Rules.TICK_RATE)) + 1:
		s.step({1: hold})
		out.append_array(s.events)
	out.append_array(Kit.run(s, {1: Kit.frame(Vector2.ZERO, dir)}, 3))
	return out


func test_phases_speed_it_up_and_unlock_patterns() -> void:
	print("ai: as its health drops it moves to phase 2 and 3: quicker shots, shorter Telegraphs, new Patterns")
	var s := ai_sim([Vector3(0, 0, 5)])
	var ai := ai_of(s)
	t.check(ai.phase == 1, "it starts in phase 1")
	var evs: Array = []
	ai.take_damage(s, s.fighters[1], ai.max_health * (1.0 - Rules.AI_PHASE_AT[0]) / Rules.AI_GUARD_MULT + 1.0)
	evs.append_array(s.events)
	t.check(ai.phase == 2 and Kit.of(evs, "ai_phase").size() == 1, "below %.0f%%: phase 2" % (Rules.AI_PHASE_AT[0] * 100.0))
	ai.health = ai.max_health * Rules.AI_PHASE_AT[1] - 1.0
	s.events.clear()
	ai.take_damage(s, s.fighters[1], 1.0)
	t.check(ai.phase == 3 and Kit.of(s.events, "ai_phase").size() == 1, "below %.0f%%: phase 3" % (Rules.AI_PHASE_AT[1] * 100.0))
	# Phase 3's fan: quicker glyphs, more waves, a shorter Telegraph.
	var speeds: Array[float] = []
	var tele: Array[float] = []
	var shots: Array[int] = []
	for phase in [1, 3]:
		var p := ai_sim([Vector3(0, 0, 5)])
		var pai := ai_of(p)
		pai.phase = phase
		pai.begin_pattern(p, AiBoss.Pattern.FAN)
		tele.append(pai.telegraph)
		run(p, int((pai.telegraph + 4.0) / Rules.DT))
		speeds.append(pai.shot_vel[0].length())
		shots.append(pai._serial)
	t.check(speeds[1] > speeds[0] * 1.1 and tele[1] < tele[0] and shots[1] > shots[0],
		"phase 3: shots %.1f m/s (from %.1f), Telegraph %.2f s (from %.2f), %d shots (from %d)" % [
			speeds[1], speeds[0], tele[1], tele[0], shots[1], shots[0]])
	# Its choices by phase: the loading bar only in phase 3, the wall from phase 2.
	var seen := {1: {}, 2: {}, 3: {}}
	for phase in [1, 2, 3]:
		var q := ai_sim([Vector3(-3, 0, 5), Vector3(3, 0, 5)])
		var qai := ai_of(q)
		qai.phase = phase
		qai.health = qai.max_health * [1.0, 0.5, 0.2][phase - 1]
		qai.rest = 0.1
		for k in int(150.0 / Rules.DT):
			q.step({})
			for ev: Dictionary in q.events:
				if String(ev["t"]) == "ai_telegraph":
					(seen[phase] as Dictionary)[int(ev["p"])] = true
			for id: int in q.fighters:
				(q.fighters[id] as Fighter).respawn_protection = 1.0  # nothing touches them: only its choices count
	t.check(not (seen[1] as Dictionary).has(AiBoss.Pattern.LOAD) and not (seen[1] as Dictionary).has(AiBoss.Pattern.WALL)
		and (seen[1] as Dictionary).has(AiBoss.Pattern.LOCK), "phase 1: no wall, no loading bar, the Lock-on (%s)" % str(seen[1].keys()))
	t.check((seen[2] as Dictionary).has(AiBoss.Pattern.WALL), "phase 2: the wall of output too (%s)" % str(seen[2].keys()))
	t.check((seen[3] as Dictionary).has(AiBoss.Pattern.LOAD), "phase 3: the loading bar too (%s)" % str(seen[3].keys()))
	t.done()


func test_team_wins_when_the_ai_is_defeated() -> void:
	print("ai: the team wins when the AI is Defeated; its shots vanish")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}], "", false, false, 17, false, 3, false, false, "ai")
	var s := m.sim
	s.phase = RoundSim.Phase.FIGHT
	(s.fighters[1] as Fighter).pos = Vector3(0, 0, 0)
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.SPIRAL)
	for k in 160:
		m.step({})
	t.check(ai.shot_count() > 0, "its shots are flying")
	ai.health = 5.0
	ai.take_damage(s, s.fighters[1], 1000.0)
	t.check(ai.is_defeated() and ai.shot_count() == 0 and ai.sweeps.is_empty(), "Defeated: every shot gone")
	t.check(Kit.of(s.events, "ai_shutdown").size() == 1, "its shutdown starts")
	var evs: Array = []
	var ticks := 0
	while m.boss_result == "" and ticks < 600:
		m.step({})
		evs.append_array(m.events)
		ticks += 1
		if ticks == 30:
			t.check(m.sim.phase == RoundSim.Phase.FIGHT and Kit.of(evs, "win").is_empty(), "the Round waits for it")
	var took := float(ticks) * Rules.DT
	t.check(m.boss_result == "won" and not Kit.of(evs, "win").is_empty(), "then the team wins")
	t.check(took >= Rules.AI_SHUTDOWN_TIME - 0.1 and took <= Rules.AI_SHUTDOWN_TIME + 0.5 and Rules.AI_SHUTDOWN_TIME >= 4.0
		and Rules.AI_SHUTDOWN_TIME <= 6.0, "after its %.1f s shutdown" % took)
	t.done()


func test_team_loses_when_the_pool_runs_out() -> void:
	print("ai: with the pool spent and nobody left, the AI wins")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}], "", false, false, 18, false, 3, false, false, "ai")
	var s := m.sim
	s.phase = RoundSim.Phase.FIGHT
	s.team_stocks = 0
	var f: Fighter = s.fighters[1]
	f.respawn_protection = 0.0
	f.pos = Vector3(0, 0, s.arena_radius + 1.0)
	var evs: Array = []
	for k in 200:
		m.step({})
		evs.append_array(m.events)
		if m.finished:
			break
	t.check(m.boss_result == "lost" and not Kit.of(evs, "boss_win").is_empty(), "the AI wins")
	t.done()


func test_its_body_is_solid() -> void:
	print("ai: fighters cannot walk into it")
	var s := ai_sim([Vector3(0, 0, -5)])
	var f: Fighter = s.fighters[1]
	run(s, 90, {1: Kit.frame(Vector2(0, -1), Vector2(0, -1))})
	var d := Vector2(f.pos.x, f.pos.z).length()
	t.check(d <= Rules.AI_SCREENS_RADIUS - f.stat("radius") + 0.05, "it stops at its screen wall (%.2f m out)" % d)
	# Walking along it, round its end and into its side: still kept out.
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0)]:
		var w := ai_sim([Vector3(dir.x * 6.0, 0, -10.5)])
		var g: Fighter = w.fighters[1]
		var inside := 0
		for k in 240:
			w.step({1: Kit.frame((dir + Vector2(0, -0.8)).normalized(), dir)})
			if AiBoss.in_wall(Vector2(g.pos.x, g.pos.z), g.stat("radius") - 0.05):
				inside += 1
		t.check(inside == 0, "walking into it along its face and round its end, never inside it (%s)" % str(g.pos))
	# Knocked hard into it: it stops there, never through.
	var k2 := ai_sim([Vector3(0, 0, -9.0)])
	var h: Fighter = k2.fighters[1]
	h.launch(Vector3(0, 1.0, -25.0))
	run(k2, 40)
	t.check(Vector2(h.pos.x, h.pos.z).length() < Rules.AI_SCREENS_RADIUS and h.is_in(), "a launch into it stops at it")
	t.done()


func test_shots_stay_in_their_pool() -> void:
	print("ai: its shots live in a fixed pool, freed as they leave the arena")
	var s := ai_sim([Vector3(-6, 0, 6)])
	var ai := ai_of(s)
	ai.phase = 3
	ai.begin_pattern(s, AiBoss.Pattern.SPIRAL)
	var most := 0
	for k in int(12.0 / Rules.DT):
		run_held(s, 1)
		most = maxi(most, ai.shot_count())
	t.check(ai.shot_kind.size() == Rules.AI_SHOT_MAX and most <= Rules.AI_SHOT_MAX,
		"never more than %d in flight (at most %d)" % [Rules.AI_SHOT_MAX, most])
	t.check(ai.shot_count() == 0, "all gone once they leave the arena")
	t.done()


func test_prediction_replay_on_the_ai_arena() -> void:
	print("server shrine: a fighter's replay on the AI's arena matches the original")
	var inputs := t.random_inputs(120, 13)
	var hz := Hazard.make("server_shrine")
	var radius := float(Rules.BOSSES["ai"]["radius"])
	var server := t.fighter("medium", Vector3(radius - 2.0, 0, 0))
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, radius, hz)
		if i == 39:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "medium"
	client.apply_array(snapshot)
	var client_hz := Hazard.make("server_shrine")
	client_hz.apply_array(hz.to_array())
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, radius, client_hz)
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state, "replayed state equals the original")
	t.done()


func test_bots_take_on_the_ai() -> void:
	print("ai bots: they dodge its shots and sweeps, Parry their Lock-on shots and strike it while it Overheats")
	var m := MatchSim.new()
	var entries: Array = []
	var animals := ["tiger", "panda", "crane", "rabbit"]
	for k in 4:
		entries.append({"id": k + 1, "animal": animals[k]})
	m.setup(entries, "", false, false, 77, false, 3, false, false, "ai")
	var brains := {}
	for k in 4:
		brains[k + 1] = BotBrain.new(700 + k)
	var evs: Array = []
	for k in 150 * Rules.TICK_RATE:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		evs.append_array(m.events)
		if m.finished:
			break
	var ai := ai_of(m.sim)
	var patterns := Kit.of(evs, "ai_telegraph").size()
	var locks := Kit.of(evs, "ai_parry").filter(func(e: Dictionary) -> bool: return bool(e["lock"])).size()
	var lock_hits := Kit.of(evs, "ai_shot_hit").filter(func(e: Dictionary) -> bool: return int(e["k"]) == AiBoss.Shot.LOCK).size()
	var heats := Kit.of(evs, "ai_overheat").size()
	var full := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e["stun"])).size()
	var shot_hits := Kit.of(evs, "ai_shot_hit").size()
	var sweep_hits := Kit.of(evs, "ai_sweep_hit").size()
	var shots := ai._serial
	print("    %d Patterns, %d shots (%d hit), %d sweep hits, Lock-on %d Parried / %d hit, %d Overheats, %d strikes in them, AI at %.0f / %.0f (phase %d), %s, pool %d" % [
		patterns, shots, shot_hits, sweep_hits, locks, lock_hits, heats, full, ai.health, ai.max_health, ai.phase,
		m.boss_result, m.sim.team_stocks])
	t.check(patterns >= 12, "it keeps firing Patterns")
	t.check(heats >= 2, "it Overheats after its big ones")
	t.check(locks >= 2, "the bots Parry their Lock-on shots")
	t.check(full >= 5, "and strike it while it Overheats")
	t.check(shot_hits * 3 < shots, "most shots miss them (they get out of the way)")
	t.check(ai.health < ai.max_health * 0.85, "they wear it down")
	var unplugs := Kit.of(evs, "ai_unplug").size()
	var outs := Kit.of(evs, "ai_power_out").size()
	var parts := Kit.of(evs, "ai_part_hit").size()
	var closed := Kit.of(evs, "ai_ad_close").size()
	var ads := Kit.of(evs, "ai_ads").size()
	print("    plugs pulled %d, power outs %d, Part hits %d (%d broken), ads %d popped / %d closed" % [unplugs, outs, parts,
		Kit.of(evs, "ai_part_break").size(), ads, closed])
	t.check(unplugs >= 2 and outs >= 1, "one bot pulls its plugs while another covers: its power goes out")
	t.check(parts >= 3, "a bot strikes its Parts")
	t.check(ads == 0 or closed >= 1, "they close its ads")
	t.done()


func test_boss_view_draws_the_ai() -> void:
	print("boss view: the AI's code model, its shots, sweeps and Telegraphs build and update")
	var s := ai_sim([Vector3(-4, 0, 5), Vector3(4, 0, 5)])
	var ai := ai_of(s)
	var v := BossView.make("ai")
	t.root.add_child(v)
	for p: int in [AiBoss.Pattern.SPIRAL, AiBoss.Pattern.WALL, AiBoss.Pattern.LOCK, AiBoss.Pattern.LOAD]:
		ai.begin_pattern(s, p)
		for k in 80:
			var a := ai.to_snapshot()
			s.step({})
			for ev: Dictionary in s.events:
				v.on_event(ev)
			v.update_view(a, ai.to_snapshot(), 0.5, Rules.DT)
		ai.act = AiBoss.Act.IDLE
		ai.sweeps.clear()
	ai.act = AiBoss.Act.OVERHEAT
	v.update_view(ai.to_snapshot(), ai.to_snapshot(), 0.5, Rules.DT)
	t.check(v.visible and v.get_child_count() > 3, "drawn")
	t.check(v is AiBossView, "by its own view")
	v.free()
	t.done()


## The moments of every Taunt in evs, in order.
static func taunts_of(evs: Array) -> Array[String]:
	var out: Array[String] = []
	for ev: Dictionary in Kit.of(evs, "ai_taunt"):
		out.append(String(ev["m"]))
	return out


func test_phase_interludes_taunt_and_keep_play_going() -> void:
	print("ai: a new phase opens with a short Interlude: a Taunt typed while a light, telegraphed sprinkle keeps going")
	var s := ai_sim([Vector3(-4, 0, 5), Vector3(4, 0, 5)])
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.FAN)
	run(s, 10)
	ai.take_damage(s, s.fighters[1], ai.max_health * (1.0 - Rules.AI_PHASE_AT[0]) / Rules.AI_GUARD_MULT + 1.0)
	t.check(ai.phase == 2 and ai.act == AiBoss.Act.TELEGRAPH, "phase 2 in the middle of a Telegraph: the fan goes on")
	var res := until_event(s, "ai_interlude", 400)
	var evs: Array = res[1]
	t.check(ai.act == AiBoss.Act.INTERLUDE and not Kit.of(evs, "ai_fire").is_empty(), "once the fan is fired: its Interlude")
	var said := Kit.of(evs, "ai_taunt").filter(func(e: Dictionary) -> bool: return String(e["m"]) == "phase2")
	var line := Rules.ai_taunt_text("phase2", int(said[0]["n"]), "", 4) if said.size() == 1 else ""
	t.check(line != "" and String(ai.taunt[0]) == "phase2", "with its phase 2 Taunt: \"%s\"" % line)
	t.check(Rules.AI_INTERLUDE_TIME >= 1.5 and Rules.AI_INTERLUDE_TIME <= 2.5, "short (%.1f s)" % Rules.AI_INTERLUDE_TIME)
	# Its sprinkle: nothing during its own Telegraph, then a light one.
	var serial := ai._serial
	run(s, int(Rules.AI_INTERLUDE_WARN / Rules.DT) - 1)
	t.check(ai._serial == serial and ai.act == AiBoss.Act.INTERLUDE, "nothing fired in its first %.1f s (its Telegraph)" % Rules.AI_INTERLUDE_WARN)
	var ticks := int(Rules.AI_INTERLUDE_WARN / Rules.DT) - 1
	evs = []
	while ai.act == AiBoss.Act.INTERLUDE and ticks < 200:
		s.step({})
		evs.append_array(s.events)
		ticks += 1
	var sprinkled := ai._serial - serial
	t.check(sprinkled > 0 and sprinkled <= Rules.AI_INTERLUDE_SHOTS * 4, "then a light sprinkle (%d glyphs)" % sprinkled)
	t.check(absf(float(ticks) * Rules.DT - Rules.AI_INTERLUDE_TIME) < Rules.DT * 1.5 and ai.act == AiBoss.Act.TELEGRAPH
		and Kit.of(evs, "ai_telegraph").size() == 1, "and after %.1f s its next Pattern's Telegraph" % (ticks * Rules.DT))
	# Phase 3 reached during an Overheat: the opening is not cut short.
	var o := ai_sim([Vector3(0, 0, 4)])
	var oai := ai_of(o)
	oai.phase = 2
	oai.health = oai.max_health * 0.5
	oai.begin_pattern(o, AiBoss.Pattern.LOCK)
	oai.act = AiBoss.Act.FIRE
	oai.fired = oai.targets.size() * oai.lock_each
	o.step({})
	t.check(oai.act == AiBoss.Act.OVERHEAT, "Overheated")
	oai.take_damage(o, o.fighters[1], oai.health - oai.max_health * Rules.AI_PHASE_AT[1] + 1.0)
	t.check(oai.phase == 3 and oai.act == AiBoss.Act.OVERHEAT, "phase 3 while it Overheats: it stays Overheated")
	evs = until_event(o, "ai_interlude", 400)[1]
	var order := taunts_of(evs)
	t.check(not Kit.of(evs, "ai_reboot").is_empty() and order.has("reboot") and order.back() == "phase3",
		"the Interlude comes after its Reboot (%s)" % str(order))
	t.done()


func test_taunts_are_deterministic_and_resolve() -> void:
	print("ai: two runs of the same fight say the same Taunts, every one a real line")
	var said: Array[String] = []
	var heard := 0
	for run_no in 2:
		var m := MatchSim.new()
		var entries: Array = []
		var animals := ["panda", "duck", "tiger", "rabbit"]
		for k in 4:
			entries.append({"id": k + 1, "animal": animals[k]})
		m.setup(entries, "", false, false, 91, false, 3, false, false, "ai")
		var brains := {}
		for k in 4:
			brains[k + 1] = BotBrain.new(900 + k)
		var seen := ""
		for k in 100 * Rules.TICK_RATE:
			var inputs := {}
			for id: int in brains:
				inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
			m.step(inputs)
			for ev: Dictionary in m.events:
				if String(ev["t"]) != "ai_taunt":
					continue
				seen += "%s:%d;" % [String(ev["m"]), int(ev["n"])]
				if Rules.ai_taunt_text(String(ev["m"]), int(ev["n"]), String(ev["a"]), int(ev["pool"])) != "":
					heard += 1
			if m.finished:
				break
		said.append(seen)
	var count := said[0].count(";")
	t.check(said[0] == said[1] and count >= 4, "the same %d Taunts both times (%s)" % [count, said[0].left(120)])
	t.check(heard == count * 2, "every one names a line that exists")
	t.done()


func test_taunts_at_their_moments() -> void:
	print("ai: it taunts a Lock-on hit, an Overheat, a Reboot, a Ring-out, the last Stock, low health and both defeats")
	var s := ai_sim([Vector3(0, 0, 4)], ["panda"])
	var ai := ai_of(s)
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	var evs: Array = until_event(s, "ai_reboot", 600)[1]
	var order := taunts_of(evs)
	t.check(order.size() >= 2 and (order[0] == "lock_hit" or order[0] == "panda"), "its Lock-on hits: a Taunt (%s)" % str(order))
	t.check(order.has("overheat") and order.back() == "reboot", "an Overheat and a Reboot too")
	var p := ai_sim([Vector3(0, 0, 4)], ["duck"])
	ai_of(p).begin_pattern(p, AiBoss.Pattern.LOCK)
	order = taunts_of(parry_run(p, 240))
	t.check(order.size() >= 1 and (order[0] == "parry_lock" or order[0] == "duck"), "its Lock-on Parried back (%s)" % str(order))
	# Ring-outs: the pool paying, its last Stock, and nobody left.
	for pool in [3, 1, 0]:
		var r := ai_sim([Vector3(0, 0, 4)], ["tiger"])
		r.team_stocks = pool
		var f: Fighter = r.fighters[1]
		f.pos = Vector3(0, 0, r.arena_radius + 1.0)
		order = taunts_of(until_event(r, "ringout", 300)[1])
		var want: Array = [["ringout", "stock", "tiger"], ["pool_out"], ["wiped"]][[3, 1, 0].find(pool)]
		t.check(not order.is_empty() and want.has(order.back()) and order.size() <= 2,
			"a Ring-out with %d Stocks in the pool: %s" % [pool, str(order)])
	# Low health, then its defeat.
	var d := ai_sim([Vector3(0, 0, 4)])
	var dai := ai_of(d)
	dai.health = dai.max_health * (Rules.AI_LOW_HEALTH + 0.01)
	dai.take_damage(d, d.fighters[1], dai.max_health * 0.02 / Rules.AI_GUARD_MULT)
	order = taunts_of(d.events)
	t.check(order.has("low"), "low on health (%s)" % str(order))
	d.events.clear()
	dai.take_damage(d, d.fighters[1], 99999.0)
	t.check(taunts_of(d.events) == ["defeat"], "and Defeated: a last line")
	t.done()


func test_taunt_lines_fit() -> void:
	print("ai: several lines for every moment, short enough for its terminal, one for every animal")
	var longest := ""
	for animal: String in Rules.ANIMALS:
		var title := String(Rules.ANIMALS[animal]["title"])
		if title.length() > longest.length():
			longest = animal
	var worst := 0
	for m: String in Rules.AI_TAUNTS:
		var lines: Array = Rules.AI_TAUNTS[m]
		t.check(lines.size() >= 3, "%s: %d lines" % [m, lines.size()])
		for n in lines.size():
			worst = maxi(worst, Rules.ai_taunt_text(m, n, longest, 4).length())
	for animal: String in Rules.ANIMALS:
		t.check(Rules.AI_TAUNTS_ANIMAL.has(animal), "a line about %s" % animal)
	for animal: String in Rules.AI_TAUNTS_ANIMAL:
		for n in (Rules.AI_TAUNTS_ANIMAL[animal] as Array).size():
			worst = maxi(worst, Rules.ai_taunt_text(animal, n, animal, 4).length())
	t.check(worst <= 64, "the longest is %d characters" % worst)
	for m: String in ["phase2", "phase3", "ringout", "stock", "pool_out", "lock_hit", "parry_lock", "overheat", "reboot",
			"low", "defeat", "wiped"]:
		t.check(Rules.AI_TAUNTS.has(m), "it has lines for %s" % m)
	t.check(not Rules.ai_taunt_text("overheat", 0, "", 4).contains("{"), "placeholders are filled in")
	t.done()


func test_faster_shots_leave_room() -> void:
	print("ai: its shots and sweeps are quicker, but every gap is still passable")
	var heavy: Dictionary = Rules.ARCHETYPES["heavy"]
	var medium: Dictionary = Rules.ARCHETYPES["medium"]
	var hr := float(heavy["radius"])
	var hs := float(heavy["speed"])
	var top := Rules.AI_PHASE_SPEED[2]
	t.check(Rules.AI_GLYPH_SPEED >= 6.0 and Rules.AI_COMMAND_SPEED >= 11.0 and Rules.AI_LOCK_SPEED >= 7.5,
		"quicker: glyphs %.1f, commands %.1f, Lock-on %.1f m/s" % [Rules.AI_GLYPH_SPEED, Rules.AI_COMMAND_SPEED, Rules.AI_LOCK_SPEED])
	for g: Array in [["scan gap", Rules.AI_SCAN_GAP], ["wall lane", Rules.AI_WALL_LANE], ["loading bar's band", Rules.AI_LOAD_GAP]]:
		t.check(float(g[1]) - 2.0 * hr >= 2.0, "a %s leaves %.1f m of room round a heavy fighter" % [g[0], float(g[1]) - 2.0 * hr])
	var pass_time := (2.0 * Rules.AI_SCAN_HALF + 2.0 * hr) / (Rules.AI_SCAN_SPEED * top + Rules.DODGE_SPEED)
	t.check(pass_time <= Rules.DODGE_TIME * 0.6, "a Dodge into a phase 3 scan line is through it in %.2f s" % pass_time)
	var step := deg_to_rad(Rules.AI_FAN_SPREAD_DEG) / float(Rules.AI_FAN_SHOTS - 1)
	var between := 2.0 * Rules.AI_BOT_RANGE * sin(step * 0.5) - 2.0 * Rules.AI_GLYPH_RADIUS
	t.check(between >= 2.0 * float(medium["radius"]), "a fan leaves %.2f m between glyphs at %.0f m" % [between, Rules.AI_BOT_RANGE])
	var volley := Rules.AI_VOLLEY_LOCK * Rules.AI_PHASE_TELEGRAPH[2] + (Rules.AI_BOT_RANGE - Rules.AI_MUZZLE_OUT) / (Rules.AI_COMMAND_SPEED * top)
	t.check(volley * hs >= Rules.AI_COMMAND_RADIUS + hr + 0.3, "a heavy fighter steps out of a locked volley (%.2f s)" % volley)
	var wall_at := Rules.AI_WALL_TELEGRAPH * Rules.AI_PHASE_TELEGRAPH[2] + (Rules.AI_BOT_RANGE
		- hr) / (Rules.AI_WALL_SPEED * top)
	t.check(wall_at >= 2.6, "the wall reaches a fighter %.0f m out after %.1f s, time to find a lane" % [Rules.AI_BOT_RANGE, wall_at])
	# In the simulation: a Dodge through a phase 3 scan line.
	var s := ai_sim([Vector3(0, 0, 2)])
	var ai := ai_of(s)
	ai.phase = 3
	ai.begin_pattern(s, AiBoss.Pattern.SCAN)
	ai.sweeps.resize(1)  # only the line from its screen
	var sw: Dictionary = ai.sweeps[0]
	var gaps: PackedFloat32Array = sw["gaps"]
	gaps[0] = 12.0
	sw["gaps"] = gaps
	var f: Fighter = s.fighters[1]
	var dodged := false
	var evs: Array = []
	for k in int(6.0 / Rules.DT):
		var inputs := {}
		var n: Vector2 = sw["n"]
		var ahead := Vector2(f.pos.x, f.pos.z).dot(n) - float(sw["at"]) - float(sw["half"]) - f.stat("radius")
		if not dodged and float(sw["warn"]) <= 0.0 and ahead < float(sw["speed"]) * Rules.DT * 2.5:
			inputs[1] = Kit.frame(-n, -n, true)
			dodged = true
		evs.append_array(run_held(s, 1, inputs))
	t.check(dodged and Kit.of(evs, "ai_sweep_hit").is_empty(), "rolled through it untouched")
	t.done()


func test_no_long_breaks() -> void:
	print("ai: short rests; outside an Overheat there is never long with nothing to read or dodge")
	t.check(Rules.AI_PHASE_REST.max() <= 0.5 and Rules.AI_FIRST_REST <= 1.0 and Rules.AI_REBOOT_TIME <= 1.0,
		"rests %s, first %.1f s, Reboot %.1f s" % [str(Rules.AI_PHASE_REST), Rules.AI_FIRST_REST, Rules.AI_REBOOT_TIME])
	t.check(Rules.AI_OVERHEAT_TIME >= 3.5 and Rules.AI_OVERHEAT_TIME + Rules.AI_OVERHEAT_BONUS >= 5.0,
		"an Overheat is still an opening (%.1f s, %.1f s if every Lock-on came back)" % [Rules.AI_OVERHEAT_TIME,
			Rules.AI_OVERHEAT_TIME + Rules.AI_OVERHEAT_BONUS])
	var m := MatchSim.new()
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": ["crane", "bear", "monkey", "frog"][k]})
	m.setup(entries, "", false, false, 55, false, 3, false, false, "ai")
	var brains := {}
	for k in 4:
		brains[k + 1] = BotBrain.new(500 + k)
	var quiet := 0.0
	var most := 0.0
	var fight := 0.0
	var interludes := 0
	while fight < 120.0 and not m.finished:
		var inputs := {}
		for id: int in brains:
			inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
		m.step(inputs)
		interludes += Kit.of(m.events, "ai_interlude").size()
		if m.sim.phase != RoundSim.Phase.FIGHT:
			continue
		fight += Rules.DT
		var ai := ai_of(m.sim)
		var calm := ai.act in [AiBoss.Act.IDLE, AiBoss.Act.REBOOT] and ai.shot_count() == 0 and ai.sweeps.is_empty()
		quiet = quiet + Rules.DT if calm else 0.0
		most = maxf(most, quiet)
	t.check(most <= 1.0 + Rules.DT, "in %.0f s of a 4-bot fight, at most %.2f s with nothing on" % [fight, most])
	t.check(interludes >= 1, "and its phase Interludes come along (%d)" % interludes)
	t.done()


func test_lock_on_fires_on_a_beat_more_every_phase() -> void:
	print("ai: its Lock-on fires on a beat, more shots at each fighter every phase (1, 3, 5, then 10 in its Rage)")
	for phase in [1, 2, 3, Rules.AI_RAGE_PHASE]:
		var s := ai_sim([Vector3(-4, 0, 4), Vector3(4, 0, 4)])
		var ai := ai_of(s)
		ai.phase = phase
		ai.begin_pattern(s, AiBoss.Pattern.LOCK)
		var each: int = Rules.AI_LOCK_SHOTS[phase - 1]
		t.check(ai.lock_each == each, "phase %d: %d shots at each" % [phase, each])
		until_event(s, "ai_fire", 300)
		var fired_at := {}  # serial -> tick
		var who := {1: 0, 2: 0}
		var tick := 0
		while ai.act == AiBoss.Act.FIRE and tick < 1200:
			for i in Rules.AI_SHOT_MAX:
				if ai.shot_kind[i] == AiBoss.Shot.LOCK and not fired_at.has(ai.shot_serial[i]):
					fired_at[ai.shot_serial[i]] = tick
					who[ai.shot_who[i]] = int(who[ai.shot_who[i]]) + 1
			for id: int in s.fighters:
				(s.fighters[id] as Fighter).respawn_protection = 1.0  # only its firing counts here
			s.step({})
			tick += 1
		t.check(int(who[1]) == each and int(who[2]) == each, "phase %d: %d and %d shots" % [phase, who[1], who[2]])
		if each > 1:
			var ticks: Array = fired_at.values()
			ticks.sort()
			var beat := float(ticks[2] - ticks[0]) * Rules.DT
			t.check(absf(beat - Rules.AI_LOCK_BEAT[phase - 1]) < Rules.DT * 1.5,
				"phase %d: one at each every %.2f s" % [phase, beat])
	t.done()


func test_parrying_every_lock_on_shot_sends_them_all_back() -> void:
	print("ai: Parrying each Lock-on shot in turn sends every one back, for a longer Overheat")
	var s := ai_sim([Vector3(0, 0, 4)])
	var ai := ai_of(s)
	ai.phase = 3
	ai.health = ai.max_health * 0.3
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	var before := ai.health
	var evs: Array = []
	for k in 600:
		evs.append_array(parry_run(s, 1))
		if ai.act == AiBoss.Act.OVERHEAT:
			break
	evs.append_array(run(s, int(1.5 / Rules.DT)))  # the last ones fly home (it is still Overheated)
	var back := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("lock", false)))
	t.check(Kit.of(evs, "ai_shot_hit").is_empty(), "no shot gets through")
	t.check(back.size() == Rules.AI_LOCK_SHOTS[2], "all %d come back (%d)" % [Rules.AI_LOCK_SHOTS[2], back.size()])
	t.check(is_equal_approx(before - ai.health, Rules.AI_LOCK_RETURN_DAMAGE[2] * Rules.AI_LOCK_SHOTS[2]),
		"for %.0f each" % Rules.AI_LOCK_RETURN_DAMAGE[2])
	t.check(ai.act == AiBoss.Act.OVERHEAT and ai.overheat > Rules.AI_OVERHEAT_TIME, "a perfect Lock-on: the longer Overheat")
	t.done()


func test_its_rage_opens_with_the_big_lock_on() -> void:
	print("ai: below 20% of its health it Rages: an Interlude, then straight into a 10-shot Lock-on")
	var s := ai_sim([Vector3(-3, 0, 5), Vector3(3, 0, 5)])
	var ai := ai_of(s)
	ai.phase = 3
	ai.health = ai.max_health * Rules.AI_PHASE_AT[2] + 1.0
	ai.rest = 0.1
	ai.take_damage(s, s.fighters[1], 2.0 / Rules.AI_GUARD_MULT)
	t.check(ai.phase == Rules.AI_RAGE_PHASE and ai.is_raging(), "Rage (phase %d)" % ai.phase)
	var evs: Array = until_event(s, "ai_telegraph", 600)[1]
	t.check(not Kit.of(evs, "ai_interlude").is_empty(), "after its Interlude")
	var said := Kit.of(evs, "ai_taunt").filter(func(e: Dictionary) -> bool: return String(e["m"]) == "phase4")
	t.check(said.size() == 1, "with a Rage Taunt")
	var tel := Kit.of(evs, "ai_telegraph")
	t.check(not tel.is_empty() and int(tel[0]["p"]) == AiBoss.Pattern.LOCK and int(tel[0]["n"]) == Rules.AI_LOCK_SHOTS[3],
		"its first Pattern is the Lock-on, %d at each" % Rules.AI_LOCK_SHOTS[3])
	t.done()


func test_a_hit_at_zero_balance_is_a_smash() -> void:
	print("ai: its hit on a fighter already at zero Balance is a Smash: flung far, no Recovery")
	var speeds: Array[float] = []
	var smashed: Array[bool] = []
	for balance in [Rules.BALANCE_MAX, 0.0]:
		var s := ai_sim([Vector3(0, 0, 0)])
		var ai := ai_of(s)
		var f: Fighter = s.fighters[1]
		ai.begin_pattern(s, AiBoss.Pattern.LOCK)
		var hit: Array = []
		for k in 400:
			f.balance = balance  # held there, as if just hit (no Balance coming back)
			f.since_hit = 0.0
			s.step({})
			hit = Kit.of(s.events, "ai_shot_hit")
			if not hit.is_empty():
				break
		speeds.append(Vector2(f.vel.x, f.vel.z).length())
		smashed.append(hit.size() == 1 and bool(hit[0]["smash"]) and f.recovery_time >= Rules.RECOVERY_SPENT)
	t.check(not smashed[0] and smashed[1], "steady: a hard hit; at zero: a Smash")
	t.check(speeds[1] > speeds[0] * 1.5, "flung %.1f m/s (steady %.1f)" % [speeds[1], speeds[0]])
	# Two missed Lock-on shots drain a fighter: the next is a Smash.
	t.check(Rules.AI_LOCK_DRAIN * 2.0 >= Rules.BALANCE_MAX, "two misses drain all %.0f Balance" % Rules.BALANCE_MAX)
	t.done()


func test_a_lock_on_shot_passes_a_fighter_still_flying() -> void:
	print("ai: a Lock-on shot passes its fighter while it is still flying from a hit, so misses do not chain")
	var landed: Array[bool] = []
	for flying in [false, true]:
		var s := ai_sim([Vector3(0, 0, 4)])
		var ai := ai_of(s)
		var f: Fighter = s.fighters[1]
		if flying:
			f.launch(Vector3(10.0, 0.0, 0.0))  # sliding off from a hit, on the floor
		ai._spawn(AiBoss.Shot.LOCK, Vector2(f.pos.x, f.pos.z - 0.3), Vector2(0, 8), 1)
		var evs := run(s, 3)
		t.check(not flying or f.state == Fighter.State.KNOCKBACK, "still sliding as the shot passes")
		landed.append(not Kit.of(evs, "ai_shot_hit").is_empty())
	t.check(landed[0], "on its feet it is hit")
	t.check(not landed[1], "flying from a hit, the shot passes it")
	t.done()


func test_its_floor_is_deleted_phase_by_phase() -> void:
	print("ai: each phase deletes a ring of its floor: warned, then the rim crumbles in")
	var s := ai_sim([Vector3(0, 0, 0), Vector3(0, 0, (Rules.AI_FLOOR[0] + Rules.AI_FLOOR[1]) * 0.5)])
	var ai := ai_of(s)
	t.check(is_equal_approx(s.arena_radius, Rules.AI_FLOOR[0]), "it starts at %.1f m" % s.arena_radius)
	ai.take_damage(s, s.fighters[1], ai.max_health * (1.0 - Rules.AI_PHASE_AT[0]) / Rules.AI_GUARD_MULT + 1.0)
	var evs := run(s, 1)
	var warn := Kit.of(evs, "boss_floor")
	t.check(warn.size() == 1 and is_equal_approx(float(warn[0]["r"]), Rules.AI_FLOOR[1]), "phase 2: a warning")
	run(s, int(Rules.BOSS_FLOOR_WARN / Rules.DT) - 2)
	t.check(is_equal_approx(s.arena_radius, Rules.AI_FLOOR[0]), "nothing goes during the warning")
	var shrink := (Rules.AI_FLOOR[0] - Rules.AI_FLOOR[1]) / Rules.BOSS_FLOOR_SHRINK_SPEED
	evs = run(s, int((shrink + 2.0) / Rules.DT))
	t.check(is_equal_approx(s.arena_radius, Rules.AI_FLOOR[1]), "then it crumbles in to %.1f m" % s.arena_radius)
	t.check(not Kit.of(evs, "ringout").filter(func(e: Dictionary) -> bool: return int(e["id"]) == 2).is_empty(),
		"a fighter left out at the old rim falls")
	t.check((s.fighters[1] as Fighter).is_in(), "the one in the middle stands")
	t.check(Rules.AI_FLOOR.size() == Rules.AI_RAGE_PHASE and Rules.AI_FLOOR[Rules.AI_RAGE_PHASE - 1]
		>= Rules.AI_SCREENS_RADIUS and Rules.AI_FLOOR[Rules.AI_RAGE_PHASE - 1]
		> Rules.BOSS_SPAWN_Z + 3.0, "its last floor still holds it and the spawns")
	t.done()


func test_a_lock_on_keeps_its_numbers_through_a_new_phase() -> void:
	print("ai: a Lock-on keeps its shots, beat and damage when a phase starts in the middle of it")
	var s := ai_sim([Vector3(0, 0, 4)])
	var ai := ai_of(s)
	ai.phase = 3
	ai.health = ai.max_health * Rules.AI_PHASE_AT[2] + 5.0
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	until_event(s, "ai_fire", 300)
	ai.take_damage(s, s.fighters[1], 10.0 / Rules.AI_GUARD_MULT)
	t.check(ai.is_raging(), "Rage, mid-Lock-on")
	t.check(ai.lock_each == Rules.AI_LOCK_SHOTS[2] and is_equal_approx(ai.lock_beat, Rules.AI_LOCK_BEAT[2])
		and is_equal_approx(ai.lock_damage, Rules.AI_LOCK_RETURN_DAMAGE[2]), "still phase 3's Lock-on")
	for k in 600:
		s.step({})
		if ai.act == AiBoss.Act.OVERHEAT:
			break
	t.check(ai.act == AiBoss.Act.OVERHEAT and ai.lock_sent == Rules.AI_LOCK_SHOTS[2], "%d shots, as it began" % ai.lock_sent)
	t.done()


func test_the_loading_bar_band_stays_on_the_floor() -> void:
	print("ai: the loading bar's safe band stays on the floor all along its turn, even on Rage's small floor")
	for phase in [3, Rules.AI_RAGE_PHASE]:
		var s := ai_sim([Vector3(0, 0, 4)])
		var ai := ai_of(s)
		ai.phase = phase
		s.arena_radius = Rules.AI_FLOOR[phase - 1]
		var side := sqrt(s.arena_radius * s.arena_radius - ai.face_floor().length_squared())
		var worst := 0.0
		for k in 40:
			ai.sweeps.clear()
			ai._add_load(s, 1.0)
			var gaps: PackedFloat32Array = ai.sweeps[0]["gaps"]
			worst = maxf(worst, gaps[0] + gaps[1])
		t.check(worst <= side + 0.01, "phase %d: band out to %.1f m, the floor %.1f m to its side" % [phase, worst, side])
	t.done()


func test_its_floors_start_at_its_arena() -> void:
	print("ai and boar: each Boss's first floor is its arena's radius, so nothing crumbles at the start")
	t.check(is_equal_approx(Rules.AI_FLOOR[0], float(Rules.BOSSES["ai"]["radius"])), "the AI's")
	t.check(is_equal_approx(Rules.BOAR_FLOOR[0], float(Rules.BOSSES["boar"]["radius"])), "the boar's")
	t.done()
