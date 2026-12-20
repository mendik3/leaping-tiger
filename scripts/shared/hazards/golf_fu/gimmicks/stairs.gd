class_name GolfFuStairs
extends GolfFuGimmick
## Bell Temple's carry stair and the monks' chute beside it
## (docs/golf-fu-course.md, Carry the ball; hole 5). Pure functions of where a
## ball is: no state.
## - A "steps" zone: its step edges stop a rolling ball, so it can't be putted
##   up the stair. A grounded ball moving uphill there loses all of its uphill
##   speed (it keeps any across); where the stair is steep it tumbles back
##   down (Rules.GOLF_FU_STAIRS_TUMBLE). Carry it up instead (the carry
##   family's zone should cover the stair and the flat just below it, so a
##   ball stopped or tumbled there can always be picked up).
## - A "chute" zone (the monks' chute): polished stone, balls only. Fighters
##   can't step in at its foot (hold) and slide back down off it if knocked
##   on (fighter_drift). A ball rolls there at GOLF_FU_STAIRS_CHUTE_DRAG of
##   the felt's drag, and only a ball whose last stroke was a full Swing
##   (GOLF_FU_STAIRS_CHUTE_FULL of a charge, by its launch speed for that
##   fighter's animal) climbs it: anything softer slips back
##   (GOLF_FU_STAIRS_CHUTE_SLIP). Its stone lips scrub the uphill pace off a
##   ball off its true line (GOLF_FU_STAIRS_CHUTE_LANE either side of the
##   lane's middle), the same narrow line for every animal. A miss rolls all
##   the way back past the stair's foot.
## Hole data "stairs": [[s from, s to, across from, across to, "steps" or
## "chute"], ...] (GolfFuZones). Resolved: spec["stair_zones"], [Vector4,
## kind] each. Its look: arena_views/golf_fu/stairs.gd. Events:
## golf_fu_stairs_stop (x, z, speed): a ball stopped at a step edge.


## Fighter id -> whether its ball's last stroke was a full Swing (struck).
var full: Dictionary = {}


## test_stairs: a straight hole climbing 3.2 m from s 30 to 51, its left part
## steps, its right part a chute, a divider between them; tee at s 4, cup on
## the top.
static func test_holes() -> Dictionary:
	return {"test_stairs": {"title": "Stairs and chute (test)",
		"path": [Vector2(-40, 0), Vector2(-10, 0), Vector2(11, 0), Vector2(50, 0)],
		"width": 4.5, "bend": 6.0, "heights": [0.0, 0.0, 3.2, 3.2],
		"carry": [[24.0, 51.0, -4.5, 4.5]],
		"stairs": [[30.5, 51.0, -4.5, 1.6, "steps"], [30.5, 51.0, 2.2, 4.5, "chute"]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(80, 0),
			"segments": [[Vector2(31.0, 1.9), Vector2(51.0, 1.9), 0.3, "balustrade"]]}}}


func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		out.append([GolfFuZones.zone(entry), String(entry[4]) if entry.size() > 4 else "steps"])
	spec["stair_zones"] = out


## The kind of stair zone at this spot ("steps", "chute"), or "".
static func kind_at(spec: Dictionary, at: Vector2) -> String:
	var zones: Array = spec.get("stair_zones", [])
	if zones.is_empty():
		return ""
	var pc := GolfFuPath.path_coords(spec, at)
	for z: Array in zones:
		if GolfFuZones.has(z[0] as Vector4, pc):
			return String(z[1])
	return ""


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	full.clear()


func leave(id: int) -> void:
	full.erase(id)


func struck(_course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	if not sim.fighters.has(id):
		return
	var animal := (sim.fighters[id] as Fighter).animal
	var speed := Vector2(shot.vel.x, shot.vel.z).length()
	full[id] = speed >= GolfFuStrike.shot_speed(animal, Rules.GOLF_FU_STAIRS_CHUTE_FULL) - Rules.GOLF_FU_STAIRS_CHUTE_FULL_SLACK


## The chute zones in path coordinates.
static func chutes(spec: Dictionary) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for z: Array in spec.get("stair_zones", []):
		if String(z[1]) == "chute":
			out.append(z[0] as Vector4)
	return out


## Fighters never step onto the chute at its foot: one at its mouth (up to
## GOLF_FU_STAIRS_CHUTE_MOUTH m in) is held just below it.
func hold(course: GolfFu, at: Vector2, _y: float, radius: float) -> Vector2:
	var spec := course.layout()
	var zones := chutes(spec)
	if zones.is_empty():
		return at
	var pc := GolfFuPath.path_coords(spec, at)
	for z: Vector4 in zones:
		if pc.y >= z.z and pc.y <= z.w and pc.x > z.x - radius and pc.x < z.x + Rules.GOLF_FU_STAIRS_CHUTE_MOUTH:
			return GolfFuPath.path_point(spec, z.x - radius, pc.y)
	return at


## A fighter on the chute (knocked on, or come down from the top) slides
## down it at GOLF_FU_STAIRS_CHUTE_SLIDE m/s: faster than anyone runs.
func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	if pos.y > 0.001:
		return Vector2.ZERO
	var at := Vector2(pos.x, pos.z)
	if kind_at(course.layout(), at) != "chute":
		return Vector2.ZERO
	var grad := course.floor_slope(at)
	if grad.length() < 0.001:
		return Vector2.ZERO
	return -grad.normalized() * Rules.GOLF_FU_STAIRS_CHUTE_SLIDE


func after_roll(course: GolfFu, sim: RoundSim, _id: int, shot: GongBall) -> void:
	if not GolfFuZones.grounded(shot):
		return
	var at := Vector2(shot.pos.x, shot.pos.z)
	var kind := kind_at(course.layout(), at)
	if kind == "chute":
		_chute(course, at, shot, bool(full.get(_id, false)))
		return
	if kind != "steps":
		return
	var grad := course.floor_slope(at)
	if grad.length() < 0.001:
		return
	var up := grad.normalized()
	var v := Vector2(shot.vel.x, shot.vel.z)
	var climbing := v.dot(up)
	if climbing > 0.0:
		v -= up * climbing
		if climbing >= Rules.GOLF_FU_STAIRS_STOP_EVENT:
			sim.events.append({"t": "golf_fu_stairs_stop", "x": at.x, "z": at.y, "speed": climbing})
	if grad.length() >= Rules.GOLF_FU_STAIRS_TUMBLE_GRADE and -v.dot(up) < Rules.GOLF_FU_STAIRS_TUMBLE_MAX:
		v -= up * Rules.GOLF_FU_STAIRS_TUMBLE * Rules.DT
	shot.vel.x = v.x
	shot.vel.z = v.y


func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	return Rules.GOLF_FU_STAIRS_CHUTE_DRAG if kind_at(course.layout(), at) == "chute" else 1.0


## The chute: polished stone pulls a ball back down (GOLF_FU_STAIRS_CHUTE_PULL
## m/s^2 more, so nothing rests on it; GOLF_FU_STAIRS_CHUTE_SLIP more for a
## ball not from a full Swing), and a ball off the true line scrubs the stone
## lips (GOLF_FU_STAIRS_CHUTE_SCRUB m/s^2 off its uphill speed).
func _chute(course: GolfFu, at: Vector2, shot: GongBall, was_full: bool) -> void:
	var spec := course.layout()
	var grad := course.floor_slope(at)
	var v := Vector2(shot.vel.x, shot.vel.z)
	if grad.length() < 0.001:
		return
	var up := grad.normalized()
	var pull := Rules.GOLF_FU_STAIRS_CHUTE_PULL + (0.0 if was_full else Rules.GOLF_FU_STAIRS_CHUTE_SLIP)
	if -v.dot(up) < Rules.GOLF_FU_STAIRS_TUMBLE_MAX:
		v -= up * pull * Rules.DT
	var pc := GolfFuPath.path_coords(spec, at)
	for z: Vector4 in chutes(spec):
		if not GolfFuZones.has(z, pc):
			continue
		var middle := (z.z + z.w) * 0.5 + Rules.GOLF_FU_STAIRS_CHUTE_LINE
		if absf(pc.y - middle) > Rules.GOLF_FU_STAIRS_CHUTE_LANE:
			var climbing := v.dot(up)  # (only the way up: a ball rolling back down is let go)
			if climbing > 0.0:
				v -= up * minf(climbing, Rules.GOLF_FU_STAIRS_CHUTE_SCRUB * Rules.DT)
		break
	shot.vel.x = v.x
	shot.vel.z = v.y
