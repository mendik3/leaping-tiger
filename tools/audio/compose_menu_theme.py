#!/usr/bin/env python3
"""Zoon main theme: plays on the main menu and in the Room while friends wait.

Renders assets/audio/music/menu_theme.wav (16-bit PCM, 44.1 kHz, stereo).

Key:    D minor pentatonic (D F G A C), E only as a passing note.
Tempo:  96 BPM, 4/4.
Loop:   20 bars = 80 beats = 50.000 s = 2,205,000 samples, seamless.
        Everything that rings past the end of bar 20 (note tails, reverb,
        echoes) is folded back onto the start, so the file loops with no seam.

Form (bars):
     1-2   Intro   koto arpeggios, wood block, bass and taiko settle in.
     3-10  A       bamboo flute states the Zoon call (3-4), the koto answers
                   with a variation (5-6), the flute calls again reaching up to
                   D6 (7-8), then a cheeky cadence phrase (9-10).
    11-16  B       the koto takes the lead with the call's rhythm moved onto
                   F (relative-major colour), flute holds a soft low line,
                   half-time taiko and strummed koto chords.
    17-20  A'      flute and koto (an octave below) play the call together,
                   one last rising run to D6 and a falling answer to D5 over
                   a G chord that leads back into the intro.

Run:  python3 tools/audio/compose_menu_theme.py
Needs Python 3 and numpy only. The random seed is fixed, so the output is
byte-identical between runs.
"""

from __future__ import annotations

import math
import pathlib
import wave

import numpy as np

# --------------------------------------------------------------------------
# Constants

SR = 44100
BPM = 96
BEATS_PER_BAR = 4
BARS = 20
SEED = 1996

BEAT_S = 60.0 / BPM                                   # 0.625 s
BAR_SAMPLES = round(SR * BEAT_S * BEATS_PER_BAR)      # 110250, exact
LOOP_SAMPLES = BAR_SAMPLES * BARS                     # 2,205,000
TAIL_SAMPLES = SR * 5                                 # rendered past the loop, then folded

SWING = 0.035          # off-beat 8ths land this many beats late: a light bounce
TIMING_JITTER_S = 0.006
VELOCITY_JITTER = 0.07

OUT_PATH = (pathlib.Path(__file__).resolve().parents[2]
            / "assets" / "audio" / "music" / "menu_theme.wav")

rng = np.random.default_rng(SEED)

# --------------------------------------------------------------------------
# Notes and score parsing

_PITCH_CLASS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def note_freq(name: str) -> float:
    """'D5' -> Hz. Accepts sharps and flats ('C#4', 'Bb3')."""
    pc = _PITCH_CLASS[name[0]]
    rest = name[1:]
    if rest.startswith("#"):
        pc += 1
        rest = rest[1:]
    elif rest.startswith("b"):
        pc -= 1
        rest = rest[1:]
    midi = (int(rest) + 1) * 12 + pc
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def phrase(bar: int, beat: float, text: str) -> list[tuple[float, str, float]]:
    """'D5:.5 F5:.5 r:1 | ...' starting at (bar, beat) -> [(abs_beat, note, beats)].

    Bars are 1-based. 'r' is a rest; '|' is only a visual bar line.
    """
    t = (bar - 1) * BEATS_PER_BAR + beat
    out = []
    for token in text.split():
        if token == "|":
            continue
        name, dur_s = token.split(":")
        dur = float(dur_s)
        if name != "r":
            out.append((t, name, dur))
        t += dur
    return out


# The Zoon call (docs/audio.md): a rising call and a falling answer.
ZOON_CALL = "D5:.5 F5:.5 G5:1 A5:.5 C6:.5 A5:1 | G5:.5 F5:.5 D5:2"
ZOON_CALL_LOW = "D4:.5 F4:.5 G4:1 A4:.5 C5:.5 A4:1 | G4:.5 F4:.5 D4:2"

# --------------------------------------------------------------------------
# Harmony: one chord per bar. Voicings stay inside the pentatonic.

CHORDS = {
    #          koto voicing (low -> high)     bass root, fifth
    "Dm7":   (["D4", "F4", "A4", "C5"], "D2", "A2"),
    "Csus2": (["C4", "D4", "G4", "C5"], "C2", "G2"),
    "Gsus":  (["G3", "C4", "D4", "G4"], "G2", "D3"),
    "F6":    (["F4", "A4", "C5", "D5"], "F2", "C3"),
    "Am7":   (["A3", "C4", "G4", "A4"], "A2", "C3"),
}

PROGRESSION = [
    "Dm7", "Csus2",                                          # intro   1-2
    "Dm7", "Dm7", "Csus2", "Dm7", "Dm7", "F6", "Gsus", "Am7",  # A       3-10
    "F6", "Csus2", "Gsus", "Dm7", "F6", "Am7",               # B      11-16
    "Dm7", "Dm7", "F6", "Gsus",                              # A'     17-20
]
assert len(PROGRESSION) == BARS

SECTION = (["intro"] * 2 + ["A"] * 8 + ["B"] * 6 + ["A2"] * 4)

# --------------------------------------------------------------------------
# Melody parts

FLUTE = (
    phrase(3, 0, ZOON_CALL)                                            # the call
    + phrase(7, 0, "D5:.5 F5:.5 G5:1 A5:.5 C6:.5 D6:1 | C6:.5 A5:.5 G5:1 A5:2")
    + phrase(9, 0, "G5:.25 A5:.25 G5:.5 F5:.5 D5:.5 F5:1 G5:1 "
                   "| A5:1 C6:.5 A5:.5 G5:1 E5:.5 G5:.5")
    + phrase(16, 3, "A4:.5 C5:.5")                                     # pickup
    + phrase(17, 0, ZOON_CALL)
    + phrase(19, 0, "D5:.5 F5:.5 G5:.5 A5:.5 C6:1 D6:1 | C6:.5 A5:.5 G5:1 D5:2")
)

# Soft, low flute line under the koto lead in the B section.
FLUTE_SOFT = phrase(11, 0, "C5:2 A4:2 | G4:2 D5:2 | D5:4 | A4:2 C5:2 "
                           "| C5:2 D5:2 | E5:2 C5:1 r:1")

KOTO_LEAD = (
    phrase(4, 3, "G4:.5 A4:.5")                                        # pickup
    + phrase(5, 0, "A4:.5 C5:.5 D5:1 F5:.5 G5:.5 F5:1 | D5:.5 C5:.5 D5:2")  # answer
    + phrase(6, 3, "A4:.5 C5:.5")                                      # pickup
    # B: the call's rhythm moved onto F, then varied.
    + phrase(11, 0, "F5:.5 A5:.5 C6:1 D6:.5 C6:.5 A5:1 | G5:.5 A5:.5 G5:1 D5:.5 C5:.5 D5:1 "
                    "| G5:.5 C6:.5 D6:1 C6:.5 A5:.5 G5:1 | F5:.5 G5:.5 A5:2 r:1 "
                    "| C6:.5 D6:.5 C6:.5 A5:.5 G5:.5 A5:.5 C6:1 | A5:1 G5:.5 E5:.5 D5:1 r:1")
    + phrase(17, 0, ZOON_CALL_LOW)                                     # doubles the flute
    + phrase(18, 3, "A4:.25 C5:.25 D5:.5")
)

# --------------------------------------------------------------------------
# Accompaniment generated from the progression


def koto_harmony() -> list[tuple[float, str, float, float]]:
    """(beat, note, beats, velocity). 8th-note arpeggios in A, syncopated strums in B."""
    events = []
    arp = [0, 2, 3, 2, 1, 2, 3, 2]
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        voicing = CHORDS[chord][0]
        bar_t = i * BEATS_PER_BAR
        if section == "B":
            for beat, vel in ((0.0, 0.8), (1.5, 0.6), (2.5, 0.65)):
                for k, name in enumerate(voicing):       # rolled strum, low to high
                    events.append((bar_t + beat + k * 0.035, name, 1.0, vel * (0.8 + 0.07 * k)))
        else:
            for step, idx in enumerate(arp):
                vel = 0.75 if step % 4 == 0 else 0.55
                events.append((bar_t + step * 0.5, voicing[idx], 0.5, vel))
    return events


def bass_line() -> list[tuple[float, str, float, float]]:
    """Bouncy root / fifth / octave line. Half-time and longer notes in B."""
    events = []
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        _, root, fifth = CHORDS[chord]
        octave = root[:-1] + str(int(root[-1]) + 1)
        bar_t = i * BEATS_PER_BAR
        if section == "B":
            pattern = [(0, root, 1.25, 1.0), (1.5, fifth, 0.4, 0.7), (2, octave, 0.9, 0.8),
                       (3, root, 0.4, 0.75), (3.5, fifth, 0.4, 0.7)]
        else:
            pattern = [(0, root, 0.45, 1.0), (0.75, root, 0.2, 0.6), (1.5, octave, 0.3, 0.8),
                       (2, fifth, 0.45, 0.85), (3, root, 0.3, 0.8), (3.5, octave, 0.3, 0.75)]
        for beat, name, dur, vel in pattern:
            events.append((bar_t + beat, name, dur, vel))
    return events


def drum_groove() -> dict[str, list[tuple[float, float]]]:
    """(beat, velocity) for taiko, shime (small drum) and wood block."""
    taiko, shime, block_hi, block_lo = [], [], [], []
    for i, section in enumerate(SECTION):
        b = i * BEATS_PER_BAR
        bar_no = i + 1
        if section == "B":
            taiko += [(b, 0.9), (b + 2, 0.5)]
            shime += [(b + 3, 0.5)]
            for beat in range(4):
                (block_hi if beat % 2 else block_lo).append((b + beat, 0.4))
        else:
            if bar_no == 1:
                taiko += [(b, 0.8)]
            else:
                taiko += [(b, 1.0), (b + 2.5, 0.55), (b + 3, 0.7)]
                shime += [(b + 1, 0.55), (b + 3, 0.6), (b + 3.75, 0.25)]
            for k, beat in enumerate((0.5, 1.5, 2.5, 3.5)):
                (block_hi if k % 2 == 0 else block_lo).append((b + beat, 0.5))
        if bar_no in (10, 16, 20):                       # fills into the next section
            shime += [(b + 3.25, 0.35), (b + 3.5, 0.45), (b + 3.75, 0.55)]
    return {"taiko": taiko, "shime": shime, "block_hi": block_hi, "block_lo": block_lo}


# --------------------------------------------------------------------------
# DSP helpers


def fft_filter(x: np.ndarray, lo: float | None = None, hi: float | None = None,
               order: int = 2) -> np.ndarray:
    """Zero-phase Butterworth-shaped band filter in the frequency domain."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    gain = np.ones_like(f)
    if hi is not None:
        gain /= np.sqrt(1.0 + (f / hi) ** (2 * order))
    if lo is not None:
        with np.errstate(divide="ignore"):
            gain /= np.sqrt(1.0 + (lo / np.maximum(f, 1e-9)) ** (2 * order))
    return np.fft.irfft(spec * gain, len(x))


def fade_out(x: np.ndarray, seconds: float) -> np.ndarray:
    n = min(len(x), int(seconds * SR))
    if n > 0:
        x[-n:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, n))
    return x


def pan(mono: np.ndarray, position: float) -> np.ndarray:
    """Constant-power pan, position -1 (left) .. +1 (right) -> (2, n)."""
    angle = (position + 1.0) * math.pi / 4.0
    return np.vstack([mono * math.cos(angle), mono * math.sin(angle)])


# --------------------------------------------------------------------------
# Instruments. Each returns a mono numpy array starting at the note onset.


def bamboo_flute(freq: float, dur_s: float, vel: float) -> np.ndarray:
    """Breathy sine with a small scoop into the note, delayed vibrato and a chiff."""
    release = 0.14
    n = int((dur_s + release) * SR)
    t = np.arange(n) / SR
    vib_amount = np.clip((t - 0.16) / 0.25, 0.0, 1.0)
    vibrato = 1.0 + 0.0055 * np.sin(2 * math.pi * 5.3 * t) * vib_amount
    scoop = 1.0 - 0.028 * np.exp(-t / 0.035)             # ~50 cents from below
    phase = 2 * math.pi * np.cumsum(freq * vibrato * scoop) / SR
    tone = (np.sin(phase) + 0.22 * np.sin(2 * phase)
            + 0.07 * np.sin(3 * phase) + 0.02 * np.sin(4 * phase))

    breath = fft_filter(rng.standard_normal(n), lo=freq * 0.8, hi=freq * 1.6, order=2)
    breath /= np.max(np.abs(breath)) + 1e-9
    air = fft_filter(rng.standard_normal(n), lo=900, hi=2500, order=1)
    air /= np.max(np.abs(air)) + 1e-9

    attack = 0.045
    env = np.ones(n)
    a = int(attack * SR)
    env[:a] = 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, a))
    env *= 1.0 - 0.12 * np.clip(t / max(dur_s, 1e-3), 0.0, 1.0)  # gentle sag
    r0 = int(dur_s * SR)
    env[r0:] *= np.exp(-(t[r0:] - dur_s) / (release / 4))
    chiff = np.exp(-t / 0.025)

    out = env * (0.85 * tone + 0.12 * breath + 0.05 * air) + 0.06 * chiff * air
    return fade_out(out * vel, 0.01)


def koto(freq: float, dur_s: float, vel: float, ring_s: float = 1.4) -> np.ndarray:
    """Karplus-Strong pluck, tuned exactly by resampling, damped after the note."""
    period = int(SR / freq)
    f_ks = SR / (period + 0.5)                          # the loop's real pitch
    length = int((dur_s + ring_s) * SR)
    m = int(length * freq / f_ks) + 4

    excite = rng.standard_normal(period + 1)
    excite = np.convolve(excite, np.ones(3) / 3, mode="same")   # softer pick
    excite -= np.roll(excite, max(1, period // 7))       # plucked near the bridge
    excite -= excite.mean()
    excite *= 0.6 + 0.4 * vel

    y = np.zeros(m)
    y[:period + 1] = excite
    t60 = 1.1 + 180.0 / freq                            # low strings ring longer
    g = 10 ** (-3.0 / (t60 * f_ks))
    start = period + 1
    while start < m:
        end = min(start + period, m)
        y[start:end] = g * 0.5 * (y[start - period:end - period]
                                  + y[start - period - 1:end - period - 1])
        start = end

    idx = np.arange(length) * (freq / f_ks)             # read at the target pitch
    out = np.interp(idx, np.arange(m), y)

    t = np.arange(length) / SR
    damp_at = dur_s + 0.25                               # finger damps the string
    env = np.where(t < damp_at, 1.0, np.exp(-(t - damp_at) / 0.12))
    body = 0.35 * np.sin(2 * math.pi * freq * t) * np.exp(-t / 0.18)  # wooden body thump
    out = (out + body) * env
    return fade_out(out * vel, 0.01)


def bass(freq: float, dur_s: float, vel: float) -> np.ndarray:
    """Round, bouncy plucked bass: a small pitch 'boing' and fast-fading overtones."""
    release = 0.06
    n = int((dur_s + release) * SR)
    t = np.arange(n) / SR
    bend = 1.0 + 0.05 * np.exp(-t / 0.025)
    phase = 2 * math.pi * np.cumsum(freq * bend) / SR
    tone = (np.sin(phase) + 0.45 * np.sin(2 * phase) * np.exp(-t / 0.12)
            + 0.18 * np.sin(3 * phase) * np.exp(-t / 0.06))
    env = np.minimum(1.0, t / 0.004) * (0.55 + 0.45 * np.exp(-t / 0.15))
    r0 = int(dur_s * SR)
    env[r0:] *= np.exp(-(t[r0:] - dur_s) / (release / 4))
    return fade_out(np.tanh(1.4 * tone * env) * vel, 0.005)


def taiko(vel: float) -> np.ndarray:
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    freq = 62.0 + 70.0 * np.exp(-t / 0.045)
    phase = 2 * math.pi * np.cumsum(freq) / SR
    tone = np.sin(phase) * np.exp(-t / 0.28) + 0.3 * np.sin(1.52 * phase) * np.exp(-t / 0.12)
    skin = fft_filter(rng.standard_normal(n), lo=80, hi=900, order=2)
    skin = skin / (np.max(np.abs(skin)) + 1e-9) * np.exp(-t / 0.03)
    return fade_out((tone + 0.35 * skin) * vel, 0.05)


def shime(vel: float) -> np.ndarray:
    """Small, tight drum: high pitch drop and a short skin slap."""
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    freq = 220.0 + 140.0 * np.exp(-t / 0.015)
    phase = 2 * math.pi * np.cumsum(freq) / SR
    tone = np.sin(phase) * np.exp(-t / 0.07)
    slap = fft_filter(rng.standard_normal(n), lo=400, hi=1800, order=2)
    slap = slap / (np.max(np.abs(slap)) + 1e-9) * np.exp(-t / 0.012)
    return fade_out((tone + 0.4 * slap) * vel, 0.02)


def wood_block(freq: float, vel: float) -> np.ndarray:
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    out = (np.sin(2 * math.pi * freq * t) * np.exp(-t / 0.035)
           + 0.25 * np.sin(2 * math.pi * freq * 2.31 * t) * np.exp(-t / 0.012))
    out *= np.minimum(1.0, t / 0.0008)
    return fade_out(out * vel, 0.01)


# --------------------------------------------------------------------------
# Rendering onto the loop


def beat_to_sample(beat: float, humanise: bool = True) -> int:
    frac = beat % 1.0
    if abs(frac - 0.5) < 1e-6:                          # swung off-beat 8th
        beat += SWING
    t = beat * BEAT_S
    if humanise:
        t += rng.normal(0.0, TIMING_JITTER_S)
    return int(round(t * SR)) % LOOP_SAMPLES            # notes nudged before 0 wrap to the end


def human_vel(vel: float) -> float:
    return float(np.clip(vel * rng.normal(1.0, VELOCITY_JITTER), 0.05, 1.2))


class Bus:
    """A mono track one loop long plus a tail that is folded back onto the start."""

    def __init__(self) -> None:
        self.buf = np.zeros(LOOP_SAMPLES + TAIL_SAMPLES)

    def add(self, start: int, sound: np.ndarray) -> None:
        end = min(start + len(sound), len(self.buf))
        self.buf[start:end] += sound[:end - start]

    def looped(self) -> np.ndarray:
        out = self.buf[:LOOP_SAMPLES].copy()
        out[:TAIL_SAMPLES] += self.buf[LOOP_SAMPLES:]
        return out


def render_melody(events, instrument, gain: float, accent_downbeats: bool = True) -> np.ndarray:
    bus = Bus()
    for beat, name, dur in events:
        vel = 0.85
        if accent_downbeats and beat % 1.0 == 0.0:
            vel = 1.0
        # Leave a small breath between notes: play 92 % of the written length.
        sound = instrument(note_freq(name), dur * BEAT_S * 0.92, human_vel(vel))
        bus.add(beat_to_sample(beat), sound)
    return bus.looped() * gain


def render_voiced(events, instrument, gain: float) -> np.ndarray:
    bus = Bus()
    for beat, name, dur, vel in events:
        sound = instrument(note_freq(name), dur * BEAT_S * 0.9, human_vel(vel))
        bus.add(beat_to_sample(beat), sound)
    return bus.looped() * gain


def render_hits(hits, make, gain: float) -> np.ndarray:
    bus = Bus()
    for beat, vel in hits:
        bus.add(beat_to_sample(beat), make(human_vel(vel)))
    return bus.looped() * gain


# --------------------------------------------------------------------------
# Effects (all circular, so they wrap around the loop seam)


def circular_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n = len(x)
    padded = np.zeros(n)
    padded[:len(ir)] = ir
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(padded), n)


def reverb_ir(seed_offset: int, seconds: float = 1.8) -> np.ndarray:
    """Small hall: pre-delay, a few early reflections, then a darkening noise tail."""
    local = np.random.default_rng(SEED + seed_offset)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    tail = local.standard_normal(n) * np.exp(-t / 0.26)
    tail *= np.minimum(1.0, t / 0.03)
    bright = fft_filter(tail, hi=6000, order=1) * np.exp(-t / 0.2)
    dark = fft_filter(tail, hi=1500, order=1)
    ir = 0.4 * bright + 0.6 * dark
    for delay_ms, amp in ((11, 0.5), (17, -0.35), (23, 0.3), (31, -0.25)):
        ir[int((delay_ms + seed_offset) * SR / 1000)] += amp * 4
    ir = np.concatenate([np.zeros(int(0.022 * SR)), ir])
    return ir / np.sqrt(np.sum(ir ** 2))


def master_eq(x: np.ndarray) -> np.ndarray:
    """Circular EQ: high-pass below 30 Hz (and no DC), dip 2-5 kHz for the sound effects."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    with np.errstate(divide="ignore"):
        hp = 1.0 / np.sqrt(1.0 + (30.0 / np.maximum(f, 1e-9)) ** 4)
    dip = 1.0 - 0.25 * np.exp(-(np.log2(np.maximum(f, 1.0) / 3200.0) / 0.7) ** 2)
    gain = hp * dip
    gain[0] = 0.0
    return np.fft.irfft(spec * gain, len(x))


# --------------------------------------------------------------------------


def mix() -> np.ndarray:
    drums = drum_groove()

    flute = render_melody(FLUTE, bamboo_flute, 0.42)
    flute_soft = render_melody(FLUTE_SOFT, bamboo_flute, 0.2, accent_downbeats=False)
    koto_lead = render_melody(KOTO_LEAD, koto, 0.5)
    koto_harm = render_voiced(koto_harmony(), lambda f, d, v: koto(f, d, v, ring_s=0.8), 0.2)
    bass_bus = render_voiced(bass_line(), bass, 0.42)
    taiko_bus = render_hits(drums["taiko"], taiko, 0.55)
    shime_bus = render_hits(drums["shime"], shime, 0.2)
    block_bus = (render_hits(drums["block_hi"], lambda v: wood_block(980.0, v), 0.13)
                 + render_hits(drums["block_lo"], lambda v: wood_block(740.0, v), 0.13))

    #          signal       pan    reverb send
    tracks = [(flute,       -0.1,  0.30),
              (flute_soft,  -0.35, 0.35),
              (koto_lead,    0.25, 0.22),
              (koto_harm,   -0.45, 0.20),
              (bass_bus,     0.0,  0.03),
              (taiko_bus,    0.0,  0.12),
              (shime_bus,    0.3,  0.15),
              (block_bus,    0.5,  0.15)]

    dry = np.zeros((2, LOOP_SAMPLES))
    send = np.zeros(LOOP_SAMPLES)
    for signal, position, amount in tracks:
        dry += pan(signal, position)
        send += signal * amount

    # Ping-pong echo on the flute (dotted 8th), quiet: a little space and cheek.
    d = int(round(0.75 * BEAT_S * SR))
    flute_all = flute + flute_soft
    dry[0] += 0.22 * np.roll(flute_all, d)
    dry[1] += 0.14 * np.roll(flute_all, 2 * d)

    wet = np.vstack([circular_convolve(send, reverb_ir(0)),
                     circular_convolve(send, reverb_ir(3))])
    out = dry + 0.9 * wet

    out = np.vstack([master_eq(out[0]), master_eq(out[1])])
    out /= np.max(np.abs(out))
    out = np.tanh(1.4 * out) / math.tanh(1.4)           # gentle glue
    out -= out.mean(axis=1, keepdims=True)
    peak_target = 10 ** (-1.0 / 20.0)                   # -1 dBFS
    return out / np.max(np.abs(out)) * peak_target


def write_wav(path: pathlib.Path, stereo: np.ndarray) -> np.ndarray:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(stereo.T * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return pcm


def report(pcm: np.ndarray) -> None:
    x = pcm.astype(np.float64) / 32768.0
    peak = np.max(np.abs(x))
    rms = np.sqrt(np.mean(x ** 2))
    clipped = int(np.sum(np.abs(pcm.astype(np.int32)) >= 32767))
    dc = x.mean(axis=0)
    seam = np.abs(x[0] - x[-1])
    typical = np.median(np.abs(np.diff(x, axis=0)), axis=0)
    p99 = np.percentile(np.abs(np.diff(x, axis=0)), 99, axis=0)
    # Quietest 0.5 s window, to catch unintended silence.
    win = SR // 2
    windows = x[: len(x) // win * win].reshape(-1, win, 2)
    quietest = np.min(np.sqrt(np.mean(windows ** 2, axis=(1, 2))))
    print(f"wrote {OUT_PATH}")
    print(f"  duration   {len(x) / SR:.3f} s  ({len(x)} samples, {BARS} bars, "
          f"{BARS * BEATS_PER_BAR} beats @ {BPM} BPM)")
    print(f"  peak       {20 * math.log10(peak):.2f} dBFS")
    print(f"  rms        {20 * math.log10(rms):.2f} dBFS")
    print(f"  clipped    {clipped} samples")
    print(f"  dc offset  L {dc[0]:+.6f}  R {dc[1]:+.6f}")
    print(f"  seam jump  L {seam[0]:.5f}  R {seam[1]:.5f}   "
          f"(median step L {typical[0]:.5f} R {typical[1]:.5f}, 99th pct {p99[0]:.5f})")
    print(f"  quietest 0.5 s window  {20 * math.log10(quietest + 1e-12):.1f} dBFS rms")
    print(f"  file size  {OUT_PATH.stat().st_size / 1e6:.2f} MB")


def main() -> None:
    pcm = write_wav(OUT_PATH, mix())
    report(pcm)


if __name__ == "__main__":
    main()
