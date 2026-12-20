extends RefCounted
## Hole 4, Thunder Drums (docs/golf-fu-course.md, tools/golf_fu_sketch.py): its
## shape and Hedges, the gong-wall hairpins, the dais kicker, bots (alone
## and four together), prediction and rollback.

var t: RuleTests

const HOLE := "thunder_drums"
const Gate := preload("res://tests/hazards/golf_fu/hole_gate.gd")


func test_thunder_drums_has_the_sketch_shape() -> void:
	Gate.shape(t, HOLE, 143.69, 4.0, 139.0)
	var spec := GolfFu.course(HOLE)
	var h := func(s: float) -> float: return GolfFu.path_height(spec, s).x
	t.check(is_zero_approx(h.call(20.0)) and is_equal_approx(h.call(80.0), 1.2) and is_equal_approx(h.call(125.0), 2.4)
		and is_equal_approx(h.call(140.0), 2.9), "three terraces at 0, 1.2 and 2.4 m, the dais at 2.9")
	t.check((GolfFuWalls.hedges_needed(spec) as Array).size() == 4, "the tee lawn, the middle terrace (both sides) and the dais need Hedges")
	var raw := Rules.golf_fu_hole(HOLE)
	t.check((raw["hedge_gaps"] as Array).size() == 2, "with a gap in two of them where drum A throws fighters across")
	t.done()


## A hard knock (a full Swing, not a Smash: the fighter still has Balance)
## from the tee lawn toward the middle terrace stops at the Hedge.
func test_the_tee_lawn_hedge_holds_a_knocked_fighter() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "mouse"}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var spec := (s.hazard as GolfFu).layout()
	var f: Fighter = s.fighters[1]
	var at := GolfFu.path_point(spec, 20.0, -4.5)
	f.pos = Vector3(at.x, 0, at.y)
	var left := (GolfFu.path_at(spec, 20.0)[1] as Vector2).orthogonal()
	f.apply_hit(left, 1.0, 1.0)
	t.check(not f.smashed and f.balance > 0.0, "a knock, not a Smash")
	for i in ceili(3.0 / Rules.DT):
		s.step({})
	var course := s.hazard as GolfFu
	var across := (Vector2(f.pos.x, f.pos.z) - GolfFu.path_point(spec, 20.0, 0.0)).dot(left)
	t.check(across > 7.0, "the knock carries it to the Hedge at the lawn's edge (%.1f m out of 8.5)" % across)
	t.check(not s.ringout_times.has(1) and course.progress_at(Vector2(f.pos.x, f.pos.z)) < 30.0,
		"the fighter stays on the tee lawn (progress %.1f)" % course.progress_at(Vector2(f.pos.x, f.pos.z)))
	t.done()


## A hard ball into the first hairpin rings a gong on its outer balustrade.
func test_the_hairpin_gongs_ring() -> void:
	var got: Array = Gate.roll(HOLE, Vector2(34.0, -2.0), 12.0, 2.0)
	t.check((got[1] as Dictionary).has("golf_fu_gong_walls_ring"), "a 12 m/s ball rings a hairpin gong (%s)" % [(got[1] as Dictionary).keys()])
	t.done()


## The dais kicker (lip s 126, 9.5 m/s): faster flies the Slider onto the
## dais; softer rolls back.
func test_the_dais_kicker() -> void:
	var hard: Array = Gate.roll(HOLE, Vector2(122.0, 0.0), 12.0, 2.5)
	var course := (hard[0] as RoundSim).hazard as GolfFu
	var ball := course.ball_for(1)
	var landed := course.progress_at(Vector2(ball.pos.x, ball.pos.z))
	t.check(int((hard[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 1 and (landed > 132.0 or course.holed)
		and not (hard[1] as Dictionary).has("golf_fu_dunk"), "12 m/s flies the Slider onto the dais (s %.1f)" % landed)
	var soft: Array = Gate.roll(HOLE, Vector2(122.0, 0.0), 8.0, 1.5)
	t.check(int((soft[1] as Dictionary).get("golf_fu_kickers_back", 0)) == 1, "8 m/s rolls back off the ramp")
	t.done()


## Drum A throws any ball rolling onto it (no timing, no pace window) onto
## the middle terrace, 79 m of path on, but only a square hit: played from
## the tee, aims across the drum show the risk. Within about half a metre of
## its middle the ball lands on the terrace; further off it drops short into
## the gap (a Dunk, a stroke, back to the tee); past the rim it plays on down
## the lawn. Pace never matters.
func test_drum_a_throws_square_balls_and_drops_glancing_ones() -> void:
	var spec := GolfFu.course(HOLE)
	var c: Vector2 = (GolfFuTaikoDrums.drums(spec)[0] as Dictionary)["at"]
	var from := GolfFu.path_point(spec, 4.0, 0.0)
	var side := from.direction_to(c).orthogonal()
	var landed := 0
	var dunked := 0
	var square_ok := true
	var glancing_dunk := true
	var report := []
	for k in range(-14, 15):
		var off := k * 0.1
		var run := _at_drum_a(c + side * off, 11.0)
		if bool(run[0]) and not bool(run[1]) and float(run[2]) > 85.0:
			landed += 1
		if bool(run[1]):
			dunked += 1
		if absf(off) <= 0.3:
			square_ok = square_ok and bool(run[0]) and not bool(run[1]) and float(run[2]) > 85.0
		if absf(off) >= 0.8 and absf(off) <= 1.0:
			glancing_dunk = glancing_dunk and bool(run[1])
		report.append("%.1f:%s" % [off, "L" if float(run[2]) > 85.0 and not bool(run[1]) else ("D" if bool(run[1]) else "-")])
	t.check(square_ok, "a square hit lands on the middle terrace (%s)" % " ".join(report))
	t.check(glancing_dunk and dunked >= 4, "a glancing hit drops short into the gap: %d Dunks" % dunked)
	t.check(landed >= 5 and landed <= 13, "%d of 29 aims across the drum land the skip" % landed)
	var slow := _at_drum_a(c, 8.0)
	var fast := _at_drum_a(c, 17.0)
	t.check(float(slow[2]) > 85.0 and float(fast[2]) > 85.0 and not bool(slow[1]) and not bool(fast[1]),
		"a putt and a drive aimed square both land (s %.1f, %.1f)" % [float(slow[2]), float(fast[2])])
	t.done()


## [thrown, Dunked, where it ended (s)] for a ball played from the tee at
## `aim` at `speed`.
func _at_drum_a(aim: Vector2, speed: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 2.0, 3.0))
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(spec, 4.0, 0.0)
	var along := from.direction_to(aim)
	course.stroke(1)
	ball.pos = Vector3(from.x, 0.0, from.y)
	ball.vel = Vector3(along.x * speed, 0, along.y * speed)
	var thrown := false
	var dunked := false
	for i in ceili(5.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			thrown = thrown or String(ev["t"]) == "golf_fu_taiko_drums_pop"
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
		if dunked:
			break
	return [thrown, dunked, course.progress_at(Vector2(ball.pos.x, ball.pos.z))]


## A fighter walking square onto either drum is thrown onto its target (drum
## A's through the gaps left in the Hedges): no Ring-out, its footing the
## Leg it landed on. Clipping the rim, it falls short: a Ring-out.
func test_the_drums_throw_fighters_along_the_route() -> void:
	var spec := GolfFu.course(HOLE)
	for i in 2:
		var d: Dictionary = GolfFuTaikoDrums.drums(spec)[i]
		var square := _walk_onto(d, 0.0)
		t.check(int(square[0]) == 1 and int(square[1]) == 0 and float(square[2]) > (85.0 if i == 0 else 115.0),
			"drum %s throws a fighter walking on square onto its target (s %.1f), no Ring-out" % ["AB"[i], float(square[2])])
		var rim := _walk_onto(d, float(d["radius"]) * 0.9)
		t.check(int(rim[0]) == 1 and int(rim[1]) >= 1, "drum %s throws one clipping its rim short: a Ring-out" % "AB"[i])
	t.done()


## [throws, Ring-outs, its footing's progress after] for a fighter walking
## onto drum d along its throw line's back, `off` m to the side.
func _walk_onto(d: Dictionary, off: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	var c: Vector2 = d["at"]
	var line: Vector2 = d["line"]
	var way := line.orthogonal()  # across the throw line: walk on from the side
	GolfFuTestKit.put(f, c - way * 2.5 + line * off)
	var throws := 0
	var outs := 0
	for k in ceili(3.0 / Rules.DT):
		var frame := InputFrame.new()
		frame.move = way if throws == 0 else Vector2.ZERO
		s.step({1: frame})
		for ev: Dictionary in s.events:
			throws += 1 if String(ev["t"]) == "golf_fu_taiko_drums_throw" else 0
			outs += 1 if String(ev["t"]) in ["ringout", "golf_fu_skip"] else 0
	return [throws, outs, course.progress(1)]


## Main's charged-Swing bots overshoot the drums and gong walls here, so
## bots are a crash check only (the user's rule: never tune a hole for bots).
func test_lone_bots_play_thunder_drums() -> void:
	Gate.lone_bots_play(t, HOLE, Rules.ANIMALS.keys(), [1])
	t.done()


func test_four_bots_finish_thunder_drums() -> void:
	Gate.four_bots(t, HOLE)
	t.done()


## Client prediction by the tee lawn's Hedge, climbing the gong hairpin and
## on the dais.
func test_prediction_replay_on_thunder_drums() -> void:
	Gate.prediction(t, HOLE, [Vector2(15.0, -5.5), Vector2(52.0, 2.0), Vector2(131.0, 3.0)])
	t.done()


## Rollback with balls sent into a gong hairpin, at the dais kicker and onto
## drum B.
func test_rollback_on_thunder_drums() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(34.0, -2.0), 12.0], [420, 2, Vector2(122.0, 0.0), 12.0],
		[600, 3, Vector2(122.0, 0.0), 8.0], [500, 4, Vector2(92.0, 1.8), 8.0]])
	var events: Dictionary = got["events"]
	t.check(events.has("golf_fu_gong_walls_ring") and events.has("golf_fu_kickers_launch")
		and events.has("golf_fu_taiko_drums_pop"),
		"the rollback run rang a gong, flew the dais kicker and threw a ball off a drum (%s)" % [events.keys()])
	t.done()
