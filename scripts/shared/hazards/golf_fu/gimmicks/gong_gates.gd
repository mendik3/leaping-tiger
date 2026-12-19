class_name GolfFuGongGates
extends GolfFuGimmick
## The gong gate bridge (docs/golf-fu-course.md, Lantern Banks): a railed
## bridge whose portcullis opens for a while when anyone strikes the gong
## beside the path.
## SKELETON (docs/golf-fu-engine.md): builder B fills it in. Today it is a
## fixed gong_gate piece so the family's files, test hole, view and tests exist.
## Hole data "gong_gates": [[s from, s to, half-width], ...], both ends on the
## centreline (GolfFuFloor.strip).


## test_gong_gates: the U of proving_ground with one gong_gate across its gap.
static func test_holes() -> Dictionary:
	return {"test_gong_gates": {"title": "Gong gate (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"gong_gates": [[35.0, 84.133, 1.4]]}}


func resolve(spec: Dictionary) -> void:
	for entry: Array in spec.get("gong_gates", []):
		(spec["floors"] as Array).append(GolfFuFloor.strip(spec, key, "gong_gate", float(entry[0]), float(entry[1]),
			float(entry[2]), true, false))
