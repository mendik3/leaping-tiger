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


## Bots walk round the water like round a Bumper, never through it.
func bot_walk_to(course: GolfFu, _id: int, at: Vector2, to: Vector2) -> Vector2:
	var d0 := at.distance_to(to)
	if d0 < 0.01:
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
