extends RefCounted
## Bot difficulty (docs/bot-difficulty.md): the levels' and personalities'
## tables, the reaction floor, determinism (the same seed gives the same bot
## inputs), no Dodge, Flash Cut or travelling Signature off the Arena, and the
## bots Boss Rush, Golf-Fu, Gongball and Training's dummies use, the same at
## every level. Run by tests/test_rules.gd.

var t: RuleTests

const LEVEL_KEYS := ["react", "jitter", "parry_error", "parry_late", "read", "opening", "bait", "mistake",
	"sig_waste", "heed", "tempo", "aggro", "craft"]
const PERSONA_KEYS := ["aggro", "range", "parry", "dodge", "back", "shoot", "cut", "combo", "patience", "sig"]


## A Brawl MatchSim of these animals (ids 1..), on one arena.
func brawl(animals: Array, arena: String, seed_value: int, twists := false) -> MatchSim:
	var entries: Array = []
	for i in animals.size():
		entries.append({"id": i + 1, "animal": animals[i]})
	var m := MatchSim.new()
	m.setup(entries, arena, twists, false, seed_value, false, 3)
	return m


func leveled(seed_value: int, lvl: String) -> BotBrain:
	var b := BotBrain.new(seed_value)
	b.level = lvl
	return b


func test_level_and_persona_tables() -> void:
	print("bots: every level and every animal has its numbers; an unknown level plays as the default")
	var ok := Rules.BOT_LEVELS.has(Rules.BOT_DEFAULT_LEVEL)
	for lvl: String in Rules.BOT_LEVEL_NAMES:
		var row: Dictionary = Rules.BOT_LEVELS.get(lvl, {})
		for k: String in LEVEL_KEYS:
			ok = ok and row.has(k)
		ok = ok and float(row.get("react", 0.0)) - float(row.get("jitter", 0.0)) >= Rules.BOT_REACT_FLOOR - 0.06
	t.check(ok and Rules.BOT_LEVEL_NAMES.size() == Rules.BOT_LEVELS.size(), "the levels %s are all in BOT_LEVELS" % str(Rules.BOT_LEVEL_NAMES))
	var missing: Array = []
	for animal: String in Rules.ANIMALS:
		var p: Dictionary = Rules.BOT_PERSONAS.get(animal, {})
		for k: String in PERSONA_KEYS:
			if not p.has(k):
				missing.append("%s.%s" % [animal, k])
	t.check(missing.is_empty(), "every animal has a full personality (missing: %s)" % str(missing))
	var b := BotBrain.new(1)
	b.level = "no such level"
	t.check(b._lv() == Rules.BOT_LEVELS[Rules.BOT_DEFAULT_LEVEL], "an unknown level plays as %s" % Rules.BOT_DEFAULT_LEVEL)
	t.done()


## Hard bots fight; every Parry, Dodge or Flash Cut that answers an opponent
## charging near it (counted as tools/balance_sim.gd does) comes no sooner
## than the reaction floor, and some of its Parries fail.
func test_hard_bots_react_no_faster_than_the_floor() -> void:
	print("bots: a Hard bot answers no threat sooner than %.0f ms, and fails some Parries" % (Rules.BOT_REACT_FLOOR * 1000.0))
	var fastest := 1 << 30
	var answers := 0
	var tries := 0
	var landed := 0
	var pairs := [["tiger", "panda"], ["crane", "bear"], ["mouse", "elephant"], ["monkey", "rabbit"]]
	for k in pairs.size():
		var m := brawl(pairs[k], "dojo", 40 + k)
		var brains := {1: leveled(70 + k, "hard"), 2: leveled(80 + k, "hard")}
		var threat_at := {}
		for tick in 60 * Rules.TICK_RATE:
			var before := {}
			var inputs := {}
			for id: int in brains:
				before[id] = (m.sim.fighters[id] as Fighter).state
				inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
			m.step(inputs)
			for ev: Dictionary in m.sim.events:
				if String(ev["t"]) == "parry" and brains.has(int(ev["by"])):
					landed += 1
			for id: int in brains:
				var f: Fighter = m.sim.fighters[id]
				var o: Fighter = m.sim.fighters[3 - id]
				if f.state != int(before[id]) and f.state in [Fighter.State.PARRY, Fighter.State.DODGE, Fighter.State.FLASH_CUT]:
					if f.state == Fighter.State.PARRY:
						tries += 1
					if int(threat_at.get(id, -1)) >= 0:
						fastest = mini(fastest, tick - int(threat_at[id]))
						answers += 1
						threat_at[id] = -1
				var free := f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING
				var live := free and f.is_in() and o.is_in() and o.state == Fighter.State.CHARGING \
					and Vector2(f.pos.x - o.pos.x, f.pos.z - o.pos.z).length() <= o.stat("reach") + f.stat("radius") + Rules.BOT_THREAT_SLACK
				if live and not threat_at.has(id):
					threat_at[id] = tick
				elif not live:
					threat_at.erase(id)
			if m.finished:
				break
	# A threat seen after tick T is first answered on tick T+1: (ticks - 1) ticks of reaction.
	var ms := float(fastest - 1) * Rules.DT * 1000.0
	t.check(answers > 5 and ms >= Rules.BOT_REACT_FLOOR * 1000.0 - 0.01,
		"%d answers, the quickest %.0f ms after the threat showed" % [answers, ms])
	t.check(landed > 0 and landed < tries, "%d of %d Parries landed: some, not all" % [landed, tries])
	t.done()


## Two simulations of the same Match with bots seeded alike give the same
## inputs every tick, at every level (what rollback relies on).
func test_same_seed_same_bot_inputs() -> void:
	print("bots: the same seed gives the same inputs, tick for tick, at every level")
	var same := true
	var pressed := 0
	var arenas: Array = Rules.ARENAS.keys()
	for k in 3:
		var animals := ["tiger", "duck", "rhino", "crane"]
		var arena := String(arenas[(k * 3) % arenas.size()])
		var a := brawl(animals, arena, 300 + k, true)
		var b := brawl(animals, arena, 300 + k, true)
		var ba := {}
		var bb := {}
		for id: int in a.ids():
			var lvl := String(Rules.BOT_LEVEL_NAMES[(id + k) % Rules.BOT_LEVEL_NAMES.size()])
			ba[id] = leveled(id * 13 + k, lvl)
			bb[id] = leveled(id * 13 + k, lvl)
		for tick in 40 * Rules.TICK_RATE:
			var ia := {}
			var ib := {}
			for id: int in a.ids():
				ia[id] = (ba[id] as BotBrain).think_in_sim(a.sim, id).pack()
				ib[id] = (bb[id] as BotBrain).think_in_sim(b.sim, id).pack()
				if int(ia[id]) != int(ib[id]):
					same = false
				elif InputFrame.unpack(int(ia[id])).parry:
					pressed += 1
			a.step(_frames(ia))
			b.step(_frames(ib))
			if a.finished:
				break
	t.check(same and pressed > 0, "identical inputs on two simulations (%d Parry presses among them)" % pressed)
	t.done()


## Long bot-only fights on every Arena, all levels: no fighter falls off on
## its own (no hit in the last 3 s) within 1.5 s of its own Dodge, Flash Cut
## or Signature.
func test_bots_never_travel_off_the_arena() -> void:
	print("bots: no Dodge, Flash Cut or Signature carries a bot off the Arena, on every Arena")
	var own_falls: Array = []
	var moves := 0
	var arenas: Array = Rules.ARENAS.keys()
	var animals: Array = Rules.ANIMALS.keys()
	for ai in arenas.size():
		for half in 2:
			var picks: Array = []
			for i in 4:
				picks.append(animals[(ai * 5 + half * 7 + i * 3) % animals.size()])
			var m := brawl(picks, String(arenas[ai]), 900 + ai * 2 + half)
			var brains := {}
			for id: int in m.ids():
				brains[id] = leveled(ai * 100 + half * 10 + id, String(Rules.BOT_LEVEL_NAMES[(id + half) % 3]))
			var own_at := {}  # id -> fight_time of its last Dodge, Flash Cut or Signature start
			var hit_at := {}  # id -> fight_time it was last struck
			for tick in 75 * Rules.TICK_RATE:
				var before := {}
				var inputs := {}
				for id: int in m.ids():
					var f: Fighter = m.sim.fighters.get(id)
					before[id] = f.state if f != null else -1
					inputs[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id)
				m.step(inputs)
				var now := m.sim.fight_time
				for ev: Dictionary in m.sim.events:
					var kind := String(ev["t"])
					if kind == "hit" or kind == "parry" or kind == "lotus" or kind == "shove":
						hit_at[int(ev["to"])] = now
					elif kind == "sig":
						own_at[int(ev["id"])] = now
				for id: int in m.ids():
					var f: Fighter = m.sim.fighters.get(id)
					if f == null:
						continue
					if f.state != int(before[id]) and (f.state == Fighter.State.DODGE or f.state == Fighter.State.FLASH_CUT):
						own_at[id] = now
						moves += 1
					if f.just_fell and now - float(hit_at.get(id, -99.0)) > 3.0 and now - float(own_at.get(id, -99.0)) <= 1.5:
						own_falls.append("%s on %s at %.1f s" % [f.animal, arenas[ai], now])
				if m.finished:
					break
	t.check(moves > 100 and own_falls.is_empty(), "%d Dodges and Flash Cuts; falls after its own move: %s" % [moves, str(own_falls)])
	t.done()


## Boss Rush, Gongball and Training's dummies keep the bots they had,
## whatever the level: an Easy and a Hard bot give exactly the same inputs,
## tick for tick. (Not against the frozen bot: these modes' bots go on
## changing in main.) Golf-Fu's bot reads the level for how keen it is to
## fight and how far it shoots (Rules.GOLF_FU_BOT_LEVELS, test_golf_fu_bots).
func test_other_modes_keep_their_bots() -> void:
	print("bots: Boss Rush, Gongball and the dummies play exactly as before the levels")
	var cases: Array = []  # [name, MatchSim, MatchSim, dummy mode]
	for boss: String in Rules.BOSS_ORDER:
		var ma := MatchSim.new()
		var mb := MatchSim.new()
		for m: MatchSim in [ma, mb]:
			m.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "", false, false, 61, false, 3,
				false, false, boss)
		cases.append([boss, ma, mb, "fights"])
	var ma_gong := MatchSim.new()
	var mb_gong := MatchSim.new()
	for m: MatchSim in [ma_gong, mb_gong]:
		m.setup([{"id": 1, "animal": "tiger", "team": 0}, {"id": 2, "animal": "bear", "team": 1}], "", false, true, 62,
			false, 3, true, false)
	cases.append(["gongball", ma_gong, mb_gong, "fights"])
	for dummy: String in Rules.DUMMY_MODES:
		var pair: Array = []
		for k in 2:
			var m := MatchSim.new()
			m.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], "dojo", false, false, 63, true, 3)
			pair.append(m)
		cases.append(["dummy " + dummy, pair[0], pair[1], dummy])
	var differ: Array = []
	for c: Array in cases:
		var ma: MatchSim = c[1]
		var mb: MatchSim = c[2]
		var na := {}
		var nb := {}
		var dummy := String(c[0]).begins_with("dummy")
		for id: int in ma.ids():
			na[id] = BotBrain.new(id * 7 + 5)
			nb[id] = BotBrain.new(id * 7 + 5)
			# A dummy's opponent (fighter 1) is the same Normal bot in both; the dummy is compared.
			if not (dummy and id == 1):
				(na[id] as BotBrain).level = "easy"
				(nb[id] as BotBrain).level = "hard"
			if id == 2:
				(na[id] as BotBrain).mode = String(c[3])
				(nb[id] as BotBrain).mode = String(c[3])
		var ok := true
		for tick in 45 * Rules.TICK_RATE:
			var ia := {}
			var ib := {}
			for id: int in ma.ids():
				ia[id] = (na[id] as BotBrain).think_in_sim(ma.sim, id).pack()
				ib[id] = (nb[id] as BotBrain).think_in_sim(mb.sim, id).pack()
				if int(ia[id]) != int(ib[id]):
					ok = false
			if not ok:
				break
			ma.step(_frames(ia))
			mb.step(_frames(ib))
			if ma.finished:
				break
		if not ok:
			differ.append(c[0])
	t.check(differ.is_empty(), "%d modes, Easy and Hard bots the same (differ: %s)" % [cases.size(), str(differ)])
	t.done()


## In a real match a bot's inputs reach its fighter a tick or more late
## (Room's input delay, a --bot client's ClientLink): its planned Swings still
## charge, its shots still fly and its Flash Cuts still go.
func test_bots_still_charge_with_input_delay() -> void:
	print("bots: with their inputs 1 and 3 ticks late they still charge Swings, shoot and Flash Cut")
	var ok := true
	var report: Array = []
	for lag: int in [Rules.NET_INPUT_DELAY, Rules.NET_INPUT_DELAY_MAX]:
		var charged := 0
		var shots := 0
		var cuts := 0
		var pairs := [["rabbit", "tiger"], ["duck", "monkey"], ["mouse", "crane"]]
		for k in pairs.size():
			var m := brawl(pairs[k], "dojo", 500 + k)
			var brains := {1: leveled(510 + k, "normal"), 2: leveled(520 + k, "hard")}
			var queue: Array = []  # packed inputs waiting to reach the fighters
			for tick in 50 * Rules.TICK_RATE:
				var inp := {}
				for id: int in brains:
					inp[id] = (brains[id] as BotBrain).think_in_sim(m.sim, id).pack()
				queue.append(inp)
				var now: Dictionary = queue.pop_front() if queue.size() > lag else {}
				m.step(_frames(now))
				for ev: Dictionary in m.sim.events:
					match String(ev["t"]):
						"swing":
							if float(ev["c"]) > 0.6:
								charged += 1
						"projectile_cast":
							shots += 1
						"flash_cut":
							cuts += 1
				if m.finished:
					break
		report.append("%d late: %d charged Swings, %d shots, %d Flash Cuts" % [lag, charged, shots, cuts])
		ok = ok and charged >= 10 and shots >= 2 and cuts >= 2
	t.check(ok, "; ".join(report))
	t.done()


func _frames(packed: Dictionary) -> Dictionary:
	var out := {}
	for id: int in packed:
		out[id] = InputFrame.unpack(int(packed[id]))
	return out
