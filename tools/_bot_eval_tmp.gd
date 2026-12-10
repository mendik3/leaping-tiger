extends SceneTree
func _init() -> void:
	var total := 0
	for course: String in Rules.GOLF_FU_COURSES:
		var holed := 0
		var time := 0.0
		for seed_value in 6:
			var s := RoundSim.new()
			s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], course)
			s.phase = RoundSim.Phase.FIGHT
			var brains := {1: BotBrain.new(11 + seed_value * 7), 2: BotBrain.new(22 + seed_value * 13)}
			var ticks := 0
			while s.phase == RoundSim.Phase.FIGHT and ticks < int(160.0 / Rules.DT):
				var frames := {}
				for id: int in [1, 2]:
					frames[id] = (brains[id] as BotBrain).think_in_sim(s, id)
				s.step(frames)
				ticks += 1
			if (s.hazard as GolfFu).holed:
				holed += 1
				time += ticks * Rules.DT
		total += holed
		print("%-14s holed %d/6, mean %.0f s" % [course, holed, time / maxf(1, holed)])
	print("total holed ", total, "/", 6 * Rules.GOLF_FU_COURSES.size())
	quit()
