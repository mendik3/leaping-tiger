#!/usr/bin/env python3
"""Compose Zoon's Round theme and its Sudden death layer.

Writes two looping tracks that play while Fighters fight in an Arena:

    assets/audio/music/round_theme.wav         normal Round
    assets/audio/music/round_sudden_death.wav  Sudden death (same loop, more intense)

Both files share key, tempo and exact loop length, so the client can start them
together and crossfade bar for bar.

    Key:    D minor pentatonic (D F G A C), E only as a passing note
    Tempo:  132 BPM, 4/4
    Loop:   20 bars = 80 beats = 36.364 s = 1,603,636 samples at 44.1 kHz
            (80 * 60 / 132 * 44100 = 1,603,636.36, rounded to whole samples)

Form (bars, both files):
    1-4    A    groove: taiko, bouncy bass, koto ostinato
    5-8    Call the Zoon call on bamboo flute, syncopated (pushed an 8th), twice
    9-12   B    flute counterline built from the motif's answer
    13-16  Echo koto plays the motif straight an octave down, flute answers
                with the motif in double time
    17-18  Break the whole motif as dotted-8th stabs (3+3+2) hit by the band
    19-20  Turn  groove returns, taiko fill back into bar 1

Sudden death keeps the drums, koto ostinato, koto motif and harmony, swaps the
bass for driving 8ths and the flute for the motif an octave up (in double time
where the Round theme rests), and adds odaiko on every beat, shime 16ths, a koto
tremolo that climbs through each 4-bar phrase and a taiko roll at every phrase end.

Seamless looping: every stem is rendered with a tail, the tail is folded back
onto the start, and filtering and reverb are done circularly (FFT) on the exact
loop, so the end runs straight into the start.

Python 3 + numpy only. Seeded, so output is byte-identical between runs.
Run: python3 tools/audio/compose_round_theme.py
"""

from __future__ import annotations

import wave
from functools import lru_cache
from pathlib import Path

import numpy as np

# --------------------------------------------------------------------------- #
# Constants
# --------------------------------------------------------------------------- #

SR = 44100
BPM = 132
BEATS_PER_BAR = 4
BARS = 20
LOOP_BEATS = BARS * BEATS_PER_BAR
SAMPLES_PER_BEAT = SR * 60.0 / BPM
LOOP_SAMPLES = int(round(LOOP_BEATS * SAMPLES_PER_BEAT))
TAIL_SAMPLES = 3 * SR  # longest sound + reverb never exceeds this
SEED = 132_2026
PEAK_DBFS = -1.0

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "audio" / "music"

# D minor pentatonic, as semitones above D.
PENTATONIC = [0, 3, 5, 7, 10]  # D F G A C
NOTE_PC = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name: str) -> int:
    """'D5' -> 74. Accepts sharps/flats ('Bb3')."""
    letter, rest = name[0], name[1:]
    acc = 0
    while rest and rest[0] in "#b":
        acc += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + NOTE_PC[letter] + acc


def hz(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12)


def degree(k: int, base: str = "D4") -> int:
    """Scale step k of D minor pentatonic, counted from `base` (a D)."""
    octave, idx = divmod(k, 5)
    return midi(base) + 12 * octave + PENTATONIC[idx]


# Chord root of every bar, as the scale step from D (C sits one step below D).
ROOT_STEP = {"D": 0, "F": 1, "G": 2, "A": 3, "C": -1}
BASS_ROOT = {"D": "D2", "F": "F2", "G": "G2", "A": "A2", "C": "C2"}

HARMONY = [
    "D", "D", "C", "A",   # 1-4   A
    "D", "F", "D", "C",   # 5-8   Call
    "F", "G", "A", "C",   # 9-12  B
    "D", "C", "F", "A",   # 13-16 Echo
    "D", "D", "G", "A",   # 17-20 Break + Turn
]
assert len(HARMONY) == BARS


def at(bar: int, beat: float = 0.0) -> float:
    """Absolute beat of `beat` within 1-based `bar`."""
    return (bar - 1) * BEATS_PER_BAR + beat


# --------------------------------------------------------------------------- #
# The Zoon call (docs/audio.md):
#   D5 1/2 F5 1/2 G5 1 A5 1/2 C6 1/2 A5 1 | G5 1/2 F5 1/2 D5 2
# Each variation is (note, beat offset, length in beats).
# --------------------------------------------------------------------------- #

MOTIF_STRAIGHT = [
    ("D5", 0.0, 0.5), ("F5", 0.5, 0.5), ("G5", 1.0, 1.0),
    ("A5", 2.0, 0.5), ("C6", 2.5, 0.5), ("A5", 3.0, 1.0),
    ("G5", 4.0, 0.5), ("F5", 4.5, 0.5), ("D5", 5.0, 2.0),
]

# Punchy: the top of the call is pushed an 8th late (A5 ties over the bar line),
# the answer comes an 8th early, then a beat of space for the taiko.
MOTIF_SYNC = [
    ("D5", 0.0, 0.5), ("F5", 0.5, 0.5), ("G5", 1.0, 0.75),
    ("A5", 2.5, 0.5), ("C6", 3.0, 0.5), ("A5", 3.5, 1.0),
    ("G5", 4.5, 0.5), ("F5", 5.0, 0.5), ("D5", 5.5, 1.5),
]

# Second time round: the answer leaps up to D6 instead of settling.
MOTIF_SYNC_LEAP = MOTIF_SYNC[:-1] + [("D5", 5.5, 0.5), ("A5", 6.0, 0.5), ("D6", 6.5, 1.25)]

# Double time: the whole call in one bar.
MOTIF_DOUBLE = [(n, b / 2, d / 2) for n, b, d in MOTIF_STRAIGHT]
MOTIF_DOUBLE_TO_A = MOTIF_DOUBLE[:-1] + [("A5", 2.5, 1.0)]

# Break: the call as dotted-8th stabs over two bars (3+3+2 feel).
MOTIF_STABS = [
    ("D5", 0.0, 0.5), ("F5", 0.75, 0.5), ("G5", 1.5, 0.75),
    ("A5", 2.5, 0.5), ("C6", 3.25, 0.5),
    ("A5", 4.0, 0.5), ("G5", 4.75, 0.5), ("F5", 5.5, 0.75),
    ("D5", 6.5, 1.25),
]

# Flute counterline for B, built from the call's answer (G F D) and its top (C A).
COUNTERLINE = [
    ("C6", at(9, 0), 1.5), ("A5", at(9, 1.5), 0.5), ("G5", at(9, 2), 1.0), ("A5", at(9, 3), 1.0),
    ("G5", at(10, 0), 1.5), ("F5", at(10, 1.5), 0.5), ("D5", at(10, 2), 2.0),
    ("A5", at(11, 0), 1.5), ("G5", at(11, 1.5), 0.5), ("E5", at(11, 2), 0.5), ("F5", at(11, 2.5), 0.5),
    ("G5", at(11, 3), 1.0),
    ("A5", at(12, 0), 3.5),
]


def shifted(phrase, start_beat: float, octaves: int = 0, vel: float = 1.0):
    """Place a motif variation at `start_beat`, optionally octave-shifted."""
    return [(midi(n) + 12 * octaves, start_beat + b, d, vel) for n, b, d in phrase]


# --------------------------------------------------------------------------- #
# Drum patterns: one character per 16th. X accent, x normal, o ghost, . rest.
# --------------------------------------------------------------------------- #

HIT_VEL = {"X": 1.0, "x": 0.72, "o": 0.38}

TAIKO_GROOVE = "X.....x.X..x..x."
TAIKO_GROOVE_B = "X.....x.X..x.xx."
TAIKO_FILL = "X.x.X.x.XxXxXXXX"
TAIKO_PHRASE_END = "X.....x.x.o.xxXX"
KA_BACKBEAT = "....X.......X..."
KA_BUSY = "....X..o....X.o."
SHIME_8THS = "x.o.x.o.x.o.x.oo"
SHIME_SPARSE = "x...x...x...x..o"
WOODBLOCK_OFFBEATS = "..x...x...x...x."
# Sudden death extras
TAIKO_SD = "X.x.X.xxX.x.X.xx"
ODAIKO_QUARTERS = "X...x...X...x..."
SHIME_16THS = "xoxoxoxoxoxoxoxo"
SHIME_ROLL = "xoxoxoxoxxxxXXXX"


def pattern_hits(bar: int, pattern: str):
    """Yield (absolute beat, velocity) for a 16-step pattern in `bar`."""
    assert len(pattern) == 16, pattern
    for i, ch in enumerate(pattern):
        if ch in HIT_VEL:
            yield at(bar, i / 4), HIT_VEL[ch]


# --------------------------------------------------------------------------- #
# DSP helpers
# --------------------------------------------------------------------------- #

def spectral(x: np.ndarray, gain_fn) -> np.ndarray:
    """Filter with a zero-phase magnitude curve gain_fn(freq_hz) via FFT.

    Circular: on a loop-length buffer this is exactly the looping steady state.
    """
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spec * gain_fn(f), len(x))


def lowpass(fc: float, order: int = 2):
    return lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order))


def highpass(fc: float, order: int = 2):
    return lambda f: (f / fc) ** order / np.sqrt(1 + (f / fc) ** (2 * order))


def bandpass(lo: float, hi: float):
    lp, hp = lowpass(hi), highpass(lo)
    return lambda f: lp(f) * hp(f)


def sfx_dip(depth_db: float, centre: float = 3200.0, width_oct: float = 0.55):
    """Gentle bell cut centred in the 2-5 kHz band the sound effects live in."""
    def g(f):
        oct_dist = np.log2(np.maximum(f, 1.0) / centre)
        return 10 ** (-depth_db * np.exp(-0.5 * (oct_dist / width_oct) ** 2) / 20)
    return g


def chain(*fns):
    def g(f):
        out = np.ones_like(f)
        for fn in fns:
            out = out * fn(f)
        return out
    return g


def times(n: int) -> np.ndarray:
    return np.arange(n) / SR


def note_envelope(n: int, attack: float, hold: float, release: float) -> np.ndarray:
    """Linear attack, flat until `hold` seconds, then a short cosine release."""
    t = times(n)
    env = np.clip(t / max(attack, 1e-4), 0, 1)
    rel = np.clip((t - hold) / release, 0, 1)
    return env * 0.5 * (1 + np.cos(np.pi * rel))


def rng_for(*keys: int) -> np.random.Generator:
    return np.random.default_rng([SEED, *keys])


# --------------------------------------------------------------------------- #
# Instruments (each returns a mono numpy array at full velocity)
# --------------------------------------------------------------------------- #

@lru_cache(maxsize=None)
def koto_pluck(m: int, variant: int) -> np.ndarray:
    """Karplus-Strong string with a pluck-position comb: a nasal koto/guzheng."""
    rng = rng_for(1, m, variant)
    freq = hz(m)
    period = SR / freq
    t60 = 1.7 * (440.0 / freq) ** 0.35
    loss = 10 ** (-3 / (t60 * freq))
    n = int(SR * min(2.2, t60 + 0.3))

    p = int(period)
    # One period of noise, tilted so the fundamental leads (a warm finger pick),
    # then a comb for the pluck position along the string.
    exc = rng.uniform(-1, 1, p)
    exc = spectral(exc, lambda f: np.where(f > 0, 1 / np.maximum(f / freq, 1) ** 0.9, 0.0))
    pluck_pos = max(1, int(period * (0.22 + 0.03 * variant)))
    exc = exc - 0.8 * np.roll(exc, pluck_pos)
    exc -= exc.mean()

    delay = period - 0.5  # the 2-tap average adds half a sample
    y = [0.0] * n
    for i in range(n):
        acc = exc[i] if i < p else 0.0
        pos = i - delay
        if pos >= 1.0:
            i0 = int(pos)
            fr = pos - i0
            a = y[i0] * (1 - fr) + y[i0 + 1] * fr if i0 + 1 < i else y[i0]
            b = y[i0 - 1] * (1 - fr) + y[i0] * fr
            acc += loss * 0.5 * (a + b)
        y[i] = acc
    out = np.array(y)
    # Body thump and a touch of string buzz in the first moments.
    t = times(n)
    out = out / np.max(np.abs(out)) + 0.3 * np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.06)
    out = spectral(out, highpass(freq * 0.6))  # no slow DC drift from the loop
    return out / np.max(np.abs(out))


def koto(m: int, dur_beats: float, rng: np.random.Generator) -> np.ndarray:
    base = koto_pluck(m, int(rng.integers(0, 2)))
    ring = dur_beats * 60 / BPM + 0.35
    n = min(len(base), int(ring * SR) + int(0.08 * SR))
    return base[:n] * note_envelope(n, 0.001, ring, 0.08)


def bass(m: int, dur_beats: float) -> np.ndarray:
    """Round, bouncy bass: additive tone with a quick downward pitch 'boing'."""
    dur = dur_beats * 60 / BPM
    n = int((dur + 0.05) * SR)
    t = times(n)
    f0 = hz(m)
    bend = 1.8 * np.exp(-t / 0.025)  # semitones above pitch at the pluck
    phase = 2 * np.pi * np.cumsum(f0 * 2 ** (bend / 12)) / SR
    out = np.zeros(n)
    for k, a in enumerate([1.0, 0.55, 0.32, 0.16, 0.08, 0.04], start=1):
        out += a * np.sin(k * phase) * np.exp(-t / (0.45 / k ** 0.8))
    return out * note_envelope(n, 0.004, dur, 0.045) / 1.6


def flute(m: int, dur_beats: float, rng: np.random.Generator, accent: bool = False) -> np.ndarray:
    """Breathy bamboo flute: near-sine with delayed vibrato, a scoop and chiff."""
    dur = dur_beats * 60 / BPM * 0.94
    n = int((dur + 0.09) * SR)
    t = times(n)
    f0 = hz(m)
    vib_depth = 0.006 * np.clip((t - 0.18) / 0.25, 0, 1)
    scoop = (-0.35 if accent else -0.15) * np.exp(-t / 0.035)  # semitones
    freq = f0 * 2 ** (scoop / 12) * (1 + vib_depth * np.sin(2 * np.pi * 5.6 * t + rng.uniform(0, 6.28)))
    phase = 2 * np.pi * np.cumsum(freq) / SR
    tone = np.sin(phase) + 0.30 * np.sin(2 * phase) + 0.10 * np.sin(3 * phase) + 0.03 * np.sin(4 * phase)
    breath = spectral(rng.standard_normal(n), bandpass(f0 * 0.8, f0 * 2.5)) * 0.10
    chiff = spectral(rng.standard_normal(n), bandpass(f0, f0 * 3)) * np.exp(-t / 0.02) * 0.35
    swell = 1 + 0.12 * np.clip((t - 0.1) / max(dur, 0.1), 0, 1)
    env = note_envelope(n, 0.012 if accent else 0.03, dur, 0.08)
    return (tone + breath + chiff) * env * swell / 1.4


@lru_cache(maxsize=None)
def taiko_hit(variant: int, low: bool = False) -> np.ndarray:
    rng = rng_for(2, variant, int(low))
    n = int((1.4 if low else 0.9) * SR)
    t = times(n)
    base, drop = (44.0, 60.0) if low else (64.0, 85.0)
    base *= 1 + 0.015 * (variant - 1)
    f = base + drop * np.exp(-t / 0.028)
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t / (0.55 if low else 0.33))
    mode2 = 0.28 * np.sin(1.59 * phase) * np.exp(-t / 0.12)
    skin = spectral(rng.standard_normal(n), lowpass(700)) * np.exp(-t / 0.045) * 0.45
    stick = spectral(rng.standard_normal(n), bandpass(300, 1800)) * np.exp(-t / 0.006) * 0.25
    out = body + mode2 + skin + stick
    return out / np.max(np.abs(out))


@lru_cache(maxsize=None)
def ka_hit(variant: int) -> np.ndarray:
    """'Ka': a stick on the taiko's rim. Woody, kept below 2 kHz."""
    rng = rng_for(3, variant)
    n = int(0.15 * SR)
    t = times(n)
    out = np.zeros(n)
    for f, a, tau in [(780, 1.0, 0.03), (1240, 0.55, 0.02), (1690, 0.25, 0.012)]:
        out += a * np.sin(2 * np.pi * f * (1 + 0.01 * variant) * t) * np.exp(-t / tau)
    out += spectral(rng.standard_normal(n), bandpass(500, 1800)) * np.exp(-t / 0.004) * 0.6
    return out / np.max(np.abs(out))


@lru_cache(maxsize=None)
def shime_hit(variant: int) -> np.ndarray:
    """Shime-daiko: small, tightly tuned drum."""
    rng = rng_for(4, variant)
    n = int(0.3 * SR)
    t = times(n)
    f = 300 * (1 + 0.012 * variant) + 110 * np.exp(-t / 0.01)
    phase = 2 * np.pi * np.cumsum(f) / SR
    out = np.sin(phase) * np.exp(-t / 0.07) + 0.3 * np.sin(1.5 * phase) * np.exp(-t / 0.04)
    out += spectral(rng.standard_normal(n), bandpass(400, 1600)) * np.exp(-t / 0.025) * 0.5
    return out / np.max(np.abs(out))


@lru_cache(maxsize=None)
def woodblock_hit(variant: int) -> np.ndarray:
    n = int(0.12 * SR)
    t = times(n)
    out = np.zeros(n)
    for f, a, tau in [(920, 1.0, 0.035), (1480, 0.35, 0.018)]:
        out += a * np.sin(2 * np.pi * f * (1 + 0.008 * variant) * t) * np.exp(-t / tau)
    return out * np.clip(t / 0.0008, 0, 1) / np.max(np.abs(out))


# --------------------------------------------------------------------------- #
# Stems: place humanised events into a loop buffer
# --------------------------------------------------------------------------- #

class Stem:
    """A mono part rendered onto the loop plus a tail that is folded back."""

    def __init__(self, name: str, stem_id: int, jitter_ms: float = 4.0, vel_spread: float = 0.08):
        self.name = name
        self.buf = np.zeros(LOOP_SAMPLES + TAIL_SAMPLES)
        self.rng = rng_for(100, stem_id)
        self.jitter_ms = jitter_ms
        self.vel_spread = vel_spread

    def humanise(self, beat: float, vel: float) -> tuple[int, float]:
        jitter = np.clip(self.rng.normal(0, self.jitter_ms), -2.5 * self.jitter_ms, 2.5 * self.jitter_ms)
        start = int(round(beat * SAMPLES_PER_BEAT + jitter * SR / 1000))
        vel *= float(np.clip(1 + self.rng.normal(0, self.vel_spread), 0.6, 1.25))
        return start % LOOP_SAMPLES, vel

    def add(self, beat: float, sound: np.ndarray, vel: float) -> None:
        start, vel = self.humanise(beat, vel)
        end = min(start + len(sound), len(self.buf))
        self.buf[start:end] += vel * sound[: end - start]

    def loop(self) -> np.ndarray:
        out = self.buf[:LOOP_SAMPLES].copy()
        out[:TAIL_SAMPLES] += self.buf[LOOP_SAMPLES:]
        return out


def drum_part(name: str, stem_id: int, hit_fn, bars_patterns, jitter_ms: float = 3.0) -> Stem:
    stem = Stem(name, stem_id, jitter_ms=jitter_ms, vel_spread=0.07)
    for bar, pattern in bars_patterns:
        for beat, vel in pattern_hits(bar, pattern):
            stem.add(beat, hit_fn(int(stem.rng.integers(0, 3))), vel)
    return stem


def notes_part(stem: Stem, notes, instrument) -> Stem:
    """notes: (midi, abs beat, length beats, velocity)."""
    for m, beat, dur, vel in notes:
        stem.add(beat, instrument(m, dur, stem.rng), vel)
    return stem


# --------------------------------------------------------------------------- #
# Score
# --------------------------------------------------------------------------- #

OSTINATO_A = [0, 3, 5, 3, 4, 3, 5, 2]  # scale steps above the bar's root, 8ths
OSTINATO_B = [0, 2, 3, 5, 4, 5, 3, 2]
OSTINATO_ACCENT = [1.0, 0.6, 0.85, 0.6, 0.9, 0.6, 0.8, 0.65]


def ostinato_bars():
    """(bar, pattern, level) for the koto ostinato; shared by both tracks."""
    plan = {}
    for b in range(1, 5):
        plan[b] = (OSTINATO_A, 0.9)
    for b in range(5, 9):
        plan[b] = (OSTINATO_A, 0.65)
    for b in range(9, 13):
        plan[b] = (OSTINATO_B, 0.85)
    for b in range(13, 17):
        plan[b] = (OSTINATO_A, 0.55)
    for b in (19, 20):
        plan[b] = (OSTINATO_B, 0.9)
    return plan


def koto_ostinato_notes():
    notes = []
    for bar, (pattern, level) in ostinato_bars().items():
        root = ROOT_STEP[HARMONY[bar - 1]]
        for i, step in enumerate(pattern):
            notes.append((degree(root + step), at(bar, i / 2), 0.5, level * OSTINATO_ACCENT[i]))
    return notes


def koto_lead_notes():
    """Koto's own statements of the motif, shared by both tracks."""
    notes = shifted(MOTIF_STRAIGHT, at(13), octaves=-1, vel=1.0)  # Echo: low octave
    notes += shifted(MOTIF_STABS, at(17), octaves=0, vel=1.0)       # Break stabs
    notes += shifted(MOTIF_STABS, at(17), octaves=-1, vel=0.8)
    return notes


def flute_round_notes():
    notes = shifted(MOTIF_SYNC, at(5), vel=1.0)
    notes += shifted(MOTIF_SYNC_LEAP, at(7), vel=1.0)
    notes += [(midi(n), b, d, 0.85) for n, b, d in COUNTERLINE]
    notes += shifted(MOTIF_DOUBLE, at(15), vel=0.9)
    notes += shifted(MOTIF_DOUBLE_TO_A, at(16), vel=0.95)
    notes += shifted(MOTIF_STABS, at(17), vel=0.9)
    return notes


def flute_sudden_death_notes():
    """The motif an octave up and more often: no bar without the call."""
    notes = shifted(MOTIF_SYNC, at(1), octaves=1, vel=0.85)
    notes += shifted(MOTIF_DOUBLE, at(3), octaves=1, vel=0.85)
    notes += shifted(MOTIF_DOUBLE_TO_A, at(4), octaves=1, vel=0.9)
    notes += shifted(MOTIF_SYNC, at(5), octaves=1, vel=1.0)
    notes += shifted(MOTIF_SYNC_LEAP[:-1], at(7), octaves=1, vel=1.0)
    notes += [(midi("D6"), at(8, 2.5), 1.5, 1.0)]
    for bar in range(9, 13):
        notes += shifted(MOTIF_DOUBLE, at(bar), octaves=1, vel=0.8 + 0.05 * (bar - 9))
    notes += shifted(MOTIF_DOUBLE, at(15), octaves=1, vel=0.95)
    notes += shifted(MOTIF_DOUBLE_TO_A, at(16), octaves=1, vel=1.0)
    notes += shifted(MOTIF_STABS, at(17), octaves=1, vel=0.9)
    notes += shifted(MOTIF_DOUBLE, at(19), octaves=0, vel=0.9)
    notes += shifted(MOTIF_DOUBLE_TO_A, at(20), octaves=1, vel=1.0)
    return notes


BOUNCE = [  # (beat, interval: R root / O octave / F fifth, length in beats)
    (0.0, "R", 0.45), (0.75, "R", 0.2), (1.5, "O", 0.35), (2.0, "R", 0.45),
    (2.75, "R", 0.2), (3.0, "F", 0.3), (3.5, "O", 0.35),
]
DRIVE = [(i / 2, iv, 0.3) for i, iv in enumerate("RROR RFOR".replace(" ", ""))]


def bass_interval(root_m: int, iv: str) -> int:
    if iv == "R":
        return root_m
    if iv == "O":
        return root_m + 12
    fifth = root_m + 7
    return fifth if (fifth - midi("D0")) % 12 in PENTATONIC else root_m + 5


def bass_notes(pattern, level: float = 1.0):
    notes = []
    for bar in range(1, BARS + 1):
        root_m = midi(BASS_ROOT[HARMONY[bar - 1]])
        if bar in (17, 18):  # Break: bass doubles the stabs on D
            for i, (_, b, d) in enumerate(MOTIF_STABS):
                if at(17, b) // BEATS_PER_BAR == bar - 1:
                    oct_up = 12 if i % 2 else 0
                    notes.append((midi("D2") + oct_up, at(17, b), min(d, 0.6), level))
            continue
        for b, iv, d in pattern:
            accent = 1.0 if b in (0.0, 2.0) else 0.8
            notes.append((bass_interval(root_m, iv), at(bar, b), d, level * accent))
    return notes


def tremolo_notes():
    """Sudden death: koto 16th tremolo climbing D5 F5 G5 A5 across each phrase."""
    notes = []
    for phrase_start in (1, 5, 9, 13):
        for k in range(4):
            bar = phrase_start + k
            m = degree(5 + k)
            for s in range(16):
                vel = (0.35 + 0.35 * s / 15) * (0.75 + 0.1 * k) * (1.0 if s % 4 == 0 else 0.8)
                notes.append((m, at(bar, s / 4), 0.25, vel))
    for bar, step in ((19, 8), (20, 9)):
        for s in range(16):
            notes.append((degree(step), at(bar, s / 4), 0.25, 0.4 + 0.45 * s / 15))
    return notes


def taiko_plan(sudden_death: bool):
    plan = []
    for bar in range(1, BARS + 1):
        if bar in (17, 18):  # Break: taiko hits with the stabs
            stab = ["."] * 16
            for _, b, _ in MOTIF_STABS:
                pos = at(17, b) - at(bar)
                if 0 <= pos < 4:
                    stab[int(pos * 4)] = "X"
            plan.append((bar, "".join(stab)))
        elif bar == 20:
            plan.append((bar, TAIKO_FILL))
        elif sudden_death and bar % 4 == 0:
            plan.append((bar, TAIKO_PHRASE_END))
        elif sudden_death:
            plan.append((bar, TAIKO_SD))
        else:
            plan.append((bar, TAIKO_GROOVE_B if bar % 2 == 0 else TAIKO_GROOVE))
    return plan


def shared_drum_stems():
    taiko = drum_part("taiko", 10, taiko_hit, taiko_plan(False))
    ka = drum_part("ka", 11, ka_hit, [(b, KA_BUSY if b in (4, 8, 12, 16) else KA_BACKBEAT)
                                      for b in range(1, BARS + 1) if b not in (17, 18)])
    shime = drum_part("shime", 12, shime_hit,
                      [(b, SHIME_SPARSE if b <= 4 else SHIME_8THS) for b in range(1, BARS + 1) if b not in (17, 18)])
    wood = drum_part("woodblock", 13, woodblock_hit, [(b, WOODBLOCK_OFFBEATS) for b in range(9, 17)])
    return taiko, ka, shime, wood


# --------------------------------------------------------------------------- #
# Mix
# --------------------------------------------------------------------------- #

def pan(mono: np.ndarray, position: float) -> np.ndarray:
    """Constant-power pan, -1 left .. +1 right."""
    angle = (position + 1) * np.pi / 4
    return np.stack([mono * np.cos(angle), mono * np.sin(angle)])


@lru_cache(maxsize=1)
def reverb_ir_spectrum() -> np.ndarray:
    """Stereo room: decaying noise, darker as it decays, 18 ms pre-delay."""
    rng = rng_for(9)
    n = int(1.6 * SR)
    t = times(n)
    ir = np.zeros((2, LOOP_SAMPLES))
    pre = int(0.018 * SR)
    for ch in range(2):
        noise = rng.standard_normal(n) * np.exp(-6.9 * t / 1.3)
        noise = spectral(noise, chain(lowpass(4500), highpass(180), sfx_dip(6)))
        ir[ch, pre:pre + n] = noise / np.sqrt(np.sum(noise ** 2))
    return np.fft.rfft(ir, axis=1)


def reverb(stereo_send: np.ndarray) -> np.ndarray:
    mono = stereo_send.mean(axis=0)
    return np.fft.irfft(np.fft.rfft(mono)[None, :] * reverb_ir_spectrum(), LOOP_SAMPLES, axis=1)


# name -> (gain, pan, reverb send, eq)
MIX = {
    "taiko":      (0.60, 0.0, 0.12, highpass(35)),
    "odaiko":     (0.50, 0.0, 0.10, highpass(30)),
    "ka":         (0.60, -0.3, 0.15, lowpass(2200)),
    "shime":      (0.60, 0.3, 0.12, lowpass(2500)),
    "shime_sd":   (0.45, 0.45, 0.10, lowpass(2500)),
    "woodblock":  (0.30, -0.5, 0.20, lowpass(2500)),
    "bass":       (0.50, 0.0, 0.0, chain(highpass(32), lowpass(900))),
    "koto":       (0.75, -0.3, 0.30, chain(highpass(150), lowpass(3600), sfx_dip(4))),
    "koto_lead":  (0.60, 0.1, 0.30, chain(highpass(120), lowpass(3600), sfx_dip(4))),
    "tremolo":    (0.60, 0.45, 0.35, chain(highpass(250), lowpass(3200), sfx_dip(5))),
    "flute":      (0.32, 0.2, 0.38, chain(highpass(300), lowpass(4500), sfx_dip(5))),
}
MASTER_EQ = chain(highpass(28), sfx_dip(3.0))
LIMIT_KNEE = 0.55


def soft_limit(x: np.ndarray) -> np.ndarray:
    """Linear below the knee, tanh-rounded above: tames taiko peaks, sample-wise
    so the loop seam is untouched."""
    mag = np.abs(x)
    over = np.maximum(mag - LIMIT_KNEE, 0)
    room = 1 - LIMIT_KNEE
    return np.sign(x) * np.where(mag > LIMIT_KNEE, LIMIT_KNEE + room * np.tanh(over / room), mag)


def mix(stems: list[Stem]) -> np.ndarray:
    dry = np.zeros((2, LOOP_SAMPLES))
    send = np.zeros((2, LOOP_SAMPLES))
    for stem in stems:
        gain, position, rev, eq = MIX[stem.name]
        mono = spectral(stem.loop(), eq) * gain
        st = pan(mono, position)
        dry += st
        send += st * rev
    wet = reverb(send)
    out = dry + 0.9 * wet
    return np.stack([spectral(ch, MASTER_EQ) for ch in out])


# --------------------------------------------------------------------------- #
# Output and analysis
# --------------------------------------------------------------------------- #

def write_wav(path: Path, stereo: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(stereo.T * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2")
        return data.reshape(-1, w.getnchannels()).T.astype(np.float64)


def db(x: float) -> float:
    return 20 * np.log10(max(x, 1e-12))


def analyse(path: Path) -> dict:
    raw = read_wav(path)
    x = raw / 32768
    steps = np.abs(np.diff(x, axis=1))
    seam = np.abs(x[:, 0] - x[:, -1])
    spec = np.abs(np.fft.rfft(x.mean(axis=0))) ** 2
    f = np.fft.rfftfreq(x.shape[1], 1 / SR)
    bars_rms = [db(np.sqrt(np.mean(x[:, int(at(b) * SAMPLES_PER_BEAT):int(at(b + 1) * SAMPLES_PER_BEAT)] ** 2)))
                for b in range(1, BARS + 1)]
    return {
        "samples": x.shape[1],
        "seconds": x.shape[1] / SR,
        "peak_dbfs": db(np.max(np.abs(x))),
        "rms_dbfs": db(np.sqrt(np.mean(x ** 2))),
        "clipped": int(np.sum(np.abs(raw) >= 32767)),
        "dc": [float(c) for c in x.mean(axis=1)],
        "seam": [float(s) for s in seam],
        "step_p99": float(np.percentile(steps, 99)),
        "band_2_5k_pct": 100 * spec[(f >= 2000) & (f < 5000)].sum() / spec.sum(),
        "band_0_2k_pct": 100 * spec[f < 2000].sum() / spec.sum(),
        "quietest_bar_db": min(bars_rms),
        "loudest_bar_db": max(bars_rms),
    }


def report(name: str, a: dict) -> None:
    print(f"{name}")
    print(f"  length   {a['samples']} samples = {a['seconds']:.3f} s ({BARS} bars, {LOOP_BEATS} beats @ {BPM} BPM)")
    print(f"  peak     {a['peak_dbfs']:.2f} dBFS   RMS {a['rms_dbfs']:.2f} dBFS   clipped samples {a['clipped']}")
    print(f"  DC       L {a['dc'][0]:+.2e}  R {a['dc'][1]:+.2e}")
    print(f"  seam     |last-first| L {a['seam'][0]:.5f} R {a['seam'][1]:.5f}  (99th pct step {a['step_p99']:.5f})")
    print(f"  spectrum <2 kHz {a['band_0_2k_pct']:.1f}%   2-5 kHz {a['band_2_5k_pct']:.2f}% of energy")
    print(f"  bars     quietest {a['quietest_bar_db']:.1f} dBFS, loudest {a['loudest_bar_db']:.1f} dBFS")


def main() -> None:
    taiko, ka, shime, wood = shared_drum_stems()
    koto_ost = notes_part(Stem("koto", 20, jitter_ms=5), koto_ostinato_notes(), koto)
    koto_lead = notes_part(Stem("koto_lead", 21, jitter_ms=4), koto_lead_notes(), koto)
    shared = [ka, shime, wood, koto_ost, koto_lead]

    round_bass = notes_part(Stem("bass", 30, jitter_ms=3), bass_notes(BOUNCE), lambda m, d, r: bass(m, d))
    round_flute = notes_part(Stem("flute", 40, jitter_ms=6), flute_round_notes(),
                             lambda m, d, r: flute(m, d, r, accent=d <= 0.5))
    round_mix = mix(shared + [taiko, round_bass, round_flute])

    sd_taiko = drum_part("taiko", 50, taiko_hit, taiko_plan(True))
    odaiko = drum_part("odaiko", 51, lambda v: taiko_hit(v, low=True),
                       [(b, ODAIKO_QUARTERS) for b in range(1, BARS + 1) if b not in (17, 18)])
    shime_sd = drum_part("shime_sd", 52, shime_hit,
                         [(b, SHIME_ROLL if b % 4 == 0 else SHIME_16THS) for b in range(1, BARS + 1)
                          if b not in (17, 18)], jitter_ms=2.5)
    sd_bass = notes_part(Stem("bass", 53, jitter_ms=2.5), bass_notes(DRIVE, 0.9), lambda m, d, r: bass(m, d))
    sd_flute = notes_part(Stem("flute", 54, jitter_ms=4), flute_sudden_death_notes(),
                          lambda m, d, r: flute(m, d, r, accent=True))
    trem = notes_part(Stem("tremolo", 55, jitter_ms=3), tremolo_notes(), koto)
    sd_mix = mix(shared + [sd_taiko, odaiko, shime_sd, sd_bass, sd_flute, trem])

    # One master gain for both, so the shared parts sit at the same level and a
    # crossfade does not jump; the louder file peaks at PEAK_DBFS.
    peak = max(np.max(np.abs(round_mix)), np.max(np.abs(sd_mix)))
    gain = 10 ** (PEAK_DBFS / 20) / soft_limit(np.array([1.0]))[0]
    outputs = {
        "round_theme.wav": soft_limit(round_mix / peak) * gain,
        "round_sudden_death.wav": soft_limit(sd_mix / peak) * gain,
    }
    results = {}
    for name, data in outputs.items():
        path = OUT_DIR / name
        write_wav(path, data)
        results[name] = analyse(path)
        report(f"assets/audio/music/{name}", results[name])
    lengths = {a["samples"] for a in results.values()}
    print(f"equal length: {len(lengths) == 1} ({lengths.pop() if len(lengths) == 1 else lengths})")


if __name__ == "__main__":
    main()
