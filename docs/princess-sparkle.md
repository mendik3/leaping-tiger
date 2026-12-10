# Princess Sparkle, the secret unicorn: build spec

Decided with the user on 2026-12-10. Build it end to end from this file. Use the glossary's terms, put every number in `scripts/shared/rules.gd`, and keep everything in `scripts/shared/` deterministic (CLAUDE.md, ADR 0011).

## Who she is

- **Fighter:** a classic rainbow unicorn: white coat, pastel rainbow mane and tail, a spiral pearl horn, sparkles. Not a Qilin.
- **Name and personality:** Princess Sparkle, a vain, dramatic diva who thinks the tournament is her fan club.
- **Archetype:** Medium.
- **Club:** her horn. She holds no club; Swings are horn thrusts and head-tosses. She is the only Fighter without a held club, so the Club code and the model contract need a "no held club, the horn is the club" case.
- **Trait:** "Prance": she walks about 15% faster (a `mods` entry, e.g. `"speed": 1.15`), and you can see it in her gait.
- **Walk:** she walks on all fours like a real unicorn (horse body, four legs, hooves, no hands) and prances around, a high-stepping, bouncy four-legged trot, as her walk animation. She is the only four-legged Fighter; the client animation code must handle that (Swings are horn thrusts and head-tosses).

## Moves

- **Combo** (Rules.COMBOS style, like the others): two pokes with her horn, then a dash through.
  - Third hit, the dash: she dashes through the opponent and ends up behind them. They are launched back, toward where she came from (opposite her dash direction). It is a turnaround finisher.
  - The dash moves her the way a Flash Cut does (she passes through); keep it a Combo hit, not a Flash Cut.
- **Halfway-charge projectile:** a heart-shaped sparkle, a pink crystal heart (see docs/halfway-charge-projectiles.md for how the others work).
- **Signature: Horn Beam.**
  - She rears up for a short Telegraph.
  - Then a long rainbow beam fires from her horn along the aim for about 1 s. It pushes everyone in it steadily away from her, and she can steer it a little.
  - It is strongest as an edge tool.
  - It must follow the Signature rules: a Parry, Dodge, Armor, teammates and Smash work as for other Signatures (read how Monsoon Trumpet's cone and Ping-Pong Smash's lane are done in RoundSim).

## The secret unlock

- In fighter select, typing `eternalflame` on the keyboard unlocks her. So does the d-pad sequence Up Up Down Down Left Right Left Right on a gamepad.
- **Per session only:** nothing is saved to settings. After a restart she is hidden again until the code is entered.
- **Unlock fanfare:** a sparkle sound, a rainbow flash on the select screen and her neigh. Then her card appears in the gallery.
- **Locked means:** not in that player's fighter select, and bots never pick her. Training does not offer her as the dummy.
- **Online:** another player can still see her in a match (every build has her); only picking her needs the unlock on your own client. The Room/host must accept her as a valid animal from any player.

## Who builds what (project agents in `.claude/agents/`)

1. **`fighter-builder`:** her Rules entry (ANIMALS, SIGNATURES, COMBOS, projectile, trait), the Signature and Combo dash in the shared sim with tests (`tests/test_rules.gd` and the rollback determinism test across animals), the lobby picker, the hidden/unlock logic (keyboard and d-pad, per session), README's fighter table and the glossary. Run the import after adding any `class_name`.
2. **`modeler`** (Blender, on its own branch, review sheets, waits for review):
   - her model, rigged like the other Fighters (see `art/blender/`), with the horn as her club and a prancing walk cycle;
   - her heart-sparkle projectile model.
3. **`sound-effects-master`:** all her move sounds: horn pokes, dash-through, Horn Beam charge and beam loop, the heart projectile cast and impact, the unlock sparkle.
4. **`voice-actor`:** her own vocal sounds: diva neighs, the unlock neigh, cries for the Signature, Ring-out and wins.
5. Wire the models and sounds in once they're reviewed. Run `rules-reviewer` before committing.

Done means: the rule tests pass, `TIMEOUT=600 tests/smoke.sh` passes, and she has been playtested.
