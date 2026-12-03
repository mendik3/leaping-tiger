# Zoon: notes for Claude

- Read `GLOSSARY.md` and use its terms (Fighter, Arena, Swing, Brace, Balance, Ring-out, Room…) in code, comments and UI. Decisions live in `docs/adr/`; don't contradict an ADR without raising it.
- Godot 4.7, GDScript, statically typed. After adding or renaming a `class_name` script, run `godot --headless --import` or the class won't resolve.
- `scripts/shared/` runs on both server and client. `Fighter.step()` must stay deterministic and touch only its own fighter, because client prediction replays it. Anything involving two fighters goes in `RoundSim` (server only).
- Tunables belong in `scripts/shared/rules.gd`, not inline.
- Before calling a change done, run both: `godot --headless --path . --script res://tests/test_rules.gd` and `tests/smoke.sh`.
- Project agents live in `.claude/agents/`: `fighter-builder`, `arena-builder`, `rules-reviewer` (run it before committing), `playtester`, `music-composer` and `sound-effects-master` (audio is synthesised by scripts in `tools/audio/`, see `docs/audio.md`).
