class_name GolfFuCupTrack
extends GolfFuGimmick
## The moving cup (glossary: Moving cup; docs/golf-fu-course.md): the cup
## slides across the path on a groove, from `across from` to `across to` and
## back once a period, a smooth sine of the hole's clock (centred on the
## groove's middle, starting there). A ball holes only where the cup is now
## (GolfFu.cup follows cup_at). No state: the client works it out from the
## fight time. Hole data "cup_track": [across from, across to, period],
## across the path at the hole's cup. Bots lead it (bot_goal). Its look:
## arena_views/golf_fu/cup_track.gd (it draws the cup and its flag).


## test_cup_track: the plain test hole, its cup at s 50 sliding 3 m either
## side every 6 s.
static func test_holes() -> Dictionary:
	return {"test_cup_track": GolfFuZones.test_hole("Moving cup (test)", {"cup_track": [-3.0, 3.0, 6.0]}, 50.0)}


## How far across the path (from the hole's cup) the cup is at time t.
static func across_at(spec: Dictionary, t: float) -> float:
	var track: Array = spec.get("cup_track", [])
	if track.size() < 3:
		return 0.0
	var a := float(track[0])
	var b := float(track[1])
	return (a + b) * 0.5 + (b - a) * 0.5 * sin(TAU * t / float(track[2]))


## The cup's spot at time t.
static func cup_spot(spec: Dictionary, t: float) -> Vector2:
	var cup: Vector2 = spec["cup"]
	var d: Vector2 = GolfFuPath.path_at(spec, GolfFuPath.path_coords(spec, cup).x)[1]
	return cup + Vector2(-d.y, d.x) * across_at(spec, t)


func cup_at(course: GolfFu, _cup: Vector2) -> Vector2:
	return cup_spot(course.layout(), course.clock)


## Bots: aim where the cup will be when the ball gets there.
func bot_goal(course: GolfFu, ball: Vector2, goal: Vector2) -> Vector2:
	if not goal.is_equal_approx(course.cup()):
		return goal
	var arrive := course.clock + ball.distance_to(goal) / Rules.GOLF_FU_CUP_TRACK_BOT_SPEED
	return cup_spot(course.layout(), arrive)
