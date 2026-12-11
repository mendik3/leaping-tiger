# All voice acting goes through OpenRouter

Leaping Tiger's spoken lines (the referee's "Hajime!" and every LAO-9000 Speech and Taunt) were first read by macOS `say`, whose voices are licensed for personal, non-commercial use only, so they could not ship. They were re-voiced with OpenAI gpt-audio through OpenRouter, with each take cached and committed (see `docs/audio.md`, Speech engine). The fighters' own vocal sounds (Signature calls, Ring-out cries, grunts) are still pure numpy synthesis. This records where voices come from from now on.

## The decision

- **Every new or redone voice is generated through OpenRouter**: spoken lines by any character, new characters (a new Boss, a new referee call, an announcer), and the fighters' vocal sounds (calls, cries, grunts, laughs) whenever one is added or redone. Today the model is `openai/gpt-audio`; another audio model on OpenRouter may replace it if it reads or performs better, with its licence checked the same way.
- **One pipeline**: `tools/audio/make_voice.py` asks for each take once, keeps the dry take and its manifest entry in `tools/audio/voice_takes/`, and shapes it in numpy (pitch, formants, layers, reverb, levels). Renders read the cache, so they need no network and no key, and the take, the manifest and the rendered WAV are committed together.
- **A judge may pick the take**: `make_voice.py --takes N` asks for N takes and lets an audio-input model on OpenRouter (today `google/gemini-3.5-flash`) score them against the brief and flag a creature sound read as a word; only the winner is cached and committed, and its manifest entry records the judge, the scores and the rejected takes' hashes. Creature sounds always go through the judge. It is opt-in for spoken lines (N defaults to 1), and it chooses among takes, it does not replace checking the shaped clip (see `docs/audio.md`, Speech engine).
- **One key**: the OpenRouter key in the macOS keychain item `openrouter-leaping-tiger-voice`, passed only through `OPENROUTER_API_KEY`.
- **No other voice source**: no macOS `say` or other local text-to-speech, no other speech service used directly, no voice samples or recordings downloaded.
- **What stays numpy**: non-vocal move sounds layered under a voice (a stomp, a splash, wing flaps, a staff whoosh), and the fighter sounds already in the game until someone redoes them. A creature voice that the model cannot perform convincingly may be synthesised in numpy instead, but only after trying it through OpenRouter, and the reason goes in `docs/audio.md`.
- **Disclosure**: players are told the voices are AI-generated (credits, itch.io page text, `docs/audio.md`); a new kind of AI-voiced sound extends that line.

## Considered Options

- **Keep fighter sounds pure numpy for good**: free and fully reproducible, but formant-filtered buzz only goes so far for a character's voice; acted takes give each animal more personality for a fraction of a cent each.
- **A dedicated voice service (ElevenLabs and similar) directly**: a second account, key and bill, and output terms to check per service. OpenRouter keeps one key, one bill and one request format, and lets the model change without changing the pipeline.
- **Local open text-to-speech models**: no cost per take, but each model's voice licence must be checked, quality varies, and every machine that fetches a take needs the model installed.
