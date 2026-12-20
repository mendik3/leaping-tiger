extends RefCounted
## Cloud Stair, hole 9 (docs/golf-fu-course.md): its shape from the sketch's
## numbers, the windy Plank and the see-saw bridge where the spec puts them,
## a rollback check on both, and the bot gate.

var t: RuleTests

const HOLE := "cloud_stair"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


func _piece(family: String) -> Dictionary:
	for piece: Dictionary in _spec()["floors"]:
		if String(piece["family"]) == family:
			return piece
	return {}


## A spot on a piece's middle line, u of the way over its void span.
func _on_span(piece: Dictionary, u: float) -> Vector2:
	return (piece["a"] as Vector2).lerp(piece["b"], lerpf(float(piece["t0"]), float(piece["t1"]), u))


func test_its_shape_follows_the_spec() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	var length := GolfFu.path_length(spec)
	t.check(absf(length - 291.0) < 1.5, "about 291 m of path (%.1f)" % length)
	t.check(is_zero_approx(course.ground_height(Vector3((spec["tee"] as Vector2).x, 0, (spec["tee"] as Vector2).y)))
		and absf(course.floor_height(spec["cup"]) - 5.0) < 0.05, "it climbs from 0 m at the tee to 5 m at the summit")
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "13 m gaps between its Legs: no Hedges")
	for c: Array in [["bridges", 30.0, 113.13], ["see_saws", 192.27, 267.4]]:
		var piece := _piece(c[0])
		t.check(not piece.is_empty() and absf(float(piece["s_a"]) - float(c[1])) < 0.5
			and absf(float(piece["s_b"]) - float(c[2])) < 0.5,
			"%s from s %.1f to %.1f" % [c[0], float(c[1]), float(c[2])])
		var mid := _on_span(piece, 0.5)
		t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0),
			"its middle is over the void, and floor")
		var span := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"])
		t.check(span > 11.0 and span < 15.0, "its void span is about 13 m (%.1f)" % span)
		var saves := float(piece["s_b"]) - float(piece["s_a"]) - float(piece["length"])
		t.check(saves > 50.0, "a big skip: it saves over 50 m of path (%.1f; it was 25)" % saves)
	var zone: Dictionary = (spec["wind_zones"] as Array)[0]
	t.check(String(zone["kind"]) == "plank", "the wind dragon breathes across the Plank")
	t.done()


## The full course plays the spec's last four in order, Cloud Stair the
## finale.
func test_the_course_ends_river_dragon_waterfall_cloud() -> void:
	var holes: Array = Rules.GOLF_FU_COURSES.keys()
	var at := func(id: String) -> int: return holes.find(id)
	t.check(at.call("river_festival") < at.call("dragon_spine") and at.call("dragon_spine") < at.call("waterfall_run")
		and at.call("waterfall_run") < at.call("cloud_stair") and holes.back() == "cloud_stair",
		"the full course goes River Festival, Dragon Spine, Waterfall Run, then Cloud Stair last (%s)" % [holes])
	t.done()


func test_wide_and_narrow_stretches_and_the_cloud_steps() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	for s_at: float in [0.0, 9.0, 18.0]:
		t.check(GolfFu.width_at(spec, s_at) >= 6.49, "13 m wide at the kickoff (s %.0f)" % s_at)
	t.check(GolfFu.width_at(spec, 113.0) >= 5.49, "an 11 m terrace where the Plank lands")
	t.check(GolfFu.width_at(spec, 258.0) <= 3.51, "a 7 m summit stair")
	# Each hairpin climbs a 0.5 m cloud step within 2 m.
	for rise: Vector3 in spec["rises"]:
		var below := course.floor_height(GolfFuPath.path_point(spec, rise.x - 1.0, 0.0))
		var above := course.floor_height(GolfFuPath.path_point(spec, rise.x + 1.0, 0.0))
		t.check(absf(above - below - 0.5) < 0.05, "a 0.5 m cloud step at s %.0f (%.2f)" % [rise.x, above - below])
	t.done()


## The bell under the see-saw's pivot rocks it on the clock: a lone walker
## who steps on as the calm starts gets over, one who walks on blind as it
## starts to rock is pushed off (without steering).
func test_the_see_saw_rocks_a_blind_walker_off_and_a_timed_one_crosses() -> void:
	var sway: Vector4 = Rules.GOLF_FU_SEESAW_SWAY
	var calm := 20.0 * sway.x - sway.w
	for animal: String in ["mouse", "tiger", "elephant"]:
		var timed := GolfFuSolo.cross(HOLE, "see_saws", animal, calm)
		var blind := GolfFuSolo.cross(HOLE, "see_saws", animal, calm + sway.y - 0.3)
		t.check(timed < sway.y and blind == INF,
			"a lone %s crosses in %.1f s stepping on with the calm, and falls stepping on as it rocks" % [animal, timed])
	var falls := 0
	var at := 0.0
	while at < sway.x:
		falls += 1 if GolfFuSolo.cross(HOLE, "see_saws", "tiger", 20.0 * sway.x - sway.w + at) == INF else 0
		at += 0.5
	t.check(falls >= 5, "walking on blind at any moment of the cycle, it falls %d times in 12" % falls)
	t.done()


func test_a_gust_blows_a_fighter_off_the_plank_and_the_calm_lets_it_cross() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var plank := _piece("bridges")
	var zone: Dictionary = (_spec()["wind_zones"] as Array)[0]
	while not GolfFuWinds.gusting(zone, s.fight_time + Rules.DT):
		s.step({})
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, _on_span(plank, 0.5))
	for i in roundi(2.0 / Rules.DT):
		s.step({})
	t.check(not f.is_in() or f.pos.y < -0.5, "standing on the Plank through a gust, it is blown off (y %.1f)" % f.pos.y)
	# Stepping on at the exhale, a walker crosses the void span in the calm.
	var s2 := GolfFuTestKit.round_on(HOLE, ["tiger"])
	while not GolfFuWinds.gusting(zone, s2.fight_time):
		s2.step({})
	while GolfFuWinds.gusting(zone, s2.fight_time):
		s2.step({})
	var g: Fighter = s2.fighters[1]
	var dir: Vector2 = plank["dir"]
	GolfFuTestKit.put(g, (plank["a"] as Vector2).lerp(plank["b"], float(plank["t0"]) - 0.02))
	var crossed := false
	for i in roundi(4.0 / Rules.DT):
		s2.step({1: t.frame(dir)})
		if GolfFuFloor.along(plank, Vector2(g.pos.x, g.pos.z)) > float(plank["t1"]):
			crossed = true
			break
	t.check(crossed and g.is_in() and g.pos.y > -0.1, "on the exhale a walker crosses the void span before the next gust")
	t.done()


func test_the_see_saw_tips_toward_a_fighter() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var course := s.hazard as GolfFu
	var piece := _piece("see_saws")
	var level := course.floor_height(_on_span(piece, 0.95))
	for i in roundi(1.5 / Rules.DT):
		s.step({})
		GolfFuTestKit.put(s.fighters[1], _on_span(piece, 0.85))
	var tilt := (course.family("see_saws") as GolfFuSeeSaws).tilt_of(0)
	t.check(tilt > 0.9 and course.floor_height(_on_span(piece, 0.95)) < level - 0.8,
		"a heavy near the far end tips it that way (tilt %.2f)" % tilt)
	t.done()


## Two peers, the same bots, both pokes before the kit saves at tick 700: a
## golfer's ball left on the Plank (0.2 s into the fight) is blown off in the
## next gust, and a golfer held 1.5 s near the see-saw's far end (from 4.6 s)
## tips it down. The checksums never part, and a restore carries on exactly.
func test_rollback_on_the_plank_and_the_see_saw() -> void:
	var plank := _piece("bridges")
	var saw := _piece("see_saws")
	var poke := func(m: MatchSim, _tick: int) -> void:
		var now := roundi(m.sim.fight_time / Rules.DT)
		var course := m.sim.hazard as GolfFu
		if now == 12:
			var ball := course.ball_for(1)
			var on := _on_span(plank, 0.5)
			ball.pos = Vector3(on.x, 0, on.y)
			ball.vel = Vector3.ZERO
		elif now >= 276 and now < 366:
			GolfFuTestKit.put(m.sim.fighters[1], _on_span(saw, 0.9))
	var out := GolfFuTestKit.rollback(t, HOLE, 1400, poke)
	var events: Dictionary = out["events"]
	t.check(int(out["dunks"]) > 0 and int(events.get("golf_fu_see_saws_thump", 0)) > 0,
		"the replay blew a ball off the Plank and tipped the see-saw down (%s)" % [str(events.keys())])
	t.done()


## Client prediction on the tee, on the windy Plank as a gust blows, and on
## the see-saw bridge.
func test_prediction_replay_matches_server() -> void:
	var zone: Dictionary = (_spec()["wind_zones"] as Array)[0]
	var gust := 0.0
	while not GolfFuWinds.gusting(zone, gust + 1.5):
		gust += Rules.DT
	var spots: Array = [GolfFuPath.path_point(_spec(), 10.0, 2.0), _on_span(_piece("bridges"), 0.5),
		_on_span(_piece("see_saws"), 0.3)]
	GolfFuSolo.prediction(t, HOLE, spots, gust)
	t.done()


func test_bot_gate_every_archetype_alone() -> void:
	GolfFuSolo.gate(t, HOLE)
	t.done()


func test_four_bots_finish_it() -> void:
	GolfFuSolo.four_bots_finish(t, HOLE, GolfFuSolo.gate_budget(HOLE) * 1.5)
	t.done()
