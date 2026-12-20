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


func test_fighters_walk_through_the_pegs() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var course := sim.hazard as GolfFu
	var spec := course.layout()
	var peg: Vector2 = spec["peg_spots"][4]
	var f: Fighter = sim.fighters[1]
	t.check(course.solids(0.0).filter(func(x: Array) -> bool: return String(x[GolfFuSolids.OWNER]) == "pegs").is_empty(),
		"the pegs and dividers are no solids")
	var from := peg - Vector2(2.0, 0.0)
	GolfFuTestKit.put(f, from)
	var input := InputFrame.new()
	input.move = Vector2(1, 0)
	for i in 30:
		sim.step({1: input})
	t.check(f.pos.x > peg.x + 0.5, "a heavy walks straight over a peg (%.1f m past it)" % (f.pos.x - peg.x))
	t.done()


func test_most_balls_tumble_through_to_the_slots() -> void:
	var through := 0
	var n := 0
	for across: float in [-1.5, -0.4, 0.0, 0.7, 1.6]:
		for speed: float in [5.0, 9.0, 14.0]:
			var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
			var course := sim.hazard as GolfFu
			var spec := course.layout()
			GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(spec, 10.0, 3.0))
			var ball := course.ball_for(1)
			var from := GolfFu.path_point(spec, 26.0, across)
			ball.pos = Vector3(from.x, 0, from.y)
			ball.vel = Vector3(speed, 0, 0)
			var best := 0.0
			for i in 240:
				sim.step({})
				best = maxf(best, GolfFu.path_coords(spec, Vector2(ball.pos.x, ball.pos.z)).x)
			n += 1
			through += 1 if best >= 45.0 else 0
	t.check(through * 5 >= n * 4, "%d of %d balls sent down the board reach the slots within 8 s" % [through, n])
	t.done()


func test_a_lone_bot_holes_out_down_the_board() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
