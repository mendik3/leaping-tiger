extends RefCounted
## Bell Temple (docs/golf-fu-course.md, hole 5): its shape, the stair and
## chute as placed, the bot gate, four bots and a rollback check with a
## carried ball.

var t: RuleTests

const HOLE := "bell_temple"
const STROKES := 10


func test_shape() -> void:
	GolfFuHoleChecks.shape(t, HOLE, 184.0)
	var spec := GolfFuPath.course(HOLE)
	var foot := GolfFuPath.path_height(spec, 85.0).x
	var top := GolfFuPath.path_height(spec, 108.0).x
	t.check(top - foot > 3.0, "the stair climbs %.1f m from s 85 to 108, on the straight past the bend" % (top - foot))
	var rings: Array = spec.get("court_rings", [])
	t.check(rings.size() == 1 and is_equal_approx(float(rings[0]["radius"]), 11.0), "the turning courtyard is 11 m across its radius")
	var cup_s := GolfFuPath.path_coords(spec, spec["cup"]).x
	t.check(cup_s - 108.0 >= 40.0, "the carry zone ends %.0f m of path before the cup (40 or more)" % (cup_s - 108.0))
	t.done()


func test_bot_gate() -> void:
	GolfFuHoleChecks.gate(t, HOLE, STROKES)
	t.done()


## A ball struck on the ground at path spot (s0, a0), `turn` degrees off the
## path's line, at a real Swing's launch speed (GolfFuStrike.shot_speed):
## [the furthest s it reached, where it ends (s, across)].
func _chute_shot(animal: String, charge: float, turn_deg: float, s0 := 81.0, a0 := 3.35) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 40.0, 0.0))
	var b := course.ball_for(1)
	var p := GolfFuPath.path_point(spec, s0, a0)
	var way: Vector2 = (GolfFuPath.path_at(spec, s0)[1] as Vector2).rotated(deg_to_rad(turn_deg))
	b.pos = Vector3(p.x, 0.0, p.y)
	b.vel = Vector3(way.x, 0.0, way.y) * GolfFuStrike.shot_speed(animal, charge)
	course.strokes[1] = 1
	var top := -INF
	for i in ceili(10.0 / Rules.DT):
		s.step({1: InputFrame.new()})
		top = maxf(top, GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z)).x)
	return [top, GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z))]


## The monks' chute is a risk, never a free skip of the carry stair: only a
## full Swing on its true line (from 4.5 m below its foot, s 85.5) climbs it,
## for a light, a medium and a heavy alike. A Swing at three quarters' charge,
## or a full one 2 degrees off the line (scrubbing the chute's lip), rolls all
## the way back down past the stair's foot.
func test_the_chute_takes_only_a_full_swing_on_the_line() -> void:
	for animal: String in ["mouse", "tiger", "elephant"]:
		var full := _chute_shot(animal, 1.0, 0.0)
		t.check(float(full[0]) > 108.0 and (full[1] as Vector2).x > 108.0,
			"the %s's full Swing (%.1f m/s) up the chute's middle climbs it (rests at s %.1f)" % [
				animal, GolfFuStrike.shot_speed(animal, 1.0), (full[1] as Vector2).x])
		var soft := _chute_shot(animal, 0.75, 0.0)
		t.check(float(soft[0]) < 108.0 and (soft[1] as Vector2).x < 85.5,
			"the %s's Swing at 0.75 charge (%.1f m/s) gets to s %.1f and rolls back below the foot (s %.1f)" % [
				animal, GolfFuStrike.shot_speed(animal, 0.75), soft[0], (soft[1] as Vector2).x])
		var wide := _chute_shot(animal, 1.0, -2.0)
		t.check(float(wide[0]) < 108.0 and (wide[1] as Vector2).x < 85.5,
			"the %s's full Swing 2 degrees off the line scrubs the lip, gets to s %.1f and rolls back (s %.1f)" % [
				animal, wide[0], (wide[1] as Vector2).x])
	t.done()


func test_bots_from_the_stair_chute_and_courtyard() -> void:
	var limit := GolfFuHoleChecks.budget(HOLE, STROKES)
	GolfFuHoleChecks.from_spot(t, HOLE, "panda", 96.0, -2.0, limit)  # half way up the stair
	GolfFuHoleChecks.from_spot(t, HOLE, "mouse", 93.0, 3.4, limit)  # in the chute
	GolfFuHoleChecks.from_spot(t, HOLE, "tiger", 124.0, -8.0, limit, 3)  # in the courtyard, beside the bell
	GolfFuHoleChecks.from_spot(t, HOLE, "duck", 132.0, 0.0, limit, 5)  # inside the ring by the exit gate (a ball resting against the wall just beside a gate can still stall a bot: docs/handoff.md)
	t.done()


func test_four_bots_finish() -> void:
	GolfFuHoleChecks.four_bots(t, HOLE, 300.0)
	t.done()


## Rollback: a ball is put at the foot of the stair for its bot, which picks
## it up and carries it, so the carry replays exactly.
func test_rollback_with_a_carried_ball() -> void:
	var spot := GolfFuPath.path_point(GolfFuPath.course(HOLE), 87.0, -1.0)
	var counts := GolfFuTestKit.rollback(t, HOLE, 1500, func(m: MatchSim, tick: int) -> void:
		if tick == 300:
			var course := m.sim.hazard as GolfFu
			var id: int = m.ids()[0]
			var b := course.ball_for(id)
			b.pos = Vector3(spot.x, 0, spot.y)
			b.vel = Vector3.ZERO
			GolfFuTestKit.put(m.sim.fighters[id], spot + Vector2(0.0, 2.5)))
	var ev: Dictionary = counts["events"]
	t.check(int(ev.get("golf_fu_carry_pickup", 0)) >= 1, "the rollback run saw a ball carried (%d pickups)" % int(ev.get("golf_fu_carry_pickup", 0)))
	t.done()


## Rollback: a fighter is knocked into the courtyard's bell (square to its
## frame, clear of the posts) with a rival's ball resting by it, so the boom
## and the shake replay exactly.
func test_rollback_with_a_bell_boom() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick != 300:
			return
		var course := m.sim.hazard as GolfFu
		var bell: Dictionary = GolfFuTempleBells.bells(course.layout())[0]
		var c: Vector2 = bell["at"]
		var along: Vector2 = (bell["along"] as Vector2).normalized()
		var square := Vector2(-along.y, along.x)
		if not course.on_floor(c + square * 4.0, 0.0, 1.0):
			square = -square  # the rival's ball rests on the courtyard's floor
		var ids: Array = m.sim.fighters.keys()
		ids.sort()
		var f: Fighter = m.sim.fighters[ids[0]]
		if f.is_in():
			GolfFuTestKit.put(f, c - square * (Rules.GOLF_FU_BELL_SOLID + 1.6))
			f.state = Fighter.State.NORMAL
			f.launch(Vector3(square.x * 11.0, 1.0, square.y * 11.0))
		if not course.is_lost(ids[1]):
			var near := c + square * 4.0
			var ball := course.ball_for(ids[1])
			ball.pos = Vector3(near.x, 0.0, near.y)
			ball.vel = Vector3.ZERO
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_temple_bells_boom", 0)) >= 1, "the rollback run saw the bell ring (%d)" % int(ev.get("golf_fu_temple_bells_boom", 0)))
	t.check(int(ev.get("golf_fu_temple_bells_jolt", 0)) >= 1, "and shake a ball (%d)" % int(ev.get("golf_fu_temple_bells_jolt", 0)))
	t.done()


## A bot with its ball inside the courtyard by the exit times its putt from
## its own animal and the shot's charge (GolfFuCourts.bot_arrival): every
## archetype gets its ball out through the door without striking the wall.
## (From further than GOLF_FU_COURT_BOT_NEAR it rolls up to the gate first.)
func test_bots_putt_out_through_the_exit_door() -> void:
	for case: Array in [["mouse", 132.0], ["rabbit", 132.0], ["tiger", 132.0], ["panda", 132.0], ["elephant", 132.0],
			["rhino", 132.0], ["kangaroo", 132.0]]:
		var animal: String = case[0]
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": animal}], HOLE)
		s.phase = RoundSim.Phase.FIGHT
		var course := s.hazard as GolfFu
		var spec := course.layout()
		var ring: Dictionary = spec["court_rings"][0]
		var c: Vector2 = ring["centre"]
		var spot := GolfFuPath.path_point(spec, float(case[1]), -2.0)
		var b := course.ball_for(1)
		b.pos = Vector3(spot.x, 0, spot.y)
		b.vel = Vector3.ZERO
		GolfFuTestKit.put(s.fighters[1], spot + (c - spot).normalized() * 2.0)
		var brain := BotBrain.new(1)
		var walls := 0
		var out_at := INF
		for i in ceili(30.0 / Rules.DT):
			s.step({1: InputFrame.unpack(brain.think_in_sim(s, 1).pack())})
			for ev: Dictionary in s.events:
				walls += 1 if String(ev["t"]) == "golf_fu_courts_bump" and float(ev["speed"]) > 0.5 else 0
			if GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z)).x > 142.0:
				out_at = s.fight_time
				break
		t.check(out_at < 25.0 and walls == 0, "a lone %s bot putts out of the courtyard from s %.0f (at %.1f s, %d wall hits)" % [
			animal, float(case[1]), out_at, walls])
	t.done()
