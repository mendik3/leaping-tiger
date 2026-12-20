extends RefCounted
## The Turning courtyard (GolfFuCourts, docs/golf-fu-engine.md): its own
## tests, on its own test hole test_courts. Its rollback check and view build
## also run without being listed.

var t: RuleTests

const HOLE := "test_courts"


func _ring() -> Dictionary:
	return GolfFu.course(HOLE)["court_rings"][0]


## The first time from `from` gate g has a door lined up (its middle on the gate).
func _lined(g: int, from: float, want: bool) -> float:
	var at := from
	while (GolfFuCourts.door_at_gate(_ring(), g, at) >= 0) != want:
		at += Rules.DT
	return at


func test_the_courtyard_is_floor_with_doors_apart() -> void:
	var spec := GolfFu.course(HOLE)
	var course := Hazard.make(HOLE) as GolfFu
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var off_band := centre + Vector2(0, 9.0)
	t.check(GolfFuPath.edge_room(spec, off_band) < 0.0 and course.on_floor(off_band, 0.0), "the disc is floor off the path")
	t.check(absf(course.progress_at(off_band) - float(GolfFuPath.path_nearest(spec, off_band)[1])) < 0.01,
		"its progress is the path's")
	var gates: Array = ring["gates"]
	var apart := rad_to_deg(absf(angle_difference(float(gates[0]), float(gates[1]))))
	t.check(apart > 140.0 and apart < 170.0, "the gates are about 156 degrees apart (%.0f)" % apart)
	# Gold door at the entry: the plain one reaches the exit GOLF_FU_COURT_CROSS s later.
	var t0 := _lined(0, 0.0, true)
	t.check(GolfFuCourts.door_at_gate(ring, 0, t0) == 0, "the gold door lines up with the entry first")
	var t1 := _lined(1, t0, true)
	t.check(GolfFuCourts.door_at_gate(ring, 1, t1) == 1 and absf(t1 - t0 - Rules.GOLF_FU_COURT_CROSS) < 0.6,
		"the plain door meets the exit about %.1f s later (%.1f)" % [Rules.GOLF_FU_COURT_CROSS, t1 - t0])
	t.done()


func test_the_wall_holds_fighters_except_at_a_lined_up_door() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var r := float(ring["radius"])
	var gate := Vector2.from_angle(float(ring["gates"][0]))
	course.clock = _lined(0, 0.0, false)
	var held := course.resolve_solid(Vector3(centre.x + gate.x * (r + 1.0), 0, centre.y + gate.y * (r + 1.0)), 0.5)
	t.check(Vector2(held.x, held.z).distance_to(centre) > r + 1.0, "at a shut gate a walker is held outside")
	var inside := course.resolve_solid(Vector3(centre.x + gate.x * (r - 0.3), 2.0, centre.y + gate.y * (r - 0.3)), 0.5)
	t.check(Vector2(inside.x, inside.z).distance_to(centre) <= r - 0.5 + 0.001, "and one knocked high from inside stays in")
	var side := Vector2.from_angle(float(ring["gates"][0]) + 1.5)
	var wall := course.resolve_solid(Vector3(centre.x + side.x * (r - 0.2), 0, centre.y + side.y * (r - 0.2)), 0.5)
	t.check(Vector2(wall.x, wall.z).distance_to(centre) <= r - 0.5 + 0.001, "away from the gates the wall always holds")
	course.clock = _lined(0, 0.0, true) + 0.1
	var open := course.resolve_solid(Vector3(centre.x + gate.x * (r + 0.3), 0, centre.y + gate.y * (r + 0.3)), 0.5)
	t.check(Vector2(open.x, open.z).distance_to(centre) < r + 0.5, "with a door lined up it lets the walker through")
	t.done()


## A Smash inside the courtyard, in any direction, flies over the ring and
## rings out (it was once flung on and caught by the ring for good).
func test_a_smash_in_the_courtyard_always_rings_out() -> void:
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var r := float(ring["radius"])
	var ok := true
	var worst := ""
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		var s := GolfFuTestKit.round_on(HOLE, ["elephant", "tiger"])
		var f: Fighter = s.fighters[2]
		var at := centre + dir * (r - 2.0)
		f.pos = Vector3(at.x, (s.hazard as GolfFu).ground_height(Vector3(at.x, 0, at.y)), at.y)
		f.vel = Vector3.ZERO
		for i in 5:
			s.step({})
		f.balance = 0.0
		f.apply_hit(dir, 0.3, Rules.GOLF_FU_KNOCK_MULT)
		var out_at := -1.0
		var furthest := 0.0
		var back := Vector2.INF
		for i in ceili(10.0 / Rules.DT):
			s.step({})
			var g: Fighter = s.fighters[2]
			if out_at < 0.0:
				furthest = maxf(furthest, centre.distance_to(Vector2(g.pos.x, g.pos.z)))
			if out_at < 0.0 and s.ringout_times.has(2):
				out_at = i * Rules.DT
			elif out_at >= 0.0 and g.is_in():
				back = Vector2(g.pos.x, g.pos.z)
				break
		var course := s.hazard as GolfFu
		var on := course.progress_at(back) - course.progress_at(at) if back != Vector2.INF else INF
		if out_at < 0.0 or out_at > 2.0 or furthest < r + 1.0 or on > 1.0:
			ok = false
			worst = "Smashed toward %s: rung out at %.2f s, %.1f m out, back %.1f m further along than where it was Smashed" % [dir, out_at, furthest, on]
	t.check(ok, "Smashed inside the courtyard, any way, it flies over the ring, rings out within 2 s and comes back no further along than where it was Smashed (%s)" % worst)
	t.done()


func _putt(at_time: float) -> bool:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var gate := Vector2.from_angle(float(ring["gates"][0]))
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	while s.fight_time < at_time - 0.2:
		s.step({})
	var ball := course.ball_for(1)
	var from := centre + gate * (float(ring["radius"]) + 2.0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(-gate.x, 0, -gate.y) * 6.0
	for i in roundi(1.5 / Rules.DT):
		s.step({})
	return Vector2(ball.pos.x, ball.pos.z).distance_to(centre) < float(ring["radius"])


func test_a_ball_passes_only_a_lined_up_door() -> void:
	var opens := _lined(0, _lined(0, 0.0, false), true)
	var ends := _lined(0, opens, false)
	t.check(_putt((opens + ends) * 0.5), "a putt through the entry with a door lined up gets in")
	t.check(not _putt(ends + 3.0), "one with no door there bounces off the wall")
	t.done()


func test_rollback_in_the_courtyard() -> void:
	var centre: Vector2 = _ring()["centre"]
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick == 600:
			GolfFuTestKit.put(GolfFuSolo.standing(m.sim), centre)
	GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.done()


func test_bots_wait_for_a_door() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var gate := Vector2.from_angle(float(ring["gates"][0]))
	var ball := centre + gate * (float(ring["radius"]) + 3.0)
	course.clock = _lined(0, 0.0, false) + 2.0
	t.check(bool(course.bot_shot(1, ball, -gate, 0.5).get("wait", false)), "a bot holds its putt at a shut gate")
	var out := centre + gate * (float(ring["radius"]) + 5.0)
	var to := course.bot_goal(1, out, centre)
	t.check(to.distance_to(centre) > float(ring["radius"]), "and waits outside the gate to walk in")
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()


## Smashed hard at the shut ring from inside, the fighter does not stay in:
## it flies over the wall and is rung out (a Smash always rings out).
func test_a_smash_into_the_shut_ring_rings_out() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant", "tiger"])
	var ring := _ring()
	var centre: Vector2 = ring["centre"]
	var way := Vector2.from_angle(float(ring["gates"][0]) + 1.5)
	var f: Fighter = s.fighters[2]
	GolfFuTestKit.put(f, centre + way * 8.0)
	GolfFuTestKit.put(s.fighters[1], (s.hazard as GolfFu).layout()["tee"])
	for i in 10:
		s.step({})
	f.balance = 0.0
	f.apply_hit(way, 1.0, 3.0 * Rules.GOLF_FU_KNOCK_MULT, 1.0, 1.0)
	var outs := 0
	for i in roundi(3.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "ringout":
				outs += 1
	t.check(outs == 1, "a Smash into the shut ring flies over it and rings out (%d Ring-outs)" % outs)
	t.done()
