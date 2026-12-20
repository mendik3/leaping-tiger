extends RefCounted
## The Wind dragon (GolfFuWinds, docs/golf-fu-engine.md): its own tests, on
## its own test hole test_winds (a Plank with the dragon breathing across
## it). Its rollback check and view build also run without being listed.

var t: RuleTests

const HOLE := "test_winds"


func _zone() -> Dictionary:
	return GolfFu.course(HOLE)["wind_zones"][0]


func _plank() -> Dictionary:
	return _zone()["piece"]


func _on_span(u: float) -> Vector2:
	var piece := _plank()
	return (piece["a"] as Vector2).lerp(piece["b"], lerpf(float(piece["t0"]), float(piece["t1"]), u))


## The first fight time from `from` at which the gust is blowing.
func _gust_from(from: float) -> float:
	var at := from
	while not GolfFuWinds.gusting(_zone(), at):
		at += Rules.DT
	return at


func test_it_breathes_on_the_clock() -> void:
	var zone := _zone()
	t.check(GolfFuWinds.inhale(zone, 0.4) > 0.0 and not GolfFuWinds.gusting(zone, 0.4), "0.4 s in: inhaling, no gust yet")
	t.check(GolfFuWinds.gusting(zone, 1.0) and GolfFuWinds.gusting(zone, 1.9), "0.8-2.0 s: the gust")
	t.check(not GolfFuWinds.gusting(zone, 2.1) and absf(GolfFuWinds.calm_left(zone, 2.1) - 3.7) < 0.01,
		"then calm for 3.8 s, its inhale included (%.1f s left at 2.1)" % GolfFuWinds.calm_left(zone, 2.1))
	t.check(GolfFuWinds.gusting(zone, 6.0), "and again every %.0f s" % Rules.GOLF_FU_WIND_CYCLE)
	var push: Vector2 = zone["push"]
	t.check(absf(push.dot(_plank()["dir"] as Vector2)) < 0.01, "it blows straight across the Plank")
	t.done()


func test_a_gust_pushes_fighters_off_and_balls_too() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spot := _on_span(0.5)
	var at := Vector3(spot.x, 0, spot.y)
	course.clock = 0.4
	t.check(course.drift(at).is_zero_approx(), "no drift while it inhales")
	course.clock = 1.0
	var push: Vector2 = _zone()["push"]
	t.check(absf(course.drift(at).dot(push) - Rules.GOLF_FU_WIND_DRIFT) < 0.01,
		"in the gust a fighter on the Plank drifts %.0f m/s across" % Rules.GOLF_FU_WIND_DRIFT)
	var off := GolfFuPath.path_point(course.layout(), 10.0, 0.0)
	t.check(course.drift(Vector3(off.x, 0, off.y)).is_zero_approx(), "and nowhere else")
	# A fighter standing on the Plank through a gust is blown off.
	var start := _gust_from(0.0) - 0.2
	while s.fight_time < start:
		s.step({})
		GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, spot)
	var ball := course.ball_for(1)
	var ball_at := _on_span(0.3)
	ball.pos = Vector3(ball_at.x, 0, ball_at.y)
	ball.vel = Vector3.ZERO
	var dunked := false
	for i in roundi(2.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	t.check(not f.is_in() or f.pos.y < -0.5, "a fighter standing on the Plank is blown off (y %.1f)" % f.pos.y)
	t.check(dunked, "a ball resting on it is blown off: a Dunk")
	t.done()


func test_rollback_in_the_wind() -> void:
	var spot := _on_span(0.5)
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick == 680:
			GolfFuTestKit.put(GolfFuSolo.standing(m.sim), spot)
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.check(int(out["ringouts"]) > 0, "a fighter left on the Plank in the replay is blown off (%d Ring-outs)" % int(out["ringouts"]))
	t.done()


func test_bots_take_the_plank_only_in_a_long_enough_calm() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var floors: Array = course.layout()["floors"]
	var k := -1
	for i in floors.size():
		if String((floors[i] as Dictionary)["kind"]) == "plank":
			k = i
	var near_a: Vector2 = GolfFuPath.path_point(course.layout(), float(_plank()["s_a"]) - 3.0, 0.0)
	course.clock = 2.05  # the calm just begun: 3.75 s left
	var cross := (float(_plank()["t1"]) - float(_plank()["t0"])) * float(_plank()["length"]) / Rules.GOLF_FU_WALK
	t.check(cross + Rules.GOLF_FU_WIND_BOT_SLACK < 3.75, "the calm is long enough to walk its void span (%.1f s)" % cross)
	t.check(not course.bot_keep_off(1, near_a, []).has(k), "at the start of a calm a bot may cross")
	course.clock = 4.0
	t.check(course.bot_keep_off(1, near_a, []).has(k), "with the next breath close: keep off")
	course.clock = 2.05
	t.check(course.bot_keep_off(1, near_a, [_on_span(0.5)]).has(k), "a rival on it: keep off")
	t.done()


func test_lone_bots_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
