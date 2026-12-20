class_name GolfFuTaikoDrums
extends GolfFuGimmick
## Taiko drums (docs/golf-fu-course.md, Thunder Drums and Kept from before):
## big drums set flush in the fairway, each with a fixed throw line toward a
## target spot (another Leg, as a rule).
## - Balls: a ball rolling onto a skin faster than GOLF_FU_DRUM_MIN m/s pops
##   GOLF_FU_DRUM_POP m/s up, its pace turned along the throw line
##   (tools/golf_fu_sketch.py hop_report: how far it goes is its pace times
##   the flight). Flying, it crosses rails and the void (rail_hit) until it
##   lands; short over the void, it is Dunked.
## - Fighters on a plain drum bounce GOLF_FU_DRUM_BOUNCE m/s straight up, once
##   each time they step on (never trapped bouncing).
## - A beat drum BOOMs every GOLF_FU_DRUM_BEAT s (a pure function of the tick;
##   the drummer's sticks rise GOLF_FU_DRUM_TELEGRAPH s before, only seen) and
##   throws every fighter on its skin onto its target in a fixed
##   GOLF_FU_DRUM_THROW_TIME s arc: a sanctioned flight (GolfFu.sanction_flight),
##   so it is no skip Ring-out. Struck in the air it falls where physics takes
##   it (into the gap: a Ring-out). The arc is a plain launch: fighters fly
##   without drag over the simulation's flat floor.
##   (Walls still hold a thrown fighter: a beat drum's line must not cross a
##   Hedge.)
## - A drum with a taut window (s, the entry's 7th value) throws balls only
##   on the beat: within half that window of a BOOM. Off it the skin is
##   slack and a ball rolls straight over. Its drummer shows the BOOM coming.
## Hole data "taiko_drums": [[s, across, radius, to s, to across, beat,
## taut window (optional, 0: always taut)], ...].
## State: the balls flying from a drum, and which plain drum each fighter
## stands on (so it bounces only on stepping on).
## Look: arena_views/golf_fu/taiko_drums.gd.

## Fighter or ball id -> true: a ball flying from a drum (by its fighter id).
var flying: Dictionary = {}
## Fighter id -> index of the plain drum it stands on (it bounced stepping on).
var on_skin: Dictionary = {}
## Fighter id -> its throw's flat velocity (Vector2), while a beat drum's
## throw carries it: it lands still on the target (else it would slide on).
## Struck in the air (its velocity changed), it is no longer the throw's.
var thrown: Dictionary = {}
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}


## test_taiko_drums: a U whose return Leg stands 1.2 m higher, 20 m across the
## gap; plain drum A on the first Leg throws balls over to it, beat drum B
## further on throws balls and fighters.
static func test_holes() -> Dictionary:
	return {"test_taiko_drums": {"title": "Taiko drums (test)",
		"path": [Vector2(-40, 0), Vector2(20, 0), Vector2(20, -20), Vector2(-40, -20)],
		"width": 4.5, "bend": 8.0, "heights": [0.0, 0.0, 1.2, 1.2],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(132, 0)},
		"taiko_drums": [[22.0, -2.4, 1.2, 111.0, 0.0, false], [40.0, -2.4, 1.2, 93.0, 0.0, true]]}}


## The resolved drums: {at, radius, to, line (unit), beat, taut}
## (spec["taiko_drums_at"]).
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("taiko_drums", []):
		var at := GolfFuPath.path_point(spec, float(entry[0]), float(entry[1]))
		var to := GolfFuPath.path_point(spec, float(entry[3]), float(entry[4]))
		out.append({"at": at, "radius": float(entry[2]), "to": to, "line": at.direction_to(to),
			"beat": bool(entry[5]) if entry.size() > 5 else false,
			"taut": float(entry[6]) if entry.size() > 6 else 0.0})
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


## Whether tick `tick` (fight_time / DT, rounded) is a BOOM of the beat drums.
static func is_beat(tick: int) -> bool:
	var every := roundi(Rules.GOLF_FU_DRUM_BEAT / Rules.DT)
	return tick > 0 and tick % every == 0


## Seconds from time t to the next BOOM (0 at one).
static func to_beat(t: float) -> float:
	var tick := roundi(t / Rules.DT)
	var every := roundi(Rules.GOLF_FU_DRUM_BEAT / Rules.DT)
	return float((every - tick % every) % every) * Rules.DT


## Whether drum d's skin throws a ball at time t: always, unless it has a
## taut window; then only within half of it of a BOOM.
static func taut(d: Dictionary, t: float) -> bool:
	var window := float(d.get("taut", 0.0))
	if window <= 0.0:
		return true
	var next := to_beat(t)
	return minf(next, Rules.GOLF_FU_DRUM_BEAT - next) <= window * 0.5 + 0.0001


## The drum (index) whose skin this spot is on, or -1.
static func drum_at(spec: Dictionary, at: Vector2) -> int:
	var list := drums(spec)
	for i in list.size():
		var d: Dictionary = list[i]
		if at.distance_to(d["at"] as Vector2) <= float(d["radius"]):
			return i
	return -1


## The launch that carries a fighter from `from` onto drum d's target in the
## fixed throw time, on the simulation's flat floor.
static func throw_velocity(d: Dictionary, from: Vector2) -> Vector3:
	var time := Rules.GOLF_FU_DRUM_THROW_TIME
	var flat := ((d["to"] as Vector2) - from) / time
	return Vector3(flat.x, Rules.GRAVITY * time * 0.5, flat.y)


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var list := drums(spec)
	if list.is_empty():
		return
	GolfFuStrike.note_animals(sim, animals)
	var boom := is_beat(roundi(sim.fight_time / Rules.DT))
	if boom:
		for i in list.size():
			if bool((list[i] as Dictionary)["beat"]):
				sim.events.append({"t": "golf_fu_taiko_drums_boom", "i": i})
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
				f.vel = Vector3.ZERO  # down on the target: it lands, it does not slide
				continue
			else:
				continue
		var i := drum_at(spec, at) if f.is_in() else -1
		if i < 0:
			on_skin.erase(id)
			continue
		if f.pos.y > 0.001:
			continue  # in the air over a skin (a bounce): no new bounce until it leaves
		var d: Dictionary = list[i]
		if bool(d["beat"]):
			on_skin.erase(id)
			var v := throw_velocity(d, at)
			if boom and f.state != Fighter.State.KNOCKBACK and f.launch(v):
				course.sanction_flight(id)
				thrown[id] = Vector2(v.x, v.z)
				sim.events.append({"t": "golf_fu_taiko_drums_throw", "i": i, "id": id, "x": at.x, "z": at.y})
			continue
		if on_skin.get(id, -1) == i:
			continue
		on_skin[id] = i
		if f.state != Fighter.State.KNOCKBACK and f.launch(Vector3(0.0, Rules.GOLF_FU_DRUM_BOUNCE, 0.0)):
			sim.events.append({"t": "golf_fu_taiko_drums_bounce", "i": i, "id": id, "x": at.x, "z": at.y})


func leave(id: int) -> void:
	flying.erase(id)
	on_skin.erase(id)
	thrown.erase(id)
	animals.erase(id)


## After a ball rolled: one rolling onto a skin fast enough pops along the
## throw line; a flying one that has come down is landed.
func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	var spec := course.layout()
	if flying.has(id):
		if shot.pos.y <= 0.001 and shot.vel.y == 0.0:
			flying.erase(id)
		else:
			return
	var at := Vector2(shot.pos.x, shot.pos.z)
	var i := drum_at(spec, at)
	if i < 0 or shot.pos.y > 0.05:
		return
	var flat := Vector2(shot.vel.x, shot.vel.z)
	var speed := flat.length()
	if speed <= Rules.GOLF_FU_DRUM_MIN:
		return
	var d: Dictionary = drums(spec)[i]
	if not taut(d, sim.fight_time):
		return  # slack between beats: it rolls over
	var line: Vector2 = d["line"]
	var pace := minf(speed, Rules.GOLF_FU_BALL_CAP)
	shot.vel = Vector3(line.x * pace, Rules.GOLF_FU_DRUM_POP, line.y * pace)
	flying[id] = true
	sim.events.append({"t": "golf_fu_taiko_drums_pop", "i": i, "id": id, "x": at.x, "z": at.y, "speed": pace})


## A ball flying from a drum goes over rails.
func rail_hit(_course: GolfFu, _sim: RoundSim, id: int, _shot: GongBall, _out: Vector2) -> bool:
	return not flying.has(id)


# --- Bots ---------------------------------------------------------------------

## Walking (where bot `id` at `at` goes instead of `to`): round a drum's
## skin, unless it is a beat drum whose target lies nearer where the bot is
## going and the BOOM is due within GOLF_FU_DRUM_BOT_LEAD s: then onto it, to
## ride (and stay on it for the BOOM). On a beat drum not riding it, off it.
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
		if bool(d["beat"]) and _worth_riding(course, d, at, to):
			if here == i:
				return at  # on it: wait for the BOOM
			if to_beat(course.clock) <= Rules.GOLF_FU_DRUM_BOT_LEAD:
				return c
			continue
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


## Whether riding beat drum d gets the bot nearer `to` along the hole, with
## no rival within reach of the skin.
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
