extends RefCounted
## Hole 3, Jade Pavilion (docs/golf-fu-course.md, tools/golf_fu_sketch.py): its
## shape, sticky rice on the tee court, the lacquered halls, no magnet jade
## by the cup, bots (alone and four together), prediction and rollback.

var t: RuleTests

const HOLE := "jade_pavilion"
const Gate := preload("res://tests/hazards/golf_fu/hole_gate.gd")


func test_jade_pavilion_has_the_sketch_shape() -> void:
	Gate.shape(t, HOLE, 161.12, 4.0, 153.0)
	var spec := GolfFu.course(HOLE)
	var h := func(at: float) -> float: return GolfFu.path_height(spec, at).x
	t.check(is_equal_approx(h.call(10.0), 0.0) and is_equal_approx(h.call(75.0), 0.6) and is_equal_approx(h.call(115.0), 0.6)
		and h.call(145.0) > h.call(153.0) and h.call(153.0) > h.call(160.0) + 0.05,
		"the tee court climbs 0.6 m to the lacquered halls; the green drops away past the cup (%.2f, %.2f, %.2f m)" % [
			h.call(145.0), h.call(153.0), h.call(160.0)])
	var narrow := GolfFu.course(HOLE)
	t.check(is_equal_approx(GolfFu.width_at(narrow, 70.0), 3.5) and is_equal_approx(GolfFu.width_at(narrow, 35.0), 6.5),
		"wide felt (13 m at s 35), a 7 m lacquered corridor round the first corner (s 70)")
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedge is needed")
	t.done()


## A putt into the tee court's rice patch stops dead in it.
func test_tee_court_rice_stops_a_ball() -> void:
	var got: Array = Gate.roll(HOLE, Vector2(20.0, 2.7), 9.0, 2.0)
	var course := (got[0] as RoundSim).hazard as GolfFu
	var ball := course.ball_for(1)
	var at := Vector2(ball.pos.x, ball.pos.z)
	var s := course.progress_at(at)
	t.check(GolfFuRice.in_rice(course, at) and s < 24.0 + 0.8 and Vector2(ball.vel.x, ball.vel.z).length() < 0.05,
		"a 9 m/s putt into the rice stops within 0.8 m of its edge (s %.2f)" % s)
	t.done()


## The halls are lacquer from s 62 over the green: a ball barely slows.
func test_the_halls_are_lacquer() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var spec := course.layout()
	var ok := not GolfFuLacquer.on(course, GolfFu.path_point(spec, 60.0, 0.0))
	for s: float in [63.0, 90.0, 116.0, 140.0, 153.0]:
		ok = ok and GolfFuLacquer.on(course, GolfFu.path_point(spec, s, 0.0)) and GolfFuLacquer.on(course, GolfFu.path_point(spec, s, 4.3))
	ok = ok and not GolfFuLacquer.on(course, GolfFu.path_point(spec, 152.0, 5.0))
	t.check(ok, "lacquer from s 62 over the green (4.4 m each side, a felt margin on the wider green), felt before")
	var got: Array = Gate.roll(HOLE, Vector2(66.0, 0.0), 8.0, 1.5)
	var ball := ((got[0] as RoundSim).hazard as GolfFu).ball_for(1)
	var speed := Vector2(ball.vel.x, ball.vel.z).length()
	t.check(speed > 6.0, "8 m/s on the lacquer still rolls at %.1f m/s 1.5 s later" % speed)
	t.done()


## No magnet jade on this hole any more (playtest: "the glowing green thing
## at the end isn't doing anything"): a putt 0.9 m right of the line rolls
## on straight past the cup.
func test_no_magnet_by_the_cup() -> void:
	t.check(not GolfFuPath.course(HOLE).has("magnets"), "Jade Pavilion has no magnet jade")
	var got: Array = Gate.roll(HOLE, Vector2(148.0, 0.9), 4.0, 1.6)
	var course := (got[0] as RoundSim).hazard as GolfFu
	var ball := course.ball_for(1)
	var across := GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z)).y
	t.check(absf(across - 0.9) < 0.15, "a putt 0.9 m right of the line rolls on straight (now %.2f)" % across)
	t.done()


## The beads are heavy and deaden a ball (GOLF_FU_BEAD_BOUNCE): one putted
## into a shut rod on the lacquer comes to rest a few metres short of it,
## not skating far back down the hall.
func test_a_ball_off_shut_beads_stays_near_the_abacus() -> void:
	var got: Array = Gate.roll(HOLE, Vector2(100.0, 0.0), 8.0, 8.0)
	var course := (got[0] as RoundSim).hazard as GolfFu
	var ball := course.ball_for(1)
	var rest := course.progress_at(Vector2(ball.pos.x, ball.pos.z))
	t.check(int((got[1] as Dictionary).get("golf_fu_bump", 0)) > 0 and rest > 102.0 and rest < 109.5,
		"8 m/s into the first rod: it bounces off and rests at s %.1f, just short of the rod at 109.5" % rest)
	t.done()


func test_lone_bots_hole_out_on_jade_pavilion() -> void:
	Gate.lone_bots(t, HOLE, Rules.ANIMALS.keys(), [1])
	t.done()


func test_four_bots_finish_jade_pavilion() -> void:
	Gate.four_bots(t, HOLE)
	t.done()


## Client prediction wading the rice, skidding on the lacquer and in the hall.
func test_prediction_replay_on_jade_pavilion() -> void:
	Gate.prediction(t, HOLE, [Vector2(27.0, 2.7), Vector2(66.0, 0.0), Vector2(116.0, 2.0), Vector2(151.0, 0.0)])
	t.done()


## Rollback with balls sent into the rice, down the hall and past the magnet.
func test_rollback_on_jade_pavilion() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(20.0, 2.7), 9.0], [420, 2, Vector2(66.0, 0.0), 10.0],
		[600, 3, Vector2(148.0, 0.9), 4.0]])
	t.check((got["events"] as Dictionary).has("golf_fu_rice_squelch"), "the rollback run stuck a ball in the rice")
	t.done()
