class_name LooseProps
extends RefCounted
## Loose props lying about an arena: Hot Spring's buckets, Lantern Raft's
## crates, Zen Garden's stone, Tea House Roof's loose tiles (the Rules.PROP_*
## section). The owning hazard makes one set, configures it and forwards
## swept() and round_step() to it.
##
## Server only. Props never touch Fighter.step(), so client prediction of the
## own fighter is exactly what it was (ADR 0003); a fighter pushing a prop is
## moved by the server afterwards, the same way sumo shoving between two
## fighters is. Everything here is a pure function of the round's state and
## the fixed tick, iterated in a fixed order, so a round replays the same.
## The props' state rides in the hazard's snapshot array for the client view.
##
## What fighters do to a prop:
## - A Swing, a Signature strike or a Shockwave that sweeps over it knocks it
##   away from them (kick()).
## - A fighter walking into it pushes it along, mass against weight; a
##   fighter flying in a knockback, dodge or dash knocks it on (bump).
## What a prop does to fighters: moving fast enough, it bonks the one it runs
## into (a short knockback and a little balance lost); a parry sends it back.
##
## Awakened (PropAwakening): a fighter dashing through a resting prop passes
## straight through it and wakes it (wake_mode, set by the owning hazard). It
## then works for the dasher: "roll" homes along the ground at the dasher's
## nearest opponent and bowls over the first of the dasher's opponents it
## meets (the stone, a crate, a volley of tiles); "hat" hops up and comes down
## on an opponent's head (a bucket). It passes through the dasher and the
## dasher's teammates, a dodge rolls clear of it and a parry turns it on the
## parrier's opponents. It sleeps again after wake_time or on impact, then
## rests for Rules.WAKE_COOLDOWN before it can wake again.

enum { REST, MOVING, GONE }

## Kind name, sent in events so the client knows what was hit ("bucket"...).
var kind: String = "prop"
var radius: float = 0.4
var mass: float = 1.0
var friction: float = 6.0  ## ground deceleration in m/s^2, times the hazard's friction_mult
var kick_mult: float = 1.0
## Stays put (fighters walk over it) until something knocks it loose.
var pinned: bool = false
## Breaks when it bonks a fighter (a roof tile) instead of bouncing off.
var shatters: bool = false
## Blocks a swing that would pass through it (Hazard.blocks_swing).
var cover: bool = false
## Share of the hazard's drift() a prop on the ground follows (a tipping raft).
var drift_mult: float = 0.0
## While loose, the hazard's drift() accelerates it by this many m/s^2 per m/s
## of drift (a roof tile skidding downhill).
var slope_accel: float = 0.0
## Extra friction factor from the arena under it: hazard.friction_mult(pos)
## raised to this power (sand grips a stone harder than a fighter).
var friction_power: float = 1.0

## How it acts awakened: "roll", "hat" or "" (never wakes). See the header.
var wake_mode: String = ""
var wake_speed: float = 8.0   ## "roll": top speed; "hat": fastest flight across
var wake_turn: float = 2.0    ## "roll": most it turns toward the target, rad/s
var wake_time: float = 3.0    ## seconds awake, at most
var wake_knock: float = 10.0  ## "roll": knockback (m/s, medium fighter) of an awakened bonk
var wake_drain: float = 20.0  ## balance an awakened bonk (or a hat) costs
## Props one dash wakes together (a volley of tiles): this one and the nearest
## resting others within wake_volley_radius, fanned wake_fan_deg apart.
var wake_volley: int = 1
var wake_volley_radius: float = 0.0
var wake_fan_deg: float = 0.0
## "hat" only: launch speed up, how hard it steers (share per tick), head
## height above the feet, seconds worn, the dizzy hop and drip per second.
var wake_up: float = 10.0
var wake_steer: float = 0.25
var wake_head_y: float = 1.0
var wake_hat_time: float = 1.5
var wake_daze: float = 6.0
var wake_drip: float = 10.0

## Per prop, in spot order.
var pos: Array[Vector2] = []
var vel: Array[Vector2] = []
var height: Array[float] = []  ## above the ground
var vy: Array[float] = []
var state: Array[int] = []
var owner: Array[int] = []        ## id of the fighter that last sent it moving (0: none)
var owner_time: Array[float] = []  ## seconds left of PROP_OWNER_GRACE
var wake_left: Array[float] = []  ## seconds it stays awake (0: asleep)
var wake_by: Array[int] = []      ## the fighter that woke it
var wake_to: Array[int] = []      ## the opponent it is after (0: none)
var wake_hat: Array[float] = []   ## seconds left on a head ("hat"; 0: not worn)
var wake_cd: Array[float] = []    ## seconds before it can wake again

## Server only: each fighter's flat position last tick, for how fast it moves.
var _last: Dictionary = {}
## Server only: which fighters dash through a prop this tick.
var _wake := PropAwakening.new()


func _init(spots: Array[Vector2] = []) -> void:
	for s in spots:
		pos.append(s)
		vel.append(Vector2.ZERO)
		height.append(0.0)
		vy.append(0.0)
		state.append(REST)
		owner.append(0)
		owner_time.append(0.0)
		wake_left.append(0.0)
		wake_by.append(0)
		wake_to.append(0)
		wake_hat.append(0.0)
		wake_cd.append(0.0)


func count() -> int:
	return pos.size()


func is_on(i: int) -> bool:
	return state[i] != GONE


func speed(i: int) -> float:
	return vel[i].length()


## Awake: working for wake_by (flying, rolling or worn on a head).
func is_awake(i: int) -> bool:
	return wake_left[i] > 0.0 or wake_hat[i] > 0.0


## Where a Bot could dash to wake a prop now: the resting, rested props.
func wake_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if wake_mode == "":
		return out
	for i in count():
		if is_on(i) and not is_awake(i) and wake_cd[i] <= 0.0 and height[i] <= Rules.PROP_CONTACT_HEIGHT:
			out.append(pos[i])
	return out


# --- Server ---------------------------------------------------------------

## A Swing, Signature strike or Shockwave by `by` swept the ground (see
## Hazard.swept). Knocks every prop in the sweep away from by. n is the
## move's cut count: a swing is told apart by by.released_swing, else n >= 2
## is a Signature strike and 1 a Shockwave.
func kick(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	var done := {}
	var at := Vector2(by.pos.x, by.pos.z)
	for i in count():
		if not is_on(i) or skip.has(i) or absf(height[i] - by.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		if wake_hat[i] > 0.0:
			continue  # on somebody's head
		if not _in_sweep(at, by.facing, pos[i], radius, reach, half_arc_deg, width):
			continue
		var strength := Rules.PROP_KICK_SHOCKWAVE
		if by.released_swing >= 0.0:
			if by.released_swing >= Rules.FULL_CHARGE:
				strength = Rules.PROP_KICK_SPIN
			else:
				strength = lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_MAX, by.released_swing)
			strength *= by.stat("power")
		elif n >= 2:
			strength = Rules.PROP_KICK_SIGNATURE
		var d := pos[i] - at
		var dir := d.normalized() if d.length() > 0.01 else by.facing
		if width > 0.0:
			dir = by.facing  # a lane pushes straight along it
		var s := minf(strength * sim.twists.knock_mult() * kick_mult / mass, Rules.PROP_SPEED_MAX)
		vel[i] = dir * s
		vy[i] = s * Rules.PROP_KICK_LIFT
		state[i] = MOVING
		owner[i] = by.id
		owner_time[i] = Rules.PROP_OWNER_GRACE
		done[i] = true
		sim.events.append({"t": "prop_kick", "k": kind, "i": i, "by": by.id,
			"x": pos[i].x, "z": pos[i].y, "dx": dir.x, "dz": dir.y, "s": s})
	return done


## Throws prop i straight up at this speed (a steam vent under a bucket).
func pop(sim: RoundSim, i: int, up: float) -> void:
	vy[i] = up
	state[i] = MOVING
	owner[i] = 0
	sim.events.append({"t": "prop_pop", "k": kind, "i": i, "x": pos[i].x, "z": pos[i].y})


## Once per fight tick, after the fighters have moved. hz is the arena's
## hazard, for its drift and friction under each prop.
func step(sim: RoundSim, hz: Hazard) -> void:
	var dt := Rules.DT
	_wake_up(sim)
	for i in count():
		if not is_on(i):
			continue
		owner_time[i] = maxf(0.0, owner_time[i] - dt)
		if is_awake(i):
			wake_left[i] = maxf(0.0, wake_left[i] - dt)
			if wake_hat[i] > 0.0:
				_wear(sim, i)
				continue
			if wake_mode == "roll" and height[i] <= 0.0:
				_roll_at(sim, i)
			elif wake_mode == "hat":
				_steer_hat(sim, i)
			if wake_left[i] <= 0.0:
				_sleep(i)
		else:
			wake_cd[i] = maxf(0.0, wake_cd[i] - dt)
		var rolling := wake_mode == "roll" and is_awake(i)  # ignores slope and grip
		var p3 := Vector3(pos[i].x, 0.0, pos[i].y)
		var loose := state[i] == MOVING
		if loose or not pinned:
			# Air: a hop or a pop, and what it lands on.
			if height[i] > 0.0 or vy[i] > 0.0:
				vy[i] -= Rules.GRAVITY * dt
				height[i] += vy[i] * dt
				if height[i] <= 0.0:
					height[i] = 0.0
					if -vy[i] >= Rules.PROP_LAND_BONK_SPEED:
						sim.events.append({"t": "prop_land", "k": kind, "i": i, "x": pos[i].x, "z": pos[i].y})
					vy[i] = -vy[i] * Rules.PROP_GROUND_BOUNCE if -vy[i] > 3.0 else 0.0
					if wake_mode == "hat" and is_awake(i):
						_sleep(i)  # came down on nobody's head
			var drift := hz.drift(p3)
			if height[i] <= 0.0:
				if loose and slope_accel > 0.0 and not rolling:
					vel[i] += drift * slope_accel * dt
				pos[i] += drift * drift_mult * dt
			pos[i] += vel[i] * dt
			if height[i] <= 0.0 and not rolling:
				var grip := friction * pow(hz.friction_mult(p3), friction_power)
				var s := maxf(0.0, vel[i].length() - grip * dt)
				vel[i] = vel[i].normalized() * s if s > 0.0 else Vector2.ZERO
				var sliding := slope_accel > 0.0 and drift.length_squared() > 0.0001
				if loose and s < Rules.PROP_REST_SPEED and vy[i] == 0.0 and not sliding:
					vel[i] = Vector2.ZERO
					state[i] = REST
	_bump_props()
	_touch_fighters(sim)
	for i in count():
		if is_on(i) and pos[i].length() > sim.arena_radius:
			state[i] = GONE
			wake_left[i] = 0.0
			wake_hat[i] = 0.0
			sim.events.append({"t": "prop_fall", "k": kind, "i": i, "x": pos[i].x, "z": pos[i].y,
				"vx": vel[i].x, "vz": vel[i].y})
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		_last[id] = Vector2(f.pos.x, f.pos.z)
	_wake.remember(sim)


# --- Awakening (PropAwakening) ----------------------------------------------

## Wakes each resting prop a fighter dashed through this tick (if that
## fighter has an opponent to send it at).
func _wake_up(sim: RoundSim) -> void:
	if wake_mode == "":
		return
	for i in count():
		if not is_on(i) or is_awake(i) or wake_cd[i] > 0.0 or height[i] > Rules.PROP_CONTACT_HEIGHT:
			continue
		var by := _wake.dasher_through(sim, pos[i], radius, height[i])
		if by == null:
			continue
		var foes := PropAwakening.opponents_by_distance(sim, by, Vector2(by.pos.x, by.pos.z))
		if foes.is_empty():
			continue
		# This prop, then the nearest other resting ones (a volley of tiles).
		var group: Array[int] = [i]
		if wake_volley > 1:
			var near: Array[int] = []
			for j in count():
				if j != i and is_on(j) and not is_awake(j) and wake_cd[j] <= 0.0 and state[j] == REST \
						and pos[j].distance_to(pos[i]) <= wake_volley_radius:
					near.append(j)
			near.sort_custom(func(a: int, b: int) -> bool:
				var da := pos[a].distance_squared_to(pos[i])
				var db := pos[b].distance_squared_to(pos[i])
				return da < db or (da == db and a < b))
			for j in near:
				if group.size() >= wake_volley:
					break
				group.append(j)
		for k in group.size():
			var fan := deg_to_rad(wake_fan_deg) * (float(k) - float(group.size() - 1) * 0.5)
			_awaken(sim, group[k], by, foes[k % foes.size()], fan)


func _awaken(sim: RoundSim, i: int, by: Fighter, to: Fighter, fan: float) -> void:
	wake_left[i] = wake_time
	wake_by[i] = by.id
	wake_to[i] = to.id
	wake_hat[i] = 0.0
	owner[i] = by.id
	owner_time[i] = 0.0
	state[i] = MOVING
	var at := Vector2(to.pos.x, to.pos.z)
	var dir := (at - pos[i]).normalized() if at.distance_to(pos[i]) > 0.01 else Vector2(by.facing)
	dir = dir.rotated(fan)
	if wake_mode == "hat":
		vy[i] = wake_up
		vel[i] = _hat_need(i, to).limit_length(wake_speed)
	else:
		vel[i] = dir * maxf(speed(i), wake_speed * 0.6)
		vy[i] = maxf(vy[i], 2.5)  # a little hop as it wakes
	sim.events.append({"t": "prop_wake", "k": kind, "i": i, "by": by.id, "to": to.id,
		"x": pos[i].x, "z": pos[i].y})


## Back to an ordinary prop; it can wake again after Rules.WAKE_COOLDOWN.
func _sleep(i: int) -> void:
	wake_left[i] = 0.0
	wake_hat[i] = 0.0
	wake_cd[i] = Rules.WAKE_COOLDOWN
	owner[i] = wake_by[i]
	owner_time[i] = Rules.PROP_OWNER_GRACE


## The fighter prop i is after, picking the dasher's nearest opponent again if
## that one is gone (rung out, burrowed); null if there is none.
func _target(sim: RoundSim, i: int) -> Fighter:
	var by: Fighter = sim.fighters.get(wake_by[i])
	if by == null:
		return null
	var to: Fighter = sim.fighters.get(wake_to[i])
	if not PropAwakening.is_opponent(sim, by, to):
		to = PropAwakening.nearest_opponent(sim, by, pos[i])
		wake_to[i] = to.id if to != null else 0
	return to


## "roll": steer gently at the target and speed up to wake_speed.
func _roll_at(sim: RoundSim, i: int) -> void:
	var to := _target(sim, i)
	if to == null:
		vel[i] = vel[i].normalized() * move_toward(speed(i), wake_speed, Rules.WAKE_ACCEL * Rules.DT)
		return
	vel[i] = PropAwakening.home(vel[i], pos[i], Vector2(to.pos.x, to.pos.z), wake_turn, wake_speed, Rules.WAKE_ACCEL)


## "hat": the flat velocity that brings prop i down to `to`'s head height
## right over it (not capped).
func _hat_need(i: int, to: Fighter) -> Vector2:
	var head := to.pos.y + wake_head_y
	var disc := vy[i] * vy[i] + 2.0 * Rules.GRAVITY * (height[i] - head)
	var t := (vy[i] + sqrt(maxf(disc, 0.0))) / Rules.GRAVITY
	return (Vector2(to.pos.x, to.pos.z) - pos[i]) / maxf(t, Rules.DT)


## "hat": on the way up, steer toward the target's head. Coming down it only
## falls, so a late dodge gets out from under it.
func _steer_hat(sim: RoundSim, i: int) -> void:
	var to := _target(sim, i)
	if to == null or vy[i] <= 0.0:
		return
	vel[i] = vel[i].lerp(_hat_need(i, to), wake_steer).limit_length(wake_speed)


## "hat": worn on wake_to's head, dripping on them; falls off when time is up.
func _wear(sim: RoundSim, i: int) -> void:
	var f: Fighter = sim.fighters.get(wake_to[i])
	wake_hat[i] = maxf(0.0, wake_hat[i] - Rules.DT)
	if f == null or not f.is_in():
		wake_hat[i] = 0.0
	else:
		pos[i] = Vector2(f.pos.x, f.pos.z)
		height[i] = f.pos.y + wake_head_y
		vel[i] = Vector2.ZERO
		vy[i] = 0.0
		f.drain_balance(wake_drip * Rules.DT)
	if wake_hat[i] > 0.0:
		return
	# It drops off behind, onto the ground, at rest.
	_sleep(i)
	state[i] = REST
	if f != null:
		var back := -f.facing.normalized() if f.facing.length_squared() > 0.0001 else Vector2(1, 0)
		pos[i] = Vector2(f.pos.x, f.pos.z) + back * (radius + f.stat("radius") + 0.05)
	vel[i] = Vector2.ZERO
	height[i] = 0.0
	vy[i] = 0.0


## An awake prop i meets fighter f (already known to be in and touchable).
## It passes through the dasher and its teammates and a dodge, catches an
## opponent it reaches, and a parry turns it on the parrier's opponents.
func _wake_touch(sim: RoundSim, i: int, f: Fighter) -> void:
	var by: Fighter = sim.fighters.get(wake_by[i])
	if wake_hat[i] > 0.0 or by == null or not PropAwakening.is_opponent(sim, by, f):
		return
	var d := pos[i] - Vector2(f.pos.x, f.pos.z)
	if d.length() >= radius + f.stat("radius"):
		return
	var above := height[i] - f.pos.y
	if wake_mode == "hat":
		if vy[i] >= 0.0 or above < 0.3 or above > wake_head_y + 0.5:
			return
	elif absf(above) > Rules.PROP_CONTACT_HEIGHT:
		return
	if f.state == Fighter.State.DODGE:
		return  # rolls clean through
	if f.is_parrying():
		f.parry_succeeded()
		var foe := PropAwakening.nearest_opponent(sim, f, pos[i])
		sim.events.append({"t": "prop_parry", "k": kind, "i": i, "by": f.id, "x": pos[i].x, "z": pos[i].y})
		if foe == null:
			vel[i] = -vel[i]
			_sleep(i)
			return
		wake_by[i] = f.id
		wake_to[i] = foe.id
		wake_left[i] = wake_time
		owner[i] = f.id
		if wake_mode == "hat":
			vy[i] = wake_up
			vel[i] = _hat_need(i, foe).limit_length(wake_speed)
		else:
			vel[i] = -vel[i] * Rules.PROP_PARRY_BOUNCE
		return
	if wake_mode == "hat":
		_hat_on(sim, i, f)
		return
	var dir := vel[i].normalized() if speed(i) > 0.01 else -d.normalized()
	var s := minf(wake_knock * sim.twists.knock_mult() / f.stat("weight"), Rules.KNOCKBACK_SPEED_MAX)
	f.drain_balance(wake_drain)
	f.launch(Vector3(dir.x * s, s * Rules.WAKE_BONK_LIFT, dir.y * s))
	sim.events.append({"t": "prop_hit", "k": kind, "i": i, "to": f.id, "by": wake_by[i],
		"x": pos[i].x, "z": pos[i].y, "s": s, "break": shatters, "wake": true})
	_sleep(i)
	if shatters:
		state[i] = GONE
		return
	vel[i] *= Rules.WAKE_BOWL_KEEP


## "hat": lands upside down on f's head.
func _hat_on(sim: RoundSim, i: int, f: Fighter) -> void:
	wake_hat[i] = wake_hat_time
	wake_to[i] = f.id
	vel[i] = Vector2.ZERO
	vy[i] = 0.0
	pos[i] = Vector2(f.pos.x, f.pos.z)
	height[i] = f.pos.y + wake_head_y
	f.drain_balance(wake_drain)
	f.launch(Vector3(0.0, wake_daze, 0.0))  # a rooted Crane only loses the balance
	sim.events.append({"t": "prop_hat", "k": kind, "i": i, "to": f.id, "by": wake_by[i],
		"x": pos[i].x, "z": pos[i].y})


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	if not cover:
		return false
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for i in count():
		if not is_on(i) or height[i] > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		if Geometry2D.get_closest_point_to_segment(pos[i], a, b).distance_to(pos[i]) < radius:
			return true
	return false


## Props that overlap push apart and trade speed along the line between them
## (equal masses: an elastic knock).
func _bump_props() -> void:
	for i in count():
		for j in range(i + 1, count()):
			if not is_on(i) or not is_on(j) or absf(height[i] - height[j]) > Rules.PROP_CONTACT_HEIGHT:
				continue
			if wake_hat[i] > 0.0 or wake_hat[j] > 0.0:
				continue
			var d := pos[j] - pos[i]
			var dist := d.length()
			if dist >= radius * 2.0:
				continue
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			var overlap := radius * 2.0 - dist
			pos[i] -= n * overlap * 0.5
			pos[j] += n * overlap * 0.5
			var closing := (vel[i] - vel[j]).dot(n)
			if closing > 0.0:
				vel[i] -= n * closing
				vel[j] += n * closing
				state[i] = MOVING
				state[j] = MOVING
				owner[j] = owner[i]
				owner_time[j] = owner_time[i]


func _touch_fighters(sim: RoundSim) -> void:
	for i in count():
		if not is_on(i):
			continue
		for id in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.is_untouchable() or f.is_ghost():
				continue
			if is_awake(i):
				_wake_touch(sim, i, f)
				if not is_on(i):
					break
				if is_awake(i) or wake_by[i] == f.id:
					continue  # passes through the dasher (and still-awake props through all)
			var fp := Vector2(f.pos.x, f.pos.z)
			var d := pos[i] - fp
			var dist := d.length()
			var min_dist := radius + f.stat("radius")
			if dist >= min_dist:
				continue
			# Dropping onto a head (a bucket thrown up by steam).
			var above := height[i] - f.pos.y
			if vy[i] <= -Rules.PROP_LAND_BONK_SPEED and above > 0.0 and above <= Rules.PROP_HEAD_HEIGHT \
					and f.state != Fighter.State.DODGE:
				_head_bonk(sim, i, f)
				break
			if absf(f.pos.y - height[i]) > Rules.PROP_CONTACT_HEIGHT:
				continue
			var n := d / dist if dist > 0.0001 else (vel[i].normalized() * -1.0 if speed(i) > 0.01 else Vector2(1, 0))
			# How fast the prop comes at the fighter, and the fighter at the prop.
			var closing := -vel[i].dot(n)
			var fv := (fp - (_last[id] as Vector2)) / Rules.DT if _last.has(id) else Vector2.ZERO
			if f.state == Fighter.State.KNOCKBACK or f.state == Fighter.State.DODGE:
				fv = Vector2(f.vel.x, f.vel.z)
			var charge := fv.dot(n)
			if state[i] == MOVING and closing >= Rules.PROP_BONK_SPEED and _may_bonk(sim, i, f):
				if _bonk(sim, i, f, n):
					if not is_on(i):
						break
					continue
			if pinned and state[i] == REST and f.state != Fighter.State.KNOCKBACK:
				continue  # walked over (a tile in the roof)
			if charge >= Rules.PROP_BODY_KNOCK_SPEED:
				_knocked_by_body(sim, i, f, n, charge)
			if pinned and state[i] == REST:
				continue
			_push_apart(i, f, n, min_dist - dist)


func _may_bonk(sim: RoundSim, i: int, f: Fighter) -> bool:
	if owner[i] == f.id and owner_time[i] > 0.0:
		return false
	var by: Fighter = sim.fighters.get(owner[i])
	return by == null or not sim.is_ally(by, f)


## Prop i, moving at f along -n, hits it. Returns whether it bonked or was
## parried (nothing else happens between them this tick); false if f rolled
## past it in a dodge.
func _bonk(sim: RoundSim, i: int, f: Fighter, n: Vector2) -> bool:
	var closing := -vel[i].dot(n)
	if f.state == Fighter.State.DODGE:
		return false  # rolls clean past it
	if f.is_parrying():
		# Turned straight back, now the parrying fighter's.
		vel[i] = n * minf(speed(i) * Rules.PROP_PARRY_BOUNCE, Rules.PROP_SPEED_MAX)
		owner[i] = f.id
		owner_time[i] = Rules.PROP_OWNER_GRACE
		f.parry_succeeded()
		sim.events.append({"t": "prop_parry", "k": kind, "i": i, "by": f.id, "x": pos[i].x, "z": pos[i].y})
		return true
	var dir := vel[i].normalized() if speed(i) > 0.01 else -n
	var s := minf(closing * mass / f.stat("weight") * Rules.PROP_BONK_MULT * sim.twists.knock_mult(),
		Rules.PROP_BONK_MAX)
	f.drain_balance(minf(Rules.PROP_BONK_DRAIN * mass, Rules.PROP_BONK_DRAIN_MAX))
	f.launch(Vector3(dir.x * s, s * Rules.PROP_BONK_LIFT, dir.y * s))
	sim.events.append({"t": "prop_hit", "k": kind, "i": i, "to": f.id, "by": owner[i],
		"x": pos[i].x, "z": pos[i].y, "s": s, "break": shatters})
	if shatters:
		state[i] = GONE
		return true
	vel[i] = -vel[i] * Rules.PROP_BOUNCE
	owner[i] = f.id
	owner_time[i] = Rules.PROP_OWNER_GRACE
	return true


## f comes at prop i fast (charge m/s along n): an elastic knock, f the
## heavier the more it weighs. A flying fighter loses that share of its speed.
func _knocked_by_body(sim: RoundSim, i: int, f: Fighter, n: Vector2, charge: float) -> void:
	var fw := f.shove_weight()
	var along := vel[i].dot(n)
	if along >= charge:
		return  # already moving away faster than f comes
	var gain := (charge - along) * 2.0 * fw / (fw + mass)
	vel[i] = (vel[i] + n * gain).limit_length(Rules.PROP_SPEED_MAX)
	vy[i] = maxf(vy[i], gain * Rules.PROP_KICK_LIFT * 0.5)
	state[i] = MOVING
	owner[i] = f.id
	owner_time[i] = Rules.PROP_OWNER_GRACE
	if f.state == Fighter.State.KNOCKBACK:
		var lose := (charge - along) * 2.0 * mass / (fw + mass)
		f.vel.x -= n.x * lose
		f.vel.z -= n.y * lose
	sim.events.append({"t": "prop_bump", "k": kind, "i": i, "by": f.id, "x": pos[i].x, "z": pos[i].y,
		"dx": n.x, "dz": n.y, "s": gain})


## Sumo between a fighter and a prop: the overlap is split by weight against
## mass (a rooted Crane does not budge). A walked-into prop slides on a little.
func _push_apart(i: int, f: Fighter, n: Vector2, overlap: float) -> void:
	var fw := f.shove_weight()
	var push_p := overlap * fw / (fw + mass)
	if f.is_rooted():
		push_p = overlap
	var push_f := overlap - push_p
	pos[i] += n * push_p
	f.pos.x -= n.x * push_f
	f.pos.z -= n.y * push_f
	# Capped, so a prop that finds itself deep inside a fighter (dropped there)
	# is eased out, not fired off.
	var nudge := minf(push_p / Rules.DT * Rules.PROP_DRIBBLE, Rules.PROP_BONK_SPEED * 0.9)
	if push_p > 0.0001 and vel[i].dot(n) < nudge:
		vel[i] += n * (nudge - vel[i].dot(n))
		if state[i] == REST:
			state[i] = MOVING
			owner[i] = f.id
			owner_time[i] = Rules.PROP_OWNER_GRACE


## Prop i, dropping fast, comes down on f's head: f is knocked off its feet
## and shaken, and the prop bounces off.
func _head_bonk(sim: RoundSim, i: int, f: Fighter) -> void:
	var d := Vector2(f.pos.x, f.pos.z) - pos[i]
	var out := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
	var s := Rules.PROP_BONK_SPEED * mass / f.stat("weight")
	f.drain_balance(Rules.PROP_HEAD_DRAIN)
	f.launch(Vector3(out.x * s, s * Rules.PROP_BONK_LIFT, out.y * s))
	sim.events.append({"t": "prop_hit", "k": kind, "i": i, "to": f.id, "by": owner[i],
		"x": pos[i].x, "z": pos[i].y, "s": s, "head": true, "break": shatters})
	if shatters:
		state[i] = GONE
		return
	vy[i] = -vy[i] * Rules.PROP_GROUND_BOUNCE
	vel[i] = -out * 1.5


## Whether a disc of radius r at c overlaps a sweep from `at` (see
## Hazard.swept): within reach and the arc, or with width > 0 a lane.
static func _in_sweep(at: Vector2, facing: Vector2, c: Vector2, r: float, reach: float,
		half_arc_deg: float, width: float) -> bool:
	var d := c - at
	if width > 0.0:
		var along := d.dot(facing)
		return along > -r and along < reach + r and absf(facing.cross(d)) < width + r
	var dist := d.length()
	if dist >= reach + r:
		return false
	if dist <= r or half_arc_deg >= 180.0:
		return true
	var slack := rad_to_deg(asin(r / dist))
	return absf(rad_to_deg(facing.angle_to(d))) <= half_arc_deg + slack


# --- Sync -----------------------------------------------------------------

const STRIDE := 6
const WAKE_STRIDE := 3


## [state, x, z, height, vx, vz] per prop, then [wake_left, wake_to, wake_hat]
## per prop (an older client reads only the first block).
func to_array() -> Array:
	var a: Array = []
	for i in count():
		a.append_array([state[i], pos[i].x, pos[i].y, height[i], vel[i].x, vel[i].y])
	for i in count():
		a.append_array([wake_left[i], wake_to[i], wake_hat[i]])
	return a


## How many entries to_array() writes.
func array_size() -> int:
	return count() * (STRIDE + WAKE_STRIDE)


## Reads count() props from a starting at `from`; missing entries leave a
## prop where it was set up (and asleep).
func apply_array(a: Array, from: int = 0) -> void:
	for i in count():
		var k := from + i * STRIDE
		if a.size() < k + STRIDE:
			return
		state[i] = int(a[k])
		pos[i] = Vector2(float(a[k + 1]), float(a[k + 2]))
		height[i] = float(a[k + 3])
		vel[i] = Vector2(float(a[k + 4]), float(a[k + 5]))
	for i in count():
		var k := from + count() * STRIDE + i * WAKE_STRIDE
		var has := a.size() >= k + WAKE_STRIDE
		wake_left[i] = float(a[k]) if has else 0.0
		wake_to[i] = int(a[k + 1]) if has else 0
		wake_hat[i] = float(a[k + 2]) if has else 0.0
