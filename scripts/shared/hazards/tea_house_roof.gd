extends Hazard
## Tea House Roof: sloped tiles. A gable roof whose ridge runs front to back
## (along z) through the arena centre. Each half slopes down to its own side,
## so a fighter standing or walking there drifts toward that low edge.
##
## The slope changes only a fighter's own movement, so it is the drift()
## movement hook: a pure function of position, replayed by client prediction
## (ADR 0003). It does not act during knockback, dodges or while bracing
## (Fighter only applies drift to grounded walking), so bracing holds a
## fighter in place on the tiles.


func drift(pos: Vector3) -> Vector2:
	var from_ridge := absf(pos.x) - Rules.ROOF_RIDGE_HALF_WIDTH
	if from_ridge <= 0.0:
		return Vector2.ZERO
	var strength := Rules.ROOF_DRIFT * smoothstep(0.0, Rules.ROOF_DRIFT_RAMP, from_ridge)
	return Vector2(signf(pos.x) * strength, 0.0)
