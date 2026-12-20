# Hot Bao, a new Twist: build spec

Decided with the user on 2026-12-20. Build it from this file. Use the glossary's terms, put every number in `scripts/shared/rules.gd` (the Twists section), and keep everything in `scripts/shared/` deterministic (CLAUDE.md, ADR 0005, ADR 0011). Every number below is a starting point for playtesting.

## What it is

A steaming, angry bao bun drops onto the Fighter with the most Balance. Its fuse starts at once. Whoever holds it can pass it on by landing a strike on someone else. When the fuse runs out the bun goes off with a comic POMF, and whoever holds it then is Stunned for 2.75 s. Nobody else is affected. It is a hot potato: the holder hunts, everyone else scatters, and the Stunned Fighter is an easy target for a Ring-out.

It fits the pillars: it's a party game (it pushes everyone to fight), it's readable (one bun on one head, with a steam column), it's answerable (stay away from the holder or tag them back), and it's funny.

## Rules

- **Entry:** `"bao": {"title": "Hot Bao", "time": 10.0}` in `Rules.TWISTS`. `time` caps the run: warning, then fuse, then aftermath (`BAO_WARN + BAO_FUSE + BAO_AFTER`).
- **Modes:** it runs in fight Rounds only (Free-for-all and Teams). Like every Twist it never runs in Boss Rush, Practice or Sudden death. Leave it out of Gongball and Golf-Fu too: `Twists` skips it there when it picks a Twist (default, see open questions).
- **Warning (`BAO_WARN` 1.0 s):** the first holder is picked when the Twist starts. It is the Fighter in play (not rung out, not respawning) with the most Balance. Ties go to the Twists RNG. The bun falls from the sky onto them, and a shadow and a falling whistle mark who it is. Nothing can pass during the warning. The bun lands, and the fuse starts, when the warning ends.
- **Fuse (`BAO_FUSE` 8.0 s):** one fuse for the whole run. It is **not** reset by a pass.
- **Passing:** while the fuse runs, the bun passes only when the holder **lands** a strike on another Fighter: a Swing, Combo hit, halfway-charge projectile or Signature strike that actually hits them (a Smash too). A strike lands only if the defender is hit. So these do **not** pass it:
  - **A Parried strike does not pass the bun.** It never landed, because the defender wasn't hit (confirmed with the user). The Parry's turn-back of the striker doesn't pass it either, in either direction.
  - **A Dodged strike does not pass the bun.** It went through and never landed. The same goes for a strike passing through an untouchable Signature start-up, and a whiff.
  - A Shockwave (not a strike), a sumo shove, a Hazard or another Twist.
  - A strike on a teammate. Those never land, so in Teams the bun can only go to the other team.

  A strike that lands on Armor still lands, so it passes. Being struck *by* someone does nothing: only the holder's own landed strikes pass.
- **Parry and Dodge:** no special effect beyond that (decided). The parrier or dodger gets nothing extra and the fuse is untouched.
- **Pass lock (`BAO_PASS_LOCK` 0.6 s):** after a pass, the new holder's strikes can't pass the bun on for this long. This stops it bouncing back in the same frame (a trade of strikes) or a Combo flicking it straight back. If one frame resolves several landed strikes from the holder, the bun goes to the first target in `RoundSim`'s fixed strike order. That keeps it deterministic.
- **Holder rung out or gone:** if the holder suffers a Ring-out (or leaves the Match), the bun hops to the Fighter in play with the most Balance (ties go to the RNG). It takes the pass lock, and the fuse keeps running. A holder hanging on the ledge or in the air keeps it. If nobody is left in play to take it, the Twist ends quietly. A Fighter coming back from a Stock respawn never brings the bun with it.
- **Blast:** when the fuse hits 0, the current holder is Stunned for `BAO_STUN` 2.75 s. While Stunned the Fighter:
  - can't move, Swing, charge, Parry, Dodge or start a Signature, and any charge in hand is dropped;
  - takes strikes, knockback and Balance drain as normal (no extra damage: the danger is being a sitting duck);
  - still falls and slides if it's already in the air or sliding.

  The blast itself does no knockback and drains no Balance. It ends a Signature in progress, unless the Signature is untouchable or rooted at that moment (Lotus Dance, burrow, Hair Clone, Umbrella Glide): then the Stun starts as soon as that part ends. Build the Stun as a timer on the Fighter like `parry_stun_left`, set from `Twists`/`RoundSim`, never from another Fighter's `step()`.
- **Aftermath (`BAO_AFTER` 1.0 s):** the empty bamboo steamer basket and flour cloud linger, then the Twist ends. The Stun can outlast the Twist.
- **State (all in `Twists` script variables, saved by `SimState`):** `bao_holder: int` (fighter index, -1 = none), `bao_fuse: float`, `bao_lock: float`, `bao_from: int` (last passer, for the client's arc), `bao_phase: int` (warn/fuse/after). The Stun timer lives on the Fighter.
- **Events for the client:** `bao_drop(holder)`, `bao_pass(from, to)`, `bao_hop(to)`, `bao_blast(holder)`.

### Tunables (rules.gd)

| Name | Start | What |
|---|---|---|
| `BAO_WARN` | 1.0 | s the bun falls and the first holder is marked |
| `BAO_FUSE` | 8.0 | s from landing to the blast, never reset |
| `BAO_PASS_LOCK` | 0.6 | s after a pass or hop before the bun can move again |
| `BAO_STUN` | 2.75 | s the holder is Stunned at the blast |
| `BAO_AFTER` | 1.0 | s the aftermath lingers before the Twist ends |
| `BAO_PANIC` | 2.0 | s before the blast when the bun's warning turns frantic (client and bots) |
| `BAO_BOT_CHASE_CHARGE` | 0.35 | the most a holder bot charges, so it tags fast |
| `BAO_BOT_FLEE_RADIUS` | 4.0 | m within which other bots steer away from the holder |
| `BAO_BOT_FLEE_PANIC` | 1.6 | how much harder they flee once `BAO_PANIC` begins |

## Feel and Telegraphs (client)

- **Drop:** the bun falls from high above with a falling whistle. A shadow grows on the chosen Fighter during `BAO_WARN`. It lands on their head with a squash-and-stretch plop (small tier: shake 0.15, no hit-stop).
- **Riding:** the bun sits on the holder's head and bobs with them. A white steam column rises a few metres above it, so the holder can be found in a 4-player scramble and from across the Arena. A pulsing ring sits under the holder's feet: orange, with a bun icon, so the cue isn't colour alone.
- **Fuse read:** the bun swells, the steam thickens and the whistle rises in pitch as the fuse runs down. No number by default. In the last `BAO_PANIC` s the bun shakes, its face goes red and furious, the steam turns pink and the ring pulses faster.
- **Pass:** the bun leaps from the passer to the struck Fighter in a quick arc (about 0.25 s, visual only: the sim moves it instantly), lands with a "boop" squash, and "TAG!" pops up small over the new holder. The pass shouldn't hide the strike's own hit spark. A Parry or Dodge shows no bun movement at all, so players can see it stayed.
- **Blast:** POMF, a big round flour-and-steam puff (medium tier: shake 0.4, no hit-stop, because the Stun isn't a hit). The bun deflates into a sad flat bun that falls off. Little circling dumplings (dizzy stars) spin over the Stunned Fighter for the whole Stun, and its body sways (procedural, no new clip needed). A Stunned Fighter must be readable at a glance as "free hit".
- **HUD:** a small bun icon next to the holder's portrait while it holds the bun, and a dizzy icon while Stunned. The Twist title pops up through `TwistCue` with its own look: steam letters puffing out of a steamer basket.
- **Accessibility:** the panic flashing stays under 3 flashes a second, and reduce-flashing swaps it for a steady red tint. Shake follows the shake-strength setting.

## Look

- **Bun (modeler):** a plump white bao with a pleated top, about head-sized on a Medium Fighter, with three face states: grumpy, furious, deflated. Simple low-poly, glossy, cartoon. Plus a bamboo steamer basket (lid and base) that the bun "comes out of" for the title cue and the aftermath.
- **Effects (vfx-artist):** drop shadow, steam column (thickness and colour driven by the fuse), holder ring, pass arc with a steam trail, POMF puff, dizzy dumplings, sway.

## Audio (sound-effects-master; synthesised, no OpenRouter)

Keep them in D minor pentatonic where pitched, like the rest (docs/audio.md).

| File | When | Notes |
|---|---|---|
| `twist_bao.wav` | Title pops up | Stinger, stereo, not 3D, about 1.5 s: steamer lid clatter, a kettle whistle rising D5→A5, a squishy "boing", a small gong tap. Same loudness as the other `twist_<id>` stingers; duck the Round music about 4 dB |
| `bao_drop.wav` | Warning, bun falling | Falling slide whistle D7→D5 ending on a soft doughy plop, 3D at the holder |
| `bao_hiss.wav` | Loop while the fuse runs | Steam hiss plus a kettle whistle; the client raises its pitch and volume with the fuse and adds a fast warble in the last `BAO_PANIC` s. 3D, follows the holder |
| `bao_pass.wav` | Each pass | Short squishy "boop" plus a light slap, about 0.3 s, 3D at the new holder |
| `bao_blast.wav` | Fuse runs out | Whistle shriek cut off by a big soft POMF (puff, low thud, flour hiss), then a sad deflating squeak, about 1.2 s |
| `bao_dizzy.wav` | Loop for the Stun | Little tweets and a wobbling flute figure, quiet, 3D on the Stunned Fighter |

## Bots (shared bot brain, deterministic)

- **Holder bot:** chases the nearest Fighter it can strike (not a teammate, not untouchable or Stunned), charging no more than `BAO_BOT_CHASE_CHARGE` to tag quickly. It still won't walk off the edge. It won't chase during the pass lock: it just backs off.
- **Other bots:** add the holder as danger through `Twists.bot_avoid()`, steering away within `BAO_BOT_FLEE_RADIUS`, harder by `BAO_BOT_FLEE_PANIC` once the panic starts. Its weight stays under keeping in from the edge. During a Stun, bots treat the Stunned Fighter as a priority target (go for the Ring-out).

## Interactions at a glance

- **Parry:** a Parried strike never landed, so the bun stays with the holder. Nothing else changes.
- **Dodge:** a Dodged strike never landed, so the bun stays. Nothing else changes.
- **Armor:** a strike landing on Armor passes the bun. A Signature with Armor that the blast catches ends, unless that part is untouchable or rooted (see Blast).
- **Teammates:** can't take the bun from each other. In Teams, the team carrying it has to tag the other team.
- **Other Twists and Hazards:** only one Twist runs at a time. A Hazard hit never passes the bun.
- **Gongball, Golf-Fu, Boss Rush, Practice:** not picked (Boss Rush and Practice have no Twists already).
- **Sudden death:** never starts in it. If sudden death begins while it runs, it behaves like the other Twists do in the existing code.

## Tests for the builder

In `tests/test_rules.gd` or a Twists test:
1. The first holder is the Fighter with the most Balance. On a tie, the same seed always picks the same Fighter.
2. A landed Swing from the holder passes the bun. A Parried strike does not, a Dodged one does not, a whiff does not, a Shockwave does not, a strike on a teammate does not. A strike on Armor does.
3. During `BAO_PASS_LOCK` the new holder's strike doesn't pass it. After the lock, it does. Two landed strikes in one frame give one deterministic result.
4. The fuse is not reset by passes. At 0 the holder is Stunned for `BAO_STUN`. No one else is affected, and the blast does no knockback or Balance drain.
5. A Stunned Fighter can't move, Swing, Parry, Dodge or start a Signature, but is struck normally.
6. Holder Ring-out: the bun hops to the Fighter with the most Balance and the fuse keeps running. With nobody left, the Twist ends with no blast.
7. Not picked in Gongball or Golf-Fu.
8. `tests/net/test_rollback.gd` covers `bao` on every arena (the state saves and restores).

## Proposed glossary changes (the builder adds them)

- **Twist** entry, add after the Earthquake: "…, or the Hot Bao: a steaming bun lands on the fighter with the most Balance, any strike its holder lands (not one that is Parried or Dodged) passes it on, and whoever holds it when its fuse runs out is Stunned for a moment."
- **Stunned** entry: widen it beyond Bosses. Add: "A Fighter can be Stunned too, by the Hot Bao: for a moment it cannot move, swing, parry, dodge or use its Signature, and is struck as normal." The `_Avoid_` note about `parry_stun_left` stays. A Fighter turned back by a Parry is still not "Stunned".
- New entry, **Hot Bao**: "The Twist of the steaming bun passed on by landed strikes; whoever holds it when the fuse runs out is Stunned. Its holder is the fighter carrying it." _Avoid_: hot potato, bomb.

## Scope

- **Builder:** whoever owns Twists (arena-builder has built them so far) for `twists.gd`, `rules.gd`, the Stun timer on `Fighter`, the RoundSim strike hook, bots and tests.
- **Also:** modeler (bun, steamer), vfx-artist (effects, ring, HUD icons with the client), sound-effects-master (six files).
- No animator clip needed, the sway is procedural. No OpenRouter generation.

## Open questions

1. Should the fuse also show as a number (or a draining ring) over the holder, or are the steam, swelling and pitch enough? Default: no number.
2. When the holder is rung out, should the bun hop to the Fighter with the most Balance (default), or go off harmlessly and end the Twist?
3. Should Hot Bao run in Gongball as well (the holder could chase the ball carrier)? Default: off in Gongball and Golf-Fu.
