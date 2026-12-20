extends RefCounted

var t: RuleTests


func test_golf_fu_plays_every_hole_and_counts_wins() -> void:
	var room := Room.new("LINKS")
	room.add_player(1, "First", "tiger")
	room.add_player(2, "Second", "panda")
	room.set_mode(Rules.MODE_GOLF_FU)
	t.check(room.start_match().is_empty(), "Golf-Fu starts from fighter select")
	var game := room.session.match_sim
	var index := 0
	for arena: String in Rules.GOLF_FU_COURSES:
		var s := game.sim
		var course := s.hazard as GolfFu
		t.check(course != null and course.arena_id == arena, "the next course is %s" % arena)
		var first: Fighter = s.fighters[1]
		var second: Fighter = s.fighters[2]
		var apart := maxf(GolfFu.strike_reach(first) + second.stat("radius"), GolfFu.strike_reach(second) + first.stat("radius"))
		t.check(first.is_in() and second.is_in() and first.pos.distance_to(second.pos) > apart,
			"both golfers tee off together, out of each other's reach")
		t.check(course.ball_for(1) != course.ball_for(2), "players have separate balls")
		s.phase = RoundSim.Phase.FIGHT
		var winner := 2 if index == 1 else 1
		_putt(game, winner)
		t.check(s.phase == RoundSim.Phase.OVER and s.winner == winner, "the first golfer in the cup wins immediately")
		t.check(game.snapshot(1)["fu"]["holed"], "the snapshot reports that the ball reached the cup")
		index += 1
		if index < Rules.GOLF_FU_COURSES.size():
			for tick in ceili(Rules.ROUND_OVER_TIME / Rules.DT) + 2:
				game.step({})
	var holes := Rules.GOLF_FU_COURSES.size()
	t.check(game.match_winner == 1 and game.course_scores == {1: holes - 1, 2: 1}, "most holes across the course wins")
	t.done()


func test_golf_fu_supports_a_solo_round() -> void:
	var room := Room.new("SOLO")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_GOLF_FU)
	t.check(room.start_match().is_empty() and (room.sim.hazard as GolfFu).ball_for(1) != null, "one golfer can start the course")
	t.done()


func test_a_hard_shot_rolls_over_the_cup_and_a_putt_drops() -> void:
	var game := MatchSim.new()
	game.setup([{"id": 1, "animal": "tiger"}], "dojo", false, false, 1, false, 3, false, true)
	game.sim.phase = RoundSim.Phase.FIGHT
	var course := game.sim.hazard as GolfFu
	var cup: Vector2 = course.layout()["cup"]
	var ball := course.ball_for(1)
	course.stroke(1)
	ball.pos = Vector3(cup.x - 0.9, 0, cup.y)
	ball.vel = Vector3(12, 0, 0)
	for i in 6:
		game.step({})
	t.check(ball.pos.x > cup.x + Rules.GOLF_FU_CUP_RADIUS and not course.holed,
		"a hard shot rolls across the entire cup")
	_putt(game, 1)
	t.check(course.holed and game.sim.winner == 1, "a slower approach sinks from the same line")
	t.done()


func test_golf_fu_combat_targets_and_respawn() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "ember_links")
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var first: Fighter = s.fighters[1]
	var second: Fighter = s.fighters[2]
	var targets := s._combat_targets(first)
	t.check(second in targets and course.ball_for(1) in targets and course.ball_for(2) not in targets,
		"swings can reach rivals and the golfer's own ball")
	second.pos = Vector3(30, 0, 8)
	t.check(second.over_arena(s.arena_radius, course), "the far side of the scrolling course has floor")
	s.step({})  # stands there a moment: the last floor it stood on
	s._strike(first, second, Vector2.DOWN, 1.0, first.stat("power"), 1.0, 1.0, false)
	t.check(second.state == Fighter.State.KNOCKBACK, "a rival takes knockback near the open edge")
	var fell := false
	for i in ceili(2.0 / Rules.DT):
		s.step({})
		if s.ringout_times.has(2):
			fell = true
			break
	t.check(fell and s.phase == RoundSim.Phase.FIGHT, "being knocked off the edge keeps the hole going")
	for i in ceili(Rules.GOLF_FU_RESPAWN_TIME / Rules.DT):
		s.step({})
	var returned: Fighter = s.fighters[2]
	var edge := Rules.GOLF_FU_HALF.y - returned.stat("radius") - Rules.GOLF_FU_RESPAWN_EDGE
	t.check(returned.is_in() and returned.is_untouchable() and Vector2(returned.pos.x, returned.pos.z).distance_to(Vector2(30, 8)) < 3.0
		and returned.pos.z <= edge + 0.001 and returned.pos.distance_to(course.ball_for(2).pos) > 20.0,
		"the rival comes back with protection where it went off, moved in from the edge, not by its ball (%s)" % returned.pos)
	t.done()


## Neighbours on the tee start just out of each other's furthest strike, so a
## tee-off brawl takes a step toward a rival on purpose.
func test_golf_fu_tee_line_is_just_out_of_reach() -> void:
	var lineups := [["elephant", "tiger", "rabbit", "unicorn"], ["mouse", "frog", "duck", "panda"],
		["elephant", "elephant", "elephant", "elephant"]]
	for hole: String in Rules.GOLF_FU_COURSES:
		if Rules.GOLF_FU_COURSES[hole].has("path"):
			continue  # winding tees are squeezed until they are widened
		for lineup: Array in lineups:
			_check_tee_line(hole, lineup)
	t.done()


func _check_tee_line(hole: String, lineup: Array) -> void:
	var players := []
	for i in lineup.size():
		players.append({"id": i + 1, "animal": lineup[i]})
	var s := RoundSim.new()
	s.setup(players, hole)
	var course := s.hazard as GolfFu
	var ok := true
	var detail := ""
	for i in range(1, lineup.size()):
		var a: Fighter = s.fighters[i]
		var b: Fighter = s.fighters[i + 1]
		var reach := maxf(GolfFu.strike_reach(a) + b.stat("radius"), GolfFu.strike_reach(b) + a.stat("radius"))
		var d := a.pos.distance_to(b.pos)
		if d <= reach or d > reach + Rules.GOLF_FU_TEE_MARGIN + 0.05:
			ok = false
			detail = "%s-%s %.2f m apart, reach %.2f" % [a.animal, b.animal, d, reach]
	for i in range(1, lineup.size() + 1):
		var f: Fighter = s.fighters[i]
		ok = ok and course.on_floor(Vector2(f.pos.x, f.pos.z), 0.0, f.stat("radius"))
	t.check(ok and course != null, "%s, %s: neighbours start just out of reach, on the course %s" % [hole, ", ".join(lineup), detail])


func test_golf_fu_rails_bounce_balls() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}], "ember_links")
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var limit := Rules.GOLF_FU_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	ball.pos = Vector3(limit.x - 0.05, 0, limit.y - 0.05)
	ball.vel = Vector3(12, 0, 9)
	s.step({})
	t.check(is_equal_approx(ball.pos.x, limit.x) and is_equal_approx(ball.pos.z, limit.y)
		and ball.vel.x < 0 and ball.vel.z < 0, "a corner shot rebounds off both rails and stays in play")
	t.done()


## A Round on a course with one golfer, mid-fight at fight_time t, its ball at rest at spot.
func _course_at(course_id: String, t: float, spot: Vector2) -> RoundSim:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}], course_id)
	s.phase = RoundSim.Phase.FIGHT
	s.fight_time = t
	var course := s.hazard as GolfFu
	course.stroke(1)
	course.clock = t
	var ball := course.ball_for(1)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	return s


func test_a_riser_lifts_a_ball_and_flings_it_off() -> void:
	var riser: Vector4 = Rules.GOLF_FU_COURSES["ember_links"]["risers"][0]
	var sunk := Rules.GOLF_FU_RISER_PERIOD - riser.w - 0.1  # just before it comes up
	t.check(is_zero_approx(GolfFu.riser_height(riser, sunk)) and GolfFu.riser_warning(riser, sunk) > 0.5,
		"a Riser is sunk and warning just before it rises")
	var s := _course_at("ember_links", sunk, Vector2(riser.x + 0.2, riser.y))
	var ball := (s.hazard as GolfFu).ball_for(1)
	var highest := 0.0
	for i in ceili(1.5 / Rules.DT):
		s.step({})
		highest = maxf(highest, ball.pos.y)
	var off := Vector2(ball.pos.x - riser.x, ball.pos.z - riser.y).length()
	t.check(highest > Rules.GOLF_FU_RISER_HEIGHT + 0.3, "the rising pillar throws the ball above its top (%.2f m)" % highest)
	t.check(off > riser.z and is_zero_approx(ball.pos.y), "the ball lands back on the fairway beside it (%.2f m out)" % off)
	t.done()


func test_a_raised_riser_is_a_wall_and_a_sunk_one_is_not() -> void:
	var riser: Vector4 = Rules.GOLF_FU_COURSES["ember_links"]["risers"][0]
	var up := Rules.GOLF_FU_RISER_RISE + 0.5 - riser.w
	var down := Rules.GOLF_FU_RISER_PERIOD - 1.2 - riser.w
	for raised: bool in [true, false]:
		var s := _course_at("ember_links", up if raised else down, Vector2(riser.x - 3.0, riser.y))
		var course := s.hazard as GolfFu
		var ball := course.ball_for(1)
		ball.vel = Vector3(8, 0, 0)
		for i in ceili(0.6 / Rules.DT):
			s.step({})
		if raised:
			t.check(ball.vel.x < 0.0 and ball.pos.x < riser.x, "a raised Riser bounces the ball back")
			var pushed := course.resolve_solid(Vector3(riser.x, 0, riser.y), 0.5)
			t.check(Vector2(pushed.x - riser.x, pushed.z - riser.y).length() >= riser.z + 0.5 - 0.01,
				"a raised Riser pushes a fighter out")
			t.check(course.blocks_swing(Vector3(riser.x - 2, 0, riser.y), Vector3(riser.x + 2, 0, riser.y)),
				"a raised Riser stops a Swing")
		else:
			t.check(ball.pos.x > riser.x + riser.z, "the ball rolls straight over a sunk Riser")
			t.check(course.resolve_solid(Vector3(riser.x, 0, riser.y), 0.5).is_equal_approx(Vector3(riser.x, 0, riser.y)),
				"a fighter walks over a sunk Riser")
	t.done()


func test_a_slider_knocks_a_resting_ball() -> void:
	var slider: Array = Rules.GOLF_FU_COURSES["ember_links"]["sliders"][0]
	# A quarter period in, the drum is mid-track and moving fastest; rest the ball just ahead of it.
	var t0 := float(slider[3]) * 0.25 - float(slider[4])
	var at := GolfFu.slider_at(slider, t0)
	var heading := GolfFu.slider_velocity(slider, t0).normalized()
	var spot := at + heading * (float(slider[2]) + Rules.GONG_BALL_RADIUS + 0.3)
	var s := _course_at("ember_links", t0, spot)
	var ball := (s.hazard as GolfFu).ball_for(1)
	for i in ceili(0.5 / Rules.DT):
		s.step({})
	t.check(Vector2(ball.vel.x, ball.vel.z).dot(heading) > 1.0 or Vector2(ball.pos.x, ball.pos.z).distance_to(spot) > 0.8,
		"the rolling drum shoves the ball along its track")
	t.done()


func test_golf_fu_is_deterministic_with_moving_obstacles() -> void:
	var differ := 0
	for course in Rules.GOLF_FU_COURSES.size():
		var a := MatchSim.new()
		var b := MatchSim.new()
		var entries := [{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "frog"}, {"id": 3, "animal": "monkey"}]
		a.setup(entries, "dojo", false, false, 7, false, 1, false, true)
		b.setup(entries, "dojo", false, false, 7, false, 1, false, true)
		for m: MatchSim in [a, b]:
			m.round_number = course
			m._start_round()
		var brains := {}
		for id: int in a.ids():
			brains[id] = BotBrain.new(id * 13 + course)
		for i in 1500:
			var frames := {}
			for id: int in a.ids():
				frames[id] = InputFrame.unpack((brains[id] as BotBrain).think_in_sim(a.sim, id).pack())
			a.step(frames)
			b.step(frames)
			if SimState.checksum(SimState.capture(a)) != SimState.checksum(SimState.capture(b)):
				differ += 1
	t.check(differ == 0, "bots on every course give the same checksum every tick (%d differed)" % differ)
	t.done()


func test_a_ball_rolls_back_down_a_ramp_it_cannot_climb() -> void:
	var spec: Dictionary = Rules.GOLF_FU_TEST_COURSES["old_cloud_stair"]
	var ramp: Vector3 = spec["slopes"][0]
	t.check(GolfFu.terrain_at(spec, Vector2(ramp.y + 1, 0)) > GolfFu.terrain_at(spec, Vector2(ramp.x - 1, 0)) + 1.0,
		"Cloud Stair climbs: the terrace above the first ramp is over a metre higher")
	var s := _course_at("old_cloud_stair", 0.0, Vector2(ramp.x - 1.0, 0.0))
	var ball := (s.hazard as GolfFu).ball_for(1)
	ball.vel = Vector3(4, 0, 0)
	var furthest := ball.pos.x
	for i in ceili(10.0 / Rules.DT):
		s.step({})
		furthest = maxf(furthest, ball.pos.x)
	t.check(furthest > ramp.x and furthest < ramp.y, "a soft shot climbs part of the ramp (to x %.1f)" % furthest)
	t.check(ball.pos.x <= ramp.x + 0.05 and Vector2(ball.vel.x, ball.vel.z).length() < 0.5,
		"then rolls back down and settles at the foot (x %.1f)" % ball.pos.x)
	t.done()


func test_a_fast_ball_flies_off_the_kicker() -> void:
	var spec: Dictionary = Rules.GOLF_FU_TEST_COURSES["old_dragon_spine"]
	var kicker: Vector3 = spec["slopes"][1]
	var s := _course_at("old_dragon_spine", 0.0, Vector2(kicker.x - 0.5, -1.0))
	var ball := (s.hazard as GolfFu).ball_for(1)
	ball.vel = Vector3(12, 0, 0)
	var highest := 0.0
	var flew := 0
	for i in ceili(1.5 / Rules.DT):
		s.step({})
		highest = maxf(highest, ball.pos.y)
		if ball.pos.y > 0.05:
			flew += 1
	t.check(highest > 0.8 and flew > 6, "the ball leaves the ground over the drop (%.2f m up, %d ticks)" % [highest, flew])
	t.check(is_zero_approx(ball.pos.y) and ball.pos.x > kicker.y + 2.0, "and lands further down the hole (x %.1f)" % ball.pos.x)
	t.done()


func test_slopes_drift_fighters_and_flat_courses_stay_flat() -> void:
	# Waterfall Run's pachinko board falls 2.6 m over 15 m (s 124-139).
	var hill := Hazard.make("waterfall_run") as GolfFu
	var spec := hill.layout()
	var on_board := GolfFuPath.path_point(spec, 131.0, 0.0)
	var down: Vector2 = GolfFuPath.path_at(spec, 131.0)[1]
	var drift := hill.drift(Vector3(on_board.x, 0, on_board.y))
	t.check(drift.dot(down) > 0.0, "on a downhill ramp a fighter drifts downhill (%.2f m/s)" % drift.dot(down))
	var tee := GolfFuPath.path_point(spec, 4.0, 0.0)
	t.check(hill.drift(Vector3(tee.x, 0, tee.y)).is_zero_approx(), "on the flat tee there is no drift")
	var flat := Hazard.make("ember_links")
	t.check(is_zero_approx(flat.ground_height(Vector3(10, 0, 3))) and flat.drift(Vector3(10, 0, 3)).is_zero_approx(),
		"the flat courses have no height and no drift")
	t.done()


func _putt(game: MatchSim, id: int) -> void:
	var course := game.sim.hazard as GolfFu
	var ball := course.ball_for(id)
	var cup: Vector2 = course.layout()["cup"]
	course.stroke(id)
	ball.pos = Vector3(cup.x - 0.7, 0, cup.y)
	ball.vel = Vector3(5, 0, 0)
	game.step({})


func test_golf_fu_hits_on_rivals_are_much_harder_than_in_a_fight() -> void:
	var sims: Array[RoundSim] = []
	for arena in ["ember_links", Rules.DEFAULT_ARENA]:
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], arena)
		s.phase = RoundSim.Phase.FIGHT
		var a: Fighter = s.fighters[1]
		var b: Fighter = s.fighters[2]
		b.pos = a.pos + Vector3(1.0, 0, 0)
		s._strike(a, b, Vector2.RIGHT, 0.6, a.stat("power"), 1.0, 1.0, false)
		sims.append(s)
	var golf: Fighter = sims[0].fighters[2]
	var fight: Fighter = sims[1].fighters[2]
	var golf_speed := Vector2(golf.vel.x, golf.vel.z).length()
	var fight_speed := Vector2(fight.vel.x, fight.vel.z).length()
	t.check(golf_speed > fight_speed * 1.3, "Golf-Fu knockback is much stronger (%.1f vs %.1f m/s)" % [golf_speed, fight_speed])
	t.check(golf.balance < fight.balance - 5.0, "and drains more Balance (%.0f vs %.0f)" % [golf.balance, fight.balance])
	t.done()
