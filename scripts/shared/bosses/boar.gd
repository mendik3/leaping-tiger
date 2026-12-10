class_name BoarBoss
extends Boss
## The Giant Boar, Boss Rush's first Boss (Rules.BOAR_*), fought in the
## Bamboo Grove shrine (GroveShrine). Its loop:
##
## - IDLE: it stands a moment, then picks a target fighter (its seeded RNG,
##   rarely the same one twice running).
## - WINDUP: it turns toward the target, pawing the ground, while the lane it
##   will charge down shows on the ground (lane_from to lane_end). For the
##   last Rules.BOAR_LOCK_TIME the lane is fixed. Shorter as its health drops.
## - CHARGE: straight down the lane, fast (faster as its health drops). Every
##   fighter its body runs into is knocked hard along it and loses Balance
##   (once per charge; a Dodge, or anything untouchable, lets it pass).
## - At a stump (the lane ends there): CRASH, then STUNNED for
##   Rules.BOAR_STUN_TIME, then BACKOFF off the stump. Crashed or Stunned it
##   takes full damage; otherwise only Rules.BOAR_GUARD_MULT of it. A charge
##   gathers speed as it runs; one that reaches the stump slower than
##   Rules.BOAR_STUN_MIN_SPEED only bumps it (no stun, the stump unhurt).
## - At the edge (the lane ends Rules.BOAR_EDGE_MARGIN inside it): SKID to a
##   stop, rest, and go again. It never leaves the arena.
## - DEFEATED once its health is gone.

enum Act { IDLE, WINDUP, CHARGE, SKID, CRASH, STUNNED, BACKOFF, DEFEATED }

var act: int = Act.IDLE
var act_time: float = 0.0
## Seconds it stands in IDLE before picking a target this time.
var rest: float = Rules.BOAR_IDLE_TIME
var target: int = NO_TARGET
var last_target: int = NO_TARGET
var windup: float = Rules.BOAR_WINDUP_TIME  ## this wind-up's length
var speed: float = 0.0
var skid_decel: float = Rules.BOAR_SKID_DECEL
## The lane of the coming (or running) charge: its centre runs from lane_from
## to lane_end, ending against stump lane_stump (-1: at the edge).
var lane_from: Vector2 = Vector2.ZERO
var lane_end: Vector2 = Vector2.ZERO
var lane_stump: int = -1
## Fighters this charge has already run into: id -> true.
var struck: Dictionary = {}


func begin(fighters: int) -> void:
	max_health = Rules.BOAR_HEALTH + Rules.BOAR_HEALTH_PER_FIGHTER * fighters
	health = max_health
	pos = Vector3(Rules.BOSS_START.x, 0.0, Rules.BOSS_START.y)
	facing = Vector2(-Rules.BOSS_START.x, -Rules.BOSS_START.y).normalized()
	lane_from = Rules.BOSS_START
	lane_end = lane_from


func hit_radius() -> float:
	return Rules.BOAR_HIT_RADIUS


func is_stunned() -> bool:
	return act == Act.CRASH or act == Act.STUNNED


func damage_mult() -> float:
	return Rules.BOAR_STUN_DAMAGE_MULT if is_stunned() else Rules.BOAR_GUARD_MULT


## Whether its lane is live: shown while it winds up, dangerous while it runs.
func has_lane() -> bool:
	return act == Act.WINDUP or act == Act.CHARGE or act == Act.SKID


func charge_speed() -> float:
	return lerpf(Rules.BOAR_CHARGE_SPEED, Rules.BOAR_CHARGE_SPEED_MAX, rage())


func windup_time() -> float:
	return lerpf(Rules.BOAR_WINDUP_TIME, Rules.BOAR_WINDUP_MIN, rage())


func boss_step(sim: RoundSim) -> void:
	act_time += Rules.DT
	match act:
		Act.IDLE:
			if act_time >= rest - 0.0001:
				_pick_target(sim)
		Act.WINDUP:
			_windup(sim)
		Act.CHARGE:
			_charge(sim)
		Act.SKID:
			_skid(sim)
		Act.CRASH:
			if act_time >= Rules.BOAR_CRASH_TIME - 0.0001:
				_set_act(Act.STUNNED)
				sim.events.append({"t": "boar_stunned", "x": pos.x, "z": pos.z})
		Act.STUNNED:
			if act_time >= Rules.BOAR_STUN_TIME - 0.0001:
				_set_act(Act.BACKOFF)
		Act.BACKOFF:
			_backoff()
	if act == Act.CHARGE or act == Act.SKID:
		_ram(sim)


func _set_act(a: int) -> void:
	act = a
	act_time = 0.0


func _defeat(sim: RoundSim, by: Fighter) -> void:
	speed = 0.0
	_set_act(Act.DEFEATED)
	super._defeat(sim, by)


# --- The loop -------------------------------------------------------------------

## Picks the next target among the fighters in play, in RoundSim's order (the
## same on every peer). With a choice it rerolls once off the last target.
func _pick_target(sim: RoundSim) -> void:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	if ids.is_empty():
		return  # nobody to charge: it waits
	var pick := ids[_rng.randi_range(0, ids.size() - 1)]
	if pick == last_target and ids.size() > 1:
		pick = ids[_rng.randi_range(0, ids.size() - 1)]
	target = pick
	last_target = pick
	windup = windup_time()
	_set_act(Act.WINDUP)
	_plan_lane(sim)
	sim.events.append({"t": "boar_windup", "to": target, "x": pos.x, "z": pos.z, "w": windup})


func _windup(sim: RoundSim) -> void:
	var f: Fighter = sim.fighters.get(target)
	if act_time < windup - Rules.BOAR_LOCK_TIME and f != null and f.is_in() and not f.is_hidden():
		var want := Vector2(f.pos.x - pos.x, f.pos.z - pos.z)
		if want.length() > 0.05:
			var turn := clampf(facing.angle_to(want), -Rules.BOAR_TURN_RATE * Rules.DT, Rules.BOAR_TURN_RATE * Rules.DT)
			facing = facing.rotated(turn).normalized()
	_plan_lane(sim)
	if act_time >= windup - 0.0001:
		speed = minf(Rules.BOAR_CHARGE_START, charge_speed())
		struck.clear()
		_set_act(Act.CHARGE)
		sim.events.append({"t": "boar_charge", "to": target, "x": pos.x, "z": pos.z, "fx": facing.x, "fz": facing.y,
			"ex": lane_end.x, "ez": lane_end.y})


## Where a charge along its facing from here ends: against the first standing
## stump its body would meet, or with its nose BOAR_EDGE_MARGIN inside the rim.
func _plan_lane(sim: RoundSim) -> void:
	var from := Vector2(pos.x, pos.z)
	var dir := facing
	var limit := _edge_limit(sim)
	var b := from.dot(dir)
	var c := from.length_squared() - limit * limit
	var run := maxf(0.0, -b + sqrt(maxf(0.0, b * b - c)))
	lane_stump = -1
	var shrine := sim.hazard as GroveShrine
	if shrine != null:
		# The nose end of its body: a disc of its half-width this far ahead.
		var nose := Rules.BOAR_HALF_LENGTH - Rules.BOAR_HALF_WIDTH
		var hit := shrine.first_stump_on(from + dir * nose, dir, Rules.BOAR_HALF_WIDTH, run)
		if int(hit[1]) >= 0:
			run = float(hit[0])
			lane_stump = int(hit[1])
	lane_from = from
	lane_end = from + dir * run


## How far from the centre its centre may go: its nose stops
## BOAR_EDGE_MARGIN inside the rim.
func _edge_limit(sim: RoundSim) -> float:
	return maxf(0.5, sim.arena_radius - Rules.BOAR_EDGE_MARGIN - Rules.BOAR_HALF_LENGTH)


func _left() -> float:
	return (lane_end - Vector2(pos.x, pos.z)).dot(facing)


func _charge(sim: RoundSim) -> void:
	speed = minf(speed + Rules.BOAR_CHARGE_ACCEL * Rules.DT, charge_speed())
	var left := _left()
	var step := speed * Rules.DT
	if lane_stump < 0 and left <= speed * speed / (2.0 * Rules.BOAR_SKID_DECEL) + step:
		# The edge is near: skid, slowing so it stops right at the lane's end.
		skid_decel = speed * speed / (2.0 * maxf(left, 0.05))
		_set_act(Act.SKID)
		sim.events.append({"t": "boar_skid", "x": pos.x, "z": pos.z})
		_skid(sim)
		return
	if step >= left:
		_move_to(lane_end)
		_crash(sim)
		return
	_move_by(step)


func _skid(sim: RoundSim) -> void:
	speed = maxf(0.0, speed - skid_decel * Rules.DT)
	var left := _left()
	var step := speed * Rules.DT
	if step >= left or speed <= 0.05:
		_move_to(lane_end)
		speed = 0.0
		rest = Rules.BOAR_IDLE_TIME + Rules.BOAR_RECOVER_TIME
		_set_act(Act.IDLE)
		sim.events.append({"t": "boar_stop", "x": pos.x, "z": pos.z})
		return
	_move_by(step)


func _crash(sim: RoundSim) -> void:
	var at_stump := lane_stump
	if speed < Rules.BOAR_STUN_MIN_SPEED - 0.0001:
		# No run-up: it bumps the stump and backs off, unhurt.
		speed = 0.0
		_set_act(Act.BACKOFF)
		sim.events.append({"t": "boar_bump", "i": at_stump, "x": pos.x, "z": pos.z, "fx": facing.x, "fz": facing.y})
		return
	speed = 0.0
	_set_act(Act.CRASH)
	var splintered := false
	var shrine := sim.hazard as GroveShrine
	if shrine != null and at_stump >= 0:
		splintered = shrine.crash(sim, at_stump, facing)
	sim.events.append({"t": "boar_crash", "i": at_stump, "split": splintered, "x": pos.x, "z": pos.z,
		"fx": facing.x, "fz": facing.y})


func _backoff() -> void:
	var t := Rules.BOAR_BACKOFF / Rules.BOAR_BACKOFF_SPEED
	if act_time >= t - 0.0001:
		rest = Rules.BOAR_IDLE_TIME
		_set_act(Act.IDLE)
		return
	pos.x -= facing.x * Rules.BOAR_BACKOFF_SPEED * Rules.DT
	pos.z -= facing.y * Rules.BOAR_BACKOFF_SPEED * Rules.DT


func _move_by(d: float) -> void:
	pos.x += facing.x * d
	pos.z += facing.y * d


func _move_to(p: Vector2) -> void:
	pos.x = p.x
	pos.z = p.y


# --- Its body and fighters --------------------------------------------------------

## The ends of its body's spine (a capsule of radius BOAR_HALF_WIDTH).
func spine() -> Array[Vector2]:
	var c := Vector2(pos.x, pos.z)
	var k := facing * (Rules.BOAR_HALF_LENGTH - Rules.BOAR_HALF_WIDTH)
	return [c - k, c + k]


## Whether fighter f can touch its body now (on the ground, in the Round, not
## hanging from the ledge).
static func _touchable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.BOAR_TOUCH_HEIGHT and f.state != Fighter.State.LEDGE


## The charge runs into fighters: each one its body overlaps, once per
## charge, unless dodging or untouchable (it passes through them).
func _ram(sim: RoundSim) -> void:
	if speed < Rules.BOAR_HIT_MIN_SPEED:
		return
	var s := spine()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _touchable(f) or f.state == Fighter.State.DODGE or f.is_untouchable():
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var near := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(near) >= Rules.BOAR_HALF_WIDTH + f.stat("radius"):
			continue
		struck[id] = true
		var across := Vector2(-facing.y, facing.x)
		if across.dot(p - Vector2(pos.x, pos.z)) < 0.0:
			across = -across
		var dir := (facing + across * Rules.BOAR_HIT_SIDE).normalized()
		var share := clampf(speed / maxf(charge_speed(), 0.001), 0.0, 1.0)
		var knock := minf(Rules.BOAR_HIT_KNOCK * share * f.wobble() * sim.twists.knock_mult() / f.stat("weight"),
			Rules.KNOCKBACK_SPEED_MAX)
		f.drain_balance(Rules.BOAR_HIT_DRAIN * share)
		var moved := f.launch(Vector3(dir.x * knock, knock * Rules.BOAR_HIT_LIFT, dir.y * knock))
		sim.events.append({"t": "boar_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "dx": dir.x, "dz": dir.y,
			"moved": moved})


## Fighters standing in its body are pushed out sideways, like a wall. During
## a charge a fighter dodging (or untouchable) passes through instead.
func push_out(sim: RoundSim) -> void:
	if is_defeated():
		return
	var s := spine()
	var charging := act == Act.CHARGE or act == Act.SKID
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _touchable(f) or f.is_untouchable() or (charging and f.state == Fighter.State.DODGE):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var near := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		var d := p - near
		var min_dist := Rules.BOAR_HALF_WIDTH + f.stat("radius")
		var dist := d.length()
		if dist >= min_dist:
			continue
		var n := d / dist if dist > 0.0001 else Vector2(-facing.y, facing.x)
		var to := near + n * min_dist
		f.pos.x = to.x
		f.pos.z = to.y


# --- Snapshot ---------------------------------------------------------------

## Boss.to_snapshot() plus [lane from x, z, lane end x, z, lane stump,
## target, speed, wind-up length].
func to_snapshot() -> Array:
	return [kind, pos.x, pos.z, facing.x, facing.y, act, act_time, health, max_health,
		lane_from.x, lane_from.y, lane_end.x, lane_end.y, lane_stump, target, speed, windup]
