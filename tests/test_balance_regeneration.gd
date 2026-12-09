extends SceneTree

func _initialize() -> void:
	var heavy := Fighter.new()
	heavy.set_animal("panda")
	var medium := Fighter.new()
	medium.set_animal("tiger")
	for f: Fighter in [heavy, medium]:
		f.balance = 50.0
		f.since_hit = 0.0
	for tick in int(6.0 * Rules.TICK_RATE):
		heavy.step(InputFrame.new(), Rules.DT, 1000.0)
		medium.step(InputFrame.new(), Rules.DT, 1000.0)
	if heavy.balance != 50.0 or medium.balance <= 50.0:
		printerr("Incorrect regeneration start: heavy=", heavy.balance, " medium=", medium.balance)
		quit(1)
		return
	for tick in int(4.0 * Rules.TICK_RATE):
		heavy.step(InputFrame.new(), Rules.DT, 1000.0)
		medium.step(InputFrame.new(), Rules.DT, 1000.0)
	if heavy.balance <= 50.0 or heavy.balance >= medium.balance:
		printerr("Incorrect regeneration rate: heavy=", heavy.balance, " medium=", medium.balance)
		quit(1)
		return
	print("PASS after 10 seconds: heavy %.2f, medium %.2f" % [heavy.balance, medium.balance])
	quit()
