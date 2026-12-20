class_name GolfFuSolo
extends RefCounted
## One bot alone on a Golf-Fu hole, as test_golf_fu_bots plays it (inputs
## through pack()/unpack() and Rules.NET_INPUT_DELAY ticks late, as in a
## Room), for the moving-floor families' bot tests.


## A bot's inputs on their way to its fighter: each reaches it `delay` ticks
## after the bot decided it (a Room's input delay), packed and unpacked as on
## the network.
class Late:
	var _queue: Array[int] = []

	func _init(delay: int) -> void:
		for i in delay:
			_queue.append(InputFrame.new().pack())

	## This tick's decision in; the one that reaches the fighter now out.
	func feed(frame: InputFrame) -> InputFrame:
		_queue.append(frame.pack())
		return InputFrame.unpack(_queue.pop_front())


## A generous time limit for a lone bot's run (s). Bot runs are crash and
## rollback checks that the bot keeps playing and finishes, not a measure
## of how fast: finish times never drive the design.
const BUDGET := 300.0


## The seconds a lone `animal` bot takes to hole out on `hole` (INF if it
## does not within `budget`). `prepare(s: RoundSim)` may set the hole up
## first (a rival standing somewhere, a ball moved).
static func solo(hole: String, animal: String, budget: float, seed_value := 1, prepare := Callable()) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	if prepare.is_valid():
		prepare.call(s)
	var brain := BotBrain.new(seed_value)
	var late := Late.new(Rules.NET_INPUT_DELAY)
	for i in ceili(budget / Rules.DT):
		s.step({1: late.feed(brain.think_in_sim(s, 1))})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return s.fight_time if course.holed else INF


## Every archetype's lone bot holes out on `hole` within `budget` s.
static func every_archetype(t: RuleTests, hole: String, budget: float) -> void:
	for animal: String in ["mouse", "tiger", "panda", "elephant", "duck"]:
		var took := solo(hole, animal, budget)
		t.check(took < budget, "%s: a lone %s bot holes out within %.0f s (took %.0f s)" % [hole, animal, budget, took])


## The spec's bot gate for a course hole (docs/golf-fu-course.md, "Changed
## after the bench", 6): twice its expected time, (length / GOLF_FU_WALK +
## 2.0 s a stroke) x 1.5 for gimmicks, the strokes reckoned as one per
## GATE_STROKE_M m of path and GATE_PUTTS more on the green.
const GATE_STROKE_M := 30.0
const GATE_PUTTS := 3.0


static func gate_budget(hole: String) -> float:
	var length := GolfFu.path_length(GolfFu.course(hole))
	var strokes := ceilf(length / GATE_STROKE_M) + GATE_PUTTS
	return 2.0 * 1.5 * (length / Rules.GOLF_FU_WALK + 2.0 * strokes)


## Every animal's lone bot holes out on `hole` within its gate budget, on
## each of `seeds` seeds (the spec asks 20; the bench runs those).
static func gate(t: RuleTests, hole: String, seeds := 1) -> void:
	var budget := gate_budget(hole)
	var slowest := 0.0
	var every: Array = Rules.ANIMALS.keys()
	every.sort()
	for animal: String in every:
		for k in seeds:
			var took := solo(hole, animal, budget, k + 1)
			slowest = maxf(slowest, took)
			t.check(took < budget, "%s: a lone %s bot (seed %d) holes out within %.0f s (took %.0f s)" % [
				hole, animal, k + 1, budget, took])
	print("  %s: slowest lone bot %.0f s of %.0f" % [hole, slowest, budget])


## Four bots play `hole` alone as a Match (the Room's one-hole pick): it is
## holed and the Match ends within `budget` s.
static func four_bots_finish(t: RuleTests, hole: String, budget: float) -> void:
	var m := MatchSim.new()
	var entries: Array = []
	for animal: String in ["panda", "elephant", "mouse", "duck"]:
		entries.append({"id": entries.size() + 1, "animal": animal})
	m.setup(entries, "dojo", false, false, 11, false, 1, false, true, "", 0, hole)
	var brains := {}
	for id: int in m.ids():
		brains[id] = BotBrain.new(id * 7919 + 5)
	var holed := false
	for i in ceili(budget / Rules.DT):
		var frames := {}
		for id: int in m.ids():
			frames[id] = InputFrame.unpack((brains[id] as BotBrain).think_in_sim(m.sim, id).pack())
		m.step(frames)
		for ev: Dictionary in m.events:
			holed = holed or ev.get("t", "") == "golf_fu_cup"
		if m.finished:
			break
	t.check(m.finished and holed, "%s: four bots finish a one-hole Match within %.0f s (at %.0f s)" % [
		hole, budget, m.tick * Rules.DT])


## The first fighter (by id) standing on its feet, in: one a test may move
## (a rollback check's poke).
static func standing(s: RoundSim) -> Fighter:
	for id: int in s.fighters:
		var f: Fighter = s.fighters[id]
		if f.is_in() and f.state == Fighter.State.NORMAL and absf(f.pos.y) < 0.01:
			return f
	return s.fighters.values()[0]


## Client prediction (ADR 0003): a fighter standing at each spot (x, z) at
## fight time `clock` (the tide, the wind and the tiles follow
## it), knocked across the hole partway, replays the server exactly from a
## snapshot. The server's course is a live Round's (its families set up); the
## client's is a fresh one built from that course's snapshot, as on a peer.
static func prediction(t: RuleTests, hole: String, spots: Array, clock: float) -> void:
	var inputs := t.random_inputs(150, 47)
	for spot: Vector2 in spots:
		var server_course := GolfFuTestKit.round_on(hole, ["tiger"]).hazard as GolfFu
		var spec := server_course.layout()
		var at: Vector2 = spot
		var push := -((GolfFuPath.path_at(spec, server_course.progress_at(at))[1] as Vector2).orthogonal())
		var server := t.fighter("light", Vector3(at.x, server_course.floor_height(at), at.y))
		server_course.clock = clock
		var snapshot: Array = []
		var course_then: Array = []
		var clock_then := 0.0
		for i in inputs.size():
			if i == 70:
				server.apply_hit(push, 1.0, 1.0)
			server.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, server_course)
			server_course.clock += Rules.DT
			if i == 59:
				snapshot = server.to_array()
				course_then = server_course.to_array()
				clock_then = server_course.clock
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_course := Hazard.make(hole) as GolfFu
		client_course.apply_array(course_then)
		client_course.clock = clock_then
		for i in range(60, inputs.size()):
			if i == 70:
				client.apply_hit(push, 1.0, 1.0)
			client.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, client_course)
			client_course.clock += Rules.DT
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%s at s %.0f from %.1f s: the replayed fighter equals the server's" % [hole, server_course.progress_at(at), clock])


## A lone `animal` stepping onto `hole`'s `family` piece at fight time
## `start`, its stick held straight along it (no steering): the seconds it
## takes to get over its void span, or INF if it falls (or never gets over).
static func cross(hole: String, family: String, animal: String, start: float, sprint := false) -> float:
	var s := GolfFuTestKit.round_on(hole, [animal])
	var course := s.hazard as GolfFu
	s.fight_time = start
	course.clock = start
	var piece: Dictionary = {}
	for p: Dictionary in course.layout()["floors"]:
		if String(p["family"]) == family:
			piece = p
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, (piece["a"] as Vector2).lerp(piece["b"], float(piece["t0"]) - 0.03))
	for i in roundi(8.0 / Rules.DT):
		var frame := InputFrame.new()
		frame.move = piece["dir"]
		frame.sprint = sprint
		s.step({1: frame})
		if not f.is_in() or f.pos.y < -1.0:
			return INF
		if GolfFuFloor.along(piece, Vector2(f.pos.x, f.pos.z)) > float(piece["t1"]) + 0.02:
			return (i + 1) * Rules.DT
	return INF
