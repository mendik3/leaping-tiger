extends RefCounted
## Lantern Raft: cargo crates (LooseProps) that weigh on the deck.

const ID := "lantern_raft"

var t: RuleTests


func _crates(sim: RoundSim) -> LooseProps:
	return sim.hazard.get("crates") as LooseProps


func _target(sim: RoundSim) -> Vector2:
	return sim.hazard.call("target_tilt", sim) as Vector2


func _sway(sim: RoundSim) -> Vector2:
	return (sim.hazard.get_script() as GDScript).call("sway", sim.fight_time) as Vector2


func test_crates_start_balanced() -> void:
	print("lantern raft crates: three crates, balanced, change nothing at the start")
	var sim := t.fight_on(ID, Vector3(5, 0, 0), Vector3(-5, 0, 0))
	var c := _crates(sim)
	t.check(c.count() == 3, "three crates on deck")
	var pull := Vector2.ZERO
	for i in c.count():
		pull += c.pos[i]
	t.check(pull.length() < 0.01, "their weight cancels out (%.3f)" % pull.length())
	t.check(_target(sim).distance_to(_sway(sim)) < 0.001, "the deck leans only with the sway")
	t.done()


func test_crate_overboard_tips_the_deck() -> void:
	print("lantern raft crates: a crate shoved overboard tips the deck the other way")
	var sim := t.fight_on(ID, Vector3(5, 0, 0), Vector3(-5, 0, 0))
	var c := _crates(sim)
	var gone: Vector2 = c.pos[0]
	c.state[0] = LooseProps.GONE
	var lean := _target(sim) - _sway(sim)
	t.check(lean.dot(-gone.normalized()) > 0.1, "the deck leans away from the lost crate (%.2f)" % lean.dot(-gone.normalized()))
	t.check(lean.length() < Rules.RAFT_GRIP, "but by itself not past the grip (%.2f)" % lean.length())
	t.done()


func test_swing_shoves_a_crate_overboard() -> void:
	print("lantern raft crates: a spin shoves a crate over the side")
	var spot: Vector2 = Rules.RAFT_CRATE_SPOTS[0]
	var dir := spot.normalized()
	var at := spot - dir * 1.3
	var sim := t.fight_on(ID, Vector3(at.x, 0, at.y), Vector3(-6, 0, 0))
	var c := _crates(sim)
	var full := int(ceilf((sim.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	t.swing_at(sim, full, dir)
	var fell := false
	for k in 90:
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "prop_fall" and String(ev["k"]) == "crate" and int(ev["i"]) == 0:
				fell = true
	t.check(fell and not c.is_on(0), "crate 0 went overboard")
	t.done()


func test_crates_slide_downhill() -> void:
	print("lantern raft crates: crates slide toward the low side once the deck tips")
	var sim := t.fight_on(ID, Vector3(8, 0, 0), Vector3(7.5, 0, 0.8))
	var c := _crates(sim)
	var before: Array[Vector2] = c.pos.duplicate()
	for k in 90:
		sim.step({})
	var moved := 0
	for i in c.count():
		if c.pos[i].x > before[i].x + 0.3:
			moved += 1
	t.check(moved == c.count(), "every crate slid toward the heavy side (+x)")
	t.done()


func test_crate_bonks_a_fighter() -> void:
	print("lantern raft crates: a crate swung into a fighter knocks it back")
	var spot: Vector2 = Rules.RAFT_CRATE_SPOTS[1]
	var sim := t.fight_on(ID, Vector3(spot.x + 1.2, 0, spot.y), Vector3(spot.x - 2.0, 0, spot.y))
	var f2: Fighter = sim.fighters[2]
	t.swing_at(sim, 20, Vector2(-1, 0))
	var hit := false
	for k in 15:
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "prop_hit" and int(ev["to"]) == 2:
				hit = f2.state == Fighter.State.KNOCKBACK
	t.check(hit, "fighter 2 was bonked by the crate")
	t.done()


func test_crates_sync_and_old_snapshots() -> void:
	print("lantern raft crates: crates ride in the snapshot after the tilt")
	var sim := t.fight_on(ID, Vector3(8, 0, 0), Vector3(7.5, 0, 0.8))
	for k in 60:
		sim.step({})
	var client := Hazard.make(ID)
	client.apply_array(sim.hazard.to_array())
	t.check(client.to_array() == sim.hazard.to_array(), "round trip")
	var old := Hazard.make(ID)
	old.apply_array([0.2, 0.1])
	t.check((old.get("crates") as LooseProps).pos[2] == Rules.RAFT_CRATE_SPOTS[2], "a tilt-only array leaves the crates in place")
	t.done()
