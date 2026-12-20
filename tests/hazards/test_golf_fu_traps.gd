extends RefCounted
## Trap lanterns (GolfFuTraps): where the formula says, they catch a ball on
## the ground within their radius (never one in flight), hide it, and drop it
## at rest on their exit with its stroke spot reset, or the next fallback
## spot. On its own test hole test_traps (Lantern Banks' gold lantern at s 31).

var t: RuleTests

const HOLE := "test_traps"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func _round(animals := ["tiger"]) -> RoundSim:
	var sim := GolfFuTestKit.round_on(HOLE, animals)
	for id: int in sim.fighters:
		GolfFuTestKit.put(sim.fighters[id], _at(60.0, -3.0 + id))
	return sim


func test_a_lantern_is_where_its_formula_says() -> void:
	var wire: Array = GolfFu.course(HOLE)["trap_wires"][0]
	for tt: float in [0.0, 1.0, 2.2, 3.9]:
		var k := 0.5 - 0.5 * cos(TAU * (tt + 3.15) / 4.5)
		var want := _at(31.0, lerpf(-1.0, 3.6, k))
		t.check(GolfFuTraps.point(wire, tt).distance_to(want) < 0.01, "at %.1f s it is at across %.2f" % [tt, lerpf(-1.0, 3.6, k)])
	t.done()


## A ball resting at `across` on the gold wire at the moment the lantern is
## `gap` m from it: whether it is caught within one tick.
func _rest_under(gap: float) -> bool:
	var sim := _round()
	var course := sim.hazard as GolfFu
	var wire: Array = course.layout()["trap_wires"][0]
	sim.step({})
	var lantern := GolfFuTraps.point(wire, sim.fight_time + Rules.DT)
	var spot := lantern + ((wire[1] as Vector2) - (wire[0] as Vector2)).normalized().orthogonal() * gap
	var ball := course.ball_for(1)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	sim.step({})
	return (course.family("traps") as GolfFuTraps).riding.has(1)


func test_it_catches_within_its_radius_and_not_beyond() -> void:
	t.check(_rest_under(0.85), "a resting ball 0.85 m from it is caught")
	t.check(not _rest_under(0.95), "one 0.95 m away is not")
	t.done()


func test_a_caught_ball_drops_on_its_exit_and_its_stroke_spot_moves_there() -> void:
	var sim := _round()
	var course := sim.hazard as GolfFu
	var traps := course.family("traps") as GolfFuTraps
	var wire: Array = course.layout()["trap_wires"][0]
	var ball := course.ball_for(1)
	var from := _at(26.0, 1.3)
	ball.pos = Vector3(from.x, 0, from.y)
	var t0 := 0.0
	# Roll it along the wire's middle until the lantern takes it.
	while not traps.riding.has(1) and sim.fight_time < 10.0:
		ball.pos = Vector3(from.x, 0, from.y)
		ball.vel = Vector3(8, 0, 0)
		for i in 30:
			sim.step({})
			if traps.riding.has(1):
				break
	t0 = sim.fight_time
	t.check(traps.riding.has(1) and course.is_lost(1) and int(course.relocations.get(1, 0)) == 1,
		"a rolling ball is caught: hidden, out of reach, one relocation")
	while traps.riding.has(1):
		sim.step({})
	var exit: Vector2 = wire[4]
	t.check(absf(sim.fight_time - t0 - Rules.GOLF_FU_TRAP_RIDE) < 0.05 and Vector2(ball.pos.x, ball.pos.z).distance_to(exit) < 0.01
		and ball.vel.length() < 0.01 and (course.struck_from[1] as Vector2).distance_to(exit) < 0.01,
		"%.2f s later it drops still on the exit, its stroke spot moved there" % (sim.fight_time - t0))
	t.done()


func test_a_taken_exit_drops_it_on_the_next_spot() -> void:
	var sim := _round(["tiger", "duck"])
	var course := sim.hazard as GolfFu
	var wire: Array = course.layout()["trap_wires"][0]
	var exit: Vector2 = wire[4]
	var other := course.ball_for(2)
	other.pos = Vector3(exit.x, 0, exit.y)
	other.vel = Vector3.ZERO
	var spot := GolfFuTraps.exit_spot(course, wire, 1)
	t.check(absf(spot.distance_to(exit) - Rules.GOLF_FU_TRAP_FALLBACK) < 0.01, "with the exit taken it drops %.1f m inward" % spot.distance_to(exit))
	t.done()


func test_never_a_ball_in_flight_and_any_ball_however_moved() -> void:
	var sim := _round(["tiger", "duck"])
	var course := sim.hazard as GolfFu
	var traps := course.family("traps") as GolfFuTraps
	var wire: Array = course.layout()["trap_wires"][0]
	sim.step({})
	var lantern := GolfFuTraps.point(wire, sim.fight_time + Rules.DT)
	var ball := course.ball_for(1)
	ball.pos = Vector3(lantern.x, 1.5, lantern.y)
	ball.vel = Vector3(0, 3, 0)
	sim.step({})
	t.check(not traps.riding.has(1), "a ball in flight passes over it")
	# A rival's ball knocked under it (a Shockwave's launch, not its own
	# stroke) is caught like any: sent at where the lantern will be.
	var rival := course.ball_for(2)
	var soon := GolfFuTraps.point(wire, sim.fight_time + 0.2)
	var from := soon - Vector2(1.6, 0)
	rival.pos = Vector3(from.x, 0, from.y)
	rival.vel = Vector3.ZERO
	rival.launch(Vector3(8, 0, 0))
	for i in 20:
		sim.step({})
		if traps.riding.has(2):
			break
	t.check(traps.riding.has(2), "a knocked ball is caught like any other")
	t.done()


func test_a_full_tee_putt_down_the_middle_is_not_caught_and_bots_hole_out() -> void:
	# Lantern Banks' opening: charge 1.0-1.4 s, then a full putt down the middle.
	for release: float in [1.0, 1.2, 1.4]:
		var sim := _round()
		var course := sim.hazard as GolfFu
		var ball := course.ball_for(1)
		var tee := _at(4.0)
		while sim.fight_time < release - 0.001:
			sim.step({})
		ball.pos = Vector3(tee.x, 0, tee.y)
		ball.vel = Vector3(14.0, 0, 0)
		var caught := false
		for i in 120:
			sim.step({})
			caught = caught or (course.family("traps") as GolfFuTraps).riding.has(1)
		t.check(not caught, "a full putt released at %.1f s passes the gold lantern" % release)
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()


func test_bots_wait_for_a_clear_moment_or_take_the_clear_lane() -> void:
	var sim := _round()
	var course := sim.hazard as GolfFu
	var ball := _at(20.0, 1.3)
	var goal := _at(45.0, 1.3)
	var waited := false
	var went := false
	for i in 150:
		sim.step({})
		if GolfFuTraps.caught(course, ball, goal, 0.0):
			waited = waited or GolfFuTraps.should_wait(course, ball, goal)
		else:
			went = went or not GolfFuTraps.should_wait(course, ball, goal)
	t.check(waited and went, "a bot holds its putt while the lantern would take it, and goes when clear")
	var traps := course.family("traps") as GolfFuTraps
	var spot := _at(20.0, 1.3)
	course.ball_for(1).pos = Vector3(spot.x, 0, spot.y)
	traps.streak[1] = [0, 2]
	var lane := GolfFu.path_coords(course.layout(), (course.family("traps") as GolfFuTraps).lane_goal(course, 1, spot, goal)).y
	t.check(lane > -4.2 and lane < -1.9, "thrown back twice by it, it putts down the clear lane (across %.1f)" % lane)
	t.done()


func test_a_lantern_hangs_across_a_floor_piece() -> void:
	# The [family, index, at] wire form (the gong gate's lantern), on a Bridge.
	var raw: Dictionary = (GolfFuBridges.test_holes()["test_bridges"] as Dictionary).duplicate(true)
	raw["traps"] = [[["bridges", 0, 0.5], [-1.0, 1.0], 4.0, 0.0, 10.0, 0.0]]
	var spec := GolfFuPath._resolve(raw, "test_bridges")
	var piece: Dictionary = spec["floors"][0]
	var mid := (piece["a"] as Vector2).lerp(piece["b"] as Vector2, 0.5)
	var wire: Array = spec["trap_wires"][0]
	var a: Vector2 = wire[0]
	var b: Vector2 = wire[1]
	var along := ((piece["b"] as Vector2) - (piece["a"] as Vector2)).normalized()
	t.check(a.lerp(b, 0.5).distance_to(mid) < 0.01 and absf((b - a).dot(along)) < 0.01 and absf(a.distance_to(b) - 2.0) < 0.01,
		"its wire crosses the Bridge at its middle, 2 m long, square to it")
	t.done()
