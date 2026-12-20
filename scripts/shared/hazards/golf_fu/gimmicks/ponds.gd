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


## Fighter id -> animal (GolfFuStrike.note_animals): a bot's putt is judged
## at the pace its own Swing really gives the ball.
var animals: Dictionary = {}
## Fighter id -> where it stood last tick (Vector2), for the bot hook's tap.
var spots: Dictionary = {}


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	animals.clear()
	spots.clear()


func leave(id: int) -> void:
	animals.erase(id)
	spots.erase(id)


func round_step(course: GolfFu, sim: RoundSim) -> void:
	GolfFuStrike.note_animals(sim, animals)
	for id: int in sim.fighters:
		var at: Vector3 = (sim.fighters[id] as Fighter).pos
		spots[id] = Vector2(at.x, at.z)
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


## Bots (GolfFuGimmick.bot_shot): a putt whose roll would run into the
## water is played softer, down to GOLF_FU_PONDS_BOT_EASE_MAX less charge, to
## stop short of it; failing that, a tap if the bot stands within its
## Combo's first hit of the ball and a tap (its pace taken
## GOLF_FU_PONDS_BOT_TAP_SAFE times over) stays dry; else it is played anyway. Each charge is judged as the bot's Swing really lets it go
## (GolfFuStrike.legal_charge: a light's softest Swing is far from soft) at
## its own power (a power of 1 for a golfer not yet seen). (Turning the aim off
## the bot's own line can leave the ball outside its Swing, so it does not.)
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	if aim.is_zero_approx() or course.layout().get("pond_waters", []).is_empty():
		return {}
	var animal := String(animals.get(id, ""))
	var way := aim.normalized()
	if not wets(course, ball, way, _pace(animal, charge)):
		return {}
	var softer := charge - Rules.GOLF_FU_PONDS_BOT_EASE
	while charge > 0.0 and softer >= charge - Rules.GOLF_FU_PONDS_BOT_EASE_MAX and softer > 0.0:
		if not wets(course, ball, way, _pace(animal, softer)):
			return {"charge": softer}
		softer -= Rules.GOLF_FU_PONDS_BOT_EASE
	if charge > 0.0 and _can_tap(id, animal, ball, way) \
			and not wets(course, ball, way, _pace(animal, 0.0) * Rules.GOLF_FU_PONDS_BOT_TAP_SAFE):
		return {"charge": 0.0}
	return {}


## Whether bot `id` stands within its Combo's first hit of the ball and
## behind it along `way` (a tap sends the ball straight away from the bot),
## within GOLF_FU_PONDS_BOT_TAP_LINE.
func _can_tap(id: int, animal: String, ball: Vector2, way: Vector2) -> bool:
	var first: Dictionary = Rules.combo_hit(animal, 1) if not animal.is_empty() else {}
	if first.is_empty() or not spots.has(id):
		return false
	var spot: Vector2 = spots[id]
	return spot.distance_to(ball) < float(first["range"]) + Rules.GONG_BALL_RADIUS - 0.05 \
		and spot.direction_to(ball).dot(way) > Rules.GOLF_FU_PONDS_BOT_TAP_LINE


## The pace (m/s) a bot's shot at `charge` gives its ball (0: a tap).
static func _pace(animal: String, charge: float) -> float:
	if animal.is_empty():
		return Rules.GOLF_FU_PONDS_BOT_TAP if charge <= 0.0 \
			else Rules.PROP_KICK_MIN + charge * (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN)
	if charge <= 0.0:
		return GolfFuStrike.shot_speed(animal, 0.0) if Rules.combo_hits(animal) > 0 else Rules.GOLF_FU_PONDS_BOT_TAP
	return GolfFuStrike.shot_speed(animal, GolfFuStrike.legal_charge(animal, charge))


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
