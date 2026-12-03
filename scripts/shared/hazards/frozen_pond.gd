extends Hazard
## Frozen Pond: a disc of ice (Rules.ICE_RADIUS) in the middle of a snowy
## arena. On the ice, knockback slides much further (Rules.ICE_FRICTION_MULT)
## and walking is a little quicker (Rules.ICE_MOVE_MULT). Off it, nothing
## changes. The pond never moves, so the hazard has no round-time state and
## both hooks are pure functions of the position (safe for prediction).


static func on_ice(pos: Vector3) -> bool:
	return pos.x * pos.x + pos.z * pos.z <= Rules.ICE_RADIUS * Rules.ICE_RADIUS


func move_mult(pos: Vector3) -> float:
	return Rules.ICE_MOVE_MULT if on_ice(pos) else 1.0


func friction_mult(pos: Vector3) -> float:
	return Rules.ICE_FRICTION_MULT if on_ice(pos) else 1.0
