class_name GolfFuPath
extends RefCounted
## A Golf-Fu hole's data and its winding centreline (docs/golf-fu-engine.md).
## Pure functions of a hole's Rules entry: course() resolves it once per hole
## (the "along" furniture into (x, z), every gimmick family's own data) and
## the centreline is worked out once per hole and kept in _shapes, the same
## on every machine and never changed after.
##
## A course with a "path" (Rules.GOLF_FU_LEG_GAP) is a winding hole: its
## fairway (the band) is everything within its half-width of a centreline of
## straights and arcs. Without one it is the old straight strip.

## Course id -> its centreline: {"pieces": [...], "knots": [s at each
## waypoint], "length": m}. A piece is [0, from, to, s at from, length, ...]
## for a straight, or [1, centre, radius, start angle, signed sweep, s at
## start, length, ...] for an arc; each ends with its middle point and half
## its length (no point of it is further from that middle), to skip pieces
## that cannot be the nearest.
static var _shapes: Dictionary = {}

## Hole id -> its resolved entry (course()).
static var _courses: Dictionary = {}


## Whether this course is a winding hole (a "path"), not the straight strip.
static func winds(spec: Dictionary) -> bool:
	return spec.has("path")


## A hole's entry as the game plays it (Rules.golf_fu_hole, with "along"
## furniture turned into (x, z) and added to the plain lists, walls and every
## gimmick family's data resolved): worked out once per hole from the Rules
## data, the same on every machine, never changed.
static func course(id: String) -> Dictionary:
	if not _courses.has(id):
		var spec := _resolve(Rules.golf_fu_hole(id), id)
		_courses[id] = spec
	return _courses[id]


static func _resolve(raw: Dictionary, id: String) -> Dictionary:
	var spec := raw.duplicate(true)
	spec["id"] = id  # its centreline's key (_shapes)
	for key: String in ["bumpers", "risers", "sliders", "sand", "lost"]:
		if not spec.has(key):
			spec[key] = []
	spec["floors"] = []  # floor pieces besides the band (GolfFuFloor), from gimmick families
	spec["segments"] = []  # free-standing wall segments (GolfFuWalls)
	if winds(spec):
		var along: Dictionary = raw.get("along", {})
		if along.has("tee"):
			var tee: Vector2 = along["tee"]
			spec["tee"] = path_point(spec, tee.x, tee.y)
		if along.has("cup"):
			var cup: Vector2 = along["cup"]
			spec["cup"] = path_point(spec, cup.x, cup.y)
		GolfFuFurniture.resolve(spec, along)
		GolfFuWalls.resolve(spec, along)
	for family: GolfFuGimmick in GolfFuGimmicks.families(raw):
		family.resolve(spec)
	# Whether anything on it can drop a ball into the void: a rail-less
	# stretch, or a floor piece without rails.
	# (a family whose floor can open sets it itself).
	var void_edges := spec.has("open") or bool(spec.get("void_edges", false))
	for piece: Dictionary in spec["floors"]:
		void_edges = void_edges or not bool(piece["rails"])
	spec["void_edges"] = void_edges
	_freeze(spec)
	return spec


## Makes the resolved hole read-only, all the way down: it is shared by every
## Round for the whole run, outside rollback, so no state may live in it.
static func _freeze(data: Variant) -> void:
	if data is Dictionary:
		for v: Variant in (data as Dictionary).values():
			_freeze(v)
		(data as Dictionary).make_read_only()
	elif data is Array:
		for v: Variant in data as Array:
			_freeze(v)
		(data as Array).make_read_only()


## A winding hole's half-width at distance s along its path: "stations"
## (Vector2(s, half-width), eased in and out between them, held before the
## first and after the last), else "widths" at each waypoint eased in and out
## between them (as "heights"), else "width" all along.
static func width_at(spec: Dictionary, s: float) -> float:
	if spec.has("stations"):
		return _eased_stations(spec["stations"], s)
	if not spec.has("widths"):
		return float(spec["width"])
	return _eased(spec, spec["widths"], s).x


static func _eased_stations(stations: Array, s: float) -> float:
	var first: Vector2 = stations[0]
	if s <= first.x:
		return first.y
	for i in range(1, stations.size()):
		var b: Vector2 = stations[i]
		if s <= b.x:
			var a: Vector2 = stations[i - 1]
			var span := b.x - a.x
			var u := (s - a.x) / span if span > 0.0001 else 1.0
			return a.y + (b.y - a.y) * u * u * (3.0 - 2.0 * u)
	return (stations[stations.size() - 1] as Vector2).y


## The widest the fairway gets on a winding hole (for bounds).
static func widest(spec: Dictionary) -> float:
	var w := float(spec.get("width", 0.0))
	for k: float in spec.get("widths", []):
		w = maxf(w, k)
	for station: Vector2 in spec.get("stations", []):
		w = maxf(w, station.y)
	return w


## How far inside the band's edge this spot is on a winding hole (m; below
## 0: off it). The band alone: GolfFuFloor.room adds bridges and the like.
static func edge_room(spec: Dictionary, at: Vector2) -> float:
	var near := path_nearest(spec, at)
	return width_at(spec, float(near[1])) - at.distance_to(near[0] as Vector2)


## The (x, z) spot s m along a winding hole's centreline and `across` m off
## it, + to the right walking toward the cup (the "along" placement).
static func path_point(spec: Dictionary, s: float, across: float) -> Vector2:
	var along := path_at(spec, s)
	var d: Vector2 = along[1]
	return (along[0] as Vector2) + Vector2(-d.y, d.x) * across


## This spot's path coordinates on a winding hole: (s, across), as path_point.
static func path_coords(spec: Dictionary, at: Vector2) -> Vector2:
	var near := path_nearest(spec, at)
	var s := float(near[1])
	var d: Vector2 = path_at(spec, s)[1]
	return Vector2(s, (at - (near[0] as Vector2)).dot(Vector2(-d.y, d.x)))


## Whether a winding hole has its low rail at distance s on this side (-1
## left, 1 right): not along an "open" stretch.
static func railed(spec: Dictionary, s: float, side: float) -> bool:
	for gap: Vector3 in spec.get("open", []):
		if s >= gap.x and s <= gap.y and (is_zero_approx(gap.z) or signf(gap.z) == signf(side)):
			return false
	return true


static func _shape(spec: Dictionary) -> Dictionary:
	var key := String(spec.get("id", spec["title"]))
	if not _shapes.has(key):
		_shapes[key] = _build_shape(spec["path"], float(spec["bend"]))
	return _shapes[key]


## Rounds each waypoint's corner into an arc of radius `bend`, or less where
## the straights either side are too short for it (each corner may use up to
## half of a straight between two corners, all of one at either end).
static func _build_shape(points: Array, bend: float) -> Dictionary:
	var pieces: Array = []
	var knots: Array[float] = [0.0]
	var s := 0.0
	var cur: Vector2 = points[0]
	var last := points.size() - 1
	for i in range(1, last + 1):
		var p: Vector2 = points[i]
		if i == last:
			s = _add_straight(pieces, cur, p, s)
			knots.append(s)
			break
		var before: Vector2 = points[i - 1]
		var after: Vector2 = points[i + 1]
		var u := before.direction_to(p)
		var v := p.direction_to(after)
		var turn := u.angle_to(v)
		if absf(turn) < 0.0001:
			s = _add_straight(pieces, cur, p, s)
			knots.append(s)
			cur = p
			continue
		var tn := tan(absf(turn) * 0.5)
		var room_in := before.distance_to(p) * (1.0 if i == 1 else 0.5)
		var room_out := p.distance_to(after) * (1.0 if i + 1 == last else 0.5)
		var t := minf(bend * tn, minf(room_in, room_out))
		var radius := t / tn
		var start := p - u * t
		s = _add_straight(pieces, cur, start, s)
		var side := signf(turn)
		var centre := start + Vector2(-u.y, u.x) * side * radius
		var length := radius * absf(turn)
		var a0 := (start - centre).angle()
		pieces.append([1, centre, radius, a0, turn, s, length,
			centre + Vector2.from_angle(a0 + turn * 0.5) * radius, length * 0.5])
		knots.append(s + length * 0.5)
		s += length
		cur = p + v * t
	return {"pieces": pieces, "knots": knots, "length": s}


static func _add_straight(pieces: Array, from: Vector2, to: Vector2, s: float) -> float:
	var length := from.distance_to(to)
	if length > 0.0001:
		pieces.append([0, from, to, s, length, (from + to) * 0.5, length * 0.5])
	return s + length


## The nearest centreline point to this spot on a winding hole: [that point,
## its distance along the path (m from the tee end), how that distance
## changes per metre moved here (x, z; zero beyond either end)].
static func path_nearest(spec: Dictionary, at: Vector2) -> Array:
	var shape := _shape(spec)
	var pieces: Array = shape["pieces"]
	var best_d := INF
	var best := []
	for k in pieces.size():
		var piece: Array = pieces[k]
		var gap := at.distance_to(piece[piece.size() - 2] as Vector2) - float(piece[piece.size() - 1])
		if gap > 0.0 and gap * gap >= best_d:
			continue  # all of it is further than the nearest so far
		var point: Vector2
		var s: float
		var rate := Vector2.ZERO
		if int(piece[0]) == 0:
			var a: Vector2 = piece[1]
			var ab: Vector2 = (piece[2] as Vector2) - a
			var length := float(piece[4])
			var t := clampf((at - a).dot(ab) / (length * length), 0.0, 1.0)
			point = a + ab * t
			s = float(piece[3]) + t * length
			if (t > 0.0 or k > 0) and (t < 1.0 or k < pieces.size() - 1):
				rate = ab / length
		else:
			var centre: Vector2 = piece[1]
			var radius := float(piece[2])
			var a0 := float(piece[3])
			var sweep := float(piece[4])
			var off := at - centre
			var r := off.length()
			var along := angle_difference(a0, off.angle()) * signf(sweep) if r > 0.0001 else -1.0
			# (A hair of slack: where two arcs meet with no straight between,
			# a spot right on the join may fall just outside both by rounding.)
			if along >= -0.000001 and along <= absf(sweep) + 0.000001:
				var out := off / r
				point = centre + out * radius
				s = float(piece[5]) + radius * along
				rate = Vector2(-out.y, out.x) * signf(sweep) * (radius / r)
			else:
				# Off the arc's span: its nearer end (a straight joins there).
				var first := centre + Vector2.from_angle(a0) * radius
				var second := centre + Vector2.from_angle(a0 + sweep) * radius
				var end := a0
				point = first
				s = float(piece[5])
				if at.distance_squared_to(second) < at.distance_squared_to(first):
					end = a0 + sweep
					point = second
					s += float(piece[6])
				rate = Vector2(-sin(end), cos(end)) * signf(sweep)
		var d := at.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = [point, s, rate]
	return best


## How far this spot is from a winding hole's centreline (m).
static func path_distance(spec: Dictionary, at: Vector2) -> float:
	return at.distance_to(path_nearest(spec, at)[0] as Vector2)


## The centreline point at distance s along a winding hole (clamped to its
## ends), and the unit direction the path heads there: [point, direction].
static func path_at(spec: Dictionary, s: float) -> Array:
	var shape := _shape(spec)
	var pieces: Array = shape["pieces"]
	s = clampf(s, 0.0, float(shape["length"]))
	for k in pieces.size():
		var piece: Array = pieces[k]
		var s0 := float(piece[3] if int(piece[0]) == 0 else piece[5])
		var length := float(piece[4] if int(piece[0]) == 0 else piece[6])
		if s > s0 + length and k < pieces.size() - 1:
			continue
		var t := clampf((s - s0) / length, 0.0, 1.0)
		if int(piece[0]) == 0:
			var a: Vector2 = piece[1]
			var b: Vector2 = piece[2]
			return [a.lerp(b, t), a.direction_to(b)]
		var angle := float(piece[3]) + float(piece[4]) * t
		var out := Vector2.from_angle(angle)
		return [(piece[1] as Vector2) + out * float(piece[2]), Vector2(-out.y, out.x) * signf(float(piece[4]))]
	return [Vector2.ZERO, Vector2.RIGHT]


## The whole centreline's length on a winding hole (m).
static func path_length(spec: Dictionary) -> float:
	return float(_shape(spec)["length"])


## The path's own height at distance s (spec "heights" at each waypoint,
## eased in and out between them) and its rise per metre along: [h, rise].
static func path_height(spec: Dictionary, s: float) -> Vector2:
	var h := _eased(spec, spec["heights"], s)
	# Rises (steps up a hole): Vector3(s middle, height, over m), each eased in
	# and out over its length, on top of the waypoints' heights.
	for rise: Vector3 in spec.get("rises", []):
		var u := clampf((s - rise.x) / rise.z + 0.5, 0.0, 1.0)
		h.x += rise.y * u * u * (3.0 - 2.0 * u)
		h.y += rise.y * 6.0 * u * (1.0 - u) / rise.z
	return h


## One value per waypoint (heights, widths) at distance s, eased in and out
## between waypoints, and its change per metre along: [value, rate].
static func _eased(spec: Dictionary, heights: Array, s: float) -> Vector2:
	var knots: Array[float] = _shape(spec)["knots"]
	if s <= knots[0]:
		return Vector2(float(heights[0]), 0.0)
	for i in range(1, knots.size()):
		if s <= knots[i]:
			var span := knots[i] - knots[i - 1]
			var u := (s - knots[i - 1]) / span if span > 0.0001 else 1.0
			var h0 := float(heights[i - 1])
			var h1 := float(heights[i])
			return Vector2(h0 + (h1 - h0) * u * u * (3.0 - 2.0 * u),
				(h1 - h0) * 6.0 * u * (1.0 - u) / span if span > 0.0001 else 0.0)
	return Vector2(float(heights[heights.size() - 1]), 0.0)
