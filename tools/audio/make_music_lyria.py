#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy", "soundfile"]
# ///
"""Leaping Tiger's soundtrack from Lyria 3 Pro through OpenRouter (ADR 0019).

Each track is asked for as a full song, kept as delivered in tools/audio/music_takes/, and
the loops the game plays are cut from it here, so they can be cut again without a new song.

    uv run tools/audio/make_music_lyria.py fetch [track ...]   # 2 on-key songs per track (~$0.08 each)
    uv run tools/audio/make_music_lyria.py cut [track ...]     # find each take's loops; cut points -> manifest
    uv run tools/audio/make_music_lyria.py page                # review pages: art/trials/music_lyria_full/review/
    uv run tools/audio/make_music_lyria.py pick title=title_s4101 ...   # the take a track ships
    uv run tools/audio/make_music_lyria.py ship [track ...]    # write the picks' Oggs to assets/audio/music/
    uv run tools/audio/make_music_lyria.py list                # tracks, takes, keys, cuts, picks

`ship` needs no network and no key: it reads the cached song and the cut points in the
manifest. Key: OPENROUTER_API_KEY (ADR 0017; tools/openrouter_env.py where present), never printed.
"""
from __future__ import annotations

import base64
import datetime
import html
import json
import os
import subprocess
import sys
import threading
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "audio"))
import make_music as mm  # noqa: E402  (the master, the Ogg writer and the analysis)

SR = 44100
TAKES = ROOT / "tools" / "audio" / "music_takes"
MANIFEST = TAKES / "manifest.json"
MUSIC = ROOT / "assets" / "audio" / "music"
REVIEW = ROOT / "art" / "trials" / "music_lyria_full"
URL = "https://openrouter.ai/api/v1/chat/completions"
PRO = "google/lyria-3-pro-preview"
TAKES_WANTED = 2      # on-key songs per track
MAX_SD_ASKS = 5       # songs asked for a Sudden death song (one is enough)
MAX_ASKS = 8          # songs asked for per track before settling for a one-semitone shift
SD_MIN_GAIN = 1.5     # dB of intensity a Sudden death stretch must add over the main loop
SD_MIN_MATCH = 0.75   # how well a Sudden death stretch must loop (the main loops score about 0.85-0.92)
XFADE = 0.05          # seconds: the crossfade at a loop's seam


def api_key() -> str:
    """The OpenRouter key: tools/openrouter_env.py where it exists, else OPENROUTER_API_KEY."""
    try:
        import openrouter_env  # noqa: PLC0415
        return openrouter_env.api_key()
    except ImportError:
        key = os.environ.get("OPENROUTER_API_KEY", "")
        if not key:
            sys.exit("set OPENROUTER_API_KEY (ADR 0017)")
        return key


# ======================================================================================
# The briefs: each matches the tone of the synthesised track it replaces (docs/audio.md)
# ======================================================================================

STYLE = (
    "Instrumental only: no vocals, no singing, no spoken words, no choir. Soundtrack for a light-hearted, fast "
    "online party brawler in which cartoon animals fight with clubs in a Chinese martial-arts setting. "
    "Traditional Chinese instruments played by a small virtuoso ensemble, crisply recorded and mixed like a "
    "modern game soundtrack. Key: D minor, tuned to A = 440 Hz. Every part, bass and drones included, uses only "
    "the five notes D, F, G, A and C (D minor pentatonic): no B, E, E-flat, F-sharp, C-sharp or A-flat."
)
LOOPING = (
    "Exactly {bpm} BPM in 4/4, the same tempo from start to finish, no ritardando. It plays on a loop "
    "under gameplay: keep the energy and texture steady, a short intro at most, no breakdown to silence, "
    "no fade-out."
)
CALL = ("The main motif, 'the Tiger call', two bars of 4/4 (beats in brackets): {notes}. A rising call and a "
        "falling answer; it must be clearly recognisable.")
MOTIF_D = "D5 (½), F5 (½), G5 (1), A5 (½), C6 (½), A5 (1) | G5 (½), F5 (½), D5 (2)"


def centre(note: str, mode: str) -> str:
    return (f"Let the melody often come to rest on {note} for a {mode} colour, but stay in the key of D minor: "
            "only D F G A C, with D as home.")


def song(label: str, bpm: int, body: str, motif: str, *, kind: str = "loop", loop=(50.0, 130.0),
         looping: bool = True, sd: str | None = None) -> dict:
    prompt = f"{STYLE}\n\n{body} " + (LOOPING.format(bpm=bpm) + " " if looping else "") + CALL.format(notes=motif)
    spec = {"label": label, "bpm": bpm, "kind": kind, "loop": loop, "prompt": prompt}
    if sd is not None:
        spec["sd_prompt"] = (prompt + "\n\nThis is the Sudden death version: the same piece, mode, tempo and "
                             f"instruments, but at its most intense throughout. {sd}")
    return spec


SD_DRIVE = ("Double-time drums, running 16th notes on small drums, choked cymbals on the off-beats, a crash every "
            "four bars and a drum roll into each phrase, a tremolo line climbing a step every bar.")
SD_CALM = ("Still in its own gentle colour, but urgent: tom drums in double time, a running hammered-dulcimer "
           "tremolo climbing a step every bar, a driving bass pulse in 8ths, a cymbal swell every four bars.")

SONGS: dict[str, dict] = {
    "title": song(
        "Main menu (title theme)", 100,
        "The main menu theme. Heroic and bright, D minor pentatonic (yu mode). Erhu and dizi in octaves state the "
        "main motif over a marching dagu and tanggu drum pattern, a pipa 8th-note ostinato, a bouncy ruan bass "
        "and soft strings; a big Chinese gong on the first downbeat; a guzheng and dizi call-and-response in the "
        "middle section; sheng and small cymbals when the theme returns; a section where the whole band hits the "
        "motif's rhythm as stabs. Open with the motif exactly, then answer it a step lower.",
        MOTIF_D, loop=(55.0, 130.0)),
    "select": song(
        "The Room (character select)", 112,
        "Character-select music: light and bouncy, a bed under the menus, never busy. D minor pentatonic. A pipa "
        "ostinato, a ruan bass, wooden fish (muyu) in 8ths, soft tanggu and rim clicks; a guzheng and a dizi "
        "trade phrases. The guzheng plays the motif and the dizi answers.",
        MOTIF_D, loop=(45.0, 130.0)),
    "victory": song(
        "Victory fanfare (once, when a Match is won)", 112,
        "A short, triumphant victory fanfare that ends with a big held chord. " + centre("F", "bright, major") + " A crash cymbal and dagu roll, then dizi and erhu in octaves play the motif "
        "lifted to F with the pipa and a drum hit on every note, a big gong, a guzheng glissando and a sheng "
        "chord under the long held top note. It ends on that big held chord, ringing out.",
        "F5 (½), G5 (½), A5 (1), C6 (½), D6 (½), C6 (1) | D6 (½), F6 (½), G6 (1), F6 (held)",
        kind="oneshot", looping=False),
    "dojo": song(
        "Dojo", 108,
        "Background music for fighting in a training dojo. Disciplined and driving, D minor pentatonic (yu). A "
        "tight dagu and tanggu drum pattern with rim clicks in 8ths and a wooden fish; a crisp pipa lead with "
        "tremolo at phrase ends, the erhu answering each phrase, pipa tremolo dyads in the middle section; unison "
        "stabs and drum rolls in a drill break. The pipa plays the motif with repeated 8th notes.",
        MOTIF_D, sd=SD_DRIVE),
    "zen_garden": song(
        "Zen Garden", 72,
        "Background music for fighting in a zen garden. Calm and sparse. " + centre("F", "gong mode") + " Rolling "
        "guzheng arpeggios and glissandi, a soft xiao flute, a guzheng solo with pressed bends and tremolo, a "
        "singing bowl every eight bars, a soft tanggu heartbeat, the odd wooden fish, wind in pine trees. The "
        "guzheng plays the motif moved to F.",
        "F5 (½), G5 (½), A5 (1), C6 (½), D6 (½), C6 (1) | A5 (½), G5 (½), F5 (2)", sd=SD_CALM),
    "frozen_pond": song(
        "Frozen Pond", 84,
        "Background music for fighting on a frozen pond. Crystalline and airy. " + centre("A", "jue mode") +
        " Yangqin (hammered dulcimer) 16th-note glitter high up, glassy bell chimes, a high sheng haze, high "
        "wind; a dizi melody and a xiao coda; soft tanggu and a small cymbal. The yangqin plays the motif moved "
        "to A, the guzheng an octave below.",
        "A5 (½), C6 (½), D6 (1), F6 (½), G6 (½), F6 (1) | D6 (½), C6 (½), A5 (2)", sd=SD_CALM),
    "bamboo_grove": song(
        "Bamboo Grove", 96,
        "Background music for fighting in a bamboo grove. Flutes and wood. " + centre("G", "shang mode") +
        " Dizi calls and the xiao answers; tuned bamboo knocks in a 3-3-2 pattern, wooden fish, soft tanggu, "
        "offbeat guzheng, ruan bass; wind gusts with clattering bamboo chimes every four bars. The dizi plays "
        "the motif moved to G, the xiao answers below.",
        "G5 (½), A5 (½), C6 (1), D6 (½), F6 (½), D6 (1) | C6 (½), A5 (½), G5 (2)", sd=SD_DRIVE),
    "tea_house_roof": song(
        "Tea House Roof", 126,
        "Background music for fighting on a tea-house roof. Playful and jaunty. " + centre("F", "gong mode") +
        " A dotted, partly staccato pipa tune, dizi trills and grace notes, oom-pah ruan bass, offbeat guzheng "
        "chords, wooden fish off-beats, a bangu clapper, choked small cymbals on 2 and 4; a pipa and dizi chase "
        "that tosses the motif's fragments between them. The pipa plays the motif in F with dotted rhythms.",
        "F5 (½), G5 (½), A5 (1), C6 (½), D6 (½), C6 (1) | A5 (½), G5 (½), F5 (2)", sd=SD_DRIVE),
    "hot_spring": song(
        "Hot Spring", 88,
        "Background music for fighting in a hot spring. A warm, relaxed groove with swung 8th notes. " +
        centre("C", "zhi mode") + " A low warm erhu, a lazy syncopated ruan bass, yangqin comping, soft tanggu and "
        "ghosted small drums, a sheng cushion, bubbling water. The guzheng plays the motif moved to C.",
        "C5 (½), D5 (½), F5 (1), G5 (½), A5 (½), G5 (1) | F5 (½), D5 (½), C5 (2)", sd=SD_CALM),
    "volcano_rim": song(
        "Volcano Rim", 140,
        "Background music for fighting on the rim of a volcano. Heavy and intense, D minor pentatonic (yu). Low "
        "dagu war-drum patterns, running paigu, chugging low pipa fifths, ruan 8ths, big gongs, an opera gong "
        "sagging down, crash cymbals; a growling low erhu plays the motif low (from D4) and later climbs it up "
        "step by step to D6.",
        MOTIF_D, sd="War drums in double time, a big gong every phrase, low drums thundering, the erhu screaming high."),
    "lantern_raft": song(
        "Lantern Raft", 116,
        "Background music for fighting on a lantern raft at a night festival. " + centre("C", "zhi mode") +
        " Lion-dance dagu and tanggu, choked small cymbals on the off-beats, a small opera gong on the beats, big "
        "gongs every eight bars, a bright dizi tune doubled by the yangqin, erhu and pipa tremolo in the middle "
        "section, sheng, lantern bells. The dizi plays the motif in C, an octave up.",
        "C6 (½), D6 (½), F6 (1), G6 (½), A6 (½), G6 (1) | F6 (½), D6 (½), C6 (2)", sd=SD_DRIVE),
    "boss_boar": song(
        "Old Bristle, the Giant Boar (Boss Rush)", 144,
        "Boss-fight music against a giant boar: a Chinese band duelling an old 8-bit games console, earthy and "
        "galloping. " + centre("A", "jue mode") + " A chiptune square-wave lead and a thin pulse echo, a "
        "triangle-wave bass galloping (an 8th and two 16ths on every beat), 8-bit noise drums, console chord "
        "stabs on the off-beats, against taiko stomps, opera gongs and a low growling erhu; a half-time Ground "
        "Pound section with heavy drum slams and the square snorting; a charge with galloping kicks and running "
        "chip arpeggios. The square plays the motif moved to A.",
        "A4 (½), C5 (½), D5 (1), F5 (½), G5 (½), F5 (1) | D5 (½), C5 (½), A4 (2)",
        sd="The Giant Boar's Rage: galloping double kicks, 16th hi-hats, a running chip arpeggio two octaves up, "
           "a drum roll into every phrase, crashes and gongs."),
    "ai_speech": song(
        "LAO-9000, the Giant AI: under its opening speech", 160,
        "A quiet, ominous bed under a robot villain's speech before a boss fight, very sparse and low so speech "
        "sits on top. D minor pentatonic. Low strings and a sheng drone on D, a soft chiptune arpeggio, little "
        "computer data blips, a slow low-drum heartbeat; the motif creeps by in half time on a low erhu, and a "
        "thin chip square answers slowly with a playground taunt (C6 A5 D6 C6 A5).",
        MOTIF_D, loop=(16.0, 40.0)),
    "ai_phase1": song(
        "LAO-9000, the Giant AI: phase 1", 160,
        "Boss-fight music against a giant AI: ink-wash Chinese instruments against an old 8-bit games console. "
        "Driving but sparse, D minor pentatonic. A chiptune square lead plays the motif and a thin 12.5 % pulse "
        "lead answers with the AI's playground taunt (C6 A5 D6 C6 A5, 'nyah nyah'), ending in a stepped 8-bit "
        "'wah-wah' fall; a triangle-wave bass arpeggio in 8ths, an 8-bit noise drum kit (kick, backbeat snare, "
        "8th hats); an erhu tune in the middle section; a low dagu every four bars, bitcrushed gongs.",
        MOTIF_D, loop=(40.0, 130.0)),
    "ai_phase2": song(
        "LAO-9000, the Giant AI: phase 2", 160,
        "Boss-fight music against a giant AI, second phase: ink-wash Chinese instruments against an old 8-bit "
        "games console, fuller and angrier. D minor pentatonic. The chip square plays the motif with an erhu an "
        "octave under it; the pulse lead answers with the taunt (C6 A5 D6 C6 A5); a square counter-melody "
        "against the erhu, guzheng 8th arpeggios, racing console chords, a busier 8-bit kit with 16th hats and "
        "fills, joined by acoustic dagu, tanggu, small drums and choked cymbals.",
        MOTIF_D, loop=(40.0, 130.0)),
    "ai_phase3": song(
        "LAO-9000, the Giant AI: phase 3", 160,
        "Boss-fight music against a giant AI, final phase: ink-wash Chinese instruments against an old 8-bit "
        "games console, full and frantic. D minor pentatonic. Double-time drums (a kick on every beat, a snare "
        "on every off-beat), a 16th-note chip bass arpeggio, the dizi joins the square on the motif, the square "
        "doubles the erhu, sheng, console chords throughout, a crash every four bars and a bitcrushed gong; the "
        "taunt (C6 A5 D6 C6 A5) climbs a step at a time and the guzheng answers each with the motif's opening.",
        MOTIF_D, loop=(40.0, 130.0)),
    "ai_desperation": song(
        "LAO-9000, the Giant AI: desperation (below 10 % health)", 160,
        "Boss-fight alarm music: a giant AI at its last 10 % of health. D minor pentatonic. The motif in double "
        "time on erhu and a chip square (the dizi joins), climbing a step every bar, over a ticking clock (a "
        "chip tick on the beat, a wooden-fish tock off it); a two-tone siren (A5 D6) and an erhu trill on D6 "
        "with a snare roll.",
        MOTIF_D, loop=(12.0, 40.0)),
    "ai_victory": song(
        "LAO-9000, the Giant AI: shutdown sting (the team won)", 160,
        "A short shutdown sting that ends: a giant AI is defeated. A D minor "
        "chip arpeggio sags down two octaves in 8-bit steps, slows and crushes into silence with a click; then "
        "a dagu roll, a crash and an opera gong, and the motif answered upwards (D5 F5 G5 A5 C6 A5 | C6 D6 F6) "
        "on dizi and erhu in octaves with pipa, to a long held F6 on a big gong with a guzheng glissando and a "
        "sheng chord. One last tiny falling chip blip.",
        MOTIF_D, kind="oneshot", looping=False),
}
# The Giant AI's whole fight is one song (the user's review, December 2026: "one theme, very chip-tuney like an
# old-school arcade game, slightly glitchy and robotic, not too different from the synthesised version"), laid out
# bar by bar so each of its six tracks can be cut from its own section. Lyria returns section markers without
# times, so the cutter looks for each loop inside the window the prompt asked for (seconds, ±slack).
AI_SECTIONS = {  # file: (window start s, window end s, shortest loop s, longest loop s); 160 BPM, a bar = 1.5 s
    "ai_speech": (0.0, 30.0, 12.0, 24.0),
    "ai_phase1": (18.0, 66.0, 24.0, 40.0),
    "ai_phase2": (54.0, 102.0, 24.0, 40.0),
    "ai_phase3": (90.0, 138.0, 24.0, 40.0),
    "ai_desperation": (126.0, 156.0, 9.0, 18.0),
    "ai_victory": None,  # the song's own ending
}
SONGS["ai_theme"] = {
    "label": "LAO-9000, the Giant AI: the whole fight as one theme", "bpm": 160, "kind": "suite", "loop": (0.0, 0.0),
    "members": list(AI_SECTIONS),
    "prompt": (
        "Instrumental only: no vocals, no singing, no spoken words. Boss-fight music for a giant evil AI computer, "
        "LAO-9000, in a cartoon martial-arts party brawler: very chiptune, like an old-school 8-bit arcade or games "
        "console soundtrack (square and 12.5 % pulse leads, a triangle-wave bass, a noise-channel drum kit, fast "
        "arpeggiated chords), slightly glitchy and robotic: bitcrushed hits, stuttering repeats, little computer "
        "data blips. One theme throughout, developed section by section. A touch of Chinese colour may appear "
        "(a bitcrushed gong, a short erhu line) only where it keeps the arcade sound. Key: D minor, tuned to "
        "A = 440 Hz; every part uses only D, F, G, A and C (D minor pentatonic). Exactly 160 BPM in 4/4 from start "
        "to finish, no tempo changes.\n\n"
        "The theme: the square lead plays the main motif, 'the Tiger call', two bars (beats in brackets): "
        + MOTIF_D + "; the thin pulse lead answers with the AI's playground taunt, C6 A5 D6 C6 A5 ('nyah nyah'), "
        "ending in a stepped 8-bit 'wah-wah' fall.\n\n"
        "Form, in this order (a bar is 1.5 seconds):\n"
        "1. 0:00-0:24, 16 bars: quiet and ominous, a bed for a speech: a low drone on D, a soft chip arpeggio, data "
        "blips, a slow low heartbeat drum; the motif creeps by in half time on a low square, the taunt answers slowly.\n"
        "2. 0:24-1:00, 24 bars: phase one, driving but sparse: the square states the motif, the pulse taunts, "
        "triangle bass in 8ths, noise kit with kick, backbeat snare and 8th hats.\n"
        "3. 1:00-1:36, 24 bars: phase two, fuller and angrier: a square counter-melody, racing console chords, a "
        "busier kit with 16th hats and fills, the motif an octave lower underneath.\n"
        "4. 1:36-2:12, 24 bars: phase three, full and frantic: double-time drums, a 16th-note chip bass arpeggio, "
        "the taunt climbing a step at a time, glitch stutters at phrase ends.\n"
        "5. 2:12-2:30, 12 bars: the alarm, its last 10 % of health: the motif in double time climbing a step every "
        "bar over a ticking clock, a two-tone siren (A5 D6).\n"
        "6. 2:30 to the end: it shuts down: the D minor chip arpeggio sags down two octaves in 8-bit steps, slows "
        "and crushes into silence with a click; then the motif answered upwards (D5 F5 G5 A5 C6 A5 | C6 D6 F6) "
        "triumphantly to a long held F6, and one last tiny falling chip blip.")}
# Hot Spring's Sudden death: its brief centres the melody on C, and five songs asked for with it all came back far
# off D (A-flat, A-flat, G, A, F). This one keeps the warm instruments but asks for plain D minor.
SONGS["hot_spring"]["sd_prompt"] = (
    f"{STYLE}\n\nThe Sudden death music for a hot-spring Arena: warm instruments, now urgent and intense throughout. "
    "Firmly in D minor, with D as home. A low erhu and a driving ruan bass in 8ths, yangqin tremolo climbing a step "
    "every bar, tanggu and small drums in double time, a cymbal swell every four bars, a sheng cushion, bubbling "
    "water. " + LOOPING.format(bpm=88) + " " + CALL.format(notes=MOTIF_D))
# Master Eight-Iron, the Giant Octopus (Boss Rush): the synthesised track's brief (a smug country-club sea shanty
# in 6/8, docs/audio.md) asked of Lyria. 6/8 at dotted quarter 72: "bpm" counts dotted quarters, so the cutter's
# "bar" of four beats is two bars of 6/8. One take, at most three asks (the user's budget); no second song for
# its Rage: a Rage loop only if the song has a stretch intense enough (sd_stretch), else the track plays on.
SONGS["boss_octopus"] = {
    "label": "Master Eight-Iron, the Giant Octopus (Boss Rush)", "bpm": 72, "kind": "loop", "loop": (50.0, 130.0),
    "takes": 1, "max_asks": 3, "sd_stretch": True,
    "prompt": (
        f"{STYLE}\n\n"
        "Boss-fight music against a giant, snobbish octopus who is a golf pro, on a drifting junk ship at sea: a sea "
        "shanty played as a smug, prim country-club waltz, a Chinese band duelling an old 8-bit games console. "
        + centre("G", "shang mode") + " A lilting waltz-jig oom-pah throughout: a triangle-wave chip bass on the 1st "
        "and 4th eighths (root, then fifth), squeezebox or console chords on the 3rd and 6th. A chiptune square-wave "
        "lead with a thin pulse echo against a squeezebox (a sheng played like a musette accordion, no vibrato), a "
        "low erhu, an ocean drum swelling every two bars, creaking ship's timbers, a small dry wood block on the "
        "off-beats, muyu, a low dagu and opera gongs. Fussy trills and turns, like a raised little finger; now and "
        "then the deck heaves (a low dagu, groaning timbers, a sagging bass); later chip and band trade bars, a gong "
        "clang on each band answer, running chip arpeggios.\n\n"
        "Exactly 72 dotted-quarter beats per minute in 6/8 (216 eighth notes a minute), the same tempo from start to "
        "finish, no ritardando. It plays on a loop under gameplay: keep the energy and texture steady, a short intro "
        "at most, no breakdown to silence, no fade-out. The main motif, 'the Tiger call', moved to G, three bars of "
        "6/8 (lengths in eighth notes in brackets): G4 (2), A4 (1), C5 (2), D5 (1) | F5 (3), D5 (3) | C5 (2), A4 (1), "
        "G4 (3). A rising call and a falling answer on the square lead; it must be clearly recognisable.")}
# Lady Lung, the Pearl Dragon (Boss Rush rung 3, docs/boss-pearl-dragon.md "Music"): soaring and playful, dizi
# and guzheng flying over the chip voice, a dragon-dance festival up in the clouds. F gong mode (major-sounding,
# airy) at 120 BPM, against the Boar's A jue gallop at 144 and the Octopus's G shang 6/8 at 72. Like the Octopus:
# one take, at most three asks, no second song. Its Rage (dragon-dance drums, cymbals, fiery chip arp) is asked
# for as the song's last third, so the cutter's sd_stretch can find it; loops of 40-90 s keep the main loop
# short enough to fit in the calm two thirds. The old synthesised music-dragon is not shipped.
SONGS["boss_dragon"] = {
    "label": "Lady Lung, the Pearl Dragon (Boss Rush)", "bpm": 120, "kind": "loop", "loop": (40.0, 90.0),
    "takes": 1, "max_asks": 3, "sd_stretch": True,
    "prompt": (
        f"{STYLE}\n\n"
        "Boss-fight music against a vain, playful cloud dragon who juggles a glowing pearl, high above a sea of "
        "clouds: soaring, light and airy, like a dragon-dance festival up in the clouds, a Chinese band flying over "
        "an old 8-bit games console. " + centre("F", "gong mode") + " A dizi bamboo flute leads, bright and "
        "agile, with grace notes and long soaring held notes; guzheng runs and glissandi sweep up and down under it "
        "like wind through the clouds. Underneath, the chip voice keeps a soft, bouncing bed: a triangle-wave chip "
        "bass in 8ths (root and fifth), a gentle pulse-wave arpeggio, light 8-bit noise hats; a pipa ostinato, "
        "small bells and wind chimes, a light tanggu on the beats, soft cymbal shimmers, and the dizi and a chip "
        "square trading phrases now and then.\n\n"
        "Two sections. For the first two thirds of the song it stays light, airy and playful, the energy and texture "
        "steady. Then, for the last third and up to the very end, the dragon's Rage: the same tune, key and tempo, "
        "but the full dragon-dance drum band comes in, a big dagu playing the lion and dragon dance rhythm, crashing "
        "and choked cymbals and small gongs, and a fiery chiptune arpeggio running in 16ths two octaves up, the dizi "
        "and guzheng playing higher and harder over it; keep that section at full intensity right to the end.\n\n"
        "Exactly 120 BPM in 4/4, the same tempo from start to finish, no ritardando. It plays on a loop under "
        "gameplay: a short intro at most, no breakdown to silence, no fade-out. The main motif, 'the Tiger call', "
        "moved to F, two bars of 4/4 (beats in brackets): F5 (½), G5 (½), A5 (1), C6 (½), D6 (½), C6 (1) | A5 (½), "
        "G5 (½), F5 (2). A rising call and a falling answer on the dizi, answered by the guzheng; it must be clearly "
        "recognisable, in both sections.")}
# The Marionette Nian (Boss Rush rung 4): the feel of docs/boss-nian.md and the synthesised draft on music-nian (a
# shadow-puppet theatre band turned uncanny, a music box winding wrong, LAO-9000's chip voice creeping in until it
# has the tune). D yu like the Giant AI it hands over to, plain D as home (an off-D centre costs asks, Hot Spring).
# Planned as A B A B then C: the A-B cycle repeats so the main loop can close on itself, and C, the band hijacked by
# the chip, is the most intense stretch, where the Rage loop is cut (sd_stretch). As the Octopus: one take, at most
# three asks, no second song for the Rage.
SONGS["boss_nian"] = {
    "label": "The Marionette Nian (Boss Rush)", "bpm": 132, "kind": "loop", "loop": (50.0, 100.0),
    "takes": 1, "max_asks": 3, "sd_stretch": True,
    "prompt": (
        f"{STYLE}\n\n"
        "Boss-fight music against a giant brass-and-lacquer marionette of the Nian, the New Year beast, on a "
        "shadow-puppet theatre stage in the night sky, its strings pulled by an evil AI: a Peking-opera theatre band "
        "turned uncanny, duelling an old 8-bit games console that slowly takes over. Firmly in D minor, with D as "
        "home. The band: a jinghu (the small, bright opera fiddle, sharp slides), a suona, paiban clappers and a "
        "high and a low woodblock keeping stiff opera time, tanggu, opera gongs (a small gong jerking up at each "
        "phrase end, a big gong, nao cymbals) and a ruan bass. The uncanny part: a tinkling music box whose notes "
        "drag a little behind the beat as if its spring were running down, wound up again by a clicking ratchet. "
        "The console: a chiptune square-wave lead, a thin 12.5 % pulse lead, a triangle-wave bass, an 8-bit noise "
        "drum kit, racing console chords, bitcrushed gongs. Stiff and jerky like a puppet on strings: short "
        "clipped notes, sudden stops, tutti stabs.\n\n"
        "Form: a short intro (the music box alone, a ratchet, the clapper rolling in faster and faster to a big "
        "opera gong-and-drum crash), then A, B, A, B, then C to the end. A, 8 bars: the puppet band; the jinghu "
        "plays the Tiger call clipped short like a puppet's jerks and the suona answers a step lower; a thin chip "
        "pulse shadows it quietly. B, 8 bars: the chip creeps in and takes the tune: the square plays the call in "
        "unison with the jinghu, the triangle bass replaces the ruan, the noise kit joins, console chords on the "
        "off-beats. C, the last minute or so, the most intense: the chip has hijacked the band: the square doubles "
        "every line, the pulse answers every call with the AI's playground taunt, C6 A5 D6 C6 A5 ('nyah nyah'), "
        "strings of firecracker crackles over snare rolls into every phrase, a kick on every beat, 16th hats, a "
        "nao crash every four bars.\n\n"
        "Exactly 132 BPM in 4/4, the same tempo from start to finish, no ritardando. It plays on a loop under "
        "gameplay: a short intro at most, no breakdown to silence, no fade-out; C stays at full intensity to the "
        "end. " + CALL.format(notes=MOTIF_D))}
# The take's C came out no louder than its A-B, so the Rage layer is a second song after all (the user chose it,
# 2026-12-17), asked for once: an off-D answer is reported, not asked for again.
SONGS["boss_nian"]["sd_max_asks"] = 1
SONGS["boss_nian"]["sd_prompt"] = (
    SONGS["boss_nian"]["prompt"] + "\n\nThis is the Rage version: the same piece, mode, tempo and instruments, "
    "but at its most intense throughout, as section C from the first bar to the last with no intro: the chip has "
    "fully hijacked the band, the square doubling every line, the pulse answering every call with the AI's taunt "
    "C6 A5 D6 C6 A5, strings of firecracker crackles over snare rolls into every phrase, a kick on every beat, "
    "16th hats, a nao crash every four bars, the jinghu and suona straining to be heard over the console.")
SD_TRACKS = [t for t, s in SONGS.items() if "sd_prompt" in s or s.get("sd_stretch")]
SUITE_OF = {f: s for s, spec in SONGS.items() for f in spec.get("members", [])}
GROUPS = {
    "menu": ["title", "select", "victory"],
    "arenas": ["dojo", "zen_garden", "frozen_pond", "bamboo_grove", "tea_house_roof", "hot_spring", "volcano_rim",
               "lantern_raft"],
    "bosses": ["boss_boar", "boss_octopus", "boss_dragon", "boss_nian", "ai_theme", "ai_speech", "ai_phase1", "ai_phase2", "ai_phase3", "ai_desperation", "ai_victory"],
}


# ======================================================================================
# Manifest and requests
# ======================================================================================

_lock = threading.Lock()


def load() -> dict:
    if MANIFEST.exists():
        return json.loads(MANIFEST.read_text())
    return {"about": "Lyria 3 Pro songs for the soundtrack (ADR 0019); tools/audio/make_music_lyria.py",
            "takes": {}, "picks": {}}


def save(m: dict) -> None:
    TAKES.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n")


def request(prompt: str, seed: int) -> tuple[bytes, dict]:
    body = {"model": PRO, "modalities": ["text", "audio"], "stream": True, "seed": seed,
            "messages": [{"role": "user", "content": prompt}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(), headers={
        "Authorization": f"Bearer {api_key()}", "Content-Type": "application/json"})
    audio, text, meta = bytearray(), [], {}
    with urllib.request.urlopen(req, timeout=900) as r:
        for raw in r:
            line = raw.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]":
                continue
            j = json.loads(line[6:])
            if "error" in j:
                raise ValueError(json.dumps(j["error"])[:300])
            meta["generation_id"] = j.get("id")
            if j.get("usage"):
                meta["cost_usd"] = j["usage"].get("cost")
            for ch in j.get("choices", []):
                d = ch.get("delta") or {}
                if (d.get("audio") or {}).get("data"):
                    audio += base64.b64decode(d["audio"]["data"])
                if d.get("content"):
                    text.append(d["content"])
    meta["text"] = "".join(text).strip()
    return bytes(audio), meta


def decode(path: Path, semitones: int = 0) -> np.ndarray:
    """The file as float32 (n, 2) at 44.1 kHz, optionally shifted by whole semitones (tempo kept)."""
    af = []
    if semitones:
        r = 2 ** (semitones / 12)
        af = ["-af", f"asetrate={SR * r:.0f},aresample={SR},atempo={1 / r:.6f}"]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), *af, "-f", "f32le", "-ac", "2", "-ar", str(SR),
                          "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
PENTA = (2, 5, 7, 9, 0)  # D F G A C as pitch classes (C = 0)
SHIFT_TO_D = {"D": 0, "C#": 1, "Eb": -1}


def key_of(x: np.ndarray) -> tuple[str, float]:
    """The minor-pentatonic root holding most of the tonal energy (spectral peaks 110 Hz-2 kHz), and its share."""
    mono = x.mean(axis=1)
    n = 8192
    hann = np.hanning(n)
    freqs = np.fft.rfftfreq(n, 1 / SR)
    band = (freqs > 110) & (freqs < 2000)
    bins = np.mod(np.round(12 * np.log2(freqs[band] / 261.6256)), 12).astype(int)
    c = np.zeros(12)
    for i in range(0, len(mono) - n, n // 2):
        s = np.abs(np.fft.rfft(mono[i:i + n] * hann))[band]
        peaks = (s > np.roll(s, 1)) & (s > np.roll(s, -1)) & (s > s.max() * 0.05)
        np.add.at(c, bins[peaks], s[peaks] ** 2)
    c /= max(c.sum(), 1e-9)
    share = lambda t: sum(c[(q + t) % 12] for q in PENTA)  # noqa: E731
    t = max(range(12), key=share)
    return NOTE_NAMES[(2 + t) % 12], round(float(share(t)), 3)


def fetch_track(track: str, sd_song: bool = False) -> None:
    """Ask for songs until TAKES_WANTED (or the spec's "takes") are in D, at most MAX_ASKS (or its "max_asks");
    each one is kept and recorded."""
    spec = SONGS[track]
    name = f"{track}_sd" if sd_song else track
    prompt = spec["sd_prompt"] if sd_song else spec["prompt"]
    base = 4101 + 100 * list(SONGS).index(track) + (50 if sd_song else 0)
    wanted, asks = (1, spec.get("sd_max_asks", MAX_SD_ASKS)) if sd_song else (spec.get("takes", TAKES_WANTED), spec.get("max_asks", MAX_ASKS))
    made = 0
    for i in range(100):  # seeds in order; `asks` new requests at most (seeds already asked are skipped)
        if made >= asks:
            return
        with _lock:
            m = load()
            mine = [t for t in m["takes"].values() if t["track"] == name and t["status"] == "ok"]
            if sum(t["key"] == "D" for t in mine) >= wanted:
                return
            asked = {t["seed"] for t in m["takes"].values() if t["track"] == name}
        seed = base + i
        if seed in asked:
            continue
        take = f"{name}_s{seed}"
        made += 1
        try:
            data, meta = request(prompt, seed)
        except (OSError, ValueError) as e:
            err = e.read().decode()[:300] if isinstance(e, urllib.error.HTTPError) else str(e)
            print(f"{take}: failed: {err}", flush=True)
            with _lock:
                m = load()
                m["takes"][take] = {"track": name, "seed": seed, "status": "failed", "error": err,
                                    "date": datetime.date.today().isoformat()}
                save(m)
            continue
        if not data:  # the model answered without audio (it says why in the text, if anywhere)
            print(f"{take}: no audio: {meta.get('text', '')[:200]!r}", flush=True)
            with _lock:
                m = load()
                m["takes"][take] = {"track": name, "seed": seed, "status": "failed", "prompt": prompt,
                                    "error": "no audio: " + meta.get("text", "")[:300],
                                    "date": datetime.date.today().isoformat(), **meta}
                save(m)
            continue
        TAKES.mkdir(parents=True, exist_ok=True)
        path = TAKES / f"{take}.mp3"
        path.write_bytes(data)
        x = decode(path)
        key, share = key_of(x)
        with _lock:
            m = load()
            m["takes"][take] = {"track": name, "model": PRO, "seed": seed, "prompt": prompt, "file": path.name,
                                "status": "ok", "seconds": round(len(x) / SR, 1), "key": key, "key_share": share,
                                "date": datetime.date.today().isoformat(), **meta}
            save(m)
        print(f"{take}: {len(x) / SR:.0f} s, key {key} ({share:.0%}), ${meta.get('cost_usd')}", flush=True)


def fetch(names: list[str], sd_songs: bool) -> None:
    tracks = names or [t for t in SONGS if t not in SUITE_OF]
    if sd_songs:  # only where the picked song has no Sudden death stretch
        jobs = [(t, True) for t in (names or needs_sd_song(load()))]
    else:
        jobs = [(t, False) for t in tracks]
    with ThreadPoolExecutor(max_workers=6) as ex:
        list(ex.map(lambda j: fetch_track(*j), jobs))


# ======================================================================================
# Cutting: where a song loops back into itself
# ======================================================================================

HOP = 1024
NFFT = 4096
FPS = SR / HOP


def _box(a: np.ndarray, half: int) -> np.ndarray:
    """Centred moving average over 2 * half + 1 frames (edges use what there is)."""
    c = np.concatenate([[0.0], np.cumsum(a, dtype=np.float64)])
    i = np.arange(len(a))
    lo, hi = np.maximum(0, i - half), np.minimum(len(a), i + half + 1)
    return (c[hi] - c[lo]) / (hi - lo)


def _stft(mono: np.ndarray, nfft: int, hop: int) -> np.ndarray:
    n = 1 + (len(mono) - nfft) // hop
    win = np.hanning(nfft).astype(np.float32)
    out = np.empty((n, nfft // 2 + 1), np.float32)
    for s in range(0, n, 256):
        e = min(n, s + 256)
        idx = (np.arange(s, e) * hop)[:, None] + np.arange(nfft)[None, :]
        out[s:e] = np.abs(np.fft.rfft(mono[idx] * win, axis=1))
    return out


def _onset(S: np.ndarray) -> np.ndarray:
    L = np.log1p(100.0 * S / (S.max() + 1e-9))
    o = np.maximum(0.0, np.diff(L, axis=0, prepend=L[:1])).sum(axis=1)
    return np.maximum(0.0, o - _box(o, 8))


def features(x: np.ndarray) -> dict:
    """Per frame (23 ms): chroma (harmony), 12 band levels (density, timbre), onset strength (rhythm), level."""
    mono = x.mean(axis=1)
    S = _stft(mono, NFFT, HOP)
    P = S.astype(np.float64) ** 2
    f = np.fft.rfftfreq(NFFT, 1 / SR)
    band = (f > 100) & (f < 2500)
    pc = np.mod(np.round(12 * np.log2(f[band] / 261.6256)), 12).astype(int)
    Pb = P[:, band]
    C = np.stack([Pb[:, pc == k].sum(axis=1) for k in range(12)], axis=1)
    C /= np.linalg.norm(C, axis=1, keepdims=True) + 1e-12
    edges = np.geomspace(40, 16000, 13)
    B = np.stack([10 * np.log10(P[:, (f >= lo) & (f < hi)].sum(axis=1) + 1e-10) for lo, hi in zip(edges[:-1], edges[1:])], 1)
    level = 10 * np.log10(_box(P.sum(axis=1), int(FPS)) + 1e-12)
    return {"C": C, "B": B, "O": _onset(S), "level": level}


def loop_scores(F: dict, lags: np.ndarray, valid: np.ndarray, half: int,
                starts: np.ndarray | None = None) -> tuple[np.ndarray, np.ndarray]:
    """For each lag, the best start frame and its score: how alike the music is (±half frames) around the
    start and around start + lag, in harmony, band levels and rhythm. 1 is identical."""
    C, B, O = F["C"], F["B"], F["O"]
    best = np.full(len(lags), -np.inf)
    at = np.zeros(len(lags), int)
    for i, l in enumerate(lags):
        if l >= len(O):
            continue
        cs = _box((C[:-l] * C[l:]).sum(axis=1), half)
        bs = _box(np.exp(-np.abs(B[:-l] - B[l:]).mean(axis=1) / 4.0), half)
        oc = _box(O[:-l] * O[l:], half) / (np.sqrt(_box(O[:-l] ** 2, half) * _box(O[l:] ** 2, half)) + 1e-9)
        s = 0.4 * cs + 0.3 * bs + 0.3 * oc
        ok = valid[:-l] & valid[l:]
        if starts is not None:
            ok &= starts[:-l]
        if not ok.any():
            continue
        s = np.where(ok, s, -np.inf)
        j = int(np.argmax(s))
        best[i], at[i] = s[j], j
    return best, at


def body_mask(F: dict, half: int) -> np.ndarray:
    """Frames inside the song's body: within 8 dB of its loud level, away from the intro and the ending."""
    lv = F["level"]
    ref = np.percentile(lv, 80)
    loud = lv > ref - 8
    idx = np.flatnonzero(loud)
    m = np.zeros(len(lv), bool)
    if len(idx):
        m[idx[0] + half: idx[-1] - half] = True
    return m & loud


def refine(x: np.ndarray, a: int, b: int) -> tuple[int, int]:
    """Sample-exact cut: move the seam just before a strong onset at the start, line the end's beats up with
    the start's (fine onset envelopes, ±50 ms), then its waveform (±2 ms)."""
    mono = x.mean(axis=1)
    h = 128

    def fine(c: int, span: float) -> np.ndarray:
        s = max(0, c - int(span * SR))
        seg = mono[s: c + int(span * SR) + 1024]
        return _onset(_stft(seg, 1024, h)), s

    oa, sa = fine(a, 0.6)
    k = int(np.argmax(oa[: int(1.2 * SR / h)]))
    shift = sa + k * h - int(0.012 * SR) - a  # 12 ms before the onset
    a, b = a + shift, b + shift
    oa, sa = fine(a, 2.0)
    ob, sb = fine(b, 2.0)
    n = min(len(oa), len(ob)) - 40
    best, d = -1.0, 0
    for dd in range(-18, 19):
        if 20 + dd < 0 or 20 + dd + n > len(ob):
            continue
        v = float(np.dot(oa[20:20 + n], ob[20 + dd:20 + dd + n]))
        if v > best:
            best, d = v, dd
    b += d * h + ((sa - a) - (sb - b))  # the two windows' own offsets around their centres
    w = 2048
    ref = mono[a - w:a]
    best, d = -np.inf, 0
    for dd in range(-88, 89):
        seg = mono[b + dd - w:b + dd]
        if len(seg) == w:
            v = float(np.dot(ref, seg))
            if v > best:
                best, d = v, dd
    return a, b + d


def tempo(F: dict, bpm: float) -> float:
    """The song's real tempo near the one asked for (Lyria drifts a few BPM): the beat period whose
    multiples (up to 64 beats) line up best in the onset envelope's autocorrelation."""
    o = F["O"] - F["O"].mean()
    ac = np.correlate(o, o, "full")[len(o) - 1:]
    ps = np.linspace(60 / bpm / 1.25 * FPS, 60 / bpm / 0.8 * FPS, 1500)
    ks = np.arange(1, 65)

    def comb(p: float) -> float:
        idx = ks * p
        idx = idx[idx < len(ac) - 1]
        return float(np.interp(idx, np.arange(len(ac)), ac).mean())

    return 60 * FPS / ps[int(np.argmax([comb(p) for p in ps]))]


def cut_loop(x: np.ndarray, F: dict, lo_s: float, hi_s: float, valid: np.ndarray, bpm: float,
             intensity: np.ndarray | None = None, min_gain: float = 0.0, base_int: float = 0.0,
             main: dict | None = None, phrase: int = 1, longest: bool = True) -> dict | None:
    """The loop: a whole number of bars (at the measured tempo) whose end flows back into its start. The
    longest within 0.02 of the best match, or for Sudden death the most intense stretch that still loops."""
    half = int(3 * FPS)
    bar = 4 * 60 / bpm * FPS
    lags = np.arange(int(lo_s * FPS), int(hi_s * FPS))
    lags = lags[(np.abs(lags - np.round(lags / bar) * bar) <= 2.0) & (np.round(lags / bar) % phrase == 0)]
    if not len(lags):
        return None
    starts = None
    if main is not None:  # Sudden death: start a whole number of bars from the main loop's start
        bar_s = (main["b"] - main["a"]) / main["bars"]
        off = (np.arange(len(F["O"])) * HOP + NFFT // 2 - main["a"]) / bar_s
        starts = np.abs(off - np.round(off)) * bar_s <= 1.5 * HOP
    best, at = loop_scores(F, lags, valid, half, starts)
    if not np.isfinite(best).any():
        return None
    if intensity is None:
        top = best.max()
        ok = np.flatnonzero(best >= top - 0.02)
        i = int(ok.max()) if longest else int(np.argmax(best))
        a, l = int(at[i]), int(lags[i])
        gain = 0.0
    else:  # Sudden death: the most intense stretch that still loops well
        cs = np.concatenate([[0.0], np.cumsum(intensity)])
        cands = []
        for i in np.flatnonzero(np.isfinite(best)):
            a, l = int(at[i]), int(lags[i])
            g = (cs[a + l] - cs[a]) / l - base_int
            cands.append((best[i] + 0.04 * g, g, best[i], a, l))
        good = [c for c in cands if c[1] >= min_gain and c[2] >= SD_MIN_MATCH]
        if not good:
            return None  # no stretch both more intense and loopable: Sudden death needs a second song
        _, gain, _, a, l = max(good)
        i = int(np.flatnonzero(lags == l)[0])
    bars = int(round(l / bar))
    if main is None:
        A, Bs = refine(x, a * HOP + NFFT // 2, (a + l) * HOP + NFFT // 2)
    else:  # on the main loop's bar grid, its exact bar length: the two stay in step however long they play
        bar_s = (main["b"] - main["a"]) / main["bars"]
        k = round((a * HOP + NFFT // 2 - main["a"]) / bar_s)
        A = main["a"] + round(k * bar_s)
        Bs = A + round(bars * bar_s)
    return {"a": int(A), "b": int(Bs), "score": round(float(best[i]), 3), "gain_db": round(float(gain), 2),
            "bpm": round(float(bpm), 2), "bars": bars}


def intensity_of(F: dict) -> np.ndarray:
    """Per frame: level in dB plus onset density in dB, smoothed over 2 s (what 'more intense' means here)."""
    o = _box(F["O"], int(2 * FPS))
    return _box(F["level"], int(2 * FPS)) + 10 * np.log10(o / (o.mean() + 1e-9) + 1e-3)


def cut_oneshot(x: np.ndarray, F: dict) -> dict:
    """The song's own ending: from a strong hit 6-14 s before the end to where its last sound has rung out."""
    lv = F["level"]
    alive = np.flatnonzero(lv > lv.max() - 45)
    end = min(len(x), int(alive[-1] * HOP + NFFT) + int(0.3 * SR))
    if end <= 16 * SR:
        return {"a": 0, "b": int(end), "score": 1.0, "gain_db": 0.0}
    lo, hi = int((end - 14 * SR) / HOP), int((end - 6 * SR) / HOP)
    o = F["O"][lo:hi] * 10 ** (lv[lo:hi] / 20)
    a = (lo + int(np.argmax(o))) * HOP + NFFT // 2 - int(0.02 * SR)
    return {"a": int(a), "b": int(end), "score": 1.0, "gain_db": 0.0}


def cut_take(take: str, t: dict) -> dict:
    track = t["track"].removesuffix("_sd")
    spec = SONGS[track]
    shift = SHIFT_TO_D.get(t["key"], 0)
    x = decode(TAKES / t["file"], shift)
    F = features(x)
    cuts: dict[str, dict] = {}
    if spec["kind"] == "suite":
        bpm = tempo(F, spec["bpm"])
        lv = F["level"]
        alive = lv > lv.max() - 40
        frames = np.arange(len(lv)) / FPS
        for f, sec in AI_SECTIONS.items():
            if sec is None:
                cuts[f] = cut_oneshot(x, F)
                continue
            w0, w1, lo, hi = sec
            valid = alive & (frames >= w0) & (frames <= w1)
            c = cut_loop(x, F, lo, min(hi, valid.sum() / FPS - 1), valid, bpm, phrase=4, longest=False)
            if c is not None:
                cuts[f] = c
            else:
                print(f"{take}: no loop for {f} in {w0:.0f}-{w1:.0f} s", flush=True)
        for c in cuts.values():
            c["xfade_s"] = XFADE
        return {"shift": shift, "cuts": cuts}
    if spec["kind"] == "oneshot":
        cuts[track] = cut_oneshot(x, F)
    else:
        half = int(3 * FPS)
        valid = body_mask(F, half)
        lo, hi = spec["loop"]
        hi = min(hi, valid.sum() / FPS - 1)
        bpm = tempo(F, spec["bpm"])
        main = cut_loop(x, F, min(lo, hi - 5), hi, valid, bpm)
        if t["track"].endswith("_sd"):
            cuts[f"{track}_sd"] = main  # a second song for Sudden death: its main loop is the layer
        else:
            cuts[track] = main
            if track in SD_TRACKS:
                inten = intensity_of(F)
                a0, b0 = main["a"] // HOP, main["b"] // HOP
                base = float(inten[a0:b0].mean())
                sd = cut_loop(x, F, 16.0, min(80.0, hi), valid, bpm, intensity=inten, min_gain=SD_MIN_GAIN, base_int=base,
                              main=main)
                if sd is not None:
                    cuts[f"{track}_sd"] = sd
    for c in cuts.values():
        c["xfade_s"] = XFADE
    if spec["kind"] == "loop" and track in SD_TRACKS and not t["track"].endswith("_sd") and f"{track}_sd" not in cuts:
        print(f"{take}: no Sudden death stretch; ask for a second song (fetch --sd {track})", flush=True)
    return {"shift": shift, "cuts": cuts}


def render(take: dict, file: str) -> tuple[np.ndarray, bool]:
    """What ships: the cut, mastered, as (2, n) float. Loops are joined with an equal-power crossfade that
    folds the stretch before the start into the end, so the wrap is seamless."""
    x = decode(TAKES / take["file"], take.get("shift", 0))
    c = take["cuts"][file]
    a, b = c["a"], c["b"]
    loop = SONGS[file.removesuffix("_sd")]["kind"] == "loop"
    if loop:
        xf = int(c["xfade_s"] * SR)
        y = x[a:b].copy()
        t = np.linspace(0, np.pi / 2, xf, dtype=np.float32)[:, None]
        y[-xf:] = x[b - xf:b] * np.cos(t) + x[a - xf:a] * np.sin(t)
    else:
        y = x[max(0, a):b].copy()
        fi = int(0.008 * SR)
        y[:fi] *= np.linspace(0, 1, fi, dtype=np.float32)[:, None]
        fo = int(0.6 * SR)
        y[-fo:] *= np.linspace(1, 0, fo, dtype=np.float32)[:, None] ** 2
    target = mm.TARGET_LUFS + (mm.SD_LIFT if file.endswith("_sd") else 0.0)
    out = mm.master([y.T.astype(np.float64)], circular=loop, target=target)[0]
    return out, loop


def cut(names: list[str]) -> None:
    m = load()
    tracks = set(names or SONGS)
    todo = [(k, t) for k, t in m["takes"].items()
            if t["status"] == "ok" and t["track"].removesuffix("_sd") in tracks and abs(SHIFT_TO_D.get(t["key"], 9)) <= 1]

    def one(kt: tuple[str, dict]) -> tuple[str, dict]:
        return kt[0], cut_take(*kt)

    with ThreadPoolExecutor(max_workers=4) as ex:
        for k, res in ex.map(one, todo):
            m["takes"][k].update(res)
            print(k, json.dumps(res["cuts"]), flush=True)
    save(m)


# ======================================================================================
# Review, picks and shipping
# ======================================================================================

def mp3_uri(y: np.ndarray, kbps: int = 96) -> str:
    data = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-b:a", f"{kbps}k",
                           "-f", "mp3", "-"], input=np.ascontiguousarray(y.T, np.float32).tobytes(),
                          capture_output=True, check=True).stdout
    return "data:audio/mpeg;base64," + base64.b64encode(data).decode()


def seam_check(y: np.ndarray) -> tuple[float, float]:
    """The step across the loop seam and the 99.9th-percentile step inside, as make_music.py measures them."""
    d = np.abs(np.diff(y, axis=1))
    return float(np.max(np.abs(y[:, 0] - y[:, -1]))), float(np.percentile(d, 99.9))


def recommended(m: dict, track: str) -> str | None:
    """The measured best take: a main loop that matches well (0.8 or more), then one whose song also has
    its Sudden death stretch, then in D without a shift, then the best average match."""
    takes = [(k, t) for k, t in m["takes"].items() if t["track"] == track and t.get("cuts")]
    if not takes:
        return None

    def rank(kt: tuple[str, dict]) -> tuple:
        cuts = kt[1]["cuts"]
        main = cuts.get(track, next(iter(cuts.values())))
        return (main["score"] >= 0.8, f"{track}_sd" in cuts or track not in SD_TRACKS, kt[1]["shift"] == 0,
                sum(c["score"] for c in cuts.values()) / len(cuts))

    return max(takes, key=rank)[0]


def needs_sd_song(m: dict) -> list[str]:
    """Arenas (and the Giant Boar) whose recommended or picked take has no Sudden death stretch."""
    out = []
    for track in SD_TRACKS:
        if "sd_prompt" not in SONGS[track]:
            continue  # a Rage or Sudden death loop only from its own song's stretch, no second song
        take = m["picks"].get(track) or recommended(m, track)
        if take and f"{track}_sd" not in m["takes"][take]["cuts"]:
            out.append(track)
    return out


SYNTH_REF = "2955120"  # the last commit whose assets/audio/music/ is all synthesised (make_music.py)


def synthesised(name: str) -> Path | None:
    """The synthesised track as it was before the move to Lyria, from git, for the review's first player."""
    out = REVIEW / "synthesised" / f"{name}.ogg"
    if not out.exists():
        r = subprocess.run(["git", "-C", str(ROOT), "show", f"{SYNTH_REF}:assets/audio/music/{name}.ogg"],
                           capture_output=True)
        if r.returncode != 0:
            return None
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(r.stdout)
    return out


def page() -> None:
    m = load()
    cost = sum(t.get("cost_usd") or 0 for t in m["takes"].values())
    REVIEW.joinpath("review").mkdir(parents=True, exist_ok=True)
    for group, tracks in GROUPS.items():
        sections = []
        for track in tracks:
            spec = SONGS[track]
            files = [track] + ([f"{track}_sd"] if track in SD_TRACKS else [])
            cur = synthesised(track)
            rows = []
            if cur is not None:
                xc = decode(cur).T
                players = f'<div class="lbl">{track}.ogg</div><audio controls loop preload="none" src="{mp3_uri(xc)}"></audio>'
                cur_sd = synthesised(f"{track}_sd")
                if track in SD_TRACKS and cur_sd is not None:
                    xs = decode(cur_sd).T
                    n = min(xc.shape[1], xs.shape[1])
                    players += (f'<div class="lbl">in Sudden death (track + layer)</div><audio controls loop preload="none" '
                                f'src="{mp3_uri(xc[:, :n] + xs[:, :n])}"></audio>')
                rows.append(f'<div class="card cur"><div class="head"><b>Today: synthesised</b><span>make_music.py</span></div>{players}</div>')
            rec = m["picks"].get(track) or recommended(m, track)  # what ships now
            takes = [(k, t) for k, t in m["takes"].items() if t["track"] in files and t.get("cuts")]
            for n, (k, t) in enumerate(sorted(takes), 1):
                players, facts = "", []
                for f, c in t["cuts"].items():
                    y, loop = render(t, f)
                    what = "Sudden death loop" if f.endswith("_sd") else ("Loop" if loop else "One-shot")
                    if spec["kind"] == "suite":
                        what = f"{f} ({'loop' if loop else 'one-shot'})"
                    gain = f" (+{c['gain_db']:.1f} dB intensity over the loop)" if f.endswith("_sd") and f in t["cuts"] and t["track"] == track else ""
                    players += (f'<div class="lbl">{what}: {(c["b"] - c["a"]) / SR:.1f} s'
                                f'{gain}</div>'
                                f'<audio controls {"loop " if loop else ""}preload="none" src="{mp3_uri(y)}"></audio>')
                    if loop:
                        k3 = 4 * SR
                        players += (f'<div class="lbl sm">its seam: last 4 s, then the first 4 s</div><audio controls '
                                    f'preload="none" src="{mp3_uri(np.concatenate([y[:, -k3:], y[:, :k3]], axis=1))}"></audio>')
                        s, typ = seam_check(y)
                        facts.append(f"{what} seam step {s:.3f} vs {typ:.3f} inside, match {c['score']:.2f}")
                shift = t["shift"]
                key = (f'<span class="ok">D</span>' if shift == 0 else
                       f'<span class="bad">{t["key"]}, shifted {shift:+d} semitone to D</span>')
                rows.append(f"""<div class="card{' rec' if k == rec else ''}" data-take="{k}">
 <div class="head"><b>Take {n}: {html.escape(k)}{' · ships now' if k == rec else ''}</b><span>song {t['seconds']:.0f} s · ${t.get('cost_usd') or 0:.2f}</span></div>
 <label class="pick"><input type="radio" name="{t['track']}" value="{k}" data-n="{n}"{' checked data-shipping="1"' if k == rec else ''}> Pick take {n}</label>
 {players}<div class="facts">Key {key} ({t['key_share']:.0%})<br>{'<br>'.join(facts)}</div>
 <details class="prompt"><summary>Prompt{'' if t.get('prompt') == (spec.get('sd_prompt') if t['track'].endswith('_sd') else spec['prompt']) else ' (an earlier version)'}, seed {t['seed']}</summary><pre>{html.escape(t.get('prompt', ''))}</pre></details></div>""")
            sections.append(f"""<section><h2>{html.escape(spec['label'])} <small>{track}</small></h2>
<details><summary>Current prompt (what the next fetch asks for)</summary><pre>{html.escape(spec['prompt'])}</pre></details>
<div class="grid">{''.join(rows)}</div>
<div class="rowctl"><label class="pick decline"><input type="radio" name="{track}" value="decline"> Decline all takes</label>
<textarea data-track="{track}" placeholder="Comment on {html.escape(spec['label'])} (what works, what doesn't, what to ask for instead)"></textarea></div></section>""")
        doc = f"""<!doctype html><html><head><meta charset="utf-8"><title>Soundtrack from Lyria 3 Pro: {group}</title>
<style>
body{{font:15px/1.5 -apple-system,system-ui,sans-serif;background:#f6f1e6;color:#2b2420;max-width:1240px;margin:0 auto;padding:28px}}
h1{{font-size:26px;margin:0 0 4px}} h2{{margin:34px 0 8px;border-bottom:2px solid #b0302a;padding-bottom:4px}} h2 small{{color:#8a7b6e;font-weight:400}}
.lede{{color:#6b5d52}} .note{{background:#fff;border-left:5px solid #b0302a;padding:12px 16px;margin:16px 0;border-radius:4px}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(360px,1fr));gap:14px}}
.card{{background:#fff;border-radius:8px;padding:12px;box-shadow:0 1px 3px #0002}} .card.cur{{outline:2px solid #2b2420}} .card.rec{{outline:3px solid #2f7d32}}
.card.chosen{{outline:3px solid #b0302a}} .card.rec.chosen{{outline:3px solid #2f7d32}}
.pick{{display:inline-block;margin-top:8px;padding:4px 12px;border-radius:14px;background:#eee3cf;cursor:pointer;font-size:13px;font-weight:600}}
.pick:has(input:checked){{background:#b0302a;color:#fff}} .card.rec .pick:has(input:checked){{background:#2f7d32}}
#bar{{position:fixed;left:0;right:0;bottom:0;background:#2b2420;color:#f6f1e6;padding:10px 24px;display:flex;gap:12px;align-items:center;font-size:13.5px;box-shadow:0 -2px 8px #0004}}
#bar code{{background:#463b34;color:#fff;flex:1;padding:6px 8px;white-space:pre-wrap;word-break:break-all}} #bar button{{padding:6px 14px;border:0;border-radius:4px;cursor:pointer;font-weight:600}}
#copy{{background:#f6f1e6}} #reset{{background:#6b5d52;color:#fff}} body{{padding-bottom:120px}}
details.prompt{{margin-top:8px;font-size:12.5px}} details.prompt summary{{cursor:pointer;color:#6b5d52}} details.prompt pre{{background:#f6f1e6;margin:6px 0 0;max-height:240px;overflow:auto}}
.rowctl{{display:flex;gap:12px;align-items:flex-start;margin-top:10px}} .rowctl textarea{{flex:1;min-height:44px;font:14px/1.4 inherit;padding:6px 8px;border:1px solid #d8ccb6;border-radius:6px;background:#fff}}
.pick.decline{{margin-top:4px;white-space:nowrap}} .pick.decline:has(input:checked){{background:#2b2420;color:#fff}} section.declined .card[data-take]{{opacity:.55}}
#bar #msg{{flex:1;max-height:28vh;overflow:auto;background:#463b34;color:#fff;padding:6px 8px;margin:0;white-space:pre-wrap;word-break:break-word;font:12.5px/1.45 ui-monospace,Menlo,monospace}}
.head{{display:flex;justify-content:space-between;gap:8px}} .head span{{color:#8a7b6e;font-size:13px}}
.lbl{{font-size:13px;margin-top:8px;color:#4a3f37}} .lbl.sm{{color:#8a7b6e;font-size:12px;margin-top:2px}}
audio{{width:100%;height:34px}} .facts{{font-size:12.5px;color:#6b5d52;margin-top:8px}} .ok{{color:#2f7d32}} .bad{{color:#b0302a}}
pre{{white-space:pre-wrap;background:#fff;padding:10px;font-size:12.5px}} code{{background:#eee3cf;padding:1px 4px;border-radius:3px}}
</style></head><body>
<h1>Soundtrack from Lyria 3 Pro: {group}</h1>
<div class="lede">{datetime.date.today().isoformat()} · {sum(1 for t in m['takes'].values() if t.get('status') == 'ok')} songs so far, ${cost:.2f} in total ·
pages: {' · '.join(f'<code>{g}.html</code>' for g in GROUPS)} · ADR 0019</div>
<div class="note">Every player is what would ship: the loop cut from the full song, mastered to -14 LUFS (Sudden death +2.5 dB), looping as the game loops it.
The short "seam" player jumps straight to the join. The synthesised track is first in each row; the green outline is the take that ships now.
<b>Pick</b> a take in any row, or <b>Decline all takes</b> if none will do, and add a comment under any track. The bar at the bottom collects
picks, declines and comments into one message (the picks as a command): copy it and paste it to Claude. Everything is kept in this browser until you reset it.</div>
{''.join(sections)}
<div id="bar"><span id="summary"></span><pre id="msg"></pre><button id="copy">Copy</button><button id="reset">Reset</button></div>
<script>
const KEY = "leaping-tiger-music-review-{group}";
const radios = [...document.querySelectorAll('input[type=radio]')];
const notes = [...document.querySelectorAll('textarea[data-track]')];
const saved = JSON.parse(localStorage.getItem(KEY) || "{{}}");
radios.forEach(r => {{ if ((saved.picks || {{}})[r.name] === r.value) r.checked = true; }});
notes.forEach(n => {{ n.value = (saved.notes || {{}})[n.dataset.track] || ""; }});
function update() {{
  const picks = {{}}, changes = [], declined = [], comments = [];
  radios.filter(r => r.checked).forEach(r => {{
    picks[r.name] = r.value;
    if (r.value === 'decline') declined.push(r.name);
    else if (!r.dataset.shipping) changes.push(`${{r.name}}=${{r.value}}`);
  }});
  const noteMap = {{}};
  notes.forEach(n => {{ const v = n.value.trim(); if (v) {{ noteMap[n.dataset.track] = v; comments.push(`- ${{n.dataset.track}}: ${{v}}`); }} }});
  localStorage.setItem(KEY, JSON.stringify({{picks, notes: noteMap}}));
  document.querySelectorAll('.card[data-take]').forEach(c =>
    c.classList.toggle('chosen', !!radios.find(r => r.checked && r.value === c.dataset.take)));
  document.querySelectorAll('section').forEach(s => {{
    const d = s.querySelector('input[value=decline]'); s.classList.toggle('declined', !!(d && d.checked)); }});
  const parts = [];
  if (changes.length) parts.push('Picks:\\nuv run tools/audio/make_music_lyria.py pick ' + changes.join(' ') +
    ' && uv run tools/audio/make_music_lyria.py ship ' + changes.map(c => c.split('=')[0]).join(' '));
  if (declined.length) parts.push('Declined (none of the takes will do): ' + declined.join(', '));
  if (comments.length) parts.push('Comments:\\n' + comments.join('\\n'));
  const n = changes.length + declined.length + comments.length;
  document.getElementById('summary').textContent = n ? `${{changes.length}} picked, ${{declined.length}} declined, ${{comments.length}} commented` : 'No changes';
  document.getElementById('msg').textContent = parts.length
    ? `Music review ({group}):\\n\\n` + parts.join('\\n\\n')
    : 'Every track keeps the take that ships now.';
}}
radios.forEach(r => r.addEventListener('change', update));
notes.forEach(n => n.addEventListener('input', update));
document.getElementById('copy').onclick = () => {{
  const text = document.getElementById('msg').textContent, b = document.getElementById('copy');
  const done = () => {{ b.textContent = 'Copied'; setTimeout(() => b.textContent = 'Copy', 1500); }};
  if (navigator.clipboard) navigator.clipboard.writeText(text).then(done, () => fallback(text, done)); else fallback(text, done);
}};
function fallback(text, done) {{
  const t = document.createElement('textarea'); t.value = text; document.body.appendChild(t); t.select();
  document.execCommand('copy'); t.remove(); done();
}}
document.getElementById('reset').onclick = () => {{
  localStorage.removeItem(KEY); radios.forEach(r => r.checked = !!r.dataset.shipping); notes.forEach(n => n.value = ""); update();
}};
update();
</script>
</body></html>"""
        out = REVIEW / "review" / f"{group}.html"
        out.write_text(doc)
        print(f"{out.relative_to(ROOT)}: {out.stat().st_size // 1024 // 1024} MB", flush=True)


def pick(args: list[str]) -> None:
    m = load()
    for a in args:
        track, take = a.split("=", 1)
        t = m["takes"].get(take)
        if t is None or t["track"] not in (track, f"{track}_sd") or not t.get("cuts"):
            sys.exit(f"{take} is not a cut take of {track}")
        m["picks"][t["track"]] = take
        for f in SONGS[t["track"].removesuffix("_sd")].get("members", []):
            m["picks"].pop(f, None)  # its tracks now come from the suite's song
    save(m)


def write_ogg(path: Path, x: np.ndarray) -> None:
    """make_music.write_ogg (same encoder setting), fed in 64k-frame chunks: libsndfile's Vorbis encoder
    crashes on one long write of a minute or more."""
    import soundfile as sf
    from soundfile import _ffi, _snd
    with sf.SoundFile(str(path), "w", SR, 2, format="OGG", subtype="VORBIS") as f:
        q = _ffi.new("double*", mm.OGG_LEVEL)
        _snd.sf_command(f._file, 0x1301, q, _ffi.sizeof("double"))  # SFC_SET_COMPRESSION_LEVEL
        y = np.ascontiguousarray(x.T.astype(np.float32))
        for i in range(0, len(y), 65536):
            f.write(y[i:i + 65536])


def ship(names: list[str]) -> None:
    """Write every picked (else recommended) take's Oggs, and keep only picked songs in git."""
    m = load()
    rows = []
    todo = []
    for n in names or [t for t in SONGS if SONGS[t]["kind"] != "suite"]:
        todo += SONGS[n].get("members", [n])
    for track in todo:
        suite = SUITE_OF.get(track)
        take = m["picks"].get(track) or (m["picks"].get(suite) if suite else None) or recommended(m, track)
        if take is None:
            print(f"{track}: no cut take")
            continue
        if not (suite and m["picks"].get(suite) == take):
            m["picks"][track] = take
        t = m["takes"][take]
        files = {f: c for f, c in t["cuts"].items() if f in (track, f"{track}_sd")}
        sd_take = m["picks"].get(f"{track}_sd") or recommended(m, f"{track}_sd")
        if track in SD_TRACKS and sd_take:  # a second song for Sudden death replaces the same-song stretch
            m["picks"][f"{track}_sd"] = sd_take
            files[f"{track}_sd"] = None
        stale = MUSIC / f"{track}_sd.ogg"
        if track in SD_TRACKS and f"{track}_sd" not in files and stale.exists():
            # no Sudden death loop yet (no stretch in the song, no second song): the track plays on through
            # Sudden death; an old synthesised layer would crossfade into another key and tempo
            stale.unlink()
            stale.with_name(stale.name + ".import").unlink(missing_ok=True)
            print(f"{track}: no Sudden death loop; removed {stale.name} (fetch --sd {track}, then ship)", flush=True)
        for f in files:
            src = m["takes"][sd_take] if files[f] is None else t
            y, loop = render(src, f)
            path = MUSIC / f"{f}.ogg"
            write_ogg(path, y)
            mm.write_import(path, loop)
            info = mm.analyse(path, loop, None)
            rows.append(info)
            print(f"{info['file']:24s} {info['seconds']:6.1f} s {info['lufs']:6.1f} LUFS peak {info['peak_db']:6.2f} "
                  f"seam {info['seam_step']:.4f}/{info['typical_step']:.4f} {info['kb']:5.0f} KB", flush=True)
    keep = sorted({m["takes"][k]["file"] for k in m["picks"].values()})
    (TAKES / ".gitignore").write_text("# Only the picked songs are committed (ADR 0019); make_music_lyria.py ship writes this.\n"
                                      "*.mp3\n" + "".join(f"!{f}\n" for f in keep))
    save(m)
    print(f"total {sum(r['kb'] for r in rows) / 1024:.1f} MB")


def listing() -> None:
    m = load()
    for k, t in sorted(m["takes"].items()):
        cuts = " ".join(f"{f}:{(c['b'] - c['a']) / SR:.0f}s/{c['score']:.2f}" for f, c in (t.get("cuts") or {}).items())
        star = "*" if k in m["picks"].values() else " "
        print(f"{star} {k:26s} {t['status']:6s} {t.get('seconds', 0):5.0f}s key {t.get('key', '-'):3s} {cuts}")


if __name__ == "__main__":
    stage, rest = (sys.argv[1], sys.argv[2:]) if len(sys.argv) > 1 else ("", [])
    if stage == "fetch":
        fetch([r for r in rest if r != "--sd"], "--sd" in rest)
    elif stage == "cut":
        cut(rest)
    elif stage == "page":
        page()
    elif stage == "pick":
        pick(rest)
    elif stage == "ship":
        ship(rest)
    elif stage == "list":
        listing()
    else:
        sys.exit(__doc__)
