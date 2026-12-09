extends RefCounted

const Kit := preload("res://tests/hazards/wake_kit.gd")
var t: RuleTests


func test_a_charged_swing_scores_on_the_other_gong() -> void:
	var room := Room.new("GOLF")
	room.add_player(1, "Red", "panda")
	room.add_player(2, "Jade", "tiger")
	room.set_mode(Rules.MODE_GONG_GOLF)
	t.check(room.start_match().is_empty(), "Gong Golf starts from the Room")
	var match_sim := room.session.match_sim
	var s := match_sim.sim
	var pitch := s.hazard as GongGolf
	t.check(pitch != null and s.stocks.is_empty() and not match_sim.twists_on, "Gong Golf uses its dedicated pitch and scoring")
	s.phase = RoundSim.Phase.FIGHT
	var red: Fighter = s.fighters[1]
	red.pos = Vector3(-1.3, 0, 0)
	var charge := Kit.frame(Vector2.ZERO, Vector2.RIGHT)
	charge.swing = true
	for tick in 21:
		match_sim.step({1: charge})
	var saved: Array = SimState.capture(match_sim)
	var copy := SimState.restore(saved) as MatchSim
	var evs: Array = []
	for tick in 180:
		match_sim.step({})
		copy.step({})
		evs.append_array(match_sim.events)
	t.check(Kit.of(evs, "gong_ball_hit").size() == 1, "a released Swing moves the ball")
	t.check(Kit.of(evs, "gong_goal").size() == 1 and int(match_sim.team_wins[0]) == 1,
		"hitting Jade's gong scores exactly one point for Red")
	t.check(match_sim.sim != s and (match_sim.sim.hazard as GongGolf).ball.pos == Vector3.ZERO,
		"the next kickoff starts from center")
	t.check(SimState.checksum(SimState.capture(match_sim)) == SimState.checksum(SimState.capture(copy)),
		"restoring before the Swing reproduces the score and kickoff")
	t.done()


func test_pitch_walls_keep_fighters_in_and_rebound_missed_shots() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(10, 0, 6), Vector3(-4, 0, 0)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	var red: Fighter = s.fighters[1]
	red.launch(Vector3(25.0, 6.0, 20.0))
	pitch.ball.pos = Vector3(Rules.GONG_FIELD_HALF.x - Rules.GONG_BALL_RADIUS - 0.1, 0, 4)
	pitch.ball.vel = Vector3(12, 0, 0)
	s.step({})
	t.check(pitch.ball.vel.x < 0 and Kit.of(s.events, "gong_goal").is_empty(), "a shot wide of the gong rebounds")
	s.fight_time = Rules.SUDDEN_DEATH_AT
	var evs := Kit.run(s, {}, 90)
	t.check(red.is_in() and Kit.of(evs, "ringout").is_empty(), "a hard corner launch stays inside the pitch")
	t.check(not s.sudden_death and s.phase == RoundSim.Phase.FIGHT, "the pitch remains open at the usual Sudden death time")
	t.done()


func test_flash_cut_drives_the_ball_once_per_dash() -> void:
	var s := Kit.sim(Rules.MODE_GONG_GOLF, [Vector3(-3.2, 0, 0.7), Vector3(8, 0, 4)], [], {1: 0, 2: 1})
	var pitch := s.hazard as GongGolf
	var evs := Kit.flash_cut(s, 1, Vector2.RIGHT, 8)
	t.check(Kit.of(evs, "flash_cut").size() == 1, "the fighter used a Flash Cut")
	t.check(Kit.of(evs, "gong_ball_hit").size() == 1, "the swept dash strikes the ball once")
	t.check(pitch.ball.vel.x > Rules.GONG_DRIBBLE_SPEED and is_zero_approx(pitch.ball.vel.z),
		"the ball shoots along the aim of the cut")
	evs = Kit.run(s, {}, 50)
	t.check(Kit.of(evs, "gong_goal").size() == 1 and s.winner_team == 0, "the Flash Cut can score")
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
	t.check((s.hazard as GongGolf).ball.vel.is_zero_approx(), "equal opposing shots cancel in either team order")
	t.done()
