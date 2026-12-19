class_name GolfFuBallWatch
extends RefCounted
## Finds the Golf-Fu balls moved somewhere else (a Dunk put back, a
## trap-lantern throw-back, a mouth ride, a boat drop), for the "your ball went
## HERE" moment (docs/golf-fu-course.md, Engine changes item 8). Client only:
## it only reads snapshots, and acts only on CONFIRMED events, so a move a
## rollback takes back never plays.
##
## The spec keys the moment by a relocation counter in the snapshot; the sim has
## none yet, so it works from events, which the rollback session hands out once
## each (RollbackSession.take_ui_events), and only once their tick is confirmed
## for the types in RollbackSession.CONFIRMED_ONLY:
## - "golf_fu_dunk" (where the ball went) then "golf_fu_return" (where it is
##   put back): both already in CONFIRMED_ONLY.
## - A gimmick family that moves a ball (builder A: the trap lantern's drop at
##   its exit, the mouth, a boat drop) needs BOTH of these:
##     1. its event carries "reloc": true, "id" (the ball's golfer), "x", "z"
##        (where it lands) and, if it knows, "fx", "fz" (where it went from);
##     2. its event type ("t") is added to RollbackSession.CONFIRMED_ONLY in
##        scripts/shared/rollback_session.gd.
##   A "reloc" event of a type not in CONFIRMED_ONLY would arrive on a predicted
##   tick: it is ignored here, with a warning naming it.
## Predicted ball positions are used for one thing only: the last spot a ball
## was seen on the floor, as where it went from when its event doesn't say.

const HIDDEN_Y := -3.0  ## a ball below this (m above its floor) is out of sight (falling, sunk or riding)

## Moves found since the last take(): [ball's golfer id, from (x, z), to (x, z), event type].
var _found: Array = []
## golfer id -> its last (x, z) seen on the floor.
var _seen: Dictionary = {}
## golfer id -> where it went (a "golf_fu_dunk" event's spot), until put back.
var _went: Dictionary = {}
## Event types already warned about (a "reloc" type not confirmed-only).
var _warned: Dictionary = {}


## A new hole or Round: forget everything.
func reset() -> void:
	_found.clear()
	_seen.clear()
	_went.clear()


## One event of the snapshot, as handed out.
func on_event(ev: Dictionary) -> void:
	var t := String(ev.get("t", ""))
	if not ev.has("id"):
		return
	var id := int(ev["id"])
	if t == "golf_fu_dunk":
		_went[id] = Vector2(float(ev["x"]), float(ev["z"]))
		return
	if t != "golf_fu_return" and not bool(ev.get("reloc", false)):
		return
	if not t in RollbackSession.CONFIRMED_ONLY:
		if not _warned.has(t):
			_warned[t] = true
			push_warning("GolfFuBallWatch: \"%s\" moves a ball but is not in RollbackSession.CONFIRMED_ONLY: no HERE moment" % t)
		return
	var to := Vector2(float(ev["x"]), float(ev["z"]))
	var from: Vector2 = _went.get(id, _seen.get(id, to))
	if ev.has("fx"):
		from = Vector2(float(ev["fx"]), float(ev["fz"]))
	_went.erase(id)
	_found.append([id, from, to, t])


## Every snapshot: each ball's centre (golfer id -> Vector3, y = height above
## its floor), to remember where each was last seen on the floor.
func watch(balls: Dictionary) -> void:
	for id: int in balls:
		var p: Vector3 = balls[id]
		if p.y >= HIDDEN_Y:
			_seen[id] = Vector2(p.x, p.z)
	for id: int in _seen.keys():
		if not balls.has(id):
			_seen.erase(id)


## The moves found since the last call.
func take() -> Array:
	var out := _found
	_found = []
	return out
