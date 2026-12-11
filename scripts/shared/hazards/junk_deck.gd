class_name JunkDeck
extends Hazard
## The Drifting Junk: Master Eight-Iron's arena in Boss Rush
## (docs/boss-octopus.md, Rules.JUNK_*).
##
## STUB, built on the boss-octopus branch: the smallest arena behind the
## spec's "Boss <-> arena interface", until the arena-builder's junk_deck
## (branch arena-junk_deck) replaces this file. It is a plain round deck with
## a solid mast in the middle and a deck tilt. The interface the octopus
## (OctopusBoss) uses, which the real arena must keep:
##
## - set_heave(dir, pull): the Boss owns the heave. It pulls the rail along
##   unit `dir` down with `pull` (0..1; 0 lets go).
## - tilt: the deck's lean now (toward its low side, length 0 level .. 1
##   full). The arena owns the tilt angle, the slide and the high-side
##   weighting: fighters on the high side right it faster.
## - grip_count() / grip_point(i, arena_radius): the rail spots where
##   tentacles grip (Rules.JUNK_GRIP_DEG), on the rim as it crumbles.
## - The mast is solid (resolve_solid), at the centre.
##
## Like every hazard on every peer (ADR 0011): plain state, saved with the
## simulation; drift() and resolve_solid() are pure functions of it.

## Points at the deck's low side; length 0..1 (1 = full tilt).
var tilt: Vector2 = Vector2.ZERO
## The heave pulling the deck down now: toward heave_dir, with heave_pull
## (0: nobody pulls, it rights itself).
var heave_dir: Vector2 = Vector2.ZERO
var heave_pull: float = 0.0


## The Boss heaves the rail along unit dir down with `pull` (0 lets go).
func set_heave(dir: Vector2, pull: float) -> void:
	heave_pull = clampf(pull, 0.0, 1.0)
	if dir.length_squared() > 0.0001:
		heave_dir = dir.normalized()


func grip_count() -> int:
	return Rules.JUNK_GRIP_DEG.size()


## Where rail spot i is on a rim of arena_radius.
static func grip_point(i: int, arena_radius: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(Rules.JUNK_GRIP_DEG[i])) * arena_radius


# --- Movement hooks (shared, deterministic) --------------------------------

## Everyone on the deck slides downhill once it tips past JUNK_GRIP.
func drift(_pos: Vector3) -> Vector2:
	var amount := tilt.length()
	if amount <= Rules.JUNK_GRIP:
		return Vector2.ZERO
	var slide := (amount - Rules.JUNK_GRIP) / (1.0 - Rules.JUNK_GRIP) * Rules.JUNK_SLIDE_MAX
	return tilt / amount * slide


func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var min_dist := Rules.JUNK_MAST_RADIUS + radius
	var d := Vector2(pos.x, pos.z)
	var dist := d.length()
	if dist >= min_dist:
		return pos
	var n := d / dist if dist > 0.0001 else Vector2(0, 1)
	return Vector3(n.x * min_dist, pos.y, n.y * min_dist)


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() < Rules.JUNK_MAST_RADIUS \
		and a.length() > Rules.JUNK_MAST_RADIUS and b.length() > Rules.JUNK_MAST_RADIUS


# --- Every tick -------------------------------------------------------------

## The heave tips the deck; the weight on the high side rights it.
func round_step(sim: RoundSim) -> void:
	var dir := heave_dir if heave_pull > 0.0 else (tilt.normalized() if tilt.length_squared() > 0.0 else heave_dir)
	var rate := Rules.JUNK_HEAVE_RATE * heave_pull if heave_pull > 0.0 else -Rules.JUNK_LEVEL_RATE
	rate -= Rules.JUNK_RIGHT_RATE * high_side_weight(sim, dir)
	var amount := clampf(tilt.length() + rate * Rules.DT, 0.0, minf(1.0, maxf(heave_pull, tilt.length())))
	tilt = dir * amount if amount > 0.0001 else Vector2.ZERO


## The weight standing on the deck's high side (away from dir) now.
static func high_side_weight(sim: RoundSim, dir: Vector2) -> float:
	if dir.length_squared() < 0.0001:
		return 0.0
	var w := 0.0
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.JUNK_GROUNDED_Y:
			continue
		if Vector2(f.pos.x, f.pos.z).dot(dir) < -Rules.JUNK_HIGH_SIDE:
			w += f.stat("weight")
	return w


# --- Sync -------------------------------------------------------------------

## [tilt x, tilt z, heave dir x, heave dir z, heave pull]
func to_array() -> Array:
	return [tilt.x, tilt.y, heave_dir.x, heave_dir.y, heave_pull]


func apply_array(a: Array) -> void:
	tilt = Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	heave_dir = Vector2(float(a[2]), float(a[3])) if a.size() >= 4 else Vector2.ZERO
	heave_pull = float(a[4]) if a.size() >= 5 else 0.0
