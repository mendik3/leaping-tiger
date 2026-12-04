#!/usr/bin/env python3
"""Compose the gameplay trailer's music: a traditional Chinese battle piece.

Everything is synthesised here (numpy only, no samples): taiko and war drums
(a big odaiko, mid drums, rolls, rim clicks), crash cymbals and gongs, a
plucked pipa / guzheng (Karplus-Strong strings, with tremolo), a low plucked
bass and a soaring erhu-like bowed lead (additive with formants, vibrato,
slides and bow noise). D minor pentatonic (D F G A C), 150 BPM.

The piece follows the trailer's edit, so its hits land on the cuts. The edit
(tools/trailer/make_trailer.py) passes a plan:

    {"bpm": 150, "length": seconds,
     "sections": [{"kind": "open" | "montage" | "card" | "action" | "combo" |
                   "parry" | "flash" | "splat" | "splat_big" | "title",
                   "start": beat, "beats": n}, ...],
     "accents": [{"t": seconds, "kind": "hit" | "parry" | "smash" | "splat" | "fly"}, ...]}

Every section starts on a beat; each card (a "NEW CHALLENGER!" flash) opens
on a big drum and a crash, the title card on a great gong and the final chord.

Run directly with a plan file:  python3 tools/audio/make_trailer_music.py plan.json out.wav
Seeded: the same plan gives the same file.
"""

from __future__ import annotations

import json
import sys
import wave

import numpy as np

SR = 44100
SEED = 2026_12_04

# D minor pentatonic, as MIDI notes.
D2, F2, G2, A2, C3 = 38, 41, 43, 45, 48
D3, F3, G3, A3, C4 = 50, 53, 55, 57, 60
D4, F4, G4, A4, C5 = 62, 65, 67, 69, 72
D5, F5, G5, A5 = 74, 77, 79, 81


def hz(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


rng = np.random.default_rng(SEED)


# --------------------------------------------------------------------------- #
# Filters (FFT, fine for one-shot sounds)
# --------------------------------------------------------------------------- #

def spectral(x: np.ndarray, gain) -> np.ndarray:
    n = len(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x) * gain(f), n)


def lowpass(x, fc, order=2):
    return spectral(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return spectral(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-3)) ** (2 * order)))


def bandpass(x, lo, hi):
    return highpass(lowpass(x, hi, 2), lo, 2)


def t_axis(sec: float) -> np.ndarray:
    return np.arange(int(sec * SR)) / SR


# --------------------------------------------------------------------------- #
# Percussion
# --------------------------------------------------------------------------- #

def taiko(size: float = 1.0, vel: float = 1.0) -> np.ndarray:
    """A barrel drum: a pitch-dropping skin tone, its overtone and a slap."""
    dur = 0.55 + 0.9 * size
    t = t_axis(dur)
    f0 = 95.0 / (0.6 + 0.6 * size)
    f = f0 * (1.0 + 0.9 * np.exp(-t / 0.025))
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / (0.16 + 0.32 * size))
    body += 0.35 * np.sin(1.52 * ph + 0.3) * np.exp(-t / 0.09)
    slap = bandpass(rng.standard_normal(len(t)), 300, 2600) * np.exp(-t / 0.018) * 0.55
    boom = np.sin(2 * np.pi * f0 * 0.5 * t) * np.exp(-t / (0.25 * size + 0.1)) * 0.5 * size
    x = body + slap + boom
    return vel * x / np.max(np.abs(x))


def odaiko(vel: float = 1.0) -> np.ndarray:
    x = taiko(1.6, 1.0)
    t = t_axis(len(x) / SR)
    sub = np.sin(2 * np.pi * 41.0 * t) * np.exp(-t / 0.7)
    x = x + 0.6 * sub
    return vel * x / np.max(np.abs(x))


def small_drum(vel: float = 1.0) -> np.ndarray:
    t = t_axis(0.22)
    f = 260.0 * (1.0 + 0.5 * np.exp(-t / 0.01))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.05)
    x += bandpass(rng.standard_normal(len(t)), 800, 5000) * np.exp(-t / 0.012) * 0.6
    return vel * x / np.max(np.abs(x))


def rim(vel: float = 1.0) -> np.ndarray:
    t = t_axis(0.08)
    x = np.sin(2 * np.pi * 1650 * t) * np.exp(-t / 0.012)
    x += bandpass(rng.standard_normal(len(t)), 2000, 8000) * np.exp(-t / 0.006) * 0.8
    return vel * x / np.max(np.abs(x))


def cymbal(vel: float = 1.0, dur: float = 2.6) -> np.ndarray:
    """A Chinese crash (bo): bright noise and clangy inharmonic partials."""
    t = t_axis(dur)
    noise = highpass(rng.standard_normal(len(t)), 2500, 2)
    x = noise * (0.25 * np.exp(-t / 0.05) + np.exp(-t / (dur * 0.33)))
    for k, fr in enumerate([523.0, 811.0, 1187.0, 1561.0, 2210.0, 3020.0, 3870.0]):
        x += 0.12 * np.sin(2 * np.pi * fr * t * (1.0 + 0.002 * np.sin(2 * np.pi * 3 * t)) + k) * np.exp(-t / (dur * 0.25))
    x *= np.minimum(1.0, t / 0.002)
    return vel * x / np.max(np.abs(x))


def gong(vel: float = 1.0, dur: float = 6.0, f0: float = 82.0) -> np.ndarray:
    """A big chau gong: inharmonic partials that swell and shimmer, the pitch rising a touch."""
    t = t_axis(dur)
    bend = 1.0 + 0.025 * (1.0 - np.exp(-t / 0.8))
    x = np.zeros_like(t)
    for ratio, amp, tau in [(1.0, 1.0, 3.0), (1.48, 0.55, 2.2), (2.03, 0.45, 1.6), (2.74, 0.3, 1.3),
                            (3.39, 0.25, 1.0), (4.17, 0.18, 0.8), (5.53, 0.12, 0.6), (6.9, 0.08, 0.5)]:
        ph = 2 * np.pi * f0 * ratio * np.cumsum(bend) / SR
        x += amp * np.sin(ph + rng.uniform(0, 6)) * np.exp(-t / tau)
    swell = 1.0 - np.exp(-t / 0.12)
    strike = bandpass(rng.standard_normal(len(t)), 150, 1800) * np.exp(-t / 0.04) * 0.6
    shimmer = highpass(rng.standard_normal(len(t)), 3000) * np.exp(-t / 1.2) * 0.08
    x = x * swell + strike + shimmer
    return vel * x / np.max(np.abs(x))


def claw_rip(vel: float = 1.0, seed: int = 0) -> np.ndarray:
    """One claw tearing through paper: a bright noise burst whose band sweeps
    down, a crackle of torn fibres, and a thin whistling chirp."""
    r = np.random.default_rng(1000 + seed)
    t = t_axis(0.32)
    n = len(t)
    noise = r.standard_normal(n)
    hi = bandpass(noise, 2500, 11000) * np.exp(-t / 0.035)
    mid = bandpass(noise, 700, 3000) * np.exp(-t / 0.08)
    crackle = (r.random(n) < 0.012) * r.standard_normal(n) * np.exp(-t / 0.06) * 3.0
    f = 3200.0 * np.exp(-t / 0.06) + 700.0
    chirp = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.05) * 0.35
    x = hi * 1.2 + mid * 0.8 + highpass(crackle, 1500) + chirp
    x[: int(0.002 * SR)] *= np.linspace(0, 1, int(0.002 * SR))
    return x / (np.max(np.abs(x)) + 1e-9) * vel


def roll(beats: float, spb: float, vel0: float = 0.25, vel1: float = 1.0) -> list[tuple[float, np.ndarray]]:
    """A taiko roll speeding up and swelling over `beats`: (offset seconds, sound) pairs."""
    out = []
    t = 0.0
    total = beats * spb
    while t < total:
        k = t / total
        out.append((t, taiko(0.6, vel0 + (vel1 - vel0) * k ** 1.5)))
        t += spb * (0.5 - 0.375 * k)
    return out


# --------------------------------------------------------------------------- #
# Strings
# --------------------------------------------------------------------------- #

def pluck(m: float, dur: float, vel: float = 1.0, bright: float = 0.6, decay: float = 0.997) -> np.ndarray:
    """Karplus-Strong string (pipa / guzheng): a noise burst in a delay line,
    averaged on every pass. Worked out a period at a time."""
    n = int(dur * SR)
    p = max(2, int(round(SR / hz(m))))
    y = np.zeros(n + p + 1)
    burst = lowpass(rng.uniform(-1, 1, p + 1), 1500 + 6000 * bright, 1)
    y[: p + 1] = burst
    i = p + 1
    while i < len(y):
        k = min(p, len(y) - i)
        y[i:i + k] = decay * 0.5 * (y[i - p:i - p + k] + y[i - p - 1:i - p - 1 + k])
        i += k
    out = y[p + 1:p + 1 + n]
    t = t_axis(n / SR)
    pick = bandpass(rng.standard_normal(n), 1500, 7000) * np.exp(-t / 0.004) * 0.3
    x = out / (np.max(np.abs(out)) + 1e-9) + pick
    x *= np.clip((dur - t) / 0.03, 0, 1)
    return vel * x / (np.max(np.abs(x)) + 1e-9)


_pluck_cache: dict = {}


def pluck_c(m: float, dur: float, vel: float = 1.0, bright: float = 0.6) -> np.ndarray:
    key = (round(m, 2), round(dur, 3), round(bright, 2))
    if key not in _pluck_cache:
        _pluck_cache[key] = pluck(m, dur, 1.0, bright)
    return vel * _pluck_cache[key]


def erhu(notes: list[tuple[float, float, float]], vel: float = 1.0) -> np.ndarray:
    """A bowed erhu line. notes: (start s, dur s, midi). Consecutive notes slide
    into each other (portamento); vibrato deepens as a note is held; formants
    give the nasal snakeskin tone; a little bow noise rides on top."""
    end = max(s + d for s, d, _ in notes) + 0.4
    n = int(end * SR)
    t = np.arange(n) / SR
    pitch = np.full(n, np.nan)
    amp = np.zeros(n)
    held = np.zeros(n)
    prev = None
    for s, d, m in notes:
        i0, i1 = int(s * SR), int((s + d) * SR)
        seg = np.arange(i1 - i0) / SR
        p = np.full(i1 - i0, float(m))
        if prev is not None and s - prev[0] - prev[1] < 0.05:
            slide = min(0.09, d * 0.35)
            k = np.clip(seg / slide, 0, 1)
            p = prev[2] + (m - prev[2]) * (k * k * (3 - 2 * k))
        pitch[i0:i1] = p
        env = np.minimum(1.0, seg / 0.06) * np.minimum(1.0, (d - seg) / 0.08 + 0.15)
        amp[i0:i1] = np.maximum(amp[i0:i1], env)
        held[i0:i1] = seg
        prev = (s, d, m)
    # Fill gaps with the last pitch so the phase keeps running.
    last = float(notes[0][2])
    for i in range(n):
        if np.isnan(pitch[i]):
            pitch[i] = last
        else:
            last = pitch[i]
    vib_depth = 0.32 * np.clip((held - 0.18) / 0.5, 0, 1)
    vib = vib_depth * np.sin(2 * np.pi * 5.6 * t + 0.4 * np.sin(2 * np.pi * 0.7 * t))
    f = 440.0 * 2.0 ** ((pitch + vib - 69) / 12.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.zeros(n)
    for h in range(1, 14):
        x += np.sin(h * ph) / h ** 0.9
    # Formants of the python-skin drum and its sound post.
    x = spectral(x, lambda fr: 0.25 + 1.4 * np.exp(-((fr - 900) / 380) ** 2) + 0.9 * np.exp(-((fr - 2100) / 600) ** 2)
                 + 0.3 * np.exp(-((fr - 3400) / 700) ** 2))
    x = lowpass(x, 5200, 2)
    bow = bandpass(rng.standard_normal(n), 1800, 6000) * 0.05
    x = (x / (np.max(np.abs(x)) + 1e-9) + bow) * amp
    return vel * x


# --------------------------------------------------------------------------- #
# The score
# --------------------------------------------------------------------------- #

class Track:
    def __init__(self, length: float):
        self.n = int(length * SR) + SR * 8
        self.buses = {k: np.zeros((self.n, 2)) for k in ["drums", "perc", "strings", "lead", "fx"]}

    def add(self, bus: str, at: float, x: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
        i = int(round(at * SR))
        if i >= self.n or i + len(x) <= 0:
            return
        if i < 0:
            x = x[-i:]
            i = 0
        x = x[: self.n - i]
        l = np.cos((pan + 1) * np.pi / 4) * np.sqrt(2)
        r = np.sin((pan + 1) * np.pi / 4) * np.sqrt(2)
        self.buses[bus][i:i + len(x), 0] += x * gain * l
        self.buses[bus][i:i + len(x), 1] += x * gain * r


THEME = [  # erhu theme in beats: (beat, length, midi), 8 bars of 4/4
    (0, 1.5, A4), (1.5, 0.5, G4), (2, 1, A4), (3, 1, C5),
    (4, 2, D5), (6, 0.5, C5), (6.5, 0.5, A4), (7, 1, G4),
    (8, 1, F4), (9, 0.5, G4), (9.5, 0.5, A4), (10, 1, C5), (11, 1, A4),
    (12, 3, G4), (15, 1, A4),
    (16, 1.5, A4), (17.5, 0.5, G4), (18, 1, A4), (19, 1, D5),
    (20, 1.5, F5), (21.5, 0.5, D5), (22, 1, C5), (23, 1, D5),
    (24, 1, A4), (25, 0.5, C5), (25.5, 0.5, A4), (26, 1, G4), (27, 1, F4),
    (28, 4, D4),
]
ROOTS = [D3, D3, C3, C3, F3, F3, G3, A3]  # the groove's root, bar by bar, an 8-bar cycle


def compose(plan: dict) -> np.ndarray:
    bpm = float(plan["bpm"])
    spb = 60.0 / bpm
    length = float(plan["length"])
    tr = Track(length)
    sections = plan["sections"]

    def kind_at(beat: float) -> str:
        k = ""
        for s in sections:
            if s["start"] <= beat + 1e-6:
                k = s["kind"]
        return k

    total_beats = int(length / spb) + 1
    title_beat = next((s["start"] for s in sections if s["kind"] == "title"), total_beats)
    big_beat = next((s["start"] for s in sections if s["kind"] == "splat_big"), title_beat)
    groove_from = next((s["start"] for s in sections if s["kind"] not in ("open",)), 0)
    smash_t = next((a["t"] for a in plan.get("accents", []) if a["kind"] == "smash_big"), None)

    # --- Open: a great drum, a gong swell, a roll climbing into the groove.
    open_s = next((s for s in sections if s["kind"] == "open"), None)
    if open_s:
        b0 = open_s["start"]
        tr.add("drums", b0 * spb, odaiko(1.0), 1.0)
        tr.add("perc", b0 * spb, gong(0.7, 5.0, 70.0), 0.55)
        tr.add("strings", b0 * spb, pluck(D2 + 12, 3.0, 0.9, 0.3), 0.5, -0.2)
        tr.add("drums", (b0 + 3) * spb, taiko(1.1, 0.8), 0.9, -0.2)
        tr.add("drums", (b0 + 4.5) * spb, taiko(1.1, 0.8), 0.9, 0.2)
        for off, x in roll(open_s["beats"] - 5, spb, 0.2, 1.0):
            tr.add("drums", (b0 + 5) * spb + off, x, 0.65, rng.uniform(-0.3, 0.3))
        # The erhu cries out over it, sliding up into the theme's key.
        tr.add("lead", b0 * spb + 0.3 * spb, erhu([(0, spb * 3.5, A3), (spb * 3.5, spb * 1.0, C4),
                                                   (spb * 4.5, spb * 2.5, D4)]), 0.5, 0.1)

    # --- The groove, bar by bar, from the first montage shot to the big splat.
    beat = groove_from
    bar = 0
    while beat < big_beat - 0.01:
        k = kind_at(beat)
        hot = k in ("combo", "parry", "flash", "splat")
        t0 = beat * spb
        root = ROOTS[bar % 8]
        # Taiko 3-3-2, mid drum on the off-beats, rim clicks on 2 and 4.
        for b8, v in [(0, 1.0), (1.5, 0.8), (3.0, 0.85)]:
            if beat + b8 < big_beat:
                tr.add("drums", t0 + b8 * spb, taiko(1.0, v), 0.75, -0.1)
        for b8 in [0.5, 1.0, 2.5, 3.5] if not hot else [0.25, 0.5, 0.75, 1.0, 1.25, 1.75, 2.25, 2.5, 2.75, 3.25, 3.5, 3.75]:
            if beat + b8 < big_beat:
                tr.add("perc", t0 + b8 * spb, small_drum(rng.uniform(0.45, 0.7)), 0.35 if not hot else 0.3,
                       rng.uniform(0.2, 0.5))
        for b8 in [1.0, 3.0]:
            if beat + b8 < big_beat:
                tr.add("perc", t0 + b8 * spb, rim(0.8), 0.32, -0.4)
        # Bass: root on 1 and the and-of-2.
        for b8, m in [(0, root - 12), (1.5, root - 12), (2.0, root - 5), (3.0, root - 12)]:
            if beat + b8 < big_beat:
                tr.add("strings", t0 + b8 * spb, pluck_c(m, spb * 1.2, 1.0, 0.25), 0.5, 0.0)
        # Pipa: an eighth-note ostinato on the root (tremolo in hot sections).
        figure = [0, 7, 12, 7, 10, 7, 5, 7]
        step = 0.5 if not hot else 0.25
        i = 0
        while i * step < 4:
            b8 = i * step
            if beat + b8 >= big_beat:
                break
            m = root + figure[(i if not hot else i // 2) % 8]
            tr.add("strings", t0 + b8 * spb, pluck_c(m, spb * 0.6, 1.0, 0.75), 0.22 * (1.0 if i % 2 == 0 else 0.75), 0.35)
            i += 1
        beat += 4
        bar += 1

    # --- The erhu theme across the cards and the rest of the groove.
    card_starts = [s["start"] for s in sections if s["kind"] == "card"]
    if card_starts:
        th0 = card_starts[0]
        notes = []
        rep = 0
        while th0 + rep * 32 < big_beat - 2:
            for b, d, m in THEME:
                start = th0 + rep * 32 + b
                if start + d > big_beat - 0.5:
                    continue
                up = 12 if rep >= 2 else 0  # the third time round, an octave higher and hotter
                notes.append((start * spb, d * spb * 0.97, m + (12 if rep == 1 and m < A4 else 0) + up * 0))
            rep += 1
        lead = erhu([(s - th0 * spb, d, m) for s, d, m in notes])
        tr.add("lead", th0 * spb, lead, 0.42, 0.1)
        # A guzheng shadow of the theme, an octave down, plucked.
        for s, d, m in notes:
            tr.add("strings", s, pluck_c(m - 12, min(d, spb * 2), 0.8, 0.5), 0.16, -0.4)

    # --- Each card: a white flash on a big drum and a crash (and a pipa strum).
    for s in sections:
        t0 = s["start"] * spb
        if s["kind"] == "card":
            tr.add("drums", t0, odaiko(1.0), 0.95)
            tr.add("perc", t0, cymbal(0.9, 2.2), 0.42, 0.25)
            for j, m in enumerate([D3, A3, D4, F4]):
                tr.add("strings", t0 + j * 0.012, pluck_c(m, 1.2, 1.0, 0.8), 0.25, -0.2 + 0.15 * j)
        elif s["kind"] in ("combo", "parry", "flash", "splat", "montage", "action") and s.get("accent", True):
            tr.add("drums", t0, taiko(1.2, 0.9), 0.55)
            if s["kind"] in ("combo", "parry", "flash", "splat"):
                tr.add("perc", t0, cymbal(0.6, 1.4), 0.25, -0.25)

    # --- Accents from the picture: parries ring, finishers thump.
    for a in plan.get("accents", []):
        t = float(a["t"])
        if a["kind"] == "parry":
            tr.add("perc", t, cymbal(1.0, 1.8), 0.4, 0.3)
            tr.add("drums", t, taiko(1.3, 1.0), 0.6)
        elif a["kind"] == "hit":
            tr.add("drums", t, taiko(1.0, 1.0), 0.45, 0.1)

    # --- The big Smash: the band stops dead, a rising erhu wail as the fighter
    # flies off into the sky, then a slam with the splat on the glass.
    bb = next((s for s in sections if s["kind"] == "splat_big"), None)
    if bb:
        t0 = bb["start"] * spb
        tr.add("drums", t0, odaiko(1.0), 0.9)
        tr.add("perc", t0, cymbal(1.0, 2.0), 0.4)
        st = smash_t if smash_t is not None else t0 + spb * 2
        tr.add("lead", st, erhu([(0, 1.0, D5), (1.0, 0.6, A5)]), 0.35, 0.0)
        for off, x in roll(3, spb * 0.5, 0.1, 0.7):
            tr.add("drums", st + 0.2 + off, x, 0.4, rng.uniform(-0.3, 0.3))
        for a in plan.get("accents", []):
            if a["kind"] == "splat":
                tr.add("drums", float(a["t"]), odaiko(1.0), 1.0)
                tr.add("perc", float(a["t"]), cymbal(1.0, 2.5), 0.5)

    # --- Title: the great gong, the last chord, and three final drums.
    tt = next((s for s in sections if s["kind"] == "title"), None)
    if tt:
        t0 = tt["start"] * spb
        # The claws rip across the screen on the hit (TrailerCard CLAWS, CLAW_GAP),
        # and a second drum slams as the logo bursts through them (REVEAL).
        for j in range(4):
            tr.add("fx", t0 + j * 0.055, claw_rip(1.0 - j * 0.08, j), 0.55, 0.6 - j * 0.4)
        tr.add("drums", t0 + 0.32, odaiko(1.0), 0.9)
        tr.add("drums", t0 + 0.32, taiko(1.4, 1.0), 0.7)
        tr.add("perc", t0, gong(1.0, 8.0, 64.0), 0.95)
        tr.add("drums", t0, odaiko(1.0), 1.0)
        tr.add("perc", t0, cymbal(1.0, 3.5), 0.45)
        for j, m in enumerate([D2 + 12, A2 + 12, D3, A3, D4, F4, A4, D5]):
            tr.add("strings", t0 + j * 0.018, pluck_c(m, 4.0, 1.0, 0.7), 0.3, -0.5 + j * 0.14)
        tr.add("lead", t0 + 0.05, erhu([(0, 0.25, A4), (0.25, 3.2, D5)]), 0.45, 0.1)
        # "da-da-DUM" as the second line lands.
        for j, (off, v) in enumerate([(6.0, 0.8), (6.5, 0.85), (7.0, 1.0)]):
            tr.add("drums", t0 + off * spb, taiko(1.3, v) if j < 2 else odaiko(1.0), 0.9)
        tr.add("perc", t0 + 7.0 * spb, cymbal(1.0, 3.5), 0.45)
        for j, m in enumerate([D3, A3, D4, A4, D5]):
            tr.add("strings", t0 + 7.0 * spb + j * 0.02, pluck_c(m, 4.0, 1.0, 0.75), 0.28, -0.4 + j * 0.2)

    # --- Mix: a hall reverb on everything but the low drums, a gentle limiter.
    mix = np.zeros((tr.n, 2))
    levels = {"drums": 0.9, "perc": 0.8, "strings": 0.75, "lead": 0.85, "fx": 0.8}
    for k, b in tr.buses.items():
        mix += b * levels[k]
    wet = np.zeros_like(mix)
    ir_t = t_axis(2.4)
    for ch in range(2):
        ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t / 0.55)
        ir = lowpass(ir, 4500, 1)
        ir[: int(0.02 * SR)] = 0
        send = tr.buses["strings"][:, ch] + tr.buses["lead"][:, ch] + 0.5 * tr.buses["perc"][:, ch]
        n = len(send) + len(ir)
        nfft = 1 << (n - 1).bit_length()
        wet[:, ch] = np.fft.irfft(np.fft.rfft(send, nfft) * np.fft.rfft(ir, nfft), nfft)[: len(send)]
    wet /= np.max(np.abs(wet)) + 1e-9
    mix += wet * 0.18 * np.max(np.abs(mix))
    mix = mix[: int((length + 0.0) * SR)]
    # Fade the last half second.
    fade = int(0.5 * SR)
    mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
    peak = np.max(np.abs(mix)) + 1e-9
    mix = np.tanh(mix / peak * 1.4) / np.tanh(1.4) * 0.89
    return mix


def write_wav(path: str, x: np.ndarray) -> None:
    y = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(y.tobytes())


def main() -> None:
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    plan = json.load(open(sys.argv[1]))
    write_wav(sys.argv[2], compose(plan))
    print("wrote", sys.argv[2])


if __name__ == "__main__":
    main()
