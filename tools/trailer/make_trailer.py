#!/usr/bin/env python3
"""Cut the gameplay trailer from recorded shots and cards, score it and mix it.

    python3 tools/trailer/make_trailer.py [--record] [--no-narration] <work_dir> <out.mp4> [--sheet sheet.png]

--record first records every shot and card with Movie Maker
(tools/trailer/record.sh, needs a window); without it the AVIs and logs already
in <work_dir> are used. Each shot's log gives the frames of its events (a
Signature starting, a hit, a Parry, the splat landing on the glass), so the
cuts are placed on those moments, not on guessed times.

The edit runs on a 150 BPM grid: every segment is a whole number of beats, so
the music (tools/audio/make_trailer_music.py, composed from this same plan)
hits on every cut: a big drum and a crash on each "NEW CHALLENGER!" card, a
cymbal on each Parry, the great gong on the title card. The game's own sounds
from the recordings (hits, parries, combos, the splat) are mixed in under the
music, and each fighter's own pick call plays as its card's name slams in.

The Narrator's lines (assets/audio/voice/narrator_*.wav, rendered from cached
gpt-audio takes by tools/audio/make_voice.py, so no network or key here) are
placed on the edit (NARRATION) with the music ducked under each; the script
prints each line's span against the big hits near it (cards, the big Smash,
the title, any "Hajime!" in a shot) and its level over the bed.
--no-narration cuts the trailer without them.

Needs ffmpeg (FFMPEG, default /opt/homebrew/bin/ffmpeg) and numpy.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "audio"))
import make_trailer_music as music  # noqa: E402

FFMPEG = os.environ.get("FFMPEG", "/opt/homebrew/bin/ffmpeg")
FPS = 60
BPM = 150
SPB = 60.0 / BPM
SR = 48000
CHALLENGERS = ["panda", "tiger", "monkey", "crane", "kangaroo", "rabbit", "frog", "duck"]
FIRST_ID = 2  # TrailerDirector: fighter i has id FIRST_ID + i

# The edit: (music section kind, source, anchor, seconds before it, beats).
# anchor: (event, fighter index or None) from the shot's log, or a time in seconds.
ACTIONS = {
    "panda": (("sig", 0), 0.12, 6), "tiger": (("sig", 0), 0.1, 6), "monkey": (("sig", 0), 0.1, 6),
    "crane": (("sig", 0), 0.1, 6), "kangaroo": (("sig", 0), 0.12, 5), "rabbit": (("sig", 0), 0.05, 6),
    "frog": (("sig", 0), 0.1, 5), "duck": (("hit", 0), 0.45, 8),
}


# The Narrator: (clip, the section it starts in: kind and which one of that kind, seconds
# after that section starts). Each line's room ("time" in make_voice.py's NARRATION)
# runs from here to the next line or big hit: the valley line in the cold open after
# its first drum, the sumo line over the roll into the montage (done before the first
# card's drum), the Combo/Parry line over the Combos, the Smash line from the end of
# the Recovery shot over the corner splat (done before the big Smash's drum), and the
# game's name on the title card after its "da-da-DUM".
NARRATION = [
    ("narrator_valley", "open", 0, 0.30),
    ("narrator_sumo", "open", 0, 2.45),
    ("narrator_combo", "combo", 0, 0.15),
    ("narrator_smash", "splat", 0, -0.60),
    ("narrator_title", "title", 0, 3.15),
]
NARRATION_GAIN = 0.9    # the voice in the mix (its clips peak at -1 dBFS)
DUCK_MUSIC_DB = -11.0   # the music under a line
DUCK_SFX_DB = -5.0      # the game's own sounds under a line
DUCK_ATTACK = 0.12      # the dip starts this long before the first word
DUCK_RELEASE = 0.45     # and comes back up over this after the last
HAJIME_LEN = 3.0        # a "fight" or "gong_kickoff" in a shot plays round_hajime (3 s)


def edit() -> list[tuple]:
    e = [("open", "shot_open", ("sig", 0), 0.12, 8),
         ("montage", "shot_m_bear", ("sig", 0), 0.1, 3),
         ("montage", "shot_m_elephant", ("sig", 0), 0.05, 3)]
    for a in CHALLENGERS:
        anchor, pre, beats = ACTIONS[a]
        e.append(("card", "card_" + a, 0.0, 0.0, 5))
        e.append(("action", "shot_a_" + a, anchor, pre, beats))
    e += [("combo", "shot_c_rabbit", ("hit", 1), 0.25, 4),
          ("combo", "shot_c_mouse", ("hit", 1), 0.25, 4),
          ("combo", "shot_c_panda", ("hit", 1), 0.25, 4),
          ("parry", "shot_p_panda", ("parry", None), 0.6, 4),
          ("parry", "shot_p_rabbit", ("parry", None), 0.55, 3),
          ("parry", "shot_p_monkey", ("parry", None), 0.55, 3),
          ("flash", "shot_flash_cut", ("flash_cut", 0), 0.9, 5),
          ("flash", "shot_recovery", ("hit", 0), 0.3, 5),
          ("splat", "shot_splat_corner", ("hit", 1), 0.35, 7),
          ("splat_big", "shot_splat_center", ("sig", 0), 0.1, 13),
          ("title", "card_title", 0.0, 0.0, 18)]
    return e


def read_log(path: Path) -> list[tuple[int, str, dict]]:
    out = []
    if not path.exists():
        return out
    for line in path.read_text().splitlines():
        m = re.match(r"frame=(\d+) t=[\d.]+ (\w+) (.*)$", line)
        if m:
            out.append((int(m.group(1)), m.group(2), json.loads(m.group(3))))
    return out


def find(log, event: str, who) -> int | None:
    for frame, kind, ev in log:
        if kind == "cue" and ev.get("t") == event:
            return frame
        if kind != "ev" or ev.get("t") != event:
            continue
        if who is None:
            return frame
        fid = FIRST_ID + who
        if int(ev.get("to", ev.get("id", -1))) == fid or (event in ("sig", "flash_cut") and int(ev.get("id", -1)) == fid):
            return frame
    return None


def frames_of(avi: Path) -> int:
    r = subprocess.run([FFMPEG.replace("ffmpeg", "ffprobe"), "-v", "error", "-count_packets", "-select_streams", "v",
                        "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", str(avi)],
                       capture_output=True, text=True, check=True)
    return int(r.stdout.strip())


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    x = x.reshape(-1, ch)
    if ch == 1:
        x = np.repeat(x, 2, axis=1)
    if sr != SR:
        n = int(len(x) * SR / sr)
        src = np.linspace(0, len(x) - 1, n)
        x = np.stack([np.interp(src, np.arange(len(x)), x[:, c]) for c in range(2)], axis=1)
    return x


def big_hits(segs: list[dict], accents: list[dict]) -> list[tuple[float, float, str]]:
    """The moments a line must not talk over, (start s, end s, what): the music's big
    hits (make_trailer_music.compose) and pick calls, and any "Hajime!" in a shot."""
    hits = []
    for s in segs:
        t0 = s["start_beat"] * SPB
        if s["kind"] == "card":
            hits.append((t0, t0 + 0.15, f"{s['src']} drum and crash"))
            call = ROOT / "assets/audio/sfx" / f"pick_{s['src'][5:]}.wav"
            if call.exists():
                with wave.open(str(call), "rb") as w:
                    hits.append((t0 + 0.22, t0 + 0.22 + w.getnframes() / w.getframerate(), f"pick_{s['src'][5:]} call"))
        elif s["kind"] in ("open", "splat_big"):
            hits.append((t0, t0 + 0.15, f"{s['kind']} drum"))
        elif s["kind"] == "title":
            hits.append((t0, t0 + 0.5, "title gong and claws"))
            hits += [(t0 + b * SPB, t0 + b * SPB + 0.15, "title da-da-DUM") for b in (6.0, 6.5, 7.0)]
        for frame, kind, ev in s["log"]:
            t = t0 + frame / FPS - s["in"]
            if kind == "ev" and ev.get("t") in ("fight", "gong_kickoff") and t0 <= t < t0 + s["beats"] * SPB:
                hits.append((t, t + HAJIME_LEN, f"Hajime! in {s['src']}"))
    for a in accents:
        if a["kind"] in ("parry", "splat", "smash_big"):
            hits.append((a["t"], a["t"] + 0.15, f"{a['kind']} accent"))
    return sorted(hits)


def narration(segs: list[dict], n_out: int) -> tuple[np.ndarray, list[tuple[str, float, float]]]:
    """The Narrator's lines on the timeline, and each line's (clip, first word s, last word s).
    A clip is its words, then make_voice.NARRATOR_TAIL of hall; a line whose words run
    past its "time" (make_voice.NARRATION) is named."""
    import make_voice as mv  # noqa: E402  (tools/audio is on the path; reads no takes until a render)
    times = {ln["name"]: ln["time"] for ln in mv.NARRATION}
    track = np.zeros((n_out, 2))
    spans = []
    for clip, kind, nth, offset in NARRATION:
        path = ROOT / "assets/audio/voice" / f"{clip}.wav"
        if not path.exists():
            raise SystemExit(f"{path.relative_to(ROOT)} missing: run tools/audio/make_voice.py narrator")
        sec = [s for s in segs if s["kind"] == kind][nth]
        at = sec["start_beat"] * SPB + offset
        x = read_wav(path)
        o = int(round(at * SR))
        track[o:o + len(x)] += x[: max(0, n_out - o)]
        words = len(x) / SR - mv.NARRATOR_TAIL
        if words > times[clip] + 1e-6:
            print(f"  {clip}: its words last {words:.2f} s, over its time {times[clip]:.2f} s")
        spans.append((clip, at, at + words))
    return track, spans


def duck(spans: list[tuple[str, float, float]], n_out: int, db: float) -> np.ndarray:
    """A gain curve: down by db from DUCK_ATTACK before each line's first word to
    its last, eased in and out (raised cosine), back up over DUCK_RELEASE."""
    t = np.arange(n_out) / SR
    depth = np.zeros(n_out)
    for _, a, b in spans:
        up = np.clip((t - (a - DUCK_ATTACK)) / DUCK_ATTACK, 0, 1)
        down = np.clip(1 - (t - b) / DUCK_RELEASE, 0, 1)
        depth = np.maximum(depth, np.minimum(0.5 - 0.5 * np.cos(np.pi * up), 0.5 - 0.5 * np.cos(np.pi * down)))
    return (10 ** (db * depth / 20))[:, None]


def narration_report(spans: list[tuple[str, float, float]], hits: list[tuple[float, float, str]],
                     voice: np.ndarray, bed: np.ndarray, mix: np.ndarray) -> None:
    print(f"\nnarration: music ducked {DUCK_MUSIC_DB:.0f} dB, game sounds {DUCK_SFX_DB:.0f} dB under each line")
    print(f"{'clip':<17}{'from s':>8}{'to s':>8}{'voice dB':>9}{'bed dB':>8}{'over':>6}  big hits under the words")
    for clip, a, b in spans:
        i, j = int(a * SR), int(b * SR)
        v = 20 * np.log10(np.sqrt(np.mean(voice[i:j] ** 2)) + 1e-12)
        d = 20 * np.log10(np.sqrt(np.mean(bed[i:j] ** 2)) + 1e-12)
        under = [f"{w} at {h0:.2f}" for h0, h1, w in hits if h0 < b and h1 > a]
        print(f"{clip:<17}{a:>8.2f}{b:>8.2f}{v:>9.1f}{d:>8.1f}{v - d:>6.1f}  {', '.join(under) or 'clear'}")
    for (c1, _, b1), (c2, a2, _) in zip(spans, spans[1:]):
        if a2 < b1:
            print(f"  {c1} runs into {c2} by {b1 - a2:.2f} s")
    peak = np.max(np.abs(mix))
    print(f"mix: peak {20 * np.log10(peak):.1f} dBFS, {int(np.sum(np.abs(mix) >= 1.0))} clipped samples, "
          f"rms {20 * np.log10(np.sqrt(np.mean(mix ** 2))):.1f} dBFS")


def record(work: Path) -> None:
    shots = sorted({s for _, s, *_ in edit() if s.startswith("shot_")})
    cards = sorted({s for _, s, *_ in edit() if s.startswith("card_")})
    for s in shots:
        subprocess.run([str(ROOT / "tools/trailer/record.sh"), "shot", s[5:], str(work)], check=True)
    for c in cards:
        subprocess.run([str(ROOT / "tools/trailer/record.sh"), "card", c[5:], str(work)], check=True)


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        print(__doc__)
        sys.exit(2)
    work, out = Path(args[0]), Path(args[1])
    sheet = None
    if "--sheet" in sys.argv:
        sheet = Path(sys.argv[sys.argv.index("--sheet") + 1])
        args = [a for a in args if a != str(sheet)]
    if "--record" in sys.argv:
        record(work)

    # --- Place every segment on the beat grid.
    segs = []
    beat = 0
    for kind, src, anchor, pre, beats in edit():
        avi = work / f"{src}.avi"
        log = read_log(work / f"{src}.log")
        if isinstance(anchor, tuple):
            f = find(log, anchor[0], anchor[1])
            if f is None:
                raise SystemExit(f"{src}: no {anchor} in its log")
            t_in = max(0.0, f / FPS - pre)
        else:
            t_in = float(anchor)
        segs.append({"kind": kind, "src": src, "avi": avi, "log": log, "in": t_in,
                     "start_beat": beat, "beats": beats, "frames": int(round(beats * SPB * FPS))})
        beat += beats
    total_beats = beat
    length = total_beats * SPB
    print(f"{len(segs)} segments, {total_beats} beats, {length:.2f} s")

    # --- Moments in the picture the music answers (seconds on the timeline).
    accents = []
    for s in segs:
        t0 = s["start_beat"] * SPB
        dur = s["beats"] * SPB

        def at(frame):
            t = t0 + frame / FPS - s["in"]
            return t if t0 <= t < t0 + dur else None

        for frame, kind, ev in s["log"]:
            t = at(frame)
            if t is None:
                continue
            if kind == "ev" and ev.get("t") == "parry":
                accents.append({"t": t, "kind": "parry"})
            elif kind == "ev" and ev.get("t") == "hit" and ev.get("fin"):
                accents.append({"t": t, "kind": "hit"})
            elif kind == "ev" and ev.get("t") == "hit" and ev.get("smash") and s["kind"] == "splat_big":
                accents.append({"t": t, "kind": "smash_big"})
            elif kind == "cue" and ev.get("t") == "smash_splat":
                accents.append({"t": t, "kind": "splat" if ev.get("big") else "hit"})
    plan = {"bpm": BPM, "length": length + 0.0,
            "sections": [{"kind": s["kind"], "start": s["start_beat"], "beats": s["beats"]} for s in segs],
            "accents": accents}
    (work / "trailer_plan.json").write_text(json.dumps(plan, indent=1))
    for s in segs:
        print(f"  {s['start_beat'] * SPB:6.2f}s  {s['kind']:9s} {s['src']:22s} in {s['in']:.2f}s  {s['beats']} beats")

    # --- Music.
    score = music.compose(plan)  # 44.1 kHz stereo
    n_out = int(round(length * SR))
    src_idx = np.linspace(0, len(score) - 1, int(len(score) * SR / music.SR))
    score48 = np.stack([np.interp(src_idx, np.arange(len(score)), score[:, c]) for c in range(2)], axis=1)
    score48 = np.pad(score48, ((0, max(0, n_out - len(score48))), (0, 0)))[:n_out]

    # --- The game's own sounds, cut with their pictures; the fighters' pick calls on their cards.
    sfx = np.zeros((n_out, 2))
    for s in segs:
        wav = work / f"{s['src']}.wav"
        if not wav.exists() or wav.stat().st_mtime < s["avi"].stat().st_mtime:
            subprocess.run([FFMPEG, "-v", "error", "-y", "-i", str(s["avi"]), "-vn", "-ac", "2", "-ar", str(SR),
                            str(wav)], check=True)
        x = read_wav(wav)
        a = int(round(s["in"] * SR))
        n = int(round(s["beats"] * SPB * SR))
        piece = x[a:a + n]
        o = int(round(s["start_beat"] * SPB * SR))
        fade = min(len(piece), int(0.012 * SR))
        if fade > 0:
            piece = piece.copy()
            piece[:fade] *= np.linspace(0, 1, fade)[:, None]
            piece[-fade:] *= np.linspace(1, 0, fade)[:, None]
        sfx[o:o + len(piece)] += piece[: n_out - o]
        if s["kind"] == "card":
            animal = s["src"][5:]
            call = ROOT / "assets/audio/sfx" / f"pick_{animal}.wav"
            if call.exists():
                v = read_wav(call) * 0.9
                o2 = o + int(0.22 * SR)
                sfx[o2:o2 + len(v)] += v[: max(0, n_out - o2)]
    peak = np.max(np.abs(sfx)) + 1e-9
    sfx = np.tanh(sfx / peak * 1.6) / np.tanh(1.6)
    # --- The Narrator, with the music (and a little of the game) ducked under each line.
    voice = np.zeros((n_out, 2))
    spans: list[tuple[str, float, float]] = []
    if "--no-narration" not in sys.argv:
        voice, spans = narration(segs, n_out)
        voice *= NARRATION_GAIN
    bed = score48 * 0.82 * duck(spans, n_out, DUCK_MUSIC_DB) + sfx * 0.42 * duck(spans, n_out, DUCK_SFX_DB)
    mix = bed + voice
    mix = np.tanh(mix * 1.15) / np.tanh(1.15) * 0.95
    fade = int(0.8 * SR)
    mix[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 1.5
    mix_path = work / "trailer_mix.wav"
    with wave.open(str(mix_path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(mix, -1, 1) * 32767).astype("<i2").tobytes())
    music.write_wav(str(work / "trailer_music.wav"), score)
    if spans:
        narration_report(spans, big_hits(segs, accents), voice, bed, mix)

    # --- Picture: trim every segment to its beats (holding the last frame if a
    # recording runs short), join them, fade out the very end.
    cmd = [FFMPEG, "-v", "error", "-y"]
    for s in segs:
        cmd += ["-i", str(s["avi"])]
    cmd += ["-i", str(mix_path)]
    parts = []
    for i, s in enumerate(segs):
        a = int(round(s["in"] * FPS))
        n = s["frames"]
        parts.append(f"[{i}:v]trim=start_frame={a},setpts=PTS-STARTPTS,fps={FPS},tpad=stop_mode=clone:stop={n},"
                     f"trim=end_frame={n},setpts=PTS-STARTPTS,format=yuv420p,setsar=1[v{i}]")
    total_frames = sum(s["frames"] for s in segs)
    join = "".join(f"[v{i}]" for i in range(len(segs)))
    parts.append(f"{join}concat=n={len(segs)}:v=1:a=0,fade=t=out:st={(total_frames / FPS) - 0.8:.3f}:d=0.8[vout]")
    cmd += ["-filter_complex", ";".join(parts), "-map", "[vout]", "-map", f"{len(segs)}:a",
            "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-r", str(FPS),
            "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-shortest", str(out)]
    subprocess.run(cmd, check=True)
    print("wrote", out)

    if sheet is not None:
        # A contact sheet: one still from the middle of each segment, in order.
        mids = [(s["start_beat"] * SPB + s["beats"] * SPB * 0.6) for s in segs]
        sel = "+".join(f"eq(n\\,{int(m * FPS)})" for m in mids)
        cols = 6
        rows = (len(mids) + cols - 1) // cols
        subprocess.run([FFMPEG, "-v", "error", "-y", "-i", str(out), "-vf",
                        f"select='{sel}',scale=480:-1,tile={cols}x{rows}:padding=6:margin=6:color=0x17120f",
                        "-frames:v", "1", "-fps_mode", "vfr", str(sheet)], check=True)
        print("wrote", sheet)


if __name__ == "__main__":
    main()
