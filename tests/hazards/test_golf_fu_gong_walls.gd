extends RefCounted
## Gong walls (GolfFuGongWalls): a ball comes off a gong faster, then the gong
## rests; a knocked fighter bounces off. On its own test hole test_gong_walls.

var t: RuleTests

const HOLE := "test_gong_walls"


func _gong(course: GolfFu, k: int) -> Array:
	return course.layout()["gong_spots"][k]


func _hit(sim: RoundSim, k: int, speed: float) -> float:
	var course := sim.hazard as GolfFu
	var g := _gong(course, k)
	var face: Vector2 = g[1]
	var from: Vector2 = (g[0] as Vector2) + face * 3.0
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(-face.x * speed, 0, -face.y * speed)
	var out := 0.0
	for i in 20:
		var was := Vector2(ball.vel.x, ball.vel.z)
		sim.step({})
		var now := Vector2(ball.vel.x, ball.vel.z)
		if now.dot(face) > 0.0 and was.dot(face) < 0.0:
			out = now.length() / was.length()
	return out


func test_a_ball_off_a_gong_comes_away_faster_then_it_rests() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(GolfFu.course(HOLE), 20.0, 0.0))
	t.check((sim.hazard as GolfFu).layout()["gong_spots"].size() >= 3, "gongs line the bend's outer rail")
	var first := _hit(sim, 1, 6.0)
	t.check(absf(first - Rules.GOLF_FU_GONG_WALLS_BOUNCE) < 0.08, "a ball comes off a gong at %.2fx its speed" % first)
	var again := _hit(sim, 1, 6.0)
	t.check(again > Rules.GOLF_FU_GONG_WALLS_BOUNCE - 0.08, "again once the gong has rested (%.2fx)" % again)
	t.done()


func test_a_gong_rests_after_ringing() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var walls := course.family("gong_walls") as GolfFuGongWalls
	walls.rang[1] = sim.fight_time + 1.0  # (as if it had just rung, for a while)
	var solids := course.solids(sim.fight_time)
	var bounce := 0.0
	for s: Array in solids:
		if String(s[GolfFuSolids.OWNER]) == "gong_walls" and int(s[GolfFuSolids.TAG]) == 1:
			bounce = GolfFuSolids.bounce_of(s)
	t.check(is_equal_approx(bounce, Rules.GONG_WALL_BOUNCE), "resting, it bounces like any wall (%.2f)" % bounce)
	t.done()


func test_a_knocked_fighter_bounces_back_off_a_gong() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var f: Fighter = sim.fighters[1]
	var g := _gong(course, 1)
	var face: Vector2 = g[1]
	var from: Vector2 = (g[0] as Vector2) + face * 2.5
	GolfFuTestKit.put(f, from)
	f.launch(Vector3(-face.x * 8.0, 0.5, -face.y * 8.0))
	var rang := 0
	var balance := f.balance
	for i in 20:
		sim.step({})
		for ev: Dictionary in sim.events:
			rang += 1 if String(ev["t"]) == "golf_fu_gong_walls_ring" else 0
	t.check(rang == 1 and Vector2(f.pos.x, f.pos.z).distance_to(g[0] as Vector2) > 1.2 and is_equal_approx(f.balance, balance),
		"BONG: it bounces back off, losing nothing (%d rings)" % rang)
	t.done()


func test_a_lone_bot_holes_out_round_the_gongs() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
