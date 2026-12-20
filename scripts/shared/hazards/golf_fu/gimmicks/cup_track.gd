class_name GolfFuCupTrack
extends GolfFuGimmick
## The moving cup (glossary: Moving cup; docs/golf-fu-course.md): the cup
## slides across the path on a groove, from `across from` to `across to` and
## back once a period, a smooth sine of the hole's clock (centred on the
## groove's middle, starting there). A ball holes only where the cup is now
## (GolfFu.cup follows cup_at). No state for the cup: the client works it
## out from the fight time (only each golfer's animal, for the bots). Hole
## data "cup_track": [across from, across to, period], across the path at the
## hole's cup. Bots lead it (bot_goal). Its look:
## arena_views/golf_fu/cup_track.gd (it draws the cup and its flag).


## test_cup_track: the plain test hole, its cup at s 50 sliding 3 m either
## side every 6 s.
static func test_holes() -> Dictionary:
	return {"test_cup_track": GolfFuZones.test_hole("Moving cup (test)", {"cup_track": [-3.0, 3.0, 6.0]}, 50.0)}


## Fighter id -> animal (GolfFuStrike.note_animals): a bot's putt is
## planned with its own power and the charges its Swing can let go at.
var animals: Dictionary = {}


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	animals.clear()


func round_step(_course: GolfFu, sim: RoundSim) -> void:
	GolfFuStrike.note_animals(sim, animals)


func leave(id: int) -> void:
	animals.erase(id)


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


## Bots (GolfFuGimmick.bot_shot): near the cup, a Swing is aimed and
## charged for an end of the groove (the nearer first), where the cup
## lingers, if it will be there (within GOLF_FU_CUP_TRACK_BOT_TOL m) as the
## ball gets there, else for where the cup will be then if that is within
## GOLF_FU_CUP_TRACK_BOT_TURN rad of the bot's own line; till then, wait. A
## tap goes straight on, so it waits for the cup on its line (if it gets that
## far). A Swing whose softest would still cross the groove too fast to drop
## (a light's, near) is played as a tap. No say (no wait) on a line that
## meets no part of the groove (the cup would never come).
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	var spec := course.layout()
	var d_cup := ball.distance_to(course.cup())
	var track: Array = spec.get("cup_track", [])
	if track.size() < 3 or d_cup > Rules.GOLF_FU_CUP_TRACK_BOT_NEAR or aim.is_zero_approx():
		return {}
	aim = aim.normalized()
	var base: Vector2 = spec["cup"]
	var d: Vector2 = GolfFuPath.path_at(spec, GolfFuPath.path_coords(spec, base).x)[1]
	var right := Vector2(-d.y, d.x)
	var ends: Array[float] = [float(track[0]), float(track[1])]
	if not _meets_groove(ball, aim, base + right * ends[0], base + right * ends[1], charge <= 0.0):
		return {}
	var arrive := Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_TRACK_BOT_ARRIVE
	var animal := String(animals.get(id, ""))
	var tap := charge <= 0.0
	if not tap and not animal.is_empty():
		# Even its softest Swing would cross the groove too fast to drop (a
		# light's runs about 24 m): tap it up instead.
		var soft := GolfFuStrike.shot_speed(animal, GolfFuStrike.legal_charge(animal, Rules.GOLF_FU_CUP_TRACK_BOT_LEAST))
		tap = soft * soft - 2.0 * Rules.GONG_BALL_FRICTION * d_cup > Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_SPEED \
			and _meets_groove(ball, aim, base + right * ends[0], base + right * ends[1], true)
	if tap:
		# A tap goes straight on. One that gets as far as the groove waits
		# until the cup will be on its line as it gets there; a shorter one
		# just brings the ball nearer.
		var go := GolfFuStrike.shot_speed(animal, 0.0) if not animal.is_empty() else Rules.GOLF_FU_CUP_SPEED
		var say := {} if charge <= 0.0 else {"charge": 0.0}
		if go * go < 2.0 * Rules.GONG_BALL_FRICTION * d_cup:
			return say
		var then := cup_spot(spec, course.clock + Rules.GOLF_FU_CUP_TRACK_BOT_TAP + d_cup / maxf(arrive, 0.1))
		return say if absf((then - ball).cross(aim)) < Rules.GOLF_FU_CUP_RADIUS * 0.5 else {"wait": true}
	if ball.distance_to(base + right * ends[1]) < ball.distance_to(base + right * ends[0]):
		ends.reverse()
	for end: float in ends:
		var spot := base + right * end
		var plan := _plan(ball, spot, arrive, animal)
		if absf(across_at(spec, course.clock + plan.y) - end) <= Rules.GOLF_FU_CUP_TRACK_BOT_TOL:
			return {"aim": ball.direction_to(spot), "charge": plan.x}
	var lead := course.cup()
	var plan := Vector2.ZERO
	for k in Rules.GOLF_FU_CUP_TRACK_BOT_LEADS:
		plan = _plan(ball, lead, arrive, animal)
		lead = cup_spot(spec, course.clock + plan.y)
	if absf(aim.angle_to(ball.direction_to(lead))) <= Rules.GOLF_FU_CUP_TRACK_BOT_TURN:
		return {"aim": ball.direction_to(lead), "charge": _plan(ball, lead, arrive, animal).x}
	return {"wait": true}


## A putt from `ball` to `spot` arriving at `arrive` m/s by `animal` ("":
## unknown, a power of 1): (the charge to let go at, never below
## GOLF_FU_CUP_TRACK_BOT_LEAST (a Swing, not a tap); the seconds until it gets
## there, the charge included). A charge the animal's Swing can't let go at
## (GolfFuStrike.legal_charge: inside its projectile's window) is played
## softer, just below that window, rather than harder: short, it leaves the
## next putt nearer; a harder one would run past the cup too fast to drop and
## on off the barge's end.
static func _plan(ball: Vector2, spot: Vector2, arrive: float, animal := "") -> Vector2:
	var need := sqrt(arrive * arrive + 2.0 * Rules.GONG_BALL_FRICTION * ball.distance_to(spot))
	var span := Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN
	if animal.is_empty():
		var c := clampf((need - Rules.PROP_KICK_MIN) / span, Rules.GOLF_FU_CUP_TRACK_BOT_LEAST, Rules.GOLF_FU_BOT_CHARGE_MAX)
		return Vector2(c, c * Rules.GOLF_FU_CUP_TRACK_BOT_CHARGE + (need - arrive) / Rules.GONG_BALL_FRICTION)
	var charge := clampf(GolfFuStrike.shot_charge(animal, need), Rules.GOLF_FU_CUP_TRACK_BOT_LEAST, Rules.GOLF_FU_BOT_CHARGE_MAX)
	var real := GolfFuStrike.legal_charge(animal, charge)
	if real > charge + 0.01:
		var time := GolfFuStrike.stat(animal, "charge_time")
		var below := Rules.PROJECTILE_CHARGE - (Rules.PROJECTILE_WINDOW + Rules.DT) / time - 0.01
		if GolfFuStrike.legal_charge(animal, below) <= charge:
			charge = GolfFuStrike.legal_charge(animal, below)
	var speed := GolfFuStrike.shot_speed(animal, charge)
	# (It rolls until it slows to `arrive`, or stops short.)
	var rolls := (speed - maxf(arrive, sqrt(maxf(speed * speed - 2.0 * Rules.GONG_BALL_FRICTION * ball.distance_to(spot), 0.0)))) \
		/ Rules.GONG_BALL_FRICTION
	return Vector2(charge, GolfFuStrike.shot_delay(animal, charge) + rolls)


## Whether a putt from `ball` along `aim` (unit) passes the groove from `a`
## to `b`: straight through it for a tap, else within
## GOLF_FU_CUP_TRACK_BOT_TURN rad of some part of it.
static func _meets_groove(ball: Vector2, aim: Vector2, a: Vector2, b: Vector2, straight: bool) -> bool:
	var turn := 0.0 if straight else Rules.GOLF_FU_CUP_TRACK_BOT_TURN
	var to_a := aim.angle_to(ball.direction_to(a))
	var to_b := aim.angle_to(ball.direction_to(b))
	if minf(absf(to_a), absf(to_b)) <= turn:
		return true
	# Between the two ends, seen from the ball (the groove lies across the line).
	return signf(to_a) != signf(to_b) and absf(to_a) < PI * 0.5 and absf(to_b) < PI * 0.5
