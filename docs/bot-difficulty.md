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

## Measuring a bot

`tools/balance_sim.py` plays bot-only rounds headless and measures two things.

**Which bot is stronger.** `--brains A,B` plays them against each other: every animal against every animal (mirrors included), on every Arena, each bot in each seat with the same round seed, plus four-fighter FFAs seated A,B,A,B. It prints A's win rate over B with its 95% margin and the Elo gap. Bots: `today` (`scripts/shared/bot_brain.gd`), `frozen` (`tools/bench/bot_brain_frozen.gd`, today's bot kept as it was on 2026-12-19, the fixed yardstick; never change its behaviour), `easy`, `normal`, `hard` (`bot_brain.gd` at that level; `today` is its default level), `+lag=MS` (any bot with its inputs MS ms late, a crude slower one) and `+KEY=N` (one of a level's `Rules.BOT_LEVELS` numbers changed for a tuning run, e.g. `normal+tempo=0.9`).

```sh
python3 tools/balance_sim.py --reps 1 --ffa 600 --brains today,frozen          # the new bot against the old one
python3 tools/balance_sim.py --reps 3 --ffa 600 --by-animal --save new.json \
    --compare tools/bench/bots_baseline_2026-12-19.json                        # how it plays, then against the baseline
```

**How it plays.** Every run prints, per bot (and per animal with `--by-animal`): Parries per minute and how many land; how many threats (an opponent charging in reach while it is free to act) it answers and how fast (median, minimum and the share under 150 ms, the reaction floor); Dodges and Flash Cuts per minute; how many whiffs near it it punishes; Signatures that land; falls it caused itself (and how many its own Dodge, Cut or Signature carried it off); time near the rim; spacing in multiples of its reach. A Swing that strikes only a prop counts as a whiff.

**Today's bot (the baseline, `tools/bench/bots_baseline_2026-12-19.json`, seed 1, commit aff0b36):**

| | today |
|---|---|
| Parries per minute, landed | 11.1, 25% |
| Threats answered (charges in reach while it was free to act) | 28% |
| Reaction: median, minimum, under 150 ms | 100 ms, 0 ms, 67% |
| Dodges per minute | 11.4 |
| Whiffs punished | 22% |
| Signatures that land | 77% |
| Falls it caused itself | 5.7% (0.1% from its own move) |
| Time near the rim | 8.9% |

Every animal plays the same (Parries 10-12 a minute, 65-70% of reactions under 150 ms); only spacing differs a little (Elephant, lights). The Crane punishes 4% of whiffs, the Rabbit 44%.

**Noise.** Behaviour figures move less than 0.5 points between seeds 1 and 2. Per-animal win rates at `--reps 3` move up to 9 points, so a single animal's win rate needs more reps or several seeds before it means anything. A versus run at `--reps 1` gives a win rate ±1.9 points. As a check, `today,frozen` gives exactly 50.0%, and `today,today+lag=300` gives 83% (Elo +275): the harness tells a slower bot apart.

**Caveats.** Today's bot Parries and Dodges at random, so some of its "reactions" are presses it would have made anyway: its 0 ms minimum and 67% under 150 ms are partly luck, but that is what a player sees, and the new bots must not show it. In a 1v1, seat 1 wins 53% and in an FFA 21% (fair: 50% and 25%), so compare bots only with both seatings (versus does that).

## Open questions

- Does Boss Rush take the same levels, or keep its own tuned bot behaviour?
- Should Training's dummy offer the three levels as well?
- The default level for a new player's Quick match (proposed: Normal).
