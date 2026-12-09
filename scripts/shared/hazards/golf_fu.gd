class_name GolfFu
extends GongGolf
## A race to the cup. Every fighter is active from kickoff and plays their own ball.

var balls: Dictionary = {}  ## fighter id -> GongBall
var slots: Dictionary = {}
var strokes: Dictionary = {}
var _skipping_cup: Dictionary = {}
var holed := false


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
		shot.id = -2 - slot  # outside player IDs, bot IDs and the Gong Golf ball's ID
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
	for obstacle: Vector3 in layout()["bumpers"]:
		var at := Vector2(obstacle.x, obstacle.y)
		var d := flat - at
		var limit := obstacle.z + radius
		if d.length_squared() < limit * limit:
			flat = at + (d.normalized() if not d.is_zero_approx() else Vector2.RIGHT) * limit
	return Vector3(flat.x, pos.y, flat.y)


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for obstacle: Vector3 in layout()["bumpers"]:
		var at := Vector2(obstacle.x, obstacle.y)
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_squared_to(at) < obstacle.z * obstacle.z:
			return true
	return false


func round_step(sim: RoundSim) -> void:
	var winner := RoundSim.NO_WINNER
	var first := INF
	var cup: Vector2 = layout()["cup"]
	for id: int in balls:
		var shot: GongBall = balls[id]
		shot.state_time += Rules.DT
		if shot.pinned:
			shot.pos = resolve_solid(shot.pos, Rules.GONG_BALL_RADIUS)
			_confine_ball(shot)
		else:
			var entry := _roll_ball_to_cup(sim, id, shot, cup)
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


func _roll_ball_to_cup(sim: RoundSim, id: int, shot: GongBall, cup: Vector2) -> float:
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
	for obstacle: Vector3 in layout()["bumpers"]:
		var at := Vector2(obstacle.x, obstacle.y)
		var delta := next - at
		var limit := obstacle.z + Rules.GONG_BALL_RADIUS
		if delta.length_squared() < limit * limit and velocity.dot(delta) < 0.0:
			var normal := delta.normalized() if not delta.is_zero_approx() else -velocity.normalized()
			velocity = velocity.bounce(normal) * Rules.GONG_WALL_BOUNCE
			next = at + normal * limit
			break
	shot.vel.y -= Rules.GRAVITY * Rules.DT
	shot.pos = Vector3(next.x, maxf(0.0, shot.pos.y + shot.vel.y * Rules.DT), next.y)
	if shot.pos.y <= 0.0:
		shot.vel.y = 0.0
		var drag := Rules.GONG_BALL_FRICTION
		for sand: Rect2 in layout()["sand"]:
			if sand.has_point(next):
				drag += Rules.GOLF_FU_SAND_DRAG
				break
		velocity = velocity.move_toward(Vector2.ZERO, drag * Rules.DT)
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
