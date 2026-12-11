# Boss Rush is a ladder of Bosses in one Match (proposed)

Status: proposed (2026-12-11), to be settled by the `boss-ladder` build. It changes ADR 0014's "A Boss Rush Match is that one Round" and the Room's pick of a single Boss.

Boss Rush becomes a ladder: the team fights the Bosses in `Rules.BOSS_ORDER` (boar, octopus, dragon, nian, ai), each on its own arena, sharing one team Stock pool across the whole run (`docs/boss-ladder.md`).

## The model (proposed)

- **One Round per rung; the Match is the ladder.** `MatchSim` plays Rounds in `BOSS_ORDER`, each a normal Boss Rush Round (ADR 0014 unchanged inside a Round: `RoundSim.boss`, its arena, the Crumbling rim). A won rung starts the next Round on the next Boss's arena; a lost rung ends the Match. Beating the last Boss wins it.
- **The pool lives in `MatchSim`.** At a rung's end `MatchSim` keeps `RoundSim.team_stocks` (plus `BOSS_LADDER_WIN_STOCKS` on a win) and hands it to the next `RoundSim.setup`. Plain state, so it is saved, restored and checked like the rest.
- **Starting rung.** The Room can start a run at any rung (`boss_rung`), so the long run (about 25 min) can be split over a night. Nothing is saved between runs (as for Secret Fighters).
- **Between rungs.** A short screen shows the rung beaten, the Stocks carried over and the next Boss's title, skippable by every player as the AI's Speech is.
- **Single-boss practice stays.** The Room can still pick one Boss alone (today's mode), which is useful for practising and testing.

## Considered Options

- **One long Round with the arena swapped mid-Round:** one Round end check, but every per-arena thing (Hazard, radius, spawns, camera) would need swapping inside a Round, which nothing supports today.
- **Separate Matches chained by the Room:** no sim changes, but the Stock pool would have to cross Matches outside the simulation, and a rejoin or rollback across the seam would lose it.
