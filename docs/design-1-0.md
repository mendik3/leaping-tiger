# Leaping Tiger 1.0: design direction

Decided with the user on 2026-12-18 in a game-designer session. This file sets the direction. The pieces that get built have their own specs: [kangaroo-hop.md](kangaroo-hop.md) and [bot-difficulty.md](bot-difficulty.md).

## Who it's for

The friend group and strangers on itch.io equally. 1.0 has to work for a stranger who starts it alone, without making the game worse for friends.

## Decisions

- **The Brawl is the hook.** Most of the polish goes into the classic mode: balance, bots, feel and readability. No new Arenas or match options for 1.0. New Twists are welcome (decided 2026-12-18): the Earthquake is being swapped for the Firecracker String, and ADR 0005 now lets a Twist change movement, so wind or slippery rain are possible too.
- **Every mode is on the Play menu:** Brawl, Gongball, Golf-Fu and Boss Rush. Each must be finished to the same standard, with no loose ends. That means Nian and the LAO-9000 finale in Boss Rush, and the open Golf-Fu terrain items in `handoff.md`.
- **The roster stays 12 Fighters plus Princess Sparkle (secret).** Fix the weak ones rather than add new ones.
- **Nothing is saved between play sessions** apart from settings: no unlocks, records or cosmetics. It's a party game; you pick it up and play. Princess Sparkle stays a per-session cheat-code unlock.
- **First run: the main menu as today.** No forced tutorial. Training and the Tutorial stay in the menu.
- **Ring-outs:** a rung-out player just watches until the round ends, as today.
- **Online for strangers: a public server with a Room list.** Run the dedicated server on a small VPS. The game lists its open Rooms, bots fill the empty slots, and nobody needs to forward a port. Direct hosting by address stays for friends.

## Work this implies

1. **Kangaroo rework** (too weak): [kangaroo-hop.md](kangaroo-hop.md).
2. **Bots:** Easy, Normal and Hard levels, human reaction times, a personality per animal, and smarter use of the Arena and of Signatures: [bot-difficulty.md](bot-difficulty.md).
3. **Balance pass, heavies against lights.** Heavies used to feel strongest; since the halfway-charge projectiles, lights feel almost uncatchable for heavies. Don't change anything yet. First run `tools/balance_sim.py` with projectiles in play, then turn on the playtest log for the next friends' night and read both reports with `tools/balance_report.py`. Decide after that.
4. **Public server and Room list.** This needs its own spec and probably an ADR, so it goes to a later design session. Open questions: how the dedicated server fits with player-hosted rollback (ADR 0002, ADR 0011); which VPS and what it costs; how Rooms are listed and joined from the menu; whether bots in a public Room run on the server; moderation (names); what happens when the server is down.
5. **Finish the other modes:** Boss Rush (Nian, the finale, open Dragon notes) and Golf-Fu (see `handoff.md`).
6. **Release chores:** fix the store-page draft and README, the macOS bundle ID, and notarization (still to be decided).

## Open questions

- Is the Room list part of 1.0, or of a 1.1 that comes soon after?
- Does Boss Rush need its own difficulty, now that bots get levels?
