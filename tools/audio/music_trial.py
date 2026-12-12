#!/usr/bin/env python3
"""A one-off trial of AI music through OpenRouter (Google Lyria 3) against the
synthesised soundtrack (tools/audio/make_music.py). Not shipped: docs/audio.md says all
music is synthesised; this trial is to hear whether changing that is worth it, as moving
the voices from macOS say to gpt-audio was (ADR 0017).

    python3 tools/audio/music_trial.py fetch      # every JOB not cached yet (~$0.04 a clip, $0.08 a song)
    python3 tools/audio/music_trial.py analyse    # analysis.json: length, loudness, pentatonic share, seam
    python3 tools/audio/music_trial.py page       # review/decision.html, every clip embedded

Everything goes in art/trials/music_lyria/ (Godot ignores art/) with manifest.json: model,
prompt, seed, generation id, cost and date per clip. Cached: a clip whose file exists is not
asked for again. Key: OPENROUTER_API_KEY (ADR 0017; tools/openrouter_env.py when present), never printed.
"""
from __future__ import annotations

import base64
import datetime
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))


def api_key() -> str:
    """The OpenRouter key: tools/openrouter_env.py where it exists, else OPENROUTER_API_KEY."""
    try:
        import openrouter_env  # noqa: PLC0415
        return openrouter_env.api_key()
    except ImportError:
        key = os.environ.get("OPENROUTER_API_KEY", "")
        if not key:
            sys.exit("set OPENROUTER_API_KEY (ADR 0017)")
        return key

OUT = ROOT / "art" / "trials" / "music_lyria"
MUSIC = ROOT / "assets" / "audio" / "music"
URL = "https://openrouter.ai/api/v1/chat/completions"
CLIP = "google/lyria-3-clip-preview"
PRO = "google/lyria-3-pro-preview"

STYLE = (
    "Instrumental only, no vocals, no singing, no spoken words. Soundtrack for a light-hearted, fast "
    "online brawler in which cartoon animals fight with clubs in a Chinese martial-arts setting. "
    "Traditional Chinese instruments, played by a small virtuoso ensemble, crisply recorded and mixed "
    "like a modern game soundtrack. Strictly D minor pentatonic (D F G A C), no other notes."
)
MOTIF = (
    "The main motif, 'the Tiger call', two bars of 4/4: D5 (half beat), F5 (half), G5 (one beat), "
    "A5 (half), C6 (half), A5 (one) | G5 (half), F5 (half), D5 (two beats): a rising call and a "
    "falling answer."
)

# The three synthesised tracks the trial is set against, each with its brief from docs/audio.md.
TRACKS: dict[str, dict] = {
    "title": {
        "label": "Main menu theme (title.ogg)",
        "brief": (f"{STYLE}\n\nThe main menu theme. Heroic and bright, 100 BPM, D minor pentatonic (yu mode). "
                  "Erhu and dizi in octaves state the main motif over a marching dagu and tanggu drum "
                  "pattern, a pipa 8th-note ostinato, a bouncy ruan bass and soft strings; a big Chinese "
                  "gong on the first downbeat; a guzheng and dizi call-and-response in the middle section. "
                  f"{MOTIF} Open with the motif exactly, then answer it a step lower."),
    },
    "dojo": {
        "label": "Dojo arena loop (dojo.ogg)",
        "brief": (f"{STYLE}\n\nBackground music for fighting in a training dojo. Disciplined and driving, 108 BPM. "
                  "A tight dagu and tanggu drum pattern with rim-clicks in 8ths and a wooden fish (muyu); a "
                  "crisp pipa lead with tremolo at phrase ends, the erhu answering each phrase; unison "
                  "stabs and drum rolls in a drill break. Steady energy throughout (it loops under "
                  f"gameplay), no intro build or fade-out. {MOTIF} The pipa plays it with repeated 8th notes."),
    },
    "zen_garden": {
        "label": "Zen Garden arena loop (zen_garden.ogg)",
        "brief": (f"{STYLE} Here centre it on F (F G A C D, the gong mode).\n\nBackground music for fighting "
                  "in a zen garden. Calm and sparse, 72 BPM: rolling guzheng arpeggios and glissandi, a "
                  "soft xiao flute, guzheng solo with pressed bends and tremolo, a singing bowl now and "
                  "then, a soft tanggu heartbeat, the odd wooden fish, wind in pine trees. Steady throughout "
                  "(it loops under gameplay), no build or fade-out. The guzheng plays the motif moved to F: "
                  "F5 G5 A5 C6 D6 C6 | A5 G5 F5."),
    },
}

# name: (track, model, seed). Two seeds of the 30 s clip and one full song per track.
JOBS: dict[str, tuple[str, str, int]] = {
    f"{t}_{tag}": (t, model, seed)
    for t in TRACKS
    for tag, model, seed in (("clip_a", CLIP, 1101), ("clip_b", CLIP, 2202), ("pro", PRO, 3303))
}


def load() -> dict:
    p = OUT / "manifest.json"
    return json.loads(p.read_text()) if p.exists() else {"trial": __doc__.splitlines()[0], "clips": {}}


def save(m: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "manifest.json").write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n")


def request(model: str, prompt: str, seed: int) -> tuple[bytes, dict]:
    body = {"model": model, "modalities": ["text", "audio"], "stream": True, "seed": seed,
            "messages": [{"role": "user", "content": prompt}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(), headers={
        "Authorization": f"Bearer {api_key()}", "Content-Type": "application/json"})
    audio, text, meta = bytearray(), [], {}
    with urllib.request.urlopen(req, timeout=600) as r:
        for raw in r:
            line = raw.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]":
                continue
            j = json.loads(line[6:])
            if "error" in j:
                raise ValueError(json.dumps(j["error"])[:300])
            meta["generation_id"] = j.get("id")
            if j.get("usage"):
                meta["cost_usd"] = j["usage"].get("cost")
            for ch in j.get("choices", []):
                d = ch.get("delta") or {}
                if (d.get("audio") or {}).get("data"):
                    audio += base64.b64decode(d["audio"]["data"])
                if d.get("content"):
                    text.append(d["content"])
    meta["text"] = "".join(text).strip()
    return bytes(audio), meta


def fetch() -> None:
    m = load()
    for name, (track, model, seed) in JOBS.items():
        if (OUT / f"{name}.mp3").exists():
            continue
        prompt = TRACKS[track]["brief"]
        try:
            data, meta = request(model, prompt, seed)
        except (OSError, ValueError) as e:
            err = e.read().decode()[:300] if isinstance(e, urllib.error.HTTPError) else str(e)
            print(f"{name}: failed: {err}")
            m["clips"][name] = {"track": track, "model": model, "seed": seed, "status": "failed", "error": err,
                                "date": datetime.date.today().isoformat()}
            save(m)
            continue
        if not data:
            print(f"{name}: no audio ({meta.get('text')!r})")
            continue
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / f"{name}.mp3").write_bytes(data)
        m["clips"][name] = {"track": track, "model": model, "seed": seed, "prompt": prompt, "file": f"{name}.mp3",
                            "status": "ok", "date": datetime.date.today().isoformat(), **meta}
        save(m)
        print(f"{name}: {len(data) // 1024} KB, ${meta.get('cost_usd')}")


def decode(path: Path) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2", "-ar", "44100", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2)


def lufs(path: Path) -> float:
    err = subprocess.run(["ffmpeg", "-nostats", "-i", str(path), "-af", "ebur128", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    tail = err[err.rfind("Summary:"):]
    return float(tail.split("I:")[1].split("LUFS")[0])


PENTA = {2, 5, 7, 9, 0}  # D F G A C as pitch classes (C = 0)


def pentatonic_share(x: np.ndarray, sr: int = 44100) -> float:
    """Share of tonal energy (110 Hz to 2 kHz, spectral peaks) on D F G A C."""
    mono = x.mean(axis=1)
    n = 8192
    hann = np.hanning(n)
    freqs = np.fft.rfftfreq(n, 1 / sr)
    band = (freqs > 110) & (freqs < 2000)
    pc = 12 * np.log2(freqs[band] / 261.6256)
    bins = np.mod(np.round(pc), 12).astype(int)
    chroma = np.zeros(12)
    for i in range(0, len(mono) - n, n // 2):
        s = np.abs(np.fft.rfft(mono[i:i + n] * hann))[band]
        peaks = (s > np.roll(s, 1)) & (s > np.roll(s, -1)) & (s > s.max() * 0.05)
        np.add.at(chroma, bins[peaks], s[peaks] ** 2)
    return float(sum(chroma[p] for p in PENTA) / max(chroma.sum(), 1e-9))


def seam(x: np.ndarray, sr: int = 44100) -> dict:
    """How the end meets the start when looped: level of the last and first 0.25 s (dBFS RMS)."""
    w = sr // 4
    db = lambda a: float(20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-9))
    return {"end_db": round(db(x[-w:]), 1), "start_db": round(db(x[:w]), 1), "body_db": round(db(x), 1)}


NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]


def chroma(x: np.ndarray, sr: int = 44100) -> np.ndarray:
    """Share of tonal energy per pitch class (C = 0), from spectral peaks 110 Hz to 2 kHz."""
    mono = x.mean(axis=1)
    n = 8192
    hann = np.hanning(n)
    freqs = np.fft.rfftfreq(n, 1 / sr)
    band = (freqs > 110) & (freqs < 2000)
    bins = np.mod(np.round(12 * np.log2(freqs[band] / 261.6256)), 12).astype(int)
    c = np.zeros(12)
    for i in range(0, len(mono) - n, n // 2):
        s = np.abs(np.fft.rfft(mono[i:i + n] * hann))[band]
        peaks = (s > np.roll(s, 1)) & (s > np.roll(s, -1)) & (s > s.max() * 0.05)
        np.add.at(c, bins[peaks], s[peaks] ** 2)
    return c / max(c.sum(), 1e-9)


def best_key(c: np.ndarray) -> tuple[str, float]:
    """The minor-pentatonic root that holds most of the energy, and that share."""
    share = lambda t: sum(c[(q + t) % 12] for q in PENTA)
    t = max(range(12), key=share)
    return NOTE_NAMES[(2 + t) % 12], round(float(share(t)), 3)


def analyse() -> None:
    files = {f"current_{t}": MUSIC / f"{t}.ogg" for t in TRACKS}
    files |= {n: OUT / f"{n}.mp3" for n in JOBS if (OUT / f"{n}.mp3").exists()}
    res = {}
    for name, path in files.items():
        x = decode(path)
        root, share = best_key(chroma(x))
        res[name] = {"seconds": round(len(x) / 44100, 1), "lufs": round(lufs(path), 1),
                     "pentatonic_share": round(pentatonic_share(x), 3), "best_minor_pentatonic": root,
                     "best_share": share, **seam(x)}
        print(name, res[name])
    (OUT / "analysis.json").write_text(json.dumps(res, indent=1) + "\n")


def mp3_b64(path: Path, semitones: int = 0) -> str:
    """The file as a 128 kbps MP3 data URI, optionally shifted by whole semitones (tempo kept)."""
    af = []
    if semitones:
        r = 2 ** (semitones / 12)
        af = ["-af", f"asetrate={44100 * r:.0f},aresample=44100,atempo={1 / r:.6f}"]
    data = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), *af, "-ar", "44100", "-ac", "2", "-b:a", "128k",
                           "-f", "mp3", "-"], capture_output=True, check=True).stdout
    return "data:audio/mpeg;base64," + base64.b64encode(data).decode()


def page() -> None:
    import html
    a = json.loads((OUT / "analysis.json").read_text())
    m = load()
    cost = sum(c.get("cost_usd") or 0 for c in m["clips"].values())
    shift_to_d = {"C#": 1, "Eb": -1, "C": 2, "E": -2}
    sections = []
    for t, info in TRACKS.items():
        rows = []
        players = [("Today: synthesised", f"current_{t}", MUSIC / f"{t}.ogg", "make_music.py, numpy, no samples")]
        players += [(f"Lyria 3 Clip, seed {JOBS[f'{t}_{k}'][2]}", f"{t}_{k}", OUT / f"{t}_{k}.mp3", "30 s, $0.04")
                    for k in ("clip_a", "clip_b")]
        players += [("Lyria 3 Pro, full song", f"{t}_pro", OUT / f"{t}_pro.mp3", "$0.08")]
        for label, key, path, note in players:
            r = a[key]
            key_ok = r["best_minor_pentatonic"] == "D"
            shift = shift_to_d.get(r["best_minor_pentatonic"], 0)
            extra = ""
            if not key_ok and shift:
                extra = (f'<div class="shift">Pitched {"+" if shift > 0 else ""}{shift} semitone to D (tempo kept), '
                         f'as it would ship:<audio controls loop preload="none" src="{mp3_b64(path, shift)}"></audio></div>')
            loop = ("seamless by construction" if key.startswith("current") else
                    "fades to silence" if r["end_db"] < -40 else f"ends at {r['end_db']} dB, starts at {r['start_db']} dB: a jump")
            rows.append(f"""
<div class="card{' cur' if key.startswith('current') else ''}">
 <div class="head"><b>{label}</b><span>{note}</span></div>
 <audio controls loop preload="none" src="{mp3_b64(path)}"></audio>{extra}
 <table><tr><td>Length</td><td>{r['seconds']} s</td></tr>
 <tr><td>Key (best minor pentatonic)</td><td class="{'ok' if key_ok else 'bad'}">{r['best_minor_pentatonic']} ({r['best_share']:.0%} of tonal energy){'' if key_ok else ' — the sound effects are in D'}</td></tr>
 <tr><td>Loudness</td><td>{r['lufs']} LUFS (game masters to -14)</td></tr>
 <tr><td>Loop seam</td><td class="{'ok' if key.startswith('current') else 'bad'}">{loop}</td></tr></table>
</div>""")
        sections.append(f"""<section><h2>{html.escape(info['label'])}</h2>
<details><summary>Brief sent to Lyria</summary><pre>{html.escape(info['brief'])}</pre></details>
<div class="grid">{''.join(rows)}</div></section>""")
    doc = f"""<!doctype html><html><head><meta charset="utf-8"><title>Music trial: synthesis vs Lyria 3</title>
<style>
body{{font:15px/1.5 -apple-system,system-ui,sans-serif;background:#f6f1e6;color:#2b2420;max-width:1180px;margin:0 auto;padding:28px}}
h1{{font-size:26px;margin:0 0 4px}} h2{{margin:36px 0 8px;border-bottom:2px solid #b0302a;padding-bottom:4px}}
.lede{{color:#6b5d52}} .rec{{background:#fff;border-left:5px solid #b0302a;padding:14px 18px;margin:18px 0;border-radius:4px}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:14px}}
.card{{background:#fff;border-radius:8px;padding:12px;box-shadow:0 1px 3px #0002}} .card.cur{{outline:2px solid #2b2420}}
.head{{display:flex;justify-content:space-between;gap:8px;margin-bottom:6px}} .head span{{color:#8a7b6e;font-size:13px}}
audio{{width:100%}} table{{font-size:13px;margin-top:6px;border-collapse:collapse;width:100%}} td{{padding:2px 4px;vertical-align:top}}
td:first-child{{color:#8a7b6e;width:42%}} .ok{{color:#2f7d32}} .bad{{color:#b0302a}}
.shift{{font-size:13px;margin-top:6px;color:#6b5d52}} pre{{white-space:pre-wrap;background:#fff;padding:10px;font-size:12.5px}}
ol li{{margin:6px 0}} .opt{{background:#fff;border-radius:8px;padding:6px 18px}} code{{background:#eee3cf;padding:1px 4px;border-radius:3px}}
</style></head><body>
<h1>Music: synthesis vs. Lyria 3 through OpenRouter</h1>
<div class="lede">Trial, {datetime.date.today().isoformat()} · 9 generations, ${cost:.2f} · same OpenRouter key and bill as the voices (ADR 0017) ·
script <code>tools/audio/music_trial.py</code> · clips in <code>art/trials/music_lyria/</code>. Nothing shipped.</div>

<div class="rec"><b>How to judge:</b> listen with headphones, the synthesised track first, then the Lyria ones, as you did for <code>say</code> vs gpt-audio.
Every player loops, so you also hear each file's seam. I can measure key, loudness and seams but cannot hear quality, so the main call (is Lyria clearly better?) is yours.
<br><br><b>Recommendation, if Lyria wins by ear:</b> option 1. Move the menu music (title, Room, victory) to Lyria first. That's the least engineering for the most player exposure. Arena loops follow only once a loop-cutter is proven, because the game needs seamless, bar-exact loops and Sudden death layers in lockstep.</div>

<h2>What the measurements say</h2>
<ul>
<li><b>Key.</b> All the sound effects are tuned to D minor pentatonic. 4 of the 6 clips came back in D. The other two clips are off: title A is in A, Zen Garden A in B. The full songs were all off: title and Dojo in C♯, a semitone low (shifted versions below), and Zen Garden in A♭, too far to shift, so it needs a reroll.</li>
<li><b>Loops.</b> Today's tracks loop seamlessly by construction, and each Arena's Sudden death layer is the same length on the same bar grid. Lyria gives clips with a start and an end, and songs with an intro and a fade-out. Shipping one as a loop means cutting it on bar lines and crossfading. A matching Sudden death layer can't be generated in lockstep, so it would become a second, more intense version crossfaded in, not layered.</li>
<li><b>Motif.</b> The brief spelled out the Tiger call note by note. Whether Lyria actually plays it is something only your ear can tell. If it doesn't, the game loses its shared theme across tracks.</li>
<li><b>Loudness.</b> Lyria comes out at about -11 to -12 LUFS. That's easily normalised to the game's -14.</li>
<li><b>Not checked yet.</b> Lyria's output licence (Google's Gemini API terms, the same family as Nano Banana's, which allow commercial use; Lyria output carries a SynthID watermark), and the credits and itch.io AI-audio disclosure would need a music line.</li>
</ul>

<h2>Options</h2>
<div class="opt"><ol>
<li><b>Lyria for the menu music (Recommended if it wins by ear).</b> Title, Room and victory from Lyria Pro with a fixed seed, cached and committed like the voice takes. Pitch-correct to D, normalise to -14 LUFS, cut a long loop with a crossfade. Arena music stays synthesised for now. Needs a new ADR (music through OpenRouter) next to ADR 0017.</li>
<li><b>Lyria for everything.</b> Arena loops too, which needs a bar-exact loop cutter and turns each Sudden death layer into a crossfaded intense version. The most improvement, if the loops hold up, and the most work.</li>
<li><b>Keep synthesis, use Lyria as a reference.</b> The music-composer agent studies the Lyria takes (arrangement, phrasing, mix) and improves <code>make_music.py</code>. Everything stays in code.</li>
<li><b>Keep things as they are.</b> If the synthesised tracks hold up by ear.</li>
</ol></div>
{''.join(sections)}
</body></html>"""
    out = OUT / "review" / "decision.html"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(doc)
    print(f"{out.relative_to(ROOT)}: {out.stat().st_size // 1024} KB")


if __name__ == "__main__":
    stage = sys.argv[1] if len(sys.argv) > 1 else ""
    if stage == "fetch":
        fetch()
    elif stage == "analyse":
        analyse()
    elif stage == "page":
        page()
    else:
        sys.exit(__doc__)
