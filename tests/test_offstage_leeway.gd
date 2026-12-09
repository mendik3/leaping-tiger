extends SceneTree
var failures := 0
const R := 9.0
func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok: failures += 1
func frame(move := Vector2.ZERO, dodge := false, sig := false) -> InputFrame:
	var input := InputFrame.new()
	input.move = move
	input.dodge = dodge
	input.signature = sig
	return input
func _initialize() -> void:
	var duck := Fighter.new()
	duck.set_animal("duck")
	duck.pos = Vector3(R + 2.0, -6.0, 0)
	duck.vel = Vector3(3, -5, 0)
	duck.state = Fighter.State.KNOCKBACK
	duck.state_time = 1.0
	duck.dodge_cooldown = 5.0
	check(duck.can_glide_back(), "Yaya can activate glide six metres below the rim")
	duck.step(frame(Vector2.LEFT, false, true), Rules.DT, R)
	for i in 100:
		duck.step(frame(Vector2.LEFT if duck.pos.x > R - 1.0 else Vector2.ZERO, duck.state == Fighter.State.LEDGE), Rules.DT, R)
		if duck.state == Fighter.State.FALLING or duck.state == Fighter.State.NORMAL: break
	check(duck.is_in() and duck.over_arena(R), "Yaya returns to the stage from deep below it")
	var underneath := Fighter.new()
	underneath.set_animal("duck")
	underneath.pos = Vector3(R + 0.01, -4.0, 0)
	underneath.vel = Vector3(-4, -1, 0)
	underneath.state = Fighter.State.SIGNATURE
	underneath.state_time = 0.5
	for i in 12:
		underneath.step(frame(Vector2.LEFT), Rules.DT, R)
		check(underneath.pos.y < 0.0 and not underneath.over_arena(R), "gliding underneath cannot snap onto the stage")
	var tiger := Fighter.new()
	tiger.set_animal("tiger")
	tiger.pos = Vector3(R + 0.1, 0, 0)
	tiger.step(frame(), Rules.DT, R)
	check(tiger.state == Fighter.State.KNOCKBACK and not tiger.just_fell, "walking off does not immediately ring out")
	for i in 15:
		tiger.step(frame(), Rules.DT, R)
	check(tiger.is_in() and tiger.can_recover(), "still recoverable half a second after falling")
	tiger.step(frame(Vector2.LEFT, true), Rules.DT, R)
	for i in 90:
		tiger.step(frame(Vector2.ZERO, tiger.state == Fighter.State.LEDGE), Rules.DT, R)
	check(tiger.is_in() and tiger.over_arena(R), "Recovery saves a fighter after walking off")
	var smash := Fighter.new()
	smash.set_animal("duck")
	smash.pos = Vector3(R + 1, -0.5, 0)
	smash.state = Fighter.State.KNOCKBACK
	smash.recovery_time = Rules.RECOVERY_SPENT
	smash.step(frame(Vector2.LEFT, true, true), Rules.DT, R)
	check(smash.state == Fighter.State.FALLING, "Smash still prevents an off-stage save")
	quit(1 if failures else 0)
