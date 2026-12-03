extends Hazard
## Tea House Roof: sloped tiles. The ridge runs along the x axis at z = 0 and
## each side of the roof slopes down toward its eave. Standing or walking on a
## slope drifts a fighter straight down it, away from the ridge, a little
## faster near the eave. A narrow strip along the ridge is flat.
##
## Pure movement hazard: drift() depends only on the position, so the client
## predicts it exactly (ADR 0003). Fighter applies drift only while standing,
## walking or charging, so bracing holds a fighter in place. No round state,
## no round_step.


func drift(pos: Vector3) -> Vector2:
	var from_ridge := absf(pos.z)
	if from_ridge <= Rules.ROOF_RIDGE_HALF_WIDTH:
		return Vector2.ZERO
	var down := clampf((from_ridge - Rules.ROOF_RIDGE_HALF_WIDTH)
		/ (Rules.ARENA_RADIUS - Rules.ROOF_RIDGE_HALF_WIDTH), 0.0, 1.0)
	var speed := lerpf(Rules.ROOF_DRIFT_MIN, Rules.ROOF_DRIFT_MAX, down)
	return Vector2(0.0, signf(pos.z) * speed)
