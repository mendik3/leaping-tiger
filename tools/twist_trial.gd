extends SceneTree
## Trial run for Twists and Signatures: plays many 4-fighter rounds in the
## shared simulation with simple scripted fighters, once with twists off and
## once on, and prints what happened. Not a test: a balancing aid.
##   godot --headless --path . --script res://tools/twist_trial.gd -- [rounds] [seed]

const MAX_ROUND := 140.0  ## seconds; a round still going is cut off


class Brain:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var hold: float = 0.0


var _rng := RandomNumberGenerator.new()
var _no_sig: bool = false  ## "nosig": fighters never use signatures (a baseline)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var rounds := int(args[0]) if args.size() > 0 else 200
	var seed_value := int(args[1]) if args.size() > 1 else 1
	_no_sig = args.size() > 2 and args[2] == "nosig"
	for on: bool in [false, true]:
		_rng.seed = seed_value
		_report(on, _play(rounds, on))
	quit(0)


func _play(rounds: int, twists_on: bool) -> Dictionary:
	var st := {"rounds": 0, "length": 0.0, "sudden_death": 0, "draws": 0,
		"twists": {}, "twist_ringouts": {}, "coconut_hits": 0, "peach_taken": 0,
		"sig_used": {}, "sig_hits": {}, "wins": {}, "played": {}, "parries": 0}
	var animals: Array = Rules.ANIMALS.keys()
	for r in rounds:
		var sim := RoundSim.new()
		var entries: Array = []
		var picks := animals.duplicate()
		for i in 4:
			var a := String(picks.pop_at(_rng.randi_range(0, picks.size() - 1)))
			entries.append({"id": i + 1, "animal": a})
			_bump(st["played"], a)
		sim.setup(entries, String(Rules.ARENAS.keys()[_rng.randi_range(0, Rules.ARENAS.size() - 1)]))
		sim.twists.enabled = twists_on
		sim.twists.seed_with(_rng.randi())
		var brains := {}
		for id in sim.fighters:
			var b := Brain.new()
			b.rng.seed = _rng.randi()
			brains[id] = b
		var twist_running := ""
		var twist_end_time := -10.0
		while sim.phase != RoundSim.Phase.OVER and sim.fight_time < MAX_ROUND:
			var inputs := {}
			for id in sim.fighters:
				inputs[id] = _think(sim, sim.fighters[id] as Fighter, brains[id] as Brain)
			sim.step(inputs)
			for ev: Dictionary in sim.events:
				match String(ev["t"]):
					"twist":
						twist_running = String(ev["k"])
						_bump(st["twists"], twist_running)
					"twist_end":
						twist_end_time = sim.fight_time
					"twist_fx":
						if String(ev["k"]) == "peach":
							st["peach_taken"] = int(st["peach_taken"]) + 1
					"hit":
						if bool(ev.get("twist", false)):
							st["coconut_hits"] = int(st["coconut_hits"]) + 1
						elif bool(ev.get("sig", false)):
							_bump(st["sig_hits"], (sim.fighters[int(ev["by"])] as Fighter).animal)
					"sig":
						_bump(st["sig_used"], (sim.fighters[int(ev["id"])] as Fighter).animal)
					"parry":
						st["parries"] = int(st["parries"]) + 1
					"ringout":
						# A ring-out during a twist or within 2 s after counts for it.
						var k := sim.twists.kind if sim.twists.kind != "" else (twist_running if sim.fight_time - twist_end_time < 2.0 else "")
						if k != "":
							_bump(st["twist_ringouts"], k)
		st["rounds"] = int(st["rounds"]) + 1
		st["length"] = float(st["length"]) + sim.fight_time
		if sim.sudden_death:
			st["sudden_death"] = int(st["sudden_death"]) + 1
		if sim.is_draw:
			st["draws"] = int(st["draws"]) + 1
		elif sim.winner != RoundSim.NO_WINNER:
			_bump(st["wins"], (sim.fighters[sim.winner] as Fighter).animal)
	return st


## A simple fighter: walks at the nearest opponent, swings in reach, parries
## a charging neighbour now and then, uses its signature when someone is close,
## stays off the edge, grabs a peach and steps out from under coconuts.
func _think(sim: RoundSim, me: Fighter, b: Brain) -> InputFrame:
	var f := InputFrame.new()
	if not me.is_in():
		return f
	if not _no_sig and me.state == Fighter.State.KNOCKBACK and me.sig_kind() == "flap" and me.can_signature():
		f.move = Vector2(-me.pos.x, -me.pos.z).normalized()
		f.signature = true
		return f
	var best := INF
	var target: Fighter = null
	for id in sim.fighters:
		var o: Fighter = sim.fighters[id]
		if o == me or not o.is_in():
			continue
		var d := o.pos.distance_to(me.pos)
		if d < best:
			best = d
			target = o
	if target == null:
		return f
	var to := Vector2(target.pos.x - me.pos.x, target.pos.z - me.pos.z)
	f.aim = to.normalized()
	if to.length() > me.stat("reach") * 0.8:
		f.move = to.normalized()
	var tw := sim.twists
	if tw.kind == "peach":
		var p := tw.peach - Vector2(me.pos.x, me.pos.z)
		if p.length() < 5.0:
			f.move = p.normalized()
	for d: Array in tw.drops:
		var away := Vector2(me.pos.x - float(d[0]), me.pos.z - float(d[1]))
		if float(d[2]) > 0.0 and float(d[2]) < Rules.COCONUT_WARN and away.length() < Rules.COCONUT_RADIUS + 0.6:
			f.move = away.normalized() if away.length() > 0.01 else Vector2(1, 0)
	var from_centre := Vector2(me.pos.x, me.pos.z)
	if from_centre.length() > sim.arena_radius - 1.5:
		f.move = (f.move - from_centre.normalized() * 1.5).normalized()
	if b.hold > 0.0:
		b.hold -= Rules.DT
		f.swing = b.hold > 0.0
	elif to.length() < me.stat("reach") + 0.5 and b.rng.randf() < 0.15:
		b.hold = b.rng.randf_range(0.1, 1.0)
		f.swing = true
	f.dodge = b.rng.randf() < 0.01
	if target.state == Fighter.State.CHARGING and to.length() < target.stat("reach") + 1.0 and b.rng.randf() < 0.06:
		f.parry = true
		f.swing = false
	if not _no_sig and me.can_signature() and to.length() < 4.0 and b.rng.randf() < 0.03:
		f.signature = true
		f.swing = false
	return f


func _bump(d: Dictionary, key: String) -> void:
	d[key] = int(d.get(key, 0)) + 1


func _report(on: bool, st: Dictionary) -> void:
	var n := maxi(1, int(st["rounds"]))
	print("\n=== twists %s: %d rounds ===" % ["ON" if on else "OFF", n])
	print("average round %.1f s, sudden death in %d%%, draws %d, parries %d" % [
		float(st["length"]) / n, 100 * int(st["sudden_death"]) / n, int(st["draws"]), int(st["parries"])])
	if on:
		print("twists run: %s" % str(st["twists"]))
		print("ring-outs during a twist (or 2 s after): %s" % str(st["twist_ringouts"]))
		print("coconut hits: %d, peaches taken: %d of %d" % [int(st["coconut_hits"]), int(st["peach_taken"]),
			int((st["twists"] as Dictionary).get("peach", 0))])
	print("animal      played  win%%  sig uses  sig hits")
	for a: String in Rules.ANIMALS:
		var played := int((st["played"] as Dictionary).get(a, 0))
		print("%-10s  %6d  %4d  %8d  %8d" % [a, played,
			100 * int((st["wins"] as Dictionary).get(a, 0)) / maxi(1, played),
			int((st["sig_used"] as Dictionary).get(a, 0)), int((st["sig_hits"] as Dictionary).get(a, 0))])
