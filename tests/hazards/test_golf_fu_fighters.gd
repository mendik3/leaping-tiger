extends RefCounted
## Golf-Fu's fighter rules (docs/golf-fu-course.md): the standard walk and
## sprint, the Front-runner (the catch-up rule), the front row rotating each
## hole, and the surface inputs Fighter.step reads from the hazard.

var t: RuleTests

const HOLE := "proving_ground"


## A Round on the test hole with these animals (ids 1..), mid-fight, at the
## given fight time.
func _round(animals: Array, at_time := 10.0) -> RoundSim:
	var s := RoundSim.new()
	var entries: Array = []
	for k in animals.size():
		entries.append({"id": k + 1, "animal": animals[k]})
	s.setup(entries, HOLE)
	s.phase = RoundSim.Phase.FIGHT
	s.fight_time = at_time
	return s


## Puts fighter id `s_along` m along the test hole's path (on the centreline,
## standing), with that as its footing.
func _place(s: RoundSim, id: int, s_along: float) -> void:
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var at := GolfFu.path_point(spec, s_along, 0.0)
	(s.fighters[id] as Fighter).pos = Vector3(at.x, 0, at.y)
	course.footing[id] = at
	course._footing_s[id] = s_along


## Moves the clock on by `seconds` and runs the Front-runner rule each tick.
func _run(s: RoundSim, seconds: float) -> void:
	for i in roundi(seconds * Rules.TICK_RATE):
		s.fight_time += Rules.DT
		s.events.clear()
		s._front_runner_step(s.hazard as GolfFu)


## How far a fighter on Golf-Fu's tee goes in `ticks` ticks of walking along
## +x (sprinting or not), on this hazard.
func _walked(animal: String, hz: Hazard, sprint: bool, ticks := 15, start := Vector3(-24, 0, 0)) -> float:
	var f := Fighter.new()
	f.set_animal(animal)
	f.pos = start
	var input := t.frame(Vector2(1, 0))
	input.sprint = sprint
	for i in ticks:
		f.step(input, Rules.DT, Rules.GOLF_FU_HALF.y, hz)
	return f.pos.x - start.x


func test_progress_follows_the_path_and_the_footing() -> void:
	var s := _round(["tiger", "panda"])
	var course := s.hazard as GolfFu
	_place(s, 1, 40.0)
	t.check(is_equal_approx(course.progress(1), 40.0), "progress is the path distance of the footing (%.2f)" % course.progress(1))
	# Thrown through the air: still the spot it left from until it stands again.
	(s.fighters[1] as Fighter).pos = Vector3(30, 4, -20)
	t.check(is_equal_approx(course.progress(1), 40.0), "in the air it keeps the progress of where it left from")
	var straight := Hazard.make("bamboo_bend") as GolfFu
	var spec := straight.layout()
	var tee: Vector2 = spec["tee"]
	var cup: Vector2 = spec["cup"]
	straight.footing[5] = tee + tee.direction_to(cup) * 12.0
	t.check(is_equal_approx(straight.progress(5), 12.0), "on a straight hole it is the distance along tee to cup (%.2f)" % straight.progress(5))
	t.done()


func test_front_runner_turns_on_at_a_fifteen_metre_lead() -> void:
	var s := _round(["tiger", "panda", "mouse"])
	_place(s, 1, 10.0 + 14.9)
	_place(s, 2, 10.0)
	_place(s, 3, 5.0)
	_run(s, 0.5)
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER and not (s.fighters[1] as Fighter).front_runner,
		"a 14.9 m lead makes nobody the Front-runner")
	_place(s, 1, 10.0 + Rules.GOLF_FU_CATCHUP_LEAD + 0.05)
	s.fight_time += Rules.DT
	s._front_runner_step(s.hazard as GolfFu)
	t.check(s.front_runner == 1 and (s.fighters[1] as Fighter).front_runner and not (s.fighters[2] as Fighter).front_runner,
		"a 15.05 m lead makes the leader the Front-runner, on its Fighter too")
	var lit := false
	for ev: Dictionary in s.events:
		lit = lit or (String(ev["t"]) == "front_runner" and int(ev["id"]) == 1 and bool(ev["on"]))
	t.check(lit, "a \"front_runner\" event lights its lantern")
	# Only the lead over the next golfer counts, not over the last.
	var t2 := _round(["tiger", "panda", "mouse"])
	_place(t2, 1, 40.0)
	_place(t2, 2, 30.0)
	_place(t2, 3, 5.0)
	_run(t2, 0.5)
	t.check(t2.front_runner == RoundSim.NO_FRONT_RUNNER, "10 m clear of the second, 35 m of the third: no Front-runner")
	# A lone golfer is never the Front-runner.
	var solo := _round(["tiger"])
	_place(solo, 1, 80.0)
	_run(solo, 0.5)
	t.check(solo.front_runner == RoundSim.NO_FRONT_RUNNER, "a lone golfer is never the Front-runner")
	t.done()


func test_front_runner_turns_off_below_ten_metres_after_the_hold() -> void:
	var s := _round(["tiger", "panda"])
	_place(s, 1, 40.0)
	_place(s, 2, 20.0)
	_run(s, Rules.DT)
	t.check(s.front_runner == 1, "20 m clear: it is the Front-runner")
	_place(s, 2, 30.5)
	_run(s, 1.0)
	t.check(s.front_runner == 1, "9.5 m clear 1 s later: it keeps the lantern (the 2.5 s hold)")
	_run(s, Rules.GOLF_FU_CATCHUP_HOLD - 1.0)
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER and not (s.fighters[1] as Fighter).front_runner,
		"after 2.5 s on, 9.5 m clear turns it off")
	# Off: 10.1 m clear would not have turned it off.
	var u := _round(["tiger", "panda"])
	_place(u, 1, 40.0)
	_place(u, 2, 20.0)
	_run(u, Rules.DT)
	_place(u, 2, 29.9)
	_run(u, 5.0)
	t.check(u.front_runner == 1, "10.1 m clear, it stays the Front-runner")
	# A new leader can't take it until it has been off for 2.5 s.
	_place(u, 2, 50.0)
	_run(u, Rules.DT)
	t.check(u.front_runner == RoundSim.NO_FRONT_RUNNER, "overtaken: it is off")
	_place(u, 2, 60.0)
	_run(u, 1.0)
	t.check(u.front_runner == RoundSim.NO_FRONT_RUNNER, "20 m clear 1 s after it went off: the new leader must wait")
	_run(u, Rules.GOLF_FU_CATCHUP_HOLD - 1.0 + Rules.DT)
	t.check(u.front_runner == 2, "2.5 s after it went off, the new leader takes it")
	t.done()


func test_front_runner_is_lost_on_a_ring_out() -> void:
	var s := _round(["tiger", "panda"])
	_place(s, 1, 40.0)
	_place(s, 2, 20.0)
	_run(s, 0.5)
	t.check(s.front_runner == 1, "the leader is the Front-runner")
	var f: Fighter = s.fighters[1]
	f._start_falling()
	f.just_fell = true
	s.fight_time += Rules.DT
	s._record_ringouts()
	s._front_runner_step(s.hazard as GolfFu)
	var blown := false
	for ev: Dictionary in s.events:
		blown = blown or (String(ev["t"]) == "front_runner" and int(ev["id"]) == 1 and not bool(ev["on"]))
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER and not f.front_runner and blown,
		"rung out 0.5 s after it lit (within the hold), it loses the lantern at once")
	_run(s, 2.0)
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER, "waiting to come back, it can't take it again")
	t.done()


func test_front_runner_ends_with_the_hole_and_a_leaver() -> void:
	var s := _round(["tiger", "panda", "mouse"])
	_place(s, 1, 50.0)
	_place(s, 2, 20.0)
	_place(s, 3, 10.0)
	_run(s, 0.5)
	s.eliminate(1)
	_run(s, Rules.DT)
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER, "a Front-runner whose player leaves loses it at once")
	_place(s, 2, 50.0)
	_run(s, Rules.GOLF_FU_CATCHUP_HOLD + Rules.DT)
	t.check(s.front_runner == 2, "the new leader takes it after the hold")
	s.finish_hole(3)
	t.check(s.front_runner == RoundSim.NO_FRONT_RUNNER and not (s.fighters[2] as Fighter).front_runner,
		"when the hole is won its lantern goes out")
	t.done()


func test_front_runner_cannot_sprint() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var f := Fighter.new()
	f.set_animal("tiger")
	f.front_runner = true
	var start := Vector3(-24, 0, 0)
	f.pos = start
	var input := t.frame(Vector2(1, 0))
	input.sprint = true
	for i in 15:
		f.step(input, Rules.DT, Rules.GOLF_FU_HALF.y, course)
	var walked := _walked("tiger", course, false)
	t.check(is_equal_approx(f.pos.x - start.x, walked),
		"holding sprint as the Front-runner goes no further than walking (%.3f vs %.3f m)" % [f.pos.x - start.x, walked])
	t.check(_walked("tiger", course, true) > walked * 1.3, "the others still sprint")
	t.check(f.walk_speed(course) == Rules.GOLF_FU_WALK * Rules.GOLF_FU_CATCHUP_WALK,
		"its walk is GOLF_FU_CATCHUP_WALK times the standard walk")
	t.done()


func test_front_runner_cannot_dodge() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	for leading in [true, false]:
		var f := Fighter.new()
		f.set_animal("tiger")
		f.front_runner = leading
		f.pos = Vector3(-24, 0, 0)
		f.step(t.frame(Vector2(1, 0)), Rules.DT, Rules.GOLF_FU_HALF.y, course)
		var input := t.frame(Vector2(1, 0))
		input.dodge = true
		f.step(input, Rules.DT, Rules.GOLF_FU_HALF.y, course)
		if leading:
			t.check(f.state != Fighter.State.DODGE, "the Front-runner's Dodge press does nothing")
		else:
			t.check(f.state == Fighter.State.DODGE, "the others still Dodge")
	t.done()


func test_every_animal_walks_and_sprints_the_same() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	t.check(course.drift(Vector3(-24, 0, 0)) == Vector2.ZERO and course.move_mult(Vector3(-24, 0, 0)) == 1.0,
		"the test stretch is flat and plain")
	var secs := 15.0 * Rules.DT
	var ok := true
	for animal: String in Rules.ANIMALS:
		var walk := _walked(animal, course, false) / secs
		var sprint := _walked(animal, course, true) / secs
		if absf(walk - Rules.GOLF_FU_WALK) > 0.001 or absf(sprint - Rules.GOLF_FU_WALK * Rules.SPRINT_MOVE_MULT) > 0.001:
			ok = false
			print("    %s walks %.3f and sprints %.3f m/s" % [animal, walk, sprint])
	t.check(ok, "every animal walks 5.5 m/s and sprints %.2f m/s in Golf-Fu" % (Rules.GOLF_FU_WALK * Rules.SPRINT_MOVE_MULT))
	# Prance (the unicorn's walking-speed trait) does nothing there, but still
	# does on an ordinary arena.
	var dojo := Hazard.make("dojo")
	t.check(_walked("unicorn", dojo, false, 15, Vector3.ZERO) > _walked("tiger", dojo, false, 15, Vector3.ZERO) + 0.01
			and Rules.trait_mod("unicorn", "speed") > 1.0
			and is_equal_approx(_walked("unicorn", course, false), _walked("tiger", course, false)),
		"Prance walks faster in a fight, the same in Golf-Fu")
	t.done()


func test_signature_walking_boosts_give_nothing_but_slows_stay() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var mouse := Fighter.new()
	mouse.set_animal("mouse")
	mouse.sig_buff = 1.0  # Scurry
	t.check(mouse.sig_value("speed_mult", 1.0) > 1.0, "Scurry is a walking boost")
	t.check(mouse.walk_speed(course, mouse.sig_value("speed_mult", 1.0)) == Rules.GOLF_FU_WALK,
		"Scurry gives no speed in Golf-Fu")
	t.check(mouse.walk_speed(Hazard.make("dojo"), mouse.sig_value("speed_mult", 1.0)) > mouse.stat("speed"),
		"but still does in a fight")
	var crane := Fighter.new()
	crane.set_animal("crane")
	var dance := float(Rules.SIGNATURES["crane"]["speed_mult"])
	t.check(dance < 1.0 and is_equal_approx(crane.walk_speed(course, dance), Rules.GOLF_FU_WALK * dance),
		"the Lotus Dance still slows (%.2f m/s)" % crane.walk_speed(course, dance))
	t.done()


## A hazard with every surface input on, to show Fighter.step reads them.
class Surfaces extends Hazard:
	func walk_mult(_id: int, _pos: Vector3) -> float:
		return 0.6

	func sprint_ok(_id: int, _pos: Vector3) -> bool:
		return false

	func grip(_id: int, _pos: Vector3) -> float:
		return 4.0


func test_surface_inputs_reach_fighter_step() -> void:
	var plain := Hazard.new()
	var rice := Surfaces.new()
	var f := Fighter.new()
	f.set_animal("tiger")
	t.check(is_equal_approx(f.walk_speed(rice), f.walk_speed(plain) * 0.6), "walk_mult scales its walk")
	var walk := _walked("tiger", plain, false, 15, Vector3.ZERO)
	var on_rice := _walked("tiger", rice, true, 15, Vector3.ZERO)
	t.check(on_rice < walk * 0.61, "sprint_ok false: holding sprint does not sprint (%.2f vs %.2f m)" % [on_rice, walk])
	# Grip: let go of the stick and it slides on, slowing by 4 m/s per second.
	f.pos = Vector3.ZERO
	for i in 10:
		f.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0, rice)
	var x := f.pos.x
	f.step(t.frame(), Rules.DT, 100.0, rice)
	t.check(f.pos.x > x + 0.05, "with grip it slides on after letting go (%.3f m)" % (f.pos.x - x))
	t.done()


## Which fighters start in the front row (nearer the cup) of a Round.
func _front_row(s: RoundSim) -> Array[int]:
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var tee: Vector2 = spec["tee"]
	var ahead := course.heading_at(tee) if GolfFu.winds(spec) else tee.direction_to(spec["cup"] as Vector2)
	var along := {}
	var most := -INF
	for id: int in s.fighters:
		var b := course.ball_for(id)
		along[id] = (Vector2(b.pos.x, b.pos.z) - tee).dot(ahead)
		most = maxf(most, float(along[id]))
	var out: Array[int] = []
	for id: int in along:
		if float(along[id]) > most - 0.5:
			out.append(id)
	return out


func test_front_row_rotates_each_hole() -> void:
	var entries: Array = []
	var picks := ["elephant", "duck", "monkey", "frog"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	var m := MatchSim.new()
	m.setup(entries, Rules.GOLF_FU_COURSES.keys()[0], false, false, 5, false, 1, false, true)
	var shifted := true
	for hole in 4:
		if hole > 0:
			m._start_round()  # the next hole of the course
		var want: Array[int] = []
		for k in 4:
			want.append((k + hole) % 4 + 1)
		shifted = shifted and m.sim.tee_order == want
	t.check(shifted, "on the full course the tee order shifts one place per hole")
	# Today's straight holes fit four in one line; on a hole whose tee takes
	# two rows, the shifted order puts each golfer in front equally often.
	var fronts := {1: 0, 2: 0, 3: 0, 4: 0}
	var two_rows := true
	for hole in 4:
		m.round_number = hole + 1
		var s := RoundSim.new()
		s.setup(entries, "serpent_switchback", 0, "", m._tee_order(entries))
		var row := _front_row(s)
		two_rows = two_rows and row.size() == 2
		for id: int in row:
			fronts[id] = int(fronts[id]) + 1
		var slots_ok := true
		for id: int in s.fighters:
			slots_ok = slots_ok and int((s.hazard as GolfFu).slots[id]) == id - 1
		t.check(slots_ok, "hole %d: each golfer keeps its own ball slot" % (hole + 1))
	t.check(two_rows, "four golfers start in two rows of two on a two-row tee")
	t.check(fronts.values() == [2, 2, 2, 2], "over four holes each golfer starts in the front row twice (%s)" % str(fronts))
	# One hole: the order is drawn from the Match's seeded generator.
	var orders := {}
	for seed_value: int in [1, 2, 3, 4, 5, 6]:
		var a := MatchSim.new()
		a.setup(entries, "dojo", false, false, seed_value, false, 1, false, true, "", 0, "bamboo_bend")
		var b := MatchSim.new()
		b.setup(entries, "dojo", false, false, seed_value, false, 1, false, true, "", 0, "bamboo_bend")
		t.check(a.sim.tee_order == b.sim.tee_order, "seed %d: the same single-hole order on every peer" % seed_value)
		orders[str(a.sim.tee_order)] = true
	t.check(orders.size() > 1, "different seeds draw different single-hole orders (%d)" % orders.size())
	t.done()


## Prediction replay (ADR 0003, and every peer's own replay under rollback):
## a Front-runner holding sprint on a Golf-Fu hole, resumed from its synced
## state, ends exactly where the original does.
func test_prediction_replay_matches_on_golf_fu() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var inputs := t.random_inputs(60, 11)
	for frame_in: InputFrame in inputs:
		frame_in.sprint = true
	for runner: bool in [false, true]:
		var server := Fighter.new()
		server.set_animal("unicorn")
		server.front_runner = runner
		server.pos = Vector3(-24, 0, 0)
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.GOLF_FU_HALF.y, course)
			if i == 29:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.set_animal("unicorn")
		client.apply_array(snapshot)
		for i in range(30, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.GOLF_FU_HALF.y, course)
		t.check(client.front_runner == runner and client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"replayed state equals the original on Golf-Fu (Front-runner: %s)" % runner)
	t.done()


# --- Landing on another Leg (Rules.GOLF_FU_SKIP_GUARD) --------------------------

## The test hole is a U: its first Leg runs along z = 0 and its third back
## along z = -24, with open void between (rail-less on the first Leg at
## 20-38 m along). A bear 30 m along swings full-charge at fighter 2 standing
## near that edge, knocking it toward the third Leg. Returns the Round after
## `ticks`, with every event seen in `seen`.
func _bear_knock(victim: String, balance: float, seen: Array, ticks := 240, glide_at := -1,
		recover_at := -1, sanctioned := false) -> RoundSim:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "bear"}, {"id": 2, "animal": victim}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var spec := (s.hazard as GolfFu).layout()
	var va := GolfFu.path_point(spec, 30.0, -2.5)
	var aa := GolfFu.path_point(spec, 30.0, -0.3)
	(s.fighters[2] as Fighter).pos = Vector3(va.x, 0, va.y)
	(s.fighters[1] as Fighter).pos = Vector3(aa.x, 0, aa.y)
	(s.fighters[2] as Fighter).balance = balance
	if sanctioned:
		(s.hazard as GolfFu).sanction_flight(2)
	for i in ticks:
		var bear := InputFrame.new()
		bear.aim = Vector2(0, -1)
		bear.swing = i < 40  # a full charge, released
		var me := InputFrame.new()
		if glide_at >= 0 and i >= glide_at:
			me.move = Vector2(0, -1)  # steer the umbrella on across the gap
			me.signature = i < glide_at + 2
		if recover_at >= 0 and i >= recover_at:
			me.dodge = i < recover_at + 2
		s.step({1: bear, 2: me})
		seen.append_array(s.events)
	return s


func _count(seen: Array, kind: String, id := 2) -> int:
	var n := 0
	for ev: Dictionary in seen:
		if String(ev["t"]) == kind and int(ev.get("id", -1)) == id:
			n += 1
	return n


func test_knocked_onto_another_leg_is_a_ring_out() -> void:
	var seen: Array = []
	var s := _bear_knock("tiger", 40.0, seen, 100)
	var course := s.hazard as GolfFu
	t.check(_count(seen, "golf_fu_skip") == 1 and _count(seen, "ringout") == 1 and s.ringout_times.has(2),
		"a bear's Swing knocks a tiger across the void onto the third Leg: rung out as it lands")
	var landed := Vector2.ZERO
	for ev: Dictionary in seen:
		if String(ev["t"]) == "golf_fu_skip":
			landed = Vector2(float(ev["x"]), float(ev["z"]))
	var left := float(course._footing_s[2])
	t.check(landed.y < -17.0 and absf(float(GolfFu.path_nearest(course.layout(), landed)[1]) - left) > Rules.GOLF_FU_SKIP_GUARD,
		"it came down on the third Leg, %.0f m of path from where it left" % absf(float(GolfFu.path_nearest(course.layout(), landed)[1]) - left))
	for i in roundi(Rules.GOLF_FU_RESPAWN_TIME * Rules.TICK_RATE) + 2:
		s.step({})
	var back: Fighter = s.fighters[2]
	var s_back := float(GolfFu.path_nearest(course.layout(), Vector2(back.pos.x, back.pos.z))[1])
	t.check(back.is_in() and back.pos.z > -8.0 and absf(s_back - 30.0) < 2.0,
		"4 s later it is back on the first Leg, where it left from (%.1f m along)" % s_back)
	# Knocked only into the void, it just falls: an ordinary Ring-out.
	var fell: Array = []
	_bear_knock("tiger", 100.0, fell, 100)
	t.check(_count(fell, "golf_fu_skip") == 0 and _count(fell, "ringout") == 1, "at full Balance it falls short into the void")
	t.done()


func test_gliding_onto_another_leg_is_a_ring_out() -> void:
	var seen: Array = []
	_bear_knock("duck", 100.0, seen, 160, 55)
	t.check(_count(seen, "golf_fu_skip") == 1 and _count(seen, "ringout") == 1,
		"knocked off, the duck's Umbrella Glide floats her over the void onto the third Leg: rung out as she lands")
	t.done()


func test_a_sanctioned_flight_may_land_anywhere() -> void:
	var seen: Array = []
	var s := _bear_knock("tiger", 40.0, seen, 100, -1, -1, true)
	var course := s.hazard as GolfFu
	t.check(_count(seen, "golf_fu_skip") == 0,
		"the same knock on a sanctioned route (a bridge, drum throw or boat) is no Ring-out as it lands")
	t.check(float(course._footing_s[2]) > 60.0 and not course._sanctioned.has(2),
		"where it came down on the third Leg is its footing now (%.0f m along), and the sanction is used up" % float(course._footing_s[2]))
	# A sanctioned flight that ends in the void is over too: the next knock counts.
	var void_seen: Array = []
	var v := _bear_knock("tiger", 100.0, void_seen, 100, -1, -1, true)
	t.check(not (v.hazard as GolfFu)._sanctioned.has(2), "a sanctioned flight that falls into the void ends its sanction")
	t.done()


func test_a_recovery_heads_for_the_leg_it_left() -> void:
	var course := Hazard.make(HOLE) as GolfFu
	var spec := course.layout()
	course.footing[2] = GolfFu.path_point(spec, 30.0, -3.0)
	course._footing_s[2] = 30.0
	var gap := Vector2(10.0, -18.0)  # in the void, nearer the third Leg (clear of the Bridge and the Plank)
	t.check(course.rim_outward(gap, 0.0).y > 0.5, "the nearest Leg from there is the third")
	t.check(course.recovery_heading(2, gap, 0.0).y > 0.9,
		"a Recovery from there heads back to the first Leg, the one it left (%s)" % str(course.recovery_heading(2, gap, 0.0)))
	t.check(Hazard.new().recovery_heading(2, Vector2(3, 4), 10.0).is_equal_approx(Vector2(-0.6, -0.8)),
		"on a round arena it still heads for the middle")
	# A real one: knocked toward the third Leg, it recovers back the way it came.
	var seen: Array = []
	var s := _bear_knock("tiger", 40.0, seen, 75, -1, 62)
	var f: Fighter = s.fighters[2]
	t.check(_count(seen, "golf_fu_skip") == 0 and f.recovery_time >= 0.0 and f.vel.z > 0.0,
		"a tiger knocked across uses its Recovery and flies back toward the first Leg (vel z %.1f)" % f.vel.z)
	t.done()


## A three-fighter Round on the test hole, mid-fight, the bear and panda
## parked by the tee and fighter 2 (`victim`) standing `across` m from the
## centreline `s_along` m along, its footing taken.
func _standing(victim: String, s_along: float, across: float) -> RoundSim:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "bear"}, {"id": 2, "animal": victim}, {"id": 3, "animal": "panda"}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var spec := (s.hazard as GolfFu).layout()
	var at := GolfFu.path_point(spec, s_along, across)
	(s.fighters[2] as Fighter).pos = Vector3(at.x, 0, at.y)
	(s.fighters[1] as Fighter).pos = Vector3(-25, 0, 2)
	(s.fighters[3] as Fighter).pos = Vector3(-25, 0, -2)
	for i in 12:
		s.step({})
	return s


## The review's case: knocked just off the open edge, it Recovers back onto
## the same spot, is struck along its own Leg as it lands and flies 20+ m
## over that Leg's floor. The Recovery's landing closed the flight, so that
## is an ordinary knock, never a Ring-out.
func test_a_recovery_landing_closes_the_flight() -> void:
	for bal: float in [60.0, 40.0, 20.0]:
		var spec := GolfFu.course(HOLE)
		var probe := Hazard.make(HOLE) as GolfFu
		var off := -1.0
		while probe.on_floor(GolfFu.path_point(spec, 24.0, off - 0.6), Rules.GOLF_FU_HALF.y):
			off -= 0.1
		var s := _standing("tiger", 24.0, off)
		var course := s.hazard as GolfFu
		(s.fighters[2] as Fighter).apply_hit(Vector2(0, -1), 1.0, 0.9)
		var phase := 0
		var skips := 0
		var landed_s := -1.0
		var far := 0.0
		for i in 300:
			var me := InputFrame.new()
			var f: Fighter = s.fighters[2]
			var at := Vector2(f.pos.x, f.pos.z)
			if phase == 0 and not course.on_floor(at, Rules.GOLF_FU_HALF.y):
				me.dodge = i % 2 == 0  # the Recovery
				if f.recovery_time >= 0.0:
					phase = 1
			elif phase == 1 and f.is_in() and f.pos.y < 0.05 and course.on_floor(at, Rules.GOLF_FU_HALF.y):
				landed_s = float(GolfFu.path_nearest(spec, at)[1])
				f.balance = bal
				f.apply_hit(Vector2(1, 0), 1.0, 1.1 * Rules.GOLF_FU_KNOCK_MULT)  # a bear's full Swing, along the Leg
				phase = 2
			s.step({2: me})
			if phase == 2 and (s.fighters[2] as Fighter).is_in():
				var g: Fighter = s.fighters[2]
				far = maxf(far, float(GolfFu.path_nearest(spec, Vector2(g.pos.x, g.pos.z))[1]) - landed_s)
			skips += _count(s.events, "golf_fu_skip")
		t.check(phase == 2 and skips == 0 and far > Rules.GOLF_FU_SKIP_GUARD,
			"Balance %.0f: recovered back onto its Leg at %.1f m, then knocked %.1f m along it: no Ring-out (%d)" % [bal, landed_s, far, skips])
	t.done()


## A knock across the inside of a bend gains a little path for a short hop:
## not a Leg jump, so no Ring-out, and it lands with its footing there.
func test_a_knock_across_a_bend_is_no_ring_out() -> void:
	var spec := GolfFu.course(HOLE)
	var ok := true
	var hopped := 0
	for start_s: float in [38.0, 40.0, 42.0]:
		var s := _standing("tiger", start_s, -2.0)
		var course := s.hazard as GolfFu
		var f: Fighter = s.fighters[2]
		var target := GolfFu.path_point(spec, start_s + 22.0, 0.0)
		f.balance = 50.0
		f.apply_hit((target - Vector2(f.pos.x, f.pos.z)).normalized(), 1.0, 1.1 * Rules.GOLF_FU_KNOCK_MULT)
		var seen: Array = []
		var left := false
		for i in 200:
			s.step({})
			left = left or course._left_floor.has(2)
			seen.append_array(s.events)
		if left:
			hopped += 1
		ok = ok and _count(seen, "golf_fu_skip") == 0
	t.check(ok and hopped >= 1, "knocked across the inside of the first bend (%d over the void): never rung out" % hopped)
	t.done()


func test_frog_reels_its_far_ball_into_the_paddle() -> void:
	var s := _round(["frog", "panda"])
	var course := s.hazard as GolfFu
	_place(s, 1, 20.0)
	var frog: Fighter = s.fighters[1]
	(s.fighters[2] as Fighter).pos = frog.pos + Vector3(0, 0, 8)
	var spec := course.layout()
	var dir := GolfFu.path_point(spec, 21.0, 0.0) - GolfFu.path_point(spec, 20.0, 0.0)
	dir = dir.normalized()
	var ball := course.ball_for(1)
	var at := Vector2(frog.pos.x, frog.pos.z) + dir * float(Rules.signature("frog")["range"])
	ball.pos = Vector3(at.x, frog.pos.y, at.y)
	ball.vel = Vector3.ZERO
	s.step({1: t.frame(Vector2.ZERO, dir, false, false, false, true)})
	var smacked := false
	for i in 30:
		s.step({1: t.frame(Vector2.ZERO, dir)})
		for ev: Dictionary in s.events:
			smacked = smacked or (String(ev["t"]) == "sig_fx" and String(ev["k"]) == "smack")
	t.check(smacked, "Lily-Za's tongue reels her ball from the far end of the lane into the paddle")
	t.done()
