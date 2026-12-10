extends SceneTree
func _init() -> void:
	for course: String in OS.get_cmdline_user_args():
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], course)
		s.phase = RoundSim.Phase.FIGHT
		var brains := {1: BotBrain.new(11), 2: BotBrain.new(22)}
		var c := s.hazard as GolfFu
		for ticks in int(60.0 / Rules.DT):
			if s.phase != RoundSim.Phase.FIGHT:
				break
			var frames := {}
			for id: int in [1, 2]:
				frames[id] = (brains[id] as BotBrain).think_in_sim(s, id)
			s.step(frames)
			if ticks % int(5.0 / Rules.DT) == 0:
				var line := "%s t=%4.1f" % [course, ticks * Rules.DT]
				for id: int in [1, 2]:
					var f: Fighter = s.fighters[id]
					var b := c.ball_for(id)
					line += " | f%d (%.1f,%.1f) st%d ball (%.1f,%.1f,%.1f) v%.1f strokes %d" % [id, f.pos.x, f.pos.z, f.state, b.pos.x, b.pos.z, b.pos.y, Vector2(b.vel.x, b.vel.z).length(), c.strokes[id]]
				print(line)
	quit()
