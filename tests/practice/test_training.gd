extends RefCounted
## Training (ADR 0012): the practice Round that never ends, respawns after a
## Ring-out, the training Room and its dummy. Run by tests/test_rules.gd.

var t: RuleTests


## A practice Round already fighting, fighters 1 and 2 at the given spots.
func practice_fight(p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := t.fight(p1, p2)
	sim.practice = true
	return sim


## A training Room with one person (id 5) on the dojo, pinned so it never varies.
func training_room(mode: String) -> Room:
	var room := Room.new("TEST")
	room._rng.seed = 11
	room.add_player(5, "Ana", "tiger")
	return room if room.set_training(mode) == "" else null


func dummy_of(room: Room) -> int:
	for id: int in room.players:
		if room.is_bot(id):
			return id
	return 0


func test_practice_ringout_respawns_fresh() -> void:
	print("training: a fighter rung out stands again on its spawn spot, fresh, and the Round goes on")
	var sim := practice_fight(Vector3(8.5, 0, 0), Vector3(-3, 0, 0))
	var spawn := Vector3(Rules.SPAWN_RADIUS, 0, 0)  # fighter 1 is first: angle 0
	(sim.fighters[1] as Fighter).balance = 10.0
	(sim.fighters[1] as Fighter).sig_cooldown = 5.0
	for i in 120:
		sim.step({1: t.frame(Vector2(1, 0))})
		if sim.ringout_times.has(1):
			break
	t.check(sim.ringout_times.has(1), "the Ring-out is recorded")
	var respawned := false
	for i in int((Rules.PRACTICE_RESPAWN_TIME + 0.5) * Rules.TICK_RATE):
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "respawn" and int(ev["id"]) == 1:
				respawned = true
	var f: Fighter = sim.fighters[1]
	t.check(respawned, "a respawn event for it")
	t.check(f.is_in() and f.state == Fighter.State.NORMAL, "it is back in the Round")
	t.check(f.pos.distance_to(spawn) < 0.01, "on its spawn spot")
	t.check(is_equal_approx(f.balance, Rules.BALANCE_MAX) and f.sig_cooldown == 0.0, "at full Balance, Signature ready")
	t.check(f.animal == "panda" and f.id == 1, "the same fighter")
	t.check(sim.fighters.keys() == [1, 2], "the fighters keep their order")
	t.check(not sim.ringout_times.has(1), "its Ring-out is forgotten")
	t.check(sim.phase == RoundSim.Phase.FIGHT and sim.winner == RoundSim.NO_WINNER, "nobody won: the Round goes on")
	t.done()


func test_practice_respawn_waits() -> void:
	print("training: the respawn comes PRACTICE_RESPAWN_TIME after the Ring-out, not before")
	var sim := practice_fight(Vector3(8.9, 0, 0), Vector3(-3, 0, 0))
	var at := -1.0
	for i in 60:
		if at >= 0.0:
			break
		sim.step({1: t.frame(Vector2(1, 0))})
		if sim.ringout_times.has(1):
			at = sim.fight_time
	t.check(at >= 0.0, "it rang out")
	var back_at := -1.0
	for i in int(3.0 * Rules.TICK_RATE):
		sim.step({})
		if back_at < 0.0 and (sim.fighters[1] as Fighter).is_in():
			back_at = sim.fight_time
	t.check(back_at > 0.0 and absf(back_at - at - Rules.PRACTICE_RESPAWN_TIME) < Rules.DT * 1.5,
		"back %.2f s after the Ring-out" % (back_at - at))
	t.done()


func test_practice_has_no_sudden_death_or_end() -> void:
	print("training: no Sudden death, and both fighters out at once is no Draw")
	var sim := practice_fight(Vector3(8.5, 0, 0), Vector3(-8.5, 0, 0))
	for i in 30:
		sim.step({1: t.frame(Vector2(1, 0)), 2: t.frame(Vector2(-1, 0))})
	t.check(sim.phase == RoundSim.Phase.FIGHT and not sim.is_draw, "both out together: no Draw")
	sim.fight_time = Rules.SUDDEN_DEATH_AT + 10.0
	for i in 60:
		sim.step({})
	t.check(not sim.sudden_death and is_equal_approx(sim.arena_radius, Rules.ARENA_RADIUS),
		"past SUDDEN_DEATH_AT the Arena keeps its size")
	t.check((sim.fighters[1] as Fighter).is_in() and (sim.fighters[2] as Fighter).is_in(), "both stood again")
	t.done()


func test_practice_eliminated_stays_out() -> void:
	print("training: a fighter whose player left is not respawned")
	var sim := practice_fight(Vector3(3, 0, 0), Vector3(-3, 0, 0))
	sim.eliminate(2)
	for i in int((Rules.PRACTICE_RESPAWN_TIME + 1.0) * Rules.TICK_RATE):
		sim.step({})
	t.check(not (sim.fighters[2] as Fighter).is_in(), "it stays out")
	t.check(sim.phase == RoundSim.Phase.FIGHT, "and the Round goes on")
	t.done()


func test_normal_round_still_ends() -> void:
	print("training: outside training the last fighter standing still wins")
	var sim := t.fight(Vector3(8.5, 0, 0), Vector3(-3, 0, 0))
	for i in 120:
		sim.step({1: t.frame(Vector2(1, 0))})
	t.check(sim.phase == RoundSim.Phase.OVER and sim.winner == 2, "fighter 2 wins")
	t.done()


func test_training_room_has_one_dummy() -> void:
	print("training: a training Room swaps its bots for one dummy, Twists and Teams off, on the courtyard")
	var room := Room.new("TEST")
	room._rng.seed = 3
	room.add_player(5, "Ana", "tiger")
	room.add_bot()
	room.add_bot()
	room.set_teams(true)
	t.check(room.set_training("swings") == "", "set_training succeeds")
	t.check(room.players.size() == 2 and room.human_count() == 1, "one person and one dummy")
	var d := dummy_of(room)
	t.check(String(room.players[d]["animal"]) == Rules.TRAINING_DUMMY_ANIMAL, "the dummy is Master Bao")
	t.check(not room.twists and not room.teams, "Twists and Teams are off")
	t.check(room.arena_choice == Rules.TRAINING_ARENA, "a random arena choice becomes the courtyard")
	t.check(room.add_bot() != "" and room.remove_bot() != "", "no bots come or go")
	room.set_twists(true)
	room.set_teams(true)
	t.check(not room.twists and not room.teams, "Twists and Teams stay off")
	t.check(room.set_training("fights") == "" and room.players.size() == 2 and room.dummy == "fights",
		"changing the dummy's mode keeps one dummy")
	room.set_arena("zen_garden")
	room.set_training("still")
	t.check(room.arena_choice == "zen_garden", "a chosen arena is kept")
	room.set_training("nonsense")
	t.check(room.dummy == Rules.DUMMY_MODES[0], "an unknown mode is the first one")
	t.done()


func test_training_match_never_ends() -> void:
	print("training: the Match is a practice one and goes on past any Round length")
	var room := training_room("fights")
	t.check(room.start_match() == "" and room.in_match, "it starts")
	t.check(room.session.match_sim.practice and room.sim.practice, "the Match and its Round are practice ones")
	t.check(not room.sim.twists.enabled, "no Twists")
	for i in int((Rules.COUNTDOWN + Rules.SUDDEN_DEATH_AT + 5.0) * Rules.TICK_RATE):
		room.tick()
	t.check(room.in_match and room.session.match_sim.round_number == 1, "still Round 1 of a running Match")
	t.check(not room.sim.sudden_death, "never Sudden death")
	t.done()


func test_still_dummy_stands_still() -> void:
	print("training: the still dummy never moves or swings by itself")
	var room := training_room("still")
	room.start_match()
	var d := dummy_of(room)
	var start := (room.sim.fighters[d] as Fighter).pos
	var swung := false
	for i in int((Rules.COUNTDOWN + 5.0) * Rules.TICK_RATE):
		room.tick()
		for ev: Dictionary in room.session.match_sim.events:
			if String(ev["t"]) == "swing" and int(ev["id"]) == d:
				swung = true
	t.check((room.sim.fighters[d] as Fighter).pos.distance_to(start) < 0.01, "it stays on its spot")
	t.check(not swung, "it never swings")
	t.done()


func test_swinging_dummy_swings_in_reach_only() -> void:
	print("training: the swinging dummy holds its ground and swings slowly at a fighter in reach")
	var brain := BotBrain.new(5)
	brain.mode = "swings"
	var sim := t.fight(Vector3(0, 0, 0), Vector3(6, 0, 0))
	var me: Fighter = sim.fighters[1]
	var far := false
	for i in 60:
		var f := brain.think_in_sim(sim, 1)
		far = far or f.swing or f.move != Vector2.ZERO
		sim.step({1: f})
	t.check(not far, "out of reach: it neither swings nor walks")
	t.check(me.facing.dot(Vector2(1, 0)) > 0.99, "it turns to face the fighter")
	(sim.fighters[2] as Fighter).pos = Vector3(me.stat("reach") - 0.3, 0, 0)
	var swings: Array[float] = []
	var charges: Array[float] = []
	var calm := true
	for i in int(6.0 * Rules.TICK_RATE):
		var f := brain.think_in_sim(sim, 1)
		calm = calm and f.move == Vector2.ZERO and not f.dodge and not f.parry and not f.signature
		sim.step({1: f, 2: t.frame()})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "swing" and int(ev["id"]) == 1:
				swings.append(sim.fight_time)
				charges.append(float(ev["c"]))
		(sim.fighters[2] as Fighter).pos = Vector3(me.stat("reach") - 0.3, 0, 0)  # stays in reach
		(sim.fighters[2] as Fighter).state = Fighter.State.NORMAL
		me.pos = Vector3.ZERO
	t.check(calm, "it never walks, dodges, parries or uses its Signature")
	t.check(swings.size() >= 2, "it swings again and again (%d in 6 s)" % swings.size())
	t.check(swings.size() >= 2 and swings[1] - swings[0] >= Rules.DUMMY_SWING_EVERY,
		"resting at least DUMMY_SWING_EVERY between Swings")
	var held := Rules.DUMMY_SWING_CHARGE / me.stat("charge_time")
	t.check(not charges.is_empty() and absf(charges[0] - held) < 0.1,
		"a held Swing, not a Combo tap (charge %.2f)" % (charges[0] if not charges.is_empty() else -1.0))
	t.done()


## A "shoots" dummy (2) against a fighter (1) held at `at` for `seconds`, its
## inputs `lag` ticks late. Returns the events, each with the time in "at_s".
func shooting(at: Vector3, seconds: float, lag: int, held := true) -> Array:
	var brain := BotBrain.new(5)
	brain.mode = "shoots"
	var sim := practice_fight(at, Vector3(-4, 0, 0))
	var late: Array[InputFrame] = []
	var out: Array = []
	for i in int(seconds * Rules.TICK_RATE):
		late.append(brain.think_in_sim(sim, 2))
		sim.step({2: late.pop_front() if late.size() > lag else t.frame()})
		if held:
			var f: Fighter = sim.fighters[1]
			f.pos = at
			f.state = Fighter.State.NORMAL
			f.balance = Rules.BALANCE_MAX
		for ev: Dictionary in sim.events:
			ev["at_s"] = sim.fight_time
			out.append(ev)
	return out


func test_shooting_dummy_fires_on_a_steady_rhythm() -> void:
	print("training: the shooting dummy fires its projectile, and only that, on a steady rhythm, however late its inputs")
	for lag: int in [0, Rules.NET_INPUT_DELAY, Rules.NET_INPUT_DELAY_MAX]:
		var evs := shooting(Vector3(2, 0, 0), 12.0, lag)
		var casts: Array[float] = []
		var others := 0
		var hits := 0
		for ev: Dictionary in evs:
			if String(ev["t"]) == "projectile_cast":
				t.check(int(ev["id"]) == 2, "the cast says who fired")
				casts.append(float(ev["at_s"]))
			elif String(ev["t"]) in ["swing", "combo", "sig", "flash_cut"]:
				others += 1
			elif String(ev["t"]) == "hit" and int(ev["by"]) == 2:
				hits += 1
		t.check(casts.size() >= 4 and others == 0, "%d ticks late: %d projectiles, nothing else (%d)" % [lag, casts.size(), others])
		t.check(hits >= casts.size() - 1, "they reach a fighter who stands there (%d of %d)" % [hits, casts.size()])
		var steady := true
		for i in range(1, casts.size()):
			var gap := casts[i] - casts[i - 1]
			steady = steady and gap >= Rules.DUMMY_SHOT_EVERY and absf(gap - (casts[1] - casts[0])) < 0.1
		t.check(steady, "at least DUMMY_SHOT_EVERY apart, always the same beat")
	t.done()


func test_shooting_dummy_walks_into_range() -> void:
	print("training: the shooting dummy comes near enough to a fighter across the Arena, then fires")
	var fired := false
	var hit := false
	for ev: Dictionary in shooting(Vector3(8, 0, 0), 6.0, Rules.NET_INPUT_DELAY):
		fired = fired or String(ev["t"]) == "projectile_cast"
		hit = hit or (String(ev["t"]) == "hit" and int(ev["to"]) == 1)
	t.check(fired and hit, "its projectile reaches a fighter 12 m away at the start")
	t.done()


func test_shooting_dummy_takes_its_own_shot_back() -> void:
	print("training: a projectile sent back at the shooting dummy hits it")
	var brain := BotBrain.new(5)
	brain.mode = "shoots"
	var sim := practice_fight(Vector3(2, 0, 0), Vector3(-4, 0, 0))
	var returned := 0
	var took := false
	for i in 6 * Rules.TICK_RATE:
		var near := false
		for shot: Dictionary in sim.projectiles:
			near = near or (int(shot["owner"]) == 2 and (shot["pos"] as Vector2).x > -0.5)
		sim.step({1: t.frame(Vector2.ZERO, Vector2(-1, 0), false, false, near), 2: brain.think_in_sim(sim, 2)})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "projectile_parry":
				t.check(int(ev["by"]) == 1, "only the player Parries")
				returned += 1
			took = took or (String(ev["t"]) == "hit" and int(ev["by"]) == 1 and int(ev["to"]) == 2)
	t.check(returned >= 1 and took, "sent back %d times, and it lands" % returned)
	t.done()


func test_practice_rollback_is_deterministic() -> void:
	print("training: a practice Match restored mid-respawn plays on to the same state")
	var entries := [{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}]
	var a := MatchSim.new()
	a.setup(entries, "dojo", true, false, 9, true)
	t.check(a.practice and not a.twists_on, "practice turns Twists off")
	var inputs: Array[Dictionary] = []
	for i in 700:
		# Fighter 1 walks off the edge and back again and again; 2 swings now and then.
		var f1 := t.frame(Vector2(1, 0) if (i / 90) % 2 == 0 else Vector2(-1, 0))
		var f2 := t.frame(Vector2.ZERO, Vector2(1, 0), i % 50 < 20)
		inputs.append({1: f1, 2: f2})
	var respawns := 0
	var saved: Array = []
	for i in 700:
		if i == 350:
			saved = SimState.capture(a)
		a.step(inputs[i])
		for ev: Dictionary in a.events:
			if String(ev["t"]) == "respawn":
				respawns += 1
	t.check(respawns >= 1, "the run respawns someone (%d)" % respawns)
	var b := SimState.restore(saved) as MatchSim
	for i in range(350, 700):
		b.step(inputs[i])
	t.check(SimState.checksum(SimState.capture(a)) == SimState.checksum(SimState.capture(b)), "same checksum")
	t.done()
