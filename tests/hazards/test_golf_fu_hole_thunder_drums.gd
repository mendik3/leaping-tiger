extends RefCounted
## Hole 4, Thunder Drums (docs/golf-fu-course.md, tools/golf_fu_sketch.py): its
## shape and Hedges, the gong-wall hairpins, the dais kicker, bots (alone
## and four together), prediction and rollback.

var t: RuleTests

const HOLE := "thunder_drums"
const Gate := preload("res://tests/hazards/golf_fu/hole_gate.gd")


func test_thunder_drums_has_the_sketch_shape() -> void:
	Gate.shape(t, HOLE, 143.69, 4.0, 139.0)
	var spec := GolfFu.course(HOLE)
	var h := func(s: float) -> float: return GolfFu.path_height(spec, s).x
	t.check(is_zero_approx(h.call(20.0)) and is_equal_approx(h.call(80.0), 1.2) and is_equal_approx(h.call(125.0), 2.4)
		and is_equal_approx(h.call(140.0), 2.9), "three terraces at 0, 1.2 and 2.4 m, the dais at 2.9")
	t.check((GolfFuWalls.hedges_needed(spec) as Array).size() == 4, "the tee lawn, the middle terrace (both sides) and the dais need Hedges")
	t.done()


## A knock from the tee lawn toward the middle terrace stops at the Hedge.
func test_the_tee_lawn_hedge_holds_a_knocked_fighter() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "mouse"}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var spec := (s.hazard as GolfFu).layout()
	var f: Fighter = s.fighters[1]
	var at := GolfFu.path_point(spec, 15.0, -4.5)
	f.pos = Vector3(at.x, 0, at.y)
	f.balance = 0.0
	var left := (GolfFu.path_at(spec, 15.0)[1] as Vector2).orthogonal()
	f.apply_hit(left, 1.0, 1.0)
	for i in ceili(3.0 / Rules.DT):
		s.step({})
	var course := s.hazard as GolfFu
	t.check(not s.ringout_times.has(1) and course.progress_at(Vector2(f.pos.x, f.pos.z)) < 30.0,
		"the fighter stays on the tee lawn (progress %.1f)" % course.progress_at(Vector2(f.pos.x, f.pos.z)))
	t.done()


## A hard ball into the first hairpin rings a gong on its outer balustrade.
func test_the_hairpin_gongs_ring() -> void:
	var got: Array = Gate.roll(HOLE, Vector2(34.0, -2.0), 12.0, 2.0)
	t.check((got[1] as Dictionary).has("golf_fu_gong_walls_ring"), "a 12 m/s ball rings a hairpin gong (%s)" % [(got[1] as Dictionary).keys()])
	t.done()


## The dais kicker (lip s 126, 9.5 m/s): faster flies the Slider onto the
## dais; softer rolls back.
func test_the_dais_kicker() -> void:
	var hard: Array = Gate.roll(HOLE, Vector2(122.0, 0.0), 12.0, 2.5)
	var course := (hard[0] as RoundSim).hazard as GolfFu
	var ball := course.ball_for(1)
	var landed := course.progress_at(Vector2(ball.pos.x, ball.pos.z))
	t.check(int((hard[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 1 and (landed > 132.0 or course.holed)
		and not (hard[1] as Dictionary).has("golf_fu_dunk"), "12 m/s flies the Slider onto the dais (s %.1f)" % landed)
	var soft: Array = Gate.roll(HOLE, Vector2(122.0, 0.0), 8.0, 1.5)
	t.check(int((soft[1] as Dictionary).get("golf_fu_kickers_back", 0)) == 1, "8 m/s rolls back off the ramp")
	t.done()


func test_lone_bots_hole_out_on_thunder_drums() -> void:
	Gate.lone_bots(t, HOLE, ["mouse", "tiger", "elephant", "duck", "frog", "rabbit"], [1])
	t.done()


func test_four_bots_finish_thunder_drums() -> void:
	Gate.four_bots(t, HOLE)
	t.done()


## Client prediction by the tee lawn's Hedge, climbing the gong hairpin and
## on the dais.
func test_prediction_replay_on_thunder_drums() -> void:
	Gate.prediction(t, HOLE, [Vector2(15.0, -5.5), Vector2(52.0, 2.0), Vector2(131.0, 3.0)])
	t.done()


## Rollback with balls sent into a gong hairpin and at the dais kicker.
func test_rollback_on_thunder_drums() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(34.0, -2.0), 12.0], [420, 2, Vector2(122.0, 0.0), 12.0],
		[600, 3, Vector2(122.0, 0.0), 8.0]])
	var events: Dictionary = got["events"]
	t.check(events.has("golf_fu_gong_walls_ring") and events.has("golf_fu_kickers_launch"),
		"the rollback run rang a gong and flew the dais kicker (%s)" % [events.keys()])
	t.done()
