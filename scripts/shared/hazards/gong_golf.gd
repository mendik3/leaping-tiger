class_name GongGolf
extends Hazard
## The enclosed pitch and the rolling ball. A gong hit wins this Round.

var ball := GongBall.new()


func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * radius
	return Vector3(clampf(pos.x, -half.x, half.x), pos.y, clampf(pos.z, -half.y, half.y))


func round_step(sim: RoundSim) -> void:
	ball.state_time += Rules.DT
	if ball.pinned:
		ball.pos = resolve_solid(ball.pos, Rules.GONG_BALL_RADIUS)
	else:
		if not ball.hit_this_tick and ball.pos.y <= Rules.PROP_CONTACT_HEIGHT:
			_dribble(sim)
		_roll(sim)
	ball.pinned = false
	ball.hit_this_tick = false


func _dribble(sim: RoundSim) -> void:
	for f: Fighter in sim.fighters.values():
		if not f.is_in() or f.cutting or f.state == Fighter.State.FLASH_CUT_RECOVERY or f.is_hidden() or f.is_burrowed():
			continue
		if absf(f.pos.y - ball.pos.y) > Rules.PROP_CONTACT_HEIGHT:
			continue
		var offset := Vector2(ball.pos.x - f.pos.x, ball.pos.z - f.pos.z)
		if offset.length() >= Rules.GONG_BALL_RADIUS + f.stat("radius"):
			continue
		var dir := offset.normalized() if offset != Vector2.ZERO else f.facing
		var velocity := Vector2(ball.vel.x, ball.vel.z)
		var push := Rules.GONG_DRIBBLE_SPEED - velocity.dot(dir)
		if push > 0.0:
			velocity = (velocity + dir * push).limit_length(Rules.PROP_SPEED_MAX)
			ball.vel.x = velocity.x
			ball.vel.z = velocity.y


func _roll(sim: RoundSim) -> void:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	var at := Vector2(ball.pos.x, ball.pos.z)
	var velocity := Vector2(ball.vel.x, ball.vel.z)
	var next := at + velocity * Rules.DT
	if absf(next.x) >= half.x and absf(next.x) > absf(at.x) and not is_zero_approx(velocity.x):
		var end := signf(next.x) * half.x
		var at_line := at.lerp(next, (end - at.x) / (next.x - at.x))
		if _gong_at(at_line):
			ball.pos = Vector3(end, 0.0, at_line.y)
			ball.vel = Vector3.ZERO
			var defending_team := 1 if end > 0.0 else 0
			sim.score_gong(1 - defending_team)
			sim.events.append({"t": "gong_goal", "team": 1 - defending_team, "x": end, "z": at_line.y})
			return
		next.x = end
		velocity.x *= -Rules.GONG_WALL_BOUNCE
	if absf(next.y) > half.y:
		next.y = clampf(next.y, -half.y, half.y)
		velocity.y *= -Rules.GONG_WALL_BOUNCE
	ball.vel.y -= Rules.GRAVITY * Rules.DT
	ball.pos = Vector3(next.x, maxf(0.0, ball.pos.y + ball.vel.y * Rules.DT), next.y)
	if ball.pos.y <= 0.0:
		ball.vel.y = 0.0
		velocity = velocity.move_toward(Vector2.ZERO, Rules.GONG_BALL_FRICTION * Rules.DT)
	ball.vel.x = velocity.x
	ball.vel.z = velocity.y


func _gong_at(at: Vector2) -> bool:
	return absf(at.y) <= Rules.GONG_GOAL_HALF_WIDTH


func to_array() -> Array:
	return [ball.pos.x, ball.pos.z, ball.vel.x, ball.vel.z, ball.pos.y]


func apply_array(a: Array) -> void:
	if a.size() < 4:
		return
	ball.pos = Vector3(a[0], float(a[4]) if a.size() > 4 else 0.0, a[1])
	ball.vel = Vector3(a[2], 0.0, a[3])
