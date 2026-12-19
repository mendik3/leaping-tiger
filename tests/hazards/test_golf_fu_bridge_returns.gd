extends RefCounted
## Knocked off the far part of a Bridge (any kind: a long Bridge, the
## see-saw, the dragon's back, the windy Plank), a fighter is rung out once
## and comes back to play at the end it stepped on from: the Leg-skip guard
## measures from where it comes back, never from how far along the Bridge it
## had got (that was a Ring-out every 4 s for good).

var t: RuleTests

## Each test hole with its Bridge's family key.
const HOLES := {"test_bridges": "bridges", "test_see_saws": "see_saws", "test_crumbling_tiles": "crumbling_tiles",
	"test_winds": "bridges"}


func _piece(hole: String, family: String) -> Dictionary:
	var best: Dictionary = {}
	for piece: Dictionary in GolfFu.course(hole)["floors"]:
		if String(piece["family"]) == family and (best.is_empty() or float(piece["length"]) > float(best["length"])):
			best = piece
	return best


func test_a_fighter_knocked_off_a_bridges_far_part_comes_back_to_play() -> void:
	for hole: String in HOLES:
		var piece := _piece(hole, HOLES[hole])
		var s := GolfFuTestKit.round_on(hole, ["tiger"])
		var f: Fighter = s.fighters[1]
		GolfFuTestKit.put(f, (piece["a"] as Vector2).lerp(piece["b"], float(piece["t0"]) - 0.03))
		for i in 60:
			s.step({})
		var dir: Vector2 = piece["dir"]
		var course := s.hazard as GolfFu
		var start := course.progress_at(Vector2(f.pos.x, f.pos.z))
		var walk := InputFrame.new()
		walk.move = dir
		for i in 40:
			s.step({1: walk})
		var gone_far := course.progress_at(Vector2(f.pos.x, f.pos.z)) - start
		f.apply_hit(dir.orthogonal(), 1.0, 1.0)
		var outs := 0
		var back_at := -1.0
		for i in roundi(15.0 / Rules.DT):
			s.step({})
			for ev: Dictionary in s.events:
				if String(ev["t"]) == "ringout":
					outs += 1
			f = s.fighters[1]  # (a return is a new Fighter)
			if outs > 0 and back_at < 0.0 and f.is_in() and f.state == Fighter.State.NORMAL:
				back_at = s.fight_time
		t.check(outs == 1 and f.is_in(), "%s: off the far part (%.0f m of progress on) it is rung out once, not again (%d)"
			% [hole, gone_far, outs])
		t.check(back_at > 0.0 and s.fight_time - back_at > 1.0, "%s: and it is still in, playing, long after it came back" % hole)
	t.done()
