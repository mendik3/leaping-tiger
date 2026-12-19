class_name GolfFuSolo
extends RefCounted
## One bot alone on a Golf-Fu hole, as test_golf_fu_bots plays it (inputs
## through pack()/unpack(), as on the network), for the moving-floor
## families' bot tests.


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
	for i in ceili(budget / Rules.DT):
		var frame := brain.think_in_sim(s, 1)
		s.step({1: InputFrame.unpack(frame.pack())})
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
