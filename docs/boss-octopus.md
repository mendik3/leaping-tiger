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
- Clips: `Idle`, `PracticeSwing`, `Swing`, `Clash` (club knocked away, shocked face), `Heave`, `Ink`, `Regrip`, `Stunned`, `Rage`, `Defeated` (slides back into the sea with a gurgle).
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
