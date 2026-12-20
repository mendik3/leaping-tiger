extends RefCounted
## See-saw (GolfFuSeeSaws, docs/golf-fu-engine.md): its own tests, on its own
## test hole test_see_saws. Its rollback check and view build also run
## without being listed (GolfFuTestKit).

var t: RuleTests

const HOLE := "test_see_saws"


func _piece() -> Dictionary:
	for piece: Dictionary in GolfFu.course(HOLE)["floors"]:
		if String(piece["family"]) == "see_saws":
			return piece
	return {}


func _on_span(u: float) -> Vector2:
	var piece := _piece()
	return (piece["a"] as Vector2).lerp(piece["b"], lerpf(float(piece["t0"]), float(piece["t1"]), u))


func _tilt(s: RoundSim) -> float:
	return ((s.hazard as GolfFu).family("see_saws") as GolfFuSeeSaws).tilt_of(0)


func test_its_piece_bridges_the_gap() -> void:
	var spec := GolfFu.course(HOLE)
	var course := Hazard.make(HOLE) as GolfFu
	var piece := _piece()
	t.check(not piece.is_empty(), "test_see_saws has its see_saw")
	if not piece.is_empty():
		var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
		t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0),
			"its middle is over the void, and floor")
		t.check(absf(course.progress_at(mid) - (float(piece["s0"]) + float(piece["s1"])) * 0.5) < 1.0,
			"progress there is half way across (%.1f m)" % course.progress_at(mid))
	t.done()


func test_it_tips_toward_the_weight() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(s.fighters[1], _on_span(0.9))
	var high := course.floor_height(_on_span(0.05))
	var low := course.floor_height(_on_span(0.95))
	t.check(absf(high - low - (float(_piece()["h0"]) - float(_piece()["h1"])) * 0.9) < 0.05, "straight when empty")
	for i in roundi(0.5 / Rules.DT):
		s.step({})
		GolfFuTestKit.put(s.fighters[1], _on_span(0.9))
	var half := _tilt(s)
	t.check(half > 0.3 and half < 0.6, "a heavy near the b end tips it that way at about 1 a second (%.2f in 0.5 s)" % half)
	for i in roundi(1.5 / Rules.DT):
		s.step({})
		GolfFuTestKit.put(s.fighters[1], _on_span(0.9))
	t.check(_tilt(s) > 0.95, "and all the way down (%.2f)" % _tilt(s))
	var lift_a := course.floor_height(_on_span(0.0)) - float(_piece()["h0"])
	var lift_b := course.floor_height(_on_span(1.0)) - float(_piece()["h1"])
	t.check(absf(lift_a - Rules.GOLF_FU_SEESAW_LIFT) < 0.1 and absf(lift_b + Rules.GOLF_FU_SEESAW_LIFT) < 0.1,
		"its ends stand +-%.1f m (a %+.2f, b %+.2f)" % [Rules.GOLF_FU_SEESAW_LIFT, lift_a, lift_b])
	# A rival at the far end holds it down against you.
	var s2 := GolfFuTestKit.round_on(HOLE, ["elephant", "elephant"])
	for i in roundi(2.0 / Rules.DT):
		s2.step({})
		GolfFuTestKit.put(s2.fighters[1], _on_span(0.9))
		GolfFuTestKit.put(s2.fighters[2], _on_span(0.1))
	t.check(absf(_tilt(s2)) < 0.05, "two equal weights at equal distances keep it level (%.2f)" % _tilt(s2))
	t.done()


func test_fighters_drift_downhill_and_balls_roll() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant", "mouse"])
	var course := s.hazard as GolfFu
	var fam := course.family("see_saws") as GolfFuSeeSaws
	fam.tilts[0] = 1.0
	var piece := _piece()
	var dir: Vector2 = piece["dir"]
	var drift := course.drift(Vector3(_on_span(0.3).x, 0, _on_span(0.3).y))
	t.check(absf(drift.dot(dir) - Rules.GOLF_FU_SEESAW_DRIFT) < 0.05,
		"at full tilt a fighter on it drifts %.1f m/s downhill (%.2f)" % [Rules.GOLF_FU_SEESAW_DRIFT, drift.dot(dir)])
	# Balls roll on its slope: a putt down it runs further than one up it.
	var runs: Array[float] = []
	for way: float in [1.0, -1.0]:
		var s2 := GolfFuTestKit.round_on(HOLE, ["elephant"])
		var c2 := s2.hazard as GolfFu
		var ball := c2.ball_for(1)
		var spot := _on_span(0.5)
		ball.pos = Vector3(spot.x, 0, spot.y)
		ball.vel = Vector3(dir.x, 0, dir.y) * 4.0 * way
		for i in roundi(1.0 / Rules.DT):
			GolfFuTestKit.put(s2.fighters[1], _on_span(0.95))
			(c2.family("see_saws") as GolfFuSeeSaws).tilts[0] = 1.0
			s2.step({})
		runs.append(absf(GolfFuFloor.along(piece, Vector2(ball.pos.x, ball.pos.z)) - 0.5) * float(piece["length"]))
	t.check(runs[0] > runs[1] + 0.3, "a ball runs further down it than up it (%.1f m against %.1f m)" % [runs[0], runs[1]])
	t.done()


func test_a_fresh_copy_reads_the_snapshot() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var course := s.hazard as GolfFu
	(course.family("see_saws") as GolfFuSeeSaws).tilts[0] = -0.5
	var copy := Hazard.make(HOLE) as GolfFu
	copy.apply_array(course.to_array())
	var spot := _on_span(0.1)
	t.check(absf(copy.floor_height(spot) - course.floor_height(spot)) < 0.001, "a client's copy has the same tilt")
	var blank := GolfFuSeeSaws.new()
	t.check(blank.piece_lift(course, _piece(), 0.0) == 0.0, "a family with no state yet is level")
	t.done()


func test_rollback_with_a_tilt() -> void:
	var spot := _on_span(0.85)
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick >= 640 and tick < 700:  # (only before the save: the replay has no pokes)
			GolfFuTestKit.put(GolfFuSolo.standing(m.sim), spot)
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.check(int((out["events"] as Dictionary).get("golf_fu_see_saws_thump", 0)) > 0, "the replay really tipped it all the way")
	t.done()


func test_bots_cross_only_when_it_is_empty() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var piece := _piece()
	var k: int = (course.layout()["floors"] as Array).find(piece)
	var near_a: Vector2 = GolfFuPath.path_point(course.layout(), float(piece["s_a"]) - 3.0, 0.0)
	t.check(not course.bot_keep_off(1, near_a, []).has(k), "empty: a bot may cross")
	t.check(course.bot_keep_off(1, near_a, [_on_span(0.7)]).has(k), "a rival on it: keep off")
	t.check(not course.bot_keep_off(1, _on_span(0.3), [_on_span(0.7)]).has(k), "already on it: keep going")
	t.done()


func test_lone_bots_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
