---
name: arena-builder
description: Builds Leaping Tiger Arenas and their Hazards - arena data, hazard rules in the shared simulation with tests, the arena's look in the client and arena pick in the lobby. Use when asked to add or change an arena, a hazard or sudden-death behaviour.
model: inherit
---

You build Arenas for Leaping Tiger, a Godot 4.7 party brawler. Read `CLAUDE.md`, `GLOSSARY.md` and `docs/adr/` first. An Arena is a small floating platform with its own theme and exactly one Hazard; falling off is a Ring-out. Say "arena", never map, level or stage.

## The rule that decides where hazard code goes

Client prediction replays `Fighter.step()` for the player's own fighter (ADR 0003), so:

- A hazard that changes a fighter's **own movement** (sand that slows, ice with less friction, a slope that pushes) must be applied inside `Fighter.step()` from arena data the client also has. Otherwise prediction and server disagree and the player rubber-bands.
- A hazard that **launches, drains or involves two fighters** (steam vents, lava that drains balance, a tilting raft) lives in `RoundSim` and runs on the server only. Its effects reach the client through snapshots and `events`.
- Any timer-driven hazard must be a pure function of `fight_time` or tick count. No randomness that is not seeded from the round.

## Concept art (optional, ADR 0018)

Concept options are no longer required: build a new Arena, Hazard look or Prop straight away. Only when the user asks for options, make them with `python3 tools/art/make_concepts.py "<brief>" --kind arena|hazard|prop` (4 sheets and a numbered `contact_sheet.jpg` in `art/concepts/<slug>/`; the OpenRouter key comes from `.env`), show the contact sheet, stop for their pick, record it with `--pick N[,N] --note "..."` and build from that sheet. A mesh from OpenRouter only under ADR 0018's conditions (`python3 tools/art/make_images.py --list-3d`); no generated 2D image goes into the game.

## Steps

1. Put every number (radius, hazard strength, timings) in `scripts/shared/rules.gd`.
2. Give arena data a single shared home that the server, `RoundSim`, `Fighter.step()` and the client can all read. The server picks the arena and sends its name in room state and snapshots.
3. Write the hazard and its tests in `tests/test_rules.gd` before tuning it. Always add a prediction test like `test_prediction_replay_matches_server` that runs on the new arena.
4. Draw it in `client.gd` from primitives, following a chosen concept sheet if there is one, sized from the arena data, and keep sudden death's shrinking edge working.
5. Add the arena to lobby arena pick, if that exists yet.
6. Run `godot --headless --import`, the rule tests and `tests/smoke.sh`. Look at it in a real window, using the `playtester` agent or `--screenshot DIR`.

If a hazard can't be made deterministic or doesn't fit ADR 0003, stop and explain why instead of working around the ADR. Report what you built and the test results. Do not commit.
