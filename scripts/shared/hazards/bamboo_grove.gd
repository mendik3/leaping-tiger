extends Hazard
## Bamboo Grove: clusters of solid bamboo stalks (Rules.STALK_SPOTS). Fighters
## cannot walk, dodge or fly through them, and a swing cannot pass one. They
## are cover to hide behind and walls to get pinned against.
##
## When sudden death crumbles the edge past a cluster's centre, that cluster
## falls away with the edge and stops being solid. Which clusters still stand
## is round state, sent to clients in snapshots so prediction agrees.
##
## Clusters can also be chopped down: a Swing (parried or not), an area
## Signature strike, or a ring, cone or lane Shockwave that sweeps over one
## cuts it (Rules.STALK_CUT_*); pulls, dashes and brush-past Shockwaves don't, and after
## Rules.STALK_HITS cuts it is down for the rest of the Round. Cuts are server
## state too, so they ride in the same snapshot array. A new Round makes a new
## hazard, so every cluster stands again.

## Bit i set = cluster i has fallen with the crumbling edge.
var fallen_mask: int = 0
## Cuts each cluster has taken this Round (Rules.STALK_HITS = chopped down).
var cuts: Array[int] = []


func _init() -> void:
	cuts.resize(stalk_count())


func stalk_count() -> int:
	return Rules.STALK_SPOTS.size()


func is_standing(i: int) -> bool:
	return fallen_mask & (1 << i) == 0 and not is_chopped(i)


func is_chopped(i: int) -> bool:
	return cuts[i] >= Rules.STALK_HITS


## Cuts cluster i can still take before it comes down (0 once it is down).
func hits_left(i: int) -> int:
	return maxi(Rules.STALK_HITS - cuts[i], 0)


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


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	var done := {}
	var at := Vector2(by.pos.x, by.pos.z)
	for i in stalk_count():
		if not is_standing(i) or skip.has(i):
			continue
		var c: Vector2 = Rules.STALK_SPOTS[i]
		if not _in_sweep(at, by.facing, c, Rules.STALK_RADII[i], reach, half_arc_deg, width):
			continue
		done[i] = true
		cuts[i] = mini(cuts[i] + n, Rules.STALK_HITS)
		# Which way the blow went, so the client splinters and topples it that way.
		var d := c - at
		var dir := d.normalized() if d.length() > 0.01 else by.facing
		sim.events.append({"t": "stalk_hit", "i": i, "by": by.id, "left": hits_left(i),
			"dx": dir.x, "dz": dir.y})
	return done


## Whether a cluster of radius r at c overlaps the sweep from `at`.
static func _in_sweep(at: Vector2, facing: Vector2, c: Vector2, r: float, reach: float,
		half_arc_deg: float, width: float) -> bool:
	var d := c - at
	if width > 0.0:
		var along := d.dot(facing)
		return along > -r and along < reach + r and absf(facing.cross(d)) < width + r
	var dist := d.length()
	if dist >= reach + r:
		return false
	if dist <= r or half_arc_deg >= 180.0:
		return true
	# The cluster is a disc: it counts once any part of it is inside the arc.
	var slack := rad_to_deg(asin(r / dist))
	return absf(rad_to_deg(facing.angle_to(d))) <= half_arc_deg + slack


func round_step(sim: RoundSim) -> void:
	for i in stalk_count():
		if is_standing(i) and (Rules.STALK_SPOTS[i] as Vector2).length() > sim.arena_radius:
			fallen_mask |= 1 << i
			sim.events.append({"t": "stalk_fall", "i": i})


# --- Sync -----------------------------------------------------------------

## [fallen_mask, cuts of cluster 0, cuts of cluster 1, ...]
func to_array() -> Array:
	var a: Array = [fallen_mask]
	a.append_array(cuts)
	return a


func apply_array(a: Array) -> void:
	fallen_mask = int(a[0]) if a.size() > 0 else 0
	for i in stalk_count():
		cuts[i] = int(a[i + 1]) if a.size() > i + 1 else 0
