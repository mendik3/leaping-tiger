extends RefCounted
## Golf-Fu's course engine, proved on the test hole "proving_ground"
## (Rules.GOLF_FU_TEST_COURSES): widths that taper along the path, furniture
## placed by path coordinates, rail-less stretches and lost-ball zones (a
## Dunk), coming back where you went off after a Ring-out, and the Room's
## hole choice.

var t: RuleTests

const HOLE := "proving_ground"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


## A Round on the test hole with one golfer, mid-fight, its ball at rest at spot.
func _round_at(spot: Vector2, players := 1) -> RoundSim:
	var s := RoundSim.new()
	var entries: Array = []
	for k in players:
		entries.append({"id": k + 1, "animal": ["tiger", "panda", "elephant", "mouse"][k]})
	s.setup(entries, HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	course.stroke(1)
	var ball := course.ball_for(1)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	return s


func test_the_test_hole_loads_but_is_never_in_the_course() -> void:
	t.check(not Rules.GOLF_FU_COURSES.has(HOLE) and Rules.is_golf_fu_hole(HOLE) and Rules.clean_arena(HOLE) == HOLE,
		"the test hole loads as an arena but is not one of the course's holes")
	t.check(Hazard.make(HOLE) is GolfFu and GolfFu.winds(_spec()), "it is a winding Golf-Fu hole")
	t.done()


func test_width_tapers_smoothly_between_waypoints() -> void:
	var spec := _spec()
	var knots: Array[float] = GolfFu._shape(spec)["knots"]
	var widths: Array = spec["widths"]
	var ok := true
	for i in knots.size():
		ok = ok and is_equal_approx(GolfFu.width_at(spec, knots[i]), float(widths[i]))
	t.check(ok, "the half-width is each waypoint's own at that waypoint")
	var steepest := 0.0
	var s := 0.0
	var length := GolfFu.path_length(spec)
	while s < length:
		steepest = maxf(steepest, absf(GolfFu.width_at(spec, s + 0.1) - GolfFu.width_at(spec, s)) / 0.1)
		s += 0.1
	t.check(steepest < 0.2, "it tapers gently, never by more than 0.2 m per m (%.3f)" % steepest)
	var old: Dictionary = GolfFu.course("serpent_switchback")
	t.check(is_equal_approx(GolfFu.width_at(old, 10.0), float(old["width"])) and GolfFu.widest(old) == float(old["width"]),
		"a hole with no widths keeps its one width all along")
	# The floor's edge follows it, at a wide and a narrow stretch.
	var course := Hazard.make(HOLE) as GolfFu
	for at_s: float in [5.0, 60.0, 95.0]:
		var w := GolfFu.width_at(spec, at_s)
		for side: float in [-1.0, 1.0]:
			t.check(course.on_floor(GolfFu.path_point(spec, at_s, side * (w - 0.05)), 0.0)
				and not course.on_floor(GolfFu.path_point(spec, at_s, side * (w + 0.05)), 0.0),
				"%.0f m along (half-width %.2f), side %d: the floor ends at the width there" % [at_s, w, side])
	t.done()


## The checks every winding hole passes, with widths that differ along it.
func test_the_test_hole_keeps_legs_apart_and_bends_wide() -> void:
	var spec := _spec()
	var ok := true
	for piece: Array in GolfFu._shape(spec)["pieces"]:
		if int(piece[0]) == 1:
			var widest := 0.0
			var k := 0.0
			while k <= 1.0:
				widest = maxf(widest, GolfFu.width_at(spec, float(piece[5]) + float(piece[6]) * k))
				k += 0.05
			ok = ok and float(piece[2]) > widest + 0.5
	t.check(ok, "every bend's arc is wider than the fairway there plus 0.5 m")
	var length := GolfFu.path_length(spec)
	var points: Array[Vector2] = []
	var widths: Array[float] = []
	var s := 0.0
	while s <= length:
		points.append(GolfFu.path_at(spec, s)[0])
		widths.append(GolfFu.width_at(spec, s))
		s += 0.5
	var worst := INF
	for i in points.size():
		for j in range(i + 1, points.size()):
			var d := points[i].distance_to(points[j])
			if (j - i) * 0.5 > d * PI * 0.5 + 0.01:
				worst = minf(worst, d - (widths[i] + widths[j]))
	t.check(worst >= Rules.GOLF_FU_LEG_GAP, "separate legs keep GOLF_FU_LEG_GAP between their edges (%.1f m)" % worst)
	t.done()


func test_furniture_placed_along_the_path() -> void:
	var spec := _spec()
	var raw := Rules.golf_fu_hole(HOLE)
	var along: Dictionary = raw["along"]
	var b: Vector3 = along["bumpers"][0]
	var bumper: Vector3 = (spec["bumpers"] as Array).back()
	t.check(Vector2(bumper.x, bumper.y).is_equal_approx(GolfFu.path_point(spec, b.x, b.y)) and is_equal_approx(bumper.z, b.z),
		"a bumper given as (s, across) stands at that point of the path")
	var round_trip := GolfFu.path_coords(spec, GolfFu.path_point(spec, 50.0, -2.0))
	t.check(round_trip.distance_to(Vector2(50.0, -2.0)) < 0.01, "path coordinates go both ways, on a bend too (%s)" % round_trip)
	var course := Hazard.make(HOLE) as GolfFu
	var room := Rules.GONG_BALL_RADIUS * 2.0
	var ok := course.on_floor(spec["tee"], 0.0, 2.0) and course.on_floor(spec["cup"], 0.0, 2.0)
	for o: Vector3 in spec["bumpers"]:
		ok = ok and course.on_floor(Vector2(o.x, o.y), 0.0, o.z + room)
	for r: Vector4 in spec["risers"]:
		ok = ok and course.on_floor(Vector2(r.x, r.y), 0.0, r.z + room)
	for slider: Array in spec["sliders"]:
		for end: Vector2 in [slider[0], slider[1]]:
			ok = ok and course.on_floor(end, 0.0, float(slider[2]) + 2.0)
	for zone: Vector3 in spec["lost"]:
		ok = ok and course.on_floor(Vector2(zone.x, zone.y), 0.0, zone.z)
	t.check(ok and (spec["risers"] as Array).size() == 1 and (spec["sliders"] as Array).size() == 1,
		"tee, cup and every piece placed along the path lie on the fairway")
	t.check(GolfFu.in_sand(spec, GolfFu.path_point(spec, 50.0, -2.0)) and not GolfFu.in_sand(spec, GolfFu.path_point(spec, 50.0, 1.0)),
		"a bunker placed along the path bends with it")
	var m: Vector4 = (spec["mounds"] as Array).back()
	t.check(GolfFu.terrain_at(spec, Vector2(m.x, m.y)) > GolfFu.path_height(spec, 30.0).x + 0.35, "a mound placed along the path rises there")
	t.check(not GolfFu.course("bamboo_bend").has("mounds") and GolfFu.course("bamboo_bend")["bumpers"] == Rules.GOLF_FU_COURSES["bamboo_bend"]["bumpers"],
		"a hole with no path furniture plays on its own lists unchanged")
	t.done()


## The rail holds the ball at the fairway's own width, wide or narrow.
func test_the_rail_follows_the_width() -> void:
	var spec := _spec()
	for at_s: float in [8.0, 60.0]:
		var spot := GolfFu.path_point(spec, at_s, 0.0)
		var s := _round_at(spot)
		var course := s.hazard as GolfFu
		var ball := course.ball_for(1)
		var d: Vector2 = GolfFu.path_at(spec, at_s)[1]
		var right := Vector2(-d.y, d.x)
		ball.vel = Vector3(right.x, 0, right.y) * 12.0
		var furthest := -INF
		for i in ceili(1.0 / Rules.DT):
			s.step({})
			furthest = maxf(furthest, -GolfFu.edge_room(spec, Vector2(ball.pos.x, ball.pos.z)))
		t.check(furthest <= -Rules.GONG_BALL_RADIUS + 0.001 and not course.is_lost(1),
			"%.0f m along: the ball comes off the rail at the half-width there (%.2f m)" % [at_s, GolfFu.width_at(spec, at_s)])
	t.done()


## A rail-less stretch: the ball rolls off into the void, and is back where it
## was struck from GOLF_FU_DUNK_TIME later, still, a stroke more.
func test_a_ball_off_a_rail_less_stretch_dunks_back() -> void:
	var spec := _spec()
	var spot := GolfFu.path_point(spec, 30.0, -1.0)
	var s := _round_at(spot)
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	course.stroke(1)  # struck from here
	var before := int(course.strokes[1])
	var d: Vector2 = GolfFu.path_at(spec, 30.0)[1]
	var left := -Vector2(-d.y, d.x)
	ball.vel = Vector3(left.x, 0, left.y) * 10.0
	var lost_at := -1
	var back_at := -1
	var dunk := {}
	var struck_while_lost := false
	for i in ceili(3.0 / Rules.DT):
		s.events.clear()
		s.step({})
		for ev: Dictionary in s.events:
			if ev["t"] == "golf_fu_dunk":
				dunk = ev
				lost_at = i
			if ev["t"] == "golf_fu_return":
				back_at = i
		if course.is_lost(1) and ball in s._combat_targets(s.fighters[1] as Fighter):
			struck_while_lost = true
		if back_at >= 0:
			break
	t.check(lost_at >= 0 and bool(dunk.get("void", false)), "the ball rolls off the open edge and is lost (%s)" % dunk)
	t.check(not struck_while_lost, "a lost ball cannot be struck")
	t.check(back_at >= 0 and absf((back_at - lost_at) * Rules.DT - Rules.GOLF_FU_DUNK_TIME) < Rules.DT * 1.5,
		"it comes back GOLF_FU_DUNK_TIME later (%.2f s)" % ((back_at - lost_at) * Rules.DT))
	t.check(Vector2(ball.pos.x, ball.pos.z).distance_to(spot) < 0.01 and ball.vel.is_zero_approx() and is_zero_approx(ball.pos.y),
		"on the spot it was struck from, standing still (%s)" % ball.pos)
	t.check(int(course.strokes[1]) == before + Rules.GOLF_FU_DUNK_STROKES, "and the count shows the Dunk")
	# The same stretch's other side keeps its rail.
	var s2 := _round_at(spot)
	var course2 := s2.hazard as GolfFu
	var ball2 := course2.ball_for(1)
	ball2.vel = Vector3(-left.x, 0, -left.y) * 10.0
	var lost := false
	for i in ceili(1.5 / Rules.DT):
		s2.step({})
		lost = lost or course2.is_lost(1)
	t.check(not lost and course2.on_floor(Vector2(ball2.pos.x, ball2.pos.z), 0.0), "across the way the rail still holds it")
	t.done()


func test_a_ball_in_a_lost_ball_zone_dunks_back() -> void:
	var spec := _spec()
	var zone: Vector3 = (spec["lost"] as Array).back()
	var spot := GolfFu.path_point(spec, 86.0, -1.5)
	var s := _round_at(spot)
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	course.stroke(1)
	var toward := spot.direction_to(Vector2(zone.x, zone.y))
	ball.vel = Vector3(toward.x, 0, toward.y) * 7.0
	var dunk := {}
	var back := false
	for i in ceili(3.0 / Rules.DT):
		s.events.clear()
		s.step({})
		for ev: Dictionary in s.events:
			if ev["t"] == "golf_fu_dunk":
				dunk = ev
			back = back or ev["t"] == "golf_fu_return"
		if back:
			break
	t.check(not dunk.is_empty() and not bool(dunk["void"]), "the ball rolls into the pool and is lost (%s)" % dunk)
	t.check(back and Vector2(ball.pos.x, ball.pos.z).distance_to(spot) < 0.01 and ball.vel.is_zero_approx(),
		"and comes back to where it was struck from, still")
	t.done()


## A strike spot off the floor (the ball struck in the air over the void, or
## in a pool) is never a return spot.
func test_only_a_strike_on_the_floor_sets_the_return_spot() -> void:
	var spec := _spec()
	var spot := GolfFu.path_point(spec, 10.0, 0.0)
	var s := _round_at(spot)
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	course.stroke(1)
	var gap_spot := GolfFu.path_point(spec, 30.0, -12.0)
	ball.pos = Vector3(gap_spot.x, 1.0, gap_spot.y)
	course.stroke(1)
	t.check((course.struck_from[1] as Vector2).is_equal_approx(spot), "struck over the void, it still comes back to %s" % spot)
	t.done()


## Real strikes knock golfers off one leg toward the next: whether they fly
## clean over it or touch down there mid-Knockback and skid off, each comes
## back on the leg it was struck on, never down (or back up) the path.
func test_knocked_across_to_another_leg_comes_back_on_its_own() -> void:
	var touched := 0
	var cases := 0
	var worst := 0.0
	var detail := ""
	for hole: String in ["serpent_switchback", "pagoda_spiral"]:
		var spec := GolfFu.course(hole)
		for along: float in ([29.0, 32.0, 35.0, 38.0] if hole == "serpent_switchback" else [2.0, 5.0, 8.0, 11.0]):
			for victim: String in ["mouse", "tiger", "elephant"]:
				for charge: float in [0.4, 0.7, 1.0]:
					for drained: bool in [false, true]:
						var r := _knock_toward_next_leg(spec, hole, along, victim, charge, drained)
						if r.is_empty():
							continue
						cases += 1
						touched += int(r["touched"])
						var off := absf(float(r["back"]) - along)
						if off > worst:
							worst = off
							detail = "%s %s at %.0f m, charge %.1f%s: back at %.1f m" % [hole, victim, along, charge,
								" drained" if drained else "", float(r["back"])]
	t.check(cases >= 20, "real strikes ring golfers out toward another leg (%d Ring-outs)" % cases)
	t.check(touched >= 1, "some of them touch down on the other leg mid-Knockback first (%d)" % touched)
	t.check(worst < 8.0, "every one comes back within 8 m along the path of where it stood (worst %.1f m: %s)" % [worst, detail])
	t.done()


## An elephant strikes `victim` standing 0.7 m inside the edge at `along` m,
## toward the nearest point of another leg. {} if it is not rung out; else
## where along the path it came back, and whether it touched down on the
## other leg on the way.
func _knock_toward_next_leg(spec: Dictionary, hole: String, along: float, victim: String, charge: float,
		drained: bool) -> Dictionary:
	var length := GolfFu.path_length(spec)
	var here: Vector2 = GolfFu.path_at(spec, along)[0]
	var target := Vector2.INF
	var k := 0.0
	while k <= length:
		var p: Vector2 = GolfFu.path_at(spec, k)[0]
		if absf(k - along) > 30.0 and (is_inf(target.x) or p.distance_to(here) < target.distance_to(here)):
			target = p
		k += 0.5
	var dir := here.direction_to(target)
	var d: Vector2 = GolfFu.path_at(spec, along)[1]
	var right := Vector2(-d.y, d.x)
	var side := signf(dir.dot(right))
	var stand := GolfFu.path_point(spec, along, side * (GolfFu.width_at(spec, along) - 0.7))
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "elephant"}, {"id": 2, "animal": victim}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var f: Fighter = s.fighters[2]
	f.pos = Vector3(stand.x, 0, stand.y)
	for i in 10:
		s.step({})
	var striker: Fighter = s.fighters[1]
	if drained:
		f.balance = 0.0
	s._strike(striker, f, dir, charge, striker.stat("power"), 1.0, 1.0, false)
	var touched := false
	var fell := false
	for i in ceili(10.0 / Rules.DT):
		s.step({})
		var g: Fighter = s.fighters[2]
		var at := Vector2(g.pos.x, g.pos.z)
		if not fell and absf(g.pos.y) < 0.001 and (s.hazard as GolfFu).on_floor(at, 0.0) \
				and absf(float(GolfFu.path_nearest(spec, at)[1]) - along) > 20.0:
			touched = true
		fell = fell or s.ringout_times.has(2)
		if fell and not s.ringout_times.has(2):
			return {"back": float(GolfFu.path_nearest(spec, at)[1]), "touched": touched}
	return {}


## Knocked from the middle of the fairway (not a Smash), it slides over its
## own floor and off the edge: it comes back by that edge. Smashed from there,
## it comes back where it was Smashed (a Smash never moves anyone).
func test_a_golfer_knocked_off_from_mid_fairway_comes_back_by_the_edge() -> void:
	var spec := _spec()
	var d: Vector2 = GolfFu.path_at(spec, 30.0)[1]
	var left := -Vector2(-d.y, d.x)  # toward the rail-less inside edge
	var middle := GolfFu.path_point(spec, 30.0, 0.0)
	for smash: bool in [false, true]:
		var s := _round_at(GolfFu.path_point(spec, 4.0, 0.0), 2)
		var f: Fighter = s.fighters[2]
		f.pos = Vector3(middle.x, 0, middle.y)
		s.step({})
		f.balance = 0.0 if smash else 1.0  # all but empty: the hardest knock short of a Smash
		f.apply_hit(left, 1.0, 3.0)
		var fell := false
		for i in ceili(8.0 / Rules.DT):
			s.step({})
			fell = fell or s.ringout_times.has(2)
			if fell and not s.ringout_times.has(2):
				break
		var back: Fighter = s.fighters[2]
		var pc := GolfFu.path_coords(spec, Vector2(back.pos.x, back.pos.z))
		var inset := GolfFu.width_at(spec, pc.x) - back.stat("radius") - Rules.GOLF_FU_RESPAWN_EDGE
		if smash:
			var far := Vector2(back.pos.x, back.pos.z).distance_to(middle)
			t.check(fell and back.is_in() and far < 1.0,
				"Smashed, it comes back where it was Smashed (%.1f m off)" % far)
		else:
			t.check(fell and back.is_in() and pc.y < -inset + 0.3 and absf(pc.x - 30.0) < 3.0,
				"knocked off, it comes back by the edge it slid off (%.1f m across, the edge's inset is %.1f), not mid-fairway" % [pc.y, -inset])
	t.done()


## Bots alone on the test hole, past its open stretch and its pool: each
## holes out, steering clear of the pool rather than putting into it again
## and again, and never walks off.
func test_bots_hole_out_on_the_test_hole_past_the_pool() -> void:
	for animal: String in ["duck", "tiger", "elephant", "mouse"]:
		for seed_value: int in [1]:  # bots alone play the same whatever the seed
			var s := RoundSim.new()
			s.setup([{"id": 1, "animal": animal}], HOLE)
			s.phase = RoundSim.Phase.FIGHT
			var course := s.hazard as GolfFu
			var brain := BotBrain.new(seed_value)
			var fell := false
			var dunks := 0
			var ticks := 0
			for i in ceili(180.0 / Rules.DT):
				s.events.clear()
				s.step({1: brain.think_in_sim(s, 1)})
				for ev: Dictionary in s.events:
					if ev["t"] == "golf_fu_dunk":
						dunks += 1
				fell = fell or s.ringout_times.has(1)
				ticks = i
				if s.phase != RoundSim.Phase.FIGHT:
					break
			t.check(course.holed and dunks <= 3 and not fell,
				"%s bot (seed %d): holes out in %.0f s with %d Dunks, never walking off" % [animal, seed_value, ticks * Rules.DT, dunks])
	t.done()


## A ball at rest behind the pool, the straight line to the cup across it:
## the bot plays round it, not into it again and again.
func test_a_bot_plays_round_the_pool() -> void:
	var spec := _spec()
	for animal: String in ["duck", "tiger", "elephant", "mouse"]:
		var behind := GolfFu.path_point(spec, 81.0, 3.5)
		var s := _round_at(behind)
		var g := Fighter.new()
		g.id = 1
		g.set_animal(animal)
		g.pos = Vector3(behind.x + 2.0, 0, behind.y)
		s.fighters[1] = g
		var course := s.hazard as GolfFu
		var brain := BotBrain.new(2)
		var dunks := 0
		for i in ceili(90.0 / Rules.DT):
			s.events.clear()
			s.step({1: brain.think_in_sim(s, 1)})
			for ev: Dictionary in s.events:
				if ev["t"] == "golf_fu_dunk":
					dunks += 1
			if s.phase != RoundSim.Phase.FIGHT:
				break
		t.check(course.holed and dunks <= 1, "%s bot: holes out from behind the pool with %d Dunks" % [animal, dunks])
	t.done()


## Three bots together on the test hole: no Dunk loop, and someone holes out.
func test_three_bots_together_on_the_test_hole() -> void:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "duck"}, {"id": 2, "animal": "rabbit"}, {"id": 3, "animal": "panda"}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brains := {1: BotBrain.new(3), 2: BotBrain.new(4), 3: BotBrain.new(6)}
	var dunks := 0
	for i in ceili(180.0 / Rules.DT):
		var frames := {}
		for id: int in brains:
			frames[id] = (brains[id] as BotBrain).think_in_sim(s, id)
		s.events.clear()
		s.step(frames)
		for ev: Dictionary in s.events:
			if ev["t"] == "golf_fu_dunk":
				dunks += 1
		if s.phase != RoundSim.Phase.FIGHT:
			break
	t.check(course.holed and dunks <= 6, "someone holes out (%s), with %d Dunks among three" % [course.holed, dunks])
	t.done()


## A ball comes back from a Dunk where a Riser now stands up, or a Slider
## rolls: it is set down clear of it, still on the fairway.
func test_a_dunked_ball_comes_back_clear_of_a_riser_or_slider() -> void:
	var spec := _spec()
	var riser: Vector4 = (spec["risers"] as Array).back()
	var slider: Array = (spec["sliders"] as Array).back()
	for which: String in ["riser", "slider"]:
		var s := _round_at(GolfFu.path_point(spec, 30.0, -1.0))
		var course := s.hazard as GolfFu
		var ball := course.ball_for(1)
		# Lost now, to come back when the Riser is fully up (or the Slider at
		# the spot it was struck from).
		var back_at := 0.0
		var spot := Vector2(riser.x, riser.y)
		if which == "riser":
			back_at = Rules.GOLF_FU_RISER_RISE + 0.5 - riser.w
		else:
			back_at = 1.0
			spot = GolfFu.slider_at(slider, back_at)
		s.fight_time = back_at - Rules.GOLF_FU_DUNK_TIME
		course.struck_from[1] = spot
		course._dunk(s, 1, ball, true)
		for i in ceili(Rules.GOLF_FU_DUNK_TIME / Rules.DT) + 1:
			s.step({})
		var at := Vector2(ball.pos.x, ball.pos.z)
		var inside := false
		for solid: Array in course.solids(course.clock):
			if float(solid[2]) > 0.5 and at.distance_to(solid[0] as Vector2) < float(solid[1]) + Rules.GONG_BALL_RADIUS - 0.05:
				inside = true
		t.check(not course.is_lost(1) and not inside and course.on_floor(at, 0.0),
			"back clear of the %s, on the fairway (%s)" % [which, at])
	t.done()


## Past the end of a rail-less stretch the rail starts again: a ball already
## out over the void beside it is not pulled back in by it.
func test_a_ball_beyond_an_open_edge_is_not_pulled_back_by_the_next_rail() -> void:
	var spec := _spec()
	var w := GolfFu.width_at(spec, 37.0)
	var out := GolfFu.path_point(spec, 37.0, -(w + 0.3))
	var s := _round_at(GolfFu.path_point(spec, 20.0, 0.0))
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	ball.pos = Vector3(out.x, 0.0, out.y)
	var d: Vector2 = GolfFu.path_at(spec, 37.0)[1]
	ball.vel = Vector3(d.x, 0, d.y) * 8.0  # along the edge, on toward the railed stretch
	var back_on := false
	var lost := false
	for i in ceili(1.0 / Rules.DT):
		s.step({})
		lost = lost or course.is_lost(1)
		if not lost and course.on_floor(Vector2(ball.pos.x, ball.pos.z), 0.0):
			back_on = true
	t.check(lost and not back_on, "it drops into the void and is a Dunk, never snapped back onto the fairway")
	t.done()


## Riding off a Riser or rolling on: footing is taken only on its feet.
func test_footing_waits_until_the_golfer_stands() -> void:
	var spec := _spec()
	var s := _round_at(GolfFu.path_point(spec, 4.0, 0.0), 2)
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[2]
	var first := GolfFu.path_point(spec, 10.0, 0.0)
	f.pos = Vector3(first.x, 0, first.y)
	for i in ceili(Rules.GOLF_FU_FOOTING_STAND / Rules.DT) + 1:
		s.step({})
	t.check((course.footing[2] as Vector2).distance_to(first) < 0.05, "stood a moment, that is its footing")
	# Knocked away across the void (it left the floor) and back down on the
	# same Leg, skidding in Knockback: that landing closes the flight (a
	# Ring-out only for another Leg, GOLF_FU_SKIP_GUARD), so it is footing.
	var second := GolfFu.path_point(spec, 14.0, 0.0)
	course._left_floor[2] = true
	course._stood.erase(2)
	f.pos = Vector3(second.x, 0, second.y)
	f._enter(Fighter.State.KNOCKBACK)
	f.vel = Vector3(1, 0, 0)
	s.step({})
	t.check(not course._left_floor.has(2) and (course.footing[2] as Vector2).distance_to(Vector2(f.pos.x, f.pos.z)) < 0.1,
		"coming down on the same Leg after leaving the floor closes the flight: its footing is there")
	t.done()


func test_return_spot_steps_out_of_a_lost_ball_zone() -> void:
	var spec := _spec()
	var s := _round_at(GolfFu.path_point(spec, 4.0, 0.0), 2)
	var course := s.hazard as GolfFu
	var zone: Vector3 = (spec["lost"] as Array).back()
	course.footing[2] = Vector2(zone.x, zone.y)
	var spot := course.return_spot(2, 0.6)
	var at := Vector2(spot.x, spot.z)
	t.check(not GolfFu.in_lost(spec, at) and course.on_floor(at, 0.0, 0.6), "never back in a pool (%s)" % at)
	t.done()


## Client prediction (ADR 0003) on the tapers and the rail-less stretch.
func test_prediction_replay_on_the_test_hole() -> void:
	var inputs := t.random_inputs(150, 41)
	var spec := _spec()
	for at_s: float in [6.0, 30.0, 58.0, 88.0]:
		var at := GolfFu.path_point(spec, at_s, -1.0)
		var server := t.fighter("light", Vector3(at.x, 0, at.y))
		var hz := Hazard.make(HOLE)
		var snapshot: Array = []
		var push := -((GolfFu.path_at(spec, at_s)[1] as Vector2).orthogonal())
		for i in inputs.size():
			if i == 70:
				server.apply_hit(push, 1.0, 1.0)
			server.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, hz)
			if i == 59:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(HOLE)
		client_hz.apply_array(hz.to_array())
		for i in range(60, inputs.size()):
			if i == 70:
				client.apply_hit(push, 1.0, 1.0)
			client.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%.0f m along: replayed state equals the server's" % at_s)
	t.done()


func test_the_room_picks_one_hole_or_the_full_course() -> void:
	t.check(Rules.clean_hole("nonsense") == Rules.GOLF_FU_FULL_COURSE and Rules.clean_hole("pagoda_spiral") == "pagoda_spiral",
		"a hole choice is a hole or the full course")
	var room := Room.new("HOLES")
	room.add_player(1, "Solo", "tiger")
	room.set_mode(Rules.MODE_GOLF_FU)
	t.check(room.hole_choice == Rules.GOLF_FU_FULL_COURSE, "a Room starts on the full course")
	room.set_hole("pagoda_spiral")
	t.check(room.hole_choice == "pagoda_spiral", "and can pick one hole")
	t.check(room.start_match().is_empty(), "the match starts")
	var game := room.session.match_sim
	t.check(game.sim.hazard.arena_id == "pagoda_spiral" and game.hole_count() == 1, "it plays that hole")
	var peer := Room.match_from({"entries": [{"id": 1, "animal": "tiger"}], "arena": room.arena_choice, "twists": false,
		"teams": false, "seed": 5, "mode": Rules.MODE_GOLF_FU, "hole": "pagoda_spiral"})
	t.check(peer.one_hole == "pagoda_spiral" and peer.sim.hazard.arena_id == "pagoda_spiral", "every peer builds the same one-hole match")
	game.sim.phase = RoundSim.Phase.FIGHT
	var course := game.sim.hazard as GolfFu
	var cup: Vector2 = course.layout()["cup"]
	course.stroke(1)
	var ball := course.ball_for(1)
	ball.pos = Vector3(cup.x - 0.7, 0, cup.y)
	ball.vel = Vector3(5, 0, 0)
	for tick in ceili(Rules.ROUND_OVER_TIME / Rules.DT) + 2:
		game.step({})
	t.check(game.match_winner == 1 and game.course_scores == {1: 1}, "and the match is over after it (%s)" % [game.course_scores])
	var other := Room.new("TESTS")
	other.add_player(1, "Solo", "tiger")
	other.set_mode(Rules.MODE_GOLF_FU)
	other.set_hole("nonsense")
	t.check(other.hole_choice == Rules.GOLF_FU_FULL_COURSE, "a made-up hole is the full course")
	other.set_hole(HOLE)
	t.check(other.hole_choice == Rules.GOLF_FU_FULL_COURSE, "a test hole is refused on an ordinary host")
	Rules.test_holes = true
	other.set_hole(HOLE)
	Rules.test_holes = false
	t.check(other.hole_choice == HOLE, "and taken on a --test-holes host")
	other.set_hole("bamboo_bend")
	other.start_match()
	other.set_hole("pagoda_spiral")
	t.check(other.hole_choice == "bamboo_bend", "the choice is locked during a Match")
	var full := MatchSim.new()
	full.setup([{"id": 1, "animal": "tiger"}], "dojo", false, false, 3, false, 1, false, true)
	t.check(full.one_hole == "" and full.hole_count() == Rules.GOLF_FU_COURSES.size(), "without a choice it is the full course")
	t.done()
