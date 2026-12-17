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


# --- Cargo crates (the back nine) ---------------------------------------------

## The crates not in `keep` (crate index -> spot) parked along the stern, out
## of the way, so a test can watch one or two alone.
func _only_crates(s: RoundSim, keep: Dictionary) -> void:
	var deck := _junk(s)
	var parked := 0
	for i in deck.crate_count():
		if keep.has(i):
			deck.crate_pos[i] = keep[i]
		else:
			deck.crate_pos[i] = Vector2(-11.0 + 1.6 * parked, -10.5)
			parked += 1
		deck.crate_vel[i] = Vector2.ZERO


## One tick with the fighters in `pin` (ids) put back where they stood, so
## bystanders neither slide off (ending the Round) nor wander.
func _step_pinned(s: RoundSim, pin: Array, inputs: Dictionary = {}) -> void:
	var spots: Dictionary = {}
	for id: int in pin:
		spots[id] = (s.fighters[id] as Fighter).pos
	s.step(inputs)
	for id: int in pin:
		var f: Fighter = s.fighters[id]
		f.pos = spots[id]
		f.vel = Vector3.ZERO


func _overlapping_crates(deck: JunkDeck) -> float:
	var worst := 0.0
	for i in deck.crate_count():
		for j in range(i + 1, deck.crate_count()):
			worst = maxf(worst, Rules.JUNK_CRATE_RADIUS * 2.0 - deck.crate_pos[i].distance_to(deck.crate_pos[j]))
	return worst


func test_junk_deck_crates_stand_clear_of_spawns_mast_and_tentacles() -> void:
	print("junk deck: the cargo crates are lashed clear of the spawns, the mast, the head and the rail spots")
	var r := _radius()
	var spots := Rules.JUNK_CRATE_SPOTS
	t.check(spots.size() >= 4, "%d crates" % spots.size())
	var clear_spawn := true
	for count in range(1, 5):
		for i in count:
			var sp := Vector2((float(i) - float(count - 1) * 0.5) * Rules.BOSS_SPAWN_SPACING, Rules.BOSS_SPAWN_Z)
			for c: Vector2 in spots:
				clear_spawn = clear_spawn and c.distance_to(sp) >= Rules.JUNK_CRATE_RADIUS + Rules.JUNK_CRATE_SPAWN_CLEARANCE
	t.check(clear_spawn, "every spawn spot (1 to 4 fighters) is at least %.1f m clear of a crate" % Rules.JUNK_CRATE_SPAWN_CLEARANCE)
	var clear := true
	var head := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG)) * (r + Rules.OCTOPUS_HEAD_OUT - Rules.OCTOPUS_HEAD_FLOP)
	for c: Vector2 in spots:
		clear = clear and c.length() > Rules.JUNK_MAST_RADIUS + Rules.JUNK_CRATE_RADIUS + 1.5
		clear = clear and c.distance_to(head) > Rules.OCTOPUS_HEAD_RADIUS + Rules.JUNK_CRATE_RADIUS + 1.0
		for g in JunkDeck.grip_count():
			var tentacle_end := JunkDeck.grip_spot(g, r) * (1.0 - Rules.OCTOPUS_TENTACLE_LEN / r)
			clear = clear and c.distance_to(tentacle_end) > Rules.OCTOPUS_TENTACLE_RADIUS + Rules.JUNK_CRATE_RADIUS + 0.5
		for d: Vector2 in spots:
			clear = clear and (c == d or c.distance_to(d) > Rules.JUNK_CRATE_RADIUS * 2.0 + 1.5)
	t.check(clear, "clear of the mast, the flopped head, the tentacles lying on deck and each other")
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}, {"id": 3, "animal": "mouse"},
		{"id": 4, "animal": "rhino"}], "", Rules.BOSS_TEAM_STOCKS, "octopus")
	var deck := _junk(s)
	t.check(deck.crate_count() == spots.size() and not deck.crates_loose(), "a fresh Round: lashed at their spots")
	t.done()


func test_junk_deck_lashed_crates_are_solid_and_stay_put() -> void:
	print("junk deck: lashed down, the crates are solid and never move, even at full tilt")
	var c := Rules.JUNK_CRATE_SPOTS[0]
	var s := _deck([Vector3(c.x - 3.0, 0, c.y), Vector3(-2, 0, 9)])
	_junk(s).heave(Vector2(1, 0), 1.0)
	var events := 0
	var f: Fighter = s.fighters[1]
	var inside := 0.0
	for k in 30 * 6:
		s.step({1: t.frame(Vector2(1, 0))})
		if f.is_in():
			inside = maxf(inside, Rules.JUNK_CRATE_RADIUS + f.stat("radius") - Vector2(f.pos.x, f.pos.z).distance_to(c))
		for ev: Dictionary in s.events:
			if String(ev["t"]).begins_with("junk_crate"):
				events += 1
	var deck := _junk(s)
	var still := true
	for i in deck.crate_count():
		still = still and deck.crate_pos[i] == Rules.JUNK_CRATE_SPOTS[i] and deck.crate_vel[i] == Vector2.ZERO
	t.check(still and events == 0, "6 s at full tilt: every crate where it was lashed")
	t.check(inside < 0.001, "a fighter walking (and sliding) into one never gets inside it (%.3f)" % inside)
	var hz := Hazard.make(ID)
	var out := hz.resolve_solid(Vector3(c.x + 0.2, 0, c.y), 0.5)
	t.check(is_equal_approx(Vector2(out.x, out.z).distance_to(c), Rules.JUNK_CRATE_RADIUS + 0.5), "a fighter is pushed out of one")
	var over := hz.resolve_solid(Vector3(c.x + 0.2, Rules.JUNK_CRATE_HEIGHT + 0.1, c.y), 0.5)
	t.check(is_equal_approx(over.x, c.x + 0.2) and is_equal_approx(over.z, c.y), "one in the air above it passes over")
	t.done()


func test_junk_deck_loose_crates_slide_downhill_in_a_heave() -> void:
	print("junk deck: loose (the back nine), the crates slide downhill when the deck leans, and stop when level")
	# The two fighters stand on the hinge line (neither side), out of the way.
	var s := _deck([Vector3(-13, 0, 0), Vector3(13, 0, 0)])
	var deck := _junk(s)
	deck.loose_crates()
	t.check(deck.crates_loose(), "loose_crates() looses them")
	var loose_events := 0
	for k in 30:
		s.step({})
		for ev: Dictionary in s.events:
			loose_events += 1 if String(ev["t"]) == "junk_crates_loose" else 0
	var still := true
	for i in deck.crate_count():
		still = still and deck.crate_pos[i] == Rules.JUNK_CRATE_SPOTS[i]
	t.check(still, "on a level deck they stay put")
	deck.loose_crates()
	t.check(loose_events == 1 and deck.crate_time > 0.9, "one junk_crates_loose event; calling it again changes nothing")
	deck.heave(Vector2(0, -1), 1.0)
	var before: Array[Vector2] = deck.crate_pos.duplicate()
	var fastest := 0.0
	for k in 60:
		_step_pinned(s, [1, 2])
		for v: Vector2 in deck.crate_vel:
			fastest = maxf(fastest, v.length())
	var downhill := true
	for i in deck.crate_count():
		downhill = downhill and deck.crate_pos[i].y < before[i].y - 0.5
	t.check(downhill, "2 s into a heave toward the stern every crate has slid that way")
	t.check(fastest <= Rules.JUNK_CRATE_MAX_SPEED + 0.0001, "never faster than %.1f m/s (%.2f)" % [Rules.JUNK_CRATE_MAX_SPEED, fastest])
	deck.heave(Vector2(0, -1), 0.0)
	for k in 90:
		_step_pinned(s, [1, 2])
	var stopped := true
	for v: Vector2 in deck.crate_vel:
		stopped = stopped and v == Vector2.ZERO
	t.check(stopped and deck.tilt == Vector2.ZERO, "the deck level again, they slow to a stop")
	t.done()


func test_junk_deck_crates_slide_only_past_their_grip() -> void:
	print("junk deck: a slight lean does not move a crate; the steeper, the faster it goes")
	var speeds: Array[float] = []
	for lean: float in [Rules.JUNK_CRATE_GRIP * 0.9, 0.6, 1.0]:
		var s := _deck([Vector3(0, 0, 9), Vector3(0, 0, 6)])
		_only_crates(s, {0: Vector2(-6, 0)})
		var deck := _junk(s)
		deck.loose_crates()
		deck.tilt = Vector2(lean, 0)
		deck.heave(Vector2(1, 0), lean)
		for k in 15:
			_step_pinned(s, [1, 2])
		speeds.append(deck.crate_vel[0].x)
	t.check(speeds[0] == 0.0 and speeds[1] > 0.0 and speeds[2] > speeds[1], "speeds after 0.5 s: %s" % [speeds])
	t.done()


func test_junk_deck_crates_stop_against_the_mast_rail_and_each_other() -> void:
	print("junk deck: a sliding crate stops against the mast, the rail and another crate, never overboard")
	var s := _deck([Vector3(0, 0, 9), Vector3(0, 0, 6)])
	var deck := _junk(s)
	_only_crates(s, {0: Vector2(-6, 0), 1: Vector2(6, 0.3), 2: Vector2(9, 0.3)})
	deck.loose_crates()
	deck.heave(Vector2(1, 0), 1.0)
	var thuds := 0
	for k in 30 * 8:
		_step_pinned(s, [1, 2])
		for ev: Dictionary in s.events:
			thuds += 1 if String(ev["t"]) == "junk_crate_thud" else 0
	var r := Rules.JUNK_CRATE_RADIUS
	var limit := s.arena_radius - r - Rules.JUNK_CRATE_RAIL_INSET
	var p0 := deck.crate_pos[0]
	t.check(p0.x < 0.0 and absf(p0.length() - (Rules.JUNK_MAST_RADIUS + r)) < 0.05,
		"the crate uphill of the mast rests against it (%s)" % p0)
	var front := deck.crate_pos[2]
	var behind := deck.crate_pos[1]
	t.check(front.length() <= limit + 0.0001 and front.length() > limit - 0.05, "the leading one at the rail (%.2f of %.2f)" % [front.length(), limit])
	t.check(behind.distance_to(front) >= r * 2.0 - 0.05 and behind.distance_to(front) < r * 2.0 + 0.3,
		"the other stopped against it (%.2f apart)" % behind.distance_to(front))
	t.check(thuds >= 2, "they thudded (%d junk_crate_thud events)" % thuds)
	t.done()


func test_junk_deck_crates_never_go_overboard_or_through_each_other() -> void:
	print("junk deck: heaved every which way for a minute, with the rim crumbling in, the crates stay aboard and apart")
	# Only the deck steps (no fighters aboard to hold it or get in the way).
	var s := _deck([Vector3(0, 0, 9), Vector3(0, 0, 6)])
	for id: int in s.fighters:
		(s.fighters[id] as Fighter).state = Fighter.State.OUT
	var deck := _junk(s)
	deck.loose_crates()
	var worst_out := -INF
	var worst_overlap := 0.0
	var travelled := 0.0
	for k in 30 * 60:
		if k % 75 == 0:
			deck.heave(JunkDeck.grip_dir((k / 75 * 3) % JunkDeck.grip_count()), 1.0)
		if k == 30 * 20:
			s.arena_radius = 14.0
		if k == 30 * 40:
			s.arena_radius = 13.0
		var before: Array[Vector2] = deck.crate_pos.duplicate()
		s.events.clear()
		deck.round_step(s)
		for i in deck.crate_count():
			travelled += before[i].distance_to(deck.crate_pos[i])
			worst_out = maxf(worst_out, deck.crate_pos[i].length() - (s.arena_radius - Rules.JUNK_CRATE_RADIUS))
			worst_out = maxf(worst_out, Rules.JUNK_MAST_RADIUS + Rules.JUNK_CRATE_RADIUS - deck.crate_pos[i].length() - 0.001)
		worst_overlap = maxf(worst_overlap, _overlapping_crates(deck))
	t.check(travelled > 50.0, "they really slid about (%.0f m in all)" % travelled)
	t.check(worst_out <= 0.0001, "never past the rail or into the mast (worst %.3f m)" % worst_out)
	t.check(worst_overlap < 0.15, "never more than a sliver into each other (worst %.3f m)" % worst_overlap)
	t.done()


func test_junk_deck_sliding_crate_shoves_a_fighter() -> void:
	print("junk deck: a sliding crate shoves the fighter it runs into (a shove, not a strike)")
	var s := _deck([Vector3(4, 0, 3), Vector3(0, 0, 9)])
	var deck := _junk(s)
	_only_crates(s, {0: Vector2(-4, 3)})
	deck.loose_crates()
	deck.tilt = Vector2(1, 0)
	deck.heave(Vector2(1, 0), 1.0)
	var f: Fighter = s.fighters[1]
	var shoved := {}
	var launched := false
	for k in 90:
		# The fighter walks uphill into the crate's path, so the slide alone
		# does not carry it away first.
		_step_pinned(s, [2], {1: t.frame(Vector2(-1, 0))})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "junk_crate_shove":
				shoved = ev
		launched = launched or f.state == Fighter.State.KNOCKBACK
		if not shoved.is_empty():
			break
	t.check(not shoved.is_empty() and int(shoved.get("id", 0)) == 1 and launched, "it was launched (%s)" % [shoved])
	t.check(f.balance == Rules.BALANCE_MAX and not f.smashed, "no Balance lost: a shove, not a strike")
	t.check(f.vel.x > 0.0 and f.vel.length() <= Rules.JUNK_CRATE_SHOVE_MAX * 1.1, "pushed on downhill (%.2f m/s)" % f.vel.x)
	t.check(deck.crate_vel[0].x < float(shoved.get("s", 0.0)), "the crate lost speed in the shove")
	# A crawling crate only nudges: no launch.
	var slow := _deck([Vector3(-2.85, 0, 0), Vector3(-2, 0, 9)])
	_only_crates(slow, {0: Vector2(-4, 0)})
	_junk(slow).loose_crates()
	_junk(slow).crate_vel[0] = Vector2(Rules.JUNK_CRATE_SHOVE_SPEED * 0.5, 0)
	var g: Fighter = slow.fighters[1]
	slow.step({})
	t.check(g.state == Fighter.State.NORMAL
		and g.pos.x - _junk(slow).crate_pos[0].x >= Rules.JUNK_CRATE_RADIUS + g.stat("radius") - 0.01,
		"a crawling crate just nudges it along (x = %.2f)" % g.pos.x)
	t.done()


func test_junk_deck_rooted_fighter_stops_a_crate() -> void:
	print("junk deck: a Crane in its Lotus Dance does not budge; the crate stops against it")
	var s := _deck([Vector3(-2.2, 0, 0), Vector3(0, 0, 9)], ["crane", "panda"])
	var deck := _junk(s)
	_only_crates(s, {0: Vector2(-5, 0)})
	deck.loose_crates()
	deck.tilt = Vector2(1, 0)
	deck.heave(Vector2(1, 0), 1.0)
	var f: Fighter = s.fighters[1]
	s.step({1: t.frame(Vector2.ZERO, Vector2(1, 0), false, false, false, true)})
	var dancing := f.is_dancing()
	var launched := false
	for k in 50:
		_step_pinned(s, [2], {1: t.frame()})
		launched = launched or f.state == Fighter.State.KNOCKBACK
	t.check(dancing and not launched, "it danced on, unmoved by the crate")
	t.check(deck.crate_pos[0].distance_to(Vector2(f.pos.x, f.pos.z)) >= Rules.JUNK_CRATE_RADIUS + f.stat("radius") - 0.01
		and deck.crate_pos[0].x < f.pos.x,
		"the crate stopped against it (crate at %.2f, crane at %.2f)" % [deck.crate_pos[0].x, f.pos.x])
	t.done()


func test_junk_deck_crates_sync_and_restore_mid_slide() -> void:
	print("junk deck: loose sliding crates survive to_array / apply_array and a save and restore mid-slide")
	var s := _deck([Vector3(-6, 0, 3), Vector3(2, 0, -2)])
	_junk(s).loose_crates()
	_junk(s).heave(JunkDeck.grip_dir(2), 1.0)
	for k in 50:
		s.step({})
	var moving := false
	for v: Vector2 in _junk(s).crate_vel:
		moving = moving or v.length() > 0.5
	var copy := Hazard.make(ID) as JunkDeck
	copy.apply_array(s.hazard.to_array())
	t.check(moving and copy.to_array() == s.hazard.to_array() and copy.crates_loose(), "the round trip keeps crates mid-slide")
	copy.apply_array([0.0, 0.0])
	t.check(not copy.crates_loose() and copy.crate_pos[0] == Rules.JUNK_CRATE_SPOTS[0], "an old short array: lashed at their spots")
	var saved := SimState.from_bytes(SimState.to_bytes(SimState.capture(s)))
	var again := SimState.restore(saved) as RoundSim
	var same := true
	for k in 90:
		s.step({1: t.frame(Vector2(0.3, 1))})
		again.step({1: t.frame(Vector2(0.3, 1))})
		same = same and s.hazard.to_array() == again.hazard.to_array() \
			and (s.fighters[1] as Fighter).to_array() == (again.fighters[1] as Fighter).to_array()
	t.check(same, "restored mid-slide, it slides on exactly the same")
	t.done()


func test_junk_deck_crates_are_deterministic() -> void:
	print("junk deck: the same Round with loose crates and the same heaves slides them the same")
	var a := _deck([Vector3(5, 0, -2), Vector3(-1, 0, 3)])
	var b := _deck([Vector3(5, 0, -2), Vector3(-1, 0, 3)])
	var inputs := t.random_inputs(600, 47)
	var same := true
	var thuds := 0
	for k in inputs.size():
		for s: RoundSim in [a, b]:
			if k == 5:
				_junk(s).loose_crates()
			if k % 100 == 10:
				_junk(s).heave(JunkDeck.grip_dir((k / 100 * 2) % JunkDeck.grip_count()), 1.0)
			s.step({1: inputs[k], 2: inputs[(k * 7) % inputs.size()]})
		for ev: Dictionary in a.events:
			thuds += 1 if String(ev["t"]).begins_with("junk_crate") else 0
		same = same and a.hazard.to_array() == b.hazard.to_array() \
			and (a.fighters[1] as Fighter).to_array() == (b.fighters[1] as Fighter).to_array() \
			and (a.fighters[2] as Fighter).to_array() == (b.fighters[2] as Fighter).to_array()
	t.check(same and thuds > 0, "crates and fighters identical every tick (%d crate events)" % thuds)
	t.done()


func test_junk_deck_bots_step_out_of_a_sliding_crate() -> void:
	print("junk deck: a bot steps sideways out of a crate sliding at it")
	var hz := Hazard.make(ID) as JunkDeck
	hz.loose_crates()
	for i in hz.crate_count():
		hz.crate_pos[i] = Vector2(-11.0 + 1.6 * i, -10.5)
	hz.crate_pos[0] = Vector2(-3, 0.2)
	hz.crate_vel[0] = Vector2(4, 0)
	var away := hz.bot_avoid(Vector3(0, 0, 0))
	t.check(absf(away.y) > 1.0 and absf(away.x) < 0.001, "it steps aside (%s)" % away)
	t.check(hz.bot_avoid(Vector3(-6, 0, 0)) == Vector2.ZERO, "not for one sliding away from it")
	t.done()


func test_junk_deck_crates_leave_the_rim_free_for_the_ledge() -> void:
	print("junk deck: a crate parked at the rail leaves room to hang on the ledge and climb back up")
	var hz := Hazard.make(ID) as JunkDeck
	var r := _radius()
	hz.crate_pos[0] = Vector2(r - Rules.JUNK_CRATE_RADIUS - Rules.JUNK_CRATE_RAIL_INSET, 0)
	var heavy := float(Rules.ARCHETYPES["heavy"]["radius"])
	var hanging := Vector3(r + 0.01, -Rules.LEDGE_HANG_DEPTH, 0)
	t.check(hz.resolve_solid(hanging, heavy) == hanging, "hanging below the deck, it is under the crate's reach")
	var climbed := Vector3(r - heavy, 0, 0)
	t.check(hz.resolve_solid(climbed, heavy) == climbed, "climbed up onto the rim, a heavy fighter fits beside it")
	t.done()


func test_junk_deck_crates_stay_out_of_the_octopus_head() -> void:
	print("junk deck: sliding to the stern, a crate stops against the octopus's head, flopped or not")
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "", Rules.BOSS_TEAM_STOCKS, "octopus")
	s.phase = RoundSim.Phase.FIGHT
	for id: int in s.fighters:
		(s.fighters[id] as Fighter).state = Fighter.State.OUT
	var deck := _junk(s)
	var octopus := s.boss as OctopusBoss
	deck.crate_pos[0] = Vector2(0.2, -6.0)
	for i in range(1, deck.crate_count()):
		deck.crate_pos[i] = Vector2(-8.0 + 2.0 * i, 6.0)  # the others parked toward the bow
	deck.loose_crates()
	deck.heave(Vector2(0, -1), 1.0)
	deck.tilt = Vector2(0, -1)
	var worst := 0.0
	for k in 30 * 6:
		if k == 30 * 3:
			octopus.flop = 1.0  # Stunned: its head flops onto the deck, over the crate
		deck.round_step(s)
		worst = maxf(worst, Rules.OCTOPUS_HEAD_RADIUS + Rules.JUNK_CRATE_RADIUS - deck.crate_pos[0].distance_to(octopus.head_point()))
	t.check(worst < 0.001, "never inside the head (worst %.3f m)" % worst)
	t.check(deck.crate_pos[0].y < -6.5, "it did slide toward the stern (z = %.2f)" % deck.crate_pos[0].y)
	t.done()
