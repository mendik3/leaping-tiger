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


## The first fighter (by id) standing on its feet, in: one a test may move
## (a rollback check's poke).
static func standing(s: RoundSim) -> Fighter:
	for id: int in s.fighters:
		var f: Fighter = s.fighters[id]
		if f.is_in() and f.state == Fighter.State.NORMAL and absf(f.pos.y) < 0.01:
			return f
	return s.fighters.values()[0]
