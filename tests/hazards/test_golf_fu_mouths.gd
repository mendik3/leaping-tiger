extends RefCounted
## The dragon mouth (GolfFuMouths): open, it takes a ball at the right pace
## and drops it from the tail; shut, or wrong pace, it is a Bumper. On its
## own test hole test_mouths (mouth at s 30, tail at s 60).

var t: RuleTests

const HOLE := "test_mouths"


## A ball sent at the mouth at `speed` m/s arriving about `when` s into the
## hole: [swallowed, spat out, relocations, where it ended up (s)].
func _send(speed: float, when: float, off := 0.0) -> Array:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(spec, 80.0, 2.0))
	var head: Array = spec["mouth_heads"][0]
	var mouth: Vector2 = head[0]
	var from := mouth - Vector2(2.5, -off)
	while sim.fight_time < when - 2.5 / speed:
		sim.step({})
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(speed, 0, 0)
	var swallowed := false
	var spat := false
	var hidden := false
	for i in 150:
		sim.step({})
		for ev: Dictionary in sim.events:
			swallowed = swallowed or String(ev["t"]) == "golf_fu_mouths_swallow"
			spat = spat or String(ev["t"]) == "golf_fu_mouths_spit"
		hidden = hidden or course.is_lost(1)
	return [swallowed, spat, int(course.relocations.get(1, 0)), GolfFu.path_coords(spec, Vector2(ball.pos.x, ball.pos.z)).x, hidden]


func test_open_jaws_take_a_ball_at_pace_and_the_tail_drops_it() -> void:
	var r := _send(5.5, 1.0)
	t.check(bool(r[0]) and bool(r[1]) and bool(r[4]) and int(r[2]) == 1 and float(r[3]) > 59.0,
		"at 5.5 m/s with the jaws open: swallowed, hidden, out of the tail (at s %.1f)" % float(r[3]))
	t.done()


func test_wrong_pace_or_shut_jaws_bounce_it() -> void:
	for c: Array in [[2.5, 1.0, "too slow"], [10.0, 1.0, "too fast"], [5.5, 3.2, "shut jaws"]]:
		var r := _send(float(c[0]), float(c[1]))
		t.check(not bool(r[0]) and float(r[3]) < 30.0, "%s: it bounces off (s %.1f)" % [c[2], float(r[3])])
	t.done()


func test_it_judges_the_ball_s_own_speed_and_line() -> void:
	var r := _send(5.5, 1.0, 0.6)
	t.check(bool(r[0]), "off-centre but within the lip at 5.5 m/s: swallowed")
	for c: Array in [[11.6, 1.2], [8.5, 1.2], [14.7, 1.4]]:
		r = _send(float(c[0]), 1.0, float(c[1]))
		t.check(not bool(r[0]), "%.1f m/s glancing %.1f m off the axis: it bounces" % [float(c[0]), float(c[1])])
	t.done()


func test_a_lone_bot_holes_out_past_the_mouth() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
