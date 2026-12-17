class_name JunkDeck
extends Hazard
## The Drifting Junk, the Giant Octopus's arena in Boss Rush (docs/boss-octopus.md):
## the round deck of a fishing junk on a misty sea, its mast a solid post in
## the middle (like a Stump, but it never breaks), the ship's rail round the
## rim and the sea beyond it (a Ring-out).
##
## Its Hazard is the deck tilt. The octopus (its Boss) owns the heave: it
## calls heave(direction, strength) to pull one rail down. This arena owns the
## rest:
## - the tilt (a plain Vector2 pointing at the low side, length 0..1 of
##   Rules.JUNK_TILT_MAX_DEG) leans toward the pull at Rules.JUNK_TILT_RATE
##   and settles back at Rules.JUNK_SETTLE_RATE once the pull is smaller;
## - the slide: drift() moves every fighter on the deck downhill, harder the
##   steeper the tilt and the nearer the low rail (Rules.JUNK_SLIDE_*);
## - the righting: grounded fighters on the high side wear the pull down
##   (Rules.JUNK_RIGHT_RATE, by weight and how far uphill they stand), so the
##   more of the team holds the high side, the sooner the deck is level;
## - the rail grip spots the tentacles hold (grip_spot) and the mast;
## - the cargo crates (Rules.JUNK_CRATE_*): lashed down at their spots, solid,
##   through the front nine; once the octopus calls loose_crates() (its back
##   nine) they slide downhill whenever the deck leans past
##   Rules.JUNK_CRATE_GRIP, stop against the mast, the rail and each other
##   (never overboard: they are only obstacles), and shove the fighters they
##   run into (a shove, not a strike).
##
## Like every hazard on every peer (ADR 0011): all of it is plain state here,
## stepped in round_step() from the fighters in RoundSim order, saved with the
## simulation, and drift() / resolve_solid() / ground_height() are pure
## functions of it.

## Points at the deck's low side; length 0..1 (1 = Rules.JUNK_TILT_MAX_DEG).
var tilt: Vector2 = Vector2.ZERO
## The octopus's pull: how hard (0..1, 0 = none) and toward which rail (unit).
var pull: float = 0.0
var pull_dir: Vector2 = Vector2(0, -1)
## The cargo crates, in Rules.JUNK_CRATE_SPOTS order: where each stands and
## how fast it slides (m/s; zero while lashed).
var crate_pos: Array[Vector2] = []
var crate_vel: Array[Vector2] = []
## Seconds since loose_crates() (-1: still lashed down).
var crate_time: float = -1.0


func _init() -> void:
	_lash_crates()


func _lash_crates() -> void:
	crate_pos.clear()
	crate_vel.clear()
	for p: Vector2 in Rules.JUNK_CRATE_SPOTS:
		crate_pos.append(p)
		crate_vel.append(Vector2.ZERO)
	crate_time = -1.0


# --- The Boss's API -----------------------------------------------------------

## The octopus heaves: it pulls the rail in `direction` (from the centre; any
## length, usually grip_dir(i)) down with `strength` (0..1; 1 = full tilt,
## less with tentacles severed). The deck leans there over the next ticks.
## Call it once per Heave: the pull then holds until the team on the high side
## wears it down or the octopus lets go with heave(direction, 0.0). A new
## heave replaces the old pull.
func heave(direction: Vector2, strength: float) -> void:
	if direction.length_squared() > 0.000001:
		pull_dir = direction.normalized()
	pull = clampf(strength, 0.0, 1.0)


## The back nine: the lashings come off and the cargo crates slide with the
## deck's tilt from now on. Calling it again does nothing.
func loose_crates() -> void:
	if crate_time < 0.0:
		crate_time = 0.0


## Whether the crates are loose (the back nine).
func crates_loose() -> bool:
	return crate_time >= 0.0


func crate_count() -> int:
	return crate_pos.size()


## How far the deck leans: 0 level, 1 full tilt.
func tilt_amount() -> float:
	return tilt.length()


## The low side's direction (unit), or the pull's while the deck is level.
func low_side() -> Vector2:
	var a := tilt.length()
	return tilt / a if a > 0.0001 else pull_dir


## How many rail grip spots there are (Rules.JUNK_GRIP_DEG).
static func grip_count() -> int:
	return Rules.JUNK_GRIP_DEG.size()


## Grip spot i's direction from the centre (unit).
static func grip_dir(i: int) -> Vector2:
	return Vector2.from_angle(deg_to_rad(Rules.JUNK_GRIP_DEG[i]))


## Grip spot i on the rail, for a deck of this radius (RoundSim.arena_radius,
## so the spots follow the Crumbling rim inward).
static func grip_spot(i: int, arena_radius: float) -> Vector2:
	return grip_dir(i) * arena_radius


# --- Movement hooks (shared, deterministic) -----------------------------------

## Slide downhill: nothing up to Rules.JUNK_GRIP, then ramping to
## Rules.JUNK_SLIDE_SPEED at full tilt, eased toward the high rail.
func drift(pos: Vector3) -> Vector2:
	var amount := tilt.length()
	if amount <= Rules.JUNK_GRIP:
		return Vector2.ZERO
	var low := tilt / amount
	var steep := (amount - Rules.JUNK_GRIP) / (1.0 - Rules.JUNK_GRIP)
	var across := clampf(Vector2(pos.x, pos.z).dot(low) / _deck_radius(), -1.0, 1.0)
	var side := lerpf(Rules.JUNK_HIGH_SIDE_SLIDE, 1.0, (across + 1.0) * 0.5)
	return low * Rules.JUNK_SLIDE_SPEED * steep * side


## The mast (nothing passes through it, in the air or not) and the crates
## (solid up to Rules.JUNK_CRATE_HEIGHT; above that a fighter passes over,
## and below the deck, hanging on the ledge or recovering, it is under them).
func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	if pos.y >= 0.0 and pos.y < Rules.JUNK_CRATE_HEIGHT:
		var reach := Rules.JUNK_CRATE_RADIUS + radius
		for c: Vector2 in crate_pos:
			var off := Vector2(pos.x, pos.z) - c
			var gap := off.length()
			if gap < reach:
				var away := off / gap if gap > 0.0001 else (c.normalized() if c.length() > 0.0001 else Vector2(1, 0))
				pos.x = c.x + away.x * reach
				pos.z = c.y + away.y * reach
	var min_dist := Rules.JUNK_MAST_RADIUS + radius
	var d := Vector2(pos.x, pos.z)
	var dist := d.length()
	if dist >= min_dist:
		return pos
	var n := d / dist if dist > 0.0001 else Vector2(1, 0)
	return Vector3(n.x * min_dist, pos.y, n.y * min_dist)


## The tilted deck's height here, for drawing fighters on it (the sim's floor
## stays y = 0).
func ground_height(pos: Vector3) -> float:
	var amount := tilt.length()
	if amount <= 0.0001:
		return 0.0
	var slope := tan(deg_to_rad(amount * Rules.JUNK_TILT_MAX_DEG))
	return -slope * Vector2(pos.x, pos.z).dot(tilt / amount)


# --- Rules (every peer) -------------------------------------------------------

## The mast stands between two fighters: a Swing across it is stopped.
func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var ab := Vector2(to.x, to.z) - a
	var len2 := ab.length_squared()
	var t := clampf(-a.dot(ab) / len2, 0.0, 1.0) if len2 > 0.000001 else 0.0
	return (a + ab * t).length() < Rules.JUNK_MAST_RADIUS


func round_step(sim: RoundSim) -> void:
	pull = maxf(0.0, pull - Rules.JUNK_RIGHT_RATE * high_side_hold(sim) * Rules.DT)
	var target := pull_dir * pull
	var rate := Rules.JUNK_TILT_RATE if target.length() > tilt.length() else Rules.JUNK_SETTLE_RATE
	tilt = tilt.move_toward(target, rate * Rules.DT)
	if crate_time >= 0.0:
		if crate_time == 0.0:
			sim.events.append({"t": "junk_crates_loose"})
		crate_time += Rules.DT
		_slide_crates(sim)


## How hard the fighters on the high side hold the deck: the sum, over every
## grounded fighter uphill of the centre, of its weight times how far up it
## stands (full from Rules.JUNK_HIGH_SIDE_FULL of the radius). 0 while level.
func high_side_hold(sim: RoundSim) -> float:
	var amount := tilt.length()
	if amount <= 0.0001 and pull <= 0.0:
		return 0.0
	var low := low_side()
	var r := maxf(sim.arena_radius, 0.001)
	var hold := 0.0
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.JUNK_GROUNDED_Y:
			continue
		var up := -Vector2(f.pos.x, f.pos.z).dot(low) / r
		if up <= 0.0:
			continue
		hold += f.stat("weight") * minf(up / Rules.JUNK_HIGH_SIDE_FULL, 1.0)
	return hold


# --- Cargo crates -------------------------------------------------------------

## One tick of the loose crates: downhill with the tilt, then stopped by each
## other, the mast and the rail, then into any fighter in the way.
func _slide_crates(sim: RoundSim) -> void:
	var amount := tilt.length()
	var accel := Vector2.ZERO
	if amount > Rules.JUNK_CRATE_GRIP:
		var steep := (amount - Rules.JUNK_CRATE_GRIP) / (1.0 - Rules.JUNK_CRATE_GRIP)
		accel = tilt / amount * Rules.JUNK_CRATE_ACCEL * steep
	var n := crate_pos.size()
	for i in n:
		var v := crate_vel[i]
		if accel == Vector2.ZERO:
			v = v.move_toward(Vector2.ZERO, Rules.JUNK_CRATE_FRICTION * Rules.DT)
		else:
			v = (v + accel * Rules.DT).limit_length(Rules.JUNK_CRATE_MAX_SPEED)
		crate_vel[i] = v
		crate_pos[i] += v * Rules.DT
	for i in n:
		for j in range(i + 1, n):
			_crate_pair(sim, i, j)
	var r := Rules.JUNK_CRATE_RADIUS
	var limit := maxf(sim.arena_radius - r - Rules.JUNK_CRATE_RAIL_INSET, Rules.JUNK_MAST_RADIUS + r)
	for i in n:
		# The mast: pushed round it, the speed into it lost.
		var p := crate_pos[i]
		var dist := p.length()
		if dist < Rules.JUNK_MAST_RADIUS + r:
			var out := p / dist if dist > 0.0001 else Vector2(1, 0)
			crate_pos[i] = out * (Rules.JUNK_MAST_RADIUS + r)
			_crate_stop(sim, i, -out)
		# The octopus's head over the stern rail (flopped onto the deck while
		# Stunned): as solid to a crate as the mast.
		var octopus := sim.boss as OctopusBoss
		if octopus != null:
			var h := octopus.head_point()
			var off := crate_pos[i] - h
			var reach := Rules.OCTOPUS_HEAD_RADIUS + r
			if off.length() < reach:
				var away := off.normalized() if off.length() > 0.0001 else -h.normalized()
				crate_pos[i] = h + away * reach
				_crate_stop(sim, i, -away)
		# The rail (following the Crumbling rim inward): never overboard.
		p = crate_pos[i]
		dist = p.length()
		if dist > limit:
			var outward := p / dist
			crate_pos[i] = outward * limit
			_crate_stop(sim, i, outward)
	for i in n:
		_crate_shove(sim, i)


## Two crates overlapping: pushed apart evenly, the speed with which they met
## shared (they stop against each other).
func _crate_pair(sim: RoundSim, i: int, j: int) -> void:
	var d := crate_pos[j] - crate_pos[i]
	var reach := Rules.JUNK_CRATE_RADIUS * 2.0
	var dist := d.length()
	if dist >= reach:
		return
	var nrm := d / dist if dist > 0.0001 else Vector2(1, 0)
	var half := (reach - dist) * 0.5
	crate_pos[i] -= nrm * half
	crate_pos[j] += nrm * half
	var closing := (crate_vel[i] - crate_vel[j]).dot(nrm)
	if closing <= 0.0:
		return
	crate_vel[i] -= nrm * closing * 0.5
	crate_vel[j] += nrm * closing * 0.5
	if closing >= Rules.JUNK_CRATE_THUD_SPEED:
		var at := crate_pos[i] + nrm * Rules.JUNK_CRATE_RADIUS
		sim.events.append({"t": "junk_crate_thud", "i": i, "x": at.x, "z": at.y, "s": closing})


## Crate i ran into something that never moves, in direction into: its speed
## that way is lost (it slides along it, or stops).
func _crate_stop(sim: RoundSim, i: int, into: Vector2) -> void:
	var speed := crate_vel[i].dot(into)
	if speed <= 0.0:
		return
	crate_vel[i] -= into * speed
	if speed >= Rules.JUNK_CRATE_THUD_SPEED:
		var at := crate_pos[i] + into * Rules.JUNK_CRATE_RADIUS
		sim.events.append({"t": "junk_crate_thud", "i": i, "x": at.x, "z": at.y, "s": speed})


## Crate i against the fighters on the deck (in RoundSim order): each one it
## overlaps is pushed clear, and launched if the crate came at it fast enough
## (a shove: no Balance lost). One that nothing can move (rooted, Armor)
## stops the crate instead.
func _crate_shove(sim: RoundSim, i: int) -> void:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.state == Fighter.State.LEDGE or f.pos.y >= Rules.JUNK_CRATE_HEIGHT:
			continue
		var c := crate_pos[i]
		var off := Vector2(f.pos.x, f.pos.z) - c
		var reach := Rules.JUNK_CRATE_RADIUS + f.stat("radius")
		var dist := off.length()
		if dist >= reach:
			continue
		var nrm := Vector2(1, 0)
		if dist > 0.0001:
			nrm = off / dist
		elif crate_vel[i].length() > 0.0001:
			nrm = crate_vel[i].normalized()
		if f.is_rooted() or f.is_armored():
			crate_pos[i] = c - nrm * (reach - dist)
			var into := crate_vel[i].dot(nrm)
			if into > 0.0:
				crate_vel[i] -= nrm * into
			continue
		f.pos.x = c.x + nrm.x * reach
		f.pos.z = c.y + nrm.y * reach
		var speed := crate_vel[i].dot(nrm)
		if speed < Rules.JUNK_CRATE_SHOVE_SPEED or f.state == Fighter.State.KNOCKBACK:
			continue
		var push := minf(speed * Rules.JUNK_CRATE_SHOVE / f.stat("weight"), Rules.JUNK_CRATE_SHOVE_MAX)
		if f.launch(Vector3(nrm.x * push, push * Rules.JUNK_CRATE_SHOVE_LIFT, nrm.y * push)):
			crate_vel[i] -= nrm * speed * Rules.JUNK_CRATE_SHOVE_LOSS
			sim.events.append({"t": "junk_crate_shove", "i": i, "id": id, "x": f.pos.x, "z": f.pos.z, "s": speed})


## The deck's radius for drift()'s ease toward the high rail: the Boss's
## arena radius (a constant, so drift() stays a function of its arguments).
static func _deck_radius() -> float:
	return float(Rules.boss_of_arena("junk_deck").get("radius", Rules.ARENA_RADIUS))


# --- Bots ---------------------------------------------------------------------

## While the deck leans, head uphill: harder the steeper and the nearer the
## low rail (the high side also rights the deck). And step out of a sliding
## crate's way.
func bot_avoid(pos: Vector3) -> Vector2:
	var away := _bot_crate_dodge(pos)
	var amount := tilt.length()
	if amount <= Rules.JUNK_GRIP:
		return away
	var low := tilt / amount
	var across := clampf(Vector2(pos.x, pos.z).dot(low) / _deck_radius(), -1.0, 1.0)
	return away - low * amount * (1.0 + across) * Rules.JUNK_BOT_UPHILL


## Sideways out of the path of each sliding crate heading this way.
func _bot_crate_dodge(pos: Vector3) -> Vector2:
	var out := Vector2.ZERO
	var at := Vector2(pos.x, pos.z)
	for i in crate_pos.size():
		var v := crate_vel[i]
		var speed := v.length()
		if speed < Rules.JUNK_CRATE_BOT_MIN_SPEED:
			continue
		var dir := v / speed
		var off := at - crate_pos[i]
		var ahead := off.dot(dir)
		var side := dir.cross(off)
		if ahead <= 0.0 or ahead > Rules.JUNK_CRATE_BOT_LOOK or absf(side) > Rules.JUNK_CRATE_BOT_LANE:
			continue
		out += Vector2(-dir.y, dir.x) * (1.0 if side >= 0.0 else -1.0) * Rules.JUNK_CRATE_BOT_DODGE
	return out


# --- Sync ---------------------------------------------------------------------

## [tilt x, tilt z, pull, pull direction x, pull direction z, crate_time,
## then each crate's x, z, velocity x, velocity z]
func to_array() -> Array:
	var out: Array = [tilt.x, tilt.y, pull, pull_dir.x, pull_dir.y, crate_time]
	for i in crate_pos.size():
		out.append_array([crate_pos[i].x, crate_pos[i].y, crate_vel[i].x, crate_vel[i].y])
	return out


func apply_array(a: Array) -> void:
	tilt = Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	pull = float(a[2]) if a.size() >= 3 else 0.0
	pull_dir = Vector2(float(a[3]), float(a[4])) if a.size() >= 5 else Vector2(0, -1)
	_lash_crates()
	if a.size() < 6:
		return
	crate_time = float(a[5])
	for i in crate_pos.size():
		var k := 6 + i * 4
		if a.size() < k + 4:
			break
		crate_pos[i] = Vector2(float(a[k]), float(a[k + 1]))
		crate_vel[i] = Vector2(float(a[k + 2]), float(a[k + 3]))
