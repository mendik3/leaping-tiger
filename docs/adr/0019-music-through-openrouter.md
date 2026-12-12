# Music through OpenRouter (Lyria 3)

Every track in Leaping Tiger (the title theme, the Room's loop, the victory fanfare, one loop and a Sudden death layer per Arena, the Boss Rush music) was synthesised in numpy by `tools/audio/make_music.py`: Karplus-Strong plucks, additive bowed and blown leads, modelled drums and gongs, a synthetic hall. It is free, reproducible and exact, and every loop is seamless by construction, but it still sounds synthesised, the way the voices did under macOS `say` until ADR 0017 moved them to gpt-audio. When we checked in December 2026, OpenRouter offered a music model, so the same move was tried for music. This records where music comes from from now on.

## The trial (December 2026, `art/trials/music_lyria/`)

`tools/audio/music_trial.py` sent the briefs of three tracks from `docs/audio.md` (the title theme, Dojo and Zen Garden: instruments, tempo, mode and the Tiger call note by note) to Google's Lyria 3 through OpenRouter: two 30 s clips (`google/lyria-3-clip-preview`, $0.04 each) and one full song (`google/lyria-3-pro-preview`, $0.08) per track, nine generations for $0.52. A self-contained review page put each one next to the synthesised track (`art/trials/music_lyria/review/decision.html`). By ear Lyria clearly won. The analysis found three things the pipeline below has to handle:

- **Key.** 4 of the 6 clips came back in D minor pentatonic, as asked. Two clips were off (A and B). The full songs came back a semitone low in C♯ (title, Dojo) or far off in A♭ (Zen Garden).
- **Loops.** Clips have a start and an end, and full songs have an intro and a fade-out. None of them loop as delivered.
- **Loudness.** About -11 to -12 LUFS, louder than the game's -14.

## The decision

- **Every track is generated through OpenRouter as a full song**: Arena loops, menu music, jingles and Boss music. The model is Lyria 3 Pro (`google/lyria-3-pro-preview`, about $0.08 a song). Lyria 3 Clip's 30 s clips are not used (see *Full songs, our loops* below). Another music model on OpenRouter may replace it if it sounds better, with its licence checked the same way.
- **Each prompt matches the tone of the track it replaces**: the character, instruments, mode and tempo `docs/audio.md` records for it, so a redone track still sounds like its Arena.
- **The brief stays the game's**: `docs/audio.md` keeps the musical brief (D minor pentatonic and its five modes, the Tiger call, the instruments, each track's tempo and character), and every prompt carries it, the Tiger call written out note by note. Players hear the motif across every track and in the sound effects, so a take that doesn't recognisably quote it is not kept.
- **Pipeline like the voices**: the full song is the source, the loop is ours.
  - Each take is asked for once, with a fixed seed, and kept as delivered (the full song, MP3) in `tools/audio/music_takes/` (a `.gdignore` keeps Godot from importing it) with its manifest entry: model, prompt, seed, generation id, cost, date.
  - The picked take of each track is committed, in Git LFS ([ADR 0020](0020-generated-source-assets-in-git-lfs.md)). Rejected takes stay out of git: they are only needed until the pick.
  - `tools/audio/make_music_lyria.py` cuts what ships from the full song, in numpy:
    - checks the key;
    - finds the loop: the longest stretch after the intro and before the ending whose end flows back into its start (harmony, rhythm and density compared around both points, aligned to the beat), joined with a short crossfade and checked by the seam analysis of `make_music.py`;
    - normalises to -14 LUFS with the same master (a dip around 3 kHz so the sound effects keep 2-5 kHz, a look-ahead limiter).
  - The cut (start and end sample, crossfade, any semitone shift) is written to the manifest, so a rerun rebuilds the same Ogg from the cache with no network and no key, and a loop can be cut again later (a cleaner seam, another length) without asking for a new song.
- **Key is checked, not trusted.**
  - The tuned sound effects (hit notes, stingers, victory jingles) are in D minor pentatonic. Music a semitone away clashes with them: the minor second, the harshest interval.
  - Every take's best-fitting minor pentatonic is measured (`make_music_lyria.py`, as the trial's `music_trial.py analyse` did), and a take not in D is first asked for again with another seed.
  - A shift of at most one semitone (about 6 %, tempo kept) is allowed as a fallback. Larger shifts colour the instruments audibly and are not used.
- **Sudden death is a crossfade, not a layer**: a generated song can't be made to play in lockstep with a separate layer on the same bar grid, the way the synthesised `<arena>_sd.ogg` layers did (`AudioStreamSynchronized`). So each Arena's Sudden death music is a second loop, cut from the most intense stretch of the same song (same key, tempo and instruments), and `MusicPlayer` crossfades from the track to it and back. Only where the song has no stretch clearly more intense than the main loop (the calm Arenas are the likely case) is a second song asked for, with the same brief made more intense. The Giant Boar's Rage works the same way.
- **One-shots** (the victory fanfare, the Giant AI's shutdown sting) are cut from a song's own ending, not faded out of the middle.
- **Tracks that must sound like one theme come from one song**: the Giant AI's six tracks (speech bed, three phases, desperation, shutdown) are cut from one song laid out section by section, after separate songs per track were declined in review for not sounding like one fight.
- **`make_music.py` stays** for its mastering and analysis, which the cutter reuses, and as the fallback below. It gets no new tracks. A piece the model can't perform convincingly may still be synthesised, but only after trying it through OpenRouter. The likely case is the Giant AI's chiptune-against-the-band music. The reason goes in `docs/audio.md`.
- **One key**: the same OpenRouter key as the voices (ADR 0017, `OPENROUTER_API_KEY`), never printed or committed.
- **Licence checked**: OpenRouter leaves output ownership to each model's terms. Lyria runs on Google AI Studio under the Gemini API terms, the same ones ADR 0018 checked for Nano Banana. Under them:
  - Google won't claim ownership of generated content.
  - The developer is responsible for its use.
  - Nothing in them bars commercial use, subject to Google's Prohibited Use Policy.

  Two limits matter here. The rights are not exclusive (Google says it may generate the same or similar content for others), and generated music may not be protectable by copyright. That is fine for a game soundtrack but rules out claiming the music as our own work. Lyria's audio carries a SynthID watermark.
- **Disclosure**: the credits' "Music, sounds and voices" line and the itch.io page say the music is AI-generated (Lyria 3 via OpenRouter) once the first track ships, and the AI-generation box for audio stays ticked.

## Full songs, our loops (December 2026)

The first version of this decision allowed both Lyria models and moved the menu music first, the Arena tracks only once a loop cutter was proven on one. It was changed the same month, when the whole soundtrack was redone in one go:

- **Pro only.** A 30 s clip can't hold a 60-70 s loop, and its arrangement is a sketch. A full song (2.5-3 min) has a real arrangement with sections to cut from, for twice the price of a clip.
- **The song is kept, not just the loop.** Music models are not deterministic across versions, so a song asked for again is a different song. Keeping the delivered song means a loop can be cut again (a cleaner seam, a longer or shorter loop, the Sudden death stretch) at no cost and without the key. The price is repository size: about 3.7 MB per picked song, about 48 MB for the 13 songs of the soundtrack (more as second Sudden death songs are added). Only picks are committed, and Godot never imports the folder, so the build doesn't grow.
- **Everything at once.** The cutter runs on every track and the review plays the cut loops, seams included, so the loops are proven on all of them instead of one first.
- **Sudden death from the same song.** A second loop from the same song shares the first one's key, tempo, instruments and recording, so the crossfade between them is smooth, and it costs nothing more. A separately generated "intense version" would drift in tempo and sound.

## Considered Options

- **Keep synthesising** (option 4 in the trial): free, exact, seamless and fully reproducible, but the trial showed the gap is as wide as `say` versus gpt-audio was for the voices.
- **Synthesis, with Lyria only as a reference for the music-composer** (option 3): it would keep every guarantee of code, but closing that gap with Karplus-Strong and additive synthesis is open-ended work, and the result would still sound synthesised.
- **Lyria for the menu only, for good** (option 1 as a final state): the least work, but the Arena loops are what players hear longest, so leaving them synthesised would leave most of the gap. Menu first is the order, not the end state.
- **A dedicated music service (Suno, Udio, ElevenLabs Music) directly**: a second account, key and bill, and per-service terms. Several of these have had disputed licences over their training data. OpenRouter keeps one key and one bill, and its model can change without a new pipeline. The same reasoning as ADR 0017 and 0018.
- **Clip for short pieces and sketches** (the first version of this decision): cheaper, but 30 s holds no loop of useful length, and a one-shot cut from a song's real ending sounds finished where a clip has to be faded.
- **Committing only the cut loop, not the song**: smaller, but every recut would need a new song, which would be a different song.
- **A second song for every Sudden death**: the brief can ask for more intensity, but the two songs would differ in tempo, timbre and mix, so the crossfade would sound like a change of track, not a lift.
- **Regenerating on demand instead of caching**: rejected, as for images (ADR 0018). Music models are not deterministic across versions even with a seed.
- **Pitch-correcting any take to D**: shifts over a semitone or two audibly change the instruments' timbre and the tempo feel. Asking again with a new seed is cheap ($0.04-0.08), so it comes first.
