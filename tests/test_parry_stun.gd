extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok: failures += 1

func _initialize() -> void:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "duck"}, {"id": 2, "animal": "panda"}], "dojo")
	sim.phase = RoundSim.Phase.FIGHT
	var attacker: Fighter = sim.fighters[1]
	var defender: Fighter = sim.fighters[2]
	attacker.pos = Vector3.ZERO
	defender.pos = Vector3(1, 0, 0)
	defender.state = Fighter.State.PARRY
	defender.state_time = 0.01
	var result := sim._strike(attacker, defender, Vector2.RIGHT, 0.5, 1.0, 1.0, 1.0, false)
	check(result == RoundSim.PARRIED and attacker.state == Fighter.State.KNOCKBACK and attacker.vel.x < 0.0,
		"parry knocks attacker back")
	var ordinary_speed := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, 0.5) * Rules.PARRY_PUSH_POWER / attacker.stat("weight")
	check(is_equal_approx(absf(attacker.vel.x), ordinary_speed), "ordinary parry keeps its normal strength")
	check(attacker.parry_stun_left > 0.0 and not attacker.can_recover() and not attacker.can_glide_back(),
		"stun prevents Recovery and umbrella")
	var snapshot := attacker.to_array()
	var copy := Fighter.new()
	copy.set_animal("duck")
	copy.apply_array(snapshot)
	check(is_equal_approx(copy.parry_stun_left, attacker.parry_stun_left), "stun survives snapshot")
	for i in 10:
		var pressed := InputFrame.new()
		pressed.signature = true
		pressed.dodge = true
		attacker.step(pressed, Rules.DT, 1000.0)
	check(attacker.state == Fighter.State.KNOCKBACK and attacker.sig_cooldown <= 0.0,
		"escape inputs cannot cancel the stun")
	for i in int((Rules.PARRY_STUN_TIME + 1.0) * Rules.TICK_RATE):
		attacker.step(InputFrame.new(), Rules.DT, 1000.0)
	check(attacker.parry_stun_left == 0.0 and attacker.state == Fighter.State.NORMAL,
		"stun expires and fighter can act")
	quit(1 if failures else 0)
