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
var animal: String = ""  ## its trait applies; "" = archetype only (no trait)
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

static var _no_hazard: Hazard = null


## Makes this fighter the given animal: its archetype's stats and its trait.
func set_animal(animal_name: String) -> void:
	animal = Rules.clean_animal(animal_name)
	archetype = Rules.archetype_of(animal)


## An archetype stat, with this animal's trait applied.
func stat(key: String) -> float:
	return float(Rules.archetype(archetype)[key]) * mod(key)


## This animal's trait multiplier for one of Rules.TRAIT_MODS (1.0 = none).
func mod(key: String) -> float:
	return Rules.trait_mod(animal, key)


## Still standing in the round (not falling and not out).
func is_in() -> bool:
	return state != State.FALLING and state != State.OUT


func over_arena(arena_radius: float) -> bool:
	return Vector2(pos.x, pos.z).length() <= arena_radius


func shove_weight() -> float:
	return stat("weight") * mod("shove_weight")


## How long this fighter's parry is live, with its trait.
func parry_window() -> float:
	return Rules.PARRY_WINDOW * mod("parry_window")


## Inside the parry window: a swing landing now is turned back on the attacker.
func is_parrying() -> bool:
	return state == State.PARRY and state_time <= parry_window() + 0.0001


## This fighter's parry caught a swing: it is free to act straight away.
func parry_succeeded() -> void:
	parry_cooldown = 0.0
	_enter(State.NORMAL)


## hazard: the arena's hazard; its movement hooks apply here. Null = none.
func step(input: InputFrame, dt: float, arena_radius: float, hazard: Hazard = null) -> void:
	var hz := hazard
	if hz == null:
		if _no_hazard == null:
			_no_hazard = Hazard.new()
		hz = _no_hazard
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
			_grounded_control(input, dt, swing_pressed, dodge_pressed, parry_pressed, hz)
		State.PARRY:
			# A parrying fighter can't walk, but a slope still slides it.
			var drift := hz.drift(pos)
			pos.x += drift.x * dt
			pos.z += drift.y * dt
			pos = hz.resolve_solid(pos, stat("radius"))
			if state_time >= parry_window() + Rules.PARRY_RECOVERY:
				parry_cooldown = Rules.PARRY_COOLDOWN
				_enter(State.NORMAL)
		State.SWING:
			if state_time >= Rules.SWING_RECOVERY:
				_enter(State.NORMAL)
		State.DODGE:
			pos += vel * dt
			_hit_solid(hz)
			if state_time >= Rules.DODGE_TIME * mod("dodge_time"):
				vel = Vector3.ZERO
				dodge_cooldown = Rules.DODGE_COOLDOWN * mod("dodge_cooldown")
				_enter(State.NORMAL)
		State.KNOCKBACK:
			_knockback(dt, arena_radius, hz)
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
## drain_mult and lift_mult come from the swinging fighter's trait.
func apply_hit(dir: Vector2, swing_charge: float, power: float, drain_mult := 1.0, lift_mult := 1.0) -> bool:
	if state == State.DODGE or not is_in():
		return false
	var wobble := 1.0 + Rules.LOW_BALANCE_BONUS * (1.0 - balance / Rules.BALANCE_MAX)
	var strength := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, swing_charge) * power * wobble / stat("weight")
	var drain := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, swing_charge) * drain_mult
	if state == State.CHARGING:
		strength *= mod("charging_knockback")
	balance = maxf(0.0, balance - drain)
	since_hit = 0.0
	charge = 0.0
	var d := dir.normalized()
	vel = Vector3(d.x * strength, strength * Rules.KNOCKBACK_LIFT * lift_mult, d.y * strength)
	pos.y = maxf(pos.y, 0.0)
	_enter(State.KNOCKBACK)
	return true


## Launched by a hazard (a steam vent, say) with this velocity. Server only,
## from Hazard.round_step(). Returns false if the fighter could not be moved.
func launch(velocity: Vector3) -> bool:
	if not is_in():
		return false
	charge = 0.0
	vel = velocity
	pos.y = maxf(pos.y, 0.0)
	_enter(State.KNOCKBACK)
	return true


## Balance lost to a hazard rather than a hit. Also pauses recovery, like a hit.
func drain_balance(amount: float) -> void:
	if not is_in():
		return
	balance = maxf(0.0, balance - amount)
	since_hit = 0.0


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


func _grounded_control(input: InputFrame, dt: float, swing_pressed: bool, dodge_pressed: bool, parry_pressed: bool, hz: Hazard) -> void:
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

	var speed := stat("speed") * hz.move_mult(pos)
	if state == State.CHARGING:
		speed *= Rules.CHARGE_MOVE_MULT
	var mv := input.move.limit_length(1.0)
	var drift := hz.drift(pos)
	pos.x += (mv.x * speed + drift.x) * dt
	pos.z += (mv.y * speed + drift.y) * dt
	pos = hz.resolve_solid(pos, stat("radius"))


func _knockback(dt: float, arena_radius: float, hz: Hazard) -> void:
	vel.y -= Rules.GRAVITY * dt
	pos += vel * dt
	_hit_solid(hz)
	if pos.y > 0.0:
		return
	if not over_arena(arena_radius):
		_start_falling()
		return
	pos.y = 0.0
	vel.y = 0.0
	var flat := Vector2(vel.x, vel.z)
	var speed := maxf(0.0, flat.length() - Rules.GROUND_FRICTION * mod("knockback_friction") * hz.friction_mult(pos) * dt)
	if speed < Rules.KNOCKBACK_END_SPEED:
		vel = Vector3.ZERO
		_enter(State.NORMAL)
	else:
		flat = flat.normalized() * speed
		vel.x = flat.x
		vel.z = flat.y


## Pushes the fighter out of the hazard's solids and drops the part of its
## velocity aimed into them, so a flying fighter stops against a wall instead
## of sliding round it.
func _hit_solid(hz: Hazard) -> void:
	var pushed := hz.resolve_solid(pos, stat("radius"))
	var n := Vector2(pushed.x - pos.x, pushed.z - pos.z)
	pos = pushed
	if n.length_squared() < 1e-8:
		return
	n = n.normalized()
	var into := vel.x * n.x + vel.z * n.y
	if into < 0.0:
		vel.x -= n.x * into
		vel.z -= n.y * into


func _start_falling() -> void:
	just_fell = true
	charge = 0.0
	_enter(State.FALLING)


func _enter(new_state: int) -> void:
	state = new_state
	state_time = 0.0
