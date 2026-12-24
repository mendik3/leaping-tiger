extends SceneTree
## The Tutorial's lessons (TutorialGuide), first fed events by hand, then
## played through by a scripted Tig-Hu in a real practice Match against Bao.
##   godot --headless --path . --script res://tests/test_tutorial.gd

var failures := 0
var modes: Array[String] = []


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + what)


## Lets the praise (or "No matter") pass, on to the next lesson.
func advance(g: TutorialGuide, f: Fighter) -> void:
	check(g.praise > 0.0, "%s is over" % TutorialGuide.Lesson.keys()[g.step])
	g.update(Rules.TUTORIAL_PRAISE_TIME + 0.1, f, true)


func at(lesson: String) -> TutorialGuide:
	var g := TutorialGuide.new()
	g.dummy_mode_requested.connect(func(mode: String) -> void: modes.append(mode))
	g.jump_to(lesson)
	return g


func in_state(g: TutorialGuide, f: Fighter, state: Fighter.State, y := 0.0) -> void:
	f.state = state
	f.pos.y = y
	g.update(0.1, f, true)


func _initialize() -> void:
	_lessons_in_order()
	_foreign_events()
	_ledge()
	_never_stuck()
	_every_card_has_text()
	await process_frame  # the root is in the tree from here on
	_cards_fit()
	_played_for_real()
	print("Tutorial tests: %d failures" % failures)
	quit(1 if failures else 0)


func _lessons_in_order() -> void:
	modes.clear()
	var g := TutorialGuide.new()
	var f := Fighter.new()
	g.dummy_mode_requested.connect(func(mode: String) -> void: modes.append(mode))
	g.update(0.1, f, true)
	for i in 100:
		f.pos.x += 0.1
		g.update(0.1, f, true)
	advance(g, f)
	check(g.step == g.Lesson.COMBO, "walking starts combo lesson")
	g.event({"t": "combo", "id": 1, "n": 2}, 1)
	check(g.praise <= 0.0, "two hits are not the whole Combo")
	g.event({"t": "combo", "id": 1, "n": 3}, 1)
	advance(g, f)
	g.event({"t": "projectile_cast", "id": 1}, 1)
	check(g.praise <= 0.0, "a halfway release is not the charged Swing")
	g.event({"t": "swing", "id": 1, "spin": false}, 1)
	advance(g, f)
	check(g.step == g.Lesson.PROJECTILE, "charged swing starts the projectile lesson")
	g.event({"t": "swing", "id": 1, "spin": false}, 1)
	g.event({"t": "swing", "id": 1, "spin": true}, 1)
	check(g.praise <= 0.0, "a Swing or spin is not a projectile")
	g.event({"t": "projectile_cast", "id": 1}, 1)
	advance(g, f)
	check(g.step == g.Lesson.SPIN, "the projectile starts the spin lesson")
	g.event({"t": "swing", "id": 1, "spin": false}, 1)
	check(g.praise <= 0.0, "partial swing does not pass spin")
	g.event({"t": "swing", "id": 1, "spin": true}, 1)
	advance(g, f)
	g.event({"t": "flash_cut", "id": 1}, 1)
	advance(g, f)
	g.event({"t": "sig", "id": 1}, 1)
	advance(g, f)
	for i in Rules.TUTORIAL_REPEATS:
		in_state(g, f, Fighter.State.DODGE)
		in_state(g, f, Fighter.State.NORMAL)
	advance(g, f)
	check(g.step == g.Lesson.PARRY and modes == ["swings"], "parry lesson starts dummy attacks")
	for i in Rules.TUTORIAL_REPEATS:
		g.event({"t": "parry", "by": 1}, 1)
	advance(g, f)
	check(g.step == g.Lesson.SHOT_PARRY and modes.back() == "shoots", "then Bao fires at the player")
	g.event({"t": "parry", "by": 1}, 1)
	check(g.praise <= 0.0, "a parried Swing is not a returned projectile")
	g.event({"t": "projectile_parry", "by": 1}, 1)
	check(modes == ["swings", "shoots", "still"], "Bao holds his fire as soon as one is sent back")
	check(Rules.PROJECTILE_RANGE / Rules.PROJECTILE_SPEED < Rules.TUTORIAL_PRAISE_TIME,
		"his last shot has landed before the next lesson")
	advance(g, f)
	check(g.step == g.Lesson.HIT and modes.back() == "still", "the hit lesson keeps him still")
	g.event({"t": "hit", "by": 1}, 1)
	advance(g, f)
	check(g.step == g.Lesson.RECOVERY and modes.back() == "swings", "recovery lesson starts dummy attacks")
	f.state = Fighter.State.KNOCKBACK
	f.recovery_time = Rules.RECOVERY_SPENT
	g.update(0.1, f, true)
	check(g.praise <= 0.0, "Smash is not mistaken for a recovery")
	f.recovery_time = 0.0
	g.update(0.1, f, true)
	advance(g, f)
	check(g.step == g.Lesson.LEDGE and modes.back() == "still", "recovery starts the ledge lesson, Bao still")
	in_state(g, f, Fighter.State.KNOCKBACK, -0.6)
	in_state(g, f, Fighter.State.LEDGE, -0.45)
	in_state(g, f, Fighter.State.NORMAL)
	check(not g.gave_up, "a climb earns the praise")
	advance(g, f)
	check(g.step == g.Lesson.DONE and modes.back() == "still", "the climb completes the tutorial")
	g.update(1000.0, f, true)
	check(g.step == g.Lesson.DONE and g.praise <= 0.0, "and it stays complete")
	check(g.Lesson.DONE <= 14, "14 lessons at most")


## Bao (2) doing it, or doing it to the player, never passes the player's lesson.
func _foreign_events() -> void:
	var bao: Array = [{"t": "combo", "id": 2, "n": 3}, {"t": "swing", "id": 2, "spin": true},
		{"t": "projectile_cast", "id": 2}, {"t": "flash_cut", "id": 2}, {"t": "sig", "id": 2},
		{"t": "parry", "by": 2, "to": 1}, {"t": "projectile_parry", "by": 2}, {"t": "hit", "by": 2, "to": 1}]
	for lesson: String in TutorialGuide.Lesson.keys():
		var g := at(lesson)
		for ev: Dictionary in bao:
			g.event(ev, 1)
		check(g.praise <= 0.0 and g.count == 0, "%s ignores another fighter's events" % lesson)


func _ledge() -> void:
	var f := Fighter.new()
	var g := at("ledge")
	in_state(g, f, Fighter.State.KNOCKBACK, 1.0)
	in_state(g, f, Fighter.State.NORMAL)
	check(g.count == 0, "a knock that stays on the Arena is no try at the ledge")
	in_state(g, f, Fighter.State.KNOCKBACK, -0.5)
	in_state(g, f, Fighter.State.LEDGE, -0.45)
	in_state(g, f, Fighter.State.FALLING, -1.0)
	check(g.praise <= 0.0 and g.count == 1, "losing the grip is one try, no praise")
	for i in Rules.TUTORIAL_LEDGE_TRIES - 1:
		in_state(g, f, Fighter.State.KNOCKBACK, -0.2)
		in_state(g, f, Fighter.State.NORMAL)
	check(g.praise > 0.0 and g.gave_up, "after TUTORIAL_LEDGE_TRIES Bao moves on")
	check(not g.message().contains("Well done"), "without pretending it was done")
	advance(g, f)
	check(g.step == g.Lesson.DONE, "to the end")
	# Bao's patience running out on the ledge still leaves the climb its praise.
	g = at("ledge")
	in_state(g, f, Fighter.State.KNOCKBACK, -0.5)
	in_state(g, f, Fighter.State.LEDGE, -0.45)
	g.update(Rules.TUTORIAL_PATIENCE + 1.0, f, true)
	check(g.praise <= 0.0, "Bao does not move on from a fighter on the ledge")
	in_state(g, f, Fighter.State.NORMAL)
	check(g.praise > 0.0 and not g.gave_up, "a late climb is still well done")


## The lessons that take timing pass by themselves in the end; the others only
## ask for a button.
func _never_stuck() -> void:
	for i: int in TutorialGuide.PATIENT:
		var f := Fighter.new()
		var g := at(TutorialGuide.Lesson.keys()[i])
		g.update(Rules.TUTORIAL_PATIENCE - 0.5, f, true)
		check(g.praise <= 0.0, "Bao is patient")
		g.update(10.0, f, false)
		check(g.praise <= 0.0, "time outside the fight does not count")
		g.update(10.0, f, true, true)
		check(g.praise <= 0.0, "nor does time with a menu open")
		g.update(1.0, f, true)
		advance(g, f)
		check(g.step == i + 1 and not g.gave_up, "%s moves on by itself" % TutorialGuide.Lesson.keys()[i])


func _every_card_has_text() -> void:
	for lesson: String in TutorialGuide.Lesson.keys():
		var text := at(lesson).message()
		print("  %s: %s" % [lesson, text.trim_prefix("MASTER BAO  ·  ")])
		check(text.begins_with("MASTER BAO  ·  ") and not text.contains("%"), "%s has its text" % lesson)
	check(at("projectile").message().contains("Ember Slash"), "Tig-Hu's fireball by name")


## Every card holds its text, and stays clear of the charge bar and the
## Signature icon, on the keyboard and on a gamepad.
func _cards_fit() -> void:
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var view := SubViewport.new()
		view.size = screen
		root.add_child(view)
		var card := TutorialDialogue.new()
		view.add_child(card)
		for pad: bool in [false, true]:
			InputPrompts.gamepad = pad
			InputPrompts.pad_style = "playstation"
			for i in TutorialGuide.Lesson.size():
				card.show_lesson(at(TutorialGuide.Lesson.keys()[i]).message(), i, TutorialGuide.Lesson.DONE)
				var need := card._body.position.y + card._body.get_minimum_size().y
				var height := card.offset_bottom - card.offset_top
				check(need <= height - 8.0, "%s fits its card (%d of %d px)" % [TutorialGuide.Lesson.keys()[i], need, height])
				check(height < 240.0, "%s is a short card (%d px)" % [TutorialGuide.Lesson.keys()[i], height])
			check(card.offset_right <= screen.x * 0.5 - 160.0, "clear of the charge bar at %s" % screen)
		InputPrompts.gamepad = false
		InputPrompts.pad_style = "xbox"
		view.free()


# --- Played for real ---------------------------------------------------------------

const LAG := 2  ## ticks Bao's inputs take to reach him, as in a Room

var _k := 0  ## ticks into the current lesson


## Every lesson passed by a scripted player's inputs alone, in a practice Match
## with Bao's own brain, his inputs late as in a Room.
func _played_for_real() -> void:
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": Rules.TUTORIAL_ANIMAL}, {"id": 2, "animal": Rules.TRAINING_DUMMY_ANIMAL}],
		Rules.TRAINING_ARENA, false, false, 5, true)
	var brain := BotBrain.new(9)
	brain.mode = "still"
	var g := TutorialGuide.new()
	g.dummy_mode_requested.connect(func(mode: String) -> void: brain.mode = mode)
	var late: Array[InputFrame] = []
	var step := -1
	for tick in 240 * Rules.TICK_RATE:
		var sim := m.sim
		var me: Fighter = sim.fighters[1]
		if g.step != step:
			if step >= 0:
				print("  %s passed after %.1f s" % [g.Lesson.keys()[step], _k * Rules.DT])
			step = g.step
			_k = 0
		if g.step == g.Lesson.DONE:
			break
		late.append(brain.think_in_sim(sim, 2))
		var bao: InputFrame = late.pop_front() if late.size() > LAG else InputFrame.new()
		m.step({1: _play(g, sim, me), 2: bao})
		_k += 1
		for ev: Dictionary in m.events:
			g.event(ev, 1)
		g.update(Rules.DT, me if sim == m.sim else m.sim.fighters[1], m.sim.phase == RoundSim.Phase.FIGHT)
		if g.gave_up:
			check(false, "%s is passed by playing it, not by waiting" % g.Lesson.keys()[g.step])
			g.gave_up = false
	check(g.step == g.Lesson.DONE, "the whole Tutorial can be played to its end (stopped at %s)" % g.Lesson.keys()[g.step])


func _play(g: TutorialGuide, sim: RoundSim, me: Fighter) -> InputFrame:
	var f := InputFrame.new()
	if sim.phase != RoundSim.Phase.FIGHT:
		_k = 0
		return f
	var bao: Fighter = sim.fighters[2]
	var to := Vector2(bao.pos.x - me.pos.x, bao.pos.z - me.pos.z)
	f.aim = to.normalized()
	if g.praise > 0.0:
		if me.state == Fighter.State.KNOCKBACK and me.pos.y < 0.0:
			f.dodge = true
		return f
	var charge := me.charge * me.stat("charge_time")
	match g.step:
		g.Lesson.MOVE:
			f.move = Vector2(0, 1) if _k % 120 < 60 else Vector2(0, -1)
		g.Lesson.COMBO:
			f.swing = _k % 8 < 2
		g.Lesson.SWING:
			f.swing = _k % 90 < 50  # past the middle of the bar
			if me.state == Fighter.State.CHARGING and me.charge > 0.75:
				f.swing = false
		g.Lesson.PROJECTILE:
			f.swing = not Rules.projectile_ready(me.charge, me.stat("charge_time")) or me.state != Fighter.State.CHARGING
			if me.state == Fighter.State.PROJECTILE:
				f.swing = false
		g.Lesson.SPIN:
			f.swing = me.charge < Rules.FULL_CHARGE and me.state in [Fighter.State.NORMAL, Fighter.State.CHARGING]
		g.Lesson.FLASH_CUT:
			f.swing = true
			f.dodge = charge > 0.0 and me.charge >= Rules.FULL_CHARGE
			f.aim = -Vector2(me.pos.x, me.pos.z).normalized()
		g.Lesson.SIGNATURE:
			f.signature = _k % 30 < 2
			f.aim = -Vector2(me.pos.x, me.pos.z).normalized()
		g.Lesson.DODGE:
			f.dodge = _k % 70 < 2
			f.move = -Vector2(me.pos.x, me.pos.z).normalized()
		g.Lesson.PARRY:
			if to.length() > 1.4:
				f.move = to.normalized()
			f.parry = bao.state == Fighter.State.CHARGING and bao.state_time > Rules.DUMMY_SWING_CHARGE - 0.1
		g.Lesson.SHOT_PARRY:
			for shot: Dictionary in sim.projectiles:
				var gap: Vector2 = Vector2(me.pos.x, me.pos.z) - (shot["pos"] as Vector2)
				if int(shot["owner"]) == 2 and gap.length() < 2.6:
					f.parry = true
		g.Lesson.HIT:
			if to.length() > 1.4:
				f.move = to.normalized()
			f.swing = to.length() <= 1.6 and _k % 8 < 2
		g.Lesson.RECOVERY:
			if to.length() > 1.4 and me.state == Fighter.State.NORMAL:
				f.move = to.normalized()
			f.dodge = me.can_recover()
		g.Lesson.LEDGE:
			if me.state == Fighter.State.NORMAL:
				f.move = Vector2(me.pos.x, me.pos.z + 0.01).normalized()
			elif me.state == Fighter.State.KNOCKBACK:
				f.dodge = me.pos.y < -0.8
			elif me.state == Fighter.State.LEDGE:
				f.dodge = me.state_time > 0.5
	return f
