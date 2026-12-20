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
## above it (a light's, a medium's, a heavy's, on three lines) all meet them.
func test_every_swing_down_the_board_meets_the_pegs() -> void:
	var spec := GolfFuPath.course(HOLE)
	for animal: String in ["mouse", "tiger", "elephant"]:
		for across: float in [-2.5, 0.4, 2.5]:
			var r := GolfFuTestKit.swing(HOLE, animal, GolfFuPath.path_point(spec, 118.0, across), GolfFuPath.path_at(spec, 118.0)[1], 1.0, 6.0)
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
	var spot := GolfFuPath.path_point(GolfFuPath.course(HOLE), 119.0, 0.5)
	var counts := GolfFuTestKit.rollback(t, HOLE, 1500, func(m: MatchSim, tick: int) -> void:
		if tick == 300:
			var course := m.sim.hazard as GolfFu
			var id: int = m.ids()[0]
			var b := course.ball_for(id)
			b.pos = Vector3(spot.x, 0, spot.y)
			b.vel = Vector3.ZERO
			GolfFuTestKit.put(m.sim.fighters[id], spot - Vector2(0.0, 0.0) + (GolfFuPath.path_at(GolfFuPath.course(HOLE), 119.0)[1] as Vector2) * -1.6))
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
