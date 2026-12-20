extends RefCounted
## The tide, dragon boats and floating lanterns (GolfFuTide,
## docs/golf-fu-engine.md): its own tests, on its own test hole test_tide.
## Its rollback check and view build also run without being listed.

var t: RuleTests

const HOLE := "test_tide"
const FLOODED := 13.0  ## s into the cycle: well flooded
const DRAINED := 3.0


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFuPath.path_point(_spec(), s, across)


func _round_at(time: float) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	s.fight_time = time
	(s.hazard as GolfFu).clock = time
	return s


func test_the_tide_floods_and_drains_on_the_clock() -> void:
	var spec := _spec()
	t.check(GolfFuTide.level(spec, 4.0) == 0.0 and not GolfFuTide.flooded(spec, 4.0), "drained for the first 8 s")
	t.check(absf(GolfFuTide.level(spec, 9.0) - 0.5) < 0.01 and GolfFuTide.flooded(spec, 9.1), "half way up at 9 s, flooded from there")
	t.check(GolfFuTide.level(spec, 14.0) == 1.0 and GolfFuTide.flooded(spec, 18.5), "flooded to 18 s")
	t.check(not GolfFuTide.flooded(spec, 19.2) and GolfFuTide.level(spec, 20.5) == 0.0, "drained again by 20 s")
	t.done()


func test_flooded_shallows_drift_balls_and_slow_fighters() -> void:
	var s := _round_at(FLOODED - 3.0)
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var spot := _at(45.0, 3.0)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	for i in roundi(3.0 / Rules.DT):
		s.step({})
	var v := Vector2(ball.vel.x, ball.vel.z)
	t.check(absf(v.length() - Rules.GOLF_FU_TIDE_FLOW) < 0.1 and v.x > 0.0,
		"a ball in the flood drifts downstream at %.0f m/s (%.2f)" % [Rules.GOLF_FU_TIDE_FLOW, v.length()])
	var wade := Vector3(_at(50.0, -3.0).x, 0, _at(50.0, -3.0).y)
	t.check(is_equal_approx(course.move_mult(wade), Rules.GOLF_FU_WADE) and not course.sprint_ok(1, wade),
		"fighters wade at %.1fx with no sprint" % Rules.GOLF_FU_WADE)
	var dry := Vector3(_at(20.0).x, 0, _at(20.0).y)
	t.check(course.move_mult(dry) == 1.0 and course.sprint_ok(1, dry), "outside the shallows they walk as usual")
	t.check(course.on_floor(Vector2(wade.x, wade.z), 0.0), "the shallows are floor: nobody is rung out wading")
	# Drained: a muddy bed, sand drag for balls; fighters walk as usual.
	var d := _round_at(DRAINED)
	var dc := d.hazard as GolfFu
	t.check(dc.ball_drag(_at(50.0)) == Rules.GOLF_FU_SAND_DRAG and dc.move_mult(wade) == 1.0,
		"drained: sand drag for balls, a normal walk")
	t.done()


func test_a_boat_carries_a_ball_to_the_dock() -> void:
	var s := _round_at(FLOODED - 3.0)
	var course := s.hazard as GolfFu
	var spec := _spec()
	# In the flood, a ball rolling gently onto boat 0's stern from behind.
	var ball := course.ball_for(1)
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var b := GolfFuTide.boat(spec, 0, s.fight_time + Rules.DT)
	var way: Vector2 = b[2]
	var stern: Vector2 = (b[1] as Vector2) - way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 0.4)
	ball.pos = Vector3(stern.x, 0, stern.y)
	ball.vel = Vector3(way.x, 0, way.y) * 5.0
	var boarded := false
	var ashore := false
	for i in roundi(16.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			boarded = boarded or String(ev["t"]) == "golf_fu_tide_board"
			ashore = ashore or String(ev["t"]) == "golf_fu_tide_ashore"
		if ashore:
			break
	var pc := GolfFuPath.path_coords(spec, Vector2(ball.pos.x, ball.pos.z))
	t.check(boarded and ashore and pc.x >= 90.0, "a ball on a boat rides it to the dock and is tipped ashore (s %.1f)" % pc.x)
	t.check(not (course.family("tide") as GolfFuTide).rides.has(1), "and rides it no longer")
	t.done()


func test_a_fast_ball_bounces_off_a_hull() -> void:
	var s := _round_at(4.0)
	var course := s.hazard as GolfFu
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var b := GolfFuTide.boat(spec, 0, 4.0 + Rules.DT)
	var deck: Vector2 = b[1]
	var ball := course.ball_for(1)
	var from := deck + Vector2(0, 3.0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(1.0, 0, -12.0)
	var hull := false
	for i in roundi(0.5 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			hull = hull or String(ev["t"]) == "golf_fu_tide_hull"
	t.check(hull and not (course.family("tide") as GolfFuTide).rides.has(1), "a fast ball bounces off a hull and does not board")
	t.done()


func test_a_boat_takes_a_ball_only_over_its_stern_in_the_flood() -> void:
	var spec := _spec()
	for when: float in [DRAINED, FLOODED]:
		# A ball at rest in the lane, the boat coming: shouldered aside, never taken.
		var s := _round_at(when)
		var course := s.hazard as GolfFu
		GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
		var b := GolfFuTide.boat(spec, 0, when)
		var way: Vector2 = b[2]
		var ahead: Vector2 = (b[1] as Vector2) + way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 + 2.0)
		var ball := course.ball_for(1)
		ball.pos = Vector3(ahead.x, 0, ahead.y)
		ball.vel = Vector3.ZERO
		var boarded := false
		for i in roundi(4.0 / Rules.DT):
			s.step({})
			for ev: Dictionary in s.events:
				boarded = boarded or String(ev["t"]) == "golf_fu_tide_board"
		t.check(not boarded, "%s: a ball lying in a boat's way is not scooped up" % ("drained" if when == DRAINED else "flooded"))
	# Drained, even a slow ball onto the stern stays ashore (mud, no water at the boat).
	var d := _round_at(DRAINED)
	var dc := d.hazard as GolfFu
	GolfFuTestKit.put(d.fighters[1], dc.layout()["tee"])
	var db := GolfFuTide.boat(spec, 0, DRAINED + Rules.DT)
	var stern: Vector2 = (db[1] as Vector2) - (db[2] as Vector2) * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 0.4)
	var dball := dc.ball_for(1)
	dball.pos = Vector3(stern.x, 0, stern.y)
	dball.vel = Vector3((db[2] as Vector2).x, 0, (db[2] as Vector2).y) * 5.0
	d.step({})
	t.check(not (dc.family("tide") as GolfFuTide).rides.has(1), "drained, a boat takes no ball")
	t.done()


func test_a_ball_tipped_ashore_lands_on_its_own_side() -> void:
	var s := _round_at(FLOODED - 13.0)
	var course := s.hazard as GolfFu
	var tide := course.family("tide") as GolfFuTide
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var b := GolfFuTide.boat(spec, 0, s.fight_time)
	var heading: Vector2 = b[2]
	# Ride 0.5 m to the boat's right (the path's + across).
	tide.rides[1] = [0, 0.0, -0.5]
	for i in roundi(20.0 / Rules.DT):
		s.step({})
		if not tide.rides.has(1):
			break
	var ball := course.ball_for(1)
	var pc := GolfFuPath.path_coords(spec, Vector2(ball.pos.x, ball.pos.z))
	t.check(absf(pc.y - 0.5) < 0.1 and heading.x > 0.0, "a ball riding 0.5 m right of the middle lands 0.5 m right (%.2f)" % pc.y)
	t.done()


func test_a_fighter_on_a_deck_rides_along() -> void:
	var s := _round_at(2.0)
	var course := s.hazard as GolfFu
	var deck: Vector2 = GolfFuTide.boat(_spec(), 0, 2.0)[1]
	var drift := course.drift(Vector3(deck.x, 0, deck.y))
	t.check(absf(drift.length() - Rules.GOLF_FU_BOAT_SPEED) < 0.01, "a fighter on a deck drifts with it at %.0f m/s" % Rules.GOLF_FU_BOAT_SPEED)
	t.done()


func test_floating_lanterns_are_soft_bumpers_in_the_flood() -> void:
	var spec := _spec()
	t.check(GolfFuTide.lantern(spec, 0, DRAINED) == Vector2.INF, "no lanterns while drained")
	var s := _round_at(FLOODED)
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var l := GolfFuTide.lantern(spec, 0, FLOODED + Rules.DT * 6)
	var ball := course.ball_for(1)
	var from := l + Vector2(0, 3.0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(Rules.GOLF_FU_TIDE_FLOW, 0, -6.0)
	var bumped := false
	for i in roundi(0.8 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			bumped = bumped or String(ev["t"]) == "golf_fu_tide_lantern"
	t.check(bumped and ball.vel.z > -0.5, "a ball rolling into a lantern bounces softly off it")
	t.done()


func test_rollback_with_a_boat_ride() -> void:
	# In the flood, before the kit's save tick (700), while it rides no boat:
	# onto a boat's stern (the same on both sims: no state of the test's own).
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick >= 300 and tick < 690:
			var course := m.sim.hazard as GolfFu
			var f := GolfFuSolo.standing(m.sim)
			var when := m.sim.fight_time + Rules.DT
			var b := GolfFuTide.boat(course.layout(), 0, when)
			if f != null and bool(b[0]) and GolfFuTide.flooded(course.layout(), when) \
					and not (course.family("tide") as GolfFuTide).rides.has(f.id):
				var ball := course.ball_for(f.id)
				var stern: Vector2 = (b[1] as Vector2) - (b[2] as Vector2) * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 0.4)
				ball.pos = Vector3(stern.x, 0, stern.y)
				ball.vel = Vector3((b[2] as Vector2).x, 0, (b[2] as Vector2).y) * 5.0
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.check(int((out["events"] as Dictionary).get("golf_fu_tide_board", 0)) > 0, "the replay rode a boat")
	t.done()


func test_lone_bots_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
