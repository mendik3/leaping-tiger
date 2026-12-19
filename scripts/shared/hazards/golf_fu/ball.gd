class_name GolfFuBall
extends RefCounted
## How a Golf-Fu ball moves (docs/golf-fu-engine.md): rolling and flying on
## the floor (GolfFuFloor), bouncing off solids (GolfFuSolids) and rails,
## dropping into the cup, and the Dunk (a lost ball comes back to where its
## own fighter last struck it). Static functions on the hole's GolfFu, which
## keeps the balls and their state.


## One tick of a ball in play. Returns how far into the tick it dropped into
## the cup (seconds), or INF if it did not.
static func roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall, cup: Vector2, now: Array) -> float:
	var from := Vector2(shot.pos.x, shot.pos.z)
	var velocity := Vector2(shot.vel.x, shot.vel.z)
	var next := from + velocity * Rules.DT
	var over_cup := Geometry2D.get_closest_point_to_segment(cup, from, next).distance_to(cup) <= Rules.GOLF_FU_CUP_RADIUS
	if not over_cup:
		course._skipping_cup.erase(id)
	elif int(course.strokes[id]) > 0 and not course._skipping_cup.has(id) and shot.pos.y < Rules.PROP_CONTACT_HEIGHT:
		if velocity.length_squared() <= Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_SPEED:
			var dir := velocity.normalized()
			var offset := cup - from
			var across := offset.cross(dir)
			var reach := sqrt(maxf(0.0, Rules.GOLF_FU_CUP_RADIUS ** 2 - across * across))
			return maxf(0.0, offset.dot(dir) - reach) / maxf(velocity.length(), 0.001)
		course._skipping_cup[id] = true
		sim.events.append({"t": "golf_fu_lip", "x": cup.x, "z": cup.y})
	var bumped: Array = []
	var bump_speed := 0.0
	for solid: Array in now:
		var radius := float(solid[GolfFuSolids.RADIUS])
		# Lower than the ball's middle, or under it already: it rides on top instead.
		if float(solid[GolfFuSolids.TOP]) < shot.pos.y + Rules.GONG_BALL_RADIUS * 0.5 \
				or from.distance_squared_to(GolfFuSolids.core_point(solid, from)) < radius * radius:
			continue
		var at := GolfFuSolids.core_point(solid, next)
		var delta := next - at
		var limit := radius + Rules.GONG_BALL_RADIUS
		var moving: Vector2 = solid[GolfFuSolids.VELOCITY]
		var closing := velocity - moving
		if delta.length_squared() < limit * limit and closing.dot(delta) < 0.0:
			var normal := delta.normalized() if not delta.is_zero_approx() else -closing.normalized()
			velocity = moving + closing.bounce(normal) * GolfFuSolids.bounce_of(solid)
			next = at + normal * limit
			sim.events.append({"t": "golf_fu_bump", "x": next.x, "z": next.y})
			bumped = solid
			bump_speed = -closing.dot(normal)
			break
	# Height in the world frame: the floor plus the ball's height above it.
	# vel.y is the ball's own vertical speed in flight (0 while it rolls).
	var spec := course.layout()
	var clock := course.clock
	var h_from := course.floor_height(from)
	var h_next := course.floor_height(next)
	var lift := GolfFuFurniture.riser_under(spec, next, clock)
	# Off the floor (past a rail-less edge or a railless bridge's side) there
	# is no ground: it falls. A hole with rails all round keeps every ball on it.
	var open := bool(spec["void_edges"])
	var was_on := not open or course.on_floor(from, Rules.GOLF_FU_HALF.y)
	var floor_next := h_next + (0.0 if lift < 0 else GolfFuFurniture.riser_height(spec["risers"][lift], clock)) \
		if not open or course.on_floor(next, Rules.GOLF_FU_HALF.y) else -INF
	var under := GolfFuFurniture.riser_under(spec, from, clock)
	var floor_from := h_from + (0.0 if under < 0 else GolfFuFurniture.riser_height(spec["risers"][under], clock)) \
		if was_on else -INF
	var world_y := shot.pos.y + h_from
	var rolling := world_y <= floor_from + 0.001 and shot.vel.y <= 0.0
	var vy := shot.vel.y
	if rolling:
		var grad := course.floor_slope(from)
		velocity -= grad * (Rules.GRAVITY * Rules.GOLF_FU_ROLL / (1.0 + grad.length_squared())) * Rules.DT
		vy = velocity.dot(grad)  # following the ground
	vy -= Rules.GRAVITY * Rules.DT
	var y := world_y + vy * Rules.DT
	if y <= floor_next + (Rules.GOLF_FU_LAUNCH_GAP if rolling else 0.0):
		if not rolling and shot.vel.y < -Rules.GOLF_FU_LANDING_HARD:
			velocity *= Rules.GOLF_FU_LANDING_KEEP
			sim.events.append({"t": "golf_fu_land", "x": next.x, "z": next.y})
		y = floor_next
		shot.vel.y = 0.0
		if lift >= 0:
			var riser: Vector4 = spec["risers"][lift]
			var rise := (GolfFuFurniture.riser_height(riser, clock) - GolfFuFurniture.riser_height(riser, clock - Rules.DT)) / Rules.DT
			if rise > 0.0:
				# Rising under the ball: carry it up, push it off the top.
				shot.vel.y = rise * Rules.GOLF_FU_RISER_FLING
				var out := next - Vector2(riser.x, riser.y)
				out = out.normalized() if not out.is_zero_approx() else Vector2.RIGHT
				velocity += out * maxf(0.0, Rules.GOLF_FU_RISER_SHOVE - velocity.dot(out))
				if is_zero_approx(GolfFuFurniture.riser_height(riser, clock - 2.0 * Rules.DT)):
					sim.events.append({"t": "golf_fu_lift", "x": riser.x, "z": riser.y})
		var drag := Rules.GONG_BALL_FRICTION * course.ball_drag_mult(next) + course.ball_drag(next)
		if lift < 0 and GolfFuFurniture.in_sand(spec, next):
			drag += Rules.GOLF_FU_SAND_DRAG
		velocity = velocity.move_toward(Vector2.ZERO, maxf(0.0, drag) * Rules.DT)
	else:
		shot.vel.y = vy  # flying: off a crest, a kicker or a Riser
	shot.pos = Vector3(next.x, y - h_next, next.y)
	shot.vel.x = velocity.x
	shot.vel.z = velocity.y
	if not bumped.is_empty():
		course.bumped(sim, id, shot, bumped, bump_speed)
	confine(course, shot, was_on, sim, id)
	return INF


## The low rails (and walls) keep balls on the floor; fighters still cross
## a rail and fall. was_on: the ball started the tick over the floor (one
## the rail beyond it). A gimmick family may let it over a rail (rail_hit).
static func confine(course: GolfFu, shot: GongBall, was_on: bool, sim: RoundSim, id: int) -> void:
	var spec := course.layout()
	if not was_on:
		return
	if GolfFuPath.winds(spec):
		# Back across the edge of whichever part of the floor (the band or a
		# piece) it is most on, along its normal, if a rail runs there.
		var at := Vector2(shot.pos.x, shot.pos.z)
		var which := GolfFuFloor.region(course, spec, at)
		var limit := float(which[3]) - Rules.GONG_BALL_RADIUS
		if float(which[1]) >= Rules.GONG_BALL_RADIUS:
			return
		if not GolfFuFloor.railed_at(spec, which, at):
			return  # no rail here: it rolls on over the edge
		var near: Vector2 = which[2]
		var out := (at - near).normalized()
		if not course.rail_holds(sim, id, shot, out):
			return  # a family let it over (a ball in flight, a gong rail)
		at = near + out * limit
		shot.pos.x = at.x
		shot.pos.z = at.y
		var flat := Vector2(shot.vel.x, shot.vel.z)
		var into := flat.dot(out)
		if into > 0.0:
			flat -= out * into * (1.0 + Rules.GONG_WALL_BOUNCE)
			shot.vel.x = flat.x
			shot.vel.z = flat.y
		return
	var half := Rules.GOLF_FU_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	if absf(shot.pos.x) > half.x:
		var side := signf(shot.pos.x)
		shot.pos.x = side * half.x
		if shot.vel.x * side > 0.0:
			shot.vel.x *= -Rules.GONG_WALL_BOUNCE
	if absf(shot.pos.z) > half.y:
		var side := signf(shot.pos.z)
		shot.pos.z = side * half.y
		if shot.vel.z * side > 0.0:
			shot.vel.z *= -Rules.GONG_WALL_BOUNCE


## A ball is lost: it waits Rules.GOLF_FU_DUNK_TIME (falling on into the
## void, or sinking where it is), then comes back (while_lost).
static func dunk(course: GolfFu, sim: RoundSim, id: int, shot: GongBall, sinking: bool) -> void:
	course.lost[id] = [sim.fight_time, sinking]
	course.relocated(id)
	course._skipping_cup.erase(id)
	course.strokes[id] = int(course.strokes[id]) + Rules.GOLF_FU_DUNK_STROKES
	if sinking:
		shot.vel = Vector3.ZERO
	var at := Vector2(shot.pos.x, shot.pos.z)
	sim.events.append({"t": "golf_fu_dunk", "id": id, "x": at.x, "z": at.y,
		"y": shot.pos.y + course.floor_height(at), "void": not sinking})


static func while_lost(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	var entry: Array = course.lost[id]
	if sim.fight_time - float(entry[0]) >= Rules.GOLF_FU_DUNK_TIME - 0.0001:
		var spot: Vector2 = course.struck_from[id]
		# Out of a Riser or Slider standing there now (on the floor still).
		var clear := course.resolve_solid(course.resolve_solid(Vector3(spot.x, 0.0, spot.y), Rules.GONG_BALL_RADIUS), Rules.GONG_BALL_RADIUS)
		if course.on_floor(Vector2(clear.x, clear.z), Rules.GOLF_FU_HALF.y, Rules.GONG_BALL_RADIUS):
			spot = Vector2(clear.x, clear.z)
		shot.pos = Vector3(spot.x, 0.0, spot.y)
		shot.vel = Vector3.ZERO
		course.lost.erase(id)
		sim.events.append({"t": "golf_fu_return", "id": id, "x": spot.x, "z": spot.y, "reloc": true})
		return
	if bool(entry[1]):
		shot.pos.y -= Rules.GOLF_FU_DUNK_SINK * Rules.DT
	else:
		shot.vel.y -= Rules.GRAVITY * Rules.DT
		shot.pos += shot.vel * Rules.DT
