#!/usr/bin/env python3
"""Render each Fighter's victory jingle to assets/audio/sfx/victory_<animal>.wav.

A victory jingle is a short win theme (about 2.5-3.5 s, stereo) that plays
behind the winning Fighter's victory animation. Each one is a variation on the
Leaping Tiger call (docs/audio.md) in D minor pentatonic (D F G A C), with a clear
cadence on D, played by the instruments that fit the animal.

    python3 tools/audio/make_victory.py              # render them all (twelve + the secret unicorn)
    python3 tools/audio/make_victory.py tiger frog   # render only these
    python3 tools/audio/make_victory.py --list       # list the animals

Everything is synthesised (Python 3 + numpy only). The instrument models come
from make_sfx.py (guzheng, pipa, dizi, flute, taiko, gongs, cymbals, wood
blocks) and make_voice.py (the big temple gong, the duck's quack, formant
voices); the bowed erhu, the suona and the bells are defined here. Each jingle
has a fixed random seed, so renders are byte-identical between runs.

Levels: every jingle is scaled to the same loudness (a gated, K-weighted RMS,
like LUFS, see TARGET_LOUDNESS), then a smooth peak limiter holds the peak at
-1 dBFS. The first and last samples are exactly zero.

Scores are plain data: lists of (note, beats). A note is a name like "D5",
"-" for a rest, or a chord "D4+A4+D5".
"""

from __future__ import annotations

import sys
import zlib
from pathlib import Path
from typing import Callable

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_sfx as fx  # noqa: E402  (instrument models and the WAV writer)
import make_voice as vx  # noqa: E402  (temple gong, quack, formant voice)

SR = fx.SR
OUT_DIR = fx.OUT_DIR
PEAK_DBFS = -1.0
TARGET_LOUDNESS = -12.5    # gated K-weighted loudness (dB, about LUFS); round_win/match_win measure -12.5/-14
PRESENCE_DIP = (3000.0, -3.0, 1.5)  # master EQ (Hz, dB, octaves): leave 2-5 kHz to the sound effects
LIMITER_HOLD = 0.012       # seconds the limiter looks around each peak
LIMITER_RELEASE = 0.025    # seconds over which its gain is smoothed

Score = list[tuple[str, float]]


# --- Score helpers -------------------------------------------------------------------

def hz(name: str) -> float:
    return fx.pitch(name)


def secs(total: float) -> np.ndarray:
    return np.zeros(int(round(total * SR)))


def events(score: Score, beat: float, start: float = 0.0) -> list[tuple[float, str, float]]:
    """(onset s, note, length s) for each sounding note of a score."""
    out, at = [], start
    for note, beats in score:
        if note != "-":
            out.append((at, note, beats * beat))
        at += beats * beat
    return out


def plucked(score: Score, beat: float, total: float, voice: Callable[[float, float], np.ndarray],
            start: float = 0.0, strum: float = 0.014, gain: float = 1.0) -> np.ndarray:
    """Render a score on a plucked or struck instrument: voice(freq, length s).
    Chords are strummed from the lowest note up."""
    out = secs(total)
    for at, note, length in events(score, beat, start):
        for i, name in enumerate(note.split("+")):
            fx.place(out, voice(hz(name), length), at + i * strum, gain)
    return out


def legato(score: Score, beat: float, total: float, start: float = 0.0, glide: float = 0.035,
           attack: float = 0.03, release: float = 0.08, scoop: float = 0.0,
           slides: dict[int, float] | None = None) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pitch and level contours for a bowed or blown line.

    Returns (f0 Hz, amplitude 0..1, note age s) per sample. Pitch glides
    between notes with time constant `glide` (or slides[i] for note i), each
    note can scoop up from `scoop` semitones below, and the level re-articulates
    a little at each note (a bow change or a tongued note)."""
    n = len(secs(total))
    t = np.arange(n) / SR
    target = np.full(n, np.nan)
    tc = np.full(n, glide)
    amp = np.zeros(n)
    age = np.zeros(n)
    evs = events(score, beat, start)
    for i, (at, note, length) in enumerate(evs):
        a, b = int(at * SR), min(n, int((at + length) * SR))
        target[a:b] = np.log(hz(note))
        if slides and i in slides:
            tc[a:b] = slides[i]
        age[a:b] = t[a:b] - at
        tn = t[a:n] - at
        env = np.clip(tn / attack, 0, 1) * np.clip((length + release - tn) / release, 0, 1)
        env *= 1 - 0.25 * np.exp(-tn / 0.03) * (i > 0)  # small dip at the note change
        amp[a:n] = np.maximum(amp[a:n], env)
        if scoop:
            target[a:min(b, a + int(0.05 * SR))] -= scoop / 12 * np.log(2) * np.linspace(1, 0, min(b, a + int(0.05 * SR)) - a)
    # hold the last pitch through rests, then glide (one-pole in log frequency)
    idx = np.where(np.isnan(target), 0, np.arange(n))
    np.maximum.accumulate(idx, out=idx)
    first = np.flatnonzero(~np.isnan(target))
    target[: first[0]] = target[first[0]]
    target = target[idx]
    log_f = np.empty(n)
    v = target[0]
    coef = np.exp(-1.0 / (tc * SR))
    for i in range(n):
        v = coef[i] * v + (1 - coef[i]) * target[i]
        log_f[i] = v
    return np.exp(log_f), amp, age


def vibrato(f0: np.ndarray, age: np.ndarray, cents: float, rate: float, delay: float = 0.15) -> np.ndarray:
    """Vibrato that grows in once a note has been held for `delay` seconds."""
    t = np.arange(len(f0)) / SR
    depth = cents / 1200 * np.clip((age - delay) / 0.2, 0, 1)
    return f0 * 2 ** (depth * np.sin(2 * np.pi * rate * t))


# --- Instruments defined here ----------------------------------------------------------

def _harmonic_voice(f0: np.ndarray, amp: np.ndarray, tilt: float, formants: list[tuple[float, float, float]],
                    bright_with_level: float, max_freq: float = 9000.0) -> np.ndarray:
    """Additive harmonics of a per-sample f0, shaped by fixed resonances
    [(centre Hz, width Hz, gain)]; louder playing brightens the upper harmonics."""
    phase = 2 * np.pi * np.cumsum(f0) / SR
    out = np.zeros(len(f0))
    for h in range(1, int(max_freq / f0.min()) + 1):
        fh = h * f0
        shape = 0.25 + sum(g / (1 + ((fh - c) / (w / 2)) ** 2) for c, w, g in formants)
        level = np.clip(amp, 1e-4, 1) ** (bright_with_level * (h - 1))
        out += (fh < max_freq) * shape * level / h ** tilt * np.sin(h * phase)
    return out * amp


def erhu(f0: np.ndarray, amp: np.ndarray, age: np.ndarray, rng: np.random.Generator,
         vib_cents: float = 22.0, grit: float = 0.25) -> np.ndarray:
    """Erhu: a bowed two-string fiddle with a python-skin drum body. A sawtooth-like
    bowed tone through a nasal body (resonances near 750 Hz and 1.6 kHz), a wide,
    singing vibrato on held notes, a little bow-hair rasp."""
    n = len(f0)
    f = vibrato(f0, age, vib_cents, 6.0) * (1 + 0.002 * vx.smooth_noise(rng, n, 8.0))
    tone = _harmonic_voice(f, amp, 1.0, [(750, 500, 1.6), (1600, 700, 0.8), (3200, 1200, 0.25)], 0.04)
    rasp = fx.fft_band(fx.noise(rng, n), 700, 3500) * amp * (1 + 0.6 * vx.smooth_noise(rng, n, 60.0))
    return tone / (np.max(np.abs(tone)) + 1e-12) + grit * 0.12 * rasp


def suona(f0: np.ndarray, amp: np.ndarray, age: np.ndarray, rng: np.random.Generator,
          nasal: float = 1.0, vib_cents: float = 18.0) -> np.ndarray:
    """Suona: the shawm of Chinese festival bands, a double reed into a flared
    brass bell. Rich, slowly falling harmonics, a strong nasal formant pair,
    brighter the harder it is blown, driven a little into saturation."""
    n = len(f0)
    f = vibrato(f0, age, vib_cents, 5.5, 0.2) * (1 + 0.003 * vx.smooth_noise(rng, n, 10.0))
    tone = _harmonic_voice(f, amp, 0.55, [(1100, 400, 1.4 * nasal), (2300, 700, 0.6 * nasal), (650, 300, 0.6)], 0.06,
                           max_freq=7000.0)
    tone = fx.fft_band(tone, high=4200, slope=1.0)  # the bell rounds the top off (leave room for the effects)
    return np.tanh(1.6 * tone / (np.max(np.abs(tone)) + 1e-12)) * (amp > 1e-3)


def wind(f0: np.ndarray, amp: np.ndarray, age: np.ndarray, rng: np.random.Generator, buzz: float = 0.35,
         vib_cents: float = 14.0) -> np.ndarray:
    """Dizi line (make_sfx.dizi) with a level contour and a held-note vibrato."""
    return fx.dizi(vibrato(f0, age, vib_cents, 5.4), len(f0) / SR, rng, buzz=buzz) * amp


def xiao(f0: np.ndarray, amp: np.ndarray, age: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Xiao: the low end-blown bamboo flute: soft, round and very breathy (no membrane)."""
    n = len(f0)
    f = vibrato(f0, age, 10.0, 4.6, 0.25)
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
    breath = fx.fft_band(fx.noise(rng, n), 400, 2500) * (0.25 + 0.5 * np.exp(-age / 0.08))
    return (tone + 0.35 * breath) * amp


def bell(freq: float, duration: float, tc: float = 0.6) -> np.ndarray:
    """Small hand bell (pengling-like): a struck brass cup, inharmonic partials."""
    t = np.arange(int(duration * SR)) / SR
    out = np.zeros_like(t)
    for ratio, a, k in [(1.0, 1.0, 1.0), (2.0, 0.35, 0.7), (2.71, 0.4, 0.5), (3.98, 0.18, 0.35), (5.25, 0.1, 0.2)]:
        out += a * fx.osc(freq * ratio, len(t)) * fx.decay(t, tc * k)
    return out * np.clip(t / 0.0015, 0, 1)


def boxing_bell(rng: np.random.Generator) -> np.ndarray:
    """The ring bell: a hammer 'ding' on a big brass dome (pitched on D6)."""
    t = np.arange(int(0.9 * SR)) / SR
    f = hz("D6")
    out = np.zeros_like(t)
    for ratio, a, k in [(1.0, 1.0, 0.5), (1.003, 0.6, 0.45), (2.32, 0.45, 0.3), (2.95, 0.25, 0.25), (4.1, 0.12, 0.12)]:
        out += a * fx.osc(f * ratio, len(t)) * fx.decay(t, k)
    fx.place(out, fx.click(rng, 0.004, 1500, 6000), 0.0, 0.4)  # the hammer
    return out * np.clip(t / 0.001, 0, 1)


def march_drum(rng: np.random.Generator, gain: float = 1.0) -> np.ndarray:
    """Small marching drum (tanggu played on the rim side): a tight skin and a short rattle."""
    t = np.arange(int(0.18 * SR)) / SR
    skin = fx.osc(260 * (1 + 0.4 * np.exp(-t / 0.006)), len(t)) * fx.decay(t, 0.03)
    rattle = fx.fft_band(fx.noise(rng, len(t)), 900, 4500) * fx.decay(t, 0.035)
    return gain * (skin + 0.6 * rattle) * np.clip(t / 0.0006, 0, 1)


def leather_punch(rng: np.random.Generator) -> np.ndarray:
    """A glove smacking a pad: a short, low-mid slap over a chest thump."""
    t = np.arange(int(0.16 * SR)) / SR
    slap = fx.fft_band(fx.noise(rng, len(t)), 400, 2500) * fx.decay(t, 0.012)
    return slap * 0.8 + fx.body_thump(140, 70, 0.16, 0.05)


def hiccup(rng: np.random.Generator) -> np.ndarray:
    """A tipsy 'hic!': a glottal catch, then a tiny voiced 'i' that leaps up and stops dead."""
    m = int(0.09 * SR)
    f0 = vx.curve([(0, 380), (0.03, 720), (0.09, 820)], m, log=True)
    v = vx.formant_voice(f0, vx.vowel_track([(0, "i")], m, scale=1.25), rng, tilt=0.8, jitter=0.02)
    v *= vx.env([(0, 0), (0.004, 1), (0.06, 0.8), (0.09, 0)], m)
    catch = fx.fft_band(fx.noise(rng, int(0.01 * SR)), 300, 3000) * fx.decay(np.arange(int(0.01 * SR)) / SR, 0.002)
    out = np.zeros(m)
    fx.place(out, catch, 0.0, 0.6)
    out += v / (np.max(np.abs(v)) + 1e-12)
    return out


def bass_pluck(freq: float, duration: float) -> np.ndarray:
    """Bouncy bass: a round sine pluck with a little second harmonic."""
    t = np.arange(int(duration * SR)) / SR
    f = freq * (1 + 0.03 * np.exp(-t / 0.01))
    return (fx.osc(f, len(t)) + 0.3 * fx.osc(2 * f, len(t))) * fx.attack_decay(t, 0.004, 0.18)


# --- Mixing helpers -----------------------------------------------------------------------

def norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + 1e-12)


def room(mix: np.ndarray, rng: np.random.Generator, length: float, tc: float, wet: float) -> np.ndarray:
    return np.stack([fx.reverb(mix[:, c], rng, length, tc, wet, 4500.0) for c in range(2)], axis=1)


def gliss(notes: list[str], step: float, total: float, at: float, rng: np.random.Generator,
          tau: float = 0.5, gain: float = 1.0) -> np.ndarray:
    """A guzheng glissando over the open strings, one string every `step` s."""
    out = secs(total)
    for i, name in enumerate(notes):
        level = gain * (0.45 + 0.55 * (i + 1) / len(notes))
        fx.place(out, fx.guzheng(hz(name), 1.2, rng, tau=tau, vibrato_cents=0.0), at + i * step, level)
    return out


def tremolo(score: Score, beat: float, total: float, rng: np.random.Generator, rate: float = 16.0,
            start: float = 0.0, swell: tuple[float, float] = (1.0, 1.0)) -> np.ndarray:
    """Pipa lun-zhi tremolo: rapid repeated plucks across each note; the level
    goes from swell[0] to swell[1] over the line."""
    out = secs(total)
    evs = events(score, beat, start)
    t0, t1 = evs[0][0], evs[-1][0] + evs[-1][2]
    for at, note, length in evs:
        k = 0
        while k / rate < length:
            when = at + k / rate
            frac = (when - t0) / max(t1 - t0, 1e-6)
            level = (swell[0] + (swell[1] - swell[0]) * frac) * (1.0 if k % 2 == 0 else 0.75)
            for i, name in enumerate(note.split("+")):
                fx.place(out, fx.pipa(hz(name), 0.35, rng, tau=0.18), when + i * 0.008, level)
            k += 1
    return out


# --- The jingles ----------------------------------------------------------------------------

def panda(rng: np.random.Generator) -> np.ndarray:
    """The old master: the Tiger call slowed down on a serene guzheng with a deep
    vibrato, then a falling glissando over the open strings settles on low D
    with a soft gong. 75 BPM."""
    total, beat = 3.4, 0.40
    call: Score = [("D5", 0.5), ("F5", 0.5), ("G5", 1.0), ("A5", 0.5), ("C6", 0.5), ("A5", 0.75),
                   ("G5", 0.25), ("F5", 0.5)]
    zheng = plucked(call, beat, total, lambda f, d: fx.guzheng(f, 1.6, rng, tau=0.7, vibrato_cents=20.0))
    land = 4.5 * beat + 0.30                     # after the gliss
    sweep = ["D6", "C6", "A5", "G5", "F5", "D5", "C5", "A4", "G4", "F4"]
    down = gliss(sweep, 0.03, total, 4.5 * beat, rng, tau=0.45, gain=0.55)
    cadence = plucked([("D3+D4+A4+D5", 1)], beat, total, lambda f, d: fx.guzheng(f, 2.0, rng, tau=0.9, vibrato_cents=14),
                      start=land, strum=0.03)
    low = plucked([("D3", 4.0), ("D2+D3", 1.0)], beat, total, lambda f, d: fx.guzheng(f, 2.0, rng, tau=0.9, vibrato_cents=0))
    soft_gong = secs(total)
    fx.place(soft_gong, fx.gong(hz("D3"), total - land) * 0.6 + fx.gong(hz("D4"), total - land) * 0.2, land)
    mix = (fx.pan(zheng, -0.15) * 0.8 + fx.pan(down, 0.2) * 0.5 + fx.pan(cadence, 0.0) * 0.95
           + fx.pan(low, -0.3) * 0.45 + fx.pan(soft_gong, 0.25) * 0.22)
    return room(mix, rng, 1.6, 0.4, 0.3)


def bear(rng: np.random.Generator) -> np.ndarray:
    """The scarred brawler: heavy taiko under a low erhu on its inner string,
    the call growled out with slides, landing on a long D4 with wide vibrato
    over a double taiko hit and an odaiko boom. 120 BPM."""
    total, beat = 3.3, 0.5
    line: Score = [("D4", 0.5), ("F4", 0.5), ("G4", 1.0), ("A4", 0.75), ("G4", 0.25), ("F4", 0.5), ("D4", 2.2)]
    f0, amp, age = legato(line, beat, total, glide=0.03, attack=0.05, release=0.2, slides={2: 0.06, 6: 0.07})
    amp *= vx.curve([(0, 0.85), (1.5, 1.0), (2.6, 1.0), (3.3, 0.6)], len(amp))
    fiddle = erhu(f0, amp, age, rng, vib_cents=30.0, grit=0.5)
    low = erhu(f0 / 2, amp * 0.8, age, rng, vib_cents=30.0, grit=0.3)  # doubled an octave down (zhonghu-like)
    drums = secs(total)
    for b, g, f in [(0, 1.0, 70), (1, 0.8, 74), (2, 1.0, 70), (2.75, 0.55, 78), (3.0, 0.7, 74),
                    (3.5, 1.2, 64), (3.62, 0.7, 70)]:
        fx.place(drums, fx.taiko(rng, f, 1.0, 0.28, slap=0.3), b * beat, g)
    fx.place(drums, fx.taiko(rng, 46.0, 1.6, 0.5, slap=0.15), 3.5 * beat, 1.1)  # odaiko
    mix = fx.pan(fiddle, 0.15) * 0.42 + fx.pan(low, -0.15) * 0.22 + fx.pan(drums, 0.0) * 0.9
    return room(mix, rng, 1.2, 0.3, 0.22)


def rhino(rng: np.random.Generator) -> np.ndarray:
    """The grumpy general: a march. A low, brassy suona barks the call in dotted
    march rhythm over a marching drum and bass drum, ends 'ta-DUM' on A4 to D4
    with a big opera gong sagging down. 140 BPM."""
    total, beat = 3.4, 0.43
    line: Score = [("D4", 0.75), ("D4", 0.25), ("F4", 0.5), ("G4", 0.5), ("A4", 0.75), ("G4", 0.25),
                   ("A4", 0.5), ("C5", 0.5), ("D5", 1.0), ("A4", 0.5), ("D4", 1.6)]
    f0, amp, age = legato(line, beat, total, glide=0.015, attack=0.02, release=0.05, scoop=1.0)
    gaps = np.ones_like(amp)  # march articulation: a tiny gap before each note
    for at, _, _ in events(line, beat)[1:]:
        a = int(at * SR)
        gaps[max(0, a - int(0.03 * SR)):a] = 0.15
    amp *= fx.fft_band(gaps, high=200)
    horn = suona(f0, amp, age, rng, nasal=0.7, vib_cents=12.0)
    drums = secs(total)
    snare = [0, 0.5, 0.75, 1.0, 1.5, 1.75, 2.0, 2.5, 2.75, 3.0, 3.25, 3.5, 3.625, 3.75, 3.875]
    for b in snare:
        fx.place(drums, march_drum(rng), b * beat, 0.5 if b % 1 else 0.7)
    for b in [0, 1, 2, 3, 4]:
        fx.place(drums, fx.taiko(rng, 62, 0.6, 0.15, slap=0.2), b * beat, 0.8)
    for b, g in [(5.0, 0.9), (5.5, 1.3)]:
        fx.place(drums, fx.taiko(rng, 58, 1.0, 0.3, slap=0.3), b * beat, g)
        fx.place(drums, march_drum(rng), b * beat, 0.8)
    fx.place(drums, fx.cymbal(rng, 1.2, 0.35, 2500), 5.5 * beat, 0.25)
    fx.place(drums, fx.opera_gong(hz("D3"), 1.6, 1.08, 0.25, 0.7), 5.5 * beat, 0.45)  # daluo
    mix = fx.pan(horn, 0.1) * 0.45 + fx.pan(drums, -0.05) * 0.75
    return room(mix, rng, 1.0, 0.25, 0.2)


def elephant(rng: np.random.Generator) -> np.ndarray:
    """The wandering sage: a big temple gong, then the falling answer of the call
    on a low, breathy xiao (end-blown flute) over a deep D2 drone, and a second
    gong with an odaiko as it lands on D4. About 60 BPM, slow and deep."""
    total, beat = 3.5, 0.45
    line: Score = [("A4", 1.0), ("C5", 0.5), ("A4", 0.5), ("G4", 1.0), ("F4", 0.5), ("D4", 2.6)]
    f0, amp, age = legato(line, beat, total, start=0.25, glide=0.06, attack=0.09, release=0.35)
    flute = xiao(f0, amp, age, rng)
    big = vx.gong(rng)  # stereo, 2.5 s
    gongs = np.zeros((len(secs(total)), 2))
    land = 0.25 + 3.5 * beat
    for c in range(2):
        fx.place(gongs[:, c], big[:, c], 0.0, 0.8)
        fx.place(gongs[:, c], big[:, c], land, 0.65)
    drone = secs(total)
    t = np.arange(len(drone)) / SR
    drone += (fx.osc(hz("D2"), len(t)) + 0.3 * fx.osc(hz("D3"), len(t))) \
        * np.clip(t / 0.6, 0, 1) * np.clip((total - t) / 0.8, 0, 1)
    plucks = plucked([("D3", 3.5), ("D3+A3", 1.0)], beat, total, lambda f, d: fx.guzheng(f, 2.2, rng, tau=1.0, vibrato_cents=0),
                     start=0.0)
    boom = secs(total)
    fx.place(boom, fx.taiko(rng, 44.0, 1.5, 0.5, slap=0.1), land, 1.0)
    mix = (gongs * 0.55 + fx.pan(flute, 0.15) * 0.5 + fx.pan(drone, 0.0) * 0.18 + fx.pan(plucks, -0.25) * 0.5
           + fx.pan(boom, 0.0) * 0.9)
    return room(mix, rng, 2.0, 0.55, 0.3)


def tiger(rng: np.random.Generator) -> np.ndarray:
    """The fierce champion: a pipa tremolo climbs the pentatonic D4 to D5 with a
    swelling taiko roll; the pounce lands at 1.0 s on a cymbal crash, a big
    taiko and a full D strum, then the tremolo sings A5 C6 D6 and a final strum
    and taiko close it. 132 BPM (beat 0.2 s per tremolo step)."""
    total, beat = 3.3, 0.2
    climb: Score = [("D4", 1), ("F4", 1), ("G4", 1), ("A4", 1), ("C5", 1)]
    pounce = 1.0
    rise = tremolo(climb, beat, total, rng, rate=18, swell=(0.35, 1.0))
    top: Score = [("A5", 1.5), ("C6", 1.5), ("D6+A5", 4.0)]
    sing = tremolo(top, beat, total, rng, rate=16, start=pounce, swell=(0.9, 0.6))
    strums = plucked([("D4+A4+D5+A5", 1)], beat, total, lambda f, d: fx.pipa(f, 1.2, rng, tau=0.45), start=pounce, strum=0.01)
    fx.place(strums, plucked([("D3+A3+D4+A4+D5", 1)], beat, total, lambda f, d: fx.pipa(f, 1.2, rng, tau=0.5),
                             strum=0.012), 2.4)
    drums = secs(total)
    for k in range(14):  # roll swelling into the pounce
        fx.place(drums, fx.taiko(rng, 80, 0.3, 0.08, slap=0.4), k * pounce / 14, 0.15 + 0.5 * k / 14)
    fx.place(drums, fx.taiko(rng, 60, 1.2, 0.3), pounce, 1.3)
    fx.place(drums, fx.taiko(rng, 66, 0.8, 0.22), 2.4, 0.65)   # the close stays under the pounce
    fx.place(drums, fx.taiko(rng, 56, 1.0, 0.32), 2.52, 0.75)
    crash = secs(total)
    fx.place(crash, fx.cymbal(rng, 2.0, 0.6, 2200), pounce, 0.5)
    fx.place(crash, fx.cymbal(rng, 0.8, 0.25, 3500), 2.4, 0.18)
    mix = (fx.pan(rise, -0.2) * 0.42 + fx.pan(sing, 0.2) * 0.4 + fx.pan(strums, 0.0) * 0.45 + fx.pan(drums, 0.0) * 0.8
           + fx.stereo(crash, np.roll(crash, int(0.007 * SR))) * 0.6)
    return room(mix, rng, 1.2, 0.3, 0.22)


def monkey(rng: np.random.Generator) -> np.ndarray:
    """The trickster: a bouncy, staccato pipa jumps through the call with cheeky
    rests that two wood blocks fill (tok-tok), a twisting turn, then a
    'shave-and-a-haircut' button A4 to D5. 150 BPM."""
    total, beat = 3.0, 0.4
    line: Score = [("D5", 0.5), ("F5", 0.5), ("G5", 0.25), ("A5", 0.25), ("-", 0.5), ("C6", 0.5), ("A5", 0.5),
                   ("G5", 0.25), ("A5", 0.25), ("G5", 0.25), ("F5", 0.25), ("D5", 0.5), ("-", 0.5),
                   ("A4", 0.5), ("D5+D6", 1.0)]
    lute = plucked(line, beat, total, lambda f, d: fx.pipa(f, 0.5 if d < 0.5 else 1.2, rng, tau=0.09 if d < 0.4 else 0.4))
    blocks = secs(total)
    hi, lo = hz("A5") * 2, hz("D5") * 2
    for b, f, g in [(2.0, hi, 0.35), (2.25, lo, 0.4), (4.75, hi, 0.35), (5.0, lo, 0.45)] + \
            [(k * 0.5 + 0.25, lo if k % 2 else hi, 0.18) for k in range(9)]:
        fx.place(blocks, fx.wood_tok(f, 0.08, 0.015), b * beat, g)
    bass = plucked([("D3", 1), ("A3", 1), ("D3", 1), ("A3", 1), ("D3", 1), ("A2", 0.5), ("D3", 1)], beat, total, bass_pluck)
    drums = secs(total)
    fx.place(drums, fx.taiko(rng, 72, 0.8, 0.2), 5.5 * beat, 0.8)
    mix = fx.pan(lute, -0.1) * 0.55 + fx.pan(blocks, 0.35) * 0.6 + fx.pan(bass, 0.0) * 0.35 + fx.pan(drums, 0.0) * 0.6
    return room(mix, rng, 0.9, 0.2, 0.18)


def crane(rng: np.random.Generator) -> np.ndarray:
    """The elegant swordmaster: a graceful dizi flourish. A grace note into D5,
    the call rising to a held D6, a quick turn and trill around A5-C6, then the
    climb A5 C6 to a long D6 with vibrato, over sparse guzheng and a faint
    sword shimmer. Free time, about 100 BPM."""
    total, beat = 3.2, 0.3
    line: Score = [("C5", 0.15), ("D5", 1.0), ("F5", 0.5), ("G5", 0.5), ("A5", 0.25), ("C6", 0.25), ("D6", 1.4),
                   ("C6", 0.125), ("A5", 0.125), ("C6", 0.125), ("A5", 0.125), ("C6", 0.125), ("A5", 0.125),
                   ("C6", 0.125), ("A5", 0.125), ("G5", 0.25), ("A5", 0.25), ("C6", 0.25), ("D6", 2.6)]
    f0, amp, age = legato(line, beat, total, start=0.05, glide=0.012, attack=0.03, release=0.3)
    amp *= vx.curve([(0, 0.8), (1.2, 1.0), (2.2, 0.9), (3.2, 0.7)], len(amp))
    flute = wind(f0, amp, age, rng, buzz=0.3, vib_cents=16.0)
    flute = fx.fft_band(flute, high=6000)
    zheng = plucked([("D4+A4", 3.6), ("G4+D5", 2.0), ("-", 0.85), ("D4+A4+D5", 1)], beat, total,
                    lambda f, d: fx.guzheng(f, 1.8, rng, tau=0.8), start=0.05, strum=0.04)
    chimes = secs(total)
    for i, name in enumerate(["D6", "A5", "F5", "D5"]):
        fx.place(chimes, vx.chime(hz(name) * 2, 1.2, 0.5), 2.2 + i * 0.09, 0.12)
    shimmer = secs(total)
    sl = int(0.5 * SR)
    sweep = fx.fft_band(fx.noise(rng, sl), 5000, 11000) * vx.env([(0, 0), (0.05, 1), (0.5, 0)], sl)
    fx.place(shimmer, sweep, 2.2, 0.1)
    mix = (fx.pan(flute, 0.15) * 0.26 + fx.pan(zheng, -0.25) * 0.9 + fx.pan(chimes, 0.35) * 0.6
           + fx.pan(shimmer, -0.4) * 0.5)
    return room(mix, rng, 1.6, 0.4, 0.3)


def kangaroo(rng: np.random.Generator) -> np.ndarray:
    """The cocky boxer: punchy, syncopated drums (taiko kicks off the beat, glove
    smacks on 2 and 4) and a bouncy bass; hand bells play the call pushed off
    the beat, then the ring bell goes ding-ding and a final punch on D. 140 BPM."""
    total, beat = 3.0, 0.43
    line: Score = [("D5", 0.75), ("F5", 0.75), ("G5", 0.5), ("A5", 0.75), ("C6", 0.75), ("A5", 0.5)]
    bells = plucked(line, beat, total, lambda f, d: bell(f, 0.9, 0.35))
    fx.place(bells, plucked([("D5+A5+D6", 1)], beat, total, lambda f, d: bell(f, 1.4, 0.6), strum=0.0), 4.5 * beat)
    drums = secs(total)
    for b, g in [(0, 1.0), (0.75, 0.8), (1.5, 0.9), (2.25, 0.8), (2.75, 0.7), (3.5, 1.0), (4.5, 1.3)]:
        fx.place(drums, fx.taiko(rng, 90, 0.4, 0.09, slap=0.5), b * beat, g)
    for b in [1, 3, 3.75]:
        fx.place(drums, leather_punch(rng), b * beat, 0.7)
    fx.place(drums, leather_punch(rng), 4.5 * beat, 1.0)
    ring = secs(total)
    for b in [4.0, 4.25]:
        fx.place(ring, boxing_bell(rng), b * beat, 0.35)
    bass = plucked([("D3", 0.75), ("D3", 0.75), ("A2", 0.5), ("C3", 0.75), ("C3", 0.75), ("A2", 0.5),
                    ("-", 0.5), ("D3", 1.0)], beat, total, bass_pluck)
    mix = (fx.pan(bells, 0.25) * 0.4 + fx.pan(drums, -0.05) * 0.8 + fx.pan(ring, -0.3) * 0.5
           + fx.pan(bass, 0.0) * 0.5)
    return room(mix, rng, 0.8, 0.18, 0.15)


def rabbit(rng: np.random.Generator) -> np.ndarray:
    """The eager disciple: a bright, quick guzheng hopping up the call (each
    note bounced by a grace note from below), a hopping octave bass on every
    beat and muyu ticks, ending on a ringing D6 with a sparkling glissando up
    to D7. 200 BPM."""
    total, beat = 2.9, 0.3
    line: Score = [("D5", 0.5), ("F5", 0.5), ("G5", 0.5), ("A5", 0.5), ("C6", 0.5), ("A5", 0.25), ("C6", 0.25),
                   ("D6", 0.5), ("C6", 0.5), ("A5", 0.25), ("C6", 0.25), ("A5", 0.25), ("G5", 0.25),
                   ("A5", 0.5), ("C6", 0.5), ("D6+D5", 2.0)]
    zheng = plucked(line, beat, total, lambda f, d: fx.guzheng(f, 1.6 if d > 0.4 else 0.6, rng, tau=0.32 if d > 0.4 else 0.2,
                                                               vibrato_cents=8.0))
    scale = ["C5", "D5", "F5", "G5", "A5", "C6", "D6"]
    graces = secs(total)
    for at, note, length in events(line, beat)[:8]:
        if length >= 0.5 * beat and at > 0:  # a hop: flick the scale note below just before it
            below = scale[scale.index(note) - 1]
            fx.place(graces, fx.guzheng(hz(below), 0.2, rng, tau=0.1, vibrato_cents=0), at - 0.045)
    hop_bass = plucked([("D4", 0.5), ("A4", 0.5)] * 6, beat, total, lambda f, d: fx.guzheng(f, 0.5, rng, tau=0.2, vibrato_cents=0))
    land = 6.0 * beat
    landing = secs(total)  # both feet down: a small taiko and a low D under the last note
    fx.place(landing, fx.taiko(rng, hz("D2"), 0.6, 0.12, slap=0.3), land, 1.6)
    fx.place(landing, fx.guzheng(hz("D4"), 1.2, rng, tau=0.5, vibrato_cents=0) + fx.guzheng(hz("D3"), 1.2, rng, tau=0.6, vibrato_cents=0) * 0.7, land, 0.6)
    sparkle = gliss(["D6", "F6", "G6", "A6", "C7", "D7"], 0.025, total, land + 0.12, rng, tau=0.35, gain=0.35)
    ticks = secs(total)
    for k in range(12):
        fx.place(ticks, fx.ui_click(rng), k * 0.5 * beat, 0.12 if k % 2 else 0.2)
    mix = (fx.pan(zheng, 0.1) * 0.6 + fx.pan(graces, 0.1) * 0.25 + fx.pan(hop_bass, -0.3) * 0.3
           + fx.pan(sparkle, 0.3) * 0.5 + fx.pan(ticks, -0.2) * 0.8 + fx.pan(landing, 0.0) * 0.6)
    return room(mix, rng, 0.8, 0.2, 0.14)


def mouse(rng: np.random.Generator) -> np.ndarray:
    """The sneaky thief: a quiet pizzicato tiptoe (short, dry pipa plucks with
    rests between, soft muyu footsteps) up and down the call's notes, a frozen
    pause, a quick scurry up to D5, a hushed low D, and a tiny high D7 'wink'.
    About 100 BPM, tiptoeing in 8ths."""
    total, beat = 2.8, 0.3
    tiptoe: Score = [("D4", 0.25), ("-", 0.25), ("F4", 0.25), ("-", 0.25), ("G4", 0.25), ("-", 0.25),
                     ("A4", 0.25), ("-", 0.25), ("C5", 0.25), ("-", 0.25), ("A4", 0.25), ("-", 0.25),
                     ("G4", 0.25), ("-", 0.25), ("F4", 0.25), ("-", 1.0),
                     ("G4", 0.125), ("A4", 0.125), ("C5", 0.125), ("D5", 0.375), ("-", 0.75), ("D4+D5", 1.0)]
    pizz = plucked(tiptoe, beat, total, lambda f, d: fx.pipa(f, 0.4, rng, tau=0.06 if d < 0.5 else 0.35), strum=0.02)
    pizz = fx.fft_band(pizz, high=2800, slope=1.0)  # fingertip, not plectrum: a soft, dark pizzicato
    steps = secs(total)
    for at, _, _ in events(tiptoe, beat)[:8]:
        fx.place(steps, fx.ui_click(rng), at + 0.5 * 0.25 * beat, 0.12)
    steps = fx.fft_band(steps, high=2500, slope=1.0)
    bass = plucked([("D3", 4.0), ("-", 3.5), ("D3", 1.0)], beat, total, lambda f, d: fx.pipa(f, 0.5, rng, tau=0.1))
    wink_at = events(tiptoe, beat)[-1][0] + 0.4  # a beat of silence after the last pluck
    wink = secs(total)
    fx.place(wink, fx.guzheng(hz("D6") * 2, 1.0, rng, tau=0.4, vibrato_cents=0), wink_at, 1.0)
    fx.place(wink, vx.chime(hz("D6") * 2, 0.8, 0.3), wink_at, 0.25)
    mix = fx.pan(pizz, -0.1) * 0.55 + fx.pan(steps, 0.3) * 0.4 + fx.pan(bass, 0.0) * 0.3 + fx.pan(wink, 0.5) * 0.1
    return room(mix, rng, 0.9, 0.2, 0.2)


def frog(rng: np.random.Generator) -> np.ndarray:
    """The drunken master: a tipsy erhu slurs the call with big, sloppy slides
    and a pitch that wanders around the note, overshooting the A; a 'hic!'
    cuts it off, then it slides down the answer onto a D5 that sags flat and
    pulls itself back up. A lazy, late guzheng and a wobbly bass. About 80 BPM."""
    total, beat = 3.4, 0.42
    line: Score = [("D5", 0.75), ("F5", 0.5), ("G5", 0.85), ("A5", 0.2), ("C6", 0.5), ("A5", 0.95), ("-", 0.55),
                   ("G5", 0.35), ("F5", 0.35), ("D5", 2.3)]
    f0, amp, age = legato(line, beat, total, glide=0.08, attack=0.06, release=0.06,
                          slides={2: 0.12, 3: 0.02, 7: 0.1, 9: 0.15})
    n = len(f0)
    t = np.arange(n) / SR
    wander = 0.45 * np.sin(2 * np.pi * 1.3 * t) + 0.3 * vx.smooth_noise(rng, n, 2.0)      # semitones
    land = sum(b for _, b in line[:9]) * beat
    sag = -0.6 * np.clip((t - land - 0.25) / 0.3, 0, 1) * np.clip(1 - (t - land - 0.75) / 0.35, 0, 1)
    f0 = f0 * 2 ** ((wander * 0.5 + sag) / 12)
    amp *= 0.8 + 0.2 * np.sin(2 * np.pi * 0.9 * t + 1.0)                                  # swaying bow
    fiddle = erhu(f0, amp, age, rng, vib_cents=35.0, grit=0.3)
    hic_at = sum(b for _, b in line[:6]) * beat
    hic = secs(total)
    fx.place(hic, hiccup(rng), hic_at + 0.03)
    fx.place(hic, fx.wood_tok(hz("A5"), 0.08, 0.012), hic_at + 0.03, 0.25)
    zheng = plucked([("D4+A4", 3.0), ("-", 2.8), ("D4+A4+D5", 1)], beat, total,
                    lambda f, d: fx.guzheng(f, 1.6, rng, tau=0.7), start=0.12, strum=0.06)
    bass = secs(total)
    for at, name in [(0.0, "D3"), (1.25 * beat, "A2"), (land + 0.08, "D3")]:
        bl = int(0.6 * SR)
        bt = np.arange(bl) / SR
        bend = hz(name) * 2 ** (-1.5 * bt / 12)               # each note droops
        fx.place(bass, fx.osc(bend, bl) * fx.attack_decay(bt, 0.01, 0.25), at, 1.0)
    mix = (fx.pan(fiddle, 0.1) * 0.36 + fx.pan(hic, -0.25) * 0.5 + fx.pan(zheng, -0.3) * 0.7
           + fx.pan(bass, 0.0) * 0.4)
    return room(mix, rng, 1.2, 0.3, 0.22)


def duck(rng: np.random.Generator) -> np.ndarray:
    """The pompous scholar: a stately, nasal suona puffs out the call in dotted
    rhythm with a trill on the C6, the small opera gong (xiaoluo) sliding up on
    the strong beats, then a 'QUACK' takes the downbeat before the final D5,
    which the suona holds with self-satisfied vibrato. About 140 BPM, stately."""
    total, beat = 3.5, 0.42
    line: Score = [("D5", 0.75), ("F5", 0.25), ("G5", 1.0), ("A5", 0.75), ("C6", 0.125), ("D6", 0.125),
                   ("C6", 0.125), ("D6", 0.125), ("C6", 0.25), ("A5", 1.0), ("G5", 0.5), ("F5", 0.5),
                   ("-", 0.6), ("D5", 1.5)]
    f0, amp, age = legato(line, beat, total, glide=0.018, attack=0.025, release=0.12, scoop=1.5)
    horn = suona(f0, amp, age, rng, nasal=1.2, vib_cents=24.0)
    quack_at = sum(b for _, b in line[:12]) * beat
    accents = secs(total)
    fx.place(accents, vx._quack(rng, 0.24, [(0, 560), (0.08, 620), (0.24, 470)]), quack_at, 0.9)
    perc = secs(total)
    for b in [0.0, 2.0, 4.0]:
        fx.place(perc, fx.opera_gong(hz("A5"), 0.8, 0.85, 0.06, 0.35), b * beat, 0.35)
    for b in [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]:
        fx.place(perc, fx.bangu(rng), b * beat + 0.5 * beat, 0.25)
    final = quack_at + 0.6 * beat
    fx.place(perc, fx.taiko(rng, 66, 1.0, 0.28), final, 0.9)
    fx.place(perc, fx.opera_gong(hz("D5"), 1.4, 0.85, 0.08, 0.5), final, 0.4)
    fx.place(perc, fx.opera_gong(hz("D3"), 1.4, 1.08, 0.25, 0.6), final, 0.3)
    mix = fx.pan(horn, -0.1) * 0.34 + fx.pan(accents, 0.3) * 0.5 + fx.pan(perc, 0.1) * 0.75
    return room(mix, rng, 1.1, 0.28, 0.2)


def unicorn(rng: np.random.Generator) -> np.ndarray:
    """Princess Sparkle, the diva: her entrance. A crystal-chime cascade and a
    guzheng glissando sweep up to D7 ('ta-da!'); then the erhu, doubled by a
    soft dizi, sings the call like an aria (D5 F5 G5 up to a scooped A5 and a
    long, dramatic C6), holds its breath in a grand pause full of twinkles,
    swoops A5 C6 onto a huge D6 with wide vibrato over a cymbal swell, a big
    temple gong and a full D strum, and flicks one last sparkle up to D7 as
    she takes her bow. About 100 BPM, rubato, in a big hall."""
    total, beat = 3.4, 0.3
    entrance = 0.32
    line: Score = [("D5", 0.5), ("F5", 0.5), ("G5", 0.5), ("A5", 1.0), ("C6", 1.6), ("-", 0.55),
                   ("A5", 0.2), ("C6", 0.25), ("D6", 3.6)]
    land = entrance + sum(b for _, b in line[:-1]) * beat
    f0, amp, age = legato(line, beat, total, start=entrance, glide=0.025, attack=0.04, release=0.3, scoop=1.2,
                          slides={3: 0.045, 4: 0.06, 7: 0.03, 8: 0.05})
    amp *= vx.curve([(0, 0.75), (1.0, 0.95), (land, 1.0), (total, 0.75)], len(amp))
    diva = erhu(f0, amp, age, rng, vib_cents=32.0, grit=0.15)
    flute = wind(f0, amp * 0.8, age, rng, buzz=0.2, vib_cents=20.0)
    flute = fx.fft_band(flute, high=5000)

    # the entrance: crystal chimes and a guzheng glissando sweeping up
    sweep_up = ["D5", "F5", "G5", "A5", "C6", "D6", "F6", "G6", "A6", "C7", "D7"]
    zheng_up = gliss(sweep_up, 0.026, total, 0.0, rng, tau=0.4, gain=0.6)
    chimes = secs(total)
    for i, name in enumerate(["D6", "F6", "G6", "A6", "C7", "D7"]):
        fx.place(chimes, vx.chime(hz(name), 1.0, 0.45), 0.02 + i * 0.045, 0.35 + 0.08 * i)
    pause = land - 0.45 * beat - 0.55 * beat           # the grand pause: she lets the moment shine
    for i, name in enumerate(["A6", "D7", "F6", "C7"]):
        fx.place(chimes, vx.chime(hz(name), 0.8, 0.3), pause + i * 0.04, 0.3)
    for i, name in enumerate(["D6", "F6", "A6", "D7"]):  # the bow: a last sparkle up to D7
        fx.place(chimes, vx.chime(hz(name), 1.0, 0.5), land + 0.75 + i * 0.05, 0.3)

    # rolling guzheng under the aria, a full D strum and a gliss as she lands
    harp: Score = [("D3", 0.45), ("A3", 0.45), ("D4", 0.45), ("F4", 0.45), ("A4", 0.45), ("D4", 0.45),
                   ("G3", 0.45), ("C4", 0.45), ("G4", 0.45)]  # stops before the grand pause
    zheng = plucked(harp, beat, total, lambda f, d: fx.guzheng(f, 1.4, rng, tau=0.6, vibrato_cents=6.0), start=entrance)
    fx.place(zheng, plucked([("D3+A3+D4+D5", 1)], beat, total,
                            lambda f, d: fx.guzheng(f, 2.0, rng, tau=0.9, vibrato_cents=10.0), strum=0.03), land)
    fx.place(zheng, gliss(["D5", "F5", "G5", "A5", "C6", "D6"], 0.03, total, 0.0, rng, tau=0.5, gain=0.3),
             land + 0.12)

    # the swell into her high note, the gong and a soft low drum under it
    swell_n = int(0.45 * SR)
    shimmer = fx.fft_band(fx.noise(rng, swell_n), 5000, 12000) * np.linspace(0, 1, swell_n) ** 2.5
    hall = secs(total)
    fx.place(hall, shimmer, land - 0.45, 0.25)
    fx.place(hall, fx.cymbal(rng, 1.4, 0.45, 4000), land, 0.22)
    big = vx.gong(rng)
    gongs = np.zeros((len(hall), 2))
    for c in range(2):
        fx.place(gongs[:, c], big[:, c], land, 0.5)
    drums = secs(total)
    fx.place(drums, fx.taiko(rng, 58, 1.2, 0.35, slap=0.15), land, 0.8)

    mix = (fx.pan(diva, 0.05) * 0.46 + fx.pan(flute, -0.1) * 0.12 + fx.pan(zheng_up, -0.3) * 0.5
           + fx.pan(chimes, 0.35) * 0.32 + fx.pan(zheng, -0.2) * 0.55 + fx.stereo(hall, np.roll(hall, int(0.006 * SR))) * 0.6
           + gongs * 0.4 + fx.pan(drums, 0.0) * 0.6)
    return room(mix, rng, 2.0, 0.55, 0.32)


JINGLES: dict[str, Callable[[np.random.Generator], np.ndarray]] = {
    "panda": panda, "bear": bear, "rhino": rhino, "elephant": elephant,
    "tiger": tiger, "monkey": monkey, "crane": crane, "kangaroo": kangaroo,
    "rabbit": rabbit, "mouse": mouse, "frog": frog, "duck": duck,
    "unicorn": unicorn,
}


# --- Levels, rendering, analysis ---------------------------------------------------------

def k_weight(x: np.ndarray) -> np.ndarray:
    """Approximate ITU-R BS.1770 K-weighting: a high-pass near 60 Hz and a +4 dB
    shelf above about 1.5 kHz."""
    n = len(x)
    pad = n + SR // 10
    spec = np.fft.rfft(x, pad)
    f = np.maximum(np.fft.rfftfreq(pad, 1 / SR), 1e-3)
    gain = 1 / np.sqrt(1 + (60.0 / f) ** 4) * (1 + (10 ** (4 / 20) - 1) / (1 + (1500.0 / f) ** 2))
    return np.fft.irfft(spec * gain, pad)[:n]


def loudness(x: np.ndarray) -> float:
    """Gated loudness of a stereo signal in dB (like LUFS): K-weighted mean
    square over 400 ms blocks (100 ms hop), dropping blocks 10 dB under the
    ungated level so the fading tail does not count."""
    w = np.stack([k_weight(x[:, c]) for c in range(x.shape[1])], axis=1)
    block, hop = int(0.4 * SR), int(0.1 * SR)
    ms = np.array([np.mean(np.sum(w[i:i + block] ** 2, axis=1)) for i in range(0, max(1, len(w) - block), hop)])
    ms = ms[ms > 1e-10]
    rel = np.mean(ms) * 0.1
    return float(-0.691 + 10 * np.log10(np.mean(ms[ms > rel]) + 1e-12))


def limit(x: np.ndarray, ceiling: float) -> tuple[np.ndarray, float]:
    """Smooth peak limiter: the gain needed to keep every sample under the
    ceiling, held across LIMITER_HOLD and smoothed over LIMITER_RELEASE (the
    hold is wider than the smoothing, so the smoothed gain never lets a peak
    through). Returns the limited signal and the deepest gain reduction in dB."""
    need = np.minimum(1.0, ceiling / (np.max(np.abs(x), axis=1) + 1e-12))
    h = int(LIMITER_HOLD * SR)
    held = np.lib.stride_tricks.sliding_window_view(np.pad(need, h, constant_values=1.0), 2 * h + 1).min(axis=1)
    r = int(LIMITER_RELEASE * SR) | 1
    r = min(r, 2 * h + 1)
    kernel = np.ones(r) / r
    gain = np.convolve(np.pad(held, r // 2, mode="edge"), kernel, mode="valid")
    gain = np.minimum(gain, need)  # belt and braces
    return x * gain[:, None], float(-20 * np.log10(gain.min()))


def fade_ends(x: np.ndarray, fade_in: float = 0.004, fade_out: float = 0.35) -> np.ndarray:
    """Raised-cosine fades, so the first and last samples are exactly zero."""
    x = x.copy()
    a, b = int(fade_in * SR), int(fade_out * SR)
    x[:a] *= (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a)))[:, None]
    x[-b:] *= (0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b)))[:, None]
    return x


def render(name: str) -> tuple[np.ndarray, float]:
    """Render, remove DC, fade the ends, match loudness, then limit to -1 dBFS.
    The gain is refined twice so the loudness after limiting hits the target."""
    x = JINGLES[name](fx.rng_for("victory_" + name)).astype(float)
    f, db, width = PRESENCE_DIP
    x = np.stack([vx.eq(x[:, c], peaks=[(f, db, width)]) for c in range(2)], axis=1)
    x = x - x.mean(axis=0)
    x = fade_ends(x)
    ceiling = 10 ** (PEAK_DBFS / 20)
    gain_db = TARGET_LOUDNESS - loudness(x)
    for _ in range(3):
        y, reduction = limit(x * 10 ** (gain_db / 20), ceiling)
        gain_db += TARGET_LOUDNESS - loudness(y)
    y, reduction = limit(x * 10 ** (gain_db / 20), ceiling)
    return y, reduction


def onsets_report(mono: np.ndarray) -> float:
    """Time of the loudest 10 ms block (where the jingle's big hit lands)."""
    w = int(0.01 * SR)
    blocks = np.abs(mono[: len(mono) // w * w]).reshape(-1, w).max(axis=1)
    return float(np.argmax(blocks) * 0.01)


PITCH_CLASSES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def final_pitch_class(mono: np.ndarray) -> str:
    """Pitch class of the strongest fundamental over the last second before the
    fade (the cadence should land on D). A harmonic product spectrum over
    120-1300 Hz, so a D's own 3rd harmonic (an A) is not mistaken for the note."""
    seg = mono[-int(1.35 * SR):-int(0.35 * SR)]
    n = 1 << 18
    spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n))
    freqs = np.fft.rfftfreq(n, 1 / SR)
    hps = spec.copy()
    for h in (2, 3, 4):
        hps[: len(spec) // h] *= spec[::h][: len(spec) // h]
    band = (freqs >= 120) & (freqs <= 1300)
    f0 = freqs[band][np.argmax(hps[band])]
    return PITCH_CLASSES[int(round(69 + 12 * np.log2(f0 / 440.0))) % 12]


def analyse(name: str, path: Path, reduction: float) -> dict:
    raw = fx.read_wav(path)
    x = raw / 32768
    mono = x.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono)) ** 2
    freqs = np.fft.rfftfreq(len(mono), 1 / SR)
    tail = np.abs(mono[-int(0.3 * SR):]).max()
    return {
        "name": f"victory_{name}",
        "ch": raw.shape[1],
        "dur": len(raw) / SR,
        "peak": 20 * np.log10(np.abs(x).max()),
        "rms": 20 * np.log10(np.sqrt(np.mean(x ** 2))),
        "lufs": loudness(x),
        "gr": reduction,
        "band": spec[(freqs >= 2000) & (freqs <= 5000)].sum() / spec.sum() * 100,
        "clip": int(np.sum(np.abs(raw) >= 32767)),
        "dc": mono.mean(),
        "first": int(np.abs(raw[0]).max()),
        "last": int(np.abs(raw[-1]).max()),
        "hit": onsets_report(mono),
        "tail": 20 * np.log10(tail + 1e-9),
        "final": final_pitch_class(mono),
        "silent": float(np.mean(np.abs(mono[: -int(0.3 * SR)]) < 10 ** (-60 / 20)) * 100),
    }


def main(argv: list[str]) -> int:
    if "--list" in argv:
        print("\n".join(JINGLES))
        return 0
    names = argv or list(JINGLES)
    unknown = [n for n in names if n not in JINGLES]
    if unknown:
        print(f"unknown animal(s): {', '.join(unknown)}; try --list", file=sys.stderr)
        return 1
    rows = []
    for name in names:
        path = OUT_DIR / f"victory_{name}.wav"
        y, reduction = render(name)
        fx.write_wav(path, y)
        rows.append(analyse(name, path, reduction))
    print(f"{'file':<18}{'ch':>3}{'dur s':>7}{'peak':>7}{'rms':>7}{'loud':>7}{'GR dB':>7}{'2-5k%':>7}"
          f"{'clip':>5}{'dc':>9}{'first':>6}{'last':>5}{'hit s':>7}{'tail':>7}{'quiet%':>7}{'ends':>5}")
    print("(loud = gated K-weighted loudness, about LUFS; GR = deepest limiter gain reduction;"
          " hit = loudest moment;\n tail = peak dB of the last 0.3 s; quiet% = share under -60 dB before the tail;"
          " ends = strongest pitch class of the last second, should be D)")
    for r in rows:
        print(f"{r['name']:<18}{r['ch']:>3}{r['dur']:>7.2f}{r['peak']:>7.2f}{r['rms']:>7.1f}{r['lufs']:>7.1f}"
              f"{r['gr']:>7.1f}{r['band']:>7.1f}{r['clip']:>5}{r['dc']:>9.1e}{r['first']:>6}{r['last']:>5}"
              f"{r['hit']:>7.2f}{r['tail']:>7.1f}{r['silent']:>7.1f}{r['final']:>5}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
