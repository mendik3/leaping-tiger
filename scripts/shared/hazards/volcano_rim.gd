extends Hazard
## Volcano Rim: lava cracks. Standing on a crack drains balance, so a fighter
## who lingers there flies further from the next swing.
##
## Draining balance is a server-only effect (ADR 0003: balance is not
## predicted). The drain depends only on the fixed crack lines in Rules, on
## fight_time and on the lava pools burst boulders leave.
##
## Boulders (Rules.VOLCANO_ROCK_*) stand on the rim like Bamboo Grove's
## stalks: solid (resolve_solid, a movement hook) and in the way of swings.
## Swings, Signature strikes, Shockwaves and fighters slammed into one crack
## it; after VOLCANO_ROCK_HITS cracks it glows for VOLCANO_ROCK_FUSE seconds and
## bursts, throwing everyone near it outward and leaving a lava pool. Which
## boulders still stand is synced in the snapshot, so the client predicts its
## own fighter against the same solids; the crack counts and fuse ride along
## for the view.
##
## Awakened (PropAwakening, Rules.VOLCANO_ROCK_WAKE_*): a fighter dashing into
## a standing boulder stops against it, as always, and lights its fuse: it
## breaks loose (no longer solid, synced in roll_mask so prediction agrees),
## rolls at the dasher's nearest opponent and bursts on reaching one of them,
## or when the fuse runs out, wherever it has got to. That burst spares the
## dasher and its teammates; its lava pool is left where it burst.

## Ids of fighters standing on a crack last tick, to send one "lava" event
## when a fighter steps onto one.
var _on_lava: Dictionary = {}

## Cracks each boulder has taken this Round.
var cracks: Array[int] = []
## fight_time a boulder took its last crack and started to glow, or -1.
var fuse_at: Array[float] = []
## Bit i set = boulder i has burst (no longer solid; a lava pool lies there).
var burst_mask: int = 0
## Server only: fighter id -> {boulder: true} it was slammed into this knockback.
var _slammed: Dictionary = {}
## Server only: fighter id -> its flat velocity last tick, while in knockback.
var _flying: Dictionary = {}
## Bit i set = boulder i is awake: knocked loose and rolling, fuse lit.
var roll_mask: int = 0
## Each boulder's centre: its spot, until it rolls (then where it bursts).
var rock_pos: Array[Vector2] = []
## Server only, per boulder while rolling: velocity, waker and target.
var roll_vel: Array[Vector2] = []
var roll_by: Array[int] = []
var roll_to: Array[int] = []
var _wake := PropAwakening.new()


func _init() -> void:
	var n := Rules.VOLCANO_ROCK_SPOTS.size()
	cracks.resize(n)
	fuse_at.resize(n)
	fuse_at.fill(-1.0)
	for i in n:
		rock_pos.append(Rules.VOLCANO_ROCK_SPOTS[i])
	roll_vel.resize(n)
	roll_by.resize(n)
	roll_to.resize(n)


func rock_count() -> int:
	return Rules.VOLCANO_ROCK_SPOTS.size()


func has_burst(i: int) -> bool:
	return burst_mask & (1 << i) != 0


func is_fusing(i: int) -> bool:
	return not has_burst(i) and fuse_at[i] >= 0.0


## Awake: knocked loose by a dash, rolling, its fuse lit (not solid).
func is_rolling(i: int) -> bool:
	return not has_burst(i) and roll_mask & (1 << i) != 0


## Whether boulder i stands solid in its spot.
func is_solid(i: int) -> bool:
	return not has_burst(i) and not is_rolling(i)


## Seconds from fuse_at to the burst: shorter cracked, longer awakened.
func fuse_time(i: int) -> float:
	return Rules.VOLCANO_ROCK_WAKE_FUSE if is_rolling(i) else Rules.VOLCANO_ROCK_FUSE


## Whether pos lies in the lava pool of a burst boulder.
func in_pool(pos: Vector3) -> bool:
	for i in rock_count():
		if has_burst(i) and Vector2(pos.x, pos.z).distance_to(rock_pos[i]) <= Rules.VOLCANO_POOL_RADIUS:
			return true
	return false


# --- Movement hook (shared, deterministic) --------------------------------

func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var out := pos
	for i in rock_count():
		if not is_solid(i):
			continue
		var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
		var min_dist := Rules.VOLCANO_ROCK_RADIUS + radius
		var d := Vector2(out.x - c.x, out.z - c.y)
		var dist := d.length()
		if dist >= min_dist:
			continue
		var n := d / dist if dist > 0.0001 else Vector2(1, 0)
		out.x = c.x + n.x * min_dist
		out.z = c.y + n.y * min_dist
	return out


# --- Server only ----------------------------------------------------------

func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for i in rock_count():
		if not is_solid(i):
			continue
		var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
		if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < Rules.VOLCANO_ROCK_RADIUS:
			return true
	return false


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	var done := {}
	var at := Vector2(by.pos.x, by.pos.z)
	var amount := Rules.VOLCANO_ROCK_CRACK_SHOCKWAVE
	if by.released_swing >= Rules.FULL_CHARGE:
		amount = Rules.VOLCANO_ROCK_CRACK_SPIN
	elif by.released_swing >= 0.0:
		amount = Rules.VOLCANO_ROCK_CRACK_SWING
	elif n >= 2:
		amount = Rules.VOLCANO_ROCK_CRACK_SIGNATURE
	for i in rock_count():
		if not is_solid(i) or skip.has(i):
			continue
		var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
		if not Hazard.in_sweep(at, by.facing, c, Rules.VOLCANO_ROCK_RADIUS, reach, half_arc_deg, width):
			continue
		done[i] = true
		_crack(sim, i, amount, by.id, c - at)
	return done


func _crack(sim: RoundSim, i: int, amount: int, by: int, dir: Vector2) -> void:
	if is_fusing(i) or has_burst(i):
		return
	cracks[i] = mini(cracks[i] + amount, Rules.VOLCANO_ROCK_HITS)
	if cracks[i] >= Rules.VOLCANO_ROCK_HITS:
		fuse_at[i] = sim.fight_time
	var d := dir.normalized() if dir.length() > 0.01 else Vector2(1, 0)
	var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
	sim.events.append({"t": "rock_crack", "i": i, "by": by, "left": Rules.VOLCANO_ROCK_HITS - cracks[i],
		"x": c.x, "z": c.y, "dx": d.x, "dz": d.y})


## Whether the point (x, z) of pos is on a crack.
static func on_crack(pos: Vector3) -> bool:
	return crack_distance(Vector2(pos.x, pos.z)) <= Rules.VOLCANO_CRACK_HALF_WIDTH


## Distance from p to the nearest crack line.
static func crack_distance(p: Vector2) -> float:
	var best := INF
	for crack: Array in Rules.VOLCANO_CRACKS:
		for i in crack.size() - 1:
			var a: Vector2 = crack[i]
			var b: Vector2 = crack[i + 1]
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## Whether the cracks are flaring at this fight time.
static func is_pulsing(fight_time: float) -> bool:
	return fmod(fight_time, Rules.VOLCANO_PULSE_PERIOD) >= Rules.VOLCANO_PULSE_PERIOD - Rules.VOLCANO_PULSE_TIME


## Balance drained per second on a crack at this fight time.
static func drain_rate(fight_time: float) -> float:
	var mult := Rules.VOLCANO_PULSE_MULT if is_pulsing(fight_time) else 1.0
	return Rules.VOLCANO_DRAIN_PER_SEC * mult


func round_step(sim: RoundSim) -> void:
	_slam_rocks(sim)
	_wake_rocks(sim)
	_roll_rocks(sim)
	_wake.remember(sim)
	for i in rock_count():
		# Sudden death's crumbling edge takes a boulder with it, unburst.
		if not has_burst(i) and rock_pos[i].length() > sim.arena_radius:
			burst_mask |= 1 << i
			sim.events.append({"t": "rock_fall", "i": i, "x": rock_pos[i].x, "z": rock_pos[i].y})
		if is_fusing(i) and sim.fight_time >= fuse_at[i] + fuse_time(i) - 0.0001:
			_burst(sim, i)
	var amount := drain_rate(sim.fight_time) * Rules.DT
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var burning := f.is_in() and f.pos.y <= Rules.VOLCANO_GROUND_HEIGHT and (on_crack(f.pos) or in_pool(f.pos))
		if burning:
			f.drain_balance(amount)
			if not _on_lava.has(id):
				sim.events.append({"t": "lava", "id": id, "x": f.pos.x, "z": f.pos.z})
			_on_lava[id] = true
		else:
			_on_lava.erase(id)



## A fighter flying in knockback that slams into a boulder (at least
## VOLCANO_ROCK_BODY_SPEED toward it, as it flew last tick: the rock has already
## stopped it) cracks it, once per knockback.
func _slam_rocks(sim: RoundSim) -> void:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var was: Vector2 = _flying.get(id, Vector2.ZERO)
		if f.state == Fighter.State.KNOCKBACK and f.is_in():
			_flying[id] = Vector2(f.vel.x, f.vel.z)
		else:
			_flying.erase(id)
		if not _flying.has(id) and was == Vector2.ZERO:
			_slammed.erase(id)
			continue
		var hit: Dictionary = _slammed.get(id, {})
		_slammed[id] = hit
		for i in rock_count():
			if hit.has(i) or not is_solid(i):
				continue
			var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
			var to := c - Vector2(f.pos.x, f.pos.z)
			var touch := Rules.VOLCANO_ROCK_RADIUS + f.stat("radius") + 0.05
			if to.length() > touch or f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			if was.dot(to.normalized()) < Rules.VOLCANO_ROCK_BODY_SPEED:
				continue
			hit[i] = true
			_crack(sim, i, Rules.VOLCANO_ROCK_CRACK_BODY, id, to)


## Wakes each solid, unlit boulder a fighter dashes into this tick.
func _wake_rocks(sim: RoundSim) -> void:
	for i in rock_count():
		if not is_solid(i) or is_fusing(i):
			continue
		var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
		var by := _wake.dasher_through(sim, c, Rules.VOLCANO_ROCK_RADIUS, 0.0, true, true)
		if by == null:
			continue
		var to := PropAwakening.nearest_opponent(sim, by, c)
		if to == null:
			continue
		roll_mask |= 1 << i
		fuse_at[i] = sim.fight_time
		roll_by[i] = by.id
		roll_to[i] = to.id
		var at := Vector2(to.pos.x, to.pos.z)
		var dir := (at - c).normalized() if at.distance_to(c) > 0.01 else by.facing
		roll_vel[i] = dir * Rules.VOLCANO_ROCK_WAKE_SPEED * 0.5
		sim.events.append({"t": "prop_wake", "k": "rock", "i": i, "by": by.id, "to": to.id, "x": c.x, "z": c.y})


## Each rolling boulder homes on its target and bursts on the first of the
## dasher's opponents it reaches.
func _roll_rocks(sim: RoundSim) -> void:
	for i in rock_count():
		if not is_rolling(i):
			continue
		var by: Fighter = sim.fighters.get(roll_by[i])
		var to: Fighter = sim.fighters.get(roll_to[i])
		if by != null and not PropAwakening.can_target(sim, by, to):
			to = PropAwakening.nearest_opponent(sim, by, rock_pos[i])
			roll_to[i] = to.id if to != null else 0
		if to != null:
			roll_vel[i] = PropAwakening.home(roll_vel[i], rock_pos[i], Vector2(to.pos.x, to.pos.z),
				Rules.VOLCANO_ROCK_WAKE_TURN, Rules.VOLCANO_ROCK_WAKE_SPEED, Rules.WAKE_ACCEL)
		rock_pos[i] += roll_vel[i] * Rules.DT
		if by == null:
			continue
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not PropAwakening.is_opponent(sim, by, f) or f.state == Fighter.State.DODGE:
				continue
			if f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			if Vector2(f.pos.x, f.pos.z).distance_to(rock_pos[i]) <= Rules.VOLCANO_ROCK_RADIUS + f.stat("radius"):
				if f.is_parrying():
					var target := PropAwakening.parry(sim, f, by, rock_pos[i], "rock", i)
					roll_by[i] = f.id
					roll_to[i] = target.id if target != null else 0
					var dir := PropAwakening.return_direction(rock_pos[i], target, -roll_vel[i])
					roll_vel[i] = dir * Rules.VOLCANO_ROCK_WAKE_SPEED
					fuse_at[i] = sim.fight_time
				else:
					_burst(sim, i)
				break


## Boulder i bursts: everyone near is thrown outward and shaken (an awakened
## one spares the fighter that woke it and that fighter's teammates).
func _burst(sim: RoundSim, i: int) -> void:
	var by: Fighter = sim.fighters.get(roll_by[i]) if is_rolling(i) else null
	burst_mask |= 1 << i
	var c: Vector2 = rock_pos[i]
	sim.events.append({"t": "rock_burst", "i": i, "x": c.x, "z": c.y, "wake": by != null})
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.is_untouchable() or f.state == Fighter.State.DODGE:
			continue
		if by != null and (f == by or sim.is_ally(by, f)):
			continue
		var d := Vector2(f.pos.x, f.pos.z) - c
		var dist := d.length()
		if dist > Rules.VOLCANO_BURST_RADIUS + f.stat("radius") or f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		var out := d / dist if dist > 0.01 else c.normalized()
		var k := lerpf(1.0, Rules.VOLCANO_BURST_EDGE, clampf(dist / Rules.VOLCANO_BURST_RADIUS, 0.0, 1.0))
		var s := Rules.VOLCANO_BURST_SPEED * k / f.stat("weight")
		f.drain_balance(Rules.VOLCANO_BURST_DRAIN * k)
		f.launch(Vector3(out.x * s, s * Rules.VOLCANO_BURST_LIFT, out.y * s))
		sim.events.append({"t": "burst_hit", "i": i, "id": f.id})


## Steer bots away from a glowing boulder and off the lava pools.
func bot_avoid(pos: Vector3) -> Vector2:
	var away := Vector2.ZERO
	var p := Vector2(pos.x, pos.z)
	for i in rock_count():
		var d := p - rock_pos[i]
		var keep := 0.0
		if is_fusing(i):
			keep = Rules.VOLCANO_BURST_RADIUS + 1.0
		elif has_burst(i):
			keep = Rules.VOLCANO_POOL_RADIUS + 0.6
		var room := keep - d.length()
		if room > 0.0:
			away += (d.normalized() if d.length() > 0.01 else Vector2(1, 0)) * room
	return away


# --- Sync -----------------------------------------------------------------

func wake_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in rock_count():
		if is_solid(i) and not is_fusing(i):
			out.append(Rules.VOLCANO_ROCK_SPOTS[i])
	return out


## [burst_mask, cracks of each boulder..., fuse_at of each boulder...,
## roll_mask, then x, z of each boulder]
func to_array() -> Array:
	var a: Array = [burst_mask]
	a.append_array(cracks)
	a.append_array(fuse_at)
	a.append(roll_mask)
	for p in rock_pos:
		a.append_array([p.x, p.y])
	return a


func apply_array(a: Array) -> void:
	var n := rock_count()
	burst_mask = int(a[0]) if a.size() > 0 else 0
	for i in n:
		cracks[i] = int(a[1 + i]) if a.size() > 1 + i else 0
		fuse_at[i] = float(a[1 + n + i]) if a.size() > 1 + n + i else -1.0
	var r := 1 + 2 * n
	roll_mask = int(a[r]) if a.size() > r else 0
	for i in n:
		var k := r + 1 + i * 2
		rock_pos[i] = Vector2(float(a[k]), float(a[k + 1])) if a.size() > k + 1 else Rules.VOLCANO_ROCK_SPOTS[i]
