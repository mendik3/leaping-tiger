class_name GolfFuPegs
extends GolfFuGimmick
## The pachinko board (glossary: Pachinko board; docs/golf-fu-course.md): a
## steep straight of the path studded with pegs, small posts
## (Rules.GOLF_FU_PEGS_RADIUS) in staggered rows Rules spacing apart, and
## slot dividers at its foot. No randomness: pegs and the physics sort a
## ball into a slot by its line and pace, so it is the same on every machine.
## Balls only: fighters step over the low pegs and dividers. Hole data "pegs": [[s from, s to,
## spacing, [slot divider across, ...], slot length, (optional) the slots'
## painted signs in the view's order ("fish", "sand", "firework", "wave")],
## ...]; the slots' own contents (a pond, sand, a rocket strip, a stream) are
## the hole's other data. Its look: arena_views/golf_fu/pegs.gd. Events: golf_fu_pegs_ping
## (x, z, speed).


## test_pegs: the plain test hole with a board from s 30 to 45, pegs 2.4 m
## apart (at the spec's 1.6 m a ball, 1.3 m across, cannot pass a row),
## (dividers at
## -2.25, 0 and 2.25, 5 m long), the second half of it falling 2 m.
static func test_holes() -> Dictionary:
	return {"test_pegs": {"title": "Pachinko board (test)",
		"path": [Vector2(-40, 0), Vector2(-10, 0), Vector2(5, 0), Vector2(40, 0), Vector2(40, -30)],
		"width": 4.5, "bend": 8.0, "heights": [2.0, 2.0, 0.0, 0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(100, 0)},
		"pegs": [[30.0, 45.0, 2.4, [-2.25, 0.0, 2.25], 5.0]]}}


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


## Balls only: the pegs and slot dividers are low, fighters step over them
## (so they are no solids). A ball on the ground touching one bounces off it
## (GOLF_FU_PEGS_BOUNCE of its speed into it comes back), pinging.
func after_roll(course: GolfFu, sim: RoundSim, _id: int, shot: GongBall) -> void:
	if not GolfFuZones.grounded(shot):
		return
	var spec := course.layout()
	var at := Vector2(shot.pos.x, shot.pos.z)
	var v := Vector2(shot.vel.x, shot.vel.z)
	var spots: Array = spec.get("peg_spots", [])
	for i in spots.size():
		var c: Vector2 = spots[i]
		var hit := _bounce(at, v, c, Rules.GOLF_FU_PEGS_RADIUS, 1.0 if i % 2 == 0 else -1.0)
		if hit.is_empty():
			continue
		at = hit[0]
		v = hit[1]
		if float(hit[2]) > Rules.GOLF_FU_PEGS_PING_SPEED:
			sim.events.append({"t": "golf_fu_pegs_ping", "x": c.x, "z": c.y, "speed": float(hit[2]), "k": i})
	if _on_board(spec, at):
		var way: Vector2 = GolfFuPath.path_at(spec, GolfFuPath.path_coords(spec, at).x)[1]
		v += way * Rules.GOLF_FU_PEGS_FALL * Rules.DT
	for w: Array in spec.get("peg_walls", []):
		var c := Geometry2D.get_closest_point_to_segment(at, w[0], w[1])
		var hit := _bounce(at, v, c, Rules.GOLF_FU_PEGS_WALL)
		if not hit.is_empty():
			at = hit[0]
			v = hit[1]
	shot.pos.x = at.x
	shot.pos.z = at.y
	shot.vel.x = v.x
	shot.vel.z = v.y


## A ball at `at` moving `v` against a post at `c` this thick: [where it is
## put, its new velocity, its speed into the post], or [] if it is clear. It
## keeps GOLF_FU_PEGS_BOUNCE of its speed into the post, and at least
## GOLF_FU_PEGS_GLANCE of it round the post (to the side it was going, else
## `side`), so a ball meeting a peg square on rolls off round it instead of
## coming straight back up the board.
static func _bounce(at: Vector2, v: Vector2, c: Vector2, radius: float, side := 1.0) -> Array:
	var out := at - c
	var reach := radius + Rules.GONG_BALL_RADIUS
	var d := out.length()
	if d >= reach or d < 0.0001:
		return []
	var n := out / d
	var into := -v.dot(n)
	if into > 0.0:
		var t := n.orthogonal()
		var round := v.dot(t)
		var way := signf(round) if absf(round) > 0.01 else side
		round = way * maxf(absf(round), into * Rules.GOLF_FU_PEGS_GLANCE)
		v = t * round + n * into * Rules.GOLF_FU_PEGS_BOUNCE
	return [c + n * reach, v, maxf(into, 0.0)]


## Less felt drag on the board (a steep lacquered face) and a pull down it
## (GOLF_FU_PEGS_FALL), so balls tumble through to the slots.
func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	return Rules.GOLF_FU_PEGS_DRAG if _on_board(course.layout(), at) else 1.0


static func _on_board(spec: Dictionary, at: Vector2) -> bool:
	var pc := GolfFuPath.path_coords(spec, at)
	for entry: Array in spec.get("pegs", []):
		if pc.x >= float(entry[0]) and pc.x <= float(entry[1]) and absf(pc.y) <= GolfFuPath.width_at(spec, pc.x):
			return true
	return false


## Bots: a putt down (or on) the board is aimed at a slant, at the foot of
## the slot beside the one straight ahead, so it glances off the pegs
## instead of meeting one square on (and coming straight back up). `tries`
## (the ball's relocations so far: a Dunk sends it back to the same spot)
## picks another slant each time (GOLF_FU_PEGS_BOT_TURNS), so a line that
## ended in the koi pond is not played again and again.
func aim_goal(course: GolfFu, ball: Vector2, goal: Vector2, tries := 0) -> Vector2:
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
		var turns := Rules.GOLF_FU_PEGS_BOT_TURNS
		var skew := Rules.GOLF_FU_PEGS_BOT_SKEW * turns[tries % turns.size()]
		var aim := across + skew if across < 0.0 else across - skew
		return GolfFuPath.path_point(spec, s1 + 1.0, clampf(aim, -half, half))
	return goal


func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, _charge: float) -> Dictionary:
	if aim.is_zero_approx():
		return {}
	return GolfFuZones.bot_aim(ball, aim, aim_goal(course, ball, GolfFuZones.bot_target(course, ball, aim),
		int(course.relocations.get(id, 0))))
