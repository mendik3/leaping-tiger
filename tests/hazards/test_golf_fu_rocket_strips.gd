extends RefCounted
## Rocket strips (GolfFuRocketStrips): an armed strip boosts a ball, shoves a
## fighter, and re-arms after a while. On its own test hole
## test_rocket_strips (s 30 to 34, the middle of the fairway).

var t: RuleTests

const HOLE := "test_rocket_strips"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


func test_an_armed_strip_boosts_a_ball_then_rearms() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(85.0, 2.0))
	var ball := course.ball_for(1)
	var from := _at(29.0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(4, 0, 0)
	var fired := 0
	var top := 0.0
	var before := 0.0
	for i in 15:
		var was := ball.vel.x
		sim.step({})
		if ball.vel.x > was + 1.0:
			before = was
		top = maxf(top, ball.vel.x)
		for ev: Dictionary in sim.events:
			fired += 1 if String(ev["t"]) == "golf_fu_rocket_strips_fire" else 0
	t.check(fired == 1 and absf(top - before - Rules.GOLF_FU_ROCKET_BOOST) < 0.2,
		"a ball at %.1f m/s leaves at %.1f m/s, once" % [before, top])
	var strips := course.family("rocket_strips") as GolfFuRocketStrips
	t.check(not strips.armed(0, sim.fight_time), "then the strip is spent")
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(4, 0, 0)
	for i in 15:
		sim.step({})
	t.check(ball.vel.x < 4.0, "a second ball soon after gets nothing (%.1f m/s)" % ball.vel.x)
	var away := _at(60.0)
	ball.pos = Vector3(away.x, 0, away.y)
	ball.vel = Vector3.ZERO
	for i in ceili(Rules.GOLF_FU_ROCKET_REARM / Rules.DT):
		sim.step({})
	t.check(strips.armed(0, sim.fight_time), "and it re-arms %.1f s later" % Rules.GOLF_FU_ROCKET_REARM)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(14.7, 0, 0)
	top = 0.0
	for i in 10:
		sim.step({})
		top = maxf(top, Vector2(ball.vel.x, ball.vel.z).length())
	t.check(top <= Rules.GOLF_FU_ROCKET_SPEED_MAX + 0.01, "a full Swing's ball is capped at %.1f m/s" % top)
	t.done()


func test_a_fighter_on_it_is_shoved_along() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = sim.fighters[1]
	GolfFuTestKit.put(f, _at(31.0, 0.5))
	sim.step({})
	t.check(f.state == Fighter.State.KNOCKBACK and f.vel.x > 3.0, "a fighter on the strip is shoved along it (%.1f m/s)" % f.vel.x)
	t.done()


func test_a_lone_bot_holes_out_over_the_strip() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
