class_name GolfFuHoleChecks
extends RefCounted
## Checks every course hole of docs/golf-fu-course.md gets (its section "Tests
## a builder should write"): the shape, the bot gate and a 4-bot match. Used
## by tests/hazards/test_golf_fu_<hole>.gd.

## Lone-bot seeds per hole for the gate (the spec's 20), shared round the
## animals.
const GATE_SEEDS := 20


## The spec's bot gate: a hole's expected time is length / 5.5 + 2.0 s per
## stroke, times 1.5 for gimmicks; a lone bot must finish within twice that.
static func budget(hole: String, strokes: int) -> float:
	var spec := GolfFuPath.course(hole)
	return 2.0 * 1.5 * (GolfFuPath.path_length(spec) / Rules.GOLF_FU_WALK + 2.0 * strokes)


## Length within the spec's 130-300 m (and near the sheet's), and the tee, the
## cup and the start rows on the floor.
static func shape(t: RuleTests, hole: String, length: float) -> void:
	var spec := GolfFuPath.course(hole)
	var l := GolfFuPath.path_length(spec)
	t.check(l >= 130.0 and l <= 300.0 and absf(l - length) < 1.0, "%s is %.1f m long (the spec's %.0f m)" % [hole, l, length])
	var s := GolfFuTestKit.round_on(hole, ["tiger", "panda", "mouse", "duck"])
	var course := s.hazard as GolfFu
	var all_on := true
	for id: int in s.fighters:
		var f: Fighter = s.fighters[id]
		all_on = all_on and course.on_floor(Vector2(f.pos.x, f.pos.z), 0.0, f.stat("radius"))
		var b := course.ball_for(id)
		all_on = all_on and course.on_floor(Vector2(b.pos.x, b.pos.z), 0.0, Rules.GONG_BALL_RADIUS)
	t.check(all_on, "%s: all four golfers and their balls start on the tee" % hole)
	var bumpers_fit := true
	for b: Vector3 in spec.get("bumpers", []):
		bumpers_fit = bumpers_fit and GolfFuPath.edge_room(spec, Vector2(b.x, b.y)) >= b.z + 2.0 * Rules.GONG_BALL_RADIUS
	t.check(bumpers_fit, "%s: a ball fits between every Bumper and the rail" % hole)
	t.check(GolfFuWalls.hedges_needed(spec).is_empty(), "%s: no Legs close enough to need a Hedge" % hole)
	var cup := course.cup()
	t.check(course.on_floor(cup, 0.0, Rules.GOLF_FU_CUP_RADIUS + 0.5) and GolfFuPath.edge_room(spec, cup) > 1.5,
		"%s: the cup is on the green, clear of the rails" % hole)


## Every animal's lone bot holes out within the gate; then GATE_SEEDS seeds
## round the animals. Returns the slowest time.
static func gate(t: RuleTests, hole: String, strokes: int) -> float:
	var limit := budget(hole, strokes)
	var slowest := 0.0
	var who := ""
	var animals: Array = Rules.ANIMALS.keys()
	for animal: String in animals:
		var took := GolfFuSolo.solo(hole, animal, limit)
		t.check(took < limit, "%s: a lone %s bot holes out within %.0f s (took %.0f s)" % [hole, animal, limit, took])
		if took > slowest:
			slowest = took
			who = animal
	for k in GATE_SEEDS:
		var animal: String = animals[(k * 5) % animals.size()]
		var took := GolfFuSolo.solo(hole, animal, limit, 101 + k * 37)
		t.check(took < limit, "%s: a lone %s bot (seed %d) holes out within %.0f s (took %.0f s)" % [
			hole, animal, 101 + k * 37, limit, took])
		if took > slowest:
			slowest = took
			who = "%s seed %d" % [animal, 101 + k * 37]
	print("  %s: slowest lone bot %s, %.0f s (gate %.0f s)" % [hole, who, slowest, limit])
	return slowest


## Four bots play the hole alone as a Match, to the end.
static func four_bots(t: RuleTests, hole: String, budget_s: float) -> void:
	var m := MatchSim.new()
	var entries: Array = []
	for animal: String in ["panda", "elephant", "mouse", "duck"]:
		entries.append({"id": entries.size() + 1, "animal": animal})
	m.setup(entries, "dojo", false, false, 11, false, 1, false, true, "", 0, hole)
	var brains := {}
	for id: int in m.ids():
		brains[id] = BotBrain.new(id * 7919 + 5)
	var holed := false
	for i in ceili(budget_s / Rules.DT):
		var frames := {}
		for id: int in m.ids():
			frames[id] = InputFrame.unpack((brains[id] as BotBrain).think_in_sim(m.sim, id).pack())
		m.step(frames)
		for ev: Dictionary in m.events:
			holed = holed or ev.get("t", "") == "golf_fu_cup"
		if m.finished:
			break
	t.check(holed and m.finished, "%s: four bots finish a Match on it within %.0f s (holed %s, at %.0f s)" % [
		hole, budget_s, holed, m.tick * Rules.DT])


## A lone `animal` bot from its ball resting at path spot (s, across), the bot
## standing on the tee: it holes out within `budget_s`.
static func from_spot(t: RuleTests, hole: String, animal: String, s: float, across: float, budget_s: float,
		seed_value := 1) -> void:
	var spec := GolfFuPath.course(hole)
	var spot := GolfFuPath.path_point(spec, s, across)
	var took := GolfFuSolo.solo(hole, animal, budget_s, seed_value, func(sim: RoundSim) -> void:
		var ball := (sim.hazard as GolfFu).ball_for(1)
		ball.pos = Vector3(spot.x, 0.0, spot.y)
		ball.vel = Vector3.ZERO)
	t.check(took < budget_s, "%s: a lone %s bot holes out from its ball at s %.0f, %.1f across (took %.0f s)" % [
		hole, animal, s, across, took])
