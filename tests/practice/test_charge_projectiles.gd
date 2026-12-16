extends RefCounted

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


func test_every_fighter_has_a_small_reachable_release_window() -> void:
	for animal: String in Rules.ANIMALS:
		var s := Kit.sim("dojo", [Vector3(-3, 0, 0), Vector3(3, 0, 0)], [animal])
		var f: Fighter = s.fighters[1]
		var time := f.stat("charge_time")
		var choices := 0
		for tick in range(1, ceili(time / Rules.DT)):
			if Rules.projectile_ready(tick * Rules.DT / time, time):
				choices += 1
		t.check(choices in [4, 5], "%s has four or five release ticks (%d)" % [animal, choices])
		_release(s, 1, 0.5)
		t.check(Kit.of(Kit.run(s, {}, 4), "projectile_cast").size() == 1, "%s fires a projectile" % animal)
	t.done()


func test_release_outside_the_window_keeps_swing_and_spin() -> void:
	for charge in [0.32, 0.66, 1.0]:
		var s := Kit.sim("dojo", [Vector3(-3, 0, 0), Vector3(3, 0, 0)], ["tiger"])
		_release(s, 1, charge)
		var swings := Kit.of(s.events, "swing")
		t.check(swings.size() == 1 and bool(swings[0]["spin"]) == (charge == 1.0), "release at %.2f keeps its normal Swing" % charge)
	t.done()


func test_parry_returns_the_projectile_and_rollback_replays_it() -> void:
	var s := Kit.sim("dojo", [Vector3(-3, 0, 0), Vector3(1, 0, 0)], ["tiger", "panda"])
	_release(s, 1, 0.5)
	var evs := Kit.run(s, {}, 5)
	t.check(Kit.of(evs, "projectile_cast").size() == 1, "Tig-Hu releases an Ember Slash before contact")
	var restored := SimState.restore(SimState.capture(s)) as RoundSim
	evs = Kit.run(s, {2: Kit.parry()}, 16)
	Kit.run(restored, {2: Kit.parry()}, 16)
	t.check(Kit.of(evs, "projectile_parry").size() == 1, "a timed Parry reflects the projectile")
	var hits := Kit.of(evs, "hit")
	t.check(hits.size() == 1 and int(hits[0]["by"]) == 2 and int(hits[0]["to"]) == 1,
		"the return strikes the original caster")
	t.check(SimState.checksum(SimState.capture(s)) == SimState.checksum(SimState.capture(restored)),
		"restoring the airborne shot reproduces its reflection and hit")
	t.done()


func test_projectile_knocks_the_gong_golf_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-4, 0, 0), Vector3(6, 0, 4)], ["tiger"], {1: 0, 2: 1})
	_release(s, 1, 0.5)
	var hits := Kit.of(Kit.run(s, {}, 16), "gong_ball_hit")
	t.check(hits.size() == 1 and (s.hazard as GongGolf).ball.vel.x > 0.0, "a ranged shot moves the Gongball's ball")
	t.done()


func test_bao_returns_projectiles_in_the_parry_dummy_mode() -> void:
	var room := Room.new("PARRY")
	room.add_player(1, "Tig-Hu", "tiger")
	room.set_training("parries")
	room.start_match()
	var s := room.sim
	s.phase = RoundSim.Phase.FIGHT
	var brain := BotBrain.new(7)
	brain.mode = "parries"
	var bao: Fighter = s.fighters[Rules.BOT_ID_BASE]
	(s.fighters[1] as Fighter).pos = Vector3(-3.2, 0, 0)
	bao.pos = Vector3(3.2, 0, 0)
	_release(s, 1, 0.5)
	var evs: Array = []
	for tick in 16:
		var bot_input := brain.think_in_sim(s, bao.id).quantized()
		s.step({bao.id: bot_input})
		evs.append_array(s.events)
	t.check(Kit.of(evs, "projectile_parry").size() == 1, "Bao reflects with no human Parry input")
	t.check(bao.balance == Rules.BALANCE_MAX, "Bao loses no Balance when the shot hits his guard")
	t.done()


func test_parry_rally_keeps_increasing_the_speed() -> void:
	var s := Kit.sim("dojo", [Vector3(-4, 0, 0), Vector3(4, 0, 0)])
	var speeds: Array[float] = []
	for returns in [0, 4, 8]:
		s.projectiles = [{"id": 0, "owner": 1, "animal": "tiger", "power": 1.0,
			"pos": Vector2.ZERO, "dir": Vector2.RIGHT, "left": Rules.PROJECTILE_RANGE, "returns": returns}]
		s.step({})
		var at: Vector2 = s.projectiles[0]["pos"]
		speeds.append(at.x / Rules.DT)
	t.check(is_equal_approx(speeds[0], Rules.PROJECTILE_SPEED) and speeds[2] > speeds[1] and speeds[1] > speeds[0],
		"the projectile is still getting faster after the fourth Parry")
	t.done()


func _release(s: RoundSim, id: int, charge: float) -> void:
	var f: Fighter = s.fighters[id]
	var frame := Kit.frame(Vector2.ZERO, Vector2.RIGHT)
	frame.swing = true
	while f.charge < charge - 0.0001:
		s.step({id: frame})
	frame.swing = false
	s.step({id: frame})
