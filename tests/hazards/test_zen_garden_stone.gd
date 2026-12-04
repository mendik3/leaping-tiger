extends RefCounted
## Zen Garden: the big round stone (LooseProps).

const ID := "zen_garden"

var t: RuleTests


func _stone(sim: RoundSim) -> LooseProps:
	return sim.hazard.get("stones") as LooseProps


func _spot() -> Vector2:
	return Rules.ZEN_STONE_SPOTS[0]


## Fighter 1 `back` metres before the stone (on the +x line through it),
## fighter 2 `beyond` metres past it (0: out of the way, on the far side of
## the arena, so the round goes on).
func _lined_up(back: float, beyond: float) -> RoundSim:
	var c := _spot()
	var other := Vector3(c.x + beyond, 0, c.y) if beyond > 0.0 else Vector3(-5, 0, -5)
	return t.fight_on(ID, Vector3(c.x - back, 0, c.y), other)


func _settle(sim: RoundSim, n := 120) -> void:
	for k in n:
		sim.step({})


func test_stone_sits_clear_of_spawn_lanes() -> void:
	print("zen garden stone: clear of every spawn and the lanes to the centre")
	var ok := true
	var c := _spot()
	for players in [2, 3, 4]:
		for k in players:
			var ang := TAU * float(k) / float(players)
			var spawn := Vector2(cos(ang), sin(ang)) * Rules.SPAWN_RADIUS
			var lane := Geometry2D.get_closest_point_to_segment(c, spawn, Vector2.ZERO).distance_to(c)
			if lane < Rules.ZEN_STONE_RADIUS + 0.7:
				ok = false
	t.check(ok, "stone at %s" % c)
	t.done()


func test_stone_is_cover() -> void:
	print("zen garden stone: a swing cannot pass through it")
	var blocked := _lined_up(1.3, 1.3)
	t.swing_at(blocked, 10, Vector2(1, 0))
	t.check((blocked.fighters[2] as Fighter).state != Fighter.State.KNOCKBACK, "the fighter behind is sheltered")
	t.done()


func test_plain_swing_nudges_spin_rolls() -> void:
	print("zen garden stone: a plain swing rocks it a little, a spin sends it rolling")
	var plain := _lined_up(1.3, 0.0)
	t.swing_at(plain, 10, Vector2(1, 0))
	_settle(plain)
	var nudge := _stone(plain).pos[0].x - _spot().x
	var spin := _lined_up(1.3, 0.0)
	var full := int(ceilf((spin.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	t.swing_at(spin, full, Vector2(1, 0))
	_settle(spin)
	var roll := _stone(spin).pos[0].x - _spot().x
	t.check(nudge > 0.2 and nudge < 2.0, "a plain swing moves it %.2fm" % nudge)
	t.check(roll > nudge * 2.0, "a spin rolls it %.2fm" % roll)
	t.done()


func test_rolling_stone_bowls_a_fighter_over() -> void:
	print("zen garden stone: a spun stone bowls over the fighter beyond")
	var sim := _lined_up(1.3, 2.2)
	var f2: Fighter = sim.fighters[2]
	var full := int(ceilf((sim.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	# Fighter 2 is out of the spin's own reach (2.99m), the stone is not.
	t.swing_at(sim, full, Vector2(1, 0))
	t.check(f2.state != Fighter.State.KNOCKBACK, "the spin itself misses fighter 2")
	var hit := false
	for k in 20:
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "prop_hit" and int(ev["to"]) == 2 and String(ev["k"]) == "stone":
				hit = f2.state == Fighter.State.KNOCKBACK and f2.vel.x > 4.0
	t.check(hit, "the stone knocks fighter 2 flying")
	t.done()


func test_walking_shoves_the_stone_slowly() -> void:
	print("zen garden stone: a fighter can shove the stone, slowly")
	var sim := _lined_up(1.6, 0.0)
	var f1: Fighter = sim.fighters[1]
	var start := f1.pos.x
	for k in 30:
		sim.step({1: t.frame(Vector2(1, 0))})
	var pushed := _stone(sim).pos[0].x - _spot().x
	var walked := f1.pos.x - start
	t.check(pushed > 0.5, "the stone moved %.2fm" % pushed)
	t.check(walked < f1.stat("speed") * 0.7, "the fighter slowed to a shove (%.2fm in 1s)" % walked)
	t.check(f1.state == Fighter.State.NORMAL, "and nobody was bonked")
	t.done()


func test_sand_stops_the_stone_sooner() -> void:
	print("zen garden stone: sand stops a rolling stone sooner")
	var rolls: Array[float] = []
	for where: Vector2 in [Vector2(-1.0, 6.0), Rules.SAND_PATCH_CENTRES[0] - Vector2(0.4, 0.0)]:
		var sim := t.fight_on(ID, Vector3(-6, 0, -6), Vector3(-6, 0, -4))
		var s := _stone(sim)
		s.pos[0] = where
		s.vel[0] = Vector2(3.0, 0.0)
		s.state[0] = LooseProps.MOVING
		_settle(sim, 90)
		rolls.append(s.pos[0].x - where.x)
	t.check(rolls[1] < rolls[0] * 0.6, "rolled %.2fm on bare ground, %.2fm in sand" % [rolls[0], rolls[1]])
	t.done()


func test_stone_stops_a_flying_fighter() -> void:
	print("zen garden stone: a fighter knocked into the stone stops against it")
	var c := _spot()
	var sim := t.fight_on(ID, Vector3(c.x - 1.6, 0, c.y), Vector3(-6, 0, -3))
	var f1: Fighter = sim.fighters[1]
	f1.launch(Vector3(9.0, 1.0, 0.0))
	var bumped := false
	for k in 40:
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "prop_bump":
				bumped = true
	t.check(bumped, "the fighter slams into the stone")
	t.check(f1.pos.x < c.x, "and is stopped before it (x %.2f)" % f1.pos.x)
	t.check(_stone(sim).pos[0].x > c.x + 0.3, "the stone rolls on a little (%.2fm)" % (_stone(sim).pos[0].x - c.x))
	t.done()


func test_stone_resets_and_syncs() -> void:
	print("zen garden stone: synced, and back on its spot next Round")
	var sim := _lined_up(1.6, 0.0)
	for k in 30:
		sim.step({1: t.frame(Vector2(1, 0))})
	var client := Hazard.make(ID)
	client.apply_array(sim.hazard.to_array())
	t.check((client.get("stones") as LooseProps).pos[0] == _stone(sim).pos[0], "the client sees it moved")
	t.check(not client.blocks_swing(Vector3(_spot().x - 1.0, 0, _spot().y), Vector3(_spot().x - 0.2, 0, _spot().y)) \
		or _stone(sim).pos[0].distance_to(_spot()) < 0.9, "cover moves with it")
	var next := _lined_up(1.6, 0.0)
	t.check(_stone(next).pos[0] == _spot(), "next Round it is back")
	t.done()
