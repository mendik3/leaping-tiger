class_name GolfFuPegs
extends GolfFuGimmick
## The pachinko board (glossary: Pachinko board; docs/golf-fu-course.md): a
## steep straight of the path studded with pegs, small posts
## (Rules.GOLF_FU_PEGS_RADIUS) in staggered rows Rules spacing apart, and
## slot dividers at its foot. No randomness: pegs and the physics sort a
## ball into a slot by its line and pace, so it is the same on every machine.
## For fighters the pegs are posts. Hole data "pegs": [[s from, s to,
## spacing, [slot divider across, ...], slot length], ...]; the slots' own
## contents (a pond, sand, a rocket strip, a stream) are the hole's other
## data. Its look: arena_views/golf_fu/pegs.gd. Events: golf_fu_pegs_ping
## (x, z, speed).


## test_pegs: the plain test hole with a board from s 30 to 45, pegs 1.8 m
## apart (at the spec's 1.6 the 1.3 m gaps stop a heavy fighter, 1.4 m wide:
## walker_fits), (dividers at
## -2.25, 0 and 2.25, 5 m long), the second half of it falling 2 m.
static func test_holes() -> Dictionary:
	return {"test_pegs": {"title": "Pachinko board (test)",
		"path": [Vector2(-40, 0), Vector2(-10, 0), Vector2(5, 0), Vector2(40, 0), Vector2(40, -30)],
		"width": 4.5, "bend": 8.0, "heights": [2.0, 2.0, 0.0, 0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(100, 0)},
		"pegs": [[30.0, 45.0, 1.8, [-2.25, 0.0, 2.25], 5.0]]}}


## Lattice like GolfFuProps.pachinko_pegs: rows `spacing` apart from
## GOLF_FU_PEGS_TOP m down to GOLF_FU_PEGS_FOOT m before the foot, every
## other row one peg short and shifted half a spacing, each centred, at least
## GOLF_FU_PEGS_MARGIN m in from the sides. (x across, d along from the top).
static func lattice(length: float, half: float, spacing: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var span := half - Rules.GOLF_FU_PEGS_MARGIN
	var full := int(floor(span * 2.0 / spacing + 0.001)) + 1
	var row := 0
	var d := Rules.GOLF_FU_PEGS_TOP
	while d < length - Rules.GOLF_FU_PEGS_FOOT:
		var n := full if row % 2 == 0 else full - 1
		for k in n:
			out.append(Vector2((k - (n - 1) * 0.5) * spacing, d))
		row += 1
		d += spacing
	return out


## Whether a fighter of this radius fits between neighbouring pegs (and
## between the outer pegs and the board's sides) at this spacing.
static func walker_fits(half: float, spacing: float, radius: float) -> bool:
	var gap := spacing - 2.0 * Rules.GOLF_FU_PEGS_RADIUS
	var outer := (lattice(10.0, half, spacing)[0] as Vector2).x
	var side := half + outer - Rules.GOLF_FU_PEGS_RADIUS
	return 2.0 * radius <= gap or 2.0 * radius <= side


## Resolved: "peg_spots" (x, z) of every peg, and "peg_walls" [a, b] of
## every slot divider.
func resolve(spec: Dictionary) -> void:
	var spots: Array = []
	var walls: Array = []
	for entry: Array in spec.get(key, []):
		var s0 := float(entry[0])
		var s1 := float(entry[1])
		var half := GolfFuPath.width_at(spec, s0)
		for p: Vector2 in lattice(s1 - s0, half, float(entry[2])):
			spots.append(GolfFuPath.path_point(spec, s0 + p.y, p.x))
		var slot_len := float(entry[4]) if entry.size() > 4 else 0.0
		for x: Variant in (entry[3] if entry.size() > 3 else []):
			walls.append([GolfFuPath.path_point(spec, s1, float(x)), GolfFuPath.path_point(spec, s1 + slot_len, float(x))])
	spec["peg_spots"] = spots
	spec["peg_walls"] = walls


func solids(course: GolfFu, _t: float, out: Array) -> void:
	var spec := course.layout()
	var spots: Array = spec.get("peg_spots", [])
	for i in spots.size():
		out.append(GolfFuSolids.disc(spots[i], Rules.GOLF_FU_PEGS_RADIUS, INF, Vector2.ZERO, key, i,
			Rules.GOLF_FU_PEGS_BOUNCE))
	var walls: Array = spec.get("peg_walls", [])
	for i in walls.size():
		var w: Array = walls[i]
		out.append(GolfFuSolids.segment(w[0], w[1], Rules.GOLF_FU_PEGS_WALL, INF, Vector2.ZERO, key, -1 - i))


func ball_bumped(_course: GolfFu, sim: RoundSim, _id: int, shot: GongBall, solid: Array, speed: float) -> void:
	if int(solid[GolfFuSolids.TAG]) >= 0 and speed > 0.5:
		var at: Vector2 = solid[GolfFuSolids.A]
		sim.events.append({"t": "golf_fu_pegs_ping", "x": at.x, "z": at.y, "speed": speed,
			"k": int(solid[GolfFuSolids.TAG])})
	shot.pos.y = shot.pos.y  # (nothing more: the bounce is the peg's own)


## Bots: a putt down (or on) the board is aimed at a slant, at the foot of
## the slot beside the one straight ahead, so it glances off the pegs
## instead of meeting one square on (and coming straight back up).
func bot_goal(course: GolfFu, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	var s_ball := GolfFuPath.path_coords(spec, ball).x
	var s_goal := GolfFuPath.path_coords(spec, goal).x
	for entry: Array in spec.get(key, []):
		var s0 := float(entry[0])
		var s1 := float(entry[1])
		if s_ball > s1 or s_goal < s0 or s_ball < s0 - Rules.GOLF_FU_PEGS_BOT_REACH:
			continue
		var half := GolfFuPath.width_at(spec, s1) - Rules.GOLF_FU_PEGS_MARGIN
		var across := GolfFuPath.path_coords(spec, ball).y
		var aim := across + Rules.GOLF_FU_PEGS_BOT_SKEW if across < 0.0 else across - Rules.GOLF_FU_PEGS_BOT_SKEW
		return GolfFuPath.path_point(spec, s1 + 1.0, clampf(aim, -half, half))
	return goal


## Bots walking into a slot divider go round its far end (the slots open
## there) instead of pressing against it.
func bot_steer(course: GolfFu, at: Vector2, move: Vector2) -> Vector2:
	if move.is_zero_approx():
		return move
	var length := move.length()
	var ahead := at + move / length * Rules.GOLF_FU_PEGS_BOT_LOOK
	for w: Array in course.layout().get("peg_walls", []):
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		if Geometry2D.segment_intersects_segment(at, ahead, a, b) == null:
			continue
		var past := b + a.direction_to(b) * Rules.GOLF_FU_PEGS_BOT_LOOK
		past += (at - Geometry2D.get_closest_point_to_segment(at, a, b)).normalized() * Rules.GOLF_FU_PEGS_BOT_LOOK * 0.5
		return at.direction_to(past) * length
	return move
