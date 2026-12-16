# Boss Rush is a ladder of Bosses in one Match

Status: accepted (2026-12-11, built on branch `boss-ladder`). It changes ADR 0014's "A Boss Rush Match is that one Round" and the Room's pick of a single Boss.

Boss Rush becomes a ladder: the team fights the Bosses in `Rules.BOSS_ORDER` (planned: boar, octopus, dragon, nian, ai; built so far: boar, octopus, dragon, nian, ai), each on its own arena, sharing one team Stock pool across the whole run (`docs/boss-ladder.md`).

## What was built

- **One Round per rung; the Match is the ladder.** `MatchSim` plays Rounds in `BOSS_ORDER` (`ladder`, `first_rung`, `rung`; `boss_id` is the rung's Boss). Each is a normal Boss Rush Round (ADR 0014 unchanged inside a Round: `RoundSim.boss`, its arena, the Crumbling rim). A won rung starts the next Round on the next Boss's arena; a lost rung ends the Match (`boss_result` "lost"). Beating the last Boss wins it (`boss_result` "won", `match_winner` set). `wins` counts the Bosses beaten this run.
- **The pool lives in `MatchSim`.** `MatchSim.team_pool` starts at `BOSS_TEAM_STOCKS`; at a won rung's end it becomes `RoundSim.team_stocks` plus `BOSS_LADDER_WIN_STOCKS` (1) and is handed to the next `RoundSim.setup`. Every fighter stands again on the next rung with its own Stock, whether or not it was out when the Boss fell. Plain state, so it is saved, restored and checked like the rest.
- **Starting rung.** The Room's `boss_rung` (an index into `BOSS_ORDER`, clamped by `Rules.clean_rung`) goes to `MatchSim.setup(..., Rules.BOSS_LADDER, start_rung)`. The pool starts full at any rung. Nothing is saved between runs.
- **Between rungs.** The won rung's result shows for `ROUND_OVER_TIME` (the banner says "On up the ladder"), then the between-rungs screen (`LadderScreen`: the rungs, the Boss beaten, the Stocks kept plus the win's Stock, the next Boss and its arena) for at most `BOSS_LADDER_BREAK_TIME` (12 s). Each human player's Swing or Parry is a vote to go on (`MatchSim.break_votes`, counted only once the screen is up, and only a press after the player has let go of both buttons, so a Swing held from the fight doesn't count; a player who leaves takes their vote with them); once every one still in has voted the next rung starts, as for the Giant AI's Speech. Bots never vote. The Giant AI's Speech now takes votes the same way (`RoundSim.press_votes`), so the press that skips the between-rungs screen can't also skip the Speech of the Rung it starts. The snapshot carries `lad` ([rung, first rung]) and, between rungs, `brk` ([seconds of the screen so far, votes, humans, next pool]).
- **Single-Boss practice stays.** The Room's Boss picker offers "Ladder" (the default; `Rules.BOSS_LADDER`, which anything unknown falls back to) and then each Boss alone, whose Match is still its one Round. A starting-rung picker shows when the ladder is chosen.
- **Adding a Boss is one line in `BOSS_ORDER`** once its entry in `BOSSES` and its script exist: the ladder, both pickers, the between-rungs screen and the ladder determinism test all read `BOSS_ORDER`.
- **Events.** `round_start` names the Boss and the rung; `round_over` carries the rung's result, the rung and the pool carried; `match_over` the rung it ended on; `ladder_vote` each vote.

## Considered Options

- **One long Round with the arena swapped mid-Round:** one Round end check, but every per-arena thing (Hazard, radius, spawns, camera) would need swapping inside a Round, which nothing supports today.
- **Separate Matches chained by the Room:** no sim changes, but the Stock pool would have to cross Matches outside the simulation, and a rejoin or rollback across the seam would lose it.
