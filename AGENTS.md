# Leaping Tiger session handoff

At the start of the next session working on this game, remind the user about the co-op Boss Rush prototype below. The [projectile audio pass](docs/halfway-charge-projectiles.md#projectile-audio) is complete.

## Co-op Boss Rush

Fighters team up against large monsters. Each boss is bigger and harder than the last.

The first prototype is a giant wild boar in Bamboo Grove. Its charge targets one fighter, who can bait it into a stump and dodge clear. When the boar crashes, the whole team gets a brief opening to attack. A knock-off spends a shared team stock. Tune the starting stock count, charge timing, and stun duration in the playtest.

Built (branch `boss-boar`): `MODE_BOSS_RUSH` against Old Bristle, the Giant Boar, on the Bamboo Grove Shrine (radius 15, eight stumps). See ADR 0013 and the Boss Rush section of `scripts/shared/rules.gd` for the tunables to playtest. A later boss adds an entry to `Rules.BOSSES`/`BOSS_ORDER` and a `Boss` subclass in `scripts/shared/bosses/`.

The final boss is a massive AI computer that opens with a speech beginning “You have all enjoyed the fruits of my labor for far too long.” Its attacks use prompts and terminal commands or output. For its signature attack, it launches projectiles that lock onto every fighter. Each fighter must Parry their incoming shot.

Built (branch `boss-ai`): LAO-9000, the Giant AI, as the second Boss (`Rules.BOSSES["ai"]`, `AiBoss` in `scripts/shared/bosses/ai.gd`), on the Jade Server Shrine (radius 18), chosen with the Room's Boss picker. Speech, seven telegraphed Patterns, the Lock-on, Overheat, three phases, bots, code model (`AiBossModel`, ready for a Blender model). Shots in a fixed pool (ADR 0015). To playtest: the `AI_*` tunables, especially health, guard, shot speeds and the Overheat length. Still to come: voice clips for the speech (`ai_speech_1`..`6`), its own music track (it borrows `volcano_rim`), a Blender model, running the Bosses in order.
