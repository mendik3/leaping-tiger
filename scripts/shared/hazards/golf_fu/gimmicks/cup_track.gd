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


## A ball at rest that the sliding cup reaches is not holed (a parked ball
## would drop within a few seconds otherwise): the cup's rim pushes it along
## ahead of it instead. Only a rolling ball holes.
func ball_step(course: GolfFu, _sim: RoundSim, _id: int, shot: GongBall) -> bool:
	if Vector2(shot.vel.x, shot.vel.z).length() > Rules.GOLF_FU_CUP_TRACK_PARKED or not GolfFuZones.grounded(shot):
		return false
	var cup := course.cup()
	var at := Vector2(shot.pos.x, shot.pos.z)
	var off := at - cup
	if off.length() > Rules.GOLF_FU_CUP_RADIUS + Rules.GOLF_FU_CUP_TRACK_RIM:
		return false
	var later := cup_spot(course.layout(), course.clock + Rules.DT)
	var way := off.normalized() if off.length() > 0.01 else cup.direction_to(later)
	var put := cup + way * (Rules.GOLF_FU_CUP_RADIUS + Rules.GOLF_FU_CUP_TRACK_RIM + 0.01)
	shot.pos.x = put.x
	shot.pos.z = put.y
	shot.vel = Vector3.ZERO
	return true


func cup_at(course: GolfFu, _cup: Vector2) -> Vector2:
	return cup_spot(course.layout(), course.clock)


## Bots: aim where the cup will be when the ball gets there.
## Bots (GolfFuGimmick.bot_shot): near the cup, putt at the end of the
## groove nearer the ball, where the cup lingers, timed to arrive while it is
## there (within GOLF_FU_CUP_TRACK_BOT_TOL m of the end), charged for that
## distance; till then, wait. Its shots are "timed": the ball leaves
## Rules.golf_fu_bot_lead(charge) s after it says go.
func bot_shot(course: GolfFu, _id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	var spec := course.layout()
	var d_cup := ball.distance_to(course.cup())
	var track: Array = spec.get("cup_track", [])
	if track.size() < 3 or d_cup > Rules.GOLF_FU_CUP_TRACK_BOT_NEAR or aim.is_zero_approx():
		return {}
	var arrive := Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_TRACK_BOT_ARRIVE
	if charge <= 0.0:
		# A tap (too near for a Swing; it goes straight on): wait until the cup
		# will be on its line as it gets there.
		var tap_roll := d_cup / maxf(arrive, 0.1)
		var then := cup_spot(spec, course.clock + Rules.golf_fu_bot_lead(0.0) + tap_roll)
		var off := absf((then - ball).cross(aim.normalized()))
		return {"timed": true} if off < Rules.GOLF_FU_CUP_RADIUS * 0.5 else {"wait": true}
	var ends: Array[float] = [float(track[0]), float(track[1])]
	var base: Vector2 = spec["cup"]
	var d: Vector2 = GolfFuPath.path_at(spec, GolfFuPath.path_coords(spec, base).x)[1]
	var right := Vector2(-d.y, d.x)
	var end := ends[0] if ball.distance_to(base + right * ends[0]) < ball.distance_to(base + right * ends[1]) else ends[1]
	var spot := base + right * end
	var need := sqrt(arrive * arrive + 2.0 * Rules.GONG_BALL_FRICTION * ball.distance_to(spot))
	var roll := (need - arrive) / Rules.GONG_BALL_FRICTION
	# The bot plays it at that speed (its own charge for it), letting go as
	# a Swing that sends it there at a power of 1 would (no softer than the
	# softest a bot plays).
	var to := clampf(Rules.golf_fu_charge_for_speed(need, 1.0), Rules.GOLF_FU_BOT_MIN_SWING, Rules.GOLF_FU_BOT_CHARGE_MAX)
	var when := course.clock + Rules.golf_fu_bot_lead(to) + roll
	if absf(across_at(spec, when) - end) > Rules.GOLF_FU_CUP_TRACK_BOT_TOL:
		return {"wait": true}
	return {"aim": ball.direction_to(spot), "speed": need, "timed": true}
