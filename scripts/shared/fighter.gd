class_name Fighter
extends RefCounted
## One fighter's state and its per-tick rules.
##
## step() runs on the server (authoritative) and on the owning client
## (prediction, ADR 0003), so it must stay deterministic and touch only this
## fighter. Anything involving other fighters (hits, shoves) lives in RoundSim
## and runs on the server only.

enum State { NORMAL, CHARGING, SWING, DODGE, PARRY, KNOCKBACK, FALLING, OUT }

var id: int = 0
var archetype: String = "medium"
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var facing: Vector2 = Vector2(0, -1)
var state: int = State.NORMAL
var state_time: float = 0.0
var charge: float = 0.0
var balance: float = Rules.BALANCE_MAX
var since_hit: float = 999.0
var dodge_cooldown: float = 0.0
var parry_cooldown: float = 0.0
var prev_swing: bool = false
var prev_dodge: bool = false
var prev_parry: bool = false

# Outputs of the last step(), read by RoundSim.
var released_swing: float = -1.0  ## charge of a swing released this tick, or -1
var just_fell: bool = false       ## left the arena this tick (a ring-out)


func stat(key: String) -> float:
	return float(Rules.archetype(archetype)[key])


## Still standing in the round (not falling and not out).
func is_in() -> bool:
	return state != State.FALLING and state != State.OUT


func over_arena(arena_radius: float) -> bool:
	return Vector2(pos.x, pos.z).length() <= arena_radius


func shove_weight() -> float:
	return stat("weight")


## Inside the parry window: a swing landing now is turned back on the attacker.
func is_parrying() -> bool:
	return state == State.PARRY and state_time <= Rules.PARRY_WINDOW + 0.0001


## This fighter's parry caught a swing: it is free to act straight away.
func parry_succeeded() -> void:
	parry_cooldown = 0.0
	_enter(State.NORMAL)


func step(input: InputFrame, dt: float, arena_radius: float) -> void:
	released_swing = -1.0
	just_fell = false
	var swing_pressed := input.swing and not prev_swing
	var dodge_pressed := input.dodge and not prev_dodge
	var parry_pressed := input.parry and not prev_parry
	prev_swing = input.swing
	prev_dodge = input.dodge
	prev_parry = input.parry
	state_time += dt
	since_hit += dt
	dodge_cooldown = maxf(0.0, dodge_cooldown - dt)
	parry_cooldown = maxf(0.0, parry_cooldown - dt)
	if is_in() and since_hit >= Rules.BALANCE_REGEN_DELAY:
		balance = minf(Rules.BALANCE_MAX, balance + Rules.BALANCE_REGEN * dt)

	match state:
		State.NORMAL, State.CHARGING:
			if input.aim.length_squared() > 0.0001:
				facing = input.aim.normalized()
			_grounded_control(input, dt, swing_pressed, dodge_pressed, parry_pressed)
		State.PARRY:
			if state_time >= Rules.PARRY_WINDOW + Rules.PARRY_RECOVERY:
				parry_cooldown = Rules.PARRY_COOLDOWN
				_enter(State.NORMAL)
		State.SWING:
			if state_time >= Rules.SWING_RECOVERY:
				_enter(State.NORMAL)
		State.DODGE:
			pos += vel * dt
			if state_time >= Rules.DODGE_TIME:
				vel = Vector3.ZERO
				dodge_cooldown = Rules.DODGE_COOLDOWN
				_enter(State.NORMAL)
		State.KNOCKBACK:
			_knockback(dt, arena_radius)
			return
		State.FALLING:
			vel.y -= Rules.GRAVITY * dt
			pos += vel * dt
			if pos.y < Rules.FALL_OUT_Y:
				_enter(State.OUT)
			return
		State.OUT:
			return

	if not over_arena(arena_radius):
		_start_falling()


## A swing connected. Returns false if the fighter could not be hit.
func apply_hit(dir: Vector2, swing_charge: float, power: float) -> bool:
	if state == State.DODGE or not is_in():
		return false
	var wobble := 1.0 + Rules.LOW_BALANCE_BONUS * (1.0 - balance / Rules.BALANCE_MAX)
	var strength := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, swing_charge) * power * wobble / stat("weight")
	var drain := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, swing_charge)
	balance = maxf(0.0, balance - drain)
	since_hit = 0.0
	charge = 0.0
	var d := dir.normalized()
	vel = Vector3(d.x * strength, strength * Rules.KNOCKBACK_LIFT, d.y * strength)
	pos.y = maxf(pos.y, 0.0)
	_enter(State.KNOCKBACK)
	return true


## Taken out of the round without falling (for example, the player disconnected).
func eliminate() -> void:
	if is_in():
		just_fell = true
	_enter(State.OUT)


func to_array() -> Array:
	var flags := int(prev_swing) | (int(prev_dodge) << 1) | (int(prev_parry) << 2)
	return [id, pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, facing.x, facing.y,
		state, state_time, charge, balance, since_hit, dodge_cooldown, flags, parry_cooldown]


func apply_array(a: Array) -> void:
	id = int(a[0])
	pos = Vector3(float(a[1]), float(a[2]), float(a[3]))
	vel = Vector3(float(a[4]), float(a[5]), float(a[6]))
	facing = Vector2(float(a[7]), float(a[8]))
	state = int(a[9])
	state_time = float(a[10])
	charge = float(a[11])
	balance = float(a[12])
	since_hit = float(a[13])
	dodge_cooldown = float(a[14])
	var flags := int(a[15])
	prev_swing = flags & 1 != 0
	prev_dodge = flags & 2 != 0
	prev_parry = flags & 4 != 0
	parry_cooldown = float(a[16])


func _grounded_control(input: InputFrame, dt: float, swing_pressed: bool, dodge_pressed: bool, parry_pressed: bool) -> void:
	if dodge_pressed and dodge_cooldown <= 0.0:
		var dir := input.move if input.move.length_squared() > 0.01 else facing
		dir = dir.normalized()
		vel = Vector3(dir.x, 0.0, dir.y) * Rules.DODGE_SPEED
		charge = 0.0
		_enter(State.DODGE)
		return
	if parry_pressed and parry_cooldown <= 0.0:
		charge = 0.0  # parrying mid-charge cancels the swing (a feint)
		_enter(State.PARRY)
		return
	if state == State.CHARGING:
		if input.swing:
			charge = minf(1.0, charge + dt / stat("charge_time"))
		else:
			released_swing = maxf(charge, Rules.SWING_MIN_CHARGE)
			charge = 0.0
			_enter(State.SWING)
			return
	elif swing_pressed:
		charge = 0.0
		_enter(State.CHARGING)

	var speed := stat("speed")
	if state == State.CHARGING:
		speed *= Rules.CHARGE_MOVE_MULT
	var mv := input.move.limit_length(1.0)
	pos.x += mv.x * speed * dt
	pos.z += mv.y * speed * dt


func _knockback(dt: float, arena_radius: float) -> void:
	vel.y -= Rules.GRAVITY * dt
	pos += vel * dt
	if pos.y > 0.0:
		return
	if not over_arena(arena_radius):
		_start_falling()
		return
	pos.y = 0.0
	vel.y = 0.0
	var flat := Vector2(vel.x, vel.z)
	var speed := maxf(0.0, flat.length() - Rules.GROUND_FRICTION * dt)
	if speed < Rules.KNOCKBACK_END_SPEED:
		vel = Vector3.ZERO
		_enter(State.NORMAL)
	else:
		flat = flat.normalized() * speed
		vel.x = flat.x
		vel.z = flat.y


func _start_falling() -> void:
	just_fell = true
	charge = 0.0
	_enter(State.FALLING)


func _enter(new_state: int) -> void:
	state = new_state
	state_time = 0.0
