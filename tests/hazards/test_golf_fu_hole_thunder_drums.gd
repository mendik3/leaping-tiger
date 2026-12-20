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
	t.done()


## A hard knock (a full Swing, not a Smash: the fighter still has Balance)
## from the tee lawn toward the middle terrace stops at the Hedge.
func test_the_tee_lawn_hedge_holds_a_knocked_fighter() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "mouse"}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var spec := (s.hazard as GolfFu).layout()
	var f: Fighter = s.fighters[1]
	var at := GolfFu.path_point(spec, 15.0, -4.5)
	f.pos = Vector3(at.x, 0, at.y)
	var left := (GolfFu.path_at(spec, 15.0)[1] as Vector2).orthogonal()
	f.apply_hit(left, 1.0, 1.0)
	t.check(not f.smashed and f.balance > 0.0, "a knock, not a Smash")
	for i in ceili(3.0 / Rules.DT):
		s.step({})
	var course := s.hazard as GolfFu
	var across := (Vector2(f.pos.x, f.pos.z) - GolfFu.path_point(spec, 15.0, 0.0)).dot(left)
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


## Drum A is no free skip: a full Swing from the tee onto its skin is thrown
## to the middle terrace only on the beat (GOLF_FU_DRUM_TAUT around a BOOM);
## off it the ball rolls over the slack skin and plays on down the tee lawn.
## Every animal's full Swing has a moment in the cycle that lands it; most
## moments do not.
func test_drum_a_throws_only_on_the_beat() -> void:
	var speeds: Array[float] = []
	for animal: String in Rules.ANIMALS.keys():
		var v := snappedf(GolfFuStrike.shot_speed(animal, 1.0), 0.01)
		if not speeds.has(v):
			speeds.append(v)
	var lands := {}
	var popped_off_beat := 0
	var dunked_off_beat := 0
	var tries := 0
	for speed: float in speeds:
		lands[speed] = 0
		for i in 25:
			var run := _at_drum_a(Rules.GOLF_FU_DRUM_BEAT + i * 0.2, speed)
			tries += 1
			if bool(run[0]):
				if float(run[2]) > 85.0:
					lands[speed] = int(lands[speed]) + 1
			elif bool(run[1]):
				dunked_off_beat += 1
			if bool(run[0]) and not bool(run[3]):
				popped_off_beat += 1
	var landed := 0
	var each := true
	for speed: float in speeds:
		landed += int(lands[speed])
		each = each and int(lands[speed]) > 0
	t.check(each, "every animal's full Swing lands on the middle terrace at some moment (%s)" % str(lands))
	t.check(landed * 4 < tries, "only on the beat: %d of %d launch moments land it" % [landed, tries])
	t.check(popped_off_beat == 0 and dunked_off_beat == 0,
		"off the beat it is never thrown (%d) and never Dunked (%d): it rolls over" % [popped_off_beat, dunked_off_beat])
	t.done()


## [thrown, Dunked, where it ended (s), thrown on the beat] for a ball
## rolled from the tee at drum A's skin at `speed`, let go at `launch`.
func _at_drum_a(launch: float, speed: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 2.0, 3.0))
	while s.fight_time < launch - 0.0001:
		s.step({})
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(spec, 4.0, 0.0)
	var along := from.direction_to(GolfFu.path_point(spec, 13.0, -4.2))
	course.stroke(1)
	ball.pos = Vector3(from.x, 0.0, from.y)
	ball.vel = Vector3(along.x * speed, 0, along.y * speed)
	var thrown := false
	var on_beat := false
	var dunked := false
	for i in ceili(6.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_taiko_drums_pop":
				thrown = true
				var next := GolfFuTaikoDrums.to_beat(s.fight_time)
				on_beat = minf(next, Rules.GOLF_FU_DRUM_BEAT - next) <= Rules.GOLF_FU_DRUM_TAUT * 0.5 + Rules.DT * 1.5
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
	return [thrown, dunked, course.progress_at(Vector2(ball.pos.x, ball.pos.z)), on_beat]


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


## Rollback with balls sent into a gong hairpin and at the dais kicker.
func test_rollback_on_thunder_drums() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(34.0, -2.0), 12.0], [420, 2, Vector2(122.0, 0.0), 12.0],
		[600, 3, Vector2(122.0, 0.0), 8.0]])
	var events: Dictionary = got["events"]
	t.check(events.has("golf_fu_gong_walls_ring") and events.has("golf_fu_kickers_launch"),
		"the rollback run rang a gong and flew the dais kicker (%s)" % [events.keys()])
	t.done()
