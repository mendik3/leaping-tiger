extends SceneTree

var failures := 0
const R := 10.0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1

func input(move := Vector2.ZERO, dodge := false) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	f.dodge = dodge
	return f

func fighter_at(y: float, velocity: Vector3) -> Fighter:
	var f := Fighter.new()
	f.set_animal("tiger")
	f.pos = Vector3(R + 0.7, y, 0)
	f.vel = velocity
	f.state = Fighter.State.KNOCKBACK
	f.state_time = 0.5
	return f

func _initialize() -> void:
	var f := fighter_at(-0.4, Vector3(15, -3, 0))
	f.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(f.state == Fighter.State.KNOCKBACK and f.recovery_time >= 0.0 and f.vel.x < 0.0,
		"below rim: recovery starts and overcomes outward velocity")
	for i in 60:
		f.step(input(), Rules.DT, R)
	check(f.is_in() and f.over_arena(R) and f.pos.y >= 0.0,
		"fighter returns to the arena after recovering below the rim (x %.2f, y %.2f)" % [f.pos.x, f.pos.y])
	var deeper := fighter_at(-2.5, Vector3(3, -8, 0))
	deeper.step(input(Vector2.LEFT, true), Rules.DT, R)
	var stayed_below := deeper.pos.y < 0.0 and deeper.state == Fighter.State.KNOCKBACK
	for i in 45:
		deeper.step(input(), Rules.DT, R)
	check(stayed_below and deeper.is_in() and deeper.over_arena(R) and deeper.pos.y >= 0.0,
		"late recovery from 2.5m below the rim rises back onto the platform")
	var far := fighter_at(0.0, Vector3(8, 0, 0))
	far.pos.x = R + 9.0
	far.step(input(Vector2.LEFT, true), Rules.DT, R)
	for i in 150:
		far.step(input(), Rules.DT, R)
	check(not far.is_in(), "a fighter launched far enough away cannot always recover")
	var late := fighter_at(Rules.RECOVERY_MIN_Y - 0.1, Vector3(2, -2, 0))
	late.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(late.state == Fighter.State.FALLING, "too far below the rim remains a ring-out")
	var smash := fighter_at(-0.4, Vector3(2, -2, 0))
	smash.recovery_time = Rules.RECOVERY_SPENT
	smash.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(smash.state == Fighter.State.FALLING, "Smash still prevents recovery")
	var cooling := fighter_at(-0.1, Vector3(0, -1, 0))
	cooling.dodge_cooldown = 0.06
	cooling.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(cooling.state == Fighter.State.KNOCKBACK, "cooldown does not immediately cancel the remaining save window")
	for i in 5:
		cooling.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(cooling.recovery_time >= 0.0 and cooling.recovery_time < Rules.RECOVERY_SPENT,
		"held dodge recovers when its cooldown expires within the window")
	var grounded := fighter_at(0.0, Vector3.ZERO)
	grounded.pos.x = R - 1.0
	grounded.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(grounded.recovery_time < 0.0 and grounded.pos.y == 0.0, "holding dodge on a grounded slide does not trigger another recovery")
	var under := fighter_at(-4.0, Vector3(-3.0, -1.0, 0))
	under.pos.x = R + 0.02
	under.recovery_time = 0.5
	for i in 12:
		under.step(input(), Rules.DT, R)
		check(under.pos.y < 0.0 and not under.over_arena(R), "descending below the floor cannot snap onto the arena")
	var gentle := fighter_at(-0.2, Vector3(1, 0, 0))
	var powerful := fighter_at(-0.2, Vector3(20, 0, 0))
	gentle.step(input(Vector2.LEFT, true), Rules.DT, R)
	powerful.step(input(Vector2.LEFT, true), Rules.DT, R)
	check(absf(powerful.vel.x) < absf(gentle.vel.x) and powerful.vel.x < 0.0,
		"strong outward knockback weakens the inward Recovery without reversing it")
	for position: Vector2 in [Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12), Vector2(8, 0)]:
		var probe := fighter_at(1.0, Vector3.ZERO)
		probe.pos = Vector3(position.x, 1.0, position.y)
		var expected := -position.normalized()
		probe.step(input(-expected, true), Rules.DT, R)
		var velocity := Vector2(probe.vel.x, probe.vel.z)
		check(velocity.normalized().dot(expected) > 0.999, "recovery from %s heads to the centre despite opposite input" % position)
	var centre := fighter_at(1.0, Vector3.ZERO)
	centre.pos = Vector3(0, 1, 0)
	centre.step(input(Vector2.RIGHT, true), Rules.DT, R)
	check(Vector2(centre.vel.x, centre.vel.z).length() < 0.001, "at the exact centre Recovery has no horizontal push")
	quit(1 if failures else 0)
