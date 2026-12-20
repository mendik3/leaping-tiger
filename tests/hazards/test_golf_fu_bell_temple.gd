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


## The bell hangs at the courtyard's dead centre and blocks nothing: the
## straight line between the gates, and the path's arc, pass clear of it
## and its frame's posts for the heaviest fighter.
func test_the_bell_hangs_at_the_courtyard_centre() -> void:
	var spec := GolfFuPath.course(HOLE)
	var ring: Dictionary = (spec["court_rings"] as Array)[0]
	var c: Vector2 = ring["centre"]
	var b: Dictionary = GolfFuTempleBells.bells(spec)[0]
	t.check((b["at"] as Vector2).distance_to(c) < 0.001, "the bell is at the centre (%s, %s)" % [b["at"], c])
	var heavy := GolfFuStrike.stat("elephant", "radius")
	var g0 := c + Vector2.from_angle(float(ring["gates"][0])) * float(ring["radius"])
	var g1 := c + Vector2.from_angle(float(ring["gates"][1])) * float(ring["radius"])
	var clear := INF
	var solids: Array[Vector2] = [b["at"]]
	solids.append_array(GolfFuTempleBells.posts(b))
	for k in solids.size():
		var size := Rules.GOLF_FU_BELL_SOLID if k == 0 else Rules.GOLF_FU_BELL_POST
		var near := Geometry2D.get_closest_point_to_segment(solids[k], g0, g1)
		clear = minf(clear, near.distance_to(solids[k]) - size - heavy)
		for s in range(int(ring["s_in"]), int(ring["s_out"]) + 1):
			clear = minf(clear, GolfFuPath.path_point(spec, s, 0.0).distance_to(solids[k]) - size - heavy)
	t.check(clear > 0.2, "an elephant walking gate to gate passes the bell and its posts with %.2f m to spare" % clear)
	t.done()


## Bamboo spikes guard the carry stair's steps (not the chute), out of step.
func test_spikes_on_the_stair() -> void:
	var spec := GolfFuPath.course(HOLE)
	var rows := GolfFuBambooSpikes.rows(spec)
	t.check(rows.size() >= 3, "%d rows of spikes on the stair" % rows.size())
	var phases := {}
	for r: Dictionary in rows:
		var s := float(r["s"])
		t.check(s > 85.5 and s < 108.0 and GolfFuCarry.zone_at(spec, r["mid"]) >= 0, "a row at s %.0f is on the stair in the carry zone" % s)
		t.check(not GolfFuBambooSpikes.over(r, GolfFuPath.path_point(spec, s, 3.35), 0.0), "and leaves the chute clear")
		phases[float(r["phase"])] = true
	t.check(phases.size() == rows.size(), "every row on its own beat")
	t.done()


func test_bot_gate() -> void:
	GolfFuHoleChecks.gate(t, HOLE, STROKES)
	t.done()


## A real Swing (GolfFuTestKit.swing) from `below` m under the chute's foot
## (s 85.5), on the line `across`, `turn_deg` off the chute's own line.
func _chute_swing(animal: String, charge: float, below: float, across: float, turn_deg := 0.0, chase := false) -> Dictionary:
	var spec := GolfFuPath.course(HOLE)
	var up: Vector2 = GolfFuPath.path_at(spec, 95.0)[1]
	var at := GolfFuPath.path_point(spec, 85.5, across) - up * below
	return GolfFuTestKit.swing(HOLE, animal, at, up.rotated(deg_to_rad(turn_deg)), charge, 14.0 if chase else 12.0, chase)


## The monks' chute is a risk, never a free skip of the carry stair, the same
## for a light, a medium and a heavy (real Swings, from 1 and 4 m below the
## foot): a full Swing on its true line climbs it; a full one 2 degrees off
## the line, or a Swing at 0.8 charge (a heavy's is as fast as a light's
## full one), rolls all the way back down past the stair's foot.
func test_the_chute_takes_only_a_full_swing_on_the_line() -> void:
	for animal: String in ["mouse", "tiger", "elephant"]:
		for below: float in [1.0, 4.0]:
			var made := _chute_swing(animal, 1.0, below, 3.25)
			t.check((made["end"] as Vector2).x > 108.0, "the %s's full Swing (%.1f m/s) from %.0f m below, on the line, climbs the chute (rests at s %.1f)" % [
				animal, made["v0"], below, (made["end"] as Vector2).x])
			for miss: Array in [[1.0, 2.0], [1.0, -2.0], [0.8, 0.0]]:
				var r := _chute_swing(animal, miss[0], below, 3.25, miss[1])
				t.check(float(r["top"]) < 108.0 and (r["end"] as Vector2).x < 85.5,
					"the %s's Swing at %.1f charge, %+.0f degrees off, from %.0f m below, gets to s %.1f and rolls back past the foot (s %.1f)" % [
						animal, miss[0], miss[1], below, r["top"], (r["end"] as Vector2).x])
	t.done()


## Balls only: after a miss a fighter that sprints after its ball and Swings
## it on whenever it can is held at the chute's foot, so the ball never gets
## up that way; and one knocked onto the chute slides back down off it.
func test_fighters_cannot_climb_the_chute_after_their_ball() -> void:
	for animal: String in ["mouse", "tiger", "elephant"]:
		var r := _chute_swing(animal, 1.0, 2.0, 3.25, 2.0, true)
		t.check(float(r["top"]) < 108.0 and float(r["f_top"]) < 85.5 + Rules.GOLF_FU_STAIRS_CHUTE_MOUTH,
			"a %s chasing its missed ball never gets onto the chute (to s %.1f) nor the ball up (to s %.1f, %d Swings)" % [
				animal, r["f_top"], r["top"], r["swings"]])
		var s := GolfFuTestKit.round_on(HOLE, [animal])
		var spec := (s.hazard as GolfFu).layout()
		var f: Fighter = s.fighters[1]
		GolfFuTestKit.put(f, GolfFuPath.path_point(spec, 98.0, 3.35))
		f.pos.y = 0.0
		var up: Vector2 = GolfFuPath.path_at(spec, 95.0)[1]
		for i in ceili(3.0 / Rules.DT):
			var fr := InputFrame.new()
			fr.move = up
			fr.sprint = true
			s.step({1: InputFrame.unpack(fr.pack())})
		var fs := GolfFuPath.path_coords(spec, Vector2(f.pos.x, f.pos.z)).x
		t.check(fs < 98.0, "a %s on the chute running up it slides back down (from s 98 to s %.1f)" % [animal, fs])
	t.done()


func test_bots_from_the_stair_chute_and_courtyard() -> void:
	var limit := GolfFuHoleChecks.budget(HOLE, STROKES)
	GolfFuHoleChecks.from_spot(t, HOLE, "panda", 96.0, -2.0, limit)  # half way up the stair
	GolfFuHoleChecks.from_spot(t, HOLE, "mouse", 93.0, 3.4, limit)  # in the chute
	GolfFuHoleChecks.from_spot(t, HOLE, "tiger", 124.0, -9.0, limit, 3)  # in the courtyard, beside the bell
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
