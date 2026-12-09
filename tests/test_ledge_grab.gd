extends SceneTree

var failures := 0
const R := 9.0

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok: failures += 1

func input(dodge := false) -> InputFrame:
	var frame := InputFrame.new()
	frame.dodge = dodge
	return frame

func incoming() -> Fighter:
	var f := Fighter.new()
	f.set_animal("tiger")
	f.pos = Vector3(R + 0.1, -0.65, 0)
	f.vel = Vector3(-4, 0, 0)
	f.state = Fighter.State.KNOCKBACK
	f.state_time = 1.0
	f.recovery_time = 0.1
	f.prev_dodge = true
	return f

func _initialize() -> void:
	var f := incoming()
	f.step(input(true), Rules.DT, R)
	check(f.state == Fighter.State.LEDGE and f.is_in() and not f.over_arena(R), "recovery catches the rim from below")
	var clone := Fighter.new()
	clone.set_animal("tiger")
	clone.apply_array(f.to_array())
	check(clone.state == Fighter.State.LEDGE and is_equal_approx(clone.state_time, f.state_time), "snapshot preserves hang state")
	f.step(input(true), Rules.DT, R)
	check(f.state == Fighter.State.LEDGE, "holding Recovery does not automatically climb")
	f.step(input(), Rules.DT, R)
	f.step(input(true), Rules.DT, R)
	check(f.state == Fighter.State.NORMAL and f.over_arena(R) and f.pos.y == 0.0, "fresh Dodge press climbs onto the arena")
	check(f.recovery_time < 0.0, "climbing refreshes the next airborne Recovery")
	check(is_equal_approx(f.ledge_grab_cooldown, Rules.LEDGE_GRAB_COOLDOWN) and not f.is_untouchable(),
		"climbing starts the three-second cooldown without invulnerability")
	var saved := Fighter.new()
	saved.set_animal("tiger")
	saved.apply_array(f.to_array())
	check(is_equal_approx(saved.ledge_grab_cooldown, f.ledge_grab_cooldown), "cooldown survives snapshots")
	var check_grab := incoming()
	check_grab.ledge_grab_cooldown = f.ledge_grab_cooldown
	check_grab.step(input(), Rules.DT, R)
	check(check_grab.state != Fighter.State.LEDGE and not check_grab.is_untouchable(),
		"cooldown blocks the next ledge grab")
	for i in int((Rules.LEDGE_GRAB_COOLDOWN + 0.1) * Rules.TICK_RATE):
		f.step(input(), Rules.DT, R)
	check(f.ledge_grab_cooldown == 0.0, "cooldown expires after three seconds")
	var ready := incoming()
	ready.ledge_grab_cooldown = f.ledge_grab_cooldown
	ready.step(input(), Rules.DT, R)
	check(ready.state == Fighter.State.LEDGE, "grabbing is available again after cooldown")
	var bot_fighter := incoming()
	bot_fighter.step(input(true), Rules.DT, R)
	var brain := BotBrain.new(1)
	for i in 3:
		var bot_input := InputFrame.new()
		brain.think(bot_fighter, [], R, bot_input)
		bot_fighter.step(bot_input, Rules.DT, R)
	check(bot_fighter.state == Fighter.State.NORMAL and bot_fighter.over_arena(R), "bots release and climb the ledge")
	var hang := incoming()
	hang.step(input(), Rules.DT, R)
	for i in int((Rules.LEDGE_HANG_TIME + 0.2) * Rules.TICK_RATE):
		hang.step(input(), Rules.DT, R)
		if hang.just_fell: break
	check(hang.state == Fighter.State.FALLING and hang.just_fell, "the grip expires and records a ring-out")
	var deep := incoming()
	deep.pos.y = -Rules.LEDGE_GRAB_DEPTH - 0.1
	deep.step(input(), Rules.DT, R)
	check(deep.state != Fighter.State.LEDGE, "cannot grab from too far below the rim")
	var stunned := incoming()
	stunned.parry_stun_left = 0.5
	stunned.step(input(), Rules.DT, R)
	check(stunned.state != Fighter.State.LEDGE, "parry stun prevents a ledge catch")
	var smashed := incoming()
	smashed.recovery_time = Rules.RECOVERY_SPENT
	smashed.step(input(), Rules.DT, R)
	check(smashed.state != Fighter.State.LEDGE, "a Smash cannot grab the ledge")
	var target := incoming()
	target.step(input(), Rules.DT, R)
	var balance_before := target.balance
	check(target.is_untouchable() and not target.apply_hit(Vector2.RIGHT, 0.5, 1.0),
		"a hanging fighter cannot be hit")
	check(not target.launch(Vector3(5, 2, 0)), "a hanging fighter cannot be launched")
	target.drain_balance(20.0)
	check(target.balance == balance_before and target.state == Fighter.State.LEDGE, "hazards cannot drain Balance while hanging")
	target.step(input(true), Rules.DT, R)
	check(target.state == Fighter.State.NORMAL and not target.is_untouchable(), "protection ends immediately on climbing")
	check(target.apply_hit(Vector2.RIGHT, 0.5, 1.0), "fighter can be hit after climbing")
	quit(1 if failures else 0)
