class_name GolfFuSight
extends RefCounted
## Bots' sight on a winding Golf-Fu hole (docs/golf-fu-engine.md): which
## straight lines a ball can roll along, which are risky, and the furthest
## aim along the path. Pure functions of the hole's fixed floor (GolfFuFloor
## with no state), so they cost no rollback state.

## Sampling (m): along a line tested for the fairway (clear_line), and along
## the path looking for the furthest clear aim.
const LINE_STEP := 0.5
const SIGHT_STEP := 2.0


## Whether this spot is within `room` m of an edge with no rail (the band's,
## or a railless floor piece's side, a Plank's).
static func near_open_edge(spec: Dictionary, at: Vector2, room: float) -> bool:
	if not (spec.get("floors", []) as Array).is_empty():
		if GolfFuFloor.piece_room(spec, at) >= room:
			return false  # all round it is the piece's floor (a mouth over an open edge too)
		var k := GolfFuFloor.piece_under(null, spec, at)
		if k >= 0:
			var piece: Dictionary = spec["floors"][k]
			return not bool(piece["rails"]) and GolfFuFloor.room_on(piece, at) < room
	if not spec.has("open"):
		return false
	var pc := GolfFuPath.path_coords(spec, at)
	return not GolfFuPath.railed(spec, pc.x, signf(pc.y)) and not GolfFuWalls.walled(spec, pc.x, signf(pc.y)) \
		and GolfFuPath.width_at(spec, pc.x) - absf(pc.y) < room


## Whether a straight line stays on a winding hole's floor with this much
## room either side (sampled every half metre). Always true on the strip.
static func clear_line(spec: Dictionary, from: Vector2, to: Vector2, room: float) -> bool:
	if not GolfFuPath.winds(spec):
		return true
	var steps := maxi(1, ceili(from.distance_to(to) / LINE_STEP))
	if GolfFuFloor.room(null, spec, from) < room or GolfFuFloor.room(null, spec, to) < room:
		return false
	# Lost-ball zones and rail-less edges: kept clear by a margin, unless the
	# line starts inside it (then only the zone or the edge itself).
	var zones := GolfFuFurniture.has_lost_zones(spec)
	var zone_room := room + Rules.GOLF_FU_BOT_ZONE_ROOM
	if zones and GolfFuFurniture.in_lost(spec, from, zone_room):
		zone_room = 0.0
	var open_room := room + Rules.GOLF_FU_BOT_OPEN_ROOM
	if near_open_edge(spec, from, open_room):
		open_room = room
	if (zones and GolfFuFurniture.in_lost(spec, to, zone_room)) or near_open_edge(spec, to, open_room):
		return false
	# Coarse samples first (a line across the void fails on one of them), then
	# the ones between: the same samples, each looked at once.
	var stride := 1
	while stride * 2 < steps:
		stride *= 2
	while stride >= 1:
		var k := stride
		while k < steps:
			if k % (stride * 2) != 0 or stride * 2 >= steps:
				var p := from.lerp(to, float(k) / steps)
				if GolfFuFloor.room(null, spec, p) < room or (zones and GolfFuFurniture.in_lost(spec, p, zone_room)) \
						or near_open_edge(spec, p, open_room):
					return false
			k += stride
		stride /= 2
	return true


## Whether a ball rolled straight from `from` to `to` would pass within
## `margin` m of a lost-ball zone or an edge with no rail.
static func risky_line(spec: Dictionary, from: Vector2, to: Vector2, margin: float) -> bool:
	if not GolfFuPath.winds(spec) or (not GolfFuFurniture.has_lost_zones(spec) and not bool(spec.get("void_edges", false))):
		return false
	var steps := maxi(1, ceili(from.distance_to(to) / LINE_STEP))
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		if GolfFuFurniture.in_lost(spec, p, margin) or near_open_edge(spec, p, margin):
			return true
	return false


## Whether a ball running along the path from `from` (keeping its distance
## across, as along a rail) for `length` m, on (way > 0) or back, would pass
## within `margin` m of a lost-ball zone or an edge with no rail.
static func risky_run(spec: Dictionary, from: Vector2, way: float, length: float, margin: float) -> bool:
	if not GolfFuPath.winds(spec) or (not GolfFuFurniture.has_lost_zones(spec) and not bool(spec.get("void_edges", false))):
		return false
	var pc := GolfFuPath.path_coords(spec, from)
	var k := LINE_STEP
	while k <= length:
		var p := GolfFuPath.path_point(spec, pc.x + signf(way) * k, pc.y)
		if GolfFuFurniture.in_lost(spec, p, margin) or near_open_edge(spec, p, margin):
			return true
		k += LINE_STEP
	return false


## The furthest centreline point toward the cup, at most `ahead` m along,
## that a ball here can roll to straight with `room` to spare either side
## (the cup itself once it is in sight). cup: where the cup is now; s0, s_cup:
## how far along the hole `from` and the cup are (GolfFu.progress_at: right on a
## Bridge too).
static func sight_ahead(spec: Dictionary, from: Vector2, room: float, ahead: float, cup: Vector2, s0: float,
		s_cup: float) -> Vector2:
	if s_cup - s0 <= ahead and clear_line(spec, from, cup, room):
		return cup
	var best: Vector2 = GolfFuPath.path_at(spec, minf(s0 + 1.0, s_cup))[0]
	# The points SIGHT_STEP apart along the path: once one is out of sight the
	# ones past it are too (the path bends away), so halve the way to the last
	# one in sight rather than try them all.
	var lo := 0  # the furthest known in sight (0: none yet)
	var hi := floori((minf(s0 + ahead, s_cup) - s0) / SIGHT_STEP) + 1  # the nearest known not
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		var p: Vector2 = GolfFuPath.path_at(spec, s0 + mid * SIGHT_STEP)[0]
		if clear_line(spec, from, p, room):
			lo = mid
			best = p
		else:
			hi = mid
	return best
