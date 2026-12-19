# Master Eight-Iron, the Giant Octopus: build spec

Rung 2 of the Boss Rush ladder (`docs/boss-ladder.md`, read it first for the shared contracts). Decided with the user on 2026-12-11. Boss id `octopus`, arena id `junk_deck`. The names are working names.

## Who it is

- A huge octopus clinging to a Chinese fishing junk from the sea below. Four tentacles grip the rails, and each tentacle holds a **golf club**. Its shell-like **caddy bag** hangs from its mantle, with spare clubs.
- **Personality: a snobbish golf pro.** It critiques the fighters' form, does fussy **practice swings** before every big swing (its Telegraph), polishes clubs, and is appalled when it's out-swung. It plays very prim, never angry, until its Rage.
- Like the boar, it never walks. It shifts along the rail between a few grip spots.
- Glitch (the AI story): once, as it enters its Rage, one eye flickers green for a moment.

## The arena: The Drifting Junk (`junk_deck`)

- The deck of a junk floating on a misty sea, with its sail and mast in the middle as a solid obstacle (like a Stump, but it never breaks). The rim is the ship's rail, and over it is the sea (a Ring-out).
- The deck is roughly the boar's arena size (radius about 15). Its shape is round in the sim, like every arena, drawn as a ship.
- **Deck tilt** (the Hazard, and the teamwork part): when the octopus *heaves*, it pulls one rail down. The deck tilts toward that side, and every fighter on it slides downhill toward the rail, harder the steeper the tilt. Fighters standing on the **high side** weigh it back level: the more of the team there, the faster it rights. Whoever is on the low side fights the tentacles there while the high side holds the deck. A full tilt left unanswered tips everyone on the low half off.
  - The tilt is a plain number in sim state (angle and direction). The slide is applied to each fighter's movement inside the shared sim (deterministic, saved, checksummed). The client tilts the deck model to match, and the camera stays level.
- **Crumbling rim:** at 2/3 and 1/3 of its health, planks along the rail break away (`Boss.shrink_floor`).

## Moves

- **Club swing:** a practice swing (the Telegraph: a lane or arc marked on the deck), then a big sweeping swing from one tentacle across that arc. It drains and knocks back hard, and is a Smash on a drained fighter.
- **Club clash** (the timed-Swing opening): a fighter whose *charged* Swing connects with the tentacle in a short window around the moment its swing lands (`OCTOPUS_CLASH_WINDOW`, about 0.15 s) wins the clash: *CLANG*, the club flies out of the tentacle and lands somewhere on the deck. That tentacle is now **bare**: it can be **severed** (a Part, as with the AI's Parts) by strikes, and while bare it only slaps weakly. A mistimed clash is just a hit on the fighter. Two fighters clashing the same swing at once doubles the stun.
- **Re-grip:** after a while a bare tentacle reaches into the caddy bag for a fresh club, unless the bag is empty. The bag holds a few spares (`OCTOPUS_SPARE_CLUBS`). Clubs lying on the deck can be golf-whacked overboard, which is only cosmetic and satisfying.
- **Heave:** two tentacles pull one rail down: the deck tilt (above). It is Telegraphed by the tentacles tensing and the rail creaking.
- **Ink blob:** it rears and spits a glossy black blob of ink that arcs through the air onto a fighter's spot (a target circle is the Telegraph). The splat strikes whoever is under it, and the round puddle it leaves spreads out, slows fighters (like a Mud puddle) and shrinks as it dries. It's a snob, so it calls it "the rough". (Replaced the Ink fairway in round 4.)
- **Severed:** each severed tentacle is gone for the fight (a Part). With every severed one, the octopus loses that tentacle's swings and its heave weakens. When all four are severed or bare at once, it is **Stunned**: its head flops onto the deck, and every strike does full damage. Outside openings, strikes barely scratch it (as for the boar).
- **Rage** (below 30% health): it stops practice-swinging (shorter Telegraphs), swings two tentacles at once, heaves more often and pulls clubs back from the bag twice as fast. It is outraged.

## Boss ↔ arena interface

- The Boss owns the heave: it sets the tilt target and direction in the arena Hazard. The arena owns the tilt angle, how fighters slide and the high-side weighting.
- The arena exposes the rail grip spots (where tentacles sit) and the mast (solid).

## The model (`modeler`)

- `assets/bosses/octopus.glb`: the octopus's head and mantle rising over the rail (stern side) and four tentacles that each end in a gripped club, built so the sim can place each tentacle at its rail spot (one node per tentacle: `tentacle_0`…`tentacle_3`, each with a `club` child that can be hidden). It has a caddy bag on its back with spare clubs. Its look: deep red-violet with pale suckers, a monocle or golf visor, and a smug face.
- Clips: `Idle`, `PracticeSwing`, `Swing`, `Clash` (club knocked away, shocked face), `Heave`, `Ink`, `Regrip`, `Stunned`, `Rage`, `Defeated` (slides back into the sea with a gurgle). Added since: `Sink`, `Slither` and `Rise` (a tentacle's trip along the hull to another rail spot), `ClubChange` (the Interlude: it changes its clubs) and `Sniff` (the body's, at a BLOCKED strike).
- Arena pieces in `assets/arenas/junk_deck/`: the deck and rail, the mast and battened sail, a loose club Prop.
- Readable from the top-down match camera: the tentacles must contrast with the deck planks.

## Sounds (`sound-effects-master`)

| File | Event | What it is |
|---|---|---|
| `octopus_practice.wav` | `octopus_practice` | A fussy double whoosh with a little "tsk" squelch |
| `octopus_swing.wav` | `octopus_swing` | A big wet club whoosh |
| `octopus_clash.wav` | `octopus_clash` | A huge bright CLANG of club on club, with a ring-out shimmer. This is the reward sound |
| `octopus_club_land.wav` | `octopus_club_land` | A club clattering onto planks |
| `octopus_sever.wav` | `octopus_sever` | A cartoon rubbery snap and splash, never gory |
| `octopus_heave.wav` | `octopus_heave` | Hull timbers groaning, rigging creak, sea slosh |
| `octopus_ink.wav` | `octopus_ink` | A squirt and splat |
| `octopus_regrip.wav` | `octopus_regrip` | Clubs rattling in a bag, a suction pop |
| `octopus_stunned.wav` | `octopus_stunned` | A head flopping on planks, dizzy bubbles |
| `octopus_defeated.wav` | `octopus_defeated` | A sliding squelch and a long sinking gurgle |

## Music (`music-composer`)

`boss_octopus` and `boss_octopus_sd` (Rage layer). Its feel: a sea shanty played by the chip-versus-band duo with a smug, prim lilt, like a country-club waltz at sea. Think 6/8 or swung, accordion-like reed, sea-drum, creaking wood-block percussion. The Rage layer drops the politeness: a driving 6/8 gallop and loud gongs.

## Bots

Bots should stand on the high side during a heave, swing at a bare tentacle, and sometimes try a Club clash (with a bot-skill-dependent timing error).

## Round 2: after the first playtest (2026-12-11)

The user played the preview and found two problems: it wasn't clear that the Club clash is how you win, the timing was too hard, and the fight felt barebones and empty. Their decisions:

### Teaching the Club clash (all four)

- **Strikes bounce off.** A strike on an armed tentacle or on the head outside an opening makes a dull `octopus_tink`, a "BLOCKED" pop-up where it hit, and (rate-limited) a Taunt such as "Tsk. Meet my swing, amateur." It still does its tiny damage.
- **A glowing target on the club.** While a tentacle swings, its club glows and pulses, so it is obviously the thing to hit.
- **The lesson swing.** The fight's first swing has a slower Telegraph (`OCTOPUS_LESSON_SLOW`, about 1.6×) and a big HUD prompt: "CLASH IT! Swing as his club lands". The prompt comes back if the team hasn't clashed in `OCTOPUS_LESSON_REPEAT` swings.
- **A Taunt strip like the AI's.** See "Taunts" below.

### Easier timing (all four)

- **A shrinking timing ring.** It closes in on the club's landing spot during the swing and meets the club exactly at the landing, turning gold inside the window. It's drawn by the client from the sim's swing timing; nothing new is needed in the sim.
- **A wider window:** `OCTOPUS_CLASH_WINDOW` from ±0.15 s to ±0.3 s.
- **No charge needed.** Any Swing that reaches the swinging club in the window clashes and knocks the club loose. A **charged** Swing (at least the old 0.6) also Stuns the octopus (the big clash).
- **Parry also clashes.** A Parry whose window covers the landing, by a fighter within reach of the club, knocks the club loose. It's a small clash with no Stun.
- Two clashers on one swing still double the Stun.

### Filling the fight (all four)

- **Caddy crabs** (replace the timed re-grip). When a tentacle is bare and a spare is in the bag, a small crab scuttles out of the caddy bag carrying a club. It runs along the deck, near the rail, to that tentacle, and when it arrives the tentacle re-grips. A crab is a light strike target: any strike knocks it far (overboard is likely), so the club is lost with it. In Rage, two crabs come at once. It's plain sim state, in a fixed pool (ADR 0015 style). Bots chase crabs. Events: `octopus_crab_out`, `octopus_crab_hit`, `octopus_crab_overboard`, `octopus_crab_delivered`.
- **"Fore!" tee shots** (back nine on). It tees up a barrel at the stern, waggles (the Telegraph: a lane marked across the deck) and drives it along the lane. The barrel hits fighters in its path like the boar's charge. A fighter's Swing on a barrel in flight or rolling **golfs it back**: it flies at the octopus's face for damage and a short daze. That's a second way to hurt it, and it uses the game's golf. In Rage it drives two or three at once in a fan. Events: `octopus_tee_up`, `octopus_fore`, `octopus_barrel_hit` (a fighter), `octopus_barrel_returned`, `octopus_barrel_smash` (it hits the face), `octopus_barrel_overboard`.
- **Front nine / back nine** (real phases). Below `OCTOPUS_BACK_NINE_AT` (0.6) health there's an **Interlude**, as for the Giant AI: a short pause in which it changes clubs, taunts "Back nine. Now we play properly.", and the deck changes. **Cargo crates** come loose and slide downhill in every heave, as solid moving obstacles that shove fighters (the arena's work). Tee shots start. Rage stays below 30%. Events: `octopus_back_nine`.
- **Ship life and juice** (client-only and cosmetic, except as noted). Gulls circle and scatter at big hits. Waves crash over the low rail in a heave, and spray on the deck. Lanterns swing with the tilt. A few frightened sailors cower behind the mast and the crates, flee from swings and cheer when it's Stunned; they are decoration, never targets. **Clash juice:** a brief hit-stop and slow-mo, a white flash, camera shake and the monocle popping off.

### Taunts (text only, no voice)

The octopus has a Taunt strip like the Giant AI's (glossary **Taunt**). The simulation picks the line so everyone sees the same one, styled as a posh, prim golf pro (serif font, not a terminal). Lines go with: the fight start, practice swings (occasionally), a BLOCKED strike, a clash ("I SAY!"), a sever, a heave, ink, a crab delivered or knocked overboard, a tee shot, a barrel golfed back at it, the back nine, Rage, a Ring-out, the team's last Stock, low health, its defeat and the team's defeat. Write about 3 lines per occasion, dry and snobbish ("Your grip is an affront to the game.", "One does not *hack* at a ball.").

### Who builds what (round 2)

- **`boss-builder`** (branch `octopus-v2`): the new clash rules, the teaching (bounce-off, BLOCKED, the lesson swing and prompt), the timing ring and club glow, the Taunts, caddy crabs, tee shots and barrels, the back nine and its Interlude, clash juice, bots, tests and glossary terms (Caddy crab, Tee shot, Back nine).
- **`arena-builder`** (branch `junk-v2`): the cargo crates as part of `JunkDeck`. They are dormant in the front nine; the Boss calls `JunkDeck.loose_crates()` at the back nine; they then slide with the tilt, are solid, shove fighters and get stuck against the mast and rail. Also the ship life (gulls, waves over the low rail, lanterns swinging with the tilt, the cowering sailors).
- **`modeler`** (branch `model-octopus-v2`): the caddy crab (clips `Scuttle`, `Carry`, `Launched`, `Deliver`), a barrel and a golf tee, a cargo crate, a sailor (clips `Cower`, `Flee`, `Cheer`), a gull (`Fly`, `Scatter`) and a ship lantern, all in `assets/bosses/octopus_props/` or `assets/arenas/junk_deck/`.
- **`sound-effects-master`** (branch `sfx-octopus-v2`): `octopus_tink`, the crab sounds, the tee-shot sounds, `octopus_back_nine` (a stinger), crate slide and thud, gulls, wave crash, `octopus_clash_ring` (a tiny tick as the timing ring closes) and the sailors' "cheer" murmur.

## Round 3: busier (2026-12-17)

The user's second playtest: "very barebones and empty, pretty boring; if you choose not to get close to the tentacles, there's almost nothing threatening you." Their decisions: tee shots constant from the start; any Parry on the club disarms it; bare tentacles alternate a big sweep and a slam; and four new threats (chip shots, tentacle grab, crabs that nip, waves over the deck). Busier, same fight length, health about the same.

### What changed (all in `OctopusBoss`, tunables in `rules.gd`)

- **Tee shots alongside its moves, from the start** (`OCTOPUS_TEE_FIRST`, `OCTOPUS_TEE_EVERY`, `OCTOPUS_BACK_TEE_EVERY`, `OCTOPUS_RAGE_TEE_EVERY`). No longer an act: the head waggles and drives while the tentacles keep fighting. Its clock holds while its head is busy (Stunned, dazed, clashed, Interlude, Rage). Rage still drives fans. Golfing one back still damages and dazes it.
- **Parry disarm.** Any fighter in its Parry (anywhere in the Parry state, no timing window) as an armed club lands on it or within its reach knocks the club loose: a small clash (REEL, no Stun). A Swing clash stays the bigger reward (a charged one Stuns).
- **Bare-tentacle lashes** replace the weak slap (`OCTOPUS_BARE_ATTACK_CHANCE`): by turns a **sweep** (a 140° fan 8.5 m out, knocking hard toward the nearest rail) and a **slam** (a 10 m strip; its shockwave reaches 3 m beyond and drains Balance). Both use the practice/swing acts with `sw_kind` (`Lash`), with longer Telegraphs than a club swing. Never a Club clash.
- **Chip shots** (`OCTOPUS_CHIP_*`): every few seconds it putts a golf ball at the fighter farthest from its head: a short aim line, locked on where they stood, then the ball. A Parry or a Swing sends it back into its face (`OCTOPUS_CHIP_DAMAGE`, no guard). A fixed pool.
- **Tentacle grab** (`OCTOPUS_GRAB_*`, acts `GRAB_WINDUP`, `GRAB`): a tentacle rears over a circle where a fighter stands; whoever is in it when it comes down (Dodge slips it) is dragged toward the beak and squeezed, then bitten and flung back across the deck. Teammates' strikes on that tentacle free them (`OCTOPUS_GRAB_FREE`).
- **Crabs nip** fighters they run into (`OCTOPUS_CRAB_NIP_*`): a small knock.
- **Waves** (`OCTOPUS_WAVE_*`): while the deck leans at least `OCTOPUS_WAVE_MIN_TILT`, a wave builds (Telegraph) and washes over the low side, shoving fighters there toward the sea. This is gameplay in the Boss's sim (it reads `JunkDeck.low_side()` and `tilt_amount()`); the arena's cosmetic spray stays the arena's.
- Tuning: `OCTOPUS_HEALTH_PER_FIGHTER` 700 to 620 (health about the same; the new threats cost the team more Stocks), barrels and chips drain little Balance but come often. Bench (`build/dbg` style, 6 runs each): 1 bot wins 3/6, 2 bots 5/6, 4 bots 2/6, wins in about 4 to 5.5 minutes; losses mostly end with the octopus below 20%.
- Moved into `rules.gd`: the heave's tentacle count (`OCTOPUS_HEAVE_TENTACLES`) and the rim fallback (`OCTOPUS_RIM_FALLBACK`). Removed: `OCTOPUS_SLAP_*`, `OCTOPUS_TEE_CHANCE`, `OCTOPUS_RAGE_TEE_CHANCE`, `OCTOPUS_BARE_SWING_PENALTY`.
- Taunts: new moments `sweep`, `slam`, `grab`, `grab_free`, `chip`, `chip_returned`, `wave` (3 lines each). The wording is final (voiced next).

### Telegraphs (client, primitives only, no new models)

Sweep: a wide red fan; slam: a red strip inside a fainter shockwave band; grab: a purple pulsing circle that tightens, then a purple line from the rail to the held fighter; chip shot: a dashed white aim line, then a small white disc; wave: the low side washed in blue with seaward chevrons. Tee lanes as before, now drawn from the snapshot's waggle timer. Real art wanted later (needs concepts first): a golf ball and putter, a proper wave/spray effect, a grab "wrap".

### Sounds (round 3, `sound-effects-master`)

| File | Event | What it is |
|---|---|---|
| `octopus_sweep_windup.wav` | `octopus_sweep_windup` | A long rubbery wind-up stretch, suckers popping |
| `octopus_sweep.wav` | `octopus_sweep` | A huge wet whoosh across the deck |
| `octopus_slam_windup.wav` | `octopus_slam_windup` | A tentacle rearing up, a rising squelch |
| `octopus_slam.wav` | `octopus_slam` | A deck-shaking slap on planks, timbers boom |
| `octopus_grab_windup.wav` | `octopus_grab_windup` | A curling, creeping suction squeak |
| `octopus_grab.wav` | `octopus_grab` | A wet wrap-and-squeeze |
| `octopus_grab_miss.wav` | `octopus_grab_miss` | A tentacle smacking empty planks |
| `octopus_grab_free.wav` | `octopus_grab_free` | A rubbery release pop |
| `octopus_grab_bite.wav` | `octopus_grab_bite` | A cartoon chomp and toss |
| `octopus_chip_aim.wav` | `octopus_chip_aim` | A prim little putter waggle tick |
| `octopus_chip.wav` | `octopus_chip` | A crisp putter tock |
| `octopus_chip_hit.wav` | `octopus_chip_hit` | A golf ball bonking a fighter |
| `octopus_chip_returned.wav` | `octopus_chip_returned` | A bright ping, ball sent back |
| `octopus_chip_smash.wav` | `octopus_chip_smash` | A ball bonking its head, an offended "oof" squelch |
| `octopus_chip_gone.wav` | `octopus_chip_gone` | A soft plop into the sea (or a tock off the mast) |
| `octopus_crab_nip.wav` | `octopus_crab_nip` | A tiny claw snip |
| `octopus_wave_warn.wav` | `octopus_wave_warn` | A swell rising against the hull |
| `octopus_wave.wav` | `octopus_wave` | A wave crashing over the rail |

Fighters hit by the new moves use the existing `octopus_hit` (with `kind`: club, sweep, slam, shockwave), plus `octopus_wave_hit`, which needs no file of its own.

### Bots

They Parry-disarm clubs some of the time, get out of sweeps and slam strips, step out of grab circles (rolling at the last moment), go and free a held teammate, Parry chip shots back half the time (else step out of the line), and still hold the high side in a heave first.

## Round 4: goalies and the ink blob (2026-12-17)

The user's third playtest: the tentacles felt irrelevant (golfing every barrel back won the fight on its own), and the ink fairway looked like a flat block that appeared with no animation. Their picks: tentacle goalies, a lobbed ink blob, and a real golf ball.

- **Tentacle goalies** (`OCTOPUS_GOALIE_*`). A barrel golfed back is caught by an armed tentacle (club in hand, at its grip spot, not swinging, heaving or grabbing) that covers its path: seen from its head, the tentacle's end lies within `OCTOPUS_GOALIE_DEG` (60) of the barrel's line in, the nearest in angle. The two stern grips sit about 55 degrees either side of straight in, the far ones about 80, so with every club held every shot is covered. The goalie reaches to the point on the path nearest its grip (`octopus_goalie`: a warm ring and cross at the catch point and a dashed reach from its grip, its Swing clip timed to meet the barrel; the barrel slows to `OCTOPUS_GOALIE_RETURN_SPEED` meanwhile) and swats it away (`octopus_barrel_swat`, "SWATTED!"), a harmless barrel rolling off overboard. A goalie disarmed before the catch lets it through. Only a barrel past bare or severed tentacles reaches its face, now for more damage (`OCTOPUS_BARREL_DAMAGE` 40 to 55). No new attacks.
- **Ink blob** replaces the Ink fairway (`OCTOPUS_INK_*`). `INK_WINDUP` (0.7 s) marks a target circle where a fighter stood; then it spits (`octopus_ink_spit`) and the blob arcs there in `OCTOPUS_INK_FLIGHT` (0.9 s), its head free meanwhile. The splat (`octopus_ink`) strikes everyone within `OCTOPUS_INK_SPLAT_RADIUS`, knocked outward. The puddle spreads to `OCTOPUS_INK_PUDDLE_RADIUS` over `OCTOPUS_INK_SPREAD`, slows and drains as before, and shrinks over its last `OCTOPUS_INK_DRY` s. Client: a warm target circle over a dark outline, filling as the landing nears; a glossy black blob on a high arc, wobbling, with its shadow on the deck; black gobbets on the splat; a lobed round puddle with ripples and glints.
- **The golf ball** of the chip shots is a 3D ball now (client only): dimpled white in a shader with a small red brand mark, spinning as it rolls, a soft shadow and a fading streak behind it.
- **Taunts:** a swat says a `blocked` line ("Tsk. Meet my swing, amateur."); a barrel that gets through says `returned` as before. A line of its own ("Fore, yourself.") would need a new voice take.
- **Sounds** (synthesised in `tools/audio/make_sfx.py`): `octopus_ink_spit` (a hock and a wet PTOO), `octopus_ink` (now only the splat landing), `octopus_barrel_swat` (club on cask, a slap, the barrel whooshing off).
- **Bots** golf a barrel back only when no armed tentacle covers it from where they stand (else they step out of its lane), try the Club clash more often (`OCTOPUS_BOT_CLASH_CHANCE` 0.4 to 0.55), and step out of the ink's target circle, rolling clear at the last moment.
- Tuning: `OCTOPUS_HEALTH_PER_FIGHTER` 620 to 500. Bench (6 runs each): 1 bot wins 2/6, 2 bots 3/6, 4 bots 6/6; wins take 3.6 to 7 minutes, about 5 on average.

### Round 4b: Stunned only by returned shots (2026-12-17)

The user saw it Stunned "without any visible cause" (the old trigger: all four tentacles bare or severed at once). Now nothing Stuns it unseen:

- A golfed-back barrel that gets past its goalies Stuns it for `OCTOPUS_STUN_TIME` (3 s; `OCTOPUS_RAGE_STUN_TIME` 2.5 in its Rage); a chip shot sent back into its face for `OCTOPUS_CHIP_STUN_TIME` (1.5 s). Its head flops onto the deck, every strike does full damage (event `octopus_stunned`, with `by`: barrel or chip). The barrel's old short daze is gone, and so are the all-bare trigger and `OCTOPUS_STUN_COOLDOWN`. A charged Club clash still reels it (the CLANG is its visible cause).
- Client: a big "STUNNED!" pop-up, a flash, the `octopus_stunned` stinger and bigger dizzy stars circling its head.
- Harder overall (the user found solo easy): see round 4c for the final tuning.

### Round 4c: annoyed tentacles and a faster octopus against a crowd (2026-12-17)

- **Annoyed tentacles** (`OCTOPUS_ANNOY_*`): two BLOCKED strikes on one armed tentacle annoy it (`octopus_annoyed`: an "ANNOYED!" pop-up, a puff, a `blocked` Taunt). Its next move (at most `OCTOPUS_ANNOY_DELAY` away if it is resting) is a club swing by that tentacle at the striker, with the usual practice swing Telegraph and timing ring (`octopus_practice` with `annoyed`), so a clash or a Parry knocks the club loose. That is the dependable way to disarm a tentacle on demand. No tentacle is annoyed again for `OCTOPUS_ANNOY_COOLDOWN` (6 s). Bots meet a swing they provoked with a clash or Parry most of the time (`OCTOPUS_BOT_ANNOYED_CLASH_CHANCE`).
- **A threat that grows with the team** (`OCTOPUS_CROWD_PACE` = 1, 0.6, 0.56, 0.53 by team size): its rests between moves and the gaps between tee and chip shots shrink, so a team faces the same moves, more of them. No new attacks.
- Shorter Stuns: `OCTOPUS_STUN_TIME` 2.5 s (Rage 2.5), chip 1 s. Health by team size, `OCTOPUS_HEALTH_BY_TEAM` = 720, 1300, 2000, 2600.
- Bench (6 runs each): 1 bot wins 2/6, 2 bots 3/6, 4 bots 4/6; wins in 4 to 7.5 minutes.

## Round 5: the look pass (2026-12-18/19, branch `octopus-look`)

Client and art only; the fight's rules are unchanged.

- **Model** (`model-octopus-v5`): a squat mantle about 1.9 m lower and a bigger face tilted up to the boss camera (larger eyes, brows, monocle and mouth); chunky clubs that read on the deck (bright iron head with a dark rim, ink-dark shaft, jade grip; also the spares, the loose club and the crab's); tentacles with a lighter belly, cupped suckers and curling tips. With the shorter mantle its crown clears the Boss bar (`OCTOPUS_CAMERA_BIAS` stays 7: lowering it moves the head up the screen).
- **Finish** (`OctopusBossView.FINISH`, applied as the view loads the model): wet glossy skin with a soft rim light, glassy eyes, gold monocle. Its Rage flushes the real model's skin red (it only did on the stand-in).
- **Defeat:** it flickers into green scrolling 1s and 0s (`MATRIX_*`), a nod to the Giant AI who comes next, for about 3 s, then sinks.
- **Reaching tentacles** stretch along their reach only (`GLB_STRETCH_GIRTH`), no longer ballooning.
- **The wave** over the low rail (junk deck arena view) is one curling wave with a foamy lip instead of sphere crests; its Telegraph is sea-foam with chevrons sliding seaward.
- **Ink puddles:** a shader (`PUDDLE_SHADER`): near-black, glossy, a thin-film rainbow sheen, a lobed edge and a soaked ring in the wood.
- **Props** (`model-octopus-props2`, `assets/bosses/octopus_props/`): `grab_wrap` coils and squeezes the held fighter (fitted to its drawn width, the client passing the fighters' models via `set_fighter_nodes`), its stub reaching back to the rail and that tentacle's club hidden; `putter` addresses each chip shot with waggles and strokes it through.
- **Pop-ups** stack instead of overlapping; STUNNED! shows over the deck in front of its head.
- **Taunt box** restyled like the round plaque: ink brush strokes, a club-green 八 seal, gold name, cream line.
- **Animation** (`octopus-anim2`): a hit flinch (three strengths, sub-stepped springs), a Stunned flop with the face rolled up to the camera, spinning eyes and a lolling tongue (its thump and tongue follow the sim's flop), and it rises from the sea and slaps its tentacles onto the rail in the first countdown.

### Round 5 follow-ups (2026-12-19)
- The countdown banner sits lower for this fight only (`OCTOPUS_BANNER_Y` in client.gd), so its rise from the sea shows; hint: "Clash its club as it lands, golf its shots back, strike while it is stunned!"
- `boss_hit` names the part struck (`"part"`: tentacle k, or -1 for its head, barrels and chip shots included), from `Boss.struck_part()`; the view's flinch uses it.
- The model (v6, 41k triangles) has its own tongue: bones tongue_0..2 under `mouth`, clips TongueOut and TongueLoll played on a player of their own once its Stunned head lands.
- The monocle is a bone: `OctopusBodyTouch.monocle_off` hides it while it is flung off.
