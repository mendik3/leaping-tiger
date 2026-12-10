#!/usr/bin/env python3
"""Render Leaping Tiger's sound effects to assets/audio/sfx/<name>.wav.

Everything is synthesised here (Python 3 + numpy only), so anyone can
regenerate the set. Every effect uses a fixed random seed, so the output is
byte-identical between runs.

    python3 tools/audio/make_sfx.py            # render every effect
    python3 tools/audio/make_sfx.py hit_1 dodge # render only these
    python3 tools/audio/make_sfx.py --list      # list effect names

Pitched sounds and stingers follow the musical brief in docs/audio.md:
D minor pentatonic (D F G A C) and the Tiger call motif.
Gameplay sounds are mono (Godot pans them in 3D); stingers are stereo.
"""

from __future__ import annotations

import sys
import wave
import zlib
from pathlib import Path
from typing import Callable

import numpy as np

import make_voice as vx  # formant voice, temple gong and wind chimes (it does not import this file)

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "audio" / "sfx"
PEAK_DBFS = -1.0

# --- Musical brief --------------------------------------------------------

NOTE = {
    "D2": 73.42, "D3": 146.83, "A3": 220.00, "D4": 293.66, "F4": 349.23, "G4": 392.00,
    "A4": 440.00, "C5": 523.25, "D5": 587.33, "E5": 659.26, "F5": 698.46,
    "G5": 783.99, "A5": 880.00, "C6": 1046.50, "D6": 1174.66, "F6": 1396.91,
    "G6": 1567.98, "A6": 1760.00,
}

# The Tiger call: (note, beats). Bar 1 is the rising call, bar 2 the answer.
MOTIF_CALL = [("D5", 0.5), ("F5", 0.5), ("G5", 1.0), ("A5", 0.5), ("C6", 0.5), ("A5", 1.0)]
MOTIF_ANSWER = [("G5", 0.5), ("F5", 0.5), ("D5", 2.0)]


# --- Helpers ----------------------------------------------------------------

def rng_for(name: str) -> np.random.Generator:
    """A fixed random stream per effect, so renders are reproducible."""
    return np.random.default_rng(zlib.crc32(name.encode()))


def times(duration: float) -> np.ndarray:
    return np.arange(int(round(duration * SR))) / SR


def silence(duration: float) -> np.ndarray:
    return np.zeros(int(round(duration * SR)))


def decay(t: np.ndarray, time_constant: float) -> np.ndarray:
    """Exponential decay envelope, 1 at t=0."""
    return np.exp(-t / time_constant)


def attack_decay(t: np.ndarray, attack: float, time_constant: float) -> np.ndarray:
    """Linear rise over `attack` seconds, then exponential decay."""
    rise = np.clip(t / max(attack, 1e-6), 0.0, 1.0)
    return rise * np.exp(-np.maximum(t - attack, 0.0) / time_constant)


def swell(t: np.ndarray, peak_at: float, rise_power: float = 2.0, fall_tc: float = 0.05) -> np.ndarray:
    """Envelope that curves up to 1 at `peak_at`, then falls exponentially."""
    rise = np.clip(t / peak_at, 0.0, 1.0) ** rise_power
    fall = np.exp(-np.maximum(t - peak_at, 0.0) / fall_tc)
    return rise * fall


def osc(freq: np.ndarray | float, n: int, phase: float = 0.0) -> np.ndarray:
    """Sine oscillator; `freq` may be a per-sample array for sweeps."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def sweep(f_start: float, f_end: float, n: int, curve: str = "exp") -> np.ndarray:
    """Per-sample frequency glide from f_start to f_end."""
    x = np.linspace(0.0, 1.0, n)
    if curve == "exp":
        return f_start * (f_end / f_start) ** x
    return f_start + (f_end - f_start) * x


def noise(rng: np.random.Generator, n: int) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n)


def fft_band(x: np.ndarray, low: float | None = None, high: float | None = None, slope: float = 1.5) -> np.ndarray:
    """Zero-phase band filter in the frequency domain with soft (Butterworth-like) edges.

    It is circular, so filtering a loop keeps the loop seamless.
    """
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    gain = np.ones_like(f)
    if low:
        gain *= 1.0 / np.sqrt(1.0 + (low / np.maximum(f, 1e-3)) ** (2 * slope))
    if high:
        gain *= 1.0 / np.sqrt(1.0 + (f / high) ** (2 * slope))
    return np.fft.irfft(spec * gain, n)


def svf_bandpass(x: np.ndarray, centre: np.ndarray, q: float) -> np.ndarray:
    """Time-varying state-variable band-pass, for whooshes and swishes."""
    centre = np.broadcast_to(np.asarray(centre, dtype=float), x.shape)
    g = np.tan(np.pi * np.clip(centre, 20.0, SR * 0.45) / SR)
    k = 1.0 / q
    y = np.empty_like(x)
    ic1 = ic2 = 0.0
    for i in range(len(x)):
        gi = g[i]
        a1 = 1.0 / (1.0 + gi * (gi + k))
        v1 = a1 * ic1 + gi * a1 * (x[i] - ic2)
        v2 = ic2 + gi * v1
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        y[i] = v1
    return y


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    """Soft tanh saturation: raises loudness for the same peak (denser, more 'in your face')."""
    return np.tanh(drive * x / (np.max(np.abs(x)) + 1e-12)) / np.tanh(drive)


def place(dest: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    """Mix `sound` into `dest` starting at `at` seconds (truncates at the end)."""
    start = int(round(at * SR))
    end = min(len(dest), start + len(sound))
    if end > start:
        dest[start:end] += gain * sound[: end - start]


def fade(x: np.ndarray, fade_in: float = 0.003, fade_out: float = 0.02) -> np.ndarray:
    """Short raised-cosine fades so no file starts or ends on a click."""
    x = x.copy()
    n_in = max(1, int(fade_in * SR))
    n_out = max(1, int(fade_out * SR))
    x[:n_in] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n_in))
    x[-n_out:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, n_out))
    return x


def reverb(x: np.ndarray, rng: np.random.Generator, length: float = 0.8,
           time_constant: float = 0.18, wet: float = 0.2, brightness: float = 5000.0) -> np.ndarray:
    """Small room: convolve with a decaying, low-passed noise tail."""
    t = times(length)
    ir = fft_band(noise(rng, len(t)), high=brightness) * decay(t, time_constant)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    n = len(x) + len(ir)
    tail = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]
    return x + wet * tail


def stereo(left: np.ndarray, right: np.ndarray) -> np.ndarray:
    return np.stack([left, right], axis=1)


def pan(x: np.ndarray, position: float) -> np.ndarray:
    """Equal-power pan, position -1 (left) .. 1 (right)."""
    angle = (position + 1) * np.pi / 4
    return stereo(x * np.cos(angle), x * np.sin(angle))


# --- Instruments --------------------------------------------------------------

def wood_tok(freq: float, duration: float = 0.12, tc: float = 0.025) -> np.ndarray:
    """Wood block / golf-ball 'tok': inharmonic bar modes with a fast decay."""
    t = times(duration)
    modes = [(1.0, 1.0, 1.0), (2.76, 0.45, 0.55), (5.40, 0.2, 0.3)]
    out = np.zeros_like(t)
    for ratio, amp, tc_mult in modes:
        out += amp * osc(freq * ratio, len(t)) * decay(t, tc * tc_mult)
    return out


def body_thump(freq_start: float, freq_end: float, duration: float, tc: float) -> np.ndarray:
    """Low sine with a falling pitch: the body of an impact."""
    t = times(duration)
    f = freq_end + (freq_start - freq_end) * np.exp(-t / 0.03)
    return osc(f, len(t)) * attack_decay(t, 0.002, tc)


def click(rng: np.random.Generator, duration: float = 0.006, low: float = 2000.0, high: float = 9000.0) -> np.ndarray:
    """Short band-passed noise transient for the very front of a hit."""
    t = times(duration)
    return fft_band(noise(rng, len(t)), low, high) * decay(t, duration / 4)


def koto(freq: float, duration: float = 1.2, brightness: float = 1.0, tc: float = 0.45) -> np.ndarray:
    """Plucked koto-like string: harmonics that die faster the higher they are,
    a tiny pitch drop on the pluck and a short nail 'chick'."""
    t = times(duration)
    bend = 1.0 + 0.012 * np.exp(-t / 0.03)
    out = np.zeros_like(t)
    for h in range(1, 9):
        amp = brightness ** (h - 1) / h ** 1.1
        if h == 4 or h == 8:
            amp *= 0.3  # pluck point near a quarter of the string
        out += amp * osc(freq * h * bend, len(t)) * decay(t, tc / (1 + 0.6 * (h - 1)))
    chick = osc(freq * 6.3, len(t)) * decay(t, 0.004) * 0.3
    return (out + chick) * np.clip(t / 0.002, 0, 1)


def flute(freq: float, duration: float, rng: np.random.Generator, vibrato: float = 0.006) -> np.ndarray:
    """Bamboo flute: soft attack, delayed vibrato, breath noise."""
    t = times(duration)
    vib = 1.0 + vibrato * np.clip((t - 0.12) / 0.15, 0, 1) * np.sin(2 * np.pi * 5.2 * t)
    f = freq * vib
    tone = osc(f, len(t)) + 0.28 * osc(2 * f, len(t)) + 0.08 * osc(3 * f, len(t))
    breath = fft_band(noise(rng, len(t)), freq * 1.5, freq * 4) * 0.18
    env = np.clip(t / 0.04, 0, 1) * np.clip((duration - t) / 0.06, 0, 1)
    return (tone + breath) * env


def taiko(rng: np.random.Generator, freq: float = 72.0, duration: float = 0.7, tc: float = 0.2,
          slap: float = 0.35) -> np.ndarray:
    """Taiko drum: pitch-dropping membrane, an upper mode and a skin slap."""
    t = times(duration)
    f = freq * (1 + 0.5 * np.exp(-t / 0.025))
    body = osc(f, len(t)) * decay(t, tc) + 0.35 * osc(f * 1.59, len(t)) * decay(t, tc * 0.4)
    skin = fft_band(noise(rng, len(t)), 200, 1800) * decay(t, 0.015) * slap
    return (body + skin) * np.clip(t / 0.002, 0, 1)


def gong(freq: float, duration: float) -> np.ndarray:
    """Small gong: inharmonic partials, the upper ones bloom after the strike."""
    t = times(duration)
    partials = [(1.0, 1.0, 1.6), (1.47, 0.6, 1.2), (2.0, 0.45, 1.0), (2.39, 0.4, 0.8),
                (2.94, 0.3, 0.6), (3.61, 0.22, 0.5), (4.32, 0.15, 0.4)]
    out = np.zeros_like(t)
    for ratio, amp, tc in partials:
        bloom = 1.0 - 0.5 * np.exp(-t / 0.08) if ratio > 2 else 1.0
        wobble = 1.0 + 0.002 * np.sin(2 * np.pi * 3.0 * t + ratio)
        out += amp * bloom * osc(freq * ratio * wobble, len(t)) * decay(t, tc)
    return out * np.clip(t / 0.004, 0, 1)


def pitch(name: str) -> float:
    """Equal-tempered frequency of a note name such as 'D4' or 'C6' (A4 = 440 Hz)."""
    semis = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    midi = 12 * (int(name[1:]) + 1) + semis[name[0]]
    return 440.0 * 2 ** ((midi - 69) / 12)


def body_resonate(x: np.ndarray, modes: list[tuple[float, float]], wet: float) -> np.ndarray:
    """Pass a string through an instrument body: convolve with a short impulse
    response made of damped sine modes (frequency Hz, time constant s) and mix
    it under the dry string."""
    t = times(max(tc for _, tc in modes) * 6)
    ir = np.zeros_like(t)
    for f, tc in modes:
        ir += osc(f, len(t)) * decay(t, tc)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    n = len(x) + len(ir)
    body = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]
    body *= np.max(np.abs(x)) / (np.max(np.abs(body)) + 1e-12)
    return x + wet * body


def string_pluck(freq: float, duration: float, rng: np.random.Generator, *, pluck_pos: float,
                 rolloff: float, inharmonicity: float, tau_fund: float, tau_5k: float,
                 bend: float, bend_tc: float, vibrato_cents: float, vibrato_delay: float,
                 detune_hz: float, pick_noise: float, pick_band: tuple[float, float],
                 body: list[tuple[float, float]], body_wet: float, max_freq: float = 13000.0) -> np.ndarray:
    """Modal model of a plucked string.

    - Partials sit at k*f*sqrt(1 + B*k^2) (stiff-string inharmonicity B).
    - Their amplitudes follow the pluck: sin(k*pi*pluck_pos) / k^rolloff, so a
      pluck near the bridge (small pluck_pos) is bright and nasal.
    - Each decays at 1/tau = b1 + b3*f^2 (losses grow with frequency), fitted so
      the fundamental lasts `tau_fund` and 5 kHz lasts `tau_5k`.
    - Two polarisations a fraction of a hertz apart give slow beating and a
      two-stage decay.
    - The pitch starts `bend` sharp and settles (tension modulation of a hard
      pluck), then a left-hand vibrato of `vibrato_cents` fades in after
      `vibrato_delay`.
    - A short band-passed noise burst is the nail or plectrum leaving the
      string, and the result is coloured by the instrument body's modes.
    """
    t = times(duration)
    n = len(t)
    contour = 1.0 + bend * np.exp(-t / bend_tc)
    if vibrato_cents:
        depth = vibrato_cents / 1200 * np.clip((t - vibrato_delay) / 0.15, 0, 1)
        contour *= 2 ** (depth * np.sin(2 * np.pi * 5.6 * t))
    phase = 2 * np.pi * np.cumsum(contour) / SR  # radians per Hz of partial frequency
    b3 = (1 / tau_5k - 1 / tau_fund) / (5000.0 ** 2 - freq ** 2)
    b1 = 1 / tau_fund - b3 * freq ** 2
    out = np.zeros(n)
    k = 1
    while True:
        fk = k * freq * np.sqrt(1 + inharmonicity * k * k)
        if fk > max_freq:
            break
        amp = np.sin(k * np.pi * pluck_pos) / k ** rolloff
        rate = b1 + b3 * fk ** 2
        ph = rng.uniform(-0.3, 0.3)
        out += amp * (0.62 * np.sin(fk * phase + ph) * np.exp(-rate * t)
                      + 0.38 * np.sin((fk + detune_hz) * phase + ph) * np.exp(-rate * 0.55 * t))
        k += 1
    out /= np.max(np.abs(out)) + 1e-12
    burst = fft_band(noise(rng, n), *pick_band) * decay(t, 0.0025)
    out += pick_noise * burst / (np.max(np.abs(burst)) + 1e-12)
    out *= np.clip(t / 0.0008, 0, 1)  # the pick lets go of the string over ~1 ms
    return body_resonate(out, body, body_wet)


GUZHENG_BODY = [(98.0, 0.08), (196.0, 0.06), (330.0, 0.05), (520.0, 0.035), (880.0, 0.02),
                (1450.0, 0.012), (2600.0, 0.006)]  # long box zither: low, warm modes
PIPA_BODY = [(185.0, 0.03), (420.0, 0.025), (760.0, 0.018), (1250.0, 0.012), (2100.0, 0.008),
             (3300.0, 0.005)]  # small pear-shaped lute: higher, tighter modes


def guzheng(freq: float, duration: float, rng: np.random.Generator, tau: float = 0.55,
            vibrato_cents: float = 12.0) -> np.ndarray:
    """Guzheng: steel string plucked near the bridge with a fingerpick (a bright
    'ting'), a long shimmering ring with the left hand's vibrato, warm long box."""
    return string_pluck(freq, duration, rng, pluck_pos=0.13, rolloff=1.15, inharmonicity=4e-5,
                        tau_fund=tau, tau_5k=0.05, bend=0.008, bend_tc=0.04,
                        vibrato_cents=vibrato_cents, vibrato_delay=0.12, detune_hz=0.6,
                        pick_noise=0.35, pick_band=(2500.0, 10000.0), body=GUZHENG_BODY, body_wet=0.45)


def pipa(freq: float, duration: float, rng: np.random.Generator, tau: float = 0.28) -> np.ndarray:
    """Pipa: plucked very near the bridge with a hard plectrum, so it is nasal
    and twangy with a woody 'tak'; shorter ring, a quicker pitch settle."""
    return string_pluck(freq, duration, rng, pluck_pos=0.09, rolloff=0.95, inharmonicity=1.5e-4,
                        tau_fund=tau, tau_5k=0.03, bend=0.012, bend_tc=0.02,
                        vibrato_cents=0.0, vibrato_delay=0.0, detune_hz=0.3,
                        pick_noise=0.6, pick_band=(1200.0, 7000.0), body=PIPA_BODY, body_wet=0.6)


def dizi(freq: np.ndarray | float, duration: float, rng: np.random.Generator, buzz: float = 0.5) -> np.ndarray:
    """Dizi (bamboo flute with a buzzing membrane): a breathy tone whose dimo
    membrane adds a reedy, bright edge (odd-heavy upper harmonics)."""
    t = times(duration)
    n = len(t)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
    membrane = np.tanh(3.0 * np.sin(ph)) - np.sin(ph) * 0.9  # bright odd harmonics
    breath = fft_band(noise(rng, n), 1500, 7000) * 0.12
    return tone + buzz * membrane + breath


def opera_gong(freq: float, duration: float, glide_from: float, glide_tc: float, tc: float = 0.5) -> np.ndarray:
    """Peking-opera gong: the small gong (xiaoluo) slides UP into its pitch after
    the strike (glide_from < 1), the big gong (daluo) sags DOWN (glide_from > 1)."""
    t = times(duration)
    contour = 1.0 + (glide_from - 1.0) * np.exp(-t / glide_tc)
    partials = [(1.0, 1.0, 1.0), (1.52, 0.35, 0.5), (2.03, 0.3, 0.45), (2.68, 0.18, 0.3), (3.4, 0.12, 0.2)]
    out = np.zeros_like(t)
    for ratio, amp, tc_mult in partials:
        out += amp * osc(freq * ratio * contour, len(t)) * decay(t, tc * tc_mult)
    return out * np.clip(t / 0.002, 0, 1)


def cymbal(rng: np.random.Generator, duration: float, tc: float, low: float = 3000.0) -> np.ndarray:
    """Small Chinese cymbals (bo / nao): a dense cloud of inharmonic metal
    partials over high noise."""
    t = times(duration)
    out = fft_band(noise(rng, len(t)), low, 14000) * 0.6
    for f in rng.uniform(low, low * 3.2, 40):
        out += 0.08 * osc(f, len(t), rng.uniform(0, 2 * np.pi))
    return out * decay(t, tc) * np.clip(t / 0.001, 0, 1)


def bangu(rng: np.random.Generator) -> np.ndarray:
    """Bangu, the opera's small clapper drum: a dry, high, tight crack."""
    t = times(0.08)
    skin = osc(640.0 * (1 + 0.3 * np.exp(-t / 0.004)), len(t)) * decay(t, 0.014)
    crack = fft_band(noise(rng, len(t)), 1200, 7000) * decay(t, 0.004)
    return (skin + crack * 0.8) * np.clip(t / 0.0005, 0, 1)


def play_phrase(notes: list[tuple[str, float]], beat: float, voice: Callable[[float, float], np.ndarray],
                total: float, start: float = 0.0, gain: float = 1.0) -> np.ndarray:
    """Render a list of (note, beats) with `voice(freq, length_seconds)`."""
    out = silence(total)
    at = start
    for name, beats in notes:
        length = beats * beat
        place(out, voice(NOTE[name], length), at, gain)
        at += length
    return out


# --- Gameplay effects (mono) ---------------------------------------------------

LOOP_SECONDS = 1.0


def swing_charge(rng: np.random.Generator) -> np.ndarray:
    """Neutral 1 s loop: a breathy wind-up hum on D with a pulsing shimmer.
    Every frequency is a whole number of cycles per loop and the noise is
    filtered circularly, so it loops without a seam."""
    t = times(LOOP_SECONDS)
    n = len(t)
    hum = 0.5 * osc(294.0, n) + 0.25 * osc(441.0, n) + 0.12 * osc(588.0, n)  # D4, A4, D5
    pulse = 0.65 + 0.35 * np.sin(2 * np.pi * 6.0 * t) ** 2  # 6 throbs per loop
    air = fft_band(noise(rng, n), 1200, 3500, slope=4.0) * 1.4
    shimmer = (osc(1764.0, n) + 0.5 * osc(2352.0, n)) * 0.08 * (0.5 + 0.5 * np.sin(2 * np.pi * 12.0 * t))
    return (hum * 0.6 + air * 0.5 + shimmer) * pulse


def swing_release(rng: np.random.Generator) -> np.ndarray:
    """Club whoosh like a wushu staff: noise through a band-pass sweeping up then
    down, in about the Swing recovery time (0.3 s), plus a narrow hollow
    'whoo' riding an octave under the sweep, the air whistling past bamboo."""
    t = times(0.32)
    centre = 700 + 2600 * np.sin(np.pi * np.clip(t / 0.26, 0, 1)) ** 1.5
    body = fft_band(svf_bandpass(noise(rng, len(t)), centre, q=2.2), 300, 5500)
    hollow = svf_bandpass(noise(rng, len(t)), centre * 0.5, q=14.0)
    hollow *= np.max(np.abs(body)) / (np.max(np.abs(hollow)) + 1e-12)
    env = swell(t, 0.11, rise_power=2.0, fall_tc=0.05)
    return (body + 0.4 * hollow) * env


def _hit(rng: np.random.Generator, tok_note: str, thump_hz: float, tok_tc: float) -> np.ndarray:
    t = times(0.32)
    out = np.zeros_like(t)
    place(out, click(rng), 0.0, 0.7)
    place(out, wood_tok(NOTE[tok_note], 0.15, tok_tc), 0.0, 1.2)
    place(out, body_thump(thump_hz * 2.2, thump_hz, 0.3, 0.06), 0.002, 0.7)
    place(out, fft_band(noise(rng, len(t)), 100, 900) * decay(t, 0.03), 0.0, 0.35)
    return out


def hit_1(rng: np.random.Generator) -> np.ndarray:
    """Club connects: tok on D6 + body thump."""
    return _hit(rng, "D6", 110.0, 0.028)


def hit_2(rng: np.random.Generator) -> np.ndarray:
    """Club connects: tok on F6 + slightly lower thump."""
    return _hit(rng, "F6", 98.0, 0.024)


def hit_3(rng: np.random.Generator) -> np.ndarray:
    """Club connects: tok on C6 (woodier, longer) + higher thump."""
    return _hit(rng, "C6", 124.0, 0.034)


def hit_full(rng: np.random.Generator) -> np.ndarray:
    """Fully charged Swing (charge >= Rules.FULL_CHARGE) connects: bigger crack, double tok, heavy thump
    and a little splinter rattle."""
    t = times(0.55)
    out = np.zeros_like(t)
    place(out, click(rng, 0.012, 1500, 10000), 0.0, 1.2)
    crack = fft_band(noise(rng, len(t)), 1800, 6000) * decay(t, 0.018)
    place(out, crack, 0.0, 1.6)
    place(out, wood_tok(NOTE["A5"], 0.25, 0.045), 0.0, 1.0)
    place(out, wood_tok(NOTE["D6"], 0.2, 0.03), 0.0, 0.6)
    place(out, body_thump(180.0, 62.0, 0.5, 0.11), 0.003, 1.1)
    for i in range(5):  # splinters
        at = 0.03 + 0.025 * i + rng.uniform(0, 0.01)
        place(out, click(rng, 0.008, 2500, 7000), at, 0.35 * 0.75 ** i)
    return out


# Hit notes: the tonal layer over hit_N. The key's pentatonic (D minor
# pentatonic = the F-gong scale gong-shang-jiao-zhi-yu, F G A C D, starting on
# yu) from D3; the hit notes climb D4 .. D6, two octaves. The lower octave is
# only used under the glissandos.
PENTATONIC = ["D3", "F3", "G3", "A3", "C4",
              "D4", "F4", "G4", "A4", "C5",
              "D5", "F5", "G5", "A5", "C6", "D6"]
HIT_NOTE_FIRST = PENTATONIC.index("D4")
HIT_NOTE_COUNT = len(PENTATONIC) - HIT_NOTE_FIRST  # 11: hit_note_0 (D4) .. hit_note_10 (D6)
HIT_NOTE_SECONDS = 0.8
HIT_GLISS_SECONDS = 1.05
GLISS_STRINGS = 7        # open strings swept on the way up to the note
GLISS_STEP = 0.022       # seconds between strings
STRUM_STEP = 0.012       # seconds between the pipa's strings in a strum


def hit_note_name(index: int) -> str:
    return PENTATONIC[HIT_NOTE_FIRST + index]


def hit_note(index: int, rng: np.random.Generator) -> np.ndarray:
    """One guzheng pluck on step `index` of the climbing scale: bright fingerpick
    attack, ringing steel string with a little vibrato, warm box."""
    return guzheng(pitch(hit_note_name(index)), HIT_NOTE_SECONDS, rng)


def hit_gliss(index: int, rng: np.random.Generator) -> np.ndarray:
    """Fully charged Swing (spin) or Signature hit on step `index`: a pipa strum
    of open fourths on the impact, then a guzheng glissando sweeping the open
    pentatonic strings up to the note, which rings with an octave under it."""
    out = silence(HIT_GLISS_SECONDS)
    top = HIT_NOTE_FIRST + index
    # pipa 'sao' strum, low to high, on the impact: notes 5, 3 and 2 steps under
    # the target (an octave, a fifth-ish and a fourth-ish below: open, quartal)
    for i, step in enumerate((5, 3, 2)):
        place(out, pipa(pitch(PENTATONIC[top - step]), 0.6, rng), i * STRUM_STEP, 0.55 - 0.08 * i)
    # guzheng gliss: the strings under the target, softer and shorter, growing
    lowest = max(0, top - GLISS_STRINGS)
    start = 0.03
    for i, s in enumerate(range(lowest, top)):
        gain = 0.18 + 0.32 * i / max(1, top - lowest - 1)
        place(out, guzheng(pitch(PENTATONIC[s]), 0.45, rng, tau=0.2, vibrato_cents=0.0), start + i * GLISS_STEP, gain)
    land = start + (top - lowest) * GLISS_STEP
    place(out, guzheng(pitch(PENTATONIC[top]), HIT_GLISS_SECONDS - land, rng, tau=0.6, vibrato_cents=16.0), land, 1.0)
    place(out, guzheng(pitch(PENTATONIC[top - 5]), HIT_GLISS_SECONDS - land, rng, tau=0.6), land, 0.4)
    return out


def brace(rng: np.random.Generator) -> np.ndarray:
    """Legacy, unused in game (Brace was replaced by Parry). Sumo stomp:
    foot slap, deep floor thud and a puff of dust."""
    t = times(0.45)
    out = np.zeros_like(t)
    slap = fft_band(noise(rng, len(t)), 900, 4500) * decay(t, 0.008)
    place(out, slap, 0.0, 1.8)
    place(out, body_thump(140.0, 52.0, 0.45, 0.09), 0.001, 1.4)
    place(out, wood_tok(NOTE["D4"], 0.1, 0.02), 0.0, 0.25)  # wooden dohyo floor
    dust = fft_band(noise(rng, len(t)), 300, 2500) * attack_decay(t, 0.02, 0.07)
    place(out, dust, 0.01, 0.35)
    return out


def dodge(rng: np.random.Generator) -> np.ndarray:
    """Silk robe swish over the Dodge time (0.25 s): a band-passed noise
    flutter rising then settling, and the sleeve snapping taut at the end."""
    t = times(0.28)
    centre = 1800 + 2200 * np.sin(np.pi * np.clip(t / 0.24, 0, 1))
    flutter = 0.75 + 0.25 * np.sin(2 * np.pi * 38 * t)  # fabric flap
    swish = fft_band(svf_bandpass(noise(rng, len(t)), centre, q=1.4), 500, 6000) * flutter
    env = swell(t, 0.07, rise_power=1.5, fall_tc=0.06)
    out = swish * env
    snap = fft_band(noise(rng, len(t)), 1500, 6000) * attack_decay(t, 0.001, 0.008)
    place(out, snap, 0.15, 0.35 * np.max(np.abs(out)) / (np.max(np.abs(snap)) + 1e-12))
    return out


def flash_cut(rng: np.random.Generator) -> np.ndarray:
    """Flash Cut starts: the iai draw. A short steel 'shhk' of the club leaving
    its grip (a bright noise sheen sliding up), then a tight, fast tearing
    whoosh over the dash time (0.2 s) with a thin whistle riding it, and a
    sharp blade ring on A6 / D7 tailing away under it."""
    total = 0.5
    t = times(total)
    out = np.zeros_like(t)
    tw = times(0.07)
    draw_centre = sweep(3500.0, 9000.0, len(tw))
    draw = fft_band(svf_bandpass(noise(rng, len(tw)), draw_centre, q=4.0), 2500, 14000) * attack_decay(tw, 0.004, 0.02)
    place(out, draw, 0.0, 0.9)
    td = times(0.26)
    centre = 1200 + 5200 * np.sin(np.pi * np.clip(td / 0.22, 0, 1)) ** 0.8
    tear = fft_band(svf_bandpass(noise(rng, len(td)), centre, q=3.2), 600, 11000) * swell(td, 0.06, 1.2, 0.05)
    place(out, tear, 0.03, 1.2)
    whistle = osc(centre * 0.5, len(td)) * swell(td, 0.08, 1.5, 0.04)
    place(out, whistle, 0.03, 0.12)
    ring = osc(NOTE["A6"] * (1 + 0.003 * np.exp(-t / 0.02)), len(t)) * decay(t, 0.12)
    ring += 0.5 * osc(NOTE["A6"] * 2.0 * 1.0008, len(t)) * decay(t, 0.08)  # D7-ish shimmer an octave up
    ring += 0.35 * osc(NOTE["D6"], len(t)) * decay(t, 0.16)
    place(out, ring, 0.012, 0.32)
    return out


def recovery(rng: np.random.Generator) -> np.ndarray:
    """Recovery (an air dash mid-Knockback): a sharp puff of air as the fighter
    pushes off nothing (a soft low 'fff' burst), then a quick rising whoosh
    that sweeps up as it flies back, with a hollow 'whoo' an octave under it
    and a flick of the sleeves at the end. Lighter and airier than the Dodge's
    robe swish."""
    t = times(0.34)
    out = np.zeros_like(t)
    tp = times(0.08)
    puff = fft_band(noise(rng, len(tp)), 180, 1600) * attack_decay(tp, 0.002, 0.018)
    place(out, puff, 0.0, 1.6)
    tw = times(0.3)
    centre = sweep(700.0, 4200.0, len(tw)) * (1.0 + 0.15 * np.sin(np.pi * np.clip(tw / 0.3, 0, 1)))
    rush = fft_band(svf_bandpass(noise(rng, len(tw)), centre, q=2.2), 300, 9000) * swell(tw, 0.09, 1.4, 0.06)
    place(out, rush, 0.012, 1.0)
    whoo = osc(centre * 0.25, len(tw)) * swell(tw, 0.1, 1.6, 0.05)
    place(out, whoo, 0.012, 0.1)
    flick = fft_band(noise(rng, len(t)), 2000, 7000) * attack_decay(t, 0.001, 0.007)
    place(out, flick, 0.2, 0.25 * np.max(np.abs(out)) / (np.max(np.abs(flick)) + 1e-12))
    return out


def slice_hit(rng: np.random.Generator) -> np.ndarray:
    """A Flash Cut slices a Fighter: a dry, crisp cut ('tsk!') with a bright
    falling blade sheen, a soft cloth-and-fur rip and a small hollow body thock
    on D4, then a high ring (D6 over A6) that cuts off quickly."""
    total = 0.42
    t = times(total)
    out = np.zeros_like(t)
    place(out, click(rng, 0.003, 3000, 15000), 0.0, 1.2)
    sheen_centre = sweep(11000.0, 3800.0, len(t))
    sheen = fft_band(svf_bandpass(noise(rng, len(t)), sheen_centre, q=3.5), 2500, 15000) * attack_decay(t, 0.0008, 0.035)
    place(out, sheen, 0.0, 0.9)
    rip = fft_band(noise(rng, len(t)), 900, 5000) * (0.6 + 0.4 * np.sin(2 * np.pi * 90 * t)) * attack_decay(t, 0.002, 0.03)
    place(out, rip, 0.004, 0.5)
    place(out, wood_tok(NOTE["D4"], 0.1, 0.018), 0.002, 0.9)
    place(out, body_thump(220.0, 110.0, 0.15, 0.03), 0.002, 0.7)
    ring = osc(NOTE["D6"], len(t)) * decay(t, 0.07) + 0.6 * osc(NOTE["A6"], len(t)) * decay(t, 0.05)
    place(out, ring, 0.006, 0.3)
    return out


def knockback(rng: np.random.Generator) -> np.ndarray:
    """Cartoon launch: a slide-whistle zip up from D6 to just past D7 with a wobble,
    over a short air whoosh."""
    t = times(0.38)
    f = sweep(NOTE["D6"], NOTE["D6"] * 2.08, len(t)) * (1 + 0.025 * np.sin(2 * np.pi * 14 * t))
    whistle = (osc(f, len(t)) + 0.15 * osc(2 * f, len(t))) * attack_decay(t, 0.02, 0.18)
    air = fft_band(noise(rng, len(t)), 1500, 5000) * swell(t, 0.05, 1.0, 0.08)
    return whistle * 0.8 + air * 0.4


def ring_out(rng: np.random.Generator) -> np.ndarray:
    """Falling dizi: a quick grace flick up to A6, then the buzzing bamboo flute
    slides down from A6 past D4 (about the 0.9 s fall), darkening as it goes;
    then a distant plop and splash in the lake under the Arena."""
    t = times(1.5)
    out = np.zeros_like(t)
    fall_len = 0.9
    tf = times(fall_len)
    grace = 1 + 0.12 * np.exp(-tf / 0.025)  # a flicked upper grace note into the fall
    f = sweep(NOTE["D6"] * 1.5, NOTE["D4"] * 0.9, len(tf)) * grace * (1 + 0.012 * np.sin(2 * np.pi * 7 * tf))
    env = np.clip(tf / 0.03, 0, 1) * (1 - 0.6 * tf / fall_len)
    whistle = dizi(f, fall_len, rng, buzz=0.35) * env
    whistle = fft_band(whistle, 200, 7000)
    whistle[-int(0.04 * SR):] *= np.linspace(1, 0, int(0.04 * SR))
    place(out, whistle / np.max(np.abs(whistle)), 0.0, 0.8)
    # the plop: a bubble's pitch rising as it closes, a low gulp and a splash
    tp = times(0.6)
    bubble = osc(sweep(420.0, 1150.0, len(tp)), len(tp)) * attack_decay(tp, 0.003, 0.035)
    gulp = body_thump(140.0, 70.0, 0.6, 0.06)
    splash = fft_band(noise(rng, len(tp)), 1200, 6000) * attack_decay(tp, 0.012, 0.09)
    drops = silence(0.6)
    for i in range(6):  # droplets falling back
        at = 0.08 + 0.05 * i + rng.uniform(0, 0.03)
        f0 = rng.uniform(1400, 2600)
        td = times(0.04)
        place(drops, osc(sweep(f0, f0 * 1.6, len(td)), len(td)) * decay(td, 0.008), at, 0.25 * 0.8 ** i)
    plop = 0.7 * bubble + 0.6 * gulp + 0.45 * splash + drops
    place(out, reverb(plop, rng, 0.6, 0.15, wet=0.5, brightness=3000), 0.9, 0.5)
    return out


def edge_crumble(rng: np.random.Generator) -> np.ndarray:
    """Stone crumble for Sudden death edges: a low rumble under a shower of
    small pitched stone knocks that thins out."""
    t = times(1.1)
    out = fft_band(noise(rng, len(t)), 40, 300) * attack_decay(t, 0.03, 0.3) * 0.9
    out += body_thump(120.0, 55.0, 1.1, 0.12) * 0.7
    at = 0.0
    while at < 0.85:
        size = rng.uniform(0.3, 1.0)
        stone = wood_tok(rng.uniform(900, 3200), 0.05, 0.006) * 0.6
        place(stone, click(rng, 0.01, 1200, 6000), 0.0, 0.8)
        place(out, stone, at, size * (1 - at / 1.0))
        at += rng.exponential(0.035) + 0.008
    return out


PARRY_DRIVE = 2.2  # how hard the parry is pushed into saturation


def parry(rng: np.random.Generator) -> np.ndarray:
    """Successful Parry: the reward sound, crisp and bright. A short dry snap
    (two stacked clicks and a tight wood crack), then a clean metallic 'ting':
    a struck-bar tone on A6 with its bell partials (an octave-and-a-fifth D
    over it), ringing about a third of a second, over a thin blade 'shing'
    sheen; under it only a small body tick and a quick throw-back flick. No
    gong wash or cymbal splash, so it reads instantly over the fight."""
    total = 0.55
    t = times(total)
    out = np.zeros_like(t)
    # the snap: a hard broadband click, a brighter one, and a tight wood crack
    place(out, click(rng, 0.003, 2000, 14000), 0.0, 1.2)
    place(out, click(rng, 0.006, 5000, 15000), 0.002, 0.8)
    place(out, wood_tok(2600.0, 0.03, 0.004), 0.0, 0.5)
    # the 'ting': a clean bar tone on A6 with sparse bell partials (fast-dying
    # upper ones, so the attack sparkles and the tail is a pure A6/D7)
    root = NOTE["A6"]
    partials = [(1.0, 1.0, 0.16), (2.0, 0.28, 0.07), (2.0 * 1.3348, 0.32, 0.11),
                (4.07, 0.18, 0.025), (5.4, 0.12, 0.014)]
    ting = np.zeros_like(t)
    for ratio, amp, tc in partials:
        ting += amp * osc(root * ratio * (1 + 0.003 * np.exp(-t / 0.006)), len(t)) * decay(t, tc)
    ting *= np.clip(t / 0.0015, 0, 1)
    place(out, ting, 0.0, 0.95)
    # a thin, short blade sheen, sliding down
    sheen_centre = sweep(11000.0, 6500.0, len(t))
    sheen = fft_band(svf_bandpass(noise(rng, len(t)), sheen_centre, q=4.0), 5000, 15000) * attack_decay(t, 0.001, 0.025)
    place(out, sheen, 0.0, 0.7)
    # a small body tick so it is not all treble
    place(out, body_thump(260.0, 120.0, 0.12, 0.025), 0.001, 0.45)
    # a quick flick of the Swing thrown back
    tw = times(0.14)
    centre = 1500 + 4000 * np.sin(np.pi * np.clip(tw / 0.13, 0, 1))
    flick = fft_band(svf_bandpass(noise(rng, len(tw)), centre, q=3.0), 900, 9000) * swell(tw, 0.04, 1.5, 0.03)
    place(out, flick, 0.03, 0.3)
    return saturate(out, PARRY_DRIVE * 0.6)


def parry_miss(rng: np.random.Generator) -> np.ndarray:
    """Parry whose window closed on nothing: a dull, low wood clack (D4, muffled)
    and a soft deflated puff of air that sags downward."""
    t = times(0.25)
    out = np.zeros_like(t)
    clack = fft_band(wood_tok(NOTE["D4"], 0.08, 0.012), high=1800)
    # start after the 3 ms file fade-in: chopping the first half-cycle of a
    # low tok would leave a DC step
    place(out, clack, 0.003, 1.0)
    place(out, fft_band(click(rng, 0.006, 300, 2500), high=2500), 0.003, 0.4)
    centre = sweep(1400.0, 450.0, len(t))
    air = fft_band(svf_bandpass(noise(rng, len(t)), centre, q=1.2), 200, 2500) * swell(t, 0.05, 1.0, 0.06)
    place(out, air, 0.0, 0.7)
    return out


def signature(rng: np.random.Generator) -> np.ndarray:
    """Signature move: a quick rising whoosh that lands on a small taiko accent
    and a bright koto pluck on D5 (with a D6 octave)."""
    t = times(0.42)
    out = np.zeros_like(t)
    rise = 0.07  # whoosh lands on the accent here
    tw = times(0.16)
    centre = sweep(700.0, 4200.0, len(tw))
    whoosh = fft_band(svf_bandpass(noise(rng, len(tw)), centre, q=2.0), 400, 7000)
    whoosh *= swell(tw, rise, 1.0, 0.03)
    place(out, whoosh, 0.0, 1.5)
    place(out, taiko(rng, 95.0, 0.32, 0.07, slap=0.6), rise, 0.8)
    place(out, koto(NOTE["D5"], 0.32, 0.9, 0.12), rise, 0.55)
    place(out, koto(NOTE["D6"], 0.3, 0.8, 0.1), rise, 0.3)
    place(out, click(rng, 0.004, 2000, 8000), rise, 0.4)
    return out


def _chime(freq: float, duration: float, tc: float) -> np.ndarray:
    """Soft small bell: a sine with a faint inharmonic overtone and a gentle attack."""
    t = times(duration)
    tone = osc(freq, len(t)) + 0.12 * osc(freq * 2.76, len(t)) * decay(t, tc * 0.3)
    return tone * attack_decay(t, 0.006, tc)


def signature_ready(rng: np.random.Generator) -> np.ndarray:
    """Signature cooldown finished: a tiny soft two-note chime, D6 then A6."""
    out = silence(0.3)
    place(out, _chime(NOTE["D6"], 0.3, 0.07), 0.0, 0.8)
    place(out, _chime(NOTE["A6"], 0.24, 0.07), 0.07, 0.75)
    return out


IMPACT_DRIVE = 1.8  # thickens the boom so the debris rattle sits higher


def impact_thud(rng: np.random.Generator) -> np.ndarray:
    """Heavy ground slam (dropped objects, ground-pound shockwaves): a deep
    pitch-dropping boom, a dirt-heavy crunch and a rattle of debris settling."""
    t = times(0.6)
    out = np.zeros_like(t)
    place(out, click(rng, 0.008, 600, 5000), 0.0, 1.2)
    crunch = fft_band(noise(rng, len(t)), 400, 4000) * decay(t, 0.03)
    place(out, crunch, 0.0, 2.2)
    place(out, body_thump(150.0, 42.0, 0.6, 0.15), 0.001, 1.6)
    rumble = fft_band(noise(rng, len(t)), 30, 220) * attack_decay(t, 0.005, 0.12)
    place(out, rumble, 0.0, 1.4)
    at = 0.025
    while at < 0.42:  # debris rattle that thins out
        size = rng.uniform(0.3, 1.0) * (1 - at / 0.5)
        pebble = wood_tok(rng.uniform(1200, 3800), 0.04, 0.005) * 0.6
        place(pebble, click(rng, 0.006, 1500, 7000), 0.0, 0.7)
        place(out, pebble, at, 1.1 * size)
        at += rng.exponential(0.03) + 0.01
    return saturate(out, IMPACT_DRIVE)


# --- Stingers (stereo) -------------------------------------------------------

def round_start(rng: np.random.Generator) -> np.ndarray:
    """Round start ('fight!'): gong and taiko hit, then the rising call
    D5 F5 G5 on koto, answered by an A5 accent."""
    total = 1.9
    beat = 60 / 132
    left = silence(total)
    right = silence(total)
    hit = gong(NOTE["D3"], total) * 0.4
    place(hit, taiko(rng, 70.0, 0.9, 0.25), 0.0, 1.3)
    place(left, hit, 0.0)
    place(right, hit, 0.0)
    phrase = play_phrase([("D5", 0.5), ("F5", 0.5), ("G5", 0.5), ("A5", 1.5)], beat,
                         lambda f, d: koto(f, 1.0, 0.75, 0.35), total, start=0.12)
    flute_line = play_phrase([("A5", 1.5)], beat, lambda f, d: flute(f, d, rng), total, start=0.12 + 1.5 * beat)
    block = wood_tok(NOTE["D6"] * 2, 0.08, 0.015)
    for i in range(3):
        place(left, block, 0.12 + i * beat / 2, 0.15)
    mix = stereo(left, right) + pan(phrase, -0.25) * 0.55 + pan(flute_line, 0.3) * 0.3
    return np.stack([reverb(mix[:, c], rng, 1.0, 0.25, 0.25) for c in range(2)], axis=1)


def sudden_death(rng: np.random.Generator) -> np.ndarray:
    """Sudden death, Peking-opera style: the bangu clapper drum rolls and
    accelerates like an alarm, small cymbals (bo) build under it with taiko
    pushing the downbeats, while dizi and guzheng climb the whole rising call to
    a held D6; it lands on a big opera gong (daluo) sagging down, with a taiko."""
    total = 2.9
    left = silence(total)
    right = silence(total)
    at, gap, i = 0.0, 0.2, 0
    while at < 1.9:
        gain = 0.3 + 0.55 * at / 1.9
        place(left if i % 2 == 0 else right, bangu(rng), at, gain)
        place(right if i % 2 == 0 else left, bangu(rng), at, gain * 0.45)
        if i % 4 == 0:
            drum = taiko(rng, 80.0, 0.4, 0.12)
            place(left, drum, at, gain * 0.8)
            place(right, drum, at, gain * 0.8)
        at += gap
        gap = max(0.06, gap * 0.9)
        i += 1
    swell_len = 1.9
    ts = times(swell_len)
    rise = (ts / swell_len) ** 2.5 * 0.35
    place(left, cymbal(rng, swell_len, 10.0, low=3000.0) * rise, 0.05)
    place(right, cymbal(rng, swell_len, 10.0, low=3200.0) * rise, 0.05)  # its own cloud, for width
    big = taiko(rng, 62.0, 1.0, 0.3) * 1.2
    big += opera_gong(NOTE["D3"] * 2, 1.0, glide_from=1.06, glide_tc=0.25, tc=0.45) * 0.55
    big += cymbal(rng, 1.0, 0.25, low=2500.0) * 0.35
    place(left, big, 1.95)
    place(right, big, 1.95, 0.95)
    beat = 0.24
    call = [("D5", 1), ("F5", 1), ("G5", 1), ("A5", 1), ("C6", 1), ("D6", 3)]

    def dizi_note(f: float, d: float) -> np.ndarray:
        tn = times(d)
        vib = 1 + 0.012 * np.clip((tn - 0.15) / 0.15, 0, 1) * np.sin(2 * np.pi * 5.5 * tn)
        env = np.clip(tn / 0.03, 0, 1) * np.clip((d - tn) / 0.06, 0, 1)
        return dizi(f * vib, d, rng, buzz=0.3) * env

    flute_line = play_phrase(call, beat, dizi_note, total, start=0.5)
    zheng_line = play_phrase(call, beat, lambda f, d: guzheng(f, 0.8, rng, tau=0.4), total, start=0.5)
    mix = stereo(left, right) + pan(flute_line, 0.25) * 0.22 + pan(zheng_line, -0.3) * 0.45
    return np.stack([reverb(mix[:, c], rng, 1.0, 0.25, 0.22) for c in range(2)], axis=1)


def round_win(rng: np.random.Generator) -> np.ndarray:
    """Round win: quick rising call D5 F5 G5 A5 C6 landing on D6 with a taiko
    hit, wood blocks marking the run."""
    total = 1.9
    beat = 0.11
    phrase = [("D5", 1), ("F5", 1), ("G5", 1), ("A5", 1), ("C6", 1), ("D6", 8)]
    koto_line = play_phrase(phrase, beat, lambda f, d: koto(f, 1.3, 0.8, 0.4), total)
    flute_line = play_phrase([("D6", 8)], beat, lambda f, d: flute(f, d, rng), total, start=5 * beat)
    low = koto(NOTE["D4"], 1.3, 0.6, 0.5) + koto(NOTE["A4"], 1.3, 0.6, 0.5) * 0.7
    drums = silence(total)
    place(drums, taiko(rng, 75.0, 0.9, 0.22), 5 * beat, 1.1)
    for i in range(5):
        place(drums, wood_tok(NOTE["A6"], 0.06, 0.012), i * beat, 0.12)
    chord = silence(total)
    place(chord, low, 5 * beat)
    mix = pan(koto_line, -0.2) * 0.55 + pan(flute_line, 0.3) * 0.3 + pan(drums, 0.0) + pan(chord, 0.1) * 0.3
    return np.stack([reverb(mix[:, c], rng, 1.0, 0.25, 0.25) for c in range(2)], axis=1)


def match_win(rng: np.random.Generator) -> np.ndarray:
    """Match win fanfare: the full Leaping Tiger call (call + answer) on koto doubled by
    flute, taiko on the strong beats, ending on a D chord with a gong."""
    total = 3.0
    beat = 0.27
    motif = MOTIF_CALL + MOTIF_ANSWER
    koto_line = play_phrase(motif, beat, lambda f, d: koto(f, max(d, 0.6) + 0.4, 0.8, 0.4), total)
    flute_line = play_phrase(motif, beat, lambda f, d: flute(f, d * 0.97, rng), total)
    drums = silence(total)
    for b in [0, 2, 4, 6]:
        place(drums, taiko(rng, 72.0, 0.6, 0.18), b * beat, 0.9 if b % 4 == 0 else 0.6)
    for b in np.arange(0, 7, 0.5):
        place(drums, wood_tok(NOTE["A6"], 0.06, 0.012), b * beat, 0.1)
    final = 6 * beat  # the last D5
    chord = koto(NOTE["D4"], 1.4, 0.6, 0.6) + koto(NOTE["A4"], 1.4, 0.6, 0.6) * 0.7 + koto(NOTE["D3"], 1.4, 0.5, 0.7) * 0.8
    place(drums, taiko(rng, 62.0, 1.2, 0.35), final, 1.2)
    place(drums, gong(NOTE["D3"], 1.2), final, 0.35)
    mix = pan(koto_line, -0.25) * 0.5 + pan(flute_line, 0.3) * 0.35 + pan(drums, 0.0)
    padded = silence(total)
    place(padded, chord, final)
    mix += pan(padded, 0.1) * 0.35
    return np.stack([reverb(mix[:, c], rng, 1.2, 0.3, 0.25) for c in range(2)], axis=1)


def draw(rng: np.random.Generator) -> np.ndarray:
    """Draw: a deflated two-note answer, G5 then D5 on flute, the D sagging
    flat like a sigh, over a dull muted pluck and a soft low taiko."""
    total = 1.4
    t2 = times(0.85)
    note1 = flute(NOTE["G5"] * 0.5, 0.3, rng)
    droop = np.where(t2 < 0.25, 1.0, 1.0 - 0.06 * np.clip((t2 - 0.25) / 0.5, 0, 1))
    f2 = NOTE["D5"] * 0.5 * droop
    note2 = (osc(f2, len(t2)) + 0.28 * osc(2 * f2, len(t2))) * np.clip(t2 / 0.04, 0, 1) * np.clip((0.85 - t2) / 0.25, 0, 1)
    line = silence(total)
    place(line, note1, 0.02)
    place(line, note2, 0.36)
    plucks = silence(total)
    place(plucks, koto(NOTE["G4"], 0.4, 0.35, 0.12), 0.02)
    place(plucks, koto(NOTE["D4"], 0.6, 0.35, 0.15), 0.36)
    place(plucks, taiko(rng, 60.0, 0.6, 0.15, slap=0.1), 0.36, 0.6)
    mix = pan(line, 0.2) * 0.6 + pan(plucks, -0.2) * 0.5
    return np.stack([reverb(mix[:, c], rng, 0.8, 0.2, 0.2) for c in range(2)], axis=1)


def twist(rng: np.random.Generator) -> np.ndarray:
    """Twist announcement: a big low gong (D2 + D3) with a taiko under it, then
    a short rising flute fragment of the Tiger call, D5 F5 G5 A5, left hanging."""
    total = 1.5
    left = silence(total)
    right = silence(total)
    big = gong(NOTE["D2"], total) * 0.7 + gong(NOTE["D3"], total) * 0.4
    place(big, taiko(rng, 60.0, 0.9, 0.25), 0.0, 0.9)
    place(big, click(rng, 0.006, 800, 6000), 0.0, 0.5)  # mallet strike
    place(left, big, 0.0)
    place(right, big, 0.0, 0.92)  # slightly lopsided for width
    beat = 0.1
    fragment = [("D5", 1), ("F5", 1), ("G5", 1), ("A5", 5)]
    flute_line = play_phrase(fragment, beat, lambda f, d: flute(f, d, rng, 0.01), total, start=0.22)
    koto_line = play_phrase(fragment[:3], beat, lambda f, d: koto(f, 0.4, 0.7, 0.18), total, start=0.22)
    mix = stereo(left, right) + pan(flute_line, 0.3) * 0.32 + pan(koto_line, -0.3) * 0.22
    return np.stack([reverb(mix[:, c], rng, 1.1, 0.28, 0.3) for c in range(2)], axis=1)


# --- Twist announcements (stereo) ----------------------------------------------------
# One per Twist id in Rules.TWISTS, played as its title pops up ("twist_" + id).

def pentatonic_run(low: str, high: str) -> list[float]:
    """Every D minor pentatonic note (D F G A C) from `low` up to `high`, in Hz."""
    names = [f"{p}{o}" for o in range(1, 9) for p in "CDFGA"]
    freqs = [pitch(n) for n in names]
    return [f for f in freqs if pitch(low) - 0.1 <= f <= pitch(high) + 0.1]


def stereo_reverb(mix: np.ndarray, rng: np.random.Generator, length: float, tc: float, wet: float,
                  brightness: float = 5000.0) -> np.ndarray:
    """reverb() on each channel with its own tail, for width."""
    return np.stack([reverb(mix[:, c], rng, length, tc, wet, brightness) for c in range(mix.shape[1])], axis=1)


# Golden Peach choir: (note, gain, pan). An F6 / Dm7 sonority, all on the pentatonic.
PEACH_CHOIR = [("D4", 0.55, -0.1), ("A4", 0.75, 0.35), ("C5", 0.55, -0.45),
               ("D5", 0.9, 0.15), ("F5", 0.75, -0.25), ("A5", 0.5, 0.5)]
PEACH_SCOOP_CENTS = -140.0  # each singer slides up into the note: the comic "aaAAAH"
# A soprano-ish "a": (centre Hz, bandwidth Hz, gain); the last is the singer's formant.
CHOIR_A = [(850.0, 130.0, 1.0), (1250.0, 160.0, 0.6), (2800.0, 260.0, 0.32), (3300.0, 500.0, 0.18)]


def choir_voice(freq: float, duration: float, rng: np.random.Generator, detune_cents: float) -> np.ndarray:
    """One choir singer on the vowel "a": a formant-filtered buzz that scoops up
    into the note, then a delayed, slightly irregular vibrato."""
    t = times(duration)
    scoop = 2 ** ((PEACH_SCOOP_CENTS * np.exp(-t / 0.07) + detune_cents) / 1200)
    rate = rng.uniform(5.0, 5.8)
    vib = 2 ** (18.0 / 1200 * np.clip((t - 0.3) / 0.3, 0, 1) * np.sin(2 * np.pi * rate * t + rng.uniform(0, 6.28)))
    return vx.formant_voice(freq * scoop * vib, CHOIR_A, rng, tilt=1.25, jitter=0.004)


def twist_peach(rng: np.random.Generator) -> np.ndarray:
    """Golden Peach: a heavenly choir 'aaaaah' swelling on a D minor pentatonic
    chord (six notes, two singers each), a sparkle glissando of chimes running up
    to A7, a shimmer of high sines and air on top, and chimes twinkling as it rings."""
    total = 1.9
    t = times(total)
    left, right = silence(total), silence(total)
    sing = np.clip(t / 0.5, 0, 1) ** 1.6 * np.clip((1.75 - t) / 0.6, 0, 1)
    for name, gain, position in PEACH_CHOIR:
        for detune in (-7.0, 6.0):
            voice = choir_voice(pitch(name), total, rng, detune) * sing
            voice /= np.max(np.abs(voice)) + 1e-12
            lr = pan(voice, np.clip(position + detune / 40, -1, 1))
            left += gain * lr[:, 0]
            right += gain * lr[:, 1]
    air = fft_band(noise(rng, len(t)), 2500, 9000) * sing * 0.05  # breath of the choir
    left += air
    right += np.roll(air, 300)

    top = silence(total)  # shimmer: high sines with a fast tremolo
    shine = swell(t, 0.7, 1.5, 0.5)
    for i, f in enumerate(pentatonic_run("D6", "D7")[::2]):
        top += osc(f, len(t), i) * (0.7 + 0.3 * np.sin(2 * np.pi * (8.0 + i) * t)) * shine * 0.06
    top += fft_band(noise(rng, len(t)), 7000, 15000) * shine * 0.06  # golden glint
    sparkle = silence(total)
    for note, gain in [("D7", 0.55), ("A6", 0.45), ("D6", 0.35)]:  # the "ting!" as the title pops up
        place(sparkle, vx.chime(pitch(note), 1.2, 0.35), 0.0, gain)
    for i, f in enumerate(pentatonic_run("D6", "A7")):  # the glissando up
        place(sparkle, vx.chime(f, 0.6, 0.18), 0.06 + i * 0.028, 0.22)
    for _ in range(9):  # twinkles while it rings
        f = rng.choice(pentatonic_run("A6", "D8"))
        place(sparkle, vx.chime(f, 0.4, 0.12), rng.uniform(0.55, 1.45), rng.uniform(0.08, 0.16))
    mix = stereo(left, right) * 0.22 + pan(top, 0.0) + pan(sparkle, 0.35) * 0.9
    return stereo_reverb(mix, rng, 1.6, 0.45, 0.35, 7000.0)


def coconut_knock(freq: float, rng: np.random.Generator) -> np.ndarray:
    """A hollow coconut shell knocked: a short, woody shell mode over the air
    cavity ringing an octave down, with a dry knuckle click."""
    t = times(0.12)
    shell = wood_tok(freq, 0.12, 0.014)
    cavity = osc(freq * 0.5 * (1 + 0.04 * np.exp(-t / 0.01)), len(t)) * attack_decay(t, 0.001, 0.03)
    out = shell + 0.8 * cavity
    place(out, click(rng, 0.004, 1500, 7000), 0.0, 0.5)
    return out


COCONUT_DRIVE = 1.5  # rounds off the knocks' peaks so the whistle carries


def twist_coconuts(rng: np.random.Generator) -> np.ndarray:
    """Coconut Storm: a clip-clop of hollow coconut shells (tuned to D5/A4 with a
    G5 pickup), a slide-whistle falling from D7 to D5 as the coconut drops, and a
    cartoon 'bonk' on landing with a small boing."""
    total = 1.25
    t = times(total)
    knocks, whistle, bonk = silence(total), silence(total), silence(total)
    for at, note, gain in [(0.0, "D5", 1.0), (0.1, "A4", 0.8), (0.24, "D5", 0.9), (0.34, "A4", 0.75),
                           (0.42, "G5", 0.6)]:
        place(knocks, coconut_knock(pitch(note), rng), at, gain)
    fall_at, fall_len = 0.42, 0.52
    tf = times(fall_len)
    f = pitch("D7") * (pitch("D5") / pitch("D7")) ** ((tf / fall_len) ** 1.4)  # slow at first, then plunging
    f *= 1 + 0.008 * np.sin(2 * np.pi * 6.5 * tf)
    tone = osc(f, len(tf)) + 0.12 * osc(2 * f, len(tf))
    breath = fft_band(noise(rng, len(tf)), 1500, 6000) * 0.08
    place(whistle, (tone + breath) * np.clip(tf / 0.03, 0, 1) * np.clip((fall_len - tf) / 0.02, 0, 1), fall_at)
    land = fall_at + fall_len
    hit = coconut_knock(pitch("D4") * 0.9, rng) * 1.2
    place(hit, body_thump(260.0, 110.0, 0.3, 0.06), 0.0, 1.0)
    place(hit, click(rng, 0.006, 800, 5000), 0.0, 0.8)
    place(bonk, hit, land)
    tb = times(0.3)
    boing = osc(pitch("A3") * (1 + 0.06 * np.sin(2 * np.pi * 16 * tb) * np.exp(-tb / 0.12)), len(tb))
    place(bonk, boing * attack_decay(tb, 0.01, 0.08), land + 0.02, 0.35)
    mix = pan(knocks, -0.3) * 0.9 + pan(whistle, 0.25) * 0.4 + pan(bonk, 0.0) * 1.1
    mix = np.stack([saturate(mix[:, c], COCONUT_DRIVE) for c in range(2)], axis=1)
    return stereo_reverb(mix, rng, 0.6, 0.15, 0.18)


def stone_crack(rng: np.random.Generator, size: float) -> np.ndarray:
    """A stone cracking: a sharp grainy snap with a woody knock and a bit of grit."""
    t = times(0.08)
    snap = fft_band(noise(rng, len(t)), 900, 7000) * decay(t, 0.006 + 0.01 * size)
    knock = wood_tok(rng.uniform(700, 1800) / (0.6 + size), 0.08, 0.006 + 0.006 * size) * 0.5
    return snap + knock


QUAKE_DRIVE = 3.0  # overtones on the sub rumble, so laptop speakers hear it too


def twist_quake(rng: np.random.Generator) -> np.ndarray:
    """Earthquake: a deep sub rumble swelling and shuddering (D1/D2 under shaken
    low noise), stone cracks thickening as it grows, a big crack and a taiko boom
    at the peak, then it settles. Short and low, so the Round still reads."""
    total = 1.5
    t = times(total)
    peak = 0.9
    grow = swell(t, peak, 1.6, 0.22)
    shake = 1 + 0.45 * np.sin(2 * np.pi * 7.0 * t) * np.clip(t / 0.4, 0, 1)
    sub = (osc(pitch("D1") * (1 + 0.03 * np.sin(2 * np.pi * 3.1 * t)), len(t)) * 0.8
           + osc(pitch("D2"), len(t)) * 0.35)
    chans = []
    for c in range(2):
        rumble = fft_band(noise(rng, len(t)), 28, 120) * 3.0 + fft_band(noise(rng, len(t)), 120, 450) * 1.5
        chans.append(saturate((rumble + sub) * grow * shake, QUAKE_DRIVE))
    left, right = chans
    cracks = [silence(total), silence(total)]
    place(cracks[0], stone_crack(rng, 0.6), 0.0, 0.45)  # a first crack as the title pops up
    place(cracks[1], stone_crack(rng, 0.6), 0.006, 0.3)
    at = 0.25
    while at < 1.05:  # cracks come faster and bigger towards the peak
        size = min(1.0, at / peak)
        side = rng.integers(2)
        place(cracks[side], stone_crack(rng, size), at, 0.2 + 0.5 * size)
        place(cracks[1 - side], stone_crack(rng, size), at + 0.007, 0.1 + 0.2 * size)
        at += rng.uniform(0.04, 0.16) * (1.2 - size)
    boom = taiko(rng, 52.0, 0.6, 0.22, slap=0.25) * 1.1
    place(boom, fft_band(noise(rng, len(times(0.12))), 300, 4000) * decay(times(0.12), 0.03), 0.0, 0.8)
    place(boom, stone_crack(rng, 1.0), 0.0, 0.8)
    for side in cracks:
        place(side, boom, peak - 0.01)
    mix = stereo(left + 0.7 * cracks[0], right + 0.7 * cracks[1])
    return stereo_reverb(mix, rng, 0.7, 0.18, 0.15, 3000.0)


GONG_DRIVE = 1.4


def twist_gong(rng: np.random.Generator) -> np.ndarray:
    """Gong of Fury: a huge angry gong crash (the big temple gong with a
    Peking-opera daluo sagging down from far sharp, driven hard), a taiko and a
    crash of cymbals; under it a growling roar rises 'rrooaaAR' to a second
    cymbal clash at 1.1 s."""
    total = 1.8
    n = len(times(total))
    big = vx.gong(rng)[:n] * 0.9
    daluo = opera_gong(pitch("D3"), total, glide_from=1.12, glide_tc=0.35, tc=0.8)
    daluo += opera_gong(pitch("A3"), total, glide_from=1.1, glide_tc=0.3, tc=0.5) * 0.4
    daluo = saturate(daluo, 2.5) * 0.7
    drum = silence(total)
    place(drum, taiko(rng, 56.0, 1.0, 0.3), 0.0)
    place(drum, click(rng, 0.008, 600, 5000), 0.0, 0.6)
    roar_n = len(times(1.4))
    tr = times(1.4)
    f0 = vx.curve([(0.0, 78.0), (0.9, 150.0), (1.1, 160.0), (1.4, 120.0)], roar_n, log=True)
    roar = vx.formant_voice(f0, vx.vowel_track([(0.0, "o"), (0.7, "a"), (1.4, "a")], roar_n, 0.95),
                            rng, tilt=0.8, jitter=0.03, growl=0.8, growl_rate=40.0)
    roar /= np.max(np.abs(roar)) + 1e-12
    roar += fft_band(noise(rng, roar_n), 300, 2500) * 0.25  # rough breath
    roar *= np.clip(tr / 1.0, 0, 1) ** 1.8 * np.clip((1.4 - tr) / 0.3, 0, 1)
    roar = saturate(roar, 2.0)
    chans = []
    for c in range(2):
        out = big[:, c] + daluo + drum * 0.9
        place(out, cymbal(rng, total, 0.45, low=2500.0 + 300 * c), 0.0, 0.55)
        place(out, cymbal(rng, 0.7, 0.2, low=3000.0 + 300 * c), 1.1, 0.35)
        place(out, roar, 0.15, 0.4)
        chans.append(out)
    peak = max(np.max(np.abs(ch)) for ch in chans)
    chans = [np.tanh(GONG_DRIVE * ch / peak) for ch in chans]  # one drive for both sides keeps the image
    return stereo_reverb(stereo(*chans), rng, 1.3, 0.35, 0.25)


# --- UI (mono)------------------------------------------------------------------

def ui_click(rng: np.random.Generator) -> np.ndarray:
    """Menu click: a soft muyu (temple wooden fish) tap on D6: a hollow
    cavity tone that drops a hair in pitch, a faint upper shell mode and a
    rounded (not crisp) mallet transient."""
    t = times(0.08)
    f = NOTE["D6"] * (1 + 0.03 * np.exp(-t / 0.004))
    hollow = osc(f, len(t)) * attack_decay(t, 0.0015, 0.018)
    shell = 0.22 * osc(f * 2.42, len(t)) * decay(t, 0.006) + 0.1 * osc(f * 3.9, len(t)) * decay(t, 0.003)
    out = hollow + shell
    place(out, fft_band(click(rng, 0.004, 800, 5000), high=5000), 0.0, 0.25)
    return out


def ui_join(rng: np.random.Generator) -> np.ndarray:
    """A friend joined the Room: two bright guzheng plucks, D5 then A5."""
    total = 0.6
    out = silence(total)
    place(out, guzheng(NOTE["D5"], 0.6, rng, tau=0.3, vibrato_cents=0.0), 0.0)
    place(out, guzheng(NOTE["A5"], 0.5, rng, tau=0.3), 0.1)
    place(out, wood_tok(NOTE["D6"] * 2, 0.05, 0.01), 0.1, 0.15)
    return out


# --- Arena props --------------------------------------------------------------

def ice_crack(rng: np.random.Generator) -> np.ndarray:
    """Frozen Pond's thin ice cracking: a sharp crystalline snap, the glassy
    'pew' of a crack racing through a frozen sheet (a fast falling sine
    chirp, the sound real lake ice makes) and tiny tinkles of ice settling."""
    t = times(0.7)
    out = np.zeros_like(t)
    place(out, click(rng, 0.004, 2500, 14000), 0.0, 1.4)
    snap = fft_band(noise(rng, len(t)), 2000, 9000) * decay(t, 0.012)
    place(out, snap, 0.0, 1.2)
    for k, (f0, at) in enumerate([(5200.0, 0.004), (3800.0, 0.05), (2600.0, 0.11)]):
        tc = times(0.32)
        chirp = osc(sweep(f0, f0 * 0.18, len(tc)), len(tc)) * attack_decay(tc, 0.002, 0.07)
        place(out, chirp, at, 0.55 * 0.8 ** k)
    place(out, body_thump(220.0, 90.0, 0.3, 0.05), 0.0, 0.5)
    at = 0.12
    while at < 0.5:
        f0 = rng.uniform(3000, 7000)
        td = times(0.05)
        place(out, osc(f0, len(td)) * decay(td, 0.01), at, 0.15 * (1 - at / 0.6))
        at += rng.exponential(0.04) + 0.015
    return reverb(out, rng, 0.5, 0.1, wet=0.25, brightness=6000)


def splash(rng: np.random.Generator) -> np.ndarray:
    """Something big into cold water (a fighter dunked through the ice, a crate
    overboard): a hollow plunge, a broad white-noise splash and droplets."""
    t = times(0.9)
    out = np.zeros_like(t)
    place(out, body_thump(180.0, 60.0, 0.5, 0.08), 0.0, 1.0)
    tb = times(0.15)
    place(out, osc(sweep(300.0, 900.0, len(tb)), len(tb)) * attack_decay(tb, 0.003, 0.04), 0.0, 0.6)
    wash = fft_band(noise(rng, len(t)), 700, 7000) * attack_decay(t, 0.015, 0.16)
    place(out, wash, 0.0, 1.4)
    for i in range(12):
        at = 0.12 + 0.045 * i + rng.uniform(0, 0.03)
        f0 = rng.uniform(1200, 3000)
        td = times(0.05)
        place(out, osc(sweep(f0, f0 * 1.7, len(td)), len(td)) * decay(td, 0.01), at, 0.3 * 0.86 ** i)
    return reverb(out, rng, 0.6, 0.15, wet=0.3, brightness=4000)


def tile_smash(rng: np.random.Generator) -> np.ndarray:
    """A clay roof tile shattering: a bright ceramic clack (inharmonic, like a
    struck flowerpot), a crash of shards and a short skitter of pieces."""
    t = times(0.6)
    out = np.zeros_like(t)
    place(out, click(rng, 0.005, 2000, 12000), 0.0, 1.3)
    tc = times(0.25)
    clack = sum(osc(f, len(tc)) * decay(tc, 0.03 / (1 + k)) for k, f in enumerate([1180.0, 2470.0, 3890.0, 5230.0]))
    place(out, clack, 0.0, 0.5)
    crash = fft_band(noise(rng, len(t)), 1500, 10000) * attack_decay(t, 0.002, 0.06)
    place(out, crash, 0.0, 1.1)
    at = 0.03
    while at < 0.4:
        piece = wood_tok(rng.uniform(1800, 5000), 0.04, 0.004) * 0.6
        place(piece, click(rng, 0.005, 2500, 9000), 0.0, 0.8)
        place(out, piece, at, rng.uniform(0.2, 0.7) * (1 - at / 0.5))
        at += rng.exponential(0.03) + 0.008
    return out


def lava_burst(rng: np.random.Generator) -> np.ndarray:
    """Volcano Rim's boulder bursting: a deep thudding boom, a rock-crack, a
    roaring hiss of lava and steam, and the rattle of falling stones."""
    t = times(1.4)
    out = np.zeros_like(t)
    place(out, click(rng, 0.01, 400, 6000), 0.0, 1.4)
    place(out, body_thump(110.0, 32.0, 1.0, 0.25), 0.0, 2.0)
    boom = fft_band(noise(rng, len(t)), 25, 180) * attack_decay(t, 0.008, 0.3)
    place(out, boom, 0.0, 2.2)
    crack = fft_band(noise(rng, len(t)), 800, 5000) * decay(t, 0.04)
    place(out, crack, 0.0, 1.6)
    hiss = fft_band(noise(rng, len(t)), 2500, 11000) * swell(t, 0.12, 1.5, 0.35)
    place(out, hiss, 0.02, 0.7)
    at = 0.25
    while at < 1.1:
        stone = wood_tok(rng.uniform(700, 2600), 0.05, 0.006) * 0.6
        place(stone, click(rng, 0.008, 1000, 6000), 0.0, 0.8)
        place(out, stone, at, rng.uniform(0.25, 0.8) * (1 - at / 1.3))
        at += rng.exponential(0.05) + 0.015
    return saturate(reverb(out, rng, 0.8, 0.2, wet=0.3, brightness=3000), 1.6)


def _intro_rush(rng: np.random.Generator, gust: float, length: float) -> np.ndarray:
    """The Round-start run through the bamboo (MistReveal): wind rising with the
    camera's sprint, hollow bamboo knocks and leaf rustles as stalks whip past,
    faster and faster, then at `gust` the forest splits: a big rising whoosh,
    a clatter of stalks knocking together (pentatonic, tuned to the key), a
    soft taiko thump, and the air settling."""
    t = times(length)
    n = len(t)
    out = np.zeros(n)
    run = np.clip(t / gust, 0, 1)
    # Wind: a band of noise whose centre climbs with the speed.
    centre = 350 + 2300 * run ** 1.6
    wind = fft_band(svf_bandpass(noise(rng, n), centre, q=1.2), 150, 7000)
    wind_env = (0.25 + 0.75 * run ** 1.5) * np.where(t < gust, 1.0, np.exp(-(t - gust) / 0.35))
    place(out, wind * wind_env, 0.0, 0.55)
    # Stalks whipping past: short swishes and hollow knocks, ever closer together.
    knocks = ["D5", "F5", "G5", "A5", "C6", "D6"]
    at = 0.04
    while at < gust - 0.03:
        k = at / gust
        swish_t = times(0.12)
        swish = fft_band(svf_bandpass(noise(rng, len(swish_t)), 900 + 2500 * swish_t / 0.12, q=2.0), 400, 8000)
        place(out, swish * swell(swish_t, 0.05, 1.5, 0.03), at, 0.25 + 0.45 * k)
        if rng.random() < 0.55:
            place(out, wood_tok(NOTE[knocks[rng.integers(len(knocks))]], 0.12, 0.02), at + 0.03, 0.18 + 0.2 * k)
        at += max(0.045, 0.2 * (1 - k) ** 1.3) + rng.uniform(0, 0.03)
    # Leaves rustling: bursts of crackly high noise.
    rustle = fft_band(noise(rng, n), 3000, 12000) * (rng.random(n) < 0.08)
    rustle = fft_band(rustle, 2500, 11000) * (0.3 + 0.7 * run) * np.where(t < gust, 1.0, np.exp(-(t - gust) / 0.5))
    place(out, rustle, 0.0, 0.5)
    # The gust: a rising whoosh peaking on the split, then thrown wide.
    wt = times(0.75)
    wc = 500 + 3800 * np.sin(np.pi * np.clip(wt / 0.6, 0, 1)) ** 1.3
    whoosh = fft_band(svf_bandpass(noise(rng, len(wt)), wc, q=1.6), 250, 9000) * swell(wt, 0.12, 1.6, 0.18)
    place(out, whoosh, max(0.0, gust - 0.12), 1.1)
    # The forest splits: a clatter of stalks knocking, rising up the pentatonic.
    for i in range(7):
        place(out, wood_tok(NOTE[knocks[min(i, 5)]], 0.2, 0.035), gust + 0.012 * i + rng.uniform(0, 0.01), 0.5 * 0.85 ** i)
    place(out, taiko(rng, 70.0, 0.6, 0.16), gust, 0.6)
    shimmer = fft_band(noise(rng, int(0.8 * SR)), 4000, 12000) * attack_decay(times(0.8), 0.01, 0.25)
    place(out, shimmer, gust, 0.25)
    return reverb(out, rng, 0.9, 0.25, wet=0.22, brightness=4000)


def intro_rush(rng: np.random.Generator) -> np.ndarray:
    """The first Round's long run-in (MistReveal.FULL: the gust at 1.0 s)."""
    return _intro_rush(rng, 1.0, 2.1)


def intro_rush_short(rng: np.random.Generator) -> np.ndarray:
    """Later Rounds' quick dash (MistReveal.QUICK: the gust at 0.36 s)."""
    return _intro_rush(rng, 0.36, 1.3)
def prop_awaken(rng: np.random.Generator) -> np.ndarray:
    """A prop awakened by a dash (it glows gold): a bright Peking-opera small
    gong (xiaoluo) sliding up into A5 over a small gong on D4, then a quick
    sparkle of chimes climbing D6 A6 D7, with a breath of shimmer; some room."""
    t = times(1.5)
    out = np.zeros_like(t)
    place(out, click(rng, 0.004, 1500, 9000), 0.0, 0.5)
    place(out, opera_gong(NOTE["A5"], 1.4, 0.86, 0.06, 0.45), 0.0, 0.75)
    place(out, gong(NOTE["D4"], 1.4), 0.0, 0.35)
    for k, (f, at) in enumerate([(NOTE["D6"], 0.07), (NOTE["A6"], 0.13), (NOTE["D6"] * 2, 0.19)]):
        place(out, _chime(f, 0.9, 0.25 - 0.04 * k), at, 0.42 - 0.06 * k)
    tw = times(0.6)
    shimmer = fft_band(noise(rng, len(tw)), 5000, 12000) * swell(tw, 0.18, 1.5, 0.15) * 0.18
    place(out, shimmer, 0.03, 1.0)
    return reverb(out, rng, 0.9, 0.25, wet=0.25, brightness=5000)
# --- The Smash gag: launched into the sky, a twinkle, then splat on the screen ---

def smash_whistle(rng: np.random.Generator) -> np.ndarray:
    """Launched sky-high: a long cartoon slide whistle zipping up from D5 past
    D7 with a wobbly vibrato, thinning and fading as the fighter shrinks away,
    over a rush of air."""
    t = times(1.05)
    wob = 1 + 0.03 * np.sin(2 * np.pi * (9 + 6 * t) * t)
    rise = np.clip(t / 0.9, 0, 1) ** 0.6
    f = NOTE["D5"] * (NOTE["D6"] * 2.2 / NOTE["D5"]) ** rise * wob
    tone = osc(f, len(t)) + 0.2 * osc(2 * f, len(t)) + 0.05 * osc(3 * f, len(t))
    breath = fft_band(noise(rng, len(t)), 2500, 9000) * 0.08
    away = np.clip(t / 0.02, 0, 1) * (1 - np.clip(t / 1.05, 0, 1)) ** 1.6
    air = fft_band(noise(rng, len(t)), 600, 4000) * swell(t, 0.08, 1.0, 0.25) * 0.35
    return (tone + breath) * away * 0.8 + air


def smash_twinkle(rng: np.random.Generator) -> np.ndarray:
    """The twinkle where the fighter vanishes into the sky: a bright little
    "ping!" of chimes on D7 and A7, a glint of air and two quick sparkles."""
    t = times(0.9)
    out = np.zeros_like(t)
    place(out, vx.chime(NOTE["D6"] * 2, 0.9, 0.28), 0.0, 0.8)
    place(out, vx.chime(NOTE["A6"] * 2, 0.8, 0.22), 0.012, 0.55)
    place(out, fft_band(noise(rng, len(t)), 7000, 15000) * attack_decay(t, 0.002, 0.05), 0.0, 0.25)
    for at, note in [(0.09, "D6"), (0.16, "A6")]:
        place(out, vx.chime(NOTE[note] * 4, 0.3, 0.06), at, 0.18)
    return out


def smash_splat(rng: np.random.Generator) -> np.ndarray:
    """Face-first into the screen: a wet, rubbery slap (a squelch whose
    formant drops), the dull thunk of thick glass and a short creak as the
    cheeks spread."""
    t = times(0.75)
    out = np.zeros_like(t)
    slap = fft_band(noise(rng, len(t)), 300, 6000) * attack_decay(t, 0.001, 0.025)
    place(out, slap, 0.0, 1.4)
    squelch = svf_bandpass(noise(rng, len(t)), sweep(1400, 320, len(t)), q=3.0) * attack_decay(t, 0.004, 0.09)
    place(out, squelch, 0.0, 2.2)
    place(out, body_thump(180.0, 70.0, 0.5, 0.08), 0.0, 1.2)
    glass = np.zeros_like(t)
    for f, g, tc in [(1180.0, 1.0, 0.09), (2730.0, 0.5, 0.05), (4410.0, 0.25, 0.03)]:
        glass += g * osc(f, len(t)) * decay(t, tc)
    place(out, glass * np.clip(t / 0.002, 0, 1), 0.003, 0.35)
    tc_ = times(0.22)
    creak = osc(sweep(620, 380, len(tc_)) * (1 + 0.08 * np.sign(np.sin(2 * np.pi * 34 * tc_))), len(tc_))
    place(out, creak * swell(tc_, 0.05, 1.0, 0.07), 0.06, 0.25)
    return saturate(out, 1.6)


def smash_squeak(rng: np.random.Generator) -> np.ndarray:
    """Sliding down the glass: a stick-slip rubbery squeal, slow then quicker,
    its pitch sagging, ending in a soft unsticking pop."""
    t = times(1.6)
    rate = 18 + 22 * (t / 1.6) ** 2  # stick-slip catches speed up as it slides
    catches = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(rate) / SR))
    catches = fft_band(catches, high=400.0)
    f = sweep(980, 560, len(t)) * (1 + 0.04 * np.sin(2 * np.pi * 5 * t))
    tone = osc(f, len(t)) + 0.4 * osc(2.02 * f, len(t)) + 0.15 * osc(3.1 * f, len(t))
    env = np.clip(t / 0.05, 0, 1) * np.clip((1.45 - t) / 0.15, 0, 1)
    out = tone * (0.3 + 0.7 * np.clip(catches, 0, 1)) * env
    out += fft_band(noise(rng, len(t)), 2000, 7000) * env * 0.05
    tp = times(0.12)
    pop = osc(sweep(300, 900, len(tp)), len(tp)) * attack_decay(tp, 0.002, 0.03)
    place(out, pop, 1.45, 0.6)
    return out


# --- The Light Signatures' sounds ---------------------------------------------------

def electric_pipa(freq: float, duration: float, rng: np.random.Generator, tau: float = 1.1) -> np.ndarray:
    """One string of Jade Rabbit's jade guitar: a pipa's hard, nasal pluck near
    the bridge with a long electric sustain (it is distorted later, as a whole)."""
    return string_pluck(freq, duration, rng, pluck_pos=0.11, rolloff=1.0, inharmonicity=6e-5,
                        tau_fund=tau, tau_5k=0.12, bend=0.01, bend_tc=0.015,
                        vibrato_cents=0.0, vibrato_delay=0.0, detune_hz=0.4,
                        pick_noise=0.5, pick_band=(1500.0, 7000.0), body=PIPA_BODY, body_wet=0.35)


def amp(x: np.ndarray, drive: float, rng: np.random.Generator) -> np.ndarray:
    """A small valve amp and its speaker: a little low-end tightening, asymmetric
    tube-ish clipping, then the cabinet (no fizz above ~5 kHz, a 2 kHz bite)."""
    x = fft_band(x, low=90.0)
    y = np.tanh(drive * (x + 0.12 * x * x))
    y = fft_band(y, 80.0, 5200.0, slope=2.0)
    bite = fft_band(y, 1500.0, 2800.0)
    return reverb(y + 0.5 * bite, rng, length=0.5, time_constant=0.09, wet=0.12, brightness=4000.0)


def power_chord(root: str, duration: float, rng: np.random.Generator, octave_up: bool = True) -> np.ndarray:
    """Root, fifth and octave struck together (the pentatonic's power chords:
    D5 = D A D, F5 = F C F, G5 = G D G), a hair apart like a downstroke."""
    f = pitch(root)
    notes = [f, f * 1.5] + ([f * 2.0] if octave_up else [])
    out = silence(duration)
    for k, fk in enumerate(notes):
        place(out, electric_pipa(fk, duration - 0.004 * k, rng), 0.004 * k, 1.0 - 0.12 * k)
    return out


def rabbit_riff(rng: np.random.Generator) -> np.ndarray:
    """Jade Rabbit's Power Chord: a pentatonic rock riff on her jade guitar
    (a distorted pipa-meets-electric), 150 BPM, timed to the pulses (0.0, 0.4,
    0.8 s): D5 power chord, a flick up F4 G4; F5 chord, A4 C5 bent up to D5;
    then a big high D5 chord (D4 A4 D5 over D3) that rings with a whammy
    vibrato and slides off. A taiko under each chord, a cymbal on the last."""
    total = 1.9
    gtr = silence(total)
    place(gtr, power_chord("D3", 0.42, rng), 0.0, 1.0)
    for note, at in [("F4", 0.13), ("G4", 0.265)]:
        place(gtr, electric_pipa(pitch(note), 0.16, rng, tau=0.3), at, 0.75)
    place(gtr, power_chord("F3", 0.42, rng), 0.4, 1.0)
    place(gtr, electric_pipa(pitch("A4"), 0.14, rng, tau=0.3), 0.53, 0.75)
    # C5 picked, then bent up a whole tone to D5 (resampled along a pitch curve).
    bend = electric_pipa(pitch("C5"), 0.16, rng, tau=0.5)
    tb = times(0.16)
    ratio = 1.0 + (2 ** (2 / 12) - 1) * np.clip((tb - 0.03) / 0.08, 0, 1)
    idx = np.cumsum(ratio)
    idx = idx[idx < len(bend) - 1]
    bend = np.interp(idx, np.arange(len(bend)), bend)
    place(gtr, bend, 0.645, 0.8)
    # The big last chord: D3 under a high D5 chord, a whammy vibrato that widens.
    last = power_chord("D4", 1.1, rng) + 0.8 * electric_pipa(pitch("D3"), 1.1, rng, tau=1.4)
    tl = times(1.1)
    vib = 1 + 0.012 * np.clip((tl - 0.25) / 0.4, 0, 1) * np.sin(2 * np.pi * 6.2 * tl)
    idx = np.cumsum(vib)
    idx = idx[idx < len(last) - 1]
    last = np.interp(idx, np.arange(len(last)), last)
    last *= np.clip(1.0 - (tl[: len(last)] - 0.75) / 0.35, 0, 1) ** 1.5
    place(gtr, last, 0.8, 1.1)
    # Pick slide off the strings as it dies.
    ns = len(times(0.35))
    slide = svf_bandpass(noise(rng, ns), np.geomspace(3200, 500, ns), 6.0) * np.linspace(0.6, 0, ns)
    place(gtr, slide, 1.45, 0.35)
    out = amp(gtr, 3.2, rng)
    out /= np.max(np.abs(out)) + 1e-12
    for at, f, g in [(0.0, 80.0, 0.6), (0.4, 76.0, 0.55), (0.8, 72.0, 0.75)]:
        place(out, taiko(rng, f, 0.5, 0.14, 0.4), at, g)
    place(out, cymbal(rng, 1.0, 0.35, 3500.0), 0.8, 0.22)
    return out


def cheese_splat(rng: np.random.Generator) -> np.ndarray:
    """Xiao Shu's cheese puddle lands: a gooey 'blorp' (a wet slap and a falling,
    wobbling bubble), then a few small bubbles popping in the goo."""
    total = 0.6
    out = silence(total)
    t = times(0.22)
    blorp = osc(330 * np.exp(-t / 0.08) + 110, len(t)) * attack_decay(t, 0.004, 0.07)
    blorp *= 1 + 0.5 * np.sin(2 * np.pi * 38 * t)
    place(out, blorp, 0.0, 0.9)
    place(out, fft_band(noise(rng, len(times(0.06))), 300, 2500) * decay(times(0.06), 0.012), 0.0, 0.6)
    for at, f0, g in [(0.16, 520, 0.35), (0.27, 700, 0.25), (0.36, 610, 0.2), (0.47, 820, 0.14)]:
        tb = times(0.05)
        bub = osc(f0 * (1 + 1.2 * tb / 0.05), len(tb)) * attack_decay(tb, 0.002, 0.012)
        place(out, bub, at, g)
    return out


def cheese_squelch(rng: np.random.Generator) -> np.ndarray:
    """A fighter steps in the cheese: a sticky, stretchy squelch (a resonant
    filter sweeping up and back through wet noise) and a soft 'plip' as it lets go."""
    total = 0.4
    out = silence(total)
    n = len(times(0.28))
    centre = np.interp(np.linspace(0, 1, n), [0, 0.45, 1], [380, 1300, 620])
    sq = svf_bandpass(noise(rng, n), centre, 7.0)
    sq *= np.interp(np.linspace(0, 1, n), [0, 0.1, 0.7, 1], [0, 1, 0.6, 0])
    place(out, sq, 0.0, 1.0)
    tp = times(0.04)
    place(out, osc(900 * (1 + 0.8 * tp / 0.04), len(tp)) * attack_decay(tp, 0.002, 0.01), 0.3, 0.4)
    return out


def pingpong_pok(rng: np.random.Generator) -> np.ndarray:
    """Lily-Za's paddle smacks the pulled fighter: a crisp ping-pong 'POK' (a
    dry rubber-and-wood click and the celluloid ball's hollow ring), a quick
    swish, then the ball bouncing away on the table, tik tik-tik."""
    total = 0.7
    out = silence(total)
    place(out, click(rng, 0.004, 1500, 9000), 0.0, 0.8)
    t = times(0.09)
    ball = osc(2650, len(t)) * decay(t, 0.012) + 0.6 * osc(1320, len(t)) * decay(t, 0.02)
    ball += 0.35 * osc(4100, len(t)) * decay(t, 0.006)
    place(out, ball * np.clip(t / 0.0006, 0, 1), 0.0, 1.0)
    place(out, wood_tok(pitch("D5"), 0.08, 0.012), 0.0, 0.35)
    place(out, body_thump(240, 120, 0.12, 0.03), 0.0, 0.5)
    ns = len(times(0.12))
    place(out, svf_bandpass(noise(rng, ns), np.geomspace(1200, 4000, ns), 2.5) * np.hanning(ns), 0.02, 0.25)
    for at, g, f in [(0.27, 0.45, 2900), (0.41, 0.3, 3000), (0.5, 0.2, 3100), (0.56, 0.12, 3150)]:
        tb = times(0.04)
        place(out, osc(f, len(tb)) * decay(tb, 0.006), at, g)
        place(out, click(rng, 0.003, 2500, 9000), at, 0.5 * g)
    return out


def umbrella_whack(rng: np.random.Generator) -> np.ndarray:
    """Auntie Yaya's landing whack: the umbrella's cloth 'FWAP', the hollow
    'tok' of its wooden shaft on a head, and a little cartoon 'boing'."""
    total = 0.55
    out = silence(total)
    nf = len(times(0.09))
    fwap = fft_band(noise(rng, nf), 250, 4000) * attack_decay(times(0.09), 0.006, 0.025)
    place(out, fwap, 0.0, 1.0)
    place(out, wood_tok(pitch("D4") * 1.5, 0.15, 0.03), 0.01, 0.7)
    place(out, body_thump(180, 90, 0.18, 0.04), 0.01, 0.6)
    tb = times(0.4)
    boing = osc(pitch("A4") * (1 + 0.06 * np.sin(2 * np.pi * 14 * tb)) * (1 - 0.25 * tb / 0.4), len(tb))
    place(out, boing * attack_decay(tb, 0.01, 0.12), 0.07, 0.28)
    return out


# --- Combo hits ----------------------------------------------------------------------
# Every fighter's 3-hit Combo (tap Swing three times). They play ON TOP of the
# generic hit body (hit_N), so hits 1-2 are small characterful layers and hit 3
# (the finisher) is bigger. Pitched parts sit on D minor pentatonic.

COMBO_LEAD = 0.05  # s of wind-up before a finisher's impact, so it still lands with the hit body
COMBO_LIGHT_LOW = 450.0  # Hz: the hit body under a light already carries the low thump


def _lift(x: np.ndarray) -> np.ndarray:
    """Thin a light's lows out, so it sits as a layer over the hit body."""
    return fft_band(x, low=COMBO_LIGHT_LOW, slope=1.0)


def _norm(x: np.ndarray) -> np.ndarray:
    """Scale a layer to peak 1, so the gains in `place` read as relative levels."""
    return x / (np.max(np.abs(x)) + 1e-12)


def _swish(rng: np.random.Generator, duration: float, low: float, high: float, q: float = 2.0,
           peak_at: float = 0.5) -> np.ndarray:
    """A quick swing through the air: noise through a band-pass that sweeps
    low -> high -> back, loudest at `peak_at` of the way through."""
    t = times(duration)
    centre = low + (high - low) * np.sin(np.pi * np.clip(t / duration, 0, 1)) ** 1.5
    whoosh = fft_band(svf_bandpass(noise(rng, len(t)), centre, q), 300, 9000)
    return _norm(whoosh * swell(t, peak_at * duration, 1.5, duration * 0.22))


def _rough(rng: np.random.Generator, n: int, rate: float) -> np.ndarray:
    """A jittery 0..1 grain envelope (claws catching, fabric rustling)."""
    g = fft_band(noise(rng, n), high=rate)
    return np.clip(0.35 + g / (np.std(g) * 2.5 + 1e-12), 0, 1)


def _scratch(rng: np.random.Generator, duration: float, f_start: float, f_end: float) -> np.ndarray:
    """One claw scratch: grainy high noise whose band slides from f_start to f_end."""
    t = times(duration)
    n = len(t)
    s = svf_bandpass(noise(rng, n), sweep(f_start, f_end, n), 2.5) * _rough(rng, n, 450.0)
    return _norm(fft_band(s, 1200, 11000) * attack_decay(t, 0.002, duration * 0.35))


def _slap(rng: np.random.Generator, duration: float, low: float, high: float, tc: float) -> np.ndarray:
    t = times(duration)
    return _norm(fft_band(noise(rng, len(t)), low, high) * attack_decay(t, 0.0008, tc))


def _spring(duration: float, pts: list[tuple[float, float]], wobble: float, depth: float = 0.07,
            harmonics: float = 0.5) -> np.ndarray:
    """A cartoon spring 'boing': a pitch path through (time, Hz) points with a
    decaying wobble, and twangy upper harmonics (jaw-harp-ish)."""
    t = times(duration)
    f = vx.curve(pts, len(t), log=True) * (1 + depth * np.sin(2 * np.pi * wobble * t) * np.exp(-t / (duration * 0.5)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + harmonics * (0.5 * np.sin(2 * ph) + 0.35 * np.sin(3 * ph) + 0.2 * np.sin(5 * ph))
    return _norm(tone * attack_decay(t, 0.003, duration * 0.35))


def combo_panda_1(rng: np.random.Generator) -> np.ndarray:
    """Master Bao's paw jab: a soft furry pat (a muffled slap and a brush of fur)
    over a low wood tok on D5 (A4 under it)."""
    out = silence(0.18)
    place(out, _slap(rng, 0.06, 300, 2800, 0.012), 0.0, 0.9)
    place(out, fft_band(_slap(rng, 0.05, 1800, 6000, 0.01) * _rough(rng, len(times(0.05)), 600), 1500), 0.004, 0.35)
    place(out, wood_tok(pitch("D5"), 0.12, 0.02), 0.002, 0.75)
    place(out, wood_tok(pitch("A4"), 0.12, 0.018), 0.002, 0.35)
    place(out, body_thump(220, 120, 0.12, 0.025), 0.002, 0.3)
    return _lift(out)


def combo_panda_3(rng: np.random.Generator) -> np.ndarray:
    """Belly Bounce: a big rubbery 'BOI-OING' (a twangy spring leaping D3 -> D4
    and settling on A3 with a wobble, through a 'boi-oing' mouth filter), a soft
    belly thump and a rubbery slap."""
    total = 0.55
    out = silence(total)
    boing = _spring(0.5, [(0, pitch("D3")), (0.04, pitch("D4")), (0.5, pitch("A3"))], wobble=13.0, depth=0.09,
                    harmonics=1.0)
    n = len(boing)
    mouth = svf_bandpass(np.tanh(2.5 * boing), vx.curve([(0, 700), (0.06, 2200), (0.5, 900)], n, log=True), 3.0)
    place(out, boing, 0.0, 0.6)
    place(out, _norm(mouth), 0.0, 1.0)
    place(out, body_thump(150, 60, 0.4, 0.08), 0.0, 0.6)
    place(out, _slap(rng, 0.08, 600, 4500, 0.015), 0.0, 0.9)
    return saturate(fft_band(out, low=90.0), 1.6)


def combo_bear_1(rng: np.random.Generator) -> np.ndarray:
    """Captain Salmon's claw swipe: a quick swish and a grainy claw scratch."""
    out = silence(0.2)
    place(out, _swish(rng, 0.06, 1200, 4500, q=2.2, peak_at=0.6), 0.0, 0.6)
    place(out, _scratch(rng, 0.09, 6500, 2500), 0.02, 1.0)
    place(out, click(rng, 0.004, 2000, 8000), 0.02, 0.5)
    return out


def combo_bear_3(rng: np.random.Generator) -> np.ndarray:
    """Two-handed overhead slam: a heavy downward whump of air, then a deep thud
    with a dirt crunch and a low wood knock on D4."""
    total = 0.55
    out = silence(total)
    hit = COMBO_LEAD
    tw = times(hit + 0.03)
    whump = svf_bandpass(noise(rng, len(tw)), sweep(2600, 700, len(tw)), 1.3) * swell(tw, hit, 2.0, 0.015)
    place(out, _norm(whump), 0.0, 0.6)
    place(out, click(rng, 0.008, 800, 6000), hit, 1.0)
    place(out, _slap(rng, 0.2, 700, 4500, 0.035), hit, 1.6)
    place(out, body_thump(160, 45, 0.45, 0.11), hit + 0.001, 0.9)
    place(out, wood_tok(pitch("D4"), 0.15, 0.03), hit, 0.5)
    place(out, wood_tok(pitch("A5"), 0.1, 0.02), hit, 0.35)
    return saturate(fft_band(out, low=50.0), 2.2)


def combo_rhino_1(rng: np.random.Generator) -> np.ndarray:
    """Iron Horn's headbutt: a hard knock and a hollow horn 'clonk' (inharmonic
    modes on A5) over a short skull thump."""
    total = 0.2
    out = silence(total)
    t = times(total)
    horn = sum(a * osc(pitch("A5") * r, len(t)) * decay(t, tc) for r, a, tc in
               [(1.0, 1.0, 0.04), (1.48, 0.5, 0.025), (2.31, 0.35, 0.015), (3.7, 0.2, 0.008)])
    place(out, click(rng, 0.005, 1500, 9000), 0.0, 0.9)
    place(out, _norm(horn) * np.clip(t / 0.0008, 0, 1), 0.0, 1.0)
    place(out, _slap(rng, 0.04, 1200, 6000, 0.008), 0.0, 0.9)
    place(out, body_thump(240, 110, 0.15, 0.03), 0.0, 0.4)
    return _lift(out)


def combo_rhino_3(rng: np.random.Generator) -> np.ndarray:
    """Shoulder charge: two quick stomping steps and a rush of air, into a heavy
    body thud (crunch, deep thump, wood knock on A4), then a last stomp as he
    ploughs on."""
    total = 0.55
    out = silence(total)
    hit = COMBO_LEAD + 0.01
    for at, g in [(0.0, 0.45), (0.03, 0.55), (hit + 0.14, 0.4)]:
        place(out, body_thump(130, 65, 0.1, 0.025), at, g)
        place(out, _slap(rng, 0.05, 400, 3000, 0.01), at, 0.6 * g)
    place(out, _swish(rng, hit + 0.02, 900, 3500, q=1.5, peak_at=0.85), 0.0, 0.5)
    place(out, click(rng, 0.008, 700, 6000), hit, 1.0)
    place(out, _slap(rng, 0.2, 900, 5000, 0.035), hit, 2.0)
    place(out, body_thump(170, 48, 0.4, 0.1), hit + 0.001, 0.9)
    place(out, wood_tok(pitch("A4"), 0.15, 0.03), hit, 0.45)
    return saturate(fft_band(out, low=50.0), 2.2)


def combo_elephant_1(rng: np.random.Generator) -> np.ndarray:
    """Lao Heffalump's trunk slap: a wet rubbery slap (a squelch whose formant
    drops) and a small thump."""
    total = 0.2
    out = silence(total)
    t = times(total)
    place(out, _slap(rng, 0.06, 400, 6000, 0.01), 0.0, 1.0)
    squelch = svf_bandpass(noise(rng, len(t)), sweep(2200, 500, len(t)), 3.0) * attack_decay(t, 0.003, 0.035)
    place(out, _norm(squelch), 0.0, 0.9)
    place(out, body_thump(200, 100, 0.15, 0.03), 0.0, 0.4)
    return _lift(out)


def combo_elephant_3(rng: np.random.Generator) -> np.ndarray:
    """Wide trunk sweep: a broad whoosh swinging round, ending in a big wet
    slap, and a tiny trumpet toot (A4 -> D5)."""
    total = 0.6
    out = silence(total)
    hit = COMBO_LEAD + 0.02
    place(out, _swish(rng, 0.18, 600, 2800, q=1.1, peak_at=0.4), 0.0, 0.8)
    t = times(0.3)
    place(out, _slap(rng, 0.08, 350, 6000, 0.014), hit, 1.2)
    squelch = svf_bandpass(noise(rng, len(t)), sweep(1800, 400, len(t)), 3.0) * attack_decay(t, 0.003, 0.05)
    place(out, _norm(squelch), hit, 1.0)
    place(out, body_thump(170, 70, 0.3, 0.07), hit, 1.0)
    m = len(times(0.14))
    f0 = vx.curve([(0, pitch("A4")), (0.03, pitch("D5")), (0.14, pitch("D5"))], m, log=True)
    toot = vx._trumpet(rng, f0, vx.env([(0, 0), (0.015, 1), (0.1, 0.7), (0.14, 0)], m))
    place(out, _norm(toot), hit + 0.04, 0.35)
    return saturate(out, 1.4)


def combo_tiger_1(rng: np.random.Generator) -> np.ndarray:
    """Tig-Hu's claw rake: three fast scratchy rakes, each sliding a little lower."""
    out = silence(0.22)
    for i, (at, g) in enumerate([(0.0, 1.0), (0.045, 0.8), (0.09, 0.9)]):
        place(out, _scratch(rng, 0.06, 7000 - 300 * i, 2600 - 200 * i), at, g)
        place(out, click(rng, 0.003, 2500, 9000), at, 0.4 * g)
    return out


def combo_tiger_3(rng: np.random.Generator) -> np.ndarray:
    """Spinning tail whip: a whirling whoosh (the band circling as it spins)
    into a sharp whip crack and a small body smack, the whirl trailing off."""
    total = 0.5
    out = silence(total)
    crack = COMBO_LEAD + 0.01
    tw = times(0.24)
    centre = sweep(1200, 3500, len(tw)) * (1 + 0.35 * np.sin(2 * np.pi * 12.0 * tw))
    whirl = svf_bandpass(noise(rng, len(tw)), centre, 2.0) * (0.55 + 0.45 * np.sin(2 * np.pi * 12.0 * tw - 1.2) ** 2)
    place(out, _norm(whirl * swell(tw, crack, 1.4, 0.06)), 0.0, 0.7)
    place(out, click(rng, 0.003, 2500, 15000), crack, 1.3)
    place(out, _slap(rng, 0.05, 1800, 9000, 0.006), crack, 1.0)
    tc = times(0.04)
    place(out, _norm(osc(sweep(4200, 1800, len(tc)), len(tc)) * decay(tc, 0.006)), crack, 0.35)
    place(out, _slap(rng, 0.06, 300, 3000, 0.012), crack + 0.008, 0.6)
    place(out, body_thump(220, 100, 0.2, 0.035), crack + 0.008, 0.6)
    return out


def combo_monkey_1(rng: np.random.Generator) -> np.ndarray:
    """Xiao Wukong's staff poke: a quick, dry wooden tok on C6 (D6 over it)."""
    out = silence(0.15)
    place(out, click(rng, 0.004, 2000, 9000), 0.0, 0.7)
    place(out, wood_tok(pitch("C6"), 0.12, 0.016), 0.0, 1.0)
    place(out, wood_tok(pitch("D6"), 0.08, 0.01), 0.0, 0.4)
    return _lift(out)


def combo_monkey_2(rng: np.random.Generator) -> np.ndarray:
    """Twirling sweep: a light tok on A5 as the staff clips the target, then it
    whirrs on round (whup-whup-whup, slowing and falling)."""
    total = 0.26
    out = silence(total)
    tw = times(0.24)
    rate = 30 - 14 * tw / 0.24
    spin = np.sin(np.pi * np.cumsum(rate) / SR) ** 2  # one whup per half-turn
    centre = sweep(3800, 1500, len(tw)) * (0.8 + 0.4 * spin)
    whirr = svf_bandpass(noise(rng, len(tw)), centre, 3.0) * (0.15 + 0.85 * spin) * swell(tw, 0.03, 1.0, 0.07)
    place(out, _norm(whirr), 0.0, 0.8)
    place(out, wood_tok(pitch("A5"), 0.08, 0.014), 0.0, 0.7)
    place(out, click(rng, 0.003, 2500, 9000), 0.0, 0.4)
    return _lift(out)


def combo_monkey_3(rng: np.random.Generator) -> np.ndarray:
    """Pole-vault kick: the staff flexing with a springy 'boing' (D4 up to A4,
    ringing on), a short whoosh up as he vaults, and a hard kick thwack."""
    total = 0.55
    out = silence(total)
    kick = COMBO_LEAD
    place(out, _spring(0.3, [(0, pitch("D4")), (0.05, pitch("A4")), (0.3, pitch("G4"))], wobble=16.0), 0.0, 0.5)
    place(out, wood_tok(pitch("D5"), 0.08, 0.012), 0.0, 0.3)
    place(out, _swish(rng, kick + 0.02, 1000, 5000, q=2.0, peak_at=0.8), 0.0, 0.7)
    place(out, click(rng, 0.006, 1200, 8000), kick, 0.9)
    place(out, _slap(rng, 0.08, 600, 5000, 0.015), kick, 1.6)
    place(out, body_thump(210, 85, 0.25, 0.05), kick, 0.7)
    return saturate(fft_band(out, low=60.0), 1.8)


def combo_crane_1(rng: np.random.Generator) -> np.ndarray:
    """Lady Lotus's wing slap: a fluttering feather flap ending in a light slap."""
    out = silence(0.2)
    tf = times(0.08)
    flutter = fft_band(noise(rng, len(tf)), 900, 7000) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 45 * tf)))
    place(out, _norm(flutter * swell(tf, 0.025, 1.2, 0.03)), 0.0, 0.6)
    place(out, _slap(rng, 0.05, 1000, 6500, 0.009), 0.02, 1.0)
    place(out, body_thump(300, 160, 0.08, 0.018), 0.02, 0.3)
    return _lift(out)


def combo_crane_3(rng: np.random.Generator) -> np.ndarray:
    """Long-legged crane kick: a thin rising whoosh of the leg, a crisp snap, and
    an elegant dizi flick from D6 up to A6."""
    total = 0.45
    out = silence(total)
    snap = COMBO_LEAD
    tw = times(snap + 0.015)
    rise = svf_bandpass(noise(rng, len(tw)), sweep(1500, 7000, len(tw)), 4.0) * swell(tw, snap, 1.8, 0.008)
    place(out, _norm(fft_band(rise, 1000, 12000)), 0.0, 0.6)
    place(out, click(rng, 0.003, 3000, 14000), snap, 1.2)
    place(out, _slap(rng, 0.04, 1500, 8000, 0.006), snap, 0.8)
    place(out, body_thump(280, 130, 0.12, 0.025), snap, 0.4)
    td = times(0.3)
    f = pitch("A6") * (1 - (1 - pitch("D6") / pitch("A6")) * np.exp(-td / 0.018))
    flick = dizi(f, 0.3, rng, buzz=0.35) * attack_decay(td, 0.006, 0.07)
    place(out, _norm(fft_band(flick, 600, 9000)), snap + 0.005, 0.45)
    return out


def combo_kangaroo_1(rng: np.random.Generator) -> np.ndarray:
    """Roo-Roo's bare-paw jab: a quick light 'pap' (a hand slap with a short
    hollow ring around 1.5 kHz), no glove."""
    total = 0.15
    out = silence(total)
    t = times(total)
    place(out, _slap(rng, 0.03, 600, 6000, 0.006), 0.0, 1.0)
    pap = svf_bandpass(noise(rng, len(t)), 1500.0, 4.0) * attack_decay(t, 0.001, 0.012)
    place(out, _norm(pap), 0.0, 0.7)
    place(out, body_thump(280, 150, 0.1, 0.018), 0.0, 0.35)
    return _lift(out)


def combo_kangaroo_3(rng: np.random.Generator) -> np.ndarray:
    """Tail-lean double-foot kick: the tail taking the weight with a springy
    creak and a little boing (D4 -> F4), then two hard foot thwacks."""
    total = 0.55
    out = silence(total)
    tc_ = times(0.08)
    creak = osc(sweep(330, 520, len(tc_)) * (1 + 0.1 * np.sign(np.sin(2 * np.pi * 45 * tc_))), len(tc_))
    creak = fft_band(np.tanh(3 * creak), 200, 5000) * swell(tc_, 0.04, 1.0, 0.02)
    place(out, _norm(creak), 0.0, 0.4)
    place(out, _spring(0.3, [(0, pitch("D4")), (0.04, pitch("F4")), (0.3, pitch("D4"))], wobble=12.0), 0.0, 0.3)
    for at, g in [(COMBO_LEAD, 1.0), (COMBO_LEAD + 0.07, 0.95)]:
        place(out, click(rng, 0.005, 1200, 8000), at, 0.7 * g)
        place(out, _slap(rng, 0.07, 800, 5000, 0.014), at, 1.7 * g)
        place(out, body_thump(200, 75, 0.25, 0.05), at, 0.6 * g)
    return saturate(fft_band(out, low=60.0), 1.8)


def combo_rabbit_1(rng: np.random.Generator) -> np.ndarray:
    """Jade Rabbit's guitar-neck jab: a wooden knock on D5 and the strings
    buzzing, palm-muted, on D3/A3 through a little drive."""
    total = 0.18
    out = silence(total)
    place(out, click(rng, 0.004, 1500, 8000), 0.0, 0.6)
    place(out, wood_tok(pitch("D5"), 0.12, 0.016), 0.0, 1.0)
    strings = electric_pipa(pitch("D3"), total, rng, tau=0.05) + electric_pipa(pitch("A3"), total, rng, tau=0.04)
    buzz = fft_band(np.tanh(4 * _norm(strings)), 150, 5000) * decay(times(total), 0.04)
    place(out, _norm(buzz), 0.004, 0.55)
    return _lift(out)


def combo_rabbit_3(rng: np.random.Generator) -> np.ndarray:
    """Power-strum: one bright distorted D power chord (D4 A4 D5 on the jade
    electric pipa, through the amp) with a short ring, over a sound-pulse
    'whoomph' (a low swell and a soft taiko)."""
    total = 0.6
    out = silence(total)
    gtr = power_chord("D4", total, rng)
    gtr = _norm(amp(gtr, 3.2, rng)) * np.clip((0.55 - times(total)) / 0.25, 0, 1)
    place(out, gtr, 0.0, 1.0)
    tp = times(0.4)
    whoomph = fft_band(noise(rng, len(tp)), 60, 700) * swell(tp, 0.04, 1.0, 0.09)
    place(out, _norm(whoomph), 0.0, 0.6)
    place(out, taiko(rng, 80.0, 0.4, 0.1, 0.3), 0.0, 0.5)
    return out


def combo_mouse_1(rng: np.random.Generator) -> np.ndarray:
    """Xiao Shu's lightning nibble: a tiny 'nyip' squeak (A6 -> D7) over a quick
    three-click crunch of teeth."""
    out = silence(0.13)
    for at, g in [(0.0, 1.0), (0.012, 0.7), (0.022, 0.55)]:
        place(out, click(rng, 0.004, 2500, 11000), at, g)
        place(out, wood_tok(2600 + 400 * g, 0.03, 0.004), at, 0.3 * g)
    nyip = vx._squeak(rng, 0.06, [(0, pitch("A6")), (0.06, pitch("A6") * 4 / 3)], 3.5)
    place(out, _norm(nyip), 0.008, 0.3)
    return out


def combo_mouse_3(rng: np.random.Generator) -> np.ndarray:
    """Scurry-through: a squeaky bump as she slips through ('eep!', D6 -> F6),
    a patter of tiny feet and a whoosh rushing past (bright, then duller as it
    goes by)."""
    total = 0.45
    out = silence(total)
    at = 0.0
    while at < 0.22:
        place(out, click(rng, 0.003, 2500, 9000), at, rng.uniform(0.25, 0.45))
        place(out, wood_tok(rng.uniform(2200, 3200), 0.02, 0.003), at, 0.12)
        at += 0.017 + rng.uniform(0, 0.006)
    tw = times(0.35)
    centre = np.interp(tw, [0, 0.05, 0.35], [2500, 5000, 1400])
    past = svf_bandpass(noise(rng, len(tw)), centre, 2.2) * swell(tw, 0.05, 1.2, 0.09)
    place(out, _norm(past), 0.0, 0.6)
    bump = 0.01
    place(out, body_thump(320, 160, 0.1, 0.02), bump, 0.6)
    place(out, _slap(rng, 0.03, 800, 5000, 0.006), bump, 0.6)
    eep = vx._squeak(rng, 0.1, [(0, pitch("D6")), (0.04, pitch("F6")), (0.1, pitch("D6"))], 3.0)
    place(out, _norm(eep), bump + 0.01, 0.6)
    return out


def _pingpong_ball(freq: float, cavity: float, duration: float, tc: float) -> np.ndarray:
    """The celluloid ball struck: a short shell ring, its hollow air mode lower down."""
    t = times(duration)
    ball = osc(freq, len(t)) * decay(t, tc) + 0.6 * osc(cavity, len(t)) * decay(t, tc * 1.6)
    ball += 0.3 * osc(freq * 1.55, len(t)) * decay(t, tc * 0.5)
    return _norm(ball * np.clip(t / 0.0005, 0, 1))


def combo_frog_1(rng: np.random.Generator) -> np.ndarray:
    """Lily-Za's 'PIK': a high, bright celluloid tap (A7 ring, A6 cavity),
    shorter and higher than pingpong_pok."""
    out = silence(0.12)
    place(out, click(rng, 0.003, 2500, 12000), 0.0, 0.7)
    place(out, _pingpong_ball(pitch("A7"), pitch("A6"), 0.08, 0.008), 0.0, 1.0)
    place(out, body_thump(320, 180, 0.06, 0.012), 0.0, 0.2)
    return out


def combo_frog_2(rng: np.random.Generator) -> np.ndarray:
    """The answering 'POK': a lower, hollower tap (D7 ring, D6 cavity) with a
    little wood from the paddle on D5."""
    out = silence(0.14)
    place(out, click(rng, 0.003, 1800, 9000), 0.0, 0.6)
    place(out, _pingpong_ball(pitch("D7"), pitch("D6"), 0.1, 0.012), 0.0, 1.0)
    place(out, wood_tok(pitch("D5"), 0.08, 0.012), 0.0, 0.35)
    place(out, body_thump(260, 130, 0.08, 0.02), 0.0, 0.3)
    return out


def combo_frog_3(rng: np.random.Generator) -> np.ndarray:
    """Forehand smash: a whippy swish into a hard ping-pong SMACK (crack, ball
    ring on E7 over E6 as in pingpong_pok, paddle wood on D5, thump), then the
    ball skittering away on D7 F7 G7."""
    total = 0.58
    out = silence(total)
    hit = COMBO_LEAD
    place(out, _swish(rng, hit + 0.015, 1000, 5500, q=2.5, peak_at=0.85), 0.0, 0.7)
    place(out, click(rng, 0.005, 1500, 12000), hit, 1.2)
    place(out, _slap(rng, 0.05, 1500, 7000, 0.01), hit, 0.9)
    place(out, _pingpong_ball(pitch("A6") * 1.5, pitch("A6") * 0.75, 0.12, 0.016), hit, 1.0)
    place(out, wood_tok(pitch("D5"), 0.1, 0.016), hit, 0.45)
    place(out, body_thump(260, 120, 0.15, 0.03), hit, 0.6)
    for at, g, f in [(0.22, 0.4, pitch("D7")), (0.31, 0.28, pitch("D7")), (0.37, 0.2, pitch("F7")),
                     (0.41, 0.14, pitch("F7")), (0.44, 0.1, pitch("G7"))]:
        place(out, _pingpong_ball(f, f / 2, 0.04, 0.006), at, g)
        place(out, click(rng, 0.003, 2500, 9000), at, 0.4 * g)
    return saturate(out, 1.3)


def _cloth_rustle(rng: np.random.Generator, duration: float) -> np.ndarray:
    t = times(duration)
    r = fft_band(noise(rng, len(t)), 900, 6000) * _rough(rng, len(t), 300.0)
    return _norm(r * swell(t, duration * 0.5, 1.2, duration * 0.25))


def _umbrella_poke(rng: np.random.Generator, total: float, note: str) -> np.ndarray:
    out = silence(total)
    place(out, _cloth_rustle(rng, 0.07), 0.0, 0.6)
    place(out, click(rng, 0.004, 2000, 9000), 0.012, 0.6)
    place(out, wood_tok(pitch(note), 0.1, 0.015), 0.012, 1.0)
    place(out, wood_tok(pitch("D6"), 0.06, 0.008), 0.012, 0.3)
    return _lift(out)


def combo_duck_1(rng: np.random.Generator) -> np.ndarray:
    """Auntie Yaya's umbrella poke: a rustle of folded cloth and the tip's tok on C6."""
    return _umbrella_poke(rng, 0.18, "C6")


def combo_duck_2(rng: np.random.Generator) -> np.ndarray:
    """A second poke (tok on G5) and a short scolding 'quack!' (F5 -> G5 -> D5),
    tutting."""
    out = _umbrella_poke(rng, 0.32, "G5")
    q = vx._quack(rng, 0.15, [(0, pitch("F5")), (0.04, pitch("G5")), (0.15, pitch("D5"))])
    place(out, _norm(q), 0.05, 0.65)
    return out


def combo_duck_3(rng: np.random.Generator) -> np.ndarray:
    """The full umbrella swing: a cloth whoosh into a 'FWAP', the solid tok of
    the wooden shaft (A4 with D5) and a little boing (D5 -> A5)."""
    total = 0.55
    out = silence(total)
    hit = COMBO_LEAD
    place(out, _swish(rng, hit + 0.03, 800, 3200, q=1.4, peak_at=0.8), 0.0, 0.6)
    nf = len(times(0.09))
    fwap = fft_band(noise(rng, nf), 250, 4500) * attack_decay(times(0.09), 0.004, 0.025)
    fwap *= 0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 55 * times(0.09)))
    place(out, _norm(fwap), hit - 0.01, 1.0)
    place(out, wood_tok(pitch("A4"), 0.15, 0.03), hit, 0.8)
    place(out, wood_tok(pitch("D5"), 0.12, 0.02), hit, 0.4)
    place(out, body_thump(180, 90, 0.18, 0.04), hit, 0.4)
    place(out, _spring(0.3, [(0, pitch("D5")), (0.03, pitch("A5")), (0.3, pitch("G5"))], wobble=14.0, harmonics=0.3),
          hit + 0.06, 0.25)
    return out


COMBO_EFFECTS = {
    "combo_panda_1": (combo_panda_1, 0.04), "combo_panda_3": (combo_panda_3, 0.08),
    "combo_bear_1": (combo_bear_1, 0.04), "combo_bear_3": (combo_bear_3, 0.08),
    "combo_rhino_1": (combo_rhino_1, 0.04), "combo_rhino_3": (combo_rhino_3, 0.08),
    "combo_elephant_1": (combo_elephant_1, 0.04), "combo_elephant_3": (combo_elephant_3, 0.08),
    "combo_tiger_1": (combo_tiger_1, 0.04), "combo_tiger_3": (combo_tiger_3, 0.08),
    "combo_monkey_1": (combo_monkey_1, 0.03), "combo_monkey_2": (combo_monkey_2, 0.04),
    "combo_monkey_3": (combo_monkey_3, 0.08),
    "combo_crane_1": (combo_crane_1, 0.04), "combo_crane_3": (combo_crane_3, 0.08),
    "combo_kangaroo_1": (combo_kangaroo_1, 0.03), "combo_kangaroo_3": (combo_kangaroo_3, 0.08),
    "combo_rabbit_1": (combo_rabbit_1, 0.04), "combo_rabbit_3": (combo_rabbit_3, 0.08),
    "combo_mouse_1": (combo_mouse_1, 0.03), "combo_mouse_3": (combo_mouse_3, 0.06),
    "combo_frog_1": (combo_frog_1, 0.03), "combo_frog_2": (combo_frog_2, 0.03), "combo_frog_3": (combo_frog_3, 0.06),
    "combo_duck_1": (combo_duck_1, 0.04), "combo_duck_2": (combo_duck_2, 0.04), "combo_duck_3": (combo_duck_3, 0.08),
}


# --- Halfway charge projectile casts -------------------------------------------
# A confirmed halfway Swing release fires the Fighter's projectile and plays its
# cast cue once. Every cue is built the same way, Hadouken-style, so they read as
# one family: a release transient in the first few milliseconds (the shared palm
# thrust, `_cast_punch`, under the element's own crack), the element's body as
# the shot leaves (a band that falls in pitch as it flies away), then a short
# tail that is 30 dB down by about 0.3 s, leaving room for the hit or Parry.
# Pitched parts sit on D minor pentatonic.

CAST_PUNCH_HZ = 140.0  # where the shared palm-thrust thump settles (each Fighter shifts it)


def _cast_punch(rng: np.random.Generator, freq: float = CAST_PUNCH_HZ, tc: float = 0.022) -> np.ndarray:
    """The palm thrusting the shot out: a short chest 'thoom' that drops from
    1.8x to `freq`, and a crisp click on the very front."""
    out = silence(0.16)
    place(out, body_thump(freq * 1.8, freq, 0.16, tc), 0.0, 1.0)
    place(out, _norm(click(rng, 0.006, 1500.0, 9000.0)), 0.0, 0.7)
    return out


def _recede(rng: np.random.Generator, duration: float, f_start: float, f_end: float, q: float = 1.6,
            attack: float = 0.01, tc: float = 0.07) -> np.ndarray:
    """The shot leaving: noise through a band that falls from f_start to f_end
    and fades, like something flying away from you (a quick 'fwoom')."""
    t = times(duration)
    centre = f_end + (f_start - f_end) * np.exp(-t / (duration * 0.3))
    return _norm(svf_bandpass(noise(rng, len(t)), centre, q) * attack_decay(t, attack, tc))


def _end_fade(x: np.ndarray, length: float = 0.008) -> np.ndarray:
    """Close a layer with a short raised-cosine fade, so a layer that is cut
    off before it has died away does not tick."""
    return fade(x, 0.0, length)


def _bubble(freq: float, duration: float = 0.05, rise: float = 1.8, tc: float = 0.012) -> np.ndarray:
    """A water 'plip': a bubble's ringing note gliding up as it closes."""
    t = times(duration)
    return _end_fade(osc(sweep(freq, freq * rise, len(t)), len(t)) * attack_decay(t, 0.001, tc))


def _ping(freq: float, partials: list[tuple[float, float, float]], duration: float, tc: float) -> np.ndarray:
    """A struck piece of metal: inharmonic partials (ratio, level, decay scale)
    over `freq`, each dying at tc * decay scale."""
    t = times(duration)
    out = np.zeros_like(t)
    for ratio, level, tc_mult in partials:
        out += level * osc(freq * ratio, len(t), ratio) * decay(t, tc * tc_mult)
    return _end_fade(_norm(out * np.clip(t / 0.0005, 0, 1)))


ANVIL_MODES = [(1.0, 1.0, 1.0), (2.32, 0.75, 0.75), (3.87, 0.55, 0.55), (5.12, 0.35, 0.4), (6.9, 0.2, 0.3)]
RING_BELL_MODES = [(1.0, 1.0, 1.0), (2.0, 0.35, 0.6), (2.42, 0.45, 0.5), (3.0, 0.25, 0.4), (4.17, 0.18, 0.25)]


def _bend(x: np.ndarray, ratio: np.ndarray) -> np.ndarray:
    """Re-read `x` at a per-sample speed `ratio` (1 = unchanged), bending its pitch."""
    idx = np.cumsum(ratio[: len(x)])
    idx = idx[idx < len(x) - 1]
    out = np.zeros(len(x))
    out[: len(idx)] = np.interp(idx, np.arange(len(x)), x)
    return out


def _sprinkle(rng: np.random.Generator, dest: np.ndarray, start: float, end: float, count: int,
              grain: Callable[[], np.ndarray], gain: float, fall_tc: float) -> None:
    """Scatter `count` small grains (embers, sparks, raindrops) between start and
    end seconds, fading with time constant fall_tc."""
    for at in np.sort(rng.uniform(start, end, count)):
        place(dest, grain(), at, gain * np.exp(-(at - start) / fall_tc) * rng.uniform(0.5, 1.0))


def projectile_panda(rng: np.random.Generator) -> np.ndarray:
    """Bamboo Gale: a hollow bamboo-tube 'PONK' on A4 (odd harmonics, like a
    struck stem), then a swirling gust that whirls (its band circles at 11 Hz)
    as it falls away from 2.6 kHz, with a flurry of leaves in it."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 150.0), 0.0, 0.4)
    t = times(0.3)
    f = pitch("A4") * (1 + 0.03 * np.exp(-t / 0.01))
    tube = osc(f, len(t)) + 0.4 * osc(3 * f, len(t)) * decay(t, 0.02) + 0.18 * osc(5 * f, len(t)) * decay(t, 0.01)
    place(out, _end_fade(tube * attack_decay(t, 0.001, 0.035)), 0.0, 1.0)
    place(out, _slap(rng, 0.03, 1200, 5000, 0.004), 0.0, 0.55)
    tg = times(0.33)
    base = 650 + 1950 * np.exp(-tg / 0.09)
    whirl = svf_bandpass(noise(rng, len(tg)), base * (1 + 0.35 * np.sin(2 * np.pi * 11 * tg)), 2.6)
    place(out, _norm(whirl * attack_decay(tg, 0.012, 0.085)), 0.01, 0.8)
    leaves = fft_band(noise(rng, len(tg)), 2500, 8000) * _rough(rng, len(tg), 250.0) * swell(tg, 0.07, 1.2, 0.07)
    place(out, _norm(leaves), 0.02, 0.35)
    return out


def projectile_bear(rng: np.random.Generator) -> np.ndarray:
    """River Breaker: a hard slap on the water and a deep cartoon 'BLOOP' as
    the salmon dives in, a dark churning surge rushing off (falling 1.2 kHz to
    350 Hz) full of gurgling bubbles 'blub-blub', a brief spray, and three
    bigger bubbles rising behind it."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 115.0, 0.025), 0.0, 0.45)
    place(out, _slap(rng, 0.06, 300, 3500, 0.009), 0.0, 1.0)
    place(out, _bubble(210.0, 0.11, rise=2.6, tc=0.028), 0.004, 0.75)
    ts = times(0.32)
    surge = svf_bandpass(noise(rng, len(ts)), 350 + 850 * np.exp(-ts / 0.08), 1.1)
    surge *= (0.45 + 0.55 * _rough(rng, len(ts), 28.0)) * swell(ts, 0.035, 1.3, 0.085)
    place(out, _norm(surge), 0.006, 0.6)
    _sprinkle(rng, out, 0.02, 0.17, 12, lambda: _bubble(rng.uniform(320, 900), 0.04, 1.7, 0.01), 0.5, 0.12)
    spray = fft_band(noise(rng, len(ts)), 3000, 10000) * attack_decay(ts, 0.003, 0.015)
    place(out, _norm(spray), 0.004, 0.3)
    for at, f0, gain in [(0.13, 520.0, 0.4), (0.18, 760.0, 0.3), (0.225, 640.0, 0.22)]:
        place(out, _bubble(f0, 0.05, 1.9, 0.011), at, gain)
    return out


def projectile_rhino(rng: np.random.Generator) -> np.ndarray:
    """Forge Bolt: hammer on anvil, a bright 'TANG' on G5 (inharmonic anvil
    modes up to 5 kHz) over an iron 'chunk', then the bolt roars off with a
    hiss of hot steel and a shower of sparks tinking away."""
    out = silence(0.34)
    place(out, _cast_punch(rng, 105.0), 0.0, 0.4)
    place(out, _ping(pitch("G5"), ANVIL_MODES, 0.34, 0.075), 0.0, 1.0)
    place(out, _slap(rng, 0.02, 2000, 10000, 0.002), 0.0, 0.8)
    place(out, body_thump(260.0, 120.0, 0.08, 0.018), 0.0, 0.35)
    place(out, _recede(rng, 0.28, 1100.0, 260.0, q=3.0, attack=0.015, tc=0.07), 0.01, 0.5)
    th = times(0.26)
    hiss = fft_band(noise(rng, len(th)), 3500, 11000) * _rough(rng, len(th), 400.0) * attack_decay(th, 0.008, 0.06)
    place(out, _norm(hiss), 0.012, 0.3)
    _sprinkle(rng, out, 0.03, 0.22, 11, lambda: _ping(rng.uniform(4500, 8000), [(1.0, 1.0, 1.0)], 0.02, 0.003),
              0.22, 0.12)
    return saturate(out, 1.4)


def projectile_elephant(rng: np.random.Generator) -> np.ndarray:
    """Rain Squall: a lightning strike on the release, 'kr-r-rack' (four
    broadband snaps in 40 ms and a falling 6 kHz 'tzk' zap), thunder rolling under it, a squall gust blowing
    off, and a patter of raindrops."""
    out = silence(0.40)
    place(out, _cast_punch(rng, 90.0, 0.03), 0.0, 0.5)
    for at, gain in [(0.0, 1.3), (0.011, 0.8), (0.023, 0.9), (0.038, 0.55)]:
        place(out, _slap(rng, 0.025, 600, 12000, 0.0025), at, gain)
    tz = times(0.035)
    place(out, osc(sweep(6000, 700, len(tz)), len(tz)) * decay(tz, 0.008), 0.0, 0.5)
    tt = times(0.36)
    thunder = fft_band(noise(rng, len(tt)), 60, 650) * _rough(rng, len(tt), 32.0) * attack_decay(tt, 0.015, 0.09)
    place(out, _norm(thunder), 0.004, 0.6)
    place(out, _recede(rng, 0.32, 2400.0, 700.0, q=1.2, attack=0.02, tc=0.08), 0.01, 0.5)

    def drop() -> np.ndarray:
        d = _bubble(rng.uniform(1800, 4200), 0.025, 1.4, 0.004)
        place(d, _norm(click(rng, 0.003, 3000, 10000)), 0.0, 0.5)
        return d

    _sprinkle(rng, out, 0.04, 0.33, 22, drop, 0.35, 0.18)
    return out


def projectile_tiger(rng: np.random.Generator) -> np.ndarray:
    """Ember Slash: three claw rakes 22 ms apart (bright 'shrk's falling from
    7.5 kHz, like the three claws of the shot), igniting into a flame 'FWOOMP'
    that flares up and sags, then fire-crackle embers popping."""
    out = silence(0.38)
    place(out, _cast_punch(rng, 130.0), 0.0, 0.4)
    for k in range(3):
        tr = times(0.06)
        centre = sweep(7500 - 900 * k, 2400 - 300 * k, len(tr))
        rake = svf_bandpass(noise(rng, len(tr)), centre, 3.0) * _rough(rng, len(tr), 900.0)
        place(out, _norm(rake * attack_decay(tr, 0.001, 0.014)), 0.022 * k, 1.0 - 0.15 * k)
    tf = times(0.34)
    centre = 280 + 750 * np.sin(np.pi * np.clip(tf / 0.16, 0, 1)) * np.exp(-tf / 0.12) + 120
    flame = svf_bandpass(noise(rng, len(tf)), centre, 0.9) * (0.45 + 0.55 * _rough(rng, len(tf), 55.0))
    place(out, saturate(flame * swell(tf, 0.05, 1.3, 0.09), 1.6), 0.02, 0.5)
    _sprinkle(rng, out, 0.07, 0.33, 18, lambda: _slap(rng, 0.012, 900, 6000, rng.uniform(0.0008, 0.002)),
              0.42, 0.16)
    return out


def projectile_monkey(rng: np.random.Generator) -> np.ndarray:
    """Golden Nimbus: the staff's dry 'tok' on C6, a soft cloud 'POOF', and
    the cloud zipping off on a dizi slide whistle up D5 -> D6 ('fwee-OOP'),
    trailing a golden tinkle of A6 C7 D7."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 170.0), 0.0, 0.35)
    place(out, wood_tok(pitch("C6"), 0.08, 0.012), 0.0, 1.0)
    place(out, _norm(click(rng, 0.004, 2000, 9000)), 0.0, 0.6)
    tp = times(0.1)
    place(out, _norm(fft_band(noise(rng, len(tp)), 250, 2500) * attack_decay(tp, 0.003, 0.025)), 0.006, 0.6)
    tw = times(0.2)
    f = pitch("D5") * 2 ** np.clip((tw - 0.015) / 0.11, 0, 1) ** 0.7
    whistle = dizi(f * (1 + 0.006 * np.sin(2 * np.pi * 9 * tw)), 0.2, rng, buzz=0.18)
    place(out, _norm(whistle * attack_decay(tw, 0.012, 0.07)), 0.02, 0.5)
    for at, note in [(0.15, "A6"), (0.185, "C7"), (0.215, "D7")]:
        place(out, _end_fade(_chime(pitch(note), 0.36 - at, 0.035)), at, 0.32)
    return out


def projectile_crane(rng: np.random.Generator) -> np.ndarray:
    """Lotus Fan: the silk fan snapping open, its bamboo ribs clattering
    'trrk' into a sharp silk 'fwap', a guzheng 'ting' bent up G5 -> A5 the way
    the left hand presses the string, and a smooth silken sweep of air."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 190.0, 0.018), 0.0, 0.3)
    for k in range(6):
        rib = wood_tok(rng.uniform(2600, 3600), 0.02, 0.002)
        place(rib, _norm(click(rng, 0.002, 3000, 10000)), 0.0, 0.6)
        place(out, rib, 0.003 * k * (1 + 0.15 * k), 0.4 + 0.12 * k)
    place(out, _slap(rng, 0.03, 900, 7000, 0.005), 0.016, 1.1)
    tg = times(0.4)
    ting = guzheng(pitch("G5"), 0.4, rng, tau=0.13, vibrato_cents=0.0)
    ratio = 1 + (2 ** (2 / 12) - 1) * np.clip((tg - 0.03) / 0.06, 0, 1) ** 0.6
    place(out, _norm(_bend(ting, ratio)[: len(times(0.344))]), 0.016, 0.65)
    silk = _recede(rng, 0.3, 4800.0, 1400.0, q=1.1, attack=0.02, tc=0.07)
    place(out, silk * (0.8 + 0.2 * np.sin(2 * np.pi * 30 * times(0.3))), 0.02, 0.45)
    return out


def projectile_kangaroo(rng: np.random.Generator) -> np.ndarray:
    """Red Dust Jab: a leather glove 'PAP!' (a hard slap with a hollow 380 Hz
    pop and a body thump), a quick jab 'fwip' flying off, a gritty puff of dust
    and a little boxing-ring bell 'ding' on D6."""
    out = silence(0.32)
    place(out, _cast_punch(rng, 125.0), 0.0, 0.35)
    place(out, _slap(rng, 0.05, 400, 4500, 0.007), 0.0, 1.2)
    tl = times(0.08)
    place(out, osc(380 * (1 + 0.2 * np.exp(-tl / 0.006)), len(tl)) * attack_decay(tl, 0.0008, 0.016), 0.0, 0.75)
    place(out, body_thump(250.0, 95.0, 0.14, 0.03), 0.0, 0.35)
    place(out, _recede(rng, 0.15, 3400.0, 900.0, q=2.0, attack=0.006, tc=0.035), 0.012, 0.6)
    td = times(0.24)
    dust = fft_band(noise(rng, len(td)), 500, 3500) * _rough(rng, len(td), 700.0) * swell(td, 0.05, 1.2, 0.06)
    place(out, _norm(dust), 0.035, 0.55)
    place(out, _ping(pitch("D6"), RING_BELL_MODES, 0.28, 0.1), 0.04, 0.32)
    return out


def projectile_rabbit(rng: np.random.Generator) -> np.ndarray:
    """Neon Riff: one hard D3 power-chord 'CHUNK' choked at 70 ms (palm mute),
    and a pinch-harmonic squeal on A6 that widens its vibrato and dives a tone
    as the riff flies off, all through the jade guitar's amp."""
    t = times(0.34)
    gtr = silence(0.34)
    chord = power_chord("D3", 0.34, rng) * np.exp(-np.maximum(t - 0.05, 0) / 0.018)
    place(gtr, chord, 0.0, 1.0)
    ts = times(0.3)
    depth = 0.02 * np.clip(ts / 0.12, 0, 1)
    f = pitch("A6") * (1 + depth * np.sin(2 * np.pi * 7 * ts)) * 2 ** (-2 / 12 * np.clip((ts - 0.14) / 0.1, 0, 1))
    squeal = osc(f, len(ts)) + 0.5 * osc(2 * f, len(ts)) + 0.25 * osc(3 * f, len(ts))
    place(gtr, squeal * attack_decay(ts, 0.006, 0.08), 0.03, 0.15)
    out = amp(gtr, 3.5, rng)
    place(out, _norm(click(rng, 0.005, 1500, 7000)), 0.0, 0.9 * np.max(np.abs(out)))
    place(out, _cast_punch(rng, 110.0), 0.0, 0.3 * np.max(np.abs(out)))
    return out


def projectile_mouse(rng: np.random.Generator) -> np.ndarray:
    """Saffron Spark: a tiny high spark crack, a buzzing arc 'BZZT' (noise
    gated at about 120 Hz, jittered), a falling electric 'tzew' from A7 to D6,
    and a few stray sparks crackling."""
    out = silence(0.24)
    place(out, _cast_punch(rng, 220.0, 0.015), 0.0, 0.3)
    place(out, _slap(rng, 0.015, 3000, 12000, 0.0015), 0.0, 1.1)
    ta = times(0.09)
    hum = 120 + 7.5 * rng.standard_normal(len(ta))  # Hz, jittered like a real arc
    gate = (np.sin(2 * np.pi * np.cumsum(hum) / SR) > 0.3).astype(float)
    arc = fft_band(noise(rng, len(ta)) * gate, 1500, 8000) * attack_decay(ta, 0.002, 0.035)
    place(out, _norm(arc), 0.002, 0.7)
    tz = times(0.236)
    f = pitch("D6") + (pitch("D7") - pitch("D6")) * np.exp(-tz / 0.035)
    phase = 2 * np.pi * np.cumsum(f) / SR
    zap = np.sin(phase + 2.5 * np.exp(-tz / 0.04) * np.sin(phase * 1.5)) * attack_decay(tz, 0.002, 0.045)
    place(out, zap, 0.004, 0.75)
    _sprinkle(rng, out, 0.05, 0.18, 7, lambda: _slap(rng, 0.006, 4000, 12000, 0.0008), 0.35, 0.08)
    return out


def projectile_frog(rng: np.random.Generator) -> np.ndarray:
    """Lily Skipper: the paddle's ping-pong 'POK' sends the lily pad off,
    and it skips across the water four times, quicker and quicker, each a wet
    pat and a rising plip up the scale (G5 A5 C6 D6)."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 160.0, 0.02), 0.0, 0.35)
    place(out, _norm(click(rng, 0.004, 1800, 10000)), 0.0, 0.8)
    place(out, _pingpong_ball(pitch("D7"), pitch("D6"), 0.09, 0.012), 0.0, 1.0)
    place(out, wood_tok(pitch("D5"), 0.08, 0.012), 0.0, 0.35)
    for at, note, gain in [(0.085, "G5", 0.6), (0.155, "A5", 0.46), (0.21, "C6", 0.34), (0.25, "D6", 0.24)]:
        place(out, _slap(rng, 0.03, 600, 4500, 0.004), at, gain * 0.6)
        place(out, _bubble(pitch(note), 0.06, 1.5, 0.016), at + 0.002, gain)
    ts = times(0.1)
    place(out, _norm(fft_band(noise(rng, len(ts)), 2500, 9000) * attack_decay(ts, 0.003, 0.025)), 0.087, 0.2)
    return out


def projectile_duck(rng: np.random.Generator) -> np.ndarray:
    """Paper Gale: an opera bangu 'TAK!' and the oiled-paper umbrella popping
    taut ('FWUMP', with a crackle of paper), then a gale of flapping paper,
    'brrrrp', its flap slowing from 34 to 20 Hz as it flies off."""
    out = silence(0.34)
    place(out, _cast_punch(rng, 150.0), 0.0, 0.3)
    place(out, _norm(bangu(rng)), 0.0, 1.0)
    place(out, wood_tok(pitch("C5"), 0.08, 0.014), 0.0, 0.35)
    tp = times(0.12)
    pop = osc(240 * (1 - 0.3 * (1 - np.exp(-tp / 0.02))), len(tp)) * attack_decay(tp, 0.002, 0.025)
    place(out, pop, 0.008, 0.35)
    crackle = fft_band(noise(rng, len(tp)) * (rng.random(len(tp)) < 0.06), 2000, 8000) * decay(tp, 0.03)
    place(out, _norm(crackle), 0.008, 0.45)
    tf = times(0.3)
    flap_rate = 20 + 14 * np.exp(-tf / 0.12)
    flap = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(flap_rate) / SR))
    paper = _recede(rng, 0.3, 3800.0, 1200.0, q=1.3, attack=0.015, tc=0.075)
    place(out, paper * (0.35 + 0.65 * fft_band(flap, high=400.0)), 0.025, 0.85)
    return out


# --- Registry, rendering, analysis -------------------------------------------------

# name -> (function, fade_out seconds)
def title_claw(rng: np.random.Generator) -> np.ndarray:
    """The title's claw slash: four quick paper-and-ink tears 70 ms apart
    (CLAW_TIMES, in step with the slashes on screen, TitleScreen), each a
    bright 'shrrk' of band-passed noise falling from a high sheen, roughened
    with paper-fibre crackle and panned along its slash from left to right;
    then at 0.32 s, as the logo bursts through, a deep taiko and an opera gong
    on D3 under a short cymbal splash, ringing out."""
    total = 2.2
    left = silence(total)
    right = silence(total)
    for i, at in enumerate(CLAW_TIMES):
        tt = times(0.16)
        centre = sweep(9500.0 - 600 * i, 2200.0, len(tt))
        tear = fft_band(svf_bandpass(noise(rng, len(tt)), centre, q=2.6), 900, 15000)
        grain = (rng.random(len(tt)) < 0.04).astype(float) * rng.uniform(-1, 1, len(tt))
        tear = (tear + 0.5 * fft_band(grain, 1500, 12000)) * attack_decay(tt, 0.004, 0.045)
        tear = saturate(tear * 2.0, 1.6) * 0.6
        # The tear travels from upper left to lower right: pan it across.
        k = np.linspace(-0.8, 0.8, len(tt))
        place(left, tear * np.sqrt(0.5 * (1 - k)), at, 1.0)
        place(right, tear * np.sqrt(0.5 * (1 + k)), at, 1.0)
    boom = silence(total)
    place(boom, taiko(rng, 52.0, 1.2, 0.32), 0.0, 1.1)
    place(boom, click(rng, 0.006, 500, 4000), 0.0, 0.5)
    g = opera_gong(pitch("D3"), total - 0.32, glide_from=1.06, glide_tc=0.2, tc=0.7)
    g += 0.35 * opera_gong(pitch("A3"), total - 0.32, glide_from=1.04, glide_tc=0.2, tc=0.45)
    place(boom, saturate(g, 1.8) * 0.55, 0.004)
    place(boom, cymbal(rng, 0.9, 0.18) * 0.35, 0.002)
    place(left, boom, 0.32, 0.8)
    place(right, boom, 0.32, 0.8)
    return stereo(left, right)


CLAW_TIMES = (0.0, 0.07, 0.14, 0.21)  ## seconds each claw tear starts (TitleScreen.CLAW_TIMES)


EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "projectile_panda": (projectile_panda, 0.035),
    "projectile_bear": (projectile_bear, 0.035),
    "projectile_rhino": (projectile_rhino, 0.035),
    "projectile_elephant": (projectile_elephant, 0.035),
    "projectile_tiger": (projectile_tiger, 0.035),
    "projectile_monkey": (projectile_monkey, 0.035),
    "projectile_crane": (projectile_crane, 0.035),
    "projectile_kangaroo": (projectile_kangaroo, 0.035),
    "projectile_rabbit": (projectile_rabbit, 0.035),
    "projectile_mouse": (projectile_mouse, 0.035),
    "projectile_frog": (projectile_frog, 0.035),
    "projectile_duck": (projectile_duck, 0.035),
    "swing_charge": (swing_charge, 0.0),  # loop: no fades, seamless by construction
    "swing_release": (swing_release, 0.03),
    "hit_1": (hit_1, 0.05),
    "hit_2": (hit_2, 0.05),
    "hit_3": (hit_3, 0.05),
    "hit_full": (hit_full, 0.08),
    "brace": (brace, 0.06),
    "dodge": (dodge, 0.04),
    "flash_cut": (flash_cut, 0.06),
    "recovery": (recovery, 0.05),
    "slice": (slice_hit, 0.05),
    "title_claw": (title_claw, 0.3),
    "knockback": (knockback, 0.05),
    "ring_out": (ring_out, 0.15),
    "edge_crumble": (edge_crumble, 0.15),
    "parry": (parry, 0.08),
    "parry_miss": (parry_miss, 0.04),
    "signature": (signature, 0.06),
    "signature_ready": (signature_ready, 0.05),
    "impact_thud": (impact_thud, 0.1),
    "round_start": (round_start, 0.3),
    "sudden_death": (sudden_death, 0.35),
    "round_win": (round_win, 0.3),
    "match_win": (match_win, 0.4),
    "draw": (draw, 0.25),
    "twist": (twist, 0.3),
    "twist_peach": (twist_peach, 0.35),
    "twist_coconuts": (twist_coconuts, 0.15),
    "twist_quake": (twist_quake, 0.3),
    "twist_gong": (twist_gong, 0.4),
    "ui_click": (ui_click, 0.02),
    "ui_join": (ui_join, 0.1),
    "ice_crack": (ice_crack, 0.1),
    "splash": (splash, 0.15),
    "tile_smash": (tile_smash, 0.08),
    "lava_burst": (lava_burst, 0.25),
    "intro_rush": (intro_rush, 0.3),
    "intro_rush_short": (intro_rush_short, 0.25),
    "prop_awaken": (prop_awaken, 0.2),
    "smash_whistle": (smash_whistle, 0.1),
    "smash_twinkle": (smash_twinkle, 0.2),
    "smash_splat": (smash_splat, 0.15),
    "smash_squeak": (smash_squeak, 0.1),
    "rabbit_riff": (rabbit_riff, 0.15),
    "cheese_splat": (cheese_splat, 0.08),
    "cheese_squelch": (cheese_squelch, 0.05),
    "pingpong_pok": (pingpong_pok, 0.06),
    "umbrella_whack": (umbrella_whack, 0.08),
}
EFFECTS.update(COMBO_EFFECTS)
for _i in range(HIT_NOTE_COUNT):
    EFFECTS[f"hit_note_{_i}"] = ((lambda i: lambda rng: hit_note(i, rng))(_i), 0.15)
for _i in range(HIT_NOTE_COUNT):
    EFFECTS[f"hit_gliss_{_i}"] = ((lambda i: lambda rng: hit_gliss(i, rng))(_i), 0.2)
LOOPS = {"swing_charge"}


# The hit notes play one after another in a run, so they are matched by
# loudness instead of by peak: each is scaled to the same weighted RMS, then any
# pick transient over the ceiling is soft-limited. Peaks land at or a few dB
# under -1 dBFS, depending on how spiky the note's attack is.
LEVELLED_PREFIXES = ("hit_note_", "hit_gliss_", "projectile_")
LEVELLED_LOUDNESS_DB = -14.5    # weighted RMS over the first LOUDNESS_WINDOW
LOUDNESS_WINDOW = 0.3
LIMIT_KNEE = 0.55               # fraction of the ceiling where the soft limiter starts


def loudness_db(x: np.ndarray) -> float:
    """Rough perceived loudness: RMS after a gentle high-pass at 500 Hz (the ear
    hears low notes as quieter, like A-weighting) over the start of the sound."""
    head = x[: int(LOUDNESS_WINDOW * SR)]
    return float(20 * np.log10(np.sqrt(np.mean(fft_band(head, low=500.0, slope=1.0) ** 2)) + 1e-12))


def soft_limit(x: np.ndarray, ceiling: float, knee: float) -> np.ndarray:
    """Leave samples under knee*ceiling alone; bend everything above smoothly so
    nothing exceeds the ceiling."""
    th = knee * ceiling
    mag = np.abs(x)
    over = mag > th
    y = x.copy()
    y[over] = np.sign(x[over]) * (th + (ceiling - th) * np.tanh((mag[over] - th) / (ceiling - th)))
    return y


def render(name: str) -> np.ndarray:
    func, fade_out = EFFECTS[name]
    x = func(rng_for(name)).astype(float)
    x = x - x.mean(axis=0)  # no DC offset
    if name not in LOOPS:
        if x.ndim == 1:
            x = fade(x, 0.003, fade_out)
        else:
            x = np.stack([fade(x[:, c], 0.003, fade_out) for c in range(x.shape[1])], axis=1)
    ceiling = 10 ** (PEAK_DBFS / 20)
    if name.startswith(LEVELLED_PREFIXES):
        x *= 10 ** ((LEVELLED_LOUDNESS_DB - loudness_db(x)) / 20)
        return soft_limit(x, ceiling, LIMIT_KNEE)
    x *= ceiling / np.max(np.abs(x))
    return x


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        data = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float)
    return data.reshape(-1, ch)


def analyse(name: str, path: Path) -> dict:
    raw = read_wav(path)
    mono = raw.mean(axis=1) / 32768
    peak = np.max(np.abs(raw)) / 32768
    rms = np.sqrt(np.mean(mono ** 2))
    spec = np.abs(np.fft.rfft(mono))
    freqs = np.fft.rfftfreq(len(mono), 1 / SR)
    energy = spec ** 2
    band = energy[(freqs >= 1000) & (freqs <= 5000)].sum() / energy.sum()
    return {
        "name": name,
        "ch": raw.shape[1],
        "dur": len(raw) / SR,
        "loud": loudness_db(mono),
        "peak": 20 * np.log10(peak),
        "rms": 20 * np.log10(rms),
        "attack": np.argmax(np.abs(raw).max(axis=1)) / SR * 1000,
        "centroid": (freqs * spec).sum() / spec.sum(),
        "band": band * 100,
        "clip": int(np.sum(np.abs(raw) >= 32767)),
        "dc": mono.mean(),
        "start": int(np.abs(raw[0]).max()),
        "end": int(np.abs(raw[-1]).max()),
        # loop seam: percentile of the last->first jump among all sample steps
        "seam": float((np.abs(np.diff(raw, axis=0)).max(axis=1) < np.abs(raw[0] - raw[-1]).max()).mean() * 100),
    }


def estimate_f0(path: Path, start: float, end: float, low: float = 150.0, high: float = 1500.0) -> float:
    """Fundamental by harmonic product spectrum over [start, end] s, refined by
    parabolic interpolation on the plain spectrum."""
    mono = read_wav(path).mean(axis=1)[int(start * SR):int(end * SR)]
    n = 1 << 19
    spec = np.abs(np.fft.rfft(mono * np.hanning(len(mono)), n))
    freqs = np.fft.rfftfreq(n, 1 / SR)
    hps = spec.copy()
    for h in (2, 3, 4):
        hps[: len(spec) // h] *= spec[::h][: len(spec) // h]
    band = (freqs >= low) & (freqs <= high)
    i = int(np.flatnonzero(band)[np.argmax(hps[band])])
    a, b, c = np.log(spec[i - 1: i + 2] + 1e-12)
    return float(freqs[i] + (a - c) / (2 * (a - 2 * b + c)) * (freqs[1] - freqs[0]))


def pitch_report(names: list[str]) -> None:
    """Check each hit note (and the landing note of each glissando) sits on the scale."""
    rows = [n for n in names if n.startswith(("hit_note_", "hit_gliss_"))]
    if not rows:
        return
    print("\nhit-note pitch check (cents off the target; |c| < 15 passes)")
    print(f"{'file':<14}{'target':>7}{'want Hz':>9}{'got Hz':>9}{'cents':>7}  ok")
    for name in rows:
        index = int(name.rsplit("_", 1)[1])
        target = hit_note_name(index)
        want = pitch(target)
        if name.startswith("hit_note_"):
            got = estimate_f0(OUT_DIR / f"{name}.wav", 0.04, 0.45)
        else:  # after the landing, near the target only (the chord rings under it)
            got = estimate_f0(OUT_DIR / f"{name}.wav", 0.35, 0.9, want * 0.94, want * 1.06)
        cents = 1200 * np.log2(got / want)
        print(f"{name:<14}{target:>7}{want:>9.1f}{got:>9.1f}{cents:>7.1f}  {'yes' if abs(cents) < 15 else 'NO'}")


def main(argv: list[str]) -> int:
    if "--list" in argv:
        print("\n".join(EFFECTS))
        return 0
    names = argv or list(EFFECTS)
    unknown = [n for n in names if n not in EFFECTS]
    if unknown:
        print(f"unknown effect(s): {', '.join(unknown)}; try --list", file=sys.stderr)
        return 1
    rows = []
    for name in names:
        path = OUT_DIR / f"{name}.wav"
        write_wav(path, render(name))
        rows.append(analyse(name, path))
    print(f"{'file':<15}{'ch':>3}{'dur s':>7}{'peak':>7}{'rms':>7}{'atk ms':>8}{'centr Hz':>9}"
          f"{'1-5k %':>7}{'loud':>6}{'clip':>5}{'dc':>9}{'start':>6}{'end':>5}{'seam':>6}")
    print("(seam = percentile of the end->start jump among sample steps; under ~99 means no click when looped)")
    for r in rows:
        print(f"{r['name']:<15}{r['ch']:>3}{r['dur']:>7.3f}{r['peak']:>7.1f}{r['rms']:>7.1f}{r['attack']:>8.1f}"
              f"{r['centroid']:>9.0f}{r['band']:>7.0f}{r['loud']:>6.1f}{r['clip']:>5}{r['dc']:>9.1e}{r['start']:>6}{r['end']:>5}"
              f"{r['seam']:>6.0f}")
    pitch_report(names)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
