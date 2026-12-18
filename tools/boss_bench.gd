extends SceneTree
## Bot-only Boss Rushes, to tune Boss difficulty: how often a team of bots beats
## each Boss, how long it takes, its Ring-outs and Smashes (bots dodge better
## than people, so treat it as an upper bound on how easy a fight is). Headless:
##   godot --headless --path . --script res://tools/boss_bench.gd
## BOSSES=dragon picks Bosses, TEAMS=2,4 the team sizes, RUNS=N the matches
## per team (default 4), SEED=N shifts every seed (for a fresh sample).
const ANIMALS: Array[String] = ["tiger", "panda", "crane", "rabbit"]
func _init() -> void:
	for boss_id: String in (OS.get_environment("BOSSES").split(",") if OS.get_environment("BOSSES") != "" else PackedStringArray(Rules.BOSS_ORDER)):
		var teams: Array[int] = [2, 4]
		if OS.get_environment("TEAMS") != "":
			teams.clear()
			for t: String in OS.get_environment("TEAMS").split(","):
				teams.append(int(t))
		var runs := int(OS.get_environment("RUNS")) if OS.get_environment("RUNS") != "" else 4
		var shift := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 0
		for team: int in teams:
			var wins := 0
			var lines: Array[String] = []
			for r: int in runs:
				var run := r + shift
				var m := MatchSim.new()
				var entries: Array[Dictionary] = []
				for k in team:
					entries.append({"id": k + 1, "animal": ANIMALS[(k + run) % ANIMALS.size()]})
				m.setup(entries, "", false, false, 900 + run * 31 + team, false, 3, false, false, boss_id)
				var brains := {}
				for k in team:
					brains[k + 1] = BotBrain.new(500 + run * 10 + k)
				var ringouts := 0
				var smashes := 0
				var sunk := 0
				var spat := 0
				var grabs := 0
				var flinches := 0  # the Marionette Nian's
				var bursts := 0
				var golfs := 0
				var ticks := 0
				for k in 420 * Rules.TICK_RATE:
					var inputs := {}
					for id: int in brains:
						inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
					m.step(inputs)
					ticks += 1
					for e: Dictionary in m.events:
						var t := String(e["t"])
						if t == "ringout":
							ringouts += 1
						elif t == "dragon_pearl_sunk":
							sunk += 1
						elif t == "dragon_pearl_rejected":
							spat += 1
						elif t == "dragon_grab":
							grabs += 1
						elif t in ["boar_hit", "ai_shot_hit", "ai_sweep_hit", "octopus_hit", "dragon_hit", "nian_hit"] and bool(e.get("smash", false)):
							smashes += 1
						elif t == "nian_flinch":
							flinches += 1
						elif t == "firecracker_burst":
							bursts += 1
						elif t == "firecracker_hit":
							golfs += 1
					if m.finished:
						break
				var b: Boss = m.sim.boss
				var won := b.is_defeated()
				if won:
					wins += 1
				var line := "%s %5.0fs ringouts %2d smashes %2d boss %3.0f%%" % ["WIN " if won else ("LOSS" if m.finished else "TIME"),
					ticks * Rules.DT, ringouts, smashes, 100.0 * b.health / b.max_health]
				if b is DragonBoss:
					line += "  Pearl sunk %2d spat out %2d grabbed %2d" % [sunk, spat, grabs]
				if b is NianBoss:
					line += " strings %d golfs %2d bursts %2d flinches %2d" % [(b as NianBoss).strings_left(), golfs, bursts, flinches]
				lines.append(line)
			print("%s, %d bots: team won %d/%d" % [boss_id, team, wins, runs])
			for l in lines:
				print("    " + l)
	quit()
