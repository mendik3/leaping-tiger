---
name: leaping-tiger-sfx
description: Design, synthesize, and mix short Leaping Tiger game sound effects with the project's Python audio tools and Godot SFX bus. Use for cast, impact, parry, signature, and arena cues.
---

# Leaping Tiger sound effects

- Read the musical brief in `docs/audio.md` and inspect the nearest cue in `tools/audio/make_sfx.py`. Use the game's D minor pentatonic palette (D F G A C) for pitched sounds. D, A, and the D octave make a power chord that fits the score.
- Give the action a clear onset, an identifiable material or instrument, and a short decay. Shape layers separately so a noisy tail leaves room for the attack, music, and the next cue. Compare bursts of repeated casts and parries against `swing_release`, `impact_thud`, and the nearest signature at their actual in-game levels.
- Keep source generation reproducible with a fixed seed. Follow the repo's WAV render and import conventions. Use the existing `Sfx` pool and SFX bus so the volume menu works. Deliver one-shot sounds from the existing confirmed match event path to avoid restarting them when the simulation rolls back.
- Render a labeled audition that groups cues by fighter. Check all clips import and play, compare peak and RMS against reference cues, and listen for clipping, abrupt tails, and overlap in a representative fight. Use a short recording if the cast and impact need to be judged in context.
