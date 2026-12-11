# All voice acting goes through OpenRouter

Leaping Tiger's spoken lines (the referee's "Hajime!" and every LAO-9000 Speech and Taunt) were first read by macOS `say`, whose voices are licensed for personal, non-commercial use only, so they could not ship. They were re-voiced with OpenAI gpt-audio through OpenRouter, with each take cached and committed (see `docs/audio.md`, Speech engine). The fighters' own vocal sounds (Signature calls, Ring-out cries, grunts) are still pure numpy synthesis. This records where voices come from from now on.

## The decision

- **Every new or redone voice is generated through OpenRouter**: spoken lines by any character, new characters (a new Boss, a new referee call, an announcer), and the fighters' vocal sounds (calls, cries, grunts, laughs) whenever one is added or redone. Today the model is `openai/gpt-audio`; another audio model on OpenRouter may replace it if it reads or performs better, with its licence checked the same way.
- **One pipeline**: `tools/audio/make_voice.py` asks for each take once, keeps the dry take and its manifest entry in `tools/audio/voice_takes/`, and shapes it in numpy (pitch, formants, layers, reverb, levels). Renders read the cache, so they need no network and no key, and the take, the manifest and the rendered WAV are committed together.
- **One key**: one OpenRouter key for every generator script, found by `tools/openrouter_env.py`. The standard place is `OPENROUTER_API_KEY=` in `.env` at the repo root, which is git-ignored (copy `.env.example`); an `OPENROUTER_API_KEY` already in the environment wins over it. The macOS keychain item `openrouter-leaping-tiger-voice`, where the key first lived, is only a fallback now and prints a deprecation note. The key is never printed, logged or committed.
- **No other voice source**: no macOS `say` or other local text-to-speech, no other speech service used directly, no voice samples or recordings downloaded.
- **What stays numpy**: non-vocal move sounds layered under a voice (a stomp, a splash, wing flaps, a staff whoosh), and the fighter sounds already in the game until someone redoes them. A creature voice that the model cannot perform convincingly may be synthesised in numpy instead, but only after trying it through OpenRouter, and the reason goes in `docs/audio.md`.
- **Disclosure**: players are told the voices are AI-generated (credits, itch.io page text, `docs/audio.md`); a new kind of AI-voiced sound extends that line.

## Considered Options

- **Keep fighter sounds pure numpy for good**: free and fully reproducible, but formant-filtered buzz only goes so far for a character's voice; acted takes give each animal more personality for a fraction of a cent each.
- **A dedicated voice service (ElevenLabs and similar) directly**: a second account, key and bill, and output terms to check per service. OpenRouter keeps one key, one bill and one request format, and lets the model change without changing the pipeline.
- **Local open text-to-speech models**: no cost per take, but each model's voice licence must be checked, quality varies, and every machine that fetches a take needs the model installed.
- **The key only in the macOS keychain** (how it started): safe, but Mac-only, and every command needed a `security find-generic-password` prefix. A git-ignored `.env` at the repo root works on any system and in any shell, and is what most tools expect; the keychain stays as a fallback so nothing breaks for whoever still keeps the key there.
