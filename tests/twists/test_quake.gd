extends RefCounted
## Earthquake (Twist "quake"): after a rumble, the ground jolts back and forth
## and shoves every Fighter standing on it along, each spot a little
## differently, without striking anyone or draining Balance. Run by
## tests/test_rules.gd.

var t: RuleTests


## A round with fighters at p1 and p2 and the Earthquake just begun.
func _quake(p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := t.fight(p1, p2)
	sim.twists.enabled = true
	sim.twists.next_at = 1000.0
	sim.twists.begin(sim, "quake")
	return sim


static func _of(events: Array, t_kind: String, k := "") -> Array:
	var out: Array = []
	for ev: Dictionary in events:
		if String(ev["t"]) == t_kind and (k == "" or String(ev.get("k", "")) == k):
			out.append(ev)
	return out


func test_the_rumble_moves_nobody() -> void:
	print("quake: during the rumble nobody is moved")
	var sim := _quake(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	var f: Fighter = sim.fighters[1]
	var start := f.pos
	var jolts := 0
	for i in int((Rules.QUAKE_WARN - 0.1) * Rules.TICK_RATE):
		sim.step({})
		jolts += _of(sim.events, "twist_fx", "jolt").size()
	t.check(f.pos.is_equal_approx(start), "still where it stood")
	t.check(jolts == 0, "no jolt yet")
	t.done()


func test_it_shakes_fighters_without_hurting_them() -> void:
	print("quake: the jolts shove standing fighters about, back and forth, without hits or Balance lost")
	var sim := _quake(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	var a: Fighter = sim.fighters[1]
	var b: Fighter = sim.fighters[2]
	var bal_a := a.balance
	var bal_b := b.balance
	var hits := 0
	var jolt_dirs: Array[float] = []
	var moved_most := 0.0
	var differ := false
	for _tick in int(10.0 * Rules.TICK_RATE):
		if sim.twists.kind != "quake":
			break
		var pa := a.pos
		var pb := b.pos
		sim.step({})
		hits += _of(sim.events, "hit").size()
		for ev: Dictionary in _of(sim.events, "twist_fx", "jolt"):
			jolt_dirs.append(float(ev["a"]))
		var da := Vector2(a.pos.x - pa.x, a.pos.z - pa.z)
		var db := Vector2(b.pos.x - pb.x, b.pos.z - pb.z)
		moved_most = maxf(moved_most, da.length() * Rules.TICK_RATE)
		if da.length() > 0.001 and db.length() > 0.001 and absf(da.angle_to(db)) > 0.05:
			differ = true
	t.check(jolt_dirs.size() >= 5, "several jolts (%d)" % jolt_dirs.size())
	var back := true
	for i in range(1, jolt_dirs.size()):
		# Each jolt heads back the other way (turned at most QUAKE_TURN).
		back = back and absf(angle_difference(jolt_dirs[i - 1], jolt_dirs[i])) >= PI - Rules.QUAKE_TURN - 0.01
	t.check(back, "each jolt heads back roughly the other way")
	t.check(moved_most > Rules.QUAKE_SPEED * 0.8 and moved_most <= Rules.QUAKE_SPEED + 0.01,
		"shoved up to QUAKE_SPEED (%.2f m/s)" % moved_most)
	t.check(differ, "two fighters in different spots are shoved different ways")
	t.check(hits == 0, "no hits")
	t.check(is_equal_approx(a.balance, bal_a) and is_equal_approx(b.balance, bal_b), "no Balance lost")
	t.done()


func test_airborne_fighters_are_not_shaken() -> void:
	print("quake: a fighter in the air is not shaken")
	var sim := _quake(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	var f: Fighter = sim.fighters[1]
	for i in int((Rules.QUAKE_WARN + 0.1) * Rules.TICK_RATE):
		sim.step({})
	var tw := sim.twists
	t.check(tw.quake_shaking() and tw.quake_strength() > 0.0, "shaking now")
	f.pos.y = 1.5
	var before := Vector2(f.pos.x, f.pos.z)
	sim.twists._quake(sim)  # the twist's step alone, no gravity or walking
	t.check(Vector2(f.pos.x, f.pos.z).is_equal_approx(before), "a fighter in the air stays put")
	t.done()


func test_it_can_shake_a_fighter_off_the_edge() -> void:
	print("quake: standing at the edge through the whole quake, a fighter can be shaken off")
	var shaken_off := 0
	for seed_value in 12:
		var sim := t.fight(Vector3(sim_edge(), 0, 0), Vector3(-2, 0, 0))
		sim.twists.enabled = true
		sim.twists.next_at = 1000.0
		sim.twists.seed_with(seed_value)
		sim.twists.begin(sim, "quake")
		var f: Fighter = sim.fighters[1]
		for _tick in int(10.0 * Rules.TICK_RATE):
			if sim.twists.kind != "quake":
				break
			sim.step({})
		if not f.is_in() or f.state == Fighter.State.FALLING or f.state == Fighter.State.LEDGE:
			shaken_off += 1
	t.check(shaken_off > 0 and shaken_off < 12, "shaken off on some seeds, not all (%d of 12)" % shaken_off)
	t.done()


func sim_edge() -> float:
	return Rules.ARENA_RADIUS - 0.7


func test_sudden_death_ends_it_early() -> void:
	print("quake: sudden death ends it at once")
	var sim := _quake(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	sim.step({})
	sim.sudden_death = true
	sim.step({})
	t.check(sim.twists.kind == "", "gone")
	t.done()


func test_state_survives_the_snapshot() -> void:
	print("quake: heading, wave and time survive to_array()/apply_array()")
	var sim := _quake(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	for i in int((Rules.QUAKE_WARN + 0.5) * Rules.TICK_RATE):
		sim.step({})
	var copy := Twists.new()
	copy.apply_array(sim.twists.to_array())
	t.check(copy.kind == "quake", "kind")
	t.check(is_equal_approx(copy.quake_dir, sim.twists.quake_dir) and is_equal_approx(copy.quake_wave, sim.twists.quake_wave)
		and is_equal_approx(copy.quake_time, sim.twists.quake_time), "heading, wave and time")
	t.check(copy.quake_push(Vector2(1, 2)).is_equal_approx(sim.twists.quake_push(Vector2(1, 2))), "the same shove")
	t.done()


func test_a_bot_near_the_edge_heads_inward() -> void:
	print("quake: a bot near the edge heads inward")
	var tw := Twists.new()
	tw.kind = "quake"
	var r := Rules.ARENA_RADIUS
	t.check(tw.bot_avoid(Vector2(r * 0.9, 0), r).x < 0.0, "inward from the edge")
	t.check(tw.bot_avoid(Vector2(r * 0.3, 0), r) == Vector2.ZERO, "nothing near the middle")
	t.done()


func test_deterministic_on_every_arena() -> void:
	print("quake: deterministic on every arena, saved and restored mid-quake")
	var arenas: Array = Rules.ARENAS.keys()
	var differ := 0
	var restored_ok := true
	for ai in arenas.size():
		var a := _match(String(arenas[ai]), 500 + ai)
		var b := _match(String(arenas[ai]), 500 + ai)
		var brains := {}
		for id: int in a.ids():
			brains[id] = BotBrain.new(ai * 17 + id + 3)
		var since := -1
		var saved: Array = []
		var replay: Array[Dictionary] = []
		var sums: Array[int] = []
		for i in 1200:
			if since < 0 and a.sim.phase == RoundSim.Phase.FIGHT:
				since = 0
				for m: MatchSim in [a, b]:
					m.sim.twists.next_at = 1000.0
					m.sim.twists.begin(m.sim, "quake")
			var inp := {}
			for id: int in a.ids():
				inp[id] = (brains[id] as BotBrain).think_in_sim(a.sim, id).pack()
			if since == 40:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			a.step(_frames(inp))
			b.step(_frames(inp))
			if since >= 40 and since < 140:
				replay.append(inp)
				sums.append(_sum(a))
			if since >= 0:
				since += 1
			if _sum(a) != _sum(b):
				differ += 1
			if since > 150:
				break
		if saved.is_empty():
			restored_ok = false
			continue
		var c := SimState.restore(saved) as MatchSim
		for i in replay.size():
			c.step(_frames(replay[i]))
			if _sum(c) != sums[i]:
				restored_ok = false
	t.check(differ == 0, "%d arenas, checksums never differ (%d ticks did)" % [arenas.size(), differ])
	t.check(restored_ok, "restored mid-quake, it carries on exactly like the original")
	t.done()


func _match(arena: String, seed_value: int) -> MatchSim:
	var entries: Array = []
	var animals: Array = Rules.ANIMALS.keys()
	for i in 4:
		entries.append({"id": i + 1, "animal": animals[(seed_value + i) % animals.size()], "team": i % 2})
	var m := MatchSim.new()
	m.setup(entries, arena, true, false, seed_value)
	return m


static func _frames(packed: Dictionary) -> Dictionary:
	var out := {}
	for id: int in packed:
		out[id] = InputFrame.unpack(int(packed[id]))
	return out


static func _sum(m: MatchSim) -> int:
	return SimState.checksum(SimState.capture(m))
