#!/usr/bin/env python3
"""Zoon main theme: plays on the main menu and in the Room while friends wait.

Renders assets/audio/music/menu_theme.wav (16-bit PCM, 44.1 kHz, stereo).

A light, calm but inviting tune on Chinese instruments, so it sits with the
victory jingles and the Chinese sound effects: a bed under the menu UI and its
muyu clicks, not a standalone piece.

Key:    D minor pentatonic (D F G A C), E only as a passing note.
Tempo:  96 BPM, 4/4, felt calmly (long notes, no swing, no big drums).
Loop:   20 bars = 80 beats = 50.000 s = 2,205,000 samples, seamless.
        Everything that rings past the end of bar 20 (string tails, reverb,
        echoes) is folded back onto the start, and all effects are circular,
        so the file loops with no seam: loop the whole file.

Form (bars):
     1-2   Intro   a guzheng glissando, soft yangqin arpeggios, muyu ticks.
     3-10  A       the dizi states the Zoon call (3-4), the guzheng answers
                   lower (5-6), the dizi calls again up to D6 (7-8), then a
                   gentle cadence phrase (9-10).
    11-16  B       the erhu sings the call's rhythm moved onto F (relative-
                   major colour); soft pipa chords, a sheng pad and a yangqin
                   tremolo swell.
    17-20  A'      dizi and guzheng (an octave below) play the call together,
                   one last rising run to D6 and the falling answer to D5,
                   and a glissando leads back into the intro.

Instruments: guzheng, pipa and dizi from make_sfx.py, erhu from
make_victory.py; yangqin, sheng, muyu, small drum (tanggu) and hand bell are
defined here. Low guzheng strings play the bass.

Run:  python3 tools/audio/compose_menu_theme.py
Needs Python 3 and numpy only. The random seed is fixed, so the output is
byte-identical between runs.
"""

from __future__ import annotations

import math
import pathlib
import sys
import wave

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import make_sfx as fx  # noqa: E402  (guzheng, pipa, dizi, filters)
import make_victory as mv  # noqa: E402  (erhu, legato contours, loudness meter)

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

TIMING_JITTER_S = 0.005
VELOCITY_JITTER = 0.06
PRESENCE_DIP_DB = -4.0       # master dip around 3.2 kHz: room for the sound effects
PEAK_DBFS = -1.0

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = ROOT / "assets" / "audio" / "music" / "menu_theme.wav"
STINGERS = ["sfx/round_win.wav", "sfx/match_win.wav", "sfx/victory_panda.wav", "sfx/ui_click.wav"]

rng = np.random.default_rng(SEED)

# --------------------------------------------------------------------------
# Notes and score parsing


def note_freq(name: str) -> float:
    """'D5' -> Hz (naturals only; the key needs no sharps or flats)."""
    return fx.pitch(name)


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
    #          yangqin / pipa voicing (low -> high)   bass root, fifth
    "Dm7":   (["D4", "F4", "A4", "C5"], "D2", "A2"),
    "Csus2": (["C4", "D4", "G4", "C5"], "C2", "G2"),
    "Gsus":  (["G3", "C4", "D4", "G4"], "G2", "D3"),
    "F6":    (["F4", "A4", "C5", "D5"], "F2", "C3"),
    "Am7":   (["A3", "C4", "G4", "A4"], "A2", "C3"),
}

PROGRESSION = [
    "Dm7", "Csus2",                                            # intro   1-2
    "Dm7", "Dm7", "Csus2", "Dm7", "Dm7", "F6", "Gsus", "Am7",  # A       3-10
    "F6", "Csus2", "Gsus", "Dm7", "F6", "Am7",                 # B      11-16
    "Dm7", "Dm7", "F6", "Gsus",                                # A'     17-20
]
assert len(PROGRESSION) == BARS

SECTION = ["intro"] * 2 + ["A"] * 8 + ["B"] * 6 + ["A2"] * 4

# --------------------------------------------------------------------------
# Melody parts. Each line is (start bar, start beat, notes); the blown and
# bowed lines are rendered phrase by phrase so their pitch glides between notes.

DIZI_LINES = [
    (3, 0, ZOON_CALL),                                                    # the call
    (7, 0, "D5:.5 F5:.5 G5:1 A5:.5 C6:.5 D6:1 | C6:.5 A5:.5 G5:1 A5:2"),  # up to D6
    (9, 0, "G5:.5 A5:.5 G5:.5 F5:.5 D5:1 F5:.5 G5:.5 | A5:2 C6:.5 A5:.5 G5:.5"),
    (16, 3, "A4:.5 C5:.5 | " + ZOON_CALL),                                # pickup + call
    (19, 0, "D5:.5 F5:.5 G5:.5 A5:.5 C6:1 D6:1 | C6:.5 A5:.5 G5:1 D5:2"),
]

# B: the erhu takes the call's rhythm moved onto F, then varies it.
ERHU_LINES = [
    (10, 3.5, "C5:.5 | F5:.5 A5:.5 C6:1 D6:.5 C6:.5 A5:1 | G5:.5 A5:.5 G5:1 D5:.5 C5:.5 D5:1 "
            "| G5:.5 C6:.5 D6:1 C6:.5 A5:.5 G5:1 | F5:.5 G5:.5 A5:2.5"),
    (15, 0, "C6:.5 D6:.5 C6:.5 A5:.5 G5:.5 A5:.5 C6:1 | A5:1 G5:.5 E5:.5 D5:1"),
]

GUZHENG_LEAD = (
    phrase(4, 3, "G4:.5 A4:.5")                                                   # pickup
    + phrase(5, 0, "A4:.5 C5:.5 D5:1 F5:.5 G5:.5 F5:1 | D5:.5 C5:.5 D5:2")       # answer
    + phrase(6, 3, "A4:.5 C5:.5")                                                 # pickup
    + phrase(17, 0, ZOON_CALL_LOW)                                                # doubles the dizi
    + phrase(18, 3, "A4:.5")
)

# Guzheng glissandi over the open strings, landing on the next downbeat.
GLISS_INTO_BARS = [3, 11, 17, 21]   # 21 = bar 1 again, across the loop seam
GLISS_STRINGS = ["D4", "F4", "G4", "A4", "C5", "D5", "F5", "G5", "A5"]
GLISS_STEP_BEATS = 0.09

# Hand bell on the first beat of each section.
BELL_BARS = [1, 11, 17]

# --------------------------------------------------------------------------
# Accompaniment generated from the progression


def yangqin_part() -> list[tuple[float, str, float, float]]:
    """(beat, note, beats, velocity). Rolling 8th-note arpeggios in the intro, A
    and A'; in B only a soft tremolo swell on the chord's top note every other bar."""
    events = []
    arp = [0, 2, 3, 2, 1, 2, 3, 2]
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        voicing = CHORDS[chord][0]
        bar_t = i * BEATS_PER_BAR
        if section == "B":
            if i % 2 == 0:
                top = voicing[-1]
                for k in range(int(2.0 / 0.125)):        # 2 beats of 32nd-ish tremolo
                    frac = k / 16
                    vel = 0.12 + 0.3 * math.sin(math.pi * frac)
                    events.append((bar_t + 2.0 + k * 0.125, top, 0.25, vel))
            continue
        for step, idx in enumerate(arp):
            vel = 0.7 if step % 4 == 0 else 0.45
            if section == "intro":
                vel *= 0.8
            events.append((bar_t + step * 0.5, voicing[idx], 0.5, vel))
    return events


def pipa_part() -> list[tuple[float, str, float, float]]:
    """Soft rolled chords in B only: on beat 1 and the 'and' of 3."""
    events = []
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        if section != "B":
            continue
        bar_t = i * BEATS_PER_BAR
        for beat, vel in ((0.0, 0.6), (2.5, 0.4)):
            for k, name in enumerate(CHORDS[chord][0]):
                events.append((bar_t + beat + k * 0.04, name, 1.0, vel * (0.8 + 0.07 * k)))
    return events


def sheng_part() -> list[tuple[float, list[str], float]]:
    """(beat, chord notes, beats): a soft held pad through B and A'."""
    out = []
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        if section in ("B", "A2"):
            out.append((i * BEATS_PER_BAR, CHORDS[chord][0][:3], 4.0))
    return out


def bass_part() -> list[tuple[float, str, float, float]]:
    """Low guzheng strings: the root (with its octave) on 1, the fifth on the 'and' of 2.
    B only plays the root, and the intro starts quietly."""
    events = []
    for i, (chord, section) in enumerate(zip(PROGRESSION, SECTION)):
        _, root, fifth = CHORDS[chord]
        octave = root[:-1] + str(int(root[-1]) + 1)
        bar_t = i * BEATS_PER_BAR
        level = 0.7 if section == "intro" else 1.0
        events.append((bar_t, root, 3.5, level))
        events.append((bar_t + 0.02, octave, 3.5, 0.5 * level))
        if section != "B":
            events.append((bar_t + 2.5, fifth, 1.5, 0.55 * level))
    return events


def percussion() -> dict[str, list[tuple[float, float]]]:
    """(beat, velocity) for muyu (two pitches) and the small drum."""
    muyu_hi, muyu_lo, drum = [], [], []
    for i, section in enumerate(SECTION):
        b = i * BEATS_PER_BAR
        bar_no = i + 1
        if section == "intro":
            muyu_lo += [(b + 1, 0.5), (b + 3, 0.5)]
            continue
        if section == "B":
            muyu_lo += [(b + 1, 0.45), (b + 3, 0.45)]
            drum += [(b, 0.45)]
        else:
            muyu_hi += [(b + 1, 0.5), (b + 3, 0.5), (b + 3.5, 0.3)]
            muyu_lo += [(b + 1.5, 0.35)]
            drum += [(b, 0.6), (b + 2.5, 0.35)]
        if bar_no in (10, 16, 20):                       # soft roll into the next section
            drum += [(b + 3.0, 0.3), (b + 3.25, 0.35), (b + 3.5, 0.42), (b + 3.75, 0.5)]
    return {"muyu_hi": muyu_hi, "muyu_lo": muyu_lo, "drum": drum}


# --------------------------------------------------------------------------
# Instruments defined here. Each returns a mono array starting at the onset.

YANGQIN_BODY = [(160.0, 0.05), (310.0, 0.04), (590.0, 0.03), (1050.0, 0.02), (1900.0, 0.01)]


def damp(x: np.ndarray, at_s: float, tc: float = 0.12) -> np.ndarray:
    """A hand or finger stops the string at `at_s` seconds."""
    t = np.arange(len(x)) / SR
    return x * np.where(t < at_s, 1.0, np.exp(-(t - at_s) / tc))


def guzheng(freq: float, dur_s: float, vel: float, ring_s: float = 1.6, tau: float = 0.7,
            vibrato_cents: float = 14.0) -> np.ndarray:
    """make_sfx's guzheng, held for the note and its ring, then damped."""
    x = fx.guzheng(freq, dur_s + ring_s, rng, tau=tau, vibrato_cents=vibrato_cents)
    return fx.fade(damp(x, dur_s + ring_s * 0.6), 0.001, 0.05) * vel


def bass_string(freq: float, dur_s: float, vel: float) -> np.ndarray:
    """A low guzheng string: long, warm, no vibrato, a soft fingertip (pick noise filtered off)."""
    x = fx.guzheng(freq, dur_s + 0.8, rng, tau=1.4, vibrato_cents=0.0)
    x = fx.fft_band(x, high=1800, slope=1.5)
    return fx.fade(damp(x, dur_s, 0.25), 0.001, 0.05) * vel


def yangqin(freq: float, dur_s: float, vel: float) -> np.ndarray:
    """Yangqin (hammered dulcimer): soft bamboo beaters on courses of steel
    strings tuned a little apart, so each note shimmers as it rings."""
    x = fx.string_pluck(freq, dur_s + 1.2, rng, pluck_pos=0.11, rolloff=1.45, inharmonicity=8e-5,
                        tau_fund=0.8, tau_5k=0.035, bend=0.0, bend_tc=0.01, vibrato_cents=0.0,
                        vibrato_delay=0.0, detune_hz=1.3, pick_noise=0.12, pick_band=(600.0, 2500.0),
                        body=YANGQIN_BODY, body_wet=0.4, max_freq=8000.0)
    return fx.fade(damp(x, dur_s + 0.7, 0.15), 0.001, 0.04) * vel


def pipa(freq: float, dur_s: float, vel: float) -> np.ndarray:
    """make_sfx's pipa, played softly (its plectrum click filtered down)."""
    x = fx.pipa(freq, dur_s + 0.6, rng, tau=0.35)
    x = fx.fft_band(x, high=3000, slope=1.0)
    return fx.fade(x, 0.001, 0.04) * vel


def sheng(notes: list[str], dur_s: float, vel: float) -> np.ndarray:
    """Sheng (mouth organ): free reeds, a reedy chord that breathes in and out."""
    n = int((dur_s + 0.4) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for name in notes:
        f = note_freq(name) * (1 + 0.0015 * np.sin(2 * np.pi * 0.3 * t + rng.uniform(0, 6.28)))
        ph = 2 * np.pi * np.cumsum(f) / SR
        for h in range(1, 9):
            out += (1.0 if h % 2 else 0.55) / h ** 1.3 * np.sin(h * ph)
    out = fx.fft_band(out, high=1600, slope=1.5)
    env = np.clip(t / 0.5, 0, 1) * np.clip((dur_s + 0.4 - t) / 0.6, 0, 1)
    swell = 0.8 + 0.2 * np.sin(np.pi * np.clip(t / dur_s, 0, 1))
    return out / (np.max(np.abs(out)) + 1e-12) * env * swell * vel


def muyu(freq: float, vel: float) -> np.ndarray:
    """Muyu (wooden fish), as the menu click but lower: a hollow cavity tone
    with a slight pitch drop and a rounded mallet."""
    t = np.arange(int(0.16 * SR)) / SR
    f = freq * (1 + 0.03 * np.exp(-t / 0.004))
    hollow = fx.osc(f, len(t)) * fx.attack_decay(t, 0.0015, 0.03)
    shell = 0.18 * fx.osc(f * 2.42, len(t)) * fx.decay(t, 0.008)
    return fx.fade(hollow + shell, 0.0005, 0.02) * vel


def small_drum(vel: float) -> np.ndarray:
    """Tanggu-like small barrel drum, played softly near the rim: a round,
    falling skin tone and a short muffled slap."""
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    f = 118.0 + 60.0 * np.exp(-t / 0.03)
    tone = fx.osc(f, n) * fx.decay(t, 0.16) + 0.25 * fx.osc(f * 1.58, n) * fx.decay(t, 0.06)
    slap = fx.fft_band(fx.noise(rng, n), 150, 1200) * fx.decay(t, 0.015)
    return fx.fade(tone + 0.5 * slap, 0.0005, 0.05) * vel


def hand_bell(freq: float, vel: float) -> np.ndarray:
    """make_victory's small hand bell, softened."""
    return fx.fade(mv.bell(freq, 2.5, tc=0.8), 0.001, 0.1) * vel


# --------------------------------------------------------------------------
# Rendering onto the loop


def beat_to_sample(beat: float, humanise: bool = True) -> int:
    t = beat * BEAT_S
    if humanise:
        t += rng.normal(0.0, TIMING_JITTER_S)
    return int(round(t * SR)) % LOOP_SAMPLES            # notes nudged before 0 wrap to the end


def human_vel(vel: float) -> float:
    return float(np.clip(vel * rng.normal(1.0, VELOCITY_JITTER), 0.03, 1.2))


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


def render_plucked(events, instrument, gain: float) -> np.ndarray:
    """events: (beat, note, beats) or (beat, note, beats, velocity)."""
    bus = Bus()
    for ev in events:
        beat, name, dur = ev[:3]
        vel = ev[3] if len(ev) > 3 else (1.0 if beat % 1.0 == 0.0 else 0.85)
        bus.add(beat_to_sample(beat), instrument(note_freq(name), dur * BEAT_S, human_vel(vel)))
    return bus.looped() * gain


def render_hits(hits, make, gain: float) -> np.ndarray:
    bus = Bus()
    for beat, vel in hits:
        bus.add(beat_to_sample(beat), make(human_vel(vel)))
    return bus.looped() * gain


def score_of(text: str) -> mv.Score:
    """Phrase text -> make_victory Score [(note or '-', beats)]."""
    out: mv.Score = []
    for token in text.split():
        if token == "|":
            continue
        name, dur = token.split(":")
        out.append(("-" if name == "r" else name, float(dur)))
    return out


def render_line(lines, voice, glide: float, attack: float, release: float, scoop: float) -> np.ndarray:
    """A blown or bowed line: each phrase is rendered with gliding pitch and
    breathing level (make_victory.legato) and placed on the loop."""
    bus = Bus()
    for bar, beat, text in lines:
        score = score_of(text)
        beats = sum(d for _, d in score)
        total = beats * BEAT_S + release + 0.4
        f0, amp, age = mv.legato(score, BEAT_S, total, start=0.0, glide=glide, attack=attack,
                                 release=release, scoop=scoop)
        # The phrase swells a little to its middle and relaxes at the end.
        n = len(amp)
        shape = 0.85 + 0.15 * np.sin(np.pi * np.clip(np.arange(n) / (beats * BEAT_S * SR), 0, 1))
        sound = voice(f0, amp * shape, age)
        bus.add(beat_to_sample((bar - 1) * BEATS_PER_BAR + beat, humanise=False), fx.fade(sound, 0.002, 0.05))
    return bus.looped()


def dizi_voice(f0: np.ndarray, amp: np.ndarray, age: np.ndarray) -> np.ndarray:
    """Dizi with a light membrane buzz (calm) and a held-note vibrato, top rounded off."""
    x = mv.wind(f0, amp, age, rng, buzz=0.18, vib_cents=13.0)
    return fx.fft_band(x, high=4500, slope=1.5)


def erhu_voice(f0: np.ndarray, amp: np.ndarray, age: np.ndarray) -> np.ndarray:
    """Erhu, sweet rather than gritty: little bow rasp, a singing vibrato."""
    x = mv.erhu(f0, amp, age, rng, vib_cents=18.0, grit=0.12)
    return fx.fft_band(x, low=150, high=4000, slope=1.5)


def glissandi() -> np.ndarray:
    """Guzheng sweeps up the open strings, landing on each GLISS_INTO_BARS downbeat."""
    bus = Bus()
    for bar in GLISS_INTO_BARS:
        land = (bar - 1) * BEATS_PER_BAR
        first = land - len(GLISS_STRINGS) * GLISS_STEP_BEATS
        for k, name in enumerate(GLISS_STRINGS):
            level = 0.25 + 0.5 * (k + 1) / len(GLISS_STRINGS)
            x = fx.guzheng(note_freq(name), 1.4, rng, tau=0.5, vibrato_cents=0.0)
            bus.add(beat_to_sample(first + k * GLISS_STEP_BEATS, humanise=False), fx.fade(x, 0.001, 0.05) * level)
    return bus.looped()


# --------------------------------------------------------------------------
# Effects (all circular, so they wrap around the loop seam)


def circular_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n = len(x)
    padded = np.zeros(n)
    padded[:len(ir)] = ir
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(padded), n)


def reverb_ir(seed_offset: int, seconds: float = 2.4) -> np.ndarray:
    """Courtyard hall: pre-delay, a few early reflections, then a darkening tail."""
    local = np.random.default_rng(SEED + seed_offset)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    tail = local.standard_normal(n) * np.exp(-t / 0.38)
    tail *= np.minimum(1.0, t / 0.04)
    bright = fx.fft_band(tail, high=5000, slope=1.0) * np.exp(-t / 0.25)
    dark = fx.fft_band(tail, high=1400, slope=1.0)
    ir = 0.35 * bright + 0.65 * dark
    for delay_ms, amp in ((13, 0.5), (19, -0.35), (29, 0.3), (37, -0.25)):
        ir[int((delay_ms + seed_offset) * SR / 1000)] += amp * 4
    ir = np.concatenate([np.zeros(int(0.028 * SR)), ir])
    return ir / np.sqrt(np.sum(ir ** 2))


def master_eq(x: np.ndarray) -> np.ndarray:
    """Circular EQ: high-pass below 35 Hz (and no DC), dip 2-5 kHz for the sound effects,
    a gentle roll-off above 9 kHz."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    with np.errstate(divide="ignore"):
        hp = 1.0 / np.sqrt(1.0 + (35.0 / np.maximum(f, 1e-9)) ** 4)
    dip_depth = 1.0 - 10 ** (PRESENCE_DIP_DB / 20)
    dip = 1.0 - dip_depth * np.exp(-(np.log2(np.maximum(f, 1.0) / 3200.0) / 0.8) ** 2)
    air = 1.0 / np.sqrt(1.0 + (f / 9000.0) ** 2)
    gain = hp * dip * air
    gain[0] = 0.0
    return np.fft.irfft(spec * gain, len(x))


# --------------------------------------------------------------------------


def mix() -> np.ndarray:
    drums = percussion()

    print("rendering dizi, erhu ...")
    dizi = render_line(DIZI_LINES, dizi_voice, glide=0.018, attack=0.05, release=0.18, scoop=0.6) * 0.20
    erhu = render_line(ERHU_LINES, erhu_voice, glide=0.045, attack=0.08, release=0.25, scoop=0.0) * 0.27
    print("rendering strings ...")
    zheng = render_plucked(GUZHENG_LEAD, guzheng, 0.55)
    gliss = glissandi() * 0.28
    yq = render_plucked(yangqin_part(), yangqin, 0.30)
    pp = render_plucked(pipa_part(), pipa, 0.22)
    bass = render_plucked(bass_part(), bass_string, 0.42)
    bus = Bus()
    for beat, notes, beats in sheng_part():
        bus.add(beat_to_sample(beat, humanise=False), sheng(notes, beats * BEAT_S, 1.0))
    pad = bus.looped() * 0.07
    print("rendering percussion ...")
    muyu_bus = (render_hits(drums["muyu_hi"], lambda v: muyu(note_freq("D5"), v), 0.26)
                + render_hits(drums["muyu_lo"], lambda v: muyu(note_freq("A4"), v), 0.26))
    drum_bus = render_hits(drums["drum"], small_drum, 0.35)
    bell_bus = render_hits([((b - 1) * BEATS_PER_BAR, 0.7) for b in BELL_BARS],
                           lambda v: hand_bell(note_freq("D6"), v), 0.09)

    #          signal     pan    reverb send
    tracks = [(dizi,      -0.15, 0.35),
              (erhu,       0.15, 0.30),
              (zheng,      0.25, 0.25),
              (gliss,     -0.3,  0.35),
              (yq,        -0.4,  0.25),
              (pp,         0.4,  0.20),
              (pad,        0.0,  0.30),
              (bass,       0.0,  0.08),
              (muyu_bus,   0.35, 0.20),
              (drum_bus,  -0.1,  0.18),
              (bell_bus,   0.5,  0.45)]

    names = ["dizi", "erhu", "guzheng", "gliss", "yangqin", "pipa", "sheng", "bass", "muyu", "drum", "bell"]
    for name, (signal, _, _) in zip(names, tracks):
        print(f"  part {name:8s} rms {20 * math.log10(np.sqrt(np.mean(signal ** 2)) + 1e-12):6.1f}  "
              f"peak {20 * math.log10(np.max(np.abs(signal)) + 1e-12):6.1f}")

    dry = np.zeros((2, LOOP_SAMPLES))
    send = np.zeros(LOOP_SAMPLES)
    for signal, position, amount in tracks:
        dry += fx.pan(signal, position).T
        send += signal * amount

    # A soft echo on the dizi (dotted quarter), for space.
    d = int(round(1.5 * BEAT_S * SR))
    dry[0] += 0.14 * np.roll(dizi, d)
    dry[1] += 0.10 * np.roll(dizi, 2 * d)

    print("reverb and master ...")
    wet = np.vstack([circular_convolve(send, reverb_ir(0)),
                     circular_convolve(send, reverb_ir(3))])
    out = dry + 0.8 * wet

    out = np.vstack([master_eq(out[0]), master_eq(out[1])])
    print(f"  pre-master peak {20 * math.log10(np.max(np.abs(out))):.1f} dB")
    out /= np.max(np.abs(out))
    out = np.tanh(1.2 * out) / math.tanh(1.2)           # gentle glue on the pluck peaks
    out -= out.mean(axis=1, keepdims=True)
    return out / np.max(np.abs(out)) * 10 ** (PEAK_DBFS / 20)


def write_wav(path: pathlib.Path, stereo: np.ndarray) -> np.ndarray:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(np.round(stereo.T * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return pcm


def read_wav(path: pathlib.Path) -> np.ndarray:
    """-> float (n, 2)."""
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768.0
    x = x.reshape(-1, ch)
    return x if ch == 2 else np.repeat(x, 2, axis=1)


def band_share(x: np.ndarray, lo: float, hi: float) -> float:
    spec = np.abs(np.fft.rfft(x.mean(axis=1))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return float(spec[(f >= lo) & (f < hi)].sum() / spec.sum())


def report(pcm: np.ndarray) -> None:
    x = pcm.astype(np.float64) / 32768.0
    peak = np.max(np.abs(x))
    rms = np.sqrt(np.mean(x ** 2))
    clipped = int(np.sum(np.abs(pcm.astype(np.int32)) >= 32767))
    dc = x.mean(axis=0)
    seam = np.abs(x[0] - x[-1])
    typical = np.median(np.abs(np.diff(x, axis=0)), axis=0)
    p99 = np.percentile(np.abs(np.diff(x, axis=0)), 99, axis=0)
    win = SR // 2
    windows = x[: len(x) // win * win].reshape(-1, win, 2)
    quietest = np.min(np.sqrt(np.mean(windows ** 2, axis=(1, 2))))
    loud = mv.loudness(x)
    print(f"wrote {OUT_PATH}")
    print(f"  duration   {len(x) / SR:.3f} s  ({len(x)} samples, {BARS} bars, "
          f"{BARS * BEATS_PER_BAR} beats @ {BPM} BPM)")
    print(f"  peak       {20 * math.log10(peak):.2f} dBFS")
    print(f"  rms        {20 * math.log10(rms):.2f} dBFS")
    print(f"  loudness   {loud:.1f} dB (gated K-weighted, as make_victory.py)")
    print(f"  clipped    {clipped} samples")
    print(f"  dc offset  L {dc[0]:+.6f}  R {dc[1]:+.6f}")
    print(f"  seam jump  L {seam[0]:.5f}  R {seam[1]:.5f}   "
          f"(median step L {typical[0]:.5f} R {typical[1]:.5f}, 99th pct {p99[0]:.5f})")
    print(f"  quietest 0.5 s window  {20 * math.log10(quietest + 1e-12):.1f} dBFS rms")
    print(f"  energy 2-5 kHz  {100 * band_share(x, 2000, 5000):.2f} %")
    print(f"  file size  {OUT_PATH.stat().st_size / 1e6:.2f} MB")
    for name in STINGERS:
        path = ROOT / "assets" / "audio" / name
        if path.exists():
            s = read_wav(path)
            print(f"  compare    {name:24s} loudness {mv.loudness(s):6.1f} dB  "
                  f"2-5 kHz {100 * band_share(s, 2000, 5000):5.2f} %")


def main() -> None:
    pcm = write_wav(OUT_PATH, mix())
    report(pcm)


if __name__ == "__main__":
    main()
