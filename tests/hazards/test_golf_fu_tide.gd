extends RefCounted
## The river, dragon boats and floating lanterns (GolfFuTide,
## docs/golf-fu-engine.md): its own tests, on its own test hole test_tide.
## The river is always full and runs back to the upstream bank; boats wait
## docked, sound the horn and leave side by side. Its rollback check and view
## build also run without being listed.

var t: RuleTests

const HOLE := "test_tide"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


func _at(s: float, across := 0.0) -> Vector2:
	return GolfFuPath.path_point(_spec(), s, across)


func _round_at(time: float) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	s.fight_time = time
	(s.hazard as GolfFu).clock = time
	return s


func _count(s: RoundSim, kind: String) -> int:
	var n := 0
	for ev: Dictionary in s.events:
		if String(ev["t"]) == kind:
			n += 1
	return n


## A time when boat k is sailing, `into` s after it left.
func _sailing(k: int, into: float) -> float:
	return Rules.GOLF_FU_BOAT_WAIT + into - float(_spec()["tide"]["boats"][k][1])


func test_the_boats_wait_sound_the_horn_and_leave_side_by_side() -> void:
	var spec := _spec()
	var b0 := GolfFuTide.boat(spec, 0, 1.0)
	var b1 := GolfFuTide.boat(spec, 1, 1.0)
	t.check(int(b0[5]) == GolfFuTide.DOCKED and (b0[4] as Vector2) == Vector2.ZERO
		and absf(float(b0[3]) - 30.0 - Rules.GOLF_FU_BOAT_LENGTH * 0.5 + Rules.GOLF_FU_BOAT_OVERLAP) < 0.01,
		"docked at the upstream bank, its stern against it, standing still")
	t.check(absf(float(b0[3]) - float(b1[3])) < 0.01 and (b0[1] as Vector2).distance_to(b1[1]) > 3.5
		and (b0[1] as Vector2).distance_to(b1[1]) < 4.0, "the two boats lie side by side, 3.8 m apart")
	var s := _round_at(0.0)
	var horn := -1.0
	var depart := -1.0
	var arrive := -1.0
	for i in roundi(GolfFuTide.loop(spec) / Rules.DT):
		s.step({})
		if _count(s, "golf_fu_tide_horn") > 0 and horn < 0.0:
			horn = s.fight_time
		if _count(s, "golf_fu_tide_depart") > 0 and depart < 0.0:
			depart = s.fight_time
		if _count(s, "golf_fu_tide_arrive") > 0 and arrive < 0.0:
			arrive = s.fight_time
	t.check(absf(depart - Rules.GOLF_FU_BOAT_WAIT) < 0.04, "they leave after %.0f s docked (%.2f)" % [Rules.GOLF_FU_BOAT_WAIT, depart])
	t.check(absf(depart - horn - Rules.GOLF_FU_BOAT_HORN) < 0.04, "the horn sounds %.1f s before (%.2f)" % [Rules.GOLF_FU_BOAT_HORN, horn])
	t.check(absf(arrive - depart - GolfFuTide.run_time(spec)) < 0.04,
		"and they reach the far dock in %.1f s (%.2f)" % [GolfFuTide.run_time(spec), arrive - depart])
	var sail := GolfFuTide.boat(spec, 0, _sailing(0, 3.0))
	t.check(int(sail[5]) == GolfFuTide.SAILING and absf((sail[4] as Vector2).length() - Rules.GOLF_FU_BOAT_SPEED) < 0.01,
		"sailing at %.0f m/s" % Rules.GOLF_FU_BOAT_SPEED)
	t.done()


func test_the_river_pulls_balls_and_fighters_back_to_the_bank() -> void:
	var s := _round_at(0.0)
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var spot := _at(60.0, 4.0)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	for i in roundi(3.0 / Rules.DT):
		s.step({})
	var v := Vector2(ball.vel.x, ball.vel.z)
	t.check(absf(v.length() - Rules.GOLF_FU_TIDE_FLOW) < 0.1 and v.x < 0.0,
		"a ball in the river drifts back upstream at %.0f m/s (%.2f)" % [Rules.GOLF_FU_TIDE_FLOW, v.length()])
	for i in roundi(20.0 / Rules.DT):
		s.step({})
	var pc := GolfFuPath.path_coords(_spec(), Vector2(ball.pos.x, ball.pos.z))
	t.check(pc.x < 30.0 and pc.x > 24.0 and Vector2(ball.vel.x, ball.vel.z).length() < 0.05,
		"it comes to rest on the upstream bank, playable (s %.1f)" % pc.x)
	# The hardest ball, struck from the bank, never crosses.
	var hard := _round_at(0.0)
	var hc := hard.hazard as GolfFu
	GolfFuTestKit.put(hard.fighters[1], hc.layout()["tee"])
	var hb := hc.ball_for(1)
	var from := _at(29.0, 4.5)
	hb.pos = Vector3(from.x, 0, from.y)
	hb.vel = Vector3(Rules.GOLF_FU_BALL_CAP, 0, 0)
	var top := 0.0
	for i in roundi(15.0 / Rules.DT):
		hard.step({})
		top = maxf(top, GolfFuPath.path_coords(_spec(), Vector2(hb.pos.x, hb.pos.z)).x)
	t.check(top < 60.0, "a %.0f m/s ball gets %.0f m into the 60 m river and comes back" % [Rules.GOLF_FU_BALL_CAP, top - 30.0])
	var wade := Vector3(_at(50.0, 4.5).x, 0, _at(50.0, 4.5).y)
	t.check(is_equal_approx(course.move_mult(wade), Rules.GOLF_FU_WADE) and not course.sprint_ok(1, wade),
		"fighters wade at %.1fx with no sprint" % Rules.GOLF_FU_WADE)
	var pull := course.drift(wade)
	t.check(absf(pull.length() - Rules.GOLF_FU_TIDE_PULL) < 0.01 and pull.x < 0.0, "and are pulled back at %.1f m/s" % Rules.GOLF_FU_TIDE_PULL)
	var dry := Vector3(_at(20.0).x, 0, _at(20.0).y)
	t.check(course.move_mult(dry) == 1.0 and course.sprint_ok(1, dry) and course.drift(dry) == Vector2.ZERO,
		"outside the river they walk as usual")
	t.check(course.on_floor(Vector2(wade.x, wade.z), 0.0), "the river is floor: nobody is rung out in it")
	t.done()


## Every animal, wading flat out downstream and Dodging whenever it can,
## ends up back on the bank: swimming is no way across.
func test_nobody_can_wade_across() -> void:
	var worst := 0.0
	var who := ""
	var back := true
	for animal: String in Rules.ANIMALS.keys():
		var s := GolfFuTestKit.round_on(HOLE, [animal])
		var course := s.hazard as GolfFu
		var f: Fighter = s.fighters[1]
		GolfFuTestKit.put(f, _at(29.0, 4.5))
		for i in roundi(12.0 / Rules.DT):
			var frame := InputFrame.new()
			frame.move = Vector2(1, 0)
			frame.sprint = true
			frame.dodge = i % 2 == 0
			s.step({1: frame})
			var p := course.progress_at(Vector2(f.pos.x, f.pos.z))
			if p > worst:
				worst = p
				who = animal
		back = back and course.progress_at(Vector2(f.pos.x, f.pos.z)) < 33.0
	t.check(worst < 36.0 and back, "Dodging flat out, nobody gets past s %.1f (%s) of the 60 m river, all are swept back" % [worst, who])
	t.done()


## A ball putted gently onto a docked boat from the bank rides it to the far
## dock and is tipped ashore; a hard one bounces off the hull into the river.
func test_a_ball_putted_aboard_rides_to_the_far_dock() -> void:
	var s := _round_at(0.0)
	var course := s.hazard as GolfFu
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var ball := course.ball_for(1)
	var from := _at(27.0, -1.9)
	course.stroke(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(4.0, 0, 0)
	var boarded := false
	var ashore := false
	for i in roundi(30.0 / Rules.DT):
		s.step({})
		boarded = boarded or _count(s, "golf_fu_tide_board") > 0
		ashore = ashore or _count(s, "golf_fu_tide_ashore") > 0
		if ashore:
			break
	var pc := GolfFuPath.path_coords(spec, Vector2(ball.pos.x, ball.pos.z))
	t.check(boarded and ashore and pc.x >= 90.0, "a putt onto a docked deck rides to the far dock (s %.1f)" % pc.x)
	t.check(not (course.family("tide") as GolfFuTide).rides.has(1), "and rides it no longer")
	var hard := _round_at(0.0)
	var hc := hard.hazard as GolfFu
	GolfFuTestKit.put(hard.fighters[1], hc.layout()["tee"])
	var hb := hc.ball_for(1)
	hb.pos = Vector3(from.x, 0, from.y)
	hb.vel = Vector3(16.0, 0, 0)
	var hull := false
	for i in roundi(1.0 / Rules.DT):
		hard.step({})
		hull = hull or _count(hard, "golf_fu_tide_hull") > 0
	t.check(hull and not (hc.family("tide") as GolfFuTide).rides.has(1), "a hard ball bounces off the hull and does not board")
	t.done()


func test_a_ball_lying_in_a_boats_way_is_not_scooped_up() -> void:
	var spec := _spec()
	var when := _sailing(0, 2.0)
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
	for i in roundi(2.0 / Rules.DT):
		s.step({})
		boarded = boarded or _count(s, "golf_fu_tide_board") > 0
	t.check(not boarded, "a ball drifting at a sailing boat's bow is shouldered aside, never taken")
	t.done()


func test_a_ball_tipped_ashore_lands_on_its_own_side() -> void:
	var s := _round_at(_sailing(0, 1.0))
	var course := s.hazard as GolfFu
	var tide := course.family("tide") as GolfFuTide
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var heading: Vector2 = GolfFuTide.boat(spec, 0, s.fight_time)[2]
	# Ride 0.5 m to the boat's right (the path's + across).
	tide.rides[1] = [0, 0.0, -0.5]
	for i in roundi(20.0 / Rules.DT):
		s.step({})
		if not tide.rides.has(1):
			break
	var ball := course.ball_for(1)
	var pc := GolfFuPath.path_coords(spec, Vector2(ball.pos.x, ball.pos.z))
	t.check(absf(pc.y - (-1.9 + 0.5)) < 0.1 and heading.x > 0.0, "a ball riding 0.5 m right of the middle lands 0.5 m right (%.2f)" % pc.y)
	t.done()


## A fighter standing on a deck rides it across and is tipped ashore at the
## far dock (never left on the deck as it goes under); knocked off, the
## current sweeps it back.
func test_a_fighter_rides_across_and_is_put_ashore() -> void:
	var s := _round_at(1.0)
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	var deck: Vector2 = GolfFuTide.boat(_spec(), 0, 1.0)[1]
	GolfFuTestKit.put(f, deck - (GolfFuTide.boat(_spec(), 0, 1.0)[2] as Vector2) * 2.0)
	t.check(course.drift(f.pos) == Vector2.ZERO, "docked, the deck stands still")
	for i in roundi(GolfFuTide.loop(_spec()) / Rules.DT):
		s.step({})
	var p := course.progress_at(Vector2(f.pos.x, f.pos.z))
	t.check(f.is_in() and p > 90.0 and p < 96.0, "the stern rider ends up ashore on the far dock (s %.1f)" % p)
	t.check(not s.ringout_times.has(1), "never rung out")
	var k := _round_at(_sailing(0, 3.0))
	var kc := k.hazard as GolfFu
	var kf: Fighter = k.fighters[1]
	GolfFuTestKit.put(kf, GolfFuTide.boat(_spec(), 0, k.fight_time)[1])
	for i in roundi(1.0 / Rules.DT):
		k.step({})
	var was := kc.progress_at(Vector2(kf.pos.x, kf.pos.z))
	var out := (GolfFuTide.boat(_spec(), 0, k.fight_time)[1] as Vector2) - (GolfFuTide.boat(_spec(), 1, k.fight_time)[1] as Vector2)
	kf.apply_hit(out.normalized(), 0.6, 1.0)  # off the deck, away from the other boat, into the river
	for i in roundi(20.0 / Rules.DT):
		k.step({})
	t.check(was > 45.0 and kc.progress_at(Vector2(kf.pos.x, kf.pos.z)) < 31.0,
		"knocked off at s %.0f, the current sweeps it back to the bank (s %.1f)" % [was, kc.progress_at(Vector2(kf.pos.x, kf.pos.z))])
	t.done()


func test_floating_lanterns_are_soft_bumpers() -> void:
	var spec := _spec()
	var s := _round_at(3.0)
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(s.fighters[1], course.layout()["tee"])
	var l := GolfFuTide.lantern(spec, 0, 3.0 + Rules.DT * 6)
	var ball := course.ball_for(1)
	var from := l + Vector2(0, 3.0)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(-Rules.GOLF_FU_TIDE_FLOW, 0, -6.0)
	var bumped := false
	for i in roundi(0.8 / Rules.DT):
		s.step({})
		bumped = bumped or _count(s, "golf_fu_tide_lantern") > 0
	t.check(bumped and ball.vel.z > -0.5, "a ball rolling into a lantern bounces softly off it")
	t.done()


func test_rollback_with_a_boat_ride() -> void:
	# Before the kit's save tick (700): a ball put gently onto a docked deck
	# (the same on both sims: no state of the test's own).
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick >= 30 and tick < 690:
			var course := m.sim.hazard as GolfFu
			var f := GolfFuSolo.standing(m.sim)
			var when := m.sim.fight_time + Rules.DT
			var b := GolfFuTide.boat(course.layout(), 0, when)
			if f != null and int(b[5]) == GolfFuTide.DOCKED and GolfFuTide.to_leave(course.layout(), 0, when) > 1.0 \
					and not (course.family("tide") as GolfFuTide).rides.has(f.id):
				var ball := course.ball_for(f.id)
				var stern: Vector2 = (b[1] as Vector2) - (b[2] as Vector2) * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 0.4)
				ball.pos = Vector3(stern.x, 0, stern.y)
				ball.vel = Vector3((b[2] as Vector2).x, 0, (b[2] as Vector2).y) * 1.0
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	t.check(int((out["events"] as Dictionary).get("golf_fu_tide_board", 0)) > 0, "the replay rode a boat")
	t.done()


func test_lone_bots_hole_out() -> void:
	GolfFuSolo.every_archetype(t, HOLE, GolfFuSolo.BUDGET)
	t.done()
