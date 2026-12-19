class_name GolfFuBridges
extends GolfFuGimmick
## Bridges (glossary: Bridge): fixed straight walks across the void from one
## Leg to a later one, floor pieces of the floor interface (GolfFuFloor).
## Hole data "bridges": [[s from, s to, half-width, kind, extras], ...], both
## ends on the centreline. Kinds:
## - "bridge": a fixed bridge with low rails (extras {"rails": false}: none).
## - "plank": a fixed railless bridge.
## Bridges that do something are other families, each with its own key and
## file, adding their own pieces the same way (GolfFuFloor.strip): the gong
## gate (gong_gates.gd), the see-saw (see_saws.gd), the dragon's back's
## tiles (crumbling_tiles.gd).
## A fighter rung out from a bridge comes back at the end it stepped on from,
## and a ball Dunked off one at the end nearer where it was struck from
## (footing false). Its progress along the hole runs evenly from one end's
## band to the other's (GolfFuFloor.progress). Its look:
## arena_views/golf_fu/bridges.gd.

const KINDS := ["bridge", "plank"]


## test_bridges: the U of proving_ground climbing 6 m, a square railed
## Bridge between sloping Legs and a Plank leaving at a slant (heights and
## progress must not step at their mouths).
static func test_holes() -> Dictionary:
	return {"test_bridges": {"title": "Bridges (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0,
		"heights": [0.0, 2.5, 4.0, 6.0],
		"bridges": [[35.0, 84.133, 1.5, "bridge"], [25.0, 96.0, 1.3, "plank"]]}}


func resolve(spec: Dictionary) -> void:
	for entry: Array in spec.get("bridges", []):
		var kind := String(entry[3]) if entry.size() > 3 else "bridge"
		assert(kind in KINDS, "GolfFuBridges: unknown bridge kind %s" % kind)
		var extras: Dictionary = entry[4] if entry.size() > 4 else {}
		var rails := bool(extras.get("rails", kind == "bridge"))
		(spec["floors"] as Array).append(GolfFuFloor.strip(spec, key, kind, float(entry[0]), float(entry[1]),
			float(entry[2]), rails, false))
