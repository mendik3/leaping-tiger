# Rules review: Golf-Fu strikers (builder B)

Scope: `git diff main...HEAD` in this worktree (head 37441b7). Checked against CLAUDE.md, GLOSSARY.md and docs/adr (mainly ADR 0011).
I did not run test_rules.gd or smoke because the caller said they are being run separately.

## Verdict

No ADR 0011 break in the simulation:
- Every family keeps its state in plain script variables. temple_bells' RNG is a seeded `RandomNumberGenerator`, which SimState saves by seed and state.
- No family uses a clock, `randf` or a Node.
- Ball and fighter loops go in sorted or `sim.fighters` order.
- Strikes, launches and Parries run in `round_step` (RoundSim), never in `Fighter.step`.
- The events these hooks read (`projectile_impact`) are cleared each tick in `round_sim.gd:177`, so a resimulated tick sees the same ones.
- The bot hooks write no simulation state.
- The statics in mook_jongs are read only by bot hooks, and bots think only on the Host (`room.gd:482`, inputs relayed). They cannot desync peers.
- The new suites are found automatically, and `test_determinism_every_gimmick_test_hole` covers the six test holes.
- No glossary violations, and no untyped declarations found.

There is one must-fix: a snapshot regression. There is also one core-bot change the caller asked the strikers not to make.

## Must-fix

1. **`scripts/shared/hazards/golf_fu/gimmicks/mook_jongs.gd:680`: `to_array()` is missing.**
   - `apply_array` expects `[angle0, turned, spin]`, but the class has no `to_array`, so the base `[]` is sent. `to_array` was present in adbfb8a and lost from 0a09b08 on.
   - The client's `_hazard` is built from the snapshot (`client.gd:827` `apply_array(data["hz"])`). The view draws only from `own.angle()` (`arena_views/golf_fu/mook_jongs.gd:80`).
   - Failure:
     - A player Parries lone dummy A, and the sim turns it round (`spin = -spin`, new `angle0` and `turned`).
     - On every screen the arms keep turning the old way from angle 0.
     - Players are struck by arms drawn somewhere else.
     - The "reversal" FX plays but the dummy visibly does not reverse.
   - No test round-trips this family's snapshot.
   - Fix: restore `func to_array() -> Array: return [angle0.duplicate(), turned.duplicate(), spin.duplicate()]`, and add a check that `apply_array(to_array())` on a fresh instance gives the same `angle()` after a Parry.

2. **`scripts/shared/bot_brain.gd:3174-3177`: a generic charge rework.**
   - Every family's `"charge"` answer now goes through `_golf_swing_charge`. This changes builder A's families:
     - `lacquer.gd:45`: `charge * GOLF_FU_LACQUER_BOT_PACE` is now raised to the Combo-tap floor.
     - `rice.gd:89`, `ponds.gd:95` and `cup_track.gd:93` are clamped and moved out of the projectile window.
   - This is the shared shot/charge logic the caller said the strikers must not touch, and main is reworking it now.
   - Failure: a lacquer putt that builder A tuned soft is played harder than A planned. It runs past the cup, and the conflict lands in main's rework.
   - Fix: revert this hunk and have each striker family return a charge that is already legal. They already call `GolfFuStrike.legal_charge`, so the clamp in BotBrain is redundant for them.

## Should-fix

3. **`bot_brain.gd:3153-3158`: the unstick Dodge is gated on `on_floor`.**
   - This is also a core-bot change, outside shot logic. It is sensible, but it touches the code main is reworking.
   - Land it with main's rework, or flag it to that author, so it isn't lost in the merge.

4. **`bot_brain.gd:3012-3019`, `golf_fu.gd` `bot_target`/`bot_swing`, `gimmick.gd:247-264`: two new bot hooks.**
   - The builder already asks for a decision on keeping or folding these.
   - They also change `goal` and add `putt_at` inside `_golf_fu`, which main's shooting rework will rewrite. Expect a conflict there.
   - Decide this with the main author before merging.

5. **`mook_jongs.gd:261-268`: statics as bot memory and caches.**
   - Not a desync (Host-only), but "statics used as caches must not change results" does not hold:
     - **`_waits`** is per-bot memory, not a cache. It is keyed by fighter id, shared across every BotBrain and Match in the process, and kept between Matches. Two Rooms in one process (tests, trailer takes) share it. It belongs in `BotBrain`, like `_golf_hold_still`.
     - **`_slots`** is quantised to 0.1 s slots and filled by whichever exact time first lands in a slot. The answer depends on history, so bot play is not reproducible run to run in one process.
     - **`_paths`** keys omit time-varying drag. `tide.gd:262-271` `ball_drag`/`ball_drag_mult` depend on `course.clock`, so on a hole with tide and dummies the cached roll is stale.
   - Fix: move `_waits` into BotBrain. Then either key the caches on everything they read, or compute exactly and keep only the per-shot path (`_path`).

6. **`golf_fu.gd` `bot_shot` with lacquer: the families judge different paces.**
   - Each family judges the shot with the original charge, and the first `"charge"` given wins.
   - On new_bamboo_bend, lacquer (78-101.5) overlaps the gauntlet (91-99). It is now active on main.
   - Lacquer may answer with its own charge. The dummies have then cleared a pace the bot never plays, or their adjusted pace is overridden by an earlier family.
   - REPORT.md's "does nothing until A's lacquer family lands" is stale now that main has lacquer.
   - Fix: test bot play on new_bamboo_bend with both families active (the gauntlet test emulates drag; that is not the real hook order).

7. **`strike.gd:64-101`: duplicated core numbers.**
   - `shot_speed`, `shot_delay` and `legal_charge` re-derive core GongBall and BotBrain physics (`PROP_KICK_*`, `COMBO_TAP_TIME`, `PROJECTILE_WINDOW`).
   - When main reworks shooting, these silently drift and the dummies' timing goes wrong.
   - At least add a test asserting `GolfFuStrike.shot_speed` matches a real struck ball's speed for a few animals and charges. Better, share one helper with BotBrain.

8. **`abacus.gd:418-424`: `_charge` has its own projectile-window dodge.**
   - It uses the hand-rolled numbers `0.25`, `0.95`, `0.15` and `0.17`, and its result goes straight to `_golf_press` through `bot_swing`, so nothing makes it legal.
   - For an animal with a long `charge_time`, `PROJECTILE_CHARGE + 0.17` can still fall inside the projectile window, and the bot throws a projectile instead of playing the ball.
   - Fix: use `GolfFuStrike.legal_charge`.

9. **Inline numbers (Tunables rule).**
   - Simulation rules first:
     - `mook_jongs.gd:144`: post height `1.8`.
     - `mook_jongs.gd:223`: strike direction blend `out * 0.5`.
     - `temple_bells.gd:78`: `f.pos.y > 2.0`.
     - `water_wheels.gd:105`: ball height `shot.pos.y > 1.0`.
     - `abacus.gd:157`: projectile room `+ 0.5`.
   - Bot steering:
     - `abacus.gd`: `14.0` look-ahead and `0.15` margins.
     - `gong_gates.gd:258`: stand `0.6`.
     - `taiko_drums.gd:237-239`: `5.0` and `6.0`.
     - `mook_jongs.gd:300`: `6.0` s horizon.
     - `water_wheels.gd`: `0.1` steps, `4.0` s and `1.5` s.
     - `GOLF_FU_GAUNTLET_RELEASE` in rules.gd is 0.85 while REPORT.md says 0.45. Make the report match.

10. **Tests: no save and restore after state changes.**
    - No suite saves and restores mid-state: a bell's RNG after a BOOM, a turned lone dummy, an open gate, moved beads, a thrown fighter on `thrown` or `on_skin`.
    - The 900-tick gimmick test-hole rollback run probably never reaches most of these.
    - Add one SimState capture/restore check per family after its state changes. This would also have caught item 1 if it ran through the network form.

11. **Smaller:**
    - `gong_gates.gd:150-155`: `projectile_impact` has no `"by"` (`round_sim.gd:463`), so a projectile strike is always credited to -1. Presentation only.
    - `temple_bells.gd:53`: it is seeded from `hash([arena_id, ids])`, so every Round on the same hole with the same fighters jolts the same ways. That is deterministic and allowed, but seeding from the Round's own seed would vary it.
    - `taiko_drums.gd:119-123`: a thrown fighter whose flat speed is changed by more than `GOLF_FU_DRUM_STRUCK` by anything (a wall, a Hedge) is unsanctioned and can then take a skip Ring-out on landing. The docstring already notes Hedges. Make sure no real hole's beat line crosses a wall.
    - `strike.gd`: it never relies on `keeps_smashed`; a Smash sets `smash_out`. It will be consistent with main's "every Smash in Golf-Fu is a Ring-out". The mook_jongs Smash test (line 265) checks only `smash_out` and KNOCKBACK, not that the fighter stays in, so it should survive that change.
