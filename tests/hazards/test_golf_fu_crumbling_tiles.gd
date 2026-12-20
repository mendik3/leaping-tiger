extends RefCounted
## Crumbling tiles, the dragon's back (GolfFuCrumblingTiles,
## docs/golf-fu-engine.md): its own tests, on its own test hole
## test_crumbling_tiles. Its rollback check and view build also run without
## being listed (GolfFuTestKit).

var t: RuleTests

const HOLE := "test_crumbling_tiles"


func _piece() -> Dictionary:
	for piece: Dictionary in GolfFu.course(HOLE)["floors"]:
		if String(piece["family"]) == "crumbling_tiles":
			return piece
	return {}


## A spot on the piece's middle line, u of the way over its void span.
func _on_span(u: float) -> Vector2:
	var piece := _piece()
	return (piece["a"] as Vector2).lerp(piece["b"], lerpf(float(piece["t0"]), float(piece["t1"]), u))


func _family(s: RoundSim) -> GolfFuCrumblingTiles:
	return (s.hazard as GolfFu).family("crumbling_tiles") as GolfFuCrumblingTiles


func _steps(s: RoundSim, seconds: float, inputs := {}) -> void:
	for i in roundi(seconds / Rules.DT):
		s.step(inputs)


func test_its_piece_bridges_the_gap_in_tiles() -> void:
	var spec := GolfFu.course(HOLE)
	var course := Hazard.make(HOLE) as GolfFu
	var piece := _piece()
	t.check(not piece.is_empty(), "test_crumbling_tiles has its tiles")
	if piece.is_empty():
		t.done()
		return
	var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
	t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0), "its middle is over the void, and floor")
	var span_m := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"])
	t.check(absf(span_m / int(piece["tiles"]) - Rules.GOLF_FU_TILE_LENGTH) < 0.5,
		"%d tiles of about %.1f m over its %.1f m span" % [int(piece["tiles"]), Rules.GOLF_FU_TILE_LENGTH, span_m])
	t.check(GolfFuCrumblingTiles.tile_at(piece, _on_span(0.01)) == 0
		and GolfFuCrumblingTiles.tile_at(piece, _on_span(0.99)) == int(piece["tiles"]) - 1,
		"the first tile is at its a end, the last at its b end")
	t.done()


func test_a_tile_is_gone_after_a_touch_and_back_later() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spot := _on_span(0.5)
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, spot)
	s.step({})
	GolfFuTestKit.put(f, course.layout()["tee"])  # off again at once: only the touch
	var tile := GolfFuCrumblingTiles.tile_at(_piece(), spot)
	t.check(_family(s).touched[tile] >= 0, "a fighter's centre on it starts its crumble")
	_steps(s, Rules.GOLF_FU_TILE_CRUMBLE - 0.1)
	t.check(course.on_floor(spot, 0.0), "still floor just before %.1f s" % Rules.GOLF_FU_TILE_CRUMBLE)
	_steps(s, 0.2)
	t.check(not course.on_floor(spot, 0.0), "gone just after %.1f s" % Rules.GOLF_FU_TILE_CRUMBLE)
	t.check(course.on_floor(_on_span(0.5) + (_on_span(1.0) - _on_span(0.0)).normalized() * 4.0, 0.0),
		"its neighbours are still whole")
	_steps(s, Rules.GOLF_FU_TILE_REGROW - 0.3)
	t.check(not course.on_floor(spot, 0.0), "still gone (rising) just before %.0f s more" % Rules.GOLF_FU_TILE_REGROW)
	_steps(s, 0.4)
	t.check(course.on_floor(spot, 0.0) and _family(s).touched[tile] < 0, "back %.0f s later, whole again" % Rules.GOLF_FU_TILE_REGROW)
	t.done()


func test_a_fighter_who_stops_on_it_falls() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, _on_span(0.5))
	_steps(s, 2.0)
	t.check(not f.is_in() or f.pos.y < -0.5, "a fighter standing still on the tiles falls through (y %.1f)" % f.pos.y)
	t.done()


func test_a_walker_crosses_before_they_go() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var piece := _piece()
	var f: Fighter = s.fighters[1]
	var dir: Vector2 = piece["dir"]
	GolfFuTestKit.put(f, (piece["a"] as Vector2).lerp(piece["b"], float(piece["t0"]) - 0.05))
	f.facing = dir
	var crossed := false
	for i in roundi(8.0 / Rules.DT):
		s.step({1: t.frame(dir)})
		if GolfFuFloor.along(piece, Vector2(f.pos.x, f.pos.z)) > float(piece["t1"]) + 0.05:
			crossed = true
			break
	t.check(crossed and f.is_in() and f.pos.y > -0.1, "a walker crosses the whole back without falling")
	var gone := 0
	for i in int(piece["tiles"]):
		if int(_family(s).phase(i, s.fight_time)[0]) != GolfFuCrumblingTiles.Phase.WHOLE:
			gone += 1
	t.check(gone >= int(piece["tiles"]) - 1, "and it crumbles behind them (%d of %d tiles)" % [gone, int(piece["tiles"])])
	t.done()


func test_a_ball_on_a_tile_is_dunked() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var spot := _on_span(0.4)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	var dunked := false
	for i in roundi(1.5 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	t.check(dunked, "a ball resting on a tile falls through it: a Dunk")
	t.done()


func test_a_fresh_copy_reads_the_snapshot() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(s.fighters[1], _on_span(0.5))
	_steps(s, 1.0)
	var copy := Hazard.make(HOLE) as GolfFu
	copy.clock = course.clock
	copy.apply_array(course.to_array())
	var spot := _on_span(0.5)
	t.check(not copy.on_floor(spot, 0.0) and copy.on_floor(_on_span(0.1), 0.0),
		"a client's copy from the snapshot has the same tile gone")
	var blank := GolfFuCrumblingTiles.new()
	t.check(blank.piece_open(course, _piece(), spot), "a family with no state yet answers whole")
	t.done()


func test_rollback_with_a_collapse() -> void:
	var spot := _on_span(0.5)
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick == 690:
			GolfFuTestKit.put(GolfFuSolo.standing(m.sim), spot)
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	var ev: Dictionary = out["events"]
	t.check(int(ev.get("golf_fu_crumbling_tiles_crack", 0)) > 0 and int(ev.get("golf_fu_crumbling_tiles_gone", 0)) > 0,
		"the replay really cracked and lost tiles (%d cracks)" % int(ev.get("golf_fu_crumbling_tiles_crack", 0)))
	t.done()


func test_bots_keep_off_unless_whole_and_alone() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var piece := _piece()
	var k: int = (course.layout()["floors"] as Array).find(piece)
	var near_a: Vector2 = GolfFuPath.path_point(course.layout(), float(piece["s_a"]) - 3.0, 0.0)
	t.check(not course.bot_keep_off(1, near_a, []).has(k), "whole and nobody near: a bot may cross")
	t.check(course.bot_keep_off(1, near_a, [_on_span(0.8)]).has(k), "a rival on it: keep off")
	GolfFuTestKit.put(s.fighters[1], _on_span(0.5))
	s.step({})
	GolfFuTestKit.put(s.fighters[1], near_a)
	t.check(course.bot_keep_off(1, near_a, []).has(k), "a tile crumbling: keep off")
	t.check(not course.bot_keep_off(1, _on_span(0.2), [_on_span(0.8)]).has(k), "already on it: keep going")
	t.done()


func test_lone_bots_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
