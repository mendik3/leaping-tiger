extends Hazard
## Frozen Pond: a disc of ice (Rules.ICE_RADIUS) in the middle of a snowy
## arena. On the ice, knockback slides much further (Rules.ICE_FRICTION_MULT)
## and walking is a little quicker (Rules.ICE_MOVE_MULT). Off it, nothing
## changes. The pond never moves, so the hazard has no round-time state and
## both hooks are pure functions of the position (safe for prediction).


static func on_ice(pos: Vector3) -> bool:
	return pos.x * pos.x + pos.z * pos.z <= Rules.ICE_RADIUS * Rules.ICE_RADIUS


func move_mult(pos: Vector3) -> float:
	return Rules.ICE_MOVE_MULT if on_ice(pos) else 1.0


func friction_mult(pos: Vector3) -> float:
	return Rules.ICE_FRICTION_MULT if on_ice(pos) else 1.0


# --- Thin ice (server only) -------------------------------------------------
# Patches of thin ice (Rules.ICE_THIN_*) crack when a Swing, a Signature strike
# or a Shockwave sweeps over them, or a fighter slides across in knockback.
# After ICE_THIN_HITS cracks a patch is a hole for the rest of the Round, and a
# fighter on the ground that steps into a hole is dunked: thrown up and out of
# it, soaked and shaken (balance lost). Being dunked is a launch, which only
# the server decides (ADR 0003): the hole is not a movement hook, so client
# prediction is unchanged. Cracks ride in the snapshot for the client view.

## Cracks each patch has taken this Round (ICE_THIN_HITS = a hole).
var cracks: Array[int] = []
## Server only: fighter id -> {patch: true} it has slid across in this knockback.
var _slid: Dictionary = {}
## Server only: fighter id -> fight_time it was last dunked.
var _dunked: Dictionary = {}

# Awakened thin ice (PropAwakening, Rules.ICE_WAKE_*): a fighter dashing
# across an unbroken patch sends a jade frost crack racing from it at the
# dasher's nearest opponent; reaching them, it flash-freezes their feet (a
# straight-up pop in a block of ice and balance lost). A launch, so server
# only; the crack's tip rides in the snapshot for the client view.
## Seconds left of the frost crack racing from each patch (0: none).
var run_left: Array[float] = []
## Where each patch's frost crack has got to, and its velocity.
var run_pos: Array[Vector2] = []
var run_vel: Array[Vector2] = []
var run_by: Array[int] = []
var run_to: Array[int] = []
## Server only: seconds before each patch can wake again.
var wake_cd: Array[float] = []
var _wake := PropAwakening.new()


func _init() -> void:
	var n := Rules.ICE_THIN_SPOTS.size()
	cracks.resize(n)
	run_left.resize(n)
	run_pos.resize(n)
	run_vel.resize(n)
	run_by.resize(n)
	run_to.resize(n)
	wake_cd.resize(n)


func is_hole(i: int) -> bool:
	return cracks[i] >= Rules.ICE_THIN_HITS


## Whether pos is over an open hole.
func in_hole(pos: Vector3) -> bool:
	for i in cracks.size():
		if is_hole(i) and Vector2(pos.x, pos.z).distance_to(Rules.ICE_THIN_SPOTS[i]) <= Rules.ICE_HOLE_RADIUS:
			return true
	return false


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	var done := {}
	if by.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
		return done
	var at := Vector2(by.pos.x, by.pos.z)
	var amount := Rules.ICE_CRACK_SHOCKWAVE
	if by.released_swing >= Rules.FULL_CHARGE:
		amount = Rules.ICE_CRACK_SPIN
	elif by.released_swing >= 0.0:
		amount = Rules.ICE_CRACK_SWING
	elif n >= 2:
		amount = Rules.ICE_CRACK_SIGNATURE
	for i in cracks.size():
		if is_hole(i) or skip.has(i):
			continue
		var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
		if not Hazard.in_sweep(at, by.facing, c, Rules.ICE_THIN_RADIUS, reach, half_arc_deg, width):
			continue
		done[i] = true
		_crack(sim, i, amount, by.id, c - at)
	return done


func _crack(sim: RoundSim, i: int, amount: int, by: int, dir: Vector2) -> void:
	if is_hole(i):
		return
	cracks[i] = mini(cracks[i] + amount, Rules.ICE_THIN_HITS)
	var d := dir.normalized() if dir.length() > 0.01 else Vector2(1, 0)
	var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
	sim.events.append({"t": "ice_crack", "i": i, "by": by, "left": Rules.ICE_THIN_HITS - cracks[i],
		"x": c.x, "z": c.y, "dx": d.x, "dz": d.y})


func round_step(sim: RoundSim) -> void:
	_wake_patches(sim)
	_run_cracks(sim)
	_wake.remember(sim)
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in():
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		# A fighter sliding (or landing) in knockback cracks each patch it crosses, once.
		if f.state == Fighter.State.KNOCKBACK and f.pos.y <= Rules.ICE_DUNK_MAX_HEIGHT:
			var slid: Dictionary = _slid.get(id, {})
			_slid[id] = slid
			for i in cracks.size():
				if slid.has(i) or is_hole(i):
					continue
				if p.distance_to(Rules.ICE_THIN_SPOTS[i]) <= Rules.ICE_THIN_RADIUS:
					slid[i] = true
					_crack(sim, i, Rules.ICE_CRACK_BODY, id, Vector2(f.vel.x, f.vel.z))
		elif f.state != Fighter.State.KNOCKBACK:
			_slid.erase(id)
		# Into the water and straight back out.
		if f.pos.y > Rules.ICE_DUNK_MAX_HEIGHT or f.state == Fighter.State.DODGE or f.is_untouchable():
			continue
		if sim.fight_time - float(_dunked.get(id, -99.0)) < Rules.ICE_DUNK_COOLDOWN:
			continue
		for i in cracks.size():
			var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
			if not is_hole(i) or p.distance_to(c) > Rules.ICE_HOLE_RADIUS:
				continue
			var out := (p - c).normalized() if p.distance_to(c) > 0.01 else p.normalized()
			if out.length_squared() < 0.0001:
				out = Vector2(1, 0)
			var push := out * Rules.ICE_DUNK_PUSH / f.stat("weight")
			# A rooted Crane stays put, but it is soaked all the same.
			f.drain_balance(Rules.ICE_DUNK_DRAIN)
			f.launch(Vector3(push.x, Rules.ICE_DUNK_LIFT, push.y))
			_dunked[id] = sim.fight_time
			sim.events.append({"t": "dunk", "i": i, "id": f.id, "x": f.pos.x, "z": f.pos.z})
			break


## Wakes each unbroken, rested patch a fighter dashes across this tick.
func _wake_patches(sim: RoundSim) -> void:
	for i in cracks.size():
		wake_cd[i] = maxf(0.0, wake_cd[i] - Rules.DT)
		if is_hole(i) or run_left[i] > 0.0 or wake_cd[i] > 0.0:
			continue
		var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
		if c.length() > sim.arena_radius:
			continue
		var by := _wake.dasher_through(sim, c, Rules.ICE_THIN_RADIUS, 0.0, false)
		if by == null:
			continue
		var to := PropAwakening.nearest_opponent(sim, by, c)
		if to == null:
			continue
		run_left[i] = Rules.ICE_WAKE_TIME
		run_pos[i] = c
		var at := Vector2(to.pos.x, to.pos.z)
		run_vel[i] = (at - c).normalized() * Rules.ICE_WAKE_SPEED if at.distance_to(c) > 0.01 else by.facing * Rules.ICE_WAKE_SPEED
		run_by[i] = by.id
		run_to[i] = to.id
		sim.events.append({"t": "prop_wake", "k": "ice", "i": i, "by": by.id, "to": to.id, "x": c.x, "z": c.y})


## Each racing frost crack homes on its target and freezes the first of the
## dasher's opponents on the ground that its tip reaches.
func _run_cracks(sim: RoundSim) -> void:
	for i in cracks.size():
		if run_left[i] <= 0.0:
			continue
		run_left[i] = maxf(0.0, run_left[i] - Rules.DT)
		var by: Fighter = sim.fighters.get(run_by[i])
		var to: Fighter = sim.fighters.get(run_to[i])
		if by != null and not PropAwakening.can_target(sim, by, to):
			to = PropAwakening.nearest_opponent(sim, by, run_pos[i])
			run_to[i] = to.id if to != null else 0
		if to != null:
			run_vel[i] = PropAwakening.home(run_vel[i], run_pos[i], Vector2(to.pos.x, to.pos.z),
				Rules.ICE_WAKE_TURN, Rules.ICE_WAKE_SPEED, 1000.0)
		run_pos[i] += run_vel[i] * Rules.DT
		if by != null:
			for id in sim.fighters:
				var f: Fighter = sim.fighters[id]
				if not PropAwakening.is_opponent(sim, by, f) or f.state == Fighter.State.DODGE:
					continue
				if f.pos.y > Rules.SHOCK_MAX_HEIGHT:
					continue  # jumped the crack
				if Vector2(f.pos.x, f.pos.z).distance_to(run_pos[i]) > Rules.ICE_WAKE_REACH + f.stat("radius") * 0.5:
					continue
				if f.is_parrying():
					var target := PropAwakening.parry(sim, f, by, run_pos[i], "ice", i)
					run_by[i] = f.id
					run_to[i] = target.id if target != null else 0
					var dir := PropAwakening.return_direction(run_pos[i], target, -run_vel[i])
					run_vel[i] = dir * Rules.ICE_WAKE_SPEED
					run_left[i] = Rules.ICE_WAKE_TIME
					break
				f.drain_balance(Rules.ICE_WAKE_DRAIN)
				f.launch(Vector3(0.0, Rules.ICE_WAKE_LIFT, 0.0))  # a rooted Crane is frozen all the same
				sim.events.append({"t": "ice_freeze", "i": i, "id": f.id, "by": by.id, "x": f.pos.x, "z": f.pos.z})
				run_left[i] = 0.0
				break
		if run_pos[i].length() > sim.arena_radius:
			run_left[i] = 0.0
		if run_left[i] <= 0.0:
			wake_cd[i] = Rules.WAKE_COOLDOWN


func wake_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in cracks.size():
		if not is_hole(i) and run_left[i] <= 0.0 and wake_cd[i] <= 0.0:
			out.append(Rules.ICE_THIN_SPOTS[i])
	return out


## Steer bots clear of open holes.
func bot_avoid(pos: Vector3) -> Vector2:
	var away := Vector2.ZERO
	var p := Vector2(pos.x, pos.z)
	for i in cracks.size():
		if not is_hole(i):
			continue
		var d := p - (Rules.ICE_THIN_SPOTS[i] as Vector2)
		var room := Rules.ICE_THIN_RADIUS + 1.0 - d.length()
		if room > 0.0:
			away += (d.normalized() if d.length() > 0.01 else Vector2(1, 0)) * room
	return away


## [cracks of each patch..., then per patch: frost crack seconds left, x, z]
func to_array() -> Array:
	var a: Array = []
	a.append_array(cracks)
	for i in cracks.size():
		a.append_array([run_left[i], run_pos[i].x, run_pos[i].y])
	return a


func apply_array(a: Array) -> void:
	var n := cracks.size()
	for i in n:
		cracks[i] = int(a[i]) if a.size() > i else 0
		var k := n + i * 3
		run_left[i] = float(a[k]) if a.size() > k + 2 else 0.0
		run_pos[i] = Vector2(float(a[k + 1]), float(a[k + 2])) if a.size() > k + 2 else Vector2.ZERO
