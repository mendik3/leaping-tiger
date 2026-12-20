extends RefCounted
## The giant abacus (GolfFuAbacus): shut at the start, shoves, knocks between
## beads, balls and knocked fighters nudging beads, bots, rollback and the
## view, on test_abacus.

var t: RuleTests

const HOLE := "test_abacus"


func _family(s: RoundSim) -> GolfFuAbacus:
	return (s.hazard as GolfFu).family("abacus") as GolfFuAbacus


func _count(s: RoundSim, kind: String) -> int:
	return s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == kind).size()


func test_every_gap_starts_too_narrow_for_a_ball_or_a_fighter() -> void:
	var spec := GolfFu.course(HOLE)
	var fam := GolfFuAbacus.new()
	t.check(GolfFuAbacus.rods(spec).size() == 3 and GolfFuAbacus.beads(spec).size() == 9, "three rods of three beads")
	var widest := 0.0
	for rod: Dictionary in GolfFuAbacus.rods(spec):
		var r := float(rod["r"])
		var edge := -float(rod["half"])
		for k in int(rod["count"]):
			var x := fam.x_of(spec, int(rod["first"]) + k)
			widest = maxf(widest, x - r - edge)
			edge = x + r
		widest = maxf(widest, float(rod["half"]) - edge)
	t.check(widest < 0.9, "the widest gap is %.2f m, under 0.9 m" % widest)
	t.done()


func test_a_swing_shoves_a_bead_by_its_along_rod_part() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var c := fam.bead_at(spec, 1)
	var rod := fam.rod_of(spec, 1)
	var axis: Vector2 = rod["axis"]
	var head: Vector2 = rod["head"]
	var slant := (axis + head).normalized()
	GolfFuTestKit.put(f, c - slant * 2.2)
	f.facing = slant
	var hit := fam.swept(course, s, f, 1.5, 60.0, 0.0, 0, {})
	t.check(hit.has(1), "the bead in front is struck")
	var want := Rules.GOLF_FU_BEAD_STRIKE * slant.dot(axis) * Rules.GOLF_FU_BEAD_SHOVE
	t.check(absf(fam.bead_v[1] - want) < 0.01, "along the rod at %.2f m/s (%.2f)" % [want, fam.bead_v[1]])
	GolfFuTestKit.put(f, c - head * 2.2)
	f.facing = head
	fam.swept(course, s, f, 1.5, 60.0, 0.0, 0, {})
	t.check(absf(fam.bead_v[1]) < 0.01, "struck square along the path it hardly moves (%.2f)" % fam.bead_v[1])
	var far := fam.swept(course, s, f, 0.5, 60.0, 0.0, 0, {})
	t.check(not far.has(1), "out of reach, nothing")
	t.done()


func test_beads_slide_knock_and_stop_at_the_ends() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 4.0, 0.0))
	fam.bead_v[1] = 6.0
	var clacks := 0
	for i in ceili(4.0 / Rules.DT):
		s.step({})
		clacks += _count(s, "golf_fu_abacus_clack")
	var rod := fam.rod_of(spec, 1)
	var hi := float(rod["half"]) - float(rod["r"])
	t.check(clacks >= 1, "the shoved bead knocks its neighbour (%d clacks)" % clacks)
	t.check(absf(fam.bead_x[2] - hi) < 0.01, "which goes on to the rod's end and stops (%.2f)" % fam.bead_x[2])
	t.check(fam.bead_x[1] < fam.bead_x[2] - 2.0 * float(rod["r"]) + 0.01 and fam.bead_x[1] > 0.5,
		"the struck one stopped short, its speed given away (%.2f)" % fam.bead_x[1])
	var still := true
	for v: float in fam.bead_v:
		still = still and v == 0.0
	t.check(still, "friction stops them all")
	t.done()


## A fighter standing in an end gap: a bead shoved at it stops short of it,
## never pushing it off past the rod's end.
func test_a_bead_stops_short_of_a_fighter_in_an_end_gap() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var spec := course.layout()
	var rod := fam.rod_of(spec, 1)
	var first := int(rod["first"])
	var last := first + int(rod["count"]) - 1
	var f: Fighter = s.fighters[1]
	var x := float(rod["half"]) - f.stat("radius")
	var spot := (rod["centre"] as Vector2) + (rod["axis"] as Vector2) * x
	var start_room := GolfFuFloor.room(course, spec, spot)
	fam.bead_x[last] = x - f.stat("radius") - float(rod["r"]) - 1.5
	fam.bead_v[last] = 8.0
	GolfFuTestKit.put(f, spot)
	var outs := 0
	for i in ceili(2.0 / Rules.DT):
		s.step({})
		outs += _count(s, "ringout")
	t.check(outs == 0 and f.is_in(), "the fighter is not pushed off (room %.2f at start)" % start_room)
	t.check(fam.bead_x[last] <= x - f.stat("radius") - float(rod["r"]) + 0.3, "the bead stopped short of it (%.2f)" % fam.bead_x[last])
	t.done()


func test_a_ball_nudges_and_a_knocked_fighter_or_projectile_shoves() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, GolfFu.path_point(spec, 4.0, 0.0))
	var c := fam.bead_at(spec, 0)
	var ball := course.ball_for(1)
	var start := c + Vector2(-4.0, 0.6)
	ball.pos = Vector3(start.x, 0, start.y)
	ball.vel = Vector3(8.0, 0, 0)
	var moved := false
	for i in 30:
		s.step({})
		moved = moved or fam.bead_v[0] != 0.0
	t.check(moved, "a ball into a bead's side nudges it along the rod")
	# A fighter knocked into a bead.
	var k := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var kf: Fighter = k.fighters[1]
	var kfam := _family(k)
	var bead := kfam.bead_at(spec, 4)
	var axis: Vector2 = kfam.rod_of(spec, 4)["axis"]
	GolfFuTestKit.put(kf, bead - axis * (1.0 + kf.stat("radius")))
	kf.state = Fighter.State.KNOCKBACK
	kfam.last_vel[1] = axis * 6.0
	k.fight_time = 1.0
	kfam.round_step(k.hazard as GolfFu, k)
	t.check(kfam.bead_v[4] > 4.0,
		"a fighter knocked into it shoves it (%.2f m/s)" % kfam.bead_v[4])
	t.check(_count(k, "golf_fu_abacus_shove") == 1, "one shove")
	var w := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var wfam := _family(w)
	var wb := wfam.bead_at(spec, 7)
	w.events.append({"t": "projectile_impact", "animal": "tiger", "x": wb.x - 1.0, "z": wb.y, "fx": 0.6, "fz": 0.8})
	wfam.round_step(w.hazard as GolfFu, w)
	t.check(absf(wfam.bead_v[7]) > 0.5, "a projectile stopping on it shoves it (%.2f m/s)" % wfam.bead_v[7])
	t.done()


## A lone bot, its inputs as late as in a Room (GolfFuSolo).
func _solo(hole: String, animal: String, budget: float) -> float:
	return GolfFuSolo.solo(hole, animal, budget)


func test_bots_shove_a_lane_open_and_hole_out() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var took := _solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()


func test_rollback_with_a_bead_shove() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick == 250:
			var course := m.sim.hazard as GolfFu
			var fam := course.family("abacus") as GolfFuAbacus
			fam.shove(course.layout(), m.sim, 4, Vector2(0, 10), Vector2.ZERO)
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var n := int((got["events"] as Dictionary).get("golf_fu_abacus_shove", 0))
	t.check(n >= 1, "a bead was shoved (%d)" % n)
	t.done()


func test_the_view_draws_every_bead_where_the_simulation_has_it() -> void:
	var view := ArenaView.make(HOLE)
	var holder := Node3D.new()
	t.root.add_child(holder)
	holder.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var course := Hazard.make(HOLE) as GolfFu
	var fam := GolfFuAbacus.new()
	fam.key = "abacus"
	fam.setup(course, null)
	fam.bead_x[1] = 1.7
	fam.bead_x[3] = -3.5
	course.gimmicks = [fam]
	view.update_view(course, 1.0, 5.0, Rules.DT)
	var spec := course.layout()
	var abacus := view.get_node("Gimmick_abacus")
	for i in GolfFuAbacus.rods(spec).size():
		var rod: Dictionary = GolfFuAbacus.rods(spec)[i]
		for k in int(rod["count"]):
			var node := (abacus.call("prop", i) as Node3D).get_node("bead_%d" % k) as Node3D
			var p := _global(node).origin
			var want := fam.bead_at(spec, int(rod["first"]) + k)
			t.check(Vector2(p.x, p.z).distance_to(want) < 0.01, "rod %d bead %d drawn where it is" % [i, k])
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


## The playtest found the yellow floor band over an open gap ugly: a rod's
## paper lanterns light instead, while a ball fits through the rod.
func test_a_rods_lanterns_light_while_a_ball_fits() -> void:
	var rod := GolfFuProps.giant_abacus(4.5, [-2.7, 0.0, 2.8], 1.0)
	var lamp := rod.get_meta("lamp_mat") as StandardMaterial3D
	t.check(not rod.has_node("gaps") and rod.has_node("lamp_0") and rod.has_node("lamp_1"),
		"no floor bands; a lantern at each end of the beam")
	GolfFuProps.abacus_light_gaps(rod)
	t.check(is_zero_approx(lamp.emission_energy_multiplier), "dark while every gap is too narrow for a ball")
	(rod.get_node("bead_1") as Node3D).position.x = -0.2
	(rod.get_node("bead_2") as Node3D).position.x = 3.3
	GolfFuProps.abacus_light_gaps(rod)
	t.check(lamp.emission_energy_multiplier > 0.0, "lit once two beads are shoved apart and a ball fits")
	rod.free()
	t.done()
