# Music through OpenRouter (Lyria 3)

Every track in Leaping Tiger (the title theme, the Room's loop, the victory fanfare, one loop and a Sudden death layer per Arena, the Boss Rush music) was synthesised in numpy by `tools/audio/make_music.py`: Karplus-Strong plucks, additive bowed and blown leads, modelled drums and gongs, a synthetic hall. It is free, reproducible and exact, and every loop is seamless by construction, but it still sounds synthesised, the way the voices did under macOS `say` until ADR 0017 moved them to gpt-audio. When we checked in December 2026, OpenRouter offered a music model, so the same move was tried for music. This records where music comes from from now on.

## The trial (December 2026, `art/trials/music_lyria/`)

`tools/audio/music_trial.py` sent the briefs of three tracks from `docs/audio.md` (the title theme, Dojo and Zen Garden: instruments, tempo, mode and the Tiger call note by note) to Google's Lyria 3 through OpenRouter: two 30 s clips (`google/lyria-3-clip-preview`, $0.04 each) and one full song (`google/lyria-3-pro-preview`, $0.08) per track, nine generations for $0.52. A self-contained review page put each one next to the synthesised track (`art/trials/music_lyria/review/decision.html`). By ear Lyria clearly won. The analysis found three things the pipeline below has to handle:

- **Key.** 4 of the 6 clips came back in D minor pentatonic, as asked. Two clips were off (A and B). The full songs came back a semitone low in C♯ (title, Dojo) or far off in A♭ (Zen Garden).
- **Loops.** Clips have a start and an end, and full songs have an intro and a fade-out. None of them loop as delivered.
- **Loudness.** About -11 to -12 LUFS, louder than the game's -14.

## The decision

- **Every new or redone track is generated through OpenRouter**: Arena loops, menu music, jingles and Boss music. Today the models are Lyria 3 Pro (`google/lyria-3-pro-preview`) for full tracks and Lyria 3 Clip (`google/lyria-3-clip-preview`) for short pieces and sketches. Another music model on OpenRouter may replace them if it sounds better, with its licence checked the same way.
- **The brief stays the game's**: `docs/audio.md` keeps the musical brief (D minor pentatonic and its five modes, the Tiger call, the instruments, each track's tempo and character), and every prompt carries it, the Tiger call written out note by note. Players hear the motif across every track and in the sound effects, so a take that doesn't recognisably quote it is not kept.
- **Pipeline like the voices**:
  - Each take is asked for once, with a fixed seed. It is cached with its manifest entry (model, prompt, seed, generation id, cost, date) and committed.
  - A local step shapes it in numpy and ffmpeg:
    - checks the key;
    - normalises to -14 LUFS with the same master (a dip around 3 kHz so the sound effects keep 2-5 kHz, a look-ahead limiter);
    - cuts loops on bar lines with a crossfade, checked by the seam analysis `make_music.py` already prints.
  - Renders read the cache, so they need no network and no key.
- **Key is checked, not trusted.**
  - The tuned sound effects (hit notes, stingers, victory jingles) are in D minor pentatonic. Music a semitone away clashes with them: the minor second, the harshest interval.
  - Every take's best-fitting minor pentatonic is measured (`music_trial.py analyse`), and a take not in D is first asked for again with another seed.
  - A shift of at most one semitone (about 6 %, tempo kept) is allowed as a fallback. Larger shifts colour the instruments audibly and are not used.
- **Rollout, menu first**: the title theme, the Room's loop and the victory fanfare move first. They need the least loop work and are what every player hears. The Arena tracks move once the loop cutter is proven on one of them.
  - Until an Arena moves, it keeps its synthesised track and layer, because a Sudden death layer must play in lockstep with its track on the same bar grid (`MusicPlayer`, `AudioStreamSynchronized`), which a separately generated take can't guarantee.
  - When an Arena moves, its Sudden death music becomes a second, more intense take of the same brief, crossfaded in. That is how the layer is replaced; it is not regenerated as a layer.
- **`make_music.py` stays** for the tracks not moved yet, and its mastering and analysis are reused. It gets no new tracks. A piece the model can't perform convincingly may still be synthesised, but only after trying it through OpenRouter. The likely case is the Giant AI's chiptune-against-the-band music. The reason goes in `docs/audio.md`.
- **One key**: the same OpenRouter key as the voices (ADR 0017, `OPENROUTER_API_KEY`), never printed or committed.
- **Licence checked**: OpenRouter leaves output ownership to each model's terms. Lyria runs on Google AI Studio under the Gemini API terms, the same ones ADR 0018 checked for Nano Banana. Under them:
  - Google won't claim ownership of generated content.
  - The developer is responsible for its use.
  - Nothing in them bars commercial use, subject to Google's Prohibited Use Policy.

  Two limits matter here. The rights are not exclusive (Google says it may generate the same or similar content for others), and generated music may not be protectable by copyright. That is fine for a game soundtrack but rules out claiming the music as our own work. Lyria's audio carries a SynthID watermark.
- **Disclosure**: the credits' "Music, sounds and voices" line and the itch.io page say the music is AI-generated (Lyria 3 via OpenRouter) once the first track ships, and the AI-generation box for audio stays ticked.

## Considered Options

- **Keep synthesising** (option 4 in the trial): free, exact, seamless and fully reproducible, but the trial showed the gap is as wide as `say` versus gpt-audio was for the voices.
- **Synthesis, with Lyria only as a reference for the music-composer** (option 3): it would keep every guarantee of code, but closing that gap with Karplus-Strong and additive synthesis is open-ended work, and the result would still sound synthesised.
- **Lyria for the menu only, for good** (option 1 as a final state): the least work, but the Arena loops are what players hear longest, so leaving them synthesised would leave most of the gap. Menu first is the order, not the end state.
- **A dedicated music service (Suno, Udio, ElevenLabs Music) directly**: a second account, key and bill, and per-service terms. Several of these have had disputed licences over their training data. OpenRouter keeps one key and one bill, and its model can change without a new pipeline. The same reasoning as ADR 0017 and 0018.
- **Regenerating on demand instead of caching**: rejected, as for images (ADR 0018). Music models are not deterministic across versions even with a seed.
- **Pitch-correcting any take to D**: shifts over a semitone or two audibly change the instruments' timbre and the tempo feel. Asking again with a new seed is cheap ($0.04-0.08), so it comes first.
