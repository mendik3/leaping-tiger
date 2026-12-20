extends RefCounted
## Bamboo water wheels (GolfFuWaterWheels): paddle windows, batting balls,
## striking fighters, bots, rollback and the view, on test_water_wheels.

var t: RuleTests

const HOLE := "test_water_wheels"


func _wheel(i: int) -> Dictionary:
	return GolfFuWaterWheels.wheels(GolfFu.course(HOLE))[i]


func _family(s: RoundSim) -> GolfFuWaterWheels:
	return (s.hazard as GolfFu).family("water_wheels") as GolfFuWaterWheels


func _step_at(s: RoundSim, at: float) -> void:
	s.fight_time = at
	(s.hazard as GolfFu).clock = at
	_family(s).round_step(s.hazard as GolfFu, s)


func _count(s: RoundSim, kind: String) -> int:
	return s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == kind).size()


func test_the_wheels_resolve_and_their_paddles_come_down_on_the_clock() -> void:
	var w0 := _wheel(0)
	var w1 := _wheel(1)
	t.check(absf(float(w0["gate"]) - 3.8) < 0.01, "a 3.8 m gate (%.2f)" % float(w0["gate"]))
	t.check((w0["head"] as Vector2).dot(Vector2.RIGHT) < -0.99 and (w1["head"] as Vector2).dot(Vector2.RIGHT) > 0.99,
		"wheel 1 bats back, wheel 2 bats on")
	t.check(GolfFuWaterWheels.is_down(w0, 0.1) and GolfFuWaterWheels.is_down(w0, 0.45)
		and not GolfFuWaterWheels.is_down(w0, 0.55) and not GolfFuWaterWheels.is_down(w0, 1.35)
		and GolfFuWaterWheels.is_down(w0, 1.45), "down 0.5 s of every 1.4 s")
	t.check(not GolfFuWaterWheels.is_down(w1, 0.3) and GolfFuWaterWheels.is_down(w1, 0.6), "offset by its phase")
	var course := Hazard.make(HOLE) as GolfFu
	course.gimmicks = GolfFuGimmicks.families(Rules.golf_fu_hole(HOLE))
	var paddles := func(at: float) -> int:
		return course.solids(at).filter(func(sd: Array) -> bool: return String(sd[GolfFuSolids.OWNER]) == "water_wheels").size()
	t.check(int(paddles.call(0.2)) == 1 and int(paddles.call(0.8)) == 1 and int(paddles.call(1.25)) == 0,
		"a solid paddle only while down")
	t.done()


func test_a_paddle_bats_a_resting_ball_its_way() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(course.layout(), 4.0, 0.0))
	var ball := course.ball_for(1)
	var spot := GolfFu.path_point(course.layout(), 40.0, 2.5)
	while s.fight_time < 0.7:
		s.step({})
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	var slaps := 0
	var fastest := 0.0
	for i in ceili(1.0 / Rules.DT):
		s.step({})
		slaps += _count(s, "golf_fu_water_wheels_slap")
		fastest = maxf(fastest, -ball.vel.x)
	t.check(slaps == 1 and fastest >= Rules.GOLF_FU_WHEEL_BAT - 0.2, "batted back once at the bat speed (%d, %.1f m/s)" % [slaps, fastest])
	t.check(course.progress_at(Vector2(ball.pos.x, ball.pos.z)) < 39.0, "and away out of the gate, back up the hole")
	t.done()


func test_a_paddle_strikes_a_fighter_in_the_gate_not_in_the_dry_lane() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger", "duck"])
	var spec := GolfFu.course(HOLE)
	var wet: Fighter = s.fighters[1]
	var dry: Fighter = s.fighters[2]
	GolfFuTestKit.put(wet, GolfFu.path_point(spec, 40.0, 2.5))
	GolfFuTestKit.put(dry, GolfFu.path_point(spec, 40.0, -2.5))
	_step_at(s, 0.2)
	t.check(wet.state == Fighter.State.KNOCKBACK and absf(Rules.BALANCE_MAX - wet.balance - Rules.GOLF_FU_WHEEL_DRAIN) < 0.01,
		"in the gate: struck, drained GOLF_FU_WHEEL_DRAIN")
	t.check(absf(Vector2(wet.vel.x, wet.vel.z).length() - Rules.GOLF_FU_WHEEL_KNOCK) < 0.01 and wet.vel.x < 0.0,
		"knocked GOLF_FU_WHEEL_KNOCK m/s the wheel's way")
	t.check(dry.balance == Rules.BALANCE_MAX and dry.state != Fighter.State.KNOCKBACK, "the dry lane is never struck")
	t.check(_count(s, "golf_fu_water_wheels_strike") == 1, "one strike event")
	var b := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = b.fighters[1]
	GolfFuTestKit.put(f, GolfFu.path_point(spec, 40.0, 2.5))
	_step_at(b, 0.8)
	t.check(f.balance == Rules.BALANCE_MAX, "with the paddle up, nothing")
	f.state = Fighter.State.DODGE
	_step_at(b, 1.5)
	t.check(f.balance == Rules.BALANCE_MAX, "a Dodge passes under the paddle")
	t.done()


func test_the_bots_shot_check_matches_the_real_wheel() -> void:
	var spec := GolfFu.course(HOLE)
	var from := GolfFu.path_point(spec, 34.0, 2.5)
	var course := Hazard.make(HOLE) as GolfFu
	var fam := GolfFuWaterWheels.new()
	fam.key = "water_wheels"
	course.gimmicks = [fam]
	var good := -1.0
	var bad := -1.0
	var at := 3.0
	while at < 6.0 and (good < 0.0 or bad < 0.0):
		course.clock = at
		if fam.clear_shot(course, from, Vector2.RIGHT, 9.0):
			good = at if good < 0.0 else good
		elif bad < 0.0:
			bad = at
		at += Rules.DT
	t.check(good > 0.0 and bad > 0.0, "some launch times clear the paddle, some do not")
	for pick: float in [good, bad]:
		var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
		var c := s.hazard as GolfFu
		GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 4.0, 0.0))
		while s.fight_time < pick - 0.0001:
			s.step({})
		var ball := c.ball_for(1)
		ball.pos = Vector3(from.x, 0, from.y)
		ball.vel = Vector3(9.0, 0, 0)
		var slaps := 0
		for i in ceili(3.0 / Rules.DT):
			s.step({})
			slaps += _count(s, "golf_fu_water_wheels_slap")
		t.check((slaps == 0) == (pick == good), "launched at %.2f s: %d slaps, as the check said" % [pick, slaps])
	t.done()


func _solo(hole: String, animal: String, budget: float) -> float:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], hole)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brain := BotBrain.new(1)
	for i in ceili(budget / Rules.DT):
		var frame := brain.think_in_sim(s, 1)
		s.step({1: InputFrame.unpack(frame.pack())})
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return s.fight_time if course.holed else INF


func test_bots_hole_out_past_the_wheels() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var took := _solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()


func test_rollback_with_paddle_strikes() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if (tick >= 200 and tick < 250) or (tick >= 300 and tick < 350):
			var course := m.sim.hazard as GolfFu
			var f: Fighter = m.sim.fighters[m.sim.fighters.keys()[1]]
			if f.is_in():
				GolfFuTestKit.put(f, GolfFu.path_point(course.layout(), 40.0, 2.5))
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var n := int((got["events"] as Dictionary).get("golf_fu_water_wheels_strike", 0))
	t.check(n >= 1, "a paddle struck a fighter (%d)" % n)
	t.done()


func test_the_view_hangs_a_paddle_in_the_gate_while_it_is_down() -> void:
	var view := ArenaView.make(HOLE)
	var holder := Node3D.new()
	t.root.add_child(holder)
	holder.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var course := Hazard.make(HOLE) as GolfFu
	var wheels := view.get_node("Gimmick_water_wheels")
	for i in 2:
		var w := _wheel(i)
		for when: float in [float(w["phase"]) + 0.25, float(w["phase"]) + 0.25 + 7.0, float(w["phase"]) + 0.95]:
			view.update_view(course, when, 5.0, Rules.DT)
			var wheel := (wheels.call("prop", i) as Node3D).get_node("wheel") as Node3D
			var lowest := INF
			var tip := Vector3.ZERO
			for k in GolfFuWaterWheels.PADDLES:
				var p := _global(wheel) * (Vector3(0, -1, 0).rotated(Vector3.RIGHT, TAU * k / 4.0) * (Rules.GOLF_FU_WHEEL_RADIUS - 0.12))
				if p.y < lowest:
					lowest = p.y
					tip = p
			var down := GolfFuWaterWheels.is_down(w, when)
			var bottom := lowest < 0.3
			t.check(down == bottom, "wheel %d at %.2f s: drawn %s, simulated %s" % [i, when, "down" if bottom else "up", "down" if down else "up"])
			if down:
				t.check(GolfFuWaterWheels.strip_distance(w, Vector2(tip.x, tip.z)) < 0.2, "its paddle on the simulation's strip")
				var later := _global(wheel) * (_global(wheel).affine_inverse() * tip).rotated(Vector3.RIGHT, 0.1)
				t.check(Vector2(later.x - tip.x, later.z - tip.z).dot(w["head"]) > 0.0, "its paddle moving the way it bats")
	holder.free()
	t.done()


## A node's transform up to the scene root, composed by hand (tests run before
## the tree is live, so global_transform is not there yet).
func _global(n: Node3D) -> Transform3D:
	var x := n.transform
	var p := n.get_parent()
	while p is Node3D:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x
