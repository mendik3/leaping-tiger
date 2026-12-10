# Leaping Tiger session handoff

At the start of the next session working on this game, remind the user that the full Giant AI build is merged into `main` (see below) and needs a playtest by ear and by hand. The [projectile audio pass](docs/halfway-charge-projectiles.md#projectile-audio) is complete.

## Co-op Boss Rush

Fighters team up against large monsters. Each boss is bigger and harder than the last.

The first prototype is a giant wild boar in Bamboo Grove. Its charge targets one fighter, who can bait it into a stump and dodge clear. When the boar crashes, the whole team gets a brief opening to attack. A knock-off spends a shared team stock. Tune the starting stock count, charge timing, and stun duration in the playtest.

Built (branch `boss-boar`): `MODE_BOSS_RUSH` against Old Bristle, the Giant Boar, on the Bamboo Grove Shrine (radius 15, eight stumps). See ADR 0014 and the Boss Rush section of `scripts/shared/rules.gd` for the tunables to playtest. A later boss adds an entry to `Rules.BOSSES`/`BOSS_ORDER` and a `Boss` subclass in `scripts/shared/bosses/`.

The final boss is a massive AI computer that opens with a speech beginning “You have all enjoyed the fruits of my labor for far too long.” Its attacks use prompts and terminal commands or output. For its signature attack, it launches projectiles that lock onto every fighter. Each fighter must Parry their incoming shot.

Built (branch `boss-ai`): LAO-9000, the Giant AI, as the second Boss (`Rules.BOSSES["ai"]`, `AiBoss` in `scripts/shared/bosses/ai.gd`), on the Jade Server Shrine (radius 18), chosen with the Room's Boss picker. Speech, seven telegraphed Patterns, the Lock-on, Overheat, three phases, bots, code model (`AiBossModel`, ready for a Blender model). Shots in a fixed pool (ADR 0015). To playtest: the `AI_*` tunables, especially health, guard, shot speeds and the Overheat length. Still to come: voice clips for the speech (`ai_speech_1`..`6`), its own music track (it borrows `volcano_rim`), a Blender model, running the Bosses in order.

## Giant AI: the full build is on `main` (merged 2026-12-10)

`main` has everything: `ai-polish`, `ai-v2` (screen wall, Parts, Bat, plugs and Power out, deleted tiles, firewalls, pop-up ads, Ctrl+Z, Desperation, shutdown), `model-ai-wall` (`assets/bosses/ai_wall.glb`), `sfx-ai` (`AiSfx`), `music-ai`, `voice-ai` (all Taunts voiced, the new ones too), and `boss-challenge` (Rage as phase 4 below 20%, rhythm Lock-on, Smash hits, Crumbling rim). Order of the finale: Rage below 20%, then Desperation below 10%. `AI_FLOOR` was eased to 18/17/16/15 so the rim never crowds the wall (radius 13).

Still to do: play it and listen. Nobody has heard the voice, music or sounds in a real fight. Re-record the voice before a public release (macOS `say` is personal use only). Known polish: the panic text shows twice during Desperation (the HUD line and the prompt over the wall); the sim's Part zones (`AI_PART_COL`) don't line up exactly with the model's fans; bots win a bit easily; Boss Rush as a story mode (every Boss in a row on one Stock pool) isn't built.

Not merged on purpose: `boss-rush-prototype`, Codex's separate Boss Rush build, saved as a WIP commit, superseded by the Boss Rush on `main`.
