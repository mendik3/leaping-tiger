# Zoon audio

All music and sound effects are synthesised by the Python scripts in `tools/audio/` (Python 3 + numpy). Regenerate everything with:

```sh
python3 tools/audio/compose_menu_theme.py
python3 tools/audio/compose_round_theme.py
python3 tools/audio/make_sfx.py
```

## Musical brief

Every track and pitched sound effect shares this, so the game sounds like one thing.

- **Key:** D minor pentatonic (D F G A C), with E allowed as a passing note.
- **Main motif ("the Zoon call")**, in beats:
  `D5 ½ · F5 ½ · G5 1 · A5 ½ · C6 ½ · A5 1 | G5 ½ · F5 ½ · D5 2`
  Two bars of 4/4: a rising call and a falling answer. Every track quotes it, varies it or plays it in a different rhythm.
- **Instruments:** plucked koto-like strings, bamboo flute, taiko and small drums, wood blocks, a bouncy bass.
- **Tempos:** menu and Room 96 BPM, Round 132 BPM.

## Music

### Main theme (`menu_theme`)

- **File:** `assets/audio/music/menu_theme.wav` (16-bit PCM, 44.1 kHz, stereo, ~8.8 MB)
- **Script:** `tools/audio/compose_menu_theme.py` (seed 1996, byte-identical output)
- **Plays:** main menu and the Room while friends wait. Loops seamlessly.
- **Key / tempo:** D minor pentatonic (E as a passing note only), 96 BPM, 4/4
- **Loop:** 20 bars = 80 beats = 50.000 s = 2,205,000 samples (110,250 samples per bar)
- **Form:** Intro (bars 1-2) · A (3-10) · B (11-16) · A' (17-20)
- **Chords:** Dm7 Csus2 | Dm7 Dm7 Csus2 Dm7 Dm7 F6 Gsus Am7 | F6 Csus2 Gsus Dm7 F6 Am7 | Dm7 Dm7 F6 Gsus
- **Instruments:** bamboo flute (lead, ping-pong echo), koto (lead and arpeggios/strums), bouncy bass, taiko, shime drum, wood blocks
- **Motif:**
  - bars 3-4: the Zoon call exactly, on bamboo flute: `D5 ½ · F5 ½ · G5 1 · A5 ½ · C6 ½ · A5 1 | G5 ½ · F5 ½ · D5 2`
  - bars 5-6: koto answers with the call's rhythm, lower: `A4 ½ · C5 ½ · D5 1 · F5 ½ · G5 ½ · F5 1 | D5 ½ · C5 ½ · D5 2`
  - bars 7-8: flute calls again, the rising call peaking on D6: `D5 F5 G5 A5 C6 D6 | C6 A5 G5 A5`
  - bars 11-12 (B): koto plays the call's rhythm moved onto F: `F5 ½ · A5 ½ · C6 1 · D6 ½ · C6 ½ · A5 1`
  - bars 17-18: flute and koto play the call together, koto an octave below
  - bars 19-20: rising run to D6, then the falling answer `C6 A5 G5 D5`

### Round theme

- **File:** `assets/audio/music/round_theme.wav` (16-bit PCM, 44.1 kHz, stereo, ~6.4 MB)
- **Script:** `tools/audio/compose_round_theme.py` (writes this file and `round_sudden_death.wav`)
- **Plays:** in the Arena while Fighters fight a Round, from the end of the countdown until Sudden death; loops.
- **Key / tempo:** D minor pentatonic (E as a passing note), 132 BPM, 4/4.
- **Loop:** 20 bars = 80 beats = 36.364 s = 1,603,636 samples (seamless; loop the whole file).
- **Form:** A groove (bars 1-4) · Call (5-8) · B (9-12) · Echo (13-16) · Break (17-18) · Turn (19-20). Bar roots: D D C A | D F D C | F G A C | D C F A | D D G A.
- **Instruments:** taiko, ka (rim), shime, wood block, bouncy bass, koto ostinato, bamboo flute.
- **Motif:** the flute plays the Zoon call syncopated in bars 5-8, with the top pushed an 8th late, and leaps up to D6 the second time. The koto plays it straight an octave down in bars 13-14, and the flute answers in double time in bars 15-16. In the Break (17-18) the whole band hits it as dotted-8th stabs.

### Round theme: Sudden death

- **File:** `assets/audio/music/round_sudden_death.wav` (~6.4 MB)
- **Script:** `tools/audio/compose_round_theme.py`
- **Plays:** in place of the Round theme once Sudden death starts (`SUDDEN_DEATH_AT`); loops.
- **Key / tempo / loop:** identical to the Round theme, and lines up bar for bar with `round_theme.wav`.
- **What changes:** the same drums, koto and harmony, plus odaiko on every beat, shime 16ths, driving 8th-note bass, a koto tremolo climbing D5 → F5 → G5 → A5 across each 4-bar phrase and a taiko roll at each phrase end.
- **Motif:** the flute plays the call an octave up (D6-C7) nearly every bar, often in double time, and the Break stabs are an octave up.
- **Crossfade:** both files share one master gain. Start the Sudden death track at the Round theme's current playback position (same sample offset) and crossfade over 1-2 bars (1.8-3.6 s); never restart it from 0.

## Sound effects

Rendered by `tools/audio/make_sfx.py` to `assets/audio/sfx/` (16-bit, 44.1 kHz; gameplay and UI mono, stingers stereo). Render one with `python3 tools/audio/make_sfx.py NAME`; `--list` lists them. Every file peaks at -1 dBFS, so balance loudness on the bus or per player.

| File | When it plays | Length | Playback note |
|---|---|---|---|
| `swing_charge.wav` | While a Fighter charges a Swing | 1.0 s | Loop. Client sets `pitch_scale` from charge, e.g. `lerp(0.8, 1.6, charge)`; stop on release or Dodge |
| `swing_release.wav` | Swing released (CHARGING → SWING) | 0.32 s | Optionally scale volume with released charge |
| `hit_1.wav`, `hit_2.wav`, `hit_3.wav` | A Swing connects | 0.32 s | Pick a random variant; small random `pitch_scale` (0.95–1.05) |
| `hit_full.wav` | A fully charged Swing (charge ≥ `Rules.FULL_CHARGE` = 0.999) connects | 0.55 s | Use instead of `hit_N` |
| `parry.wav` | A Parry succeeds: a Swing lands inside the Parry window and is turned back on the attacker | 0.62 s | The loudest-feeling gameplay sound (bright metal clang + thump + A5/D6 ring + throw-back whoosh); play at full volume, no pitch randomisation (the ring is tuned to the key) |
| `parry_miss.wav` | A Parry window closes without catching a Swing (the Fighter is briefly open) | 0.25 s | Quiet character: play about -8 dB; small random `pitch_scale` (0.95–1.05) |
| `signature.wav` | A Fighter uses their Signature move | 0.42 s | Generic cue under any per-animal sound; rising whoosh lands on a taiko + koto D at 0.07 s |
| `signature_ready.wav` | A Fighter's Signature cooldown finishes | 0.30 s | Soft D6 → A6 chime; play about -12 dB, only to the owning player (non-positional) |
| `impact_thud.wav` | Heavy ground slam: dropped objects (e.g. a Twist's falling coconuts) and ground-pound shockwaves | 0.60 s | Random `pitch_scale` 0.85–1.1 for size; can play with `hit_N` |
| `brace.wav` | Unused (legacy): Brace was replaced by Parry | 0.45 s | Kept for now; not played. Could be reused as a sumo stomp |
| `dodge.wav` | Fighter starts a Dodge | 0.28 s | Small random `pitch_scale` |
| `knockback.wav` | Fighter starts Knockback | 0.38 s | Play with the hit; about -6 dB |
| `ring_out.wav` | Fighter leaves the Arena (FALLING) | 1.5 s | Falling whistle about 0.9 s, then a distant poof; about -6 dB |
| `edge_crumble.wav` | Arena edge crumbling during Sudden death | 1.1 s | Repeat every 1–2 s while the edge shrinks, random `pitch_scale` 0.9–1.1 |
| `round_start.wav` | Countdown ends, Round begins | 1.9 s | Stinger, stereo, not 3D |
| `sudden_death.wav` | Sudden death begins | 2.9 s | Stinger; duck the Round music under it |
| `round_win.wav` | A Fighter wins the Round | 1.9 s | Stinger |
| `match_win.wav` | A Fighter wins the Match | 3.0 s | Stinger: the full Zoon call; stop the music first |
| `draw.wav` | Round ends in a Draw | 1.4 s | Stinger |
| `twist.wav` | A Twist begins (a random happening mid-Round, such as falling coconuts or an earthquake) | 1.5 s | Stinger, stereo, not 3D: big low gong (D2 + D3) and taiko, then the rising call fragment D5 F5 G5 A5 on flute; duck the Round music about 4 dB under it |
| `ui_click.wav` | Menu and Room button presses | 0.07 s | Non-positional |
| `ui_join.wav` | A friend joined the Room | 0.6 s | Non-positional |
