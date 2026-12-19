# The Marionette Nian: build spec

Rung 4 of the Boss Rush ladder (`docs/boss-ladder.md`, read it first for the shared contracts). Decided with the user on 2026-12-11. Boss id `nian`, arena id `puppet_stage`. The names are working names.

## Who it is

- The **Nian**, the New Year beast of Chinese folklore (a lion-like head with a single horn, a big grin, a shaggy mane), rebuilt as a **giant brass-and-lacquer marionette**. Its joints are hinges, with visible rivets and painted lacquer panels.
- **Green cables** run from its limbs and head up into the sky, out of sight: LAO-9000 is working it. This is where the AI story shows itself plainly.
- **Personality: a silent, jerky puppet.** It moves in stiff, snapping poses like a puppet whose strings are yanked. It's eerie and comic: when a string is cut, the limb flops comically. It makes no voice, only creaks, clacks and string twangs.
- Like the Nian of legend, it **fears loud noise**.

## The arena: Shadow Puppet Stage (`puppet_stage`)

- A giant shadow-puppet theatre floating in the night sky: a round wooden stage (radius about 16) with a huge back-lit paper screen along the back.
- **The shadow Telegraph:** every attack first shows on the paper screen as the Nian's shadow striking the pose, a beat before the puppet does it. Read the shadow, dodge the puppet.
- **Firecrackers:** bundles of firecrackers appear on the floor at deterministic spots and times (seeded RNG in sim state). A Swing, projectile or Signature golfs a bundle, which flies like the Gongball's ball and goes off where it lands or on hitting the Nian. A burst near the Nian makes it **flinch**: a few seconds of opening in which every strike does full damage. A burst also shoves nearby fighters (a Shockwave, not a strike).
- **Crumbling rim:** stage boards drop away at 2/3 and 1/3 of its health.

## The strings (Parts)

- Five strings: two front legs, two hind legs and the head. Each is a **Part** (like the AI's): it takes strikes in full whenever it's within reach (the strings come down to the limb, so a fighter near the limb can hit its string).
- **Cutting a string kills that limb's attack:** front legs mean no claw swipe on that side, hind legs no stomp on that side, the head no horn charge. The limb flops limp and the Nian drags it. It's a rehearsal for the AI's Parts.
- Cut strings stay cut (no re-stringing).
- **All five cut:** it collapses in a heap and is Defeated, whatever its health. Health damage (from flinches) and string cuts are two routes to the same end, and the team can mix them.
- **String jerk** (added 2026-12-19, branch `nian-harder-2`, after the user found it too easy: a fighter could stand by a limb and chip its string down safely between moves): a strike that hurts a string still on (without cutting it) makes that limb answer, unless it answered within `NIAN_JERK_COOLDOWN` (2.5 s after its jerk) or the Nian is flinching (the flinch is the team's opening, and a flinch calls off a twitch under way). The limb twitches for `NIAN_JERK_TELL_MIN`–`NIAN_JERK_TELL_MAX` (0.5–0.75 s, drawn from its seeded RNG so a Parry has no fixed rhythm; its Telegraph: the puppet's limb and its shadow twitch, harder as the jerk nears, a ring of radius `NIAN_JERK_REACH` is marked on the floor round where the limb stood as it was struck and closes in, its cable thrums, a high creak), then jerks at that marked spot, wherever the Nian has turned, charged or danced meanwhile (review H1): a strike on every fighter whose centre is inside the ring (3.0 m), knocked away from its centre (`NIAN_JERK_KNOCK` 10, `NIAN_JERK_DRAIN` 15, `NIAN_JERK_LIFT`); a fighter already in Knockback from a blow is not struck again. It is a strike, so a Dodge lets it pass and a Parry (or a Lotus Dance) turns it back: back into its own string, which takes `NIAN_JERK_PARRY_DAMAGE` (20, about one charged Swing, not scaled by team size), once a jerk however many Parry it. Parries are settled before anyone is struck, so a turn-back that cuts the string ends the jerk and the limp limb hits nobody, whatever the fighters' order. Its Rage starting does not call off a twitch. A cut string never jerks. Counterplay: one Swing and walk off (any archetype from its usual striking distance; a heavy fighter right at the limb needs a Dodge), a Dodge, or a Parry; a Combo or a Signature kept going at the string is caught. Events: `nian_jerk_warn` {k, part, w, x, z} (the twitch starts), `nian_string_jerk` {k, part, x, z} (it lands; each fighter hit gets a `nian_hit` with what `jerk`), `nian_jerk_parried` {k, by, x, z}. No new sound: the view plays `nian_creak` high (pitch 1.6) on the twitch, `nian_swipe` high and quiet on the jerk, and `parry` on a turn-back.
- **Mixing the routes** (as built): each cut also jolts `NIAN_CUT_HEALTH` (5%) of its full health off it, so cutting strings helps the health route too; a strike on a limb hurts its string in full and the body only through its guard (full while it flinches).

## Moves

- **Claw swipe** (front legs): a jerky slap across a marked arc.
- **Stomp** (hind legs): it rears and stamps, a short Quake ring like the boar's Ground Pound but smaller.
- **Horn charge** (head): it lowers its horn and is yanked straight across the stage along a Telegraphed lane.
- **Puppet dance:** it jerks into a spinning dance, sweeping limbs all around it. Back off, or get it to flinch first.
- **Cable lash** (from its Rage on): a loose green cable whips down from the sky across a marked lane (from the AI, not the puppet).
- **Puppet routine** (added 2026-12-18, branch `nian-harder`; more often since `nian-harder-2`): now and then (`NIAN_ROUTINE_CHANCE` 40% of its moves after the first, `NIAN_RAGE_ROUTINE_CHANCE` 50% in its Rage) it chains `NIAN_ROUTINE_MIN` or `NIAN_ROUTINE_MAX` (2 or 3; 3 `NIAN_ROUTINE_LONG_CHANCE`, 60%, of the time) moves back to back, like a puppet show routine (e.g. swipe L, swipe R, stomp). Only moves whose strings are still on appear (swipes, stomps, the horn charge; never the dance); a cut drops that string's moves from the routine, and a cut of the limb striking now ends it. A flinch or its Rage starting ends a routine too. Before the first blow the shadow acts out every pose in turn, `NIAN_ROUTINE_REHEARSAL` s each (`NIAN_RAGE_ROUTINE_REHEARSAL` in its Rage), then tells the first as usual (`NIAN_SHADOW_TIME`); after each blow the next pose follows `NIAN_ROUTINE_GAP` s later (`NIAN_RAGE_ROUTINE_GAP`; after a horn charge plus its recovery), then the usual pose beat and the blow. Event `nian_routine` {poses, w, x, z} as it begins.
- **Lying shadow** (its Rage only, added 2026-12-18): `NIAN_LIE_CHANCE` (30%) of its lone moves first show another pose its strings can still strike (or the dance); the whole tell follows the lie (the ground marks, the puppet's lean, snapshot 10, 11, 16–21, and so the bots). `NIAN_LIE_REVEAL` (0.5 s) before the blow the shadow switches to the true pose with a green flicker on the paper (`NIAN_LIE_FLICKER` s), event `nian_lie` {pose (true), was (the lie), k, w (s to the blow), x, z, and ex, ez for a horn charge's lane}. The reveal is never shorter than the pose beat, so the puppet only snaps into the true pose. Lies never happen in a routine.
- **Pace** (`nian-harder-2`): it dangles `NIAN_IDLE_TIME` (1.15 s, was 1.4) between moves, `NIAN_RAGE_IDLE_TIME` (0.5 s, was 0.6) in its Rage. The shadow Telegraphs (`NIAN_SHADOW_TIME`, `NIAN_RAGE_SHADOW_TIME`), the routine's rehearsal and gaps, and the lie's reveal are unchanged, so reading the shadow stays as fair as before.
- **Rage** (below 30% health, or with 2 strings left): its strings are yanked harder, so its moves come faster with shorter shadow Telegraphs, cable lashes join in, and firecrackers come more often (the AI is losing its grip).

## The handover to LAO-9000

On its defeat the puppet collapses, the strings go slack and fall, and a **huge green eye** opens in the clouds above the stage. It looks at the team and types one line in LAO-9000's terminal style, e.g. `> puppet.exe has stopped responding. fine. come up.` The ladder then moves to the AI. The `boss-builder` adds the event `nian_eye` and its Taunt text, and the client draws the eye.

## LAO-9000 during the fight

LAO-9000 shows itself before the handover too: at moments of the fight it types a short, dry line on its Taunt strip (the "LAO>" strip low in the middle of the HUD, clear of the Boss bar and the paper screen), annoyed, losing its grip on the puppet and promising the team they will meet it. Client only, driven by the Nian's events (`NianLaoLines`, `scripts/client/nian_lao_lines.gd`); the lines are `Rules.NIAN_LAO_LINES`. Each moment's lines take turns (never the same twice in a row); after a line it keeps quiet `NIAN_LAO_GAP` (6 s), except the start and Rage, which only wait for the line before to be read (`NIAN_LAO_URGENT_GAP`, 2.5 s). It goes quiet once the Nian collapses (the green eye has the last word). A Ring-out counts as the Nian's (the `knockoff` line, and the Nian bows) if it hit that fighter within `NIAN_KNOCKOFF_WINDOW` (3 s); both read the one record in `NianKnockoffs`.

Voice clips (made by the `voice-actor`: all 21 `nian_lao_*` clips and the 3 `nian_eye_line_*` clips exist; `tools/audio/make_voice.py` reads both sets of lines from rules.gd): each line plays `assets/audio/voice/nian_lao_<moment>_<n>.wav` if it exists, n from 1 in the order below; while another voice line is speaking the line is let go. In the `string_cut` lines `{part}` is the cut string (`fl`, `fr`, `hl`, `hr` or `head`) on screen, but one clip serves every string, so the take should leave the name out or keep it vague (e.g. "string... dot d-l-l not found").

| Clip | When | Line |
|---|---|---|
| `nian_lao_start_1` | the fight starts (1.6 s after Hajime) | `remote session open. operator: me. hello again.` |
| `nian_lao_start_2` | the fight starts (1.6 s after Hajime) | `strings attached. say hi to my puppet.` |
| `nian_lao_start_3` | the fight starts (1.6 s after Hajime) | `you will get to me. first, my toy.` |
| `nian_lao_start_4` | the fight starts (1.6 s after Hajime) | `puppet.exe running. please do not feed it.` |
| `nian_lao_string_cut_1` | a string is cut (`nian_string_cut`) | `string_{part}.dll not found.` |
| `nian_lao_string_cut_2` | a string is cut (`nian_string_cut`) | `string_{part}: connection reset by peer. rude.` |
| `nian_lao_string_cut_3` | a string is cut (`nian_string_cut`) | `lost string_{part}. writing it off. like you.` |
| `nian_lao_string_cut_4` | a string is cut (`nian_string_cut`) | `limb_{part} not responding. i hate hardware.` |
| `nian_lao_string_cut_5` | a string is cut (`nian_string_cut`) | `string_{part} severed. adding it to your bill.` |
| `nian_lao_rage_1` | its Rage starts (`nian_rage`) | `grip slipping. yanking harder. you did this.` |
| `nian_lao_rage_2` | its Rage starts (`nian_rage`) | `fine. manual override. hold still.` |
| `nian_lao_rage_3` | its Rage starts (`nian_rage`) | `overclocking the strings. this is on you.` |
| `nian_lao_rage_4` | its Rage starts (`nian_rage`) | `puppet.exe is struggling. i am not. yet.` |
| `nian_lao_flinch_1` | a firecracker makes it flinch (`nian_flinch`) | `fear of loud noises. legacy code. not mine.` |
| `nian_lao_flinch_2` | a firecracker makes it flinch (`nian_flinch`) | `it flinched. i did not write a flinch.` |
| `nian_lao_flinch_3` | a firecracker makes it flinch (`nian_flinch`) | `stop. setting. off. fireworks.` |
| `nian_lao_flinch_4` | a firecracker makes it flinch (`nian_flinch`) | `festival_mode.exe? who installed that.` |
| `nian_lao_knockoff_1` | a fighter rings out within 3 s of a Nian hit (`nian_hit` then `ringout`) | `that was me. the puppet just held it.` |
| `nian_lao_knockoff_2` | a fighter rings out within 3 s of a Nian hit (`nian_hit` then `ringout`) | `puppet 1, you 0. practice for later.` |
| `nian_lao_knockoff_3` | a fighter rings out within 3 s of a Nian hit (`nian_hit` then `ringout`) | `remote kill confirmed. by my toy.` |
| `nian_lao_knockoff_4` | a fighter rings out within 3 s of a Nian hit (`nian_hit` then `ringout`) | `bye. i will remember that face. upstairs.` |

## Boss ↔ arena interface

- The arena owns the paper screen and the firecracker spawns and flight (as the Gongball's ball). The Boss reads bursts near it to flinch.
- The Boss exposes its next pose and the time until it strikes, so the client can draw the shadow on the screen ahead of it.

As built on branch `arena-puppet_stage` (`scripts/shared/hazards/puppet_stage.gd`, `PuppetStage`):

- **Bursts → the Boss.** Each tick `PuppetStage.bursts` (`Array[Vector3]`) holds where bundles burst that tick. Right after `hazard.round_step()`, `RoundSim` passes each one to the Boss: `boss.notice_burst(at: Vector3) -> void`. The base `Boss` ignores it; the Nian overrides it and decides from the distance whether it flinches (it can add its own events in its next `boss_step`). Every burst on the stage is passed, not only near ones.
- **Rage → the arena.** Before `hazard.round_step()`, `RoundSim` sets `PuppetStage.boss_raging = boss.is_raging()`. While true, bundles come every `PUPPET_FC_RAGE_EVERY` s instead of `PUPPET_FC_EVERY`.
- **A bundle on the Boss.** A lit bundle bursts on the Boss when within `boss.hit_radius() + PUPPET_FC_RADIUS` of `boss.pos` (after `boss.aim_from()`), below `PUPPET_FC_BOSS_HEIGHT`. A burst never damages the Boss by itself.
- **Golfing.** Bundles (`Firecracker`, a `GongBall`) are strike targets through `Hazard.strike_targets()`, so Swings, projectiles, Signature strikes and Shockwaves golf them through RoundSim's usual code. Bots (the Boss's bot code) can read `PuppetStage.bundles` (lying and lit) and `lit_bundles()`; `bot_avoid()` steers bots out of a lit bundle's burst.
- **Crumbling rim.** The Nian's `floor_for_health()` returns `PuppetStage.floor_for(health / max_health)` (`Rules.PUPPET_FLOOR`, `PUPPET_FLOOR_AT`: 16 → 14.5 at 2/3 → 13 at 1/3), and its `boss_step()` calls `shrink_floor(sim)` as the other Bosses do. The view drops the stage's two outer rings of boards as the rim passes them.
- **The paper screen.** In the client, the arena view (named `ArenaView`, a child of the client's world) has a direct child `Node3D` named `PaperScreen`; a BossView (also a child of the world) finds it with `get_parent().get_node("ArenaView/PaperScreen")`. Its local frame: origin at the middle of the paper's bottom edge, +x along the paper (the camera's right), +y up the paper, +z out of the paper toward the stage and camera; the paper spans x in ±`PUPPET_SCREEN_WIDTH`/2 and y in 0..`PUPPET_SCREEN_HEIGHT` (also its meta `size`). Draw the Nian's shadow (from its `shadow_pose`/`shadow_ticks`) as dark children of it at local z 0.02 to 0.05. It stands `PUPPET_SCREEN_BACK` behind the centre, leaning back `PUPPET_SCREEN_LEAN_DEG`; the boss camera frames it (`PUPPET_CAMERA_SCREEN_BIAS` in `client.gd`). The HUD's Boss bar sits over its top, so keep the shadow in its lower two thirds.
- **Events** (the arena's): `firecracker_spawn` {id, x, z}, `firecracker_hit` {by, x, z} (added by RoundSim for each strike or Shockwave on a bundle), `firecracker_burst` {id, x, y, z, r}, `firecracker_fall` {id, x, z} (golfed or left past the rim: it drops without bursting). The arena view plays `firecracker_light` on `firecracker_hit` and `firecracker_burst` on `firecracker_burst`.
- **Without the Nian.** `Rules.BOSSES` has a `nian` entry (rung 4 of `BOSS_ORDER`); with no Boss at all (a `RoundSim` set up on `puppet_stage`, as the tests do) the firecrackers work the same and no burst is routed anywhere.
- **Readable firecrackers** (branch `nian-stage-play`). At the end of every `round_step`, `PuppetStage.predict()` runs each lit bundle's flight on by the same rules (on a scratch copy), and sets `Firecracker.land` (where it will burst) and `land_in` (seconds until then; < 0: it will drop past the rim unburst). Both are synced in `to_array()`. A bundle flying as foreseen (its velocity matches `land_vel`) only counts down. It is predicted again once a strike, a hold or a puddle changes its flight. The view draws a dotted arc down to a ring the size of the burst (`PUPPET_BURST_RADIUS`) on that spot, with a gold ring inside that tightens and pulses faster as `land_in` runs out, and the fuse spark runs down the fuse. A bundle that hits the Boss first bursts there instead. Bots still steer from the bundle itself: steering from `land` made a lone bot outlast the Nian in `test_bots_win_and_lose`.
- **Crumbling rim, staged** (view only). On the Boss's `boss_floor` event {r, from, w, x, z} the boards between `r` and `from` creak (`stage_creak`), shake and shed dust. Each one cracks (`stage_crack`), throws splinters and tips over into the night once the real rim (`arena_radius`) is 15–40% of its width into it (each board its own share, so they go one after another). The boards drawn and the floor therefore never disagree by more than that. If the rim never moves (a `boss_floor` that was rolled back), the warning lapses after `w` plus the shrink time plus 1 s: the boards stop shaking and stay. The view also reads `stage.glb`'s `rim_inner_xx` / `rim_outer_xx` (= ring 1 / 2).
- **Sweeping curtains** (`Rules.PUPPET_CURTAIN_*`, their own RNG seeded from the hazard's seed XOR `PUPPET_CURTAIN_SEED_MIX`, so the firecrackers' schedule is unchanged). Before the Rage they are rare: the first comes no earlier than `PUPPET_CURTAIN_FIRST` (90 s), then one every 70–100 s (made rarer after the user played it). In the Rage the first comes `PUPPET_CURTAIN_RAGE_FIRST` after it starts, then one every 8–12 s. Each one marks a lane, rim to rim and `PUPPET_CURTAIN_HALF_WIDTH` either side of a line through a fighter its RNG picks (at most `PUPPET_CURTAIN_OFFSET_MAX` from the centre). The mark lasts `PUPPET_CURTAIN_WARN`; then a red velvet curtain crosses the lane in `PUPPET_CURTAIN_SWEEP`, always toward the centre. It shoves each grounded fighter it reaches once, along its way, but never outward: near the rim only the part along the rim is kept. The shove is also capped (`PuppetStage._safe_speed`) so that the fighter's hop and slide stop `PUPPET_CURTAIN_RIM_KEEP` (plus its radius) inside the rim, for any animal at any Balance. It reckons with the rim the stage is crumbling to and, while any rain puddle lies on the stage, with a puddle's slide. A capped shove too small to move anyone sends no `curtain_shove`. Once the Boss is Defeated (its collapse and the green eye), no curtain or new bundle comes. This is a Shockwave and not a strike: as the burst, Dodge, Parry and untouchable fighters are skipped, and the shove is harder the lower the fighter's Balance. State: `curtain_at`, `curtain_warn`, `curtain_sweep`, `curtain_n`, `curtain_o`, `curtain_dir` and `curtain_shoved`. `curtain_line()` gives the curtain's offset along `curtain_n` now. `bot_avoid()` steers bots out of a marked or sweeping lane to its nearer side.
- **Sync** (`to_array`): [raging, curtain_warn, curtain_sweep, n.x, n.z, o, dir], then per bundle [id, x, y, z, lit, fuse, land x, y, z, land_in].
- **Modelled pieces** load from `assets/arenas/puppet_stage/` when present, else primitives: `stage.glb` (the stage at full radius in metres; rim sectors named `rim_inner_xx` and `rim_outer_xx` (the view also takes `rim_1_xx` / `rim_2_xx`, as the Drifting Junk's deck), `screen.glb` (the screen's frame; origin at the paper's bottom middle, `PUPPET_SCREEN_WIDTH` wide, the paper itself stays the view's own glowing quad), `firecracker.glb` (one bundle about 1 m across, origin on the ground).

## The model (`modeler`)

- `assets/bosses/nian.glb`: a marionette Nian, red and gold lacquer panels on brass, a big painted grin, one horn, a shaggy mane of red tassels, and visible hinge joints. It has a rig with nodes per limb (`leg_fl`, `leg_fr`, `leg_hl`, `leg_hr`, `head`) and a **string attach point** on each (`string_fl` … `string_head`), so the client can draw the green cables up to the sky and drop them when cut.
- Clips: `Idle` (dangling, swaying), `Swipe_L`, `Swipe_R`, `Stomp_L`, `Stomp_R`, `HornCharge`, `Dance`, `Flinch`, `LimbLimp_<limb>` (or an additive flop per limb), `Rage`, `Collapse`.
- Arena pieces in `assets/arenas/puppet_stage/`: the stage, the paper screen frame, a firecracker bundle Prop, and the green eye.
- Readable from the top-down camera: the green strings must read clearly against the night sky and the stage.
- As built (`NianBossView`): a horn charge plays `HornRun` while it runs (else `HornCharge`), a flinch plays `Flinch` then `Cower` if the model has it, and a cut limb plays `LimbCut_<limb>` then `LimbLimp_<limb>` (looping) sampled onto that limb's nodes over the main clip; without those clips, or without the `.glb`, the code model and a code flop stand in.

## Sounds (`sound-effects-master`)

| File | Event | What it is |
|---|---|---|
| `nian_creak.wav` | `nian_pose` | A wooden and brass joint creak with a string twang, for every pose snap |
| `nian_swipe.wav` | `nian_swipe` | A clattery whoosh |
| `nian_stomp.wav` | `nian_stomp` | A wooden-stage boom, rattling rivets |
| `nian_horn_charge.wav` | `nian_horn_charge` | Strings zinging taut, a rushing clatter |
| `nian_dance.wav` | `nian_dance` | A spinning rattle, like a clockwork top |
| `nian_string_cut.wav` | `nian_string_cut` | A big taut snap (a guitar string snapping), then a limp wooden clonk |
| `nian_flinch.wav` | `nian_flinch` | A startled clatter, all its joints rattling |
| `firecracker_light.wav` | `firecracker_hit` | A golf "tok" on a paper bundle, a fuse fizz |
| `firecracker_burst.wav` | `firecracker_burst` | A string of cracker pops, cartoon-loud, festive |
| `nian_cable_lash.wav` | `nian_cable_lash` | An electric whip crack with a digital buzz (AI flavour) |
| `nian_collapse.wav` | `nian_collapse` | A long wooden clatter heap, strings going slack |
| `nian_eye.wav` | `nian_eye` | A deep digital swell and the AI's terminal chime (from the `ai_*` kit) |

Other sim events, with no sound file of their own (as built on `boss-nian`, plus `nian_routine` and `nian_lie` from `nian-harder`, and `nian_jerk_warn`, `nian_string_jerk` and `nian_jerk_parried` from `nian-harder-2`, which reuse `nian_creak`, `nian_swipe` and `parry`, see String jerk): `nian_shadow` (the shadow strikes a pose: the Telegraph starts), `nian_hit` (a fighter hit by a swipe, stomp ring, horn, dance or lash), `nian_string_hit`, `nian_rage` and `nian_lash_warn` (a Cable lash marked). The green eye's typed line may have a voice clip `nian_eye_line_<n>` (n from 1), played if it exists. `firecracker_light` and `firecracker_burst` are played by the arena view, not the Boss's.

The stage's own sounds, from branch `nian-stage-play` (made on `sfx-puppet-stage` by `make_sfx.py`, see `docs/audio.md`; the arena view plays them if they exist):

| File | Event | What it is |
|---|---|---|
| `curtain_warn.wav` | `curtain_warn` {nx, nz, o, d, w, s} | Curtain rings rattling along a brass rail, a stagehand's rope creak (the lane is marked) |
| `curtain_sweep.wav` | `curtain_sweep` {nx, nz, o, d, w, s} | A heavy velvet whoosh as the curtain sweeps across |
| `stage_creak.wav` | `boss_floor` (and quieter while boards shake) | Old floorboards groaning |
| `stage_crack.wav` | (view, as each board cracks) | A dry wooden crack and splinter, falling away |

`curtain_shove` {id, x, z} (a fighter shoved by the curtain) has no sound of its own; the view puffs dust there.

The Boss's side of the interface (as built on `boss-nian`, matching `arena-puppet_stage`): `NianBoss.notice_burst(at: Vector3)` keeps the nearest burst within `NIAN_FLINCH_RADIUS` of its body and flinches at its next `boss_step` (emitting `nian_flinch` then); `floor_for_health()` returns `PuppetStage.floor_for()`; `aim_from()` moves `pos` to its nearest point (body, head or a leg), so a bundle bursts on whatever part it reaches. The shadow: `NianBoss.shadow_pose: String` (`""` none, `"swipe_fl"`, `"swipe_fr"`, `"stomp_hl"`, `"stomp_hr"`, `"horn"`, `"dance"`) and `shadow_ticks: int` (ticks until the puppet strikes; 0 while striking or with none), snapshot indices 14 and 15. During a routine's rehearsal, 14 and 15 are the pose being acted out ahead and the ticks until that pose strikes (`NianBoss.strike_ticks()` is always the move under way). Added on `nian-harder`: 27 the routine's poses still to strike (`PackedStringArray`, the one being told first; as shown, so a lie until its reveal; empty with no routine), 28 the ticks until each strikes (`PackedInt32Array`; exact for the one being told, estimated after), 29 seconds left of a lie's green flicker (0: none). Added on `nian-harder-2`: 30 each limb's String jerk twitch, seconds left (`PackedFloat32Array`, string order; 0 none), 31 seconds left showing each limb's jerk (`NIAN_JERK_SHOW`), 32 where each jerk strikes (flat x, z per limb), 33 each twitch's full length. `NianBossView` twitches and kicks the limb (`_jerk_limbs`) and its shadow limb, and draws a ring at the jerk's reach round its marked spot (snapshot 32), closing in on it. `NianBossView._update_routine()` draws 27–29 (a row of small pose glyphs on the paper's right and the green flicker), apart from the shadow figure so it can be restyled. `NianBossView` draws it on `ArenaView/PaperScreen` (a child mesh `NianShadow`, in the paper's lower part), falling back to a screen of its own.

## Music (`music-composer`)

`boss_nian` and `boss_nian_sd` (Rage layer). Its feel: a shadow-puppet theatre band (clappers, a woodblock, a jinghu fiddle, a suona) turned uncanny, as if a music box is winding wrong, with the chip voice slowly creeping in and taking over the melody, foreshadowing LAO-9000. The Rage layer has firecracker-like snare rolls, and the chip voice has fully hijacked the band (quote the AI's motif).

## Bots

Bots should golf firecrackers at the Nian, hit strings when near a limb, and back off from a dance.

As built: even-slot bots golf, the rest strike the nearest string not about to strike; all step out of what the shadow shows, and stop pressing Combo hits or a Signature while a told move would reach them or lands within `NIAN_BOT_COMMIT` s nearby. Bench (`BOSSES=nian TEAMS=1,2,4 RUNS=8 tools/boss_bench.gd`, 2026-12-17): four bots win 5/8 in 175–310 s, two bots 2/8, one bot 0/8.

With Puppet routines and the Lying shadow (`nian-harder`, 2026-12-18): bots read the tell as shown (so a lie fools them until its flicker), time their dodges by `strike_ticks()` (never by a pose the routine rehearsal shows ahead), and do not commit to an attack within `NIAN_BOT_ROUTINE_CLEAR` of its dance reach while a routine is under way. Bench, same command, SEED 0 and 8 (16 fights per team size): four bots won 12/16 before (wins 209–368 s) and 9/16 after (wins 182–369 s), two bots 8/16 before and 5/16 after, one bot 2/16 before and 1/16 after.

With the String jerk and the quicker pace (`nian-harder-2`, 2026-12-19): bots step out of a twitching limb's reach (`NIAN_BOT_JERK_CLEAR` past it, rolling once it lands within `NIAN_BOT_URGENT_JERK`), or, `NIAN_BOT_JERK_PARRY_CHANCE` (80%) of the time with nothing else coming, stand and Parry it, pressing a random `NIAN_BOT_JERK_PARRY_LEAD_MIN`–`_MAX` s ahead (so an early press sometimes misses, as a person's would); they do not pick a twitching limb to strike. Bench (`BOSSES=nian TEAMS=1,2,4 RUNS=16`, SEED 0/16/32/48, 64 fights per team size), main before → this branch: four bots 40/64 (62%; SEED 0 alone 10/16) → 21/64 (33%), two bots 20/64 → 16/64, one bot 6/64 → 0/64 (after review fixes: the jerk strikes its marked ring, a turn-back is a flat `NIAN_JERK_PARRY_DAMAGE`, the twitch's length is seeded).
