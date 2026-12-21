class_name GolfFuTide
extends GolfFuGimmick
## The River Festival's river, dragon boats and floating lanterns
## (docs/golf-fu-course.md, hole 6). The heightfield never changes; boats and
## lanterns are pure functions of the clock.
## - The river is always full and its current runs BACKWARD, toward the start
##   of the water (the upstream bank): a ball in it eases toward
##   Rules.GOLF_FU_TIDE_FLOW m/s back (no felt drag), a fighter in it wades
##   at GOLF_FU_WADE with no sprint and is pulled back at GOLF_FU_TIDE_PULL m/s
##   (fighter_drift, inside Fighter.step: faster than anyone wades). The water
##   is floor: nobody is rung out in it, everybody ends up back on the bank.
##   The boats are the only way across.
## - Dragon boats travel side by side (each its own across and phase). Each
##   waits docked at the upstream bank GOLF_FU_BOAT_WAIT s (its stern
##   GOLF_FU_BOAT_OVERLAP m up on the bank: step aboard dry), sounds its horn GOLF_FU_BOAT_HORN s before it leaves,
##   glides down at GOLF_FU_BOAT_SPEED m/s, waits GOLF_FU_BOAT_HOLD s at the
##   far dock tipping its load ashore (balls at once at GOLF_FU_BOAT_TIP m/s),
##   then goes out of sight under the dock GOLF_FU_BOAT_UNDER s and docks
##   upstream again. The last boat's length of the river is the landing (a
##   slipway): there a fighter, off a deck or on an arrived one, is pushed
##   ashore at GOLF_FU_BOAT_TIP_PUSH m/s instead of back.
##   A fighter on a deck goes with its boat; knocked off, it is in the
##   current.
## - A ball comes aboard when it rolls onto a docked boat's deck slower than
##   GOLF_FU_BOAT_TAKE m/s (played from the bank), or in its fighter's arms
##   (a carry zone over the bank and river); it rides to the far dock and is
##   tipped ashore. A faster one, or any ball meeting a sailing boat, bounces
##   off the hull into the current.
## - Floating lanterns: soft Bumpers for balls (GOLF_FU_LANTERN_BOUNCE)
##   drifting back with the current. Scenery for fighters.
## Hole data "tide": {"from": s (the upstream bank), "to": s (the far dock),
## "across": [from, to], "boats": [[across, phase s], ...], "lanterns":
## [[across, phase 0..1], ...]}.
## Events: golf_fu_tide_horn (boat k, 1.5 s before leaving), _depart, _arrive,
## _board, _ashore, _hull, _lantern. Its look: arena_views/golf_fu/tide.gd.

## Stages of a boat's trip (boat()[5]).
const DOCKED := 0
const SAILING := 1
const ARRIVED := 2
const UNDER := 3

## Fighter id -> [boat index, m along its deck from its middle, m across]:
## balls riding a boat, in the order they boarded.
var rides: Dictionary = {}
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}


## test_tide: a straight river Leg with the water over its middle, two
## boats side by side and five lanterns.
static func test_holes() -> Dictionary:
	return {"test_tide": {"title": "River and boats (test)", "tee": Vector2(-54, 0), "cup": Vector2(54, 0),
		"path": [Vector2(-60, 0), Vector2(60, 0)], "width": 6.0, "bend": 6.0, "heights": [0.0, 0.0],
		"tide": {"from": 30.0, "to": 90.0, "across": [-6.0, 6.0],
			"boats": [[-1.9, 0.0], [1.9, 0.0]],
			"lanterns": [[-3.5, 0.0], [3.0, 0.2], [-1.5, 0.4], [4.0, 0.6], [-4.5, 0.8]]}}}


static func _tide(spec: Dictionary) -> Dictionary:
	return spec.get("tide", {})


# --- The river ------------------------------------------------------------------

## Whether a spot is in the river.
static func in_zone(spec: Dictionary, at: Vector2) -> bool:
	var tide := _tide(spec)
	if tide.is_empty():
		return false
	var pc := GolfFuPath.path_coords(spec, at)
	var across: Array = tide["across"]
	return pc.x >= float(tide["from"]) and pc.x <= float(tide["to"]) \
		and pc.y >= minf(float(across[0]), float(across[1])) and pc.y <= maxf(float(across[0]), float(across[1]))


## Downstream here (unit, x z): toward the far dock. The current runs the
## other way.
static func downstream(spec: Dictionary, at: Vector2) -> Vector2:
	var s := float(GolfFuPath.path_nearest(spec, at)[1])
	return GolfFuPath.path_at(spec, s)[1]


## The current here (m/s, x z) for a ball: back toward the upstream bank.
static func current(spec: Dictionary, at: Vector2) -> Vector2:
	return -downstream(spec, at) * Rules.GOLF_FU_TIDE_FLOW


# --- Boats ----------------------------------------------------------------------

## Seconds a boat glides from the upstream bank to the far dock.
static func run_time(spec: Dictionary) -> float:
	var tide := _tide(spec)
	return (float(tide["to"]) - float(tide["from"]) - Rules.GOLF_FU_BOAT_LENGTH + Rules.GOLF_FU_BOAT_OVERLAP) \
		/ Rules.GOLF_FU_BOAT_SPEED


## A boat's whole trip (s): docked, gliding, at the far dock, under it.
static func loop(spec: Dictionary) -> float:
	return Rules.GOLF_FU_BOAT_WAIT + run_time(spec) + Rules.GOLF_FU_BOAT_HOLD + Rules.GOLF_FU_BOAT_UNDER


## Seconds into boat k's trip at time t.
static func trip(spec: Dictionary, k: int, t: float) -> float:
	var entry: Array = _tide(spec)["boats"][k]
	return fposmod(t + float(entry[1]), loop(spec))


## Boat k at time t: [deck afloat (docked, gliding or at the far dock), its
## middle (x, z), heading downstream (unit), path s, velocity (x, z), stage].
static func boat(spec: Dictionary, k: int, t: float) -> Array:
	var tide := _tide(spec)
	var entry: Array = tide["boats"][k]
	var u := trip(spec, k, t)
	var run := run_time(spec)
	var first := float(tide["from"]) + Rules.GOLF_FU_BOAT_LENGTH * 0.5 - Rules.GOLF_FU_BOAT_OVERLAP
	var stage := DOCKED
	var s := first
	if u >= Rules.GOLF_FU_BOAT_WAIT + run + Rules.GOLF_FU_BOAT_HOLD:
		stage = UNDER
	elif u >= Rules.GOLF_FU_BOAT_WAIT + run:
		stage = ARRIVED
		s = first + run * Rules.GOLF_FU_BOAT_SPEED
	elif u >= Rules.GOLF_FU_BOAT_WAIT:
		stage = SAILING
		s = first + (u - Rules.GOLF_FU_BOAT_WAIT) * Rules.GOLF_FU_BOAT_SPEED
	var at := GolfFuPath.path_point(spec, s, float(entry[0]))
	var heading: Vector2 = GolfFuPath.path_at(spec, s)[1]
	var vel := heading * Rules.GOLF_FU_BOAT_SPEED if stage == SAILING else Vector2.ZERO
	return [stage != UNDER, at, heading, s, vel, stage]


## Seconds until boat k leaves the upstream bank (0 unless docked there).
static func to_leave(spec: Dictionary, k: int, t: float) -> float:
	var u := trip(spec, k, t)
	return Rules.GOLF_FU_BOAT_WAIT - u if u < Rules.GOLF_FU_BOAT_WAIT else 0.0


static func boat_count(spec: Dictionary) -> int:
	return (_tide(spec).get("boats", []) as Array).size()


## This spot in boat k's frame (m along from its middle, m across), given
## its middle and heading.
static func _local(at: Vector2, middle: Vector2, heading: Vector2) -> Vector2:
	var off := at - middle
	return Vector2(off.dot(heading), off.dot(heading.orthogonal()))


## How fast the spot of boat k's deck under `at` moves at time t (m/s, x z):
## the deck is rigid, so round a bend its inner side is slower than its outer.
static func deck_velocity(spec: Dictionary, k: int, at: Vector2, t: float) -> Vector2:
	var now := boat(spec, k, t)
	if int(now[5]) != SAILING:
		return Vector2.ZERO
	var p := _local(at, now[1], now[2])
	var next := boat(spec, k, t + Rules.DT)
	var head: Vector2 = next[2]
	return ((next[1] as Vector2) + head * p.x + head.orthogonal() * p.y - at) / Rules.DT


## The afloat boat whose deck this spot is on at time t, or -1.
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

## Lantern j at time t (x, z), drifting back with the current.
static func lantern(spec: Dictionary, j: int, t: float) -> Vector2:
	var tide := _tide(spec)
	var entry: Array = tide["lanterns"][j]
	var run := float(tide["to"]) - float(tide["from"])
	var s := float(tide["to"]) - fposmod(t * Rules.GOLF_FU_TIDE_FLOW + float(entry[1]) * run, run)
	return GolfFuPath.path_point(spec, s, float(entry[0]))


static func lantern_count(spec: Dictionary) -> int:
	return (_tide(spec).get("lanterns", []) as Array).size()


# --- The Round ------------------------------------------------------------------

func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var t := sim.fight_time
	GolfFuStrike.note_animals(sim, animals)
	# The horn before a boat leaves, its leaving and its arrival.
	for k in boat_count(spec):
		var now := trip(spec, k, t)
		var before := trip(spec, k, t - Rules.DT)
		if before > now:
			continue  # it docked again this tick
		var marks := {"golf_fu_tide_horn": Rules.GOLF_FU_BOAT_WAIT - Rules.GOLF_FU_BOAT_HORN,
			"golf_fu_tide_depart": Rules.GOLF_FU_BOAT_WAIT, "golf_fu_tide_arrive": Rules.GOLF_FU_BOAT_WAIT + run_time(spec)}
		for kind: String in marks:
			if before < float(marks[kind]) and now >= float(marks[kind]):
				var b := boat(spec, k, t)
				var at: Vector2 = b[1]
				sim.events.append({"t": kind, "boat": k, "x": at.x, "z": at.y})
	# Fighter.step drifts a fighter walking, standing, Parrying or knocked
	# back; a Dodge's roll, a Flash Cut and a Swing's follow-through move
	# without drift, so the current pulls those here, and a deck carries them
	# along (every rollback peer runs this, ADR 0011): no Dodging up the river,
	# and a Swing on a sailing boat does not leave its fighter behind.
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or not (f.state in [Fighter.State.DODGE, Fighter.State.FLASH_CUT, Fighter.State.SWING]):
			continue
		var pull := fighter_drift(course, f.pos)
		if pull != Vector2.ZERO:
			f.pos.x += pull.x * Rules.DT
			f.pos.z += pull.y * Rules.DT
	for id: int in course.balls:
		var shot: GongBall = course.balls[id]
		if rides.has(id) and shot.pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y:
			rides.erase(id)  # picked up off the deck: in its fighter's arms now
		var at := Vector2(shot.pos.x, shot.pos.z)
		if rides.has(id) or course.is_lost(id) or shot.pos.y > 0.05 or not in_zone(spec, at):
			continue
		if deck_at(spec, at, t) >= 0:
			continue  # lying on a deck it did not board (struck there): no current under it
		var flow := current(spec, at)
		var v := Vector2(shot.vel.x, shot.vel.z)
		v += (flow - v) * minf(1.0, Rules.GOLF_FU_TIDE_GRIP * Rules.DT)
		shot.vel.x = v.x
		shot.vel.z = v.y


## A riding ball moves with its boat, and is tipped ashore at the far dock.
func ball_step(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not rides.has(id):
		return false
	var spec := course.layout()
	var ride: Array = rides[id]
	var b := boat(spec, int(ride[0]), sim.fight_time)
	var heading: Vector2 = b[2]
	if int(b[5]) >= ARRIVED:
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
	var vel: Vector2 = b[4]
	shot.pos = Vector3(at.x, 0.0, at.y)
	shot.vel = Vector3(vel.x, 0.0, vel.y)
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
		if int(b[5]) != DOCKED and int(b[5]) != SAILING:
			continue
		var heading: Vector2 = b[2]
		var p := _local(at, b[1], heading)
		var half := Vector2(Rules.GOLF_FU_BOAT_LENGTH * 0.5, Rules.GOLF_FU_BOAT_BEAM * 0.5)
		if absf(p.x) > half.x or absf(p.y) > half.y:
			continue
		var moving: Vector2 = b[4]
		var rel := v - moving
		# Aboard if it comes on a docked boat slow enough (from the bank);
		# a sailing boat shoulders balls aside.
		if int(b[5]) == DOCKED and rel.length() <= Rules.GOLF_FU_BOAT_TAKE:
			rides[id] = [k, p.x, p.y]
			shot.vel = Vector3(moving.x, 0.0, moving.y)
			sim.events.append({"t": "golf_fu_tide_board", "id": id, "boat": k, "x": at.x, "z": at.y})
			return
		# Off the hull, a Bumper: always out over its side (the bow shoulders
		# a ball aside rather than pushing it ahead), its speed against the
		# boat turned back.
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
		var limit := Rules.GOLF_FU_LANTERN_RADIUS + Rules.GONG_BALL_RADIUS
		var off := at - l
		if off.length() >= limit:
			continue
		var n := off.normalized() if not off.is_zero_approx() else -v.normalized()
		var drift := current(spec, l)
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


func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	return 0.0 if in_zone(course.layout(), at) else 1.0


## In the water (not on a deck, feet down).
func _wading(course: GolfFu, pos: Vector3) -> bool:
	var spec := course.layout()
	var at := Vector2(pos.x, pos.z)
	return in_zone(spec, at) and deck_at(spec, at, course.clock) < 0 and not _landing(spec, at)


func move_mult(course: GolfFu, pos: Vector3) -> float:
	return Rules.GOLF_FU_WADE if _wading(course, pos) else 1.0


func sprint_ok(course: GolfFu, _id: int, pos: Vector3) -> bool:
	return not _wading(course, pos)


## Whether a spot is on the landing: the last boat's length of the river
## before the far dock, its slipway (an arrived boat's deck lies over it).
## There the water pushes a fighter ashore instead of back.
static func _landing(spec: Dictionary, at: Vector2) -> bool:
	if not in_zone(spec, at):
		return false
	return GolfFuPath.path_coords(spec, at).x >= float(_tide(spec)["to"]) - Rules.GOLF_FU_BOAT_LENGTH


## On a deck, a fighter goes with its boat, and at the far dock it is tipped
## ashore; in the water the current pulls it back to the upstream bank.
func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	if pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y:
		return Vector2.ZERO
	var spec := course.layout()
	var at := Vector2(pos.x, pos.z)
	var k := deck_at(spec, at, course.clock)
	if k >= 0 and int(boat(spec, k, course.clock)[5]) != ARRIVED:
		return deck_velocity(spec, k, at, course.clock)
	if _landing(spec, at):
		return downstream(spec, at) * Rules.GOLF_FU_BOAT_TIP_PUSH
	if in_zone(spec, at):
		return -downstream(spec, at) * Rules.GOLF_FU_TIDE_PULL
	return Vector2.ZERO


# --- Bots ------------------------------------------------------------------------

## Whether a spot lies across the river from the upstream bank (on it, or
## past it): a bot going there must take a boat.
static func _across(spec: Dictionary, course: GolfFu, to: Vector2) -> bool:
	var tide := _tide(spec)
	return course.progress_at(to) > float(tide["from"]) - 0.01


## The docked boat (upstream) a bot should board now, or -1: the nearest one
## with at least `slack` s before it leaves.
static func _boardable(spec: Dictionary, at: Vector2, t: float, slack: float) -> int:
	var best := -1
	var near := INF
	for k in boat_count(spec):
		var b := boat(spec, k, t)
		if int(b[5]) != DOCKED or to_leave(spec, k, t) < slack:
			continue
		var d := at.distance_to(b[1] as Vector2)
		if d < near:
			near = d
			best = k
	return best


## Bots: a bot going across the river (its ball aboard, across or tipped
## ashore) boards a docked boat, lining up behind its stern on the bank
## first; aboard, it stays on the deck to the far dock; with no boat docked
## it waits on the bank. A bot whose ball is in the water waits on the bank
## for the current to bring it back.
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var goal := _bot_goal(course, id, at, to)
	# Standing where it means to be (a deck's middle, the bank): stand still,
	# not shuffle (which the brain would take for being stuck).
	return at if goal != to and at.distance_to(goal) < Rules.GOLF_FU_TIDE_BOT_THERE else goal


func _bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var spec := course.layout()
	if boat_count(spec) == 0:
		return to
	var t := course.clock
	var tide := _tide(spec)
	var from_s := float(tide["from"])
	var wait := GolfFuPath.path_point(spec, from_s - Rules.GOLF_FU_TIDE_BOT_BANK, 0.0)
	if _landing(spec, at) and (deck_at(spec, at, t) < 0 or int(boat(spec, deck_at(spec, at, t), t)[5]) == ARRIVED):
		# Off at the far dock: ashore first, straight up the slipway.
		var pc_land := GolfFuPath.path_coords(spec, at)
		return GolfFuPath.path_point(spec, float(tide["to"]) + Rules.GOLF_FU_TIDE_BOT_BANK, clampf(pc_land.y, -Rules.GOLF_FU_TIDE_BOT_SHORE_SPREAD, Rules.GOLF_FU_TIDE_BOT_SHORE_SPREAD))
	var k := deck_at(spec, at, t)
	if k >= 0:
		var b := boat(spec, k, t)
		var held := course.ball_for(id)
		var with_ball := (rides.has(id) and int(rides[id][0]) == k) or (held != null and held.pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y
			and Vector2(held.pos.x, held.pos.z).distance_to(at) < Rules.GOLF_FU_TIDE_BOT_HELD)  # riding, or in its arms
		if int(b[5]) != ARRIVED and (with_ball or _across(spec, course, to) and course.progress_at(to) > float(b[3]) + Rules.GOLF_FU_TIDE_BOT_STERN):
			return b[1]
		return to
	var shot := course.ball_for(id)
	var in_arms := shot != null and shot.pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y and Vector2(shot.pos.x, shot.pos.z).distance_to(at) < Rules.GOLF_FU_TIDE_BOT_HELD
	var s_at := course.progress_at(at)
	if in_arms and s_at >= float(tide["to"]) - Rules.GOLF_FU_BOAT_LENGTH \
			and s_at < float(tide["to"]) + Rules.GOLF_FU_TIDE_BOT_SET_DOWN and deck_at(spec, at, t) < 0:
		# Carried across: on up the dock, out of the carry zone, to set it down.
		return GolfFuPath.path_point(spec, float(tide["to"]) + Rules.GOLF_FU_TIDE_BOT_SET_DOWN + 0.5,
			clampf(GolfFuPath.path_coords(spec, at).y, -Rules.GOLF_FU_TIDE_BOT_SHORE_SPREAD,
			Rules.GOLF_FU_TIDE_BOT_SHORE_SPREAD))
	# Carrying its ball (it walked over it on the bank): take it aboard a
	# docked boat, or hold it where it is until one docks.
	var carrying := shot != null and shot.pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y and Vector2(shot.pos.x, shot.pos.z).distance_to(at) < Rules.GOLF_FU_TIDE_BOT_HELD \
		and course.progress_at(at) < float(tide["from"]) and course.progress_at(at) > float(tide["from"]) - Rules.GOLF_FU_TIDE_BOT_PUTT
	if not carrying and (not _across(spec, course, to) or course.progress_at(at) > float(tide["to"])):
		return to
	if carrying and _boardable(spec, at, t, Rules.GOLF_FU_TIDE_BOT_SLACK) < 0:
		return at
	if shot != null and not carrying and not rides.has(id) and in_zone(spec, Vector2(shot.pos.x, shot.pos.z)) \
			and shot.pos.y < 0.5 and deck_at(spec, Vector2(shot.pos.x, shot.pos.z), t) < 0:
		return wait  # its ball is in the current: it comes back to the bank
	var j := _boardable(spec, at, t, Rules.GOLF_FU_TIDE_BOT_SLACK)
	if rides.has(id):
		j = int(rides[id][0])  # with its ball, if it can
		if int(boat(spec, j, t)[5]) != DOCKED:
			return wait
	if j < 0:
		return wait
	var bj := boat(spec, j, t)
	var line := float(tide["boats"][j][0])
	var pc := GolfFuPath.path_coords(spec, at)
	if pc.x >= from_s - Rules.GOLF_FU_TIDE_BOT_STEP_ON or absf(pc.y - line) <= Rules.GOLF_FU_TIDE_BOT_LINE:
		return bj[1]
	return GolfFuPath.path_point(spec, from_s - Rules.GOLF_FU_TIDE_BOT_STERN, line)


## A bot's ball on the bank, the cup across the river: played onto a docked
## boat's deck (to arrive slower than GOLF_FU_BOAT_TAKE), with at least
## GOLF_FU_TIDE_BOT_PUTT_SLACK s before it leaves: a tap if one reaches, else
## a Swing just hard enough (the softest Swing of any animal still arrives
## slower than GOLF_FU_BOAT_TAKE). Else held until boats dock. A riding ball, or one in the
## current, is not played.
func bot_shot(course: GolfFu, id: int, ball: Vector2, _aim: Vector2, _charge: float) -> Dictionary:
	var spec := course.layout()
	if boat_count(spec) == 0:
		return {}
	var held := course.ball_for(id)
	if rides.has(id) or (held != null and held.pos.y > Rules.GOLF_FU_TIDE_CARRIED_Y):
		return {"wait": true}  # riding, or in its arms: carried aboard and ashore, not played
	var t := course.clock
	if in_zone(spec, ball) and deck_at(spec, ball, t) < 0:
		return {"wait": true}
	var tide := _tide(spec)
	var s := course.progress_at(ball)
	if s > float(tide["from"]) or s < float(tide["from"]) - Rules.GOLF_FU_TIDE_BOT_PUTT:
		return {}
	var j := _boardable(spec, ball, t, Rules.GOLF_FU_TIDE_BOT_PUTT_SLACK)
	if j < 0 or not animals.has(id):
		return {"wait": true}
	var b := boat(spec, j, t)
	# Into the stern, on the ball's side of the deck's middle.
	var line := float(tide["boats"][j][0])
	var side := clampf(GolfFuPath.path_coords(spec, ball).y - line, -Rules.GOLF_FU_TIDE_BOT_AIM_SIDE, Rules.GOLF_FU_TIDE_BOT_AIM_SIDE)
	var onto := GolfFuPath.path_point(spec, float(b[3]) - Rules.GOLF_FU_BOAT_LENGTH * 0.5 + Rules.GOLF_FU_TIDE_BOT_STERN, line + side)
	var d := ball.distance_to(onto)
	var aim := ball.direction_to(onto)
	var animal: String = animals[id]
	var drag := 2.0 * Rules.GONG_BALL_FRICTION * d
	var tap := GolfFuStrike.shot_speed(animal, 0.0)
	if tap * tap - drag > Rules.GOLF_FU_TIDE_BOT_ARRIVE * Rules.GOLF_FU_TIDE_BOT_ARRIVE:
		return {"aim": aim, "charge": 0.0}
	var want := sqrt(Rules.GOLF_FU_TIDE_BOT_ARRIVE * Rules.GOLF_FU_TIDE_BOT_ARRIVE + drag)
	return {"aim": aim, "charge": GolfFuStrike.legal_charge(animal, GolfFuStrike.shot_charge(animal, want))}


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	rides.clear()
	animals.clear()


func leave(id: int) -> void:
	rides.erase(id)
	animals.erase(id)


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
