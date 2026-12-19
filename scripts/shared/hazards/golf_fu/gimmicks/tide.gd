class_name GolfFuTide
extends GolfFuGimmick
## The River Festival's tide, dragon boats and floating lanterns
## (docs/golf-fu-course.md), the spec's simplest version: the heightfield
## never changes, the tide only switches the zone's surface on the clock (the
## water rising is the view's), and boats and lanterns are pure functions of
## the clock.
## - Tide shallows: drained Rules.GOLF_FU_TIDE_DRAINED s (a muddy bed: sand
##   drag for balls), flooding GOLF_FU_TIDE_TURN s, flooded GOLF_FU_TIDE_FLOODED
##   s, draining again; flooded from half way up to half way down. Flooded,
##   a ball's speed eases toward GOLF_FU_TIDE_FLOW m/s downstream (no felt
##   drag) and fighters wade at GOLF_FU_WADE with no sprint. The shallows are
##   floor: nobody is rung out wading.
## - Dragon boats: GOLF_FU_BOAT_LENGTH x GOLF_FU_BOAT_BEAM decks gliding down
##   the zone at GOLF_FU_BOAT_SPEED m/s, GOLF_FU_BOAT_GAP s apart, then out of
##   sight under the dock back upstream. A ball on a deck slower than
##   GOLF_FU_BOAT_TAKE m/s against it, coming over its low open stern in the
##   flood, rides (ball_step) to the dock and is tipped ashore at
##   GOLF_FU_BOAT_TIP m/s; anything else bounces off the hull's side.
##   A fighter on a deck is drifted with it.
## - Floating lanterns: soft Bumpers for balls (GOLF_FU_LANTERN_BOUNCE)
##   drifting downstream with the flood, only while flooded. Scenery for
##   fighters.
## Hole data "tide": {"from": s, "to": s (downstream; the dock), "across":
## [from, to], "phase": s into the cycle at fight time 0, "boats": [[across,
## phase s], ...], "lanterns": [[across, phase 0..1], ...]}.
## Its look: arena_views/golf_fu/tide.gd.

## Fighter id -> [boat index, m along its deck from its middle, m across]:
## balls riding a boat, in the order they boarded.
var rides: Dictionary = {}


## test_tide: a straight river Leg with the tide over its middle, two
## boats and five lanterns.
static func test_holes() -> Dictionary:
	return {"test_tide": {"title": "Tide and boats (test)", "tee": Vector2(-54, 0), "cup": Vector2(54, 0),
		"path": [Vector2(-60, 0), Vector2(60, 0)], "width": 6.0, "bend": 6.0, "heights": [0.0, 0.0],
		"tide": {"from": 30.0, "to": 90.0, "across": [-6.0, 6.0], "phase": 0.0,
			"boats": [[0.0, 0.0], [0.0, 10.0]],
			"lanterns": [[-3.5, 0.0], [3.0, 0.2], [-1.5, 0.4], [4.0, 0.6], [-4.5, 0.8]]}}}


static func _tide(spec: Dictionary) -> Dictionary:
	return spec.get("tide", {})


# --- The tide -----------------------------------------------------------------

## The water's level at time t: 0 drained .. 1 flooded.
static func level(spec: Dictionary, t: float) -> float:
	var c := fposmod(t + float(_tide(spec).get("phase", 0.0)), Rules.GOLF_FU_TIDE_CYCLE)
	var up := Rules.GOLF_FU_TIDE_DRAINED
	var full := up + Rules.GOLF_FU_TIDE_TURN
	var down := full + Rules.GOLF_FU_TIDE_FLOODED
	if c < up:
		return 0.0
	if c < full:
		return (c - up) / Rules.GOLF_FU_TIDE_TURN
	if c < down:
		return 1.0
	return clampf(1.0 - (c - down) / Rules.GOLF_FU_TIDE_TURN, 0.0, 1.0)


## Whether it is flooded at time t (from half way up to half way down).
static func flooded(spec: Dictionary, t: float) -> bool:
	var c := fposmod(t + float(_tide(spec).get("phase", 0.0)), Rules.GOLF_FU_TIDE_CYCLE)
	var from := Rules.GOLF_FU_TIDE_DRAINED + Rules.GOLF_FU_TIDE_TURN * 0.5
	return c >= from and c < from + Rules.GOLF_FU_TIDE_TURN + Rules.GOLF_FU_TIDE_FLOODED


## Whether a spot is in the shallows.
static func in_zone(spec: Dictionary, at: Vector2) -> bool:
	var tide := _tide(spec)
	if tide.is_empty():
		return false
	var pc := GolfFuPath.path_coords(spec, at)
	var across: Array = tide["across"]
	return pc.x >= float(tide["from"]) and pc.x <= float(tide["to"]) \
		and pc.y >= minf(float(across[0]), float(across[1])) and pc.y <= maxf(float(across[0]), float(across[1]))


## Downstream here (unit, x z).
static func downstream(spec: Dictionary, at: Vector2) -> Vector2:
	var s := float(GolfFuPath.path_nearest(spec, at)[1])
	return GolfFuPath.path_at(spec, s)[1]


# --- Boats ----------------------------------------------------------------------

## The boats' loop (s): long enough for the run and for every boat in turn.
static func loop(spec: Dictionary) -> float:
	var tide := _tide(spec)
	var run := (float(tide["to"]) - float(tide["from"])) / Rules.GOLF_FU_BOAT_SPEED
	return maxf(run + Rules.GOLF_FU_BOAT_UNDER, Rules.GOLF_FU_BOAT_GAP * maxf(1.0, (tide.get("boats", []) as Array).size()))


## Boat k at time t: [on the water, its middle (x, z), heading (unit), path s].
static func boat(spec: Dictionary, k: int, t: float) -> Array:
	var tide := _tide(spec)
	var entry: Array = tide["boats"][k]
	var u := fposmod(t + float(entry[1]), loop(spec)) * Rules.GOLF_FU_BOAT_SPEED
	var from := float(tide["from"])
	var run := float(tide["to"]) - from - Rules.GOLF_FU_BOAT_LENGTH
	var s := from + Rules.GOLF_FU_BOAT_LENGTH * 0.5 + u
	var at := GolfFuPath.path_point(spec, s, float(entry[0]))
	return [u <= run, at, GolfFuPath.path_at(spec, s)[1], s]


static func boat_count(spec: Dictionary) -> int:
	return (_tide(spec).get("boats", []) as Array).size()


## This spot in boat k's frame (m along from its middle, m across), given
## its middle and heading.
static func _local(at: Vector2, middle: Vector2, heading: Vector2) -> Vector2:
	var off := at - middle
	return Vector2(off.dot(heading), off.dot(heading.orthogonal()))


## The boat on the water whose deck this spot is on at time t, or -1.
static func deck_at(spec: Dictionary, at: Vector2, t: float) -> int:
	for k in boat_count(spec):
		var b := boat(spec, k, t)
		if not bool(b[0]):
			continue
		var p := _local(at, b[1], b[2])
		if absf(p.x) <= Rules.GOLF_FU_BOAT_LENGTH * 0.5 and absf(p.y) <= Rules.GOLF_FU_BOAT_BEAM * 0.5:
			return k
	return -1


# --- Floating lanterns ---------------------------------------------------------

## Lantern j at time t (x, z), or INF while drained (they rise with the flood).
static func lantern(spec: Dictionary, j: int, t: float) -> Vector2:
	if not flooded(spec, t):
		return Vector2.INF
	var tide := _tide(spec)
	var entry: Array = tide["lanterns"][j]
	var run := float(tide["to"]) - float(tide["from"])
	var s := float(tide["from"]) + fposmod(t * Rules.GOLF_FU_TIDE_FLOW + float(entry[1]) * run, run)
	return GolfFuPath.path_point(spec, s, float(entry[0]))


static func lantern_count(spec: Dictionary) -> int:
	return (_tide(spec).get("lanterns", []) as Array).size()


# --- The Round ------------------------------------------------------------------

func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	if not flooded(spec, sim.fight_time):
		return
	for id: int in course.balls:
		var shot: GongBall = course.balls[id]
		var at := Vector2(shot.pos.x, shot.pos.z)
		if rides.has(id) or course.is_lost(id) or shot.pos.y > 0.05 or not in_zone(spec, at):
			continue
		var flow := downstream(spec, at) * Rules.GOLF_FU_TIDE_FLOW
		var v := Vector2(shot.vel.x, shot.vel.z)
		v += (flow - v) * minf(1.0, Rules.GOLF_FU_TIDE_GRIP * Rules.DT)
		shot.vel.x = v.x
		shot.vel.z = v.y


## A riding ball moves with its boat, and is tipped ashore at the dock.
func ball_step(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not rides.has(id):
		return false
	var spec := course.layout()
	var ride: Array = rides[id]
	var b := boat(spec, int(ride[0]), sim.fight_time)
	var heading: Vector2 = b[2]
	if not bool(b[0]):
		rides.erase(id)
		var tide := _tide(spec)
		# (Its deck offset is across the boat's left, orthogonal(); the path's
		# across is to the right: so minus, from the boat's own line.)
		var across := float(tide["boats"][int(ride[0])][0]) - float(ride[2])
		var shore := GolfFuPath.path_point(spec, float(tide["to"]) + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_BOAT_SHORE, across)
		var way: Vector2 = GolfFuPath.path_at(spec, float(tide["to"]))[1]
		shot.pos = Vector3(shore.x, 0.0, shore.y)
		shot.vel = Vector3(way.x, 0.0, way.y) * Rules.GOLF_FU_BOAT_TIP
		sim.events.append({"t": "golf_fu_tide_ashore", "id": id, "x": shore.x, "z": shore.y})
		return true
	var at := (b[1] as Vector2) + heading * float(ride[1]) + heading.orthogonal() * float(ride[2])
	shot.pos = Vector3(at.x, 0.0, at.y)
	shot.vel = Vector3(heading.x, 0.0, heading.y) * Rules.GOLF_FU_BOAT_SPEED
	return true


## Struck off the deck by its own fighter: it plays on from there.
func struck(_course: GolfFu, _sim: RoundSim, id: int, _shot: GongBall) -> void:
	rides.erase(id)


## Boarding a boat, bouncing off a hull or a lantern.
func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	if rides.has(id) or shot.pos.y > 0.05:
		return
	var spec := course.layout()
	var t := sim.fight_time
	var at := Vector2(shot.pos.x, shot.pos.z)
	var v := Vector2(shot.vel.x, shot.vel.z)
	for k in boat_count(spec):
		var b := boat(spec, k, t)
		if not bool(b[0]):
			continue
		var heading: Vector2 = b[2]
		var p := _local(at, b[1], heading)
		var half := Vector2(Rules.GOLF_FU_BOAT_LENGTH * 0.5, Rules.GOLF_FU_BOAT_BEAM * 0.5)
		if absf(p.x) > half.x or absf(p.y) > half.y:
			continue
		var moving := heading * Rules.GOLF_FU_BOAT_SPEED
		var rel := v - moving
		# Aboard only over the low open stern, in the flood (afloat at the
		# boat), coming from behind slower than GOLF_FU_BOAT_TAKE against it.
		if flooded(spec, t) and p.x < -half.x + Rules.GOLF_FU_BOAT_STERN and rel.dot(heading) >= 0.0 \
				and rel.length() <= Rules.GOLF_FU_BOAT_TAKE:
			rides[id] = [k, p.x, p.y]
			shot.vel = Vector3(moving.x, 0.0, moving.y)
			sim.events.append({"t": "golf_fu_tide_board", "id": id, "boat": k, "x": at.x, "z": at.y})
			return
		# Off the hull, a moving Bumper: always out over its side (the bow
		# shoulders a ball aside rather than pushing it ahead), its speed
		# against the boat turned back.
		var n := heading.orthogonal() * (signf(p.y) if not is_zero_approx(p.y) else 1.0)
		at += n * (half.y - absf(p.y) + Rules.GONG_BALL_RADIUS * 0.5)
		if rel.dot(n) < 0.0:
			rel = (rel - n * rel.dot(n) * 2.0) * Rules.GOLF_FU_BOAT_BOUNCE
		v = moving + rel
		_put(shot, at, v)
		sim.events.append({"t": "golf_fu_tide_hull", "boat": k, "x": at.x, "z": at.y})
		return
	for j in lantern_count(spec):
		var l := lantern(spec, j, t)
		if l == Vector2.INF:
			return
		var limit := Rules.GOLF_FU_LANTERN_RADIUS + Rules.GONG_BALL_RADIUS
		var off := at - l
		if off.length() >= limit:
			continue
		var n := off.normalized() if not off.is_zero_approx() else -v.normalized()
		var drift := downstream(spec, l) * Rules.GOLF_FU_TIDE_FLOW
		var rel := v - drift
		if rel.dot(n) < 0.0:
			rel = rel.bounce(n) * Rules.GOLF_FU_LANTERN_BOUNCE
		_put(shot, l + n * limit, drift + rel)
		sim.events.append({"t": "golf_fu_tide_lantern", "i": j, "x": l.x, "z": l.y})
		return


static func _put(shot: GongBall, at: Vector2, v: Vector2) -> void:
	shot.pos.x = at.x
	shot.pos.z = at.y
	shot.vel.x = v.x
	shot.vel.z = v.y


func ball_drag(course: GolfFu, at: Vector2) -> float:
	var spec := course.layout()
	if in_zone(spec, at) and not flooded(spec, course.clock):
		return Rules.GOLF_FU_SAND_DRAG
	return 0.0


func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	var spec := course.layout()
	return 0.0 if in_zone(spec, at) and flooded(spec, course.clock) else 1.0


## Wading in the flood (not on a boat).
func _wading(course: GolfFu, pos: Vector3) -> bool:
	var spec := course.layout()
	var at := Vector2(pos.x, pos.z)
	return flooded(spec, course.clock) and in_zone(spec, at) and deck_at(spec, at, course.clock) < 0


func move_mult(course: GolfFu, pos: Vector3) -> float:
	return Rules.GOLF_FU_WADE if _wading(course, pos) else 1.0


func sprint_ok(course: GolfFu, _id: int, pos: Vector3) -> bool:
	return not _wading(course, pos)


## A fighter on a deck goes with its boat.
func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	var spec := course.layout()
	var k := deck_at(spec, Vector2(pos.x, pos.z), course.clock)
	if k < 0 or pos.y > 0.5:
		return Vector2.ZERO
	return (boat(spec, k, course.clock)[2] as Vector2) * Rules.GOLF_FU_BOAT_SPEED


# --- Bots ------------------------------------------------------------------------

## Bots (River Festival's): drained, they walk the bed as anywhere. Flooded,
## one already aboard a boat on the water stays on its deck while the ride
## still takes it toward where it is going (by at least
## Rules.GOLF_FU_TIDE_BOT_RIDE m of path); one wading boards a boat (not
## behind it) whose middle is within GOLF_FU_TIDE_BOT_BOARD m, if the boat
## has that much ride on toward where it is going; else it wades.
func bot_goal(course: GolfFu, _id: int, at: Vector2, to: Vector2) -> Vector2:
	var spec := course.layout()
	var t := course.clock
	if boat_count(spec) == 0 or not flooded(spec, t):
		return to
	var goal_s := course.progress_at(to)
	var k := deck_at(spec, at, t)
	if k >= 0:
		var b := boat(spec, k, t)
		var dock := float(_tide(spec)["to"]) - Rules.GOLF_FU_BOAT_LENGTH * 0.5
		if minf(goal_s, dock) - float(b[3]) >= Rules.GOLF_FU_TIDE_BOT_RIDE:
			return b[1]
		return to
	if not in_zone(spec, at):
		return to
	var mine := course.progress_at(at)
	for j in boat_count(spec):
		var b := boat(spec, j, t)
		var middle: Vector2 = b[1]
		if bool(b[0]) and middle.distance_to(at) <= Rules.GOLF_FU_TIDE_BOT_BOARD \
				and float(b[3]) >= mine - Rules.GOLF_FU_BOAT_LENGTH * 0.5 \
				and goal_s - float(b[3]) >= Rules.GOLF_FU_TIDE_BOT_RIDE:
			return middle
	return to


## Flooded, a bot never putts into a boat on the water: it waits until no
## deck lies within GOLF_FU_TIDE_BOT_CLEAR m of the first
## GOLF_FU_TIDE_BOT_LOOK m of its line (a boat glides past in a second or two).
func bot_shot(course: GolfFu, _id: int, ball: Vector2, aim: Vector2, _charge: float) -> Dictionary:
	var spec := course.layout()
	var t := course.clock
	if boat_count(spec) == 0 or not flooded(spec, t) or aim.is_zero_approx():
		return {}
	var far := ball + aim.normalized() * Rules.GOLF_FU_TIDE_BOT_LOOK
	var reach := Vector2(Rules.GOLF_FU_BOAT_LENGTH * 0.5, Rules.GOLF_FU_BOAT_BEAM * 0.5).length() + Rules.GOLF_FU_TIDE_BOT_CLEAR
	for k in boat_count(spec):
		var b := boat(spec, k, t)
		if not bool(b[0]):
			continue
		var middle: Vector2 = b[1]
		if middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, ball, far)) <= reach:
			return {"wait": true}
	return {}


func leave(id: int) -> void:
	rides.erase(id)


func to_array() -> Array:
	var out := []
	for id: int in rides:
		out.append_array([id, int(rides[id][0]), float(rides[id][1]), float(rides[id][2])])
	return [out]


func apply_array(view: Array) -> void:
	rides.clear()
	if view.is_empty():
		return
	var flat: Array = view[0]
	for i in range(0, flat.size() - 3, 4):
		rides[int(flat[i])] = [int(flat[i + 1]), float(flat[i + 2]), float(flat[i + 3])]
