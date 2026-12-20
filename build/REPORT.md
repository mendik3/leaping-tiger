# Builder B: Golf-Fu strikers (after Fable review)

Branch `worktree-agent-adbd2c3f30ca45b25`. main is merged in (builder C's bot API). Not merged to main.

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
   - Widened, round 3: the arms are up `GOLF_FU_GAUNTLET_OPEN` 2 s (was 1.6), and the cue moved to `GOLF_FU_GAUNTLET_RELEASE` 0.45 s before the DONG.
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
