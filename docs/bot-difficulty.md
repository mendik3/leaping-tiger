# Bots: difficulty levels, human reactions and personalities

Decided with the user on 2026-12-18 in a game-designer session. For whoever takes on `scripts/shared/bot_brain.gd`. Bots run in the shared sim (ADR 0006, ADR 0011), so everything here must stay deterministic: randomness only from the bot's own seeded RNG, no clock.

## The problem

The user's verdict is that the bots are too easy, too cheap, robotic and dumb, all at once. Today each bot rolls a chance on every tick (`SWING_CHANCE`, `PARRY_CHANCE`, `DODGE_CHANCE`, `SIG_CHANCE`...). The result is:

- **Cheap:** when a roll succeeds it reacts on the very tick a threat appears, which reads as a frame-perfect Parry or Dodge.
- **Easy:** most ticks the roll fails, so it ignores obvious openings.
- **Samey:** every animal uses the same chances.
- **Dumb:** Hazards and Twists are only partly avoided, and Signatures fire at nothing.

## Decisions

### Three levels: Easy, Normal, Hard

Chosen in Quick match (one level for all bots) and per bot slot in a Room. The levels live in a table in `rules.gd` (for example `BOT_LEVELS`), and every number below is a starting point.

| | Easy | Normal | Hard |
|---|---|---|---|
| Reaction delay (sees threats late) | ~450 ms | ~280 ms | ~180 ms |
| Delay jitter | ±150 ms | ±100 ms | ±60 ms |
| Parry timing error | wide | medium | tight, never perfect every time |
| Reads Telegraphs and projectiles | rarely | mostly | always |
| Takes an opening it sees | sometimes | usually | nearly always |
| Mistakes on purpose (whiffs, mistimed charges) | often | sometimes | rarely |

### Human reactions, not dice

Replace "react the tick it happens" with a **reaction delay**. The bot notices a threat (an opponent charging, a projectile, a Telegraph, a Hazard warning) only after its level's delay plus jitter, then decides. A Parry is aimed at the moment the hit will land, with a timing error drawn from its level, so Hard bots Parry often but not perfectly and Easy bots are mostly late. No level ever reacts faster than about 150 ms.

### A personality per animal

Each animal gets a small profile in `rules.gd` that shapes how its bot plays: how aggressive it is, its preferred distance, how keen it is to Dodge or Parry, and when it uses its Signature. Examples to start from:

- **Rhino, Bear:** walk straight in and trade hits; Parry seldom.
- **Elephant:** keeps at the tip of its long reach.
- **Mouse, Rabbit, Duck:** hit and run, keep their distance, fire projectiles from range.
- **Crane:** patient; waits for a whiff and counters.
- **Monkey:** sneaky; uses the decoy to come in from behind.
- **Kangaroo:** bounds in from about 4 m once the hop rework lands ([kangaroo-hop.md](kangaroo-hop.md)).
- **Tiger:** the all-rounder, a balanced baseline.

### Smarter with the Arena

- Never Dodge, Flash Cut or bound toward an edge it would fall off (generalise `CUT_EDGE_MARGIN` to every move that travels).
- Respect every Hazard's warning through `Hazard.bot_avoid()`, and every Twist (stay away from coconut shadows, keep out of a Firecracker String's lane and off its unpopped crackers, head inward from the edge in an Earthquake (`Twists.bot_avoid()`, scaled by `BotBrain.twist_heed`), go for the Golden Peach).
- Fight toward the middle when low on Balance, and push opponents toward the edge when ahead.

### Better Signatures

Each Signature kind gets a "good moment" test instead of a flat chance: a Shockwave when two or more opponents are close; a lane move when someone is in the lane; a buff or escape when the bot is low on Balance or under pressure; a Recovery only when it would actually save the bot. Easy bots sometimes waste it, Hard bots almost never do.

## Tests a builder should write

- A Hard bot's Parries are never earlier than the reaction floor, and it fails some of them.
- Deterministic: the same seed gives the same bot inputs on every peer (rollback test).
- A bot never Dodges, Cuts or bounds off the Arena in a long bot-only run on every Arena.
- Balance sim: Hard bots beat Easy bots clearly, and Normal sits between them. A human-like win rate for Normal is a playtest question.

## Open questions

- Does Boss Rush take the same levels, or keep its own tuned bot behaviour?
- Should Training's dummy offer the three levels as well?
- The default level for a new player's Quick match (proposed: Normal).
