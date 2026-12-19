extends RefCounted
## Golf-Fu's client pieces over the course that are pure logic
## (docs/golf-fu-course.md, Engine changes item 8): the Room's hole picker
## (GolfFuHolePicks), the off-screen ball arrow's edge (GolfFuBallArrow) and
## what finds a moved ball (GolfFuBallWatch). Their look:
## tests/client/test_golf_fu_hud_look.gd.

var t: RuleTests


func test_hole_picker_lists_every_hole_with_distinct_titles() -> void:
	print("golf-fu hole picker: the full course, every hole, every test hole, each its own title")
	var plain := GolfFuHolePicks.ids(false)
	t.check(plain[0] == Rules.GOLF_FU_FULL_COURSE and plain.size() == Rules.GOLF_FU_COURSES.size() + 1,
		"without --test-holes: the full course then the %d holes" % Rules.GOLF_FU_COURSES.size())
	var all := GolfFuHolePicks.ids(true)
	var tests := GolfFuHolePicks.test_ids()
	t.check(all.size() == plain.size() + tests.size(), "with --test-holes: the test holes follow")
	for h: String in Rules.GOLF_FU_TEST_COURSES:
		t.check(tests.has(h), "lists the engine's test hole %s" % h)
	for h in ["test_bridges", "test_gong_gates", "test_see_saws", "test_crumbling_tiles"]:
		t.check(tests.has(h), "lists the family test hole %s" % h)
	var titles := {}
	var clash := ""
	for h in all:
		var title := GolfFuHolePicks.title(h)
		t.check(not title.is_empty(), "%s has a title" % h)
		if titles.has(title):
			clash += "%s and %s: %s; " % [titles[title], h, title]
		titles[title] = h
		if h != Rules.GOLF_FU_FULL_COURSE:
			t.check(Rules.is_golf_fu_hole(h), "%s is a hole the Room accepts" % h)
	t.check(clash.is_empty(), "every title is distinct %s" % clash)
	for h in tests:
		t.check(GolfFuHolePicks.title(h).to_lower().contains("test"), "test hole %s says it is a test in the picker" % h)
	t.done()


func test_ball_arrow_sits_on_the_inset_edge() -> void:
	print("golf-fu ball arrow: on the safe area's edge, on the line from the centre to the ball")
	var safe := Rect2(32, 32, 1216, 656)
	var c := safe.get_center()
	var right := GolfFuBallArrow.edge_point(safe, c, Vector2(500, 0))
	t.check(is_equal_approx(right.x, safe.end.x) and is_equal_approx(right.y, c.y), "a ball off the right: mid right edge")
	var corner := GolfFuBallArrow.edge_point(safe, c, Vector2(-1000, -1000))
	t.check(is_equal_approx(corner.y, safe.position.y) and corner.x > safe.position.x,
		"up and left: on the top edge (the screen is wider than tall)")
	var down := GolfFuBallArrow.edge_point(safe, c, Vector2(10, 4000))
	t.check(is_equal_approx(down.y, safe.end.y), "a ball far below: on the bottom edge")
	t.done()


func test_ball_watch_reports_a_dunk_once() -> void:
	print("golf-fu ball watch: a Dunk put back is one move, from where it went to where it lands, on its confirmed event")
	var w := GolfFuBallWatch.new()
	t.check(RollbackSession.CONFIRMED_ONLY.has("golf_fu_dunk") and RollbackSession.CONFIRMED_ONLY.has("golf_fu_return"),
		"the Dunk's events are shown only once their tick is confirmed")
	w.watch({1: Vector3(10, 0, 0), 2: Vector3(0, 0, 5)})
	w.on_event({"t": "golf_fu_dunk", "id": 1, "x": 12.0, "z": 0.0})
	w.watch({1: Vector3(12, -5.0, 0), 2: Vector3(0, 0, 5)})
	# The predicted put-back alone (a jump) is no move: only the confirmed event.
	w.watch({1: Vector3(-20, 0, 0), 2: Vector3(0, 0, 5)})
	t.check(w.take().is_empty(), "a ball jumping in predicted state: no move")
	w.on_event({"t": "golf_fu_return", "id": 1, "x": -20.0, "z": 0.0})
	var moves := w.take()
	t.check(moves.size() == 1 and int(moves[0][0]) == 1, "the confirmed return is one move of ball 1")
	if moves.size() == 1:
		t.check((moves[0][1] as Vector2).distance_to(Vector2(12, 0)) < 0.01, "from where it went")
		t.check((moves[0][2] as Vector2).distance_to(Vector2(-20, 0)) < 0.01, "to where it is put back")
	# A second Dunk straight after, back to the same spot, is its own move.
	w.on_event({"t": "golf_fu_dunk", "id": 1, "x": 0.0, "z": 0.0})
	w.on_event({"t": "golf_fu_return", "id": 1, "x": -20.0, "z": 0.0})
	t.check(w.take().size() == 1, "a quick second Dunk to the same spot gets its own moment")
	t.done()


func test_ball_watch_takes_only_confirmed_relocations() -> void:
	print("golf-fu ball watch: a family's reloc event counts only if its type is confirmed-only")
	var w := GolfFuBallWatch.new()
	w.watch({4: Vector3(30, 0, 2)})
	w.on_event({"t": "golf_fu_unlisted_drop", "reloc": true, "id": 4, "x": 10.0, "z": 2.0})
	t.check(w.take().is_empty(), "a reloc event of a type shown on predicted ticks: ignored")
	# A type in CONFIRMED_ONLY (golf_fu_return stands in for a family's listed drop).
	w.on_event({"t": "golf_fu_return", "reloc": true, "id": 4, "x": 10.0, "z": 2.0, "fx": 31.0, "fz": 2.0})
	var moves := w.take()
	t.check(moves.size() == 1 and (moves[0][1] as Vector2).is_equal_approx(Vector2(31, 2)), "from its fx, fz")
	# Without fx, fz: from its last spot seen on the floor (a ride hides it first).
	w.watch({4: Vector3(10, 0, 2)})
	w.watch({4: Vector3(0, -50, 0)})
	w.on_event({"t": "golf_fu_return", "id": 4, "x": -15.0, "z": 8.0})
	moves = w.take()
	t.check(moves.size() == 1 and (moves[0][1] as Vector2).is_equal_approx(Vector2(10, 2)), "from its last spot seen")
	t.done()
