extends RefCounted
## The carry stair's step edges and the monks' chute (gimmicks/stairs.gd) on
## test_stairs: a straight climb of 3.2 m from s 30.5 to 51, steps on the left,
## the chute on the right of a divider, a carry zone over both.

var t: RuleTests

const HOLE := "test_stairs"


## A ball at path spot (s0, a0) rolled at `speed` along the path for `secs`:
## [where it ends (s, across), the furthest s it reached, stairs_stop events].
func _roll(s0: float, a0: float, speed: float, secs := 8.0) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 2.0, 0.0))
	var b := course.ball_for(1)
	var p := GolfFuPath.path_point(spec, s0, a0)
	var way: Vector2 = GolfFuPath.path_at(spec, s0)[1]
	b.pos = Vector3(p.x, 0, p.y)
	b.vel = Vector3(way.x, 0, way.y) * speed
	course.strokes[1] = 1
	var top := -INF
	var stops := 0
	for i in ceili(secs / Rules.DT):
		s.step({1: InputFrame.new()})
		top = maxf(top, GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z)).x)
		for ev: Dictionary in s.events:
			stops += 1 if String(ev["t"]) == "golf_fu_stairs_stop" else 0
	return [GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z)), top, stops]


func test_a_putt_up_the_steps_stops_at_the_first_edge() -> void:
	for speed: float in [6.0, 10.0, 14.6]:
		var r := _roll(27.0, -1.0, speed)
		var end: Vector2 = r[0]
		t.check(float(r[1]) < 31.5 and int(r[2]) >= 1,
			"a %.1f m/s putt up the steps stops at the first step edge (reached s %.1f, %d clacks)" % [speed, r[1], r[2]])
		t.check(GolfFuCarry.zone_at(GolfFuPath.course(HOLE), GolfFuPath.path_point(GolfFuPath.course(HOLE), end.x, end.y)) >= 0,
			"and rests in the carry zone, to be carried up (s %.1f)" % end.x)
	t.done()


func test_the_chute_takes_a_full_swing_and_rolls_a_soft_one_back() -> void:
	var spec := GolfFuPath.course(HOLE)
	var way: Vector2 = GolfFuPath.path_at(spec, 27.0)[1]
	var hard := GolfFuTestKit.swing(HOLE, "tiger", GolfFuPath.path_point(spec, 28.0, 3.25), way, 1.0)
	t.check((hard["end"] as Vector2).x > 51.0, "a medium's full Swing climbs the chute to the top (s %.1f)" % (hard["end"] as Vector2).x)
	var soft := GolfFuTestKit.swing(HOLE, "tiger", GolfFuPath.path_point(spec, 28.0, 3.25), way, 0.75)
	t.check(float(soft["top"]) > 33.0 and (soft["end"] as Vector2).x < 30.5,
		"a medium's 0.75 Swing climbs part way and rolls back past the foot (reached s %.1f, ends s %.1f)" % [soft["top"], (soft["end"] as Vector2).x])
	t.done()


func test_a_ball_loose_on_the_stair_tumbles_down_to_the_carry_zone() -> void:
	var r := _roll(41.0, -1.0, 0.0)
	var end: Vector2 = r[0]
	t.check(end.x < 38.0 and end.x >= 24.0, "a ball let go half way up tumbles down and rests at the foot, in the carry zone (s %.1f)" % end.x)
	t.done()


func test_the_view_draws_steps_and_the_chute() -> void:
	var view := (load("res://scripts/client/arena_views/golf_fu/stairs.gd") as GDScript).new() as GolfFuGimmickView
	view.key = "stairs"
	view.spec = GolfFuPath.course(HOLE)
	view.build()
	t.check(view.get_child_count() > 20, "the stairs' view builds its step nosings and chute (%d parts)" % view.get_child_count())
	view.free()
	t.done()


func test_lone_bots_carry_up_the_stair_and_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, 150.0)
	t.done()
