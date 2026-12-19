class_name GolfFuBridges
extends GolfFuGimmick
## Bridges (glossary: Bridge): straight walks across the void from one Leg to
## a later one, floor pieces of the floor interface (GolfFuFloor). Hole data
## "bridges": [[s from, s to, half-width, kind, extras], ...], both ends on
## the centreline. Kinds:
## - "bridge": a fixed bridge with low rails (extras {"rails": false}: none).
## - "plank": a fixed railless bridge.
## Later kinds (the see-saw, the dragon's back's tiles) add state here and
## answer piece_lift() and piece_open() for their own pieces.
## A fighter rung out from a bridge comes back at the end it stepped on from,
## and a ball Dunked off one at the end its stroke started from (footing
## false). Its progress along the hole runs evenly from one end's s to the
## other's (GolfFuFloor.progress).

const KINDS := ["bridge", "plank"]


func resolve(spec: Dictionary) -> void:
	for entry: Array in spec.get("bridges", []):
		var kind := String(entry[3]) if entry.size() > 3 else "bridge"
		assert(kind in KINDS, "GolfFuBridges: unknown bridge kind %s" % kind)
		var extras: Dictionary = entry[4] if entry.size() > 4 else {}
		var rails := bool(extras.get("rails", kind == "bridge"))
		(spec["floors"] as Array).append(GolfFuFloor.strip(spec, key, kind, float(entry[0]), float(entry[1]),
			float(entry[2]), rails, false))
