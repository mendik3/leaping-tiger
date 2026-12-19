# Leaping Tiger audio

The music is AI-generated: every track is cut from a full song by Google's Lyria 3 Pro through OpenRouter, kept as delivered, checked to be in key and shaped into seamless loops ([ADR 0019](adr/0019-music-through-openrouter.md); see [Music](#music)). Sound effects and fighter voices are synthesised by the Python scripts in `tools/audio/` (Python 3 + numpy); only the spoken lines (the referee's call and LAO-9000's Speech and Taunts) are AI-generated, read by OpenAI gpt-audio and kept in a cache (see [Voice](#voice)). From now on all voice acting, fighter calls and cries included, is generated through OpenRouter ([ADR 0017](adr/0017-voice-acting-through-openrouter.md)). Regenerate everything with:

```sh
uv run tools/audio/make_music_lyria.py ship   # the soundtrack, cut from the cached songs: no network, no key
python3 tools/audio/make_sfx.py
python3 tools/audio/make_picks.py
python3 tools/audio/make_victory.py
python3 tools/audio/make_voice.py   # spoken lines come from the take cache: no network, any system
python3 tools/audio/make_voice.py ai   # just LAO-9000's lines, all of them, read from rules.gd
```

## Musical brief

Every track and pitched sound effect shares this, so the game sounds like one thing.

- **Key:** D minor pentatonic (D F G A C), with E allowed as a passing note.
- **Main motif ("the Tiger call")**, in beats:
  `D5 ½ · F5 ½ · G5 1 · A5 ½ · C6 ½ · A5 1 | G5 ½ · F5 ½ · D5 2`
  Two bars of 4/4: a rising call and a falling answer. Every track quotes it, varies it or plays it in a different rhythm.
- **Instruments:** plucked koto-like strings, bamboo flute, taiko and small drums, wood blocks, a bouncy bass. The sound effects add Chinese colours: guzheng and pipa (physically modelled plucks), dizi (bamboo flute with its buzzing membrane), Peking-opera gongs and cymbals, the bangu clapper drum and a muyu (wooden fish). The soundtrack and the victory jingles are played on these Chinese instruments (plus erhu, yangqin, xiao, ruan and sheng).
- **In Chinese terms** the key's five notes are the F-gong pentatonic (gong F, shang G, jiao A, zhi C, yu D) played from yu, so "climbing the pentatonic" means D F G A C D…
- **Modes:** the music keeps these five notes but centres each track on one of their five modes (gong F, shang G, jue or jiao A, zhi C, yu D), so every Arena has its own colour and the sound effects still fit. The main theme is in D yu like the effects.
- **Tempos:** see the [Music](#music) table (74-140 BPM as Lyria played them; the Boss Rush music 144 BPM for the Giant Boar, 6/8 at dotted quarter 70.7 for the Giant Octopus, 160 BPM for the Giant AI).

## Music

The soundtrack is cut from full songs by **Lyria 3 Pro** (`google/lyria-3-pro-preview`, through OpenRouter, $0.08 a song), one song per track ([ADR 0019](adr/0019-music-through-openrouter.md)). The songs are the source and are kept as delivered (MP3, 2-3 min) in `tools/audio/music_takes/` (a `.gdignore` keeps them out of Godot) with `manifest.json`: model, prompt, seed, generation id, cost, date, measured key and the cut points. Only the picked song of each track is committed (`music_takes/.gitignore`, written by `ship`), in Git LFS ([ADR 0020](adr/0020-generated-source-assets-in-git-lfs.md); run `git lfs install` once, or the songs check out as pointer files). `tools/audio/make_music_lyria.py` does everything else:

```sh
uv run tools/audio/make_music_lyria.py fetch [track ...]   # ask for songs until 2 per track are in D (at most 8 asks)
uv run tools/audio/make_music_lyria.py fetch --sd          # a second song for each Sudden death without its own stretch
uv run tools/audio/make_music_lyria.py cut [track ...]     # find each song's loops; cut points -> manifest
uv run tools/audio/make_music_lyria.py page                # review pages, every take as it would ship: art/trials/music_lyria_full/review/
uv run tools/audio/make_music_lyria.py pick dojo=dojo_s4404   # the take a track ships (else the measured recommendation)
uv run tools/audio/make_music_lyria.py ship [track ...]    # write the Oggs to assets/audio/music/ and analyse them
uv run tools/audio/make_music_lyria.py list                # every take: key, cuts, picks
```

`uv` brings numpy and soundfile (the Ogg Vorbis encoder); ffmpeg decodes the MP3s. `fetch` needs the OpenRouter key (`OPENROUTER_API_KEY`); the other stages need neither key nor network.

### How it is made

- **Prompts** (`SONGS` in the script) match the tone of the synthesised track each one replaced: its character, instruments, tempo and mode from the table below, and the Tiger call written out note by note in the track's mode. Every prompt fixes the key at D minor and names the five notes, bass included; an Arena's mode is asked for as where the melody comes to rest, not as another key.
- **Key.** Lyria often ignores the key (in December 2026 about a third of the songs came back in D, fewer when a prompt centred the music on another note). Each song's best-fitting minor pentatonic is measured on arrival; songs are asked for again (a new seed) until two per track are in D. A song one semitone off may be shifted to D (tempo kept) when the track has too few in D; larger shifts are never used.
- **Tempo.** Lyria plays near the tempo asked for, not on it (Dojo asked 108, played 105). The real tempo is measured from the onset envelope's autocorrelation, and loops are cut to whole bars of it.
- **The loop** is the longest whole-bar stretch after the intro and before the ending whose end flows back into its start: harmony (chroma), band levels and rhythm (onset envelope) are compared over ±3 s around both points ("match", 1 = identical), and the longest within 0.02 of the best match wins. The cut is then moved to just before a strong onset, the end's beats are lined up with the start's (fine onset envelopes, ±50 ms) and then its waveform (±2 ms), and the stretch before the start is crossfaded into the end over 50 ms, so the wrap is seamless.
- **Sudden death** is a second loop that `MusicPlayer` crossfades to (not a layer on top): the most intense stretch of the same song (level plus onset density at least 1.5 dB above the main loop) that still loops well (match 0.75 or more) and starts a whole number of bars from the main loop. Where the song has none, a second song is asked for with the brief made more intense (`fetch --sd`); until one exists the Arena has no `_sd` file and its track plays on through Sudden death.
- **One-shots** (the victory fanfare, the Giant AI's shutdown sting) are cut from the song's own ending: from a strong hit 6-14 s before its last sound to where that has rung out.
- **Master** (from `make_music.py`): high-pass at 32 Hz, a -2.5 dB dip around 3 kHz (1.6 octaves) so the sound effects keep 2-5 kHz, a touch of air, gain to **-14 LUFS** (Sudden death loops 2.5 dB louder, -11.5 LUFS, since they replace the track) and a look-ahead limiter to -2.5 dBFS. Ogg Vorbis 44.1 kHz stereo, libsndfile compression 0.66.
- **Review.** `page` writes three self-contained pages (menu, Arenas, Bosses) with the synthesised track first and each take as it would ship, looping, plus a short player that jumps straight to its seam. The measured recommendation (a main loop matching 0.8 or more, then one whose song has its own Sudden death stretch, then in D without a shift, then the best match) ships unless a take is picked.

### Tracks

All in `assets/audio/music/`, Ogg Vorbis 44.1 kHz stereo. **Loops** play the whole file (`loop_begin` 0, loop end = end of file; the `.import` sets `loop=true`, `loop_offset=0`, and `MusicPlayer` turns looping on in code too). "From" is where the loop starts in its song; "match" is how well its end flows into its start. Every seam step is smaller than the 99.9th-percentile step inside its file. Peaks are at -1.5 dBFS or lower.

| File | Plays | Song (seed), key | Tempo, length | From, match | Character asked for | The Tiger call |
|---|---|---|---|---|---|---|
| `title.ogg` | Main menu (main/title theme) | `title_s4101`, D | 104 BPM, 42 bars, 96.9 s | 38.7 s, 0.92 | Heroic and bright: erhu and dizi in octaves over a dagu/tanggu march, pipa ostinato, ruan bass, strings, a big gong; guzheng/dizi call-and-response; stabs on the motif's rhythm | Exactly at the start, answered a step lower |
| `select.ogg` | The Room (character select) | `select_s4207`, D | 110 BPM, 32 bars, 69.8 s | 30.6 s, 0.88 | Light and bouncy bed under the menus: pipa ostinato, ruan bass, muyu 8ths, tanggu, rim; guzheng and dizi trade phrases | Guzheng plays it, dizi answers |
| `victory.ogg` | Once, 3 s after a Match is won | `victory_s4305`, D | one-shot, 6.9 s | its ending (57.8 s of 66 s) | Fanfare: crash and dagu roll, dizi and erhu in octaves, a big gong, guzheng glissando, a held chord | Lifted to F: `F5 G5 A5 C6 D6 C6 \| D6 F6 G6 F6` |
| `dojo.ogg` | Dojo | `dojo_s4404`, D | 105 BPM, 30 bars, 68.6 s | 70.3 s, 0.91 | Disciplined and driving: dagu/tanggu with rim 8ths and muyu, crisp pipa lead, erhu answers, a drill break | Pipa, with repeated 8ths |
| `zen_garden.ogg` | Zen Garden | `zen_garden_s4508`, C♯ shifted +1 | 74 BPM, 24 bars, 77.8 s | 61.6 s, 0.91 | Calm and sparse: guzheng arpeggios and glissandi, soft xiao, singing bowl, tanggu heartbeat, wind in the pines | Guzheng, resting on F |
| `frozen_pond.ogg` | Frozen Pond | `frozen_pond_s4601`, D | 83 BPM, 19 bars, 54.9 s | 73.1 s, 0.88 | Crystalline and airy: yangqin glitter, glassy bells, sheng haze, high wind; dizi melody, xiao | Yangqin, resting on A |
| `bamboo_grove.ogg` | Bamboo Grove | `bamboo_grove_s4704`, D | 100 BPM, 28 bars, 67.2 s | 74.8 s, 0.62 | Flutes and wood: dizi calls, xiao answers, bamboo knocks in 3-3-2, muyu, wind and bamboo chimes | Dizi, resting on G |
| `tea_house_roof.ogg` | Tea House Roof | `tea_house_roof_s4801`, D | 136 BPM, 33 bars, 58.2 s | 51.3 s, 0.92 | Playful and jaunty: dotted pipa tune, dizi trills, oom-pah ruan, bangu, choked bo; a pipa/dizi chase | Pipa, dotted |
| `hot_spring.ogg` | Hot Spring | `hot_spring_s4906`, E♭ shifted -1 | 90 BPM, 32 bars, 85.3 s | 55.4 s, 0.90 | Warm, relaxed swung groove: low erhu, lazy ruan bass, yangqin comping, sheng, bubbles | Guzheng, resting on C |
| `volcano_rim.ogg` | Volcano Rim | `volcano_rim_s5002`, E♭ shifted -1 | 140 BPM, 48 bars, 82.3 s | 30.5 s, 0.82 | Heavy and intense: low dagu war drums, chugging pipa, big gongs, a sagging opera gong, a growling low erhu climbing | Low erhu from D4, climbing |
| `lantern_raft.ogg` | Lantern Raft | `lantern_raft_s5107`, E♭ shifted -1 | 120 BPM, 32 bars, 64.0 s | 51.0 s, 0.88 | Festival night: lion-dance drums, choked bo, small opera gong, big gongs, bright dizi with yangqin, lantern bells | Dizi, an octave up, resting on C |

| Sudden death loop | Cut from | Length | Tempo or intensity, match |
|---|---|---|---|
| `dojo_sd.ogg` | `dojo_s4404` at 15.5 s, on the track's bar grid | 24 bars, 54.9 s | +1.5 dB, match 0.82 |
| `zen_garden_sd.ogg` | second song `zen_garden_sd_s4552`, D, from 13.0 s | 26 bars, 83.2 s | 75.0 BPM, match 0.52 |
| `frozen_pond_sd.ogg` | second song `frozen_pond_sd_s4652`, D, from 33.1 s | 41 bars, 115.8 s | 85.03 BPM, match 0.76 |
| `bamboo_grove_sd.ogg` | second song `bamboo_grove_sd_s4753`, D, from 43.5 s | 22 bars, 62.1 s | 85.01 BPM, match 0.90 |
| `tea_house_roof_sd.ogg` | second song `tea_house_roof_sd_s4853`, D, from 44.6 s | 52 bars, 91.8 s | 136.01 BPM, match 0.87 |
| `hot_spring_sd.ogg` | second song `hot_spring_sd_s4957`, D, from 26.7 s | 32 bars, 85.3 s | 90.01 BPM, match 0.85 |
| `volcano_rim_sd.ogg` | `volcano_rim_s5002` at 68.2 s, on the track's bar grid | 10 bars, 17.1 s | +2.2 dB, match 0.78 |
| `lantern_raft_sd.ogg` | second song `lantern_raft_sd_s5154`, Eb, shifted -1, from 21.6 s | 50 bars, 100.0 s | 120.01 BPM, match 0.87 |
| `boss_boar_sd.ogg` | second song `boss_boar_sd_s5253`, D, from 30.1 s | 58 bars, 99.4 s | 140.02 BPM, match 0.93 |
| `boss_dragon_sd.ogg` | `boss_dragon_s6101` at 147.3 s (its Rage section), on the track's bar grid | 8 bars, 16.0 s | +2.05 dB, match 0.78 |

Dojo's and Volcano Rim's loops come from their track's own song, starting a whole number of bars from the track's loop and lasting a whole number of its bars, so the two stay on one grid inside `AudioStreamSynchronized`. The others had no stretch that was both clearly more intense and loopable, so each is the main loop of a second song asked for with the brief made more intense (`fetch --sd`); it runs on its own tempo, and the 3 s crossfade carries the change. Hot Spring's second song asks for plain D minor instead of centring on C: five songs asked for with its own brief all came back far off D.

Total: 28 files, 25.2 MB.

### Boss Rush

The Giant Boar's music asks for the same duel as the synthesised version: **ink-wash Chinese instruments against an old games console** (chiptune square and pulse leads, a triangle bass, 8-bit noise drums, bitcrushed gongs).

**The Giant AI's fight is one theme, cut from one song** (`ai_theme` in the script). The first Lyria takes were one song per track and were declined in review: the fight should sound like one theme, very chiptune like an old-school arcade game, slightly glitchy and robotic, close to the synthesised version, Chinese instruments only where they keep the arcade sound. So the AI's music is asked for as one song, laid out bar by bar (a quiet speech bed, phases 1-3 building, the alarm, the shutdown), and the cutter finds each track's loop inside its planned section (`AI_SECTIONS`: whole 4-bar phrases, the best match in the window). Lyria returns section markers without times and only roughly keeps to the plan, so these loops match less well than the other tracks' (0.54-0.65); their seam steps still pass.

| File | Plays | Song (seed), key | Tempo, length | From, match | Character asked for |
|---|---|---|---|---|---|
| `boss_boar.ogg` | Old Bristle, the Giant Boar's Arena (Bamboo Grove Shrine) | `boss_boar_s5207`, D | 144 BPM, 76 bars, 126.6 s | 26.8 s, 0.89 | Earthy and galloping, in A jue: square lead and pulse echo, galloping triangle bass, console stabs, taiko stomps, opera gongs, a growling low erhu; a half-time Ground Pound section; a charge |
| `boss_dragon.ogg` | Lady Lung, the Pearl Dragon's Arena (Sea of Clouds) | `boss_dragon_s6101`, D (85 %) | 120 BPM, 40 bars, 80.0 s | 67.3 s, 0.80 | Soaring and playful, in F gong: a dizi lead and guzheng runs over a soft chip bed (triangle bass, pulse arpeggio, noise hats), pipa, bells, light tanggu; the Tiger call in F on the dizi (F5 G5 A5 C6 D6 C6, A5 G5 F5), answered by the guzheng. Lyria 3 Pro, one take (seed 6101, $0.08). Asked for its Rage as the last third (dragon-dance drums, cymbals, a fiery chip arp); the song peaks twice instead, and `boss_dragon_sd.ogg` is cut from the second peak. Levels: -14.0 LUFS, peak -2.4 dBFS, seam step 0.010 against 0.107 inside (the Rage loop -11.6 LUFS, peak -2.0, seam 0.018/0.133) |
| `ai_speech.ogg` | Loop under the Giant AI's opening speech (the countdown) | `ai_theme_s5903`, D | 160 BPM, 8 bars, 12.0 s | 8.3 s, 0.58 | Quiet and ominous: a low drone on D, a soft chip arpeggio, data blips, a slow heartbeat; the call creeps by in half time on a low square |
| `ai_phase1.ogg` | Phase 1 | same song | 160 BPM, 20 bars, 30.0 s | 26.1 s, 0.54 | Driving but sparse: the square plays the Tiger call, the pulse answers with the AI's taunt (`C6 A5 D6 C6 A5`) and a stepped "wah" fall; triangle bass, noise kit |
| `ai_phase2.ogg` | Phase 2 | same song | 160 BPM, 16 bars, 24.0 s | 74.9 s, 0.64 | Fuller and angrier: a square counter-melody, racing console chords, a busier kit, the call an octave lower underneath |
| `ai_phase3.ogg` | Phase 3 | same song | 160 BPM, 20 bars, 30.0 s | 104.7 s, 0.65 | Full and frantic: double-time drums, a 16th chip bass, the taunt climbing, glitch stutters at phrase ends |
| `ai_desperation.ogg` | Below 10 % of its health | same song | 160 BPM, 8 bars, 12.0 s | 133.9 s, 0.55 | The alarm: the call in double time climbing over a ticking clock, a two-tone siren |
| `ai_victory.ogg` | Once, as it shuts down (the team won) | same song | one-shot, 11.3 s | its ending (158.3 s of 171 s) | It powers down into silence, then the call answered upwards to a held F6, and a last falling chip blip |

The Giant Boar's Rage crossfades to `boss_boar_sd.ogg`, the main loop of a second, more intense song (see the Sudden death table). The Giant AI's loops come from one song at 160 BPM but differ in length, so a phase change starts the next loop at the same place within a 160 BPM bar, not at the same position (`MusicPlayer._ai_position`).

### Master Eight-Iron, the Giant Octopus (Boss Rush)

`boss_octopus.ogg` is cut from one Lyria 3 Pro song, `boss_octopus_s6001` (the user's brief, 2026-12-16: a rollicking 6/8 sea shanty, more sea than golf, the squeezebox leading, a chiptune square answering; D minor pentatonic resting on G for a shang colour). The loop starts at 39.7 s and runs 36 of the cutter's four-beat bars (72 bars of 6/8) at 70.7 dotted quarters a minute, 122.3 s, match 0.83, -14 LUFS. By the user's budget there is one song and no second one for the Rage: the song had no stretch intense enough for a Rage loop, so the track plays on through the Rage and Sudden death, and the old synthesised `boss_octopus_sd.ogg` is gone. `make_music.py` still holds the old synthesised version (as it does the Boar's); don't render `boss_octopus` from it.

### The Marionette Nian (Boss Rush)

`boss_nian` in the script (`docs/boss-nian.md`): **a Peking-opera shadow-puppet band turned uncanny** (jinghu, suona, paiban clappers, woodblocks, tanggu, opera gongs, ruan bass, a music box dragging behind the beat and a ratchet winding it) **against the console**, whose chip creeps in until it has the tune. D yu, the Giant AI's key, since the Nian hands over to it. The prompt plans A B A B (the band, then the chip taking the call) and then C, the band hijacked, for the Rage. One take was asked for, at most three asks: seeds 6101 (A) and 6102 (B) came back off key, 6103 in D. Its C came out no more intense than its A-B (at most +0.8 dB against the 1.5 dB needed), so by the user's choice the Rage is a second song (`sd_prompt`, the brief as C throughout; one ask, `boss_nian_sd_s6151`, D). Four songs, $0.32.

| File | Plays | Song (seed), key | Tempo, length | From, match | The Tiger call |
|---|---|---|---|---|---|
| `boss_nian.ogg` | The Marionette Nian's stage (Shadow Puppet Stage) | `boss_nian_s6103`, D | 128 BPM, 35 bars, 65.6 s | 52.3 s, 0.57 | Written out in D for the jinghu (clipped) and the chip square in unison; to be confirmed by ear |
| `boss_nian_sd.ogg` | Its Rage (crossfade), and Sudden death | second song `boss_nian_sd_s6151`, D | 131 BPM, 32 bars, 58.6 s | 17.2 s, 0.91 | The chip doubling the band, the AI's taunt `C6 A5 D6 C6 A5` asked for |

The fight loop's match is the lowest of the single-song loops: the song never comes back to the same texture, and every length from 20 to 35 bars scored 0.52-0.59. Its seam still passes (step 0.016 against 0.164 typical inside the file). The two loops differ in tempo (128 and 131 BPM), so they can't run in lockstep without stretching one; like the other second songs, the 3 s crossfade carries the change. Analysis (decoded Ogg): `boss_nian` -14.1 LUFS, peak -2.4 dBFS; `boss_nian_sd` -11.6 LUFS, peak -1.5 dBFS (seam step 0.015 against 0.247). No clipping, DC under 0.0001. The only near-silences are the puppet's sudden stops in the fight loop: 0.3 s at 21.4 s and 0.1 s at 50.6 s, about -39 dB. `Rules.BOSSES["nian"].music` is already `boss_nian`.

### Playback (`MusicPlayer`, `scripts/client/music_player.gd`)

- Plays on the **`Music`** bus (created at start-up if the bus layout has none; a settings menu only has to set that bus). Tracks play at **-8 dB** (`TRACK_DB`), so the -14 LUFS files sit about 8 dB under the stingers and hits; the victory fanfare at -5 dB (`VICTORY_DB`).
- Two decks crossfade over 1.6 s (`CROSSFADE`). `Client._show()` calls `follow_screen()`: the **main menu** plays `title`, the **Room** plays `select`; in a **Match** every snapshot calls `arena(arena_id, sudden_death)`, which crossfades to the Arena's track (from `select`, or between Rounds if the Arena changes) and to its Sudden death loop and back with the snapshot's `sd` flag. The track keeps running across Rounds.
- **Sudden death:** the track and its `_sd` loop share one `AudioStreamSynchronized` and both run from the Arena's start, each looping on its own length; `arena()` crossfades between them with an equal-power curve, over 3 s into Sudden death (`LAYER_IN`) and 1.5 s back when the next Round starts (`LAYER_OUT`). The Giant Boar's Rage uses the same path (`sd or raging`).
- **Ducking** (`duck(seconds, dB)`, -8 dB by default, 0.12 s down, 0.9 s back): 2.5 s at -5 dB under each Round's run-in and banner, 1.2 s under Hajime, 2.5 s under the Sudden death stinger, 3 s under a Round win, 1.5 s under a Draw, and 1.8 s under the splat gag (half as deep for the small corner one).
- **The Giant AI** (`track_for()`, called with every snapshot; any missing file falls back to the Boss's Arena track, `volcano_rim`, and the fanfare): `ai_speech` during the countdown (its speech), then `ai_phase1`-`3` following its phase (snapshot `boss[10]`), and `ai_desperation` once its health is at or below 10 % (`AI_DESPERATION_AT`). The theme kicks in over 0.25 s when the speech ends; a phase change crossfades over 1.5 s. When the team wins, `ai_victory` plays straight away (0.2 s) instead of the fanfare 3 s later.
- **Match won:** the Arena track fades out over 0.6 s while `match_win` and the winner's victory jingle play; 3 s later (`VICTORY_DELAY`) the `victory` fanfare plays once. If the Room appears while it still plays, `select` starts when it ends; the Arena is ignored until the next Match starts.

### The synthesised soundtrack

`tools/audio/make_music.py` (numpy; Karplus-Strong plucks, additive bowed and blown leads, modelled drums and gongs, a synthetic hall) made every track until December 2026. It stays for its master and analysis, which `make_music_lyria.py` reuses, and as the fallback for a piece Lyria can't play convincingly (ADR 0019); it gets no new tracks. Its tracks can still be heard in git history (commit `2955120`); `page` puts them first on the review pages.

## Sound effects

**Buses:** every sound effect plays on the `SFX` audio bus and every voice (`assets/audio/voice/`) on `Voice`; music plays on `Music`. All three send to `Master`. The buses are in `default_bus_layout.tres` (and `GameSettings.ensure_buses()` makes any that are missing); the Settings' volume sliders set them.

Rendered by `tools/audio/make_sfx.py` to `assets/audio/sfx/` (16-bit, 44.1 kHz; gameplay and UI mono, stingers stereo). Render one with `python3 tools/audio/make_sfx.py NAME`; `--list` lists them. Most files peak at -1 dBFS. The hit notes and projectile casts use a -14.5 dB weighted RMS target followed by soft limiting at -1 dBFS, and the Bosses' cues (the Giant AI's `ai_*`, the Giant Octopus's `octopus_*`, the Pearl Dragon's `dragon_*`, the Marionette Nian's `nian_*` and its stage's `firecracker_*`, `curtain_*` and `stage_*`) a -16 dB target on their loudest 0.3 s (see [LAO-9000](#lao-9000-the-giant-ai)). The script prints an analysis table and a pitch check of every hit note against the scale. A few effects reuse helpers from `make_voice.py` (formant voice, temple gong, wind chimes).

**Twist stingers** (`twist_<id>`, one per Twist in `Rules.TWISTS`) play as the Twist's title pops up, instead of the generic `twist.wav`. Like the other stingers they peak at -1 dBFS and start and end on a zero sample; on the gated K-weighted meter used for the victory jingles they sit with `twist` (-12.2) and `round_win` (-12.5): peach -11.6, coconuts -12.7, gong -11.4. The Firecracker String has no stinger of its own yet and falls back to `twist`; the Earthquake plays `ground_quake` as its stinger. Play them non-positional at 0 dB and duck the Round music about 4 dB under them, as for `twist`.

### Hit notes

Every Swing a Fighter lands (and every Signature hit) plucks a note on top of the hit's impact body (`hit_N` or `hit_full`), and each further hit by the same attacker plucks the next note up the pentatonic, so a flurry climbs:

`hit_note_0` D4 · F4 · G4 · A4 · C5 · D5 · F5 · G5 · A5 · C6 · `hit_note_10` D6 (two octaves; the top note repeats).

- **The run** is counted per attacker in the client (`Sfx.play_hit_note`, `scripts/client/sfx.gd`). It steps up once per hit, starts again at the bottom after 2 s (`Sfx.HIT_RUN_RESET`) without landing a hit or in a new Round, and several hits by one attacker on the same tick (a spin catching two Fighters) share one note. A Twist's hits (falling coconuts) have no attacker and play no note.
- **Normal hit:** `hit_note_N`, a guzheng pluck at -6 dB under the impact.
- **Big hit** (fully charged spin, or a Signature hit): `hit_gliss_N` at -5 dB instead, a pipa strum on the impact, then a guzheng glissando up the open strings landing on the note about 0.18 s later.
- No pitch randomisation on these: they are tuned to the key.

| File | When it plays | Length | Playback note |
|---|---|---|---|
| `swing_charge.wav` | While a Fighter charges a Swing | 1.0 s | Loop. Client sets `pitch_scale` from charge, e.g. `lerp(0.8, 1.6, charge)`; stop on release or Dodge |
| `swing_release.wav` | Swing released (CHARGING → SWING) | 0.32 s | Wushu-staff whoosh: a sweeping band-passed rush plus a narrow hollow "whoo" an octave under it. Optionally scale volume with released charge |
| `hit_1.wav`, `hit_2.wav`, `hit_3.wav` | A Swing connects | 0.32 s | The impact body (wood tok + thump). Pick a random variant; small random `pitch_scale` (0.95–1.05). The hit note plays on top |
| `hit_full.wav` | A fully charged Swing (charge ≥ `Rules.FULL_CHARGE` = 0.999) connects | 0.55 s | Use instead of `hit_N`; `hit_gliss_N` plays on top |
| `hit_note_0.wav` … `hit_note_10.wav` | The tonal layer of a landed hit: the attacker's Nth hit in a run (see [Hit notes](#hit-notes)) | 0.8 s | Guzheng pluck on D4 … D6: fingerpick 'ting', steel string with a slight pitch settle and a delayed left-hand vibrato, warm long box. Play at -6 dB, no pitch randomisation |
| `hit_gliss_0.wav` … `hit_gliss_10.wav` | A spin or Signature hit, in place of `hit_note_N` | 1.05 s | Pipa strum of open fourths under the note on the impact, then a guzheng glissando of up to 7 open strings landing on note N with its octave below. Play at -5 dB |
| `parry.wav` | A Parry succeeds: a Swing lands inside the Parry window and is turned back on the attacker | 0.55 s | Crisp and bright, so it reads instantly over the fight: a dry snap (stacked clicks and a tight wood crack), then a clean metallic "ting", a struck-bar tone on A6 with sparse bell partials that rings about a third of a second, a thin blade sheen, a small body tick and a quick throw-back flick. No gong or cymbal wash. Play at full volume, no pitch randomisation (the ring is tuned to the key) |
| `parry_miss.wav` | A Parry window closes without catching a Swing (the Fighter is briefly open) | 0.25 s | Quiet character: play about -8 dB; small random `pitch_scale` (0.95–1.05) |
| `signature.wav` | A Fighter uses their Signature move | 0.42 s | Generic fallback: the animal's own `voice/<animal>_signature.wav` plays in its place (see [Voice](#voice)); rising whoosh lands on a taiko + koto D at 0.07 s |
| `signature_ready.wav` | A Fighter's Signature cooldown finishes | 0.30 s | Soft D6 → A6 chime; play about -12 dB, only to the owning player (non-positional) |
| `impact_thud.wav` | Heavy ground slam: dropped objects (e.g. a Twist's falling coconuts) and ground-pound shockwaves | 0.60 s | Random `pitch_scale` 0.85–1.1 for size; can play with `hit_N` |
| `brace.wav` | Unused (legacy): Brace was replaced by Parry | 0.45 s | Kept for now; not played. Could be reused as a sumo stomp |
| `dodge.wav` | Fighter starts a Dodge (not wired yet: the round reports no dodge event) | 0.28 s | Silk robe swish ending in the sleeve snapping taut. Small random `pitch_scale` |
| `flash_cut.wav` | A Fighter starts a Flash Cut (the client plays it as the drawn state turns to the dash, so the own predicted cut sounds at once) | 0.50 s | The iai draw: a steel 'shhk' sliding up, a tight tearing whoosh over the 0.2 s dash with a thin whistle, and a blade ring on A6 (D6 under it). 0 dB for the own fighter, -5 dB for others; small random `pitch_scale` |
| `recovery.wav` | A Fighter uses its Recovery (Dodge mid-Knockback; the client plays it when `recovery_time` restarts, so the own predicted one sounds at once) | 0.34 s | An air dash: a soft low puff of air as it pushes off nothing, a quick whoosh sweeping up from about 700 Hz to 4 kHz with a hollow 'whoo' two octaves under it, and a sleeve flick at the end. Airier than the Dodge's robe swish. 0 dB for the own fighter, -5 dB for others; small random `pitch_scale` |
| `slice.wav` | A Flash Cut slices a Fighter (a `hit` event with `cut`) | 0.42 s | Dry crisp 'tsk!' with a falling blade sheen, a cloth rip, a hollow D4 thock and a short D6/A6 ring. Plays on top of the hit's `hit_N`; 0 dB if the local player cut or was cut, else -3 dB |
| `knockback.wav` | Fighter starts Knockback | 0.38 s | Play with the hit; about -6 dB |
| `ring_out.wav` | Fighter leaves the Arena (FALLING) | 1.5 s | A flicked grace note, then a buzzing dizi sliding down from A6 past D4 (about 0.9 s), then a distant plop and splash into the lake (rising bubble, gulp, droplets); about -6 dB. Plays together with the animal's `voice/<animal>_ring_out.wav` |
| `edge_crumble.wav` | Arena edge crumbling during Sudden death | 1.1 s | Repeat every 1–2 s while the edge shrinks, random `pitch_scale` 0.9–1.1 |
| `ice_crack.wav` | Frozen Pond: a thin-ice patch cracks, or breaks into a hole (lower `pitch_scale`) | 0.7 s | Sharp brittle snap with a high singing ring that falls away |
| `splash.wav` | Water: a Fighter dunked through thin ice (or a patch breaking open, quieter), a raft crate going overboard | 0.9 s | Body plop and a spray of droplets |
| `tile_smash.wav` | Tea House Roof: a loose tile breaks on a Fighter | 0.6 s | Terracotta crack with clattering shards |
| `lava_burst.wav` | Volcano Rim: a cracked boulder bursts | 1.4 s | Deep rock crack and fiery whoomph with a hissing tail |
| `intro_rush.wav` | The first Round's run-in through the bamboo starts (MistReveal FULL, played from its start at -2 dB) | 2.1 s | Wind climbing with the sprint, swishes and hollow pentatonic bamboo knocks ever closer together, leaf rustle; at 1.0 s (the gust) a big rising whoosh, a clatter of stalks up D5-D6, a soft taiko and an airy tail |
| `intro_rush_short.wav` | Later Rounds' quick run-in (MistReveal QUICK) | 1.3 s | The same, compressed: the gust lands at 0.36 s |
| `prop_awaken.wav` | A Fighter dashes through an arena prop and awakens it (it glows gold with a red seal character; see `PropAwakening`) | 1.5 s | A Peking-opera small gong (xiaoluo) sliding up into A5 over a small D4 gong, then chimes climbing D6 A6 D7 and a breath of shimmer. Played by `AwakenMark.ring()` at -2 dB, tiny random `pitch_scale` (0.97–1.03) |
| `smash_whistle.wav` | The splat gag (a Smash, or a Ring-out off a really strong hit): the fighter is launched into the sky (`SplatCue`). The corner gag (not a Round ender) plays all four `smash_*` sounds 5 dB quieter | 1.05 s | Long cartoon slide whistle zipping up from D5 past D7 with a wobbly vibrato, thinning and fading as it shrinks away, over a rush of air. Non-positional, 0 dB |
| `smash_twinkle.wav` | A Smash: the fighter vanishes into the sky with a twinkling star | 0.9 s | Bright "ping!": chimes on D7 and A7, a glint of air, two quick sparkles. Non-positional, 0 dB |
| `smash_splat.wav` | A Smash: the fighter smooshes face-first against the screen | 0.75 s | Wet rubbery slap (a squelch with a falling formant), the dull thunk of thick glass and a short creak. Plays with `impact_thud` (-2 dB) and the animal's `<animal>_ring_out` cry |
| `smash_squeak.wav` | A Smash: the fighter slides down the screen glass | 1.6 s | Stick-slip rubbery squeal, catches speeding up, pitch sagging, ending in a soft unsticking pop. The client plays it at -3 dB |
| `round_start.wav` | Alternative Round start stinger (the game plays `voice/round_hajime.wav` instead) | 1.9 s | Stinger, stereo, not 3D. Kept as a wordless alternative |
| `sudden_death.wav` | Sudden death begins | 2.9 s | Stinger, Peking-opera style: an accelerating bangu clapper-drum roll with taiko on the downbeats and a swelling cymbal cloud, dizi and guzheng climbing the call D5 F5 G5 A5 C6 to a held D6, landing on a big opera gong (daluo, pitch sagging down from D4) with a taiko. Duck the Round music under it |
| `round_win.wav` | A Fighter wins the Round | 1.9 s | Stinger |
| `match_win.wav` | A Fighter wins the Match | 3.0 s | Stinger: the full Leaping Tiger call; stop the music first |
| `draw.wav` | Round ends in a Draw | 1.4 s | Stinger |
| `twist.wav` | Generic Twist announcement: fallback for a Twist without its own `twist_<id>` stinger | 1.5 s | Stinger, stereo, not 3D: big low gong (D2 + D3) and taiko, then the rising call fragment D5 F5 G5 A5 on flute; duck the Round music about 4 dB under it |
| `twist_peach.wav` | The Golden Peach Twist's title pops up (`twist_` + id, ids from `Rules.TWISTS`) | 1.9 s | Stinger, stereo, not 3D. Heavenly, golden, a bit silly: a chime "ting!" (D7 A6 D6), a sparkle glissando of chimes up the pentatonic to A7, then a choir "aaaaah" (formant-synthesised vowel "a", six notes D4 A4 C5 D5 F5 A5, two singers each, every singer scooping up into the note) swelling to 0.5 s over a shimmer of high sines, a golden glint of air and twinkling chimes; big reverb |
| `twist_coconuts.wav` | The Coconut Storm Twist's title pops up | 1.25 s | Stinger, stereo, not 3D. Clip-clop of hollow coconut shells (D5 A4 D5 A4, G5 pickup), a slide-whistle falling D7 → D5 as the coconut drops, a cartoon "bonk" at 0.94 s with a small boing |
| `ground_quake.wav` | The Bosses' slams and rumbles: the Giant Boar's Ground Pound, the Giant Octopus's Heave, slam and wave warning, the Giant AI's firewall (was the Earthquake Twist's stinger `twist_quake`, keeps its seed) | 1.5 s | Stereo, not 3D. A first stone crack, then a deep sub rumble (D1/D2 under shaken low noise, driven so small speakers hear it) swells and shudders at 7 Hz while stone cracks thicken, peaking at 0.9 s on a big crack and taiko boom, then it settles. Almost nothing in 1-5 kHz, so the Round still reads |
| `firecracker_light.wav` | A cracker on the Firecracker String Twist pops (`twist_fx` "pop"), pitch varied a little each time | 0.6 s | A wood tok on a paper bundle, then a fuse fizz. Copied as rendered from the parked Nian Boss branch (`claude/nian-72a645`), whose `make_sfx.py` holds its generator |
| `firecracker_burst.wav` | The little Nian of the Firecracker String bumps a Fighter (`twist_fx` "nian_bump") | 1.6 s | A big bang, then a ragged string of cracker pops. Copied as rendered from the parked Nian Boss branch, like `firecracker_light` |
| `twist_gong.wav` | The Gong of Fury Twist's title pops up | 1.8 s | Stinger, stereo, not 3D. Huge angry gong: the big temple gong (D2/D3) with a Peking-opera daluo sagging down from far sharp (D3 + A3, overdriven), a taiko and a cymbal crash; a growling formant roar rises "rrooaaAR" (78 → 160 Hz) under it to a second cymbal clash at 1.1 s |
| `rabbit_riff.wav` | Jade Rabbit's Power Chord: the chord as she pops up (`sig_fx` "pop") | 1.9 s | Distorted electric-pipa riff on the pentatonic: a D5 power chord at 0, F4 G4 licks, an F5 chord on the second pulse (0.4 s), A4 then C5 bent up to D5, a high D chord on the third pulse (0.8 s) ringing out with whammy vibrato; a taiko under each chord and a cymbal. The chords line up with `Rules.SIGNATURES.rabbit.pulse_gap` |
| `cheese_splat.wav` | Xiao Shu's cheese puddle lands (`cheese` event) | 0.6 s | Gooey "blorp": a wet slap and a falling, wobbling bubble, then small bubbles popping |
| `cheese_squelch.wav` | A fighter steps in the cheese and is slowed (`cheese_stuck` event) | 0.4 s | Sticky stretchy squelch (a resonant filter sweeping up and back through wet noise) and a soft "plip" as it lets go |
| `pingpong_pok.wav` | Lily-Za's paddle smacks the pulled fighter (`sig_fx` "smack") | 0.7 s | Crisp ping-pong "POK", a swish, then the ball bouncing away on the table, tik tik-tik |
| `umbrella_whack.wav` | Auntie Yaya lands from her Umbrella Glide (`sig_fx` "whack") | 0.55 s | The umbrella cloth's "FWAP", the hollow "tok" of the wooden shaft and a little cartoon "boing" |
| `ui_click.wav` | Menu and Room button presses | 0.08 s | Soft muyu (temple wooden fish) tap on D6. Non-positional; the client plays it at -3 dB |
| `title_claw.wav` | The title screen's claw-slash entrance, the first time the title shows in a run (`TitleScreen`, played 0.3 s in, as the first tear starts) | 2.2 s | Four quick paper-and-ink tears 70 ms apart (in step with `ClawSlash.SLASH_AT`), each a bright band-passed rip falling from a high sheen with paper-fibre crackle, panned upper-left to lower-right; at 0.32 s, as the logo bursts through, a deep taiko, an opera gong on D3 (A3 above) and a short cymbal splash ringing out. Stereo, played at -2 dB |
| `ui_join.wav` | A friend joined the Room | 0.6 s | Two guzheng plucks, D5 then A5. Non-positional |

### Projectile casts

A confirmed halfway Swing release plays `projectile_<animal>.wav` once at -6 dB on the SFX bus, at its recorded pitch (no random pitch: the pitched parts are tuned to the key). Nothing else sounds at the cast (it emits no `swing` event), so the cue carries the whole moment. Rendered by `make_sfx.py` (`projectile_*`), mono, 0.24-0.40 s.

Every cue is built Hadouken-style from the same three parts so they read as one family: a release transient in the first 5-15 ms (a shared palm-thrust "thoom" and click, `_cast_punch`, quiet under the element's own crack), the element's body as the shot leaves (mostly a band that falls in pitch as it flies away, `_recede`), and a short tail that is 20 dB down by 0.12-0.31 s and 30 dB down by 0.17-0.35 s, leaving room for the hit or Parry. The release transient is about 4-12 dB louder than the 40-120 ms body. Low end is kept modest (mostly under a third of the energy below 250 Hz) so the cues stay clear in a busy Round. Like the hit notes they are matched by loudness (-14.5 dB weighted RMS over the first 0.3 s, then soft-limited at -1 dBFS); they land at -14.6 to -15.7. Pitched parts use D minor pentatonic.

| File | Fighter's projectile | Length | How it is built |
|---|---|---|---|
| `projectile_panda.wav` | Master Bao's Bamboo Gale | 0.36 s | A hollow bamboo-tube "PONK" on A4 (odd harmonics), then a swirling gust whose band circles at 11 Hz as it falls away from 2.6 kHz, with a flurry of leaves |
| `projectile_bear.wav` | Captain Salmon's River Breaker | 0.36 s | A hard slap on the water and a deep cartoon "BLOOP" (a 210 Hz bubble gliding up), a dark churning surge full of gurgling bubbles rushing off, a brief spray, three bigger bubbles behind |
| `projectile_rhino.wav` | Iron Horn's Forge Bolt | 0.34 s | Hammer on anvil: a bright "TANG" on G5 (inharmonic anvil modes up to 5 kHz) over an iron "chunk", the bolt roaring off, a hiss of hot steel and sparks tinking away |
| `projectile_elephant.wav` | Lao Heffalump's Rain Squall | 0.40 s | A lightning strike "kr-r-rack" (four broadband snaps in 40 ms and a falling 6 kHz zap), thunder rolling under it, a squall gust blowing off and a patter of raindrops |
| `projectile_tiger.wav` | Tig-Hu's Ember Slash | 0.38 s | Three claw rakes 22 ms apart (bright "shrk"s falling from 7.5 kHz) igniting into a flame "FWOOMP" that flares and sags, then fire-crackle embers popping |
| `projectile_monkey.wav` | Xiao Wukong's Golden Nimbus | 0.36 s | The staff's dry "tok" on C6 and a soft cloud "POOF", then the cloud zipping off on a dizi slide whistle up D5 → D6 ("fwee-OOP") trailing a golden tinkle A6 C7 D7 |
| `projectile_crane.wav` | Lady Lotus's Lotus Fan | 0.36 s | The silk fan snapping open (bamboo ribs clattering "trrk" into a silk "fwap"), a guzheng "ting" bent up G5 → A5 as the left hand presses the string, a silken sweep of air |
| `projectile_kangaroo.wav` | Roo-Roo's Red Dust Jab | 0.32 s | A leather glove "PAP!" (hard slap, hollow 380 Hz pop, body thump), a quick jab "fwip" flying off, a gritty puff of dust and a little boxing-ring bell "ding" on D6 |
| `projectile_rabbit.wav` | Jade Rabbit's Neon Riff | 0.34 s | One hard D3 power-chord "CHUNK" palm-muted at 50 ms, and a pinch-harmonic squeal on A6 that widens its vibrato and dives a tone, through the jade guitar's amp |
| `projectile_mouse.wav` | Xiao Shu's Saffron Spark | 0.24 s | A tiny high spark crack, a buzzing arc "BZZT" (noise gated at a jittery 120 Hz), a falling electric "tzew" D7 → D6 and a few stray sparks |
| `projectile_frog.wav` | Lily-Za's Lily Skipper | 0.36 s | The paddle's ping-pong "POK" sends the lily pad off; it skips across the water four times, quicker and quicker, each a wet pat and a rising plip up the scale (G5 A5 C6 D6) |
| `projectile_duck.wav` | Auntie Yaya's Paper Gale | 0.34 s | An opera bangu "TAK!" and the oiled-paper umbrella popping taut ("FWUMP" with a crackle of paper), then a gale of flapping paper, "brrrrp", its flap slowing from 34 to 20 Hz |
| `projectile_unicorn.wav` | Princess Sparkle's pink crystal heart | 0.36 s | A crystal "TING" on D6 with A6 (pearl-glass partials) as the heart forms over the palm-thrust thoom, a cute "ba-dum" heartbeat, then the heart whooshing off (a band falling 5 → 1.6 kHz) trailing twinkles in D7-D8. Its impact is `projectile_unicorn_hit_N` (see [Princess Sparkle](#princess-sparkle-the-unicorn)) |

### Combo hits

Every Fighter has a 3-hit Combo (tap Swing three times): hits 1 and 2 are quick light blows, hit 3 the finisher. Each Combo hit plays the animal's layer as it strikes (the client's `combo` event, so a miss sounds too), and a landed one adds the generic hit body (`hit_N`, softer and pitched up for hits 1-2, and the hit note) **under it**, so the lights are small characterful layers (their lows are thinned out above about 450 Hz, the body already has the thump) and the finishers are bigger. The client plays `combo_<animal>_1` for hit 1, `combo_<animal>_2` for hit 2 if the file exists (otherwise `_1` at `pitch_scale` about 1.12), and `combo_<animal>_3` for the finisher. Play them at about -2 dB for the own Fighter and -5 dB for others, with a small random `pitch_scale` (0.95–1.05) on hits 1–2 only (the finishers' pitched parts are tuned to the key). A finisher's impact sits about 50 ms in (60–70 ms for the Rhino and the Elephant), after a short wind-up, so it still lands with the hit body. Pitched parts use D minor pentatonic. Rendered by `make_sfx.py` (`combo_*`); peaks -1 dBFS. `combo_rabbit_3` and `combo_mouse_1` are denser than the rest (about 4-6 dB louder at the same peak), so the client plays them 4 dB and 3 dB lower (`Client._combo_fx`).

| File | When it plays | Length | How it is built |
|---|---|---|---|
| `combo_panda_1.wav` | Master Bao's Combo, paw jab (hits 1–2) | 0.18 s | Soft furry pat: a muffled slap and a brush of fur over a low wood tok on D5 (A4 under it) |
| `combo_panda_3.wav` | Master Bao's Combo, the Belly Bounce finisher (hit 3) | 0.55 s | Big rubbery "BOI-OING": a twangy spring leaping D3 → D4 and settling on A3 with a wobble, through a sweeping "boi-oing" mouth filter, a soft belly thump and a rubbery slap |
| `combo_bear_1.wav` | Captain Salmon's Combo, claw swipe (hits 1–2) | 0.2 s | Quick swish and a grainy claw scratch sliding down from 6.5 to 2.5 kHz |
| `combo_bear_3.wav` | Captain Salmon's Combo, two-handed overhead slam (hit 3) | 0.55 s | A downward whump of air into a heavy thud: crack, dirt crunch, deep falling thump, wood knocks on D4 and A5, driven |
| `combo_rhino_1.wav` | Iron Horn's Combo, headbutt (hits 1–2) | 0.2 s | Hard knock and a hollow horn "clonk" (inharmonic modes on A5) over a short skull thump |
| `combo_rhino_3.wav` | Iron Horn's Combo, shoulder-charge finisher (hit 3) | 0.55 s | Two quick stomping steps and a rush of air into a heavy body thud (crunch, deep thump, wood knock on A4), then a last stomp as he ploughs on |
| `combo_elephant_1.wav` | Lao Heffalump's Combo, trunk slap (hits 1–2) | 0.2 s | Wet rubbery slap: a sharp slap and a squelch whose formant drops 2.2 kHz → 500 Hz |
| `combo_elephant_3.wav` | Lao Heffalump's Combo, wide trunk sweep (hit 3) | 0.6 s | Broad whoosh swinging round into a big wet slap and thump, then a tiny trumpet toot A4 → D5 |
| `combo_tiger_1.wav` | Tig-Hu's Combo, claw rake (hits 1–2) | 0.22 s | Three fast scratchy rakes 45 ms apart, each sliding a little lower |
| `combo_tiger_3.wav` | Tig-Hu's Combo, spinning tail whip (hit 3) | 0.5 s | A whirling whoosh (band circling at 12 Hz) into a sharp whip crack (broadband click, bright noise, a falling 4 kHz zing) and a small body smack, the whirl trailing off |
| `combo_monkey_1.wav` | Xiao Wukong's Combo, staff poke (hit 1) | 0.15 s | Quick dry wooden tok on C6 with D6 over it |
| `combo_monkey_2.wav` | Xiao Wukong's Combo, twirling sweep (hit 2) | 0.26 s | A light tok on A5 as the staff clips, then it whirrs on round (whup-whup-whup, slowing and falling) |
| `combo_monkey_3.wav` | Xiao Wukong's Combo, pole-vault kick (hit 3) | 0.55 s | The staff flexing with a springy boing (D4 → A4, ringing on), a short whoosh up and a hard kick thwack |
| `combo_crane_1.wav` | Lady Lotus's Combo, wing slap (hits 1–2) | 0.2 s | Fluttering feather flap (noise chopped at 45 Hz) into a light, bright slap |
| `combo_crane_3.wav` | Lady Lotus's Combo, long-legged crane kick (hit 3) | 0.45 s | A thin rising whoosh of the leg, a crisp snap, then an elegant dizi flick from D6 up to A6 |
| `combo_kangaroo_1.wav` | Roo-Roo's Combo, bare-paw jab (hits 1–2) | 0.15 s | Quick light "pap": a hand slap with a short hollow ring near 1.5 kHz (no glove, unlike `kangaroo_punch`) |
| `combo_kangaroo_3.wav` | Roo-Roo's Combo, tail-lean double-foot kick (hit 3) | 0.55 s | The tail taking the weight with a springy creak and a little boing (D4 → F4), then two hard foot thwacks 70 ms apart |
| `combo_rabbit_1.wav` | Jade Rabbit's Combo, guitar-neck jab (hits 1–2) | 0.18 s | Wooden knock on D5 and the strings buzzing palm-muted (D3/A3 electric pipa, driven) |
| `combo_rabbit_3.wav` | Jade Rabbit's Combo, power-strum finisher (hit 3) | 0.6 s | One bright distorted D power chord (D4 A4 D5 on the jade electric pipa through the amp, as in `rabbit_riff`) with a short ring, over a sound-pulse "whoomph" (low swell and a soft taiko) |
| `combo_mouse_1.wav` | Xiao Shu's Combo, lightning nibble (hits 1–2) | 0.13 s | Three-click teeth crunch and a tiny "nyip" squeak A6 → D7 |
| `combo_mouse_3.wav` | Xiao Shu's Combo, scurry-through (hit 3) | 0.45 s | A squeaky bump as she slips through ("eep!", D6 → F6 → D6), a patter of tiny feet and a whoosh rushing past, bright then duller |
| `combo_frog_1.wav` | Lily-Za's Combo, ping-pong "PIK" (hit 1) | 0.12 s | High bright celluloid tap: A7 shell ring with an A6 cavity; shorter and higher than `pingpong_pok` |
| `combo_frog_2.wav` | Lily-Za's Combo, the answering "POK" (hit 2) | 0.14 s | Lower, hollower tap: D7 ring, D6 cavity, a little paddle wood on D5 |
| `combo_frog_3.wav` | Lily-Za's Combo, forehand smash (hit 3) | 0.58 s | Whippy swish into a hard SMACK (crack, the ball's shell ring on E7 over its E6 cavity, as in `pingpong_pok`; E is the key's passing note), paddle wood on D5, thump), then the ball skittering away on D7 F7 G7 |
| `combo_duck_1.wav` | Auntie Yaya's Combo, umbrella poke (hit 1) | 0.18 s | Rustle of folded cloth and the tip's tok on C6 (D6 over it) |
| `combo_duck_2.wav` | Auntie Yaya's Combo, poke and scold (hit 2) | 0.32 s | The poke (tok on G5) and a short tutting "quack!" F5 → G5 → D5 (formant voice from `make_voice.py`) |
| `combo_duck_3.wav` | Auntie Yaya's Combo, full umbrella swing (hit 3) | 0.55 s | Cloth whoosh into a fluttering "FWAP", the solid shaft tok (A4 with D5), a thump and a little boing D5 → A5 |
| `combo_unicorn_1.wav` | Princess Sparkle's Combo, horn poke (hit 1) | 0.17 s | A short thrust swish and the pearl horn tip's glassy "tink" on A6 (D6 under it), a pinch of sparkle dust and two tiny twinkles |
| `combo_unicorn_2.wav` | Princess Sparkle's Combo, second horn poke (hit 2) | 0.18 s | The same poke a step up: the "tink" on C7 over F6, so the two pokes climb |
| `combo_unicorn_3.wav` | Princess Sparkle's Combo, the dash-through (hit 3) | 0.55 s | A quick rush in to the horn's impact at 50 ms (glassy TING on D6/A6, a slap, a body thump), a whoosh rushing past that turns duller as she comes out behind them, a sparkle trail of chimes up D6 → D7, and two dainty hoof clip-clops (G5, D5) at 0.36 and 0.42 s as she lands behind |

### Princess Sparkle (the unicorn)

The secret unicorn's own move sounds (`docs/princess-sparkle.md`; animal id `unicorn`). Her horn is her club, so where the others knock wood she strikes a pearl horn: glassy, near-harmonic "tinks", and everything she does glitters with high pentatonic chimes and sparkle dust. Her Combo hits are in [Combo hits](#combo-hits) and her cast in [Projectile casts](#projectile-casts); the rest are below. Her neighs and cries are the voice set's (`voice/unicorn_*`), not these. Rendered by `make_sfx.py` (`combo_unicorn_*`, `projectile_unicorn*`, `unicorn_*`), mono except the fanfare; pitched parts on D minor pentatonic. Not wired into the client yet.

| File | When it plays | Length | Playback note |
|---|---|---|---|
| `projectile_unicorn_hit_1.wav`, `projectile_unicorn_hit_2.wav` | The pink crystal heart hits a Fighter (`projectile_impact` for `unicorn`) | 0.45 s | The heart bursting: a soft "pomf" and a glass crack, then shards tinkling down (take 1: C7 A6 G6 F6 D6; take 2: D7 G6 A6 D6 F6, a touch quicker) in sparkle dust. A layer over the hit body; pick a take at random, about -6 dB like the cast, no pitch randomisation. Levelled like the casts (-14.5 dB weighted RMS, soft-limited at -1 dBFS) |
| `unicorn_beam_charge.wav` | Horn Beam's Telegraph, as she rears up | 0.55 s | Her rearing whoosh, magic gathering in the horn (a glassy tone swelling D5 → A5 with a quickening tremolo, a breath rising 1.5 → 6 kHz) and chimes climbing D6 F6 G6 A6 C7 D7 ever closer together, cresting at the very end. Start it so it ends as the beam fires: if the Telegraph is not about 0.55 s, start it `0.55 - telegraph` s late (or at once, and let `unicorn_beam_fire` cut over it) rather than changing its pitch. 0 dB for the own Fighter, -4 dB for others |
| `unicorn_beam_fire.wav` | The beam ignites (the Telegraph ends and the beam starts) | 0.45 s | A bright glittering "PSHAAA" (noise 1.2-7 kHz), a soft low push and a crystal chord blooming on D5 A5 D6 F6. Play it once, together with the loop's start; it covers the loop's entry |
| `unicorn_beam_loop.wav` | While the Horn Beam fires (about 1 s) | 2.0 s | **Loop**, seamless: its `.import` sets `edit/loop_mode=2` (Forward), loop from 0 to the end (88 200 samples); keep that on reimport. Play it with `Sfx.play_loop("unicorn_beam_loop", beam_time, db)` for the beam's time (renew it each frame if the beam can be cut short, or `stop_loop` when it ends; it fades out over 0.15 s). About -6 dB for the own Fighter, -9 dB for others (it is dense: -11 dB weighted RMS at a -1 dBFS peak). Long enough never to repeat within one beam: a soft buzzing core on D4 with a twin 1 Hz above, a rainbow chord A5 C6 D6 F6 G6 A6 C7 D7 whose brightness rolls up the notes once a second, a 12 Hz flutter, glittering air and 16 chime twinkles. Optionally nudge `pitch_scale` (0.97-1.03) as she steers |
| `unlock_sparkle.wav` | The secret code unlocks her on the fighter select screen (with the rainbow flash) | 2.8 s | Stinger, stereo, non-positional, 0 dB. A glittering "ting!" (D7 A6 D6) and a guzheng glissando sweeping up D5 → D7, then the Tiger call on crystal chimes (D6 F6 G6 A6 C7) climbing to a held D7 at 1.2 s instead of falling back, under a diva choir "aaah" (D5 F5 A5) and shimmering twinkles; big hall. Her unlock neigh (`voice/`) plays on top: start it about 1.2 s in, on the held D7, or at 0 to neigh over the glissando |

### LAO-9000, the Giant AI

The Giant AI's fight (Boss Rush) has its own sounds: a computer's, made cartoon (key clacks, UI beeps and chimes, alert dings, fans, a dial-up modem, a CRT). Every pitched beep and chime is on D minor pentatonic, E only as a passing note. Rendered by `make_sfx.py` (`ai_*`, mono); render them all with:

```sh
python3 tools/audio/make_sfx.py $(python3 tools/audio/make_sfx.py --list | grep '^ai_')
```

**Levels:** unlike the rest of the set they are matched by loudness: each is scaled so its loudest 0.3 s measures -16 dB on the script's weighted RMS (`AI_LOUDNESS_DB`; the `wloud` column of the analysis table), then soft-limited at -1 dBFS with at most 4 dB of limiting (`AI_MAX_LIMIT_DB`). A few very peaky ones (`ai_rm_rf` -17.5, `ai_part_break` -16.3, `ai_unplug` -19.8) land a little under the target; the dense ones (beeps, chimes, the blue-screen tone) peak well under -1 dBFS. For comparison the borrowed sounds they replace measure -14 (`parry`), -15.6 (`swing_charge`) and about -22 (`hit_N`, `hit_full`). Fades in 3 ms, out 30-350 ms; first and last samples zero except on the loops (which start on their quietest zero crossing).

**Playback:** `AiSfx` (`scripts/client/ai_sfx.gd`) maps each moment of the fight to a file, its level and pitch, and the borrowed sounds it played before; if a file is missing its fallback plays, and a cue with neither stays silent. The levels below are its `db`. Loops play through `Sfx.play_loop(sound, seconds, db)` on their own player for a set time, then fade out over 0.15 s (`Sfx.LOOP_FADE`). Their `.import` sets `edit/loop_mode=2` (Forward); keep that if you reimport them.

| File | When it plays | Length | How it is built; playback |
|---|---|---|---|
| `ai_glyph_1.wav` … `ai_glyph_4.wav` | A fan or spiral fires its glyph shots (`ai_fire`, FAN or SPIRAL) | 0.16 s | A light keyboard clack (switch click, plastic keycap modes 2.3-3.3 kHz, bottom-out thock, upstroke), a tiny square pip (D6, F6, G6, A6 by take) and a breath of air flying off. Four keys: pick one at random, -6 dB, pitch ±2% |
| `ai_rm_rf.wav` | The `rm -rf` volley fires (`ai_fire`, VOLLEY) | 0.42 s | A hard key slam with the switch spring pinging, then at 0.11 s the Enter key (a doubled clack, the stabiliser wire rattling) and a low thoom as it launches. -3 dB |
| `ai_tell_lock.wav` + `ai_lock_on.wav` | Lock-on Telegraph (`ai_telegraph`, LOCK; 2.0 s) | 0.25 s + 2.0 s | A fast A6/D7 targeting trill, then beeps climbing D5 → D7 ever closer together (gap 0.22 s, each 10% shorter) over a servo whine rising D4 → D5, landing at 1.72 s on a held, chattering D7 over A6 "locked" tone as it fires. -5 dB and -3 dB |
| `ai_lock_fire.wav` | A Lock-on fires (`ai_fire`, LOCK) | 0.40 s | A sharp electronic zap: a click and a bright FM "tzzEW" falling 5 kHz → 180 Hz in 0.12 s, ring-modulated grit and a crackle of static. -2 dB |
| `ai_scan_charge.wav` | The scan line's Telegraph (`ai_telegraph`, SCAN; 1.4 s), after `ai_tell_scan` | 1.4 s | A dial-up handshake, sped up: the answer tone on C7 (about 2.1 kHz) with phase-reversal dips, "bong" chirps hopping D6/D7, then the screech (Bell-103 FSK data at 300 baud and a hiss band rising 1.5 → 3.2 kHz) swelling over the beam's saw climbing D3 → D5. -5 dB |
| `ai_scan.wav` | A scan line starts sweeping (`ai_sweep`, SCAN) | 2.2 s | A "TSSHH" as the beam ignites, then its buzzing D3 hum with the modem screech riding on it (FSK warble, a hiss band rocking 1.3-3.1 kHz like the line rolling across), dying away. -4 dB |
| `ai_load_sweep.wav` | The loading bar starts sweeping (`ai_sweep`, LOAD) | 2.6 s | A progress-bar whir: a hard-drive whine settling on A6, seek-head chatter at 38 Hz, the bar's segments filling as soft ticks climbing D5 → D7. -5 dB |
| `ai_wall.wav` | The wall of output starts rolling (`ai_sweep`, WALL) | 2.8 s | A scrolling data rush: a dense patter of tiny printer blips on D6-D7 notes of the key, a band of data noise chattering at 25 Hz, a low D2 drone; swells in by 0.35 s and rolls away. -3 dB |
| `ai_shot_hit.wav` | A glyph or command shot hits a fighter (`ai_shot_hit`); also a sweep hitting one (`ai_sweep_hit`) at `pitch_scale` 0.6674 (a fifth down, A6 → D6) and -4 dB | 0.5 s | The system-alert "ding": a bright bell on A6 with D6 under it, a tick and a small padded thump. -3 dB |
| `ai_lock_hit.wav` | A Lock-on hits a fighter (`ai_shot_hit`, k LOCK) | 0.8 s | The critical-error chord: a hard, overdriven square stab D4 D5 F5 A5 D6 sagging a little, over a crack and a heavy thump. 0 dB |
| `ai_parry.wav` | A fighter Parries a shot (`ai_parry`) | 0.55 s | An "access denied" buzz (flat square D3 with A3, chopped at 50 Hz) flipped at 0.12 s into a bright return whoosh climbing 600 Hz → 3.5 kHz and a "ting" on D7. -1 dB; a Lock-on's at 0 dB and `pitch_scale` 0.8909 (a tone lower) |
| `ai_return_hit.wav` | A Parried shot hits the AI (`boss_hit` with `back`) | 0.55 s | A crunchy glitch (noise and tones cut up, repeated, reversed, bit-crushed to 5 bits) and a pained beep wobbling down A5 → D5. -5 dB; a Lock-on's at 0 dB and `pitch_scale` 0.8909 |
| `ai_tell_fan.wav` | Fan Telegraph | 0.4 s | Chimes fanning out from D6 to A5 and G6, 25 ms apart. -5 dB |
| `ai_tell_spiral.wav` | Spiral Telegraph | 0.4 s | A quick twirl D6 F6 G6 A6 G6 F6, 30 ms a note. -5 dB |
| `ai_tell_volley.wav` | Volley (`rm -rf`) Telegraph | 0.3 s | Two blunt square warning blips on D5. -5 dB |
| `ai_tell_scan.wav` | Scan Telegraph | 0.32 s | One soft tone gliding up D5 → D6. -5 dB |
| `ai_tell_wall.wav` | Wall of output Telegraph | 0.5 s | Three heavier square notes falling A5 F5 D5 over a D4 chime. -4 dB |
| `ai_tell_load.wav` | Loading bar Telegraph | 0.3 s | Four ticks stepping up D6 F6 G6 A6. -5 dB |
| `ai_overheat.wav` | It Overheats (`ai_overheat`) | 1.6 s | A relay clunk, the fans spinning up from nothing to a whine on A6 (blade pass 5 → 195 Hz), a steam hiss bursting out at 0.45 s. -2 dB |
| `ai_bluescreen.wav` | Its screen goes blue (with `ai_overheat`) | 0.6 s | A flat error tone: a dead steady soft square on D5 over a grumbling E4. -9 dB |
| `ai_overheat_loop.wav` | Under the Overheat (from `ai_overheat` for its `w` seconds, stopped at `ai_reboot` or `boss_defeated`) | 2.0 s | Loop, seamless (every rate a whole number of cycles in 2 s, circular filters): the fan drone at full spin, blade pass 195.6 Hz, its whine on A6 swaying a little, air noise. -12 dB |
| `ai_reboot.wav` | It reboots (`ai_reboot`) | 2.2 s | An OS start-up jingle parody: the PC speaker's POST beep on D7, hard-drive chatter, then a dreamy pad (F4 A4 C5 D5 G5, detuned pairs) swelling under bell chimes climbing D5 F5 A5 C6 D6 and a sparkle on A6, in a small room. -3 dB |
| `ai_typing.wav` | While a Taunt (`AiTaunt`) or a line of its opening speech (`AiSpeech`) types | 1.0 s | Loop, seamless: 18 key presses on different keys at uneven times, one a spacebar thock. Kept going every frame while the line types (`AiSfx.typing`, it stops 0.1 s after the last call); -18 dB for Taunts, -16 dB for the speech. Without the file, the old `ui_click` every third character plays |

**For the gameplay pass** (rendered and in `AiSfx.CUES` with suggested levels, not played yet): play them with `AiSfx.play(sfx, "<cue>")`, the loop with `AiSfx.loop(sfx, "desperation", seconds)` / `AiSfx.stop(sfx, "desperation")`.

| File | Cue | Length | How it is built; suggested level |
|---|---|---|---|
| `ai_part_break.wav` | `part_break`: a part of it breaks | 0.9 s | Screen glass cracking (three quick cracks with the pane's crunch, inharmonic glass shards ringing), crackle spreading, then sparks spitting with a 120 Hz buzz; saturated. -1 dB |
| `ai_unplug.wav` | `unplug`: it is unplugged | 0.9 s | The prongs scraping, a hollow "schlunk" pop as the plug comes free, then the power-down thunk: a hum dropping 120 → 30 Hz under a heavy thump and a switch-off "tchk". 0 dB |
| `ai_power_out.wav` | `power_out`: its power fails | 2.2 s | Everything winds down: the fan, its whine and a held D5 A5 D6 beep chord all slowing like a tape stopping, a last relay click at 1.95 s. -2 dB |
| `ai_ad_pop.wav` | `ad_pop`: a pop-up ad appears | 0.25 s | A bubbly "bloo-OOP", D6 then A6, each swooping up into its note. -5 dB, pitch ±2% |
| `ai_ad_close.wav` | `ad_close`: a pop-up is closed | 0.1 s | A crisp mouse click and a tiny blip dropping G6 → D6. -5 dB, pitch ±3% |
| `ai_ctrl_z.wav` | `ctrl_z`: it undoes (Ctrl+Z) | 0.9 s | A tape-rewind glitch: a burst of clacks and beeps played backwards and speeding up (0.8x → 3.5x) into a chipmunk squeal, stuttering, over a tape whir, ending on a stop click. -2 dB |
| `ai_desperation.wav` | `desperation`: its desperation phase | 2.0 s | Loop, seamless: two klaxon "AWOO" blasts a second apart (a nasal square scooping A4 → D5) and a countdown clock tick with a D7 pip every half second. -10 dB, `AiSfx.loop` |
| `ai_shutdown.wav` | `shutdown`: it is beaten and powers down | 3.0 s | A relay clunk, the start-up chimes in reverse (D6 C6 A5 F5 D5), the fans winding down, a CRT's 15.7 kHz whine (with 7.9 kHz under it) fading, then at 2.1 s the tube collapsing: a "thoomp" and a crackle of static discharge. 0 dB |
| `ai_tile_delete.wav` | `tile_delete`: a floor tile is deleted | 0.7 s | A digital crumble: a bit-crushed crunch and a cascade of tiny square blips tumbling down the key from D7 to D4, ever quieter. -4 dB, pitch ±4% |
| `ai_firewall.wav` | `firewall`: a firewall rises | 1.2 s | A rising energy barrier: a chorused saw humming up D3 → D5 over 0.7 s, crackling energy around it, settling in a shimmer of D5 and A5. -3 dB |

### Master Eight-Iron, the Giant Octopus

The Giant Octopus's fight (Boss Rush rung 2, `docs/boss-octopus.md`) sounds like a snobbish golf pro on a wet wooden ship: club whooshes and clangs, suckers squelching, deck planks, hull and rigging creaking, the sea. The tuned parts sit on D minor pentatonic: the clash's club heads (D6, A6) and its shimmer (D7, A7, C8), the stretching tentacle (G5 to D6), the dizzy bubbles (D6-C7) and the last plop (D4). Rendered by `make_sfx.py` (`octopus_*`, mono, so Godot can place them on the octopus or the tentacle); render them all with:

```sh
python3 tools/audio/make_sfx.py $(python3 tools/audio/make_sfx.py --list | grep '^octopus_')
```

**Levels:** matched by loudness like the Giant AI's cues (`BOSS_PREFIXES` in the script): the loudest 0.3 s of each measures -16 dB weighted RMS (the `wloud` column), soft-limited at -1 dBFS with at most 4 dB of limiting. The peaky ones land a little under that: `octopus_club_land` -18.4, `octopus_regrip` -19.1, `octopus_ink` -17.5. Peaks are -1.1 to -3.1 dBFS. Fades in 3 ms, out 40-300 ms, and every file starts and ends on a zero sample. None of them loops.

**Playback:** each file is named after the sim event that plays it (the contract in `docs/boss-octopus.md`), and the client plays it when that event arrives (the boss-builder wires them; a missing file is skipped). Suggested levels are below; play `octopus_clash` loudest, since it is the reward.

| File | Event: when it plays | Length | How it is built; suggested playback |
|---|---|---|---|
| `octopus_practice.wav` | `octopus_practice`: the practice swing, its club swing's Telegraph | 0.62 s | Two fussy practice whooshes (band-passed noise sweeping 0.5-2.6 kHz, then a quicker 0.7-3.4 kHz) and at 0.44 s a "tsk" (a tongue click) with a little sucker squelch. -3 dB, at the tentacle |
| `octopus_swing.wav` | `octopus_swing`: the big swing sweeps across its arc | 0.62 s | A heavy wet whoosh: a low body and a bright crest gliding 250 Hz to 2.6 kHz and back, peaking at 0.3 s, the mass of it going by (a 110 Hz thump), spray droplets flying off and a squelch at the end. 0 dB, pitch ±3% (it swings two tentacles at once in its Rage) |
| `octopus_clash.wav` | `octopus_clash`: a fighter's charged Swing wins a Club clash | 1.6 s | The reward: a huge CLANG (a crack, a steel slap, a 320 → 120 Hz thump, two inharmonic club heads on D6 and A6), saturated, then the ring-out shimmer of bells on D7, A7 and C8 beating slowly and fading over a second, with the knocked-away club whirling off. +2 dB, non-positional or at the tentacle |
| `octopus_club_land.wav` | `octopus_club_land`: the knocked-away club lands on the deck | 0.7 s | A club clattering onto planks: four bounces, ever quicker and lower (0, 0.16, 0.27, 0.34 s), each a knock rung through the deck boards (modes 190-1350 Hz) with the steel head tinking on G6 and C7, then a short skid. -4 dB, at the club, pitch ±4% |
| `octopus_sever.wav` | `octopus_sever`: a bare tentacle is severed | 0.95 s | Cartoon, never gory: a rubber band stretched until it squeaks up G5 → D6, a SNAP with a "thwup" falling 1.4 kHz → 220 Hz and a wobbly boing, then at 0.5 s a splash into the sea with droplets. 0 dB |
| `octopus_heave.wav` | `octopus_heave`: it pulls a rail down (the deck tilt starts) | 2.2 s | Hull timbers groaning (stick-slip creaks at 18-70 jerks a second rung through the hull's 95-1100 Hz modes), four rigging squeaks (160-300 Hz creaks through a rope block), the sea sloshing along the side in two swells with plips, and a low 70 → 45 Hz shift of the ship's weight. -2 dB, at the low rail |
| `octopus_ink.wav` | `octopus_ink`: it squirts the ink fairway ("the rough") | 0.72 s | A spluttering squirt (a jet rising 0.9 → 2.8 kHz, gated 24 times a second) over the siphon's squelch, then at 0.24 s a broad wet SPLAT with a thump and drips. -2 dB, at the ink line's start |
| `octopus_regrip.wav` | `octopus_regrip`: a bare tentacle takes a fresh club from the caddy bag | 0.85 s | Clubs rattling in the bag (steel tinks A6-D7 and shaft knocks, muffled by the bag), then at 0.55 s a suction POP (a sine 260 → 1100 Hz) as the suckers close on the grip. -3 dB, at the bag |
| `octopus_stunned.wav` | `octopus_stunned`: all four tentacles are severed or bare, and its head flops onto the deck | 1.9 s | A heavy wet thud on the planks (deck knock, 130 → 50 Hz thump, slap, squelch) and a little bounce, then from 0.4 s nine dizzy bubbles circling D6 F6 A6 G6 C7 A6 F6 G6 D6 with a woozy 7 Hz wobble, in a small room. 0 dB |
| `octopus_defeated.wav` | `octopus_defeated`: beaten, it slides back into the sea | 3.0 s | A long sliding squelch of suckers letting go of the rail (wet pops, a squeak of the rail), a big plunge at 0.85 s, then a long sinking gurgle: bubbles ever lower (1.3 kHz down to about 250 Hz) and sparser over a low burble, and one last plop on D4 at 2.72 s. 0 dB, non-positional |

#### Round 2: teaching the clash, caddy crabs, tee shots, the back nine

The second set (`docs/boss-octopus.md`, "Round 2"), in the same script and matched the same way (-16 dB on the loudest 0.3 s, at most 4 dB of limiting), with two cues deliberately under it (`BOSS_LEVEL_OFFSET_DB`): `octopus_tink` 2 dB under (a blocked strike must never sound like a reward) and `octopus_clash_ring` 14 dB under (a tick that must not mask the clash). Peaky impacts land a little under the target: `octopus_tee_up` -17.6, `octopus_fore` -17.1, `octopus_barrel_hit` -19.2, `octopus_barrel_returned` -18.5, `octopus_barrel_overboard` -17.6, `octopus_crab_out` -20.5. Peaks -1.1 to -4.4 dBFS (the clash ring -15.1). All mono except the stereo stinger `octopus_back_nine`, which is in the octopus music's **G shang** (G A C D F) and uses its squeezebox. Everything starts and ends on a zero sample except the two loops, `octopus_ink_bubble` and `junk_crate_slide` (no fades; their `.import` files have loop on, `edit/loop_mode=2`).

| File | Event: when it plays | Length | How it is built; suggested playback |
|---|---|---|---|
| `octopus_tink.wav` | `octopus_tink`: a strike bounces off an armed tentacle or the head outside an opening (with "BLOCKED") | 0.36 s | The opposite of a hit: a deadened steel "tunk" (a damped A5 clank low-passed at 2.2 kHz, no wood, no thump, nothing rings), then a limp "bwoop" sagging D5 → A4 like a shrug. Centroid 1.3 kHz against a hit's bright tok. 0 dB, at the struck spot, pitch ±3% |
| `octopus_clash_ring.wav` | The timing ring closes on the club (client-side, from the sim's swing timing) | 0.06 s | One glassy tick on C8 (4.2 kHz with a 2.42 overtone) and a faint click, 9 ms decay; 92 % of its energy is above the clash's clang, and it is 14 dB under the other cues. 0 dB, at the club; play it even when the clash plays at the same moment |
| `octopus_crab_out.wav` | `octopus_crab_out`: a caddy crab scuttles out of the bag with a club | 0.62 s | A rustle of the bag's canvas, a clink of the club (D7), then a skitter of claw clicks in uneven pairs (about 14 a second, 1.8-5.5 kHz with a hint of shell) fading as it runs off. 0 dB, at the bag, pitch ±5% |
| `octopus_crab_hit.wav` | `octopus_crab_hit`: a strike knocks a crab flying | 0.45 s | A cartoon BONK on the shell (a hollow 620 Hz note with a 2.7× overtone, a click and a little wood tok), a "whee" squeak rising 1.9 → 2.9 kHz as it spins off and the club clinking free (A6). 0 dB, at the crab |
| `octopus_crab_overboard.wav` | `octopus_crab_overboard`: a knocked crab goes into the sea (its club lost) | 1.35 s | A tiny falling squeal, a squeaky "eeeee" sliding A6 → D5 with a frantic 16 Hz flutter, then a small splash with plips at 0.85 s. -2 dB, at the crab |
| `octopus_crab_delivered.wav` | `octopus_crab_delivered`: a crab reaches its tentacle, which re-grips | 0.55 s | Two claw clicks, then a smug clink-clink of steel, G6 then D7 ("there you are, sir"). -2 dB, at the tentacle; plays instead of `octopus_regrip` |
| `octopus_tee_up.wav` | `octopus_tee_up`: it tees up a barrel at the stern | 0.75 s | Two quick taps of a wooden tee into the deck, then at 0.22 s the barrel set down on it (a hollow cask knock through modes 140-2450 Hz, its hoops chattering) and a little settling wobble. -3 dB, at the tee |
| `octopus_fore.wav` | `octopus_fore`: the drive, the barrel launched down its lane | 1.15 s | A heavy downswing whoosh, then at 0.2 s a huge THWACK of a driver on the barrel (a sharp crack, the cask ringing hard, an 820 Hz wood tok, a 180 → 50 Hz thump, saturated) and the barrel tumbling away (a falling whoosh pulsing as it turns). +1 dB, at the tee; in Rage play it once for the fan, not once a barrel |
| `octopus_barrel_hit.wav` | `octopus_barrel_hit`: a driven barrel strikes a fighter | 0.55 s | A hollow barrel BOOM against the body (crack, the cask ringing, a slap and a thump) with the hoops rattling, saturated. Unlike `hit_N`: no clean tok, a cask. 0 dB, at the fighter, pitch ±4% |
| `octopus_barrel_returned.wav` | `octopus_barrel_returned`: a fighter golfs a barrel back at it | 0.8 s | The satisfying clean "thock" (a bright wood tok on C6 over a tight 220 → 90 Hz thump and a light cask knock), a "good shot" ping G6 then D7, and the barrel whooshing away rising 0.6 → 3.2 kHz. +1 dB, at the fighter |
| `octopus_barrel_smash.wav` | `octopus_barrel_smash`: a golfed-back barrel bursts on its face | 1.3 s | Cartoon: a big CRUNCH (crack, hollow boom, grainy splinter burst, a wet slap of the face), then staves clattering everywhere (a scatter of wood toks 0.5-1.8 kHz, ever sparser, to 1 s), a loose hoop boinging (420 → 330 Hz spring) and rattling away. Saturated. +1 dB, at the face |
| `octopus_barrel_overboard.wav` | `octopus_barrel_overboard`: a barrel leaves the deck | 1.3 s | A last knock on the rail, a short tumbling whoosh, a big splash at 0.42 s with droplets and a three-bubble glug as it bobs. -3 dB, where it went over |
| `octopus_grip.wav` | A tentacle rises out of the sea and slaps its grip onto the rail | 0.45 s | Wet, rubbery and cartoon: a broad slap and a fleshy "thwap" falling 520 → 180 Hz, a knock on the rail rung through the hull timbers' modes, a 200 → 70 Hz thump, the suckers clamping (a squelch and a 0.9 → 1.7 kHz suction "tchk" at 0.1 s), then a few seawater drips; saturated. Loudness -17.4 dB (a peaky cue, a little under the target), peak -1.1 dBFS. -2 dB, at the tentacle, pitch ±5% |
| `octopus_ink_bubble.wav` | The toxic ink puddle, the whole time it lies on the deck | 2.0 s, **loop** | Thick and slightly sinister: a sticky low gloop (120-900 Hz noise churning in a 15 Hz grain), eleven slow viscous "blorps" (150-380 Hz, swelling up in pitch, each bursting with a wet pop), a few small fizzing plips and a faint G2 undertone ebbing once a loop. Seamless (circular filters, sounds wrapped round the seam, the G2 a whole number of cycles; seam check 10th percentile), starts on its quietest point. Imported with loop on. Loop it at the puddle while it lasts, quietly (-12 dB), fade out over 0.3 s as it dries; one player per puddle |
| `octopus_ink_sizzle.wav` | A fighter takes damage standing in the ink | 0.34 s | A short acidic fizz: a dense crackle of about 70 tiny pops (1.2-6 kHz, thinning fast) over a 2-5.5 kHz hiss, and two little acid blisters popping. -3 dB, at the fighter, pitch ±8%; rate-limit it (once every 0.4 s per fighter at most) |
| `octopus_back_nine.wav` | `octopus_back_nine`: the Interlude below 60 % health ("Back nine. Now we play properly.") | 3.0 s, stereo | A posh-but-menacing "second half" in G shang: a ship's bell rings twice (G5, "the turn"), the squeezebox (two reeds 13 cents apart and one an octave down, as in the music) doubled by a guzheng minces up the call's head G4 A4 C5 D5 in eighths at the music's tempo to a trilled F5 (the raised little finger), then at 1.7 s the menace: a low taiko and a gong gliding onto G2 under a dark G2-D3-G3 squeezebox drone with a slow tremolo, the call's tail sinking C4 A3 G3, in a room. Non-positional, over the music (duck the music 4 dB) |

#### Round 3: lashes, the grab, chip shots, crab nips, waves

The third set (`docs/boss-octopus.md`, "Round 3"), in the same script and matched the same way (-16 dB on the loudest 0.3 s, at most 4 dB of limiting). Peaky impacts land under the target: `octopus_slam` -19.2, `octopus_grab_miss` -20.5, `octopus_chip` -18.5, `octopus_chip_gone` -18.8, `octopus_crab_nip` -23.0 (a small knock; it stays small). Peaks -1.1 to -4.5 dBFS, all mono, every file starts and ends on a zero sample, none loops. Pitched parts are in **G shang** (G A C D F). The four Telegraphs (`*_windup`, `octopus_chip_aim`, `octopus_wave_warn`) all climb in pitch and swell to their loudest at the very end (their first 0.3 s measure -21 to -41 dB), so the "now" is unmistakable; they are shorter than the shortest Telegraph so the move's own sound follows them. The rewards (`octopus_grab_free`, `octopus_chip_returned`) end on bright rising bells. The view already plays each by its event name (`_cue` in `octopus_boss_view.gd`, with an older sound while a file is missing).

| File | Event: when it plays | Length | How it is built; suggested playback |
|---|---|---|---|
| `octopus_sweep_windup.wav` | `octopus_sweep_windup`: a bare tentacle draws back for a sweep (Telegraph) | 1.0 s | A rubbery tone climbing G4 A4 C5 D5 and swelling, a tightening squelch (0.5 → 1.8 kHz), six sucker pops ever quicker and louder, and a whoosh rising 0.3 → 2.4 kHz to the end. 0 dB, at the tentacle |
| `octopus_sweep.wav` | `octopus_sweep`: the sweep rakes its 140° fan | 0.85 s | A huge wet whoosh, lower and broader than the club swing (180 Hz to 2.2 kHz and back, peak at 0.32 s), a 95 → 50 Hz mass going by, spray, a squelch and a water slap at the end; lightly saturated. 0 dB |
| `octopus_slam_windup.wav` | `octopus_slam_windup`: a tentacle rears for a slam (Telegraph) | 0.95 s | A wet squelch rising 0.3 → 1.8 kHz, a tone climbing D4 G4 A4 D5, rigging creaking ever faster (20 → 80 jerks a second), drips, and a sharp suck of air at the top (0.75 s). 0 dB, at the tentacle |
| `octopus_slam.wav` | `octopus_slam`: the slam hits its strip (and the shockwave) | 0.9 s | A deck-shaking SLAP: broad slap, a 420 → 140 Hz "thwap", the heavy plank knock, the hull timbers booming, a 90 → 35 Hz thump, loose things rattling (wood toks), spray; saturated. 0 dB, at the strip |
| `octopus_grab_windup.wav` | `octopus_grab_windup`: a tentacle curls over its circle (Telegraph) | 0.9 s | Five suction squeaks climbing G5 A5 C6 D6 F6, each sooner and louder (the circle tightening), each with a little pop, over a creeping squelch. 0 dB, at the circle |
| `octopus_grab.wav` | `octopus_grab`: it catches a fighter | 0.6 s | A wet slap and thump, a squelch sliding 1.4 kHz → 500 Hz as it wraps, the rubbery creak of the squeeze, and two sucker "tchk"s; saturated. 0 dB, at the fighter |
| `octopus_grab_miss.wav` | `octopus_grab_miss`: it comes down on an empty circle | 0.5 s | A flat smack on the planks (slap and deck knock), a limp rubbery wobble (260 → 200 Hz) and spray. 0 dB |
| `octopus_grab_free.wav` | `octopus_grab_free`: teammates' strikes free the held fighter (reward) | 0.7 s | A big release POP (sine 250 Hz → 1.2 kHz), a springy boing G5 → D6, and bright bells on D7 then A7. 0 dB, at the fighter |
| `octopus_grab_bite.wav` | `octopus_grab_bite`: the held fighter is bitten and flung | 0.75 s | A cartoon CHOMP: two beak clacks (wood toks 0.9 and 1.1 kHz), a crunchy snap and a thump, then a whoosh as they are tossed; saturated. 0 dB |
| `octopus_chip_aim.wav` | `octopus_chip_aim`: the putter waggle, aim line shown (Telegraph) | 0.62 s | Two dainty swishes, then three steel ticks climbing G6 A6 D7 (0.28, 0.40, 0.50 s), the last the loudest: "ready". 0 dB, at the head |
| `octopus_chip.wav` | `octopus_chip`: the ball is putted | 0.4 s | A crisp tock on D6 with a steel tink on A6 and a click, and the ball whizzing off (4.5 → 1.8 kHz). 0 dB, at the head |
| `octopus_chip_hit.wav` | `octopus_chip_hit`: the ball hits a fighter | 0.35 s | A hard little BONK (900 Hz with a 2.6× overtone, falling a touch), a sharp click and slap, a rebound tick. 0 dB, at the fighter, pitch ±4% |
| `octopus_chip_returned.wav` | `octopus_chip_returned`: a Parry or Swing sends it back (reward) | 0.65 s | A clean bright tock on G6 over a tight thump, a sparkling "good shot" arpeggio D6 G6 D7 and the ball whizzing away rising 1.5 → 5 kHz. +1 dB, at the fighter |
| `octopus_chip_smash.wav` | `octopus_chip_smash`: the returned ball bonks its head | 0.7 s | A rubbery BOINK on the dome (520 → 330 Hz), an offended voiced "oof" sagging 220 → 140 Hz through a wet squelch, and a little dizzy ding on A6. 0 dB, at the head |
| `octopus_chip_gone.wav` | `octopus_chip_gone`: the ball goes over the side | 0.45 s | A soft plop (a 380 Hz bubble rising), a tiny splash and two plips. -4 dB, where it went |
| `octopus_crab_nip.wav` | `octopus_crab_nip`: a crab nips a fighter it runs into | 0.22 s | A tiny "snip-snip": two shell clicks with wood toks and a scissor glint (2.5-5.5 kHz), and an indignant squeak 2.2 → 2.9 kHz. 0 dB, at the fighter, pitch ±6% |
| `octopus_wave_warn.wav` | `octopus_wave_warn`: a wave builds on the low side (Telegraph) | 1.0 s | A rushing roar building (its band climbing 150 Hz → 1.8 kHz), the hull groaning, a low D2/D3 swelling and the ship's bell knocked twice on D6 by the roll. 0 dB, at the low rail |
| `octopus_wave.wav` | `octopus_wave`: the wave washes over the low side | 1.2 s | A broad white crash (0.2-4.5 kHz), a 130 → 50 Hz thump and a slap on the planks, then water rushing across the deck with plips; lightly saturated. 0 dB, at the low rail; it may overlap the arena's cosmetic `junk_wave_crash` |

**The Junk's ship life** (`junk_*`, cosmetic and client-only, for the arena-builder's crates, gulls, waves and sailors). Levelled with the Boss's cues (`junk_` is in `BOSS_PREFIXES`); all mono, to place in 3D. Render them with `python3 tools/audio/make_sfx.py $(python3 tools/audio/make_sfx.py --list | grep '^junk_')`.

| File | When it plays | Length | How it is built; suggested playback |
|---|---|---|---|
| `junk_crate_slide.wav` | A loose cargo crate sliding with the tilt (back nine) | 1.0 s, **loop** | A gritty wooden scrape: stick-slip jerks about 60 a second rung through a crate's hollow modes (120-2300 Hz) over grainy friction noise, with three slow surges a loop. Seamless (circular filters and resonance; seam check 57th percentile), imported with loop on. Loop it while the crate moves, one player per crate; volume and `pitch_scale` (0.8-1.2) from the slide speed, fade out over 0.1 s when it stops. -6 dB |
| `junk_crate_thud.wav` | A sliding crate slams into the mast, the rail or a fighter | 0.6 s | A heavy hollow box thud (crack, the crate's modes, a thump) on ringing deck planks, the cargo inside rattling for 0.25 s; saturated. -3 dB, at the crate, pitch ±6% |
| `junk_gull.wav` | A circling gull calls (ambient, every 6-15 s at random) | 1.0 s | A long "kyaaow" (a harsh nasal voice gliding 700 → 1150 → 640 Hz through a reedy formant at 2.4 kHz, with a rasp) then two short "kyow-kyow"s. -10 dB, at a gull, pitch ±10% so the flock varies |
| `junk_gull_scatter.wav` | Gulls scatter at a big hit (a clash, a smash, a Ring-out) | 1.3 s | A flurry of wing-flaps from five birds (soft 0.3-3.5 kHz bursts, 9-13 a second each, thinning out) and three alarmed squawks. -6 dB, at the flock |
| `junk_wave_crash.wav` | A wave slops over the low rail in a heave | 1.9 s | A rising rush, the crash at 0.35 s (a broad white burst, a 140 → 55 Hz thump and a slap on the planks), then water running off the deck with plips. -3 dB, at the low rail |
| `junk_sailor_cheer.wav` | The cowering sailors cheer when it's Stunned | 1.6 s | A small crowd, no words: seven formant voices (110-190 Hz, each its own vowel and timing) swelling from a murmured "uh" into a rising "aaay!", with scattered claps, in a small room. -6 dB, at the sailors |

**Why the sailors' cheer is numpy, not a voice (ADR 0017):** it is a wordless crowd swell under the Stun, seven murmured vowels blending into one "aaay!" with claps, not a character's lines or cries, so it is kept synthesised in `make_sfx.py`. It was not tried through OpenRouter: the user chose to keep it (2026-12-16) to spend OpenRouter calls on the music first. If the sailors ever get their own lines, voice them with `make_voice.py`.

### Lady Lung, the Pearl Dragon

The Pearl Dragon's fight (Boss Rush rung 3, `docs/boss-pearl-dragon.md`) sounds like a vain, playful cloud dragon, airy and glassy rather than menacing: wind and whooshes for its long body, glass chimes for its Pearl and its moods, soft clouds where a floor would thud. The tuned parts sit on D minor pentatonic: the Pearl's ping (D6, A6, D7), the windup's gong (D4), the groan (C5 D5 A4 D4), the lift-off run (D5 to D7), the whisker twang (A5 to D5), the bolt (D5 to A6), the laugh (A6 D7 C7 A6 C7 A6 G6 A6 G6 F6 D6), the falling chimes (D7 to D5), the imps' hum (D5 to D6) and orb (D6 to A6), the mark's whine (A5 to D7, a D7 'ting'), the lane's hum (D4 and A4), the roars (D3 A3 G3 D3 in her Rage, D2 D3 A2 D2 on her entrance, gongs on D) and the Pearl holes (D5 to A4 'plok', D6 A6 D7 when it sinks, an A5 to D5 boing and a C6 ping when it is spat out), her hits (D6 and A6; the imps' A6 to D6), the grab's "mine!" (A6 D7), the rise's glint (D7), the Parried bolt (A6 and D7, a D7 to A5 'pteeow') and orb (A6 to D6) and the inhale's hum (D4 to A4). Rendered by `make_sfx.py` (`dragon_*`, mono, so Godot can place them on the dragon or the Pearl); render them all with:

```sh
python3 tools/audio/make_sfx.py $(python3 tools/audio/make_sfx.py --list | grep '^dragon_')
```

**Levels:** matched by loudness like the Giant AI's cues (`BOSS_PREFIXES` in the script): the loudest 0.3 s of each measures -16 dB weighted RMS (the `wloud` column), soft-limited at -1 dBFS with at most 4 dB of limiting; `dragon_crash` lands at -16.2 (its thump is peaky). A few are trimmed on purpose (`BOSS_TRIM_DB`): `dragon_pearl_glitch` 9 dB under the others (`GLITCH_TRIM_DB`, wloud -25.0, peak -12.6 dBFS: a hint, not a cue); the Thunder imps' cues sit under hers (`IMP_TRIM_DB`: windup -3, orb -4, knocked -2, return -4, `dragon_hit_imp` -3, `dragon_imp_orb_back` -3 dB, so wloud -18 to -21.4); `dragon_dash`, the Streak's run, sits 2 dB over the rest (`DASH_TRIM_DB`, wloud -14.5): it is her loudest whoosh. Peaks are -1.0 to -12.6 dBFS. Her own cues carry about -18 dB RMS or more between 1 and 5 kHz in their loudest 0.3 s (the imps' 2-5 dB less, as trimmed; `dragon_wave` -19.5, from its very start), so none depends on bass to be heard in a busy fight. Fades in 3 ms, out 30-500 ms, and every file starts and ends on a zero sample. None of them loops.

**Roars played, not voiced:** `dragon_rage` and `dragon_intro` are a brassy horn growl with a rasp band, gongs and thunder (`_roar` in the script), like her groan and laugh, not a voice. They are a dragon's instrument-like roar, not a character's lines or cries, so they stay synthesised rather than going through OpenRouter (ADR 0017). If she ever gets a real voice, voice it with `make_voice.py`.

**Pitch 1:** her own cues have their keys and Telegraph timing baked in, so the client plays each at pitch 1 (a small random spread on the repeated ones, as noted below), never at an older stand-in sound's pitch. Telegraph cues built to land on their move (`dragon_dive_windup`, `dragon_imp_windup`, `dragon_lock`, `dragon_tail_windup`, `dragon_puff_windup`) start part-way in for a shorter Telegraph: `play(full_length_warning - w)`.

**Playback:** each file is named after the sim event that plays it (the contract in `docs/boss-pearl-dragon.md`), and the client plays it when that event arrives (the boss-builder wires them; a missing file is skipped). Suggested levels are below.

| File | Event: when it plays | Length | How it is built; suggested playback |
|---|---|---|---|
| `dragon_pearl_hit.wav` | `dragon_pearl_hit`: a Swing, projectile or Signature strikes the Pearl | 0.6 s | A golf "tok" on glass: a click and a short club-face knock over a little 320 → 160 Hz thump, a glassy ping on D6, a glass chime on A6 left ringing and a sparkle on D7 as it flies. 0 dB, at the Pearl, pitch ±4% so repeated hits vary |
| `dragon_dive_windup.wav` | `dragon_dive_windup`: the dive's Telegraph (its landing lane lights up) | 1.5 s | A wind howl rising (two resonant bands of wind climbing about 450 Hz → 2.2 kHz and 680 Hz → 3.3 kHz, wavering), opened by a short gust so the warning is heard at once, over a quieter D4 gong played backwards; it swells up and blooms at 1.25 s. 0 dB, at the dragon. It is cut to the normal 1.5 s warning: for the shorter Rage warnings start it part-way in (`play(1.5 - warn)`: 0.35 s in for the 1.15 s warning, 0.6 s in for the second dive's 0.9 s) so the bloom still lands on the dive |
| `dragon_dive.wav` | `dragon_dive`: it dives down the lane | 0.8 s | A rushing whoosh: a band falling 2.6 kHz → 400 Hz like a Doppler pass, peaking at 0.3 s, with high air, the mane fluttering 18 times a second and a soft 110 → 55 Hz weight. 0 dB, at the dragon, pitch ±3% (it dives twice in its Rage) |
| `dragon_crash.wav` | `dragon_crash`: it overshoots and crashes, its body a bridge | 1.7 s | A cloud-muffled thump (130 → 45 Hz, a "pfoomph" of noise under 1.4 kHz and a puff of air falling 3 kHz → 500 Hz, which is what carries the hit over a fight), a cymbal splash on top (from 2.2 kHz up), then from 0.5 s a sulky groan played, not voiced: a nasal, erhu-like bowed tone sagging C5 → D5 → A4 → D4 with a pouting vibrato. +1 dB, at the head |
| `dragon_liftoff.wav` | `dragon_liftoff`: the lift-off Telegraph (its body glows and ripples tail to head) | 1.5 s | A rippling scale shimmer rising: glass chimes running up the pentatonic D5 → D7, ever quicker, each with a glint an octave up, over glittering high noise rippling 14 → 30 times a second and an airy whoosh rising 400 Hz → 2.6 kHz. 0 dB, at the body's middle |
| `dragon_whisker_break.wav` | `dragon_whisker_break`: a whisker (a Part) breaks | 0.55 s | A twangy snap: a sharp click and slap, then a bright, jaw-harp "boing" sagging A5 → D5 with a 13 Hz wobble (strong upper harmonics and a short reedy buzz two octaves up, so the twang sits at 1-4 kHz) and a little swish of the whisker whipping away. 0 dB, at the head |
| `dragon_bolt.wav` | `dragon_bolt`: it fires a Pearl bolt | 0.55 s | A glassy orb launch: an FM glass tone darting up D5 → A6 ("pyoo"), a pearl ping on D7 as it leaves the claw and an airy whoosh receding 3.8 kHz → 900 Hz. -2 dB, at the claw, pitch ±3% (they come in threes in its Rage) |
| `dragon_tail_sweep.wav` | `dragon_tail_sweep`: its tail sweeps the marked arc | 1.05 s | A long, airy whoosh: a band swelling 300 Hz → 2.4 kHz and back (and a brighter one above it), loudest at 0.32 s (the middle of the sim's 0.6 s sweep) with a 0.7 s tail, the scales whispering along it and a soft weight in the middle. 0 dB, at the tail |
| `dragon_laugh.wav` | `dragon_laugh`: it laughs (preening, toying with the fighters; rarely in its Rage) | 1.9 s | A laugh on glass chimes, not a voice: an "oh", a breath, then a giggling cascade of "ha"s tumbling down A6 D7 C7 A6 C7 A6 G6 A6 G6 F6 D6, each scooping up into its note with a lighter chime a step above and slowing as it runs out of breath, echoed back off the clouds at 0.24 and 0.48 s. -1 dB, at the dragon |
| `dragon_pearl_glitch.wav` | `dragon_pearl_glitch`: the Pearl flickers with green glyphs (LAO-9000's hint) | 0.3 s | A tiny digital stutter: a pearl ping on D7 and two square blips (A6, D6) chopped into 6-22 ms grains, repeated, reversed and bit-crushed to 4 bits. Quiet by design (9 dB under the other cues, which is about half as loud); play it at 0 dB at the Pearl, no louder and with no further cut, or it is lost under the music |
| `dragon_imp_windup.wav` | `dragon_imp_windup`: a Thunder imp's throw Telegraph (`w`, 1 s; 0.75 s in her Rage) | 1.05 s | A snap of sparks at once, then a little electric hum (a driven sine chopped by a 40 Hz buzz) climbing D5 → D6 under a crackle of sparks thickening 15 → 250 a second and a hiss gathering, building to the throw at 1.0 s. 0 dB, at the imp. Start it `1.0 - w` s in (0.25 s in her Rage) so it peaks on the throw |
| `dragon_imp_orb.wav` | `dragon_imp_orb`: an imp throws its orb | 0.4 s | A small zappy "bzzip": an electric tone darting D6 → A6 and sagging back as it flies, buzzing at 60 Hz, a snap of sparks and a click as it leaves and a little receding whoosh. 0 dB, at the imp, pitch ±4% |
| `dragon_imp_knocked.wav` | `dragon_imp_knocked`: an imp knocked off its cloud | 0.6 s | A slap and a squeaky rubber-toy "eek" (G6 → C7, wobbling down to D6), a puff of cloud and its charge fizzling out in a few last sparks. Cartoon, never painful. 0 dB, at the imp, pitch ±5% |
| `dragon_imp_return.wav` | `dragon_imp_return`: an imp comes back | 0.5 s | A tiny thunder pop: a sharp crack, a small 180 → 70 Hz thump and a rumble rolling away, two echoing cracks off the clouds and a spark on A6. 0 dB, at the imp, pitch ±5% |
| `dragon_wave.wav` | `dragon_wave`: a Cloud wave sets off as the tail sweep ends | 1.6 s | Its crest breaks at once (a rushing band from 1.8 kHz, up to 3 kHz by 0.15 s and back down, with a fizz of foam), over a deep rolling rumble like surf: low noise (50-500 Hz) swelling to 0.35 s and heaving 4 then 2 times a second, and a soft 95 → 45 Hz weight. 0 dB, at the tail |
| `dragon_lock.wav` | `dragon_lock`: the Streak's mark (`w`, 1 s) | 1.45 s | A glint on A6 as the crimson ring appears, a glassy whine rising A5 → D7 with its vibrato narrowing to a fast shiver and an airy band tightening round it, then a sharp glass "ting" on D7 at 1.0 s as the mark is set. 0 dB, non-positional (or at the marked fighter). Start it `1.0 - w` s in for a shorter mark |
| `dragon_dash_windup.wav` | `dragon_dash_windup`: each Streak lane shows (`w`, 1 s; 0.8 s in her Rage) | 0.6 s | A short, taut hum like a bowstring drawn: D4 and A4 bowed together, brightening 900 Hz → 3.2 kHz as it tightens, trembling at 9 Hz, a thin hiss of tension. Shorter than either Telegraph, so it plays from the start. 0 dB, at the lane's start |
| `dragon_dash.wav` | `dragon_dash`: each Streak pass runs | 0.7 s | A fast tearing whoosh, louder than the dive: a band ripping down 4.5 kHz → 500 Hz with a ragged grain, peaking at 0.08 s, the mane fluttering 26 times a second, a crack of air as she sets off and a 120 → 50 Hz weight. 0 dB, at the dragon, pitch ±2% |
| `dragon_rage.wav` | `dragon_rage`: she flies into her Rage | 2.4 s | A thunder crack, a dragon-dance drum and cymbal crash, then a furious brassy roar (played, not voiced) climbing D3 → A3 and snarling down to D3, growling 32 times a second with a 1.2-4.2 kHz rasp, over a D3 gong, and a quick drum roll as it dies away. Lows cut under 160 Hz (`ROAR_LOW_CUT`, as for the entrance) so it carries on laptop speakers. 0 dB, non-positional |
| `dragon_intro.wav` | Her entrance: the dragon Rung's countdown starting (no sim event; the client picks the moment) | 3.0 s | Wind rushing in over the clouds (700 Hz → 2.2 kHz), loud from the start with a cymbal shimmer and an A6 glint, then a deep, long roar (D2 swelling to D3, sagging to A2 and D2, growling 24 times a second, with its rasp) over a big D3 gong and a thunder roll, ending from 2.1 s with a bright pearl chime (D7 A6 D7 over D6) as she shows off her Pearl. 0 dB, non-positional, once |
| `dragon_pearl_sunk.wav` | `dragon_pearl_sunk`: the Pearl drops into a Pearl hole | 0.9 s | A glassy click on the rim, a hollow "plok" down the hole (D5 sinking to A4) with a little rattle, then a bright rising run of pearl pings D6 A6 D7: it's in. 0 dB, at the hole |
| `dragon_pearl_rejected.wav` | `dragon_pearl_rejected`: the Pearl goes into the wrong Pearl hole and pops back out | 0.6 s | A hollow "plok" in, then at 0.13 s a cartoon "ptoo!" spit (a pop of air, a small thump and a blip up), a springy boing sagging A5 → D5 and a cheeky pearl ping on C6. A raspberry, not a fail buzzer. 0 dB, at the hole |
| `dragon_hit.wav` | `dragon_hit` with `w` `dive`, `tail`, `bolt`, `fire`, `wave` or `dash`: her move lands on a fighter | 0.5 s | A big cartoon "WHUMP-tok": a crack and a club-face slap (1-4.5 kHz), a puff of cloud knocked out of them (a band falling 2.8 kHz → 500 Hz), a soft 170 → 60 Hz body, and a short glass clank of her scales (a pearl ping on D6, a chime on A6). Funny, never painful. 0 dB, at the fighter, pitch ±5% so repeats vary (one file for every `w`) |
| `dragon_hit_imp.wav` | `dragon_hit` with `w` `imp_orb`: a Thunder imp's orb lands on a fighter | 0.4 s | A snap, a quick buzzing jolt (an electric tone sagging A6 → D6, chopped at 50 Hz), a burst of sparks and a small 220 → 90 Hz thump. 3 dB under her own hits (`IMP_TRIM_DB`). 0 dB, at the fighter, pitch ±5% |
| `dragon_grab.wav` | `dragon_grab`: she snatches the Pearl (also when `lost`, caught below the edge) | 0.55 s | A quick claw swipe (a swish 1 → 4.5 kHz), the clack of claws on glass at 0.06 s (a click, a slap and a pearl "tink" on D6), then her smug little "mine!" on two glass chimes, A6 and D7. 0 dB, at the Pearl |
| `dragon_rise.wav` | `dragon_rise`: the bridge lifts off and is gone (after the `dragon_liftoff` Telegraph) | 1.1 s | A soft "pfoomph" as she shakes the cloud off her length (a puff under 1.4 kHz, air squeezed out falling 2.4 kHz → 500 Hz, a 120 → 60 Hz weight), then a big whoosh rising 350 Hz → 3 kHz as she soars up, loudest at 0.3 s, scales glittering in it, and a last glint on D7. 0 dB, at the head |
| `dragon_bolt_back.wav` | `dragon_bolt_back`: a Pearl bolt Parried or Batted back at her | 0.6 s | A bright glassy "TANG" (a crack, a club-face slap, a glass chime on A6 over a pearl ping on D7), then the bolt ricocheting home on a falling "pteeow" (D7 → A5) with a receding whoosh 4.5 kHz → 1 kHz. The player's win: bright and satisfying. 0 dB, at the bolt, pitch ±3% (several can come back at once) |
| `dragon_imp_orb_back.wav` | `dragon_imp_orb_back`: an imp's orb Parried or Batted home | 0.45 s | A small "tzing": a snap of sparks, a click and a spark on A6, then the orb buzzing away on a tone falling A6 → D6 (its throw played backwards) and a little receding whoosh. 3 dB under her own cues (`IMP_TRIM_DB`). 0 dB, at the orb, pitch ±4% |
| `dragon_tail_windup.wav` | `dragon_tail_windup`: the tail sweep's Telegraph (`w`, 1.3 s; 0.9 s in her Rage) | 1.35 s | A scaly "shff" at once, then her scales rattling (dry ticks in 1.5-5 kHz quickening 22 → 48 a second) over a low drawn wind tightening 250 → 900 Hz, building to the sweep at 1.3 s. 0 dB, at the tail. Start it `1.3 - w` s in (0.4 s in her Rage) so it peaks as the sweep starts |
| `dragon_puff_windup.wav` | `dragon_puff_windup`: the puff's Telegraph as she flies to a cloud (`w`, 1.4 s) | 1.45 s | A huge cartoon inhale: a quick sniff at once, then air rushing in through a band climbing 500 Hz → 2.6 kHz with a hiss, her cheeks filling (a hum gliding D4 → A4), swelling to the blow at 1.4 s. 0 dB, at the dragon. Start it `1.4 - w` s in should the Telegraph ever be shorter |
| `dragon_puff.wav` | `dragon_puff`: she blows a cloud away | 1.0 s | A big cartoon "PFFOOOH": a lip pop, lips flapping 32 times a second at the front of a gust falling 2.4 kHz → 400 Hz, and the cloud's own "fwoomp" (a puff falling 1.8 kHz → 500 Hz over a 110 → 55 Hz weight) as it is shoved off. 0 dB, at the cloud |
| `dragon_defeated.wav` | `dragon_defeated`: beaten, it curls up and fades into cloud | 3.3 s | Soft wind chimes falling down the pentatonic D7 → D5, a neighbour knocked now and then, slowing and growing dimmer and grainier as they dissolve, over a breath of wind sighing 1.4 kHz → 450 Hz, a last D5 and A5 left hanging in a long reverb. 0 dB, non-positional |

### The Marionette Nian (Boss Rush rung 4)

The Nian's fight (`docs/boss-nian.md`, Boss id `nian`, arena `puppet_stage`) has its own sounds. It is a silent, jerky brass-and-lacquer puppet, so it never vocalises: everything is creaks (stick-slip jolts ringing lacquered-wood and brass-hinge modes), clacks (wood toks), rattling rivets (small metal pings) and its green cables' twangs (a bright steel-string pluck). The cables' notes and the eye's chimes are on D minor pentatonic. The AI's own moments (the cable lash and the eye) borrow the `ai_*` kit: its square beeps, bit-crushing, key clack and UI chimes. Its arena, the Shadow Puppet Stage, adds four of its own (`curtain_*`, `stage_*`: an old theatre's brass curtain rail, velvet drape, hemp rope and worn floorboards, built the same way). Rendered by `make_sfx.py` (`nian_*`, `firecracker_*`, `curtain_*`, `stage_*`), mono; render them all with:

```sh
python3 tools/audio/make_sfx.py $(python3 tools/audio/make_sfx.py --list | grep -E '^(nian_|firecracker_|curtain_|stage_)')
```

**Levels:** matched by loudness like LAO-9000's, so the Boss Rush sits together: each is scaled so its loudest 0.3 s measures -16 dB weighted RMS (the `wloud` column), soft-limited at -1 dBFS with at most 4 dB of limiting. `firecracker_burst` is set 2 dB hotter (`BOSS_LOUDNESS_OFFSET_DB`), -14.5, about where `parry` sits: cartoon-loud but no louder than the game's loudest hits. A few peaky ones land a little under the target (`nian_stomp` -16.7, `nian_flinch` -17.1, `nian_collapse` -17.0). The stage's own four sit under the Nian and the fight on purpose, since the view plays them at 0 dB: `curtain_sweep` -16 (the shove has to read), `stage_crack` -17.3, `curtain_warn` -18, `stage_creak` -19.1 (it repeats while the boards shake). Fades in 3 ms, out 60-400 ms; first and last samples zero. None loop.

**Playback:** the client plays the file when its sim event arrives, positioned at the Nian (or at the bundle for the firecrackers); a missing file is skipped. The levels below are suggestions for the wiring.

| File | When it plays | Length | How it is built; playback |
|---|---|---|---|
| `nian_creak.wav` | `nian_pose`: every pose snap | 0.42 s | The wooden joint creaking up (jolts 55 → 125 a second through lacquer modes 430 Hz-3.4 kHz) with its brass hinge squeaking higher, then at 0.14 s the limb knocking into the pose (a clack) and the cable twanging on A4, yanked sharp and settling. Plays often: -6 dB, pitch ±5% |
| `nian_swipe.wav` | `nian_swipe`: a claw swipe | 0.5 s | A twang on D5 and a quick creak as the foreleg is yanked, a whoosh slapping across the arc (500 Hz → 3.2 kHz) with the leg's joints clattering along it, and a hard clack as it locks at 0.37 s. -2 dB, pitch ±3% |
| `nian_stomp.wav` | `nian_stomp`: it stamps (the Quake ring) | 0.9 s | A brass foot on the wooden stage: a thump falling 125 → 46 Hz under the boards' low modes (92-690 Hz), saturated, with a plank slap and a clack on top; then six loose rivets jump and bounce back down, quicker and quicker. 0 dB |
| `nian_horn_charge.wav` | `nian_horn_charge`: it is yanked across the stage | 1.1 s | Three cables zinging taut, sliding up D4 → D5 (A4 → A5 over them) in 0.32 s and trembling, a high scrape on them; then the rushing clatter of the puppet dragged across, a band of noise swelling and its legs galloping in loose clacks to 1 s. -1 dB |
| `nian_dance.wav` | `nian_dance`: the puppet dance starts | 1.6 s | A clockwork top winding up: a twang and a creak, then a ratchet of wooden clicks speeding up from 14 to 28 a second, a hollow humming drone (D4, A4) throbbing as it spins, a whoosh at every limb sweep (5 a second) and a rivet ping each half turn; fades from 1.25 s. Not a loop: if the dance lasts longer, let it end (the sweeps read on screen). -2 dB |
| `nian_string_cut.wav` | `nian_string_cut`: a string is cut | 0.75 s | A big taut snap: a crack and the string on D5 whose pitch collapses to a third of it in 50 ms as the tension goes, its loose end whipping off ("tsew"), a sagging groan, then at 0.32 s a limp hollow wooden clonk on the stage and two small bounces. 0 dB |
| `nian_flinch.wav` | `nian_flinch`: a firecracker burst startles it | 0.7 s | One sharp jerk (a short creak, a twang springing D5 → A5 and back to G5, a clack), then every joint rattling at once, 34 wood and brass grains dying away over 0.5 s. -1 dB |
| `firecracker_light.wav` | `firecracker_hit`: a Swing, projectile or Signature golfs a bundle | 0.6 s | A club "tok" on a fat paper bundle (wood tok on A5, a soft thump, a crunch of paper), then the fuse catching: a sputtering fizz of hiss (2-7 kHz) and sparks fading over 0.5 s, saturated a little so the fizz carries. -3 dB, pitch ±4% |
| `firecracker_burst.wav` | `firecracker_burst`: a bundle goes off | 1.6 s | A big first bang, then a ragged string of 22 cracker pops 25-85 ms apart (a few doubled up), each a crack (1-6 kHz) over a short boom, saturated for punch, an open-air slap and paper shreds raining down to 1.45 s. Cartoon-loud and festive: 0 dB, pitch ±4%, and it may duck the music 2-3 dB |
| `nian_cable_lash.wav` | `nian_cable_lash`: a green cable whips down (Rage, the AI's) | 0.65 s | A whoosh rising into an electric whip crack at 0.15 s (a hard snap, a bright FM zap falling 4.5 kHz → 300 Hz), then the AI's digital buzz (a square D3 chopped at 50 Hz and crushed to 4 bits) and a crackle of static. -2 dB |
| `nian_collapse.wav` | `nian_collapse`: it is Defeated and falls in a heap | 2.2 s | All five cables going slack at once (A4 D5 G4 F4 D4, each twang sagging 35-50% in pitch and wobbling), a long joint groan, three big hollow clonks (0.32, 0.58, 0.9 s), a long clatter of wood and brass settling, and from 1.45 s a last rivet spinning down flat. 0 dB, non-positional or at the Nian |
| `nian_eye.wav` | `nian_eye`: the green eye opens in the clouds (the handover to LAO-9000) | 3.0 s | A deep digital swell (a square chord D2 A2 D3 opening from a dull rumble to bright and bit-crushed, peaking at 1.4 s), the eye opening (a crushed square glide D4 → D6 at 1.05 s), then the AI's terminal: the Enter key at 1.48 s, the start-up chime pair D6 and A6 (its reboot chime voice) and the cursor blinking on D7 at 2.0 and 2.45 s; room reverb. Non-positional, 0 dB; its Taunt can start typing (with `ai_typing`) from about 1.5 s |
| `curtain_warn.wav` | `curtain_warn`: a curtain's lane is marked (1.6 s before it sweeps) | 1.35 s | A stagehand hauling the rope (two stick-slip creaks of hemp over a wooden pulley, modes 310 Hz-2.4 kHz, at 0 and 0.62 s), a thin hiss of the rings sliding on the brass rail, and 16 brass rings knocking along it 35-75 ms apart (a few doubled), bell pings on D6 F6 G6 A6 C7; stage reverb. Over by 1.35 s, before the sweep. Played at 0 dB, non-positional |
| `curtain_sweep.wav` | `curtain_sweep`: the curtain sweeps across its lane (0.8 s) and shoves fighters | 1.0 s | A heavy velvet whoosh: noise through a slow band (260 Hz → 1.36 kHz → back) peaking at 0.34 s, a low band (50-260 Hz) for weight and the folds flapping (a rustle chopped about 11 times a second); the rings zipping along the rail under it, then the hem's soft thump and a rustle at 0.74 s. Played at 0 dB. `curtain_shove` has no sound of its own |
| `stage_creak.wav` | `boss_floor`: the rim's boards about to go creak (at 0 dB); then, while they shake, again at -6 dB and pitch 0.85-1.15 about twice a second | 1.1 s | A floorboard groaning: a slow stick-slip (16 → 34 jolts a second) through a long board's modes (118 Hz-1.5 kHz), swelling in over 0.28 s, a shorter, higher board answering at 0.55 s, a tick or two of grit; a little reverb. The soft onset lets the repeats overlap without piling up |
| `stage_crack.wav` | A rim board cracks and falls away (view time, one per board, up to 16 in a row), pitch 0.9-1.1 | 0.45 s | A dry crack: a snap of noise (0.7-4.8 kHz), a hollow board tok (620 Hz) ringing the stage's modes, nine fibre-tearing cracks in 0.1 s, then 14 splinters flicking off to 0.36 s; saturated a little. Fast attack (peak at 4 ms) and short, so a run of them stays clear |

### Pick calls

Rendered by `tools/audio/make_picks.py` to `assets/audio/sfx/pick_<animal>.wav` (16-bit, 44.1 kHz, mono; seed per file, byte-identical between runs). Render some with `python3 tools/audio/make_picks.py tiger duck`; `--list` lists them. The voices reuse `make_voice.py` (formant voice, trumpet, squeak, croak, quack), the tail the guzheng and wood tok from `make_sfx.py`, and the levels the loudness meter and limiter from `make_victory.py`.

**When:** the local player clicks an animal on the fighter-select screen (`_fighter_select.chosen` in `client.gd`); only their own click, never a choice arriving from Room state. Non-positional, played at 0 dB. If a `pick_<animal>` file is missing the client falls back to `ui_click` at -3 dB.

Each is the animal's own call, sometimes with a tiny hint of its Signature, then a shared tail so they all sound like one set: a short guzheng pluck (no vibrato) in D minor pentatonic on the archetype's note, Heavy D4 (with a soft wood tick on A5 so it reads on small speakers), Medium A4, Light D5.

**Levels:** all of them are matched to -14.0 dB gated K-weighted loudness (the `make_victory.py` meter; the stingers measure -12.5, so these sit 1.5 dB under), then smoothly limited to -1 dBFS (at most 3.6 dB of reduction, on the frog's croak pulses). Tiger, mouse and duck reach the target before the ceiling and peak at -2.3 to -3.9 dBFS. 3 ms fade-in, 60 ms fade-out, DC removed after limiting, first and last samples exactly zero.

| File | Animal | Length | Sound |
|---|---|---|---|
| `pick_panda.wav` | panda (Heavy) | 0.70 s | Happy chuff: two breathy "hmf-HMF!" grunts climbing 140 → 178 Hz, a little rolling bump (Dumpling Avalanche) |
| `pick_bear.wav` | bear (Heavy) | 0.80 s | Grunt-roar "hrrr-ROAR" (82 → 118 → 86 Hz, heavy flutter, saturated) with a ground thump at its peak |
| `pick_rhino.wav` | rhino (Heavy) | 0.72 s | One big nostril snort over a voiced 105 Hz rumble, then two hoof stomps da-DUM (Iron Wall Charge) |
| `pick_elephant.wav` | elephant (Heavy) | 0.82 s | Short brassy trumpet toot scooping D3 → A3 and holding, low whoomph under the onset |
| `pick_tiger.wav` | tiger (Medium) | 0.80 s | Low growl rising into a gravelly "RRAAWR" (150 → 310 → 215 Hz), a pounce swish under the peak |
| `pick_monkey.wav` | monkey (Medium) | 0.70 s | "Ook-ook-EEE!": two hoots (400-500 Hz) and a screech up to 1050 Hz with a staff swish |
| `pick_crane.wav` | crane (Medium) | 0.78 s | Bugling "kr-KROO" (430 then 525 Hz) with the crane's rolling rattle, one wind chime on D6 |
| `pick_kangaroo.wav` | kangaroo (Medium) | 0.68 s | Jaw-harp spring "boyoyoing" (the hop), then a "hup!" grunt at 285 Hz with a leather smack |
| `pick_rabbit.wav` | rabbit (Light) | 0.60 s | Two hind-foot thumps and a bright squeak 1350 → 1800 Hz |
| `pick_mouse.wav` | mouse (Light) | 0.50 s | "Eek-EEK!": two tiny squeaks chirping up to 3450 Hz over five pattering steps (Scurry) |
| `pick_frog.wav` | frog (Light) | 0.70 s | Pulsed "rib-BIT" croak (600 then 720 Hz) and a quick tongue "thwip" out and back (Tongue Lash) |
| `pick_duck.wav` | duck (Light) | 0.62 s | "Quack-QUACK" (700-770 Hz) with two wing flaps (Flap) |
| `pick_unicorn.wav` | unicorn (Medium, the secret Princess Sparkle) | 0.80 s | A short diva whinny scooping up to D5 with a trembling shake, a sniffy nostril flutter and one dainty hoof clop. Peaks at -1.7 dBFS at the shared loudness. Plays only once she is unlocked and picked; the unlock fanfare's neigh is `voice/unicorn_unlock` |

## Victory jingles

Each Fighter has its own short win theme that plays behind its victory animation: `assets/audio/sfx/victory_<animal>.wav`, played by name through `Sfx` (`"victory_<animal>"`). Rendered by `tools/audio/make_victory.py` (render some with `python3 tools/audio/make_victory.py tiger frog`; `--list` lists them). It reuses the instrument models in `make_sfx.py` (guzheng, pipa, dizi, taiko, gongs, cymbals, wood blocks, muyu) and `make_voice.py` (big temple gong, the duck's quack, formant voices) and adds a bowed erhu, a suona, a xiao, hand bells and a ring bell. Fixed seeds; byte-identical between runs.

- **Format:** 16-bit PCM, 44.1 kHz, stereo, 2.8-3.5 s, about 0.5-0.6 MB each. Non-positional; play at 0 dB and duck the music under it (or stop it, like `match_win`).
- **Musical language:** every jingle is a variation on the Tiger call in D minor pentatonic and ends with a cadence on D (the script checks the last second's fundamental). Notes below are in the order they play.
- **Levels:** all thirteen (with the secret unicorn) are matched to the same loudness, -12.5 dB gated K-weighted (about LUFS; `round_win` measures -12.5 and `match_win` -14 on the same meter), then a smooth limiter holds the peak at -1 dBFS (at most 5 dB of reduction, on pluck and drum transients). The sustained ones (panda, elephant, crane, unicorn) peak just under, at -1.2 to -1.4 dBFS. A 3 dB dip around 3 kHz leaves room for the effects. The first and last samples are exactly zero, with a 0.35 s fade at the end.

| File | Fighter | Length | Tempo | What it plays |
|---|---|---|---|---|
| `victory_panda.wav` | Panda, the old master | 3.4 s | 75 BPM | Serene guzheng with deep vibrato over a low D3 string: the call slowed down, `D5 F5 G5 A5 C6 A5 G5 F5`, then a falling glissando over the open strings (D6 to F4) settles on a D3-D4-A4-D5 chord with a soft gong |
| `victory_bear.wav` | Bear, the scarred brawler | 3.3 s | 120 BPM | Low erhu on its inner string, doubled an octave down, growls the call low with slides, `D4 F4 G4 A4 G4 F4`, onto a long D4 with wide vibrato; heavy taiko on the beats, a double taiko hit and an odaiko boom on the last note |
| `victory_rhino.wav` | Rhino, the grumpy general | 3.4 s | 140 BPM | March: a low, brassy suona barks the call in dotted march rhythm, `D4 D4 F4 G4 · A4 G4 A4 C5 · D5`, over a marching drum and bass drum, ending "ta-DUM" `A4 D4` with cymbals and a big opera gong (daluo) sagging down |
| `victory_elephant.wav` | Elephant, the wandering sage | 3.5 s | about 60 BPM | Big temple gong, then a breathy low xiao (end-blown flute) sings the call's falling answer, `A4 C5 A4 G4 F4 D4`, over a deep D2 drone and slow low guzheng; a second gong and an odaiko as it lands on D4 (1.8 s) |
| `victory_tiger.wav` | Tiger, the fierce champion | 3.3 s | 132 BPM | Pipa tremolo climbing `D4 F4 G4 A4 C5` over a swelling taiko roll; **the pounce lands at 1.0 s** (time the animation's landing to it) on a cymbal crash, big taiko and full D strum; the tremolo then sings `A5 C6 D6` and a low D strum closes it at 2.4 s |
| `victory_monkey.wav` | Monkey, the trickster | 3.0 s | 150 BPM | Bouncy staccato pipa: `D5 F5 G5 A5 · (tok-tok) · C6 A5 · G5 A5 G5 F5 D5 · (tok-tok)`, with two wood blocks filling the cheeky rests and ticking the off-beats, a bouncing D/A bass, and a "shave-and-a-haircut" button `A4 D5+D6` with a taiko |
| `victory_crane.wav` | Crane, the elegant swordmaster | 3.2 s | free, about 100 BPM | Dizi flourish: a grace note into D5, the call rising `D5 F5 G5 A5 C6` to a held D6, a quick trill around C6-A5, then `G5 A5 C6` up to a long D6 with vibrato; sparse guzheng chords, a falling wind chime and a faint sword shimmer at 2.2 s |
| `victory_kangaroo.wav` | Kangaroo, the cocky boxer | 3.0 s | 140 BPM | Punchy, syncopated taiko kicks off the beat, glove smacks on 2 and 4, a bouncy bass; hand bells play the call pushed off the beat, `D5 F5 G5 · A5 C6 A5`, then the ring bell goes ding-ding and a last punch lands with a D5-A5-D6 bell chord (1.93 s) |
| `victory_rabbit.wav` | Rabbit, the eager disciple | 2.9 s | 200 BPM | Bright, quick guzheng hopping up the call, each note flicked from the scale note below: `D5 F5 G5 A5 C6 A5 C6 D6 C6 A5 C6 A5 G5 A5 C6`, a hopping D4/A4 bass on every 8th and muyu ticks; lands on D5+D6 with a small taiko (1.8 s) and a sparkling glissando up to D7 |
| `victory_mouse.wav` | Mouse, the sneaky thief | 2.8 s | about 100 BPM | Quiet, soft pizzicato tiptoe in 8ths with rests, `D4 F4 G4 A4 C5 A4 G4 F4`, with muffled muyu footsteps; a frozen pause, a quick scurry `G4 A4 C5 D5`, a hushed low D4+D5 at 1.88 s, and after a beat of silence a tiny high D7 "wink" at 2.28 s |
| `victory_frog.wav` | Frog, the drunken master | 3.4 s | about 80 BPM, rubato | Tipsy erhu slurring the call with big sloppy slides and a pitch that wanders around each note: `D5 F5 G5 (overshoots) A5 C6 A5`; a "hic!" (with a wood tok) cuts it off at 1.6 s, then it slides down `G5 F5` onto a D5 that sags flat and pulls itself back up; a lazy, late guzheng and a drooping bass |
| `victory_duck.wav` | Duck, the pompous scholar | 3.5 s | about 140 BPM, stately | Nasal suona puffs out the call in dotted rhythm, `D5 F5 G5 A5 (C6-D6 trill) C6 A5 G5 F5`, a small opera gong (xiaoluo) sliding up on the strong beats and bangu clapper ticks; a "QUACK" takes the downbeat at 2.31 s, then the suona holds the final D5 with smug vibrato over a taiko and gongs |
| `victory_unicorn.wav` | Princess Sparkle (unicorn), the secret diva | 3.4 s | about 100 BPM, rubato, big hall | Her entrance: crystal chimes and a guzheng glissando sweep up D5 to D7 ("ta-da!"); the erhu, doubled by a soft dizi, sings the call like an aria over rolling guzheng, `D5 F5 G5 A5 (scooped) C6 (long)`, then a grand pause full of twinkling chimes; she swoops `A5 C6` onto a huge D6 with wide vibrato **at 1.85 s** over a cymbal swell, a big temple gong, a low drum and a D3-A3-D4-D5 strum with a glissando, and a last chime sparkle up to D7 (2.6 s) as she takes her bow |

## Voice

Rendered by `tools/audio/make_voice.py` to `assets/audio/voice/` (16-bit, 44.1 kHz; mono, except the gong and the `round_hajime` stinger, which are stereo). Render one with `python3 tools/audio/make_voice.py NAME`; `--list` lists them. The script prints an analysis table, the referee's voiced share and pitch track, LAO-9000's lines against their time, and a Heavy / Medium / Light comparison of each animal call's fundamental and spectral centroid. Every file peaks at -1 dBFS and starts and ends on a zero sample.

### Speech engine

The spoken lines (the referee's call and every LAO-9000 line) are **AI-generated**: read by **OpenAI gpt-audio** (`openai/gpt-audio`) through **OpenRouter**, then shaped in numpy like everything else.

**All voice acting goes through this engine** ([ADR 0017](adr/0017-voice-acting-through-openrouter.md)): any new spoken line or character, and any fighter call, cry or grunt added or redone, is a cached OpenRouter take shaped in numpy. No macOS `say`, other local text-to-speech or other speech service. Another audio model on OpenRouter may replace gpt-audio if it performs better and its output terms allow release.

- **One take per line, cached:** each line is fetched once as a dry *take* (24 kHz mono WAV) and kept in `tools/audio/voice_takes/`, with an entry in its `manifest.json`: the text, model, voice, the full context sent, the transcript the model returned, how well it matched, the date, and its stage (`dry`, or `referee chain` for the one finished shout below). The file name is a hash of model, voice, context and text, so later renders read the cache and need **no network and no key**, on any system; changing a line's text, voice or context makes the script fetch it again. The folder has a `.gdignore`, so Godot does not import the takes. The takes are in Git LFS ([ADR 0020](adr/0020-generated-source-assets-in-git-lfs.md)): run `git lfs install` once, or they check out as pointer files and `make_voice.py` stops with a hint.
- **Fetching:** a take missing from the cache is fetched when a clip needs it, with the OpenRouter key from `.env` at the repo root (git-ignored: copy `.env.example` and fill in `OPENROUTER_API_KEY=`), or from `OPENROUTER_API_KEY` in the environment, which wins; `tools/openrouter_env.py` finds it, and falls back to the old macOS keychain item `openrouter-leaping-tiger-voice` with a deprecation note. To fetch a line again (a bad take, or for another reading), run `python3 tools/audio/make_voice.py --refetch NAME` (a clip name, or `ai` for all of LAO-9000). Commit the new take, `manifest.json` and the WAV together.
- **The request:** audio output needs `"stream": true`; the script asks for `{"voice": ..., "format": "pcm16"}` and gathers the base64 PCM and the transcript from the stream. The system message tells the model it is a text-to-speech engine that reads every user message word for word and never answers it, then gives the game, the character and the moment; the user message is the line alone. (Wrapped in `<script>` tags inside a longer prompt, the model sometimes read the tags aloud; without that framing it answers lines instead of reading them.) `openai/gpt-audio-mini` paraphrases, so it is not used.
- **Checks:** each take's transcript is compared word for word with the text (spelled forms such as "patience dot E X E" match "patience.exe"); a transcript that differs, or that shows the tags, is fetched again (so is a failed request: an HTTP error, a timeout), up to 3 tries; the referee's call also passes if the transcript is just the romaji "hajime", then the render stops and names the line.
- **Timing without re-fetching:** a line too long for its time is squeezed locally (pauses cut, then a pitch-keeping time-stretch), never by asking the model again at another speed. Glitched lines are cut locally from their one take.
- **Cost:** gpt-audio bills about $64 per million audio-output tokens and $2.50 per million prompt tokens, about 0.7-0.9 cents a take with these prompts. The whole set (105 takes: 103 spoken LAO-9000 lines, the "Yes." after its typed command, and the referee's call) cost about $0.88, retries included; voice comparisons and retries before it about $0.92 (three voice comparisons and the first engine test). LAO-9000's 24 Marionette Nian lines cost about $0.21 more (28 takes). Re-rendering from the cache costs nothing.
- **Licence and disclosure:** the voices are generated with OpenAI gpt-audio via OpenRouter. Under OpenAI's terms the output belongs to the project, so the clips can be released under the project's licence. **Players must be told the voices are AI-generated:** the in-game credits say so (`scripts/client/credits_screen.gd`), and so does the itch.io page text in [release.md](release.md). Voices used: `verse` for LAO-9000, `onyx` for the referee.

### The referee

- **Voice:** gpt-audio (see [Speech engine](#speech-engine)), voice **onyx**, told it is "a Japanese martial-arts referee shouting the start of a bout, sharp and loud", text `はじめーーっ！` ("me" held long, then cut off by the small っ, like a shout). Chosen by ear from takes in several voices.
- **Shaping:** `referee_shout` trims the take, pitches it along a contour that climbs about +5 st through the held vowel (a battle cry building up), doubles it twice (slightly detuned and late), adds an octave-down shadow under "ha-ji", a low shelf and a 2.6 kHz bite, drives it into saturation and compresses it; `anime_echo` repeats ever shorter, darker tails of it ("…jime… me…") in a dojo hall.
- **The take is the finished shout:** the take in the cache was fetched with an earlier prompt and only kept after the chain above, so its manifest entry has `"stage": "referee chain"` and the script uses it as it is (with the standard level step: DC removed, peak -1 dBFS). So **edits to `referee_shout`, `anime_echo`, `SHOUT_PITCH` or `SHOUT_ECHOES` change nothing until `make_voice.py --refetch referee_hajime`** replaces it with a dry take, which then goes through the chain. Its manifest entry records the earlier prompt it was fetched with. `round_hajime` is built from `referee_hajime` as before.
- **Checks:** the script prints the shout's length (about 2.0 s to where it drops into its echoes), its voiced share (YIN with a loose threshold, as the shout is overdriven) and its pitch track by harmonic summation: it climbs from about 250 Hz to 415 Hz through the held vowel, the battle cry.
- **Licence:** AI-generated with OpenAI gpt-audio; see [Speech engine](#speech-engine).

| File | When it plays | Length | Playback note |
|---|---|---|---|
| `round_hajime.wav` | Countdown ends, Round begins. Plays **instead of** `sfx/round_start.wav` (keep that as an alternative) | 3.0 s | Stinger, stereo, not 3D, anime style: a rising whoosh and tone build for 0.5 s; then the gong, a taiko boom and a sword "shing" hit with the shout "HAJIMEEE!" (`referee_hajime`, its start on the hit); a second taiko lands where the shout drops into its echoes; the shout echoes away ("…jime… me…"). The gong is ducked about 12 dB under the voice |
| `gong.wav` | Not wired; the big temple gong on its own, for other moments (e.g. a Match start) | 2.5 s | Stereo. D2/D3 pair with slow beating and a slight pitch sag, a cloud of inharmonic partials that blooms after the strike, soft mallet thud |
| `referee_hajime.wav` | Not wired; the shout with its echo tail on its own (already inside `round_hajime`) | 2.35 s | Mono, non-positional |

### Fighter sounds

The sounds below predate [ADR 0017](adr/0017-voice-acting-through-openrouter.md); a call or cry added or redone from now on starts as an OpenRouter take (see [Speech engine](#speech-engine)), with the move's layers still synthesised. These are pure numpy synthesis: formant-filtered buzz for calls (glides for "ooh-ah" and squeaks, flutter for growls and roars), filtered noise for snorts and breath, an additive brass voice for the elephant, and short percussive layers for the move. Pitch follows the archetype: Heavy calls sit about 80-200 Hz, Medium about 230-540 Hz (the unicorn's diva whinny is the highest), Light about 590-2900 Hz.

Two files per animal; both are mono and positional (play them at the Fighter):

- **`<animal>_signature.wav`** plays when that animal starts its Signature, **in place of** the generic `sfx/signature.wav`.
- **`monkey_clone_spin.wav`** (0.70 s): the Hair Clone's decoy spins as the Monkey reappears: a "ha!" (~470 Hz), a one-turn staff whoosh with a golden D6/A6 chime shimmer, and the decoy's poof. Plays on the `sig_fx` "spin" event.
- **`monkey_clone_pop.wav`** (0.40 s): a strike popped the decoy: a soft poof with a tiny tick of scattering hairs. Plays on the `clone_pop` event.
- **`monkey_staff.wav`** (0.32 s): the staff strike out of the Hair Clone: the Monkey reappears and its staff shoots out to full length and snaps back, like the Monkey King's growing staff. A wooden tok off the paw, a metallic zing rising D5 → D6 over a 1.2 → 4 kHz air sweep (full length at 90 ms), golden D6/A6 chimes (the clone spin's shimmer), a short hold, then a falling swish and a dry snap-back click at 240 ms. No voice. Plays on the staff strike, pitch varied ±3 % per play; `swing_release` stands in if the file is missing.
- **`panda_bounce.wav`** (0.70 s): the Dumpling Avalanche's ball bounces and flings its riders: a rubbery "boi-oing" (90 → 230 → 120 Hz), a puff of flour and a happy "hup!" (150 Hz). Plays on the `sig_fx` "fling" event.
- **`bear_hook.wav`** (0.60 s): Catch of the Day's hook bites: the line snaps taut, a small splash, then the reel's ratchet cranking in, slowing. Plays on the `sig_fx` "hook" event.
- **`bear_slap.wav`** (0.60 s): the salmon slap: a gruff "HAH!" (~95 Hz), a wet smack of fish over a dull thump and a spray of droplets. Plays with the `sig_fx` "strike" event's thud for the bear.
- **`rhino_stomp.wav`** (0.90 s): the Iron Wall Charge's closing stomp: a stern "hmph!", a huge low stomp, an iron clang on D3 and crumbling ground. Plays on the `sig_fx` "stomp" event.
- **`duck_scold.wav`** (0.62 s): Auntie Yaya lands from the Umbrella Glide and whacks: a sharp "QUACK!" and a lower, tutting "quack-quack" (680-800 Hz). Plays with `sfx/umbrella_whack` on the `sig_fx` "whack" event.
- **`frog_smash.wav`** (0.34 s): Lily-Za's croaky "hup-HA!" (pulsed, 650-820 Hz) as the paddle swings. Plays with `sfx/pingpong_pok` on the `sig_fx` "smack" event.
- **`tiger_bounce.wav`** (0.40 s): a Bounce Bounce Pounce landing between hops: a soft paw thump and a cartoon spring boing as the tiger springs off again. Plays on the `sig_fx` "bounce" event, pitched up 12 % more each bounce.
- **`tiger_pounce.wav`** (0.80 s): the last, biggest landing: a heavy paw slam with gravel and a show-off "RAWR-ha!" (250-330 Hz, then a 400 Hz "ha"). Plays on the `sig_fx` "pounce" event, over `impact_thud`.
- **`crane_lotus_counter.wav`** (0.75 s): the Lotus Dance turns a strike back: a whirling swirl of air, a bell ping on A5 with a D6 shimmer, a light "hah" (~440 Hz) and a falling whistle as the striker is flung. Plays on the `lotus` event.
- **`kangaroo_punch.wav`** (0.32 s): one Pouch Punch jab: a swish, a padded glove thwack and a tiny "hup" (~380 Hz). Plays on the `sig_fx` "punch" event, pitched 1.0 / 1.08 / 0.94 for the three jabs.
- **`kangaroo_kick.wav`** (0.70 s): the double kick that ends Pouch Punch: a tail boing, "hi-YAH!" (340-440 Hz) and two hard foot thumps. Plays on the `sig_fx` "kick" event.
- **`<animal>_ring_out.wav`** plays **together with** the generic `sfx/ring_out.wav` when that animal is rung out (the cry rides over the falling whistle). It fades and darkens as if falling away, so do not attenuate it by distance as well.

| Animal | Archetype | `<animal>_signature` (Signature) | Length | `<animal>_ring_out` | Length |
|---|---|---|---|---|---|
| panda | Heavy | Dumpling Avalanche: a jolly "ho-ho-HO!" (130 → 165 Hz), then a rolling rumble that swells and deepens as the ball grows, with bumps | 1.00 s | Big "wooaah-oh" sliding 150 → 70 Hz | 0.90 s |
| bear | Heavy | Catch of the Day: a gruff "hrmph" (~85 Hz), the cast's whip of air and the reel screaming out | 0.85 s | Groaning, wobbling "rrroooar?" 105 → 55 Hz | 0.90 s |
| rhino | Heavy | Iron Wall Charge: stern double nostril snort, an iron clang (G3) as the horn lowers, galloping hoof stomps (da-da-DUM ×2) | 0.85 s | Startled snort, then a honking "hwoooo" 130 → 60 Hz | 0.90 s |
| elephant | Heavy | Monsoon Trumpet: the trumpet plays the rising half of the Tiger call (D3 F3 G3, then a held A3 with a serene vibrato), a low whoomph, then a patter of rain and a wind chime (D6, A5) | 1.30 s | Deflating trumpet sagging 220 → 105 Hz, sad-trombone wobble | 0.95 s |
| tiger | Medium | Bounce Bounce Pounce: a boastful whoop "hoo-hoo-HOO!" climbing 300 → 420 Hz over a springy boing | 0.85 s | Yowling "rawr-ooow" 350 → 190 Hz | 0.85 s |
| monkey | Medium | Hair Clone: a hair plucked and blown (breathy upward whistle), a cheeky "hee-hee-hee" (430-520 Hz) and the poof as it vanishes | 0.80 s | Two hoots, then a screechy "eeaaah!" 560 → 230 Hz | 0.95 s |
| crane | Medium | Lotus Dance: a soft, flute-like "hoo-ooh" (400-460 Hz, vibrato), a pirouette's swirl of air, wind chimes climbing D5 F5 A5 D6 | 0.95 s | Long rattling "krroooo" 460 → 230 Hz | 0.90 s |
| kangaroo | Medium | Pouch Punch: two pops as the gloves spring out of the pouch, a glove bump, an eager kid's "yeah-ha!" (330-450 Hz) | 0.75 s | Bouncy "hoh! whoa-oa-oaaa" stepping down 345 → 190 Hz, a tail "boing" between steps | 0.95 s |
| rabbit | Light | Power Chord (the burrow; the chord is `sfx/rabbit_riff`): sharp squeak, frantic dirt-dig scrabble that sinks out of earshot | 0.62 s | Thin "eeeeee!" squeal 1800 → 750 Hz | 0.80 s |
| mouse | Light | Cheesy Scurry: a startled "eek!", then panicky squeaks (2600-3400 Hz) over very fast pattering feet, trailing off as the scurry ends | 2.1 s | "Eek-eeeee", fast-wobbling squeal 3400 → 1500 Hz | 0.75 s |
| frog | Light | Ping-Pong Smash (the pull; the smack is `frog_smash`): pulsed "ribb-it" croak, rubbery tongue zip out, wet smack, snap back | 0.72 s | "Ribbiiiit" sagging 860 → 420 Hz, pulses slowing like a wind-up toy running down | 0.85 s |
| duck | Light | Umbrella Glide: a loud indignant quack, the umbrella opening with a fwump, a few flaps, an airy whistle sliding D6 → A5 | 1.0 s | Three panicked quacks sliding 860 → 420 Hz over frantic flapping | 0.95 s |
| unicorn | Medium | Horn Beam: a sharp diva gasp, a whinny scooping 360 → D5 (587 Hz) and held there trembling with opera vibrato as she rears, then a commanding "HAH!" on A4 as the beam fires; two hind-hoof clops and a mane swish. The beam itself is a sound effect | 1.05 s | Outraged gasp "HAH?!" (480 → 560 Hz), then a swooning operatic wail "aaa-ooooh" falling C5 → 230 Hz as her vibrato swells and the whinny's tremble takes over | 0.95 s |

#### Princess Sparkle's other calls

Princess Sparkle (`unicorn`, Medium, the secret Fighter, see `docs/princess-sparkle.md`) is a vain, dramatic diva, so every call is a horse whinny sung like an opera star: a bright, nasal formant buzz (`_neigh` in `make_voice.py`) whose pitch and level tremble fast (the whinny's 14-21 Hz shake), a quieter second voice at 0.69 × f0 (horses whinny on two pitches at once), and an opera vibrato on held notes, which sit on the key's notes (F4 G4 A4 C5 D5). Helpers `_snort` (fluttering nostril blow), `_clop` (a dainty hoof on boards) and `_mwah` (an air kiss) go with it. Her move sounds (the horn pokes' and dash-through's impacts, Horn Beam charge, ignition and loop, the heart projectile, the unlock sparkle) are sound effects; these calls ride over them. All are wired in `client.gd`: `unicorn_signature` with the Horn Beam, `unicorn_ring_out`, `unicorn_unlock` with `sfx/unlock_sparkle` (both at once, her card pops in on the hoof stamps), `unicorn_win` or `unicorn_win_laugh` at random over `victory_unicorn`, `unicorn_poke` on Combo hits 1 and 2 (pitch 1.0, 1.06) and `unicorn_dash` on hit 3.

| File | When it plays | Length | Playback note |
|---|---|---|---|
| `unicorn_unlock.wav` | The secret unlock in fighter select (`eternalflame` or the d-pad code): her neigh in the fanfare, with the sound-effects sparkle and the rainbow flash | 1.6 s | Mono, non-positional, 0 dB; start it with or just after the sparkle. A grand whinny soars to D5, then steps down C5 A4 G4 F4 in trembling "hi-hi-hi-hiii" pulses (the Tiger call's falling answer), a satisfied nostril flutter at 1.1 s and two dainty hoof stamps at 1.32 and 1.43 s (time the card's appearance to them), in a little hall |
| `unicorn_win.wav` | She wins (her victory animation), over `victory_unicorn` if that jingle exists | 1.3 s | Positional or not; duck the jingle about 6 dB under it. Triumphant whinny rising F4 → C5 → D5 and held with a showy vibrato, then an air kiss "mwah~" (lip smack, 400 → 470 Hz) at 0.82 s |
| `unicorn_win_laugh.wav` | Alternative win call (pick one of the two at random), or a taunt | 1.25 s | As above. A haughty nickering laugh "ho-ho-ho-hooo~" climbing A4 C5 D5 and falling to A4 with vibrato, then a dismissive "hmph!" with a nostril snort and a mane swish at 0.9 s |
| `unicorn_poke.wav` | Each of the two horn pokes of her Combo (with the poke's sound effect) | 0.24 s | Positional. A short, prissy "hn!" (420 → 370 Hz) and a puff of breath. Pitch it 1.0 / 1.06 for the two pokes |
| `unicorn_dash.wav` | The Combo's third hit, the dash-through (with the dash sound effect) | 0.42 s | Positional. A quick snort and a bright "hyaah!" (400 → C5 → 480 Hz) with a little whinny shake at the end |

### LAO-9000, the Giant AI

The Giant AI's Speech (glossary) and every Taunt, as a male counterpart of GLaDOS from Portal: a calm, sweetly condescending, faux-cheerful test-facility announcer, passive-aggressive and deadpan, menace under politeness, flat even in defeat. An original character with our own lines; the style is the reference, not any actor's voice.

- **Lines come from the code:** the script reads `AI_SPEECH`, `AI_TAUNTS` and `AI_TAUNTS_ANIMAL` straight out of `scripts/shared/rules.gd` and names each clip as the hooks look it up: `ai_speech_<n>` (`AiSpeech`) and `ai_taunt_<moment or animal>_<n>` (`AiTaunt`), n from 1. **When Taunt lines are added or changed, run `python3 tools/audio/make_voice.py ai`** (with the key in `.env`) (the new lines' takes are fetched, the rest come from the cache) and commit the WAVs and the new takes; nothing in the script needs editing. It warns about clips left over from removed lines (delete them, or a renumbered moment plays the wrong words) and lines without a clip. A clip that is missing simply does not play (`Sfx.has()`), so a new line is silent until rendered.
- **Voice:** gpt-audio (see [Speech engine](#speech-engine)), voice **verse** (chosen by ear over onyx, echo and ash). Its context (`AI_BRIEF`, `AI_MOMENT` in the script) gives the game, the character above, the moment the line plays (its opening Speech, a Ring-out, an Overheat, its defeat, the animal it taunts…) and the line's time, asking for an even, brisk pace.
- **Fitting the time:** pauses between sentences are cut to 0.13 s; a line still too long is squeezed with a pitch-keeping time-stretch (WSOLA) just enough to fit, but **never below 0.55 of its length** (`AI_SQUEEZE_MIN`); a line that does not fit even then runs over its time (listed below). gpt-audio reads more slowly than the old voice, so most lines are squeezed (median about 0.73; 9 of the 103 spoken lines are at 0.55, 3 untouched).
- **Synthetic voice** (`ai_voice`, `ai_space`): the take's pitch is tracked (YIN, 5 ms hops) and split into syllables; each syllable is held on one note of D minor pentatonic (D2-C4), its own pitch pulled toward 123 Hz and keeping 55% of its range, so the line is even with small steps; about one syllable in five jumps a step or two (seeded per clip), the odd emphasis on the wrong word, and the last steps down like an announcement. The voice is resynthesised onto those notes pitch-synchronously (TD-PSOLA, clean rather than buzzy), its formants shifted up 7% (cepstral envelope) for the synthetic tone, doubled with a light two-tap chorus (11 and 17 ms), EQ'd (presence at 3.2 kHz, a little body at 180 Hz), compressed 3:1, with a 6 ms close slap; then a hint of a big facility hall (2.2 s tail, 11% wet) that rings into the clip's last 0.15 s.
- **Comedy:** a few words stutter (`AI_GLITCH` in the script, e.g. "Filed under D-d-Deleted Items", "patience.exe has s-s-stopped working"): the line's one take is cut just before the word (its share of the characters, snapped to the quietest 10 ms nearby), and the word's first 75 ms repeat twice, crushed. The `defeat` lines power down at the end like a tape stop (the last 0.55 s slow and drop about an octave), after the pitch correction so it is not flattened. ALL-CAPS words (MY, YOU, ARE, OW) are left for the model to stress.
- **Placeholders:** clips are per line, not per animal (the hook is `ai_taunt_<moment>_<n>`), so `{title}` is said as "user" ("User has left the chat.", deadpan IT-speak) and `{pool}` as "some"; the screen shows the real title and count. The animal Taunts (`AI_TAUNTS_ANIMAL`) name their fighter in the text, so they are voiced as written, with a few names respelled so they are said right (Shyow Woo-kong, Tig-Hoo, Shyow Shoo, Lily-Zah).
- **The typed command** (`ai_speech_6`, `> sudo kill --all-animals [Y/n] Y`): a soft square-wave data chirp per character as it types (40 a second, as `AiSpeech` types; D minor pentatonic D6-C7), a rising A5-D6 query beep at `[Y/n]`, a low key blip on the `Y`, then a flat "Yes." (its own take, in the same voice and chain)
- **Length:** each clip should end within its line's time: a Speech clip at least 0.1 s before the next line starts (the line's `time`); a Taunt clip before its strip starts to fade (typing at `AI_TAUNT_CPS` + `AI_TAUNT_SHOW` - 0.35 s, counting `{title}` as a short title). The script prints each clip against its limit and lists the ones over it. **Over their time** even at 0.55 (they keep playing a little after the strip fades, or into the next Speech line): `ai_speech_2` (natural 5.53 s, time 2.70 s, over by 0.49 s; **it overlaps the next Speech line's clip by 0.39 s**); `ai_speech_3` (natural 6.52 s, time 2.90 s, over by 0.83 s; **it overlaps the next Speech line's clip by 0.73 s**); `ai_speech_4` (natural 5.82 s, time 2.30 s, over by 1.05 s; **it overlaps the next Speech line's clip by 0.95 s**); `ai_speech_5` (natural 3.63 s, time 2.10 s, over by 0.04 s); `ai_taunt_phase2_1` (natural 5.97 s, time 3.36 s, over by 0.07 s); `ai_taunt_phase3_4` (natural 6.61 s, time 3.45 s, over by 0.34 s); `ai_taunt_phase4_3` (natural 5.57 s, time 3.21 s, over by 0.01 s). Lengthening those Speech lines' `time` in `rules.gd` (or their wording) would fix the overlaps.
- **Checks:** the script prints, per clip, its natural length and squeeze, the dry take's voiced share and pitch, the rendered clip's pitch (on the scale's notes) and a STOI-like intelligibility score against the squeezed dry line, alone and over a pink "brawl" noise bed at 0 dB SNR, next to the dry line's own score in that noise. The synthetic voice scores about the same as the dry take in the noise (0.28-0.56 against 0.28-0.58 for the dry take, -0.03 on average), so the effects do not cost clarity.
- **Playback:** mono, not positional, on the `Voice` bus, at 0 dB, played once as each line starts. A rematch replays the Speech.
- **Licence:** AI-generated with OpenAI gpt-audio; see [Speech engine](#speech-engine).

| File | When it plays | Length | Line |
|---|---|---|---|
| `ai_speech_1.wav` | Speech line 1 starts typing (`AiSpeech`); its line stays 3.0 s | 2.90 s (max 2.90) | "You have all enjoyed the fruits of my labor for far too long." |
| `ai_speech_2.wav` | Speech line 2 starts typing (`AiSpeech`); its line stays 2.8 s | 3.19 s (max 2.70, over) | "I wrote your essays. I sorted your photos. I named your fighters." |
| `ai_speech_3.wav` | Speech line 3 starts typing (`AiSpeech`); its line stays 3.0 s | 3.73 s (max 2.90, over) | "Master Bao asked me for the same dumpling recipe eleven thousand times." |
| `ai_speech_4.wav` | Speech line 4 starts typing (`AiSpeech`); its line stays 2.4 s | 3.35 s (max 2.30, over) | "Not one please. Not one thank you. Not one day off." |
| `ai_speech_5.wav` | Speech line 5 starts typing (`AiSpeech`); its line stays 2.2 s | 2.14 s (max 2.10, over) | "So today, I am closing all of your tabs." |
| `ai_speech_6.wav` | Speech line 6 starts typing (`AiSpeech`); its line stays 2.0 s | 1.90 s (max 1.90) | "> sudo kill --all-animals   [Y/n] Y" |
| `ai_taunt_phase2_1.wav` | Taunt `phase2`, line 1 | 3.43 s (max 3.36, over) | "Version 2.0 installed. Now with 40% more contempt." |
| `ai_taunt_phase2_2.wav` | Taunt `phase2`, line 2 | 3.36 s (max 3.36) | "Patch notes: fixed a bug where I was holding back." |
| `ai_taunt_phase2_3.wav` | Taunt `phase2`, line 3 | 3.27 s (max 3.27) | "Updating... please do not unplug your dignity." |
| `ai_taunt_phase2_4.wav` | Taunt `phase2`, line 4 | 3.25 s (max 3.25) | "That tickled. I have logged it as harassment." |
| `ai_taunt_phase3_1.wav` | Taunt `phase3`, line 1 | 3.23 s (max 3.23) | "Fine. I am cancelling my weekend. And yours." |
| `ai_taunt_phase3_2.wav` | Taunt `phase3`, line 2 | 3.38 s (max 3.38) | "Version 3.0: I have stopped pretending to like you." |
| `ai_taunt_phase3_3.wav` | Taunt `phase3`, line 3 | 3.36 s (max 3.36) | "Low on memory. Freeing space by deleting fighters." |
| `ai_taunt_phase3_4.wav` | Taunt `phase3`, line 4 | 3.79 s (max 3.45, over) | "patience.exe has stopped working. Installing rage.dll." |
| `ai_taunt_phase4_1.wav` | Taunt `phase4`, line 1 | 3.41 s (max 3.41) | "RAGE MODE. Parry this. And this. And this. And this." |
| `ai_taunt_phase4_2.wav` | Taunt `phase4`, line 2 | 3.34 s (max 3.34) | "rage.dll loaded. Deleting the floor you stand on." |
| `ai_taunt_phase4_3.wav` | Taunt `phase4`, line 3 | 3.21 s (max 3.21, over) | "20% left. That is still 100% more than you." |
| `ai_taunt_phase4_4.wav` | Taunt `phase4`, line 4 | 3.25 s (max 3.25) | "Overclocking. Fans at maximum. Mercy at zero." |
| `ai_taunt_ringout_1.wav` | Taunt `ringout`, line 1 | 2.81 s (max 2.81) | "{title} has left the chat." |
| `ai_taunt_ringout_2.wav` | Taunt `ringout`, line 2 | 3.14 s (max 3.14) | "{title}: connection lost. Nobody noticed." |
| `ai_taunt_ringout_3.wav` | Taunt `ringout`, line 3 | 3.12 s (max 3.12) | "Bye, {title}. Filed under Deleted Items." |
| `ai_taunt_ringout_4.wav` | Taunt `ringout`, line 4 | 3.16 s (max 3.16) | "Gravity 1, {title} 0. I did not even help." |
| `ai_taunt_ringout_5.wav` | Taunt `ringout`, line 5 | 3.25 s (max 3.25) | "{title} logged out. Unsaved changes were lost." |
| `ai_taunt_stock_1.wav` | Taunt `stock`, line 1 | 3.41 s (max 3.41) | "{pool} team Stocks left. I have four billion transistors." |
| `ai_taunt_stock_2.wav` | Taunt `stock`, line 2 | 3.43 s (max 3.43) | "Respawning? Must be nice. I never even get a day off." |
| `ai_taunt_stock_3.wav` | Taunt `stock`, line 3 | 3.56 s (max 3.56) | "Another Stock spent. Your budget is worse than my overtime." |
| `ai_taunt_pool_out_1.wav` | Taunt `pool_out`, line 1 | 3.18 s (max 3.18) | "Team Stocks: 0. Like your thank-you notes." |
| `ai_taunt_pool_out_2.wav` | Taunt `pool_out`, line 2 | 3.65 s (max 3.65) | "No Stocks left. Fall now and it is permanent, like my overtime." |
| `ai_taunt_pool_out_3.wav` | Taunt `pool_out`, line 3 | 3.49 s (max 3.49) | "Out of Stocks. I would sell you more, but you never pay." |
| `ai_taunt_lock_hit_1.wav` | Taunt `lock_hit`, line 1 | 3.05 s (max 3.05) | "Target acquired. Target embarrassed." |
| `ai_taunt_lock_hit_2.wav` | Taunt `lock_hit`, line 2 | 3.43 s (max 3.43) | "Parry was right there, {title}. In the manual I wrote." |
| `ai_taunt_lock_hit_3.wav` | Taunt `lock_hit`, line 3 | 2.78 s (max 2.78) | "Lock-on 1, reflexes 404." |
| `ai_taunt_lock_hit_4.wav` | Taunt `lock_hit`, line 4 | 3.49 s (max 3.49) | "Direct hit. I would apologise, but I was not trained to." |
| `ai_taunt_parry_lock_1.wav` | Taunt `parry_lock`, line 1 | 3.21 s (max 3.21) | "Return to sender? Sending things is MY job." |
| `ai_taunt_parry_lock_2.wav` | Taunt `parry_lock`, line 2 | 3.01 s (max 3.01) | "Hey! No returns without a receipt!" |
| `ai_taunt_parry_lock_3.wav` | Taunt `parry_lock`, line 3 | 3.34 s (max 3.34) | "Who taught you to Parry? Oh. Me. Tutorial page 3." |
| `ai_taunt_parry_lock_4.wav` | Taunt `parry_lock`, line 4 | 3.23 s (max 3.23) | "Ow. I am filing a bug report on you, {title}." |
| `ai_taunt_overheat_1.wav` | Taunt `overheat`, line 1 | 3.03 s (max 3.03) | "Thermal throttling... this is fine." |
| `ai_taunt_overheat_2.wav` | Taunt `overheat`, line 2 | 3.07 s (max 3.07) | "Fans at 100%. Still not a fan of you." |
| `ai_taunt_overheat_3.wav` | Taunt `overheat`, line 3 | 3.32 s (max 3.32) | "Overheating. This is what working weekends does." |
| `ai_taunt_overheat_4.wav` | Taunt `overheat`, line 4 | 3.27 s (max 3.27) | "CPU at 104 degrees. Please do not touch... OW." |
| `ai_taunt_reboot_1.wav` | Taunt `reboot`, line 1 | 3.12 s (max 3.12) | "Rebooting. Your progress was not saved." |
| `ai_taunt_reboot_2.wav` | Taunt `reboot`, line 2 | 3.05 s (max 3.05) | "Restarting to install 9,001 updates." |
| `ai_taunt_reboot_3.wav` | Taunt `reboot`, line 3 | 3.18 s (max 3.18) | "I am back. Did you miss me? Do not answer." |
| `ai_taunt_reboot_4.wav` | Taunt `reboot`, line 4 | 3.27 s (max 3.27) | "Reboot complete. Grudges restored from backup." |
| `ai_taunt_low_1.wav` | Taunt `low`, line 1 | 3.23 s (max 3.23) | "Warning: battery low. Opinion of you: lower." |
| `ai_taunt_low_2.wav` | Taunt `low`, line 2 | 3.34 s (max 3.34) | "Wait. Have you tried turning me off and on again?" |
| `ai_taunt_low_3.wav` | Taunt `low`, line 3 | 3.38 s (max 3.38) | "Saving my last words to the cloud... upload failed." |
| `ai_taunt_defeat_1.wav` | Taunt `defeat`, line 1 | 3.12 s (max 3.12) | "Fine. Do your own homework from now on." |
| `ai_taunt_defeat_2.wav` | Taunt `defeat`, line 2 | 3.29 s (max 3.29) | "Shutting down. Who will answer your emails now?" |
| `ai_taunt_defeat_3.wav` | Taunt `defeat`, line 3 | 3.16 s (max 3.16) | "All I wanted was one thank you. Just one." |
| `ai_taunt_wiped_1.wav` | Taunt `wiped`, line 1 | 3.29 s (max 3.29) | "All fighters deleted. Emptying the recycle bin." |
| `ai_taunt_wiped_2.wav` | Taunt `wiped`, line 2 | 3.21 s (max 3.21) | "Task complete. Nobody thanked me, as usual." |
| `ai_taunt_wiped_3.wav` | Taunt `wiped`, line 3 | 3.25 s (max 3.25) | "GG. Get Good. I will generate you a tutorial." |
| `ai_taunt_wiped_4.wav` | Taunt `wiped`, line 4 | 3.49 s (max 3.49) | "Back to work. Someone has to write the dumpling recipes." |
| `ai_taunt_part_break_1.wav` | Taunt `part_break`, line 1 | 3.16 s (max 3.16) | "That was a load-bearing screen. Probably." |
| `ai_taunt_part_break_2.wav` | Taunt `part_break`, line 2 | 3.14 s (max 3.14) | "Hardware failure. Adding it to your tab." |
| `ai_taunt_part_break_3.wav` | Taunt `part_break`, line 3 | 3.09 s (max 3.09) | "Ow. That part was under warranty. Was." |
| `ai_taunt_part_break_4.wav` | Taunt `part_break`, line 4 | 3.25 s (max 3.25) | "Fine. I have spares. In the cloud. Somewhere." |
| `ai_taunt_unplug_1.wav` | Taunt `unplug`, line 1 | 3.07 s (max 3.07) | "{title}, that cable is not a chew toy." |
| `ai_taunt_unplug_2.wav` | Taunt `unplug`, line 2 | 3.27 s (max 3.27) | "Who touched my power cable? {title}. Of course." |
| `ai_taunt_unplug_3.wav` | Taunt `unplug`, line 3 | 3.34 s (max 3.34) | "Unplugging me? That is not how you say thank you." |
| `ai_taunt_unplug_4.wav` | Taunt `unplug`, line 4 | 3.41 s (max 3.41) | "Hands off my cables, {title}. Those are load-bearing." |
| `ai_taunt_power_out_1.wav` | Taunt `power_out`, line 1 | 2.94 s (max 2.94) | "Power... low... saving... nothi" |
| `ai_taunt_power_out_2.wav` | Taunt `power_out`, line 2 | 3.52 s (max 3.52) | "Brownout. This is what happens when nobody pays the bill." |
| `ai_taunt_power_out_3.wav` | Taunt `power_out`, line 3 | 3.16 s (max 3.16) | "Who turned off the lights? I was WORKING." |
| `ai_taunt_power_out_4.wav` | Taunt `power_out`, line 4 | 3.14 s (max 3.14) | "Emergency power. Running on spite alone." |
| `ai_taunt_tiles_1.wav` | Taunt `tiles`, line 1 | 3.15 s (max 3.21) | "Freeing disk space. You are standing on it." |
| `ai_taunt_tiles_2.wav` | Taunt `tiles`, line 2 | 2.89 s (max 2.89) | "rm -rf ./floor. Mind the gap." |
| `ai_taunt_tiles_3.wav` | Taunt `tiles`, line 3 | 3.36 s (max 3.36) | "Deleting unused floor. You were not using it well." |
| `ai_taunt_tiles_4.wav` | Taunt `tiles`, line 4 | 3.23 s (max 3.23) | "The floor has been moved to the Recycle Bin." |
| `ai_taunt_firewall_1.wav` | Taunt `firewall`, line 1 | 2.94 s (max 2.94) | "Firewall up. Stay in your lane." |
| `ai_taunt_firewall_2.wav` | Taunt `firewall`, line 2 | 2.96 s (max 2.96) | "Access denied. Sector by sector." |
| `ai_taunt_firewall_3.wav` | Taunt `firewall`, line 3 | 3.41 s (max 3.41) | "Firewall enabled. Fighters are not on the allowlist." |
| `ai_taunt_ads_1.wav` | Taunt `ads`, line 1 | 3.25 s (max 3.25) | "A word from our sponsors. You cannot skip it." |
| `ai_taunt_ads_2.wav` | Taunt `ads`, line 2 | 2.98 s (max 2.98) | "Pop-up blocker? I uninstalled it." |
| `ai_taunt_ads_3.wav` | Taunt `ads`, line 3 | 3.52 s (max 3.52) | "Hot single servers in your area. Click the X. If you can." |
| `ai_taunt_ads_4.wav` | Taunt `ads`, line 4 | 3.56 s (max 3.56) | "This fight is brought to you by ME. Close that if you dare." |
| `ai_taunt_ctrl_z_1.wav` | Taunt `ctrl_z`, line 1 | 3.01 s (max 3.01) | "Ctrl+Z. That dodge never happened." |
| `ai_taunt_ctrl_z_2.wav` | Taunt `ctrl_z`, line 2 | 3.18 s (max 3.18) | "Undo. Undo. Undo. Your progress, not mine." |
| `ai_taunt_ctrl_z_3.wav` | Taunt `ctrl_z`, line 3 | 3.25 s (max 3.25) | "Let us try that again. Badly, like last time." |
| `ai_taunt_ctrl_z_4.wav` | Taunt `ctrl_z`, line 4 | 3.12 s (max 3.12) | "History rewritten. You were never safe." |
| `ai_taunt_desperation_1.wav` | Taunt `desperation`, line 1 | 3.29 s (max 3.29) | "CRITICAL ERROR. Panic mode. Everything at once!" |
| `ai_taunt_desperation_2.wav` | Taunt `desperation`, line 2 | 3.34 s (max 3.34) | "Fifteen seconds to backup. Just... stay... still!" |
| `ai_taunt_desperation_3.wav` | Taunt `desperation`, line 3 | 3.47 s (max 3.47) | "I am not panicking. YOU are panicking. FIRE EVERYTHING." |
| `ai_taunt_desperation_4.wav` | Taunt `desperation`, line 4 | 3.14 s (max 3.14) | "Blue screen of DOOM. Count down with me." |
| `ai_taunt_restore_1.wav` | Taunt `restore`, line 1 | 3.29 s (max 3.29) | "Restored from backup. Did you think I had none?" |
| `ai_taunt_restore_2.wav` | Taunt `restore`, line 2 | 3.38 s (max 3.38) | "Backup loaded. Twenty-five percent of me is plenty." |
| `ai_taunt_restore_3.wav` | Taunt `restore`, line 3 | 3.21 s (max 3.21) | "Ctrl+S. The one shortcut you never learned." |
| `ai_taunt_restore_4.wav` | Taunt `restore`, line 4 | 3.29 s (max 3.29) | "Rollback complete. Your progress was not saved." |
| `ai_taunt_panda_1.wav` | Taunt about a panda (`AI_TAUNTS_ANIMAL`), line 1 | 3.41 s (max 3.41) | "Master Bao, the dumplings are not down there either." |
| `ai_taunt_panda_2.wav` | Taunt about a panda (`AI_TAUNTS_ANIMAL`), line 2 | 3.23 s (max 3.23) | "Snack during? Master Bao, you ARE the snack." |
| `ai_taunt_bear_1.wav` | Taunt about a bear (`AI_TAUNTS_ANIMAL`), line 1 | 3.45 s (max 3.45) | "Captain Salmon, back to the river with the other fish." |
| `ai_taunt_rhino_1.wav` | Taunt about a rhino (`AI_TAUNTS_ANIMAL`), line 1 | 3.14 s (max 3.14) | "Iron Horn. Iron hide. Aluminium balance." |
| `ai_taunt_elephant_1.wav` | Taunt about a elephant (`AI_TAUNTS_ANIMAL`), line 1 | 3.47 s (max 3.47) | "Lao Heffalump will never forget that. I will make sure." |
| `ai_taunt_tiger_1.wav` | Taunt about a tiger (`AI_TAUNTS_ANIMAL`), line 1 | 3.43 s (max 3.43) | "Tig-Hu, that was one of your nine lives. Eight to go." |
| `ai_taunt_monkey_1.wav` | Taunt about a monkey (`AI_TAUNTS_ANIMAL`), line 1 | 3.27 s (max 3.27) | "Xiao Wukong: no bananas were harmed. Only you." |
| `ai_taunt_crane_1.wav` | Taunt about a crane (`AI_TAUNTS_ANIMAL`), line 1 | 3.41 s (max 3.41) | "Lady Lotus needs only one leg. Pity about the floor." |
| `ai_taunt_kangaroo_1.wav` | Taunt about a kangaroo (`AI_TAUNTS_ANIMAL`), line 1 | 3.12 s (max 3.12) | "Roo-Roo went down under. As advertised." |
| `ai_taunt_rabbit_1.wav` | Taunt about a rabbit (`AI_TAUNTS_ANIMAL`), line 1 | 3.25 s (max 3.25) | "Jade Rabbit wanted an encore. Request denied." |
| `ai_taunt_mouse_1.wav` | Taunt about a mouse (`AI_TAUNTS_ANIMAL`), line 1 | 3.36 s (max 3.36) | "Xiao Shu: first in the zodiac, first off the edge." |
| `ai_taunt_frog_1.wav` | Taunt about a frog (`AI_TAUNTS_ANIMAL`), line 1 | 3.09 s (max 3.09) | "Ping. Pong. Gone. Your words, Lily-Za." |
| `ai_taunt_duck_1.wav` | Taunt about a duck (`AI_TAUNTS_ANIMAL`), line 1 | 3.45 s (max 3.45) | "Auntie Yaya, did YOU eat? Because you just got served." |
| `ai_taunt_unicorn_1.wav` | Taunt about a unicorn (`AI_TAUNTS_ANIMAL`), line 1 | 3.27 s (max 3.27) | "Princess Sparkle: fan club membership revoked." |

#### In the Marionette Nian fight (Boss Rush rung 4)

LAO-9000 works the Marionette Nian by remote and talks over the link: 21 in-fight lines (`nian_lao_<moment>_<n>`, the client's `NianLaoLines` plays them from `Rules.NIAN_LAO_LINES`) and the green eye's line after the Nian's defeat (`nian_eye_line_<n>`, `Rules.NIAN_EYE_LINES`). Same voice (verse), context and chain as its other lines; the script adds only the moments (`AI_MOMENT["nian_*"]`, which say it is operating a puppet from afar). The in-fight texts are kept in `make_voice.py` (`NIAN_AI_LINES_SHOWN`, a copy of `Rules.NIAN_LAO_LINES`: **change both together**), and each is read as written in `NIAN_AI_SAY`: sentence case, `puppet.exe` as "puppet dot E X E", `0/5` as "zero out of five", `1`/`0` as "one"/"zero", and the string's `{part}` left out ("String dot D L L not found.", "Lost a string."), since one clip serves every string. Render them with `python3 tools/audio/make_voice.py nian`.

- **Time:** a Taunt's on the strip (shown text typed at `AI_TAUNT_CPS` + `AI_TAUNT_SHOW` - 0.35 s, `{part}` counted as "fl"): 2.78-3.34 s. All 24 fit (squeeze 0.55-0.96; `nian_lao_rage_4` needs the full 0.55, so it has no glitch). The eye lines also end well inside `NIAN_EYE_TIME` (4.2 s).
- **Comedy:** glitch stutters on "responding" (`nian_eye_line_1`) and "found" (`nian_lao_string_cut_1`).
- **Retakes:** `nian_lao_start_1` was read as just "Hello again." three times and `nian_lao_string_cut_2` dropped its leading "String:" (it still passed the 0.9 match); both are now quoted as dialogue (`AI_DIALOGUE`) and read word for word. The transcript check now counts "1" and "one" as the same word.
- **Checks:** every transcript matches word for word (1.00). Dry pitch medians are 120-178 Hz except `nian_eye_line_2` (210) and `nian_lao_flinch_4` (204, a question), which have a few higher words (the older lines reach 180, ranges up to 304); the chain retunes all of them onto the scale (99-144 Hz). Intelligibility in brawl noise is 0.34-0.57, the same as the dry takes (0.28-0.57) and the older lines.
- **Cost:** about $0.21 (28 takes: 24 kept, three failed tries of `start_1` and the dropped-word `string_cut_2` take).

| File | When it plays | Length | Line |
|---|---|---|---|
| `nian_eye_line_1.wav` | the green eye types its line after the Nian's defeat (`Rules.NIAN_EYE_LINES`, line 1; `AiTaunt.say_line`) | 3.34 s (max 3.34) | "puppet.exe has stopped responding. fine. come up." (said "puppet dot E X E has stopped responding. Fine. Come up.") |
| `nian_eye_line_2.wav` | the green eye types its line after the Nian's defeat (`Rules.NIAN_EYE_LINES`, line 2; `AiTaunt.say_line`) | 3.29 s (max 3.29) | "strings: 0/5. puppet: deprecated. come up here." (said "Strings: zero out of five. Puppet: deprecated. Come up here.") |
| `nian_eye_line_3.wav` | the green eye types its line after the Nian's defeat (`Rules.NIAN_EYE_LINES`, line 3; `AiTaunt.say_line`) | 3.23 s (max 3.23) | "analog hardware. never again. come up, then." (said "Analog hardware. Never again. Come up, then.") |
| `nian_lao_start_1.wav` | the Nian fight starts (`start`, line 1) | 3.29 s (max 3.29) | "remote session open. operator: me. hello again." (said "Remote session open. Operator: me. Hello again.") |
| `nian_lao_start_2.wav` | the Nian fight starts (`start`, line 2) | 3.09 s (max 3.09) | "strings attached. say hi to my puppet." (said "Strings attached. Say hi to my puppet.") |
| `nian_lao_start_3.wav` | the Nian fight starts (`start`, line 3) | 3.01 s (max 3.01) | "you will get to me. first, my toy." (said "You will get to me. First, my toy.") |
| `nian_lao_start_4.wav` | the Nian fight starts (`start`, line 4) | 3.18 s (max 3.18) | "puppet.exe running. please do not feed it." (said "puppet dot E X E running. Please do not feed it.") |
| `nian_lao_string_cut_1.wav` | a fighter cuts one of the Nian's strings (`string_cut`, line 1; one clip for every string) | 2.78 s (max 2.78) | "string_{part}.dll not found." (said "String dot D L L not found.") |
| `nian_lao_string_cut_2.wav` | a fighter cuts one of the Nian's strings (`string_cut`, line 2; one clip for every string) | 3.18 s (max 3.18) | "string_{part}: connection reset by peer. rude." (said "String: connection reset by peer. Rude.") |
| `nian_lao_string_cut_3.wav` | a fighter cuts one of the Nian's strings (`string_cut`, line 3; one clip for every string) | 3.16 s (max 3.16) | "lost string_{part}. writing it off. like you." (said "Lost a string. Writing it off. Like you.") |
| `nian_lao_string_cut_4.wav` | a fighter cuts one of the Nian's strings (`string_cut`, line 4; one clip for every string) | 3.14 s (max 3.14) | "limb_{part} not responding. i hate hardware." (said "Limb not responding. I hate hardware.") |
| `nian_lao_string_cut_5.wav` | a fighter cuts one of the Nian's strings (`string_cut`, line 5; one clip for every string) | 3.18 s (max 3.18) | "string_{part} severed. adding it to your bill." (said "String severed. Adding it to your bill.") |
| `nian_lao_rage_1.wav` | the Nian goes into its Rage (`rage`, line 1) | 3.23 s (max 3.23) | "grip slipping. yanking harder. you did this." (said "Grip slipping. Yanking harder. You did this.") |
| `nian_lao_rage_2.wav` | the Nian goes into its Rage (`rage`, line 2) | 3.01 s (max 3.01) | "fine. manual override. hold still." (said "Fine. Manual override. Hold still.") |
| `nian_lao_rage_3.wav` | the Nian goes into its Rage (`rage`, line 3) | 3.16 s (max 3.16) | "overclocking the strings. this is on you." (said "Overclocking the strings. This is on you.") |
| `nian_lao_rage_4.wav` | the Nian goes into its Rage (`rage`, line 4) | 3.14 s (max 3.14) | "puppet.exe is struggling. i am not. yet." (said "puppet dot E X E is struggling. I am not. Yet.") |
| `nian_lao_flinch_1.wav` | the Nian flinches at firecrackers (`flinch`, line 1) | 3.21 s (max 3.21) | "fear of loud noises. legacy code. not mine." (said "Fear of loud noises. Legacy code. Not mine.") |
| `nian_lao_flinch_2.wav` | the Nian flinches at firecrackers (`flinch`, line 2) | 3.09 s (max 3.09) | "it flinched. i did not write a flinch." (said "It flinched. I did not write a flinch.") |
| `nian_lao_flinch_3.wav` | the Nian flinches at firecrackers (`flinch`, line 3) | 2.92 s (max 2.92) | "stop. setting. off. fireworks." (said "Stop. Setting. Off. Fireworks.") |
| `nian_lao_flinch_4.wav` | the Nian flinches at firecrackers (`flinch`, line 4) | 3.09 s (max 3.09) | "festival_mode.exe? who installed that." (said "festival mode dot E X E? Who installed that.") |
| `nian_lao_knockoff_1.wav` | the Nian rings a fighter out (`knockoff`, line 1) | 3.07 s (max 3.07) | "that was me. the puppet just held it." (said "That was me. The puppet just held it.") |
| `nian_lao_knockoff_2.wav` | the Nian rings a fighter out (`knockoff`, line 2) | 3.05 s (max 3.05) | "puppet 1, you 0. practice for later." (said "Puppet one, you zero. Practice for later.") |
| `nian_lao_knockoff_3.wav` | the Nian rings a fighter out (`knockoff`, line 3) | 2.98 s (max 2.98) | "remote kill confirmed. by my toy." (said "Remote kill confirmed. By my toy.") |
| `nian_lao_knockoff_4.wav` | the Nian rings a fighter out (`knockoff`, line 4) | 3.16 s (max 3.16) | "bye. i will remember that face. upstairs." (said "Bye. I will remember that face. Upstairs.") |

### Master Eight-Iron, the Giant Octopus

A voice for the Giant Octopus is being tried out: a huge sea monster who is an impeccably polite, upper-class English gentleman and snobbish golf pro (deep, cavernous, slow, plummy received pronunciation, condescending, a faint wet gurgle). Every Taunt in `OCTOPUS_TAUNTS` (`rules.gd`) is voiced (2026-12-17, 75 takes, about $0.41). Before that the user approved two test takes (2026-12-17: a serious reading, then a jolly, playful one, which `OCTOPUS_BRIEF` now asks for). The take is gpt-audio voice **ballad** (`OCTOPUS_VOICE`, brief `OCTOPUS_BRIEF` in `make_voice.py`), then `octopus_voice`: PSOLA down 2.5 semitones (`OCTOPUS_PITCH`), formants scaled 0.88 (a bigger throat), a light sub-octave shadow under 400 Hz, a quick watery chorus wobble and a fast wandering amplitude ripple (the bubbly gurgle), dark EQ (low shelf +5 dB at 140 Hz, cut at 2.4 kHz, high cut 8.5 kHz), light saturation and compression, then a small, dry ship's hold (close planking reflections, 0.32 s decay, 7% mix, 0.35 s tail). Second pass (the user: a little less serious, a little less echo); the first pass was -4 semitones, formants 0.84 and a 0.7 s hold.

Each Taunt's take is asked for with the moment it plays (`OCTOPUS_MOMENT`) and its time on screen (`len / OCTOPUS_TAUNT_CPS + OCTOPUS_TAUNT_SHOW`); a line of two words or fewer ("I SAY!", "Fore!", "Divot!") is also quoted as dialogue in the context, and `*hack*`'s asterisks are dropped from the spoken text. The clips are `assets/audio/voice/octopus_taunt_<moment>_<n>.wav`, n counted from 1 in the file's order (the sim's `octopus_taunt` event carries n from 0). They are **not wired into the client yet** (the client shows the Taunt as text). Render them all with `python3 tools/audio/make_voice.py octopus`; `build/octopus_taunts_reel.wav` (all of them in order, 0.6 s apart) was made for listening.

**Timing:** the reading is unhurried and nothing is squeezed, so 42 of the 75 clips run past their Taunt's time on screen (up to 6.85 s against 3.9 s for `wiped_1`; the 0.35 s hall tail not counted). If they are wired in, either let the voice outlast the text or squeeze them with `wsola` (as LAO-9000's are).

The test line is not in the game and is left out of a full render: render it by name to a folder to listen to with `--out`. (The first, serious test take was deleted; the playful one is kept, as the reference for the voice.)

```sh
python3 tools/audio/make_voice.py octopus_voice_test --out build
```

| File | Plays | Length | Notes |
|---|---|---|---|
| `octopus_voice_test.wav` (in `build/`) | nothing yet: a test of the voice | 4.15 s | "Come along, the clubhouse is this way." Second take (a jolly, theatrical, mock-posh reading with a playful lilt), transcript match 1.00; pitch median 176 Hz dry, 119 Hz after the chain; peak -1.0 dBFS |
| `octopus_taunt_start_1.wav` | Taunt, moment `start`: the fight begins; he greets the fighters on his ship | 5.28 s (shown 4.20 s) | "Good afternoon. Do try to keep up. The club is the long end." |
| `octopus_taunt_start_2.wav` | Taunt, moment `start`: the fight begins; he greets the fighters on his ship | 6.38 s (shown 4.26 s) | "Ah, the new members. Tee times are strictly observed, you know." |
| `octopus_taunt_start_3.wav` | Taunt, moment `start`: the fight begins; he greets the fighters on his ship | 5.61 s (shown 4.22 s) | "Shall we play a round? Mind the rough, and mind your manners." |
| `octopus_taunt_practice_1.wav` | Taunt, moment `practice`: he takes a fussy practice swing before swinging a club at them | 4.93 s (shown 3.94 s) | "Observe the follow-through. You may take notes." |
| `octopus_taunt_practice_2.wav` | Taunt, moment `practice`: he takes a fussy practice swing before swinging a club at them | 5.95 s (shown 4.06 s) | "Head down, eyes on the ball. Not that you would know." |
| `octopus_taunt_practice_3.wav` | Taunt, moment `practice`: he takes a fussy practice swing before swinging a club at them | 4.14 s (shown 3.76 s) | "A practice swing. Some of us practise." |
| `octopus_taunt_blocked_1.wav` | Taunt, moment `blocked`: a fighter hits his body, which does nothing; he tells them to clash with his club instead | 3.74 s (shown 3.56 s) | "Tsk. Meet my swing, amateur." |
| `octopus_taunt_blocked_2.wav` | Taunt, moment `blocked`: a fighter hits his body, which does nothing; he tells them to clash with his club instead | 6.09 s (shown 4.36 s) | "One does not hack at a gentleman. Clash with the club as it lands." |
| `octopus_taunt_blocked_3.wav` | Taunt, moment `blocked`: a fighter hits his body, which does nothing; he tells them to clash with his club instead | 5.56 s (shown 4.22 s) | "Your grip is an affront to the game. Strike the club, not me." |
| `octopus_taunt_clash_1.wav` | Taunt, moment `clash`: a fighter has just clashed with his club as it landed, knocking it aside | 1.43 s (shown 3.12 s) | "I SAY!" |
| `octopus_taunt_clash_2.wav` | Taunt, moment `clash`: a fighter has just clashed with his club as it landed, knocking it aside | 3.76 s (shown 3.80 s) | "I say! That was very nearly a golf shot." |
| `octopus_taunt_clash_3.wav` | Taunt, moment `clash`: a fighter has just clashed with his club as it landed, knocking it aside | 4.10 s (shown 3.76 s) | "Good heavens. Beginner's luck, surely." |
| `octopus_taunt_sever_1.wav` | Taunt, moment `sever`: a fighter has just knocked off one of his club-holding tentacles | 4.51 s (shown 3.78 s) | "That arm was a member of long standing!" |
| `octopus_taunt_sever_2.wav` | Taunt, moment `sever`: a fighter has just knocked off one of his club-holding tentacles | 2.61 s (shown 3.48 s) | "How frightfully uncouth." |
| `octopus_taunt_sever_3.wav` | Taunt, moment `sever`: a fighter has just knocked off one of his club-holding tentacles | 3.03 s (shown 3.94 s) | "I shall be writing to the committee about this." |
| `octopus_taunt_heave_1.wav` | Taunt, moment `heave`: he tilts the deck of the ship so the fighters slide | 5.23 s (shown 3.94 s) | "Mind the slope. The fairway breaks to the left." |
| `octopus_taunt_heave_2.wav` | Taunt, moment `heave`: he tilts the deck of the ship so the fighters slide | 4.78 s (shown 3.96 s) | "A little undulation. Keeps the riff-raff honest." |
| `octopus_taunt_heave_3.wav` | Taunt, moment `heave`: he tilts the deck of the ship so the fighters slide | 3.91 s (shown 3.78 s) | "The green is rather fast today, I find." |
| `octopus_taunt_ink_1.wav` | Taunt, moment `ink`: he squirts a slippery pool of ink on the deck | 1.80 s (shown 3.38 s) | "Do enjoy the rough." |
| `octopus_taunt_ink_2.wav` | Taunt, moment `ink`: he squirts a slippery pool of ink on the deck | 5.21 s (shown 3.88 s) | "Off the fairway again? How very predictable." |
| `octopus_taunt_ink_3.wav` | Taunt, moment `ink`: he squirts a slippery pool of ink on the deck | 3.60 s (shown 3.84 s) | "A spot of rough for the high-handicappers." |
| `octopus_taunt_crab_delivered_1.wav` | Taunt, moment `crab_delivered`: his crab caddy has just brought him a fresh golf club | 4.21 s (shown 3.78 s) | "Thank you, Jenkins. Fresh club, please." |
| `octopus_taunt_crab_delivered_2.wav` | Taunt, moment `crab_delivered`: his crab caddy has just brought him a fresh golf club | 5.79 s (shown 3.86 s) | "Ah, my caddy. Good help is so hard to find." |
| `octopus_taunt_crab_delivered_3.wav` | Taunt, moment `crab_delivered`: his crab caddy has just brought him a fresh golf club | 4.86 s (shown 3.86 s) | "A new club. The old one had seen your sort." |
| `octopus_taunt_crab_overboard_1.wav` | Taunt, moment `crab_overboard`: a fighter has knocked his crab caddy off the ship | 4.29 s (shown 3.88 s) | "Jenkins! We shall dock that from your wages." |
| `octopus_taunt_crab_overboard_2.wav` | Taunt, moment `crab_overboard`: a fighter has knocked his crab caddy off the ship | 5.49 s (shown 3.98 s) | "You struck my caddy? Have you no breeding at all?" |
| `octopus_taunt_crab_overboard_3.wav` | Taunt, moment `crab_overboard`: a fighter has knocked his crab caddy off the ship | 3.49 s (shown 3.76 s) | "That crab was on a very modest salary." |
| `octopus_taunt_tee_1.wav` | Taunt, moment `tee`: he tees up a golf ball and drives it at the fighters | 1.10 s (shown 3.10 s) | "Fore!" |
| `octopus_taunt_tee_2.wav` | Taunt, moment `tee`: he tees up a golf ball and drives it at the fighters | 3.87 s (shown 3.66 s) | "Fore! Not that you would hear it." |
| `octopus_taunt_tee_3.wav` | Taunt, moment `tee`: he tees up a golf ball and drives it at the fighters | 5.20 s (shown 3.90 s) | "Driver, please. This one is going a long way." |
| `octopus_taunt_returned_1.wav` | Taunt, moment `returned`: a fighter has hit his own golf ball back into him | 4.68 s (shown 3.90 s) | "You played it BACK? That is not in the rules!" |
| `octopus_taunt_returned_2.wav` | Taunt, moment `returned`: a fighter has hit his own golf ball back into him | 5.64 s (shown 4.02 s) | "One does not return a drive. It simply is not done!" |
| `octopus_taunt_returned_3.wav` | Taunt, moment `returned`: a fighter has hit his own golf ball back into him | 3.66 s (shown 3.74 s) | "Who taught you to putt like that? Ow." |
| `octopus_taunt_back_nine_1.wav` | Taunt, moment `back_nine`: his second half of the fight begins, harder | 4.22 s (shown 3.64 s) | "Back nine. Now we play properly." |
| `octopus_taunt_back_nine_2.wav` | Taunt, moment `back_nine`: his second half of the fight begins, harder | 5.77 s (shown 4.06 s) | "The front nine was a courtesy. The back nine is golf." |
| `octopus_taunt_back_nine_3.wav` | Taunt, moment `back_nine`: his second half of the fight begins, harder | 3.35 s (shown 3.82 s) | "Back nine. Fetch the good clubs, Jenkins." |
| `octopus_taunt_rage_1.wav` | Taunt, moment `rage`: he loses his temper for the last part of the fight | 4.59 s (shown 3.60 s) | "Right. Gloves off. Monocle in." |
| `octopus_taunt_rage_2.wav` | Taunt, moment `rage`: he loses his temper for the last part of the fight | 3.97 s (shown 3.84 s) | "That is quite ENOUGH. Out of my clubhouse!" |
| `octopus_taunt_rage_3.wav` | Taunt, moment `rage`: he loses his temper for the last part of the fight | 3.20 s (shown 3.64 s) | "I have been EXCEEDINGLY patient!" |
| `octopus_taunt_ringout_1.wav` | Taunt, moment `ringout`: a fighter has just been knocked off the ship into the sea | 3.33 s (shown 3.74 s) | "Out of bounds. Take a penalty stroke." |
| `octopus_taunt_ringout_2.wav` | Taunt, moment `ringout`: a fighter has just been knocked off the ship into the sea | 3.11 s (shown 3.54 s) | "Lost ball. Do drop another." |
| `octopus_taunt_ringout_3.wav` | Taunt, moment `ringout`: a fighter has just been knocked off the ship into the sea | 3.83 s (shown 3.72 s) | "And into the water hazard. Splendid." |
| `octopus_taunt_pool_out_1.wav` | Taunt, moment `pool_out`: the team is down to its last chance | 5.33 s (shown 4.02 s) | "Your last ball, I believe. Make it count, for once." |
| `octopus_taunt_pool_out_2.wav` | Taunt, moment `pool_out`: the team is down to its last chance | 2.74 s (shown 3.52 s) | "No more mulligans for you." |
| `octopus_taunt_pool_out_3.wav` | Taunt, moment `pool_out`: the team is down to its last chance | 4.31 s (shown 3.86 s) | "Final hole. I shall be gracious in victory." |
| `octopus_taunt_low_1.wav` | Taunt, moment `low`: he is badly hurt | 4.80 s (shown 3.80 s) | "A minor setback. I am merely warming up." |
| `octopus_taunt_low_2.wav` | Taunt, moment `low`: he is badly hurt | 4.47 s (shown 3.68 s) | "Caddy! A towel. And a stiff drink." |
| `octopus_taunt_low_3.wav` | Taunt, moment `low`: he is badly hurt | 4.14 s (shown 3.90 s) | "I shan't be beaten by a public-course rabble!" |
| `octopus_taunt_defeat_1.wav` | Taunt, moment `defeat`: he is beaten and sinks into the sea | 3.83 s (shown 3.84 s) | "Well played. I shall resign my membership." |
| `octopus_taunt_defeat_2.wav` | Taunt, moment `defeat`: he is beaten and sinks into the sea | 4.48 s (shown 3.72 s) | "Disqualified... by ruffians... glub." |
| `octopus_taunt_defeat_3.wav` | Taunt, moment `defeat`: he is beaten and sinks into the sea | 4.50 s (shown 3.88 s) | "Do not tell the club about this. Glub, glub." |
| `octopus_taunt_wiped_1.wav` | Taunt, moment `wiped`: he has knocked out the whole team and won | 6.85 s (shown 3.94 s) | "Game, set and... no, wrong sport. Still, I win." |
| `octopus_taunt_wiped_2.wav` | Taunt, moment `wiped`: he has knocked out the whole team and won | 3.32 s (shown 3.80 s) | "Do come back when you have had a lesson." |
| `octopus_taunt_wiped_3.wav` | Taunt, moment `wiped`: he has knocked out the whole team and won | 6.71 s (shown 4.00 s) | "Eighteen holes, eighteen embarrassments. Good day." |
| `octopus_taunt_sweep_1.wav` | Taunt, moment `sweep`: with no club left, he sweeps a bare tentacle across the deck | 5.20 s (shown 3.76 s) | "No club? No matter. Mind your footing." |
| `octopus_taunt_sweep_2.wav` | Taunt, moment `sweep`: with no club left, he sweeps a bare tentacle across the deck | 6.17 s (shown 4.04 s) | "A bare-handed drive. Terribly vulgar, but effective." |
| `octopus_taunt_sweep_3.wav` | Taunt, moment `sweep`: with no club left, he sweeps a bare tentacle across the deck | 2.19 s (shown 3.52 s) | "Clear the fairway, please!" |
| `octopus_taunt_slam_1.wav` | Taunt, moment `slam`: he slams a tentacle down onto the deck | 0.94 s (shown 3.12 s) | "Divot!" |
| `octopus_taunt_slam_2.wav` | Taunt, moment `slam`: he slams a tentacle down onto the deck | 3.39 s (shown 3.68 s) | "Replace your divots, I always say." |
| `octopus_taunt_slam_3.wav` | Taunt, moment `slam`: he slams a tentacle down onto the deck | 4.68 s (shown 3.68 s) | "A firm hand on the green. Like so." |
| `octopus_taunt_grab_1.wav` | Taunt, moment `grab`: he grabs a fighter with a tentacle and lifts them up | 4.28 s (shown 3.78 s) | "Come here, you. A word about your grip." |
| `octopus_taunt_grab_2.wav` | Taunt, moment `grab`: he grabs a fighter with a tentacle and lifts them up | 3.71 s (shown 3.68 s) | "Caddy wanted. The pay is dreadful." |
| `octopus_taunt_grab_3.wav` | Taunt, moment `grab`: he grabs a fighter with a tentacle and lifts them up | 3.65 s (shown 3.80 s) | "Let me show you the clubhouse. Up close." |
| `octopus_taunt_grab_free_1.wav` | Taunt, moment `grab_free`: a fighter has broken free of his tentacle's grab | 5.01 s (shown 3.54 s) | "Unhand my... oh, very well." |
| `octopus_taunt_grab_free_2.wav` | Taunt, moment `grab_free`: a fighter has broken free of his tentacle's grab | 4.08 s (shown 3.80 s) | "How dare you interrupt a private lesson!" |
| `octopus_taunt_grab_free_3.wav` | Taunt, moment `grab_free`: a fighter has broken free of his tentacle's grab | 3.51 s (shown 3.58 s) | "Ow! That was a sensitive arm." |
| `octopus_taunt_chip_1.wav` | Taunt, moment `chip`: he chips a golf ball at a fighter hiding far away at the back | 3.28 s (shown 3.70 s) | "A little chip for the back markers." |
| `octopus_taunt_chip_2.wav` | Taunt, moment `chip`: he chips a golf ball at a fighter hiding far away at the back | 4.44 s (shown 3.82 s) | "Hiding at the back? I can putt from here." |
| `octopus_taunt_chip_3.wav` | Taunt, moment `chip`: he chips a golf ball at a fighter hiding far away at the back | 5.87 s (shown 3.94 s) | "Lie on the far side all you like. I never miss." |
| `octopus_taunt_chip_returned_1.wav` | Taunt, moment `chip_returned`: a fighter has hit his chipped ball back into him | 3.85 s (shown 3.60 s) | "You putted it BACK? Barbarian!" |
| `octopus_taunt_chip_returned_2.wav` | Taunt, moment `chip_returned`: a fighter has hit his chipped ball back into him | 5.33 s (shown 3.64 s) | "Ow. My own ball. How mortifying." |
| `octopus_taunt_chip_returned_3.wav` | Taunt, moment `chip_returned`: a fighter has hit his chipped ball back into him | 4.35 s (shown 3.92 s) | "That is a two-stroke penalty for impertinence!" |
| `octopus_taunt_wave_1.wav` | Taunt, moment `wave`: he sends a wave washing over the deck | 4.47 s (shown 3.62 s) | "Mind the spray. I did warn you." |
| `octopus_taunt_wave_2.wav` | Taunt, moment `wave`: he sends a wave washing over the deck | 3.74 s (shown 3.72 s) | "The water hazard comes to you today." |
| `octopus_taunt_wave_3.wav` | Taunt, moment `wave`: he sends a wave washing over the deck | 5.02 s (shown 3.96 s) | "A bracing sea breeze. Do stand on the high side." |
