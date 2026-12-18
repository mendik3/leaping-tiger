#!/usr/bin/env python3
"""Render Leaping Tiger's voices to assets/audio/voice/<name>.wav.

Two kinds of voice (see docs/audio.md, "Voice"):

* Spoken lines: the referee's "Hajime!" and LAO-9000's Speech and Taunts. Each is
  read by OpenAI gpt-audio through OpenRouter, once: the dry take is kept in
  tools/audio/voice_takes/ (a WAV per take and manifest.json), so later renders
  need no network and no key. The takes are then shaped in numpy (the referee's
  shout and dojo echo; LAO-9000's pitch-corrected, GLaDOS-like synthetic voice).
* The fighters: each animal's Signature call and Ring-out cry, pure numpy
  synthesis (formant-filtered buzz for calls, filtered noise for snorts and
  breath, FM/additive brass, short percussive layers for the move itself).

Every sound uses a fixed random seed, so renders are reproducible.

    python3 tools/audio/make_voice.py                 # render everything
    python3 tools/audio/make_voice.py gong frog_signature
    python3 tools/audio/make_voice.py ai              # every LAO-9000 line in rules.gd
    python3 tools/audio/make_voice.py --list          # list the names
    python3 tools/audio/make_voice.py --refetch ai_taunt_low_3
        # fetch that clip's take anew (a take missing from the cache is fetched too)

Fetching needs the OpenRouter key, from OPENROUTER_API_KEY or .env at the repo root
(copy .env.example; see tools/openrouter_env.py). Renders from the cache need none.

16-bit PCM, 44.1 kHz; mono, except the gong and the round_hajime stinger (stereo).
Pitched layers lean on the musical brief (D minor pentatonic) where a pitch is heard.
"""

from __future__ import annotations

import base64
import datetime
import difflib
import hashlib
import json
import os
import re
import sys
import threading
import urllib.request
import wave
import zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Callable

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from openrouter_env import api_key  # noqa: E402  (tools/openrouter_env.py)

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "audio" / "voice"
PEAK_DBFS = -1.0

NOTE = {
    "D2": 73.42, "F2": 87.31, "G2": 98.00, "A2": 110.00, "C3": 130.81, "D3": 146.83, "F3": 174.61, "G3": 196.00,
    "A3": 220.00, "C4": 261.63, "D4": 293.66, "F4": 349.23, "G4": 392.00, "A4": 440.00,
    "C5": 523.25, "D5": 587.33, "F5": 698.46, "G5": 783.99, "A5": 880.00, "C6": 1046.50,
    "D6": 1174.66, "F6": 1396.91, "G6": 1567.98, "A6": 1760.00, "C7": 2093.00, "D7": 2349.32,
}

# --- Referee voice --------------------------------------------------------------

# Read by gpt-audio (see "Speech engine"): the onyx voice as a referee shouting the
# start of a bout. The anime-style shout the Round start uses: "me" held long (ー),
# then cut off (っ). Pitch sits low on "ha-ji" and climbs through the held vowel
# like a battle cry building up: about +5 st over the line.
REFEREE_VOICE = "onyx"
REFEREE_STYLE = "a Japanese martial-arts referee shouting the start of a bout, sharp and loud"
SHOUT_TEXT = "はじめーーっ！"
SHOUT_PITCH = [(0.0, -1.5), (0.35, -1.0), (0.7, 2.0), (1.0, 5.0)]
# Echo taps after the shout: (delay s, gain, high cut Hz, start of the line it
# repeats as a fraction): "HAJIMEEE... jime... me..."
SHOUT_ECHOES = [(0.34, 0.42, 6000, 0.0), (0.68, 0.28, 4200, 0.3), (1.02, 0.18, 3000, 0.55),
                (1.36, 0.10, 2200, 0.7)]

ARCHETYPE = {
    "panda": "Heavy", "bear": "Heavy", "rhino": "Heavy", "elephant": "Heavy",
    "tiger": "Medium", "monkey": "Medium", "crane": "Medium", "kangaroo": "Medium",
    "rabbit": "Light", "mouse": "Light", "frog": "Light", "duck": "Light",
    "unicorn": "Medium",          # Princess Sparkle, the secret Fighter (docs/princess-sparkle.md)
}
ANIMALS = list(ARCHETYPE)


# --- Helpers --------------------------------------------------------------------

def rng_for(name: str) -> np.random.Generator:
    return np.random.default_rng(zlib.crc32(name.encode()))


def n_of(duration: float) -> int:
    return int(round(duration * SR))


def times(duration: float) -> np.ndarray:
    return np.arange(n_of(duration)) / SR


def silence(duration: float) -> np.ndarray:
    return np.zeros(n_of(duration))


def decay(t: np.ndarray, tc: float) -> np.ndarray:
    return np.exp(-t / tc)


def attack_decay(t: np.ndarray, attack: float, tc: float) -> np.ndarray:
    return np.clip(t / max(attack, 1e-6), 0.0, 1.0) * np.exp(-np.maximum(t - attack, 0.0) / tc)


def curve(points: list[tuple[float, float]], n: int, log: bool = False) -> np.ndarray:
    """Piecewise-linear curve through (time_s, value) points; `log` glides in log space (pitches)."""
    t = np.arange(n) / SR
    xs = [p[0] for p in points]
    ys = np.array([p[1] for p in points], dtype=float)
    if log:
        return np.exp(np.interp(t, xs, np.log(ys)))
    return np.interp(t, xs, ys)


def osc(freq: np.ndarray | float, n: int, phase: float = 0.0) -> np.ndarray:
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def noise(rng: np.random.Generator, n: int) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n)


def fft_band(x: np.ndarray, low: float | None = None, high: float | None = None, slope: float = 1.5) -> np.ndarray:
    """Zero-phase band filter with soft Butterworth-like edges (padded, so not circular)."""
    n = len(x)
    pad = n + n_of(0.05)
    spec = np.fft.rfft(x, pad)
    f = np.fft.rfftfreq(pad, 1 / SR)
    gain = np.ones_like(f)
    if low:
        gain *= 1.0 / np.sqrt(1.0 + (low / np.maximum(f, 1e-3)) ** (2 * slope))
    if high:
        gain *= 1.0 / np.sqrt(1.0 + (f / high) ** (2 * slope))
    return np.fft.irfft(spec * gain, pad)[:n]


def smooth_noise(rng: np.random.Generator, n: int, cutoff: float) -> np.ndarray:
    """Slowly wandering noise, unit standard deviation (for jitter and growl)."""
    x = fft_band(rng.standard_normal(n + 2000), high=cutoff, slope=2.0)[1000:1000 + n]
    return x / (np.std(x) + 1e-12)


def svf(x: np.ndarray, centre: np.ndarray | float, q: float, mode: str = "bp") -> np.ndarray:
    """Time-varying state-variable filter ('bp' band-pass or 'lp' low-pass)."""
    centre = np.broadcast_to(np.asarray(centre, dtype=float), x.shape)
    g = np.tan(np.pi * np.clip(centre, 20.0, SR * 0.45) / SR)
    k = 1.0 / q
    y = np.empty_like(x)
    ic1 = ic2 = 0.0
    want_lp = mode == "lp"
    for i in range(len(x)):
        gi = g[i]
        a1 = 1.0 / (1.0 + gi * (gi + k))
        v1 = a1 * ic1 + gi * a1 * (x[i] - ic2)
        v2 = ic2 + gi * v1
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        y[i] = v2 if want_lp else v1
    return y


def eq(x: np.ndarray, low_shelf: tuple[float, float] | None = None,
       peaks: list[tuple[float, float, float]] = (), high_cut: float | None = None,
       low_cut: float | None = None) -> np.ndarray:
    """Static zero-phase EQ. low_shelf=(freq, dB); peaks=[(freq, dB, octaves wide)]."""
    n = len(x)
    pad = n + n_of(0.1)
    spec = np.fft.rfft(x, pad)
    f = np.maximum(np.fft.rfftfreq(pad, 1 / SR), 1e-3)
    gain = np.ones_like(f)
    if low_shelf:
        fc, db = low_shelf
        a = 10 ** (db / 20)
        gain *= 1 + (a - 1) / (1 + (f / fc) ** 2)
    for fc, db, width in peaks:
        a = 10 ** (db / 20)
        gain *= 1 + (a - 1) * np.exp(-0.5 * (np.log2(f / fc) / (width / 2)) ** 2)
    if high_cut:
        gain /= np.sqrt(1 + (f / high_cut) ** 4)
    if low_cut:
        gain /= np.sqrt(1 + (low_cut / f) ** 4)
    return np.fft.irfft(spec * gain, pad)[:n]


def place(dest: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    start = n_of(at)
    end = min(len(dest), start + len(sound))
    if end > start:
        dest[start:end] += gain * sound[: end - start]


def fade(x: np.ndarray, fade_in: float = 0.003, fade_out: float = 0.03) -> np.ndarray:
    x = x.copy()
    n_in = max(1, n_of(fade_in))
    n_out = max(1, n_of(fade_out))
    ramp_in = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n_in))
    ramp_out = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, n_out))
    if x.ndim == 2:
        ramp_in, ramp_out = ramp_in[:, None], ramp_out[:, None]
    x[:n_in] *= ramp_in
    x[-n_out:] *= ramp_out
    return x


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(drive * x / (np.max(np.abs(x)) + 1e-12)) / np.tanh(drive)


def follower(x: np.ndarray, attack: float, release: float) -> np.ndarray:
    """Peak envelope follower (one-pole, separate attack and release)."""
    a = np.exp(-1.0 / (attack * SR))
    r = np.exp(-1.0 / (release * SR))
    level = np.abs(x)
    env = np.empty_like(level)
    e = 0.0
    for i in range(len(level)):
        v = level[i]
        coef = a if v > e else r
        e = coef * e + (1 - coef) * v
        env[i] = e
    return env


def compress(x: np.ndarray, threshold_db: float = -18.0, ratio: float = 4.0,
             attack: float = 0.004, release: float = 0.08) -> np.ndarray:
    env = follower(x / (np.max(np.abs(x)) + 1e-12), attack, release)
    level_db = 20 * np.log10(env + 1e-9)
    over = np.maximum(level_db - threshold_db, 0.0)
    return x * 10 ** (-over * (1 - 1 / ratio) / 20)


def room(x: np.ndarray, rng: np.random.Generator, length: float, tc: float, wet: float,
         brightness: float = 5000.0, early: list[tuple[float, float]] = (), predelay: float = 0.0) -> np.ndarray:
    """Reverb: a few early reflections then a decaying, low-passed noise tail."""
    t = times(length)
    ir = fft_band(noise(rng, len(t)), high=brightness) * decay(t, tc) * np.clip(t / 0.01, 0, 1)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    ir = np.concatenate([np.zeros(n_of(predelay)), ir])
    for delay, gain in early:
        i = n_of(delay)
        if i < len(ir):
            ir[i] += gain
    n = len(x) + len(ir)
    tail = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[: len(x)]
    return x + wet * tail


def stereo(left: np.ndarray, right: np.ndarray) -> np.ndarray:
    return np.stack([left, right], axis=1)


def pan(x: np.ndarray, position: float) -> np.ndarray:
    angle = (position + 1) * np.pi / 4
    return stereo(x * np.cos(angle), x * np.sin(angle))


def normalise(x: np.ndarray, peak_dbfs: float = PEAK_DBFS) -> np.ndarray:
    """Remove DC, re-close the ends (so the first and last samples are 0) and set the peak."""
    x = fade(x - x.mean(axis=0), 0.002, 0.005)
    return x * (10 ** (peak_dbfs / 20) / (np.max(np.abs(x)) + 1e-12))


# --- Voice building blocks ------------------------------------------------------------

# Vowel formants (F1, F2, F3) for an adult voice; small animals scale them up.
VOWEL = {
    "a": (800, 1250, 2600), "ʌ": (640, 1190, 2390), "o": (500, 850, 2400),
    "u": (350, 800, 2300), "i": (300, 2300, 3000), "e": (500, 1800, 2600),
}


def formant_voice(f0: np.ndarray, formants: list[tuple[np.ndarray | float, float, float]],
                  rng: np.random.Generator, tilt: float = 1.0, jitter: float = 0.01,
                  growl: float = 0.0, growl_rate: float = 35.0, breath: float = 0.0,
                  max_freq: float = 11000.0) -> np.ndarray:
    """A glottal buzz through resonances: harmonics of `f0` (per-sample) weighted by
    Lorentzian formants [(centre per-sample or fixed, bandwidth, gain)].

    `growl` adds rough amplitude flutter (vocal-fry/roar), `breath` adds aspiration
    noise through the same formants."""
    n = len(f0)
    f0 = f0 * (1 + jitter * smooth_noise(rng, n, 12.0))
    phase = 2 * np.pi * np.cumsum(f0) / SR
    out = np.zeros(n)
    cents = [np.broadcast_to(np.asarray(c, dtype=float), (n,)) for c, _, _ in formants]
    h_max = int(max_freq / max(np.min(f0), 20.0))
    for h in range(1, h_max + 1):
        fh = h * f0
        live = fh < max_freq
        if not live.any():
            break
        amp = np.full(n, 0.015)
        for c, (_, bw, g) in zip(cents, formants):
            amp += g / (1 + ((fh - c) / (bw / 2)) ** 2)
        out += live * amp / h ** tilt * np.sin(h * phase)
    if growl:
        flutter = smooth_noise(rng, n, growl_rate)
        out *= 1 + growl * np.tanh(flutter)
    if breath:
        hiss = noise(rng, n)
        shaped = np.zeros(n)
        for c, (_, bw, g) in zip(cents, formants):
            shaped += g * svf(hiss, c, max(c.mean() / bw, 0.7))
        out += breath * shaped * np.std(out) / (np.std(shaped) + 1e-12)
    return out


def vowel_track(points: list[tuple[float, str]], n: int, scale: float = 1.0,
                bws: tuple[float, float, float] = (90, 120, 200), gains: tuple[float, float, float] = (1.0, 0.7, 0.35)
                ) -> list[tuple[np.ndarray, float, float]]:
    """Formants gliding between vowels: points [(time_s, vowel)]."""
    tracks = []
    for k in range(3):
        pts = [(t, VOWEL[v][k] * scale) for t, v in points]
        tracks.append((curve(pts, n, log=True), bws[k] * scale, gains[k]))
    return tracks


def env(points: list[tuple[float, float]], n: int) -> np.ndarray:
    return curve(points, n)


def noise_burst(rng: np.random.Generator, duration: float, low: float, high: float, tc: float,
                attack: float = 0.001) -> np.ndarray:
    t = times(duration)
    return fft_band(noise(rng, len(t)), low, high) * attack_decay(t, attack, tc)


def thump(f_start: float, f_end: float, duration: float, tc: float) -> np.ndarray:
    """Low sine with a falling pitch: the body of an impact (stomp, landing)."""
    t = times(duration)
    f = f_end + (f_start - f_end) * np.exp(-t / 0.03)
    return osc(f, len(t)) * attack_decay(t, 0.002, tc)


def whoosh(rng: np.random.Generator, duration: float, centre_pts: list[tuple[float, float]],
           amp_pts: list[tuple[float, float]], q: float = 1.6) -> np.ndarray:
    n = n_of(duration)
    centre = curve(centre_pts, n, log=True)
    return svf(noise(rng, n), centre, q) * env(amp_pts, n)


def chime(freq: float, duration: float, tc: float) -> np.ndarray:
    """Small tubular wind chime: free-free bar modes, soft strike."""
    t = times(duration)
    out = osc(freq, len(t)) * decay(t, tc) + 0.35 * osc(freq * 2.76, len(t)) * decay(t, tc * 0.45)
    out += 0.12 * osc(freq * 5.40, len(t)) * decay(t, tc * 0.2)
    return out * np.clip(t / 0.003, 0, 1)


def distance(x: np.ndarray, cutoff_pts: list[tuple[float, float]], gain_pts: list[tuple[float, float]]) -> np.ndarray:
    """Falling away: a closing low-pass and a fading level (for Ring-out cries)."""
    n = len(x)
    return svf(x, curve(cutoff_pts, n, log=True), 0.7, "lp") * env(gain_pts, n)


# Stems: every animal sound returns {"voice": call, "move": move layer}; the voice
# stem alone is used to measure the call's fundamental.
Stems = dict[str, np.ndarray]


def mix(stems: Stems) -> np.ndarray:
    return sum(stems.values())


# --- Heavy -------------------------------------------------------------------------

def _chuckle(rng: np.random.Generator, at: float, dest: np.ndarray, pts: list[float], gap: float = 0.11,
             length: float = 0.09) -> None:
    """A jolly big-belly "ho-ho": short "o" calls stepping along f0 pts (Hz)."""
    for i, f in enumerate(pts):
        m = n_of(length)
        f0 = curve([(0, f * 0.94), (length * 0.4, f * 1.05), (length, f * 0.92)], m, log=True)
        call = formant_voice(f0, vowel_track([(0, "o"), (length, "u")], m, 1.0), rng, tilt=0.9, growl=0.2, breath=0.35)
        place(dest, noise_burst(rng, 0.02, 400, 2500, 0.008), at + i * gap, 0.2)                 # "h"
        place(dest, call * env([(0, 0), (0.012, 1), (length * 0.6, 0.8), (length, 0)], m), at + i * gap + 0.01)


def _rumble(rng: np.random.Generator, length: float, grow: float = 1.0) -> np.ndarray:
    """A big ball rolling over boards: low noise and a wobbling 55 Hz hum that
    deepen and swell as it grows (grow > 1)."""
    t = times(length)
    n = len(t)
    deeper = curve([(0, 1.0), (length, 1.0 / grow)], n)
    out = fft_band(noise(rng, n), 35, 240) * (0.6 + 0.4 * np.sin(2 * np.pi * 6.0 * t) ** 2)
    out += 0.5 * osc((55 + 6 * np.sin(2 * np.pi * 6.0 * t)) * deeper, n)
    return out * env([(0, 0), (0.1, 0.7), (length * 0.8, 1.0), (length, 0)], n)


def panda_signature(rng: np.random.Generator) -> Stems:
    """Dumpling Avalanche: a jolly "ho-ho-HO!" (f0 130 -> 165 Hz) as he curls up,
    then a rolling rumble that swells and deepens as the ball grows, with bumps."""
    total = 1.0
    voice = silence(total)
    _chuckle(rng, 0.0, voice, [130, 145, 165])
    move = silence(total)
    place(move, _rumble(rng, 0.78, 1.4), 0.2, 0.75)
    for i, at in enumerate([0.3, 0.45, 0.59, 0.72, 0.84]):
        place(move, thump(110 - 8 * i, 55, 0.12, 0.04), at, 0.4 + 0.08 * i)
    return {"voice": voice, "move": move}


def panda_bounce(rng: np.random.Generator) -> Stems:
    """The ball bounces and flings its riders: a rubbery "boi-oing" (f0 90 ->
    230 -> 120 Hz, wobbling), a soft puff of flour and a happy "hup!" (150 Hz)."""
    total = 0.7
    move = silence(total)
    m = n_of(0.45)
    t = times(0.45)
    f = curve([(0, 90), (0.05, 230), (0.45, 120)], m, log=True) * (1 + 0.06 * np.sin(2 * np.pi * 14 * t))
    boing = osc(f, m) + 0.35 * osc(f * 2.01, m)
    place(move, boing * env([(0, 0), (0.01, 1), (0.2, 0.5), (0.45, 0)], m), 0.0, 0.8)
    place(move, thump(130, 50, 0.3, 0.08), 0.0, 1.0)
    puff = svf(noise(rng, n_of(0.35)), curve([(0, 2200), (0.35, 500)], n_of(0.35), log=True), 0.8, "lp")
    place(move, puff * env([(0, 0), (0.015, 1), (0.12, 0.4), (0.35, 0)], n_of(0.35)), 0.02, 0.9)
    voice = silence(total)
    g = n_of(0.12)
    hup = formant_voice(curve([(0, 150), (0.12, 165)], g, log=True), vowel_track([(0, "ʌ"), (0.12, "u")], g), rng,
                        tilt=0.9, breath=0.3)
    place(voice, hup * env([(0, 0), (0.015, 1), (0.1, 0.8), (0.12, 0)], g), 0.18)
    return {"voice": voice, "move": move}


def _reel(rng: np.random.Generator, length: float, rate_pts: list[tuple[float, float]], gain: float = 1.0) -> np.ndarray:
    """A fishing reel's ratchet: bright clicks at a rate (per second) along rate_pts."""
    n = n_of(length)
    rate = curve(rate_pts, n)
    phase = np.cumsum(rate) / SR
    ticks = np.flatnonzero(np.diff(np.floor(phase)) > 0)
    out = np.zeros(n)
    click = noise_burst(rng, 0.008, 2500, 9000, 0.0015)
    click = click + 0.5 * osc(3200, len(click)) * decay(times(0.008)[:len(click)], 0.002)
    for k in ticks:
        end = min(n, k + len(click))
        out[k:end] += click[:end - k] * rng.uniform(0.7, 1.0)
    return out * gain


def bear_signature(rng: np.random.Generator) -> Stems:
    """Catch of the Day: a gruff "hrmph" (f0 ~85 Hz, heavy flutter) as he swings
    the salmon back, then the cast: a whip of air and the reel screaming out."""
    total = 0.85
    voice = silence(total)
    g = n_of(0.3)
    f0 = curve([(0, 80), (0.08, 90), (0.3, 72)], g, log=True)
    grunt = formant_voice(f0, vowel_track([(0, "ʌ"), (0.3, "u")], g, 0.95), rng, tilt=0.8, growl=0.8, growl_rate=40,
                          breath=0.35, jitter=0.03)
    place(voice, saturate(grunt * env([(0, 0), (0.04, 1), (0.22, 0.8), (0.3, 0)], g), 2.0), 0.0)
    move = silence(total)
    place(move, whoosh(rng, 0.18, [(0, 700), (0.18, 2600)], [(0, 0), (0.1, 1), (0.18, 0)], q=2.5), 0.17, 0.9)
    place(move, _reel(rng, 0.45, [(0, 70), (0.45, 25)]), 0.24, 0.5)
    place(move, whoosh(rng, 0.4, [(0, 3500), (0.4, 1800)], [(0, 0), (0.05, 0.5), (0.4, 0)], q=6.0), 0.24, 0.3)
    return {"voice": voice, "move": move}


def bear_hook(rng: np.random.Generator) -> Stems:
    """The hook bites: the line snaps taut ("tok"), a splash, then the reel
    cranked in hand over hand, slowing."""
    total = 0.6
    move = silence(total)
    place(move, noise_burst(rng, 0.03, 1500, 6000, 0.006), 0.0, 0.7)
    place(move, osc(curve([(0, 900), (0.08, 600)], n_of(0.08), log=True), n_of(0.08)) * decay(times(0.08), 0.02), 0.0, 0.4)
    place(move, noise_burst(rng, 0.2, 600, 5000, 0.05), 0.02, 0.4)
    place(move, _reel(rng, 0.5, [(0, 35), (0.5, 18)]), 0.08, 0.6)
    return {"voice": silence(total), "move": move}


def bear_slap(rng: np.random.Generator) -> Stems:
    """The salmon slap: a gruff "HAH!" (f0 95 Hz), a wet smack of fish (sharp
    mid noise over a dull body thump) and a spray of river droplets."""
    total = 0.6
    voice = silence(total)
    g = n_of(0.15)
    hah = formant_voice(curve([(0, 100), (0.15, 85)], g, log=True), vowel_track([(0, "a"), (0.15, "ʌ")], g, 0.95), rng,
                        tilt=0.8, growl=0.6, breath=0.3)
    place(voice, saturate(hah * env([(0, 0), (0.01, 1), (0.1, 0.7), (0.15, 0)], g), 1.8), 0.0)
    move = silence(total)
    place(move, noise_burst(rng, 0.09, 900, 5000, 0.012), 0.06, 1.2)
    place(move, noise_burst(rng, 0.05, 200, 900, 0.01), 0.06, 0.7)
    place(move, thump(150, 70, 0.2, 0.05), 0.06, 0.8)
    for k in range(9):
        d = times(0.03)
        f = rng.uniform(900, 2000) * (1 + 1.5 * d / 0.03)
        place(move, osc(f, len(d)) * decay(d, 0.008), 0.1 + 0.025 * k + rng.uniform(0, 0.02), 0.12)
    return {"voice": voice, "move": move}


def _clang(freq: float, length: float, tc: float) -> np.ndarray:
    """A struck iron plate: inharmonic partials with a fast first decay."""
    t = times(length)
    out = np.zeros(len(t))
    for ratio, g, k in [(1.0, 1.0, 1.0), (2.32, 0.6, 0.6), (3.87, 0.4, 0.4), (5.12, 0.25, 0.25), (7.3, 0.15, 0.2)]:
        out += g * osc(freq * ratio, len(t)) * decay(t, tc * k)
    return out * np.clip(t / 0.002, 0, 1)


def rhino_signature(rng: np.random.Generator) -> Stems:
    """Iron Wall Charge: a stern double snort (nasal noise over a low 95 Hz
    rumble), an iron clang as the horn lowers, and galloping hoof stomps."""
    total = 0.85
    voice = silence(total)
    for at, length, gain in [(0.0, 0.07, 0.8), (0.09, 0.12, 1.0)]:
        m = n_of(length)
        hiss = noise(rng, m)
        snort = svf(hiss, 380, 3.0) + 0.45 * svf(hiss, 1050, 4.0)
        f0 = curve([(0, 100), (length, 88)], m, log=True)
        rumble = formant_voice(f0, [(380, 150, 1.0), (900, 200, 0.4)], rng, growl=0.9, growl_rate=60)
        layer = snort / np.std(snort) + 1.2 * rumble / (np.std(rumble) + 1e-12)
        place(voice, layer * env([(0, 0), (0.008, 1), (length * 0.5, 0.8), (length, 0)], m), at, gain)
    move = silence(total)
    place(move, _clang(196.0, 0.5, 0.15), 0.2, 0.35)
    for at, gain in [(0.26, 0.6), (0.33, 0.7), (0.42, 1.0), (0.57, 0.6), (0.64, 0.7), (0.73, 1.0)]:
        place(move, thump(95, 48, 0.16, 0.05), at, gain)
        place(move, noise_burst(rng, 0.06, 80, 900, 0.015), at, 0.35 * gain)
    return {"voice": voice, "move": move}


def rhino_stomp(rng: np.random.Generator) -> Stems:
    """The stomp that ends the charge: a stern "hmph!", a huge low stomp, a ringing
    iron clang on D3 and a rumble of crumbling ground."""
    total = 0.9
    voice = silence(total)
    g = n_of(0.12)
    hmph = formant_voice(curve([(0, 92), (0.12, 80)], g, log=True), [(380, 150, 1.0), (900, 200, 0.4)], rng,
                         growl=0.7, growl_rate=50, breath=0.4)
    place(voice, hmph * env([(0, 0), (0.01, 1), (0.08, 0.7), (0.12, 0)], g), 0.0)
    move = silence(total)
    place(move, thump(120, 38, 0.6, 0.18), 0.06, 1.3)
    place(move, noise_burst(rng, 0.35, 50, 700, 0.09), 0.06, 0.6)
    place(move, _clang(146.8, 0.7, 0.25), 0.06, 0.3)
    for k in range(8):
        place(move, noise_burst(rng, 0.04, 300, 3000, 0.01), 0.15 + 0.05 * k + rng.uniform(0, 0.03), 0.12)
    return {"voice": voice, "move": move}


def _trumpet(rng: np.random.Generator, f0: np.ndarray, amp: np.ndarray, buzz: float = 0.15) -> np.ndarray:
    """Elephant trumpet: a brassy lip-buzz whose upper harmonics bloom with level
    (brass brightness), a nasal formant pair and a little flutter."""
    n = len(f0)
    f0 = f0 * (1 + 0.012 * smooth_noise(rng, n, 9.0))
    phase = 2 * np.pi * np.cumsum(f0) / SR
    out = np.zeros(n)
    for h in range(1, 40):
        fh = h * f0
        if fh.min() > 9000:
            break
        bright = np.clip(amp, 1e-4, 1) ** (0.12 * h)                 # brass: louder = brighter
        nasal = 1 + 1.5 / (1 + ((fh - 1000) / 250) ** 2) + 0.8 / (1 + ((fh - 2400) / 400) ** 2)
        out += (fh < 10000) * bright * nasal / h ** 0.6 * np.sin(h * phase)
    out *= 1 + buzz * np.tanh(smooth_noise(rng, n, 30.0))
    return saturate(out * amp, 1.5)


def elephant_signature(rng: np.random.Generator) -> Stems:
    """Monsoon Trumpet: the trumpet plays the rising half of the Tiger call, D3 F3
    G3 then a held A3 with a serene vibrato, a low whoomph under the onset, and
    a patter of rain with a wind chime as the blast carries it out."""
    total = 1.3
    n = n_of(total)
    f0 = curve([(0, 140), (0.04, 146.8), (0.13, 146.8), (0.16, 174.6), (0.27, 174.6), (0.3, 196.0),
                (0.46, 196.0), (0.5, 220.0), (0.95, 220.0), (1.1, 205.0), (1.3, 190.0)], n, log=True)
    t = times(total)
    f0 = f0 * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.55) / 0.2, 0, 1))
    amp = env([(0, 0), (0.04, 0.7), (0.12, 0.8), (0.15, 0.6), (0.18, 0.85), (0.28, 0.75), (0.31, 0.9),
               (0.47, 0.8), (0.52, 1.0), (0.95, 0.85), (1.15, 0.35), (1.3, 0)], n)
    voice = _trumpet(rng, f0, amp)
    voice += 0.15 * fft_band(noise(rng, n), 900, 4000) * env([(0, 0), (0.02, 1), (0.12, 0.2), (1.3, 0)], n)
    move = silence(total)
    place(move, thump(70, 40, 0.45, 0.14), 0.02, 0.9)
    for k in range(40):                                          # rain: tiny drops pattering down
        at = 0.45 + rng.uniform(0, 0.8)
        place(move, noise_burst(rng, 0.012, 2000, 8000, 0.003), at, rng.uniform(0.05, 0.15))
    place(move, fft_band(noise(rng, n_of(0.8)), 3000, 9000) * env([(0, 0), (0.2, 0.08), (0.6, 0.06), (0.8, 0)],
                                                                    n_of(0.8)), 0.45)
    place(move, chime(1174.7, 0.6, 0.2), 0.55, 0.12)
    place(move, chime(880.0, 0.6, 0.2), 0.7, 0.1)
    return {"voice": voice, "move": move}


# --- Medium ------------------------------------------------------------------------

def _boing(length: float, f_lo: float, f_hi: float, wobble: float = 9.0) -> np.ndarray:
    """A cartoon spring: a sine bending up from f_lo to f_hi with a fast decaying
    wobble (a jaw harp's twang), plus a soft octave for body."""
    t = times(length)
    f = f_lo + (f_hi - f_lo) * (1 - np.exp(-t / (length * 0.35)))
    f *= 1 + 0.06 * np.sin(2 * np.pi * wobble * t) * np.exp(-t / (length * 0.5))
    phase = 2 * np.pi * np.cumsum(f) / SR
    out = np.sin(phase) + 0.3 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase)
    return out * attack_decay(t, 0.004, length * 0.4)


def _hoo(rng: np.random.Generator, length: float, f_a: float, f_b: float, vowel_end: str = "u") -> np.ndarray:
    """One boastful "hoo!" (rounded vowel opening a little), f0 gliding f_a -> f_b."""
    m = n_of(length)
    f0 = curve([(0, f_a), (length * 0.3, f_b * 1.04), (length, f_b)], m, log=True)
    call = formant_voice(f0, vowel_track([(0, "u"), (length * 0.5, "o"), (length, vowel_end)], m, 1.1),
                         rng, tilt=0.8, growl=0.2, growl_rate=40, breath=0.25, jitter=0.02)
    return call * env([(0, 0), (0.012, 1.0), (length * 0.7, 0.8), (length, 0)], m)


def tiger_signature(rng: np.random.Generator) -> Stems:
    """Bounce Bounce Pounce: Tig-Hu's boastful whoop as it springs off, "hoo-hoo-
    HOO!" climbing 300 -> 340 -> 420 Hz (the last held and a little gravelly),
    over a springy boing as the first bounce goes up."""
    total = 0.85
    voice = silence(total)
    for at, length, fa, fb, gain in [(0.0, 0.11, 290, 300, 0.7), (0.15, 0.11, 320, 340, 0.8),
                                     (0.3, 0.36, 380, 420, 1.0)]:
        place(voice, _hoo(rng, length, fa, fb, "a" if gain == 1.0 else "u"), at, gain)
    voice = saturate(voice, 1.4)
    move = silence(total)
    place(move, _boing(0.4, 150, 420), 0.02, 0.55)
    place(move, thump(150, 90, 0.1, 0.03), 0.0, 0.4)
    return {"voice": voice, "move": move}


def tiger_bounce(rng: np.random.Generator) -> Stems:
    """A Bounce Bounce Pounce landing between hops: a soft paw thump and a cartoon
    spring boing up as the tiger springs off again. The client pitches it up a
    little more each bounce."""
    total = 0.4
    move = silence(total)
    place(move, thump(170, 95, 0.12, 0.035), 0.0, 0.7)
    place(move, noise_burst(rng, 0.05, 150, 1500, 0.015), 0.0, 0.25)
    place(move, _boing(0.34, 180, 470), 0.02, 0.6)
    return {"voice": silence(total), "move": move}


def tiger_pounce(rng: np.random.Generator) -> Stems:
    """The last, biggest landing of Bounce Bounce Pounce: a heavy paw slam with
    gravel and a short show-off roar, "RAWR-ha!" (f0 250 -> 330 -> 260 Hz, then a
    bright 400 Hz "ha")."""
    total = 0.8
    voice = silence(total)
    g = n_of(0.34)
    f0 = curve([(0, 250), (0.08, 330), (0.25, 300), (0.34, 255)], g, log=True)
    roar = formant_voice(f0, vowel_track([(0, "o"), (0.07, "a"), (0.34, "o")], g, 1.0, bws=(160, 200, 300)),
                         rng, tilt=0.7, growl=0.75, growl_rate=50, breath=0.5, jitter=0.03)
    place(voice, saturate(roar * env([(0, 0), (0.03, 1.0), (0.26, 0.8), (0.34, 0)], g), 2.2), 0.05)
    m = n_of(0.12)
    ha = formant_voice(curve([(0, 420), (0.12, 380)], m, log=True), vowel_track([(0, "a"), (0.12, "a")], m, 1.1),
                       rng, tilt=0.8, jitter=0.02, breath=0.3)
    place(voice, ha * env([(0, 0), (0.01, 1), (0.08, 0.7), (0.12, 0)], m), 0.45, 0.7)
    move = silence(total)
    place(move, thump(140, 50, 0.4, 0.12), 0.0, 1.2)
    place(move, noise_burst(rng, 0.2, 80, 2500, 0.05), 0.0, 0.45)
    return {"voice": voice, "move": move}


def _giggle(rng: np.random.Generator, at: float, dest: np.ndarray, pts: list[tuple[float, float]],
            gap: float = 0.075, length: float = 0.06) -> None:
    """A cheeky "hee-hee-hee": short "i" calls stepping along f0 pts (Hz)."""
    for i, (_, f) in enumerate(pts):
        m = n_of(length)
        f0 = curve([(0, f * 1.06), (length, f * 0.94)], m, log=True)
        call = formant_voice(f0, vowel_track([(0, "i"), (length, "e")], m, 1.15), rng, tilt=0.9, jitter=0.02,
                             breath=0.3)
        place(dest, call * env([(0, 0), (0.008, 1), (length * 0.6, 0.7), (length, 0)], m), at + i * gap)


def _poof(rng: np.random.Generator, length: float, gain: float = 1.0) -> np.ndarray:
    """A puff of smoke: a soft, breathy low-passed burst over a small thump."""
    n = n_of(length)
    puff = svf(noise(rng, n), curve([(0, 2400), (length, 500)], n, log=True), 0.8, "lp")
    puff *= env([(0, 0), (0.012, 1.0), (length * 0.35, 0.45), (length, 0)], n)
    out = puff * 1.1 + 0.5 * np.pad(thump(150, 80, 0.12, 0.04), (0, max(0, n - n_of(0.12))))[:n]
    return out * gain


def monkey_signature(rng: np.random.Generator) -> Stems:
    """Hair Clone: a hair plucked ("tik") and blown ("fffoo", a breathy upward
    whistle), a cheeky "hee-hee-hee" (f0 430-520 Hz) and the poof as it vanishes."""
    total = 0.8
    voice = silence(total)
    _giggle(rng, 0.36, voice, [(0, 470), (0, 500), (0, 440)])
    move = silence(total)
    place(move, noise_burst(rng, 0.03, 3000, 9000, 0.006), 0.0, 0.5)                      # the hair plucked
    place(move, whoosh(rng, 0.22, [(0, 900), (0.22, 2600)], [(0, 0), (0.12, 1), (0.22, 0)], q=3.0), 0.05, 0.7)
    place(move, _poof(rng, 0.4), 0.22, 1.2)
    return {"voice": voice, "move": move}


def monkey_clone_spin(rng: np.random.Generator) -> Stems:
    """The decoy's spin as the Monkey reappears: a "ha!" (f0 470 Hz), a one-turn
    staff whoosh with a bright golden shimmer (D6 A6 chimes), then the decoy's poof."""
    total = 0.7
    voice = silence(total)
    m = n_of(0.12)
    ha = formant_voice(curve([(0, 500), (0.12, 440)], m, log=True), vowel_track([(0, "a"), (0.12, "a")], m, 1.15),
                       rng, tilt=0.8, jitter=0.02, breath=0.2)
    place(voice, ha * env([(0, 0), (0.01, 1), (0.08, 0.7), (0.12, 0)], m), 0.0)
    move = silence(total)
    mm = n_of(0.34)
    t = times(0.34)
    sweep = 900 * 2 ** (1.3 * np.sin(np.pi * t / 0.34))
    swish = svf(noise(rng, mm), sweep, 2.0) * env([(0, 0), (0.1, 1), (0.25, 0.8), (0.34, 0)], mm)
    place(move, swish, 0.03, 1.3)
    place(move, chime(1174.7, 0.5, 0.18), 0.12, 0.18)
    place(move, chime(1760.0, 0.45, 0.15), 0.17, 0.14)
    place(move, _poof(rng, 0.3, 0.8), 0.36)
    return {"voice": voice, "move": move}


def monkey_clone_pop(rng: np.random.Generator) -> Stems:
    """A decoy popped by a hit: a soft poof with a tiny "tik" of hairs scattering."""
    total = 0.4
    move = silence(total)
    place(move, noise_burst(rng, 0.02, 2500, 8000, 0.005), 0.0, 0.4)
    place(move, _poof(rng, 0.35), 0.01)
    return {"voice": silence(total), "move": move}


def monkey_staff(rng: np.random.Generator) -> Stems:
    """The staff strike from the Hair Clone: the Monkey King's staff shoots out to
    full length and snaps back. A wooden "tok" as it leaves the paw, a metallic
    zing rising fast (a bar tone gliding D5 -> D6 with a 2.76x partial, over band
    noise sweeping 1.2 -> 4 kHz), golden D6/A6 chimes at full length (the clone
    spin's shimmer), a short hold, then a falling swish and a dry snap-back click.
    No voice."""
    total = 0.32
    extend, hold_end = 0.09, 0.19                  # full length at 90 ms, snaps back from 190 ms
    move = silence(total)
    place(move, noise_burst(rng, 0.03, 900, 3200, 0.005), 0.0, 0.55)              # wooden tok off the paw
    n = n_of(extend + 0.06)
    f = curve([(0, NOTE["D5"]), (extend, NOTE["D6"]), (extend + 0.06, NOTE["D6"])], n, log=True)
    phase = 2 * np.pi * np.cumsum(f) / SR
    bar = np.sin(phase) + 0.45 * np.sin(2.76 * phase) + 0.18 * np.sin(5.40 * phase)
    zing = bar * env([(0, 0), (0.004, 0.5), (extend, 1.0), (extend + 0.06, 0)], n)
    place(move, zing, 0.0, 0.42)
    place(move, whoosh(rng, extend + 0.03, [(0, 1200), (extend, 4000), (extend + 0.03, 3600)],
                       [(0, 0), (extend * 0.8, 1.0), (extend + 0.03, 0)], q=3.5), 0.0, 1.1)
    place(move, chime(NOTE["D6"], 0.22, 0.07), extend, 0.3)
    place(move, chime(NOTE["A6"], 0.2, 0.06), extend + 0.025, 0.22)
    back = 0.05
    place(move, whoosh(rng, back, [(0, 4000), (back, 1500)], [(0, 0), (0.015, 1.0), (back, 0)], q=3.0),
          hold_end, 0.7)
    place(move, noise_burst(rng, 0.025, 2000, 6500, 0.004), hold_end + back, 1.3)  # snap-back click
    place(move, noise_burst(rng, 0.03, 700, 2200, 0.006), hold_end + back, 0.7)   # its wooden body
    return {"voice": silence(total), "move": move}


def _swirl(rng: np.random.Generator, length: float, turns: float, lo: float, hi: float) -> np.ndarray:
    """Air whirled round: band noise whose centre sweeps up and down `turns`
    times, swelling and fading (a dancer's pirouette, a ribbon twirled)."""
    n = n_of(length)
    t = times(length)
    centre = lo * (hi / lo) ** (0.5 - 0.5 * np.cos(2 * np.pi * turns * t / length))
    return svf(noise(rng, n), centre, 2.5) * env([(0, 0), (length * 0.3, 1.0), (length * 0.75, 0.8), (length, 0)], n)


def crane_signature(rng: np.random.Generator) -> Stems:
    """Lotus Dance: a soft, flute-like crane call ("hoo-ooh", f0 400 -> 460 -> 430 Hz,
    breathy and pure) as she rises onto one leg, a pirouette's swirl of air and
    wind chimes climbing D5 F5 A5 D6 as the petals open."""
    total = 0.95
    voice = silence(total)
    g = n_of(0.42)
    f0 = curve([(0, 400), (0.1, 460), (0.3, 445), (0.42, 430)], g, log=True)
    call = formant_voice(f0, vowel_track([(0, "u"), (0.15, "o"), (0.42, "u")], g, 1.25, bws=(110, 150, 240)),
                         rng, tilt=1.1, jitter=0.006, breath=0.45)
    call *= 1 + 0.08 * np.sin(2 * np.pi * 5.5 * times(0.42))               # a singer's vibrato
    place(voice, call * env([(0, 0), (0.06, 1.0), (0.3, 0.85), (0.42, 0)], g), 0.0)
    move = silence(total)
    place(move, _swirl(rng, 0.7, 2.0, 600, 2600), 0.15, 0.35)
    for k, (note, at) in enumerate([("D5", 0.3), ("F5", 0.4), ("A5", 0.5), ("D6", 0.6)]):
        place(move, chime(NOTE[note], 0.45, 0.2), at, 0.16 + 0.02 * k)
    return {"voice": voice, "move": move}


def crane_lotus_counter(rng: np.random.Generator) -> Stems:
    """The Lotus Dance turns a strike back: the dancer's swirl catches it ("fwoosh"
    whirling up), a bright temple-bell ping on A5 with a D6 shimmer, a light "hah"
    (f0 440 Hz) and the striker spun away on a falling whistle of air."""
    total = 0.75
    voice = silence(total)
    m = n_of(0.1)
    hah = formant_voice(curve([(0, 450), (0.1, 420)], m, log=True), vowel_track([(0, "a"), (0.1, "a")], m, 1.2),
                        rng, tilt=1.0, jitter=0.01, breath=0.5)
    place(voice, hah * env([(0, 0), (0.01, 1), (0.06, 0.6), (0.1, 0)], m), 0.05, 0.6)
    move = silence(total)
    place(move, _swirl(rng, 0.45, 1.5, 500, 3000), 0.0, 0.8)
    place(move, chime(NOTE["A5"], 0.6, 0.22), 0.04, 0.35)
    place(move, chime(NOTE["D6"], 0.55, 0.18), 0.07, 0.22)
    place(move, whoosh(rng, 0.3, [(0, 2400), (0.3, 700)], [(0, 0), (0.05, 1), (0.3, 0)], q=2.0), 0.3, 0.5)
    return {"voice": voice, "move": move}


def _glove_pop(rng: np.random.Generator) -> np.ndarray:
    """A boxing glove popping out of the pouch: a cork-like pop (a short resonant
    ping bending up) with a puff of air."""
    t = times(0.08)
    f = 600 * (1 + 0.8 * (1 - np.exp(-t / 0.01)))
    pop = np.sin(2 * np.pi * np.cumsum(f) / SR) * attack_decay(t, 0.0005, 0.012)
    return pop + 0.4 * noise_burst(rng, 0.08, 800, 5000, 0.01)


def _thwack(rng: np.random.Generator, gain: float = 1.0) -> np.ndarray:
    """A padded glove landing: a fat leather smack over a low body thud."""
    out = np.zeros(n_of(0.25))
    smack = noise_burst(rng, 0.06, 250, 3500, 0.01)
    out[:len(smack)] += 1.1 * smack
    th = thump(210, 85, 0.25, 0.05)
    out[:len(th)] += 0.9 * th
    return out * gain


def kangaroo_signature(rng: np.random.Generator) -> Stems:
    """Pouch Punch: two pops as the big red gloves spring out of the pouch, a glove
    bump, and an eager kid's "yeah-ha!" (f0 330 -> 400, then a bright 450 Hz "ha")."""
    total = 0.75
    voice = silence(total)
    m = n_of(0.2)
    yeah = formant_voice(curve([(0, 330), (0.12, 410), (0.2, 390)], m, log=True),
                         vowel_track([(0, "i"), (0.06, "e"), (0.2, "a")], m, 1.1), rng, tilt=0.85, jitter=0.02,
                         breath=0.3)
    place(voice, yeah * env([(0, 0), (0.015, 1), (0.15, 0.85), (0.2, 0)], m), 0.2)
    m = n_of(0.11)
    ha = formant_voice(curve([(0, 450), (0.11, 430)], m, log=True), vowel_track([(0, "a"), (0.11, "a")], m, 1.1),
                       rng, tilt=0.85, jitter=0.02, breath=0.3)
    place(voice, ha * env([(0, 0), (0.01, 1), (0.07, 0.7), (0.11, 0)], m), 0.45, 0.9)
    move = silence(total)
    place(move, _glove_pop(rng), 0.0, 0.8)
    place(move, _glove_pop(rng), 0.07, 0.7)
    place(move, _thwack(rng, 0.4), 0.15)                                   # gloves bumped together
    place(move, _thwack(rng, 0.35), 0.24)
    return {"voice": voice, "move": move}


def kangaroo_punch(rng: np.random.Generator) -> Stems:
    """One jab of Pouch Punch: a quick swish, a padded glove thwack and a tiny
    "hup" (f0 380 Hz). The client varies the pitch per jab."""
    total = 0.32
    voice = silence(total)
    m = n_of(0.06)
    hup = formant_voice(curve([(0, 390), (0.06, 360)], m, log=True), vowel_track([(0, "ʌ"), (0.06, "u")], m, 1.05),
                        rng, tilt=0.9, breath=0.4)
    place(voice, hup * env([(0, 0), (0.006, 1), (0.04, 0.7), (0.06, 0)], m), 0.0, 0.45)
    move = silence(total)
    place(move, whoosh(rng, 0.05, [(0, 900), (0.05, 3000)], [(0, 0), (0.04, 1), (0.05, 0)], q=1.4), 0.0, 0.5)
    place(move, _thwack(rng), 0.045)
    return {"voice": voice, "move": move}


def kangaroo_kick(rng: np.random.Generator) -> Stems:
    """The double kick that ends Pouch Punch: a boing of the tail taking the weight,
    a "hi-YAH!" (f0 340 -> 440 Hz) and two hard foot thumps, one on the other."""
    total = 0.7
    voice = silence(total)
    for at, length, fa, fb, v, gain in [(0.0, 0.07, 340, 360, "i", 0.6), (0.09, 0.16, 430, 380, "a", 1.0)]:
        m = n_of(length)
        call = formant_voice(curve([(0, fa), (length, fb)], m, log=True), vowel_track([(0, v), (length, "a")], m, 1.05),
                             rng, tilt=0.8, growl=0.25, breath=0.35)
        place(voice, call * env([(0, 0), (0.008, 1), (length * 0.6, 0.9), (length, 0)], m), at, gain)
    move = silence(total)
    place(move, _boing(0.25, 120, 260, 12.0), 0.0, 0.3)
    for at, gain in [(0.13, 0.9), (0.2, 1.1)]:
        place(move, noise_burst(rng, 0.07, 400, 4000, 0.012), at, gain)
        place(move, thump(190, 70, 0.3, 0.07), at, gain)
    return {"voice": voice, "move": move}


# --- Light -------------------------------------------------------------------------

def _squeak(rng: np.random.Generator, length: float, pts: list[tuple[float, float]], scale: float) -> np.ndarray:
    m = n_of(length)
    f0 = curve(pts, m, log=True)
    sq = formant_voice(f0, vowel_track([(0, "i"), (length, "e")], m, scale, bws=(300, 400, 600)), rng,
                       tilt=1.4, jitter=0.01, max_freq=15000)
    return sq * env([(0, 0), (0.006, 1), (length * 0.6, 0.85), (length, 0)], m)


def rabbit_signature(rng: np.random.Generator) -> Stems:
    """Burrow: a sharp squeak (f0 1300 -> 1700 -> 1450 Hz) and a frantic dirt-dig
    scrabble that sinks out of earshot as the rabbit goes under."""
    total = 0.62
    voice = silence(total)
    place(voice, _squeak(rng, 0.13, [(0, 1300), (0.05, 1700), (0.13, 1450)], 2.8), 0.0)
    move = silence(total)
    at = 0.1
    k = 0
    while at < 0.58:
        bright = 1 - (at - 0.1) / 0.6                                     # going under: duller
        place(move, noise_burst(rng, 0.03, 300, 1500 + 4500 * bright, 0.006), at, 0.6 * bright + 0.2)
        place(move, noise_burst(rng, 0.04, 150, 800, 0.01), at + 0.005, 0.4 * bright)
        at += 0.028 + 0.012 * rng.random() + (0.008 if k % 2 else 0.0)
        k += 1
    return {"voice": voice, "move": move}


def mouse_signature(rng: np.random.Generator) -> Stems:
    """Cheesy Scurry: a startled "eek!" and rapid panicky squeaks (f0 2600-3400
    Hz) over 2 s of tiny, frantic pattering feet that stumble now and then and
    trail off as the scurry ends (the client plays it as the scurry starts)."""
    total = 2.1
    voice = silence(total)
    for at, length, fa, fb, g in [(0.0, 0.07, 2700, 3400, 1.0), (0.1, 0.045, 2800, 3300, 0.8),
                                  (0.17, 0.05, 2700, 3100, 0.8), (0.3, 0.06, 2900, 3300, 0.7),
                                  (0.82, 0.05, 2900, 3400, 0.55), (0.9, 0.04, 2800, 3200, 0.5),
                                  (1.42, 0.06, 3000, 3400, 0.45)]:
        place(voice, _squeak(rng, length, [(0, fa), (length, fb)], 4.5), at, g)
    move = silence(total)
    at = 0.06
    k = 0
    while at < 2.0:
        fade_out = min(1.0, (2.0 - at) / 0.45)
        place(move, noise_burst(rng, 0.012, 2500, 9000, 0.0018), at, (0.35 + 0.2 * rng.random()) * fade_out)
        place(move, thump(900, 500, 0.02, 0.004), at, 0.15 * fade_out)
        at += 0.021 + 0.008 * rng.random()
        k += 1
        if k % 17 == 0:
            at += 0.05  # a stumble
    return {"voice": voice, "move": move}


FROG_FORMANTS = [(1400, 350, 1.0), (2600, 450, 0.7), (3800, 600, 0.35)]


def _croak(rng: np.random.Generator, length: float, pts: list[tuple[float, float]], pulse: float = 42.0) -> np.ndarray:
    """A frog croak: a buzzy voice chopped into rapid pulses (the vocal sac rattle)."""
    m = n_of(length)
    f0 = curve(pts, m, log=True)
    buzz = formant_voice(f0, FROG_FORMANTS, rng, tilt=0.5, jitter=0.02)
    t = times(length)
    pulses = np.clip(np.sin(2 * np.pi * pulse * t), 0, 1) ** 0.6
    return buzz * pulses * env([(0, 0), (0.008, 1), (length * 0.6, 0.8), (length, 0)], m)


def frog_signature(rng: np.random.Generator) -> Stems:
    """Tongue Lash: a "ribb-it" croak (f0 ~700-780 Hz, pulsed) and a stretchy tongue
    "thwip": a rubbery zip out, a wet smack and a snap back."""
    total = 0.72
    voice = silence(total)
    place(voice, _croak(rng, 0.12, [(0, 700), (0.12, 760)]), 0.0)
    place(voice, _croak(rng, 0.08, [(0, 780), (0.08, 720)], 55.0), 0.15, 0.8)
    move = silence(total)
    m = n_of(0.2)
    zip_out = osc(curve([(0, 350), (0.2, 2400)], m, log=True), m) * env([(0, 0), (0.02, 1), (0.2, 0.6)], m)
    zip_out *= 1 + 0.4 * np.sin(2 * np.pi * 60 * times(0.2))             # rubbery wobble
    place(move, zip_out, 0.27, 0.45)
    place(move, noise_burst(rng, 0.06, 500, 3000, 0.01), 0.47, 0.9)       # wet smack
    m = n_of(0.16)
    snap = osc(curve([(0, 2000), (0.16, 300)], m, log=True), m) * env([(0, 0.8), (0.16, 0)], m)
    place(move, snap, 0.5, 0.35)
    return {"voice": voice, "move": move}


def _quack(rng: np.random.Generator, length: float, pts: list[tuple[float, float]]) -> np.ndarray:
    """A duck quack: a harsh nasal buzz with a rising "w-aa" second formant."""
    m = n_of(length)
    f0 = curve(pts, m, log=True)
    f2 = curve([(0, 1100), (length * 0.4, 1800), (length, 1500)], m, log=True)
    q = formant_voice(f0, [(900, 250, 1.0), (f2, 300, 1.0), (3000, 500, 0.5)], rng, tilt=0.3, jitter=0.03,
                      growl=0.4, growl_rate=80)
    return saturate(q * env([(0, 0), (0.01, 1), (length * 0.7, 0.9), (length, 0)], m), 2.0)


def duck_signature(rng: np.random.Generator) -> Stems:
    """Umbrella Glide: a loud, indignant quack (f0 ~720 Hz), the umbrella
    snapping open ("fwump": a cloth swell and a pop), two flaps as she lifts, and
    an airy floating whistle sliding gently D6 -> A5."""
    total = 1.0
    voice = silence(total)
    place(voice, _quack(rng, 0.17, [(0, 700), (0.17, 750)]), 0.0)
    move = silence(total)
    n = n_of(0.16)
    fwump = svf(noise(rng, n), curve([(0, 300), (0.16, 1400)], n, log=True), 1.2) * env([(0, 0), (0.12, 1), (0.16, 0)], n)
    place(move, fwump, 0.12, 0.9)
    place(move, noise_burst(rng, 0.03, 300, 2500, 0.008), 0.28, 0.9)
    place(move, thump(220, 140, 0.08, 0.02), 0.28, 0.4)
    for k, at in enumerate([0.32, 0.43]):
        place(move, noise_burst(rng, 0.09, 400, 3500, 0.025, attack=0.02), at, 0.5 - 0.1 * k)
    m = n_of(0.6)
    whistle = osc(curve([(0, 1174.7), (0.6, 880.0)], m, log=True), m) * env([(0, 0), (0.15, 1), (0.6, 0)], m)
    place(move, whistle + 0.3 * whoosh(rng, 0.6, [(0, 1500), (0.6, 900)], [(0, 0), (0.2, 1), (0.6, 0)], q=2.0),
          0.38, 0.12)
    return {"voice": voice, "move": move}


def duck_scold(rng: np.random.Generator) -> Stems:
    """Umbrella Glide's landing whack: Auntie Yaya scolds, a sharp "QUACK!" and
    a lower, tutting "quack-quack" (f0 680-800 Hz)."""
    total = 0.62
    voice = silence(total)
    place(voice, _quack(rng, 0.16, [(0, 800), (0.06, 860), (0.16, 760)]), 0.0)
    place(voice, _quack(rng, 0.08, [(0, 700), (0.08, 660)]), 0.3, 0.75)
    place(voice, _quack(rng, 0.09, [(0, 690), (0.09, 640)]), 0.42, 0.7)
    return {"voice": voice, "move": silence(total)}


def frog_smash(rng: np.random.Generator) -> Stems:
    """Ping-Pong Smash: Lily-Za's croaky "hup-HA!" (pulsed, f0 ~650-820 Hz) as
    the paddle swings (the ball's 'pok' is the sfx pingpong_pok)."""
    total = 0.34
    voice = silence(total)
    place(voice, _croak(rng, 0.05, [(0, 650), (0.05, 690)], 50.0), 0.0, 0.6)
    place(voice, _croak(rng, 0.14, [(0, 760), (0.04, 820), (0.14, 700)], 38.0), 0.08)
    return {"voice": voice, "move": silence(total)}


# --- Ring-out cries -----------------------------------------------------------------

def _falling(rng: np.random.Generator, length: float, f0_pts: list[tuple[float, float]],
             vowels: list[tuple[float, str]], scale: float, wobble: float = 0.04, **voice_args) -> np.ndarray:
    """A falling cry: the pitch slides down while a comic vibrato grows."""
    m = n_of(length)
    t = times(length)
    f0 = curve(f0_pts, m, log=True) * (1 + wobble * (t / length) * np.sin(2 * np.pi * 7.0 * t))
    cry = formant_voice(f0, vowel_track(vowels, m, scale), rng, **voice_args)
    return cry * env([(0, 0), (0.02, 1), (length * 0.75, 0.85), (length, 0)], m)


def _fall_away(x: np.ndarray, start_cut: float, end_cut: float) -> np.ndarray:
    d = len(x) / SR
    return distance(x, [(0, start_cut), (d * 0.4, start_cut), (d, end_cut)], [(0, 1), (d * 0.4, 1), (d, 0.35)])


def panda_ring_out(rng: np.random.Generator) -> Stems:
    """A big "wooaah-oh" sliding from 150 Hz to 70 Hz, dropping away."""
    v = _falling(rng, 0.9, [(0, 140), (0.12, 150), (0.9, 70)], [(0, "u"), (0.25, "a"), (0.9, "o")], 1.0,
                 tilt=0.9, growl=0.2, breath=0.2)
    return {"voice": _fall_away(v, 6000, 1200)}


def bear_ring_out(rng: np.random.Generator) -> Stems:
    """A groaning "rrroooar?" from 100 Hz down to 55 Hz, rough and wobbling."""
    v = _falling(rng, 0.9, [(0, 95), (0.1, 105), (0.9, 55)], [(0, "a"), (0.4, "o"), (0.9, "u")], 0.95,
                 wobble=0.06, tilt=0.8, growl=0.7, growl_rate=40, breath=0.3, jitter=0.03)
    return {"voice": _fall_away(saturate(v, 1.8), 5000, 900)}


def rhino_ring_out(rng: np.random.Generator) -> Stems:
    """A startled snort, then a honking "hwoooo" sliding from 130 Hz to 60 Hz."""
    total = 0.9
    out = silence(total)
    m = n_of(0.08)
    hiss = noise(rng, m)
    snort = (svf(hiss, 420, 3.0) + 0.7 * svf(hiss, 1150, 4.0)) * env([(0, 0), (0.006, 1), (0.08, 0)], m)
    place(out, snort / np.std(snort) * 0.15, 0.0)
    v = _falling(rng, 0.78, [(0, 125), (0.08, 132), (0.78, 60)], [(0, "u"), (0.3, "o"), (0.78, "u")], 0.9,
                 tilt=0.7, growl=0.5, growl_rate=55, breath=0.2)
    place(out, v / np.max(np.abs(v)), 0.1)
    return {"voice": _fall_away(out, 6000, 1000)}


def elephant_ring_out(rng: np.random.Generator) -> Stems:
    """A deflating trumpet: a short blast that sags from 220 Hz to 110 Hz with a
    sad-trombone wobble."""
    n = n_of(0.95)
    t = times(0.95)
    f0 = curve([(0, 200), (0.06, 222), (0.25, 210), (0.95, 105)], n, log=True)
    f0 *= 1 + 0.03 * np.clip((t - 0.3) / 0.4, 0, 1) * np.sin(2 * np.pi * 6.0 * t)
    amp = env([(0, 0), (0.04, 1.0), (0.3, 0.8), (0.95, 0)], n)
    return {"voice": _fall_away(_trumpet(rng, f0, amp, 0.25), 7000, 1500)}


def tiger_ring_out(rng: np.random.Generator) -> Stems:
    """A yowling "rawr-ooow" from 350 Hz down to 190 Hz."""
    v = _falling(rng, 0.85, [(0, 320), (0.1, 350), (0.85, 190)], [(0, "a"), (0.35, "a"), (0.85, "u")], 1.0,
                 tilt=0.8, growl=0.6, growl_rate=50, breath=0.4, jitter=0.03)
    return {"voice": _fall_away(saturate(v, 1.8), 7000, 1500)}


def monkey_ring_out(rng: np.random.Generator) -> Stems:
    """A screechy "ooh-ooh-eeaaah!" falling from 560 Hz to 230 Hz."""
    total = 0.95
    out = silence(total)
    for at, length, fa in [(0.0, 0.09, 470), (0.11, 0.09, 500)]:
        m = n_of(length)
        hoot = formant_voice(curve([(0, fa), (length, fa * 1.08)], m, log=True),
                             vowel_track([(0, "u"), (length, "u")], m, 1.15), rng, tilt=0.9, jitter=0.02)
        place(out, hoot * env([(0, 0), (0.01, 1), (length, 0)], m), at, 0.8)
    v = _falling(rng, 0.7, [(0, 540), (0.08, 560), (0.7, 230)], [(0, "i"), (0.12, "a"), (0.7, "a")], 1.15,
                 wobble=0.06, tilt=0.8, jitter=0.02, breath=0.15)
    place(out, v / np.max(np.abs(v)) * np.max(np.abs(out)) * 1.2, 0.23)
    return {"voice": _fall_away(out, 8000, 1500)}


def crane_ring_out(rng: np.random.Generator) -> Stems:
    """A long bugled "krroooo" sliding from 460 Hz to 230 Hz, rattle and all."""
    v = _falling(rng, 0.9, [(0, 440), (0.08, 460), (0.9, 230)], [(0, "u"), (0.15, "a"), (0.9, "o")], 1.25,
                 tilt=0.6, growl=0.3, growl_rate=45)
    v *= 1 + 0.35 * np.sin(2 * np.pi * 22 * times(0.9))
    return {"voice": _fall_away(v, 8000, 1500)}


def kangaroo_ring_out(rng: np.random.Generator) -> Stems:
    """A bouncy "hoh! whoa-oa-oaaa" stepping down from 340 Hz to 190 Hz, a spring
    'boing' of the tail between each step as it tumbles away."""
    total = 0.95
    out = silence(total)
    steps = [(0.0, 0.08, 320, 345, "o", "o", 0.7), (0.12, 0.16, 330, 290, "u", "a", 1.0),
             (0.34, 0.16, 285, 250, "u", "a", 0.9), (0.56, 0.36, 245, 190, "u", "o", 0.85)]
    for at, length, fa, fb, v1, v2, gain in steps:
        m = n_of(length)
        call = formant_voice(curve([(0, fa), (length, fb)], m, log=True), vowel_track([(0, v1), (length, v2)], m, 1.05),
                             rng, tilt=0.8, growl=0.2, breath=0.35)
        place(out, call * env([(0, 0), (0.008, 1), (length * 0.7, 0.85), (length, 0)], m), at, gain)
    b = n_of(0.16)
    tb = times(0.16)
    for k, at in enumerate([0.08, 0.29, 0.51]):
        f = NOTE["D4"] * 2 ** (-k * 5 / 12) * (1 + 0.3 * np.sin(2 * np.pi * 18 * tb) * decay(tb, 0.06))
        place(out, osc(f, b) * attack_decay(tb, 0.003, 0.05), at, 0.08)
    return {"voice": _fall_away(out, 7000, 1500)}


def rabbit_ring_out(rng: np.random.Generator) -> Stems:
    """A thin "eeeeee!" squeal sliding from 1800 Hz to 750 Hz."""
    m = n_of(0.8)
    t = times(0.8)
    f0 = curve([(0, 1650), (0.06, 1800), (0.8, 750)], m, log=True) * (1 + 0.05 * (t / 0.8) * np.sin(2 * np.pi * 9 * t))
    v = formant_voice(f0, vowel_track([(0, "i"), (0.8, "e")], m, 2.8, bws=(300, 400, 600)), rng, tilt=1.4,
                      max_freq=15000)
    v *= env([(0, 0), (0.01, 1), (0.6, 0.85), (0.8, 0)], m)
    return {"voice": _fall_away(v, 12000, 3000)}


def mouse_ring_out(rng: np.random.Generator) -> Stems:
    """A tiny, very fast-wobbling squeal "eek-eeeee" from 3400 Hz to 1500 Hz."""
    total = 0.75
    out = silence(total)
    place(out, _squeak(rng, 0.05, [(0, 3000), (0.05, 3400)], 4.5), 0.0)
    m = n_of(0.65)
    t = times(0.65)
    f0 = curve([(0, 3300), (0.65, 1500)], m, log=True) * (1 + 0.07 * np.sin(2 * np.pi * 14 * t))
    v = formant_voice(f0, vowel_track([(0, "i"), (0.65, "i")], m, 4.5, bws=(300, 400, 600)), rng, tilt=1.4,
                      max_freq=16000)
    place(out, v * env([(0, 0), (0.01, 1), (0.5, 0.8), (0.65, 0)], m), 0.08, 0.9)
    return {"voice": _fall_away(out, 14000, 4000)}


def frog_ring_out(rng: np.random.Generator) -> Stems:
    """A croaking "ribbiiiit" that sags from 860 Hz to 420 Hz, its pulses slowing
    down like a wind-up toy running out."""
    length = 0.85
    m = n_of(length)
    t = times(length)
    f0 = curve([(0, 820), (0.06, 860), (length, 420)], m, log=True)
    buzz = formant_voice(f0, FROG_FORMANTS, rng, tilt=0.5, jitter=0.02)
    rate = curve([(0, 45), (length, 14)], m)
    pulses = np.clip(np.sin(2 * np.pi * np.cumsum(rate) / SR), 0, 1) ** 0.6
    v = buzz * pulses * env([(0, 0), (0.01, 1), (0.6, 0.85), (length, 0)], m)
    return {"voice": _fall_away(v, 9000, 2000)}


def duck_ring_out(rng: np.random.Generator) -> Stems:
    """Panicked quacks that slide down (860 -> 420 Hz) over frantic wing flaps."""
    total = 0.95
    voice = silence(total)
    for at, length, fa, fb, gain in [(0.0, 0.13, 860, 800, 1.0), (0.16, 0.13, 760, 660, 0.9),
                                     (0.33, 0.45, 640, 420, 0.85)]:
        place(voice, _quack(rng, length, [(0, fa), (length, fb)]), at, gain)
    move = silence(total)
    at = 0.05
    while at < 0.8:
        place(move, noise_burst(rng, 0.06, 400, 3500, 0.015, attack=0.012), at, 0.35)
        at += 0.07 + 0.02 * rng.random()
    return {"voice": _fall_away(voice, 9000, 2000), "move": _fall_away(move, 9000, 2000)}


# --- Princess Sparkle (unicorn, Medium) ---------------------------------------------
# A vain, dramatic diva: every call is a horse whinny sung like an opera star.
# The whinny is a bright, nasal formant buzz whose pitch and level tremble fast
# (the horse's "shake"), with a quieter second voice a little under a fifth below
# (horses whinny on two pitches at once), and an operatic vibrato on held notes.
# Held notes sit on the key's notes (F4 G4 A4 C5 D5). Her move sounds (horn pokes,
# dash, Horn Beam, heart, unlock sparkle) are sound effects, not voice.

UNICORN_SCALE = 1.2                       # formant scale: a slim, bright muzzle
UNICORN_NASAL = (3100.0, 600.0, 0.3)       # a fixed nasal ring over the vowels


def _neigh(rng: np.random.Generator, length: float, f0_pts: list[tuple[float, float]],
           vowels: list[tuple[float, str]], shake_pts: list[tuple[float, float]] = ((0, 0.0),),
           shake_rate: float = 20.0, vibrato: float = 0.0, vib_rate: float = 5.6, second: float = 0.3,
           shape: list[tuple[float, float]] | None = None, **voice_args) -> np.ndarray:
    """One whinny phrase: f0 along f0_pts (Hz), vowels gliding, a fast tremble of
    pitch and level (`shake_pts` 0..1 depth over time, at `shake_rate` Hz), an
    opera vibrato (`vibrato` = depth as a ratio) and a second voice at 0.69 x f0."""
    m = n_of(length)
    t = times(length)
    depth = curve(list(shake_pts), m)
    shake = np.sin(2 * np.pi * shake_rate * t)
    f0 = curve(f0_pts, m, log=True) * (1 + 0.035 * depth * shake) * (1 + vibrato * np.sin(2 * np.pi * vib_rate * t))
    formants = vowel_track(vowels, m, UNICORN_SCALE, bws=(110, 150, 260)) + [UNICORN_NASAL]
    args = {"tilt": 0.75, "jitter": 0.012, "breath": 0.25, "growl": 0.1, "growl_rate": 60}
    args.update(voice_args)
    v = formant_voice(f0, formants, rng, **args)
    if second:
        v += second * formant_voice(f0 * 0.69, formants, rng, tilt=1.0, jitter=0.02)
    v *= 1 - 0.45 * depth * (0.5 - 0.5 * shake)
    shape = shape or [(0, 0), (0.015, 1.0), (length * 0.75, 0.85), (length, 0)]
    return v * env(shape, m)


def _snort(rng: np.random.Generator, length: float, flutter: float = 32.0) -> np.ndarray:
    """A horse's fluttering blow through the nostrils: nasal band noise rattled
    at `flutter` Hz (the lips and nostrils flapping), unit standard deviation."""
    m = n_of(length)
    t = times(length)
    hiss = noise(rng, m)
    s = svf(hiss, 650, 2.5) + 0.8 * svf(hiss, 1500, 3.0) + 0.3 * svf(hiss, 3200, 2.0)
    s *= 0.55 + 0.45 * np.sin(2 * np.pi * flutter * t) ** 2
    s *= env([(0, 0), (0.01, 1), (length * 0.4, 0.8), (length, 0)], m)
    return s / (np.std(s) + 1e-12)


def _clop(rng: np.random.Generator, pitch: float = 1.0) -> np.ndarray:
    """A neat little hoof clop on boards: a hollow knock and a click."""
    t = times(0.09)
    n = len(t)
    knock = osc(820 * pitch, n) * decay(t, 0.012) + 0.6 * osc(1370 * pitch, n) * decay(t, 0.007)
    knock += 0.5 * osc(240 * pitch, n) * decay(t, 0.02)
    return (knock + 0.5 * noise_burst(rng, 0.09, 1500, 7000, 0.004)) * np.clip(t / 0.0015, 0, 1)


def _mwah(rng: np.random.Generator) -> np.ndarray:
    """A diva's air kiss: a wet lip smack and a pouting "mwah~" (f0 400 -> 470 Hz)."""
    out = silence(0.4)
    place(out, noise_burst(rng, 0.025, 1200, 7000, 0.004), 0.0, 0.6)
    place(out, thump(500, 300, 0.03, 0.006), 0.0, 0.25)
    m = n_of(0.3)
    f0 = curve([(0, 400), (0.12, 470), (0.3, 440)], m, log=True) * (1 + 0.025 * np.sin(2 * np.pi * 5.6 * times(0.3)))
    wah = formant_voice(f0, vowel_track([(0, "u"), (0.06, "a"), (0.3, "a")], m, UNICORN_SCALE) + [UNICORN_NASAL],
                        rng, tilt=0.85, breath=0.4, jitter=0.01)
    place(out, wah * env([(0, 0), (0.02, 1.0), (0.18, 0.7), (0.3, 0)], m), 0.03, 0.8)
    return out


def unicorn_signature(rng: np.random.Generator) -> Stems:
    """Horn Beam: Princess Sparkle rears up and sings it. A sharp diva gasp, then
    a whinny that scoops up to a held, trembling D5 with opera vibrato and drops
    to a commanding "HAH!" on A4 as the beam fires; hind hooves clop as she rears
    and her mane swishes."""
    total = 1.05
    voice = silence(total)
    n = n_of(0.1)
    gasp = svf(noise(rng, n), curve([(0, 1200), (0.1, 3200)], n, log=True), 1.5) * env([(0, 0), (0.08, 1), (0.1, 0)], n)
    place(voice, gasp / np.std(gasp) * 0.05, 0.0)
    place(voice, _neigh(rng, 0.62, [(0, 360), (0.08, 520), (0.15, 587), (0.45, 580), (0.62, 523)],
                        [(0, "i"), (0.12, "i"), (0.3, "e"), (0.62, "a")],
                        shake_pts=[(0, 0), (0.15, 0.3), (0.35, 0.9), (0.62, 1.0)], shake_rate=19.0,
                        vibrato=0.02, shape=[(0, 0), (0.02, 0.8), (0.15, 1.0), (0.5, 0.9), (0.62, 0.5)]), 0.09)
    place(voice, _neigh(rng, 0.3, [(0, 470), (0.05, 440), (0.3, 430)], [(0, "a"), (0.3, "a")],
                        vibrato=0.025, second=0.2, breath=0.4,
                        shape=[(0, 0), (0.012, 1.0), (0.12, 0.8), (0.3, 0)]), 0.72, 0.95)
    move = silence(total)
    place(move, _clop(rng, 1.0), 0.03, 0.45)
    place(move, _clop(rng, 0.93), 0.14, 0.5)
    place(move, whoosh(rng, 0.3, [(0, 600), (0.18, 2600), (0.3, 1500)], [(0, 0), (0.15, 1), (0.3, 0)]), 0.2, 0.22)
    return {"voice": voice, "move": move}


def unicorn_ring_out(rng: np.random.Generator) -> Stems:
    """An outraged gasp "HAH?!" (f0 480 -> 560 Hz), then a fainting operatic wail
    "aaa-ooooh" falling 520 -> 230 Hz as her vibrato swells and the whinny's shake
    takes over (a diva swooning off the stage)."""
    total = 0.95
    out = silence(total)
    place(out, _neigh(rng, 0.13, [(0, 480), (0.13, 560)], [(0, "a"), (0.13, "e")], second=0.15, breath=0.5,
                      shape=[(0, 0), (0.01, 1.0), (0.09, 0.8), (0.13, 0)]), 0.0, 0.85)
    place(out, _neigh(rng, 0.78, [(0, 500), (0.08, 523), (0.3, 440), (0.78, 230)],
                      [(0, "a"), (0.3, "a"), (0.55, "o"), (0.78, "u")],
                      shake_pts=[(0, 0), (0.35, 0.2), (0.78, 1.0)], shake_rate=16.0, vibrato=0.035, vib_rate=6.0,
                      breath=0.35), 0.16)
    return {"voice": _fall_away(out, 9000, 1600)}


def unicorn_unlock(rng: np.random.Generator) -> Stems:
    """The unlock fanfare's neigh: Princess Sparkle arrives. A grand whinny that
    soars up to D5, then steps down the key in trembling "hi-hi-hi-hiii" pulses
    (C5 A4 G4 F4, the Tiger call's falling answer), a satisfied fluttering blow
    through the nostrils and two dainty hoof stamps, in a little hall."""
    total = 1.6
    voice = silence(total)
    steps = [(0.0, 0.42, [(0, 380), (0.1, 560), (0.18, 587), (0.42, 587)], 0.02, 1.0),
             (0.42, 0.11, [(0, 523), (0.11, 523)], 0.0, 0.85),
             (0.53, 0.11, [(0, 440), (0.11, 440)], 0.0, 0.8),
             (0.64, 0.11, [(0, 392), (0.11, 392)], 0.0, 0.75),
             (0.75, 0.32, [(0, 349), (0.12, 349), (0.32, 320)], 0.015, 0.7)]
    for at, length, pts, vib, gain in steps:
        first = at == 0.0
        vowels = [(0, "i"), (length * 0.4, "e"), (length, "a")] if first else [(0, "i"), (length, "e")]
        shake = [(0, 0.0), (0.12, 0.2), (length, 0.8)] if first else [(0, 0.7), (length, 1.0)]
        place(voice, _neigh(rng, length + 0.02, pts + [(length + 0.02, pts[-1][1] * 0.96)], vowels,
                            shake_pts=shake, shake_rate=20.0, vibrato=vib,
                            shape=[(0, 0), (0.012, 1.0), (length * 0.8, 0.85), (length + 0.02, 0)]), at, gain)
    place(voice, _snort(rng, 0.3, 30.0), 1.12, 0.06)
    voice = room(voice, rng, 0.9, 0.22, 0.18, brightness=6000, early=[(0.019, 0.25), (0.031, 0.15)])
    move = silence(total)
    place(move, _clop(rng, 1.05), 1.32, 0.45)
    place(move, _clop(rng, 0.95), 1.43, 0.55)
    return {"voice": voice, "move": move}


def unicorn_win(rng: np.random.Generator) -> Stems:
    """Victory, take one: a triumphant whinny rising F4 -> C5 -> D5, held with a
    showy vibrato, then a smug little air kiss "mwah~" to her fans."""
    total = 1.3
    voice = silence(total)
    place(voice, _neigh(rng, 0.7, [(0, 349), (0.08, 392), (0.18, 523), (0.28, 587), (0.6, 587), (0.7, 560)],
                        [(0, "i"), (0.2, "i"), (0.45, "e"), (0.7, "a")],
                        shake_pts=[(0, 0), (0.25, 0.2), (0.5, 0.8), (0.7, 0.9)], shake_rate=20.0,
                        vibrato=0.025, shape=[(0, 0), (0.015, 1.0), (0.55, 0.9), (0.7, 0)]), 0.0)
    place(voice, _mwah(rng), 0.82, 0.75)
    return {"voice": voice, "move": silence(total)}


def unicorn_win_laugh(rng: np.random.Generator) -> Stems:
    """Victory, take two: a haughty diva laugh as a nicker, "ho-ho-ho-hooo~"
    climbing A4 C5 D5 and falling off with vibrato, then a dismissive snort
    "hmph!" (she tosses her mane)."""
    total = 1.25
    voice = silence(total)
    for at, f in [(0.0, 440), (0.11, 523), (0.22, 587)]:
        place(voice, _neigh(rng, 0.09, [(0, f * 0.97), (0.04, f * 1.02), (0.09, f * 0.98)], [(0, "o"), (0.09, "o")],
                            second=0.15, breath=0.45, shape=[(0, 0), (0.01, 1.0), (0.06, 0.7), (0.09, 0)]), at, 0.85)
    place(voice, _neigh(rng, 0.45, [(0, 600), (0.1, 587), (0.45, 440)], [(0, "o"), (0.2, "o"), (0.45, "u")],
                        shake_pts=[(0, 0.2), (0.45, 0.6)], shake_rate=14.0, vibrato=0.03, breath=0.4), 0.33)
    m = n_of(0.12)
    hmph = formant_voice(curve([(0, 330), (0.12, 280)], m, log=True),
                         [(300, 120, 1.0), (1100, 300, 0.25), UNICORN_NASAL], rng, tilt=1.2, breath=0.3)
    place(voice, hmph * env([(0, 0), (0.01, 1), (0.05, 0.6), (0.12, 0)], m), 0.9, 0.5)
    place(voice, _snort(rng, 0.14, 38.0), 0.92, 0.12)
    move = silence(total)
    place(move, whoosh(rng, 0.25, [(0, 700), (0.1, 2200), (0.25, 1100)], [(0, 0), (0.08, 1), (0.25, 0)]), 0.93, 0.18)
    return {"voice": voice, "move": move}


def unicorn_poke(rng: np.random.Generator) -> Stems:
    """A horn poke's effort: a short, prissy "hn!" (f0 420 -> 370 Hz) with a
    nasal close and a puff of breath. The client can vary the pitch per poke."""
    total = 0.24
    voice = silence(total)
    place(voice, _neigh(rng, 0.1, [(0, 420), (0.1, 370)], [(0, "ʌ"), (0.1, "u")], second=0.15, breath=0.4,
                        shape=[(0, 0), (0.006, 1.0), (0.05, 0.7), (0.1, 0)]), 0.0)
    place(voice, _snort(rng, 0.1, 40.0), 0.06, 0.04)
    return {"voice": voice, "move": silence(total)}


def unicorn_dash(rng: np.random.Generator) -> Stems:
    """The Combo's dash-through: a quick snort and a bright "hyaah!" (f0 400 ->
    523 -> 480 Hz) with a little whinny shake on the end."""
    total = 0.42
    voice = silence(total)
    place(voice, _snort(rng, 0.07, 45.0), 0.0, 0.07)
    place(voice, _neigh(rng, 0.3, [(0, 400), (0.07, 523), (0.3, 480)], [(0, "i"), (0.06, "a"), (0.3, "a")],
                        shake_pts=[(0, 0), (0.15, 0.3), (0.3, 0.8)], shake_rate=21.0, second=0.2, breath=0.35,
                        shape=[(0, 0), (0.01, 1.0), (0.18, 0.8), (0.3, 0)]), 0.05)
    return {"voice": voice, "move": silence(total)}


ANIMAL_SOUNDS: dict[str, Callable[[np.random.Generator], Stems]] = {}
for _a in ANIMALS:
    ANIMAL_SOUNDS[f"{_a}_signature"] = globals()[f"{_a}_signature"]
    ANIMAL_SOUNDS[f"{_a}_ring_out"] = globals()[f"{_a}_ring_out"]
ANIMAL_SOUNDS["monkey_clone_spin"] = monkey_clone_spin
ANIMAL_SOUNDS["monkey_clone_pop"] = monkey_clone_pop
ANIMAL_SOUNDS["monkey_staff"] = monkey_staff
ANIMAL_SOUNDS["panda_bounce"] = panda_bounce
ANIMAL_SOUNDS["bear_hook"] = bear_hook
ANIMAL_SOUNDS["bear_slap"] = bear_slap
ANIMAL_SOUNDS["rhino_stomp"] = rhino_stomp
ANIMAL_SOUNDS["duck_scold"] = duck_scold
ANIMAL_SOUNDS["frog_smash"] = frog_smash
ANIMAL_SOUNDS["tiger_bounce"] = tiger_bounce
ANIMAL_SOUNDS["tiger_pounce"] = tiger_pounce
ANIMAL_SOUNDS["crane_lotus_counter"] = crane_lotus_counter
ANIMAL_SOUNDS["kangaroo_punch"] = kangaroo_punch
ANIMAL_SOUNDS["kangaroo_kick"] = kangaroo_kick
ANIMAL_SOUNDS["unicorn_unlock"] = unicorn_unlock
ANIMAL_SOUNDS["unicorn_win"] = unicorn_win
ANIMAL_SOUNDS["unicorn_win_laugh"] = unicorn_win_laugh
ANIMAL_SOUNDS["unicorn_poke"] = unicorn_poke
ANIMAL_SOUNDS["unicorn_dash"] = unicorn_dash


# --- Gong ---------------------------------------------------------------------------

GONG_SECONDS = 2.5


def gong(rng: np.random.Generator) -> np.ndarray:
    """Big temple gong (stereo): a soft mallet thud, a D2/D3 fundamental pair that
    beats slowly and sags a little in pitch, and a dense cloud of inharmonic
    partials whose upper ones bloom after the strike (the gong 'shimmer')."""
    total = GONG_SECONDS
    n = n_of(total)
    t = times(total)
    chans = []
    partials = [(1.0, 1.0, 2.2), (1.0035, 0.6, 2.0), (2.0, 0.8, 1.8), (2.008, 0.5, 1.6),
                (1.52, 0.35, 1.3), (2.83, 0.4, 1.2), (3.41, 0.3, 1.0)]
    cloud = [(rng.uniform(4.0, 40.0), rng.uniform(0.05, 0.22), rng.uniform(0.35, 1.2), rng.uniform(0.08, 0.5))
             for _ in range(48)]
    for ch in range(2):
        crng = np.random.default_rng(1000 + ch)
        out = np.zeros(n)
        sag = 1 + 0.012 * np.exp(-t / 0.25)                          # pitch settles after the strike
        for ratio, amp, tc in partials:
            det = 1 + crng.uniform(-0.0008, 0.0008)
            out += amp * osc(NOTE["D2"] * ratio * det * sag, n, crng.uniform(0, 6.28)) * decay(t, tc)
        for ratio, amp, tc, bloom in cloud:
            det = 1 + crng.uniform(-0.002, 0.002)
            wob = 1 + 0.0015 * np.sin(2 * np.pi * crng.uniform(0.3, 1.2) * t)
            rise = 1 - np.exp(-t / bloom)
            out += amp * rise * osc(NOTE["D2"] * ratio * det * wob, n, crng.uniform(0, 6.28)) * decay(t, tc)
        out *= 1 + 0.12 * np.sin(2 * np.pi * 0.9 * t + ch)           # slow shimmer
        out *= np.clip(t / 0.006, 0, 1)
        mallet = fft_band(noise(crng, n_of(0.12)), 30, 400) * decay(times(0.12), 0.03)
        place(out, mallet, 0.0, 6.0)
        place(out, thump(90, 55, 0.4, 0.12), 0.0, 1.2)
        chans.append(out)
    wet = [room(c, np.random.default_rng(7 + i), 1.6, 0.45, 0.25, 3500) for i, c in enumerate(chans)]
    x = stereo(wet[0], wet[1])
    return fade(x, 0.003, 0.9)


# --- Speech engine: OpenAI gpt-audio via OpenRouter, with a cache of takes ---------------
#
# A take is one dry recording of exact text, read by SPEECH_MODEL in one voice and
# steered by a context (who speaks, at what moment, how fast). Each is fetched once
# and kept in TAKES_DIR (<key>.wav, 24 kHz mono, and an entry in manifest.json with
# the text, voice, context, transcript and date), keyed by a hash of model, voice,
# context and text: renders after that need no network and no key, and changing any
# of them fetches the line again. `--refetch NAME` fetches a clip's take anew.
# The returned transcript must match the text (TAKE_MATCH), or it is fetched again,
# up to TAKE_TRIES times, then the render stops and names the line.

SPEECH_MODEL = "openai/gpt-audio"
SPEECH_URL = "https://openrouter.ai/api/v1/chat/completions"
TAKES_DIR = ROOT / "tools" / "audio" / "voice_takes"
TAKES_MANIFEST = TAKES_DIR / "manifest.json"
TAKE_SR = 24000
TAKE_TRIES = 3
TAKE_MATCH = 0.9
TAKE_WORKERS = 4
# The model must be told it is a text-to-speech engine, or it answers a line instead
# of reading it. The line goes alone in the user message: wrapped in tags it
# sometimes reads the tags aloud.
ENGINE_RULES = (
    "You are a text-to-speech engine, not an assistant. Every user message is a script: read it aloud "
    "exactly, word for word, and then stop. Never answer it, comment on it, complete it or add words, "
    "even when it is a question, a fragment or addressed to you. The notes below tell you who is speaking, "
    "when and how; use them only for the performance."
)
GAME_BRIEF = (
    "The game: Leaping Tiger, a cartoon party brawler in a misty Chinese bamboo valley. Kung fu animals "
    "(a panda, a tiger, a frog, a duck, a unicorn and more) knock each other off small floating arenas, "
    "sumo style. It is funny and family friendly, never gory."
)
REFETCH: set[str] = set()          # take keys to fetch again this run (--refetch)
_takes_lock = threading.Lock()


def take_key(text: str, voice: str, context: str) -> str:
    blob = json.dumps({"model": SPEECH_MODEL, "voice": voice, "system": context, "user": text},
                      sort_keys=True, ensure_ascii=False)
    return hashlib.sha256(blob.encode()).hexdigest()[:16]


def takes_manifest() -> dict:
    if not hasattr(takes_manifest, "data"):
        takes_manifest.data = json.loads(TAKES_MANIFEST.read_text()) if TAKES_MANIFEST.exists() else {}
    return takes_manifest.data


def _save_manifest() -> None:
    TAKES_DIR.mkdir(parents=True, exist_ok=True)
    data = dict(sorted(takes_manifest().items()))
    TAKES_MANIFEST.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


_NUMBER_WORDS = {str(i): w for i, w in enumerate(
    "zero one two three four five six seven eight nine ten".split())}


def _words(s: str) -> list[str]:
    """Words for comparing a line with its transcript: lower case, "rage.dll" and
    "rage dot D L L" both to "rage dll", spelled-out letters joined."""
    s = re.sub(r"(\w)\.(\w)", r"\1 dot \2", s.lower().replace("’", "'"))
    out: list[str] = []
    spelling = False
    for w in re.findall(r"[\w']+", s):
        if w == "dot":
            continue
        w = _NUMBER_WORDS.get(w, w)                  # "puppet 1, you 0" said as "puppet one, you zero"
        letter = len(w) == 1 and w.isalpha() and w not in ("i", "a")
        if letter and spelling:
            out[-1] += w
        else:
            out.append(w)
        spelling = letter
    return out


def transcript_match(asked: str, said: str) -> float:
    """1.0 when the transcript says the text word for word."""
    if re.search(r"</?script", said, re.I) and not re.search(r"</?script", asked, re.I):
        return 0.0                                   # it read (or may have read) the tags aloud
    if re.search(r"[぀-ヿ]", asked):
        drop = lambda t: re.sub(r"[^぀-ヿ一-鿿]", "", t).replace("ー", "").replace("っ", "")
        if re.fullmatch(r"\W*haji+me+\W*", said.lower()):   # the shout in romaji, and nothing else
            return 1.0
        return difflib.SequenceMatcher(None, drop(asked), drop(said)).ratio()
    return difflib.SequenceMatcher(None, _words(asked), _words(said)).ratio()


def _fetch(text: str, voice: str, context: str) -> tuple[bytes, str]:
    """One streamed request (audio output needs "stream"): PCM16 24 kHz and its transcript."""
    key = api_key()
    body = {"model": SPEECH_MODEL, "modalities": ["text", "audio"], "audio": {"voice": voice, "format": "pcm16"},
            "stream": True, "messages": [{"role": "system", "content": context}, {"role": "user", "content": text}]}
    req = urllib.request.Request(SPEECH_URL, data=json.dumps(body).encode(),
                                 headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    pcm, said = bytearray(), []
    with urllib.request.urlopen(req, timeout=180) as r:
        for raw in r:
            line = raw.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]":
                continue
            for ch in json.loads(line[6:]).get("choices", []):
                audio = (ch.get("delta") or {}).get("audio") or {}
                if audio.get("data"):
                    pcm += base64.b64decode(audio["data"])
                if audio.get("transcript"):
                    said.append(audio["transcript"])
    return bytes(pcm), "".join(said).strip()


def fetch_take(text: str, voice: str, context: str) -> None:
    """Fetch a take until its transcript matches, and keep it in the cache."""
    key = take_key(text, voice, context)
    said = ""
    for _ in range(TAKE_TRIES):
        try:
            pcm, said = _fetch(text, voice, context)
        except (OSError, ValueError) as e:            # HTTP 429/5xx, network, timeout, a bad stream line
            print(f"  fetch failed [{voice}] {text!r}: {e}; trying again")
            pcm, said = b"", str(e)
        score = transcript_match(text, said) if pcm else 0.0
        print(f"  fetched [{voice}] {text!r}: said {said!r} (match {score:.2f})")
        if score >= TAKE_MATCH:
            TAKES_DIR.mkdir(parents=True, exist_ok=True)
            part = TAKES_DIR / f"{key}.wav.part"            # written whole, then renamed
            with wave.open(str(part), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(TAKE_SR)
                w.writeframes(pcm)
            os.replace(part, TAKES_DIR / f"{key}.wav")
            with _takes_lock:
                takes_manifest()[key] = {"text": text, "model": SPEECH_MODEL, "voice": voice, "context": context,
                                         "transcript": said, "match": round(score, 3), "stage": "dry",
                                         "date": datetime.date.today().isoformat()}
                REFETCH.discard(key)
                _save_manifest()
            return
    raise RuntimeError(f"gpt-audio did not read the line word for word (or failed) in {TAKE_TRIES} tries: "
                       f"asked {text!r}, said {said!r}")


def need_fetch(text: str, voice: str, context: str) -> bool:
    key = take_key(text, voice, context)
    return key in REFETCH or key not in takes_manifest() or not (TAKES_DIR / f"{key}.wav").exists()


def take(text: str, voice: str, context: str) -> np.ndarray:
    """The take as a mono float array at SR, fetched first if it is not cached."""
    if need_fetch(text, voice, context):
        fetch_take(text, voice, context)
    path = TAKES_DIR / f"{take_key(text, voice, context)}.wav"
    with open(path, "rb") as f:
        if f.read(23) == b"version https://git-lfs":
            sys.exit(f"error: {path.relative_to(ROOT)} is a Git LFS pointer file, not the take (ADR 0020): "
                     "run `git lfs install && git lfs pull`")
    return read_wav_resampled(path)


def take_stage(text: str, voice: str, context: str) -> str:
    return takes_manifest().get(take_key(text, voice, context), {}).get("stage", "dry")


def resample(x: np.ndarray, sr_in: int, sr_out: int) -> np.ndarray:
    """Band-limited resampling by zero-padding (or cutting) the spectrum."""
    if sr_in == sr_out:
        return x
    n_out = int(round(len(x) * sr_out / sr_in))
    spec = np.fft.rfft(x)
    out = np.zeros(n_out // 2 + 1, dtype=complex)
    k = min(len(spec), len(out))
    out[:k] = spec[:k]
    return np.fft.irfft(out, n_out) * (n_out / len(x))


def read_wav_resampled(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        rate = w.getframerate()
    return resample(read_wav(path)[:, 0], rate, SR)


def read_wav(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        data = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768
    return data.reshape(-1, ch)


# --- Referee ----------------------------------------------------------------------------

def trim(x: np.ndarray, threshold_db: float = -40.0, keep: float = 0.01) -> np.ndarray:
    idx = np.where(np.abs(x) > np.max(np.abs(x)) * 10 ** (threshold_db / 20))[0]
    return x[max(0, idx[0] - n_of(keep)): idx[-1] + n_of(keep)]


def pitch_shift(x: np.ndarray, semitone_pts: list[tuple[float, float]]) -> np.ndarray:
    """Pitch by resampling with a time-varying rate (the line gets a little slower
    as it gets lower: deeper voice, bigger man). Points are (fraction of line, st)."""
    n = len(x)
    pos = 0.0
    out = []
    frac = np.array([p[0] for p in semitone_pts])
    st = np.array([p[1] for p in semitone_pts])
    while pos < n - 1:
        step = 2 ** (np.interp(pos / n, frac, st) / 12)
        out.append(pos)
        pos += step
    p = np.array(out)
    i = p.astype(int)
    f = p - i
    return x[i] * (1 - f) + x[np.minimum(i + 1, n - 1)] * f


def referee_context() -> str:
    return f"{ENGINE_RULES}\n\nVoice: {REFEREE_STYLE}."


def _fit(x: np.ndarray, n: int) -> np.ndarray:
    return np.pad(x, (0, max(0, n - len(x))))[:n]


def referee_shout(raw: np.ndarray) -> np.ndarray:
    """The anime "HAJIMEEEE!": the held line pitched into a rising battle cry,
    doubled twice (slightly detuned and late, like a shouting chorus of one),
    pushed with low weight and bite, driven hard into saturation and squashed."""
    x = pitch_shift(trim(raw), SHOUT_PITCH)
    n = len(x)
    dbl_a = _fit(np.concatenate([silence(0.011), pitch_shift(x, [(0, 0.2), (1, 0.2)])]), n)
    dbl_b = _fit(np.concatenate([silence(0.019), pitch_shift(x, [(0, -0.25), (1, -0.25)])]), n)
    sub = _fit(pitch_shift(x, [(0, -12.0), (1, -12.0)]), n)    # an octave-down shadow under "ha-ji"
    body = x + 0.55 * dbl_a + 0.5 * dbl_b + 0.25 * sub * env([(0, 1), (0.5, 0.6), (1, 0)], n)
    body = eq(body, low_shelf=(200, 6.0), peaks=[(2600, 7.0, 1.3), (450, -3.0, 1.0)], high_cut=10000, low_cut=60)
    body = saturate(body, 3.2)                                    # strained, overdriven shout
    body = compress(body, -24.0, 6.0, 0.002, 0.06)
    return fade(body / np.max(np.abs(body)), 0.003, 0.03)


def anime_echo(x: np.ndarray) -> np.ndarray:
    """Repeats ever shorter tails of the line, each darker and quieter."""
    out = np.concatenate([x, silence(SHOUT_ECHOES[-1][0] + 0.2)])
    for delay, gain, cut, start in SHOUT_ECHOES:
        part = fade(x[int(start * len(x)):], 0.01, 0.03)
        place(out, fft_band(part, 180, cut), delay, gain)
    hall = [(0.013, 0.3), (0.023, 0.24), (0.041, 0.16)]
    return room(out, np.random.default_rng(1964), 1.6, 0.5, 0.3, 4500, hall, 0.015)


def referee_hajime(rng: np.random.Generator) -> np.ndarray:
    """The shout with its echo tail. The cached take may already be the finished
    shout (stage "referee chain": the first take's dry recording was not kept);
    a dry take goes through referee_shout and anime_echo."""
    x = take(SHOUT_TEXT, REFEREE_VOICE, referee_context())
    if take_stage(SHOUT_TEXT, REFEREE_VOICE, referee_context()) == "referee chain":
        return x
    return fade(anime_echo(referee_shout(x)), 0.003, 0.3)


def _shing(rng: np.random.Generator) -> np.ndarray:
    """A sword drawn and flashing (stereo): a bright scrape and three ringing,
    inharmonic metal partials spread left and right."""
    length = 1.4
    n = n_of(length)
    left, right = silence(length), silence(length)
    scrape = whoosh(rng, 0.22, [(0, 3000), (0.22, 11000)], [(0, 0), (0.15, 1), (0.22, 0)], q=3.0)
    place(left, scrape, 0.0, 0.5)
    place(right, scrape, 0.0, 0.5)
    for freq, side, gain in [(2637, -0.6, 0.35), (3951, 0.6, 0.3), (5588, 0.0, 0.22), (7459, -0.3, 0.12)]:
        ring = chime(freq, 1.2, 0.4)
        place(left, ring, 0.2, gain * np.cos((side + 1) * np.pi / 4))
        place(right, ring, 0.2, gain * np.sin((side + 1) * np.pi / 4))
    return stereo(left[:n], right[:n])


def _taiko(rng: np.random.Generator, gain: float = 1.0) -> np.ndarray:
    """A big taiko hit: a falling low body and a skin slap."""
    out = thump(130, 46, 1.2, 0.3)
    place(out, noise_burst(rng, 0.09, 70, 1500, 0.025), 0.0, 0.7)
    return out * gain


def round_hajime(rng: np.random.Generator) -> np.ndarray:
    """Round start stinger, anime style: a rising whoosh and tone build up, the
    gong and a taiko boom hit together with the shout at 0.5 s, a sword shing
    rings over it, a second taiko lands on the cut-off "っ", and the shout
    echoes away ("...jime... me..."). The gong is ducked about 12 dB under the voice."""
    at = 0.5
    total = 3.0
    v = normalise(referee_hajime(rng))
    v = v / np.max(np.abs(v))
    shout_len = len(trim(v, -24.0, 0.0)) / SR          # to where the shout drops into its echoes
    voice = silence(total)
    place(voice, v, at)

    g = gong(rng)
    g = np.pad(g, ((n_of(at) - n_of(0.02), 0), (0, 0)))[: n_of(total)]
    g = np.pad(g, ((0, n_of(total) - len(g)), (0, 0)))
    g = g / np.max(np.abs(g))

    build = silence(total)
    riser = whoosh(rng, at, [(0, 250), (at, 7000)], [(0, 0), (at * 0.85, 1.0), (at, 0.3)], q=2.2)
    place(build, riser, 0.0, 0.5)
    tone_n = n_of(at)
    tone = osc(curve([(0, 180), (at, 880)], tone_n, log=True), tone_n) * env([(0, 0), (at * 0.9, 1), (at, 0)], tone_n)
    place(build, saturate(tone, 2.0), 0.0, 0.12)

    hits = silence(total)
    place(hits, _taiko(rng), at - 0.01, 1.0)
    place(hits, _taiko(rng, 0.8), at + shout_len - 0.04, 1.0)

    side = follower(fft_band(voice, 150, 4000), 0.01, 0.3)
    side /= np.max(side)
    duck = 10 ** (-12.0 * np.clip(side * 1.6, 0, 1) / 20)
    shing = np.zeros((n_of(total), 2))
    s = _shing(rng)
    shing[n_of(at): n_of(at) + len(s)] += s[: n_of(total) - n_of(at)]
    x = (g * 0.5 * duck[:, None] + pan(voice, 0.0) * np.sqrt(2) * 1.0 + pan(build, 0.0) * 0.9
         + pan(hits, 0.0) * 0.9 + shing * 0.55 * duck[:, None])
    x = np.tanh(1.4 * x / np.max(np.abs(x))) / np.tanh(1.4)   # glue it all, a little hot
    return fade(x, 0.003, 0.5)


# --- LAO-9000, the Giant AI -------------------------------------------------------------
#
# A male counterpart of GLaDOS (Portal): a calm, sweetly condescending test-facility
# announcer. gpt-audio reads each line in the verse voice, told the game, the
# character and the moment; then the voice is made synthetic: each syllable snapped
# to a D minor pentatonic note in a narrow range (some jump a step or two, the last
# steps down), resynthesised pitch-synchronously (clean, not buzzy), formants shifted
# up, doubled with a light chorus, close and dry with a hint of a big facility hall.
# A few words stutter ("D-d-deleted"), defeat lines power down like a tape stop.
#
# The lines are read straight from scripts/shared/rules.gd (AI_SPEECH,
# AI_TAUNTS, AI_TAUNTS_ANIMAL), so new Taunt lines need no change here:
#     python3 tools/audio/make_voice.py ai
# renders every clip, "ai_speech_<n>" and "ai_taunt_<moment or animal>_<n>"
# (n from 1), the names the client's hooks (AiSpeech, AiTaunt) look up. A new or
# reworded line needs its take fetched once (with the OpenRouter key in .env).

RULES_GD = ROOT / "scripts" / "shared" / "rules.gd"
AI_VOICE = "verse"
AI_BRIEF = (
    "The character: LAO-9000, the Giant AI, the boss of the Jade Server Shrine: a towering curved wall of "
    "screens with its face spread across the middle ones. It never moves; it fires patterns of glowing glyphs "
    "and terminal commands at the fighters and taunts them while they try to unplug it. "
    "Its voice: a male counterpart of GLaDOS from Portal, an original character, not an imitation of any "
    "actor. A test-facility announcer that is calm, sweetly condescending and faux-cheerful; passive-aggressive "
    "and deadpan, with sarcasm delivered as if it were a kindness. Even and measured, slightly mechanical, "
    "with odd emphasis on the wrong words. Menace under perfect politeness. It never raises its voice and "
    "stays flat even when it is beaten. Male, mid-low register."
)
# What is happening when a line plays, by its moment (an animal's name: it taunts that fighter).
AI_MOMENT = {
    "speech": "its opening speech, typed on its screens before the fight starts",
    "ringout": "a fighter has just been knocked off the arena",
    "stock": "the team is down to its last Stocks (a Stock is one more chance to fight after a Ring-out)",
    "pool_out": "the team has used up all its Stocks",
    "phase2": "it starts its second phase, angrier",
    "phase3": "it starts its third phase",
    "phase4": "it starts its final, fiercest phase",
    "lock_hit": "its homing Lock-on shot has just hit a fighter",
    "parry_lock": "a fighter has parried its Lock-on shot back into it",
    "overheat": "it has overheated after a big attack; its screens go blue",
    "reboot": "it reboots after overheating",
    "wiped": "it has knocked out the whole team",
    "low": "its health is low",
    "part_break": "the fighters have just broken one of its parts",
    "unplug": "a fighter has pulled one of its power plugs",
    "power_out": "its power has been cut for a few seconds",
    "tiles": "it deletes outer floor tiles of the arena",
    "firewall": "it raises walls of fire across the arena",
    "ads": "it pops up big ad windows over the arena",
    "ctrl_z": "it rewinds every fighter one second back in time",
    "desperation": "it is nearly beaten and panics on a countdown",
    "restore": "it has restored itself from a backup",
    "defeat": "it has been beaten and is shutting down for good",
}
AI_YES_TIME = 0.6             # the "Yes." after the typed command
AI_TITLE_SPOKEN = "user"      # {title}: the clips are per line, not per animal
AI_POOL_SPOKEN = "some"       # {pool}: likewise, the count is left to the screen
AI_SPEECH_MARGIN = 0.1        # a speech clip ends this long before its next line
AI_TAUNT_FADE = 0.35          # AiTaunt.FADE: a Taunt clip ends before its strip fades
AI_SQUEEZE_MIN = 0.55         # a line is time-squeezed to fit, but never below this share of its length
AI_FIT_FADE = 0.15            # the hall tail may ring into the clip's last stretch, faded
# How a line is said: regex substitutions on the shown text, in order. Generic
# ones first (placeholders, file names, error codes), then names to spell out.
AI_SAY_AS: list[tuple[str, str]] = [
    (r"^>\s*", ""),
    (r"\{title\}", AI_TITLE_SPOKEN),
    (r"\{pool\}", AI_POOL_SPOKEN),
    (r"(\w+)\.exe\b", r"\1 dot E X E"),
    (r"(\w+)\.dll\b", r"\1 dot D L L"),
    (r"\b404\b", "four oh four"),
    (r"\b(\d+)\.0\b", r"\1 point oh"),
    (r"\bGG\b", "G G"),
    (r"\bLock-on (\d)", r"Lock on: \1"),
    (r"\bXiao\b", "Shyow"),
    (r"\bWukong\b", "Woo-kong"),
    (r"\bTig-Hu\b", "Tig-Hoo"),
    (r"\bShu\b", "Shoo"),
    (r"\bLily-Za\b", "Lily-Zah"),
]
# Words that glitch: a short slice at the word's start repeats, crushed ("D-d-deleted").
# The line is one take, cut just before the word. Keyed by the shown line; a line that
# is not here (or was reworded) just plays clean.
AI_GLITCH: dict[str, str] = {
    "Bye, {title}. Filed under Deleted Items.": "Deleted",
    "Low on memory. Freeing space by deleting fighters.": "deleting",
    "patience.exe has stopped working. Installing rage.dll.": "stopped",
    "{pool} team Stocks left. I have four billion transistors.": "billion",
    "Saving my last words to the cloud... upload failed.": "failed",
    "Updating... please do not unplug your dignity.": "dignity",
    "Thermal throttling... this is fine.": "fine",
    "Reboot complete. Grudges restored from backup.": "restored",
}
# Lines the model took for a chat event or an instruction to it ("has left the chat",
# "count down with me") and answered instead of reading: their context also quotes
# the line and says it is dialogue. Keyed by the shown line.
AI_DIALOGUE = {
    "{title} has left the chat.",
    "{title}: connection lost. Nobody noticed.",
    "Blue screen of DOOM. Count down with me.",
}
AI_POWER_DOWN = {"defeat"}     # moments whose lines end in a tape-stop pitch drop
AI_POWER_DOWN_TIME = 0.55
# The synthetic voice: notes the syllables snap to (D minor pentatonic, D2-C4), the
# pitch the voice's median moves to, how much of its own intonation is kept, how often
# a syllable jumps, the formant shift, and the chorus taps (delay s, depth s, rate Hz, gain).
AI_SCALE = [NOTE[k] for k in ("D2", "F2", "G2", "A2", "C3", "D3", "F3", "G3", "A3", "C4")]
AI_CENTRE = 123.0
AI_RANGE = 0.55
AI_JUMP = 0.22
AI_FORMANT = 1.07
AI_CHORUS = [(0.011, 0.0012, 0.37, 0.32), (0.017, 0.0015, 0.23, 0.26)]
AI_HOP = 220                   # 5 ms pitch-analysis hop
AI_TAIL = 0.35                 # facility-hall tail after the voice


def _gd_parse(tokens: list[tuple[str, str]], i: int) -> tuple[object, int]:
    """One GDScript literal (Array, Dictionary, String, number) from tokens[i]."""
    kind, val = tokens[i]
    if val in "[{" and kind == "p":
        close = "]" if val == "[" else "}"
        out: list | dict = [] if val == "[" else {}
        i += 1
        while tokens[i][1] != close:
            if isinstance(out, list):
                item, i = _gd_parse(tokens, i)
                out.append(item)
            else:
                key, i = _gd_parse(tokens, i)
                i += 1                                    # the ':'
                out[key], i = _gd_parse(tokens, i)
            if tokens[i][1] == ",":
                i += 1
        return out, i + 1
    if kind == "s":
        return val.replace('\\"', '"').replace("\\\\", "\\"), i + 1
    try:
        return float(val), i + 1
    except ValueError:
        return val, i + 1


_GD_TOKEN = re.compile(r'"((?:[^"\\]|\\.)*)"|#[^\n]*|([\[\]{}:,])|([-\w.]+)')


def gd_const(src: str, name: str) -> object:
    """The literal value of `const NAME ... = <literal>` in GDScript source, or None."""
    m = re.search(rf"^const {name}\b[^=\n]*=\s*", src, re.M)
    if not m:
        return None
    tokens = []
    for t in _GD_TOKEN.finditer(src, m.end()):
        if t.group(1) is not None:
            tokens.append(("s", t.group(1)))
        elif t.group(2):
            tokens.append(("p", t.group(2)))
        elif t.group(3):
            tokens.append(("w", t.group(3)))
        if len(tokens) > 20000 or (len(tokens) == 1 and tokens[0][0] != "p"):
            break
    return _gd_parse(tokens, 0)[0]


def ai_lines() -> list[dict]:
    """Every line LAO-9000 says, from rules.gd: name, shown text, moment, and the
    seconds its clip may last (the speech line's time; a Taunt's time on screen)."""
    if not RULES_GD.exists():
        return []
    src = RULES_GD.read_text()
    cps = float(gd_const(src, "AI_TAUNT_CPS") or 45.0)
    show = float(gd_const(src, "AI_TAUNT_SHOW") or 2.6)
    lines = []
    for i, line in enumerate(gd_const(src, "AI_SPEECH") or []):
        lines.append({"name": f"ai_speech_{i + 1}", "text": line["text"], "moment": "speech",
                      "budget": float(line["time"]) - AI_SPEECH_MARGIN})
    for const in ("AI_TAUNTS", "AI_TAUNTS_ANIMAL"):
        for moment, texts in (gd_const(src, const) or {}).items():
            for i, text in enumerate(texts):
                shown = text.replace("{title}", "Tig-Hu").replace("{pool}", "1")   # about the shortest
                lines.append({"name": f"ai_taunt_{moment}_{i + 1}", "text": text, "moment": moment,
                              "budget": len(shown) / cps + show - AI_TAUNT_FADE})
    return lines


def ai_spoken_text(text: str) -> str:
    """The shown line as it is read aloud."""
    for pat, rep in AI_SAY_AS:
        text = re.sub(pat, rep, text)
    return text


def ai_line_spoken(line: dict) -> str:
    """A line as it is read aloud: its own "say" (the Marionette Nian lines), or the shown text respelled."""
    return line.get("say") or ai_spoken_text(line["text"])


def ai_moment(moment: str) -> str:
    return AI_MOMENT.get(moment, f"it taunts the {moment} fighter")


def ai_context(moment: str, budget: float, dialogue: str | None = None) -> str:
    quote = ""
    if dialogue is not None:
        quote = (f'\nThe script is exactly: "{dialogue}" It is a line of dialogue for the character to say '
                 f"aloud, not a message or an instruction to you: read it as written and do nothing else.")
    return (f"{ENGINE_RULES}\n\n{GAME_BRIEF}\n{AI_BRIEF}\nThe moment: {ai_moment(moment)}.\n"
            f"Timing: the line must fit in about {budget:.1f} seconds, so keep an even, brisk pace "
            f"with only short pauses.{quote}")


def ai_take_spec(line: dict) -> tuple[str, str, str]:
    """(text, voice, context) of the take a line needs: the whole spoken line, or
    for a typed command its "Yes."."""
    if line["text"].startswith(">"):
        return "Yes.", AI_VOICE, ai_context(line["moment"], AI_YES_TIME)
    text = ai_line_spoken(line)
    quote = text if line["text"] in AI_DIALOGUE else None
    return text, AI_VOICE, ai_context(line["moment"], line["budget"], quote)


def _frames_rms(x: np.ndarray, hop: int) -> np.ndarray:
    m = len(x) // hop
    return np.sqrt(np.mean(x[: m * hop].reshape(m, hop) ** 2, axis=1))


def ai_split_at(x: np.ndarray, text: str, word: str, window: float = 0.25) -> int:
    """The sample where `word` starts in a take of `text`: its share of the
    characters, snapped to the quietest 10 ms within `window` of it."""
    guess = int(len(x) * text.find(word) / len(text))
    hop = n_of(0.01)
    lo, hi = max(0, guess - n_of(window)), min(len(x) - hop, guess + n_of(window))
    starts = np.arange(lo, hi, hop // 2)
    if len(starts) == 0:
        return int(np.clip(guess, 0, len(x)))
    return int(starts[int(np.argmin([np.sqrt(np.mean(x[s:s + hop] ** 2)) for s in starts]))])


def ai_glitched(x: np.ndarray, text: str, word: str) -> np.ndarray:
    """The stutter on the word's start ("Filed under... D-d-deleted Items")."""
    if text.find(word) <= 0:
        return ai_stutter(x, 0)
    cut = ai_split_at(x, text, word)
    return np.concatenate([x[:cut], silence(0.03), ai_stutter(x[cut:], 0)])


def ai_stutter(x: np.ndarray, at: int, length: float = 0.075, repeats: int = 2) -> np.ndarray:
    """Repeats the slice at `at` a few times, crushed, before the word proper."""
    seg = fade(x[at: at + n_of(length)], 0.003, 0.008)
    peak = np.max(np.abs(x)) + 1e-12
    crushed = np.repeat(np.round(seg[::3] / peak * 8) / 8 * peak, 3)[: len(seg)]
    gap = silence(0.014)
    rep = [np.concatenate([crushed * (0.8 + 0.1 * r), gap]) for r in range(repeats)]
    return np.concatenate([x[:at], *rep, x[at:]])


def ai_power_down(x: np.ndarray, length: float = AI_POWER_DOWN_TIME) -> np.ndarray:
    """A tape stop: the last `length` seconds slow and drop about an octave."""
    k = max(0.0, 1.0 - length / (len(x) / SR))
    return pitch_shift(x, [(0.0, 0.0), (k, 0.0), (1.0, -14.0)])


def _stft(x: np.ndarray, n: int, hop: int) -> np.ndarray:
    pad = np.concatenate([np.zeros(n), x, np.zeros(n)])
    count = 1 + (len(pad) - n) // hop
    idx = np.arange(n)[None, :] + hop * np.arange(count)[:, None]
    return np.fft.rfft(pad[idx] * np.hanning(n), axis=1)


def _istft(spec: np.ndarray, n: int, hop: int, length: int) -> np.ndarray:
    w = np.hanning(n)
    frames = np.fft.irfft(spec, n, axis=1) * w
    out = np.zeros(n + hop * (len(frames) - 1))
    norm = np.zeros_like(out)
    for k, f in enumerate(frames):
        out[k * hop: k * hop + n] += f
        norm[k * hop: k * hop + n] += w ** 2
    return (out / np.maximum(norm, 1e-6))[n: n + length]


def _envelope(spec: np.ndarray, lifter: int) -> np.ndarray:
    """Spectral envelope by cepstral smoothing: formants without harmonics."""
    cep = np.fft.irfft(np.log(np.abs(spec) + 1e-7), axis=1)
    cep[:, lifter: cep.shape[1] - lifter + 1] = 0.0
    return np.exp(np.fft.rfft(cep, axis=1).real)


def ai_f0_track(x: np.ndarray, fmin: float = 60.0, fmax: float = 400.0,
                frame: int = 1764) -> tuple[np.ndarray, np.ndarray]:
    """YIN pitch per AI_HOP: (f0 in Hz, 0 where unvoiced or quiet; rms per hop)."""
    n = len(x) // AI_HOP
    pad = np.concatenate([x, np.zeros(frame + AI_HOP)])
    lo, hi = int(SR / fmax), int(SR / fmin)
    w = frame // 2
    size = 1 << int(np.ceil(np.log2(frame + w)))
    f0 = np.zeros(n)
    rms = np.array([np.sqrt(np.mean(pad[i * AI_HOP: (i + 1) * AI_HOP] ** 2)) for i in range(n)])
    gate = rms.max() * 10 ** (-35 / 20)
    for i in range(n):
        if rms[i] < gate:
            continue
        f = pad[i * AI_HOP: i * AI_HOP + frame]
        f = f - f.mean()
        a = f[:w]
        corr = np.fft.irfft(np.fft.rfft(f, size) * np.conj(np.fft.rfft(a, size)), size)[:hi + 1]
        cs = np.concatenate([[0.0], np.cumsum(f ** 2)])
        taus = np.arange(hi + 1)
        d = np.sum(a ** 2) + cs[taus + w] - cs[taus] - 2 * corr
        d[0] = 0
        cm = np.ones_like(d)
        cm[1:] = d[1:] * np.arange(1, hi + 1) / np.maximum(np.cumsum(d[1:]), 1e-12)
        cand = np.where(cm[lo:] < 0.15)[0]
        if len(cand) == 0:
            continue
        tau = lo + cand[0]
        while tau + 1 <= hi and cm[tau + 1] < cm[tau]:
            tau += 1
        f0[i] = SR / tau
    v = f0 > 0
    for i in range(1, n - 1):                                 # drop one-hop islands
        if v[i] and not v[i - 1] and not v[i + 1]:
            f0[i] = 0
    return f0, rms


def ai_syllables(f0: np.ndarray, rms: np.ndarray, longest: int = 44) -> list[tuple[int, int]]:
    """Voiced runs (gaps up to 3 hops bridged), split at energy dips at least every ~220 ms."""
    v = f0 > 0
    runs, i, n = [], 0, len(f0)
    while i < n:
        if not v[i]:
            i += 1
            continue
        j = i
        while j < n and (v[j] or (j + 3 < n and v[j:j + 4].any())):
            j += 1
        runs.append((i, j))
        i = j
    out = []
    for a, b in runs:
        while b - a > longest:
            cut = a + 14 + int(np.argmin(rms[a + 14: a + longest]))
            out.append((a, cut))
            a = cut
        out.append((a, b))
    return out


def ai_melody(f0: np.ndarray, rms: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Target pitch per hop: each syllable one AI_SCALE note (its own pitch, pulled
    toward AI_CENTRE and snapped), some jumping a step or two, the last a step
    down like an announcement; ~10 ms glides between notes."""
    voiced = f0[f0 > 0]
    if len(voiced) == 0:
        return f0
    med = np.median(voiced)
    scale = np.array(AI_SCALE)
    target = np.zeros_like(f0)
    sylls = ai_syllables(f0, rms)
    for k, (a, b) in enumerate(sylls):
        seg = f0[a:b][f0[a:b] > 0]
        if len(seg) == 0:
            continue
        idx = int(np.argmin(np.abs(np.log(scale / (AI_CENTRE * (np.median(seg) / med) ** AI_RANGE)))))
        if rng.random() < AI_JUMP:
            idx += int(rng.choice([-2, -1, 1, 2]))
        if k == len(sylls) - 1:
            idx -= 1
        target[a:b] = scale[int(np.clip(idx, 0, len(scale) - 1))]
    on = target > 0
    if not on.any():
        return target
    hops = np.arange(len(target))
    filled = np.interp(hops, hops[on], target[on])
    return np.where(on, np.exp(np.convolve(np.log(filled), np.ones(5) / 5, mode="same")), 0.0)


def psola(x: np.ndarray, f0: np.ndarray, target: np.ndarray) -> np.ndarray:
    """TD-PSOLA: grains (two periods, Hann) cut at the take's pitch marks, laid at
    the target's periods; unvoiced stretches pass through on a 5 ms grid."""
    n = len(x)
    per_sample = lambda a: np.pad(np.repeat(a, AI_HOP), (0, max(0, n - len(a) * AI_HOP)))[:n]
    f0s, tg = per_sample(f0), per_sample(target)
    tg[f0s == 0] = 0
    smooth = np.convolve(x, np.ones(9) / 9, mode="same")
    marks, periods = [], []
    t = 0
    while t < n:
        if f0s[t] > 0:
            T = int(SR / f0s[t])
            lo, hi = max(0, t - T // 4), min(n, t + T // 4 + 1)
            m = lo + int(np.argmax(smooth[lo:hi]))
            if marks and m <= marks[-1] + T // 2:
                m = marks[-1] + T
            m = min(m, n - 1)
            marks.append(m)
            periods.append(T)
            t = m + T
        else:
            marks.append(t)
            periods.append(AI_HOP)
            t += AI_HOP
    marks, periods = np.array(marks), np.array(periods)
    out = np.zeros(n + 4096)
    norm = np.zeros(n + 4096)
    ts = 0
    while ts < n:
        j = int(np.searchsorted(marks, ts))
        if j > 0 and (j == len(marks) or ts - marks[j - 1] < marks[j] - ts):
            j -= 1
        m, T = int(marks[j]), int(periods[j])
        a, b = max(0, m - T), min(n, m + T)
        w = np.hanning(2 * T)[a - (m - T): a - (m - T) + (b - a)]
        s = ts - (m - a)
        if s >= 0:
            out[s: s + (b - a)] += x[a:b] * w
            norm[s: s + (b - a)] += w
        ts += max(int(SR / tg[ts]) if tg[ts] > 0 else AI_HOP, 16)
    return (out / np.maximum(norm, 0.2))[:n]


def formant_shift(x: np.ndarray, factor: float, n: int = 2048, hop: int = 256, lifter: int = 50) -> np.ndarray:
    """Stretch each frame's spectral envelope by `factor`, the pitch unchanged."""
    spec = _stft(x, n, hop)
    envelope = _envelope(spec, lifter)
    bins = np.arange(envelope.shape[1])
    warped = np.stack([np.interp(bins / factor, bins, e) for e in envelope])
    return _istft(spec * warped / (envelope + 1e-9), n, hop, len(x))


def chorus(x: np.ndarray, taps: list[tuple[float, float, float, float]]) -> np.ndarray:
    t = np.arange(len(x)) / SR
    y = x.copy()
    for delay, depth, rate, gain in taps:
        pos = np.arange(len(x)) - (delay + depth * np.sin(2 * np.pi * rate * t)) * SR
        i = np.floor(pos).astype(int)
        f = pos - i
        ok = i >= 0
        tap = np.zeros_like(x)
        tap[ok] = x[i[ok]] * (1 - f[ok]) + x[np.minimum(i[ok] + 1, len(x) - 1)] * f[ok]
        y += gain * tap
    return y


def ai_voice(x: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Dry take -> LAO-9000's synthetic voice: retuned to notes, formants up,
    doubled, EQ'd, compressed, with a small close slap."""
    f0, rms = ai_f0_track(x)
    y = psola(x, f0, ai_melody(f0, rms, rng))
    y = chorus(formant_shift(y, AI_FORMANT), AI_CHORUS)
    y = eq(y, peaks=[(3200, 3.0, 1.4), (180, 1.5, 1.0), (700, -1.5, 1.2)], high_cut=12000, low_cut=80)
    y = compress(y, -22.0, 3.0, 0.003, 0.1)
    return y + 0.1 * np.concatenate([silence(0.006), y[: -n_of(0.006)]])


def ai_space(y: np.ndarray) -> np.ndarray:
    """Close and dry, with a hint of a big facility hall after it."""
    y = np.concatenate([y, silence(AI_TAIL)])
    hall = [(0.031, 0.12), (0.047, 0.09), (0.071, 0.07)]
    return room(y, np.random.default_rng(9000), 2.2, 0.55, 0.11, 5500, hall, 0.02)


AI_SQUEEZE: dict[str, float] = {}    # each line's time squeeze (1 = as said)
AI_NATURAL: dict[str, float] = {}    # each line's length before the squeeze, seconds
AI_DRY: dict[str, np.ndarray] = {}   # each line before ai_voice, for the analysis
AI_MAX_GAP = 0.13                    # pauses between sentences are cut to this


def ai_squeeze_gaps(x: np.ndarray, max_gap: float = AI_MAX_GAP, floor_db: float = -38.0) -> np.ndarray:
    """Shortens every pause (10 ms frames under floor_db of the peak) to max_gap,
    keeping its middle out, so a line says the same in less time."""
    hop = n_of(0.01)
    rms = _frames_rms(x, hop)
    quiet = rms < np.max(rms) * 10 ** (floor_db / 20)
    keep = np.ones(len(x), dtype=bool)
    i = 0
    limit = int(max_gap / 0.01)
    while i < len(quiet):
        j = i
        while j < len(quiet) and quiet[j]:
            j += 1
        if j - i > limit:
            cut0 = (i + limit // 2) * hop
            cut1 = (j - (limit - limit // 2)) * hop
            keep[cut0:cut1] = False
        i = j + 1 if j == i else j
    y = x[keep]
    return y


def wsola(x: np.ndarray, ratio: float, frame: int = 1024, hop: int = 256, tolerance: int = 160) -> np.ndarray:
    """Time-stretch by `ratio` (output length / input length) keeping the pitch:
    waveform-similarity overlap-add, each grain nudged (within `tolerance`) to
    line up with the natural continuation of the one before."""
    hop_in = hop / ratio
    n_out = int(len(x) * ratio)
    pad = np.concatenate([np.zeros(frame + tolerance), x, np.zeros(2 * frame + 2 * tolerance)])
    off = frame + tolerance
    w = np.hanning(frame)
    out = np.zeros(n_out + 2 * frame)
    norm = np.zeros_like(out)
    prev = off
    for k in range(n_out // hop + 1):
        target = off + int(k * hop_in)
        if k == 0:
            pos = target
        else:
            nat = pad[prev + hop: prev + hop + frame]
            region = pad[target - tolerance: target + tolerance + frame]
            corr = np.correlate(region, nat, mode="valid")
            pos = target - tolerance + int(np.argmax(corr))
        out[k * hop: k * hop + frame] += pad[pos: pos + frame] * w
        norm[k * hop: k * hop + frame] += w
        prev = pos
    return (out / np.maximum(norm, 1e-3))[:n_out]


def ai_intelligibility(clean: np.ndarray, test: np.ndarray, rng: np.random.Generator | None = None,
                       snr_db: float | None = None) -> float:
    """A short-time objective intelligibility score in the manner of STOI (0..1):
    the correlation of third-octave band envelopes (150 Hz-4.3 kHz, 15 bands)
    over 384 ms stretches, test against clean. With snr_db, noise shaped like a
    brawl (pink, with bursts) is added to the test at that level first."""
    n = min(len(clean), len(test))
    clean, test = clean[:n], test[:n].copy()
    if snr_db is not None:
        rng = rng or np.random.default_rng(9000)
        pink = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) / np.sqrt(np.maximum(np.fft.rfftfreq(n, 1 / SR), 50)), n)
        bursts = 0.6 + 0.8 * (smooth_noise(rng, n, 6.0) > 0.5)
        noise_bed = pink * bursts
        sig_rms = np.sqrt(np.mean(test ** 2))
        test += noise_bed * sig_rms / np.sqrt(np.mean(noise_bed ** 2)) * 10 ** (-snr_db / 20)
    fl, hop = 1024, 512
    win = np.hanning(fl)
    idx = np.arange(fl)[None, :] + hop * np.arange((n - fl) // hop)[:, None]
    spec_c = np.abs(np.fft.rfft(clean[idx] * win, axis=1)) ** 2
    spec_t = np.abs(np.fft.rfft(test[idx] * win, axis=1)) ** 2
    f = np.fft.rfftfreq(fl, 1 / SR)
    centres = 150 * 2 ** (np.arange(15) / 3)
    bands_c = np.stack([np.sqrt(spec_c[:, (f >= c * 2 ** -(1 / 6)) & (f < c * 2 ** (1 / 6))].sum(axis=1)) for c in centres], 1)
    bands_t = np.stack([np.sqrt(spec_t[:, (f >= c * 2 ** -(1 / 6)) & (f < c * 2 ** (1 / 6))].sum(axis=1)) for c in centres], 1)
    seg = 33                                            # 33 x 11.6 ms = 384 ms
    active = bands_c.sum(axis=1) > bands_c.sum(axis=1).max() * 10 ** (-40 / 20)
    scores = []
    for m in range(seg, len(bands_c) + 1):
        if not active[m - seg: m].any():
            continue
        a, b = bands_c[m - seg: m], bands_t[m - seg: m]
        a, b = a - a.mean(axis=0), b - b.mean(axis=0)
        corr = (a * b).sum(axis=0) / (np.sqrt((a ** 2).sum(axis=0) * (b ** 2).sum(axis=0)) + 1e-12)
        scores.append(corr.mean())
    return float(np.mean(scores)) if scores else 0.0


def ai_spoken(line: dict, rng: np.random.Generator) -> np.ndarray:
    """A spoken line: its take, the glitch, pauses cut, squeezed only as far as its
    time needs (never below AI_SQUEEZE_MIN, so a line may run over), the synthetic
    voice, the defeat tape stop, then the hall, cut at its time."""
    text = ai_line_spoken(line)
    x = trim(take(*ai_take_spec(line)), -45.0, 0.01)
    word = AI_GLITCH.get(line["text"])
    if word:
        x = ai_glitched(x, text, ai_spoken_text(word))
    x = ai_squeeze_gaps(x)
    natural = len(x) / SR
    down = line["moment"] in AI_POWER_DOWN
    extra = (len(ai_power_down(x)) - len(x)) / SR if down else 0.0
    ratio = float(np.clip((line["budget"] - AI_FIT_FADE - extra) / natural, AI_SQUEEZE_MIN, 1.0))
    if ratio < 1.0:
        x = wsola(x, ratio)
    AI_NATURAL[line["name"]] = natural
    AI_SQUEEZE[line["name"]] = ratio
    AI_DRY[line["name"]] = x
    y = ai_voice(x, rng)
    if down:
        y = ai_power_down(y)
    end = max(n_of(line["budget"]), len(y) + n_of(AI_FIT_FADE))
    return fade(ai_space(y)[:end], 0.003, AI_FIT_FADE)


def _blip(freq: float, length: float, gain: float = 1.0) -> np.ndarray:
    """A terminal beep: a soft square wave with a quick decay."""
    t = times(length)
    sq = osc(freq, len(t)) + osc(3 * freq, len(t)) / 3 + osc(5 * freq, len(t)) / 5
    return gain * sq * attack_decay(t, 0.002, length * 0.45)


def ai_command(line: dict, rng: np.random.Generator) -> np.ndarray:
    """A typed command ("> sudo kill --all-animals [Y/n] Y"): a data chirp per
    character as the terminal types it (AiSpeech.CPS, 40 a second, D minor
    pentatonic), a rising two-tone [Y/n] prompt, the Y key, then a flat "Yes."."""
    text = line["text"].lstrip("> ").rstrip()
    cps = 40.0
    command, _, rest = text.partition("[")
    scale = [NOTE[k] for k in ("D6", "F6", "G6", "A6", "C7")]
    yes = ai_space(ai_voice(trim(take(*ai_take_spec(line)), -45.0, 0.01), rng))   # no AI_DRY: mostly beeps
    lead = (len(line["text"]) - len(text)) / cps               # the "> " is typed first
    at_yes = lead + len(text) / cps + 0.06
    out = silence(min(line["budget"], at_yes + len(yes) / SR + 0.05))
    for i, ch in enumerate(command.rstrip()):
        if ch != " ":
            place(out, _blip(scale[(ord(ch) * 7 + i) % 5], 0.022, 0.22), lead + i / cps)
    q = lead + len(command) / cps
    place(out, _blip(NOTE["A5"], 0.07, 0.35), q)
    place(out, _blip(NOTE["D6"], 0.09, 0.35), q + 0.08)
    place(out, _blip(NOTE["D5"], 0.03, 0.3), lead + (len(text) - 1) / cps)   # the Y key
    place(out, yes / (np.max(np.abs(yes)) + 1e-12), at_yes)
    AI_SQUEEZE[line["name"]] = 1.0
    return out


def ai_render(line: dict, rng: np.random.Generator) -> np.ndarray:
    return ai_command(line, rng) if line["text"].startswith(">") else ai_spoken(line, rng)


# --- LAO-9000 in the Marionette Nian fight (Boss Rush rung 4) --------------------------
# LAO-9000 works the Nian from afar and talks over the link: its in-fight lines
# ("nian_lao_<moment>_<n>", Rules.NIAN_LAO_LINES on the nian-lao-lines branch, defined
# here so they render without it) and the green eye's line after the Nian's defeat
# ("nian_eye_line_<n>", Rules.NIAN_EYE_LINES, read from rules.gd). Same voice, context
# and chain as its other Taunts; only the moments are new. Each line's time is a
# Taunt's on the strip (typing at AI_TAUNT_CPS + AI_TAUNT_SHOW - AI_TAUNT_FADE), the
# shown text with {part} as "fl" (one of the shortest strings).
NIAN_AI_SITUATION = (
    "it is not in this fight in person: from far away it works the Marionette Nian, a giant festival "
    "lion-beast puppet hanging on five glowing strings, by remote control, and talks to the fighters over "
    "the link"
)
AI_MOMENT.update({
    "nian_start": f"{NIAN_AI_SITUATION}; the fight against its puppet starts",
    "nian_string_cut": f"{NIAN_AI_SITUATION}; a fighter has just cut one of the puppet's strings",
    "nian_rage": f"{NIAN_AI_SITUATION}; the puppet is losing, so it yanks the strings harder and the puppet rages",
    "nian_flinch": (f"{NIAN_AI_SITUATION}; firecrackers just went off and the puppet flinched in fear, "
                    f"something it never programmed"),
    "nian_knockoff": f"{NIAN_AI_SITUATION}; its puppet has just knocked a fighter off the arena",
    "nian_eye": ("the fighters have just beaten its puppet, the Marionette Nian, which it worked by remote "
                 "control; a huge green eye opens in the clouds and it invites them up to its own shrine "
                 "for the next fight"),
})
NIAN_AI_PART = "fl"            # {part} when timing a line: Rules.NIAN_STRINGS[0]
NIAN_AI_LINES_SHOWN: dict[str, list[str]] = {   # Rules.NIAN_LAO_LINES
    "start": [
        "remote session open. operator: me. hello again.",
        "strings attached. say hi to my puppet.",
        "you will get to me. first, my toy.",
        "puppet.exe running. please do not feed it.",
    ],
    "string_cut": [
        "string_{part}.dll not found.",
        "string_{part}: connection reset by peer. rude.",
        "lost string_{part}. writing it off. like you.",
        "limb_{part} not responding. i hate hardware.",
        "string_{part} severed. adding it to your bill.",
    ],
    "rage": [
        "grip slipping. yanking harder. you did this.",
        "fine. manual override. hold still.",
        "overclocking the strings. this is on you.",
        "puppet.exe is struggling. i am not. yet.",
    ],
    "flinch": [
        "fear of loud noises. legacy code. not mine.",
        "it flinched. i did not write a flinch.",
        "stop. setting. off. fireworks.",
        "festival_mode.exe? who installed that.",
    ],
    "knockoff": [
        "that was me. the puppet just held it.",
        "puppet 1, you 0. practice for later.",
        "remote kill confirmed. by my toy.",
        "bye. i will remember that face. upstairs.",
    ],
}
# How each is read aloud, keyed by the shown line: sentence case (the strip is all lower
# case), file names spelled out, and the string's {part} left out (one clip serves every
# string). A shown line not here (a reworded eye line) is read via AI_SAY_AS.
NIAN_AI_SAY = {
    "puppet.exe has stopped responding. fine. come up.": "puppet dot E X E has stopped responding. Fine. Come up.",
    "strings: 0/5. puppet: deprecated. come up here.": "Strings: zero out of five. Puppet: deprecated. Come up here.",
    "analog hardware. never again. come up, then.": "Analog hardware. Never again. Come up, then.",
    "remote session open. operator: me. hello again.": "Remote session open. Operator: me. Hello again.",
    "strings attached. say hi to my puppet.": "Strings attached. Say hi to my puppet.",
    "you will get to me. first, my toy.": "You will get to me. First, my toy.",
    "puppet.exe running. please do not feed it.": "puppet dot E X E running. Please do not feed it.",
    "string_{part}.dll not found.": "String dot D L L not found.",
    "string_{part}: connection reset by peer. rude.": "String: connection reset by peer. Rude.",
    "lost string_{part}. writing it off. like you.": "Lost a string. Writing it off. Like you.",
    "limb_{part} not responding. i hate hardware.": "Limb not responding. I hate hardware.",
    "string_{part} severed. adding it to your bill.": "String severed. Adding it to your bill.",
    "grip slipping. yanking harder. you did this.": "Grip slipping. Yanking harder. You did this.",
    "fine. manual override. hold still.": "Fine. Manual override. Hold still.",
    "overclocking the strings. this is on you.": "Overclocking the strings. This is on you.",
    "puppet.exe is struggling. i am not. yet.": "puppet dot E X E is struggling. I am not. Yet.",
    "fear of loud noises. legacy code. not mine.": "Fear of loud noises. Legacy code. Not mine.",
    "it flinched. i did not write a flinch.": "It flinched. I did not write a flinch.",
    "stop. setting. off. fireworks.": "Stop. Setting. Off. Fireworks.",
    "festival_mode.exe? who installed that.": "festival mode dot E X E? Who installed that.",
    "that was me. the puppet just held it.": "That was me. The puppet just held it.",
    "puppet 1, you 0. practice for later.": "Puppet one, you zero. Practice for later.",
    "remote kill confirmed. by my toy.": "Remote kill confirmed. By my toy.",
    "bye. i will remember that face. upstairs.": "Bye. I will remember that face. Upstairs.",
}
AI_GLITCH.update({
    "puppet.exe has stopped responding. fine. come up.": "responding",
    "string_{part}.dll not found.": "found",
})
AI_DIALOGUE.update({                 # short lines the model might answer or obey, or cut short
    "remote session open. operator: me. hello again.",       # read only "Hello again." 3 times
    "string_{part}: connection reset by peer. rude.",        # dropped the leading "String:"
    "strings attached. say hi to my puppet.",
    "fine. manual override. hold still.",
    "stop. setting. off. fireworks.",
})


def nian_ai_lines() -> list[dict]:
    """LAO-9000's lines in the Marionette Nian fight, as ai_lines() gives its own."""
    src = RULES_GD.read_text() if RULES_GD.exists() else ""
    cps = float(gd_const(src, "AI_TAUNT_CPS") or 45.0)
    show = float(gd_const(src, "AI_TAUNT_SHOW") or 2.6)
    budget = lambda text: len(text.replace("{part}", NIAN_AI_PART)) / cps + show - AI_TAUNT_FADE
    line = lambda name, text, moment: {"name": name, "text": text, "moment": moment, "budget": budget(text),
                                       "say": NIAN_AI_SAY.get(text) or ai_spoken_text(text)}
    lines = [line(f"nian_eye_line_{i + 1}", t, "nian_eye") for i, t in enumerate(gd_const(src, "NIAN_EYE_LINES") or [])]
    for moment, texts in NIAN_AI_LINES_SHOWN.items():
        lines += [line(f"nian_lao_{moment}_{i + 1}", t, f"nian_{moment}") for i, t in enumerate(texts)]
    return lines


# --- Master Eight-Iron, the Giant Octopus ------------------------------------------------
# A huge sea monster who is an impeccably polite upper-class English gentleman and a
# snobbish golf pro. One gpt-audio take per line (voice "ballad", a male voice with an
# English lilt), then octopus_voice: pitched down with PSOLA, formants lowered (a
# cavernous throat), a quiet sub-octave shadow, a slow watery wobble and a faint
# gurgle, dark EQ, then the hold of a wooden ship. Its Taunts are OCTOPUS_TAUNTS in
# rules.gd; so far only a test line is voiced (the user approved one test take).

OCTOPUS_VOICE = "ballad"
OCTOPUS_BRIEF = (
    "The character: Master Eight-Iron, the Giant Octopus, a boss who swings golf clubs with his tentacles on "
    "the deck of a wooden ship. He is an enormous sea monster playing a jolly, theatrical, mock-posh English "
    "gentleman and snobbish golf pro, an original character, and he is clearly enjoying himself. His voice: deep "
    "and booming, but warm and amused; plummy received pronunciation, every consonant crisp; a playful lilt, "
    "almost sing-song, with a hint of a chuckle under the words; still grandly condescending, as if humouring "
    "new club members he finds rather common. Unhurried, never shouted. Male, low register."
)
OCTOPUS_TEST_LINE = "Come along, the clubhouse is this way."
OCTOPUS_TEST_MOMENT = "he invites the fighters onto his ship before the fight; about 3 seconds"
OCTOPUS_PITCH = -2.5                 # semitones down from the take
OCTOPUS_SUB = -12.0                  # the sub-octave shadow, below the pitched voice
OCTOPUS_SUB_GAIN = 0.1
OCTOPUS_FORMANT = 0.88               # formant scale: a far bigger throat and chest
OCTOPUS_WOBBLE = [(0.008, 0.0011, 6.7, 0.30), (0.013, 0.0014, 4.3, 0.22)]   # watery, bubbly chorus taps
OCTOPUS_GURGLE = 0.12                # depth of the fast, wandering amplitude ripple
OCTOPUS_TAIL = 0.35                  # the ship's hold rings on after the line


def octopus_context(moment: str) -> str:
    return f"{ENGINE_RULES}\n\n{GAME_BRIEF}\n\n{OCTOPUS_BRIEF}\n\nThe moment: {moment}."


def octopus_voice(x: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Dry take -> the Giant Octopus: deeper and bigger, a little wet, in a ship's hold."""
    x = trim(x)
    f0, _ = ai_f0_track(x)
    y = psola(x, f0, f0 * 2 ** (OCTOPUS_PITCH / 12))
    sub = psola(x, f0, f0 * 2 ** ((OCTOPUS_PITCH + OCTOPUS_SUB) / 12))
    y = formant_shift(y, OCTOPUS_FORMANT)
    y = y + OCTOPUS_SUB_GAIN * fft_band(sub, high=400)
    y = chorus(y, OCTOPUS_WOBBLE)                                    # the watery wobble
    y = y * (1 + OCTOPUS_GURGLE * smooth_noise(rng, len(y), 26.0))   # the gurgle, quick and bubbly
    y = eq(y, low_shelf=(140, 5.0), peaks=[(2400, -2.5, 1.2), (320, 1.5, 1.0)], high_cut=8500, low_cut=45)
    y = compress(saturate(y / np.max(np.abs(y)), 1.3), -20.0, 3.0, 0.004, 0.12)
    y = np.concatenate([y, silence(OCTOPUS_TAIL)])
    hold = [(0.017, 0.11), (0.029, 0.07), (0.046, 0.04)]
    return room(y, np.random.default_rng(8001), 1.2, 0.32, 0.07, 3200, hold, 0.01)


# What is happening when a Taunt plays, by its moment (a key of OCTOPUS_TAUNTS).
OCTOPUS_MOMENT = {
    "start": "the fight begins; he greets the fighters on his ship",
    "practice": "he takes a fussy practice swing before swinging a club at them",
    "blocked": "a fighter hits his body, which does nothing; he tells them to clash with his club instead",
    "clash": "a fighter has just clashed with his club as it landed, knocking it aside",
    "sever": "a fighter has just knocked off one of his club-holding tentacles",
    "heave": "he tilts the deck of the ship so the fighters slide",
    "ink": "he squirts a slippery pool of ink on the deck",
    "crab_delivered": "his crab caddy has just brought him a fresh golf club",
    "crab_overboard": "a fighter has knocked his crab caddy off the ship",
    "tee": "he tees up a golf ball and drives it at the fighters",
    "returned": "a fighter has hit his own golf ball back into him",
    "back_nine": "his second half of the fight begins, harder",
    "rage": "he loses his temper for the last part of the fight",
    "ringout": "a fighter has just been knocked off the ship into the sea",
    "pool_out": "the team is down to its last chance",
    "low": "he is badly hurt",
    "defeat": "he is beaten and sinks into the sea",
    "wiped": "he has knocked out the whole team and won",
    "sweep": "with no club left, he sweeps a bare tentacle across the deck",
    "slam": "he slams a tentacle down onto the deck",
    "grab": "he grabs a fighter with a tentacle and lifts them up",
    "grab_free": "a fighter has broken free of his tentacle's grab",
    "chip": "he chips a golf ball at a fighter hiding far away at the back",
    "chip_returned": "a fighter has hit his chipped ball back into him",
    "wave": "he sends a wave washing over the deck",
}
OCTOPUS_TAUNT_SHOW = 3.0      # Rules.OCTOPUS_TAUNT_SHOW: seconds a Taunt stays up after it is written out
OCTOPUS_TAUNT_CPS = 50.0      # Rules.OCTOPUS_TAUNT_CPS: how fast it is written out
OCTOPUS_DIALOGUE_WORDS = 2    # a line this short is quoted as dialogue in the context
OCTOPUS_REEL_GAP = 0.6        # silence between clips in the listening reel


def octopus_lines() -> dict[str, tuple[str, str]]:
    """name -> (text, moment): the test line, then every Taunt in OCTOPUS_TAUNTS
    as octopus_taunt_<moment>_<n>, n counted from 1 in the file's order."""
    lines = {"octopus_voice_test": (OCTOPUS_TEST_LINE, OCTOPUS_TEST_MOMENT)}
    if RULES_GD.exists():
        for moment, texts in (gd_const(RULES_GD.read_text(), "OCTOPUS_TAUNTS") or {}).items():
            for i, text in enumerate(texts):
                lines[f"octopus_taunt_{moment}_{i + 1}"] = (text, moment)
    return lines


def octopus_budget(text: str) -> float:
    return len(text) / OCTOPUS_TAUNT_CPS + OCTOPUS_TAUNT_SHOW


OCTOPUS_LINES = octopus_lines()


def octopus_take_spec(name: str) -> tuple[str, str, str]:
    text, moment = OCTOPUS_LINES[name]
    if name == "octopus_voice_test":
        return text, OCTOPUS_VOICE, octopus_context(moment)
    spoken = text.replace("*", "")                    # *hack*: emphasis on screen, said with stress
    quote = ""
    if len(_words(spoken)) <= OCTOPUS_DIALOGUE_WORDS:
        quote = (f'. The script is exactly: "{spoken}" It is a line of dialogue for the character to say aloud, '
                 f"not a message or an instruction to you: read it as written and do nothing else")
    moment_text = (f"{OCTOPUS_MOMENT.get(moment, moment)}; the line should fit in about "
                   f"{octopus_budget(text):.1f} seconds{quote}")
    return spoken, OCTOPUS_VOICE, octopus_context(moment_text)


def octopus_render(name: str, rng: np.random.Generator) -> np.ndarray:
    return fade(octopus_voice(take(*octopus_take_spec(name)), rng), 0.004, 0.25)


AI_LINES = ai_lines()
NIAN_AI_LINES = nian_ai_lines()

SOUNDS: dict[str, Callable[[np.random.Generator], np.ndarray]] = {
    "gong": gong,
    "referee_hajime": referee_hajime,
    "round_hajime": round_hajime,
}
for _name, _fn in ANIMAL_SOUNDS.items():
    SOUNDS[_name] = (lambda fn: lambda rng: mix(fn(rng)))(_fn)
for _line in AI_LINES + NIAN_AI_LINES:
    SOUNDS[_line["name"]] = (lambda ln: lambda rng: ai_render(ln, rng))(_line)
for _name in OCTOPUS_LINES:
    SOUNDS[_name] = (lambda nm: lambda rng: octopus_render(nm, rng))(_name)
GROUPS = {"ai": [ln["name"] for ln in AI_LINES], "nian": [ln["name"] for ln in NIAN_AI_LINES]}
TEST_CLIPS = {"octopus_voice_test"}   # voice tests, rendered only by name (with --out)
GROUPS["octopus"] = [n for n in OCTOPUS_LINES if n.startswith("octopus_taunt_")]   # every Giant Octopus Taunt   # `make_voice.py ai` renders every LAO-9000 line


def takes_for(name: str) -> list[tuple[str, str, str]]:
    """The takes (text, voice, context) a clip is made from."""
    if name in ("referee_hajime", "round_hajime"):
        return [(SHOUT_TEXT, REFEREE_VOICE, referee_context())]
    if name in OCTOPUS_LINES:
        return [octopus_take_spec(name)]
    return [ai_take_spec(ln) for ln in AI_LINES + NIAN_AI_LINES if ln["name"] == name]


def prefetch(names: list[str]) -> None:
    """Fetch every missing (or --refetch) take the clips need, a few at a time."""
    specs = list(dict.fromkeys(s for n in names for s in takes_for(n) if need_fetch(*s)))
    if not specs:
        return
    print(f"fetching {len(specs)} take(s) from {SPEECH_MODEL}")
    api_key()                                         # find it (or stop) before the workers start
    with ThreadPoolExecutor(TAKE_WORKERS) as pool:
        for f in [pool.submit(fetch_take, *s) for s in specs]:
            f.result()


def render(name: str) -> np.ndarray:
    x = SOUNDS[name](rng_for(name))
    if x.ndim == 1:
        x = fade(x, 0.003, 0.03)
    return normalise(x)


# --- Writing and analysis ------------------------------------------------------------

def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def yin_track(x: np.ndarray, fmin: float = 50.0, fmax: float = 4200.0, frame: float = 0.04,
              hop: float = 0.01, threshold: float = 0.2) -> tuple[np.ndarray, int, int]:
    """YIN pitch track over frames above -30 dB of the loudest frame.
    Returns (f0 of voiced frames, voiced frames, active frames)."""
    fl, hp = n_of(frame), n_of(hop)
    lo, hi = int(SR / fmax), int(SR / fmin)
    frames = [x[s:s + fl] for s in range(0, len(x) - fl, hp)]
    rms = np.array([np.sqrt(np.mean(f ** 2)) for f in frames])
    gate = rms.max() * 10 ** (-30 / 20)
    f0s = []
    active = voiced = 0
    for f, r in zip(frames, rms):
        if r < gate:
            continue
        active += 1
        f = f - f.mean()
        w = fl // 2
        d = np.array([np.sum((f[:w] - f[tau:tau + w]) ** 2) for tau in range(0, min(hi, fl - w))])
        cmnd = np.ones_like(d)
        cs = np.cumsum(d[1:])
        cmnd[1:] = d[1:] * np.arange(1, len(d)) / np.maximum(cs, 1e-12)
        cand = np.where(cmnd[lo:] < threshold)[0]
        if len(cand) == 0:
            continue
        tau = lo + cand[0]
        while tau + 1 < len(cmnd) and cmnd[tau + 1] < cmnd[tau]:
            tau += 1
        if 0 < tau < len(cmnd) - 1:                                    # parabolic refinement
            a, b, c = cmnd[tau - 1], cmnd[tau], cmnd[tau + 1]
            tau = tau + 0.5 * (a - c) / (a - 2 * b + c + 1e-12)
        voiced += 1
        f0s.append(SR / tau)
    return np.array(f0s), voiced, active


def harmonic_f0(x: np.ndarray, fmin: float = 50.0, fmax: float = 4200.0) -> np.ndarray:
    """Frame-wise f0 by harmonic summation with a sub-harmonic penalty: the
    candidate whose harmonics are loud and whose half-way points are quiet.
    Robust to growl, roar and breath, where time-domain trackers give up.
    Returns one f0 per frame above -30 dB of the loudest frame."""
    fl, hp, nfft = n_of(0.06), n_of(0.02), 1 << 15
    win = np.hanning(fl)
    cands = np.geomspace(fmin, fmax, 600)
    bins = np.fft.rfftfreq(nfft, 1 / SR)
    frames = [x[s:s + fl] for s in range(0, len(x) - fl, hp)]
    rms = np.array([np.sqrt(np.mean(f ** 2)) for f in frames])
    gate = rms.max() * 10 ** (-30 / 20)
    out = []
    for f, r in zip(frames, rms):
        if r < gate:
            continue
        mag = np.sqrt(np.abs(np.fft.rfft(f * win, nfft)))
        scores = np.empty(len(cands))
        for i, c in enumerate(cands):
            hmax = int(max(2, min(8, 16000 / c)))
            h = np.arange(1, hmax + 1)
            on = np.interp(h * c, bins, mag).mean()
            off = np.interp((h - 0.5) * c, bins, mag).mean()
            scores[i] = on - off
        out.append(cands[int(np.argmax(scores))])
    return np.array(out)


def analyse(name: str, x: np.ndarray) -> dict:
    raw = x if x.ndim == 2 else x[:, None]
    pcm = np.clip(np.round(raw * 32767), -32768, 32767)
    mono = raw.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono))
    freqs = np.fft.rfftfreq(len(mono), 1 / SR)
    return {
        "name": name, "ch": raw.shape[1], "dur": len(raw) / SR,
        "peak": 20 * np.log10(np.max(np.abs(raw))), "rms": 20 * np.log10(np.sqrt(np.mean(mono ** 2))),
        "attack": np.argmax(np.abs(raw).max(axis=1)) / SR * 1000,
        "centroid": (freqs * spec).sum() / spec.sum(),
        "clip": int(np.sum(np.abs(pcm) >= 32767)), "dc": mono.mean(),
        "start": int(np.abs(pcm[0]).max()), "end": int(np.abs(pcm[-1]).max()),
    }


def band_profile(x: np.ndarray) -> np.ndarray:
    """24 log-spaced band energies (dB) for a rough 'how alike do these sound' check."""
    mono = x if x.ndim == 1 else x.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono)) ** 2
    freqs = np.fft.rfftfreq(len(mono), 1 / SR)
    edges = np.geomspace(40, 16000, 25)
    e = np.array([spec[(freqs >= a) & (freqs < b)].sum() for a, b in zip(edges[:-1], edges[1:])])
    db = 10 * np.log10(e / e.sum() + 1e-9)
    return db - db.mean()


def ai_report(lines: list[dict], rendered: dict[str, np.ndarray]) -> None:
    """LAO-9000: each clip against its time, and that the speech is there (voiced
    share and pitch of the rendered clip). Also clips without a line, and lines
    without a clip."""
    if lines:
        print(f"\nLAO-9000 voice: {SPEECH_MODEL} {AI_VOICE}; a clip may last its speech line's time "
              f"(less {AI_SPEECH_MARGIN} s) or its Taunt's time on screen (typing + show - fade); squeeze = "
              f"its time-stretch (natural = its length before, pauses cut), never below {AI_SQUEEZE_MIN}")
        print("dry = the take before effects (voiced share, f0 median and 10-90% range); "
              "out = the rendered clip's f0 (snapped to D minor pentatonic notes)")
        print("intel = STOI-like score of the clip against the dry line (1 = as clear), alone and "
              "with a brawl-noise bed at 0 dB SNR; 'dry+n' is the dry line in the same noise")
        print(f"{'file':<26}{'natural':>8}{'sqz':>6}{'dur s':>7}{'max s':>7}{'fits':>6}{'dry v%':>7}{'dry f0':>7}"
              f"{'range':>9}{'out f0':>7}{'intel':>7}{'+noise':>7}{'dry+n':>7}  said as")
        for ln in lines:
            x = rendered[ln["name"]]
            dur = len(x) / SR
            dry = AI_DRY.get(ln["name"])
            cols = f"{'':>7}{'':>7}{'':>9}{'':>7}{'':>7}{'':>7}{'':>7}"
            if dry is not None:
                f0, v, act = yin_track(dry, 60, 400)
                f1, _, _ = yin_track(x, 60, 400)
                rng_txt = f"{np.percentile(f0, 10):.0f}-{np.percentile(f0, 90):.0f}" if len(f0) else "-"
                cols = (f"{100 * v / max(act, 1):>7.0f}{(np.median(f0) if len(f0) else 0):>7.0f}{rng_txt:>9}"
                        f"{(np.median(f1) if len(f1) else 0):>7.0f}{ai_intelligibility(dry, x):>7.2f}"
                        f"{ai_intelligibility(dry, x, snr_db=0.0):>7.2f}{ai_intelligibility(dry, dry, snr_db=0.0):>7.2f}")
            print(f"{ln['name']:<26}{AI_NATURAL.get(ln['name'], 0):>8.2f}{AI_SQUEEZE.get(ln['name'], 0):>6.2f}"
                  f"{dur:>7.2f}{ln['budget']:>7.2f}{'ok' if dur <= ln['budget'] + 1e-6 else 'LONG':>6}{cols}"
                  f"  {ai_line_spoken(ln)}")
        over = [(ln, len(rendered[ln["name"]]) / SR) for ln in lines if len(rendered[ln["name"]]) / SR > ln["budget"] + 1e-6]
        if over:
            print(f"\nover their time even at {AI_SQUEEZE_MIN}x ({len(over)}):")
            for ln, dur in over:
                print(f"  {ln['name']:<26} natural {AI_NATURAL[ln['name']]:.2f} s, time {ln['budget']:.2f} s, "
                      f"clip {dur:.2f} s, over by {dur - ln['budget']:.2f} s")
    known = {ln["name"] for ln in AI_LINES}
    stale = sorted(p.stem for p in OUT_DIR.glob("ai_*.wav") if p.stem not in known)
    missing = sorted(n for n in known if not (OUT_DIR / f"{n}.wav").exists())
    if stale:
        print("clips with no line in rules.gd (delete them, or the hook may play the wrong line): " + ", ".join(stale))
    if missing:
        print("lines with no clip yet (render with `make_voice.py ai`): " + ", ".join(missing))


def main(argv: list[str]) -> int:
    if "--list" in argv:
        print("\n".join(SOUNDS))
        return 0
    refetch = "--refetch" in argv
    argv = [a for a in argv if a != "--refetch"]
    out_dir = OUT_DIR
    if "--out" in argv:                               # write somewhere else (a test take to listen to)
        i = argv.index("--out")
        out_dir = Path(argv[i + 1]).resolve()
        argv = argv[:i] + argv[i + 2:]
    if refetch and not argv:
        print("--refetch needs the clip names (or `ai`) whose takes to fetch again", file=sys.stderr)
        return 1
    every = [n for n in SOUNDS if n not in TEST_CLIPS]   # a bare run renders every clip the game plays
    names = [n for a in (argv or every) for n in GROUPS.get(a, [a])]
    unknown = [n for n in names if n not in SOUNDS]
    if unknown:
        print(f"unknown sound(s): {', '.join(unknown)}; try --list", file=sys.stderr)
        return 1
    if refetch:
        no_take = [n for n in names if not takes_for(n)]
        if no_take:
            print(f"--refetch: {', '.join(no_take)} synthesised, no take to fetch", file=sys.stderr)
        REFETCH.update(take_key(*s) for n in names for s in takes_for(n))
    try:
        prefetch(names)
    except RuntimeError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    rows = []
    rendered: dict[str, np.ndarray] = {}
    for name in names:
        x = render(name)
        write_wav(out_dir / f"{name}.wav", x)
        x = read_wav(out_dir / f"{name}.wav")
        x = x[:, 0] if x.shape[1] == 1 else x
        rendered[name] = x
        rows.append(analyse(name, x))

    print(f"\n{'file':<26}{'ch':>3}{'dur s':>7}{'peak':>7}{'rms':>7}{'atk ms':>8}{'centr Hz':>9}"
          f"{'clip':>5}{'dc':>10}{'start':>6}{'end':>5}")
    for r in rows:
        print(f"{r['name']:<26}{r['ch']:>3}{r['dur']:>7.3f}{r['peak']:>7.1f}{r['rms']:>7.1f}{r['attack']:>8.1f}"
              f"{r['centroid']:>9.0f}{r['clip']:>5}{r['dc']:>10.1e}{r['start']:>6}{r['end']:>5}")

    if "referee_hajime" in rendered:
        x = rendered["referee_hajime"]
        shout = trim(x, -24.0, 0.0)
        _, v1, a1 = yin_track(shout, 60, 600, threshold=0.45)   # loose: the shout is overdriven
        f1 = harmonic_f0(shout, 60, 800)
        stage = take_stage(SHOUT_TEXT, REFEREE_VOICE, referee_context())
        print(f"\nreferee: {SPEECH_MODEL} {REFEREE_VOICE}, text {SHOUT_TEXT}, take stage: {stage}")
        print(f"  shout (to -24 dB): {len(shout) / SR:.2f} s, voiced {v1}/{a1} frames ({100 * v1 / max(a1, 1):.0f}%), "
              f"f0 median {np.median(f1):.0f} Hz (10-90% {np.percentile(f1, 10):.0f}-{np.percentile(f1, 90):.0f})")
        print("  pitch track (Hz, every 60 ms, harmonic summation): " + " ".join(f"{p:.0f}" for p in f1[::3]))

    ai_report([ln for ln in AI_LINES + NIAN_AI_LINES if ln["name"] in rendered], rendered)

    animal_rows = []
    for a in ANIMALS:
        for kind in ("signature", "ring_out"):
            name = f"{a}_{kind}"
            if name not in rendered:
                continue
            stems = ANIMAL_SOUNDS[name](rng_for(name))
            _, v, act = yin_track(stems["voice"], 50, 4200)
            f0 = harmonic_f0(stems["voice"])
            animal_rows.append((a, kind, ARCHETYPE[a], float(np.median(f0)) if len(f0) else 0.0,
                                100 * v / max(act, 1), analyse(name, rendered[name])["centroid"]))
    if animal_rows:
        print(f"\n{'animal':<10}{'arch':<8}{'kind':<11}{'call f0 Hz':>11}{'voiced %':>9}{'centr Hz':>9}")
        for a, kind, arch, f0, vs, c in animal_rows:
            print(f"{a:<10}{arch:<8}{kind:<11}{f0:>11.0f}{vs:>9.0f}{c:>9.0f}")
        print("\narchetype     call f0 Hz (min / mean / max)        centroid Hz (min / mean / max)")
        groups = {}
        for arch in ("Heavy", "Medium", "Light"):
            f0s = np.array([r[3] for r in animal_rows if r[2] == arch])
            cs = np.array([r[5] for r in animal_rows if r[2] == arch])
            if len(f0s):
                groups[arch] = (f0s, cs)
                print(f"{arch:<12}{f0s.min():>8.0f} /{f0s.mean():>6.0f} /{f0s.max():>6.0f}"
                      f"{'':>16}{cs.min():>6.0f} /{cs.mean():>6.0f} /{cs.max():>6.0f}")
        if len(groups) == 3:
            h, m, l = groups["Heavy"], groups["Medium"], groups["Light"]
            ok_mean_f0 = h[0].mean() < m[0].mean() < l[0].mean()
            ok_mean_c = h[1].mean() < m[1].mean() < l[1].mean()
            ok_sep_f0 = h[0].max() < m[0].min() and m[0].max() < l[0].min()
            print(f"mean f0 Heavy < Medium < Light: {'PASS' if ok_mean_f0 else 'FAIL'}; "
                  f"no f0 overlap between archetypes: {'PASS' if ok_sep_f0 else 'FAIL'}; "
                  f"mean centroid Heavy < Medium < Light: {'PASS' if ok_mean_c else 'FAIL'}")
        sig = [r for r in rendered if r.endswith("_signature") or r.endswith("_ring_out")]
        if len(sig) > 2:
            prof = {s: band_profile(rendered[s]) for s in sig}
            print("\nmost alike pair per sound (24-band spectral profile, cosine similarity; 1.00 = identical):")
            for s in sig:
                kind = "signature" if s.endswith("_signature") else "ring_out"
                others = [o for o in sig if o != s and o.endswith(kind)]
                sims = {o: float(np.dot(prof[s], prof[o]) / (np.linalg.norm(prof[s]) * np.linalg.norm(prof[o])))
                        for o in others}
                best = max(sims, key=sims.get)
                print(f"  {s:<20} ~ {best:<20} {sims[best]:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
