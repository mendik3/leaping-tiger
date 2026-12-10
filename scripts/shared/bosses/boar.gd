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
## - Its moves are not all charges (its seeded RNG picks, never its first):
##   a GROUND POUND (POUND_WINDUP rearing up as the Telegraph, then POUND: a
##   Quake ring, or three in its Rage, rolls out across the floor; Dodge
##   over each), and a FEINT (a charge's wind-up ends in a short harmless
##   lurch, then a quick second wind-up at whoever it picks now).
## - Its RAGE, below Rules.BOAR_RAGE_AT of its health: each charge is a
##   Rampage of several in a row (a Crash ends it), every wind-up flings mud
##   globs that land where fighters stood and leave Mud puddles that slow
##   them, it Ground Pounds more and shakes off a stun sooner.
## - A fighter it hits at zero Balance is Smashed (Boss.hit_fighter), and as
##   its health falls the Grove's rim crumbles inward (Rules.BOAR_FLOOR).
## - DEFEATED once its health is gone.

## New acts go at the end (the client maps each to a clip by number).
enum Act { IDLE, WINDUP, CHARGE, SKID, CRASH, STUNNED, BACKOFF, DEFEATED, POUND_WINDUP, POUND, FEINT }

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
## Moves started so far (its first is always a plain charge).
var moves: int = 0
## Whether this wind-up ends in a Feint instead of a charge.
var feint: bool = false
## Its Rage (below Rules.BOAR_RAGE_AT of its health), and in a Rampage the
## charges still to come after this one (-1: not in a Rampage).
var raging: bool = false
var rampage_left: int = -1
## Quake rings rolling out: {"x", "z" (its centre), "r" (radius), "wait"
## (seconds until it starts), "struck": {fighter id: true}}.
var rings: Array[Dictionary] = []
## Mud globs in flight: {"fx", "fz" (thrown from), "tx", "tz" (lands at), "t"}.
var globs: Array[Dictionary] = []
## Mud puddles on the floor: {"x", "z", "left" (seconds)}.
var mud: Array[Dictionary] = []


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


func is_raging() -> bool:
	return raging


func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	var dealt := super.take_damage(sim, by, amount)
	if dealt > 0.0 and not is_defeated() and not raging and health < max_health * Rules.BOAR_RAGE_AT:
		raging = true
		sim.events.append({"t": "boar_rage", "x": pos.x, "z": pos.z})
	return dealt


func damage_mult() -> float:
	return Rules.BOAR_STUN_DAMAGE_MULT if is_stunned() else Rules.BOAR_GUARD_MULT


## Whether its lane is live: shown while it winds up, dangerous while it runs.
func has_lane() -> bool:
	return act == Act.WINDUP or act == Act.CHARGE or act == Act.SKID


func charge_speed() -> float:
	return lerpf(Rules.BOAR_CHARGE_SPEED, Rules.BOAR_CHARGE_SPEED_MAX, rage())


## Its Grove's floor radius for the health it has left (Rules.BOAR_FLOOR).
func floor_for_health() -> float:
	var h := health / maxf(max_health, 0.001)
	var k := 0
	for at: float in Rules.BOAR_FLOOR_AT:
		if h < at:
			k += 1
	return Rules.BOAR_FLOOR[k]


func windup_time() -> float:
	return lerpf(Rules.BOAR_WINDUP_TIME, Rules.BOAR_WINDUP_MIN, rage())


func boss_step(sim: RoundSim) -> void:
	act_time += Rules.DT
	shrink_floor(sim)
	if act != Act.CHARGE and act != Act.SKID and act != Act.FEINT:
		_keep_on_floor(sim)
	match act:
		Act.IDLE:
			if act_time >= rest - 0.0001:
				_next_move(sim)
		Act.POUND_WINDUP:
			if act_time >= windup - 0.0001:
				_slam(sim)
		Act.POUND:
			if act_time >= Rules.BOAR_POUND_RECOVER - 0.0001:
				rest = Rules.BOAR_IDLE_TIME
				_set_act(Act.IDLE)
		Act.FEINT:
			_feint(sim)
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
			if act_time >= stun_time() - 0.0001:
				_set_act(Act.BACKOFF)
		Act.BACKOFF:
			_backoff()
	if act == Act.CHARGE or act == Act.SKID:
		_ram(sim)
	_step_rings(sim)
	_step_globs(sim)
	_step_mud(sim)


## How long a Crash leaves it Stunned (shorter in its Rage).
func stun_time() -> float:
	return Rules.BOAR_RAGE_STUN_TIME if raging else Rules.BOAR_STUN_TIME


func _set_act(a: int) -> void:
	act = a
	act_time = 0.0


func _defeat(sim: RoundSim, by: Fighter) -> void:
	speed = 0.0
	rings.clear()
	globs.clear()
	_set_act(Act.DEFEATED)
	super._defeat(sim, by)


# --- The loop -------------------------------------------------------------------

## The fighters in play, in RoundSim's order (the same on every peer).
func _in_play(sim: RoundSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	return ids


## After a rest: a Ground Pound now and then, else a charge (a Feint now and
## then). Its first move is always a plain charge.
func _next_move(sim: RoundSim) -> void:
	if _in_play(sim).is_empty():
		return  # nobody to go for: it waits
	moves += 1
	var pound := Rules.BOAR_RAGE_POUND_CHANCE if raging else Rules.BOAR_POUND_CHANCE
	if moves > 1 and _rng.randf() < pound:
		_start_pound(sim)
		return
	_pick_target(sim, windup_time(), moves > 1 and _rng.randf() < Rules.BOAR_FEINT_CHANCE)


## Picks the next target among the fighters in play. With a choice it rerolls
## once off the last target. Winds up for `length`; `feinting`: it ends in a
## Feint. In its Rage every wind-up flings mud.
func _pick_target(sim: RoundSim, length: float, feinting := false) -> void:
	var ids := _in_play(sim)
	if ids.is_empty():
		rest = Rules.BOAR_IDLE_TIME
		rampage_left = -1
		_set_act(Act.IDLE)
		return  # nobody to charge: it waits
	var pick := ids[_rng.randi_range(0, ids.size() - 1)]
	if pick == last_target and ids.size() > 1:
		pick = ids[_rng.randi_range(0, ids.size() - 1)]
	target = pick
	last_target = pick
	windup = length
	feint = feinting
	_set_act(Act.WINDUP)
	_plan_lane(sim)
	sim.events.append({"t": "boar_windup", "to": target, "x": pos.x, "z": pos.z, "w": windup})
	if raging:
		_fling_mud(sim, ids)


func _windup(sim: RoundSim) -> void:
	var f: Fighter = sim.fighters.get(target)
	if act_time < windup - Rules.BOAR_LOCK_TIME and f != null and f.is_in() and not f.is_hidden():
		var want := Vector2(f.pos.x - pos.x, f.pos.z - pos.z)
		if want.length() > 0.05:
			var turn := clampf(facing.angle_to(want), -Rules.BOAR_TURN_RATE * Rules.DT, Rules.BOAR_TURN_RATE * Rules.DT)
			facing = facing.rotated(turn).normalized()
	_plan_lane(sim)
	if act_time >= windup - 0.0001 and feint:
		# The Feint: a short lurch, then a quick second wind-up.
		feint = false
		speed = Rules.BOAR_FEINT_SPEED
		_set_act(Act.FEINT)
		sim.events.append({"t": "boar_feint", "x": pos.x, "z": pos.z, "fx": facing.x, "fz": facing.y})
		return
	if act_time >= windup - 0.0001:
		speed = minf(Rules.BOAR_CHARGE_START, charge_speed())
		struck.clear()
		if raging and rampage_left < 0:
			rampage_left = Rules.BOAR_RAMPAGE_CHARGES - 1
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


## As the Grove crumbles, a boar standing by the old rim steps in with it.
func _keep_on_floor(sim: RoundSim) -> void:
	var at := Vector2(pos.x, pos.z)
	var limit := _edge_limit(sim)
	if at.length() > limit:
		_move_to(at.limit_length(limit))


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
		if rampage_left > 0:
			# Rampaging: straight into the next charge.
			rampage_left -= 1
			_pick_target(sim, Rules.BOAR_RAMPAGE_WINDUP)
		else:
			rampage_left = -1
		return
	_move_by(step)


func _crash(sim: RoundSim) -> void:
	var at_stump := lane_stump
	rampage_left = -1  # a stump ends a Rampage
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


# --- Ground Pound, Feint and mud ---------------------------------------------------

func _start_pound(sim: RoundSim) -> void:
	target = NO_TARGET
	windup = Rules.BOAR_RAGE_POUND_WINDUP if raging else Rules.BOAR_POUND_WINDUP
	_set_act(Act.POUND_WINDUP)
	sim.events.append({"t": "boar_pound_windup", "w": windup, "n": _ring_count(), "x": pos.x, "z": pos.z})


func _ring_count() -> int:
	return Rules.BOAR_RAGE_RINGS if raging else 1


## It slams down: its Quake rings start from here, one after another.
func _slam(sim: RoundSim) -> void:
	for k in _ring_count():
		rings.append({"x": pos.x, "z": pos.z, "r": Rules.BOAR_HALF_WIDTH, "wait": Rules.BOAR_RING_GAP * float(k),
			"struck": {}})
	_set_act(Act.POUND)
	sim.events.append({"t": "boar_pound", "n": _ring_count(), "x": pos.x, "z": pos.z})


## Each ring rolls out until it is past the floor's far side, hitting each
## fighter on the ground it crosses once.
func _step_rings(sim: RoundSim) -> void:
	for i in range(rings.size() - 1, -1, -1):
		var g: Dictionary = rings[i]
		if float(g["wait"]) > 0.0:
			g["wait"] = float(g["wait"]) - Rules.DT
			if float(g["wait"]) <= 0.0001:
				g["wait"] = 0.0
				sim.events.append({"t": "boar_ring", "x": float(g["x"]), "z": float(g["z"])})
			continue
		var c := Vector2(float(g["x"]), float(g["z"]))
		var prev := float(g["r"])
		var r := prev + Rules.BOAR_RING_SPEED * Rules.DT
		g["r"] = r
		if r - Rules.BOAR_RING_HALF > sim.arena_radius + c.length():
			rings.remove_at(i)
			continue
		var struck_by: Dictionary = g["struck"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if struck_by.has(id) or not _on_ground(f, Rules.BOAR_RING_HEIGHT):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			var d := p.distance_to(c)
			var fr := f.stat("radius") * Rules.BOAR_RING_FOOT
			if d + fr < prev - Rules.BOAR_RING_HALF or d - fr > r + Rules.BOAR_RING_HALF:
				continue
			struck_by[id] = true
			var out := (p - c) / d if d > 0.01 else facing
			var moved := hit_fighter(sim, f, out, Rules.BOAR_RING_KNOCK, Rules.BOAR_RING_DRAIN, Rules.BOAR_RING_LIFT)
			sim.events.append({"t": "boar_ring_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "moved": moved,
				"smash": f.smashed})


## Whether fighter f is on the ground where a ring or mud can reach it (not
## dodging, hanging on or untouchable).
static func _on_ground(f: Fighter, height: float) -> bool:
	return f.is_in() and f.pos.y <= height and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


## The Feint's lurch: forward along the lane a moment (never past its end),
## then a quick second wind-up at whoever it picks now.
func _feint(sim: RoundSim) -> void:
	_move_by(minf(speed * Rules.DT, maxf(0.0, _left())))
	if act_time >= Rules.BOAR_FEINT_TIME - 0.0001:
		speed = 0.0
		_pick_target(sim, Rules.BOAR_FEINT_WINDUP)


## In its Rage: mud globs flung at up to Rules.BOAR_MUD_GLOBS fighters, each
## landing where that fighter stands now.
func _fling_mud(sim: RoundSim, ids: Array[int]) -> void:
	var pick := ids.duplicate()
	var limit := maxf(0.5, sim.arena_radius - Rules.BOAR_MUD_RIM_INSET)
	for k in mini(Rules.BOAR_MUD_GLOBS, pick.size()):
		var f: Fighter = sim.fighters[pick.pop_at(_rng.randi_range(0, pick.size() - 1))]
		var to := Vector2(f.pos.x, f.pos.z).limit_length(limit)
		globs.append({"fx": pos.x, "fz": pos.z, "tx": to.x, "tz": to.y, "t": 0.0})
	sim.events.append({"t": "boar_mud", "n": mini(Rules.BOAR_MUD_GLOBS, ids.size()), "x": pos.x, "z": pos.z})


func _step_globs(sim: RoundSim) -> void:
	for i in range(globs.size() - 1, -1, -1):
		var g: Dictionary = globs[i]
		g["t"] = float(g["t"]) + Rules.DT
		if float(g["t"]) < Rules.BOAR_MUD_FLIGHT - 0.0001:
			continue
		globs.remove_at(i)
		var at := Vector2(float(g["tx"]), float(g["tz"]))
		var from := Vector2(float(g["fx"]), float(g["fz"]))
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not _on_ground(f, Rules.BOAR_TOUCH_HEIGHT):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(at) > Rules.BOAR_MUD_HIT_RADIUS + f.stat("radius"):
				continue
			var dir := (p - at).normalized() if p.distance_to(at) > 0.05 else (at - from).normalized()
			var moved := hit_fighter(sim, f, dir, Rules.BOAR_MUD_KNOCK, Rules.BOAR_MUD_DRAIN, Rules.BOAR_MUD_LIFT)
			sim.events.append({"t": "boar_mud_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "moved": moved,
				"smash": f.smashed})
		mud.append({"x": at.x, "z": at.y, "left": Rules.BOAR_MUD_TIME})
		if mud.size() > Rules.BOAR_MUD_MAX:
			mud.remove_at(0)
		sim.events.append({"t": "boar_mud_land", "x": at.x, "z": at.y})


## Mud puddles dry up; a fighter standing in one is slowed (as by cheese).
func _step_mud(sim: RoundSim) -> void:
	for i in range(mud.size() - 1, -1, -1):
		var m: Dictionary = mud[i]
		m["left"] = float(m["left"]) - Rules.DT
		if float(m["left"]) <= 0.0:
			mud.remove_at(i)
	if mud.is_empty():
		return
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.BOAR_TOUCH_HEIGHT:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		for m: Dictionary in mud:
			if p.distance_to(Vector2(float(m["x"]), float(m["z"]))) <= Rules.BOAR_MUD_RADIUS + f.stat("radius") * Rules.BOAR_MUD_FOOT:
				f.slow_time = maxf(f.slow_time, Rules.BOAR_MUD_SLOW_TIME)
				break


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
		var moved := hit_fighter(sim, f, dir, Rules.BOAR_HIT_KNOCK * share, Rules.BOAR_HIT_DRAIN * share,
			Rules.BOAR_HIT_LIFT)
		sim.events.append({"t": "boar_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "dx": dir.x, "dz": dir.y,
			"moved": moved, "smash": f.smashed})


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

## Boss.to_snapshot() plus [9 lane from x, 10 z, 11 lane end x, 12 z, 13 lane
## stump, 14 target, 15 speed, 16 wind-up length, 17 raging, 18 rings (flat
## x, z, radius, wait, ...), 19 mud globs (flat from x, z, to x, z, time, ...),
## 20 mud puddles (flat x, z, seconds left, ...)].
func to_snapshot() -> Array:
	var ring_flat := PackedFloat32Array()
	for g: Dictionary in rings:
		ring_flat.append_array(PackedFloat32Array([g["x"], g["z"], g["r"], g["wait"]]))
	var glob_flat := PackedFloat32Array()
	for g: Dictionary in globs:
		glob_flat.append_array(PackedFloat32Array([g["fx"], g["fz"], g["tx"], g["tz"], g["t"]]))
	var mud_flat := PackedFloat32Array()
	for m: Dictionary in mud:
		mud_flat.append_array(PackedFloat32Array([m["x"], m["z"], m["left"]]))
	return [kind, pos.x, pos.z, facing.x, facing.y, act, act_time, health, max_health,
		lane_from.x, lane_from.y, lane_end.x, lane_end.y, lane_stump, target, speed, windup, raging,
		ring_flat, glob_flat, mud_flat]
