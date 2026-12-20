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


func test_bots_from_the_stair_chute_and_courtyard() -> void:
	var limit := GolfFuHoleChecks.budget(HOLE, STROKES)
	GolfFuHoleChecks.from_spot(t, HOLE, "panda", 96.0, -2.0, limit)  # half way up the stair
	GolfFuHoleChecks.from_spot(t, HOLE, "mouse", 93.0, 3.4, limit)  # in the chute
	GolfFuHoleChecks.from_spot(t, HOLE, "tiger", 124.0, -8.0, limit, 3)  # in the courtyard, beside the bell
	GolfFuHoleChecks.from_spot(t, HOLE, "duck", 134.0, 2.5, limit, 5)  # inside the ring by the exit gate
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
