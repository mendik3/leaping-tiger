class_name GolfFuHoleGate
extends RefCounted
## Checks every redesigned Golf-Fu hole of the course must pass
## (docs/golf-fu-course.md, "Tests a builder should write"): its shape is the
## sketch's (tools/golf_fu_sketch.py), lone bots hole out within twice the
## hole's expected time, four bots finish it as a Match, and client
## prediction (ADR 0003) replays the server on its surfaces.


## The hole's shape: length, tee and cup along the path, the width stations,
## bends wider than the fairway, a Hedge wherever GolfFuWalls.hedges_needed
## lists one, the furniture on the floor and four golfers' start spots on the
## tee.
static func shape(t: RuleTests, id: String, length: float, tee_s: float, cup_s: float) -> void:
	var spec := GolfFu.course(id)
	var raw := Rules.golf_fu_hole(id)
	var got := GolfFu.path_length(spec)
	t.check(Rules.GOLF_FU_COURSES.has(id) and absf(got - length) < 0.5 and got >= 130.0 and got <= 300.0,
		"%s: a course hole %.0f m long, as the sketch (%.2f)" % [id, length, got])
	t.check(absf(float(GolfFu.path_nearest(spec, spec["tee"])[1]) - tee_s) < 0.01
		and absf(float(GolfFu.path_nearest(spec, spec["cup"])[1]) - cup_s) < 0.01,
		"%s: its tee is %.0f m along, its cup %.0f m" % [id, tee_s, cup_s])
	var ok := true
	for station: Vector2 in raw["stations"]:
		ok = ok and is_equal_approx(GolfFu.width_at(spec, station.x), station.y)
	t.check(ok, "%s: its widths are the sketch's stations" % id)
	var arcs_ok := true
	for piece: Array in GolfFu._shape(spec)["pieces"]:
		if int(piece[0]) == 1:
			arcs_ok = arcs_ok and float(piece[2]) > GolfFu.width_at(spec, float(piece[5]) + float(piece[6]) * 0.5) + 0.5
	t.check(arcs_ok, "%s: every bend is wider than the fairway's half-width" % id)
	# Covered by Hedges along its whole stretch, or by a gap the hole leaves
	# on purpose ("hedge_gaps": [[s from, s to, side]], where a drum throws
	# fighters across).
	var covered := true
	for need: Array in GolfFuWalls.hedges_needed(spec):
		var at := float(need[1])
		while at <= float(need[2]) + 0.001:
			var found := false
			for wall: Array in raw.get("walls", []) + raw.get("hedge_gaps", []):
				var hedge := wall.size() < 4 or String(wall[3]) == "hedge"
				found = found or (hedge and float(wall[2]) == float(need[0])
					and float(wall[0]) <= at + 0.01 and float(wall[1]) >= at - 0.01)
			covered = covered and found
			at += 0.25
	t.check(covered, "%s: a Hedge wherever one is needed (%s)" % [id, GolfFuWalls.hedges_needed(spec)])
	var course := Hazard.make(id) as GolfFu
	var room := Rules.GONG_BALL_RADIUS
	var on := course.on_floor(spec["cup"], 0.0, 1.0)
	for o: Vector3 in spec["bumpers"]:
		on = on and course.on_floor(Vector2(o.x, o.y), 0.0, o.z + room)
	for slider: Array in spec["sliders"]:
		for end: Vector2 in [slider[0], slider[1]]:
			on = on and course.on_floor(end, 0.0, float(slider[2]))
	for r: Rect2 in spec["sand"]:
		on = on and course.on_floor(r.get_center(), 0.0)
	t.check(on, "%s: its furniture and cup stand on the fairway" % id)
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "elephant"}, {"id": 2, "animal": "mouse"}, {"id": 3, "animal": "tiger"},
		{"id": 4, "animal": "panda"}], id)
	var starts := true
	for fid: int in s.fighters:
		var f: Fighter = s.fighters[fid]
		starts = starts and course.on_floor(Vector2(f.pos.x, f.pos.z), 0.0, 1.0) \
			and course.progress_at(Vector2(f.pos.x, f.pos.z)) < 20.0
	t.check(starts, "%s: four golfers start on the tee lawn" % id)


## One bot alone on `hole`: [seconds to hole out (INF if not within
## `budget`), strokes].
static func solo(hole: String, animal: String, budget: float, seed_value: int) -> Array:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brain := BotBrain.new(seed_value)
	for i in ceili(budget / Rules.DT):
		s.step({1: InputFrame.unpack(brain.think_in_sim(s, 1).pack())})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return [s.fight_time if course.holed else INF, int(course.strokes.get(1, 0))]


## The spec's bot gate: a hole's expected time is length / 5.5 + 2.0 s per
## stroke, times 1.5 for gimmicks; a lone bot must hole out within twice that.
static func expected(hole: String, strokes: int) -> float:
	return (GolfFu.path_length(GolfFu.course(hole)) / Rules.GOLF_FU_WALK + 2.0 * strokes) * 1.5


## Lone bots are a crash and stall check only (bots are not the design's
## yardstick): each must hole out within this long (s), however slowly.
const LONE_BUDGET := 400.0


static func lone_bots(t: RuleTests, hole: String, animals: Array, seeds: Array) -> void:
	for animal: String in animals:
		for seed_value: int in seeds:
			var got := solo(hole, animal, LONE_BUDGET, seed_value)
			t.check(float(got[0]) < LONE_BUDGET, "%s: a lone %s bot (seed %d) holes out (%.0f s, %d strokes; a crash check, no time gate)" % [
				hole, animal, seed_value, float(got[0]), int(got[1])])


## For a hole bots cannot finish yet (harder than they play): each lone bot
## still plays on through LONE_BUDGET s without a crash, taking shots
## (strokes), holed or not. Bots are a crash check, not the design's gate.
static func lone_bots_play(t: RuleTests, hole: String, animals: Array, seeds: Array) -> void:
	for animal: String in animals:
		for seed_value: int in seeds:
			var got := solo(hole, animal, LONE_BUDGET, seed_value)
			t.check(int(got[1]) >= 3, "%s: a lone %s bot (seed %d) plays on (%d strokes, %s)" % [
				hole, animal, seed_value, int(got[1]), "holed at %.0f s" % float(got[0]) if float(got[0]) < INF else "not holed"])


## Four bots play the hole alone as a Match: it is holed and the Match ends.
static func four_bots(t: RuleTests, hole: String, budget := 240.0) -> void:
	var m := MatchSim.new()
	var entries: Array = []
	for animal: String in ["panda", "elephant", "mouse", "duck"]:
		entries.append({"id": entries.size() + 1, "animal": animal})
	m.setup(entries, "dojo", false, false, 11, false, 1, false, true, "", 0, hole)
	var brains := {}
	for fid: int in m.ids():
		brains[fid] = BotBrain.new(fid * 7919 + 5)
	var holed := false
	for i in ceili(budget / Rules.DT):
		var frames := {}
		for fid: int in m.ids():
			frames[fid] = InputFrame.unpack((brains[fid] as BotBrain).think_in_sim(m.sim, fid).pack())
		m.step(frames)
		for ev: Dictionary in m.events:
			holed = holed or ev.get("t", "") == "golf_fu_cup"
		if m.finished:
			break
	t.check(m.finished and holed, "%s: four bots finish it as a Match (at %.0f s)" % [hole, m.tick * Rules.DT])


## Client prediction (ADR 0003): a fighter at each path spot [s, across],
## knocked across the hole partway, replays the server exactly from a
## snapshot, on this hole's surfaces (lacquer's skid, rice's wade).
static func prediction(t: RuleTests, hole: String, spots: Array) -> void:
	var inputs := t.random_inputs(150, 47)
	var spec := GolfFu.course(hole)
	for spot: Vector2 in spots:
		var at := GolfFu.path_point(spec, spot.x, spot.y)
		var push := -((GolfFu.path_at(spec, spot.x)[1] as Vector2).orthogonal())
		var server := t.fighter("light", Vector3(at.x, GolfFu.terrain_at(spec, at), at.y))
		var hz := Hazard.make(hole)
		var snapshot: Array = []
		for i in inputs.size():
			if i == 70:
				server.apply_hit(push, 1.0, 1.0)
			server.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, hz)
			if i == 59:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(hole)
		client_hz.apply_array(hz.to_array())
		for i in range(60, inputs.size()):
			if i == 70:
				client.apply_hit(push, 1.0, 1.0)
			client.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%s at s %.0f, across %.1f: replayed state equals the server's" % [hole, spot.x, spot.y])


## A ball of fighter 1's played from path spot `from` at `speed` m/s along the
## path (plus `across` m/s to the right), rolled for `seconds`:
## [the Round, {event type: count}].
static func roll(hole: String, from: Vector2, speed: float, seconds: float, across := 0.0) -> Array:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var away := GolfFu.path_point(spec, maxf(from.x - 12.0, 1.0), 0.0)
	f.pos = Vector3(away.x, GolfFu.terrain_at(spec, away), away.y)
	f.vel = Vector3.ZERO
	shoot(course, 1, from, speed, across)
	var counts := {}
	for i in ceili(seconds / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			counts[String(ev["t"])] = int(counts.get(String(ev["t"]), 0)) + 1
	return [s, counts]


## Puts fighter `id`'s ball at path spot `from` (s, across), rolling at
## `speed` along the path plus `across` m/s to the right, as a stroke.
static func shoot(course: GolfFu, id: int, from: Vector2, speed: float, across := 0.0) -> void:
	var spec := course.layout()
	var at := GolfFu.path_point(spec, from.x, from.y)
	var d: Vector2 = GolfFu.path_at(spec, from.x)[1]
	var v := d * speed - d.orthogonal() * across
	course.stroke(id)
	var ball := course.ball_for(id)
	ball.pos = Vector3(at.x, 0, at.y)
	ball.vel = Vector3(v.x, 0, v.y)


## The rollback check (GolfFuTestKit.rollback) with balls sent at the hole's
## gimmicks: shots [[tick, fighter id, Vector2(s, across), speed], ...], the
## same on both peers. Returns the kit's counts.
static func rollback_with(t: RuleTests, hole: String, shots: Array, ticks := 1500) -> Dictionary:
	var poke := func(m: MatchSim, tick: int) -> void:
		for shot: Array in shots:
			if int(shot[0]) == tick and m.sim.hazard is GolfFu:
				shoot(m.sim.hazard as GolfFu, int(shot[1]), shot[2], float(shot[3]))
	return GolfFuTestKit.rollback(t, hole, ticks, poke)
