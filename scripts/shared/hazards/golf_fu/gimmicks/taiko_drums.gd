class_name GolfFuTaikoDrums
extends GolfFuGimmick
## Taiko drums (docs/golf-fu-course.md, Thunder Drums and Kept from before):
## big drums set flush in the fairway, each with a fixed throw line toward a
## target spot (another Leg, as a rule). Two kinds:
## - A plain drum (Dragon Spine's war drum): a ball rolling onto its skin
##   faster than GOLF_FU_DRUM_MIN m/s pops GOLF_FU_DRUM_POP m/s up, its pace
##   turned along the throw line (tools/golf_fu_sketch.py hop_report: how far
##   it goes is its pace times the flight). Fighters on it bounce
##   GOLF_FU_DRUM_BOUNCE m/s straight up, once each time they step on.
## - A throw drum (Thunder Drums'): anything that comes onto its skin is
##   thrown along its line in a fixed GOLF_FU_DRUM_THROW_TIME s arc, whatever
##   its pace: a ball rolling on (faster than GOLF_FU_DRUM_THROW_MIN m/s) and
##   a fighter stepping or landing on. No timing, no shot strength. The risk
##   is the landing: the throw reaches the target only for a square hit. How
##   far off the drum's middle the ball or fighter was heading (its line's
##   nearest pass of the middle, 0 to the radius) shortens the throw by up to
##   GOLF_FU_DRUM_GLANCE of it: a glancing hit drops short, into the gap (a
##   Dunk for a ball, a Ring-out for a fighter). A ball lands dead on
##   (GOLF_FU_DRUM_LAND_ROLL m/s along the line). A thrown fighter is a
##   sanctioned flight (GolfFu.sanction_flight: no skip Ring-out); struck in
##   the air it falls where physics takes it (into the gap: a Ring-out). Walls
##   still hold a thrown fighter: a throw drum's line must cross no Hedge (or
##   pass a gap left in it).
## Flying, a ball crosses rails and the void (rail_hit) until it lands; short
## over the void, it is Dunked.
## Hole data "taiko_drums": [[s, across, radius, to s, to across, throws
## (false: a plain drum)], ...].
## State: the balls flying from a drum, which drum each fighter stands on (it
## acts only on stepping on), and the fighters a throw carries.
## Look: arena_views/golf_fu/taiko_drums.gd.

## Fighter id -> the line (unit) a ball flying from a drum lands rolling
## along (Vector2.ZERO: a plain pop, rolling on as it lands).
var flying: Dictionary = {}
## Fighter id -> index of the drum it stands on (it bounced or was thrown
## stepping on).
var on_skin: Dictionary = {}
## Fighter id -> its throw's flat velocity (Vector2), while a throw drum's
## throw carries it: it lands still on the target (else it would slide on).
## Struck in the air (its velocity changed), it is no longer the throw's.
var thrown: Dictionary = {}
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}


## test_taiko_drums: a U whose return Leg stands 1.2 m higher, 20 m across the
## gap; plain drum A on the first Leg pops balls over to it, throw drum B
## further on throws balls and fighters.
static func test_holes() -> Dictionary:
	return {"test_taiko_drums": {"title": "Taiko drums (test)",
		"path": [Vector2(-40, 0), Vector2(20, 0), Vector2(20, -20), Vector2(-40, -20)],
		"width": 4.5, "bend": 8.0, "heights": [0.0, 0.0, 1.2, 1.2],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(132, 0)},
		"taiko_drums": [[22.0, -2.4, 1.2, 111.0, 0.0, false], [40.0, -2.4, 1.2, 93.0, 0.0, true]]}}


## The resolved drums: {at, radius, to, line (unit), throws}
## (spec["taiko_drums_at"]).
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("taiko_drums", []):
		var at := GolfFuPath.path_point(spec, float(entry[0]), float(entry[1]))
		var to := GolfFuPath.path_point(spec, float(entry[3]), float(entry[4]))
		out.append({"at": at, "radius": float(entry[2]), "to": to, "line": at.direction_to(to),
			"throws": bool(entry[5]) if entry.size() > 5 else false})
	spec["taiko_drums_at"] = out
	if not out.is_empty():
		spec["void_edges"] = true  # a ball thrown short falls into the void


static func drums(spec: Dictionary) -> Array:
	return spec.get("taiko_drums_at", [])


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	flying.clear()
	on_skin.clear()
	thrown.clear()
	animals.clear()


## How glancing a hit on drum d is, 0 (square, at its middle) to 1 (its
## rim): how near the line from `at` along `heading` passes its middle, over
## its radius. No heading (standing still): how far off the middle it is.
static func glance(d: Dictionary, at: Vector2, heading: Vector2) -> float:
	var c: Vector2 = d["at"]
	var r := float(d["radius"])
	if heading.length() < Rules.GOLF_FU_DRUM_STILL:
		return clampf(at.distance_to(c) / r, 0.0, 1.0)
	return clampf(absf(heading.normalized().cross(c - at)) / r, 0.0, 1.0)


## Where a throw from `from` by drum d lands for a hit this glancing: the
## drum's full throw (its middle to its target) shortened by up to
## GOLF_FU_DRUM_GLANCE, from where the thing came on.
static func landing(d: Dictionary, from: Vector2, glancing: float) -> Vector2:
	var full := (d["to"] as Vector2) - (d["at"] as Vector2)
	return from + full * (1.0 - Rules.GOLF_FU_DRUM_GLANCE * glancing)


## The drum (index) whose skin this spot is on, or -1.
static func drum_at(spec: Dictionary, at: Vector2) -> int:
	var list := drums(spec)
	for i in list.size():
		var d: Dictionary = list[i]
		if at.distance_to(d["at"] as Vector2) <= float(d["radius"]):
			return i
	return -1


## The launch that carries a fighter from `from` onto `to` in the fixed
## throw time, on the simulation's flat floor.
static func throw_velocity(from: Vector2, to: Vector2) -> Vector3:
	var time := Rules.GOLF_FU_DRUM_THROW_TIME
	var flat := (to - from) / time
	return Vector3(flat.x, Rules.GRAVITY * time * 0.5, flat.y)


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var list := drums(spec)
	if list.is_empty():
		return
	GolfFuStrike.note_animals(sim, animals)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var at := Vector2(f.pos.x, f.pos.z)
		if thrown.has(id):
			var flat := Vector2(f.vel.x, f.vel.z)
			if not f.is_in() or flat.distance_to(thrown[id] as Vector2) > Rules.GOLF_FU_DRUM_STRUCK:
				thrown.erase(id)  # struck in the air (or out): physics has it now, and
				course.unsanction_flight(id)  # it is on its own (a Ring-out counts again)
			elif f.pos.y <= 0.001 and f.vel.y <= 0.0:
				thrown.erase(id)
				f.vel = Vector3.ZERO  # down where it was thrown: it lands, it does not slide
				on_skin.erase(id)
				continue
			else:
				continue
		var i := drum_at(spec, at) if f.is_in() else -1
		if i < 0:
			on_skin.erase(id)
			continue
		if f.pos.y > 0.001 or on_skin.get(id, -1) == i:
			continue  # in the air over a skin, or on it already: no new throw until it leaves
		var d: Dictionary = list[i]
		if bool(d["throws"]):
			var walking := f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING
			var heading := (f.walk_vel if walking else Vector2.ZERO) + Vector2(f.vel.x, f.vel.z)
			var g := glance(d, at, heading)
			var to := landing(d, at, g)
			var v := throw_velocity(at, to)
			if f.launch(v):  # (refused, e.g. just back with respawn protection: tried again next tick)
				on_skin[id] = i
				course.sanction_flight(id)
				thrown[id] = Vector2(v.x, v.z)
				sim.events.append({"t": "golf_fu_taiko_drums_throw", "i": i, "id": id, "x": at.x, "z": at.y,
					"glance": g})
			continue
		on_skin[id] = i
		if f.state != Fighter.State.KNOCKBACK and f.launch(Vector3(0.0, Rules.GOLF_FU_DRUM_BOUNCE, 0.0)):
			sim.events.append({"t": "golf_fu_taiko_drums_bounce", "i": i, "id": id, "x": at.x, "z": at.y})


func leave(id: int) -> void:
	flying.erase(id)
	on_skin.erase(id)
	thrown.erase(id)
	animals.erase(id)


## After a ball rolled: one rolling onto a plain drum's skin fast enough
## pops along the throw line; onto a throw drum's, it is thrown (a fixed arc,
## shortened by a glancing hit); a flying one that has come down is landed.
func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	var spec := course.layout()
	if flying.has(id):
		if shot.pos.y <= 0.001 and shot.vel.y == 0.0:
			var line: Vector2 = flying[id]
			if line != Vector2.ZERO:
				shot.vel.x = line.x * Rules.GOLF_FU_DRUM_LAND_ROLL
				shot.vel.z = line.y * Rules.GOLF_FU_DRUM_LAND_ROLL
			flying.erase(id)
		else:
			return
	var at := Vector2(shot.pos.x, shot.pos.z)
	var i := drum_at(spec, at)
	if i < 0 or shot.pos.y > 0.05:
		return
	var flat := Vector2(shot.vel.x, shot.vel.z)
	var speed := flat.length()
	var d: Dictionary = drums(spec)[i]
	var line: Vector2 = d["line"]
	if bool(d["throws"]):
		if speed <= Rules.GOLF_FU_DRUM_THROW_MIN:
			return
		var g := glance(d, at, flat)
		var to := landing(d, at, g)
		var time := Rules.GOLF_FU_DRUM_THROW_TIME
		var rise := course.floor_height(to) - course.floor_height(at)
		var v := (to - at) / time
		shot.vel = Vector3(v.x, rise / time + Rules.GRAVITY * time * 0.5, v.y)
		flying[id] = line
		sim.events.append({"t": "golf_fu_taiko_drums_pop", "i": i, "id": id, "x": at.x, "z": at.y, "speed": v.length(),
			"glance": g})
		return
	if speed <= Rules.GOLF_FU_DRUM_MIN:
		return
	var pace := minf(speed, Rules.GOLF_FU_BALL_CAP)
	shot.vel = Vector3(line.x * pace, Rules.GOLF_FU_DRUM_POP, line.y * pace)
	flying[id] = Vector2.ZERO  # a plain pop rolls on as it lands
	sim.events.append({"t": "golf_fu_taiko_drums_pop", "i": i, "id": id, "x": at.x, "z": at.y, "speed": pace})


## A ball flying from a drum goes over rails.
func rail_hit(_course: GolfFu, _sim: RoundSim, id: int, _shot: GongBall, _out: Vector2) -> bool:
	return not flying.has(id)


# --- Bots ---------------------------------------------------------------------

## Walking (where bot `id` at `at` goes instead of `to`): round a drum's
## skin, unless it is a throw drum whose target lies much nearer where the
## bot is going: then straight at its middle (a square hit, thrown true).
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var spec := course.layout()
	var list := drums(spec)
	if list.is_empty() or not animals.has(id) or at.distance_to(to) < 0.05:
		return to
	var here := drum_at(spec, at)
	var radius := GolfFuStrike.stat(animals[id], "radius")
	for i in list.size():
		var d: Dictionary = list[i]
		var c: Vector2 = d["at"]
		var r := float(d["radius"])
		if bool(d["throws"]) and _worth_riding(course, d, at, to):
			return c
		if here == i:
			if to.distance_to(c) <= r:
				return to  # its ball is on the skin: it must stand there
			var off := c.direction_to(at) if not at.is_equal_approx(c) else at.direction_to(to)
			return c + off * (r + radius + 0.3)
		if to.distance_to(c) <= r + radius:
			continue
		# Passing it: round the skin, on the side the way already leans. Only
		# on a straight way there: toward a spot on another Leg the bot walks
		# along the path, not at it.
		if absf(course.progress_at(to) - course.progress_at(at)) > at.distance_to(to) + Rules.GOLF_FU_DRUM_BOT_OTHER_LEG:
			continue
		var dir := at.direction_to(to)
		var near := Geometry2D.get_closest_point_to_segment(c, at, at + dir * minf(at.distance_to(to), 4.0))
		var keep := r + radius + 0.3
		if near.distance_to(c) < keep and at.distance_to(c) > keep:
			var rel := c - at
			var turn := asin(clampf(keep / rel.length(), 0.0, 1.0))
			var side := 1.0 if dir.cross(rel) <= 0.0 else -1.0
			return at + rel.normalized().rotated(side * turn) * Rules.GOLF_FU_BOT_STRIKER_STEP
	return to


## Whether riding throw drum d gets the bot much nearer `to` along the
## hole, from near the drum.
func _worth_riding(course: GolfFu, d: Dictionary, at: Vector2, to: Vector2) -> bool:
	var goal := course.progress_at(to)
	var lands := course.progress_at(d["to"] as Vector2)
	var here := course.progress_at(at)
	if absf(goal - lands) + 5.0 >= absf(goal - here):
		return false
	if at.distance_to(d["at"] as Vector2) > float(d["radius"]) + 6.0:
		return false
	return true


# --- The snapshot ---------------------------------------------------------------

func to_array() -> Array:
	return []


func apply_array(_view: Array) -> void:
	pass
