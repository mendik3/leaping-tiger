class_name GolfFuFloor
extends RefCounted
## The floor interface of a winding Golf-Fu hole (docs/golf-fu-engine.md):
## everything that asks "is there floor here, how high, which way is back on,
## is there a rail, how far along the hole is this" asks here, so the floor
## can be more than the band round the centreline.
##
## The floor is the band OR any floor piece in spec["floors"], which gimmick
## families add when a hole is resolved (GolfFuGimmick.resolve): a Bridge, a
## Plank, a see-saw deck, a row of tiles. A piece is a straight strip from a
## to b, `half` m either side, with:
##   {"family": its gimmick family's key, "kind": String, "a", "b": Vector2,
##    "half": float, "s_a", "s_b": path progress at each end, "rails": bool
##    (a low rail keeps balls on), "footing": bool (false: a fighter rung out
##    from it comes back at the end of it nearer where it stepped off or where
##    its ball was struck), and where its middle line leaves the band and
##    reaches it again: "t0", "t1" (0 at a, 1 at b), with the band's progress
##    "s0", "s1" and height "h0", "h1" there; "lines": the same for
##    Rules.GOLF_FU_PIECE_LINES lines along it, evenly across its width
##    ([offset across, t0, t1, s0, s1, h0, h1])}.
## Where a piece overlaps the band the band wins (its height, its progress):
## over the void they run straight from the band's where each line along
## the piece leaves it to the band's where it reaches it again (between the
## lines worked out, in proportion), so nothing steps at the mouth, even
## where the band slopes or the piece leaves it at a slant.
## Pieces may change with their family's state (a tile gone, a deck tilted):
## pass the hole's GolfFu as `course` and its family's piece_open() and
## piece_lift() hooks are asked; pass null for the fixed shape (the view's
## meshes, bots' sight lines).


## A floor piece from path distance s_a to s_b (both ends on the centreline,
## so it overlaps the band there), half m either side.
static func strip(spec: Dictionary, family: String, kind: String, s_a: float, s_b: float, half: float,
		rails: bool, footing: bool) -> Dictionary:
	var a := GolfFuPath.path_point(spec, s_a, 0.0)
	var b := GolfFuPath.path_point(spec, s_b, 0.0)
	var dir := a.direction_to(b)
	var across := dir.orthogonal()
	var lines: Array = []
	var count := maxi(2, Rules.GOLF_FU_PIECE_LINES)
	for i in count:
		var c := lerpf(-half, half, float(i) / float(count - 1))
		lines.append(_line(spec, a + across * c, b + across * c, c))
	var middle := _line(spec, a, b, 0.0)
	return {"family": family, "kind": kind, "a": a, "b": b, "half": half, "s_a": s_a, "s_b": s_b,
		"t0": middle[1], "t1": middle[2], "s0": middle[3], "s1": middle[4], "h0": middle[5], "h1": middle[6],
		"lines": lines, "rails": rails, "footing": footing, "length": a.distance_to(b), "dir": dir}


## A round floor piece (the turning courtyard's): radius m round `centre`,
## a point on or near the centreline. Not a strip: its "a" and "b" are both
## the centre (so room_on and region work unchanged), and over it height,
## slope and progress are the band's at the nearest centreline point (the
## path runs through it); s_a and s_b are the path's where it crosses the rim.
static func disc(spec: Dictionary, family: String, kind: String, centre: Vector2, radius: float, rails: bool,
		s_a: float, s_b: float) -> Dictionary:
	return {"family": family, "kind": kind, "disc": true, "a": centre, "b": centre, "half": radius,
		"s_a": s_a, "s_b": s_b, "rails": rails, "footing": true, "length": 0.0, "dir": Vector2.RIGHT}


## Where the line from a to b (offset c across its piece) leaves the band and
## reaches it again: [c, t0, t1, s0, s1, h0, h1].
static func _line(spec: Dictionary, a: Vector2, b: Vector2, c: float) -> Array:
	var t0 := _band_edge(spec, a, b, true)
	var t1 := _band_edge(spec, a, b, false)
	var s0 := float(GolfFuPath.path_nearest(spec, a.lerp(b, t0))[1])
	var s1 := float(GolfFuPath.path_nearest(spec, a.lerp(b, t1))[1])
	return [c, t0, t1, s0, s1, GolfFuPath.path_height(spec, s0).x, GolfFuPath.path_height(spec, s1).x]


## Where the line from a to b leaves the band (from_a) or reaches it again
## (else), as t from a (0) to b (1), found by halving.
static func _band_edge(spec: Dictionary, a: Vector2, b: Vector2, from_a: bool) -> float:
	var inside := 0.0 if from_a else 1.0
	var outside := 0.5
	if GolfFuPath.edge_room(spec, a.lerp(b, outside)) >= 0.0:
		return 0.5  # no void under it at all
	# One stretch of void, the piece's middle over it, both ends on the band:
	# a piece crossing a third Leg, or shorter than its ends' widths, would
	# resolve wrongly.
	assert(GolfFuPath.edge_room(spec, a) >= 0.0 and GolfFuPath.edge_room(spec, b) >= 0.0,
		"GolfFuFloor: a floor piece's ends must be on the band")
	for i in Rules.GOLF_FU_PIECE_EDGE_STEPS:
		var mid := (inside + outside) * 0.5
		if GolfFuPath.edge_room(spec, a.lerp(b, mid)) >= 0.0:
			inside = mid
		else:
			outside = mid
	return (inside + outside) * 0.5


## How far across a piece's void span this spot is: 0 where its line leaves
## the band, 1 where it reaches it again (clamped).
static func span(piece: Dictionary, at: Vector2) -> float:
	var line := line_at(piece, at)
	var t0 := float(line[1])
	var t1 := float(line[2])
	if t1 - t0 < 0.0001:
		return 0.0
	return clampf((along(piece, at) - t0) / (t1 - t0), 0.0, 1.0)


## Where the line along a piece through this spot leaves the band and
## reaches it again: [offset across, t0, t1, s0, s1, h0, h1], in proportion
## between the two nearest of its "lines".
static func line_at(piece: Dictionary, at: Vector2) -> Array:
	var lines: Array = piece["lines"]
	var c := (at - (piece["a"] as Vector2)).dot((piece["dir"] as Vector2).orthogonal())
	var u := clampf((c / float(piece["half"]) + 1.0) * 0.5, 0.0, 1.0) * float(lines.size() - 1)
	var i := mini(int(u), lines.size() - 2)
	var lo: Array = lines[i]
	var hi: Array = lines[i + 1]
	var f := u - float(i)
	var out: Array = [c]
	for j in range(1, 7):
		out.append(lerpf(float(lo[j]), float(hi[j]), f))
	return out


## How far along a piece this spot is (0 at a, 1 at b; beyond either end
## outside 0-1).
static func along(piece: Dictionary, at: Vector2) -> float:
	return (at - (piece["a"] as Vector2)).dot(piece["dir"] as Vector2) / float(piece["length"])


## How far inside a piece's edge this spot is (m; below 0: off it), with
## round ends (the ends lie in the band anyway).
static func room_on(piece: Dictionary, at: Vector2) -> float:
	var a: Vector2 = piece["a"]
	var b: Vector2 = piece["b"]
	return float(piece["half"]) - Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at)


## The most room any fixed piece has at this spot (-INF: no pieces).
static func piece_room(spec: Dictionary, at: Vector2) -> float:
	var best := -INF
	for piece: Dictionary in spec.get("floors", []):
		best = maxf(best, room_on(piece, at))
	return best


static func _open(course: GolfFu, piece: Dictionary, at: Vector2) -> bool:
	if course == null:
		return true
	var family := course.family(String(piece["family"]))
	return family == null or family.piece_open(course, piece, at)


## Where on the floor this spot is: [-1 the band or k the piece in
## spec["floors"], room (m inside its edge; below 0 off the floor), its axis
## point nearest the spot (the centreline or the piece's middle line), its
## half-width there]: whichever has the most room, the band on a tie.
static func region(course: GolfFu, spec: Dictionary, at: Vector2) -> Array:
	var near := GolfFuPath.path_nearest(spec, at)
	var point: Vector2 = near[0]
	var half := GolfFuPath.width_at(spec, float(near[1]))
	var best: Array = [-1, half - at.distance_to(point), point, half]
	var pieces: Array = spec.get("floors", [])
	for k in pieces.size():
		var piece: Dictionary = pieces[k]
		var room := room_on(piece, at)
		if room > float(best[1]) and _open(course, piece, at):
			best = [k, room, Geometry2D.get_closest_point_to_segment(at, piece["a"], piece["b"]), float(piece["half"])]
	return best


## How far inside the floor's edge this spot is (m; below 0: off it).
static func room(course: GolfFu, spec: Dictionary, at: Vector2) -> float:
	var best := GolfFuPath.edge_room(spec, at)
	for piece: Dictionary in spec.get("floors", []):
		var r := room_on(piece, at)
		if r > best and _open(course, piece, at):
			best = r
	return best


## The floor piece index under this spot (-1: the band, or no floor). On
## the band it is the band, wherever a piece overlaps it.
static func piece_under(course: GolfFu, spec: Dictionary, at: Vector2) -> int:
	var pieces: Array = spec.get("floors", [])
	if pieces.is_empty() or GolfFuPath.edge_room(spec, at) >= 0.0:
		return -1
	var best := -1
	var best_room := 0.0
	for k in pieces.size():
		var r := room_on(pieces[k], at)
		if r >= best_room and _open(course, pieces[k], at):
			best = k
			best_room = r
	return best


## How far along the hole this spot is (m of path): along the path on the
## band, evenly from one end's s to the other's on a piece. Off the floor:
## the nearest centreline point's.
static func progress(course: GolfFu, spec: Dictionary, at: Vector2) -> float:
	var k := piece_under(course, spec, at)
	if k < 0:
		return float(GolfFuPath.path_nearest(spec, at)[1])
	var piece: Dictionary = spec.get("floors", [])[k]
	if piece.has("disc"):
		return float(GolfFuPath.path_nearest(spec, at)[1])
	var line := line_at(piece, at)
	return lerpf(float(line[3]), float(line[4]), span(piece, at))


## Where a fighter standing here has its footing, and a ball struck from here
## comes back to after a Dunk: the spot itself, or on a piece without footing
## its nearer end.
static func footing_spot(course: GolfFu, spec: Dictionary, at: Vector2) -> Vector2:
	var k := piece_under(course, spec, at)
	if k < 0:
		return at
	var piece: Dictionary = spec.get("floors", [])[k]
	if bool(piece["footing"]):
		return at
	return piece["a"] if along(piece, at) < 0.5 else piece["b"]


## Whether a low rail (or a wall) keeps balls in at the edge of this region
## (region()) on the side of this spot.
static func railed_at(spec: Dictionary, which: Array, at: Vector2) -> bool:
	var k := int(which[0])
	if k >= 0:
		return bool((spec.get("floors", [])[k] as Dictionary)["rails"])
	var pc := GolfFuPath.path_coords(spec, at)
	var side := signf(pc.y)
	return GolfFuPath.railed(spec, pc.x, side) or GolfFuWalls.walled(spec, pc.x, side)


# --- Height ------------------------------------------------------------------

## The floor's height at this spot: the band's (the path's height, level
## across), a piece's (its ends' heights in a straight line, plus what its
## family lifts it by), and any slopes and mounds. Over the void, the nearest
## band's. Fighters stand on the simulation's flat floor; this is the height
## they are drawn at, and the real ground balls roll on.
static func height(course: GolfFu, spec: Dictionary, at: Vector2) -> float:
	var h := float(spec.get("base", 0.0))
	if GolfFuPath.winds(spec):
		h += _ground(course, spec, at)
	for slope: Vector3 in spec.get("slopes", []):
		h += slope.z * clampf((at.x - slope.x) / (slope.y - slope.x), 0.0, 1.0)
	for mound: Vector4 in spec.get("mounds", []):
		var d := at.distance_to(Vector2(mound.x, mound.y))
		if d < mound.z:
			h += mound.w * 0.5 * (1.0 + cos(PI * d / mound.z))
	return h


static func _ground(course: GolfFu, spec: Dictionary, at: Vector2) -> float:
	var near := GolfFuPath.path_nearest(spec, at)
	var band := GolfFuPath.path_height(spec, float(near[1])).x
	if (spec.get("floors", []) as Array).is_empty():
		return band
	var k := piece_under(course, spec, at)
	if k < 0 or (spec.get("floors", [])[k] as Dictionary).has("disc"):
		return band
	return piece_height(course, spec.get("floors", [])[k], at)


## A piece's height at this spot (its own, wherever the band is): straight
## across the void from the band's height where it leaves it to the band's
## where it reaches it, plus its family's lift.
static func piece_height(course: GolfFu, piece: Dictionary, at: Vector2) -> float:
	var t := span(piece, at)
	var line := line_at(piece, at)
	var h := lerpf(float(line[5]), float(line[6]), t)
	if course != null:
		var family := course.family(String(piece["family"]))
		if family != null:
			h += family.piece_lift(course, piece, t)
	return h


## The floor's gradient here: rise per metre along x and z.
static func slope(course: GolfFu, spec: Dictionary, at: Vector2) -> Vector2:
	var g := Vector2.ZERO
	if GolfFuPath.winds(spec):
		var k := piece_under(course, spec, at) if not (spec.get("floors", []) as Array).is_empty() else -1
		if k < 0 or (spec.get("floors", [])[k] as Dictionary).has("disc"):
			var near := GolfFuPath.path_nearest(spec, at)
			g += (near[2] as Vector2) * GolfFuPath.path_height(spec, float(near[1])).y
		else:
			var piece: Dictionary = spec.get("floors", [])[k]
			var d: Vector2 = piece["dir"]
			var c := d.orthogonal()
			var step := Rules.GOLF_FU_PIECE_SLOPE_STEP
			# Along it, on the piece's side only: at a mouth the band beyond
			# meets it without a step but at a kink, and the piece's own
			# height stops at its span. Across it, the piece's own height
			# (beside it is void).
			var ahead := at + d * step
			var behind := at - d * step
			if piece_under(course, spec, ahead) != k:
				ahead = at
			if piece_under(course, spec, behind) != k:
				behind = at
			if ahead != behind:
				g += d * (piece_height(course, piece, ahead) - piece_height(course, piece, behind)) / ahead.distance_to(behind)
			g += c * (piece_height(course, piece, at + c * step) - piece_height(course, piece, at - c * step)) / (2.0 * step)
	for ramp: Vector3 in spec.get("slopes", []):
		if at.x > ramp.x and at.x < ramp.y:
			g.x += ramp.z / (ramp.y - ramp.x)
	for mound: Vector4 in spec.get("mounds", []):
		var off := at - Vector2(mound.x, mound.y)
		var d := off.length()
		if d < mound.z and d > 0.0001:
			g += off / d * (-mound.w * 0.5 * PI / mound.z * sin(PI * d / mound.z))
	return g
