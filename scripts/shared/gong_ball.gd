class_name GongBall
extends Fighter
## A neutral combat target. Its Hazard (GongGolf, GolfFu) owns its motion and
## the player roster does not include it.

const TARGET_ID := 0

var pinned := false  ## positioned directly this tick by a hold
var hit_this_tick := false
## Gongball's ball leaves the ground: charged hits lob it and launches keep
## their upward speed. Golf-Fu's balls stay on the ground (false).
var lofts := false
## A full lob's upward speed (m/s) and the share of its speed along the ground
## a full chip keeps: Gongball's (Rules.GONG_LOB_LIFT, GONG_LOB_FLAT_KEEP); the
## firecrackers and the Dragon's pearl keep their own (Rules.PROP_LOB_*).
var lob_lift := Rules.GONG_LOB_LIFT
var chip_keep := Rules.GONG_LOB_FLAT_KEEP
## Sideways acceleration (m/s², + bends left of travel) of a bending shot and
## the seconds of bend left (Rules.GONG_CURVE*).
var curve := 0.0
var curve_time := 0.0
## The event RoundSim adds when a strike or Shockwave hits it (a Firecracker
## says "firecracker_hit").
var hit_event := "gong_ball_hit"
## Set by RoundSim just before a fighter's own Swing reaches the ball: that
## hit's lob is a chip (chip_keep). Spent by apply_hit.
var chip_next := false
var _shot_sum := Vector2.ZERO
var _shot_up := 0.0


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
		_turned_back := false, _arena_radius := Rules.ARENA_RADIUS) -> bool:
	# Swing strength matters on the ball, with a smaller gap than in combat.
	var speed := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, swing_charge) * sqrt(power)
	var lob := smoothstep(Rules.GONG_LOB_FROM, 1.0, swing_charge) if lofts else 0.0
	if chip_next:
		speed *= lerpf(1.0, chip_keep, lob)  # a chip trades pace for height
	chip_next = false
	var up := lob_lift * lob
	return launch(Vector3(dir.x, 0.0, dir.y).normalized() * speed + Vector3.UP * up)


func launch(velocity: Vector3) -> bool:
	# Simultaneous hits combine. A held ball's velocity belongs to its holder.
	if not hit_this_tick or pinned:
		_shot_sum = Vector2.ZERO
		_shot_up = 0.0
		curve = 0.0
		curve_time = 0.0
	_shot_sum += Vector2(velocity.x, velocity.z)
	_shot_up = maxf(_shot_up, velocity.y)
	var flat := _shot_sum.limit_length(Rules.PROP_SPEED_MAX)
	vel = Vector3(flat.x, _shot_up if lofts else 0.0, flat.y)
	state = State.KNOCKBACK
	state_time = 0.0
	pinned = false
	hit_this_tick = true
	return true


## The striker was walking `run` (m/s) across its aim `aim` as it hit: the
## ball bends toward the run, the more the faster and squarer it ran.
## top_speed: a run this fast square to the aim gives the whole Rules.GONG_CURVE.
func bend(run: Vector2, aim: Vector2, top_speed: float) -> void:
	if aim.is_zero_approx() or top_speed <= 0.0:
		return
	curve = clampf(aim.normalized().cross(run) / top_speed, -1.0, 1.0) * Rules.GONG_CURVE
	curve_time = Rules.GONG_CURVE_TIME if not is_zero_approx(curve) else 0.0


func drain_balance(_amount: float) -> void:
	pass


# --- Flight (shared by Gong Golf's ball and the Pearl Dragon's Pearl) -------------

## Its flat velocity for this tick with its bend applied (a bending shot
## curves toward the run it was struck with, fading out over GONG_CURVE_TIME).
func bent(dt: float) -> Vector2:
	var velocity := Vector2(vel.x, vel.z)
	if curve_time > 0.0 and velocity.length_squared() > 1.0:
		var across := velocity.normalized().orthogonal() * -1.0  # left of travel: (-v.y, v.x)
		velocity += across * curve * (curve_time / Rules.GONG_CURVE_TIME) * dt
		curve_time = maxf(0.0, curve_time - dt)
	return velocity


## Ends a tick over the floor: it moves to `next` (x, z) at flat `velocity`,
## falls, hops off the ground (GONG_BALL_BOUNCE, stopping below
## GONG_BALL_HOP_MIN) and, rolling, slows by `friction` m/s².
func settle(next: Vector2, velocity: Vector2, friction: float, dt: float) -> void:
	var up := vel.y - Rules.GRAVITY * dt
	var y := pos.y + up * dt
	if y <= 0.0:
		y = 0.0
		up = -up * Rules.GONG_BALL_BOUNCE if up < -Rules.GONG_BALL_HOP_MIN / Rules.GONG_BALL_BOUNCE else 0.0
		if is_zero_approx(up):
			velocity = velocity.move_toward(Vector2.ZERO, friction * dt)
	pos = Vector3(next.x, y, next.y)
	vel = Vector3(velocity.x, up, velocity.y)
