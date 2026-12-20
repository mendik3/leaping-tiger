class_name GolfFuZones
extends RefCounted
## Surface zones in path coordinates for builder A's gimmick families
## (lacquer, rice, streams, rocket strips; docs/golf-fu-engine.md): a zone
## is [s from, s to, across from, across to] on a winding hole (across + to
## the right walking toward the cup), bending with the path. Static, no
## state. Also the plain test hole builder A's families start from.


## A zone entry [s0, s1, a0, a1] (a0, a1 optional: the whole width) as a
## Vector4(s0, s1, a0, a1), sorted.
static func zone(entry: Array) -> Vector4:
	var s0 := float(entry[0])
	var s1 := float(entry[1])
	var a0 := float(entry[2]) if entry.size() > 2 else -INF
	var a1 := float(entry[3]) if entry.size() > 3 else INF
	return Vector4(minf(s0, s1), maxf(s0, s1), minf(a0, a1), maxf(a0, a1))


## Whether path coordinates pc (GolfFuPath.path_coords) lie in this zone.
static func has(z: Vector4, pc: Vector2) -> bool:
	return pc.x >= z.x and pc.x <= z.y and pc.y >= z.z and pc.y <= z.w


## The index of the first zone in `zones` (Vector4s) holding this spot, or -1.
static func index_at(spec: Dictionary, zones: Array, at: Vector2) -> int:
	if zones.is_empty():
		return -1
	var pc := GolfFuPath.path_coords(spec, at)
	for i in zones.size():
		if has(zones[i] as Vector4, pc):
			return i
	return -1


## A zone's middle (x, z) and its outline as two edge lines (left, right; for
## the views), every `step` m along.
static func middle(spec: Dictionary, z: Vector4) -> Vector2:
	var a0 := z.z if is_finite(z.z) else -GolfFuPath.width_at(spec, (z.x + z.y) * 0.5)
	var a1 := z.w if is_finite(z.w) else GolfFuPath.width_at(spec, (z.x + z.y) * 0.5)
	return GolfFuPath.path_point(spec, (z.x + z.y) * 0.5, (a0 + a1) * 0.5)


static func edges(spec: Dictionary, z: Vector4, step := 1.0) -> Array[PackedVector2Array]:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := maxi(1, ceili((z.y - z.x) / step))
	for k in n + 1:
		var s := lerpf(z.x, z.y, float(k) / n)
		var w := GolfFuPath.width_at(spec, s)
		left.append(GolfFuPath.path_point(spec, s, maxf(z.z, -w)))
		right.append(GolfFuPath.path_point(spec, s, minf(z.w, w)))
	return [left, right]


## Whether a ball is on the ground: not flying off a kicker or a drum, nor
## falling off an edge (its height is over the floor under it).
static func grounded(shot: GongBall) -> bool:
	return absf(shot.pos.y) < Rules.GOLF_FU_GROUNDED and shot.vel.y <= 0.0


## The plain test hole builder A's families start from: a 70 m Leg, a bend,
## a 30 m Leg; tee at s 4, cup at s `cup_s`, plus `extra` keys.
static func test_hole(title: String, extra: Dictionary, cup_s := 92.0, width := 5.0) -> Dictionary:
	var hole := {"title": title, "path": [Vector2(-40, 0), Vector2(30, 0), Vector2(30, -30)],
		"width": width, "bend": 8.0, "heights": [0.0, 0.0, 0.0], "along": {"tee": Vector2(4, 0), "cup": Vector2(cup_s, 0)}}
	for k: Variant in extra:
		if String(k) == "along":
			for a: Variant in (extra[k] as Dictionary):
				(hole["along"] as Dictionary)[a] = (extra[k] as Dictionary)[a]
		else:
			hole[k] = extra[k]
	return hole


## Bots: where a putt from `ball` along `aim` is meant to end up: as far as
## the cup, at most Rules.GOLF_FU_BOT_REACH m (bot_shot knows the line, not
## the length).
static func bot_target(course: GolfFu, ball: Vector2, aim: Vector2) -> Vector2:
	return ball + aim.normalized() * minf(ball.distance_to(course.cup()), Rules.GOLF_FU_BOT_REACH)


## Bots: a bot_shot answer turning `aim` toward `to` ({} when it is the same),
## by at most Rules.GOLF_FU_BOT_AIM_TURN: the bot lined up for `aim`, and a
## bigger turn could leave its ball outside the Swing's arc (a miss, every
## time, where the bot could not stand straight behind it).
static func bot_aim(ball: Vector2, aim: Vector2, to: Vector2) -> Dictionary:
	if ball.distance_to(to) < 0.01 or aim.is_zero_approx():
		return {}
	var way := ball.direction_to(to)
	var turn := clampf(aim.angle_to(way), -Rules.GOLF_FU_BOT_AIM_TURN, Rules.GOLF_FU_BOT_AIM_TURN)
	way = aim.normalized().rotated(turn)
	return {} if way.is_equal_approx(aim.normalized()) else {"aim": way}
