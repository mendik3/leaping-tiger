extends RefCounted
## Lacquer (GolfFuLacquer): balls barely slow, fighters skid and slide
## further when knocked; bots putt softer on it. On its own test hole
## test_lacquer (lacquered from s 30 to 70); its rollback check and view build
## run without being listed (GolfFuTestKit).

var t: RuleTests

const HOLE := "test_lacquer"


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFu.path_point(GolfFu.course(HOLE), s, across)


## How far a ball sent along the path at `speed` from s rolls before it stops.
func _roll_from(s: float, speed: float) -> float:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], _at(90.0, 2.0))
	var ball := course.ball_for(1)
	var from := _at(s)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(speed, 0, 0)
	for i in 300:
		sim.step({})
		if Vector2(ball.vel.x, ball.vel.z).length() < 0.01:
			break
	return Vector2(ball.pos.x, ball.pos.z).distance_to(from)


func test_a_ball_rolls_four_times_as_far_on_lacquer() -> void:
	var felt := _roll_from(5.0, 4.0)
	var lacquer := _roll_from(32.0, 4.0)
	t.check(felt > 2.5 and felt < 4.5, "on the felt a 4 m/s ball rolls %.1f m" % felt)
	t.check(absf(lacquer - felt / Rules.GOLF_FU_LACQUER_FRICTION) < 1.0,
		"on lacquer it rolls %.1f m, about %.0f times as far" % [lacquer, 1.0 / Rules.GOLF_FU_LACQUER_FRICTION])
	t.done()


## A fighter walking, then letting go of the stick: on lacquer it slides on.
func _slide(s: float) -> float:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = sim.fighters[1]
	GolfFuTestKit.put(f, _at(s, 2.0))
	for i in 60:
		sim.step({1: t.frame(Vector2(1, 0))})
	var stop_at := f.pos.x
	for i in 12:
		sim.step({1: t.frame()})
	return f.pos.x - stop_at


func test_fighters_skid_on_lacquer() -> void:
	var felt := _slide(4.0)
	var lacquer := _slide(36.0)
	t.check(felt < 0.05, "on the felt a fighter stops dead when it lets go (%.2f m)" % felt)
	t.check(lacquer > 0.5, "on lacquer it slides on %.2f m in 0.2 s" % lacquer)
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var on := _at(50.0)
	var off := _at(10.0)
	t.check(is_equal_approx(course.friction_mult(Vector3(on.x, 0, on.y)), 1.0 / Rules.GOLF_FU_LACQUER_KNOCK)
		and is_equal_approx(course.friction_mult(Vector3(off.x, 0, off.y)), 1.0),
		"knockback slides %.1fx as far on it, as ever off it" % Rules.GOLF_FU_LACQUER_KNOCK)
	t.check(course.grip(1, Vector3(on.x, 0, on.y)) > 0.0 and course.grip(1, Vector3(off.x, 0, off.y)) == 0.0,
		"a fighter's grip is a skid only on the lacquer")
	t.done()


func test_bots_putt_softer_on_lacquer() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	t.check(is_equal_approx(float(course.bot_shot(1, _at(40.0), Vector2.RIGHT, 0.5).get("charge", 0.5)), 0.5 * Rules.GOLF_FU_LACQUER_BOT_PACE)
		and course.bot_shot(1, _at(10.0), Vector2.RIGHT, 0.5).is_empty(), "a bot's putt is softer from the lacquer only")
	t.done()


func test_a_lone_bot_holes_out_over_lacquer() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
