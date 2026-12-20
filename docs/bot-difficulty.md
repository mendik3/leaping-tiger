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
- Respect every Hazard's warning through `Hazard.bot_avoid()`, and every Twist (stay away from coconut shadows, keep out of a Firecracker String's lane and off its unpopped crackers, head inward from the edge in an Earthquake, keep away from the Hot Bao's holder (`Twists.bot_avoid()`, scaled by `BotBrain.twist_heed`), go for the Golden Peach). Holding the Hot Bao, it chases the nearest opponent it can tag with quick Swings (at most `BAO_BOT_CHASE_CHARGE`) and backs off during the pass lock; any bot goes for a Stunned opponent first (`BOT_STUNNED_PULL`).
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

## Built (2026-12-19, branch `bot-levels-brain`)

**Where.** `scripts/shared/bot_brain.gd`: `think()` plays the Brawl (`_brawl()` and helpers) at `BotBrain.level` (`Rules.BOT_LEVEL_NAMES`, default `Rules.BOT_DEFAULT_LEVEL` = `"normal"`; an unknown name plays as the default). The numbers are in `rules.gd`: `BOT_LEVELS` (per level), `BOT_PERSONAS` (per animal) and the `BOT_*` tunables after them. Boss Rush, Golf-Fu, Gongball and every Training dummy (including "Fights back", any Round with `sim.practice`) still play their own bots, not the Brawl's (Golf-Fu's reads the level only for how keen it is to fight on the way and how long its shots are, `Rules.GOLF_FU_BOT_LEVELS`); the new Brawl draws its dice from a second RNG (`_brng`) so the old bots draw exactly as before (a test checks them tick for tick against the frozen bot).

**How it plays.**
- It sees each opponent's state a reaction delay late (level's `react` ± `jitter`, never under `BOT_REACT_FLOOR`, 150 ms); a Hazard's and Twist's danger too. Charge levels are read from what it saw, run on by the delay.
- No Parry, Dodge or Flash Cut sooner than the floor after an opponent's charge becomes a threat (the harness's own definition).
- Once per threat (any opponent's charge, Combo or Signature strike winding up; the soonest first) it decides by its animal's weights: Parry, Dodge (only where the Dodge stays on the floor), step back, or hit first. A Parry is pressed so its window centres on the moment it reads the hit landing (it expects a charge in reach to go at about `BOT_PARRY_GUESS`), off by its level's `parry_error` and `parry_late`; a missed Parry may be followed by another. Projectiles are noticed after the delay, then Parried as they arrive or stepped away from.
- It takes openings it sees (a whiff, a spent Parry, a Flash Cut's or a shot's stand-still) with a quick blow, by the level's `opening` chance, and may hold its charge through a Parry it sees (`bait`).
- Every so often (the level's `tempo`) it chooses its next move: its Signature at a good moment (or a poor one, `sig_waste`), a dash through a prop to awaken it, in for a blow (a walked-in Combo or a Swing charged quick, past half or full), a Flash Cut, or a shot from range. `mistake` makes some Swings whiffs out of reach or mistimed, and some Parries wild.
- It keeps its animal's spacing, circles to stand between its target and the middle (more so when ahead or low on Balance; `craft` scales it), keeps `BOT_EDGE_MARGIN` from the edge (more in a Gong of Fury), steers out of Hazards, coconut shadows, a Firecracker String's lane and an Earthquake's rim, goes for a Golden Peach it is nearest to, and below `BOT_LOW_BALANCE` keeps toward the middle.
- Signature "good moments": a dash or the Iron Wall Charge with the target in its path (or two caught by the stomp) and a safe path; Catch of the Day down the line; Ping-Pong Smash in its lane; Monsoon Trumpet with someone in the cone; Bounce Bounce Pounce from inside the edge; Hair Clone under pressure or to sneak round; Lotus Dance as an answer to a blow it reads coming; Pouch Punch where the bound lands by the target and not off the edge; Power Chord and Umbrella Glide onto a target on the floor; Cheesy Scurry close in or to slip away; Horn Beam with the target outward of it. Its Recovery only when the Knockback would carry it off.
- Tests: `tests/net/test_bot_level_brains.gd` (tables, reaction floor with some Parries failed, same seed same inputs at every level, no own-move falls on every Arena, other modes unchanged, charged Swings, shots and Flash Cuts with inputs 1 and 3 ticks late).

**Measured** (seed 1, `--reps 1 --ffa 0` versus; 1v1 every animal pair, every Arena, both seatings). Level against level is measured with both bots' inputs one tick late (`+lag=34`), as in every real match (Room input delay); against the frozen bot without:

| | win rate | Elo | average round |
|---|---|---|---|
| Hard over Easy (both 1 tick late) | 93.1% | +452 | 63.1 s |
| Hard over Normal (both 1 tick late) | 76.2% | +202 | 69.7 s |
| Normal over Easy (both 1 tick late) | 80.7% | +248 | 74.1 s |
| Normal 1 tick late over Normal on time | 41.1% | -63 | 82.3 s (before the level retune) |
| Easy over frozen | 43.7% | -44 | 73.3 s |
| Normal over frozen | 73.3% | +175 | 67.7 s |
| Hard over frozen | 90.0% | +382 | 60.7 s |

Normal against itself 1 tick late: 76.5 s a round, 1% Sudden death (the old bot: 66.8 s, but 2-11% of its Ring-outs were its own falls). Before the input-delay fix the same run gave 99.5 s, 18% Sudden death and no Flash Cuts at all: every planned Swing was let go the tick after it was pressed.

The table below is from the first build (before the input-delay fix and retune), kept for the shape of play:

How they play (against the frozen bot; Parry land% depends on the opponent, so the level-vs-level rows are the fairer comparison: Easy 39%, Normal 46-48%, Hard 50-51%):

| | Easy | Normal | Hard | frozen |
|---|---|---|---|---|
| Parries per minute, landed | 2.0, 26% | 4.1, 30% | 4.6, 35% | 5-8, 37-44% |
| Reaction: median, minimum, under 150 ms | 433, 167 ms, 0% | 367, 167 ms, 0% | 300, 167 ms, 0% | 100, 0 ms, 62-67% |
| Dodges per minute | 1.8 | 3.4 | 3.7 | 11.3 |
| Whiffs punished | 34% | 41% | 43% | 25-29% |
| Falls it caused itself (own move) | 0.6% (0.0%) | 0.9% (0.0%) | 1.4% (0.0%) | 2-6% (0.1%) |
| Time near the rim | 6.4% | 4.2% | 4.5% | 6-8% |

Animal fairness (`--reps 3 --ffa 0`, each level against itself with inputs 1 tick late; per-animal noise is up to ~9 points):
- Hard 1v1: 36.1 (unicorn) to 67.7 (panda), Crane 66.6; a little wider than today's bot (36.0 to 62.5).
- Normal 1v1: 35.2 (mouse) and 36.8 (unicorn) to 68.4 (frog) and 61.0 (duck); before this pass 26.1 (mouse) and 27-33 (crane) to 71-73 (rabbit, frog). Signatures are less keen (Rabbit, Frog, Kangaroo, Tiger, Bear), Signature Telegraphs (dash, burrow, flurry, bounce, beam, strike) are read and answered, and the Crane's Lotus Dance is now one of its answers to a blow rather than a tempo choice.
- The Mouse stays lowest at Normal (35%) after its Cheesy Scurry was kept to 2 m and it was given more full charges (`full` 0.6). The old bot's Mouse won 54%, so it is how the bots play it, not (only) the fighter; open for the balance pass.
- Personalities show in `--by-animal` (Hard): the Crane and the Panda Parry most (8.6 and 8.5 a minute), the Crane Dodges a lot (5.9) but punishes few whiffs (20%); Rhino and Bear Parry seldom (about 3 a minute) and stand closest (13% of the time inside 0.8 reaches); the Elephant is almost never more than 4 reaches off (4%); the Rabbit, Mouse and Duck keep 2-4 reaches off (43-45% of the time) and Dodge and Flash Cut most.

## Decided

- Boss Rush keeps its own tuned bots for now; Training's dummies (all of them, "Fights back" too) stay as they are.
- The default level is Normal.
