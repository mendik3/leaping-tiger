class_name GolfFu
extends GongGolf
## A race to the cup. Every fighter is active from kickoff and plays their own ball.

var balls: Dictionary = {}  ## fighter id -> GongBall
var slots: Dictionary = {}
var strokes: Dictionary = {}
var _skipping_cup: Dictionary = {}
var holed := false
## fight_time at the last round_step: Risers and Sliders move on it, so the
## movement hooks stay pure functions of hazard state.
var clock := 0.0


func layout() -> Dictionary:
	return Rules.GOLF_FU_COURSES[arena_id]


func begin(sim: RoundSim) -> void:
	var tee: Vector2 = layout()["tee"]
	var cup: Vector2 = layout()["cup"]
	var count := sim.fighters.size()
	for id: int in sim.fighters:
		var slot := balls.size()
		var offset := (float(slot) - (count - 1) * 0.5) * Rules.GOLF_FU_TEE_SPACING
		var shot := GongBall.new()
		shot.id = -2 - slot  # outside player IDs, bot IDs and the Gongball's ball's ID
		shot.pos = Vector3(tee.x, 0, tee.y + offset)
		balls[id] = shot
		slots[id] = slot
		strokes[id] = 0
		var f: Fighter = sim.fighters[id]
		f.pos = spawn_near_ball(id, f.stat("radius"))
		f.facing = Vector2(f.pos.x, f.pos.z).direction_to(cup)


func ball_for(id: int) -> GongBall:
	return balls.get(id)


func ball_by_target(id: int) -> GongBall:
	for shot: GongBall in balls.values():
		if shot.id == id:
			return shot
	return null


func spawn_near_ball(id: int, radius: float) -> Vector3:
	var shot := ball_for(id)
	var at := Vector2(shot.pos.x, shot.pos.z)
	var cup: Vector2 = layout()["cup"]
	var behind := at - (at.direction_to(cup) if not at.is_equal_approx(cup) else Vector2.RIGHT) * 2.0
	var half := Rules.GOLF_FU_HALF - Vector2.ONE * (radius + 0.75)
	behind = behind.clamp(-half, half)
	return resolve_solid(Vector3(behind.x, 0, behind.y), radius)


func leave(id: int) -> void:
	balls.erase(id)
	_skipping_cup.erase(id)


func stroke(id: int) -> void:
	var shot := ball_for(id)
	if shot != null:
		strokes[id] = int(strokes[id]) + 1


func floor_radius(direction: Vector2, arena_radius: float) -> float:
	if direction.is_zero_approx():
		return arena_radius
	var x := INF if is_zero_approx(direction.x) else Rules.GOLF_FU_HALF.x / absf(direction.x)
	var z := INF if is_zero_approx(direction.y) else Rules.GOLF_FU_HALF.y / absf(direction.y)
	return minf(x, z)


func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	if absf(pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
		return pos
	var flat := Vector2(pos.x, pos.z)
	for solid: Array in solids(clock):
		if float(solid[2]) <= pos.y + Rules.GOLF_FU_RISER_STEP:
			continue
		var at: Vector2 = solid[0]
		var d := flat - at
		var limit := float(solid[1]) + radius
		if d.length_squared() < limit * limit:
			flat = at + (d.normalized() if not d.is_zero_approx() else Vector2.RIGHT) * limit
	return Vector3(flat.x, pos.y, flat.y)


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for solid: Array in solids(clock):
		if float(solid[2]) < Rules.GOLF_FU_BLOCK_HEIGHT:
			continue
		var at: Vector2 = solid[0]
		var r := float(solid[1])
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_squared_to(at) < r * r:
			return true
	return false


# --- Terrain ------------------------------------------------------------------

## The course's ground height at this spot (spec: a GOLF_FU_COURSES entry).
## Fighters stand on the simulation's flat floor; this is the height they are
## drawn at, and the real ground balls roll on.
static func terrain_at(spec: Dictionary, at: Vector2) -> float:
	var h := float(spec.get("base", 0.0))
	for slope: Vector3 in spec.get("slopes", []):
		h += slope.z * clampf((at.x - slope.x) / (slope.y - slope.x), 0.0, 1.0)
	for mound: Vector4 in spec.get("mounds", []):
		var d := at.distance_to(Vector2(mound.x, mound.y))
		if d < mound.z:
			h += mound.w * 0.5 * (1.0 + cos(PI * d / mound.z))
	return h


## The ground's gradient here: rise per metre along x and z.
static func terrain_slope(spec: Dictionary, at: Vector2) -> Vector2:
	var g := Vector2.ZERO
	for slope: Vector3 in spec.get("slopes", []):
		if at.x > slope.x and at.x < slope.y:
			g.x += slope.z / (slope.y - slope.x)
	for mound: Vector4 in spec.get("mounds", []):
		var off := at - Vector2(mound.x, mound.y)
		var d := off.length()
		if d < mound.z and d > 0.0001:
			g += off / d * (-mound.w * 0.5 * PI / mound.z * sin(PI * d / mound.z))
	return g


func ground_height(pos: Vector3) -> float:
	return terrain_at(layout(), Vector2(pos.x, pos.z))


## A slope drifts fighters downhill (Hazard.drift), past a little grip.
func drift(pos: Vector3) -> Vector2:
	var g := terrain_slope(layout(), Vector2(pos.x, pos.z))
	var steep := g.length()
	if steep <= Rules.GOLF_FU_SLOPE_GRIP:
		return Vector2.ZERO
	return -g / steep * (steep - Rules.GOLF_FU_SLOPE_GRIP) * Rules.GOLF_FU_SLOPE_DRIFT


# --- Moving obstacles ---------------------------------------------------------

## How high this Riser stands at time t: 0 is sunk flush with the fairway. It
## comes up speeding (so a ball on top flies), stands, eases down and waits.
static func riser_height(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var stand := Rules.GOLF_FU_RISER_RISE + Rules.GOLF_FU_RISER_STAND
	if u < Rules.GOLF_FU_RISER_RISE:
		var k := u / Rules.GOLF_FU_RISER_RISE
		return Rules.GOLF_FU_RISER_HEIGHT * k * k
	if u < stand:
		return Rules.GOLF_FU_RISER_HEIGHT
	if u < stand + Rules.GOLF_FU_RISER_SINK:
		return Rules.GOLF_FU_RISER_HEIGHT * (1.0 - smoothstep(0.0, 1.0, (u - stand) / Rules.GOLF_FU_RISER_SINK))
	return 0.0


## 0 to 1 over the GOLF_FU_RISER_WARN seconds before a Riser comes up, else 0.
## Only for the client's warning glow.
static func riser_warning(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var start := Rules.GOLF_FU_RISER_PERIOD - Rules.GOLF_FU_RISER_WARN
	return clampf((u - start) / Rules.GOLF_FU_RISER_WARN, 0.0, 1.0)


## Where a Slider ([from, to, radius, period, phase]) is at time t.
static func slider_at(slider: Array, t: float) -> Vector2:
	var k := 0.5 - 0.5 * cos(TAU * (t + float(slider[4])) / float(slider[3]))
	return (slider[0] as Vector2).lerp(slider[1] as Vector2, k)


static func slider_velocity(slider: Array, t: float) -> Vector2:
	var period := float(slider[3])
	var speed := 0.5 * sin(TAU * (t + float(slider[4])) / period) * TAU / period
	return ((slider[1] as Vector2) - (slider[0] as Vector2)) * speed


## Everything solid on the course at time t, as [centre, radius, top height,
## velocity]: the fixed bumpers (as tall as anything gets), the Sliders and the
## Risers at their current height (a sunk one has top 0).
func solids(t: float) -> Array:
	var out := []
	var spec := layout()
	for obstacle: Vector3 in spec["bumpers"]:
		out.append([Vector2(obstacle.x, obstacle.y), obstacle.z, INF, Vector2.ZERO])
	for slider: Array in spec["sliders"]:
		out.append([slider_at(slider, t), float(slider[2]), Rules.GOLF_FU_SLIDER_HEIGHT, slider_velocity(slider, t)])
	for riser: Vector4 in spec["risers"]:
		out.append([Vector2(riser.x, riser.y), riser.z, riser_height(riser, t), Vector2.ZERO])
	return out


## The index of the highest Riser whose top covers this spot at time t, or -1.
func riser_under(at: Vector2, t: float) -> int:
	var best := -1
	var best_height := 0.0
	var risers: Array = layout()["risers"]
	for i in risers.size():
		var riser: Vector4 = risers[i]
		var height := riser_height(riser, t)
		if height > best_height and at.distance_squared_to(Vector2(riser.x, riser.y)) < riser.z * riser.z:
			best = i
			best_height = height
	return best


func round_step(sim: RoundSim) -> void:
	var winner := RoundSim.NO_WINNER
	var first := INF
	var cup: Vector2 = layout()["cup"]
	clock = sim.fight_time
	var now := solids(clock)
	for id: int in balls:
		var shot: GongBall = balls[id]
		shot.state_time += Rules.DT
		if shot.pinned:
			shot.pos = resolve_solid(shot.pos, Rules.GONG_BALL_RADIUS)
			_confine_ball(shot)
		else:
			var entry := _roll_ball_to_cup(sim, id, shot, cup, now)
			if entry < first:
				first = entry
				winner = id
		shot.pinned = false
		shot.hit_this_tick = false
	if winner != RoundSim.NO_WINNER:
		var shot := ball_for(winner)
		shot.pos = Vector3(cup.x, 0.0, cup.y)
		shot.vel = Vector3.ZERO
		holed = true
		sim.events.append({"t": "golf_fu_cup", "id": winner, "strokes": strokes[winner], "holed": true})
		sim.finish_hole(winner)
	elif sim.fight_time >= Rules.GOLF_FU_TIME_LIMIT:
		var best := INF
		for id: int in balls:
			var shot := ball_for(id)
			var distance := Vector2(shot.pos.x, shot.pos.z).distance_squared_to(cup)
			if distance < best:
				best = distance
				winner = id
		sim.finish_hole(winner)


func _roll_ball_to_cup(sim: RoundSim, id: int, shot: GongBall, cup: Vector2, now: Array) -> float:
	var from := Vector2(shot.pos.x, shot.pos.z)
	var velocity := Vector2(shot.vel.x, shot.vel.z)
	var next := from + velocity * Rules.DT
	var over_cup := Geometry2D.get_closest_point_to_segment(cup, from, next).distance_to(cup) <= Rules.GOLF_FU_CUP_RADIUS
	if not over_cup:
		_skipping_cup.erase(id)
	elif int(strokes[id]) > 0 and not _skipping_cup.has(id) and shot.pos.y < Rules.PROP_CONTACT_HEIGHT:
		if velocity.length_squared() <= Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_CUP_SPEED:
			var dir := velocity.normalized()
			var offset := cup - from
			var across := offset.cross(dir)
			var reach := sqrt(maxf(0.0, Rules.GOLF_FU_CUP_RADIUS ** 2 - across * across))
			return maxf(0.0, offset.dot(dir) - reach) / maxf(velocity.length(), 0.001)
		_skipping_cup[id] = true
		sim.events.append({"t": "golf_fu_lip", "x": cup.x, "z": cup.y})
	for solid: Array in now:
		var at: Vector2 = solid[0]
		var radius := float(solid[1])
		# Lower than the ball's middle, or under it already: it rides on top instead.
		if float(solid[2]) < shot.pos.y + Rules.GONG_BALL_RADIUS * 0.5 or from.distance_squared_to(at) < radius * radius:
			continue
		var delta := next - at
		var limit := radius + Rules.GONG_BALL_RADIUS
		var moving: Vector2 = solid[3]
		var closing := velocity - moving
		if delta.length_squared() < limit * limit and closing.dot(delta) < 0.0:
			var normal := delta.normalized() if not delta.is_zero_approx() else -closing.normalized()
			velocity = moving + closing.bounce(normal) * Rules.GONG_WALL_BOUNCE
			next = at + normal * limit
			sim.events.append({"t": "golf_fu_bump", "x": next.x, "z": next.y})
			break
	# Height in the world frame: the terrain plus the ball's height above it.
	# vel.y is the ball's own vertical speed in flight (0 while it rolls).
	var spec := layout()
	var h_from := terrain_at(spec, from)
	var h_next := terrain_at(spec, next)
	var lift := riser_under(next, clock)
	var floor_next := h_next + (0.0 if lift < 0 else riser_height(spec["risers"][lift], clock))
	var under := riser_under(from, clock)
	var floor_from := h_from + (0.0 if under < 0 else riser_height(spec["risers"][under], clock))
	var world_y := shot.pos.y + h_from
	var rolling := world_y <= floor_from + 0.001 and shot.vel.y <= 0.0
	var vy := shot.vel.y
	if rolling:
		var grad := terrain_slope(spec, from)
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
			var rise := (riser_height(riser, clock) - riser_height(riser, clock - Rules.DT)) / Rules.DT
			if rise > 0.0:
				# Rising under the ball: carry it up, push it off the top.
				shot.vel.y = rise * Rules.GOLF_FU_RISER_FLING
				var out := next - Vector2(riser.x, riser.y)
				out = out.normalized() if not out.is_zero_approx() else Vector2.RIGHT
				velocity += out * maxf(0.0, Rules.GOLF_FU_RISER_SHOVE - velocity.dot(out))
				if is_zero_approx(riser_height(riser, clock - 2.0 * Rules.DT)):
					sim.events.append({"t": "golf_fu_lift", "x": riser.x, "z": riser.y})
		var drag := Rules.GONG_BALL_FRICTION
		for sand: Rect2 in spec["sand"]:
			if lift < 0 and sand.has_point(next):
				drag += Rules.GOLF_FU_SAND_DRAG
				break
		velocity = velocity.move_toward(Vector2.ZERO, drag * Rules.DT)
	else:
		shot.vel.y = vy  # flying: off a crest, a kicker or a Riser
	shot.pos = Vector3(next.x, y - h_next, next.y)
	shot.vel.x = velocity.x
	shot.vel.z = velocity.y
	_confine_ball(shot)
	return INF


## The low rail contains balls. Fighters still cross the edge and fall.
func _confine_ball(shot: GongBall) -> void:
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


func to_array() -> Array:
	var view := []
	for id: int in balls:
		var shot := ball_for(id)
		view.append([id, slots[id], shot.pos.x, shot.pos.y, shot.pos.z])
	return view


func apply_array(view: Array) -> void:
	var seen := {}
	for entry: Array in view:
		var id := int(entry[0])
		seen[id] = true
		if not balls.has(id):
			balls[id] = GongBall.new()
		slots[id] = int(entry[1])
		var shot := ball_for(id)
		shot.id = -2 - int(slots[id])
		shot.pos = Vector3(entry[2], entry[3], entry[4])
	for id: int in balls.keys():
		if not seen.has(id):
			balls.erase(id)
