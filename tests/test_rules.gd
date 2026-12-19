class_name RuleTests
extends SceneTree
## Rule tests for the shared simulation. Run with:
##   godot --headless --path . --script res://tests/test_rules.gd
##
## Each arena's hazard tests live in tests/hazards/test_<arena id>.gd (and
## some Twists' in tests/twists/test_<twist id>.gd): a
## RefCounted script with `var t: RuleTests`, whose test_* methods are found and
## run here. They use t.check(), t.frame(), t.fight_on() and the other helpers,
## and must call t.done() at the end of every test.

const HAZARD_TESTS := "res://tests/hazards"
## Rollback netcode tests (ADR 0011), run the same way as the hazard suites.
const NET_TESTS := "res://tests/net"
## Training's practice mode (ADR 0012).
const PRACTICE_TESTS := "res://tests/practice"
## Boss Rush and its Bosses (ADR 0014).
const BOSS_TESTS := "res://tests/boss"
## Twists (ADR 0005), one suite per Twist that needs more than a test or two.
const TWIST_TESTS := "res://tests/twists"

## Keeps hazard suites alive: a Callable alone does not hold its object.
var _suites: Array[Object] = []

var _failures := 0
var _finished := 0
var _done := 0


func _init() -> void:
	var tests: Array[Callable] = [
		test_walk_off_edge_is_ringout,
		test_low_balance_flies_further,
		test_hit_at_zero_balance_is_a_smash,
		test_parry_turns_swing_back,
		test_late_parry_gets_hit,
		test_missed_parry_locks_then_cools_down,
		test_parry_cancels_charge,
		test_dodge_avoids_hit,
		test_swing_hits_in_front_only,
		test_hit_drains_balance_and_it_recovers,
		test_last_standing_wins_after_window,
		test_simultaneous_ringout_is_draw,
		test_sudden_death_shrinks_arena,
		test_heavier_fighter_wins_shove,
		test_animals_set_archetype,
		test_roster_has_twelve_with_traits,
		test_trait_panda_parry_window,
		test_trait_bear_full_charge_drain,
		test_trait_rhino_shove,
		test_trait_elephant_reach_and_charge,
		test_trait_monkey_arc,
		test_trait_crane_dodge,
		test_trait_kangaroo_flat_knockback,
		test_trait_rabbit_dodge_cooldown,
		test_trait_mouse_charge,
		test_trait_frog_short_slide,
		test_trait_duck_charging_knockback,
		test_prediction_replay_every_animal,
		test_prediction_replay_matches_server,
		test_plain_arena_changes_nothing,
		test_prediction_replay_on_every_arena,
		test_hazard_can_block_a_swing,
		test_hazard_launch_and_drain,
		test_every_arena_view_builds,
		test_menu_button_diamonds_always_triangulate,
		test_every_animal_has_a_signature,
		test_signature_cooldown,
		test_signature_cancels_charge,
		test_sig_panda_avalanche_carries_then_flings,
		test_sig_panda_avalanche_bounces_off_the_edge,
		test_sig_panda_avalanche_is_parried,
		test_sig_panda_avalanche_spares_teammates,
		test_sig_bear_catch_hooks_reels_and_slaps,
		test_sig_bear_line_misses_off_its_aim,
		test_sig_bear_hook_is_parried,
		test_sig_bear_line_passes_teammates,
		test_sig_rhino_iron_wall_plows_through_and_stomps,
		test_sig_rhino_solid_cuts_the_charge_to_a_stomp,
		test_sig_rhino_charge_spares_teammates,
		test_sig_elephant_monsoon_pushes_and_lays_a_puddle,
		test_puddle_makes_fighters_slide,
		test_puddle_sync_and_prediction_replay,
		test_heavy_signature_bots,
		test_sig_tiger_bounces_three_times,
		test_sig_tiger_bounces_steer,
		test_sig_tiger_bounce_parried_ends_the_chain,
		test_sig_tiger_bounce_off_the_edge_strikes_nobody,
		test_sig_tiger_bounce_spares_teammates,
		test_sig_tiger_bounce_prediction_replay,
		test_sig_monkey_hair_clone_vanishes_untouchable,
		test_sig_monkey_decoy_pops_without_hurting_the_monkey,
		test_sig_monkey_decoy_spins_on_reappear,
		test_sig_monkey_decoy_spins_when_time_is_up,
		test_sig_monkey_decoy_spin_goes_through_a_parry,
		test_sig_monkey_staff_strike_on_swing,
		test_sig_monkey_staff_strike_drain,
		test_sig_monkey_staff_strike_is_parried,
		test_sig_monkey_decoy_pokes_too,
		test_sig_monkey_decoy_pokes_at_the_mouse,
		test_sig_monkey_decoy_poke_is_blocked_by_a_parry,
		test_sig_monkey_struck_in_the_windup,
		test_sig_monkey_decoy_spares_teammates,
		test_sig_monkey_hidden_from_opponents_in_snapshot,
		test_sig_monkey_room_snapshot_hides_it,
		test_sig_monkey_prediction_replay,
		test_sig_monkey_walks_off_hidden_is_ringout,
		test_sig_monkey_bots_are_fooled_and_use_it,
		test_sig_crane_lotus_dance_flings_strikers,
		test_sig_crane_lotus_dance_lasts_the_whole_dance,
		test_sig_crane_lotus_dance_catches_a_flash_cut,
		test_sig_crane_lotus_dance_rooted_and_teammates,
		test_sig_crane_lotus_dance_glides_slowly_and_replays,
		test_sig_kangaroo_pouch_punch_flurry_then_kick,
		test_sig_kangaroo_bound_is_fixed_and_armored,
		test_sig_kangaroo_dodge_clears_the_landing,
		test_sig_kangaroo_parried_punch_ends_the_flurry,
		test_sig_kangaroo_strike_interrupts_the_flurry,
		test_sig_kangaroo_bound_off_the_edge_falls,
		test_sig_kangaroo_bound_clears_gaps,
		test_sig_kangaroo_pouch_punch_spares_teammates,
		test_sig_kangaroo_pouch_punch_prediction_replay,
		test_sig_medium_bots_pick_their_moment,
		test_sig_rabbit_burrow_moves_hidden_and_pops,
		test_sig_mouse_scurry_is_fast_and_passes_through,
		test_sig_frog_tongue_pulls_in,
		test_sig_duck_flap_cuts_a_launch,
		test_parry_catches_a_signature,
		test_sig_dash_off_the_edge_is_ringout,
		test_prediction_replay_signatures,
		test_twists_off_unless_turned_on,
		test_twists_take_turns_and_stop_for_sudden_death,
		test_twist_coconut_strikes_under_it,
		test_twist_peach_restores_and_recharges,
		test_twist_gong_hits_harder,
		test_twist_sync_round_trip,
		test_parried_tongue_throws_frog_back,
		test_struck_on_windup_tick_does_not_slam,
		test_dash_strikes_after_a_dodge,
		test_gong_scales_parry_push_too,
		test_snapshot_compatibility,
		test_full_charge_spins_all_round_and_further,
		test_every_backdrop_stays_clear_of_the_arena,
		test_teammate_swing_does_nothing,
		test_opponent_swing_still_lands,
		test_teammate_signature_and_shockwave_spare_allies,
		test_team_round_win,
		test_room_bots_add_and_remove,
		test_room_teams_balance_and_switch,
		test_room_rematch_vote,
		test_room_end_match_early_is_no_rematch,
		test_settings_persist_and_clamp,
		test_bindings_defaults_and_labels,
		test_bindings_save_and_load,
		test_bindings_conflict_and_replace,
		test_bindings_reset,
		test_bindings_drive_the_pause_action,
		test_gamepad_stick_shaping,
		test_gamepad_maps_to_sim_input,
		test_gamepad_fallback_aim,
		test_gamepad_read_from_device,
		test_input_prompts_follow_the_device,
		test_rumble_for_events,
		test_controls_tab_rebinds,
		test_every_animal_has_a_shockwave_weaker_than_a_swing,
		test_shockwave_bear_aftershock_falls_off,
		test_shockwave_skips_the_fighter_the_strike_hit,
		test_shockwave_parry_rooted_and_airborne,
		test_shockwave_never_smashes,
		test_shockwave_elephant_gust_is_a_cone,
		test_shockwave_frog_lane_tugs_the_others,
		test_shockwave_rhino_stomp_tremor,
		test_shockwave_panda_bounce_and_mouse_trips,
		test_shockwave_rabbit_mound_pops_up,
		test_shockwave_start_waves,
		test_round_mist_clears_before_the_fight,
		test_flash_cut_needs_a_full_charge,
		test_flash_cut_dash_recovery_and_cooldown,
		test_flash_cut_is_untouchable_while_dashing,
		test_flash_cut_slices_each_once_sideways,
		test_flash_cut_bursts_at_its_end,
		test_flash_cut_is_weaker_than_a_spin_but_smashes,
		test_flash_cut_caught_by_a_parry,
		test_flash_cut_stops_at_a_stalk,
		test_flash_cut_off_the_edge_is_ringout,
		test_flash_cut_spares_a_teammate,
		test_flash_cut_path_for_hazards,
		test_flash_cut_prediction_replay,
		test_bot_flash_cuts_but_not_off_the_edge,
		test_light_rabbit_chord_stops_when_struck,
		test_light_rabbit_pop_parried_plays_no_chord,
		test_light_rabbit_prediction_replay,
		test_light_mouse_cheese_slows_opponents,
		test_light_mouse_cheese_spares_mouse_and_teammates,
		test_light_mouse_cheese_dries_up,
		test_light_mouse_cheese_snapshot_sync,
		test_light_mouse_cheese_slow_prediction_replay,
		test_light_frog_smack_is_parried,
		test_light_frog_tongue_reels_in_a_heavy,
		test_light_frog_smack_spares_a_teammate,
		test_light_duck_glide_is_long_and_steerable,
		test_light_duck_drops_early_and_whacks,
		test_light_duck_whack_is_parried,
		test_light_duck_glide_prediction_replay,
		test_light_signatures_spare_teammates,
		test_light_bots_use_their_signatures,
		test_recovery_saves_from_a_medium_hit_at_the_edge,
		test_recovery_once_per_airborne_time,
		test_recovery_refreshed_on_landing,
		test_recovery_disabled_after_a_smash,
		test_recovery_not_below_min_height,
		test_recovery_prediction_replay,
		test_recovery_can_be_hit_during_it,
		test_recovery_and_the_duck_glide,
		test_duck_glide_is_untouchable,
		test_duck_glides_back_from_off_the_stage,
		test_bots_use_recovery,
		test_combo_taps_chain_three_hits,
		test_combo_whiffs_still_chain,
		test_combo_window_lapse_ends_it,
		test_combo_charging_still_swings,
		test_combo_parry_ends_it,
		test_combo_finisher_knocks_back_more,
		test_combo_numbers_stay_under_a_full_charge,
		test_combo_mouse_finisher_passes_through,
		test_combo_elephant_sweep_hits_a_half_circle,
		test_combo_spares_teammates,
		test_combo_prediction_replay,
		test_combo_snapshot_round_trip,
		test_combo_bots_use_it,
		test_sig_armor_numbers,
		test_sig_startup_is_untouchable,
		test_sig_armor_drains_but_holds,
		test_sig_armor_smash_still_launches,
		test_sig_parry_turns_back_through_iframes_and_armor,
		test_sig_end_lag_is_open,
		test_sig_armor_holds_in_the_round,
		test_trait_unicorn_prance,
		test_unicorn_is_secret_but_valid,
		test_sig_unicorn_horn_beam_pushes_steadily,
		test_sig_unicorn_horn_beam_steers_a_little,
		test_sig_unicorn_horn_beam_is_parried,
		test_sig_unicorn_horn_beam_passes_a_dodge,
		test_sig_unicorn_horn_beam_armor,
		test_sig_unicorn_horn_beam_spares_teammates,
		test_sig_unicorn_horn_beam_smashes,
		test_combo_unicorn_dashes_through_and_turns_them_round,
		test_no_lambda_in_a_static_var,
		test_version_is_set,
	]
	if OS.get_environment("RULES_ONLY") != "":  # LOCAL-ONLY filter, not committed
		tests.clear()
	tests.append_array(_hazard_tests())
	for t in tests:
		if not t.is_valid():
			_failures += 1
			printerr("  FAIL test %s has no object to run on" % t.get_method())
			continue
		t.call()
		_finished += 1
	# A script error aborts a test function silently, so also require that
	# every test reached its final check.
	if _done != tests.size():
		_failures += 1
		printerr("  FAIL only %d of %d tests ran to the end (script error above?)" % [_done, tests.size()])
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		printerr("%d CHECK(S) FAILED" % _failures)
		quit(1)


func done() -> void:
	_done += 1


## Every test_* method of every script in tests/hazards/, tests/net/,
## tests/practice/, tests/boss/ and tests/twists/.
func _hazard_tests() -> Array[Callable]:
	var out: Array[Callable] = []
	for dir: String in [HAZARD_TESTS, NET_TESTS, PRACTICE_TESTS, BOSS_TESTS, TWIST_TESTS]:
		out.append_array(_suite_tests(dir))
	return out


func _suite_tests(dir: String) -> Array[Callable]:
	var out: Array[Callable] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for file: String in files:
		if not file.ends_with(".gd"):
			continue
		if OS.get_environment("RULES_ONLY") != "" and not file.contains(OS.get_environment("RULES_ONLY")):  # LOCAL-ONLY
			continue
		var script := load("%s/%s" % [dir, file]) as GDScript
		if script == null or not script.can_instantiate():
			_failures += 1
			printerr("  FAIL %s does not load (parse error above?)" % file)
			continue
		var suite: Object = script.new()
		suite.set("t", self)
		# A Callable does not keep a RefCounted alive, so hold the suite here.
		_suites.append(suite)
		for m in suite.get_method_list():
			var method_name := String(m["name"])
			if method_name.begins_with("test_") and (OS.get_environment("RULES_TEST") == "" or method_name.contains(OS.get_environment("RULES_TEST"))):
				out.append(Callable(suite, method_name))
	return out


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FAIL ", msg)


# --- helpers ----------------------------------------------------------------

func fighter(arch: String, pos: Vector3) -> Fighter:
	var f := Fighter.new()
	f.archetype = arch
	f.pos = pos
	return f


func frame(move := Vector2.ZERO, aim := Vector2.ZERO, swing := false, dodge := false, parry := false, sig := false) -> InputFrame:
	var f := InputFrame.new()
	f.signature = sig
	f.move = move
	f.aim = aim
	f.swing = swing
	f.dodge = dodge
	f.parry = parry
	return f


## A round already in the FIGHT phase with fighters 1 and 2 at the given spots.
func fight(p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "panda"}])
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## Like fight(), on the given arena (its hazard is live).
func fight_on(arena_id: String, p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "panda"}], arena_id)
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## Random but repeatable inputs, for prediction tests.
func random_inputs(count: int, seed_value: int) -> Array[InputFrame]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var inputs: Array[InputFrame] = []
	for i in count:
		inputs.append(frame(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0),
			Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			rng.randf() < 0.5, rng.randf() < 0.1, rng.randf() < 0.2))
	return inputs


## How far a fighter travels from a hit before it stands up again.
func knockback_distance(f: Fighter, charge: float) -> float:
	var start := f.pos
	f.apply_hit(Vector2(1, 0), charge, 1.0)
	for i in 300:
		f.step(frame(), Rules.DT, 1000.0)
		if f.state == Fighter.State.NORMAL:
			break
	return Vector2(f.pos.x - start.x, f.pos.z - start.z).length()


# --- tests ------------------------------------------------------------------

func test_walk_off_edge_is_ringout() -> void:
	print("walking off the edge is a ring-out")
	var sim := fight(Vector3(8.5, 0, 0), Vector3(-3, 0, 0))
	for i in 30:
		sim.step({1: frame(Vector2(1, 0))})
	var f: Fighter = sim.fighters[1]
	check(f.is_in() and not sim.ringout_times.has(1), "off-stage fighter has time to recover")
	for i in 60:
		sim.step({})
	check(sim.ringout_times.has(1), "ring-out recorded")
	check(not f.is_in(), "fighter is no longer in the round")
	for i in 60:
		sim.step({})
	check(f.state == Fighter.State.OUT, "fighter ends up OUT after falling")
	done()


func test_low_balance_flies_further() -> void:
	print("low balance means more knockback")
	var steady := fighter("medium", Vector3.ZERO)
	var wobbly := fighter("medium", Vector3.ZERO)
	wobbly.balance = 20.0
	var d1 := knockback_distance(steady, 1.0)
	var d2 := knockback_distance(wobbly, 1.0)
	check(d2 > d1 * 1.5, "balance 20 flies %.1fm vs %.1fm at full balance" % [d2, d1])
	done()


func test_hit_at_zero_balance_is_a_smash() -> void:
	print("a hit at zero balance is a Smash: launched far, off the arena")
	var shaky := fighter("medium", Vector3.ZERO)
	shaky.balance = 1.0
	shaky.apply_hit(Vector2(1, 0), 0.0, 1.0)
	check(not shaky.smashed, "a hit at balance 1 is not a Smash")
	var empty := fighter("medium", Vector3.ZERO)
	empty.balance = 0.0
	empty.apply_hit(Vector2(1, 0), 0.0, 1.0)
	check(empty.smashed, "a hit at balance 0 is a Smash")
	check(empty.vel.y > shaky.vel.y * 2.0, "a Smash launches much higher (%.1f vs %.1f m/s up)" % [empty.vel.y, shaky.vel.y])
	# The hardest possible Smash: a full-charge heavy swing on a light fighter.
	var light := fighter("light", Vector3.ZERO)
	light.balance = 0.0
	light.apply_hit(Vector2(1, 0), 1.0, float(Rules.archetype("heavy")["power"]))
	var flat := Vector2(light.vel.x, light.vel.z).length()
	check(flat <= Rules.KNOCKBACK_SPEED_MAX + 0.001, "the hardest Smash is capped at %.1f m/s (%.1f)" % [Rules.KNOCKBACK_SPEED_MAX, flat])
	var fresh := fighter("medium", Vector3.ZERO)
	fresh.balance = 0.0
	var d := knockback_distance(fresh, 0.0)
	check(d > Rules.ARENA_RADIUS * 2.0, "even the weakest Smash from the centre flies %.1fm, off the arena" % d)
	# A Kangaroo jab (barely moves anyone) on a heavy at 0%, from the far rim
	# across the Arena: it must still leave it, not land back on it at 0%.
	var heavy := fighter("heavy", Vector3(-Rules.ARENA_RADIUS + 0.5, 0, 0))
	heavy.balance = 0.0
	var start_x := heavy.pos.x
	heavy.apply_hit(Vector2(1, 0), 0.0, 0.55 * float(Rules.archetype("light")["power"]), 0.5, 0.3)
	check(heavy.smashed, "a jab on a heavy at 0% is a Smash")
	for i in 300:
		heavy.step(frame(), Rules.DT, Rules.ARENA_RADIUS)
		if not heavy.is_in() or heavy.state == Fighter.State.NORMAL:
			break
	check(heavy.state != Fighter.State.NORMAL,
		"the weakest Smash carries a heavy off the Arena (flew %.1fm)" % (heavy.pos.x - start_x))
	# The same across the widest Arena (the Gongball pitch), within the speed cap.
	var wide := Rules.GONG_ARENA_RADIUS
	var far := fighter("heavy", Vector3(-wide + 0.5, 0, 0))
	far.balance = 0.0
	far.apply_hit(Vector2(1, 0), 0.0, 0.5, 0.5, 0.3, false, wide)
	check(Vector2(far.vel.x, far.vel.z).length() <= Rules.KNOCKBACK_SPEED_MAX + 0.001, "a wide-Arena Smash keeps under the speed cap")
	for i in 600:
		far.step(frame(), Rules.DT, wide)
		if not far.is_in() or far.state == Fighter.State.NORMAL:
			break
	check(far.state != Fighter.State.NORMAL, "the weakest Smash clears a %.0fm-wide Arena too" % (wide * 2.0))
	# Whatever stops a Smashed fighter on the Arena, it still goes out.
	for stopped_in in [Fighter.State.KNOCKBACK, Fighter.State.NORMAL]:
		var held := fighter("heavy", Vector3.ZERO)
		held.balance = 0.0
		held.apply_hit(Vector2(1, 0), 0.0, 0.3, 0.5, 0.0)
		held.pos = Vector3(1.0, 0.0, 0.5)  # stopped dead mid-Arena, as by a hold or a solid
		held.vel = Vector3.ZERO
		held.state = stopped_in
		var copy := fighter("heavy", Vector3.ZERO)
		copy.apply_array(held.to_array())
		check(copy.smash_out, "the Smash's way out is in the snapshot (rollback keeps it)")
		var fell := false
		for i in 400:
			held.step(frame(), Rules.DT, Rules.ARENA_RADIUS)
			fell = fell or held.just_fell
			if not held.is_in():
				break
		check(fell and not held.is_in(), "a Smashed fighter stopped on the Arena (%s) is still rung out" % Fighter.State.keys()[stopped_in])
	done()


## Fighter 1 charges a swing at fighter 2, who taps parry `early_ticks` before
## the release. Returns the round after the release tick.
func parry_duel(early_ticks: int, gong := false) -> RoundSim:
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	if gong:
		force_twist(sim, "gong")
	var aim := Vector2(0, -1)
	var parry_from := 12 - early_ticks
	for i in 12:
		sim.step({1: frame(Vector2.ZERO, aim, true), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, i >= parry_from)})
	sim.step({1: frame(Vector2.ZERO, aim, false), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	return sim


func test_parry_turns_swing_back() -> void:
	print("a parry in time turns the swing back on the attacker")
	var sim := parry_duel(2)
	var attacker: Fighter = sim.fighters[1]
	var parrier: Fighter = sim.fighters[2]
	check(attacker.state == Fighter.State.KNOCKBACK and attacker.vel.z > 0.0, "attacker is pushed back, away from the parrier")
	check(attacker.balance < Rules.BALANCE_MAX, "attacker loses balance")
	check(parrier.state == Fighter.State.NORMAL and is_equal_approx(parrier.balance, Rules.BALANCE_MAX),
		"parrier is untouched and free to act")
	var kinds: Array = sim.events.map(func(e: Dictionary) -> String: return String(e["t"]))
	check(kinds.has("parry") and not kinds.has("hit"), "the round reports a parry, not a hit")
	done()


func test_late_parry_gets_hit() -> void:
	print("a parry pressed too early has closed by the time the swing lands")
	var sim := parry_duel(int(Rules.PARRY_WINDOW * Rules.TICK_RATE) + 3)
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "parrier is hit")
	check((sim.fighters[1] as Fighter).state == Fighter.State.SWING, "attacker is unaffected")
	done()


func test_missed_parry_locks_then_cools_down() -> void:
	print("a missed parry locks the fighter, then has a cooldown")
	var f := fighter("medium", Vector3.ZERO)
	var parry := frame(Vector2(1, 0), Vector2.ZERO, false, false, true)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY, "tapping parry starts a parry")
	check(f.pos == Vector3.ZERO, "cannot walk while parrying")
	for i in int((Rules.PARRY_WINDOW + Rules.PARRY_RECOVERY) * Rules.TICK_RATE) + 1:
		f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "parry ends after window + recovery, even when held")
	f.step(frame(), Rules.DT, 100.0)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "cannot parry again during the cooldown")
	for i in int(Rules.PARRY_COOLDOWN * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 100.0)
	f.step(parry, Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY, "can parry again after the cooldown")
	done()


func test_parry_cancels_charge() -> void:
	print("parrying mid-charge cancels the swing (a feint)")
	var f := fighter("medium", Vector3.ZERO)
	for i in 5:
		f.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
	f.step(frame(Vector2.ZERO, Vector2.ZERO, true, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.PARRY and f.charge == 0.0, "charge is dropped for the parry")
	f.step(frame(), Rules.DT, 100.0)
	check(f.released_swing < 0.0, "releasing the button afterwards swings nothing")
	done()


func test_dodge_avoids_hit() -> void:
	print("dodge avoids a hit")
	var f := fighter("medium", Vector3.ZERO)
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.DODGE, "pressing dodge starts a dodge")
	check(not f.apply_hit(Vector2(1, 0), 1.0, 1.0), "hit during dodge is ignored")
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	for i in 30:
		f.step(frame(Vector2.ZERO, Vector2.ZERO, false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL, "holding dodge does not chain dodges")
	done()


func swing_at(sim: RoundSim, hold_ticks: int, aim: Vector2) -> void:
	for i in hold_ticks:
		sim.step({1: frame(Vector2.ZERO, aim, true)})
	sim.step({1: frame(Vector2.ZERO, aim, false)})


func test_swing_hits_in_front_only() -> void:
	print("a swing hits only in front, within reach")
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	swing_at(sim, 10, Vector2(0, -1))
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "target in front is launched")
	var behind := fight(Vector3.ZERO, Vector3(0, 0, 1.5))
	swing_at(behind, 10, Vector2(0, -1))
	check((behind.fighters[2] as Fighter).state == Fighter.State.NORMAL, "target behind is not hit")
	var far := fight(Vector3.ZERO, Vector3(0, 0, -4.0))
	swing_at(far, 10, Vector2(0, -1))
	check((far.fighters[2] as Fighter).state == Fighter.State.NORMAL, "target out of reach is not hit")
	done()


func test_hit_drains_balance_and_it_recovers() -> void:
	print("hits drain balance, which slowly recovers")
	var f := fighter("medium", Vector3.ZERO)
	f.apply_hit(Vector2(1, 0), 1.0, 1.0)
	var after_hit := f.balance
	check(is_equal_approx(after_hit, Rules.BALANCE_MAX - Rules.DRAIN_MAX), "full swing drains %.0f" % Rules.DRAIN_MAX)
	for i in int(1.0 * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 1000.0)
	check(is_equal_approx(f.balance, after_hit), "no recovery right after a hit")
	for i in int((Rules.BALANCE_REGEN_DELAY + 1.0) * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 1000.0)
	check(f.balance > after_hit, "balance recovers later")
	done()


func test_last_standing_wins_after_window() -> void:
	print("last fighter standing wins once the draw window passes")
	var sim := fight(Vector3(8.95, 0, 0), Vector3(-3, 0, 0))
	sim.step({1: frame(Vector2(1, 0))})
	check(sim.phase == RoundSim.Phase.FIGHT, "round not decided at the instant of the ring-out")
	for i in 100:
		sim.step({})
	check(sim.phase == RoundSim.Phase.OVER and sim.winner == 2 and not sim.is_draw, "fighter 2 wins")
	done()


func test_simultaneous_ringout_is_draw() -> void:
	print("ring-outs within the draw window are a draw")
	var sim := fight(Vector3(8.95, 0, 0), Vector3(-8.0, 0, 0))
	sim.step({1: frame(Vector2(1, 0))})
	for i in 8:  # fighter 2 walks off ~0.27s later
		sim.step({2: frame(Vector2(-1, 0))})
	for i in 100:
		sim.step({})
	check(sim.phase == RoundSim.Phase.OVER and sim.is_draw, "round is a draw")
	check(sim.winner == RoundSim.NO_WINNER, "nobody wins a draw")
	done()


func test_sudden_death_shrinks_arena() -> void:
	print("sudden death shrinks the arena")
	var sim := fight(Vector3(1, 0, 0), Vector3(-1, 0, 0))
	sim.fight_time = Rules.SUDDEN_DEATH_AT - Rules.DT
	sim.step({})
	check(sim.sudden_death, "sudden death starts at %.0fs" % Rules.SUDDEN_DEATH_AT)
	for i in int(Rules.SUDDEN_DEATH_DURATION * Rules.TICK_RATE / 2.0):
		sim.step({})
	check(sim.arena_radius < Rules.ARENA_RADIUS - 2.0, "radius shrank to %.1f" % sim.arena_radius)
	done()


func test_sudden_death_waits_longer_with_more_stocks() -> void:
	print("sudden death waits longer with more Stocks")
	check(Rules.sudden_death_at(1) == Rules.SUDDEN_DEATH_AT, "one Stock: at %.0fs" % Rules.SUDDEN_DEATH_AT)
	check(Rules.sudden_death_at(5) > Rules.sudden_death_at(3) and Rules.sudden_death_at(3) > Rules.sudden_death_at(1),
		"more Stocks, later Sudden death (3: %.0fs, 5: %.0fs)" % [Rules.sudden_death_at(3), Rules.sudden_death_at(5)])
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "tiger"}], Rules.DEFAULT_ARENA, 3)
	sim.phase = RoundSim.Phase.FIGHT
	sim.fight_time = Rules.SUDDEN_DEATH_AT + 1.0
	sim.step({})
	check(not sim.sudden_death, "3 Stocks: no Sudden death yet at %.0fs" % sim.fight_time)
	sim.fight_time = Rules.sudden_death_at(3) - Rules.DT
	sim.step({})
	check(sim.sudden_death, "3 Stocks: Sudden death at %.0fs" % Rules.sudden_death_at(3))
	check(absf(sim.arena_radius - Rules.ARENA_RADIUS) < 0.1, "and the shrink starts from the full arena")
	done()


func test_heavier_fighter_wins_shove() -> void:
	print("sumo shove: the heavier fighter moves less")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "rabbit"}])
	sim.phase = RoundSim.Phase.FIGHT
	var heavy: Fighter = sim.fighters[1]
	var light: Fighter = sim.fighters[2]
	heavy.pos = Vector3(-0.4, 0, 0)
	light.pos = Vector3(0.4, 0, 0)
	# Lights are quicker on their feet, so the heavy wins the shove slowly.
	for i in 60:
		sim.step({1: frame(Vector2(1, 0)), 2: frame(Vector2(-1, 0))})
	check(heavy.pos.x > -0.2, "heavy pushed the light fighter back (heavy x = %.2f)" % heavy.pos.x)
	done()


## A fighter of the given animal (archetype and trait).
func animal_fighter(animal_name: String, pos: Vector3) -> Fighter:
	var f := Fighter.new()
	f.set_animal(animal_name)
	f.pos = pos
	return f


## A round in the FIGHT phase between two animals at the given spots.
func duel(a1: String, a2: String, p1: Vector3, p2: Vector3) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": a1}, {"id": 2, "animal": a2}])
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## Fighter 1 swings at fighter 2 after holding for hold_ticks; returns fighter 2.
func duel_hit(attacker: String, target: String, hold_ticks: int, target_pos := Vector3(0, 0, -1.5)) -> Fighter:
	var sim := duel(attacker, target, Vector3.ZERO, target_pos)
	var aim := Vector2(0, -1)
	swing_at(sim, hold_ticks, aim)
	return sim.fighters[2]


func test_roster_has_twelve_with_traits() -> void:
	print("the roster: 12 open animals, 4 per archetype, and the secret one, each with a club and a trait")
	check(Rules.ANIMALS.size() == 13, "13 animals (%d)" % Rules.ANIMALS.size())
	check(Rules.pickable_animals().size() == 12 and not Rules.pickable_animals().has("unicorn"),
		"12 open to pick; the secret one is not")
	check(Rules.pickable_animals(true).size() == 13 and Rules.pickable_animals(true).back() == "unicorn",
		"unlocked, all 13, Princess Sparkle last")
	check(Rules.is_secret("unicorn") and not Rules.is_secret("panda") and not Rules.is_secret("dragon"),
		"only the unicorn is secret")
	var per_arch := {}
	var clubs := {}
	var all_ok := true
	for n: String in Rules.ANIMALS:
		var a: Dictionary = Rules.ANIMALS[n]
		var arch := String(a["archetype"])
		if not Rules.is_secret(n):
			per_arch[arch] = int(per_arch.get(arch, 0)) + 1
		clubs[String(a["club"])] = true
		if not Rules.ARCHETYPES.has(arch) or String(a.get("trait", "")) == "" or not a.has("mods"):
			all_ok = false
			printerr("    %s is missing archetype, trait or mods" % n)
		for k: String in (a["mods"] as Dictionary):
			if not Rules.TRAIT_MODS.has(k):
				all_ok = false
				printerr("    %s has unknown trait mod %s" % [n, k])
	check(all_ok, "every animal has an archetype, a trait and only known mods")
	check(per_arch.get("heavy") == 4 and per_arch.get("medium") == 4 and per_arch.get("light") == 4,
		"4 heavy, 4 medium, 4 light (%s)" % str(per_arch))
	check(clubs.size() == 13, "every animal has its own club")
	check(Rules.horn_is_club("unicorn") and not Rules.horn_is_club("rhino") and not Rules.horn_is_club("dragon"),
		"only Princess Sparkle's club is her horn")
	check((Rules.animal("tiger")["mods"] as Dictionary).is_empty(), "tiger is the baseline, with no trait")
	check(Rules.trait_mod("", "reach") == 1.0 and Rules.trait_mod("dragon", "reach") == 1.0,
		"no animal or an unknown one has no trait")
	done()


func test_trait_panda_parry_window() -> void:
	print("trait: panda's parry stays live longer")
	var live := {}
	for n in ["panda", "bear"]:
		var f := animal_fighter(n, Vector3.ZERO)
		f.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, 100.0)
		# Just past the normal window, inside panda's.
		var ticks := int(Rules.PARRY_WINDOW / Rules.DT) + 1
		for i in ticks:
			f.step(frame(), Rules.DT, 100.0)
		live[n] = f.is_parrying()
	check(live["panda"] and not live["bear"], "after %.2fs panda still parries, bear does not" %
		((int(Rules.PARRY_WINDOW / Rules.DT) + 1) * Rules.DT))
	var p := animal_fighter("panda", Vector3.ZERO)
	p.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, true), Rules.DT, 100.0)
	var lock := 0
	while p.state == Fighter.State.PARRY and lock < 120:
		p.step(frame(), Rules.DT, 100.0)
		lock += 1
	check(absf(lock * Rules.DT - (p.parry_window() + Rules.PARRY_RECOVERY)) <= Rules.DT + 0.0001,
		"a missed parry still locks for window + recovery (%.2fs)" % (lock * Rules.DT))
	done()


func test_trait_bear_full_charge_drain() -> void:
	print("trait: bear's fully charged swings drain more balance")
	var full := int(ceil(Rules.archetype("heavy")["charge_time"] * Rules.TICK_RATE)) + 3
	var by_bear := duel_hit("bear", "tiger", full)
	var by_rhino := duel_hit("rhino", "tiger", full)
	var drain_bear := Rules.BALANCE_MAX - by_bear.balance
	var drain_rhino := Rules.BALANCE_MAX - by_rhino.balance
	check(drain_bear > drain_rhino * 1.3, "full charge: bear drains %.0f vs rhino %.0f" % [drain_bear, drain_rhino])
	var half_bear := Rules.BALANCE_MAX - duel_hit("bear", "tiger", 10).balance
	var half_rhino := Rules.BALANCE_MAX - duel_hit("rhino", "tiger", 10).balance
	check(is_equal_approx(half_bear, half_rhino), "partial charge drains the same (%.0f)" % half_bear)
	done()


func test_trait_rhino_shove() -> void:
	print("trait: rhino is the hardest to shove")
	var sim := duel("rhino", "bear", Vector3(-0.6, 0, 0), Vector3(0.6, 0, 0))
	var rhino: Fighter = sim.fighters[1]
	for i in 30:
		sim.step({1: frame(Vector2(1, 0)), 2: frame(Vector2(-1, 0))})
	check(rhino.pos.x > 0.0, "rhino pushed the bear back (rhino x = %.2f)" % rhino.pos.x)
	done()


func test_trait_elephant_reach_and_charge() -> void:
	print("trait: elephant reaches furthest and charges slowest")
	var spot := Vector3(0, 0, -(Rules.archetype("heavy")["reach"] + Rules.archetype("heavy")["radius"] + 0.2))
	check(duel_hit("elephant", "tiger", 10, spot).state == Fighter.State.KNOCKBACK, "elephant hits at %.1fm" % -spot.z)
	check(duel_hit("panda", "tiger", 10, spot).state == Fighter.State.NORMAL, "panda misses at the same distance")
	var e := animal_fighter("elephant", Vector3.ZERO)
	var p := animal_fighter("panda", Vector3.ZERO)
	for i in 15:
		e.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
		p.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
	check(e.charge < p.charge, "after 0.5s elephant charge %.2f < panda %.2f" % [e.charge, p.charge])
	done()


func test_trait_monkey_arc() -> void:
	print("trait: monkey swings a wider arc")
	var ang := deg_to_rad(Rules.SWING_ARC_DEG * 0.5 + 10.0)
	var side := Vector3(sin(ang), 0, -cos(ang)) * 1.5
	check(duel_hit("monkey", "tiger", 10, side).state == Fighter.State.KNOCKBACK, "monkey hits %.0f° off centre" % rad_to_deg(ang))
	check(duel_hit("tiger", "monkey", 10, side).state == Fighter.State.NORMAL, "tiger misses there")
	done()


## Distance covered by one dodge to the right.
func dodge_distance(f: Fighter) -> float:
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	for i in 30:
		f.step(frame(), Rules.DT, 100.0)
	return f.pos.x


func test_trait_crane_dodge() -> void:
	print("trait: crane dodges further")
	var c := dodge_distance(animal_fighter("crane", Vector3.ZERO))
	var t := dodge_distance(animal_fighter("tiger", Vector3.ZERO))
	check(c > t * 1.25, "crane dodges %.1fm vs tiger %.1fm" % [c, t])
	done()


func test_trait_kangaroo_flat_knockback() -> void:
	print("trait: kangaroo knocks fighters lower and flatter")
	var by_k := duel_hit("kangaroo", "rabbit", 10)
	var by_t := duel_hit("tiger", "rabbit", 10)
	var flat_k := Vector2(by_k.vel.x, by_k.vel.z).length()
	var flat_t := Vector2(by_t.vel.x, by_t.vel.z).length()
	check(by_k.vel.y < by_t.vel.y * 0.6, "lift %.1f vs %.1f" % [by_k.vel.y, by_t.vel.y])
	check(is_equal_approx(flat_k, flat_t), "same horizontal launch (%.1f)" % flat_k)
	done()


## Ticks until the fighter can dodge again after one dodge.
func ticks_to_next_dodge(f: Fighter) -> int:
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 100.0)
	for i in 120:
		f.step(frame(), Rules.DT, 100.0)
		if f.state == Fighter.State.NORMAL and f.dodge_cooldown <= 0.0:
			return i
	return 999


func test_trait_rabbit_dodge_cooldown() -> void:
	print("trait: rabbit dodges again sooner")
	var r := ticks_to_next_dodge(animal_fighter("rabbit", Vector3.ZERO))
	var m := ticks_to_next_dodge(animal_fighter("mouse", Vector3.ZERO))
	check(r < m - 5, "rabbit ready after %d ticks vs mouse %d" % [r, m])
	done()


func test_trait_mouse_charge() -> void:
	print("trait: mouse charges fastest")
	var m := animal_fighter("mouse", Vector3.ZERO)
	var r := animal_fighter("rabbit", Vector3.ZERO)
	for i in 10:
		m.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
		r.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
	check(m.charge > r.charge * 1.2, "mouse charge %.2f vs rabbit %.2f" % [m.charge, r.charge])
	done()


func test_trait_frog_short_slide() -> void:
	print("trait: frog stops sliding sooner")
	var f := knockback_distance(animal_fighter("frog", Vector3.ZERO), 0.7)
	var m := knockback_distance(animal_fighter("mouse", Vector3.ZERO), 0.7)
	check(f < m * 0.9, "frog slides %.1fm vs mouse %.1fm" % [f, m])
	done()


func test_trait_duck_charging_knockback() -> void:
	print("trait: duck takes less knockback while charging")
	var d := {}
	for n in ["duck", "mouse"]:
		var f := animal_fighter(n, Vector3.ZERO)
		f.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
		f.step(frame(Vector2.ZERO, Vector2.ZERO, true), Rules.DT, 100.0)
		check(f.state == Fighter.State.CHARGING, "%s is charging" % n)
		f.apply_hit(Vector2(1, 0), 0.6, 1.0)
		d[n] = Vector2(f.vel.x, f.vel.z).length()
	check(d["duck"] < d["mouse"] * 0.8, "duck launched at %.1f vs mouse %.1f" % [d["duck"], d["mouse"]])
	done()


func test_prediction_replay_every_animal() -> void:
	print("client replay matches the server for every animal's trait")
	var all_ok := true
	for n: String in Rules.ANIMALS:
		var inputs := random_inputs(90, 7)
		var server := animal_fighter(n, Vector3.ZERO)
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if i == 29:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.set_animal(n)
		client.apply_array(snapshot)
		for i in range(30, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if not (client.pos.is_equal_approx(server.pos) and client.state == server.state):
			all_ok = false
			printerr("    %s diverged" % n)
	check(all_ok, "replay matches for all %d animals" % Rules.ANIMALS.size())
	done()


func test_animals_set_archetype() -> void:
	print("each animal fights as its archetype")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda"}, {"id": 2, "animal": "rabbit"}, {"id": 3, "animal": "dragon"},
		{"id": 4, "animal": "unicorn"}])
	check((sim.fighters[1] as Fighter).archetype == "heavy", "panda is heavy")
	check((sim.fighters[2] as Fighter).archetype == "light", "rabbit is light")
	check((sim.fighters[4] as Fighter).archetype == "medium" and (sim.fighters[4] as Fighter).animal == "unicorn",
		"the unicorn (secret, but in every build) is medium")
	check(Rules.animal("unicorn")["club"] == Rules.HORN_CLUB, "her club is her horn")
	check((sim.fighters[3] as Fighter).archetype == Rules.archetype_of(Rules.DEFAULT_ANIMAL),
		"an unknown animal falls back to the default")
	check(Rules.animal("panda")["club"] == "bamboo" and Rules.animal("rabbit")["club"] == "guitar",
		"panda swings bamboo, rabbit swings a guitar")
	done()


func test_prediction_replay_matches_server() -> void:
	print("client replay of unacknowledged inputs matches the server")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var inputs: Array[InputFrame] = []
	for i in 60:
		inputs.append(frame(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0),
			Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			rng.randf() < 0.5, rng.randf() < 0.1, rng.randf() < 0.2))
	var server := fighter("light", Vector3.ZERO)
	var snapshot: Array = []
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if i == 29:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.archetype = "light"
	client.apply_array(snapshot)
	for i in range(30, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
	check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
		"replayed state equals server state")
	done()


class WallHazard extends Hazard:
	func blocks_swing(_from: Vector3, _to: Vector3) -> bool:
		return true


func test_plain_arena_changes_nothing() -> void:
	print("the dojo has no hazard")
	var a := fighter("medium", Vector3.ZERO)
	var b := fighter("medium", Vector3.ZERO)
	for i in 20:
		a.step(frame(Vector2(1, 0)), Rules.DT, 100.0)
		b.step(frame(Vector2(1, 0)), Rules.DT, 100.0, Hazard.make("dojo"))
	check(a.pos.is_equal_approx(b.pos), "walking on the dojo is the same as no hazard")
	check(Hazard.make("no_such_arena").arena_id == Rules.DEFAULT_ARENA, "an unknown arena falls back to the dojo")
	done()


func test_prediction_replay_on_every_arena() -> void:
	print("client replay matches the server on every arena")
	var inputs := random_inputs(90, 7)
	for id: String in Rules.ARENAS:
		var hz := Hazard.make(id)
		var server := fighter("light", Vector3(1, 0, 1))
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
			if i == 39:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(id)
		client_hz.apply_array(hz.to_array())
		for i in range(40, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
		check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%s: replayed state equals server state" % id)
	done()


func test_hazard_can_block_a_swing() -> void:
	print("a hazard can stand between swing and target")
	var sim := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	sim.hazard = WallHazard.new()
	swing_at(sim, 10, Vector2(0, -1))
	check((sim.fighters[2] as Fighter).state == Fighter.State.NORMAL, "blocked swing does not launch")
	done()


func test_hazard_launch_and_drain() -> void:
	print("hazards can launch fighters and drain balance")
	var f := fighter("medium", Vector3.ZERO)
	check(f.launch(Vector3(0, 10, 0)), "launch works on a standing fighter")
	check(f.state == Fighter.State.KNOCKBACK, "a launched fighter is in knockback")
	for i in 120:
		f.step(frame(), Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL and is_zero_approx(f.pos.y), "it lands and stands up")
	f.drain_balance(30.0)
	check(is_equal_approx(f.balance, Rules.BALANCE_MAX - 30.0) and f.since_hit == 0.0, "drain lowers balance and pauses recovery")
	done()


## Counts the engine's "Invalid polygon data, triangulation failed." errors.
class TriangulationLog extends Logger:
	var failures := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if rationale.contains("triangulation failed"):
			failures += 1


## A menu button's gold diamonds, at every step of its focus stroke, go
## through the canvas without "Invalid polygon data, triangulation failed."
## (a sub-pixel diamond did: InkMenuButton.diamonds).
func test_menu_button_diamonds_always_triangulate() -> void:
	var log := TriangulationLog.new()
	OS.add_logger(log)
	var item := RenderingServer.canvas_item_create()
	var drawn := 0
	for mid: Vector2 in [Vector2(300.5, 40.25), Vector2(161.0, 33.0), Vector2(457.37, 51.9)]:
		for w: float in [120.0, 233.3]:
			for i in 2001:
				for diamond in InkMenuButton.diamonds(mid, w, float(i) / 2000.0):
					RenderingServer.canvas_item_add_polygon(item, diamond, PackedColorArray([Color.WHITE]))
					drawn += 1
			RenderingServer.canvas_item_clear(item)
	RenderingServer.free_rid(item)
	OS.remove_logger(log)
	check(drawn > 1000 and log.failures == 0, "%d diamonds drawn, %d failed to triangulate" % [drawn, log.failures])
	done()


func test_every_arena_view_builds() -> void:
	print("every arena's view loads and builds")
	var ids: Array = Rules.ARENAS.keys()
	for b: String in Rules.BOSSES:
		ids.append(String(Rules.BOSSES[b]["arena"]))  # the Bosses' own arenas too
	ids.append_array(Rules.GOLF_FU_COURSES.keys())  # and every Golf-Fu hole, test holes too
	ids.append_array(Rules.GOLF_FU_TEST_COURSES.keys())
	ids.append_array(GolfFuTestKit.family_test_holes())  # each gimmick family's own
	for id: String in ids:
		var view := ArenaView.make(id)
		var holder := Node3D.new()
		root.add_child(holder)
		holder.add_child(view)
		view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
		view.update_view(Hazard.make(id), 80.0, 5.0, Rules.DT)
		check(view.get_script() != null, "%s: view built (%d nodes)" % [id, view.get_child_count()])
		holder.free()
	done()


# --- Quitting cleanly -----------------------------------------------------------

func test_version_is_set() -> void:
	print("the game has a version, shown in the menu")
	var re := RegEx.create_from_string("^v\\d+\\.\\d+\\.\\d+")
	check(re.search(MenuKit.version_text()) != null,
		"application/config/version reads as %s" % MenuKit.version_text())
	done()


## A lambda kept in a static var is freed only when GDScript shuts down, which
## aborts the game at quit (exit 134, "quit unexpectedly" on a Mac). A method
## Callable (`node.method`) is fine.
func test_no_lambda_in_a_static_var() -> void:
	print("no static var holds a lambda (it would crash the game at quit)")
	var files := _gd_files("res://scripts")
	var decl := RegEx.create_from_string("(?m)^\\s*static var (\\w+)\\s*(?::\\s*(\\w+))?[^\\n]*")
	var names: Array[String] = []
	var bad: Array[String] = []
	var texts: Dictionary = {}
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		texts[path] = text
		for m in decl.search_all(text):
			if m.get_string().contains("= func"):
				bad.append("%s: %s" % [path, m.get_string().strip_edges()])
			elif m.get_string(2) == "Callable":
				names.append(m.get_string(1))
	for n in names:
		var assign := RegEx.create_from_string("\\b%s\\s*=\\s*func\\b" % n)
		for path: String in texts:
			if assign.search(String(texts[path])) != null:
				bad.append("%s: a lambda is assigned to the static var %s" % [path, n])
	check(files.size() > 20, "scanned %d scripts, %d static Callables" % [files.size(), names.size()])
	check(bad.is_empty(), "no lambda in a static var" if bad.is_empty() else "lambda in a static var: %s" % ", ".join(bad))
	done()


func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


# --- Signatures ---------------------------------------------------------------

## Fighter 1 uses its signature on this tick (press, then release).
func use_sig(sim: RoundSim, aim := Vector2(0, -1), move := Vector2.ZERO) -> void:
	sim.step({1: frame(move, aim, false, false, false, true)})


## Fighter 1, a Rhino, stomps where it stands this tick: its Iron Wall Charge
## starts and is cut short at once, as if a solid had stopped it.
func rhino_stomp(sim: RoundSim) -> void:
	var r: Fighter = sim.fighters[1]
	var at := r.pos
	use_sig(sim)
	r.pos = at
	r.vel = Vector3.ZERO
	r.state_time = float(Rules.signature("rhino")["time"]) - Rules.DT * 0.5
	sim.step({})


## Steps the round n ticks with fighter 1 holding the given move and aim.
func run(sim: RoundSim, n: int, move := Vector2.ZERO, aim := Vector2.ZERO) -> void:
	for i in n:
		sim.step({1: frame(move, aim)})


func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func test_every_animal_has_a_signature() -> void:
	print("every animal has a named signature of a known kind")
	var kinds := ["dash", "leap", "strike", "stance", "burrow", "buff", "flap", "clone"]
	kinds.append_array(["bounce", "dance", "flurry", "beam"])  # Tiger, Crane, Kangaroo, Unicorn
	var all_ok := Rules.SIGNATURES.size() == Rules.ANIMALS.size()
	var names := {}
	for n: String in Rules.ANIMALS:
		var s := Rules.signature(n)
		if s.is_empty() or not kinds.has(String(s.get("kind", ""))) or String(s.get("name", "")) == "" \
				or float(s.get("cooldown", 0.0)) <= float(s.get("time", 0.0)):
			all_ok = false
			printerr("    %s: bad signature %s" % [n, str(s)])
		names[String(s.get("name", ""))] = true
	check(all_ok, "13 signatures, each named, of a known kind, cooldown longer than the move")
	check(names.size() == Rules.ANIMALS.size(), "every signature has its own name")
	check(Rules.signature("dragon").is_empty(), "an unknown animal has no signature")
	done()


func test_signature_cooldown() -> void:
	print("a signature cannot be used again until its cooldown runs out")
	var sim := duel("bear", "tiger", Vector3.ZERO, Vector3(6, 0, 0))
	var bear: Fighter = sim.fighters[1]
	use_sig(sim)
	check(bear.state == Fighter.State.SIGNATURE, "bear starts its signature")
	check(is_equal_approx(bear.sig_cooldown, float(Rules.signature("bear")["cooldown"])), "cooldown starts with the move")
	run(sim, int(float(Rules.signature("bear")["time"]) * Rules.TICK_RATE) + 2)
	use_sig(sim)
	check(bear.state != Fighter.State.SIGNATURE, "pressing again during the cooldown does nothing")
	run(sim, int(float(Rules.signature("bear")["cooldown"]) * Rules.TICK_RATE))
	use_sig(sim)
	check(bear.state == Fighter.State.SIGNATURE, "after the cooldown it works again")
	done()


func test_signature_cancels_charge() -> void:
	print("a signature cancels a charging swing")
	var sim := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(6, 0, 0))
	var k: Fighter = sim.fighters[1]
	for i in 10:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), true)})
	check(k.state == Fighter.State.CHARGING, "charging")
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), true, false, false, true)})
	check(k.state == Fighter.State.SIGNATURE and k.charge == 0.0, "the signature replaces the charge")
	done()


# --- Heavy Signatures: Dumpling Avalanche, Catch of the Day, Iron Wall Charge, Monsoon Trumpet

## Steps sim one tick with fighter 1 aiming `aim` (and the given extra inputs);
## returns the hit events fighter 1 dealt this tick.
func tick_hits(sim: RoundSim, aim := Vector2(0, -1), more := {}) -> Array:
	var inputs := {1: frame(Vector2.ZERO, aim)}
	inputs.merge(more, true)
	sim.step(inputs)
	return hits_by(sim, 1)


func sig_fx_of(sim: RoundSim, kind: String) -> Array:
	return sim.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "sig_fx" and String(e["k"]) == kind)


func test_sig_panda_avalanche_carries_then_flings() -> void:
	print("signature: Panda's Dumpling Avalanche grows, carries who it hits, then bounces and flings them")
	var sim := duel("panda", "tiger", Vector3(0, 0, 4), Vector3(0.3, 0, 1.5))
	var p: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	var picked := -1
	var stuck := true
	var grew := false
	var bounced := false
	for i in 60:
		tick_hits(sim)
		if picked < 0 and t.state == Fighter.State.KNOCKBACK:
			picked = i
		if p.state == Fighter.State.SIGNATURE and picked >= 0:
			var gap := flat(t.pos - p.pos).length() - p.stat("radius") * p.roll_size() - t.stat("radius")
			stuck = stuck and t.state == Fighter.State.KNOCKBACK and absf(gap - Rules.ROLL_RIDE_GAP) < 0.05 \
				and absf(t.vel.z - p.vel.z) < 0.01
			grew = grew or p.roll_size() > 1.4
		if not sig_fx_of(sim, "fling").is_empty():
			bounced = true
			check(t.vel.z < -4.0, "the rider is flung on the way the ball rolled (vel z %.1f)" % t.vel.z)
			check(p.state == Fighter.State.KNOCKBACK and p.vel.z > 0.0, "the panda hops back off its bounce")
			break
	check(picked >= 0 and picked < 8, "the tiger in its path is picked up (tick %d)" % picked)
	check(stuck, "and rides stuck to the ball's edge, moving with it")
	check(grew, "the ball grows as it rolls")
	check(bounced, "its time up, the ball bounces")
	check(t.balance < Rules.BALANCE_MAX - 15.0, "the pick-up and the fling cost balance (%.1f)" % t.balance)
	run(sim, 60)
	check(p.state == Fighter.State.NORMAL and p.is_in(), "the panda lands on its feet")
	done()


func test_sig_panda_avalanche_bounces_off_the_edge() -> void:
	print("signature: the ball bounces back off the Arena's edge, flinging its rider over it")
	var sim := duel("panda", "tiger", Vector3(0, 0, -3), Vector3(0, 0, -5))
	var p: Fighter = sim.fighters[1]
	use_sig(sim)
	for i in 120:
		tick_hits(sim)
	check(sim.ringout_times.has(2), "the rider goes over the edge")
	check(not sim.ringout_times.has(1) and p.is_in() and flat(p.pos).length() < Rules.ARENA_RADIUS - 0.5,
		"the panda bounced back in (at %.1f m)" % flat(p.pos).length())
	done()


func test_sig_panda_avalanche_is_parried() -> void:
	print("signature: a Parry stops the ball and throws the panda back")
	var sim := duel("panda", "tiger", Vector3(0, 0, 4), Vector3(0, 0, 1.5))
	var p: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	tick_hits(sim, Vector2(0, -1), {2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	var parried := false
	for i in 10:
		tick_hits(sim)
		parried = parried or has_event(sim, "parry")
	check(parried and p.state == Fighter.State.KNOCKBACK and p.vel.z > 0.0, "the panda is thrown back")
	check(t.balance == Rules.BALANCE_MAX and t.state != Fighter.State.KNOCKBACK, "the parrying tiger is untouched")
	done()


func test_sig_panda_avalanche_spares_teammates() -> void:
	print("teams: the ball rolls past a teammate beside its path and picks up the opponent")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3(0, 0, 4)
	(sim.fighters[2] as Fighter).pos = Vector3(1.2, 0, 1.5)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, -1.0)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var carried_opp := false
	for i in 20:
		tick_hits(sim)
		carried_opp = carried_opp or (sim.fighters[3] as Fighter).state == Fighter.State.KNOCKBACK
	var mate: Fighter = sim.fighters[2]
	check(mate.balance == Rules.BALANCE_MAX and mate.state != Fighter.State.KNOCKBACK, "the teammate is not picked up")
	check(carried_opp, "the opponent is")
	done()


func test_sig_bear_catch_hooks_reels_and_slaps() -> void:
	print("signature: Bear's Catch of the Day hooks the first fighter on its line, reels it in and slaps it")
	var sim := brawl(["bear", "tiger", "tiger"], [Vector3.ZERO, Vector3(0, 0, -5), Vector3(0.2, 0, -6.5)])
	var bear: Fighter = sim.fighters[1]
	var a: Fighter = sim.fighters[2]
	var b: Fighter = sim.fighters[3]
	var s := Rules.signature("bear")
	use_sig(sim)
	var hooked_at := -1
	var mid_reel := false
	var slapped := false
	var b_touched := false
	for i in int(float(s["time"]) * Rules.TICK_RATE) + 2:
		tick_hits(sim)
		if hooked_at < 0 and not sig_fx_of(sim, "hook").is_empty():
			hooked_at = i
			check(int(sig_fx_of(sim, "hook")[0]["to"]) == 2, "the nearer tiger is the one hooked")
		if hooked_at >= 0 and not slapped and a.pos.z < -2.5 and a.pos.z > -4.5 and a.pos.y > 0.1:
			mid_reel = true
		for ev: Dictionary in sim.events:
			if int(ev.get("to", 0)) == 3:
				b_touched = true
		if not sig_fx_of(sim, "strike").is_empty():
			slapped = true
			var gap := flat(a.pos - bear.pos).length()
			check(gap < bear.stat("radius") + a.stat("radius") + float(s["reel_gap"]) + 0.6,
				"reeled in to stand right in front of the bear (%.2f m)" % gap)
	check(hooked_at > 0, "the tiger 5 m ahead is hooked (tick %d)" % hooked_at)
	check(mid_reel, "and swings in along a low arc")
	check(slapped and a.state == Fighter.State.KNOCKBACK and a.vel.z < -5.0, "then slapped back out (vel z %.1f)" % a.vel.z)
	var hook := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, float(s["hook_charge"])) * float(s["hook_drain"])
	var slap := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, float(s["charge"])) * float(s["drain"])
	check(is_equal_approx(a.balance, Rules.BALANCE_MAX - hook - slap), "the hook and the slap drain balance (%.1f)" % a.balance)
	check(not b_touched and b.state == Fighter.State.NORMAL, "the tiger behind it is left alone")
	check(bear.pos.is_equal_approx(Vector3.ZERO), "the bear stands its ground")
	done()


func test_sig_bear_line_misses_off_its_aim() -> void:
	print("signature: the line flies only where the bear aims")
	var sim := brawl(["bear", "tiger"], [Vector3.ZERO, Vector3(3.5, 0, -2.0)])
	use_sig(sim)
	var hooked := false
	for i in int(float(Rules.signature("bear")["time"]) * Rules.TICK_RATE) + 2:
		tick_hits(sim)
		hooked = hooked or not sig_fx_of(sim, "hook").is_empty() or not hits_by(sim, 1).is_empty()
	check(not hooked, "a fighter off the line is neither hooked nor slapped")
	done()


func test_sig_bear_hook_is_parried() -> void:
	print("signature: a Parry catches the hook and throws the bear back; no slap follows")
	var sim := brawl(["bear", "tiger"], [Vector3.ZERO, Vector3(0, 0, -4)])
	var bear: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	var parried := false
	var thrown := false
	for i in int(float(Rules.signature("bear")["time"]) * Rules.TICK_RATE) + 2:
		var more := {}
		if i == 5:
			more[2] = frame(Vector2.ZERO, Vector2.ZERO, false, false, true)
		tick_hits(sim, Vector2(0, -1), more)
		if has_event(sim, "parry"):
			parried = true
			thrown = bear.state == Fighter.State.KNOCKBACK and bear.vel.z > 0.0
	check(parried and thrown, "the bear is thrown back")
	check(t.balance == Rules.BALANCE_MAX, "the parrying tiger is untouched (%.1f)" % t.balance)
	done()


func test_sig_bear_line_passes_teammates() -> void:
	print("teams: the line passes a teammate and hooks the opponent beyond")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "bear", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, -3)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, -5.5)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var hooked := -1
	var mate_touched := false
	for i in int(float(Rules.signature("bear")["time"]) * Rules.TICK_RATE) + 2:
		tick_hits(sim)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "sig_fx" and String(ev["k"]) == "hook":
				hooked = int(ev["to"])
			if int(ev.get("to", 0)) == 2 and String(ev["t"]) != "sig_fx":
				mate_touched = true
	var mate: Fighter = sim.fighters[2]
	check(hooked == 3, "the opponent is hooked (%d)" % hooked)
	check(not mate_touched and mate.balance == Rules.BALANCE_MAX, "the teammate is not touched")
	done()


func test_sig_rhino_iron_wall_plows_through_and_stomps() -> void:
	print("signature: Rhino's Iron Wall Charge plows through everyone in its way, then stomps")
	var sim := brawl(["rhino", "tiger", "tiger", "tiger"],
		[Vector3(0, 0, 4), Vector3(0.3, 0, 2), Vector3(-0.3, 0, -0.5), Vector3(1.9, 0, -2.6)])
	var rhino: Fighter = sim.fighters[1]
	var s := Rules.signature("rhino")
	use_sig(sim)
	var hits := {}
	var stomped := false
	var stomp_state := -1
	for i in 40:
		for ev: Dictionary in tick_hits(sim, Vector2(1, 0)):  # aiming away: the charge does not steer
			hits[int(ev["to"])] = int(hits.get(int(ev["to"]), 0)) + 1
		if not sig_fx_of(sim, "stomp").is_empty():
			stomped = true
			stomp_state = rhino.state
			check(rhino.pos.z < -2.0, "the rhino plowed on to the end of its charge (z %.2f)" % rhino.pos.z)
	check(int(hits.get(2, 0)) == 1 and int(hits.get(3, 0)) == 1, "each fighter in the way is struck once (%s)" % str(hits))
	var a: Fighter = sim.fighters[2]
	check(stomped and stomp_state == Fighter.State.SIGNATURE, "the charge ends in a stomp, standing")
	var c: Fighter = sim.fighters[4]
	check(int(hits.get(4, 0)) == 1 and c.pos.x > 1.9, "the stomp knocks back the fighter beside it (x %.2f)" % c.pos.x)
	check(a.pos.x > 0.3 or a.vel.x > 0.0, "a plowed fighter is shoved aside off its own side")
	check(rhino.state == Fighter.State.NORMAL, "then the rhino is free again")
	check(float(s["speed"]) * float(s["time"]) < Rules.ARENA_RADIUS, "the charge is shorter than the Arena's radius")
	done()


func test_sig_rhino_solid_cuts_the_charge_to_a_stomp() -> void:
	print("signature: a solid stops the charge, and the stomp comes at once")
	var hz := Hazard.make("bamboo_grove")
	var spot: Vector2 = Rules.STALK_SPOTS[4]
	var r := animal_fighter("rhino", Vector3(spot.x, 0, spot.y + 4.0))
	var press := frame(Vector2.ZERO, Vector2(0, -1), false, false, false, true)
	r.step(press, Rules.DT, Rules.ARENA_RADIUS, hz)
	var impact_at := -1
	for i in 20:
		r.step(frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
		if r.sig_impact:
			impact_at = i
			break
	check(impact_at >= 0 and impact_at < 10, "it stomps where the stalks stopped it (tick %d)" % impact_at)
	check(r.is_stomping() and r.pos.z > spot.y, "stood in front of them (z %.2f)" % r.pos.z)
	done()


func test_sig_rhino_charge_spares_teammates() -> void:
	print("teams: the charge passes through a teammate and plows the opponent")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "rhino", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3(0, 0, 4)
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, 2.5)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, 0)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var touched := false
	for i in 30:
		tick_hits(sim)
		for ev: Dictionary in sim.events:
			if int(ev.get("to", 0)) == 2:
				touched = true
	check(not touched and (sim.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "the teammate is not struck")
	check((sim.fighters[3] as Fighter).balance < Rules.BALANCE_MAX, "the opponent is")
	done()


func test_sig_elephant_monsoon_pushes_and_lays_a_puddle() -> void:
	print("signature: Elephant's Monsoon Trumpet pushes harder without draining, and leaves a rain puddle")
	var sim := duel("elephant", "tiger", Vector3.ZERO, Vector3(0, 0, -4.5))
	var t: Fighter = sim.fighters[2]
	var s := Rules.signature("elephant")
	use_sig(sim)
	run(sim, int(float(s["windup"]) * Rules.TICK_RATE) + 1)
	check(t.state == Fighter.State.KNOCKBACK and t.vel.z < 0.0, "a fighter 4.5 m ahead is pushed away")
	var old := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, 0.5) * float(Rules.archetype("heavy")["power"])
	check(flat(t.vel).length() > old + 0.5, "harder than the old Trumpet (%.1f vs %.1f m/s)" % [flat(t.vel).length(), old])
	check(is_equal_approx(t.balance, Rules.BALANCE_MAX), "its balance is untouched")
	var pd: Array = sim.hazard.puddles
	check(pd.size() == 3 and Vector2(float(pd[1][0]), float(pd[1][1])).is_equal_approx(Vector2(0, -float(s["puddle_at"])))
		and is_equal_approx(float(pd[1][2]), float(s["puddle_radius"])), "a puddle lies where the blast lands (%s)" % str(pd))
	check(sim.hazard.slippery(Vector3(0, 0, -float(s["puddle_at"]))) and not sim.hazard.slippery(Vector3(0, 0, 3)),
		"slippery in it, not elsewhere")
	run(sim, int(float(s["puddle_time"]) * Rules.TICK_RATE) + 1)
	check(sim.hazard.puddles.is_empty(), "it dries up after %.0f s" % float(s["puddle_time"]))
	done()


func test_puddle_makes_fighters_slide() -> void:
	print("signature: in a rain puddle a fighter slides on when it stops walking, and knockback slides further")
	var wet := Hazard.new()
	wet.puddles = [[0.0, 0.0, 6.0, 999.0]]
	var dry := Hazard.new()
	var moved := {}
	for k in ["wet", "dry"]:
		var hz: Hazard = wet if k == "wet" else dry
		var f := animal_fighter("tiger", Vector3(-2, 0, 0))
		for i in 15:
			f.step(frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, hz)
		var at := f.pos
		for i in 10:
			f.step(frame(), Rules.DT, Rules.ARENA_RADIUS, hz)
		moved[k] = f.pos.x - at.x
	check(float(moved["wet"]) > 0.5 and is_zero_approx(float(moved["dry"])),
		"after letting go it slides %.2f m in the puddle, %.2f m out of it" % [moved["wet"], moved["dry"]])
	var f2 := animal_fighter("tiger", Vector3(-3, 0, 0))
	f2.step(frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS, wet)
	f2.step(frame(Vector2(-1, 0)), Rules.DT, Rules.ARENA_RADIUS, wet)
	check(f2.vel.x > 0.0, "turning round, it keeps sliding the old way for a moment (vel x %.2f)" % f2.vel.x)
	var a := animal_fighter("tiger", Vector3(-2, 0, 0))
	var b := animal_fighter("tiger", Vector3(-2, 0, 0))
	a.apply_hit(Vector2(1, 0), 0.3, 1.0)
	b.apply_hit(Vector2(1, 0), 0.3, 1.0)
	for i in 60:
		a.step(frame(), Rules.DT, 1000.0, wet)
		b.step(frame(), Rules.DT, 1000.0, dry)
	check(a.pos.x > b.pos.x + 1.0, "a knockback slides further in it (%.1f vs %.1f m)" % [a.pos.x + 2.0, b.pos.x + 2.0])
	done()


func test_puddle_sync_and_prediction_replay() -> void:
	print("signature: puddles reach clients in the snapshot, and own-fighter replay through one matches")
	var room := Room.new("TEST")
	room._rng.seed = 3
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "elephant")
	room.add_player(6, "Bo", "tiger")
	room.start_match()
	room.sim.phase = RoundSim.Phase.FIGHT
	(room.sim.fighters[5] as Fighter).pos = Vector3.ZERO
	(room.sim.fighters[6] as Fighter).pos = Vector3(6, 0, 6)
	room.sim.step({5: frame(Vector2.ZERO, Vector2(0, -1), false, false, false, true)})
	for i in int(float(Rules.signature("elephant")["windup"]) * Rules.TICK_RATE) + 1:
		room.sim.step({})
	var snap := room.snapshot_for(6)
	var client_hz := Hazard.make(String(snap["a"]))
	client_hz.apply_array(snap["hz"])
	client_hz.apply_puddles(snap["pd"])
	check(client_hz.puddles.size() == 3 and client_hz.puddles == room.sim.hazard.puddles, "the puddle is in the snapshot, exactly")
	# The tiger (id 6) walks through the puddle: the server and its replaying client agree.
	var inputs := random_inputs(80, 19)
	for i in inputs.size():
		inputs[i].move = Vector2(-2, -2.8).normalized() if i < 50 else inputs[i].move
		inputs[i].swing = inputs[i].swing and i >= 50  # walks on, no Combo taps on the way
		inputs[i].dodge = false
	var server := animal_fighter("tiger", Vector3(2, 0, -1))
	var snapshot: Array = []
	var slid := false
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, room.sim.hazard)
		slid = slid or (room.sim.hazard.slippery(server.pos) and server.state == Fighter.State.NORMAL)
		if i == 29:
			snapshot = server.to_array()
	var client := Fighter.new()
	client.set_animal("tiger")
	client.apply_array(snapshot)
	for i in range(30, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
	check(slid, "the fighter walked through the puddle")
	check(client.pos.is_equal_approx(server.pos) and client.state == server.state, "the replay equals the server")
	done()


func test_heavy_signature_bots() -> void:
	print("bots: the bear casts at an opponent down its line, the rhino never charges off the edge")
	var bear := animal_fighter("bear", Vector3.ZERO)
	var brain := BotBrain.new(4)
	var cast := false
	for i in 400:
		var f := InputFrame.new()
		brain.think(bear, [{"pos": Vector3(0, 0, -5.5), "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
		cast = cast or (f.signature and f.aim.dot(Vector2(0, -1)) > 0.99)
	check(cast, "the bear's bot casts at a fighter 5.5 m away")
	var rhino := animal_fighter("rhino", Vector3(5.0, 0, 0))
	var edge := BotBrain.new(4)
	var charged := false
	for i in 400:
		var f := InputFrame.new()
		edge.think(rhino, [{"pos": Vector3(7.5, 0, 0), "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
		charged = charged or f.signature
	check(not charged, "the rhino's bot does not charge toward the edge")
	var mid := animal_fighter("rhino", Vector3(-3.0, 0, 0))
	var go := false
	for i in 400:
		var f := InputFrame.new()
		edge.think(mid, [{"pos": Vector3(0.5, 0, 0), "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
		go = go or f.signature
	check(go, "but does charge across the middle")
	done()


func hits_by(sim: RoundSim, by: int) -> Array:
	return sim.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "hit" and int(e["by"]) == by)


func has_event(sim: RoundSim, kind: String) -> bool:
	return event_kinds(sim).has(kind)


## Monkey (id 1) vanishes at its spot this tick, aiming -z.
func vanish(sim: RoundSim) -> Fighter:
	use_sig(sim)
	return sim.fighters[1]


## Ticks until a vanished Monkey may reappear early.
func min_ticks() -> int:
	return int(ceil(float(Rules.signature("monkey")["min_time"]) * Rules.TICK_RATE)) + 1


func test_sig_monkey_hair_clone_vanishes_untouchable() -> void:
	print("signature: Monkey's Hair Clone vanishes (untouchable, faster), leaving a decoy, on a cooldown")
	var s := Rules.signature("monkey")
	var sim := duel("monkey", "tiger", Vector3.ZERO, Vector3(0, 0, -5))
	var m := vanish(sim)
	check(m.state == Fighter.State.SIGNATURE and m.is_hidden() and m.is_untouchable(), "the monkey vanishes, untouchable")
	check(sim.clones.has(1) and (sim.clones[1]["pos"] as Vector3).is_equal_approx(Vector3.ZERO), "a decoy stands where it was")
	check(is_equal_approx(m.sig_cooldown, float(s["cooldown"])), "the cooldown starts with the move (%.1f s)" % m.sig_cooldown)
	# It walks away faster than it walks.
	run(sim, 6, Vector2(1, 0))
	var walk := m.stat("speed") * 6 * Rules.DT
	check(m.pos.x > walk * 1.15, "it walks off faster than usual (%.2f m vs %.2f)" % [m.pos.x, walk])
	# A tiger right beside it swings at it: nothing.
	var t: Fighter = sim.fighters[2]
	t.pos = m.pos + Vector3(0, 0, -1.2)
	for i in 12:
		sim.step({1: frame(), 2: frame(Vector2.ZERO, Vector2(0, 1), true)})
	sim.step({1: frame(), 2: frame(Vector2.ZERO, Vector2(0, 1), false)})
	check(m.balance == Rules.BALANCE_MAX and m.is_hidden(), "a swing right at it passes through")
	run(sim, int(float(s["time"]) * Rules.TICK_RATE))
	check(m.state == Fighter.State.NORMAL and not sim.clones.has(1), "it reappears once its time is up")
	use_sig(sim)
	check(not m.is_hidden(), "pressing again during the cooldown does nothing")
	done()


func test_sig_monkey_decoy_pops_without_hurting_the_monkey() -> void:
	print("signature: a strike on the decoy pops it; the monkey is not hurt and nothing spins later")
	var sim := duel("monkey", "tiger", Vector3.ZERO, Vector3(0, 0, -1.5))
	var t: Fighter = sim.fighters[2]
	t.facing = Vector2(0, 1)
	var m := vanish(sim)
	run(sim, 3, Vector2(-1, 0))
	for i in 6:
		sim.step({1: frame(Vector2(-1, 0)), 2: frame(Vector2.ZERO, Vector2(0, 1), true)})
	sim.step({1: frame(Vector2(-1, 0)), 2: frame(Vector2.ZERO, Vector2(0, 1), false)})
	check(has_event(sim, "clone_pop"), "the swing pops the decoy")
	check(not bool(sim.clones[1]["up"]) and sim.clones_to_array().is_empty(), "the decoy is gone from the snapshot")
	check(m.balance == Rules.BALANCE_MAX and m.is_hidden(), "the monkey is not hurt and stays hidden")
	var spun := false
	for i in 60:
		sim.step({})
		spun = spun or not hits_by(sim, 1).is_empty()
	check(not m.is_hidden() and not spun, "it reappears later, and no decoy spins")
	done()


func test_sig_monkey_decoy_spins_on_reappear() -> void:
	print("signature: pressing again reappears early; the decoy spins once, all round, away from itself")
	var sim := brawl(["monkey", "tiger", "tiger", "tiger", "tiger"],
		[Vector3.ZERO, Vector3(0, 0, -2.0), Vector3(1.4, 0, 1.4), Vector3(0, 0, 3.2), Vector3(-6.5, 0, 0)])
	var m := vanish(sim)
	run(sim, min_ticks(), Vector2(1, 0))
	var walked := m.pos
	var hits: Array = []
	var shoved := {}
	sim.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	hits.append_array(hits_by(sim, 1))
	shoved.merge(shoved_ids(sim))
	check(m.state == Fighter.State.NORMAL and m.pos.distance_to(walked) < 0.01, "the monkey reappears where it walked to")
	check(not sim.clones.has(1), "the decoy is gone")
	var front: Fighter = sim.fighters[2]
	var side: Fighter = sim.fighters[3]
	check(front.state == Fighter.State.KNOCKBACK and front.vel.z < 0.0, "the fighter in front of the decoy flies away from it")
	check(side.state == Fighter.State.KNOCKBACK and side.vel.x > 0.0 and side.vel.z > 0.0, "and the one behind-right too")
	check(front.balance < Rules.BALANCE_MAX, "the spin drains balance")
	check(shoved.has(4) and not shoved.has(2), "the golden swirl shoves a fighter past the spin, not the struck")
	check((sim.fighters[5] as Fighter).state == Fighter.State.NORMAL, "a far fighter is untouched")
	for i in 40:
		sim.step({})
		hits.append_array(hits_by(sim, 1))
	var per := {}
	for e: Dictionary in hits:
		per[int(e["to"])] = int(per.get(int(e["to"]), 0)) + 1
		check(bool(e["sig"]), "a Signature strike")
	check(per.size() == 2 and int(per.get(2, 0)) == 1 and int(per.get(3, 0)) == 1, "each fighter near the decoy is struck exactly once (%s)" % str(per))
	var early := brawl(["monkey"], [Vector3.ZERO])
	var em := vanish(early)
	early.step({1: frame()})
	early.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	check(em.is_hidden(), "pressed again before min_time, it stays hidden")
	done()


func test_sig_monkey_decoy_spins_when_time_is_up() -> void:
	print("signature: left alone, the monkey reappears when its time is up and the decoy spins")
	var sim := duel("monkey", "rabbit", Vector3.ZERO, Vector3(1.8, 0, 0))
	var m := vanish(sim)
	var r: Fighter = sim.fighters[2]
	var ticks := 0
	while m.is_hidden() and ticks < 100:
		run(sim, 1, Vector2(0, 1))
		ticks += 1
	check(absf(ticks * Rules.DT - float(Rules.signature("monkey")["time"])) < 0.05, "after %.2f s" % (ticks * Rules.DT))
	check(r.state == Fighter.State.KNOCKBACK and r.vel.x > 0.0, "the rabbit by the decoy is struck away from it")
	done()


func test_sig_monkey_decoy_spin_goes_through_a_parry() -> void:
	print("signature: the decoy's spin cannot be parried: it strikes the parrier, the monkey stays put")
	var sim := duel("monkey", "panda", Vector3.ZERO, Vector3(0, 0, -1.8))
	var m := vanish(sim)
	var p: Fighter = sim.fighters[2]
	run(sim, min_ticks(), Vector2(1, 0))
	sim.step({1: frame(Vector2(1, 0)), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	check(p.is_parrying(), "the panda is parrying")
	sim.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true), 2: frame()})
	check(not has_event(sim, "parry"), "no parry")
	check(p.state == Fighter.State.KNOCKBACK and p.vel.z < 0.0, "the parrying panda is struck away from the decoy")
	check(m.state == Fighter.State.NORMAL, "the monkey is not thrown back")
	var crane := duel("monkey", "crane", Vector3.ZERO, Vector3(0, 0, -1.8))
	var cm := vanish(crane)
	run(crane, min_ticks(), Vector2(1, 0))
	crane.step({1: frame(Vector2(1, 0)), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	for i in int(Rules.sig_iframes("crane") * Rules.TICK_RATE) + 1:
		crane.step({1: frame(), 2: frame()})
	check((crane.fighters[2] as Fighter).is_dancing(), "the crane is dancing")
	crane.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true), 2: frame()})
	check(not has_event(crane, "lotus") and cm.state == Fighter.State.NORMAL, "a Lotus Dance does not fling the monkey either")
	done()


func windup_ticks() -> int:
	return int(round(float(Rules.signature("monkey")["staff_windup"]) * Rules.TICK_RATE))


func test_sig_monkey_staff_strike_on_swing() -> void:
	print("signature: Swing while vanished reappears, winds up, then a long, narrow staff strike along the aim")
	var sim := brawl(["monkey", "tiger", "tiger", "tiger"],
		[Vector3.ZERO, Vector3(-8, 0, 0), Vector3(-8, 0, 2), Vector3(-8, 0, -2)])
	var m := vanish(sim)
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true)})
	check(m.is_hidden(), "a swing before min_time does nothing")
	run(sim, min_ticks())
	# Far from the decoy and its lane: one in the staff's line, one beside it, one past its tip.
	m.pos = Vector3(0, 0, 6)
	var line: Fighter = sim.fighters[2]
	var beside: Fighter = sim.fighters[3]
	var past: Fighter = sim.fighters[4]
	var s := Rules.signature("monkey")
	line.pos = Vector3(float(s["staff_range"]) - 0.3, 0, 6)
	beside.pos = Vector3(1.5, 0, 6 + float(s["staff_width"]) + line.stat("radius") + 0.3)
	past.pos = Vector3(float(s["staff_range"]) + line.stat("radius") + 0.5, 0, 6)
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), false)})
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true)})
	check(not m.is_hidden() and not m.is_untouchable() and m.state == Fighter.State.SWING, "it reappears at once, touchable, winding up")
	check(sim.clones.has(1), "the decoy still stands while it winds up")
	var ticks := 0
	while hits_by(sim, 1).is_empty() and ticks < 60:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		ticks += 1
	check(ticks == windup_ticks(), "the staff strikes after the wind-up (%d ticks)" % ticks)
	check(m.pos.distance_to(Vector3(0, 0, 6)) < 0.01, "from where it walked to")
	check(line.state == Fighter.State.KNOCKBACK and line.vel.x > 0.0, "the fighter at the staff's tip is struck along the aim it had")
	check(beside.state == Fighter.State.NORMAL and past.state == Fighter.State.NORMAL, "beside the staff and past its tip: untouched")
	var hits := hits_by(sim, 1)
	check(hits.size() == 1 and bool((hits[0] as Dictionary)["sig"]), "one Signature strike")
	check(not sim.clones.has(1), "the decoy is gone")
	run(sim, int(Rules.SWING_RECOVERY * Rules.TICK_RATE) + 1)
	check(m.state == Fighter.State.NORMAL, "then it can act again")
	done()


func test_sig_monkey_staff_strike_drain() -> void:
	print("signature: the staff strike takes about 15 Balance off Master Bao")
	var sim := duel("monkey", "panda", Vector3.ZERO, Vector3(-8, 0, 0))
	var m := vanish(sim)
	run(sim, min_ticks())
	m.pos = Vector3(0, 0, 6)
	var p: Fighter = sim.fighters[2]
	p.pos = Vector3(3.0, 0, 6)
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true), 2: frame()})
	for i in windup_ticks():
		sim.step({1: frame(), 2: frame()})
	var lost := Rules.BALANCE_MAX - p.balance
	check(absf(lost - 15.0) < 0.6, "it loses %.1f" % lost)
	done()


func test_sig_monkey_staff_strike_is_parried() -> void:
	print("signature: the wind-up leaves time to Parry; a parry turns the staff strike back on the monkey")
	var sim := duel("monkey", "panda", Vector3.ZERO, Vector3(-8, 0, 0))
	var m := vanish(sim)
	run(sim, min_ticks())
	m.pos = Vector3(0, 0, 6)
	var p: Fighter = sim.fighters[2]
	p.pos = Vector3(3.0, 0, 6)
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true), 2: frame()})
	# The panda reacts most of the way through the wind-up.
	for i in windup_ticks() - 3:
		sim.step({1: frame(), 2: frame()})
	sim.step({1: frame(), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	for i in 3:
		sim.step({1: frame(), 2: frame()})
		if has_event(sim, "parry"):
			break
	check(has_event(sim, "parry"), "a parry event is reported")
	check(p.state != Fighter.State.KNOCKBACK and p.balance == Rules.BALANCE_MAX, "the parrying panda is untouched")
	check(m.state == Fighter.State.KNOCKBACK and m.vel.x < 0.0, "the monkey is thrown back the way it struck from")
	done()


func test_sig_monkey_decoy_pokes_too() -> void:
	print("signature: on a Swing reappear the decoy pokes the same way; one in both lanes is struck once")
	var sim := brawl(["monkey", "tiger", "tiger"], [Vector3.ZERO, Vector3(-8, 0, 0), Vector3(-8, 0, 2)])
	var m := vanish(sim)
	run(sim, min_ticks())
	m.pos = Vector3(-2.0, 0, 0)
	var both: Fighter = sim.fighters[2]
	var decoy_only: Fighter = sim.fighters[3]
	both.pos = Vector3(1.5, 0, 0)  # in the monkey's lane and the decoy's
	decoy_only.pos = Vector3(3.5, 0, 0.0)  # past the monkey's tip, in the decoy's lane
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true)})
	for i in windup_ticks():
		sim.step({1: frame()})
	var per := {}
	for e: Dictionary in hits_by(sim, 1):
		per[int(e["to"])] = int(per.get(int(e["to"]), 0)) + 1
	check(per.size() == 2 and int(per.get(2, 0)) == 1 and int(per.get(3, 0)) == 1, "each struck exactly once (%s)" % str(per))
	check(decoy_only.state == Fighter.State.KNOCKBACK and decoy_only.vel.x > 0.0, "the decoy's poke strikes along the aim")
	done()


func test_sig_monkey_decoy_pokes_at_the_mouse() -> void:
	print("signature: the decoy pokes from its spot at where the mouse pointed, which a packed frame keeps")
	var f := frame(Vector2.ZERO, Vector2(1, 0), true)
	f.aim_dist = 4.0
	var q := f.quantized()
	check(absf(q.aim_dist - 4.0) < 0.11, "the aim's distance survives packing (%.2f)" % q.aim_dist)
	check(frame(Vector2.ZERO, Vector2(1, 0)).quantized().aim_dist == 0.0, "a stick's aim has none")
	var sim := brawl(["monkey", "tiger"], [Vector3.ZERO, Vector3(-8, 0, 0)])
	var m := vanish(sim)
	run(sim, min_ticks())
	m.pos = Vector3(0, 0, 5)
	var to := Vector2(4, 5).normalized()  # from the decoy (at 0, 0) to the mouse (4, 5)
	var t: Fighter = sim.fighters[2]
	t.pos = Vector3(to.x * 3.0, 0, to.y * 3.0)  # on that line, well off the monkey's own lane
	sim.step({1: q})
	for i in windup_ticks():
		sim.step({1: frame()})
	check(t.state == Fighter.State.KNOCKBACK and Vector2(t.vel.x, t.vel.z).normalized().dot(to) > 0.95,
		"the fighter between the decoy and the mouse is struck toward the mouse")
	done()


func test_sig_monkey_decoy_poke_is_blocked_by_a_parry() -> void:
	print("signature: a parry stops the decoy's poke but cannot turn it back on the monkey")
	var sim := duel("monkey", "panda", Vector3.ZERO, Vector3(2.5, 0, 0))
	var m := vanish(sim)
	var p: Fighter = sim.fighters[2]
	run(sim, min_ticks())
	m.pos = Vector3(0, 0, 5)
	var press := frame(Vector2.ZERO, Vector2(7, -5).normalized(), true)
	press.aim_dist = Vector2(7, -5).length()  # the mouse at (7, 0): the decoy pokes along +x at the panda
	sim.step({1: press.quantized(), 2: frame()})
	for i in windup_ticks() - 3:
		sim.step({1: frame(), 2: frame()})
	sim.step({1: frame(), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	for i in 3:
		sim.step({1: frame(), 2: frame()})
		if has_event(sim, "parry"):
			break
	check(has_event(sim, "parry"), "the parry catches it")
	check(p.balance == Rules.BALANCE_MAX and p.state != Fighter.State.KNOCKBACK, "the panda is unhurt")
	check(m.state != Fighter.State.KNOCKBACK, "the monkey is not thrown back")
	done()


func test_sig_monkey_struck_in_the_windup() -> void:
	print("signature: struck while winding up, the staff strike is off and the decoy just vanishes")
	var sim := duel("monkey", "tiger", Vector3.ZERO, Vector3(-8, 0, 0))
	var m := vanish(sim)
	run(sim, min_ticks())
	m.pos = Vector3(0, 0, 5)
	(sim.fighters[2] as Fighter).pos = Vector3(3.0, 0, 5)  # in the staff's lane
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true)})
	sim.step({1: frame()})
	m.apply_hit(Vector2(-1, 0), 0.5, 1.0, 1.0, 1.0, false, sim.arena_radius)
	sim.step({1: frame()})
	check(m.state == Fighter.State.KNOCKBACK, "a strike lands in the wind-up")
	check(not sim.clones.has(1), "the decoy is gone")
	for i in windup_ticks() + 2:
		sim.step({1: frame(), 2: frame()})
	check(hits_by(sim, 1).is_empty(), "no staff strike follows")
	done()


func test_sig_monkey_decoy_spares_teammates() -> void:
	print("signature: a teammate's decoy spin passes through; a teammate's swing does not pop it")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "monkey", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, -1.5)
	(sim.fighters[2] as Fighter).facing = Vector2(0, 1)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, 2.0)
	sim.phase = RoundSim.Phase.FIGHT
	vanish(sim)
	for i in 8:
		sim.step({2: frame(Vector2.ZERO, Vector2(0, 1), true)})
	sim.step({2: frame(Vector2.ZERO, Vector2(0, 1), false)})
	check(bool(sim.clones[1]["up"]), "the teammate's swing leaves the decoy standing")
	sim.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	var mate: Fighter = sim.fighters[2]
	check(mate.state != Fighter.State.KNOCKBACK and mate.balance == Rules.BALANCE_MAX, "the teammate is spared")
	check((sim.fighters[3] as Fighter).state == Fighter.State.KNOCKBACK, "the opponent is struck")
	done()


func test_sig_monkey_hidden_from_opponents_in_snapshot() -> void:
	print("signature: the snapshot carries the decoy; opponents see the monkey on it, itself and teammates the truth")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "monkey", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3(1, 0, 1)
	(sim.fighters[3] as Fighter).pos = Vector3(-6, 0, 0)
	sim.phase = RoundSim.Phase.FIGHT
	var m := vanish(sim)
	run(sim, 8, Vector2(0, -1))
	var cl := sim.clones_to_array()
	check(cl.size() == 1 and int(cl[0][0]) == 1 and is_equal_approx(float(cl[0][1]), 1.0) and is_equal_approx(float(cl[0][2]), 1.0),
		"the decoy is in the snapshot at its spot (%s)" % str(cl))
	var seen := {}
	for viewer in [1, 2, 3]:
		for a: Array in sim.fighters_seen_by(viewer):
			if int(a[0]) == 1:
				seen[viewer] = a
	var g := Fighter.new()
	g.set_animal("monkey")
	g.apply_array(seen[3])
	check(g.pos.is_equal_approx(Vector3(1, 0, 1)) and g.vel == Vector3.ZERO and g.is_hidden(),
		"the opponent sees it hidden on the decoy (%s), not where it is (%s)" % [str(g.pos), str(m.pos)])
	g.apply_array(seen[2])
	check(g.pos.is_equal_approx(m.pos), "the teammate sees where it really is")
	g.apply_array(seen[1])
	check(g.pos.is_equal_approx(m.pos), "and so does its own player")
	sim.step({1: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	g.apply_array((sim.fighters_seen_by(3) as Array).filter(func(a: Array) -> bool: return int(a[0]) == 1)[0])
	check(g.pos.is_equal_approx(m.pos) and sim.clones_to_array().is_empty(), "once it reappears everyone sees it")
	done()


func test_sig_monkey_room_snapshot_hides_it() -> void:
	print("signature: a Room's snapshots hide a vanished monkey from an opponent's client")
	var room := Room.new("TEST")
	room._rng.seed = 3
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "monkey")
	room.add_player(6, "Bo", "tiger")
	room.start_match()
	room.sim.phase = RoundSim.Phase.FIGHT
	room.sim.step({5: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	for i in 6:
		room.sim.step({5: frame(Vector2(1, 0))})
	var m: Fighter = room.sim.fighters[5]
	var entry := func(snap: Dictionary) -> Array:
		return (snap["f"] as Array).filter(func(a: Array) -> bool: return int(a[0]) == 5)[0]
	var theirs: Array = entry.call(room.snapshot_for(6))
	var own: Array = entry.call(room.snapshot_for(5))
	check(m.is_hidden() and not Vector3(float(theirs[1]), float(theirs[2]), float(theirs[3])).is_equal_approx(m.pos),
		"the opponent's snapshot does not give its position away")
	check(Vector3(float(own[1]), float(own[2]), float(own[3])).is_equal_approx(m.pos), "its own player's does")
	check((room.snapshot_for(6)["cl"] as Array).size() == 1, "the decoy is in the snapshot")
	done()


func test_sig_monkey_prediction_replay() -> void:
	print("signature: client replay matches the server through a Hair Clone, early reappearance included")
	var inputs: Array[InputFrame] = []
	for i in 70:
		var f := frame(Vector2(cos(i * 0.2), sin(i * 0.3)).limit_length(1.0), Vector2(1, 0))
		f.signature = i == 10 or i == 30
		inputs.append(f)
	var server := animal_fighter("monkey", Vector3.ZERO)
	var snapshot: Array = []
	var ended_at := -1
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if i == 20:
			snapshot = server.to_array()
		if ended_at < 0 and i > 10 and not server.is_hidden():
			ended_at = i
	check(ended_at == 30, "the second press reappears it early (tick %d)" % ended_at)
	var client := Fighter.new()
	client.set_animal("monkey")
	client.apply_array(snapshot)
	check(client.is_hidden(), "the snapshot is taken while it is hidden")
	for i in range(21, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
	check(client.pos.is_equal_approx(server.pos) and client.state == server.state
		and is_equal_approx(client.sig_cooldown, server.sig_cooldown), "the replay equals the server")
	done()


func test_sig_monkey_walks_off_hidden_is_ringout() -> void:
	print("signature: walking off the edge while hidden is a ring-out; the decoy just vanishes")
	var sim := duel("monkey", "tiger", Vector3(7.5, 0, 0), Vector3(-5, 0, 0))
	vanish(sim)
	var popped := false
	for i in 100:
		run(sim, 1, Vector2(1, 0))
		popped = popped or has_event(sim, "clone_pop")
	check(sim.ringout_times.has(1), "the monkey is rung out")
	check(popped and sim.clones.is_empty(), "its decoy vanishes")
	done()


func test_sig_monkey_bots_are_fooled_and_use_it() -> void:
	print("signature: an opponent's bot chases the decoy; the monkey's bot springs the spin on it")
	var sim := duel("monkey", "tiger", Vector3.ZERO, Vector3(0, 0, -3))
	var m := vanish(sim)
	run(sim, 6, Vector2(1, 0))
	var brain := BotBrain.new(5)
	var t: Fighter = sim.fighters[2]
	var f := brain.think_in_sim(sim, 2)
	var to_decoy := Vector2(-t.pos.x, -t.pos.z).normalized()
	var to_monkey := Vector2(m.pos.x - t.pos.x, m.pos.z - t.pos.z).normalized()
	check(f.aim.dot(to_decoy) > 0.99 and f.aim.dot(to_monkey) < 0.99, "the tiger's bot aims at the decoy")
	# The monkey's bot: once the tiger stands by the decoy, it reappears.
	t.pos = Vector3(0, 0, -1.6)
	var mb := BotBrain.new(9)
	var pressed := false
	for i in 20:
		var mf := mb.think_in_sim(sim, 1)
		pressed = pressed or mf.signature
		sim.step({1: mf})
		if not m.is_hidden():
			break
	check(pressed and not m.is_hidden(), "the monkey's bot reappears")
	check(t.state == Fighter.State.KNOCKBACK, "and its decoy's spin strikes the tiger")
	done()


func test_sig_rabbit_burrow_moves_hidden_and_pops() -> void:
	print("signature: Jade Rabbit's Power Chord burrows underground, pops up striking, then she stands playing")
	var sim := duel("rabbit", "bear", Vector3(0, 0, 4), Vector3(0, 0, -2.5))
	var r: Fighter = sim.fighters[1]
	var b: Fighter = sim.fighters[2]
	use_sig(sim, Vector2(0, -1), Vector2(0, -1))
	check(r.is_untouchable() and r.is_burrowed(), "the burrowing rabbit is untouchable")
	for i in 40:
		sim.step({1: frame(Vector2(0, -1), Vector2(0, -1))})
		if not r.is_burrowed():
			break
	check(r.pos.z < -1.0, "she travelled about %.1f m underground" % (4.0 - r.pos.z))
	check(b.state == Fighter.State.KNOCKBACK, "the bear beside the pop-up is struck")
	check(r.state == Fighter.State.SIGNATURE and not r.is_untouchable(), "popped up, she plays her chord, open to hits")
	var at := r.pos
	var ticks := 0
	while r.state == Fighter.State.SIGNATURE and ticks < 60:
		sim.step({1: frame(Vector2(1, 0), Vector2(1, 0))})
		ticks += 1
	check(flat(r.pos - at).length() < 0.01, "planted while she plays: the stick does not move her")
	var chord := int(round(float(Rules.signature("rabbit")["chord_time"]) * Rules.TICK_RATE))
	check(absi(ticks - chord) <= 1, "the chord lasts its chord_time (%d ticks)" % ticks)
	done()


func test_sig_mouse_scurry_is_fast_and_passes_through() -> void:
	print("signature: Mouse's Scurry is fast and slips through fighters")
	var fast := duel("mouse", "rhino", Vector3(-6, 0, 0), Vector3(0, 0, 0))
	var slow := duel("mouse", "rhino", Vector3(-6, 0, 2.5), Vector3(0, 0, 0))
	use_sig(fast, Vector2(1, 0), Vector2(1, 0))
	slow.step({1: frame(Vector2(1, 0), Vector2(1, 0))})
	run(fast, 40, Vector2(1, 0), Vector2(1, 0))
	run(slow, 40, Vector2(1, 0), Vector2(1, 0))
	var m: Fighter = fast.fighters[1]
	check(m.pos.x > (slow.fighters[1] as Fighter).pos.x + 2.0,
		"scurrying covers more ground (%.1f vs %.1f)" % [m.pos.x, (slow.fighters[1] as Fighter).pos.x])
	check(m.pos.x > 1.0, "it slipped straight through the rhino (x %.1f)" % m.pos.x)
	check(absf((fast.fighters[2] as Fighter).pos.x) < 0.5,
		"without bulldozing it (only tripped aside: x %.2f)" % (fast.fighters[2] as Fighter).pos.x)
	done()


func test_sig_frog_tongue_pulls_in() -> void:
	print("signature: Lily-Za's Ping-Pong Smash pulls the first fighter in, then the paddle smacks it back out")
	var sim := duel("frog", "tiger", Vector3.ZERO, Vector3(0.3, 0, -4.5))
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	run(sim, int(0.2 * Rules.TICK_RATE) + 1)
	check(t.state == Fighter.State.KNOCKBACK and t.vel.z > 0.0, "the tiger is yanked toward the frog")
	var smack_at := -1
	var closest := 99.0
	var smacks := 0
	for i in 30:
		run(sim, 1)
		closest = minf(closest, flat(t.pos).length())
		for ev in sim.events:
			if String(ev["t"]) == "sig_fx" and String(ev["k"]) == "smack":
				smacks += 1
				smack_at = i
		if smack_at >= 0 and i > smack_at + 1:
			break
	check(smacks == 1, "the paddle smacks it once as it arrives (tick %d)" % smack_at)
	check(closest < 1.8, "it came in close first (%.2f m)" % closest)
	check(t.state == Fighter.State.KNOCKBACK and t.vel.z < 0.0, "then flies back out the way it came (vel z %.1f)" % t.vel.z)
	run(sim, 60)
	check(t.pos.z < -4.0, "ending further out than it started (z %.2f)" % t.pos.z)
	check(t.balance < Rules.BALANCE_MAX - Rules.DRAIN_MIN, "and loses balance to both (%.0f)" % t.balance)
	var miss := duel("frog", "tiger", Vector3.ZERO, Vector3(3, 0, -3))
	use_sig(miss)
	run(miss, 30)
	check((miss.fighters[2] as Fighter).state == Fighter.State.NORMAL, "a fighter off the lane is neither caught nor smacked")
	done()


func test_sig_duck_flap_cuts_a_launch() -> void:
	print("signature: Auntie Yaya's Umbrella Glide opens mid-knockback and floats her back from a Ring-out")
	var saved := duel("duck", "tiger", Vector3(6.5, 0, 0), Vector3(-6, 0, 0))
	var lost := duel("duck", "tiger", Vector3(6.5, 0, 0), Vector3(-6, 0, 0))
	for sim: RoundSim in [saved, lost]:
		(sim.fighters[1] as Fighter).apply_hit(Vector2(1, 0), 1.0, 1.0)
		run(sim, 2)
	var d: Fighter = saved.fighters[1]
	saved.step({1: frame(Vector2(-1, 0), Vector2.ZERO, false, false, false, true)})
	check(d.state == Fighter.State.SIGNATURE and d.is_gliding(), "the duck opens her umbrella mid-knockback")
	var air := 0
	while d.state == Fighter.State.SIGNATURE and air < 120:
		saved.step({1: frame(Vector2(-1, 0))})
		air += 1
	run(lost, 120)
	run(saved, 10)
	check(lost.ringout_times.has(1), "without it she is knocked off the arena")
	check(d.is_in() and not saved.ringout_times.has(1), "with it she floats back and lands (x %.1f)" % d.pos.x)
	check(air > int(0.8 * Rules.TICK_RATE), "a long glide, not a hop (%d ticks in the air)" % air)
	var other := animal_fighter("tiger", Vector3.ZERO)
	other.apply_hit(Vector2(1, 0), 1.0, 1.0)
	other.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true), Rules.DT, 1000.0)
	check(other.state == Fighter.State.KNOCKBACK, "no other animal can use its signature mid-knockback")
	done()


func test_parry_catches_a_signature() -> void:
	print("a parry catches a signature strike and turns it back")
	var sim := duel("rhino", "panda", Vector3(0, 0, 3), Vector3.ZERO)
	var rhino: Fighter = sim.fighters[1]
	var p: Fighter = sim.fighters[2]
	use_sig(sim)
	run(sim, 2)
	sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	var parried := false
	for i in 10:
		sim.step({})
		for ev in sim.events:
			parried = parried or String(ev["t"]) == "parry"
		if rhino.state == Fighter.State.KNOCKBACK:
			break
	check(rhino.state == Fighter.State.KNOCKBACK and rhino.vel.z > 0.0, "the rhino is thrown back")
	check(p.balance == Rules.BALANCE_MAX, "the parrying panda is untouched")
	check(parried, "a parry event is reported")
	done()


func test_sig_dash_off_the_edge_is_ringout() -> void:
	print("dashing off the edge is a ring-out")
	var sim := duel("rhino", "tiger", Vector3(7, 0, 0), Vector3(-5, 0, 0))
	use_sig(sim, Vector2(1, 0))
	run(sim, 100)
	check(sim.ringout_times.has(1), "the rhino stampeded off the arena")
	done()


func test_prediction_replay_signatures() -> void:
	print("client replay matches the server through every animal's signature")
	var all_ok := true
	for n: String in Rules.ANIMALS:
		var inputs := random_inputs(80, 11)
		for i in range(24, 27):
			inputs[i].signature = true
		var server := animal_fighter(n, Vector3.ZERO)
		if n == "duck":
			server.apply_hit(Vector2(1, 0), 0.5, 1.0)  # so its flap can happen mid-knockback
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if i == 27:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.set_animal(n)
		client.apply_array(snapshot)
		for i in range(28, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if not (client.pos.is_equal_approx(server.pos) and client.state == server.state
				and is_equal_approx(client.sig_cooldown, server.sig_cooldown)):
			all_ok = false
			printerr("    %s: client %s vs server %s" % [n, str(client.pos), str(server.pos)])
	check(all_ok, "every animal's replay through its signature equals the server")
	done()


# --- Twists -------------------------------------------------------------------

## A twist set running by hand, as if it had just started.
func force_twist(sim: RoundSim, kind: String) -> void:
	sim.twists.enabled = true
	sim.twists.kind = kind
	sim.twists.time_left = float(Rules.TWISTS[kind]["time"])
	sim.twists.next_at = 1000.0


func test_twists_off_unless_turned_on() -> void:
	print("twists: a plain round has none")
	var sim := fight(Vector3(-3, 0, 0), Vector3(3, 0, 0))
	var seen := false
	for i in int(40.0 * Rules.TICK_RATE):
		sim.step({})
		for ev in sim.events:
			seen = seen or String(ev["t"]) == "twist"
	check(not seen and sim.twists.history.is_empty(), "no twist in 40 s")
	done()


func test_twists_take_turns_and_stop_for_sudden_death() -> void:
	print("twists: they start on time, never repeat back to back, and stop in sudden death")
	var sim := fight(Vector3(-3, 0, 0), Vector3(3, 0, 0))
	sim.twists.enabled = true
	sim.twists.seed_with(5)
	var first_at := -1.0
	var started_late := false
	for i in int((Rules.SUDDEN_DEATH_AT + 10.0) * Rules.TICK_RATE):
		sim.step({})
		for ev in sim.events:
			if String(ev["t"]) == "twist":
				if first_at < 0.0:
					first_at = sim.fight_time
				started_late = started_late or sim.sudden_death
		if sim.phase != RoundSim.Phase.FIGHT:
			break
	check(absf(first_at - Rules.TWIST_FIRST) < 0.1, "the first twist starts at %.1f s" % first_at)
	var h := sim.twists.history
	var repeats := false
	for i in range(1, h.size()):
		repeats = repeats or h[i] == h[i - 1]
	check(h.size() >= 3, "several twists before sudden death (%s)" % str(h))
	check(not repeats, "never the same twist twice in a row")
	check(not started_late, "none starts in sudden death")
	done()


func test_twist_coconut_strikes_under_it() -> void:
	print("twist: a coconut strikes the fighter it lands on")
	var sim := fight(Vector3(2, 0, 0), Vector3(-4, 0, 0))
	force_twist(sim, "coconuts")
	sim.twists.drops = [[2.3, 0.0, 0.02]]
	sim.step({})
	var f: Fighter = sim.fighters[1]
	check(f.state == Fighter.State.KNOCKBACK and f.vel.x < 0.0, "knocked away from the impact")
	check((sim.fighters[2] as Fighter).state == Fighter.State.NORMAL, "a fighter far away is untouched")
	done()


func test_twist_peach_restores_and_recharges() -> void:
	print("twist: the golden peach restores balance and the signature")
	var sim := fight(Vector3(2, 0, 0), Vector3(-4, 0, 0))
	force_twist(sim, "peach")
	sim.twists.peach = Vector2(2.5, 0)
	var f: Fighter = sim.fighters[1]
	f.balance = 20.0
	f.sig_cooldown = 5.0
	sim.step({})
	check(f.balance == Rules.BALANCE_MAX and f.sig_cooldown == 0.0, "full balance and signature ready")
	sim.step({})
	check(sim.twists.kind == "", "the peach is gone")
	done()


func test_twist_gong_hits_harder() -> void:
	print("twist: the Gong of Fury makes every strike knock back harder")
	var calm := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	var gong := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	force_twist(gong, "gong")
	swing_at(calm, 15, Vector2(0, -1))
	swing_at(gong, 15, Vector2(0, -1))
	var a := flat((calm.fighters[2] as Fighter).vel).length()
	var b := flat((gong.fighters[2] as Fighter).vel).length()
	check(b > a * 1.3, "launched faster under the gong (%.1f vs %.1f m/s)" % [b, a])
	done()


func test_twist_sync_round_trip() -> void:
	print("twist state survives the snapshot")
	var a := Twists.new()
	a.kind = "coconuts"
	a.time_left = 2.5
	a.drops = [[1.0, 2.0, 0.3], [-1.0, 0.5, 0.8]]
	var b := Twists.new()
	b.apply_array(a.to_array())
	check(b.kind == "coconuts" and b.drops.size() == 2 and is_equal_approx(float(b.drops[1][2]), 0.8), "same twist and coconuts")
	b.apply_array([])
	check(b.kind == "", "an empty array means no twist")
	done()


# --- Review regressions -------------------------------------------------------

func test_parried_tongue_throws_frog_back() -> void:
	print("a parried Tongue Lash throws the frog away from the parrier")
	var sim := duel("frog", "panda", Vector3.ZERO, Vector3(0, 0, -4.5))
	var frog: Fighter = sim.fighters[1]
	use_sig(sim)
	sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	run(sim, 6)
	check(frog.state == Fighter.State.KNOCKBACK and frog.vel.z > 0.0,
		"the frog flies back, away from the panda (vel z %.1f)" % frog.vel.z)
	done()


func test_struck_on_windup_tick_does_not_slam() -> void:
	print("a bear struck as its slam lands does not slam")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "bear"}, {"id": 2, "animal": "tiger"}, {"id": 3, "animal": "tiger"}])
	var bear: Fighter = sim.fighters[1]
	bear.pos = Vector3.ZERO
	var swinger: Fighter = sim.fighters[2]
	swinger.pos = Vector3(0, 0, 1.5)
	swinger.facing = Vector2(0, -1)
	var bystander: Fighter = sim.fighters[3]
	bystander.pos = Vector3(-2, 0, 0)
	sim.phase = RoundSim.Phase.FIGHT
	var windup := int(ceil(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE))
	# Charge so that the release lands on the slam's impact tick.
	var hold := 10
	for i in windup + 1:
		var inputs := {}
		if i == 0:
			inputs[1] = frame(Vector2.ZERO, Vector2(0, -1), false, false, false, true)
		var t := i - (windup - hold)
		if t >= 0:
			inputs[2] = frame(Vector2.ZERO, Vector2(0, -1), t < hold)
		sim.step(inputs)
	check(bear.state == Fighter.State.KNOCKBACK, "the bear was struck")
	check(bystander.state == Fighter.State.NORMAL, "its slam never went off")
	done()


func test_dash_strikes_after_a_dodge() -> void:
	print("a dodged dash contact can still strike once the dodge ends")
	var sim := duel("panda", "rabbit", Vector3(0, 0, 0.9), Vector3(0, 0, 0))
	var r: Fighter = sim.fighters[2]
	r.state = Fighter.State.DODGE
	r.vel = Vector3.ZERO
	use_sig(sim)
	check(r.state == Fighter.State.DODGE, "the first contact is dodged")
	r.state = Fighter.State.NORMAL
	r.pos = (sim.fighters[1] as Fighter).pos + Vector3(0.2, 0, -0.4)
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(r.state == Fighter.State.KNOCKBACK, "the next contact strikes")
	done()


func test_gong_scales_parry_push_too() -> void:
	print("twist: the Gong of Fury also scales a parry's push-back")
	var calm := parry_duel(2)
	var gong := parry_duel(2, true)
	var a := flat((calm.fighters[1] as Fighter).vel).length()
	var b := flat((gong.fighters[1] as Fighter).vel).length()
	check(b > a * 1.2, "the attacker flies back faster (%.1f vs %.1f m/s)" % [b, a])
	done()


func test_snapshot_compatibility() -> void:
	print("snapshots: older fighter arrays and the signature button survive")
	var f := animal_fighter("bear", Vector3(1, 0, 2))
	f.sig_cooldown = 3.0
	var short := f.to_array().slice(0, 17)
	var g := Fighter.new()
	g.set_animal("bear")
	g.apply_array(short)
	check(g.pos.is_equal_approx(f.pos) and g.sig_cooldown == 0.0, "a 17-entry array still applies")
	var i := frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)
	check(InputFrame.from_array(i.to_array()).signature, "the signature button round-trips")
	done()
func test_every_backdrop_stays_clear_of_the_arena() -> void:
	print("every arena's backdrop builds and keeps clear of the arena")
	var holder := Node3D.new()
	root.add_child(holder)
	var backdrop := Backdrop.new()
	holder.add_child(backdrop)
	backdrop.setup(Environment.new())
	for id: String in Rules.ARENAS:
		var view := ArenaView.make(id)
		holder.add_child(view)
		view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
		backdrop.apply(view)
		var blocking: Array[String] = []
		_find_blockers(backdrop, Transform3D.IDENTITY, blocking)
		check(blocking.is_empty(),
			"%s: backdrop built, nothing above the platform within %.0f m %s"
			% [id, Backdrop.CLEAR_RADIUS, blocking])
		view.free()
	holder.free()
	done()


## Every mesh or particle emitter under node that reaches above the platform
## (y > 0) closer than Backdrop.CLEAR_RADIUS to the arena centre. Drifting
## CPU particles must start 2 m further out. xf is node's
## world transform (the tree is not running yet, so global_transform is not).
func _find_blockers(node: Node, xf: Transform3D, out: Array[String]) -> void:
	for child in node.get_children():
		var child_xf := xf
		if child is Node3D:
			child_xf = xf * (child as Node3D).transform
		_find_blockers(child, child_xf, out)
	var box := AABB()
	if node is GeometryInstance3D and not (node is GPUParticles3D or node is CPUParticles3D):
		box = xf * (node as GeometryInstance3D).get_aabb()
	elif node is CPUParticles3D:
		var leaves := node as CPUParticles3D
		if leaves.emission_shape != CPUParticles3D.EMISSION_SHAPE_RING \
				or leaves.emission_ring_inner_radius < Backdrop.CLEAR_RADIUS + 2.0:
			out.append("%s/%s" % [leaves.get_parent().name, leaves.name])
		return
	elif node is GPUParticles3D:
		var p := node as GPUParticles3D
		var pm := p.process_material as ParticleProcessMaterial
		var at := xf.origin
		match pm.emission_shape:
			ParticleProcessMaterial.EMISSION_SHAPE_RING:
				# Ring emitters must leave the clear zone as a hole.
				if pm.emission_ring_inner_radius < Backdrop.CLEAR_RADIUS and at.y + pm.emission_ring_height * 0.5 > 0.0:
					out.append("%s/%s" % [p.get_parent().name, p.name])
				return
			ParticleProcessMaterial.EMISSION_SHAPE_SPHERE:
				var r := pm.emission_sphere_radius
				# Room for a plume to rise about 15 m.
				box = AABB(at - Vector3(r, r, r), Vector3(r, r, r) * 2.0 + Vector3(0, 15, 0))
			_:
				box = AABB(at, Vector3.ZERO)
	else:
		return
	if box.end.y <= 0.0:
		return
	var nearest := Vector2(clampf(0.0, box.position.x, box.end.x), clampf(0.0, box.position.z, box.end.z))
	if nearest.length() < Backdrop.CLEAR_RADIUS:
		out.append("%s/%s at %s" % [node.get_parent().name, node.name, box])


func test_full_charge_spins_all_round_and_further() -> void:
	print("a fully charged swing spins: it hits all round and reaches further")
	var full := int(ceil(float(Rules.archetype("heavy")["charge_time"]) * Rules.TICK_RATE)) + 3
	var behind := fight(Vector3.ZERO, Vector3(0, 0, 1.5))
	swing_at(behind, full, Vector2(0, -1))
	var b: Fighter = behind.fighters[2]
	check(b.state == Fighter.State.KNOCKBACK and b.vel.z > 0.0, "a fighter behind is struck and flies away")
	var spun := false
	for ev in behind.events:
		spun = spun or (String(ev["t"]) == "swing" and bool(ev["spin"]))
	check(spun, "the swing is reported as a spin")
	var normal_reach := float(Rules.archetype("heavy")["reach"]) + float(Rules.archetype("heavy")["radius"])
	var far := fight(Vector3.ZERO, Vector3(0, 0, -(normal_reach + 0.4)))
	swing_at(far, full, Vector2(0, -1))
	check((far.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK, "it reaches past a normal swing's range")
	var short := fight(Vector3.ZERO, Vector3(0, 0, 1.5))
	swing_at(short, full - 6, Vector2(0, -1))
	check((short.fighters[2] as Fighter).state == Fighter.State.NORMAL, "a swing short of full charge does not spin")
	done()


# --- Shockwaves (glossary: Shockwave) ----------------------------------------

## A round in the FIGHT phase with these animals (ids 1, 2, ...) at these
## spots, everyone facing -z.
func brawl(animals: Array, spots: Array) -> RoundSim:
	var sim := RoundSim.new()
	var entries: Array = []
	for i in animals.size():
		entries.append({"id": i + 1, "animal": animals[i]})
	sim.setup(entries)
	for i in spots.size():
		(sim.fighters[i + 1] as Fighter).pos = spots[i]
		(sim.fighters[i + 1] as Fighter).facing = Vector2(0, -1)
	sim.phase = RoundSim.Phase.FIGHT
	return sim


## The ids a shockwave shoved this tick.
func shoved_ids(sim: RoundSim) -> Dictionary:
	var out := {}
	for ev in sim.events:
		if String(ev["t"]) == "shove":
			out[int(ev["to"])] = true
	return out


## Steps the round n ticks with no input, collecting who was shoved.
func run_shoves(sim: RoundSim, n: int) -> Dictionary:
	var shoved := {}
	for i in n:
		sim.step({})
		shoved.merge(shoved_ids(sim))
	return shoved


func test_every_animal_has_a_shockwave_weaker_than_a_swing() -> void:
	print("shockwave: every signature has one, and at point-blank it moves a steady fighter less than a full swing")
	var all_ok := Rules.SHOCKWAVES.size() == Rules.ANIMALS.size()
	var ats := ["impact", "start", "trample", "roll", "pass", "fling"]
	var swing := knockback_distance(animal_fighter("rabbit", Vector3.ZERO), 1.0)
	for n: String in Rules.ANIMALS:
		var w := Rules.shockwave(n)
		if w.is_empty() or not ats.has(String(w.get("at", ""))):
			all_ok = false
			printerr("    %s: bad shockwave %s" % [n, str(w)])
			continue
		var sim := duel(n, "rabbit", Vector3.ZERO, Vector3(0, 0, -1))
		var light: Fighter = sim.fighters[2]
		sim._shove(sim.fighters[1], light, Vector2(0, -1), 1.0, w)
		var start := light.pos
		for i in 300:
			light.step(frame(), Rules.DT, 1000.0)
			if light.state == Fighter.State.NORMAL:
				break
		var moved := flat(light.pos - start).length()
		if moved >= swing * 0.75 or moved > 3.5 or light.balance < Rules.BALANCE_MAX - Rules.DRAIN_MIN - 0.01:
			all_ok = false
			printerr("    %s: shoves a light fighter %.2f m (full swing %.2f m), balance %.0f" % [n, moved, swing, light.balance])
	check(all_ok, "12 shockwaves, each under 3/4 of a full swing's knockback (%.1f m) and 3.5 m, draining at most a light hit" % swing)
	done()


func test_shockwave_bear_aftershock_falls_off() -> void:
	print("shockwave: Bear's slap sprays water all round, past the slap, weaker further out, never the bear")
	var sim := brawl(["bear", "tiger", "tiger", "tiger"],
		[Vector3.ZERO, Vector3(2.9, 0, 0), Vector3(0, 0, 4.2), Vector3(-6.5, 0, 0)])
	use_sig(sim)
	var shoved := run_shoves(sim, int(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE) + 1)
	var bear: Fighter = sim.fighters[1]
	var near: Fighter = sim.fighters[2]
	var far: Fighter = sim.fighters[3]
	check(shoved.has(2) and shoved.has(3), "both fighters past the slap's own reach are shoved")
	check(near.vel.x > 0.0 and far.vel.z > 0.0, "each away from the bear")
	check(flat(near.vel).length() > flat(far.vel).length() * 1.3,
		"the nearer flies faster (%.1f vs %.1f m/s)" % [flat(near.vel).length(), flat(far.vel).length()])
	check(near.balance < far.balance and far.balance < Rules.BALANCE_MAX,
		"and loses more balance (%.1f vs %.1f)" % [near.balance, far.balance])
	check(not shoved.has(4) and (sim.fighters[4] as Fighter).state == Fighter.State.NORMAL, "a fighter out of reach is untouched")
	check(not shoved.has(1) and bear.balance == Rules.BALANCE_MAX and bear.state != Fighter.State.KNOCKBACK,
		"the bear is not shoved by its own shockwave")
	done()


func test_shockwave_skips_the_fighter_the_strike_hit() -> void:
	print("shockwave: a fighter the signature's strike reached is not shoved on top of it")
	var sim := brawl(["bear", "tiger"], [Vector3.ZERO, Vector3(0, 0, -2)])
	use_sig(sim)
	var s := Rules.signature("bear")
	var shoved := run_shoves(sim, int(float(s["windup"]) * Rules.TICK_RATE) + 1)
	var t: Fighter = sim.fighters[2]
	var hook := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, float(s["hook_charge"])) * float(s["hook_drain"])
	var slap := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, float(s["charge"])) * float(s["drain"])
	check(t.state == Fighter.State.KNOCKBACK and not shoved.has(2), "the tiger is struck, not shoved")
	check(is_equal_approx(t.balance, Rules.BALANCE_MAX - hook - slap), "it loses the hook's and the slap's balance only (%.1f)" % t.balance)
	done()


func test_shockwave_parry_rooted_and_airborne() -> void:
	print("shockwave: a parrying fighter and an airborne one shrug it off, a rooted crane only wobbles")
	# The crane dances behind the bear, off the line of its hook (a Lotus Dance
	# would turn the hook back on the bear).
	var sim := brawl(["bear", "crane", "tiger", "duck"],
		[Vector3.ZERO, Vector3(0, 0, 4.0), Vector3(4.0, 0, 0), Vector3(-4.0, 0, 0)])
	var press := frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)
	var parry := frame(Vector2.ZERO, Vector2.ZERO, false, false, true)
	sim.step({1: press, 2: press})
	var shoved := {}
	var slap := int(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE)
	for i in slap + 1:
		var inputs := {}
		if i == slap - 3:
			inputs[4] = press  # the duck hops: in the air when the slap lands
		if i == slap - 3:
			inputs[3] = parry
		sim.step(inputs)
		shoved.merge(shoved_ids(sim))
	var crane: Fighter = sim.fighters[2]
	var tiger: Fighter = sim.fighters[3]
	var duck: Fighter = sim.fighters[4]
	check(crane.is_rooted() and crane.pos.is_equal_approx(Vector3(0, 0, 4.0)), "the rooted crane does not budge")
	check(crane.balance < Rules.BALANCE_MAX, "but it loses balance (%.1f)" % crane.balance)
	check(not shoved.has(3) and tiger.balance == Rules.BALANCE_MAX and tiger.state != Fighter.State.KNOCKBACK,
		"the parrying tiger is untouched")
	check((sim.fighters[1] as Fighter).state != Fighter.State.KNOCKBACK, "and nothing is turned back on the bear")
	check(duck.pos.y > Rules.SHOCK_MAX_HEIGHT and not shoved.has(4) and duck.balance == Rules.BALANCE_MAX,
		"the duck in the air is untouched (y %.2f)" % duck.pos.y)
	done()


func test_shockwave_never_smashes() -> void:
	print("shockwave: never a Smash, and a shaky fighter flies only a little further")
	var steady := duel("tiger", "tiger", Vector3.ZERO, Vector3(0, 0, -2))
	var shaky := duel("tiger", "tiger", Vector3.ZERO, Vector3(0, 0, -2))
	(shaky.fighters[2] as Fighter).balance = 0.0
	var w := Rules.shockwave("bear")
	steady._shove(steady.fighters[1], steady.fighters[2], Vector2(0, -1), 1.0, w)
	shaky._shove(shaky.fighters[1], shaky.fighters[2], Vector2(0, -1), 1.0, w)
	var a := flat((steady.fighters[2] as Fighter).vel).length()
	var b := flat((shaky.fighters[2] as Fighter).vel).length()
	check(is_equal_approx(b, a * (1.0 + Rules.SHOCK_LOW_BALANCE_BONUS)),
		"at zero balance it is only %.1fx (%.1f vs %.1f m/s)" % [b / a, b, a])
	var smash := false
	for ev in shaky.events:
		smash = smash or bool(ev.get("smash", false))
	check(not smash and not (shaky.fighters[2] as Fighter).smashed, "no Smash")
	done()


func test_shockwave_elephant_gust_is_a_cone() -> void:
	print("shockwave: Elephant's gust carries past the Trumpet in a cone, without draining balance")
	var sim := brawl(["elephant", "tiger", "tiger"], [Vector3.ZERO, Vector3(1.5, 0, -6.0), Vector3(0, 0, 3.0)])
	use_sig(sim)
	var shoved := run_shoves(sim, int(0.4 * Rules.TICK_RATE) + 1)
	var ahead: Fighter = sim.fighters[2]
	check(shoved.has(2) and ahead.vel.z < 0.0, "a fighter 6 m ahead, off the blast's line, is blown away")
	check(ahead.balance == Rules.BALANCE_MAX, "without losing balance")
	check(not shoved.has(3), "a fighter behind the elephant is not")
	done()


func test_shockwave_frog_lane_tugs_the_others() -> void:
	print("shockwave: Frog's lash tugs the others in its lane toward the frog")
	var sim := brawl(["frog", "tiger", "tiger"], [Vector3.ZERO, Vector3(0, 0, -2.5), Vector3(0.9, 0, -4.5)])
	use_sig(sim)
	var shoved := run_shoves(sim, int(0.2 * Rules.TICK_RATE) + 1)
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK and not shoved.has(2),
		"the first is caught by the tongue itself")
	check(shoved.has(3) and (sim.fighters[3] as Fighter).vel.z > 0.0, "the one behind it is tugged toward the frog")
	done()


func test_shockwave_rhino_stomp_tremor() -> void:
	print("shockwave: Rhino's stomp sends a tremor past its own reach; the fighters it struck are not shoved too")
	var sim := brawl(["rhino", "tiger", "tiger"], [Vector3(0, 0, 4), Vector3(0, 0, 1.0), Vector3(3.3, 0, -2.6)])
	use_sig(sim)
	var shoved := {}
	for i in 30:
		sim.step({})
		shoved.merge(shoved_ids(sim))
	check(not shoved.has(2) and (sim.fighters[2] as Fighter).balance < Rules.BALANCE_MAX, "the fighter it plowed is struck, not shoved")
	check(shoved.has(3) and (sim.fighters[3] as Fighter).pos.x > 3.4, "the bystander past the stomp is shaken away")
	done()


func test_shockwave_panda_bounce_and_mouse_trips() -> void:
	print("shockwave: Panda's ball puffs out as it bounces, past its rider; Mouse trips those it slips through")
	var s := Rules.signature("panda")
	var end := 4.0 - float(s["speed"]) * float(s["time"])
	var sim := brawl(["panda", "tiger", "tiger"], [Vector3(0, 0, 4), Vector3(0, 0, 2), Vector3(-2.6, 0, end)])
	var shoved := {}
	use_sig(sim)
	for i in 40:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		shoved.merge(shoved_ids(sim))
	check(not shoved.has(2) and (sim.fighters[2] as Fighter).balance < Rules.BALANCE_MAX - 10.0, "the rider is flung, not shoved")
	check(shoved.has(3) and (sim.fighters[3] as Fighter).pos.x < -2.6, "a fighter beside the bounce is puffed away")
	var m := brawl(["mouse", "rhino"], [Vector3(-3, 0, 0), Vector3.ZERO])
	use_sig(m, Vector2(1, 0), Vector2(1, 0))
	var trips := 0
	for i in 30:
		m.step({1: frame(Vector2(1, 0), Vector2(1, 0))})
		trips += shoved_ids(m).size()
	var rhino: Fighter = m.fighters[2]
	check(trips == 1, "the rhino is tripped once (%d)" % trips)
	check(rhino.balance < Rules.BALANCE_MAX - 5.0, "and loses balance (%.1f)" % rhino.balance)
	done()


func test_shockwave_rabbit_mound_pops_up() -> void:
	print("shockwave: Jade Rabbit's Power Chord rings out in pulses, each pushing the fighters near her further")
	var sim := brawl(["rabbit", "tiger", "tiger"], [Vector3.ZERO, Vector3(2.4, 0, 0), Vector3(-4.6, 0, 0)])
	use_sig(sim)
	var pulses: Array = []  # [n, reach]
	var dist_at_shove: Array = []
	var far_shoved := false
	for i in 70:
		sim.step({})
		for ev in sim.events:
			if String(ev["t"]) == "sig_fx" and String(ev["k"]) == "pulse":
				pulses.append([int(ev["n"]), float(ev["wr"])])
		var shoved := shoved_ids(sim)
		if shoved.has(2):
			dist_at_shove.append(flat((sim.fighters[2] as Fighter).pos).length())
		far_shoved = far_shoved or shoved.has(3)
	check(pulses.size() == 3 and int(pulses[0][0]) == 0 and int(pulses[2][0]) == 2,
		"three pulses ring out (%s)" % str(pulses))
	check(pulses.size() == 3 and float(pulses[0][1]) < float(pulses[1][1]) and float(pulses[1][1]) < float(pulses[2][1]),
		"each reaching further than the last")
	check(dist_at_shove.size() == 3, "the tiger beside her is shoved by every pulse (%d)" % dist_at_shove.size())
	var t: Fighter = sim.fighters[2]
	check(flat(t.pos).length() > 4.0, "and ends up pushed well away (%.1f m, from 2.4)" % flat(t.pos).length())
	check(far_shoved, "a later pulse reaches the tiger the first one could not")
	check(t.balance > Rules.BALANCE_MAX - 3.0 * float(Rules.shockwave("rabbit")["drain"]) - 0.01,
		"pulses only nibble balance (%.1f)" % t.balance)
	done()


func test_shockwave_start_waves() -> void:
	print("shockwave: Crane's ripple fires as the move starts")
	for n: String in ["crane"]:
		var sim := brawl([n, "tiger", "tiger"], [Vector3.ZERO, Vector3(0, 0, -1.6), Vector3(0, 0, 4.0)])
		use_sig(sim)
		var shoved := shoved_ids(sim)
		check(shoved.has(2) and (sim.fighters[2] as Fighter).vel.z < 0.0, "%s: the fighter next to it is pushed away" % n)
		check(not shoved.has(3) and not shoved.has(1), "%s: not a far fighter, nor itself" % n)
	done()


func team_fight(p1: Vector3, p2: Vector3, team1: int, team2: int) -> RoundSim:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda", "team": team1}, {"id": 2, "animal": "panda", "team": team2}])
	(sim.fighters[1] as Fighter).pos = p1
	(sim.fighters[2] as Fighter).pos = p2
	sim.phase = RoundSim.Phase.FIGHT
	return sim


func event_kinds(sim: RoundSim) -> Array:
	return sim.events.map(func(e: Dictionary) -> String: return String(e["t"]))


func test_teammate_swing_does_nothing() -> void:
	print("teams: a teammate's swing, even a full spin, passes through")
	var sim := team_fight(Vector3.ZERO, Vector3(0, 0, -1.5), 0, 0)
	var full := int(ceil(float(Rules.archetype("heavy")["charge_time"]) * Rules.TICK_RATE)) + 3
	swing_at(sim, full, Vector2(0, -1))
	var mate: Fighter = sim.fighters[2]
	check(mate.state == Fighter.State.NORMAL, "the teammate is not launched")
	check(is_equal_approx(mate.balance, Rules.BALANCE_MAX), "the teammate keeps all its balance")
	check(not event_kinds(sim).has("hit"), "no hit is reported")
	# A teammate who parries does not turn a teammate's swing back either.
	var p := team_fight(Vector3.ZERO, Vector3(0, 0, -1.5), 1, 1)
	for i in 12:
		p.step({1: frame(Vector2.ZERO, Vector2(0, -1), true), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, i >= 10)})
	p.step({1: frame(Vector2.ZERO, Vector2(0, -1), false), 2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	check((p.fighters[1] as Fighter).state != Fighter.State.KNOCKBACK and not event_kinds(p).has("parry"),
		"a teammate's parry does not turn the swing back")
	done()


func test_opponent_swing_still_lands() -> void:
	print("teams: a swing at the other team still lands")
	var sim := team_fight(Vector3.ZERO, Vector3(0, 0, -1.5), 0, 1)
	swing_at(sim, 10, Vector2(0, -1))
	var o: Fighter = sim.fighters[2]
	check(o.state == Fighter.State.KNOCKBACK and o.balance < Rules.BALANCE_MAX, "the opponent is launched and loses balance")
	check(not sim.is_ally(sim.fighters[1], sim.fighters[2]) and not sim.is_ally(sim.fighters[1], sim.fighters[1]),
		"opponents (and a fighter with itself) are not allies")
	var ffa := fight(Vector3.ZERO, Vector3(0, 0, -1.5))
	check(not ffa.is_ally(ffa.fighters[1], ffa.fighters[2]), "nobody is an ally in free-for-all")
	done()


func test_teammate_signature_and_shockwave_spare_allies() -> void:
	print("teams: a Signature strike and its shockwave spare teammates, not opponents")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "bear", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, -2)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, 2)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var touched := false
	var opponent := false
	for i in int(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE) + 2:
		sim.step({1: frame()})
		for ev: Dictionary in sim.events:
			if int(ev.get("to", 0)) == 2:
				touched = true
			if int(ev.get("to", 0)) == 3 and String(ev["t"]) in ["hit", "shove"]:
				opponent = true
	var mate: Fighter = sim.fighters[2]
	check(mate.state == Fighter.State.NORMAL and is_equal_approx(mate.balance, Rules.BALANCE_MAX) and not touched,
		"the teammate is neither struck nor shoved")
	check(opponent and (sim.fighters[3] as Fighter).balance < Rules.BALANCE_MAX, "the opponent behind is shoved")
	done()


func test_team_round_win() -> void:
	print("teams: a team wins the round when the whole other team is rung out")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "panda", "team": 0}, {"id": 2, "animal": "panda", "team": 0},
		{"id": 3, "animal": "panda", "team": 1}, {"id": 4, "animal": "panda", "team": 1}])
	sim.phase = RoundSim.Phase.FIGHT
	sim.eliminate(1)
	sim.eliminate(3)
	for i in int(Rules.DRAW_WINDOW * Rules.TICK_RATE) + 2:
		sim.step({})
	check(sim.phase == RoundSim.Phase.FIGHT, "one fighter of each team left: the round goes on")
	sim.eliminate(4)
	for i in int(Rules.DRAW_WINDOW * Rules.TICK_RATE) + 2:
		sim.step({})
	check(sim.phase == RoundSim.Phase.OVER and not sim.is_draw, "the round is over")
	check(sim.winner_team == 0 and sim.winner == 2, "Team Red wins, its last fighter standing dances")
	var two := RoundSim.new()
	two.setup([{"id": 1, "animal": "panda", "team": 0}, {"id": 2, "animal": "panda", "team": 0},
		{"id": 3, "animal": "panda", "team": 1}])
	two.phase = RoundSim.Phase.FIGHT
	two.eliminate(3)
	for i in int(Rules.DRAW_WINDOW * Rules.TICK_RATE) + 2:
		two.step({})
	check(two.phase == RoundSim.Phase.OVER and two.winner_team == 0, "two teammates still standing win together")
	done()


func test_room_bots_add_and_remove() -> void:
	print("room: bots fill free slots with unused animals and leave newest first")
	var room := Room.new("TEST")
	# Pinned: no random arena, Twists or seeds, so the outcome never varies.
	room._rng.seed = 7
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "panda")
	check(room.add_bot() == "" and room.add_bot() == "" and room.add_bot() == "", "three bots join")
	check(room.players.size() == Rules.MAX_PLAYERS and room.add_bot() != "", "a full Room refuses another bot")
	var animals := {}
	for id in room.players:
		animals[String(room.players[id]["animal"])] = true
	check(animals.size() == Rules.MAX_PLAYERS, "every fighter has a different animal")
	check(room.human_count() == 1, "the Room counts one person")
	var ids: Array = room.players.keys()
	var newest := int(ids.back())
	check(newest < 0 and room.is_bot(newest), "bots get negative ids that never clash with peers")
	room.remove_bot()
	check(not room.players.has(newest) and room.players.size() == 3, "remove bot removes the newest bot")
	check(room.start_match() == "" and room.in_match, "a person and two bots can start a match")
	for i in int((Rules.COUNTDOWN + 2.0) * Rules.TICK_RATE):
		room.tick()
	var moved := false
	for id in room.sim.fighters:
		if room.is_bot(id) and (room.sim.fighters[id] as Fighter).pos.length() < Rules.SPAWN_RADIUS - 0.5:
			moved = true
	check(moved, "the server drives its bots: they walk in to fight")
	check(room.remove_bot() != "", "bots cannot be removed mid-match")
	done()


func test_room_teams_balance_and_switch() -> void:
	print("room: Teams mode deals players out evenly and limits team size")
	var room := Room.new("TEST")
	# Pinned: no random arena, Twists or seeds, so the outcome never varies.
	room._rng.seed = 7
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "panda")
	room.add_bot()
	room.add_bot()
	room.set_teams(true)
	check(team_sizes(room) == [2, 1], "three fighters are dealt 2 v 1")
	room.add_bot()
	check(team_sizes(room) == [2, 2], "the fourth joins the smaller team")
	room.set_team(5, 5, 1)
	check(int(room.players[5]["team"]) == 0, "cannot switch into a full team")
	var bot := int(room.players.keys()[2])
	room.set_team(5, bot, 1)
	check(int(room.players[bot]["team"]) == 0, "nor move a bot into one")
	room.remove_bot()
	room.set_team(5, 5, 1)
	check(int(room.players[5]["team"]) == 1, "a player can switch to a team with room")
	for id in room.players:
		room.players[id]["team"] = 0
	check(room.start_match() != "", "a match needs a fighter on each team")
	done()


func team_sizes(room: Room) -> Array:
	var sizes := [0, 0]
	for id in room.players:
		sizes[int(room.players[id]["team"])] += 1
	return sizes


func test_round_mist_clears_before_the_fight() -> void:
	print("the Round-start run-in (client look) settles the camera and clears the mist before fighters can act")
	for p: Dictionary in [MistReveal.FULL, MistReveal.QUICK]:
		var life := float(p["life"])
		check(life + 0.5 <= Rules.COUNTDOWN and life <= MistReveal.LIFE,
			"run-in over at %.2f s, at least 0.5 s before the fight (%.2f s)" % [life, Rules.COUNTDOWN])
		check(life + MistReveal.MAX_LAG + 0.1 <= Rules.COUNTDOWN,
			"even trailing the clock after a hitch, the run-in is over before the fight")
		check(float(p["gust"]) < float(p["run_end"]) and float(p["run_end"]) < float(p["settle"])
			and float(p["settle"]) < life, "gust, end of the run, camera settled, then clear")
		check(float(p["gust"]) + MistReveal.reveal_reaches(Rules.ARENA_RADIUS) + MistReveal.PUFF_LIFE < float(p["settle"]),
			"the mist over the arena is gone before the camera settles")
	check(float(MistReveal.QUICK["life"]) < float(MistReveal.FULL["life"]) - 0.5, "later Rounds get a much shorter run-in")
	check(MistReveal.reveal_radius(MistReveal.reveal_reaches(Rules.ARENA_RADIUS)) >= Rules.ARENA_RADIUS - 0.01,
		"the torn edge reaches the arena's rim")
	# The camera ends exactly where the client put it, whatever the length.
	var mist := MistReveal.new()
	var target := Transform3D(Basis.looking_at(Vector3(0, -17, -12.5)), Vector3(0, 17, 13))
	for full in [true, false]:
		mist.seek(0.0, full)
		var settle := float((MistReveal.FULL if full else MistReveal.QUICK)["settle"])
		var start := mist.camera_at(0.0, target)
		check(start.origin.y < 3.0 and start.origin.z > 20.0, "the run starts low, back in the forest")
		var end := mist.camera_at(settle, target)
		check(end.origin.distance_to(target.origin) < 0.001 and end.basis.z.distance_to(target.basis.z) < 0.001,
			"the camera is in its match framing at %.2f s" % settle)
	# A late first snapshot and a stalled frame no longer skip the run-in's
	# opening; it catches up and still finishes in time.
	mist.play(0.23, true)
	check(mist._t == 0.0, "a snapshot 0.23 s into the countdown still starts the run-in from its start")
	mist.advance(0.3)
	check(mist._t <= 0.53 - MistReveal.MAX_LAG + 0.001, "a stalled frame skips only what trailing the clock cannot absorb")
	var clock := 0.53
	while clock < float(MistReveal.FULL["life"]) + MistReveal.MAX_LAG:
		mist.advance(1.0 / 60.0)
		mist.sync(clock)
		clock += 1.0 / 60.0
	check(not mist.active(), "it is over by %.2f s, before the fight" % clock)
	mist.free()
	done()


# --- Flash Cut ------------------------------------------------------------------

## Ticks of holding Swing that fully charge this animal (with a margin).
func full_charge_ticks(animal_name: String) -> int:
	var f := animal_fighter(animal_name, Vector3.ZERO)
	return int(ceil(f.stat("charge_time") * Rules.TICK_RATE)) + 3


## Fighter 1 fully charges aiming at aim, then presses Dodge: a Flash Cut
## starts. others: the other fighters' inputs on that last tick.
func flash_cut(sim: RoundSim, aim: Vector2, others := {}) -> void:
	for i in full_charge_ticks((sim.fighters[1] as Fighter).animal):
		sim.step({1: frame(Vector2.ZERO, aim, true)})
	var last := others.duplicate()
	last[1] = frame(Vector2.ZERO, aim, true, true)
	sim.step(last)


## A round in the FIGHT phase with these animals at these spots (ids 1, 2, ...).
func crowd(animals: Array, spots: Array) -> RoundSim:
	var sim := RoundSim.new()
	var entries: Array = []
	for i in animals.size():
		entries.append({"id": i + 1, "animal": animals[i]})
	sim.setup(entries)
	for i in spots.size():
		(sim.fighters[i + 1] as Fighter).pos = spots[i]
	sim.phase = RoundSim.Phase.FIGHT
	return sim


func test_flash_cut_needs_a_full_charge() -> void:
	print("flash cut: Dodge at full charge cuts; Dodge before that is a plain dodge")
	var f := animal_fighter("tiger", Vector3.ZERO)
	for i in 5:
		f.step(frame(Vector2.ZERO, Vector2(1, 0), true), Rules.DT, 100.0)
	f.step(frame(Vector2.ZERO, Vector2(1, 0), true, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.DODGE and f.charge == 0.0, "half charged: a dodge, the charge dropped")
	var g := animal_fighter("tiger", Vector3.ZERO)
	for i in full_charge_ticks("tiger"):
		g.step(frame(Vector2.ZERO, Vector2(1, 0), true), Rules.DT, 100.0)
	check(g.charge >= Rules.FULL_CHARGE, "fully charged")
	g.step(frame(Vector2(0, 1), Vector2(1, 0), true, true), Rules.DT, 100.0)
	check(g.state == Fighter.State.FLASH_CUT and g.is_flash_cutting(), "full charge + Dodge: a Flash Cut")
	check(g.cut_started and g.cutting and g.charge == 0.0 and g.released_swing < 0.0,
		"the charge is spent on it: no spin")
	check(g.vel.x > 0.0 and is_zero_approx(g.vel.z), "it goes along the aim, not the move stick")
	done()


func test_flash_cut_dash_recovery_and_cooldown() -> void:
	print("flash cut: a fast dash, an open recovery, then the shared dodge cooldown")
	var f := animal_fighter("tiger", Vector3.ZERO)
	for i in full_charge_ticks("tiger"):
		f.step(frame(Vector2.ZERO, Vector2(1, 0), true), Rules.DT, 100.0)
	f.step(frame(Vector2.ZERO, Vector2(1, 0), true, true), Rules.DT, 100.0)
	var dash_ticks := 0
	while f.state == Fighter.State.FLASH_CUT and dash_ticks < 30:
		f.step(frame(Vector2(0, 1), Vector2(0, 1)), Rules.DT, 100.0)
		dash_ticks += 1
	check(absf(dash_ticks * Rules.DT - Rules.FLASH_CUT_TIME) < 0.5 * Rules.DT,
		"the dash lasts %.2f s (%d ticks)" % [Rules.FLASH_CUT_TIME, dash_ticks])
	check(absf(f.pos.x - Rules.FLASH_CUT_DISTANCE) < 0.05 and absf(f.pos.z) < 0.001,
		"it covers %.1f m straight along the aim (%.2f)" % [Rules.FLASH_CUT_DISTANCE, f.pos.x])
	check(f.state == Fighter.State.FLASH_CUT_RECOVERY and not f.is_untouchable(), "then it stands open")
	var at := f.pos
	var rec_ticks := 0
	while f.state == Fighter.State.FLASH_CUT_RECOVERY and rec_ticks < 60:
		f.step(frame(Vector2(0, 1), Vector2(0, 1), true, true, true, true), Rules.DT, 100.0)
		rec_ticks += 1
	check(absf(rec_ticks * Rules.DT - Rules.FLASH_CUT_RECOVERY) < 0.5 * Rules.DT and f.pos.is_equal_approx(at),
		"recovery: %d ticks rooted to the spot, every button ignored" % rec_ticks)
	check(f.state == Fighter.State.NORMAL, "then it is back on its feet")
	f.step(frame(Vector2(1, 0), Vector2(1, 0), false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.NORMAL and f.dodge_cooldown > 0.0, "no dodge straight after: the cooldown is shared")
	for i in int(Rules.FLASH_CUT_COOLDOWN * Rules.TICK_RATE):
		f.step(frame(), Rules.DT, 100.0)
	f.step(frame(Vector2(1, 0), Vector2(1, 0), false, true), Rules.DT, 100.0)
	check(f.state == Fighter.State.DODGE, "after %.1f s it can dodge again" % Rules.FLASH_CUT_COOLDOWN)
	done()


func test_flash_cut_is_untouchable_while_dashing() -> void:
	print("flash cut: swings, shockwaves and hazards pass through the dash")
	var f := animal_fighter("tiger", Vector3.ZERO)
	for i in full_charge_ticks("tiger"):
		f.step(frame(Vector2.ZERO, Vector2(1, 0), true), Rules.DT, 100.0)
	f.step(frame(Vector2.ZERO, Vector2(1, 0), true, true), Rules.DT, 100.0)
	check(f.is_untouchable(), "untouchable while dashing")
	check(not f.apply_hit(Vector2(1, 0), 1.0, 1.0) and not f.launch(Vector3(0, 10, 0)),
		"a hit or a hazard's launch does nothing")
	for i in 10:
		f.step(frame(), Rules.DT, 100.0)
	check(f.state == Fighter.State.FLASH_CUT_RECOVERY and f.apply_hit(Vector2(1, 0), 1.0, 1.0),
		"in the recovery a hit lands")
	# In a round: a spin released at the cutter as it starts, and a Shockwave.
	var sim := duel("tiger", "panda", Vector3.ZERO, Vector3(0, 0, -1.8))
	var cutter: Fighter = sim.fighters[1]
	var panda: Fighter = sim.fighters[2]
	for i in full_charge_ticks("panda"):  # both wind up to full (the panda takes longer)
		sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true),
			2: frame(Vector2.ZERO, Vector2(0, 1), true)})
	sim.step({1: frame(Vector2.ZERO, Vector2(1, 0), true, true), 2: frame(Vector2.ZERO, Vector2(0, 1), false)})
	check(cutter.state == Fighter.State.FLASH_CUT, "the tiger cuts away on the tick the panda spins")
	check(event_kinds(sim).has("swing") and not event_kinds(sim).has("hit"), "the spin goes through it")
	check(cutter.balance == Rules.BALANCE_MAX, "no balance lost")
	check(not sim._shove(panda, cutter, Vector2(1, 0), 1.0, Rules.shockwave("bear")), "nor does a Shockwave move it")
	done()


func test_flash_cut_slices_each_once_sideways() -> void:
	print("flash cut: every opponent passed through is sliced once, off to its side of the line")
	var sim := crowd(["tiger", "panda", "rabbit", "monkey"],
		[Vector3(0, 0, 3), Vector3(0.5, 0, 0.5), Vector3(-0.4, 0, -1.2), Vector3(3.0, 0, 0)])
	flash_cut(sim, Vector2(0, -1))
	var cuts := {}
	for i in 12:
		for ev in sim.events:
			if String(ev["t"]) == "hit" and bool(ev.get("cut", false)):
				cuts[int(ev["to"])] = int(cuts.get(int(ev["to"]), 0)) + 1
		sim.step({})
	var right: Fighter = sim.fighters[2]
	var left: Fighter = sim.fighters[3]
	var aside: Fighter = sim.fighters[4]
	check(cuts.get(2, 0) == 1 and cuts.get(3, 0) == 1, "each fighter on the path is sliced exactly once (%s)" % str(cuts))
	check(not cuts.has(4) and aside.state == Fighter.State.NORMAL and aside.balance == Rules.BALANCE_MAX,
		"a fighter off the path is untouched")
	check(right.balance < Rules.BALANCE_MAX and left.balance < Rules.BALANCE_MAX, "the sliced lose balance")
	# Knocked sideways: compare the direction of their launches.
	var sim2 := crowd(["tiger", "panda", "rabbit"],
		[Vector3(0, 0, 3), Vector3(0.5, 0, 0.5), Vector3(-0.4, 0, -1.2)])
	flash_cut(sim2, Vector2(0, -1))
	var vr := Vector2.ZERO
	var vl := Vector2.ZERO
	for i in 8:
		sim2.step({})
		var r: Fighter = sim2.fighters[2]
		var l: Fighter = sim2.fighters[3]
		if vr == Vector2.ZERO and r.state == Fighter.State.KNOCKBACK:
			vr = flat(r.vel)
		if vl == Vector2.ZERO and l.state == Fighter.State.KNOCKBACK:
			vl = flat(l.vel)
	check(vr.x > 0.0 and absf(vr.x) > 2.0 * absf(vr.y), "the one right of the line flies right (%s)" % str(vr))
	check(vl.x < 0.0 and absf(vl.x) > 2.0 * absf(vl.y), "the one left of the line flies left (%s)" % str(vl))
	check(vr.y < 0.0 and vl.y < 0.0, "with a little of the dash's forward in it")
	check(sim2.fighters[1].pos.z < 3.0 - Rules.FLASH_CUT_DISTANCE + 0.1,
		"the cutter passed straight through them (z %.2f)" % (sim2.fighters[1] as Fighter).pos.z)
	done()


func test_flash_cut_bursts_at_its_end() -> void:
	print("flash cut: where the dash ends it bursts, striking a fighter the slice missed away from the end")
	var end_z := 3.0 - Rules.FLASH_CUT_DISTANCE
	var sim := crowd(["tiger", "panda", "rabbit"],
		[Vector3(0, 0, 3), Vector3(1.6, 0, end_z - 0.3), Vector3(-3.5, 0, 0)])
	flash_cut(sim, Vector2(0, -1))
	var bursts := 0
	var burst_hits := {}
	var v := Vector2.ZERO
	for i in 12:
		sim.step({})
		for ev in sim.events:
			if String(ev["t"]) == "flash_cut_burst":
				bursts += 1
			if String(ev["t"]) == "hit" and not bool(ev.get("cut", false)):
				burst_hits[int(ev["to"])] = true
		var near: Fighter = sim.fighters[2]
		if v == Vector2.ZERO and near.state == Fighter.State.KNOCKBACK:
			v = flat(near.vel)
	check(bursts == 1, "one burst per cut (%d)" % bursts)
	check(burst_hits.has(2) and not burst_hits.has(3), "the fighter by the end is struck, the far one isn't (%s)" % str(burst_hits))
	check(v.x > 0.0, "and knocked away from the end point (%s)" % str(v))
	done()


func test_flash_cut_is_weaker_than_a_spin_but_smashes() -> void:
	print("flash cut: a slice drains less than a full spin, but Smashes at zero balance")
	var sim := duel("tiger", "tiger", Vector3(0, 0, 3), Vector3(0.3, 0, 0))
	flash_cut(sim, Vector2(0, -1))
	run(sim, 8)
	var lost := Rules.BALANCE_MAX - (sim.fighters[2] as Fighter).balance
	check(lost > 5.0 and lost < Rules.DRAIN_MAX, "a slice drains %.1f (a spin %.0f)" % [lost, Rules.DRAIN_MAX])
	var smash := duel("tiger", "tiger", Vector3(0, 0, 3), Vector3(0.3, 0, 0))
	var victim: Fighter = smash.fighters[2]
	victim.balance = 0.0
	victim.since_hit = 0.0
	var smashed := false
	for i in full_charge_ticks("tiger"):
		smash.step({1: frame(Vector2.ZERO, Vector2(0, -1), true)})
		victim.balance = 0.0
	smash.step({1: frame(Vector2.ZERO, Vector2(0, -1), true, true)})
	for i in 8:
		for ev in smash.events:
			smashed = smashed or (String(ev["t"]) == "hit" and bool(ev.get("smash", false)) and bool(ev.get("cut", false)))
		smash.step({})
	check(smashed, "a slice at zero balance is a Smash")
	done()


func test_flash_cut_caught_by_a_parry() -> void:
	print("flash cut: a parry timed against it catches it like a swing")
	var sim := duel("tiger", "panda", Vector3(0, 0, 3), Vector3.ZERO)
	var cutter: Fighter = sim.fighters[1]
	var p: Fighter = sim.fighters[2]
	flash_cut(sim, Vector2(0, -1), {2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	var parried := false
	for i in 6:
		for ev in sim.events:
			parried = parried or String(ev["t"]) == "parry"
		if cutter.state == Fighter.State.KNOCKBACK:
			break
		sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, true)})
	for ev in sim.events:
		parried = parried or String(ev["t"]) == "parry"
	check(parried, "a parry event is reported")
	check(cutter.state == Fighter.State.KNOCKBACK and cutter.vel.z > 0.0, "the cutter is stopped and thrown back")
	var normal_parry := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, Rules.FLASH_CUT_CHARGE) * Rules.PARRY_PUSH_POWER / cutter.stat("weight")
	check(cutter.vel.z > normal_parry * 1.2, "a parried Flash Cut knocks the cutter back harder than a normal parry")
	check(cutter.parry_stun_left > 0.0 and not cutter.can_recover(), "the parried cutter is briefly stunned")
	check(cutter.pos.z > p.pos.z, "it never got past the parrying fighter")
	check(p.balance == Rules.BALANCE_MAX and p.state != Fighter.State.KNOCKBACK, "the parrying panda is untouched")
	done()


func test_flash_cut_stops_at_a_stalk() -> void:
	print("flash cut: it stops dead at Bamboo Grove's stalks")
	var c: Vector2 = Rules.STALK_SPOTS[4]
	var r: float = Rules.STALK_RADII[4]
	var sim := fight_on("bamboo_grove", Vector3(c.x, 0, c.y + 4.0), Vector3(-6, 0, 0))
	var f: Fighter = sim.fighters[1]
	flash_cut(sim, Vector2(0, -1))
	run(sim, 10)
	check(f.pos.z >= c.y + r + f.stat("radius") - 0.02, "it stops at the stalk's edge (z %.2f)" % f.pos.z)
	check(f.pos.z < c.y + 4.0 - 1.0, "after dashing up to it")
	check(absf(f.pos.x - c.x) < 0.01, "without sliding round it")
	done()


func test_flash_cut_off_the_edge_is_ringout() -> void:
	print("flash cut: aimed off the edge it rings its own fighter out")
	var sim := duel("tiger", "panda", Vector3(6, 0, 0), Vector3(-5, 0, 0))
	flash_cut(sim, Vector2(1, 0))
	run(sim, 40)
	check(sim.ringout_times.has(1), "the cutter ran off the arena")
	var safe := duel("tiger", "panda", Vector3(-2, 0, 0), Vector3(-5, 0, 4))
	flash_cut(safe, Vector2(1, 0))
	run(safe, 40)
	check(not safe.ringout_times.has(1) and (safe.fighters[1] as Fighter).is_in(), "aimed inward it stays on")
	done()


func test_flash_cut_spares_a_teammate() -> void:
	print("flash cut: it passes through a teammate without slicing")
	var sim := team_fight(Vector3(0, 0, 3), Vector3(0, 0, 0.3), 0, 0)
	flash_cut(sim, Vector2(0, -1))
	run(sim, 10)
	var mate: Fighter = sim.fighters[2]
	check(mate.state == Fighter.State.NORMAL and mate.balance == Rules.BALANCE_MAX, "the teammate is untouched")
	done()


func test_flash_cut_path_for_hazards() -> void:
	print("flash cut: hazards can see the path it dashed this tick")
	var sim := duel("tiger", "panda", Vector3(0, 0, 3), Vector3(-6, 0, 0))
	var f: Fighter = sim.fighters[1]
	flash_cut(sim, Vector2(0, -1))
	check(sim.flash_cuts.has(1) and event_kinds(sim).has("flash_cut"), "the start tick is reported")
	sim.step({})
	check(sim.flash_cuts.has(1), "the path is published while it dashes")
	var c: Dictionary = sim.flash_cuts[1]
	var mid: Vector3 = ((c["from"] as Vector3) + (c["to"] as Vector3)) * 0.5
	check((c["from"] as Vector3).z > (c["to"] as Vector3).z and (c["dir"] as Vector2).is_equal_approx(Vector2(0, -1)),
		"from, to and dir follow the dash")
	check(sim.flash_cut_through(mid + Vector3(0.6, 0, 0), 0.2).has(f), "a prop beside the path is passed through")
	check(sim.flash_cut_through(mid + Vector3(3.0, 0, 0), 0.2).is_empty(), "one 3 m off it is not")
	run(sim, 10)
	check(sim.flash_cuts.is_empty() and sim.flash_cut_through(mid, 1.0).is_empty(), "nothing once the dash is over")
	done()


func test_flash_cut_prediction_replay() -> void:
	print("flash cut: client replay through charge, cut and recovery matches the server")
	var all_ok := true
	for arena: String in ["dojo", "bamboo_grove"]:
		for n: String in Rules.ANIMALS:
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			var aim := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
			var inputs: Array[InputFrame] = []
			for i in 90:
				var mv := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0)
				inputs.append(frame(mv, aim, i <= 45, i == 45))
			for snap_at in [40, 47, 53]:
				var hz := Hazard.make(arena)
				var server := animal_fighter(n, Vector3(-1, 0, 2))
				var snapshot: Array = []
				var cut := false
				for i in inputs.size():
					server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, hz)
					cut = cut or server.cut_started
					if i == snap_at:
						snapshot = server.to_array()
				var client := Fighter.new()
				client.set_animal(n)
				client.apply_array(snapshot)
				var client_hz := Hazard.make(arena)
				for i in range(snap_at + 1, inputs.size()):
					client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, client_hz)
				if not cut or not (client.pos.is_equal_approx(server.pos) and client.state == server.state):
					all_ok = false
					printerr("    %s on %s from tick %d: cut %s, client %s vs server %s" % [n, arena, snap_at,
						str(cut), str(client.pos), str(server.pos)])
	check(all_ok, "every animal Flash Cuts, and the replay equals the server, on the dojo and in the bamboo")
	done()


func test_bot_flash_cuts_but_not_off_the_edge() -> void:
	print("bots: fully charged near an opponent they Flash Cut, never off the edge")
	var brain := BotBrain.new(3)
	var me := animal_fighter("tiger", Vector3.ZERO)
	me.state = Fighter.State.CHARGING
	me.charge = 1.0
	var cut := false
	for i in 120:
		var f := InputFrame.new()
		brain.think(me, [{"pos": Vector3(0, 0, -3), "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
		cut = cut or (f.dodge and f.swing)
	check(cut, "it presses Dodge while holding the full charge")
	var edge := BotBrain.new(3)
	var near_edge := animal_fighter("tiger", Vector3(6.5, 0, 0))
	near_edge.state = Fighter.State.CHARGING
	near_edge.charge = 1.0
	var off := false
	for i in 300:
		var f := InputFrame.new()
		edge.think(near_edge, [{"pos": Vector3(8.0, 0, 0), "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
		off = off or f.dodge
	check(not off, "it never cuts toward the edge")
	done()


# --- The Light Signatures: Power Chord, Cheesy Scurry, Ping-Pong Smash, Umbrella Glide

## Steps sim until fighter 1 has popped up from its burrow (or n ticks).
func pop_up(sim: RoundSim, n := 40) -> void:
	for i in n:
		sim.step({})
		if not (sim.fighters[1] as Fighter).is_burrowed():
			return


func pulse_events(sim: RoundSim) -> Array:
	return sim.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "sig_fx" and String(e["k"]) == "pulse")


func test_light_rabbit_chord_stops_when_struck() -> void:
	print("Power Chord: struck out of her chord, the later pulses stop")
	var sim := duel("rabbit", "tiger", Vector3.ZERO, Vector3(3.0, 0, 0))
	var r: Fighter = sim.fighters[1]
	use_sig(sim)
	pop_up(sim)
	check(pulse_events(sim).size() == 1, "the first pulse rings out as she pops up")
	check(r.apply_hit(Vector2(-1, 0), 0.5, 1.0), "she can be struck while she plays")
	var later := 0
	for i in 40:
		sim.step({})
		later += pulse_events(sim).size()
	check(later == 0, "no later pulses (%d)" % later)
	done()


func test_light_rabbit_pop_parried_plays_no_chord() -> void:
	print("Power Chord: a Parry turns the pop-up strike back, and no pulse rings out")
	var sim := duel("rabbit", "panda", Vector3.ZERO, Vector3(1.4, 0, 0))
	var r: Fighter = sim.fighters[1]
	var t := float(Rules.signature("rabbit")["time"])
	use_sig(sim)
	var pulses := 0
	var parried := false
	for i in 60:
		var parry := r.is_burrowed() and r.state_time >= t - 3.0 * Rules.DT and r.state_time < t - 2.0 * Rules.DT
		sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, parry)})
		pulses += pulse_events(sim).size()
		parried = parried or has_event(sim, "parry")
	check(parried and r.state != Fighter.State.SIGNATURE, "the panda parries the pop-up")
	check(pulses == 0, "and the chord never rings out (%d pulses)" % pulses)
	check((sim.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "the parrying panda is untouched")
	done()


func test_light_rabbit_prediction_replay() -> void:
	print("Power Chord: client replay matches the server through the burrow and the chord")
	var inputs: Array[InputFrame] = []
	for i in 80:
		var f := frame(Vector2(cos(i * 0.25), sin(i * 0.2)).limit_length(1.0), Vector2(0, -1))
		f.signature = i == 5
		inputs.append(f)
	var server := animal_fighter("rabbit", Vector3.ZERO)
	var snaps := {}
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if i == 20 or i == 40:
			snaps[i] = server.to_array()
	var all_ok := true
	for at: int in snaps:
		var client := Fighter.new()
		client.set_animal("rabbit")
		client.apply_array(snaps[at])
		for i in range(at + 1, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		all_ok = all_ok and client.pos.is_equal_approx(server.pos) and client.state == server.state
	check(all_ok, "replays from underground and from mid-chord both equal the server")
	done()


func test_light_mouse_cheese_slows_opponents() -> void:
	print("Cheesy Scurry: a cheese puddle where the mouse starts slows an opponent who walks through it")
	var sim := duel("mouse", "tiger", Vector3.ZERO, Vector3(-4, 0, 0))
	use_sig(sim, Vector2(0, 1), Vector2(0, 1))
	check(sim.cheese.size() == 1 and (sim.cheese[0]["pos"] as Vector3).length() < 0.4,
		"the puddle lands where it started")
	var t: Fighter = sim.fighters[2]
	var stuck := false
	for i in 12:
		sim.step({1: frame(Vector2(0, 1)), 2: frame(Vector2(1, 0))})
		stuck = stuck or has_event(sim, "cheese_stuck")
	check(stuck and t.slow_time > 0.0, "the tiger walking into it is stuck (%.2f s)" % t.slow_time)
	var x0 := t.pos.x
	run(sim, 0)
	sim.step({2: frame(Vector2(1, 0))})
	var slowed := t.pos.x - x0
	var free := animal_fighter("tiger", Vector3.ZERO)
	free.step(frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS)
	check(is_equal_approx(slowed, free.pos.x * Rules.CHEESE_SLOW_MULT),
		"it walks at %.0f%% speed (%.3f vs %.3f m a tick)" % [100.0 * Rules.CHEESE_SLOW_MULT, slowed, free.pos.x])
	# Out of the puddle it stays slowed a while, then is free again.
	t.pos = Vector3(-6, 0, 0)
	var ticks := 0
	while t.slow_time > 0.0 and ticks < 200:
		sim.step({})
		ticks += 1
	var want := int(round(Rules.CHEESE_SLOW_TIME * Rules.TICK_RATE))
	check(absi(ticks - want) <= 1, "the cheese on its feet lasts %.1f s after it steps out (%d ticks)" % [Rules.CHEESE_SLOW_TIME, ticks])
	done()


func test_light_mouse_cheese_spares_mouse_and_teammates() -> void:
	print("Cheesy Scurry: the mouse and its teammates walk through the cheese unharmed; a dodge rolls over it")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "mouse", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0.5, 0, 0)
	(sim.fighters[3] as Fighter).pos = Vector3(-0.5, 0, 0.3)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim, Vector2(0, -1), Vector2(0, -1))
	(sim.fighters[1] as Fighter).sig_buff = 0.0
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO  # back in its own puddle
	sim.step({})
	check((sim.fighters[1] as Fighter).slow_time == 0.0, "the mouse is not slowed by its own cheese")
	check((sim.fighters[2] as Fighter).slow_time == 0.0, "nor is its teammate")
	check((sim.fighters[3] as Fighter).slow_time > 0.0, "the opponent is")
	var d := duel("mouse", "tiger", Vector3.ZERO, Vector3(-2.6, 0, 0))
	use_sig(d, Vector2(0, 1), Vector2(0, 1))
	var t: Fighter = d.fighters[2]
	d.step({2: frame(Vector2(1, 0), Vector2.ZERO, false, true)})
	var rolled := true
	for i in int(Rules.DODGE_TIME * Rules.TICK_RATE) - 1:
		d.step({})
		rolled = rolled and (t.state != Fighter.State.DODGE or t.slow_time == 0.0)
	check(rolled, "a dodge rolls over it without sticking")
	done()


func test_light_mouse_cheese_dries_up() -> void:
	print("Cheesy Scurry: the puddle dries up after its time")
	var sim := duel("mouse", "tiger", Vector3.ZERO, Vector3(-6, 0, 0))
	use_sig(sim)
	run(sim, int(Rules.CHEESE_TIME * Rules.TICK_RATE) - 2)
	check(sim.cheese.size() == 1, "still there just before %.0f s" % Rules.CHEESE_TIME)
	run(sim, 3)
	check(sim.cheese.is_empty(), "gone after")
	done()


func test_light_mouse_cheese_snapshot_sync() -> void:
	print("Cheesy Scurry: the puddles and a fighter's slow travel in the snapshot")
	var room := Room.new("TEST")
	room._rng.seed = 3
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "mouse")
	room.add_player(6, "Bo", "tiger")
	room.start_match()
	room.sim.phase = RoundSim.Phase.FIGHT
	room.sim.step({5: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	var snap := room.snapshot_for(6)
	var ch: Array = snap["ch"]
	check(ch.size() == 1 and int(ch[0][0]) == 5, "the puddle and its mouse are in the snapshot")
	var t: Fighter = room.sim.fighters[6]
	t.slow_time = 1.25
	var copy := Fighter.new()
	copy.set_animal("tiger")
	copy.apply_array(t.to_array())
	check(is_equal_approx(copy.slow_time, 1.25), "slow_time round-trips through the fighter array")
	var old := Fighter.new()
	old.apply_array(t.to_array().slice(0, 19))
	check(old.slow_time == 0.0, "an older array without it applies as not slowed")
	done()


func test_light_mouse_cheese_slow_prediction_replay() -> void:
	print("Cheesy Scurry: a slowed fighter's own client replays its slowed walk exactly")
	var sim := duel("mouse", "tiger", Vector3(-1, 0, 0), Vector3(-3, 0, 0))
	use_sig(sim, Vector2(0, 1), Vector2(0, 1))
	var inputs: Array[InputFrame] = []
	for i in 100:
		inputs.append(frame(Vector2(1.0, 0.3 * sin(i * 0.3)).limit_length(1.0), Vector2(1, 0)))
	var t: Fighter = sim.fighters[2]
	var snapshot: Array = []
	var slowed_at_snap := 0.0
	for i in inputs.size():
		sim.step({2: inputs[i]})
		if i == 70:  # walked out of the puddle, cheese still on its feet
			snapshot = t.to_array()
			slowed_at_snap = t.slow_time
	check(slowed_at_snap > 0.0, "it is slowed when the snapshot is taken (%.2f s)" % slowed_at_snap)
	var client := Fighter.new()
	client.set_animal("tiger")
	client.apply_array(snapshot)
	for i in range(71, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS, sim.hazard)
	check(slowed_at_snap < Rules.CHEESE_SLOW_TIME and t.slow_time < slowed_at_snap, "out of the puddle, the slow wears off")
	check(client.pos.is_equal_approx(t.pos) and is_equal_approx(client.slow_time, t.slow_time),
		"the replay equals the server (%s vs %s)" % [str(client.pos), str(t.pos)])
	done()


func test_light_frog_smack_is_parried() -> void:
	print("Ping-Pong Smash: a fighter who lands and parries turns the paddle back on the frog")
	var sim := duel("frog", "panda", Vector3.ZERO, Vector3(0, 0, -4.0))
	var frog: Fighter = sim.fighters[1]
	var p: Fighter = sim.fighters[2]
	use_sig(sim)
	var parried := false
	var smacked := false
	for i in 40:
		var parry := p.state == Fighter.State.NORMAL and frog.state == Fighter.State.SIGNATURE \
			and frog.state_time >= Rules.PADDLE_LAST - 4.0 * Rules.DT
		sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, parry)})
		parried = parried or has_event(sim, "parry")
		for ev in sim.events:
			smacked = smacked or (String(ev["t"]) == "sig_fx" and String(ev["k"]) == "smack")
	check(smacked and parried, "the late smack is parried")
	check(frog.state == Fighter.State.KNOCKBACK or frog.balance < Rules.BALANCE_MAX, "the frog is thrown back")
	check(frog.vel.z > 0.0 or frog.pos.z > 0.5, "away from the panda, back down the lane (z %.2f)" % frog.pos.z)
	done()


func test_light_frog_tongue_reels_in_a_heavy() -> void:
	print("Ping-Pong Smash: the tongue reels even a steady heavy from the far end of the lane into the paddle's reach")
	for a: String in ["elephant", "rhino", "panda", "bear", "tiger"]:
		var r := float(Rules.archetype(String(Rules.ANIMALS[a]["archetype"]))["radius"])
		var sim := duel("frog", a, Vector3.ZERO, Vector3(0, 0, -(float(Rules.signature("frog")["range"]) + r - 0.05)))
		use_sig(sim)
		var smacked := false
		for i in 30:
			run(sim, 1)
			smacked = smacked or sim.events.any(func(ev: Dictionary) -> bool:
				return String(ev["t"]) == "sig_fx" and String(ev["k"]) == "smack")
		check(smacked, "the %s at full Balance is pulled in and smacked" % a)
	# Struck away by someone else on the way in, the tongue lets go of it.
	var sim2 := duel("frog", "elephant", Vector3.ZERO, Vector3(0, 0, -6.0))
	var e: Fighter = sim2.fighters[2]
	use_sig(sim2)
	run(sim2, int(0.2 * Rules.TICK_RATE) + 3)
	e.apply_hit(Vector2(0, -1), 0.5, 1.0)
	run(sim2, 2)
	check(e.vel.z < 0.0, "a fighter knocked away mid-pull is not reeled back (vel z %.1f)" % e.vel.z)
	done()


func test_light_frog_smack_spares_a_teammate() -> void:
	print("Ping-Pong Smash: a teammate in the lane is neither pulled nor smacked")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "frog", "team": 0}, {"id": 2, "animal": "tiger", "team": 0}])
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, -3.0)
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var touched := false
	for i in 40:
		sim.step({})
		for ev: Dictionary in sim.events:
			touched = touched or int(ev.get("to", 0)) == 2
	check(not touched and (sim.fighters[2] as Fighter).state == Fighter.State.NORMAL, "the teammate is untouched")
	done()


func test_light_duck_glide_is_long_and_steerable() -> void:
	print("Umbrella Glide: from the ground, a long floating glide she steers, landing where she steered")
	var d := animal_fighter("duck", Vector3.ZERO)
	d.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true), Rules.DT, Rules.ARENA_RADIUS)
	check(d.is_gliding(), "the umbrella opens")
	var air := 0
	var sink := 0.0
	while d.state == Fighter.State.SIGNATURE and air < 120:
		d.step(frame(Vector2(1, 0)), Rules.DT, Rules.ARENA_RADIUS)
		sink = minf(sink, d.vel.y)
		air += 1
	check(air >= int(1.2 * Rules.TICK_RATE), "it floats for %.2f s" % (air * Rules.DT))
	check(sink >= -Rules.UMBRELLA_SINK - 0.001, "never sinking faster than %.1f m/s (%.2f)" % [Rules.UMBRELLA_SINK, sink])
	check(d.pos.x > 4.0 and absf(d.pos.z) < 0.01, "steered %.1f m where the stick pointed" % d.pos.x)
	done()


func test_light_duck_drops_early_and_whacks() -> void:
	print("Umbrella Glide: pressed again she closes the umbrella and drops, whacking all round where she lands")
	var sim := brawl(["duck", "tiger", "tiger", "tiger"],
		[Vector3.ZERO, Vector3(1.6, 0, 0), Vector3(-2.9, 0, 0), Vector3(0, 0, 6.0)])
	var d: Fighter = sim.fighters[1]
	use_sig(sim)
	run(sim, int(0.4 * Rules.TICK_RATE))
	check(d.is_gliding(), "gliding")
	use_sig(sim)
	check(not d.is_gliding() and d.state == Fighter.State.SIGNATURE, "the umbrella snaps shut")
	var ticks := 0
	var whacks := 0
	var shoved := {}
	while ticks < 40:
		sim.step({})
		ticks += 1
		shoved.merge(shoved_ids(sim))
		for ev in sim.events:
			whacks += int(String(ev["t"]) == "sig_fx" and String(ev["k"]) == "whack")
		if d.state != Fighter.State.SIGNATURE and ticks > 3:
			break
	check(ticks < int(0.5 * Rules.TICK_RATE), "and drops fast (%d ticks)" % ticks)
	check(whacks == 1, "one whack as she lands")
	check((sim.fighters[2] as Fighter).state == Fighter.State.KNOCKBACK and (sim.fighters[2] as Fighter).vel.x > 0.0,
		"the tiger beside her is whacked away")
	check(shoved.has(3) and not shoved.has(2), "the whack's gust shoves the one a little further off")
	check(not shoved.has(4) and (sim.fighters[4] as Fighter).state == Fighter.State.NORMAL, "not the far one")
	done()


func test_light_duck_whack_is_parried() -> void:
	print("Umbrella Glide: a Parry turns the landing whack back on her")
	var sim := duel("duck", "panda", Vector3.ZERO, Vector3(1.6, 0, 0))
	var d: Fighter = sim.fighters[1]
	use_sig(sim)
	var parried := false
	for i in 60:
		var parry := d.state == Fighter.State.SIGNATURE and d.pos.y < 0.12 and d.vel.y < 0.0
		sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, parry)})
		parried = parried or has_event(sim, "parry")
		if parried:
			break
	check(parried and d.state == Fighter.State.KNOCKBACK and d.vel.x < 0.0, "the duck is thrown back")
	check((sim.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "the parrying panda is untouched")
	done()


func test_light_duck_glide_prediction_replay() -> void:
	print("Umbrella Glide: client replay matches the server through a glide, an early drop and mid-knockback")
	var all_ok := true
	for launched: bool in [false, true]:
		var inputs: Array[InputFrame] = []
		for i in 80:
			var f := frame(Vector2(cos(i * 0.15), sin(i * 0.11)).limit_length(1.0), Vector2.ZERO)
			f.signature = i == 4 or i == 25
			inputs.append(f)
		var server := animal_fighter("duck", Vector3.ZERO)
		if launched:
			server.apply_hit(Vector2(1, 0), 0.8, 1.0)
		var snaps := {}
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if i == 12 or i == 26:
				snaps[i] = server.to_array()
		for at: int in snaps:
			var client := Fighter.new()
			client.set_animal("duck")
			client.apply_array(snaps[at])
			for i in range(at + 1, inputs.size()):
				client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if not (client.pos.is_equal_approx(server.pos) and client.state == server.state):
				all_ok = false
				printerr("    launched %s, from tick %d: %s vs %s" % [launched, at, str(client.pos), str(server.pos)])
	check(all_ok, "every replay equals the server")
	done()


# --- Bounce Bounce Pounce (Tiger) ----------------------------------------------

## The tiger's hops as Rules gives them.
func tiger_hops() -> Array:
	return Rules.signature("tiger")["hops"]


## Steps sim until fighter 1's signature is over (at most n ticks), holding aim;
## returns the "sig_fx" events of its landings or blows, in order.
func sig_fx_until_done(sim: RoundSim, n: int, aim := Vector2(0, -1), others := {}) -> Array:
	var out: Array = []
	var f: Fighter = sim.fighters[1]
	for i in n:
		var inputs := others.duplicate()
		inputs[1] = frame(Vector2.ZERO, aim)
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "sig_fx" and int(ev["id"]) == 1:
				out.append(ev)
		if f.state != Fighter.State.SIGNATURE:
			break
	return out


func test_sig_tiger_bounces_three_times() -> void:
	print("signature: Tiger's Bounce Bounce Pounce: three hops, each landing strikes, the last the biggest")
	var hops := tiger_hops()
	var d0 := float(hops[0]["distance"])
	var d1 := float(hops[1]["distance"])
	var d2 := float(hops[2]["distance"])
	# Rabbits at the first and the last landing spots, far enough apart to be struck once each.
	var sim := brawl(["tiger", "rabbit", "rabbit"],
		[Vector3(0, 0, 4), Vector3(1.2, 0, 4 - d0), Vector3(0.4, 0, 4 - d0 - d1 - d2 - 0.3)])
	var tiger: Fighter = sim.fighters[1]
	use_sig(sim)
	check(tiger.state == Fighter.State.SIGNATURE and tiger.sig_kind() == "bounce", "the tiger starts bouncing")
	var peaks: Array[float] = [0.0, 0.0, 0.0]
	var landings: Array = []
	var hits: Array = []
	var shoves_before_last := 0
	for i in 60:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		var hop := mini(landings.size(), 2)
		peaks[hop] = maxf(peaks[hop], tiger.pos.y)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "sig_fx":
				landings.append([String(ev["k"]), int(ev["n"]), tiger.pos])
			if String(ev["t"]) == "hit" and int(ev["by"]) == 1:
				hits.append(ev)
			if String(ev["t"]) == "shove" and landings.size() < 3:
				shoves_before_last += 1
		if tiger.state != Fighter.State.SIGNATURE:
			break
	check(landings.size() == 3, "it lands three times (%d)" % landings.size())
	if landings.size() == 3:
		check(String(landings[0][0]) == "bounce" and String(landings[1][0]) == "bounce" and String(landings[2][0]) == "pounce",
			"bounce, bounce, pounce")
		var z0 := float((landings[0][2] as Vector3).z)
		var z2 := float((landings[2][2] as Vector3).z)
		check(absf(z0 - (4.0 - d0)) < 0.3, "the first hop lands %.1f m on (z %.2f)" % [d0, z0])
		check(absf(z2 - (4.0 - d0 - d1 - d2)) < 0.5, "the last lands %.1f m from the start (z %.2f)" % [d0 + d1 + d2, z2])
	check(peaks[0] > 0.4 and peaks[2] > peaks[0] + 0.2, "the last hop is the highest (%.2f vs %.2f m)" % [peaks[2], peaks[0]])
	check(tiger.state == Fighter.State.NORMAL and tiger.pos.y == 0.0, "and it stands again after the last")
	var by_target := {}
	for h: Dictionary in hits:
		by_target[int(h["to"])] = float(h["c"])
	check(by_target.has(2) and is_equal_approx(by_target[2], float(hops[0]["charge"])), "the first landing strikes the rabbit there lightly")
	check(by_target.has(3) and is_equal_approx(by_target[3], float(hops[2]["charge"])), "the last strikes the far rabbit hard")
	check(shoves_before_last == 0, "only the last landing sends a Shockwave")
	done()


func test_sig_tiger_bounces_steer() -> void:
	print("signature: Bounce Bounce Pounce steers with the aim, mid-hop")
	var sim := duel("tiger", "rabbit", Vector3.ZERO, Vector3(-7, 0, 0))
	var tiger: Fighter = sim.fighters[1]
	use_sig(sim, Vector2(0, -1))
	var z_turn := 0.0
	for i in 60:
		var aim := Vector2(0, -1) if i < 10 else Vector2(1, 0)
		if i == 10:
			z_turn = tiger.pos.z
		sim.step({1: frame(Vector2.ZERO, aim)})
		if tiger.state != Fighter.State.SIGNATURE:
			break
	check(tiger.pos.x > 3.5 and absf(tiger.pos.z - z_turn) < 0.01, "it turned with the aim and kept going (%s)" % str(tiger.pos))
	done()


func test_sig_tiger_bounce_parried_ends_the_chain() -> void:
	print("signature: a Parry at a landing turns it back and ends the chain")
	var d0 := float(tiger_hops()[0]["distance"])
	var sim := duel("tiger", "panda", Vector3(0, 0, 4), Vector3(0, 0, 4 - d0 - 0.9))
	var tiger: Fighter = sim.fighters[1]
	var panda: Fighter = sim.fighters[2]
	use_sig(sim)
	var land_tick := int(round(float(tiger_hops()[0]["time"]) * Rules.TICK_RATE))
	var landings := 0
	var parried := false
	for i in 50:
		var inputs := {1: frame(Vector2.ZERO, Vector2(0, -1))}
		if i == land_tick - 3:
			inputs[2] = frame(Vector2.ZERO, Vector2.ZERO, false, false, true)
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			landings += 1 if String(ev["t"]) == "sig_fx" else 0
			parried = parried or String(ev["t"]) == "parry"
		if tiger.state == Fighter.State.KNOCKBACK:
			break
	check(parried and tiger.state == Fighter.State.KNOCKBACK and tiger.vel.z > 0.0, "the tiger is thrown back")
	check(landings == 1 and panda.balance == Rules.BALANCE_MAX, "after one landing; the panda is untouched")
	run(sim, 30)
	check(not has_event(sim, "sig_fx") and tiger.state != Fighter.State.SIGNATURE, "no more bounces")
	done()


func test_sig_tiger_bounce_off_the_edge_strikes_nobody() -> void:
	print("a bounce that lands off the arena rings the tiger out and strikes nobody")
	var sim := duel("tiger", "rabbit", Vector3(7.6, 0, 0), Vector3(8.6, 0, 0.6))
	use_sig(sim, Vector2(1, 0))
	var struck := false
	for i in 60:
		sim.step({1: frame(Vector2.ZERO, Vector2(1, 0))})
		for ev in sim.events:
			struck = struck or String(ev["t"]) == "hit"
	check(sim.ringout_times.has(1), "the tiger rings out")
	check(not struck and not sim.ringout_times.has(2), "and takes nobody with it")
	done()


func test_sig_tiger_bounce_spares_teammates() -> void:
	print("teams: Bounce Bounce Pounce's landings and Shockwave spare a teammate")
	var hops := tiger_hops()
	var d := float(hops[0]["distance"]) + float(hops[1]["distance"]) + float(hops[2]["distance"])
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "tiger", "team": 0}, {"id": 2, "animal": "rabbit", "team": 0},
		{"id": 3, "animal": "rabbit", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3(0, 0, 4)
	(sim.fighters[2] as Fighter).pos = Vector3(0.8, 0, 4 - d)
	(sim.fighters[3] as Fighter).pos = Vector3(-0.8, 0, 4 - d)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var touched := false
	for i in 60:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		for ev: Dictionary in sim.events:
			touched = touched or int(ev.get("to", 0)) == 2
	var mate: Fighter = sim.fighters[2]
	check(not touched and is_equal_approx(mate.balance, Rules.BALANCE_MAX), "the teammate is neither struck nor shoved")
	check((sim.fighters[3] as Fighter).balance < Rules.BALANCE_MAX, "the opponent beside it is struck")
	done()


func test_sig_tiger_bounce_prediction_replay() -> void:
	print("signature: client replay matches the server through the bounces, from a snapshot taken mid-hop")
	var inputs: Array[InputFrame] = []
	for i in 60:
		var f := frame(Vector2.ZERO, Vector2(cos(i * 0.15), -absf(sin(i * 0.15)) - 0.2))
		f.signature = i == 2
		inputs.append(f)
	var all_ok := true
	for snap_at: int in [8, 14, 25, 33]:
		var server := animal_fighter("tiger", Vector3.ZERO)
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if i == snap_at:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.set_animal("tiger")
		client.apply_array(snapshot)
		var landed := 0
		for i in range(snap_at + 1, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			landed += 1 if client.bounce_landed >= 0 else 0
		if not (client.pos.is_equal_approx(server.pos) and client.state == server.state
				and is_equal_approx(client.sig_cooldown, server.sig_cooldown)):
			all_ok = false
			printerr("    from tick %d: client %s vs server %s" % [snap_at, str(client.pos), str(server.pos)])
	check(all_ok, "every replay equals the server")
	done()


func test_light_signatures_spare_teammates() -> void:
	print("teams: the Power Chord's pulses and the umbrella's whack spare teammates")
	for n: String in ["rabbit", "duck"]:
		var sim := RoundSim.new()
		sim.setup([{"id": 1, "animal": n, "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
			{"id": 3, "animal": "tiger", "team": 1}])
		(sim.fighters[1] as Fighter).pos = Vector3.ZERO
		(sim.fighters[2] as Fighter).pos = Vector3(1.5, 0, 0)
		(sim.fighters[3] as Fighter).pos = Vector3(-1.5, 0, 0)
		sim.phase = RoundSim.Phase.FIGHT
		use_sig(sim)
		var touched := false
		var hit_foe := false
		for i in 80:
			sim.step({})
			for ev: Dictionary in sim.events:
				touched = touched or int(ev.get("to", 0)) == 2
				hit_foe = hit_foe or int(ev.get("to", 0)) == 3
		var mate: Fighter = sim.fighters[2]
		check(not touched and mate.balance == Rules.BALANCE_MAX, "%s: the teammate is untouched" % n)
		check(hit_foe, "%s: the opponent is not" % n)
	done()


func test_light_bots_use_their_signatures() -> void:
	print("bots: the Light fighters use their Signatures where they work")
	var tries := func(animal: String, gap: float) -> bool:
		var sim := duel(animal, "tiger", Vector3.ZERO, Vector3(0, 0, -gap))
		var brain := BotBrain.new(4)
		for i in 400:
			if brain.think_in_sim(sim, 1).signature:
				return true
		return false
	check(tries.call("rabbit", 5.5) and not tries.call("rabbit", 1.0), "Jade Rabbit tunnels over from mid range, not point-blank")
	check(tries.call("mouse", 1.5) and not tries.call("mouse", 5.0), "Xiao Shu drops the cheese on a close opponent")
	check(tries.call("frog", 4.5) and not tries.call("frog", 1.2), "Lily-Za lashes from the tongue's range")
	check(tries.call("duck", 3.5) and not tries.call("duck", 8.0), "Auntie Yaya glides over from nearby")
	# A gliding duck's bot drops onto an opponent right under her.
	var sim := duel("duck", "tiger", Vector3.ZERO, Vector3(-5, 0, 0))
	var duck: Fighter = sim.fighters[1]
	use_sig(sim)
	run(sim, int(0.4 * Rules.TICK_RATE))
	(sim.fighters[2] as Fighter).pos = Vector3(duck.pos.x + 0.3, 0, duck.pos.z)
	var brain := BotBrain.new(2)
	check(brain.think_in_sim(sim, 1).signature, "a gliding duck drops on the opponent below")
	done()


# --- Lotus Dance (Crane) --------------------------------------------------------

## Fighter 2 (a crane) starts its Lotus Dance this tick.
func dance(sim: RoundSim) -> Fighter:
	sim.step({2: frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true)})
	return sim.fighters[2]


func test_sig_crane_lotus_dance_flings_strikers() -> void:
	print("signature: Crane's Lotus Dance spins and flings whoever strikes it, and does not budge")
	var sim := duel("tiger", "crane", Vector3.ZERO, Vector3(0, 0, -1.5))
	var tiger: Fighter = sim.fighters[1]
	var c := dance(sim)
	check(c.is_dancing() and c.is_rooted(), "the crane dances, rooted")
	run(sim, 8)  # the petals' ripple nudges the tiger back a little; let it settle
	tiger.pos = Vector3.ZERO
	tiger.state = Fighter.State.NORMAL
	tiger.vel = Vector3.ZERO
	var crane_at := c.pos
	swing_at(sim, 10, Vector2(0, -1))
	var lotus := sim.events.filter(func(e: Dictionary) -> bool: return String(e["t"]) == "lotus")
	check(lotus.size() == 1 and int(lotus[0]["by"]) == 2 and int(lotus[0]["to"]) == 1, "the swing is turned back (a \"lotus\" event)")
	check(tiger.state == Fighter.State.KNOCKBACK and tiger.vel.z > 0.0, "the tiger is flung away from the crane (vel %s)" % str(tiger.vel))
	var swirl := deg_to_rad(float(Rules.signature("crane")["swirl"]))
	check(absf(flat(tiger.vel).angle_to(Vector2(0, 1).rotated(swirl))) < 0.05, "spun round %.0f° in the turn of the dance" % rad_to_deg(swirl))
	check(tiger.balance < Rules.BALANCE_MAX, "and loses balance (%.0f)" % tiger.balance)
	check(c.pos.is_equal_approx(crane_at) and c.balance == Rules.BALANCE_MAX, "the crane neither moves nor loses balance")
	check(c.is_dancing() and not event_kinds(sim).has("hit"), "and dances on; nobody reports a hit on it")
	done()


func test_sig_crane_lotus_dance_lasts_the_whole_dance() -> void:
	print("signature: the Lotus Dance turns back every strike for its whole time, then ends")
	var sim := brawl(["bear", "crane", "rhino"], [Vector3(0, 0, -1.6), Vector3.ZERO, Vector3(0, 0, 4)])
	var bear: Fighter = sim.fighters[1]
	var rhino: Fighter = sim.fighters[3]
	var c := dance(sim)
	run(sim, 6)
	# The bear's hook reaches it: turned back.
	bear.pos = Vector3(0, 0, -1.6)
	bear.state = Fighter.State.NORMAL
	bear.vel = Vector3.ZERO
	sim.step({1: frame(Vector2.ZERO, Vector2(0, 1), false, false, false, true)})
	for i in int(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE) + 1:
		sim.step({})
		if bear.state == Fighter.State.KNOCKBACK:
			break
	check(bear.state == Fighter.State.KNOCKBACK and bear.vel.z < 0.0, "the bear's Catch of the Day is turned back on him")
	# Then the rhino's Stampede runs into it: flung, its charge over.
	sim.step({3: frame(Vector2.ZERO, Vector2(0, -1), false, false, false, true)})
	for i in 12:
		sim.step({})
		if rhino.state == Fighter.State.KNOCKBACK:
			break
	check(rhino.state == Fighter.State.KNOCKBACK and rhino.vel.z > 0.0, "a Stampede is turned back on the rhino")
	check(c.is_dancing() and c.pos.is_equal_approx(Vector3.ZERO) and c.balance == Rules.BALANCE_MAX, "the crane is untouched")
	run(sim, int(float(Rules.signature("crane")["time"]) * Rules.TICK_RATE))
	check(c.state == Fighter.State.NORMAL and not c.is_rooted(), "the dance ends after its time")
	done()


func test_sig_crane_lotus_dance_catches_a_flash_cut() -> void:
	print("signature: the Lotus Dance stops a Flash Cut and flings the cutter")
	var sim := crowd(["tiger", "crane"], [Vector3(0, 0, 3), Vector3(0, 0, 0)])
	var t: Fighter = sim.fighters[1]
	var c := dance(sim)
	flash_cut(sim, Vector2(0, -1))
	run(sim, 4)
	check(t.state == Fighter.State.KNOCKBACK and t.vel.z > 0.0, "the cutter is flung back (vel %s)" % str(t.vel))
	check(c.is_dancing() and c.balance == Rules.BALANCE_MAX, "the crane dances on, untouched")
	done()


func test_sig_crane_lotus_dance_rooted_and_teammates() -> void:
	print("signature: the dancing crane is not launched nor shoved, and a teammate's swing just passes")
	var sim := duel("crane", "rhino", Vector3.ZERO, Vector3(0.6, 0, 0))
	var c: Fighter = sim.fighters[1]
	use_sig(sim)
	check(c.is_rooted(), "rooted")
	check(not c.launch(Vector3(0, 10, 0)), "a vent cannot launch it")
	run(sim, 5)
	check(is_equal_approx(c.pos.x, 0.0) and is_equal_approx(c.pos.z, 0.0), "the rhino cannot shove it")
	var team := RoundSim.new()
	team.setup([{"id": 1, "animal": "tiger", "team": 0}, {"id": 2, "animal": "crane", "team": 0}])
	(team.fighters[1] as Fighter).pos = Vector3.ZERO
	(team.fighters[2] as Fighter).pos = Vector3(0, 0, -1.5)
	team.phase = RoundSim.Phase.FIGHT
	var mate := dance(team)
	swing_at(team, 10, Vector2(0, -1))
	check((team.fighters[1] as Fighter).state != Fighter.State.KNOCKBACK and not event_kinds(team).has("lotus"),
		"a teammate's swing is not turned back")
	check(mate.is_dancing() and mate.balance == Rules.BALANCE_MAX, "nor does it touch the dancer")
	done()


func test_sig_crane_lotus_dance_glides_slowly_and_replays() -> void:
	print("signature: the dancing crane glides slowly, and the client's replay matches the server")
	var inputs: Array[InputFrame] = []
	for i in 80:
		var f := frame(Vector2(1, 0), Vector2(cos(i * 0.3), sin(i * 0.3)))
		f.signature = i == 3
		inputs.append(f)
	var server := animal_fighter("crane", Vector3.ZERO)
	var snapshot: Array = []
	var x_start := 0.0
	var x_mid := 0.0
	for i in inputs.size():
		server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if i == 3:
			x_start = server.pos.x
		if i == 33:
			x_mid = server.pos.x
		if i == 20:
			snapshot = server.to_array()
	var glide := (x_mid - x_start) / 1.0
	var want := float(Rules.archetype("medium")["speed"]) * float(Rules.signature("crane")["speed_mult"])
	check(absf(glide - want) < 0.1, "it glides at %.2f m/s (walking %.1f)" % [glide, float(Rules.archetype("medium")["speed"])])
	var client := Fighter.new()
	client.set_animal("crane")
	client.apply_array(snapshot)
	check(client.is_dancing(), "the snapshot carries the dance")
	for i in range(21, inputs.size()):
		client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
	check(client.pos.is_equal_approx(server.pos) and client.state == server.state, "the replay equals the server")
	done()


# --- Pouch Punch (Kangaroo) ------------------------------------------------------

## Seconds into Pouch Punch at which its bound lands.
func kangaroo_land() -> float:
	var s := Rules.signature("kangaroo")
	return float(s["crouch"]) + float(s["hop_time"])


func test_sig_kangaroo_pouch_punch_flurry_then_kick() -> void:
	print("signature: Kangaroo's Pouch Punch: a bound in, three jabs stepping in, then a double kick that launches")
	var s := Rules.signature("kangaroo")
	var blows: Array = s["blows"]
	var hop := float(s["hop"])
	var sim := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(0, 0, -hop - 1.4))
	var k: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	var fx: Array = []
	var hits: Array = []
	var shoves_before_kick := 0
	var after_jabs := Vector3.ZERO
	var kicked := Vector3.ZERO
	var landed_at := Vector3.ZERO
	var first_jab_at := Vector3.ZERO
	var peak := 0.0
	for i in 70:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		peak = maxf(peak, k.pos.y)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "sig_fx":
				fx.append(String(ev["k"]))
				if String(ev["k"]) == "bound_land":
					landed_at = k.pos
				if fx.size() == 3:
					first_jab_at = k.pos
				if fx.size() == 5:
					after_jabs = t.vel
				if fx.size() == 6:
					kicked = t.vel
			if String(ev["t"]) == "hit" and int(ev["by"]) == 1:
				hits.append(ev)
			if String(ev["t"]) == "shove" and fx.size() < 6:
				shoves_before_kick += 1
		if k.state != Fighter.State.SIGNATURE:
			break
	check(fx == ["bound", "bound_land", "punch", "punch", "punch", "kick"],
		"bound, landing, punch, punch, punch, kick (%s)" % str(fx))
	check(peak > 0.4, "it bounds through the air (peak %.2f m)" % peak)
	check(absf(-landed_at.z - hop) < 0.05 and absf(landed_at.x) < 0.01, "the bound covers %.2f m along the aim (%.2f)" % [-landed_at.z, hop])
	check(-first_jab_at.z > hop - 0.05 and -first_jab_at.z < hop + 0.6, "and ends in the first jab (%.2f m)" % -first_jab_at.z)
	check(hits.size() == 4, "all four blows land on the tiger (%d)" % hits.size())
	check(flat(after_jabs).length() < 2.5, "the jabs barely move it (%.1f m/s)" % flat(after_jabs).length())
	check(hits.size() == 4 and is_equal_approx(float(hits[3]["c"]), float(blows[3]["charge"])), "the kick is the big one")
	check(kicked.z < -8.0 and kicked.y > 1.5, "and launches it (vel %s)" % str(kicked))
	check(t.balance < Rules.BALANCE_MAX - 25.0, "the flurry drains a lot of balance (%.0f)" % t.balance)
	var want := hop + float(s["step"]) * (float(s["plant"]) - kangaroo_land())
	var alone := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(0, 0, 8))
	use_sig(alone)
	sig_fx_until_done(alone, 70)
	var stepped := -(alone.fighters[1] as Fighter).pos.z
	check(absf(stepped - want) < 0.15, "unopposed it travels %.2f m (%.2f)" % [stepped, want])
	check(shoves_before_kick == 0, "only the kick sends a Shockwave")
	done()


func test_sig_kangaroo_bound_is_fixed_and_armored() -> void:
	print("signature: Pouch Punch's bound goes where it was aimed; a swing mid-bound drains Balance but the bound carries on")
	var hop := float(Rules.signature("kangaroo")["hop"])
	# Steering the aim mid-bound does not turn it.
	var sim := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(0, 0, 8))
	var k: Fighter = sim.fighters[1]
	use_sig(sim)
	while k.state_time < kangaroo_land() - 0.0001 and k.state == Fighter.State.SIGNATURE:
		sim.step({1: frame(Vector2(1, 0), Vector2(1, 0))})
	check(absf(k.pos.x) < 0.01 and absf(-k.pos.z - hop) < 0.05, "steering mid-bound changes nothing (%s)" % str(k.pos))
	# A tiger swings at it as it flies over.
	sim = duel("kangaroo", "tiger", Vector3.ZERO, Vector3(1.2, 0, -2.6))  # beside its path, not under it
	k = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	while k.pos.z > -1.4 and k.state == Fighter.State.SIGNATURE:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(k.pos.y > 0.1 and k.is_armored(), "mid-bound, in the air and armored (y %.2f)" % k.pos.y)
	t.facing = (Vector2(k.pos.x, k.pos.z) - Vector2(t.pos.x, t.pos.z)).normalized()
	t.state = Fighter.State.CHARGING
	t.charge = 0.65
	t.state_time = 1.0
	t.prev_swing = true
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1)), 2: frame(Vector2.ZERO, t.facing, false)})
	var hits := hits_by(sim, 2)
	check(hits.size() == 1 and bool((hits[0] as Dictionary).get("armor", false)), "the swing lands, reported as armored")
	check(k.state == Fighter.State.SIGNATURE and k.balance < Rules.BALANCE_MAX, "it loses Balance but bounds on")
	while k.state_time < kangaroo_land() - 0.0001 and k.state == Fighter.State.SIGNATURE:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(absf(-k.pos.z - hop) < 0.05 and absf(k.pos.x) < 0.01, "and lands where it was going (%s)" % str(k.pos))
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(k.state == Fighter.State.SIGNATURE and not k.is_armored(), "the flurry after it has no Armor")
	done()


func test_sig_kangaroo_dodge_clears_the_landing() -> void:
	print("signature: a Dodge out of the landing spot leaves Pouch Punch hitting air")
	var hop := float(Rules.signature("kangaroo")["hop"])
	var sim := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(0, 0, -hop - 1.2))
	var k: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	use_sig(sim)
	var hit := 0
	var dodged := false
	for i in 70:
		var dodge := not dodged and k.pos.y > 0.0  # it dodges as the kangaroo takes off
		dodged = dodged or dodge
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1)), 2: frame(Vector2(1, 0), Vector2.ZERO, false, dodge)})
		hit += hits_by(sim, 1).size()
		if k.state != Fighter.State.SIGNATURE:
			break
	check(dodged and hit == 0 and is_equal_approx(t.balance, Rules.BALANCE_MAX),
		"the tiger rolled clear and nothing touched it (%d hits, %.0f balance)" % [hit, t.balance])
	done()


func test_sig_kangaroo_parried_punch_ends_the_flurry() -> void:
	print("signature: a Parry on the first jab after the bound throws the kangaroo back and ends the flurry")
	var s := Rules.signature("kangaroo")
	var first := float((s["blows"] as Array)[0]["at"])
	var sim := duel("kangaroo", "panda", Vector3.ZERO, Vector3(0, 0, -float(s["hop"]) - 1.4))
	var k: Fighter = sim.fighters[1]
	var p: Fighter = sim.fighters[2]
	use_sig(sim)
	var kicks := 0
	var parried := false
	for i in 60:
		var parry := not parried and k.state == Fighter.State.SIGNATURE and k.state_time >= first - 0.1
		parried = parried or parry
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1)), 2: frame(Vector2.ZERO, Vector2(0, 1), false, false, parry)})
		for ev: Dictionary in sim.events:
			kicks += 1 if String(ev["t"]) == "sig_fx" and String(ev["k"]) == "kick" else 0
	check(k.state != Fighter.State.SIGNATURE and k.balance < Rules.BALANCE_MAX, "the kangaroo is thrown back")
	check(kicks == 0 and p.balance == Rules.BALANCE_MAX, "no kick follows; the panda is untouched")
	done()


func test_sig_kangaroo_strike_interrupts_the_flurry() -> void:
	print("signature: a strike during the flurry (after the bound) interrupts it")
	var k := sig_fighter("kangaroo", kangaroo_land() + 0.1)
	check(k.state == Fighter.State.SIGNATURE and not k.is_armored(), "in the flurry, open")
	check(k.apply_hit(Vector2(0, 1), 0.6, 1.0), "the hit lands")
	check(k.state == Fighter.State.KNOCKBACK, "and knocks it out of the flurry")
	done()


func test_sig_kangaroo_bound_off_the_edge_falls() -> void:
	print("signature: Pouch Punch bounded off the edge falls, like a Flash Cut")
	var sim := duel("kangaroo", "tiger", Vector3(Rules.ARENA_RADIUS - 1.5, 0, 0), Vector3(-6, 0, 0))
	var k: Fighter = sim.fighters[1]
	use_sig(sim, Vector2(1, 0))
	for i in 30:
		sim.step({1: frame(Vector2.ZERO, Vector2(1, 0))})
	check(k.state != Fighter.State.SIGNATURE and k.pos.y < 0.0 and k.pos.x > Rules.ARENA_RADIUS,
		"it landed past the rim and is falling (state %d, %s)" % [k.state, str(k.pos)])
	done()


## A floor with a hole across it: a band of open air from z_near to z_far
## (z_far < z_near < 0), like a Boss's or a Hazard's gap.
class GapHazard extends Hazard:
	var z_near := 0.0
	var z_far := 0.0
	func on_floor(at: Vector2, arena_radius: float, margin := 0.0) -> bool:
		if at.y < z_near and at.y > z_far:
			return false
		return super(at, arena_radius, margin)


func test_sig_kangaroo_bound_clears_gaps() -> void:
	print("signature: Pouch Punch's bound sails over a gap in the floor, but landing in one falls")
	var hop := float(Rules.signature("kangaroo")["hop"])
	var sim := duel("kangaroo", "tiger", Vector3.ZERO, Vector3(6, 0, 0))
	var gap := GapHazard.new()
	gap.z_near = -hop * 0.3
	gap.z_far = -hop * 0.7
	sim.hazard = gap
	var k: Fighter = sim.fighters[1]
	use_sig(sim)
	var crossed := false
	while k.state_time < kangaroo_land() - 0.0001 and k.state == Fighter.State.SIGNATURE:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		crossed = crossed or (k.pos.z < gap.z_near and k.pos.z > gap.z_far)
	check(crossed, "it passed over the gap")
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(k.state == Fighter.State.SIGNATURE and absf(k.pos.y) < 0.01 and absf(-k.pos.z - hop) < 0.1,
		"and landed beyond it, still punching (state %d, %s)" % [k.state, str(k.pos)])
	# The same bound with the gap where it lands.
	sim = duel("kangaroo", "tiger", Vector3.ZERO, Vector3(6, 0, 0))
	gap = GapHazard.new()
	gap.z_near = -hop + 0.6
	gap.z_far = -hop - 0.6
	sim.hazard = gap
	k = sim.fighters[1]
	use_sig(sim)
	for i in 30:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	check(k.state != Fighter.State.SIGNATURE and k.pos.y < 0.0, "landing in the gap, it falls (state %d, %s)" % [k.state, str(k.pos)])
	done()


func test_sig_kangaroo_pouch_punch_spares_teammates() -> void:
	print("teams: Pouch Punch's jabs, kick and Shockwave spare a teammate")
	var hop := float(Rules.signature("kangaroo")["hop"])
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "kangaroo", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0.6, 0, -hop - 1.4)
	(sim.fighters[3] as Fighter).pos = Vector3(-0.6, 0, -hop - 1.4)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	var touched := false
	var foe_hits := 0
	for i in 70:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		for ev: Dictionary in sim.events:
			touched = touched or int(ev.get("to", 0)) == 2
			foe_hits += 1 if String(ev["t"]) == "hit" and int(ev["to"]) == 3 else 0
	check(not touched and is_equal_approx((sim.fighters[2] as Fighter).balance, Rules.BALANCE_MAX), "the teammate is untouched")
	check(foe_hits >= 2 and (sim.fighters[3] as Fighter).balance < Rules.BALANCE_MAX, "the opponent is punched and kicked (%d hits)" % foe_hits)
	done()


func test_sig_kangaroo_pouch_punch_prediction_replay() -> void:
	print("signature: client replay matches the server through a Pouch Punch: crouch, bound, flurry, steering as it steps in")
	var inputs: Array[InputFrame] = []
	for i in 70:
		var f := frame(Vector2(0.5, 0.5), Vector2(sin(i * 0.4), -1.0))
		f.signature = i == 4
		inputs.append(f)
	var all_ok := true
	for snap_at: int in [7, 12, 15, 22, 27, 40]:
		var server := animal_fighter("kangaroo", Vector3.ZERO)
		var snapshot: Array = []
		for i in inputs.size():
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if i == snap_at:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.set_animal("kangaroo")
		client.apply_array(snapshot)
		for i in range(snap_at + 1, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		if not (client.pos.is_equal_approx(server.pos) and client.state == server.state):
			all_ok = false
			printerr("    from tick %d: client %s vs server %s" % [snap_at, str(client.pos), str(server.pos)])
	check(all_ok, "every replay equals the server")
	done()


# --- Their bots -------------------------------------------------------------------

## How often (of n thinks) fighter 1's bot presses its Signature, each think on a fresh, ready fighter.
func bot_sig_presses(sim: RoundSim, n: int, setup: Callable = Callable()) -> int:
	var brain := BotBrain.new(3)
	var me: Fighter = sim.fighters[1]
	var count := 0
	for i in n:
		me.sig_cooldown = 0.0
		if setup.is_valid():
			setup.call()
		if brain.think_in_sim(sim, 1).signature:
			count += 1
	return count


func test_sig_medium_bots_pick_their_moment() -> void:
	print("bots: Tig-Hu bounces from the middle, Lady Lotus dances at a charging swing, Roo-Roo punches up close")
	var near := bot_sig_presses(duel("tiger", "panda", Vector3.ZERO, Vector3(0, 0, -3.5)), 600)
	var edge := bot_sig_presses(duel("tiger", "panda", Vector3(7.5, 0, 0), Vector3(5, 0, 0)), 600)
	check(near > 0 and edge == 0, "the tiger bounces at an opponent (%d) but never from near the edge" % near)
	var sim := duel("tiger", "panda", Vector3(6.5, 0, 0), Vector3(8.5, 0, 1))
	var tiger: Fighter = sim.fighters[1]
	use_sig(sim, Vector2(1, 0))
	var brain := BotBrain.new(4)
	var f := brain.think_in_sim(sim, 1)
	check(f.aim.x < 0.0, "mid-chain near the edge it steers back in (aim %s)" % str(f.aim))
	var crane := duel("crane", "panda", Vector3.ZERO, Vector3(0, 0, -2))
	var foe: Fighter = crane.fighters[2]
	var calm := bot_sig_presses(crane, 400, func() -> void: foe.state = Fighter.State.NORMAL)
	var charging := bot_sig_presses(crane, 400, func() -> void: foe.state = Fighter.State.CHARGING)
	check(calm == 0 and charging > 0, "the crane dances only at a charging swing (%d vs %d)" % [charging, calm])
	var hop := float(Rules.signature("kangaroo")["hop"])
	var bound := bot_sig_presses(duel("kangaroo", "panda", Vector3.ZERO, Vector3(0, 0, -hop)), 600)
	var close := bot_sig_presses(duel("kangaroo", "panda", Vector3.ZERO, Vector3(0, 0, -1.0)), 600)
	var toward_edge := bot_sig_presses(duel("kangaroo", "panda", Vector3(Rules.ARENA_RADIUS - 1.0 - hop, 0, 0),
		Vector3(Rules.ARENA_RADIUS - 1.0, 0, 0)), 600)
	check(bound > 0 and close == 0, "the kangaroo bounds in from about %.0f m, not from right on top (%d vs %d)" % [hop, bound, close])
	check(toward_edge == 0, "and never bounds toward an edge it would fall off")
	check(tiger.state == Fighter.State.SIGNATURE, "(the tiger was mid-chain)")
	done()


# --- Recovery -----------------------------------------------------------------

## A medium fighter (Tig-Hu) 1.5 m from the edge, at half Balance, takes a
## fully charged medium swing outward. recover: it holds Dodge with the stick
## back in (Recovery as soon as the hitstun ends). Returns the round run on.
func recovery_duel(recover: bool, balance := 50.0) -> RoundSim:
	var sim := duel("tiger", "tiger", Vector3(Rules.ARENA_RADIUS - 1.5, 0, 0), Vector3(-6, 0, 0))
	var f: Fighter = sim.fighters[1]
	f.balance = balance
	f.apply_hit(Vector2(1, 0), 1.0, 1.0)
	for i in 90:
		sim.step({1: frame(Vector2(-1, 0), Vector2.ZERO, false, recover)})
	return sim


func test_recovery_saves_from_a_medium_hit_at_the_edge() -> void:
	print("Recovery: a dash in the air back from a medium hit at the edge")
	var lost := recovery_duel(false)
	var saved := recovery_duel(true)
	var f: Fighter = saved.fighters[1]
	check(lost.ringout_times.has(1), "without it the hit rings the fighter out")
	check(not saved.ringout_times.has(1) and f.is_in() and f.over_arena(Rules.ARENA_RADIUS),
		"with it the fighter flies back and lands (x %.1f)" % f.pos.x)
	check(f.state == Fighter.State.NORMAL and f.dodge_cooldown <= 0.0, "back on its feet, the Dodge cooled down again")
	var low := recovery_duel(true, 10.0)
	for i in 90:
		low.step({})  # Without a fresh climb input, the ledge grip eventually fails.
	check(low.ringout_times.has(1), "a fighter who does not climb eventually falls")
	# Lights flick back harder than heavies.
	check(float(Rules.RECOVERY_ARCHETYPE_MULT["light"]) > float(Rules.RECOVERY_ARCHETYPE_MULT["heavy"]),
		"lights recover harder than heavies")
	done()


func test_recovery_once_per_airborne_time() -> void:
	print("Recovery: once per time in the air, waits out the hitstun, uses the Dodge's cooldown")
	var f := animal_fighter("tiger", Vector3.ZERO)
	f.apply_hit(Vector2(1, 0), 1.0, 1.0)
	f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(f.recovery_time < 0.0 and f.vel.x > 0.0, "not in the hitstun's first moment")
	var ticks := 0
	while f.recovery_time < 0.0 and ticks < 20:
		f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
		ticks += 1
	check(f.recovery_time >= 0.0 and f.state_time >= Rules.RECOVERY_HITSTUN - 0.001,
		"held Dodge recovers once the hitstun is over (%.2f s)" % f.state_time)
	check(f.vel.x < 0.0 and f.vel.y > 0.0 and f.state == Fighter.State.KNOCKBACK,
		"it dashes toward the Arena centre with a bump up, still in Knockback")
	check(f.dodge_cooldown > 0.0, "it puts the Dodge on cooldown")
	var v := f.vel
	f.dodge_cooldown = 0.0
	f.step(frame(Vector2(1, 0)), Rules.DT, 1000.0)
	f.step(frame(Vector2(1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(not f.can_recover() and is_equal_approx(f.vel.x, v.x), "a second press in the same flight does nothing")
	var cooling := animal_fighter("tiger", Vector3.ZERO)
	cooling.dodge_cooldown = 0.6
	cooling.apply_hit(Vector2(1, 0), 1.0, 1.0)
	for i in 8:
		cooling.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(cooling.recovery_time < 0.0, "not with the Dodge still cooling down")
	done()


func test_recovery_refreshed_on_landing() -> void:
	print("Recovery: ready again once the fighter lands")
	var f := animal_fighter("tiger", Vector3.ZERO)
	f.apply_hit(Vector2(1, 0), 0.5, 1.0)
	for i in 8:
		f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(f.recovery_time >= 0.0, "used in the air")
	for i in 120:
		f.step(frame(), Rules.DT, 1000.0)
	check(f.state == Fighter.State.NORMAL and f.recovery_time < 0.0, "landed: ready again")
	f.apply_hit(Vector2(1, 0), 0.5, 1.0)
	for i in 8:
		f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(f.recovery_time >= 0.0, "and usable in the next Knockback")
	done()


func test_recovery_disabled_after_a_smash() -> void:
	print("Recovery: a Smash takes it away")
	var sim := duel("tiger", "tiger", Vector3(Rules.ARENA_RADIUS - 3.0, 0, 0), Vector3(-6, 0, 0))
	var f: Fighter = sim.fighters[1]
	f.balance = 0.0
	f.apply_hit(Vector2(1, 0), 0.0, 1.0)
	check(f.smashed and not f.can_recover(), "a Smashed fighter has no Recovery")
	var rec := false
	for i in 90:
		sim.step({1: frame(Vector2(-1, 0), Vector2.ZERO, false, true)})
		rec = rec or (f.recovery_time >= 0.0 and f.recovery_time < Rules.RECOVERY_SPENT)
	check(not rec and sim.ringout_times.has(1), "holding Dodge does nothing: Ring-out")
	var g := animal_fighter("tiger", Vector3.ZERO)
	g.apply_array(f.to_array())
	check(g.recovery_time == Rules.RECOVERY_SPENT, "the snapshot carries it (a predicting client agrees)")
	done()


func test_recovery_not_below_min_height() -> void:
	print("Recovery: in reach just past the rim, not once sunk below RECOVERY_MIN_Y")
	var sim := recovery_duel(false)
	var f: Fighter = sim.fighters[1]
	check(f.state == Fighter.State.FALLING or f.state == Fighter.State.OUT, "(knocked off)")
	# Watch the fall from the hit: it stays in its Knockback until below the minimum.
	var sim2 := duel("tiger", "tiger", Vector3(Rules.ARENA_RADIUS - 1.5, 0, 0), Vector3(-6, 0, 0))
	var g: Fighter = sim2.fighters[1]
	g.balance = 50.0
	g.apply_hit(Vector2(1, 0), 1.0, 1.0)
	var lowest_in := 0.0
	var fell_at := 99.0
	for i in 60:
		sim2.step({1: frame()})
		if g.state == Fighter.State.KNOCKBACK:
			lowest_in = minf(lowest_in, g.pos.y)
		elif g.state == Fighter.State.FALLING and fell_at > 0.0 and g.just_fell:
			fell_at = g.pos.y
	check(lowest_in < 0.0 and lowest_in >= Rules.RECOVERY_MIN_Y, "past the rim, still in its Knockback down to %.2f m" % lowest_in)
	check(fell_at < Rules.RECOVERY_MIN_Y, "a Ring-out once below %.1f m (%.2f)" % [Rules.RECOVERY_MIN_Y, fell_at])
	var deep := animal_fighter("tiger", Vector3(Rules.ARENA_RADIUS + 1.0, 0, 0))
	deep.apply_hit(Vector2(1, 0), 0.5, 1.0)
	deep.pos.y = Rules.RECOVERY_MIN_Y - 0.1
	deep.state_time = 0.5
	check(not deep.can_recover(), "too deep to recover")
	deep.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, Rules.ARENA_RADIUS)
	check(deep.state == Fighter.State.FALLING and deep.recovery_time < 0.0, "pressing then does nothing: it falls")
	done()


func test_recovery_prediction_replay() -> void:
	print("Recovery: a client replaying its inputs from a snapshot agrees with the server")
	for cut in [3, 8, 14]:
		var server := animal_fighter("mouse", Vector3(Rules.ARENA_RADIUS - 1.0, 0, 0))
		server.balance = 60.0
		server.apply_hit(Vector2(1, 0), 1.0, 1.0)
		var inputs: Array[InputFrame] = []
		for i in 60:
			inputs.append(frame(Vector2(-1, 0.3), Vector2.ZERO, false, i >= 5 and i < 9))
		var snap: Array = []
		for i in inputs.size():
			if i == cut:
				snap = server.to_array()
			server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		var client := animal_fighter("mouse", Vector3.ZERO)
		client.apply_array(snap)
		for i in range(cut, inputs.size()):
			client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
		check(client.pos.is_equal_approx(server.pos) and client.state == server.state
			and is_equal_approx(client.recovery_time, server.recovery_time),
			"replay from tick %d matches (x %.2f, state %d)" % [cut, server.pos.x, server.state])
	var old := animal_fighter("mouse", Vector3.ZERO)
	old.recovery_time = 0.2
	old.apply_array(old.to_array().slice(0, 20))
	check(old.recovery_time < 0.0, "a 20-entry array (before Recovery) leaves it ready")
	done()


func test_recovery_can_be_hit_during_it() -> void:
	print("Recovery: not untouchable; a hit mid-Recovery knocks it on, without a second one")
	var f := animal_fighter("tiger", Vector3(Rules.ARENA_RADIUS - 1.0, 0, 0))
	f.apply_hit(Vector2(1, 0), 0.5, 1.0)
	for i in 6:
		f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, Rules.ARENA_RADIUS)
	check(f.is_recovering() and not f.is_untouchable(), "recovering, and touchable")
	f.dodge_cooldown = 0.0
	check(f.apply_hit(Vector2(1, 0), 1.0, 1.0), "an edge-guarding swing lands")
	check(f.state == Fighter.State.KNOCKBACK and f.vel.x > 0.0, "knocked back out")
	for i in 8:
		f.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, Rules.ARENA_RADIUS)
	check(f.vel.x > 0.0 and not f.can_recover(), "and no second Recovery in the same flight")
	done()


func test_recovery_and_the_duck_glide() -> void:
	print("Recovery: the Umbrella Glide does not use it up, and works after it")
	var d := animal_fighter("duck", Vector3.ZERO)
	d.apply_hit(Vector2(1, 0), 1.0, 1.0)
	for i in 6:
		d.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true), Rules.DT, 1000.0)
	check(d.recovery_time >= 0.0, "the duck recovers")
	d.step(frame(Vector2(-1, 0), Vector2.ZERO, false, true, false, true), Rules.DT, 1000.0)
	check(d.is_gliding(), "then opens her umbrella")
	var e := animal_fighter("duck", Vector3.ZERO)
	e.apply_hit(Vector2(1, 0), 1.0, 1.0)
	e.step(frame(Vector2(-1, 0), Vector2.ZERO, false, false, false, true), Rules.DT, 1000.0)
	check(e.is_gliding() and e.recovery_time < 0.0, "a Glide alone leaves her Recovery ready")
	done()


func test_duck_glide_is_untouchable() -> void:
	print("Umbrella Glide: nothing can hit Auntie Yaya while her umbrella is open")
	var d := animal_fighter("duck", Vector3.ZERO)
	d.step(frame(Vector2.ZERO, Vector2.ZERO, false, false, false, true), Rules.DT, 1000.0)
	for i in 10:
		d.step(frame(), Rules.DT, 1000.0)
	check(d.is_gliding() and d.is_untouchable(), "gliding and untouchable")
	check(not d.apply_hit(Vector2(1, 0), 1.0, 1.0), "a full swing glances off")
	check(not d.launch(Vector3(5, 5, 0)), "a hazard cannot launch her")
	done()


func test_duck_glides_back_from_off_the_stage() -> void:
	print("Umbrella Glide: knocked off past the rim, she floats back; Smashed, she is gone")
	var r := Rules.ARENA_RADIUS
	var d := animal_fighter("duck", Vector3(r - 0.3, 0, 0))
	d.balance = 50.0
	d.dodge_cooldown = 5.0  # no Recovery: only the umbrella can save her
	d.apply_hit(Vector2(1, 0), 1.0, 1.0)
	var lowest := 0.0
	var opened := false
	for i in 240:
		var sig := not opened and d.pos.x > r + 0.3 and d.vel.y < 0.0 and d.state_time >= Rules.RECOVERY_HITSTUN
		if sig:
			opened = true
		var steer := Vector2(-1, 0) if d.pos.x > r - 1.5 else Vector2.ZERO  # home: stop steering
		d.step(frame(steer, Vector2.ZERO, false, false, false, sig), Rules.DT, r)
		lowest = minf(lowest, d.pos.y)
		if d.state == Fighter.State.FALLING:
			break
	check(opened, "opened her umbrella off the stage (lowest %.2f)" % lowest)
	check(d.state != Fighter.State.FALLING and d.state != Fighter.State.OUT and d.over_arena(r),
		"floated back onto the Arena (x %.2f, state %d)" % [d.pos.x, d.state])
	# Already sunk 1.2 m below the rim, past a Recovery's reach: still not gone.
	var b := animal_fighter("duck", Vector3(r - 0.3, 0, 0))
	b.dodge_cooldown = 5.0
	b.apply_hit(Vector2(1, 0), 0.5, 1.0)
	b.pos = Vector3(r + 0.8, -1.2, 0)
	b.vel = Vector3(3, -2, 0)
	b.step(frame(Vector2(-1, 0)), Rules.DT, r)
	check(b.state == Fighter.State.KNOCKBACK and b.can_glide_back(), "held in Knockback below the rim while the umbrella is ready")
	b.step(frame(Vector2(-1, 0), Vector2.ZERO, false, false, false, true), Rules.DT, r)
	for i in 180:
		b.step(frame(Vector2(-1, 0) if b.pos.x > r - 1.5 else Vector2.ZERO), Rules.DT, r)
		if b.state == Fighter.State.FALLING or b.state == Fighter.State.NORMAL:
			break
	check(b.state != Fighter.State.FALLING and b.over_arena(r) and b.pos.y >= 0.0,
		"and floats back up onto it (x %.2f, y %.2f, state %d)" % [b.pos.x, b.pos.y, b.state])
	var s := animal_fighter("duck", Vector3(r - 0.3, 0, 0))
	s.balance = 0.0
	s.dodge_cooldown = 5.0
	s.apply_hit(Vector2(1, 0), 1.0, 1.0)
	for i in 240:
		s.step(frame(Vector2(-1, 0)), Rules.DT, r)
		if s.state == Fighter.State.FALLING:
			break
	check(s.state == Fighter.State.FALLING and not s.can_glide_back(), "a Smash still rings her out")
	done()


func test_bots_use_recovery() -> void:
	print("Recovery: a bot uses it when knocked toward the edge, not when the hit is safe")
	var brain := BotBrain.new(7)
	var sim := duel("tiger", "panda", Vector3(Rules.ARENA_RADIUS - 1.0, 0, 0), Vector3(-6, 0, 0))
	var f: Fighter = sim.fighters[1]
	f.apply_hit(Vector2(1, 0), 1.0, 1.0)
	f.state_time = Rules.RECOVERY_HITSTUN
	var presses := 0
	for i in 20:
		var fr := brain.think_in_sim(sim, 1)
		if fr.dodge and fr.move.x < 0.0:
			presses += 1
	var safe := duel("tiger", "panda", Vector3(-3, 0, 0), Vector3(-6, 0, 0))
	var g: Fighter = safe.fighters[1]
	g.apply_hit(Vector2(1, 0), 0.0, 1.0)
	g.state_time = Rules.RECOVERY_HITSTUN
	var idle := 0
	for i in 20:
		if brain.think_in_sim(safe, 1).dodge:
			idle += 1
	check(presses > 0 and idle == 0, "recovers toward the middle when headed off (%d), not from a safe hit (%d)" % [presses, idle])
	# And a bot saves itself from a medium hit at the edge.
	var run_sim := duel("tiger", "panda", Vector3(Rules.ARENA_RADIUS - 1.5, 0, 0), Vector3(-6, 0, 0))
	var h: Fighter = run_sim.fighters[1]
	h.balance = 60.0
	h.apply_hit(Vector2(1, 0), 1.0, 1.0)
	for i in 60:
		run_sim.step({1: brain.think_in_sim(run_sim, 1), 2: InputFrame.new()})
	check(not run_sim.ringout_times.has(1), "the bot flew back (x %.1f)" % h.pos.x)
	done()


# --- Combo (glossary: Combo) --------------------------------------------------

## Fighter 1 taps Swing `taps` times, one press (2 ticks down) every `gap`
## ticks, aiming `aim`, then the round runs `after` ticks more. other: the
## input fighter 2 gets each tick (Callable(k) -> InputFrame), or none.
## Returns every event, each with "k", the tick it happened on.
func combo_taps(sim: RoundSim, taps: int, aim: Vector2, gap := 8, after := 30, other := Callable()) -> Array:
	var evs: Array = []
	for k in taps * gap + after:
		var press := k < taps * gap and k % gap < 2
		var inputs := {1: frame(Vector2.ZERO, aim, press)}
		if other.is_valid():
			inputs[2] = other.call(k)
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			var e := ev.duplicate()
			e["k"] = k
			evs.append(e)
	return evs


## The events of one kind (with "n" picked out for combo events, in order).
func combo_ns(evs: Array, kind := "combo") -> Array:
	var out: Array = []
	for e: Dictionary in evs:
		if String(e["t"]) == kind and e.has("combo" if kind == "hit" else "n"):
			out.append(int(e["combo" if kind == "hit" else "n"]))
	return out


func test_combo_taps_chain_three_hits() -> void:
	print("combo: three taps of Swing chain the animal's three hits, the last one the finisher")
	var sim := duel("panda", "tiger", Vector3.ZERO, Vector3(0, 0, -1.3))
	var t: Fighter = sim.fighters[2]
	var evs := combo_taps(sim, 3, Vector2(0, -1))
	check(combo_ns(evs) == [1, 2, 3], "the hits come in order: %s" % str(combo_ns(evs)))
	check(combo_ns(evs, "hit") == [1, 2, 3], "each one lands on the tiger: %s" % str(combo_ns(evs, "hit")))
	check(not event_kinds_in(evs).has("swing"), "no tap Swing is thrown")
	var hits: Array = Rules.combo("panda")["hits"]
	var drained := 0.0
	for h: Dictionary in hits:
		drained += float(h["drain"])
	check(absf(Rules.BALANCE_MAX - t.balance - drained) < 0.5, "the three hits drain %.1f Balance (%.1f)" % [drained, Rules.BALANCE_MAX - t.balance])
	check(t.pos.z < -2.0, "the Belly Bounce sends the tiger off (z %.2f)" % t.pos.z)
	var p: Fighter = sim.fighters[1]
	check(p.state == Fighter.State.NORMAL and p.combo_hit == 0, "and the Combo is over")
	done()


func test_combo_whiffs_still_chain() -> void:
	print("combo: hits 1 and 2 may whiff and still chain into the finisher")
	var all_ok := true
	for n: String in Rules.ANIMALS:
		var sim := duel(n, "tiger", Vector3.ZERO, Vector3(6, 0, 0))
		var evs := combo_taps(sim, 3, Vector2(0, -1))
		if combo_ns(evs) != [1, 2, 3] or not combo_ns(evs, "hit").is_empty():
			all_ok = false
			printerr("    %s: %s" % [n, str(combo_ns(evs))])
	check(all_ok, "every animal throws all three hits at the air")
	# The finisher only ever follows hit 2: a lone tap is hit 1 again.
	var sim := duel("tiger", "panda", Vector3.ZERO, Vector3(6, 0, 0))
	var evs := combo_taps(sim, 1, Vector2(0, -1), 8, 40)
	evs.append_array(combo_taps(sim, 1, Vector2(0, -1), 8, 30))
	check(combo_ns(evs) == [1, 1], "two lone taps far apart are two first hits: %s" % str(combo_ns(evs)))
	done()


func event_kinds_in(evs: Array) -> Array:
	return evs.map(func(e: Dictionary) -> String: return String(e["t"]))


func test_combo_window_lapse_ends_it() -> void:
	print("combo: letting the window lapse ends the Combo")
	var sim := duel("rabbit", "panda", Vector3.ZERO, Vector3(6, 0, 0))
	var r: Fighter = sim.fighters[1]
	combo_taps(sim, 1, Vector2(0, -1), 3, 0)
	var in_window := false
	for i in 30:
		sim.step({1: frame()})
		if r.state == Fighter.State.NORMAL and r.combo_window > 0.0:
			in_window = true
	check(in_window, "after the hit, a window opens")
	check(r.combo_hit == 0 and r.combo_window == 0.0, "then it lapses and the Combo is over")
	var evs := combo_taps(sim, 1, Vector2(0, -1), 3, 10)
	check(combo_ns(evs) == [1], "the next tap starts a new Combo: %s" % str(combo_ns(evs)))
	# Dodging in the window ends it too.
	sim.step({1: frame(Vector2(1, 0), Vector2.ZERO, false, true)})
	check(r.state == Fighter.State.DODGE and r.combo_hit == 0, "a Dodge in the window ends it")
	done()


func test_combo_charging_still_swings() -> void:
	print("combo: holding Swing still charges a normal Swing")
	var sim := duel("panda", "tiger", Vector3.ZERO, Vector3(0, 0, -1.5))
	var evs := []
	for i in 12:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), true)})
		evs.append_array(sim.events)
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), false)})
	evs.append_array(sim.events)
	check(event_kinds_in(evs).has("swing") and combo_ns(evs).is_empty(), "a held Swing is a Swing, not a Combo")
	check((sim.fighters[1] as Fighter).state == Fighter.State.SWING, "the swinger is in its Swing")
	# Holding Swing on through a Combo hit ends the Combo in a charge.
	var c := duel("panda", "tiger", Vector3.ZERO, Vector3(6, 0, 0))
	var p: Fighter = c.fighters[1]
	combo_taps(c, 1, Vector2(0, -1), 3, 0)
	var held_into_charge := false
	for i in 30:
		c.step({1: frame(Vector2.ZERO, Vector2(0, -1), i >= 2)})
		if p.state == Fighter.State.CHARGING:
			held_into_charge = true
			break
	check(held_into_charge and p.combo_hit == 0, "pressing and holding through the hit charges instead, ending the Combo")
	done()


func test_combo_parry_ends_it() -> void:
	print("combo: a Parry turns a hit back and ends the Combo")
	var sim := duel("panda", "tiger", Vector3.ZERO, Vector3(0, 0, -1.3))
	var p: Fighter = sim.fighters[1]
	var parry := func(_k: int) -> InputFrame:
		return frame(Vector2.ZERO, Vector2.ZERO, false, false, p.state == Fighter.State.COMBO and p.combo_hit == 2)
	var evs := combo_taps(sim, 3, Vector2(0, -1), 8, 30, parry)
	check(event_kinds_in(evs).has("parry"), "the tiger parries hit 2")
	check(combo_ns(evs, "hit") == [1], "only hit 1 landed: %s" % str(combo_ns(evs, "hit")))
	check(not combo_ns(evs).has(3), "and no finisher follows: %s" % str(combo_ns(evs)))
	check(p.combo_hit == 0, "the panda's Combo is over")
	done()


func test_combo_finisher_knocks_back_more() -> void:
	print("combo: every animal's finisher knocks back far harder than hits 1 and 2")
	var all_ok := true
	for n: String in Rules.ANIMALS:
		var sim := duel(n, "tiger", Vector3.ZERO, Vector3(0, 0, -1.0))
		var t: Fighter = sim.fighters[2]
		var speeds := {}
		for k in 24 + 30:
			sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), k < 24 and k % 8 < 2)})
			for ev: Dictionary in sim.events:
				if String(ev["t"]) == "hit" and ev.has("combo"):
					speeds[int(ev["combo"])] = Vector2(t.vel.x, t.vel.z).length()
		var ok := speeds.size() == 3 and float(speeds[3]) > 2.5 * maxf(float(speeds[1]), float(speeds[2]))
		if not ok:
			all_ok = false
		print("    %s: %s" % [n, str(speeds)])
	check(all_ok, "each finisher launches 2.5x harder than the light hits")
	done()


func test_combo_numbers_stay_under_a_full_charge() -> void:
	print("combo: lights quick, heavies slow; no Combo drains past its cap or launches like a half charge")
	var all_ok := true
	var half := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, 0.5)
	var tap := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, Rules.SWING_MIN_CHARGE)
	var length := {}
	for n: String in Rules.ANIMALS:
		var hits: Array = Rules.combo(n).get("hits", [])
		if hits.size() != 3 or String(Rules.combo(n).get("name", "")) == "":
			all_ok = false
			printerr("    %s has no named three-hit Combo" % n)
			continue
		var drain := 0.0
		var time := 0.0
		for h: Dictionary in hits:
			drain += float(h["drain"])
			time += float(h["startup"]) + float(h["active"]) + float(h["recovery"])
		var fin: Dictionary = hits[2]
		if drain >= Rules.COMBO_DRAIN_CAP or float(fin["knock"]) >= half or float(fin["knock"]) <= tap \
				or float(hits[0]["knock"]) > 0.5 * tap:
			all_ok = false
			printerr("    %s: drain %.1f, finisher %.1f, light %.1f" % [n, drain, float(fin["knock"]), float(hits[0]["knock"])])
		var arch := Rules.archetype_of(n)
		length[arch] = maxf(float(length.get(arch, 0.0)), time)
		if arch == "light":
			length["light_max"] = maxf(float(length.get("light_max", 0.0)), time)
		elif arch == "heavy":
			length["heavy_min"] = minf(float(length.get("heavy_min", 99.0)), time)
	check(all_ok, "three hits drain less than the cap (%.0f); finishers knock between a tap (%.1f) and a half charge (%.1f)"
		% [Rules.COMBO_DRAIN_CAP, tap, half])
	check(float(length["light_max"]) < float(length["heavy_min"]),
		"every Light Combo is quicker than every Heavy one (%.2f s < %.2f s)" % [length["light_max"], length["heavy_min"]])
	done()


func test_combo_mouse_finisher_passes_through() -> void:
	print("combo: Xiao Shu's Nibble Dash scurries through the target and knocks it back behind him")
	var sim := duel("mouse", "tiger", Vector3.ZERO, Vector3(0, 0, -1.0))
	var m: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	var vz := 0.0
	var ghost := false
	for k in 24 + 30:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), k < 24 and k % 8 < 2)})
		ghost = ghost or m.is_ghost()
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "hit" and int(ev.get("combo", 0)) == 3:
				vz = t.vel.z
	check(ghost, "he slips through (no sumo shove) while he dashes")
	check(m.pos.z < t.pos.z - 0.5, "he ends up past the tiger (mouse z %.2f, tiger z %.2f)" % [m.pos.z, t.pos.z])
	check(vz > 2.0, "the tiger is knocked back behind him, the way he came (vz %.1f)" % vz)
	done()


func test_combo_elephant_sweep_hits_a_half_circle() -> void:
	print("combo: Lao Heffalump's trunk sweep hits a half circle, the slaps only ahead")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "elephant"}, {"id": 2, "animal": "tiger"}, {"id": 3, "animal": "tiger"}])
	var side := Vector2(sin(deg_to_rad(80.0)), -cos(deg_to_rad(80.0))) * 1.8
	var back := Vector2(sin(deg_to_rad(135.0)), -cos(deg_to_rad(135.0))) * 1.8
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(side.x, 0, side.y)
	(sim.fighters[3] as Fighter).pos = Vector3(back.x, 0, back.y)
	sim.phase = RoundSim.Phase.FIGHT
	var evs := combo_taps(sim, 3, Vector2(0, -1), 10)
	var on_side: Array = []
	var on_back: Array = []
	for e: Dictionary in evs:
		if String(e["t"]) == "hit":
			(on_side if int(e["to"]) == 2 else on_back).append(int(e.get("combo", 0)))
	check(on_side == [3], "the fighter off to the side (80 deg) is caught only by the sweep: %s" % str(on_side))
	check(on_back.is_empty(), "the one behind (135 deg) is not")
	done()


func test_combo_spares_teammates() -> void:
	print("combo: a teammate's Combo passes through (and a teammate's parry does not turn it back)")
	var sim := team_fight(Vector3.ZERO, Vector3(0, 0, -1.3), 0, 0)
	var mate: Fighter = sim.fighters[2]
	var evs := combo_taps(sim, 3, Vector2(0, -1), 8, 30, func(k: int) -> InputFrame:
		return frame(Vector2.ZERO, Vector2.ZERO, false, false, k == 12))
	check(combo_ns(evs) == [1, 2, 3], "all three hits are thrown")
	check(not event_kinds_in(evs).has("hit") and not event_kinds_in(evs).has("parry"), "none hits or is parried")
	check(is_equal_approx(mate.balance, Rules.BALANCE_MAX) and mate.state != Fighter.State.KNOCKBACK, "the teammate is untouched")
	done()


func test_combo_prediction_replay() -> void:
	print("combo: the client's replay from a snapshot taken mid-Combo matches the server, for every animal")
	var all_ok := true
	for n: String in Rules.ANIMALS:
		for start in [20, 25, 29, 33]:
			var inputs: Array[InputFrame] = []
			for k in 90:
				var aim := Vector2(sin(k * 0.3), -cos(k * 0.2)).normalized()
				inputs.append(frame(Vector2(0.6, 0.2) if k > 60 else Vector2.ZERO, aim, (k % 7) < 2 and k > 15))
			var server := animal_fighter(n, Vector3.ZERO)
			var snapshot: Array = []
			for i in inputs.size():
				server.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
				if i == start:
					snapshot = server.to_array()
			var client := Fighter.new()
			client.set_animal(n)
			client.apply_array(snapshot)
			for i in range(start + 1, inputs.size()):
				client.step(inputs[i], Rules.DT, Rules.ARENA_RADIUS)
			if not (client.pos.is_equal_approx(server.pos) and client.state == server.state
					and client.combo_hit == server.combo_hit and is_equal_approx(client.combo_window, server.combo_window)):
				all_ok = false
				printerr("    %s from tick %d diverged" % [n, start])
	check(all_ok, "replays match for all %d animals" % Rules.ANIMALS.size())
	done()


func test_combo_snapshot_round_trip() -> void:
	print("combo: the Combo's state survives the snapshot; older arrays load with none")
	var f := animal_fighter("frog", Vector3(1, 0, 2))
	f.state = Fighter.State.COMBO
	f.combo_hit = 2
	f.combo_queued = true
	var g := Fighter.new()
	g.set_animal("frog")
	g.apply_array(f.to_array())
	check(g.combo_hit == 2 and g.combo_queued and g.state == Fighter.State.COMBO, "hit 2 under way, next one queued")
	f.state = Fighter.State.NORMAL
	f.combo_queued = false
	f.combo_window = 0.21
	g.apply_array(f.to_array())
	check(g.combo_hit == 2 and is_equal_approx(g.combo_window, 0.21) and not g.combo_queued, "the window's time left")
	var old := f.to_array().slice(0, 21)
	var h := Fighter.new()
	h.set_animal("frog")
	h.combo_hit = 3
	h.combo_window = 1.0
	h.apply_array(old)
	check(h.combo_hit == 0 and h.combo_window == 0.0, "a 21-entry array (before Combos) means no Combo")
	done()


func test_combo_bots_use_it() -> void:
	print("combo: bots throw whole Combos at close range now and then")
	var finishers := {}
	for n: String in ["panda", "monkey", "frog"]:
		var me := animal_fighter(n, Vector3(0, 0, 1.3))
		var brain := BotBrain.new(5)
		brain.cut_keen = 0.0
		finishers[n] = 0
		for k in 900:
			# A dummy opponent standing still in the middle.
			var at := Vector3.ZERO
			var f := InputFrame.new()
			brain.think(me, [{"pos": at, "state": Fighter.State.NORMAL}], Rules.ARENA_RADIUS, f)
			me.step(f, Rules.DT, Rules.ARENA_RADIUS)
			if me.combo_strike == 3:
				finishers[n] = int(finishers[n]) + 1
			if not me.is_in():
				break
	check(finishers.values().min() >= 2, "each bot threw whole Combos in 30 s at close range: %s" % str(finishers))
	done()


func test_room_rematch_vote() -> void:
	print("room: a rematch starts once every person has voted; bots always agree")
	var room := Room.new("TEST")
	room.arena_choice = "dojo"
	room.twists = false
	room.add_player(5, "Ana", "panda")
	room.add_player(6, "Bo", "tiger")
	room.add_bot()
	check(room.start_match() == "", "the first match starts")
	room._end_match()
	check(not room.in_match and room.matches_played == 1, "the match is over and counted")
	check(not room.vote_rematch(5, true) and not room.in_match, "one vote of two people does not start it")
	check(room.rematch.has(5), "the vote is kept")
	room.vote_rematch(5, false)
	check(not room.rematch.has(5), "a vote can be taken back")
	room.vote_rematch(5, true)
	check(not room.vote_rematch(-1000, true), "a bot cannot vote (it always agrees)")
	check(room.vote_rematch(6, true) and room.in_match, "the last person's vote starts the rematch")
	check(room.rematch.is_empty(), "votes clear when it starts")
	room._end_match()
	room.vote_rematch(5, true)
	room.remove_player(6)
	check(room.in_match, "the one everyone waited for leaving starts it for those left (with the bot)")
	room._end_match()
	room.remove_bot()
	check(not room.vote_rematch(5, true) and not room.in_match, "alone in the Room, no rematch")
	done()


func test_room_end_match_early_is_no_rematch() -> void:
	print("room: a match stopped from the match menu is flagged, so clients go to fighter select")
	var room := Room.new("TEST")
	room.arena_choice = "dojo"
	room.add_player(5, "Ana", "panda")
	room.add_bot()
	room.start_match()
	room.end_match_early()
	check(not room.in_match and room.ended_early, "stopped early, flagged")
	room.start_match()
	check(not room.ended_early, "the flag clears with the next match")
	done()


func test_settings_persist_and_clamp() -> void:
	print("settings: saved to a file and read back, clamped, unknown and mistyped values ignored")
	var path := "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	var a := GameSettings.new(path)
	check(is_equal_approx(float(a.get_value("audio/music")), 0.8), "defaults before any file")
	a.set_value("audio/music", 0.25, false)
	a.set_value("gameplay/shake", 3.0, false)
	a.set_value("video/quality", 2, false)
	a.set_value("gameplay/player_name", "  A very long player name indeed  ", false)
	a.set_value("gameplay/hitstop", "no", false)
	check(a.save_file() == OK, "saves")
	var b := GameSettings.new(path)
	b.load_file()
	check(is_equal_approx(float(b.get_value("audio/music")), 0.25), "music volume comes back")
	check(is_equal_approx(b.shake(), 1.0), "camera shake clamps to 100%")
	check(int(b.get_value("video/quality")) == 2 and b.msaa() == Viewport.MSAA_4X, "High quality turns MSAA on")
	check(b.player_name() == "A very long play", "the name is trimmed to 16 letters")
	check(b.hitstop_on(), "a value of the wrong type is ignored")
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("audio", "sfx", 7)
	cfg.set_value("video", "resolution", 99)
	cfg.save(path)
	var c := GameSettings.new(path)
	c.load_file()
	check(is_equal_approx(float(c.get_value("audio/sfx")), 1.0), "a hand-edited out-of-range volume clamps")
	check(int(c.get_value("video/resolution")) == GameSettings.RESOLUTIONS.size() - 1, "an unknown resolution clamps")
	GameSettings.ensure_buses()
	for bus: String in GameSettings.BUSES:
		check(AudioServer.get_bus_index(bus) >= 0, "bus %s exists" % bus)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done()


# --- Controls: bindings, gamepad, prompts ----------------------------------------

func test_bindings_defaults_and_labels() -> void:
	print("bindings: defaults for both devices, and how a binding reads")
	var kb := InputBindings.Device.KEYBOARD
	var pad := InputBindings.Device.GAMEPAD
	var b := InputBindings.new()
	check(b.get_binding(kb, "move_up", 0) == InputBindings.key(KEY_W) and b.get_binding(kb, "move_up", 1) == InputBindings.key(KEY_UP),
		"W and Up move up")
	check(Array(b.bindings_of(kb, "swing")) == [InputBindings.mouse(MOUSE_BUTTON_LEFT)], "left mouse swings, its second slot is empty")
	check(b.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_SPACE), "Space dodges")
	check(b.get_binding(kb, "parry", 0) == InputBindings.key(KEY_CTRL)
		and b.get_binding(kb, "sprint", 0) == InputBindings.key(KEY_SHIFT), "Ctrl parries and Shift sprints")
	check(b.get_binding(pad, "swing", 0) == InputBindings.pad_axis(JOY_AXIS_TRIGGER_RIGHT), "the right trigger swings")
	check(b.get_binding(pad, "pause", 0) == InputBindings.pad_button(JOY_BUTTON_START), "Start opens the match menu")
	for device: int in [kb, pad]:
		var seen := {}
		var clash := false
		for action in InputBindings.actions(device):
			check(InputBindings.TITLES.has(action), "%s has a title" % action)
			for binding in b.bindings_of(device, action):
				clash = clash or (seen.has(binding) and not InputBindings.may_share(String(seen[binding]), action))
				seen[binding] = action
				check(InputBindings.valid(device, binding), "default %s is a binding of its device" % binding)
		check(not clash, "no default binding does two things (Parry and Gongball's dribble button never both work)")
	# Gongball's dribble button shares right click (the left trigger) with Parry.
	check(b.bindings_of(kb, "dribble").has(InputBindings.mouse(MOUSE_BUTTON_RIGHT))
		and b.bindings_of(pad, "dribble").has(InputBindings.pad_axis(JOY_AXIS_TRIGGER_LEFT))
		and b.conflict(kb, "dribble", InputBindings.mouse(MOUSE_BUTTON_RIGHT)) == ""
		and b.conflict(kb, "dribble", InputBindings.key(KEY_SPACE)) == "dodge",
		"the dribble button shares right click and the left trigger with Parry, and nothing else")
	check(InputBindings.label(InputBindings.key(KEY_W)) == "W" and InputBindings.label(InputBindings.key(KEY_SPACE)) == "Space"
		and InputBindings.label(InputBindings.key(KEY_ESCAPE)) == "Esc", "keys read W, Space, Esc")
	check(InputBindings.label(InputBindings.mouse(MOUSE_BUTTON_RIGHT)) == "Right mouse", "a mouse button reads Right mouse")
	check(InputBindings.label(InputBindings.pad_button(JOY_BUTTON_A)) == "A"
		and InputBindings.label(InputBindings.pad_axis(JOY_AXIS_TRIGGER_RIGHT)) == "RT", "pad: A and RT")
	check(InputBindings.label(InputBindings.pad_button(JOY_BUTTON_A), "playstation") == "Cross"
		and InputBindings.label(InputBindings.pad_axis(JOY_AXIS_TRIGGER_LEFT), "playstation") == "L2"
		and InputBindings.label(InputBindings.pad_button(JOY_BUTTON_A), "nintendo") == "B", "other controllers name their own buttons")
	check(InputBindings.label("") == "—", "an empty slot reads as a dash")
	check(not InputBindings.valid(kb, InputBindings.pad_button(0)) and not InputBindings.valid(pad, InputBindings.key(KEY_W))
		and not InputBindings.valid(kb, "k:x") and not InputBindings.valid(kb, "nonsense")
		and not InputBindings.valid(kb, InputBindings.mouse(MOUSE_BUTTON_WHEEL_UP))
		and not InputBindings.valid(pad, InputBindings.pad_axis(JOY_AXIS_LEFT_X)),
		"a device refuses the other's bindings, the wheel, a stick axis and nonsense")
	# Events: what a pressed key, button or trigger would bind.
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F
	k.pressed = true
	check(InputBindings.from_event(kb, k) == InputBindings.key(KEY_F) and InputBindings.from_event(pad, k) == "",
		"a key press binds on the keyboard page only")
	k.echo = true
	check(InputBindings.from_event(kb, k) == "", "a key repeat binds nothing")
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_TRIGGER_LEFT
	jm.axis_value = 0.9
	check(InputBindings.from_event(pad, jm) == InputBindings.pad_axis(JOY_AXIS_TRIGGER_LEFT), "a pulled trigger binds")
	jm.axis = JOY_AXIS_LEFT_X
	check(InputBindings.from_event(pad, jm) == "", "a stick binds nothing")
	var ev := InputBindings.to_event(InputBindings.pad_button(JOY_BUTTON_Y)) as InputEventJoypadButton
	check(ev != null and ev.button_index == JOY_BUTTON_Y, "a binding makes its InputMap event")
	done()


func test_bindings_save_and_load() -> void:
	print("bindings: saved in the settings file with the rest and read back; a broken file falls back")
	var kb := InputBindings.Device.KEYBOARD
	var pad := InputBindings.Device.GAMEPAD
	var legacy := ConfigFile.new()
	legacy.set_value("keys", "parry", [InputBindings.key(KEY_SHIFT), InputBindings.mouse(MOUSE_BUTTON_RIGHT)])
	var upgraded := InputBindings.new()
	upgraded.load_from(legacy)
	check(upgraded.is_default(kb), "an earlier settings file with the old default Parry gets both new defaults")
	legacy.set_value("keys", "parry", [InputBindings.key(KEY_F), InputBindings.mouse(MOUSE_BUTTON_RIGHT)])
	upgraded.load_from(legacy)
	check(upgraded.get_binding(kb, "parry", 0) == InputBindings.key(KEY_F)
		and upgraded.get_binding(kb, "sprint", 0) == InputBindings.key(KEY_SHIFT), "a custom Parry survives the new default Sprint")
	check(upgraded.get_binding(kb, "dribble", 0) == InputBindings.mouse(MOUSE_BUTTON_RIGHT),
		"a file from before the dribble button gets it on right click, shared with Parry")
	var moved := ConfigFile.new()
	moved.set_value("keys", "modifier_defaults_swapped", true)
	moved.set_value("keys", "swing", [InputBindings.mouse(MOUSE_BUTTON_RIGHT), InputBindings.NONE])
	moved.set_value("keys", "parry", [InputBindings.key(KEY_CTRL), InputBindings.mouse(MOUSE_BUTTON_LEFT)])
	var swapped := InputBindings.new()
	swapped.load_from(moved)
	check(swapped.get_binding(kb, "dribble", 0) == InputBindings.mouse(MOUSE_BUTTON_LEFT),
		"right click went to Swing: the dribble button takes Parry's second binding instead")
	var path := "user://test_bindings_%d.cfg" % Time.get_ticks_usec()
	var a := GameSettings.new(path)
	check(a.bindings.assign(kb, "dodge", 0, InputBindings.key(KEY_F)) == "", "Dodge moves to F")
	check(a.bindings.assign(kb, "swing", 1, InputBindings.mouse(MOUSE_BUTTON_XBUTTON1)) == "", "Swing gains Mouse 4")
	check(a.bindings.assign(pad, "signature", 0, InputBindings.pad_button(JOY_BUTTON_DPAD_UP)) == "", "pad Signature moves to D-pad up")
	check(a.bindings.clear(kb, "signature", 1), "Signature's second key is emptied")
	a.set_value("controls/stick_deadzone", 0.35, false)
	a.set_value("controls/rumble", false, false)
	a.set_value("audio/music", 0.4, false)
	check(a.save_bindings() == OK, "saves")
	var b := GameSettings.new(path)
	b.load_file()
	check(b.bindings.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_F), "Dodge on F comes back")
	check(b.bindings.get_binding(kb, "swing", 1) == InputBindings.mouse(MOUSE_BUTTON_XBUTTON1), "Swing's Mouse 4 comes back")
	check(b.bindings.get_binding(pad, "signature", 0) == InputBindings.pad_button(JOY_BUTTON_DPAD_UP), "the pad's Signature comes back")
	check(b.bindings.get_binding(kb, "signature", 1) == "" and b.bindings.get_binding(kb, "signature", 0) == InputBindings.key(KEY_E),
		"an emptied slot stays empty, its neighbour untouched")
	check(b.bindings.get_binding(kb, "move_up", 0) == InputBindings.key(KEY_W), "untouched actions keep their defaults")
	check(is_equal_approx(b.stick_deadzone(), 0.35) and not b.rumble_on(), "the deadzone and the rumble switch come back")
	check(is_equal_approx(float(b.get_value("audio/music")), 0.4), "the other settings share the file")
	b.set_value("audio/music", 0.6)  # any other setting saved must keep the bindings
	var c := GameSettings.new(path)
	c.load_file()
	check(c.bindings.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_F), "saving another setting keeps the bindings")
	# A hand-edited file: nonsense, the other device's binding, one key on two actions, no menu button.
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("keys", "dodge", ["rubbish", InputBindings.pad_button(JOY_BUTTON_A)])
	cfg.set_value("keys", "parry", [InputBindings.key(KEY_G), InputBindings.key(KEY_G), InputBindings.key(KEY_H)])
	cfg.set_value("keys", "signature", [InputBindings.key(KEY_G), 7])
	cfg.set_value("keys", "swing", "left")
	cfg.set_value("keys", "pause", [])
	cfg.set_value("keys", "move_up", [InputBindings.key(KEY_ESCAPE), ""])
	cfg.set_value("controls", "stick_deadzone", 5.0)
	cfg.erase_section_key("pad", "swing")
	cfg.save(path)
	var d := GameSettings.new(path)
	d.load_file()
	check(d.bindings.bindings_of(kb, "dodge").is_empty(), "nonsense and a pad button are dropped from the keyboard")
	check(Array(d.bindings.bindings_of(kb, "parry")) == [InputBindings.key(KEY_G)], "a doubled key is kept once, a third slot ignored")
	check(d.bindings.bindings_of(kb, "signature").is_empty(), "a key two actions claim stays with the first")
	check(d.bindings.bindings_of(kb, "swing").is_empty(), "a value that is not a list binds nothing")
	check(Array(d.bindings.bindings_of(kb, "pause")) == [InputBindings.key(KEY_ESCAPE)]
		and d.bindings.bindings_of(kb, "move_up").is_empty(), "the match menu takes Esc back rather than have no key")
	check(d.bindings.get_binding(pad, "swing", 0) == InputBindings.pad_axis(JOY_AXIS_TRIGGER_RIGHT), "an action missing from the file keeps its default")
	check(is_equal_approx(d.stick_deadzone(), GameSettings.DEADZONE_MAX), "an out-of-range deadzone clamps")
	var e := GameSettings.new("user://no_such_settings_%d.cfg" % Time.get_ticks_usec())
	e.load_file()
	check(e.bindings.is_default(kb) and e.bindings.is_default(pad), "no file: the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done()


func test_bindings_conflict_and_replace() -> void:
	print("bindings: a key another action has is a conflict until it is taken over")
	var kb := InputBindings.Device.KEYBOARD
	var pad := InputBindings.Device.GAMEPAD
	var b := InputBindings.new()
	var fired := [0]
	b.changed.connect(func() -> void: fired[0] += 1)
	var space := InputBindings.key(KEY_SPACE)
	check(b.conflict(kb, "parry", space) == "dodge", "Space is Dodge's")
	check(b.conflict(kb, "dodge", space) == "" and b.conflict(kb, "parry", InputBindings.key(KEY_F)) == "",
		"an action's own key, and a free key, are no conflict")
	check(b.assign(kb, "parry", 0, space) == "dodge", "binding Space to Parry reports Dodge")
	check(b.get_binding(kb, "parry", 0) == InputBindings.key(KEY_CTRL) and b.get_binding(kb, "dodge", 0) == space and fired[0] == 0,
		"and changes nothing")
	check(b.assign(kb, "parry", 0, space, true) == "", "taking it over works")
	check(b.get_binding(kb, "parry", 0) == space and b.bindings_of(kb, "dodge").is_empty() and fired[0] == 1,
		"Parry has Space, Dodge lost it")
	check(b.conflict(pad, "swing", InputBindings.pad_button(JOY_BUTTON_A)) == "dodge"
		and b.conflict(kb, "swing", InputBindings.key(KEY_E)) == "signature", "each device has its own conflicts")
	# The same binding in an action's other slot moves rather than doubles.
	check(b.assign(kb, "move_up", 1, InputBindings.key(KEY_W)) == "" and Array(b.bindings_of(kb, "move_up")) == [InputBindings.key(KEY_W)]
		and b.get_binding(kb, "move_up", 1) == InputBindings.key(KEY_W), "a key moved between an action's slots is kept once")
	# The match menu keeps a binding.
	var esc := InputBindings.key(KEY_ESCAPE)
	check(not b.clear(kb, "pause", 0) and b.get_binding(kb, "pause", 0) == esc, "the match menu's only key cannot be emptied")
	check(b.assign(kb, "dodge", 0, esc, true) == "pause" and b.get_binding(kb, "pause", 0) == esc
		and b.bindings_of(kb, "dodge").is_empty(), "nor taken over by another action")
	check(b.assign(kb, "pause", 1, InputBindings.key(KEY_P)) == "" and b.assign(kb, "dodge", 0, esc, true) == ""
		and Array(b.bindings_of(kb, "pause")) == [InputBindings.key(KEY_P)], "with a second key it can be")
	check(b.clear(kb, "dodge", 0) and b.clear(kb, "dodge", 1), "other actions can be left with nothing")
	check(b.assign(kb, "swing", 0, InputBindings.pad_button(JOY_BUTTON_A)) != "" and b.assign(kb, "swing", 5, space) != ""
		and b.assign(kb, "no_such", 0, space) != "" and b.assign(pad, "move_up", 0, InputBindings.pad_button(JOY_BUTTON_A)) != "",
		"a wrong device, slot or action is refused")
	done()


func test_bindings_reset() -> void:
	print("bindings: reset to defaults, one device at a time")
	var kb := InputBindings.Device.KEYBOARD
	var pad := InputBindings.Device.GAMEPAD
	var b := InputBindings.new()
	check(b.is_default(kb) and b.is_default(pad), "fresh bindings are the defaults")
	b.assign(kb, "dodge", 0, InputBindings.key(KEY_F))
	b.assign(kb, "parry", 0, InputBindings.key(KEY_SPACE), true)
	b.assign(pad, "dodge", 0, InputBindings.pad_button(JOY_BUTTON_Y), true)
	check(not b.is_default(kb) and not b.is_default(pad), "changed on both")
	b.reset(kb)
	check(b.is_default(kb) and b.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_SPACE), "the keyboard is back to its defaults")
	check(not b.is_default(pad) and b.get_binding(pad, "dodge", 0) == InputBindings.pad_button(JOY_BUTTON_Y), "the gamepad is left alone")
	b.reset(pad)
	check(b.is_default(pad), "then the gamepad too")
	# A reset is saved like any change.
	var path := "user://test_bindings_reset_%d.cfg" % Time.get_ticks_usec()
	var a := GameSettings.new(path)
	a.bindings.assign(kb, "dodge", 0, InputBindings.key(KEY_F))
	a.save_bindings()
	a.bindings.reset(kb)
	a.save_bindings()
	var c := GameSettings.new(path)
	c.load_file()
	check(c.bindings.is_default(kb), "a saved reset reads back as the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done()


func test_bindings_drive_the_pause_action() -> void:
	print("bindings: the InputMap's pause action follows both devices' match menu bindings")
	var b := InputBindings.new()
	b.assign(InputBindings.Device.KEYBOARD, "pause", 1, InputBindings.key(KEY_P))
	b.assign(InputBindings.Device.GAMEPAD, "pause", 1, InputBindings.pad_axis(JOY_AXIS_TRIGGER_LEFT), true)
	b.apply_to_input_map()
	var p := InputEventKey.new()
	p.physical_keycode = KEY_P
	p.pressed = true
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	w.pressed = true
	var start := InputEventJoypadButton.new()
	start.device = 3
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	var lt := InputEventJoypadMotion.new()
	lt.axis = JOY_AXIS_TRIGGER_LEFT
	lt.axis_value = 1.0
	check(p.is_action_pressed("pause") and not w.is_action_pressed("pause"), "P opens the match menu, W does not")
	check(start.is_action_pressed("pause") and lt.is_action("pause"), "Start on any pad, and the left trigger, do too")
	InputBindings.new().apply_to_input_map()
	check(not p.is_action_pressed("pause") and InputMap.action_get_events("pause").size() == 2, "back to Esc and Start")
	done()


func test_gamepad_stick_shaping() -> void:
	print("gamepad: deadzone and response shape a stick")
	check(GamepadInput.shape_stick(Vector2(0.15, 0.1), 0.2) == Vector2.ZERO, "inside the deadzone: nothing")
	check(GamepadInput.shape_stick(Vector2(0.15, 0.1), 0.1) != Vector2.ZERO, "a smaller deadzone lets it through")
	var just := GamepadInput.shape_stick(Vector2(0.21, 0.0), 0.2)
	check(just.x > 0.0 and just.x < 0.05, "just past the deadzone starts from nearly nothing (no jump)")
	check(is_equal_approx(GamepadInput.shape_stick(Vector2(1.0, 0.0), 0.2).x, 1.0)
		and is_equal_approx(GamepadInput.shape_stick(Vector2(0.96, 0.0), 0.2).x, 1.0), "the rim is full, a worn stick's too")
	check(GamepadInput.shape_stick(Vector2(1.0, 1.0), 0.2).length() <= 1.0001, "a corner is no faster than full")
	var half := GamepadInput.shape_stick(Vector2(0.0, -0.6), 0.2)
	var soft := GamepadInput.shape_stick(Vector2(0.0, -0.6), 0.2, 1.0)
	check(half.x == 0.0 and half.y < 0.0 and soft.y < 0.0 and absf(soft.y) < absf(half.y), "a softer response gives less at half travel, same direction")
	var dir := GamepadInput.shape_stick(Vector2(0.3, -0.4), 0.2, 0.5)
	check(absf(dir.angle_to(Vector2(0.3, -0.4))) < 0.0001, "shaping keeps the stick's direction")
	done()


func test_gamepad_maps_to_sim_input() -> void:
	print("gamepad: sticks and buttons become the same InputFrame the keyboard makes, packed the same on every peer")
	var s := GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	var f := InputFrame.new()
	GamepadInput.fill(f, Vector2(1.0, 0.0), Vector2(0.0, -1.0), {"swing": true, "parry": true}, s)
	check(f.move.is_equal_approx(Vector2(1, 0)), "left stick right: move along +x")
	check(f.aim.is_equal_approx(Vector2(0, -1)), "right stick up: aim up the Arena (-z)")
	check(f.swing and f.parry and not f.dodge and not f.signature and not f.quit, "held buttons, and only those")
	# The same frame as a keyboard player pressing D and aiming up with the mouse.
	var kf := frame(Vector2(1, 0), Vector2(0, -1), true, false, true)
	check(f.pack() == kf.pack(), "it packs to the very int the keyboard's frame does")
	var q := InputFrame.unpack(f.pack())
	check(q.pack() == f.pack(), "and survives the trip to the other peers unchanged")
	# Analogue: half a stick walks slower, and stays inside the packed range.
	var g := InputFrame.new()
	GamepadInput.fill(g, Vector2(0.0, 0.55), Vector2.ZERO, {"dodge": true, "signature": true}, s)
	check(g.move.x == 0.0 and g.move.y > 0.2 and g.move.y < 0.8, "half a stick down: a slower walk toward +z")
	check(g.dodge and g.signature and not g.swing and not g.parry, "Dodge and Signature held")
	check(g.aim.is_equal_approx(Vector2(0, 1)), "right stick idle: the aim follows the move direction")
	var gq := g.quantized()
	check(absf(gq.move.y - g.move.y) <= 0.5 / InputFrame.MOVE_STEPS + 0.0001 and gq.dodge and gq.signature, "its packed form is the stick to within a step")
	var idle := InputFrame.new()
	GamepadInput.fill(idle, Vector2(0.05, -0.08), Vector2(0.1, 0.1), {}, s)
	check(idle.pack() == InputFrame.NEUTRAL, "a drifting pad at rest is the idle frame")
	# The settings reach the mapping.
	s.set_value("controls/stick_deadzone", 0.6, false)
	var dz := InputFrame.new()
	GamepadInput.fill(dz, Vector2(0.0, 0.55), Vector2.ZERO, {}, s)
	check(dz.move == Vector2.ZERO, "a bigger deadzone setting stills the same stick")
	s.set_value("controls/aim_deadzone", 0.05, false)
	GamepadInput.fill(dz, Vector2.ZERO, Vector2(0.1, 0.1), {}, s)
	check(dz.aim.is_equal_approx(Vector2(1, 1).normalized()), "a smaller aim deadzone lets a light aim through")
	# Two fighters driven by the same pad states stay in step tick for tick: one
	# from the raw frames, one from their packed ints (what a remote peer simulates).
	var s2 := GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var sim_a := fight(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	var sim_b := fight(Vector3(-2, 0, 0), Vector3(2, 0, 0))
	var same := true
	for i in 240:
		var pf := InputFrame.new()
		GamepadInput.fill(pf, Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)),
			{"swing": rng.randf() < 0.5, "dodge": rng.randf() < 0.05, "parry": rng.randf() < 0.1}, s2,
			Vector2((sim_a.fighters[1] as Fighter).pos.x, (sim_a.fighters[1] as Fighter).pos.z), [Vector2(2, 0)] as Array[Vector2])
		var packed := pf.pack()
		sim_a.step({1: InputFrame.unpack(packed), 2: InputFrame.new()})
		sim_b.step({1: InputFrame.unpack(InputFrame.unpack(packed).pack()), 2: InputFrame.new()})
		same = same and (sim_a.fighters[1] as Fighter).to_array() == (sim_b.fighters[1] as Fighter).to_array()
	check(same, "240 ticks of gamepad input simulate identically from the packed frames")
	done()


func test_gamepad_fallback_aim() -> void:
	print("gamepad: with the right stick idle the aim follows the move stick, and aim assist finds a near opponent")
	var none: Array[Vector2] = []
	check(GamepadInput.fallback_aim(Vector2.ZERO, Vector2.ZERO, none, true) == Vector2.ZERO, "standing with nobody near: keep facing")
	check(GamepadInput.fallback_aim(Vector2(0, -0.8), Vector2.ZERO, none, true).is_equal_approx(Vector2(0, -1)), "moving: face the way it goes")
	check(GamepadInput.fallback_aim(Vector2(0.1, 0), Vector2.ZERO, none, true) == Vector2.ZERO, "a creeping stick does not turn the fighter")
	var foes: Array[Vector2] = [Vector2(3, 0.5), Vector2(-2, 0)]
	var ahead := GamepadInput.fallback_aim(Vector2(1, 0), Vector2.ZERO, foes, true)
	check(ahead.is_equal_approx(Vector2(3, 0.5).normalized()), "moving right: the aim settles on the opponent ahead, not the nearer one behind")
	check(GamepadInput.fallback_aim(Vector2(0, 1), Vector2.ZERO, foes, true).is_equal_approx(Vector2(0, 1)),
		"moving where nobody is: the plain move direction")
	check(GamepadInput.fallback_aim(Vector2.ZERO, Vector2.ZERO, foes, true).is_equal_approx(Vector2(-1, 0)), "standing still: the nearest opponent, wherever it is")
	check(GamepadInput.fallback_aim(Vector2(1, 0), Vector2.ZERO, foes, false).is_equal_approx(Vector2(1, 0))
		and GamepadInput.fallback_aim(Vector2.ZERO, Vector2.ZERO, foes, false) == Vector2.ZERO, "assist off: only the move direction")
	var far: Array[Vector2] = [Vector2(GamepadInput.ASSIST_RANGE + 1.0, 0)]
	check(GamepadInput.fallback_aim(Vector2.ZERO, Vector2.ZERO, far, true) == Vector2.ZERO, "an opponent out of range is left alone")
	check(GamepadInput.fallback_aim(Vector2.ZERO, Vector2(5, 5), [Vector2(5, 3)] as Array[Vector2], true).is_equal_approx(Vector2(0, -1)),
		"the aim is measured from the fighter's own spot")
	# The right stick always wins over the assist.
	var s := GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	var f := InputFrame.new()
	GamepadInput.fill(f, Vector2(1, 0), Vector2(0, 1), {}, s, Vector2.ZERO, foes)
	check(f.aim.is_equal_approx(Vector2(0, 1)), "a pushed right stick is the aim, whoever is near")
	GamepadInput.fill(f, Vector2(1, 0), Vector2.ZERO, {}, s, Vector2.ZERO, foes)
	check(f.aim.is_equal_approx(Vector2(3, 0.5).normalized()), "let go, the assist takes over")
	s.set_value("controls/aim_assist", false, false)
	GamepadInput.fill(f, Vector2(1, 0), Vector2.ZERO, {}, s, Vector2.ZERO, foes)
	check(f.aim.is_equal_approx(Vector2(1, 0)), "the setting turns the assist off")
	done()


func test_gamepad_read_from_device() -> void:
	print("gamepad: read from Godot's Input through the player's bindings")
	var pad := 6  # a device id nothing real has
	var s := GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	var send := func(axis: int, value: float) -> void:
		var m := InputEventJoypadMotion.new()
		m.device = pad
		m.axis = axis as JoyAxis
		m.axis_value = value
		Input.parse_input_event(m)
	var press := func(button: int, on: bool) -> void:
		var e := InputEventJoypadButton.new()
		e.device = pad
		e.button_index = button as JoyButton
		e.pressed = on
		Input.parse_input_event(e)
	send.call(JOY_AXIS_LEFT_X, -1.0)
	send.call(JOY_AXIS_RIGHT_Y, 1.0)
	send.call(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	press.call(JOY_BUTTON_A, true)
	Input.flush_buffered_events()
	var f := InputFrame.new()
	GamepadInput.read(f, pad, s, Vector2.ZERO, [] as Array[Vector2])
	check(f.move.is_equal_approx(Vector2(-1, 0)) and f.aim.is_equal_approx(Vector2(0, 1)), "the sticks arrive: move left, aim down")
	check(f.swing and f.dodge and not f.parry and not f.signature, "RT swings and A dodges by default")
	check(s.bindings.held(InputBindings.Device.GAMEPAD, "swing", pad) and not s.bindings.held(InputBindings.Device.GAMEPAD, "swing", pad + 1),
		"only that pad is read")
	# Rebound: A now parries, Dodge keeps LB.
	s.bindings.assign(InputBindings.Device.GAMEPAD, "parry", 0, InputBindings.pad_button(JOY_BUTTON_A), true)
	var g := InputFrame.new()
	GamepadInput.read(g, pad, s, Vector2.ZERO, [] as Array[Vector2])
	check(g.parry and not g.dodge and g.swing, "after rebinding A to Parry the same press parries")
	# Gongball: the left trigger (Parry's elsewhere) is the dribble button there; B stays Parry.
	press.call(JOY_BUTTON_A, false)
	send.call(JOY_AXIS_TRIGGER_LEFT, 0.9)
	Input.flush_buffered_events()
	var other := InputFrame.new()
	GamepadInput.read(other, pad, s, Vector2.ZERO, [] as Array[Vector2], false)
	var gong := InputFrame.new()
	GamepadInput.read(gong, pad, s, Vector2.ZERO, [] as Array[Vector2], true)
	check(not other.dribble and gong.dribble and not gong.parry,
		"the left trigger (Parry moved to A above) is the dribble button in Gongball only")
	press.call(JOY_BUTTON_B, true)
	Input.flush_buffered_events()
	var both := InputFrame.new()
	GamepadInput.read(both, pad, s, Vector2.ZERO, [] as Array[Vector2], true)
	check(both.parry and both.dribble, "and B still parries in Gongball")
	press.call(JOY_BUTTON_B, false)
	send.call(JOY_AXIS_TRIGGER_LEFT, 0.0)
	send.call(JOY_AXIS_TRIGGER_RIGHT, 0.2)
	press.call(JOY_BUTTON_A, false)
	send.call(JOY_AXIS_LEFT_X, 0.0)
	send.call(JOY_AXIS_RIGHT_Y, 0.0)
	Input.flush_buffered_events()
	var h := InputFrame.new()
	GamepadInput.read(h, pad, s, Vector2.ZERO, [] as Array[Vector2])
	check(h.pack() == InputFrame.NEUTRAL, "let go (a trigger barely touched): the idle frame")
	done()


func test_input_prompts_follow_the_device() -> void:
	print("prompts: button names follow the device used last and the player's bindings")
	var kept := GameSettings._current
	var kept_pad := InputPrompts.gamepad
	GameSettings._current = GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	InputPrompts.use_keyboard()
	check(InputPrompts.label("dodge") == "Space" and InputPrompts.label("swing") == "Left mouse", "keyboard: Space and Left mouse")
	check(InputPrompts.label("move") == "WASD" and InputPrompts.label("aim") == "Mouse", "WASD to move, the mouse to aim")
	check(InputPrompts.labels("signature") == "E / Q" and InputPrompts.label("accept") == "Enter" and InputPrompts.label("back") == "Esc",
		"both Signature keys, and the menu keys")
	var rev := InputPrompts.revision
	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.2
	InputPrompts.note_event(stick)
	check(not InputPrompts.gamepad and InputPrompts.revision == rev, "a drifting stick is not using the gamepad")
	var press := InputEventJoypadButton.new()
	press.device = 0
	press.button_index = JOY_BUTTON_A
	press.pressed = true
	InputPrompts.note_event(press)
	check(InputPrompts.gamepad and InputPrompts.revision == rev + 1, "a pad button is")
	InputPrompts.pad_style = "xbox"
	check(InputPrompts.label("dodge") == "A" and InputPrompts.label("swing") == "RT" and InputPrompts.labels("parry") == "LT / B",
		"gamepad: A, RT, LT / B")
	check(InputPrompts.label("move") == "Left stick" and InputPrompts.label("aim") == "Right stick"
		and InputPrompts.label("accept") == "A" and InputPrompts.label("back") == "B" and InputPrompts.label("pause") == "Menu",
		"sticks, and the menu buttons")
	check(InputPrompts.label_on(InputBindings.Device.KEYBOARD, "dodge") == "Space", "another device's names can still be asked for")
	InputPrompts.note_event(press)
	check(InputPrompts.revision == rev + 1, "the same device again changes nothing")
	var nudge := InputEventMouseMotion.new()
	nudge.relative = Vector2(1, 1)
	InputPrompts.note_event(nudge)
	check(InputPrompts.gamepad, "a nudged mouse is not using the mouse")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	InputPrompts.note_event(key)
	check(not InputPrompts.gamepad and InputPrompts.revision == rev + 2, "a key press is back on the keyboard")
	# Rebinding changes the prompt.
	GameSettings._current.bindings.assign(InputBindings.Device.KEYBOARD, "dodge", 0, InputBindings.key(KEY_F))
	GameSettings._current.bindings.assign(InputBindings.Device.KEYBOARD, "move_up", 0, InputBindings.key(KEY_UP))
	check(InputPrompts.label("dodge") == "F" and InputPrompts.label("move") == "Up A S D", "rebound keys show at once")
	check(InputPrompts.style_of("PS5 Controller") == "playstation" and InputPrompts.style_of("Nintendo Switch Pro Controller") == "nintendo"
		and InputPrompts.style_of("Xbox Series Controller") == "xbox" and InputPrompts.style_of("") == "xbox", "controller families by name")
	GameSettings._current = kept
	InputPrompts.gamepad = kept_pad
	done()


func test_rumble_for_events() -> void:
	print("rumble: hits, Parries, Smashes and the own Ring-out, only for the local fighter")
	var given := GamepadInput.rumble_for({"t": "hit", "by": 1, "to": 2, "c": 0.5}, 1)
	var taken := GamepadInput.rumble_for({"t": "hit", "by": 1, "to": 2, "c": 0.5}, 2)
	var smashed := GamepadInput.rumble_for({"t": "hit", "by": 1, "to": 2, "c": 1.0, "smash": true}, 2)
	var smasher := GamepadInput.rumble_for({"t": "hit", "by": 1, "to": 2, "c": 1.0, "smash": true}, 1)
	check(given.size() == 3 and taken.size() == 3, "a hit rumbles both the one who lands it and the one who takes it")
	check(float(taken[1]) > float(given[1]), "taking a hit is the heavier")
	check(float(smashed[0]) + float(smashed[1]) > float(taken[0]) + float(taken[1]) and float(smashed[2]) > float(taken[2]),
		"a Smash is stronger and longer than a hit")
	check(float(smasher[1]) > float(given[1]), "landing a Smash is felt too")
	check(GamepadInput.rumble_for({"t": "hit", "by": 1, "to": 2, "c": 1.0, "smash": true}, 3).is_empty(), "someone else's hit: nothing")
	check(not GamepadInput.rumble_for({"t": "parry", "by": 2, "to": 1}, 1).is_empty()
		and GamepadInput.rumble_for({"t": "parry", "by": 2, "to": 1}, 3).is_empty(), "a Parry, for the two in it")
	check(GamepadInput.rumble_for({"t": "parry", "by": 2, "to": 1, "smash": true}, 1) == GamepadInput.RUMBLE_SMASH_TAKEN,
		"a Smash off a Parry is a Smash")
	check(not GamepadInput.rumble_for({"t": "ringout", "id": 1}, 1).is_empty() and GamepadInput.rumble_for({"t": "ringout", "id": 2}, 1).is_empty(),
		"the own Ring-out only")
	check(GamepadInput.rumble_for({"t": "swing", "id": 1}, 1).is_empty(), "other events: nothing")
	for r: Array in [given, taken, smashed, smasher]:
		check(float(r[0]) <= 1.0 and float(r[1]) <= 1.0 and float(r[2]) > 0.0 and float(r[2]) < 1.0, "motor strengths within 0..1, a short burst")
	# The setting and the device gate it (no pad is rumbled in this test either way).
	var kept := GameSettings._current
	var kept_pad := InputPrompts.gamepad
	GameSettings._current = GameSettings.new("user://unused_%d.cfg" % Time.get_ticks_usec())
	check(GameSettings._current.rumble_on(), "rumble is on by default")
	GameSettings._current.set_value("controls/rumble", false, false)
	check(not GameSettings._current.rumble_on(), "and can be switched off")
	InputPrompts.gamepad = false
	GamepadInput.rumble_event({"t": "hit", "by": 1, "to": 2, "c": 1.0, "smash": true}, 2)  # must simply not fail
	GameSettings._current = kept
	InputPrompts.gamepad = kept_pad
	done()


func test_controls_tab_rebinds() -> void:
	print("controls tab: listening for a key, a conflict asks twice, reset, all saved to the settings file")
	var kb := InputBindings.Device.KEYBOARD
	var kept := GameSettings._current
	var kept_pad := InputPrompts.gamepad
	var path := "user://test_controls_tab_%d.cfg" % Time.get_ticks_usec()
	GameSettings._current = GameSettings.new(path)
	InputPrompts.gamepad = false
	var tab := ControlsTab.new()
	tab._ready()  # built by hand: no scene tree runs during the tests
	var slot := tab._slots[ControlsTab._slot_key(kb, "dodge", 0)] as Button
	var pad_slot := tab._slots[ControlsTab._slot_key(InputBindings.Device.GAMEPAD, "dodge", 0)] as Button
	check(slot != null and slot.text == "Space" and pad_slot.text == "A", "the slots show the bindings")
	check(tab._pages[kb].visible and not tab._pages[InputBindings.Device.GAMEPAD].visible, "it opens on the device in hand")
	slot.pressed.emit()
	check(tab.is_listening() and slot.text == "Press…", "choosing a slot listens")
	tab.take(InputBindings.key(KEY_F))
	check(not tab.is_listening() and slot.text == "F", "a free key is bound at once")
	var saved := GameSettings.new(path)
	saved.load_file()
	check(saved.bindings.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_F), "and saved to the settings file")
	# A conflict: E is the Signature's.
	slot.pressed.emit()
	tab.take(InputBindings.key(KEY_E))
	check(tab.is_listening() and tab._status.text.contains("Signature")
		and GameSettings._current.bindings.get_binding(kb, "dodge", 0) == InputBindings.key(KEY_F), "a key in use is named and nothing changes")
	tab.take(InputBindings.key(KEY_E))
	var sig_slot := tab._slots[ControlsTab._slot_key(kb, "signature", 0)] as Button
	check(not tab.is_listening() and slot.text == "E" and sig_slot.text == "—", "pressed again, it moves over")
	# A key event while listening is taken and goes no further.
	slot.pressed.emit()
	var k := InputEventKey.new()
	k.physical_keycode = KEY_G
	k.pressed = true
	tab.handle_event(k)
	check(slot.text == "G" and not tab.is_listening(), "a key press while listening binds it")
	slot.pressed.emit()
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	tab.handle_event(esc)
	check(not tab.is_listening() and slot.text == "G", "Esc cancels the listening")
	slot.pressed.emit()
	var del := InputEventKey.new()
	del.physical_keycode = KEY_BACKSPACE
	del.pressed = true
	tab.handle_event(del)
	check(slot.text == "—" and GameSettings._current.bindings.bindings_of(kb, "dodge").is_empty(), "Backspace empties the slot")
	var pause_slot := tab._slots[ControlsTab._slot_key(kb, "pause", 0)] as Button
	pause_slot.pressed.emit()
	tab.handle_event(del)
	check(pause_slot.text == "Esc" and not tab.is_listening(), "but not the match menu's only key")
	pause_slot.pressed.emit()
	tab.handle_event(esc)
	check(pause_slot.text == "Esc" and not tab.is_listening(), "and Esc can be bound to the match menu")
	tab._reset(kb)
	check(slot.text == "Space" and sig_slot.text == "E" and GameSettings._current.bindings.is_default(kb), "reset puts the defaults back")
	saved = GameSettings.new(path)
	saved.load_file()
	check(saved.bindings.is_default(kb), "and saves them")
	tab.free()
	GameSettings._current = kept
	InputPrompts.gamepad = kept_pad
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done()


# --- Signature start-up and Armor (glossary: Armor) -----------------------------

## A fighter of the given animal that has just started its Signature and run
## it on for `secs` seconds (a grounded fighter on a wide plain Arena).
func sig_fighter(animal_name: String, secs: float) -> Fighter:
	var f := animal_fighter(animal_name, Vector3.ZERO)
	f.step(frame(Vector2.ZERO, Vector2(0, -1), false, false, false, true), Rules.DT, 100.0)
	for i in int(round(secs * Rules.TICK_RATE)):
		f.step(frame(Vector2.ZERO, Vector2(0, -1)), Rules.DT, 100.0)
	return f


func test_sig_armor_numbers() -> void:
	print("signature armor: start-up and Armor windows by kind")
	check(Rules.sig_iframes("kangaroo") == Rules.SIG_IFRAMES and Rules.sig_iframes("rhino") == Rules.SIG_IFRAMES,
		"a Signature starts untouchable for SIG_IFRAMES")
	check(Rules.sig_iframes("crane") == 0.0, "the Lotus Dance has no start-up: it turns strikes back instead")
	check(Rules.sig_iframes("mouse") == 0.0, "a buff has no start-up")
	var none := ["rabbit", "monkey", "duck", "crane", "mouse"]
	var ok := true
	for a: String in none:
		ok = ok and Rules.sig_armor_until(a) == 0.0
	check(ok, "burrow, clone, glide, dance and buff have no Armor (untouchable or rooted already)")
	check(is_equal_approx(Rules.sig_armor_until("bear"), float(Rules.signature("bear")["windup"])),
		"a strike's Armor lasts to its strike")
	check(is_equal_approx(Rules.sig_armor_until("kangaroo"), kangaroo_land()), "a flurry's Armor lasts through its bound")
	check(is_equal_approx(Rules.sig_armor_until("rhino"), float(Rules.signature("rhino")["time"])),
		"a dash's Armor lasts the whole dash (the stomp's stand after it is open)")
	ok = true
	for a: String in Rules.ANIMALS:
		var s := Rules.signature(a)
		if Rules.sig_armor_until(a) > float(s.get("time", 0.0)) + 0.0001:
			ok = false
	check(ok, "no Armor outlasts its move")
	done()


func test_sig_startup_is_untouchable() -> void:
	print("signature armor: a hit or a launch in a Signature's start-up passes through")
	var k := sig_fighter("kangaroo", 0.1)
	check(k.state == Fighter.State.SIGNATURE and k.is_sig_starting() and k.is_untouchable(), "in its start-up")
	var at := k.pos
	check(not k.apply_hit(Vector2(1, 0), 1.0, 1.0), "a full-charge hit passes through")
	check(not k.launch(Vector3(5, 5, 0)), "a hazard cannot launch it")
	check(k.balance == Rules.BALANCE_MAX and k.state == Fighter.State.SIGNATURE and flat(k.pos - at).length() < 0.01,
		"no Balance lost, still in its move")
	k.balance = 0.0
	check(not k.apply_hit(Vector2(1, 0), 1.0, 1.0), "even a would-be Smash passes through, like a Dodge")
	done()


func test_sig_armor_drains_but_holds() -> void:
	print("signature armor: after the start-up a hit drains Balance but neither knocks back nor stops the move")
	var k := sig_fighter("kangaroo", 0.3)
	check(k.is_armored() and not k.is_untouchable(), "armored, and touchable")
	var vel := k.vel
	check(k.apply_hit(Vector2(1, 0), 1.0, 1.0), "the hit lands")
	check(is_equal_approx(k.balance, Rules.BALANCE_MAX - Rules.DRAIN_MAX * Rules.SIG_ARMOR_DRAIN_MULT),
		"it drains SIG_ARMOR_DRAIN_MULT of the Balance (%.1f)" % k.balance)
	check(k.state == Fighter.State.SIGNATURE and k.vel.is_equal_approx(vel) and not k.smashed,
		"no Knockback: the flurry carries on")
	check(not k.launch(Vector3(5, 5, 0)), "a hazard or Shockwave cannot launch it either")
	var kicked := false
	for i in 40:
		k.step(frame(Vector2.ZERO, Vector2(0, -1)), Rules.DT, 100.0)
		kicked = kicked or k.flurry_blow == 3
	check(kicked, "the double kick still comes")
	done()


func test_sig_armor_smash_still_launches() -> void:
	print("signature armor: a hit at zero Balance is still a Smash and launches")
	var k := sig_fighter("kangaroo", 0.3)
	k.balance = 0.0
	check(k.apply_hit(Vector2(1, 0), 0.5, 1.0) and k.smashed, "a Smash")
	check(k.state == Fighter.State.KNOCKBACK and k.vel.x > 0.0, "launched out of its Signature")
	var r := sig_fighter("rhino", 0.3)
	r.balance = 2.0
	r.apply_hit(Vector2(1, 0), 1.0, 1.0)
	check(r.state == Fighter.State.SIGNATURE and r.balance == 0.0, "a hit that empties the Balance is held")
	r.apply_hit(Vector2(1, 0), 0.0, 1.0)
	check(r.state == Fighter.State.KNOCKBACK and r.smashed, "the next one Smashes")
	done()


## Fighter 1 (a Kangaroo) runs its Pouch Punch at fighter 2 (a Tiger) standing
## just ahead, who opens a Parry the tick before blow `blow` lands.
func parried_blow(blow: int) -> RoundSim:
	var sim := duel("kangaroo", "tiger", Vector3(0, 0, 0), Vector3(0, 0, -1.6))
	var k: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	var at := float((Rules.signature("kangaroo")["blows"] as Array)[blow]["at"])
	use_sig(sim)
	for i in 40:
		t.pos = k.pos + Vector3(0, 0, -1.6)  # keeps just ahead as the kangaroo steps in
		if k.state_time + Rules.DT >= at - 0.0001:
			t.state = Fighter.State.PARRY
			t.state_time = 0.0
			sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
			return sim
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	return sim


func test_sig_parry_turns_back_through_iframes_and_armor() -> void:
	print("signature armor: a Parry still turns a Signature's strike back, in its start-up or with Armor")
	var sim := parried_blow(0)
	var k: Fighter = sim.fighters[1]
	check(has_event(sim, "parry"), "the first jab (in the start-up) is parried")
	check(k.state == Fighter.State.KNOCKBACK, "and the kangaroo is thrown back, its flurry over")
	sim = parried_blow(3)
	k = sim.fighters[1]
	check(has_event(sim, "parry"), "the double kick (with Armor) is parried")
	check(k.state == Fighter.State.KNOCKBACK and k.vel.z > 0.0, "and the kangaroo is thrown back all the same")
	done()


func test_sig_end_lag_is_open() -> void:
	print("signature armor: the end-lag after a Signature's last strike stays open")
	var k := sig_fighter("kangaroo", 0.8)
	check(k.state == Fighter.State.SIGNATURE and not k.is_armored(), "past the kick, no Armor")
	check(k.apply_hit(Vector2(1, 0), 0.5, 1.0) and k.state == Fighter.State.KNOCKBACK, "a hit knocks it back")
	var b := sig_fighter("bear", 1.0)
	check(b.state == Fighter.State.SIGNATURE and not b.is_armored(), "the bear after its slap has no Armor")
	b.apply_hit(Vector2(1, 0), 0.5, 1.0)
	check(b.state == Fighter.State.KNOCKBACK, "and is knocked back")
	var sim := duel("rhino", "tiger", Vector3.ZERO, Vector3(8, 0, 0))
	rhino_stomp(sim)
	var r: Fighter = sim.fighters[1]
	run(sim, 2)
	check(r.is_stomping() and not r.is_armored(), "standing after its stomp, the rhino has no Armor")
	r.apply_hit(Vector2(1, 0), 0.5, 1.0)
	check(r.state == Fighter.State.KNOCKBACK, "and is knocked back")
	done()


func test_sig_armor_holds_in_the_round() -> void:
	print("signature armor: in a round, a swing on an armored Rhino drains it and the charge plows on")
	var sim := duel("rhino", "bear", Vector3(0, 0, 3), Vector3(0, 0, 4.5))
	var r: Fighter = sim.fighters[1]
	var b: Fighter = sim.fighters[2]
	r.facing = Vector2(-1, 0)
	use_sig(sim, Vector2(-1, 0))
	for i in int(Rules.SIG_IFRAMES * Rules.TICK_RATE) + 1:
		sim.step({1: frame(Vector2.ZERO, Vector2(-1, 0))})
	b.pos = r.pos + Vector3(0, 0, 1.4)
	b.facing = Vector2(0, -1)
	check(r.is_armored(), "past its start-up, armored")
	# The bear releases a Swing past the projectile window.
	b.state = Fighter.State.CHARGING
	b.charge = 0.65
	b.state_time = 1.0
	b.prev_swing = true
	sim.step({1: frame(Vector2.ZERO, Vector2(-1, 0)), 2: frame(Vector2.ZERO, Vector2(0, -1), false)})
	var hits := hits_by(sim, 2)
	check(hits.size() == 1 and bool((hits[0] as Dictionary).get("armor", false)), "the swing lands, reported as armored")
	check(r.state == Fighter.State.SIGNATURE and r.balance < Rules.BALANCE_MAX and r.vel.x < -1.0,
		"the rhino loses Balance but charges on")
	done()


# --- Princess Sparkle (the secret unicorn, docs/princess-sparkle.md) -----------

func test_trait_unicorn_prance() -> void:
	print("trait: Princess Sparkle prances about 15% faster than Tig-Hu walks")
	var d := {}
	for n: String in ["unicorn", "tiger"]:
		var f := animal_fighter(n, Vector3.ZERO)
		for i in 30:
			f.step(frame(Vector2(1, 0)), Rules.DT, 100.0)
		d[n] = f.pos.x
	check(Rules.archetype_of("unicorn") == "medium", "she is a Medium")
	check(is_equal_approx(float(d["unicorn"]) / float(d["tiger"]), 1.15),
		"she walks %.2f m to his %.2f m" % [float(d["unicorn"]), float(d["tiger"])])
	done()


func test_unicorn_is_secret_but_valid() -> void:
	print("secret: Bots never pick Princess Sparkle, but the Room takes her from any player")
	var room := Room.new("TEST")
	room._rng.seed = 11
	room.add_player(5, "Ana", "unicorn")
	check(String(room.players[5]["animal"]) == "unicorn", "a player joins as her")
	room.set_animal(5, "tiger")
	room.set_animal(5, "unicorn")
	check(String(room.players[5]["animal"]) == "unicorn", "and can switch to her")
	var picked := {}
	for round_no in 40:
		while room.add_bot() == "":
			pass
		for id: int in room.players:
			if room.is_bot(id):
				picked[String(room.players[id]["animal"])] = true
		while room.remove_bot() == "":
			pass
	check(not picked.has("unicorn") and picked.size() >= 8, "bots picked %d animals, never her" % picked.size())
	room.set_training("still")
	var dummy := ""
	for id: int in room.players:
		if room.is_bot(id):
			dummy = String(room.players[id]["animal"])
	check(dummy == Rules.TRAINING_DUMMY_ANIMAL and not Rules.is_secret(dummy), "Training's dummy is never her")
	var match_room := Room.new("TES2")
	match_room.twists = false
	match_room.add_player(5, "Ana", "unicorn")
	match_room.add_player(6, "Bo", "unicorn")
	match_room.start_match()
	check((match_room.sim.fighters[5] as Fighter).animal == "unicorn" and (match_room.sim.fighters[6] as Fighter).animal == "unicorn",
		"two of her can fight in a match")
	done()


## A Horn Beam duel: Princess Sparkle at the origin aiming -Z, a target of the
## given animal at `at`. Steps until the tick before her beam fires.
func beam_duel(target: String, at: Vector3) -> RoundSim:
	var sim := duel("unicorn", target, Vector3.ZERO, at)
	(sim.fighters[1] as Fighter).facing = Vector2(0, -1)
	(sim.fighters[2] as Fighter).facing = Vector2(0, 1)
	use_sig(sim)
	var u: Fighter = sim.fighters[1]
	while u.state_time + Rules.DT < float(Rules.signature("unicorn")["windup"]) - 0.0001:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	return sim


## How many Horn Beam pulses struck fighter `to` this tick.
func beam_hits(sim: RoundSim, to: int) -> int:
	var n := 0
	for ev: Dictionary in sim.events:
		if String(ev["t"]) == "hit" and int(ev["to"]) == to and bool(ev.get("beam", false)):
			n += 1
	return n


func test_sig_unicorn_horn_beam_pushes_steadily() -> void:
	print("signature: Princess Sparkle's Horn Beam pushes everyone in it steadily away, pulse after pulse")
	var sim := beam_duel("tiger", Vector3(0, 0, -3))
	var u: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	var s := Rules.signature("unicorn")
	check(not u.is_beaming() and t.state == Fighter.State.NORMAL and t.balance == Rules.BALANCE_MAX,
		"rearing up (the Telegraph) touches nobody")
	var hits := 0
	var top := 0.0
	var beamed := 0
	for i in int(float(s["beam_time"]) * Rules.TICK_RATE) + 2:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
		hits += beam_hits(sim, 2)
		top = maxf(top, t.pos.y)
		beamed += int(u.is_beaming())
	var pulses := int(round(float(s["beam_time"]) / float(s["pulse_every"])))
	check(beamed == int(round(float(s["beam_time"]) * Rules.TICK_RATE)), "the beam lasts %d ticks" % beamed)
	check(hits == pulses, "struck by every pulse: %d of %d" % [hits, pulses])
	run(sim, 30)
	check(t.pos.z < -5.5, "pushed well away from her, along the beam (z %.2f)" % t.pos.z)
	check(absf(t.pos.x) < 0.01 and top < 0.05, "straight along it, kept low (x %.2f, top %.2f)" % [t.pos.x, top])
	check(t.balance < Rules.BALANCE_MAX and t.balance > Rules.BALANCE_MAX - Rules.DRAIN_MAX,
		"and loses a little Balance, less than a full Swing (%.0f)" % t.balance)
	check(flat(u.pos).length() < 0.01, "she stood her ground")
	var beside := beam_duel("tiger", Vector3(2.0, 0, -3))
	run(beside, 40)
	check((beside.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "a fighter beside the lane is untouched")
	var far := beam_duel("tiger", Vector3(0, 0, -(float(s["range"]) + 1.5)))
	run(far, 40)
	check((far.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "and one past its reach too")
	done()


func test_sig_unicorn_horn_beam_steers_a_little() -> void:
	print("signature: Horn Beam turns toward the aim, but only a little at a time")
	var sim := beam_duel("tiger", Vector3(6, 0, 6))
	var u: Fighter = sim.fighters[1]
	var turn := float(Rules.signature("unicorn")["turn"])
	for i in 6:
		sim.step({1: frame(Vector2.ZERO, Vector2(1, 0))})
	var turned := rad_to_deg(Vector2(0, -1).angle_to(u.facing))
	check(u.is_beaming() and is_equal_approx(turned, turn * 6.0 * Rules.DT),
		"6 ticks aiming 90 degrees off turn it %.1f degrees" % turned)
	done()


func test_sig_unicorn_horn_beam_is_parried() -> void:
	print("signature: a Parry turns the Horn Beam back on her and ends it")
	var sim := beam_duel("tiger", Vector3(0, 0, -3))
	var u: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1)), 2: frame(Vector2.ZERO, Vector2(0, 1), false, false, true)})
	var parried := false
	for ev: Dictionary in sim.events:
		parried = parried or (String(ev["t"]) == "parry" and int(ev["by"]) == 2)
	check(parried, "the tiger parries the first pulse")
	check(u.state == Fighter.State.KNOCKBACK and u.vel.z > 0.0 and not u.is_beaming(),
		"she is thrown back the way she faced and the beam is over")
	check(t.balance == Rules.BALANCE_MAX and t.state != Fighter.State.KNOCKBACK, "the tiger is not pushed")
	done()


func test_sig_unicorn_horn_beam_passes_a_dodge() -> void:
	print("signature: a Dodge lets the Horn Beam's pulse pass")
	var sim := beam_duel("tiger", Vector3(0, 0, -3))
	var t: Fighter = sim.fighters[2]
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1)), 2: frame(Vector2(1, 0), Vector2.ZERO, false, true)})
	check(t.state == Fighter.State.DODGE and beam_hits(sim, 2) == 0 and t.balance == Rules.BALANCE_MAX,
		"dodging, the tiger is not struck by the first pulse")
	done()


func test_sig_unicorn_horn_beam_armor() -> void:
	print("signature: Horn Beam has Armor while she rears up; the beam itself is open, and Armor in its lane holds")
	var u := sig_fighter("unicorn", 0.3)
	check(u.is_armored() and not u.is_beaming(), "rearing up past the start-up: armored")
	u.apply_hit(Vector2(1, 0), 0.6, 1.0)
	check(u.state == Fighter.State.SIGNATURE and u.balance < Rules.BALANCE_MAX, "a strike drains her, the move goes on")
	var open := sig_fighter("unicorn", float(Rules.signature("unicorn")["windup"]) + 0.2)
	check(open.is_beaming() and not open.is_armored(), "beaming: no Armor")
	open.apply_hit(Vector2(1, 0), 0.6, 1.0)
	check(open.state == Fighter.State.KNOCKBACK and not open.is_beaming(), "struck while beaming, the beam stops")
	# An armored Iron Wall Charge down the lane loses Balance but is not pushed:
	# the rhino starts it so that it is past its start-up as the beam fires.
	var sim := duel("unicorn", "rhino", Vector3.ZERO, Vector3(0, 0, -2))
	var r: Fighter = sim.fighters[2]
	var ahead := Vector2(0, -1)
	use_sig(sim)
	var rhino_at := float(Rules.signature("unicorn")["windup"]) - Rules.SIG_IFRAMES - 2.0 * Rules.DT
	var started := false
	var pulsed := false
	for i in 30:
		var go := not started and (sim.fighters[1] as Fighter).state_time >= rhino_at
		started = started or go
		sim.step({1: frame(Vector2.ZERO, ahead), 2: frame(Vector2.ZERO, ahead, false, false, false, go)})
		if beam_hits(sim, 2) > 0:
			pulsed = true
			break
	check(pulsed and r.state == Fighter.State.SIGNATURE and r.balance < Rules.BALANCE_MAX and r.vel.z < -1.0,
		"the armored rhino takes the drain and charges on (balance %.0f, vel z %.1f)" % [r.balance, r.vel.z])
	done()


func test_sig_unicorn_horn_beam_spares_teammates() -> void:
	print("signature: Horn Beam passes through a teammate")
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "unicorn", "team": 0}, {"id": 2, "animal": "tiger", "team": 0},
		{"id": 3, "animal": "tiger", "team": 1}])
	(sim.fighters[1] as Fighter).pos = Vector3.ZERO
	(sim.fighters[2] as Fighter).pos = Vector3(0, 0, -2)
	(sim.fighters[3] as Fighter).pos = Vector3(0, 0, -4)
	sim.phase = RoundSim.Phase.FIGHT
	use_sig(sim)
	run(sim, 45, Vector2.ZERO, Vector2(0, -1))
	check((sim.fighters[2] as Fighter).balance == Rules.BALANCE_MAX, "the teammate in front is untouched")
	check((sim.fighters[3] as Fighter).balance < Rules.BALANCE_MAX, "the opponent behind it is pushed")
	done()


func test_sig_unicorn_horn_beam_smashes() -> void:
	print("signature: a Horn Beam pulse on a fighter at zero Balance is a Smash")
	var sim := beam_duel("tiger", Vector3(0, 0, -3))
	var t: Fighter = sim.fighters[2]
	t.balance = 0.0
	t.since_hit = 0.0
	sim.step({1: frame(Vector2.ZERO, Vector2(0, -1))})
	var smash := false
	for ev: Dictionary in sim.events:
		smash = smash or (String(ev["t"]) == "hit" and int(ev["to"]) == 2 and bool(ev["smash"]))
	check(smash and t.vel.y > 1.0 and t.vel.z < -3.0, "launched up and away (vel %s)" % str(t.vel))
	done()


func test_combo_unicorn_dashes_through_and_turns_them_round() -> void:
	print("combo: Princess Sparkle pokes twice, then dashes through and ends behind, launching them back the way she came")
	var sim := duel("unicorn", "tiger", Vector3.ZERO, Vector3(0, 0, -1.2))
	var u: Fighter = sim.fighters[1]
	var t: Fighter = sim.fighters[2]
	var hits: Array = []
	var vz := 0.0
	var ghost := false
	for k in 24 + 30:
		sim.step({1: frame(Vector2.ZERO, Vector2(0, -1), k < 24 and k % 8 < 2)})
		ghost = ghost or u.is_ghost()
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == "hit" and int(ev["to"]) == 2:
				hits.append(int(ev.get("combo", 0)))
				if int(ev.get("combo", 0)) == 3:
					vz = t.vel.z
	check(hits == [1, 2, 3], "two pokes and the dash land: %s" % str(hits))
	check(ghost, "she slips through (no sumo shove) as she dashes")
	check(u.pos.z < t.pos.z - 0.5, "she ends up behind the tiger (her z %.2f, his %.2f)" % [u.pos.z, t.pos.z])
	check(vz > 2.0, "the tiger is launched back toward where she came from (vz %.1f)" % vz)
	done()
