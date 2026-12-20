extends RefCounted
## Golf-Fu bots always finish: a hole ends only when a ball drops (there is no
## time limit), so a bot that never holes out would hang a Room of bots.
## Inputs go through pack()/unpack(), as on the network.

var t: RuleTests

## A generous while for one bot alone on a hole (they take about 15-65 s).
const SOLO_BUDGET := 150.0
## Holes set harder than bots play yet (for skilled players, as the user
## asked): bots there still run, as a crash check, but need not hole out.
const PLAY_ONLY := ["bamboo_bend"]
## And for four bots over the whole course, waits between holes included.
const COURSE_BUDGET := 900.0
## From a random rest spot the bot first walks there from the tee (they take
## up to about 120 s).
const SPOT_BUDGET := 300.0


## Every hole a bot may play: the course's and the test holes.
func _holes() -> Array:
	var out: Array = Rules.GOLF_FU_COURSES.keys()
	out.append_array(Rules.GOLF_FU_TEST_COURSES.keys())
	return out


## One bot alone on `hole`, mid-fight: the seconds it takes to hole out (INF
## if it does not within `budget`). `sprint` holds Sprint whenever it walks;
## a `spot` other than INF is where its ball starts, at rest.
func _solo(hole: String, animal: String, budget: float, sprint := false, spot := Vector2.INF, seed_value := 1) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	if spot != Vector2.INF:
		var ball := course.ball_for(1)
		ball.pos = Vector3(spot.x, 0, spot.y)
		ball.pos.y = course.ground_height(ball.pos)
		ball.vel = Vector3.ZERO
	var brain := BotBrain.new(seed_value)
	for i in ceili(budget / Rules.DT):
		var frame := brain.think_in_sim(s, 1)
		if sprint and frame.move.length_squared() > 0.01:
			frame.sprint = true
		s.step({1: InputFrame.unpack(frame.pack())})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return s.fight_time if course.holed else INF


func test_every_animal_alone_holes_out_on_every_hole() -> void:
	var slowest := 0.0
	var where := ""
	for hole: String in _holes():
		for animal: String in Rules.ANIMALS:
			var took := _solo(hole, animal, SOLO_BUDGET)
			if PLAY_ONLY.has(hole):
				continue  # a crash check only (its own suite: Gate.lone_bots_play)
			t.check(took < SOLO_BUDGET, "a lone %s bot holes out on %s within %.0f s (took %.0f s)" % [animal, hole, SOLO_BUDGET, took])
			if took > slowest:
				slowest = took
				where = "%s on %s" % [animal, hole]
	print("  slowest lone bot: %s, %.0f s" % [where, slowest])
	t.done()


## A random spot a ball can rest at on this hole: on the floor, out of the
## lost-ball zones and clear of anything solid.
func _rest_spot(course: GolfFu, rng: RandomNumberGenerator) -> Vector2:
	var spec := course.layout()
	var spot := Vector2.ZERO
	for tries in 200:
		if GolfFu.winds(spec):
			var along := rng.randf_range(1.0, GolfFu.path_length(spec) - 1.0)
			var w := GolfFu.width_at(spec, along) - Rules.GONG_BALL_RADIUS - 0.05
			spot = GolfFu.path_point(spec, along, rng.randf_range(-w, w))
		else:
			var h: Vector2 = Rules.GOLF_FU_HALF - Vector2.ONE * (Rules.GONG_BALL_RADIUS + 0.05)
			spot = Vector2(rng.randf_range(-h.x, h.x), rng.randf_range(-h.y, h.y))
		var bad := GolfFu.in_lost(spec, spot, 0.3) or not course.on_floor(spot, 0.0, Rules.GONG_BALL_RADIUS)
		for solid: Array in course.solids(0.0):
			if spot.distance_to(solid[0] as Vector2) < float(solid[1]) + Rules.GONG_BALL_RADIUS + 0.02:
				bad = true
		if not bad:
			return spot
	return spot


## Every animal on every hole with its ball at a random (seeded) rest spot,
## the bot starting from the tee: it gets there and holes out.
func test_every_animal_holes_out_from_a_random_spot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var slowest := 0.0
	var where := ""
	for hole: String in _holes():
		var probe := RoundSim.new()
		probe.setup([{"id": 1, "animal": "tiger"}], hole)
		for animal: String in Rules.ANIMALS:
			var spot := _rest_spot(probe.hazard as GolfFu, rng)
			var took := _solo(hole, animal, SPOT_BUDGET, false, spot, rng.randi_range(1, 9999))
			if PLAY_ONLY.has(hole):
				continue
			t.check(took < SPOT_BUDGET, "a lone %s bot holes out on %s from %s (took %.0f s)" % [animal, hole, spot, took])
			if took > slowest:
				slowest = took
				where = "%s on %s from %s" % [animal, hole, spot]
	print("  slowest from a random spot: %s, %.0f s" % [where, slowest])
	t.done()


## Rest spots that once stalled a bot for good: below Dragon Spine's steep
## step (too steep for a heavy to walk up) with the ball above it, at the
## step against the Bumper, and lipping out over and over on the test hole.
func test_the_reviewed_stalls_hole_out() -> void:
	for c: Array in [["dragon_spine", "bear", Vector2(-24.52, 1.41), 1401],
			["dragon_spine", "panda", Vector2(-23.75, 3.46), 1201],
			["dragon_spine", "elephant", Vector2(-2.23, -3.54), 1203],
			["dragon_spine", "kangaroo", Vector2(-3.01, -7.5), 1102],
			["cloud_stair", "rhino", Vector2(29.72, 1.78), 1101],
			["proving_ground", "kangaroo", Vector2(14.63, -19.28), 1301],
			["proving_ground", "tiger", Vector2(4.28, -28.46), 1102]]:
		var took := _solo(c[0], c[1], SPOT_BUDGET, false, c[2], c[3])
		t.check(took < SPOT_BUDGET, "a lone %s bot holes out on %s from %s (took %.0f s)" % [c[1], c[0], c[2], took])
	t.done()


## The bench's stalls: a lone panda tapping at a ball beside it forever, and a
## sprinting elephant walking into a Bumper with its ball just past it.
func test_the_benched_stalls_hole_out() -> void:
	for hole: String in ["serpent_switchback", "pagoda_spiral"]:
		var took := _solo(hole, "panda", SOLO_BUDGET)
		t.check(took < SOLO_BUDGET, "a lone panda bot holes out on %s (%.0f s)" % [hole, took])
	var sprinted := _solo("pagoda_spiral", "elephant", SOLO_BUDGET, true)
	t.check(sprinted < SOLO_BUDGET, "a sprinting elephant bot holes out on pagoda_spiral (%.0f s)" % sprinted)
	t.done()


## A bot does not stand in a Bumper to play a ball resting against it: it
## plays the ball out from a spot it can reach.
func test_a_ball_against_a_bumper_is_played_out() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "elephant"}], "lantern_banks")
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var bumper: Vector3 = Rules.GOLF_FU_COURSES["lantern_banks"]["bumpers"][3]
	var ball := course.ball_for(1)
	# Just past the Bumper's cup side, the cup's line straight across it.
	ball.pos = Vector3(bumper.x + bumper.z + Rules.GONG_BALL_RADIUS + 0.05, 0, bumper.y + 0.6)
	ball.vel = Vector3.ZERO
	var me: Fighter = s.fighters[1]
	me.pos = Vector3(bumper.x - bumper.z - 2.0, 0, bumper.y)
	var brain := BotBrain.new(1)
	var start := ball.pos
	var moved := false
	for i in ceili(10.0 / Rules.DT):
		s.step({1: InputFrame.unpack(brain.think_in_sim(s, 1).pack())})
		moved = moved or ball.pos.distance_to(start) > 1.0
	t.check(moved, "the bot walks round the Bumper and plays its ball (moved %s)" % moved)
	t.done()


## Four bots over the full course, as a Match: every hole is holed and the
## Match ends.
func test_four_bots_finish_a_full_course_match() -> void:
	var m := MatchSim.new()
	var entries: Array = []
	for animal: String in ["panda", "elephant", "mouse", "duck"]:
		entries.append({"id": entries.size() + 1, "animal": animal})
	m.setup(entries, Rules.GOLF_FU_COURSES.keys()[0], false, false, 7, false, 1, false, true)
	var brains := {}
	for id: int in m.ids():
		brains[id] = BotBrain.new(id * 7919 + 3)
	var holed := 0
	for i in ceili(COURSE_BUDGET / Rules.DT):
		var frames := {}
		for id: int in m.ids():
			frames[id] = InputFrame.unpack((brains[id] as BotBrain).think_in_sim(m.sim, id).pack())
		m.step(frames)
		for ev: Dictionary in m.events:
			if ev.get("t", "") == "golf_fu_cup":
				holed += 1
		if m.finished:
			break
	t.check(m.finished and holed == Rules.GOLF_FU_COURSES.size(),
		"four bots finish the whole course within %.0f s (%d of %d holes holed, at %.0f s)" % [
			COURSE_BUDGET, holed, Rules.GOLF_FU_COURSES.size(), m.tick * Rules.DT])
	t.done()
