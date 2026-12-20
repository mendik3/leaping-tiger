class_name GolfFuTestKitA
extends RefCounted
## Builder A's test helpers (docs/golf-fu-engine.md): a lone bot on a hole.


## One bot alone on hole `id`, mid-fight: the seconds it takes to hole out
## (INF if it does not within `budget`). Inputs go through pack()/unpack(),
## Rules.NET_INPUT_DELAY ticks late, as in a Room (GolfFuSolo.Late).
static func solo(id: String, animal: String, budget: float, seed_value := 1) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], id)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brain := BotBrain.new(seed_value)
	var late := GolfFuSolo.Late.new(Rules.NET_INPUT_DELAY)
	for i in ceili(budget / Rules.DT):
		s.step({1: late.feed(brain.think_in_sim(s, 1))})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return s.fight_time if course.holed else INF
