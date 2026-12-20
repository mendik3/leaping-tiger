extends RefCounted
## Bamboo spikes (GolfFuBambooSpikes) on test_bamboo_spikes: the rhythm and
## its tell, a strike knocking a carrier back and its ball loose (a Dodge
## too, not a leap over), once a rise; a carrier who just walks up gets
## caught, one who waits below each row does not; bots; rollback.

var t: RuleTests

const HOLE := "test_bamboo_spikes"


func _rows() -> Array:
	return GolfFuBambooSpikes.rows(GolfFu.course(HOLE))


func _count(s: RoundSim, kind: String) -> int:
	return s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == kind).size()


## The fight time at which row r has just risen (from `after` on).
func _rise_after(r: Dictionary, after: float) -> float:
	var at := after
	while GolfFuBambooSpikes.stage(r, at) != GolfFuBambooSpikes.UP:
		at += Rules.DT
	return at


func test_the_rhythm_down_tell_up() -> void:
	var r: Dictionary = _rows()[0]
	var counts := {GolfFuBambooSpikes.DOWN: 0, GolfFuBambooSpikes.TELL: 0, GolfFuBambooSpikes.UP: 0}
	var steps := roundi(Rules.GOLF_FU_SPIKE_CYCLE / Rules.DT)
	for k in steps:
		counts[GolfFuBambooSpikes.stage(r, k * Rules.DT)] += 1
	t.check(absf(counts[GolfFuBambooSpikes.UP] * Rules.DT - Rules.GOLF_FU_SPIKE_UP) < 0.05
		and absf(counts[GolfFuBambooSpikes.TELL] * Rules.DT - Rules.GOLF_FU_SPIKE_TELL) < 0.05,
		"each cycle: GOLF_FU_SPIKE_TELL s of tell, then GOLF_FU_SPIKE_UP s up (%s)" % [counts])
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(GolfFu.course(HOLE), 4.0, 0.0))
	var tells := 0
	var ups := 0
	while s.fight_time < Rules.GOLF_FU_SPIKE_CYCLE * 3.0 - 0.001:
		s.step({})
		tells += _count(s, "golf_fu_bamboo_spikes_tell")
		ups += _count(s, "golf_fu_bamboo_spikes_up")
	t.check(tells == ups and tells >= 8 and tells <= 9, "a tell and a rise per row per cycle (%d, %d)" % [tells, ups])
	t.check(GolfFuBambooSpikes.stage(_rows()[0], 1.0) != GolfFuBambooSpikes.stage(_rows()[2], 1.0)
		or GolfFuBambooSpikes.stage(_rows()[0], 2.0) != GolfFuBambooSpikes.stage(_rows()[2], 2.0), "the rows are out of step")
	t.done()


## A fighter carrying its ball, standing on row 0 as it rises (in `state`,
## `y` m up): [strikes, the fighter, still carrying, the ball's velocity].
func _on_row(state: int, y: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var r: Dictionary = _rows()[0]
	var below := GolfFu.path_point(spec, float(r["s"]) - 3.0, 0.0)
	var ball := course.ball_for(1)
	ball.pos = Vector3(below.x, 0, below.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(f, below)
	s.step({})  # picks it up
	var carry := _carry(course)
	t.check(carry.carrying(1), "it picks its ball up in the carry zone")
	var rise := _rise_after(r, s.fight_time + 0.3)
	var lead := 3.5 if state == Fighter.State.DODGE else 1.5
	while s.fight_time < rise - Rules.DT * lead:
		s.step({})
	GolfFuTestKit.put(f, r["mid"])
	f.pos.y = y
	if state == Fighter.State.DODGE:
		var dodge := InputFrame.new()
		dodge.move = (_rows()[0] as Dictionary)["side"]  # across the row: it stays on it
		dodge.dodge = true
		s.step({1: dodge})
		t.check(f.state == Fighter.State.DODGE and GolfFuBambooSpikes.stage(r, s.fight_time) != GolfFuBambooSpikes.UP,
			"it is in a Dodge's roll on the row as it rises")
	var strikes := 0
	for k in ceili(0.4 / Rules.DT):
		s.step({})
		strikes += _count(s, "golf_fu_bamboo_spikes_strike")
	return [strikes, f, carry.carrying(1), Vector2(ball.vel.x, ball.vel.z), s]


func _carry(course: GolfFu) -> GolfFuCarry:
	for g: GolfFuGimmick in course.gimmicks:
		if g is GolfFuCarry:
			return g
	return null


func test_a_rising_row_knocks_a_carrier_back_down_and_its_ball_loose() -> void:
	var got := _on_row(Fighter.State.NORMAL, 0.0)
	var f: Fighter = got[1]
	t.check(int(got[0]) == 1, "it is struck once (%d)" % got[0])
	t.check(not bool(got[2]), "its ball is knocked loose")
	var head: Vector2 = (_rows()[0] as Dictionary)["head"]
	t.check(Vector2(f.vel.x, f.vel.z).dot(head) < -1.0 or f.pos.x < float((_rows()[0] as Dictionary)["mid"].x) - 1.0,
		"it is knocked back down the path (x %.1f)" % f.pos.x)
	t.check(f.is_in(), "not a Ring-out")
	t.done()


func test_a_dodge_is_caught_but_a_fighter_in_the_air_is_not() -> void:
	t.check(int(_on_row(Fighter.State.DODGE, 0.0)[0]) == 1, "spikes from the floor catch a Dodge's roll")
	t.check(int(_on_row(Fighter.State.NORMAL, 1.5)[0]) == 0, "a fighter above GOLF_FU_SPIKE_TOP passes over")
	t.done()


func test_once_a_rise() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["elephant"])
	var f: Fighter = s.fighters[1]
	var r: Dictionary = _rows()[0]
	var rise := _rise_after(r, 0.5)
	while s.fight_time < rise - Rules.DT * 1.5:
		s.step({})
	var strikes := 0
	for k in ceili(Rules.GOLF_FU_SPIKE_UP / Rules.DT):
		GolfFuTestKit.put(f, r["mid"])
		f.state = Fighter.State.NORMAL
		s.step({})
		strikes += _count(s, "golf_fu_bamboo_spikes_strike")
	t.check(strikes == 1, "a fighter held on a raised row is struck once a rise (%d)" % strikes)
	t.done()


## A tiger carrying its ball up from s 24 to s 46, starting `delay` s in:
## walking straight on, or with the bots' care (GolfFuBambooSpikes.bot_goal:
## wait below a row until it will stay down long enough). [strikes, s it
## reached, still carrying].
func _climb(delay: float, careful: bool) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var start := GolfFu.path_point(spec, 24.0, 0.0)
	var ball := course.ball_for(1)
	ball.pos = Vector3(start.x, 0, start.y)
	ball.vel = Vector3.ZERO
	GolfFuTestKit.put(f, start)
	var spikes: GolfFuBambooSpikes = null
	for g: GolfFuGimmick in course.gimmicks:
		if g is GolfFuBambooSpikes:
			spikes = g
	var goal := GolfFu.path_point(spec, 47.0, 0.0)
	var strikes := 0
	while s.fight_time < delay + 14.0:
		var at := Vector2(f.pos.x, f.pos.z)
		var frame := InputFrame.new()
		if s.fight_time >= delay and course.progress_at(at) < 46.0:
			var to := spikes.bot_goal(course, 1, at, goal) if careful else goal
			frame.move = at.direction_to(to) if at.distance_to(to) > 0.05 else Vector2.ZERO
		s.step({1: frame})
		strikes += _count(s, "golf_fu_bamboo_spikes_strike")
	return [strikes, course.progress_at(Vector2(f.pos.x, f.pos.z)), _carry(course).carrying(1)]


func test_a_carrier_must_wait_for_each_row() -> void:
	var caught := 0
	var tries := 0
	var careful_ok := true
	for k in 12:
		var delay := 0.3 + k * Rules.GOLF_FU_SPIKE_CYCLE / 12.0
		tries += 1
		if int(_climb(delay, false)[0]) > 0:
			caught += 1
		var c := _climb(delay, true)
		careful_ok = careful_ok and int(c[0]) == 0 and float(c[1]) > 45.0 and bool(c[2])
	t.check(caught >= tries * 3 / 4, "walking straight up, a carrier is caught %d times in %d" % [caught, tries])
	t.check(careful_ok, "waiting below each row for it to drop, it always gets up untouched with its ball")
	t.done()


func test_lone_bots_hole_out() -> void:
	for animal: String in ["tiger", "elephant", "mouse"]:
		var s := RoundSim.new()
		s.setup([{"id": 1, "animal": animal}], HOLE)
		s.phase = RoundSim.Phase.FIGHT
		var brain := BotBrain.new(1)
		for i in ceili(150.0 / Rules.DT):
			s.step({1: InputFrame.unpack(brain.think_in_sim(s, 1).pack())})
			if s.phase != RoundSim.Phase.FIGHT:
				break
		var took := s.fight_time if (s.hazard as GolfFu).holed else INF
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out (%.0f s)" % [animal, took])
	t.done()


func test_rollback_with_a_strike() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		if tick % 60 != 0 or tick > 420:  # (before the kit's save at tick 450: the replay has no pokes)
			return
		var course := m.sim.hazard as GolfFu
		var ids: Array = m.sim.fighters.keys()
		ids.sort()
		var f: Fighter = m.sim.fighters[ids[0]]
		var r: Dictionary = GolfFuBambooSpikes.rows(course.layout())[1]
		if f.is_in() and f.state == Fighter.State.NORMAL:
			GolfFuTestKit.put(f, r["mid"])
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_bamboo_spikes_strike", 0)) >= 1, "the rollback run saw a strike (%d)" % int(ev.get("golf_fu_bamboo_spikes_strike", 0)))
	t.done()
