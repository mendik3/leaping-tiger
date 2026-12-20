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

# Effects renamed after they were rendered keep their first name's seed, so a
# re-render is still byte-identical to the committed file.
SEED_NAMES = {"unlock_sparkle": "unicorn_unlock", "ground_quake": "twist_quake",
              "golf_fu_rocket_boost": "golf_fu_firecracker_strip",
              "golf_fu_dunk_ball": "golf_fu_splash_ball", "golf_fu_dunk_void": "golf_fu_splash_void",
              "golf_fu_dunk_return": "golf_fu_splash_return",
              "golf_fu_teleport_in": "golf_fu_lantern_in", "golf_fu_teleport_out": "golf_fu_lantern_out"}


def rng_for(name: str) -> np.random.Generator:
    """A fixed random stream per effect, so renders are reproducible."""
    return np.random.default_rng(zlib.crc32(SEED_NAMES.get(name, name).encode()))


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


def ground_quake(rng: np.random.Generator) -> np.ndarray:
    """The ground quaking: a deep sub rumble swelling and shuddering (D1/D2 under
    shaken low noise), stone cracks thickening as it grows, a big crack and a
    taiko boom at the peak, then it settles. Short and low, so the Round still
    reads. Once the Earthquake Twist's stinger (twist_quake); the Bosses' slams
    and rumbles (the boar's Ground Pound, the octopus, the AI's firewall) use it."""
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


# --- Princess Sparkle (the unicorn) ----------------------------------------------
# Her horn is her club, so her hits are a pearl horn's glassy "tink" instead of
# wood; everything she does glitters (high pentatonic chimes, sparkle dust).
# Pitched parts sit on D minor pentatonic. Her neighs and cries are the voice
# set's (`make_voice.py`); these are only the move sounds.

PEARL_MODES = [(1.0, 1.0, 1.0), (2.01, 0.45, 0.6), (3.98, 0.22, 0.35), (5.43, 0.12, 0.2)]  # glassy, near-harmonic
BEAM_LOOP_SECONDS = 2.0  # the Horn Beam loop; every rate in it is a whole number of cycles in this
BEAM_GRID_HZ = 1.0 / BEAM_LOOP_SECONDS  # loop-safe frequencies are multiples of this
BEAM_ROOT = "D4"  # the beam's buzzing core
BEAM_CHORD = ["A5", "C6", "D6", "F6", "G6", "A6", "C7", "D7"]  # the rainbow: one band per note (0.9-2.3 kHz)
BEAM_ROLL_HZ = 1.0  # how often the rainbow's brightness rolls up the chord
BEAM_FLUTTER_HZ = 12.0  # the beam's fast energy flutter
BEAM_TWINKLES = 16  # chime sparkles per loop
UNLOCK_BEAT = 0.24  # s per beat of the Tiger call in the unlock fanfare


def _loop_hz(freq: float) -> float:
    """The nearest frequency with a whole number of cycles in the beam loop."""
    return round(freq / BEAM_GRID_HZ) * BEAM_GRID_HZ


def _zero_start(x: np.ndarray, search: float = 0.05) -> np.ndarray:
    """Rotate a seamless loop (a little further, within `search` seconds) to
    its nearest-to-zero sign change, so starting it from silence does not tick."""
    head = x[: int(search * SR)]
    cross = np.flatnonzero(np.sign(head[:-1]) != np.sign(head[1:]))
    if len(cross) == 0:
        return x
    i = int(cross[np.argmin(np.abs(head[cross]) + np.abs(head[cross + 1]))])
    i += int(np.abs(x[i + 1]) < np.abs(x[i]))
    return np.roll(x, -i)


def _pearl(freq: float, duration: float = 0.25, tc: float = 0.06) -> np.ndarray:
    """The pearl horn struck: a bright glassy 'tink' (near-harmonic partials,
    like a crystal glass), peak 1."""
    return _ping(freq, PEARL_MODES, duration, tc)


def _twinkle(rng: np.random.Generator, low: str = "A6", high: str = "D8", tc: float = 0.05) -> np.ndarray:
    """One sparkle: a tiny chime on a random high pentatonic note."""
    return _end_fade(vx.chime(float(rng.choice(pentatonic_run(low, high))), 0.18, tc))


def _sparkle_dust(rng: np.random.Generator, duration: float, tc: float) -> np.ndarray:
    """Glittering air: very high grainy noise fading with `tc`, peak 1."""
    t = times(duration)
    dust = fft_band(noise(rng, len(t)), 6000, 15000) * _rough(rng, len(t), 300.0)
    return _norm(dust * attack_decay(t, 0.002, tc))


def _horn_poke(rng: np.random.Generator, total: float, note: str, under: str) -> np.ndarray:
    """A quick horn thrust: a short forward swish, then the pearl tip's 'tink'
    on `note` with `under` an octave-ish below, a click and two twinkles."""
    out = silence(total)
    place(out, _swish(rng, 0.06, 1800.0, 6000.0, q=2.5, peak_at=0.7), 0.0, 0.45)
    tip = 0.03
    place(out, _norm(click(rng, 0.004, 2500, 10000)), tip, 0.55)
    place(out, _pearl(pitch(note), total - tip, 0.045), tip, 1.0)
    place(out, _pearl(pitch(under), total - tip, 0.035), tip, 0.4)
    place(out, _sparkle_dust(rng, 0.1, 0.03), tip, 0.18)
    for at in (0.06, 0.09):
        place(out, _twinkle(rng, "D7", "D8", 0.025), tip + at - 0.03, 0.18)
    return _lift(out)


def combo_unicorn_1(rng: np.random.Generator) -> np.ndarray:
    """Princess Sparkle's horn poke (hit 1): a short thrust swish and the pearl
    tip's glassy 'tink' on A6 (D6 under it), with a pinch of sparkle."""
    return _horn_poke(rng, 0.17, "A6", "D6")


def combo_unicorn_2(rng: np.random.Generator) -> np.ndarray:
    """Her second poke (hit 2), a step up: the 'tink' on C7 over F6, so the two
    pokes climb like a diva clearing her throat."""
    return _horn_poke(rng, 0.18, "C7", "F6")


def combo_unicorn_3(rng: np.random.Generator) -> np.ndarray:
    """The dash-through finisher (hit 3): a quick rush in, the horn's impact
    at COMBO_LEAD (a glassy TING on D6/A6, a slap and a body thump), a bright
    whoosh rushing past that turns duller as she comes out behind, a sparkle
    trail of chimes up D6 -> D7, and two dainty hoof clip-clops as she lands."""
    total = 0.55
    out = silence(total)
    hit = COMBO_LEAD
    place(out, _swish(rng, hit + 0.01, 1200.0, 4500.0, q=2.0, peak_at=0.9), 0.0, 0.4)
    place(out, body_thump(260.0, 120.0, 0.14, 0.03), hit, 0.75)
    place(out, _slap(rng, 0.03, 900, 6000, 0.006), hit, 0.6)
    place(out, _pearl(pitch("D6"), 0.4, 0.09), hit, 0.8)
    place(out, _pearl(pitch("A6"), 0.35, 0.07), hit + 0.002, 0.6)
    tw = times(0.34)
    centre = np.interp(tw, [0.0, 0.04, 0.34], [3000.0, 6000.0, 1300.0])  # bright as she passes, dull behind
    past = svf_bandpass(noise(rng, len(tw)), centre, 2.2) * swell(tw, 0.04, 1.2, 0.08)
    place(out, _norm(past), hit + 0.01, 0.55)
    for i, f in enumerate(pentatonic_run("D6", "D7")):
        place(out, _end_fade(vx.chime(f, 0.2, 0.05)), hit + 0.04 + i * 0.03, 0.22)
    place(out, _sparkle_dust(rng, 0.3, 0.09), hit + 0.02, 0.2)
    for at, note in [(0.36, "G5"), (0.42, "D5")]:  # clip-clop: hooves landing behind them
        place(out, wood_tok(pitch(note), 0.07, 0.012), at, 0.4)
        place(out, _norm(click(rng, 0.003, 2000, 7000)), at, 0.2)
    return out


def projectile_unicorn(rng: np.random.Generator) -> np.ndarray:
    """Pink crystal heart cast: the palm-thrust 'thoom', a crystal 'TING' on D6
    with A6 (the heart forming), a cute 'ba-dum' heartbeat, then the heart
    whooshing off (a band falling 5 kHz -> 1.6 kHz) trailing sparkles."""
    out = silence(0.36)
    place(out, _cast_punch(rng, 170.0), 0.0, 0.35)
    place(out, _pearl(pitch("D6"), 0.3, 0.05), 0.0, 1.0)
    place(out, _pearl(pitch("A6"), 0.3, 0.04), 0.004, 0.55)
    for at, gain in [(0.0, 0.35), (0.085, 0.25)]:  # ba-dum
        place(out, body_thump(230.0, 150.0, 0.07, 0.014), at, gain)
    place(out, _recede(rng, 0.3, 5000.0, 1600.0, q=1.8, attack=0.012, tc=0.07), 0.015, 0.7)
    _sprinkle(rng, out, 0.03, 0.2, 6, lambda: _twinkle(rng, "D7", "D8", 0.02), 0.3, 0.07)
    place(out, _sparkle_dust(rng, 0.25, 0.06), 0.015, 0.25)
    return out


def _heart_shatter(rng: np.random.Generator, shards: list[str], gap: float) -> np.ndarray:
    """The crystal heart bursting on a Fighter: a soft 'pomf', a glass crack,
    then shards tinkling on `shards` notes `gap` apart, in sparkle dust."""
    total = 0.45
    out = silence(total)
    place(out, body_thump(300.0, 140.0, 0.12, 0.025), 0.0, 0.6)
    place(out, _slap(rng, 0.04, 600, 4000, 0.01), 0.0, 0.55)
    place(out, _norm(click(rng, 0.005, 3000, 12000)), 0.0, 0.6)
    crack = fft_band(noise(rng, int(0.03 * SR)) * (rng.random(int(0.03 * SR)) < 0.15), 3000, 12000)
    place(out, _norm(crack) * decay(times(0.03), 0.008), 0.002, 0.5)
    for i, note in enumerate(shards):
        at = 0.006 + i * gap + rng.uniform(0, gap * 0.3)
        place(out, _pearl(pitch(note), 0.2, 0.035), at, 0.7 * 0.85 ** i)
    place(out, _sparkle_dust(rng, 0.4, 0.1), 0.005, 0.3)
    return out


def projectile_unicorn_hit_1(rng: np.random.Generator) -> np.ndarray:
    """The pink crystal heart bursts on a Fighter: 'pomf', a glass crack and
    shards tinkling down C7 A6 G6 F6 D6."""
    return _heart_shatter(rng, ["C7", "A6", "G6", "F6", "D6"], 0.035)


def projectile_unicorn_hit_2(rng: np.random.Generator) -> np.ndarray:
    """Second take: shards tumbling D7 G6 A6 D6 F6, a touch quicker."""
    return _heart_shatter(rng, ["D7", "G6", "A6", "D6", "F6"], 0.03)


def unicorn_beam_charge(rng: np.random.Generator) -> np.ndarray:
    """Horn Beam's Telegraph, as she rears up: an upward whoosh of her rearing,
    magic gathering in the horn (a glassy tone swelling D5 -> A5 with a
    quickening tremolo, breath rising 1.5 -> 6 kHz) and chimes climbing
    D6 F6 G6 A6 C7 D7 ever closer together, cresting at the end."""
    total = 0.55
    t = times(total)
    out = np.zeros_like(t)
    place(out, _swish(rng, 0.3, 500.0, 3000.0, q=1.8, peak_at=0.6), 0.0, 0.45)
    f = sweep(pitch("D5"), pitch("A5"), len(t))
    trem = 0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(sweep(6.0, 22.0, len(t))) / SR)
    glow = osc(f, len(t)) + 0.4 * osc(2 * f, len(t)) + 0.2 * osc(3 * f * 1.004, len(t))
    place(out, _norm(glow) * trem * swell(t, total * 0.97, 2.0, 0.2), 0.0, 0.55)
    breath = svf_bandpass(noise(rng, len(t)), sweep(1500.0, 6000.0, len(t)), 3.0)
    place(out, _norm(breath) * swell(t, total * 0.95, 2.5, 0.2), 0.0, 0.45)
    at = 0.08
    for i, f_note in enumerate(pentatonic_run("D6", "D7")):
        place(out, _end_fade(vx.chime(f_note, 0.25, 0.06)), at, 0.22 + 0.04 * i)
        at += 0.1 * 0.8 ** i
    place(out, _sparkle_dust(rng, total, 1.0) * swell(t, total * 0.95, 2.0, 0.2), 0.0, 0.2)
    return out


def unicorn_beam_fire(rng: np.random.Generator) -> np.ndarray:
    """Horn Beam ignites: a bright 'PSHAAA' of glitter (noise 1.5-12 kHz), a
    soft low push, and a crystal chord blooming on D5 A5 D6 F6, handing over
    to the beam loop."""
    total = 0.45
    t = times(total)
    out = np.zeros_like(t)
    place(out, _norm(fft_band(noise(rng, len(t)), 1200, 7000)) * attack_decay(t, 0.004, 0.07), 0.0, 0.55)
    place(out, body_thump(200.0, 90.0, 0.2, 0.05), 0.0, 0.5)
    for i, note in enumerate(["D5", "A5", "D6", "F6"]):
        place(out, _pearl(pitch(note), total, 0.15), 0.004 * i, 0.5)
    place(out, _sparkle_dust(rng, total, 0.12), 0.0, 0.3)
    return out


def unicorn_beam_loop(rng: np.random.Generator) -> np.ndarray:
    """The rainbow Horn Beam, a seamless 2 s loop: a soft buzzing core on D4
    with a twin 1 Hz above (a slow chorus), a rainbow chord A4 to D6 whose
    brightness rolls up the notes once a second, a 12 Hz energy flutter,
    glittering air and chime sparkles. Every rate is a whole number of cycles
    in the loop, the filters are circular and the sparkles wrap round, so it
    has no seam."""
    t = times(BEAM_LOOP_SECONDS)
    n = len(t)
    root = _loop_hz(pitch(BEAM_ROOT))
    core = np.zeros(n)
    for f0 in (root, root + 2 * BEAM_GRID_HZ):
        for k in range(1, 15):
            core += osc(k * f0, n, 0.7 * k) / k
    rainbow = np.zeros(n)
    for i, note in enumerate(BEAM_CHORD):
        f = _loop_hz(pitch(note))
        roll = 0.5 + 0.5 * np.sin(2 * np.pi * BEAM_ROLL_HZ * t - 2 * np.pi * i / len(BEAM_CHORD))
        band = osc(f, n, i) + 0.5 * osc(f + 3 * BEAM_GRID_HZ, n, 2 * i) + 0.15 * osc(2 * f, n, i)
        rainbow += band * roll ** 2
    flutter = 0.8 + 0.2 * np.sin(2 * np.pi * BEAM_FLUTTER_HZ * t)
    air = fft_band(noise(rng, n), 1500, 6000) * (0.7 + 0.3 * np.sin(2 * np.pi * 6 * BEAM_GRID_HZ * t))
    out = 0.45 * _norm(fft_band(core, 200.0)) + 0.6 * _norm(rainbow) * flutter + 0.2 * _norm(air)
    for at in rng.uniform(0, BEAM_LOOP_SECONDS, BEAM_TWINKLES):
        _place_wrapped(out, _twinkle(rng, "A6", "D8", 0.04), at, rng.uniform(0.08, 0.16))
    out = _loop_start(saturate(out, 1.3))
    return _zero_start(out)


def unlock_sparkle(rng: np.random.Generator) -> np.ndarray:
    """Princess Sparkle unlocked (fighter select): a glittering 'ting!' (D7 A6
    D6) and a guzheng glissando sweeping up D5 -> D7, then the Tiger call on
    crystal chimes (D6 F6 G6 A6 C7) climbing to a held D7 instead of falling
    back, under a diva choir 'aaah' (D5 F5 A5) and shimmering sparkles; stereo,
    with a big hall."""
    total = 2.8
    t = times(total)
    left, right = silence(total), silence(total)

    def put(x: np.ndarray, at: float, gain: float, position: float) -> None:
        lr = pan(x, position)
        place(left, lr[:, 0], at, gain)
        place(right, lr[:, 1], at, gain)

    for note, gain, position in [("D7", 0.5, 0.2), ("A6", 0.4, -0.2), ("D6", 0.35, 0.0)]:
        put(vx.chime(pitch(note), 1.2, 0.35), 0.0, gain, position)
    put(_sparkle_dust(rng, 0.6, 0.15), 0.0, 0.25, 0.4)
    for i, f in enumerate(pentatonic_run("D5", "D7")):
        put(guzheng(f, 1.2, rng, tau=0.4), 0.04 + i * 0.03, 0.3, -0.6 + i * 0.12)
    call = [("D6", 0.5), ("F6", 0.5), ("G6", 1.0), ("A6", 0.5), ("C7", 0.5), ("D7", 3.0)]
    at = 0.48
    for i, (note, beats) in enumerate(call):
        held = note == "D7"
        tone = _pearl(pitch(note), 1.6 if held else 0.5, 0.45 if held else 0.12)
        put(tone, at, 0.6 if held else 0.45, -0.3 + 0.12 * i)
        put(vx.chime(pitch(note) / 2, 1.0 if held else 0.4, 0.3 if held else 0.1), at, 0.25, 0.3 - 0.12 * i)
        at += beats * UNLOCK_BEAT
    land = 0.48 + 3.0 * UNLOCK_BEAT
    sing = np.clip((t - land + 0.25) / 0.35, 0, 1) ** 1.5 * np.clip((total - 0.1 - t) / 0.9, 0, 1)
    for note, gain, position in [("D5", 0.8, -0.35), ("F5", 0.65, 0.35), ("A5", 0.55, 0.0)]:
        voice = choir_voice(pitch(note), total, rng, rng.uniform(-6, 6)) * sing
        put(voice / (np.max(np.abs(voice)) + 1e-12), 0.0, 0.16 * gain, position)
    for _ in range(14):
        put(_twinkle(rng, "A6", "D8", 0.08), rng.uniform(land, total - 0.4), rng.uniform(0.08, 0.16),
            rng.uniform(-0.8, 0.8))
    shine = swell(t, land + 0.2, 1.5, 0.7)
    put(fft_band(noise(rng, len(t)), 7000, 15000) * shine, 0.0, 0.04, 0.0)
    return stereo_reverb(stereo(left, right), rng, 1.6, 0.45, 0.35, 7000.0)


UNICORN_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "combo_unicorn_1": (combo_unicorn_1, 0.03),
    "combo_unicorn_2": (combo_unicorn_2, 0.03),
    "combo_unicorn_3": (combo_unicorn_3, 0.08),
    "projectile_unicorn": (projectile_unicorn, 0.035),
    "projectile_unicorn_hit_1": (projectile_unicorn_hit_1, 0.06),
    "projectile_unicorn_hit_2": (projectile_unicorn_hit_2, 0.06),
    "unicorn_beam_charge": (unicorn_beam_charge, 0.03),
    "unicorn_beam_fire": (unicorn_beam_fire, 0.08),
    "unicorn_beam_loop": (unicorn_beam_loop, 0.0),  # loop: no fades, seamless by construction
    "unlock_sparkle": (unlock_sparkle, 0.4),
}
UNICORN_LOOPS = {"unicorn_beam_loop"}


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


# --- LAO-9000, the Giant AI (Boss Rush) ------------------------------------------
#
# A computer's voice, made cartoon: key clacks, UI beeps and chimes, alert
# dings, fans, a dial-up modem and a CRT. Every pitched beep and chime is on D
# minor pentatonic (E only as a passing note), so it sits with the music.

BEEP_MAX_HZ = 12000.0      # a beep's harmonics above this are dropped (no aliasing, never shrill)
MODEM_BAUD = 300.0         # symbols a second in the modem screech's FSK warble
MODEM_TONES = (1070.0, 1270.0, 2025.0, 2225.0)  # Bell 103 mark/space pairs: the real thing
AI_LOOP_SECONDS = 2.0      # length of the fan drone and the klaxon loops
TYPING_LOOP_SECONDS = 1.0  # length of the typing loop
TYPING_KEYS = 18           # key presses in one typing loop (a very fast typist)


def _trap(n: int, attack: float, release: float) -> np.ndarray:
    """Flat envelope with straight edges `attack` and `release` seconds long."""
    t = np.arange(n) / SR
    return np.clip(t / max(attack, 1e-6), 0, 1) * np.clip((n / SR - t) / max(release, 1e-6), 0, 1)


def _beep(freq: np.ndarray | float, duration: float, rolloff: float = 1.0, attack: float = 0.002,
          release: float = 0.008, harmonics: int = 9) -> np.ndarray:
    """A computer beep: odd harmonics at 1/k**rolloff (1 = square, 2 = soft
    triangle, 9 = nearly a sine) with short straight edges. `freq` may be a
    per-sample array, for glides."""
    n = int(round(duration * SR))
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros(n)
    for k in range(1, 2 * harmonics, 2):
        out += (k * f < BEEP_MAX_HZ) * np.sin(k * ph) / k ** rolloff
    return out * _trap(n, attack, release)


def _ui_chime(freq: float, duration: float, tc: float, glass: float = 0.25) -> np.ndarray:
    """A clean UI chime: a sine with its octave and a touch of glassy
    inharmonic overtone, a 3 ms attack and a decay of `tc`."""
    t = times(duration)
    tone = (osc(freq, len(t)) + 0.3 * osc(2 * freq, len(t)) * decay(t, tc * 0.5)
            + glass * osc(freq * 2.76, len(t)) * decay(t, tc * 0.25))
    return _end_fade(tone * attack_decay(t, 0.003, tc))


def _crush(x: np.ndarray, bits: int, hold: int) -> np.ndarray:
    """Bit-crush: quantise to `bits` and hold every `hold`th sample (a cheap
    sampler's grit)."""
    peak = np.max(np.abs(x)) + 1e-12
    levels = 2 ** (bits - 1)
    held = np.repeat(x[::hold], hold)[: len(x)]
    return np.round(held / peak * levels) / levels * peak


def _stutter(rng: np.random.Generator, x: np.ndarray, grain_ms: tuple[float, float]) -> np.ndarray:
    """A buffer glitch: cut `x` into short grains and repeat, reverse or skip
    them at random, each grain faded at its edges so the cuts crackle but
    never click."""
    out = np.zeros(len(x))
    pos = 0
    src = 0
    while pos < len(x) and src < len(x):
        g = int(rng.uniform(*grain_ms) / 1000 * SR)
        grain = x[src: src + g].copy()
        if len(grain) < 8:
            break
        grain *= _trap(len(grain), 0.0007, 0.0007)
        roll = rng.uniform()
        reps = 1 + int(rng.integers(1, 4)) if roll < 0.45 else 1
        if 0.45 <= roll < 0.65:
            grain = grain[::-1]
        for _ in range(reps):
            end = min(len(out), pos + len(grain))
            out[pos:end] += grain[: end - pos]
            pos = end
        src += g if roll < 0.85 else 2 * g
    return out


def _key_clack(rng: np.random.Generator, weight: float = 0.5, cap_hz: float = 2600.0,
               bottom_hz: float = 520.0, upstroke: float = 0.05) -> np.ndarray:
    """One mechanical key press: the switch's click, the plastic keycap ringing
    (a few inharmonic modes about `cap_hz`), the bottom-out 'thock' (modes
    about `bottom_hz`, longer and louder with `weight`) and the quieter
    upstroke clack `upstroke` s later (0: none)."""
    out = silence(0.07 + upstroke + 0.03)
    place(out, _norm(click(rng, 0.003, 3000.0, 12000.0)), 0.0, 0.7)
    tc = times(0.04)
    cap = np.zeros_like(tc)
    for ratio, amp, life in ((1.0, 1.0, 0.010), (1.53, 0.6, 0.007), (2.21, 0.4, 0.005)):
        cap += amp * osc(cap_hz * ratio * rng.uniform(0.97, 1.03), len(tc), rng.uniform(0, 6)) * decay(tc, life)
    place(out, _norm(cap * np.clip(tc / 0.0004, 0, 1)), 0.0005, 0.9)
    th = times(0.08)
    thock = np.zeros_like(th)
    for ratio, amp, life in ((1.0, 1.0, 0.016), (1.8, 0.5, 0.009), (2.9, 0.3, 0.005)):
        thock += amp * osc(bottom_hz * ratio, len(th), ratio) * decay(th, life * (0.7 + weight))
    thock = _norm(thock) + 0.5 * _norm(fft_band(noise(rng, len(th)), 200, 2500) * decay(th, 0.006))
    place(out, _end_fade(_norm(thock) * np.clip(th / 0.0005, 0, 1)), 0.004, 0.45 + 0.9 * weight)
    if upstroke:
        up = _norm(click(rng, 0.002, 3500.0, 11000.0)) * 0.6
        place(up, _norm(cap) * 0.7, 0.0)
        place(out, up, upstroke, 0.3)
    return out


def _fsk(rng: np.random.Generator, duration: float, tones: tuple[float, ...], baud: float) -> np.ndarray:
    """Modem data: a sine hopping between `tones` at `baud` symbols a second,
    phase-continuous, like a dial-up line talking."""
    n = int(round(duration * SR))
    per = max(1, int(SR / baud))
    f = np.repeat(rng.choice(tones, n // per + 1), per)[:n]
    f = fft_band(f - f.mean(), high=baud * 3.0) + f.mean()  # soften each hop a little
    return osc(f, n)


def _fan(rng: np.random.Generator, n: int, blade_hz: np.ndarray, whine_ratio: float = 9.0,
         whine: float = 0.25) -> np.ndarray:
    """A cooling fan: airy noise beating at the blade-pass rate `blade_hz`
    (per sample), a soft hum on that rate and its motor whine at `whine_ratio`
    times it."""
    ph = 2 * np.pi * np.cumsum(blade_hz) / SR
    air = fft_band(noise(rng, n), 250.0, 6000.0, slope=1.0) * (0.65 + 0.35 * np.sin(ph))
    hum = 0.5 * np.sin(ph) + 0.25 * np.sin(2 * ph)
    whir = np.sin(whine_ratio * ph) + 0.3 * np.sin(2 * whine_ratio * ph)
    return _norm(air) + 0.35 * _norm(hum) + whine * whir


def _soft_gate(gate: np.ndarray, corner: float = 400.0) -> np.ndarray:
    """Round the edges of an on/off gate (low-pass at `corner` Hz), so
    chopping a tone with it chatters without ticking."""
    return fft_band(gate.astype(float), high=corner, slope=2.0)


def _loop_start(x: np.ndarray) -> np.ndarray:
    """Rotate a seamless loop so it starts on its quietest zero crossing:
    the seam stays where it is, and starting it from silence does not tick."""
    env = np.convolve(np.abs(x), np.ones(220) / 220, mode="same")
    score = env + np.abs(x) + np.abs(x - np.roll(x, 1))
    return np.roll(x, -int(np.argmin(score)))


def _place_wrapped(dest: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    """Like `place`, but whatever runs past the end wraps round to the start,
    so a loop stays seamless."""
    start = int(round(at * SR)) % len(dest)
    idx = (start + np.arange(len(sound))) % len(dest)
    np.add.at(dest, idx, gain * sound)


# Shots ---------------------------------------------------------------------------

GLYPH_PIPS = ("D6", "F6", "G6", "A6")  # the pip under each glyph clack, one per take


def _ai_glyph(rng: np.random.Generator, take: int) -> np.ndarray:
    """A glyph shot fired: a light key clack (each take a different key: cap
    pitch, weight, upstroke), a tiny square 'pip' on the take's note and a
    breath of air as the glyph flies off."""
    out = silence(0.16)
    place(out, _key_clack(rng, weight=rng.uniform(0.15, 0.4), cap_hz=rng.uniform(2300, 3300),
                          bottom_hz=rng.uniform(480, 640), upstroke=rng.uniform(0.045, 0.07)), 0.0, 1.0)
    place(out, _beep(pitch(GLYPH_PIPS[take]), 0.035, rolloff=1.6, release=0.02), 0.006, 0.35)
    place(out, _recede(rng, 0.12, 5500.0, 1800.0, q=2.0, attack=0.004, tc=0.03), 0.004, 0.25)
    return out


def ai_rm_rf(rng: np.random.Generator) -> np.ndarray:
    """The `rm -rf` volley fired: a hard key slam (heavy thock and the switch
    spring pinging) and, 0.11 s later, the Enter key: a doubled clack with the
    stabiliser wire rattling, a low 'thoom' as the volley launches."""
    out = silence(0.42)
    place(out, _key_clack(rng, weight=1.0, cap_hz=1900.0, bottom_hz=340.0, upstroke=0.0), 0.0, 1.0)
    t = times(0.06)
    place(out, _end_fade(osc(4200.0, len(t)) * decay(t, 0.015)), 0.002, 0.2)  # spring ping
    enter = 0.11
    place(out, _key_clack(rng, weight=1.0, cap_hz=1500.0, bottom_hz=260.0, upstroke=0.0), enter, 1.0)
    place(out, _key_clack(rng, weight=0.8, cap_hz=1650.0, bottom_hz=300.0, upstroke=0.0), enter + 0.006, 0.7)
    t = times(0.05)
    rattle = fft_band(noise(rng, len(t)), 2000, 6000) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 260 * t)))
    place(out, _norm(rattle * decay(t, 0.012)), enter + 0.012, 0.3)
    place(out, body_thump(190.0, 80.0, 0.25, 0.06), enter + 0.004, 0.45)
    place(out, _recede(rng, 0.25, 3800.0, 700.0, q=1.4, attack=0.01, tc=0.06), enter + 0.01, 0.35)
    return out


LOCK_BEEPS = ("D5", "F5", "G5", "A5", "C6", "D6", "F6", "G6", "A6", "C7", "D7")  # climbing as it locks
LOCK_GAP = 0.22      # s between the first two beeps
LOCK_SPEEDUP = 0.9   # each gap this much shorter: the last beep at about 1.63 s


def ai_lock_on(rng: np.random.Generator) -> np.ndarray:
    """Lock-on locking (its 2 s Telegraph): targeting beeps climbing the
    pentatonic, ever closer together, over a servo whine rising D4 -> D5,
    landing on a held two-tone 'locked' (D7 over A6) as it fires."""
    out = silence(2.0)
    at, gap = 0.2, LOCK_GAP
    for i, note in enumerate(LOCK_BEEPS):
        place(out, _beep(pitch(note), 0.045, rolloff=1.3, release=0.012), at, 0.5 + 0.04 * i)
        at += gap
        gap *= LOCK_SPEEDUP
    t = times(1.9)
    servo = osc(sweep(pitch("D4"), pitch("D5"), len(t)), len(t)) * swell(t, 1.75, 2.0, 0.08)
    place(out, _end_fade(servo, 0.02), 0.0, 0.18)
    held = _beep(pitch("D7"), 0.24, rolloff=1.4, release=0.04) + _beep(pitch("A6"), 0.24, rolloff=1.4, release=0.04)
    place(out, held * (0.6 + 0.4 * _soft_gate(np.sin(2 * np.pi * 30 * times(0.24)) > 0)), 1.72, 0.45)
    return out


def ai_lock_fire(rng: np.random.Generator) -> np.ndarray:
    """Lock-on fired: a sharp electronic zap. A click and a bright FM 'tzzEW'
    falling 5 kHz -> 180 Hz in 0.12 s, ring-modulated grit and a crackle of
    static flying off."""
    t = times(0.4)
    n = len(t)
    out = np.zeros(n)
    place(out, _norm(click(rng, 0.004, 2500.0, 12000.0)), 0.0, 0.8)
    f = 180.0 + 4800.0 * np.exp(-t / 0.04)
    mod = 1.0 + 0.6 * np.sin(2 * np.pi * np.cumsum(f * 1.41) / SR)
    zap = np.sin(2 * np.pi * np.cumsum(f * mod) / SR) * attack_decay(t, 0.001, 0.07)
    place(out, _norm(zap), 0.0, 1.0)
    grit = zap * np.sign(np.sin(2 * np.pi * 730 * t))
    place(out, _norm(fft_band(grit, 800, 9000)), 0.0, 0.3)
    static = fft_band(noise(rng, n), 2500, 9000) * _rough(rng, n, 200.0) * attack_decay(t, 0.01, 0.08)
    place(out, _norm(static), 0.01, 0.35)
    return out


# Lasers --------------------------------------------------------------------------

def _beam_hum(duration: float, root: np.ndarray | float, buzz: float = 0.6) -> np.ndarray:
    """A laser's body: a detuned pair of saws on `root` (Hz, or a per-sample
    glide), its upper harmonics scaled by `buzz`."""
    t = times(duration)
    f = np.broadcast_to(np.asarray(root, dtype=float), t.shape)
    out = np.zeros_like(t)
    for detune in (0.997, 1.003):
        ph = 2 * np.pi * np.cumsum(f * detune) / SR
        for k in range(1, 24):
            out += (k * f < BEEP_MAX_HZ) * np.sin(k * ph) / k * (buzz if k > 2 else 1.0)
    return _norm(out)


def ai_scan_charge(rng: np.random.Generator) -> np.ndarray:
    """The scan line charging (its 1.4 s Telegraph), a dial-up handshake sped
    up: the answer tone on C7 (2.1 kHz) with its phase-reversal dips, 'bong'
    chirps hopping D6/D7, then the screech, Bell-103 FSK data and a hiss band
    swelling, over the beam's saw rising D3 -> D5."""
    out = silence(1.4)
    t = times(0.3)
    answer = osc(pitch("C7"), len(t)) * (1 - 0.8 * _soft_gate(np.abs(((t + 0.05) % 0.1) - 0.05) < 0.006))
    place(out, _end_fade(answer * _trap(len(t), 0.004, 0.02)), 0.0, 0.45)
    t = times(0.28)
    hop = np.where(np.sin(2 * np.pi * 15 * t) > 0, pitch("D6"), pitch("D7"))
    place(out, _beep(fft_band(hop, high=150.0), 0.28, rolloff=2.0, release=0.03), 0.3, 0.45)
    t = times(0.85)
    screech = (_fsk(rng, 0.85, MODEM_TONES, MODEM_BAUD)
               + 0.8 * _norm(svf_bandpass(noise(rng, len(t)), sweep(1500.0, 3200.0, len(t)), 3.0)))
    place(out, _end_fade(_norm(screech) * swell(t, 0.82, 1.4, 1.0), 0.02), 0.55, 0.75)
    t = times(1.4)
    beam = _norm(fft_band(_beam_hum(1.4, sweep(pitch("D3"), pitch("D5"), len(t))), high=5000.0))
    place(out, beam * swell(t, 1.38, 2.2, 1.0), 0.0, 0.45)
    return out


def ai_scan(rng: np.random.Generator) -> np.ndarray:
    """The scan line sweeping: a 'TSSHH' as the beam ignites, then its buzzing
    D3 hum with the modem screech riding on it (FSK warble and a hiss band
    rocking back and forth like the line rolling across), dying away."""
    t = times(2.2)
    n = len(t)
    out = np.zeros(n)
    place(out, _norm(fft_band(noise(rng, int(0.08 * SR)), 1500, 10000) * decay(times(0.08), 0.02)), 0.0, 0.9)
    body = attack_decay(t, 0.01, 0.75)
    place(out, _norm(fft_band(_beam_hum(2.2, pitch("D3")), 220.0, 4500.0)) * body, 0.0, 0.55)
    wobble = 2200.0 + 900.0 * np.sin(2 * np.pi * 2.2 * t)
    hiss = svf_bandpass(noise(rng, n), wobble, 2.5)
    place(out, _norm(hiss) * body, 0.0, 0.55)
    place(out, _fsk(rng, 2.2, MODEM_TONES, MODEM_BAUD) * body * _rough(rng, n, 40.0), 0.0, 0.5)
    return out


def ai_load_sweep(rng: np.random.Generator) -> np.ndarray:
    """The loading bar sweeping: a progress-bar whir. A hard-drive motor
    whine settling on A6, seek-head chatter, and the bar's segments filling
    as soft ticks climbing D5 -> D7 over its 2.6 s."""
    t = times(2.6)
    n = len(t)
    out = np.zeros(n)
    f = pitch("A6") * (1 - 0.35 * np.exp(-t / 0.25))
    whine = osc(f, n) + 0.3 * osc(f * 0.5, n)
    env = attack_decay(t, 0.05, 1.4)
    place(out, _norm(whine) * env, 0.0, 0.3)
    chatter = fft_band(noise(rng, n), 900, 3500) * (np.sin(2 * np.pi * 38 * t) > 0.3) * _rough(rng, n, 15.0)
    place(out, _norm(fft_band(chatter, high=6000.0)) * env, 0.0, 0.45)
    steps = pentatonic_run("D5", "D7")
    for i, f0 in enumerate(steps):
        at = 0.05 + i * 2.2 / len(steps)
        tick = _beep(f0, 0.05, rolloff=2.0, release=0.03)
        place(tick, _norm(click(rng, 0.002, 3000, 9000)) * 0.4, 0.0)
        place(out, tick, at, 0.55 * np.exp(-at / 2.0))
    return out


def ai_wall(rng: np.random.Generator) -> np.ndarray:
    """The wall of output: a scrolling data rush. A dense patter of tiny
    printer-like blips on random notes of the key, a rushing band of data
    noise chattering at 25 Hz and a low D2 drone, swelling in and rolling
    away over 2.8 s."""
    t = times(2.8)
    n = len(t)
    out = np.zeros(n)
    env = swell(t, 0.35, 1.5, 1.2)
    rush = fft_band(noise(rng, n), 500, 5000) * (0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 25 * t)))
    place(out, _norm(fft_band(rush, high=7000.0)) * env, 0.0, 0.6)
    place(out, _norm(fft_band(_beam_hum(2.8, pitch("D2"), buzz=0.4), high=1200.0)) * env, 0.0, 0.4)
    notes = [pitch(x) for x in ("D6", "F6", "G6", "A6", "C7", "D7")]
    at = 0.0
    while at < 2.6:
        blip = _beep(float(rng.choice(notes)), 0.018, rolloff=1.2, release=0.008)
        place(out, blip, at, 0.35 * float(np.interp(at, t, env)))
        at += rng.uniform(0.012, 0.035)
    return out


# Hits ------------------------------------------------------------------------------

def ai_shot_hit(rng: np.random.Generator) -> np.ndarray:
    """A shot hits a fighter: the system-alert 'ding'. A bright bell on A6 with
    a softer D6 under it, a tick on the front and a small padded thump."""
    out = silence(0.5)
    place(out, _ping(pitch("A6"), RING_BELL_MODES, 0.5, 0.16), 0.0, 1.0)
    place(out, _ui_chime(pitch("D6"), 0.45, 0.14, glass=0.0), 0.0, 0.5)
    place(out, _norm(click(rng, 0.003, 2500, 9000)), 0.0, 0.4)
    place(out, body_thump(220.0, 110.0, 0.12, 0.03), 0.0, 0.45)
    return out


def ai_lock_hit(rng: np.random.Generator) -> np.ndarray:
    """A Lock-on hits: the critical-error chord. A hard square stab of D5 F5
    A5 D6 over a D4 that sags a little, overdriven, over a crack and a heavy
    thump."""
    t = times(0.8)
    n = len(t)
    out = np.zeros(n)
    sag = 1 - 0.03 * np.clip((t - 0.15) / 0.5, 0, 1)
    for i, note in enumerate(("D4", "D5", "F5", "A5", "D6")):
        place(out, _beep(pitch(note) * sag * (1 + 0.002 * i), 0.8, rolloff=1.15, release=0.05), 0.0, 1.0)
    out = saturate(out * attack_decay(t, 0.002, 0.28), 2.0)
    place(out, _norm(click(rng, 0.006, 1500, 9000)), 0.0, 0.8)
    place(out, _norm(fft_band(noise(rng, int(0.12 * SR)), 800, 6000) * decay(times(0.12), 0.03)), 0.0, 0.6)
    place(out, body_thump(170.0, 55.0, 0.35, 0.09), 0.0, 0.9)
    return out


# Parry and returns ---------------------------------------------------------------

def ai_parry(rng: np.random.Generator) -> np.ndarray:
    """Parrying a shot: an 'access denied' buzz (a flat square on D3 with a
    fifth, chopped at 50 Hz) flipped into a bright return whoosh climbing
    600 Hz -> 3.5 kHz and a 'ting' on D7 as it flies back."""
    out = silence(0.55)
    t = times(0.13)
    buzz = (_beep(pitch("D3"), 0.13, rolloff=0.9, release=0.01, harmonics=20)
            + 0.6 * _beep(pitch("A3"), 0.13, rolloff=0.9, release=0.01, harmonics=20))
    buzz *= 0.75 + 0.25 * _soft_gate(np.sign(np.sin(2 * np.pi * 50 * t)))
    place(out, _norm(fft_band(buzz, 120, 6000)), 0.0, 0.85)
    place(out, _norm(click(rng, 0.004, 2000, 10000)), 0.0, 0.7)
    t = times(0.36)
    rise = osc(sweep(600.0, 3500.0, len(t)), len(t)) * swell(t, 0.12, 1.2, 0.07)
    place(out, _end_fade(rise), 0.12, 0.4)
    whoosh = svf_bandpass(noise(rng, len(t)), sweep(1000.0, 6500.0, len(t)), 2.0) * swell(t, 0.14, 1.4, 0.08)
    place(out, _norm(whoosh), 0.11, 0.7)
    place(out, _ui_chime(pitch("D7"), 0.25, 0.07), 0.22, 0.35)
    return out


def ai_return_hit(rng: np.random.Generator) -> np.ndarray:
    """A Parried shot hits the AI back: a crunchy glitch (a burst of noise and
    tones cut up, repeated and bit-crushed) and a pained beep wobbling down
    A5 -> D5 ('bwee-oo')."""
    out = silence(0.55)
    t = times(0.2)
    src = (fft_band(noise(rng, len(t)), 300, 8000) + _beep(pitch("C6"), 0.2, rolloff=1.0)
           + 0.6 * _beep(pitch("F4"), 0.2, rolloff=1.0))
    glitch = _crush(_stutter(rng, src * decay(t, 0.12), (6.0, 22.0)), 5, 3)
    place(out, _end_fade(_norm(glitch)), 0.0, 1.0)
    place(out, body_thump(200.0, 70.0, 0.2, 0.05), 0.0, 0.8)
    t = times(0.32)
    f = pitch("A5") * (pitch("D5") / pitch("A5")) ** np.clip((t - 0.06) / 0.2, 0, 1) ** 1.5
    f *= 1 + 0.025 * np.sin(2 * np.pi * 14 * t)
    place(out, _beep(f, 0.32, rolloff=1.5, release=0.08), 0.13, 0.55)
    return out


# Telegraphs: one short UI chime per Pattern, all built the same way ------------

def ai_tell_fan(rng: np.random.Generator) -> np.ndarray:
    """Fan: three chimes fanning out from D6, down to A5 and up to G6, strummed
    25 ms apart ('ti-di-ding')."""
    out = silence(0.4)
    for i, note in enumerate(("D6", "A5", "G6")):
        place(out, _ui_chime(pitch(note), 0.35, 0.1), i * 0.025, 0.6)
    return out


def ai_tell_spiral(rng: np.random.Generator) -> np.ndarray:
    """Spiral: a quick twirl up and back, D6 F6 G6 A6 G6 F6, 30 ms a note."""
    out = silence(0.4)
    for i, note in enumerate(("D6", "F6", "G6", "A6", "G6", "F6")):
        place(out, _ui_chime(pitch(note), 0.18, 0.05), i * 0.03, 0.5)
    return out


def ai_tell_volley(rng: np.random.Generator) -> np.ndarray:
    """Volley (`rm -rf`): two blunt square warning blips on D5, 'bip-bip'."""
    out = silence(0.3)
    for at in (0.0, 0.1):
        place(out, _beep(pitch("D5"), 0.06, rolloff=1.0, release=0.012), at, 0.7)
    return out


def ai_tell_scan(rng: np.random.Generator) -> np.ndarray:
    """Scan: one soft tone gliding up an octave D5 -> D6, like a scanner head
    starting its pass."""
    t = times(0.32)
    f = pitch("D5") * 2 ** np.clip(t / 0.14, 0, 1)
    return _beep(f, 0.32, rolloff=3.0, release=0.03) * attack_decay(t, 0.003, 0.18)


def ai_tell_wall(rng: np.random.Generator) -> np.ndarray:
    """Wall of output: three heavier notes falling A5 F5 D5 with D4 under the
    last, a little ominous."""
    out = silence(0.5)
    for i, note in enumerate(("A5", "F5", "D5")):
        place(out, _beep(pitch(note), 0.1, rolloff=1.3, release=0.05), i * 0.09, 0.55)
    place(out, _ui_chime(pitch("D4"), 0.3, 0.12, glass=0.0), 0.18, 0.5)
    return out


def ai_tell_load(rng: np.random.Generator) -> np.ndarray:
    """Loading bar: four ticks stepping up D6 F6 G6 A6, like a progress bar
    filling."""
    out = silence(0.3)
    for i, note in enumerate(("D6", "F6", "G6", "A6")):
        tick = _beep(pitch(note), 0.035, rolloff=2.0, release=0.02)
        place(tick, _norm(click(rng, 0.002, 3000, 9000)) * 0.3, 0.0)
        place(out, tick, i * 0.05, 0.5)
    return out


def ai_tell_lock(rng: np.random.Generator) -> np.ndarray:
    """Lock-on: a fast high two-tone A6/D7 trill, a targeting chirp. The
    climbing beeps of `ai_lock_on` follow it."""
    out = silence(0.25)
    for i in range(5):
        place(out, _beep(pitch("A6" if i % 2 == 0 else "D7"), 0.035, rolloff=2.0, release=0.01), i * 0.035, 0.5)
    return out


# States ----------------------------------------------------------------------------

def ai_overheat(rng: np.random.Generator) -> np.ndarray:
    """Overheat start: a relay 'clunk', the fans spinning up from nothing to a
    whine on A6 (blade pass 5 -> 195 Hz), and a steam hiss bursting out at
    0.45 s and venting."""
    t = times(1.6)
    n = len(t)
    out = np.zeros(n)
    place(out, _key_clack(rng, weight=0.9, cap_hz=1200.0, bottom_hz=240.0, upstroke=0.0), 0.0, 0.7)
    blade = 5.0 + (pitch("A6") / 9.0 - 5.0) * (1 - np.exp(-t / 0.4))
    fan = _fan(rng, n, blade, 9.0, 0.35) * swell(t, 0.9, 1.3, 0.9)
    place(out, _norm(fft_band(fan, 80.0)), 0.0, 0.7)
    th = times(1.15)
    steam = fft_band(noise(rng, len(th)), 3000.0, 11000.0) * _rough(rng, len(th), 30.0)
    place(out, _end_fade(_norm(steam) * attack_decay(th, 0.03, 0.4), 0.05), 0.45, 0.6)
    return out


def ai_overheat_loop(rng: np.random.Generator) -> np.ndarray:
    """Overheat loop: the fan drone at full spin, a seamless 2 s loop (every
    rate is a whole number of cycles in it): blade pass 195.5 Hz, its whine
    on A6 swaying gently, air noise."""
    t = times(AI_LOOP_SECONDS)
    n = len(t)
    sway = 1.0 + 0.004 * np.sin(2 * np.pi * t / AI_LOOP_SECONDS)
    fan = _fan(rng, n, np.full(n, pitch("A6") / 9.0) * sway, 9.0, 0.3)
    return _loop_start(fft_band(fan, 80.0))  # circular filter: still seamless


def ai_reboot(rng: np.random.Generator) -> np.ndarray:
    """Reboot: an OS start-up jingle parody. The PC speaker's POST beep, a
    rattle of hard-drive chatter, then a dreamy chord (F A C D G) swelling in
    under bell chimes climbing D5 F5 A5 C6 D6 and a final sparkle on A6."""
    t = times(2.2)
    n = len(t)
    out = np.zeros(n)
    place(out, _beep(pitch("D7"), 0.09, rolloff=1.0, release=0.01), 0.0, 0.35)
    tc = times(0.3)
    chatter = fft_band(noise(rng, len(tc)), 1200, 5000) * (np.sin(2 * np.pi * 45 * tc) > 0.5) * _rough(rng, len(tc), 20.0)
    place(out, _end_fade(_norm(chatter) * _trap(len(tc), 0.01, 0.05)), 0.1, 0.2)
    tp = times(1.8)
    pad = np.zeros(len(tp))
    for note in ("F4", "A4", "C5", "D5", "G5"):
        for det in (0.996, 1.004):
            pad += _beep(pitch(note) * det, 1.8, rolloff=2.2, attack=0.01, release=0.4)
    pad = fft_band(pad, high=3500.0) * swell(tp, 0.55, 1.5, 0.6)
    place(out, _norm(pad), 0.35, 0.45)
    for i, note in enumerate(("D5", "F5", "A5", "C6", "D6")):
        place(out, _ui_chime(pitch(note), 0.9, 0.35, glass=0.15), 0.4 + i * 0.11, 0.42)
    place(out, _ui_chime(pitch("A6"), 0.9, 0.3), 1.0, 0.3)
    return reverb(out, rng, length=0.9, time_constant=0.25, wet=0.25)


def ai_bluescreen(rng: np.random.Generator) -> np.ndarray:
    """Blue-screen: a flat error tone, a dead steady soft square on D5 with a
    lower E4 grumbling under it, cut off after 0.6 s."""
    out = _beep(pitch("D5"), 0.6, rolloff=1.6, attack=0.004, release=0.03)
    out += 0.4 * _beep(pitch("E4"), 0.6, rolloff=1.6, attack=0.004, release=0.03)
    return out


# The gameplay pass's events ---------------------------------------------------------

def ai_part_break(rng: np.random.Generator) -> np.ndarray:
    """A part breaks off: screen glass cracking (three quick cracks, each with
    the pane's crunch, the glass ringing in inharmonic shards), crackle
    spreading through it, then electrical sparks spitting with a 120 Hz buzz."""
    t = times(0.9)
    n = len(t)
    out = np.zeros(n)
    for at, g in ((0.0, 1.0), (0.012, 0.7), (0.03, 0.8)):
        place(out, _norm(click(rng, 0.008, 1500.0, 12000.0)), at, g)
        place(out, _slap(rng, 0.05, 900.0, 4500.0, 0.012), at, 0.8 * g)  # the pane's crunch
    place(out, body_thump(260.0, 120.0, 0.15, 0.04), 0.0, 0.5)
    for _ in range(6):
        place(out, _ping(rng.uniform(2800, 7500), RING_BELL_MODES, 0.3, rng.uniform(0.03, 0.08)),
              rng.uniform(0.0, 0.05), 0.22)
    _sprinkle(rng, out, 0.04, 0.35, 18, lambda: _norm(click(rng, 0.003, 2500.0, 10000.0)), 0.45, 0.15)
    ts = times(0.5)
    spark = fft_band(noise(rng, len(ts)), 1500, 9000) * (np.sin(2 * np.pi * 120 * ts) > 0.2) * _rough(rng, len(ts), 60.0)
    place(out, _end_fade(_norm(spark) * attack_decay(ts, 0.005, 0.15)), 0.3, 0.5)
    _sprinkle(rng, out, 0.3, 0.8, 10, lambda: _norm(click(rng, 0.004, 3000.0, 12000.0)), 0.5, 0.2)
    return saturate(out, 1.6)


def ai_unplug(rng: np.random.Generator) -> np.ndarray:
    """A big plug yanked out: the prongs scraping, a hollow 'schlunk' pop as it
    comes free, then the power-down thunk, a hum dropping 120 -> 30 Hz under a
    heavy low thump."""
    out = silence(0.9)
    place(out, _scratch(rng, 0.12, 5000.0, 2500.0), 0.0, 0.6)
    pop = body_thump(420.0, 160.0, 0.08, 0.02)
    place(pop, _norm(click(rng, 0.005, 1500, 9000)), 0.0, 0.8)
    place(pop, _slap(rng, 0.04, 700.0, 3500.0, 0.008), 0.0, 0.9)  # the hollow socket 'schlunk'
    place(out, pop, 0.1, 0.9)
    place(out, _ping(1800.0, ANVIL_MODES, 0.2, 0.03), 0.1, 0.45)
    t = times(0.7)
    f = 30.0 + 90.0 * np.exp(-t / 0.15)
    hum = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.5 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    place(out, _end_fade(hum * attack_decay(t, 0.002, 0.2)), 0.16, 0.4)
    place(out, body_thump(110.0, 40.0, 0.5, 0.12), 0.16, 0.6)
    place(out, _slap(rng, 0.03, 600.0, 3000.0, 0.01), 0.16, 0.5)  # the switch-off 'tchk' on the thunk
    return out


def ai_power_out(rng: np.random.Generator) -> np.ndarray:
    """Everything winds down: the fan, its whine and a held beep chord (D5 A5
    D6) all slowing like a tape stopping, the air noise closing down, then a
    last relay click."""
    t = times(2.2)
    n = len(t)
    out = np.zeros(n)
    speed = np.clip(1 - (t / 1.8) ** 1.6, 0.02, 1)
    fan = _fan(rng, n, pitch("A6") / 9.0 * speed, 9.0, 0.3)
    place(out, _norm(fft_band(fan, 60.0)) * speed ** 0.7, 0.0, 0.7)
    for note in ("D5", "A5", "D6"):
        place(out, _beep(pitch(note) * speed[: int(2.0 * SR)], 2.0, rolloff=2.0, release=0.2) * speed[: int(2.0 * SR)], 0.0, 0.18)
    place(out, _key_clack(rng, weight=0.8, cap_hz=1300.0, bottom_hz=250.0, upstroke=0.0), 1.95, 0.5)
    return out


def ai_ad_pop(rng: np.random.Generator) -> np.ndarray:
    """A pop-up window: a bubbly two-note 'bloo-OOP', D6 then A6, each swooping
    up into the note."""
    out = silence(0.25)
    for at, note in ((0.0, "D6"), (0.07, "A6")):
        t = times(0.12)
        f = pitch(note) * (1 - 0.3 * np.exp(-t / 0.015))
        place(out, _end_fade(osc(f, len(t)) * attack_decay(t, 0.002, 0.04)), at, 0.8)
    return out


def ai_ad_close(rng: np.random.Generator) -> np.ndarray:
    """A pop-up closed: a crisp mouse click and a tiny blip dropping G6 -> D6."""
    out = silence(0.1)
    place(out, _norm(click(rng, 0.003, 2500.0, 10000.0)), 0.0, 0.8)
    t = times(0.04)
    place(out, _beep(np.where(t < 0.018, pitch("G6"), pitch("D6")), 0.04, rolloff=2.5, release=0.012), 0.008, 0.6)
    return out


def ai_ctrl_z(rng: np.random.Generator) -> np.ndarray:
    """Ctrl+Z: a tape-rewind glitch. A burst of the fight's noises (clacks,
    beeps, hiss) played backwards and speeding up into a chipmunk squeal,
    stuttering, over the tape whir, ending in a stop click."""
    src = silence(1.2)
    for i in range(10):
        place(src, _key_clack(rng, weight=0.5, upstroke=0.0), i * 0.11, 0.6)
        place(src, _beep(pitch(("D5", "F5", "A5", "C6")[i % 4]), 0.07, rolloff=1.5), i * 0.11 + 0.04, 0.4)
    src += 0.15 * fft_band(noise(rng, len(src)), 800, 6000)
    rev = src[::-1]
    n = int(0.8 * SR)
    ratio = sweep(0.8, 3.5, n)
    fast = _bend(np.concatenate([rev, np.zeros(n)]), np.concatenate([ratio, np.full(len(rev), 3.5)]))[:n]
    out = _stutter(rng, fast, (20.0, 60.0))
    t = times(0.8)
    whir = osc(sweep(300.0, 1400.0, n), n) * 0.3 + 0.3 * fft_band(noise(rng, n), 2000, 6000)
    out = _norm(out) + 0.35 * whir * _trap(n, 0.03, 0.05)
    out = out * _trap(n, 0.004, 0.06)
    final = silence(0.9)
    place(final, out, 0.0)
    place(final, _norm(click(rng, 0.005, 1000, 6000)), 0.8, 0.6)
    return final


def ai_desperation(rng: np.random.Generator) -> np.ndarray:
    """Desperation: an alarm klaxon and a countdown tick, a seamless 2 s loop.
    Two 'AWOO' blasts a second apart (a nasal square scooping A4 -> D5 and
    holding) and a clock tick with a tiny D7 pip every half second."""
    loop = silence(AI_LOOP_SECONDS)
    t = times(0.62)
    f = pitch("D5") * (pitch("A4") / pitch("D5")) ** np.exp(-t / 0.08)
    blast = _beep(f, 0.62, rolloff=0.9, attack=0.01, release=0.08, harmonics=14)
    blast = svf_bandpass(blast, 1300.0, 0.9) * 0.6 + 0.4 * blast
    for at in (0.0, 1.0):
        _place_wrapped(loop, _norm(blast), at + 0.25, 0.75)
    for i in range(4):
        tick = _norm(click(rng, 0.004, 2000, 8000)) * 0.6
        place(tick, _beep(pitch("D7"), 0.03, rolloff=2.0, release=0.015), 0.0, 0.5)
        _place_wrapped(loop, tick, i * 0.5 + 0.02, 0.8)
    return _loop_start(loop)


def ai_shutdown(rng: np.random.Generator) -> np.ndarray:
    """Shut down: the long power-down. A relay clunk, the start-up chord in
    reverse (D6 C6 A5 F5 D5) sinking like a tape stopping, the fans winding
    down, a CRT's high whine fading, then the tube collapsing at 2.1 s (a
    'thoomp' and a crackle of static discharge) into silence."""
    t = times(3.0)
    n = len(t)
    out = np.zeros(n)
    place(out, _key_clack(rng, weight=1.0, cap_hz=1200.0, bottom_hz=240.0, upstroke=0.0), 0.0, 0.7)
    for i, note in enumerate(("D6", "C6", "A5", "F5", "D5")):
        place(out, _ui_chime(pitch(note), 1.2, 0.4, glass=0.1), 0.1 + i * 0.22, 0.4)
    slow = np.clip(1 - (t / 2.2) ** 1.4, 0.02, 1)
    fan = _fan(rng, n, pitch("A6") / 9.0 * slow, 9.0, 0.25)
    place(out, _norm(fft_band(fan, 60.0)) * slow, 0.0, 0.45)
    whine = (osc(15734.0, n) + 0.6 * osc(7867.0, n)) * np.clip(1 - t / 2.2, 0, 1) ** 2
    place(out, whine, 0.0, 0.06)
    place(out, body_thump(160.0, 45.0, 0.6, 0.12), 2.1, 0.9)
    tc = times(0.8)
    crackle = fft_band(noise(rng, len(tc)), 2000, 11000) * _rough(rng, len(tc), 300.0) ** 3
    place(out, _end_fade(_norm(crackle) * decay(tc, 0.18), 0.05), 2.1, 0.55)
    return out


def ai_tile_delete(rng: np.random.Generator) -> np.ndarray:
    """A floor tile deleted: a digital crumble. A bit-crushed crunch and a
    cascade of tiny square blips tumbling down the key, ever lower and
    quieter, like pixels falling away."""
    t = times(0.7)
    n = len(t)
    out = np.zeros(n)
    crunch = _crush(fft_band(noise(rng, n), 200, 7000) * attack_decay(t, 0.002, 0.08), 4, 6)
    place(out, _norm(crunch), 0.0, 0.8)
    run = pentatonic_run("D4", "D7")[::-1]
    at = 0.01
    for i, f0 in enumerate(run):
        place(out, _beep(f0 * rng.uniform(0.995, 1.005), 0.025, rolloff=1.0, release=0.01), at,
              0.45 * np.exp(-at / 0.35))
        at += rng.uniform(0.02, 0.045)
    place(out, body_thump(140.0, 60.0, 0.2, 0.05), 0.0, 0.6)
    return out


def ai_firewall(rng: np.random.Generator) -> np.ndarray:
    """A firewall rising: an energy barrier humming up D3 -> D5 (a chorused saw
    pair), crackling energy around it, settling in a shimmer of D5 and A5."""
    t = times(1.2)
    n = len(t)
    out = np.zeros(n)
    rise = np.clip(t / 0.7, 0, 1) ** 0.7
    f = pitch("D3") * 4 ** rise
    for det in (0.994, 1.0, 1.006):
        saw = np.zeros(n)
        ph = 2 * np.pi * np.cumsum(f * det) / SR
        for k in range(1, 12):
            saw += np.sin(k * ph) / k
        place(out, fft_band(saw, high=4000.0), 0.0, 0.33)
    out = _norm(out) * swell(t, 0.7, 1.5, 0.4)
    crackle = fft_band(noise(rng, n), 2500, 9000) * _rough(rng, n, 120.0) ** 2 * swell(t, 0.6, 1.0, 0.4)
    place(out, _norm(crackle), 0.0, 0.35)
    for note in ("D5", "A5"):
        place(out, _ui_chime(pitch(note), 0.55, 0.2, glass=0.1), 0.65, 0.35)
    return out


def ai_typing(rng: np.random.Generator) -> np.ndarray:
    """Taunt typing: a fast terminal typing loop, a seamless 1 s loop of 18
    key presses on different keys at uneven times, one a spacebar 'thock'."""
    loop = silence(TYPING_LOOP_SECONDS)
    slots = np.sort(rng.uniform(0, TYPING_LOOP_SECONDS, TYPING_KEYS))
    for i, at in enumerate(slots):
        space = i == TYPING_KEYS // 2
        key = _key_clack(rng, weight=0.9 if space else rng.uniform(0.1, 0.45),
                         cap_hz=1700.0 if space else rng.uniform(2200, 3400),
                         bottom_hz=330.0 if space else rng.uniform(460, 660), upstroke=rng.uniform(0.035, 0.06))
        _place_wrapped(loop, key, at, rng.uniform(0.6, 1.0))
    return _loop_start(loop)


AI_GLYPH_TAKES = 4  # ai_glyph_1 .. ai_glyph_4: pick one at random each shot

AI_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "ai_rm_rf": (ai_rm_rf, 0.06),
    "ai_lock_on": (ai_lock_on, 0.04),
    "ai_lock_fire": (ai_lock_fire, 0.08),
    "ai_scan_charge": (ai_scan_charge, 0.03),
    "ai_scan": (ai_scan, 0.3),
    "ai_load_sweep": (ai_load_sweep, 0.3),
    "ai_wall": (ai_wall, 0.35),
    "ai_shot_hit": (ai_shot_hit, 0.08),
    "ai_lock_hit": (ai_lock_hit, 0.12),
    "ai_parry": (ai_parry, 0.08),
    "ai_return_hit": (ai_return_hit, 0.08),
    "ai_tell_fan": (ai_tell_fan, 0.05),
    "ai_tell_spiral": (ai_tell_spiral, 0.05),
    "ai_tell_volley": (ai_tell_volley, 0.04),
    "ai_tell_scan": (ai_tell_scan, 0.05),
    "ai_tell_wall": (ai_tell_wall, 0.06),
    "ai_tell_load": (ai_tell_load, 0.04),
    "ai_tell_lock": (ai_tell_lock, 0.03),
    "ai_overheat": (ai_overheat, 0.15),
    "ai_overheat_loop": (ai_overheat_loop, 0.0),
    "ai_reboot": (ai_reboot, 0.3),
    "ai_bluescreen": (ai_bluescreen, 0.03),
    "ai_part_break": (ai_part_break, 0.1),
    "ai_unplug": (ai_unplug, 0.12),
    "ai_power_out": (ai_power_out, 0.15),
    "ai_ad_pop": (ai_ad_pop, 0.04),
    "ai_ad_close": (ai_ad_close, 0.03),
    "ai_ctrl_z": (ai_ctrl_z, 0.06),
    "ai_desperation": (ai_desperation, 0.0),
    "ai_shutdown": (ai_shutdown, 0.3),
    "ai_tile_delete": (ai_tile_delete, 0.1),
    "ai_firewall": (ai_firewall, 0.15),
    "ai_typing": (ai_typing, 0.0),
}
for _i in range(AI_GLYPH_TAKES):
    AI_EFFECTS[f"ai_glyph_{_i + 1}"] = ((lambda i: lambda rng: _ai_glyph(rng, i))(_i), 0.03)
AI_LOOPS = {"ai_overheat_loop", "ai_desperation", "ai_typing"}


# --- Master Eight-Iron, the Giant Octopus (Boss Rush) ---------------------------------
# A snobbish golf pro clinging to a fishing junk: club whooshes and clangs,
# wet suckers, wood that creaks and the sea. Pitched parts (the clash's ring,
# the dizzy bubbles, the stretching tentacle) sit on D minor pentatonic.
# File names are the sim's event names (docs/boss-octopus.md, "Sounds").

PLANK_MODES = [(190.0, 0.030), (410.0, 0.020), (780.0, 0.012), (1350.0, 0.007)]  # deck boards: Hz, decay s
HULL_MODES = [(95.0, 0.09), (230.0, 0.06), (520.0, 0.035), (1100.0, 0.015)]       # the junk's hull timbers
RIGGING_MODES = [(900.0, 0.010), (1700.0, 0.007), (2900.0, 0.004)]               # a rope on a wooden block
CLASH_NOTES = ("D6", "A6")       # the two club heads ringing against each other
CLASH_SHIMMER = ("D7", "A7", "C8")  # the ring-out shimmer above them
DIZZY_BUBBLES = ("D6", "F6", "A6", "G6", "C7", "A6", "F6", "G6", "D6")  # a woozy circle round the key


def _modes_ir(modes: list[tuple[float, float]], duration: float) -> np.ndarray:
    """Impulse response of a few resonant modes (Hz, decay s): a wooden body."""
    t = times(duration)
    ir = np.zeros_like(t)
    for freq, tc in modes:
        ir += osc(freq, len(t), freq) * decay(t, tc)
    return ir


def _resonate(x: np.ndarray, modes: list[tuple[float, float]], ir_seconds: float = 0.3) -> np.ndarray:
    """Ring `x` through the modes (FFT convolution, truncated to len(x))."""
    ir = _modes_ir(modes, ir_seconds)
    n = len(x) + len(ir)
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]


def _creak(rng: np.random.Generator, duration: float, rate_pts: list[tuple[float, float]],
           modes: list[tuple[float, float]], jitter: float = 0.25) -> np.ndarray:
    """Wood or rope creaking: stick-slip, a train of tiny jerks whose rate
    follows `rate_pts` (time s, jerks a second), each a little different,
    rung through `modes`. The rate is what we hear as the creak's pitch."""
    n = int(round(duration * SR))
    rate = vx.curve(rate_pts, n, log=True) * (1 + jitter * fft_band(noise(rng, n), high=30.0) * 3)
    phase = np.cumsum(np.maximum(rate, 1.0)) / SR
    jerks = np.zeros(n)
    hits = np.flatnonzero(np.diff(np.floor(phase)) > 0) + 1
    jerks[hits] = rng.uniform(0.4, 1.0, len(hits))
    return _norm(_resonate(jerks, modes))


def _squelch(rng: np.random.Generator, duration: float, f_start: float, f_end: float,
             q: float = 6.0, grit: float = 120.0) -> np.ndarray:
    """A wet squelch: noise through a narrow band gliding from f_start to
    f_end (the 'vowel' of something soft squeezing), broken up into a
    gloopy flutter at about `grit` Hz."""
    t = times(duration)
    n = len(t)
    wet = svf_bandpass(noise(rng, n), sweep(f_start, f_end, n), q) * _rough(rng, n, grit)
    return _norm(wet * swell(t, duration * 0.35, 1.5, duration * 0.3))


def _plank_knock(rng: np.random.Generator, weight: float = 0.5) -> np.ndarray:
    """Something landing on deck planks: a knock rung through the boards,
    deeper and longer with `weight` (0..1)."""
    x = silence(0.25)
    place(x, _norm(click(rng, 0.004, 800.0, 6000.0)), 0.0, 0.6)
    place(x, body_thump(160.0 + 120 * (1 - weight), 70.0, 0.2, 0.02 + 0.05 * weight), 0.0, 0.4 + 0.6 * weight)
    knock = _resonate(_norm(click(rng, 0.003, 200.0, 4000.0)), PLANK_MODES, 0.25)
    place(x, _norm(knock), 0.0, 0.8)
    return _end_fade(x, 0.02)


def _club_tink(rng: np.random.Generator, freq: float, tc: float = 0.04) -> np.ndarray:
    """A steel club head touching something: a short bright ping."""
    return _ping(freq * rng.uniform(0.98, 1.02), ANVIL_MODES, 0.25, tc)


def _sea_slosh(rng: np.random.Generator, duration: float, swells: list[tuple[float, float]]) -> np.ndarray:
    """Water slapping the hull: low-passed noise rising and falling with the
    (time, level) swells, a brighter wash on each crest, and plips."""
    n = int(round(duration * SR))
    env = vx.curve(swells, n)
    body = fft_band(noise(rng, n), 80.0, 900.0) * env
    wash = fft_band(noise(rng, n), 900.0, 5000.0) * env ** 3
    out = _norm(body) + 0.5 * _norm(wash)
    for at, level in swells:
        if level > 0.5:
            _sprinkle(rng, out, at, at + 0.35, 5, lambda: _bubble(rng.uniform(700, 1800), 0.05, 1.6, 0.012),
                      0.35, 0.3)
    return out


def octopus_practice(rng: np.random.Generator) -> np.ndarray:
    """The Telegraph: a fussy double practice swing (a light whoosh, then a
    quicker, prissier one) and a little 'tsk' with a squelch of the suckers
    as it tuts at its own form."""
    out = silence(0.62)
    place(out, _swish(rng, 0.2, 500.0, 2600.0, q=2.2, peak_at=0.55), 0.0, 0.75)
    place(out, _swish(rng, 0.16, 700.0, 3400.0, q=2.4, peak_at=0.6), 0.22, 0.85)
    tsk = _norm(click(rng, 0.012, 3500.0, 9000.0)) * 0.9
    place(tsk, _slap(rng, 0.02, 2500.0, 7000.0, 0.004), 0.0, 0.6)
    place(out, tsk, 0.44, 0.7)
    place(out, _squelch(rng, 0.12, 900.0, 1600.0, q=5.0, grit=90.0), 0.46, 0.4)
    return out


def octopus_swing(rng: np.random.Generator) -> np.ndarray:
    """The big swing: a long, heavy whoosh of a tentacle and club sweeping
    across (a low body swelling into a bright crest), wet with spray flying
    off the tentacle and a slap of water at the end."""
    out = silence(0.62)
    t = times(0.5)
    n = len(t)
    centre = 250.0 + 2400.0 * np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 1.6
    body = svf_bandpass(noise(rng, n), centre * 0.5, 1.4)
    crest = svf_bandpass(noise(rng, n), centre * 1.4, 2.5)
    env = swell(t, 0.3, 1.8, 0.07)
    place(out, _norm(_norm(body) + 0.8 * _norm(crest)) * env, 0.0, 1.0)
    place(out, body_thump(110.0, 70.0, 0.25, 0.06) * 0.5, 0.25, 1.0)  # the mass of it going by
    _sprinkle(rng, out, 0.2, 0.45, 9, lambda: _bubble(rng.uniform(1200, 2800), 0.04, 1.5, 0.008), 0.3, 0.4)
    place(out, _squelch(rng, 0.1, 1800.0, 900.0, q=4.0, grit=150.0), 0.36, 0.25)
    return out


def octopus_clash(rng: np.random.Generator) -> np.ndarray:
    """The reward: a fighter's Swing meets the tentacle's club on time. A huge
    bright CLANG of steel on steel (two club heads, D6 and A6, clicking and
    crashing over a solid thump), then the ring-out: a long shimmer of bells
    on D7, A7 and C8 beating slowly as it dies, and the knocked-away club
    whirling off."""
    t = times(1.6)
    n = len(t)
    out = np.zeros(n)
    place(out, _norm(click(rng, 0.004, 2500.0, 14000.0)), 0.0, 1.0)
    place(out, _slap(rng, 0.06, 1500.0, 9000.0, 0.012), 0.0, 0.8)
    place(out, body_thump(320.0, 120.0, 0.25, 0.05), 0.0, 0.7)
    for note, gain, tc in zip(CLASH_NOTES, (1.0, 0.8), (0.16, 0.12)):
        place(out, _ping(pitch(note), ANVIL_MODES, 1.0, tc), 0.0, gain)
    shimmer = np.zeros(n)
    for k, note in enumerate(CLASH_SHIMMER):
        f = pitch(note)
        beat = 1.0 + 0.35 * np.sin(2 * np.pi * (3.0 + k) * t + k)  # two strings slightly apart: a slow shimmer
        tone = osc(f, n, k) + 0.6 * osc(f * 1.003, n, 2 * k) + 0.2 * osc(f * 2.42, n) * decay(t, 0.1)
        shimmer += tone * beat * attack_decay(t, 0.01, 0.75 - 0.12 * k) / (1 + 0.4 * k)
    place(out, _norm(shimmer), 0.0, 0.6)
    spin = _swish(rng, 0.45, 1200.0, 3800.0, q=3.0, peak_at=0.3)
    whirl = 0.6 + 0.4 * np.sin(2 * np.pi * 14.0 * times(0.45))  # the club tumbling end over end
    place(out, spin * whirl, 0.08, 0.3)
    return saturate(out, 1.5)


def octopus_club_land(rng: np.random.Generator) -> np.ndarray:
    """A knocked-away club clattering onto the deck: it lands, bounces three
    times ever quicker and lower, the steel head tinking and the shaft
    rattling on the planks, then skids to a stop."""
    out = silence(0.7)
    for at, g in ((0.0, 1.0), (0.16, 0.6), (0.27, 0.38), (0.34, 0.22)):
        place(out, _plank_knock(rng, 0.5 * g), at, g)
        place(out, _club_tink(rng, pitch("G6"), 0.03 + 0.02 * g), at + 0.002, 0.5 * g)
        place(out, _club_tink(rng, pitch("C7"), 0.02), at + 0.018, 0.25 * g)  # the shaft's other end
    ts = times(0.25)
    skid = fft_band(noise(rng, len(ts)), 1500.0, 7000.0) * _rough(rng, len(ts), 200.0) * attack_decay(ts, 0.01, 0.07)
    place(out, _end_fade(_norm(skid)), 0.37, 0.25)
    return out


def octopus_sever(rng: np.random.Generator) -> np.ndarray:
    """A bare tentacle severed, cartoon-style: a rubber band stretched until
    it squeaks up (G5 to D6), a sharp SNAP and a rubbery 'thwup' as it flies
    off, then a splash as it drops into the sea. Funny, never gory."""
    out = silence(0.95)
    stretch = _spring(0.18, [(0.0, pitch("G5")), (0.18, pitch("D6"))], wobble=22.0, depth=0.02, harmonics=0.9)
    t = times(0.18)
    place(out, _end_fade(stretch * swell(t, 0.17, 2.0, 0.01) / (swell(t, 0.17, 2.0, 0.01).max() + 1e-9)), 0.0, 0.35)
    place(out, _squelch(rng, 0.16, 1200.0, 2400.0, q=7.0, grit=180.0), 0.0, 0.25)  # rubber creak
    at = 0.17
    place(out, _norm(click(rng, 0.004, 2000.0, 12000.0)), at, 1.0)
    place(out, _slap(rng, 0.03, 1200.0, 8000.0, 0.006), at, 0.9)
    tw = times(0.14)
    thwup = osc(sweep(1400.0, 220.0, len(tw)), len(tw)) * attack_decay(tw, 0.001, 0.04)
    place(out, _end_fade(thwup), at, 0.7)
    place(out, _spring(0.3, [(0.0, pitch("D4")), (0.3, pitch("A3"))], wobble=9.0, depth=0.08), at + 0.02, 0.35)
    sp = 0.5
    ts = times(0.42)
    place(out, body_thump(170.0, 60.0, 0.3, 0.06), sp, 0.6)
    place(out, _end_fade(fft_band(noise(rng, len(ts)), 600.0, 6000.0) * attack_decay(ts, 0.008, 0.09)), sp, 0.6)
    _sprinkle(rng, out, sp + 0.06, sp + 0.4, 9, lambda: _bubble(rng.uniform(1100, 2600), 0.05, 1.7, 0.01), 0.3, 0.2)
    return reverb(out, rng, 0.4, 0.08, wet=0.12, brightness=5000)


def octopus_heave(rng: np.random.Generator) -> np.ndarray:
    """The heave: two tentacles pull a rail down. The hull timbers groan (a
    slow stick-slip creak through the low hull, sagging in pitch), the
    rigging creaks above it in short squeaks, and the sea sloshes along
    the side as the deck tips."""
    t = times(2.2)
    n = len(t)
    out = np.zeros(n)
    groan = _creak(rng, 1.9, [(0.0, 22.0), (0.7, 38.0), (1.4, 30.0), (1.9, 18.0)], HULL_MODES, jitter=0.3)
    place(out, _end_fade(groan * swell(times(1.9), 0.45, 1.2, 0.7), 0.05), 0.0, 1.0)
    groan2 = _creak(rng, 1.2, [(0.0, 55.0), (0.6, 70.0), (1.2, 48.0)], HULL_MODES[1:], jitter=0.2)
    place(out, _end_fade(groan2 * swell(times(1.2), 0.5, 1.5, 0.4), 0.05), 0.3, 0.45)
    for at, rate in ((0.02, 160.0), (0.4, 210.0), (0.85, 180.0), (1.3, 240.0)):
        sq = _creak(rng, 0.22, [(0.0, rate), (0.22, rate * 1.25)], RIGGING_MODES, jitter=0.15)
        place(out, _end_fade(sq * swell(times(0.22), 0.1, 1.2, 0.06), 0.01), at, 0.4 * rng.uniform(0.7, 1.0))
    place(out, _sea_slosh(rng, 2.2, [(0.0, 0.0), (0.4, 0.35), (0.9, 0.9), (1.3, 0.45), (1.7, 0.75), (2.2, 0.0)]),
          0.0, 0.55)
    place(out, body_thump(70.0, 45.0, 0.8, 0.3), 0.05, 0.55)  # the weight of the ship shifting
    return out


def octopus_ink_spit(rng: np.random.Generator) -> np.ndarray:
    """It spits an ink blob: a throaty hock (a gurgling squelch drawn up
    through the siphon), then a fat wet PTOO as the glob leaves its beak and
    a rising airy wobble as it arcs away."""
    out = silence(0.62)
    place(out, _squelch(rng, 0.16, 300.0, 700.0, q=4.0, grit=55.0), 0.0, 0.55)  # drawing it up
    place(out, _squelch(rng, 0.1, 900.0, 1500.0, q=3.5, grit=90.0), 0.12, 0.6)
    place(out, _slap(rng, 0.05, 300.0, 3500.0, 0.015), 0.2, 0.9)  # the PTOO
    place(out, body_thump(160.0, 90.0, 0.12, 0.03), 0.2, 0.55)
    t = times(0.36)
    arc = svf_bandpass(noise(rng, len(t)), sweep(700.0, 1600.0, len(t)), 2.5) * swell(t, 0.1, 1.0, 0.18)
    place(out, _norm(arc), 0.24, 0.22)
    return out


def octopus_ink(rng: np.random.Generator) -> np.ndarray:
    """The ink blob lands ('the rough'): a broad, heavy wet SPLAT on the
    planks, the puddle spreading out with a thick slither, and a few drips
    and bubbles."""
    out = silence(0.7)
    place(out, _slap(rng, 0.1, 350.0, 5000.0, 0.03), 0.0, 1.0)
    place(out, body_thump(180.0, 70.0, 0.22, 0.05), 0.0, 0.7)
    place(out, _squelch(rng, 0.22, 1400.0, 500.0, q=3.0, grit=110.0), 0.01, 0.6)
    place(out, _squelch(rng, 0.3, 600.0, 300.0, q=2.5, grit=40.0), 0.08, 0.3)  # spreading out
    _sprinkle(rng, out, 0.1, 0.5, 6, lambda: _bubble(rng.uniform(900, 2000), 0.04, 1.4, 0.008), 0.35, 0.25)
    return out


def octopus_regrip(rng: np.random.Generator) -> np.ndarray:
    """A bare tentacle fishes a fresh club out of the caddy bag: clubs
    rattling against each other in the bag (steel tinks and shaft knocks,
    muffled by the bag), then a suction POP as the suckers close on the grip."""
    out = silence(0.85)
    rattle = silence(0.55)
    at = 0.0
    while at < 0.42:
        place(rattle, _club_tink(rng, rng.choice(pentatonic_run("A6", "D7")), 0.025), at, rng.uniform(0.3, 0.7))
        if rng.uniform() < 0.5:
            place(rattle, wood_tok(rng.uniform(500.0, 800.0), 0.08, 0.01), at + 0.005, 0.4)
        at += rng.uniform(0.025, 0.07)
    t = times(0.55)
    rattle += 0.25 * _norm(fft_band(noise(rng, len(t)), 300.0, 2500.0)) * _rough(rng, len(t), 40.0) * swell(t, 0.2, 1.0, 0.15)
    place(out, fft_band(rattle, high=6500.0) * swell(t, 0.12, 1.0, 0.25), 0.0, 0.8)
    pop_at = 0.55
    tp = times(0.12)
    pop = osc(sweep(260.0, 1100.0, len(tp)), len(tp)) * attack_decay(tp, 0.002, 0.025)
    place(out, _end_fade(pop), pop_at, 1.0)
    place(out, _norm(click(rng, 0.004, 1200.0, 6000.0)), pop_at, 0.6)
    place(out, _squelch(rng, 0.08, 700.0, 1300.0, q=5.0, grit=100.0), pop_at - 0.06, 0.35)
    return out


def octopus_stunned(rng: np.random.Generator) -> np.ndarray:
    """Stunned: its head flops onto the deck (a heavy, wet, rubbery thud that
    the planks ring with) and dizzy bubbles float round it, a woozy circle of
    plips (D6 F6 A6 G6 C7...) with a slow wobble."""
    out = silence(1.9)
    place(out, _plank_knock(rng, 1.0), 0.0, 1.0)
    place(out, body_thump(130.0, 50.0, 0.5, 0.12), 0.0, 0.6)
    place(out, _slap(rng, 0.08, 400.0, 4000.0, 0.02), 0.0, 0.8)
    place(out, _squelch(rng, 0.18, 700.0, 350.0, q=3.0, grit=60.0), 0.03, 0.5)
    place(out, _plank_knock(rng, 0.6), 0.16, 0.35)  # a little bounce of the mantle
    at = 0.4
    for i, note in enumerate(DIZZY_BUBBLES):
        f = pitch(note)
        tb = times(0.16)
        wobble = 1 + 0.015 * np.sin(2 * np.pi * 7.0 * tb)  # woozy, but still on the note
        fb = f * wobble * (1 + 0.25 * np.exp(-tb / 0.005))  # each bubble swoops down into its note
        bub = (osc(fb, len(tb)) + 0.2 * osc(2 * fb, len(tb))) * attack_decay(tb, 0.004, 0.05)
        place(out, _end_fade(bub), at, 0.6 * (1 - 0.05 * i))
        at += 0.13 + 0.02 * np.sin(i)
    return reverb(out, rng, 0.5, 0.12, wet=0.15, brightness=5000)


def octopus_defeated(rng: np.random.Generator) -> np.ndarray:
    """Defeated: it slides back off the rail into the sea. A long sliding
    squelch of suckers letting go of wood (squeaks and wet pops), a big
    plunge, then a long sinking gurgle: bubbles that grow lower and sparser
    as it goes down, ending on one last plop."""
    t = times(3.0)
    n = len(t)
    out = np.zeros(n)
    place(out, _squelch(rng, 0.9, 1600.0, 500.0, q=5.0, grit=140.0), 0.0, 0.7)
    for k, at in enumerate(np.sort(rng.uniform(0.05, 0.8, 7))):
        tp = times(0.05)
        f = rng.uniform(600.0, 1100.0)
        place(out, _end_fade(osc(sweep(f * 0.6, f, len(tp)), len(tp)) * attack_decay(tp, 0.001, 0.012)), at, 0.4)
    place(out, _creak(rng, 0.5, [(0.0, 220.0), (0.5, 120.0)], RIGGING_MODES), 0.2, 0.15)  # the rail giving a squeak
    sp = 0.85
    place(out, body_thump(150.0, 45.0, 0.6, 0.15), sp, 1.0)
    tw = times(0.6)
    place(out, _end_fade(fft_band(noise(rng, len(tw)), 400.0, 5000.0) * attack_decay(tw, 0.01, 0.14)), sp, 0.7)
    # the gurgle: bubbles sinking lower and sparser
    at = sp + 0.15
    while at < 2.75:
        depth = (at - sp) / (2.75 - sp)
        f = rng.uniform(700.0, 1300.0) * (1 - 0.65 * depth)
        place(out, _bubble(f, 0.07, 1.5, 0.018), at, 0.5 * (1 - 0.6 * depth))
        at += rng.exponential(0.04 + 0.12 * depth) + 0.015
    tg = times(1.9)
    burble = fft_band(noise(rng, len(tg)), 80.0, 600.0) * _rough(rng, len(tg), 18.0) * attack_decay(tg, 0.1, 0.7)
    place(out, _end_fade(_norm(burble), 0.1), sp + 0.1, 0.35)
    place(out, _bubble(pitch("D4"), 0.12, 1.4, 0.03), 2.72, 0.6)  # the last plop
    return out


# Round 2 (docs/boss-octopus.md, "Round 2"): teaching the clash, caddy crabs,
# tee shots and barrels, the back nine, and the Junk's ship life (`junk_*`).

CRAB_CLICK_BAND = (1800.0, 5500.0)   # Hz: a crab's shell-and-claw clicks on wood
CRAB_SHELL_HZ = 620.0                # the hollow shell's 'bonk' note
BARREL_MODES = [(140.0, 0.06), (310.0, 0.045), (560.0, 0.03), (980.0, 0.022), (1650.0, 0.016), (2450.0, 0.01)]  # a hollow cask
CRATE_MODES = [(120.0, 0.05), (260.0, 0.04), (470.0, 0.025), (820.0, 0.02), (1500.0, 0.014), (2300.0, 0.008)]  # a cargo crate
CRATE_SLIDE_SECONDS = 1.0            # junk_crate_slide's loop length
BACK_NINE_BEAT = 0.139               # s: one eighth of the octopus music (216 eighths a minute)
TINK_LEVEL_DB = -2.0                 # under the target: a blocked strike must not sound like a reward
CLASH_RING_LEVEL_DB = -14.0          # far under the target: a tick that never masks the clash
SAILOR_COUNT = 7                     # voices in the sailors' murmur-cheer


def _ring(x: np.ndarray, modes: list[tuple[float, float]]) -> np.ndarray:
    """Circular convolution with a modal body, the same length as `x`, so a
    loop rung through it stays seamless."""
    ir = _modes_ir(modes, len(x) / SR)
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir), len(x))


def _shell_click(rng: np.random.Generator, bright: float = 1.0) -> np.ndarray:
    """One crab foot or claw tip on the deck: a tiny hard click with a hint of
    hollow shell under it."""
    x = silence(0.03)
    low, high = CRAB_CLICK_BAND
    place(x, _norm(click(rng, 0.003, low * bright, high)), 0.0, 1.0)
    t = times(0.03)
    place(x, osc(rng.uniform(1800, 2600) * bright, len(t)) * decay(t, 0.004), 0.0, 0.4)
    return _end_fade(x, 0.004)


def _skitter(rng: np.random.Generator, dest: np.ndarray, start: float, end: float, rate: float, gain: float) -> None:
    """Little legs pattering: clicks in quick, uneven pairs (left legs, right
    legs) between start and end s, about `rate` pairs a second."""
    at = start
    while at < end:
        g = gain * rng.uniform(0.55, 1.0)
        place(dest, _shell_click(rng, rng.uniform(0.85, 1.2)), at, g)
        place(dest, _shell_click(rng, rng.uniform(0.85, 1.2)), at + rng.uniform(0.012, 0.022), g * 0.7)
        at += rng.uniform(0.6, 1.4) / rate


def _hollow_knock(rng: np.random.Generator, modes: list[tuple[float, float]], weight: float,
                  duration: float = 0.45) -> np.ndarray:
    """A hollow wooden body (a barrel, a crate) struck: a crack, a thump and
    the body's modes ringing; `weight` 0..1 deepens and lengthens it."""
    x = silence(duration)
    exc = silence(duration)
    place(exc, _norm(click(rng, 0.005, 300.0, 5000.0)), 0.0, 1.0)
    place(x, _norm(_resonate(exc, modes, duration)), 0.0, 1.0)
    place(x, body_thump(150.0 + 80 * (1 - weight), 55.0, duration, 0.03 + 0.07 * weight), 0.0, 0.3 + 0.3 * weight)
    place(x, _slap(rng, 0.05, 700.0, 4000.0, 0.012), 0.0, 0.7)  # the staves' woody crack, where the ear listens
    place(x, _norm(click(rng, 0.004, 1200.0, 9000.0)), 0.0, 0.5)
    return _end_fade(x, 0.03)


def _hoop_rattle(rng: np.random.Generator, duration: float) -> np.ndarray:
    """The iron hoops buzzing loose on the staves: a dull, quick metal chatter."""
    x = silence(duration)
    at = 0.0
    while at < duration * 0.8:
        place(x, _ping(rng.uniform(900, 1400), ANVIL_MODES, 0.08, 0.008), at, rng.uniform(0.3, 1.0) * (1 - at / duration))
        at += rng.uniform(0.012, 0.03)
    return _norm(fft_band(x, high=5000.0))


def _barrel_flight(rng: np.random.Generator, duration: float, f_start: float, f_end: float) -> np.ndarray:
    """A barrel tumbling through the air: a whoosh that falls away, pulsing as
    it turns end over end."""
    tumble = 0.6 + 0.4 * np.sin(2 * np.pi * 9.0 * times(duration)) ** 2
    return _recede(rng, duration, f_start, f_end, q=1.8, attack=0.015, tc=duration * 0.35) * tumble


def _small_splash(rng: np.random.Generator, size: float) -> np.ndarray:
    """Something into the sea, `size` 0..1: a plunge, a white splash and plips."""
    d = 0.35 + 0.5 * size
    x = silence(d)
    t = times(d)
    place(x, body_thump(260.0 - 100 * size, 60.0, d, 0.03 + 0.08 * size), 0.0, 0.6 + 0.4 * size)
    tb = times(0.1)
    place(x, _end_fade(osc(sweep(400.0 - 150 * size, 1100.0, len(tb)), len(tb)) * attack_decay(tb, 0.002, 0.03)), 0.0, 0.5)
    place(x, fft_band(noise(rng, len(t)), 700.0, 7000.0) * attack_decay(t, 0.008, 0.05 + 0.1 * size), 0.0, 1.0)
    _sprinkle(rng, x, 0.06, d * 0.8, 4 + int(8 * size), lambda: _bubble(rng.uniform(1100, 2800), 0.05, 1.7, 0.01),
              0.35, 0.2 + 0.2 * size)
    return _end_fade(x, 0.05)


def octopus_tink(rng: np.random.Generator) -> np.ndarray:
    """A strike bounces off an armed tentacle or the head outside an opening:
    the opposite of a hit. A dull, deadened 'tunk' of steel (a damped clank
    with no wood and no thump, its brightness filtered away), then a limp
    little 'bwoop' sagging from D5 to A4, like a deflating shrug. Nothing rings."""
    out = silence(0.36)
    clank = _ping(pitch("A5") * rng.uniform(0.99, 1.01), ANVIL_MODES, 0.12, 0.012)
    place(out, fft_band(clank, high=2200.0), 0.0, 1.0)
    place(out, _norm(click(rng, 0.003, 600.0, 2500.0)), 0.0, 0.5)
    t = times(0.24)
    f = vx.curve([(0.0, pitch("D5")), (0.05, pitch("D5")), (0.24, pitch("A4"))], len(t), log=True)
    sag = (osc(f, len(t)) + 0.25 * osc(2 * f, len(t))) * swell(t, 0.03, 1.0, 0.09)
    place(out, _end_fade(sag, 0.03), 0.07, 0.4)
    return out


def octopus_clash_ring(rng: np.random.Generator) -> np.ndarray:
    """The timing ring closes on the club: one tiny glassy tick on C8, 60 ms
    long and well above the clash's clang, so it marks the moment without
    masking it."""
    t = times(0.06)
    tick = (osc(pitch("C8"), len(t)) + 0.3 * osc(pitch("C8") * 2.42, len(t))) * attack_decay(t, 0.001, 0.009)
    out = _norm(tick)
    place(out, _norm(click(rng, 0.0015, 5000.0, 12000.0)), 0.0, 0.3)
    return out


def octopus_crab_out(rng: np.random.Generator) -> np.ndarray:
    """A caddy crab scrambles out of the bag: a rustle of the bag's canvas, a
    clink of the club it grabs, then a skitter of quick, uneven claw-clicks
    running off."""
    out = silence(0.62)
    t = times(0.14)
    place(out, _norm(fft_band(noise(rng, len(t)), 600.0, 4000.0) * _rough(rng, len(t), 80.0)) * swell(t, 0.04, 1.0, 0.04),
          0.0, 0.45)
    place(out, _club_tink(rng, pitch("D7"), 0.025), 0.06, 0.35)
    _skitter(rng, out, 0.1, 0.55, 14.0, 0.9)
    return out * np.clip((0.62 - times(0.62)) / 0.25, 0.3, 1.0)  # it runs off along the rail


def octopus_crab_hit(rng: np.random.Generator) -> np.ndarray:
    """A crab is struck: a cartoon BONK on its shell (a hollow note falling a
    little, over a click), a 'whee' squeak as it spins away, and the club
    clinking free."""
    out = silence(0.45)
    t = times(0.2)
    f = CRAB_SHELL_HZ * (1 + 0.5 * np.exp(-t / 0.01))
    bonk = (osc(f, len(t)) + 0.5 * osc(2.7 * f, len(t)) * decay(t, 0.02)) * attack_decay(t, 0.001, 0.05)
    place(out, _end_fade(bonk, 0.02), 0.0, 1.0)
    place(out, _norm(click(rng, 0.003, 1500.0, 8000.0)), 0.0, 0.7)
    place(out, wood_tok(1300.0, 0.08, 0.01), 0.0, 0.35)
    tq = times(0.16)
    squeak = osc(vx.curve([(0.0, 1900.0), (0.16, 2900.0)], len(tq), log=True), len(tq)) * swell(tq, 0.04, 1.0, 0.05)
    place(out, _end_fade(squeak, 0.02), 0.07, 0.3)
    place(out, _club_tink(rng, pitch("A6"), 0.03), 0.12, 0.3)
    return out


def octopus_crab_overboard(rng: np.random.Generator) -> np.ndarray:
    """A struck crab sails over the rail: a tiny falling squeal (a squeaky
    'eeeee' sliding from A6 down to D5 with a frantic flutter) and a small
    splash at 0.85 s."""
    out = silence(1.35)
    t = times(0.85)
    f = vx.curve([(0.0, pitch("A6")), (0.15, pitch("A6")), (0.85, pitch("D5"))], len(t), log=True)
    f = f * (1 + 0.025 * np.sin(2 * np.pi * 16.0 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    squeal = (np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)) * attack_decay(t, 0.02, 0.6)
    place(out, _end_fade(squeal * np.clip((0.85 - t) / 0.05, 0, 1)), 0.0, 0.6)
    place(out, _small_splash(rng, 0.35), 0.85, 1.0)
    return out


def octopus_crab_delivered(rng: np.random.Generator) -> np.ndarray:
    """A crab hands the club over: two clicks of its claws and a smug
    little clink-clink of steel (G6, then D7), the 'there you are, sir'."""
    out = silence(0.55)
    place(out, _shell_click(rng), 0.0, 0.6)
    place(out, _shell_click(rng, 1.15), 0.05, 0.5)
    place(out, _club_tink(rng, pitch("G6"), 0.05), 0.12, 0.8)
    place(out, _club_tink(rng, pitch("D7"), 0.07), 0.24, 0.9)
    return out


def octopus_tee_up(rng: np.random.Generator) -> np.ndarray:
    """It tees up a barrel at the stern: a wooden tee tapped into the deck
    (two quick taps), then the barrel set on it, a hollow thunk with the
    hoops settling and a little wobble."""
    out = silence(0.75)
    place(out, wood_tok(1500.0, 0.06, 0.008), 0.0, 0.5)
    place(out, wood_tok(1450.0, 0.06, 0.008), 0.09, 0.6)
    place(out, _hollow_knock(rng, BARREL_MODES, 0.55), 0.22, 1.0)
    place(out, _hoop_rattle(rng, 0.14), 0.23, 0.2)
    place(out, _hollow_knock(rng, BARREL_MODES, 0.2, 0.25), 0.42, 0.3)  # the wobble settling
    return saturate(out, 1.6)


def octopus_fore(rng: np.random.Generator) -> np.ndarray:
    """'Fore!': the drive. A heavy downswing whoosh, then a huge THWACK of a
    driver on a wooden barrel (a sharp crack, the cask's modes ringing hard,
    a deep thump, saturated), and the barrel tumbling away down the lane."""
    out = silence(1.15)
    place(out, _swish(rng, 0.22, 400.0, 2800.0, q=1.8, peak_at=0.85), 0.0, 0.6)
    at = 0.2
    place(out, _norm(click(rng, 0.004, 1500.0, 12000.0)), at, 1.0)
    place(out, _slap(rng, 0.03, 800.0, 7000.0, 0.006), at, 0.9)
    place(out, _hollow_knock(rng, BARREL_MODES, 0.9, 0.5), at, 1.0)
    place(out, wood_tok(820.0, 0.15, 0.03), at, 0.7)
    place(out, body_thump(180.0, 50.0, 0.4, 0.09), at, 0.8)
    place(out, _barrel_flight(rng, 0.85, 2400.0, 500.0), at + 0.03, 0.35)
    return saturate(out, 1.8)


def octopus_barrel_hit(rng: np.random.Generator) -> np.ndarray:
    """A driven barrel bowls a fighter over: a hollow barrel BOOM against
    the body (a slap and a thump, the cask ringing) and the hoops rattling."""
    out = silence(0.55)
    place(out, _hollow_knock(rng, BARREL_MODES, 1.0, 0.5), 0.0, 1.0)
    place(out, _slap(rng, 0.05, 500.0, 5000.0, 0.014), 0.0, 0.7)
    place(out, _hoop_rattle(rng, 0.22), 0.01, 0.3)
    return saturate(out, 2.0)


def octopus_barrel_returned(rng: np.random.Generator) -> np.ndarray:
    """A fighter golfs a barrel back: the satisfying 'thock' of a clean
    strike (a crisp, bright wood tok on C6 over a tight thump, much cleaner
    than the octopus's drive), a bright two-note 'good shot' ping (G6, D7) and
    the barrel whooshing away up towards its face."""
    out = silence(0.8)
    place(out, wood_tok(pitch("C6"), 0.14, 0.03), 0.0, 1.0)
    place(out, _norm(click(rng, 0.003, 2000.0, 10000.0)), 0.0, 0.8)
    place(out, body_thump(220.0, 90.0, 0.2, 0.035), 0.0, 0.6)
    place(out, _hollow_knock(rng, BARREL_MODES, 0.4, 0.3), 0.0, 0.45)
    place(out, _ping(pitch("G6"), RING_BELL_MODES, 0.4, 0.08), 0.03, 0.22)
    place(out, _ping(pitch("D7"), RING_BELL_MODES, 0.5, 0.1), 0.1, 0.22)
    t = times(0.55)
    rise = svf_bandpass(noise(rng, len(t)), sweep(600.0, 3200.0, len(t)), 2.0) * swell(t, 0.12, 1.0, 0.15)
    place(out, _norm(rise), 0.05, 0.3)
    return out


def octopus_barrel_swat(rng: np.random.Generator) -> np.ndarray:
    """A goalie tentacle swats a golfed-back barrel away with its club: a
    sharp steel-on-cask WHACK (a club's clink over a hollow barrel knock), a
    rubbery tentacle slap, and the barrel whooshing off the other way."""
    out = silence(0.75)
    place(out, _norm(click(rng, 0.004, 1500.0, 11000.0)), 0.0, 0.9)
    place(out, _ping(pitch("A5"), RING_BELL_MODES, 0.25, 0.05), 0.0, 0.3)  # the club face
    place(out, _hollow_knock(rng, BARREL_MODES, 0.9, 0.45), 0.0, 1.0)
    place(out, _slap(rng, 0.06, 300.0, 3000.0, 0.02), 0.01, 0.45)
    place(out, _barrel_flight(rng, 0.45, 2200.0, 700.0), 0.06, 0.35)
    return saturate(out, 1.6)


def octopus_barrel_smash(rng: np.random.Generator) -> np.ndarray:
    """A golfed-back barrel bursts on its face, cartoon-style: a big CRUNCH
    (a crack and a hollow boom over a wet slap of the face), then staves
    clattering everywhere (a scatter of wood toks, ever sparser), a loose
    hoop boinging and rattling away."""
    out = silence(1.3)
    place(out, _norm(click(rng, 0.006, 800.0, 12000.0)), 0.0, 1.0)
    place(out, _hollow_knock(rng, BARREL_MODES, 1.0, 0.5), 0.0, 1.0)
    t = times(0.12)
    crunch = fft_band(noise(rng, len(t)), 500.0, 8000.0) * _rough(rng, len(t), 600.0) * attack_decay(t, 0.001, 0.035)
    place(out, _norm(crunch), 0.0, 0.8)
    place(out, _squelch(rng, 0.12, 900.0, 400.0, q=3.0, grit=80.0), 0.01, 0.45)
    at = 0.08
    while at < 1.0:
        f = rng.uniform(500.0, 1800.0)
        place(out, wood_tok(f, 0.09, rng.uniform(0.008, 0.02)), at, 0.55 * (1.1 - at) * rng.uniform(0.5, 1.0))
        at += rng.exponential(0.035 + 0.08 * at) + 0.012
    place(out, _spring(0.5, [(0.0, 420.0), (0.5, 330.0)], wobble=11.0, depth=0.06, harmonics=0.7), 0.18, 0.25)
    place(out, _hoop_rattle(rng, 0.5), 0.55, 0.12)  # the hoop rolling away
    return saturate(out, 1.8)


def octopus_barrel_overboard(rng: np.random.Generator) -> np.ndarray:
    """A barrel rolls off the deck: one last knock on the rail, a short
    tumble through the air (a falling whoosh) and a big hollow splash with a
    glug as it bobs."""
    out = silence(1.3)
    place(out, _hollow_knock(rng, BARREL_MODES, 0.6, 0.35), 0.0, 0.8)
    place(out, _barrel_flight(rng, 0.4, 1800.0, 600.0), 0.05, 0.3)
    place(out, _small_splash(rng, 1.0), 0.42, 1.0)
    for k, at in enumerate((0.85, 0.95, 1.03)):
        place(out, _bubble(380.0 - 40 * k, 0.09, 1.5, 0.025), at, 0.4)  # the glug
    return out


def _reed(freq: float, duration: float, rng: np.random.Generator, trill_to: float | None = None,
          trill_rate: float = 13.0) -> np.ndarray:
    """The squeezebox of the octopus's music: two bright free reeds 13 cents
    apart (the musette's beating) and a soft reed an octave down, with a
    breathing bellows envelope; an optional trill up to `trill_to`."""
    t = times(duration)
    n = len(t)
    f = np.full(n, freq)
    if trill_to:
        f = np.where(np.sin(2 * np.pi * trill_rate * t) > 0, trill_to, freq)
        f = fft_band(f - f.mean(), high=200.0) + f.mean()
    out = np.zeros(n)
    for detune, level in ((-6.5, 1.0), (6.5, 0.8), (-1200.0, 0.45)):
        ratio = 2 ** (detune / 1200)
        ph = 2 * np.pi * np.cumsum(f * ratio) / SR + rng.uniform(0, 6.28)
        for k in range(1, 16):
            if k * freq * ratio > 9000:
                break
            out += level * np.sin(k * ph) / k ** 1.1 * (0.6 if k % 2 == 0 else 1.0)
    bellows = np.clip(t / 0.02, 0, 1) * (1 + 0.05 * np.sin(2 * np.pi * 1.5 * t)) * np.clip((duration - t) / 0.03, 0, 1)
    return fft_band(out, 150.0, 6000.0) * bellows


def octopus_back_nine(rng: np.random.Generator) -> np.ndarray:
    """The back nine (the Interlude): a posh-but-menacing 'second half'
    flourish in G shang (G A C D F), as in the octopus's music. A ship's bell
    rings twice ('ding-ding': the turn), the squeezebox minces up the Tiger
    call's head G4 A4 C5 D5 to a trilled F5 (a raised little finger), then
    the menace: a low taiko and gong on G under a dark G-D squeezebox drone
    and the call's tail sinking C4 A3 G3, swelling and fading."""
    total = 3.0
    b = BACK_NINE_BEAT
    left, right = silence(total), silence(total)

    def put(sound: np.ndarray, at: float, gain: float, position: float) -> None:
        lr = pan(sound, position)
        place(left, lr[:, 0], at, gain)
        place(right, lr[:, 1], at, gain)

    for at in (0.0, 0.24):  # the ship's bell: the turn
        put(_ping(pitch("G5"), RING_BELL_MODES, 1.3, 0.45), at, 0.45, 0.3)
    for i, note in enumerate(("G4", "A4", "C5", "D5")):
        at = 0.52 + i * b
        put(_reed(pitch(note), b * 1.05, rng), at, 0.32, -0.2)
        put(guzheng(pitch(note), 0.5, rng, tau=0.25), at, 0.25, 0.25)
    top = 0.52 + 4 * b
    put(_reed(pitch("F5"), 0.6, rng, trill_to=pitch("G5")), top, 0.32, -0.2)
    put(guzheng(pitch("F5"), 0.9, rng, tau=0.4), top, 0.25, 0.25)

    low = top + 0.62  # the menace
    put(taiko(rng, 62.0, 1.3, 0.35), low, 0.9, 0.0)
    put(opera_gong(pitch("G2"), 1.6, pitch("D3"), 0.08, 0.7), low, 0.35, -0.15)
    t = times(total - low)
    drone = sum(_reed(pitch(nm), total - low, rng) for nm in ("G2", "D3", "G3"))
    put(drone * swell(t, 0.5, 1.0, 0.5) * (1 + 0.15 * np.sin(2 * np.pi * 6.0 * t)), low, 0.12, -0.3)
    for note, at, beats in (("C4", 0.12, 2), ("A3", 0.12 + 2 * b, 1), ("G3", 0.12 + 3 * b, 6)):
        put(_reed(pitch(note), min(beats * b, total - low - at - 0.02), rng), low + at, 0.3, 0.2)
    return stereo_reverb(stereo(left, right), rng, 1.2, 0.3, 0.25, 5000.0)


# The Junk's ship life: cosmetic, client-only sounds (the arena-builder's
# crates, gulls, waves and sailors). Levelled like the Boss's cues.

def junk_crate_slide(rng: np.random.Generator) -> np.ndarray:
    """A cargo crate sliding on the tilted deck: a gritty wooden scrape
    (stick-slip jerks at about 60 a second through the crate's hollow body,
    over grainy friction noise). A seamless loop (circular filters and
    resonance, surges that complete within the loop)."""
    n = int(round(CRATE_SLIDE_SECONDS * SR))
    grit = fft_band(noise(rng, n), 400.0, 5000.0) * _rough(rng, n, 120.0)
    jerks = np.zeros(n)
    k = 0.0
    while k < n:
        jerks[int(k)] = rng.uniform(0.4, 1.0)
        k += SR / (60.0 * rng.uniform(0.8, 1.25))
    surge = 0.75 + 0.25 * np.cos(2 * np.pi * 3.0 * np.arange(n) / n)  # three surges a loop
    return (_norm(_ring(jerks, CRATE_MODES)) + 0.5 * _norm(grit)) * surge


def junk_crate_thud(rng: np.random.Generator) -> np.ndarray:
    """A sliding crate slams into the mast or the rail: a heavy hollow box
    thud, the planks ringing under it and the cargo inside rattling."""
    out = silence(0.6)
    place(out, _hollow_knock(rng, CRATE_MODES, 1.0, 0.5), 0.0, 1.0)
    place(out, _plank_knock(rng, 0.8), 0.0, 0.6)
    at = 0.02
    while at < 0.25:
        place(out, wood_tok(rng.uniform(700.0, 1400.0), 0.05, 0.006), at, 0.25 * (1 - at / 0.3))
        at += rng.uniform(0.015, 0.04)
    return saturate(out, 2.0)


def _gull_call(rng: np.random.Generator, duration: float, f_pts: list[tuple[float, float]]) -> np.ndarray:
    """One gull 'kyow': a harsh, nasal voice (rich harmonics through a
    reedy formant) gliding along f_pts, with a rasp."""
    n = int(round(duration * SR))
    f0 = vx.curve(f_pts, n, log=True)
    formants = [(2400.0, 900.0, 1.0), (4200.0, 1200.0, 0.5)]
    voice = vx.formant_voice(f0, formants, rng, tilt=0.6, jitter=0.02, growl=0.5, growl_rate=60.0)
    t = times(duration)
    return _end_fade(_norm(voice) * attack_decay(t, 0.015, duration * 0.4), 0.02)


def junk_gull(rng: np.random.Generator) -> np.ndarray:
    """A gull circling overhead: a long 'kyaaow' then two short 'kyow-kyow's."""
    out = silence(1.0)
    place(out, _gull_call(rng, 0.38, [(0.0, 700.0), (0.08, 1150.0), (0.38, 640.0)]), 0.0, 1.0)
    place(out, _gull_call(rng, 0.16, [(0.0, 760.0), (0.05, 1100.0), (0.16, 700.0)]), 0.48, 0.75)
    place(out, _gull_call(rng, 0.18, [(0.0, 740.0), (0.05, 1060.0), (0.18, 660.0)]), 0.68, 0.65)
    return out


def junk_gull_scatter(rng: np.random.Generator) -> np.ndarray:
    """Gulls scatter at a big hit: a flurry of wing-flaps (soft band-passed
    bursts from five birds, fast then thinning out) and a few alarmed squawks."""
    out = silence(1.3)
    for _ in range(5):
        at = rng.uniform(0.0, 0.08)
        rate = rng.uniform(9.0, 13.0)
        g = rng.uniform(0.5, 1.0)
        while at < 1.0:
            t = times(0.06)
            flap = fft_band(noise(rng, len(t)), 300.0, 3500.0) * swell(t, 0.015, 1.2, 0.015)
            place(out, _end_fade(flap, 0.01), at, g * np.exp(-at / 0.45))
            at += 1.0 / rate * rng.uniform(0.9, 1.1)
    for at, top in ((0.05, 1250.0), (0.2, 1100.0), (0.38, 1320.0)):
        place(out, _gull_call(rng, 0.14, [(0.0, top * 0.7), (0.04, top), (0.14, top * 0.6)]), at, 0.35)
    return out


def junk_wave_crash(rng: np.random.Generator) -> np.ndarray:
    """A wave slops over the low rail: a rising rush, the crash at 0.35 s (a
    broad white burst, a thump and a slap on the planks), then water running
    off the deck with plips."""
    total = 1.9
    n = int(round(total * SR))
    out = np.zeros(n)
    rush = fft_band(noise(rng, n), 200.0, 2500.0) * vx.curve([(0.0, 0.0), (0.3, 0.5), (0.4, 0.0), (total, 0.0)], n) ** 1.5
    place(out, _norm(rush), 0.0, 0.5)
    at = 0.35
    tc = times(total - at)
    crash = fft_band(noise(rng, len(tc)), 300.0, 8000.0) * attack_decay(tc, 0.02, 0.22)
    place(out, _norm(crash), at, 1.0)
    place(out, body_thump(140.0, 55.0, 0.5, 0.1), at, 0.7)
    place(out, _slap(rng, 0.08, 400.0, 5000.0, 0.02), at + 0.02, 0.6)
    run_off = fft_band(noise(rng, len(tc)), 800.0, 6000.0) * _rough(rng, len(tc), 25.0) * attack_decay(tc, 0.2, 0.5)
    place(out, _end_fade(_norm(run_off), 0.2), at, 0.3)
    _sprinkle(rng, out, at + 0.1, total - 0.2, 14, lambda: _bubble(rng.uniform(900, 2600), 0.05, 1.6, 0.01), 0.35, 0.6)
    return out


def junk_sailor_cheer(rng: np.random.Generator) -> np.ndarray:
    """The cowering sailors cheer when the octopus is Stunned: a small crowd
    (seven voices, no words) swelling from a murmur into a rising 'aaay!',
    each voice on its own pitch, vowel and timing, with a few claps."""
    total = 1.6
    out = silence(total)
    for v in range(SAILOR_COUNT):
        start = rng.uniform(0.0, 0.18)
        d = total - start - rng.uniform(0.05, 0.3)
        m = int(round(d * SR))
        base = rng.uniform(110.0, 190.0)
        f0 = vx.curve([(0.0, base), (0.25, base * 1.05), (0.55, base * 1.6), (d, base * 1.25)], m, log=True)
        vowel = vx.vowel_track([(0.0, "ʌ"), (0.4, "e" if v % 2 else "a"), (d, "a")], m, scale=rng.uniform(0.95, 1.1))
        voice = vx.formant_voice(f0, vowel, rng, tilt=1.1, jitter=0.02, breath=0.3)
        level = vx.curve([(0.0, 0.0), (0.1, 0.25), (0.4, 0.3), (0.6, 1.0), (d - 0.3, 0.7), (d, 0.0)], m)
        place(out, _norm(voice) * level, start, rng.uniform(0.6, 1.0))
    for _ in range(9):
        place(out, _slap(rng, 0.03, 800.0, 6000.0, 0.008), rng.uniform(0.55, 1.4), rng.uniform(0.15, 0.3))
    return reverb(out, rng, 0.5, 0.12, wet=0.2, brightness=4500)


def octopus_grip(rng: np.random.Generator) -> np.ndarray:
    """A tentacle rises out of the sea and slaps its grip onto the rail: a
    wet, rubbery SLAP (a broad slap and a fleshy 'thwap' falling in pitch)
    on wood (a knock rung through the hull timbers), the suckers clamping
    with a squelch and a little suction 'tchk', then seawater dripping."""
    out = silence(0.45)
    place(out, _slap(rng, 0.07, 500.0, 6000.0, 0.018), 0.0, 1.0)
    t = times(0.12)
    thwap = osc(sweep(520.0, 180.0, len(t)), len(t)) * attack_decay(t, 0.001, 0.03)
    place(out, _end_fade(thwap, 0.02), 0.0, 0.7)
    knock = silence(0.3)
    place(knock, _norm(click(rng, 0.004, 300.0, 4000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(knock, HULL_MODES, 0.3)), 0.0, 0.6)
    place(out, body_thump(200.0, 70.0, 0.2, 0.04), 0.0, 0.5)
    place(out, _squelch(rng, 0.12, 1300.0, 700.0, q=4.0, grit=120.0), 0.02, 0.45)
    tp = times(0.06)
    place(out, _end_fade(osc(sweep(900.0, 1700.0, len(tp)), len(tp)) * attack_decay(tp, 0.001, 0.012)), 0.1, 0.35)
    _sprinkle(rng, out, 0.14, 0.4, 5, lambda: _bubble(rng.uniform(1200, 2600), 0.04, 1.6, 0.008), 0.35, 0.25)
    return saturate(out, 1.8)


INK_BUBBLE_SECONDS = 2.0   # octopus_ink_bubble's loop length
INK_BLORPS = 11            # thick bubbles rising and bursting in one loop


def _blorp(rng: np.random.Generator, freq: float) -> np.ndarray:
    """One thick, viscous bubble: a slow, low 'blorp' swelling up in pitch
    (sluggish, unlike water's quick plip) and bursting with a wet pop."""
    d = rng.uniform(0.12, 0.2)
    t = times(d)
    f = freq * (1 + 0.9 * (t / d) ** 2)
    body = (osc(f, len(t)) + 0.3 * osc(2 * f, len(t))) * swell(t, d * 0.7, 1.4, d * 0.15)
    x = _end_fade(body, 0.01)
    place(x, _norm(click(rng, 0.003, 900.0, 5000.0)), d * 0.75, 0.6)  # the skin bursting
    return x


def octopus_ink_bubble(rng: np.random.Generator) -> np.ndarray:
    """The toxic ink puddle bubbling away: a slow, sticky gloop (low noise
    churning through a viscous 15 Hz grain), thick bubbles rising and
    bursting with wet pops, a few small fizzing pops, and a faint sinister
    undertone on G2 swelling and ebbing. A seamless loop: circular filters,
    sounds wrapped round the seam, turned to start on its quietest point."""
    n = int(round(INK_BUBBLE_SECONDS * SR))
    tl = np.arange(n) / SR
    gloop = fft_band(noise(rng, n), 120.0, 900.0) * _rough(rng, n, 15.0)
    out = 0.35 * _norm(gloop)
    for at in np.sort(rng.uniform(0.0, INK_BUBBLE_SECONDS, INK_BLORPS)):
        _place_wrapped(out, _norm(_blorp(rng, rng.uniform(150.0, 380.0))), at, rng.uniform(0.5, 1.0))
    for at in rng.uniform(0.0, INK_BUBBLE_SECONDS, 7):
        _place_wrapped(out, _bubble(rng.uniform(1400.0, 2600.0), 0.04, 1.5, 0.006), at, 0.25)
    ebb = 0.6 + 0.4 * np.sin(2 * np.pi * tl / INK_BUBBLE_SECONDS)  # one whole cycle a loop
    g2 = round(pitch("G2") * INK_BUBBLE_SECONDS) / INK_BUBBLE_SECONDS  # whole cycles a loop (98.0 Hz)
    out += 0.12 * (osc(g2, n) + 0.4 * osc(2 * g2, n)) * ebb
    return _loop_start(out)


def octopus_ink_sizzle(rng: np.random.Generator) -> np.ndarray:
    """A fighter stands in the toxic ink: a short acidic fizz, a dense
    crackle of tiny pops over a hiss ('tssss'), biting fast and dying away."""
    d = 0.34
    t = times(d)
    n = len(t)
    hiss = fft_band(noise(rng, n), 2000.0, 5500.0) * attack_decay(t, 0.008, 0.1)
    crackle = np.zeros(n)
    hits = rng.uniform(0.0, d * 0.85, 70)
    for at in hits:
        crackle[int(at * SR)] += rng.uniform(-1.0, 1.0) * np.exp(-at / 0.12)
    crackle = fft_band(crackle, 1200.0, 6000.0)
    out = 0.6 * _norm(hiss) + _norm(crackle)
    place(out, _bubble(900.0, 0.05, 2.0, 0.01), 0.02, 0.4)  # a little acid blister popping
    place(out, _bubble(1300.0, 0.04, 2.0, 0.008), 0.09, 0.3)
    return out


# Round 3 (docs/boss-octopus.md, "Round 3"): bare-tentacle lashes (sweep,
# slam), the grab, chip shots, crab nips and waves. Windups and warnings
# climb in pitch and loudness to a clear 'now'; pitched parts sit on the
# music's G shang (G A C D F). Fighters hit by them use `octopus_hit`.

STRETCH_NOTES = ("G4", "A4", "C5", "D5")       # the sweep's rubbery wind-up climbing
GRAB_SQUEAKS = ("G5", "A5", "C6", "D6", "F6")  # the grab's suction squeaks, the circle tightening
CHIP_TICKS = ("G6", "A6", "D7")                # the putter's waggle ticks
CHIP_GOOD_SHOT = ("D6", "G6", "D7")            # a returned chip's bright 'good shot' arpeggio
FREE_BOING = (("G5", 0.0), ("D6", 0.25))       # the freed fighter springing loose


def _suction_pop(rng: np.random.Generator, f_start: float, f_end: float, duration: float = 0.06) -> np.ndarray:
    """A sucker letting go or clamping: a sine gliding f_start -> f_end with a
    wet click on it."""
    t = times(duration)
    pop = osc(sweep(f_start, f_end, len(t)), len(t)) * attack_decay(t, 0.001, duration * 0.25)
    x = _end_fade(pop, 0.01)
    place(x, _norm(click(rng, 0.002, 1500.0, 7000.0)), 0.0, 0.4)
    return x


def _climb(notes: tuple[str, ...], duration: float, wobble: float = 6.0) -> np.ndarray:
    """A rubbery tone gliding up through `notes` (evenly spaced) and swelling
    to its loudest at the end: the 'it's coming' of a Telegraph."""
    t = times(duration)
    pts = [(duration * k / (len(notes) - 1), pitch(nt)) for k, nt in enumerate(notes)]
    f = vx.curve(pts, len(t), log=True) * (1 + 0.012 * np.sin(2 * np.pi * wobble * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)
    return _norm(tone * (t / duration) ** 1.6)


def octopus_sweep_windup(rng: np.random.Generator) -> np.ndarray:
    """The sweep's Telegraph: a bare tentacle drawn back like a rubber band.
    A stretching tone climbing G4 A4 C5 D5 and swelling, a squelch tightening
    under it, suckers popping off the deck ever quicker, and a rising whoosh
    that peaks at the end, the 'here it comes'."""
    d = 1.0
    out = silence(d)
    place(out, _climb(STRETCH_NOTES, d), 0.0, 0.55)
    place(out, _squelch(rng, d, 500.0, 1800.0, q=5.0, grit=70.0), 0.0, 0.35)
    for at in (0.12, 0.38, 0.58, 0.72, 0.82, 0.9):
        place(out, _suction_pop(rng, rng.uniform(500, 700), rng.uniform(1300, 1700)), at, 0.3 + 0.5 * at)
    t = times(d)
    rise = svf_bandpass(noise(rng, len(t)), sweep(300.0, 2400.0, len(t)), 1.8) * (t / d) ** 2.5
    place(out, _norm(rise), 0.0, 0.5)
    return out


def octopus_sweep(rng: np.random.Generator) -> np.ndarray:
    """The sweep: a huge wet whoosh of a whole tentacle raking across the
    deck, lower and broader than the club swing, a heavy mass going by,
    spray flying off and a slap of water at the end."""
    d = 0.85
    out = silence(d)
    t = times(0.7)
    n = len(t)
    centre = 180.0 + 2000.0 * np.sin(np.pi * np.clip(t / 0.7, 0, 1)) ** 1.4
    body = svf_bandpass(noise(rng, n), centre * 0.5, 1.2)
    crest = svf_bandpass(noise(rng, n), centre * 1.5, 2.2)
    place(out, _norm(_norm(body) + 0.7 * _norm(crest)) * swell(t, 0.32, 1.6, 0.1), 0.0, 1.0)
    place(out, body_thump(95.0, 50.0, 0.4, 0.1) * 0.6, 0.25, 1.0)
    _sprinkle(rng, out, 0.25, 0.65, 14, lambda: _bubble(rng.uniform(1100, 2800), 0.04, 1.5, 0.008), 0.35, 0.4)
    place(out, _squelch(rng, 0.14, 1600.0, 700.0, q=4.0, grit=140.0), 0.5, 0.3)
    place(out, _slap(rng, 0.08, 400.0, 5000.0, 0.02), 0.6, 0.35)
    return saturate(out, 1.4)


def octopus_slam_windup(rng: np.random.Generator) -> np.ndarray:
    """The slam's Telegraph: a tentacle rearing high. A wet squelch rising
    (the 'vowel' gliding 300 Hz to 1.8 kHz), a tone climbing D4 to D5 and
    swelling, the rigging creaking ever faster under the strain, drips falling
    off it, and a sharp suck of air at the top, the 'now'."""
    d = 0.95
    out = silence(d)
    place(out, _squelch(rng, d, 300.0, 1800.0, q=4.5, grit=60.0), 0.0, 0.5)
    place(out, _climb(("D4", "G4", "A4", "D5"), d, 4.0), 0.0, 0.5)
    place(out, _creak(rng, d, [(0.0, 20.0), (d, 80.0)], RIGGING_MODES) * (times(d) / d) ** 1.2, 0.0, 0.3)
    _sprinkle(rng, out, 0.1, 0.7, 5, lambda: _bubble(rng.uniform(900, 1800), 0.05, 1.6, 0.01), 0.3, 0.8)
    t = times(0.18)
    suck = svf_bandpass(noise(rng, len(t)), sweep(1200.0, 3800.0, len(t)), 2.5) * swell(t, 0.16, 2.0, 0.02)
    place(out, _end_fade(_norm(suck), 0.02), d - 0.2, 0.6)
    return out


def octopus_slam(rng: np.random.Generator) -> np.ndarray:
    """The slam: a deck-shaking SLAP of a tentacle on the planks. A broad wet
    slap and fleshy 'thwap', the boards and the hull timbers booming, a deep
    90 -> 35 Hz thump (the shockwave), loose things rattling, spray falling."""
    d = 0.9
    out = silence(d)
    place(out, _slap(rng, 0.09, 400.0, 7000.0, 0.022), 0.0, 1.0)
    t = times(0.14)
    place(out, _end_fade(osc(sweep(420.0, 140.0, len(t)), len(t)) * attack_decay(t, 0.001, 0.04), 0.02), 0.0, 0.7)
    place(out, _plank_knock(rng, 1.0), 0.0, 1.0)
    knock = silence(0.6)
    place(knock, _norm(click(rng, 0.006, 150.0, 3000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(knock, HULL_MODES, 0.6)), 0.0, 0.8)
    place(out, body_thump(90.0, 35.0, 0.6, 0.14), 0.0, 1.0)
    for at in rng.uniform(0.06, 0.35, 6):
        place(out, wood_tok(rng.uniform(700, 1600), 0.06, 0.01), at, rng.uniform(0.15, 0.3))
    _sprinkle(rng, out, 0.15, 0.7, 9, lambda: _bubble(rng.uniform(1000, 2600), 0.04, 1.6, 0.008), 0.3, 0.4)
    return saturate(out, 2.0)


def octopus_grab_windup(rng: np.random.Generator) -> np.ndarray:
    """The grab's Telegraph: a tentacle curling over its circle. Suction
    squeaks climbing G5 A5 C6 D6 F6, each a little sooner after the last
    (the circle tightening), over a creeping wet squelch."""
    d = 0.9
    out = silence(d)
    place(out, _squelch(rng, d, 600.0, 1300.0, q=6.0, grit=40.0) * (0.4 + 0.6 * times(d) / d), 0.0, 0.4)
    for at, note in zip((0.0, 0.28, 0.5, 0.66, 0.78), GRAB_SQUEAKS):
        f = pitch(note)
        tq = times(0.11)
        squeak = (osc(sweep(f * 0.85, f, len(tq)), len(tq)) + 0.3 * osc(sweep(f * 1.7, f * 2, len(tq)), len(tq)))
        g = 0.45 + 0.55 * (at / 0.78)
        place(out, _end_fade(squeak * swell(tq, 0.05, 1.2, 0.03), 0.02), at, g)
        place(out, _suction_pop(rng, 600.0, 1200.0, 0.04), at + 0.02, 0.25 * g)
    return out


def octopus_grab(rng: np.random.Generator) -> np.ndarray:
    """The grab lands on a fighter: a wet slap, the tentacle wrapping round
    (a squelch sliding down and the rubbery creak of a squeeze), and the
    suckers clamping, 'tchk tchk'."""
    d = 0.6
    out = silence(d)
    place(out, _slap(rng, 0.06, 500.0, 6000.0, 0.016), 0.0, 1.0)
    place(out, body_thump(180.0, 80.0, 0.2, 0.04), 0.0, 0.6)
    place(out, _squelch(rng, 0.3, 1400.0, 500.0, q=4.0, grit=110.0), 0.02, 0.7)
    place(out, _creak(rng, 0.35, [(0.0, 90.0), (0.35, 40.0)], PLANK_MODES) * decay(times(0.35), 0.15), 0.1, 0.4)
    place(out, _suction_pop(rng, 900.0, 1800.0), 0.16, 0.45)
    place(out, _suction_pop(rng, 1000.0, 2000.0), 0.24, 0.4)
    return saturate(out, 1.5)


def octopus_grab_miss(rng: np.random.Generator) -> np.ndarray:
    """The grab comes down on empty planks (someone Dodged): a flat smack on
    the deck, a splatter of spray and a little rubbery wobble, nobody in it."""
    out = silence(0.5)
    place(out, _slap(rng, 0.07, 400.0, 5000.0, 0.018), 0.0, 1.0)
    place(out, _plank_knock(rng, 0.6), 0.0, 0.9)
    place(out, _spring(0.3, [(0.0, 260.0), (0.3, 200.0)], wobble=13.0, depth=0.08, harmonics=0.3), 0.04, 0.25)
    _sprinkle(rng, out, 0.03, 0.3, 6, lambda: _bubble(rng.uniform(1200, 2600), 0.04, 1.5, 0.008), 0.3, 0.2)
    return out


def octopus_grab_free(rng: np.random.Generator) -> np.ndarray:
    """Teammates free a grabbed fighter, a reward: a big rubbery release POP
    (the suckers letting go, a sine 250 -> 1.2 kHz), a springy boing up G5 to
    D6 and a bright 'ting' on D7 with A7 over it."""
    out = silence(0.7)
    place(out, _suction_pop(rng, 250.0, 1200.0, 0.09), 0.0, 1.0)
    place(out, _slap(rng, 0.04, 800.0, 6000.0, 0.008), 0.0, 0.5)
    pts = [(at, pitch(nt)) for nt, at in FREE_BOING]
    place(out, _spring(0.4, pts, wobble=10.0, depth=0.04, harmonics=0.4), 0.05, 0.6)
    place(out, _ping(pitch("D7"), RING_BELL_MODES, 0.5, 0.1), 0.12, 0.45)
    place(out, _ping(pitch("A7"), RING_BELL_MODES, 0.4, 0.08), 0.2, 0.3)
    return out


def octopus_grab_bite(rng: np.random.Generator) -> np.ndarray:
    """The held fighter is bitten and flung: a cartoon CHOMP (two hard beak
    clacks and a crunchy snap over a thump), then a whoosh as they are tossed
    back across the deck."""
    out = silence(0.75)
    for at, f in ((0.0, 900.0), (0.07, 1100.0)):
        place(out, wood_tok(f, 0.08, 0.012), at, 0.9)
        place(out, _norm(click(rng, 0.003, 1500.0, 9000.0)), at, 0.7)
    t = times(0.08)
    crunch = fft_band(noise(rng, len(t)), 700.0, 7000.0) * _rough(rng, len(t), 500.0) * attack_decay(t, 0.001, 0.025)
    place(out, _norm(crunch), 0.07, 0.6)
    place(out, body_thump(200.0, 80.0, 0.2, 0.04), 0.07, 0.7)
    place(out, _swish(rng, 0.45, 600.0, 3000.0, q=2.0, peak_at=0.35), 0.2, 0.6)
    return saturate(out, 1.6)


def octopus_chip_aim(rng: np.random.Generator) -> np.ndarray:
    """A chip shot's Telegraph: the prim putter waggle. Two dainty little
    swishes, then three ticks of the putter face climbing G6 A6 D7, the last
    one the 'ready'."""
    out = silence(0.62)
    place(out, _swish(rng, 0.12, 1200.0, 3500.0, q=3.0), 0.0, 0.3)
    place(out, _swish(rng, 0.12, 1300.0, 3800.0, q=3.0), 0.14, 0.35)
    for at, note in zip((0.28, 0.4, 0.5), CHIP_TICKS):
        place(out, _club_tink(rng, pitch(note), 0.02 + 0.015 * (note == "D7")), at, 0.6 + 0.4 * (note == "D7"))
        place(out, wood_tok(pitch(note) / 2, 0.04, 0.006), at, 0.3)
    return out


def octopus_chip(rng: np.random.Generator) -> np.ndarray:
    """The chip: a crisp putter 'tock' on the ball (a bright wood-and-steel
    knock on D6) and the ball whizzing off."""
    out = silence(0.4)
    place(out, wood_tok(pitch("D6"), 0.1, 0.015), 0.0, 1.0)
    place(out, _club_tink(rng, pitch("A6"), 0.015), 0.0, 0.4)
    place(out, _norm(click(rng, 0.002, 2500.0, 11000.0)), 0.0, 0.7)
    place(out, _recede(rng, 0.32, 4500.0, 1800.0, q=3.0, attack=0.005, tc=0.08), 0.02, 0.35)
    return out


def octopus_chip_hit(rng: np.random.Generator) -> np.ndarray:
    """A chip shot bonks a fighter: a hard little BONK (a hollow 900 Hz note
    falling a touch, over a sharp click) and a rebound tick."""
    out = silence(0.35)
    t = times(0.15)
    f = 900.0 * (1 + 0.4 * np.exp(-t / 0.008))
    bonk = (osc(f, len(t)) + 0.4 * osc(2.6 * f, len(t)) * decay(t, 0.015)) * attack_decay(t, 0.001, 0.035)
    place(out, _end_fade(bonk, 0.02), 0.0, 1.0)
    place(out, _norm(click(rng, 0.003, 2000.0, 10000.0)), 0.0, 0.8)
    place(out, _slap(rng, 0.03, 600.0, 5000.0, 0.008), 0.0, 0.5)
    place(out, wood_tok(1600.0, 0.05, 0.008), 0.17, 0.2)
    return out


def octopus_chip_returned(rng: np.random.Generator) -> np.ndarray:
    """A fighter sends a chip back, a reward: a clean bright 'tink-tock' of a
    sweet strike, a sparkling 'good shot' arpeggio D6 G6 D7 and the ball
    whizzing away, rising, toward its face."""
    out = silence(0.65)
    place(out, wood_tok(pitch("G6"), 0.1, 0.02), 0.0, 1.0)
    place(out, _norm(click(rng, 0.002, 3000.0, 12000.0)), 0.0, 0.8)
    place(out, body_thump(260.0, 120.0, 0.12, 0.02), 0.0, 0.4)
    for k, note in enumerate(CHIP_GOOD_SHOT):
        place(out, _ping(pitch(note), RING_BELL_MODES, 0.35, 0.07), 0.04 + 0.06 * k, 0.35)
    t = times(0.4)
    rise = svf_bandpass(noise(rng, len(t)), sweep(1500.0, 5000.0, len(t)), 3.0) * swell(t, 0.1, 1.0, 0.12)
    place(out, _norm(rise), 0.03, 0.25)
    return out


def octopus_chip_smash(rng: np.random.Generator) -> np.ndarray:
    """A returned chip bonks its head: a rubbery BOINK on the dome (a hollow
    note falling 520 -> 330 Hz), then an offended 'oof' (a voiced vowel
    sagging down through a wet squelch) and a little dizzy ding on A6."""
    out = silence(0.7)
    t = times(0.2)
    boink = osc(sweep(520.0, 330.0, len(t)), len(t)) * attack_decay(t, 0.001, 0.05)
    place(out, _end_fade(boink, 0.02), 0.0, 1.0)
    place(out, _norm(click(rng, 0.003, 1500.0, 9000.0)), 0.0, 0.8)
    place(out, _slap(rng, 0.04, 400.0, 4000.0, 0.01), 0.0, 0.6)
    to = times(0.3)
    f0 = sweep(220.0, 140.0, len(to))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    buzz = sum(np.sin(k * ph) / k for k in range(1, 12))
    oof = svf_bandpass(buzz, sweep(700.0, 450.0, len(to)), 3.0) * swell(to, 0.06, 1.2, 0.08)
    place(out, _end_fade(_norm(oof), 0.04), 0.08, 0.6)
    place(out, _squelch(rng, 0.15, 900.0, 400.0, q=3.0, grit=90.0), 0.08, 0.3)
    place(out, _ping(pitch("A6"), RING_BELL_MODES, 0.3, 0.06), 0.3, 0.25)
    return out


def octopus_chip_gone(rng: np.random.Generator) -> np.ndarray:
    """A chip ball goes overboard: a soft little plop into the sea and a
    bubble or two."""
    out = silence(0.45)
    place(out, _bubble(380.0, 0.08, 2.4, 0.02), 0.0, 1.0)
    place(out, _small_splash(rng, 0.0) * 0.5, 0.0, 0.5)
    place(out, _bubble(1300.0, 0.04, 1.6, 0.008), 0.12, 0.3)
    place(out, _bubble(1700.0, 0.04, 1.6, 0.008), 0.2, 0.2)
    return out


def octopus_crab_nip(rng: np.random.Generator) -> np.ndarray:
    """A caddy crab nips a fighter: a tiny 'snip-snip' of a claw (two hard
    clicks with a scissor glint) and an indignant squeak."""
    out = silence(0.22)
    for at in (0.0, 0.055):
        place(out, _shell_click(rng, 0.9), at, 1.0)
        place(out, wood_tok(1400.0, 0.05, 0.006), at, 0.5)
        t = times(0.03)
        glint = fft_band(noise(rng, len(t)), 2500.0, 5500.0) * attack_decay(t, 0.001, 0.006)
        place(out, _norm(glint), at + 0.004, 0.5)
    tq = times(0.08)
    place(out, _end_fade(osc(sweep(2200.0, 2900.0, len(tq)), len(tq)) * swell(tq, 0.02, 1.0, 0.02), 0.01), 0.1, 0.25)
    return out


def octopus_wave_warn(rng: np.random.Generator) -> np.ndarray:
    """A wave's Telegraph: a swell rising against the low side. A rushing
    roar building (its band climbing 150 Hz to 1.8 kHz), the hull groaning
    under it, a low D2 swelling, and the ship's bell knocked twice (D6) by the
    roll."""
    d = 1.0
    out = silence(d)
    t = times(d)
    rush = svf_bandpass(noise(rng, len(t)), sweep(150.0, 1800.0, len(t)), 1.2) * (t / d) ** 2
    place(out, _norm(rush), 0.0, 1.0)
    place(out, _creak(rng, d, [(0.0, 15.0), (d, 45.0)], HULL_MODES) * (0.3 + 0.7 * t / d), 0.0, 0.35)
    place(out, _norm((osc(pitch("D2"), len(t)) + 0.4 * osc(pitch("D3"), len(t))) * (t / d) ** 1.5), 0.0, 0.4)
    place(out, _ping(pitch("D6"), RING_BELL_MODES, 0.3, 0.08), 0.35, 0.3)
    place(out, _ping(pitch("D6"), RING_BELL_MODES, 0.3, 0.08), 0.7, 0.4)
    return out


def octopus_wave(rng: np.random.Generator) -> np.ndarray:
    """The wave crashes over the rail: a broad white burst, a thump and a slap
    on the planks, then water rushing across the deck with plips."""
    d = 1.2
    out = silence(d)
    t = times(d)
    crash = fft_band(noise(rng, len(t)), 200.0, 4500.0) * attack_decay(t, 0.015, 0.2)
    place(out, _norm(crash), 0.0, 1.0)
    place(out, body_thump(130.0, 50.0, 0.5, 0.1), 0.0, 0.8)
    place(out, _slap(rng, 0.08, 400.0, 5000.0, 0.02), 0.02, 0.6)
    rush = fft_band(noise(rng, len(t)), 400.0, 3500.0) * _rough(rng, len(t), 25.0) * attack_decay(t, 0.15, 0.35)
    place(out, _end_fade(_norm(rush), 0.2), 0.0, 0.45)
    _sprinkle(rng, out, 0.1, d - 0.2, 12, lambda: _bubble(rng.uniform(900, 2600), 0.05, 1.6, 0.01), 0.35, 0.5)
    return saturate(out, 1.4)


OCTOPUS_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "octopus_practice": (octopus_practice, 0.04),
    "octopus_swing": (octopus_swing, 0.06),
    "octopus_clash": (octopus_clash, 0.3),
    "octopus_club_land": (octopus_club_land, 0.08),
    "octopus_sever": (octopus_sever, 0.12),
    "octopus_heave": (octopus_heave, 0.25),
    "octopus_ink": (octopus_ink, 0.1),
    "octopus_ink_spit": (octopus_ink_spit, 0.06),
    "octopus_regrip": (octopus_regrip, 0.06),
    "octopus_stunned": (octopus_stunned, 0.2),
    "octopus_defeated": (octopus_defeated, 0.3),
    "octopus_tink": (octopus_tink, 0.04),
    "octopus_clash_ring": (octopus_clash_ring, 0.01),
    "octopus_crab_out": (octopus_crab_out, 0.05),
    "octopus_crab_hit": (octopus_crab_hit, 0.05),
    "octopus_crab_overboard": (octopus_crab_overboard, 0.12),
    "octopus_crab_delivered": (octopus_crab_delivered, 0.08),
    "octopus_tee_up": (octopus_tee_up, 0.06),
    "octopus_fore": (octopus_fore, 0.15),
    "octopus_barrel_hit": (octopus_barrel_hit, 0.06),
    "octopus_barrel_returned": (octopus_barrel_returned, 0.1),
    "octopus_barrel_smash": (octopus_barrel_smash, 0.15),
    "octopus_barrel_swat": (octopus_barrel_swat, 0.1),
    "octopus_barrel_overboard": (octopus_barrel_overboard, 0.15),
    "octopus_back_nine": (octopus_back_nine, 0.3),
    "octopus_grip": (octopus_grip, 0.06),
    "octopus_ink_bubble": (octopus_ink_bubble, 0.0),  # loop: no fades, seamless by construction
    "octopus_ink_sizzle": (octopus_ink_sizzle, 0.08),
    "octopus_sweep_windup": (octopus_sweep_windup, 0.05),
    "octopus_sweep": (octopus_sweep, 0.1),
    "octopus_slam_windup": (octopus_slam_windup, 0.05),
    "octopus_slam": (octopus_slam, 0.15),
    "octopus_grab_windup": (octopus_grab_windup, 0.05),
    "octopus_grab": (octopus_grab, 0.05),
    "octopus_grab_miss": (octopus_grab_miss, 0.05),
    "octopus_grab_free": (octopus_grab_free, 0.1),
    "octopus_grab_bite": (octopus_grab_bite, 0.08),
    "octopus_chip_aim": (octopus_chip_aim, 0.05),
    "octopus_chip": (octopus_chip, 0.05),
    "octopus_chip_hit": (octopus_chip_hit, 0.05),
    "octopus_chip_returned": (octopus_chip_returned, 0.08),
    "octopus_chip_smash": (octopus_chip_smash, 0.08),
    "octopus_chip_gone": (octopus_chip_gone, 0.05),
    "octopus_crab_nip": (octopus_crab_nip, 0.05),
    "octopus_wave_warn": (octopus_wave_warn, 0.05),
    "octopus_wave": (octopus_wave, 0.2),
    "junk_crate_slide": (junk_crate_slide, 0.0),  # loop: no fades, seamless by construction
    "junk_crate_thud": (junk_crate_thud, 0.08),
    "junk_gull": (junk_gull, 0.05),
    "junk_gull_scatter": (junk_gull_scatter, 0.15),
    "junk_wave_crash": (junk_wave_crash, 0.2),
    "junk_sailor_cheer": (junk_sailor_cheer, 0.15),
}
# Cues levelled on purpose under the Bosses' loudness target (dB; see the constants).
BOSS_LEVEL_OFFSET_DB = {"octopus_tink": TINK_LEVEL_DB, "octopus_clash_ring": CLASH_RING_LEVEL_DB,
                        "firecracker_burst": 2.0,  # firecracker_burst: cartoon-loud, like `parry`
                        # The Shadow Puppet Stage sits under the Nian and the fight (the view plays them at 0 dB).
                        "curtain_warn": -2.0, "curtain_sweep": 0.0, "stage_creak": -3.0, "stage_crack": -1.0}
JUNK_LOOPS = {"junk_crate_slide", "octopus_ink_bubble"}  # the Junk fight's loops


# --- Lady Lung, the Pearl Dragon (Boss Rush) ------------------------------------------
# A vain, playful cloud dragon: airy and glassy, never menacing. Wind and
# whooshes for its body, glass and chimes for its Pearl and its moods, a soft
# cloud for a floor. Pitched parts sit on D minor pentatonic. File names are
# the sim's event names (docs/boss-pearl-dragon.md, "Sounds").

GLASS_CHIME_PARTIALS = [(1.0, 1.0, 1.0), (2.76, 0.35, 0.45), (5.40, 0.12, 0.2)]  # a glass rod: ratio, level, decay scale
LAUGH_NOTES = ("A6", "D7", "C7", "A6", "C7", "A6", "G6", "A6", "G6", "F6", "D6")  # "oh-ho-ho-ho-ho...", tumbling down
LAUGH_GAP = 0.085           # s between the laugh's first "ha"s
LAUGH_SLOWDOWN = 1.06       # each gap this much longer, so the giggle runs out of breath
LAUGH_ECHOES = ((0.24, 0.42, 4500.0), (0.48, 0.2, 3000.0))  # (delay s, level, low-pass Hz): the clouds echo it
LIFTOFF_RUN = ("D5", "D7")  # the scale shimmer climbs the pentatonic between these
DEFEAT_RUN = ("D7", "D5")   # the wind chimes fall between these
WINDUP_HOWL = (450.0, 2200.0)  # Hz: the dive Telegraph's howl climbs between these (a second band a fifth above)
WINDUP_RISE_POWER = 0.8     # under 1, so the howl is up within 0.1 s instead of creeping in
WINDUP_FLOOR = 0.25         # the howl starts at this fraction of its full level
WINDUP_GONG_LEVEL = 0.32    # the gong swell under the howl (howl = 1)
TAIL_SWEEP_PEAK = 0.32      # s: the whoosh is loudest here, mid-way through the sim's 0.6 s sweep
GLITCH_TRIM_DB = -9.0       # dragon_pearl_glitch sits this far under the other dragon cues: a hint, not a cue


def _glass_chime(freq: float, duration: float, tc: float, scoop: float = 0.0) -> np.ndarray:
    """A small glass chime on `freq`, peak 1. With `scoop` (a fraction) it
    slides up into the note in the first 15 ms, like a giggle's 'ha'."""
    t = times(duration)
    contour = 1.0 - scoop * np.exp(-t / 0.015)
    out = np.zeros_like(t)
    for ratio, level, tc_mult in GLASS_CHIME_PARTIALS:
        out += level * osc(freq * ratio * contour, len(t), ratio) * decay(t, tc * tc_mult)
    return _end_fade(_norm(out * np.clip(t / 0.002, 0, 1)))


def _echo(x: np.ndarray, taps: tuple[tuple[float, float, float], ...]) -> np.ndarray:
    """Add darker, quieter copies of `x` at each (delay s, level, low-pass Hz)."""
    out = x.copy()
    for delay, level, high in taps:
        place(out, fft_band(x, high=high), delay, level)
    return out


def _wind(rng: np.random.Generator, duration: float, centre_pts: list[tuple[float, float]],
          q: float, howl_hz: float = 5.0, howl_depth: float = 0.04) -> np.ndarray:
    """Wind: noise through a resonant band following `centre_pts` (time s, Hz),
    wavering at `howl_hz` like a gust round a corner, peak 1."""
    n = int(round(duration * SR))
    t = np.arange(n) / SR
    centre = vx.curve(centre_pts, n, log=True) * (1 + howl_depth * np.sin(2 * np.pi * howl_hz * t))
    return _norm(svf_bandpass(noise(rng, n), centre, q))


def dragon_pearl_hit(rng: np.random.Generator) -> np.ndarray:
    """The Pearl struck like a golf ball: a clean, hard 'tok' on glass (a
    click and a short knock, a glassy ping on D6) and a chime on A6 left
    ringing, with a sparkle on D7 as it flies."""
    out = silence(0.6)
    place(out, _norm(click(rng, 0.003, 2500.0, 12000.0)), 0.0, 0.8)
    place(out, _slap(rng, 0.03, 1500.0, 6000.0, 0.006), 0.0, 0.7)  # the knock of the club face
    place(out, body_thump(320.0, 160.0, 0.08, 0.015), 0.0, 0.35)    # a little weight behind it
    place(out, _pearl(pitch("D6"), 0.3, 0.05), 0.0, 1.0)
    place(out, _glass_chime(pitch("A6"), 0.55, 0.16), 0.004, 0.45)
    place(out, _glass_chime(pitch("D7"), 0.35, 0.08), 0.045, 0.22)
    return reverb(out, rng, 0.4, 0.08, wet=0.1, brightness=7000)


def dragon_dive_windup(rng: np.random.Generator) -> np.ndarray:
    """The dive's Telegraph: a wind howl rising (two resonant bands of wind
    climbing from about 450 Hz to 2.2 kHz and 680 Hz to 3.3 kHz, wavering)
    and a gong swelling up under it (a D4 gong played backwards), blooming
    at 1.25 s. The howl leads and is there from the first tenth of a second,
    so the warning reads at once; the gong is the weight under it."""
    out = silence(1.5)
    t = times(1.35)
    low_band = _wind(rng, 1.35, [(0.0, WINDUP_HOWL[0]), (1.35, WINDUP_HOWL[1])], 7.0, 5.0, 0.05)
    high_band = _wind(rng, 1.35, [(0.0, WINDUP_HOWL[0] * 1.5), (1.35, WINDUP_HOWL[1] * 1.5)], 9.0, 6.5, 0.04)
    howl = low_band + 0.7 * high_band
    air = fft_band(noise(rng, len(t)), 600.0, 5000.0)
    rise = swell(t, 1.25, WINDUP_RISE_POWER, 0.06)
    rise = (WINDUP_FLOOR + (1 - WINDUP_FLOOR) * rise) * np.clip(t / 0.02, 0, 1) * np.clip(rise * 50, 0, 1)
    place(out, _end_fade(_norm(_norm(howl) + 0.25 * _norm(air)) * rise, 0.06), 0.0, 1.0)
    place(out, _swish(rng, 0.2, 700.0, 2600.0, q=2.0, peak_at=0.3), 0.0, 0.4)  # a gust as it tips over into the dive
    g = gong(pitch("D4"), 1.25)[::-1]
    place(out, _norm(g) * np.clip(times(1.25) / 0.3, 0, 1), 0.0, WINDUP_GONG_LEVEL)
    place(out, _norm(gong(pitch("D4"), 0.25)) * decay(times(0.25), 0.07), 1.25, WINDUP_GONG_LEVEL)  # the bloom
    return out


def dragon_dive(rng: np.random.Generator) -> np.ndarray:
    """The dive: a rushing whoosh as the long body pours past, its band
    falling from about 2.6 kHz to 400 Hz like a Doppler pass, the mane
    fluttering in it, and the weight of it going by."""
    out = silence(0.8)
    t = times(0.75)
    n = len(t)
    centre = 400.0 + 2200.0 * np.exp(-t / 0.25)
    rush = svf_bandpass(noise(rng, n), centre, 1.3)
    hiss = fft_band(noise(rng, n), 3500.0, 9000.0)
    flutter = 1 + 0.25 * np.sin(2 * np.pi * 18.0 * t) * swell(t, 0.3, 1.0, 0.2)  # the mane flapping
    env = swell(t, 0.3, 1.6, 0.13)
    place(out, _end_fade(_norm(_norm(rush) + 0.3 * _norm(hiss) * env ** 0.5) * env * flutter, 0.04), 0.0, 1.0)
    place(out, body_thump(110.0, 55.0, 0.4, 0.1), 0.25, 0.35)
    return out


def _sulk(duration: float, pts: list[tuple[float, float]], rng: np.random.Generator) -> np.ndarray:
    """A sulky groan played, not voiced: a bowed, nasal tone (like an erhu)
    sagging along `pts` (time s, Hz) with a pouting vibrato, peak 1."""
    n = int(round(duration * SR))
    t = np.arange(n) / SR
    vib = 1 + 0.012 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / (duration * 0.5), 0, 1)
    f = vx.curve(pts, n, log=True) * vib
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = sum(np.sin(k * ph) / k for k in range(1, 10))
    tone = svf_bandpass(tone, 750.0, 1.5) + 0.6 * svf_bandpass(tone, 1600.0, 2.5)  # the snakeskin body
    tone += 0.04 * fft_band(noise(rng, n), 2000.0, 6000.0)  # bow hair
    return _norm(tone * swell(t, duration * 0.3, 1.3, duration * 0.35))


def dragon_crash(rng: np.random.Generator) -> np.ndarray:
    """The crash: it overshoots and flops onto the clouds. A soft, muffled
    thump (a cloud 'pfoomph': a low body and a puff of air squeezed out of
    the cloud), a bright cymbal splash on top, then a sulky, sagging groan
    (C5 up to D5, down to D4) as it lies there pouting. The puff and the
    splash carry the hit on small speakers and in a busy fight; the low
    thump alone would not."""
    out = silence(1.7)
    t = times(0.5)
    thump = body_thump(130.0, 45.0, 0.5, 0.13)
    puff = fft_band(noise(rng, len(t)), 150.0, 1400.0) * attack_decay(t, 0.012, 0.12)  # cloud, not floorboards
    whump = svf_bandpass(noise(rng, len(t)), 2600.0 * np.exp(-t / 0.07) + 500.0, 1.2) * attack_decay(t, 0.008, 0.09)  # air squeezed out
    place(out, _norm(thump), 0.0, 0.6)
    place(out, _end_fade(_norm(puff), 0.05), 0.0, 0.6)
    place(out, _end_fade(_norm(whump), 0.05), 0.0, 0.85)
    place(out, _norm(click(rng, 0.006, 400.0, 2500.0)), 0.0, 0.3)
    place(out, _norm(cymbal(rng, 1.0, 0.22, low=2200.0)), 0.015, 0.7)
    groan = _sulk(0.95, [(0.0, pitch("C5")), (0.18, pitch("D5")), (0.6, pitch("A4")), (0.95, pitch("D4"))], rng)
    place(out, _end_fade(groan, 0.05), 0.5, 0.6)
    return reverb(out, rng, 0.6, 0.12, wet=0.12, brightness=5000)


def dragon_liftoff(rng: np.random.Generator) -> np.ndarray:
    """The lift-off Telegraph: a rippling shimmer of scales running up the
    pentatonic from D5 to D7 (glass chimes, each a little sooner than the
    last), a glittering ripple of scales and an airy whoosh rising with it."""
    out = silence(1.5)
    notes = pentatonic_run(*LIFTOFF_RUN)
    at = 0.0
    for i, f in enumerate(notes):
        place(out, _glass_chime(f, 0.45, 0.12), at, 0.5 + 0.03 * i)
        place(out, _glass_chime(f * 2, 0.2, 0.04), at + 0.03, 0.15)  # each scale catching the light
        at += 0.1 * 0.93 ** i
    t = times(1.2)
    n = len(t)
    ripple_hz = 14.0 + 16.0 * t / 1.2  # the ripple running from tail to head, ever faster
    ripple = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(ripple_hz) / SR)
    glitter = fft_band(noise(rng, n), 5000.0, 12000.0) * ripple * swell(t, 1.0, 1.2, 0.15)
    place(out, _end_fade(_norm(glitter), 0.05), 0.0, 0.25)
    whoosh = _wind(rng, 1.2, [(0.0, 400.0), (1.2, 2600.0)], 2.0, 3.0, 0.03) * swell(t, 1.05, 1.5, 0.12)
    place(out, _end_fade(_norm(whoosh), 0.05), 0.0, 0.4)
    return reverb(out, rng, 0.8, 0.2, wet=0.18, brightness=8000)


def dragon_whisker_break(rng: np.random.Generator) -> np.ndarray:
    """A whisker breaks: a sharp SNAP and a twangy, wobbling 'boing' of the
    whisker whipping loose (A5 sagging to D5, jaw-harp bright), with a little
    swish as it flies off. Cartoon, never painful."""
    out = silence(0.55)
    place(out, _norm(click(rng, 0.003, 2500.0, 12000.0)), 0.0, 1.0)
    place(out, _slap(rng, 0.025, 1800.0, 9000.0, 0.005), 0.0, 0.8)
    path = [(0.0, pitch("A5")), (0.08, pitch("A5") * 1.02), (0.45, pitch("D5"))]
    twang = _spring(0.45, path, wobble=13.0, depth=0.05, harmonics=2.4)
    place(out, twang, 0.004, 0.75)
    buzz = _spring(0.3, [(at, f * 4) for at, f in path[:2]] + [(0.3, pitch("D5") * 4.4)], wobble=13.0, depth=0.05, harmonics=0.3)
    place(out, buzz * decay(times(0.3), 0.07), 0.004, 0.3)  # the reed's buzz two octaves up, the 'tw' of the twang
    place(out, _swish(rng, 0.14, 1500.0, 4800.0, q=2.5, peak_at=0.4), 0.03, 0.35)
    return out


def dragon_bolt(rng: np.random.Generator) -> np.ndarray:
    """A Pearl bolt: a glassy orb launched with a soft 'pyoo' (an FM glass
    tone darting up from D5 to A6), a pearl ping as it leaves the claw and an
    airy whoosh receding after it."""
    out = silence(0.55)
    t = times(0.4)
    n = len(t)
    f = pitch("A6") + (pitch("D5") - pitch("A6")) * np.exp(-t / 0.04)
    index = 1.4 * np.exp(-t / 0.08)
    mod = osc(f * 2.01, n)
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR + index * mod) * attack_decay(t, 0.004, 0.11)
    place(out, _end_fade(_norm(tone), 0.03), 0.0, 0.8)
    place(out, _pearl(pitch("D7"), 0.25, 0.04), 0.0, 0.35)
    place(out, _recede(rng, 0.45, 3800.0, 900.0, q=1.8, attack=0.02, tc=0.12), 0.02, 0.5)
    return reverb(out, rng, 0.4, 0.1, wet=0.12, brightness=7000)


def dragon_tail_sweep(rng: np.random.Generator) -> np.ndarray:
    """The tail sweep: a long, airy whoosh as the tail drags round its arc
    (a band swelling from 300 Hz up to about 2.4 kHz and back), the scales
    whispering along it and a soft weight in the middle."""
    out = silence(1.05)
    t = times(0.95)
    n = len(t)
    arc = np.where(t < TAIL_SWEEP_PEAK, t / TAIL_SWEEP_PEAK, 1 + (t - TAIL_SWEEP_PEAK) / (0.95 - TAIL_SWEEP_PEAK)) / 2  # 0..1, 0.5 at the peak
    centre = 300.0 + 2100.0 * np.sin(np.pi * np.clip(arc, 0, 1)) ** 1.4
    body = svf_bandpass(noise(rng, n), centre, 1.6)
    crest = svf_bandpass(noise(rng, n), centre * 1.8, 3.0)
    scales = fft_band(noise(rng, n), 4000.0, 10000.0) * _rough(rng, n, 90.0)  # scales whispering past
    env = swell(t, TAIL_SWEEP_PEAK, 1.0, 0.2)
    mix = _norm(body) + 0.6 * _norm(crest) + 0.2 * _norm(scales)
    place(out, _end_fade(_norm(mix) * env, 0.05), 0.0, 1.0)
    place(out, body_thump(140.0, 80.0, 0.5, 0.15), TAIL_SWEEP_PEAK - 0.12, 0.25)
    return out


def dragon_laugh(rng: np.random.Generator) -> np.ndarray:
    """Its laugh, played on chimes, not a voice: a giggling cascade of glass
    'ha's tumbling down the pentatonic (A6 D7 C7 A6 ... D6), each scooping
    up into its note with a lighter chime a step above, running out of
    breath as it goes, echoed back off the clouds."""
    out = silence(1.9)
    run = pentatonic_run("D6", "D8")
    at = 0.0
    gap = LAUGH_GAP
    for i, name in enumerate(LAUGH_NOTES):
        f = pitch(name)
        accent = 1.0 if i in (0, 1) else 0.8 * 0.96 ** i
        place(out, _glass_chime(f, 0.3, 0.07, scoop=0.05), at, accent)
        above = next(x for x in run if x > f * 1.01)
        place(out, _glass_chime(above, 0.2, 0.04, scoop=0.05), at + 0.012, 0.35 * accent)
        at += gap if i else gap * 2.2  # a little intake after the first "oh"
        gap *= LAUGH_SLOWDOWN
    place(out, _sparkle_dust(rng, 0.6, 0.15), 0.0, 0.06)
    return reverb(_echo(out, LAUGH_ECHOES), rng, 0.7, 0.18, wet=0.15, brightness=8000)


def dragon_pearl_glitch(rng: np.random.Generator) -> np.ndarray:
    """The Pearl flickering with green glyphs (the AI's hint): a tiny
    digital stutter, a pearl ping and two square blips chopped, repeated and
    bit-crushed. Rendered quiet (GLITCH_TRIM_DB): felt more than heard."""
    src = silence(0.24)
    place(src, _pearl(pitch("D7"), 0.2, 0.04), 0.0, 0.8)
    place(src, _beep(pitch("A6"), 0.05, rolloff=1.5), 0.04, 0.4)
    place(src, _beep(pitch("D6"), 0.04, rolloff=1.5), 0.11, 0.3)
    glitch = _crush(_stutter(rng, src, (6.0, 22.0)), bits=4, hold=5)
    out = silence(0.3)
    place(out, fft_band(glitch, 600.0, 9000.0), 0.0, 1.0)
    return out


def dragon_defeated(rng: np.random.Generator) -> np.ndarray:
    """Defeated, it curls up and fades into cloud: soft wind chimes falling
    down the pentatonic from D7 to D5, a pair now and then, slowing and
    growing dimmer and grainier as they dissolve, over a breath of wind
    that sighs away, and a last soft D5 and A5 left hanging."""
    out = silence(3.3)
    notes = pentatonic_run(DEFEAT_RUN[1], DEFEAT_RUN[0])[::-1]
    at = 0.0
    for i, f in enumerate(notes):
        k = i / (len(notes) - 1)
        chime = _glass_chime(f * rng.uniform(0.998, 1.002), 0.9, 0.3 - 0.1 * k)
        chime = fft_band(chime, high=9000.0 - 6000.0 * k)  # dimmer as it fades away
        chime *= 1 - 0.6 * k * _rough(rng, len(chime), 40.0)  # grainier: the cloud breaking it up
        place(out, chime, at, 0.6 * (1 - 0.45 * k))
        if rng.uniform() < 0.35:  # a neighbour knocked by the same gust
            place(out, _glass_chime(notes[max(i - 1, 0)], 0.6, 0.2), at + rng.uniform(0.03, 0.07), 0.2)
        at += 0.17 + 0.09 * k + rng.uniform(0.0, 0.05)
    t = times(3.0)
    breath = _wind(rng, 3.0, [(0.0, 1400.0), (1.2, 900.0), (3.0, 450.0)], 1.2, 0.7, 0.08)
    place(out, _end_fade(breath * swell(t, 0.7, 1.2, 0.8), 0.2), 0.0, 0.3)
    last = at + 0.15
    place(out, _glass_chime(pitch("D5"), 3.3 - last, 0.45), last, 0.35)
    place(out, _glass_chime(pitch("A5"), 3.3 - last - 0.08, 0.35), last + 0.08, 0.22)
    return reverb(out, rng, 1.2, 0.35, wet=0.3, brightness=6000)


# Her Thunder imps, Cloud wave and Streak. The imps are small and zappy, so
# their cues sit under hers (IMP_TRIM_DB); the Streak's dash is the loudest
# whoosh she has (DASH_TRIM_DB), over the dive.
IMP_WINDUP_LEN = 1.0        # s: Rules.DRAGON_IMP_WARN; the client starts it (1.0 - w) s in for a shorter Telegraph
IMP_WINDUP_HUM = ("D5", "D6")  # the imp's charge hum climbs between these
IMP_TRIM_DB = {"dragon_imp_windup": -3.0, "dragon_imp_orb": -4.0, "dragon_imp_knocked": -2.0, "dragon_imp_return": -4.0}
LOCK_LEN = 1.0              # s: Rules.DRAGON_LOCK_WARN; the 'ting' of her mark lands here
LOCK_WHINE = ("A5", "D7")   # the mark's whine rises between these
DASH_WINDUP_LEN = 0.6       # s: short, under the Rage's 0.8 s lane Telegraph
DASH_TRIM_DB = 2.0          # dragon_dash over the other cues: louder than the dive
WAVE_LEN = 1.6              # s: the Cloud wave's rumble
WAVE_BREAK_ATTACK = 0.008   # s: its crest breaks this fast, so the wave is heard as it sets off


def _crackle(rng: np.random.Generator, duration: float, rate_start: float, rate_end: float,
             low: float = 1500.0, high: float = 9000.0) -> np.ndarray:
    """Electric crackle: random sparks (tiny decaying ticks, each a random
    level and sign) whose rate climbs from `rate_start` to `rate_end` a
    second, band-passed `low`..`high`, peak 1."""
    n = int(round(duration * SR))
    t = np.arange(n) / SR
    rate = rate_start * (rate_end / rate_start) ** (t / duration)
    sparks = (rng.uniform(size=n) < rate / SR) * rng.uniform(0.3, 1.0, n) * rng.choice([-1.0, 1.0], n)
    tick = decay(times(0.004), 0.0006)
    return _norm(fft_band(np.convolve(sparks, tick)[:n], low, high))


def _zap(f: np.ndarray, buzz_hz: float, drive: float = 2.5) -> np.ndarray:
    """An electric tone on the pitch path `f` (Hz per sample): a driven sine
    (bright, odd-heavy) chopped by a `buzz_hz` mains-like buzz, peak 1."""
    ph = 2 * np.pi * np.cumsum(f) / SR
    t = np.arange(len(f)) / SR
    buzz = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * buzz_hz * t))
    return _norm(np.tanh(drive * np.sin(ph + 0.8 * np.sin(1.5 * ph))) * buzz)


def dragon_imp_windup(rng: np.random.Generator) -> np.ndarray:
    """A Thunder imp winds up a throw: a little electric hum climbing D5 to D6
    and a crackle of sparks thickening round it (15 to 250 a second), a snap
    of sparks at the very start so the warning reads at once, building to the throw
    at IMP_WINDUP_LEN. A shorter Telegraph starts it part-way in."""
    out = silence(IMP_WINDUP_LEN + 0.05)
    t = times(IMP_WINDUP_LEN)
    n = len(t)
    k = t / IMP_WINDUP_LEN
    f = pitch(IMP_WINDUP_HUM[0]) * (pitch(IMP_WINDUP_HUM[1]) / pitch(IMP_WINDUP_HUM[0])) ** (k ** 1.3)
    hum = _zap(f, 40.0)
    build = (0.65 + 0.35 * k ** 1.5) * np.clip(t / 0.02, 0, 1)
    sparks = _crackle(rng, IMP_WINDUP_LEN, 15.0, 250.0)
    fizz = fft_band(noise(rng, n), 3000.0, 9000.0) * k ** 2  # the charge hissing up as it gathers
    place(out, _end_fade(_norm(0.7 * hum + 0.55 * sparks + 0.15 * _norm(fizz)) * build, 0.03), 0.0, 1.0)
    place(out, _crackle(rng, 0.06, 500.0, 200.0) * decay(times(0.06), 0.02), 0.0, 0.7)  # the spark catching: heard at once
    return out


def dragon_imp_orb(rng: np.random.Generator) -> np.ndarray:
    """A Thunder imp throws its orb: a small zappy 'bzzip', an electric tone
    darting up D6 to A6 then sagging back towards D6 as it flies, buzzing at
    60 Hz, a snap of sparks as it leaves the paw and a little whoosh after it."""
    out = silence(0.4)
    t = times(0.32)
    f = pitch("D6") + (pitch("A6") - pitch("D6")) * (1 - np.exp(-t / 0.015)) * np.exp(-t / 0.18)
    tone = _zap(f, 60.0) * attack_decay(t, 0.003, 0.09)
    place(out, _end_fade(tone, 0.03), 0.0, 0.8)
    place(out, _crackle(rng, 0.08, 400.0, 150.0) * decay(times(0.08), 0.025), 0.0, 0.6)
    place(out, _norm(click(rng, 0.003, 2500.0, 10000.0)), 0.0, 0.5)
    place(out, _recede(rng, 0.3, 4200.0, 1200.0, q=2.0, attack=0.01, tc=0.07), 0.01, 0.35)
    return out


def dragon_imp_knocked(rng: np.random.Generator) -> np.ndarray:
    """A Thunder imp knocked off its cloud: a slap, a squeaky rubber-toy
    'eek' (a chirp up G6 to C7, wobbling down to D6), a puff of cloud and its
    charge fizzling out in a few last sparks. Cartoon, never painful."""
    out = silence(0.6)
    place(out, _norm(click(rng, 0.004, 1800.0, 9000.0)), 0.0, 0.7)
    place(out, _slap(rng, 0.03, 1200.0, 6000.0, 0.006), 0.0, 0.6)
    t = times(0.32)
    f = vx.curve([(0.0, pitch("G6")), (0.05, pitch("C7")), (0.32, pitch("D6"))], len(t), log=True)
    f = f * (1 + 0.04 * np.sin(2 * np.pi * 24.0 * t))  # the squeak's rubbery wobble
    ph = 2 * np.pi * np.cumsum(f) / SR
    squeak = (np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)) * swell(t, 0.04, 1.0, 0.11)
    place(out, _end_fade(_norm(squeak), 0.03), 0.015, 0.7)
    tp = times(0.4)
    puff = svf_bandpass(noise(rng, len(tp)), 2200.0 * np.exp(-tp / 0.08) + 500.0, 1.1) * attack_decay(tp, 0.01, 0.1)
    place(out, _end_fade(_norm(puff), 0.04), 0.0, 0.6)
    place(out, _crackle(rng, 0.35, 120.0, 10.0) * decay(times(0.35), 0.12), 0.08, 0.3)
    return out


def dragon_imp_return(rng: np.random.Generator) -> np.ndarray:
    """A Thunder imp comes back: a tiny thunder pop (a sharp crack, a small
    low rumble rolling away with two echoing cracks) and a spark on A6."""
    out = silence(0.5)
    t = times(0.04)
    place(out, _norm(fft_band(noise(rng, len(t)), 1000.0, 8000.0) * decay(t, 0.005)), 0.0, 1.0)
    place(out, _norm(click(rng, 0.004, 2000.0, 10000.0)), 0.0, 0.5)
    place(out, _norm(body_thump(180.0, 70.0, 0.3, 0.07)), 0.0, 0.5)
    tr = times(0.42)
    rumble = fft_band(noise(rng, len(tr)), 120.0, 1600.0) * attack_decay(tr, 0.01, 0.1) * (0.7 + 0.3 * _rough(rng, len(tr), 30.0))
    place(out, _end_fade(_norm(rumble), 0.05), 0.0, 0.55)
    for at, gain in ((0.07, 0.4), (0.15, 0.22)):  # the crack echoing off the clouds
        place(out, _norm(fft_band(noise(rng, len(t)), 1500.0, 6000.0) * decay(t, 0.004)), at, gain)
    place(out, _pearl(pitch("A6"), 0.25, 0.05), 0.01, 0.6)
    return out


def dragon_wave(rng: np.random.Generator) -> np.ndarray:
    """A Cloud wave sets off: its crest breaking at once (a rushing band
    starting at 1.8 kHz, climbing to 3 kHz by 0.15 s and falling back, with
    a fizz of foam), over a deep rolling rumble like surf (low noise
    swelling to 0.35 s and rolling away, heaving 4 then 2 times a second)
    and a soft weight as it rises."""
    out = silence(WAVE_LEN)
    t = times(WAVE_LEN - 0.05)
    n = len(t)
    roll = 0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(4.0 - 2.0 * t / t[-1]) / SR)
    env = swell(t, 0.35, 1.4, 0.45)
    low = fft_band(noise(rng, n), 50.0, 500.0)
    crest = svf_bandpass(noise(rng, n), vx.curve([(0.0, 1800.0), (0.15, 3000.0), (t[-1], 900.0)], n, log=True), 1.3)
    crest_env = 0.75 * attack_decay(t, WAVE_BREAK_ATTACK, 0.3) + 0.5 * env  # it breaks at once, then rolls on
    foam = fft_band(noise(rng, n), 3000.0, 9000.0) * _rough(rng, n, 60.0) * attack_decay(t, WAVE_BREAK_ATTACK, 0.4)
    mix = _norm(low) * env * roll + 0.9 * _norm(crest) * crest_env + 0.35 * _norm(foam)
    place(out, _end_fade(_norm(mix), 0.15), 0.0, 1.0)
    place(out, _norm(body_thump(95.0, 45.0, 0.6, 0.18)), 0.02, 0.4)
    return reverb(out, rng, 0.6, 0.15, wet=0.12, brightness=5000)


def dragon_lock(rng: np.random.Generator) -> np.ndarray:
    """She marks a fighter for the Streak: a glassy whine rising A5 to D7
    over LOCK_LEN, its vibrato narrowing to a fine, ever-faster shiver as the
    crimson ring closes in, an airy band tightening round it, opened by a
    glint on A6 and closed by a sharp glass 'ting' on D7 as the mark is set. A shorter Telegraph starts it
    part-way in."""
    out = silence(LOCK_LEN + 0.45)
    t = times(LOCK_LEN)
    n = len(t)
    k = t / LOCK_LEN
    f0 = pitch(LOCK_WHINE[0]) * (pitch(LOCK_WHINE[1]) / pitch(LOCK_WHINE[0])) ** (k ** 1.6)
    vib_rate = 6.0 + 18.0 * k
    f = f0 * (1 + 0.03 * (1 - k) ** 1.5 * np.sin(2 * np.pi * np.cumsum(vib_rate) / SR))
    ph = 2 * np.pi * np.cumsum(f) / SR
    whine = np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.08 * np.sin(2.76 * ph)  # a touch of glass rod
    hiss = noise(rng, n)
    air = (1 - k) * _norm(svf_bandpass(hiss, f0, 2.0)) + k * _norm(svf_bandpass(hiss, f0, 20.0))  # the band narrowing round the whine
    build = (0.6 + 0.4 * k ** 1.3) * np.clip(t / 0.02, 0, 1)
    place(out, _end_fade(_norm(_norm(whine) + 0.4 * _norm(air)) * build, 0.01), 0.0, 0.8)
    place(out, _glass_chime(pitch("A6"), 0.25, 0.05), 0.0, 0.45)  # a glint as the ring appears: heard at once
    place(out, _glass_chime(pitch("D7"), 0.45, 0.1), LOCK_LEN, 1.0)
    place(out, _norm(click(rng, 0.003, 3000.0, 12000.0)), LOCK_LEN, 0.5)
    return reverb(out, rng, 0.4, 0.1, wet=0.1, brightness=8000)


def dragon_dash_windup(rng: np.random.Generator) -> np.ndarray:
    """A Streak lane shows: a short, taut hum like a bowstring drawn (D4 and
    A4 bowed together, brightening as it tightens, trembling at 9 Hz) with a
    thin hiss of tension. Short, so it fits the Rage's 0.8 s Telegraph."""
    out = silence(DASH_WINDUP_LEN)
    t = times(DASH_WINDUP_LEN - 0.02)
    n = len(t)
    tremble = 1 + 0.004 * np.sin(2 * np.pi * 9.0 * t)
    tone = np.zeros(n)
    for note, level in (("D4", 1.0), ("A4", 0.7)):
        ph = 2 * np.pi * np.cumsum(pitch(note) * tremble) / SR
        tone += level * sum(np.sin(h * ph) / h ** 0.9 for h in range(1, 14))
    bright = vx.curve([(0.0, 900.0), (t[-1], 3200.0)], n, log=True)
    taut = svf_bandpass(tone, bright, 1.2) + 0.3 * tone
    hiss = fft_band(noise(rng, n), 2500.0, 6000.0)
    env = swell(t, 0.3, 1.0, 0.25) * np.clip(t / 0.03, 0, 1)
    place(out, _end_fade(_norm(_norm(taut) + 0.08 * _norm(hiss)) * env, 0.08), 0.0, 1.0)
    return out


def dragon_dash(rng: np.random.Generator) -> np.ndarray:
    """She runs a Streak lane: a fast, tearing whoosh, sharper and louder
    than the dive (a band ripping down from 4.5 kHz to 500 Hz with a ragged,
    tearing grain, peaking at 0.08 s), the mane fluttering fast, a crack of
    air as she sets off and a heavy weight going by."""
    out = silence(0.7)
    t = times(0.66)
    n = len(t)
    centre = 500.0 + 4000.0 * np.exp(-t / 0.12)
    rush = svf_bandpass(noise(rng, n), centre, 1.4)
    tear = 0.55 + 0.45 * _rough(rng, n, 140.0)  # air ripping, not a smooth pass
    hiss = fft_band(noise(rng, n), 4000.0, 10000.0) * decay(t, 0.1)
    flutter = 1 + 0.25 * np.sin(2 * np.pi * 26.0 * t)
    env = swell(t, 0.08, 1.2, 0.14)
    place(out, _end_fade(_norm(_norm(rush) * tear + 0.35 * _norm(hiss)) * env * flutter, 0.05), 0.0, 1.0)
    place(out, _norm(click(rng, 0.005, 1500.0, 9000.0)), 0.0, 0.5)
    place(out, _norm(body_thump(120.0, 50.0, 0.4, 0.09)), 0.03, 0.45)
    return out


# Her Rage, her entrance and the Pearl in the holes. Her roars are played, not
# voiced (like the groan and the laugh): a brassy horn growl with a rasp, gongs
# and thunder, so ADR 0017's voice acting does not apply (docs/audio.md).
ROAR_RASP = (1200.0, 4200.0)  # Hz: the rasp band that carries a roar over a fight
ROAR_LOW_CUT = 160.0        # Hz: the roars' lows are cut here so they carry on laptop speakers, not just subwoofers
ROAR_WEIGHT = 0.25          # the roar's octave-down weight, under its brass
RAGE_LEN = 2.4              # s
INTRO_LEN = 3.0             # s
REJECT_SPIT_AT = 0.13       # s: the Pearl pops back out of the wrong hole


def _roar(rng: np.random.Generator, duration: float, pts: list[tuple[float, float]],
          growl_hz: float, rasp: float = 0.6) -> np.ndarray:
    """A dragon roar played, not voiced: a brassy horn tone (a sawtooth's
    harmonics through two moving 'throat' bands) gliding along `pts` (time s,
    Hz), growled by a `growl_hz` flutter in pitch and level, with an octave-
    down weight and a rasp of noise in ROAR_RASP chopped by the same growl,
    driven a little, peak 1. Swells to a third of the way and dies away."""
    n = int(round(duration * SR))
    t = np.arange(n) / SR
    growl = np.sin(2 * np.pi * growl_hz * t + 0.6 * np.sin(2 * np.pi * growl_hz * 0.37 * t))
    f = vx.curve(pts, n, log=True) * (1 + 0.025 * growl)
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = sum(np.sin(h * ph) / h ** 0.8 for h in range(1, 24))
    k = t / duration
    throat = svf_bandpass(tone, 500.0 + 900.0 * np.sin(np.pi * np.clip(k * 1.4, 0, 1)), 1.8) \
        + 0.7 * svf_bandpass(tone, 1500.0 + 1200.0 * np.sin(np.pi * np.clip(k * 1.2, 0, 1)), 2.5)
    weight = np.sin(ph / 2)
    chop = 0.55 + 0.45 * np.abs(growl)
    hiss = fft_band(noise(rng, n), *ROAR_RASP) * chop * _rough(rng, n, 90.0)
    mix = _norm(throat) * chop + ROAR_WEIGHT * _norm(weight) + rasp * _norm(hiss)
    env = swell(t, duration * 0.3, 0.7, duration * 0.3) * np.clip(t / 0.03, 0, 1)
    return _end_fade(_norm(saturate(_norm(mix) * env, 2.0)), 0.1)


def _thunder_crack(rng: np.random.Generator, duration: float = 0.9) -> np.ndarray:
    """A thunder crack: a sharp bright crack, then a low rolling rumble that
    breaks up as it rolls away, peak 1."""
    t = times(duration)
    n = len(t)
    crack = fft_band(noise(rng, n), 900.0, 9000.0) * decay(t, 0.02)
    rumble = fft_band(noise(rng, n), 40.0, 700.0) * attack_decay(t, 0.02, duration * 0.3) * _rough(rng, n, 18.0)
    return _end_fade(_norm(_norm(crack) + 0.8 * _norm(rumble)), 0.1)


def dragon_rage(rng: np.random.Generator) -> np.ndarray:
    """She flies into her Rage: a thunder crack and a dragon-dance drum hit
    ('dong!' with a cymbal crash), then a furious brassy roar climbing D3 to
    A3 and snarling down to D3 (growling 32 times a second, rasping at
    1-4 kHz), a D3 gong under it and a quick drum roll as it dies away.
    Angry, but still a cartoon dragon."""
    out = silence(RAGE_LEN)
    place(out, _thunder_crack(rng, 1.0), 0.0, 0.7)
    place(out, _norm(taiko(rng, 70.0, 0.6, 0.18)), 0.0, 0.7)
    place(out, _norm(cymbal(rng, 1.2, 0.35, low=2500.0)), 0.01, 0.45)
    roar = _roar(rng, 1.9, [(0.0, pitch("D3")), (0.35, pitch("A3")), (1.1, pitch("G3")), (1.9, pitch("D3"))], 32.0, rasp=0.85)
    place(out, roar, 0.12, 1.0)
    place(out, _end_fade(_norm(gong(pitch("D3"), 2.1)), 0.2), 0.1, 0.35)
    for i, at in enumerate((1.45, 1.58, 1.69, 1.78, 1.86)):  # the dragon-dance drums rolling on
        place(out, _norm(taiko(rng, 95.0, 0.3, 0.08)), at, 0.25 + 0.06 * i)
    place(out, _norm(cymbal(rng, 0.5, 0.12, low=3000.0)), 1.86, 0.3)
    return reverb(fft_band(out, ROAR_LOW_CUT), rng, 0.9, 0.22, wet=0.18, brightness=6000)


def dragon_intro(rng: np.random.Generator) -> np.ndarray:
    """Lady Lung arrives: wind rushing in over the clouds (a band rising
    700 Hz to 2.2 kHz, loud from the first moment, with a shimmer of
    cymbal and an A6 glint as she sweeps in), a deep, long roar (D2 swelling up to D3, sagging to
    A2 and D2, growling 24 times a second) over a big D3 gong and a thunder
    roll, then, vain as ever, a bright pearl chime (D7, A6, D7) as she shows
    off her Pearl."""
    out = silence(INTRO_LEN)
    t = times(1.0)
    rush = _wind(rng, 1.0, [(0.0, 700.0), (1.0, 2200.0)], 2.0, 4.0, 0.04) * (0.7 + 0.3 * swell(t, 0.8, 1.5, 0.15))
    place(out, _end_fade(_norm(rush), 0.1), 0.0, 0.8)
    place(out, _norm(cymbal(rng, 1.0, 0.3, low=2500.0)), 0.0, 0.35)  # a shimmer of scales as she sweeps in
    place(out, _glass_chime(pitch("A6"), 0.4, 0.1), 0.0, 0.3)
    place(out, _thunder_crack(rng, 1.6), 0.6, 0.6)
    roar = _roar(rng, 2.0, [(0.0, pitch("D2")), (0.45, pitch("D3")), (1.2, pitch("A2")), (2.0, pitch("D2"))], 24.0, rasp=0.9)
    place(out, roar, 0.6, 1.0)
    place(out, _end_fade(_norm(gong(pitch("D2") * 2, 2.3)), 0.3), 0.62, 0.4)
    for at, note, gain in ((2.1, "D7", 0.5), (2.22, "A6", 0.4), (2.34, "D7", 0.55)):
        place(out, _pearl(pitch(note), 0.45, 0.12), at, gain)
    place(out, _glass_chime(pitch("D6"), 0.45, 0.15), 2.1, 0.3)
    return reverb(fft_band(out, ROAR_LOW_CUT), rng, 1.1, 0.28, wet=0.22, brightness=6500)


def _pearl_plok(freq_start: float, freq_end: float, duration: float, tc: float) -> np.ndarray:
    """A hollow 'plok', like a ball dropping into a bamboo tube: a body that
    falls in pitch with a strong second partial, peak 1."""
    t = times(duration)
    f = freq_end + (freq_start - freq_end) * np.exp(-t / 0.02)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return _norm((np.sin(ph) + 0.5 * np.sin(2.02 * ph) + 0.2 * np.sin(3.1 * ph)) * attack_decay(t, 0.001, tc))


def dragon_pearl_sunk(rng: np.random.Generator) -> np.ndarray:
    """The Pearl drops into a Pearl hole: a glassy click on the rim, a hollow
    'plok' down the hole (D5 sinking to A4) with a little rattle round it,
    then a bright run of pearl pings rising D6 A6 D7: it's in."""
    out = silence(0.9)
    place(out, _pearl(pitch("D6"), 0.15, 0.03), 0.0, 0.5)
    place(out, _norm(click(rng, 0.004, 2500.0, 10000.0)), 0.0, 0.4)
    place(out, _pearl_plok(pitch("D5"), pitch("A4"), 0.25, 0.06), 0.05, 0.8)
    for at, gain in ((0.11, 0.35), (0.15, 0.25), (0.18, 0.15)):  # rattling round the hole
        place(out, _pearl_plok(pitch("A5"), pitch("D5"), 0.06, 0.012), at, gain)
    for i, note in enumerate(("D6", "A6", "D7")):
        place(out, _pearl(pitch(note), 0.4, 0.1), 0.24 + 0.08 * i, 0.5 + 0.1 * i)
    return reverb(out, rng, 0.5, 0.12, wet=0.12, brightness=8000)


def dragon_pearl_rejected(rng: np.random.Generator) -> np.ndarray:
    """The Pearl goes into the wrong Pearl hole and pops back out: a hollow
    'plok' in (D5 to A4), then a cartoon 'ptoo!' spit (a pop of air and a
    quick blip up), a springy 'boing' sagging A5 to D5 as it flies back out
    and a cheeky pearl ping on C6. Funny: a raspberry, not a fail buzzer."""
    out = silence(0.6)
    place(out, _norm(click(rng, 0.004, 2500.0, 10000.0)), 0.0, 0.35)
    place(out, _pearl_plok(pitch("D5"), pitch("A4"), 0.12, 0.04), 0.0, 0.7)
    tp = times(0.06)
    pop = fft_band(noise(rng, len(tp)), 600.0, 5000.0) * attack_decay(tp, 0.002, 0.012)
    place(out, _norm(pop), REJECT_SPIT_AT, 0.9)
    place(out, _norm(body_thump(320.0, 140.0, 0.08, 0.02)), REJECT_SPIT_AT, 0.5)
    tb = times(0.05)
    blip = np.sin(2 * np.pi * np.cumsum(vx.curve([(0.0, 700.0), (0.05, 2400.0)], len(tb), log=True)) / SR)
    place(out, _end_fade(blip * decay(tb, 0.02), 0.01), REJECT_SPIT_AT, 0.4)
    tw = times(0.38)
    f = vx.curve([(0.0, pitch("A5")), (0.38, pitch("D5"))], len(tw), log=True) * (1 + 0.05 * np.sin(2 * np.pi * 16.0 * tw))
    ph = 2 * np.pi * np.cumsum(f) / SR
    boing = (np.sin(ph) + 0.6 * np.sin(2 * ph) + 0.35 * np.sin(3 * ph) + 0.2 * np.sin(5 * ph)) * attack_decay(tw, 0.004, 0.12)
    place(out, _end_fade(_norm(boing), 0.05), REJECT_SPIT_AT + 0.02, 0.6)
    place(out, _pearl(pitch("C6"), 0.3, 0.07), REJECT_SPIT_AT + 0.05, 0.4)
    return reverb(out, rng, 0.4, 0.08, wet=0.1, brightness=8000)


# Her remaining cues: hits on a fighter, the grab, the rise, the Parried bolts
# and orbs, and the tail and puff Telegraphs. Helpers here are prefixed
# `_lung_` so they cannot shadow an older helper of the same name.
LUNG_TAIL_WINDUP_LEN = 1.3  # s: Rules.DRAGON_TAIL_WARN; the client starts it (1.3 - w) s in for her Rage's 0.9 s
LUNG_PUFF_WINDUP_LEN = 1.4  # s: Rules.DRAGON_PUFF_WARN; the blow (dragon_puff) follows at its end
LUNG_RATTLE_HZ = (22.0, 48.0)  # the tail's scale rattle quickens between these (taps a second)
LUNG_INHALE_BAND = (500.0, 2600.0)  # Hz: the puff's inhale climbs between these
LUNG_BLOW_FLAP_HZ = 32.0    # the lips flapping in her 'pfff' (a raspberry, not a gust)
LUNG_RISE_PEAK = 0.3        # s: the rise's whoosh is loudest here, as the cloud bursts off her
LUNG_GRAB_CHIME = ("A6", "D7")  # her smug little "mine!" after the snatch
LUNG_IMP_HIT_TRIM_DB = -3.0  # dragon_hit_imp: an imp's orb, under her own hits
LUNG_ORB_BACK_TRIM_DB = -3.0  # dragon_imp_orb_back: an imp's orb Parried, under her bolt's
IMP_TRIM_DB.update({"dragon_hit_imp": LUNG_IMP_HIT_TRIM_DB, "dragon_imp_orb_back": LUNG_ORB_BACK_TRIM_DB})


def _lung_puff_of_cloud(rng: np.random.Generator, duration: float, top: float, tc: float) -> np.ndarray:
    """A puff of cloud squeezed out: noise through a band falling from `top`
    to 500 Hz, quick in and gone with `tc`, peak 1."""
    t = times(duration)
    puff = svf_bandpass(noise(rng, len(t)), (top - 500.0) * np.exp(-t / 0.07) + 500.0, 1.2)
    return _end_fade(_norm(puff * attack_decay(t, 0.006, tc)), 0.03)


def _lung_glide(pts: list[tuple[float, float]], duration: float, partials: tuple[float, ...] = (1.0, 0.35, 0.12)) -> np.ndarray:
    """A clean, glassy tone gliding along `pts` (time s, Hz) with a few
    harmonics, flat level (shape it after), peak 1."""
    n = int(round(duration * SR))
    ph = 2 * np.pi * np.cumsum(vx.curve(pts, n, log=True)) / SR
    return _norm(sum(level * np.sin((k + 1) * ph) for k, level in enumerate(partials)))


def dragon_hit(rng: np.random.Generator) -> np.ndarray:
    """Her dive, tail, bolt or fire lands on a fighter: a big cartoon
    'WHUMP-tok'. A crack and a slap, a round 170 -> 60 Hz body, a puff of
    cloud knocked out of them (falling 2.8 kHz -> 500 Hz) and a short glass
    clank on D6 and A6, her scales. Funny, never painful."""
    out = silence(0.5)
    place(out, _norm(click(rng, 0.004, 1500.0, 6000.0)), 0.0, 0.3)
    place(out, _slap(rng, 0.06, 1000.0, 4500.0, 0.018), 0.0, 0.7)
    place(out, _norm(body_thump(170.0, 60.0, 0.3, 0.08)), 0.006, 0.3)
    place(out, _lung_puff_of_cloud(rng, 0.35, 2800.0, 0.1), 0.01, 1.0)
    place(out, _pearl(pitch("D6"), 0.2, 0.05), 0.02, 0.4)
    place(out, _glass_chime(pitch("A6"), 0.25, 0.06), 0.03, 0.3)
    return reverb(out, rng, 0.35, 0.07, wet=0.08, brightness=6000)


def dragon_hit_imp(rng: np.random.Generator) -> np.ndarray:
    """A Thunder imp's orb zaps a fighter: a snap, a quick buzzing jolt (an
    electric tone sagging A6 -> D6, chopped at 50 Hz), a burst of sparks
    and a small thump. Lighter than her own hits (IMP_TRIM_DB)."""
    out = silence(0.4)
    place(out, _norm(click(rng, 0.003, 2500.0, 10000.0)), 0.0, 0.7)
    t = times(0.22)
    f = vx.curve([(0.0, pitch("A6")), (0.22, pitch("D6"))], len(t), log=True)
    place(out, _end_fade(_zap(f, 50.0) * attack_decay(t, 0.002, 0.06), 0.02), 0.0, 0.8)
    place(out, _crackle(rng, 0.2, 600.0, 80.0) * decay(times(0.2), 0.05), 0.0, 0.7)
    place(out, _norm(body_thump(220.0, 90.0, 0.15, 0.04)), 0.0, 0.45)
    return out


def dragon_grab(rng: np.random.Generator) -> np.ndarray:
    """She snatches the Pearl: a quick claw swipe (a swish 1 -> 4.5 kHz),
    the clack of claws on glass (a click and a pearl 'tink' on D6) and her
    smug little "mine!" on two glass chimes, A6 then D7."""
    out = silence(0.55)
    place(out, _swish(rng, 0.09, 1000.0, 4500.0, q=2.2, peak_at=0.7), 0.0, 0.6)
    place(out, _norm(click(rng, 0.003, 2500.0, 11000.0)), 0.06, 0.8)
    place(out, _slap(rng, 0.02, 1800.0, 7000.0, 0.004), 0.06, 0.5)
    place(out, _pearl(pitch("D6"), 0.25, 0.05), 0.06, 0.9)
    place(out, _glass_chime(pitch(LUNG_GRAB_CHIME[0]), 0.25, 0.06), 0.14, 0.45)
    place(out, _glass_chime(pitch(LUNG_GRAB_CHIME[1]), 0.3, 0.09), 0.21, 0.55)
    return reverb(out, rng, 0.4, 0.08, wet=0.1, brightness=8000)


def dragon_rise(rng: np.random.Generator) -> np.ndarray:
    """The bridge lifts off and is gone: a soft 'pfoomph' as she shakes the
    cloud off her length (a puff under 1.4 kHz and air squeezed out), then
    a big whoosh rising 350 Hz -> 3 kHz as she soars up, loudest at
    LUNG_RISE_PEAK, scales glittering in it, and a last glint on D7 up high."""
    out = silence(1.1)
    t = times(0.4)
    puff = fft_band(noise(rng, len(t)), 150.0, 1400.0) * attack_decay(t, 0.008, 0.1)
    place(out, _end_fade(_norm(puff), 0.05), 0.0, 0.6)
    place(out, _lung_puff_of_cloud(rng, 0.4, 2400.0, 0.1), 0.0, 0.7)
    place(out, _norm(body_thump(120.0, 60.0, 0.3, 0.08)), 0.0, 0.35)
    tw = times(1.0)
    whoosh = _wind(rng, 1.0, [(0.0, 350.0), (LUNG_RISE_PEAK, 1200.0), (1.0, 3000.0)], 1.6, 4.0, 0.04)
    env = swell(tw, LUNG_RISE_PEAK, 1.3, 0.25) * np.clip(tw / 0.01, 0, 1)
    place(out, _end_fade(whoosh * env, 0.1), 0.0, 0.9)
    glitter = fft_band(noise(rng, len(tw)), 5000.0, 12000.0) * _rough(rng, len(tw), 60.0) * swell(tw, 0.35, 1.2, 0.2)
    place(out, _end_fade(_norm(glitter), 0.1), 0.0, 0.2)
    place(out, _glass_chime(pitch("D7"), 0.5, 0.12), 0.45, 0.3)
    return reverb(out, rng, 0.6, 0.15, wet=0.12, brightness=7000)


def dragon_bolt_back(rng: np.random.Generator) -> np.ndarray:
    """A Pearl bolt Parried or Batted back: a bright glassy 'TANG' (a crack,
    a club-face slap, a glass chime on A6 over a pearl ping on D7), then the
    bolt ricocheting home with a falling 'pteeow' (D7 -> A5) and a whoosh
    after it. The player's win: bright and satisfying."""
    out = silence(0.6)
    place(out, _norm(click(rng, 0.003, 2500.0, 12000.0)), 0.0, 0.9)
    place(out, _slap(rng, 0.03, 1500.0, 7000.0, 0.006), 0.0, 0.8)
    place(out, _glass_chime(pitch("A6"), 0.45, 0.12), 0.0, 0.8)
    place(out, _pearl(pitch("D7"), 0.3, 0.07), 0.0, 0.5)
    t = times(0.3)
    pteeow = _lung_glide([(0.0, pitch("D7")), (0.3, pitch("A5"))], 0.3) * attack_decay(t, 0.01, 0.09)
    place(out, _end_fade(pteeow, 0.03), 0.03, 0.45)
    place(out, _recede(rng, 0.4, 4500.0, 1000.0, q=1.8, attack=0.015, tc=0.1), 0.03, 0.4)
    return reverb(out, rng, 0.4, 0.1, wet=0.12, brightness=8000)


def dragon_imp_orb_back(rng: np.random.Generator) -> np.ndarray:
    """An imp's orb Parried home: a small 'tzing' (a snap, a click and a
    spark on A6), the orb buzzing away on a tone falling A6 -> D6 (the throw
    played backwards) and a little receding whoosh."""
    out = silence(0.45)
    place(out, _norm(click(rng, 0.003, 2500.0, 11000.0)), 0.0, 0.8)
    place(out, _crackle(rng, 0.06, 500.0, 200.0) * decay(times(0.06), 0.02), 0.0, 0.6)
    place(out, _pearl(pitch("A6"), 0.2, 0.05), 0.0, 0.6)
    t = times(0.3)
    f = vx.curve([(0.0, pitch("A6")), (0.3, pitch("D6"))], len(t), log=True)
    place(out, _end_fade(_zap(f, 60.0) * attack_decay(t, 0.01, 0.08), 0.03), 0.02, 0.6)
    place(out, _recede(rng, 0.3, 4200.0, 1200.0, q=2.0, attack=0.01, tc=0.07), 0.02, 0.35)
    return out


def dragon_tail_windup(rng: np.random.Generator) -> np.ndarray:
    """The tail sweep's Telegraph: she coils her tail back, scales rattling
    (dry ticks in 1.5-5 kHz quickening 22 -> 48 a second) over a low drawn
    wind tightening 250 -> 900 Hz, opened by a scaly 'shff' so the warning
    reads at once and building to the sweep at LUNG_TAIL_WINDUP_LEN. Her
    Rage's shorter Telegraph starts it part-way in."""
    out = silence(LUNG_TAIL_WINDUP_LEN + 0.05)
    t = times(LUNG_TAIL_WINDUP_LEN)
    n = len(t)
    k = t / LUNG_TAIL_WINDUP_LEN
    rate = LUNG_RATTLE_HZ[0] + (LUNG_RATTLE_HZ[1] - LUNG_RATTLE_HZ[0]) * k
    taps = np.maximum(0.0, np.sin(2 * np.pi * np.cumsum(rate) / SR)) ** 6  # a sharp tick each cycle
    rattle = fft_band(noise(rng, n), 1500.0, 5000.0, slope=3.0) * taps * (0.7 + 0.3 * _rough(rng, n, 50.0))
    drawn = _wind(rng, LUNG_TAIL_WINDUP_LEN, [(0.0, 250.0), (LUNG_TAIL_WINDUP_LEN, 900.0)], 3.0, 3.0, 0.05)
    build = (0.55 + 0.45 * k ** 1.4) * np.clip(t / 0.02, 0, 1)
    place(out, _end_fade(_norm(_norm(rattle) + 0.45 * drawn) * build, 0.04), 0.0, 1.0)
    place(out, _swish(rng, 0.15, 1500.0, 5000.0, q=2.0, peak_at=0.3), 0.0, 0.5)  # the 'shff' of her scales: heard at once
    return out


def dragon_puff_windup(rng: np.random.Generator) -> np.ndarray:
    """The puff's Telegraph: a huge cartoon inhale, 'hhhhuuuup', air
    rushing in through a band climbing 500 Hz -> 2.6 kHz, her cheeks
    filling (a rising D4 -> A4 hum under it), opened by a quick sniff so it
    reads at once, swelling to the blow at LUNG_PUFF_WINDUP_LEN."""
    out = silence(LUNG_PUFF_WINDUP_LEN + 0.05)
    t = times(LUNG_PUFF_WINDUP_LEN)
    k = t / LUNG_PUFF_WINDUP_LEN
    air = _wind(rng, LUNG_PUFF_WINDUP_LEN, [(0.0, LUNG_INHALE_BAND[0]), (LUNG_PUFF_WINDUP_LEN, LUNG_INHALE_BAND[1])], 2.5, 2.5, 0.05)
    hiss = fft_band(noise(rng, len(t)), 2500.0, 7000.0)
    cheeks = _lung_glide([(0.0, pitch("D4")), (LUNG_PUFF_WINDUP_LEN, pitch("A4"))], LUNG_PUFF_WINDUP_LEN, (1.0, 0.6, 0.4, 0.25, 0.15))
    cheeks = svf_bandpass(cheeks, 900.0, 1.5)
    build = (0.65 + 0.35 * k ** 1.5) * np.clip(t / 0.02, 0, 1)
    mix = _norm(air) + 0.25 * _norm(hiss) * k + 0.3 * _norm(cheeks) * k
    place(out, _end_fade(_norm(mix) * build, 0.03), 0.0, 1.0)
    ts = times(0.12)
    sniff = svf_bandpass(noise(rng, len(ts)), vx.curve([(0.0, 1200.0), (0.12, 3000.0)], len(ts), log=True), 2.0)
    place(out, _end_fade(_norm(sniff) * attack_decay(ts, 0.01, 0.04), 0.02), 0.0, 1.0)
    return out


def dragon_puff(rng: np.random.Generator) -> np.ndarray:
    """She blows the cloud away: a big cartoon 'PFFOOOH', lips flapping
    (LUNG_BLOW_FLAP_HZ) at the front of a gust falling 2.4 kHz -> 400 Hz,
    a soft pop as it starts and the cloud's own 'fwoomp' as it is shoved
    off, sliding away."""
    out = silence(1.0)
    t = times(0.9)
    n = len(t)
    gust = svf_bandpass(noise(rng, n), 400.0 + 2000.0 * np.exp(-t / 0.25), 1.3)
    flap = 1 - 0.5 * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * LUNG_BLOW_FLAP_HZ * t))) * decay(t, 0.18)
    env = swell(t, 0.06, 1.0, 0.3) * np.clip(t / 0.004, 0, 1)
    place(out, _end_fade(_norm(_norm(gust) * flap) * env, 0.1), 0.0, 1.0)
    place(out, _norm(body_thump(300.0, 120.0, 0.08, 0.02)), 0.0, 0.4)  # the lips' pop
    place(out, _lung_puff_of_cloud(rng, 0.45, 1800.0, 0.14), 0.08, 0.5)
    place(out, _norm(body_thump(110.0, 55.0, 0.4, 0.1)), 0.08, 0.3)
    return reverb(out, rng, 0.5, 0.12, wet=0.1, brightness=5000)


DRAGON_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "dragon_pearl_hit": (dragon_pearl_hit, 0.15),
    "dragon_dive_windup": (dragon_dive_windup, 0.1),
    "dragon_dive": (dragon_dive, 0.08),
    "dragon_crash": (dragon_crash, 0.25),
    "dragon_liftoff": (dragon_liftoff, 0.2),
    "dragon_whisker_break": (dragon_whisker_break, 0.1),
    "dragon_bolt": (dragon_bolt, 0.1),
    "dragon_tail_sweep": (dragon_tail_sweep, 0.08),
    "dragon_laugh": (dragon_laugh, 0.3),
    "dragon_pearl_glitch": (dragon_pearl_glitch, 0.03),
    "dragon_defeated": (dragon_defeated, 0.5),
    "dragon_imp_windup": (dragon_imp_windup, 0.03),
    "dragon_imp_orb": (dragon_imp_orb, 0.05),
    "dragon_imp_knocked": (dragon_imp_knocked, 0.08),
    "dragon_imp_return": (dragon_imp_return, 0.08),
    "dragon_wave": (dragon_wave, 0.2),
    "dragon_lock": (dragon_lock, 0.1),
    "dragon_dash_windup": (dragon_dash_windup, 0.05),
    "dragon_dash": (dragon_dash, 0.08),
    "dragon_rage": (dragon_rage, 0.3),
    "dragon_intro": (dragon_intro, 0.25),
    "dragon_pearl_sunk": (dragon_pearl_sunk, 0.15),
    "dragon_pearl_rejected": (dragon_pearl_rejected, 0.1),
    "dragon_hit": (dragon_hit, 0.08),
    "dragon_hit_imp": (dragon_hit_imp, 0.06),
    "dragon_grab": (dragon_grab, 0.1),
    "dragon_rise": (dragon_rise, 0.2),
    "dragon_bolt_back": (dragon_bolt_back, 0.1),
    "dragon_imp_orb_back": (dragon_imp_orb_back, 0.06),
    "dragon_tail_windup": (dragon_tail_windup, 0.03),
    "dragon_puff_windup": (dragon_puff_windup, 0.03),
    "dragon_puff": (dragon_puff, 0.2),
}


# --- The Marionette Nian (Boss Rush rung 4, docs/boss-nian.md) -------------------
# A silent, jerky brass-and-lacquer puppet worked on green cables by LAO-9000:
# no voice, only creaks, clacks, rivet rattles and string twangs. The arena's
# firecrackers are paper bundles golfed like the Gong Golf ball. Pitched parts
# (the cables' twangs, the eye's chimes) sit on D minor pentatonic.

LACQUER_MODES = [(430.0, 0.014), (790.0, 0.011), (1340.0, 0.008), (2250.0, 0.005), (3400.0, 0.003)]
BRASS_MODES = [(1870.0, 0.02), (2650.0, 0.016), (3920.0, 0.011), (5300.0, 0.007)]  # hinge pins
STAGE_MODES = [(92.0, 0.13), (168.0, 0.09), (255.0, 0.06), (410.0, 0.04), (690.0, 0.025)]  # the boards
CABLE_NOTES = ("A4", "D5", "G4", "F4", "D4")  # one per string: front legs, head, hind legs
CRACKER_POPS = 22      # pops in one firecracker string
CRACKER_GAP = (0.025, 0.085)  # s between pops, ragged like a real string
NIAN_DANCE_SPIN_HZ = 2.5      # limb sweeps a second in the puppet dance
CRACKER_DRIVE = 2.6           # saturation on the pops: louder for the same peak
TOK_DRIVE = 1.8               # rounds the bundle tok's spike so the fizz carries


def _convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n = len(x) + len(ir)
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]


def _nian_modes_ir(modes: list[tuple[float, float]], scale: float = 1.0) -> np.ndarray:
    """Impulse response of a resonant object: damped sine modes (Hz, time constant)."""
    t = times(max(tc for _, tc in modes) * 6)
    ir = np.zeros_like(t)
    for f, tc in modes:
        ir += osc(f * scale, len(t), f) * decay(t, tc)
    return ir


def _nian_creak(rng: np.random.Generator, duration: float, rate_start: float, rate_end: float,
           modes: list[tuple[float, float]], jitter: float = 0.2) -> np.ndarray:
    """A joint creaking: stick-slip, a train of tiny jolts at a wavering rate
    (rate_start -> rate_end a second) ringing the joint's resonant `modes`."""
    t = times(duration)
    n = len(t)
    wobble = fft_band(noise(rng, n), high=25.0)
    rate = sweep(rate_start, rate_end, n) * (1 + jitter * wobble / (np.max(np.abs(wobble)) + 1e-12))
    cycles = np.cumsum(rate) / SR
    jolts = np.zeros(n)
    idx = np.flatnonzero(np.diff(np.floor(cycles)) > 0)
    jolts[idx] = rng.uniform(0.35, 1.0, len(idx))
    body = _convolve(jolts, _nian_modes_ir(modes, rng.uniform(0.96, 1.04)))
    return _end_fade(_norm(body * swell(t, duration * 0.35, 1.2, duration * 0.35)))


def _clack(rng: np.random.Generator, freq: float, tc: float = 0.012) -> np.ndarray:
    """A lacquered wooden joint knocking shut: a short wood tok and a click."""
    out = _norm(wood_tok(freq, 0.09, tc))
    place(out, _norm(click(rng, 0.004, 1500.0, 9000.0)), 0.0, 0.6)
    return _end_fade(_norm(out))


def _rivet(rng: np.random.Generator, freq: float) -> np.ndarray:
    """A loose brass rivet or hinge plate rattling: a small metal ping."""
    return _ping(freq, ANVIL_MODES, 0.1, rng.uniform(0.012, 0.025))


def _joint_grain(rng: np.random.Generator) -> np.ndarray:
    """One grain of the puppet's rattle: mostly wood clacks, some brass."""
    if rng.uniform() < 0.65:
        return _clack(rng, rng.uniform(900, 2600), rng.uniform(0.005, 0.011))
    return _rivet(rng, rng.uniform(2200, 4600))


def _wire(freq: np.ndarray, max_hz: float = 9000.0) -> np.ndarray:
    """A taut cable singing: a band-limited saw on a per-sample pitch."""
    ph = 2 * np.pi * np.cumsum(freq) / SR
    out = np.zeros(len(freq))
    for k in range(1, int(max_hz / np.min(freq)) + 1):
        out += (k * freq < max_hz) * np.sin(k * ph) / k
    return out


def _twang(rng: np.random.Generator, note: str, duration: float, yank: float) -> np.ndarray:
    """A green cable plucked by a yank: a bright steel-string twang that starts
    `yank` sharp and settles onto its note."""
    return _norm(string_pluck(pitch(note), duration, rng, pluck_pos=0.07, rolloff=0.9, inharmonicity=0.0003,
                              tau_fund=0.45, tau_5k=0.05, bend=yank, bend_tc=0.03, vibrato_cents=0.0,
                              vibrato_delay=0.0, detune_hz=0.9, pick_noise=0.25, pick_band=(2000.0, 9000.0),
                              body=PIPA_BODY, body_wet=0.2))


def _slack(rng: np.random.Generator, note: str, duration: float, sag: float) -> np.ndarray:
    """A cable going slack: a twang whose pitch sags by `sag` (a fraction) as
    the tension goes, wobbling, its brightness dying fast."""
    t = times(duration)
    f = pitch(note) * (1 - sag * (1 - np.exp(-t / (duration * 0.35)))) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t))
    tone = _wire(f, 6000.0) * decay(t, duration * 0.3)
    tone = fft_band(tone, high=3500.0) + 0.4 * fft_band(tone, low=3500.0) * decay(t, 0.03)
    tone *= np.clip(t / 0.001, 0, 1)
    out = _norm(tone)
    place(out, _norm(click(rng, 0.003, 2000.0, 9000.0)), 0.0, 0.4)
    return _end_fade(_norm(out))


def nian_creak(rng: np.random.Generator) -> np.ndarray:
    """A pose snap: the wooden joint and its brass hinge creak as the string
    hauls the limb round, then the limb knocks into its pose and the green
    cable twangs on A4 (yanked sharp, settling)."""
    out = silence(0.42)
    place(out, _nian_creak(rng, 0.16, 55.0, 125.0, LACQUER_MODES), 0.0, 0.6)
    place(out, _nian_creak(rng, 0.12, 150.0, 95.0, BRASS_MODES, jitter=0.3), 0.02, 0.25)
    place(out, _clack(rng, 1250.0, 0.014), 0.14, 1.0)
    place(out, _twang(rng, "A4", 0.28, 0.035), 0.14, 0.55)
    return out


def nian_swipe(rng: np.random.Generator) -> np.ndarray:
    """Claw swipe: a string twangs as the foreleg is yanked, a whoosh slaps
    across the arc with the leg's joints clattering all the way, and a hard
    clack as it locks at the end of the arc."""
    out = silence(0.5)
    place(out, _twang(rng, "D5", 0.18, 0.05), 0.0, 0.35)
    place(out, _nian_creak(rng, 0.07, 120.0, 180.0, LACQUER_MODES), 0.0, 0.35)
    place(out, _swish(rng, 0.34, 500.0, 3200.0, q=1.8, peak_at=0.55), 0.05, 0.9)
    _sprinkle(rng, out, 0.08, 0.36, 11, lambda: _joint_grain(rng), 0.45, 0.6)
    place(out, _clack(rng, 1050.0, 0.016), 0.37, 0.8)
    return out


def nian_stomp(rng: np.random.Generator) -> np.ndarray:
    """Stomp: a brass foot booms on the wooden stage (a falling thump ringing
    the boards' low modes, a plank slap on top), and the loose rivets jump and
    rattle back down, bouncing quicker and quicker."""
    out = silence(0.9)
    t = times(0.06)
    kick = fft_band(noise(rng, len(t)), 60.0, 900.0) * decay(t, 0.008)
    thump = body_thump(125.0, 46.0, 0.76, 0.17)
    boards = _convolve(np.concatenate([kick, np.zeros(len(thump) - len(kick))]), _nian_modes_ir(STAGE_MODES))
    boom = _norm(boards) + 0.9 * _norm(thump)
    place(out, fft_band(saturate(boom, 3.0), low=40.0), 0.005, 1.0)
    place(out, _slap(rng, 0.07, 400.0, 4000.0, 0.015), 0.005, 0.8)
    place(out, _clack(rng, 640.0, 0.02), 0.005, 0.6)
    for _ in range(6):
        freq = rng.uniform(2300, 4300)
        at, gap, gain = 0.03 + rng.uniform(0, 0.04), rng.uniform(0.07, 0.11), rng.uniform(0.38, 0.5)
        while gap > 0.012 and at < 0.85:
            place(out, _rivet(rng, freq * rng.uniform(0.99, 1.01)), at, gain)
            at += gap
            gap *= 0.7
            gain *= 0.8
    return out


def nian_horn_charge(rng: np.random.Generator) -> np.ndarray:
    """Horn charge: three cables zing taut, sliding up D4 -> D5 (A4 -> A5 over
    them) and trembling, a high scrape on them; then the rushing clatter of the
    puppet yanked across the stage, its legs galloping in loose clacks."""
    t = times(1.1)
    n = len(t)
    out = np.zeros(n)
    rise = np.minimum(t / 0.32, 1.0)
    tremble = 1 + 0.006 * np.sin(2 * np.pi * 23 * t)
    zing = np.zeros(n)
    for note, det in (("D4", 0.997), ("D4", 1.004), ("A4", 1.0)):
        zing += _wire(pitch(note) * det * 2 ** rise * tremble)
    zing = fft_band(zing, 250.0, 7000.0) * swell(t, 0.3, 1.5, 0.25)
    place(out, _norm(zing), 0.0, 0.45)
    scrape = fft_band(noise(rng, n), 3000.0, 8000.0) * _rough(rng, n, 300.0) * swell(t, 0.28, 2.0, 0.12)
    place(out, _norm(scrape), 0.0, 0.25)
    rush_centre = 450.0 + 1100.0 * swell(t, 0.55, 1.5, 0.35)
    rush = svf_bandpass(noise(rng, n), rush_centre, 1.4) * swell(t, 0.5, 2.0, 0.3)
    place(out, _norm(rush), 0.0, 0.55)
    at = 0.28
    while at < 1.0:  # a three-beat gallop of loose leg clacks
        for k in range(3):
            g = 0.55 * np.exp(-(at - 0.28) / 0.45) * rng.uniform(0.6, 1.0)
            place(out, _joint_grain(rng), at + k * 0.032 + rng.uniform(0, 0.006), g)
        at += rng.uniform(0.13, 0.16)
    return out


def nian_dance(rng: np.random.Generator) -> np.ndarray:
    """Puppet dance: a clockwork top winding up. A ratchet of wooden clicks
    speeding up (14 -> 28 a second), a hollow humming drone (D4 and A4)
    throbbing as it spins, a whoosh at every limb sweep and a rivet ping on
    each turn; it opens with a twang and a creak."""
    t = times(1.6)
    n = len(t)
    out = np.zeros(n)
    place(out, _twang(rng, "G4", 0.25, 0.05), 0.0, 0.4)
    place(out, _nian_creak(rng, 0.12, 80.0, 200.0, LACQUER_MODES), 0.0, 0.4)
    body = np.clip((t - 0.05) / 0.25, 0, 1) * np.clip((1.6 - t) / 0.35, 0, 1)
    rate = 14.0 + 14.0 * np.minimum(t / 0.8, 1.0)
    cycles = np.cumsum(rate) / SR
    for i in np.flatnonzero(np.diff(np.floor(cycles)) > 0):
        at = i / SR
        if 0.05 < at < 1.5:
            place(out, _clack(rng, rng.uniform(1900, 2500), 0.004), at, 0.35 * body[i])
    spin = 2 * np.pi * np.cumsum(NIAN_DANCE_SPIN_HZ * (0.6 + 0.4 * np.minimum(t / 0.5, 1.0))) / SR
    hum = osc(pitch("D4"), n) + 0.6 * osc(pitch("A4"), n) + 0.3 * osc(2 * pitch("A4"), n)
    place(out, _norm(hum * (0.65 + 0.35 * np.sin(2 * spin)) * body), 0.0, 0.22)
    sweeps = np.abs(np.sin(spin)) ** 4
    whoosh = svf_bandpass(noise(rng, n), 800.0 + 1800.0 * sweeps, 1.6) * sweeps * body
    place(out, _norm(whoosh), 0.0, 0.6)
    turns = np.flatnonzero(np.diff(np.floor(spin / np.pi)) > 0)
    for i in turns:
        if 0.1 < i / SR < 1.45:
            place(out, _rivet(rng, rng.uniform(2800, 3600)), i / SR, 0.3 * body[i])
    return out


def nian_string_cut(rng: np.random.Generator) -> np.ndarray:
    """A string is cut: a big taut snap (a crack and the string on D5 whose
    pitch collapses as the tension goes, its loose end whipping off with a
    'tsew'), the limb sagging with a groan, then a limp wooden clonk on the
    stage and two small bounces."""
    out = silence(0.75)
    t = times(0.35)
    f = pitch("D5") * (0.3 + 0.7 * np.exp(-t / 0.045))
    snap = _wire(f, 10000.0) * decay(t, 0.09) * np.clip(t / 0.0005, 0, 1)
    snap = fft_band(snap, low=300.0)
    place(out, _end_fade(_norm(snap)), 0.0, 0.7)
    place(out, _norm(click(rng, 0.004, 1500.0, 12000.0)), 0.0, 1.0)
    place(out, _recede(rng, 0.16, 7000.0, 1500.0, q=2.2, attack=0.003, tc=0.04), 0.004, 0.4)
    place(out, _nian_creak(rng, 0.2, 90.0, 35.0, LACQUER_MODES), 0.1, 0.3)
    clonk = _norm(wood_tok(255.0, 0.3, 0.045)) + 0.8 * _norm(body_thump(170.0, 85.0, 0.3, 0.05))
    place(out, _end_fade(_norm(clonk)), 0.32, 0.85)
    place(out, _clack(rng, 330.0, 0.03), 0.47, 0.35)
    place(out, _clack(rng, 360.0, 0.025), 0.55, 0.18)
    return out


def nian_flinch(rng: np.random.Generator) -> np.ndarray:
    """Flinch at a firecracker: one sharp startled jerk (a short creak and a
    twang springing up D5 -> A5), then every joint rattling at once, wood and
    brass, dying away."""
    out = silence(0.7)
    place(out, _nian_creak(rng, 0.07, 120.0, 260.0, LACQUER_MODES), 0.0, 0.6)
    place(out, _spring(0.3, [(0.0, pitch("D5")), (0.05, pitch("A5")), (0.3, pitch("G5"))], 17.0, 0.05), 0.0, 0.3)
    place(out, _clack(rng, 1400.0, 0.012), 0.03, 0.8)
    _sprinkle(rng, out, 0.04, 0.5, 34, lambda: _joint_grain(rng), 0.6, 0.15)
    return out


def firecracker_light(rng: np.random.Generator) -> np.ndarray:
    """A bundle is golfed: a club 'tok' on a fat paper bundle (duller than the
    ball, a crunch of paper) and the fuse catching, a sputtering fizz."""
    out = silence(0.6)
    place(out, _norm(wood_tok(pitch("A5"), 0.1, 0.014)), 0.0, 1.0)
    place(out, _norm(body_thump(260.0, 150.0, 0.08, 0.015)), 0.0, 0.4)
    t = times(0.05)
    crunch = fft_band(noise(rng, len(t)), 1500.0, 7000.0) * _rough(rng, len(t), 900.0) * decay(t, 0.012)
    place(out, _norm(crunch), 0.0, 0.5)
    t = times(0.55)
    n = len(t)
    hiss = fft_band(noise(rng, n), 2000.0, 7000.0) * (0.5 + 0.5 * _rough(rng, n, 70.0))
    sparks = np.zeros(n)
    idx = rng.integers(0, n, 80)
    sparks[idx] = rng.uniform(-1, 1, 80)
    sparks = fft_band(sparks, 1500.0, 8000.0)
    fizz = (_norm(hiss) + 0.8 * _norm(sparks)) * np.clip(t / 0.03, 0, 1) * decay(t, 0.35)
    place(out, _end_fade(_norm(fizz)), 0.03, 0.3)
    return saturate(out, TOK_DRIVE)


def _cracker_pop(rng: np.random.Generator, size: float) -> np.ndarray:
    """One firecracker going off: a hard crack, a short boom under it and a
    puff of paper; `size` 0..1."""
    out = silence(0.16)
    t = times(0.05)
    crack = fft_band(noise(rng, len(t)), 1000.0, 6000.0) * decay(t, 0.003 + 0.004 * size)
    place(out, _norm(crack), 0.0, 1.0)
    place(out, _norm(body_thump(rng.uniform(170, 230), 75.0, 0.16, 0.015 + 0.02 * size)), 0.0, 0.3 + 0.2 * size)
    t = times(0.06)
    paper = fft_band(noise(rng, len(t)), 2000.0, 8000.0) * _rough(rng, len(t), 600.0) * attack_decay(t, 0.004, 0.015)
    place(out, _norm(paper), 0.004, 0.25)
    return _end_fade(_norm(out))


def firecracker_burst(rng: np.random.Generator) -> np.ndarray:
    """A bundle goes off: a big first BANG, then a ragged string of cracker
    pops (22, 25-85 ms apart, a few doubled up), a little punch from
    saturation and an open-air slap, and paper shreds raining down."""
    out = silence(1.6)
    place(out, _cracker_pop(rng, 1.0), 0.0, 1.0)
    at = 0.06
    for i in range(CRACKER_POPS - 1):
        gain = rng.uniform(0.5, 0.95) * (1 - 0.35 * i / CRACKER_POPS)
        place(out, _cracker_pop(rng, rng.uniform(0.2, 0.8)), at, gain)
        if rng.uniform() < 0.2:  # two going off at once
            place(out, _cracker_pop(rng, 0.3), at + rng.uniform(0.008, 0.015), gain * 0.6)
        at += rng.uniform(*CRACKER_GAP)
    out = saturate(out, CRACKER_DRIVE)
    out = reverb(out, rng, length=0.6, time_constant=0.1, wet=0.25, brightness=6000.0)
    _sprinkle(rng, out, 0.3, 1.45, 30,
              lambda: _end_fade(fft_band(noise(rng, 900), 2500.0, 9000.0) * decay(times(900 / SR), 0.004)),
              0.08, 0.6)
    return out


def nian_cable_lash(rng: np.random.Generator) -> np.ndarray:
    """A cable lash (the AI's): a whoosh rising into an electric whip crack (a
    hard snap and a bright FM zap falling 4.5 kHz -> 300 Hz), then a digital
    buzz, a square D3 chopped at 50 Hz and bit-crushed, with static crackle."""
    out = silence(0.65)
    place(out, _swish(rng, 0.17, 500.0, 3000.0, q=1.8, peak_at=0.9), 0.0, 0.55)
    hit = 0.15
    place(out, _norm(click(rng, 0.003, 1200.0, 14000.0)), hit, 1.0)
    t = times(0.14)
    f = 300.0 + 4200.0 * np.exp(-t / 0.03)
    zap = osc(f + 0.8 * f * osc(f * 1.5, len(t)), len(t)) * decay(t, 0.05) * np.clip(t / 0.0005, 0, 1)
    place(out, _end_fade(_norm(zap)), hit, 0.55)
    t = times(0.45)
    gate = _soft_gate((np.sin(2 * np.pi * 50.0 * t) > -0.2).astype(float), 600.0)
    buzz = _crush(_beep(pitch("D3"), 0.45, rolloff=1.0, attack=0.001, release=0.05) * gate, 4, 3)
    buzz = fft_band(buzz, 120.0, 7000.0) * decay(t, 0.13)
    place(out, _end_fade(_norm(buzz)), hit + 0.005, 0.5)
    _sprinkle(rng, out, hit + 0.01, 0.55, 16, lambda: _norm(click(rng, 0.002, 3000.0, 12000.0)), 0.3, 0.12)
    return out


def nian_collapse(rng: np.random.Generator) -> np.ndarray:
    """Defeated: all five cables go slack at once (twangs sagging down from
    A4 D5 G4 F4 D4), the joints groan, and the puppet falls in a heap: three
    big hollow clonks and a long clatter of wood and brass settling, a last
    rivet spinning down to rest."""
    out = silence(2.2)
    for i, note in enumerate(CABLE_NOTES):
        place(out, _slack(rng, note, 0.6, rng.uniform(0.35, 0.5)), i * 0.06, 0.35)
    place(out, _nian_creak(rng, 0.55, 70.0, 22.0, LACQUER_MODES), 0.05, 0.4)
    for at, freq, gain in ((0.32, 210.0, 1.0), (0.58, 240.0, 0.8), (0.9, 190.0, 0.85)):
        clonk = _norm(wood_tok(freq, 0.35, 0.05)) + 0.9 * _norm(body_thump(150.0, 60.0, 0.35, 0.07))
        place(out, _end_fade(_norm(saturate(clonk, 1.6))), at, gain)
    for at in np.sort(0.3 + rng.exponential(0.45, 70)):
        if at < 1.7:
            place(out, _joint_grain(rng), at, 0.5 * np.exp(-(at - 0.3) / 0.9) * rng.uniform(0.4, 1.0))
    at, gap = 1.45, 0.09
    while gap > 0.008:  # a rivet spinning down flat
        place(out, _rivet(rng, 3900.0), at, 0.12)
        at += gap
        gap *= 0.8
    return out


def nian_eye(rng: np.random.Generator) -> np.ndarray:
    """The handover to LAO-9000: a deep digital swell (a crushed square chord
    D2 A2 D3, opening from a dull rumble to bright), the eye opening (a square
    glide up D4 -> D6), then the AI's terminal: the Enter key, its start-up
    chime pair (D6 and A6, the reboot's chime voice) and the cursor blinking
    on D7."""
    t = times(3.0)
    n = len(t)
    out = np.zeros(n)
    chord = np.zeros(n)
    for note, det in (("D3", 0.995), ("D3", 1.005), ("A3", 1.0), ("D4", 0.998)):
        chord += _beep(pitch(note) / 2 * det, 3.0, rolloff=1.0, attack=0.3, release=0.6)
    opening = swell(t, 1.4, 2.0, 0.7)
    bright = fft_band(chord, high=2500.0)
    dull = fft_band(chord, high=220.0)
    swell_layer = dull * (1 - opening) * swell(t, 1.0, 1.5, 1.2) + bright * opening
    swell_layer += 0.35 * _crush(bright, 5, 3) * opening
    place(out, _norm(swell_layer) * np.clip(t / 0.5, 0, 1), 0.0, 0.55)
    tg = times(0.4)
    glide = _beep(sweep(pitch("D4"), pitch("D6"), len(tg)), 0.4, rolloff=1.3, attack=0.02, release=0.1)
    place(out, _norm(_crush(glide, 6, 2)), 1.05, 0.25)
    place(out, _key_clack(rng, weight=0.9, cap_hz=1700.0, bottom_hz=330.0, upstroke=0.05), 1.48, 0.7)
    place(out, _ui_chime(pitch("D6"), 1.2, 0.4, glass=0.15), 1.52, 0.42)
    place(out, _ui_chime(pitch("A6"), 1.2, 0.35, glass=0.15), 1.56, 0.36)
    for at in (2.0, 2.45):
        place(out, _beep(pitch("D7"), 0.03, rolloff=1.6, release=0.01), at, 0.12)
    return reverb(out, rng, length=1.2, time_constant=0.35, wet=0.3)


# --- The Shadow Puppet Stage's own sounds (the Nian's arena) ---------------------
# An old theatre stage: brass curtain rails, velvet drapes, hemp rope over
# wooden pulleys and worn floorboards. Built like the puppet's own sounds (stick-
# slip creaks through resonant modes, wood toks, metal pings), levelled under
# the Nian's cues: these are the stage, the Boss and the fight come first.

ROPE_MODES = [(310.0, 0.02), (540.0, 0.016), (910.0, 0.012), (1520.0, 0.008), (2400.0, 0.005)]  # hemp on a pulley
BOARD_GROAN_MODES = [(118.0, 0.09), (205.0, 0.07), (340.0, 0.05), (560.0, 0.035), (930.0, 0.022),
                     (1480.0, 0.012)]  # a long worn floorboard flexing (higher than STAGE_MODES, so it reads)
CURTAIN_RING_NOTES = ("D6", "F6", "G6", "A6", "C7")  # the brass rings, on D minor pentatonic
CURTAIN_RINGS = 16            # rings rattling along the rail as the lane is marked
CURTAIN_FLAP_HZ = 11.0        # velvet folds flapping as the drape sweeps
STAGE_SPLINTERS = 14          # splinter grains as a board breaks away


def _curtain_ring(rng: np.random.Generator, note: str) -> np.ndarray:
    """One brass curtain ring knocking along the rail: a small bell-like ping
    on its note with a short scrape of metal on metal."""
    out = _ping(pitch(note) * rng.uniform(0.995, 1.005), RING_BELL_MODES, 0.12, rng.uniform(0.018, 0.032))
    t = times(0.03)
    scrape = fft_band(noise(rng, len(t)), 3000.0, 8000.0) * _rough(rng, len(t), 800.0) * decay(t, 0.008)
    place(out, _end_fade(_norm(scrape)), 0.0, 0.35)
    return _end_fade(_norm(out))


def _rail_scrape(rng: np.random.Generator, duration: float) -> np.ndarray:
    """The rings sliding on the brass rail: a thin, grainy metallic hiss."""
    t = times(duration)
    n = len(t)
    s = svf_bandpass(noise(rng, n), 3800.0 + 900.0 * np.sin(2 * np.pi * 3.0 * t), 3.0) * _rough(rng, n, 140.0)
    return _end_fade(_norm(fft_band(s, 2000.0, 9000.0) * swell(t, duration * 0.4, 1.5, duration * 0.3)))


def curtain_warn(rng: np.random.Generator) -> np.ndarray:
    """A lane is marked: a stagehand hauls the rope (a hemp creak over a wooden
    pulley, twice), and the curtain's brass rings rattle along the rail,
    bunching up and spreading out, on D minor pentatonic."""
    out = silence(1.35)
    place(out, _nian_creak(rng, 0.45, 32.0, 70.0, ROPE_MODES, jitter=0.35), 0.0, 0.7)
    place(out, _nian_creak(rng, 0.32, 60.0, 40.0, ROPE_MODES, jitter=0.35), 0.62, 0.5)
    place(out, _rail_scrape(rng, 1.0), 0.1, 0.18)
    at = 0.12
    for i in range(CURTAIN_RINGS):
        gain = rng.uniform(0.45, 0.85) * (0.5 + 0.5 * np.sin(np.pi * min(i / CURTAIN_RINGS * 1.15, 1.0)))
        place(out, _curtain_ring(rng, CURTAIN_RING_NOTES[rng.integers(len(CURTAIN_RING_NOTES))]), at, gain)
        if rng.uniform() < 0.3:  # two rings knocking together
            place(out, _curtain_ring(rng, CURTAIN_RING_NOTES[rng.integers(len(CURTAIN_RING_NOTES))]),
                  at + rng.uniform(0.008, 0.02), gain * 0.5)
        at += rng.uniform(0.035, 0.075)
    return reverb(out, rng, length=0.7, time_constant=0.15, wet=0.2, brightness=5000.0)


def curtain_sweep(rng: np.random.Generator) -> np.ndarray:
    """The curtain sweeps across: a heavy velvet whoosh (a low, slow band of
    noise for the weight, its folds flapping), the rings zipping along the
    rail with it, and the hem's soft thump as it reaches the far side."""
    out = silence(1.0)
    t = times(0.85)
    n = len(t)
    env = swell(t, 0.34, 1.6, 0.16)
    centre = 260.0 + 1100.0 * np.sin(np.pi * np.clip(t / 0.75, 0, 1)) ** 1.3
    whoosh = svf_bandpass(noise(rng, n), centre, 1.1)
    weight = fft_band(noise(rng, n), 50.0, 260.0)
    flap = 0.65 + 0.35 * np.sin(2 * np.pi * CURTAIN_FLAP_HZ * t + 2.0 * np.sin(2 * np.pi * 1.7 * t))
    folds = fft_band(noise(rng, n), 900.0, 4500.0) * _rough(rng, n, 220.0) * flap
    body = _norm(whoosh) + 0.55 * _norm(weight) + 0.4 * _norm(folds)
    place(out, _end_fade(_norm(body * env), 0.05), 0.0, 1.0)
    at = 0.08
    while at < 0.62:
        place(out, _curtain_ring(rng, CURTAIN_RING_NOTES[rng.integers(len(CURTAIN_RING_NOTES))]), at,
              0.16 * rng.uniform(0.6, 1.0))
        at += rng.uniform(0.025, 0.05)
    place(out, _end_fade(_norm(body_thump(150.0, 70.0, 0.18, 0.04))), 0.74, 0.35)
    place(out, _end_fade(_cloth_rustle(rng, 0.14)), 0.72, 0.2)
    return reverb(out, rng, length=0.7, time_constant=0.15, wet=0.15, brightness=4000.0)


def stage_creak(rng: np.random.Generator) -> np.ndarray:
    """Old floorboards groaning under strain: a slow stick-slip groan swelling
    through a long board's modes, a shorter, higher board answering it, and a
    tick or two of grit. Soft onset, so repeats overlap without stacking up."""
    out = silence(1.1)
    place(out, _nian_creak(rng, 0.8, 16.0, 34.0, BOARD_GROAN_MODES, jitter=0.4), 0.0, 1.0)
    place(out, _nian_creak(rng, 0.42, 42.0, 24.0, [(f * 1.6, tc * 0.7) for f, tc in BOARD_GROAN_MODES],
                           jitter=0.4), 0.55, 0.45)
    for _ in range(3):
        place(out, _end_fade(_norm(click(rng, 0.004, 1500.0, 6000.0)), 0.002), rng.uniform(0.3, 0.9), 0.08)
    return reverb(out, rng, length=0.6, time_constant=0.12, wet=0.18, brightness=3500.0)


def _splinter(rng: np.random.Generator) -> np.ndarray:
    """A sliver of wood snapping off or landing: a tiny high tok and a tick."""
    out = _norm(wood_tok(rng.uniform(1400, 3400), 0.04, rng.uniform(0.003, 0.006)))
    place(out, _norm(click(rng, 0.003, 2000.0, 8000.0)), 0.0, 0.5)
    return _end_fade(_norm(out))


def stage_crack(rng: np.random.Generator) -> np.ndarray:
    """A board breaks away: a dry, sharp crack (a snap of noise and a hollow
    board tok ringing the stage's modes), the fibres tearing in a fast crackle,
    and splinters flicking off as it tips."""
    out = silence(0.45)
    t = times(0.06)
    snap = fft_band(noise(rng, len(t)), 700.0, 4800.0) * decay(t, 0.005)
    place(out, _end_fade(_norm(snap)), 0.0, 1.0)
    place(out, _clack(rng, 620.0, 0.02), 0.0, 0.8)
    knock = np.zeros(int(0.3 * SR))
    knock[0] = 1.0
    place(out, _end_fade(_norm(_convolve(knock, _nian_modes_ir(STAGE_MODES[1:], 1.4)))), 0.002, 0.45)
    at = 0.012
    for _ in range(9):  # the fibres tearing
        place(out, _end_fade(_norm(stone_crack(rng, rng.uniform(0.0, 0.4)))), at, rng.uniform(0.25, 0.55))
        at += rng.uniform(0.006, 0.014)
    _sprinkle(rng, out, 0.09, 0.36, STAGE_SPLINTERS, lambda: _splinter(rng), 0.22, 0.15)
    return saturate(out, 1.6)


PUPPET_STAGE_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "curtain_warn": (curtain_warn, 0.15),
    "curtain_sweep": (curtain_sweep, 0.12),
    "stage_creak": (stage_creak, 0.2),
    "stage_crack": (stage_crack, 0.08),
}


NIAN_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "nian_creak": (nian_creak, 0.06),
    "nian_swipe": (nian_swipe, 0.06),
    "nian_stomp": (nian_stomp, 0.15),
    "nian_horn_charge": (nian_horn_charge, 0.15),
    "nian_dance": (nian_dance, 0.2),
    "nian_string_cut": (nian_string_cut, 0.15),
    "nian_flinch": (nian_flinch, 0.1),
    "firecracker_light": (firecracker_light, 0.08),
    "firecracker_burst": (firecracker_burst, 0.2),
    "nian_cable_lash": (nian_cable_lash, 0.1),
    "nian_collapse": (nian_collapse, 0.3),
    "nian_eye": (nian_eye, 0.4),
}


# --- Golf-Fu course obstacles (docs/golf-fu-course.md, "Look and sound") --------
# Koi ponds and plunge pools, the void off a Plank (a Dunk, the lost-ball
# rule), Taiko drums, the Mook jong, the bamboo Water wheel, Stream channels,
# the Dragon mouth and Planks. Warm, wooden and bamboo: hardwood clacks,
# hollow bamboo, stone and water. File names are proposed event names
# (`golf_fu_<obstacle>_<what>`), like the sim's golf_fu_cup / _bump / _land.
# Pitched parts sit on D minor pentatonic. They are matched by loudness like
# the Bosses' cues (see BOSS_PREFIXES), each with its own offset
# (GOLF_FU_LEVEL_DB), so the ball's splash sits under the fighter's and the
# loops sit under play.

BAMBOO_MODES = [(480.0, 0.035), (1130.0, 0.02), (2240.0, 0.011), (3700.0, 0.006)]   # a hollow bamboo tube
JONG_MODES = [(360.0, 0.04), (870.0, 0.024), (1650.0, 0.013), (2800.0, 0.007)]      # the mook jong's hardwood
WHEEL_MODES = [(120.0, 0.09), (290.0, 0.06), (640.0, 0.035), (1350.0, 0.018)]       # the wheel's bamboo frame
LONG_PLANK_MODES = [(140.0, 0.07), (320.0, 0.045), (660.0, 0.028), (1240.0, 0.014)]  # a Plank over the void
STONE_MODES = [(95.0, 0.06), (230.0, 0.035), (560.0, 0.018), (1350.0, 0.008), (2600.0, 0.004)]  # the dragon's jaws
TAIKO_TAKES = (("D2", "D4", "A5"), ("C2", "C4", "G5"), ("F2", "F4", "C6"))  # (drum, spring from, spring to)
JONG_CLACK_HZ = (1050.0, 1250.0, 1450.0)   # the arm's tok, one per take
JONG_REVERSAL_NOTES = ("A4", "D5")        # the arm's spring twanging as it reverses
PLANK_CREAK_TAKES = ((22.0, 48.0, 0.42), (40.0, 18.0, 0.5), (30.0, 60.0, 0.36))  # (jerks/s from, to, seconds)
JONG_WHIRR_SECONDS = 4.0     # loop length: one turn of GOLF_FU_JONG_TURN (4 s); whole cycles of everything in it
JONG_WHIRR_PASSES = 3        # arm passes in one loop (three arms, one turn)
GAUNTLET_BEAT = 1.0          # s: the dummy gauntlet's beat (clacks at 0, 1, 2 s, the DONG at 3 s of its 4 s cycle)
GAUNTLET_CLACK_HZ = (880.0, 900.0, 870.0)  # the three count-in clacks, about A5
GAUNTLET_DONG = "D2"         # the temple drum as the lane opens
WIND_WARN_SECONDS = 0.8      # the wind dragon's inhale (GOLF_FU_WIND_WARN)
WIND_GUST_SECONDS = 1.2      # its gust's push
WIND_BREEZE_SECONDS = 4.0    # golf_fu_wind_breeze's loop length
KICKER_MODES = [(210.0, 0.05), (470.0, 0.035), (980.0, 0.02), (1900.0, 0.01)]  # a hollow bamboo ramp
BOOST_POPS = 14              # cracker pops in one rocket strip burst
WHEEL_TURN_SECONDS = 2.8     # two paddle beats of GOLF_FU_WHEEL_BEAT (1.4 s)
STREAM_SECONDS = 4.0         # long enough not to be heard repeating
STREAM_BURBLES = 70          # bubbles in one stream loop
PLANK_ROLL_SECONDS = 1.0
PLANK_ROLL_JOINTS = 4        # board joints the ball rolls over in one loop
GOLF_FU_LEVEL_DB = {         # dB off the boss loudness target
    "golf_fu_dunk_ball": -3.0, "golf_fu_pond_ringout": 0.0, "golf_fu_dunk_void": -5.0,
    "golf_fu_dunk_return": -6.0,
    "golf_fu_taiko_1": -3.0, "golf_fu_taiko_2": -3.0, "golf_fu_taiko_3": -3.0,
    "golf_fu_jong_clack_1": -3.0, "golf_fu_jong_clack_2": -3.0, "golf_fu_jong_clack_3": -3.0,
    "golf_fu_jong_strike": 0.0, "golf_fu_jong_whirr": -9.0, "golf_fu_jong_reversal": 1.0,
    "golf_fu_wheel_turn": -10.0, "golf_fu_wheel_slap": -4.5, "golf_fu_wheel_strike": 0.0,
    "golf_fu_stream": -8.0,
    "golf_fu_mouth_close": -2.0, "golf_fu_mouth_open": -7.0, "golf_fu_mouth_swallow": -2.0,
    "golf_fu_mouth_spit": -1.0,
    "golf_fu_plank_creak_1": -6.0, "golf_fu_plank_creak_2": -6.0, "golf_fu_plank_creak_3": -6.0,
    "golf_fu_plank_roll": -8.0,
    "golf_fu_jong_cadence": 0.0, "golf_fu_jong_dong": 1.0,
    "golf_fu_wind_inhale": -4.0, "golf_fu_wind_gust": -2.0, "golf_fu_wind_breeze": -8.0,
    "golf_fu_kicker_roll": -4.0, "golf_fu_kicker_launch": 0.0, "golf_fu_kicker_rollback": -4.0,
    "golf_fu_kicker_clunk": -2.0, "golf_fu_balustrade_knock": -3.0,
    "golf_fu_rocket_boost": 0.0,
}


def _loop_tone(freq: float, n: int) -> np.ndarray:
    """A sine with a whole number of cycles in n samples, so a loop stays seamless."""
    cycles = max(1, round(freq * n / SR))
    return np.sin(2 * np.pi * cycles * np.arange(n) / n)


def _loop_pulses(n: int, count: int, width: float, offset: float = 0.0) -> np.ndarray:
    """`count` evenly spaced smooth bumps (0..1) round a loop of n samples,
    each about `width` of the spacing wide: a periodic envelope."""
    ph = (np.arange(n) / n * count + offset) % 1.0
    d = np.minimum(ph, 1.0 - ph) / max(width, 1e-6)
    return np.exp(-0.5 * (d * 3.0) ** 2)


def _loop_creak(rng: np.random.Generator, n: int, rate: np.ndarray, modes: list[tuple[float, float]],
                level: np.ndarray) -> np.ndarray:
    """Stick-slip creak round a loop: jerks at `rate` a second, scaled by
    `level`, rung circularly through `modes`, so it stays seamless."""
    cycles = np.cumsum(rate) / SR
    jerks = np.zeros(n)
    idx = np.flatnonzero(np.diff(np.floor(cycles)) > 0) + 1
    jerks[idx] = rng.uniform(0.4, 1.0, len(idx))
    return _norm(_ring(jerks * level, modes))


def _gulp(rng: np.random.Generator, duration: float, f_start: float, f_end: float) -> np.ndarray:
    """A cartoon swallow 'glk': a throaty formant gliding down over a low
    thump, closing with a wet click."""
    t = times(duration)
    n = len(t)
    f0 = sweep(f_start, f_end, n)
    voice = fft_band(np.sign(osc(f0 * 0.5, n)) * 0.3 + noise(rng, n) * 0.4, 60.0, 2500.0)
    throat = svf_bandpass(voice, sweep(1100.0, 380.0, n), 3.0)
    out = _norm(throat * swell(t, duration * 0.3, 1.4, duration * 0.3))
    place(out, _norm(body_thump(f_start, f_end * 0.6, duration, duration * 0.4)), 0.0, 0.8)
    place(out, _norm(click(rng, 0.004, 1500.0, 5000.0)), duration * 0.75, 0.35)
    return _end_fade(_norm(out), 0.02)


def _stone_grind(rng: np.random.Generator, duration: float, centre_from: float, centre_to: float) -> np.ndarray:
    """Stone grinding on stone: gritty noise in a gliding band, broken into
    grains, rung through the jaws' modes."""
    t = times(duration)
    n = len(t)
    grit = svf_bandpass(noise(rng, n), sweep(centre_from, centre_to, n), 1.6) * _rough(rng, n, 90.0)
    out = 0.6 * _norm(grit) + 0.4 * _norm(_resonate(grit, STONE_MODES, 0.3))
    return _norm(out * swell(t, duration * 0.5, 1.2, duration * 0.3))


def _puff(rng: np.random.Generator, duration: float, top: float, attack: float) -> np.ndarray:
    """A soft 'poof' of smoke or dust: a rounded breath of low-passed noise."""
    t = times(duration)
    return _norm(fft_band(noise(rng, len(t)), 120.0, top) * attack_decay(t, attack, duration * 0.25))


def golf_fu_dunk_ball(rng: np.random.Generator) -> np.ndarray:
    """A ball lost into a koi pond or plunge pool: a small light 'plip-bloop'
    (a bubble note gliding up as the water closes over it), a little white
    splash and a few droplets falling back."""
    out = silence(0.55)
    place(out, _small_splash(rng, 0.1), 0.0, 0.8)
    tb = times(0.12)
    bloop = osc(sweep(520.0, 1500.0, len(tb)), len(tb)) * attack_decay(tb, 0.003, 0.035)
    place(out, _end_fade(_norm(bloop)), 0.006, 0.75)
    _sprinkle(rng, out, 0.1, 0.42, 5, lambda: _bubble(rng.uniform(1300, 2600), 0.05, 1.7, 0.01), 0.35, 0.2)
    return reverb(out, rng, length=0.5, time_constant=0.1, wet=0.15, brightness=5000.0)


def golf_fu_pond_ringout(rng: np.random.Generator) -> np.ndarray:
    """A fighter falling into a Koi pond (a Ring-out, not a Dunk; separate
    from the arenas' `splash` so it can be lighter and sillier): a heavy belly-flop
    smack, a broad 'sploosh' of white water, a sinking gurgle and a shower of
    drops coming back down."""
    out = silence(1.2)
    place(out, _small_splash(rng, 1.0), 0.0, 1.0)
    place(out, _slap(rng, 0.06, 900.0, 5000.0, 0.012), 0.0, 0.7)
    t = times(0.7)
    wash = fft_band(noise(rng, len(t)), 500.0, 6000.0) * attack_decay(t, 0.02, 0.14)
    place(out, _norm(wash), 0.01, 0.8)
    at = 0.2
    for i in range(6):  # the gurgle: bubbles rising past the sinking fighter, getting lower
        place(out, _bubble(560.0 - 50 * i + rng.uniform(-30, 30), 0.07, 1.5, 0.02), at, 0.45 * 0.85 ** i)
        at += rng.uniform(0.04, 0.07)
    _sprinkle(rng, out, 0.3, 0.95, 12, lambda: _bubble(rng.uniform(1400, 3200), 0.05, 1.6, 0.009), 0.3, 0.35)
    return reverb(out, rng, length=0.6, time_constant=0.14, wet=0.25, brightness=4500.0)


def golf_fu_dunk_void(rng: np.random.Generator) -> np.ndarray:
    """A ball dropping off a Plank or the course into the void: a little
    falling whistle (A6 sliding down to D5) fading away into airy wind."""
    out = silence(0.75)
    t = times(0.7)
    f = pitch("D5") + (pitch("A6") - pitch("D5")) * np.exp(-t / 0.22)
    tone = osc(f, len(t)) + 0.2 * osc(2 * f, len(t))
    place(out, _end_fade(_norm(tone * attack_decay(t, 0.02, 0.22)), 0.05), 0.0, 0.7)
    place(out, _end_fade(_recede(rng, 0.7, 3200.0, 700.0, q=1.4, attack=0.03, tc=0.2), 0.05), 0.0, 0.5)
    return reverb(out, rng, length=0.7, time_constant=0.2, wet=0.25, brightness=4000.0)


def golf_fu_dunk_return(rng: np.random.Generator) -> np.ndarray:
    """The lost ball popping back onto its spot: a soft 'poof' of smoke and a
    light bamboo 'pok' on D6 with an airy lift to A6, gentle so it never
    sounds like a reward."""
    out = silence(0.45)
    place(out, _puff(rng, 0.3, 1800.0, 0.025), 0.0, 1.0)
    place(out, _norm(_resonate(_norm(wood_tok(pitch("D6"), 0.12, 0.012)), BAMBOO_MODES, 0.12)), 0.03, 0.55)
    place(out, _end_fade(_norm(_chime(pitch("A6"), 0.25, 0.05))), 0.07, 0.18)
    return reverb(out, rng, length=0.5, time_constant=0.1, wet=0.2, brightness=5000.0)


def _golf_fu_taiko(rng: np.random.Generator, take: int) -> np.ndarray:
    """A Taiko drum bounce: a deep boom on the take's drum note with a sharp
    skin slap (so it reads over play), then a springy 'boyoing' launching up
    from the spring note, wobbling as it flies."""
    drum, spring_from, spring_to = TAIKO_TAKES[take]
    out = silence(0.9)
    place(out, _norm(taiko(rng, pitch(drum), 0.85, 0.22, slap=0.2)), 0.0, 1.0)
    place(out, _slap(rng, 0.05, 1500.0, 5000.0, 0.01), 0.0, 0.8)
    place(out, _norm(click(rng, 0.004, 1200.0, 6000.0)), 0.0, 0.4)
    f_from, f_to = pitch(spring_from), pitch(spring_to)
    boing = _spring(0.45, [(0.0, f_from), (0.08, f_to * 0.7), (0.3, f_to)], wobble=14.0, depth=0.06,
                    harmonics=0.6)
    place(out, _end_fade(boing, 0.04), 0.02, 0.42)
    return reverb(out, rng, length=0.8, time_constant=0.18, wet=0.18, brightness=4000.0)


def golf_fu_taiko_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_taiko(rng, 0)


def golf_fu_taiko_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_taiko(rng, 1)


def golf_fu_taiko_3(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_taiko(rng, 2)


def _jong_clack(rng: np.random.Generator, take: int) -> np.ndarray:
    """A Mook jong arm cracking into a ball (and its clack on each pass): a
    hard hardwood tok rung through the post's modes, with a dry knock."""
    out = silence(0.25)
    place(out, _clack(rng, JONG_CLACK_HZ[take] * rng.uniform(0.98, 1.02), 0.014), 0.0, 1.0)
    exc = silence(0.25)
    place(exc, _norm(click(rng, 0.004, 400.0, 5000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, JONG_MODES, 0.25)), 0.0, 0.6)
    place(out, _norm(body_thump(320.0, 170.0, 0.1, 0.015)), 0.0, 0.3)
    return _end_fade(out, 0.03)


def golf_fu_jong_clack_1(rng: np.random.Generator) -> np.ndarray:
    return _jong_clack(rng, 0)


def golf_fu_jong_clack_2(rng: np.random.Generator) -> np.ndarray:
    return _jong_clack(rng, 1)


def golf_fu_jong_clack_3(rng: np.random.Generator) -> np.ndarray:
    return _jong_clack(rng, 2)


def golf_fu_jong_strike(rng: np.random.Generator) -> np.ndarray:
    """A wooden dummy's arm striking a fighter: a heavy hardwood clack at
    once (the client can't start it early), a body thump, a cloth slap and
    the arm's whoosh following through."""
    out = silence(0.45)
    hit = 0.0
    place(out, _swish(rng, 0.12, 2400.0, 600.0, q=2.0, peak_at=0.3), 0.03, 0.3)
    place(out, _clack(rng, 820.0, 0.018), hit, 1.0)
    exc = silence(0.3)
    place(exc, _norm(click(rng, 0.005, 300.0, 4000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, JONG_MODES, 0.3)), hit, 0.6)
    place(out, _norm(body_thump(190.0, 75.0, 0.25, 0.05)), hit, 0.7)
    place(out, _slap(rng, 0.05, 1200.0, 6000.0, 0.01), hit + 0.004, 0.45)
    return saturate(_end_fade(out, 0.03), 1.4)


def golf_fu_jong_whirr(rng: np.random.Generator) -> np.ndarray:
    """A wooden dummy turning at its designed pace, a seamless 4 s loop (one
    turn of GOLF_FU_JONG_TURN): three arms sweeping by, each a broad, low
    whoosh, over a slow axle creak. No clacks: those play per pass from the
    sim (golf_fu_jong_clack_*), so a reversal never puts them out of step.
    Whole cycles a loop, circular filters."""
    n = int(round(JONG_WHIRR_SECONDS * SR))
    whoosh = fft_band(noise(rng, n), 350.0, 2200.0)
    passes = _loop_pulses(n, JONG_WHIRR_PASSES, 0.16, offset=0.5)
    body = fft_band(noise(rng, n), 100.0, 450.0) * (0.5 + 0.5 * passes)
    out = _norm(whoosh * passes ** 1.5) + 0.3 * _norm(body)
    rate = 20.0 + 8.0 * _loop_tone(JONG_WHIRR_PASSES / JONG_WHIRR_SECONDS, n)
    out += 0.3 * _loop_creak(rng, n, rate, JONG_MODES, 0.6 + 0.4 * passes)
    return _loop_start(out)


def golf_fu_jong_reversal(rng: np.random.Generator) -> np.ndarray:
    """A Parry on a Mook jong arm reverses its spin: a loud hardwood crack, the
    arm's spring twanging (A4 then D5, starting sharp), and its whoosh
    swinging back the other way."""
    out = silence(0.75)
    place(out, _norm(stone_crack(rng, 0.2)), 0.0, 0.8)
    place(out, _clack(rng, 1150.0, 0.02), 0.0, 1.0)
    exc = silence(0.3)
    place(exc, _norm(click(rng, 0.004, 400.0, 6000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, JONG_MODES, 0.3)), 0.0, 0.6)
    low, high = JONG_REVERSAL_NOTES
    place(out, _twang(rng, low, 0.6, 0.06), 0.01, 0.5)
    place(out, _twang(rng, high, 0.5, 0.05), 0.09, 0.4)
    place(out, _swish(rng, 0.22, 2600.0, 700.0, q=2.0, peak_at=0.4), 0.12, 0.45)
    return reverb(out, rng, length=0.6, time_constant=0.12, wet=0.15, brightness=5000.0)


def golf_fu_wheel_turn(rng: np.random.Generator) -> np.ndarray:
    """A bamboo Water wheel turning, a seamless 2.8 s loop (two paddle beats):
    a creak groaning through the frame that builds into each dip (peaking
    0.25 s before it), water sheeting off the paddle just before it dips,
    the axle knocking as it dips, and drips. Circular filters and
    resonance, wrapped drips."""
    n = int(round(WHEEL_TURN_SECONDS * SR))
    beat = WHEEL_TURN_SECONDS / 2
    beats = _loop_pulses(n, 2, 0.3, offset=0.25 / beat)
    rate = 18.0 + 22.0 * beats
    creak = _loop_creak(rng, n, rate, WHEEL_MODES, 0.25 + 0.75 * beats)
    sheet = fft_band(noise(rng, n), 300.0, 3500.0) * _rough(rng, n, 40.0) * (0.4 + 0.6 * _loop_pulses(n, 2, 0.25, offset=0.12 / beat))
    out = _norm(creak) + 0.35 * _norm(sheet)
    for i in range(2):
        knock = _norm(_hollow_knock(rng, WHEEL_MODES, 0.4, 0.3))
        _place_wrapped(out, knock, i * beat, 0.6)
    for _ in range(14):
        _place_wrapped(out, _bubble(rng.uniform(900, 2200), 0.05, 1.7, 0.01), rng.uniform(0, WHEEL_TURN_SECONDS),
                       rng.uniform(0.1, 0.25))
    return _loop_start(out)


def golf_fu_wheel_slap(rng: np.random.Generator) -> np.ndarray:
    """A Water wheel paddle slapping a ball on downstream: a wet bamboo smack
    (a hollow tube tok and a little spray), quick."""
    out = silence(0.45)
    place(out, _slap(rng, 0.04, 1000.0, 5000.0, 0.008), 0.0, 0.6)
    place(out, _norm(_resonate(_norm(wood_tok(pitch("A5"), 0.15, 0.012)), BAMBOO_MODES, 0.15)), 0.0, 1.0)
    t = times(0.3)
    spray = fft_band(noise(rng, len(t)), 1500.0, 6000.0) * attack_decay(t, 0.005, 0.05)
    place(out, _norm(spray), 0.004, 0.3)
    _sprinkle(rng, out, 0.05, 0.3, 5, lambda: _bubble(rng.uniform(1400, 2800), 0.04, 1.6, 0.008), 0.3, 0.15)
    return _end_fade(out, 0.03)


def golf_fu_wheel_strike(rng: np.random.Generator) -> np.ndarray:
    """A Water wheel paddle thumping a fighter: a heavier wet whack, a deep
    bamboo thud through the wheel's frame, a body thump and a slosh."""
    out = silence(0.6)
    place(out, _slap(rng, 0.06, 800.0, 5000.0, 0.014), 0.0, 0.8)
    place(out, _norm(_hollow_knock(rng, WHEEL_MODES, 0.8, 0.45)), 0.0, 1.0)
    place(out, _norm(_resonate(_norm(wood_tok(pitch("D5"), 0.15, 0.014)), BAMBOO_MODES, 0.15)), 0.0, 0.6)
    place(out, _norm(body_thump(170.0, 60.0, 0.35, 0.07)), 0.0, 0.8)
    place(out, _small_splash(rng, 0.5), 0.02, 0.5)
    return saturate(_end_fade(out, 0.04), 1.4)


def golf_fu_stream(rng: np.random.Generator) -> np.ndarray:
    """A Stream channel's gutter water, a seamless 4 s loop meant to sit quietly
    under play: a soft low wash moving slowly, a gentle high trickle and many
    small burbles (wrapped round the loop; circular filters)."""
    n = int(round(STREAM_SECONDS * SR))
    move = 0.75 + 0.15 * _loop_tone(0.5, n) + 0.1 * _loop_tone(1.25, n)
    wash = fft_band(noise(rng, n), 150.0, 1100.0) * move
    trickle = fft_band(noise(rng, n), 1800.0, 5000.0) * _rough(rng, n, 12.0)
    out = _norm(wash) + 0.25 * _norm(trickle)
    for _ in range(STREAM_BURBLES):
        f = rng.uniform(450, 1700)
        _place_wrapped(out, _bubble(f, 0.06, rng.uniform(1.3, 1.8), rng.uniform(0.008, 0.016)),
                       rng.uniform(0, STREAM_SECONDS), rng.uniform(0.15, 0.45))
    return _loop_start(out)


def golf_fu_mouth_close(rng: np.random.Generator) -> np.ndarray:
    """The Dragon mouth's stone jaws shutting: a short grind as they swing,
    then a heavy stone clunk ringing the jaws, and a little grit falling."""
    out = silence(0.7)
    place(out, _stone_grind(rng, 0.22, 500.0, 900.0), 0.0, 0.35)
    hit = 0.2
    exc = silence(0.4)
    place(exc, _norm(click(rng, 0.006, 300.0, 4000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, STONE_MODES, 0.4)), hit, 1.0)
    place(out, _norm(body_thump(150.0, 55.0, 0.4, 0.07)), hit, 0.9)
    place(out, _norm(stone_crack(rng, 0.5)), hit, 0.5)
    _sprinkle(rng, out, hit + 0.04, 0.6, 6, lambda: _end_fade(_norm(stone_crack(rng, 0.0)), 0.01), 0.2, 0.12)
    return saturate(_end_fade(out, 0.04), 1.3)


def golf_fu_mouth_open(rng: np.random.Generator) -> np.ndarray:
    """The Dragon mouth's jaws grinding open: a slow, rising stone-on-stone
    grind and a low groan, ending on a soft stop."""
    out = silence(0.85)
    place(out, _stone_grind(rng, 0.7, 350.0, 1100.0), 0.0, 0.9)
    t = times(0.7)
    groan = osc(sweep(70.0, 95.0, len(t)), len(t)) * swell(t, 0.4, 1.3, 0.2)
    place(out, _norm(groan), 0.0, 0.35)
    exc = silence(0.25)
    place(exc, _norm(click(rng, 0.005, 300.0, 3000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, STONE_MODES, 0.25)), 0.66, 0.35)
    return _end_fade(out, 0.05)


def golf_fu_mouth_swallow(rng: np.random.Generator) -> np.ndarray:
    """A ball swallowed by the Dragon mouth: a cartoon 'glk' gulp, then the
    ball rumbling and rattling away along the stone body, getting deeper and
    farther off over about 2 s (the ball rides 2.5 s)."""
    out = silence(2.4)
    place(out, _gulp(rng, 0.22, 240.0, 110.0), 0.0, 1.0)
    d = 2.1
    t = times(d)
    n = len(t)
    away = np.exp(-t / 0.9) * np.clip(t / 0.1, 0, 1)
    rumble = fft_band(noise(rng, n), 40.0, 400.0) * _rough(rng, n, 25.0)
    rattle = silence(d)
    at = 0.0
    while at < d * 0.85:  # the ball knocking along the stone throat, slowing as it goes
        place(rattle, _norm(stone_crack(rng, 0.3)), at, rng.uniform(0.4, 1.0))
        at += 0.035 + 0.05 * at / d + rng.uniform(0, 0.02)
    rattle = _resonate(rattle, STONE_MODES, 0.3)
    far = fft_band(rattle, high=2500.0) + fft_band(rattle, low=2500.0) * np.exp(-t / 0.4)
    body = _norm(rumble) + 0.6 * _norm(far)
    place(out, _end_fade(_norm(body * away), 0.08), 0.18, 0.7)
    return _end_fade(out, 0.05)


def golf_fu_mouth_spit(rng: np.random.Generator) -> np.ndarray:
    """The dragon's tail spitting the ball out: a short smoky hiss from its
    vent, then at 0.06 s a 'ptoo' pop and the ball whooshing away in a puff
    of smoke. Played as the ball comes out."""
    out = silence(0.65)
    t = times(0.07)
    hiss = fft_band(noise(rng, len(t)), 800.0, 5000.0) * swell(t, 0.06, 2.0, 0.01)
    place(out, _end_fade(_norm(hiss), 0.01), 0.0, 0.4)
    pop = 0.06
    place(out, _norm(body_thump(260.0, 90.0, 0.2, 0.03)), pop, 1.0)
    place(out, _norm(click(rng, 0.005, 1200.0, 6000.0)), pop, 0.6)
    place(out, _norm(_resonate(_norm(click(rng, 0.004, 300.0, 3000.0)), STONE_MODES, 0.2)), pop, 0.35)
    place(out, _recede(rng, 0.45, 3500.0, 600.0, q=1.6, attack=0.008, tc=0.12), pop + 0.01, 0.7)
    place(out, _puff(rng, 0.45, 1500.0, 0.03), pop + 0.02, 0.6)
    return reverb(out, rng, length=0.6, time_constant=0.12, wet=0.15, brightness=4500.0)


def _gauntlet_dong(rng: np.random.Generator) -> np.ndarray:
    """A temple drum's DONG on D: a deep taiko boom (D2) with a hollow D3 body
    ringing on and a woody skin knock, instant onset."""
    out = silence(1.6)
    f = pitch(GAUNTLET_DONG)
    place(out, _norm(taiko(rng, f, 1.6, 0.4, slap=0.3)), 0.0, 1.0)
    t = times(1.6)
    shell = osc(2 * f, len(t)) * decay(t, 0.5) + 0.3 * osc(3 * f, len(t)) * decay(t, 0.25)
    place(out, _norm(shell * np.clip(t / 0.002, 0, 1)), 0.0, 0.45)
    place(out, _slap(rng, 0.04, 1200.0, 4500.0, 0.008), 0.0, 0.35)
    return _end_fade(out, 0.2)


def golf_fu_jong_dong(rng: np.random.Generator) -> np.ndarray:
    """The dummy gauntlet's lane opening (dummy 1 lifts its arms): the temple
    drum's DONG on its own, so a builder can play it on the sim's event."""
    return reverb(_gauntlet_dong(rng), rng, length=0.9, time_constant=0.25, wet=0.2, brightness=3500.0)


def golf_fu_jong_cadence(rng: np.random.Generator) -> np.ndarray:
    """The dummy gauntlet's whole count-in, one 4 s cycle from its start: a dry
    wooden clack on each beat (0, 1, 2 s), then the temple drum's DONG at
    3.0 s as dummy 1 lifts its arms and the lane opens."""
    out = silence(4.4)
    for i, hz in enumerate(GAUNTLET_CLACK_HZ):
        clack = _clack(rng, hz, 0.014)
        exc = silence(0.25)
        place(exc, _norm(click(rng, 0.004, 400.0, 5000.0)), 0.0, 1.0)
        place(clack, _norm(_resonate(exc, JONG_MODES, 0.25))[: len(clack)], 0.0, 0.4)
        place(out, _norm(clack), i * GAUNTLET_BEAT, 0.7)
    place(out, _gauntlet_dong(rng), 3 * GAUNTLET_BEAT, 1.0)
    return reverb(out, rng, length=0.9, time_constant=0.25, wet=0.18, brightness=4000.0)


def golf_fu_wind_inhale(rng: np.random.Generator) -> np.ndarray:
    """The jade wind dragon drawing breath (its 0.8 s Telegraph): a rising suck
    of air through a stone throat, audible from the start and swelling to a
    catch at 0.8 s, the band climbing 300 Hz -> 2.4 kHz over a hollow jade
    resonance. Start it with the Telegraph."""
    w = WIND_WARN_SECONDS
    out = silence(w + 0.25)
    t = times(w + 0.04)
    n = len(t)
    centre = sweep(300.0, 2400.0, n)
    air = svf_bandpass(noise(rng, n), centre, 2.2) * _rough(rng, n, 30.0)
    throat = _resonate(fft_band(noise(rng, n), 150.0, 1200.0), STONE_MODES[1:4], 0.3)
    rise = (0.35 + 0.65 * np.clip(t / w, 0, 1) ** 1.5) * np.clip(t / 0.02, 0, 1)
    body = (_norm(air) + 0.35 * _norm(throat)) * rise * np.exp(-np.maximum(t - w, 0) / 0.01)
    place(out, _end_fade(_norm(body), 0.03), 0.0, 1.0)
    return reverb(out, rng, length=0.6, time_constant=0.15, wet=0.2, brightness=4000.0)


def golf_fu_wind_gust(rng: np.random.Generator) -> np.ndarray:
    """The wind dragon's exhale, a gust cone across the fairway: a fast
    'FWOOOSH' of breath (band falling 2.6 kHz -> 600 Hz), fluttering as it
    spreads, with a low push under it, held for the gust's whole 1.2 s push
    and falling away between 1.1 and 1.5 s."""
    g = WIND_GUST_SECONDS
    out = silence(g + 0.5)
    t = times(g + 0.35)
    n = len(t)
    centre = 600.0 + 2000.0 * np.exp(-t / 0.35)
    flutter = 0.75 + 0.25 * np.sin(2 * np.pi * (9.0 * t - 2.0 * t * t))
    air = svf_bandpass(noise(rng, n), centre, 1.3) * flutter
    push = fft_band(noise(rng, n), 60.0, 300.0)
    hold = (1 - 0.2 * np.clip(t / (g - 0.1), 0, 1)) * np.clip(t / 0.04, 0, 1)
    fall = 0.5 + 0.5 * np.cos(np.pi * np.clip((t - (g - 0.1)) / 0.4, 0, 1))
    body = (_norm(air) + 0.4 * _norm(push)) * hold * fall
    place(out, _end_fade(_norm(body), 0.15), 0.0, 1.0)
    return reverb(out, rng, length=0.8, time_constant=0.2, wet=0.2, brightness=4000.0)


def golf_fu_wind_breeze(rng: np.random.Generator) -> np.ndarray:
    """Soft ambient wind round the jade dragon, a seamless 4 s loop: a breathy
    low band swelling twice, a faint airy whistle on A5 drifting in and out.
    Whole cycles a loop, circular filters."""
    n = int(round(WIND_BREEZE_SECONDS * SR))
    move = 0.65 + 0.25 * _loop_tone(0.5, n) + 0.1 * _loop_tone(1.25, n)
    low = fft_band(noise(rng, n), 120.0, 900.0) * move
    high = fft_band(noise(rng, n), 1200.0, 3500.0) * (0.6 + 0.4 * _loop_tone(0.75, n)) * move
    whistle = fft_band(noise(rng, n), pitch("A5") * 0.97, pitch("A5") * 1.03, slope=3.0)
    whistle *= 0.5 + 0.5 * _loop_tone(0.25, n)
    out = _norm(low) + 0.35 * _norm(high) + 0.12 * _norm(whistle)
    return _loop_start(out)


def golf_fu_kicker_roll(rng: np.random.Generator) -> np.ndarray:
    """A fast ball hitting a kicker ramp and rolling up it: a hollow knock on
    the ramp's foot, then a hollow bamboo rumble rising in pitch and fading
    as the ball climbs and slows (0.5 s)."""
    out = silence(0.6)
    place(out, _norm(_hollow_knock(rng, KICKER_MODES, 0.3, 0.25)), 0.0, 0.7)
    t = times(0.5)
    n = len(t)
    grain = fft_band(noise(rng, n), 80.0, 2500.0) * _rough(rng, n, 140.0)
    hollow = _resonate(grain, KICKER_MODES, 0.3)
    rumble = _bend(_norm(hollow), np.linspace(0.85, 1.2, n))
    place(out, _end_fade(_norm(rumble * attack_decay(t, 0.02, 0.3)), 0.05), 0.01, 0.8)
    return _end_fade(out, 0.03)


def golf_fu_kicker_launch(rng: np.random.Generator) -> np.ndarray:
    """The ball leaving a kicker ramp's lip: a bright hollow 'thwock' (a bamboo
    tube on D5 through the ramp's modes, a thump) and the ball whooshing
    up and away."""
    out = silence(0.55)
    place(out, _norm(_resonate(_norm(wood_tok(pitch("D5"), 0.15, 0.016)), KICKER_MODES, 0.2)), 0.0, 1.0)
    place(out, _norm(click(rng, 0.004, 1200.0, 6000.0)), 0.0, 0.6)
    place(out, _norm(body_thump(240.0, 110.0, 0.15, 0.025)), 0.0, 0.6)
    place(out, _swish(rng, 0.35, 800.0, 3200.0, q=1.8, peak_at=0.3), 0.02, 0.45)
    return reverb(out, rng, length=0.5, time_constant=0.1, wet=0.15, brightness=5000.0)


def golf_fu_kicker_rollback(rng: np.random.Generator) -> np.ndarray:
    """A ball too slow for a kicker ramp: its rumble dying as it stalls near
    the top, a hush, then rolling back down faster (pitch falling), fading
    out by 0.75 s. Play golf_fu_kicker_clunk when it reaches the foot."""
    out = silence(0.8)
    t = times(0.3)
    n = len(t)
    up = _resonate(fft_band(noise(rng, n), 80.0, 2200.0) * _rough(rng, n, 120.0), KICKER_MODES, 0.25)
    up = _bend(_norm(up), np.linspace(1.1, 1.3, n)) * decay(t, 0.1)
    place(out, _end_fade(_norm(up), 0.05), 0.0, 0.6)
    t = times(0.45)
    n = len(t)
    down = _resonate(fft_band(noise(rng, n), 80.0, 2200.0) * _rough(rng, n, 140.0), KICKER_MODES, 0.25)
    env = np.clip(t / 0.25, 0, 1) ** 1.5 * (0.5 + 0.5 * np.cos(np.pi * np.clip((t - 0.25) / 0.2, 0, 1)))
    down = _bend(_norm(down), np.linspace(1.3, 0.9, n)) * env
    place(out, _end_fade(_norm(down), 0.02), 0.3, 0.7)
    return _end_fade(out, 0.03)


def golf_fu_kicker_clunk(rng: np.random.Generator) -> np.ndarray:
    """A rolled-back ball clunking off the kicker ramp's foot onto the fairway:
    a hollow wooden clunk through the ramp's modes."""
    out = silence(0.35)
    place(out, _norm(_hollow_knock(rng, KICKER_MODES, 0.7, 0.3)), 0.0, 1.0)
    return _end_fade(out, 0.03)


def golf_fu_balustrade_knock(rng: np.random.Generator) -> np.ndarray:
    """A ball knocking off a lacquered wooden balustrade (the banked hairpins'
    rail): a crisp hollow wood knock with a short ring. For golf_fu_bump on
    wooden rails, in place of impact_thud; pitch it 0.9-1.1."""
    out = silence(0.3)
    place(out, _norm(_hollow_knock(rng, BAMBOO_MODES, 0.2, 0.25)), 0.0, 1.0)
    place(out, _norm(wood_tok(pitch("D5"), 0.12, 0.014)), 0.0, 0.5)
    return _end_fade(out, 0.03)


def golf_fu_rocket_boost(rng: np.random.Generator) -> np.ndarray:
    """A ball crossing a rocket strip: a crackling burst, a quick ragged
    run of 14 small cracker pops in 0.35 s over a 'fwoomp' of push, then a
    sprinkle of paper. Short, so a re-armed strip can go off again."""
    out = silence(0.7)
    place(out, _cracker_pop(rng, 0.8), 0.0, 1.0)
    place(out, _norm(body_thump(180.0, 70.0, 0.2, 0.04)), 0.0, 0.5)
    at = 0.03
    for i in range(BOOST_POPS - 1):
        place(out, _cracker_pop(rng, rng.uniform(0.1, 0.5)), at, rng.uniform(0.45, 0.9) * (1 - 0.4 * i / BOOST_POPS))
        at += rng.uniform(0.015, 0.035)
    out = saturate(out, CRACKER_DRIVE)
    out = reverb(out, rng, length=0.5, time_constant=0.08, wet=0.2, brightness=6000.0)
    _sprinkle(rng, out, 0.2, 0.6, 12,
              lambda: _end_fade(fft_band(noise(rng, 900), 2500.0, 9000.0) * decay(times(900 / SR), 0.004)),
              0.06, 0.3)
    return out


def _golf_fu_plank_creak(rng: np.random.Generator, take: int) -> np.ndarray:
    """A Plank creaking under a fighter's step: a stick-slip groan through the
    long board's modes, with a soft knock as the weight lands. Soft enough
    to repeat on every step."""
    rate_from, rate_to, d = PLANK_CREAK_TAKES[take]
    out = silence(d + 0.05)
    place(out, _norm(_plank_knock(rng, 0.3)), 0.0, 0.35)
    place(out, _nian_creak(rng, d, rate_from, rate_to, LONG_PLANK_MODES, jitter=0.35), 0.02, 1.0)
    return _end_fade(out, 0.03)


def golf_fu_plank_creak_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_plank_creak(rng, 0)


def golf_fu_plank_creak_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_plank_creak(rng, 1)


def golf_fu_plank_creak_3(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_plank_creak(rng, 2)


def golf_fu_plank_roll(rng: np.random.Generator) -> np.ndarray:
    """A ball rolling along a Plank, a seamless 1 s loop: a hollow wooden
    rumble ringing the plank's modes, the grain buzzing under the ball and a
    tick at each board joint. Circular filters and resonance."""
    n = int(round(PLANK_ROLL_SECONDS * SR))
    grain = fft_band(noise(rng, n), 80.0, 2500.0) * _rough(rng, n, 160.0)
    hollow = _ring(grain, LONG_PLANK_MODES)
    out = _norm(hollow) + 0.3 * _norm(fft_band(grain, 600.0, 3500.0))
    out *= 0.85 + 0.15 * _loop_tone(PLANK_ROLL_JOINTS / PLANK_ROLL_SECONDS, n)
    for i in range(PLANK_ROLL_JOINTS):
        tick = _norm(_hollow_knock(rng, LONG_PLANK_MODES, 0.1, 0.15))
        _place_wrapped(out, tick, (i + rng.uniform(0.4, 0.6)) / PLANK_ROLL_JOINTS * PLANK_ROLL_SECONDS, 0.35)
    return _loop_start(out)


# --- Golf-Fu gimmicks, second batch (docs/golf-fu-course.md, "The gimmicks") ---
# Rocket strips, gong walls, the gong gate, teleport lanterns, lacquer and
# sticky rice, magnet jade, the moving cup, the giant abacus, the temple bell,
# carry zones, the turning courtyard, dragon boats, the tide, the pachinko
# board, the dragon's back tiles, the see-saw bridge, the Front-runner's
# lantern and hedges. Same style and levelling as the first batch: impacts
# land at once (a Telegraph that comes before an impact is its own file),
# loops are built only from circular pieces, and pitched parts sit on
# D minor pentatonic.

GONG_WALL_NOTES = ("D5", "F5", "G5", "A5", "C6")   # one gong per note along a gong wall
GATE_GONG_NOTE = "D4"          # the gong beside the gong gate
GATE_OPEN_SECONDS = 0.9        # ends before the first ding (3 s left of GOLF_FU_GATE_OPEN 4 s, so 1 s in)
GATE_DING_NOTE = "A5"          # the countdown ding at 3, 2 and 1 s left
GATE_SHUDDER_SECONDS = 0.5     # the portcullis shudders this long before it falls
GATE_CHAIN_MODES = [(1.0, 1.0, 1.0), (2.32, 0.6, 0.6), (3.87, 0.4, 0.4)]  # iron chain links
LANTERN_IN_NOTES = ("D6", "A6")   # entry chime: a rising fifth
LANTERN_OUT_NOTES = ("A6", "D7")  # exit chime, a fourth higher again
LANTERN_SECONDS = 0.38         # under GOLF_FU_LANTERN_TIME 0.4 s, so in and out never overlap
GLIDE_SECONDS = 2.0            # lacquer glide loop
GLIDE_SQUEAK_HZ = 1760.0       # the lacquer's squeak, about A6
MAGNET_HUM_SECONDS = 2.0
MAGNET_HUM_NOTES = ("D3", "A3", "D4")  # the jade hum's chord
MAGNET_SNAP_NOTE = "D7"
CUP_TRACK_SECONDS = 2.0
BEAD_MODES = [(310.0, 0.05), (720.0, 0.03), (1380.0, 0.016), (2350.0, 0.008)]  # a 2 m hardwood bead
ABACUS_CLACK_HZ = (760.0, 880.0, 1010.0)   # one per take
BELL_SECONDS = 3.8             # under GOLF_FU_BELL_COOLDOWN 4 s
BELL_PRIME = "D3"
# The temple bell's partials: (ratio over the prime, level, decay s). Hum D2,
# prime D3, a minor-third tierce (F3), quint A3, nominal D4, then G4, A4, D5
# and short strike partials. A minor-third bell, so it sits in D minor.
BELL_PARTIALS = [(0.5, 0.9, 3.4), (1.0, 1.0, 2.6), (1.189, 0.55, 2.0), (1.498, 0.4, 1.5), (2.0, 0.75, 1.2),
                 (2.67, 0.4, 0.9), (3.0, 0.35, 0.8), (4.0, 0.3, 0.6), (5.9, 0.2, 0.35), (8.2, 0.14, 0.2),
                 (11.3, 0.1, 0.08)]
BELL_WARBLE_HZ = 0.45          # each partial's split twin beats this much off: the big bell's 'wah-wah'
COURT_TURN_SECONDS = 4.0
COURT_DOOR_NOTES = ("D6", "A6")
BOAT_SECONDS = 2.0             # the dragon boat loop: four paddle strokes
BOAT_STROKES = 4
BOAT_DRUM = "D3"
BOAT_HORN_NOTE = "A3"          # the departure horn's blast (a fifth over the paddle drum's D3)
BOAT_HORN_SECONDS = 1.6        # sounds 1.5 s before the boat leaves its 5 s dock
BOAT_HORN_SCOOP = 0.94         # the blast starts this far under the note and slides up into it
TIDE_SECONDS = 2.0             # flooding and draining (the old tide cycle; the river no longer drains)
RIVER_BELL_NOTE = "G5"
RIVER_BELL_GAP = 0.55          # s between the river bell's two strokes
PACHINKO_SECONDS = 1.5
PACHINKO_NOTES = ("D6", "F6", "G6", "A6", "C7", "D7", "F7")  # the pegs' wind-chime notes
TILE_CRUMBLE_SECONDS = 0.6     # GOLF_FU_TILE_CRUMBLE: the crack warning runs this long
TILE_REGROW_SECONDS = 0.5      # the regrow Telegraph; its settle lands here
TILE_REGROW_NOTES = ("D5", "F5", "A5", "D6")
BASALT_MODES = [(180.0, 0.05), (410.0, 0.03), (900.0, 0.016), (1900.0, 0.008), (3300.0, 0.004)]
SEESAW_MODES = [(105.0, 0.09), (240.0, 0.06), (520.0, 0.035), (1050.0, 0.02)]  # a long bridge on a pivot
SEESAW_CREAK_TAKES = ((14.0, 34.0, 0.7), (32.0, 12.0, 0.75))  # (jerks/s from, to, seconds)
FRONT_RUNNER_BONG = "D2"       # the festival drum
FRONT_RUNNER_CHIMES = ("A6", "G6", "D6", "C6", "A5")  # the wind-chime as the lantern blows out
ROCKET_FIZZ_SECONDS = 2.0
GOLF_FU_GIMMICK_LEVEL_DB = {
    "golf_fu_rocket_armed": -10.0,
    "golf_fu_gong_wall_1": -2.0, "golf_fu_gong_wall_2": -2.0, "golf_fu_gong_wall_3": -2.0,
    "golf_fu_gong_wall_4": -2.0, "golf_fu_gong_wall_5": -2.0,
    "golf_fu_gate_gong": 0.0, "golf_fu_gate_open": -4.0, "golf_fu_gate_ding": -4.0,
    "golf_fu_gate_shudder": -4.0, "golf_fu_gate_slam": 0.0,
    "golf_fu_teleport_in": -4.0, "golf_fu_teleport_out": -4.0,
    "golf_fu_lacquer_glide": -10.0, "golf_fu_rice_squelch": -3.0,
    "golf_fu_magnet_jade_hum": -15.0, "golf_fu_magnet_jade_snap": -3.0,
    "golf_fu_cup_track": -10.0,
    "golf_fu_abacus_clack_1": -2.0, "golf_fu_abacus_clack_2": -2.0, "golf_fu_abacus_clack_3": -2.0,
    "golf_fu_bell_boom": 1.0, "golf_fu_bell_rattle": -4.0,
    "golf_fu_carry_pickup": -5.0, "golf_fu_carry_drop": -4.0,
    "golf_fu_court_turn": -10.0, "golf_fu_court_ratchet": -7.0, "golf_fu_court_door": -2.0,
    "golf_fu_boat_paddle": -9.0, "golf_fu_boat_land": -4.0, "golf_fu_boat_horn": -1.0,
    "golf_fu_tide_rise": -3.0, "golf_fu_tide_drain": -5.0,
    "golf_fu_pachinko_cascade": -4.0,
    "golf_fu_pachinko_peg_1": -6.0, "golf_fu_pachinko_peg_2": -6.0, "golf_fu_pachinko_peg_3": -6.0, "golf_fu_pachinko_peg_4": -6.0, "golf_fu_pachinko_peg_5": -6.0, "golf_fu_pachinko_peg_6": -6.0, "golf_fu_pachinko_peg_7": -6.0, "golf_fu_pachinko_slot_1": -3.0, "golf_fu_pachinko_slot_2": -3.0,
    "golf_fu_tile_crack": -3.0, "golf_fu_tile_crumble": -1.0, "golf_fu_tile_regrow": -5.0,
    "golf_fu_seesaw_creak_1": -5.0, "golf_fu_seesaw_creak_2": -5.0, "golf_fu_seesaw_thump": -2.0,
    "golf_fu_front_runner_on": -2.0, "golf_fu_front_runner_off": -3.0,
    "golf_fu_hedge_brush": -6.0,
}


def _loop_fm(freq: float, mod_hz: float, depth_hz: float, n: int) -> np.ndarray:
    """A sine on `freq` wobbling by +-`depth_hz` at `mod_hz`, both rounded to
    whole cycles in n samples, so a loop stays seamless."""
    k = max(1, round(freq * n / SR))
    m = max(1, round(mod_hz * n / SR))
    beta = depth_hz / (m * SR / n)
    ph = np.arange(n) / n
    return np.sin(2 * np.pi * k * ph + beta * np.sin(2 * np.pi * m * ph))


def _loop_sparks(rng: np.random.Generator, n: int, rate: float, low: float, high: float) -> np.ndarray:
    """Random fizzing sparks round a loop: tiny ticks about `rate` a second,
    band-passed circularly, peak 1."""
    sparks = (rng.uniform(size=n) < rate / SR) * rng.uniform(0.3, 1.0, n) * rng.choice([-1.0, 1.0], n)
    tick = np.zeros(n)
    tick[: int(0.004 * SR)] = decay(times(0.004), 0.0006)[: int(0.004 * SR)]
    ringing = np.fft.irfft(np.fft.rfft(sparks) * np.fft.rfft(tick), n)
    return _norm(fft_band(ringing, low, high))


def _strike(rng: np.random.Generator, low: float = 900.0, high: float = 5000.0, tc: float = 0.008) -> np.ndarray:
    """The hard front of an impact, 1-5 kHz so it reads over play: a slap and a click, peak 1."""
    out = silence(0.06)
    place(out, _slap(rng, 0.05, low, high, tc), 0.0, 1.0)
    place(out, _norm(click(rng, 0.004, low * 1.5, high * 1.8)), 0.0, 0.6)
    return _end_fade(_norm(out), 0.01)


def _wall_gong(rng: np.random.Generator, note: str, duration: float, ring_tc: float) -> np.ndarray:
    """A small bronze gong struck by a ball or a fighter: a hard metal 'tank'
    up front, then the gong's shimmer on `note`, cut short at `ring_tc`."""
    t = times(duration)
    body = gong(pitch(note), duration) * decay(t, ring_tc)
    out = _norm(body)
    place(out, _strike(rng, 1200.0, 6000.0, 0.006), 0.0, 1.3)
    place(out, _ping(pitch(note) * 3.1, ANVIL_MODES, 0.1, 0.012), 0.0, 0.5)
    return _end_fade(_norm(out), 0.05)


def golf_fu_rocket_armed(rng: np.random.Generator) -> np.ndarray:
    """An armed rocket strip's fuses fizzing, a seamless 2 s loop: a hissing
    sputter (3-9 kHz, fluttering) with little sparks spitting, and a faint
    low rumble of powder. Circular filters, sparks wrapped."""
    n = int(round(ROCKET_FIZZ_SECONDS * SR))
    hiss = fft_band(noise(rng, n), 3000.0, 9000.0) * _rough(rng, n, 60.0)
    sputter = 0.7 + 0.3 * _loop_tone(7.0, n)
    sparks = _loop_sparks(rng, n, 90.0, 2000.0, 8000.0)
    rumble = fft_band(noise(rng, n), 150.0, 700.0)
    out = _norm(hiss * sputter) + 0.45 * sparks + 0.25 * _norm(rumble)
    return _loop_start(fft_band(out, high=8000.0))  # nothing piercing in an always-on loop


def _golf_fu_gong_wall(rng: np.random.Generator, take: int) -> np.ndarray:
    return _wall_gong(rng, GONG_WALL_NOTES[take], 0.8, 0.3)


def golf_fu_gong_wall_1(rng: np.random.Generator) -> np.ndarray:
    """A ball banking off a gong wall (or a fighter knocked into it, its BONG):
    the gong on D5 with a hard metal front. Each gong plays its own take."""
    return _golf_fu_gong_wall(rng, 0)


def golf_fu_gong_wall_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_gong_wall(rng, 1)


def golf_fu_gong_wall_3(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_gong_wall(rng, 2)


def golf_fu_gong_wall_4(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_gong_wall(rng, 3)


def golf_fu_gong_wall_5(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_gong_wall(rng, 4)


def golf_fu_gate_gong(rng: np.random.Generator) -> np.ndarray:
    """The gong gate's gong struck: a bigger, deeper gong on D4 with a mallet
    thump and a metal front, blooming and ringing on for 1.5 s."""
    d = 1.8
    t = times(d)
    out = _norm(gong(pitch(GATE_GONG_NOTE), d) * decay(t, 0.7))
    place(out, _norm(body_thump(180.0, 80.0, 0.3, 0.05)), 0.0, 0.6)
    place(out, _strike(rng, 1000.0, 5000.0, 0.008), 0.0, 1.4)
    out = saturate(out, 1.3)
    return reverb(_end_fade(out, 0.2), rng, length=1.0, time_constant=0.3, wet=0.2, brightness=4500.0)


def _chain_clink(rng: np.random.Generator) -> np.ndarray:
    """One link of an iron chain knocking: a small dull metal ping."""
    return _ping(rng.uniform(1100, 1900), GATE_CHAIN_MODES, 0.08, rng.uniform(0.006, 0.014))


def golf_fu_gate_open(rng: np.random.Generator) -> np.ndarray:
    """The gong gate opening: a heavy clank as the portcullis lets go, its
    chain rattling up and a gold shimmer (D5, A5, D6) swelling under it,
    done by 0.9 s so the first countdown ding is clear."""
    d = GATE_OPEN_SECONDS
    out = silence(d)
    place(out, _norm(_hollow_knock(rng, HULL_MODES, 0.6, 0.35)), 0.0, 0.8)
    place(out, _strike(rng, 900.0, 4500.0, 0.01), 0.0, 0.9)
    at = 0.03
    while at < d * 0.7:  # the chain running up, quickening then easing
        place(out, _chain_clink(rng), at, rng.uniform(0.25, 0.5) * (1 - 0.4 * at / d))
        at += 0.025 + 0.02 * abs(at - 0.25) / 0.25 + rng.uniform(0, 0.012)
    t = times(d)
    glow = sum(osc(pitch(nm), len(t)) * w for nm, w in (("D5", 1.0), ("A5", 0.6), ("D6", 0.4)))
    glow = glow * (1 + 0.15 * np.sin(2 * np.pi * 6.0 * t)) * swell(t, 0.5, 1.5, 0.12)
    place(out, _norm(glow), 0.0, 0.4)
    return _end_fade(reverb(out, rng, length=0.5, time_constant=0.12, wet=0.18, brightness=5000.0), 0.08)


def golf_fu_gate_ding(rng: np.random.Generator) -> np.ndarray:
    """The gong gate's countdown: one small bright bell 'ding' on A5. Played at
    3, 2 and 1 s left."""
    out = _ping(pitch(GATE_DING_NOTE), RING_BELL_MODES, 0.6, 0.18)
    place(out, _norm(click(rng, 0.003, 2500.0, 9000.0)), 0.0, 0.4)
    return _end_fade(_norm(out), 0.08)


def golf_fu_gate_shudder(rng: np.random.Generator) -> np.ndarray:
    """The portcullis shuddering 0.5 s before it falls (its Telegraph): the
    chain and bars rattling faster and louder, a creak in the frame. Ends
    as the gate drops; golf_fu_gate_slam follows."""
    d = GATE_SHUDDER_SECONDS
    out = silence(d)
    at = 0.0
    while at < d - 0.02:
        place(out, _chain_clink(rng), at, 0.35 + 0.65 * at / d)
        at += 0.05 - 0.03 * at / d + rng.uniform(0, 0.008)
    place(out, _nian_creak(rng, d, 18.0, 40.0, HULL_MODES, 0.3), 0.0, 0.6)
    t = times(d)
    return _end_fade(_norm(out * (0.45 + 0.55 * t / d)), 0.02)


def golf_fu_gate_slam(rng: np.random.Generator) -> np.ndarray:
    """The portcullis slamming down: an iron-shod timber crash at once, a
    deep thump, iron bars clanging and a little stone grit."""
    out = silence(0.8)
    place(out, _strike(rng, 800.0, 5000.0, 0.012), 0.0, 1.0)
    place(out, _norm(_hollow_knock(rng, HULL_MODES, 1.0, 0.6)), 0.0, 1.0)
    place(out, _norm(body_thump(140.0, 50.0, 0.5, 0.09)), 0.0, 0.8)
    for i in range(3):
        place(out, _ping(rng.uniform(700, 1100), ANVIL_MODES, 0.4, 0.09), 0.003 * i, 0.3)
    place(out, _norm(stone_crack(rng, 0.6)), 0.005, 0.4)
    _sprinkle(rng, out, 0.05, 0.4, 6, lambda: _end_fade(_norm(stone_crack(rng, 0.0)), 0.01), 0.15, 0.12)
    return saturate(_end_fade(out, 0.05), 1.6)


def _paper_whoosh(rng: np.random.Generator, duration: float, rising: bool) -> np.ndarray:
    """A puff of coloured paper: a crisp papery rustle in a band that rises
    (sucked in) or falls (blown out), peak 1."""
    t = times(duration)
    n = len(t)
    a, b = (900.0, 4500.0) if rising else (4500.0, 1200.0)
    paper = svf_bandpass(noise(rng, n), sweep(a, b, n), 1.6) * _rough(rng, n, 350.0)
    env = attack_decay(t, 0.004, duration * 0.35)
    return _end_fade(_norm(paper * env), 0.02)


def golf_fu_teleport_in(rng: np.random.Generator) -> np.ndarray:
    """A ball vanishing into a teleport lantern: a papery 'fwip' sucked in and
    a rising chime (D6, then A6). Done in 0.38 s, before the twin's
    golf_fu_teleport_out."""
    out = silence(LANTERN_SECONDS)
    place(out, _paper_whoosh(rng, 0.2, True), 0.0, 0.55)
    place(out, _strike(rng, 1500.0, 7000.0, 0.005), 0.0, 1.0)
    a, b = LANTERN_IN_NOTES
    place(out, _end_fade(_norm(vx.chime(pitch(a), 0.3, 0.08))), 0.0, 0.5)
    place(out, _end_fade(_norm(vx.chime(pitch(b), 0.26, 0.07))), 0.07, 0.5)
    return _end_fade(out, 0.05)


def golf_fu_teleport_out(rng: np.random.Generator) -> np.ndarray:
    """A ball popping out of the twin lantern: a paper 'poof' blown out, a
    soft pop and the chime answering higher (A6, then D7)."""
    out = silence(LANTERN_SECONDS)
    place(out, _paper_whoosh(rng, 0.25, False), 0.0, 0.9)
    place(out, _norm(body_thump(320.0, 140.0, 0.08, 0.015)), 0.0, 0.5)
    place(out, _norm(click(rng, 0.004, 1500.0, 7000.0)), 0.0, 0.5)
    a, b = LANTERN_OUT_NOTES
    place(out, _end_fade(_norm(vx.chime(pitch(a), 0.3, 0.08))), 0.0, 0.55)
    place(out, _end_fade(_norm(vx.chime(pitch(b), 0.26, 0.07))), 0.06, 0.45)
    return _end_fade(out, 0.05)


def golf_fu_lacquer_glide(rng: np.random.Generator) -> np.ndarray:
    """Sliding on glossy red lacquer, a seamless 2 s loop: a smooth slick
    hiss (1.5-6 kHz) breathing slowly and a faint rubbery squeak (about A6)
    wavering in and out. Volume and pitch from the slider's speed."""
    n = int(round(GLIDE_SECONDS * SR))
    slick = fft_band(noise(rng, n), 1500.0, 6000.0) * (0.75 + 0.25 * _loop_tone(1.0, n))
    body = fft_band(noise(rng, n), 200.0, 1200.0)
    squeak = _loop_fm(GLIDE_SQUEAK_HZ, 5.0, 40.0, n)
    squeak = np.tanh(1.5 * squeak) * np.clip(_loop_tone(0.5, n), 0, 1) ** 2
    out = _norm(slick) + 0.3 * _norm(body) + 0.18 * _norm(squeak)
    return _loop_start(out)


def golf_fu_rice_squelch(rng: np.random.Generator) -> np.ndarray:
    """A ball (or a foot) stopping dead in sticky rice: a wet 'splotch' at
    once, a gloopy squelch sinking and a sticky little suck as it settles."""
    out = silence(0.4)
    place(out, _strike(rng, 600.0, 3500.0, 0.01), 0.0, 1.0)
    place(out, _norm(body_thump(200.0, 90.0, 0.15, 0.03)), 0.0, 0.5)
    place(out, _end_fade(_squelch(rng, 0.25, 1400.0, 450.0, q=5.0, grit=90.0), 0.03), 0.005, 0.75)
    place(out, _suction_pop(rng, 600.0, 1200.0, 0.05), 0.24, 0.35)
    return _end_fade(out, 0.04)


def golf_fu_magnet_jade_hum(rng: np.random.Generator) -> np.ndarray:
    """The magnet jade's hum, a seamless 2 s loop: a soft D chord (D3, A3, D4)
    with a slow beating warble and a glassy shimmer, and a faint swirl of
    air drawn inward. Whole cycles a loop."""
    n = int(round(MAGNET_HUM_SECONDS * SR))
    tone = sum(_loop_tone(pitch(nm), n) * w for nm, w in zip(MAGNET_HUM_NOTES, (1.0, 0.5, 0.6)))
    tone += 0.35 * _loop_tone(pitch("D4") + 1.5, n)  # beats against D4
    tone = np.tanh(1.8 * _norm(tone))  # odd overtones so it carries above 500 Hz
    shimmer = _loop_fm(pitch("A6"), 3.0, 12.0, n) * (0.5 + 0.5 * _loop_tone(1.0, n))
    swirl = fft_band(noise(rng, n), 1500.0, 4000.0) * (0.5 + 0.5 * _loop_tone(1.5, n))
    out = _norm(tone) * (0.85 + 0.15 * _loop_tone(2.0, n)) + 0.12 * shimmer + 0.15 * _norm(swirl)
    return _loop_start(out)


def golf_fu_magnet_jade_snap(rng: np.random.Generator) -> np.ndarray:
    """A ball snapping onto the magnet jade charm: a hard jade 'tink' (D7) at
    once with a small thump, then a magnetic 'zzing' ringing off."""
    out = silence(0.5)
    place(out, _norm(click(rng, 0.004, 2000.0, 9000.0)), 0.0, 0.8)
    place(out, _ping(pitch(MAGNET_SNAP_NOTE), PEARL_MODES, 0.3, 0.05), 0.0, 1.0)
    place(out, _norm(body_thump(300.0, 140.0, 0.1, 0.015)), 0.0, 0.5)
    t = times(0.45)
    zing = osc(pitch("D5") * (1 + 0.03 * np.sin(2 * np.pi * 30 * t) * decay(t, 0.15)), len(t))
    zing = np.tanh(2.0 * zing) * attack_decay(t, 0.01, 0.12)
    place(out, _end_fade(_norm(zing), 0.05), 0.005, 0.35)
    return _end_fade(out, 0.05)


def golf_fu_cup_track(rng: np.random.Generator) -> np.ndarray:
    """The moving cup sliding in its wooden groove, a seamless 2 s neutral
    rumble: a hollow wooden roll through the barge's planks with gritty
    runner noise. The client sets volume from the cup's speed."""
    n = int(round(CUP_TRACK_SECONDS * SR))
    grain = fft_band(noise(rng, n), 60.0, 1800.0) * _rough(rng, n, 50.0)
    hollow = _ring(grain, PLANK_MODES)
    grit = fft_band(noise(rng, n), 1200.0, 4000.0) * _rough(rng, n, 120.0)
    out = _norm(hollow) + 0.4 * _norm(grit)
    out *= 0.85 + 0.15 * _loop_tone(3.0, n)
    return _loop_start(out)


def _golf_fu_abacus_clack(rng: np.random.Generator, take: int) -> np.ndarray:
    """A giant abacus bead struck (or knocking its neighbour): one chunky
    hardwood clack at once rung through the bead, and a short rumble along
    its rod. One knock per file: the sim's contacts give the rest."""
    out = silence(0.55)
    hz = ABACUS_CLACK_HZ[take]
    place(out, _clack(rng, hz, 0.02), 0.0, 1.0)
    exc = silence(0.3)
    place(exc, _norm(click(rng, 0.005, 300.0, 5000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, BEAD_MODES, 0.3)), 0.0, 0.7)
    t = times(0.4)
    n = len(t)
    roll = _resonate(fft_band(noise(rng, n), 100.0, 2000.0) * _rough(rng, n, 80.0), BEAD_MODES, 0.2)
    place(out, _end_fade(_norm(roll) * attack_decay(t, 0.02, 0.07), 0.05), 0.01, 0.25)
    return _end_fade(out, 0.04)


def golf_fu_abacus_clack_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_abacus_clack(rng, 0)


def golf_fu_abacus_clack_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_abacus_clack(rng, 1)


def golf_fu_abacus_clack_3(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_abacus_clack(rng, 2)


def golf_fu_bell_boom(rng: np.random.Generator) -> np.ndarray:
    """The temple bell rung by a fighter knocked into it: a huge bronze BOOM,
    a minor-third bell on D (hum D2, prime D3, tierce F3, quint A3, nominal
    D4) with its slow 'wah-wah' beating, struck hard at once and ringing
    for 3.8 s (its 4 s cooldown)."""
    d = BELL_SECONDS
    t = times(d)
    f0 = pitch(BELL_PRIME)
    body = np.zeros_like(t)
    for ratio, level, tc in BELL_PARTIALS:
        twin = osc(f0 * ratio + BELL_WARBLE_HZ * ratio ** 0.5, len(t), ratio + 1.0)
        body += level * (osc(f0 * ratio, len(t), ratio) + 0.45 * twin) * decay(t, tc)
    body *= np.clip(t / 0.004, 0, 1)
    out = _norm(body)
    place(out, _norm(body_thump(120.0, 55.0, 0.5, 0.1)), 0.0, 0.8)
    out = 0.7 * saturate(out, 2.2)  # the bronze driven, so its mids carry
    place(out, _strike(rng, 700.0, 4500.0, 0.014), 0.0, 1.0)  # the beam's strike on top, the loudest point
    return reverb(_end_fade(out, 0.5), rng, length=1.5, time_constant=0.5, wet=0.22, brightness=3500.0)


def golf_fu_bell_rattle(rng: np.random.Generator) -> np.ndarray:
    """Resting balls shaken loose by the bell's boom: a scatter of little
    ball 'tok's hopping on the flagstones, most at once and thinning out,
    over a puff of dust."""
    out = silence(0.8)
    place(out, _puff(rng, 0.5, 2500.0, 0.01), 0.0, 0.4)
    place(out, _strike(rng, 1500.0, 6000.0, 0.005), 0.0, 1.2)
    place(out, _norm(wood_tok(2200.0, 0.06, 0.006)), 0.0, 0.8)
    at = 0.035
    for i in range(16):
        tok = _norm(wood_tok(rng.uniform(1600, 2800), 0.06, 0.006))
        place(tok, _norm(click(rng, 0.003, 2000.0, 8000.0)), 0.0, 0.5)
        place(out, _end_fade(_norm(tok)), at, rng.uniform(0.5, 0.95) * np.exp(-at / 0.3))
        at += rng.uniform(0.012, 0.06) * (1 + at * 2)
    return _end_fade(out, 0.06)


def golf_fu_carry_pickup(rng: np.random.Generator) -> np.ndarray:
    """A fighter scooping up its own ball: a soft 'pat' of the ball in the
    paws, a cloth rustle and a light rising 'hup' (D5 to A5)."""
    out = silence(0.32)
    place(out, _strike(rng, 600.0, 3500.0, 0.006), 0.0, 0.8)
    place(out, _norm(body_thump(260.0, 160.0, 0.08, 0.015)), 0.0, 0.5)
    place(out, _end_fade(_cloth_rustle(rng, 0.12), 0.02), 0.01, 0.35)
    place(out, _end_fade(_norm(koto(pitch("D5"), 0.18, 0.6, 0.06)), 0.02), 0.03, 0.4)
    place(out, _end_fade(_norm(koto(pitch("A5"), 0.2, 0.6, 0.07)), 0.03), 0.09, 0.4)
    return _end_fade(out, 0.04)


def golf_fu_carry_drop(rng: np.random.Generator) -> np.ndarray:
    """A carried ball knocked loose (or set down): a thud on the stone at once,
    then two little bounces and a falling 'bloop' (A5 to D5)."""
    out = silence(0.5)
    place(out, _strike(rng, 700.0, 4000.0, 0.008), 0.0, 0.9)
    place(out, _norm(body_thump(220.0, 90.0, 0.15, 0.03)), 0.0, 0.8)
    place(out, _norm(wood_tok(1700.0, 0.06, 0.006)), 0.12, 0.45)
    place(out, _norm(wood_tok(1800.0, 0.06, 0.005)), 0.2, 0.25)
    t = times(0.2)
    bloop = osc(sweep(pitch("A5"), pitch("D5"), len(t)), len(t)) * attack_decay(t, 0.005, 0.06)
    place(out, _end_fade(_norm(bloop), 0.03), 0.01, 0.3)
    return _end_fade(out, 0.04)


def golf_fu_court_turn(rng: np.random.Generator) -> np.ndarray:
    """The turning courtyard's ring wall grinding round, a seamless 4 s loop:
    stone dragging on stone (grit rung circularly through stone modes), a
    low groan breathing slowly and timber creaking in the frame."""
    n = int(round(COURT_TURN_SECONDS * SR))
    grit = fft_band(noise(rng, n), 300.0, 3500.0) * _rough(rng, n, 70.0)
    stone = _ring(grit, STONE_MODES)
    groan = fft_band(noise(rng, n), 50.0, 250.0) * (0.7 + 0.3 * _loop_tone(0.5, n))
    creak = _loop_creak(rng, n, 16.0 + 6.0 * _loop_tone(0.75, n), HULL_MODES, 0.6 + 0.4 * _loop_tone(0.25, n))
    out = 0.6 * _norm(grit) + 0.5 * _norm(stone) + 0.35 * _norm(groan) + 0.25 * creak
    return _loop_start(out)


def golf_fu_court_ratchet(rng: np.random.Generator) -> np.ndarray:
    """One click of the courtyard's wooden ratchet: a dry pawl 'tak'. The
    client plays it faster as a door nears a gate."""
    out = silence(0.12)
    place(out, _clack(rng, 1500.0, 0.008), 0.0, 1.0)
    place(out, _norm(_resonate(_norm(click(rng, 0.003, 400.0, 5000.0)), JONG_MODES, 0.1)), 0.0, 0.4)
    return _end_fade(out, 0.02)


def golf_fu_court_door(rng: np.random.Generator) -> np.ndarray:
    """A courtyard door lining up with a gate: a solid wooden 'thunk' as the
    ring's detent drops in, and a bright gold chime (D6 and A6)."""
    out = silence(0.7)
    place(out, _strike(rng, 800.0, 4000.0, 0.01), 0.0, 1.3)
    place(out, _norm(_hollow_knock(rng, HULL_MODES, 0.7, 0.4)), 0.0, 0.8)
    a, b = COURT_DOOR_NOTES
    place(out, _end_fade(_norm(_ping(pitch(a), RING_BELL_MODES, 0.6, 0.2))), 0.005, 0.5)
    place(out, _end_fade(_norm(_ping(pitch(b), RING_BELL_MODES, 0.55, 0.18))), 0.06, 0.4)
    return reverb(_end_fade(out, 0.08), rng, length=0.6, time_constant=0.15, wet=0.15, brightness=5000.0)


def golf_fu_boat_paddle(rng: np.random.Generator) -> np.ndarray:
    """A dragon boat gliding by, a seamless 2 s loop: four paddle strokes (a
    festival drum beat on D3 and the paddles' splash dipping in), the hull
    creaking with each pull and water lapping. Wrapped hits, circular filters."""
    n = int(round(BOAT_SECONDS * SR))
    pulls = _loop_pulses(n, BOAT_STROKES, 0.3, offset=-0.15)
    lap = fft_band(noise(rng, n), 120.0, 1200.0) * (0.6 + 0.4 * pulls)
    creak = _loop_creak(rng, n, 20.0 + 12.0 * pulls, HULL_MODES, 0.3 + 0.7 * pulls)
    out = 0.35 * _norm(lap) + 0.35 * creak
    gap = BOAT_SECONDS / BOAT_STROKES
    for i in range(BOAT_STROKES):
        drum = _norm(taiko(rng, pitch(BOAT_DRUM), 0.4, 0.09, slap=0.6))
        place(drum, _slap(rng, 0.04, 1200.0, 4500.0, 0.008), 0.0, 0.5)
        _place_wrapped(out, _end_fade(_norm(drum), 0.05), i * gap, 0.75 if i % 2 == 0 else 0.55)
        t = times(0.25)
        dip = fft_band(noise(rng, len(t)), 600.0, 5000.0) * attack_decay(t, 0.02, 0.06)
        _place_wrapped(out, _end_fade(_norm(dip), 0.05), i * gap + 0.08, 0.45)
    for _ in range(10):
        _place_wrapped(out, _bubble(rng.uniform(800, 2000), 0.05, 1.6, 0.01), rng.uniform(0, BOAT_SECONDS),
                       rng.uniform(0.08, 0.2))
    return _loop_start(out)


def golf_fu_boat_land(rng: np.random.Generator) -> np.ndarray:
    """A ball landing on a dragon boat's deck: a knock on the deck planks at
    once, the hull booming hollow under it and a little lap of water."""
    out = silence(0.5)
    place(out, _strike(rng, 900.0, 4500.0, 0.007), 0.0, 0.8)
    place(out, _norm(_plank_knock(rng, 0.4)), 0.0, 1.0)
    place(out, _norm(_hollow_knock(rng, HULL_MODES, 0.5, 0.4)), 0.0, 0.6)
    t = times(0.35)
    lap = fft_band(noise(rng, len(t)), 200.0, 2000.0) * attack_decay(t, 0.06, 0.08)
    place(out, _end_fade(_norm(lap), 0.05), 0.04, 0.3)
    return _end_fade(out, 0.05)


def _blown_horn(rng: np.random.Generator, freq: float, duration: float, scoop: float) -> np.ndarray:
    """A blown horn (conch or ox-horn): a reedy harmonic tone whose upper
    harmonics open up as the breath swells (brassy when loud, mellow when
    soft), sliding up into the note, wavering a little and sagging flat as the
    breath runs out, with breath noise around it. Peak 1."""
    t = times(duration)
    breath = swell(t, 0.12, 1.5, 10.0) * np.clip((duration - t) / 0.35, 0.0, 1.0) ** 1.5
    slide = scoop + (1 - scoop) * (1 - np.exp(-t / 0.06))
    sag = 1 - 0.012 * np.clip((t - (duration - 0.4)) / 0.4, 0.0, 1.0) ** 2
    waver = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.3) / 0.3, 0.0, 1.0)
    f = freq * slide * sag * waver * (1 + 0.0015 * fft_band(noise(rng, len(t)), high=8.0) * 40)
    phase = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros_like(t)
    for h in range(1, 15):
        bright = breath ** (1 + 0.35 * (h - 1))  # higher harmonics only when blown hard
        amp = (1.0 if h <= 2 else 2.4 / h) * (0.55 if h % 2 == 0 else 1.0)  # a hollow, conch-like tilt
        out += amp * bright * np.sin(h * phase)
    hiss = fft_band(noise(rng, len(t)), freq * 3, freq * 12) * breath * 0.08
    return _norm(fft_band(out + hiss, 120.0, 4500.0))


def golf_fu_boat_horn(rng: np.random.Generator) -> np.ndarray:
    """The dragon boat's departure horn, 1.5 s before it leaves its dock: one
    long festival conch blast on A3 (with a quieter twin a touch sharp, for a
    second horn-blower), sliding up into the note and swelling, over a festival
    drum hit on D3 at once and a second as the blast peaks."""
    d = BOAT_HORN_SECONDS
    out = silence(d)
    horn = _blown_horn(rng, pitch(BOAT_HORN_NOTE), d - 0.03, BOAT_HORN_SCOOP)
    twin = _blown_horn(rng, pitch(BOAT_HORN_NOTE) * 1.004, d - 0.06, BOAT_HORN_SCOOP)
    place(out, horn, 0.02, 1.0)
    place(out, twin, 0.05, 0.45)
    for at, gain in ((0.0, 0.85), (0.42, 0.45)):
        drum = _norm(taiko(rng, pitch(BOAT_DRUM), 0.5, 0.12, slap=0.6))
        place(drum, _slap(rng, 0.04, 1200.0, 4500.0, 0.008), 0.0, 0.4)
        place(out, _end_fade(_norm(drum), 0.05), at, gain)
    out = saturate(out, 1.4)
    return reverb(_end_fade(out, 0.1), rng, length=0.9, time_constant=0.25, wet=0.22, brightness=4500.0)


def _river_bell(rng: np.random.Generator) -> np.ndarray:
    """The river bell: a small bronze hand bell on G5, struck."""
    out = _ping(pitch(RIVER_BELL_NOTE), RING_BELL_MODES, 1.0, 0.3)
    place(out, _norm(click(rng, 0.003, 2500.0, 9000.0)), 0.0, 0.3)
    return _end_fade(_norm(out), 0.1)


def golf_fu_tide_rise(rng: np.random.Generator) -> np.ndarray:
    """The tide coming in (its 2 s flooding): two strokes of the river bell
    (at 0 and 0.55 s) over water creeping in and swelling to a rushing wash
    by 2 s, with bubbles and slaps on the banks; settling by 2.4 s."""
    d = TIDE_SECONDS + 0.4
    out = silence(d)
    place(out, _river_bell(rng), 0.0, 0.8)
    place(out, _river_bell(rng), RIVER_BELL_GAP, 0.7)
    t = times(d)
    n = len(t)
    rise = np.clip(t / TIDE_SECONDS, 0, 1) ** 1.6 * (0.5 + 0.5 * np.cos(np.pi * np.clip((t - TIDE_SECONDS) / 0.4, 0, 1)))
    rush = svf_bandpass(noise(rng, n), 300.0 + 1500.0 * np.clip(t / TIDE_SECONDS, 0, 1), 0.9)
    wash = fft_band(noise(rng, n), 900.0, 5000.0) * _rough(rng, n, 18.0)
    body = (_norm(rush) + 0.4 * _norm(wash)) * (0.08 + 0.92 * rise)
    place(out, _norm(body), 0.0, 0.8)
    _sprinkle(rng, out, 0.6, TIDE_SECONDS, 14, lambda: _bubble(rng.uniform(500, 1600), 0.06, 1.5, 0.014), 0.3, 3.0)
    return _end_fade(out, 0.08)


def golf_fu_tide_drain(rng: np.random.Generator) -> np.ndarray:
    """The tide draining away (its 2 s): the wash pulling back, its band
    falling, a sucking gurgle of bubbles getting lower, and a last few
    drips on the mud by 2 s."""
    d = TIDE_SECONDS
    out = silence(d)
    t = times(d)
    n = len(t)
    ebb = svf_bandpass(noise(rng, n), sweep(1600.0, 250.0, n), 1.0) * _rough(rng, n, 14.0)
    env = np.clip(t / 0.05, 0, 1) * (1 - np.clip(t / (d * 0.9), 0, 1)) ** 0.7
    place(out, _norm(ebb * env), 0.0, 0.8)
    place(out, _strike(rng, 600.0, 3000.0, 0.02), 0.0, 0.35)
    at = 0.1
    while at < d * 0.85:
        f = 900.0 - 500.0 * at / d
        place(out, _bubble(f * rng.uniform(0.85, 1.15), 0.07, 1.4, 0.018), at, rng.uniform(0.25, 0.5))
        at += rng.uniform(0.05, 0.12)
    for at in (1.55, 1.7, 1.82):
        place(out, _bubble(rng.uniform(1400, 2200), 0.05, 1.7, 0.01), at, 0.2)
    return _end_fade(out, 0.05)


def _peg_chime(rng: np.random.Generator, note: str) -> np.ndarray:
    """A ball pinging off a pachinko peg: a wind-chime note with a hard tick."""
    out = _norm(vx.chime(pitch(note), 0.35, 0.09))
    place(out, _norm(click(rng, 0.003, 2500.0, 9000.0)), 0.0, 0.6)
    return _end_fade(_norm(out), 0.05)


def _golf_fu_pachinko_peg(rng: np.random.Generator, take: int) -> np.ndarray:
    """A ball (or a fighter) hitting one pachinko peg: one wind-chime note,
    PACHINKO_NOTES[take], with a hard tick at once."""
    return _peg_chime(rng, PACHINKO_NOTES[take])


def golf_fu_pachinko_peg_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 0)


def golf_fu_pachinko_peg_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 1)


def golf_fu_pachinko_peg_3(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 2)


def golf_fu_pachinko_peg_4(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 3)


def golf_fu_pachinko_peg_5(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 4)


def golf_fu_pachinko_peg_6(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 5)


def golf_fu_pachinko_peg_7(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_peg(rng, 6)


def golf_fu_pachinko_cascade(rng: np.random.Generator) -> np.ndarray:
    """A ball rattling down the pachinko board: peg chimes (D minor
    pentatonic, D6-F7) pinging faster as it speeds down, first at once, over
    a light rolling rattle; 1.5 s."""
    d = PACHINKO_SECONDS
    out = silence(d)
    at = 0.0
    gap = 0.14
    while at < d - 0.3:
        note = PACHINKO_NOTES[int(rng.integers(len(PACHINKO_NOTES)))]
        place(out, _peg_chime(rng, note), at, rng.uniform(0.6, 1.0) if at > 0 else 1.0)
        at += gap * rng.uniform(0.7, 1.3)
        gap = max(0.06, gap * 0.93)
    t = times(d - 0.2)
    n = len(t)
    roll = fft_band(noise(rng, n), 800.0, 4000.0) * _rough(rng, n, 200.0) * np.clip(t / 0.1, 0, 1)
    place(out, _end_fade(_norm(roll), 0.15), 0.0, 0.18)
    return _end_fade(out, 0.1)


def _golf_fu_pachinko_slot(rng: np.random.Generator, take: int) -> np.ndarray:
    """A ball dropping into a pachinko slot: a hollow wooden 'thunk' at once
    and a quick knock off the slot's divider."""
    out = silence(0.4)
    place(out, _strike(rng, 800.0, 4000.0, 0.008), 0.0, 0.7)
    place(out, _norm(_hollow_knock(rng, BAMBOO_MODES, 0.55 + 0.05 * take, 0.35)), 0.0, 1.0)
    place(out, _norm(wood_tok(1300.0 + 200 * take, 0.06, 0.006)), 0.06 + 0.02 * take, 0.35)
    return saturate(_end_fade(out, 0.04), 1.6)


def golf_fu_pachinko_slot_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_slot(rng, 0)


def golf_fu_pachinko_slot_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_pachinko_slot(rng, 1)


def golf_fu_tile_crack(rng: np.random.Generator) -> np.ndarray:
    """A dragon's back tile starting to crumble (its 0.6 s warning): a stone
    crack at once, then smaller cracks coming faster over an ember hiss and
    a grinding shake, up to 0.6 s when it falls (golf_fu_tile_crumble)."""
    d = TILE_CRUMBLE_SECONDS
    out = silence(d)
    place(out, _norm(stone_crack(rng, 0.5)), 0.0, 1.0)
    place(out, _strike(rng, 1000.0, 5000.0, 0.006), 0.0, 0.6)
    at, gap = 0.08, 0.12
    while at < d - 0.03:
        place(out, _end_fade(_norm(stone_crack(rng, 0.1)), 0.01), at, 0.3 + 0.4 * at / d)
        at += gap * rng.uniform(0.7, 1.2)
        gap = max(0.025, gap * 0.8)
    t = times(d)
    n = len(t)
    shake = _resonate(fft_band(noise(rng, n), 150.0, 2500.0) * _rough(rng, n, 40.0), BASALT_MODES, 0.2)
    hiss = fft_band(noise(rng, n), 2500.0, 8000.0) * _rough(rng, n, 200.0)
    place(out, _norm((_norm(shake) + 0.35 * _norm(hiss)) * (t / d) ** 1.2), 0.0, 0.5)
    return _end_fade(out, 0.02)


def golf_fu_tile_crumble(rng: np.random.Generator) -> np.ndarray:
    """A dragon's back tile falling away: a basalt break at once, a rubble
    rumble and chunks clattering away into the void (darker and farther),
    and the lava below hissing."""
    d = 1.1
    out = silence(d)
    place(out, _strike(rng, 900.0, 5000.0, 0.012), 0.0, 1.0)
    place(out, _norm(stone_crack(rng, 1.0)), 0.0, 0.8)
    place(out, _norm(body_thump(150.0, 50.0, 0.5, 0.1)), 0.0, 0.8)
    t = times(d)
    n = len(t)
    rubble = silence(d)
    at = 0.01
    while at < d * 0.7:
        place(rubble, _end_fade(_norm(stone_crack(rng, rng.uniform(0.2, 0.8))), 0.01), at, rng.uniform(0.3, 1.0))
        at += rng.uniform(0.02, 0.06)
    falling = fft_band(rubble, high=6000.0) * np.exp(-t / 0.35)
    falling = fft_band(falling, high=2500.0) + fft_band(falling, low=2500.0) * np.exp(-t / 0.15)
    place(out, _norm(falling), 0.0, 0.55)
    hiss = fft_band(noise(rng, n), 2000.0, 7000.0) * _rough(rng, n, 150.0) * attack_decay(t, 0.1, 0.3)
    place(out, _norm(hiss), 0.0, 0.2)
    return saturate(_end_fade(out, 0.1), 1.3)


def golf_fu_tile_regrow(rng: np.random.Generator) -> np.ndarray:
    """A gone tile rising back (its 0.5 s Telegraph): a low glowing rumble
    rising with an ember-warm chime run (D5, F5, A5), settling at 0.5 s with
    a stone 'clunk' and D6."""
    d = TILE_REGROW_SECONDS
    out = silence(d + 0.45)
    t = times(d)
    n = len(t)
    rise = svf_bandpass(noise(rng, n), sweep(200.0, 1400.0, n), 1.2) * (t / d) ** 1.3
    place(out, _norm(rise), 0.0, 0.45)
    for i, nm in enumerate(TILE_REGROW_NOTES[:-1]):
        place(out, _end_fade(_norm(_chime(pitch(nm), 0.3, 0.1))), 0.05 + i * 0.13, 0.3 + 0.1 * i)
    exc = silence(0.3)
    place(exc, _norm(click(rng, 0.005, 300.0, 4000.0)), 0.0, 1.0)
    place(out, _norm(_resonate(exc, BASALT_MODES, 0.3)), d, 0.8)
    place(out, _end_fade(_norm(_chime(pitch(TILE_REGROW_NOTES[-1]), 0.4, 0.14))), d, 0.55)
    return _end_fade(out, 0.06)


def _golf_fu_seesaw_creak(rng: np.random.Generator, take: int) -> np.ndarray:
    """The see-saw bridge's pivot creaking as it tilts: a long stick-slip
    groan through the bridge's big timbers."""
    rate_from, rate_to, d = SEESAW_CREAK_TAKES[take]
    out = silence(d + 0.05)
    place(out, _nian_creak(rng, d, rate_from, rate_to, SEESAW_MODES, jitter=0.3), 0.0, 1.0)
    loud = np.flatnonzero(np.abs(out) > 0.03 * np.max(np.abs(out)))
    return _end_fade(out[loud[0]:loud[-1] + int(0.02 * SR)], 0.04)  # no dead air either side


def golf_fu_seesaw_creak_1(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_seesaw_creak(rng, 0)


def golf_fu_seesaw_creak_2(rng: np.random.Generator) -> np.ndarray:
    return _golf_fu_seesaw_creak(rng, 1)


def golf_fu_seesaw_thump(rng: np.random.Generator) -> np.ndarray:
    """A see-saw end touching down: a heavy timber thump at once, the bridge
    booming and a puff of dust."""
    out = silence(0.6)
    place(out, _strike(rng, 800.0, 4000.0, 0.01), 0.0, 0.8)
    place(out, _norm(_hollow_knock(rng, SEESAW_MODES, 0.9, 0.5)), 0.0, 1.0)
    place(out, _norm(body_thump(130.0, 50.0, 0.4, 0.08)), 0.0, 0.7)
    place(out, _puff(rng, 0.4, 2500.0, 0.02), 0.01, 0.35)
    return saturate(_end_fade(out, 0.06), 1.3)


def golf_fu_front_runner_on(rng: np.random.Generator) -> np.ndarray:
    """A fighter becomes the Front-runner: a low festival drum BONG (D2) with
    a hard rim slap at once, and a red paper lantern popping up over its
    head ('fwup' and a little D6-A6 bob)."""
    out = silence(1.0)
    place(out, _norm(taiko(rng, pitch(FRONT_RUNNER_BONG), 1.0, 0.3, slap=0.4)), 0.0, 1.0)
    t = times(1.0)
    f = pitch(FRONT_RUNNER_BONG)
    shell = osc(2 * f, len(t)) * decay(t, 0.4) + 0.7 * osc(4 * f, len(t)) * decay(t, 0.3) \
        + 0.3 * osc(6 * f, len(t)) * decay(t, 0.15)  # D3, D4, A4: carries without a subwoofer
    place(out, _norm(shell * np.clip(t / 0.002, 0, 1)), 0.0, 0.75)
    place(out, _strike(rng, 1000.0, 4500.0, 0.01), 0.0, 1.1)
    place(out, _paper_whoosh(rng, 0.18, True), 0.08, 0.45)
    place(out, _end_fade(_spring(0.3, [(0.0, pitch("D6")), (0.1, pitch("A6")), (0.3, pitch("A6"))],
                                 wobble=9.0, depth=0.03, harmonics=0.3), 0.05), 0.12, 0.3)
    return reverb(_end_fade(out, 0.15), rng, length=0.8, time_constant=0.2, wet=0.15, brightness=4000.0)


def golf_fu_front_runner_off(rng: np.random.Generator) -> np.ndarray:
    """The Front-runner's lantern blowing out: a quick 'fff' of breath and a
    puff of smoke, then a soft wind-chime falling A6, G6, D6, C6, A5."""
    out = silence(1.1)
    t = times(0.18)
    blow = fft_band(noise(rng, len(t)), 1500.0, 7000.0) * attack_decay(t, 0.006, 0.05)
    place(out, _end_fade(_norm(blow), 0.03), 0.0, 0.8)
    place(out, _puff(rng, 0.35, 1800.0, 0.02), 0.02, 0.6)
    at = 0.08
    for nm in FRONT_RUNNER_CHIMES:
        place(out, _end_fade(_norm(vx.chime(pitch(nm), 0.6, 0.2)), 0.05), at, 0.45)
        at += rng.uniform(0.07, 0.1)
    return reverb(_end_fade(out, 0.15), rng, length=0.8, time_constant=0.2, wet=0.2, brightness=5000.0)


def golf_fu_hedge_brush(rng: np.random.Generator) -> np.ndarray:
    """A fighter or ball brushing a hedge: a leafy rustle at once (crisp
    2-8 kHz grains), a couple of twigs snapping, settling quickly."""
    d = 0.35
    out = silence(d)
    t = times(d)
    n = len(t)
    leaves = fft_band(noise(rng, n), 1500.0, 8000.0) * _rough(rng, n, 500.0) * attack_decay(t, 0.003, 0.09)
    place(out, _norm(leaves), 0.0, 1.0)
    place(out, _norm(fft_band(noise(rng, n), 300.0, 1500.0) * attack_decay(t, 0.005, 0.05)), 0.0, 0.3)
    place(out, _strike(rng, 1500.0, 7000.0, 0.004), 0.0, 1.2)  # the first twig, at once
    for at in (0.04, 0.09):
        place(out, _norm(wood_tok(rng.uniform(2200, 3200), 0.03, 0.003)), at + rng.uniform(0, 0.02), 0.35)
    return _end_fade(out, 0.04)


GOLF_FU_EFFECTS: dict[str, tuple[Callable[[np.random.Generator], np.ndarray], float]] = {
    "golf_fu_dunk_ball": (golf_fu_dunk_ball, 0.1),
    "golf_fu_pond_ringout": (golf_fu_pond_ringout, 0.2),
    "golf_fu_dunk_void": (golf_fu_dunk_void, 0.1),
    "golf_fu_dunk_return": (golf_fu_dunk_return, 0.1),
    "golf_fu_taiko_1": (golf_fu_taiko_1, 0.15),
    "golf_fu_taiko_2": (golf_fu_taiko_2, 0.15),
    "golf_fu_taiko_3": (golf_fu_taiko_3, 0.15),
    "golf_fu_jong_clack_1": (golf_fu_jong_clack_1, 0.04),
    "golf_fu_jong_clack_2": (golf_fu_jong_clack_2, 0.04),
    "golf_fu_jong_clack_3": (golf_fu_jong_clack_3, 0.04),
    "golf_fu_jong_strike": (golf_fu_jong_strike, 0.06),
    "golf_fu_jong_whirr": (golf_fu_jong_whirr, 0.0),  # loop: no fades, seamless by construction
    "golf_fu_jong_reversal": (golf_fu_jong_reversal, 0.1),
    "golf_fu_wheel_turn": (golf_fu_wheel_turn, 0.0),  # loop
    "golf_fu_wheel_slap": (golf_fu_wheel_slap, 0.05),
    "golf_fu_wheel_strike": (golf_fu_wheel_strike, 0.08),
    "golf_fu_stream": (golf_fu_stream, 0.0),  # loop
    "golf_fu_mouth_close": (golf_fu_mouth_close, 0.08),
    "golf_fu_mouth_open": (golf_fu_mouth_open, 0.08),
    "golf_fu_mouth_swallow": (golf_fu_mouth_swallow, 0.15),
    "golf_fu_mouth_spit": (golf_fu_mouth_spit, 0.1),
    "golf_fu_plank_creak_1": (golf_fu_plank_creak_1, 0.05),
    "golf_fu_plank_creak_2": (golf_fu_plank_creak_2, 0.05),
    "golf_fu_plank_creak_3": (golf_fu_plank_creak_3, 0.05),
    "golf_fu_plank_roll": (golf_fu_plank_roll, 0.0),  # loop
    "golf_fu_jong_cadence": (golf_fu_jong_cadence, 0.3),
    "golf_fu_jong_dong": (golf_fu_jong_dong, 0.3),
    "golf_fu_wind_inhale": (golf_fu_wind_inhale, 0.05),
    "golf_fu_wind_gust": (golf_fu_wind_gust, 0.2),
    "golf_fu_wind_breeze": (golf_fu_wind_breeze, 0.0),  # loop
    "golf_fu_kicker_roll": (golf_fu_kicker_roll, 0.05),
    "golf_fu_kicker_launch": (golf_fu_kicker_launch, 0.1),
    "golf_fu_kicker_rollback": (golf_fu_kicker_rollback, 0.08),
    "golf_fu_kicker_clunk": (golf_fu_kicker_clunk, 0.05),
    "golf_fu_balustrade_knock": (golf_fu_balustrade_knock, 0.05),
    "golf_fu_rocket_boost": (golf_fu_rocket_boost, 0.1),
    "golf_fu_rocket_armed": (golf_fu_rocket_armed, 0.0),  # loop
    "golf_fu_gong_wall_1": (golf_fu_gong_wall_1, 0.08),
    "golf_fu_gong_wall_2": (golf_fu_gong_wall_2, 0.08),
    "golf_fu_gong_wall_3": (golf_fu_gong_wall_3, 0.08),
    "golf_fu_gong_wall_4": (golf_fu_gong_wall_4, 0.08),
    "golf_fu_gong_wall_5": (golf_fu_gong_wall_5, 0.08),
    "golf_fu_gate_gong": (golf_fu_gate_gong, 0.3),
    "golf_fu_gate_open": (golf_fu_gate_open, 0.1),
    "golf_fu_gate_ding": (golf_fu_gate_ding, 0.1),
    "golf_fu_gate_shudder": (golf_fu_gate_shudder, 0.02),
    "golf_fu_gate_slam": (golf_fu_gate_slam, 0.1),
    "golf_fu_teleport_in": (golf_fu_teleport_in, 0.05),
    "golf_fu_teleport_out": (golf_fu_teleport_out, 0.05),
    "golf_fu_lacquer_glide": (golf_fu_lacquer_glide, 0.0),  # loop
    "golf_fu_rice_squelch": (golf_fu_rice_squelch, 0.05),
    "golf_fu_magnet_jade_hum": (golf_fu_magnet_jade_hum, 0.0),  # loop
    "golf_fu_magnet_jade_snap": (golf_fu_magnet_jade_snap, 0.08),
    "golf_fu_cup_track": (golf_fu_cup_track, 0.0),  # loop
    "golf_fu_abacus_clack_1": (golf_fu_abacus_clack_1, 0.06),
    "golf_fu_abacus_clack_2": (golf_fu_abacus_clack_2, 0.06),
    "golf_fu_abacus_clack_3": (golf_fu_abacus_clack_3, 0.06),
    "golf_fu_bell_boom": (golf_fu_bell_boom, 0.6),
    "golf_fu_bell_rattle": (golf_fu_bell_rattle, 0.08),
    "golf_fu_carry_pickup": (golf_fu_carry_pickup, 0.05),
    "golf_fu_carry_drop": (golf_fu_carry_drop, 0.06),
    "golf_fu_court_turn": (golf_fu_court_turn, 0.0),  # loop
    "golf_fu_court_ratchet": (golf_fu_court_ratchet, 0.02),
    "golf_fu_court_door": (golf_fu_court_door, 0.1),
    "golf_fu_boat_paddle": (golf_fu_boat_paddle, 0.0),  # loop
    "golf_fu_boat_land": (golf_fu_boat_land, 0.06),
    "golf_fu_boat_horn": (golf_fu_boat_horn, 0.12),
    "golf_fu_tide_rise": (golf_fu_tide_rise, 0.15),
    "golf_fu_tide_drain": (golf_fu_tide_drain, 0.1),
    "golf_fu_pachinko_cascade": (golf_fu_pachinko_cascade, 0.12),
    "golf_fu_pachinko_peg_1": (golf_fu_pachinko_peg_1, 0.05),
    "golf_fu_pachinko_peg_2": (golf_fu_pachinko_peg_2, 0.05),
    "golf_fu_pachinko_peg_3": (golf_fu_pachinko_peg_3, 0.05),
    "golf_fu_pachinko_peg_4": (golf_fu_pachinko_peg_4, 0.05),
    "golf_fu_pachinko_peg_5": (golf_fu_pachinko_peg_5, 0.05),
    "golf_fu_pachinko_peg_6": (golf_fu_pachinko_peg_6, 0.05),
    "golf_fu_pachinko_peg_7": (golf_fu_pachinko_peg_7, 0.05),
    "golf_fu_pachinko_slot_1": (golf_fu_pachinko_slot_1, 0.05),
    "golf_fu_pachinko_slot_2": (golf_fu_pachinko_slot_2, 0.05),
    "golf_fu_tile_crack": (golf_fu_tile_crack, 0.02),
    "golf_fu_tile_crumble": (golf_fu_tile_crumble, 0.12),
    "golf_fu_tile_regrow": (golf_fu_tile_regrow, 0.08),
    "golf_fu_seesaw_creak_1": (golf_fu_seesaw_creak_1, 0.06),
    "golf_fu_seesaw_creak_2": (golf_fu_seesaw_creak_2, 0.06),
    "golf_fu_seesaw_thump": (golf_fu_seesaw_thump, 0.08),
    "golf_fu_front_runner_on": (golf_fu_front_runner_on, 0.15),
    "golf_fu_front_runner_off": (golf_fu_front_runner_off, 0.15),
    "golf_fu_hedge_brush": (golf_fu_hedge_brush, 0.04),
}
GOLF_FU_LOOPS = {"golf_fu_jong_whirr", "golf_fu_wheel_turn", "golf_fu_stream", "golf_fu_plank_roll",
                 "golf_fu_wind_breeze",
                 "golf_fu_rocket_armed", "golf_fu_lacquer_glide", "golf_fu_magnet_jade_hum", "golf_fu_cup_track",
                 "golf_fu_court_turn", "golf_fu_boat_paddle"}


# --- The Hot Bao Twist (docs/twist-hot-bao.md) --------------------------------------
# A steaming, angry bao bun drops onto a Fighter; any strike its holder lands passes it
# on; when its fuse runs out it goes off with a comic POMF and the holder is Stunned.
# The gameplay cues are mono (3D at the holder); twist_bao is the stinger. Every
# whistle sits on D minor pentatonic notes. Funny, never explosive: no cracks, no booms.

BAO_WARN_SECONDS = 1.0        # Rules.BAO_WARN: bao_drop's plop lands this far in
BAO_ARC_SECONDS = 0.22        # bao_pass: the "boop" as the bun lands from its 0.25 s arc
BAO_HISS_SECONDS = 2.0        # bao_hiss loop; every rate in it is a whole number of cycles in this
BAO_KETTLE = "D6"             # bao_hiss's whistle at pitch_scale 1; the client glides it up to A6
BAO_PANIC_SECONDS = 1.0       # bao_hiss_panic loop (layered on in the last Rules.BAO_PANIC s)
BAO_PANIC_KETTLE = "A6"       # where bao_hiss's whistle ends up, so the two layers agree
BAO_PANIC_WARBLE_HZ = 10.0    # the frantic warble of the panic whistle
BAO_PANIC_WARBLE = 0.035      # its depth (a fraction of the pitch)
BAO_LID_RATTLES = 9           # steamer-lid clacks in one panic loop
BAO_DIZZY_SECONDS = 1.5       # bao_dizzy loop: one Rules.BAO_STUN
BAO_DIZZY_FIGURE = ("D6", "F6", "A6", "G6", "F6", "C6")  # the woozy flute circle, one loop
BAO_DIZZY_TWEETS = ("D7", "A7", "F7", "D7")  # little birds circling over the head
BAO_STINGER_CALL = [(0.0, "D5"), (0.12, "D5"), (0.16, "F5"), (0.26, "F5"), (0.30, "G5"),
                    (0.40, "G5"), (0.45, "A5"), (0.72, "A5")]  # twist_bao's kettle climbing the call
BAO_STINGER_WHISTLE = 0.32    # the kettle's level in twist_bao: it carries the stinger's loudness
BAO_STINGER_LID = 0.8         # the lid clatter's level in twist_bao
BAO_LID_DRIVE = 3.0           # saturation on the lid clatter
BAO_STINGER_BUN = 0.45        # the bun's boing in twist_bao
FIRECRACKER_STINGER_DRIVE = 1.6  # rounds twist_firecrackers' peaky pops so it sits with the other Twist stingers


def _loop_freq(freq: float, seconds: float) -> float:
    """The nearest frequency with a whole number of cycles in a loop of `seconds`."""
    return round(freq * seconds) / seconds


def _loop_wobble(rng: np.random.Generator, n: int, rate: float) -> np.ndarray:
    """Smooth zero-mean random wobble (std 1) under `rate` Hz, circular, so it loops
    seamlessly and leaves a frequency it modulates on its loop grid."""
    g = fft_band(noise(rng, n), high=rate, slope=2.0)
    g -= g.mean()
    return g / (np.std(g) + 1e-12)


def _loop_reverb(x: np.ndarray, rng: np.random.Generator, length: float, tc: float, wet: float,
                 brightness: float = 5000.0) -> np.ndarray:
    """reverb(), but the tail wraps round to the start, so a loop stays seamless."""
    t = times(length)
    ir = fft_band(noise(rng, len(t)), high=brightness) * decay(t, tc)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    return x + wet * np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, len(x)), len(x))


def _kettle(freq: np.ndarray | float, n: int, rng: np.random.Generator, centre: float,
            breath: float = 0.35) -> np.ndarray:
    """A kettle whistle: a near-pure tone (a touch of 2nd harmonic) inside a breathy
    band of steam noise round `centre` Hz. Seamless if `freq` loops seamlessly."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    tone = osc(f, n) + 0.14 * osc(2 * f, n)
    air = fft_band(noise(rng, n), centre * 0.8, centre * 1.25, slope=4.0)
    return tone + breath * air / (np.std(air) * 3 + 1e-12)


def _steam(rng: np.random.Generator, n: int, low: float = 2500.0, high: float = 9000.0) -> np.ndarray:
    """Steam hiss: bright band-passed noise (circular, so it loops), std 1."""
    s = fft_band(noise(rng, n), low, high)
    return s / (np.std(s) + 1e-12)


def _bamboo_clack(rng: np.random.Generator, freq: float, tc: float = 0.008) -> np.ndarray:
    """The bamboo steamer lid knocking on its basket: a light, hollow tok with a
    dry click, peak 1."""
    out = wood_tok(freq, 0.07, tc) + 0.5 * wood_tok(freq * 0.53, 0.07, tc * 1.6)
    place(out, click(rng, 0.003, 1500, 8000), 0.0, 0.4)
    return _end_fade(_norm(out))


def _dough_plop(rng: np.random.Generator) -> np.ndarray:
    """The bun landing: a soft doughy plop (a round low thump, a wet squish whose
    'vowel' falls) with a little squash 'boing', peak 1."""
    out = silence(0.32)
    place(out, _norm(body_thump(240.0, 95.0, 0.25, 0.045)), 0.0, 1.0)
    place(out, _squelch(rng, 0.12, 950.0, 380.0, q=4.0, grit=70.0), 0.0, 0.55)
    place(out, _slap(rng, 0.03, 300.0, 2500.0, 0.007), 0.0, 0.3)
    place(out, _spring(0.24, [(0.0, pitch("D5")), (0.24, pitch("A4"))], wobble=15.0, depth=0.06,
                       harmonics=0.3), 0.025, 0.22)
    return _end_fade(_norm(out), 0.02)


def bao_drop(rng: np.random.Generator) -> np.ndarray:
    """The Hot Bao's warning: the bun falls from the sky with a slide whistle sinking
    from D7 to D5 (slow at first, then plunging, a tumbling wobble, a rush of air
    growing as it nears) and lands on its holder's head at 1.0 s (BAO_WARN) with a
    soft doughy plop and a little boing."""
    total = BAO_WARN_SECONDS + 0.32
    out = silence(total)
    fall = BAO_WARN_SECONDS - 0.03
    tf = times(fall)
    x = tf / fall
    f = pitch("D7") * (pitch("D5") / pitch("D7")) ** (x ** 1.35)
    f *= 1 + 0.012 * np.sin(2 * np.pi * 7.0 * tf)
    tone = osc(f, len(tf)) + 0.15 * osc(2 * f, len(tf)) + 0.04 * osc(3 * f, len(tf))
    breath = fft_band(noise(rng, len(tf)), 1500, 6000) * 0.06
    env = np.clip(tf / 0.05, 0, 1) * (0.55 + 0.45 * x) * np.clip((fall - tf) / 0.012, 0, 1)
    place(out, (tone + breath) * env, 0.0, 0.42)
    rush = fft_band(noise(rng, len(tf)), 500, 3500) * x ** 3 * np.clip((fall - tf) / 0.02, 0, 1)
    place(out, _norm(rush), 0.0, 0.12)
    place(out, _dough_plop(rng), BAO_WARN_SECONDS, 1.0)
    return out


def bao_hiss(rng: np.random.Generator) -> np.ndarray:
    """The bun's fuse, a seamless 2 s loop: steam hissing out of the bun (bright
    noise with a slow surge and fast turbulence, a breathy lower roar) and a kettle
    whistle on D6 that breathes and flutters a little, over a doughy simmer of
    bubbles. The client glides its pitch up (to A6 at the blast) and raises it."""
    n = len(times(BAO_HISS_SECONDS))
    t = np.arange(n) / SR
    surge = 1 + 0.25 * np.sin(2 * np.pi * 0.5 * t) + 0.12 * np.sin(2 * np.pi * 1.5 * t + 1.0)
    turbulence = 0.75 + 0.25 * np.clip(_loop_wobble(rng, n, 40.0) / 2.5, -1, 1)
    hiss = _steam(rng, n) * surge * turbulence
    roar = _steam(rng, n, 500.0, 2000.0) * surge
    f0 = _loop_freq(pitch(BAO_KETTLE), BAO_HISS_SECONDS)
    f = f0 * (1 + 0.003 * _loop_wobble(rng, n, 5.0))
    kettle = _kettle(f, n, rng, f0) * (1 + 0.12 * np.sin(2 * np.pi * 1.0 * t + 0.4))
    simmer = np.zeros(n)
    for i in range(10):  # the bun's filling burbling under the steam
        bub = _bubble(float(rng.uniform(380.0, 900.0)), 0.04, 1.6, 0.01)
        _place_wrapped(simmer, bub, (i + rng.uniform(-0.3, 0.3)) * BAO_HISS_SECONDS / 10, rng.uniform(0.5, 1.0))
    out = 0.12 * hiss + 0.06 * roar + 0.5 * kettle / np.max(np.abs(kettle)) + 0.12 * simmer
    return _zero_start(_loop_start(out))


def bao_hiss_panic(rng: np.random.Generator) -> np.ndarray:
    """The last BAO_PANIC seconds, a seamless 1 s loop layered over bao_hiss: the
    kettle screaming on A6 (where bao_hiss's whistle has climbed to) with a frantic
    10 Hz warble, steam spitting in bursts and the steamer lid rattling."""
    n = len(times(BAO_PANIC_SECONDS))
    t = np.arange(n) / SR
    f0 = _loop_freq(pitch(BAO_PANIC_KETTLE), BAO_PANIC_SECONDS)
    f = f0 * (1 + BAO_PANIC_WARBLE * np.sin(2 * np.pi * BAO_PANIC_WARBLE_HZ * t))
    kettle = _kettle(f, n, rng, f0, breath=0.5) + 0.06 * osc(3 * f, n)
    kettle *= 0.8 + 0.2 * np.sin(2 * np.pi * BAO_PANIC_WARBLE_HZ * t + 1.3)
    spit = _steam(rng, n, 3000.0, 10000.0) * (0.3 + 0.7 * np.sin(np.pi * 4.0 * t) ** 4)
    lid = np.zeros(n)
    for i in range(BAO_LID_RATTLES):
        at = (i + rng.uniform(-0.25, 0.25)) * BAO_PANIC_SECONDS / BAO_LID_RATTLES
        _place_wrapped(lid, _bamboo_clack(rng, float(rng.uniform(1600.0, 2400.0)), 0.006), at,
                       rng.uniform(0.5, 1.0))
    out = 0.5 * kettle / np.max(np.abs(kettle)) + 0.12 * spit + 0.35 * lid
    return _zero_start(_loop_start(out))


def bao_pass(rng: np.random.Generator) -> np.ndarray:
    """The bun tagged on: a comic hand-off 'thwip' (a quick whistle flicking up from
    about 700 Hz to 2.6 kHz in a little swish) as it leaves, then a squishy 'boop'
    on D5 (swooping down into the note) with a light slap as it lands on the new
    holder at 0.22 s."""
    total = BAO_ARC_SECONDS + 0.2
    out = silence(total)
    tw = times(0.12)
    flick = osc(sweep(700.0, 2600.0, len(tw)), len(tw)) * swell(tw, 0.05, 1.5, 0.025)
    place(out, _end_fade(flick), 0.0, 0.35)
    place(out, _swish(rng, 0.14, 1200.0, 5000.0, q=2.5, peak_at=0.35), 0.0, 0.3)
    tb = times(0.18)
    fb = pitch("D5") * (1 + 0.4 * np.exp(-tb / 0.018))
    boop = (osc(fb, len(tb)) + 0.3 * osc(2 * fb, len(tb))) * attack_decay(tb, 0.006, 0.05)
    place(out, _end_fade(boop), BAO_ARC_SECONDS, 1.0)
    place(out, _squelch(rng, 0.08, 1300.0, 500.0, q=5.0, grit=90.0), BAO_ARC_SECONDS, 0.35)
    place(out, _slap(rng, 0.03, 600.0, 5000.0, 0.006), BAO_ARC_SECONDS, 0.5)
    return out


def bao_blast(rng: np.random.Generator) -> np.ndarray:
    """The fuse runs out: the kettle shrieks up from A6 to D7 for a moment, cut off by
    a big soft POMF (a round low thud and a 'pom' falling from D3, a muffled whump of
    air), a powdery flour hiss blooming and settling, then a sad deflating squeak
    sagging from A5 to A4 with a rubbery flutter and a last little 'pfft'."""
    total = 1.25
    out = silence(total)
    shriek_len = 0.14
    ts = times(shriek_len)
    f = pitch("A6") * (pitch("D7") / pitch("A6")) ** ((ts / shriek_len) ** 0.7)
    f *= 1 + 0.03 * np.sin(2 * np.pi * 14.0 * ts)
    shriek = osc(f, len(ts)) + 0.25 * osc(2 * f, len(ts)) + 0.1 * osc(3 * f, len(ts))
    shriek += _steam(rng, len(ts), 2000.0, 8000.0) * 0.15
    place(out, _end_fade(shriek * np.clip(ts / 0.02, 0, 1), 0.004), 0.0, 0.32)
    pomf_at = shriek_len
    tp = times(0.6)
    thud = _norm(body_thump(130.0, 48.0, 0.6, 0.11))
    pom = osc(pitch("D3") * (1 + 0.5 * np.exp(-tp / 0.015)), len(tp)) * attack_decay(tp, 0.004, 0.07)
    whump = _norm(fft_band(noise(rng, len(tp)), 80.0, 900.0) * attack_decay(tp, 0.008, 0.09))
    mmf = _norm(fft_band(noise(rng, len(tp)), 150.0, 600.0) * attack_decay(tp, 0.03, 0.18))
    place(out, saturate(thud + 0.6 * pom + 0.7 * whump + 0.3 * mmf, 1.5), pomf_at, 1.0)
    tf = times(0.8)
    flour = fft_band(noise(rng, len(tf)), 3000.0, 10000.0) * _rough(rng, len(tf), 250.0)
    place(out, _norm(flour * attack_decay(tf, 0.03, 0.22)), pomf_at + 0.01, 0.22)
    td = times(0.62)
    fd = vx.curve([(0.0, pitch("A5")), (0.15, pitch("G5")), (0.45, pitch("D5")), (0.62, pitch("A4"))],
                  len(td), log=True)
    rate = 30.0 - 12.0 * td / 0.62  # the rubbery stick-slip slows as the air runs out
    flutter = fft_band(0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(rate) / SR)), high=300.0)
    squeak = osc(fd, len(td)) + 0.5 * osc(2.01 * fd, len(td)) + 0.2 * osc(3 * fd, len(td))
    env = np.clip(td / 0.03, 0, 1) * np.clip((0.62 - td) / 0.12, 0, 1)
    squeak = squeak * (0.35 + 0.65 * np.clip(flutter, 0, 1)) * env
    squeak += fft_band(noise(rng, len(td)), 800.0, 3000.0) * 0.15 * env
    place(out, _end_fade(squeak), 0.5, 0.3)
    tz = times(0.1)
    pfft = fft_band(noise(rng, len(tz)), 600.0, 3000.0) * attack_decay(tz, 0.005, 0.025)
    place(out, _end_fade(_norm(pfft)), 1.1, 0.12)
    return out


def bao_dizzy(rng: np.random.Generator) -> np.ndarray:
    """Stunned, a seamless 1.5 s loop: a woozy flute circle (D6 F6 A6 G6 F6 C6, each
    note scooping in and wobbling) with little birds tweeting round the head."""
    n = len(times(BAO_DIZZY_SECONDS))
    out = np.zeros(n)
    step = BAO_DIZZY_SECONDS / len(BAO_DIZZY_FIGURE)
    for i, name in enumerate(BAO_DIZZY_FIGURE):
        length = step * 1.15  # a little overlap: legato
        tn = times(length)
        f = pitch(name) * (1 - 0.03 * np.exp(-tn / 0.03)) * (1 + 0.018 * np.sin(2 * np.pi * 4.0 * tn + i))
        tone = osc(f, len(tn)) + 0.25 * osc(2 * f, len(tn))
        tone += fft_band(noise(rng, len(tn)), pitch(name) * 1.5, pitch(name) * 4) * 0.12
        env = np.clip(tn / 0.04, 0, 1) * np.clip((length - tn) / 0.08, 0, 1)
        _place_wrapped(out, tone * env, i * step, 0.5)
    for i, name in enumerate(BAO_DIZZY_TWEETS):
        for k in range(2):  # "tweet-tweet"
            tt = times(0.045)
            ft = pitch(name) * sweep(0.8, 1.15, len(tt))
            chirp = osc(ft, len(tt)) * attack_decay(tt, 0.004, 0.012)
            _place_wrapped(out, _end_fade(chirp, 0.004), 0.1 + i * BAO_DIZZY_SECONDS / 4 + k * 0.07
                           + rng.uniform(-0.02, 0.02), 0.3)
    return _zero_start(_loop_start(_loop_reverb(out, rng, 0.5, 0.12, 0.2)))


def twist_bao(rng: np.random.Generator) -> np.ndarray:
    """Hot Bao: the bamboo steamer's lid rattling up on the steam (bamboo clacks
    coming faster, the lid flipping off with a puff of steam), a kettle whistle
    climbing the call D5 F5 G5 A5 with a growing warble, a squishy 'boing' as the
    bun bounces out, and a small gong tap on D5 to finish."""
    total = 1.6
    lid, steam, whistle, bun, tap = (silence(total) for _ in range(5))
    at = 0.0
    for i, gap in enumerate((0.075, 0.065, 0.055, 0.047, 0.04, 0.035)):
        place(lid, _bamboo_clack(rng, float(rng.uniform(1600.0, 2300.0))), at, 0.55 + 0.06 * i)
        at += gap
    place(lid, _bamboo_clack(rng, 1250.0, 0.012), at + 0.03, 1.0)  # the lid flips off
    lid = saturate(lid, BAO_LID_DRIVE)  # rounds the clacks so they carry without spiking
    puff_at = at + 0.03
    tp = times(0.5)
    puff = _steam(rng, len(tp), 1500.0, 9000.0) * attack_decay(tp, 0.02, 0.12)
    place(steam, puff, puff_at, 0.25)
    call_at = puff_at + 0.04
    call_len = BAO_STINGER_CALL[-1][0]
    tc = times(call_len)
    f = vx.curve([(t, pitch(n)) for t, n in BAO_STINGER_CALL], len(tc), log=True)
    f *= 1 + 0.012 * np.clip((tc - 0.4) / 0.3, 0, 1) * np.sin(2 * np.pi * 7.0 * tc)
    kettle = _kettle(f, len(tc), rng, pitch("G5"), breath=0.45)
    env = np.clip(tc / 0.06, 0, 1) * np.clip((call_len - tc) / 0.03, 0, 1) * (0.7 + 0.3 * tc / call_len)
    place(whistle, kettle * env, call_at, 1.0)
    boing_at = call_at + call_len - 0.01
    place(bun, _spring(0.36, [(0.0, pitch("D4")), (0.06, pitch("A4")), (0.36, pitch("D4"))], wobble=12.0,
                       depth=0.08, harmonics=0.4), boing_at, 0.8)
    place(bun, _squelch(rng, 0.12, 1100.0, 420.0, q=4.0, grit=70.0), boing_at, 0.5)
    place(bun, _norm(body_thump(220.0, 100.0, 0.2, 0.04)), boing_at, 0.5)
    tap_at = boing_at + 0.05
    place(tap, _norm(gong(pitch("D5"), total - tap_at)), tap_at, 0.45)
    place(tap, click(rng, 0.004, 1500, 7000), tap_at, 0.2)
    mix = (pan(lid, -0.35) * BAO_STINGER_LID + pan(steam, 0.1) + pan(whistle, 0.25) * BAO_STINGER_WHISTLE + pan(bun, 0.0) * BAO_STINGER_BUN
           + stereo(tap, tap * 0.9))
    return stereo_reverb(mix, rng, 0.9, 0.22, 0.22)


def twist_firecrackers(rng: np.random.Generator) -> np.ndarray:
    """Firecracker String: a fuse catching with a fizz, then a lion-dance beat (taiko
    'dong dong', cymbal 'chang') under a string of cracker pops running from left to
    right like the little Nian bolting across the Arena, a dizi darting up the call
    D5 F5 G5 A5, and a last bang with a small gong and paper shreds raining down."""
    total = 1.7
    left, right = silence(total), silence(total)
    tz = times(0.3)  # the fuse catching
    fizz = fft_band(noise(rng, len(tz)), 2000.0, 8000.0) * _rough(rng, len(tz), 80.0)
    fizz = _norm(fizz * attack_decay(tz, 0.01, 0.12))
    place(left, fizz, 0.0, 0.6)
    place(right, fizz, 0.0, 0.45)
    start, end = 0.22, 1.08
    place(left, _cracker_pop(rng, 1.0), start, 0.8)
    place(right, _cracker_pop(rng, 1.0), start + 0.004, 0.8)
    at = start + 0.06
    while at < end:  # the string pops behind the running Nian, left to right
        position = -0.9 + 1.8 * (at - start) / (end - start)
        pop = pan(_cracker_pop(rng, float(rng.uniform(0.2, 0.8))), position) * rng.uniform(0.45, 0.8)
        place(left, pop[:, 0], at)
        place(right, pop[:, 1], at)
        at += rng.uniform(0.03, 0.07)
    drums = silence(total)
    for beat_at, gain in ((start, 1.0), (start + 0.25, 0.8), (start + 0.5, 0.9)):
        place(drums, taiko(rng, 66.0, 0.5, 0.14, slap=0.3), beat_at, gain)
    for c, side in enumerate((left, right)):
        place(side, drums, 0.0, 0.7)
        place(side, cymbal(rng, 0.5, 0.12, low=3000.0 + 300 * c), start + 0.75, 0.3)  # "chang"
    line = play_phrase([("D5", 1), ("F5", 1), ("G5", 1), ("A5", 4)], 0.09,
                       lambda f, d: dizi(f * (1 + 0.006 * np.sin(2 * np.pi * 6.0 * times(d))), d, rng, 0.4)
                       * np.clip(times(d) / 0.02, 0, 1) * np.clip((d - times(d)) / 0.04, 0, 1),
                       total, start=0.32)
    lr = pan(line, 0.2) * 0.22
    left += lr[:, 0]
    right += lr[:, 1]
    bang_at = end + 0.02
    for c, side in enumerate((left, right)):
        place(side, _cracker_pop(rng, 1.0), bang_at + 0.003 * c, 0.9)
        place(side, taiko(rng, 58.0, 0.6, 0.2, slap=0.25), bang_at, 0.8)
        place(side, _norm(gong(pitch("A4"), total - bang_at)), bang_at, 0.3 if c else 0.33)
        _sprinkle(rng, side, bang_at + 0.05, total - 0.05, 12,
                  lambda: _end_fade(fft_band(noise(rng, 900), 2500.0, 9000.0) * decay(times(900 / SR), 0.004)),
                  0.08, 0.35)
    mix = stereo(left, right)
    peak = np.max(np.abs(mix))
    mix = np.tanh(FIRECRACKER_STINGER_DRIVE * mix / peak)
    return stereo_reverb(mix, rng, 0.7, 0.15, 0.2, 6000.0)


BAO_EFFECTS = {
    "bao_drop": (bao_drop, 0.04),
    "bao_hiss": (bao_hiss, 0.0),  # loop
    "bao_hiss_panic": (bao_hiss_panic, 0.0),  # loop
    "bao_pass": (bao_pass, 0.04),
    "bao_blast": (bao_blast, 0.06),
    "bao_dizzy": (bao_dizzy, 0.0),  # loop
}
BAO_LOOPS = {"bao_hiss", "bao_hiss_panic", "bao_dizzy"}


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
    "ground_quake": (ground_quake, 0.3),
    "twist_gong": (twist_gong, 0.4),
    "twist_firecrackers": (twist_firecrackers, 0.3),
    "twist_bao": (twist_bao, 0.3),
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
EFFECTS.update(AI_EFFECTS)
EFFECTS.update(UNICORN_EFFECTS)
EFFECTS.update(OCTOPUS_EFFECTS)
EFFECTS.update(DRAGON_EFFECTS)
EFFECTS.update(NIAN_EFFECTS)
EFFECTS.update(PUPPET_STAGE_EFFECTS)
EFFECTS.update(GOLF_FU_EFFECTS)
EFFECTS.update(BAO_EFFECTS)
BOSS_LEVEL_OFFSET_DB.update(GOLF_FU_LEVEL_DB)
BOSS_LEVEL_OFFSET_DB.update(GOLF_FU_GIMMICK_LEVEL_DB)
for _i in range(HIT_NOTE_COUNT):
    EFFECTS[f"hit_note_{_i}"] = ((lambda i: lambda rng: hit_note(i, rng))(_i), 0.15)
for _i in range(HIT_NOTE_COUNT):
    EFFECTS[f"hit_gliss_{_i}"] = ((lambda i: lambda rng: hit_gliss(i, rng))(_i), 0.2)
LOOPS = {"swing_charge"} | AI_LOOPS | UNICORN_LOOPS | JUNK_LOOPS | GOLF_FU_LOOPS | BAO_LOOPS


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


# The Bosses' cues (the Giant AI's `ai_*`, the Giant Octopus's `octopus_*`, the Pearl Dragon's `dragon_*`)
# are matched by loudness too, so they sit together and the client sets their
# levels by role: each is scaled so its loudest 0.3 s
# measures AI_LOUDNESS_DB (the same weighting as above), then soft-limited at
# the ceiling, with at most AI_MAX_LIMIT_DB of limiting (a cue too peaky for
# that, a crack or a click, lands a little under the target instead).
# BOSS_TRIM_DB moves a cue off that target on purpose.
AI_LOUDNESS_DB = -16.0
AI_MAX_LIMIT_DB = 4.0
BOSS_PREFIXES = ("ai_", "octopus_", "junk_", "dragon_", "nian_", "firecracker_", "curtain_", "stage_",
                 "golf_fu_")
# junk_: the Octopus's ship life; nian_, firecracker_, curtain_ and stage_: the Marionette Nian and its stage
# golf_fu_: the Golf-Fu course obstacles, matched the same way (offsets in GOLF_FU_LEVEL_DB)
BOSS_TRIM_DB = {"dragon_pearl_glitch": GLITCH_TRIM_DB, "dragon_dash": DASH_TRIM_DB, **IMP_TRIM_DB}


def window_loudness_db(x: np.ndarray, window: float = LOUDNESS_WINDOW) -> float:
    """`loudness_db` over the loudest `window` seconds of x, not just the start
    (for cues that swell, like a charge or a Lock-on)."""
    y = fft_band(x, low=500.0, slope=1.0)
    w = min(len(y), int(window * SR))
    c = np.concatenate([[0.0], np.cumsum(y ** 2)])
    return float(10 * np.log10(np.max(c[w:] - c[:-w]) / w + 1e-24))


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
    if name.startswith(BOSS_PREFIXES):
        target = AI_LOUDNESS_DB + BOSS_LEVEL_OFFSET_DB.get(name, 0.0)
        gain = min(10 ** ((target - window_loudness_db(x if x.ndim == 1 else x.mean(axis=1))) / 20),
                   ceiling / np.max(np.abs(x)) * 10 ** (AI_MAX_LIMIT_DB / 20))
        gain *= 10 ** (BOSS_TRIM_DB.get(name, 0.0) / 20)
        return soft_limit(x * gain, ceiling, LIMIT_KNEE)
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
        "wloud": window_loudness_db(mono),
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
    print(f"{'file':<17}{'ch':>3}{'dur s':>7}{'peak':>7}{'rms':>7}{'atk ms':>8}{'centr Hz':>9}"
          f"{'1-5k %':>7}{'loud':>6}{'wloud':>6}{'clip':>5}{'dc':>9}{'start':>6}{'end':>5}{'seam':>6}")
    print("(loud = weighted RMS of the first 0.3 s, wloud = of the loudest 0.3 s)")
    print("(seam = percentile of the end->start jump among sample steps; under ~99 means no click when looped)")
    for r in rows:
        print(f"{r['name']:<17}{r['ch']:>3}{r['dur']:>7.3f}{r['peak']:>7.1f}{r['rms']:>7.1f}{r['attack']:>8.1f}"
              f"{r['centroid']:>9.0f}{r['band']:>7.0f}{r['loud']:>6.1f}{r['wloud']:>6.1f}{r['clip']:>5}{r['dc']:>9.1e}{r['start']:>6}{r['end']:>5}"
              f"{r['seam']:>6.0f}")
    pitch_report(names)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
