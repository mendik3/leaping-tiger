extends RefCounted
## Koi ponds (GolfFuPonds): a ball in one is Dunked, a fighter falling in is
## rung out and comes back on the bank. On its own test hole test_ponds.

var t: RuleTests

const HOLE := "test_ponds"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func test_a_ball_rolling_into_a_pond_is_dunked_and_comes_back() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(80.0, -2.0))
	var ball := course.ball_for(1)
	var from := _at(33.0, 2.2)
	ball.pos = Vector3(from.x, 0, from.y)
	course.stroke(1)  # struck from here
	ball.vel = Vector3(6, 0, 0)
	var dunked := false
	for i in 120:
		sim.step({})
		for ev: Dictionary in sim.events:
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	var back := Vector2(ball.pos.x, ball.pos.z)
	t.check(dunked and back.distance_to(from) < 0.01 and int(course.relocations.get(1, 0)) == 1,
		"into the pond: Dunked, back at its stroke spot, one relocation")
	t.done()


func test_a_fighter_in_a_pond_is_rung_out_and_comes_back_on_the_bank() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger", "duck"])
	var course := sim.hazard as GolfFu
	var f: Fighter = sim.fighters[1]
	GolfFuTestKit.put(f, _at(34.0, 2.2))
	GolfFuTestKit.put(sim.fighters[2], _at(80.0, -2.0))
	var fell := 0
	var ringouts := 0
	for i in 40:
		sim.step({1: t.frame(Vector2(1, 0))})
		for ev: Dictionary in sim.events:
			fell += 1 if String(ev["t"]) == "golf_fu_ponds_fall" else 0
			ringouts += 1 if String(ev["t"]) == "ringout" else 0
	t.check(fell == 1 and not f.is_in(), "walking into the pond is a Ring-out (%d falls)" % fell)
	for i in ceili((Rules.GOLF_FU_RESPAWN_TIME + 1.5) / Rules.DT):
		sim.step({})
		for ev: Dictionary in sim.events:
			fell += 1 if String(ev["t"]) == "golf_fu_ponds_fall" else 0
	f = sim.fighters[1]  # a fresh Fighter came back
	var at := Vector2(f.pos.x, f.pos.z)
	t.check(f.is_in() and GolfFuPonds.pond_at(course.layout(), at) < 0 and course.on_floor(at, 0.0) and fell == 1,
		"it comes back on the bank, out of the water, and stays in (%d falls)" % fell)
	t.check(absf(GolfFu.path_coords(course.layout(), at).x - 34.0) < 6.0, "near where it fell in")
	t.done()


func test_a_lone_bot_holes_out_past_the_ponds() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
