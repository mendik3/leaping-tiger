class_name GolfFuGongGates
extends GolfFuGimmick
## The gong gate bridge (docs/golf-fu-course.md, Lantern Banks; Gate switch):
## a railed bridge whose portcullis, where it leaves the band, opens for
## GOLF_FU_GATE_OPEN s when anyone strikes the gong beside the path: a Swing,
## Combo hit or Signature sweep (swept), a projectile landing by it, or a
## ball into it at GOLF_FU_GATE_BALL m/s or more. It can't be shut early or
## held open: striking it while open does nothing. Anyone's ball or fighter
## may pass while it is open. Shut, the portcullis is a solid across the
## bridge. As it falls it shoves a fighter under it to whichever side its
## centre is on (a Hazard strike, GolfFuStrike) and a ball to its near side.
## Hole data "gong_gates": [[s from, s to, half-width, gong s, gong across],
## ...], the bridge's ends on the centreline (GolfFuFloor.strip).
## Resolved: spec["gong_gates_at"], one {piece, mid, along, across, half,
## gong, face, normal} each. State: when each gate shuts (fight_time; 0 or
## past: shut). Look: arena_views/golf_fu/gong_gates.gd.

## Per gate: the fight_time it shuts (shut whenever fight_time >= it).
var close_at: Array[float] = []


## test_gong_gates: the U of proving_ground with one gong gate across its
## gap, from the first Leg to the last, its gong on the first Leg.
static func test_holes() -> Dictionary:
	return {"test_gong_gates": {"title": "Gong gate (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"gong_gates": [[35.0, 84.133, 1.4, 27.0, 3.2]]}}


func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("gong_gates", []):
		var piece := GolfFuFloor.strip(spec, key, "gong_gate", float(entry[0]), float(entry[1]), float(entry[2]), true, false)
		(spec["floors"] as Array).append(piece)
		# The portcullis stands where every line along the bridge has left the
		# band: past it, the bridge is all over the void.
		var t_gate := 0.0
		for line: Array in piece["lines"]:
			t_gate = maxf(t_gate, float(line[1]))
		var a: Vector2 = piece["a"]
		var b: Vector2 = piece["b"]
		var along: Vector2 = piece["dir"]
		var gong := GolfFuPath.path_point(spec, float(entry[3]), float(entry[4]))
		var normal := gong.direction_to(GolfFuPath.path_point(spec, float(entry[3]), 0.0))
		out.append({"mid": a.lerp(b, t_gate), "along": along, "across": along.orthogonal(), "half": float(entry[2]),
			"gong": gong, "normal": normal, "face": normal.orthogonal()})
	spec["gong_gates_at"] = out


static func gates(spec: Dictionary) -> Array:
	return spec.get("gong_gates_at", [])


func setup(course: GolfFu, _sim: RoundSim) -> void:
	close_at.clear()
	for g: Dictionary in gates(course.layout()):
		close_at.append(0.0)


## Whether gate i is open at time t.
func is_open(i: int, t: float) -> bool:
	return i < close_at.size() and t < close_at[i] - 0.0001


## Seconds gate i stays open from time t (0: shut).
func time_left(i: int, t: float) -> float:
	return maxf(0.0, close_at[i] - t) if i < close_at.size() else 0.0


## The portcullis line of gate g: [one end, the other].
static func gate_line(g: Dictionary) -> Array:
	var mid: Vector2 = g["mid"]
	var across: Vector2 = g["across"]
	var half := float(g["half"]) + Rules.GOLF_FU_GATE_BAR
	return [mid - across * half, mid + across * half]


## The gong's face of gate g: [one end, the other].
static func gong_line(g: Dictionary) -> Array:
	var c: Vector2 = g["gong"]
	var face: Vector2 = g["face"]
	return [c - face * Rules.GOLF_FU_GATE_STAND, c + face * Rules.GOLF_FU_GATE_STAND]


# --- Solids: the gong (tag 2i) and the shut portcullis (tag 2i + 1) ----------

func solids(course: GolfFu, t: float, out: Array) -> void:
	var list := gates(course.layout())
	for i in list.size():
		var g: Dictionary = list[i]
		var gl := gong_line(g)
		out.append(GolfFuSolids.segment(gl[0], gl[1], Rules.GOLF_FU_GATE_GONG_THICK, INF, Vector2.ZERO, key, 2 * i))
		if not is_open(i, t):
			var line := gate_line(g)
			out.append(GolfFuSolids.segment(line[0], line[1], Rules.GOLF_FU_GATE_BAR, INF, Vector2.ZERO, key, 2 * i + 1))


# --- Striking the gong ----------------------------------------------------------

## Gate i's gong struck at time t by fighter `by` (-1: a ball): it opens,
## unless it already is.
func _strike(sim: RoundSim, course: GolfFu, i: int, by: int, how: String) -> void:
	var g: Dictionary = gates(course.layout())[i]
	var c: Vector2 = g["gong"]
	var t := sim.fight_time
	var opens := not is_open(i, t)
	if opens:
		close_at[i] = t + Rules.GOLF_FU_GATE_OPEN
	sim.events.append({"t": "golf_fu_gong_gates_gong", "i": i, "by": by, "how": how, "x": c.x, "z": c.y,
		"opened": opens})


func swept(course: GolfFu, sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		_cuts: int, skip: Dictionary) -> Dictionary:
	var hit := {}
	var list := gates(course.layout())
	var at := Vector2(by.pos.x, by.pos.z)
	for i in list.size():
		if skip.has(i):
			continue
		var g: Dictionary = list[i]
		if Hazard.in_sweep(at, by.facing, g["gong"], Rules.GOLF_FU_GATE_GONG_HALF, reach, half_arc_deg, width):
			hit[i] = true
			_strike(sim, course, i, by.id, "swing")
	return hit


func ball_bumped(course: GolfFu, sim: RoundSim, id: int, _shot: GongBall, solid: Array, speed: float) -> void:
	var tag := int(solid[GolfFuSolids.TAG])
	if tag % 2 == 0 and speed >= Rules.GOLF_FU_GATE_BALL:
		_strike(sim, course, tag / 2, id, "ball")


# --- The Round ------------------------------------------------------------------

func round_step(course: GolfFu, sim: RoundSim) -> void:
	var list := gates(course.layout())
	var t := sim.fight_time
	# Projectiles stopped at the gong this tick (they stop at solids this tall).
	for ev: Dictionary in sim.events.duplicate():
		if String(ev["t"]) != "projectile_impact":
			continue
		var p := Vector2(float(ev["x"]), float(ev["z"]))
		for i in list.size():
			var gl := gong_line(list[i])
			if Geometry2D.get_closest_point_to_segment(p, gl[0], gl[1]).distance_to(p) <= Rules.GOLF_FU_GATE_PROJECTILE_ROOM:
				_strike(sim, course, i, int(ev.get("by", -1)), "projectile")
	for i in list.size():
		if close_at[i] > t - Rules.DT + 0.0001 and close_at[i] <= t + 0.0001:
			_fall(course, sim, i)


## Gate i's portcullis comes down: whoever is under it is shoved out.
func _fall(course: GolfFu, sim: RoundSim, i: int) -> void:
	var g: Dictionary = gates(course.layout())[i]
	var line := gate_line(g)
	var mid: Vector2 = g["mid"]
	var along: Vector2 = g["along"]
	sim.events.append({"t": "golf_fu_gong_gates_slam", "i": i, "x": mid.x, "z": mid.y})
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.GOLF_FU_GATE_CLEAR:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var q := Geometry2D.get_closest_point_to_segment(p, line[0], line[1])
		if q.distance_to(p) > f.stat("radius") + Rules.GOLF_FU_GATE_BAR + Rules.GOLF_FU_STRIKE_MARGIN:
			continue
		var side := signf((p - mid).dot(along))
		if side == 0.0:
			side = -1.0  # right under it: back the way onto the bridge
		if GolfFuStrike.hit(sim, f, along * side, Rules.GOLF_FU_GATE_KNOCK, Rules.GOLF_FU_GATE_DRAIN):
			sim.events.append({"t": "golf_fu_gong_gates_shove", "i": i, "id": id, "x": p.x, "z": p.y})
	var ids: Array = course.balls.keys()
	ids.sort()
	for id: int in ids:
		var shot: GongBall = course.balls[id]
		if course.is_lost(id):
			continue
		var p := Vector2(shot.pos.x, shot.pos.z)
		var q := Geometry2D.get_closest_point_to_segment(p, line[0], line[1])
		var clear := Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_GATE_BAR + 0.02
		if q.distance_to(p) >= clear:
			continue
		var side := signf((p - mid).dot(along))
		if side == 0.0:
			side = -1.0
		var out := q + along * side * clear
		shot.pos.x = out.x
		shot.pos.z = out.y
		var into := Vector2(shot.vel.x, shot.vel.z).dot(along * -side)
		if into > 0.0:
			shot.vel.x += along.x * side * into
			shot.vel.z += along.y * side * into


# --- Bots -----------------------------------------------------------------------

## Where a ball rolled from `from` along `dir` at `speed` m/s meets gate i's
## line, as [distance, seconds], or [] if it stops first or misses it.
func _meets(course: GolfFu, i: int, from: Vector2, dir: Vector2, speed: float, reach := -1.0) -> Array:
	var g: Dictionary = gates(course.layout())[i]
	var line := gate_line(g)
	var run := reach if reach > 0.0 else speed * speed / (2.0 * Rules.GONG_BALL_FRICTION)
	var hit: Variant = Geometry2D.segment_intersects_segment(from, from + dir * run, line[0], line[1])
	if hit == null:
		return []
	var d := from.distance_to(hit as Vector2)
	if reach > 0.0:
		return [d, 0.0]
	var left := speed * speed - 2.0 * Rules.GONG_BALL_FRICTION * d
	var v := sqrt(maxf(0.0, left))
	return [d, (speed - v) / Rules.GONG_BALL_FRICTION]


## A shot through a gate must reach its line while it is open, with time to
## spare: else faster if a faster ball would, else wait (the bot goes round
## to strike the gong meanwhile, bot_walk, or plays round after the wait).
func bot_shot(course: GolfFu, me: Fighter, ball: Vector2, dir: Vector2, speed: float) -> Dictionary:
	var list := gates(course.layout())
	for i in list.size():
		var meet := _meets(course, i, ball, dir, speed)
		if meet.is_empty():
			continue
		if course.clock + float(meet[1]) < close_at[i] - Rules.GOLF_FU_GATE_BOT_SPARE:
			continue
		var most := Rules.PROP_KICK_SPIN * sqrt(me.stat("power")) * 0.95
		if is_open(i, course.clock):
			for mult: float in [1.15, 1.3, 1.5]:
				var v := minf(speed * mult, most)
				var m := _meets(course, i, ball, dir, v)
				if not m.is_empty() and course.clock + float(m[1]) < close_at[i] - Rules.GOLF_FU_GATE_BOT_SPARE:
					return {"speed": v}
		return {"wait": true}
	return {}


## On the way to its own ball at rest, whose line (from where the bot will
## stand, `to`, through the ball) runs into a shut gate: the bot strikes the
## gong for itself first. Never for others: only for its own ball.
func bot_walk(course: GolfFu, me: Fighter, at: Vector2, to: Vector2, _move: Vector2) -> Dictionary:
	var list := gates(course.layout())
	var own := course.ball_for(me.id)
	if list.is_empty() or own == null or course.is_lost(me.id) or Vector2(own.vel.x, own.vel.z).length() > 0.3:
		return {}
	var ball := Vector2(own.pos.x, own.pos.z)
	if ball.is_equal_approx(to):
		return {}
	var dir := to.direction_to(ball)
	for i in list.size():
		if is_open(i, course.clock) or _meets(course, i, ball, dir, 0.0, Rules.GOLF_FU_GATE_BOT_LOOK).is_empty():
			continue
		var g: Dictionary = list[i]
		var gong: Vector2 = g["gong"]
		var normal: Vector2 = g["normal"]
		var stand := gong + normal * (Rules.GOLF_FU_GATE_GONG_THICK + me.stat("radius") + 0.6)
		var reach := me.stat("reach")
		if at.distance_to(stand) < 0.5 or at.distance_to(gong) < reach * 0.8 + Rules.GOLF_FU_GATE_GONG_HALF * 0.5:
			return {"swing": at.direction_to(gong)}
		return {"move": at.direction_to(stand)}
	return {}


# --- The snapshot ---------------------------------------------------------------

func to_array() -> Array:
	return [close_at.duplicate()]


func apply_array(view: Array) -> void:
	if view.size() >= 1:
		close_at.assign(view[0])
