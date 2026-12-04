extends Hazard
## Tea House Roof: sloped tiles. A gable roof whose ridge runs front to back
## (along z) through the arena centre. Each half slopes down to its own side,
## so a fighter standing or walking there drifts toward that low edge.
##
## The slope changes only a fighter's own movement, so it is the drift()
## movement hook: a pure function of position, replayed by client prediction
## (ADR 0003). Fighter applies drift while standing, walking or parrying; it
## does not act during knockback, dodges or swings.


func drift(pos: Vector3) -> Vector2:
	var from_ridge := absf(pos.x) - Rules.ROOF_RIDGE_HALF_WIDTH
	if from_ridge <= 0.0:
		return Vector2.ZERO
	var strength := Rules.ROOF_DRIFT * smoothstep(0.0, Rules.ROOF_DRIFT_RAMP, from_ridge)
	return Vector2(signf(pos.x) * strength, 0.0)


# --- Loose tiles (LooseProps, server only) ----------------------------------
# Flat tiles fighters walk over until a Swing, Signature or Shockwave knocks
# one loose (or a fighter skids across it in knockback). A loose tile skids
# downhill faster and faster, bonks and shatters on whoever it meets, or sails
# off the eave. Their state is synced only for the client view.

var tiles := LooseProps.new(Rules.ROOF_TILE_SPOTS)


func _init() -> void:
	tiles.kind = "tile"
	tiles.radius = Rules.ROOF_TILE_RADIUS
	tiles.mass = Rules.ROOF_TILE_MASS
	tiles.friction = Rules.ROOF_TILE_FRICTION
	tiles.pinned = true
	tiles.shatters = true
	tiles.slope_accel = Rules.ROOF_TILE_SLOPE_ACCEL / Rules.ROOF_DRIFT


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	return tiles.kick(sim, by, reach, half_arc_deg, width, n, skip)


func round_step(sim: RoundSim) -> void:
	tiles.step(sim, self)


func to_array() -> Array:
	return tiles.to_array()


func apply_array(a: Array) -> void:
	tiles.apply_array(a)
