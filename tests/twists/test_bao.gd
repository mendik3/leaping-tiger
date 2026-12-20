extends RefCounted
## Hot Bao (Twist "bao", docs/twist-hot-bao.md): a steaming bun lands on the
## Fighter with the most Balance; any strike its holder lands passes it on;
## whoever holds it when the fuse runs out is Stunned. Run by
## tests/test_rules.gd.

var t: RuleTests

const SPOTS := [Vector3(0, 0, 0), Vector3(0, 0, -1.5), Vector3(4, 0, 4)]


## A Round in the FIGHT phase with a fighter of each animal (ids 1..) at the
## spots given (SPOTS by default), on teams if given, Twists on but none due.
func _round(animals: Array = ["panda", "panda", "panda"], spots: Array = SPOTS, teams: Array = []) -> RoundSim:
	var sim := RoundSim.new()
	var entries: Array = []
	for i in animals.size():
		entries.append({"id": i + 1, "animal": animals[i], "team": int(teams[i]) if not teams.is_empty() else Rules.NO_TEAM})
	sim.setup(entries)
	for i in animals.size():
		(sim.fighters[i + 1] as Fighter).pos = spots[i]
	sim.phase = RoundSim.Phase.FIGHT
	sim.twists.enabled = true
	sim.twists.next_at = 1000.0
	sim.twists.seed_with(7)
	return sim


## The Hot Bao begun with holder already holding it and the fuse lit (the
## warning skipped).
func _light(sim: RoundSim, holder: int) -> void:
	sim.twists.begin(sim, "bao")
	sim.twists.bao_holder = holder
	sim.twists.bao_phase = Twists.BaoPhase.FUSE
	sim.twists.bao_wait = 0.0


## Every fighter back on its feet, still, at its spot.
func _calm(sim: RoundSim, spots: Array = SPOTS) -> void:
	for i in sim.fighters.size():
		var f: Fighter = sim.fighters[i + 1]
		f.state = Fighter.State.NORMAL
		f.vel = Vector3.ZERO
		f.pos = spots[i]
		f.balance = Rules.BALANCE_MAX


## A strike from a onto b as RoundSim lands one (a small Swing's numbers).
func _tag(sim: RoundSim, a: int, b: int) -> String:
	var fa: Fighter = sim.fighters[a]
	var fb: Fighter = sim.fighters[b]
	var d := Vector2(fb.pos.x - fa.pos.x, fb.pos.z - fa.pos.z)
	return sim._strike(fa, fb, d if d.length() > 0.01 else Vector2(0, -1), 0.2, 1.0, 1.0, 1.0, false)


static func _of(events: Array, k: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "twist_fx" and String(e["k"]) == k)


## Steps with fighter 1 charging a Swing toward aim for hold ticks, then
## letting go (others idle); fighter 2's inputs from p2 (tick -> InputFrame).
func _swing(sim: RoundSim, hold: int, aim: Vector2, p2 := Callable()) -> Array:
	var seen: Array = []
	for i in hold + 1:
		var inputs := {1: t.frame(Vector2.ZERO, aim, i < hold)}
		if p2.is_valid():
			inputs[2] = p2.call(i)
		sim.step(inputs)
		seen.append_array(sim.events)
	return seen


func test_numbers_fit_the_run() -> void:
	print("hot bao: its entry caps a run at least as long as warning, fuse and aftermath")
	t.check(Rules.TWISTS.has("bao") and String(Rules.TWISTS["bao"]["title"]) == "Hot Bao", "listed as the Hot Bao")
	t.check(float(Rules.TWISTS["bao"]["time"]) >= Rules.BAO_WARN + Rules.BAO_FUSE + Rules.BAO_AFTER - 0.001,
		"time %.1f covers %.1f + %.1f + %.1f" % [float(Rules.TWISTS["bao"]["time"]), Rules.BAO_WARN, Rules.BAO_FUSE, Rules.BAO_AFTER])
	t.done()


func test_first_holder_has_the_most_balance() -> void:
	print("hot bao: the bun drops on the Fighter with the most Balance; a tie goes to the seeded RNG")
	var sim := _round()
	(sim.fighters[1] as Fighter).balance = 50.0
	(sim.fighters[2] as Fighter).balance = 80.0
	(sim.fighters[3] as Fighter).balance = 60.0
	sim.twists.begin(sim, "bao")
	t.check(sim.twists.bao_holder == 2 and sim.twists.bao_phase == Twists.BaoPhase.WARN, "fighter 2 (80) gets it, falling")
	t.check(_of(sim.events, "bao_drop").size() == 1 and int(_of(sim.events, "bao_drop")[0]["id"]) == 2, "bao_drop names it")
	# Nothing passes during the warning; it lands after BAO_WARN.
	var landed_at := -1
	for i in int(Rules.BAO_WARN * Rules.TICK_RATE) + 3:
		sim.step({})
		if landed_at < 0 and not _of(sim.events, "bao_land").is_empty():
			landed_at = i + 1
	t.check(absi(landed_at - int(round(Rules.BAO_WARN * Rules.TICK_RATE))) <= 1 and sim.twists.bao_phase == Twists.BaoPhase.FUSE,
		"it lands and the fuse starts after the warning (tick %d)" % landed_at)
	# A three-way tie: the same seed always picks the same, other seeds others.
	var picks := {}
	var same := true
	for s in 12:
		var a := _round()
		var b := _round()
		a.twists.seed_with(100 + s)
		b.twists.seed_with(100 + s)
		a.twists.begin(a, "bao")
		b.twists.begin(b, "bao")
		same = same and a.twists.bao_holder == b.twists.bao_holder
		picks[a.twists.bao_holder] = true
	t.check(same, "the same seed picks the same Fighter")
	t.check(picks.size() >= 2, "other seeds pick others (%s)" % str(picks.keys()))
	t.done()


func test_a_landed_swing_passes_it() -> void:
	print("hot bao: a Swing its holder lands passes the bun to the Fighter struck")
	var sim := _round()
	_light(sim, 1)
	var seen := _swing(sim, 10, Vector2(0, -1))
	var passes := _of(seen, "bao_pass")
	t.check(sim.twists.bao_holder == 2, "fighter 2 holds it now")
	t.check(passes.size() == 1 and int(passes[0]["from"]) == 1 and int(passes[0]["id"]) == 2, "one bao_pass, 1 to 2")
	t.check(sim.twists.bao_from == 1 and sim.twists.bao_lock > 0.0, "bao_from 1, pass lock on")
	t.done()


func test_parried_strike_does_not_pass() -> void:
	print("hot bao: a Parried strike never landed, so the bun stays; the turn-back passes nothing either way")
	for holder in [1, 2]:
		var sim := _round()
		_light(sim, holder)
		var seen := _swing(sim, 12, Vector2(0, -1),
			func(i: int) -> InputFrame: return t.frame(Vector2.ZERO, Vector2.ZERO, false, false, i >= 10))
		var parried := seen.any(func(e: Dictionary) -> bool: return String(e["t"]) == "parry")
		t.check(parried and sim.twists.bao_holder == holder and _of(seen, "bao_pass").is_empty(),
			"parried, and fighter %d still holds it" % holder)
	t.done()


func test_dodged_whiffed_shoved_or_teammate_strikes_do_not_pass() -> void:
	print("hot bao: a Dodged strike, a whiff, a Shockwave and a strike on a teammate pass nothing")
	# Dodged: the target is mid-Dodge as the Swing lands.
	var sim := _round()
	_light(sim, 1)
	var seen := _swing(sim, 10, Vector2(0, -1), func(i: int) -> InputFrame:
		if i == 10:
			var d: Fighter = sim.fighters[2]
			d.state = Fighter.State.DODGE
			d.state_time = 0.0
			d.vel = Vector3.ZERO
		return InputFrame.new())
	t.check(sim.twists.bao_holder == 1 and _of(seen, "bao_pass").is_empty(), "dodged: it stays with the holder")
	# A whiff: nobody in reach.
	sim = _round(["panda", "panda", "panda"], [Vector3.ZERO, Vector3(0, 0, -5), Vector3(4, 0, 4)])
	_light(sim, 1)
	_swing(sim, 10, Vector2(0, -1))
	t.check(sim.twists.bao_holder == 1, "a whiff: it stays")
	# A Shockwave shoves but is not a strike.
	sim = _round(["panda", "panda", "panda"], [Vector3.ZERO, Vector3(0, 0, -2), Vector3(5, 0, 5)])
	_light(sim, 1)
	sim._shockwave(sim.fighters[1], Rules.shockwave("bear"), {})
	t.check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK and sim.twists.bao_holder == 1,
		"a Shockwave shoves fighter 2, the bun stays")
	# A teammate is never struck, so never passed it.
	sim = _round(["panda", "panda", "panda"], SPOTS, [0, 0, 1])
	_light(sim, 1)
	_swing(sim, 10, Vector2(0, -1))
	t.check((sim.fighters[2] as Fighter).state == Fighter.State.NORMAL and sim.twists.bao_holder == 1,
		"a teammate in reach is spared and does not take it")
	t.done()


func test_a_strike_on_armor_passes() -> void:
	print("hot bao: a strike that lands on Armor still landed, so it passes")
	var sim := _round(["panda", "kangaroo", "panda"])
	_light(sim, 1)
	var k: Fighter = sim.fighters[2]
	k.state = Fighter.State.SIGNATURE
	k.state_time = 0.3
	t.check(k.is_armored() and not k.is_untouchable(), "the kangaroo is in its Armor")
	t.check(_tag(sim, 1, 2) == RoundSim.STRUCK and k.state == Fighter.State.SIGNATURE, "struck, and it carries on")
	t.check(sim.twists.bao_holder == 2, "the bun passed onto it")
	t.done()


func test_pass_lock_and_one_result_a_tick() -> void:
	print("hot bao: the pass lock stops it bouncing straight back; two landed strikes in a tick give one result")
	var sim := _round()
	_light(sim, 1)
	_tag(sim, 1, 2)
	t.check(sim.twists.bao_holder == 2, "1 tags 2")
	_tag(sim, 2, 1)
	t.check(sim.twists.bao_holder == 2, "2's strike straight back, inside the lock: it stays with 2")
	_calm(sim)
	for i in int(ceil(Rules.BAO_PASS_LOCK * Rules.TICK_RATE)) - 2:
		sim.step({})
	_calm(sim)
	_tag(sim, 2, 1)
	t.check(sim.twists.bao_holder == 2, "still locked a tick or two before BAO_PASS_LOCK")
	for i in 3:
		sim.step({})
	_calm(sim)
	_tag(sim, 2, 1)
	t.check(sim.twists.bao_holder == 1, "after the lock, 2 tags 1 back")
	# A spin that lands on 2 and 3 in the same tick: the first in strike order
	# takes it, every time.
	var spots := [Vector3.ZERO, Vector3(0, 0, -1.5), Vector3(0, 0, 1.5)]
	var got: Array[int] = []
	for run in 2:
		var s := _round(["panda", "panda", "panda"], spots)
		_light(s, 1)
		var hold := int(ceil((s.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
		var seen := _swing(s, hold, Vector2(0, -1))
		var hits := seen.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "hit" and int(e["by"]) == 1)
		t.check(hits.size() == 2, "run %d: the spin lands on both (%d hits)" % [run, hits.size()])
		t.check(_of(seen, "bao_pass").size() == 1, "run %d: one pass" % run)
		got.append(s.twists.bao_holder)
	t.check(got[0] == 2 and got[1] == 2, "fighter 2, first in strike order, takes it both times (%s)" % str(got))
	t.done()


func test_fuse_runs_out_and_stuns_only_the_holder() -> void:
	print("hot bao: passes never reset the fuse; at 0 its holder alone is Stunned, with no knockback or drain")
	var sim := _round()
	_light(sim, 1)
	for i in 60:
		sim.step({})
	var before := sim.twists.bao_fuse
	_tag(sim, 1, 2)
	_calm(sim)
	sim.step({})
	t.check(sim.twists.bao_holder == 2 and absf(sim.twists.bao_fuse - (before - Rules.DT)) < 0.0001,
		"the pass did not reset the fuse (%.3f -> %.3f)" % [before, sim.twists.bao_fuse])
	var blast: Array = []
	var ticks := 61
	var h: Fighter = sim.fighters[2]
	var pos_before := Vector3.ZERO
	while blast.is_empty() and ticks < int((Rules.BAO_FUSE + 1.0) * Rules.TICK_RATE):
		_calm(sim)
		pos_before = h.pos
		sim.step({})
		ticks += 1
		blast = _of(sim.events, "bao_blast")
	t.check(blast.size() == 1 and int(blast[0]["id"]) == 2, "bao_blast on fighter 2")
	t.check(absi(ticks - int(round(Rules.BAO_FUSE * Rules.TICK_RATE))) <= 1,
		"BAO_FUSE after it landed (tick %d)" % ticks)
	t.check(is_equal_approx(h.stun_left, Rules.BAO_STUN) and h.is_stunned(), "the holder is Stunned for BAO_STUN")
	t.check(h.balance == Rules.BALANCE_MAX and h.state == Fighter.State.NORMAL and h.pos.is_equal_approx(pos_before),
		"no Balance drained, no knockback")
	t.check((sim.fighters[1] as Fighter).stun_left == 0.0 and (sim.fighters[3] as Fighter).stun_left == 0.0,
		"nobody else is touched")
	t.check(sim.twists.bao_holder == -1 and sim.twists.bao_from == 2 and sim.twists.bao_phase == Twists.BaoPhase.AFTER,
		"the bun is gone; the aftermath lingers where it went off")
	for i in int(Rules.BAO_AFTER * Rules.TICK_RATE) + 2:
		sim.step({})
	t.check(sim.twists.kind == "", "the Twist ends after BAO_AFTER")
	t.check(h.is_stunned(), "the Stun outlasts the Twist")
	t.done()


func test_stunned_fighter_cannot_act_but_is_struck() -> void:
	print("hot bao: a Stunned Fighter can't walk, Swing, Parry, Dodge or use its Signature, and is struck as normal")
	var f := t.animal_fighter("tiger", Vector3.ZERO)
	f.step(t.frame(Vector2.ZERO, Vector2(0, -1), true), Rules.DT, 100.0)
	t.check(f.state == Fighter.State.CHARGING, "charging a Swing")
	f.stun(Rules.BAO_STUN)
	t.check(f.state == Fighter.State.NORMAL and f.charge == 0.0, "the Stun drops the charge")
	var at := f.pos
	var acted := false
	for i in 10:
		f.step(t.frame(Vector2(1, 0), Vector2(1, 0), i % 2 == 0, i == 3, i == 5, i == 7), Rules.DT, 100.0)
		acted = acted or f.state != Fighter.State.NORMAL or f.released_swing >= 0.0
	t.check(not acted and f.pos.is_equal_approx(at), "no walk, Swing, Dodge, Parry or Signature")
	t.check(f.facing.is_equal_approx(Vector2(0, -1)), "it doesn't even turn")
	# Holding Swing through the end of the Stun doesn't fire it.
	for i in int(Rules.BAO_STUN * Rules.TICK_RATE):
		f.step(t.frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
	t.check(f.stun_left == 0.0 and f.state == Fighter.State.NORMAL, "the Stun is over; the held Swing didn't start")
	f.step(t.frame(Vector2(1, 0)), Rules.DT, 100.0)
	t.check(f.pos.x > at.x, "it walks again")
	# Struck while Stunned, as normal.
	var sim := _round()
	var s: Fighter = sim.fighters[2]
	s.stun(Rules.BAO_STUN)
	var plain := _round()
	_swing(sim, 10, Vector2(0, -1))
	_swing(plain, 10, Vector2(0, -1))
	var p: Fighter = plain.fighters[2]
	t.check(s.state == Fighter.State.KNOCKBACK and is_equal_approx(s.balance, p.balance) and s.vel.is_equal_approx(p.vel),
		"knocked back and drained like anyone")
	t.done()


func test_stun_waits_through_a_rooted_signature() -> void:
	print("hot bao: the blast doesn't cut a rooted or untouchable part short; the Stun starts when it ends")
	var c := t.sig_fighter("crane", 0.1)
	t.check(c.is_rooted() and c.state == Fighter.State.SIGNATURE, "the crane is in its Lotus Dance")
	c.stun(Rules.BAO_STUN)
	t.check(c.state == Fighter.State.SIGNATURE and not c.is_stunned(), "still dancing, the Stun waits")
	var n := 0
	while c.state == Fighter.State.SIGNATURE and n < 600:
		c.step(t.frame(), Rules.DT, 100.0)
		n += 1
	t.check(c.stun_left > Rules.BAO_STUN - 2.0 * Rules.DT and c.is_stunned(), "the dance over, the whole Stun holds (%.2f s)" % c.stun_left)
	# A Signature that is neither: the blast ends it.
	var k := t.sig_fighter("kangaroo", 0.3)
	k.stun(Rules.BAO_STUN)
	t.check(k.state == Fighter.State.NORMAL and k.is_stunned(), "the kangaroo's flurry ends, Stunned")
	t.done()


func test_holder_rung_out_hops_or_ends() -> void:
	print("hot bao: a holder rung out passes it to the most Balance, fuse running on; with nobody left it ends quietly")
	var sim := _round()
	_light(sim, 1)
	(sim.fighters[2] as Fighter).balance = 40.0
	(sim.fighters[3] as Fighter).balance = 90.0
	var ledge: Fighter = sim.fighters[1]
	ledge.state = Fighter.State.LEDGE
	sim.step({})
	t.check(sim.twists.bao_holder == 1, "hanging on the ledge, it keeps it")
	ledge.state = Fighter.State.FALLING  # off the edge for good: a Ring-out
	ledge.pos = Vector3(20, -1, 0)
	var fuse := sim.twists.bao_fuse
	sim.step({})
	var hop := _of(sim.events, "bao_hop")
	t.check(sim.twists.bao_holder == 3 and hop.size() == 1 and int(hop[0]["from"]) == 1 and int(hop[0]["id"]) == 3,
		"it hops to fighter 3 (90 Balance)")
	t.check(absf(sim.twists.bao_fuse - (fuse - Rules.DT)) < 0.0001 and is_equal_approx(sim.twists.bao_lock, Rules.BAO_PASS_LOCK),
		"the fuse runs on, under the pass lock")
	(sim.fighters[2] as Fighter).state = Fighter.State.OUT
	(sim.fighters[3] as Fighter).state = Fighter.State.OUT
	sim.step({})
	t.check(sim.twists.kind == "" and _of(sim.events, "bao_blast").is_empty(), "nobody left: it ends, no blast")
	t.done()


func test_not_picked_in_gongball_or_golf_fu() -> void:
	print("hot bao: never picked in Gongball or Golf-Fu")
	var entries := [{"id": 1, "animal": "panda", "team": 0}, {"id": 2, "animal": "panda", "team": 1}]
	for arena: String in [Rules.MODE_GONG_GOLF, String(Rules.GOLF_FU_COURSES.keys()[0])]:
		var sim := RoundSim.new()
		sim.setup(entries, arena)
		sim.phase = RoundSim.Phase.FIGHT
		sim.twists.enabled = true
		sim.twists.only = "bao"
		sim.twists._start(sim)
		t.check(sim.twists.kind == "" and sim.twists.history.is_empty(), "%s: no Hot Bao" % arena)
	var plain := _round()
	plain.twists.only = "bao"
	plain.twists._start(plain)
	t.check(plain.twists.kind == "bao", "a plain Arena runs it")
	var m := MatchSim.new()
	m.setup(entries, Rules.RANDOM_ARENA, true, true, 5, false, 1, true)
	t.check(not m.twists_on, "Gongball has no Twists at all")
	t.done()


func test_demo_twist_runs_it() -> void:
	print("hot bao: --twist bao makes every Twist the Hot Bao, the first early")
	var m := MatchSim.new()
	m.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], Rules.DEFAULT_ARENA, true, false, 9)
	m.use_demo_twist("bao")
	var began := false
	for i in int((Rules.COUNTDOWN + Rules.DEMO_TWIST_FIRST + 6.0) * Rules.TICK_RATE):
		m.step({})
		began = began or m.sim.twists.kind == "bao"
		if began:
			break
	t.check(began, "the Hot Bao runs")
	t.done()


func test_sync_round_trip() -> void:
	print("hot bao: its state survives the snapshot")
	var a := Twists.new()
	a.kind = "bao"
	a.bao_holder = 3
	a.bao_from = 1
	a.bao_phase = Twists.BaoPhase.FUSE
	a.bao_fuse = 1.5
	a.bao_lock = 0.2
	var b := Twists.new()
	b.apply_array(a.to_array())
	t.check(b.kind == "bao" and b.bao_holder == 3 and b.bao_from == 1 and b.bao_phase == Twists.BaoPhase.FUSE
		and is_equal_approx(b.bao_fuse, 1.5) and is_equal_approx(b.bao_lock, 0.2), "holder, passer, phase, fuse and lock")
	t.check(b.bao_panic() and is_equal_approx(b.bao_progress(), 1.0 - 1.5 / Rules.BAO_FUSE), "panic and fuse progress")
	var f := t.animal_fighter("tiger", Vector3.ZERO)
	f.stun_left = 0.7
	var g := Fighter.new()
	g.apply_array(f.to_array())
	t.check(is_equal_approx(g.stun_left, 0.7), "a Fighter's Stun is in its snapshot")
	t.done()


func test_bots_chase_and_flee() -> void:
	print("hot bao: the holder bot goes in to tag; the others steer away from it")
	var sim := _round(["panda", "panda", "panda"], [Vector3(0, 0, 0), Vector3(0, 0, -4), Vector3(4, 0, 4)])
	_light(sim, 1)
	sim.twists._bao_mark(sim)
	var holder := BotBrain.new(11)
	var other := BotBrain.new(12)
	var passed_at := -1
	for i in int(5.0 * Rules.TICK_RATE):
		sim.step({1: holder.think_in_sim(sim, 1)})
		if sim.twists.bao_holder != 1:
			passed_at = i
			break
	t.check(passed_at >= 0, "the holder bot chases a standing Fighter down and tags it (tick %d)" % passed_at)
	sim.twists.bao_holder = 1
	sim.twists.bao_at = Vector2.ZERO
	var away := sim.twists.bot_avoid(Vector2(-1.5, 0), sim.arena_radius)
	t.check(away.x < 0.0, "fighter 3 next to the holder is steered away (%s)" % str(away))
	t.check(sim.twists.bot_avoid(Vector2(-6, 0), sim.arena_radius) == Vector2.ZERO, "far off, no steer")
	other.think_in_sim(sim, 3)
	t.done()


func test_a_bot_holds_it_like_anyone() -> void:
	print("hot bao: bots have negative ids, and a bot holding the bun still holds it")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda", "team": Rules.NO_TEAM},
		{"id": -1001, "animal": "panda", "team": Rules.NO_TEAM}])
	var you: Fighter = sim.fighters[1]
	var bot: Fighter = sim.fighters[-1001]
	you.pos = Vector3(4, 0, 4)
	bot.pos = Vector3(0, 0, 0)
	you.balance = Rules.BALANCE_MAX - 10.0
	sim.phase = RoundSim.Phase.FIGHT
	sim.twists.enabled = true
	sim.twists.next_at = 1000.0
	sim.twists.seed_with(7)
	sim.twists.begin(sim, "bao")
	var blast: Array = []
	var ticks := 0
	var mid := false
	while blast.is_empty() and ticks < int((Rules.BAO_WARN + Rules.BAO_FUSE + 1.0) * Rules.TICK_RATE):
		you.pos = Vector3(4, 0, 4)
		you.vel = Vector3.ZERO
		bot.pos = Vector3.ZERO
		bot.vel = Vector3.ZERO
		sim.step({})
		ticks += 1
		if sim.twists.bao_phase == Twists.BaoPhase.FUSE and sim.twists.bao_progress() > 0.5:
			mid = mid or (sim.twists.kind == "bao" and sim.twists.bao_holder == -1001 and sim.twists.bao_holding(-1001))
		blast = _of(sim.events, "bao_blast")
	t.check(mid, "mid-fuse the bot (id -1001) still holds the bun")
	t.check(blast.size() == 1 and int(blast[0]["id"]) == -1001, "the bun goes off on the bot")
	t.check(bot.is_stunned() and not you.is_stunned(), "the bot alone is Stunned")
	t.done()
