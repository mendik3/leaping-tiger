extends RefCounted
## Hole 1, Bamboo Bend (docs/golf-fu-course.md, tools/golf_fu_sketch.py): its
## shape, the lacquer lane from the pace mark, the bamboo ski-jump, bots
## (alone and four together), prediction and rollback.

var t: RuleTests

const HOLE := "bamboo_bend"
const Gate := preload("res://tests/hazards/golf_fu/hole_gate.gd")


func test_bamboo_bend_has_the_sketch_shape() -> void:
	Gate.shape(t, HOLE, 150.68, 4.0, 146.0)
	var spec := GolfFu.course(HOLE)
	var gauntlet: Array = (spec["walls"] as Array)[0]
	t.check(is_equal_approx(float(gauntlet[0]), 88.5) and is_equal_approx(float(gauntlet[1]), 101.5)
		and is_zero_approx(float(gauntlet[2])) and is_equal_approx(GolfFu.width_at(spec, 95.0), 3.0),
		"the 6 m gauntlet lane has bamboo walls on both sides from 88.5 to 101.5 m")
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedge is needed")
	t.done()


## The polished lane starts at the pace mark (s 78) and runs through the
## gauntlet: a ball there barely slows.
func test_the_lacquer_starts_at_the_pace_mark() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var spec := course.layout()
	t.check(not GolfFuLacquer.on(course, GolfFu.path_point(spec, 77.0, 0.0))
		and GolfFuLacquer.on(course, GolfFu.path_point(spec, 79.0, 1.5))
		and GolfFuLacquer.on(course, GolfFu.path_point(spec, 100.0, 2.0))
		and not GolfFuLacquer.on(course, GolfFu.path_point(spec, 103.0, 0.0)),
		"lacquer from s 78 (2 m past the pace mark at s 76) to the gauntlet's end, not before or after")
	t.done()


## The ski-jump (lip s 87.5, across -1.6): 10.9 m/s or more flies over the
## gauntlet's walls and lands past them; slower is turned back; the
## gauntlet's own line down the middle never touches it.
func test_the_ski_jump_flies_a_hard_ball_over_the_gauntlet() -> void:
	var hard: Array = Gate.roll(HOLE, Vector2(82.0, -1.6), 13.0, 3.0)
	var s: RoundSim = hard[0]
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var landed := course.progress_at(Vector2(ball.pos.x, ball.pos.z))
	t.check(int((hard[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 1 and landed > 101.5
		and int((hard[1] as Dictionary).get("golf_fu_dunk", 0)) == 0,
		"13 m/s at the ski-jump flies, landing past the gauntlet (s %.1f)" % landed)
	var soft: Array = Gate.roll(HOLE, Vector2(82.0, -1.6), 9.0, 1.5)
	t.check(int((soft[1] as Dictionary).get("golf_fu_kickers_back", 0)) == 1
		and int((soft[1] as Dictionary).get("golf_fu_kickers_launch", 0)) == 0, "9 m/s is turned back off the ramp")
	var middle: Array = Gate.roll(HOLE, Vector2(80.0, 0.0), 9.0, 1.5)
	t.check(not (middle[1] as Dictionary).has("golf_fu_kickers_back") and not (middle[1] as Dictionary).has("golf_fu_kickers_launch"),
		"a ball down the middle passes the ski-jump by")
	t.done()


## The gauntlet's three dummies work in unison: shut together (a blockade
## across the 6 m lane) until the DONG, then open in a wave down the line.
func test_the_gauntlet_is_a_timed_blockade() -> void:
	var spec := GolfFu.course(HOLE)
	var all: Array = GolfFuMookJongs.dummies(spec)
	var line: Array = []
	for d: Dictionary in all:
		if float(d["s"]) > 88.5 and float(d["s"]) < 101.5:
			line.append(d)
	t.check(line.size() == 3, "three dummies stand in the gauntlet (%d)" % line.size())
	var dong := Rules.GOLF_FU_GAUNTLET_CYCLE * 3.0 - 1.0
	var shut := true
	var wave := true
	for k in line.size():
		var d: Dictionary = line[k]
		shut = shut and not GolfFuMookJongs.is_open(d, dong - 0.1)
		var opens := dong + k * Rules.GOLF_FU_GAUNTLET_LAG
		wave = wave and not GolfFuMookJongs.is_open(d, opens - 0.05) and GolfFuMookJongs.is_open(d, opens + 0.05)
	t.check(shut, "just before the DONG all three are shut: nothing gets through")
	t.check(wave, "from the DONG they open one after another, GOLF_FU_GAUNTLET_LAG s apart")
	t.done()


## On the hole itself (its real lacquer and rise): a ball let go from the
## pace mark beside the posts on the cue, as hard as any animal's full or
## three-quarter Swing (11.4-14.7 m/s), runs the wave through with 0.3 s to
## spare either side; the softest Swings get through on the cue only from
## 10.7 m/s (the light animals'); let go well early or late, an arm bats it.
func test_a_full_swing_on_the_cue_runs_the_gauntlet() -> void:
	var cue := Rules.GOLF_FU_GAUNTLET_CYCLE * 3.0 - 1.0 - Rules.GOLF_FU_GAUNTLET_RELEASE
	var speeds: Array[float] = [11.4, 12.0, 12.6, 13.2, 13.8, 14.4, 14.7]
	for animal: String in Rules.ANIMALS.keys():
		for c: float in [0.75, 1.0]:
			var v := snappedf(GolfFuStrike.shot_speed(animal, c), 0.01)
			if not speeds.has(v):
				speeds.append(v)
	speeds.sort()
	var missed: Array = []
	for speed: float in speeds:
		for off: float in [-0.3, 0.0, 0.3]:
			var run := _from_mark(cue + off, speed)
			if int(run[0]) > 0 or float(run[1]) < 101.5:
				missed.append("%.1f m/s %+.1f s (s %.1f)" % [speed, off, float(run[1])])
	for speed: float in [10.72, 11.24]:
		var run := _from_mark(cue, speed)
		if int(run[0]) > 0 or float(run[1]) < 101.5:
			missed.append("soft %.2f m/s (s %.1f)" % [speed, float(run[1])])
	t.check(missed.is_empty(), "on the cue at %s m/s every ball gets past the gauntlet (missed: %s)" % [
		str(speeds), str(missed)])
	var early := _from_mark(cue - 1.0, 14.0)
	t.check(int(early[0]) > 0 and float(early[1]) < 101.5, "a full Swing 1 s early is batted back (%d bats)" % int(early[0]))
	var late := _from_mark(cue + 1.2, 9.0)
	t.check(int(late[0]) > 0 and float(late[1]) < 101.5, "a soft one 1.2 s late is batted back (%d bats)" % int(late[0]))
	t.done()


## A bot's shot down the lacquered gauntlet lane: whatever the families
## settle on (lacquer softens a putt, the dummies time it), every shot let
## go is one the dummies call clear: their timed pace wins over lacquer's.
func test_the_dummies_pace_wins_on_the_lacquer() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var mooks: GolfFuMookJongs = null
	for g: GolfFuGimmick in course.gimmicks:
		if g is GolfFuMookJongs:
			mooks = g
	var spots: Array[Vector2] = []
	for at: float in [79.0, 82.0, 85.0]:
		spots.append(GolfFu.path_point(spec, at, 1.6))
	var bad: Array = []
	var played := 0
	for i in ceili(Rules.GOLF_FU_GAUNTLET_CYCLE / 0.05):
		while s.fight_time < 8.0 + i * 0.05 - 0.0001:
			s.step({})
		for ball: Vector2 in spots:
			var aim := ball.direction_to(GolfFu.path_point(spec, 91.0, 1.6))
			for charge: float in [1.0, 0.75]:
				var say := course.bot_shot(1, ball, aim, charge)
				if bool(say.get("wait", false)):
					continue
				var c := float(say.get("charge", charge))
				played += 1
				if not mooks.clear_shot(course, ball, aim, GolfFuStrike.shot_speed("tiger", c), GolfFuStrike.shot_delay("tiger", c)):
					bad.append("t %.2f s %.0f charge %.2f -> %.2f" % [s.fight_time, course.progress_at(ball), charge, c])
	t.check(played > 0 and bad.is_empty(), "%d shots let go over a cycle, every one clear of the arms (not: %s)" % [played, str(bad)])
	t.done()


## A walker going in on the DONG rides the wave through unstruck; one going
## in half a cycle early is struck.
func test_a_walker_on_the_dong_rides_the_wave() -> void:
	var dong := Rules.GOLF_FU_GAUNTLET_CYCLE * 3.0 - 1.0
	var on_time := _walk_in(dong)
	t.check(int(on_time[0]) == 0 and float(on_time[1]) > 101.5,
		"in on the DONG: through to s %.1f, struck %d times" % [float(on_time[1]), int(on_time[0])])
	var early := _walk_in(dong - 2.0)
	t.check(int(early[0]) > 0, "in 2 s early: struck (%d)" % int(early[0]))
	t.done()


## [bats, where the ball ended (s)] for a ball from the pace mark beside the
## posts at `speed`, let go at fight time `launch`.
func _from_mark(launch: float, speed: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 30.0, 0.0))
	while s.fight_time < launch - 0.0001:
		s.step({})
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(spec, 91.0 - Rules.GOLF_FU_GAUNTLET_MARK, 1.6)
	var along := from.direction_to(GolfFu.path_point(spec, 91.0, 1.6))
	ball.pos = Vector3(from.x, course.floor_height(from), from.y)
	ball.vel = Vector3(along.x * speed, 0, along.y * speed)
	var bats := 0
	for i in ceili(5.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			bats += 1 if String(ev["t"]) == "golf_fu_mook_jongs_bat" else 0
	return [bats, course.progress_at(Vector2(ball.pos.x, ball.pos.z))]


## [strikes, where it got to (s)] for a medium fighter standing at the edge
## of dummy 1's sweep, beside the posts, that sets off down the gauntlet at
## fight time `at`.
func _walk_in(at: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var start := 91.0 - 2.3 - f.stat("radius") - 0.2
	while s.fight_time < at - 0.0001:
		GolfFuTestKit.put(f, GolfFu.path_point(spec, start, 1.6))
		s.step({})
	var strikes := 0
	for i in ceili(5.0 / Rules.DT):
		var me := Vector2(f.pos.x, f.pos.z)
		var ahead := GolfFu.path_point(spec, minf(course.progress_at(me) + 2.0, 115.0), 1.6)
		var frame := InputFrame.new()
		frame.move = me.direction_to(ahead)
		s.step({1: frame})
		for ev: Dictionary in s.events:
			strikes += 1 if String(ev["t"]) == "golf_fu_mook_jongs_strike" else 0
	return [strikes, course.progress_at(Vector2(f.pos.x, f.pos.z))]


func test_lone_bots_hole_out_on_bamboo_bend() -> void:
	Gate.lone_bots(t, HOLE, Rules.ANIMALS.keys(), [1])
	t.done()


func test_four_bots_finish_bamboo_bend() -> void:
	Gate.four_bots(t, HOLE)
	t.done()


## Client prediction in the quiet lane, on the lacquer and in the gauntlet.
func test_prediction_replay_on_bamboo_bend() -> void:
	Gate.prediction(t, HOLE, [Vector2(16.0, -4.6), Vector2(84.0, 1.0), Vector2(95.0, 0.0)])
	t.done()


## Rollback with balls sent at the ski-jump and down the lacquer.
func test_rollback_on_bamboo_bend() -> void:
	var got := Gate.rollback_with(t, HOLE, [[400, 1, Vector2(82.0, -1.6), 13.0], [420, 2, Vector2(80.0, 0.0), 8.0],
		[600, 3, Vector2(82.0, -1.6), 8.0]])
	var events: Dictionary = got["events"]
	t.check(events.has("golf_fu_kickers_launch") and events.has("golf_fu_kickers_back"),
		"the rollback run launched a ball off the ski-jump and turned one back (%s)" % [events.keys()])
	t.done()
