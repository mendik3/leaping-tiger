extends RefCounted
## The Shadow Puppet Stage (puppet_stage): the Marionette Nian's arena and its
## firecrackers. Run through tests/test_rules.gd.

const ID := "puppet_stage"

var t: RuleTests


## A Boss that stands still where it is put and remembers every burst
## RoundSim passes it, as the Nian will to decide whether it flinches.
class EarBoss extends Boss:
	var heard: Array[Vector3] = []
	var raging := false

	func notice_burst(at: Vector3) -> void:
		heard.append(at)

	func is_raging() -> bool:
		return raging

	func hit_radius() -> float:
		return 2.0


func _radius() -> float:
	return float(Rules.boss("nian")["radius"])


## A fighting Round on the stage with no Boss, fighter k + 1 at spots[k],
## pandas, that never ends. No bundle appears by itself unless spawns says so.
func _stage(spots: Array, spawns := false) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": "panda"})
	var s := RoundSim.new()
	s.setup(entries, ID)
	s.arena_radius = _radius()
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
		(s.fighters[k + 1] as Fighter).facing = Vector2(0, -1)
	s.phase = RoundSim.Phase.FIGHT
	s.practice = true  # the Round never ends, whoever stands
	s.twists.seed_with(5)  # off, but its RNG is saved: same on every simulation
	if not spawns:
		_ps(s).next_at = 1.0e9
	_ps(s).curtain_at = 1.0e9  # no curtain unless a test calls one (or a Rage pulls one in)
	return s


func _ps(s: RoundSim) -> PuppetStage:
	return s.hazard as PuppetStage


## Puts a bundle on the boards here by hand.
func _place(s: RoundSim, at: Vector2) -> Firecracker:
	var b := Firecracker.new()
	b.id = Rules.PUPPET_FC_ID_BASE - _ps(s).bundles.size()
	b.pos = Vector3(at.x, 0.0, at.y)
	_ps(s).bundles.append(b)
	return b


func _events(s: RoundSim, kind: String) -> Array:
	return s.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == kind)


## Steps until a bundle bursts (or n ticks); returns that burst's event or {}.
func _until_burst(s: RoundSim, n: int) -> Dictionary:
	for k in n:
		s.step({})
		var b := _events(s, "firecracker_burst")
		if not b.is_empty():
			return b[0]
	return {}


## Fighter 1 swings for hold ticks aiming at aim (about half charge).
func _swing(s: RoundSim, aim: Vector2, hold := 14) -> Array:
	var evs: Array = []
	for k in hold:
		s.step({1: t.frame(Vector2.ZERO, aim, true)})
		evs.append_array(s.events)
	s.step({1: t.frame(Vector2.ZERO, aim, false)})
	evs.append_array(s.events)
	return evs


func test_puppet_stage_is_the_nian_arena_boss_rush_only() -> void:
	print("puppet stage: the Nian's arena, on its Boss's radius, only in Boss Rush")
	t.check(Rules.is_boss_arena(ID) and String(Rules.boss_of_arena(ID).get("arena", "")) == ID,
		"a Boss's own arena (Rules.BOSSES nian)")
	t.check(not Rules.ARENAS.has(ID) and Rules.clean_arena_choice(ID) == Rules.DEFAULT_ARENA,
		"not in the normal arena pick")
	t.check(Rules.clean_arena(ID) == ID and Hazard.make(ID) is PuppetStage, "its Hazard is the PuppetStage")
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "", Rules.BOSS_TEAM_STOCKS, "nian")
	t.check(s.hazard is PuppetStage and is_equal_approx(s.arena_radius, _radius()) and s.boss != null,
		"a Boss Rush against the Nian is fought on it (radius %.1f)" % s.arena_radius)
	t.check(is_equal_approx(Rules.PUPPET_FLOOR[0], _radius()), "the Crumbling rim starts at the full stage")
	t.done()


func test_puppet_stage_crumbling_rim_steps() -> void:
	print("puppet stage: the rim crumbles at 2/3 and 1/3 of the Boss's health")
	t.check(is_equal_approx(PuppetStage.floor_for(1.0), Rules.PUPPET_FLOOR[0]), "full health: the whole stage")
	t.check(is_equal_approx(PuppetStage.floor_for(0.7), Rules.PUPPET_FLOOR[0]), "above 2/3: still whole")
	t.check(is_equal_approx(PuppetStage.floor_for(0.6), Rules.PUPPET_FLOOR[1]), "below 2/3: the first boards go")
	t.check(is_equal_approx(PuppetStage.floor_for(0.2), Rules.PUPPET_FLOOR[2]), "below 1/3: the second")
	t.check(Rules.PUPPET_FLOOR[2] > Rules.PUPPET_FC_SPAWN_MIN + Rules.PUPPET_FC_RIM_INSET + 2.0,
		"the smallest stage still has room for bundles")
	# A bundle left lying past the new rim drops into the sky.
	var s := _stage([Vector3(0, 0, 4)])
	_place(s, Vector2(Rules.PUPPET_FLOOR[1] + 0.5, 0.0))
	s.arena_radius = Rules.PUPPET_FLOOR[1]
	s.step({})
	t.check(_ps(s).bundles.is_empty() and _events(s, "firecracker_fall").size() == 1
		and _events(s, "firecracker_burst").is_empty(), "a bundle past the crumbled rim falls, unburst")
	t.done()


func test_puppet_stage_bundles_appear_on_schedule_clear_of_everyone() -> void:
	print("puppet stage: bundles appear from the seeded RNG, at clear spots, at most PUPPET_FC_MAX")
	var s := _stage([Vector3(0, 0, 5), Vector3(3, 0, -2), Vector3(-6, 0, 1)], true)
	var first_at := -1.0
	var times: Array[float] = []
	var clear := true
	var inside := true
	var most := 0
	for k in int(60.0 * Rules.TICK_RATE):
		s.step({})
		for e: Dictionary in _events(s, "firecracker_spawn"):
			if first_at < 0.0:
				first_at = s.fight_time
			times.append(s.fight_time)
			var p := Vector2(float(e["x"]), float(e["z"]))
			inside = inside and p.length() <= s.arena_radius - Rules.PUPPET_FC_RIM_INSET + 0.001 \
				and p.length() >= Rules.PUPPET_FC_SPAWN_MIN - 0.001
			for id: int in s.fighters:
				var f: Fighter = s.fighters[id]
				clear = clear and Vector2(f.pos.x, f.pos.z).distance_to(p) >= Rules.PUPPET_FC_CLEAR + f.stat("radius") - 0.001
		most = maxi(most, _ps(s).bundles.size())
	t.check(absf(first_at - Rules.PUPPET_FC_FIRST) < 0.05, "the first at PUPPET_FC_FIRST (%.2f s)" % first_at)
	t.check(times.size() == Rules.PUPPET_FC_MAX and most == Rules.PUPPET_FC_MAX,
		"left alone, they stop at PUPPET_FC_MAX (%d appeared)" % times.size())
	var gaps_ok := true
	for i in range(1, times.size()):
		var gap := times[i] - times[i - 1]
		gaps_ok = gaps_ok and gap >= Rules.PUPPET_FC_EVERY.x - 0.05 and gap <= Rules.PUPPET_FC_EVERY.y + 0.05
	t.check(gaps_ok, "PUPPET_FC_EVERY apart (%s)" % str(times))
	t.check(inside and clear, "inside the stage and clear of every fighter")
	t.done()


func test_puppet_stage_spawns_depend_only_on_the_seed() -> void:
	print("puppet stage: the same seed gives the same bundles; another seed others")
	var spots: Array = []
	for seed_value: int in [11, 11, 12]:
		var s := _stage([Vector3(0, 0, 5)], true)
		_ps(s).seed_with(seed_value)
		var got: Array = []
		for k in int(30.0 * Rules.TICK_RATE):
			s.step({})
			for e: Dictionary in _events(s, "firecracker_spawn"):
				got.append([snappedf(s.fight_time, 0.001), float(e["x"]), float(e["z"])])
			_ps(s).bundles.clear()  # golfed away at once: they keep coming
		spots.append(got)
	t.check((spots[0] as Array).size() >= 3 and spots[0] == spots[1], "same seed, same spots and times")
	t.check(spots[0] != spots[2], "another seed, other spots")
	t.done()


func test_puppet_stage_rage_brings_bundles_more_often() -> void:
	print("puppet stage: while the Boss is in its Rage, bundles come PUPPET_FC_RAGE_EVERY apart")
	var counts: Array[int] = []
	for raging: bool in [false, true]:
		var s := _stage([Vector3(0, 0, 5)], true)
		var ear := EarBoss.new()
		ear.raging = raging
		ear.pos = Vector3(0, 0, -8)
		s.boss = ear
		var n := 0
		var gaps_ok := true
		var last := -1.0
		for k in int(60.0 * Rules.TICK_RATE):
			s.step({})
			for e: Dictionary in _events(s, "firecracker_spawn"):
				n += 1
				if last >= 0.0 and raging:
					var gap := s.fight_time - last
					gaps_ok = gaps_ok and gap >= Rules.PUPPET_FC_RAGE_EVERY.x - 0.05 and gap <= Rules.PUPPET_FC_RAGE_EVERY.y + 0.05
				last = s.fight_time
			_ps(s).bundles.clear()
		counts.append(n)
		if raging:
			t.check(_ps(s).boss_raging and gaps_ok, "RoundSim tells the stage of the Rage; the gaps shrink")
	t.check(counts[1] > counts[0] + 3, "more bundles in the Rage (%d against %d a minute)" % [counts[1], counts[0]])
	t.done()


func test_puppet_stage_swing_golfs_a_bundle_and_it_bursts_where_it_lands() -> void:
	print("puppet stage: a Swing golfs a bundle (firecracker_hit); it flies and bursts where it lands")
	var s := _stage([Vector3(0, 0, 2)])
	var b := _place(s, Vector2(0, 2.0 - 1.1))
	var evs := _swing(s, Vector2(0, -1))
	var hits := evs.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "firecracker_hit")
	var gong := evs.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "gong_ball_hit")
	t.check(hits.size() == 1 and int(hits[0]["by"]) == 1 and gong.is_empty(), "one firecracker_hit by the swinger, no gong_ball_hit")
	t.check(b.lit and b.vel.y > 0.0 and b.vel.z < -1.0, "lit and flying off along the aim")
	var peak := 0.0
	var burst := {}
	for k in 120:
		s.step({})
		peak = maxf(peak, b.pos.y)
		var bs := _events(s, "firecracker_burst")
		if not bs.is_empty():
			burst = bs[0]
			break
	t.check(peak > 0.4, "it really flew (peak %.2f m)" % peak)
	t.check(not burst.is_empty() and float(burst["z"]) < -2.0 and absf(float(burst["y"])) < 0.01,
		"it burst on the boards ahead (z %.1f)" % float(burst.get("z", 0.0)))
	t.check(_ps(s).bundles.is_empty(), "the bundle is gone")
	t.check(_ps(s).bursts.size() == 1, "the burst spot is kept for the Boss this tick")
	t.done()


func test_puppet_stage_projectile_golfs_a_bundle() -> void:
	print("puppet stage: a projectile golfs a bundle")
	var s := _stage([Vector3(0, 0, 6)])
	var b := _place(s, Vector2(0, 0))
	s.projectiles.append({"id": 0, "owner": 1, "animal": "panda", "power": 1.0, "pos": Vector2(0, 4),
		"dir": Vector2(0, -1), "left": Rules.PROJECTILE_RANGE, "returns": 0})
	var hit := false
	for k in 30:
		s.step({})
		hit = hit or not _events(s, "firecracker_hit").is_empty()
		if b.lit:
			break
	t.check(hit and b.lit and b.vel.z < 0.0, "struck by the shot, lit and sent on along it")
	t.done()


func test_puppet_stage_shockwave_golfs_a_bundle() -> void:
	print("puppet stage: a Signature's Shockwave golfs a bundle")
	var s := _stage([Vector3(0, 0, 0)])
	var b := _place(s, Vector2(1.5, 0))
	var w := {"range": 3.0, "speed": 10.0, "drain": 10.0, "lift": 0.0}
	s._shockwave(s.fighters[1] as Fighter, w, {})
	t.check(not _events(s, "firecracker_hit").is_empty(), "firecracker_hit")
	s.step({})
	t.check(b.lit and b.vel.x > 0.0, "lit and pushed away from the fighter")
	var burst := _until_burst(s, int((Rules.PUPPET_FC_FUSE + 0.5) * Rules.TICK_RATE))
	t.check(not burst.is_empty(), "a shove without lift slides, stops and bursts (fuse or rest)")
	t.done()


func test_puppet_stage_burst_shoves_nearby_fighters_out() -> void:
	print("puppet stage: a burst shoves fighters near it straight out, a Shockwave not a strike")
	var s := _stage([Vector3(1.2, 0, 0), Vector3(-2.2, 0, 0), Vector3(0, 0, 7), Vector3(0, 0, -1.5)])
	var parrier := s.fighters[4] as Fighter
	var b := _place(s, Vector2.ZERO)
	b.lit = true
	b.fuse = Rules.DT * 0.5  # goes off this tick
	var balance := (s.fighters[1] as Fighter).balance
	s.step({4: t.frame(Vector2.ZERO, Vector2(0, 1), false, false, true)})
	var near := s.fighters[1] as Fighter
	var further := s.fighters[2] as Fighter
	var far := s.fighters[3] as Fighter
	t.check(_events(s, "firecracker_burst").size() == 1, "it burst")
	t.check(near.state == Fighter.State.KNOCKBACK and near.vel.x > 0.0 and further.vel.x < 0.0,
		"both near fighters fly straight out")
	t.check(near.vel.x > -further.vel.x, "harder the nearer (%.1f against %.1f)" % [near.vel.x, -further.vel.x])
	t.check(near.balance < balance, "it drains some Balance")
	t.check(far.state == Fighter.State.NORMAL, "a fighter out of its reach is untouched")
	t.check(parrier.state != Fighter.State.KNOCKBACK, "a Parry does not turn it back or get shoved")
	t.check(_events(s, "hit").is_empty() and _events(s, "parry").is_empty(), "no strike, no Parry")
	t.done()


func test_puppet_stage_burst_on_the_boss_is_passed_to_it() -> void:
	print("puppet stage: a bundle golfed into the Boss bursts on it, and RoundSim passes the spot")
	var s := _stage([Vector3(0, 0, 4)])
	var ear := EarBoss.new()
	ear.pos = Vector3(0, 0, -3)
	s.boss = ear
	var b := _place(s, Vector2(0, 4.0 - 1.1))
	_swing(s, Vector2(0, -1), 8)
	var burst := _until_burst(s, 60)
	t.check(not burst.is_empty() and float(burst["z"]) > -3.0 - ear.hit_radius() - Rules.PUPPET_FC_RADIUS - 0.5,
		"it burst on reaching the Boss (z %.2f)" % float(burst.get("z", 99.0)))
	t.check(ear.heard.size() == 1 and is_equal_approx(ear.heard[0].z, float(burst.get("z", 0.0))),
		"notice_burst got its spot")
	# A burst anywhere on the stage is passed on too: the Boss judges the distance.
	var b2 := _place(s, Vector2(6, 6))
	b2.lit = true
	b2.fuse = 0.0
	s.step({})
	t.check(ear.heard.size() == 2 and is_equal_approx(ear.heard[1].x, 6.0), "every burst reaches notice_burst")
	t.check(not b.lit or _ps(s).bundles.is_empty(), "both gone")
	t.done()


func test_puppet_stage_works_without_a_boss() -> void:
	print("puppet stage: with no Boss, bundles appear, get golfed and burst all the same")
	var s := _stage([Vector3(0, 0, 4), Vector3(4, 0, 0)], true)
	var bursts := 0
	for k in int(40.0 * Rules.TICK_RATE):
		var inputs := {}
		for b: Firecracker in _ps(s).bundles:
			if not b.lit and k % 45 == 0:
				b.apply_hit(Vector2(1, 0), 0.8, 1.0)  # golfed by hand
		s.step(inputs)
		bursts += _events(s, "firecracker_burst").size()
	t.check(s.boss == null and bursts >= 3, "%d bursts and no Boss to tell" % bursts)
	t.done()


func test_puppet_stage_golfed_off_the_rim_falls_unburst() -> void:
	print("puppet stage: a bundle golfed past the rim drops into the sky without bursting")
	var s := _stage([Vector3(0, 0, 0)])
	s.arena_radius = 13.0
	var b := _place(s, Vector2(12.0, 0))
	b.apply_hit(Vector2(1, 0), 1.0, 1.0)
	var fell := false
	var burst := false
	for k in 90:
		s.step({})
		fell = fell or not _events(s, "firecracker_fall").is_empty()
		burst = burst or not _events(s, "firecracker_burst").is_empty()
	t.check(fell and not burst and _ps(s).bundles.is_empty(), "fell, no burst")
	t.done()


func test_puppet_stage_sync_round_trip() -> void:
	print("puppet stage: the bundles survive to_array / apply_array")
	var s := _stage([Vector3(0, 0, 4)])
	var a := _place(s, Vector2(1, 2))
	var b := _place(s, Vector2(-3, 1))
	b.apply_hit(Vector2(0, -1), 0.9, 1.0)
	s.step({})
	var client := Hazard.make(ID) as PuppetStage
	client.apply_array(_ps(s).to_array())
	t.check(client.bundles.size() == 2, "two bundles")
	var ca: Firecracker = client.bundles[0]
	var cb: Firecracker = client.bundles[1]
	t.check(ca.id == a.id and ca.pos.is_equal_approx(a.pos) and not ca.lit, "the lying one as it lies")
	t.check(cb.id == b.id and cb.pos.is_equal_approx(b.pos) and cb.lit and is_equal_approx(cb.fuse, b.fuse),
		"the flying one lit, at its spot, its fuse burning")
	t.check(cb.land.is_equal_approx(b.land) and is_equal_approx(cb.land_in, b.land_in) and b.land_in > 0.0,
		"and where and when it will burst")
	_ps(s).curtain_n = Vector2(0.6, 0.8)
	_ps(s).curtain_o = -2.5
	_ps(s).curtain_dir = 1.0
	_ps(s).curtain_warn = 0.7
	client.apply_array(_ps(s).to_array())
	t.check(client.curtain_n.is_equal_approx(Vector2(0.6, 0.8)) and is_equal_approx(client.curtain_o, -2.5)
		and is_equal_approx(client.curtain_dir, 1.0) and is_equal_approx(client.curtain_warn, 0.7)
		and is_equal_approx(client.curtain_sweep, 0.0), "the curtain's lane and mark")
	t.done()


func test_puppet_stage_is_deterministic_and_restores_mid_flight() -> void:
	print("puppet stage: two simulations agree, and a save mid-flight restores the same")
	var sims: Array[RoundSim] = []
	for n in 2:
		var s := _stage([Vector3(0, 0, 5), Vector3(4, 0, 2), Vector3(-5, 0, -1)], true)
		_ps(s).seed_with(99)
		sims.append(s)
	var saved: Array = []
	var after: Array[int] = []
	var differ := 0
	var bursts := 0
	var save_at := -1
	for k in int(45.0 * Rules.TICK_RATE):
		for s: RoundSim in sims:
			for b: Firecracker in _ps(s).bundles:
				if not b.lit and k % 40 == 0:
					b.apply_hit(Vector2.from_angle(float(k) * 0.7), 0.85, 1.0)
			s.step({})
		bursts += _events(sims[0], "firecracker_burst").size()
		if SimState.checksum(SimState.capture(sims[0])) != SimState.checksum(SimState.capture(sims[1])):
			differ += 1
		var airborne := _ps(sims[0]).lit_bundles().filter(func(b: Firecracker) -> bool: return b.pos.y > 0.3)
		if save_at < 0 and not airborne.is_empty() and sims[0].fight_time > Rules.PUPPET_FC_FIRST + 10.0:
			save_at = k
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(sims[0])))
		elif save_at >= 0 and after.size() < 200:
			after.append(SimState.checksum(SimState.capture(sims[0])))
	var c := SimState.restore(saved) as RoundSim
	var same := save_at >= 0 and c != null
	for i in after.size():
		var k := save_at + 1 + i
		for b: Firecracker in _ps(c).bundles:
			if not b.lit and k % 40 == 0:
				b.apply_hit(Vector2.from_angle(float(k) * 0.7), 0.85, 1.0)
		c.step({})
		if SimState.checksum(SimState.capture(c)) != after[i]:
			same = false
	t.check(bursts >= 3 and differ == 0, "%d bursts, checksums never differ (%d did)" % [bursts, differ])
	t.check(same and after.size() == 200, "restored with a bundle in the air (at %.1f s), it carries on exactly the same"
		% (float(save_at) * Rules.DT))
	t.done()


## As test_prediction_replay_matches_server, on the stage with bundles lying
## and flying: the stage has no movement hooks, so a fighter replayed from a
## saved state carries on exactly the same (what a rollback does).
func test_puppet_stage_prediction_replay_matches() -> void:
	print("puppet stage: replaying a fighter from a saved state on the stage matches")
	var inputs := t.random_inputs(90, 31)
	var s := _stage([Vector3(0, 0, 4)])
	_place(s, Vector2(2, 2))
	var flying := _place(s, Vector2(-2, 1))
	flying.apply_hit(Vector2(0, -1), 0.9, 1.0)
	s.step({})
	var hz := s.hazard
	var first := t.fighter("light", Vector3(2, 0, -2))
	var saved: Array = []
	for k in inputs.size():
		first.step(inputs[k], Rules.DT, _radius(), hz)
		if k == 39:
			saved = first.to_array()
	var again := Fighter.new()
	again.archetype = "light"
	again.apply_array(saved)
	var again_hz := Hazard.make(ID)
	again_hz.apply_array(hz.to_array())
	for k in range(40, inputs.size()):
		again.step(inputs[k], Rules.DT, _radius(), again_hz)
	t.check(again.pos.is_equal_approx(first.pos) and again.state == first.state,
		"replayed state equals the original on the stage")
	t.done()


# --- Readable firecrackers ----------------------------------------------------

## Steps until bundle b bursts or falls (or n ticks); returns [kind, event, ticks].
func _until_gone(s: RoundSim, b: Firecracker, n: int) -> Array:
	for k in n:
		s.step({})
		for kind: String in ["firecracker_burst", "firecracker_fall"]:
			for e: Dictionary in _events(s, kind):
				if int(e["id"]) == b.id:
					return [kind, e, k + 1]
	return ["", {}, n]


func test_puppet_stage_predicts_where_a_bundle_bursts() -> void:
	print("puppet stage: a golfed bundle knows where and when it will burst (straight, curving, off the rim)")
	for curving: bool in [false, true]:
		var s := _stage([Vector3(0, 0, 6)])
		var b := _place(s, Vector2(-3, 2))
		b.apply_hit(Vector2(1, -0.3).normalized(), 0.8, 1.0)
		if curving:
			b.curve = Rules.GONG_CURVE * 0.8
			b.curve_time = Rules.GONG_CURVE_TIME
		s.step({})
		var land := b.land
		var land_in := b.land_in
		var gone := _until_gone(s, b, 400)
		var e: Dictionary = gone[1]
		var took := float(int(gone[2])) * Rules.DT
		t.check(String(gone[0]) == "firecracker_burst" and land_in > 0.0
			and Vector2(float(e["x"]), float(e["z"])).distance_to(Vector2(land.x, land.z)) < 0.01
			and absf(took - land_in) < Rules.DT * 0.5,
			"%s: predicted (%.2f, %.2f) in %.2f s, burst at (%.2f, %.2f) after %.2f s" % [
				"curving" if curving else "straight", land.x, land.z, land_in,
				float(e.get("x", 0.0)), float(e.get("z", 0.0)), took])
	# Golfed hard past the rim: it says it will fall, and it does.
	var s2 := _stage([Vector3(0, 0, 0)])
	s2.arena_radius = 13.0
	var off := _place(s2, Vector2(11.5, 0))
	off.apply_hit(Vector2(1, 0), 1.0, 1.0)
	s2.step({})
	var said := off.land_in
	var gone2 := _until_gone(s2, off, 200)
	t.check(said < 0.0 and String(gone2[0]) == "firecracker_fall", "past the rim: predicted to fall (%.2f), fell" % said)
	# A lying bundle has no prediction.
	var s3 := _stage([Vector3(0, 0, 4)])
	var lying := _place(s3, Vector2(2, 2))
	s3.step({})
	t.check(not lying.lit and lying.land_in == 0.0, "a lying bundle predicts nothing")
	# Mid-flight it counts down without predicting anew; struck again, it predicts again.
	var s4 := _stage([Vector3(0, 0, 6)])
	var fly := _place(s4, Vector2(0, 0))
	fly.apply_hit(Vector2(1, 0), 0.9, 1.0)
	s4.step({})
	var at0 := fly.land
	var in0 := fly.land_in
	for k in 5:
		s4.step({})
	t.check(fly.land.is_equal_approx(at0) and absf(fly.land_in - (in0 - 5.0 * Rules.DT)) < 0.0001,
		"in flight: the same spot, %.2f s left of %.2f" % [fly.land_in, in0])
	fly.apply_hit(Vector2(0, 1), 0.9, 1.0)
	s4.step({})
	t.check(fly.land.z > at0.z + 1.0, "struck again: a new spot (z %.2f)" % fly.land.z)
	t.done()


# --- Sweeping curtains --------------------------------------------------------

## Marks a curtain lane by hand: normal n, offset o, sweeping dir, due now.
func _curtain(s: RoundSim, n: Vector2, o: float, dir: float) -> void:
	var ps := _ps(s)
	ps.curtain_n = n
	ps.curtain_o = o
	ps.curtain_dir = dir
	ps.curtain_warn = Rules.DT * 0.5  # the sweep starts next tick


func test_puppet_stage_curtain_shoves_who_is_in_its_lane() -> void:
	print("puppet stage: a sweeping curtain shoves each fighter in its lane once, along its way")
	var s := _stage([Vector3(0.5, 0, 3), Vector3(6, 0, -2), Vector3(-1.5, 0, -4)])
	_curtain(s, Vector2(1, 0), 0.0, 1.0)
	var shoves: Array = []
	var sweeps := 0
	var b1 := (s.fighters[1] as Fighter).balance
	for k in int((Rules.PUPPET_CURTAIN_SWEEP + 0.2) * Rules.TICK_RATE):
		s.step({})
		shoves.append_array(_events(s, "curtain_shove"))
		sweeps += _events(s, "curtain_sweep").size()
	var ids := shoves.map(func(e: Dictionary) -> int: return int(e["id"]))
	ids.sort()
	t.check(sweeps == 1 and ids == [1, 3], "fighters 1 and 3 in the lane shoved once each, 2 left alone (%s)" % str(ids))
	var f1 := s.fighters[1] as Fighter
	t.check(f1.pos.x > 0.5 + 0.5 and f1.balance < b1, "shoved along the sweep (x %.2f) and lost Balance" % f1.pos.x)
	t.check(_ps(s).curtain_sweep == 0.0 and _ps(s).curtain_warn == 0.0, "the sweep is over")
	# A full-Balance fighter in the lane's middle is shoved, not rung out.
	for k in int(3.0 * Rules.TICK_RATE):
		s.step({})
	t.check(f1.is_in() and Vector2(f1.pos.x, f1.pos.z).length() < _radius() - 1.0,
		"still on the stage after (%.2f, %.2f)" % [f1.pos.x, f1.pos.z])
	# Dodging through it: untouched.
	var s2 := _stage([Vector3(0, 0, 2)])
	var f := s2.fighters[1] as Fighter
	_curtain(s2, Vector2(0, 1), 2.0, -1.0)
	var got := 0
	for k in int((Rules.PUPPET_CURTAIN_SWEEP + 0.1) * Rules.TICK_RATE):
		f.state = Fighter.State.DODGE
		f.state_time = 0.0
		s2.step({})
		got += _events(s2, "curtain_shove").size()
	t.check(got == 0, "a Dodge slips through it")
	# Near the rim at the lane's end, on the line's far side: shoved along the rim, never out.
	var s3 := _stage([Vector3(12.3, 0, 1.5)])
	s3.arena_radius = 13.0
	var g := s3.fighters[1] as Fighter
	_curtain(s3, Vector2(0, 1), -0.5, 1.0)
	var was := Vector2(g.pos.x, g.pos.z).length()
	var shoved := 0
	for k in int((Rules.PUPPET_CURTAIN_SWEEP + 0.1) * Rules.TICK_RATE):
		s3.step({})
		shoved += _events(s3, "curtain_shove").size()
		if shoved > 0 and Vector2(g.vel.x, g.vel.z).length_squared() > 0.0:
			t.check(Vector2(g.vel.x, g.vel.z).dot(Vector2(g.pos.x, g.pos.z)) <= 0.001,
				"near the rim its shove has no outward part")
			break
	t.check(shoved <= 1 and g.is_in(), "at most one (capped) shove, and still on (%.2f from the centre, was %.2f)"
		% [Vector2(g.pos.x, g.pos.z).length(), was])
	t.done()


func test_puppet_stage_curtain_is_marked_first_through_a_fighter() -> void:
	print("puppet stage: a curtain's lane is marked PUPPET_CURTAIN_WARN through a fighter, then sweeps toward the centre")
	var s := _stage([Vector3(5, 0, 5), Vector3(-4, 0, 1)])
	var ps := _ps(s)
	ps.curtain_at = 0.0
	s.step({})
	var warn := _events(s, "curtain_warn")
	var lane_on := false
	for id: int in s.fighters:
		var f := s.fighters[id] as Fighter
		lane_on = lane_on or ps.in_curtain_lane(Vector2(f.pos.x, f.pos.z))
	t.check(warn.size() == 1 and lane_on and ps.curtain_warn > 0.0, "marked, through a fighter")
	t.check(absf(ps.curtain_o) <= 0.3 or signf(ps.curtain_dir) == -signf(ps.curtain_o),
		"it sweeps toward the centre (o %.2f, way %.0f)" % [ps.curtain_o, ps.curtain_dir])
	var e: Dictionary = warn[0]
	t.check(is_equal_approx(float(e["o"]), ps.curtain_o) and is_equal_approx(float(e["w"]), Rules.PUPPET_CURTAIN_HALF_WIDTH)
		and is_equal_approx(float(e["s"]), Rules.PUPPET_CURTAIN_WARN), "the warn event carries the lane")
	var swept_at := -1
	var early := 0
	for k in int((Rules.PUPPET_CURTAIN_WARN + 0.5) * Rules.TICK_RATE):
		s.step({})
		if swept_at < 0 and not _events(s, "curtain_sweep").is_empty():
			swept_at = k + 1
		if swept_at < 0:
			early += _events(s, "curtain_shove").size()
	t.check(early == 0 and absf(float(swept_at) * Rules.DT - Rules.PUPPET_CURTAIN_WARN) < Rules.DT * 1.5,
		"no shove while marked; it sweeps %.2f s later" % (float(swept_at) * Rules.DT))
	t.done()


func test_puppet_stage_curtains_rare_before_the_rage_often_in_it() -> void:
	print("puppet stage: curtains come rarely before the Boss's Rage and often in it")
	var counts: Array[int] = []
	for raging: bool in [false, true]:
		var s := _stage([Vector3(0, 0, 5)])
		_ps(s).curtain_at = Rules.PUPPET_CURTAIN_FIRST
		var ear := EarBoss.new()
		ear.raging = raging
		ear.pos = Vector3(0, 0, -8)
		s.boss = ear
		var n := 0
		var first := -1.0
		for k in int(60.0 * Rules.TICK_RATE):
			s.step({})
			if not _events(s, "curtain_warn").is_empty():
				n += 1
				if first < 0.0:
					first = s.fight_time
		counts.append(n)
		if raging:
			t.check(first > 0.0 and first <= Rules.PUPPET_CURTAIN_RAGE_FIRST + 0.1, "the Rage brings one soon (%.2f s)" % first)
		else:
			t.check(first < 0.0 or first >= Rules.PUPPET_CURTAIN_FIRST - 0.1, "none before PUPPET_CURTAIN_FIRST (%.2f)" % first)
	t.check(counts[0] <= 1 and counts[1] >= 4, "a minute: %d calm, %d in the Rage" % [counts[0], counts[1]])
	t.done()


func test_puppet_stage_bots_step_out_of_a_curtain_lane() -> void:
	print("puppet stage: bot_avoid steers out of a marked lane and away from a lit bundle")
	var s := _stage([Vector3(0, 0, 4)])
	var ps := _ps(s)
	ps.curtain_n = Vector2(1, 0)
	ps.curtain_o = 1.0
	ps.curtain_dir = -1.0
	t.check(ps.bot_avoid(Vector3(1.5, 0, 0)) == Vector2.ZERO, "no lane marked: nothing")
	ps.curtain_warn = 1.0
	var a := ps.bot_avoid(Vector3(1.5, 0, 0))
	var b := ps.bot_avoid(Vector3(0.2, 0, 3))
	t.check(a.x > 0.0 and absf(a.y) < 0.001 and b.x < 0.0, "out to the nearer side (%s, %s)" % [a, b])
	t.check(ps.bot_avoid(Vector3(1.0 + Rules.PUPPET_CURTAIN_HALF_WIDTH + Rules.PUPPET_BOT_CURTAIN_MARGIN + 0.5, 0, 0))
		== Vector2.ZERO, "clear of the lane: nothing")
	ps.curtain_warn = 0.0
	var fc := _place(s, Vector2(-6, 0))
	fc.apply_hit(Vector2(1, 0), 0.8, 1.0)
	s.step({})
	var away := ps.bot_avoid(Vector3(fc.pos.x + 1.0, 0, fc.pos.z))
	t.check(away.x > 0.0, "and away from a lit bundle (%s)" % away)
	t.done()


## Pulls the next curtain in to 2 s away, as a Rage would (with no Boss).
func _often(s: RoundSim) -> void:
	var ps := _ps(s)
	ps.curtain_at = minf(ps.curtain_at, s.fight_time + 2.0)


func test_puppet_stage_curtains_are_deterministic_and_restore_mid_sweep() -> void:
	print("puppet stage: curtains agree on two simulations and restore mid-mark and mid-sweep")
	var sims: Array[RoundSim] = []
	for n in 2:
		var s := _stage([Vector3(0, 0, 5), Vector3(4, 0, 2), Vector3(-5, 0, -1)], true)
		_ps(s).seed_with(77)
		_ps(s).curtain_at = 1.0
		sims.append(s)
	var differ := 0
	var warns := 0
	var shoves := 0
	var saves: Array = []  # [tick, saved state, kind]
	var checks: Dictionary = {}  # tick -> checksum on sims[0]
	for k in int(40.0 * Rules.TICK_RATE):
		for s: RoundSim in sims:
			for id: int in s.fighters:
				var f := s.fighters[id] as Fighter
				if Vector2(f.pos.x, f.pos.z).length() > 9.0:
					f.pos = Vector3(f.pos.x * 0.5, 0, f.pos.z * 0.5)  # keep them on, to be shoved again
			_often(s)
			s.step({})
		warns += _events(sims[0], "curtain_warn").size()
		shoves += _events(sims[0], "curtain_shove").size()
		var sum := SimState.checksum(SimState.capture(sims[0]))
		if sum != SimState.checksum(SimState.capture(sims[1])):
			differ += 1
		checks[k] = sum
		var ps := _ps(sims[0])
		var want := "warn" if ps.curtain_warn > 0.3 else ("sweep" if ps.curtain_sweep > 0.2 else "")
		if want != "" and saves.filter(func(x: Array) -> bool: return x[2] == want).is_empty() and k > 120:
			saves.append([k, SimState.from_bytes(SimState.to_bytes(SimState.capture(sims[0]))), want])
	t.check(warns >= 3 and shoves >= 2 and differ == 0, "%d curtains, %d shoves, checksums never differ (%d did)"
		% [warns, shoves, differ])
	var all_same := saves.size() == 2
	for sv: Array in saves:
		var c := SimState.restore(sv[1]) as RoundSim
		var same := c != null
		for k in range(int(sv[0]) + 1, mini(int(sv[0]) + 240, int(40.0 * Rules.TICK_RATE))):
			for id: int in c.fighters:
				var f := c.fighters[id] as Fighter
				if Vector2(f.pos.x, f.pos.z).length() > 9.0:
					f.pos = Vector3(f.pos.x * 0.5, 0, f.pos.z * 0.5)
			_often(c)
			c.step({})
			if SimState.checksum(SimState.capture(c)) != int(checks[k]):
				same = false
				break
		t.check(same, "restored mid-%s (tick %d), it carries on exactly the same" % [sv[2], sv[0]])
		all_same = all_same and same
	t.check(all_same, "saved both mid-mark and mid-sweep")
	t.done()


## As test_prediction_replay_matches_server, with a curtain marked and
## sweeping: the curtains have no movement hooks, so a fighter replayed from a
## saved state on a synced copy of the stage carries on the same.
func test_puppet_stage_prediction_replay_matches_with_a_curtain() -> void:
	print("puppet stage: replaying a fighter while a curtain sweeps matches")
	var inputs := t.random_inputs(90, 47)
	var s := _stage([Vector3(0, 0, 4)])
	_curtain(s, Vector2(0, 1), 0.0, 1.0)
	s.step({})
	var hz := s.hazard
	var first := t.fighter("light", Vector3(1, 0, -1))
	var saved: Array = []
	for k in inputs.size():
		first.step(inputs[k], Rules.DT, _radius(), hz)
		if k == 39:
			saved = first.to_array()
	var again := Fighter.new()
	again.archetype = "light"
	again.apply_array(saved)
	var again_hz := Hazard.make(ID)
	again_hz.apply_array(hz.to_array())
	for k in range(40, inputs.size()):
		again.step(inputs[k], Rules.DT, _radius(), again_hz)
	t.check(again.pos.is_equal_approx(first.pos) and again.state == first.state,
		"replayed state equals the original with a curtain on the stage")
	t.done()


## Every animal, at zero and full Balance, on the whole stage and the last
## crumbled one, standing where a lane meets the rim at either end and on
## either side of its line: the curtain's shove leaves it standing on the
## boards once it has stopped (Rules.PUPPET_CURTAIN_RIM_KEEP).
func test_puppet_stage_curtain_never_rings_anyone_out() -> void:
	print("puppet stage: a curtain's shove never carries a fighter off the stage, any animal, any Balance")
	var off := 0
	var tried := 0
	var moved := 0
	var worst := ""
	var fastest := 0.0
	for animal: String in Rules.ANIMALS:
		for radius: float in [Rules.PUPPET_FLOOR[0], Rules.PUPPET_FLOOR[Rules.PUPPET_FLOOR.size() - 1]]:
			for balance: float in [0.0, Rules.BALANCE_MAX]:
				for end: float in [-1.0, 1.0]:
					for spot: Array in [[-1.0, 0.15], [1.0, 0.15], [-1.0, 2.0], [1.0, 3.5], [-1.0, 6.0], [1.0, 9.0]]:
						var side: float = spot[0]
						var inset: float = spot[1]
						var rain := inset > 5.0  # a rain puddle in the way, as Monsoon Trumpet's
						var s := RoundSim.new()
						s.setup([{"id": 1, "animal": animal}], ID)
						s.arena_radius = radius
						s.phase = RoundSim.Phase.FIGHT
						s.practice = true
						_ps(s).next_at = 1.0e9
						_ps(s).curtain_at = 1.0e9
						var f := s.fighters[1] as Fighter
						var z := 1.0 + side * 1.6
						var x := end * (sqrt(radius * radius - z * z) - f.stat("radius") - inset)
						f.pos = Vector3(x, 0, z)
						f.balance = balance
						if rain:
							s.hazard.puddles.append([x * 0.5, z, 4.0, 1.0e9])
						_curtain(s, Vector2(0, 1), 1.0, -1.0)
						var top := 0.0
						for k in int(5.0 * Rules.TICK_RATE):
							s.step({})
							top = maxf(top, Vector2(f.vel.x, f.vel.z).length())
							f.balance = balance if k < int(Rules.PUPPET_CURTAIN_SWEEP * Rules.TICK_RATE) + 2 else f.balance
						tried += 1
						fastest = maxf(fastest, top)
						if top > Rules.KNOCKBACK_END_SPEED:
							moved += 1
						if not f.is_in() or f.state == Fighter.State.KNOCKBACK:
							off += 1
							worst = "%s r%.0f bal %.0f end %+.0f side %+.0f inset %.1f" % [animal, radius, balance, end, side, inset]
	t.check(off == 0, "%d stands, %d carried off (%s)" % [tried, off, worst])
	t.check(moved > tried / 2 and fastest > 5.0, "the cap leaves real shoves: %d of %d moved, fastest %.1f m/s"
		% [moved, tried, fastest])
	# While the rim crumbles in, the cap keeps to where it is going.
	var s2 := _stage([Vector3(0, 0, 0)])
	var ear := EarBoss.new()
	ear.pos = Vector3(0, 0, -30)
	ear.floor_to = 13.0
	s2.boss = ear
	var g := s2.fighters[1] as Fighter
	g.pos = Vector3(-12.0, 0, 1.0)
	var near := _ps(s2)._safe_speed(s2, g, Vector2(-12.0, 1.0), Vector2(-1, 0))
	t.check(near == 0.0, "no shove toward a rim that is crumbling past the fighter")
	t.done()


func test_puppet_stage_rests_once_the_boss_is_defeated() -> void:
	print("puppet stage: no curtain and no new bundle once the Boss is Defeated (its collapse, the green eye)")
	var s := _stage([Vector3(0, 0, 5)], true)
	var ear := EarBoss.new()
	ear.raging = true
	ear.pos = Vector3(0, 0, -8)
	s.boss = ear
	_ps(s).curtain_at = 0.5
	_ps(s).next_at = 0.5
	for k in int(1.0 * Rules.TICK_RATE):
		s.step({})
	var marked := _ps(s).curtain_warn > 0.0
	ear.state = Fighter.State.OUT
	var spawns := 0
	var curtains := 0
	for k in int(8.0 * Rules.TICK_RATE):
		s.step({})
		spawns += _events(s, "firecracker_spawn").size()
		curtains += _events(s, "curtain_warn").size() + _events(s, "curtain_sweep").size() + _events(s, "curtain_shove").size()
	t.check(marked and _ps(s).curtain_warn == 0.0 and _ps(s).curtain_sweep == 0.0, "the marked curtain is called off")
	t.check(spawns == 0 and curtains == 0, "nothing new for 8 s (%d bundles, %d curtain events)" % [spawns, curtains])
	t.done()
