extends RefCounted
## Taiko drums (GolfFuTaikoDrums) on test_taiko_drums: balls pop over the gap,
## plain drums bounce a fighter once, the beat drum throws fighters on the
## BOOM (a sanctioned flight), bots, rollback.

var t: RuleTests

const HOLE := "test_taiko_drums"
const PLAIN := 0
const BEAT := 1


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
	t.check(not GolfFuTaikoDrums.is_beat(149) and GolfFuTaikoDrums.is_beat(150) and GolfFuTaikoDrums.is_beat(300),
		"a BOOM every GOLF_FU_DRUM_BEAT s of ticks")
	t.check(absf(GolfFuTaikoDrums.to_beat(4.0) - 1.0) < 0.001 and GolfFuTaikoDrums.to_beat(5.0) < 0.001, "to_beat counts down")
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


func test_the_beat_drum_throws_a_fighter_onto_its_target() -> void:
	var s := _round()
	var f: Fighter = s.fighters[1]
	var d := _drum(BEAT)
	while s.fight_time < Rules.GOLF_FU_DRUM_BEAT - 0.5:
		s.step({})
	GolfFuTestKit.put(f, d["at"])
	var throws := 0
	var skips := 0
	var outs := 0
	for k in ceili(2.5 / Rules.DT):
		s.step({})
		throws += _count(s, "golf_fu_taiko_drums_throw")
		skips += _count(s, "golf_fu_skip")
		outs += _count(s, "ringout")
	var at := Vector2(f.pos.x, f.pos.z)
	t.check(throws == 1, "thrown on the BOOM (%d)" % throws)
	t.check(skips == 0 and outs == 0 and f.is_in(), "a sanctioned flight: no Ring-out")
	t.check(at.distance_to(d["to"]) < 2.5, "it lands by the target (%.1f m off)" % at.distance_to(d["to"]))
	var course := s.hazard as GolfFu
	t.check(course.progress(1) > 85.0, "its footing is the far Leg now (%.1f)" % course.progress(1))
	t.done()


func test_struck_in_the_air_it_falls_into_the_gap() -> void:
	var s := _round()
	var f: Fighter = s.fighters[1]
	var d := _drum(BEAT)
	while s.fight_time < Rules.GOLF_FU_DRUM_BEAT - 0.3:
		s.step({})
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
	t.check(outs >= 1, "it falls into the gap: a Ring-out (%d)" % outs)
	t.done()


func test_bots_hole_out_and_never_stay_on_a_drum() -> void:
	for animal: String in ["tiger", "elephant", "mouse"]:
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


func test_rollback_with_a_beat_throw_and_a_pop() -> void:
	var poke := func(m: MatchSim, _tick: int) -> void:
		var course := m.sim.hazard as GolfFu
		var spec := course.layout()
		var list := GolfFuTaikoDrums.drums(spec)
		var tick_now := roundi(m.sim.fight_time / Rules.DT)
		var every := roundi(Rules.GOLF_FU_DRUM_BEAT / Rules.DT)
		if tick_now % every == every - 3 and tick_now < 2 * every:
			var f: Fighter = m.sim.fighters[m.sim.fighters.keys()[0]]
			if f.is_in() and f.state == Fighter.State.NORMAL:
				GolfFuTestKit.put(f, (list[1] as Dictionary)["at"])
		if tick_now == 60:
			var id: int = m.sim.fighters.keys()[1]
			var ball := course.ball_for(id)
			var c: Vector2 = (list[0] as Dictionary)["at"]
			ball.pos = Vector3(c.x - 3.0, 0, c.y)
			ball.vel = Vector3(17, 0, 0)
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_taiko_drums_throw", 0)) >= 1, "a beat throw happened (%d)" % int(ev.get("golf_fu_taiko_drums_throw", 0)))
	t.check(int(ev.get("golf_fu_taiko_drums_pop", 0)) >= 1, "a ball popped (%d)" % int(ev.get("golf_fu_taiko_drums_pop", 0)))
	t.done()
