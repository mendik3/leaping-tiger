extends RefCounted
## Lantern Banks (docs/golf-fu-course.md, hole 2): its shape, its trap
## lanterns as placed, the bot gate, four bots and a rollback check.

var t: RuleTests

const HOLE := "lantern_banks"
const STROKES := 10  ## the bot gate's strokes (length / 5.5 + 2.0 s each, x1.5, x2)


func test_shape() -> void:
	GolfFuHoleChecks.shape(t, HOLE, 178.4)
	var spec := GolfFuPath.course(HOLE)
	var bridge := _bridge(spec)
	t.check(not bridge.is_empty() and (bridge["a"] as Vector2).distance_to(bridge["b"]) > 19.0,
		"the gong gate bridge spans the hairpin's koi water (%.1f m)" % (bridge["a"] as Vector2).distance_to(bridge["b"]))
	var from := GolfFuPath.path_coords(spec, bridge["a"]).x
	var to := GolfFuPath.path_coords(spec, bridge["b"]).x
	t.check(from < 25.0 and to - from > 0.6 * 178.4,
		"the gate bridge leaves near the tee (s %.0f) and skips most of the hole (to s %.0f)" % [from, to])
	var wires: Array = spec["trap_wires"]
	var exit_s := GolfFuPath.path_coords(spec, wires[1][4]).x
	t.check(wires.size() == 2 and exit_s < from, "two trap lanterns, the violet one's exit behind the gate (s %.1f)" % exit_s)
	t.done()


func _bridge(spec: Dictionary) -> Dictionary:
	for piece: Dictionary in spec["floors"]:
		if String(piece["family"]) == "gong_gates":
			return piece
	return {}


## A ball at (s0, a0), struck along the path at `speed` `at` s into the
## fight: whether a trap lantern caught it within `secs`.
func _caught(s0: float, a0: float, speed: float, at: float, secs := 6.0) -> bool:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 1.0, 5.5))
	var b := course.ball_for(1)
	var p := GolfFuPath.path_point(spec, s0, a0)
	b.pos = Vector3(p.x, 0, p.y)
	b.vel = Vector3.ZERO
	while s.fight_time < at - 0.001:
		s.step({1: InputFrame.new()})
	var way: Vector2 = GolfFuPath.path_at(spec, s0)[1]
	b.pos = Vector3(p.x, 0, p.y)
	b.vel = Vector3(way.x, 0, way.y) * speed
	course.strokes[1] = 1
	for i in ceili(secs / Rules.DT):
		s.step({1: InputFrame.new()})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_traps_catch":
				return true
	return false


## The gold lantern's phase is set so the opening full Swing down the middle
## (a real one, a light's, a medium's and a heavy's, pressed in the first
## 0.3 s) is never caught.
func test_a_full_tee_putt_down_the_middle_passes_gold() -> void:
	var spec := GolfFuPath.course(HOLE)
	var all_clear := true
	for press: float in [0.0, 0.3]:
		for animal: String in ["mouse", "tiger", "elephant"]:
			var r := GolfFuTestKit.swing(HOLE, animal, GolfFuPath.path_point(spec, 4.0, 0.0), GolfFuPath.path_at(spec, 4.0)[1],
				1.0, 4.0, false, 0.5, press)
			all_clear = all_clear and not (r["events"] as Dictionary).has("golf_fu_traps_catch")
	t.check(all_clear, "a full tee Swing down the middle, pressed in the first 0.3 s, is never caught by gold")
	t.check(_caught(31.0, 1.3, 0.0, 0.0, 5.0), "a ball left on gold's wire is caught as the lantern sweeps over it")
	t.done()


## The violet lantern swings across the gate bridge every 3 s: a ball rolled
## across the bridge is caught at some moments, not at others.
func test_violet_catches_some_balls_crossing_the_bridge() -> void:
	var spec := GolfFuPath.course(HOLE)
	var bridge := _bridge(spec)
	var a: Vector2 = bridge["a"]
	var b: Vector2 = bridge["b"]
	var start := a.lerp(b, 0.4)  # just past the gate
	var caught := 0
	for k in 6:
		var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
		var course := s.hazard as GolfFu
		GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 1.0, 5.5))
		var ball := course.ball_for(1)
		ball.pos = Vector3(start.x, 0, start.y)
		ball.vel = Vector3.ZERO
		while s.fight_time < k * 0.5 - 0.001:
			s.step({1: InputFrame.new()})
		var way := a.direction_to(b) * 6.0
		ball.pos = Vector3(start.x, 0, start.y)
		ball.vel = Vector3(way.x, 0, way.y)
		course.strokes[1] = 1
		for i in ceili(2.0 / Rules.DT):
			s.step({1: InputFrame.new()})
			for ev: Dictionary in s.events:
				caught += 1 if String(ev["t"]) == "golf_fu_traps_catch" and int(ev["k"]) == 1 else 0
	t.check(caught >= 1 and caught <= 5, "the violet lantern catches some balls crossing the bridge, not all (%d of 6)" % caught)
	t.done()


## The playtest note: the gong gate's reward must be big. A hard charged
## Swing (12-14 m/s) along the bridge is stopped by the shut portcullis; with
## the gong struck it crosses onto the dog-leg 120 m on, unless the violet
## lantern swinging over the bridge catches it and drops it back behind the
## gate (some moments, not all). A soft putt does not make it across.
func test_the_gate_bridge_is_a_big_timed_skip() -> void:
	var landed := 0
	var caught := 0
	var through_shut := 0
	for open: bool in [false, true]:
		for speed: float in [12.0, 14.0]:
			for k in 6:
				var r := _bridge_shot(open, speed, k * 0.5)
				through_shut += int(not open and float(r[0]) > 100.0)
				landed += int(open and float(r[0]) > 140.0 and absf(float(r[1])) < 4.5)
				caught += int(open and bool(r[2]))
	t.check(through_shut == 0, "with the gate shut, no full Swing gets across")
	t.check(landed >= 3, "with the gong struck, well-timed full Swings land on the dog-leg past s 140 (%d of 12)" % landed)
	t.check(caught >= 2, "the violet lantern throws some back behind the gate (%d of 12)" % caught)
	var soft := _bridge_shot(true, 7.0, 1.5)
	t.check(float(soft[0]) < 140.0 or absf(float(soft[1])) > 4.5, "a soft putt does not reach the dog-leg")
	t.done()


## A ball struck along the gate bridge from its start at `speed`, `at` s into
## the fight, the gate open (as if the gong was just struck) or shut:
## [s, across, caught by a lantern] 8 s later.
func _bridge_shot(open: bool, speed: float, at: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFuPath.path_point(spec, 1.0, 5.5))
	while s.fight_time < at - 0.001:
		s.step({1: InputFrame.new()})
	var bridge := _bridge(spec)
	var a: Vector2 = bridge["a"]
	var dir := a.direction_to(bridge["b"])
	var p := a + dir
	var b := course.ball_for(1)
	b.pos = Vector3(p.x, 0, p.y)
	b.vel = Vector3(dir.x, 0, dir.y) * speed
	course.strokes[1] = 1
	if open:
		for fam: GolfFuGimmick in course.gimmicks:
			if fam is GolfFuGongGates:
				(fam as GolfFuGongGates).close_at[0] = s.fight_time + Rules.GOLF_FU_GATE_OPEN
	var caught := false
	for i in ceili(8.0 / Rules.DT):
		s.step({1: InputFrame.new()})
		for ev: Dictionary in s.events:
			caught = caught or String(ev["t"]) == "golf_fu_traps_catch"
	var c := GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z))
	return [c.x, c.y, caught]


func test_bot_gate() -> void:
	GolfFuHoleChecks.gate(t, HOLE, STROKES)
	t.done()


func test_bots_from_the_hairpin_and_the_green() -> void:
	var limit := GolfFuHoleChecks.budget(HOLE, STROKES)
	GolfFuHoleChecks.from_spot(t, HOLE, "elephant", 66.0, -2.8, limit)  # the stream's mouth by the pond
	GolfFuHoleChecks.from_spot(t, HOLE, "mouse", 110.0, 2.0, limit)  # the return Leg, past the hairpin
	GolfFuHoleChecks.from_spot(t, HOLE, "tiger", 146.0, 1.0, limit)  # the dog-leg, at the gate bridge's landing
	GolfFuHoleChecks.from_spot(t, HOLE, "duck", 170.0, -3.0, limit, 7)  # by the pond behind the cup
	t.done()


func test_four_bots_finish() -> void:
	GolfFuHoleChecks.four_bots(t, HOLE, 240.0)
	t.done()


## Rollback: a ball is left on gold's wire early on (a throw-back), so the
## catch and drop replay exactly.
func test_rollback_with_a_throw_back() -> void:
	var spot := GolfFuPath.path_point(GolfFuPath.course(HOLE), 31.0, 1.3)
	var counts := GolfFuTestKit.rollback(t, HOLE, 1500, func(m: MatchSim, tick: int) -> void:
		if tick == 400:
			var b := (m.sim.hazard as GolfFu).ball_for(m.ids()[0])
			b.pos = Vector3(spot.x, 0, spot.y)
			b.vel = Vector3.ZERO)
	var ev: Dictionary = counts["events"]
	t.check(int(ev.get("golf_fu_traps_catch", 0)) >= 1 and int(ev.get("golf_fu_traps_drop", 0)) >= 1,
		"the rollback run saw a trap-lantern throw-back (%d catches)" % int(ev.get("golf_fu_traps_catch", 0)))
	t.done()
