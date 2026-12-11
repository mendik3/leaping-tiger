#!/usr/bin/env python3
"""Leaping Tiger soundtrack: one looping track per Arena (plus a Sudden death layer for
each), the main/title theme, the Room's character-select loop, the victory
fanfare and the Boss Rush music: the Giant AI's (ai_*), the Giant
Boar's (boss_boar) and the Marionette Nian's (boss_nian), each Boss loop with
its Rage layer (<name>_sd). Everything is synthesised
here from numpy; no samples.

    /usr/bin/python3 tools/audio/make_music.py ai_speech ai_phase1 ai_phase2 ai_phase3 ai_desperation ai_victory

    /usr/bin/python3 tools/audio/make_music.py                # render everything
    /usr/bin/python3 tools/audio/make_music.py dojo title     # render only these
    /usr/bin/python3 tools/audio/make_music.py --list         # list the tracks
    /usr/bin/python3 tools/audio/make_music.py --check DIR    # also write previews,
                                                              # seam clips and spectrograms to DIR

Writes assets/audio/music/<name>.ogg (Ogg Vorbis, 44.1 kHz stereo) and, for the
Arena tracks, <name>_sd.ogg: the Sudden death layer, the same length as its
track so the two play in lockstep (MusicPlayer puts both in one
AudioStreamSynchronized and fades the layer in). Needs numpy and soundfile
(libsndfile with Vorbis) for the Ogg encoder; Pillow only for --check images.

The toolkit (top half of this file):

- plucked strings: Karplus-Strong (block-vectorised, fractional tuning by
  resampling, a pick-position comb on a bright noise burst, nail/plectrum
  click), then pitch bends/vibrato by a variable-rate read. guzheng, pipa
  (with lunzhi tremolo: re-plucks fed into the running string), yangqin
  (hammered, two detuned courses), ruan (round low bass).
- bowed and blown leads rendered a phrase at a time from a pitch contour
  (portamento between legato notes, slides, graces, trills, delayed vibrato)
  and a bow/breath envelope: erhu (additive saw-ish spectrum, body formants
  in the stem EQ, bow noise), dizi (breathy tone + buzzing dimo membrane),
  xiao (soft, breathier, no membrane).
- pads: sheng (reed mouth organ), a soft string ensemble.
- percussion: dagu/taiko, tanggu, paigu, rim, bangu, muyu, bamboo knocks,
  bo (small cymbals, open/choked), nao crash, xiaoluo (opera gong sliding
  up), daluo (sliding down), a big chau gong with blooming partials, bell
  chimes and a singing bowl; rolls.
- beds: wind gusts, water bubbles.
- the puppet theatre (the Marionette Nian): a music box whose spring runs down
  (tines that sag flat and drag late, wound again by a ratchet), the jinghu
  fiddle and the suona shawm as phrase leads, paiban clappers, firecrackers.
- chiptune (the Giant AI): band-limited pulse and triangle waves with pitch and
  volume in 1/60 s frame steps (square and 12.5 % pulse leads, a triangle
  arpeggio bass, chip plucks and racing console chords), a 15-bit LFSR noise
  drum kit, a bitcrusher and a powering-down arpeggio.
- mix: stems with zero-phase EQ, constant-power pan, one synthetic-IR
  convolution reverb per track, all circular over the loop so the seam is
  exactly continuous; master EQ (high-pass, a dip around 3 kHz so the sound
  effects keep 2-5 kHz), gain to TARGET_LUFS (BS.1770-style gated K-weighted
  loudness), and a look-ahead limiter to PEAK_DBFS that never clips.

Music: every track uses the same five notes, the F-gong pentatonic (F G A C
D), so the game's tuned sound effects (hit notes, stingers, all in D minor
pentatonic) always fit, but each centres it on a different mode (gong F,
shang G, jue A, zhi C, yu D). The main motif, the Tiger call (docs/audio.md),
runs through every track, moved along the scale into the track's mode
(`shift` does that to a parsed phrase).
Fixed seeds; the same numpy gives the same audio.

Loop lengths (beats, seconds; bars of 4/4): the Arena tracks are in docs/audio.md.
The Giant AI's tracks are D yu at 160 BPM, one bar = 1.5 s = 66150 samples:
ai_speech 48 beats = 18.0 s, ai_phase1/2/3 128 beats = 48.0 s each (same bar
roots, so they switch at the same position), ai_desperation 40 beats = 15.0 s,
ai_victory a one-shot of 8.6 s.
The Giant Boar's boss_boar (and boss_boar_sd): A jue at 144 BPM, 40 bars = 160
beats = 66.67 s. The Marionette Nian's boss_nian (and boss_nian_sd): D yu at
132 BPM, 36 bars = 144 beats = 65.45 s (2 886 545 samples).
"""

from __future__ import annotations

import argparse
import math
import os
import re
import sys
import time
import zlib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "audio" / "music"
TARGET_LUFS = -14.0     # gated K-weighted loudness of each track on its own
PEAK_DBFS = -2.5        # sample-peak ceiling (Vorbis encoding adds up to ~1.3 dB; decoded peaks stay under -1)
SD_LIFT = 2.5           # dB: a track with its Sudden death layer is this much louder than the track alone
VERBOSE = os.environ.get("TIGER_MUSIC_LEVELS") == "1"  # --levels: print each stem's level (RMS while it plays, dB) and how often it plays
OGG_LEVEL = 0.66        # libsndfile compression level (0.6 = Vorbis q0.4, about 128 kbps)
PRESENCE_DIP = (3000.0, -2.5, 1.6)  # master EQ (Hz, dB, octaves): room for the sound effects

# ======================================================================================
# Pitch and scores
# ======================================================================================

_PC = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
_RUNG = (0, 3, 5, 7, 10)  # D F G A C above D


def midi(name: str) -> int:
    """'D5' -> 74, 'Bb3', 'F#4'."""
    pc = _PC[name[0]]
    i = 1
    while i < len(name) and name[i] in "#b":
        pc += 1 if name[i] == "#" else -1
        i += 1
    return pc + 12 * (int(name[i:]) + 1)


def hz(m: float | np.ndarray) -> float | np.ndarray:
    return 440.0 * 2.0 ** ((np.asarray(m) - 69.0) / 12.0)


def ladder(i: int) -> int:
    """The pentatonic ladder: rung 0 is D4, then F4 G4 A4 C5 D5 ..."""
    o, k = divmod(i, 5)
    return 62 + 12 * o + _RUNG[k]


def rung(m: int) -> int:
    o, r = divmod(m - 62, 12)
    return o * 5 + _RUNG.index(r)


def step(m: int, k: int) -> int:
    """Move a note k steps along the pentatonic scale."""
    return ladder(rung(m) + k)


@dataclass
class Note:
    beat: float
    beats: float
    pitches: tuple[int, ...]
    flags: str = ""
    vel: float = 1.0

    @property
    def m(self) -> int:
        return self.pitches[0]


def seq(text: str, at: float = 0.0, vel: float = 1.0, bars: int | None = None) -> list[Note]:
    """Parse a line of score. Tokens are `PITCH[:BEATS][!FLAGS]`; PITCH is a note
    name, a chord 'D4+A4' or '-' for a rest; BEATS defaults to 1; '|' is a bar
    line (ignored). Flags: a accent, p soft, s slide up into the note, d fall
    off its end, g grace note from above, t trill, v wide vibrato, b bend up
    from the note below (guzheng press), m tremolo (plucks), k staccato,
    l slurred (no new bow / tongue)."""
    out: list[Note] = []
    b = at
    for tok in text.replace("|", " ").split():
        flags = ""
        if "!" in tok:
            tok, flags = tok.split("!")
        p, d = (tok.split(":") + ["1"])[:2]
        d = float(d)
        if p not in ("-", "r"):
            v = vel * (1.25 if "a" in flags else 0.7 if "p" in flags else 1.0)
            out.append(Note(b, d, tuple(midi(x) for x in p.split("+")), flags, v))
        b += d
    if bars is not None and abs((b - at) - bars * 4) > 1e-6:
        raise ValueError(f"phrase is {b - at} beats, expected {bars * 4}: {text[:40]}...")
    return out


def shift(notes: list[Note], k: int) -> list[Note]:
    return [Note(n.beat, n.beats, tuple(step(p, k) for p in n.pitches), n.flags, n.vel) for n in notes]


def octave(notes: list[Note], k: int) -> list[Note]:
    return [Note(n.beat, n.beats, tuple(p + 12 * k for p in n.pitches), n.flags, n.vel) for n in notes]


def moved(notes: list[Note], beats: float) -> list[Note]:
    return [Note(n.beat + beats, n.beats, n.pitches, n.flags, n.vel) for n in notes]


def soft(notes: list[Note], g: float) -> list[Note]:
    return [Note(n.beat, n.beats, n.pitches, n.flags, n.vel * g) for n in notes]


def flagged(notes: list[Note], extra: str, every: int = 1) -> list[Note]:
    return [Note(n.beat, n.beats, n.pitches, n.flags + (extra if i % every == 0 else ""), n.vel)
            for i, n in enumerate(notes)]


# The Tiger call (docs/audio.md) in D yu: a rising call and a falling answer.
CALL = "D5:.5 F5:.5 G5 A5:.5 C6:.5 A5 | G5:.5 F5:.5 D5:2 -"

# ======================================================================================
# DSP helpers
# ======================================================================================


def tax(n: int) -> np.ndarray:
    return np.arange(n) / SR


def _fft_n(n: int) -> int:
    m = 1
    while m < n:
        m *= 2
    return m


def mag_response(f: np.ndarray, eq: tuple) -> np.ndarray:
    """Zero-phase magnitude of an EQ chain. Bands: ('hp', fc, order),
    ('lp', fc, order), ('peak', fc, dB, octaves), ('ls', fc, dB), ('hs', fc, dB)."""
    g = np.ones_like(f)
    fs = np.maximum(f, 1e-3)
    for band in eq:
        kind = band[0]
        if kind == "hp":
            g *= 1.0 / np.sqrt(1.0 + (band[1] / fs) ** (2 * band[2]))
        elif kind == "lp":
            g *= 1.0 / np.sqrt(1.0 + (fs / band[1]) ** (2 * band[2]))
        elif kind == "peak":
            x = np.log2(fs / band[1]) / (band[3] / 2.0)
            g *= 10 ** (band[2] / 20.0 * np.exp(-0.5 * x * x))
        elif kind == "ls":
            g *= 10 ** (band[2] / 20.0 / (1.0 + (fs / band[1]) ** 2))
        elif kind == "hs":
            g *= 10 ** (band[2] / 20.0 / (1.0 + (band[1] / fs) ** 2))
    return g


def filt(x: np.ndarray, eq: tuple, circular: bool = False) -> np.ndarray:
    """Apply an EQ chain to a 1-D or (channels, n) signal in the frequency domain.
    circular=True treats the signal as one period of a loop."""
    n = x.shape[-1]
    nf = n if circular else _fft_n(n + 4096)
    X = np.fft.rfft(x, nf, axis=-1)
    X *= mag_response(np.fft.rfftfreq(nf, 1 / SR), eq)
    return np.fft.irfft(X, nf, axis=-1)[..., :n]


def bandnoise(rng: np.random.Generator, n: int, lo: float, hi: float, order: int = 2) -> np.ndarray:
    return filt(rng.standard_normal(n), (("hp", lo, order), ("lp", hi, order)))


def smooth(x: np.ndarray, seconds: float) -> np.ndarray:
    """Moving average (box) of length `seconds`, same length, linear edges."""
    w = max(1, int(seconds * SR))
    c = np.cumsum(np.concatenate([np.full(w, x[0]), x, np.full(w, x[-1])]))
    y = (c[w:] - c[:-w]) / w
    return y[w // 2: w // 2 + len(x)]


def fade_out(x: np.ndarray, seconds: float) -> np.ndarray:
    k = min(len(x), int(seconds * SR))
    if k > 1:
        x = x.copy()
        x[-k:] *= np.cos(np.linspace(0, np.pi / 2, k)) ** 2
    return x


def periodic_lfo(rng: np.random.Generator, n: int, loop: int, cycles: tuple[int, ...]) -> np.ndarray:
    """A slow 0..1 wobble that repeats exactly every `loop` samples."""
    t = np.arange(n) / loop
    y = np.zeros(n)
    for c in cycles:
        y += np.sin(2 * np.pi * c * t + rng.uniform(0, 2 * np.pi)) / len(cycles)
    return 0.5 + 0.5 * y


# ======================================================================================
# Plucked strings (Karplus-Strong)
# ======================================================================================

_KS_CACHE: dict = {}


def ks_string(f: float, dur: float, seed: int, *, t60: float, bright: float, pos: float,
              hammer: float = 0.0, click: float = 0.3, click_band=(2500.0, 9000.0),
              strikes: tuple[tuple[float, float], ...] = ((0.0, 1.0),)) -> np.ndarray:
    """One string. The loop filter y[n] = x[n] + g((1-s) y[n-N] + s y[n-N-1]) is run a
    period at a time (each block only reads the one before), so it is vectorised.
    `bright` 0..1 sets s (less damping of highs), `pos` the pluck point (a comb on
    the excitation), `hammer` > 0 a hammered (yangqin) excitation of that width in
    ms instead of a noise burst. `strikes` re-excites the running string (tremolo).
    Returns the string at the integer delay's pitch; `pluck` retunes it."""
    key = (round(f, 3), round(dur, 3), seed, t60, bright, pos, hammer, click, click_band, strikes)
    if key in _KS_CACHE:
        return _KS_CACHE[key]
    rng = np.random.default_rng(seed)
    s = 0.5 - 0.32 * bright
    N = max(2, int(SR / f - s))
    actual = SR / (N + s)
    g = 10.0 ** (-3.0 / (t60 * actual))
    n = int(dur * SR * f / actual) + 2 * N + 64
    x = np.zeros(n)
    if hammer > 0:
        w = max(2, int(hammer * SR / 1000))
        e = np.zeros(N)
        c = int(pos * N)
        bump = np.hanning(min(w, N - 1))
        idx = (np.arange(len(bump)) + c - len(bump) // 2) % N
        e[idx] += bump
        e += 0.08 * rng.uniform(-1, 1, N)
    else:
        e = rng.uniform(-1, 1, N)
        # shape the burst (period-circular): a nail or plectrum is bright, not white;
        # harmonics roll off above 2-8 kHz depending on `bright`
        E = np.fft.rfft(e)
        fc = (2000.0 + 6000.0 * bright) / f
        E *= 1.0 / np.sqrt(1 + (np.arange(len(E)) / fc) ** 4)
        e = np.fft.irfft(E, N)
        e = e - np.roll(e, max(1, int(pos * N)))
    e -= e.mean()
    e /= np.max(np.abs(e)) + 1e-12
    for at, amp in strikes:
        i0 = int(at * SR * f / actual)
        if i0 + N < n:
            x[i0:i0 + N] += amp * e
    y = np.zeros(n + N + 1)
    off = N + 1
    for b0 in range(0, n, N):
        b1 = min(b0 + N, n)
        y[off + b0: off + b1] = x[b0:b1] + g * ((1 - s) * y[off + b0 - N: off + b1 - N]
                                                + s * y[off + b0 - N - 1: off + b1 - N - 1])
    y = y[off:]
    y /= np.max(np.abs(y)) + 1e-12
    if click > 0:
        k = int(0.004 * SR)
        burst = bandnoise(rng, k * 4, *click_band)[:k] * np.exp(-np.arange(k) / (0.0012 * SR))
        burst /= np.max(np.abs(burst)) + 1e-12
        for at, amp in strikes:
            i0 = int(at * SR * f / actual)
            if i0 + k < n:
                y[i0:i0 + k] += click * amp * burst
    out = (y, actual)
    _KS_CACHE[key] = out
    return out


def retune(y: np.ndarray, actual: float, f: float, dur: float, cents: np.ndarray | None = None) -> np.ndarray:
    """Read the string at the right speed: exact pitch, plus a cents contour."""
    n = int(dur * SR)
    ratio = np.full(n, f / actual)
    if cents is not None:
        ratio *= 2.0 ** (cents[:n] / 1200.0)
    pos = np.concatenate([[0.0], np.cumsum(ratio[:-1])])
    pos = np.minimum(pos, len(y) - 2)
    return np.interp(pos, np.arange(len(y)), y)


def pitch_gesture(n: int, flags: str, beat_s: float, f: float, vib_cents: float = 0.0) -> np.ndarray | None:
    """Left-hand gestures on a plucked string: b = press up a scale step after the
    pluck, v = vibrato (rou xian), s = slide into the note."""
    if not any(c in flags for c in "bvs") and vib_cents == 0:
        return None
    t = tax(n)
    c = np.zeros(n)
    if "b" in flags:  # an yin: pluck a step low, then press the string up to pitch
        c += -200.0 * np.exp(-np.maximum(t - 0.05, 0) / 0.06)
    if "s" in flags:
        c += -150.0 * np.exp(-t / 0.05)
    depth = vib_cents + (28.0 if "v" in flags else 0.0)
    if depth:
        ramp = np.clip((t - 0.15) / 0.3, 0, 1)
        c += depth * ramp * np.sin(2 * np.pi * 5.2 * t)
    return c


Voice = Callable[[int, float, float, str, int], np.ndarray]


def guzheng(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    f = float(hz(m))
    ring = min(4.5, max(dur + 1.2, 2.2))
    strikes = ((0.0, 1.0),)
    if "m" in flags:  # yao zhi: fast shaking tremolo with the right hand
        rate = 13.0
        strikes = tuple((i / rate, 0.55 + 0.15 * ((i * 7) % 3) / 2) for i in range(max(1, int(dur * rate))))
    y, actual = ks_string(f, ring, seed % 3, t60=3.4 * (196.0 / f) ** 0.3, bright=0.82, pos=0.12,
                          click=0.22, click_band=(3000.0, 11000.0), strikes=strikes)
    out = retune(y, actual, f, ring, pitch_gesture(int(ring * SR), flags, 0, f, 6.0))
    if "k" in flags:
        out = fade_out(out[: int(max(dur * 0.6, 0.08) * SR)], 0.04)
    return out


def pipa(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    f = float(hz(m))
    strikes = ((0.0, 1.0),)
    ring = min(2.5, dur + 0.8)
    if "m" in flags:  # lunzhi: the five-finger roll, a fast even tremolo
        rate = 15.0
        k = max(2, int(dur * rate))
        strikes = tuple((i / rate, 0.5 + 0.12 * (i % 4 == 0)) for i in range(k))
        ring = dur + 0.6
    y, actual = ks_string(f, ring, seed % 3 + 10, t60=1.3 * (220.0 / f) ** 0.25, bright=0.9, pos=0.085,
                          click=0.5, click_band=(1200.0, 6000.0), strikes=strikes)
    out = retune(y, actual, f, ring, pitch_gesture(int(ring * SR), flags, 0, f))
    if "k" in flags:
        out = fade_out(out[: int(max(dur * 0.55, 0.07) * SR)], 0.03)
    return out


def yangqin(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    f = float(hz(m))
    ring = min(3.0, dur + 1.6)
    strikes = ((0.0, 1.0),)
    if "m" in flags:  # a roll with both beaters
        rate = 12.0
        strikes = tuple((i / rate, 0.6 + 0.2 * (i % 2)) for i in range(max(2, int(dur * rate))))
    out = np.zeros(int(ring * SR))
    for course, cents in enumerate((-2.5, 2.5)):  # two strings per course, slightly apart
        fc = f * 2 ** (cents / 1200)
        y, actual = ks_string(fc, ring, seed % 2 + 20 + course, t60=2.4 * (262.0 / f) ** 0.3, bright=0.7,
                              pos=0.12, hammer=0.6, click=0.12, click_band=(2000.0, 8000.0), strikes=strikes)
        out += retune(y, actual, fc, ring)
    return out * 0.6


def ruan(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    """Round, low plucked lute (zhongruan/daruan) for bass lines."""
    f = float(hz(m))
    ring = min(2.0, dur + 0.5)
    y, actual = ks_string(f, ring, seed % 3 + 30, t60=1.4, bright=0.35, pos=0.22, click=0.12,
                          click_band=(800.0, 4000.0))
    out = retune(y, actual, f, ring)
    hold = dur * (0.55 if "k" in flags else 0.95)
    return fade_out(out[: int(min(ring, hold + 0.12) * SR)], 0.1)


PLUCKS: dict[str, Voice] = {"guzheng": guzheng, "pipa": pipa, "yangqin": yangqin, "ruan": ruan}

# ======================================================================================
# Bowed and blown leads (phrase rendering)
# ======================================================================================


@dataclass
class Event:
    t0: float   # seconds from phrase start
    t1: float
    m: int
    flags: str
    vel: float


def lead_contour(evs: list[Event], n: int, rng: np.random.Generator, *, glide: float, vib_cents: float,
                 vib_rate: float, vib_delay: float, attack: float, release: float, rearticulate: float,
                 scale_step: Callable[[int, int], int]) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pitch contour (midi, float) and amplitude envelope for one legato phrase,
    plus a per-sample 'articulation' signal (1 at each new bow/tongue) used for
    attack noise."""
    t = tax(n)
    target = np.zeros(n)
    level = np.zeros(n)
    artic = np.zeros(n)
    cents = np.zeros(n)
    vib_depth = np.zeros(n)
    for i, e in enumerate(evs):
        i0, i1 = int(e.t0 * SR), min(n, int(e.t1 * SR))
        target[i0:] = e.m
        level[i0:i1] = e.vel
        if "l" not in e.flags or i == 0:
            artic[i0] = 1.0
        L = e.t1 - e.t0
        tt = t[i0:i1] - e.t0
        if L > 0.6:  # messa di voce: a gentle swell through long notes
            level[i0:i1] *= 0.88 + 0.2 * np.sin(np.pi * np.clip(tt / L, 0, 1)) ** 1.5
        if "a" in e.flags:
            level[i0:i1] *= 1.0 + 0.25 * np.exp(-tt / 0.12)
        up = scale_step(e.m, 1) - e.m
        down = e.m - scale_step(e.m, -1)
        if "g" in e.flags:  # grace from the note above, 45 ms
            cents[i0:i1] += 100.0 * up * (tt < 0.045)
        if "s" in e.flags:  # slide up from the note below
            cents[i0:i1] += -100.0 * down * np.clip(1 - tt / 0.16, 0, 1) ** 1.5
        if "b" in e.flags:
            cents[i0:i1] += -100.0 * down * np.exp(-tt / 0.08)
        if "d" in e.flags:  # fall away at the end
            fall = np.clip((tt - (L - 0.22)) / 0.22, 0, 1)
            cents[i0:i1] += -400.0 * fall ** 2
            level[i0:i1] *= 1 - 0.85 * fall
        if "t" in e.flags:  # trill with the note above
            tr = (np.sin(2 * np.pi * 11.0 * tt) > 0).astype(float)
            tr = smooth(tr, 0.012) if len(tr) > 40 else tr
            cents[i0:i1] += 100.0 * up * tr * (tt > 0.08)
        if L > 0.32:
            d = vib_cents * (1.8 if "v" in e.flags else 1.0)
            vib_depth[i0:i1] = d * np.clip((tt - vib_delay) / 0.3, 0, 1)
    # portamento: smooth the stepwise target over `glide` seconds
    if glide > 0:
        m = smooth(target, glide)
        m[: int(evs[0].t0 * SR) + 1] = evs[0].m
    else:
        m = target
    rate = vib_rate * (1 + 0.04 * np.sin(2 * np.pi * 0.37 * t))
    vib = np.sin(2 * np.pi * np.cumsum(rate) / SR)
    drift = smooth(rng.standard_normal(n), 0.08)
    drift *= 4.0 / (np.std(drift) + 1e-9)  # a few cents of human pitch wander
    m = m + (cents + vib_depth * vib + drift) / 100.0
    # envelope: attacks and releases by smoothing the gate, dips at re-articulations
    env = smooth(level, attack)
    tail = int((evs[-1].t1) * SR)
    if tail < n:
        env[tail:] = env[tail - 1] * np.exp(-(t[tail:] - t[tail]) / (release / 3))
    if rearticulate > 0:
        dips = smooth(np.minimum(1, smooth(artic * SR * 0.02, 0.02) * 60), 0.02)
        env *= 1 - rearticulate * np.clip(dips, 0, 1) * (t > evs[0].t0 + 0.03)
    return m, np.maximum(env, 0), artic


def _phrases(notes: list[Note], beat_s: float, gap_beats: float = 0.01) -> list[list[Note]]:
    out: list[list[Note]] = []
    for nt in sorted(notes, key=lambda n: n.beat):
        if out and nt.beat - (out[-1][-1].beat + out[-1][-1].beats) < gap_beats:
            out[-1].append(nt)
        else:
            out.append([nt])
    return out


def additive(m: np.ndarray, amps: list[float], rng: np.random.Generator, top: float = 11000.0,
             jitter: float = 0.0) -> np.ndarray:
    f = hz(m)
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros(len(m))
    jit = None
    if jitter > 0:
        jit = smooth(rng.standard_normal(len(m)), 0.03)
        jit = 1 + jitter * jit / (np.std(jit) + 1e-9)
    for k, a in enumerate(amps, start=1):
        if a == 0:
            continue
        mask = np.clip((top - k * f) / 1500.0, 0, 1)
        if not mask.any():
            break
        h = a * mask * np.sin(k * ph + rng.uniform(0, 2 * np.pi))
        if jit is not None and k > 3:
            h *= jit
        out += h
    return out


ERHU_AMPS = [1.0 / k ** 0.95 * (1 + 0.7 * math.exp(-((k - 3) / 2.0) ** 2)) for k in range(1, 48)]


def erhu_phrase(evs: list[Event], n: int, rng: np.random.Generator, low: bool = False) -> np.ndarray:
    m, env, artic = lead_contour(evs, n, rng, glide=0.07, vib_cents=24.0, vib_rate=5.9, vib_delay=0.16,
                                 attack=0.07, release=0.25, rearticulate=0.18, scale_step=step)
    tone = additive(m, ERHU_AMPS, rng, top=9000.0, jitter=0.22)
    bow = bandnoise(rng, n, 1200.0, 6500.0) * 0.035
    scratch = smooth(artic, 0.03) * SR * 0.03 * bandnoise(rng, n, 600.0, 4000.0) * 0.06
    return env * (tone + bow) + scratch * env


DIZI_TONE = [1.0, 0.24, 0.11, 0.05, 0.03]
DIZI_BUZZ = [0, 0.0, 0.07, 0.035, 0.05, 0.025, 0.04, 0.02, 0.03, 0.015, 0.022, 0.01, 0.016, 0.008, 0.012]


def dizi_phrase(evs: list[Event], n: int, rng: np.random.Generator, buzz: float = 1.0,
                breath: float = 0.07) -> np.ndarray:
    m, env, artic = lead_contour(evs, n, rng, glide=0.03, vib_cents=14.0, vib_rate=5.3, vib_delay=0.22,
                                 attack=0.035, release=0.18, rearticulate=0.35, scale_step=step)
    tone = additive(m, DIZI_TONE, rng)
    if buzz > 0:
        tone += buzz * additive(m, DIZI_BUZZ, rng, top=10000.0, jitter=0.35) * env ** 0.6
    air = bandnoise(rng, n, 1500.0, 8000.0)
    air /= np.std(air) + 1e-9
    chiff = smooth(artic, 0.025) * SR * 0.025
    flutter = 1 + 0.06 * np.sin(2 * np.pi * 5.3 * tax(n))
    return env * flutter * tone + (breath * env + 0.12 * chiff * env) * air * 0.25


def xiao_phrase(evs: list[Event], n: int, rng: np.random.Generator) -> np.ndarray:
    m, env, artic = lead_contour(evs, n, rng, glide=0.05, vib_cents=10.0, vib_rate=4.8, vib_delay=0.3,
                                 attack=0.09, release=0.3, rearticulate=0.2, scale_step=step)
    tone = additive(m, [1.0, 0.12, 0.06, 0.02], rng)
    air = bandnoise(rng, n, 600.0, 5000.0)
    air /= np.std(air) + 1e-9
    return env * tone + env * air * 0.06


LEADS = {"erhu": erhu_phrase, "dizi": dizi_phrase, "xiao": xiao_phrase}

# ======================================================================================
# Pads
# ======================================================================================


def sheng(ms: tuple[int, ...], dur: float, rng: np.random.Generator, attack: float = 0.25) -> np.ndarray:
    """Sheng (mouth organ): free reeds, a bright buzzy organ tone, every pipe a
    hair off the others; breathing in and out makes it swell."""
    n = int((dur + 0.5) * SR)
    t = tax(n)
    out = np.zeros(n)
    amps = [1.0, 0.5, 0.42, 0.2, 0.22, 0.1, 0.12, 0.05, 0.06, 0.03, 0.03, 0.02]
    for m in ms:
        mc = np.full(n, float(m) + rng.uniform(-0.04, 0.04)) + 0.03 * np.sin(2 * np.pi * 0.3 * t + rng.uniform(0, 6))
        out += additive(mc, amps, rng, top=6000.0)
    env = np.clip(t / attack, 0, 1) ** 1.5 * np.clip((dur + 0.5 - t) / 0.5, 0, 1)
    env *= 1 + 0.05 * np.sin(2 * np.pi * 4.2 * t)
    return out * env / max(1, len(ms)) ** 0.5


def strings_pad(ms: tuple[int, ...], dur: float, rng: np.random.Generator, attack: float = 0.6) -> np.ndarray:
    n = int((dur + 0.8) * SR)
    t = tax(n)
    out = np.zeros(n)
    amps = [1.0 / k for k in range(1, 30)]
    for m in ms:
        for det in (-7, 0, 7):
            mc = np.full(n, m + det / 100.0) + 0.06 * np.sin(2 * np.pi * (5.0 + det / 10) * t) * np.clip(t - 0.4, 0, 1)
            out += additive(mc, amps, rng, top=3500.0)
    env = np.clip(t / attack, 0, 1) ** 2 * np.clip((dur + 0.8 - t) / 0.8, 0, 1) ** 1.5
    return out * env / (3 * max(1, len(ms)) ** 0.5)


# ======================================================================================
# Percussion
# ======================================================================================

DRUM_MODES = ((1.0, 1.0, 1.0), (1.59, 0.42, 0.55), (2.14, 0.28, 0.4), (2.30, 0.18, 0.35), (2.65, 0.14, 0.28),
              (2.92, 0.08, 0.22))


def membrane(rng: np.random.Generator, f0: float, tc: float, dur: float, sweep: float = 1.5,
             sweep_tc: float = 0.03, stick: float = 0.25, stick_band=(1500.0, 6000.0), slap: float = 0.25,
             modes=DRUM_MODES) -> np.ndarray:
    n = int(dur * SR)
    t = tax(n)
    f = f0 * (1 + (sweep - 1) * np.exp(-t / sweep_tc))
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.zeros(n)
    for ratio, a, tcm in modes:
        body += a * np.sin(ratio * ph + rng.uniform(0, 0.4)) * np.exp(-t / (tc * tcm))
    body *= np.clip(t / 0.0015, 0, 1)
    out = body / (np.max(np.abs(body)) + 1e-9)
    if stick:
        k = bandnoise(rng, n, *stick_band) * np.exp(-t / 0.003)
        out += stick * k / (np.max(np.abs(k)) + 1e-9)
    if slap:
        k = bandnoise(rng, n, 150.0, 1400.0) * np.exp(-t / 0.025)
        out += slap * k / (np.max(np.abs(k)) + 1e-9)
    return out


def dagu(rng, low: bool = False) -> np.ndarray:
    """Big barrel drum (dagu / taiko): deep boom, pitch settling, a stick crack."""
    return membrane(rng, 52.0 if low else 66.0, 0.5 if low else 0.38, 1.6, sweep=1.8, sweep_tc=0.035,
                    stick=0.18, stick_band=(1000.0, 5000.0), slap=0.35)


def tanggu(rng) -> np.ndarray:
    return membrane(rng, 118.0, 0.22, 0.9, sweep=1.5, stick=0.3, slap=0.3)


def paigu(rng) -> np.ndarray:
    """Small tuned drums, tight and bright, for running 16ths."""
    return membrane(rng, 250.0, 0.085, 0.45, sweep=1.35, sweep_tc=0.015, stick=0.45,
                    stick_band=(2000.0, 7000.0), slap=0.15)


def rim(rng) -> np.ndarray:
    n = int(0.08 * SR)
    t = tax(n)
    out = (np.sin(2 * np.pi * 1750 * t) * np.exp(-t / 0.009) + 0.6 * np.sin(2 * np.pi * 3150 * t) * np.exp(-t / 0.006))
    out += 0.5 * bandnoise(rng, n, 2000.0, 8000.0) * np.exp(-t / 0.002) / 0.3
    return out / (np.max(np.abs(out)) + 1e-9)


def bangu(rng) -> np.ndarray:
    """Peking-opera clapper drum: a dry, hard, high crack."""
    n = int(0.12 * SR)
    t = tax(n)
    crack = bandnoise(rng, n, 2200.0, 7000.0) * np.exp(-t / 0.01)
    crack /= np.max(np.abs(crack)) + 1e-9
    tone = np.sin(2 * np.pi * 1380 * t) * np.exp(-t / 0.022)
    return 0.8 * crack + 0.6 * tone


def muyu(rng, f: float = 820.0) -> np.ndarray:
    """Wooden fish: a hollow 'tok'."""
    n = int(0.25 * SR)
    t = tax(n)
    out = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.05) + 0.35 * np.sin(2 * np.pi * f * 2.48 * t) * np.exp(-t / 0.018)
    out += 0.4 * bandnoise(rng, n, 1500.0, 6000.0) * np.exp(-t / 0.0015) / 0.25
    return out / (np.max(np.abs(out)) + 1e-9)


def bamboo_knock(rng, m: int) -> np.ndarray:
    """A hollow bamboo tube struck: pitched, short, woody."""
    f = float(hz(m))
    n = int(0.4 * SR)
    t = tax(n)
    out = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.07) + 0.25 * np.sin(2 * np.pi * f * 2.92 * t) * np.exp(-t / 0.02)
    out += 0.3 * bandnoise(rng, n, 1200.0, 5000.0) * np.exp(-t / 0.002) / 0.25
    return out / (np.max(np.abs(out)) + 1e-9)


def metal(rng, dur: float, tc: float, lo: float, hi: float, partials: int = 56, noise: float = 0.35,
          bloom: float = 0.0) -> np.ndarray:
    n = int(dur * SR)
    t = tax(n)
    out = np.zeros(n)
    for f in np.exp(rng.uniform(np.log(lo), np.log(hi), partials)):
        a = rng.uniform(0.4, 1.0) * (lo / f) ** 0.35
        tck = tc * (lo / f) ** 0.45 * rng.uniform(0.7, 1.3)
        e = np.exp(-t / tck)
        if bloom > 0:
            e *= 1 - np.exp(-t / (bloom * (f / lo) ** 0.5 + 1e-4))
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.3)) * e
    out /= np.max(np.abs(out)) + 1e-9
    if noise:
        k = bandnoise(rng, n, lo * 2, 14000.0) * np.exp(-t / (tc * 0.35))
        out += noise * k / (np.max(np.abs(k)) + 1e-9)
    return out * np.clip(t / 0.0007, 0, 1)


def bo(rng, choked: bool = False) -> np.ndarray:
    """Small cymbals (bo / xiaobo): bright clash; choked = damped against the chest."""
    if choked:
        return fade_out(metal(rng, 0.22, 0.06, 700.0, 11000.0, noise=0.5), 0.05)
    return metal(rng, 1.6, 0.45, 520.0, 11000.0, noise=0.45)


def nao(rng) -> np.ndarray:
    """Big cymbals (nao/dabo): a wide crash."""
    return metal(rng, 3.2, 1.1, 300.0, 10000.0, partials=80, noise=0.55, bloom=0.01)


def opera_gong(rng, f: float, glide: float, glide_tc: float, tc: float, dur: float) -> np.ndarray:
    """Peking-opera gongs: xiaoluo slides UP into its pitch (glide < 1), daluo
    slides DOWN (glide > 1). A few strong partials and a metallic shimmer."""
    n = int(dur * SR)
    t = tax(n)
    fc = f * (1 + (glide - 1) * np.exp(-t / glide_tc))
    ph = 2 * np.pi * np.cumsum(fc) / SR
    out = np.zeros(n)
    for ratio, a, tcm in ((1.0, 1.0, 1.0), (1.51, 0.35, 0.6), (2.03, 0.4, 0.5), (2.76, 0.22, 0.35),
                          (3.4, 0.15, 0.25), (4.3, 0.1, 0.2)):
        out += a * np.sin(ratio * ph + rng.uniform(0, 6)) * np.exp(-t / (tc * tcm))
    out /= np.max(np.abs(out)) + 1e-9
    k = bandnoise(rng, n, 1500.0, 9000.0) * np.exp(-t / 0.03)
    return out + 0.25 * k / (np.max(np.abs(k)) + 1e-9)


def xiaoluo(rng) -> np.ndarray:
    return opera_gong(rng, 620.0, 0.86, 0.07, 0.45, 1.4)


def daluo(rng) -> np.ndarray:
    return opera_gong(rng, 240.0, 1.12, 0.22, 1.0, 2.6)


GONG_RATIOS = (1.0, 1.47, 2.09, 2.56, 3.18, 3.71, 4.35, 5.02, 5.64, 6.39, 7.27, 8.11, 9.4, 10.7, 12.3, 14.1)


def big_gong(rng, f: float = 58.0, dur: float = 7.0) -> np.ndarray:
    """Chau gong / tam-tam: dense inharmonic partials whose highs bloom in over
    the first half-second, then a long shimmering decay; a soft mallet thud."""
    n = int(dur * SR)
    t = tax(n)
    out = np.zeros(n)
    for i, r in enumerate(GONG_RATIOS):
        for det in (0.0, rng.uniform(0.5, 2.0)):
            fk = f * r + det
            if fk > 12000:
                continue
            a = (1.0 / (1 + 0.25 * i)) * rng.uniform(0.6, 1.0)
            tck = 3.6 * (1.0 / (1 + 0.18 * i))
            bloom = 0.02 + 0.06 * i
            e = (1 - np.exp(-t / bloom)) * np.exp(-t / tck)
            out += a * np.sin(2 * np.pi * fk * t * (1 + 0.002 * np.exp(-t / 0.5)) + rng.uniform(0, 6)) * e
    out /= np.max(np.abs(out)) + 1e-9
    thud = np.sin(2 * np.pi * 45 * t) * np.exp(-t / 0.18)
    return fade_out(out + 0.5 * thud, 0.6)


BELL_PARTIALS = ((1.0, 1.0, 1.0), (2.756, 0.42, 0.5), (5.404, 0.22, 0.3), (8.933, 0.1, 0.18))


def bell(rng, m: int, tc: float = 2.2, dur: float | None = None) -> np.ndarray:
    """A small struck bar/bell: glassy chimes (frozen pond), lantern bells."""
    f = float(hz(m))
    dur = dur or min(5.0, tc * 2.2)
    n = int(dur * SR)
    t = tax(n)
    out = np.zeros(n)
    for r, a, tcm in BELL_PARTIALS:
        if f * r < 15000:
            out += a * np.sin(2 * np.pi * f * r * t + rng.uniform(0, 6)) * np.exp(-t / (tc * tcm))
    out *= np.clip(t / 0.001, 0, 1)
    return fade_out(out / (np.max(np.abs(out)) + 1e-9), 0.3)


def singing_bowl(rng, m: int, dur: float = 6.0) -> np.ndarray:
    """Temple bowl (qing): beating pairs of partials, a long hum."""
    f = float(hz(m))
    n = int(dur * SR)
    t = tax(n)
    out = np.zeros(n)
    for r, a, tc in ((1.0, 1.0, 3.0), (2.71, 0.5, 1.8), (5.15, 0.25, 1.0), (8.2, 0.1, 0.5)):
        for d in (0, 1.3 * r):
            out += a * np.sin(2 * np.pi * (f * r + d) * t + rng.uniform(0, 6)) * np.exp(-t / tc)
    out *= np.clip(t / 0.002, 0, 1)
    return fade_out(out / (np.max(np.abs(out)) + 1e-9), 0.5)


def bubble(rng) -> np.ndarray:
    n = int(0.09 * SR)
    t = tax(n)
    f0 = rng.uniform(500, 1300)
    f = f0 * (1 + 2.2 * t / 0.09)
    out = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.025) * np.clip(t / 0.002, 0, 1)
    return out


# ======================================================================================
# Track: stems, placement (circular), reverb, mixdown
# ======================================================================================


LEVEL = 0.1  # sustained voices are scaled to this RMS while they sound (-20 dB), about a pluck's


def level(sig: np.ndarray, vel: float = 1.0) -> np.ndarray:
    """Scale a sustained voice (lead phrase, pad chord) to LEVEL RMS while it sounds."""
    a = np.abs(sig)
    act = smooth(a, 0.05) > 0.05 * a.max()
    r = np.sqrt(np.mean(sig[act] ** 2)) if act.any() else 1.0
    return sig * (LEVEL * vel / (r + 1e-12))


@dataclass
class Stem:
    buf: np.ndarray        # (2, n) float32
    pan: float
    send: float
    eq: tuple
    gain: float
    drive: float = 0.0     # > 0: soft-clip the stem (tames drum transients so the master needs less limiting)


def make_ir(rng: np.random.Generator, rt60: float, predelay: float = 0.018, damp: float = 0.5) -> np.ndarray:
    """Synthetic stereo hall: a few early reflections, then decorrelated noise
    decaying faster in the highs (`damp` 0..1)."""
    length = min(rt60 * 1.3, 4.5)
    n = int(length * SR)
    t = tax(n)
    ir = np.zeros((2, n))
    for ch in range(2):
        noise = rng.standard_normal(n)
        X = np.fft.rfft(noise)
        f = np.fft.rfftfreq(n, 1 / SR)
        late = np.zeros(n)
        for lo, hi, rt in ((0, 600, rt60 * 1.1), (600, 3500, rt60), (3500, 22050, rt60 * (1 - 0.6 * damp))):
            band = np.fft.irfft(X * ((f >= lo) & (f < hi)), n)
            late += band * np.exp(-6.91 * t / rt)
        late *= np.clip((t - predelay) / 0.03, 0, 1)
        ir[ch] = late
        for _ in range(7):
            d = predelay + rng.uniform(0.004, 0.07)
            ir[ch, int(d * SR)] += rng.uniform(0.3, 0.8) * rng.choice([-1, 1]) * 6 * np.sqrt(np.mean(late ** 2))
    ir /= np.sqrt(np.sum(ir ** 2) / 2)
    return ir


class Track:
    """A loop of `bars` bars. Everything placed in it wraps around the loop end,
    and the reverb is a circular convolution, so the file loops seamlessly.
    pad > 0 makes it a one-shot instead (silence after it; nothing wraps)."""

    def __init__(self, name: str, bpm: float, bars: int, beats_per_bar: int = 4, swing: float = 0.0,
                 pad: float = 0.0, seed: int | None = None):
        self.name = name
        self.bpm = bpm
        self.bars = bars
        self.bpb = beats_per_bar
        self.beat_s = 60.0 / bpm
        self.spb = self.beat_s * SR
        self.loop = int(round(bars * beats_per_bar * self.spb))
        self.n = self.loop + int(pad * SR)
        self.swing = swing
        self.seed = seed if seed is not None else zlib.crc32(name.encode())
        self.rng = np.random.default_rng(self.seed)
        self.stems: dict[str, Stem] = {}
        self.out_gain = 1.0
        self._voice_cache: dict = {}

    # -- placement ---------------------------------------------------------------------
    def stem(self, name: str, pan: float = 0.0, send: float = 0.2, eq: tuple = (), gain: float = 1.0,
             drive: float = 0.0) -> str:
        if name not in self.stems:
            self.stems[name] = Stem(np.zeros((2, self.n), np.float32), pan, send, eq, gain, drive)
        return name

    def pos(self, beat: float) -> float:
        if self.swing:
            frac = beat % 1.0
            if abs(frac - 0.5) < 1e-6:
                beat += self.swing
            elif abs(frac - 0.25) < 1e-6 or abs(frac - 0.75) < 1e-6:
                beat += self.swing * 0.5
        return beat * self.spb

    def add(self, stem: str, sig: np.ndarray, beat: float, gain: float = 1.0, pan: float | None = None,
            jitter: float = 0.004, offset_s: float = 0.0) -> None:
        st = self.stems[stem]
        p = st.pan if pan is None else pan
        a = (p + 1) * np.pi / 4
        start = int(round(self.pos(beat) + (offset_s + self.rng.uniform(-jitter, jitter)) * SR))
        sig = np.asarray(sig, np.float32) * gain
        for ch, g in ((0, math.cos(a)), (1, math.sin(a))):
            self._wrap_add(st.buf[ch], sig * g, start)

    def _wrap_add(self, buf: np.ndarray, sig: np.ndarray, start: int) -> None:
        span = self.loop if self.n == self.loop else self.n
        p = start % span
        i = 0
        while i < len(sig):
            k = min(len(sig) - i, span - p)
            buf[p:p + k] += sig[i:i + k]
            i += k
            p = 0
            if self.n != self.loop:  # one-shot: never wrap
                break

    # -- performers ----------------------------------------------------------------------
    def pluck(self, stem: str, voice: str, notes: list[Note], gain: float = 1.0, pan: float | None = None,
              strum: float = 0.0, humanize: float = 0.08) -> None:
        fn = PLUCKS[voice]
        for nt in notes:
            for j, m in enumerate(nt.pitches):
                key = (voice, m, round(nt.beats * self.beat_s, 3), nt.flags.replace("a", "").replace("p", ""),
                       int(self.rng.integers(0, 3)))
                if key not in self._voice_cache:
                    self._voice_cache[key] = fn(m, nt.beats * self.beat_s, nt.vel, key[3], key[4])
                sig = self._voice_cache[key]
                v = nt.vel * (1 + self.rng.uniform(-humanize, humanize))
                self.add(stem, sig, nt.beat, gain * v, pan, offset_s=j * strum)

    def lead(self, stem: str, voice: str, notes: list[Note], gain: float = 1.0, pan: float | None = None,
             **kw) -> None:
        fn = LEADS[voice]
        for ph in _phrases(notes, self.beat_s):
            b0 = ph[0].beat
            t_lead = 0.08  # render a little before the first note so slides/graces fit
            evs = [Event(t_lead + (self.pos(n.beat) - self.pos(b0)) / SR,
                         t_lead + (self.pos(n.beat + n.beats) - self.pos(b0)) / SR - 0.012, n.m, n.flags, n.vel)
                   for n in ph]
            # legato: each note runs into the next
            for a, b in zip(evs, evs[1:]):
                a.t1 = b.t0
            n = int((evs[-1].t1 + 0.5) * SR)
            sig = level(fn(evs, n, self.rng, **kw), np.mean([e.vel for e in evs]))
            self.add(stem, sig, b0, gain, pan, jitter=0.0, offset_s=-t_lead)

    def hit(self, stem: str, sig: np.ndarray, beat: float, gain: float = 1.0, pan: float | None = None) -> None:
        self.add(stem, sig, beat, gain * (1 + self.rng.uniform(-0.07, 0.07)), pan, jitter=0.003)

    def kit(self, name: str, maker: Callable, variants: int = 4) -> list[np.ndarray]:
        key = ("kit", name)
        if key not in self._voice_cache:
            self._voice_cache[key] = [maker(np.random.default_rng(self.seed * 31 + i + zlib.crc32(name.encode())))
                                      for i in range(variants)]
        return self._voice_cache[key]

    def pattern(self, stem: str, sounds: list[np.ndarray], patterns: list[str] | str, bars: range,
                gain: float = 1.0, pan: float | None = None, steps: int = 16) -> None:
        """Drum pattern per bar, one char per step: X accent, x hit, o ghost,
        f flam, r a quick double (two 32nds), '.' rest."""
        if isinstance(patterns, str):
            patterns = [patterns]
        step_beats = self.bpb / steps
        for i, b in enumerate(bars):
            pat = patterns[i % len(patterns)].replace(" ", "")
            for s, ch in enumerate(pat):
                if ch == ".":
                    continue
                beat = b * self.bpb + s * step_beats
                v = {"X": 1.0, "x": 0.72, "o": 0.38, "f": 0.8, "r": 0.6}[ch]
                snd = sounds[int(self.rng.integers(0, len(sounds)))]
                self.hit(stem, snd, beat, gain * v, pan)
                if ch == "f":
                    self.hit(stem, sounds[0], beat - 0.03 / self.beat_s, gain * 0.4, pan)
                if ch == "r":
                    self.hit(stem, snd, beat + step_beats / 2, gain * v * 0.8, pan)

    def roll(self, stem: str, sounds: list[np.ndarray], beat: float, beats: float, rate0: float, rate1: float,
             v0: float, v1: float, gain: float = 1.0, pan: float | None = None) -> None:
        """A roll from rate0 to rate1 strokes per beat, crescendo v0 -> v1."""
        b = beat
        while b < beat + beats - 1e-6:
            x = (b - beat) / beats
            self.hit(stem, sounds[int(self.rng.integers(0, len(sounds)))], b, gain * (v0 + (v1 - v0) * x ** 1.3), pan)
            b += 1.0 / (rate0 + (rate1 - rate0) * x)

    def gliss(self, stem: str, voice: str, beat: float, frm: int, to: int, beats: float, gain: float = 1.0,
              pan: float | None = None) -> None:
        """Guzheng glissando (gua zou) along the open (pentatonic) strings, ending on the beat."""
        r0, r1 = rung(frm), rung(to)
        k = abs(r1 - r0)
        dirn = 1 if r1 > r0 else -1
        for i in range(k + 1):
            x = i / max(1, k)
            m = ladder(r0 + dirn * i)
            b = beat - beats + beats * x ** 0.85
            self.pluck(stem, voice, [Note(b, 0.5, (m,), "", 0.45 + 0.45 * x)], gain, pan, humanize=0.03)

    def pad(self, stem: str, kind: str, chords: list[tuple[float, float, tuple[int, ...]]], gain: float = 1.0,
            pan: float | None = None, **kw) -> None:
        fn = sheng if kind == "sheng" else strings_pad
        for beat, beats, ms in chords:
            self.add(stem, level(fn(ms, beats * self.beat_s, self.rng, **kw)), beat, gain, pan, jitter=0.0)

    def wind(self, stem: str, level: float, centres=(350.0, 800.0, 1800.0, 3800.0), cycles=(3, 5, 8)) -> None:
        st = self.stems[stem]
        for ch in range(2):
            out = np.zeros(self.n)
            for i, c in enumerate(centres):
                nz = filt(self.rng.standard_normal(self.n), (("hp", c / 1.6, 2), ("lp", c * 1.6, 2)), circular=True)
                lfo = periodic_lfo(self.rng, self.n, self.loop, tuple(x + i for x in cycles)) ** 2.5
                out += nz / (np.std(nz) + 1e-9) * lfo * (1.0 / (1 + i * 0.6))
            st.buf[ch] += (level * out).astype(np.float32)

    # -- mixdown -------------------------------------------------------------------------
    def mixdown(self, rt60: float = 1.8, damp: float = 0.5, predelay: float = 0.02) -> np.ndarray:
        dry = np.zeros((2, self.n))
        send = np.zeros((2, self.n))
        circ = self.n == self.loop
        self.levels: dict[str, tuple[float, float]] = {}
        for name, st in self.stems.items():
            x = st.buf.astype(np.float64)
            if st.eq:
                x = filt(x, st.eq, circular=circ)
            if st.drive:
                x = np.tanh(x * st.drive) / st.drive
            x *= st.gain * self.out_gain
            if VERBOSE:
                act = np.abs(x).max(axis=0) > 1e-3
                r = np.sqrt(np.mean(x[:, act] ** 2)) if act.any() else 0.0
                self.levels[name] = (20 * np.log10(r + 1e-12), 100.0 * act.mean())
            dry += x
            if st.send:
                send += x * st.send
        ir = make_ir(np.random.default_rng(self.seed + 7), rt60, predelay, damp)
        if circ:
            nf = self.n
        else:
            nf = self.n + ir.shape[1]
        wet = np.fft.irfft(np.fft.rfft(send, nf, axis=-1) * np.fft.rfft(ir, nf, axis=-1), nf, axis=-1)[:, : self.n]
        return dry + wet


# ======================================================================================
# Mastering and analysis
# ======================================================================================


def k_weighted(x: np.ndarray, circular: bool) -> np.ndarray:
    """BS.1770 pre-filter approximated as zero-phase magnitudes: +4 dB high
    shelf around 1.7 kHz and the 38 Hz RLB high-pass."""
    n = x.shape[-1]
    nf = n if circular else _fft_n(n)
    f = np.fft.rfftfreq(nf, 1 / SR)
    G = 10 ** (4.0 / 20)
    shelf = np.sqrt((1 + (G * f / 1681.0) ** 2) / (1 + (f / 1681.0) ** 2))
    hp = f ** 2 / np.sqrt(f ** 4 + 38.0 ** 4)
    return np.fft.irfft(np.fft.rfft(x, nf, axis=-1) * shelf * hp, nf, axis=-1)[..., :n]


def loudness(x: np.ndarray, circular: bool = True) -> float:
    """Gated integrated loudness (LUFS-like): 400 ms blocks, 75 % overlap,
    -70 absolute and -10 relative gates."""
    return gated(k_weighted(x, circular))


def gated(y: np.ndarray) -> float:
    blk, hop = int(0.4 * SR), int(0.1 * SR)
    ms = np.mean(y ** 2, axis=0) * 2  # sum of the two channels' mean squares
    c = np.concatenate([[0.0], np.cumsum(ms)])
    starts = np.arange(0, len(ms) - blk, hop)
    z = (c[starts + blk] - c[starts]) / blk
    lk = -0.691 + 10 * np.log10(z + 1e-12)
    z = z[lk > -70]
    if len(z) == 0:
        return -99.0
    rel = -0.691 + 10 * np.log10(z.mean()) - 10
    z = z[(-0.691 + 10 * np.log10(z + 1e-12)) > rel]
    return float(-0.691 + 10 * np.log10(z.mean()))


def _run_min(a: np.ndarray, half: int, circular: bool) -> np.ndarray:
    if not circular:
        a = np.concatenate([np.ones(half), a, np.ones(half)])
    w = 2 * half + 1
    m = a.copy()
    span = 1
    while span * 2 <= w:
        m = np.minimum(m, np.roll(m, -span))
        span *= 2
    m = np.minimum(m, np.roll(m, -(w - span)))
    m = np.roll(m, half)
    return m if circular else m[half:-half]


def _box(a: np.ndarray, half: int, circular: bool) -> np.ndarray:
    w = 2 * half + 1
    ext = np.concatenate([a[-half:], a, a[:half]]) if circular else \
        np.concatenate([np.full(half, a[0]), a, np.full(half, a[-1])])
    c = np.concatenate([[0.0], np.cumsum(ext)])
    return (c[w:] - c[:-w]) / w


def limiter_gain(x: np.ndarray, ceiling: float, circular: bool, ms: float = 8.0) -> np.ndarray:
    """Look-ahead brick-wall gain: the minimum over a window, then a box smoothing
    no wider than that window, so the smoothed gain never lets a peak through."""
    a = np.max(np.abs(x), axis=0)
    need = np.minimum(1.0, ceiling / np.maximum(a, 1e-9))
    half = int(ms / 1000 * SR)
    return _box(_run_min(need, half, circular), half, circular)


def master(stems: list[np.ndarray], circular: bool, target: float = TARGET_LUFS) -> list[np.ndarray]:
    """Master one track (and its Sudden death layer, if any) together: EQ, the
    layer scaled so track + layer is SD_LIFT dB louder than the track, one gain
    for both that brings the track to `target` (TARGET_LUFS), then a limiter per file."""
    eq = (("hp", 32.0, 2), ("peak",) + PRESENCE_DIP, ("hs", 9000.0, 1.0))
    xs = [filt(s, eq, circular=circular) for s in stems]
    ceiling = 10 ** (PEAK_DBFS / 20)
    if len(xs) > 1:  # scale the layer so track + layer sits SD_LIFT dB above the track
        y0, y1 = k_weighted(xs[0], circular), k_weighted(xs[1], circular)
        want = gated(y0) + SD_LIFT
        lo, hi = 0.0, 8.0
        for _ in range(18):
            k = (lo + hi) / 2
            lo, hi = (k, hi) if gated(y0 + k * y1) < want else (lo, k)
        xs[1] = xs[1] * (lo + hi) / 2
    gain = 10 ** ((target - loudness(xs[0], circular)) / 20)
    for _ in range(4):
        g = limiter_gain(xs[0] * gain, ceiling, circular)
        lk = loudness(xs[0] * gain * g, circular)
        if abs(lk - target) < 0.1:
            break
        gain *= 10 ** ((target - lk) / 20)
    # Each file is limited on its own: the game mixes track and layer in float,
    # well under full scale, so only the files themselves must not clip.
    out = [x * gain * (g if i == 0 else limiter_gain(x * gain, ceiling, circular)) for i, x in enumerate(xs)]
    if VERBOSE:
        red = -20 * np.log10(g)
        print(f"  limiter: max {red.max():.1f} dB, >1 dB {100 * np.mean(red > 1):.1f} % of the time,"
              f" >3 dB {100 * np.mean(red > 3):.2f} %", flush=True)
    for o in out:
        assert np.max(np.abs(o)) <= ceiling * 1.0001, "limiter let a peak through"
    return out


def write_import(path: Path, loop: bool) -> None:
    """Set the Godot import options in <file>.ogg.import (loop the whole file),
    keeping the uid Godot gave it; a new file gets a minimal one Godot completes.
    bpm and beat_count stay 0 on purpose: with them set, Godot loops at the beat
    count (rounded to a whole sample) instead of the file's end and mixes the
    rest in as a tail; these files already carry their tails folded in."""
    imp = path.with_name(path.name + ".import")
    params = {"loop": "true" if loop else "false", "loop_offset": "0", "bpm": "0", "beat_count": "0",
              "bar_beats": "4"}
    if imp.exists():
        text = imp.read_text()
        for k, v in params.items():
            text = re.sub(rf"^{k}=.*$", f"{k}={v}", text, flags=re.M)
    else:
        text = '[remap]\n\nimporter="oggvorbisstr"\ntype="AudioStreamOggVorbis"\n\n[params]\n\n' + \
            "".join(f"{k}={v}\n" for k, v in params.items())
    imp.write_text(text)


def write_ogg(path: Path, x: np.ndarray) -> None:
    import soundfile as sf
    from soundfile import _ffi, _snd
    with sf.SoundFile(str(path), "w", SR, 2, format="OGG", subtype="VORBIS") as f:
        p = _ffi.new("double*", OGG_LEVEL)
        _snd.sf_command(f._file, 0x1301, p, _ffi.sizeof("double"))  # SFC_SET_COMPRESSION_LEVEL
        f.write(np.ascontiguousarray(x.T.astype(np.float32)))


# ======================================================================================
# Arrangement helpers shared by the tracks
# ======================================================================================


def roots_of(spec: str) -> list[int]:
    """'D D C A' -> one root per bar, D3 F3 G3 A3 C4 (the octave above D3)."""
    return [midi(r + ("4" if r == "C" else "3")) for r in spec.split()]


def arp(tr: Track, stem: str, voice: str, roots: list[int], bars: range, shape: list[tuple[float, int, float]],
        octaves: int = 0, gain: float = 1.0, pan: float | None = None, flags: str = "") -> None:
    """Accompaniment figure per bar: shape = (beat, scale steps above the bar's
    root, beats)."""
    for b in bars:
        r = step(roots[b % len(roots)], 0) + 12 * octaves
        notes = [Note(b * tr.bpb + bt, d, (step(r, k),), flags, 1.0 if i == 0 else 0.8)
                 for i, (bt, k, d) in enumerate(shape)]
        tr.pluck(stem, voice, notes, gain, pan)


def drone(tr: Track, stem: str, kind: str, roots: list[int], bars: range, voicing=(0, 3), octaves: int = 0,
          gain: float = 1.0, pan: float | None = None, **kw) -> None:
    """Held pad chords following the bar roots (repeated roots tie)."""
    chords = []
    for b in bars:
        r = roots[b % len(roots)] + 12 * octaves
        ms = tuple(step(r, k) for k in voicing)
        if chords and chords[-1][2] == ms and abs(chords[-1][0] + chords[-1][1] - b * tr.bpb) < 1e-6:
            chords[-1] = (chords[-1][0], chords[-1][1] + tr.bpb, ms)
        else:
            chords.append((b * tr.bpb, tr.bpb, ms))
    tr.pad(stem, kind, chords, gain, pan, **kw)


def bar(b: float) -> float:
    return b * 4.0


# ======================================================================================
# Sudden death layer (shared recipe, flavoured per Arena)
# ======================================================================================


def sudden_death(name: str, bpm: float, bars: int, roots: list[int], flavour: str = "drive",
                 swing: float = 0.0) -> Track:
    """The intensity stem: the same length and bar roots as its Arena track, so
    it lines up bar for bar. Double-time drums, running small drums, choked bo
    on the off-beats, a dagu roll into every 4-bar phrase, a tremolo string
    climbing the scale across each phrase, and a driving low pulse.
    flavour: 'drive' (default), 'calm' (lighter skins, yangqin tremolo, for the
    quiet Arenas), 'war' (heavier: low dagu, big gongs)."""
    tr = Track(name + "_sd", bpm, bars, swing=swing, seed=zlib.crc32((name + "_sd").encode()))
    tr.out_gain = 0.6  # a layer on top: together with its track about 2 dB louder
    big = tr.kit("dagu_low" if flavour == "war" else "dagu", lambda r: dagu(r, low=flavour == "war"))
    tom = tr.kit("tanggu", tanggu)
    small = tr.kit("paigu", paigu)
    chk = tr.kit("bo_choked", lambda r: bo(r, choked=True))
    crash = tr.kit("nao", nao, 2)
    tr.stem("sd_big", 0.0, 0.18, (("hp", 40, 2), ("lp", 3500, 1)), 0.45, drive=1.2)
    tr.stem("sd_tom", -0.3, 0.18, (("hp", 70, 2),), 0.55, drive=1.2)
    tr.stem("sd_small", 0.35, 0.15, (("hp", 150, 2), ("peak", 3200, -3, 1.2)), 0.7, drive=1.0)
    tr.stem("sd_metal", 0.0, 0.2, (("hp", 600, 2), ("peak", 3500, -4, 1.5)), 0.45)
    tr.stem("sd_trem", 0.25, 0.3, (("hp", 180, 2), ("peak", 3000, -4, 1.4)), 1.0)
    tr.stem("sd_low", 0.0, 0.08, (("hp", 40, 2), ("lp", 1800, 2)), 0.4)
    calm = flavour == "calm"
    big_pats = ["X.......X.x.....", "X.....x.X...x.x."] if calm else \
        (["X..x..X.X..x..X.", "X..x..X.X.x.X.xx"] if flavour == "war" else ["X...x...X.x.x...", "X...x...X.x.X.x."])
    small_pat = "x.ox.oxox.ox.oxo" if calm else "xoxxxoxxxoxxxoxr"
    for p in range(0, bars, 4):
        phrase = range(p, min(bars, p + 4))
        tr.pattern("sd_big", big, big_pats, phrase, 0.9)
        tr.pattern("sd_tom", tom, ["....X.......X..." if calm else "..x.X..x..x.X..."], phrase, 0.8)
        tr.pattern("sd_small", small, [small_pat], phrase, 0.75)
        tr.pattern("sd_metal", chk, ["..x...x...x...x." if calm else "..x...x...x.x.x."], phrase, 0.8)
        tr.hit("sd_metal", crash[p // 4 % 2], bar(p), 0.9)
        last = min(bars, p + 4)
        tr.roll("sd_tom" if calm else "sd_big", tom if calm else big, bar(last) - 2, 2, 4, 10, 0.3, 1.0, 0.8)
        if flavour == "war":
            tr.stem("sd_gong", 0.0, 0.35, (("hp", 40, 2),), 0.5)
            tr.hit("sd_gong", tr.kit("biggong", lambda r: big_gong(r, 52.0, 6.0), 1)[0], bar(p), 0.9)
        # a tremolo climbing D -> F -> G -> A over the phrase (relative to the root)
        for i, b in enumerate(phrase):
            r = roots[b % len(roots)] + 24
            m = step(r, i)
            tr.pluck("sd_trem", "yangqin" if calm else "pipa",
                     [Note(bar(b), 3.75, (m,), "m", 0.6 + 0.12 * i), Note(bar(b), 3.75, (step(m, -2),), "m", 0.4)])
    # driving low pulse: 8ths on the root
    for b in range(bars):
        r = roots[b % len(roots)] - 12
        notes = [Note(bar(b) + 0.5 * k, 0.5, (r if k % 4 != 3 else step(r, 3),), "k", 1.0 if k % 2 == 0 else 0.7)
                 for k in range(8)]
        tr.pluck("sd_low", "ruan", notes, 0.9 if not calm else 0.6)
    return tr


# ======================================================================================
# The tracks
# ======================================================================================


def dojo() -> list[Track]:
    """Dojo: disciplined, mid tempo. D yu, 108 BPM, 32 bars. Drums and pipa
    lead; the erhu sings the middle; a unison drill break at the end."""
    bpm, bars = 108, 32
    roots = roots_of("D D C D  D D C A D F G D  F F G G A A C C  D D C A D F G D  D C A A")
    tr = Track("dojo", bpm, bars)
    tr.stem("pipa", 0.15, 0.22, (("hp", 150, 2), ("peak", 900, 3, 1.2), ("peak", 3200, -3, 1.5)), 1.0)
    tr.stem("pipa_acc", -0.35, 0.2, (("hp", 150, 2), ("peak", 900, 2, 1.2), ("peak", 3200, -4, 1.5)), 0.5)
    tr.stem("erhu", -0.1, 0.3, (("hp", 220, 2), ("peak", 750, 5, 1.0), ("peak", 1600, 3, 1.0), ("peak", 3000, -3, 1.0),
                                ("lp", 7000, 2)), 0.8)
    tr.stem("dizi", 0.3, 0.3, (("hp", 400, 2), ("peak", 3500, -3, 1.2)), 0.6)
    tr.stem("bass", 0.0, 0.06, (("hp", 40, 2), ("lp", 2000, 2)), 1.0)
    tr.stem("dagu", 0.0, 0.15, (("hp", 40, 2), ("lp", 3500, 1)), 0.6, drive=1.2)
    tr.stem("tanggu", -0.25, 0.15, (("hp", 70, 2),), 0.45, drive=1.2)
    tr.stem("rim", 0.4, 0.12, (("hp", 500, 2),), 0.3)
    tr.stem("muyu", -0.45, 0.15, (), 0.35)
    tr.stem("metal", 0.1, 0.25, (("hp", 500, 2), ("peak", 3500, -4, 1.5)), 0.35)
    tr.stem("pad", 0.0, 0.35, (("hp", 80, 2), ("lp", 2500, 2)), 0.35)
    D, T, R, M = tr.kit("dagu", dagu), tr.kit("tanggu", tanggu), tr.kit("rim", rim), tr.kit("muyu", muyu)
    BO, BOc, NAO = tr.kit("bo", bo, 2), tr.kit("boc", lambda r: bo(r, True)), tr.kit("nao", nao, 2)

    # --- melody ---
    a_pipa = seq("D5:.5 F5:.5 G5:.5 G5:.5 A5:.5 C6:.5 A5 | G5:.5 F5:.5 D5:.5 F5:.5 D5:2"
                 " | C5:.5 D5:.5 F5:.5 F5:.5 G5:.5 A5:.5 G5 | F5:.5 D5:.5 C5:.5 D5:.5 A4:2!m"
                 " | D5:.5 F5:.5 G5:.5 A5:.5 C6:.5 D6:.5 C6:.5 A5:.5 | G5:.25 A5:.25 G5:.5 F5:.5 G5:.5 A5:2!m"
                 " | C6:.5 A5:.5 G5:.5 F5:.5 G5:.5 A5:.5 C6 | A5:.5 G5:.5 F5:.5 G5:.5 D5:2!m", bars=8)
    tr.pluck("pipa", "pipa", moved(a_pipa, bar(4)), 1.0)
    tr.pluck("pipa", "pipa", moved(a_pipa, bar(20)), 1.0)
    tr.lead("dizi", "dizi", moved(octave(flagged(a_pipa, "g", 5), 1), bar(20)), 0.75)
    b_erhu = seq("C5:1.5!s D5:.5 F5 G5 | A5:3!v G5:.5 F5:.5 | G5:1.5 A5:.5 C6 D6 | C6:2!v A5 G5"
                 " | A5:1.5 C6:.5 A5:.5 G5:.5 F5 | D5 F5 G5:2!v | C6:1.5!s A5:.5 G5 F5 | G5 A5:.5 G5:.5 C5:2!d", bars=8)
    tr.lead("erhu", "erhu", moved(b_erhu, bar(12)), 1.0)
    # erhu answers the pipa's phrase ends in A and A'
    for b0 in (4, 20):
        tr.lead("erhu", "erhu", seq("-:2 A4:2!s | -:4 | -:2 C5:1 D5:1 | -:4 | -:2 G5:2!s | -:4 | -:2 F5 G5 | -:4",
                                    bar(b0), 0.7, bars=8), 0.8)
    # --- accompaniment ---
    ost = [(0, 0, .5), (.5, 3, .5), (1, 5, .5), (1.5, 3, .5), (2, 0, .5), (2.5, 3, .5), (3, 5, .5), (3.5, 6, .5)]
    arp(tr, "pipa_acc", "pipa", roots, range(0, 4), [(b, k + 5, d) for b, k, d in ost], flags="k")
    arp(tr, "pipa_acc", "pipa", roots, list(range(4, 12)) + list(range(20, 28)), [(b, k + 5, d) for b, k, d in ost[::2]],
        flags="k", gain=0.9)
    for b in range(12, 20):  # B: tremolo dyads
        r = roots[b] + 24
        tr.pluck("pipa_acc", "pipa", [Note(bar(b), 1.75, (r,), "m", 0.7), Note(bar(b) + 2, 1.75, (step(r, 3),), "m", 0.6)])
    for b in range(0, 28):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1, (r,), ""), Note(bar(b) + 1.5, .5, (r,), "k", .6),
                                  Note(bar(b) + 2, 1, (step(r, 3),), "", .8), Note(bar(b) + 3, 1, (r + 12,), "k", .6)])
    drone(tr, "pad", "strings", roots, range(12, 20), (0, 3, 5), 0, 1.0)
    drone(tr, "pad", "strings", roots, range(0, 28), (0, 3), -1, 0.5)
    # --- drums ---
    tr.pattern("dagu", D, ["X.......x.x.....", "X.......x...x.x."], range(0, 12))
    tr.pattern("tanggu", T, ["....x.......x...", "....x.......x..x"], range(0, 12))
    tr.pattern("rim", R, ["x.x.x.x.x.x.x.x."], range(0, 12))
    tr.pattern("muyu", M, ["x...x...x...x..."], range(0, 4))
    tr.pattern("dagu", D, ["X...............", "X.......x......."], range(12, 20), 0.8)
    tr.pattern("muyu", M, ["x...x...x...x...", "x...x...x...x.x."], range(12, 20), 0.9)
    tr.pattern("dagu", D, ["X.......x.x.....", "X.....x.x...x.x."], range(20, 28))
    tr.pattern("tanggu", T, ["....x.......x...", "....x..x....x.xx"], range(20, 28))
    tr.pattern("rim", R, ["x.xxx.x.x.xxx.x."], range(20, 28))
    for b in (4, 12, 20):
        tr.hit("metal", NAO[0], bar(b), 0.8)
    for b in range(20, 28, 2):
        tr.hit("metal", BO[b % 2], bar(b), 0.5)
    tr.roll("tanggu", T, bar(11) + 2, 2, 4, 8, 0.3, 0.9)
    tr.roll("tanggu", T, bar(19) + 2, 2, 4, 8, 0.3, 0.9)
    # --- drill break (28-31): the call's rhythm as unison stabs ---
    stabs = [0, .5, 1, 2, 2.5, 3]
    for b, pts in ((28, stabs), (29, [0, .5, 1]), (30, stabs), (31, [0, .5, 1])):
        r = roots[b]
        for x in pts:
            tr.hit("dagu", D[0], bar(b) + x, 1.0)
            tr.hit("metal", BOc[int(x * 2) % len(BOc)], bar(b) + x, 0.7)
            tr.pluck("pipa_acc", "pipa", [Note(bar(b) + x, .5, (r + 24, step(r + 24, 3), r + 36), "k", 1.0)], 1.6, strum=0.012)
        tr.pluck("bass", "ruan", [Note(bar(b) + x, .5, (r - 12,), "k") for x in pts])
    tr.lead("erhu", "erhu", seq("-:2 A5:2!s | -:4 | -:2 C6:2!s | -:4", bar(28), 0.85), 0.9)
    tr.roll("dagu", D, bar(29) + 2, 2, 3, 9, 0.35, 1.0)
    tr.roll("dagu", D, bar(31) + 2, 2, 3, 12, 0.35, 1.1)
    tr.gliss("pipa_acc", "guzheng", bar(32), midi("D4"), midi("D6"), 0.75, 0.8)
    return [tr, sudden_death("dojo", bpm, bars, roots)]


ERHU_EQ = (("hp", 220, 2), ("peak", 750, 5, 1.0), ("peak", 1600, 3, 1.0), ("peak", 3000, -3, 1.0), ("lp", 7000, 2))
# Stem presets by instrument: (pan, reverb send, EQ, drive). A stem named 'pipa_acc'
# uses the 'pipa' preset.
PRESETS = {
    "guzheng": (-0.2, 0.3, (("hp", 90, 2), ("peak", 250, 2, 1.5), ("peak", 3200, -3, 1.5)), 0.0),
    "pipa": (0.15, 0.22, (("hp", 150, 2), ("peak", 900, 3, 1.2), ("peak", 3200, -3, 1.5)), 0.0),
    "yangqin": (0.3, 0.3, (("hp", 150, 2), ("peak", 3000, -3, 1.5)), 0.0),
    "erhu": (-0.1, 0.3, ERHU_EQ, 0.0),
    "dizi": (0.3, 0.3, (("hp", 400, 2), ("peak", 3500, -3, 1.2)), 0.0),
    "xiao": (-0.25, 0.35, (("hp", 200, 2),), 0.0),
    "bass": (0.0, 0.06, (("hp", 40, 2), ("lp", 2000, 2)), 0.0),
    "dagu": (0.0, 0.15, (("hp", 40, 2), ("lp", 3500, 1)), 1.2),
    "tanggu": (-0.25, 0.15, (("hp", 70, 2),), 1.2),
    "paigu": (0.35, 0.15, (("hp", 150, 2), ("peak", 3200, -3, 1.2)), 1.0),
    "rim": (0.4, 0.12, (("hp", 500, 2),), 0.0),
    "muyu": (-0.45, 0.15, (), 0.0),
    "wood": (0.45, 0.22, (("hp", 300, 2),), 0.0),
    "metal": (0.1, 0.25, (("hp", 500, 2), ("peak", 3500, -4, 1.5)), 0.0),
    "gong": (0.0, 0.35, (("hp", 40, 2),), 0.0),
    "bells": (0.2, 0.45, (("hp", 500, 2), ("peak", 3500, -3, 1.5)), 0.0),
    "pad": (0.0, 0.35, (("hp", 80, 2), ("lp", 2500, 2)), 0.0),
    "sheng": (0.1, 0.35, (("hp", 200, 2), ("lp", 5000, 2), ("peak", 3000, -3, 1.5)), 0.0),
    "wind": (0.0, 0.2, (), 0.0),
    "water": (0.0, 0.3, (("hp", 300, 2),), 0.0),
}


def stems(tr: Track, **gains: float) -> None:
    for name, g in gains.items():
        pan, send, eq, drive = PRESETS[name.split("_")[0]]
        tr.stem(name, pan, send, eq, g, drive)


def sparkle(tr: Track, stem: str, bars: range, per_bar: tuple[int, int], lo: int, hi: int, tc: float = 1.6,
            gain: float = 1.0) -> None:
    """Scattered bell/chime notes on the pentatonic ladder (rungs lo..hi), on 8ths."""
    for b in bars:
        for _ in range(int(tr.rng.integers(per_bar[0], per_bar[1] + 1))):
            beat = bar(b) + 0.5 * int(tr.rng.integers(0, 8))
            m = ladder(int(tr.rng.integers(lo, hi + 1)))
            tr.hit(stem, bell(tr.rng, m, tc), beat, gain * tr.rng.uniform(0.4, 1.0), pan=tr.rng.uniform(-0.7, 0.7))


def zen_garden() -> list[Track]:
    """Zen Garden: calm. F gong, 72 BPM, 20 bars. Guzheng with pressed bends and
    glissandi, a soft xiao, a singing bowl, the odd muyu; wind in the pines."""
    bpm, bars = 72, 20
    roots = roots_of("F F C C  F F D D C C F F  F F D F  A D C F")
    tr = Track("zen_garden", bpm, bars)
    stems(tr, guzheng=1.0, guzheng_arp=0.55, xiao=1.0, bass=0.6, tanggu=0.3, muyu=0.25, gong=0.35, pad=0.4,
          wind=0.05, bells=0.25)
    xiao_a = seq("C5:2 D5 F5 | G5:3!v F5:.5 D5:.5 | F5:1.5 G5:.5 A5 C6 | A5:4!v"
                 " | G5 A5:.5 G5:.5 F5 D5 | C5:2!s D5:2 | F5 G5 A5:1.5 G5:.5 | F5:4!v", bar(4), bars=8)
    tr.lead("xiao", "xiao", xiao_a)
    solo = seq("F5:.5 G5:.5 A5 C6:.5 D6:.5 C6 | A5:.5 G5:.5 F5:2!v - | D6:.5 C6:.5 A5:.5 G5:.5 A5!b C6"
               " | A5:.5 G5:.5 F5:3!m", bar(12), bars=4)
    tr.pluck("guzheng", "guzheng", solo, 1.0)
    tr.pluck("guzheng", "guzheng", soft(octave(seq("F4:2 C5:2 | -:4 | D5:2 A4:2 | F4:4", bar(12)), 0), 0.6), 0.7)
    xiao_c = seq("C6:2 A5 G5 | F5:1.5 G5:.5 A5:2 | G5 F5 D5 C5 | F5:4!v", bar(16), bars=4)
    tr.lead("xiao", "xiao", xiao_c, 0.95)
    # guzheng answers the xiao in its long notes
    tr.pluck("guzheng", "guzheng", seq("-:3 A5:.5 C6:.5 | -:4 | -:4 | -:2 C6:.5 A5:.5 G5:.5 F5:.5"
                                       " | -:4 | -:2 F5:1!b G5 | -:4 | -:2 A5:.5 G5:.5 F5:.5 C5:.5", bar(4), 0.7), 0.9)
    shape = [(0, 0, 1), (.5, 3, 1), (1, 5, 1), (1.5, 7, 1), (2, 8, 1.5), (2.5, 7, 1), (3, 5, 1), (3.5, 3, 1)]
    arp(tr, "guzheng_arp", "guzheng", roots, list(range(0, 12)) + list(range(16, 20)), shape)
    arp(tr, "guzheng_arp", "guzheng", roots, range(12, 16), [(0, 0, 2), (2, 3, 2)])
    for b in range(bars):
        tr.pluck("bass", "guzheng", [Note(bar(b), 4, (roots[b] - 12,), "v", 0.8)])
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 0.7)
    for b in (0, 8, 16):
        tr.hit("gong", singing_bowl(tr.rng, midi("F4"), 7.0), bar(b), 0.9)
    tr.pattern("tanggu", tr.kit("tanggu", tanggu), ["x...............", "x.......o......."], range(4, 20), 0.8)
    tr.pattern("muyu", tr.kit("muyu", lambda r: muyu(r, 700.0)), ["........x.......", "................"],
               range(4, 20), 0.8)
    sparkle(tr, "bells", range(0, bars, 2), (0, 1), 12, 16, 2.4, 0.6)
    tr.wind("wind", 1.0, centres=(300.0, 700.0, 1600.0), cycles=(2, 3, 5))
    for b, frm, to in ((4, "F4", "C6"), (12, "C4", "F5"), (20, "A5", "F4")):
        tr.gliss("guzheng_arp", "guzheng", bar(b), midi(frm), midi(to), 0.8, 1.2)
    return [tr, sudden_death("zen_garden", bpm, bars, roots, "calm")]


def frozen_pond() -> list[Track]:
    """Frozen Pond: crystalline and airy. A jue, 84 BPM, 24 bars. Glittering
    yangqin 16ths up high, glass chimes, a high sheng haze, dizi and xiao."""
    bpm, bars = 84, 24
    roots = roots_of("A A F F G G A A  D D C C F F G G  A A F F G G A A")
    tr = Track("frozen_pond", bpm, bars)
    stems(tr, yangqin=0.3, yangqin_lead=0.6, dizi=1.1, xiao=0.9, bells=0.16, sheng=0.35, pad=0.4, tanggu=0.4,
          metal=0.3, wind=0.025, bass=0.6)
    tr.lead("dizi", "dizi", seq("A5:1.5 C6:.5 D6:2 | C6 A5 G5:2!v | F5 G5 A5 C6 | A5:4!v"
                                " | D6:1.5 F6:.5 G6 F6 | D6:2 C6:2!v | A5 C6 D6 C6 | A5:4!v", bar(4), bars=8),
            buzz=0.5, breath=0.12)
    call = seq("A5:.5 C6:.5 D6 F6:.5 G6:.5 F6 | D6:.5 C6:.5 A5:2 - | G5:.5 A5:.5 C6 D6:.5 F6:.5 D6"
               " | C6:.5 A5:.5 G5:3!m", bar(12), bars=4)
    tr.pluck("yangqin_lead", "yangqin", call)
    tr.pluck("yangqin_lead", "guzheng", soft(octave(call, -1), 0.45))
    tr.lead("dizi", "dizi", seq("C6:2 D6 C6 | A5:1.5 G5:.5 A5:2 | F5 G5 A5 C6 | A5:4!v", bar(16), bars=4),
            buzz=0.5, breath=0.12)
    tr.lead("xiao", "xiao", seq("G4:2 A4:2 | D5:4 | C5:2 G4:2 | A4:4", bar(20), bars=4))
    glitter = [(i * 0.25, k, 0.5) for i, k in enumerate([5, 8, 10, 8, 7, 10, 12, 10, 8, 10, 13, 10, 7, 10, 12, 8])]
    arp(tr, "yangqin", "yangqin", roots, list(range(0, 12)) + list(range(16, 24)), glitter, flags="k")
    arp(tr, "yangqin", "yangqin", roots, range(12, 16), [(0, 5, 2), (2, 8, 2)])
    for b in range(bars):
        tr.pluck("bass", "guzheng", [Note(bar(b), 4, (roots[b],), "", 0.7), Note(bar(b) + 2, 2, (step(roots[b], 3),), "", 0.5)])
    drone(tr, "sheng", "sheng", roots, range(bars), (5, 8, 10), 0, 1.0, attack=1.2)
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 0.8)
    sparkle(tr, "bells", range(bars), (1, 3), 13, 19, 1.8)
    tr.pattern("tanggu", tr.kit("tanggu", tanggu), ["x.......o.......", "x..............."], range(4, 20), 0.8)
    tr.pattern("metal", tr.kit("bo", bo, 2), ["........x......."], range(4, 20), 0.35)
    tr.wind("wind", 1.0, centres=(1200.0, 6000.0, 9000.0), cycles=(2, 3, 4))
    return [tr, sudden_death("frozen_pond", bpm, bars, roots, "calm")]


def bamboo_grove() -> list[Track]:
    """Bamboo Grove: flutes and wood. G shang, 96 BPM, 28 bars. Dizi calls, the
    xiao answers; tuned bamboo knocks in 3-3-2, muyu, wind through the stalks
    with clattering bamboo chimes."""
    bpm, bars = 96, 28
    roots = roots_of("G G F G  G G F F C C D D  C C D D F F G G  G G F F C C D G")
    tr = Track("bamboo_grove", bpm, bars)
    stems(tr, dizi=1.0, xiao=0.95, guzheng=0.4, bass=0.7, wood=0.4, wood_chime=0.22, muyu=0.3, tanggu=0.4,
          wind=0.06, pad=0.35)
    a_dizi = seq("G5:.5 A5:.5 C6 D6:.5 F6:.5 D6 | C6:.5 A5:.5 G5:2 - | -:4 | -:4"
                 " | G5:.5 A5:.5 C6:.5 D6:.5 F6!g D6 | C6:.5 D6:.5 C6:.5 A5:.5 G5:2!t | -:4 | -:4", bars=8)
    a_xiao = seq("-:4 | -:4 | D5:.5 F5:.5 G5 A5 G5 | F5:.5 D5:.5 C5 F5:2"
                 " | -:4 | -:4 | A4 C5 D5:1.5 C5:.5 | A4:2 D5:2", bars=8)
    tr.lead("dizi", "dizi", moved(a_dizi, bar(4)))
    tr.lead("xiao", "xiao", moved(a_xiao, bar(4)))
    tr.lead("dizi", "dizi", moved(flagged(a_dizi, "g", 4), bar(20)))
    tr.lead("xiao", "xiao", moved(a_xiao[:-2] + seq("A4:2 G4:2", bar(7) + 0), bar(20)))
    tr.lead("dizi", "dizi", seq("C6:1.5 D6:.5 F6 G6 | F6:2!v D6 C6 | D6:1.5 C6:.5 A5 G5 | A5:4!t"
                                " | G5 A5 C6 D6 | F6:1.5 G6:.5 F6 D6 | C6 A5:.5 C6:.5 D6:2 | G5:4!v", bar(12), bars=8))
    tr.lead("xiao", "xiao", seq("G4:4 | A4:4 | A4:4 | D5:4 | C5:4 | A4:4 | D5:4 | G4:4", bar(12), 0.7, bars=8))
    arp(tr, "guzheng", "guzheng", roots, range(bars), [(.5, 5, .5), (1.5, 7, .5), (2.5, 5, .5), (3.5, 8, .5)], flags="k")
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1.5, (r,), ""), Note(bar(b) + 1.5, 1, (step(r, 3),), "k", .7),
                                  Note(bar(b) + 2.5, 1.5, (r,), "", .8)])
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 0.7)
    knock = {m: bamboo_knock(np.random.default_rng(m), m) for m in (midi("G5"), midi("D6"), midi("A5"))}
    seq332 = "x..x..x.x..x..x."
    for b in range(4, bars):
        for i, ch in enumerate(seq332):
            if ch == "x":
                m = (midi("G5"), midi("D6"), midi("A5"))[(i + b) % 3]
                tr.hit("wood", knock[m], bar(b) + i * 0.25, 0.9 if i == 0 else 0.6)
    tr.pattern("muyu", tr.kit("muyu", muyu), ["x.......x.......", "x.......x...x..."], range(bars), 0.9)
    tr.pattern("tanggu", tr.kit("tanggu", tanggu), ["x.....x.........", "x.....x...x....."], range(4, bars), 0.9)
    # bamboo wind chimes: a clatter of hollow tubes when the wind gusts
    for b in range(0, bars, 4):
        start = bar(b) + 2 + 0.5 * int(tr.rng.integers(0, 4))
        for k in range(int(tr.rng.integers(5, 9))):
            m = ladder(int(tr.rng.integers(8, 14)))
            tr.hit("wood_chime", bamboo_knock(tr.rng, m), start + k * tr.rng.uniform(0.1, 0.3),
                   tr.rng.uniform(0.3, 0.8), pan=tr.rng.uniform(-0.8, 0.8))
    tr.wind("wind", 1.0, centres=(400.0, 900.0, 2000.0, 4000.0), cycles=(4, 7, 11))
    return [tr, sudden_death("bamboo_grove", bpm, bars, roots)]


def tea_house_roof() -> list[Track]:
    """Tea House Roof: playful and jaunty. F gong, 126 BPM, 36 bars. A dancing
    pipa tune with dotted rhythms, the dizi answering with trills and graces,
    an oom-pah ruan bass, offbeat muyu and bangu, a chase at the end."""
    bpm, bars = 126, 36
    roots = roots_of("F F C C  F F C C D D C F  C C D D F F G C  F F C C D D C F  D D A A C C F F")
    tr = Track("tea_house_roof", bpm, bars)
    stems(tr, pipa=1.0, dizi=0.75, guzheng=0.4, bass=0.8, muyu=0.35, wood=0.3, metal=0.3, tanggu=0.4, paigu=0.35)
    a_pipa = seq("F5:.75 G5:.25 A5:.5 C6:.5 D6:.5 C6:.5 A5 | G5:.5 A5:.5 G5:.5 F5:.5 C5 -"
                 " | C5:.75 D5:.25 F5:.5 G5:.5 A5:.5 G5:.5 F5 | D5:.5 F5:.5 G5:.5 A5:.5 G5!m -"
                 " | A5:.5 A5:.5 C6:.75 A5:.25 G5:.5 F5:.5 G5 | A5:.5 C6:.5 D6 C6:.5 A5:.5 F5"
                 " | G5:.5 F5:.5 D5:.5 F5:.5 G5:.75 A5:.25 C6 | A5:.5 G5:.5 F5:2!m -", bars=8)
    a_pipa = flagged(a_pipa, "k", 3)
    tr.pluck("pipa", "pipa", moved(a_pipa, bar(4)))
    tr.pluck("pipa", "pipa", moved(a_pipa, bar(20)))
    tr.lead("dizi", "dizi", moved(soft(flagged([n for n in a_pipa if n.beats >= 0.5], "l", 2), 0.6), bar(20)), 0.8)
    b_dizi = seq("C6:.5 D6:.5 C6:.5 A5:.5 G5!g A5 | C6:2!t -:2 | D6:.5 F6:.5 D6:.5 C6:.5 A5!g C6 | D6:2!t -:2"
                 " | F6:.75 D6:.25 C6:.5 A5:.5 G5:.5 A5:.5 C6 | A5:.5 G5:.5 F5 -:2"
                 " | G5:.5 A5:.5 C6:.5 D6:.5 F6:.5 D6:.5 C6:.5 A5:.5 | G5:2!t -:2", bar(12), bars=8)
    tr.lead("dizi", "dizi", b_dizi)
    for b, lick in ((13, "F5:.25 G5:.25 A5:.5 C6"), (15, "A5:.25 C6:.25 D6:.5 F6"), (17, "C6:.25 A5:.25 G5:.5 F5"),
                    (19, "C5:.25 D5:.25 F5:.5 G5")):
        tr.pluck("pipa", "pipa", seq(lick, bar(b) + 2))
    chase_p = seq("D5:.5 F5:.5 G5:.5 A5:.5 C6 A5 | -:4 | A5:.5 C6:.5 D6:.5 F6:.5 D6 C6 | -:4"
                  " | C5:.5 D5:.5 F5:.5 G5:.5 A5:.5 C6:.5 D6:.5 F6:.5 | -:4"
                  " | C6:.75 A5:.25 G5:.5 F5:.5 G5:.5 A5:.5 C6 | F5!a - C5:.5 D5:.5 F5:.5 G5:.5", bar(28), bars=8)
    chase_d = seq("-:4 | D6:.5 C6:.5 A5:.5 G5:.5 A5:2 | -:4 | A5:.5 G5:.5 F5:.5 D5:.5 F5:2 | -:4 | G6:2!t F6 D6"
                  " | C6:.75 A5:.25 G5:.5 F5:.5 G5:.5 A5:.5 C6 | F5!a -:3", bar(28), bars=8)
    tr.pluck("pipa", "pipa", flagged(chase_p, "k", 2))
    tr.lead("dizi", "dizi", chase_d)
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1, (r,), "k"), Note(bar(b) + 1, 1, (step(r, 3),), "k", .6),
                                  Note(bar(b) + 2, 1, (r,), "k", .9), Note(bar(b) + 3, 1, (step(r, 3),), "k", .6)])
        rr = roots[b] + 12
        tr.pluck("guzheng", "guzheng", [Note(bar(b) + x, .5, (rr, step(rr, 2), step(rr, 3)), "k", .8) for x in (1.5, 3.5)],
                 strum=0.01)
    tr.pattern("muyu", tr.kit("muyu", lambda r: muyu(r, 950.0)), ["..x...x...x...x.", "..x...x...x.x.x."], range(bars), 0.9)
    tr.pattern("wood", tr.kit("bangu", bangu), ["x..x..x.x...x...", "x..x..x.x...x.x."], range(4, bars), 0.7)
    tr.pattern("metal", tr.kit("boc", lambda r: bo(r, True)), ["....x.......x..."], range(4, bars), 0.7)
    tr.pattern("tanggu", tr.kit("tanggu", tanggu), ["x.......x.......", "x.......x.....x."], range(bars), 0.9)
    tr.pattern("paigu", tr.kit("paigu", paigu), ["xoxoxoxoxoxoxoxo", "xoxoxoxoxoxoxxxx"], range(28, 36), 0.8)
    tr.hit("metal", tr.kit("xiaoluo", xiaoluo, 2)[0], bar(4), 0.7)
    tr.hit("metal", tr.kit("xiaoluo", xiaoluo, 2)[1], bar(20), 0.7)
    tr.hit("metal", tr.kit("nao", nao, 1)[0], bar(28), 0.6)
    return [tr, sudden_death("tea_house_roof", bpm, bars, roots)]


def hot_spring() -> list[Track]:
    """Hot Spring: warm, a relaxed swung groove. C zhi, 88 BPM, 24 bars. Erhu low
    and warm over a lazy ruan bass, soft hand drums, yangqin comping, a sheng
    cushion and the odd bubble."""
    bpm, bars = 88, 24
    roots = roots_of("C C F F  G G C C  A A D D F F G G  C C F F G G C C")
    swing = 0.1
    tr = Track("hot_spring", bpm, bars, swing=swing)
    stems(tr, erhu=1.0, guzheng=0.9, yangqin=0.4, bass=1.0, tanggu=0.4, paigu=0.22, muyu=0.2, sheng=0.35,
          water=0.12, pad=0.3)
    tr.lead("erhu", "erhu", seq("G4:1.5!s A4:.5 C5 D5 | C5:3!v A4 | G4 F4 G4 A4 | C5:4!v"
                                " | D5:1.5 F5:.5 G5 F5 | D5:2!v C5:2 | A4:1.5 C5:.5 D5 C5:.5 A4:.5 | D5:4!v",
                                bar(4), bars=8))
    tr.pluck("guzheng", "guzheng", seq("C5:.5 D5:.5 F5 G5:.5 A5:.5 G5 | F5:.5 D5:.5 C5:2!v -"
                                       " | A5:.5 G5:.5 F5:.5 D5:.5 F5 G5 | D5:4!m", bar(12), bars=4))
    tr.lead("erhu", "erhu", seq("-:4 | -:2 C5:1!s D5 | -:4 | -:2 G4:2!v", bar(12), 0.7, bars=4), 0.8)
    tr.lead("erhu", "erhu", seq("C5 D5 F5:1.5 G5:.5 | A5:2!v G5 F5 | D5:1.5 C5:.5 A4 C5 | D5:4!v"
                                " | G4:1.5 A4:.5 C5 D5 | F5:2 D5 C5 | A4 G4 A4 D5 | C5:4!v", bar(16), bars=8))
    tr.pluck("guzheng", "guzheng", soft(seq("-:4 | -:4 | -:4 | -:4 | G5:1.5 A5:.5 C6 D6 | F6:2!v D6 C6"
                                            " | A5 G5 A5 D6 | C6:4!m", bar(16)), 0.6))
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1.5, (r,), ""), Note(bar(b) + 1.5, .5, (r,), "k", .6),
                                  Note(bar(b) + 2, 1, (step(r, 3),), "", .8), Note(bar(b) + 3, .5, (r + 12,), "k", .6),
                                  Note(bar(b) + 3.5, .5, (step(r, 3),), "k", .7)])
        rr = roots[b] + 12
        tr.pluck("yangqin", "yangqin", [Note(bar(b) + 1.5, .5, (step(rr, 1), step(rr, 3)), "", .7),
                                        Note(bar(b) + 3, 1, (step(rr, 2), step(rr, 4)), "", .8)], strum=0.015)
    drone(tr, "sheng", "sheng", roots, range(bars), (3, 5, 7), 0, 1.0, attack=0.8)
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 0.8)
    tr.pattern("tanggu", tr.kit("tanggu", tanggu), ["x......x..x.....", "x......x..x...o."], range(bars), 0.8)
    tr.pattern("paigu", tr.kit("paigu", paigu), ["..o...o.o...o..o", "..o...o.o.o.o..o"], range(bars), 0.8)
    tr.pattern("muyu", tr.kit("muyu", lambda r: muyu(r, 640.0)), ["....x.......x..."], range(4, bars), 0.7)
    for b in range(bars):
        for _ in range(int(tr.rng.integers(1, 4))):
            tr.hit("water", bubble(tr.rng), bar(b) + tr.rng.uniform(0, 4), tr.rng.uniform(0.3, 1.0),
                   pan=tr.rng.uniform(-0.8, 0.8))
    return [tr, sudden_death("hot_spring", bpm, bars, roots, "calm", swing)]


def volcano_rim() -> list[Track]:
    """Volcano Rim: heavy and intense. D yu, 140 BPM, 40 bars. War drums (low
    dagu, tanggu, running paigu), a low growling erhu, chugging low pipa, big
    gongs and crashes; a climb to the top of the range near the end."""
    bpm, bars = 140, 40
    roots = roots_of("D D D D  D D C D D D C A  F F G G A A C A  D D C D D D C A  D F G A D F G A  D D D D")
    tr = Track("volcano_rim", bpm, bars)
    stems(tr, erhu=1.0, erhu_hi=0.55, pipa=0.55, bass=0.85, dagu=0.5, dagu_low=0.5, tanggu=0.45, paigu=0.3,
          metal=0.4, gong=0.55, pad=0.5)
    a = seq("D4:1.5!s F4:.5 G4 A4 | C5:1.5 A4:.5 G4 F4 | G4:1.5 F4:.5 D4 C4 | D4:4!v"
            " | D4:.5 F4:.5 G4 A4:.5 C5:.5 A4 | G4:.5 F4:.5 D4:3!v | F4:1.5 G4:.5 A4 C5 | D5:2!v C5 A4", bars=8)
    tr.lead("erhu", "erhu", moved(a, bar(4)))
    tr.lead("erhu", "erhu", moved(a, bar(20)))
    tr.lead("erhu_hi", "erhu", moved(octave(a, 1), bar(20)))
    tr.lead("erhu", "erhu", seq("F4:2!s A4 C5 | D5:3!v C5 | G4:2 A4 C5 | D5:2 F5:2!v | A5:3!s G5 | F5 D5 C5 A4"
                                " | C5:2 D5:2 | A4:4!v", bar(12), bars=8))
    climb = seq("D5!a F5 G5 A5 | F5!a A5 C6 D6 | G5!a C6 D6 F6 | A5:2 G5 A5 | D6:1.5!a C6:.5 A5 G5"
                " | F5:1.5 G5:.5 A5 C6 | D6:2!v C6 A5 | A5:4!v", bar(28), bars=8)
    tr.lead("erhu_hi", "erhu", climb, 1.5)
    tr.lead("erhu", "erhu", octave(climb, -1), 0.8)
    tr.lead("erhu", "erhu", seq("D4:4!v | -:4 | A3:4!v | -:4", bar(36), 0.8, bars=4))
    for b in range(4, bars):
        r = roots[b]
        acc = "X.x.x.x.X.x.x.x." if b < 28 else "X.x.X.x.X.x.X.x."
        tr.pluck("pipa", "pipa", [Note(bar(b) + i * 0.5, 0.5, (r, step(r, 3)), "k", 1.0 if acc[i * 2] == "X" else 0.6)
                                  for i in range(8)], strum=0.008)
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b) + i * 0.5, .5, (r,), "k", 1.0 if i % 4 == 0 else 0.7) for i in range(8)])
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 1.0)
    drone(tr, "pad", "strings", roots, range(12, 36), (3, 5, 7), 0, 0.5)
    DL, D, T, P = tr.kit("dagu_low", lambda r: dagu(r, True)), tr.kit("dagu", dagu), tr.kit("tanggu", tanggu), \
        tr.kit("paigu", paigu)
    tr.pattern("dagu_low", DL, ["X.......X.......", "X.......X.....x."], range(0, 4))
    tr.pattern("dagu_low", DL, ["X..x..X...x.X...", "X..x..X.X..x.X.x"], range(4, 12))
    tr.pattern("dagu", D, ["....X.......X.x."], range(4, 12))
    tr.pattern("paigu", P, ["x.x.xxx.x.x.xxx."], range(4, 12))
    tr.pattern("dagu_low", DL, ["X.......X..x....", "X.......X..x..x."], range(12, 20))
    tr.pattern("tanggu", T, ["....x.......x...", "....x.......x.xx"], range(12, 20))
    tr.pattern("paigu", P, ["x.o.x.o.x.o.x.o."], range(12, 20), 0.7)
    tr.pattern("dagu_low", DL, ["X..x..X...x.X...", "X..x..X.X..x.X.x"], range(20, 36))
    tr.pattern("dagu", D, ["....X.......X.x.", "....X..x....X.xx"], range(20, 36))
    tr.pattern("tanggu", T, ["..x...x...x...x."], range(28, 36))
    tr.pattern("paigu", P, ["x.x.xxx.x.x.xxx.", "xxx.xxx.x.xxxxxx"], range(20, 36))
    tr.pattern("dagu_low", DL, ["X..x..X...x.X...", "X..x..X.X..x.X.x"], range(36, 40))
    for b in (11, 19, 27):
        tr.roll("tanggu", T, bar(b) + 2, 2, 4, 10, 0.3, 1.0)
    tr.roll("dagu", D, bar(35), 4, 3, 12, 0.3, 1.1)
    tr.roll("dagu", D, bar(39), 4, 3, 12, 0.2, 1.1)
    G = tr.kit("biggong", lambda r: big_gong(r, 50.0, 7.0), 2)
    for b in (0, 12, 28):
        tr.hit("gong", G[b % 2], bar(b), 1.0)
    for b in (28, 32):  # the opera gong sagging down as the climb starts and turns
        tr.hit("metal", tr.kit("daluo", daluo, 2)[b % 2], bar(b), 0.9)
    N = tr.kit("nao", nao, 2)
    for b in list(range(4, 36, 4)) + list(range(30, 36, 2)):
        tr.hit("metal", N[b % 2], bar(b), 0.8)
    tr.pattern("metal", tr.kit("boc", lambda r: bo(r, True)), ["....x.......x..."], range(20, 36), 0.5)
    return [tr, sudden_death("volcano_rim", bpm, bars, roots, "war")]


def lantern_raft() -> list[Track]:
    """Lantern Raft: a festival night on the water. C zhi, 116 BPM, 32 bars.
    Lion-dance drums with offbeat cymbals and small gongs, a bright dizi tune,
    erhu and sheng in the middle, lantern bells, a big gong at the tag."""
    bpm, bars = 116, 32
    roots = roots_of("C C C C  C C F F G G C C  A A D D F F G G  C C F F G G C C  C G C C")
    tr = Track("lantern_raft", bpm, bars)
    stems(tr, dizi=1.0, erhu=0.9, pipa=0.45, guzheng=0.4, yangqin=0.5, bass=0.75, sheng=0.4, dagu=0.38, tanggu=0.4,
          metal=0.35, metal_luo=0.3, gong=0.5, bells=0.25)
    a = seq("C6:.5 D6:.5 F6 G6:.5 A6:.5 G6 | F6:.5 D6:.5 C6:2!t - | G5:.5 A5:.5 C6:.5 D6:.5 C6:.5 A5:.5 G5"
            " | A5:.5 C6:.5 D6:.5 F6:.5 D6:2 | C6:.5 D6:.5 F6 A6:.5 G6:.5 F6 | D6:.5 F6:.5 G6:.5 F6:.5 D6:2!t"
            " | G6:.5 F6:.5 D6:.5 C6:.5 D6:.5 F6:.5 D6 | C6:2!v -:2", bars=8)
    tr.lead("dizi", "dizi", moved(a, bar(4)))
    tr.lead("dizi", "dizi", moved(flagged(a, "g", 5), bar(20)))
    tr.pluck("yangqin", "yangqin", moved(octave(a, -1), bar(20)), 0.8)
    tr.lead("erhu", "erhu", seq("A4:2!s C5 D5 | C5:1.5 A4:.5 G4:2 | D5:2 F5 G5 | A5:3!v G5 | F5:1.5 G5:.5 A5 C6"
                                " | A5:2 G5 F5 | G5:2!v D5 F5 | G5:4!v", bar(12), bars=8))
    tr.lead("dizi", "dizi", seq("-:2 A5:2!t | -:4 | -:2 D6:2!t | -:4 | -:2 C6:2!t | -:4 | -:2 A5:2!t | -:4",
                                bar(12), 0.6, bars=8), 0.8)
    tr.lead("dizi", "dizi", seq("C6!a G5!a C6!a D6:.5 F6:.5 | G6:4!t | A6:.5 G6:.5 F6:.5 D6:.5 C6:2 | C6!a -:3",
                                bar(28), bars=4))
    for b in range(12, 20):
        r = roots[b] + 24
        tr.pluck("pipa", "pipa", [Note(bar(b), 1.75, (r,), "m", .7), Note(bar(b) + 2, 1.75, (step(r, 2),), "m", .6)])
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1, (r,), ""), Note(bar(b) + 1, 1, (step(r, 3),), "k", .7),
                                  Note(bar(b) + 2, 1, (r + 12,), "k", .8), Note(bar(b) + 3, 1, (step(r, 3),), "k", .7)])
        rr = roots[b] + 12
        tr.pluck("guzheng", "guzheng", [Note(bar(b) + x, .5, (rr, step(rr, 2), step(rr, 3)), "k", .8)
                                        for x in (0.5, 1.5, 2.5, 3.5)], strum=0.008)
    drone(tr, "sheng", "sheng", roots, list(range(12, 28)), (3, 5, 7), 0, 1.0, attack=0.3)
    D, T = tr.kit("dagu", dagu), tr.kit("tanggu", tanggu)
    tr.pattern("dagu", D, ["X...x.x.X...x.x.", "X...x.x.X.x.X.xx"], range(bars))
    tr.pattern("tanggu", T, ["..x...x...x.x.x."], range(4, bars))
    tr.pattern("metal", tr.kit("boc", lambda r: bo(r, True)), ["..x...x...x...x."], range(bars), 0.8)
    tr.pattern("metal_luo", tr.kit("xiaoluo", xiaoluo, 3), ["x.......x.......", "x.......x...x..."], range(bars), 0.8)
    G = tr.kit("biggong", lambda r: big_gong(r, 62.0, 6.0), 2)
    for b in (0, 8, 16, 24):
        tr.hit("gong", G[b // 8 % 2], bar(b), 0.8)
    tr.hit("gong", G[0], bar(31), 1.0)
    N = tr.kit("nao", nao, 2)
    for b in (4, 12, 20, 28, 31):
        tr.hit("metal", N[b % 2], bar(b), 0.8)
    tr.roll("tanggu", T, bar(11) + 2, 2, 4, 10, 0.3, 1.0)
    tr.roll("tanggu", T, bar(27) + 2, 2, 4, 10, 0.3, 1.0)
    sparkle(tr, "bells", range(bars), (0, 2), 14, 18, 1.2)
    return [tr, sudden_death("lantern_raft", bpm, bars, roots)]


def title() -> list[Track]:
    """Main theme (menu/title): heroic. D yu, 100 BPM, 32 bars. The Tiger call
    in full on erhu and dizi in octaves over marching dagu and a pipa ostinato;
    a guzheng/dizi call-and-response; a unison stab break; a drum roll and
    glissando that land on the gong at the top of the loop."""
    bpm, bars = 100, 32
    roots = roots_of("D D C A D F G D  F F G A C C F D  D D C A D F G D  D D F F G A  A A")
    tr = Track("title", bpm, bars)
    stems(tr, erhu=1.0, dizi=0.75, guzheng=0.9, guzheng_arp=0.4, pipa=0.45, bass=0.9, dagu=0.6, tanggu=0.45,
          rim=0.25, metal=0.35, gong=0.6, pad=0.45, sheng=0.35)
    a = seq(CALL + " | C5:.5 D5:.5 F5 G5:.5 F5:.5 D5 | C5:.5 A4:.5 C5:.5 D5:.5 A4:2"
            " | D5:.5 F5:.5 G5 A5:.5 C6:.5 D6 | F6:.5 D6:.5 C6:.5 A5:.5 C6:2"
            " | A5:.5 G5:.5 F5:.5 G5:.5 A5 C6:.5 A5:.5 | G5:1.5 F5:.5 D5:2", bars=8)
    tr.lead("erhu", "erhu", octave(a, -1), 0.9)
    tr.lead("dizi", "dizi", a, 0.8)
    tr.lead("erhu", "erhu", moved(octave(a, -1), bar(16)), 1.0)
    tr.lead("dizi", "dizi", moved(flagged(a, "g", 6), bar(16)), 1.0)
    tr.pluck("guzheng", "guzheng", seq("F5:.5 G5:.5 A5 C6:.5 D6:.5 C6 | A5:.5 G5:.5 F5:2!v -", bar(8), bars=2))
    tr.lead("dizi", "dizi", seq("C6:.5 A5:.5 G5:.5 A5:.5 C6!t D6 | C6:.5 A5:.5 G5 A5:2", bar(10), bars=2))
    tr.pluck("guzheng", "guzheng", seq("C5:.5 D5:.5 F5 G5:.5 A5:.5 G5 | F5:.5 D5:.5 C5:2!v -", bar(12), bars=2))
    tr.lead("dizi", "dizi", seq("D5:.25 F5:.25 G5:.25 A5:.25 C6:.5 D6:.5 C6:.5 A5:.5 G5:.5 A5:.5 | C6 D6:3!v",
                                bar(14), bars=2))
    tr.lead("erhu", "erhu", seq("A4:4 | C5:2 A4:2 | D5:4 | C5:2 D5:2 | A4:4 | G4:4 | A4:4 | D5:4!v", bar(8), 0.55,
                                bars=8), 0.7)
    # break: the call's rhythm as unison stabs, then the erhu and dizi wail over a roll
    stabs = [0, .5, 1, 2, 2.5, 3]
    D, T = tr.kit("dagu", dagu), tr.kit("tanggu", tanggu)
    BOc, N = tr.kit("boc", lambda r: bo(r, True)), tr.kit("nao", nao, 2)
    for b, pts in ((24, stabs), (25, [0, .5, 1]), (26, stabs), (27, [0, .5, 1])):
        r = roots[b] + 24
        for x in pts:
            tr.hit("dagu", D[0], bar(b) + x, 1.0)
            tr.hit("metal", BOc[int(x * 2) % len(BOc)], bar(b) + x, 0.7)
            tr.pluck("pipa", "pipa", [Note(bar(b) + x, .5, (r, step(r, 3), r + 12), "k", 1.0)], 2.0, strum=0.012)
            tr.pluck("bass", "ruan", [Note(bar(b) + x, .5, (roots[b] - 12,), "k")])
        tr.lead("dizi", "dizi", [Note(bar(b) + x, 0.45, (step(midi("D5"), i + (b - 24) // 2),), "a", 1.0)
                                 for i, x in enumerate(pts)], 0.9)
    tr.lead("erhu", "erhu", seq("A4:4!s | C5:2 D5:2!v", bar(28), bars=2))
    tr.lead("dizi", "dizi", seq("A5:4!t | C6:2 D6:2!t", bar(28), bars=2))
    tr.lead("erhu", "erhu", seq("A4:8!v", bar(30)), 0.8)
    tr.lead("dizi", "dizi", seq("A5:4!v | C6:.5 A5:.5 G5:.5 A5:.5 C6:.5 D6:.5 F6:.5 G6:.5", bar(30)), 0.9)
    tr.roll("dagu", D, bar(28), 4, 2, 4, 0.3, 0.6)
    tr.roll("dagu", D, bar(30), 8, 4, 14, 0.25, 1.1)
    tr.gliss("guzheng", "guzheng", bar(32), midi("D4"), midi("D6"), 1.0, 1.0)
    tr.hit("metal", N[0], bar(31) + 3.5, 0.5)
    # accompaniment
    ost = [(0, 5, .5), (.5, 8, .5), (1, 10, .5), (1.5, 8, .5), (2, 5, .5), (2.5, 8, .5), (3, 10, .5), (3.5, 11, .5)]
    arp(tr, "pipa", "pipa", roots, list(range(0, 8)) + list(range(16, 24)), ost, flags="k")
    arp(tr, "guzheng_arp", "guzheng", roots, range(8, 16),
        [(0, 5, 1), (.5, 7, 1), (1, 8, 1), (1.5, 10, 1), (2, 12, 1), (2.5, 10, 1), (3, 8, 1), (3.5, 7, 1)])
    for b in range(28):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), 1, (r,), ""), Note(bar(b) + 1.5, .5, (r,), "k", .6),
                                  Note(bar(b) + 2, 1, (step(r, 3),), "", .8), Note(bar(b) + 3, 1, (r + 12,), "k", .6)])
    drone(tr, "pad", "strings", roots, range(32), (0, 3), -1, 0.7)
    drone(tr, "pad", "strings", roots, list(range(0, 8)) + list(range(16, 24)), (3, 5, 7), 0, 0.6)
    drone(tr, "sheng", "sheng", roots, range(16, 24), (5, 7, 8), 0, 1.0)
    # drums: a march
    tr.pattern("dagu", D, ["X.......X.x.....", "X.......X...X.x."], range(0, 8))
    tr.pattern("tanggu", T, ["....x.......x...", "....x.......x.xx"], range(0, 8))
    tr.pattern("rim", tr.kit("rim", rim), ["x.x.x.x.x.x.x.x."], range(0, 8))
    tr.pattern("dagu", D, ["X...............", "X.......x......."], range(8, 16), 0.8)
    tr.pattern("tanggu", T, ["........x.......", "........x...x..."], range(8, 16), 0.8)
    tr.pattern("dagu", D, ["X.......X.x.....", "X.....x.X...X.x."], range(16, 24))
    tr.pattern("tanggu", T, ["....x.......x...", "....x..x....x.xx"], range(16, 24))
    tr.pattern("rim", tr.kit("rim", rim), ["x.xxx.x.x.xxx.x."], range(16, 24))
    tr.roll("tanggu", T, bar(7) + 2, 2, 4, 9, 0.3, 0.9)
    tr.roll("tanggu", T, bar(15) + 2, 2, 4, 9, 0.3, 0.9)
    tr.roll("tanggu", T, bar(23) + 2, 2, 4, 9, 0.3, 0.9)
    G = tr.kit("biggong", lambda r: big_gong(r, 55.0, 7.0), 2)
    tr.hit("gong", G[0], bar(0), 1.0)
    tr.hit("gong", G[1], bar(16), 0.9)
    for b in (0, 8, 16):
        tr.hit("metal", N[b // 8 % 2], bar(b), 0.8)
    for b in range(16, 24, 2):
        tr.hit("metal", tr.kit("bo", bo, 2)[b % 2], bar(b) + 2, 0.4)
    return [tr]


def select() -> list[Track]:
    """Character select (the Room): light, bouncy anticipation under the UI.
    D yu, 112 BPM, 28 bars. Guzheng and dizi trade the Tiger call over a pipa
    ostinato, ruan bass, muyu and light drums."""
    bpm, bars = 112, 28
    roots = roots_of("D D C C  D D F F G G C D  F F G G A A C C  D D F F G G C D")
    tr = Track("select", bpm, bars)
    stems(tr, guzheng=1.0, dizi=0.8, pipa=0.4, pipa_lead=0.6, bass=0.85, tanggu=0.35, muyu=0.25, rim=0.2, pad=0.35,
          metal=0.2)
    gz = seq(CALL + " | -:4 | -:4 | G5:.5 A5:.5 C6 D6:.5 F6:.5 D6 | C6:.5 A5:.5 G5:2 - | -:4 | -:4", bars=8)
    dz = seq("-:4 | -:4 | F5:.5 G5:.5 A5:.5 C6:.5 D6 C6 | A5:2!t -:2 | -:4 | -:4"
             " | C6:.5 D6:.5 C6:.5 A5:.5 G5 F5 | D5:4!v", bars=8)
    tr.pluck("guzheng", "guzheng", moved(gz, bar(4)))
    tr.lead("dizi", "dizi", moved(dz, bar(4)))
    tr.pluck("guzheng", "guzheng", moved(gz, bar(20)))
    tr.pluck("pipa_lead", "pipa", moved(octave(gz, -1), bar(20)))
    tr.lead("dizi", "dizi", moved(flagged(dz, "g", 4), bar(20)))
    tr.lead("dizi", "dizi", seq("A5:1.5 C6:.5 D6 C6 | A5:2!v G5:2 | C6:1.5 D6:.5 F6 D6 | C6:4!t"
                                " | D6 C6 A5 G5 | A5:1.5 G5:.5 F5:2 | G5 A5 C6 D6 | C6:4!v", bar(12), bars=8))
    tr.pluck("guzheng", "guzheng", soft(seq("-:3 F5:.5 G5:.5 | A5:4!m | -:3 A5:.5 C6:.5 | D6:2!b C6:2"
                                            " | -:4 | -:2 D5:.5 F5:.5 G5 | -:4 | -:2 G5:.5 A5:.5 G5", bar(12)), 0.7))
    ost = [(0, 5, .5), (.5, 8, .5), (1, 7, .5), (1.5, 8, .5), (2, 5, .5), (2.5, 8, .5), (3, 7, .5), (3.5, 10, .5)]
    arp(tr, "pipa", "pipa", roots, range(bars), ost, flags="k")
    for b in range(bars):
        r = roots[b] - 12
        tr.pluck("bass", "ruan", [Note(bar(b), .75, (r,), ""), Note(bar(b) + .75, .75, (r,), "k", .6),
                                  Note(bar(b) + 1.5, 1, (step(r, 3),), "k", .8), Note(bar(b) + 2.5, .5, (r,), "k", .6),
                                  Note(bar(b) + 3, 1, (step(r, 5),), "k", .7)])
    drone(tr, "pad", "strings", roots, range(bars), (0, 3), -1, 0.7)
    drone(tr, "pad", "strings", roots, range(12, 20), (3, 5, 7), 0, 0.6)
    T = tr.kit("tanggu", tanggu)
    tr.pattern("tanggu", T, ["x.....x...x.....", "x.....x...x...x."], range(4, bars))
    tr.pattern("muyu", tr.kit("muyu", lambda r: muyu(r, 880.0)), ["x.x.x.x.x.x.x.x.", "x.x.x.x.x.x.xxx."], range(bars), 0.7)
    tr.pattern("rim", tr.kit("rim", rim), ["....x.......x..."], range(4, bars))
    tr.roll("tanggu", T, bar(11) + 3, 1, 4, 8, 0.3, 0.8)
    tr.roll("tanggu", T, bar(27) + 3, 1, 4, 8, 0.3, 0.8)
    for b in (4, 12, 20):
        tr.hit("metal", tr.kit("bo", bo, 2)[b % 2], bar(b), 0.7)
    return [tr]


def victory() -> list[Track]:
    """Victory fanfare (match end): a one-shot, about 8 s. F gong, 112 BPM. A drum
    roll and crash, then the Tiger call in F gong on dizi and erhu in octaves,
    rising to a held F6 on a big gong, a glissando and a sheng chord."""
    tr = Track("victory", 112, 3, pad=2.2)
    stems(tr, dizi=1.0, erhu=1.0, pipa=0.6, guzheng=0.6, bass=0.9, sheng=0.5, dagu=0.7, metal=0.4, gong=0.6)
    D = tr.kit("dagu", dagu)
    N = tr.kit("nao", nao, 2)
    tr.hit("metal", N[0], 0, 0.9)
    tr.hit("metal", tr.kit("xiaoluo", xiaoluo, 1)[0], 0, 0.8)
    tr.hit("dagu", D[0], 0, 1.0)
    tr.roll("dagu", D, 0.25, 0.75, 6, 14, 0.3, 0.9)
    tune = seq("F5:.5 G5:.5 A5 C6:.5 D6:.5 C6 | D6:.5 F6:.5 G6 F6:3!v", 1.0)
    tr.lead("dizi", "dizi", tune)
    tr.lead("erhu", "erhu", octave(tune, -1))
    tr.pluck("pipa", "pipa", flagged(octave(tune, -1)[:-1], "k") + [Note(7.0, 2.5, (midi("F5"),), "m", 0.8)])
    for x in (1, 2, 3, 4, 5, 6):
        tr.hit("dagu", D[x % len(D)], x, 0.8 if x % 2 else 1.0)
    tr.hit("dagu", D[0], 7, 1.2)
    tr.hit("metal", N[1], 7, 1.0)
    tr.hit("gong", big_gong(tr.rng, 58.0, 6.0), 7, 1.0)
    tr.gliss("guzheng", "guzheng", 7, midi("F4"), midi("F6"), 0.6, 1.0)
    tr.pad("sheng", "sheng", [(7, 3.5, (midi("F4"), midi("C5"), midi("F5"), midi("A5")))])
    for x, m in ((1, "F2"), (3, "C3"), (5, "D3"), (7, "F2")):
        tr.pluck("bass", "ruan", [Note(x, 2 if x < 7 else 3, (midi(m),), "")])
    return [tr]


# ======================================================================================
# LAO-9000, the Giant AI: chiptune voices
# ======================================================================================
#
# The Giant AI's fight is ink-wash instruments against an old games console:
# band-limited pulse and triangle waves whose pitch and volume move in video-frame
# steps (CHIP_FRAME), a 15-bit LFSR noise channel for the drums, and bitcrushed
# gongs. Everything below is still plain numpy with fixed seeds.

CHIP_FRAME = 1.0 / 60.0  # the old consoles updated pitch and volume once per video frame
CHIP_STEPS = 15          # and had 16 volume levels


def frame_hold(x: np.ndarray, rate: float = 1.0 / CHIP_FRAME) -> np.ndarray:
    """Sample-and-hold at `rate` Hz: the console's stepped pitch and volume."""
    k = max(1, int(round(SR / rate)))
    return np.repeat(x[::k], k)[: len(x)]


def chip_env(env: np.ndarray) -> np.ndarray:
    """A volume envelope quantised to 16 levels and held per frame, with a 1.5 ms
    edge so the steps tick rather than click."""
    return smooth(np.round(frame_hold(np.clip(env, 0, 1)) * CHIP_STEPS) / CHIP_STEPS, 0.0015)


def chip_wave(m: np.ndarray, shape: str, duty: float = 0.5, top: float = 7000.0) -> np.ndarray:
    """Band-limited console waveform following a midi contour: 'pulse' (duty 0.5
    is the square, 0.25 and 0.125 the thinner, nasal pulses) or 'triangle'.
    Harmonics fade out towards `top` Hz, so nothing aliases."""
    f = hz(m)
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros(len(m))
    lo = max(float(np.min(f)), 20.0)
    for k in range(1, int(top / lo) + 2):
        if shape == "triangle":
            if k % 2 == 0:
                continue
            a = 8.0 / (math.pi ** 2 * k * k) * (-1) ** ((k - 1) // 2)
            term = np.sin(k * ph)
        else:
            a = 2.0 / (k * math.pi) * math.sin(k * math.pi * duty)
            term = np.cos(k * ph)
        if abs(a) < 1e-9:
            continue
        mask = np.clip((top - k * f) / 1500.0, 0, 1)
        if not mask.any():
            break
        out += a * mask * term
    return out


def chip_phrase(evs: list[Event], n: int, rng: np.random.Generator, duty: float = 0.5,
                top: float = 7000.0) -> np.ndarray:
    """A console lead: no portamento, a quick delayed vibrato, pitch and volume
    in frame steps (so a fall 'd' steps down like an 8-bit 'wah-wah')."""
    m, env, _ = lead_contour(evs, n, rng, glide=0.0, vib_cents=22.0, vib_rate=6.5, vib_delay=0.2,
                             attack=0.004, release=0.07, rearticulate=0.55, scale_step=step)
    return chip_env(env) * chip_wave(frame_hold(m), "pulse", duty, top)


LEADS["square"] = lambda evs, n, rng: chip_phrase(evs, n, rng, 0.5)
LEADS["pulse"] = lambda evs, n, rng: chip_phrase(evs, n, rng, 0.125, 8000.0)


def chipbass(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    """The console's triangle bass with a little 25 % pulse on top for bite."""
    n = int((dur + 0.04) * SR)
    t = tax(n)
    mm = np.full(n, float(m))
    tone = chip_wave(mm, "triangle", top=5000.0) + 0.28 * chip_wave(mm, "pulse", 0.25, top=2500.0)
    hold = dur * (0.62 if "k" in flags else 0.92)
    env = (1 - 0.35 * np.clip(t / max(hold, 1e-3), 0, 1)) * (t < hold)
    return chip_env(env) * tone


def chippluck(m: int, dur: float, vel: float, flags: str, seed: int) -> np.ndarray:
    """A short 25 % pulse note that decays in volume steps: arpeggios, blips."""
    ring = min(0.6, dur + 0.12)
    n = int(ring * SR)
    t = tax(n)
    env = np.exp(-t / (0.05 if "k" in flags else 0.16))
    return chip_env(env) * chip_wave(np.full(n, float(m)), "pulse", 0.25, top=6500.0)


PLUCKS["chipbass"] = chipbass
PLUCKS["chippluck"] = chippluck


def chip_chord(ms: tuple[int, ...], dur: float, rate: float = 40.0, duty: float = 0.25) -> np.ndarray:
    """The console's chord: one voice racing round the chord's notes `rate` times a
    second (the trick every 8-bit soundtrack uses for harmony)."""
    n = int(dur * SR)
    t = tax(n)
    idx = (t * rate).astype(int) % len(ms)
    m = np.asarray(ms, float)[idx]
    env = 0.75 + 0.25 * np.exp(-t / 0.12)
    env *= np.clip((dur - t) / 0.03, 0, 1)
    return chip_env(env) * chip_wave(m, "pulse", duty, top=6000.0)


_LFSR: dict[bool, np.ndarray] = {}


def lfsr(short: bool) -> np.ndarray:
    """The noise channel's 15-bit shift register as +-1: long mode hisses,
    short mode (feedback from bit 6) loops after 93 steps and rings metallic."""
    if short not in _LFSR:
        reg, tap, out = 1, 6 if short else 1, np.empty(32767)
        for i in range(32767):
            fb = (reg ^ (reg >> tap)) & 1
            reg = (reg >> 1) | (fb << 14)
            out[i] = 1.0 - 2.0 * (reg & 1)
        _LFSR[short] = out
    return _LFSR[short]


def chip_noise(rng: np.random.Generator, n: int, clock: float, short: bool = False) -> np.ndarray:
    seq_ = lfsr(short)
    return seq_[(np.arange(n) * clock / SR + rng.integers(0, len(seq_))).astype(int) % len(seq_)]


def _hz_to_m(f: np.ndarray) -> np.ndarray:
    return 69.0 + 12.0 * np.log2(f / 440.0)


def chip_kick(rng) -> np.ndarray:
    """Noise-channel kit, kick: a triangle diving from 190 Hz in quarter-frame steps, a click."""
    n = int(0.24 * SR)
    t = tax(n)
    f = frame_hold(48.0 + 145.0 * np.exp(-t / 0.022), 240.0)
    body = chip_wave(_hz_to_m(f), "triangle", top=3000.0) * chip_env(np.exp(-t / 0.085))
    click = chip_noise(rng, n, 30000.0) * np.exp(-t / 0.0025)
    return body + 0.35 * click


def chip_snare(rng) -> np.ndarray:
    """Snare: LFSR noise clocked at 9 kHz in volume steps, a short triangle thump."""
    n = int(0.22 * SR)
    t = tax(n)
    hiss = chip_noise(rng, n, 9000.0) * chip_env(np.exp(-t / 0.055))
    thump = chip_wave(_hz_to_m(frame_hold(150.0 + 90.0 * np.exp(-t / 0.02), 240.0)), "triangle", top=2000.0)
    return 0.8 * hiss + 0.6 * thump * np.exp(-t / 0.035)


def chip_hat(rng, open_: bool = False) -> np.ndarray:
    """Hi-hat: full-rate noise, a few frames long; the open one in short (metallic) mode."""
    n = int((0.3 if open_ else 0.05) * SR)
    t = tax(n)
    nz = chip_noise(rng, n, 33000.0, short=open_)
    return nz * chip_env(np.exp(-t / (0.09 if open_ else 0.011)))


def crush(x: np.ndarray, bits: float, hold_hz: float) -> np.ndarray:
    """Bitcrusher: sample-and-hold at hold_hz, then quantise to `bits` (of the
    signal's own peak), so the tail breaks into grit and then cuts to silence."""
    y = frame_hold(x / (np.max(np.abs(x)) + 1e-9), hold_hz)
    q = 2.0 ** (bits - 1)
    return np.round(y * q) / q


def crushed_gong(rng, f: float = 52.0, dur: float = 5.0) -> np.ndarray:
    """The big chau gong through a 6-bit, 11 kHz crusher."""
    return crush(big_gong(rng, f, dur), 6, 11025.0)


def power_down(rng, dur: float) -> np.ndarray:
    """LAO-9000 shutting down: its chip arpeggio (D minor) sags two octaves and a
    bit in frame steps while the arpeggio slows, the bits and the sample rate drop
    out, and a last blip clicks it off."""
    n = int(dur * SR)
    t = tax(n)
    x = t / dur
    rate = 26.0 - 21.0 * x                                     # arpeggio speed, notes per second
    idx = (np.cumsum(rate) / SR).astype(int) % 3
    m = midi("D6") - 27.0 * x ** 1.5 + np.array([0.0, 3.0, 7.0])[idx]
    tone = chip_wave(frame_hold(m), "pulse", 0.25, top=8000.0)
    tone *= chip_env((1 - x) ** 0.6)
    bits = 8.0 - 5.0 * x                                       # 8 bits down to 3
    q = 2.0 ** (bits - 1)
    y = np.round(tone * 0.9 * q) / q
    sr_t = 22050.0 * (1 - x) + 2500.0 * x                      # the sample rate sinks too
    k = np.floor(np.cumsum(sr_t / SR)).astype(int)
    first = np.where(np.diff(k, prepend=-1) > 0, np.arange(n), 0)
    y = y[np.maximum.accumulate(first)]
    whirr = chip_noise(rng, n, 4000.0 * (1 - x) + 300.0, short=True) * 0.12 * (1 - x) ** 2
    tail = int(0.06 * SR)
    off = chip_wave(np.full(tail, float(midi("D3"))), "pulse", 0.5, top=3000.0) * 0.5
    return np.concatenate([y + whirr, off * np.exp(-tax(tail) / 0.02)])


PRESETS.update({
    "square": (0.2, 0.22, (("hp", 220, 2), ("peak", 3000, -5, 1.6), ("lp", 6500, 2)), 0.0),
    "pulse": (-0.3, 0.25, (("hp", 300, 2), ("peak", 3000, -5, 1.6), ("lp", 7000, 2)), 0.0),
    "chippluck": (0.15, 0.4, (("hp", 250, 2), ("peak", 3000, -6, 1.6), ("lp", 4500, 2)), 0.0),
    "chipbass": (0.0, 0.04, (("hp", 35, 2), ("peak", 170, -4, 1.2), ("lp", 2400, 2)), 0.0),
    "chiparp": (0.35, 0.3, (("hp", 300, 2), ("peak", 3000, -6, 1.6), ("lp", 5000, 2)), 0.0),
    "blips": (0.0, 0.4, (("hp", 600, 2), ("peak", 3200, -5, 1.4), ("lp", 7000, 2)), 0.0),
    "kick": (0.0, 0.05, (("hp", 35, 2), ("lp", 4000, 2)), 1.1),
    "snare": (0.05, 0.12, (("hp", 140, 2), ("peak", 3200, -5, 1.4), ("lp", 7500, 2)), 1.0),
    "hat": (0.3, 0.08, (("hp", 5000, 2), ("lp", 10000, 2)), 0.0),
    "crush": (0.0, 0.3, (("hp", 40, 2), ("peak", 3200, -4, 1.5), ("lp", 6500, 3)), 0.0),
})

# ======================================================================================
# LAO-9000, the Giant AI: the music
# ======================================================================================
#
# D yu (the main theme's mode) at 160 BPM, 4/4: one bar is exactly 1.5 s =
# 66150 samples, so every AI track lines up on the same bar grid. The three phase
# loops are 32 bars (48 s) with the same bar roots, so MusicPlayer can switch
# phases mid-loop at the same playback position; the desperation loop is 10 bars
# (15 s, the length of the countdown), entered on the bar.

AI_BPM = 160
AI_BARS = 32
AI_ROOTS = roots_of("D D C D  D D C A  F F G G  A A C A  D D C D  D D C A  G G A A  F F C C")

# The AI's own figure, its smug answer to the Tiger call: the playground taunt
# ("nyah nyah": sol mi la sol mi) on the pentatonic, C A D C A, three beats.
TAUNT = "C6:.5 A5:.5 D6:.5 C6:.5 A5:1"

# A (bars 1-8): the Tiger call on the square lead, the AI's taunts answer it, then
# the call a step higher up to F6 and a falling close.
AI_THEME = ("D5:.5 F5:.5 G5 A5:.5 C6:.5 A5 | G5:.5 F5:.5 D5:2 - | -:4 | -:4"
            " | F5:.5 G5:.5 A5 C6:.5 D6:.5 C6 | D6:.5 F6:.5 D6 C6:2"
            " | C6:.5 A5:.5 G5 F5:.5 G5:.5 A5 | G5:.5 F5:.5 D5:3")
AI_TAUNTS_A = TAUNT + " -:1 | C6:.25 C6:.25 A5:.5 D6:.5 C6:.5 A5:2!d"
# B (bars 9-16): the erhu's tune over F G A, the Chinese side of the duel.
AI_ERHU_B = ("F5:1.5!s G5:.5 A5 C6 | D6:3!v C6 | A5:1.5 G5:.5 A5 C6 | G5:4!v"
             " | A5:1.5 C6:.5 D6 F6 | G6:2!v F6 D6 | C6:1.5 D6:.5 C6 A5 | A5:4!v")
# its counter-melody (phase 2 on the square, phase 3 on the dizi): long notes against the erhu
AI_COUNTER_B = "C6:2 A5:2 | F5:2 G5 A5 | D6:2 C6:2 | D6:2 C6 A5 | C6:2 D6:2 | D6:2 C6 A5 | G5:2 A5:2 | C6:2 D6:2"
# C (bars 25-32): the AI taunts, climbing a step each time; the guzheng answers
# with the Tiger call's opening; then a chip run to the top and a smug fall.
AI_GUZ_ANSWER = "D5:.5 F5:.5 G5 A5:2!b"
AI_RUN = "D5:.25 F5:.25 G5:.25 A5:.25 C6:.25 D6:.25 F6:.25 G6:.25 A6:2!d"
AI_ERHU_C = "G5:4!v | A5:2 C6:2 | C6:4!v | D6:2 C6:2 | A5:4!v | C6:2 A5:2 | G5:4!v | G5:2 A5:2"

BASS_8THS = [(0, 0, .5), (.5, 5, .5), (1, 3, .5), (1.5, 5, .5), (2, 0, .5), (2.5, 5, .5), (3, 3, .5), (3.5, 4, .5)]
BASS_16THS = [(i * 0.25, (0, 5, 3, 5)[i % 4], 0.25) for i in range(16)]
GUZ_8THS = [(0, 0, .5), (.5, 3, .5), (1, 5, .5), (1.5, 6, .5), (2, 7, .5), (2.5, 6, .5), (3, 5, .5), (3.5, 3, .5)]


def chord_bars(tr: Track, stem: str, roots: list[int], bars: range, gain: float = 1.0, beats: float = 4.0) -> None:
    """The console chord (root and the next three pentatonic steps up, racing) per bar."""
    for b in bars:
        r = roots[b % len(roots)] + 24
        tr.add(stem, level(chip_chord((r, step(r, 1), step(r, 3), step(r, 5)), beats * tr.beat_s)), bar(b),
               gain, jitter=0.0)


def data_blips(tr: Track, stem: str, bars: range, per_bar: tuple[int, int], lo: int, hi: int,
               gain: float = 1.0) -> None:
    """The AI thinking: scattered staccato chip blips on 16ths, high on the ladder."""
    for b in bars:
        for _ in range(int(tr.rng.integers(per_bar[0], per_bar[1] + 1))):
            beat = bar(b) + 0.25 * int(tr.rng.integers(0, 16))
            m = ladder(int(tr.rng.integers(lo, hi + 1)))
            tr.pluck(stem, "chippluck", [Note(beat, 0.25, (m,), "k", tr.rng.uniform(0.4, 1.0))], gain,
                     pan=float(tr.rng.uniform(-0.6, 0.6)))


def ai_phase(phase: int) -> list[Track]:
    """The fight loops, phases 1-3 (shared recipe; each phase adds to the last)."""
    bpm, bars, roots = AI_BPM, AI_BARS, AI_ROOTS
    tr = Track(f"ai_phase{phase}", bpm, bars)
    p2, p3 = phase >= 2, phase >= 3
    stems(tr, square=1.4, pulse=1.0, erhu=1.3, erhu_lo=0.85, dizi=1.0, guzheng=0.9, chipbass=0.5,
          chiparp=0.4, blips=0.5, kick=0.75, snare=0.6, hat=0.22, dagu=0.5, tanggu=0.4, paigu=0.3,
          metal=0.35, crush=0.5, sheng=0.35)
    # --- the leads ---------------------------------------------------------------------
    theme = seq(AI_THEME, bars=8)
    taunts = seq(AI_TAUNTS_A, bar(2), bars=2)
    for at in (0, 16):  # A and A'
        tr.lead("square", "square", moved(theme, bar(at)))
        tr.lead("pulse", "pulse", moved(taunts, bar(at)))
        if p2 or at == 16:  # the erhu shadows the square an octave down (phase 1: only the second half of A')
            low = [n for n in octave(theme, -1) if p2 or n.beat >= bar(4)]
            tr.lead("erhu_lo", "erhu", moved(low, bar(at)), 0.9)
        if p3:  # and the dizi joins the square in unison, the full band
            tr.lead("dizi", "dizi", moved(theme, bar(at)), 0.8)
            tr.pluck("guzheng", "guzheng", moved(flagged(octave(taunts, -1), "k"), bar(at)), 0.8)
    tr.lead("erhu", "erhu", seq(AI_ERHU_B, bar(8), bars=8))
    for b in (11, 15):
        tr.lead("pulse", "pulse", seq("-:1 " + TAUNT, bar(b), bars=1), 0.85)
    if p2:
        counter = seq(AI_COUNTER_B, bar(8), bars=8)
        if p3:
            tr.lead("dizi", "dizi", counter, 0.85)
            tr.lead("square", "square", octave(seq(AI_ERHU_B, bar(8), bars=8), -1), 0.6)
        else:
            tr.lead("square", "square", counter, 0.75)
    for i, b in enumerate((24, 26, 28)):
        tr.lead("pulse", "pulse", shift(seq(TAUNT, bar(b)), i), 1.0)
        tr.pluck("guzheng", "guzheng", shift(seq(AI_GUZ_ANSWER, bar(b + 1), bars=1), i), 1.1)
    tr.lead("pulse", "pulse", shift(seq(TAUNT, bar(30)), 3), 1.0)
    tr.lead("square", "square", seq(AI_RUN, bar(31), bars=1), 0.9)
    if p2:
        tr.lead("erhu", "erhu", seq(AI_ERHU_C, bar(24), bars=8), 0.75)
    if p3:
        tr.lead("dizi", "dizi", seq(AI_ERHU_C, bar(24), bars=8), 0.6)
    # --- harmony -------------------------------------------------------------------------
    arp(tr, "chipbass", "chipbass", roots, range(bars), BASS_16THS if p3 else BASS_8THS, -1, flags="k")
    if p2:
        arp(tr, "guzheng", "guzheng", roots, range(bars), GUZ_8THS, 1, 0.45)
        chord_bars(tr, "chiparp", roots, range(bars) if p3 else range(8, 16), 1.0)
        chord_bars(tr, "chiparp", roots, range(24, 32), 0.9)
        data_blips(tr, "blips", range(24, 32), (1, 3), 12, 18)
    else:
        data_blips(tr, "blips", range(24, 32), (0, 2), 12, 18, 0.8)
    if p3:
        drone(tr, "sheng", "sheng", roots, range(bars), (0, 3, 5), 1, 1.0)
    # --- drums -----------------------------------------------------------------------------
    K, S, H = tr.kit("chip_kick", chip_kick), tr.kit("chip_snare", chip_snare), tr.kit("chip_hat", chip_hat)
    HO = tr.kit("chip_hat_open", lambda r: chip_hat(r, True), 2)
    if p3:  # double time: kick on every beat, the snare on every off-beat
        tr.pattern("kick", K, ["X...X...X...X...", "X...X...X..xX.x."], range(bars))
        tr.pattern("snare", S, ["..X...X...X...X.", "..X...X...X..xX."], range(bars))
        tr.pattern("hat", H, ["XxxxXxxxXxxxXxxx"], range(bars))
    elif p2:
        tr.pattern("kick", K, ["X.....x.X.x.....", "X.....x.X...x.x."], range(bars))
        tr.pattern("snare", S, ["....X.......X...", "....X..o....X.x."], range(bars))
        tr.pattern("hat", H, ["xoxoxoxoxoxoxoxo"], range(bars))
    else:
        tr.pattern("kick", K, ["X.......X.x.....", "X.......X.....x."], range(bars))
        tr.pattern("snare", S, ["....X.......X..."], range(bars))
        tr.pattern("hat", H, ["x.x.x.x.x.x.x.x."], range(bars))
    for b in range(3, bars, 4):
        tr.hit("hat", HO[b // 4 % 2], bar(b) + 3.5, 0.8)
    fills = (7, 15, 23, 31) if p2 else (15, 31)
    for b in fills:
        tr.roll("snare", S, bar(b) + 2, 2, 4, 8, 0.35, 1.0)
    if p2:
        D, T, P = tr.kit("dagu", dagu), tr.kit("tanggu", tanggu), tr.kit("paigu", paigu)
        if p3:
            tr.pattern("dagu", D, ["X..x..X.X..x..X.", "X..x..X.X..x.X.x"], range(bars))
            tr.pattern("paigu", P, ["xoxxxoxxxoxxxoxr"], range(bars), 0.8)
            tr.pattern("tanggu", T, ["..x...x...x...x."], range(bars), 0.7)
        else:
            tr.pattern("dagu", D, ["X.......X.......", "X.......X..x...."], range(bars))
            tr.pattern("paigu", P, ["..x...x...x...x."], range(bars), 0.6)
            tr.pattern("tanggu", T, ["....x.......x..."], range(16, 32), 0.6)
        tr.pattern("metal", tr.kit("boc", lambda r: bo(r, True)), ["....x.......x..."], range(bars), 0.5)
    else:
        tr.pattern("dagu", tr.kit("dagu_low", lambda r: dagu(r, True)), ["X..............."], range(0, bars, 4))
    N = tr.kit("nao", nao, 2)
    for b in range(0, bars, 4 if p3 else 8):
        tr.hit("metal", N[b // 4 % 2], bar(b), 0.8 if p3 else 0.6)
    G = tr.kit("crushgong", crushed_gong, 2)
    for b in ((0, 8, 16, 24) if p3 else (0, 16)):
        tr.hit("crush", G[b // 8 % 2], bar(b), 1.0)
    return [tr]


def ai_phase1() -> list[Track]:
    """Giant AI, phase 1: D yu, 160 BPM, 32 bars = 128 beats = 48.0 s. Driving but sparse."""
    return ai_phase(1)


def ai_phase2() -> list[Track]:
    """Giant AI, phase 2: D yu, 160 BPM, 32 bars = 128 beats = 48.0 s. Adds layers and a counter-melody."""
    return ai_phase(2)


def ai_phase3() -> list[Track]:
    """Giant AI, phase 3: D yu, 160 BPM, 32 bars = 128 beats = 48.0 s. Full band, double-time drums."""
    return ai_phase(3)


def ai_desperation() -> list[Track]:
    """Giant AI, desperation: D yu, 160 BPM, 10 bars = 40 beats = 15.0 s. The alarm loop.

    The Tiger call in double time on erhu and square, sequenced up a step a bar,
    over a ticking clock (a chip tick and a muyu tock on the beats); then two bars
    of a siren and an erhu trill on D6 with a snare roll back to the top."""
    tr = Track("ai_desperation", AI_BPM, 10)
    roots = roots_of("D D D D  D D D D  C C")
    stems(tr, erhu=1.4, dizi=0.9, square=0.8, pulse=0.9, chipbass=0.5, chiparp=0.4, blips=0.6, muyu=0.5,
          kick=0.8, snare=0.65, hat=0.24, dagu=0.5, paigu=0.3, metal=0.35, crush=0.5)
    fast = seq("D5:.25 F5:.25 G5:.5 A5:.25 C6:.25 A5:.5 G5:.25 F5:.25 D5:1 -:.5", bars=1)
    for b in range(8):
        k = b % 4
        tr.lead("erhu", "erhu", shift(moved(fast, bar(b)), k), 1.0)
        tr.lead("square", "square", shift(moved(octave(fast, -1), bar(b)), k), 0.8)
        if b >= 4:
            tr.lead("dizi", "dizi", shift(moved(fast, bar(b)), k), 0.8)
    tr.lead("erhu", "erhu", seq("D6:8!t", bar(8), bars=2), 0.9)
    tr.lead("pulse", "pulse", seq(" ".join(["A5:.5 D6:.5"] * 8), bar(8), bars=2), 0.9)  # the siren
    for b in range(8):  # the clock: tick (chip) on the beat, tock (muyu) on the off-beat
        tr.pluck("blips", "chippluck", [Note(bar(b) + x, 0.25, (midi("D7" if x == 0 else "A6"),), "k", 0.9)
                                        for x in range(4)], 1.0)
        tr.pattern("muyu", tr.kit("muyu", muyu), ["..x...x...x...x."], range(b, b + 1), 0.8)
    arp(tr, "chipbass", "chipbass", roots, range(10), BASS_16THS, -1, flags="k")
    chord_bars(tr, "chiparp", roots, range(10), 1.0)
    K, S, H = tr.kit("chip_kick", chip_kick), tr.kit("chip_snare", chip_snare), tr.kit("chip_hat", chip_hat)
    tr.pattern("kick", K, ["X...X...X...X...", "X...X...X..xX.x."], range(10))
    tr.pattern("snare", S, ["..X...X...X...X."], range(9))
    tr.pattern("hat", H, ["XxxxXxxxXxxxXxxx"], range(10))
    tr.roll("snare", S, bar(9), 4, 4, 12, 0.3, 1.1)
    tr.pattern("dagu", tr.kit("dagu_low", lambda r: dagu(r, True)), ["X..x..X.X..x..X."], range(10))
    tr.pattern("paigu", tr.kit("paigu", paigu), ["xoxxxoxxxoxxxoxr"], range(8), 0.8)
    N = tr.kit("nao", nao, 2)
    for b in (0, 4, 8):
        tr.hit("metal", N[b // 4 % 2], bar(b), 0.8)
    tr.hit("crush", crushed_gong(tr.rng), bar(0), 1.0)
    return [tr]


def ai_speech() -> list[Track]:
    """Giant AI, opening speech bed: D yu, 160 BPM, 12 bars = 48 beats = 18.0 s. Quiet and ominous.

    A low string and sheng drone on D, a soft chip arpeggio, the AI's data blips
    and a slow heartbeat on the low dagu; the Tiger call creeps by in half time on
    a low erhu (bars 5-8), and the AI's taunt answers it slowly on the square
    (bars 9-10). Mastered quieter (-20 LUFS) so the speech sits on top."""
    tr = Track("ai_speech", AI_BPM, 12)
    roots = roots_of("D D D D  D D C C  D D A A")
    stems(tr, pad=0.7, sheng=0.3, chippluck=0.55, blips=0.35, erhu=0.7, square=0.55, dagu=0.55, crush=0.35)
    drone(tr, "pad", "strings", roots, range(12), (0, 3), -1, 1.0)
    drone(tr, "sheng", "sheng", [midi("D3")], range(12), (0, 3), 0, 0.8)
    shape = [(x * 0.5, k, 0.5) for x, k in enumerate((0, 3, 4, 6, 8, 6, 4, 3))]
    arp(tr, "chippluck", "chippluck", roots, range(12), shape, 1, 1.0)
    data_blips(tr, "blips", range(12), (0, 2), 13, 19)
    call = seq(CALL, bars=2)
    slow = [Note(n.beat * 2, n.beats * 2, n.pitches, n.flags + "v", n.vel * 0.8) for n in octave(call, -1)]
    tr.lead("erhu", "erhu", moved(slow, bar(4)), 1.0)
    taunt = seq(TAUNT, bars=None)
    slow_t = [Note(n.beat * 2, n.beats * 2, n.pitches, n.flags, n.vel) for n in octave(taunt, -1)]
    slow_t[-1] = Note(slow_t[-1].beat, 3.0, slow_t[-1].pitches, "d", slow_t[-1].vel)
    tr.lead("square", "square", moved(slow_t, bar(8)), 1.0)
    tr.pattern("dagu", tr.kit("dagu_low", lambda r: dagu(r, True)), ["X..x............"], range(12), 0.7)
    tr.hit("crush", crushed_gong(tr.rng, 48.0, 6.0), bar(0), 1.0)
    return [tr]


def ai_victory() -> list[Track]:
    """Giant AI defeated: a one-shot, about 8.5 s at 160 BPM. It powers down, then the band wins.

    The AI's chip arpeggio sags and crushes into silence (beats 0-6), then a nao
    crash and the Tiger call answered upwards instead of falling, on dizi and erhu
    in octaves with pipa and dagu, to a held F6 on a big gong and a guzheng
    glissando; one last tiny falling chip blip, the AI's final word."""
    tr = Track("ai_victory", AI_BPM, 4, pad=2.6)
    stems(tr, square=0.8, pulse=0.5, dizi=1.0, erhu=1.0, pipa=0.6, guzheng=0.6, bass=0.9, sheng=0.5,
          dagu=0.7, metal=0.4, gong=0.6)
    tr.add("square", level(power_down(tr.rng, 6 * tr.beat_s), 1.2), 0, 2.4, jitter=0.0)
    D = tr.kit("dagu", dagu)
    N = tr.kit("nao", nao, 2)
    tr.roll("dagu", D, 5.0, 2.0, 4, 14, 0.2, 0.9)
    tr.hit("metal", N[0], 7, 0.9)
    tr.hit("metal", tr.kit("xiaoluo", xiaoluo, 1)[0], 7, 0.8)
    tune = seq("D5:.5 F5:.5 G5 A5:.5 C6:.5 A5 | C6:.5 D6:.5 F6:5!v", 7.0)
    tr.lead("dizi", "dizi", tune)
    tr.lead("erhu", "erhu", octave(tune, -1))
    tr.pluck("pipa", "pipa", flagged(octave(tune, -1)[:-1], "k") + [Note(12.0, 3.5, (midi("F5"),), "m", 0.8)])
    for x in (7, 8, 9, 10, 11):
        tr.hit("dagu", D[x % len(D)], x, 0.8 if x % 2 else 1.0)
    tr.hit("dagu", D[0], 12, 1.2)
    tr.hit("metal", N[1], 12, 1.0)
    tr.hit("gong", big_gong(tr.rng, 58.0, 6.0), 12, 1.0)
    tr.gliss("guzheng", "guzheng", 12, midi("F4"), midi("F6"), 0.6, 1.0)
    tr.pad("sheng", "sheng", [(12, 4.0, (midi("F4"), midi("C5"), midi("F5"), midi("A5")))])
    for x, m in ((7, "D3"), (9, "A2"), (11, "C3"), (12, "F2")):
        tr.pluck("bass", "ruan", [Note(x, 2 if x < 12 else 4, (midi(m),), "")])
    tr.lead("pulse", "pulse", seq("C5:1!d", 17.0), 0.35)
    return [tr]


# ======================================================================================
# Old Bristle, the Giant Boar: the music
# ======================================================================================
#
# The same duel as the Giant AI's fight (the chip voices above against the band)
# but earthy: a galloping chip bass, a low growling erhu, taiko stomps and opera
# gongs under the noise kit. A jue at 144 BPM, 4/4; 40 bars = 160 beats = 66.67 s
# (2 940 000 samples). Its Rage layer (boss_boar_sd) has the same length and bar
# roots, so MusicPlayer plays it in lockstep like a Sudden death layer.

BOAR_BPM = 144
BOAR_BARS = 40
BOAR_ROOTS = roots_of("A A A A  A A F G A A C G  A A F F G G C C  A A F G A A C G  A C D F G A C D  A A A A")
# The Tiger call moved to A jue (A C D F G F | D C A), answered a step lower,
# then a run up to A5.
BOAR_THEME = ("A4:.5 C5:.5 D5 F5:.5 G5:.5 F5 | D5:.5 C5:.5 A4:2 -"
              " | G4:.5 A4:.5 C5 D5:.5 F5:.5 D5 | C5:.5 A4:.5 G4:2 -"
              " | A4:.5 C5:.5 D5 F5:.5 G5:.5 A5 | C6:.5 A5:.5 G5:.5 F5:.5 G5:2"
              " | F5:.5 D5:.5 C5:.5 D5:.5 F5 G5 | A5:3!v -")
# B, the Ground Pound: the call in augmentation (twice as slow) on a low erhu,
# answered a step higher.
BOAR_ERHU_B = ("A3:1!s C4 D4:2 | F4 G4 F4:2!v | D4 C4 A3:2 | A3:2!v G3 A3"
               " | C4:1!s D4 F4:2 | G4 A4 G4:2!v | F4 D4 C4:2 | D4:4!d")
# the square's snorts over it, every other bar: a short pair off the beat
BOAR_SNORT = "-:2.5 A5:.25!k A5:.25!k -:1"
# the charge: the call's head climbing a scale step a bar, then running up to A6
BOAR_CHARGE = ("A4:.5 C5:.5 D5 F5:.5 G5:.5 F5 | C5:.5 D5:.5 F5 G5:.5 A5:.5 G5 | D5:.5 F5:.5 G5 A5:.5 C6:.5 A5"
               " | F5:.5 G5:.5 A5 C6:.5 D6:.5 C6 | G5:.25 A5:.25 C6:.25 D6:.25 F6:.5 D6:.5 C6:.5 A5:.5 G5"
               " | A5:.25 C6:.25 D6:.25 F6:.25 G6:.5 F6:.5 D6:.5 C6:.5 A5 | C6:.5!k C6:.5!k D6:.5!k D6:.5!k F6:2!d"
               " | A5:4!v")
BOAR_STAB = [0, .75, 1, 1.75, 2, 2.75, 3]   # the gallop as tutti stabs (the break)


def shockwave(dur: float, top: str = "A3", drop: float = 24.0) -> np.ndarray:
    """A Ground Pound's ring: a triangle diving `drop` semitones in frame steps."""
    n = int(dur * SR)
    t = tax(n)
    m = midi(top) - drop * (t / dur) ** 0.6
    return chip_wave(frame_hold(m), "triangle", top=3000.0) * chip_env(np.exp(-t / (0.45 * dur)))


def stab_chord(tr: Track, stem: str, root: int, beat: float, beats: float, gain: float = 1.0) -> None:
    """A short console chord stab (the root, two and three steps up)."""
    ms = (root, step(root, 2), step(root, 3))
    tr.add(stem, level(chip_chord(ms, beats * tr.beat_s, rate=50.0)), beat, gain, jitter=0.0)


def gallop_bass(tr: Track, roots: list[int], bars) -> None:
    """The triangle bass galloping: an 8th and two 16ths on every beat."""
    for b in bars:
        r = roots[b] - 12
        notes = []
        for q in range(4):
            turn = b % 2 == 1 and q == 3
            notes += [Note(bar(b) + q, .5, (r,), "", 1.0), Note(bar(b) + q + .5, .25, (r,), "k", .7),
                      Note(bar(b) + q + .75, .25, (step(r, 3) if turn else r,), "k", .8)]
        tr.pluck("chipbass", "chipbass", notes)


def boss_boar() -> list[Track]:
    """Old Bristle, the Giant Boar (Boss Rush, Bamboo Grove Shrine). A jue, 144 BPM,
    40 bars: stomp intro (1-4) · A the call on the square (5-12) · B Ground Pound,
    half time, a low erhu (13-20) · A' the square, the pulse an octave up (21-28)
    · the charge (29-36) · stomp break (37-40)."""
    bpm, bars, roots = BOAR_BPM, BOAR_BARS, BOAR_ROOTS
    tr = Track("boss_boar", bpm, bars)
    stems(tr, square=1.7, pulse=1.0, pulse_echo=0.6, erhu=1.3, chipbass=0.33, chiparp=0.55, chippluck=0.5,
          kick=0.55, snare=0.6, hat=0.24, dagu=0.38, dagu_low=0.5, metal=0.38, gong=0.5, crush=0.45, guzheng=0.6)
    tr.stem("wave", 0.0, 0.1, PRESETS["chipbass"][2], 0.6)
    theme = seq(BOAR_THEME, bars=8)
    for at in (4, 20):  # A and A'
        tr.lead("square", "square", moved(theme, bar(at)))
        tr.lead("pulse_echo", "pulse", moved(theme, bar(at) + 0.75), 0.8, pan=0.55)
    tr.lead("pulse", "pulse", moved(octave(theme, 1), bar(20)), 0.7)
    tr.lead("erhu", "erhu", seq(BOAR_ERHU_B, bar(12), bars=8), low=True)
    for b in range(12, 20, 2):
        tr.lead("square", "square", seq(BOAR_SNORT, bar(b), bars=1), 0.7)
    charge = seq(BOAR_CHARGE, bar(28), bars=8)
    tr.lead("square", "square", charge)
    tr.lead("pulse", "pulse", shift(charge, -2), 0.6)
    tr.lead("erhu", "erhu", octave(charge, -1), 0.6)
    # break: the gallop as stabs, then a pickup into the top
    for b in range(36, 40):
        for x in (BOAR_STAB if b < 39 else BOAR_STAB[:4]):
            stab_chord(tr, "chiparp", roots[b] + 12, bar(b) + x, .25, 1.6)
            tr.pluck("chipbass", "chipbass", [Note(bar(b) + x, .25, (roots[b] - 12,), "k")])
    tr.lead("square", "square", seq("A4:.25!k C5:.25!k D5:.25!k F5:.25!k", bar(39) + 3), 0.8)
    # accompaniment
    gallop_bass(tr, roots, range(36))
    for b in list(range(2, 12)) + list(range(20, 28)):  # console chords on the off-beats
        for x in (.5, 1.5, 2.5, 3.5):
            stab_chord(tr, "chiparp", roots[b] + 12, bar(b) + x, .5, 0.9)
    chord_bars(tr, "chiparp", roots, range(12, 20), 0.7)
    shape = (0, 2, 3, 5, 3, 2)
    for b in range(28, 36):  # 16th chip arps under the charge
        r = roots[b] + 12
        tr.pluck("chippluck", "chippluck", [Note(bar(b) + i / 4, .25, (step(r, shape[i % 6]),), "k",
                                                 1.0 if i % 4 == 0 else 0.7) for i in range(16)])
    # drums: the noise kit over the taiko's stomps
    K, S, H = tr.kit("chip_kick", chip_kick), tr.kit("chip_snare", chip_snare), tr.kit("chip_hat", chip_hat)
    D, DL = tr.kit("dagu", dagu), tr.kit("dagu_low", lambda r: dagu(r, True))
    tr.pattern("dagu_low", DL, ["X...X...X...X..."], range(0, 4))
    tr.pattern("kick", K, ["X...X...X...X..."], range(0, 4))
    tr.pattern("hat", H, ["x.x.x.x.x.x.x.x."], range(2, 4))
    tr.pattern("snare", S, ["................", "........x.x.xxxx"], range(2, 4))
    for sec in (range(4, 12), range(20, 28)):
        tr.pattern("kick", K, ["X..xX...X..xX.x."], sec)
        tr.pattern("snare", S, ["....X.......X...", "....X.......X..x"], sec)
        tr.pattern("hat", H, ["x.x.x.x.x.x.x.x.", "x.x.x.x.x.x.x.xx"], sec)
        tr.pattern("dagu", D, ["X.......X......."], sec)
        tr.roll("snare", S, bar(sec[-1]) + 3, 1, 4, 8, 0.4, 1.0)
    tr.pattern("kick", K, ["X.........x.....", "X.........x...x."], range(12, 20))
    tr.pattern("snare", S, ["........X......."], range(12, 20))
    tr.pattern("hat", H, ["x...x...x...x..."], range(12, 20))
    DLO = tr.kit("daluo", daluo, 2)
    for b in (12, 14, 16, 18):  # Ground Pound: a taiko slam, a shockwave diving two octaves, an opera gong
        tr.hit("dagu_low", DL[0], bar(b), 1.2)
        tr.add("wave", shockwave(2 * tr.beat_s), bar(b), 1.0, jitter=0.0)
        if b % 4 == 0:
            tr.hit("metal", DLO[b // 4 % 2], bar(b), 0.8)
    tr.roll("dagu", D, bar(19) + 2, 2, 4, 10, 0.3, 1.0)
    tr.pattern("kick", K, ["X.xxX.xxX.xxX.xx"], range(28, 36))
    tr.pattern("snare", S, ["....X.......X..."], range(28, 32))
    tr.pattern("snare", S, ["..x.X.x...x.X.xx"], range(32, 35))
    tr.pattern("hat", H, ["xxxxxxxxxxxxxxxx"], range(28, 36), 0.7)
    tr.pattern("dagu", D, ["X...X...X...X..."], range(28, 36), 0.8)
    tr.roll("snare", S, bar(35), 4, 4, 14, 0.3, 1.1)
    for b in range(36, 40):
        for x in (BOAR_STAB if b < 39 else BOAR_STAB[:4]):
            tr.hit("kick", K[0], bar(b) + x, 1.0)
            tr.hit("dagu", D[int(x * 4) % len(D)], bar(b) + x, 0.8)
    tr.roll("dagu", D, bar(39) + 2, 2, 4, 12, 0.3, 1.1)
    CG, N = tr.kit("crushed_gong", lambda r: crushed_gong(r, 55.0, 5.0), 2), tr.kit("nao", nao, 2)
    tr.hit("crush", CG[0], bar(0), 1.0)
    tr.hit("gong", tr.kit("biggong", lambda r: big_gong(r, 55.0, 7.0), 1)[0], bar(20), 0.9)
    tr.hit("crush", CG[1], bar(28), 0.8)
    for b in (0, 4, 12, 20, 28, 32, 36):
        tr.hit("metal", N[b % 2], bar(b), 0.7)
    tr.gliss("guzheng", "guzheng", bar(20), midi("A3"), midi("A5"), 1.0, 0.9)
    tr.gliss("guzheng", "guzheng", bar(36), midi("A3"), midi("A5"), 1.0, 0.9)
    return [tr, boss_boar_rage()]


def boss_boar_rage() -> Track:
    """Old Bristle's Rage (Rampage, below 30 % of its health), the lockstep layer:
    galloping double kicks, 16th hats, a running 16th chip arp two octaves up, the
    chip bass doubled an octave up in 8ths, choked bo, a dagu roll into every
    phrase, a nao each phrase and a daluo every 8 bars."""
    bpm, bars, roots = BOAR_BPM, BOAR_BARS, BOAR_ROOTS
    tr = Track("boss_boar_sd", bpm, bars)
    tr.out_gain = 0.6
    stems(tr, kick=0.5, hat=0.16, chippluck=0.45, chipbass=0.35, dagu=0.4, metal=0.35, gong=0.45)
    K, H, D = tr.kit("chip_kick", chip_kick), tr.kit("chip_hat", chip_hat), tr.kit("dagu", dagu)
    tr.pattern("kick", K, ["..xx..xx..xx..xx"], range(bars), 0.8)
    tr.pattern("hat", H, ["xoxoXoxoxoxoXoxo"], range(bars))
    tr.pattern("dagu", D, ["....X.......X.x."], range(bars), 0.8)
    shape = (0, 2, 3, 5, 7, 5, 3, 2)
    for b in range(bars):
        r = roots[b] + 24
        tr.pluck("chippluck", "chippluck", [Note(bar(b) + i / 4, .25, (step(r, shape[i % 8]),), "k",
                                                 1.0 if i % 4 == 0 else 0.7) for i in range(16)])
        rb = roots[b]
        tr.pluck("chipbass", "chipbass", [Note(bar(b) + i * .5, .5, (rb if i % 4 != 3 else step(rb, 3),), "k",
                                               1.0 if i % 2 == 0 else 0.7) for i in range(8)])
    tr.pattern("metal", tr.kit("boc", lambda r: bo(r, True)), ["..x...x...x...x."], range(bars), 0.7)
    N = tr.kit("nao", nao, 2)
    for p in range(0, bars, 4):
        tr.roll("dagu", D, bar(p + 4) - 2, 2, 4, 12, 0.3, 1.0)
        tr.hit("metal", N[p // 4 % 2], bar(p), 0.8)
    for p in range(0, bars, 8):
        tr.hit("gong", tr.kit("daluo", daluo, 1)[0], bar(p), 0.8)
    return tr


# ======================================================================================
# The Marionette Nian (Boss Rush, rung 4): the music
# ======================================================================================
#
# A shadow-puppet theatre band (paiban clappers, woodblocks, a jinghu fiddle, a
# suona) turned uncanny: a music box whose spring runs down (its notes sag flat and
# drag late until the key is wound again with a ratchet), stiff clipped puppet
# phrasing, and LAO-9000's chip voice creeping in until it has taken the tune. D yu
# (the AI's own key, so the Nian leads into the finale) at 132 BPM, 4/4; 36 bars =
# 144 beats = 65.45 s (2 886 545 samples). The Rage layer (boss_nian_sd) has the
# same length and bar roots and plays in lockstep like the Boar's.

NIAN_BPM = 132
NIAN_BARS = 36
NIAN_ROOTS = roots_of("D D C D  D D C D  D D C A  F F G G  A A C A  D D C D  D D C A  G G A A  C C  D D")

# The Tiger call in D yu (CALL) and its answer a step lower, for the suona.
NIAN_SUONA_1 = "C5:.5!s D5:.5 F5 G5:.5 A5:.5 G5!g | F5:.5 D5:.5 C5:2!v -"
NIAN_SUONA_2 = "C6:.5!s A5:.5 G5 F5:.5 G5:.5 A5 | G5:.5 F5:.5 D5:2!d -"
# The square's answer when it takes over (A', bars 27-28), its last note falling like the AI's.
NIAN_CHIP_ANSWER = "C6:.5 A5:.5 G5 F5:.5 G5:.5 A5 | G5:.5 F5:.5 D5:2!d -"
# B: the call in augmentation (twice as slow) on the music box, from F and then from A.
NIAN_BOX_B = "D5 F5 G5:2 | A5 C6 A5:2 | G5 F5 D5:2 | -:4"
# B: the jinghu's ghostly long notes under the box.
NIAN_JINGHU_B = ("A4:4!v | C5:2!s A4:2 | G4:4!v | D5:2!s C5:2"
                 " | C5:4!v | D5:2!s F5:2 | F5:2 D5:2!v | C5:2 A4:2!d")
# The puppet's jerk (C, the strings yanked): the call's head in stiff 8ths and 16ths.
NIAN_HEAD = "D5:.5 F5:.25 G5:.25 A5:.5 -:.5 C6:.5 A5:.5 -:1"
NIAN_YANK = [0, .75, 1.5, 3, 3.5]   # the tutti stabs under it


def clipped(notes: list[Note], frac: float = 0.5, least: float = 0.25) -> list[Note]:
    """Stiff puppet phrasing: every note cut to `frac` of its length (never under
    `least` beats), so each one stands alone like a yanked limb."""
    return [Note(n.beat, max(n.beats * frac, min(least, n.beats)), n.pitches, n.flags, n.vel) for n in notes]


BOX_MODES = ((1.0, 1.0, 1.0), (2.0, 0.05, 0.45), (6.27, 0.2, 0.12), (17.55, 0.035, 0.03))


def music_box(m: int, cents: float, rng: np.random.Generator, dive: float = 0.0) -> np.ndarray:
    """A music-box tine plucked by a pin: a steel cantilever (overtones at 6.27 and
    17.55 times the note that die fast), a faint second harmonic from the box, the
    pin's tick. `cents` detunes it (the spring running down); `dive` bends it down
    by that many cents as it rings (the last note of a dying spring)."""
    f = float(hz(m)) * 2 ** (cents / 1200)
    tc = 1.0 * (587.0 / f) ** 0.4
    n = int(min(3.0, tc * 3.5) * SR)
    t = tax(n)
    bend = 2 ** (dive * (1 - np.exp(-t / 0.5)) / 1200)
    ph = 2 * np.pi * np.cumsum(f * bend) / SR
    out = np.zeros(n)
    for r, a, tcm in BOX_MODES:
        if f * r < 16000:
            out += a * np.sin(r * ph + rng.uniform(0, 6)) * np.exp(-t / (tc * tcm))
    out *= np.clip(t / 0.0008, 0, 1)
    out /= np.max(np.abs(out)) + 1e-9
    tick = bandnoise(rng, n, 2500.0, 9000.0) * np.exp(-t / 0.0012)
    return fade_out(out + 0.12 * tick / (np.max(np.abs(tick)) + 1e-9), 0.2)


def run_down(b0: float, beats: float, cents: float, late: float) -> tuple[Callable, Callable]:
    """The spring running down from beat b0 over `beats`: (sag(beat) in cents,
    drag(beat) in seconds late), both growing with the square of the way through."""
    x = lambda b: min(1.0, max(0.0, (b - b0) / beats)) ** 2  # noqa: E731
    return (lambda b: -cents * x(b)), (lambda b: late * x(b))


def box_line(tr: Track, stem: str, notes: list[Note], gain: float = 1.0,
             spring: tuple[Callable, Callable] | None = None, dive_last: float = 0.0) -> None:
    """Music-box notes, each a few cents off, sagging and dragging if `spring` is given."""
    for i, nt in enumerate(notes):
        c = spring[0](nt.beat) if spring else 0.0
        late = spring[1](nt.beat) if spring else 0.0
        dive = dive_last if i == len(notes) - 1 else 0.0
        for m in nt.pitches:
            sig = music_box(m, c + float(tr.rng.uniform(-6, 6)), tr.rng, dive)
            tr.add(stem, sig, nt.beat, gain * nt.vel, offset_s=late, jitter=0.002)


def ratchet(rng: np.random.Generator, dur: float, rate0: float = 9.0, rate1: float = 22.0) -> np.ndarray:
    """Winding the music box's key: a pawl clicking over a ratchet wheel, faster as
    the key turns."""
    k = int(0.03 * SR)
    tt = tax(k)
    out = np.zeros(int(dur * SR) + k)
    pos = 0.0
    while pos < dur:
        f = rng.uniform(1100.0, 1500.0)
        click = np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.0035) + 0.5 * np.sin(2 * np.pi * f * 2.3 * tt) * \
            np.exp(-tt / 0.002) + 0.5 * rng.standard_normal(k) * np.exp(-tt / 0.0008)
        i = int(pos * SR)
        out[i:i + k] += click * rng.uniform(0.6, 1.0) * (0.6 + 0.4 * pos / dur)
        pos += 1.0 / (rate0 + (rate1 - rate0) * pos / dur)
    return out / (np.max(np.abs(out)) + 1e-9)


def paiban(rng) -> np.ndarray:
    """The opera's clapper (paiban/bangzi): two hardwood slabs clacked, a double
    crack and a short hollow ring."""
    n = int(0.15 * SR)
    t = tax(n)
    out = np.zeros(n)
    for lag, g in ((0.0, 1.0), (rng.uniform(0.003, 0.006), 0.55)):  # the slabs meet twice
        i = int(lag * SR)
        tl = t[: n - i]
        f1 = rng.uniform(920.0, 1020.0)
        body = np.sin(2 * np.pi * f1 * tl) * np.exp(-tl / 0.016) + 0.55 * np.sin(2 * np.pi * f1 * 1.67 * tl) * \
            np.exp(-tl / 0.01) + 0.25 * np.sin(2 * np.pi * f1 * 2.8 * tl) * np.exp(-tl / 0.005)
        out[i:] += g * body
    crack = bandnoise(rng, n, 1000.0, 7000.0) * np.exp(-t / 0.002)
    out = out / (np.max(np.abs(out)) + 1e-9) + 0.6 * crack / (np.max(np.abs(crack)) + 1e-9)
    return out / (np.max(np.abs(out)) + 1e-9)


def firecracker(rng) -> np.ndarray:
    """One firecracker: a sharp crack of paper and powder over a hollow pop."""
    n = int(0.1 * SR)
    t = tax(n)
    crack = bandnoise(rng, n, 600.0, 9000.0) * np.exp(-t / rng.uniform(0.003, 0.006))
    pop = np.sin(2 * np.pi * rng.uniform(170.0, 320.0) * t) * np.exp(-t / 0.014)
    out = crack / (np.max(np.abs(crack)) + 1e-9) + 0.55 * pop
    return out * np.clip(t / 0.0003, 0, 1) / (np.max(np.abs(out)) + 1e-9)


def firecracker_roll(tr: Track, stem: str, pops: list[np.ndarray], beat: float, beats: float,
                     gain: float = 1.0, rate0: float = 14.0, rate1: float = 30.0, bang: bool = True) -> None:
    """A string of firecrackers going off: pops at uneven gaps (rate0 -> rate1 a
    second), louder towards the end, and (bang) a last big one on the next downbeat."""
    t, end = 0.0, beats * tr.beat_s
    while t < end:
        x = t / end
        b = beat + t / tr.beat_s
        tr.hit(stem, pops[int(tr.rng.integers(0, len(pops)))], b, gain * (0.35 + 0.65 * x) * tr.rng.uniform(0.6, 1.0))
        t += tr.rng.uniform(0.3, 1.7) / (rate0 + (rate1 - rate0) * x)
    if bang:
        tr.hit(stem, pops[0], beat + beats, gain * 1.2)


JINGHU_AMPS = [1.0 / k ** 0.75 * (1 + 0.9 * math.exp(-((k - 5) / 2.5) ** 2)) for k in range(1, 40)]


def jinghu_phrase(evs: list[Event], n: int, rng: np.random.Generator) -> np.ndarray:
    """Jinghu, the Peking-opera fiddle: small, high and nasal, brighter and thinner
    than the erhu, with a quick, narrow vibrato and sharp slides."""
    m, env, artic = lead_contour(evs, n, rng, glide=0.045, vib_cents=26.0, vib_rate=6.8, vib_delay=0.1,
                                 attack=0.03, release=0.14, rearticulate=0.3, scale_step=step)
    tone = additive(m, JINGHU_AMPS, rng, top=9500.0, jitter=0.3)
    bow = bandnoise(rng, n, 1500.0, 7000.0) * 0.05
    scratch = smooth(artic, 0.02) * SR * 0.02 * bandnoise(rng, n, 900.0, 5000.0) * 0.08
    return env * (tone + bow) + scratch * env


SUONA_AMPS = [1.0 / k ** 0.5 for k in range(1, 36)]


def suona_phrase(evs: list[Event], n: int, rng: np.random.Generator) -> np.ndarray:
    """Suona, the double-reed shawm: loud, brassy and buzzing (a reed overdriven
    into a soft clip), with scoops up into notes and a wide, wailing vibrato."""
    m, env, artic = lead_contour(evs, n, rng, glide=0.06, vib_cents=30.0, vib_rate=5.6, vib_delay=0.18,
                                 attack=0.03, release=0.12, rearticulate=0.4, scale_step=step)
    tone = additive(m, SUONA_AMPS, rng, top=8000.0, jitter=0.25)
    tone = np.tanh(2.0 * tone / (np.std(tone) + 1e-9))
    breath = bandnoise(rng, n, 800.0, 5000.0)
    breath /= np.std(breath) + 1e-9
    return env * tone + 0.04 * env * breath


LEADS["jinghu"] = jinghu_phrase
LEADS["suona"] = suona_phrase

PRESETS.update({
    "musicbox": (0.25, 0.4, (("hp", 300, 2), ("peak", 3200, -4, 1.4), ("lp", 9000, 2)), 0.0),
    "jinghu": (-0.15, 0.28, (("hp", 330, 2), ("peak", 1150, 4, 1.0), ("peak", 3000, -6, 1.3), ("lp", 7000, 2)), 0.0),
    "suona": (0.2, 0.28, (("hp", 260, 2), ("peak", 1300, 3, 1.0), ("peak", 3000, -7, 1.4), ("lp", 5500, 2)), 0.0),
    "clap": (-0.35, 0.18, (("hp", 400, 2), ("peak", 3000, -4, 1.4)), 0.0),
    "block": (0.4, 0.2, (("hp", 300, 2), ("peak", 3000, -3, 1.4)), 0.0),
    "ratchet": (0.3, 0.25, (("hp", 500, 2), ("peak", 3000, -4, 1.4), ("lp", 8000, 2)), 0.0),
    "fire": (0.0, 0.2, (("hp", 120, 2), ("peak", 3200, -9, 1.8), ("lp", 7500, 2)), 0.9),
})


def nian_lines() -> dict[str, list[Note]]:
    """The tune, by who plays it, shared by the loop and its Rage layer (which
    doubles the band's lines on the square: the hijack)."""
    call = seq(CALL, bars=2)
    up = shift(call, 1)                                            # F5 G5 A5 C6 D6 C6 | A5 G5 F5
    lines: dict[str, list[Note]] = {"box": [], "jinghu": [], "suona": [], "square": [], "pulse": []}
    # intro (bars 1-4): the music box plays the call, then the call from F, winding down
    lines["box"] += call + moved(up, bar(2))
    # A (bars 5-12): the jinghu's stiff call, the suona answers; again a step up
    lines["jinghu"] += moved(clipped(call), bar(4)) + moved(clipped(up), bar(8))
    lines["suona"] += seq(NIAN_SUONA_1, bar(6), bars=2) + seq(NIAN_SUONA_2, bar(10), bars=2)
    # B (bars 13-20): the call in augmentation on the box, from F then from A
    lines["box"] += shift(seq(NIAN_BOX_B, bar(12), bars=4), 1) + shift(seq(NIAN_BOX_B, bar(16), bars=4), 3)
    # A' (bars 21-28): the takeover. The jinghu starts the call with the square in
    # unison; the suona gets two notes out and the square plays its answer; then
    # the square leads with the jinghu an octave under it.
    lines["jinghu"] += moved(clipped(call), bar(20)) + moved(clipped(octave(up, -1)), bar(24))
    lines["square"] += moved(clipped(call), bar(20))
    lines["suona"] += seq("C5:.5!s D5:.5!d", bar(22))
    lines["square"] += [n for n in seq(NIAN_SUONA_1.replace("!s", "").replace("!g", ""), bar(22), bars=2)
                        if n.beat >= bar(22) + 1]
    lines["square"] += moved(clipped(up, 0.75), bar(24)) + seq(NIAN_CHIP_ANSWER, bar(26), bars=2)
    lines["pulse"] += seq("C6:.5 A5:.5 D6:.5!d", bar(27) + 2.5)    # the AI's taunt, cut off: a foreshadow
    # C (bars 29-34): the strings yanked: the call's head on the root, band and chip in turn
    for b in range(28, 34):
        k = rung(NIAN_ROOTS[b] + 24) - rung(midi("D5"))
        head = shift(seq(NIAN_HEAD, bar(b), bars=1), k - 5 if k > 2 else k)  # G up, A and C down
        if b % 2 == 0:
            lines["jinghu"] += head
            lines["suona"] += head
        else:
            lines["square"] += head
    # end (bars 35-36): the box's last notes, the spring dying
    lines["box"] += seq("G5:.5 F5:.5 D5:3", bar(34))
    return lines


def nian_tick(tr: Track, stem: str, blocks: list[np.ndarray], bars: range, every: float = 1.0,
              gain: float = 1.0) -> None:
    """The clockwork tick-tock: woodblock high and low in turn."""
    for b in bars:
        k = 0
        while k * every < 4 - 1e-6:
            tr.hit(stem, blocks[k % 2], bar(b) + k * every, gain * (1.0 if k % 2 == 0 else 0.8))
            k += 1


def boss_nian() -> list[Track]:
    """The Marionette Nian (Boss Rush, Shadow Puppet Stage). D yu, 132 BPM, 36 bars
    = 144 beats = 65.45 s: the music box winds up (1-4) · A the puppet band, jinghu
    and suona (5-12) · B the music box running down, the square shadowing it
    (13-20) · A' the chip takes the tune (21-28) · the strings yanked (29-34) ·
    the spring dies and is wound again (35-36)."""
    bpm, bars, roots = NIAN_BPM, NIAN_BARS, NIAN_ROOTS
    tr = Track("boss_nian", bpm, bars)
    stems(tr, musicbox=0.3, musicbox_acc=0.14, jinghu=1.4, jinghu_lo=0.8, suona=1.0, square=1.35, pulse=1.0,
          pulse_echo=0.6, bass=0.9, chipbass=0.45, chiparp=0.45, clap=0.5, block=0.42, ratchet=0.5, tanggu=0.5,
          dagu=0.45, dagu_low=0.6, kick=0.5, snare=0.5, hat=0.18, metal=0.32, gong=0.45, crush=0.4, pad=0.3,
          blips=0.35)
    lines = nian_lines()
    # --- the music box and its spring -----------------------------------------------------
    box = lines["box"]
    intro = [n for n in box if n.beat < bar(4)]
    box_b1 = [n for n in box if bar(12) <= n.beat < bar(16)]
    box_b2 = [n for n in box if bar(16) <= n.beat < bar(20)]
    end = [n for n in box if n.beat >= bar(34)]
    box_line(tr, "musicbox", intro, 1.0, run_down(bar(2), 8, 45.0, 0.05))
    box_line(tr, "musicbox", box_b1, 1.0, run_down(bar(12), 14, 70.0, 0.09))
    box_line(tr, "musicbox", box_b2, 1.0, run_down(bar(16), 14, 55.0, 0.07))
    box_line(tr, "musicbox", end, 1.1, run_down(bar(34), 2, 60.0, 0.06), dive_last=-260.0)
    # its comb plays a broken chord under the tune (the box's left hand)
    for b in list(range(0, 4)) + list(range(12, 20)) + [34]:
        r = roots[b] + 12
        spring = run_down(bar(b - b % 4), 16, 50.0, 0.06) if b < 34 else run_down(bar(34), 2, 60.0, 0.06)
        box_line(tr, "musicbox_acc", [Note(bar(b) + k, 1, (step(r, (0, 3, 2, 3)[k]),), "", 0.9) for k in range(4)],
                 1.0, spring)
    R = tr.kit("ratchet", lambda r: ratchet(r, 2.2 * tr.beat_s), 2)
    for b, beat in ((15, 2.0), (35, 1.6)):  # winding the key: B halfway, and over the seam into the top
        tr.hit("ratchet", R[b // 20], bar(b) + beat, 1.0)
    # --- the band's tune and the chip creeping in ------------------------------------------
    tr.lead("jinghu", "jinghu", [n for n in lines["jinghu"] if not bar(24) <= n.beat < bar(26)])
    tr.lead("jinghu_lo", "jinghu", [n for n in lines["jinghu"] if bar(24) <= n.beat < bar(26)], 0.8)
    tr.lead("jinghu", "jinghu", seq(NIAN_JINGHU_B, bar(12), bars=8), 0.55)
    tr.lead("suona", "suona", lines["suona"])
    tr.lead("square", "square", lines["square"])
    tr.lead("pulse", "pulse", lines["pulse"], 0.9)
    # the creep: a thin pulse shadows the second call a 16th late, softly; then the
    # square echoes the music box's B tune an 8th behind, louder each phrase
    tr.lead("pulse_echo", "pulse", moved(clipped(shift(seq(CALL, bars=2), 1)), bar(8) + 0.25), 0.5)
    tr.lead("pulse_echo", "pulse", moved(clipped(box_b1, 0.4), 0.5), 0.45)
    tr.lead("square", "square", moved(clipped(box_b2, 0.5), 0.5), 0.55)
    data_blips(tr, "blips", range(4, 12), (0, 1), 10, 15, 0.6)
    data_blips(tr, "blips", range(12, 28), (1, 2), 11, 17, 0.8)
    # --- harmony and bass: the ruan's stiff march gives way to the chip bass ----------------
    for b in range(bars):
        r = roots[b] - 12
        if 4 <= b < 20 and not 12 <= b < 16:
            tr.pluck("bass", "ruan", [Note(bar(b) + k, 1, (r if k % 2 == 0 else step(r, 3),), "k",
                                           1.0 if k % 2 == 0 else 0.75) for k in range(4)])
        elif 12 <= b < 16 or b < 4:
            tr.pluck("bass", "ruan", [Note(bar(b), 2, (r,), "", 0.8), Note(bar(b) + 2, 2, (step(r, 3),), "", 0.6)])
        elif 20 <= b < 28:
            tr.pluck("chipbass", "chipbass", [Note(bar(b) + k / 2, .5, (r if k % 4 != 2 else step(r, 3),), "k",
                                                   1.0 if k % 2 == 0 else 0.6) for k in range(8)])
    drone(tr, "pad", "strings", roots, range(0, 4), (0, 3), 0, 0.8)
    drone(tr, "pad", "strings", roots, range(12, 20), (0, 3), 0, 1.0)
    chord_bars(tr, "chiparp", roots, range(16, 20), 0.5)
    for b in range(20, 28):  # console chords on the off-beats, as for the boar
        for x in (.5, 1.5, 2.5, 3.5):
            stab_chord(tr, "chiparp", roots[b] + 12, bar(b) + x, .5, 0.8)
    # --- the theatre's percussion ------------------------------------------------------------
    CL = tr.kit("paiban", paiban)
    WB = [tr.kit("block_hi", lambda r: muyu(r, 1180.0), 1)[0], tr.kit("block_lo", lambda r: muyu(r, 820.0), 1)[0]]
    T, D, DL = tr.kit("tanggu", tanggu), tr.kit("dagu", dagu), tr.kit("dagu_low", lambda r: dagu(r, True))
    XL, DLO, N = tr.kit("xiaoluo", xiaoluo, 2), tr.kit("daluo", daluo, 2), tr.kit("nao", nao, 2)
    BC = tr.kit("boc", lambda r: bo(r, True))
    nian_tick(tr, "block", WB, range(0, 3))
    nian_tick(tr, "block", WB, range(12, 20), gain=0.9)
    nian_tick(tr, "block", WB, range(34, 35), every=1.0, gain=0.8)
    nian_tick(tr, "block", WB, range(35, 36), every=2.0, gain=0.6)
    # the opera's opening: the clapper rolls in, speeding up, to a "kuang!" on bar 5
    tr.roll("clap", CL, bar(3), 4, 2, 9, 0.35, 1.0)
    for sec in (range(4, 12), range(20, 28)):  # ban-yan: the clapper on the one, the woodblock on the rest
        tr.pattern("clap", CL, ["X..............x", "X.........x....."], sec)
        tr.pattern("block", WB[:1], ["....x...x.x.x..."], sec, 0.8)
        tr.pattern("tanggu", T, ["X.....x.X...x...", "X.....x.X.x.x..."], sec, 0.8)
        tr.pattern("metal", BC, ["..x...x...x...x."], sec, 0.45)
        for p in (sec[3], sec[7]):  # a jerk at the end of each phrase: xiaoluo "tai" off the beat
            tr.hit("metal", XL[p % 2], bar(p) + 3.5, 0.7)
            tr.roll("clap", CL, bar(p) + 2, 1.5, 4, 8, 0.4, 0.9)
    tr.pattern("tanggu", T, ["X...............", "X.......x......."], range(12, 20), 0.6)
    tr.pattern("dagu_low", DL, ["X..............."], range(12, 20, 2), 0.7)
    tr.roll("clap", CL, bar(19), 4, 2, 9, 0.3, 0.9)
    # the noise kit arrives with the chip (A')
    K, S, H = tr.kit("chip_kick", chip_kick), tr.kit("chip_snare", chip_snare), tr.kit("chip_hat", chip_hat)
    tr.pattern("kick", K, ["X...X.....x.X..."], range(16, 20), 0.6)
    tr.pattern("kick", K, ["X..xX...X..xX.x."], range(20, 28))
    tr.pattern("snare", S, ["....X.......X...", "....X.......X..x"], range(20, 28))
    tr.pattern("hat", H, ["x.x.x.x.x.x.x.x.", "x.x.x.x.x.x.x.xx"], range(20, 28))
    tr.roll("snare", S, bar(27) + 2, 2, 4, 10, 0.3, 1.0)
    # C: the strings yanked, tutti stabs and silence
    for b in range(28, 34):
        r = roots[b]
        band = b % 2 == 0
        for x in NIAN_YANK:
            tr.hit("clap", CL[int(x * 4) % len(CL)], bar(b) + x, 1.0)
            tr.hit("kick", K[0], bar(b) + x, 0.9)
            tr.hit("dagu", D[int(x * 4) % len(D)], bar(b) + x, 0.8)
            if band:
                tr.pluck("bass", "ruan", [Note(bar(b) + x, .5, (r - 12,), "k")])
            else:
                tr.pluck("chipbass", "chipbass", [Note(bar(b) + x, .5, (r - 12,), "k")])
                stab_chord(tr, "chiparp", r + 12, bar(b) + x, .25, 1.3)
        tr.hit("metal", (XL if band else BC)[b % 2], bar(b) + 3, 0.8)
    tr.roll("dagu", D, bar(33) + 2, 2, 4, 12, 0.3, 1.0)
    # the spring dies (bars 35-36): only the box, a low pedal and the clock, then a
    # low dagu roll under the ratchet back into the top
    drone(tr, "pad", "strings", roots, range(34, 36), (0, 3), 0, 1.0)
    tr.pluck("bass", "ruan", [Note(bar(34), 4, (roots[34] - 12,), "", 0.9), Note(bar(35), 4, (roots[35] - 12,), "", 0.7)])
    tr.roll("dagu_low", DL, bar(35) + 1.5, 2.5, 3, 10, 0.25, 0.9)
    # gongs: "kuang!" at the top of each section, chip-crushed once the AI is in
    CG = tr.kit("crushed_gong", lambda r: crushed_gong(r, 55.0, 5.0), 2)
    for b in (4, 12, 20, 28):
        tr.hit("metal", DLO[b // 8 % 2], bar(b), 0.8)
        tr.hit("dagu_low", DL[0], bar(b), 1.1)
    for b in (4, 20, 28):
        tr.hit("metal", N[b % 2], bar(b), 0.6)
    tr.hit("gong", tr.kit("biggong", lambda r: big_gong(r, 58.0, 7.0), 1)[0], bar(4), 0.7)
    tr.hit("crush", CG[0], bar(20), 0.9)
    tr.hit("crush", CG[1], bar(28), 0.8)
    tr.hit("crush", CG[1], bar(34), 0.5)
    return [tr, boss_nian_rage(lines)]


def soft_chords(tr: Track, stem: str, roots: list[int], bars: range, gain: float = 1.0) -> None:
    """chord_bars with a 3 ms attack, so a chord starting on the loop's first sample
    doesn't jump there from silence."""
    for b in bars:
        r = roots[b % len(roots)] + 24
        sig = level(chip_chord((r, step(r, 1), step(r, 3), step(r, 5)), 4 * tr.beat_s))
        tr.add(stem, sig * np.clip(tax(len(sig)) / 0.003, 0, 1), bar(b), gain, jitter=0.0)


def boss_nian_rage(lines: dict[str, list[Note]]) -> Track:
    """The Marionette Nian's Rage, the lockstep layer: the chip has hijacked the band.
    The square doubles every line the band and the music box play, the pulse
    answers each call with the AI's taunt (C6 A5 D6 C6 A5, its exact pitches) and
    climbs it through B, and the AI's chip run ends it; firecracker strings over
    snare rolls into every 2-bar phrase; double-time noise kit, racing console
    chords and a chip bass in 8ths; a nao each phrase, a crushed gong every 8 bars."""
    bpm, bars, roots = NIAN_BPM, NIAN_BARS, NIAN_ROOTS
    tr = Track("boss_nian_sd", bpm, bars)
    tr.out_gain = 0.6
    # the snare and the taunting pulse darker than usual: the firecrackers carry the crackle,
    # and 2-5 kHz stays clear for the sound effects
    tr.stem("snare", 0.05, 0.12, (("hp", 140, 2), ("peak", 3200, -10, 1.8), ("lp", 6500, 2)), 0.4, drive=1.0)
    tr.stem("pulse", -0.3, 0.25, (("hp", 300, 2), ("peak", 3000, -8, 1.6), ("lp", 6500, 2)), 1.2)
    stems(tr, square=1.1, chipbass=0.33, chiparp=0.35, kick=0.5, hat=0.14, fire=1.1, metal=0.3, crush=0.4)
    band = sorted(lines["box"] + lines["jinghu"] + lines["suona"], key=lambda n: n.beat)
    band = [n for n in band if not any(abs(n.beat - s.beat) < 1e-6 for s in lines["square"])]
    tr.lead("square", "square", clipped(band, 0.6))
    # the AI's taunt answering each call, its second figure ending in the stepped fall
    taunt2 = "C6:.25 C6:.25 A5:.5 D6:.5 C6:.5 A5:2!d"
    for b in (1, 5, 9, 21, 25):
        tr.lead("pulse", "pulse", seq(TAUNT, bar(b) + 1), 1.0)
    for b in (3, 7, 11, 23):
        tr.lead("pulse", "pulse", seq(taunt2, bar(b)), 0.9)
    for i, b in enumerate((13, 15, 17, 19)):  # B: the taunt climbing a step at a time, as in the AI's C
        tr.lead("pulse", "pulse", shift(seq(TAUNT, bar(b) + 1), i), 1.0)
    for b in (28, 30, 32):  # C: mocking the band's yanks
        tr.lead("pulse", "pulse", shift(seq(TAUNT, bar(b) + 1.5), (b - 28) // 2), 0.9)
    tr.lead("pulse", "pulse", seq(AI_RUN, bar(34) + 2), 0.9)
    # the console's rhythm section
    K, S, H = tr.kit("chip_kick", chip_kick), tr.kit("chip_snare", chip_snare), tr.kit("chip_hat", chip_hat)
    tr.pattern("kick", K, ["X...X...X...X...", "X...X...X...X.x."], range(bars))
    tr.pattern("snare", S, ["..x...x...x...x."], range(bars), 0.6)
    tr.pattern("hat", H, ["xoxoXoxoxoxoXoxo"], range(bars))
    soft_chords(tr, "chiparp", roots, range(bars), 0.7)
    for b in range(bars):
        rb = roots[b]
        tr.pluck("chipbass", "chipbass", [Note(bar(b) + i * .5, .5, (rb if i % 4 != 3 else step(rb, 3),), "k",
                                               1.0 if i % 2 == 0 else 0.7) for i in range(8)])
    # firecracker strings over snare rolls into every 2-bar phrase, longer into each 4
    F = tr.kit("firecracker", firecracker, 8)
    for b in range(1, bars, 2):
        long_ = b % 4 == 3
        start = bar(b) + (1.5 if long_ else 2.5)
        tr.roll("snare", S, start, bar(b + 1) - start, 4, 12, 0.3, 1.0)
        firecracker_roll(tr, "fire", F, start, bar(b + 1) - start, 1.0, bang=b + 1 < bars)  # none on the seam
    N = tr.kit("nao", nao, 2)
    CG = tr.kit("crushed_gong", lambda r: crushed_gong(r, 55.0, 5.0), 2)
    for p in range(0, bars, 4):
        tr.hit("metal", N[p // 4 % 2], bar(p), 0.8)
    for p in range(0, bars, 8):
        tr.hit("crush", CG[p // 8 % 2], bar(p), 0.8)
    return tr


TRACKS: dict[str, tuple[Callable[[], list[Track]], dict]] = {
    "title": (title, {"rt60": 2.0, "damp": 0.5}),
    "select": (select, {"rt60": 1.5, "damp": 0.5}),
    "victory": (victory, {"rt60": 2.2, "damp": 0.4}),
    "dojo": (dojo, {"rt60": 1.6, "damp": 0.5}),
    "zen_garden": (zen_garden, {"rt60": 3.0, "damp": 0.4}),
    "frozen_pond": (frozen_pond, {"rt60": 3.2, "damp": 0.2}),
    "bamboo_grove": (bamboo_grove, {"rt60": 2.2, "damp": 0.5}),
    "tea_house_roof": (tea_house_roof, {"rt60": 1.3, "damp": 0.6}),
    "hot_spring": (hot_spring, {"rt60": 2.4, "damp": 0.7}),
    "volcano_rim": (volcano_rim, {"rt60": 1.8, "damp": 0.6}),
    "lantern_raft": (lantern_raft, {"rt60": 2.0, "damp": 0.4}),
    # LAO-9000, the Giant AI (Boss Rush): its speech bed, three phase loops, the
    # desperation alarm and the shutdown sting. "lufs" overrides TARGET_LUFS: the
    # bed sits low under the speech, the phases rise a little as the fight heats up.
    "ai_speech": (ai_speech, {"rt60": 2.6, "damp": 0.4, "lufs": -20.0}),
    "ai_phase1": (ai_phase1, {"rt60": 1.4, "damp": 0.6, "lufs": -14.5}),
    "ai_phase2": (ai_phase2, {"rt60": 1.4, "damp": 0.6, "lufs": -14.0}),
    "ai_phase3": (ai_phase3, {"rt60": 1.3, "damp": 0.6, "lufs": -13.5}),
    "ai_desperation": (ai_desperation, {"rt60": 1.2, "damp": 0.6, "lufs": -13.5}),
    "ai_victory": (ai_victory, {"rt60": 2.2, "damp": 0.4}),
    # Old Bristle, the Giant Boar (Boss Rush): one loop and its Rage layer (boss_boar_sd).
    "boss_boar": (boss_boar, {"rt60": 1.4, "damp": 0.6}),
    # The Marionette Nian (Boss Rush, rung 4): one loop and its Rage layer (boss_nian_sd).
    "boss_nian": (boss_nian, {"rt60": 1.8, "damp": 0.5}),
}

# ======================================================================================
# Rendering, checks
# ======================================================================================


def render(name: str) -> dict:
    t0 = time.time()
    fn, mix = TRACKS[name]
    tracks = fn()
    circ = tracks[0].n == tracks[0].loop
    raw = [tr.mixdown(mix.get("rt60", 1.8), mix.get("damp", 0.5)) for tr in tracks]
    out = master(raw, circ, mix.get("lufs", TARGET_LUFS))
    if not circ:  # one-shot: let the gong and the reverb fade out by the end
        out = [np.stack([fade_out(ch, 1.2) for ch in x]) for x in out]
    if VERBOSE:
        lines = [f"  {tr.name}: " + "  ".join(f"{k} {v[0]:.0f}dB/{v[1]:.0f}%" for k, v in tr.levels.items())
                 for tr in tracks]
        print("\n".join(lines), flush=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    files = []
    for tr, x in zip(tracks, out):
        path = OUT_DIR / f"{tr.name}.ogg"
        write_ogg(path, x)
        write_import(path, circ)
        files.append(str(path))
    tr = tracks[0]
    return {"name": name, "files": files, "bpm": tr.bpm, "bars": tr.bars, "loop": tr.loop, "n": tr.n,
            "seconds": tr.n / SR, "loop_s": tr.loop / SR, "secs": time.time() - t0}


def analyse(path: Path, loops: bool, check_dir: Path | None) -> dict:
    """Decode the written file and measure what a listener would notice."""
    import soundfile as sf
    y, sr = sf.read(str(path), always_2d=True)
    y = y.T
    n = y.shape[1]
    peak = 20 * np.log10(np.max(np.abs(y)) + 1e-12)
    lk = loudness(y, circular=loops)
    d = np.abs(np.diff(y, axis=1))
    typical = float(np.percentile(d, 99.9))
    seam = float(np.max(np.abs(y[:, 0] - y[:, -1])))
    w = int(0.02 * SR)
    rms = lambda a: 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-12)  # noqa: E731
    seam_rms = rms(y[:, -w:]) - rms(y[:, :w])
    X = np.abs(np.fft.rfft(y.mean(axis=0)))
    f = np.fft.rfftfreq(n, 1 / SR)
    e = X ** 2
    presence = float(e[(f > 2000) & (f < 5000)].sum() / e.sum())
    centroid = float((f * e).sum() / e.sum())
    lows = float(e[f < 120].sum() / e.sum())
    info = {"file": path.name, "seconds": n / SR, "lufs": lk, "peak_db": peak, "seam_step": seam,
            "typical_step": typical, "seam_rms_db": seam_rms, "presence_2_5k": presence, "centroid": centroid,
            "lows_lt120": lows, "dc": float(np.abs(y.mean(axis=1)).max()), "kb": path.stat().st_size / 1024}
    if check_dir is not None:
        check_dir.mkdir(parents=True, exist_ok=True)
        stem = path.stem
        sf.write(str(check_dir / f"{stem}_preview.wav"), y[:, : int(min(n, 25 * SR))].T, SR)
        if loops:
            k = int(3 * SR)
            sf.write(str(check_dir / f"{stem}_seam.wav"), np.concatenate([y[:, -k:], y[:, :k]], axis=1).T, SR)
        spectrogram(y.mean(axis=0), check_dir / f"{stem}.png", stem)
    return info


def spectrogram(x: np.ndarray, path: Path, title: str, width: int = 1400, height: int = 360) -> None:
    from PIL import Image, ImageDraw
    nfft = 4096
    hop = max(256, len(x) // width)
    frames = (len(x) - nfft) // hop
    win = np.hanning(nfft)
    idx = np.arange(nfft)[None, :] + hop * np.arange(frames)[:, None]
    S = np.abs(np.fft.rfft(x[idx] * win, axis=1)) + 1e-9
    f = np.fft.rfftfreq(nfft, 1 / SR)
    rows = np.geomspace(30, 16000, height)
    cols = np.stack([np.interp(rows, f, s) for s in S], axis=1)[::-1]
    db = 20 * np.log10(cols)
    db = np.clip((db - (db.max() - 80)) / 80, 0, 1)
    stops = np.array([[0, 0, 4], [40, 10, 90], [140, 30, 120], [230, 90, 60], [250, 200, 60], [255, 255, 230]], float)
    pos = np.linspace(0, 1, len(stops))
    rgb = np.stack([np.interp(db, pos, stops[:, c]) for c in range(3)], axis=-1).astype(np.uint8)
    img = Image.fromarray(rgb).resize((width, height))
    env = np.sqrt(np.convolve(x ** 2, np.ones(hop) / hop, "same")[::hop][:width])
    canvas = Image.new("RGB", (width, height + 80), (0, 0, 0))
    canvas.paste(img, (0, 80))
    dr = ImageDraw.Draw(canvas)
    e = env / (env.max() + 1e-9)
    for i, v in enumerate(e):
        dr.line([(i * width / len(e), 70), (i * width / len(e), 70 - 55 * v)], fill=(120, 200, 255))
    for fr in (100, 1000, 2000, 5000, 10000):
        yy = 80 + int(height * (1 - np.log(fr / 30) / np.log(16000 / 30)))
        dr.line([(0, yy), (12, yy)], fill=(255, 255, 255))
        dr.text((14, yy - 6), f"{fr}", fill=(255, 255, 255))
    dr.text((4, 2), f"{title}  {len(x) / SR:.1f}s", fill=(255, 255, 255))
    canvas.save(path)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--check", type=Path, default=None, help="write previews, seam clips and spectrograms here")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--levels", action="store_true", help="print each stem's level")
    a = ap.parse_args()
    if a.levels:
        os.environ["TIGER_MUSIC_LEVELS"] = "1"  # read by the worker processes
    if a.list:
        for k, (fn, _) in TRACKS.items():
            print(f"{k:16s} {(fn.__doc__ or '').strip().splitlines()[0]}")
        return
    names = a.names or list(TRACKS)
    for nm in names:
        if nm not in TRACKS:
            sys.exit(f"unknown track {nm}; --list lists them")
    with ProcessPoolExecutor(max_workers=a.jobs) as ex:
        results = list(ex.map(render, names))
    print(f"{'file':24s} {'len s':>6s} {'LUFS':>6s} {'peak':>6s} {'seam':>7s} {'typ':>7s} {'seamdB':>6s} "
          f"{'2-5k%':>6s} {'<120%':>6s} {'cent':>6s} {'KB':>6s} {'render':>6s}")
    total = 0.0
    for r in results:
        for fpath in r["files"]:
            info = analyse(Path(fpath), r["n"] == r["loop"], a.check)
            total += info["kb"]
            print(f"{info['file']:24s} {info['seconds']:6.2f} {info['lufs']:6.1f} {info['peak_db']:6.2f} "
                  f"{info['seam_step']:7.4f} {info['typical_step']:7.4f} {info['seam_rms_db']:6.1f} "
                  f"{100 * info['presence_2_5k']:6.1f} {100 * info['lows_lt120']:6.1f} {info['centroid']:6.0f} "
                  f"{info['kb']:6.0f} {r['secs']:6.1f}")
    print(f"total {total / 1024:.1f} MB")


if __name__ == "__main__":
    main()
