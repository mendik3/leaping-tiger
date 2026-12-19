class_name GolfFuKickers
extends GolfFuGimmick
## Kickers (glossary: Kicker; docs/golf-fu-course.md, Kicker and Flight over
## rails): a ramp with a lip that launches a ball hit hard enough. A ball
## crossing a lip forward at its gate speed or more (Rules.
## GOLF_FU_KICKER_MIN_SPEED unless the entry says) flies off it with the
## kicker's lift (m/s up) and is flagged in flight: it may cross rails,
## Hedges and the void until it lands. Slower, it rolls back off the ramp
## (GOLF_FU_KICKER_BACK of its speed); a ball meeting the lip from in front
## bounces off its face. A flying ball that meets a Leg more than
## GOLF_FU_KICKER_RAIL_TOP m below its floor is Dunked, not popped up onto it.
## Hole data "kickers": [[s, across, half-width, lift, gate speed (optional),
## look (optional), aim (optional)], ...], the lip across the path at s, the
## ramp GOLF_FU_KICKER_LENGTH m back down the path; with an aim, a Vector2(s,
## across) spot, the ramp and its lip face that spot instead (Dragon Spine's
## tongue throws across the path, over the void, to the last Leg). Its look: arena_views/golf_fu/kickers.gd.
## Events: golf_fu_kickers_launch (id, k, x, z, speed), golf_fu_kickers_back
## (id, k, x, z).

## Fighter id -> the kicker its ball flew off (in flight until it lands).
var flying: Dictionary = {}
## Fighter id -> where its ball was before it rolled this tick (x, z, world
## height): to see it cross a lip, and where a flight comes down from.
var _from: Dictionary = {}


## test_kickers: the plain test hole with a kicker at s 30 (lift 12 m/s) and
## a stretch with no right rail beyond it, s 40 to 52.
static func test_holes() -> Dictionary:
	return {"test_kickers": GolfFuZones.test_hole("Kicker (test)",
		{"kickers": [[30.0, 0.0, 1.4, 12.0]], "open": [Vector3(40.0, 52.0, 1.0)]})}


## The kickers' resolved data: [lip (x, z), heading (x, z), half-width, lift,
## gate] each.
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		var lip := GolfFuPath.path_point(spec, float(entry[0]), float(entry[1]))
		var d: Vector2 = GolfFuPath.path_at(spec, float(entry[0]))[1]
		if entry.size() > 6:
			var aim: Vector2 = entry[6]
			d = lip.direction_to(GolfFuPath.path_point(spec, aim.x, aim.y))
		out.append([lip, d, float(entry[2]), float(entry[3]),
			float(entry[4]) if entry.size() > 4 else Rules.GOLF_FU_KICKER_MIN_SPEED])
	spec["kicker_lips"] = out
	spec["void_edges"] = true  # a ball may fly off the course


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	flying.clear()
	_from.clear()


func ball_step(course: GolfFu, _sim: RoundSim, id: int, shot: GongBall) -> bool:
	var at := Vector2(shot.pos.x, shot.pos.z)
	_from[id] = Vector3(at.x, at.y, shot.pos.y + course.floor_height(at))
	return false


func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	if not _from.has(id):
		return
	var was: Vector3 = _from[id]
	var from := Vector2(was.x, was.y)
	var at := Vector2(shot.pos.x, shot.pos.z)
	if flying.has(id):
		if shot.pos.y <= 0.001 and shot.vel.y == 0.0:
			# Down on the floor: a Leg met from below is a Dunk.
			flying.erase(id)
			if was.z < course.floor_height(at) - Rules.GOLF_FU_KICKER_RAIL_TOP:
				course.dunk(sim, id, shot, false)
		return
	if not GolfFuZones.grounded(shot):
		return
	var lips: Array = course.layout().get("kicker_lips", [])
	for k in lips.size():
		var lip: Array = lips[k]
		var mouth: Vector2 = lip[0]
		var d: Vector2 = lip[1]
		var before := (from - mouth).dot(d)
		var after := (at - mouth).dot(d)
		if signf(before) == signf(after) or before == 0.0:
			continue
		var cross := from.lerp(at, before / (before - after))
		if absf((cross - mouth).dot(d.orthogonal())) > float(lip[2]):
			continue
		var v := Vector2(shot.vel.x, shot.vel.z)
		var along := v.dot(d)
		if before < 0.0 and along >= float(lip[4]):
			# Off the lip: up, flagged in flight.
			shot.pos.y = Rules.GOLF_FU_KICKER_LIP
			shot.vel.y = float(lip[3])
			flying[id] = k
			sim.events.append({"t": "golf_fu_kickers_launch", "id": id, "k": k, "x": cross.x, "z": cross.y,
				"speed": along})
		else:
			# Too slow up the ramp (or into the lip's face): back the way it came.
			v -= d * along * (1.0 + Rules.GOLF_FU_KICKER_BACK)
			var back := cross - d * signf(after) * (Rules.GONG_BALL_RADIUS * 0.5)
			shot.pos.x = back.x
			shot.pos.z = back.y
			shot.vel.x = v.x
			shot.vel.z = v.y
			if before < 0.0:
				sim.events.append({"t": "golf_fu_kickers_back", "id": id, "k": k, "x": cross.x, "z": cross.y})
		return


## A ball in flight off a kicker passes over rails, Hedges and the void.
func rail_hit(_course: GolfFu, _sim: RoundSim, id: int, _shot: GongBall, _out: Vector2) -> bool:
	return not flying.has(id)


func leave(id: int) -> void:
	flying.erase(id)
	_from.erase(id)
