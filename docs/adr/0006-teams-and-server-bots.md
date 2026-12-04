# Teams are a RoundSim rule; bots run on the server

A Room can play Teams mode (2 vs 2, Team Red and Team Jade). Team membership is handed to `RoundSim` at round setup (`teams`: fighter id -> team), and one check, `RoundSim.is_ally(a, b)`, sits at the top of every path by which one fighter affects another: `_swing`, `_strike` (so parries too), `_can_reach` (signature areas, the Tongue Lash lane, dash contacts) and `_shove` (signature shockwaves). Teammates pass through each other's strikes: no hit, no parry turn-back, no balance loss, no knockback. Sumo body-shoving between overlapping teammates stays, because it is collision, not an attack. Twists and hazards come from no fighter, so they hit everyone. `Fighter.step()` knows nothing of teams, so prediction (ADR 0003) is unchanged. A team wins the round once only its fighters are left (with the usual draw window), and the match goes to the first team to win `Rules.WINS_TO_MATCH` rounds. Each member's `wins` mirrors their team's score, so the HUD needs no second scoreline.

Bots that fill a Room ("Add bot") are fighters the Room itself plays: the server feeds them inputs from `BotBrain` (shared with the `--bot` test client) instead of an `InputQueue`, before `RoundSim.step()`. This follows ADR 0002, where the server already decides everything. A bot has no network peer, so it needs no prediction and no snapshots. Bot ids count down from `Rules.BOT_ID_BASE` (-1000), so they can never clash with ENet peer ids (always positive) or the -1 "nobody" value. A Room left with only bots closes.

## Considered Options

- **Bots as extra client processes** (what `--bot` does for tests): this needs a machine to run them and a connection per bot, and it is no good as a button in the Room.
- **Friendly fire on, with teams only for scoring**: simpler, but the request was that teammates cannot hurt each other, and spin swings in a 2 vs 2 would hit your partner all the time.
- **A team check in each signature's code**: the Signature effects keep growing, and a single helper checked at the shared choke points (`_strike`, `_can_reach`, `_shove`) is harder to miss. Any new effect on another fighter must call `is_ally`.
