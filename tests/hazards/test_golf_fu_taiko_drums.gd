extends RefCounted
## Taiko drums (GolfFuTaikoDrums) on test_taiko_drums: balls pop over the gap
## off a plain drum, which bounces a fighter once; the throw drum throws balls
## and fighters whatever their pace, true for a square hit and short for a
## glancing one (a sanctioned flight for fighters), bots, rollback.

var t: RuleTests

const HOLE := "test_taiko_drums"
const PLAIN := 0
const THROW := 1


func _drum(i: int) -> Dictionary:
	return GolfFuTaikoDrums.drums(GolfFu.course(HOLE))[i]


func _round() -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(GolfFu.course(HOLE), 4.0, 0.0))
	return s


func _count(s: RoundSim, kind: String) -> int:
	var n := 0
	for ev: Dictionary in s.events:
		if String(ev["t"]) == kind:
			n += 1
	return n


func test_the_drums_resolve_on_the_floor_with_targets_across_the_gap() -> void:
	var spec := GolfFu.course(HOLE)
	for i in 2:
		var d := _drum(i)
		t.check(GolfFuPath.edge_room(spec, d["at"]) >= float(d["radius"]), "drum %d sits on its Leg" % i)
		t.check(GolfFuPath.edge_room(spec, d["to"]) > 2.0, "its target is on the far Leg")
		var mid := (d["at"] as Vector2).lerp(d["to"], 0.5)
		t.check(GolfFuPath.edge_room(spec, mid) < 0.0, "its throw line crosses the void")
	t.check(bool(spec["void_edges"]), "a hole with drums has void edges")
	t.check(not bool(_drum(PLAIN)["throws"]) and bool(_drum(THROW)["throws"]), "a plain drum and a throw drum")
	t.done()


## A ball rolled at `speed` straight onto drum i's skin: [pops, its progress
## once at rest, lost (Dunked)].
func _pop(i: int, speed: float) -> Array:
	var s := _round()
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var d := _drum(i)
	var c: Vector2 = d["at"]
	ball.pos = Vector3(c.x - 3.0, 0, c.y)
	ball.vel = Vector3(speed, 0, 0)
	var pops := 0
	var lost := false
	for k in ceili(5.0 / Rules.DT):
		s.step({})
		pops += _count(s, "golf_fu_taiko_drums_pop")
		lost = lost or _count(s, "golf_fu_dunk") > 0
	return [pops, course.progress_at(Vector2(ball.pos.x, ball.pos.z)), lost]


func test_a_fast_ball_pops_over_the_gap_onto_the_far_leg() -> void:
	var run := _pop(PLAIN, 17.0)
	t.check(int(run[0]) == 1, "one pop (%d)" % run[0])
	t.check(not bool(run[2]) and float(run[1]) > 95.0, "it lands on the far Leg, over the rails (s %.1f)" % run[1])
	var slow := _pop(PLAIN, 3.5)
	t.check(int(slow[0]) == 0 or bool(slow[2]) or float(slow[1]) < 40.0,
		"a ball barely reaching the skin does not fly over (s %.1f)" % slow[1])
	var short := _pop(PLAIN, 9.0)
	t.check(int(short[0]) == 1 and bool(short[2]), "a pop short of the far Leg is Dunked in the void")
	t.done()


func test_a_plain_drum_bounces_a_fighter_once() -> void:
	var s := _round()
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, _drum(PLAIN)["at"])
	var bounces := 0
	for k in ceili(3.0 / Rules.DT):
		s.step({})
		bounces += _count(s, "golf_fu_taiko_drums_bounce")
	t.check(bounces == 1, "standing on it: one bounce, not trapped (%d)" % bounces)
	t.check(f.is_in() and f.state == Fighter.State.NORMAL, "and back on its feet on the skin")
	t.done()


## A ball rolled at drum i from 3 m before it, heading `off` m to the side
## of its middle, at `speed`: [thrown, Dunked, where it rests (x, z)].
func _throw_ball(speed: float, off: float) -> Array:
	var s := _round()
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var d := _drum(THROW)
	var c: Vector2 = d["at"]
	course.stroke(1)
	ball.pos = Vector3(c.x - 3.0, 0, c.y + off)
	ball.vel = Vector3(speed, 0, 0)
	var thrown := 0
	var lost := false
	for k in ceili(5.0 / Rules.DT):
		s.step({})
		thrown += _count(s, "golf_fu_taiko_drums_pop")
		lost = lost or _count(s, "golf_fu_dunk") > 0
	return [thrown, lost, Vector2(ball.pos.x, ball.pos.z)]


func test_the_throw_drum_throws_a_square_ball_true_at_any_pace() -> void:
	var to: Vector2 = _drum(THROW)["to"]
	for speed: float in [4.0, 8.0, 17.0]:
		var run := _throw_ball(speed, 0.0)
		t.check(int(run[0]) == 1 and not bool(run[1]) and (run[2] as Vector2).distance_to(to) < 2.0,
			"a square %.1f m/s ball is thrown onto the target (%.1f m off)" % [speed, (run[2] as Vector2).distance_to(to)])
	t.done()


func test_a_glancing_ball_drops_short_into_the_gap() -> void:
	var run := _throw_ball(8.0, 1.0)
	t.check(int(run[0]) == 1 and bool(run[1]), "a ball clipping the rim is thrown short and Dunked")
	t.done()


## A fighter walking onto the throw drum, aimed `off` m to the side of its
## middle: [thrown, rung out, where it stands after (x, z), footing progress].
func _walk_on(off: float) -> Array:
	var s := _round()
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[1]
	var d := _drum(THROW)
	var c: Vector2 = d["at"]
	GolfFuTestKit.put(f, c + Vector2(-2.5, off))
	var throws := 0
	var outs := 0
	var skips := 0
	for k in ceili(3.0 / Rules.DT):
		var frame := InputFrame.new()
		frame.move = Vector2(1, 0) if throws == 0 else Vector2.ZERO
		s.step({1: frame})
		throws += _count(s, "golf_fu_taiko_drums_throw")
		outs += _count(s, "ringout")
		skips += _count(s, "golf_fu_skip")
	return [throws, outs + skips, Vector2(f.pos.x, f.pos.z), course.progress(1)]


func test_a_fighter_walking_square_onto_the_throw_drum_is_thrown_onto_its_target() -> void:
	var run := _walk_on(0.0)
	var to: Vector2 = _drum(THROW)["to"]
	t.check(int(run[0]) == 1, "thrown stepping on, no waiting (%d)" % run[0])
	t.check(int(run[1]) == 0, "a sanctioned flight: no Ring-out")
	t.check((run[2] as Vector2).distance_to(to) < 2.5, "it lands by the target (%.1f m off)" % (run[2] as Vector2).distance_to(to))
	t.check(float(run[3]) > 85.0, "its footing is the far Leg now (%.1f)" % float(run[3]))
	t.done()


func test_a_fighter_clipping_the_rim_falls_short_into_the_gap() -> void:
	var run := _walk_on(1.05)
	t.check(int(run[0]) == 1 and int(run[1]) >= 1, "thrown short off the rim: a Ring-out into the gap")
	t.done()


func test_struck_in_the_air_it_falls_into_the_gap() -> void:
	var s := _round()
	var f: Fighter = s.fighters[1]
	var d := _drum(THROW)
	GolfFuTestKit.put(f, d["at"])
	var outs := 0
	var since := -1
	for k in ceili(6.0 / Rules.DT):
		s.step({})
		if _count(s, "golf_fu_taiko_drums_throw") > 0:
			since = 0
		elif since >= 0:
			since += 1
		if since == 5:
			f.vel = Vector3(f.vel.x * 0.4, f.vel.y, f.vel.z * 0.4)  # a blow in mid-air: it falls short
		if since == 6:
			t.check(not (s.hazard as GolfFu)._sanctioned.has(1), "struck, its flight is no longer sanctioned")
		outs += _count(s, "ringout")
	t.check(since >= 0 and outs >= 1, "it falls into the gap: a Ring-out (%d)" % outs)
	t.done()


func test_bots_hole_out_and_never_stay_on_a_drum() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": animal}], HOLE)
		s.phase = RoundSim.Phase.FIGHT
		var course := s.hazard as GolfFu
		var brain := BotBrain.new(1)
		var bounces := 0
		for i in ceili(150.0 / Rules.DT):
			var frame := brain.think_in_sim(s, 1)
			s.step({1: InputFrame.unpack(frame.pack())})
			bounces += _count(s, "golf_fu_taiko_drums_bounce")
			if s.phase != RoundSim.Phase.FIGHT:
				break
		t.check(course.holed, "a lone %s bot holes out (%.0f s)" % [animal, s.fight_time])
		t.check(bounces < 10, "and is never trapped bouncing (%d bounces)" % bounces)
	t.done()


func test_rollback_with_a_throw_and_a_pop() -> void:
	var poke := func(m: MatchSim, _tick: int) -> void:
		var course := m.sim.hazard as GolfFu
		var spec := course.layout()
		var list := GolfFuTaikoDrums.drums(spec)
		var tick_now := roundi(m.sim.fight_time / Rules.DT)
		if tick_now == 120:
			var f: Fighter = m.sim.fighters[m.sim.fighters.keys()[0]]
			if f.is_in() and f.state == Fighter.State.NORMAL:
				GolfFuTestKit.put(f, (list[1] as Dictionary)["at"])
		if tick_now == 60:
			var id: int = m.sim.fighters.keys()[1]
			var ball := course.ball_for(id)
			var c: Vector2 = (list[0] as Dictionary)["at"]
			ball.pos = Vector3(c.x - 3.0, 0, c.y)
			ball.vel = Vector3(17, 0, 0)
		if tick_now == 200:
			var id: int = m.sim.fighters.keys()[1]
			var ball := course.ball_for(id)
			var c: Vector2 = (list[1] as Dictionary)["at"]
			ball.pos = Vector3(c.x - 3.0, 0, c.y)
			ball.vel = Vector3(6, 0, 0)
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_taiko_drums_throw", 0)) >= 1, "a fighter was thrown (%d)" % int(ev.get("golf_fu_taiko_drums_throw", 0)))
	t.check(int(ev.get("golf_fu_taiko_drums_pop", 0)) >= 2, "balls popped and were thrown (%d)" % int(ev.get("golf_fu_taiko_drums_pop", 0)))
	t.done()
