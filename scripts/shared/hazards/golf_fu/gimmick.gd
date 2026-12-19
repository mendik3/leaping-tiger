class_name GolfFuGimmick
extends RefCounted
## One gimmick family on a Golf-Fu hole (docs/golf-fu-engine.md): Bridges,
## dummies, lanterns, the tide... Each family is one script,
## scripts/shared/hazards/golf_fu/gimmicks/<key>.gd, extending this, where
## <key> is the hole data key it owns (a top-level key of the hole's Rules
## entry, or a key of its "along"). A hole with that key gets one instance
## (GolfFuGimmicks.families), kept in GolfFu.gimmicks for the whole hole.
##
## Rules for a family, so rollback (ADR 0011) can save and replay it:
## - Its state is plain script variables (numbers, vectors, Arrays,
##   Dictionaries built in a fixed order): SimState saves them with the hole.
## - It keeps no reference to the GolfFu, the RoundSim or a Fighter: every
##   hook is handed them.
## - Time comes from sim.fight_time (or `course.clock` in movement hooks),
##   randomness only from a generator seeded from the Round, kept here.
## - Every number lives in rules.gd (GOLF_FU_<FAMILY>_...).
## Every hook below does nothing here: override the ones the family needs.

## The hole data key this family owns (and its file's name).
var key := ""


# --- The hole's data (static: once per hole, the same on every machine) ------

## Adds this family's resolved data to the hole's spec (positions from path
## coordinates into (x, z), floor pieces into spec["floors"] with
## GolfFuFloor.strip, ...). Runs once per hole, on a throwaway instance: keep
## nothing in this one.
func resolve(_spec: Dictionary) -> void:
	pass


# --- The Round (server and every rollback peer) ------------------------------

## The hole's Round begins (GolfFu.begin, after the balls are teed up):
## start this family's state.
func setup(_course: GolfFu, _sim: RoundSim) -> void:
	pass


## Once per tick, before the balls roll: timers, anything that involves
## two fighters or a fighter and a ball, launches and drains. Effects the
## client must hear about go in sim.events as {"t": "golf_fu_<key>_...", ...}.
func round_step(_course: GolfFu, _sim: RoundSim) -> void:
	pass


## A fighter left the Round: forget it.
func leave(_id: int) -> void:
	pass


# --- Balls --------------------------------------------------------------------

## Before fighter id's ball rolls this tick (not while lost or pinned):
## return true if this family moved it itself (a ball riding a lantern or a
## boat), and the normal roll is skipped for it.
func ball_step(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall) -> bool:
	return false


## After the ball rolled this tick (teleports, Dunks, kicks): may change
## its position and velocity, or call course.dunk().
func after_roll(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall) -> void:
	pass


## Extra rolling drag on a ball here (m/s per s), on top of the felt's.
func ball_drag(_course: GolfFu, _at: Vector2) -> float:
	return 0.0


# --- Solids -------------------------------------------------------------------

## Adds this family's solids at time t to `out` (GolfFuSolids.disc /
## segment): fighters, Swings and balls all collide with them.
func solids(_course: GolfFu, _t: float, _out: Array) -> void:
	pass


# --- Fighters' movement hooks (inside Fighter.step: pure functions) ----------

## Drift in m/s (x, z) for a fighter standing or walking here.
func fighter_drift(_course: GolfFu, _pos: Vector3) -> Vector2:
	return Vector2.ZERO


## Multiplier on walking speed here.
func move_mult(_course: GolfFu, _pos: Vector3) -> float:
	return 1.0


## Multiplier on knockback sliding friction here.
func friction_mult(_course: GolfFu, _pos: Vector3) -> float:
	return 1.0


# --- Floor pieces this family added (GolfFuFloor) ----------------------------

## Whether this spot of one of this family's pieces is floor now (false: a
## tile that is gone).
func piece_open(_course: GolfFu, _piece: Dictionary, _at: Vector2) -> bool:
	return true


## How much higher than its straight line a piece stands now, t of the way
## across the void (0 where it leaves the band, 1 where it reaches it again:
## GolfFuFloor.span; a see-saw's tilt).
func piece_lift(_course: GolfFu, _piece: Dictionary, _t: float) -> float:
	return 0.0


# --- The snapshot (what the client's view shows) ------------------------------

## This family's state the client's view needs (plain data).
func to_array() -> Array:
	return []


func apply_array(_view: Array) -> void:
	pass
