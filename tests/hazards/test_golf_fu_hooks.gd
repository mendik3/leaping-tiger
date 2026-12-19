extends RefCounted
## Every gimmick hook really fires (docs/golf-fu-engine.md): a probe family
## added to a hole overrides each one, and the ball, the rails, the cup and
## sweeps follow it.

var t: RuleTests

const HOLE := "proving_ground"


## A gimmick family that answers every hook in a way a test can see.
class Probe extends GolfFuGimmick:
	var disc_at := Vector2(-10, 0)
	var bounce := 1.0
	var bumps := 0
	var bump_speed := 0.0
	var let_over := false
	var drag_mult := 1.0
	var pace := 1.0
	var struck_ids: Array[int] = []
	var cup_shift := Vector2.ZERO
	var skips: Array = []

	func solids(_course: GolfFu, _t: float, out: Array) -> void:
		out.append(GolfFuSolids.disc(disc_at, 0.6, INF, Vector2.ZERO, key, 7, bounce))

	func ball_bumped(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall, solid: Array, speed: float) -> void:
		if int(solid[GolfFuSolids.TAG]) == 7:
			bumps += 1
			bump_speed = speed

	func rail_hit(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall, _out: Vector2) -> bool:
		return not let_over

	func ball_drag_mult(_course: GolfFu, _at: Vector2) -> float:
		return drag_mult

	func struck(_course: GolfFu, _sim: RoundSim, id: int, shot: GongBall) -> void:
		struck_ids.append(id)
		shot.vel *= pace

	func cup_at(_course: GolfFu, cup: Vector2) -> Vector2:
		return cup + cup_shift

	func swept(_course: GolfFu, _sim: RoundSim, _by: Fighter, _reach: float, _half_arc_deg: float, _width: float,
			_cuts: int, skip: Dictionary) -> Dictionary:
		skips.append(skip.duplicate())
		return {} if skip.has(3) else {3: true}


func _setup(probe: Probe) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	probe.key = "probe"
	probe.disc_at = Vector2(-10, 0)
	course.gimmicks.append(probe)
	GolfFuTestKit.put(s.fighters[1], Vector2(15, 0))
	return s


func _roll(s: RoundSim, from: Vector2, vel: Vector2, seconds: float) -> GongBall:
	var ball := (s.hazard as GolfFu).ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(vel.x, 0, vel.y)
	for i in ceili(seconds / Rules.DT):
		s.step({})
	return ball


func test_a_family_solid_bounces_balls_its_own_way_and_hears_of_it() -> void:
	var speeds: Array[float] = []
	for bounce: float in [1.0, -1.0]:
		var probe := Probe.new()
		probe.bounce = bounce
		var s := _setup(probe)
		var ball := _roll(s, Vector2(-16, 0), Vector2(8, 0), 1.2)
		speeds.append(Vector2(ball.vel.x, ball.vel.z).length())
		t.check(probe.bumps == 1 and probe.bump_speed > 4.0 and ball.pos.x < -10.0,
			"bounce %.1f: the ball comes back off it, and its family heard (%d bumps at %.1f m/s)" % [bounce, probe.bumps, probe.bump_speed])
	t.check(speeds[0] > speeds[1] + 1.0, "its own bounce (1.0) keeps more pace than the usual (%.1f against %.1f m/s)" % [speeds[0], speeds[1]])
	t.done()


func test_a_family_can_let_a_ball_over_a_rail() -> void:
	for over: bool in [false, true]:
		var probe := Probe.new()
		probe.disc_at = Vector2(100, 100)
		probe.let_over = over
		var s := _setup(probe)
		var course := s.hazard as GolfFu
		var ball := _roll(s, Vector2(-5, 2.0), Vector2(0, 9), 1.0)
		var off := course.is_lost(1) or not course.on_floor(Vector2(ball.pos.x, ball.pos.z), Rules.GOLF_FU_HALF.y)
		t.check(off == over, "rail_hit %s: the ball %s" % [not over, "goes over the rail" if off else "is kept on"])
	t.done()


func test_drag_multiplier_and_struck_and_the_cup() -> void:
	var probe := Probe.new()
	probe.disc_at = Vector2(100, 100)
	probe.drag_mult = 0.0
	var s := _setup(probe)
	var course := s.hazard as GolfFu
	var ball := _roll(s, Vector2(-25, 0), Vector2(3, 0), 1.0)
	t.check(absf(ball.vel.x - 3.0) < 0.05, "no felt drag: still 3 m/s after 1 s (%.2f)" % ball.vel.x)
	probe.pace = 0.5
	ball.vel = Vector3(6, 0, 0)
	course.stroke(1)
	s.step({})
	t.check(probe.struck_ids == [1] and absf(ball.vel.x - 3.0) < 0.1,
		"struck: heard before it rolled, and it left at half pace (%.2f m/s)" % ball.vel.x)
	var before := course.to_cup(Vector2(-25, 0))
	probe.cup_shift = Vector2(5, 0)
	t.check(course.cup().is_equal_approx((course.layout()["cup"] as Vector2) + Vector2(5, 0)),
		"cup_at moves the cup (GolfFu.cup)")
	t.check(not is_equal_approx(course.to_cup(Vector2(-25, 0)), before), "and to_cup follows it")
	t.done()


## RoundSim hands a move's struck parts back as skip (cut_skip): the keys
## round-trip to each family as its own indices.
func test_swept_keys_round_trip_per_family() -> void:
	var probe := Probe.new()
	var s := _setup(probe)
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	var cut := course.swept(s, f, 2.0, 60.0, 0.0, Rules.STALK_CUT_SWING)
	t.check(cut.has("probe:3") and cut.size() == 1, "struck parts come back keyed by family (%s)" % str(cut.keys()))
	var again := course.swept(s, f, 2.0, 60.0, 0.0, Rules.STALK_CUT_SHOCKWAVE, cut)
	t.check(again.is_empty() and (probe.skips[1] as Dictionary).has(3), "and go back to it as its own skip")
	t.done()
