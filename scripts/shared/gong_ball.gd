class_name GongBall
extends Fighter
## A neutral combat target. GongGolf owns its motion and the player roster
## does not include it.

const TARGET_ID := 0

var pinned := false  ## positioned directly this tick by a hold
var hit_this_tick := false
var _shot_sum := Vector2.ZERO


func _init() -> void:
	id = TARGET_ID


func stat(key: String) -> float:
	match key:
		"radius":
			return Rules.GONG_BALL_RADIUS
		"weight":
			return 1.0
	return super.stat(key)


func apply_hit(dir: Vector2, swing_charge: float, power: float, _drain_mult := 1.0, _lift_mult := 1.0,
		_turned_back := false) -> bool:
	# Swing strength matters on the ball, with a smaller gap than in combat.
	var speed := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, swing_charge) * sqrt(power)
	return launch(Vector3(dir.x, 0.0, dir.y).normalized() * speed)


func launch(velocity: Vector3) -> bool:
	# Simultaneous hits combine. A held ball's velocity belongs to its holder.
	if not hit_this_tick or pinned:
		_shot_sum = Vector2.ZERO
	_shot_sum += Vector2(velocity.x, velocity.z)
	var flat := _shot_sum.limit_length(Rules.PROP_SPEED_MAX)
	vel = Vector3(flat.x, 0.0, flat.y)
	state = State.KNOCKBACK
	state_time = 0.0
	pinned = false
	hit_this_tick = true
	return true


func drain_balance(_amount: float) -> void:
	pass
