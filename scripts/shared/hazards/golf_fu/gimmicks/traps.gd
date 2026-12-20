class_name GolfFuTraps
extends GolfFuGimmick
## Trap lanterns (glossary: Trap lantern; docs/golf-fu-course.md, Trap
## lanterns): paper lanterns gliding on wires, one-way traps that send a ball
## BACK up the hole. A lantern's floor point is a pure function of the fight
## time, eased like a Slider: k = 0.5 - 0.5 cos(2 pi (t + phase) / period)
## along its wire. A ball on the ground (not in flight) whose centre comes
## within Rules.GOLF_FU_TRAP_RADIUS of it is caught, at any speed, rolling or
## at rest, whoever moved it; it is hidden Rules.GOLF_FU_TRAP_RIDE s (it
## cannot be struck: ball_hidden), then drops at rest on the lantern's exit,
## its stroke spot reset there. Not a stroke, no Dunk. If a ball rests on the
## exit, it drops GOLF_FU_TRAP_FALLBACK m further toward the centreline, and
## so on (a fixed order). Fighters walk under them. Hole data "traps": [[wire,
## across, period, phase, exit s, exit across, colour, clear lanes], ...]:
## - wire s (a float) with across [a, b]: across the path at s;
## - wire Vector2(s0, s1) with across a float: along the path;
## - wire [family key, piece index, at] with across [a, b]: across a floor
##   piece (a Bridge, the gong gate), `at` of the way along it, across
##   measured from its middle line.
## clear lanes: [[across from, across to], ...] at the wire, never under it
## (for bots). Its look: arena_views/golf_fu/traps.gd. Events:
## golf_fu_traps_catch (id, k, x, z), golf_fu_traps_drop (id, k, x, z,
## reloc: true; the ball's new spot, for the client's "your ball went HERE").

## Fighter id -> [lantern index, fight time its ball drops]: riding inside.
var riding: Dictionary = {}
## Fighter id -> [lantern index, throw-backs in a row from it] (bots).
var streak: Dictionary = {}


## test_traps: the plain test hole with a lantern across s 31 (from -1.0 to
## +3.6, every 4.5 s, phase 3.15, exit s 11 +3.6: Lantern Banks' gold) and
## one along the second Leg's middle.
static func test_holes() -> Dictionary:
	return {"test_traps": GolfFuZones.test_hole("Trap lanterns (test)", {"traps": [
		[31.0, [-1.0, 3.6], 4.5, 3.15, 11.0, 3.6, "gold", [[-4.2, -1.9]]],
		[Vector2(78.0, 86.0), 0.0, 3.0, 0.0, 74.0, -2.5, "blue", [[2.0, 4.0]]]]})}


## Resolved "trap_wires": [from (x, z), to (x, z), period, phase, exit
## (x, z), toward the centreline from the exit (unit), colour, clear lanes,
## wire s] each.
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get(key, []):
		var wire: Variant = entry[0]
		var a := Vector2.ZERO
		var b := Vector2.ZERO
		var s := 0.0
		if wire is Vector2:
			var w: Vector2 = wire
			a = GolfFuPath.path_point(spec, w.x, float(entry[1]))
			b = GolfFuPath.path_point(spec, w.y, float(entry[1]))
			s = (w.x + w.y) * 0.5
		elif wire is Array:
			var on: Array = wire
			var piece := _piece(spec, String(on[0]), int(on[1]))
			var pa: Vector2 = piece["a"]
			var pb: Vector2 = piece["b"]
			var c := pa.lerp(pb, float(on[2]))
			var n := (pb - pa).normalized().orthogonal()
			var span: Array = entry[1]
			a = c + n * float(span[0])
			b = c + n * float(span[1])
			s = GolfFuPath.path_coords(spec, c).x
		else:
			s = float(wire)
			var span: Array = entry[1]
			a = GolfFuPath.path_point(spec, s, float(span[0]))
			b = GolfFuPath.path_point(spec, s, float(span[1]))
		var exit := GolfFuPath.path_point(spec, float(entry[4]), float(entry[5]))
		var inward := (GolfFuPath.path_point(spec, float(entry[4]), 0.0) - exit)
		inward = inward.normalized() if inward.length() > 0.01 else Vector2(GolfFuPath.path_at(spec, float(entry[4]))[1]).orthogonal()
		out.append([a, b, float(entry[2]), float(entry[3]), exit, inward,
			String(entry[6]) if entry.size() > 6 else "gold", entry[7] if entry.size() > 7 else [], s])
	spec["trap_wires"] = out


static func _piece(spec: Dictionary, family: String, index: int) -> Dictionary:
	var k := 0
	for piece: Dictionary in spec["floors"]:
		if String(piece["family"]) == family:
			if k == index:
				return piece
			k += 1
	assert(false, "GolfFuTraps: no %s piece %d to hang a lantern on" % [family, index])
	return {"a": Vector2.ZERO, "b": Vector2.RIGHT}


## How far along its wire (0..1) lantern `wire` is at time t.
static func along(wire: Array, t: float) -> float:
	return 0.5 - 0.5 * cos(TAU * (t + float(wire[3])) / float(wire[2]))


## Lantern `wire`'s floor point at time t.
static func point(wire: Array, t: float) -> Vector2:
	return (wire[0] as Vector2).lerp(wire[1] as Vector2, along(wire, t))


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	riding.clear()
	streak.clear()


func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	if riding.has(id) or course.is_lost(id) or not GolfFuZones.grounded(shot):
		return
	var at := Vector2(shot.pos.x, shot.pos.z)
	var wires: Array = course.layout().get("trap_wires", [])
	for k in wires.size():
		if at.distance_to(point(wires[k], sim.fight_time)) <= Rules.GOLF_FU_TRAP_RADIUS:
			riding[id] = [k, sim.fight_time + Rules.GOLF_FU_TRAP_RIDE]
			var before: Array = streak.get(id, [-1, 0])
			streak[id] = [k, int(before[1]) + 1 if int(before[0]) == k else 1]
			shot.vel = Vector3.ZERO
			course.relocated(id)
			sim.events.append({"t": "golf_fu_traps_catch", "id": id, "k": k, "x": at.x, "z": at.y, "hides": true})
			return


func ball_step(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not riding.has(id):
		return false
	shot.vel = Vector3.ZERO
	var ride: Array = riding[id]
	if sim.fight_time < float(ride[1]) - 0.0001:
		return true
	var k := int(ride[0])
	var wire: Array = course.layout()["trap_wires"][k]
	var spot := exit_spot(course, wire, id)
	shot.pos = Vector3(spot.x, 0.0, spot.y)
	course.struck_from[id] = spot
	riding.erase(id)
	sim.events.append({"t": "golf_fu_traps_drop", "id": id, "k": k, "x": spot.x, "z": spot.y, "reloc": true})
	return true


## Where a ball thrown back by lantern `wire` drops: its exit, or the first of
## its fallback spots no other ball rests on.
static func exit_spot(course: GolfFu, wire: Array, id: int) -> Vector2:
	var exit: Vector2 = wire[4]
	var inward: Vector2 = wire[5]
	var spot := exit
	for n in Rules.GOLF_FU_TRAP_FALLBACKS + 1:
		spot = exit + inward * Rules.GOLF_FU_TRAP_FALLBACK * n
		var taken := false
		for other: int in course.balls:
			if other == id:
				continue
			var b := course.ball_for(other)
			taken = taken or Vector2(b.pos.x, b.pos.z).distance_to(spot) < 2.0 * Rules.GONG_BALL_RADIUS
		if not taken:
			break
	return spot


func ball_hidden(_course: GolfFu, id: int) -> bool:
	return riding.has(id)


# --- Bots ------------------------------------------------------------------------

## Whether a putt from `ball` to `goal`, struck `wait` s from now, is caught
## on the way (its path stepped at the felt's drag, for each likely release
## time while the bot charges).
static func caught(course: GolfFu, ball: Vector2, goal: Vector2, wait: float) -> bool:
	var wires: Array = course.layout().get("trap_wires", [])
	var d := ball.distance_to(goal)
	if wires.is_empty() or d < 0.01:
		return false
	var dir := ball.direction_to(goal)
	var speed := sqrt(2.0 * Rules.GONG_BALL_FRICTION * d)
	var keep := Rules.GOLF_FU_TRAP_RADIUS + Rules.GOLF_FU_TRAP_BOT_ROOM
	for release: float in Rules.GOLF_FU_TRAP_BOT_RELEASES:
		var at := ball
		var v := speed
		var t := course.clock + wait + release
		while v > 0.05:
			for wire: Array in wires:
				if at.distance_to(point(wire, t)) < keep:
					return true
			at += dir * v * Rules.GOLF_FU_TRAP_BOT_STEP
			v -= Rules.GONG_BALL_FRICTION * Rules.GOLF_FU_TRAP_BOT_STEP
			t += Rules.GOLF_FU_TRAP_BOT_STEP
	return false


## Bots (GolfFuGimmick.bot_shot): a putt along `aim` (planned to run as far
## as the cup, at most GOLF_FU_BOT_REACH m) that would be caught now but
## not a little later waits; one this lantern threw back twice in a row, or
## with no clear moment, goes down its clear lane instead.
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, _charge: float) -> Dictionary:
	if aim.is_zero_approx():
		return {}
	var goal := GolfFuZones.bot_target(course, ball, aim)
	var lane := lane_goal(course, id, ball, goal)
	if lane != goal:
		return GolfFuZones.bot_aim(ball, aim, lane)
	return {"wait": true} if should_wait(course, ball, goal) else {}


## Whether a putt from `ball` to `goal` would be caught now but a later moment
## (within a lantern's period) is clear; with no clear moment, false (bot_shot
## sends the putt down a clear lane).
static func should_wait(course: GolfFu, ball: Vector2, goal: Vector2) -> bool:
	if not caught(course, ball, goal, 0.0):
		return false
	var longest := 0.0
	for wire: Array in course.layout().get("trap_wires", []):
		longest = maxf(longest, float(wire[2]))
	var w := Rules.GOLF_FU_TRAP_BOT_WAIT
	while w <= longest:
		if not caught(course, ball, goal, w):
			return true
		w += Rules.GOLF_FU_TRAP_BOT_WAIT
	return false


## The clear lane's spot past lantern k for bot `id`'s putt from `ball` to
## `goal`, when it was thrown back twice in a row or finds no clear moment
## (else `goal`).
func lane_goal(course: GolfFu, id: int, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	var wires: Array = spec.get("trap_wires", [])
	if wires.is_empty():
		return goal
	var s_ball := GolfFuPath.path_coords(spec, ball).x
	var s_goal := GolfFuPath.path_coords(spec, goal).x
	for k in wires.size():
		var wire: Array = wires[k]
		var s := float(wire[8])
		var lanes: Array = wire[7]
		if lanes.is_empty() or not (s_ball < s and s_goal > s - Rules.GOLF_FU_TRAP_BOT_BEFORE):
			continue
		var st: Array = streak.get(id, [-1, 0])
		var looped := int(st[0]) == k and int(st[1]) >= 2
		var stuck := caught(course, ball, goal, 0.0) and not should_wait(course, ball, goal)
		if looped or stuck:
			var lane: Array = lanes[0]
			return GolfFuPath.path_point(spec, maxf(s_goal, s + Rules.GOLF_FU_TRAP_BOT_PAST), (float(lane[0]) + float(lane[1])) * 0.5)
	return goal


func leave(id: int) -> void:
	riding.erase(id)
	streak.erase(id)


## The snapshot: [id, lantern, drop time] per ball riding.
func to_array() -> Array:
	var out: Array = []
	for id: int in riding:
		out.append([id, int(riding[id][0]), float(riding[id][1])])
	return out


func apply_array(view: Array) -> void:
	riding.clear()
	for e: Array in view:
		riding[int(e[0])] = [int(e[1]), float(e[2])]
