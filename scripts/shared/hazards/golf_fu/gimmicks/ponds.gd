class_name GolfFuPonds
extends GolfFuGimmick
## Koi ponds and plunge pools (glossary: Koi pond; docs/golf-fu-course.md):
## water in the fairway. They are lost-ball zones (resolve adds them to the
## hole's "lost"), so a ball on the ground in one is Dunked and comes back to
## its stroke spot, bots keep their putts out, and a fighter's return spot
## steps out of them. A fighter whose centre comes down in the water is rung
## out, to come back on the bank after Rules.GOLF_FU_RESPAWN_TIME. Hole data
## "ponds": [Vector3(s, across, radius), ...]. Its look:
## arena_views/golf_fu/ponds.gd. Events: golf_fu_ponds_fall (id, x, z).


## test_ponds: the plain test hole with a pond in the first Leg's right half
## and one behind the cup.
static func test_holes() -> Dictionary:
	return {"test_ponds": GolfFuZones.test_hole("Koi ponds (test)",
		{"ponds": [Vector3(40.0, 2.2, 2.2), Vector3(92.0, 0.0, 1.8)]}, 84.0)}


func resolve(spec: Dictionary) -> void:
	var waters: Array = []
	for p: Vector3 in spec.get(key, []):
		var at := GolfFuPath.path_point(spec, p.x, p.y)
		waters.append(Vector3(at.x, at.y, p.z))
		(spec["lost"] as Array).append(Vector3(at.x, at.y, p.z))
	spec["pond_waters"] = waters


## The index of the pond whose water this spot is in, or -1.
static func pond_at(spec: Dictionary, at: Vector2) -> int:
	var waters: Array = spec.get("pond_waters", [])
	for i in waters.size():
		var w: Vector3 = waters[i]
		if at.distance_squared_to(Vector2(w.x, w.y)) < w.z * w.z:
			return i
	return -1


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > 0.001 or f.state == Fighter.State.LEDGE:
			continue
		var at := Vector2(f.pos.x, f.pos.z)
		if pond_at(spec, at) >= 0:
			f.skip_out()  # into the water: a Ring-out, back on the bank (return_spot)
			sim.events.append({"t": "golf_fu_ponds_fall", "id": id, "x": at.x, "z": at.y})


## Bots walk round the water like round a Bumper, never through it. They
## walk the dry lanes beside a stream (GolfFuStreams) too: one standing in a
## stream on its way somewhere dry first steps out to the nearer bank that is
## floor (GOLF_FU_PONDS_BOT_BANK m past it), and one whose straight walk would
## cut across a stream to somewhere dry on the same side keeps to that side, so the
## flow never drifts it into the stream's pool.
func bot_goal(course: GolfFu, _id: int, at: Vector2, to: Vector2) -> Vector2:
	var d0 := at.distance_to(to)
	if d0 < 0.01:
		return to
	var spec := course.layout()
	var zones: Array = spec.get("stream_zones", [])
	var inside := GolfFuZones.index_at(spec, zones, at)
	if inside >= 0 and GolfFuZones.index_at(spec, zones, to) < 0:
		var z: Vector4 = zones[inside]
		var pc := GolfFuPath.path_coords(spec, at)
		var room := GolfFuPath.width_at(spec, pc.x) - Rules.GOLF_FU_PONDS_BOT_BANK
		var banks: Array[float] = [z.z - Rules.GOLF_FU_PONDS_BOT_BANK, z.w + Rules.GOLF_FU_PONDS_BOT_BANK]
		if absf(pc.y - banks[1]) < absf(pc.y - banks[0]):
			banks.reverse()
		for across: float in banks:
			if absf(across) <= room:
				return GolfFuPath.path_point(spec, pc.x, across)
	elif inside < 0 and GolfFuZones.index_at(spec, zones, to) < 0:
		for k in range(1, Rules.GOLF_FU_PONDS_BOT_SAMPLES):
			var cut := GolfFuZones.index_at(spec, zones, at.lerp(to, float(k) / Rules.GOLF_FU_PONDS_BOT_SAMPLES))
			if cut < 0:
				continue
			var z: Vector4 = zones[cut]
			var mine := GolfFuPath.path_coords(spec, at).y
			var there := GolfFuPath.path_coords(spec, to)
			if (mine < z.z) != (there.y < z.z):
				break  # it is on the stream's far side: across it is the way
			var room := GolfFuPath.width_at(spec, there.x) - Rules.GOLF_FU_PONDS_BOT_BANK
			var across := minf(there.y, z.z - Rules.GOLF_FU_PONDS_BOT_BANK) if mine < z.z \
				else maxf(there.y, z.w + Rules.GOLF_FU_PONDS_BOT_BANK)
			if absf(across) <= room:
				to = GolfFuPath.path_point(spec, there.x, across)
				d0 = at.distance_to(to)
			break
	# A walk off the floor (to a ball round a bend) is no straight line: the
	# bot follows the path there, so the water is not in its way.
	for k in range(1, Rules.GOLF_FU_PONDS_BOT_SAMPLES):
		if GolfFuPath.edge_room(spec, at.lerp(to, float(k) / Rules.GOLF_FU_PONDS_BOT_SAMPLES)) < 0.0:
			return to
	var way := at.direction_to(to)
	var turned := false
	for w: Vector3 in course.layout().get("pond_waters", []):
		var c := Vector2(w.x, w.y)
		var keep := w.z + Rules.GOLF_FU_PONDS_BOT_KEEP
		var rel := c - at
		var d := rel.length()
		if d > keep + Rules.GOLF_FU_PONDS_BOT_LOOK or way.dot(rel) <= 0.0:
			continue
		# Passing beside it: go on; heading at it: along its rim instead.
		if absf(way.cross(rel)) >= keep and d > keep:
			continue
		var side := rel.orthogonal().normalized()
		if side.dot(way) < 0.0:
			side = -side
		var out := -rel.normalized() * clampf((keep - d) / keep, 0.0, 1.0)
		way = (side + out).normalized()
		turned = true
	# Round its rim: a spot a little ahead that way instead.
	return at + way * minf(d0, Rules.GOLF_FU_PONDS_BOT_LOOK) if turned else to


## Bots (GolfFuGimmick.bot_shot): a putt whose roll (a Fighter's power taken
## as 1) would run into the water is played softer, down to
## GOLF_FU_PONDS_BOT_EASE_MAX less charge, to stop short of it; if that does
## not keep it out, it is played anyway. (Turning the aim off the bot's own
## line can leave the ball outside its Swing, so it does not.)
func bot_shot(course: GolfFu, _id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	if aim.is_zero_approx() or course.layout().get("pond_waters", []).is_empty():
		return {}
	var speed := Rules.GOLF_FU_PONDS_BOT_TAP if charge <= 0.0 \
		else Rules.PROP_KICK_MIN + charge * (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN)
	var way := aim.normalized()
	if not wets(course, ball, way, speed):
		return {}
	var softer := charge - Rules.GOLF_FU_PONDS_BOT_EASE
	while charge > 0.0 and softer >= charge - Rules.GOLF_FU_PONDS_BOT_EASE_MAX and softer > 0.0:
		var v := Rules.PROP_KICK_MIN + softer * (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN)
		if not wets(course, ball, way, v):
			return {"charge": softer}
		softer -= Rules.GOLF_FU_PONDS_BOT_EASE
	return {}


## Whether a ball rolled from `ball` along `way` at `speed` (the felt's drag,
## no rails) comes to the water before it stops.
static func wets(course: GolfFu, ball: Vector2, way: Vector2, speed: float) -> bool:
	var spec := course.layout()
	var at := ball
	var v := speed
	while v > 0.0:
		at += way * v * Rules.GOLF_FU_PONDS_BOT_STEP_TIME
		v -= Rules.GONG_BALL_FRICTION * Rules.GOLF_FU_PONDS_BOT_STEP_TIME
		if GolfFuPath.edge_room(spec, at) < 0.0:
			return false  # off the floor or into a rail first
		for w: Vector3 in spec.get("pond_waters", []):
			if at.distance_to(Vector2(w.x, w.y)) < w.z + Rules.GOLF_FU_PONDS_BOT_MARGIN:
				return true
	return false
