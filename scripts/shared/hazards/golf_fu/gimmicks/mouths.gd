class_name GolfFuMouths
extends GolfFuGimmick
## The dragon mouth (glossary: Dragon mouth; docs/golf-fu-course.md): a stone
## dragon's head facing down the hole toward the tee. Its jaws are open
## Rules.GOLF_FU_MOUTH_OPEN s of every GOLF_FU_MOUTH_CYCLE s (a pure function
## of the fight time); open, a ball meeting its mouth at GOLF_FU_MOUTH_MIN to
## GOLF_FU_MOUTH_MAX m/s is swallowed, hidden GOLF_FU_MOUTH_RIDE s (it cannot
## be struck), and comes out of the tail at GOLF_FU_MOUTH_OUT m/s along the
## path. Too slow, too fast or shut, the mouth is a Bumper; the head behind
## it is one always. Balls only. The stroke spot stays its own fighter's.
## Hole data "mouths": [[s, across, exit s, exit across], ...]. Its look:
## arena_views/golf_fu/mouths.gd. Events: golf_fu_mouths_swallow (id, k, x,
## z), golf_fu_mouths_spit (id, k, x, z, dx, dz, reloc: true).

## Fighter id -> [mouth index, fight time it comes out]: riding inside.
var riding: Dictionary = {}


## test_mouths: the plain test hole with a mouth at s 30 and its tail at s 60.
static func test_holes() -> Dictionary:
	return {"test_mouths": GolfFuZones.test_hole("Dragon mouth (test)", {"mouths": [[30.0, -1.5, 60.0, 1.0]]})}


## Resolved "mouth_heads": [mouth (x, z), head (x, z), tail (x, z), out
## (unit)] each.
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		var mouth := GolfFuPath.path_point(spec, float(entry[0]), float(entry[1]))
		var d: Vector2 = GolfFuPath.path_at(spec, float(entry[0]))[1]
		var tail := GolfFuPath.path_point(spec, float(entry[2]), float(entry[3]))
		out.append([mouth, mouth + d * Rules.GOLF_FU_MOUTH_BACK, tail, GolfFuPath.path_at(spec, float(entry[2]))[1]])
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


func ball_bumped(course: GolfFu, sim: RoundSim, id: int, shot: GongBall, solid: Array, speed: float) -> void:
	var k := int(solid[GolfFuSolids.TAG])
	if k < 0 or riding.has(id) or not open(sim.fight_time) \
			or speed < Rules.GOLF_FU_MOUTH_MIN or speed > Rules.GOLF_FU_MOUTH_MAX:
		return
	riding[id] = [k, sim.fight_time + Rules.GOLF_FU_MOUTH_RIDE]
	shot.vel = Vector3.ZERO
	course.relocated(id)
	var at: Vector2 = solid[GolfFuSolids.A]
	sim.events.append({"t": "golf_fu_mouths_swallow", "id": id, "k": k, "x": at.x, "z": at.y})


func ball_step(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not riding.has(id):
		return false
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
