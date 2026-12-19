extends RefCounted
## Crumbling tiles (GolfFuCrumblingTiles, docs/golf-fu-engine.md): its own tests, on its own test hole
## test_crumbling_tiles. Its rollback check and view build run without being listed
## (GolfFuTestKit). SKELETON: builder C adds the real tests.

var t: RuleTests

const HOLE := "test_crumbling_tiles"


func test_its_piece_bridges_the_gap() -> void:
	var spec := GolfFu.course(HOLE)
	var course := Hazard.make(HOLE) as GolfFu
	var pieces: Array = []
	for piece: Dictionary in spec["floors"]:
		if String(piece["family"]) == "crumbling_tiles":
			pieces.append(piece)
	t.check(pieces.size() == 1, "test_crumbling_tiles has its tiles (%d)" % pieces.size())
	if pieces.size() == 1:
		var piece: Dictionary = pieces[0]
		var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
		t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0),
			"its middle is over the void, and floor")
		t.check(absf(course.progress_at(mid) - (float(piece["s0"]) + float(piece["s1"])) * 0.5) < 1.0,
			"progress there is half way across (%.1f m)" % course.progress_at(mid))
	t.done()
