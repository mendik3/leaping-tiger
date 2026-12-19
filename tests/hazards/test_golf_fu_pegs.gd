extends RefCounted
## The pachinko board (GolfFuPegs): pegs where GolfFuProps draws them, balls
## bounce off them the same way every time. On its own test hole test_pegs.

var t: RuleTests

const HOLE := "test_pegs"


func test_the_lattice_matches_the_props() -> void:
	var a := GolfFuPegs.lattice(15.0, 4.5, 1.6)
	var b := GolfFuProps.pachinko_pegs(15.0, 4.5, 1.6, Rules.GOLF_FU_PEGS_MARGIN)
	t.check(a == b and a.size() > 20, "the simulation's pegs are the drawn ones (%d)" % a.size())
	t.done()


## Where a ball sent down the board from across `across` at `speed` ends.
func _drop(across: float, speed: float) -> Vector2:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(course.layout(), 95.0, 2.0))
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(course.layout(), 29.0, across)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(speed, 0, 0)
	var pings := 0
	for i in 240:
		sim.step({})
		for ev: Dictionary in sim.events:
			pings += 1 if String(ev["t"]) == "golf_fu_pegs_ping" else 0
	var pc := GolfFu.path_coords(course.layout(), Vector2(ball.pos.x, ball.pos.z))
	return Vector2(pc.y, pings)


func test_the_board_is_deterministic_and_the_pegs_bounce() -> void:
	var first := _drop(0.3, 5.0)
	var again := _drop(0.3, 5.0)
	t.check(first == again, "the same line and pace end in the same place (across %.2f)" % first.x)
	t.check(first.y >= 1.0, "it rang %d pegs on the way down" % int(first.y))
	t.done()


func test_the_widest_fighter_fits_between_the_test_boards_pegs() -> void:
	var spec := GolfFu.course(HOLE)
	var entry: Array = spec["pegs"][0]
	var widest := 0.0
	for arch: String in Rules.ARCHETYPES:
		widest = maxf(widest, float(Rules.archetype(arch)["radius"]))
	t.check(GolfFuPegs.walker_fits(GolfFuPath.width_at(spec, float(entry[0])), float(entry[2]), widest),
		"a %.2f m radius fighter fits between test_pegs' pegs" % widest)
	t.check(not GolfFuPegs.walker_fits(4.5, 1.6, widest), "(at the spec's 1.6 m it would not)")
	t.done()


func test_a_lone_bot_holes_out_down_the_board() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, 150.0)
		t.check(took < 150.0, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
