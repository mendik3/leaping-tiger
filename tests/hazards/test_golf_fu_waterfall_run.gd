extends RefCounted
## Waterfall Run (docs/golf-fu-course.md, hole 8): its shape, the pachinko
## board as placed, the bot gate, four bots and a rollback check through the
## board.

var t: RuleTests

const HOLE := "waterfall_run"
const STROKES := 14


func test_shape() -> void:
	GolfFuHoleChecks.shape(t, HOLE, 275.4)
	var spec := GolfFuPath.course(HOLE)
	var drop := GolfFuPath.path_height(spec, 124.0).x - GolfFuPath.path_height(spec, 139.0).x
	t.check(drop > 2.4 and drop < 2.8, "the pachinko board drops %.2f m over 15 m" % drop)
	t.check(GolfFuPath.path_height(spec, 4.0).x > 6.4 and GolfFuPath.path_height(spec, 271.0).x < 0.1,
		"the hole runs down the mountain from 6.5 m to 0")
	t.done()


## No line down the pachinko board misses the pegs: real full Swings from
## above it (a light's, a medium's, a heavy's, on three lines; from between
## the last gate wheel and the board) all meet them.
func test_every_swing_down_the_board_meets_the_pegs() -> void:
	var spec := GolfFuPath.course(HOLE)
	for animal: String in ["mouse", "tiger", "elephant"]:
		for across: float in [-2.5, 0.4, 2.5]:
			var r := GolfFuTestKit.swing(HOLE, animal, GolfFuPath.path_point(spec, 121.5, across), GolfFuPath.path_at(spec, 121.5)[1], 1.0, 6.0)
			t.check(int((r["events"] as Dictionary).get("golf_fu_pegs_ping", 0)) > 0,
				"the %s's full Swing down the board at %.1f across meets the pegs (%d pings)" % [
					animal, across, int((r["events"] as Dictionary).get("golf_fu_pegs_ping", 0))])
	t.done()


## The fish slot is water all along: a ball that comes to rest anywhere in it
## is Dunked (back to where it was struck from), never left in a pocket
## where every forward shot is Dunked.
func test_no_ball_rests_in_the_fish_slot() -> void:
	var spec := GolfFuPath.course(HOLE)
	var dry := 0
	for s0: float in [139.4, 140.0, 140.8, 141.6, 142.4, 143.2, 143.9]:
		for across: float in [2.9, 3.35, 3.85]:
			var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
			var course := s.hazard as GolfFu
			GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 4.0, 0.0))
			var b := course.ball_for(1)
			var p := GolfFuPath.path_point(spec, s0, across)
			course.struck_from[1] = GolfFuPath.path_point(spec, 118.0, 0.0)
			b.pos = Vector3(p.x, 0, p.y)
			b.vel = Vector3.ZERO
			var dunked := false
			for i in ceili(2.0 / Rules.DT):
				s.step({1: InputFrame.new()})
				for ev: Dictionary in s.events:
					dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
			dry += 0 if dunked else 1
	t.check(dry == 0, "a ball at rest anywhere in the fish slot is Dunked (%d of 21 spots stay dry)" % dry)
	t.done()


func test_bot_gate() -> void:
	GolfFuHoleChecks.gate(t, HOLE, STROKES)
	t.done()


func test_bots_from_the_streams_and_slots() -> void:
	var limit := GolfFuHoleChecks.budget(HOLE, STROKES)
	GolfFuHoleChecks.from_spot(t, HOLE, "elephant", 60.0, -2.8, limit)  # stream 1, near its pool
	GolfFuHoleChecks.from_spot(t, HOLE, "mouse", 118.0, -2.0, limit)  # above the board
	GolfFuHoleChecks.from_spot(t, HOLE, "tiger", 142.0, 1.1, limit, 3)  # in the sand slot
	GolfFuHoleChecks.from_spot(t, HOLE, "duck", 178.0, -3.3, limit, 5)  # stream 2, near its pool
	GolfFuHoleChecks.from_spot(t, HOLE, "panda", 240.0, 2.6, limit, 9)  # stream 3, past wheel 2
	t.done()


func test_four_bots_finish() -> void:
	GolfFuHoleChecks.four_bots(t, HOLE, 360.0)
	t.done()


## Rollback: a ball is put above the board and its bot plays it down.
func test_rollback_down_the_board() -> void:
	var spot := GolfFuPath.path_point(GolfFuPath.course(HOLE), 121.5, 0.5)
	var counts := GolfFuTestKit.rollback(t, HOLE, 1500, func(m: MatchSim, tick: int) -> void:
		if tick == 300:
			var course := m.sim.hazard as GolfFu
			var id: int = m.ids()[0]
			var b := course.ball_for(id)
			b.pos = Vector3(spot.x, 0, spot.y)
			b.vel = Vector3.ZERO
			GolfFuTestKit.put(m.sim.fighters[id], spot - Vector2(0.0, 0.0) + (GolfFuPath.path_at(GolfFuPath.course(HOLE), 121.5)[1] as Vector2) * -1.6))
	var ev: Dictionary = counts["events"]
	t.check(int(ev.get("golf_fu_pegs_ping", 0)) >= 1, "the rollback run saw a ball down the board (%d pings)" % int(ev.get("golf_fu_pegs_ping", 0)))
	t.done()


## A bot whose ball was Dunked back above the board plays another slant down
## it, so a line that ended in the koi pond is not played over and over.
func test_bots_change_their_line_down_the_board_after_a_dunk() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var pegs := course.family("pegs") as GolfFuPegs
	var ball := GolfFuPath.path_point(spec, 114.0, -1.6)
	var goal := GolfFuPath.path_point(spec, 140.0, 0.0)
	var lines: Array[Vector2] = []
	for tries in Rules.GOLF_FU_PEGS_BOT_TURNS.size():
		var aim := pegs.aim_goal(course, ball, goal, tries)
		t.check(not aim in lines, "try %d aims somewhere new (%s)" % [tries, aim])
		lines.append(aim)
	t.done()


## A family's bot_shot turns a lined-up shot by at most GOLF_FU_BOT_AIM_TURN,
## so the ball stays inside the Swing's arc.
func test_a_family_turns_a_bot_shot_only_a_little() -> void:
	var say := GolfFuZones.bot_aim(Vector2.ZERO, Vector2.RIGHT, Vector2(0, 10))
	var aim: Vector2 = say.get("aim", Vector2.RIGHT)
	t.check(is_equal_approx(absf(Vector2.RIGHT.angle_to(aim)), Rules.GOLF_FU_BOT_AIM_TURN),
		"a quarter turn asked for is capped at %.2f rad (%.2f)" % [Rules.GOLF_FU_BOT_AIM_TURN, Vector2.RIGHT.angle_to(aim)])
	say = GolfFuZones.bot_aim(Vector2.ZERO, Vector2.RIGHT, Vector2(10, 1))
	aim = say.get("aim", Vector2.RIGHT)
	t.check(aim.is_equal_approx(Vector2(10, 1).normalized()), "a small turn is played as asked")
	t.done()


# --- The playtest notes: stream 1 a race, wheels across the fairway, the
# --- firework slot's jackpot ----------------------------------------------

## A lone round with its fighter parked on the tee and ball 1 set at (s,
## across) moving `speed` m/s along the path, `wait` s into the fight.
func _ball_round(s_at: float, across: float, speed: float, wait := 0.0) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 4.0, 3.0))
	while s.fight_time < wait - 0.0001:
		s.step({})
	var b := course.ball_for(1)
	var p := GolfFuPath.path_point(spec, s_at, across)
	var d: Vector2 = GolfFuPath.path_at(spec, s_at)[1]
	course.struck_from[1] = p
	b.pos = Vector3(p.x, 0, p.y)
	b.vel = Vector3(d.x, 0, d.y) * speed
	return s


## Stream 1 is a race: a ball set down in it runs at the race's pace, and
## nothing at its end Dunks it: it is boosted on round the first bend toward
## the mill wheel.
func test_stream_one_is_a_race_round_the_first_bend_with_no_pool() -> void:
	var spec := GolfFuPath.course(HOLE)
	t.check(GolfFuStreams.current_at(spec, GolfFuPath.path_point(spec, 40.0, -2.8)).length() > Rules.GOLF_FU_STREAMS_RACE - 0.01,
		"stream 1 flows at the race's %.0f m/s" % Rules.GOLF_FU_STREAMS_RACE)
	t.check(is_equal_approx(GolfFuStreams.current_at(spec, GolfFuPath.path_point(spec, 160.0, -3.3)).length(), Rules.GOLF_FU_STREAMS_SPEED),
		"stream 2 keeps the plain flow")
	for across: float in [-3.6, -2.8, -2.0]:
		var s := _ball_round(16.0, across, 0.0)
		var course := s.hazard as GolfFu
		var b := course.ball_for(1)
		var fastest := 0.0
		var dunked := false
		for i in roundi(10.0 / Rules.DT):
			s.step({})
			fastest = maxf(fastest, Vector2(b.vel.x, b.vel.z).length())
			for ev: Dictionary in s.events:
				dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
		var at := course.progress_at(Vector2(b.pos.x, b.pos.z))
		t.check(not dunked and fastest > Rules.GOLF_FU_STREAMS_RACE - 0.5 and at > 88.0,
			"a ball set down in stream 1 at %.1f across races at %.1f m/s and is carried round the bend to s %.0f, never Dunked" % [across, fastest, at])
	t.done()


func _gate_wheels() -> Array:
	return GolfFuWaterWheels.wheels(GolfFuPath.course(HOLE)).filter(func(w: Dictionary) -> bool: return float(w["bat"]) > 0.0)


## Every wheel spans the fairway: no dry lane beside the mill wheel and the
## two at the board's mouth. On any line across, a ball meeting a paddle that
## is down is batted back (softly: never as far back as stream 1, whose race
## would send it round again for free); a ball that meets the gap rolls on.
func test_the_gate_wheels_span_the_fairway_and_only_timing_gets_through() -> void:
	var spec := GolfFuPath.course(HOLE)
	var gates := _gate_wheels()
	t.check(gates.size() == 3, "three gate wheels: the mill wheel and two at the board's mouth (%d)" % gates.size())
	for w: Dictionary in GolfFuWaterWheels.wheels(spec):
		var room := GolfFuPath.width_at(spec, float(w["s"]))
		t.check(float(w["gate"]) >= room * 2.0 - 0.05, "the wheel at s %.0f spans the fairway (%.1f m of %.1f)" % [float(w["s"]), float(w["gate"]), room * 2.0])
	for w: Dictionary in gates:
		var ws := float(w["s"])
		for across: float in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			# The ball (9 m/s from 2.7 m before) meets the paddle 0.3 s on:
			# start it so that is mid-way through a down window, or an up one.
			var down_at := fposmod(float(w["phase"]) + Rules.GOLF_FU_WHEEL_DOWN * 0.5 - 0.3, Rules.GOLF_FU_WHEEL_CYCLE)
			var up_at := fposmod(float(w["phase"]) + (Rules.GOLF_FU_WHEEL_CYCLE + Rules.GOLF_FU_WHEEL_DOWN) * 0.5 - 0.3,
				Rules.GOLF_FU_WHEEL_CYCLE)
			var r_down := _through(ws - 2.7, across, 9.0, down_at + Rules.GOLF_FU_WHEEL_CYCLE)
			var r_up := _through(ws - 2.7, across, 9.0, up_at + Rules.GOLF_FU_WHEEL_CYCLE)
			t.check(float(r_down[0]) < ws - 1.0 and float(r_down[0]) > 80.0 and bool(r_down[1]),
				"at s %.0f, %.0f across, a paddle down bats the ball back, never as far as stream 1 (to s %.1f)" % [ws, across, float(r_down[0])])
			t.check(float(r_up[2]) > ws + 1.0,
				"at s %.0f, %.0f across, through the gap the ball rolls on (past s %.1f)" % [ws, across, float(r_up[2])])
	t.done()


## A ball from (s, across) at `speed` m/s from `wait` s: [its path s after
## 3 s, whether a paddle slapped it, the furthest it got].
func _through(s_at: float, across: float, speed: float, wait: float) -> Array:
	var s := _ball_round(s_at, across, speed, wait)
	var course := s.hazard as GolfFu
	var b := course.ball_for(1)
	var slapped := false
	var top := 0.0
	for i in roundi(3.0 / Rules.DT):
		s.step({})
		top = maxf(top, course.progress_at(Vector2(b.pos.x, b.pos.z)))
		for ev: Dictionary in s.events:
			slapped = slapped or String(ev["t"]) == "golf_fu_water_wheels_slap"
	return [course.progress_at(Vector2(b.pos.x, b.pos.z)), slapped, top]


## Into the board takes timing: a hard ball (14 m/s) from just above the
## mill wheel, let go at each tenth of the wheels' cycle, reaches the pegs
## through all three gate wheels at some moments and is turned back at others.
func test_a_hard_ball_needs_timing_to_reach_the_board() -> void:
	var through := 0
	var back := 0
	var k := 0
	while k < 14:
		var s := _ball_round(99.0, 0.3, 14.0, 2.8 + k * 0.1)
		var course := s.hazard as GolfFu
		var pinged := false
		var slapped := false
		for i in roundi(3.0 / Rules.DT):
			s.step({})
			for ev: Dictionary in s.events:
				pinged = pinged or String(ev["t"]) == "golf_fu_pegs_ping"
				slapped = slapped or String(ev["t"]) == "golf_fu_water_wheels_slap"
		through += 1 if pinged and not slapped else 0
		back += 1 if slapped else 0
		k += 1
	t.check(through >= 4 and back >= 5,
		"let go at 14 moments of the cycle, a hard ball gets into the board %d times and is batted back %d times" % [through, back])
	t.done()


## A walker who waits for the gap crosses each gate wheel unstruck; one who
## walks in as the paddle comes down is struck.
func test_a_walker_times_the_gate_wheels() -> void:
	for w: Dictionary in _gate_wheels():
		var ws := float(w["s"])
		var struck := []
		for timed: bool in [true, false]:
			var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
			var course := s.hazard as GolfFu
			var spec := course.layout()
			var f: Fighter = s.fighters[1]
			var from := GolfFuPath.path_point(spec, ws - 1.8, 1.0)
			var dir: Vector2 = GolfFuPath.path_at(spec, ws)[1]
			# Step in as the paddle lifts (timed) or just before it comes down.
			var go := float(w["phase"]) + Rules.GOLF_FU_WHEEL_CYCLE * 2.0 + (Rules.GOLF_FU_WHEEL_DOWN if timed else -0.2)
			while s.fight_time < go:
				GolfFuTestKit.put(f, from)
				s.step({})
			var hit := false
			for i in roundi(1.2 / Rules.DT):
				s.step({1: t.frame(dir)})
				for ev: Dictionary in s.events:
					hit = hit or String(ev["t"]) == "golf_fu_water_wheels_strike"
			struck.append(hit)
		t.check(not bool(struck[0]) and bool(struck[1]),
			"at the wheel at s %.0f a timed walker gets through unstruck, a blind one is struck" % ws)
	t.done()


## The firework slot's rocket strip is the board's jackpot: a ball dropping
## out of the slot is fired on at 13 m/s or more and carried round the next
## bend; the strip by the green, which only shot balls past the cup, is gone.
func test_the_firework_slot_fires_a_ball_round_the_next_bend() -> void:
	var spec := GolfFuPath.course(HOLE)
	t.check((spec["rocket_zones"] as Array).size() == 1, "one rocket strip on the hole: the firework slot's")
	var s := _ball_round(143.8, -1.2, 3.0)
	var course := s.hazard as GolfFu
	var b := course.ball_for(1)
	var fired := false
	var fastest := 0.0
	for i in roundi(8.0 / Rules.DT):
		s.step({})
		fastest = maxf(fastest, Vector2(b.vel.x, b.vel.z).length())
		for ev: Dictionary in s.events:
			fired = fired or String(ev["t"]) == "golf_fu_rocket_strips_fire"
	var at := course.progress_at(Vector2(b.pos.x, b.pos.z))
	t.check(fired and fastest > 12.5 and at > 175.0,
		"out of the firework slot at 3 m/s it is fired on at %.1f m/s and rolls round the bend to s %.0f" % [fastest, at])
	t.done()


## Client prediction in the race (stream 1), in the mill wheel's gate and on
## the pachinko board.
func test_prediction_replay_matches_server() -> void:
	var spec := GolfFuPath.course(HOLE)
	var spots: Array = [GolfFuPath.path_point(spec, 30.0, -2.8), GolfFuPath.path_point(spec, 103.0, 1.0),
		GolfFuPath.path_point(spec, 130.0, 0.6)]
	GolfFuSolo.prediction(t, HOLE, spots, 0.0)
	t.done()
