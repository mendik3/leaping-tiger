extends SceneTree
## Headless balance harness: plays many seeded rounds straight in RoundSim
## (no networking), every fighter a server bot (BotBrain.think_in_sim), and
## writes one JSON line per round to stdout. tools/balance_sim.py runs it in
## parallel shards and prints the tables; run that, not this, by hand.
##   godot --headless --path . --script res://tools/balance_sim.gd -- MODE REPS SEED SHARD SHARDS [twists] [stocks=N] [brains=A,B]
## MODE "duel": every unordered pair of animals (mirrors left out) on every
## Arena, from both spawn sides, REPS rounds each. MODE "golf" uses the Gong
## Golf pitch, from both teams. MODE "ffa": REPS rounds of
## 4 random animals on a random Arena. MODE "versus": bot against bot rather
## than animal against animal: every ordered pair of animals, mirrors
## included, on every Arena, REPS rounds each, once with brains A,B in the two
## seats and once with B,A. Rounds are split round-robin over SHARDS
## processes; this one plays those with index % SHARDS == SHARD. Twists are off
## unless "twists" is given.
##
## brains=A,B (default "today") names the bot in each seat, cycling over the
## seats (an FFA of A,B plays A,B,A,B; odd rounds swap them). A label is a
## kind, optionally followed by "+lag=MS":
##   today   scripts/shared/bot_brain.gd as it is now (its default level)
##   easy, normal, hard  scripts/shared/bot_brain.gd at that level (BotBrain.level)
##   frozen  tools/bench/bot_brain_frozen.gd, today's bot kept as it was
##           before the difficulty work: the fixed yardstick
##   +lag=MS delays every input the bot gives by MS milliseconds (a crude
##           slower reaction, to check the harness tells bots apart)
##   +KEY=N  a level's number (Rules.BOT_LEVELS) changed for a tuning run,
##           e.g. normal+react=0.3
##
## Besides the result tallies, every fighter's record carries how it played
## (docs/bot-difficulty.md): its Parries tried and landed, reaction times to
## a nearby opponent charging, Dodges and Flash Cuts, whiffs it punished, what
## carried it off when it fell on its own, its spacing and time near the rim.

## Fight seconds; a round still going is cut off (a draw). Past the end of
## Sudden death's shrink for the Stocks played (Rules.sudden_death_at).
const MAX_ROUND_PAST_SHRINK := 35.0
const HIT_CREDIT := 3.0   ## a ring-out this soon after a hit is that hit's doing
## An opponent charging this far (m) past its own reach plus our radius is a
## threat to answer with a Parry or Dodge (the reaction clock starts).
const THREAT_SLACK := 1.0
## A whiffed Swing (one that struck no fighter; a Swing that only hit a prop
## counts as a whiff) is an opening for a fighter this far (m) past its own reach
## from the whiffer; taken if it lands a hit on the whiffer within
## Rules.SWING_RECOVERY + OPENING_SLACK s.
const OPENING_REACH := 1.0
const OPENING_SLACK := 0.3
## A fall on its own this soon (s) after its own Dodge, Flash Cut or
## Signature is put down to that move.
const OWN_MOVE_BLAME := 1.5
const RIM_BAND := 1.5     ## "near the rim": this close (m) to the Arena's edge
## Spacing buckets: distance to the nearest opponent in multiples of its own reach.
const SPACING_EDGES := [0.8, 1.2, 2.0, 4.0]

const PAIR := 1000  ## _pair()'s spacing: above any fighter id

const FROZEN_PATH := "res://tools/bench/bot_brain_frozen.gd"


## A bot whose inputs reach the fighter `lag` ticks late.
class LaggedBrain:
	extends RefCounted
	var inner: Object
	var lag: int
	var queue: Array = []

	func _init(brain: Object, ticks: int) -> void:
		inner = brain
		lag = ticks

	func think_in_sim(sim: RoundSim, id: int) -> InputFrame:
		queue.append(inner.call("think_in_sim", sim, id))
		if queue.size() > lag:
			return queue.pop_front()
		return InputFrame.new()


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var mode := String(a[0]) if a.size() > 0 else "duel"
	var reps := int(a[1]) if a.size() > 1 else 1
	var seed_value := int(a[2]) if a.size() > 2 else 1
	var shard := int(a[3]) if a.size() > 3 else 0
	var shards := int(a[4]) if a.size() > 4 else 1
	var twists_on := "twists" in a
	var stocks := Rules.DEFAULT_STOCKS
	var brains: Array = ["today"]
	for option: String in a:
		if option.begins_with("stocks="):
			stocks = clampi(int(option.trim_prefix("stocks=")), Rules.MIN_STOCKS, Rules.MAX_STOCKS)
		elif option.begins_with("brains="):
			brains = Array(option.trim_prefix("brains=").split(",", false))
	for label: String in brains:
		if _make_brain(label, 1) == null:
			printerr("unknown brain: ", label)
			quit(1)
			return
	var animals: Array = Rules.ANIMALS.keys()
	var arenas: Array = Rules.ARENAS.keys()
	if mode == "golf":
		arenas = [Rules.MODE_GONG_GOLF]
	var jobs: Array = []  # [entries animals, arena, seat brains]
	if mode == "ffa":
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for r in reps:
			var picks := animals.duplicate()
			var four: Array = []
			for i in 4:
				four.append(picks.pop_at(rng.randi_range(0, picks.size() - 1)))
			var seats: Array = []
			for i in 4:
				seats.append(brains[(i + r) % brains.size()])
			jobs.append([four, arenas[rng.randi_range(0, arenas.size() - 1)], seats])
	elif mode == "versus":
		var other: String = brains[1 % brains.size()]
		for i in animals.size():
			for j in animals.size():
				for arena in arenas:
					for r in reps:
						jobs.append([[animals[i], animals[j]], arena, [brains[0], other]])
						jobs.append([[animals[i], animals[j]], arena, [other, brains[0]]])
	else:
		for i in animals.size():
			for j in range(i + 1, animals.size()):
				for arena in arenas:
					for r in reps:
						jobs.append([[animals[i], animals[j]], arena, [brains[0], brains[1 % brains.size()]]])
						jobs.append([[animals[j], animals[i]], arena, [brains[0], brains[1 % brains.size()]]])
	for k in jobs.size():
		if k % shards != shard:
			continue
		var job: Array = jobs[k]
		# Versus: both seatings of the bots replay the same round (one seed per
		# pair of jobs), so only the bots differ between them.
		var round_seed := hash([seed_value, mode, k / 2 if mode == "versus" else k])
		var rec := _play(job[0], String(job[1]), job[2], round_seed, twists_on, stocks)
		rec["mode"] = mode
		print(JSON.stringify(rec))
	quit(0)


## The bot a label names (see the header), or null for an unknown one.
static func _make_brain(label: String, seed_value: int) -> Object:
	var parts := label.split("+")
	var brain: Object = null
	match parts[0]:
		"today":
			brain = BotBrain.new(seed_value)
		"frozen":
			brain = (load(FROZEN_PATH) as GDScript).new(seed_value)
		"easy", "normal", "hard":
			var b := BotBrain.new(seed_value)
			b.level = parts[0]
			brain = b
		_:
			return null
	for extra: String in parts.slice(1):
		if extra.begins_with("lag="):
			brain = LaggedBrain.new(brain, maxi(0, roundi(float(extra.trim_prefix("lag=")) / 1000.0 / Rules.DT)))
		elif brain is BotBrain and "=" in extra and Rules.BOT_LEVELS[Rules.BOT_DEFAULT_LEVEL].has(extra.get_slice("=", 0)):
			(brain as BotBrain).tune[extra.get_slice("=", 0)] = float(extra.get_slice("=", 1))
		else:
			return null
	return brain


func _play(picks: Array, arena: String, seats: Array, round_seed: int, twists_on: bool, stocks: int) -> Dictionary:
	var sim := RoundSim.new()
	var entries: Array = []
	var golf := arena == Rules.MODE_GONG_GOLF
	for i in picks.size():
		var entry := {"id": i + 1, "animal": picks[i]}
		if golf:
			entry["team"] = i
		entries.append(entry)
	sim.setup(entries, arena, stocks)
	sim.twists.enabled = twists_on and not golf
	sim.twists.seed_with(round_seed)
	var brains := {}
	var st := {}  # id -> per-fighter tallies
	for id: int in sim.fighters:
		var label: String = seats[(id - 1) % seats.size()]
		brains[id] = _make_brain(label, hash([round_seed, id]) | 1)
		st[id] = {"animal": (sim.fighters[id] as Fighter).animal, "won": false, "out_at": -1.0,
			"out_by": "", "out_bal": -1.0, "hits_taken": 0, "kb": [], "sig_uses": 0, "sig_rescues": 0, "sig_landed": 0,
			"sig_hits": 0, "sig_drain": 0.0, "kos": 0, "sig_kos": 0, "self_out": false,
			"parries": 0, "smashed": false,
			# How it played (see the header).
			"brain": label, "seat": id, "parry_tries": 0, "dodges": 0, "cuts": 0,
			"threats": 0, "answered": 0, "react": [], "openings": 0, "openings_taken": 0,
			"falls": 0, "self_falls": {"dodge": 0, "cut": 0, "sig": 0, "other": 0}, "live_ticks": 0, "rim_ticks": 0, "spacing": [0, 0, 0, 0, 0]}
	var last_hit := {}  # victim id -> {by, kind, time, bal}
	var kb_from := {}   # id -> Vector3 where its current knockback began
	var sig_open := {}  # id -> its current signature use has landed
	var threat_at := {}  # _pair(me, them) -> tick their nearby charge began (-1 once answered)
	var opening := {}   # _pair(me, whiffer) -> fight_time the whiff's opening closes
	var own_move := {}  # id -> [kind, fight_time] of its last Dodge, Flash Cut or Signature
	var tick := 0
	var prop_parries := 0
	var respawns := 0
	var ball_hits := 0
	while sim.phase != RoundSim.Phase.OVER and sim.fight_time < sim.sudden_death_at + Rules.SUDDEN_DEATH_DURATION + MAX_ROUND_PAST_SHRINK:
		var before := {}
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			before[id] = [f.state, f.balance, f.pos]
		var inputs := {}
		for id: int in sim.fighters:
			inputs[id] = brains[id].call("think_in_sim", sim, id)
		sim.step(inputs)
		tick += 1
		var hit_by_this_tick := {}  # swinger id -> it struck or was turned back this tick
		for ev: Dictionary in sim.events:
			var t := String(ev["t"])
			match t:
				"respawn":
					var id := int(ev["id"])
					last_hit.erase(id)
					kb_from.erase(id)
					sig_open.erase(id)
					respawns += 1
				"prop_parry":
					prop_parries += 1
				"gong_ball_hit":
					ball_hits += 1
				"sig":
					var id := int(ev["id"])
					st[id]["sig_uses"] += 1
					sig_open[id] = false
					own_move[id] = ["sig", sim.fight_time]
					if int(before[id][0]) == Fighter.State.KNOCKBACK:
						st[id]["sig_rescues"] += 1  # Umbrella Glide out of a knockback
				"hit", "parry", "lotus", "shove":
					var by := int(ev["by"])
					var to := int(ev["to"])
					var kind := "swing"
					if t == "parry":
						kind = "parry"
						st[by]["parries"] += 1
						hit_by_this_tick[to] = true  # the swinger did not whiff
					elif t == "lotus" or t == "shove" or bool(ev.get("sig", false)):
						kind = "sig"
					if t == "hit":
						st[to]["hits_taken"] += 1
						hit_by_this_tick[by] = true
						if st.has(by) and opening.has(_pair(by, to)) and sim.fight_time <= float(opening[_pair(by, to)]):
							st[by]["openings_taken"] += 1
							opening.erase(_pair(by, to))
					var bal_before := float(before[to][1])
					last_hit[to] = {"by": by, "kind": kind, "time": sim.fight_time, "bal": bal_before}
					if bool(ev.get("smash", false)):
						last_hit[to]["smash"] = true
					if kind == "sig" and t != "parry" and sig_open.has(by):
						if not bool(sig_open[by]):
							st[by]["sig_landed"] += 1
							sig_open[by] = true
						st[by]["sig_hits"] += 1
						st[by]["sig_drain"] += bal_before - (sim.fighters[to] as Fighter).balance
		# Whiffs: a Swing that struck nobody opens its swinger up to those near.
		for ev: Dictionary in sim.events:
			if String(ev["t"]) != "swing" or hit_by_this_tick.has(int(ev["id"])):
				continue
			var whiffer: Fighter = sim.fighters.get(int(ev["id"]))
			if whiffer == null:
				continue
			for id: int in sim.fighters:
				var me: Fighter = sim.fighters[id]
				if me == whiffer or not me.is_in() or sim.is_ally(me, whiffer):
					continue
				if _flat(me.pos).distance_to(_flat(whiffer.pos)) <= me.stat("reach") + OPENING_REACH:
					st[id]["openings"] += 1
					opening[_pair(id, whiffer.id)] = sim.fight_time + Rules.SWING_RECOVERY + OPENING_SLACK
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			var s: Dictionary = st[id]
			var was := int(before[id][0])
			if f.state != was:
				match f.state:
					Fighter.State.PARRY:
						s["parry_tries"] += 1
					Fighter.State.DODGE:
						s["dodges"] += 1
						own_move[id] = ["dodge", sim.fight_time]
					Fighter.State.FLASH_CUT:
						s["cuts"] += 1
						own_move[id] = ["cut", sim.fight_time]
				if f.state == Fighter.State.PARRY or f.state == Fighter.State.DODGE or f.state == Fighter.State.FLASH_CUT:
					# The first answer to each live threat: its reaction time.
					for key: int in threat_at:
						if key / PAIR == id and int(threat_at[key]) >= 0:
							(s["react"] as Array).append(tick - int(threat_at[key]))
							s["answered"] += 1
							threat_at[key] = -1
			_watch_threats(sim, f, st, threat_at, tick)
			if f.is_in() and (f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING):
				s["live_ticks"] += 1
				if _flat(f.pos).length() > sim.arena_radius - RIM_BAND:
					s["rim_ticks"] += 1
				var near := INF
				for oid: int in sim.fighters:
					var o: Fighter = sim.fighters[oid]
					if o != f and o.is_in() and not sim.is_ally(f, o):
						near = minf(near, _flat(f.pos).distance_to(_flat(o.pos)))
				if near < INF:
					var ratio := near / maxf(0.1, f.stat("reach"))
					var bucket := SPACING_EDGES.size()
					for b in SPACING_EDGES.size():
						if ratio < float(SPACING_EDGES[b]):
							bucket = b
							break
					s["spacing"][bucket] += 1
			if f.state == Fighter.State.KNOCKBACK and was != Fighter.State.KNOCKBACK:
				kb_from[id] = before[id][2]
			elif was == Fighter.State.KNOCKBACK and f.state != Fighter.State.KNOCKBACK and kb_from.has(id):
				var p0: Vector3 = kb_from[id]
				(s["kb"] as Array).append(snappedf(Vector2(f.pos.x - p0.x, f.pos.z - p0.z).length(), 0.01))
				kb_from.erase(id)
			if f.just_fell:
				s["falls"] += 1
				s["out_at"] = snappedf(sim.fight_time, 0.01)
				var lh: Dictionary = last_hit.get(id, {})
				if not lh.is_empty() and sim.fight_time - float(lh["time"]) <= HIT_CREDIT:
					s["out_by"] = String(lh["kind"])
					s["out_bal"] = snappedf(float(lh["bal"]), 0.1)
					s["smashed"] = bool(lh.get("smash", false))
					var by := int(lh["by"])
					if by != id and st.has(by):
						st[by]["kos"] += 1
						if String(lh["kind"]) == "sig":
							st[by]["sig_kos"] += 1
				else:
					s["out_by"] = "self"
					s["self_out"] = true
					var mv: Array = own_move.get(id, [])
					var blame := String(mv[0]) if not mv.is_empty() and sim.fight_time - float(mv[1]) <= OWN_MOVE_BLAME else "other"
					s["self_falls"][blame] += 1
	var out := []
	for id: int in sim.fighters:
		var s: Dictionary = st[id]
		s["won"] = id == sim.winner and not sim.is_draw
		s["sig_drain"] = snappedf(float(s["sig_drain"]), 0.1)
		out.append(s)
	return {"arena": arena, "length": snappedf(sim.fight_time, 0.01), "draw": sim.is_draw or sim.winner == RoundSim.NO_WINNER,
		"sudden_death": sim.sudden_death, "fighters": out, "respawns": respawns, "prop_parries": prop_parries,
		"ball_hits": ball_hits}


## Starts the reaction clock when an opponent begins charging near f (or
## comes near while charging), and drops a threat that has passed unanswered.
static func _watch_threats(sim: RoundSim, f: Fighter, st: Dictionary, threat_at: Dictionary, tick: int) -> void:
	for oid: int in sim.fighters:
		var o: Fighter = sim.fighters[oid]
		if o == f or sim.is_ally(f, o):
			continue
		var key := _pair(f.id, o.id)
		# Only while f could answer: walking or charging, not knocked back,
		# stunned or mid-move (else its answer rate would count what it can't).
		var free := f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING
		var live := free and f.is_in() and o.is_in() and o.state == Fighter.State.CHARGING \
			and _flat(f.pos).distance_to(_flat(o.pos)) <= o.stat("reach") + f.stat("radius") + THREAT_SLACK
		if live and not threat_at.has(key):
			threat_at[key] = tick
			st[f.id]["threats"] += 1
		elif not live and threat_at.has(key):
			threat_at.erase(key)


## One key for an ordered pair of fighter ids.
static func _pair(me: int, them: int) -> int:
	return me * PAIR + them


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
