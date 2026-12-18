class_name NianKnockoffs
extends RefCounted
## Client only, look only: which Ring-outs are the Marionette Nian's. A
## Ring-out of a fighter the Nian hit ("nian_hit") within
## Rules.NIAN_KNOCKOFF_WINDOW s counts. The one record both the Nian's bow
## (NianBossView) and LAO-9000's "knockoff" line (NianLaoLines) read, so they
## always agree. Both feed it the events they see; noting the same hit twice
## changes nothing.

static var _hit_at := {}  ## fighter id -> LookTime the Nian last hit it


## Notes a "nian_hit" event.
static func note(ev: Dictionary) -> void:
	if String(ev.get("t", "")) == "nian_hit":
		_hit_at[int(ev.get("id", -1))] = LookTime.now()


## Whether fighter id's Ring-out now is the Nian's doing.
static func by_nian(id: int) -> bool:
	return _hit_at.has(id) and LookTime.now() - float(_hit_at[id]) <= Rules.NIAN_KNOCKOFF_WINDOW


## Forgets every hit (a new fight).
static func reset() -> void:
	_hit_at.clear()
