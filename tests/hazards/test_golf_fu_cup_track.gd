extends RefCounted
## The moving cup (GolfFuCupTrack): it slides on its groove by the clock; a
## ball holes only where it is; bots lead it. On its own test hole
## test_cup_track (s 50, 3 m either side every 6 s).

var t: RuleTests

const HOLE := "test_cup_track"


func test_the_cup_slides_by_the_clock() -> void:
	var spec := GolfFu.course(HOLE)
	t.check(is_equal_approx(GolfFuCupTrack.across_at(spec, 0.0), 0.0)
		and is_equal_approx(GolfFuCupTrack.across_at(spec, 1.5), 3.0)
		and is_equal_approx(GolfFuCupTrack.across_at(spec, 4.5), -3.0), "it starts in the middle, 3 m out at 1.5 s, back at 4.5 s")
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	for i in 45:
		sim.step({})
	t.check(course.cup().is_equal_approx(GolfFuCupTrack.cup_spot(spec, sim.fight_time)), "GolfFu.cup() follows it")
	var fresh := Hazard.make(HOLE) as GolfFu
	fresh.apply_array(course.to_array())
	fresh.clock = sim.fight_time
	t.check(fresh.cup().is_equal_approx(course.cup()), "a fresh client copy puts it in the same place")
	t.done()


## A slow ball rolled across the cup's resting spot when the cup is there or away.
func _rolled_in(when: float) -> bool:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(spec, 20.0, 0.0))
	course.strokes[1] = 1
	while sim.fight_time < when - 0.5:
		sim.step({})
	var spot := GolfFuCupTrack.cup_spot(spec, when)
	var from := spot - Vector2(2.0, 0)
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(4.5, 0, 0)
	for i in 30:
		sim.step({})
		if course.holed:
			return true
	return false


func test_a_ball_holes_only_where_the_cup_is() -> void:
	t.check(_rolled_in(1.5), "rolled at the cup's spot as it gets there, it drops")
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(spec, 20.0, 0.0))
	course.strokes[1] = 1
	for i in 30:
		sim.step({})
	# Through the cup's 1.5 s spot when the cup is at the far side.
	var spot := GolfFuCupTrack.cup_spot(spec, 1.5)
	while sim.fight_time < 4.0:
		sim.step({})
	var ball := course.ball_for(1)
	var from := spot - Vector2(2.0, 0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(4.5, 0, 0)
	for i in 30:
		sim.step({})
	t.check(not course.holed, "the same roll with the cup across the groove runs on")
	t.done()


func test_bots_lead_the_cup_and_hole_out() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var ball := GolfFu.path_point(course.layout(), 40.0, 0.0)
	var goal := course.bot_goal(ball, course.cup())
	var lead := GolfFuCupTrack.cup_spot(course.layout(), course.clock + ball.distance_to(course.cup()) / Rules.GOLF_FU_CUP_TRACK_BOT_SPEED)
	t.check(goal.is_equal_approx(lead), "a bot aims where the cup will be")
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, 150.0)
		t.check(took < 150.0, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
