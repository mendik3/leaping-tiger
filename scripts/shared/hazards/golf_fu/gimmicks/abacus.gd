class_name GolfFuAbacus
extends GolfFuGimmick
## The giant abacus (docs/golf-fu-course.md, Jade Pavilion): rods across the
## path, each with beads (discs, radius from the data) that slide only along
## their rod. At the start every gap is too narrow for a ball or a fighter.
## A strike on a bead (a Swing, Combo hit or Shockwave sweeping it, a
## projectile stopping on it, or a fighter knocked into it) sets its speed to
## the strike's along-rod part times GOLF_FU_BEAD_SHOVE, up to
## GOLF_FU_BEAD_MAX; a ball hitting one nudges it (GOLF_FU_BEAD_NUDGE). Beads
## slow at GOLF_FU_BEAD_FRICTION, knock each other (equal masses, elastic) and
## stop at the rod's ends. Fighters can't push one by walking: beads are solid.
## Hole data "abacus": [[s, [bead across, ...], bead radius], ...], the rod
## across the floor's whole width at s, beads in order across it.
## Look: arena_views/golf_fu/abacus.gd. State: every bead's place along its
## rod and its speed (one list for all rods, in order), and each fighter's
## last pace (to tell a knock into a bead from a walk).

## Bead j's place along its rod (m from the rod's middle, + to the path's
## right) and its speed along it.
var bead_x: Array[float] = []
var bead_v: Array[float] = []
## Fighter id -> its (x, z) velocity at the end of the last tick.
var last_vel: Dictionary = {}
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}


## test_abacus: a straight hall with three rods of three beads (Jade
## Pavilion's numbers), every gap shut at the start.
static func test_holes() -> Dictionary:
	return {"test_abacus": {"title": "Giant abacus (test)",
		"path": [Vector2(-50, 0), Vector2(50, 0)], "width": 4.5, "bend": 8.0, "heights": [0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(90, 0)},
		"abacus": [[40.0, [-2.7, 0.0, 2.8], 1.0], [45.0, [-2.9, -0.1, 2.7], 1.0], [50.0, [-2.7, 0.1, 2.7], 1.0]]}}


## spec["abacus_rods"]: {s, centre, axis (unit, + across), head (unit, along
## the path), half, r, first (its first bead's index), count}; spec
## ["abacus_beads"]: {rod, x0} for every bead in order.
func resolve(spec: Dictionary) -> void:
	var rods: Array = []
	var beads: Array = []
	for entry: Array in spec.get("abacus", []):
		var s := float(entry[0])
		var centre := GolfFuPath.path_point(spec, s, 0.0)
		var axis := centre.direction_to(GolfFuPath.path_point(spec, s, 1.0))
		var xs: Array = (entry[1] as Array).duplicate()
		xs.sort()
		rods.append({"s": s, "centre": centre, "axis": axis, "head": Vector2(axis.y, -axis.x),
			"half": GolfFuPath.width_at(spec, s), "r": float(entry[2]), "first": beads.size(), "count": xs.size()})
		for x: Variant in xs:
			beads.append({"rod": rods.size() - 1, "x0": float(x)})
	# head: along the path, toward the cup (the axis is + to the right of it).
	for rod: Dictionary in rods:
		var ahead: Vector2 = GolfFuPath.path_at(spec, float(rod["s"]))[1]
		if (rod["head"] as Vector2).dot(ahead) < 0.0:
			rod["head"] = -(rod["head"] as Vector2)
	spec["abacus_rods"] = rods
	spec["abacus_beads"] = beads


static func rods(spec: Dictionary) -> Array:
	return spec.get("abacus_rods", [])


static func beads(spec: Dictionary) -> Array:
	return spec.get("abacus_beads", [])


func setup(course: GolfFu, _sim: RoundSim) -> void:
	bead_x.clear()
	bead_v.clear()
	last_vel.clear()
	animals.clear()
	for b: Dictionary in beads(course.layout()):
		bead_x.append(float(b["x0"]))
		bead_v.append(0.0)


## Bead j's place along its rod (the data's before any state).
func x_of(spec: Dictionary, j: int) -> float:
	return bead_x[j] if j < bead_x.size() else float((beads(spec)[j] as Dictionary)["x0"])


func v_of(j: int) -> float:
	return bead_v[j] if j < bead_v.size() else 0.0


func rod_of(spec: Dictionary, j: int) -> Dictionary:
	return rods(spec)[int((beads(spec)[j] as Dictionary)["rod"])]


## Where bead j's centre is (x, z).
func bead_at(spec: Dictionary, j: int) -> Vector2:
	var rod := rod_of(spec, j)
	return (rod["centre"] as Vector2) + (rod["axis"] as Vector2) * x_of(spec, j)


func solids(course: GolfFu, _t: float, out: Array) -> void:
	var spec := course.layout()
	for j in beads(spec).size():
		var rod := rod_of(spec, j)
		out.append(GolfFuSolids.disc(bead_at(spec, j), float(rod["r"]), Rules.GOLF_FU_BEAD_TOP,
			(rod["axis"] as Vector2) * v_of(j), key, j))


## Bead j struck with velocity `hit` (x, z): its speed is the along-rod part
## times GOLF_FU_BEAD_SHOVE, up to GOLF_FU_BEAD_MAX.
func shove(spec: Dictionary, sim: RoundSim, j: int, hit: Vector2, from: Vector2) -> void:
	var rod := rod_of(spec, j)
	var axis: Vector2 = rod["axis"]
	bead_v[j] = clampf(hit.dot(axis) * Rules.GOLF_FU_BEAD_SHOVE, -Rules.GOLF_FU_BEAD_MAX, Rules.GOLF_FU_BEAD_MAX)
	var c := bead_at(spec, j)
	var face := c + c.direction_to(from) * float(rod["r"])
	sim.events.append({"t": "golf_fu_abacus_shove", "j": j, "x": face.x, "z": face.y,
		"ax": axis.x * signf(bead_v[j]), "az": axis.y * signf(bead_v[j]), "power": absf(bead_v[j]) / Rules.GOLF_FU_BEAD_MAX})


func swept(course: GolfFu, sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		_cuts: int, skip: Dictionary) -> Dictionary:
	var spec := course.layout()
	var out := {}
	if by.pos.y > Rules.GOLF_FU_BEAD_TOP or bead_x.is_empty():
		return out
	var p := Vector2(by.pos.x, by.pos.z)
	var facing := by.facing.normalized() if not by.facing.is_zero_approx() else Vector2.RIGHT
	for j in beads(spec).size():
		if skip.has(j):
			continue
		var r := float(rod_of(spec, j)["r"])
		var d := bead_at(spec, j) - p
		var hit := false
		if width > 0.0:
			var along := d.dot(facing)
			hit = along >= -r and along <= reach + r and absf(d.cross(facing)) <= width + r
		elif d.length() - r <= reach:
			var spread := rad_to_deg(asin(clampf(r / maxf(d.length(), r), 0.0, 1.0)))
			hit = half_arc_deg >= 180.0 or rad_to_deg(absf(facing.angle_to(d))) <= half_arc_deg + spread
		if hit:
			shove(spec, sim, j, d.normalized() * Rules.GOLF_FU_BEAD_STRIKE, p)
			out[j] = true
	return out


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var count := beads(spec).size()
	if count == 0:
		return
	GolfFuStrike.note_animals(sim, animals)
	# A projectile that stopped on a bead (shoves add events: a copy).
	for ev: Dictionary in sim.events.duplicate():
		if String(ev["t"]) != "projectile_impact":
			continue
		var at := Vector2(float(ev["x"]), float(ev["z"]))
		for j in count:
			if bead_at(spec, j).distance_to(at) <= float(rod_of(spec, j)["r"]) + 0.5:
				shove(spec, sim, j, Vector2(float(ev.get("fx", 0.0)), float(ev.get("fz", 0.0))) * Rules.GOLF_FU_BEAD_STRIKE, at)
				break
	# A fighter knocked into a bead (its pace into it last tick; walking is too slow).
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var p := Vector2(f.pos.x, f.pos.z)
		if f.is_in() and f.pos.y <= Rules.GOLF_FU_BEAD_TOP and last_vel.has(id):
			var lv: Vector2 = last_vel[id]
			for j in count:
				var c := bead_at(spec, j)
				if p.distance_to(c) <= float(rod_of(spec, j)["r"]) + f.stat("radius") + Rules.GOLF_FU_STRIKE_MARGIN \
						and lv.dot(p.direction_to(c)) >= Rules.GOLF_FU_BEAD_KNOCK_MIN and f.state == Fighter.State.KNOCKBACK:
					shove(spec, sim, j, lv, p)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		last_vel[id] = Vector2(f.vel.x, f.vel.z)
	_slide(spec, sim)


## One tick of the beads: friction, slide, knocks between neighbours, ends.
func _slide(spec: Dictionary, sim: RoundSim) -> void:
	for j in bead_x.size():
		bead_v[j] = move_toward(bead_v[j], 0.0, Rules.GOLF_FU_BEAD_FRICTION * Rules.DT)
		bead_x[j] += bead_v[j] * Rules.DT
	for rod: Dictionary in rods(spec):
		var first := int(rod["first"])
		var n := int(rod["count"])
		var r := float(rod["r"])
		var lo := -float(rod["half"]) + r
		var hi := float(rod["half"]) - r
		# A fighter standing in an end gap: the end beads stop short of it (a
		# bead never shoves anyone off past the rod's end).
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.pos.y > Rules.GOLF_FU_BEAD_TOP:
				continue
			var rel := Vector2(f.pos.x, f.pos.z) - (rod["centre"] as Vector2)
			var x := rel.dot(rod["axis"])
			var radius := f.stat("radius")
			if absf(rel.dot(rod["head"])) > r + radius:
				continue
			if x < bead_x[first] and x - radius < -float(rod["half"]) + 2.0 * r:
				lo = maxf(lo, x + radius + r)
			elif x > bead_x[first + n - 1] and x + radius > float(rod["half"]) - 2.0 * r:
				hi = minf(hi, x - radius - r)
		if lo > hi:
			lo = (lo + hi) * 0.5
			hi = lo
		for pass_ in 3:
			for k in n - 1:
				var a := first + k
				var b := a + 1
				var gap := bead_x[b] - bead_x[a] - 2.0 * r
				if gap < 0.0:
					if bead_v[a] > bead_v[b]:
						var closing := bead_v[a] - bead_v[b]
						var keep := bead_v[a]
						bead_v[a] = bead_v[b]
						bead_v[b] = keep
						if closing >= Rules.GOLF_FU_BEAD_CLACK:
							var at := (rod["centre"] as Vector2) + (rod["axis"] as Vector2) * (bead_x[a] + r)
							sim.events.append({"t": "golf_fu_abacus_clack", "j": a, "x": at.x, "z": at.y,
								"ax": (rod["axis"] as Vector2).x, "az": (rod["axis"] as Vector2).y})
					bead_x[a] += gap * 0.5
					bead_x[b] -= gap * 0.5
			for k in n:
				var j := first + k
				if bead_x[j] < lo:
					bead_x[j] = lo
					bead_v[j] = 0.0  # a stop: it halts there
				elif bead_x[j] > hi:
					bead_x[j] = hi
					bead_v[j] = 0.0


## A ball into a bead nudges it at GOLF_FU_BEAD_NUDGE times its speed into it.
func ball_bumped(course: GolfFu, _sim: RoundSim, _id: int, shot: GongBall, solid: Array, speed: float) -> void:
	var spec := course.layout()
	var j := int(solid[GolfFuSolids.TAG])
	if j < 0 or j >= bead_v.size():
		return
	var dir := Vector2(shot.pos.x, shot.pos.z).direction_to(bead_at(spec, j))
	var axis: Vector2 = rod_of(spec, j)["axis"]
	bead_v[j] = clampf(bead_v[j] + dir.dot(axis) * speed * Rules.GOLF_FU_BEAD_NUDGE, -Rules.GOLF_FU_BEAD_MAX,
		Rules.GOLF_FU_BEAD_MAX)


func leave(id: int) -> void:
	last_vel.erase(id)
	animals.erase(id)


# --- Bots ---------------------------------------------------------------------

## The first rod a line from `from` along `dir` crosses where its beads leave
## no room for `room` m either side (a ball's or a fighter's), within `ahead`
## m: [rod index, across x where it crosses], or [].
func blocked_crossing(spec: Dictionary, from: Vector2, dir: Vector2, room: float, ahead: float) -> Array:
	var best: Array = []
	var best_u := INF
	var list := rods(spec)
	for i in list.size():
		var rod: Dictionary = list[i]
		var head: Vector2 = rod["head"]
		var into := dir.dot(head)
		if into <= 0.1:
			continue
		var u := ((rod["centre"] as Vector2) - from).dot(head) / into
		if u < 0.0 or u > ahead or u >= best_u:
			continue
		var x := (from + dir * u - (rod["centre"] as Vector2)).dot(rod["axis"])
		var shut := absf(x) > float(rod["half"]) - room
		for k in int(rod["count"]):
			shut = shut or absf(x - x_of(spec, int(rod["first"]) + k)) < float(rod["r"]) + room
		if shut:
			best = [i, x]
			best_u = u
		else:
			best_u = minf(best_u, u)  # an open rod first: that line goes through it
			best = []
	return best


## The widest gap along rod i (between beads, or a bead and an end):
## [its middle x, its width].
func widest_gap(spec: Dictionary, i: int) -> Array:
	var rod: Dictionary = rods(spec)[i]
	var r := float(rod["r"])
	var edge := -float(rod["half"])
	var best := [0.0, -INF]
	for k in int(rod["count"]) + 1:
		var next := float(rod["half"]) if k == int(rod["count"]) else x_of(spec, int(rod["first"]) + k) - r
		if next - edge > float(best[1]):
			best = [(edge + next) * 0.5, next - edge]
		if k < int(rod["count"]):
			edge = x_of(spec, int(rod["first"]) + k) + r
	return best


## The bead to shove to open rod i: every bead goes to the end it is
## nearer (the middle one of an odd count toward the side it already leans),
## so the free length gathers in one gap; the first, nearest the crossing x,
## not yet against its stop. [bead, unit push (x, z)], or [] (all home).
func _plan(spec: Dictionary, i: int, x: float) -> Array:
	var rod: Dictionary = rods(spec)[i]
	var first := int(rod["first"])
	var n := int(rod["count"])
	var r := float(rod["r"])
	var order: Array[int] = []
	for k in n:
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(x_of(spec, first + a) - x) < absf(x_of(spec, first + b) - x))
	for k in order:
		var side := -1.0 if k * 2 + 1 < n else (1.0 if k * 2 + 1 > n else (signf(x_of(spec, first + k)) if x_of(spec, first + k) != 0.0 else -1.0))
		var limit := -float(rod["half"]) if k == 0 else x_of(spec, first + k - 1) + r
		if side > 0.0:
			limit = float(rod["half"]) if k == n - 1 else x_of(spec, first + k + 1) - r
		if absf(limit - (x_of(spec, first + k) + side * r)) > 0.15:
			return [first + k, (rod["axis"] as Vector2) * side]
	return []


## A shot into a shut rod waits (the bot goes to open it: bot_goal and
## bot_swing).
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	var spec := course.layout()
	if rods(spec).is_empty() or not animals.has(id):
		return {}
	var room := maxf(Rules.GONG_BALL_RADIUS, GolfFuStrike.stat(animals[id], "radius")) + 0.15
	var crossing := blocked_crossing(spec, ball, aim, room, 14.0)
	if crossing.is_empty() or course.progress_at(ball) > float((rods(spec)[int(crossing[0])] as Dictionary)["s"]) - 0.2:
		return _short_of_rod(course, id, ball, aim, room, charge)
	# Only while there is something to do about it (_bot_plan), else it plays.
	return {"wait": true} if not _bot_plan(course, id).is_empty() else {}


## A shut rod further along the shot (within GOLF_FU_BEAD_BOT_LOOK m): a putt
## that would reach it is played softer, to stop GOLF_FU_BEAD_BOT_SHORT m
## short (a ball into the beads bounces back, far on lacquer); the bot then
## opens the rod from there.
func _short_of_rod(course: GolfFu, id: int, ball: Vector2, aim: Vector2, room: float, charge: float) -> Dictionary:
	var spec := course.layout()
	var far := blocked_crossing(spec, ball, aim, room, Rules.GOLF_FU_BEAD_BOT_LOOK)
	if far.is_empty():
		return {}
	var rod: Dictionary = rods(spec)[int(far[0])]
	if course.progress_at(ball) > float(rod["s"]) - 0.2:
		return {}
	var into := aim.dot(rod["head"])
	if into <= 0.1:
		return {}
	var u := ((rod["centre"] as Vector2) - ball).dot(rod["head"]) / into
	var stop := u - float(rod["r"]) - Rules.GOLF_FU_BEAD_BOT_SHORT
	if stop < 1.0:
		return {}
	var mid := ball + aim * stop * 0.5
	var decel := Rules.GONG_BALL_FRICTION * course.ball_drag_mult(mid) + course.ball_drag(mid)
	var speed := sqrt(2.0 * maxf(decel, 0.1) * stop)
	var animal := String(animals[id])
	if GolfFuStrike.shot_speed(animal, charge) <= speed:
		return {}
	return {"charge": GolfFuStrike.shot_charge(animal, speed)}


## What bot `id` does about the rod in front of its ball at rest: [] none;
## [spot, at, charge] stand at spot and Swing at `at` (its ball, through a
## gap the ball fits, at charge; or a bead to shove toward its end, a tap).
func _bot_plan(course: GolfFu, id: int) -> Array:
	var spec := course.layout()
	if rods(spec).is_empty() or not animals.has(id):
		return []
	var radius := GolfFuStrike.stat(animals[id], "radius")
	var room := maxf(Rules.GONG_BALL_RADIUS, radius) + 0.15
	var own := course.ball_for(id)
	if own == null or Vector2(own.vel.x, own.vel.z).length() > 0.3 or course.is_lost(id):
		return []
	var ball := Vector2(own.pos.x, own.pos.z)
	var shot := course.heading_at(ball)
	var crossing := blocked_crossing(spec, ball, shot, room, 14.0)
	if crossing.is_empty():
		return []
	var i := int(crossing[0])
	var rod: Dictionary = rods(spec)[i]
	if course.progress_at(ball) > float(rod["s"]) - 0.2:
		return []  # beyond the rod already: it can't be shoved from this side
	var gap := widest_gap(spec, i)
	if float(gap[1]) >= 2.0 * room + 0.2:
		var through := (rod["centre"] as Vector2) + (rod["axis"] as Vector2) * float(gap[0])
		var aim := ball.direction_to(through)
		var beyond := ball.distance_to(through) + 0.5
		if blocked_crossing(spec, ball, aim, room, beyond).is_empty():
			var stand := ball - aim * (Rules.GONG_BALL_RADIUS + radius + 0.15)
			if course.on_floor(stand, 0.0, radius):
				return [stand, ball, _charge(animals[id], ball.distance_to(through) + 10.0)]
	var plan := _plan(spec, i, float(crossing[1]))
	if plan.is_empty():
		return []
	var j := int(plan[0])
	var push: Vector2 = plan[1]
	var c := bead_at(spec, j)
	var keep := float(rod["r"]) + radius + 0.25
	var back := -(rod["head"] as Vector2)
	for slant: float in [PI / 4.0, PI / 6.0, PI / 3.0, PI * 0.42]:
		var spot := c - push * keep * cos(slant) + back * keep * sin(slant)
		if not course.on_floor(spot, 0.0, radius):
			continue
		var clear := true
		for k in beads(spec).size():
			if k != j and bead_at(spec, k).distance_to(spot) < float(rod_of(spec, k)["r"]) + radius + 0.05:
				clear = false
		if clear:
			return [spot, c, 0.0]
	return []


## Walking: to the spot to open the rod in front of its ball (_bot_plan).
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var plan := _bot_plan(course, id)
	if plan.is_empty():
		return to
	return at if at.distance_to(plan[0] as Vector2) < 0.35 else plan[0]


## At that spot, or near enough to reach it: the Swing (a tap at a bead, or
## its ball through the gap, from behind it within the Swing's arc).
func bot_swing(course: GolfFu, id: int, at: Vector2) -> Dictionary:
	var plan := _bot_plan(course, id)
	if plan.is_empty():
		return {}
	var target: Vector2 = plan[1]
	var spot: Vector2 = plan[0]
	var reach := GolfFuStrike.stat(animals[id], "reach")
	if float(plan[2]) > 0.0:
		# Its ball: let go along the planned line if the ball is in reach and in
		# front, in the arc's middle.
		var aim := spot.direction_to(target)
		var to_ball := target - at
		if at.distance_to(spot) < 0.4 or (to_ball.length() < reach + Rules.GONG_BALL_RADIUS - 0.12 \
				and absf(aim.angle_to(to_ball)) < deg_to_rad(Rules.SWING_ARC_DEG * 0.25)):
			return {"aim": aim, "charge": float(plan[2])}
		return {}
	if at.distance_to(spot) < 0.4 or at.distance_to(target) < reach * 0.8:
		return {"aim": at.direction_to(target)}
	return {}


## The Swing charge that rolls a ball `dist` m on the felt (kept out of the
## projectile's window), for this fighter.
static func _charge(animal: String, dist: float) -> float:
	var speed := sqrt(2.0 * Rules.GONG_BALL_FRICTION * dist)
	var c := (speed / sqrt(GolfFuStrike.stat(animal, "power")) - Rules.PROP_KICK_MIN) / (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN)
	c = clampf(c, 0.25, 0.95)
	if absf(c - Rules.PROJECTILE_CHARGE) < 0.15:
		c = Rules.PROJECTILE_CHARGE + 0.17
	return c


# --- The snapshot ---------------------------------------------------------------

func to_array() -> Array:
	return [bead_x.duplicate(), bead_v.duplicate()]


func apply_array(view: Array) -> void:
	if view.size() < 2:
		return
	bead_x.assign(view[0])
	bead_v.assign(view[1])
