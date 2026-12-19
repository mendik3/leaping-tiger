extends RefCounted
## The magnet jade (GolfFuMagnets): it bends a passing putt and settles a
## ball against it; bots lead a putt round it. On its own test hole
## test_magnets (a charm 2.8 m right of the cup at s 50).

var t: RuleTests

const HOLE := "test_magnets"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func _roll(from: Vector2, vel: Vector2, ticks: int) -> Array:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(80.0, -2.0))
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(vel.x, 0, vel.y)
	var bumps_late := 0
	for i in ticks:
		sim.step({})
		if i > ticks - 30:
			for ev: Dictionary in sim.events:
				bumps_late += 1 if String(ev["t"]) == "golf_fu_bump" else 0
	return [ball, bumps_late, course]


func test_the_magnet_bends_a_passing_putt() -> void:
	var r: Array = _roll(_at(44.0, 1.2), Vector2(6, 0), 30)
	var ball: GongBall = r[0]
	var course: GolfFu = r[2]
	var across := GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z)).y
	t.check(across > 1.3, "a putt passing it is pulled toward it (across %.2f from 1.2)" % across)
	t.done()


func test_a_ball_left_by_the_charm_comes_to_rest() -> void:
	var r: Array = _roll(_at(50.0, 0.3), Vector2(0, 0.5), 300)
	var ball: GongBall = r[0]
	t.check(Vector2(ball.vel.x, ball.vel.z).length() < 0.01 and int(r[1]) == 0,
		"it settles by the charm, no bumps at the end (%d)" % int(r[1]))
	t.done()


func test_bots_lead_round_it_and_hole_out() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var ball := _at(42.0, 1.5)
	var goal := course.bot_goal(ball, course.cup())
	var spec := course.layout()
	var speed := sqrt(pow(Rules.GOLF_FU_CUP_SPEED * 0.6, 2) + 2.0 * Rules.GONG_BALL_FRICTION * ball.distance_to(course.cup()))
	var led := GolfFuMagnets.nearest_pass(spec, ball, ball.direction_to(goal), speed, course.cup())
	var straight := GolfFuMagnets.nearest_pass(spec, ball, ball.direction_to(course.cup()), speed, course.cup())
	t.check(led <= straight, "its lead passes the cup nearer (%.2f m against %.2f)" % [led, straight])
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, 150.0)
		t.check(took < 150.0, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
