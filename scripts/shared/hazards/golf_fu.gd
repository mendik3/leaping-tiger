class_name GolfFu
extends GongGolf
## A race to the cup. Every fighter is active from kickoff and plays their own ball.

var balls: Dictionary = {}  ## fighter id -> GongBall
var slots: Dictionary = {}
var strokes: Dictionary = {}
var _skipping_cup: Dictionary = {}
var holed := false
## fight_time at the last round_step: Risers and Sliders move on it, so the
## movement hooks stay pure functions of hazard state.
var clock := 0.0


func layout() -> Dictionary:
	return Rules.GOLF_FU_COURSES[arena_id]


func begin(sim: RoundSim) -> void:
	var spec := layout()
	var tee: Vector2 = spec["tee"]
	var cup: Vector2 = spec["cup"]
	var count := sim.fighters.size()
	# Balls side by side across the way the hole heads off the tee.
	var across := Vector2(0, 1)
	var ahead := tee.direction_to(cup) if not tee.is_equal_approx(cup) else Vector2.RIGHT
	var room := 2.0 * (Rules.GOLF_FU_HALF.y - Rules.GOLF_FU_TEE_RAIL)
	if winds(spec):
		ahead = heading_at(tee)
		across = Vector2(-ahead.y, ahead.x)
		room = 2.0 * (half_width(spec) - Rules.GOLF_FU_TEE_RAIL)
	var line: Array[Fighter] = []
	for id: int in sim.fighters:
		line.append(sim.fighters[id])
	# One line if it fits; three or four golfers on a tee too narrow for them
	# stand in two rows instead (alternately; the second row a strike's reach
	# further on), each row spaced the same way.
	var rows := 1
	if count >= 3 and _row_offsets(line).back() > room:
		rows = 2
	var row_gap := 0.0
	for f: Fighter in line:
		row_gap = maxf(row_gap, strike_reach(f) + f.stat("radius"))
	var spots: Array[Vector2] = []  # per slot: (across, along)
	spots.resize(count)
	for row in rows:
		var members: Array[Fighter] = []
		var slots_in_row: Array[int] = []
		for i in count:
			if i % rows == row:
				members.append(line[i])
				slots_in_row.append(i)
		if members.is_empty():
			continue
		var offsets := _row_offsets(members)
		var span: float = offsets.back()
		var squeeze := minf(1.0, room / span) if span > 0.0 else 1.0  # closer, still side by side
		# The row's centre, kept GOLF_FU_TEE_RAIL inside the rails.
		var centre := 0.0
		if not winds(spec):
			var edge := Rules.GOLF_FU_HALF.y - Rules.GOLF_FU_TEE_RAIL - span * squeeze * 0.5
			centre = clampf(tee.y, -edge, edge) - tee.y
		for k in members.size():
			spots[slots_in_row[k]] = Vector2(centre + (offsets[k] - span * 0.5) * squeeze,
				row * (row_gap + Rules.GOLF_FU_TEE_MARGIN))
	for id: int in sim.fighters:
		var slot := balls.size()
		var shot := GongBall.new()
		shot.id = -2 - slot  # outside player IDs, bot IDs and the Gongball's ball's ID
		var at := tee + across * spots[slot].x + ahead * spots[slot].y
		shot.pos = Vector3(at.x, 0, at.y)
		balls[id] = shot
		slots[id] = slot
		strokes[id] = 0
		var f: Fighter = sim.fighters[id]
		f.pos = spawn_near_ball(id, f.stat("radius"), ahead)
		f.facing = ahead if winds(spec) else Vector2(f.pos.x, f.pos.z).direction_to(cup)


## Where each golfer in a row stands across it, the first at 0: every
## neighbour just out of the other's reach (GOLF_FU_TEE_MARGIN).
static func _row_offsets(members: Array[Fighter]) -> Array[float]:
	var offsets: Array[float] = []
	for i in members.size():
		var at := 0.0
		if i > 0:
			var a := members[i - 1]
			var b := members[i]
			at = offsets[-1] + maxf(strike_reach(a) + b.stat("radius"), strike_reach(b) + a.stat("radius")) + Rules.GOLF_FU_TEE_MARGIN
		offsets.append(at)
	return offsets


## How far from its centre this fighter's furthest strike lands on a rival's
## edge: a full-charge spun Swing or its longest-reaching Combo hit.
static func strike_reach(f: Fighter) -> float:
	var reach := f.stat("reach") * Rules.SPIN_REACH_MULT
	for n in range(1, Rules.combo_hits(f.animal) + 1):
		var hit := Rules.combo_hit(f.animal, n)
		reach = maxf(reach, float(hit["range"]) + float(hit.get("step", 0.0)))
	return reach


func ball_for(id: int) -> GongBall:
	return balls.get(id)


func ball_by_target(id: int) -> GongBall:
	for shot: GongBall in balls.values():
		if shot.id == id:
			return shot
	return null


## heading: the way to stand behind the ball along (zero: the hole's way on
## from the ball). The tee line passes one shared heading, so the line keeps
## its spacing.
func spawn_near_ball(id: int, radius: float, heading := Vector2.ZERO) -> Vector3:
	var shot := ball_for(id)
	var at := Vector2(shot.pos.x, shot.pos.z)
	var spec := layout()
	if winds(spec):
		# Behind the ball the way the path comes from, well inside the rails.
		var spot := at - (heading_at(at) if heading.is_zero_approx() else heading) * 2.0
		var near: Vector2 = path_nearest(spec, spot)[0]
		var keep := half_width(spec) - (radius + 0.75)
		if spot.distance_to(near) > keep:
			spot = near + near.direction_to(spot) * keep
		return resolve_solid(Vector3(spot.x, 0, spot.y), radius)
	var cup: Vector2 = spec["cup"]
	var way := heading if not heading.is_zero_approx() else (at.direction_to(cup) if not at.is_equal_approx(cup) else Vector2.RIGHT)
	var behind := at - way * 2.0
	var half := Rules.GOLF_FU_HALF - Vector2.ONE * (radius + 0.75)
	behind = behind.clamp(-half, half)
	return resolve_solid(Vector3(behind.x, 0, behind.y), radius)


func leave(id: int) -> void:
	balls.erase(id)
	_skipping_cup.erase(id)


func stroke(id: int) -> void:
	var shot := ball_for(id)
	if shot != null:
		strokes[id] = int(strokes[id]) + 1


## The straight strip's rim (a winding hole overrides every floor test below).
func floor_radius(direction: Vector2, arena_radius: float) -> float:
	if direction.is_zero_approx():
		return arena_radius
	var x := INF if is_zero_approx(direction.x) else Rules.GOLF_FU_HALF.x / absf(direction.x)
	var z := INF if is_zero_approx(direction.y) else Rules.GOLF_FU_HALF.y / absf(direction.y)
	return minf(x, z)


## A winding hole's floor: within its half-width of the centreline.
func on_floor(pos: Vector2, arena_radius: float, margin := 0.0) -> bool:
	var spec := layout()
	if not winds(spec):
		return super.on_floor(pos, arena_radius, margin)
	return path_distance(spec, pos) + margin <= half_width(spec)


func floor_inward(pos: Vector2, arena_radius: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.floor_inward(pos, arena_radius)
	var toward := (path_nearest(spec, pos)[0] as Vector2) - pos
	return toward.normalized() if toward.length() > 0.01 else Vector2.ZERO


func under_floor(pos: Vector2, arena_radius: float) -> bool:
	var spec := layout()
	if not winds(spec):
		return super.under_floor(pos, arena_radius)
	return path_distance(spec, pos) <= half_width(spec)


## Out from the nearest centreline point: back toward it is back onto the fairway.
func rim_outward(pos: Vector2, arena_radius: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.rim_outward(pos, arena_radius)
	return (pos - (path_nearest(spec, pos)[0] as Vector2)).normalized()


func ledge_spot(pos: Vector2, arena_radius: float, gap: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.ledge_spot(pos, arena_radius, gap)
	var near: Vector2 = path_nearest(spec, pos)[0]
	return near + (pos - near).normalized() * (half_width(spec) + gap)


func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	if absf(pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
		return pos
	var flat := Vector2(pos.x, pos.z)
	for solid: Array in solids(clock):
		if float(solid[2]) <= pos.y + Rules.GOLF_FU_RISER_STEP:
			continue
		var at: Vector2 = solid[0]
		var d := flat - at
		var limit := float(solid[1]) + radius
		if d.length_squared() < limit * limit:
			flat = at + (d.normalized() if not d.is_zero_approx() else Vector2.RIGHT) * limit
	return Vector3(flat.x, pos.y, flat.y)


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for solid: Array in solids(clock):
		if float(solid[2]) < Rules.GOLF_FU_BLOCK_HEIGHT:
			continue
		var at: Vector2 = solid[0]
		var r := float(solid[1])
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_squared_to(at) < r * r:
			return true
	return false


# --- Winding holes ------------------------------------------------------------
# A course with a "path" (Rules.GOLF_FU_LEG_GAP): its fairway is a band round
# a centreline of straights and arcs. Everything here is a pure function of
# the course's Rules entry; the centreline is worked out once per course and
# kept in _shapes, the same on every machine, and never changed after.

## Course title -> its centreline: {"pieces": [...], "knots": [s at each
## waypoint], "length": m}. A piece is [0, from, to, s at from, length, ...]
## for a straight, or [1, centre, radius, start angle, signed sweep, s at
## start, length, ...] for an arc; each ends with its middle point and half
## its length (no point of it is further from that middle), to skip pieces
## that cannot be the nearest.
static var _shapes: Dictionary = {}

## Bot helpers' sampling (m): along a line tested for the fairway
## (clear_line), and along the path looking for the furthest clear aim.
const LINE_STEP := 0.5
const SIGHT_STEP := 2.0


## Whether this course is a winding hole (a "path"), not the straight strip.
static func winds(spec: Dictionary) -> bool:
	return spec.has("path")


## The fairway's half-width on a winding hole.
static func half_width(spec: Dictionary) -> float:
	return float(spec["width"])


static func _shape(spec: Dictionary) -> Dictionary:
	var key := String(spec["title"])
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
			if along >= 0.0 and along <= absf(sweep):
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
	var knots: Array[float] = _shape(spec)["knots"]
	var heights: Array = spec["heights"]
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


## Which way along the path a winding hole heads at this spot (unit).
func heading_at(at: Vector2) -> Vector2:
	var spec := layout()
	return path_at(spec, float(path_nearest(spec, at)[1]))[1]


## How far a ball here still has to go to the cup: along the path on a
## winding hole, straight on the strip.
func to_cup(at: Vector2) -> float:
	var spec := layout()
	var cup: Vector2 = spec["cup"]
	if not winds(spec):
		return at.distance_to(cup)
	return absf(float(path_nearest(spec, cup)[1]) - float(path_nearest(spec, at)[1]))


## Whether a straight line stays on a winding hole's fairway with this much
## room either side (sampled every half metre). Always true on the strip.
func clear_line(from: Vector2, to: Vector2, room: float) -> bool:
	var spec := layout()
	if not winds(spec):
		return true
	var steps := maxi(1, ceili(from.distance_to(to) / LINE_STEP))
	var edge := half_width(spec) - room
	if path_distance(spec, from) > edge or path_distance(spec, to) > edge:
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
				if path_distance(spec, from.lerp(to, float(k) / steps)) > edge:
					return false
			k += stride
		stride /= 2
	return true


## For bots on a winding hole: the furthest centreline point toward the cup,
## at most `ahead` m along, that a ball here can roll to straight with `room`
## to spare either side (the cup itself once it is in sight).
func sight_ahead(from: Vector2, room: float, ahead: float) -> Vector2:
	var spec := layout()
	var cup: Vector2 = spec["cup"]
	var s_cup := float(path_nearest(spec, cup)[1])
	var s0 := float(path_nearest(spec, from)[1])
	if s_cup - s0 <= ahead and clear_line(from, cup, room):
		return cup
	var best: Vector2 = path_at(spec, minf(s0 + 1.0, s_cup))[0]
	# The points SIGHT_STEP apart along the path: once one is out of sight the
	# ones past it are too (the path bends away), so halve the way to the last
	# one in sight rather than try them all.
	var lo := 0  # the furthest known in sight (0: none yet)
	var hi := floori((minf(s0 + ahead, s_cup) - s0) / SIGHT_STEP) + 1  # the nearest known not
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		var p: Vector2 = path_at(spec, s0 + mid * SIGHT_STEP)[0]
		if clear_line(from, p, room):
			lo = mid
			best = p
		else:
			hi = mid
	return best


# --- Terrain ------------------------------------------------------------------

## The course's ground height at this spot (spec: a GOLF_FU_COURSES entry).
## Fighters stand on the simulation's flat floor; this is the height they are
## drawn at, and the real ground balls roll on.
static func terrain_at(spec: Dictionary, at: Vector2) -> float:
	var h := float(spec.get("base", 0.0))
	if winds(spec):
		h += path_height(spec, float(path_nearest(spec, at)[1])).x
	for slope: Vector3 in spec.get("slopes", []):
		h += slope.z * clampf((at.x - slope.x) / (slope.y - slope.x), 0.0, 1.0)
	for mound: Vector4 in spec.get("mounds", []):
		var d := at.distance_to(Vector2(mound.x, mound.y))
		if d < mound.z:
			h += mound.w * 0.5 * (1.0 + cos(PI * d / mound.z))
	return h


## The ground's gradient here: rise per metre along x and z.
static func terrain_slope(spec: Dictionary, at: Vector2) -> Vector2:
	var g := Vector2.ZERO
	if winds(spec):
		var near := path_nearest(spec, at)
		g += (near[2] as Vector2) * path_height(spec, float(near[1])).y
	for slope: Vector3 in spec.get("slopes", []):
		if at.x > slope.x and at.x < slope.y:
			g.x += slope.z / (slope.y - slope.x)
	for mound: Vector4 in spec.get("mounds", []):
		var off := at - Vector2(mound.x, mound.y)
		var d := off.length()
		if d < mound.z and d > 0.0001:
			g += off / d * (-mound.w * 0.5 * PI / mound.z * sin(PI * d / mound.z))
	return g


func ground_height(pos: Vector3) -> float:
	return terrain_at(layout(), Vector2(pos.x, pos.z))


## A slope drifts fighters downhill (Hazard.drift), past a little grip.
func drift(pos: Vector3) -> Vector2:
	var g := terrain_slope(layout(), Vector2(pos.x, pos.z))
	var steep := g.length()
	if steep <= Rules.GOLF_FU_SLOPE_GRIP:
		return Vector2.ZERO
	return -g / steep * (steep - Rules.GOLF_FU_SLOPE_GRIP) * Rules.GOLF_FU_SLOPE_DRIFT


# --- Moving obstacles ---------------------------------------------------------

## How high this Riser stands at time t: 0 is sunk flush with the fairway. It
## comes up speeding (so a ball on top flies), stands, eases down and waits.
static func riser_height(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var stand := Rules.GOLF_FU_RISER_RISE + Rules.GOLF_FU_RISER_STAND
	if u < Rules.GOLF_FU_RISER_RISE:
		var k := u / Rules.GOLF_FU_RISER_RISE
		return Rules.GOLF_FU_RISER_HEIGHT * k * k
	if u < stand:
		return Rules.GOLF_FU_RISER_HEIGHT
	if u < stand + Rules.GOLF_FU_RISER_SINK:
		return Rules.GOLF_FU_RISER_HEIGHT * (1.0 - smoothstep(0.0, 1.0, (u - stand) / Rules.GOLF_FU_RISER_SINK))
	return 0.0


## 0 to 1 over the GOLF_FU_RISER_WARN seconds before a Riser comes up, else 0.
## Only for the client's warning glow.
static func riser_warning(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var start := Rules.GOLF_FU_RISER_PERIOD - Rules.GOLF_FU_RISER_WARN
	return clampf((u - start) / Rules.GOLF_FU_RISER_WARN, 0.0, 1.0)


## Where a Slider ([from, to, radius, period, phase]) is at time t.
static func slider_at(slider: Array, t: float) -> Vector2:
	var k := 0.5 - 0.5 * cos(TAU * (t + float(slider[4])) / float(slider[3]))
	return (slider[0] as Vector2).lerp(slider[1] as Vector2, k)


static func slider_velocity(slider: Array, t: float) -> Vector2:
	var period := float(slider[3])
	var speed := 0.5 * sin(TAU * (t + float(slider[4])) / period) * TAU / period
	return ((slider[1] as Vector2) - (slider[0] as Vector2)) * speed


## Everything solid on the course at time t, as [centre, radius, top height,
## velocity]: the fixed bumpers (as tall as anything gets), the Sliders and the
## Risers at their current height (a sunk one has top 0).
func solids(t: float) -> Array:
	var out := []
	var spec := layout()
	for obstacle: Vector3 in spec["bumpers"]:
		out.append([Vector2(obstacle.x, obstacle.y), obstacle.z, INF, Vector2.ZERO])
	for slider: Array in spec["sliders"]:
		out.append([slider_at(slider, t), float(slider[2]), Rules.GOLF_FU_SLIDER_HEIGHT, slider_velocity(slider, t)])
	for riser: Vector4 in spec["risers"]:
		out.append([Vector2(riser.x, riser.y), riser.z, riser_height(riser, t), Vector2.ZERO])
	return out


## The index of the highest Riser whose top covers this spot at time t, or -1.
func riser_under(at: Vector2, t: float) -> int:
	var best := -1
	var best_height := 0.0
	var risers: Array = layout()["risers"]
	for i in risers.size():
		var riser: Vector4 = risers[i]
		var height := riser_height(riser, t)
		if height > best_height and at.distance_squared_to(Vector2(riser.x, riser.y)) < riser.z * riser.z:
			best = i
			best_height = height
	return best


func round_step(sim: RoundSim) -> void:
	var winner := RoundSim.NO_WINNER
	var first := INF
	var cup: Vector2 = layout()["cup"]
	clock = sim.fight_time
	var now := solids(clock)
	for id: int in balls:
		var shot: GongBall = balls[id]
		shot.state_time += Rules.DT
		if shot.pinned:
			shot.pos = resolve_solid(shot.pos, Rules.GONG_BALL_RADIUS)
			_confine_ball(shot)
		else:
			var entry := _roll_ball_to_cup(sim, id, shot, cup, now)
			if entry < first:
				first = entry
				winner = id
		shot.pinned = false
		shot.hit_this_tick = false
	if winner != RoundSim.NO_WINNER:
		var shot := ball_for(winner)
		shot.pos = Vector3(cup.x, 0.0, cup.y)
		shot.vel = Vector3.ZERO
		holed = true
		sim.events.append({"t": "golf_fu_cup", "id": winner, "strokes": strokes[winner], "holed": true})
		sim.finish_hole(winner)


func _roll_ball_to_cup(sim: RoundSim, id: int, shot: GongBall, cup: Vector2, now: Array) -> float:
	var from := Vector2(shot.pos.x, shot.pos.z)
	var velocity := Vector2(shot.vel.x, shot.vel.z)
	var next := from + velocity * Rules.DT
	var over_cup := Geometry2D.get_closest_point_to_segment(cup, from, next).distance_to(cup) <= Rules.GOLF_FU_CUP_RADIUS
	if not over_cup:
		_skipping_cup.erase(id)
	elif int(strokes[id]) > 0 and not _skipping_cup.has(id) and shot.pos.y < Rules.PROP_CONTACT_HEIGHT:
		if velocity.length_squared() <= Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_SPEED:
			var dir := velocity.normalized()
			var offset := cup - from
			var across := offset.cross(dir)
			var reach := sqrt(maxf(0.0, Rules.GOLF_FU_CUP_RADIUS ** 2 - across * across))
			return maxf(0.0, offset.dot(dir) - reach) / maxf(velocity.length(), 0.001)
		_skipping_cup[id] = true
		sim.events.append({"t": "golf_fu_lip", "x": cup.x, "z": cup.y})
	for solid: Array in now:
		var at: Vector2 = solid[0]
		var radius := float(solid[1])
		# Lower than the ball's middle, or under it already: it rides on top instead.
		if float(solid[2]) < shot.pos.y + Rules.GONG_BALL_RADIUS * 0.5 or from.distance_squared_to(at) < radius * radius:
			continue
		var delta := next - at
		var limit := radius + Rules.GONG_BALL_RADIUS
		var moving: Vector2 = solid[3]
		var closing := velocity - moving
		if delta.length_squared() < limit * limit and closing.dot(delta) < 0.0:
			var normal := delta.normalized() if not delta.is_zero_approx() else -closing.normalized()
			velocity = moving + closing.bounce(normal) * Rules.GONG_WALL_BOUNCE
			next = at + normal * limit
			sim.events.append({"t": "golf_fu_bump", "x": next.x, "z": next.y})
			break
	# Height in the world frame: the terrain plus the ball's height above it.
	# vel.y is the ball's own vertical speed in flight (0 while it rolls).
	var spec := layout()
	var h_from := terrain_at(spec, from)
	var h_next := terrain_at(spec, next)
	var lift := riser_under(next, clock)
	var floor_next := h_next + (0.0 if lift < 0 else riser_height(spec["risers"][lift], clock))
	var under := riser_under(from, clock)
	var floor_from := h_from + (0.0 if under < 0 else riser_height(spec["risers"][under], clock))
	var world_y := shot.pos.y + h_from
	var rolling := world_y <= floor_from + 0.001 and shot.vel.y <= 0.0
	var vy := shot.vel.y
	if rolling:
		var grad := terrain_slope(spec, from)
		velocity -= grad * (Rules.GRAVITY * Rules.GOLF_FU_ROLL / (1.0 + grad.length_squared())) * Rules.DT
		vy = velocity.dot(grad)  # following the ground
	vy -= Rules.GRAVITY * Rules.DT
	var y := world_y + vy * Rules.DT
	if y <= floor_next + (Rules.GOLF_FU_LAUNCH_GAP if rolling else 0.0):
		if not rolling and shot.vel.y < -Rules.GOLF_FU_LANDING_HARD:
			velocity *= Rules.GOLF_FU_LANDING_KEEP
			sim.events.append({"t": "golf_fu_land", "x": next.x, "z": next.y})
		y = floor_next
		shot.vel.y = 0.0
		if lift >= 0:
			var riser: Vector4 = spec["risers"][lift]
			var rise := (riser_height(riser, clock) - riser_height(riser, clock - Rules.DT)) / Rules.DT
			if rise > 0.0:
				# Rising under the ball: carry it up, push it off the top.
				shot.vel.y = rise * Rules.GOLF_FU_RISER_FLING
				var out := next - Vector2(riser.x, riser.y)
				out = out.normalized() if not out.is_zero_approx() else Vector2.RIGHT
				velocity += out * maxf(0.0, Rules.GOLF_FU_RISER_SHOVE - velocity.dot(out))
				if is_zero_approx(riser_height(riser, clock - 2.0 * Rules.DT)):
					sim.events.append({"t": "golf_fu_lift", "x": riser.x, "z": riser.y})
		var drag := Rules.GONG_BALL_FRICTION
		for sand: Rect2 in spec["sand"]:
			if lift < 0 and sand.has_point(next):
				drag += Rules.GOLF_FU_SAND_DRAG
				break
		velocity = velocity.move_toward(Vector2.ZERO, drag * Rules.DT)
	else:
		shot.vel.y = vy  # flying: off a crest, a kicker or a Riser
	shot.pos = Vector3(next.x, y - h_next, next.y)
	shot.vel.x = velocity.x
	shot.vel.z = velocity.y
	_confine_ball(shot)
	return INF


## The low rail contains balls. Fighters still cross the edge and fall.
func _confine_ball(shot: GongBall) -> void:
	var spec := layout()
	if winds(spec):
		# Off the rail along its normal: out from the nearest centreline point.
		var at := Vector2(shot.pos.x, shot.pos.z)
		var near: Vector2 = path_nearest(spec, at)[0]
		var limit := half_width(spec) - Rules.GONG_BALL_RADIUS
		var off := at - near
		if off.length() > limit:
			var out := off.normalized()
			at = near + out * limit
			shot.pos.x = at.x
			shot.pos.z = at.y
			var flat := Vector2(shot.vel.x, shot.vel.z)
			var into := flat.dot(out)
			if into > 0.0:
				flat -= out * into * (1.0 + Rules.GONG_WALL_BOUNCE)
				shot.vel.x = flat.x
				shot.vel.z = flat.y
		return
	var half := Rules.GOLF_FU_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	if absf(shot.pos.x) > half.x:
		var side := signf(shot.pos.x)
		shot.pos.x = side * half.x
		if shot.vel.x * side > 0.0:
			shot.vel.x *= -Rules.GONG_WALL_BOUNCE
	if absf(shot.pos.z) > half.y:
		var side := signf(shot.pos.z)
		shot.pos.z = side * half.y
		if shot.vel.z * side > 0.0:
			shot.vel.z *= -Rules.GONG_WALL_BOUNCE


func to_array() -> Array:
	var view := []
	for id: int in balls:
		var shot := ball_for(id)
		view.append([id, slots[id], shot.pos.x, shot.pos.y, shot.pos.z])
	return view


func apply_array(view: Array) -> void:
	var seen := {}
	for entry: Array in view:
		var id := int(entry[0])
		seen[id] = true
		if not balls.has(id):
			balls[id] = GongBall.new()
		slots[id] = int(entry[1])
		var shot := ball_for(id)
		shot.id = -2 - int(slots[id])
		shot.pos = Vector3(entry[2], entry[3], entry[4])
	for id: int in balls.keys():
		if not seen.has(id):
			balls.erase(id)
