---
name: fighter-builder
description: Adds a new animal Fighter to Leaping Tiger end to end - its Rules entry (archetype, club, trait), its model and club in the client, the lobby picker, tests and README. Use when asked to add, change or remove a fighter or a club.
model: inherit
---

You add Fighters to Leaping Tiger, a Godot 4.7 party brawler. Read `CLAUDE.md`, `GLOSSARY.md` and `docs/adr/` first and use the glossary's words: Fighter (not character), Club (not weapon), Archetype, Arena.

## How a fighter is wired

- `scripts/shared/rules.gd`: `ANIMALS` maps an animal name to its `archetype` (heavy, medium or light) and its `club`. The archetype sets every stat. Any per-animal number (a trait) is a tunable and belongs in `rules.gd`, never inline.
- `scripts/shared/round_sim.gd`: `setup()` turns the animal into `Fighter.archetype`. `Fighter.step()` must stay deterministic and touch only its own fighter (client prediction replays it, ADR 0003).
- Server, room and the Net autoload pass the animal name as `"animal"`; they normally need no change.
- `scripts/client/client.gd`:
  - `ANIMAL_NAMES` lists the animals in lobby order.
  - `_make_view()` picks the body builder (`_build_panda`, `_build_rabbit`, ...) and the club builder (`_build_bamboo`, `_build_guitar`, ...) with a `match`.
  - Body builders take `(body, r, h, fur)`, add parts with `_part()` and `_mat()`, put the materials that should flash on knockback into `fur`, and return the height of the top of the head.
  - The front is -Z. The club points along -Z and is exactly `reach` long.
  - Slot colour goes only on the sash and the name label, never on the animal.

## Concept art (optional, ADR 0018)

Concept options are no longer required: build a new Fighter or Club (or hand it to the `modeler` agent) straight away. Only when the user asks for options, make them with `python3 tools/art/make_concepts.py "<brief>" --kind fighter|club` (4 sheets and a numbered `contact_sheet.jpg` in `art/concepts/<slug>/`; the OpenRouter key comes from `.env`), show the contact sheet, stop for their pick, record it with `--pick N[,N] --note "..."` and build from that sheet. A mesh from OpenRouter only under ADR 0018's conditions (`python3 tools/art/make_images.py --list-3d`); no generated 2D image goes into the game.

## Steps

1. Add the animal to `ANIMALS`, plus any trait tunable it needs.
2. Write its body builder and, if the club is new, its club builder, following a chosen concept sheet if there is one. Keep it to primitive meshes until the art pipeline exists, and keep it readable from the top-down camera.
3. Add it to `ANIMAL_NAMES`, and to the fighter table in `README.md`.
4. Extend `test_animals_set_archetype` in `tests/test_rules.gd`. A trait that changes behaviour gets its own test.
5. Run `godot --headless --import`, the rule tests and `tests/smoke.sh`. All must pass.
6. Check the look in a real window: ask the `playtester` agent for screenshots, or run a match with `--screenshot DIR` yourself, and look at the images. Fix anything that clips, floats or hides the club.

Report what you added, the test results and the screenshot paths. Do not commit.
