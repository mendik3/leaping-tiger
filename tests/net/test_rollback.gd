extends RefCounted
## Rollback netcode (ADR 0011): determinism, save/restore, rollback and whole
## Matches between peers over a lag simulator. Run by tests/test_rules.gd.

var t: RuleTests

const TICK_MS := 1000.0 / Rules.TICK_RATE


# --- Helpers ------------------------------------------------------------------

## A MatchSim of the given animals (ids 1.., one bot-id among them) on one arena.
func make_match(animals: Array, arena: String, seed_value: int, twists := true, teams := false) -> MatchSim:
	var entries: Array = []
	for i in animals.size():
		entries.append({"id": i + 1, "animal": animals[i], "team": i % 2})
	var m := MatchSim.new()
	m.setup(entries, arena, twists, teams, seed_value)
	return m


## Packed inputs from one seeded BotBrain per fighter, thinking in m's Round.
func bot_inputs(m: MatchSim, brains: Dictionary) -> Dictionary:
	var out := {}
	for id: int in m.ids():
		var b: BotBrain = brains[id]
		out[id] = b.think_in_sim(m.sim, id).pack()
	return out


func frames_of(packed: Dictionary) -> Dictionary:
	var out := {}
	for id: int in packed:
		out[id] = InputFrame.unpack(int(packed[id]))
	return out


func brains_for(m: MatchSim, seed_value: int) -> Dictionary:
	var out := {}
	for id: int in m.ids():
		out[id] = BotBrain.new(seed_value * 31 + id + 1000)
	return out


func sum_of(m: MatchSim) -> int:
	return SimState.checksum(SimState.capture(m))


## A recorded game: packed inputs per tick for every fighter, made by bots.
func record(m: MatchSim, ticks: int, seed_value: int) -> Array[Dictionary]:
	var brains := brains_for(m, seed_value)
	var out: Array[Dictionary] = []
	for i in ticks:
		var inp := bot_inputs(m, brains)
		out.append(inp)
		m.step(frames_of(inp))
	return out


# --- Input packing ---------------------------------------------------------------

func test_input_pack_round_trip() -> void:
	print("rollback: an input packs into one int and back, the same on every peer")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var stable := true
	var close := true
	for i in 500:
		var f := InputFrame.new()
		f.move = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0)
		f.aim = Vector2.from_angle(rng.randf() * TAU) if rng.randf() < 0.8 else Vector2.ZERO
		f.swing = rng.randf() < 0.5
		f.dodge = rng.randf() < 0.3
		f.parry = rng.randf() < 0.3
		f.signature = rng.randf() < 0.3
		var v := f.pack()
		var u := InputFrame.unpack(v)
		stable = stable and u.pack() == v
		close = close and u.move.distance_to(f.move) < 0.02 and u.aim.distance_to(f.aim) < 0.01 \
			and u.swing == f.swing and u.dodge == f.dodge and u.parry == f.parry and u.signature == f.signature
	t.check(stable, "unpacking and packing again gives the same int")
	t.check(close, "the stick and aim survive to within a hair, the buttons exactly")
	var q := InputFrame.new()
	q.quit = true
	t.check(InputFrame.unpack(q.pack()).quit and not InputFrame.unpack(0).quit, "the quit flag packs too")
	var idle := InputFrame.unpack(InputFrame.NEUTRAL)
	t.check(InputFrame.new().pack() == InputFrame.NEUTRAL and idle.move == Vector2.ZERO and idle.aim == Vector2.ZERO \
		and not idle.swing, "0 is the idle frame (what a peer is predicted with before any input)")
	t.check(InputFrame.unpack(-1).move.length() <= 1.0001, "any int is a valid input (a bad packet cannot break the rules)")
	t.done()


# --- Determinism and save/restore ------------------------------------------------

## Every arena, every animal (four a Round, with Twists, bots throwing
## Signatures and Combos): two simulations fed the same inputs agree tick by
## tick, and a state saved mid-fight and restored (through the network form)
## carries on exactly like the original.
func test_determinism_every_arena_and_animal() -> void:
	print("rollback: same inputs give the same checksum every tick, on every arena with every animal, the secret one too")
	var animals: Array = Rules.ANIMALS.keys()
	var arenas: Array = Rules.ARENAS.keys()
	var sigs := {}
	var combos := {}
	var differ := 0
	var restored_ok := true
	var ticks := 0
	for ai in arenas.size():
		var picks: Array = []
		for k in 4:
			picks.append(animals[(ai * 4 + k) % animals.size()])
		var a := make_match(picks, arenas[ai], 100 + ai)
		var b := make_match(picks, arenas[ai], 100 + ai)
		var brains := brains_for(a, ai)
		var saved: Array = []
		var after_save: Array[int] = []
		var replay: Array[Dictionary] = []
		for i in 1500:
			var inp := bot_inputs(a, brains)
			if i == 500:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			a.step(frames_of(inp))
			b.step(frames_of(inp))
			ticks += 1
			if sum_of(a) != sum_of(b):
				differ += 1
			if i >= 500 and i < 600:
				replay.append(inp)
				after_save.append(sum_of(a))
			for ev: Dictionary in a.events:
				var id := int(ev.get("id", 0))
				if id <= 0:
					continue
				var animal := String(a.roster[id - 1]["animal"])
				if String(ev["t"]) == "sig":
					sigs[animal] = int(sigs.get(animal, 0)) + 1
				elif String(ev["t"]) == "combo":
					combos[animal] = int(combos.get(animal, 0)) + 1
		var c := SimState.restore(saved) as MatchSim
		for i in replay.size():
			c.step(frames_of(replay[i]))
			if sum_of(c) != after_save[i]:
				restored_ok = false
	t.check(differ == 0, "%d ticks on %d arenas, checksums never differ (%d did)" % [ticks, arenas.size(), differ])
	t.check(restored_ok, "a state restored from its saved bytes carries on exactly like the original")
	t.check(sigs.size() == animals.size(), "every Signature was used, Horn Beam too (%s)" % str(sigs))
	t.check(combos.size() == animals.size(), "every Combo was thrown (%s)" % str(combos))
	t.done()


## The Hot Bao (docs/twist-hot-bao.md) on every arena (--twist bao: every
## Twist is the Hot Bao, the first early), bots passing it and Stunned at its
## blast: two simulations agree tick by tick, and a state saved mid-fuse (and
## restored through the network form) carries on exactly like the original.
func test_determinism_hot_bao_every_arena() -> void:
	print("rollback: the Hot Bao gives the same checksum every tick on every arena, and restores mid-fuse")
	var animals: Array = Rules.ANIMALS.keys()
	var arenas: Array = Rules.ARENAS.keys()
	var differ := 0
	var restored_ok := true
	var passes := 0
	var blasts := 0
	var saves := 0
	for ai in arenas.size():
		var picks: Array = []
		for k in 4:
			picks.append(animals[(ai * 4 + k + 2) % animals.size()])
		var a := make_match(picks, arenas[ai], 500 + ai)
		var b := make_match(picks, arenas[ai], 500 + ai)
		a.use_demo_twist("bao")
		b.use_demo_twist("bao")
		var brains := brains_for(a, 60 + ai)
		var saved: Array = []
		var after_save: Array[int] = []
		var replay: Array[Dictionary] = []
		for i in 1100:
			if a.finished:
				break
			var inp := bot_inputs(a, brains)
			var tw := a.sim.twists
			if saved.is_empty() and tw.kind == "bao" and tw.bao_phase == Twists.BaoPhase.FUSE and tw.bao_fuse < Rules.BAO_FUSE - 2.0:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
				saves += 1
			a.step(frames_of(inp))
			b.step(frames_of(inp))
			if sum_of(a) != sum_of(b):
				differ += 1
			if not saved.is_empty() and replay.size() < 240:
				replay.append(inp)
				after_save.append(sum_of(a))
			for ev: Dictionary in a.events:
				if String(ev["t"]) == "twist_fx" and String(ev["k"]) == "bao_pass":
					passes += 1
				elif String(ev["t"]) == "twist_fx" and String(ev["k"]) == "bao_blast":
					blasts += 1
		if not saved.is_empty():
			var c := SimState.restore(saved) as MatchSim
			for i in replay.size():
				c.step(frames_of(replay[i]))
				if sum_of(c) != after_save[i]:
					restored_ok = false
	t.check(differ == 0, "%d arenas, checksums never differ (%d ticks did)" % [arenas.size(), differ])
	t.check(saves == arenas.size(), "saved mid-fuse on every arena (%d of %d)" % [saves, arenas.size()])
	t.check(restored_ok, "restored mid-fuse, it carries on exactly like the original")
	t.check(passes > 0 and blasts > 0, "bots passed the bun (%d) and it went off (%d)" % [passes, blasts])
	t.done()


## Boss Rush (ADR 0014): the Boss is simulated on every peer, so a Boss Rush
## must be as deterministic as any Round. Every Boss in BOSS_ORDER, with every
## animal among its challengers (four a run, bots playing), fed the same
## inputs on two simulations, and saved and restored mid-fight.
func test_determinism_boss_rush() -> void:
	print("rollback: a Boss Rush gives the same checksum every tick, and restores mid-charge")
	var animals: Array = Rules.ANIMALS.keys()
	var differ := 0
	var restored_ok := true
	var ticks := 0
	var charges := 0
	var boss_hits := 0
	var ai_patterns := 0
	var ai_parries := 0
	var ai_shots_mid_save := 0
	var octo_swings := 0
	var octo_heaves := 0
	var dragon_dives := 0
	var dragon_orbs := 0
	var dragon_imp_knocks := 0
	var dragon_crashes := 0
	var dragon_mid_save := 0
	var nian_poses := 0
	var nian_golfs := 0
	var nian_flinches := 0
	var nian_routines := 0
	var nian_jerks := 0
	var dragon_waves := 0
	var dragon_dashes := 0
	var dragon_sunk := 0
	var runs := 0
	for boss_id: String in Rules.BOSS_ORDER:
		# Saved mid-fight: past the Giant AI's opening speech, with shots in flight.
		var save_at := 400 if boss_id != "ai" else 30 * (int(Rules.ai_speech_time() + Rules.COUNTDOWN) + 12)
		for run in 3:
			var entries: Array = []
			for k in 4:
				entries.append({"id": k + 1, "animal": animals[(run * 4 + k) % animals.size()]})
			var a := MatchSim.new()
			a.setup(entries, "", false, false, 300 + run, false, 3, false, false, boss_id)
			var b := MatchSim.new()
			b.setup(entries, "", false, false, 300 + run, false, 3, false, false, boss_id)
			var brains := brains_for(a, 40 + run)
			var saved: Array = []
			var after_save: Array[int] = []
			var replay: Array[Dictionary] = []
			runs += 1
			for i in save_at + 1100:
				if a.finished:
					break
				var inp := bot_inputs(a, brains)
				if i == save_at:
					saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
					if a.sim.boss is AiBoss:
						ai_shots_mid_save += (a.sim.boss as AiBoss).shot_count() + (a.sim.boss as AiBoss).sweeps.size()
					if a.sim.boss is DragonBoss:
						dragon_mid_save += 1
				a.step(frames_of(inp))
				b.step(frames_of(inp))
				ticks += 1
				if sum_of(a) != sum_of(b):
					differ += 1
				if i >= save_at and i < save_at + 150:
					replay.append(inp)
					after_save.append(sum_of(a))
				for ev: Dictionary in a.events:
					match String(ev["t"]):
						"boar_charge":
							charges += 1
						"boss_hit":
							boss_hits += 1
						"ai_telegraph":
							ai_patterns += 1
						"ai_parry":
							ai_parries += 1
						"octopus_swing":
							octo_swings += 1
						"octopus_heave_pull":
							octo_heaves += 1
						"dragon_dive":
							dragon_dives += 1
						"dragon_crash":
							dragon_crashes += 1
						"nian_pose":
							nian_poses += 1
						"firecracker_hit":
							nian_golfs += 1
						"nian_flinch":
							nian_flinches += 1
						"nian_routine":
							nian_routines += 1
						"nian_string_jerk":
							nian_jerks += 1
						"dragon_pearl_sunk":
							dragon_sunk += 1
						"dragon_imp_orb":
							dragon_orbs += 1
						"dragon_imp_knocked":
							dragon_imp_knocks += 1
						"dragon_wave":
							dragon_waves += 1
						"dragon_dash":
							dragon_dashes += 1
			var c := SimState.restore(saved) as MatchSim
			for i in replay.size():
				c.step(frames_of(replay[i]))
				if sum_of(c) != after_save[i]:
					restored_ok = false
	t.check(differ == 0, "%d ticks in %d Boss Rushes, checksums never differ (%d did)" % [ticks, runs, differ])
	t.check(restored_ok, "a Boss Rush restored from its saved bytes carries on exactly like the original")
	t.check(charges > 0 and boss_hits > 0, "the boss charged (%d) and was struck (%d)" % [charges, boss_hits])
	t.check(octo_swings > 0 and octo_heaves > 0,
		"the Giant Octopus swung its clubs (%d) and heaved the deck (%d)" % [octo_swings, octo_heaves])
	t.check(dragon_orbs > 0 and dragon_imp_knocks > 0,
		"the Pearl Dragon's Thunder imps threw orbs (%d) and were knocked off (%d)" % [dragon_orbs, dragon_imp_knocks])
	t.check(dragon_dives > 0 and dragon_sunk > 0 and dragon_crashes > 0 and dragon_mid_save > 0,
		"the Pearl Dragon dove (%d), her Pearl was sunk in a Pearl hole (%d), she crashed into a bridge (%d) and was saved mid-fight (%d)" % [
			dragon_dives, dragon_sunk, dragon_crashes, dragon_mid_save])
	t.check(dragon_waves > 0 and dragon_dashes > 0,
		"the Pearl Dragon rolled Cloud waves (%d) and ran Streaks (%d)" % [dragon_waves, dragon_dashes])
	t.check(nian_poses > 0 and nian_golfs > 0 and nian_flinches > 0 and nian_routines > 0 and nian_jerks > 0,
		"the Marionette Nian struck its poses (%d), firecrackers were golfed (%d), it flinched (%d), ran Puppet routines (%d) and its strings jerked back (%d)" % [
			nian_poses, nian_golfs, nian_flinches, nian_routines, nian_jerks])
	t.check(ai_patterns > 0 and ai_parries > 0 and ai_shots_mid_save > 0,
		"the Giant AI fired Patterns (%d), shots were Parried (%d), and it was saved with %d shots and sweeps out" % [
			ai_patterns, ai_parries, ai_shots_mid_save])
	t.done()


## The Drifting Junk (JunkDeck), the octopus's arena: a Boss Rush on it with
## bots, the deck heaved toward a different grip spot every few seconds (by
## hand on every simulation alike, on top of the octopus's own Heaves, so the
## deck is sure to be tilted at the save),
## stays in step on two simulations, and a save taken mid-heave and restored
## from its bytes carries on the same. The cargo crates are loosed early (at
## JUNK_LOOSE_AT, as the octopus's back nine would), so they are sliding
## and shoving at the save too.
const JUNK_LOOSE_AT := 30 * int(Rules.COUNTDOWN + 2.0)


func test_determinism_junk_deck() -> void:
	print("rollback: the Drifting Junk's deck tilt, slide and crates are the same on every peer and restore mid-heave")
	var animals := ["panda", "rabbit", "duck", "rhino"]
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": animals[k]})
	var sims: Array[MatchSim] = []
	for n in 2:
		var m := MatchSim.new()
		m.setup(entries, "", false, false, 77, false, 3, false, false, "octopus")
		# The octopus must not fall before the save: the test is about the deck.
		m.sim.boss.max_health = 1.0e9
		m.sim.boss.health = 1.0e9
		sims.append(m)
	var a := sims[0]
	var brains := brains_for(a, 9)
	var save_at := 30 * int(Rules.COUNTDOWN + 6.0) + 5  # 25 ticks into a heave by hand (i % 150 == 100)
	var saved: Array = []
	var after_save: Array[int] = []
	var replay: Array[Dictionary] = []
	var differ := 0
	var peak := 0.0
	var tilted_at_save := 0.0
	var sliding_at_save := 0.0
	var crate_events := 0
	for i in save_at + 600:
		if a.finished:
			break
		var inp := bot_inputs(a, brains)
		if i == save_at:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			tilted_at_save = (a.sim.hazard as JunkDeck).tilt_amount()
			for v: Vector2 in (a.sim.hazard as JunkDeck).crate_vel:
				sliding_at_save = maxf(sliding_at_save, v.length())
		for m: MatchSim in sims:
			_heave_on_schedule(m, i)
			m.step(frames_of(inp))
		if sum_of(a) != sum_of(sims[1]):
			differ += 1
		for ev: Dictionary in a.sim.events:
			crate_events += 1 if String(ev["t"]).begins_with("junk_crate") else 0
		peak = maxf(peak, (a.sim.hazard as JunkDeck).tilt_amount())
		if i >= save_at and i < save_at + 200:
			replay.append(inp)
			after_save.append(sum_of(a))
	var restored_ok := true
	var c := SimState.restore(saved) as MatchSim
	for i in replay.size():
		_heave_on_schedule(c, save_at + i)
		c.step(frames_of(replay[i]))
		if sum_of(c) != after_save[i]:
			restored_ok = false
	t.check(a.sim.hazard is JunkDeck and peak > 0.5, "the deck really tilted (peak %.2f)" % peak)
	t.check(differ == 0, "checksums never differ (%d did)" % differ)
	t.check(tilted_at_save > 0.0 and restored_ok,
		"restored mid-heave (tilt %.2f) it carries on exactly like the original" % tilted_at_save)
	t.check(sliding_at_save > 0.1 and crate_events > 0,
		"the cargo crates were sliding at the save (%.2f m/s) and thudded or shoved (%d events)" % [sliding_at_save, crate_events])
	t.done()


## The Giant Octopus's round-two state (docs/boss-octopus.md): tentacles
## travelling along the rail, caddy crabs and barrels in their fixed pools,
## the back nine's tee shots, the Ink squirt and its draining puddle, and its
## Taunts (a second RNG), its chip shots, grabs, bare lashes and waves stay
## in step on two simulations fed the same bot
## inputs, and a save taken in the back nine and restored from its bytes
## carries on the same.
func test_determinism_octopus_back_nine() -> void:
	print("rollback: the octopus's crabs, barrels, travelling tentacles, ink and Taunts are the same on every peer")
	var animals := ["tiger", "panda", "crane", "rabbit"]
	var differ := 0
	var restored_ok := true
	var counts := {}
	var live_at_save := 0
	for run in 2:
		var entries: Array = []
		for k in 4:
			entries.append({"id": k + 1, "animal": animals[(run + k) % animals.size()]})
		var sims: Array[MatchSim] = []
		for n in 2:
			var m := MatchSim.new()
			m.setup(entries, "", false, false, 500 + run, false, 3, false, false, "octopus")
			# Just above its back nine, so it comes early.
			m.sim.boss.health = m.sim.boss.max_health * (Rules.OCTOPUS_BACK_NINE_AT + 0.03)
			sims.append(m)
		var a := sims[0]
		var brains := brains_for(a, 70 + run)
		var save_at := 30 * int(Rules.COUNTDOWN + 40.0)
		var saved: Array = []
		var after_save: Array[int] = []
		var replay: Array[Dictionary] = []
		for i in save_at + 400:
			if a.finished:
				break
			var inp := bot_inputs(a, brains)
			if i == save_at:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
				var o := a.sim.boss as OctopusBoss
				live_at_save += o._crabs_out() + Rules.OCTOPUS_BARREL_MAX - o._barrels_free() + o.ink.size()
				for ci in Rules.OCTOPUS_CHIP_MAX:
					live_at_save += 1 if o.chip_state[ci] != OctopusBoss.Chip.FREE else 0
			for m: MatchSim in sims:
				m.step(frames_of(inp))
			if sum_of(a) != sum_of(sims[1]):
				differ += 1
			for ev: Dictionary in a.events:
				var t := String(ev["t"])
				if t in ["octopus_crab_out", "octopus_fore", "octopus_ink_hit", "octopus_taunt", "octopus_back_nine",
						"octopus_clash", "octopus_chip", "octopus_sweep_windup", "octopus_slam_windup", "octopus_grab_windup",
						"octopus_grab", "octopus_wave", "octopus_crab_nip"]:
					counts[t] = int(counts.get(t, 0)) + 1
			if i >= save_at and i < save_at + 200:
				replay.append(inp)
				after_save.append(sum_of(a))
		if saved.is_empty():
			continue
		var c := SimState.restore(saved) as MatchSim
		for i in replay.size():
			c.step(frames_of(replay[i]))
			if sum_of(c) != after_save[i]:
				restored_ok = false
	t.check(differ == 0, "checksums never differ (%d did)" % differ)
	t.check(restored_ok, "restored in the back nine (with %d crabs, barrels and puddles live) it carries on the same" % live_at_save)
	t.check(int(counts.get("octopus_back_nine", 0)) > 0 and int(counts.get("octopus_fore", 0)) > 0
		and int(counts.get("octopus_crab_out", 0)) > 0 and int(counts.get("octopus_taunt", 0)) > 0,
		"its back nine came, with tee shots, crabs and Taunts (%s)" % str(counts))
	t.check(int(counts.get("octopus_chip", 0)) > 0 and int(counts.get("octopus_grab_windup", 0)) > 0
		and int(counts.get("octopus_sweep_windup", 0)) + int(counts.get("octopus_slam_windup", 0)) > 0,
		"and its busier moves: chip shots, grabs, bare sweeps and slams (waves %d, nips %d)" % [
			int(counts.get("octopus_wave", 0)), int(counts.get("octopus_crab_nip", 0))])
	t.done()


func _heave_on_schedule(m: MatchSim, i: int) -> void:
	var deck := m.sim.hazard as JunkDeck
	if deck != null and i == JUNK_LOOSE_AT:
		deck.loose_crates()  # as the octopus does at its back nine
	if deck != null and i % 150 == 100:
		deck.heave(JunkDeck.grip_dir((i / 150) % JunkDeck.grip_count()), 1.0)


## The Sea of Clouds (CloudSea), the dragon's arena: a Boss Rush on it with
## bots, clouds puffed and a bridge laid and cleared on a schedule (as the
## dragon would), run on two simulations and through a save and restore taken
## while fighters ride a drifting cloud.
func test_determinism_cloud_sea() -> void:
	print("rollback: the Sea of Clouds' drifting clouds, riders, puffs and bridge are the same on every peer and restore mid-ride")
	var animals := ["panda", "rabbit", "duck", "rhino"]
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": animals[k]})
	var sims: Array[MatchSim] = []
	for n in 2:
		var m := MatchSim.new()
		m.setup(entries, "", false, false, 91, false, 3, false, false, "dragon")
		m.sim.boss.max_health = 1.0e9
		m.sim.boss.health = 1.0e9
		sims.append(m)
	var a := sims[0]
	var brains := brains_for(a, 13)
	var save_at := 30 * int(Rules.COUNTDOWN + 3.0) + 10
	var saved: Array = []
	var after_save: Array[int] = []
	var replay: Array[Dictionary] = []
	var differ := 0
	var rode := 0
	var bridged_at_save := false
	for i in save_at + 900:
		if a.finished:
			break
		var inp := bot_inputs(a, brains)
		if i >= save_at:
			inp[1] = 0  # fighter 1 stands still from here: a rider
		if i == save_at:
			# One fighter onto a drifting cloud, so the save is taken mid-ride.
			for m: MatchSim in sims:
				_put_on_cloud(m)
		for m: MatchSim in sims:
			_clouds_on_schedule(m, i)
		if i == save_at:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			bridged_at_save = (a.sim.hazard as CloudSea).has_bridge()
		for m: MatchSim in sims:
			m.step(frames_of(inp))
		if sum_of(a) != sum_of(sims[1]):
			differ += 1
		var sea := a.sim.hazard as CloudSea
		for id: int in a.sim.fighters:
			var f := a.sim.fighters[id] as Fighter
			if f.is_in() and sea.cloud_under(Vector2(f.pos.x, f.pos.z)) >= 1:
				rode += 1
		if i >= save_at and i < save_at + 300:
			replay.append(inp)
			after_save.append(sum_of(a))
	var restored_ok := true
	var c := SimState.restore(saved) as MatchSim
	for i in replay.size():
		_clouds_on_schedule(c, save_at + i)
		c.step(frames_of(replay[i]))
		if sum_of(c) != after_save[i]:
			restored_ok = false
	t.check(a.sim.hazard is CloudSea and rode > 30, "fighters really rode drifting clouds (%d fighter-ticks)" % rode)
	t.check(differ == 0, "checksums never differ (%d did)" % differ)
	t.check(bridged_at_save and restored_ok,
		"restored mid-ride with a bridge laid, it carries on exactly like the original")
	t.done()


## Puts fighter 1 in the middle of the drifting cloud furthest out, as if it
## had walked there.
func _put_on_cloud(m: MatchSim) -> void:
	var sea := m.sim.hazard as CloudSea
	var c := sea.cloud_center(1)
	for k in range(2, CloudSea.drifting_cloud_count() + 1):
		if sea.cloud_center(k).length() - sea.cloud_radius(k) > c.length() - sea.cloud_radius(1):
			c = sea.cloud_center(k)
	(m.sim.fighters[1] as Fighter).pos = Vector3(c.x, 0.0, c.y)


## The dragon's part: a Cloud puff now and then, and its body laid from the
## main floor's rim out to drifting cloud 2 for a while, then lifted.
func _clouds_on_schedule(m: MatchSim, i: int) -> void:
	var sea := m.sim.hazard as CloudSea
	if sea == null:
		return
	if i % 240 == 200:
		var k := 1 + (i / 240) % CloudSea.drifting_cloud_count()
		sea.puff_cloud(k, sea.cloud_center(k))
	if i % 300 >= 120 and i % 300 < 260:
		var c := sea.cloud_center(2)
		var pts: Array[Vector2] = [c.normalized() * (m.sim.arena_radius - 1.0), c]
		sea.set_bridge(pts, 2.2)
	elif sea.has_bridge():
		sea.clear_bridge()


## Boss Rush's ladder (ADR 0021): the rung change happens inside the
## simulation (MatchSim carries the team Stock pool, the between-rungs screen
## and its votes, then the next Boss's Round), so it must be as deterministic
## as a Round. From every rung but the last: two simulations fed the same bot
## inputs stay in step across the seam, and a state saved just after the rung
## is won (the pool carried, the screen to come), restored from its bytes,
## climbs onto the next Boss exactly like the original.
func test_determinism_boss_ladder() -> void:
	print("rollback: the Boss Rush ladder stays in step across a rung change, and restores across the seam")
	var animals: Array = Rules.ANIMALS.keys()
	var differ := 0
	var restored_ok := true
	var climbed := 0
	var ticks := 0
	var runs := 0
	for start: int in range(0, Rules.BOSS_ORDER.size() - 1):
		var entries: Array = []
		for k in 4:
			entries.append({"id": k + 1, "animal": animals[(start * 4 + k) % animals.size()]})
		var a := MatchSim.new()
		a.setup(entries, "", false, false, 500 + start, false, 3, false, false, Rules.BOSS_LADDER, start)
		var b := MatchSim.new()
		b.setup(entries, "", false, false, 500 + start, false, 3, false, false, Rules.BOSS_LADDER, start)
		var brains := brains_for(a, 60 + start)
		var saved: Array = []
		var replay: Array[Dictionary] = []
		var after_save: Array[int] = []
		var weak_at := 400 if Rules.BOSS_ORDER[start] != "ai" else 30 * (int(Rules.ai_speech_time() + Rules.COUNTDOWN) + 6)
		var save_at := -1
		var on_next := -1
		runs += 1
		for i in 4000:
			if a.finished or (on_next >= 0 and i >= on_next + 200 and save_at >= 0 and replay.size() >= 600):
				break
			if i == weak_at:
				# The same nudge on both: the Boss is one strike from Defeat, so
				# the rung is won by the bots' own next hit.
				for m: MatchSim in [a, b]:
					m.sim.boss.health = minf(m.sim.boss.health, 0.001)
			var inp := bot_inputs(a, brains)
			if save_at < 0 and a.sim.phase == RoundSim.Phase.OVER and a.round_number == 1 and a.boss_result == "":
				save_at = i
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			a.step(frames_of(inp))
			b.step(frames_of(inp))
			ticks += 1
			if sum_of(a) != sum_of(b):
				differ += 1
			if save_at >= 0 and replay.size() < 600:
				replay.append(inp)
				after_save.append(sum_of(a))
			if on_next < 0 and a.round_number == 2:
				on_next = i
				if a.boss_id == Rules.BOSS_ORDER[start + 1] and a.sim.team_stocks == a.team_pool:
					climbed += 1
		if saved.is_empty():
			restored_ok = false
			continue
		var c := SimState.restore(saved) as MatchSim
		for i in replay.size():
			c.step(frames_of(replay[i]))
			if sum_of(c) != after_save[i]:
				restored_ok = false
		if c.round_number != 2 or c.boss_id != Rules.BOSS_ORDER[start + 1]:
			restored_ok = false
	t.check(differ == 0, "%d ticks on %d ladder runs, checksums never differ (%d did)" % [ticks, runs, differ])
	t.check(climbed == runs, "every run climbed to the next rung with the pool carried (%d of %d)" % [climbed, runs])
	t.check(restored_ok, "a ladder saved between rungs and restored from its bytes climbs on exactly like the original")
	t.done()


## The Giant AI with everything of ADR 0016 in play at once (deleted tiles,
## firewalls, ads, a plug pulled, a Part broken, its Desperation, the
## fighters' position history for Ctrl+Z): two simulations stay in step, and a
## save taken mid-fight and restored from its bytes carries on the same.
func test_determinism_ai_wall_mid_fight() -> void:
	print("rollback: the Giant AI with tiles, firewalls, ads, plugs, broken Parts and Ctrl+Z history restores exactly")
	var animals := ["panda", "rabbit", "duck", "rhino"]
	var entries: Array = []
	for k in 4:
		entries.append({"id": k + 1, "animal": animals[k]})
	var a := MatchSim.new()
	a.setup(entries, "", false, false, 404, false, 3, false, false, "ai")
	var brains := brains_for(a, 81)
	var guard := 0
	while a.sim.phase != RoundSim.Phase.FIGHT and guard < 2000:
		a.step(frames_of(bot_inputs(a, brains)))
		guard += 1
	for i in 60:
		a.step(frames_of(bot_inputs(a, brains)))
	var ai := a.sim.boss as AiBoss
	var hz := a.sim.hazard as ServerShrine
	ai.phase = 3
	ai.health = ai.max_health * 0.3
	ai._change_arena(a.sim, 2)
	hz.raise_firewalls([-7.0, 7.0], 0.5)
	ai.part_health[AiBoss.part_index("antenna")] = 0.0
	ai.plug_out[2] = 6.0
	ai.begin_pattern(a.sim, AiBoss.Pattern.ADS)
	for i in 60:
		a.step(frames_of(bot_inputs(a, brains)))
	ai.desperate_left = 8.0
	ai.panics = 1
	ai.begin_pattern(a.sim, AiBoss.Pattern.UNDO)
	var b := SimState.restore(SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))) as MatchSim
	var differ := 0
	var saved: Array = []
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var in_play := {"ads": 0, "tiles": 0, "fire": 0, "undo": 0, "hist": 0}
	for i in 600:
		if a.finished:
			break
		var inp := bot_inputs(a, brains)
		if i == 10:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			in_play["ads"] = ai.ads_up()
			in_play["tiles"] = hz.tile_state.count(ServerShrine.Tile.WARN) + hz.tiles_gone()
			in_play["fire"] = hz.fire_x.size()
			in_play["hist"] = ai.hist_count
		a.step(frames_of(inp))
		b.step(frames_of(inp))
		in_play["undo"] = int(in_play["undo"]) + Kit_of(a.events, "ai_ctrl_z")
		if sum_of(a) != sum_of(b):
			differ += 1
		if i >= 10 and i < 210:
			replay.append(inp)
			after.append(sum_of(a))
	var c := SimState.restore(saved) as MatchSim
	var restored_ok := true
	for i in replay.size():
		c.step(frames_of(replay[i]))
		if sum_of(c) != after[i]:
			restored_ok = false
	t.check(differ == 0, "two simulations never differ (%d ticks did)" % differ)
	t.check(restored_ok, "restored mid-fight, it carries on exactly")
	t.check(int(in_play["ads"]) > 0 and int(in_play["tiles"]) > 0 and int(in_play["fire"]) > 0 and int(in_play["hist"]) > 0
		and int(in_play["undo"]) > 0, "saved with ads %d, tiles %d, firewalls %d, %d ticks of history, then a Ctrl+Z" % [
			in_play["ads"], in_play["tiles"], in_play["fire"], in_play["hist"]])
	t.done()


static func Kit_of(evs: Array, type: String) -> int:
	return evs.filter(func(e: Dictionary) -> bool: return String(e["t"]) == type).size()


## Gongball 2v2 with bots for a long stretch (gongs, kickoffs, carries):
## same inputs, same checksums, and a restored state carries on the same.
func test_determinism_gong_golf() -> void:
	print("rollback: Gongball stays deterministic through gongs and kickoffs")
	var entries: Array = []
	var picks := ["rhino", "mouse", "kangaroo", "duck"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i], "team": i % 2})
	var a := MatchSim.new()
	a.setup(entries, Rules.RANDOM_ARENA, false, true, 77, false, 1, true)
	var b := MatchSim.new()
	b.setup(entries, Rules.RANDOM_ARENA, false, true, 77, false, 1, true)
	var brains := brains_for(a, 5)
	var differ := 0
	var saved: Array = []
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var goals := 0
	for i in 2400:
		var inp := bot_inputs(a, brains)
		if i == 1200:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
		a.step(frames_of(inp))
		b.step(frames_of(inp))
		goals += a.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "gong_goal").size()
		if sum_of(a) != sum_of(b):
			differ += 1
		if i >= 1200 and i < 1400:
			replay.append(inp)
			after.append(sum_of(a))
	var c := SimState.restore(saved) as MatchSim
	var same := true
	for i in replay.size():
		c.step(frames_of(replay[i]))
		same = same and sum_of(c) == after[i]
	t.check(a.gong_golf and differ == 0, "2400 ticks, checksums never differ (%d did; %d gongs)" % [differ, goals])
	t.check(same, "a restored state carries on exactly like the original")
	t.done()


## Golf-Fu's winding holes (a "path"): four bots on each, two simulations
## stepped side by side, and a save mid-hole restored and replayed.
func test_determinism_golf_fu_winding_holes() -> void:
	print("rollback: Golf-Fu's winding holes are the same on every peer and restore mid-hole")
	var entries: Array = []
	var picks := ["elephant", "duck", "monkey", "frog"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	for hole: String in Rules.GOLF_FU_COURSES:
		if not GolfFu.winds(Rules.GOLF_FU_COURSES[hole]):
			continue
		var a := MatchSim.new()
		a.setup(entries, hole, false, false, 61, false, 1, false, true)
		var b := MatchSim.new()
		b.setup(entries, hole, false, false, 61, false, 1, false, true)
		var brains := brains_for(a, 9)
		var differ := 0
		var saved: Array = []
		var replay: Array[Dictionary] = []
		var after: Array[int] = []
		var strokes := 0
		for i in 1800:
			var inp := bot_inputs(a, brains)
			if i == 900:
				saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			a.step(frames_of(inp))
			b.step(frames_of(inp))
			if sum_of(a) != sum_of(b):
				differ += 1
			if i >= 900 and i < 1100:
				replay.append(inp)
				after.append(sum_of(a))
			# Strokes played on this hole (the course moves on once it is holed).
			var course := a.sim.hazard as GolfFu
			if course != null and course.arena_id == hole:
				var now := 0
				for id: int in course.strokes:
					now += int(course.strokes[id])
				strokes = maxi(strokes, now)
		var c := SimState.restore(saved) as MatchSim
		var same := true
		for i in replay.size():
			c.step(frames_of(replay[i]))
			same = same and sum_of(c) == after[i]
		t.check(a.golf_fu and differ == 0, "%s: 1800 ticks, checksums never differ (%d did; %d strokes)" % [hole, differ, strokes])
		t.check(same, "%s: a restored state carries on exactly like the original" % hole)
		t.check(strokes >= 8, "%s: four bots play their shots on it (%d strokes)" % [hole, strokes])
	t.done()


## The course engine's moving parts on the test hole (Rules.GOLF_FU_TEST_COURSES):
## tapering widths, furniture placed along the path, a ball rolled off a
## rail-less stretch (a Dunk) and a golfer knocked off (back where it went
## off), with saves restored mid-Dunk and mid-Ring-out.
func test_determinism_golf_fu_engine_test_hole() -> void:
	print("rollback: Golf-Fu's Dunk and Ring-out return are the same on every peer and restore mid-wait")
	var entries: Array = []
	var picks := ["elephant", "duck", "monkey", "frog"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	var a := MatchSim.new()
	a.setup(entries, "dojo", false, false, 17, false, 1, false, true, "", 0, "proving_ground")
	var b := MatchSim.new()
	b.setup(entries, "dojo", false, false, 17, false, 1, false, true, "", 0, "proving_ground")
	var brains := brains_for(a, 4)
	var differ := 0
	var saves := {}  # tick -> saved state
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var dunks := 0
	var returns := 0
	var ringouts := 0
	var lost_at_save := false
	var out_at_save := false
	for i in 900:
		if a.sim.phase == RoundSim.Phase.FIGHT and (i == 400 or i == 600):
			for m: MatchSim in [a, b]:
				var course := m.sim.hazard as GolfFu
				var spec := course.layout()
				if i == 400:
					# Ball 1 off the first leg's rail-less inside edge.
					var at := GolfFu.path_point(spec, 30.0, -3.0)
					var ball := course.ball_for(1)
					ball.pos = Vector3(at.x, 0, at.y)
					ball.vel = Vector3(0, 0, -9)
				else:
					var f: Fighter = m.sim.fighters[2]
					var at := GolfFu.path_point(spec, 30.0, -4.5)
					f.pos = Vector3(at.x, 0, at.y)
					f.apply_hit(Vector2(0, -1), 1.0, 2.0)
		# A save as soon as ball 1 is lost, and as soon as fighter 2 is out.
		var lost_now := (a.sim.hazard as GolfFu).is_lost(1) if a.sim.hazard is GolfFu else false
		if (lost_now and not lost_at_save) or (a.sim.ringout_times.has(2) and not out_at_save):
			saves[i] = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			lost_at_save = lost_at_save or lost_now
			out_at_save = out_at_save or a.sim.ringout_times.has(2)
		var inp := bot_inputs(a, brains)
		a.step(frames_of(inp))
		b.step(frames_of(inp))
		for ev: Dictionary in a.events:
			match String(ev["t"]):
				"golf_fu_dunk":
					dunks += 1
				"golf_fu_return":
					returns += 1
				"ringout":
					ringouts += 1
		if sum_of(a) != sum_of(b):
			differ += 1
		replay.append(inp)
		after.append(sum_of(a))
	t.check(a.golf_fu and differ == 0, "900 ticks, checksums never differ (%d did)" % differ)
	t.check(dunks >= 1 and returns >= 1 and ringouts >= 1 and lost_at_save and out_at_save,
		"a Dunk (%d), its return (%d) and a Ring-out (%d) happened, saves taken in both waits (%s, %s)" % [dunks, returns, ringouts, lost_at_save, out_at_save])
	for tick: int in saves:
		var c := SimState.restore(saves[tick]) as MatchSim
		var same := true
		# Up to the next scripted change, which the replay does not make.
		for i in range(tick, mini(tick + 150 if tick >= 600 else 600, replay.size())):
			c.step(frames_of(replay[i]))
			same = same and sum_of(c) == after[i]
		t.check(same, "restored at tick %d, it carries on exactly like the original" % tick)
	t.done()


## The rebuilt Bamboo Bend (its walled gauntlet) and the test hole's floor
## pieces: a ball Dunked off the Plank and a golfer knocked off the Bridge
## (back at its entry end), with a save restored after them.
func test_determinism_golf_fu_bridges_walls_and_new_bamboo_bend() -> void:
	print("rollback: Golf-Fu's Bridges, walls and the new Bamboo Bend are the same on every peer")
	for hole: String in ["new_bamboo_bend", "proving_ground"]:
		var got := GolfFuTestKit.rollback(t, hole, 1500, _off_the_plank_and_bridge if hole == "proving_ground" else Callable())
		t.check(int(got["strokes"]) >= 6 and (hole != "proving_ground" or (int(got["dunks"]) >= 1 and int(got["ringouts"]) >= 1)),
			"%s: bots play (%d strokes); off the Plank and the Bridge (%d Dunks, %d Ring-outs)" % [hole, got["strokes"],
				got["dunks"], got["ringouts"]])
	t.done()


## proving_ground at tick 300: a ball sent off the Plank's side, a fighter
## knocked off the Bridge's.
func _off_the_plank_and_bridge(m: MatchSim, tick: int) -> void:
	if tick != 300:
		return
	var course := m.sim.hazard as GolfFu
	var plank: Dictionary = course.layout()["floors"][1]
	var bridge: Dictionary = course.layout()["floors"][0]
	var on := (plank["a"] as Vector2).lerp(plank["b"], 0.3)
	var ball := course.ball_for(1)
	ball.pos = Vector3(on.x, 0, on.y)
	var side: Vector2 = (plank["dir"] as Vector2).orthogonal() * 5.0
	ball.vel = Vector3(side.x, 0, side.y)
	var mid := (bridge["a"] as Vector2).lerp(bridge["b"], 0.5)
	var f: Fighter = m.sim.fighters[3]
	f.pos = Vector3(mid.x, 0, mid.y)
	f.apply_hit((bridge["dir"] as Vector2).orthogonal(), 1.0, 2.0)


## Every gimmick family's own test holes (GolfFuGimmick.test_holes), found
## from the family files: nobody edits this test to add one.
func test_determinism_every_gimmick_test_hole() -> void:
	print("rollback: every gimmick family's test hole is the same on every peer")
	var holes := GolfFuTestKit.family_test_holes()
	for hole in holes:
		var got := GolfFuTestKit.rollback(t, hole, 900)
		t.check(int(got["strokes"]) >= 2, "%s: bots play (%d strokes)" % [hole, got["strokes"]])
	t.check(not holes.is_empty(), "%d family test holes (%s)" % [holes.size(), ", ".join(holes)])
	t.done()


## Golf-Fu's Front-runner (glossary) on the test hole: a golfer moved far
## ahead lights the lantern, its walk back to its ball blows it out; every peer
## agrees, and a save taken while it is lit carries on exactly.
func test_determinism_golf_fu_front_runner() -> void:
	print("rollback: Golf-Fu's Front-runner is the same on every peer and restores while lit")
	var entries: Array = []
	var picks := ["tiger", "duck", "panda"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	var a := MatchSim.new()
	a.setup(entries, "dojo", false, false, 23, false, 1, false, true, "", 0, "proving_ground")
	var b := MatchSim.new()
	b.setup(entries, "dojo", false, false, 23, false, 1, false, true, "", 0, "proving_ground")
	var brains := brains_for(a, 6)
	var differ := 0
	var saved: Array = []
	var saved_at := -1
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var lit := 0
	var blown := 0
	var moved := false
	for i in 600:
		if not moved and a.sim.phase == RoundSim.Phase.FIGHT:
			moved = true
			for m: MatchSim in [a, b]:
				var course := m.sim.hazard as GolfFu
				var at := GolfFu.path_point(course.layout(), 45.0, 0.0)
				(m.sim.fighters[1] as Fighter).pos = Vector3(at.x, 0, at.y)
				course.footing[1] = at
				course._footing_s[1] = 45.0
		if saved_at < 0 and a.sim.front_runner != RoundSim.NO_FRONT_RUNNER:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			saved_at = i
		var inp := bot_inputs(a, brains)
		a.step(frames_of(inp))
		b.step(frames_of(inp))
		for ev: Dictionary in a.events:
			if String(ev["t"]) == "front_runner":
				if bool(ev["on"]):
					lit += 1
				else:
					blown += 1
		if sum_of(a) != sum_of(b):
			differ += 1
		replay.append(inp)
		after.append(sum_of(a))
	t.check(a.golf_fu and differ == 0, "600 ticks, checksums never differ (%d did)" % differ)
	t.check(lit >= 1 and blown >= 1 and saved_at >= 0,
		"the lantern lit (%d) and blew out (%d), and a save was taken while lit (tick %d)" % [lit, blown, saved_at])
	if saved_at >= 0:
		var c := SimState.restore(saved) as MatchSim
		var same := (c.sim.fighters[1] as Fighter).front_runner
		for i in range(saved_at, replay.size()):
			c.step(frames_of(replay[i]))
			same = same and sum_of(c) == after[i]
		t.check(same, "restored while lit, it carries on exactly like the original")
	t.done()


## Golf-Fu: a golfer knocked across the void onto another Leg is rung out as
## it lands (Rules.GOLF_FU_SKIP_GUARD) and comes back where it left; every
## peer agrees, and a save taken while it waits carries on exactly.
func test_determinism_golf_fu_leg_skip() -> void:
	print("rollback: Golf-Fu's Ring-out for landing on another Leg is the same on every peer")
	var entries: Array = []
	var picks := ["bear", "tiger", "duck"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	var a := MatchSim.new()
	a.setup(entries, "dojo", false, false, 31, false, 1, false, true, "", 0, "proving_ground")
	var b := MatchSim.new()
	b.setup(entries, "dojo", false, false, 31, false, 1, false, true, "", 0, "proving_ground")
	var brains := brains_for(a, 8)
	var differ := 0
	var saved: Array = []
	var saved_at := -1
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var skips := 0
	var knocked := false
	for i in 420:
		if not knocked and a.sim.phase == RoundSim.Phase.FIGHT:
			knocked = true
			for m: MatchSim in [a, b]:
				var course := m.sim.hazard as GolfFu
				var at := GolfFu.path_point(course.layout(), 30.0, -2.5)
				var f: Fighter = m.sim.fighters[2]
				f.pos = Vector3(at.x, 0, at.y)
				course.footing[2] = at
				course._footing_s[2] = 30.0
				f.balance = 40.0
				f.apply_hit(Vector2(0, -1), 1.0, 1.1 * Rules.GOLF_FU_KNOCK_MULT)
		if saved_at < 0 and skips > 0:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
			saved_at = i
		var inp := bot_inputs(a, brains)
		a.step(frames_of(inp))
		b.step(frames_of(inp))
		for ev: Dictionary in a.events:
			if String(ev["t"]) == "golf_fu_skip":
				skips += 1
		if sum_of(a) != sum_of(b):
			differ += 1
		replay.append(inp)
		after.append(sum_of(a))
	t.check(a.golf_fu and differ == 0, "420 ticks, checksums never differ (%d did)" % differ)
	t.check(skips >= 1 and saved_at >= 0, "a golfer landed on another Leg and was rung out (%d), saved while it waited" % skips)
	if saved_at >= 0:
		var c := SimState.restore(saved) as MatchSim
		var same := true
		for i in range(saved_at, replay.size()):
			c.step(frames_of(replay[i]))
			same = same and sum_of(c) == after[i]
		t.check(same, "restored while it waits to come back, it carries on exactly like the original")
	t.done()


func test_restore_into_keeps_the_object() -> void:
	print("rollback: restoring into the running MatchSim rewinds it in place")
	var m := make_match(["panda", "monkey", "duck", "frog"], "lantern_raft", 7)
	var inputs := record(m, 200, 3)
	var at := SimState.capture(m)
	var sum := sum_of(m)
	var more := record(m, 120, 4)
	t.check(sum_of(m) != sum, "the state moved on")
	var keep := m
	SimState.restore_into(m, at)
	t.check(m == keep and sum_of(m) == sum, "restored in place to the saved checksum")
	t.check(more.size() == 120 and inputs.size() == 200, "recorded the inputs")
	t.done()


# --- Rollback -----------------------------------------------------------------

## One player's inputs arrive late and out of order; the session predicts,
## rolls back and ends exactly where a session with every input on time does.
func test_late_inputs_roll_back_to_the_on_time_result() -> void:
	print("rollback: late inputs are rolled back to the same state as on-time inputs")
	var animals := ["rhino", "mouse", "crane", "tiger"]
	var rec := record(make_match(animals, "volcano_rim", 21), 900, 9)
	var on_time := RollbackSession.new(make_match(animals, "volcano_rim", 21))
	var late := RollbackSession.new(make_match(animals, "volcano_rim", 21))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pending: Array = []  # [due tick, tick, value] for fighter 2
	var sums_on := {}
	var sums_late := {}
	var fights := 0
	var fights_on := 0
	for i in rec.size():
		for id: int in rec[i]:
			on_time.add_canonical(id, i, int(rec[i][id]))
			if id == 2:
				pending.append([i + rng.randi_range(0, 7), i, int(rec[i][id])])
			else:
				late.add_canonical(id, i, int(rec[i][id]))
		pending.shuffle()
		for p: Array in pending.duplicate():
			if int(p[0]) <= i:
				late.add_canonical(2, int(p[1]), int(p[2]))
				pending.erase(p)
		on_time.advance()
		late.advance()
		sums_on.merge(on_time.checksums)
		sums_late.merge(late.checksums)
		for ev: Dictionary in late.take_ui_events():
			fights += 1 if String(ev["t"]) == "fight" else 0
		for ev: Dictionary in on_time.take_ui_events():
			fights_on += 1 if String(ev["t"]) == "fight" else 0
	for p: Array in pending:
		late.add_canonical(2, int(p[1]), int(p[2]))
	late.catch_up()
	sums_late.merge(late.checksums)
	var same := 0
	var differ := 0
	for k: int in sums_on:
		if sums_late.has(k):
			if int(sums_late[k]) == int(sums_on[k]):
				same += 1
			else:
				differ += 1
	t.check(late.rollbacks > 50, "the late session rolled back (%d times, %d ticks re-simulated, deepest %d)" % [
		late.rollbacks, late.resim_ticks, late.max_depth])
	t.check(same >= 25 and differ == 0, "every confirmed checksum matches the on-time session (%d same, %d differ)" % [same, differ])
	t.check(sum_of(late.match_sim) == sum_of(on_time.match_sim), "and the final state is identical")
	t.check(fights == fights_on and fights >= 1, "each Round's Hajime was shown once despite rollbacks (%d, %d on time)" % [fights, fights_on])
	t.check(late.stalls == 0, "a delay within the window never makes it wait")
	t.done()


func test_session_waits_past_the_window() -> void:
	print("rollback: a peer predicts at most the rollback window ahead, then waits")
	var s := RollbackSession.new(make_match(["panda", "bear"], "dojo", 1, false))
	var ran := 0
	for i in 30:
		s.add_canonical(1, i, 0)
		if s.advance():
			ran += 1
	t.check(ran == Rules.NET_ROLLBACK_WINDOW, "with fighter 2's inputs missing it ran %d ticks, then waited" % ran)
	for i in 30:
		s.add_canonical(2, i, 0)
	t.check(s.advance() and s.tick == ran + 1, "it goes on once they arrive")
	t.done()


# --- Peers over a lag simulator ---------------------------------------------------

## Delivers messages after a latency with jitter; drops unreliable ones (and
## ones overtaken by a newer one on the same line, like ENet's
## unreliable_ordered). Each message goes through var_to_bytes as on the wire.
class LagSim:
	var now: float = 0.0  ## ms
	var latency: float = 50.0  ## one way, ms
	var jitter: float = 0.0  ## +- ms
	var loss: float = 0.0
	var rng := RandomNumberGenerator.new()
	var sent: int = 0
	var lost: int = 0
	var bytes: int = 0
	var _queue: Array = []  ## [due, n, line, seq, reliable, callable, data]
	var _n: int = 0
	var _seq: Dictionary = {}
	var _rel_due: Dictionary = {}
	var _newest: Dictionary = {}

	func send(line: String, reliable: bool, cb: Callable, data: Variant) -> void:
		sent += 1
		var wire := var_to_bytes(data)
		bytes += wire.size()
		if not reliable and rng.randf() < loss:
			lost += 1
			return
		var due := now + latency + rng.randf_range(-jitter, jitter)
		var key := line + ("/r" if reliable else "/u")
		if reliable:
			due = maxf(due, float(_rel_due.get(key, 0.0)))
			_rel_due[key] = due
		var s := int(_seq.get(key, 0))
		_seq[key] = s + 1
		_queue.append([due, _n, key, s, reliable, cb, bytes_to_var(wire)])
		_n += 1

	func clear() -> void:
		_queue.clear()

	func update() -> void:
		_queue.sort_custom(func(a: Array, b: Array) -> bool:
			return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
		while not _queue.is_empty() and float(_queue[0][0]) <= now:
			var m: Array = _queue.pop_front()
			if not bool(m[4]):
				if int(_newest.get(m[2], -1)) > int(m[3]):
					continue  # overtaken: unreliable_ordered drops it
				_newest[m[2]] = int(m[3])
			(m[5] as Callable).call(m[6])


## One joined player: a ClientLink played by a bot, wired to the host through the LagSim.
class Peer:
	var id: int
	var link: ClientLink = null
	var brain: BotBrain
	var room: Room
	var lag: LagSim
	var sums: Dictionary = {}
	var spoil_at: int = -1  ## tick (of this peer) at which to feed it a wrong input (a desync)
	var spoiled_at: int = -1

	func _init(peer_id: int, host: Room, sim_lag: LagSim) -> void:
		id = peer_id
		room = host
		lag = sim_lag
		brain = BotBrain.new(peer_id * 7 + 3)

	func on_host(kind: String, data: Variant) -> void:
		match kind:
			"match_start":
				link = ClientLink.new(Room.match_from(data), id, int(data["delay"]))
				link.send = _to_host
				var l := lag
				link.clock = func() -> float: return l.now
			"relay":
				if link != null:
					link.receive_relay(data)
			"resync":
				if link != null:
					link.receive_resync(data)

	func _to_host(kind: String, data: Variant) -> void:
		var r := room
		var me := id
		if kind == "inputs":
			lag.send("c%d" % me, false, func(x: Variant) -> void: r.receive_inputs(me, x), data)
		else:
			lag.send("c%d" % me, true, func(x: Variant) -> void: r.receive_checksum(me, int(x[0]), int(x[1])), data)

	func tick() -> void:
		if link == null:
			return
		var s := link.session
		if spoil_at >= 0 and s.tick >= spoil_at and s.tick < spoil_at + 10:
			# Everyone else's inputs, decided wrongly here for a few ticks (one
			# alone may change nothing, on a fighter already out or stunned):
			# this peer drifts out of step.
			var bad := InputFrame.new()
			bad.signature = true
			bad.dodge = true
			bad.move = Vector2(1, 0) if s.tick % 2 == 0 else Vector2(0, -1)
			for other: int in s.ids():
				if other != id and s.add_canonical(other, s.known(other) + 1, bad.pack()):
					spoiled_at = maxi(spoiled_at, s.known(other))
		link.set_input(brain.think_in_sim(s.match_sim.sim, id))
		link.physics_tick()
		sums.merge(s.checksums)


## A whole run: a host Room (playing itself when `host_plays`, with `bots`
## bots) and `joined` joined players, over a LagSim; `ticks` ticks or until
## the Match ends. Returns the numbers.
func run_peers(host_plays: bool, bots: int, joined: int, latency: float, jitter: float, loss: float,
		ticks: int, seed_value: int, spoil := false) -> Dictionary:
	var lag := LagSim.new()
	lag.latency = latency
	lag.jitter = jitter
	lag.loss = loss
	lag.rng.seed = seed_value
	var room := Room.new("TEST")
	room._rng.seed = seed_value
	room.arena_choice = Rules.RANDOM_ARENA
	room.twists = true
	var animals: Array = Rules.ANIMALS.keys()
	var peers: Dictionary = {}
	room.clock = func() -> float: return lag.now
	room.send = func(peer: int, kind: String, data: Variant) -> void:
		if peers.has(peer):
			var p: Peer = peers[peer]
			lag.send("h%d" % peer, kind != "relay", func(x: Variant) -> void: p.on_host(kind, x), data)
	var host_brain := BotBrain.new(seed_value + 1)
	if host_plays:
		room.local_id = 1
		room.add_player(1, "Host", animals[seed_value % animals.size()])
	for i in joined:
		var id := 2 + i
		room.add_player(id, "P%d" % id, animals[(seed_value + 3 * id) % animals.size()])
		peers[id] = Peer.new(id, room, lag)
	if spoil:
		(peers[2] as Peer).spoil_at = 200
	for i in bots:
		room.add_bot()
	room.start_match()
	var host_sums := {}
	var frame_ms: Array[float] = []
	var n := 0
	while n < ticks and room.in_match:
		lag.now += TICK_MS
		lag.update()
		var t0 := Time.get_ticks_usec()
		for id: int in peers:
			(peers[id] as Peer).tick()
		frame_ms.append((Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, float(peers.size())))
		if host_plays and room.session != null:
			room.set_local_input(host_brain.think_in_sim(room.sim, 1))
		if room.session != null:
			host_sums.merge(room.session.checksums)
		room.tick()
		if room.session != null:
			host_sums.merge(room.session.checksums)
		n += 1
	var same := 0
	var differ := 0
	var differ_after := 0  # after the spoiled peer's resync had time to land
	var rollbacks := 0
	var resim := 0
	var deepest := 0
	var stalls := 0
	var waited := 0
	var rtt := 0.0
	var resyncs := 0
	var settle := -1
	for id: int in peers:
		var p: Peer = peers[id]
		if p.link == null:
			continue
		var s := p.link.session
		rollbacks += s.rollbacks
		resim += s.resim_ticks
		deepest = maxi(deepest, s.max_depth)
		stalls += s.stalls
		waited += p.link.ticks_waited
		rtt = maxf(rtt, p.link.rtt)
		resyncs += s.resyncs
		if p.spoiled_at >= 0:
			settle = p.spoiled_at + 3 * Rules.TICK_RATE
		for k: int in p.sums:
			if host_sums.has(k):
				if int(p.sums[k]) == int(host_sums[k]):
					same += 1
				else:
					differ += 1
					if settle >= 0 and k > settle:
						differ_after += 1
	frame_ms.sort()
	room.send = Callable()  # the closures hold the peers, which hold the Room: let them go
	room.clock = Callable()
	var result := {"ticks": n, "same": same, "differ": differ, "differ_after": differ_after, "rollbacks": rollbacks,
		"resim": resim, "deepest": deepest, "stalls": stalls, "waited": waited, "rtt_ticks": rtt,
		"stand_ins": room.stand_ins, "resyncs_sent": room.resyncs_sent, "resyncs": resyncs,
		"lost": lost_of(lag), "sent": lag.sent, "kb_per_s": lag.bytes / 1024.0 / (n * Rules.DT),
		"host_rollbacks": room.session.rollbacks if room.session != null else -1,
		"peer_ms_p50": frame_ms[frame_ms.size() / 2] if not frame_ms.is_empty() else 0.0,
		"peer_ms_max": frame_ms.back() if not frame_ms.is_empty() else 0.0,
		"match_over": not room.in_match}
	for id: int in peers:  # break the Peer -> ClientLink -> send -> Peer cycles
		var p: Peer = peers[id]
		if p.link != null:
			p.link.send = Callable()
			p.link.clock = Callable()
		p.room = null
	peers.clear()
	lag.clear()
	return result


func lost_of(lag: LagSim) -> int:
	return lag.lost


func report(label: String, r: Dictionary) -> String:
	return "%s: %d ticks, %d checksums agree, %d differ; rollbacks %d (avg %.1f ticks, deepest %d), waits %d, " % [
		label, r["ticks"], r["same"], r["differ"], r["rollbacks"],
		float(r["resim"]) / maxf(1.0, float(r["rollbacks"])), r["deepest"], r["waited"]] \
		+ "rtt %.1f ticks, stand-ins %d, resyncs %d, %d/%d packets lost, %.1f KiB/s, peer tick p50 %.2f ms max %.2f ms" % [
		r["rtt_ticks"], r["stand_ins"], r["resyncs_sent"], r["lost"], r["sent"], r["kb_per_s"],
		r["peer_ms_p50"], r["peer_ms_max"]]


func test_peers_dedicated_host_two_players() -> void:
	print("rollback: a dedicated host and two players, 40 ms each way, jitter and loss")
	var r := run_peers(false, 0, 2, 40.0, 10.0, 0.02, 1500, 3)
	print("  ", report("2 players", r))
	t.check(r["same"] > 50 and r["differ"] == 0, "every peer's checksums match the host's")
	t.check(int(r["resyncs_sent"]) == 0 and int(r["stand_ins"]) == 0, "no resync and no stand-in input was needed")
	t.check(int(r["waited"]) <= 5, "the players hardly ever waited for inputs (%d ticks)" % r["waited"])
	t.check(int(r["rollbacks"]) > 0, "the players rolled back")
	t.done()


func test_peers_player_host_bot_and_two_players() -> void:
	print("rollback: a hosting player, a bot and two players, 80 ms each way, heavy jitter and 5% loss")
	var r := run_peers(true, 1, 2, 80.0, 30.0, 0.05, 1500, 8)
	print("  ", report("host+bot+2", r))
	t.check(r["same"] > 50 and r["differ"] == 0, "every peer's checksums match the host's")
	t.check(int(r["resyncs_sent"]) == 0, "no resync was needed")
	t.check(int(r["deepest"]) <= Rules.NET_ROLLBACK_WINDOW, "no rollback deeper than the window")
	t.check(int(r["waited"]) <= 30, "the players seldom waited for inputs (%d ticks)" % r["waited"])
	t.done()


func test_peers_four_players_bad_connection() -> void:
	print("rollback: a hosting player and three players, 120 ms each way, jitter and 10% loss")
	var r := run_peers(true, 0, 3, 120.0, 40.0, 0.10, 1500, 13)
	print("  ", report("4 players", r))
	t.check(r["same"] > 50 and r["differ"] == 0, "every peer's checksums match the host's")
	t.check(int(r["resyncs_sent"]) == 0, "no resync was needed")
	t.done()


func test_peers_whole_match_ends_for_everyone() -> void:
	print("rollback: a whole Match between a hosting player and a joined player ends with one result")
	var r := run_peers(true, 0, 1, 30.0, 5.0, 0.01, 60 * 60 * Rules.TICK_RATE, 2)
	print("  ", report("full match", r))
	t.check(bool(r["match_over"]), "the Match ended")
	t.check(r["differ"] == 0 and r["same"] > 50, "and every checksum on the way agreed")
	t.done()


func test_peers_desync_is_detected_and_resynced() -> void:
	print("rollback: a peer that drifts out of step is caught by checksum and gets the host's state")
	var r := run_peers(false, 1, 2, 40.0, 10.0, 0.02, 900, 5, true)
	print("  ", report("desync", r))
	t.check(int(r["differ"]) > 0, "the spoiled peer's checksum differed from the host's")
	t.check(int(r["resyncs_sent"]) >= 1 and int(r["resyncs"]) >= 1, "the host sent its state and the peer took it")
	t.check(int(r["differ_after"]) == 0, "after the resync its checksums agree again")
	t.done()


## Esc in a Match (Net.end_match): the host stops the Match for everyone, no
## winner, back to fighter select; a new Match can start right away.
func test_end_match_early_returns_everyone_to_the_lobby() -> void:
	print("rollback: a player's Esc ends the Match for the whole Room, no winner")
	var room := Room.new("TEST")
	var sent: Array = []
	room.send = func(peer: int, kind: String, data: Variant) -> void: sent.append([peer, kind, data])
	room.local_id = 1
	room.add_player(1, "Host", "panda")
	room.add_player(2, "P2", "tiger")
	room.add_bot()
	room.start_match()
	for i in 40:
		room.tick()
	sent.clear()
	room.end_match_early()
	room.tick()  # nothing to run, and no error
	var lobby := sent.filter(func(m: Array) -> bool:
		return String(m[1]) == "room_state" and String((m[2] as Dictionary)["phase"]) == "lobby")
	t.check(not room.in_match and room.session == null and room.match_winner == Room.NO_ONE,
		"the Match is over with no winner")
	t.check(lobby.size() == 2, "both players were sent the lobby (%d)" % lobby.size())
	t.check(room.start_match() == "" and room.in_match and room.session != null, "and a new Match starts")
	room.send = Callable()
	t.done()


# --- Cost -----------------------------------------------------------------------

func test_rollback_cost_fits_a_frame() -> void:
	print("rollback: re-simulating the window with four fighters mid-fight fits easily in a 60 Hz frame")
	var m := make_match(["panda", "rhino", "monkey", "duck"], "lantern_raft", 4)
	var rec := record(m, 300, 6)  # well into the fight
	var brains := brains_for(m, 77)
	var window := Rules.NET_ROLLBACK_WINDOW
	var inputs: Array[Dictionary] = []
	for i in window:
		inputs.append(bot_inputs(m, brains))
	var at := SimState.capture(m)
	var times: Array[float] = []
	var step_only: Array[float] = []
	for k in 60:
		var t0 := Time.get_ticks_usec()
		SimState.restore_into(m, at)
		for i in window:
			SimState.capture(m)  # a rollback saves every tick it re-simulates
			m.step(frames_of(inputs[i]))
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		SimState.restore_into(m, at)
		var t1 := Time.get_ticks_usec()
		for i in window:
			m.step(frames_of(inputs[i]))
		step_only.append((Time.get_ticks_usec() - t1) / 1000.0 / window)
	times.sort()
	step_only.sort()
	var median := times[times.size() / 2]
	var cap := 0.0
	for i in 50:
		var t2 := Time.get_ticks_usec()
		SimState.capture(m)
		cap += (Time.get_ticks_usec() - t2) / 1000.0
	print("  rollback of %d ticks, 4 fighters: median %.2f ms, worst %.2f ms; one tick %.3f ms, one save %.3f ms (%d recorded ticks)" % [
		window, median, times.back(), step_only[step_only.size() / 2], cap / 50.0, rec.size()])
	t.check(median < 8.0, "median %.2f ms, under half of a 16.7 ms frame" % median)
	t.done()
