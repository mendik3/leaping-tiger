extends RefCounted
## River Festival, hole 6 (docs/golf-fu-course.md): its shape from the
## sketch's numbers, the tide over the river Leg, boats riding to the dock
## through its bends, the moving cup on the barge, the bots' boat sense, a
## rollback check with a boat ride, and the bot gate.

var t: RuleTests

const HOLE := "river_festival"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


## A Round on the hole at fight time `time` (the tide and boats follow it).
func _round_at(time: float, animals := ["tiger"]) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, animals)
	s.fight_time = time
	(s.hazard as GolfFu).clock = time
	return s


## The first time from `from` (in DT steps) when the river is flooded and
## boat k is on the water with its middle at most `s_max` along the path.
func _flooded_boat(k: int, from: float, s_max: float) -> float:
	var at := from
	while at < from + 200.0:
		var b := GolfFuTide.boat(_spec(), k, at)
		if GolfFuTide.flooded(_spec(), at) and bool(b[0]) and float(b[3]) <= s_max:
			return at
		at += Rules.DT
	return -1.0


func test_its_shape_follows_the_spec() -> void:
	var spec := _spec()
	var length := GolfFu.path_length(spec)
	t.check(absf(length - 219.0) < 1.5, "about 219 m of path (%.1f)" % length)
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedges")
	var tide: Dictionary = spec["tide"]
	t.check(float(tide["from"]) == 100.0 and float(tide["to"]) == 170.0, "the tide covers s 100 to 170")
	for s_at: float in [105.0, 135.0, 165.0]:
		var w := GolfFu.width_at(spec, s_at)
		t.check(absf(w - 6.0) < 0.05 and GolfFuTide.in_zone(spec, GolfFuPath.path_point(spec, s_at, -w + 0.2))
			and GolfFuTide.in_zone(spec, GolfFuPath.path_point(spec, s_at, w - 0.2)),
			"the river Leg is 12 m wide and all shallows at s %.0f" % s_at)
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


func test_a_boat_carries_a_ball_through_the_bend_to_the_dock() -> void:
	# (Boat 1 starts down the river as it floods; boat 0 meets the flood at
	# about s 136.)
	var start := _flooded_boat(1, 0.0, 104.0)
	var s := _round_at(start)
	var course := s.hazard as GolfFu
	var spec := _spec()
	GolfFuTestKit.put(s.fighters[1], spec["tee"])
	var b := GolfFuTide.boat(spec, 1, s.fight_time + Rules.DT)
	var way: Vector2 = b[2]
	var stern: Vector2 = (b[1] as Vector2) - way * (Rules.GOLF_FU_BOAT_LENGTH * 0.5 - 0.4)
	var ball := course.ball_for(1)
	ball.pos = Vector3(stern.x, 0, stern.y)
	ball.vel = Vector3(way.x, 0, way.y) * 5.0
	var boarded := false
	var ashore := false
	for i in roundi(25.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			boarded = boarded or String(ev["t"]) == "golf_fu_tide_board"
			ashore = ashore or String(ev["t"]) == "golf_fu_tide_ashore"
		if ashore:
			break
	var at := Vector2(ball.pos.x, ball.pos.z)
	var pc := GolfFuPath.path_coords(spec, at)
	t.check(boarded and ashore and pc.x >= 169.0 and course.on_floor(at, 0.0),
		"boarded at s %.0f, a ball rides round the bend to the dock and is tipped ashore (s %.1f)" % [float(b[3]), pc.x])
	t.done()


func test_a_fighter_rides_a_boat_round_the_bend() -> void:
	var start := _flooded_boat(0, 0.0, 140.0)
	var s := _round_at(start)
	var f: Fighter = s.fighters[1]
	var spec := _spec()
	var b := GolfFuTide.boat(spec, 0, s.fight_time)
	GolfFuTestKit.put(f, b[1])
	var from := float(b[3])
	for i in roundi(6.0 / Rules.DT):
		s.step({})
	var on := GolfFuTide.deck_at(spec, Vector2(f.pos.x, f.pos.z), s.fight_time)
	var gone := (s.hazard as GolfFu).progress_at(Vector2(f.pos.x, f.pos.z)) - from
	t.check(on == 0 and f.is_in() and gone > 15.0, "standing still on its deck, a fighter rides %.0f m on and stays aboard" % gone)
	t.done()


func test_bots_board_a_near_boat_in_the_flood_and_never_putt_into_one() -> void:
	var start := _flooded_boat(1, 0.0, 120.0)
	var s := _round_at(start)
	var course := s.hazard as GolfFu
	var spec := _spec()
	var b := GolfFuTide.boat(spec, 1, s.fight_time)
	var deck: Vector2 = b[1]
	var beside := deck + (b[2] as Vector2).orthogonal() * 2.0
	var far := GolfFuPath.path_point(spec, 200.0, 0.0)
	t.check(course.bot_goal(1, beside, far) == deck, "wading 2 m from a boat going its way, a bot boards it")
	t.check(course.bot_goal(1, beside, GolfFuPath.path_point(spec, float(b[3]) + 2.0, 0.0)) != deck,
		"not when where it is going is just ahead")
	t.check(course.bot_goal(1, deck + (b[2] as Vector2).orthogonal() * 4.0, far) != deck, "nor from 4 m off")
	var ball := deck - (b[2] as Vector2) * 6.0
	t.check(bool(course.bot_shot(1, ball, (b[2] as Vector2), 0.4).get("wait", false)),
		"a putt straight into a boat waits for it to pass")
	var drained := _round_at(start - 6.0)
	t.check((drained.hazard as GolfFu).bot_goal(1, beside, far) == far, "drained, the bed is walked as anywhere")
	t.done()


## Two peers, the same bots, one golfer's ball put on a boat's stern in the
## flood: the checksums never part, and a restore carries on exactly.
func test_rollback_with_a_boat_ride() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick < 300 or tick >= 690:
			return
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


## Client prediction on the quay, and wading the flooded shallows (and
## drained, on the mud).
func test_prediction_replay_matches_server_in_the_flood() -> void:
	var spec := _spec()
	var wet := 0.0
	while not GolfFuTide.flooded(spec, wet + 3.0):
		wet += Rules.DT
	var spots: Array = [GolfFuPath.path_point(spec, 30.0, 2.0), GolfFuPath.path_point(spec, 125.0, -3.0),
		GolfFuPath.path_point(spec, 155.0, 4.0), GolfFuPath.path_point(spec, 90.0, 1.0)]
	GolfFuSolo.prediction(t, HOLE, spots, wet)
	# Standing on a boat's deck as it rides the flood.
	var ride := _flooded_boat(1, 0.0, 130.0)
	GolfFuSolo.prediction(t, HOLE, [GolfFuTide.boat(spec, 1, ride)[1]], ride)
	GolfFuSolo.prediction(t, HOLE, [spots[1]], wet + Rules.GOLF_FU_TIDE_CYCLE * 0.5)
	t.done()


func test_bot_gate_every_archetype_alone() -> void:
	GolfFuSolo.gate(t, HOLE)
	t.done()


func test_four_bots_finish_it() -> void:
	GolfFuSolo.four_bots_finish(t, HOLE, GolfFuSolo.gate_budget(HOLE) * 1.5)
	t.done()
