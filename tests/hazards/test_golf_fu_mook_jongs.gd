extends RefCounted
## Wooden dummies (GolfFuMookJongs): the gauntlet's rhythm, arms batting balls
## and striking fighters, Parry and Dodge, bots, rollback and the view, on
## test_mook_jongs and new_bamboo_bend.

var t: RuleTests

const HOLE := "test_mook_jongs"
const LONE := 0  ## dummy A, mid-fairway
const GAUNTLET := [1, 2, 3]
const CUP_DUMMY := 4
## A ball through the gauntlet runs beside the posts, this far off the middle.
const LANE := 1.6


func _family(s: RoundSim) -> GolfFuMookJongs:
	return (s.hazard as GolfFu).family("mook_jongs") as GolfFuMookJongs


func _dummy(i: int) -> Dictionary:
	return GolfFuMookJongs.dummies(GolfFu.course(HOLE))[i]


## Runs the family's round_step alone at fight time `at` (the rest of the
## Round stands still).
func _step_at(s: RoundSim, at: float) -> void:
	s.fight_time = at
	(s.hazard as GolfFu).clock = at
	_family(s).round_step(s.hazard as GolfFu, s)


func test_the_hole_resolves_a_lone_dummy_a_gauntlet_and_one_by_the_cup() -> void:
	var list := GolfFuMookJongs.dummies(GolfFu.course(HOLE))
	t.check(list.size() == 5, "five dummies (%d)" % list.size())
	t.check(int(_dummy(LONE)["group"]) == -1 and int(_dummy(CUP_DUMMY)["group"]) == -1, "A and the cup's are lone")
	var ks: Array = []
	for i: int in GAUNTLET:
		ks.append(int(_dummy(i)["k"]))
	t.check(ks == [0, 1, 2], "the gauntlet's dummies are 0, 1, 2 along the path (%s)" % str(ks))
	var spec := GolfFu.course(HOLE)
	var wall_room := GolfFu.width_at(spec, 50.0) - float(_dummy(2)["sweep"])
	t.check(absf(wall_room - 0.7) < 0.01, "gauntlet tips stop 0.7 m from the bamboo walls (%.2f)" % wall_room)
	t.check(Rules.golf_fu_hole("new_bamboo_bend").has("mook_jongs") \
		and not (Rules.golf_fu_hole("new_bamboo_bend")["along"] as Dictionary).has("sliders"),
		"new_bamboo_bend has real dummies, not Slider stand-ins")
	t.done()


func test_the_gauntlet_opens_in_a_wave_from_the_dong() -> void:
	var dong := Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0
	var d0 := _dummy(1)
	var d1 := _dummy(2)
	var d2 := _dummy(3)
	t.check(not GolfFuMookJongs.is_open(d0, dong - 0.05) and GolfFuMookJongs.is_open(d0, dong + 0.05),
		"dummy 1 lifts its arms on the DONG")
	t.check(GolfFuMookJongs.is_open(d0, dong + Rules.GOLF_FU_GAUNTLET_OPEN - 0.05)
		and not GolfFuMookJongs.is_open(d0, dong + Rules.GOLF_FU_GAUNTLET_OPEN + 0.05), "for GOLF_FU_GAUNTLET_OPEN s")
	var lag := Rules.GOLF_FU_GAUNTLET_LAG
	t.check(not GolfFuMookJongs.is_open(d1, dong + lag - 0.05) and GolfFuMookJongs.is_open(d1, dong + lag + 0.05),
		"dummy 2 opens GOLF_FU_GAUNTLET_LAG s later")
	var cycle := Rules.GOLF_FU_GAUNTLET_CYCLE
	t.check(GolfFuMookJongs.is_open(d2, dong + 2.0 * lag + 0.05 + cycle * 3.0),
		"dummy 3 2 lags after, every cycle (a pure function of the clock)")
	t.check(not GolfFuMookJongs.is_open(_dummy(LONE), dong + 0.05), "a lone dummy never lifts its arms")
	var course := Hazard.make(HOLE) as GolfFu
	course.gimmicks = GolfFuGimmicks.families(Rules.golf_fu_hole(HOLE))
	var arms := 0
	for solid: Array in course.solids(dong + 0.05):
		if String(solid[GolfFuSolids.OWNER]) == "mook_jongs" and int(solid[GolfFuSolids.TAG]) == 1 \
				and float(solid[GolfFuSolids.TOP]) < 1.0:
			arms += 1
	t.check(arms == 0, "an open dummy's arms are not solid (%d)" % arms)
	var tip := 0.0
	for solid: Array in course.solids(dong - 0.5):
		if String(solid[GolfFuSolids.OWNER]) == "mook_jongs" and int(solid[GolfFuSolids.TAG]) == 1:
			tip = maxf(tip, (solid[GolfFuSolids.A] as Vector2).distance_to(d0["at"]) + float(solid[GolfFuSolids.RADIUS]))
			t.check(float(solid[GolfFuSolids.TOP]) < Rules.GOLF_FU_BLOCK_HEIGHT or float(solid[GolfFuSolids.RADIUS]) == Rules.GOLF_FU_MOOK_POST,
				"arms stand lower than a Swing is blocked by")
	t.check(absf(tip - float(d0["sweep"])) < 0.01, "a shut dummy's arms reach its sweep (%.2f m)" % tip)
	t.done()


func test_an_arm_bats_a_resting_ball_away() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(GolfFu.course(HOLE), 4.0, 0.0))
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var at: Vector2 = _dummy(LONE)["at"]
	var spot := at + Vector2(0, 1.6)
	ball.pos = Vector3(spot.x, 0, spot.y)
	ball.vel = Vector3.ZERO
	var bats := 0
	var fastest := 0.0
	for i in ceili(Rules.GOLF_FU_MOOK_TURN / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_mook_jongs_bat":
				bats += 1
		fastest = maxf(fastest, Vector2(ball.vel.x, ball.vel.z).length())
	var now := Vector2(ball.pos.x, ball.pos.z)
	t.check(bats >= 1 and fastest > 3.0, "an arm comes round and bats it (%d bats, %.1f m/s)" % [bats, fastest])
	t.check(now.distance_to(at) > float(_dummy(LONE)["sweep"]) + Rules.GONG_BALL_RADIUS - 0.05,
		"it ends outside the sweep (%.1f m out)" % now.distance_to(at))
	t.check(fastest <= Rules.GOLF_FU_BALL_CAP + 0.01, "never past the ball speed cap")
	t.done()


## A fighter put right on a lone dummy's arm 0 at time `at`: [sim, fighter].
func _on_arm(at: float, state := Fighter.State.NORMAL, balance := -1.0) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var f: Fighter = s.fighters[1]
	var fam := _family(s)
	var spec := GolfFu.course(HOLE)
	var c: Vector2 = _dummy(LONE)["at"]
	GolfFuTestKit.put(f, c + GolfFuMookJongs.arm_dir(fam.angle(spec, LONE, at), 0) * 1.5)
	f.state = state
	f.state_time = 0.0
	if balance >= 0.0:
		f.balance = balance
	return [s, f]


func test_an_arm_strikes_a_fighter_once_then_rests() -> void:
	var got := _on_arm(1.0)
	var s: RoundSim = got[0]
	var f: Fighter = got[1]
	var before := f.balance
	_step_at(s, 1.0)
	t.check(f.state == Fighter.State.KNOCKBACK, "struck: knocked back")
	t.check(absf(before - f.balance - Rules.GOLF_FU_MOOK_DRAIN) < 0.01, "drains GOLF_FU_MOOK_DRAIN (%.1f)" % (before - f.balance))
	var flat := Vector2(f.vel.x, f.vel.z).length()
	t.check(absf(flat - Rules.GOLF_FU_MOOK_KNOCK) < 0.01, "a fixed knock, no Golf-Fu multiplier (%.2f m/s)" % flat)
	var struck := s.events.filter(func(ev: Dictionary) -> bool: return String(ev["t"]) == "golf_fu_mook_jongs_strike")
	t.check(struck.size() == 1, "one strike event")
	var after := f.balance
	f.state = Fighter.State.NORMAL
	_step_at(s, 1.0 + Rules.GOLF_FU_STRIKE_REHIT * 0.5)
	t.check(f.balance == after, "not struck again at once")
	t.done()


## A fighter the arm cannot launch (a rooted Lotus Dance) staying in its way
## is drained once a pass, not every tick it stays there.
func test_an_arm_strikes_once_a_pass_even_when_it_cannot_launch() -> void:
	var s := GolfFuTestKit.round_on(HOLE, ["crane"])
	var f: Fighter = s.fighters[1]
	var fam := _family(s)
	var spec := GolfFu.course(HOLE)
	var c: Vector2 = _dummy(LONE)["at"]
	f.state = Fighter.State.SIGNATURE
	f.state_time = 0.3
	t.check(f.is_rooted(), "the Crane's Lotus Dance roots it")
	var at := 1.0
	var start := f.balance
	var first := -1.0
	while at < 1.0 + Rules.GOLF_FU_STRIKE_REHIT - 0.1:
		GolfFuTestKit.put(f, c + GolfFuMookJongs.arm_dir(fam.angle(spec, LONE, at), 0) * 1.5)
		f.state = Fighter.State.SIGNATURE
		f.state_time = 0.3
		_step_at(s, at)
		if first < 0.0:
			first = start - f.balance
		at += Rules.DT
	t.check(first > 0.0, "the first touch drains it (%.1f)" % first)
	t.check(absf(start - f.balance - first) < 0.01, "and nothing more while it stays in the arm (%.1f in all)" % (start - f.balance))
	t.done()


## An arm's back, moving away from a fighter, is a plain solid; its front strikes.
func test_only_an_arms_front_strikes() -> void:
	var spec := GolfFu.course(HOLE)
	var c: Vector2 = _dummy(LONE)["at"]
	for ahead: float in [-1.0, 1.0]:
		var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
		var f: Fighter = s.fighters[1]
		var fam := _family(s)
		var dir := GolfFuMookJongs.arm_dir(fam.angle(spec, LONE, 1.0), 0)
		var moving := Vector2(-dir.y, dir.x) * fam.way(spec, LONE)
		GolfFuTestKit.put(f, c + dir * 1.5 + moving * ahead * 0.75)
		_step_at(s, 1.0)
		var struck := s.events.any(func(ev: Dictionary) -> bool: return String(ev["t"]) == "golf_fu_mook_jongs_strike")
		t.check(struck == (ahead > 0.0), "a fighter %s the arm is %s" % ["in front of" if ahead > 0.0 else "behind", "struck" if ahead > 0.0 else "not struck"])
	t.done()


## The gauntlet's neighbours mesh like gears: while both are down, no arm of
## one ever crosses an arm of the other.
func test_the_gauntlets_arms_never_cross() -> void:
	var spec := GolfFu.course(HOLE)
	var fam := GolfFuMookJongs.new()
	var list := GolfFuMookJongs.dummies(spec)
	var closest := INF
	var at := 0.0
	while at < Rules.GOLF_FU_GAUNTLET_CYCLE:
		for pair: Array in [[GAUNTLET[0], GAUNTLET[1]], [GAUNTLET[1], GAUNTLET[2]]]:
			var a: Dictionary = list[pair[0]]
			var b: Dictionary = list[pair[1]]
			if GolfFuMookJongs.is_open(a, at) or GolfFuMookJongs.is_open(b, at):
				continue
			for i in GolfFuMookJongs.ARMS:
				var da := GolfFuMookJongs.arm_dir(fam.angle(spec, pair[0], at), i)
				for k in GolfFuMookJongs.ARMS:
					var db := GolfFuMookJongs.arm_dir(fam.angle(spec, pair[1], at), k)
					var pts := Geometry2D.get_closest_points_between_segments(a["at"], (a["at"] as Vector2) + da * GolfFuMookJongs.arm_reach(a),
						b["at"], (b["at"] as Vector2) + db * GolfFuMookJongs.arm_reach(b))
					closest = minf(closest, (pts[0] as Vector2).distance_to(pts[1]))
		at += Rules.DT
	t.check(closest > 2.0 * Rules.GOLF_FU_MOOK_ARM_R, "neighbouring arms stay apart (closest %.2f m)" % closest)
	t.done()


## On the Bamboo Bend test copy, whose lane is lacquered from just past the
## pace mark through the gauntlet (GolfFuLacquer): a ball rolled from the
## mark beside the posts (on the floor, at a real Swing's launch speed) as
## hard as any animal's full Swing gets through let go within 0.15 s of the
## cue (GOLF_FU_GAUNTLET_RELEASE: just after the DONG); a three-quarter one
## 0.3 s before the cue, within 0.15 s. 0.55 s off the cue a full Swing is
## batted.
func test_a_ball_let_go_on_the_cue_gets_through() -> void:
	var hole := "new_bamboo_bend"
	var list := GolfFuMookJongs.dummies(GolfFu.course(hole))
	t.check(int(list[1]["group"]) == 0 and int(list[3]["k"]) == 2, "Bamboo Bend's gauntlet is its dummies 1-3")
	var last := float(list[3]["s"])
	var cue := Rules.GOLF_FU_GAUNTLET_CYCLE * 3.0 - 1.0 - Rules.GOLF_FU_GAUNTLET_RELEASE
	var missed: Array = []
	var careless: Array = []
	for charge: float in [1.0, 0.75]:
		var at := cue - (0.0 if charge == 1.0 else 0.3)
		for speed: float in _swing_speeds(charge):
			for off: float in [-0.15, 0.0, 0.15]:
				var run := _from_mark(hole, at + off, speed)
				if int(run[0]) > 0 or float(run[1]) < last + 2.3:
					missed.append("%.2f m/s %+.2f s" % [speed, at + off - cue])
			if charge == 1.0:
				for off: float in [-0.55, 0.55]:
					var run := _from_mark(hole, cue + off, speed)
					if int(run[0]) == 0 and float(run[1]) >= last + 2.3:
						careless.append("%.2f m/s %+.2f s" % [speed, off])
	t.check(missed.is_empty(), "every full Swing on the cue +-0.15 s, every three-quarter one 0.3 s before it +-0.15 s, gets through (missed: %s)" % str(missed))
	t.check(careless.is_empty(), "a full Swing 0.55 s off the cue is stopped (not: %s)" % str(careless))
	t.done()


## Every animal's Swing speed at this charge.
static func _swing_speeds(charge: float) -> Array[float]:
	var speeds: Array[float] = []
	for animal: String in Rules.ANIMALS.keys():
		var v := snappedf(GolfFuStrike.shot_speed(animal, charge), 0.01)
		if not speeds.has(v):
			speeds.append(v)
	speeds.sort()
	return speeds


## A ball rolled on `hole` from its gauntlet's pace mark, beside the posts, at
## time `launch`: [bats, how far along it ends].
func _from_mark(hole: String, launch: float, speed: float) -> Array:
	var s := GolfFuTestKit.round_on(hole, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var first := float(GolfFuMookJongs.dummies(spec)[1]["s"])
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 4.0, 0.0))
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(spec, first - Rules.GOLF_FU_GAUNTLET_MARK, LANE)
	var along := GolfFu.path_point(spec, first, LANE) - from
	while s.fight_time < launch - 0.0001:
		s.step({})
	ball.pos = Vector3(from.x, 0.0, from.y)
	ball.vel = Vector3(along.normalized().x * speed, 0, along.normalized().y * speed)
	var bats := 0
	for i in ceili(5.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_mook_jongs_bat":
				bats += 1
	return [bats, course.progress_at(Vector2(ball.pos.x, ball.pos.z))]


func test_a_dodge_passes_through_and_zero_balance_smashes() -> void:
	var got := _on_arm(1.0, Fighter.State.DODGE)
	_step_at(got[0], 1.0)
	t.check((got[1] as Fighter).state == Fighter.State.DODGE, "a Dodge passes through the arm")
	got = _on_arm(1.0, Fighter.State.NORMAL, 0.0)
	_step_at(got[0], 1.0)
	var f: Fighter = got[1]
	t.check(f.smash_out and f.state == Fighter.State.KNOCKBACK, "at zero Balance the arm Smashes")
	# A Smash always rings out, a Hazard's strike too.
	var s: RoundSim = got[0]
	var out := false
	for i in ceili(3.0 / Rules.DT):
		s.step({})
		if s.ringout_times.has(f.id):
			out = true
			break
	t.check(out, "the arm's Smash rings the fighter out within 3 s")
	t.done()


func test_a_parry_turns_a_lone_dummy_round_but_not_a_grouped_one() -> void:
	var got := _on_arm(1.0, Fighter.State.PARRY)
	var s: RoundSim = got[0]
	var fam := _family(s)
	var spec := GolfFu.course(HOLE)
	var before := fam.way(spec, LONE)
	var a := fam.angle(spec, LONE, 1.0)
	_step_at(s, 1.0)
	t.check(fam.way(spec, LONE) == -before, "the dummy turns the other way")
	t.check(absf(fam.angle(spec, LONE, 1.0) - a) < 0.0001, "from where it was: no jump")
	t.check(absf(fam.angle(spec, LONE, 1.5) - (a - before * GolfFuMookJongs.rate() * 0.5)) < 0.0001, "and on back")
	t.check((got[1] as Fighter).balance == Rules.BALANCE_MAX, "the Parrying fighter loses nothing")
	# The gauntlet: put a Parrying fighter on dummy 2's arm while it is shut.
	var g := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var gf: Fighter = g.fighters[1]
	var gfam := _family(g)
	var c: Vector2 = _dummy(2)["at"]
	GolfFuTestKit.put(gf, c + GolfFuMookJongs.arm_dir(gfam.angle(spec, 2, 1.0), 0) * 1.5)
	gf.state = Fighter.State.PARRY
	gf.state_time = 0.0
	var group_a := gfam.angle(spec, 2, 2.0)
	_step_at(g, 1.0)
	t.check(absf(gfam.angle(spec, 2, 2.0) - group_a) < 0.0001, "a Parry never shifts the group")
	t.check(gf.balance == Rules.BALANCE_MAX and gf.state != Fighter.State.KNOCKBACK, "but protects the fighter")
	t.done()


## A ball rolled down the gauntlet beside its posts from 3 m before dummy 1's sweep:
## how many times an arm bats it, and whether it ends past dummy 3.
func _through(launch: float, speed: float) -> Array:
	var s := GolfFuTestKit.round_on(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	GolfFuTestKit.put(s.fighters[1], GolfFu.path_point(spec, 4.0, 0.0))
	var ball := course.ball_for(1)
	var from := GolfFu.path_point(spec, 46.0 - 2.3 - 3.0, LANE)
	while s.fight_time < launch - 0.0001:
		s.step({})
	ball.pos = Vector3(from.x, 0, from.y)
	ball.vel = Vector3(speed, 0, 0)
	var bats := 0
	for i in ceili(5.0 / Rules.DT):
		s.step({})
		for ev: Dictionary in s.events:
			if String(ev["t"]) == "golf_fu_mook_jongs_bat":
				bats += 1
	return [bats, course.progress_at(Vector2(ball.pos.x, ball.pos.z))]


func test_the_bots_shot_check_matches_the_real_gauntlet() -> void:
	var spec := GolfFu.course(HOLE)
	var from := GolfFu.path_point(spec, 46.0 - 2.3 - 3.0, LANE)
	var fam := GolfFuMookJongs.new()
	fam.key = "mook_jongs"
	var course := Hazard.make(HOLE) as GolfFu
	course.gimmicks = [fam]
	var good := -1.0
	var bad := -1.0
	var speed := 11.0
	var at := 8.0
	var run_from := -1.0
	var bad_from := -1.0
	var longest := 0.0
	var longest_bad := 0.0
	while at < 12.0:
		course.clock = at
		if fam.clear_shot(course, from, Vector2.RIGHT, speed):
			bad_from = -1.0
			run_from = at if run_from < 0.0 else run_from
			if at - run_from > longest:
				longest = at - run_from
				good = (run_from + at) * 0.5  # the middle of the longest clear stretch
		else:
			run_from = -1.0
			bad_from = at if bad_from < 0.0 else bad_from
			if at - bad_from > longest_bad:
				longest_bad = at - bad_from
				bad = (bad_from + at) * 0.5  # and of the longest blocked one
		at += Rules.DT
	t.check(good > 0.0 and bad > 0.0, "some launch times clear the gauntlet at %.0f m/s, some do not" % speed)
	if good > 0.0:
		var run := _through(good, speed)
		t.check(int(run[0]) == 0 and float(run[1]) > 54.0 + 2.3, "launched in the gap it goes through untouched (%d bats, s %.1f)" % [run[0], run[1]])
	if bad > 0.0:
		var run := _through(bad, speed)
		t.check(int(run[0]) > 0, "launched off the beat an arm bats it (%d bats, s %.1f)" % [run[0], run[1]])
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


func test_bots_hole_out_past_the_dummies() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var took := _solo(HOLE, animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on %s (%.0f s)" % [animal, HOLE, took])
	t.done()


## Every animal's lone bot holes out on the real hole, Bamboo Bend, past
## dummy A, through the gauntlet and under dummy B.
func test_every_bot_holes_out_on_bamboo_bend() -> void:
	for animal: String in Rules.ANIMALS.keys():
		var took := _solo("new_bamboo_bend", animal, GolfFuSolo.BUDGET)
		t.check(took < GolfFuSolo.BUDGET, "a lone %s bot holes out on new_bamboo_bend (%.0f s)" % [animal, took])
	t.done()


func test_rollback_with_strikes_and_a_reversal() -> void:
	var poke := func(m: MatchSim, tick: int) -> void:
		var course := m.sim.hazard as GolfFu
		var fam := course.family("mook_jongs") as GolfFuMookJongs
		var spec := course.layout()
		var c: Vector2 = (GolfFuMookJongs.dummies(spec)[0] as Dictionary)["at"]
		if tick == 200 or tick == 400:
			var f: Fighter = m.sim.fighters[m.sim.fighters.keys()[0]]
			if f.is_in():
				GolfFuTestKit.put(f, c + GolfFuMookJongs.arm_dir(fam.angle(spec, 0, m.sim.fight_time + Rules.DT), 0) * 1.5)
				if tick == 400:
					f.state = Fighter.State.PARRY
					f.state_time = 0.0
	var got := GolfFuTestKit.rollback(t, HOLE, 900, poke)
	var ev: Dictionary = got["events"]
	t.check(int(ev.get("golf_fu_mook_jongs_strike", 0)) >= 1, "an arm struck a fighter (%d)" % int(ev.get("golf_fu_mook_jongs_strike", 0)))
	t.check(int(ev.get("golf_fu_mook_jongs_parry", 0)) >= 1, "a Parry turned a dummy (%d)" % int(ev.get("golf_fu_mook_jongs_parry", 0)))
	GolfFuTestKit.rollback(t, "new_bamboo_bend", 900)
	t.done()


## A Parry's reversal reaches the client: the snapshot carries each dummy's
## turn, and a fresh course built from it turns them the same way.
func test_the_snapshot_carries_a_reversal() -> void:
	var got := _on_arm(1.0, Fighter.State.PARRY)
	var s: RoundSim = got[0]
	_step_at(s, 1.0)
	var fam := _family(s)
	var spec := GolfFu.course(HOLE)
	t.check(fam.way(spec, LONE) == -float(_dummy(LONE)["spin"]), "the Parry turned dummy A round")
	var client := Hazard.make(HOLE) as GolfFu
	client.apply_array((s.hazard as GolfFu).to_array())
	var seen := client.family("mook_jongs") as GolfFuMookJongs
	var same := seen != null
	for i in GolfFuMookJongs.dummies(spec).size():
		for when: float in [1.0, 2.5, 7.0]:
			same = same and absf(seen.angle(spec, i, when) - fam.angle(spec, i, when)) < 0.0001
	t.check(same, "the client's dummies turn where the server's do after the reversal")
	t.done()


func test_the_view_turns_the_arms_where_the_simulation_has_them() -> void:
	var view := ArenaView.make(HOLE)
	var holder := Node3D.new()
	t.root.add_child(holder)
	holder.add_child(view)
	view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var course := Hazard.make(HOLE) as GolfFu
	var fam := GolfFuMookJongs.new()
	fam.key = "mook_jongs"
	fam.setup(course, null)
	fam.angle0[LONE] = 0.7
	fam.turned[LONE] = 2.0
	fam.spin[LONE] = -1.0
	course.gimmicks = [fam]
	var dummies := view.get_node("Gimmick_mook_jongs")
	var spec := course.layout()
	for when: float in [0.3, 3.05, 5.2]:
		view.update_view(course, when, 5.0, Rules.DT)
		for i in GolfFuMookJongs.dummies(spec).size():
			var d: Dictionary = GolfFuMookJongs.dummies(spec)[i]
			var prop: Node3D = dummies.call("prop", i)
			var arms := prop.get_node("arms") as Node3D
			for k in GolfFuMookJongs.ARMS:
				var arm := arms.get_node("arm_%d" % k) as Node3D
				var frame := prop.transform * arms.transform * arm.transform
				var tip := frame * Vector3(0, 0, -1.0)
				var root := frame.origin
				var drawn := Vector2(tip.x - root.x, tip.z - root.z).normalized()
				var sim := GolfFuMookJongs.arm_dir(fam.angle(spec, i, when), k)
				t.check(drawn.distance_to(sim) < 0.02 or GolfFuMookJongs.is_open(d, when),
					"t %.2f dummy %d arm %d drawn along the simulation's arm" % [when, i, k])
	holder.free()
	t.done()


## The strikers' bots time shots by GolfFuStrike.shot_speed: it must match
## the speed a real Swing gives a ball (a few animals and charges), so the
## dummies' timing stays right if the core Swing changes.
func test_strike_speeds_match_a_real_swing() -> void:
	for animal: String in ["elephant", "tiger", "mouse"]:
		for soft: float in [0.2, 0.75]:
			var want := GolfFuStrike.legal_charge(animal, soft)  # (a real Swing, not a Combo tap)
			var s := GolfFuTestKit.round_on(HOLE, [animal])
			var course := s.hazard as GolfFu
			var f: Fighter = s.fighters[1]
			var ball := course.ball_for(1)
			var spec := course.layout()
			var at := GolfFu.path_point(spec, 8.0, 0.0)
			var ahead := GolfFu.path_point(spec, 9.0, 0.0) - at
			GolfFuTestKit.put(f, at - ahead.normalized() * (f.stat("radius") + 0.3))
			ball.pos = Vector3(at.x, 0.0, at.y)
			ball.vel = Vector3.ZERO
			var hold := InputFrame.new()
			hold.aim = ahead.normalized()
			hold.swing = true
			while f.charge < want and s.fight_time < 5.0:
				s.step({1: hold})
			var let_go := f.charge
			var free := InputFrame.new()
			free.aim = ahead.normalized()
			var fastest := 0.0
			for i in ceili(0.5 / Rules.DT):
				s.step({1: free})
				fastest = maxf(fastest, Vector2(ball.vel.x, ball.vel.z).length())
			var expect := GolfFuStrike.shot_speed(animal, let_go)
			t.check(absf(fastest - expect) < 0.05 * expect,
				"the %s's Swing at charge %.2f gives the ball %.2f m/s (GolfFuStrike says %.2f)" % [animal, let_go, fastest, expect])
	t.done()
