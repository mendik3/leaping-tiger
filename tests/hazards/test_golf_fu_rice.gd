extends RefCounted
## Sticky rice (GolfFuRice): a ball stops dead in it and leaves it slowly,
## fighters wade through it and can't sprint. On its own test hole test_rice
## (a patch at s 40-46 on the right half, one across the whole width at s
## 60-63).

var t: RuleTests

const HOLE := "test_rice"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func test_a_ball_into_rice_stops_within_its_first_half_metre() -> void:
	for speed: float in [6.0, 10.0, 14.6]:
		var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
		var course := sim.hazard as GolfFu
		GolfFuTestKit.put(sim.fighters[1], _at(90.0, 2.0))
		var ball := course.ball_for(1)
		var from := _at(60.0 - speed * 0.3 - 1.0, 0.0)
		ball.pos = Vector3(from.x, 0, from.y)
		ball.vel = Vector3(speed, 0, 0)
		var squelch := 0
		for i in 240:
			sim.step({})
			for ev: Dictionary in sim.events:
				squelch += 1 if String(ev["t"]) == "golf_fu_rice_squelch" else 0
		var into := GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z)).x - 60.0
		t.check(into >= 0.0 and into < 0.6 and squelch == 1,
			"a %.1f m/s ball stops %.2f m into the rice, with one squelch" % [speed, into])
	t.done()


func test_a_ball_struck_out_of_rice_leaves_slower() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(90.0, 2.0))
	var ball := course.ball_for(1)
	var from := _at(61.5)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3.ZERO
	sim.step({})
	ball.vel = Vector3(10, 0, 0)
	course.stroke(1)
	sim.step({})
	var speed := Vector2(ball.vel.x, ball.vel.z).length()
	t.check(speed < 10.0 * Rules.GOLF_FU_RICE_PACE + 0.1 and speed > 10.0 * Rules.GOLF_FU_RICE_PACE - 1.0,
		"struck at 10 m/s in the rice, it leaves at %.1f m/s" % speed)
	for i in 30:
		sim.step({})
	var s_now := GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z)).x
	t.check(s_now > 65.0, "and the rice does not hold it on the way out (at s %.1f a second later)" % s_now)
	t.done()


func test_fighters_wade_rice_and_cannot_sprint() -> void:
	var speeds: Array[float] = []
	for s: float in [10.0, 41.0]:
		var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
		var f: Fighter = sim.fighters[1]
		GolfFuTestKit.put(f, _at(s, 2.5))
		var x := f.pos.x
		var frame := t.frame(Vector2(1, 0))
		frame.sprint = true
		for i in 30:
			sim.step({1: frame})
		speeds.append((f.pos.x - x) / (30 * Rules.DT))
	t.check(speeds[0] > Rules.GOLF_FU_WALK * 1.2, "off the rice a sprint runs %.1f m/s" % speeds[0])
	t.check(absf(speeds[1] - Rules.GOLF_FU_WALK * Rules.GOLF_FU_RICE_WALK) < 0.3,
		"in it a fighter wades at %.1f m/s, sprint or not" % speeds[1])
	t.done()


func test_a_lone_bot_holes_out_through_rice() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
