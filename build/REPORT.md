# Builder B: Golf-Fu strikers

Branch `worktree-agent-adbd2c3f30ca45b25` (= golf-fu/strikers). main (ball surfaces, HUD, moving floors) is merged in. Not merged into main.

## Resumed session (2026-12-20)

### Gauntlet slack (item 1)
- `GOLF_FU_GAUNTLET_OPEN` is 2 s (was 1.6 s).
- The ball cue `GOLF_FU_GAUNTLET_RELEASE` is now **0.1 s** before the DONG.
  - The 0.45 s from round 3 was tuned on a flat stand-in for lacquer.
  - On the real hole, the 0.6 m rise before the gauntlet slows the ball, which moves the window.
- The bots' softest legal Swing (`GolfFuStrike.legal_charge`, which includes bot margins):
  - lights: charge 0.66-0.73, which is 10.7-11.2 m/s;
  - heavies and mediums: 8-8.1 m/s.
  - For lights, a charge below the projectile window is still mostly a Combo tap.
  - The spec's "charge 0.1-0.3 for everyone" was wrong.
  - Players can go softer, to about 7.5 m/s for most. That pace is clear only up to 0.1 s before the DONG, so it needs letting go about 0.3 s early.
  - For rabbit, frog and duck, the 0.66 is a float tie in `legal_charge`: a nudge to the tap time or the projectile window flips it to about 0.34.
- The test now runs on new_bamboo_bend with builder A's real lacquer, not the stand-in.
  - It covers 8-11.2 m/s in steps, plus each animal's exact softest speed, each let go 0.3 s early to 0.3 s late. All get through.
  - Let go 1.2 s late, the ball is batted.
- **The margin is tight.**
  - The mouse's 11.24 m/s has exactly 0.3 s on the early side, and 8 m/s has 0.35 s on the late side.
  - A longer opening barely helps: 2.2 s gave only +0.05 s.
  - main's shot rework may move this. The test `test_strike_speeds_match_a_real_swing` will catch speed drift.
- Clear release windows on Bamboo Bend, relative to the DONG:

  | Speed (m/s) | Clear window (s) |
  |---|---|
  | 8.0 | -1.25 to +0.25 |
  | 9.6 | -0.75 to +0.6 |
  | 10.7 | -0.5 to +0.8 |
  | 11.2 | -0.4 to +0.85 |

- Walkers beside the posts at 5.5 m/s get through if they reach dummy 1's sweep between 0.05-0.35 s before the DONG and 0.9-1.35 s after it. The spec is updated.
- **Decisions:**
  - The cue tick now lands 0.1 s before the DONG, so the two nearly coincide. It may be worth a listen.
  - Should player Swings under 8 m/s also fit? That would need a different design.

### Bots (item 2)
- Every animal holes out alone on every striker test hole and on new_bamboo_bend. The rabbit takes 27 s on test_mook_jongs.
- The slowest are on test_abacus, at up to 129 s of the 150 s budget (final run).
- With real lacquer, Bamboo Bend times rose to as much as 116 s.

### Merge (item 3)
- There were no text conflicts.
- Fixed: `GolfFu.bot_shot` dropped a family's `"still"` on a wait, so the dummies' stand-still wait never reached the bot.

### Rules-reviewer (`build/REVIEW_RULES.md`)
- Must-fixes, both done:
  - The dummies' `to_array()` was lost, so a Parry's reversal never reached the client. It is restored, with a test.
  - `bot_brain` no longer passes every family's charge through `_golf_swing_charge`. That had broken the lone duck on test_ponds.
    - The abacus now uses `GolfFuStrike.legal_charge`.
- Should-fixes:
  - Done:
    - The simulation's inline numbers are now in rules.gd.
    - A test checks that `GolfFuStrike.shot_speed` matches a real Swing.
  - Left:
    - The bot-steering numbers are still inline.
    - There is no per-family save and restore test.
    - The `_waits`/`_slots` statics are still statics.
    - The unstick-Dodge edge guard in bot_brain is kept, but it is core code that main's bot rework also touches. Expect a conflict there.
    - The gong gate's projectile strike has no `"by"`.

### Results
- `--import` is clean. test_rules: ALL TESTS PASSED (rerun after the band test). smoke.sh: PASS on 03be29d. The changes since then are tests, docs and comments only.

### Still open from before
- The `bot_target` and `bot_swing` hooks: keep them, or fold them in?
- The gate bridge rails.
- Ring-out return inside a sweep.
- Drum flights over Hedges.

# Earlier rounds

## Review fixes
1. **One strike a pass.**
   - The dummies' arms and the wheels' paddles stamp the re-strike timer on contact, whether or not the launch lands.
   - Armor and a rooted Lotus Dance now take one drain a pass.
   - Test: a dancing Crane held on an arm loses one strike's drain in 0.6 s.
2. **Bot cost** (4 bots, headless debug build, `build/perf.gd`):

   | Hole | Average (ms) | Worst (ms) | Reviewer measured (ms) |
   |---|---|---|---|
   | new_bamboo_bend | 1.03 | 6.5 (no tick over 16 ms) | 13.6 avg, 135 worst |
   | test_mook_jongs | 0.88 | 6.2 | |
   | proving_ground | 0.65 | | |
   | other family holes | 0.36-0.55 | | |

   How:
   - Shot timing is cached per release slot (40 per 4 s turn) in a static, not in Round state.
   - The rolled path is worked out once per shot.
   - Dummies far from a line or walk are skipped.
   - Walk checks step 0.1 s.
3. **Bot API.**
   - main's set is kept as it is: `bot_keep_off`, `bot_goal` (walk) and `bot_shot` (wait/aim/charge).
   - Every family now uses it; there is no `bot_walk`, `bot_hold_shot` or `bot_walk_to`.
   - Two extra hooks are needed for what main's set cannot say:
     - `bot_target(course, ball, goal)`: where to play the ball.
     - `bot_swing(course, id, at)`: a Swing at a gong or an abacus bead.
   - Builder A's latest tip (394c39a) dropped its three-argument `bot_goal` and has no play-target hook. **Decision needed:** keep these two hooks, or fold them.
   - Families read a fighter's stats by id through `GolfFuStrike` helpers and a per-family `animals` record.
   - A family's bot_shot may answer `{"wait": true, "still": true}`. The bot then waits standing still by its ball instead of shuffling, which tripped the unstick Dodge off edges. The dummies ask for this only when the stand spot is clear of every sweep. It is opt-in, so other families' waits (the courtyard's) are unchanged.
   - Fixes:
     - A wait survives short breaks (under GOLF_FU_BOT_STRIKER_GO); before, it could hold a putt forever.
     - A putt is never turned into a Swing that would run over the cup.
     - The beside-dummy target only takes a side with floor behind the ball.
4. **The gauntlet cue.**
   - A pace mark is drawn 11 m before the first dummy (`GOLF_FU_GAUNTLET_MARK`).
   - It lights, with a soft tick, `GOLF_FU_GAUNTLET_RELEASE` 0.7 s before the DONG.
   - Measured with lacquer stood in (drag x0.25), releasing from the mark on the cue:
     - 6.5-8 m/s gets through.
   - Widened, round 3: the arms are up `GOLF_FU_GAUNTLET_OPEN` 2 s (was 1.6). The cue moved to 0.45 s, and later to 0.1 s (see above).
     - Every soft Swing (6.5-8 m/s) let go up to 0.3 s early or late gets through. Tested.
     - The spec's numbers were updated to match.
   - A's lacquer is `[[s from, s to]]` at 0.25 drag, which matches what the test emulates.
     - On the DONG itself, the ball is batted.
   - Walkers still go in on the DONG.
   - new_bamboo_bend now has `"lacquer": [[78.0, 101.5]]` (builder A's key). It does nothing until A's lacquer family lands.

## Should-fixes
- Gauntlet neighbours mesh. The phase is measured from the path heading with offset 0, and the arms never cross (tested).
- An arm's back, moving away, is a plain solid (`GolfFuStrike.closing`, tested).
- A drum-thrown fighter who is struck loses the sanction (new core call `GolfFu.unsanction_flight`, tested).
- The gong rests `GOLF_FU_GATE_REST` 1.5 s after a slam, so it can't be held open (tested).
- A bead stops short of a fighter standing in an end gap (tested).
- Arms drop over 0.35 s (was 0.15).
- Water wheels take balls in sorted order, and the abacus copies events before shoving.

## Changes to shared files
- `gimmick.gd`: `bot_target`, `bot_swing`.
- `golf_fu.gd`: forwarders for both, plus `unsanction_flight`.
- `bot_brain.gd`:
  - Calls `bot_target` (a moved goal near the cup is putted like the cup) and `bot_swing`.
  - A family's `"charge"` passes through `_golf_swing_charge`.
  - Honours the `"still"` key on a wait.
- `docs/golf-fu-engine.md`: the two hooks and the helpers.

## Bots
- Bot tests now run all 13 animals on every striker hole, and on new_bamboo_bend, within 150 s.
  - Every animal holes out on every one of them.
  - The slowest are the duck, frog and rabbit on the abacus, at about 134 s.
- Fixes, round 3:
  - A tap stays a tap: the dummies only make it wait. Turning it into a Swing ran the rabbit's ball over the cup.
  - The unstick Dodge in `bot_brain.gd` is never taken off the edge. It was throwing heavies off beside their ball.
- Floor test (mouse, tiger, elephant, raw frames, never off): 112, 58 and 69 s.
- The six family suites pass.

## Tests
- Full test_rules: ALL TESTS PASSED.

## Not done
- The gate bridge still has rails (the spec says railless).
- Ring-out return spot inside a sweep (needs a core hook).
- Drum flights over Hedges.
- Rivals check for riding a drum.
- Not looked at in a real window.

## Play
`godot --path . -- --mode golf_fu --hole new_bamboo_bend --test-holes`, then Play, Host, Start.
