class_name GolfFuWaterWheels
extends GolfFuGimmick
## Bamboo water wheels (docs/golf-fu-course.md, Waterfall Run): a wheel turns
## over a gate across part of the path, and one of its paddles is down in the
## gate GOLF_FU_WHEEL_DOWN s of every GOLF_FU_WHEEL_CYCLE s, a pure function
## of the clock (offset by the wheel's phase). While down, the paddle is a
## solid strip across the gate: it bats balls on its way (or back, by the
## wheel's turn) and strikes fighters in it (GolfFuStrike: a Hazard strike;
## a Dodge passes). Beside a gate narrower than the fairway, the dry lane is
## never struck.
## Hole data "water_wheels": [[s, across from, across to, way, phase(, bat)],
## ...]: the gate from `across from` to `across to` at s (the full width
## leaves no dry lane: only timing gets through), way +1 bats balls on
## (toward the cup), -1 back. Without `bat` a batted ball goes at least
## GOLF_FU_WHEEL_BAT m/s or its own pace; with it, at exactly `bat` m/s
## (GOLF_FU_WHEEL_GATE_BAT: a gate wheel that just turns a mistimed ball back
## a few metres, so it never rolls back into a stream or bounces between two
## wheels for a free second try). Look: arena_views/golf_fu/water_wheels.gd.
## State: each wheel's last strike on each fighter, and which window last
## batted each ball (for the slap event).

## The drawn wheel's paddles: one comes down each cycle (GolfFuProps.WHEEL_PADDLES).
const PADDLES := 4

var last_hit: Array[Dictionary] = []
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}
## "<wheel>:<ball owner id>" -> the paddle window (its number) that last batted it.
var slapped: Dictionary = {}


## test_water_wheels: a straight hole, a wheel batting back across the right
## half (the dry lane on the left), then one batting on across the left half.
static func test_holes() -> Dictionary:
	return {"test_water_wheels": {"title": "Water wheels (test)",
		"path": [Vector2(-50, 0), Vector2(50, 0)], "width": 5.0, "bend": 8.0, "heights": [0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(94, 0)},
		"water_wheels": [[40.0, 0.6, 4.4, -1, 0.0], [70.0, -4.4, -0.6, 1, 0.5]]}}


## The resolved wheels: {s, a, b (the gate's ends), mid, head (the way it
## bats, unit), gate (m), phase, bat (m/s, 0 for at least
## GOLF_FU_WHEEL_BAT or the ball's own pace)} each (spec["water_wheels_at"]).
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("water_wheels", []):
		var s := float(entry[0])
		var a := GolfFuPath.path_point(spec, s, float(entry[1]))
		var b := GolfFuPath.path_point(spec, s, float(entry[2]))
		var heading: Vector2 = GolfFuPath.path_at(spec, s)[1]
		out.append({"s": s, "a": a, "b": b, "mid": a.lerp(b, 0.5), "head": heading * signf(float(entry[3])),
			"gate": a.distance_to(b), "phase": float(entry[4]), "across": (float(entry[1]) + float(entry[2])) * 0.5,
			"bat": float(entry[5]) if entry.size() > 5 else 0.0})
	spec["water_wheels_at"] = out


static func wheels(spec: Dictionary) -> Array:
	return spec.get("water_wheels_at", [])


func setup(course: GolfFu, _sim: RoundSim) -> void:
	last_hit.clear()
	slapped.clear()
	animals.clear()
	for w: Dictionary in wheels(course.layout()):
		last_hit.append({})


## Whether wheel w has a paddle down in its gate at time t.
static func is_down(w: Dictionary, t: float) -> bool:
	return fposmod(t - float(w["phase"]), Rules.GOLF_FU_WHEEL_CYCLE) < Rules.GOLF_FU_WHEEL_DOWN


## Which paddle window time t is in (its number since the wheel's phase).
static func window(w: Dictionary, t: float) -> int:
	return floori((t - float(w["phase"])) / Rules.GOLF_FU_WHEEL_CYCLE)


## The paddle's own speed (m/s) for wheel w: its fixed `bat`, else GOLF_FU_WHEEL_BAT.
static func bat_speed(w: Dictionary) -> float:
	return float(w["bat"]) if float(w["bat"]) > 0.0 else Rules.GOLF_FU_WHEEL_BAT


## How far a spot is from wheel w's paddle strip (its middle line across the gate).
static func strip_distance(w: Dictionary, at: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(at, w["a"], w["b"]).distance_to(at)


## The wheel's turn as drawn (radians about its axle): a paddle straight
## down in the middle of each down window, a quarter turn per cycle.
static func turn(w: Dictionary, t: float) -> float:
	return (t - float(w["phase"]) - Rules.GOLF_FU_WHEEL_DOWN * 0.5) / Rules.GOLF_FU_WHEEL_CYCLE * TAU / PADDLES


func solids(course: GolfFu, t: float, out: Array) -> void:
	var list := wheels(course.layout())
	for i in list.size():
		var w: Dictionary = list[i]
		if is_down(w, t):
			out.append(GolfFuSolids.segment(w["a"], w["b"], Rules.GOLF_FU_WHEEL_HALF, Rules.GOLF_FU_WHEEL_TOP,
				(w["head"] as Vector2) * bat_speed(w), key, i))


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var t := sim.fight_time
	var list := wheels(course.layout())
	GolfFuStrike.note_animals(sim, animals)
	var owners: Array = course.balls.keys()
	owners.sort()
	for i in list.size():
		var w: Dictionary = list[i]
		if not is_down(w, t):
			continue
		var head: Vector2 = w["head"]
		# A ball under the paddle as it comes down is batted along with it.
		for id: int in owners:
			var shot: GongBall = course.balls[id]
			if course.is_lost(id) or shot.pos.y > Rules.GOLF_FU_WHEEL_BALL_TOP:
				continue
			var at := Vector2(shot.pos.x, shot.pos.z)
			if strip_distance(w, at) < Rules.GOLF_FU_WHEEL_HALF + Rules.GONG_BALL_RADIUS:
				_bat(sim, i, w, id, shot)
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.pos.y > Rules.GOLF_FU_WHEEL_TOP:
				continue
			var at := Vector2(f.pos.x, f.pos.z)
			if strip_distance(w, at) > Rules.GOLF_FU_WHEEL_HALF + f.stat("radius") + Rules.GOLF_FU_STRIKE_MARGIN:
				continue
			if not GolfFuStrike.ready(last_hit[i], id, t) or not GolfFuStrike.can_strike(f):
				continue
			last_hit[i][id] = t  # one strike a pass, landed or not (Armor, a rooted dance)
			if GolfFuStrike.hit(sim, f, head, Rules.GOLF_FU_WHEEL_KNOCK, Rules.GOLF_FU_WHEEL_DRAIN):
				sim.events.append({"t": "golf_fu_water_wheels_strike", "i": i, "id": id, "x": at.x, "z": at.y,
					"dx": head.x, "dz": head.y})


## Ball id batted by wheel i's paddle: along the wheel's way, at least
## GOLF_FU_WHEEL_BAT m/s (or exactly the wheel's own `bat`), never past the
## cap; one slap event a window.
func _bat(sim: RoundSim, i: int, w: Dictionary, id: int, shot: GongBall) -> void:
	var head: Vector2 = w["head"]
	var flat := Vector2(shot.vel.x, shot.vel.z)
	var speed := minf(bat_speed(w) if float(w["bat"]) > 0.0 else maxf(bat_speed(w), flat.length()), Rules.GOLF_FU_BALL_CAP)
	flat = head * speed
	shot.vel.x = flat.x
	shot.vel.z = flat.y
	var tag := "%d:%d" % [i, id]
	var n := window(w, sim.fight_time)
	if int(slapped.get(tag, -999)) != n:
		slapped[tag] = n
		sim.events.append({"t": "golf_fu_water_wheels_slap", "i": i, "id": id, "x": shot.pos.x, "z": shot.pos.z,
			"dx": head.x, "dz": head.y})


## A ball rolled into a paddle: from the side it bats toward, it goes with it.
func ball_bumped(course: GolfFu, sim: RoundSim, id: int, shot: GongBall, solid: Array, _speed: float) -> void:
	var i := int(solid[GolfFuSolids.TAG])
	var w: Dictionary = wheels(course.layout())[i]
	var at := Vector2(shot.pos.x, shot.pos.z)
	if (at - (w["mid"] as Vector2)).dot(w["head"]) > 0.0:
		_bat(sim, i, w, id, shot)
	else:
		var flat := Vector2(shot.vel.x, shot.vel.z).limit_length(Rules.GOLF_FU_BALL_CAP)
		shot.vel.x = flat.x
		shot.vel.z = flat.y


func leave(id: int) -> void:
	animals.erase(id)
	for hits: Dictionary in last_hit:
		hits.erase(id)


# --- Bots ---------------------------------------------------------------------

## Whether a ball rolled from `ball` along `dir` at `speed` m/s from now never
## sits in a paddle's strip while it is down.
func clear_shot(course: GolfFu, ball: Vector2, dir: Vector2, speed: float, delay := 0.0) -> bool:
	var list := wheels(course.layout())
	if list.is_empty():
		return true
	var p := ball
	var v := speed
	var t := course.clock + delay
	var dt := Rules.DT * 2.0
	var touch := Rules.GOLF_FU_WHEEL_HALF + Rules.GONG_BALL_RADIUS + 0.1
	for step in int(4.0 / dt):
		for w: Dictionary in list:
			if is_down(w, t) and strip_distance(w, p) < touch:
				return false
		if v <= 0.05:
			break
		var drag := Rules.GONG_BALL_FRICTION * course.ball_drag_mult(p) + course.ball_drag(p)
		p += dir * v * dt
		v = maxf(0.0, v - maxf(0.0, drag) * dt)
		t += dt
	return true


## A shot past the paddles: let go when it is clear, else at another pace
## that is, else wait for the gap (only if one comes within a cycle).
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	if wheels(course.layout()).is_empty() or not animals.has(id):
		return {}
	var animal: String = animals[id]
	var speed := GolfFuStrike.shot_speed(animal, charge)
	var delay := GolfFuStrike.shot_delay(animal, charge)
	if clear_shot(course, ball, aim, speed, delay):
		return {}
	for mult: float in [1.1, 0.9, 1.25, 0.8, 1.4]:
		var c := GolfFuStrike.legal_charge(animal, GolfFuStrike.shot_charge(animal, speed * mult))
		if clear_shot(course, ball, aim, GolfFuStrike.shot_speed(animal, c), GolfFuStrike.shot_delay(animal, c)):
			return {"charge": c, "paced": true}
	var later := 0.1
	while later < Rules.GOLF_FU_WHEEL_CYCLE:
		if clear_shot(course, ball, aim, speed, delay + later):
			return {"wait": true}
		later += 0.1
	return {}


## Walking: wait outside a gate for the paddle's gap (never stop in one).
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var list := wheels(course.layout())
	if list.is_empty() or not animals.has(id) or at.distance_to(to) < 0.05:
		return to
	var room := Rules.GOLF_FU_WHEEL_HALF + GolfFuStrike.stat(animals[id], "radius") + Rules.GOLF_FU_STRIKE_MARGIN + 0.15
	for w: Dictionary in list:
		if strip_distance(w, at) < room:
			return to  # in a gate already: on through it
	var dir := at.direction_to(to)
	var walk := course.standard_walk()
	var left := at.distance_to(to)
	var t := 0.0
	while t <= 1.5:
		var p := at + dir * minf(walk * t, left)
		for w: Dictionary in list:
			if strip_distance(w, p) < room and is_down(w, course.clock + t):
				return at
		t += 0.05
	return to
