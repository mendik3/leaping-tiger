class_name GolfFuSeeSaws
extends GolfFuGimmick
## The see-saw bridge (docs/golf-fu-course.md, Cloud Stair): a railless bridge
## on a central pivot that tips toward the weight on it (piece_lift).
## SKELETON (docs/golf-fu-engine.md): builder C fills it in. Today it is a
## fixed see_saw piece so the family's files, test hole, view and tests exist.
## Hole data "see_saws": [[s from, s to, half-width], ...], both ends on the
## centreline (GolfFuFloor.strip).


## test_see_saws: the U of proving_ground with one see_saw across its gap.
static func test_holes() -> Dictionary:
	return {"test_see_saws": {"title": "See-saw (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"see_saws": [[35.0, 84.133, 1.4]]}}


func resolve(spec: Dictionary) -> void:
	for entry: Array in spec.get("see_saws", []):
		(spec["floors"] as Array).append(GolfFuFloor.strip(spec, key, "see_saw", float(entry[0]), float(entry[1]),
			float(entry[2]), false, false))
