extends RefCounted
## Golf-Fu's winding holes (a course with a "path"): the floor, height and
## rails follow a centreline of straights and arcs; fighters' edge play,
## bots, tees, respawns follow the path.

var t: RuleTests

## Plain winding test holes for the engine's checks (Rules.golf_fu_hole):
## the test hole's U and a gimmick family's narrow 70 m Leg and bend.
const WINDING := ["proving_ground", "test_rice"]
## The redesigned course's holes (docs/golf-fu-course.md) built so far: they
## wind too, with their own shape checks in test_golf_fu_<hole>.gd (their
## Legs may run 20 m apart, as Lantern Banks' hairpin does).
const COURSE_HOLES := ["lantern_banks", "bell_temple", "waterfall_run"]


func _winding() -> Array[String]:
	var out: Array[String] = []
	for id: String in Rules.GOLF_FU_COURSES:
		if GolfFu.winds(Rules.GOLF_FU_COURSES[id]):
			out.append(id)
	return out


func test_every_course_hole_winds() -> void:
	t.check(str(_winding()) == str(Rules.GOLF_FU_COURSES.keys()), "every hole of the course winds (%s)" % [_winding()])
	for id: String in COURSE_HOLES:
		var spec: Dictionary = Rules.GOLF_FU_COURSES[id]
		var shape := GolfFu._shape(spec)
		var resolved := GolfFuPath.course(id)
		var tightest := INF  # the least room an arc leaves past the fairway's half-width there
		for piece: Array in shape["pieces"]:
			if int(piece[0]) == 1 and absf(float(piece[4])) > 0.01:
				var s0 := float(piece[5])
				var widest := 0.0
				for k in 5:
					widest = maxf(widest, GolfFuPath.width_at(resolved, s0 + float(piece[6]) * k / 4.0))
				tightest = minf(tightest, float(piece[2]) - widest)
		t.check(tightest > 0.5,
			"%s: every bend's arc is wider than the fairway's half-width there (tightest by %.1f m), so each spot has one nearest centreline point" % [id, tightest])
		t.check((spec["heights"] as Array).size() == (spec["path"] as Array).size(), "%s: one height per waypoint" % id)
		var climb := 0.0
		for h: float in spec["heights"]:
			climb = maxf(climb, h)
		t.check(climb >= 2.0, "%s goes up and down (%.1f m at its highest)" % [id, climb])
	t.done()


## Every course's floor sampled on a grid: next to each other on the floor,
## the ground never steps (no jump where the nearest stretch of path changes),
## and the slope balls roll on matches the height they are drawn at.
func test_every_course_floor_is_one_smooth_heightfield() -> void:
	var step := 0.2
	for id: String in Rules.GOLF_FU_COURSES:
		var course := Hazard.make(id) as GolfFu
		# The resolved hole: its Bridges and courtyard discs are floor too.
		var spec: Dictionary = course.layout()
		var winding := GolfFu.winds(spec)
		var lo := -Rules.GOLF_FU_HALF
		var hi := Rules.GOLF_FU_HALF
		if winding:
			lo = Vector2(INF, INF)
			hi = -lo
			for p: Vector2 in spec["path"]:
				lo = lo.min(p - Vector2.ONE * GolfFu.widest(spec))
				hi = hi.max(p + Vector2.ONE * GolfFu.widest(spec))
		# Steepest allowed between neighbours: a strip course's kicker, or a
		# winding hole's gentlest-to-play ramps and bends.
		var steepest := 3.5 if not winding else 0.6
		var worst := 0.0
		var worst_at := Vector2.ZERO
		var slope_off := 0.0
		var slope_at := Vector2.ZERO
		var x := lo.x
		while x <= hi.x:
			var z := lo.y
			while z <= hi.y:
				var at := Vector2(x, z)
				if course.on_floor(at, 0.0):
					var h := GolfFu.terrain_at(spec, at)
					for n: Vector2 in [Vector2(step, 0), Vector2(0, step)]:
						if course.on_floor(at + n, 0.0):
							var rise := absf(GolfFu.terrain_at(spec, at + n) - h) / step
							if rise > worst:
								worst = rise
								worst_at = at
					# (Where a piece meets the band, its mouth is a kink by design,
					# GolfFuFloor.slope: no slope is defined right on the seam.)
					var e := 0.01
					var seam := false
					for n: Vector2 in [Vector2(e, 0), Vector2(-e, 0), Vector2(0, e), Vector2(0, -e)]:
						seam = seam or GolfFuFloor.piece_under(course, spec, at + n) != GolfFuFloor.piece_under(course, spec, at)
					if winding and not seam and course.on_floor(at, 0.0, 0.05):
						var fd := Vector2(GolfFu.terrain_at(spec, at + Vector2(e, 0)) - GolfFu.terrain_at(spec, at - Vector2(e, 0)),
							GolfFu.terrain_at(spec, at + Vector2(0, e)) - GolfFu.terrain_at(spec, at - Vector2(0, e))) / (2.0 * e)
						var off := fd.distance_to(GolfFu.terrain_slope(spec, at))
						if off > slope_off:
							slope_off = off
							slope_at = at
				z += step
			x += step
		t.check(worst <= steepest, "%s: neighbouring floor never steps (steepest %.2f per m at %s)" % [id, worst, worst_at])
		if winding:
			t.check(slope_off < 0.05, "%s: the slope balls feel is the drawn ground's (off by %.3f at %s)" % [id, slope_off, slope_at])
	t.done()


## Two stretches of a winding hole come near each other only where they are
## near along the path too: past a bend, legs stay GOLF_FU_LEG_GAP apart,
## further than any fighter's Swing or Combo hit reaches.
func test_legs_of_a_winding_hole_are_out_of_swing_reach() -> void:
	# A Swing (RoundSim._swing) or Combo hit (RoundSim._combo) lands on a
	# fighter whose centre is within its reach plus that fighter's radius of
	# the striker's centre. The striker stands on its leg (centre inside the
	# rail); the target at worst hangs just past the other leg's ledge.
	var reach := 0.0
	var widest := 0.0
	for animal: String in Rules.ANIMALS:
		var f := Fighter.new()
		f.set_animal(animal)
		reach = maxf(reach, f.stat("reach") * Rules.SPIN_REACH_MULT)  # trait included
		for n in range(1, Rules.combo_hits(animal) + 1):
			var hit := Rules.combo_hit(animal, n)
			reach = maxf(reach, float(hit["range"]) + float(hit.get("step", 0.0)))
		widest = maxf(widest, f.stat("radius"))
	var furthest := reach + widest + 0.01  # 0.01: Fighter's ledge hang gap
	t.check(Rules.GOLF_FU_LEG_GAP > furthest + 0.5,
		"the gap between legs (%.1f m) is well over the furthest a Swing or Combo hit lands (%.2f m)" % [Rules.GOLF_FU_LEG_GAP, furthest])
	for id: String in WINDING:
		var spec: Dictionary = Rules.golf_fu_hole(id)
		var near := 2.0 * GolfFu.widest(spec) + Rules.GOLF_FU_LEG_GAP
		var length := GolfFu.path_length(spec)
		var points: Array[Vector2] = []
		var s := 0.0
		while s <= length:
			points.append(GolfFu.path_at(spec, s)[0])
			s += 0.5
		var closest := INF
		for i in points.size():
			for j in range(i + 1, points.size()):
				var d := points[i].distance_to(points[j])
				if d < near and (j - i) * 0.5 > d * PI * 0.5 + 0.01:
					closest = minf(closest, d)
		t.check(is_inf(closest), "%s: separate legs never come within %.1f m (closest %.1f)" % [id, near, closest])
	t.done()


func test_winding_holes_keep_their_furniture_on_the_fairway() -> void:
	var ball := Rules.GONG_BALL_RADIUS * 2.0
	for id: String in WINDING:  # (the course holes: their own shape checks)
		var course := Hazard.make(id) as GolfFu
		# The resolved hole: its Bridges and courtyard discs are floor too.
		var spec: Dictionary = course.layout()
		var ok := course.on_floor(spec["tee"], 0.0, 2.0) and course.on_floor(spec["cup"], 0.0, 2.0)
		for o: Vector3 in spec["bumpers"]:
			ok = ok and course.on_floor(Vector2(o.x, o.y), 0.0, o.z + ball)
		for r: Vector4 in spec["risers"]:
			ok = ok and course.on_floor(Vector2(r.x, r.y), 0.0, r.z + ball)
		for slider: Array in spec["sliders"]:
			for end: Vector2 in [slider[0], slider[1]]:
				ok = ok and course.on_floor(end, 0.0, float(slider[2]) + 2.0)
		for sand: Rect2 in spec["sand"]:
			for corner: Vector2 in [sand.position, sand.end, Vector2(sand.position.x, sand.end.y), Vector2(sand.end.x, sand.position.y)]:
				ok = ok and course.on_floor(corner, 0.0, 0.3)
		t.check(ok, "%s: tee, cup, bumpers, Risers, Sliders and sand lie on the fairway with room for a ball past them" % id)
	t.done()


func test_winding_tee_lines_up_across_the_path() -> void:
	for id: String in Rules.GOLF_FU_COURSES:
		var s := RoundSim.new()
		var entries: Array = []
		for k in Rules.MAX_PLAYERS:
			entries.append({"id": k + 1, "animal": ["tiger", "panda", "elephant", "mouse"][k]})
		s.setup(entries, id)
		var course := s.hazard as GolfFu
		var spec := course.layout()
		var ahead := course.heading_at(spec["tee"])
		var ok := true
		for k: int in s.fighters:
			var f: Fighter = s.fighters[k]
			var b := course.ball_for(k)
			var at := Vector2(b.pos.x, b.pos.z)
			ok = ok and course.on_floor(at, 0.0, Rules.GOLF_FU_TEE_RAIL - 0.01) \
				and f.over_arena(s.arena_radius, course) and f.facing.dot(ahead) > 0.99 \
				and Vector2(f.pos.x, f.pos.z).distance_to(at) < 3.0
			for j: int in s.fighters:
				if j != k:
					ok = ok and f.pos.distance_to((s.fighters[j] as Fighter).pos) > f.stat("radius") * 2.0
		t.check(ok, "%s: four balls tee off across the fairway inside the rails, each fighter behind its own, facing down the path" % id)
	t.done()


func test_a_ball_banks_off_the_outside_of_a_bend() -> void:
	# test_rice: a Leg along +x to a bend at (30, 0), then on toward -z.
	var s := _course_at("test_rice", 0.0, Vector2(20, -1))
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	ball.vel = Vector3(14, 0, 4)  # straight on, into the outside of the bend
	var left := false
	var bounced := false
	for i in ceili(2.0 / Rules.DT):
		s.step({})
		var at := Vector2(ball.pos.x, ball.pos.z)
		left = left or GolfFu.path_distance(course.layout(), at) > GolfFu.widest(course.layout()) - Rules.GONG_BALL_RADIUS + 0.001
		bounced = bounced or ball.vel.z < 0.0
	t.check(not left, "the ball never crosses the rail")
	t.check(bounced and ball.pos.z < 0.0, "it comes off the curved rail round the bend (now at %s)" % ball.pos)
	t.done()


func test_balls_stay_on_winding_holes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for id: String in ["test_rice", "jade_pavilion"]:  # (railed all round)
		var spec: Dictionary = GolfFu.course(id)
		var s := _course_at(id, 0.0, spec["tee"])
		var course := s.hazard as GolfFu
		var ball := course.ball_for(1)
		var off := 0
		for shot in 40:
			var dir := Vector2.from_angle(rng.randf() * TAU)
			ball.vel = Vector3(dir.x, 0, dir.y) * rng.randf_range(4.0, 22.0)
			ball.vel.y = rng.randf_range(0.0, 6.0)
			for i in 45:
				s.step({})
				if not course.on_floor(Vector2(ball.pos.x, ball.pos.z), 0.0, Rules.GONG_BALL_RADIUS - 0.01):
					off += 1
			if s.phase != RoundSim.Phase.FIGHT:
				break
		t.check(off == 0, "%s: forty wild shots, the ball never leaves the fairway (%d ticks off)" % [id, off])
	t.done()


## A bend's inside: a fighter knocked off there recovers back to the path it
## fell from, not toward the middle of the course (the void). test_rice: the
## first Leg runs along z 0 (+x), the second down x 30 (-z); the void between
## them is on the first Leg's -z side and the second's -x side.
func test_recovery_and_ledge_on_a_winding_hole_head_back_to_the_path() -> void:
	var s := _course_at("test_rice", 0.0, Vector2(-30, 0))
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	var spec := course.layout()
	var w := GolfFu.widest(spec)
	var edge := Vector2(-10, -w - 0.6)  # just off the first Leg's inner rail
	# It went off that edge: its footing is the spot it left (GolfFu.recovery_heading).
	var left_from := Vector2(-10, -w + 0.5)
	course.footing[1] = left_from
	course._footing_s[1] = float(GolfFu.path_nearest(spec, left_from)[1])
	f.pos = Vector3(edge.x, 0.4, edge.y)
	f.vel = Vector3(0, 1.0, -3.0)
	f._enter(Fighter.State.KNOCKBACK)
	f.state_time = Rules.RECOVERY_HITSTUN
	var press := InputFrame.new()
	press.dodge = true
	f.step(press, Rules.DT, s.arena_radius, course)
	t.check(f.recovery_time >= 0.0 and f.vel.z > 0.0 and absf(f.vel.x) < 0.01,
		"the Recovery heads straight back to the near leg (vel %s), not toward the course's middle" % f.vel)
	var landed := false
	for i in ceili(2.0 / Rules.DT):
		f.step(InputFrame.new(), Rules.DT, s.arena_radius, course)
		if f.state == Fighter.State.LEDGE or (f.is_in() and f.state == Fighter.State.NORMAL):
			landed = true
			break
	t.check(landed and f.pos.z > -w - 0.5, "it gets back to the leg (%s, state %d)" % [f.pos, f.state])
	# Below the floor's level and moving in under it: it catches the rail at
	# its nearest point and climbs back up onto the path.
	var g := Fighter.new()
	g.set_animal("tiger")
	g.pos = Vector3(30.0 - w + 0.2, -0.3, -20.0)  # under the second Leg's inner rail
	g.vel = Vector3(2.0, -1, 0)
	g._enter(Fighter.State.KNOCKBACK)
	g.recovery_time = 0.0
	g.step(InputFrame.new(), Rules.DT, s.arena_radius, course)
	t.check(g.state == Fighter.State.LEDGE and is_equal_approx(g.pos.x, 30.0 - w - 0.01)
		and g.facing.dot(Vector2(1, 0)) > 0.99, "it hangs on the rail it swam under, facing the path (%s)" % g.pos)
	g.step(InputFrame.new(), Rules.DT, s.arena_radius, course)
	g.step(press, Rules.DT, s.arena_radius, course)
	t.check(g.state == Fighter.State.NORMAL and g.over_arena(s.arena_radius, course), "and climbs up onto the second Leg (%s)" % g.pos)
	t.done()


## A tee too narrow for the whole line: three or four golfers stand in two
## rows, every pair (also across the rows) still just out of each other's reach.
func test_a_narrow_tee_starts_three_or_four_in_two_rows() -> void:
	for id: String in ["test_rice", "test_magnets"]:  # (10 and 11 m tees)
		for lineup: Array in [["elephant", "elephant", "elephant", "elephant"], ["mouse", "tiger", "unicorn"]]:
			var players := []
			for i in lineup.size():
				players.append({"id": i + 1, "animal": lineup[i]})
			var s := RoundSim.new()
			s.setup(players, id)
			var course := s.hazard as GolfFu
			var ok := true
			var detail := ""
			for i in range(1, lineup.size() + 1):
				var a: Fighter = s.fighters[i]
				ok = ok and course.on_floor(Vector2(a.pos.x, a.pos.z), 0.0, a.stat("radius"))
				for j in range(i + 1, lineup.size() + 1):
					var b: Fighter = s.fighters[j]
					var reach := maxf(GolfFu.strike_reach(a) + b.stat("radius"), GolfFu.strike_reach(b) + a.stat("radius"))
					if a.pos.distance_to(b.pos) <= reach:
						ok = false
						detail = "%d-%d %.2f m apart, reach %.2f" % [i, j, a.pos.distance_to(b.pos), reach]
			t.check(ok, "%s, %d golfers: two rows, all on the tee and out of each other's reach %s" % [id, lineup.size(), detail])
	t.done()


func test_a_bot_plays_each_winding_hole_down_the_path() -> void:
	for id: String in WINDING:
		var spec := GolfFu.course(id)
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": "tiger"}], id)
		s.phase = RoundSim.Phase.FIGHT
		var course := s.hazard as GolfFu
		var brain := BotBrain.new(5)
		var fell := -1
		var start := course.to_cup(spec["tee"])
		var best := start
		for i in ceili(150.0 / Rules.DT):  # 150 s: a fair while for one bot alone
			s.step({1: brain.think_in_sim(s, 1)})
			if s.ringout_times.has(1) and fell < 0:
				fell = i
			var b := course.ball_for(1)
			best = minf(best, course.to_cup(Vector2(b.pos.x, b.pos.z)))
			if s.phase != RoundSim.Phase.FIGHT:
				break
		t.check(course.holed or best < start * 0.15,
			"%s: a bot plays its ball down the path (%s, %.0f of %.0f m left at best)" % [id, "holed" if course.holed else "not holed", best, start])
		t.check(fell < 0, "%s: and never walks off into the void (fell at tick %d)" % [id, fell])
	t.done()


## Client prediction (ADR 0003) on a winding hole: replaying a fighter's own
## inputs on a bend, on a slope that drifts it and over the edge, lands where
## the authority has it.
func test_prediction_replay_on_winding_holes() -> void:
	var inputs := t.random_inputs(150, 23)
	for id: String in ["bamboo_bend", "cloud_stair"]:
		var spec: Dictionary = Rules.GOLF_FU_COURSES[id]
		for s: float in [50.0, 33.0, 74.0]:
			var at: Vector2 = GolfFu.path_at(spec, s)[0]
			var server := t.fighter("light", Vector3(at.x, 0, at.y))
			var hz := Hazard.make(id)
			var snapshot: Array = []
			for i in inputs.size():
				if i == 70:
					server.apply_hit((GolfFu.path_at(spec, s)[1] as Vector2).orthogonal(), 1.0, 1.0)
				server.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, hz)
				if i == 59:
					snapshot = server.to_array()
			var client := Fighter.new()
			client.archetype = "light"
			client.apply_array(snapshot)
			var client_hz := Hazard.make(id)
			client_hz.apply_array(hz.to_array())
			for i in range(60, inputs.size()):
				if i == 70:
					client.apply_hit((GolfFu.path_at(spec, s)[1] as Vector2).orthogonal(), 1.0, 1.0)
				client.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, client_hz)
			t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
				"%s at %.0f m along: replayed state equals the server's" % [id, s])
	t.done()


func test_a_course_can_start_on_any_hole() -> void:
	var holes: Array = Rules.GOLF_FU_COURSES.keys()
	for id: String in ["lantern_banks", "cloud_stair"]:
		var game := MatchSim.new()
		game.setup([{"id": 1, "animal": "tiger"}], id, false, false, 3, false, 1, false, true)
		t.check(game.sim.hazard.arena_id == id, "a course chosen to start on %s starts there" % id)
		var played: Array[String] = [game.sim.hazard.arena_id]
		for k in holes.size() - 1:
			game.sim.phase = RoundSim.Phase.FIGHT
			game.sim.finish_hole(1)
			for tick in ceili(Rules.ROUND_OVER_TIME / Rules.DT) + 2:
				game.step({})
			played.append(game.sim.hazard.arena_id)
		var sorted := played.duplicate()
		sorted.sort()
		var all: Array = holes.duplicate()
		all.sort()
		t.check(sorted == all and played[1] == holes[(holes.find(id) + 1) % holes.size()],
			"and plays every hole once, in order from there (%s)" % [played])
	var normal := MatchSim.new()
	normal.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "cloud_stair", false, false, 3)
	t.check(normal.sim.hazard.arena_id == Rules.DEFAULT_ARENA, "a fight given a hole as its arena fights in the dojo")
	t.done()


## A Round on a course with one golfer, mid-fight at fight_time time, its ball at rest at spot.
func _course_at(course_id: String, time: float, spot: Vector2) -> RoundSim:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}], course_id)
	s.phase = RoundSim.Phase.FIGHT
	s.fight_time = time
	var course := s.hazard as GolfFu
	course.stroke(1)
	course.clock = time
	var ball := course.ball_for(1)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	return s
