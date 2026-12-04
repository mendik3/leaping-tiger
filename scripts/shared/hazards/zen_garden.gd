extends Hazard
## Zen Garden: fixed patches of raked sand (Rules.SAND_PATCH_*) that slow
## walking and make knockback slides stop a little sooner. Pure movement
## hooks with no round-time state, so client prediction matches the server.
## Plus the garden's big stone (below), moved by the server only.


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


# --- The big stone (LooseProps, server only) -------------------------------
# Heavy cover: a swing cannot pass it, a plain swing barely rocks it, a spin or
# a Signature sends it rolling into whoever stands beyond, and sand stops it.
# Fighters shove it about sumo style. Its spot is the only synced state.

var stones := LooseProps.new(Rules.ZEN_STONE_SPOTS)


func _init() -> void:
	stones.kind = "stone"
	stones.radius = Rules.ZEN_STONE_RADIUS
	stones.mass = Rules.ZEN_STONE_MASS
	stones.kick_mult = Rules.ZEN_STONE_KICK_MULT
	stones.friction = Rules.ZEN_STONE_FRICTION
	# friction_mult is SAND_FRICTION_MULT in sand: raise it to make that
	# ZEN_STONE_SAND_MULT for the stone.
	stones.friction_power = log(Rules.ZEN_STONE_SAND_MULT) / log(Rules.SAND_FRICTION_MULT)
	stones.cover = true


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	return stones.blocks_swing(from, to)


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	return stones.kick(sim, by, reach, half_arc_deg, width, n, skip)


func round_step(sim: RoundSim) -> void:
	stones.step(sim, self)


func to_array() -> Array:
	return stones.to_array()


func apply_array(a: Array) -> void:
	stones.apply_array(a)
