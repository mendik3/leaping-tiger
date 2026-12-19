extends RefCounted
## Hole 1, Bamboo Bend (docs/golf-fu-course.md, tools/golf_fu_sketch.py): its
## shape, the lacquer lane from the pace mark, the bamboo ski-jump, bots
## (alone and four together), prediction and rollback.

var t: RuleTests

const HOLE := "bamboo_bend"
const Gate := preload("res://tests/hazards/golf_fu/hole_gate.gd")


func test_bamboo_bend_has_the_sketch_shape() -> void:
	Gate.shape(t, HOLE, 150.68, 4.0, 146.0)
	var spec := GolfFu.course(HOLE)
	var gauntlet: Array = (spec["walls"] as Array)[0]
	t.check(is_equal_approx(float(gauntlet[0]), 88.5) and is_equal_approx(float(gauntlet[1]), 101.5)
		and is_zero_approx(float(gauntlet[2])) and is_equal_approx(GolfFu.width_at(spec, 95.0), 3.0),
		"the 6 m gauntlet lane has bamboo walls on both sides from 88.5 to 101.5 m")
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedge is needed")
	t.done()


## The polished lane starts at the pace mark (s 78) and runs through the
## gauntlet: a ball there barely slows.
func test_the_lacquer_starts_at_the_pace_mark() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var spec := course.layout()
	t.check(not GolfFuLacquer.on(course, GolfFu.path_point(spec, 77.0, 0.0))
		and GolfFuLacquer.on(course, GolfFu.path_point(spec, 79.0, 1.5))
		and GolfFuLacquer.on(course, GolfFu.path_point(spec, 100.0, 2.0))
		and not GolfFuLacquer.on(course, GolfFu.path_point(spec, 103.0, 0.0)),
		"lacquer from s 78 to the gauntlet's end, not before or after")
	t.done()


## The ski-jump (lip s 87.5, across -1.6): 10.9 m/s or more flies over the
## gauntlet's walls and lands past them; slower is turned back; the
## gauntlet's own line down the middle never touches it.
func test_the_ski_jump_flies_a_hard_ball_over_the_gauntlet() -> void:
	var hard: Array = Gate.roll(HOLE, Vector2(82.0, -1.6), 13.0, 3.0)
	var s: RoundSim = hard[0]
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var landed := course.progress_at(Vector2(ball.pos.x, ball.pos.z))
	t.check(int((hard[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 1 and landed > 101.5
		and int((hard[1] as Dictionary).get("golf_fu_dunk", 0)) == 0,
		"13 m/s at the ski-jump flies, landing past the gauntlet (s %.1f)" % landed)
	var soft: Array = Gate.roll(HOLE, Vector2(82.0, -1.6), 9.0, 1.5)
	t.check(int((soft[1] as Dictionary).get("golf_fu_kickers_back", 0)) == 1
		and int((soft[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 0, "9 m/s is turned back off the ramp")
	var middle: Array = Gate.roll(HOLE, Vector2(80.0, 0.0), 9.0, 1.5)
	t.check(not (middle[1] as Dictionary).has("golf_fu_kickers_back") and not (middle[1] as Dictionary).has("golf_fu_kickers_launch"),
		"a ball down the middle passes the ski-jump by")
	t.done()


func test_lone_bots_hole_out_on_bamboo_bend() -> void:
	Gate.lone_bots(t, HOLE, ["mouse", "tiger", "elephant", "duck", "frog", "rabbit"], [1])
	t.done()


func test_four_bots_finish_bamboo_bend() -> void:
	Gate.four_bots(t, HOLE)
	t.done()


## Client prediction in the quiet lane, on the lacquer and in the gauntlet.
func test_prediction_replay_on_bamboo_bend() -> void:
	Gate.prediction(t, HOLE, [Vector2(16.0, -4.6), Vector2(84.0, 1.0), Vector2(95.0, 0.0)])
	t.done()


## Rollback with balls sent at the ski-jump and down the lacquer.
func test_rollback_on_bamboo_bend() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(82.0, -1.6), 13.0], [420, 2, Vector2(80.0, 0.0), 8.0],
		[600, 3, Vector2(82.0, -1.6), 8.0]])
	var events: Dictionary = got["events"]
	t.check(events.has("golf_fu_kickers_launch") and events.has("golf_fu_kickers_back"),
		"the rollback run launched a ball off the ski-jump and turned one back (%s)" % [events.keys()])
	t.done()
