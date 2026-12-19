extends RefCounted
## Golf-Fu bots always finish: a hole ends only when a ball drops (there is no
## time limit), so a bot that never holes out would hang a Room of bots.
## Inputs go through pack()/unpack(), as on the network.

var t: RuleTests

## A generous while for one bot alone on a hole (they take about 15-65 s).
const SOLO_BUDGET := 150.0
## And for four bots over the whole course, waits between holes included.
const COURSE_BUDGET := 900.0


## Every hole a bot may play: the course's and the test holes.
func _holes() -> Array:
	var out: Array = Rules.GOLF_FU_COURSES.keys()
	out.append_array(Rules.GOLF_FU_TEST_COURSES.keys())
	return out


## One bot alone on `hole`, mid-fight: the seconds it takes to hole out (INF
## if it does not within `budget`). `sprint` holds Sprint whenever it walks.
func _solo(hole: String, animal: String, budget: float, sprint := false) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brain := BotBrain.new(1)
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
			t.check(took < SOLO_BUDGET, "a lone %s bot holes out on %s within %.0f s (took %.0f s)" % [animal, hole, SOLO_BUDGET, took])
			if took > slowest:
				slowest = took
				where = "%s on %s" % [animal, hole]
	print("  slowest lone bot: %s, %.0f s" % [where, slowest])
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
