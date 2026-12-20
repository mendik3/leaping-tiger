class_name GolfFuGongWalls
extends GolfFuGimmick
## Gong walls (glossary: Gong wall; docs/golf-fu-course.md): a bend's outer
## rail set with bronze gongs every Rules.GOLF_FU_GONG_WALLS_SPACING m, each a
## disc standing GOLF_FU_GONG_WALLS_DEPTH m into the fairway. A ball off a gong
## rebounds at GOLF_FU_GONG_WALLS_BOUNCE times its speed (at most
## PROP_SPEED_MAX: pinball), then the gong rests GOLF_FU_GONG_WALLS_REST s (an
## ordinary bounce meanwhile, so nothing loops). A knocked fighter hitting a
## gong is bounced back at GOLF_FU_GONG_WALLS_KNOCK m/s with a BONG, nothing
## more. Hole data "gong_walls": [[s from, s to, side (optional: the
## bend's outer side)], ...]. Its look: arena_views/golf_fu/gong_walls.gd.
## Events: golf_fu_gong_walls_ring (k, x, z, speed).

## Per gong, the fight time it last rang (-INF: never).
var rang: Array[float] = []
## Fighter ids bounced off a gong this knock (cleared when it stands again).
var _bounced: Dictionary = {}


## test_gong_walls: the plain test hole with gongs on the bend's outer rail.
static func test_holes() -> Dictionary:
	return {"test_gong_walls": GolfFuZones.test_hole("Gong wall (test)", {"gong_walls": [[56.0, 80.0]]})}


## Resolved "gong_spots": [centre (x, z), face normal into the fairway] per gong.
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		var s0 := float(entry[0])
		var s1 := float(entry[1])
		var side := float(entry[2]) if entry.size() > 2 else outer_side(spec, s0, s1)
		var n := maxi(1, int(floor((s1 - s0) / Rules.GOLF_FU_GONG_WALLS_SPACING)))
		for k in n:
			var s := s0 + (k + 0.5) * (s1 - s0) / n
			var w := GolfFuPath.width_at(spec, s)
			var at := GolfFuPath.path_point(spec, s, side * (w + Rules.GOLF_FU_GONG_WALLS_RADIUS - Rules.GOLF_FU_GONG_WALLS_DEPTH))
			var face := GolfFuPath.path_point(spec, s, 0.0) - at
			out.append([at, face.normalized()])
	spec["gong_spots"] = out


## The outer side of the bend from s0 to s1 (+1 right, -1 left).
static func outer_side(spec: Dictionary, s0: float, s1: float) -> float:
	var d0: Vector2 = GolfFuPath.path_at(spec, s0)[1]
	var d1: Vector2 = GolfFuPath.path_at(spec, (s0 + s1) * 0.5)[1]
	var right := Vector2(-d0.y, d0.x)
	return -1.0 if d1.dot(right) > 0.0 else 1.0


func setup(course: GolfFu, _sim: RoundSim) -> void:
	rang.clear()
	for g: Variant in course.layout().get("gong_spots", []):
		rang.append(-INF)
	_bounced.clear()


func _resting(k: int, t: float) -> bool:
	return k < rang.size() and t - rang[k] < Rules.GOLF_FU_GONG_WALLS_REST


func solids(course: GolfFu, t: float, out: Array) -> void:
	var spots: Array = course.layout().get("gong_spots", [])
	for k in spots.size():
		var g: Array = spots[k]
		out.append(GolfFuSolids.disc(g[0], Rules.GOLF_FU_GONG_WALLS_RADIUS, INF, Vector2.ZERO, key, k,
			-1.0 if _resting(k, t) else Rules.GOLF_FU_GONG_WALLS_BOUNCE))


func ball_bumped(_course: GolfFu, sim: RoundSim, _id: int, shot: GongBall, solid: Array, speed: float) -> void:
	var k := int(solid[GolfFuSolids.TAG])
	var flat := Vector2(shot.vel.x, shot.vel.z).limit_length(Rules.PROP_SPEED_MAX)
	shot.vel.x = flat.x
	shot.vel.z = flat.y
	if k < 0 or k >= rang.size() or _resting(k, sim.fight_time) or speed < 1.0:
		return
	rang[k] = sim.fight_time
	var at: Vector2 = solid[GolfFuSolids.A]
	sim.events.append({"t": "golf_fu_gong_walls_ring", "k": k, "x": at.x, "z": at.y, "speed": speed})


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spots: Array = course.layout().get("gong_spots", [])
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.state != Fighter.State.KNOCKBACK:
			_bounced.erase(id)
			continue
		if _bounced.has(id) or f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		var at := Vector2(f.pos.x, f.pos.z)
		for k in spots.size():
			var g: Array = spots[k]
			var c: Vector2 = g[0]
			var out := at - c
			var flat := Vector2(f.vel.x, f.vel.z)
			if out.length() < Rules.GOLF_FU_GONG_WALLS_RADIUS + f.stat("radius") + 0.15 and flat.dot(out) <= 0.0:
				var n := out.normalized() if not out.is_zero_approx() else (g[1] as Vector2)
				f.vel.x = n.x * Rules.GOLF_FU_GONG_WALLS_KNOCK
				f.vel.z = n.y * Rules.GOLF_FU_GONG_WALLS_KNOCK
				_bounced[id] = true
				if k < rang.size():
					rang[k] = sim.fight_time
				sim.events.append({"t": "golf_fu_gong_walls_ring", "k": k, "x": c.x, "z": c.y, "speed": flat.length(),
					"fighter": id})
				break


func leave(id: int) -> void:
	_bounced.erase(id)


func to_array() -> Array:
	return []
