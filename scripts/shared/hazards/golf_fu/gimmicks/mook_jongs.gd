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
## the line. Neighbours turn opposite ways, a sixth of a turn apart.
## Hole data "mook_jongs": [[s, across, sweep, spin], ...] for a lone dummy
## (spin +1 or -1, its first way round), [s, across, sweep, spin, group] for
## one in group `group` (0, 1, ...). Look: arena_views/golf_fu/mook_jongs.gd.
## State: each lone dummy's angle when it last turned round, when, and which
## way it turns now; each dummy's last strike on each fighter.

const ARMS := 3

## Lone dummies' turn: the angle at `turned` and the way it turns since
## (index by dummy; grouped ones keep the data's values, unused).
var angle0: Array[float] = []
var turned: Array[float] = []
var spin: Array[float] = []
## Per dummy: fighter id -> fight_time it last struck (or was Parried by) it.
var last_hit: Array[Dictionary] = []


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


## The resolved dummies: {at, s, sweep, spin, group, k} each, k its place in
## its group along the path (spec["mook_jongs_at"]).
func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("mook_jongs", []):
		var s := float(entry[0])
		out.append({"at": GolfFuPath.path_point(spec, s, float(entry[1])), "s": s, "sweep": float(entry[2]),
			"spin": signf(float(entry[3])) if float(entry[3]) != 0.0 else 1.0,
			"group": int(entry[4]) if entry.size() > 4 else -1, "k": 0})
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
		return float(d["spin"]) * rate() * t + int(d["k"]) * PI / 3.0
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
	var from := Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0 + int(d["k"]) * Rules.GOLF_FU_GAUNTLET_LAG
	return fposmod(t - from, Rules.GOLF_FU_GAUNTLET_CYCLE) < Rules.GOLF_FU_GAUNTLET_OPEN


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
		out.append(GolfFuSolids.disc(at, Rules.GOLF_FU_MOOK_POST, 1.8, Vector2.ZERO, key, i))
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
			var swing: Vector2 = arm[1]
			var out := (p - at).normalized() if not p.is_equal_approx(at) else swing.normalized()
			var dir := (swing.normalized() + out * 0.5).normalized()
			if GolfFuStrike.hit(sim, f, dir, Rules.GOLF_FU_MOOK_KNOCK, Rules.GOLF_FU_MOOK_DRAIN):
				last_hit[i][id] = t
				sim.events.append({"t": "golf_fu_mook_jongs_strike", "i": i, "id": id, "x": q.x, "z": q.y,
					"dx": dir.x, "dz": dir.y})


func leave(id: int) -> void:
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

## Whether a ball rolled from `ball` along `dir` at `speed` m/s, starting
## `delay` s from now, gets past every dummy: no arm meets it on the way, and
## it does not come to rest within a sweep (unless it drops first).
func clear_shot(course: GolfFu, ball: Vector2, dir: Vector2, speed: float, delay := 0.0) -> bool:
	var spec := course.layout()
	var list := dummies(spec)
	var near: Array[int] = []
	var far := ball + dir * (speed * speed / (2.0 * Rules.GONG_BALL_FRICTION * 0.2) + 1.0)
	for i in list.size():
		var d: Dictionary = list[i]
		var at: Vector2 = d["at"]
		if Geometry2D.get_closest_point_to_segment(at, ball, far).distance_to(at) < float(d["sweep"]) + Rules.GONG_BALL_RADIUS + 0.5:
			near.append(i)
	if near.is_empty():
		return true
	var cup := course.cup()
	var p := ball
	var v := speed
	var t := course.clock + delay
	var dt := Rules.DT * 2.0
	var touch := Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R + 0.3
	for step in int(6.0 / dt):
		for i in near:
			var arm := nearest_arm(spec, i, p, t)
			if not arm.is_empty() and float(arm[2]) < touch:
				return false
			if p.distance_to((list[i] as Dictionary)["at"]) < Rules.GOLF_FU_MOOK_POST + Rules.GONG_BALL_RADIUS + 0.1:
				return false  # into the post
		if v <= 0.05:
			break
		if p.distance_to(cup) < Rules.GOLF_FU_CUP_RADIUS and v <= Rules.GOLF_FU_CUP_SPEED:
			return true
		var drag := Rules.GONG_BALL_FRICTION * course.ball_drag_mult(p) + course.ball_drag(p)
		p += dir * v * dt
		v = maxf(0.0, v - maxf(0.0, drag) * dt)
		t += dt
	for i in near:
		var d: Dictionary = list[i]
		if p.distance_to(d["at"] as Vector2) < float(d["sweep"]) + Rules.GONG_BALL_RADIUS:
			return false  # at rest in a sweep: batted out again
	return true


func bot_shot(course: GolfFu, me: Fighter, ball: Vector2, dir: Vector2, speed: float) -> Dictionary:
	if dummies(course.layout()).is_empty():
		return {}
	var asked := speed
	var stage := _stage(course)
	if stage != Vector2.INF and ball.distance_to(stage) > 0.8 and ball.distance_to(stage) < 20.0 \
			and ball.direction_to(stage).dot(dir) > 0.995:
		# To the putting spot beside a cup the arms sweep: just reach it.
		var d := ball.distance_to(stage)
		asked = minf(sqrt(2.0 * Rules.GONG_BALL_FRICTION * course.ball_drag_mult(stage) * d) + 0.3,
			Rules.PROP_KICK_SPIN * sqrt(me.stat("power")) * 0.95)
	if _safe(course, me, ball, dir, asked):
		return {} if absf(asked - speed) < 0.6 else {"speed": asked}
	speed = asked
	var root := sqrt(me.stat("power"))
	var least := Rules.PROP_KICK_MIN * root
	var most := Rules.PROP_KICK_SPIN * root * 0.95
	var tries: Array[float] = []
	var cup := course.cup()
	var ahead := (cup - ball).dot(dir)
	if ahead > 0.0 and absf((cup - ball).cross(dir)) < Rules.GOLF_FU_CUP_RADIUS * 0.6:
		# A putt: as fast as still drops, so it spends least time under the arms.
		for arrive: float in [0.95, 0.85, 0.75, 0.65]:
			var va := Rules.GOLF_FU_CUP_SPEED * arrive
			tries.append(sqrt(va * va + 2.0 * Rules.GONG_BALL_FRICTION * course.ball_drag_mult(cup) * ahead))
	else:
		for mult: float in [0.9, 1.1, 0.8, 1.25, 1.4, 1.6]:
			tries.append(speed * mult)
	tries.push_front(speed)
	var worth := false  # whether waiting can help: some shot is clear later this cycle
	for k in tries.size():
		var v := tries[k] if k == 0 else clampf(tries[k], least, most)
		if k > 0 and _safe(course, me, ball, dir, v):
			return {"speed": v}
		var later := Rules.GOLF_FU_BOT_STRIKER_SLACK * 2.0
		while not worth and later < Rules.GOLF_FU_MOOK_TURN:
			worth = clear_shot(course, ball, dir, v, shot_delay(me, v) + later)
			later += 0.2
	return {"wait": true} if worth else {}


## A line from the ball across a lone dummy's sweep (never clear: its arms
## come round faster than a ball crosses its middle): play to beside it
## instead, on the side with more floor, where the ball can rest.
func bot_goal(course: GolfFu, _me: Fighter, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	var cup := course.cup()
	var from_s := course.progress_at(ball)
	var to_s := course.progress_at(goal)
	var group_goal := _beside_posts(course, ball, goal, from_s, to_s)
	if group_goal != goal:
		return group_goal
	for d: Dictionary in dummies(spec):
		if int(d["group"]) >= 0:
			continue
		var c: Vector2 = d["at"]
		var keep := float(d["sweep"]) + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_MOOK_ARM_R
		var ds := float(d["s"])
		if cup.distance_to(c) < keep and goal.distance_to(cup) < 1.0:
			# Its arms sweep over the cup: first to the putting spot (_stage),
			# then one timed putt (bot_shot waits for the gap).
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
			if room > best_room:
				best_room = room
				best = GolfFuPath.path_point(spec, ds + way * 0.5, clampf(off, -half, half))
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
	var lane := Rules.GOLF_FU_MOOK_POST + Rules.GONG_BALL_RADIUS + 0.6
	var way := 1.0 if to_s >= from_s else -1.0
	return GolfFuPath.path_point(spec, last + way * (Rules.GOLF_FU_GAUNTLET_BEYOND), side * lane)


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


## A shot clear even if it goes off a little early or late (a Swing's
## release is not exact): GOLF_FU_BOT_STRIKER_SLACK s either side.
func _safe(course: GolfFu, me: Fighter, ball: Vector2, dir: Vector2, speed: float) -> bool:
	var delay := shot_delay(me, speed)
	for off: float in [0.0, -Rules.GOLF_FU_BOT_STRIKER_SLACK, Rules.GOLF_FU_BOT_STRIKER_SLACK]:
		if not clear_shot(course, ball, dir, speed, maxf(0.0, delay + off)):
			return false
	return true


## Walking: round a lone dummy's sweep (on the side with more floor), and
## wait outside a gauntlet for its open stretch.
func bot_walk(course: GolfFu, me: Fighter, at: Vector2, to: Vector2, move: Vector2) -> Dictionary:
	var spec := course.layout()
	var list := dummies(spec)
	if list.is_empty():
		return {}
	var room := me.stat("radius") + Rules.GOLF_FU_MOOK_ARM_R + Rules.GOLF_FU_STRIKE_MARGIN
	var inside := false
	for d: Dictionary in list:
		if at.distance_to(d["at"] as Vector2) < float(d["sweep"]) + room:
			inside = true
	if move.is_zero_approx():
		# Standing (by its ball, waiting): out of the way of an arm coming round.
		if inside and _struck_at(course, me, at, Vector2.ZERO, 0.0, Rules.GOLF_FU_BOT_STRIKER_DUCK) >= 0:
			return {"move": _out(course, me, at, Vector2.ZERO)}
		return {}
	var dir := move.normalized()
	# On to `to`, then standing there for a shot: clear of every arm?
	var walk := me.walk_speed(course)
	var left := at.distance_to(to)
	var until := minf(Rules.GOLF_FU_BOT_STRIKER_LOOK, left / walk + Rules.GOLF_FU_BOT_STRIKER_STAND)
	var i := _struck_at(course, me, at, dir * walk, left, until)
	if i < 0 or (inside and _struck_at(course, me, at, dir * walk, left, left / walk) < 0):
		return {}  # (already in: on, unless struck on the way; it ducks at its ball)
	var d: Dictionary = list[i]
	var c: Vector2 = d["at"]
	var keep := float(d["sweep"]) + room + 0.3
	if int(d["group"]) < 0 and to.distance_to(c) > keep and at.distance_to(c) > keep - 0.3:
		return {"move": _round(course, me, at, c, keep)}
	if not inside:
		return {"hold": true}
	return {"hold": true, "move": _out(course, me, at, dir)}  # (a wait, stepping out)


## The dummy (index) whose arm reaches a fighter at `at` walking at `vel`
## (m/s; it stops after `left` m) within `until` s, or -1.
func _struck_at(course: GolfFu, me: Fighter, at: Vector2, vel: Vector2, left: float, until: float) -> int:
	var spec := course.layout()
	var list := dummies(spec)
	var room := me.stat("radius") + Rules.GOLF_FU_MOOK_ARM_R + Rules.GOLF_FU_STRIKE_MARGIN
	var dir := vel.normalized()
	var t := 0.0
	while t <= until:
		var p := at + dir * minf(vel.length() * t, left)
		for i in list.size():
			var arm := nearest_arm(spec, i, p, course.clock + t)
			if not arm.is_empty() and float(arm[2]) < room:
				return i
		t += Rules.DT
	return -1


## Out of the sweeps from `at` (a fighter caught inside one): back the way
## it came, or straight out from the post, whichever is clear for longest
## and keeps it on the floor.
func _out(course: GolfFu, me: Fighter, at: Vector2, dir: Vector2) -> Vector2:
	var spec := course.layout()
	var near := Vector2.INF
	for d: Dictionary in dummies(spec):
		if at.distance_to(d["at"] as Vector2) < at.distance_to(near):
			near = d["at"]
	var ways: Array[Vector2] = [near.direction_to(at)]
	if not dir.is_zero_approx():
		ways.push_front(-dir)
	var back := GolfFu.path_point(spec, GolfFuPath.path_coords(spec, at).x - 1.0, GolfFuPath.path_coords(spec, at).y)
	ways.append(at.direction_to(back))
	var walk := me.walk_speed(course)
	var best := ways[0]
	var best_t := -1.0
	for way: Vector2 in ways:
		if GolfFuFloor.room(course, spec, at + way * 1.0) < me.stat("radius") + 0.3:
			continue
		var hit := -1.0
		var t := 0.0
		while t <= Rules.GOLF_FU_BOT_STRIKER_DUCK * 2.0 and hit < 0.0:
			var p := at + way * walk * t
			for i in dummies(spec).size():
				var arm := nearest_arm(spec, i, p, course.clock + t)
				if not arm.is_empty() and float(arm[2]) < me.stat("radius") + Rules.GOLF_FU_MOOK_ARM_R + Rules.GOLF_FU_STRIKE_MARGIN:
					hit = t
			t += Rules.DT
		var score := INF if hit < 0.0 else hit
		if score > best_t:
			best_t = score
			best = way
	return best


## The way from `at` past a sweep round c (keep m), on the side with floor.
func _round(course: GolfFu, me: Fighter, at: Vector2, c: Vector2, keep: float) -> Vector2:
	var d := c - at
	var dist := d.length()
	var turn := asin(clampf(keep / maxf(dist, 0.001), 0.0, 1.0))
	var best := d.normalized().rotated(turn)
	var best_room := -INF
	for side: float in [1.0, -1.0]:
		var way := d.normalized().rotated(side * turn)
		var spot := c + way.rotated(side * PI / 2.0) * keep  # where it passes the sweep
		var r := GolfFuFloor.room(course, course.layout(), spot) - me.stat("radius")
		if r > best_room:
			best_room = r
			best = way
	return best


# --- The snapshot ---------------------------------------------------------------

func to_array() -> Array:
	return [angle0.duplicate(), turned.duplicate(), spin.duplicate()]


func apply_array(view: Array) -> void:
	if view.size() < 3:
		return
	angle0.assign(view[0])
	turned.assign(view[1])
	spin.assign(view[2])
