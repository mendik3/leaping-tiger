extends RefCounted
## Kickers (GolfFuKickers): fast enough at the lip, a ball flies, flagged in
## flight over rails and the void, and lands; slower, it rolls back; a flight
## meeting a Leg from below is Dunked. On its own test hole test_kickers (a
## kicker at s 30, lift 12 m/s; no right rail from s 40 to 52).

var t: RuleTests

const HOLE := "test_kickers"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func _round() -> RoundSim:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	GolfFuTestKit.put(sim.fighters[1], _at(85.0, 2.0))
	return sim


func _send(sim: RoundSim, from: Vector2, vel: Vector2) -> GongBall:
	var ball := (sim.hazard as GolfFu).ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(vel.x, 0, vel.y)
	return ball


func test_a_fast_ball_flies_off_the_lip_and_lands_on() -> void:
	var sim := _round()
	var course := sim.hazard as GolfFu
	var kickers := course.family("kickers") as GolfFuKickers
	var ball := _send(sim, _at(26.0), Vector2(10, 0))
	var top := 0.0
	var launched := 0
	var landed_at := 0.0
	for i in 150:
		sim.step({})
		top = maxf(top, ball.pos.y)
		for ev: Dictionary in sim.events:
			launched += 1 if String(ev["t"]) == "golf_fu_kickers_launch" else 0
		if launched > 0 and landed_at == 0.0 and not kickers.flying.has(1):
			landed_at = GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z)).x
	var apex := 12.0 * 12.0 / (2.0 * Rules.GRAVITY)
	t.check(launched == 1 and absf(top - apex - Rules.GOLF_FU_KICKER_LIP) < 0.4,
		"at 10 m/s it flies, %.1f m up (%.1f expected)" % [top, apex + Rules.GOLF_FU_KICKER_LIP])
	t.check(landed_at > 36.0 and landed_at < 40.0 and not course.is_lost(1),
		"it lands %.1f m past the lip, its flight flag cleared" % (landed_at - 30.0))
	t.done()


func test_a_slow_ball_rolls_back_off_the_ramp() -> void:
	var sim := _round()
	var ball := _send(sim, _at(27.0), Vector2(6, 0))
	var back := 0
	for i in 30:
		sim.step({})
		for ev: Dictionary in sim.events:
			back += 1 if String(ev["t"]) == "golf_fu_kickers_back" else 0
	t.check(back == 1 and ball.vel.x < 0.0 and ball.pos.y < 0.01, "at 6 m/s it rolls back down (%.1f m/s)" % ball.vel.x)
	t.done()


func test_a_ball_in_flight_crosses_a_rail_a_rolling_one_does_not() -> void:
	# Toward the right rail at a slant: launched, it sails over it into the
	# void (a Dunk); rolled along the same line without the lip, it is kept in.
	var sim := _round()
	var course := sim.hazard as GolfFu
	var ball := _send(sim, _at(29.0, -0.4), Vector2(8.5, 6.5))
	var dunked := false
	for i in 60:
		sim.step({})
		for ev: Dictionary in sim.events:
			dunked = dunked or (String(ev["t"]) == "golf_fu_dunk" and bool(ev["void"]))
	t.check(dunked, "a ball in flight over the rail goes into the void: a Dunk")
	var sim2 := _round()
	var ball2 := _send(sim2, _at(31.0, -0.4), Vector2(8.5, 6.5))
	var kept := true
	for i in 30:
		sim2.step({})
		kept = kept and not (sim2.hazard as GolfFu).is_lost(1)
	t.check(kept, "a rolling ball on the same line is kept in by the rail")
	t.check(ball != null and ball2 != null and course != null, "")
	t.done()


func test_a_flight_meeting_a_leg_from_below_is_dunked() -> void:
	# A flagged ball off the open edge, below the floor, flying back in.
	var sim := _round()
	var course := sim.hazard as GolfFu
	var kickers := course.family("kickers") as GolfFuKickers
	var ball := _send(sim, _at(46.0, 5.8), Vector2(0, -3.0))
	ball.pos.y = -2.0
	ball.vel.y = 2.0
	kickers.flying[1] = 0
	var dunked := false
	for i in 30:
		sim.step({})
		for ev: Dictionary in sim.events:
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	t.check(dunked, "it is Dunked, not popped up onto the Leg")
	t.done()


func test_a_lone_bot_holes_out_past_the_kicker() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
