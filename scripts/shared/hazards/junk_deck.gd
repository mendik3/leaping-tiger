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
## - the rail grip spots the tentacles hold (grip_spot) and the mast.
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


## The mast: nothing passes through it, in the air or not.
func resolve_solid(pos: Vector3, radius: float) -> Vector3:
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


## The deck's radius for drift()'s ease toward the high rail: the Boss's
## arena radius (a constant, so drift() stays a function of its arguments).
static func _deck_radius() -> float:
	return float(Rules.boss_of_arena("junk_deck").get("radius", Rules.ARENA_RADIUS))


# --- Bots ---------------------------------------------------------------------

## While the deck leans, head uphill: harder the steeper and the nearer the
## low rail (the high side also rights the deck).
func bot_avoid(pos: Vector3) -> Vector2:
	var amount := tilt.length()
	if amount <= Rules.JUNK_GRIP:
		return Vector2.ZERO
	var low := tilt / amount
	var across := clampf(Vector2(pos.x, pos.z).dot(low) / _deck_radius(), -1.0, 1.0)
	return -low * amount * (1.0 + across) * Rules.JUNK_BOT_UPHILL


# --- Sync ---------------------------------------------------------------------

## [tilt x, tilt z, pull, pull direction x, pull direction z]
func to_array() -> Array:
	return [tilt.x, tilt.y, pull, pull_dir.x, pull_dir.y]


func apply_array(a: Array) -> void:
	tilt = Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	pull = float(a[2]) if a.size() >= 3 else 0.0
	pull_dir = Vector2(float(a[3]), float(a[4])) if a.size() >= 5 else Vector2(0, -1)
