class_name GolfFuCrumblingTiles
extends GolfFuGimmick
## The dragon's back (docs/golf-fu-course.md): a railless bridge of basalt
## tiles that crack and fall (piece_open), then come back.
## SKELETON (docs/golf-fu-engine.md): builder C fills it in. Today it is a
## fixed tiles piece so the family's files, test hole, view and tests exist.
## Hole data "crumbling_tiles": [[s from, s to, half-width], ...], both ends on the
## centreline (GolfFuFloor.strip).


## test_crumbling_tiles: the U of proving_ground with one tiles across its gap.
static func test_holes() -> Dictionary:
	return {"test_crumbling_tiles": {"title": "Crumbling tiles (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"crumbling_tiles": [[35.0, 84.133, 1.4]]}}


func resolve(spec: Dictionary) -> void:
	if not (spec.get("crumbling_tiles", []) as Array).is_empty():
		spec["void_edges"] = true  # tiles can go from under a ball: balls look for the void
	for entry: Array in spec.get("crumbling_tiles", []):
		(spec["floors"] as Array).append(GolfFuFloor.strip(spec, key, "tiles", float(entry[0]), float(entry[1]),
			float(entry[2]), false, false))

