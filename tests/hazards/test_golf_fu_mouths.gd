extends RefCounted
## The dragon mouth (GolfFuMouths): open, it takes a ball at any pace (a soft
## putt to a full Swing) rolling in roughly along its axis and drops it from
## the tail; shut, or met from well off its line, it is a Bumper. On its own
## test hole test_mouths (mouth at s 30, tail at s 60).

var t: RuleTests

const HOLE := "test_mouths"


## [mouth point (the jaw's lip), axis into the throat] on the test hole.
func _mouth() -> Array:
	var head: Array = GolfFu.course(HOLE)["mouth_heads"][0]
	var mouth: Vector2 = head[4]
	return [mouth, mouth.direction_to(head[1] as Vector2)]


## A ball sent at `speed` m/s along `way` (the axis when zero) from `back` m
## before the mouth point, `off` m to the side of its axis, at `when` s into
## the hole: [swallowed, spat out, relocations, where it ended up (s), hidden].
func _send(speed: float, when: float, off := 0.0, way := Vector2.ZERO, back := 3.0) -> Array:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(spec, 80.0, 2.0))
	var m := _mouth()
	var axis: Vector2 = m[1]
	if way == Vector2.ZERO:
		way = axis
	var from: Vector2 = (m[0] as Vector2) + axis.orthogonal() * off - way.normalized() * back
	while sim.fight_time < when:
		sim.step({})
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(way.x, 0, way.y).normalized() * speed
	var swallowed := false
	var spat := false
	var hidden := false
	for i in 300:
		sim.step({})
		for ev: Dictionary in sim.events:
			swallowed = swallowed or String(ev["t"]) == "golf_fu_mouths_swallow"
			spat = spat or String(ev["t"]) == "golf_fu_mouths_spit"
		hidden = hidden or course.is_lost(1)
	return [swallowed, spat, int(course.relocations.get(1, 0)), GolfFu.path_coords(spec, Vector2(ball.pos.x, ball.pos.z)).x, hidden]


func test_open_jaws_take_a_ball_and_the_tail_drops_it() -> void:
	var r := _send(5.5, 0.2)
	t.check(bool(r[0]) and bool(r[1]) and bool(r[4]) and int(r[2]) == 1 and float(r[3]) > 59.0,
		"at 5.5 m/s with the jaws open: swallowed, hidden, out of the tail (at s %.1f)" % float(r[3]))
	t.done()


## Real Swings from 6 m out on the axis: a light, a medium and a full Swing
## all go in, released with the jaws open; so does a ball creeping in at 1
## m/s (a soft putt at the end of its roll) and one rolled in at 14.6.
func test_any_pace_goes_in_a_light_medium_or_full_swing() -> void:
	var m := _mouth()
	var axis: Vector2 = m[1]
	var at: Vector2 = (m[0] as Vector2) - axis * 6.0
	for c: Array in [[0.25, "light"], [0.55, "medium"], [1.0, "full"]]:
		var r := GolfFuTestKit.swing(HOLE, "tiger", at, axis, float(c[0]), 8.0)
		var ev: Dictionary = r["events"]
		t.check(int(ev.get("golf_fu_mouths_swallow", 0)) == 1,
			"a %s Swing (%.1f m/s) is swallowed (%s)" % [c[1], float(r["v0"]), str(ev.keys())])
	for speed: float in [1.0, 3.0, 9.0, 14.6]:
		t.check(bool(_send(speed, 0.2, 0.0, Vector2.ZERO, 1.65 if speed < 2.0 else 3.0)[0]), "rolled in at %.1f m/s: swallowed" % speed)
	t.done()


func test_shut_jaws_bounce_any_pace() -> void:
	for speed: float in [2.0, 5.5, 14.6]:
		var r := _send(speed, Rules.GOLF_FU_MOUTH_OPEN + 0.1, 0.0, Vector2.ZERO, 2.4)
		t.check(not bool(r[0]) and float(r[3]) < 30.0, "%.1f m/s into shut jaws: it bounces off (s %.1f)" % [speed, float(r[3])])
	t.done()


## Forgiving on line and angle: off-centre within the lip, or aimed at the
## mouth from 30 or 45 degrees, it goes in; wide of the lip, or skimming
## across at 70 degrees, it misses.
func test_it_forgives_line_and_angle_but_not_a_miss() -> void:
	var axis: Vector2 = _mouth()[1]
	for off: float in [-1.1, 1.1]:
		t.check(bool(_send(8.0, 0.2, off)[0]), "%.1f m off the axis at 8 m/s: swallowed" % off)
	for deg: float in [30.0, -45.0]:
		t.check(bool(_send(8.0, 0.2, 0.0, axis.rotated(deg_to_rad(deg)), 3.5)[0]),
			"aimed at the mouth from %.0f degrees: swallowed" % deg)
	for off: float in [-2.2, 2.2]:
		t.check(not bool(_send(8.0, 0.2, off)[0]), "%.1f m off the axis: it misses the lip" % off)
	t.check(not bool(_send(8.0, 0.2, 0.0, axis.rotated(deg_to_rad(70.0)), 2.2)[0]), "skimming across at 70 degrees: no")
	t.done()


func test_a_resting_ball_is_not_inhaled_as_the_jaws_open() -> void:
	var sim := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := sim.hazard as GolfFu
	GolfFuTestKit.put(sim.fighters[1], GolfFu.path_point(course.layout(), 80.0, 2.0))
	var head: Array = course.layout()["mouth_heads"][0]
	var m := _mouth()
	var axis: Vector2 = m[1]
	var touching: Vector2 = (head[0] as Vector2) - axis * (Rules.GOLF_FU_MOUTH_RADIUS + Rules.GONG_BALL_RADIUS + 0.01)
	while GolfFuMouths.open(sim.fight_time):
		sim.step({})
	var ball := course.ball_for(1)
	ball.pos = Vector3(touching.x, 0, touching.y)
	ball.vel = Vector3.ZERO
	var swallowed := false
	for i in roundi(4.0 / Rules.DT):
		sim.step({})
		for ev: Dictionary in sim.events:
			swallowed = swallowed or String(ev["t"]) == "golf_fu_mouths_swallow"
	t.check(not swallowed, "a ball at rest against the shut jaws stays put as they open")
	t.done()


func test_a_lone_bot_holes_out_past_the_mouth() -> void:
	for animal: String in ["elephant", "duck", "monkey"]:
		var took := GolfFuTestKitA.solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()
