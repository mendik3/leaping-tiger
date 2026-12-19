# Lady Lung, the Pearl Dragon: build spec

Rung 3 of the Boss Rush ladder (`docs/boss-ladder.md`, read it first for the shared contracts). Decided with the user on 2026-12-11. Boss id `dragon`, arena id `cloud_sea`. The names are working names.

## Who it is

- A long, serpentine Chinese cloud dragon (jade and gold, flowing whiskers, a mane like flame) that circles above the arena chasing its **Pearl**, a glowing orb.
- **Personality: vain and playful.** It toys with the fighters, laughs, preens, steals the Pearl back and sulks when it's hit. It's a show-off more than a killer.
- Glitch (the AI story): now and then its Pearl flickers with green terminal glyphs, more often in its Rage.

## The arena: Sea of Clouds (`cloud_sea`)

- **Flat** (the sim floor stays at y = 0): a round main floor of packed cloud, radius about 16, plus a few **drifting clouds**: separate flat islands at floor height that drift slowly on fixed, deterministic paths (pure functions of `fight_time`) around and away from the main floor. Fighters can step from the floor onto a drifting cloud and ride it. Off any cloud is the void (a Ring-out).
- **Crumbling rim:** the main floor's rim thins away at 2/3 and 1/3 of its health; the drifting clouds stay.

## The Pearl

- A Prop-like ball in the sim (like the Gongball's ball: struck by Swings, projectiles and Signatures and sent flying golf-style, harder with more charge). It sits on the floor at the start.
- **The dragon wants the Pearl.** Wherever it comes to rest, the dragon Telegraphs a **dive** at it (a glowing landing lane on the floor) and dives. Fighters in the lane get hit, as by the boar's charge.
- **Golf aim is the whole fight.** Placing the Pearl decides where the dragon lands:
  - Pearl in the open: it dives, grabs the Pearl and lifts off again, with no opening.
  - Pearl **sunk in a Pearl hole**: ten holes, like golf holes, sit evenly all round just inside the main floor's rim (`DRAGON_HOLE_COUNT`, `DRAGON_HOLE_IN` m in, following the Crumbling rim), each a little cloud vortex a bit bigger than the Pearl: a dark opening onto the sky below, the floor's cloud curls swirling into it, a faint jade and gold glow at its lip (no flag). A Pearl a fighter struck, rolling slower than `DRAGON_HOLE_CATCH_SPEED` over one, drops in and stays (the hole's lip draws a struck Pearl in within `DRAGON_HOLE_PULL_R`). She dives for it, misses, overshoots out past the rim and crashes, her body draping across the void (the opening below); the crash pops the Pearl out, rolling back inward. (Replaced the first build's "near any edge" rule, which players found unclear.)
  - **Only the target hole counts** (decided with the user on 2026-12-18): one of the ten, drawn by her own seeded RNG (sim state, ADR 0011) at the start of the fight and again each time she rises from a bridge; never the same hole twice running, and never the hole nearest the Pearl at the moment it is drawn. A struck Pearl that drops into any other hole is **spat back out**: it pops up and rolls a little way back inward (`DRAGON_REJECT_SPEED`, `DRAGON_REJECT_LIFT`), harming no one, and that hole won't draw it in or take it again until a fighter strikes it. It is still a struck Pearl in the open, so she dives at it where it stops, as at any putt that misses: strike it again before her dive comes (striking it during her Telegraph calls the dive off). A Pearl sunk in the old target while she lay as a bridge is spat out as she rises. A putt across the floor is too long for one roll (about 12 m at most before a Swing lofts it), so a far target hole takes two or three strokes.
  - Pearl left alone too long: it swoops down and takes it anyway, then fires Pearl bolts.
- When it holds the Pearl it circles and attacks (below) until a fighter knocks the Pearl out of its claw with a strike on the claw (or it drops it to show off).

## The opening: the bridge

- When it crashes, its body lies from where it crashed out over the void to a far drifting cloud, and **its body is floor**: a narrow strip fighters can run along. Its **head** rests at the far end, out past the rim. Strikes on the head do full damage, and its two **whiskers** are Parts. Breaking one makes it dive less accurately (a wider lane but slower), and breaking both makes it drop the Pearl sooner when hit.
- It lies there for a few seconds (Stunned), Telegraphs lifting off (its body glows and ripples from tail to head), then rises. Anyone still on the body when it lifts off falls. Ride it too long and you're a Ring-out.
- Strikes elsewhere barely scratch it (as for the boar).

## Moves

- **Dive:** see above.
- **Tail sweep:** it circles low and sweeps its tail through a marked arc on the floor.
- **Pearl bolts:** holding the Pearl, it fires slow glowing orbs at fighters. A Parry sends one back into it (it hurts), and a charged Swing can Bat one (a little). This is a gentle rehearsal of the AI's Parry and Bat.
- **Cloud puff:** it blows on a drifting cloud, which speeds it off away from the main floor. Riders must hop off.
- **Thunder imps** (added after the first playtest, which felt empty and left the drifting clouds unused): one small cloud sprite rides each drifting cloud (a fixed pool, ADR 0015). From a few seconds in, each in turn Telegraphs (it trembles, its eyes flash and the spark over its head swells, a gold ring under it) and throws a slow lightning orb at a fighter: a light drain and knock. A Swing (or any strike) knocks an imp off its cloud, silent, and stings her a little; a Parried or Batted orb flies home and knocks its imp off too. A knocked-off imp comes back after she has flown a while (`DRAGON_IMP_RETURN`), never while she lies Stunned, and the imps hold their fire while she is a bridge, so the opening stays clean. Fighters reach them from the rim when a cloud drifts close, or by walking out onto the cloud. In her Rage they throw more often, with a shorter Telegraph.
- **Cloud wave** (added after the second playtest: "too easy and repetitive"): as a tail sweep ends, a low wall of storm cloud rolls out from her tail across the whole main floor (`DRAGON_WAVE_*`), a clear arc front. It knocks over every fighter on the main floor it rolls past, however far away. There is no jump: get past it with a Dodge timed into its front (its invulnerable frames), or stand on a drifting cloud, which it rolls under. In her Rage a second wave follows close behind.
- **Streak** (second playtest): she marks one fighter (a crimson ring closing in round it, `DRAGON_LOCK_WARN`), then dashes edge to edge across the main floor through it, 3 passes (4 in her Rage). Each pass after the first comes from a new point on the rim, its line through her mark turned 60 to 120 degrees from the last (second playtest: she must not shuttle back and forth), and its crimson lane shows first (`DRAGON_DASH_WARN`), sliding with her mark until `DRAGON_DASH_SET` before she runs it. Her whole body streams down the lane, so a Dodge in place is not enough: step out of the lane, or Dodge sideways out of it. It hits hard and knocks far.
- **Mixing:** her moves while circling are drawn by weight (`DRAGON_MOVE_*`), the move she made last weighing `DRAGON_REPEAT_MULT` as much, so the same move rarely comes twice running. Her first move is a tail sweep.
- **Pace:** she rests only `DRAGON_REST` between moves, and a move is due every `DRAGON_MOVE_EVERY` s even while the team keeps her diving at the Pearl (the due move comes first). Her rests, due moves and the imps' throws quicken for a bigger team and calm down as fighters go out for good (`DRAGON_TEAM_QUICKEN`); a bigger team also gets a shorter Stunned spell (`DRAGON_TEAM_STUN`). Her Rage rests less still.
- **Health and the team:** her health is `DRAGON_HEALTH` + `DRAGON_HEALTH_PER_FIGHTER` per fighter, and when a fighter is out for good (no Stock left, the pool spent) its share comes off, keeping the same share left, so a player whose partner is gone is not stuck with a two-fighter dragon. The second playtest found two fighters too slow on her and too easy overall: health was cut (1 fighter 870, 2 fighters 1140, 4 fighters 1680) and the threats raised.
- **Rage** (below 30% health): it dives twice per Pearl landing, its Pearl bolts come in threes, its tail sweep leaves a trail of fire clouds that burn briefly and sends two Cloud waves, its Streak runs 4 passes with shorter lane Telegraphs, it rests less, its Thunder imps throw more often, and it laughs a lot less.

## Boss ↔ arena interface

- The arena owns the drifting clouds (paths, which fighters stand on which) and **extra floor shapes**: the arena's "is this point floor?" test must accept the dragon's body strip while the Boss says it's lying there (a capsule or a polyline of a given width). The Boss sets and clears it, and it is plain state in the sim.
- The Pearl is owned by the Boss (its state lives in the Boss), but it's struck like the Gongball's ball. Reuse that code path.
- As built (`boss-dragon` merged with `arena-cloud_sea`): the hazard is `CloudSea` with `cloud_under(pos)`, `cloud_center(i)`, `cloud_radius(i)`, `drifting_cloud_count()`, `set_bridge(points, width)`, `clear_bridge()`, `has_bridge()`, `bridge_nearest()`, `cloud_motion()` and `puff_cloud(i, direction)`. The sim's floor test is `Hazard.on_floor(pos, arena_radius, margin)` (with `floor_inward`), used by `Fighter.over_arena`, the Panda's roll and the Pearl. `CloudSea.round_step` carries riders on a drifting cloud, fighters and `Boss.riders()` (the free Pearl, unless something holds it). Once landed the bridge lies still for the whole Stunned spell: a drifting cloud under her head drifts on without moving her, and never carries those on her body. No one falls off the bridge: it counts as floor `DRAGON_BRIDGE_GRIP` past its sides, and `DragonBoss.push_out` holds anyone over the open sea in that strip back to its edge (stepping off onto real floor is free). The Pearl is a `GongBall` the Boss owns: `Boss.ball()` puts it in `RoundSim._combat_targets`, and its flight is `GongBall.bent()` / `settle()`, shared with Gong Golf's ball. The main floor's Crumbling rim is `Rules.CLOUD_SEA_FLOOR` at `CLOUD_SEA_FLOOR_AT`.

## The model (`modeler`)

- `assets/bosses/dragon.glb`: a long body built from a chain of segment nodes (`seg_00`…`seg_NN`) so the client can lay the body along the sim's path (flying curve or lying bridge). It has a separate head with whiskers (`whisker_l`, `whisker_r`, hideable), a claw that holds the Pearl (`claw_pearl` socket), and flowing mane and whiskers.
- Clips (on the head and claws; the body follows the path): `Idle` (flying), `Laugh`, `DiveWindup`, `Dive`, `Crash`, `Stunned`, `Liftoff`, `Sulk`, `Bolt`, `Rage`, `Defeated` (it curls up and fades into cloud).
- `assets/bosses/dragon_pearl.glb`: the Pearl, with a green-glitch variant material.
- Arena pieces in `assets/arenas/cloud_sea/`: the main cloud floor and 2-3 drifting cloud islands.
- Readable from the top-down camera: the body lying as a bridge must clearly read as walkable (a flat, lit back).

## Sounds (`sound-effects-master`)

| File | Event | What it is |
|---|---|---|
| `dragon_pearl_hit.wav` | `dragon_pearl_hit` | A golf "tok" on glass with a chime |
| `dragon_dive_windup.wav` | `dragon_dive_windup` | A rising wind howl, a gong swell |
| `dragon_dive.wav` | `dragon_dive` | A rushing whoosh |
| `dragon_crash.wav` | `dragon_crash` | A cloud-muffled thump, a cymbal splash, a sulky groan |
| `dragon_liftoff.wav` | `dragon_liftoff` | A rippling scale shimmer rising |
| `dragon_whisker_break.wav` | `dragon_whisker_break` | A twangy snap |
| `dragon_bolt.wav` | `dragon_bolt` | A glassy orb launch |
| `dragon_tail_sweep.wav` | `dragon_tail_sweep` | A long whoosh |
| `dragon_laugh.wav` | `dragon_laugh` | A playful, echoing chime-cascade "laugh" (not voice) |
| `dragon_pearl_glitch.wav` | `dragon_pearl_glitch` | A tiny digital stutter (the AI hint, quiet) |
| `dragon_imp_windup.wav` | `dragon_imp_windup` | A Thunder imp's crackle building |
| `dragon_imp_orb.wav` | `dragon_imp_orb` | A small zappy orb throw |
| `dragon_imp_knocked.wav` | `dragon_imp_knocked` | A squeaky poof as an imp is knocked off |
| `dragon_imp_return.wav` | `dragon_imp_return` | A tiny thunder pop as one comes back |
| `dragon_wave.wav` | `dragon_wave` | A deep rolling rumble of cloud, like surf |
| `dragon_lock.wav` | `dragon_lock` | A rising, narrowing whine as she marks a fighter |
| `dragon_dash_windup.wav` | `dragon_dash_windup` | A short taut hum as each lane shows |
| `dragon_dash.wav` | `dragon_dash` | A fast tearing whoosh, louder than the dive |
| `dragon_rage.wav` | `dragon_rage` | A thunder crack, a dragon-dance drum and a furious brassy roar (played, not voiced) |
| `dragon_intro.wav` | (her entrance, no event) | A deep, long roar over a gong and thunder, then a bright pearl chime |
| `dragon_pearl_sunk.wav` | `dragon_pearl_sunk` | A hollow "plok" down the hole and a rising run of pearl pings |
| `dragon_pearl_rejected.wav` | `dragon_pearl_rejected` | A "plok" in, then a cartoon "ptoo!" spit and a springy boing as it pops back out |
| `dragon_defeated.wav` | `dragon_defeated` | A soft, falling wind chime, dissolving |
| `dragon_hit.wav` | `dragon_hit` | Her move landing on a fighter |
| `dragon_hit_imp.wav` | `dragon_hit` (`w` `imp_orb`) | A Thunder imp's orb landing |
| `dragon_grab.wav` | `dragon_grab` | She snatches the Pearl |
| `dragon_rise.wav` | `dragon_rise` | The bridge lifting off |
| `dragon_bolt_back.wav` | `dragon_bolt_back` | A Pearl bolt Parried or Batted back |
| `dragon_imp_orb_back.wav` | `dragon_imp_orb_back` | An imp's orb sent home |
| `dragon_tail_windup.wav` | `dragon_tail_windup` | The tail sweep's Telegraph, a drawn wind |
| `dragon_puff_windup.wav` | `dragon_puff_windup` | The cloud puff's Telegraph, a sniff and a build |
| `dragon_puff.wav` | `dragon_puff` | She blows a drifting cloud away |
| `dragon_thunder.wav` (not made yet) | (her Rage, no event) | Distant thunder rolling now and then in her Rage |

Timing of the cued events (as built, `Rules.DRAGON_*`): `dragon_dive_windup` starts the dive's Telegraph (1.5 s; 1.15 s in her Rage and 0.9 s before a Rage's second dive; the event carries it as `w`, and the client starts the sound `1.5 - w` s in so its bloom lands as the dive starts); `dragon_dive` is the dive itself starting; `dragon_liftoff` starts the lift-off Telegraph (1.5 s before she rises); `dragon_tail_sweep` is the sweep itself starting, after its Telegraph; `dragon_bolt` fires the bolts; `dragon_pearl_hit` also plays when a strike shakes the Pearl out of her claw (her grab has its own, `dragon_grab`). `dragon_tail_windup` and `dragon_puff_windup` carry their Telegraph as `w`, and the client starts their sounds `DRAGON_TAIL_WARN - w` and `DRAGON_PUFF_WARN - w` s in, so a Rage's shorter Telegraph still ends on the move.

Event payloads: `dragon_hit` (her dive, tail, bolt or fire on a fighter, `w` saying which, `smash` if a Smash; a Thunder imp's orb plays `dragon_hit_imp`), `dragon_grab` (she takes the Pearl; `lost`: caught below the edge), `dragon_rise` (the bridge is gone), `dragon_bolt_back` (Parried or Batted back), `dragon_imp_orb_back` (an imp's orb Parried or Batted home). `dragon_thunder` has no event: in her Rage the client plays it now and then with a lightning flash in the sky (a stand-in, `ground_quake` pitched down, until the file is made). `dragon_pearl_sunk` is the Pearl dropping into Pearl hole `k` at `x`, `z`; `dragon_pearl_rejected` is a hole that is not the target hole (`k` at `x`, `z`) spitting the Pearl out. `dragon_hit`'s `w` is `imp_orb` for a Thunder imp's orb. `dragon_imp_windup` carries its Telegraph as `w` (1 s, 0.75 s in her Rage) and `to`, the fighter it will throw at. `dragon_wave` is the Cloud wave setting off as the sweep ends (`n` waves, from `x`, `z` along `dx`, `dz` at `speed`); `dragon_lock` is the Streak's mark (`to`, its Telegraph `w`, `n` passes); `dragon_dash_windup` each pass's lane showing (`w`); `dragon_dash` each pass running. `dragon_hit`'s `w` is `wave` or `dash` for those.

## Music (`music-composer`)

`boss_dragon` and `boss_dragon_sd` (Rage layer). Its feel: soaring and playful, a dizi bamboo flute and guzheng runs flying over the chip voice, light and airy, like a dragon-dance festival up in the clouds. The Rage layer adds dragon-dance drums and cymbals (the lion/dragon dance rhythm) and a fiery chip arp.

## Bots

Bots should golf the Pearl into her target hole, a stroke at a time when it is far, putting again during her dive's Telegraph when a putt stops short (the others waiting beside the target hole, clear of her lane out through it), run onto the body when it crashes and hit the head, and get off when the lift-off Telegraph shows. They Parry or Dodge the Thunder imps' orbs like Pearl bolts, and the last bot in play (of two or more) goes to knock off an imp whose cloud has drifted close to the rim. They Dodge into a Cloud wave's front just before it reaches them, step out of a Streak's lane (Dodging sideways if still in it as she comes), and keep out of its lane while it slides with its mark.
