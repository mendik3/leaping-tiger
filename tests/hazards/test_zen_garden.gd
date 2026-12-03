extends RefCounted
## Zen Garden: raked sand patches slow walking and grip knockback slides.

var t: RuleTests

const ID := "zen_garden"

## The runner keeps only Callables to this suite, and a Callable does not hold
## a reference, so the suite keeps itself alive (a deliberate test-only cycle).
var _self_ref: Array = []


func _init() -> void:
	_self_ref.append(self)


func _patch(i: int) -> Vector3:
	var c: Vector2 = Rules.SAND_PATCH_CENTRES[i]
	return Vector3(c.x, 0.0, c.y)


## How far a fighter walks in +x over ticks on the given hazard.
func _walk(hz: Hazard, start: Vector3, ticks: int) -> float:
	var f := t.fighter("medium", start)
	for i in ticks:
		f.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
	return f.pos.x - start.x


## How far a fighter slides on the ground after a flat launch.
func _slide(hz: Hazard, start: Vector3, speed: float) -> float:
	var f := t.fighter("medium", start)
	f.launch(Vector3(speed, 0.0, 0.0))
	for i in 120:
		f.step(t.frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
		if f.state == Fighter.State.NORMAL:
			break
	return f.pos.x - start.x


func test_sand_layout_fits_the_arena() -> void:
	print("zen garden: the sand patches are well formed")
	var n := Rules.SAND_PATCH_CENTRES.size()
	t.check(n >= 3 and n == Rules.SAND_PATCH_RADII.size(), "%d patches, one radius each" % n)
	var area := 0.0
	var inside := true
	for i in n:
		var r: float = Rules.SAND_PATCH_RADII[i]
		area += PI * r * r
		if Rules.SAND_PATCH_CENTRES[i].length() + r > Rules.ARENA_RADIUS - 1.0:
			inside = false
	t.check(inside, "every patch sits well inside the arena edge")
	var share := area / (PI * Rules.ARENA_RADIUS * Rules.ARENA_RADIUS)
	t.check(share > 0.08 and share < 0.3, "sand covers %d%% of the arena, most is bare ground" % roundi(share * 100.0))
	t.done()


func test_no_spawn_point_in_sand() -> void:
	print("zen garden: nobody starts a round in sand")
	var hz := Hazard.make(ID)
	var clear := true
	for n in range(Rules.MIN_PLAYERS, Rules.MAX_PLAYERS + 1):
		var entries: Array = []
		for i in n:
			entries.append({"id": i + 1, "animal": "panda"})
		var sim := RoundSim.new()
		sim.setup(entries, ID)
		for id: int in sim.fighters:
			if is_equal_approx(hz.move_mult((sim.fighters[id] as Fighter).pos), Rules.SAND_MOVE_MULT):
				clear = false
	t.check(clear, "spawn points for 2 to 4 fighters are on bare ground")
	t.done()


func test_sand_slows_walking() -> void:
	print("zen garden: walking through sand is slower")
	var hz := Hazard.make(ID)
	t.check(hz.move_mult(_patch(0)) == Rules.SAND_MOVE_MULT, "the centre of a patch is sand")
	# Start just inside the left side of the biggest patch; 10 ticks stay inside.
	var start := _patch(0) - Vector3(Rules.SAND_PATCH_RADII[0] - 0.2, 0, 0)
	var in_sand := _walk(hz, start, 10)
	var on_ground := _walk(Hazard.new(), start, 10)
	t.check(in_sand < on_ground * 0.7, "sand walk %.2f m vs bare %.2f m" % [in_sand, on_ground])
	t.check(is_equal_approx(in_sand, on_ground * Rules.SAND_MOVE_MULT), "slowed by exactly SAND_MOVE_MULT")
	t.done()


func test_bare_ground_is_unchanged() -> void:
	print("zen garden: outside the sand, movement is the dojo's")
	var hz := Hazard.make(ID)
	# A strip across the middle of the arena, clear of every patch.
	var start := Vector3(-2.5, 0, 0.5)
	var a := t.fighter("medium", start)
	var b := t.fighter("medium", start)
	for i in 30:
		a.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
		b.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS)
	t.check(a.pos.is_equal_approx(b.pos), "same walk as the dojo (%.2f m)" % (a.pos.x - start.x))
	t.check(hz.friction_mult(Vector3.ZERO) == 1.0 and hz.move_mult(Vector3.ZERO) == 1.0,
		"the arena centre is bare ground")
	t.check(hz.drift(_patch(0)) == Vector2.ZERO and hz.resolve_solid(_patch(0), 0.5) == _patch(0),
		"sand neither pushes nor blocks")
	t.done()


func test_sand_shortens_knockback_slides() -> void:
	print("zen garden: sand grips a knockback slide")
	var hz := Hazard.make(ID)
	var start := _patch(0) - Vector3(Rules.SAND_PATCH_RADII[0] - 0.2, 0, 0)
	var in_sand := _slide(hz, start, 5.0)
	var on_ground := _slide(Hazard.new(), start, 5.0)
	t.check(in_sand > 0.0 and in_sand < on_ground, "slide %.2f m in sand vs %.2f m bare" % [in_sand, on_ground])
	t.done()


func test_sand_slows_in_a_round() -> void:
	print("zen garden: the round's hazard slows a fighter in sand")
	var sim := t.fight_on(ID, _patch(0), Vector3(-2, 0, 0.5))
	var f1 := sim.fighters[1] as Fighter
	var f2 := sim.fighters[2] as Fighter
	var s1 := f1.pos
	var s2 := f2.pos
	for i in 6:
		sim.step({1: t.frame(Vector2(1, 0)), 2: t.frame(Vector2(1, 0))})
	var d1 := f1.pos.x - s1.x
	var d2 := f2.pos.x - s2.x
	# Both are pandas, so only the sand makes the difference.
	t.check(is_equal_approx(d1, d2 * Rules.SAND_MOVE_MULT), "in sand %.2f m, on bare ground %.2f m" % [d1, d2])
	t.done()


func test_prediction_replay_through_sand() -> void:
	print("zen garden: client replay matches the server across sand edges")
	var inputs := t.random_inputs(120, 99)
	var sim := t.fight_on(ID, _patch(0), Vector3(-6, 0, 0.5))
	var server := sim.fighters[1] as Fighter
	server.archetype = "light"
	var snapshot: Array = []
	var hz_snapshot: Array = []
	var sand_ticks := 0
	var bare_ticks := 0
	for i in inputs.size():
		sim.step({1: inputs[i]})
		if server.is_in():
			if sim.hazard.move_mult(server.pos) < 1.0:
				sand_ticks += 1
			else:
				bare_ticks += 1
		if i == 29:
			snapshot = server.to_array()
			hz_snapshot = sim.hazard.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	var client_hz := Hazard.make(ID)
	client_hz.apply_array(hz_snapshot)
	for i in range(30, inputs.size()):
		client.step(inputs[i], Rules.DT, sim.arena_radius, client_hz)
	t.check(sand_ticks > 0, "the server fighter spent %d ticks in sand, %d on bare ground" % [sand_ticks, bare_ticks])
	t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	t.done()
