class_name GolfFuMagnets
extends GolfFuGimmick
## The magnet jade (glossary: Magnet jade; docs/golf-fu-course.md): a jade
## charm that bends passing balls. Within its radius a rolling ball is turned
## toward it: Rules.GOLF_FU_MAGNETS_PULL m/s² x (1 - distance / radius), only
## square to its way (it never speeds a ball up or holds it), faded in from
## GOLF_FU_MAGNETS_MOVING to GOLF_FU_MAGNETS_FULL m/s, so a slow or resting
## ball is left alone and nothing is glued to the charm. The charm itself is
## a GOLF_FU_MAGNETS_CHARM m Bumper. Fighters feel nothing.
## Pure functions of where the ball is: no state. Hole data "magnets":
## [Vector3(s, across, radius), ...]. Bots lead a putt round it (bot_goal).
## Its look: arena_views/golf_fu/magnets.gd. Events: golf_fu_magnets_snap
## (x, z, speed) as a ball strikes the charm.


## test_magnets: the plain test hole with a charm 2.8 m right of a cup on
## the first Leg (s 50).
static func test_holes() -> Dictionary:
	return {"test_magnets": GolfFuZones.test_hole("Magnet jade (test)",
		{"magnets": [Vector3(50.0, 2.8, 4.5)]}, 50.0, 5.5)}


func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for m: Vector3 in spec.get(key, []):
		var at := GolfFuPath.path_point(spec, m.x, m.y)
		out.append(Vector3(at.x, at.y, m.z))
	spec["magnet_charms"] = out


## The pull (m/s², x z) on a ball here from every charm.
static func pull_at(spec: Dictionary, at: Vector2, vel: Vector2) -> Vector2:
	var speed := vel.length()
	var fade := clampf((speed - Rules.GOLF_FU_MAGNETS_MOVING) / (Rules.GOLF_FU_MAGNETS_FULL - Rules.GOLF_FU_MAGNETS_MOVING),
		0.0, 1.0)
	if fade <= 0.0:
		return Vector2.ZERO
	var way := vel / speed
	var out := Vector2.ZERO
	var touch := Rules.GOLF_FU_MAGNETS_CHARM + Rules.GONG_BALL_RADIUS
	for m: Vector3 in spec.get("magnet_charms", []):
		var to := Vector2(m.x, m.y) - at
		var d := to.length()
		if d < m.z and d > touch:
			var pull := to / d * Rules.GOLF_FU_MAGNETS_PULL * (1.0 - d / m.z)
			out += pull - way * pull.dot(way)
	return out * fade


func after_roll(course: GolfFu, _sim: RoundSim, _id: int, shot: GongBall) -> void:
	if not GolfFuZones.grounded(shot):
		return
	var flat := Vector2(shot.vel.x, shot.vel.z)
	var turned := flat + pull_at(course.layout(), Vector2(shot.pos.x, shot.pos.z), flat) * Rules.DT
	turned = turned.normalized() * flat.length() if not turned.is_zero_approx() else flat
	shot.vel.x = turned.x
	shot.vel.z = turned.y


func solids(course: GolfFu, _t: float, out: Array) -> void:
	var charms: Array = course.layout().get("magnet_charms", [])
	for i in charms.size():
		var m: Vector3 = charms[i]
		out.append(GolfFuSolids.disc(Vector2(m.x, m.y), Rules.GOLF_FU_MAGNETS_CHARM, INF, Vector2.ZERO, key, i))


func ball_bumped(_course: GolfFu, sim: RoundSim, _id: int, shot: GongBall, _solid: Array, speed: float) -> void:
	if speed > Rules.GOLF_FU_MAGNETS_SNAP_SPEED:
		sim.events.append({"t": "golf_fu_magnets_snap", "x": shot.pos.x, "z": shot.pos.z, "speed": speed})


## Where a ball sent from `from` along `dir` at `speed` passes nearest
## `target` (a simple roll: felt drag, the charms' pull; for bots).
static func nearest_pass(spec: Dictionary, from: Vector2, dir: Vector2, speed: float, target: Vector2) -> float:
	var at := from
	var v := dir * speed
	var best := at.distance_to(target)
	for i in Rules.GOLF_FU_MAGNETS_BOT_TICKS:
		at += v * Rules.DT
		var turned := v + pull_at(spec, at, v) * Rules.DT
		v = (turned.normalized() * v.length() if not turned.is_zero_approx() else v).move_toward(Vector2.ZERO,
			Rules.GONG_BALL_FRICTION * Rules.DT)
		best = minf(best, at.distance_to(target))
		if v.length_squared() < 0.01:
			break
	return best


## Bots: a putt whose line passes a charm is turned (the first of a fixed
## set of turns) so the pull bends it back onto the goal.
func aim_goal(course: GolfFu, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	var near := false
	for m: Vector3 in spec.get("magnet_charms", []):
		var c := Vector2(m.x, m.y)
		near = near or Geometry2D.get_closest_point_to_segment(c, ball, goal).distance_to(c) < m.z
	if not near:
		return goal
	var d := ball.distance_to(goal)
	var arrive := Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_MAGNETS_BOT_ARRIVE
	var speed := sqrt(arrive * arrive + 2.0 * Rules.GONG_BALL_FRICTION * d)
	var straight := ball.direction_to(goal)
	var best := goal
	var best_miss := nearest_pass(spec, ball, straight, speed, goal)
	for k in range(1, Rules.GOLF_FU_MAGNETS_BOT_TURNS + 1):
		for side: float in [1.0, -1.0]:
			var dir := straight.rotated(side * k * Rules.GOLF_FU_MAGNETS_BOT_STEP)
			var miss := nearest_pass(spec, ball, dir, speed, goal)
			if miss < best_miss - 0.01:
				best_miss = miss
				best = ball + dir * d
	return best

## Bots (GolfFuGimmick.bot_shot): the putt turned onto aim_goal's line.
func bot_shot(course: GolfFu, _id: int, ball: Vector2, aim: Vector2, _charge: float) -> Dictionary:
	if aim.is_zero_approx():
		return {}
	return GolfFuZones.bot_aim(ball, aim, aim_goal(course, ball, GolfFuZones.bot_target(course, ball, aim)))
