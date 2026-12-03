extends Hazard
## Bamboo Grove: clusters of solid bamboo stalks (Rules.STALK_SPOTS). Fighters
## cannot walk, dodge or fly through them, and a swing cannot pass one. They
## are cover to hide behind and walls to get pinned against.
##
## When sudden death crumbles the edge past a cluster's centre, that cluster
## falls away with the edge and stops being solid. Which clusters still stand
## is round state, sent to clients in snapshots so prediction agrees.

## Bit i set = cluster i has fallen with the crumbling edge.
var fallen_mask: int = 0


func stalk_count() -> int:
	return Rules.STALK_SPOTS.size()


func is_standing(i: int) -> bool:
	return fallen_mask & (1 << i) == 0


# --- Movement hook (shared, deterministic) --------------------------------

func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var out := pos
	# Clusters never overlap, but a second pass keeps a fighter squeezed
	# between two of them out of both.
	for _pass in 2:
		for i in stalk_count():
			if not is_standing(i):
				continue
			var c: Vector2 = Rules.STALK_SPOTS[i]
			var min_dist: float = Rules.STALK_RADII[i] + radius
			var d := Vector2(out.x - c.x, out.z - c.y)
			var dist := d.length()
			if dist >= min_dist:
				continue
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			out.x = c.x + n.x * min_dist
			out.z = c.y + n.y * min_dist
	return out


# --- Server only ----------------------------------------------------------

func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for i in stalk_count():
		if not is_standing(i):
			continue
		var c: Vector2 = Rules.STALK_SPOTS[i]
		var closest := Geometry2D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) < Rules.STALK_RADII[i]:
			return true
	return false


func round_step(sim: RoundSim) -> void:
	for i in stalk_count():
		if is_standing(i) and (Rules.STALK_SPOTS[i] as Vector2).length() > sim.arena_radius:
			fallen_mask |= 1 << i
			sim.events.append({"t": "stalk_fall", "i": i})


# --- Sync -----------------------------------------------------------------

func to_array() -> Array:
	return [fallen_mask]


func apply_array(a: Array) -> void:
	fallen_mask = int(a[0]) if a.size() > 0 else 0
