class_name GolfFuCourts
extends GolfFuGimmick
## The Turning courtyard (docs/golf-fu-course.md), its simplest version: a
## fixed round floor (a disc floor piece, GolfFuFloor.disc) with a ring wall
## at its rim that turns once per Rules.GOLF_FU_COURT_TURN s, a pure
## function of the clock (its only state is who plays which animal, for the
## bots' putt timing). The ring has a gold and a plain door
## (GOLF_FU_COURT_DOOR m); the gates are where the path crosses the rim. The
## doors are set apart by the gates' angle plus GOLF_FU_COURT_CROSS s of
## turn, so whoever comes in by the gold door and walks straight over meets
## the plain door at the exit. The wall passes anything only where a door
## lines up with a gate: fighters are held on their side at any height
## (hold: no Ring-outs inside), balls bounce off it (after_roll) unless
## their centre is in a lined-up door.
## Hole data "courts": [[s, across, radius, phase, turn], ...]: the centre in
## path coordinates, the radius, how far into a turn it is at fight time 0
## (0..1) and which way it turns (as the view's rotation.y: -1 falling, the
## spec's default, or 1). Its look: arena_views/golf_fu/courts.gd.


## Fighter id -> animal (GolfFuStrike.note_animals), for the bots' putt timing.
var animals: Dictionary = {}


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	animals.clear()


func round_step(_course: GolfFu, sim: RoundSim) -> void:
	GolfFuStrike.note_animals(sim, animals)


## test_courts: a Leg into the courtyard, a bend at its middle, a Leg out.
static func test_holes() -> Dictionary:
	return {"test_courts": {"title": "Turning courtyard (test)", "tee": Vector2(-42, 0), "cup": Vector2(36, -16),
		"path": [Vector2(-46, 0), Vector2(0, 0), Vector2(40, -17.8)],
		"width": 3.0, "bend": 6.0, "heights": [0.0, 0.0, 0.0],
		"courts": [[46.0, 0.0, 11.0, 0.0, -1.0]]}}


## Each court resolved into spec["court_rings"]: [{"centre", "radius",
## "gates": [entry, exit] angles (rad, atan2(z, x)), "gate_half": [their
## half-angles], "doors": [gold, plain] angles on the ring at turn 0, "door_half",
## "phase", "turn": the view's sign, "piece": its disc}], and the disc into
## spec["floors"].
func resolve(spec: Dictionary) -> void:
	var rings := []
	var index := 0
	for entry: Array in spec.get("courts", []):
		var s := float(entry[0])
		var radius := float(entry[2])
		var centre := GolfFuPath.path_point(spec, s, float(entry[1]))
		var s_in := s
		while s_in > 0.0 and GolfFuPath.path_point(spec, s_in, 0.0).distance_to(centre) < radius:
			s_in -= Rules.GOLF_FU_COURT_STEP
		var s_out := s
		var length := GolfFuPath.path_length(spec)
		while s_out < length and GolfFuPath.path_point(spec, s_out, 0.0).distance_to(centre) < radius:
			s_out += Rules.GOLF_FU_COURT_STEP
		var g_in := (GolfFuPath.path_point(spec, s_in, 0.0) - centre).angle()
		var g_out := (GolfFuPath.path_point(spec, s_out, 0.0) - centre).angle()
		var turn := float(entry[4]) if entry.size() > 4 else -1.0
		var cross := TAU * Rules.GOLF_FU_COURT_CROSS / Rules.GOLF_FU_COURT_TURN
		var piece := GolfFuFloor.disc(spec, key, "court", centre, radius, true, s_in, s_out)
		piece["index"] = index
		(spec["floors"] as Array).append(piece)
		rings.append({"centre": centre, "radius": radius, "gates": [g_in, g_out],
			"gate_half": [asin(minf(1.0, GolfFuPath.width_at(spec, s_in) / radius)),
				asin(minf(1.0, GolfFuPath.width_at(spec, s_out) / radius))],
			"doors": [g_in, g_out - g_in + turn * cross + g_in],
			"door_half": asin(minf(1.0, Rules.GOLF_FU_COURT_DOOR * 0.5 / radius)),
			"phase": float(entry[3]) if entry.size() > 3 else 0.0, "turn": turn, "piece": piece, "s_in": s_in,
			"s_out": s_out})
		index += 1
	spec["court_rings"] = rings


## How far the ring has turned at time t (rad, in atan2(z, x) terms; the
## view's rotation.y is minus this).
static func ring_angle(ring: Dictionary, t: float) -> float:
	return -float(ring["turn"]) * TAU * (t / Rules.GOLF_FU_COURT_TURN + float(ring["phase"]))


## Door k's angle (rad) at time t.
static func door_angle(ring: Dictionary, k: int, t: float) -> float:
	return float((ring["doors"] as Array)[k]) + ring_angle(ring, t)


static func _off(a: float, b: float) -> float:
	return absf(angle_difference(a, b))


## The gate (0 entry, 1 exit) at this angle, or -1.
static func gate_at(ring: Dictionary, phi: float) -> int:
	for g in 2:
		if _off(phi, float(ring["gates"][g])) <= float(ring["gate_half"][g]):
			return g
	return -1


## Whether the wall lets things through at angle phi at time t: a door
## lined up with a gate there.
static func open_at(ring: Dictionary, phi: float, t: float) -> bool:
	if gate_at(ring, phi) < 0:
		return false
	for k in 2:
		if _off(phi, door_angle(ring, k, t)) <= float(ring["door_half"]):
			return true
	return false


## The door lined up with gate g at time t (its middle within the gate), or -1.
static func door_at_gate(ring: Dictionary, g: int, t: float) -> int:
	for k in 2:
		if _off(float(ring["gates"][g]), door_angle(ring, k, t)) <= float(ring["door_half"]):
			return k
	return -1


func hold(course: GolfFu, at: Vector2, _y: float, radius: float) -> Vector2:
	for ring: Dictionary in course.layout().get("court_rings", []):
		var centre: Vector2 = ring["centre"]
		var r := float(ring["radius"])
		var off := at - centre
		var d := off.length()
		if d <= r - radius or d >= r + Rules.GOLF_FU_COURT_DEPTH + radius or d < 0.0001:
			continue
		if open_at(ring, off.angle(), course.clock):
			continue
		var out := off / d
		if d < r + Rules.GOLF_FU_COURT_DEPTH * 0.5:
			return centre + out * (r - radius)
		return centre + out * (r + Rules.GOLF_FU_COURT_DEPTH + radius)
	return at


## A Smash landing against the ring (where it holds) stays in.
func keeps_smashed(course: GolfFu, pos: Vector3, radius: float) -> bool:
	for ring: Dictionary in course.layout().get("court_rings", []):
		var off := Vector2(pos.x, pos.z) - (ring["centre"] as Vector2)
		var r := float(ring["radius"])
		if absf(off.length() - r) < radius + Rules.GOLF_FU_SMASH_WALL_ROOM \
				and not open_at(ring, off.angle(), course.clock):
			return true
	return false


## A ball at the wall where no door lines up with a gate bounces off it.
func after_roll(course: GolfFu, sim: RoundSim, _id: int, shot: GongBall) -> void:
	var at := Vector2(shot.pos.x, shot.pos.z)
	var reach := Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_COURT_WALL
	for ring: Dictionary in course.layout().get("court_rings", []):
		var centre: Vector2 = ring["centre"]
		var r := float(ring["radius"])
		var off := at - centre
		var d := off.length()
		if absf(d - r) >= reach or d < 0.0001:
			continue
		if open_at(ring, off.angle(), course.clock):
			continue  # (its centre in a lined-up door: it may clip a post)
		var n := off / d
		var inside := d < r
		var place := centre + n * (r - reach if inside else r + reach)
		var v := Vector2(shot.vel.x, shot.vel.z)
		var into := v.dot(n) if inside else -v.dot(n)
		if into > 0.0:
			v -= n * v.dot(n) * (1.0 + Rules.GOLF_FU_COURT_BOUNCE)
			sim.events.append({"t": "golf_fu_courts_bump", "x": place.x, "z": place.y, "speed": into})
		shot.pos.x = place.x
		shot.pos.z = place.y
		shot.vel.x = v.x
		shot.vel.z = v.y


# --- Bots -----------------------------------------------------------------------

## Where a walk from `at` to `to` first crosses a court's rim, or INF.
static func _crossing(ring: Dictionary, at: Vector2, to: Vector2) -> Vector2:
	var centre: Vector2 = ring["centre"]
	var r := float(ring["radius"])
	var inside := at.distance_to(centre) < r
	var steps := maxi(1, ceili(at.distance_to(to) / Rules.GOLF_FU_COURT_STEP))
	for k in range(1, steps + 1):
		var p := at.lerp(to, float(k) / steps)
		if (p.distance_to(centre) < r) != inside:
			return p
	return Vector2.INF


## Bots through the wall: to the gate the walk crosses at, wait there on this
## side (GOLF_FU_COURT_BOT_WAIT m off the wall) until a door lines up, then
## straight through.
## A spot just past the wall while the bot's own ball is inside (a stand
## behind a ball resting against the wall, its line into the court) is no
## reason to go out and back in: the bot stands inside instead,
## GOLF_FU_COURT_BOT_INSIDE m off the wall.
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var t := course.clock
	for ring: Dictionary in course.layout().get("court_rings", []):
		var cross := _crossing(ring, at, to)
		if cross == Vector2.INF:
			continue
		var centre: Vector2 = ring["centre"]
		var r := float(ring["radius"])
		var d_to := to.distance_to(centre)
		var own := course.ball_for(id)
		var ball_in := own != null and Vector2(own.pos.x, own.pos.z).distance_to(centre) < r
		if ball_in and at.distance_to(centre) < r and d_to < r + Rules.GOLF_FU_COURT_DEPTH + Rules.GOLF_FU_COURT_BOT_WAIT:
			return centre + (to - centre) / d_to * (r - Rules.GOLF_FU_COURT_BOT_INSIDE)
		var phi := (cross - centre).angle()
		var g := gate_at(ring, phi)
		if g < 0:
			# Through the wall, not a gate (the fairway's corner reaches past
			# the ring): the gate ahead if going on along the path, else the
			# one behind (nearest by angle could be either, and flip).
			g = 1 if course.progress_at(to) > course.progress_at(at) else 0
		var way := Vector2.from_angle(float(ring["gates"][g]))
		var inside := at.distance_to(centre) < r
		var wait := centre + way * (r - Rules.GOLF_FU_COURT_BOT_WAIT if inside \
			else r + Rules.GOLF_FU_COURT_DEPTH + Rules.GOLF_FU_COURT_BOT_WAIT)
		var through := centre + way * (r + Rules.GOLF_FU_COURT_DEPTH + Rules.GOLF_FU_COURT_BOT_WAIT if inside \
			else r - Rules.GOLF_FU_COURT_BOT_WAIT)
		# On its way through already (past its waiting spot, toward the wall):
		# on while the door is there; else start only with time to cross.
		var going := absf(at.distance_to(centre) - r) < absf(wait.distance_to(centre) - r) - 0.3 \
			and _off((at - centre).angle(), float(ring["gates"][g])) < float(ring["gate_half"][g])
		var lined := door_at_gate(ring, g, t) >= 0
		if lined and (going or (at.distance_to(wait) < Rules.GOLF_FU_COURT_BOT_WAIT
				and door_at_gate(ring, g, t + Rules.GOLF_FU_COURT_BOT_WALK) >= 0)):
			return through
		return at if at.distance_to(wait) < 0.3 else wait
	return to


## Bots putt through a gate from within GOLF_FU_COURT_BOT_NEAR m only when a
## door will be lined up with it as the ball gets there (+-GOLF_FU_COURT_BOT_SLACK s).
## The ball's way there is reckoned from the bot's own animal and the shot's
## charge (GolfFuStrike.shot_speed and shot_delay).
func bot_shot(course: GolfFu, id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	return {"wait": true} if _hold(course, String(animals.get(id, "tiger")), ball, aim, charge) else {}


## Seconds from a bot's press until a ball `animal` strikes at `charge` has
## rolled `dist` m (INF if it stops first).
static func bot_arrival(animal: String, charge: float, dist: float) -> float:
	var v0 := GolfFuStrike.shot_speed(animal, charge)
	var left := v0 * v0 - 2.0 * Rules.GONG_BALL_FRICTION * dist
	if left < 0.0:
		return INF
	return GolfFuStrike.shot_delay(animal, charge) + (v0 - sqrt(left)) / Rules.GONG_BALL_FRICTION


func _hold(course: GolfFu, animal: String, ball: Vector2, aim: Vector2, charge: float) -> bool:
	for ring: Dictionary in course.layout().get("court_rings", []):
		var cross := _crossing(ring, ball, ball + aim.normalized() * Rules.GOLF_FU_COURT_BOT_LOOK)
		if cross == Vector2.INF:
			continue
		var centre: Vector2 = ring["centre"]
		var phi := (cross - centre).angle()
		if gate_at(ring, phi) < 0:
			return false  # into the wall whatever: no use waiting
		if ball.distance_to(cross) > Rules.GOLF_FU_COURT_BOT_NEAR:
			return false  # too far to time: it rolls up to the gate first
		# (it meets the wall's face, a ball's radius and the wall's half-thickness short of the rim)
		var face := ball.distance_to(cross) - Rules.GONG_BALL_RADIUS - Rules.GOLF_FU_COURT_WALL
		var arrive := bot_arrival(animal, charge, maxf(face, 0.0))
		if arrive == INF:
			return false  # stops short of the wall: no use waiting
		var when := course.clock + arrive
		for k: float in [-1.0, 0.0, 1.0]:
			if not open_at(ring, phi, when + k * Rules.GOLF_FU_COURT_BOT_SLACK):
				return true
		return false
	return false
