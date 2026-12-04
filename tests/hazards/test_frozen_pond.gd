extends RefCounted
## Frozen Pond: ice in the middle makes knockback slide further.

const ID := "frozen_pond"

var t: RuleTests


## How far a fighter travels from a hit before it stands up again, with a hazard.
func _slide(hz: Hazard, start: Vector3, dir: Vector2, charge: float) -> float:
	var f := t.fighter("heavy", start)
	f.apply_hit(dir, charge, 1.0)
	for i in 300:
		f.step(t.frame(), Rules.DT, 1000.0, hz)
		if f.state == Fighter.State.NORMAL:
			break
	return Vector2(f.pos.x - start.x, f.pos.z - start.z).length()


func test_ice_is_the_middle_snow_is_the_rim() -> void:
	print("frozen pond: ice in the middle, snow at the rim")
	var hz := Hazard.make(ID)
	t.check(hz.arena_id == ID, "the frozen pond has its own hazard")
	t.check(hz.friction_mult(Vector3.ZERO) == Rules.ICE_FRICTION_MULT, "the centre is ice")
	t.check(hz.friction_mult(Vector3(0, 0, Rules.ICE_RADIUS - 0.01)) == Rules.ICE_FRICTION_MULT, "just inside the pond is ice")
	t.check(hz.friction_mult(Vector3(Rules.ICE_RADIUS + 0.01, 0, 0)) == 1.0, "just outside the pond is snow")
	t.check(Rules.ICE_RADIUS < Rules.SPAWN_RADIUS, "fighters spawn on snow")
	t.check(Rules.ICE_RADIUS > Rules.SUDDEN_DEATH_MIN_RADIUS, "sudden death leaves only ice")
	var n := Rules.ICE_THIN_SPOTS.size()
	var empty := hz.to_array().slice(n).all(func(v: Variant) -> bool: return is_zero_approx(float(v)))
	t.check(hz.to_array().slice(0, n) == [0, 0, 0, 0] and empty,
		"only the thin ice's cracks and frost cracks are synced, none at the start")
	t.done()


func test_hit_on_ice_slides_further() -> void:
	print("frozen pond: a hit on ice slides clearly further than on snow")
	var hz := Hazard.make(ID)
	# Across the pond (from x = -4 towards +x) versus along the snowy rim.
	var ice := _slide(hz, Vector3(-4, 0, 0), Vector2(1, 0), 1.0)
	var snow := _slide(hz, Vector3(0, 0, 7), Vector2(1, 0), 1.0)
	t.check(ice > snow * 1.8, "ice slide %.1f m vs snow slide %.1f m" % [ice, snow])
	t.done()


func test_snow_changes_nothing() -> void:
	print("frozen pond: off the ice, the hazard changes nothing")
	var hz := Hazard.make(ID)
	var with_hz := _slide(hz, Vector3(0, 0, 7), Vector2(1, 0), 1.0)
	var without := _slide(null, Vector3(0, 0, 7), Vector2(1, 0), 1.0)
	t.check(is_equal_approx(with_hz, without), "knockback on snow is the plain dojo's (%.2f m)" % with_hz)
	var a := t.fighter("medium", Vector3(0, 0, 6))
	var b := t.fighter("medium", Vector3(0, 0, 6))
	for i in 20:
		a.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0, hz)
		b.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0)
	t.check(a.pos.is_equal_approx(b.pos), "walking on snow is the plain dojo's")
	t.done()


func test_walking_on_ice_is_a_little_quicker() -> void:
	print("frozen pond: skating is a little quicker, but controlled")
	var hz := Hazard.make(ID)
	var a := t.fighter("medium", Vector3(-2, 0, 0))
	var b := t.fighter("medium", Vector3(-2, 0, 0))
	for i in 15:
		a.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0, hz)
		b.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0)
	var ratio := (a.pos.x + 2.0) / (b.pos.x + 2.0)
	t.check(is_equal_approx(ratio, Rules.ICE_MOVE_MULT), "ice walk speed x%.2f" % ratio)
	a.step(t.frame(), Rules.DT, 100.0, hz)
	var stopped := a.pos
	a.step(t.frame(), Rules.DT, 100.0, hz)
	t.check(a.pos.is_equal_approx(stopped), "letting go of the stick stops at once on ice")
	t.done()


func test_ice_turns_a_hit_into_a_ringout() -> void:
	print("frozen pond: in sudden death, a hit that stays in on the dojo rings out on ice")
	var outcomes := {}
	for id: String in ["dojo", ID]:
		var sim := t.fight_on(id, Vector3(0, 0, 1.0), Vector3(0, 0, -0.5))
		sim.sudden_death = true
		sim.arena_radius = Rules.SUDDEN_DEATH_MIN_RADIUS
		t.swing_at(sim, 20, Vector2(0, -1))
		for i in 90:
			sim.step({})
		outcomes[id] = (sim.fighters[2] as Fighter).is_in()
	t.check(outcomes["dojo"], "on the dojo the target stays in")
	t.check(not outcomes[ID], "on the frozen pond the target slides off")
	t.done()


func test_prediction_replay_with_slide_on_ice() -> void:
	print("frozen pond: client replay matches the server through an ice slide")
	var inputs := t.random_inputs(90, 11)
	var server := t.fighter("light", Vector3(-1, 0, 0))
	var hz := Hazard.make(ID)
	var snapshot: Array = []
	for i in inputs.size():
		if i == 35:
			server.apply_hit(Vector2(1, 0.2), 0.8, 1.0)  # the server's hit, before the snapshot
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
		if i == 39:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ID)
	client_hz.apply_array(hz.to_array())
	for i in range(40, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	t.done()
