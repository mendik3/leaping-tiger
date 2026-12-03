extends Hazard
## Zen Garden: fixed patches of raked sand (Rules.SAND_PATCH_*) that slow
## walking and make knockback slides stop a little sooner. Pure movement
## hooks with no round-time state, so client prediction matches the server.


## Whether a spot on the ground lies in any sand patch.
static func in_sand(pos: Vector3) -> bool:
	var p := Vector2(pos.x, pos.z)
	for i in Rules.SAND_PATCH_CENTRES.size():
		var r := Rules.SAND_PATCH_RADII[i]
		if p.distance_squared_to(Rules.SAND_PATCH_CENTRES[i]) <= r * r:
			return true
	return false


func move_mult(pos: Vector3) -> float:
	return Rules.SAND_MOVE_MULT if in_sand(pos) else 1.0


func friction_mult(pos: Vector3) -> float:
	return Rules.SAND_FRICTION_MULT if in_sand(pos) else 1.0
