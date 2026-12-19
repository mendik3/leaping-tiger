# Golf-Fu engine: modules and how to add a gimmick

For the builders of `docs/golf-fu-course.md`. Everything here runs in the rollback simulation (ADR 0011): read CLAUDE.md's determinism rules first.

## Where things live

`scripts/shared/hazards/golf_fu.gd` (`GolfFu`) is the Hazard. It keeps all state (balls, strokes, Dunks, footing, `gimmicks`), `begin()`, `round_step()`, the fighters' footing and return spot, and every Hazard hook. Its old static functions (`GolfFu.path_point`, `width_at`, `terrain_at`, ...) stay as forwarders, so old callers work; new code may call the modules directly.

The modules in `scripts/shared/hazards/golf_fu/` are static and keep no state:

| File | Class | What |
|------|-------|------|
| `path.gd` | `GolfFuPath` | `course(id)` resolves a hole's Rules entry once; the centreline (`path_nearest`, `path_at`, `path_point`, `path_coords`), widths (`widths` per waypoint or `stations` by s), heights, `open` rails |
| `floor.gd` | `GolfFuFloor` | the floor interface: the band OR any floor piece. `room`, `region`, `height`, `slope`, `progress`, `footing_spot`, `railed_at` |
| `walls.gd` | `GolfFuWalls` | edge walls (`walls`), free wall segments (`along.segments`), `hold()` for fighters, `hedges_needed()` |
| `solids.gd` | `GolfFuSolids` | the solids registry: `[a, radius, top, velocity, b]` capsules (`disc()`, `segment()`), `push_out`, `blocks_line` |
| `furniture.gd` | `GolfFuFurniture` | Bumpers, Risers, Sliders, sand, mounds, lost-ball zones |
| `ball.gd` | `GolfFuBall` | a ball's roll, rails, the cup, `dunk` and the wait after it |
| `sight.gd` | `GolfFuSight` | bots' sight lines (`clear_line`, `sight_ahead`, risky lines) |
| `gimmick.gd` | `GolfFuGimmick` | the base class of a gimmick family: every hook, doing nothing |
| `gimmicks.gd` | `GolfFuGimmicks` | finds a hole's families by file name |
| `gimmicks/bridges.gd` | `GolfFuBridges` | the first family: Bridges and Planks |

The client draws walls and floor pieces in `scripts/client/arena_views/golf_fu_floor_view.gd`. The rest of the hole's look is in `arena_views/golf_fu.gd`.

## Adding a gimmick family

1. Pick the hole data key it owns, for example `lanterns`. Put it at the top level of a hole's entry, or in its `along`.
2. Create `scripts/shared/hazards/golf_fu/gimmicks/<key>.gd` with `class_name GolfFu<Name>` and `extends GolfFuGimmick`. No list needs editing: any hole with that key gets one instance, kept in `GolfFu.gimmicks` and saved by rollback with the hole. Run `godot --headless --import`.
3. Override only the hooks you need. Each one is handed the `GolfFu` (`course`) and, where it applies, the `RoundSim`:
   - `resolve(spec)`: once per hole. Turn your data into (x, z) with `GolfFuPath.path_point` and store it in the spec. Add floor pieces to `spec["floors"]` with `GolfFuFloor.strip`. Keep nothing on the instance.
   - `setup(course, sim)`: the Round begins. Initialise your state.
   - `round_step(course, sim)`: every tick, before the balls roll. Use it for timers, launches, drains and anything that involves two fighters. Send events as `sim.events.append({"t": "golf_fu_<key>_<what>", ...})`.
   - `ball_step(course, sim, id, shot) -> bool`: you moved the ball yourself (a ride), so the normal roll is skipped.
   - `after_roll(course, sim, id, shot)`: teleports, kicks, your own Dunks (`course.dunk(sim, id, shot, sinking)`).
   - `ball_drag(course, at)`: extra rolling drag.
   - `solids(course, t, out)`: append `GolfFuSolids.disc` or `segment` entries. Fighters, Swings and balls then all collide with them.
   - `fighter_drift`, `move_mult`, `friction_mult`: movement hooks run inside `Fighter.step`. They must be pure functions of the hole's state and `course.clock`.
   - `piece_open(course, piece, at)`, `piece_lift(course, piece, t)`: your own floor pieces change (a gone tile, a tilted deck). The floor, rails, heights and progress follow on their own.
   - `to_array()`, `apply_array(view)`: what the client's view needs. The hole's snapshot carries it after the balls.
   - `leave(id)`: a fighter left the Round.
4. State rules:
   - Use plain script variables only: numbers, vectors, Arrays, and Dictionaries built in a fixed order.
   - Keep no reference to the `GolfFu`, `RoundSim` or a `Fighter`.
   - Take time from `sim.fight_time` or `course.clock`. Take randomness only from a generator seeded from the Round and kept on the instance.
   - Put every number in `rules.gd` as `GOLF_FU_<FAMILY>_...`.
5. Tests go in `tests/hazards/test_golf_fu_<key>.gd`. Add your family to a hole that the rollback test (`tests/net/test_rollback.gd`) runs.
6. For the look, add a builder next to `golf_fu_floor_view.gd` and call it from `arena_views/golf_fu.gd`'s `build()`. Handle your events in its `on_event()`.

## The floor interface

- The floor is the band (within the half-width of the centreline) OR a floor piece. A piece is a straight strip from `a` to `b`, with both ends on the centreline, as `GolfFuFloor.strip` builds it.
- Where a piece overlaps the band, the band wins.
- Over the void a piece's height runs straight between its ends' heights, plus `piece_lift`.
- Progress runs evenly from `s_a` to `s_b` along a piece. `GolfFu.progress(at)` is the one to use for the Front-runner and the leg-jump guard.
- A piece with `footing: false` (every Bridge) never becomes a fighter's footing:
  - A fighter rung out from it comes back at the end it stepped on from.
  - A ball struck from it comes back to its nearer end after a Dunk.
- Rails: a ball leaving the floor is pushed back across whichever part it is most on (the band or a piece), if that edge has a rail or a wall. A railless piece or an `open` stretch lets it fall, and it is Dunked.
- Pass `course` for the live floor. Pass `null` for the fixed shape, as the view meshes and bots' sight lines do.

## Walls

- `walls: [[s from, s to, side, kind]]` are edge walls: Hedges, the gauntlet's bamboo walls, balustrades.
- A wall is full height. `GolfFuWalls.hold()` keeps a fighter on its own side at any height, from inside or from the void. It works for anything moving less than half of `GOLF_FU_WALL_DEPTH` plus a radius per tick, which is beyond `KNOCKBACK_SPEED_MAX`.
- Walls keep balls in like rails, even on an `open` stretch.
- Wall segments (`along.segments`) are solids, not edge walls: like a Bumper they stop fighters near the ground only, by where they are, so give one a half-thickness of about 0.5 m or more. The courtyard ring needs either that or a hold like `GolfFuWalls.hold()`.
- `GolfFuWalls.hedges_needed(spec)` lists where a hole needs a Hedge, as the sketch script does. A hole's test should check that its `walls` cover that list.
- Not done yet (it belongs to the fighter rules): a Smashed fighter against a wall is flung again every time it lands, until it gets past the wall's end. This is open question 2 in the spec, and its fix is in `fighter.gd`'s `_fling_out`.

## Test holes

`Rules.GOLF_FU_TEST_COURSES`:
- `proving_ground` has tapers, `along` furniture, an open stretch, a pool, a railed Bridge, a Plank and a Hedge.
- `new_bamboo_bend` is Bamboo Bend rebuilt from the sketch's numbers (`stations`, tee and cup by s, the walled gauntlet), using today's obstacles as stand-ins for the dummies.

Play either with `--test-holes` and `--hole ID`.
