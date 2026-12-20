extends RefCounted
## Carry zones (GolfFuCarry, docs/golf-fu-engine.md): its own tests, on its
## own test hole test_carry. Its rollback check and view build also run
## without being listed.

var t: RuleTests

const HOLE := "test_carry"


func _spot(s: float, across := 0.0) -> Vector2:
	return GolfFuPath.path_point(GolfFu.course(HOLE), s, across)


func _carry(s: RoundSim) -> GolfFuCarry:
	return (s.hazard as GolfFu).family("carry") as GolfFuCarry


## A round with the tiger's ball resting in the zone and the tiger walking onto it.
func _picked_up() -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var at := _spot(20.0)
	ball.pos = Vector3(at.x, 0, at.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(s.fighters[1], _spot(18.0))
	for i in roundi(1.0 / Rules.DT):
		s.step({1: t.frame(Vector2.RIGHT)})
		if _carry(s).carrying(1):
			break
	return s


func test_walking_over_your_ball_picks_it_up() -> void:
	var s := _picked_up()
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	t.check(_carry(s).carrying(1), "walking over its own resting ball in the zone picks it up")
	t.check(is_equal_approx(course.walk_mult(1, f.pos), Rules.GOLF_FU_CARRY_WALK) and not course.sprint_ok(1, f.pos),
		"carrying it walks at %.2fx and can't sprint" % Rules.GOLF_FU_CARRY_WALK)
	s.step({1: t.frame(Vector2.RIGHT)})
	var ball := course.ball_for(1)
	t.check(Vector2(ball.pos.x, ball.pos.z).distance_to(Vector2(f.pos.x, f.pos.z)) < 0.01, "the ball rides with it")
	# Outside a zone a ball walked over stays put.
	var s2 := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var c2 := s2.hazard as GolfFu
	var b2 := c2.ball_for(1)
	var out := _spot(45.0)
	b2.pos = Vector3(out.x, 0, out.y)
	b2.vel = Vector3.ZERO
	GolfFuTestKit.put(s2.fighters[1], out)
	s2.step({})
	t.check(not _carry(s2).carrying(1), "outside a carry zone it is not picked up")
	t.done()


func test_a_hit_knocks_it_loose() -> void:
	var s := _picked_up()
	var f: Fighter = s.fighters[1]
	f.launch(Vector3(6, 0, 0))
	s.step({})
	var ball := (s.hazard as GolfFu).ball_for(1)
	t.check(not _carry(s).carrying(1) and ball.pos.y < 0.05, "knocked back, it drops the ball")
	t.check(absf(Vector2(ball.vel.x, ball.vel.z).length() - Rules.GOLF_FU_CARRY_KNOCK) < 0.6,
		"at about %.0f m/s along the knock (%.1f)" % [Rules.GOLF_FU_CARRY_KNOCK, Vector2(ball.vel.x, ball.vel.z).length()])
	t.done()


func test_a_swing_sets_it_down_in_front_and_plays_it() -> void:
	var s := _picked_up()
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	f.facing = Vector2.RIGHT
	var strokes := int(course.strokes[1])
	s.step({1: t.frame(Vector2.ZERO, Vector2.RIGHT, true)})
	s.step({1: t.frame(Vector2.ZERO, Vector2.RIGHT, true)})
	var ball := course.ball_for(1)
	t.check(not _carry(s).carrying(1) and ball.pos.x > f.pos.x + 0.5, "starting a Swing sets it down in front")
	for i in roundi(0.6 / Rules.DT):
		s.step({1: t.frame(Vector2.ZERO, Vector2.RIGHT, true)})
	for i in roundi(0.6 / Rules.DT):
		s.step({1: t.frame(Vector2.ZERO, Vector2.RIGHT, false)})
	t.check(int(course.strokes[1]) == strokes + 1, "and the Swing then plays it (%d strokes)" % int(course.strokes[1]))
	t.done()


func test_leaving_the_zone_sets_it_down_at_its_edge() -> void:
	var s := _picked_up()
	var course := s.hazard as GolfFu
	var dropped := false
	for i in roundi(5.0 / Rules.DT):
		s.step({1: t.frame(Vector2.RIGHT)})
		if not _carry(s).carrying(1):
			dropped = true
			break
	var ball := course.ball_for(1)
	var pc := GolfFuPath.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z))
	t.check(dropped and pc.x > 32.5 and pc.x < 35.0 and ball.pos.y < 0.05,
		"walking out of the zone sets it down in front, at its edge (s %.1f)" % pc.x)
	t.done()


func test_rollback_with_a_carried_ball() -> void:
	var at := _spot(20.0)
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick == 600:
			var f := GolfFuSolo.standing(m.sim)
			var ball := (m.sim.hazard as GolfFu).ball_for(f.id)
			ball.pos = Vector3(at.x, 0, at.y)
			ball.vel = Vector3.ZERO
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.check(int((out["events"] as Dictionary).get("golf_fu_carry_pickup", 0)) > 0, "the replay carried a ball")
	t.done()


func test_bots_carry_up_the_zone() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var at := _spot(15.0)
	ball.pos = Vector3(at.x, 0, at.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(s.fighters[1], _spot(8.0))
	var brain := BotBrain.new(1)
	var carried := false
	var set_down := false
	for i in roundi(20.0 / Rules.DT):
		s.step({1: brain.think_in_sim(s, 1)})
		for ev: Dictionary in s.events:
			carried = carried or String(ev["t"]) == "golf_fu_carry_pickup"
			if String(ev["t"]) == "golf_fu_carry_drop":
				set_down = GolfFuPath.path_coords(course.layout(), Vector2(float(ev["x"]), float(ev["z"]))).x > 32.0
		if set_down:
			break
	t.check(carried and set_down, "a bot picks its ball up and sets it down past the top")
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
