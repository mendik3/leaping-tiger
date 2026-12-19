# Golf-Fu client features (step 9, minus gimmick views), after the Fable review

Branch: worktree-agent-a61ba6f32f2227ed8 (main merged in). Not merged to main.

## Built
- **Off-screen ball arrow**: `scripts/client/golf_fu_hud/golf_fu_ball_arrow.gd`.
  - Own ball only, built to spec item 8 (48 px inset at 1080p, 0.25 s each way, emblem badge, "N m", mirrored to the bottom edge when behind the camera, pulse after a relocation).
  - Hidden outside FIGHT, during the flyover and once the ball is holed.
  - Drawn on top of the other HUD pieces (z_index 10).
- **"Your ball went HERE"**: `scripts/client/golf_fu_fx/ball_moved_fx.gd`, fed by `scripts/client/golf_fu_hud/golf_fu_ball_watch.gd`.
  - It acts on confirmed events only: `golf_fu_dunk` and `golf_fu_return`, both in `RollbackSession.CONFIRMED_ONLY`.
  - The predicted "jump" catch-all is gone. Predicted positions are used only for where the ball was last seen on the floor.
- **For builder A (trap lanterns, mouth, boats)**: a gimmick that moves a ball needs two things.
  1. Its event carries `"reloc": true, "id", "x", "z"` (and optionally `"fx", "fz"`).
  2. Its event type is added to `CONFIRMED_ONLY` in `scripts/shared/rollback_session.gd`.
  - A `reloc` event of any other type is ignored, with a warning.
- **Hole map**: `scripts/client/golf_fu_hud/golf_fu_hole_map.gd`, bottom-left, winding holes only.
  - The fixed shape is mapped and drawn once per hole.
  - Only the child marks layer redraws each frame.
- **Flyover and ball framing**: in `client.gd` `_place_camera`, `_flyover_u`, `_frame_ball`.
- **Hole picker**: each item keeps its hole id (`golf_fu_hud/golf_fu_hole_picks.gd`).
  - A `--test-holes` run lists every test hole.
  - Titles are distinct, and a test hole is marked "(test)".
- **Front-runner lantern**: bigger, higher and brighter (`front_runner_lantern.gd`).
- **Debug flags** (both need `OS.is_debug_build()`):
  - `--golf-hud-demo`: the own fighter wears the lantern from 6 s.
  - `--golf-hud-test`: a scripted own golfer on Proving Ground (see below).

## Tests
- `tests/hazards/test_golf_fu_hud.gd` (run by test_rules): the picker, the arrow's edge maths, and the watch. The watch tests cover confirmed-only, a predicted jump ignored, a quick second Dunk, and an unlisted reloc type ignored.
- `tests/client/test_golf_fu_hud_look.gd` (renamed; needs `--fixed-fps 60`).
- **New** `tests/client/golf_fu_hud_live.sh`: runs the look test, then a real hosted Proving Ground match.
  - The scripted golfer putts into the gap between the Plank and the Bridge. This is a real Dunk, and the HERE moment comes from the confirmed `golf_fu_return`.
  - It then putts back up the Leg and stands still: the arrow shows at about 28 m.
  - PASS headless. `SHOTS=DIR` runs it in one off-screen window.
- `tests/client/test_golf_fu_fx.gd` does not parse (`gong_wall()`, `pachinko_board()` argument counts). This comes from other branches, not this one.

## Screenshots (one off-screen 640x360 run: SHOTS=build/shots4)
- `build/shots4/leapingtiger_golf_fu_arrow_1.png`: the arrow on the left edge, "29 m", tiger emblem; the map bottom-left.
- `build/shots4/leapingtiger_golf_fu_here_1.png`: the HERE column and arrow after the real Dunk; the real Front-runner lantern over Tig.
- Earlier: `build/shots3/leapingtiger_golf_fu_here_2.png` (enlarged lantern), `build/shots3/leapingtiger_golf_fu_fly_2_1.png` (flyover at the cup).

## Left open
- The spec's relocation counter in the snapshot. It needs the sim, so it is outside this client-only work. Events stand in for it.
- The arrow can blink once for a ball rolling toward the camera at about 10-17 m (ball framing ramps); seen in review, not fixed.
