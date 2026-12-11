extends SceneTree
## Headless balance harness: plays many seeded rounds straight in RoundSim
## (no networking), every fighter a server bot (BotBrain.think_in_sim), and
## writes one JSON line per round to stdout. tools/balance_sim.py runs it in
## parallel shards and prints the tables; run that, not this, by hand.
##   godot --headless --path . --script res://tools/balance_sim.gd -- MODE REPS SEED SHARD SHARDS [twists] [stocks=N]
## MODE "duel": every unordered pair of animals (mirrors left out) on every
## Arena, from both spawn sides, REPS rounds each. MODE "golf" uses the Gong
## Golf pitch, from both teams. MODE "ffa": REPS rounds of
## 4 random animals on a random Arena. Rounds are split round-robin over SHARDS
## processes; this one plays those with index % SHARDS == SHARD. Twists are off
## unless "twists" is given.

## Fight seconds; a round still going is cut off (a draw). Past the end of
## Sudden death's shrink for the Stocks played (Rules.sudden_death_at).
const MAX_ROUND_PAST_SHRINK := 35.0
const HIT_CREDIT := 3.0   ## a ring-out this soon after a hit is that hit's doing


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var mode := String(a[0]) if a.size() > 0 else "duel"
	var reps := int(a[1]) if a.size() > 1 else 1
	var seed_value := int(a[2]) if a.size() > 2 else 1
	var shard := int(a[3]) if a.size() > 3 else 0
	var shards := int(a[4]) if a.size() > 4 else 1
	var twists_on := "twists" in a
	var stocks := Rules.DEFAULT_STOCKS
	for option: String in a:
		if option.begins_with("stocks="):
			stocks = clampi(int(option.trim_prefix("stocks=")), Rules.MIN_STOCKS, Rules.MAX_STOCKS)
	var animals: Array = Rules.ANIMALS.keys()
	var arenas: Array = Rules.ARENAS.keys()
	if mode == "golf":
		arenas = [Rules.MODE_GONG_GOLF]
	var jobs: Array = []  # [entries animals, arena]
	if mode == "ffa":
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for r in reps:
			var picks := animals.duplicate()
			var four: Array = []
			for i in 4:
				four.append(picks.pop_at(rng.randi_range(0, picks.size() - 1)))
			jobs.append([four, arenas[rng.randi_range(0, arenas.size() - 1)]])
	else:
		for i in animals.size():
			for j in range(i + 1, animals.size()):
				for arena in arenas:
					for r in reps:
						jobs.append([[animals[i], animals[j]], arena])
						jobs.append([[animals[j], animals[i]], arena])
	for k in jobs.size():
		if k % shards != shard:
			continue
		var job: Array = jobs[k]
		var rec := _play(job[0], String(job[1]), hash([seed_value, mode, k]), twists_on, stocks)
		rec["mode"] = mode
		print(JSON.stringify(rec))
	quit(0)


func _play(picks: Array, arena: String, round_seed: int, twists_on: bool, stocks: int) -> Dictionary:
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
		brains[id] = BotBrain.new(hash([round_seed, id]) | 1)
		st[id] = {"animal": (sim.fighters[id] as Fighter).animal, "won": false, "out_at": -1.0,
			"out_by": "", "out_bal": -1.0, "hits_taken": 0, "kb": [], "sig_uses": 0, "sig_rescues": 0, "sig_landed": 0,
			"sig_hits": 0, "sig_drain": 0.0, "kos": 0, "sig_kos": 0, "self_out": false,
			"parries": 0, "smashed": false}
	var last_hit := {}  # victim id -> {by, kind, time, bal}
	var kb_from := {}   # id -> Vector3 where its current knockback began
	var sig_open := {}  # id -> its current signature use has landed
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
			inputs[id] = (brains[id] as BotBrain).think_in_sim(sim, id)
		sim.step(inputs)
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
					if int(before[id][0]) == Fighter.State.KNOCKBACK:
						st[id]["sig_rescues"] += 1  # Umbrella Glide out of a knockback
				"hit", "parry", "lotus", "shove":
					var by := int(ev["by"])
					var to := int(ev["to"])
					var kind := "swing"
					if t == "parry":
						kind = "parry"
						st[by]["parries"] += 1
					elif t == "lotus" or t == "shove" or bool(ev.get("sig", false)):
						kind = "sig"
					if t == "hit":
						st[to]["hits_taken"] += 1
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
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			var was := int(before[id][0])
			if f.state == Fighter.State.KNOCKBACK and was != Fighter.State.KNOCKBACK:
				kb_from[id] = before[id][2]
			elif was == Fighter.State.KNOCKBACK and f.state != Fighter.State.KNOCKBACK and kb_from.has(id):
				var p0: Vector3 = kb_from[id]
				(st[id]["kb"] as Array).append(snappedf(Vector2(f.pos.x - p0.x, f.pos.z - p0.z).length(), 0.01))
				kb_from.erase(id)
			if f.just_fell:
				var s: Dictionary = st[id]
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
	var out := []
	for id: int in sim.fighters:
		var s: Dictionary = st[id]
		s["won"] = id == sim.winner and not sim.is_draw
		s["sig_drain"] = snappedf(float(s["sig_drain"]), 0.1)
		out.append(s)
	return {"arena": arena, "length": snappedf(sim.fight_time, 0.01), "draw": sim.is_draw or sim.winner == RoundSim.NO_WINNER,
		"sudden_death": sim.sudden_death, "fighters": out, "respawns": respawns, "prop_parries": prop_parries,
		"ball_hits": ball_hits}
