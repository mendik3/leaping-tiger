# Golf-Fu engine: modules and how to add a gimmick

For the builders of `docs/golf-fu-course.md`. Everything in `scripts/shared/` runs in the rollback simulation (ADR 0011): read CLAUDE.md's determinism rules first.

**The rule for parallel work:** a gimmick family is a set of new files only. You should never need to edit `golf_fu.gd`, `ball.gd`, `solids.gd`, `floor.gd`, `rules.gd`'s hole lists, `test_rollback.gd`, `test_rules.gd` or the hole's view. Your tunables do go in `rules.gd`, as your own `GOLF_FU_<FAMILY>_...` block. If a hook you need is missing, ask for it rather than adding a special case in the core.

## Where things live

`scripts/shared/hazards/golf_fu.gd` (`GolfFu`) is the Hazard. It keeps all state (balls, strokes, Dunks, footing, `gimmicks`), `begin()`, `round_step()`, the fighters' footing and return spot, and every Hazard hook. Its old static functions (`GolfFu.path_point`, `width_at`, ...) stay as forwarders, so old callers work; new code may call the modules directly.

The modules in `scripts/shared/hazards/golf_fu/` are static and keep no state:

| File | Class | What |
|------|-------|------|
| `path.gd` | `GolfFuPath` | `course(id)` resolves a hole once (read-only from then on); the centreline, widths (`widths` or `stations`), heights, `open` rails |
| `floor.gd` | `GolfFuFloor` | the floor interface: the band OR any floor piece. `room`, `region`, `height`, `slope`, `progress`, `footing_spot`, `railed_at` |
| `walls.gd` | `GolfFuWalls` | edge walls (`walls`), wall segments (`along.segments`), `hold()`, `near()`, `hedges_needed()` |
| `solids.gd` | `GolfFuSolids` | the solids registry: `[a, radius, top, velocity, b, owner, tag, bounce]` capsules (`disc()`, `segment()`) |
| `furniture.gd` | `GolfFuFurniture` | Bumpers, Risers, Sliders, sand, mounds, lost-ball zones |
| `ball.gd` | `GolfFuBall` | a ball's roll, rails, the cup, `dunk` and the wait after it |
| `sight.gd` | `GolfFuSight` | bots' sight lines (`clear_line`, `sight_ahead`, risky lines) |
| `gimmick.gd` | `GolfFuGimmick` | the base class of a gimmick family: every hook, doing nothing, documented |
| `gimmicks.gd` | `GolfFuGimmicks` | finds a hole's families, and their test holes, by file name; `RESERVED` key names |
| `gimmicks/<key>.gd` | one per family | `bridges` (Bridges and Planks); `stairs` (Bell Temple's step edges and monks' chute); `pegs` (the pachinko board); builder B's strikers `mook_jongs` (wooden dummies and the gauntlet), `water_wheels`, `gong_gates`, `temple_bells`, `abacus` and `taiko_drums`, with `strike.gd` (`GolfFuStrike`, their shared Hazard strike and bot helpers); builder C's `see_saws`, `crumbling_tiles`, `winds`, `carry`, `courts` (the turning courtyard) and `tide` (shallows, boats, floating lanterns) |

Client side: `arena_views/golf_fu.gd` is the hole's view; `golf_fu_floor_view.gd` draws walls and has `build_deck()` for deck-like pieces; `arena_views/golf_fu/gimmick_view.gd` is the base of a family's look; `arena_views/golf_fu_props.gd` (`GolfFuProps`) and `scripts/client/golf_fu_fx/` (`GolfFuFx`) are the prop and effect kits.

## Adding a gimmick family: the files

For a family with data key `<key>` (say `lanterns`), all new files:

1. `scripts/shared/hazards/golf_fu/gimmicks/<key>.gd`: `class_name GolfFu<Name>`, `extends GolfFuGimmick`. Any hole with `<key>` (top level or in `along`) gets one instance, kept in `GolfFu.gimmicks` and saved by rollback. Run `godot --headless --import`.
2. Its test holes, in the same file: `static func test_holes() -> Dictionary` returning `{"test_<key>": {...hole entry using <key>...}}` (more ids may follow as `test_<key>_<more>`). They are found by name: `--test-holes --hole test_<key>` plays one, and `GolfFu.course("test_<key>")` works in tests.
3. `tests/hazards/test_golf_fu_<key>.gd`: your tests (found by folder). `GolfFuTestKit` (`tests/hazards/golf_fu/kit.gd`) has `round_on`, `put` and `rollback(t, hole, ticks, poke)`. Every family test hole automatically gets a rollback check (`test_determinism_every_gimmick_test_hole`) and a view build (`test_every_arena_view_builds`).
4. `scripts/client/arena_views/golf_fu/<key>.gd`: `extends GolfFuGimmickView`, with `build()`, `update(family, course, fight_time, delta)` and `on_event(ev)`. The hole's view makes it for any hole with your family.

The skeletons (`gong_gates`, `see_saws`, `crumbling_tiles`) are those four files with a plain deck: start from yours.

**Keys:** one family per data key, one key per file. A family that needs several kinds of data (the tide and its boats, lacquer and rice) uses one umbrella key holding them all (`"tide": {"levels": ..., "boats": ...}`), or two families. A family may read another family's resolved data (read-only) but never edits it. Never name a family after a key the engine reads (`GolfFuGimmicks.RESERVED`: `walls`, `open`, `sand`, `lost`, `sliders`, ...). A Bridge that does something is its own family with its own key and its own pieces, as the gate, see-saw and tiles are; `bridges` is only the fixed kinds.

## The hooks

Override only what you need (`gimmick.gd` documents each). Each is handed the `GolfFu` (`course`) and, where it applies, the `RoundSim`.

| Hook | When | For |
|------|------|-----|
| `test_holes()` (static) | lookup | your test holes |
| `resolve(spec)` | once per hole, throwaway instance | data into (x, z) (`GolfFuPath.path_point`), pieces into `spec["floors"]` (`GolfFuFloor.strip`); set `spec["void_edges"] = true` if your floor can open under a ball |
| `setup(course, sim)` | the Round begins | your state |
| `round_step(course, sim)` | every tick, before balls roll | timers, launches, drains, two fighters; a fighter touching your solid (find it here: `resolve_solid` runs in `Fighter.step` and cannot tell anyone); events `golf_fu_<key>_<what>` |
| `swept(course, sim, by, reach, half_arc_deg, width, cuts, skip)` | a Swing, Combo hit, Signature strike or Shockwave sweeps | return `{your index: true}` struck (a gong, a dummy's Parry, a bead) |
| (projectiles) | a projectile flies into a solid at least `GOLF_FU_BLOCK_HEIGHT` tall | it stops there with a `projectile_impact` event (x, z) this tick, before `round_step`: look for it in `sim.events` near your solid (the gong) |
| `struck(course, sim, id, shot)` | a fighter struck its own ball, before it rolls | rice (0.6x pace), the tee |
| `ball_step(course, sim, id, shot) -> bool` | before a ball rolls | you moved it yourself (a ride) |
| `ball_bumped(course, sim, id, shot, solid, speed)` | a ball bounced off your solid (its `owner` is your key) | gong walls, the gate's gong, beads |
| `rail_hit(course, sim, id, shot, out) -> bool` | a rail or wall is about to turn a ball back | false lets it over (a ball in flight, a gong rail) |
| `after_roll(course, sim, id, shot)` | after a ball rolled | teleports, kicks, your own Dunks (`course.dunk`) |
| `ball_drag(course, at)`, `ball_drag_mult(course, at)` | rolling | extra drag (may be negative), a multiplier on the felt's (lacquer 0.25); the total never goes below none |
| `cup_at(course, cup) -> Vector2` | everyone asking `course.cup()` | the moving cup (the roll, bots and `to_cup` follow; draw your own flag) |
| `solids(course, t, out)` | collisions | `GolfFuSolids.disc` / `segment` with `owner = key`, a `tag` and your own `bounce` |
| `fighter_drift`, `move_mult`, `friction_mult` | inside `Fighter.step` | pure functions of your state and `course.clock` |
| `walk_mult(course, id, pos)`, `sprint_ok(course, id, pos)` | inside `Fighter.step` (Hazard's per-fighter hooks) | **the** per-fighter surface API: anything that slows one fighter (a carried ball 0.75x, wading) or stops it sprinting; the course multiplies every family's `walk_mult` and needs every `sprint_ok` |
| `grip(course, id, pos)` | inside `Fighter.step` (Hazard's per-fighter hook) | how fast (m/s per second) the walk follows the stick: a skid on lacquer; 0 sure-footed; the surest positive grip wins |
| `ball_hidden(course, id)` | `course.is_lost(id)` | a ball riding inside something (a trap lantern, the dragon): it can't be struck; hide it in your view |
| `hold(course, at, y, radius)` | inside `Fighter.step` (`resolve_solid`, after the walls) | your own tall walls, held at any height (the courtyard ring) |
| `bot_keep_off`, `bot_goal`, `bot_shot` (and `bot_target`, `bot_swing`) | the Golf-Fu bot | the bot API, see "Bots" below |
| `piece_open(course, piece, at)`, `piece_lift(course, piece, t)` | the floor asks | a gone tile, a tilted deck; floor, rails, heights and progress follow |
| `to_array()`, `apply_array(view)` | snapshots | what your view needs |
| `leave(id)` | a fighter left | forget it |


## Bots

`BotBrain` plays every hole on its own (lines, stands, rescues); a family only
says where its gimmick changes that, through three hooks, and every family uses
these and nothing else (no family names in `bot_brain.gd`):

- `bot_keep_off(course, id, at, rivals) -> Array`: floor piece indices not to walk onto now (a see-saw with a rival on it, tiles not whole, the Plank before a gust). `rivals` are the other fighters' (x, z). Never the piece the bot stands on. Every family's answers count.
- `bot_goal(course, id, at, to) -> Vector2`: somewhere to walk instead of `to` (a gate to wait at, the ball to carry, a drum to step on). The first family with a say wins.
- `bot_shot(course, id, ball, aim, charge) -> Dictionary`: the bot is about to play its ball along `aim`, letting go at `charge` (0..1, 0 a tap). `{}` for no say; `{"wait": true}` holds it (the bot walks and waits as usual; a wait does not count toward a stall, but the bot's last-resort plan stops waiting); `{"aim": Vector2}` and/or `{"charge": float}` (or `{"speed": float}`, the ball's m/s whatever the animal's power) play it differently (an aim the bot's arc cannot reach from where it stands makes it line up for that aim first); `{"timed": true}` says you timed it: the ball leaves `Rules.golf_fu_bot_lead(charge)` s from now, whatever the animal (the bot waits before pressing if its charge is quicker), so a door or a gap can be timed (the courtyard does); `{"paced": true}` says a striker's pace through its arms (reckoned with `GolfFuStrike.shot_delay`), whose aim and charge win over an earlier family's (a floor's softened putt). A wait from any family holds; else the first aim and charge given are used, unless a later say is paced. Families are asked in key order, each with the aim and charge decided so far, so a striker times the shot really played.
- The bot holds Swing for a counted number of ticks (its inputs reach its fighter a few ticks late in a real Room), charges for the distance the ball can roll straight (up to `GOLF_FU_BOT_SIGHT` m, clear of solids), and fights rivals it passes now and then (`GOLF_FU_BOT_FIGHT_*`, keener at harder levels, `GOLF_FU_BOT_LEVELS`). `GolfFuSolo` and `GolfFuTestKitA` play lone bots with the Room's input delay (`Rules.NET_INPUT_DELAY`), within a generous limit (`GolfFuSolo.BUDGET`): bot runs check that bots keep playing and finish, never how fast (finish times do not drive the design).

Two more say what those three cannot (builder B's strikers):

- `bot_target(course, ball, goal) -> Vector2`: where to play the ball resting at `ball` instead of `goal` (beside a dummy's sweep, down a gauntlet's lane, a putting spot beside a cup the arms sweep). Every family in turn may move it; a spot moved near the cup is putted to like the cup. This is builder A's three-argument `bot_goal`, renamed because `bot_goal` is where a bot walks.
- `bot_swing(course, id, at) -> Dictionary`: a Swing to make now where the bot stands, at something that is not its ball (a gong, an abacus bead): `{"aim": Vector2, "charge": float}` (charge 0, a tap, if left out). The first family with a say wins.

A family's bot hooks have only the fighter's id: a family that needs its stats keeps each fighter's animal (`GolfFuStrike.note_animals` in `round_step`) and reads them with `GolfFuStrike.stat`, `shot_speed`, `shot_charge`, `shot_delay` and `legal_charge`. A `"charge"` from `bot_shot` is kept clear of the projectile window by the bot. Keep the hooks cheap: they run every tick for every bot (the dummies cache their shot timing per release slot in a static, never in Round state).

Test them with lone bots of every archetype on your test hole (`GolfFuSolo.every_archetype`).

## State rules

- Plain script variables only: numbers, vectors, Arrays, and Dictionaries built in a fixed order.
- No reference to the `GolfFu`, `RoundSim` or a `Fighter`.
- The resolved spec, its pieces and entries are read-only (`make_read_only`, all the way down): never keep state there.
- Time from `sim.fight_time` or `course.clock`; randomness only from a generator seeded from the Round, kept on the instance.
- The client builds its own instances from the snapshot without `setup()`: `apply_array`, `piece_open`, `piece_lift` and `cup_at` must work on a fresh instance.
- Every number in `rules.gd` as `GOLF_FU_<FAMILY>_...`.
- Cap any speed you give a ball below about 19 m/s (a ball must not move more than its radius in a tick past a rail).

## The floor interface

- The floor is the band (within the half-width of the centreline) OR a floor piece: a straight strip from `a` to `b`, both ends on the centreline, as `GolfFuFloor.strip` builds it. One stretch of void under it, its middle over the void (asserted).
- Where a piece overlaps the band, the band wins.
- Over the void, height and progress run straight from the band's value where each line along the piece leaves the band to the band's where it reaches it again (`GOLF_FU_PIECE_LINES` lines across its width, in proportion between them), plus `piece_lift`. Nothing steps at a mouth, also on sloping Legs and slanted pieces (`test_bridges`).
- `GolfFu.progress_at(at)` is how far along the hole a spot is (right on a Bridge too; the footing, the Front-runner and the Leg-skip guard use it); `GolfFu.cup()` is where the cup is.
- A piece with `footing: false` (every Bridge) never becomes a fighter's footing: a fighter rung out from it comes back at the end it stepped on from (and the Leg-skip guard then measures from there: `return_spot` resets its footing, so a long Bridge never rings it out again; `tests/hazards/test_golf_fu_bridge_returns.gd` checks every Bridge kind), and a ball Dunked off it at the end nearer where it was struck from.
- Rails: a ball leaving the floor is pushed back across whichever part it is most on, if that edge has a rail or a wall and no family lets it over. A railless piece, an `open` stretch or `void_edges` lets it fall: a Dunk.
- Pass `course` for the live floor, `null` for the fixed shape (view meshes, bots' sight lines).
- A round piece (the courtyard's disc) is not a strip: `GolfFuFloor.disc()` makes one (`"disc": true`, `a == b ==` its centre, `half` its radius); over it height, slope and progress are the band's at the nearest centreline point.
- Bots walk onto a piece to play a ball resting on it, aim along it, and treat a Plank's sides as open edges.

## Walls

- `walls: [[s from, s to, side, kind]]` are edge walls: Hedges, the gauntlet's bamboo walls, balustrades. Full height: `GolfFuWalls.hold()` keeps a fighter on its own side at any height, from inside or from the void, for anything moving less than half of `GOLF_FU_WALL_DEPTH` plus a radius per tick (beyond `KNOCKBACK_SPEED_MAX`). They keep balls in like rails, even on an `open` stretch.
- A Smash is never held: a Smashed fighter flies through walls, solids and your `hold` walls, and one that comes back down on the floor is rung out where it lands (`Hazard.smash_flies_through`, `Fighter.skip_out`). A Smash always rings out (open question 2, decided).
- Wall segments (`along.segments`) are solids: like a Bumper they stop fighters near the ground only, so give one a half-thickness of 0.5 m or more. The courtyard ring needs that or a hold like `GolfFuWalls.hold()`.
- `GolfFuWalls.hedges_needed(spec)` lists where a hole needs a Hedge, as the sketch script does.

## Test holes

- `Rules.GOLF_FU_TEST_COURSES`: `proving_ground` (tapers, `along` furniture, an open stretch, a pool, a Bridge, a Plank and a Hedge) and `new_bamboo_bend` ("Bamboo Bend (new, test)", rebuilt from the sketch's numbers with today's obstacles). Don't add to these: give your family its own test hole.
- Family test holes: `test_bridges`, `test_gong_gates`, `test_see_saws`, `test_crumbling_tiles`, and yours.

Play one: `godot --path . -- --mode golf_fu --hole <id> --test-holes`, then Play, Host, Start (the Room's hole picker shows the test hole's title last).
