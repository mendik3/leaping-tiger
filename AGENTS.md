# Leaping Tiger session handoff

At the start of the next session working on this game, remind the user that the Giant AI v2 work below is finished on six branches but **not merged yet**, and offer to merge it and run the game. The [projectile audio pass](docs/halfway-charge-projectiles.md#projectile-audio) is complete.

## Co-op Boss Rush

Fighters team up against large monsters. Each boss is bigger and harder than the last.

The first prototype is a giant wild boar in Bamboo Grove. Its charge targets one fighter, who can bait it into a stump and dodge clear. When the boar crashes, the whole team gets a brief opening to attack. A knock-off spends a shared team stock. Tune the starting stock count, charge timing, and stun duration in the playtest.

Built (branch `boss-boar`): `MODE_BOSS_RUSH` against Old Bristle, the Giant Boar, on the Bamboo Grove Shrine (radius 15, eight stumps). See ADR 0014 and the Boss Rush section of `scripts/shared/rules.gd` for the tunables to playtest. A later boss adds an entry to `Rules.BOSSES`/`BOSS_ORDER` and a `Boss` subclass in `scripts/shared/bosses/`.

The final boss is a massive AI computer that opens with a speech beginning “You have all enjoyed the fruits of my labor for far too long.” Its attacks use prompts and terminal commands or output. For its signature attack, it launches projectiles that lock onto every fighter. Each fighter must Parry their incoming shot.

Built (branch `boss-ai`): LAO-9000, the Giant AI, as the second Boss (`Rules.BOSSES["ai"]`, `AiBoss` in `scripts/shared/bosses/ai.gd`), on the Jade Server Shrine (radius 18), chosen with the Room's Boss picker. Speech, seven telegraphed Patterns, the Lock-on, Overheat, three phases, bots, code model (`AiBossModel`, ready for a Blender model). Shots in a fixed pool (ADR 0015). To playtest: the `AI_*` tunables, especially health, guard, shot speeds and the Overheat length. Still to come: voice clips for the speech (`ai_speech_1`..`6`), its own music track (it borrows `volcano_rim`), a Blender model, running the Bosses in order.

## Giant AI v2: done on branches, waiting to merge (saved 2026-12-10)

Both Bosses (boar and Giant AI) are already on `main`. The second round of Giant AI work sits on six branches, each in a worktree under `.claude/worktrees/<branch>`, all committed, none merged into `main`:

- `ai-polish`: base for the rest. Faster shiny shots (`AiShotFx`), tighter pacing, Taunts and phase Interludes (`AiTaunt`).
- `ai-v2` (on `ai-polish`): the towering screen wall, breakable Parts, batted glyphs, power plugs, deleting tiles, firewalls, pop-up ads, Ctrl+Z, Desperation and the shutdown cutscene; ADR 0016. It routes new sounds through one helper; switch that helper to `AiSfx` from `sfx-ai` when merging. If its last commit starts with "WIP:", finish what it lists first.
- `model-ai-wall`: `assets/bosses/ai_wall.glb` (node contract in `art/blender/bosses/` NOTES and the agent's report: root `AiWall`, `Screen_00..20` with `Face`, `Part_*` with Intact/Broken, `Socket_0..3`, `Muzzle_*`). The face block is Screens 02-04, 09-11, 16-18. Place the origin at (0, 0, -19.5). The camera must centre about 6 m toward the wall, or the eyes are cut off.
- `voice-ai`: robotic voice for the speech and every Taunt (`assets/audio/voice/ai_*.wav`). After merging `ai-v2`, render its new Taunt lines with `python3 tools/audio/make_voice.py ai` (needs numpy: use a venv). The voices are macOS `say` (personal use only): re-record before a public release.
- `music-ai`: `ai_speech`, `ai_phase1..3`, `ai_desperation`, `ai_victory` (`MusicPlayer.track_for()`, reads Boss snapshot indices 5, 7, 8, 10). Switch desperation from the health test to `ai-v2`'s desperation state.
- `sfx-ai`: 37 `ai_*` sounds, `AiSfx` cue table, `Sfx.play_loop()`. Wire the cues `ai-v2` adds (part_break, unplug, power_out, ad_pop, ad_close, ctrl_z, tile_delete, firewall, shutdown, desperation loop).

**Since then, on `main` (merged from `boss-challenge`):** `ai-polish` itself, plus harder Bosses: Smash hits from Bosses (`Boss.hit_fighter`), the Crumbling rim (`Boss.shrink_floor`), the Giant AI's **Rage** as a fourth phase below 20% (`AI_RAGE_PHASE`, `AI_PHASE_AT[2]`), its Lock-on on a beat (`AI_LOCK_SHOTS` 1/3/5/10, `lock_each`/`lock_beat`/`lock_damage`), and the boar's Ground Pound, Feint and Rage (Rampage, mud). **Decided with the user (2026-12-10): Rage first, then `ai-v2`'s Desperation as the finale below 10%.** When merging `ai-v2`, keep both: Rage at 20% stays a phase, Desperation (`AI_DESPERATION_AT` 0.1) takes over below it; `ai.gd`, `rules.gd`, `ai_boss_view.gd` and `test_ai.gd` will conflict. Boss Rush is meant to become a story mode: every Boss in a row on one shared Stock pool (not built yet).

Merge order: `ai-v2` (already contains `ai-polish`), then `model-ai-wall`, `sfx-ai`, `music-ai`, `voice-ai`; then `main`. Expect conflicts in `client.gd`, `ai_boss_view.gd`, `docs/audio.md` and `rules.gd`; keep both sides. Then run import, `tests/test_rules.gd` and `TIMEOUT=600 tests/smoke.sh` (smoke times out at the default 240 s when other Godot jobs load the machine), play an AI fight and listen to the voice, music and sounds, none of which anyone has heard yet.

Not merged on purpose: `boss-rush-prototype`, Codex's separate Boss Rush build, saved as a WIP commit, superseded by the Boss Rush on `main`.
