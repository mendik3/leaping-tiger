#!/usr/bin/env python3
"""Render the fighter-select pick calls to assets/audio/sfx/pick_<animal>.wav.

When the local player clicks an animal on the fighter-select screen, that
animal answers: its own call (growl, trumpet, quack...), sometimes a tiny hint
of its Signature, and a shared tail so the twelve feel like one set: a short
guzheng pluck in D minor pentatonic, the note set by the archetype (Heavy D4,
Medium A4, Light D5), with a soft muyu tick for the Heavies' low pluck.

Pure Python 3 + numpy; the voice and instrument models are imported from
make_voice.py (formant voice, trumpet, squeak, croak, quack) and make_sfx.py
(guzheng, muyu-like wood tok). Every call has a fixed seed, so the output is
byte-identical between runs.

    python3 tools/audio/make_picks.py              # render them all
    python3 tools/audio/make_picks.py tiger duck   # render only these
    python3 tools/audio/make_picks.py --list

Levels: every file is matched to the same gated K-weighted loudness
(PICK_LOUDNESS, a little under the stingers' -12.5 on the same meter) and then
smoothly limited to -1 dBFS. Mono, non-positional (a UI sound).
"""

from __future__ import annotations

import sys
from pathlib import Path
from typing import Callable

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_sfx as fx  # noqa: E402  (guzheng, wood tok, WAV writer, analysis)
import make_victory as vic  # noqa: E402  (gated K-weighted loudness meter and limiter)
import make_voice as vx  # noqa: E402  (formant voice and animal call models)

SR = fx.SR
OUT_DIR = fx.OUT_DIR
PEAK_DBFS = -1.0
PICK_LOUDNESS = -14.0      # gated K-weighted dB; stingers sit at -12.5, so these are 1.5 dB under
TAIL_GAIN = 0.32           # guzheng tail level against the call's peak (1.0)
FADE_IN = 0.003
FADE_OUT = 0.06

# Shared tail note per archetype (D minor pentatonic), and when it lands (s).
TAIL_NOTE = {"Heavy": "D4", "Medium": "A4", "Light": "D5"}

n_of = vx.n_of
times = vx.times
silence = vx.silence
curve = vx.curve
env = vx.env
place = vx.place


# --- Shared pieces ------------------------------------------------------------------

def peak_norm(x: np.ndarray) -> np.ndarray:
    return x / (np.max(np.abs(x)) + 1e-12)


def tail(rng: np.random.Generator, archetype: str, length: float) -> np.ndarray:
    """The set's signature tail: a short guzheng pluck on the archetype's note
    (no vibrato, a shortened ring), plus a muyu tick a fifth up for the Heavies
    so their low pluck still reads on small speakers."""
    note = fx.NOTE[TAIL_NOTE[archetype]]
    pluck = fx.guzheng(note, length, rng, tau=0.35, vibrato_cents=0.0)
    pluck = peak_norm(pluck)
    if archetype == "Heavy":
        place(pluck, peak_norm(fx.wood_tok(fx.NOTE["A5"], 0.08, 0.012)), 0.0, 0.35)
    return pluck


def finish(call: np.ndarray, rng: np.random.Generator, archetype: str, tail_at: float, total: float) -> np.ndarray:
    """Call (peak 1) plus the shared tail at `tail_at`, cut to `total` seconds."""
    out = silence(total)
    place(out, peak_norm(call), 0.0)
    place(out, tail(rng, archetype, total - tail_at), tail_at, TAIL_GAIN)
    return out


def grunt(rng: np.random.Generator, length: float, f0_pts: list[tuple[float, float]],
          vowels: list[tuple[float, str]], scale: float = 1.0, shape: list[tuple[float, float]] | None = None,
          **voice_args) -> np.ndarray:
    """One voiced syllable: a formant voice on a pitch glide with a punchy envelope."""
    m = n_of(length)
    f0 = curve(f0_pts, m, log=True)
    v = vx.formant_voice(f0, vx.vowel_track(vowels, m, scale), rng, **voice_args)
    shape = shape or [(0, 0), (0.008, 1.0), (length * 0.6, 0.85), (length, 0)]
    return v * env(shape, m)


def boing(rng: np.random.Generator, length: float, f0: float = 115.0) -> np.ndarray:
    """A jaw-harp spring "boyoyoing": a steady reedy buzz whose resonance leaps
    up and wobbles back down at 14 Hz."""
    m = n_of(length)
    t = times(length)
    centre = 500 + 1500 * (1 - np.exp(-t / 0.02)) * np.exp(-t / 0.25)
    centre *= 1 + 0.35 * np.exp(-t / 0.18) * np.sin(2 * np.pi * 14 * t)
    v = vx.formant_voice(np.full(m, f0), [(centre, 220, 1.0), (centre * 2.1, 400, 0.3)], rng, tilt=0.4, jitter=0.0)
    return v * env([(0, 0), (0.004, 1), (length * 0.5, 0.6), (length, 0)], m)


# --- Heavy ------------------------------------------------------------------------------

def panda(rng: np.random.Generator) -> np.ndarray:
    """Happy chuff: two quick breathy nasal "hmf-HMF!" grunts climbing 140 -> 175 Hz,
    and a little rolling bump under them (Rolling Ball)."""
    total = 0.7
    call = silence(total)
    place(call, vx.noise_burst(rng, 0.03, 600, 3500, 0.01), 0.0, 0.25)
    place(call, grunt(rng, 0.09, [(0, 140), (0.09, 150)], [(0, "u"), (0.09, "ʌ")], 1.05,
                      tilt=0.9, growl=0.2, breath=0.45), 0.01, 0.75)
    place(call, vx.noise_burst(rng, 0.03, 600, 3500, 0.01), 0.12, 0.3)
    place(call, grunt(rng, 0.15, [(0, 160), (0.06, 178), (0.15, 165)], [(0, "u"), (0.05, "a"), (0.15, "ʌ")], 1.05,
                      tilt=0.85, growl=0.2, breath=0.4), 0.13)
    t = times(0.25)
    rumble = vx.fft_band(vx.noise(rng, len(t)), 40, 260) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t) ** 2)
    place(call, rumble * env([(0, 0), (0.04, 1), (0.25, 0)], len(t)), 0.2, 0.35)
    place(call, vx.thump(120, 60, 0.12, 0.035), 0.3, 0.45)
    return finish(call, rng, "Heavy", 0.3, total)


def bear(rng: np.random.Generator) -> np.ndarray:
    """Grunt-roar: a short "hrrr-ROAR" (f0 85 -> 118 -> 90 Hz, heavy flutter),
    a ground thump at its peak (Salmon Slam)."""
    total = 0.8
    call = silence(total)
    roar = grunt(rng, 0.44, [(0, 82), (0.1, 118), (0.3, 110), (0.44, 86)], [(0, "o"), (0.1, "a"), (0.44, "o")], 0.95,
                 shape=[(0, 0), (0.02, 0.5), (0.1, 1.0), (0.3, 0.85), (0.44, 0)],
                 tilt=0.75, growl=0.8, growl_rate=40, breath=0.35, jitter=0.03)
    place(call, vx.saturate(roar, 2.4), 0.0)
    place(call, vx.thump(110, 45, 0.3, 0.09), 0.1, 0.8)
    place(call, vx.noise_burst(rng, 0.12, 80, 700, 0.03), 0.1, 0.3)
    return finish(call, rng, "Heavy", 0.42, total)


def rhino(rng: np.random.Generator) -> np.ndarray:
    """Snort and stomp: one big nostril snort with a voiced rumble, then two
    hoof stomps, da-DUM (Stampede)."""
    total = 0.72
    call = silence(total)
    length = 0.16
    m = n_of(length)
    hiss = vx.noise(rng, m)
    snort = vx.svf(hiss, curve([(0, 450), (length, 340)], m), 3.0) + 0.5 * vx.svf(hiss, 1150, 4.0)
    rumble = vx.formant_voice(curve([(0, 105), (length, 88)], m, log=True), [(380, 150, 1.0), (950, 200, 0.4)],
                              rng, growl=0.9, growl_rate=60)
    layer = snort / np.std(snort) + 1.2 * rumble / (np.std(rumble) + 1e-12)
    place(call, vx.saturate(layer * env([(0, 0), (0.006, 1), (0.08, 0.8), (length, 0)], m), 2.5), 0.0)
    for at, gain in [(0.2, 0.7), (0.29, 1.0)]:
        place(call, vx.thump(100, 48, 0.18, 0.05), at, gain * 0.55)
        place(call, vx.noise_burst(rng, 0.06, 80, 1500, 0.012), at, 0.4 * gain)
    return finish(call, rng, "Heavy", 0.3, total)


def elephant(rng: np.random.Generator) -> np.ndarray:
    """Trumpet: a short brassy toot scooping up D3 -> A3 and holding, with a low
    whoomph under the onset (a short cousin of the Trumpet Signature)."""
    total = 0.82
    m = n_of(0.45)
    f0 = curve([(0, 150), (0.06, 212), (0.09, 221), (0.36, 219), (0.45, 196)], m, log=True)
    amp = env([(0, 0), (0.03, 0.6), (0.08, 1.0), (0.32, 0.85), (0.45, 0)], m)
    call = silence(total)
    place(call, vx._trumpet(rng, f0, amp), 0.0)
    place(call, vx.noise_burst(rng, 0.1, 900, 4000, 0.02), 0.0, 0.12)
    place(call, vx.thump(70, 40, 0.35, 0.12), 0.01, 0.6)
    return finish(call, rng, "Heavy", 0.4, total)


# --- Medium ------------------------------------------------------------------------------

def tiger(rng: np.random.Generator) -> np.ndarray:
    """Growl-roar: a low growl rising into a gravelly "RRAAWR" (f0 150 -> 310 ->
    220 Hz) with a pounce swish under the peak."""
    total = 0.8
    call = silence(total)
    m = n_of(0.46)
    f0 = curve([(0, 150), (0.1, 260), (0.18, 310), (0.32, 285), (0.46, 215)], m, log=True)
    roar = vx.formant_voice(f0, vx.vowel_track([(0, "u"), (0.12, "a"), (0.46, "o")], m, 1.0, bws=(160, 200, 300)),
                            rng, tilt=0.7, growl=0.75, growl_rate=50, breath=0.5, jitter=0.03)
    roar *= env([(0, 0), (0.02, 0.45), (0.12, 1.0), (0.32, 0.85), (0.46, 0)], m)
    place(call, vx.saturate(roar, 2.3), 0.0)
    place(call, vx.whoosh(rng, 0.2, [(0, 700), (0.12, 2800), (0.2, 1200)], [(0, 0), (0.12, 1), (0.2, 0)]), 0.1, 0.5)
    return finish(call, rng, "Medium", 0.4, total)


def monkey(rng: np.random.Generator) -> np.ndarray:
    """Chatter-screech: "ook-ook-EEE!" two quick hoots (420, 480 Hz) and a
    screech up to 1050 Hz, a staff swish on the last."""
    total = 0.7
    call = silence(total)
    for at, length, fa, fb in [(0.0, 0.07, 400, 440), (0.09, 0.07, 460, 500)]:
        place(call, grunt(rng, length, [(0, fa), (length, fb)], [(0, "u"), (length, "o")], 1.15,
                          tilt=0.9, jitter=0.02, breath=0.15), at, 0.85)
    place(call, grunt(rng, 0.2, [(0, 700), (0.05, 1050), (0.14, 1000), (0.2, 820)], [(0, "a"), (0.06, "i"), (0.2, "e")],
                      1.5, shape=[(0, 0), (0.01, 1.0), (0.12, 0.9), (0.2, 0)],
                      tilt=0.6, jitter=0.03, growl=0.45, growl_rate=70, breath=0.2), 0.18)
    m = n_of(0.22)
    t = times(0.22)
    spin = 1100 * 2 ** (1.0 * np.sin(2 * np.pi * t / 0.22 - np.pi / 2))
    place(call, vx.svf(vx.noise(rng, m), spin, 1.8) * env([(0, 0), (0.05, 1), (0.22, 0)], m), 0.2, 0.35)
    return finish(call, rng, "Medium", 0.36, total)


def crane(rng: np.random.Generator) -> np.ndarray:
    """Crane call: a bugling "kr-KROO" pair (f0 430 then 520 Hz) with the crane's
    rolling rattle, and a single wind-chime D6."""
    total = 0.78
    call = silence(total)
    for at, length, pts, gain in [(0.0, 0.1, [(0, 410), (0.1, 440)], 0.7),
                                  (0.12, 0.26, [(0, 480), (0.05, 525), (0.2, 515), (0.26, 450)], 1.0)]:
        m = n_of(length)
        cry = vx.formant_voice(curve(pts, m, log=True),
                               vx.vowel_track([(0, "u"), (length * 0.3, "a"), (length, "o")], m, 1.25, bws=(120, 160, 260)),
                               rng, tilt=0.6, growl=0.35, growl_rate=45, jitter=0.01)
        cry *= 1 + 0.35 * np.sin(2 * np.pi * 22 * times(length))
        cry = vx.saturate(cry * env([(0, 0), (0.01, 1.0), (length * 0.7, 0.9), (length, 0)], m), 1.8)
        place(call, cry, at, gain)
    place(call, vx.chime(fx.NOTE["D6"], 0.4, 0.15), 0.34, 0.12)
    return finish(call, rng, "Medium", 0.38, total)


def kangaroo(rng: np.random.Generator) -> np.ndarray:
    """Boing and grunt: a jaw-harp spring "boyoyoing" (the hop) and a punchy
    "hup!" grunt at 270 Hz on the landing, with a leather smack."""
    total = 0.68
    call = silence(total)
    place(call, boing(rng, 0.3), 0.0, 0.8)
    place(call, grunt(rng, 0.12, [(0, 285), (0.12, 240)], [(0, "ʌ"), (0.12, "a")], 1.05,
                      tilt=0.8, growl=0.3, breath=0.4), 0.2)
    place(call, vx.noise_burst(rng, 0.06, 400, 4000, 0.01), 0.2, 0.5)
    place(call, vx.thump(180, 80, 0.2, 0.05), 0.2, 0.7)
    return finish(call, rng, "Medium", 0.34, total)


# --- Light ----------------------------------------------------------------------------------

def rabbit(rng: np.random.Generator) -> np.ndarray:
    """Thump and squeak: two quick hind-foot thumps (the rabbit's stomp) and a
    bright squeak 1350 -> 1800 Hz, a pinch of dirt under the feet (Burrow)."""
    total = 0.6
    call = silence(total)
    for at, gain in [(0.0, 0.8), (0.07, 1.0)]:
        place(call, vx.thump(160, 70, 0.1, 0.025), at, gain)
        place(call, vx.noise_burst(rng, 0.03, 300, 3000, 0.006), at, 0.3 * gain)
    place(call, vx._squeak(rng, 0.14, [(0, 1350), (0.06, 1800), (0.14, 1550)], 2.8), 0.15, 0.85)
    return finish(call, rng, "Light", 0.27, total)


def mouse(rng: np.random.Generator) -> np.ndarray:
    """Squeak: "eek-EEK!" two tiny squeaks chirping up to 3400 Hz with a few
    pattering steps (Scurry)."""
    total = 0.5
    call = silence(total)
    place(call, vx._squeak(rng, 0.05, [(0, 2700), (0.05, 3200)], 4.5), 0.0, 0.8)
    place(call, vx._squeak(rng, 0.08, [(0, 2900), (0.03, 3450), (0.08, 3200)], 4.5), 0.08)
    at = 0.03
    for k in range(5):
        place(call, vx.noise_burst(rng, 0.012, 2000, 6000, 0.0018), at, 0.2)
        place(call, vx.thump(900, 500, 0.02, 0.004), at, 0.12)
        at += 0.025 + 0.006 * rng.random()
    return finish(call, rng, "Light", 0.18, total)


def frog(rng: np.random.Generator) -> np.ndarray:
    """Croak: a pulsed "rib-BIT" (f0 620 then 700 Hz) and a quick tongue "thwip"
    out and back (Tongue Lash)."""
    total = 0.7
    call = silence(total)
    place(call, vx._croak(rng, 0.1, [(0, 600), (0.1, 650)], 40.0), 0.0, 0.85)
    place(call, vx._croak(rng, 0.11, [(0, 720), (0.11, 680)], 55.0), 0.13)
    m = n_of(0.12)
    zip_out = vx.osc(curve([(0, 400), (0.08, 2200), (0.12, 600)], m, log=True), m)
    zip_out *= env([(0, 0), (0.01, 1), (0.12, 0)], m) * (1 + 0.4 * np.sin(2 * np.pi * 60 * times(0.12)))
    place(call, zip_out, 0.26, 0.35)
    place(call, vx.noise_burst(rng, 0.04, 500, 3000, 0.008), 0.33, 0.45)
    return finish(call, rng, "Light", 0.32, total)


def duck(rng: np.random.Generator) -> np.ndarray:
    """Quack-quack: two quacks (f0 ~720 then 760 Hz), the second louder, and one
    busy wing flap (Flap)."""
    total = 0.62
    call = silence(total)
    place(call, vx._quack(rng, 0.11, [(0, 700), (0.11, 730)]), 0.0, 0.7)
    place(call, vx._quack(rng, 0.15, [(0, 750), (0.15, 770)]), 0.14)
    for at in (0.12, 0.22):
        flap = vx.noise_burst(rng, 0.08, 400, 3500, 0.02, attack=0.015)
        place(call, flap, at, 0.35)
    return finish(call, rng, "Light", 0.3, total)


# --- Secret ---------------------------------------------------------------------------------

def unicorn(rng: np.random.Generator) -> np.ndarray:
    """Princess Sparkle (Medium): a short diva whinny scooping up to D5 with a
    trembling shake, a sniffy nostril flutter and one dainty hoof clop."""
    total = 0.8
    call = silence(total)
    place(call, vx._neigh(rng, 0.36, [(0, 400), (0.07, 560), (0.12, 587), (0.28, 587), (0.36, 523)],
                          [(0, "i"), (0.12, "i"), (0.24, "e"), (0.36, "a")],
                          shake_pts=[(0, 0), (0.12, 0.3), (0.36, 1.0)], shake_rate=20.0, vibrato=0.02,
                          shape=[(0, 0), (0.012, 1.0), (0.26, 0.9), (0.36, 0)]), 0.0)
    place(call, vx._snort(rng, 0.12, 36.0), 0.37, 0.07)
    place(call, vx._clop(rng, 1.05), 0.4, 0.22)
    return finish(call, rng, "Medium", 0.4, total)


PICKS: dict[str, tuple[str, Callable[[np.random.Generator], np.ndarray]]] = {
    "panda": ("Heavy", panda), "bear": ("Heavy", bear), "rhino": ("Heavy", rhino), "elephant": ("Heavy", elephant),
    "tiger": ("Medium", tiger), "monkey": ("Medium", monkey), "crane": ("Medium", crane),
    "kangaroo": ("Medium", kangaroo),
    "rabbit": ("Light", rabbit), "mouse": ("Light", mouse), "frog": ("Light", frog), "duck": ("Light", duck),
    "unicorn": ("Medium", unicorn),
}


# --- Render and analyse ------------------------------------------------------------------

def render(animal: str) -> tuple[np.ndarray, float]:
    """Render, remove DC, fade the ends, match loudness, limit to -1 dBFS.
    Returns the mono signal and the deepest limiter gain reduction (dB)."""
    _, func = PICKS[animal]
    x = func(fx.rng_for("pick_" + animal)).astype(float)
    x = vx.fade(x - x.mean(), FADE_IN, FADE_OUT)[:, None]
    ceiling = 10 ** (PEAK_DBFS / 20)
    gain_db = PICK_LOUDNESS - vic.loudness(x)
    for _ in range(3):
        y, _ = vic.limit(x * 10 ** (gain_db / 20), ceiling)
        gain_db += PICK_LOUDNESS - vic.loudness(y)
    y, reduction = vic.limit(x * 10 ** (gain_db / 20), ceiling)
    y = y[:, 0] - y[:, 0].mean()                 # the limiter can leave a hair of DC on thumps
    return vx.fade(y, 0.002, 0.005), reduction  # re-close the ends on an exact zero


def main(argv: list[str]) -> int:
    if "--list" in argv:
        print("\n".join(f"pick_{a}" for a in PICKS))
        return 0
    names = [a.removeprefix("pick_") for a in argv] or list(PICKS)
    unknown = [a for a in names if a not in PICKS]
    if unknown:
        print(f"unknown animal(s): {', '.join(unknown)}; try --list", file=sys.stderr)
        return 1
    print(f"{'file':<15}{'dur s':>7}{'peak':>7}{'rms':>7}{'LUFS~':>7}{'atk ms':>8}{'centr Hz':>9}"
          f"{'1-5k %':>7}{'lim dB':>7}{'clip':>5}{'dc':>9}{'start':>6}{'end':>5}")
    for animal in names:
        name = f"pick_{animal}"
        path = OUT_DIR / f"{name}.wav"
        y, reduction = render(animal)
        fx.write_wav(path, y)
        r = fx.analyse(name, path)
        loud = vic.loudness(fx.read_wav(path) / 32768)
        print(f"{name:<15}{r['dur']:>7.3f}{r['peak']:>7.1f}{r['rms']:>7.1f}{loud:>7.1f}{r['attack']:>8.1f}"
              f"{r['centroid']:>9.0f}{r['band']:>7.0f}{reduction:>7.1f}{r['clip']:>5}{r['dc']:>9.1e}"
              f"{r['start']:>6}{r['end']:>5}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
