extends RefCounted
## The temple bell (GolfFuTempleBells), on test_temple_bells: a knock into it
## rings it and shakes resting balls loose; walking into it does not; its
## cooldown; the same shake on every peer; bots; rollback.

var t: RuleTests

const HOLE := "test_temple_bells"


func _bell() -> Vector2:
	return (GolfFuTempleBells.bells(GolfFu.course(HOLE))[0] as Dictionary)["at"]


func _booms(s: RoundSim) -> int:
	return s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == "golf_fu_temple_bells_boom").size()


## Fighter 1 knocked from 2.5 m out (beyond the bell, away from the path's
## start) toward the bell at `speed` m/s; ball 2 resting `near` m from it on
## the other side, ball 1 resting `far` m away. Runs `seconds`.
func _knock(speed: float, seconds := 0.6, walking := false) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger", "duck"])
	var course := s.hazard as GolfFu
	var c := _bell()
	var f: Fighter = s.fighters[1]
	var from := c + Vector2(0, -(Rules.GOLF_FU_BELL_SOLID + 1.6))
	GolfFuTestKit.put(f, from)
	GolfFuTestKit.put(s.fighters[2], c + Vector2(-20, -3))
	var near := c + Vector2(4, -2.5)
	var far := c + Vector2(-14, -2.0)
	(course.ball_for(2) as GongBall).pos = Vector3(near.x, 0, near.y)
	(course.ball_for(1) as GongBall).pos = Vector3(far.x, 0, far.y)
	for id: int in [1, 2]:
		(course.ball_for(id) as GongBall).vel = Vector3.ZERO
	var booms := 0
	var input := InputFrame.new()
	if walking:
		input.move = Vector2.DOWN
		input.sprint = true
	else:
		f.launch(Vector3(0, 1.0, speed))
	for i in ceili(seconds / Rules.DT):
		s.step({1: input} if walking else {})
		booms += _booms(s)
	return [s, booms]


func test_a_knock_into_the_bell_rings_it_and_shakes_resting_balls() -> void:
	var got := _knock(11.0)
	var s: RoundSim = got[0]
	var course := s.hazard as GolfFu
	t.check(int(got[1]) == 1, "it rings once (%d)" % got[1])
	var near := course.ball_for(2) as GongBall
	var far := course.ball_for(1) as GongBall
	var moved := Vector2(near.pos.x, near.pos.z).distance_to(_bell() + Vector2(4, -2.5))
	t.check(moved > 0.5, "a resting ball within GOLF_FU_BELL_RADIUS is shaken loose (%.1f m)" % moved)
	t.check(Vector2(far.pos.x, far.pos.z).distance_to(_bell() + Vector2(-14, -2.0)) < 0.01, "one further away is not")
	t.done()


## The fighter knocked into the bell is Stunned GOLF_FU_BELL_STUN s (its
## buttons dead), and nobody else is; then it acts again.
func test_the_fighter_knocked_into_it_is_stunned() -> void:
	var got := _knock(11.0, 0.3)
	var s: RoundSim = got[0]
	var f: Fighter = s.fighters[1]
	var other: Fighter = s.fighters[2]
	t.check(int(got[1]) == 1 and f.is_stunned(), "rung, the fighter is Stunned (%.2f s left)" % f.stun_left)
	t.check(f.stun_left > Rules.GOLF_FU_BELL_STUN - 0.35 and f.stun_left <= Rules.GOLF_FU_BELL_STUN,
		"for GOLF_FU_BELL_STUN s (%.2f left)" % f.stun_left)
	t.check(not other.is_stunned(), "nobody else is")
	while s.fight_time < 0.3 + Rules.GOLF_FU_BELL_STUN + 0.1:
		s.step({})
	t.check(not f.is_stunned(), "after GOLF_FU_BELL_STUN s it is free again")
	t.check(int(_knock(4.0)[1]) == 0 and not ((_knock(4.0)[0] as RoundSim).fighters[1] as Fighter).is_stunned(),
		"a soft knock that does not ring it does not Stun")
	t.done()


func test_a_soft_knock_or_a_walk_does_not_ring_it() -> void:
	t.check(int(_knock(4.0)[1]) == 0, "a knock under GOLF_FU_BELL_KNOCK does not")
	t.check(int(_knock(0.0, 1.0, true)[1]) == 0, "sprinting into it does not")
	t.done()


func test_it_rests_after_a_boom() -> void:
	var got := _knock(11.0)
	var s: RoundSim = got[0]
	var f: Fighter = s.fighters[1]
	var c := _bell()
	var again := 0
	for wait: float in [1.0, Rules.GOLF_FU_BELL_COOLDOWN + 0.2]:
		while s.fight_time < 1.0 + wait:
			s.step({})
		f.state = Fighter.State.NORMAL
		GolfFuTestKit.put(f, c + Vector2(0, -(Rules.GOLF_FU_BELL_SOLID + 1.6)))
		f.launch(Vector3(0, 1.0, 11.0))
		var n := 0
		for i in ceili(0.6 / Rules.DT):
			s.step({})
			n += _booms(s)
		t.check(n == (0 if wait < Rules.GOLF_FU_BELL_COOLDOWN else 1),
			"%.1f s later it %s (%d)" % [wait, "rests" if wait < Rules.GOLF_FU_BELL_COOLDOWN else "rings again", n])
		again += n
	t.done()


func test_the_shake_is_the_same_on_every_peer() -> void:
	var a: RoundSim = _knock(11.0)[0]
	var b: RoundSim = _knock(11.0)[0]
	var va := ((a.hazard as GolfFu).ball_for(2) as GongBall).pos
	var vb := ((b.hazard as GolfFu).ball_for(2) as GongBall).pos
	t.check(va.is_equal_approx(vb), "the same Round shakes the same way")
	t.done()


func test_a_lone_bot_holes_out() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": animal}], HOLE)
		s.phase = RoundSim.Phase.FIGHT
		var brain := BotBrain.new(1)
		for i in ceili(150.0 / Rules.DT):
			s.step({1: InputFrame.unpack(brain.think_in_sim(s, 1).pack())})
			if s.phase != RoundSim.Phase.FIGHT:
				break
		var took := s.fight_time if (s.hazard as GolfFu).holed else INF
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()


func test_rollback_with_a_bell_boom() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick != 300:
			return
		var course := m.sim.hazard as GolfFu
		var c: Vector2 = (GolfFuTempleBells.bells(course.layout())[0] as Dictionary)["at"]
		var ids: Array = m.sim.fighters.keys()
		ids.sort()
		var f: Fighter = m.sim.fighters[ids[0]]
		if f.is_in():
			GolfFuTestKit.put(f, c + Vector2(0, -(Rules.GOLF_FU_BELL_SOLID + 1.6)))
			f.state = Fighter.State.NORMAL
			f.launch(Vector3(0, 1.0, 11.0))
		var ball := course.ball_for(ids[1])
		if not course.is_lost(ids[1]):
			ball.pos = Vector3(c.x + 4.0, 0, c.y - 2.5)
			ball.vel = Vector3.ZERO
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_temple_bells_boom", 0)) >= 1, "the bell rang (%d)" % int(ev.get("golf_fu_temple_bells_boom", 0)))
	t.check(int(ev.get("golf_fu_temple_bells_jolt", 0)) >= 1, "and shook a ball (%d)" % int(ev.get("golf_fu_temple_bells_jolt", 0)))
	t.done()


func test_the_view_hangs_the_bell_where_the_simulation_has_it() -> void:
	var view := ArenaView.make(HOLE)
	var holder := Node3D.new()
	t.root.add_child(holder)
	holder.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	view.update_view(Hazard.make(HOLE), 1.0, 5.0, Rules.DT)
	var bell: Node3D = view.get_node("Gimmick_temple_bells").call("bell", 0)
	t.check(Vector2(bell.position.x, bell.position.z).distance_to(_bell()) < 0.01, "the bell hangs on its spot")
	var b: Dictionary = GolfFuTempleBells.bells(GolfFu.course(HOLE))[0]
	var x := bell.transform.basis.x
	t.check(Vector2(x.x, x.z).normalized().distance_to(b["along"]) < 0.01, "its frame's posts along the path, as the solids")
	holder.free()
	t.done()
