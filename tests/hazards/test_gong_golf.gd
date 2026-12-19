extends RefCounted

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


## Steps until an event of `type` (or n ticks); returns every event seen.
func _until(s: RoundSim, type: String, n: int, first: Dictionary = {}) -> Array:
	var evs: Array = []
	for tick in n:
		s.step(first if tick == 0 else {})
		evs.append_array(s.events)
		if not Kit.of(s.events, type).is_empty():
			break
	return evs


func _charged_swing(s: RoundSim, who: int, aim: Vector2, ticks: int, move := Vector2.ZERO) -> void:
	var hold := Kit.frame(move, aim)
	hold.swing = true
	for tick in ticks:
		s.step({who: hold})
	s.step({who: Kit.frame(move, aim)})


func test_a_goal_scores_then_everyone_lines_up_for_a_kickoff() -> void:
	var room := Room.new("GOLF")
	room.add_player(1, "Red", "panda")
	room.add_player(2, "Jade", "tiger")
	room.set_mode(Rules.MODE_GONG_GOLF)
	t.check(room.start_match().is_empty(), "Gongball starts from the Room")
	var match_sim := room.session.match_sim
	var s := match_sim.sim
	var pitch := s.hazard as GongGolf
	t.check(pitch != null and s.stocks.is_empty() and not match_sim.twists_on, "Gongball uses its dedicated pitch and scoring")
	s.phase = RoundSim.Phase.FIGHT
	var red: Fighter = s.fighters[1]
	var jade: Fighter = s.fighters[2]
	var jade_spot := jade.pos
	red.pos = Vector3(-1.3, 0, 0)
	var charge := Kit.frame(Vector2.ZERO, Vector2.RIGHT)
	charge.swing = true
	for tick in 21:
		match_sim.step({1: charge})
	var copy := SimState.restore(SimState.capture(match_sim)) as MatchSim
	var evs: Array = []
	var goal_tick := -1
	for tick in 200:
		match_sim.step({})
		copy.step({})
		evs.append_array(match_sim.events)
		if goal_tick < 0 and not Kit.of(match_sim.events, "gong_goal").is_empty():
			goal_tick = tick
			t.check(not pitch.live_ball() and pitch.celebrate > 0.0, "the ball is dead while the gong rings")
	t.check(Kit.of(evs, "gong_ball_hit").size() == 1, "a released Swing moves the ball")
	t.check(Kit.of(evs, "gong_goal").size() == 1 and int(match_sim.team_wins[0]) == 1 and int(pitch.score[0]) == 1,
		"hitting Jade's gong scores exactly one point for Red")
	t.check(match_sim.sim == s and s.phase == RoundSim.Phase.FIGHT and match_sim.match_winner == MatchSim.NO_ONE,
		"a goal does not end the Round: play goes on")
	t.check(Kit.of(evs, "gong_set").size() == 1 and Kit.of(evs, "gong_kickoff").size() == 1,
		"the gong rings, then everyone lines up and kicks off")
	t.check(pitch.ball.pos.length() < 0.2, "the kickoff starts from center (%s)" % pitch.ball.pos)
	var jade_now: Fighter = s.fighters[2]
	t.check(absf(jade_now.pos.x - Rules.GONG_KICKOFF_GAP) < 0.6 and absf(jade_now.pos.x) < absf(jade_spot.x),
		"Jade conceded, so Jade kicks off from beside the ball (%s)" % jade_now.pos)
	t.check(SimState.checksum(SimState.capture(match_sim)) == SimState.checksum(SimState.capture(copy)),
		"restoring before the Swing reproduces the score and kickoff")
	t.done()


func test_kickoff_holds_everyone_still_and_stops_the_clock() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, -2.4), Vector3(8, 0, -2.4)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - 1.0, 0, 0)
	pitch.ball.vel = Vector3(10, 0, 0)
	_until(s, "gong_goal", 10)
	var clock := pitch.match_clock
	var evs := _until(s, "gong_set", 90, {1: Kit.frame(Vector2.UP)})
	t.check(not Kit.of(evs, "gong_set").is_empty(), "the line-up comes after the gong rings")
	var red: Fighter = s.fighters[1]
	var lined_up := red.pos
	for tick in 10:
		s.step({1: Kit.frame(Vector2.RIGHT), 2: Kit.frame(Vector2.LEFT)})
	t.check(red.pos == lined_up and (s.fighters[1] as Fighter) == red, "nobody moves during the kickoff hold")
	t.check(is_equal_approx(pitch.match_clock, clock), "the clock stops for the goal and the kickoff")
	_until(s, "gong_kickoff", 60)
	for tick in 10:
		s.step({1: Kit.frame(Vector2.RIGHT)})
	t.check((s.fighters[1] as Fighter).pos.x > lined_up.x + 0.5, "after the kickoff the fighters move again")
	t.check(pitch.match_clock > clock, "and the clock runs again")
	t.done()


func test_the_clock_decides_and_a_level_score_goes_to_golden_gong() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, -2.4), Vector3(8, 0, -2.4)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.score = [1, 0]
	pitch.match_clock = Rules.GONG_MATCH_TIME - 0.1
	var evs := Kit.run(s, {}, 6)
	t.check(s.phase == RoundSim.Phase.OVER and s.winner_team == 0 and s.winner == 1, "time up with Red ahead: Red wins")
	t.check(Kit.of(evs, "sudden_death").is_empty(), "no Golden gong when someone leads")

	var level := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, -2.4), Vector3(8, 0, -2.4)], [], {1: 0, 2: 1})
	var tied := level.hazard as GongGolf
	tied.score = [2, 2]
	tied.match_clock = Rules.GONG_MATCH_TIME - 0.1
	evs = Kit.run(level, {}, 30)
	t.check(level.phase == RoundSim.Phase.FIGHT and level.sudden_death and Kit.of(evs, "sudden_death").size() == 1,
		"time up level: Golden gong, the Round goes on")
	tied.ball.pos = Vector3(-Rules.GONG_FIELD_HALF.x + 1.0, 0, 0.5)
	tied.ball.vel = Vector3(-10, 0, 0)
	evs = Kit.run(level, {}, 10)
	t.check(Kit.of(evs, "gong_goal").size() == 1 and level.phase == RoundSim.Phase.OVER and level.winner_team == 1,
		"the next goal wins it")
	t.done()


func test_sidelines_ring_fighters_out_but_the_rail_keeps_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 8), Vector3(16, 0, -2)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	var red: Fighter = s.fighters[1]
	var jade: Fighter = s.fighters[2]
	red.launch(Vector3(0.0, 4.0, 22.0))
	jade.launch(Vector3(25.0, 4.0, 0.0))
	pitch.ball.pos = Vector3(0, 0, Rules.GONG_FIELD_HALF.y - 1.0)
	pitch.ball.vel = Vector3(0, 6.0, 12.0)
	var evs := _until(s, "ringout", 90)
	var outs := Kit.of(evs, "ringout")
	t.check(outs.size() == 1 and int(outs[0]["id"]) == 1, "a fighter knocked over a sideline is rung out")
	t.check(jade.is_in() and jade.pos.x <= Rules.GONG_FIELD_HALF.x, "the wall behind a gong keeps fighters in")
	t.check(absf(pitch.ball.pos.z) <= Rules.GONG_FIELD_HALF.y and pitch.ball.vel.z <= 0.0,
		"the rail turns even a lofted ball back in")
	evs = Kit.run(s, {}, int(Rules.GONG_RESPAWN_TIME * Rules.TICK_RATE) + 1)
	var back: Fighter = s.fighters[1]
	t.check(Kit.of(evs, "respawn").size() == 1 and back.is_in() and back.respawn_protection > 0.0,
		"the fighter returns after GONG_RESPAWN_TIME, protected")
	t.check(back.pos.distance_to(GongGolf.respawn_spot(0)) < 0.8 and back.pos.x < 0.0,
		"in front of its own gong (%s)" % back.pos)
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - 1.0, 0, 4)
	pitch.ball.vel = Vector3(12, 0, 0)
	s.step({})
	t.check(pitch.ball.vel.x < 0 and Kit.of(s.events, "gong_goal").is_empty(), "a shot wide of the gong rebounds")
	s.fight_time = Rules.SUDDEN_DEATH_AT
	Kit.run(s, {}, 30)
	t.check(not s.sudden_death and s.phase == RoundSim.Phase.FIGHT, "the pitch does not shrink at the usual Sudden death time")
	t.done()


func test_every_kickoff_spot_is_on_the_pitch() -> void:
	var spots: Array = []
	var teams := {}
	for k in 8:
		spots.append(Vector3.INF)
		teams[k + 1] = k % 2
	var s := RoundSim.new()
	var entries: Array = []
	for k in 8:
		entries.append({"id": k + 1, "animal": "tiger", "team": k / 4})
	s.setup(entries, Rules.MODE_GONG_GOLF)
	var all_in := true
	var unique := {}
	for f: Fighter in s.fighters.values():
		all_in = all_in and absf(f.pos.z) < Rules.GONG_FIELD_HALF.y - 1.0 and signf(f.pos.x) == float(2 * int(s.teams[f.id]) - 1)
		unique[Vector2(f.pos.x, f.pos.z)] = true
	t.check(all_in and unique.size() == 8, "4v4: every fighter starts on its own half, inside the sidelines")
	t.done()


func test_a_charged_swing_lobs_and_a_light_one_stays_down() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(8, 0, 4)], ["tiger", "tiger"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	_charged_swing(s, 1, Vector2.RIGHT, 26)
	var peak := 0.0
	var hops := 0
	var was_up := false
	for tick in 60:
		s.step({})
		peak = maxf(peak, pitch.ball.pos.y)
		if was_up and pitch.ball.pos.y == 0.0:
			hops += 1
		was_up = pitch.ball.pos.y > 0.0
	t.check(peak > Rules.SWING_MAX_HEIGHT_DIFF, "a full charge lofts the ball, just over a fighter at its top (peak %.2f m)" % peak)
	t.check(hops >= 2, "it lands and hops before it rolls (%d landings)" % hops)

	var low := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(8, 0, 4)], ["tiger", "tiger"], {1: 0, 2: 1})
	_charged_swing(low, 1, Vector2.RIGHT, 8)
	var low_peak := 0.0
	for tick in 30:
		low.step({})
		low_peak = maxf(low_peak, (low.hazard as GongGolf).ball.pos.y)
	t.check(low_peak < Rules.PROP_CONTACT_HEIGHT * 0.5, "a light swing keeps it on the ground (%.2f m)" % low_peak)
	t.done()


func test_a_kickoff_lob_can_be_stood_in() -> void:
	# A full lob at a fighter standing a few metres off is blocked by the body.
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(3.5, 0, 0)], ["tiger", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	_charged_swing(s, 1, Vector2.RIGHT, 26)
	var peak := 0.0
	for tick in 90:
		s.step({})
		peak = maxf(peak, pitch.ball.pos.y)
	t.check(pitch.ball.pos.x < 3.5, "the lob is blocked by the fighter in its path (ball at x %.1f)" % pitch.ball.pos.x)
	t.check(peak < Rules.GONG_BODY_BLOCK_HEIGHT + 1.0, "a full lob only just clears a fighter at best (peak %.2f m)" % peak)
	# A fighter standing far off sees it come down in front of them, not sail over.
	var far := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(14, 0, 6)], ["tiger", "panda"], {1: 0, 2: 1})
	_charged_swing(far, 1, Vector2.RIGHT, 26)
	var hop_peaks: Array[float] = []
	var top := 0.0
	var was_up := false
	for tick in 120:
		far.step({})
		var y := (far.hazard as GongGolf).ball.pos.y
		top = maxf(top, y)
		if was_up and y == 0.0:
			hop_peaks.append(top)
			top = 0.0
		was_up = y > 0.0
	t.check(hop_peaks.size() >= 2 and hop_peaks[1] < 0.6, "its hop after landing stays low (%s)" % str(hop_peaks))
	t.done()


func test_a_high_ball_bounces_off_the_wall_above_the_gong() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, -2.4), Vector3(8, 0, -2.4)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - 1.0, Rules.GONG_GOAL_HEIGHT + 1.0, 0)
	pitch.ball.vel = Vector3(12, 4, 0)
	var evs := Kit.run(s, {}, 5)
	t.check(Kit.of(evs, "gong_goal").is_empty() and pitch.ball.vel.x < 0.0, "over the gong: off the wall, no goal")
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - 1.0, Rules.GONG_GOAL_HEIGHT - 0.6, 1.0)
	pitch.ball.vel = Vector3(12, 0, 0)
	evs = Kit.run(s, {}, 5)
	t.check(Kit.of(evs, "gong_goal").size() == 1, "a lob dropping onto the gong scores")
	t.done()


func test_running_across_the_aim_bends_the_shot() -> void:
	var straight := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(8, 0, 6)], ["tiger", "tiger"], {1: 0, 2: 1})
	_charged_swing(straight, 1, Vector2.RIGHT, 12)
	var bent := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.3, 0, 0), Vector3(8, 0, 6)], ["tiger", "tiger"], {1: 0, 2: 1})
	_charged_swing(bent, 1, Vector2.RIGHT, 12, Vector2.DOWN)
	var a := (straight.hazard as GongGolf).ball
	var b := (bent.hazard as GongGolf).ball
	var start_z := b.vel.z
	Kit.run(straight, {}, 20)
	Kit.run(bent, {}, 20)
	t.check(absf(a.pos.z) < 0.3, "a shot from standing flies straight (z %.2f)" % a.pos.z)
	t.check(b.vel.z > start_z + 1.0 and b.pos.z > 0.8, "running +z across a +x aim bends it toward +z (z %.2f)" % b.pos.z)
	t.done()


func test_a_timed_parry_traps_an_incoming_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
	var pitch := s.hazard as GongGolf
	var keeper: Fighter = s.fighters[1]
	keeper.facing = Vector2.LEFT
	pitch.ball.pos = Vector3(1.4, 0, 0)
	pitch.ball.vel = Vector3(12, 0, 0)
	var evs := Kit.run(s, {1: Kit.parry()}, 5)
	t.check(Kit.of(evs, "gong_trap").size() == 1, "the Parry traps the ball")
	t.check(pitch.ball.vel.length() < 1.5 and pitch.ball.pos.distance_to(keeper.pos) < 1.6,
		"dead at the keeper's feet (speed %.2f)" % pitch.ball.vel.length())
	t.check(keeper.state == Fighter.State.NORMAL and keeper.parry_cooldown == 0.0, "and it counts as a successful Parry")

	var open := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
	var loose := (open.hazard as GongGolf).ball
	loose.pos = Vector3(1.4, 0, 0)
	loose.vel = Vector3(12, 0, 0)
	evs = Kit.run(open, {}, 5)
	t.check(Kit.of(evs, "gong_trap").is_empty() and loose.vel.x < 0.0, "without a Parry it bounces off the body")
	t.done()


## A Parry meeting a ball in the air (a lob at head height) heads it along the
## fighter's aim instead of trapping it.
func test_a_timed_parry_heads_a_lob_away() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
	var pitch := s.hazard as GongGolf
	var keeper: Fighter = s.fighters[1]
	keeper.facing = Vector2.DOWN  # aiming +z: out toward the sideline
	pitch.ball.pos = Vector3(1.4, 2.1, 0)
	pitch.ball.vel = Vector3(10, 1, 0)
	var evs := Kit.run(s, {1: Kit.parry()}, 5)
	t.check(Kit.of(evs, "gong_header").size() == 1 and Kit.of(evs, "gong_trap").is_empty(), "the Parry heads the high ball")
	t.check(pitch.ball.vel.z > Rules.GONG_HEADER_SPEED * 0.8 and absf(pitch.ball.vel.x) < 1.0,
		"along the keeper's aim (vel %s)" % str(pitch.ball.vel))
	t.check(keeper.state == Fighter.State.NORMAL and keeper.parry_cooldown == 0.0, "and it counts as a successful Parry")

	# Above the reach of a header the ball sails on.
	var high := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
	var over := (high.hazard as GongGolf).ball
	over.pos = Vector3(1.4, Rules.GONG_HEADER_HEIGHT + 1.5, 0)
	over.vel = Vector3(10, 2, 0)
	evs = Kit.run(high, {1: Kit.parry()}, 5)
	t.check(Kit.of(evs, "gong_header").is_empty() and over.vel.x > 5.0, "a ball far overhead is out of reach")
	t.done()


## A full lob from the kickoff spot with nobody in its way is a chip: it lands
## and checks up short of the gong instead of rolling in.
func test_a_kickoff_chip_stops_short_of_the_gong() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-Rules.GONG_KICKOFF_GAP, 0, 0), Vector3(8, 0, 9)], ["tiger", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	_charged_swing(s, 1, Vector2.RIGHT, 40)
	var first_speed := Vector2(pitch.ball.vel.x, pitch.ball.vel.z).length()
	var evs := Kit.run(s, {}, 300)
	t.check(first_speed < Rules.PROP_KICK_SPIN * 0.8, "a full lob leaves slower than a hard low shot (%.1f m/s)" % first_speed)
	t.check(Kit.of(evs, "gong_goal").is_empty() and pitch.ball.pos.x < Rules.GONG_FIELD_HALF.x - 3.0,
		"it stops well short of the gong (x %.1f)" % pitch.ball.pos.x)
	t.check(pitch.ball.pos.x > 8.0, "but still lands deep in the other half (x %.1f)" % pitch.ball.pos.x)
	t.done()


func test_walking_carries_the_ball_and_sprinting_pushes_it_ahead() -> void:
	var results := []
	for sprint: bool in [false, true]:
		var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-10, 0, 0), Vector3(12, 0, 8)], ["tiger", "tiger"], {1: 0, 2: 1})
		var pitch := s.hazard as GongGolf
		pitch.ball.pos = Vector3(-9.0, 0, 0.3)
		var go := Kit.frame(Vector2.RIGHT, Vector2.RIGHT)
		go.sprint = sprint
		var farthest := 0.0
		for tick in 45:
			s.step({1: go})
			farthest = maxf(farthest, pitch.ball.pos.x - (s.fighters[1] as Fighter).pos.x)
		results.append([farthest, absf(pitch.ball.pos.z), (s.fighters[1] as Fighter).pos.x])
	t.check(float(results[0][0]) < 2.2 and float(results[0][2]) > -6.0,
		"walking keeps the ball close while running with it (%.2f m ahead at most)" % results[0][0])
	t.check(float(results[0][1]) < 0.6, "and steers it along the run, not off the contact angle (z %.2f)" % results[0][1])
	t.check(float(results[1][0]) > float(results[0][0]) + 1.0, "sprinting knocks it further ahead (%.2f m)" % results[1][0])
	t.done()


## Dribbling is slow (GONG_DRIBBLE_MOVE_MULT): a fighter with the ball at its
## feet walks slower than one without.
func test_dribbling_is_slower_than_walking() -> void:
	var walked := []
	for with_ball: bool in [false, true]:
		var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-10, 0, 0), Vector3(12, 0, 8)], ["tiger", "tiger"], {1: 0, 2: 1})
		var pitch := s.hazard as GongGolf
		pitch.ball.pos = Vector3(-9.0, 0, 0.3) if with_ball else Vector3(0, 0, 14)
		var start := (s.fighters[1] as Fighter).pos.x
		for tick in 30:
			s.step({1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT)})
		walked.append((s.fighters[1] as Fighter).pos.x - start)
	t.check(float(walked[1]) < float(walked[0]) * 0.85,
		"dribbling walks slower (%.2f m against %.2f m in 1 s)" % [walked[1], walked[0]])
	t.done()


func test_golf_fu_balls_stay_on_the_ground() -> void:
	var ball := GongBall.new()
	ball.apply_hit(Vector2.RIGHT, 1.0, 1.0)
	t.check(ball.vel.y == 0.0, "only Gongball's ball lofts")
	t.done()


func test_flash_cut_drives_the_ball_once_per_dash() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(8.8, 0, 0.7), Vector3(-8, 0, 4)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(12.0, 0, 0)
	var evs := Kit.flash_cut(s, 1, Vector2.RIGHT, 8)
	t.check(Kit.of(evs, "flash_cut").size() == 1, "the fighter used a Flash Cut")
	t.check(Kit.of(evs, "gong_ball_hit").size() == 1, "the swept dash strikes the ball once")
	t.check(pitch.ball.vel.x > Rules.GONG_DRIBBLE_SPEED and is_zero_approx(pitch.ball.vel.z),
		"the ball shoots along the aim of the cut")
	evs = Kit.run(s, {}, 50)
	t.check(Kit.of(evs, "gong_goal").size() == 1 and int(pitch.score[0]) == 1, "the Flash Cut can score")
	var miss := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-3.2, 0, 2.4), Vector3(8, 0, 4)], [], {1: 0, 2: 1})
	var missed := Kit.flash_cut(miss, 1, Vector2.RIGHT, 8)
	t.check(Kit.of(missed, "gong_ball_hit").is_empty(), "a Flash Cut that passes wide leaves the ball still")
	t.done()


func test_frog_lashes_the_ball_then_hits_it_with_the_paddle() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-3.5, 0, 0), Vector3(2.0, 0, 0)],
		["frog", "panda"], {1: 0, 2: 1})
	var ball := (s.hazard as GongGolf).ball
	ball.pos.z = 0.8
	var evs := Kit.signature(s, 1, Vector2.RIGHT, 5)
	var pulled_x := 0.0
	var moved_inward := false
	var smack_speed := 0.0
	for tick in 32:
		s.step({})
		pulled_x = minf(pulled_x, ball.pos.x)
		if not Kit.of(s.events, "sig_fx", "pull").is_empty():
			moved_inward = ball.vel.z < 0.0
		if not Kit.of(s.events, "sig_fx", "smack").is_empty():
			smack_speed = ball.vel.x
		evs.append_array(s.events)
	t.check(pulled_x < -1.0 and moved_inward, "Frog pulls an off-center ball toward the paddle")
	t.check(Kit.of(evs, "sig_fx", "smack").size() == 1 and smack_speed > 0.0,
		"the paddle smacks the ball back along the lane")
	t.check(Kit.of(evs, "hit").is_empty(), "the nearer ball takes the tongue hit ahead of the opponent")
	t.done()


func test_bear_hooks_reels_and_slaps_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-4.0, 0, 0), Vector3(3.0, 0, 0)],
		["bear", "panda"], {1: 0, 2: 1})
	var ball := (s.hazard as GongGolf).ball
	var evs := Kit.signature(s, 1, Vector2.RIGHT, 5)
	var pulled_x := 0.0
	var lift := 0.0
	var slap_speed := 0.0
	for tick in 45:
		s.step({})
		pulled_x = minf(pulled_x, ball.pos.x)
		lift = maxf(lift, ball.pos.y)
		if not Kit.of(s.events, "sig_fx", "strike").is_empty():
			slap_speed = ball.vel.x
		evs.append_array(s.events)
	var hooks := Kit.of(evs, "sig_fx", "hook")
	t.check(hooks.size() == 1 and int(hooks[0]["to"]) == GongBall.TARGET_ID, "Bear hooks the ball ahead of the opponent")
	t.check(pulled_x < -1.5 and lift > 0.2, "the ball follows the same reel arc as a hooked fighter")
	t.check(slap_speed > 0.0, "the salmon slap sends the ball back out")
	t.check(s.fighters.size() == 2 and not s.fighters.has(GongBall.TARGET_ID), "the ball never takes a player's slot")
	t.done()


func test_a_signature_projectile_can_strike_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, 0), Vector3(8, 0, 4)],
		["elephant", "panda"], {1: 0, 2: 1})
	var evs := Kit.signature(s, 1, Vector2.RIGHT, 45)
	t.check(Kit.of(evs, "gong_ball_hit").size() == 1 and Kit.of(evs, "note_stop").size() == 1,
		"Elephant's music note travels to the ball and ends when it hits")
	t.check((s.hazard as GongGolf).ball.vel.x > 0.0, "the note sends the ball forward")
	t.done()


func test_equal_simultaneous_swings_cancel_on_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-1.9, 0, 0), Vector3(1.9, 0, 0)], [], {1: 0, 2: 1})
	var red := Kit.frame(Vector2.ZERO, Vector2.RIGHT)
	var jade := Kit.frame(Vector2.ZERO, Vector2.LEFT)
	red.swing = true
	jade.swing = true
	for tick in 21:
		s.step({1: red, 2: jade})
	s.step({1: Kit.frame(Vector2.ZERO, Vector2.RIGHT), 2: Kit.frame(Vector2.ZERO, Vector2.LEFT)})
	t.check(Kit.of(s.events, "gong_ball_hit").size() == 2, "both swings strike on the same tick")
	t.check(Vector2((s.hazard as GongGolf).ball.vel.x, (s.hazard as GongGolf).ball.vel.z).is_zero_approx(),
		"equal opposing shots cancel in either team order")
	t.done()


## Fighter 1 (animal, facing +x at `me`) starts its Signature with the ball at
## ball_at; then n ticks of walking `move`. Returns what happened to the ball.
func _sig_ball(animal: String, me: Vector3, ball_at: Vector3, n: int, move := Vector2.ZERO) -> Dictionary:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [me, Vector3(12, 0, 8)], [animal, "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = ball_at
	var out := {"holds": {}, "peak": 0.0, "top": 0.0, "near": 0.0, "kicks": 0, "sim": s}
	Kit.signature(s, 1, Vector2.RIGHT, 1)
	for tick in n:
		s.step({1: Kit.frame(move, Vector2.RIGHT)})
		if pitch.hold_kind != "":
			(out["holds"] as Dictionary)[pitch.hold_kind] = true
			var f: Fighter = s.fighters[1]
			out["near"] = maxf(float(out["near"]), pitch.ball.pos.distance_to(f.pos))
		out["peak"] = maxf(float(out["peak"]), pitch.ball.pos.y)
		out["top"] = maxf(float(out["top"]), Vector2(pitch.ball.vel.x, pitch.ball.vel.z).length())
		for e: Dictionary in Kit.of(s.events, "gong_ball_hit"):
			if e.has("sig"):
				out["kicks"] = int(out["kicks"]) + 1
	return out


func test_rhino_carries_the_ball_on_its_horn_then_stomps_a_lob() -> void:
	var r := _sig_ball("rhino", Vector3(-4, 0, 0), Vector3(-2, 0, 0), 60)
	t.check((r["holds"] as Dictionary).has("horn"), "the charge picks the ball up on the horn")
	t.check(float(r["peak"]) > 3.0, "the stomp lobs it high (%.1f m)" % r["peak"])
	t.done()


func test_elephant_blows_the_ball_in_its_cone() -> void:
	var r := _sig_ball("elephant", Vector3(-5.5, 0, 0), Vector3(-1.5, 0, 0.4), 16)
	t.check(int(r["kicks"]) >= 1 and float(r["top"]) >= Rules.GONG_TRUMPET_SPEED - 0.5,
		"a ball %.1f m off is blown along the aim at %.1f m/s" % [4.0, r["top"]])
	var far := _sig_ball("elephant", Vector3(-8, 0, 0), Vector3(-1.5, 0, 0.4), 16)
	t.check(int(far["kicks"]) == 0, "a ball 6.5 m off is out of the trumpet's reach")
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-8, 0, 0), Vector3(12, 0, 8)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.puddles.append([0.0, 0.0, 6.0, 99.0])  # x, z, radius, dries at
	pitch.ball.vel = Vector3(4, 0, 0)
	pitch.ball.pos = Vector3(-2, 0, 0)
	Kit.run(s, {}, 15)
	t.check(pitch.ball.vel.x > 4.0 - Rules.GONG_BALL_FRICTION * 0.5 * 0.5, "it rolls on through the rain (%.2f m/s)" % pitch.ball.vel.x)
	t.done()


func test_tiger_juggles_the_ball_with_its_bounces() -> void:
	var r := _sig_ball("tiger", Vector3(-3, 0, 0), Vector3(-1.0, 0, 0), 45)
	t.check(int(r["kicks"]) >= 2 and float(r["peak"]) > 1.5, "each landing near the ball pops it up (%d pops)" % r["kicks"])
	t.done()


func test_kangaroo_pockets_the_ball_then_kicks_the_hardest_shot() -> void:
	var r := _sig_ball("kangaroo", Vector3(-2, 0, 0), Vector3(-0.9, 0, 0), 55)
	t.check((r["holds"] as Dictionary).has("pouch") and float(r["near"]) < 1.5, "the jabs carry it in the pouch")
	t.check(float(r["top"]) > Rules.PROP_KICK_SPIN, "the double kick fires it harder than any swing (%.1f m/s)" % r["top"])
	var s: RoundSim = r["sim"]
	t.check((s.hazard as GongGolf).holder == GongGolf.NOBODY, "and lets it go")
	var hop := float(Rules.signature("kangaroo")["hop"])
	var landed := _sig_ball("kangaroo", Vector3(-6, 0, 0), Vector3(-6 + hop + 0.9, 0, 0), 55)
	t.check((landed["holds"] as Dictionary).has("pouch"), "the bound lands on a ball %.1f m off and pockets it" % (hop + 0.9))
	t.check(float(landed["top"]) > Rules.PROP_KICK_SPIN, "then kicks it (%.1f m/s)" % landed["top"])
	t.done()


func test_crane_spins_a_touching_ball_off_with_a_bend() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(0, 0, 0), Vector3(12, 0, 8)], ["crane", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	Kit.signature(s, 1, Vector2.RIGHT, 3)
	pitch.ball.pos = Vector3(-2.2, 0, 0.3)
	pitch.ball.vel = Vector3(5, 0, 0)
	var evs := Kit.run(s, {}, 10)
	var spun := false
	for e: Dictionary in Kit.of(evs, "gong_ball_hit"):
		spun = spun or String(e.get("sig", "")) == "dance"
	t.check(spun and Vector2(pitch.ball.vel.x, pitch.ball.vel.z).length() > Rules.GONG_DANCE_SPEED * 0.7,
		"the dancing crane spins the ball off")
	t.check(pitch.ball.curve > 0.0 or pitch.ball.curve_time < Rules.GONG_CURVE_TIME, "with a bend on it")
	t.done()


func test_rabbit_pops_up_under_the_ball_and_throws_it_up() -> void:
	var r := _sig_ball("rabbit", Vector3(-6.5, 0, 0), Vector3(-4.5, 0, 0), 40)
	t.check(int(r["kicks"]) >= 1 and float(r["peak"]) > 3.0, "the pop throws it high (%.1f m)" % r["peak"])
	t.done()


func test_mouse_scurries_with_the_ball_at_her_feet() -> void:
	var r := _sig_ball("mouse", Vector3(-3, 0, 0), Vector3(-2.0, 0, 0), 45, Vector2.RIGHT)
	var s: RoundSim = r["sim"]
	var f: Fighter = s.fighters[1]
	var ball := (s.hazard as GongGolf).ball
	t.check((r["holds"] as Dictionary).has("feet") and float(r["near"]) < 1.4, "the ball sticks to her feet (%.2f m)" % r["near"])
	t.check(ball.pos.x > f.pos.x and f.pos.x > 8.0, "all the way up the pitch")
	Kit.run(s, {1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT)}, 30)
	t.check((s.hazard as GongGolf).holder == GongGolf.NOBODY, "until the Scurry ends")
	t.done()


func test_an_opponent_strike_knocks_a_carried_ball_free() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-3, 0, 0), Vector3(0.6, 0, 1.6)], ["mouse", "tiger"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(-2.0, 0, 0)
	Kit.signature(s, 1, Vector2.RIGHT, 1)
	Kit.run(s, {1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT)}, 6)
	t.check(pitch.hold_kind == "feet", "the mouse has it")
	var swing := Kit.frame(Vector2.ZERO, Vector2.DOWN)
	swing.swing = true
	for tick in 8:
		s.step({1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT), 2: swing})
		(s.fighters[2] as Fighter).facing = Vector2(Kit.flat(s.fighters[1] as Fighter) - Kit.flat(s.fighters[2] as Fighter)).normalized()
	s.step({1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT), 2: Kit.frame(Vector2.ZERO, Vector2.ZERO)})
	t.check(pitch.holder == GongGolf.NOBODY, "a Swing at it knocks it loose")
	t.done()


func test_duck_floats_the_ball_under_her_umbrella_and_drops_it_ahead() -> void:
	var r := _sig_ball("duck", Vector3(-3, 0, 0), Vector3(-1.0, 0, 0), 70, Vector2.RIGHT)
	var s: RoundSim = r["sim"]
	var f: Fighter = s.fighters[1]
	var ball := (s.hazard as GongGolf).ball
	t.check((r["holds"] as Dictionary).has("umbrella"), "the glide scoops the ball up")
	t.check(int(r["kicks"]) >= 1 and ball.pos.x > f.pos.x + 1.0, "the whack drops it ahead of her")
	t.done()


## The Mouse's and the Duck's carries are short: the ball comes off after
## GONG_FEET_CARRY_TIME / GONG_UMBRELLA_CARRY_TIME and is not scooped straight back up.
func test_mouse_and_duck_carries_run_out() -> void:
	for animal: String in ["mouse", "duck"]:
		var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-3, 0, 0), Vector3(12, 0, 8)], [animal, "panda"], {1: 0, 2: 1})
		var pitch := s.hazard as GongGolf
		pitch.ball.pos = Vector3(-2.0 if animal == "mouse" else -1.0, 0, 0)
		Kit.signature(s, 1, Vector2.RIGHT, 1)
		var held := 0
		var longest := 0
		var carries := 0
		for tick in 60:
			s.step({1: Kit.frame(Vector2.RIGHT, Vector2.RIGHT)})
			if pitch.holder == 1:
				if held == 0:
					carries += 1
				held += 1
				longest = maxi(longest, held)
			else:
				held = 0
		var limit := Rules.GONG_FEET_CARRY_TIME if animal == "mouse" else Rules.GONG_UMBRELLA_CARRY_TIME
		t.check(longest > 0 and longest <= roundi(limit / Rules.DT) + 1,
			"%s: the carry lasts %.2f s at most (held %.2f s)" % [animal, limit, longest * Rules.DT])
		t.check(carries == 1, "%s: and the ball is not scooped straight back up (%d carries)" % [animal, carries])
	t.done()


func test_the_monkey_decoy_blocks_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(0, 0, 0), Vector3(12, 0, 8)], ["monkey", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	Kit.signature(s, 1, Vector2.RIGHT, 2)
	pitch.ball.pos = Vector3(-3, 0, 0)
	pitch.ball.vel = Vector3(8, 0, 0)
	Kit.run(s, {}, 12)
	t.check(pitch.ball.vel.x < 0.0 and pitch.ball.pos.x < -1.0, "a shot at the decoy bounces back off it")
	t.done()


func test_a_ball_carried_into_the_gong_scores() -> void:
	var r := _sig_ball("rhino", Vector3(Rules.GONG_FIELD_HALF.x - 6.0, 0, 0), Vector3(Rules.GONG_FIELD_HALF.x - 4.0, 0, 0), 25)
	var s: RoundSim = r["sim"]
	t.check(int((s.hazard as GongGolf).score[0]) == 1, "the rhino charges the ball into the gong")
	t.done()


func test_a_strike_knocks_the_ball_off_the_horn() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-4, 0, 0), Vector3(12, 0, 8)], ["rhino", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(-2, 0, 0)
	Kit.signature(s, 1, Vector2.RIGHT, 6)
	t.check(pitch.hold_kind == "horn", "the rhino has it on the horn")
	pitch.ball.apply_hit(Vector2(0, 1), 0.8, 1.0)  # an opponent's Swing from the side
	s.step({})
	t.check(pitch.holder == GongGolf.NOBODY and pitch.ball.vel.z > 3.0, "the strike knocks it free (%s)" % pitch.ball.vel)
	t.done()


func test_a_landing_projectile_does_not_bend_the_ball() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-6, 0, 0), Vector3(12, 0, 8)], ["tiger", "panda"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(-1, 0, 0)
	var f: Fighter = s.fighters[1]
	f.walk_vel = Vector2(0, 5)  # walking sideways while the shot lands
	s._strike(f, pitch.ball, Vector2.RIGHT, 0.5, 1.0, 1.0, 1.0, false)
	t.check(is_zero_approx(pitch.ball.curve), "only the striker's own Swing or Combo bends it")
	t.done()


# --- The held dribble (Parry held, Rules.GONG_DRIBBLE_HOLD_*) ------------------

## A tiger on its own at -10 with the ball at its feet, ahead along +x.
func _dribble_sim(animal := "tiger") -> RoundSim:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-10, 0, 0), Vector3(12, 0, 8)], [animal, "tiger"], {1: 0, 2: 1})
	var me: Fighter = s.fighters[1]
	(s.hazard as GongGolf).ball.pos = Vector3(-10.0 + me.stat("radius") + Rules.GONG_BALL_RADIUS + 0.1, 0, 0)
	me.facing = Vector2.RIGHT
	return s


func _walk(move: Vector2, parry: bool, sprint := false) -> InputFrame:
	var f := Kit.frame(move, move)
	f.parry = parry
	f.sprint = sprint
	return f


## Pressing Parry over and over while running with the ball used to snap it
## to the front every press (and reset the cooldown): glue. Now a press on a
## ball already at the feet does nothing to it and roots the fighter as any
## missed Parry does, so tapping is worse than walking it on.
func test_tapping_parry_does_not_glue_the_ball() -> void:
	var s := _dribble_sim()
	var pitch := s.hazard as GongGolf
	var me: Fighter = s.fighters[1]
	var evs: Array = []
	var start := me.pos.x
	for tick in 60:
		s.step({1: _walk(Vector2.RIGHT, tick % 4 < 2)})
		evs.append_array(s.events)
		t.check(not pitch.dribbling(1), "taps never take the ball to dribble (tick %d)" % tick)
	t.check(Kit.of(evs, "gong_trap").is_empty(), "a Parry on a ball at the feet is no trap")
	var tapped := me.pos.x - start
	var loose := _dribble_sim()
	var runner: Fighter = loose.fighters[1]
	for tick in 60:
		loose.step({1: _walk(Vector2.RIGHT, false)})
	t.check(tapped < (runner.pos.x + 10.0) * 0.6,
		"tapping roots the fighter: %.1f m against %.1f m walking it" % [tapped, runner.pos.x + 10.0])
	t.done()


## Holding Parry takes a slow ball at the feet after the Parry window: it
## rolls at the feet, ahead along the walk, and the fighter walks slower than
## a loose dribble, sprint or not.
func test_holding_parry_dribbles_a_slow_ball_and_walks_slower() -> void:
	var s := _dribble_sim()
	var pitch := s.hazard as GongGolf
	var me: Fighter = s.fighters[1]
	var rooted := 0
	for tick in 15:
		s.step({1: _walk(Vector2.RIGHT, true)})
		rooted += int(me.state == Fighter.State.PARRY)
	t.check(pitch.dribbling(1), "holding Parry takes the ball")
	t.check(rooted * Rules.DT <= me.parry_window() + 0.07, "after the Parry window, not the whole recovery (%d ticks)" % rooted)
	var start := me.pos.x
	var farthest := 0.0
	for tick in 30:
		s.step({1: _walk(Vector2.RIGHT, true, true)})
		var off := Kit.flat(me).distance_to(Vector2(pitch.ball.pos.x, pitch.ball.pos.z))
		farthest = maxf(farthest, off)
		t.check(pitch.ball.pos.x > me.pos.x, "the ball stays ahead of the feet")
	var held := me.pos.x - start
	t.check(pitch.dribbling(1) and farthest < me.stat("radius") + Rules.GONG_BALL_RADIUS + 0.2,
		"and at the feet all the way (%.2f m at most)" % farthest)
	t.check(absf(held - me.stat("speed") * Rules.GONG_DRIBBLE_HOLD_MOVE_MULT) < 0.15,
		"walking at the held-dribble speed even with Sprint held (%.2f m in 1 s)" % held)
	t.check(held < me.stat("speed") * Rules.GONG_DRIBBLE_MOVE_MULT - 0.2, "slower than a loose dribble")
	# Turning: the ball swings round the feet, never jumping.
	var last := pitch.ball.pos
	var jump := 0.0
	for tick in 20:
		s.step({1: _walk(Vector2.LEFT, true)})
		jump = maxf(jump, pitch.ball.pos.distance_to(last))
		last = pitch.ball.pos
	t.check(pitch.ball.pos.x < me.pos.x and jump < 0.6, "turning brings it round ahead (step %.2f m at most)" % jump)
	# Letting go: it rolls on loose.
	s.step({1: _walk(Vector2.LEFT, false)})
	t.check(not pitch.dribbling(1) and pitch.holder == GongGolf.NOBODY, "releasing Parry lets it go")
	t.done()


## Parry held from well before a shot arrives does not stop it: it bounces
## off the body just as it does with no Parry at all, and the held Parry
## cannot take it while it settles (GONG_DRIBBLE_HOLD_SETTLE).
func test_holding_parry_never_stops_a_fast_ball() -> void:
	var bounced: Array = []
	for held: bool in [true, false]:
		var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
		var pitch := s.hazard as GongGolf
		pitch.ball.pos = Vector3(-12, 0, 8)
		var hold := _walk(Vector2.ZERO, held)
		hold.aim = Vector2.LEFT
		for tick in 25:
			s.step({1: hold})
		pitch.ball.pos = Vector3(-1.0, 0, 0)
		pitch.ball.vel = Vector3(12, 0, 0)
		var evs: Array = []
		var after := -1
		var taken := false
		for tick in 60:
			s.step({1: hold})
			evs.append_array(s.events)
			if after < 0 and pitch.ball.vel.x < 0.0:
				after = tick
				bounced.append(pitch.ball.vel.x)
			if after >= 0 and (tick - after) * Rules.DT < Rules.GONG_DRIBBLE_HOLD_SETTLE - 0.05:
				taken = taken or pitch.holder != GongGolf.NOBODY
		if held:
			t.check(Kit.of(evs, "gong_trap").is_empty(), "no trap without a timed press")
			t.check(after >= 0 and not taken, "the held Parry does not take the shot as it comes off the body")
	t.check(bounced.size() == 2 and is_equal_approx(float(bounced[0]), float(bounced[1])),
		"it bounces off as if there were no Parry (%s)" % str(bounced))
	t.done()


## A press timed as the ball arrives still traps it, and holding on from
## that press dribbles it away.
func test_a_timed_press_traps_a_fast_ball_and_holding_on_dribbles_it() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(4, 0, 0), Vector3(-8, 0, 6)], ["tiger", "tiger"], {1: 1, 2: 0})
	var pitch := s.hazard as GongGolf
	var keeper: Fighter = s.fighters[1]
	keeper.facing = Vector2.LEFT
	pitch.ball.pos = Vector3(1.4, 0, 0)
	pitch.ball.vel = Vector3(12, 0, 0)
	var evs: Array = []
	for tick in 4:
		s.step({1: _walk(Vector2.ZERO, true)})
		evs.append_array(s.events)
	t.check(Kit.of(evs, "gong_trap").size() == 1, "the timed press traps it")
	for tick in 15:
		s.step({1: _walk(Vector2.LEFT, true)})
	t.check(pitch.dribbling(1) and pitch.ball.pos.x < keeper.pos.x, "held on, it is dribbled away")
	t.done()


## An opponent's Swing knocks a held dribble free; the dribbler's own Swing
## shoots from it.
func test_a_swing_knocks_the_dribble_free_and_the_dribbler_can_shoot() -> void:
	var s := _dribble_sim()
	var pitch := s.hazard as GongGolf
	for tick in 12:
		s.step({1: _walk(Vector2.RIGHT, true)})
	t.check(pitch.dribbling(1), "dribbling")
	var foe: Fighter = s.fighters[2]
	var at := Kit.flat(s.fighters[1] as Fighter) + Vector2(2.2, 1.4)
	foe.pos = Vector3(at.x, 0, at.y)
	var swing := Kit.frame(Vector2.ZERO, Vector2.ZERO)
	swing.swing = true
	for tick in 8:
		foe.facing = (Vector2(pitch.ball.pos.x, pitch.ball.pos.z) - Kit.flat(foe)).normalized()
		s.step({1: _walk(Vector2.RIGHT, true), 2: swing})
	s.step({1: _walk(Vector2.RIGHT, true), 2: Kit.frame()})
	t.check(not pitch.dribbling(1), "an opponent's Swing knocks it loose")

	var own := _dribble_sim()
	var mine := own.hazard as GongGolf
	for tick in 12:
		own.step({1: _walk(Vector2.RIGHT, true)})
	var shoot := _walk(Vector2.RIGHT, true)
	shoot.swing = true
	for tick in 10:
		own.step({1: shoot})
	own.step({1: _walk(Vector2.RIGHT, true)})
	t.check(not mine.dribbling(1) and mine.ball.vel.x > Rules.PROP_KICK_MIN * 0.8,
		"its own Swing shoots from the dribble (%.1f m/s)" % mine.ball.vel.x)
	t.done()


## A scurrying Mouse holding Parry gets no fast glue: no feet carry while
## Parry is held, and a held dribble never takes the Scurry's speed.
func test_a_scurrying_mouse_holding_parry_dribbles_no_faster() -> void:
	var s := _dribble_sim("mouse")
	var pitch := s.hazard as GongGolf
	var me: Fighter = s.fighters[1]
	for tick in 12:
		s.step({1: _walk(Vector2.RIGHT, true)})
	t.check(pitch.dribbling(1), "the mouse dribbles")
	var go := _walk(Vector2.ZERO, true)
	go.aim = Vector2.RIGHT
	go.signature = true
	s.step({1: go})
	for tick in 20:  # the Scurry's start jostles it: standing, held on, she takes it back
		if pitch.dribbling(1):
			break
		s.step({1: _walk(Vector2.ZERO, true)})
	var fastest := 0.0
	var feet := false
	for tick in 30:
		var was := me.pos.x
		s.step({1: _walk(Vector2.RIGHT, true)})
		feet = feet or pitch.hold_kind == "feet"
		if pitch.dribbling(1) and me.sig_buff > 0.0:
			fastest = maxf(fastest, (me.pos.x - was) / Rules.DT)
	t.check(not feet, "with Parry held the Scurry never takes it to her feet")
	# (Her Scurry's ghost pass jostles a held ball loose as she sets off, and a
	# ball rolling at Scurry pace is too fast for a held Parry: no fast glue.)
	t.check(fastest < me.stat("speed") * Rules.GONG_DRIBBLE_HOLD_MOVE_MULT + 0.05,
		"any held dribble while scurrying is at the held-dribble speed (%.2f m/s at most)" % fastest)
	t.done()


## Dribbled into the mouth of the gong, the ball scores.
func test_a_held_dribble_into_the_gong_scores() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(Rules.GONG_FIELD_HALF.x - 5.0, 0, 0), Vector3(-12, 0, 8)], ["tiger", "tiger"], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - 3.9, 0, 0)
	for tick in 90:
		s.step({1: _walk(Vector2.RIGHT, true)})
		if int(pitch.score[0]) > 0:
			break
	t.check(int(pitch.score[0]) == 1, "walked in, it scores")
	t.done()


## Running with the ball loose, a held press plants the fighter for its Parry
## window, then takes the ball back to its feet: any weight class.
func test_a_held_press_takes_the_ball_from_a_running_dribble() -> void:
	for animal: String in ["tiger", "rabbit", "panda"]:
		var s := _dribble_sim(animal)
		var pitch := s.hazard as GongGolf
		var me: Fighter = s.fighters[1]
		for tick in 20:
			s.step({1: _walk(Vector2.RIGHT, false)})
		var taken := -1
		for tick in 20:
			s.step({1: _walk(Vector2.RIGHT, true)})
			if taken < 0 and pitch.dribbling(1):
				taken = tick
		t.check(taken >= 0 and taken * Rules.DT <= me.parry_window() + 0.1,
			"the %s takes it as its Parry window ends (tick %d)" % [animal, taken])
		t.check(pitch.dribbling(1) and pitch.ball.pos.x > me.pos.x, "and runs on with it at its feet")
	t.done()
