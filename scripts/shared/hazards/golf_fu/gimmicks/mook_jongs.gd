class_name GolfFuMookJongs
extends GolfFuGimmick
## Wooden dummies (mook jong, docs/golf-fu-course.md): a post with three arms
## that turns once every GOLF_FU_MOOK_TURN s. The arms are solids (balls
## bounce off them, batted on by the arm's own speed; fighters are pushed
## out), and an arm sweeping into a fighter is a Hazard strike (GolfFuStrike).
## A Parry against a lone dummy's arm turns it round; against a grouped one it
## only protects the fighter. A Dodge passes through.
## A group (the gauntlet) shares one phase, a pure function of the clock:
## clack, clack, clack, DONG; from the DONG each dummy in turn, along the
## path, lifts its arms for GOLF_FU_GAUNTLET_OPEN s (no solid, no strike),
## GOLF_FU_GAUNTLET_LAG s after the one before: the open stretch travels down
## the line. Neighbours turn opposite ways and mesh like gears: their arms
## interleave, measured from the path's heading at each dummy, never cross.
## Hole data "mook_jongs": [[s, across, sweep, spin], ...] for a lone dummy
## (spin +1 or -1, its first way round), [s, across, sweep, spin, group] for
## one in group `group` (0, 1, ...). A group's rhythm is the gauntlet's
## (its first dummy lifts its arms on the DONG, each next one
## GOLF_FU_GAUNTLET_LAG s later) unless "mook_jongs_beats" gives it its own:
## [[lift at (s into the cycle), lag (s), open (s)], ...] by group.
## Look: arena_views/golf_fu/mook_jongs.gd.
## State: each lone dummy's angle when it last turned round, when, and which
## way it turns now; each dummy's last strike on each fighter; each fighter's
## animal (for the bot hooks, which have only an id).

const ARMS := 3

## Lone dummies' turn: the angle at `turned` and the way it turns since
## (index by dummy; grouped ones keep the data's values, unused).
var angle0: Array[float] = []
var turned: Array[float] = []
var spin: Array[float] = []
## Per dummy: fighter id -> fight_time it last struck (or was Parried by) it.
var last_hit: Array[Dictionary] = []
## Fighter id -> animal (GolfFuStrike.note_animals).
var animals: Dictionary = {}


## test_mook_jongs: a straight hole with dummy A off centre mid-fairway, the
## three-dummy gauntlet in a 6 m walled lane, and a dummy sweeping over the cup.
static func test_holes() -> Dictionary:
	return {"test_mook_jongs": {"title": "Wooden dummies (test)",
		"path": [Vector2(-50, 0), Vector2(50, 0)], "width": 5.0, "bend": 8.0,
		"stations": [Vector2(0, 5.0), Vector2(36, 5.0), Vector2(43, 3.0), Vector2(57, 3.0), Vector2(64, 5.0),
			Vector2(100, 5.5)],
		"heights": [0.0, 0.0],
		"walls": [[43.5, 56.5, 0.0, "bamboo"]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(94, 0)},
		"mook_jongs": [[22.0, 1.0, 2.3, 1], [46.0, 0.0, 2.3, 1, 0], [50.0, 0.0, 2.3, -1, 0], [54.0, 0.0, 2.3, 1, 0],
			[94.0, -1.8, 2.3, 1]]}}


## The resolved dummies: {at, s, sweep, spin, group, k, lift, lag, open}
## each, k its place in its group along the path, the rest its group's rhythm
## (spec["mook_jongs_at"]).
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("mook_jongs", []):
		var s := float(entry[0])
		var ahead := GolfFuPath.path_point(spec, s + 0.5, float(entry[1])) - GolfFuPath.path_point(spec, s - 0.5, float(entry[1]))
		out.append({"at": GolfFuPath.path_point(spec, s, float(entry[1])), "s": s, "sweep": float(entry[2]),
			"heading": ahead.angle(),
			"spin": signf(float(entry[3])) if float(entry[3]) != 0.0 else 1.0,
			"group": int(entry[4]) if entry.size() > 4 else -1, "k": 0,
			"lift": Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0, "lag": Rules.GOLF_FU_GAUNTLET_LAG,
			"open": Rules.GOLF_FU_GAUNTLET_OPEN})
	var beats: Array = spec.get("mook_jongs_beats", [])
	for d: Dictionary in out:
		var g := int(d["group"])
		if g >= 0 and g < beats.size():
			d["lift"] = float((beats[g] as Array)[0])
			d["lag"] = float((beats[g] as Array)[1])
			d["open"] = float((beats[g] as Array)[2])
	for d: Dictionary in out:
		if int(d["group"]) >= 0:
			for other: Dictionary in out:
				if int(other["group"]) == int(d["group"]) and float(other["s"]) < float(d["s"]):
					d["k"] = int(d["k"]) + 1
	spec["mook_jongs_at"] = out


static func dummies(spec: Dictionary) -> Array:
	return spec.get("mook_jongs_at", [])


func setup(course: GolfFu, _sim: RoundSim) -> void:
	angle0.clear()
	turned.clear()
	spin.clear()
	last_hit.clear()
	animals.clear()
	for d: Dictionary in dummies(course.layout()):
		angle0.append(0.0)
		turned.append(0.0)
		spin.append(float(d["spin"]))
		last_hit.append({})


# --- The dummies' turn (pure functions of state and the clock) ---------------

## Radians a second a dummy turns.
static func rate() -> float:
	return TAU / Rules.GOLF_FU_MOOK_TURN


## Dummy i's turn at time t (arm 0's angle in x, z; arm k is k thirds of a
## turn behind it).
func angle(spec: Dictionary, i: int, t: float) -> float:
	var d: Dictionary = dummies(spec)[i]
	if int(d["group"]) >= 0:
		# From the path's heading, the same offset for all (0): neighbours,
		# turning opposite ways, are each other's mirror turned a sixth of a
		# turn, so their arms interleave like gears' teeth.
		return float(d["heading"]) + float(d["spin"]) * rate() * t
	var a0 := angle0[i] if i < angle0.size() else 0.0
	var t0 := turned[i] if i < turned.size() else 0.0
	return a0 + way(spec, i) * rate() * (t - t0)


## Which way dummy i turns now (+1: its angle grows).
func way(spec: Dictionary, i: int) -> float:
	return spin[i] if i < spin.size() else float((dummies(spec)[i] as Dictionary)["spin"])


## Arm k's direction (x, z) at angle a.
static func arm_dir(a: float, k: int) -> Vector2:
	return Vector2.from_angle(a - k * TAU / ARMS)


## Seconds into the group's cycle at time t (the DONG at cycle - 1).
static func beat_time(t: float) -> float:
	return fposmod(t, Rules.GOLF_FU_GAUNTLET_CYCLE)


## Whether dummy d (resolved) has its arms up at time t: only a grouped one,
## in its window.
static func is_open(d: Dictionary, t: float) -> bool:
	if int(d["group"]) < 0:
		return false
	var from := float(d["lift"]) + int(d["k"]) * float(d["lag"])
	return fposmod(t - from, Rules.GOLF_FU_GAUNTLET_CYCLE) < float(d["open"])


## How far out an arm's solid reaches: its discs' centres run from
## GOLF_FU_MOOK_ARM_FROM to the sweep less the arm's radius.
static func arm_reach(d: Dictionary) -> float:
	return float(d["sweep"]) - Rules.GOLF_FU_MOOK_ARM_R


# --- Solids ---------------------------------------------------------------------

func solids(course: GolfFu, t: float, out: Array) -> void:
	var spec := course.layout()
	var list := dummies(spec)
	for i in list.size():
		var d: Dictionary = list[i]
		var at: Vector2 = d["at"]
		out.append(GolfFuSolids.disc(at, Rules.GOLF_FU_MOOK_POST, Rules.GOLF_FU_MOOK_POST_TOP, Vector2.ZERO, key, i))
		if is_open(d, t):
			continue
		var a := angle(spec, i, t)
		var w := way(spec, i) * rate()
		var reach := arm_reach(d)
		for k in ARMS:
			var dir := arm_dir(a, k)
			var tangent := Vector2(-dir.y, dir.x) * w
			var r := Rules.GOLF_FU_MOOK_ARM_FROM
			while true:
				r = minf(r, reach)
				out.append(GolfFuSolids.disc(at + dir * r, Rules.GOLF_FU_MOOK_ARM_R, Rules.GOLF_FU_MOOK_ARM_TOP,
					tangent * r, key, i, Rules.GOLF_FU_MOOK_BOUNCE))
				if r >= reach - 0.0001:
					break
				r += Rules.GOLF_FU_MOOK_ARM_STEP


## The point on dummy i's arms (as segments) nearest `p` at time t, and the
## way that arm moves there: [point, velocity, distance], or [] when its
## arms are up.
func nearest_arm(spec: Dictionary, i: int, p: Vector2, t: float) -> Array:
	var d: Dictionary = dummies(spec)[i]
	if is_open(d, t):
		return []
	var at: Vector2 = d["at"]
	var a := angle(spec, i, t)
	var w := way(spec, i) * rate()
	var best: Array = []
	for k in ARMS:
		var dir := arm_dir(a, k)
		var q := Geometry2D.get_closest_point_to_segment(p, at + dir * Rules.GOLF_FU_MOOK_ARM_FROM, at + dir * arm_reach(d))
		var dist := q.distance_to(p)
		if best.is_empty() or dist < float(best[2]):
			best = [q, Vector2(-dir.y, dir.x) * w * at.distance_to(q), dist]
	return best


# --- The Round ------------------------------------------------------------------

## Arms sweeping into fighters: a Hazard strike, a Parry (a lone dummy turns
## round) or a Dodge passing through.
func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var t := sim.fight_time
	var list := dummies(spec)
	GolfFuStrike.note_animals(sim, animals)
	for i in list.size():
		var d: Dictionary = list[i]
		var at: Vector2 = d["at"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.pos.y > Rules.GOLF_FU_MOOK_ARM_TOP:
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(at) > float(d["sweep"]) + f.stat("radius") + Rules.GOLF_FU_STRIKE_MARGIN:
				continue
			var arm := nearest_arm(spec, i, p, t)
			if arm.is_empty() or float(arm[2]) > Rules.GOLF_FU_MOOK_ARM_R + f.stat("radius") + Rules.GOLF_FU_STRIKE_MARGIN:
				continue
			if not GolfFuStrike.ready(last_hit[i], id, t) or not GolfFuStrike.can_strike(f):
				continue
			var q: Vector2 = arm[0]
			var swing: Vector2 = arm[1]
			if not GolfFuStrike.closing(q, swing, p):
				continue  # the arm's back, moving away: a plain solid
			if f.is_parrying():
				last_hit[i][id] = t
				f.parry_succeeded()
				var lone := int(d["group"]) < 0
				if lone:
					angle0[i] = angle(spec, i, t)
					turned[i] = t
					spin[i] = -spin[i]
				sim.events.append({"t": "golf_fu_mook_jongs_parry", "i": i, "id": id, "x": q.x, "z": q.y,
					"turned": lone, "way": spin[i]})
				continue
			var out := (p - at).normalized() if not p.is_equal_approx(at) else swing.normalized()
			var dir := (swing.normalized() + out * Rules.GOLF_FU_MOOK_OUTWARD).normalized()
			# One strike a pass, landed or not (Armor or a rooted Lotus Dance takes
			# the drain once, not every tick it stays in the arm's way).
			last_hit[i][id] = t
			if GolfFuStrike.hit(sim, f, dir, Rules.GOLF_FU_MOOK_KNOCK, Rules.GOLF_FU_MOOK_DRAIN):
				sim.events.append({"t": "golf_fu_mook_jongs_strike", "i": i, "id": id, "x": q.x, "z": q.y,
					"dx": dir.x, "dz": dir.y})


func leave(id: int) -> void:
	animals.erase(id)
	for hits: Dictionary in last_hit:
		hits.erase(id)


## A ball off an arm or the post: batted on, never past the ball speed cap.
func ball_bumped(_course: GolfFu, sim: RoundSim, _id: int, shot: GongBall, solid: Array, speed: float) -> void:
	var flat := Vector2(shot.vel.x, shot.vel.z)
	if flat.length() > Rules.GOLF_FU_BALL_CAP:
		flat = flat.normalized() * Rules.GOLF_FU_BALL_CAP
		shot.vel.x = flat.x
		shot.vel.z = flat.y
	sim.events.append({"t": "golf_fu_mook_jongs_bat", "i": int(solid[GolfFuSolids.TAG]), "x": shot.pos.x,
		"z": shot.pos.z, "speed": speed})


# --- Bots ---------------------------------------------------------------------
#
# Every arm is a pure function of the clock with one period (one turn,
# GOLF_FU_MOOK_TURN s, which is also GOLF_FU_GAUNTLET_CYCLE), so whether a
# shot gets past depends only on where in that period it is let go: worked
# out per release slot, once, and kept in a static cache (no Round state; a
# pure function of the hole, the dummies' turn state and the shot).

## Release slots per period (s of each: GOLF_FU_MOOK_TURN / SLOTS).
const SLOTS := 40
const CACHE_MAX := 4000
## Shot key -> PackedByteArray of SLOTS: 0 not worked out yet, 1 clear, 2 not.
static var _slots: Dictionary = {}
## Shot key -> [stays clear of every sweep at rest, the rolled path near the
## dummies as [[point, seconds after release, dummy indices]...]].
static var _paths: Dictionary = {}
## [course, bot id] -> [clock it began waiting for a gap, last clock it
## asked, clock it waits again from]: a wait ends after
## GOLF_FU_BOT_STRIKER_WAIT s (bot memory, never Round state; kept per course
## object so one round's waits never carry into the next).
static var _waits: Dictionary = {}


## The period every dummy's arms repeat with (s).
static func period() -> float:
	return Rules.GOLF_FU_MOOK_TURN


## The key of this hole's dummies' turn state (a Parry changes it).
func _turn_key(course: GolfFu) -> String:
	var parts := PackedStringArray([course.arena_id])
	for i in spin.size():
		parts.append("%.3f" % fposmod(angle0[i] - spin[i] * rate() * turned[i], TAU))
		parts.append(str(int(spin[i])))
	return ",".join(parts)


## The shot's rolled path near the dummies, worked out once (see _paths).
func _path(course: GolfFu, key: String, ball: Vector2, dir: Vector2, speed: float) -> Array:
	if _paths.has(key):
		return _paths[key]
	var spec := course.layout()
	var list := dummies(spec)
	var cup := course.cup()
	var touch := Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R + 0.3
	var near: Array = []
	var ok := true
	var p := ball
	var v := speed
	var t := 0.0
	var dt := Rules.DT * 2.0
	var dropped := false
	while t < 6.0:
		var close: Array[int] = []
		for i in list.size():
			var d: Dictionary = list[i]
			var r := p.distance_to(d["at"] as Vector2)
			if r < Rules.GOLF_FU_MOOK_POST + Rules.GONG_BALL_RADIUS + 0.1:
				ok = false  # into a post
			if r < float(d["sweep"]) + touch:
				close.append(i)
		if not close.is_empty():
			near.append([p, t, close])
		if v <= 0.05 or not ok:
			break
		if p.distance_to(cup) < Rules.GOLF_FU_CUP_RADIUS and v <= Rules.GOLF_FU_CUP_SPEED:
			dropped = true
			break
		var drag := Rules.GONG_BALL_FRICTION * course.ball_drag_mult(p) + course.ball_drag(p)
		p += dir * v * dt
		v = maxf(0.0, v - maxf(0.0, drag) * dt)
		t += dt
	if ok and not dropped:
		for d: Dictionary in list:
			if p.distance_to(d["at"] as Vector2) < float(d["sweep"]) + Rules.GONG_BALL_RADIUS:
				ok = false  # at rest in a sweep: batted out again
	if _paths.size() > CACHE_MAX:
		_paths.clear()
		_slots.clear()
	_paths[key] = [ok, near]
	return _paths[key]


## Whether a ball rolled from `ball` along `dir` at `speed` m/s, let go
## `delay` s from now, gets past every dummy: no arm meets it, it hits no
## post, and it does not come to rest in a sweep (unless it drops first).
func clear_shot(course: GolfFu, ball: Vector2, dir: Vector2, speed: float, delay := 0.0) -> bool:
	if dummies(course.layout()).is_empty():
		return true
	var key := "%s|%.2f,%.2f|%.3f|%.2f" % [_turn_key(course), ball.x, ball.y, dir.angle(), speed]
	var path := _path(course, key, ball, dir, speed)
	if not bool(path[0]):
		return false
	if (path[1] as Array).is_empty():
		return true
	var slots: PackedByteArray = _slots.get(key, PackedByteArray())
	if slots.is_empty():
		slots.resize(SLOTS)
	var j := int(fposmod(course.clock + delay, period()) / period() * SLOTS) % SLOTS
	if slots[j] == 0:
		slots[j] = 1 if _clear_at(course, path[1], course.clock + delay) else 2
		_slots[key] = slots
	return slots[j] == 1


## Whether no arm meets the rolled path (`near`) let go at time t.
func _clear_at(course: GolfFu, near: Array, t: float) -> bool:
	var spec := course.layout()
	var touch := Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R + 0.3
	for sample: Array in near:
		for i: int in sample[2]:
			var arm := nearest_arm(spec, i, sample[0], t + float(sample[1]))
			if not arm.is_empty() and float(arm[2]) < touch:
				return false
	return true


## A shot clear if it goes off a little early or late (a Swing's release is
## not exact): GOLF_FU_BOT_STRIKER_SLACK s either side.
func _safe(course: GolfFu, ball: Vector2, dir: Vector2, speed: float, delay: float) -> bool:
	for off: float in [0.0, -Rules.GOLF_FU_BOT_STRIKER_SLACK, Rules.GOLF_FU_BOT_STRIKER_SLACK]:
		if not clear_shot(course, ball, dir, speed, maxf(0.0, delay + off)):
			return false
	return true


## Whether any dummy's sweep lies near the line from `from` along `dir` for `run` m.
func _near_line(course: GolfFu, from: Vector2, dir: Vector2, run: float, room: float) -> bool:
	for d: Dictionary in dummies(course.layout()):
		var c: Vector2 = d["at"]
		if Geometry2D.get_closest_point_to_segment(c, from, from + dir * run).distance_to(c) < float(d["sweep"]) + room:
			return true
	return false


## Bot `id`'s wait for a gap: true while it may go on waiting (at most
## GOLF_FU_BOT_STRIKER_WAIT s at a time).
## After that it goes on for GOLF_FU_BOT_STRIKER_GO s before it waits again.
static func _may_wait(course: GolfFu, id: int, now: float) -> bool:
	var key := "%d:%d" % [course.get_instance_id(), id]
	if not _waits.has(key) and _waits.size() >= CACHE_MAX:
		_waits.clear()
	var w: Array = _waits.get(key, [])
	if not w.is_empty() and now >= float(w[1]) and now < float(w[2]):
		return false  # going on, after the longest wait
	# (a break shorter than GOLF_FU_BOT_STRIKER_GO, stepping out of an arm's
	# way or lining up again, is the same wait)
	if w.is_empty() or now < float(w[1]) or now - float(w[1]) > Rules.GOLF_FU_BOT_STRIKER_GO:
		_waits[key] = [now, now, -INF]
		return true
	w[1] = now
	if now - float(w[0]) > Rules.GOLF_FU_BOT_STRIKER_WAIT:
		w[2] = now + Rules.GOLF_FU_BOT_STRIKER_GO
		return false
	return true


## A shot past the arms: let go when it is clear, else at another pace that
## is, else wait for the gap (only if one comes within a turn).
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	if dummies(course.layout()).is_empty() or not animals.has(id):
		return {}
	var animal: String = animals[id]
	var speed := GolfFuStrike.shot_speed(animal, charge)
	var run := speed * speed / (2.0 * Rules.GONG_BALL_FRICTION * Rules.GOLF_FU_BOT_STRIKER_GLIDE) + 1.0
	if not _near_line(course, ball, aim, run, Rules.GONG_BALL_RADIUS + 0.5):
		return {}
	if _safe(course, ball, aim, speed, GolfFuStrike.shot_delay(animal, charge)):
		return {}
	var tries: Array[float] = []
	if charge <= 0.0:
		tries.append(-1.0)  # a tap stays a tap: it only waits for its gap
	var cup := course.cup()
	var ahead := (cup - ball).dot(aim)
	var putt := ahead > 0.0 and absf((cup - ball).cross(aim)) < Rules.GOLF_FU_CUP_RADIUS * 0.6
	if charge <= 0.0:
		pass
	elif putt:
		# A putt: as fast as still drops, so it spends least time under the arms.
		for arrive: float in [0.95, 0.85, 0.75, 0.65]:
			var va := Rules.GOLF_FU_CUP_SPEED * arrive
			tries.append(sqrt(va * va + 2.0 * Rules.GONG_BALL_FRICTION * course.ball_drag_mult(cup) * ahead))
	else:
		for mult: float in [0.9, 1.1, 0.8, 1.25, 1.4]:
			tries.append(speed * mult)
	var charges: Array[float] = []
	for v: float in tries:
		if v < 0.0:
			continue
		var c := GolfFuStrike.legal_charge(animal, GolfFuStrike.shot_charge(animal, v))
		var real := GolfFuStrike.shot_speed(animal, c)
		if putt and real * real - 2.0 * Rules.GONG_BALL_FRICTION * course.ball_drag_mult(cup) * ahead > Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_SPEED:
			continue  # (its softest Swing would run over the cup: not a putt)
		if _safe(course, ball, aim, real, GolfFuStrike.shot_delay(animal, c)):
			return {"charge": c, "paced": true}
		charges.append(c)
	# Wait, if some pace gets through later in the turn.
	charges.push_front(charge)
	for c: float in charges:
		var real := GolfFuStrike.shot_speed(animal, c)
		var delay := GolfFuStrike.shot_delay(animal, c)
		var later := Rules.GOLF_FU_BOT_STRIKER_SLACK * 2.0
		while later < period():
			if clear_shot(course, ball, aim, real, delay + later):
				if not _may_wait(course, id, course.clock):
					return {}
				# Standing clear of every sweep it waits still (shuffling there looks
				# stuck to the bot); in one, it moves to duck the arms (bot_goal).
				var radius := GolfFuStrike.stat(animal, "radius")
				var stand := ball - aim * (Rules.GONG_BALL_RADIUS + radius + 0.3)
				var clear := true
				for d: Dictionary in dummies(course.layout()):
					clear = clear and stand.distance_to(d["at"] as Vector2) > float(d["sweep"]) + radius + Rules.GOLF_FU_MOOK_ARM_R + Rules.GOLF_FU_STRIKE_MARGIN
				return {"wait": true, "still": clear}
			later += period() / SLOTS
	return {}


## A line from the ball across a lone dummy's sweep (never clear: its arms
## come round faster than a ball crosses its middle): played to beside it
## instead, on the side with more floor (and floor behind the ball to play
## it from); a line into a gauntlet's posts:
## down the lane beside them; a cup under a lone dummy's arms: putted from
## just outside its reach (_stage).
func bot_target(course: GolfFu, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	var list := dummies(spec)
	if list.is_empty() or not _near_line(course, ball, ball.direction_to(goal), ball.distance_to(goal), 1.5):
		return goal
	var cup := course.cup()
	var from_s := course.progress_at(ball)
	var to_s := course.progress_at(goal)
	var group_goal := _beside_posts(course, ball, goal, from_s, to_s)
	if group_goal != goal:
		return group_goal
	for d: Dictionary in list:
		if int(d["group"]) >= 0:
			continue
		var c: Vector2 = d["at"]
		var keep := float(d["sweep"]) + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R
		var ds := float(d["s"])
		if cup.distance_to(c) < keep and goal.distance_to(cup) < 1.0:
			if _under_arms(ball, cup, c, keep) > keep - c.distance_to(cup) + 0.4:
				return _stage(course)
			continue
		if cup.distance_to(c) < keep or ball.distance_to(c) < keep or ds < minf(from_s, to_s) or ds > maxf(from_s, to_s):
			continue
		if Geometry2D.get_closest_point_to_segment(c, ball, goal).distance_to(c) >= keep:
			continue
		var across := GolfFuPath.path_coords(spec, c).y
		var half := GolfFuPath.width_at(spec, ds) - Rules.GONG_BALL_RADIUS - 0.2
		var way := 1.0 if to_s >= from_s else -1.0
		var best := goal
		var best_room := -INF
		for side: float in [-1.0, 1.0]:
			var off := across + side * (keep + 0.4)
			var room := half - absf(off)
			var spot := GolfFuPath.path_point(spec, ds + way * 0.5, clampf(off, -half, half))
			# (only a side a bot can stand behind the ball to play: floor there)
			var behind := ball - ball.direction_to(spot) * Rules.GOLF_FU_BOT_STRIKER_BEHIND
			if GolfFuFloor.room(course, spec, behind) < Rules.GOLF_FU_BOT_STRIKER_ROOM:
				room -= 100.0
			if room > best_room:
				best_room = room
				best = spot
		return best
	return goal


## A line through a gauntlet that would run into a post: aimed instead
## down the lane beside the posts (on the ball's side) to just past the last.
func _beside_posts(course: GolfFu, ball: Vector2, goal: Vector2, from_s: float, to_s: float) -> Vector2:
	var spec := course.layout()
	var hit := false
	var last := -INF if to_s >= from_s else INF
	for d: Dictionary in dummies(spec):
		if int(d["group"]) < 0:
			continue
		var ds := float(d["s"])
		if ds < minf(from_s, to_s) or ds > maxf(from_s, to_s):
			continue
		last = maxf(last, ds) if to_s >= from_s else minf(last, ds)
		var c: Vector2 = d["at"]
		if Geometry2D.get_closest_point_to_segment(c, ball, goal).distance_to(c) < Rules.GOLF_FU_MOOK_POST + Rules.GONG_BALL_RADIUS + 0.2:
			hit = true
	if not hit:
		return goal
	var side := 1.0 if GolfFuPath.path_coords(spec, ball).y >= 0.0 else -1.0
	var lane := Rules.GOLF_FU_MOOK_POST + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_BOT_STRIKER_LANE
	var way := 1.0 if to_s >= from_s else -1.0
	return GolfFuPath.path_point(spec, last + way * Rules.GOLF_FU_GAUNTLET_BEYOND, side * lane)


## Where a bot puts its ball to putt past a lone dummy whose arms sweep
## over the cup: on the side away from the post, just outside the arms'
## reach, where a putt crosses it quickest (INF: no such dummy).
func _stage(course: GolfFu) -> Vector2:
	var cup := course.cup()
	for d: Dictionary in dummies(course.layout()):
		var c: Vector2 = d["at"]
		var keep := float(d["sweep"]) + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R
		if int(d["group"]) < 0 and cup.distance_to(c) < keep:
			var out := c.direction_to(cup) if not c.is_equal_approx(cup) else Vector2.RIGHT
			return c + out * (keep + 0.1)
	return Vector2.INF


## How far a line from `from` to `to` runs within `keep` of c.
static func _under_arms(from: Vector2, to: Vector2, c: Vector2, keep: float) -> float:
	var inside := 0.0
	var steps := maxi(1, ceili(from.distance_to(to) / 0.2))
	for k in steps:
		if from.lerp(to, (k + 0.5) / steps).distance_to(c) < keep:
			inside += from.distance_to(to) / steps
	return inside


## Walking (where bot `id` at `at` goes instead of `to`): round a lone
## dummy's sweep, wait outside a gauntlet for its open stretch (where it
## stands), and step out of a sweep an arm is coming round.
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var list := dummies(course.layout())
	if list.is_empty() or not animals.has(id):
		return to
	var animal: String = animals[id]
	var room := GolfFuStrike.stat(animal, "radius") + Rules.GOLF_FU_MOOK_ARM_R + Rules.GOLF_FU_STRIKE_MARGIN
	var left := at.distance_to(to)
	var inside := -1
	for i in list.size():
		if at.distance_to((list[i] as Dictionary)["at"] as Vector2) < float((list[i] as Dictionary)["sweep"]) + room:
			inside = i
	var dir := at.direction_to(to) if left > 0.05 else Vector2.ZERO
	if inside < 0 and (dir == Vector2.ZERO or not _near_line(course, at, dir, left, room)):
		return to
	var walk := course.standard_walk()
	var step := Rules.GOLF_FU_BOT_STRIKER_STEP
	if left < 0.3:
		# Standing (by its ball, waiting): out of the way of an arm coming round.
		if _struck_at(course, room, at, Vector2.ZERO, 0.0, Rules.GOLF_FU_BOT_STRIKER_DUCK) >= 0:
			return at + _out(course, room, at, Vector2.ZERO) * step
		return to
	var until := minf(Rules.GOLF_FU_BOT_STRIKER_LOOK, left / walk + Rules.GOLF_FU_BOT_STRIKER_STAND)
	var i := _struck_at(course, room, at, dir * walk, left, until)
	if i < 0 or (inside >= 0 and _struck_at(course, room, at, dir * walk, left, left / walk) < 0):
		return to  # (already in: on, unless struck on the way; it ducks at its ball)
	var d: Dictionary = list[i]
	var c: Vector2 = d["at"]
	var keep := float(d["sweep"]) + room + 0.3
	if int(d["group"]) < 0 and to.distance_to(c) > keep and at.distance_to(c) > keep - 0.3:
		return at + _round(course, GolfFuStrike.stat(animal, "radius"), at, to, c, keep) * step
	if not _may_wait(course, id, course.clock):
		return to
	if inside < 0:
		return at  # wait here for the gap
	return at + _out(course, room, at, dir) * step


## The dummy (index) whose arm comes within `room` of a fighter at `at`
## walking at `vel` (m/s; it stops after `left` m) within `until` s, or -1.
## Only dummies whose sweep the walk passes are looked at.
func _struck_at(course: GolfFu, room: float, at: Vector2, vel: Vector2, left: float, until: float) -> int:
	var spec := course.layout()
	var list := dummies(spec)
	var dir := vel.normalized()
	var near: Array[int] = []
	for i in list.size():
		var c: Vector2 = (list[i] as Dictionary)["at"]
		if Geometry2D.get_closest_point_to_segment(c, at, at + dir * left).distance_to(c) < float((list[i] as Dictionary)["sweep"]) + room:
			near.append(i)
	if near.is_empty():
		return -1
	var t := 0.0
	while t <= until:
		var p := at + dir * minf(vel.length() * t, left)
		for i in near:
			var arm := nearest_arm(spec, i, p, course.clock + t)
			if not arm.is_empty() and float(arm[2]) < room:
				return i
		t += Rules.GOLF_FU_BOT_STRIKER_TICK
	return -1


## Out of the sweeps from `at` (a fighter caught inside one): back the way
## it came, straight out from the post, or back along the path, whichever
## is clear for longest and keeps it on the floor.
func _out(course: GolfFu, room: float, at: Vector2, dir: Vector2) -> Vector2:
	var spec := course.layout()
	var near := Vector2.INF
	for d: Dictionary in dummies(spec):
		if at.distance_to(d["at"] as Vector2) < at.distance_to(near):
			near = d["at"]
	var ways: Array[Vector2] = [near.direction_to(at)]
	if not dir.is_zero_approx():
		ways.push_front(-dir)
	var here := GolfFuPath.path_coords(spec, at)
	ways.append(at.direction_to(GolfFu.path_point(spec, here.x - 1.0, here.y)))
	var walk := course.standard_walk()
	var best := ways[0]
	var best_t := -1.0
	for way: Vector2 in ways:
		if GolfFuFloor.room(course, spec, at + way) < room:
			continue
		var hit := -1.0
		var t := 0.0
		while t <= Rules.GOLF_FU_BOT_STRIKER_DUCK * 2.0 and hit < 0.0:
			var p := at + way * walk * t
			for i in dummies(spec).size():
				var arm := nearest_arm(spec, i, p, course.clock + t)
				if not arm.is_empty() and float(arm[2]) < room:
					hit = t
			t += Rules.GOLF_FU_BOT_STRIKER_TICK
		var score := INF if hit < 0.0 else hit
		if score > best_t:
			best_t = score
			best = way
	return best


## The way from `at` past a sweep round c (keep m) toward `to`: on the
## side `to` lies (so it holds as the bot walks), unless that side has no
## floor where it passes the sweep.
func _round(course: GolfFu, radius: float, at: Vector2, to: Vector2, c: Vector2, keep: float) -> Vector2:
	var d := c - at
	var turn := asin(clampf(keep / maxf(d.length(), 0.001), 0.0, 1.0))
	var lean := d.cross(to - at)
	var first := 1.0 if lean >= 0.0 else -1.0
	var sides: Array[float] = [first, -first]
	for side: float in sides:
		var way := d.normalized().rotated(side * turn)
		var spot := c + way.rotated(side * PI / 2.0) * keep  # where it passes the sweep
		if GolfFuFloor.room(course, course.layout(), spot) >= radius:
			return way
	return d.normalized().rotated(sides[0] * turn)


## Each dummy's turn (what a Parry changed), for the client's view.
func to_array() -> Array:
	return [angle0.duplicate(), turned.duplicate(), spin.duplicate()]


func apply_array(view: Array) -> void:
	if view.size() < 3:
		return
	angle0.assign(view[0])
	turned.assign(view[1])
	spin.assign(view[2])
