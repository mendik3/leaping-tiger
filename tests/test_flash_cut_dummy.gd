extends SceneTree

func _initialize() -> void:
	var fighter := Fighter.new()
	fighter.set_animal("panda")
	var brain := BotBrain.new(1)
	brain.mode = "cuts"
	var cuts := 0
	for i in 360:
		var frame := InputFrame.new()
		brain.think(fighter, [{"pos": Vector3(3, 0, 0), "state": Fighter.State.NORMAL}], 1000.0, frame)
		fighter.step(frame, Rules.DT, 1000.0)
		if fighter.cut_started:
			cuts += 1
	print("Flash Cut practice: %d dashes" % cuts)
	quit(0 if cuts >= 2 else 1)
