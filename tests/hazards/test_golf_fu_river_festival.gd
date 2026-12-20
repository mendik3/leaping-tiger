extends RefCounted
## River Festival, hole 6 (docs/golf-fu-course.md): its shape from the
## sketch's numbers, the tide over the river Leg, boats riding to the dock
## through its bends, the moving cup on the barge, the bots' boat sense, a
## rollback check with a boat ride, and the bot gate.

var t: RuleTests

const HOLE := "river_festival"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


## A Round on the hole at fight time `time` (the boats follow it).
func _round_at(time: float, animals := ["tiger"]) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, animals)
	s.fight_time = time
	(s.hazard as GolfFu).clock = time
	return s


func _count(s: RoundSim, kind: String) -> int:
	var n := 0
	for ev: Dictionary in s.events:
		if String(ev["t"]) == kind:
			n += 1
	return n


func test_its_shape_follows_the_spec() -> void:
	var spec := _spec()
	var length := GolfFu.path_length(spec)
	t.check(absf(length - 219.0) < 1.5, "about 219 m of path (%.1f)" % length)
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedges")
	var tide: Dictionary = spec["tide"]
	t.check(float(tide["from"]) == 100.0 and float(tide["to"]) == 170.0, "the river covers s 100 to 170")
	for s_at: float in [105.0, 135.0, 165.0]:
		var w := GolfFu.width_at(spec, s_at)
		t.check(absf(w - 6.0) < 0.05 and GolfFuTide.in_zone(spec, GolfFuPath.path_point(spec, s_at, -w + 0.2))
			and GolfFuTide.in_zone(spec, GolfFuPath.path_point(spec, s_at, w - 0.2)),
			"the river Leg is 12 m wide and all water at s %.0f" % s_at)
	t.check(GolfFuTide.boat_count(spec) == 2 and GolfFuTide.lantern_count(spec) == 5, "two dragon boats, five floating lanterns")
	var cup := GolfFuTestKit.round_on(HOLE, ["tiger"]).hazard as GolfFu
	var ends: Array[float] = []
	for k in 13:
		cup.clock = k * 0.5
		ends.append(GolfFu.path_coords(spec, cup.cup()).y)
	t.check(ends.min() < -2.9 and ends.max() > 2.9, "the cup slides 3 m either side across the barge")
	t.done()


## Climbs and drops: the quay 1.2 m up, the canal bridge's hump, steps down
## to the river and up onto the dock; a wide kickoff and narrow stretches.
func test_its_heights_and_widths() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	var h := func(s_at: float) -> float: return course.floor_height(GolfFuPath.path_point(spec, s_at, 0.0))
	t.check(absf(float(h.call(10.0)) - 1.2) < 0.05, "the quay stands 1.2 m up (%.2f)" % float(h.call(10.0)))
	t.check(float(h.call(44.0)) - float(h.call(30.0)) > 0.55, "the canal bridge humps 0.6 m")
	t.check(absf(float(h.call(130.0))) < 0.05, "the river is at 0 m, three steps down")
	t.check(float(h.call(185.0)) - float(h.call(170.0)) > 0.75, "two steps up onto the dock")
	t.check(float(h.call(196.0)) - float(h.call(210.0)) > 0.25, "a step down onto the barge")
	for s_at: float in [0.0, 8.0, 16.0]:
		t.check(GolfFu.width_at(spec, s_at) >= 6.49, "13 m wide at the kickoff (s %.0f)" % s_at)
	t.check(GolfFu.width_at(spec, 44.0) <= 3.01, "the canal bridge is 6 m wide")
	t.check(GolfFu.width_at(spec, 70.0) <= 4.51, "9 m round the market stalls")
	t.done()


## Putted gently from the bank onto a docked boat, a ball rides round the
## bend to the far dock and is tipped ashore.
func test_a_ball_putted_aboard_rides_round_the_bend_to_the_dock() -> void:
	var s := _round_at(0.5)
	var course := s.hazard as GolfFu
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], spec["tee"])
	var b := GolfFuTide.boat(spec, 0, 0.5)
	var way: Vector2 = b[2]
	var from := (b[1] as Vector2) - way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 + 2.5)
	var onto := (b[1] as Vector2) - way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 1.2)
	var ball := course.ball_for(1)
	course.stroke(1)
	ball.pos = Vector3(from.x, 0, from.y)
	var v := from.direction_to(onto) * 5.0
	ball.vel = Vector3(v.x, 0, v.y)
	var boarded := false
	var ashore := false
	for i in roundi(30.0 / Rules.DT):
		s.step({})
		boarded = boarded or _count(s, "golf_fu_tide_board") > 0
		ashore = ashore or _count(s, "golf_fu_tide_ashore") > 0
		if ashore:
			break
	var at := Vector2(ball.pos.x, ball.pos.z)
	var pc := GolfFuPath.path_coords(spec, at)
	t.check(boarded and ashore and pc.x >= 169.0 and course.on_floor(at, 0.0),
		"a ball putted aboard at the bank rides round the bend and is tipped ashore at the dock (s %.1f)" % pc.x)
	t.done()


## A golfer walks over its ball on the bank (a carry zone), carries it aboard
## a docked boat, rides across and walks it off at the dock: the ball comes
## down past the zone's end, played on from there.
func test_a_ball_carried_aboard_crosses_with_its_fighter() -> void:
	var s := _round_at(0.5)
	var course := s.hazard as GolfFu
	var spec := _spec()
	var f: Fighter = s.fighters[1]
	var b := GolfFuTide.boat(spec, 0, 0.5)
	var way: Vector2 = b[2]
	var bank := (b[1] as Vector2) - way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 + 1.5)
	var ball := course.ball_for(1)
	ball.pos = Vector3(bank.x, 0, bank.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(f, bank - way * 1.5)
	var carry := course.family("carry") as GolfFuCarry
	var picked := false
	var top := 0.0
	for i in roundi(40.0 / Rules.DT):
		var frame := InputFrame.new()
		var at := Vector2(f.pos.x, f.pos.z)
		var deck := GolfFuTide.deck_at(spec, at, s.fight_time)
		var here := course.progress_at(at)
		var middle: Vector2 = GolfFuTide.boat(spec, 0, s.fight_time)[1]
		if not picked:
			frame.move = at.direction_to(Vector2(ball.pos.x, ball.pos.z))
		elif here < 120.0 and at.distance_to(middle) > 0.3:
			frame.move = at.direction_to(middle)  # aboard, to the middle of the deck
		elif deck < 0:
			frame.move = (GolfFuPath.path_at(spec, here)[1] as Vector2)
		s.step({1: frame})
		picked = picked or carry.carrying(1)
		top = maxf(top, course.progress_at(Vector2(ball.pos.x, ball.pos.z)))
		if picked and not carry.carrying(1) and here > 172.0:
			break
	var at := Vector2(ball.pos.x, ball.pos.z)
	t.check(picked and course.progress_at(at) > 172.0 and course.on_floor(at, 0.0) and absf(ball.pos.y) < 0.01,
		"carried aboard, across, and set down on the dock (s %.1f, top %.1f)" % [course.progress_at(at), top])
	t.check(f.is_in() and not s.ringout_times.has(1), "its fighter crossed dry")
	t.done()


## Two fighters on the two boats can fight across the gap: the decks are
## near enough for a Swing to reach.
func test_the_two_boats_sail_within_swing_reach() -> void:
	var spec := _spec()
	for time: float in [1.0, 8.0, 14.0]:
		var a := GolfFuTide.boat(spec, 0, time)
		var b := GolfFuTide.boat(spec, 1, time)
		var gap := (a[1] as Vector2).distance_to(b[1]) - Rules.GOLF_FU_BOAT_BEAM
		t.check(gap < 2.4 and gap > 1.5 and absf(float(a[3]) - float(b[3])) < 0.01,
			"at %.0f s the boats sail level, their decks %.1f m apart (a light Swing reaches 1.6 m)" % [time, gap])
	t.done()


func test_a_fighter_rides_round_the_bend_and_is_put_ashore() -> void:
	var s := _round_at(1.0)
	var f: Fighter = s.fighters[1]
	var spec := _spec()
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(f, GolfFuTide.boat(spec, 1, 1.0)[1])
	var aboard := true
	for i in roundi((GolfFuTide.loop(spec) - 1.5) / Rules.DT):
		s.step({})
		var b := GolfFuTide.boat(spec, 1, s.fight_time)
		if int(b[5]) == GolfFuTide.SAILING:
			aboard = aboard and GolfFuTide.deck_at(spec, Vector2(f.pos.x, f.pos.z), s.fight_time) == 1
	var p := course.progress_at(Vector2(f.pos.x, f.pos.z))
	t.check(aboard, "standing still, it stays on its deck the whole way round the bend")
	t.check(f.is_in() and p > 170.0 and p < 178.0, "and is tipped ashore onto the dock (s %.1f)" % p)
	t.done()


func test_bots_board_a_docked_boat_and_putt_onto_it() -> void:
	var s := _round_at(0.5)
	var course := s.hazard as GolfFu
	var spec := _spec()
	var b := GolfFuTide.boat(spec, 0, 0.5)
	var deck: Vector2 = b[1]
	var far := GolfFuPath.path_point(spec, 200.0, 0.0)
	var bank := GolfFuPath.path_point(spec, 98.8, -1.9)
	t.check(course.bot_goal(1, bank, far) == deck, "a bot behind a docked boat's stern, going across, boards it")
	t.check(course.bot_goal(1, deck, far) == deck and course.bot_goal(1, deck + Vector2(0.8, 0.0), far) == deck,
		"aboard, it stays on the deck, at its middle")
	var aside := GolfFuPath.path_point(spec, 92.0, 5.0)
	t.check(course.bot_goal(1, aside, far).distance_to(GolfFuPath.path_point(spec, 99.0, -1.9)) < 0.01
		or course.bot_goal(1, aside, far).distance_to(GolfFuPath.path_point(spec, 99.0, 1.9)) < 0.01,
		"off its line, it lines up behind a stern first")
	var ball := GolfFuPath.path_point(spec, 96.0, -1.0)
	s.step({})  # (the family learns the golfers' animals)
	var shot := course.bot_shot(1, ball, Vector2.RIGHT, 0.5)
	var v := GolfFuStrike.shot_speed("tiger", float(shot.get("charge", 1.0)))
	t.check(shot.has("aim") and v < Rules.GOLF_FU_BOAT_TAKE, "its ball on the bank is played gently aboard (%s)" % [shot])
	var softest := 0.0
	for animal: String in Rules.ANIMALS.keys():
		softest = maxf(softest, GolfFuStrike.shot_speed(animal, GolfFuStrike.legal_charge(animal, 0.01)))
	t.check(softest < Rules.GOLF_FU_BOAT_TAKE, "every animal's softest Swing (at most %.1f m/s) is caught by a docked deck" % softest)
	var gone := _round_at(GolfFuTide.loop(spec) * 0.5)
	var gc := gone.hazard as GolfFu
	t.check(bool(gc.bot_shot(1, ball, Vector2.RIGHT, 0.5).get("wait", false)), "with the boats away it holds its putt")
	t.check(gc.bot_goal(1, bank, far).distance_to(GolfFuPath.path_point(spec, 100.0 - Rules.GOLF_FU_TIDE_BOT_BANK, 0.0)) < 0.01
		or gc.bot_goal(1, bank, far) == bank,
		"and waits on the bank")
	t.done()


## Two peers, the same bots, one golfer's ball put onto a docked deck: the
## checksums never part, and a restore carries on exactly.
func test_rollback_with_a_boat_ride() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick < 20 or tick >= 690:
			return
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


## Client prediction on the quay, wading in the current, on the bank, and
## standing on a sailing deck.
func test_prediction_replay_matches_server_on_the_river() -> void:
	var spec := _spec()
	var spots: Array = [GolfFuPath.path_point(spec, 30.0, 2.0), GolfFuPath.path_point(spec, 125.0, -3.0),
		GolfFuPath.path_point(spec, 155.0, 4.0), GolfFuPath.path_point(spec, 90.0, 1.0)]
	GolfFuSolo.prediction(t, HOLE, spots, 3.0)
	GolfFuSolo.prediction(t, HOLE, [GolfFuTide.boat(spec, 1, 9.0)[1]], 9.0)
	GolfFuSolo.prediction(t, HOLE, [GolfFuTide.boat(spec, 0, 1.0)[1]], 1.0)
	t.done()


## Bots are a crash and stall check (the boats' wait makes them slow): each
## lone bot still holes out within GolfFuHoleGate.LONE_BUDGET.
func test_lone_bots_hole_out() -> void:
	var every: Array = Rules.ANIMALS.keys()
	every.sort()
	GolfFuHoleGate.lone_bots(t, HOLE, every, [1])
	t.done()


func test_four_bots_finish_it() -> void:
	GolfFuSolo.four_bots_finish(t, HOLE, GolfFuHoleGate.LONE_BUDGET)
	t.done()
