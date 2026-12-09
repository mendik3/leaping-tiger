extends SceneTree

var failures := 0
var modes: Array[String] = []

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func advance(g: TutorialGuide, f: Fighter) -> void:
	g.update(Rules.TUTORIAL_PRAISE_TIME + 0.1, f, true)

func _initialize() -> void:
	var g := TutorialGuide.new()
	var f := Fighter.new()
	g.dummy_mode_requested.connect(func(mode: String) -> void: modes.append(mode))
	g.update(0.1, f, true)
	for i in 100:
		f.pos.x += 0.1
		g.update(0.1, f, true)
	advance(g, f)
	check(g.step == g.Lesson.COMBO, "walking starts combo lesson")
	g.event({"t": "combo", "id": 2, "n": 3}, 1)
	check(g.praise <= 0.0, "another fighter's combo is ignored")
	g.event({"t": "combo", "id": 1, "n": 3}, 1)
	advance(g, f)
	g.event({"t": "swing", "id": 1, "spin": false}, 1)
	advance(g, f)
	check(g.step == g.Lesson.SPIN, "charged swing starts spin lesson")
	g.event({"t": "swing", "id": 1, "spin": false}, 1)
	check(g.praise <= 0.0, "partial swing does not pass spin")
	g.event({"t": "swing", "id": 1, "spin": true}, 1)
	advance(g, f)
	g.event({"t": "flash_cut", "id": 1}, 1)
	advance(g, f)
	g.event({"t": "sig", "id": 1}, 1)
	advance(g, f)
	for i in Rules.TUTORIAL_REPEATS:
		f.state = Fighter.State.DODGE
		g.update(0.1, f, true)
		f.state = Fighter.State.NORMAL
		g.update(0.1, f, true)
	advance(g, f)
	check(g.step == g.Lesson.PARRY and modes == ["swings"], "parry lesson starts dummy attacks")
	for i in Rules.TUTORIAL_REPEATS:
		g.event({"t": "parry", "by": 1}, 1)
	advance(g, f)
	check(g.step == g.Lesson.HIT and modes == ["swings", "still"], "hit lesson stops dummy")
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
	check(g.step == g.Lesson.DONE and modes.back() == "still", "recovery completes tutorial")
	print("Tutorial tests: %d failures" % failures)
	quit(1 if failures else 0)
