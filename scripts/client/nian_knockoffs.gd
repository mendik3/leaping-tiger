class_name NianKnockoffs
extends RefCounted
## Client only, look only: which Ring-outs are the Marionette Nian's. A
## Ring-out of a fighter the Nian hit ("nian_hit") within
## Rules.NIAN_KNOCKOFF_WINDOW s counts. The one record both the Nian's bow
## (NianBossView) and LAO-9000's "knockoff" line (NianLaoLines) read, so they
## always agree. Both feed it the events they see; noting the same hit twice
## changes nothing.

static var _hit_at := {}  ## fighter id -> LookTime the Nian last hit it
static var _claimed := {}  ## fighter id -> LookTime of the Ring-out its last hit was spent on


## Notes a "nian_hit" event.
static func note(ev: Dictionary) -> void:
	if String(ev.get("t", "")) == "nian_hit":
		_hit_at[int(ev.get("id", -1))] = LookTime.now()


## Whether fighter id's Ring-out now is the Nian's doing. A hit counts for one
## Ring-out only: every reader asking about that Ring-out (in the same frame)
## hears yes, a later Ring-out with no new hit does not.
static func by_nian(id: int) -> bool:
	var now := LookTime.now()
	if _claimed.has(id) and is_equal_approx(float(_claimed[id]), now):
		return true
	if _hit_at.has(id) and now - float(_hit_at[id]) <= Rules.NIAN_KNOCKOFF_WINDOW:
		_hit_at.erase(id)
		_claimed[id] = now
		return true
	return false


## Forgets every hit (a new fight).
static func reset() -> void:
	_hit_at.clear()
	_claimed.clear()
