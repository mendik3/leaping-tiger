extends RefCounted
## The Drifting Junk (junk_deck): the Giant Octopus's arena and its deck tilt.
## Run through tests/test_rules.gd.

const ID := "junk_deck"

var t: RuleTests


func _radius() -> float:
	return float(Rules.boss("octopus")["radius"])


## A fighting Round on the deck (no Boss: the octopus heaves by hand here),
## fighter k + 1 at spots[k], pandas unless animals says.
func _deck(spots: Array, animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	var s := RoundSim.new()
	s.setup(entries, ID)
	s.arena_radius = _radius()
	for k in spots.size():
		(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.phase = RoundSim.Phase.FIGHT
	return s


func _junk(s: RoundSim) -> JunkDeck:
	return s.hazard as JunkDeck


func _flat(f: Fighter) -> Vector2:
	return Vector2(f.pos.x, f.pos.z)


## Steps n ticks with every fighter put back where it stood after each one,
## so only the deck moves. Returns the ticks until the pull was worn to 0
## (n if it never was).
func _pinned(s: RoundSim, n: int) -> int:
	var spots: Dictionary = {}
	for id: int in s.fighters:
		spots[id] = (s.fighters[id] as Fighter).pos
	for k in n:
		s.step({})
		for id: int in s.fighters:
			(s.fighters[id] as Fighter).pos = spots[id]
		if _junk(s).pull <= 0.0:
			return k + 1
	return n


func test_junk_deck_is_the_octopus_arena_boss_rush_only() -> void:
	print("junk deck: the octopus's arena, on its Boss's radius, only in Boss Rush")
	t.check(Rules.is_boss_arena(ID) and String(Rules.boss_of_arena(ID).get("arena", "")) == ID,
		"a Boss's own arena (Rules.BOSSES octopus)")
	t.check(not Rules.ARENAS.has(ID) and Rules.clean_arena_choice(ID) == Rules.DEFAULT_ARENA,
		"not in the normal arena pick")
	t.check(Rules.clean_arena(ID) == ID and Hazard.make(ID) is JunkDeck, "its Hazard is the JunkDeck")
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "", Rules.BOSS_TEAM_STOCKS, "octopus")
	t.check(s.hazard is JunkDeck and is_equal_approx(s.arena_radius, _radius()) and s.boss != null,
		"a Boss Rush against the octopus is fought on it (radius %.1f)" % s.arena_radius)
	var mast_clear := true
	for id: int in s.fighters:
		mast_clear = mast_clear and _flat(s.fighters[id] as Fighter).length() > Rules.JUNK_MAST_RADIUS + 2.0
	t.check(mast_clear, "the team spawns clear of the mast")
	t.done()


func test_junk_deck_level_until_the_octopus_heaves() -> void:
	print("junk deck: with no heave the deck stays level and nobody slides")
	var s := _deck([Vector3(9, 0, 2), Vector3(-6, 0, -8)])
	var p1 := (s.fighters[1] as Fighter).pos
	var p2 := (s.fighters[2] as Fighter).pos
	for k in 300:
		s.step({})
	t.check(_junk(s).tilt == Vector2.ZERO and _junk(s).pull == 0.0, "level after 10 s")
	t.check((s.fighters[1] as Fighter).pos == p1 and (s.fighters[2] as Fighter).pos == p2, "nobody moved")
	t.done()


func test_junk_deck_heave_tilts_toward_the_pulled_rail_at_a_limited_rate() -> void:
	print("junk deck: a heave leans the deck toward that rail, a limited step a tick")
	var s := _deck([Vector3(6, 0, 0), Vector3(3, 0, 5)])
	var dir := JunkDeck.grip_dir(3)
	_junk(s).heave(dir * 7.0, 1.0)
	t.check(_junk(s).pull_dir.is_equal_approx(dir), "the direction is taken as a unit vector")
	var biggest := 0.0
	var prev := _junk(s).tilt
	for k in 30:
		s.step({})
		biggest = maxf(biggest, _junk(s).tilt.distance_to(prev))
		prev = _junk(s).tilt
	t.check(biggest <= Rules.JUNK_TILT_RATE * Rules.DT + 0.0001,
		"the tilt grows at most %.4f a tick (saw %.4f)" % [Rules.JUNK_TILT_RATE * Rules.DT, biggest])
	var after_1s := _junk(s).tilt_amount()
	t.check(absf(after_1s - Rules.JUNK_TILT_RATE) < 0.02 and _junk(s).low_side().is_equal_approx(dir),
		"after 1 s it leans %.2f toward the pulled rail" % after_1s)
	var half := _deck([Vector3(6, 0, 0), Vector3(3, 0, 5)])
	_junk(half).heave(Vector2(1, 0), 0.4)
	for k in 150:
		half.step({})
	t.check(absf(_junk(half).tilt_amount() - 0.4) < 0.001, "a weaker heave leans the deck only that far")
	_junk(half).heave(Vector2(1, 0), 0.0)
	for k in 30:
		half.step({})
	t.check(_junk(half).tilt == Vector2.ZERO, "letting go (strength 0) settles it level within a second")
	t.done()


func test_junk_deck_slide_is_harder_the_steeper_and_the_lower() -> void:
	print("junk deck: the slide is downhill, harder the steeper the tilt and nearer the low rail")
	var hz := Hazard.make(ID) as JunkDeck
	hz.apply_array([Rules.JUNK_GRIP * 0.9, 0.0])
	t.check(hz.drift(Vector3(12, 0, 0)) == Vector2.ZERO, "below the grip nobody slides")
	hz.apply_array([0.5, 0.0])
	var half := hz.drift(Vector3.ZERO)
	hz.apply_array([1.0, 0.0])
	var full := hz.drift(Vector3.ZERO)
	t.check(half.x > 0.0 and full.x > half.x and is_zero_approx(full.y), "steeper slides faster (%.2f < %.2f m/s)" % [half.x, full.x])
	var low_rail := hz.drift(Vector3(_radius(), 0, 0))
	var high_rail := hz.drift(Vector3(-_radius(), 0, 0))
	t.check(is_equal_approx(low_rail.x, Rules.JUNK_SLIDE_SPEED), "full speed at the low rail (%.2f)" % low_rail.x)
	t.check(is_equal_approx(high_rail.x, Rules.JUNK_SLIDE_SPEED * Rules.JUNK_HIGH_SIDE_SLIDE) and high_rail.x > 0.0,
		"eased at the high rail, but still downhill (%.2f)" % high_rail.x)
	hz.apply_array([0.0, -1.0])
	t.check(hz.drift(Vector3(0, 0, -3)).y < 0.0 and is_zero_approx(hz.drift(Vector3(0, 0, -3)).x), "any direction")
	t.done()


func test_junk_deck_unanswered_full_tilt_tips_the_low_half_off() -> void:
	print("junk deck: a full tilt nobody answers tips everyone standing on the low half off")
	var s := _deck([Vector3(9, 0, 3), Vector3(3, 0, -5)])
	_junk(s).heave(Vector2(1, 0), 1.0)
	var out_at := {}
	for k in 30 * 12:
		s.step({})
		for id: int in s.fighters:
			if not out_at.has(id) and not (s.fighters[id] as Fighter).is_in():
				out_at[id] = k
	t.check(out_at.size() == 2, "both slid over the rail (ticks %s)" % out_at)
	t.check(is_equal_approx(_junk(s).pull, 1.0), "nobody on the high side: the pull never weakened")
	t.done()


func test_junk_deck_walking_uphill_beats_the_slide() -> void:
	print("junk deck: at full tilt even a heavy fighter can walk up from the low rail")
	var hz := Hazard.make(ID) as JunkDeck
	hz.apply_array([1.0, 0.0, 1.0, 1.0, 0.0])
	var f := t.fighter("heavy", Vector3(13, 0, 0))
	for k in 60:
		f.step(t.frame(Vector2(-1, 0)), Rules.DT, _radius(), hz)
	t.check(f.is_in() and f.pos.x < 12.0, "walking uphill for 2 s it gains ground (x = %.2f)" % f.pos.x)
	var still := t.fighter("heavy", Vector3(13, 0, 0))
	for k in 60:
		still.step(t.frame(), Rules.DT, _radius(), hz)
	t.check(still.pos.x > _radius() - 0.5 or not still.is_in(), "standing still it goes over (x = %.2f)" % still.pos.x)
	t.done()


func test_junk_deck_high_side_rights_it_faster_with_more_of_the_team() -> void:
	print("junk deck: the more of the team on the high side, the faster the deck rights")
	var high := [Vector3(-9, 0, 2), Vector3(-8, 0, -3), Vector3(-10, 0, -1), Vector3(-7, 0, 4)]
	var times: Array[int] = []
	for n in range(0, 5):
		var spots: Array = []
		for k in 4:
			# The rest stand right on the centre line: neither side.
			spots.append(high[k] if k < n else Vector3(0, 0, 3.0 + 2.0 * k))
		var s := _deck(spots, ["monkey", "monkey", "monkey", "monkey"])
		_junk(s).heave(Vector2(1, 0), 1.0)
		times.append(_pinned(s, 30 * 30))
	t.check(times[0] == 30 * 30, "nobody up there: the pull holds for 30 s")
	t.check(times[1] < times[0] and times[2] < times[1] and times[3] < times[2] and times[4] < times[3],
		"one, two, three, four fighters up there right it ever sooner (%s ticks)" % [times])
	t.check(times[4] <= 45, "the whole team rights a full heave within 1.5 s (%d ticks)" % times[4])
	var heavy := _deck([Vector3(-9, 0, 2), Vector3(0, 0, 5)], ["panda", "mouse"])
	_junk(heavy).heave(Vector2(1, 0), 1.0)
	var light := _deck([Vector3(-9, 0, 2), Vector3(0, 0, 5)], ["mouse", "panda"])
	_junk(light).heave(Vector2(1, 0), 1.0)
	t.check(_pinned(heavy, 900) < _pinned(light, 900), "a heavy fighter holds the deck better than a light one")
	var deep := _deck([Vector3(-12, 0, 0), Vector3(0, 0, 5)], ["monkey", "monkey"])
	_junk(deep).heave(Vector2(1, 0), 1.0)
	var near := _deck([Vector3(-1.5, 0, 0), Vector3(0, 0, 5)], ["monkey", "monkey"])
	_junk(near).heave(Vector2(1, 0), 1.0)
	t.check(_pinned(deep, 900) < _pinned(near, 900), "standing further up holds it better")
	t.done()


func test_junk_deck_team_holding_the_high_side_stays_aboard() -> void:
	print("junk deck: a team that stands on the high side rights the deck before anyone falls")
	var s := _deck([Vector3(-8, 0, 2), Vector3(-7, 0, -3), Vector3(-9, 0, -1), Vector3(-6, 0, 4)])
	_junk(s).heave(Vector2(1, 0), 1.0)
	var peak := 0.0
	for k in 30 * 6:
		s.step({})
		peak = maxf(peak, _junk(s).tilt_amount())
	var all_in := true
	for id: int in s.fighters:
		all_in = all_in and (s.fighters[id] as Fighter).is_in()
	t.check(all_in and _junk(s).tilt == Vector2.ZERO and _junk(s).pull == 0.0,
		"all four still aboard and the deck level again (it peaked at %.2f)" % peak)
	t.done()


func test_junk_deck_airborne_fighters_weigh_nothing() -> void:
	print("junk deck: a fighter in the air does not hold the deck")
	var s := _deck([Vector3(-9, 0, 0), Vector3(0, 0, 5)])
	_junk(s).heave(Vector2(1, 0), 1.0)
	var grounded := _junk(s).high_side_hold(s)
	(s.fighters[1] as Fighter).pos.y = 2.0
	t.check(grounded > 0.0 and _junk(s).high_side_hold(s) == 0.0, "only on the deck it counts (%.2f)" % grounded)
	t.done()


func test_junk_deck_mast_is_solid_and_blocks_swings() -> void:
	print("junk deck: the mast is solid and a Swing across it is stopped")
	var hz := Hazard.make(ID)
	var out := hz.resolve_solid(Vector3(0.3, 0, 0.1), 0.55)
	t.check(is_equal_approx(Vector2(out.x, out.z).length(), Rules.JUNK_MAST_RADIUS + 0.55), "pushed out of the mast")
	var air := hz.resolve_solid(Vector3(0.2, 4.0, 0), 0.55)
	t.check(air.y == 4.0 and Vector2(air.x, air.z).length() > Rules.JUNK_MAST_RADIUS, "even in the air (it is tall)")
	var s := _deck([Vector3(-4, 0, 0), Vector3(8, 0, 0)])
	for k in 60:
		s.step({1: t.frame(Vector2(1, 0))})
	var f1: Fighter = s.fighters[1]
	t.check(f1.pos.x < 0.0 and _flat(f1).length() >= Rules.JUNK_MAST_RADIUS + f1.stat("radius") - 0.001,
		"walking into it stops in front of it (x = %.2f)" % f1.pos.x)
	t.check(hz.blocks_swing(Vector3(-1.5, 0, 0), Vector3(1.5, 0, 0)), "a Swing across the mast is blocked")
	t.check(not hz.blocks_swing(Vector3(-1.5, 0, 2), Vector3(1.5, 0, 2)), "one beside it is not")
	var spots := [Vector3(-1.45, 0, 0), Vector3(1.45, 0, 0)]
	var open := t.fight_on(Rules.DEFAULT_ARENA, spots[0], spots[1])
	t.swing_at(open, 10, Vector2(1, 0))
	var hit := _deck(spots)
	t.swing_at(hit, 10, Vector2(1, 0))
	t.check((open.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK
		and (hit.fighters[2] as Fighter).state == Fighter.State.NORMAL,
		"the Swing that launches a fighter on the dojo does not reach one behind the mast")
	t.done()


func test_junk_deck_grip_spots_sit_on_the_rail() -> void:
	print("junk deck: the tentacles' grip spots sit on the rail, away from the team's spawn")
	var r := _radius()
	var on_rail := true
	var clear := true
	for i in JunkDeck.grip_count():
		var p := JunkDeck.grip_spot(i, r)
		on_rail = on_rail and is_equal_approx(p.length(), r)
		clear = clear and p.y < Rules.BOSS_SPAWN_Z - 2.0
	t.check(JunkDeck.grip_count() >= 4 and on_rail, "%d spots, every one on the rail" % JunkDeck.grip_count())
	t.check(clear, "none on the team's spawn side")
	t.check(is_equal_approx(JunkDeck.grip_spot(2, 10.0).length(), 10.0), "they follow the Crumbling rim inward")
	t.done()


func test_junk_deck_ground_height_draws_the_slope() -> void:
	print("junk deck: ground_height() follows the tilt, for drawing fighters on the deck")
	var hz := Hazard.make(ID)
	t.check(hz.ground_height(Vector3(10, 0, 3)) == 0.0, "level deck: flat")
	hz.apply_array([1.0, 0.0])
	var drop := tan(deg_to_rad(Rules.JUNK_TILT_MAX_DEG)) * 10.0
	t.check(is_equal_approx(hz.ground_height(Vector3(10, 0, 3)), -drop)
		and is_equal_approx(hz.ground_height(Vector3(-10, 0, -3)), drop)
		and is_zero_approx(hz.ground_height(Vector3(0, 0, 8))), "low side down, high side up, the hinge level")
	t.done()


func test_junk_deck_sync_round_trip() -> void:
	print("junk deck: the tilt and the pull survive to_array / apply_array")
	var s := _deck([Vector3(-6, 0, 3), Vector3(2, 0, -2)])
	_junk(s).heave(JunkDeck.grip_dir(5), 0.8)
	for k in 40:
		s.step({})
	var copy := Hazard.make(ID)
	copy.apply_array(s.hazard.to_array())
	t.check(copy.to_array() == s.hazard.to_array() and _junk(s).tilt != Vector2.ZERO, "round trip keeps %s" % [s.hazard.to_array()])
	copy.apply_array([])
	t.check(copy.drift(Vector3.ZERO) == Vector2.ZERO and (copy as JunkDeck).pull == 0.0, "an empty array is a level deck")
	t.done()


func test_junk_deck_is_deterministic() -> void:
	print("junk deck: the same Round with the same heaves tilts and slides the same")
	var a := _deck([Vector3(5, 0, -2), Vector3(-1, 0, 3)])
	var b := _deck([Vector3(5, 0, -2), Vector3(-1, 0, 3)])
	var inputs := t.random_inputs(400, 31)
	var same := true
	for k in inputs.size():
		for s: RoundSim in [a, b]:
			if k % 120 == 10:
				_junk(s).heave(JunkDeck.grip_dir((k / 120) % JunkDeck.grip_count()), 1.0)
			s.step({1: inputs[k]})
		same = same and a.hazard.to_array() == b.hazard.to_array() \
			and (a.fighters[1] as Fighter).to_array() == (b.fighters[1] as Fighter).to_array() \
			and (a.fighters[2] as Fighter).to_array() == (b.fighters[2] as Fighter).to_array()
	t.check(same, "tilt, pull and fighters identical every tick")
	t.done()


## As test_prediction_replay_matches_server, on the tilted deck: a fighter
## stepped from a saved state with the same deck state carries on exactly the
## same (what a rollback does).
func test_junk_deck_prediction_replay_matches() -> void:
	print("junk deck: replaying a fighter from a saved state on the tilted deck matches")
	var inputs := t.random_inputs(90, 23)
	var hz := Hazard.make(ID)
	hz.apply_array([0.62, -0.55, 0.9, 0.7, -0.7])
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
		"replayed state equals the original on a tilted deck")
	t.done()
