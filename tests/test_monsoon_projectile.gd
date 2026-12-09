extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok: failures += 1
func _initialize() -> void:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "elephant"}, {"id": 2, "animal": "tiger"}], "dojo")
	sim.phase = RoundSim.Phase.FIGHT
	var e: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	e.pos = Vector3.ZERO
	t.pos = Vector3(0, 0, -8.0)
	var started := false
	var hit := false
	var restore: RoundSim
	var saved_at := -1
	for i in 45:
		var f := InputFrame.new()
		f.aim = Vector2(0, -1) if i < 16 else Vector2(1, 0)
		f.signature = i == 0
		sim.step({1:f})
		for ev in sim.events:
			if ev.get("t", "") == "note_start":
				started = true
				restore = SimState.restore(SimState.capture(sim)) as RoundSim
				saved_at = i
			if ev.get("t", "") == "hit" and ev.get("by", 0) == 1 and ev.get("to", 0) == 2:
				hit = true
		if restore != null and i > saved_at:
			restore.step({1:f})
			check(SimState.checksum(SimState.capture(sim)) == SimState.checksum(SimState.capture(restore)), "rollback replay matches")
		if hit: break
	check(started, "note launched")
	check(hit and t.balance < Rules.BALANCE_MAX, "note hits a distant fighter in its original direction")
	check(sim.hazard.slippery(Vector3(0, 0, -1.8)) and sim.hazard.slippery(Vector3(0, 0, -5.8)), "water covers a long trail")
	check(not sim.hazard.slippery(Vector3(4, 0, 0)), "water does not spread sideways")
	quit(1 if failures else 0)
