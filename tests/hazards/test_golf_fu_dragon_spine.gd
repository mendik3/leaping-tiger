extends RefCounted
## Dragon Spine, hole 7 (docs/golf-fu-course.md): its shape from the
## sketch's numbers, the dragon mouth dropping a ball from its tail on the
## spine, the dragon-tongue kicker throwing a hard ball across the last
## corner (short is Dunked), the crumbling dragon's back, a rollback check
## through the mouth and on the tiles, and the bot gate.

var t: RuleTests

const HOLE := "dragon_spine"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


func _tiles() -> Dictionary:
	for piece: Dictionary in _spec()["floors"]:
		if String(piece["family"]) == "crumbling_tiles":
			return piece
	return {}


func _on_span(piece: Dictionary, u: float) -> Vector2:
	return (piece["a"] as Vector2).lerp(piece["b"], lerpf(float(piece["t0"]), float(piece["t1"]), u))


func test_its_shape_follows_the_spec() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	var length := GolfFu.path_length(spec)
	t.check(absf(length - 244.0) < 1.5, "about 244 m of path (%.1f)" % length)
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "no Hedges")
	var top := 0.0
	for s_at in range(110, 200, 2):
		top = maxf(top, course.floor_height(GolfFuPath.path_point(spec, float(s_at), 0.0)))
	t.check(absf(top - 3.2) < 0.1, "the spine is the highest Leg, at 3.2 m (%.2f)" % top)
	t.check(absf(GolfFu.width_at(spec, 150.0) - 3.5) < 0.05, "the spine is a 7 m ridge")
	var tiles := _tiles()
	t.check(not tiles.is_empty() and absf(float(tiles["s_a"]) - 156.43) < 0.5 and absf(float(tiles["s_b"]) - 231.84) < 0.5,
		"the dragon's back crosses from the spine at s 156.4 to the last Leg at s 231.8")
	var saves := float(tiles["s_b"]) - float(tiles["s_a"]) - float(tiles["length"])
	t.check(saves > 50.0, "a big skip: it saves over 50 m of path (%.1f; it was 19.5)" % saves)
	var span := (float(tiles["t1"]) - float(tiles["t0"])) * float(tiles["length"])
	t.check(span > 10.5 and span < 13.0, "its void span is still about 11 m, crossed in the sway's calm (%.1f)" % span)
	var mid := _on_span(tiles, 0.5)
	t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0), "its middle is over the void, and floor")
	var lip: Array = (spec["kicker_lips"] as Array)[0]
	var to_leg := (lip[0] as Vector2).direction_to(GolfFuPath.path_point(spec, 222.0, 0.0))
	t.check((lip[1] as Vector2).dot(to_leg) > 0.999, "the tongue faces across the void to the last Leg")
	t.done()


## A ball sent along the tongue at `speed` (1.5 m before its lip): [launched,
## rolled back, Dunked, where it came to rest (s), its speed at the lip, how
## far from the cup it rests].
func _tongue(speed: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], spec["tee"])
	var lip: Array = (spec["kicker_lips"] as Array)[0]
	var d: Vector2 = lip[1]
	var from := (lip[0] as Vector2) - d * 1.5
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(d.x, 0, d.y) * speed
	var out := [false, false, false, 0.0, 0.0, 0.0]
	for i in roundi(6.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_kickers_launch" and not bool(out[0]):
				out[0] = true
				out[4] = float(ev["speed"])
			out[1] = bool(out[1]) or String(ev["t"]) == "golf_fu_kickers_back"
			out[2] = bool(out[2]) or String(ev["t"]) == "golf_fu_dunk"
	var rest := Vector2(ball.pos.x, ball.pos.z)
	out[3] = course.progress_at(rest)
	out[5] = rest.distance_to(course.cup())
	return out


func test_the_tongue_jumps_the_corner_or_dunks_a_short_ball() -> void:
	for speed: float in [11.0, 14.6]:
		var r := _tongue(speed)
		t.check(bool(r[0]) and not bool(r[2]) and float(r[3]) > 205.0,
			"at %.1f m/s off the tongue it jumps the corner onto the last Leg (s %.0f)" % [speed, float(r[3])])
	var short := _tongue(9.0)
	t.check(bool(short[0]) and bool(short[2]), "at 9 m/s it flies short into the void: Dunked")
	var slow := _tongue(6.0)
	t.check(not bool(slow[0]) and bool(slow[1]), "at 6 m/s it rolls back off the ramp")
	t.done()


## The spec's gate: 10.4 m/s or more at the lip jumps the corner (anything up
## to a full Swing's 14.6), slower is Dunked; it lands square to the Leg and
## stops well short of the cup (at least 15 m: no ball flourish ends by it).
func test_the_tongue_gate_is_about_10_4_and_never_runs_on_to_the_cup() -> void:
	var lowest_lip := INF
	var highest_dunk := 0.0
	var speed := 9.0
	while speed <= 16.0:
		var r := _tongue(speed)
		if bool(r[0]) and not bool(r[2]):
			lowest_lip = minf(lowest_lip, float(r[4]))
			t.check(float(r[5]) >= 15.0, "launched at %.1f m/s at the lip, it rests %.1f m from the cup" % [float(r[4]), float(r[5])])
		elif bool(r[0]):
			highest_dunk = maxf(highest_dunk, float(r[4]))
		speed += 0.5
	t.check(lowest_lip >= 10.0 and lowest_lip <= 10.9 and highest_dunk < lowest_lip,
		"the slowest that clears the corner is %.1f m/s at the lip (Dunked up to %.1f)" % [lowest_lip, highest_dunk])
	t.done()


func test_a_wide_kickoff_a_narrow_spine() -> void:
	var spec := _spec()
	for s_at: float in [0.0, 8.0, 16.0, 20.0]:
		t.check(GolfFu.width_at(spec, s_at) >= 6.49, "13 m wide at the kickoff (s %.0f)" % s_at)
	t.check(GolfFu.width_at(spec, 150.0) <= 3.51 and GolfFu.width_at(spec, 60.0) >= 4.49,
		"9 m on the plaza run, 7 m on the spine")
	t.done()


## The stone dragon breathes: its back rolls on the clock. A lone walker who
## steps on as the calm starts gets over; one who walks on blind as it starts
## to roll is pushed off (without steering).
func test_the_back_sways_a_blind_walker_off_and_a_timed_one_crosses() -> void:
	var sway: Vector4 = Rules.GOLF_FU_DRAGON_SWAY
	var calm := 20.0 * sway.x - sway.w  # a calm begins
	for animal: String in ["mouse", "tiger", "elephant"]:
		var timed := GolfFuSolo.cross(HOLE, "crumbling_tiles", animal, calm)
		var blind := GolfFuSolo.cross(HOLE, "crumbling_tiles", animal, calm + sway.y - 0.3)
		t.check(timed < sway.y and blind == INF,
			"a lone %s crosses in %.1f s stepping on with the calm, and falls stepping on as it rolls" % [animal, timed])
	var falls := 0
	var at := 0.0
	while at < sway.x:
		falls += 1 if GolfFuSolo.cross(HOLE, "crumbling_tiles", "tiger", 20.0 * sway.x + at) == INF else 0
		at += 0.5
	t.check(falls >= 6, "walking on blind at any moment of the cycle, it falls %d times in 14" % falls)
	t.done()


## The tail drops the ball in front of the tongue's ramp, lined up with it
## (on the approach side, clear of the ramp and the edge), so the next
## stroke goes straight over it.
func test_the_mouth_drops_a_ball_in_front_of_the_tongue() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], spec["tee"])
	var head: Array = (spec["mouth_heads"] as Array)[0]
	var mouth: Vector2 = head[4]
	var axis := mouth.direction_to(head[1] as Vector2)
	while not GolfFuMouths.open(s.fight_time + 0.5):
		s.step({})
	var ball := course.ball_for(1)
	var from := mouth - axis * 3.0
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(axis.x, 0, axis.y) * 5.5
	var swallowed := false
	var spat := false
	var kicked := false
	for i in roundi(6.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			swallowed = swallowed or String(ev["t"]) == "golf_fu_mouths_swallow"
			spat = spat or String(ev["t"]) == "golf_fu_mouths_spit"
			kicked = kicked or String(ev["t"]).begins_with("golf_fu_kickers")
	var rest := Vector2(ball.pos.x, ball.pos.z)
	var lip: Array = (spec["kicker_lips"] as Array)[0]
	var d: Vector2 = lip[1]
	var rel := rest - (lip[0] as Vector2)
	var before := -rel.dot(d)  # m before the lip, on the approach side
	var side := absf(rel.dot(d.orthogonal()))
	t.check(swallowed and spat and not kicked and ball.vel.length() < 0.01,
		"into open jaws at s 84, out of the tail, at rest, never touching the tongue")
	t.check(before > Rules.GOLF_FU_KICKER_LENGTH + Rules.GONG_BALL_RADIUS and before < 4.0 and side < 0.3,
		"it rests in front of the tongue's ramp, lined up with its lip (%.2f m before it, %.2f m to the side)" % [before, side])
	t.check(GolfFuPath.edge_room(spec, rest) > 1.5, "with room to stand behind it (%.2f m)" % GolfFuPath.edge_room(spec, rest))
	t.done()


## From where the tail leaves it, a full Swing straight up the tongue jumps
## the corner onto the last Leg, for the strongest and the weakest hitters.
func test_a_full_swing_from_the_tail_spot_clears_the_tongue() -> void:
	var spec := _spec()
	var head: Array = (spec["mouth_heads"] as Array)[0]
	var tail: Vector2 = head[2]
	var lip: Array = (spec["kicker_lips"] as Array)[0]
	var rest := tail + (head[3] as Vector2) * (Rules.GOLF_FU_MOUTH_OUT * Rules.GOLF_FU_MOUTH_OUT / (2.0 * Rules.GONG_BALL_FRICTION))
	for animal: String in ["elephant", "mouse", "duck"]:
		var r := GolfFuTestKit.swing(HOLE, animal, rest, lip[1], 1.0, 6.0)
		var ev: Dictionary = r["events"]
		var end: Vector2 = r["end"]
		t.check(int(ev.get("golf_fu_kickers_launch", 0)) == 1 and not ev.has("golf_fu_dunk") and end.x > 205.0,
			"a full %s Swing (%.1f m/s) from the tail's spot flies the tongue onto the last Leg (s %.0f)" % [animal, float(r["v0"]), end.x])
	t.done()


## (How far is the ball's pace times its flight, about 1 s: a firm putt's
## 12 m/s at the skin carries it about 13 m on.)
func test_the_war_drum_throws_a_ball_up_the_spine() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], spec["tee"])
	var drum: Dictionary = (spec["taiko_drums_at"] as Array)[0]
	var c: Vector2 = drum["at"]
	var way: Vector2 = GolfFuPath.path_at(spec, 114.0)[1]
	var from := c - way * 2.0
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(way.x, 0, way.y) * 12.0
	var popped := false
	var dunked := false
	var landed := -1.0
	for i in roundi(4.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			popped = popped or String(ev["t"]) == "golf_fu_taiko_drums_pop"
			dunked = dunked or String(ev["t"]) == "golf_fu_dunk"
			if String(ev["t"]) == "golf_fu_land" and landed < 0.0:
				landed = course.progress_at(Vector2(float(ev["x"]), float(ev["z"])))
	t.check(popped and not dunked and landed > 122.0 and landed < 140.0,
		"a firm putt over the war drum at s 114 is thrown on up the spine (lands at s %.0f)" % landed)
	t.done()


## (Where it comes back, the end it stepped on from, is
## test_golf_fu_bridge_returns's for every Bridge kind.)
func test_stopping_on_the_back_is_a_fall() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, _on_span(_tiles(), 0.2))
	for i in roundi(2.5 / Rules.DT):
		s.step({})
	t.check(not f.is_in(), "standing still on the dragon's back, a fighter falls through: a Ring-out")
	t.done()


## Two peers, the same bots, both pokes before the kit saves at tick 700: a
## ball rolled into the open mouth (0.2 s into the fight), a golfer walked
## onto the dragon's back (from 4 s). The checksums never part, and a restore
## carries on exactly.
func test_rollback_through_the_mouth_and_on_the_tiles() -> void:
	var tiles := _tiles()
	var head: Array = (_spec()["mouth_heads"] as Array)[0]
	var mouth: Vector2 = head[4]
	var axis := mouth.direction_to(head[1] as Vector2)
	var poke := func(m: MatchSim, _tick: int) -> void:
		var now := roundi(m.sim.fight_time / Rules.DT)
		var course := m.sim.hazard as GolfFu
		if now == 12:
			var ball := course.ball_for(2)
			var from := mouth - axis * 3.0
			ball.pos = Vector3(from.x, 0, from.y)
			ball.vel = Vector3(axis.x, 0, axis.y) * 5.5
		elif now == 240:
			GolfFuTestKit.put(m.sim.fighters[1], _on_span(tiles, 0.3))
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	var events: Dictionary = out["events"]
	t.check(int(events.get("golf_fu_mouths_spit", 0)) > 0 and int(events.get("golf_fu_crumbling_tiles_gone", 0)) > 0,
		"the replay went through the mouth and broke tiles (%s)" % [str(events.keys())])
	t.done()


## Client prediction on the plaza, on the war drum's skin (a bounce), up the
## spine and on the dragon's back as its tiles crumble.
func test_prediction_replay_matches_server() -> void:
	var spec := _spec()
	var drum: Dictionary = (spec["taiko_drums_at"] as Array)[0]
	var spots: Array = [GolfFuPath.path_point(spec, 16.0, -1.5), drum["at"], GolfFuPath.path_point(spec, 150.0, 1.0),
		_on_span(_tiles(), 0.1)]
	GolfFuSolo.prediction(t, HOLE, spots, 3.0)
	t.done()


func test_bot_gate_every_archetype_alone() -> void:
	GolfFuSolo.gate(t, HOLE)
	t.done()


func test_four_bots_finish_it() -> void:
	GolfFuSolo.four_bots_finish(t, HOLE, GolfFuSolo.gate_budget(HOLE) * 1.5)
	t.done()
