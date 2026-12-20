class_name GolfFuRocketStrips
extends GolfFuGimmick
## Rocket strips (glossary: Rocket strip; docs/golf-fu-course.md): rockets
## laid across a lane. Armed, a ball rolling onto one gets
## Rules.GOLF_FU_ROCKET_BOOST m/s more along it (at most
## GOLF_FU_ROCKET_SPEED_MAX) and a fighter on it is shoved along it (a
## Shockwave's shove: GOLF_FU_ROCKET_SHOVE m/s over its weight); then it is
## spent and re-arms GOLF_FU_ROCKET_REARM s later. Hole data
## "rocket_strips": [[s from, s to, across from, across to(, boost)], ...],
## boosting from `s from` toward `s to` (GolfFuZones); `boost` is the strip's
## own m/s added to a ball (GOLF_FU_ROCKET_BOOST if left out). Its look:
## arena_views/golf_fu/rocket_strips.gd. Events: golf_fu_rocket_strips_fire
## (k, x, z, dx, dz, ball id or -1).

## Per strip, the fight time it is armed again (0: armed from the start).
var armed_at: Array[float] = []


## test_rocket_strips: the plain test hole with a strip at s 30 to 34 on the
## middle of the fairway.
static func test_holes() -> Dictionary:
	return {"test_rocket_strips": GolfFuZones.test_hole("Rocket strip (test)",
		{"rocket_strips": [[30.0, 34.0, -1.2, 1.2]]})}


func resolve(spec: Dictionary) -> void:
	var zones: Array = []
	var ways: Array = []
	var boosts: Array = []
	for entry: Array in spec.get(key, []):
		zones.append(GolfFuZones.zone(entry))
		ways.append(1.0 if float(entry[1]) >= float(entry[0]) else -1.0)
		boosts.append(float(entry[4]) if entry.size() > 4 else Rules.GOLF_FU_ROCKET_BOOST)
	spec["rocket_zones"] = zones
	spec["rocket_ways"] = ways
	spec["rocket_boosts"] = boosts


func setup(course: GolfFu, _sim: RoundSim) -> void:
	armed_at.clear()
	for z: Variant in course.layout().get("rocket_zones", []):
		armed_at.append(0.0)


## Whether strip k is armed at time t.
func armed(k: int, t: float) -> bool:
	return k < armed_at.size() and t >= armed_at[k] - 0.0001


## The strip (its index) this spot is on, and the way it boosts there.
static func strip_at(spec: Dictionary, at: Vector2) -> Array:
	var zones: Array = spec.get("rocket_zones", [])
	if zones.is_empty():
		return [-1, Vector2.ZERO]
	var pc := GolfFuPath.path_coords(spec, at)
	for k in zones.size():
		if GolfFuZones.has(zones[k] as Vector4, pc):
			return [k, (GolfFuPath.path_at(spec, pc.x)[1] as Vector2) * float(spec["rocket_ways"][k])]
	return [-1, Vector2.ZERO]


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > 0.001 or f.state == Fighter.State.DODGE or f.state == Fighter.State.KNOCKBACK:
			continue
		var on := strip_at(spec, Vector2(f.pos.x, f.pos.z))
		var k := int(on[0])
		if k < 0 or not armed(k, sim.fight_time):
			continue
		var d: Vector2 = on[1]
		var speed := Rules.GOLF_FU_ROCKET_SHOVE / f.stat("weight")
		f.drain_balance(Rules.GOLF_FU_ROCKET_DRAIN)
		f.launch(Vector3(d.x * speed, speed * Rules.GOLF_FU_ROCKET_LIFT, d.y * speed))
		_fire(sim, k, Vector2(f.pos.x, f.pos.z), d, -1)


func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	if not GolfFuZones.grounded(shot):
		return
	var at := Vector2(shot.pos.x, shot.pos.z)
	var on := strip_at(course.layout(), at)
	var k := int(on[0])
	if k < 0 or not armed(k, sim.fight_time):
		return
	var d: Vector2 = on[1]
	var v := Vector2(shot.vel.x, shot.vel.z) + d * float(course.layout()["rocket_boosts"][k])
	v = v.limit_length(Rules.GOLF_FU_ROCKET_SPEED_MAX)
	shot.vel.x = v.x
	shot.vel.z = v.y
	_fire(sim, k, at, d, id)


func _fire(sim: RoundSim, k: int, at: Vector2, d: Vector2, ball: int) -> void:
	armed_at[k] = sim.fight_time + Rules.GOLF_FU_ROCKET_REARM
	sim.events.append({"t": "golf_fu_rocket_strips_fire", "k": k, "x": at.x, "z": at.y, "dx": d.x, "dz": d.y,
		"ball": ball})


func to_array() -> Array:
	return armed_at.duplicate()


func apply_array(view: Array) -> void:
	armed_at.clear()
	for v: Variant in view:
		armed_at.append(float(v))
