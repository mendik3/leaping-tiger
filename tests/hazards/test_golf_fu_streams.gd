extends RefCounted
## Stream channels (GolfFuStreams): the flow is a floor for balls and pushes
## fighters; every stream ends in its pool. On its own test hole test_streams
## (s 12 to 44 on the left, into a pond at s 46).

var t: RuleTests

const HOLE := "test_streams"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func test_a_ball_in_the_stream_never_runs_below_the_flow_and_pours_into_the_pool() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(80.0, 2.0))
	var ball := course.ball_for(1)
	var from := _at(16.0, -3.5)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3.ZERO
	var slowest := INF
	var dunked := false
	for i in 300:
		sim.step({})
		if i > 15 and not course.is_lost(1) and not dunked:
			slowest = minf(slowest, ball.vel.x)
		for ev: Dictionary in sim.events:
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	t.check(slowest > Rules.GOLF_FU_STREAMS_SPEED - 0.3, "a ball set down in it runs downstream at %.1f m/s or more" % slowest)
	t.check(dunked, "and pours into the pool at its end: Dunked")
	t.done()


func test_a_struck_ball_keeps_its_extra_pace() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(80.0, 2.0))
	var ball := course.ball_for(1)
	var from := _at(14.0, -3.5)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(12, 0, 0)
	for i in 30:
		sim.step({})
	var felt := 12.0 - Rules.GONG_BALL_FRICTION * 30 * Rules.DT
	t.check(absf(ball.vel.x - felt) < 0.05, "a 12 m/s ball slows only by the felt (%.1f m/s after %.1f s)" % [ball.vel.x, 30 * Rules.DT])
	t.done()


func test_fighters_in_the_stream_drift_downstream() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = sim.fighters[1]
	GolfFuTestKit.put(f, _at(20.0, -3.5))
	var x := f.pos.x
	for i in 60:
		sim.step({1: t.frame()})
	var drift := (f.pos.x - x) / (60 * Rules.DT)
	t.check(absf(drift - Rules.GOLF_FU_STREAMS_PUSH) < 0.1, "standing in it, a fighter drifts %.1f m/s downstream" % drift)
	t.done()


func test_bots_aim_clear_of_the_stream_and_hole_out() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var goal := (course.family("streams") as GolfFuStreams).aim_goal(course, _at(8.0, -1.0), _at(40.0, -3.5))
	t.check(GolfFu.path_coords(course.layout(), goal).y > -1.6, "a putt aimed into the stream is moved across, clear of it")
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
