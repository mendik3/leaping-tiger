class_name GolfFuGimmick
extends RefCounted
## One gimmick family on a Golf-Fu hole (docs/golf-fu-engine.md): Bridges,
## the gate, dummies, lanterns, the tide... Each family is one script,
## scripts/shared/hazards/golf_fu/gimmicks/<key>.gd, extending this, where
## <key> is the hole data key it owns (a top-level key of the hole's Rules
## entry, or a key of its "along"; never one of GolfFuGimmicks.RESERVED). A
## hole with that key gets one instance (GolfFuGimmicks.families), kept in
## GolfFu.gimmicks for the whole hole.
##
## Rules for a family, so rollback (ADR 0011) can save and replay it:
## - Its state is plain script variables (numbers, vectors, Arrays,
##   Dictionaries built in a fixed order): SimState saves them with the hole.
## - It keeps no reference to the GolfFu, the RoundSim or a Fighter: every
##   hook is handed them. The resolved spec, and every piece and entry in it,
##   is read-only: never keep state there.
## - Time comes from sim.fight_time (or `course.clock` in movement hooks),
##   randomness only from a generator seeded from the Round, kept here.
## - Every number lives in rules.gd (GOLF_FU_<FAMILY>_...).
## - The client builds its own instances from the snapshot without setup():
##   apply_array(), piece_open(), piece_lift() and cup_at() must work on a
##   fresh instance.
## Every hook below does nothing here: override the ones the family needs.

## The hole data key this family owns (and its file's name).
var key := ""


# --- Test holes (found by name: GolfFuGimmicks.test_hole) --------------------

## This family's own test holes, {id: raw hole entry, ...}, every id
## "test_<key>" or "test_<key>_<more>" (and its entry using <key>). Played
## with --test-holes --hole <id>; tests use them by id (GolfFu.course(id)).
static func test_holes() -> Dictionary:
	return {}


# --- The hole's data (static: once per hole, the same on every machine) ------

## Adds this family's resolved data to the hole's spec (positions from path
## coordinates into (x, z), floor pieces into spec["floors"] with
## GolfFuFloor.strip, ...). Runs once per hole, on a throwaway instance: keep
## nothing in this one. A family whose floor can open under a ball (tiles
## that go) sets spec["void_edges"] = true, so balls look for the void.
func resolve(_spec: Dictionary) -> void:
	pass


# --- The Round (server and every rollback peer) ------------------------------

## The hole's Round begins (GolfFu.begin, after the balls are teed up):
## start this family's state.
func setup(_course: GolfFu, _sim: RoundSim) -> void:
	pass


## Once per tick, before the balls roll: timers, anything that involves
## two fighters or a fighter and a ball, launches and drains, and fighters
## touching this family's solids (find them here: resolve_solid runs inside
## Fighter.step and cannot tell anyone). Effects the client must hear about
## go in sim.events as {"t": "golf_fu_<key>_...", ...}.
func round_step(_course: GolfFu, _sim: RoundSim) -> void:
	pass


## A fighter left the Round: forget it.
func leave(_id: int) -> void:
	pass


## by's Swing, Combo hit, Signature strike or Shockwave swept the ground
## (Hazard.swept: within reach, half_arc_deg either side of its facing, or
## a lane `width` either side). Return the parts of this family it struck
## ({your own index: true}); skip holds the ones the same move already
## struck. A projectile does not sweep: it hits fighters and balls only.
func swept(_course: GolfFu, _sim: RoundSim, _by: Fighter, _reach: float, _half_arc_deg: float, _width: float,
		_cuts: int, _skip: Dictionary) -> Dictionary:
	return {}


# --- Balls --------------------------------------------------------------------

## Fighter id struck its own ball this tick (one more stroke; its velocity
## is set): before it rolls. A family may change its velocity (rice: 0.6x).
func struck(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall) -> void:
	pass


## Before fighter id's ball rolls this tick (not while lost or pinned):
## return true if this family moved it itself (a ball riding a lantern or a
## boat), and the normal roll is skipped for it.
func ball_step(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall) -> bool:
	return false


## A ball bounced off one of this family's solids (owner == key) at `speed`
## m/s into it. The bounce is done; the family may change the velocity, or
## remember the hit (a gong struck, a bead nudged).
func ball_bumped(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall, _solid: Array,
		_speed: float) -> void:
	pass


## A rail (or wall) is about to turn a ball back, `out` the way off the floor:
## return false to let it over (a ball flying from a drum, a gong rail that
## rings and lets go). Every family must agree to hold it.
func rail_hit(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall, _out: Vector2) -> bool:
	return true


## After the ball rolled this tick (teleports, Dunks, kicks): may change
## its position and velocity, or call course.dunk().
func after_roll(_course: GolfFu, _sim: RoundSim, _id: int, _shot: GongBall) -> void:
	pass


## Extra rolling drag on a ball here (m/s per s), on top of the felt's
## (may be below 0; the total never goes below none).
func ball_drag(_course: GolfFu, _at: Vector2) -> float:
	return 0.0


## Multiplier on the felt's rolling drag here (lacquer: 0.25).
func ball_drag_mult(_course: GolfFu, _at: Vector2) -> float:
	return 1.0


## Where the cup is now, given where it is so far (the hole's, or an
## earlier family's answer): a cup that moves answers here. The view's flag
## stays at the hole's cup: a family that moves it draws its own.
func cup_at(_course: GolfFu, cup: Vector2) -> Vector2:
	return cup


# --- Solids -------------------------------------------------------------------

## Adds this family's solids at time t to `out` (GolfFuSolids.disc /
## segment, owner `key`): fighters, Swings and balls all collide with them.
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


## Multiplier on this fighter's walk here (Hazard.walk_mult: a carried ball).
func walk_mult(_course: GolfFu, _id: int, _pos: Vector3) -> float:
	return 1.0


## Whether this fighter may sprint here (Hazard.sprint_ok: wading, carrying).
func sprint_ok(_course: GolfFu, _id: int, _pos: Vector3) -> bool:
	return true


## How fast (m/s per second) fighter id's walking speed follows the stick
## here (lacquer: a skid); 0: sure-footed. The surest grip of all families wins.
func grip(_course: GolfFu, _id: int, _pos: Vector3) -> float:
	return 0.0


## A fighter (feet at height y, this radius) at `at` after the solids pushed
## it, held on its side of this family's tall walls at any height (like
## GolfFuWalls.hold): the spot it ends up at. Inside Fighter.step: a pure
## function of the family's state and `course.clock`.
func hold(_course: GolfFu, at: Vector2, _y: float, _radius: float) -> Vector2:
	return at


# --- Hidden balls ---------------------------------------------------------------

## Whether fighter id's ball is out of play for a moment (riding inside a
## trap lantern or the dragon): it cannot be struck meanwhile (GolfFu.is_lost).
func ball_hidden(_course: GolfFu, _id: int) -> bool:
	return false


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


# --- Bots (BotBrain's Golf-Fu play asks every family) ------------------------

## Floor pieces (indices in spec["floors"]) bot `id` at `at` should not walk
## onto now (a see-saw with a rival on it, tiles that are not whole);
## `rivals` are the other fighters' spots (x, z). Never the piece it is on.
func bot_keep_off(_course: GolfFu, _id: int, _at: Vector2, _rivals: Array) -> Array:
	return []


## Where bot `id` at `at` walks instead of `to` (a gate to wait at, its own
## ball to pick up): `to` if this family has no say.
func bot_walk_to(_course: GolfFu, _id: int, _at: Vector2, to: Vector2) -> Vector2:
	return to


## Whether bot `id` should hold a shot from `ball` along `aim` for now (a
## door not lined up yet, a ball to carry instead).
func bot_hold_shot(_course: GolfFu, _id: int, _ball: Vector2, _aim: Vector2) -> bool:
	return false


## Where bot aims a ball resting at `ball`, given the goal so far (the cup,
## or the furthest point along the path): a moving cup's lead, a magnet's
## offset, a trap lantern's clear lane, the far bank of a stream.
func bot_goal(_course: GolfFu, _ball: Vector2, goal: Vector2) -> Vector2:
	return goal


## A multiplier on a bot's planned Swing charge for a putt from `ball` to
## `goal` (lacquer: softer, sticky rice: harder).
func bot_pace(_course: GolfFu, _ball: Vector2, _goal: Vector2) -> float:
	return 1.0


# --- The snapshot (what the client's view shows) ------------------------------

## This family's state the client's view needs (plain data).
func to_array() -> Array:
	return []


func apply_array(_view: Array) -> void:
	pass
