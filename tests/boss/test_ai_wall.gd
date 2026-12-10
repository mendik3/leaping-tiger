extends RefCounted
## LAO-9000's screen wall, Parts, batted glyphs, plugs, arena changes, ads,
## Ctrl+Z, Desperation and shutdown (ADR 0016). Run by tests/test_rules.gd.

const Kit := preload("res://tests/hazards/wake_kit.gd")
const A := preload("res://tests/boss/test_ai.gd")
var t: RuleTests


## Holds Swing for a full charge along dir, then lets go: every event.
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


static func shrine(s: RoundSim) -> ServerShrine:
	return s.hazard as ServerShrine


func test_screen_wall_body_and_muzzles() -> void:
	print("ai wall: a curved wall of screens at the back; shots leave its screens, strikes reach it anywhere along it")
	var s := A.ai_sim([Vector3(-4, 0, 5), Vector3(4, 0, 5)])
	var ai := A.ai_of(s)
	t.check(s.hazard is ServerShrine, "its arena has its own Hazard")
	t.check(AiBoss.in_wall(AiBoss.wall_point(0.0, Rules.AI_SCREENS_RADIUS + 1.0), 0.0)
		and AiBoss.in_wall(AiBoss.wall_point(AiBoss.half_arc() * 0.9, Rules.AI_SCREENS_RADIUS + 4.0), 0.0)
		and not AiBoss.in_wall(AiBoss.wall_point(0.0, Rules.AI_SCREENS_RADIUS - 1.0), 0.5)
		and not AiBoss.in_wall(AiBoss.wall_point(AiBoss.half_arc() + 0.3, Rules.AI_SCREENS_RADIUS + 2.0), 0.5),
		"solid behind its face within its arc, open in front of it and past its ends")
	ai.begin_pattern(s, AiBoss.Pattern.LOCK)
	until_fire(s)
	A.run(s, 12)
	var from_eyes := true
	for i in Rules.AI_SHOT_MAX:
		if ai.shot_kind[i] == AiBoss.Shot.LOCK:
			var near_eye := false
			for c: int in Rules.AI_EYE_COLS:
				near_eye = near_eye or ai.shot_pos[i].distance_to(AiBoss.muzzle_at(c)) < 6.0
			from_eyes = from_eyes and near_eye
	t.check(from_eyes and ai.muzzles.size() == 2 and Array(ai.muzzles).all(func(c: int) -> bool: return c in Rules.AI_EYE_COLS),
		"its Lock-on comes from its eyes")
	var f := A.ai_sim([Vector3(0, 0, 5)])
	var fai := A.ai_of(f)
	fai.begin_pattern(f, AiBoss.Pattern.FAN)
	until_fire(f)
	t.check(fai.shot_pos[0].distance_to(AiBoss.muzzle_at(Rules.AI_SCREEN_COLS / 2)) < 0.5, "its fan from its mouth")
	# A strike reaches it at its middle and near its ends alike.
	for u: float in [0.0, -AiBoss.half_arc() * 0.85, AiBoss.half_arc() * 0.6]:
		var at := AiBoss.wall_point(u, Rules.AI_SCREENS_RADIUS - 1.5)
		var w := A.ai_sim([Vector3(at.x, 0, at.y)])
		var dir := (AiBoss.wall_point(u, Rules.AI_SCREENS_RADIUS) - at).normalized()
		var hits := Kit.of(full_swing(w, 1, dir), "boss_hit")
		t.check(hits.size() == 1, "a Swing at its wall %.0f degrees along lands" % rad_to_deg(u))
	t.done()


static func until_fire(s: RoundSim) -> void:
	A.until_event(s, "ai_fire", 300)


func test_parts_break_and_change_its_fight() -> void:
	print("ai parts: side screens, fans and antenna take strikes in full, break, and change how it fights")
	var at := AiBoss.wall_point(AiBoss.col_angle(0), Rules.AI_SCREENS_RADIUS - 1.5)
	var s := A.ai_sim([Vector3(at.x, 0, at.y)])
	var ai := A.ai_of(s)
	var i := AiBoss.part_index("screen_l")
	var dir := (AiBoss.wall_point(AiBoss.col_angle(0), Rules.AI_SCREENS_RADIUS) - at).normalized()
	var evs := full_swing(s, 1, dir)
	var hit := Kit.of(evs, "ai_part_hit")
	t.check(hit.size() == 1 and String(hit[0]["part"]) == "screen_l" and ai.part_health[i] < ai.part_max[i] - 10.0,
		"a Swing at its left side screen hurts it in full (%.0f / %.0f), guarded or not" % [ai.part_health[i], ai.part_max[i]])
	A.run(s, 30)
	ai.part_health[i] = 1.0
	evs = full_swing(s, 1, dir)
	t.check(Kit.of(evs, "ai_part_break").size() == 1 and not ai.part_ok("screen_l"), "and breaks it")
	t.check(A.taunts_of(evs).has("part_break"), "with a Taunt")
	# Its left screen gone: the volley at a fighter on its left comes from the right.
	var v := A.ai_sim([Vector3(-6, 0, 4)])
	var vai := A.ai_of(v)
	vai.part_health[i] = 0.0
	vai.begin_pattern(v, AiBoss.Pattern.VOLLEY)
	t.check(vai.muzzles.size() == 1 and vai.muzzles[0] == Rules.AI_SIDE_COLS[1], "its volley only from its right screen")
	vai.phase = 2
	vai.sweeps.clear()
	vai.begin_pattern(v, AiBoss.Pattern.SCAN)
	var side_n := Vector2.ZERO
	for sw: Dictionary in vai.sweeps:
		if absf((sw["n"] as Vector2).x) > 0.5:
			side_n = sw["n"]
	t.check(side_n.x < 0.0, "its side scan line only from the right")
	vai.part_health[AiBoss.part_index("screen_r")] = 0.0
	var volleys := 0
	vai.last_pattern = AiBoss.Pattern.FAN
	for k in 200:
		if vai._choose(v) == AiBoss.Pattern.VOLLEY:
			volleys += 1
	vai.sweeps.clear()
	vai.begin_pattern(v, AiBoss.Pattern.SCAN)
	t.check(volleys == 0 and vai.sweeps.size() == 1, "both side screens gone: no volley, no side scan")
	# Its left fan: Overheats sooner. Its right fan: they last longer.
	var o := A.ai_sim([Vector3(0, 0, 4)])
	var oai := A.ai_of(o)
	var per := oai.plain_per_big()
	oai.part_health[AiBoss.part_index("fan_l")] = 0.0
	t.check(oai.plain_per_big() == per - Rules.AI_FAN_L_PLAIN, "left fan out: a big Pattern after %d plain, not %d" % [
		oai.plain_per_big(), per])
	oai.part_health[AiBoss.part_index("fan_r")] = 0.0
	oai.begin_pattern(o, AiBoss.Pattern.LOCK)
	oai.act = AiBoss.Act.FIRE
	oai.fired = oai.targets.size()
	o.step({})
	t.check(oai.act == AiBoss.Act.OVERHEAT and is_equal_approx(oai.overheat, Rules.AI_OVERHEAT_TIME + Rules.AI_FAN_R_OVERHEAT),
		"right fan out: a %.1f s Overheat" % oai.overheat)
	# Its antenna: the Lock-on turns slower.
	var turned: Array[float] = []
	for broken in [false, true]:
		var h := A.ai_sim([Vector3(6, 0, 2)])
		var hai := A.ai_of(h)
		if broken:
			hai.part_health[AiBoss.part_index("antenna")] = 0.0
		hai._spawn(AiBoss.Shot.LOCK, Vector2(-6, 2), Vector2(0, 8), 1)
		var before := hai.shot_vel[0]
		A.run(h, 6)
		turned.append(absf(before.angle_to(hai.shot_vel[0])))
	t.check(turned[1] < turned[0] * (Rules.AI_ANTENNA_LOCK_TURN + 0.05), "antenna out: its Lock-on turns %.2f rad, not %.2f" % [
		turned[1], turned[0]])
	# The antenna is struck where it stands.
	var a := AiBoss.antenna_point()
	var near := a + Vector2(-1.2, 1.2).normalized() * (Rules.AI_ANTENNA_RADIUS + 1.0)
	var n := A.ai_sim([Vector3(near.x, 0, near.y)])
	var hits := Kit.of(full_swing(n, 1, (a - near).normalized()), "ai_part_hit")
	t.check(hits.size() == 1 and String(hits[0]["part"]) == "antenna", "a Swing at its antenna hurts the antenna")
	t.done()


func test_charged_swing_and_projectile_bat_glyphs_back() -> void:
	print("ai bat: a charged Swing or a projectile knocks a glyph back into it for a little; commands need a Parry")
	for kind: int in [AiBoss.Shot.GLYPH, AiBoss.Shot.COMMAND]:
		var s := A.ai_sim([Vector3(0, 0, 0)])
		var ai := A.ai_of(s)
		ai._spawn(kind, Vector2(0, -1.7), Vector2.ZERO, Boss.NO_TARGET)
		var before := ai.health
		var evs := full_swing(s, 1, Vector2(0, -1))
		evs.append_array(A.run(s, 60))
		var back := Kit.of(evs, "boss_hit").filter(func(e: Dictionary) -> bool: return bool(e.get("bat", false)))
		if kind == AiBoss.Shot.GLYPH:
			t.check(Kit.of(evs, "ai_bat").size() == 1 and back.size() == 1
				and is_equal_approx(before - ai.health, Rules.AI_BAT_DAMAGE), "a glyph batted back hurts it %.0f" % (before - ai.health))
			t.check(Rules.AI_BAT_DAMAGE < Rules.AI_RETURN_DAMAGE, "less than a Parry sends back")
		else:
			t.check(Kit.of(evs, "ai_bat").is_empty() and back.is_empty(), "a command is not batted")
	# A projectile meets a glyph.
	var p := A.ai_sim([Vector3(0, 0, 2)])
	var pai := A.ai_of(p)
	pai._spawn(AiBoss.Shot.GLYPH, Vector2(0, -3.0), Vector2.ZERO, Boss.NO_TARGET)
	var f: Fighter = p.fighters[1]
	var hold := Kit.frame(Vector2.ZERO, Vector2(0, -1))
	hold.swing = true
	var evs: Array = []
	for k in roundi(f.stat("charge_time") * Rules.PROJECTILE_CHARGE / Rules.DT):
		p.step({1: hold})
	evs.append_array(Kit.run(p, {1: Kit.frame(Vector2.ZERO, Vector2(0, -1))}, 40))
	t.check(not Kit.of(evs, "projectile_cast").is_empty() and Kit.of(evs, "ai_bat").size() == 1, "a projectile bats it back")
	t.done()


## Fighter `who` holding Parry (and standing still) each tick for n ticks.
static func channel(s: RoundSim, ids: Array, n: int) -> Array:
	var out: Array = []
	for k in n:
		var inputs := {}
		for id: int in ids:
			inputs[id] = Kit.parry()
		s.step(inputs)
		out.append_array(s.events)
	return out


func test_pulling_plugs_cuts_its_power() -> void:
	print("ai plugs: standing on a plug holding Parry pulls it; two pulled together cut its power")
	var p0: Vector2 = Rules.AI_PLUGS[0]
	var p3: Vector2 = Rules.AI_PLUGS[3]
	var s := A.ai_sim([Vector3(p0.x, 0, p0.y), Vector3(p3.x, 0, p3.y)])
	var ai := A.ai_of(s)
	var evs := channel(s, [1], int(Rules.AI_UNPLUG_TIME / Rules.DT) - 3)
	t.check(Kit.of(evs, "ai_unplug").is_empty() and ai.plug_pull[0] > 1.0, "not before %.1f s" % Rules.AI_UNPLUG_TIME)
	evs = channel(s, [1], 5)
	t.check(Kit.of(evs, "ai_unplug").size() == 1 and ai.plug_out[0] > 0.0 and ai.act != AiBoss.Act.POWER_OUT,
		"pulled after about %.1f s; one is not enough" % Rules.AI_UNPLUG_TIME)
	t.check(A.taunts_of(evs).has("unplug"), "it taunts the one who pulled it")
	# Moving off loses the pull.
	var m := A.ai_sim([Vector3(p3.x, 0, p3.y)])
	var mai := A.ai_of(m)
	channel(m, [1], 30)
	A.run(m, 20, {1: Kit.frame(Vector2(-1, 0), Vector2(-1, 0))})
	t.check(mai.plug_pull[3] < 0.5 and mai.plug_out[3] == 0.0, "walking away loses the pull")
	# A second plug within the window: its power goes out.
	evs = channel(s, [2], int(Rules.AI_UNPLUG_TIME / Rules.DT) + 3)
	t.check(Kit.of(evs, "ai_power_out").size() == 1 and ai.act == AiBoss.Act.POWER_OUT and ai.is_stunned(),
		"two plugs pulled within %.0f s: power out" % Rules.AI_UNPLUG_WINDOW)
	t.check(ai.damage_mult() == Rules.AI_OVERHEAT_DAMAGE_MULT and ai.shot_count() == 0 and ai.sweeps.is_empty(),
		"strikes in full, its shots gone")
	t.check(A.taunts_of(evs).has("power_out"), "with a Taunt")
	evs = A.run(s, int(Rules.AI_POWER_OUT_TIME / Rules.DT) + 2)
	t.check(not Kit.of(evs, "ai_power_on").is_empty() and ai.act == AiBoss.Act.REBOOT and Kit.of(evs, "ai_replug").size() == 2
		and ai.plug_out[0] == 0.0, "its power comes back, the plugs back in, and it Reboots")
	# A single pulled plug goes back in by itself.
	var r := A.ai_sim([Vector3(p0.x, 0, p0.y)])
	var rai := A.ai_of(r)
	channel(r, [1], int(Rules.AI_UNPLUG_TIME / Rules.DT) + 2)
	evs = A.run(r, int(Rules.AI_REPLUG_TIME / Rules.DT) + 2, {1: Kit.frame(Vector2(1, 0))})
	t.check(rai.plug_out[0] == 0.0 and Kit.of(evs, "ai_replug").size() == 1, "a pulled plug goes back in after %.0f s" % Rules.AI_REPLUG_TIME)
	t.done()


func test_phase_two_deletes_tiles_and_they_ring_out() -> void:
	print("ai arena: phase 2 deletes outer tiles (flicker, then gone); a fighter there is rung out like at the edge")
	var s := A.ai_sim([Vector3(0, 0, 4)])
	var ai := A.ai_of(s)
	var hz := shrine(s)
	ai.take_damage(s, s.fighters[1], ai.max_health * (1.0 - Rules.AI_PHASE_AT[0]) / Rules.AI_GUARD_MULT + 1.0)
	ai.rest = 0.0
	var evs: Array = A.until_event(s, "ai_tiles", 60)[1]
	var warn := hz.tile_state.count(ServerShrine.Tile.WARN)
	t.check(warn == Rules.AI_TILE_WAVES[1] and hz.tiles_gone() == 0, "%d tiles flicker first" % warn)
	var bad := 0
	for k in Rules.AI_TILE_COUNT:
		if hz.tile_state[k] != ServerShrine.Tile.FLOOR and not ServerShrine.deletable(k):
			bad += 1
	t.check(bad == 0, "never under its screen wall")
	evs = A.run(s, int(Rules.AI_TILE_WARN / Rules.DT) + 2)
	t.check(hz.tiles_gone() == warn and A.taunts_of(evs).has("tiles"), "then they are gone, with a Taunt")
	var k0 := hz.tile_state.find(ServerShrine.Tile.GONE)
	var d := ServerShrine.tile_dir(k0)
	t.check(is_equal_approx(hz.floor_radius(d, s.arena_radius), Rules.AI_TILE_INNER)
		and is_equal_approx(hz.floor_radius(-d, s.arena_radius), s.arena_radius) == (hz.tile_state[ServerShrine.tile_of(-d)] == 0),
		"the arena ends at %.1f m there" % Rules.AI_TILE_INNER)
	var on := A.ai_sim([Vector3(d.x * (Rules.AI_TILE_INNER - 1.0), 0, d.y * (Rules.AI_TILE_INNER - 1.0))])
	shrine(on).apply_array(hz.to_array())
	evs = A.run(on, 90, {1: Kit.frame(d, d)})
	t.check(Kit.of(evs, "ringout").size() == 1, "walking into the hole is a Ring-out")
	t.done()


func test_phase_three_firewalls_split_the_floor() -> void:
	print("ai arena: phase 3 firewalls rise, stop fighters and Swings, and every section gets a gap in its scan lines")
	var s := A.ai_sim([Vector3(-3, 0, 4), Vector3(3, 0, 4)])
	var ai := A.ai_of(s)
	ai.phase = 2
	ai.health = ai.max_health * 0.5
	ai.take_damage(s, s.fighters[1], (ai.health - ai.max_health * Rules.AI_PHASE_AT[1] + 1.0) / Rules.AI_GUARD_MULT)
	ai.rest = 0.0
	var evs: Array = A.until_event(s, "ai_firewall", int((Rules.AI_INTERLUDE_TIME + 1.0) / Rules.DT))[1]
	var hz := shrine(s)
	t.check(not Kit.of(evs, "ai_firewall_rise").is_empty() and hz.firewalls_solid(), "they rise as its Interlude ends")
	var x := hz.fire_x[0]
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(x - 2.0, 0, 4)
	A.run(s, 60, {1: Kit.frame(Vector2(1, 0), Vector2(1, 0))})
	t.check(f.pos.x <= x - Rules.AI_FIREWALL_HALF - f.stat("radius") + 0.05, "a fighter cannot walk through (x %.2f)" % f.pos.x)
	t.check(hz.blocks_swing(Vector3(x - 1, 0, 0), Vector3(x + 1, 0, 0)), "nor strike across")
	hz.raise_firewalls([-7.0, 7.0], 0.0)
	ai.sweeps.clear()
	ai.phase = 1
	ai.begin_pattern(s, AiBoss.Pattern.SCAN)
	var gaps: PackedFloat32Array = ai.sweeps[0]["gaps"]
	var sections := {}
	for g in range(0, gaps.size(), 2):
		var gx := -gaps[g]
		sections[0 if gx < -7.0 else (1 if gx < 7.0 else 2)] = true
	t.check(gaps.size() == 6 and sections.size() == 3, "a scan line's gaps: one in each section")
	evs = A.run(s, int((Rules.AI_FIREWALL_TIME + 0.5) / Rules.DT))
	t.check(not hz.firewalls_up() and not Kit.of(evs, "ai_firewall_down").is_empty(), "and after %.0f s they drop" % Rules.AI_FIREWALL_TIME)
	t.done()


func test_pop_up_ads_float_and_close_on_their_x() -> void:
	print("ai ads: pop-up ads float over the arena for everyone; a strike on the [X] closes one")
	var s := A.ai_sim([Vector3(-4, 0, 4), Vector3(4, 0, 4)])
	var ai := A.ai_of(s)
	ai.phase = 2
	ai.begin_pattern(s, AiBoss.Pattern.ADS)
	t.check(ai.ad_plan.size() == Rules.AI_AD_COUNT[1] and ai.ads_up() == 0, "where they pop up is shown first")
	var evs := A.run_held(s, int(ai.telegraph / Rules.DT) + 2)
	t.check(ai.ads_up() == Rules.AI_AD_COUNT[1] and Kit.of(evs, "ai_ads").size() == 1, "%d ads pop up" % ai.ads_up())
	t.check(A.taunts_of(evs).has("ads") and (ai.to_snapshot()[22] as PackedFloat32Array).size() == 5 * ai.ads_up(),
		"with a Taunt, in the snapshot")
	var k := 0
	while ai.ad_left[k] <= 0.0:
		k += 1
	var x := AiBoss.ad_x(ai.ad_pos[k])
	var f: Fighter = s.fighters[1]
	f.pos = Vector3(x.x, 0, x.y + 1.2)
	f.respawn_protection = 0.0
	evs = full_swing(s, 1, Vector2(0, -1))
	t.check(Kit.of(evs, "ai_ad_close").size() >= 1 and ai.ad_left[k] <= 0.0, "a Swing on its [X] closes it")
	evs = A.run(s, int(Rules.AI_AD_LIFE / Rules.DT) + 2)
	t.check(ai.ads_up() == 0, "the rest close by themselves after %.0f s" % Rules.AI_AD_LIFE)
	t.done()


func test_ctrl_z_snaps_fighters_back() -> void:
	print("ai Ctrl+Z: telegraphed, then every fighter snaps back to where it stood a second ago")
	var s := A.ai_sim([Vector3(-6, 0, 4)])
	var ai := A.ai_of(s)
	ai.phase = 3
	var f: Fighter = s.fighters[1]
	var spots: Array[Vector3] = []
	var walk := {1: Kit.frame(Vector2(1, 0), Vector2(1, 0))}
	for k in 40:
		s.step(walk)
		spots.append(f.pos)
	ai.begin_pattern(s, AiBoss.Pattern.UNDO)
	t.check(ai.act == AiBoss.Act.TELEGRAPH and (ai.to_snapshot()[24] as PackedFloat32Array).size() == 3,
		"its Telegraph shows the fighter's ghost")
	var evs: Array = []
	while true:
		s.step(walk)
		evs.append_array(s.events)
		if not Kit.of(s.events, "ai_ctrl_z").is_empty():
			break
		spots.append(f.pos)
		if spots.size() > 400:
			break
	var span := AiBoss.hist_span()
	var want: Vector3 = spots[spots.size() - span + 1]
	t.check(Kit.of(evs, "ai_ctrl_z").size() == 1 and Vector2(f.pos.x, f.pos.z).distance_to(Vector2(want.x, want.z)) < 0.05,
		"snapped back %.1f m to %s" % [Vector2(spots.back().x, spots.back().z).distance_to(Vector2(f.pos.x, f.pos.z)), str(want)])
	t.check(Rules.AI_UNDO_TELEGRAPH >= 1.2, "with %.1f s of warning" % Rules.AI_UNDO_TELEGRAPH)
	t.done()


func test_desperation_restores_from_backup() -> void:
	print("ai desperation: below 10% a countdown; finish it in time or it restores from backup to 25%")
	var s := A.ai_sim([Vector3(-4, 0, 5), Vector3(4, 0, 5)])
	var ai := A.ai_of(s)
	ai.phase = Rules.AI_RAGE_PHASE  # Desperation comes after its Rage
	ai.lock_next = false
	ai.health = ai.max_health * (Rules.AI_DESPERATION_AT + 0.01)
	ai.take_damage(s, s.fighters[1], ai.max_health * 0.02 / Rules.AI_GUARD_MULT)
	var evs: Array = s.events.duplicate()
	t.check(ai.is_desperate() and Kit.of(evs, "ai_desperation").size() == 1 and A.taunts_of(evs).has("desperation"),
		"it panics, with a Taunt")
	t.check(ai.damage_mult() == Rules.AI_DESPERATION_GUARD and (ai.to_snapshot()[25] as float) > 0.0,
		"its guard cracks; the snapshot carries the countdown")
	ai.rest = 0.0
	var big := 0
	var with_scan := 0
	var plains := 0
	for k in int((Rules.AI_DESPERATION_TIME + 0.1) / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "ai_telegraph":
				if AiBoss.is_big(int(ev["p"])):
					big += 1
				elif int(ev["p"]) != AiBoss.Pattern.SCAN and int(ev["p"]) != AiBoss.Pattern.LOAD:
					plains += 1
					with_scan += 1 if not ai.sweeps.is_empty() else 0
		evs.append_array(s.events)
		for id: int in s.fighters:
			(s.fighters[id] as Fighter).respawn_protection = 1.0
	t.check(big == 0 and plains >= 2 and with_scan == plains, "Patterns two at a time (%d), no big ones" % plains)
	t.check(not Kit.of(evs, "ai_desperation_end").is_empty() and not Kit.of(evs, "ai_restore").is_empty()
		and is_equal_approx(ai.health, ai.max_health * Rules.AI_RESTORE_TO) and A.taunts_of(evs).has("restore"),
		"time up: restored from backup to %.0f%%, gloating" % (Rules.AI_RESTORE_TO * 100.0))
	# Again below: it panics once more, and this time it has nothing left.
	ai.health = ai.max_health * 0.05
	ai.take_damage(s, s.fighters[1], 0.1)
	t.check(ai.is_desperate(), "below again: it panics again")
	A.run(s, int((Rules.AI_DESPERATION_TIME + 0.1) / Rules.DT))
	t.check(not ai.is_desperate() and ai.restores == Rules.AI_RESTORES and ai.health < ai.max_health * 0.1,
		"no backup left: it stays low")
	# Finished in time: Defeated.
	var d := A.ai_sim([Vector3(0, 0, 4)])
	var dai := A.ai_of(d)
	dai.health = dai.max_health * 0.05
	dai.take_damage(d, d.fighters[1], 0.1)
	d.events.clear()
	dai.take_damage(d, d.fighters[1], 9999.0)
	t.check(dai.is_defeated() and not Kit.of(d.events, "ai_desperation_end").is_empty()
		and not Kit.of(d.events, "ai_shutdown").is_empty(), "finished in time: Defeated, its shutdown starts")
	t.done()


func test_new_moments_have_taunts() -> void:
	print("ai taunts: lines for every new moment, in its voice")
	for m: String in ["part_break", "unplug", "power_out", "tiles", "firewall", "ads", "ctrl_z", "desperation", "restore"]:
		var lines: Array = Rules.AI_TAUNTS.get(m, [])
		t.check(lines.size() >= 3, "%s: %d lines" % [m, lines.size()])
	t.done()


func test_view_draws_the_wall_and_its_new_moments() -> void:
	print("ai view: the wall, its Parts, plugs, ads, ghosts, Desperation and shutdown build and update")
	var s := A.ai_sim([Vector3(-4, 0, 5), Vector3(4, 0, 5)])
	var ai := A.ai_of(s)
	ai.phase = 3
	var v := BossView.make("ai")
	t.root.add_child(v)
	ai.part_health[0] = 0.0
	ai.part_health[1] = ai.part_max[1] * 0.3
	ai.plug_out[1] = 5.0
	ai.plug_pull[2] = 0.7
	ai.desperate_left = 6.0
	for p: int in [AiBoss.Pattern.ADS, AiBoss.Pattern.UNDO, AiBoss.Pattern.SCAN]:
		ai.begin_pattern(s, p)
		for k in 70:
			var a := ai.to_snapshot()
			s.step({})
			for ev: Dictionary in s.events:
				v.on_event(ev)
			v.update_view(a, ai.to_snapshot(), 0.5, Rules.DT)
	ai.take_damage(s, s.fighters[1], 1e6)
	for k in 30:
		s.step({})
		v.update_view(ai.to_snapshot(), ai.to_snapshot(), 0.5, Rules.DT)
	var model := v.find_child("AiWall", true, false) as AiWallModel
	t.check(v.visible and model != null and model.screen.shutdown > 0.0, "drawn, shutting down")
	var view := ArenaView.make("server_shrine")
	t.root.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var hz := shrine(s)
	hz.delete_tiles([3, 4])
	hz.raise_firewalls([0.0], 0.5)
	for k in 100:
		hz.round_step(s)
		view.update_view(hz, 1.0, s.arena_radius, Rules.DT)
	t.check(view.get_child_count() > 10, "its arena draws holes and firewalls")
	v.free()
	view.free()
	t.done()
