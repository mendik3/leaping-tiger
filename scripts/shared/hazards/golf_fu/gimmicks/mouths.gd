class_name GolfFuMouths
extends GolfFuGimmick
## The dragon mouth (glossary: Dragon mouth; docs/golf-fu-course.md): a stone
## dragon's head facing down the hole toward the tee. Its jaws are open
## Rules.GOLF_FU_MOUTH_OPEN s of every GOLF_FU_MOUTH_CYCLE s (a pure function
## of the fight time); open, a ball rolling into its mouth at any pace (from
## GOLF_FU_MOUTH_MIN m/s, a soft putt, to a full Swing) is swallowed, hidden
## GOLF_FU_MOUTH_RIDE s (it cannot be struck), and comes out of the tail at
## GOLF_FU_MOUTH_OUT m/s along the path. Shut, or met from too far off its
## axis, the mouth is a Bumper; the head behind it is one always. Balls only. The stroke spot stays its own fighter's.
## Hole data "mouths": [[s, across, exit s, exit across], ...]. Its look:
## arena_views/golf_fu/mouths.gd. Events: golf_fu_mouths_swallow (id, k, x,
## z), golf_fu_mouths_spit (id, k, x, z, dx, dz, reloc: true).

## Fighter id -> [mouth index, fight time it comes out]: riding inside.
var riding: Dictionary = {}


## test_mouths: the plain test hole with a mouth at s 30 and its tail at s 60.
static func test_holes() -> Dictionary:
	return {"test_mouths": GolfFuZones.test_hole("Dragon mouth (test)", {"mouths": [[30.0, -1.5, 60.0, 1.0]]})}


## Resolved "mouth_heads": [mouth disc centre (x, z), head (x, z), tail (x,
## z), out (unit), mouth point, the jaw's lip (x, z)] each. The disc sits
## back so its front is GOLF_FU_MOUTH_REACH m in front of the mouth point.
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		var mouth := GolfFuPath.path_point(spec, float(entry[0]), float(entry[1]))
		var d: Vector2 = GolfFuPath.path_at(spec, float(entry[0]))[1]
		var tail := GolfFuPath.path_point(spec, float(entry[2]), float(entry[3]))
		var disc := mouth + d * (Rules.GOLF_FU_MOUTH_RADIUS - Rules.GOLF_FU_MOUTH_REACH)
		out.append([disc, mouth + d * Rules.GOLF_FU_MOUTH_BACK, tail, GolfFuPath.path_at(spec, float(entry[2]))[1], mouth])
	spec["mouth_heads"] = out


## Whether the jaws are open at time t.
static func open(t: float) -> bool:
	return fposmod(t, Rules.GOLF_FU_MOUTH_CYCLE) < Rules.GOLF_FU_MOUTH_OPEN


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	riding.clear()


func solids(course: GolfFu, _t: float, out: Array) -> void:
	var heads: Array = course.layout().get("mouth_heads", [])
	for k in heads.size():
		var h: Array = heads[k]
		out.append(GolfFuSolids.disc(h[0], Rules.GOLF_FU_MOUTH_RADIUS, INF, Vector2.ZERO, key, k))
		out.append(GolfFuSolids.disc(h[1], Rules.GOLF_FU_MOUTH_HEAD, INF, Vector2.ZERO, key, -1 - k))


## A ball about to meet an open mouth this tick (judged before it rolls, on
## its own velocity): rolling into the mouth roughly along its axis (its
## direction within GOLF_FU_MOUTH_ALIGN of it), at GOLF_FU_MOUTH_MIN m/s or
## more, its centre within the lip's half-width of the axis. Else the mouth
## is a Bumper.
func _swallows(course: GolfFu, t: float, shot: GongBall) -> int:
	if not open(t) or not GolfFuZones.grounded(shot):
		return -1
	var v := Vector2(shot.vel.x, shot.vel.z)
	var speed := v.length()
	if speed < Rules.GOLF_FU_MOUTH_MIN:
		return -1
	var at := Vector2(shot.pos.x, shot.pos.z)
	var heads: Array = course.layout().get("mouth_heads", [])
	for k in heads.size():
		var h: Array = heads[k]
		var mouth: Vector2 = h[0]
		var axis := mouth.direction_to(h[1] as Vector2)  # into the throat
		if v.dot(axis) < speed * Rules.GOLF_FU_MOUTH_ALIGN:
			continue
		var rel := at - mouth
		if absf(rel.dot(axis.orthogonal())) > Rules.GOLF_FU_MOUTH_LIP:
			continue
		var gap := -rel.dot(axis) - Rules.GOLF_FU_MOUTH_RADIUS - Rules.GONG_BALL_RADIUS
		if gap <= speed * Rules.DT and gap > -Rules.GOLF_FU_MOUTH_RADIUS:
			return k
	return -1


func ball_step(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not riding.has(id):
		if course.is_lost(id):
			return false
		var k := _swallows(course, sim.fight_time, shot)
		if k < 0:
			return false
		var mouth: Vector2 = course.layout()["mouth_heads"][k][0]
		riding[id] = [k, sim.fight_time + Rules.GOLF_FU_MOUTH_RIDE]
		shot.vel = Vector3.ZERO
		shot.pos = Vector3(mouth.x, 0.0, mouth.y)
		course.relocated(id)
		sim.events.append({"t": "golf_fu_mouths_swallow", "id": id, "k": k, "x": mouth.x, "z": mouth.y, "hides": true})
		return true
	var ride: Array = riding[id]
	var head: Array = course.layout()["mouth_heads"][int(ride[0])]
	shot.vel = Vector3.ZERO
	if sim.fight_time < float(ride[1]) - 0.0001:
		var mouth: Vector2 = head[0]
		shot.pos = Vector3(mouth.x, 0.0, mouth.y)
		return true
	var tail: Vector2 = head[2]
	var way: Vector2 = head[3]
	shot.pos = Vector3(tail.x, 0.0, tail.y)
	shot.vel = Vector3(way.x, 0.0, way.y) * Rules.GOLF_FU_MOUTH_OUT
	riding.erase(id)
	sim.events.append({"t": "golf_fu_mouths_spit", "id": id, "k": int(ride[0]), "x": tail.x, "z": tail.y, "reloc": true,
		"dx": way.x, "dz": way.y})
	return true


func ball_hidden(_course: GolfFu, id: int) -> bool:
	return riding.has(id)


func leave(id: int) -> void:
	riding.erase(id)


## The snapshot: [id, mouth, out time] per ball inside.
func to_array() -> Array:
	var out: Array = []
	for id: int in riding:
		out.append([id, int(riding[id][0]), float(riding[id][1])])
	return out


func apply_array(view: Array) -> void:
	riding.clear()
	for e: Array in view:
		riding[int(e[0])] = [int(e[1]), float(e[2])]
