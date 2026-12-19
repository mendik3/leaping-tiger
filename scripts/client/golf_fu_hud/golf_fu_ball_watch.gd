class_name GolfFuBallWatch
extends RefCounted
## Notices when a Golf-Fu ball is moved somewhere else (a Dunk put back, a
## trap-lantern throw-back, a mouth ride, a boat drop), for the "your ball went
## HERE" moment (docs/golf-fu-course.md, Engine changes item 8). Client only:
## it only reads snapshots.
##
## The spec drives the moment from a relocation counter in the snapshot; the
## sim has none yet, so this works from what there is:
## - events: "golf_fu_dunk" (where it went) then "golf_fu_return" (where it is
##   put back), both shown only once their tick is confirmed; and any event with
##   "reloc": true, "id" (the ball's golfer), "x", "z" (where it lands) and, if
##   it knows, "fx", "fz" (where it went from): a gimmick family that moves a
##   ball can add that to its own event and needs nothing else;
## - a catch-all for a ball whose drawn spot jumps further than a roll can go
##   in one snapshot (balls are capped near 19 m/s), coming back into sight on
##   the floor. A ball dropping out of sight (below HIDDEN_Y) is a ride: its
##   last spot on the floor is where it went from.
## Each move is reported once: a second report landing within SAME_SPOT m of
## one already reported within SAME_TIME s is the same move (a jump seen
## before its confirmed event). A move undone within UNDO_TIME s (the ball
## back where it was: a rollback correction) is taken back (undone()).

const JUMP := 5.0  ## m in one snapshot no roll covers
const HIDDEN_Y := -3.0  ## a ball below this is out of sight (falling, sunk or riding)
const SAME_SPOT := 1.5
const SAME_TIME := 1.6
const UNDO_TIME := 0.5

## Moves found since the last take(): [ball's golfer id, from (x, z), to (x, z), kind].
var _found: Array = []
## Moves taken back since the last take_undone(): golfer ids.
var _undone: Array[int] = []
## golfer id -> its last (x, z) seen on the floor.
var _seen: Dictionary = {}
## golfer id -> where it went (a "golf_fu_dunk" event's spot), until put back.
var _went: Dictionary = {}
## Recent moves: [id, from, to, time].
var _recent: Array = []
var _clock := 0.0


## A new hole or Round: forget everything.
func reset() -> void:
	_found.clear()
	_undone.clear()
	_seen.clear()
	_went.clear()
	_recent.clear()


## One event of the snapshot.
func on_event(ev: Dictionary) -> void:
	var t := String(ev.get("t", ""))
	if not ev.has("id"):
		return
	var id := int(ev["id"])
	if t == "golf_fu_dunk":
		_went[id] = Vector2(float(ev["x"]), float(ev["z"]))
	elif t == "golf_fu_return" or bool(ev.get("reloc", false)):
		var to := Vector2(float(ev["x"]), float(ev["z"]))
		var from: Vector2 = _went.get(id, _seen.get(id, to))
		if ev.has("fx"):
			from = Vector2(float(ev["fx"]), float(ev["fz"]))
		_went.erase(id)
		_report(id, from, to, "dunk" if t == "golf_fu_return" else t)
		_seen[id] = to


## Every snapshot, after its events: each ball's drawn centre (golfer id ->
## Vector3, y = height above its floor). now: a clock in s (LookTime.now()).
func watch(balls: Dictionary, now: float) -> void:
	_clock = now
	for i in range(_recent.size() - 1, -1, -1):
		if _clock - float(_recent[i][3]) > SAME_TIME:
			_recent.remove_at(i)
	for id: int in balls:
		var p: Vector3 = balls[id]
		var flat := Vector2(p.x, p.z)
		if p.y < HIDDEN_Y:
			continue  # out of sight: its last spot on the floor stays
		if _seen.has(id):
			var last: Vector2 = _seen[id]
			if last.distance_to(flat) > JUMP:
				if not _undo(id, flat):
					_report(id, last, flat, "jump")
		_seen[id] = flat
	for id: int in _seen.keys():
		if not balls.has(id):
			_seen.erase(id)


## The moves found since the last call.
func take() -> Array:
	var out := _found
	_found = []
	return out


## Golfers whose last move was taken back since the last call.
func take_undone() -> Array[int]:
	var out := _undone
	_undone = []
	return out


func _report(id: int, from: Vector2, to: Vector2, kind: String) -> void:
	for r: Array in _recent:
		if int(r[0]) == id and (r[2] as Vector2).distance_to(to) < SAME_SPOT:
			return  # the same move, seen twice
	_recent.append([id, from, to, _clock])
	_found.append([id, from, to, kind])


## A jump straight back to where a move of this ball just came from: that move
## never happened (a rollback put it right). Takes it back; true if so.
func _undo(id: int, at: Vector2) -> bool:
	for i in range(_recent.size() - 1, -1, -1):
		var r: Array = _recent[i]
		if int(r[0]) == id and _clock - float(r[3]) < UNDO_TIME and (r[1] as Vector2).distance_to(at) < SAME_SPOT:
			_recent.remove_at(i)
			_undone.append(id)
			return true
	return false
