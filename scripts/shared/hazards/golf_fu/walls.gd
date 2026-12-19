class_name GolfFuWalls
extends RefCounted
## Tall walls on a winding Golf-Fu hole (docs/golf-fu-engine.md): Hedges,
## balustrades and the gauntlet's bamboo walls. A wall is full height in the
## simulation: no fighter crosses it however it moves (walking, knocked,
## gliding, dashing, at any height), and it keeps balls in like a rail, even
## where the rail is open. Two kinds of data on a hole:
## - "walls": edge walls along the band's edge, [s from, s to, side, kind]:
##   side -1 the left edge, 1 the right, 0 both (as "open"); kind is only for
##   the look ("hedge", "bamboo", "balustrade").
## - "along": {"segments": [[Vector2(s, across) from, to, half-thickness,
##   kind]]}: free-standing straight walls on the floor (dividers, a ring's
##   pieces): solids in the solids registry (GolfFuSolids), as tall as a
##   Bumper. Like every solid they push fighters out near the ground only
##   (within SWING_MAX_HEIGHT_DIFF) and by where they are, so make one at
##   least as thick as a fast knock moves in a tick (about 0.5 m half).
##
## An edge wall holds a fighter by where it is, not where it came from (a
## movement hook only knows the spot): within Rules.GOLF_FU_WALL_DEPTH m past
## the edge a fighter is still "inside" if it is nearer the edge than the
## depth's middle, and is put back inside; further out it is put back
## outside. So it holds against anything that moves less than half the depth
## plus a radius in one tick (KNOCKBACK_SPEED_MAX moves 0.93 m).


## Turns "along" segments into (x, z) (spec["segments"]: [a, b, half, kind]).
static func resolve(spec: Dictionary, along: Dictionary) -> void:
	for wall: Array in along.get("segments", []):
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		(spec["segments"] as Array).append([GolfFuPath.path_point(spec, a.x, a.y), GolfFuPath.path_point(spec, b.x, b.y),
			float(wall[2]), String(wall[3]) if wall.size() > 3 else "balustrade"])


## Whether an edge wall stands at distance s on this side (-1 left, 1 right).
static func walled(spec: Dictionary, s: float, side: float) -> bool:
	for wall: Array in spec.get("walls", []):
		var z := float(wall[2])
		if s >= float(wall[0]) and s <= float(wall[1]) and (is_zero_approx(z) or signf(z) == signf(side)):
			return true
	return false


static func has_walls(spec: Dictionary) -> bool:
	return not (spec.get("walls", []) as Array).is_empty()


## The wall segments as solids (GolfFuSolids), added to `out`.
static func solids(spec: Dictionary, out: Array) -> void:
	for wall: Array in spec.get("segments", []):
		out.append(GolfFuSolids.segment(wall[0], wall[1], float(wall[2]), INF))


## A fighter of this radius at this spot (x, z), held on its side of any edge
## wall: the spot it ends up at. Spots on a floor piece (a bridge leaving the
## band) are left alone.
static func hold(spec: Dictionary, at: Vector2, radius: float) -> Vector2:
	if not has_walls(spec):
		return at
	var near := GolfFuPath.path_nearest(spec, at)
	var point: Vector2 = near[0]
	var s := float(near[1])
	var off := at - point
	var dist := off.length()
	var w := GolfFuPath.width_at(spec, s)
	if dist <= w - radius or dist >= w + Rules.GOLF_FU_WALL_DEPTH + radius or dist < 0.0001:
		return at
	var d: Vector2 = GolfFuPath.path_at(spec, s)[1]
	if not walled(spec, s, signf(off.dot(Vector2(-d.y, d.x)))):
		return at
	if GolfFuFloor.piece_room(spec, at) >= -radius:
		return at
	var out := off / dist
	if dist < w + Rules.GOLF_FU_WALL_DEPTH * 0.5:
		return point + out * (w - radius)
	return point + out * (w + Rules.GOLF_FU_WALL_DEPTH + radius)


## Whether a wall (an edge wall, or a wall segment) stands within `reach` m
## of this spot (x, z): Hazard.keeps_smashed.
static func near(spec: Dictionary, at: Vector2, reach: float) -> bool:
	for wall: Array in spec.get("segments", []):
		if Geometry2D.get_closest_point_to_segment(at, wall[0], wall[1]).distance_to(at) < float(wall[2]) + reach:
			return true
	if not has_walls(spec):
		return false
	var near_point := GolfFuPath.path_nearest(spec, at)
	var s := float(near_point[1])
	var off := at - (near_point[0] as Vector2)
	if absf(off.length() - GolfFuPath.width_at(spec, s)) >= reach:
		return false
	var d: Vector2 = GolfFuPath.path_at(spec, s)[1]
	return walled(spec, s, signf(off.dot(Vector2(-d.y, d.x))))


## Where a hole needs a Hedge (spec "Hedges"): stretches of edge within
## Rules.GOLF_FU_HEDGE_GAP m of a Leg more than Rules.GOLF_FU_HEDGE_APART m of
## path away, sampled every metre, kept clear of where a floor piece lands.
## [[side, s from, s to], ...], each at least Rules.GOLF_FU_HEDGE_MIN m long. A port of
## tools/golf_fu_sketch.py's Hole.hedges.
static func hedges_needed(spec: Dictionary) -> Array:
	var length := GolfFuPath.path_length(spec)
	var ends: Array[float] = []
	for piece: Dictionary in spec.get("floors", []):
		ends.append(float(piece["s_a"]))
		ends.append(float(piece["s_b"]))
	var samples: Array = []
	var t := 0.0
	while t <= length:
		samples.append([t, GolfFuPath.path_point(spec, t, 0.0), GolfFuPath.width_at(spec, t)])
		t += Rules.GOLF_FU_HEDGE_SAMPLE
	var out: Array = []
	for side: float in [-1.0, 1.0]:
		var run: Array = []
		for sample: Array in samples:
			var s := float(sample[0])
			var q := GolfFuPath.path_point(spec, s, side * float(sample[2]))
			var hit := false
			for other: Array in samples:
				if absf(float(other[0]) - s) > Rules.GOLF_FU_HEDGE_APART \
						and q.distance_to(other[1] as Vector2) - float(other[2]) < Rules.GOLF_FU_HEDGE_GAP:
					hit = true
					break
			for e: float in ends:
				hit = hit and absf(s - e) > Rules.GOLF_FU_HEDGE_END_CLEAR
			if hit and run.is_empty():
				run = [s, s]
			elif hit:
				run[1] = s
			elif not run.is_empty():
				out.append([side, run[0], run[1]])
				run = []
		if not run.is_empty():
			out.append([side, run[0], run[1]])
	var long: Array = []
	for h: Array in out:
		if float(h[2]) - float(h[1]) >= Rules.GOLF_FU_HEDGE_MIN:
			long.append(h)
	return long
