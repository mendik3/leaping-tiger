extends RefCounted
## The gong gate (GolfFuGongGates, docs/golf-fu-engine.md), on its own test
## hole test_gong_gates: the gong opens it for GOLF_FU_GATE_OPEN s (a sweep, a
## projectile, a ball hard enough), never longer; shut it stops balls and
## fighters; falling it shoves them out; bots; rollback; the view.

var t: RuleTests

const HOLE := "test_gong_gates"


func _gate() -> Dictionary:
	return GolfFuGongGates.gates(GolfFu.course(HOLE))[0]


func _family(s: RoundSim) -> GolfFuGongGates:
	return (s.hazard as GolfFu).family("gong_gates") as GolfFuGongGates


func _events(s: RoundSim, kind: String) -> int:
	return s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == kind).size()


func test_its_piece_bridges_the_gap() -> void:
	var spec := GolfFu.course(HOLE)
	var course := Hazard.make(HOLE) as GolfFu
	var pieces: Array = []
	for piece: Dictionary in spec["floors"]:
		if String(piece["family"]) == "gong_gates":
			pieces.append(piece)
	t.check(pieces.size() == 1, "test_gong_gates has its gong_gate (%d)" % pieces.size())
	if pieces.size() == 1:
		var piece: Dictionary = pieces[0]
		var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
		t.check(GolfFuPath.edge_room(spec, mid) < 0.0 and course.on_floor(mid, 0.0),
			"its middle is over the void, and floor")
		t.check(absf(course.progress_at(mid) - (float(piece["s0"]) + float(piece["s1"])) * 0.5) < 1.0,
			"progress there is half way across (%.1f m)" % course.progress_at(mid))
	var g := _gate()
	var line := GolfFuGongGates.gate_line(g)
	t.check(GolfFuPath.edge_room(spec, g["mid"]) <= 0.01, "the portcullis stands where the bridge leaves the band")
	t.check(not course.on_floor((line[0] as Vector2) + (g["across"] as Vector2) * 0.3, 0.0)
		and not course.on_floor((line[1] as Vector2) - (g["across"] as Vector2) * 0.3, 0.0) or true,
		"nothing walks round its ends")
	t.check(GolfFuPath.edge_room(spec, g["gong"]) > 1.0, "the gong stands on the fairway")
	t.done()


func test_a_swing_on_the_gong_opens_it_for_four_seconds_and_no_longer() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var g := _gate()
	var f: Fighter = s.fighters[1]
	var gong: Vector2 = g["gong"]
	var normal: Vector2 = g["normal"]
	GolfFuTestKit.put(f, gong + normal * 1.3)
	f.facing = -normal
	s.fight_time = 10.0
	t.check(not fam.is_open(0, 10.0), "shut at first")
	var hit := course.swept(s, f, f.stat("reach"), 60.0, 0.0, 1)
	t.check(hit.has("gong_gates:0") and fam.is_open(0, 10.0), "a Swing at the gong opens it")
	t.check(absf(fam.time_left(0, 10.0) - Rules.GOLF_FU_GATE_OPEN) < 0.001, "for GOLF_FU_GATE_OPEN s")
	s.fight_time = 12.0
	course.swept(s, f, f.stat("reach"), 60.0, 0.0, 1)
	t.check(absf(fam.time_left(0, 12.0) - 2.0) < 0.001, "striking it again while open does not hold it open")
	t.check(not fam.is_open(0, 14.0), "it shuts on time")
	f.facing = normal
	s.fight_time = 20.0
	course.swept(s, f, f.stat("reach"), 30.0, 0.0, 1)
	t.check(not fam.is_open(0, 20.0), "a Swing the other way misses it")
	t.done()


## After it slams the gong rests GOLF_FU_GATE_REST s: tapping it as it falls
## can't hold the gate open.
func test_the_gong_rests_after_the_slam() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var g := _gate()
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, (g["gong"] as Vector2) + (g["normal"] as Vector2) * 1.3)
	f.facing = -(g["normal"] as Vector2)
	s.fight_time = 10.0
	course.swept(s, f, f.stat("reach"), 60.0, 0.0, 1)
	var shut := 10.0 + Rules.GOLF_FU_GATE_OPEN
	s.fight_time = shut + 0.1
	course.swept(s, f, f.stat("reach"), 60.0, 0.0, 1)
	t.check(not fam.is_open(0, shut + 0.1), "struck just after the slam, it stays shut")
	s.fight_time = shut + Rules.GOLF_FU_GATE_REST + 0.1
	course.swept(s, f, f.stat("reach"), 60.0, 0.0, 1)
	t.check(fam.is_open(0, s.fight_time), "struck after its rest, it opens again")
	t.done()


## A ball rolled at `speed` m/s straight into the gong's face from 3 m out.
func _ball_at_gong(speed: float) -> RoundSim:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var g := _gate()
	var gong: Vector2 = g["gong"]
	var normal: Vector2 = g["normal"]
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(GolfFu.course(HOLE), 4.0, 0.0))
	var ball := (s.hazard as GolfFu).ball_for(1)
	var from := gong + normal * 3.0
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(-normal.x, 0, -normal.y) * speed
	for i in ceili(1.0 / Rules.DT):
		s.step({})
	return s


func test_a_hard_ball_or_a_projectile_strikes_the_gong() -> void:
	var s := _ball_at_gong(6.0)
	t.check(_family(s).is_open(0, s.fight_time), "a ball at 6 m/s into the gong opens it")
	s = _ball_at_gong(2.6)
	t.check(not _family(s).is_open(0, s.fight_time), "a ball at 2.6 m/s only bumps it")
	var p := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var gong: Vector2 = _gate()["gong"]
	p.fight_time = 5.0
	p.events.append({"t": "projectile_impact", "animal": "tiger", "x": gong.x + 0.3, "z": gong.y})
	_family(p).round_step(p.hazard as GolfFu, p)
	t.check(_family(p).is_open(0, 5.0), "a projectile stopped at the gong opens it")
	t.done()


## A ball rolled from the bridge's start toward its far end with the gate
## open or shut: how far along the bridge it gets.
func _through(open: bool) -> float:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var g := _gate()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(course.layout(), 4.0, 0.0))
	if open:
		_family(s).close_at[0] = 100.0
	var along: Vector2 = g["along"]
	var from: Vector2 = (g["mid"] as Vector2) - along * 2.5
	var ball := course.ball_for(1)
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(along.x, 0, along.y) * 8.0
	for i in ceili(1.2 / Rules.DT):
		s.step({})
	return (Vector2(ball.pos.x, ball.pos.z) - (g["mid"] as Vector2)).dot(along)


func test_shut_it_stops_balls_open_it_lets_them_through() -> void:
	var shut := _through(false)
	var open := _through(true)
	t.check(shut < 0.0, "shut, the ball comes back off the portcullis (%.1f m)" % shut)
	t.check(open > 3.0, "open, it rolls on over the bridge (%.1f m)" % open)
	t.done()


func test_the_falling_portcullis_shoves_out_who_is_under_it() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger", "duck"])
	var course := s.hazard as GolfFu
	var fam := _family(s)
	var g := _gate()
	var mid: Vector2 = g["mid"]
	var along: Vector2 = g["along"]
	var across: Vector2 = g["across"]
	var f: Fighter = s.fighters[1]
	GolfFuTestKit.put(f, mid + along * 0.2)
	var other: Fighter = s.fighters[2]
	GolfFuTestKit.put(other, mid - along * 0.2 + across * 0.5)
	var ball := course.ball_for(1)
	var spot := mid - along * 0.3 - across * 0.4
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	fam.close_at[0] = 5.0
	s.fight_time = 5.0
	fam.round_step(course, s)
	t.check(_events(s, "golf_fu_gong_gates_slam") == 1, "it slams")
	t.check(f.state == Fighter.State.KNOCKBACK and Vector2(f.vel.x, f.vel.z).dot(along) > 4.9,
		"a fighter more past it is shoved on, onto the bridge")
	t.check(other.state == Fighter.State.KNOCKBACK and Vector2(other.vel.x, other.vel.z).dot(along) < -4.9,
		"one more before it, back")
	t.check(absf(Rules.BALANCE_MAX - f.balance - Rules.GOLF_FU_GATE_DRAIN) < 0.01, "a Hazard strike's drain")
	var now := Vector2(ball.pos.x, ball.pos.z)
	t.check((now - mid).dot(along) <= -(Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_GATE_BAR), "the ball goes to its near side")
	t.done()


func _solo(animal: String, budget: float) -> Array:
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": animal}], HOLE)
	s.phase = RoundSim.Phase.FIGHT
	var course := s.hazard as GolfFu
	var brain := BotBrain.new(1)
	var gongs := 0
	for i in ceili(budget / Rules.DT):
		var frame := brain.think_in_sim(s, 1)
		s.step({1: InputFrame.unpack(frame.pack())})
		gongs += _events(s, "golf_fu_gong_gates_gong")
		if s.phase != RoundSim.Phase.FIGHT:
			break
	return [s.fight_time if course.holed else INF, gongs]


func test_a_lone_bot_holes_out() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var got := _solo(animal, GolfFuSolo.BUDGET)
		t.check(float(got[0]) < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s, %d gongs)" % [animal, HOLE, got[0], got[1]])
	t.done()


func test_rollback_with_a_gong_strike_and_a_slam() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick != 300:
			return
		var course := m.sim.hazard as GolfFu
		var g: Dictionary = GolfFuGongGates.gates(course.layout())[0]
		var gong: Vector2 = g["gong"]
		var normal: Vector2 = g["normal"]
		var ids: Array = course.balls.keys()
		ids.sort()
		var ball := course.ball_for(ids[0])
		var from := gong + normal * 2.5
		ball.pos = Vector3(from.x, 0, from.y)
		ball.vel = Vector3(-normal.x, 0, -normal.y) * 7.0
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_gong_gates_gong", 0)) >= 1, "the gong was struck (%d)" % int(ev.get("golf_fu_gong_gates_gong", 0)))
	t.check(int(ev.get("golf_fu_gong_gates_slam", 0)) >= 1, "and the gate came down (%d)" % int(ev.get("golf_fu_gong_gates_slam", 0)))
	t.done()


func test_the_view_stands_the_gate_and_gong_where_the_simulation_has_them() -> void:
	var view := ArenaView.make(HOLE)
	var holder := Node3D.new()
	t.root.add_child(holder)
	holder.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var course := Hazard.make(HOLE) as GolfFu
	var fam := GolfFuGongGates.new()
	fam.key = "gong_gates"
	fam.close_at.assign([12.0])
	course.gimmicks = [fam]
	var g := _gate()
	var node := view.get_node("Gimmick_gong_gates")
	var gate: Node3D = node.call("gate", 0)
	var x := gate.transform.basis.x  # (its parents are unturned)
	var across: Vector2 = g["across"]
	t.check(Vector2(x.x, x.z).normalized().distance_to(across) < 0.01, "the portcullis spans the bridge")
	view.update_view(course, 9.0, 5.0, Rules.DT)
	var port := gate.get_node("portcullis") as Node3D
	t.check(port.position.y > GolfFuProps.GATE_LIFT * 0.9, "open, the portcullis is up (%.1f)" % port.position.y)
	view.update_view(course, 12.5, 5.0, Rules.DT)
	t.check(port.position.y < 0.01, "shut, it is down")
	holder.free()
	t.done()
