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
- **Ink fairway:** it squirts a line of ink across the deck. Fighters in it slow down (like a Mud puddle) until it dries. It's a snob, so it calls it "the rough".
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
