# The Boss Rush ladder: build plan

Decided with the user on 2026-12-11. Boss Rush becomes a ladder of five Bosses fought in order, with LAO-9000 as the finale. Each Boss has its own spec; this file holds what they share and how the work is split. Use the glossary's terms, put every number in `scripts/shared/rules.gd`, and keep everything in `scripts/shared/` deterministic (CLAUDE.md, ADR 0011). The ladder changes ADR 0014 ("a Boss Rush Match is that one Round"); see the draft `docs/adr/0021-boss-rush-is-a-ladder.md`.

## The ladder

| Rung | Boss (id) | Arena (id) | Theme | What it tests | Spec |
|---|---|---|---|---|---|
| 1 | Old Bristle, the Giant Boar (`boar`) | Bamboo Grove Shrine (`grove_shrine`) | giant animal | positioning, baiting | as built |
| 2 | Master Eight-Iron, the Giant Octopus (`octopus`) | The Drifting Junk (`junk_deck`) | giant animal | Swing timing, teamwork | `docs/boss-octopus.md` |
| 3 | Lady Lung, the Pearl Dragon (`dragon`) | Sea of Clouds (`cloud_sea`) | mythic spirit | golf aim, footing | `docs/boss-pearl-dragon.md` |
| 4 | The Marionette Nian (`nian`) | Shadow Puppet Stage (`puppet_stage`) | half beast, half machine | Parts, golf aim, teamwork | `docs/boss-nian.md` |
| 5 | LAO-9000, the Giant AI (`ai`) | Jade Server Shrine (`server_shrine`) | machine | Parry timing, reading Patterns | as built |

The names of the three new Bosses and their arenas are working names; the user may rename them.

- **The team Stock pool carries over.** Stocks lost on one rung stay lost; beating a Boss adds `BOSS_LADDER_WIN_STOCKS` (1) to the pool. The pool starts at `BOSS_TEAM_STOCKS`.
- **A run is about 25 minutes**, so each new Boss is tuned for about 5 minutes with a full team (its health, its openings).
- **Each Boss has its own personality.** The boar is earnest, the octopus a snobbish golf pro, the dragon vain and playful, the Nian a jerky, silent puppet, and the AI a smug terminal.
- **The old Bosses don't change.** Old Bristle stays exactly as it is.

## The story: LAO-9000 is the puppet master

Its corruption grows subtly as the team climbs:

- **Boar:** nothing.
- **Octopus:** once, at its Rage, one eye flickers green for a moment.
- **Dragon:** its Pearl glitches: now and then it flickers with green terminal glyphs, more often in its Rage.
- **Nian:** green cables run from its limbs up into the sky in plain sight. When it collapses, a huge green eye opens in the clouds above the stage and types LAO-9000's first line. That leads straight into the finale.

## Shared contracts (so every agent's work fits together)

For a Boss with id `<id>`:

- **Model:** `assets/bosses/<id>.glb` with an `AnimationPlayer` and the clips its spec lists (exact names). Its `.blend` and build script go in `art/blender/bosses/`. Front is -Z. A code model must stand in until the `.glb` is approved, as `BossView` does for the boar.
- **Arena pieces** (deck, clouds, stage) are modeled too when the spec says so, in `assets/arenas/<arena id>/`. The client must fall back to primitives without them.
- **Music:** `assets/audio/music/boss_<id>.ogg` is the fight loop, and `boss_<id>_sd.ogg` is its Rage layer, played in lockstep and faded in as for `boss_boar` (`docs/audio.md`). The tempo and key are free but must sit with the rush's chip-versus-band sound. `Rules.BOSSES[<id>].music` names the track.
- **Sound effects:** `assets/audio/sfx/<id>_<what>.wav`, one per sim event the spec lists, made by `tools/audio/make_sfx.py` and documented in `docs/audio.md`. The client plays the sound when that event arrives. A missing file must be silently skipped.
- **Events:** the spec's event names are the contract between the sim, the client and the sound. Don't rename them without updating the spec.

## Who builds what, stage by stage

Each stage (one Boss) is built by a team of project agents (`.claude/agents/`), each in its own worktree and branch off `main`:

1. **`boss-builder`** (branch `boss-<id>`): the Boss in the shared sim (`scripts/shared/bosses/<id>.gd`), its `Rules.BOSSES` entry and tunables, tests, the bot behaviour against it, `BossView`/HUD wiring, event→sound and music wiring, glossary terms.
2. **`arena-builder`** (branch `arena-<arena id>`): the Boss's arena, i.e. its Hazard (the deck tilt, the drifting clouds, the stage and firecracker spawns), its tunables and tests, and its look in the client. It coordinates with the spec's "Boss ↔ arena interface" section and doesn't build the Boss itself.
3. **`modeler`** (branch `model-<id>`): the Boss's `.glb` with its clips, plus the arena set pieces the spec lists. It delivers review sheets and waits for review.
4. **`sound-effects-master`** (branch `sfx-<id>`): every sound in the spec's sound list.
5. **`music-composer`** (branch `music-<id>`): `boss_<id>` and its Rage layer.
6. **`vfx-artist`** (branch `vfx-<id>`): the Boss's Telegraphs and danger zones, hit and Rage effects, and its Hazard's effects, drawn from the sim's state and events.
7. **`balance-tuner`** (after the Boss is playable): sets its difficulty with `tools/boss_bench.gd` so bots can beat it slowly and lose to it, by changing its tunables only.

Optional later: `voice-actor` for the Boss's own cries (the octopus's snooty "tsk", the dragon's laugh).

**The ladder itself** (ADR 0021: rung order, Stock carry-over, the screens between rungs, starting a run at a rung) is built once, by a `boss-builder` on branch `boss-ladder`, before or alongside the first new Boss.

**Order of work:** gameplay merges in sequence (ladder, octopus, dragon, Nian) because each one touches `rules.gd`, `round_sim.gd` and `boss.gd`. Models, sound and music can run ahead at any time.

## Done means

For each Boss: the rule tests and `tests/smoke.sh` pass; `test_determinism_boss_rush` covers it; bots can beat it (slowly) and lose to it; the `playtester` has seen it in a real window; `rules-reviewer` has no findings; and the user has approved the model.
