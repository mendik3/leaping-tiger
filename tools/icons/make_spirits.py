#!/usr/bin/env python3
"""Writes the fighter select's icons in the animal-spirit style: one emblem
per animal to assets/icons/spirits/<animal>.svg, and one Signature badge per
animal to assets/icons/signatures/<animal>.svg (drawn by SigIcon).

The look: each animal has its own vivid colour, thrown down as a sumi-e ink
splash (an irregular blot with drips and flecks). Over it stands the animal's
spirit as a paper-cut: cream shapes edged in ink, ink details, gold spirit
flames trailing behind and an auspicious cloud (xiangyun) curl. The poses
differ (heads, profiles, full figures, leaps) so each reads by silhouette.

Every emblem is a 256 x 256 canvas centred on the card's emblem; the animal
keeps clear of the lower right, where the Signature badge sits. The splashes
are seeded, so a rerun writes the same files. Run from the repo root:

    python3 tools/icons/make_spirits.py
"""
from __future__ import annotations

import math
import os
import random

CREAM = "#fff6e2"
SHADE = "#f1d9ab"    # the paper's second tone, for muzzles and inner ears
GOLD = "#f2bf3c"
INK = "#1e1a16"
RED = "#d81e3c"      # the crane's crown

# Each animal's colour: (splash, its darker ink), vivid but brushed.
COLOURS = {
    "crane": ("#d81e3c", "#8c0f22"),     # crimson
    "rabbit": ("#ef6aa2", "#a8336a"),    # peach blossom
    "mouse": ("#8e44c4", "#56227f"),     # plum
    "elephant": ("#3f51c8", "#222d80"),  # indigo
    "duck": ("#1f9be6", "#0f5f94"),      # azure
    "rhino": ("#11a59d", "#08645f"),     # slate teal
    "panda": ("#2fae5a", "#176b35"),     # jade
    "frog": ("#8cc63f", "#4f7d18"),      # lotus leaf
    "monkey": ("#f5b800", "#9c6d00"),    # saffron
    "kangaroo": ("#ff8a1c", "#b0520a"),  # tangerine
    "tiger": ("#e8401c", "#8f1f08"),     # vermilion
    "bear": ("#9a4a26", "#5a2812"),      # cinnabar brown
    "unicorn": ("#d660c8", "#8a2a80"),   # orchid (the secret one)
}

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icons")
OUT = os.path.join(ROOT, "spirits")
SIG_OUT = os.path.join(ROOT, "signatures")


# --- Drawing helpers ------------------------------------------------------

def fill(d: str, colour: str = CREAM, outline: str | None = INK, w: float = 4.5) -> str:
    """A flat paper shape, edged in ink unless outline is None."""
    stroke = f' stroke="{outline}" stroke-width="{w}" stroke-linejoin="round"' if outline else ""
    return f'<path d="{d}" fill="{colour}"{stroke}/>'


def line(d: str, colour: str = INK, w: float = 4.0) -> str:
    """A brush line with round ends."""
    return (f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w}" '
            f'stroke-linecap="round" stroke-linejoin="round"/>')


def limb(d: str, w: float = 10.0, colour: str = CREAM) -> str:
    """A thick paper limb along a path, edged in ink."""
    return line(d, INK, w + 8.0) + line(d, colour, w)


def circle(x: float, y: float, r: float, colour: str = CREAM, outline: str | None = INK, w: float = 4.5) -> str:
    stroke = f' stroke="{outline}" stroke-width="{w}"' if outline else ""
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{colour}"{stroke}/>'


def ellipse(x: float, y: float, rx: float, ry: float, colour: str = CREAM, outline: str | None = INK,
            w: float = 4.5, rot: float = 0.0) -> str:
    stroke = f' stroke="{outline}" stroke-width="{w}"' if outline else ""
    tr = f' transform="rotate({rot} {x} {y})"' if rot else ""
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{colour}"{stroke}{tr}/>'


def mirror(*parts: str) -> str:
    """The parts plus their mirror image across x = 0."""
    body = "".join(parts)
    return body + f'<g transform="scale(-1 1)">{body}</g>'


def group(tx: float, ty: float, parts: list[str], s: float = 1.0, rot: float = 0.0) -> str:
    return f'<g transform="translate({tx} {ty}) rotate({rot}) scale({s})">{"".join(parts)}</g>'


# --- Shared motifs ---------------------------------------------------------

def spiral(cx: float, cy: float, r: float, colour: str = INK, w: float = 3.5, flip: bool = False) -> str:
    """A cloud curl: shrinking half-turns into the centre."""
    sweep = 1 if flip else 0
    d = f"M {cx + r:.1f} {cy:.1f} A {r:.1f} {r:.1f} 0 0 {sweep} {cx - r:.1f} {cy:.1f} "
    d += f"A {r * 0.72:.1f} {r * 0.72:.1f} 0 0 {sweep} {cx + r * 0.44:.1f} {cy:.1f} "
    d += f"A {r * 0.42:.1f} {r * 0.42:.1f} 0 0 {sweep} {cx - r * 0.4:.1f} {cy:.1f}"
    return line(d, colour, w)


def cloud(x: float, y: float, s: float = 1.0, flip: bool = False) -> str:
    """A xiangyun: three scalloped lobes on a flat base, a big curl in the
    middle lobe and a gold ribbon tail streaming off to one side."""
    parts = [
        fill("M 20 6 C 44 4 62 10 82 0 C 70 16 46 20 18 18 Z", GOLD, INK, 3.5),
        circle(-26, 0, 15),
        circle(22, -2, 17),
        circle(-2, -12, 22),
        fill("M -40 2 L 38 2 C 40 12 30 18 20 18 L -30 18 C -40 18 -44 10 -40 2 Z", CREAM, None),
        line("M -40 4 C -42 14 -34 18 -26 18 L 22 18 C 32 18 40 12 38 2", INK, 4.5),
        spiral(-2, -12, 13),
        spiral(-26, 0, 8, w=3.0, flip=True),
        spiral(22, -2, 9, w=3.0),
    ]
    sx = -s if flip else s
    return f'<g transform="translate({x} {y}) scale({sx} {s})">{"".join(parts)}</g>'


def flame(x: float, y: float, rot: float, s: float = 1.0) -> str:
    """A spirit flame: a gold tongue with a hooked tip and a cream heart,
    rising from (x, y) along `rot` degrees from straight up."""
    outer = "M -14 0 C -22 -24 -4 -40 -12 -66 C -10 -74 -2 -78 4 -76 C -4 -68 0 -60 8 -52 C 22 -36 20 -14 14 0 Z"
    inner = "M -6 -4 C -10 -20 2 -30 -2 -46 C 8 -36 12 -20 8 -4 Z"
    return group(x, y, [fill(outer, GOLD, INK, 3.5), fill(inner, CREAM, None)], s, rot)


def flames(x: float, y: float, s: float = 1.0, rot: float = 0.0) -> str:
    """Three tongues fanned behind (x, y), trailing the spirit up and left."""
    return group(x, y, [flame(-8, 6, -58, 0.7), flame(0, 0, -34, 0.9), flame(12, -4, -12, 0.74)], s, rot)


def mark(x: float, y: float, s: float = 1.0) -> str:
    """The spirit mark every animal carries on its brow: a small flame jewel."""
    return group(x, y, [fill("M 0 -12 C 6 -4 8 2 0 10 C -8 2 -6 -4 0 -12 Z", GOLD, INK, 2.5)], s)


def eye(x: float, y: float, r: float = 6.0, slant: float = 0.0, brow: bool = True) -> str:
    """A fierce kung fu eye: an almond with an ink pupil and a hard brow."""
    parts = [
        f'<path d="M {-r * 1.5} 0 C {-r * 0.6} {-r * 1.2} {r * 0.8} {-r * 1.1} {r * 1.5} {-r * 0.2} '
        f'C {r * 0.8} {r * 0.9} {-r * 0.6} {r * 0.9} {-r * 1.5} 0 Z" fill="{CREAM}" stroke="{INK}" '
        f'stroke-width="2.5" stroke-linejoin="round"/>',
        f'<circle cx="{r * 0.15}" cy="0" r="{r * 0.62}" fill="{INK}"/>',
        f'<circle cx="{r * 0.4}" cy="{-r * 0.25}" r="{r * 0.2}" fill="{CREAM}"/>',
    ]
    if brow:
        parts.append(line(f"M {-r * 1.7} {-r * 1.3} Q {0} {-r * 2.1} {r * 1.7} {-r * 1.0}", INK, 3.5))
    return group(x, y, parts, 1.0, slant)


def feather_fan(x: float, y: float, angles: list[float], length: float, tip: str = INK) -> str:
    """A wing as a paper-cut fan of long feathers, dark at the tips."""
    out = []
    for i, rot in enumerate(angles):
        ln = length * (1.0 - 0.08 * i)
        out.append(group(x, y, [ellipse(0, -ln * 0.5, 10, ln * 0.5, tip, INK, 3.5),
                                ellipse(0, -ln * 0.36, 9, ln * 0.36, CREAM, INK, 3.0)], 1.0, rot))
    return "".join(out)


# --- The ink splash --------------------------------------------------------

def _blob(rng: random.Random, cx: float, cy: float, r: float, n: int, wobble: float) -> str:
    """A closed, smooth, irregular blot: a noisy circle through Catmull-Rom."""
    pts = []
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.12, 0.12)
        rr = r * (1.0 + rng.uniform(-wobble, wobble))
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d = f"M {pts[0][0]:.1f} {pts[0][1]:.1f} "
    for i in range(n):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f"C {c1[0]:.1f} {c1[1]:.1f} {c2[0]:.1f} {c2[1]:.1f} {p2[0]:.1f} {p2[1]:.1f} "
    return d + "Z"


def _drip(a: float, r0: float, r1: float, w: float) -> str:
    """A splash arm: a tapering streak from radius r0 out to a round drop at r1."""
    ux, uy = math.cos(a), math.sin(a)
    px, py = -uy, ux
    bx, by = ux * r0, uy * r0
    ex, ey = ux * r1, uy * r1
    mx, my = ux * (r1 - w * 1.2), uy * (r1 - w * 1.2)
    d = (f"M {bx + px * w * 1.6:.1f} {by + py * w * 1.6:.1f} "
         f"Q {mx + px * w * 0.3:.1f} {my + py * w * 0.3:.1f} {ex + px * w:.1f} {ey + py * w:.1f} "
         f"A {w:.1f} {w:.1f} 0 1 0 {ex - px * w:.1f} {ey - py * w:.1f} "
         f"Q {mx - px * w * 0.3:.1f} {my - py * w * 0.3:.1f} {bx - px * w * 1.6:.1f} {by - py * w * 1.6:.1f} Z")
    return d


def splash(animal: str) -> str:
    """The animal's colour thrown down as ink: a pale wash, the blot, arms
    that end in drops, loose flecks, and a few darker pools."""
    colour, dark = COLOURS[animal]
    rng = random.Random(animal)
    out = [f'<path d="{_blob(rng, 0, 0, 98, 16, 0.10)}" fill="{colour}" fill-opacity="0.28"/>']
    body = [_blob(rng, 0, 0, 80, 14, 0.13)]
    for _ in range(9):
        a = rng.uniform(0, math.tau)
        body.append(_drip(a, 62, rng.uniform(92, 116), rng.uniform(4.0, 7.5)))
    # Each its own path, so overlaps never cut holes by winding.
    out.extend(f'<path d="{d}" fill="{colour}"/>' for d in body)
    for _ in range(12):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(96, 120)
        out.append(f'<circle cx="{math.cos(a) * r:.1f}" cy="{math.sin(a) * r:.1f}" '
                   f'r="{rng.uniform(2.0, 5.5):.1f}" fill="{colour}"/>')
    for _ in range(3):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(30, 62)
        out.append(f'<path d="{_blob(rng, math.cos(a) * r, math.sin(a) * r, rng.uniform(12, 22), 8, 0.25)}" '
                   f'fill="{dark}" fill-opacity="0.35"/>')
    return "".join(out)


# --- The animals ------------------------------------------------------------

def panda() -> list[str]:
    """Sitting full figure, hugging a bamboo stalk."""
    return [
        line("M 58 96 L 46 -86", INK, 13.0), line("M 58 96 L 46 -86", "#bfe3a0", 7.0),
        line("M 55 52 L 61 51 M 51 2 L 57 1 M 48 -44 L 54 -45", INK, 3.5),
        fill("M 49 -50 C 70 -64 84 -60 92 -50 C 76 -48 64 -46 49 -50 Z", "#bfe3a0", INK, 3.0),
        fill("M 52 -8 C 72 -6 84 6 86 16 C 72 10 62 4 52 -8 Z", "#bfe3a0", INK, 3.0),
        ellipse(-30, 70, 20, 15, INK, None), ellipse(26, 72, 20, 15, INK, None),
        ellipse(-2, 34, 44, 42),
        ellipse(-38, 18, 13, 26, INK, None, rot=25), ellipse(34, 16, 13, 26, INK, None, rot=-30),
        circle(-30, -58, 13, INK, None), circle(26, -58, 13, INK, None),
        ellipse(-2, -26, 40, 34),
        ellipse(-17, -26, 10, 13, INK, None, rot=30), ellipse(13, -26, 10, 13, INK, None, rot=-30),
        circle(-15, -27, 3.6, CREAM, None), circle(11, -27, 3.6, CREAM, None),
        fill("M -10 -10 C -10 -15 6 -15 6 -10 C 6 -5 0 -3 -2 -3 C -4 -3 -10 -5 -10 -10 Z", INK, None),
        line("M -2 -3 L -2 0 M -10 3 C -6 6 -2 4 -2 0 C -2 4 2 6 6 3", INK, 3.0),
        mark(-2, -46, 0.8),
    ]


def bear() -> list[str]:
    """A big front head, one paw raised with its claws out."""
    head = ("M 0 -48 C 34 -48 54 -28 58 -4 C 62 20 54 44 32 54 C 20 60 -20 60 -32 54 "
            "C -54 44 -62 20 -58 -4 C -54 -28 -34 -48 0 -48 Z")
    paw = "M 50 -6 C 46 -26 52 -46 66 -52 C 82 -56 94 -44 92 -26 C 90 -12 80 0 66 4 C 58 6 52 2 50 -6 Z"
    side = [circle(42, -38, 17), circle(42, -38, 8, SHADE, None)]
    return [group(-10, 6, [
        mirror(*side), fill(head),
        ellipse(0, 26, 27, 20, SHADE),
        mirror(eye(22, -4, 5.5, 8)),
        fill("M -13 14 C -13 7 13 7 13 14 C 13 21 5 25 0 25 C -5 25 -13 21 -13 14 Z", INK, None),
        line("M 0 25 L 0 32 M -14 36 C -6 44 6 44 14 36", INK, 3.5),
        fill("M -10 38 L -8 44 L -4 39 Z M 10 38 L 8 44 L 4 39 Z", CREAM, INK, 2.0),
        mark(0, -30),
        limb("M 44 40 C 60 30 68 10 70 -8", 18.0),
        fill(paw), ellipse(72, -18, 11, 9, SHADE, INK, 3.0),
        circle(60, -38, 5, SHADE, INK, 2.5), circle(72, -43, 5, SHADE, INK, 2.5), circle(84, -36, 5, SHADE, INK, 2.5),
        fill("M 58 -50 L 56 -62 L 63 -51 Z M 72 -55 L 73 -68 L 77 -54 Z M 87 -46 L 94 -56 L 90 -42 Z", INK, INK, 2.0),
    ])]


def rhino() -> list[str]:
    """A charging profile head, horn first."""
    head = ("M -66 -14 C -50 -40 -16 -46 12 -38 C 34 -32 52 -20 66 -2 C 76 12 72 30 58 36 "
            "C 38 44 8 48 -16 46 C -42 44 -62 40 -70 26 C -74 12 -72 -2 -66 -14 Z")
    return [group(-4, 6, [
        fill("M -44 -30 C -52 -52 -44 -68 -32 -76 C -26 -62 -24 -46 -28 -34 Z"),
        fill(head),
        fill("M 34 -24 C 46 -42 56 -64 50 -90 C 70 -70 72 -38 64 -6 Z", GOLD, INK, 4.0),
        fill("M 10 -36 C 14 -46 18 -52 16 -62 C 28 -52 30 -42 28 -30 Z", GOLD, INK, 3.5),
        fill("M -38 -32 C -26 -10 -26 14 -36 40 L -48 38 C -40 14 -40 -8 -50 -26 Z", SHADE, INK, 3.0),
        line("M -12 22 C 6 30 20 30 34 26", INK, 3.0),
        eye(4, -12, 5.0, 12),
        line("M 52 10 C 56 6 60 8 60 12", INK, 3.5),
        line("M 62 30 C 54 32 46 32 40 30", INK, 3.5),
        mark(-14, -30, 0.8),
    ])]


def elephant() -> list[str]:
    """A front head with great fanned ears, tusks and a long curling trunk."""
    ear = "M -26 -34 C -56 -64 -102 -44 -98 -2 C -96 34 -66 50 -40 32 C -30 10 -26 -12 -26 -34 Z"
    head = "M 0 -56 C 30 -56 44 -34 42 -8 C 40 12 30 22 18 26 L -18 26 C -30 22 -40 12 -42 -8 C -44 -34 -30 -56 0 -56 Z"
    trunk = ("M -14 14 C -16 46 -12 70 8 76 C 26 80 38 66 30 54 C 24 48 16 54 18 60 "
             "C 10 62 6 54 6 44 C 6 34 12 26 14 14 Z")
    side = [fill(ear), fill("M -32 -26 C -64 -46 -88 -22 -84 2 C -80 22 -62 30 -46 20 Z", SHADE, None)]
    tusk = [fill("M 14 20 C 26 28 36 40 46 38 C 40 50 22 46 12 32 Z", CREAM, INK, 3.0)]
    return [group(0, -4, [mirror(*side), fill(head), mirror(*tusk), fill(trunk),
            line("M -8 36 C -2 38 4 38 8 36 M -8 48 C -2 50 4 50 8 48 M -4 60 C 0 62 4 62 8 60", INK, 3.0),
            mirror(eye(20, -12, 5.0, 8)), mark(0, -36)])]


def tiger() -> list[str]:
    """A full-length leap up and to the right, claws reaching."""
    stripes = "M -30 -20 C -26 -8 -28 4 -34 12 M -12 -26 C -8 -12 -10 2 -16 10 M 6 -30 C 10 -18 8 -6 2 2 M -44 -6 C -42 2 -44 8 -48 12"
    return [group(-6, 8, [
        limb("M -46 -4 C -72 -6 -82 -32 -70 -50 C -62 -60 -50 -54 -56 -46", 9.0),
        line("M -62 -10 L -70 -2 M -76 -28 L -84 -26", INK, 3.0),
        limb("M -34 12 L -58 34 L -84 38", 15.0), limb("M -22 18 L -40 46 L -62 58", 15.0),
        ellipse(-8, -6, 50, 24, rot=-18),
        line(stripes, INK, 4.5),
        limb("M 26 -26 L 56 -16 L 80 -22", 14.0), limb("M 22 -12 L 46 8 L 70 10", 14.0),
        fill("M 82 -28 L 92 -24 L 84 -18 M 72 4 L 82 8 L 74 14", CREAM, INK, 2.5),
        fill("M 34 -60 L 40 -78 L 50 -62 Z", CREAM),
        circle(46, -42, 23),
        ellipse(64, -34, 13, 10, SHADE),
        fill("M 70 -40 L 76 -38 L 72 -34 Z", INK, None),
        line("M 54 -26 C 60 -22 66 -24 72 -28", INK, 3.0),
        line("M 30 -48 C 34 -44 34 -40 30 -36 M 38 -60 C 40 -56 42 -54 46 -54", INK, 4.0),
        eye(52, -48, 5.0, 10),
    ])]


def monkey() -> list[str]:
    """A front head before his staff, under the golden circlet."""
    head = "M 0 -46 C 30 -46 44 -24 44 2 C 44 30 26 50 0 50 C -26 50 -44 30 -44 2 C -44 -24 -30 -46 0 -46 Z"
    face = ("M 0 -18 C 10 -30 32 -26 32 -6 C 32 6 26 14 24 20 C 22 36 12 44 0 44 "
            "C -12 44 -22 36 -24 20 C -26 14 -32 6 -32 -6 C -32 -26 -10 -30 0 -18 Z")
    side = [circle(50, 0, 16), circle(50, 0, 8, SHADE, None)]
    tufts = "M -28 -38 L -22 -60 L -10 -46 L 0 -66 L 10 -46 L 22 -60 L 28 -38 Z"
    staff = "M -88 74 L 88 -74"
    return [group(0, 8, [
        line(staff, INK, 16.0), line(staff, GOLD, 9.0),
        line("M -84 70 L -74 62 M 74 -62 L 84 -70", INK, 10.0),
        mirror(*side), fill(tufts), fill(head, SHADE), fill(face),
        line("M -40 -26 C -18 -40 18 -40 40 -26", INK, 9.0),
        line("M -40 -26 C -18 -40 18 -40 40 -26", GOLD, 4.5),
        mark(0, -37, 0.8),
        mirror(eye(14, -4, 5.0, 6)),
        mirror(line("M 5 18 L 7 20", INK, 4.0)),
        line("M -14 29 C -6 36 6 36 14 29", INK, 3.5),
    ])]


def crane() -> list[str]:
    """Full figure: one leg down, wings thrown up in the crane stance."""
    body = "M -44 22 C -34 2 -2 -4 20 2 C 34 8 36 22 24 32 C 6 42 -22 42 -44 22 Z"
    tail = "M -40 20 C -58 22 -70 30 -78 42 C -64 40 -52 36 -38 32 Z"
    neck = "M 22 8 C 40 -10 26 -34 44 -54"
    return [
        line("M -2 32 L 0 86 M -8 86 L 8 86", INK, 4.5),
        line("M 8 34 L 24 50 L 10 58", INK, 4.5),
        feather_fan(-8, 2, [-78, -60, -42], 84),
        fill(tail, INK, None), fill(body),
        limb(neck, 9.0),
        feather_fan(4, 0, [-26, -8, 10], 70),
        fill("M 52 -62 L 92 -50 L 50 -50 Z", GOLD, INK, 3.0),
        circle(46, -58, 12),
        circle(44, -67, 6, RED, INK, 2.0),
        circle(50, -59, 2.8, INK, None),
    ]


def kangaroo() -> list[str]:
    """Full figure, upright on its tail, gloves up."""
    tail = "M -20 40 C -46 50 -70 62 -92 80 C -62 82 -34 72 -6 58 Z"
    foot = "M -12 52 C 10 62 40 72 58 76 C 68 78 68 88 58 88 L -4 86 C -18 84 -22 60 -12 52 Z"
    body = "M 22 -46 C 0 -40 -26 -10 -28 24 C -30 46 -14 58 6 56 C 26 54 34 38 32 20 C 30 0 34 -24 36 -36 Z"
    head = ("M 22 -58 C 28 -70 46 -72 56 -62 C 64 -56 76 -54 80 -48 C 82 -42 76 -38 66 -38 "
            "C 52 -38 40 -34 30 -36 C 20 -40 18 -50 22 -58 Z")
    return [group(-12, 0, [
        fill(tail, SHADE),
        fill(foot, SHADE),
        ellipse(-6, 36, 30, 24, SHADE, rot=-30),
        fill(body),
        fill("M 6 -20 C -4 0 -4 24 6 44 C 16 30 18 0 14 -24 Z", SHADE, None),
        fill("M 24 -60 C 14 -74 12 -94 18 -106 C 30 -96 34 -78 32 -64 Z"),
        fill("M 34 -64 C 32 -80 36 -98 44 -108 C 52 -96 50 -78 42 -64 Z"),
        line("M 22 -70 C 20 -80 20 -90 21 -96 M 40 -72 C 40 -84 42 -94 44 -100", INK, 3.0),
        fill(head),
        limb("M 26 -10 C 34 -8 40 -10 44 -14", 7.0),
        circle(48, -16, 9, RED),
        limb("M 30 -24 C 40 -28 50 -28 56 -26", 7.0),
        circle(64, -26, 11, RED),
        line("M 56 -34 L 56 -18", CREAM, 3.0),
        circle(80, -47, 3.5, INK, None),
        eye(46, -52, 4.0, 14, brow=True),
        mark(30, -50, 0.55),
    ])]


def rabbit() -> list[str]:
    """Full figure in mid-leap, ears streaming back."""
    return [group(0, 10, [
        ellipse(-6, -62, 9, 34, CREAM, rot=-62), ellipse(-8, -60, 4, 24, SHADE, None, rot=-62),
        ellipse(4, -70, 9, 36, CREAM, rot=-50), ellipse(4, -70, 4, 26, SHADE, None, rot=-50),
        limb("M -36 18 L -62 32 L -92 30", 13.0),
        circle(-52, -6, 11),
        ellipse(-4, 4, 46, 26, rot=-14),
        limb("M 32 6 L 50 20 L 66 30", 9.0), limb("M 24 14 L 36 32 L 50 40", 9.0),
        ellipse(42, -26, 24, 19, rot=-14),
        ellipse(58, -18, 8, 6, SHADE, None),
        fill("M 64 -24 L 68 -20 L 63 -18 Z", INK, None),
        line("M 60 -14 L 82 -20 M 60 -12 L 82 -6", INK, 2.5),
        line("M -26 -14 C -14 -20 0 -22 12 -20", INK, 3.0),
        eye(44, -32, 5.0, 4),
        mark(30, -40, 0.6),
    ])]


def mouse() -> list[str]:
    """Sitting in profile, its long tail coiled round in a spiral."""
    body = "M -40 40 C -48 6 -26 -22 2 -22 C 26 -22 40 0 38 24 C 36 46 18 58 -6 58 C -24 58 -36 52 -40 40 Z"
    head = "M -4 -20 C 2 -46 30 -52 48 -40 C 58 -32 70 -22 82 -18 C 76 -10 64 -6 50 -4 C 34 -2 18 -2 6 -8 Z"
    tail = "M -36 48 C -60 58 -86 40 -82 10 C -78 -14 -52 -22 -40 -6 C -30 8 -46 22 -56 12"
    return [group(4, 6, [
        limb(tail, 4.0, CREAM),
        fill(body),
        fill("M -8 4 C -20 18 -18 40 -4 50 C 12 46 18 26 10 8 Z", SHADE, None),
        limb("M 22 30 L 36 40", 7.0),
        ellipse(10, 54, 16, 6),
        fill(head),
        circle(14, -50, 22), circle(16, -50, 13, SHADE, None),
        circle(82, -18, 4.5, INK, None),
        line("M 66 -10 L 92 -4 M 64 -6 L 86 4 M 68 -14 L 94 -16", INK, 2.0),
        eye(42, -28, 5.0, 10),
        mark(26, -38, 0.6),
    ])]


def frog() -> list[str]:
    """Crouched from the front, legs folded wide to spring."""
    head = "M 0 -18 C 46 -18 66 4 64 24 C 62 46 34 54 0 54 C -34 54 -62 46 -64 24 C -66 4 -46 -18 0 -18 Z"
    leg = ("M 44 12 C 70 0 92 18 86 44 C 82 60 66 66 52 60 L 72 78 C 76 82 72 88 66 86 "
           "L 40 66 C 32 58 36 44 46 40 Z")
    toes = "M 66 86 L 62 96 M 72 84 L 76 94 M 74 78 L 86 82"
    side = [fill(leg), line(toes, INK, 4.5), line(toes, CREAM, 1.5),
            limb("M 22 48 L 26 66", 7.0), line("M 18 70 L 26 66 L 34 70 M 26 66 L 26 74", INK, 3.5),
            circle(32, -22, 21), circle(32, -22, 12, SHADE, None),
            ellipse(32, -22, 9, 5.5, INK, None), circle(35, -24, 2.2, CREAM, None),
            line("M 14 -42 Q 32 -54 52 -40", INK, 3.5),
            circle(44, 28, 4.5, SHADE, None), circle(52, 12, 3.2, SHADE, None)]
    return [group(0, -2, [mirror(*side), fill(head), mark(0, 2),
            line("M -48 26 C -24 42 24 42 48 26", INK, 4.5),
            mirror(line("M 8 12 L 10 14", INK, 4.0))])]


def duck() -> list[str]:
    """A whole duck afloat on rippling water, wing half raised."""
    body = "M -64 6 C -50 14 -36 8 -18 8 C 10 8 40 10 52 28 C 60 42 46 58 14 60 L -30 60 C -56 58 -70 40 -64 6 Z"
    neck = "M 18 12 C 24 0 14 -14 18 -32"
    bill = "M 38 -44 C 56 -50 78 -46 82 -38 C 84 -30 74 -26 60 -26 C 50 -26 42 -30 36 -30 Z"
    return [group(-6, 4, [
        line("M -80 72 C -64 66 -50 78 -34 72 C -18 66 -4 78 12 72 C 28 66 42 78 58 72", INK, 4.0),
        line("M -50 86 C -36 80 -22 90 -8 86 C 6 80 20 90 34 86", INK, 3.5),
        fill(body),
        feather_fan(-12, 22, [-70, -52, -34], 58),
        limb(neck, 16.0),
        circle(20, -38, 22),
        fill("M 4 -58 C 0 -72 10 -82 20 -82 C 16 -74 18 -66 24 -60 Z", GOLD, INK, 3.0),
        fill(bill, GOLD, INK, 4.0),
        line("M 40 -36 C 56 -36 70 -34 80 -36", INK, 2.5),
        circle(52, -41, 2.2, INK, None),
        eye(22, -42, 5.5, 10),
    ])]


RAINBOW = ["#ff9ec7", "#ffc48a", "#fff08a", "#a8f0b4", "#9ad8ff", "#c7a8ff"]  # Princess Sparkle's mane


def unicorn() -> list[str]:
    """Head and arched neck in profile, chin up, a spiral horn, a rainbow mane."""
    neck = "M -46 74 C -46 24 -26 -18 6 -40 L 40 -18 C 20 4 10 40 18 74 Z"
    head = ("M 4 -46 C 18 -68 50 -68 66 -52 C 76 -42 86 -30 90 -18 C 92 -6 84 2 72 0 "
            "C 56 -2 40 -10 30 -16 C 16 -22 6 -32 4 -46 Z")
    mane = [circle(-8 - 7 * i, -50 + 20 * i, 13 - i * 0.6, RAINBOW[i]) for i in range(len(RAINBOW))]
    return [group(-6, 4, [
        fill(neck),
        fill("M 0 -20 C -12 6 -16 40 -10 70 L 8 70 C 4 40 8 10 22 -10 Z", SHADE, None),
        *mane,
        fill("M 14 -52 C 8 -68 12 -82 20 -90 C 30 -78 30 -64 26 -54 Z"),
        fill("M 17 -56 C 14 -66 16 -76 20 -82 C 25 -74 25 -64 23 -58 Z", SHADE, None),
        fill(head),
        ellipse(78, -10, 13, 9, SHADE, None),
        circle(86, -12, 2.6, INK, None),
        line("M 66 -2 C 72 2 80 2 86 -2", INK, 2.5),
        fill("M 38 -60 L 76 -112 L 52 -54 Z", GOLD, INK, 3.5),
        line("M 44 -68 L 56 -66 M 52 -80 L 62 -78 M 60 -92 L 68 -90", INK, 2.5),
        circle(76, -112, 3.0, CREAM, INK, 1.5),
        eye(40, -36, 5.0, 8, brow=False),
        line("M 33 -41 L 29 -48 M 39 -43 L 37 -51 M 46 -42 L 47 -50", INK, 2.5),
    ])]


# animal -> (builder, where the flames rise from, the cloud's centre or None)
ANIMALS = {
    "panda": (panda, (-30, -54), (-62, 80)),
    "bear": (bear, (-40, -36), (-56, 70)),
    "rhino": (rhino, (-56, -24), (-50, 74)),
    "elephant": (elephant, (-40, -50), (-60, 66)),
    "tiger": (tiger, (-60, -40), None),
    "monkey": (monkey, (-34, -50), (-56, 72)),
    "crane": (crane, (-46, -6), (-44, 82)),
    "kangaroo": (kangaroo, (-30, -36), None),
    "rabbit": (rabbit, (-58, -20), (-50, 76)),
    "mouse": (mouse, (-20, -40), None),
    "frog": (frog, (-40, -18), None),
    "duck": (duck, (-48, -34), None),
    "unicorn": (unicorn, (-52, -40), (-58, 80)),
}


def svg(animal: str) -> str:
    build, (fx, fy), place = ANIMALS[animal]
    body = splash(animal) + flames(fx, fy) + "".join(build())
    if place is not None:
        body += cloud(place[0], place[1], 0.7)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">'
            f'<g transform="translate(128 128)">{body}</g></svg>\n')


# --- Signature badges ----------------------------------------------------
# A whole badge per animal on a 128 x 128 canvas: a gold rim, a face in the
# animal's colour, a thin cream ring knotted with four cloud curls, and the
# move as one bold paper-cut glyph that still reads at 40 px.

def curl(x: float, y: float, r: float, colour: str = GOLD, w: float = 2.5, flip: bool = False) -> str:
    return spiral(x, y, r, colour, w, flip)


def sig_panda() -> list[str]:  # Dumpling Avalanche: a big rolling ball with a rider stuck on, puffs of flour behind
    return [line("M -46 -8 L -30 -8 M -50 8 L -32 8", CREAM, 6.0),
            circle(-38, 26, 7, CREAM, INK, 3.0), circle(-28, 32, 5, CREAM, INK, 2.5),
            circle(4, 4, 32), spiral(4, 8, 18, INK, 4.5),
            ellipse(-8, -14, 6, 8, INK, None, rot=-30), ellipse(14, -14, 6, 8, INK, None, rot=30),
            group(30, -30, [circle(0, 0, 11, GOLD, INK, 3.5), line("M -5 -1 L 5 -1 M -4 5 C 0 8 4 5 4 5", INK, 2.5)])]


def sig_bear() -> list[str]:  # Catch of the Day: a salmon rod, the line and a hook with a float
    return [line("M -30 30 C -10 -10 16 -36 40 -40", INK, 3.0),
            line("M 30 -30 C 34 -6 34 14 30 26", CREAM, 3.5),
            line("M 30 26 C 30 34 22 36 20 28", INK, 4.0),
            circle(31, -2, 5.5, "#d81e3c", INK, 2.5), circle(31, 4, 4, CREAM, INK, 2.0),
            group(-12, 6, [fill("M 0 22 C 14 4 14 -16 0 -32 C -14 -16 -14 4 0 22 Z"),
                           fill("M 0 -28 L 14 -44 L 0 -38 L -14 -44 Z", GOLD, INK, 3.0),
                           line("M -8 -4 C -2 0 2 0 8 -4 M -7 -14 C -2 -10 2 -10 7 -14", INK, 3.0),
                           circle(0, 10, 2.8, INK, None)], 0.9, 40)]


def sig_rhino() -> list[str]:  # Iron Wall Charge: the horn bursting through a wall, bricks flying
    bricks = ("M 22 -42 L 38 -36 L 34 -24 L 18 -30 Z M 34 -14 L 48 -12 L 46 0 L 32 -2 Z "
              "M 30 10 L 46 12 L 44 24 L 28 22 Z M 16 28 L 32 32 L 30 42 L 14 38 Z")
    return [fill(bricks, CREAM, INK, 3.0),
            line("M -52 -10 L -40 -10 M -54 6 L -40 6", CREAM, 5.0),
            fill("M -38 30 L 16 30 C 22 6 18 -18 4 -40 C -2 -10 -18 14 -38 30 Z", CREAM, INK, 4.5),
            fill("M -12 24 L 8 24 C 10 10 8 -2 4 -14 C 0 2 -6 14 -12 24 Z", GOLD, None),
            line("M 22 -6 L 28 -6 M 20 4 L 26 6", GOLD, 3.0)]


def sig_elephant() -> list[str]:  # Monsoon Trumpet: the blast with music notes riding it, rain falling
    def note(x: float, y: float, s: float) -> str:
        return group(x, y, [ellipse(0, 0, 6, 4.5, CREAM, INK, 2.5, rot=-20),
                            line("M 5 -1 L 5 -20 C 9 -16 13 -14 13 -8", INK, 3.0)], s)
    return [line("M -10 -24 A 30 30 0 0 1 -10 24", CREAM, 5.0),
            line("M 16 -40 A 52 52 0 0 1 16 40", GOLD, 4.0),
            fill("M -46 -8 L -18 -24 L -18 24 L -46 8 Z", CREAM, INK, 4.5),
            line("M -36 -4 L -24 -10 M -36 4 L -24 10", INK, 3.0),
            note(4, -4, 1.1), note(26, -18, 0.9), note(24, 20, 0.85),
            line("M -2 34 L -6 42 M 10 32 L 6 40 M 40 28 L 36 36", "#9fd3ff", 3.0)]


def sig_tiger() -> list[str]:  # Bounce Bounce Pounce: two little hops, a big one, and the claws of the pounce
    path = "M -46 22 Q -39 2 -32 22 Q -25 2 -18 22 Q -4 -40 10 16"
    out = [line(path, INK, 11.0), line(path, CREAM, 5.5)]
    for x in (-32, -18):
        out.append(ellipse(x, 25, 6, 2.5, GOLD, INK, 2.0))
    for i in range(3):
        out.append(group(22 + 10 * i, 6, [fill("M -6 -20 Q 10 0 2 20 Q -2 0 -6 -20 Z", CREAM, INK, 2.5)], 1.0, -20))
    return out


def sig_monkey() -> list[str]:  # Hair Clone: the monkey and its dashed-ink double, a hair curling between
    def figure(x: float) -> str:
        return ("M {0} -40 C {1} -40 {2} -32 {2} -22 C {2} -14 {3} -10 {4} -8 C {5} -4 {6} 10 {6} 34 "
                "L {7} 34 C {7} 10 {8} -4 {9} -8 C {10} -10 {11} -14 {11} -22 C {11} -32 {12} -40 {0} -40 Z").format(
                    x, x + 8, x + 12, x + 9, x + 8, x + 16, x + 17, x - 17, x - 16, x - 8, x - 9, x - 12, x - 8)
    def ears(x: float, colour: str, outline: str | None) -> list[str]:
        return [circle(x - 13, -24, 6, colour, outline, 3.0), circle(x + 13, -24, 6, colour, outline, 3.0)]
    double = (f'<path d="{figure(19)}" fill="{CREAM}" fill-opacity="0.35" stroke="{INK}" stroke-width="3.5" '
              'stroke-dasharray="6 5" stroke-linecap="round" stroke-linejoin="round"/>')
    return [*ears(19, CREAM, None), double,
            line("M -2 30 C 8 30 10 18 4 16", INK, 4.0),
            *ears(-17, CREAM, INK), fill(figure(-17), CREAM, INK, 4.5),
            line("M -6 -36 C 0 -50 12 -50 16 -42", GOLD, 3.5), curl(-17, 10, 5, GOLD, 2.5)]


def sig_crane() -> list[str]:  # Lotus Dance: a lotus opening in a swirl of the dance
    petal = "M 0 6 C -10 -6 -8 -26 0 -36 C 8 -26 10 -6 0 6 Z"
    out = [line("M -34 20 C -46 2 -38 -24 -16 -36", GOLD, 4.0),
           line("M 34 20 C 46 2 38 -24 16 -36", GOLD, 4.0),
           curl(-16, -36, 4, GOLD, 2.5), curl(16, -36, 4, GOLD, 2.5, True)]
    for rot in (-62, 62, -32, 32):
        out.append(group(0, 18, [fill(petal, SHADE, INK, 3.5)], 0.95, rot))
    out.append(group(0, 18, [fill(petal, CREAM, INK, 3.5)], 1.05, 0))
    out.append(fill("M -30 22 C -16 32 16 32 30 22 C 18 30 -18 30 -30 22 Z", CREAM, INK, 3.0))
    return out


def sig_kangaroo() -> list[str]:  # Pouch Punch: a big boxing glove punching into a pow-star
    star = "M 26 -40 L 31 -26 L 45 -30 L 37 -18 L 47 -8 L 32 -10 L 28 4 L 21 -8 L 6 -6 L 16 -18 L 8 -30 L 21 -26 Z"
    glove = ("M -6 -24 C 10 -30 24 -18 22 -2 C 20 14 6 22 -8 20 L -14 18 C -22 14 -24 4 -20 -4 "
             "C -26 -6 -28 -16 -20 -20 C -16 -22 -10 -22 -6 -24 Z")
    return [fill(star, GOLD, INK, 3.0),
            line("M -44 20 L -26 10 M -46 4 L -30 0", CREAM, 4.0),
            fill("M -30 34 L -20 14 L -6 22 L -16 40 Z", CREAM, INK, 4.0),
            fill(glove, RED, INK, 4.5),
            line("M -18 -8 C -12 -10 -8 -6 -8 0", INK, 3.0),
            ellipse(6, -14, 6, 3, CREAM, None, rot=-30)]


def sig_rabbit() -> list[str]:  # Power Chord: a jade guitar bursting from the earth, sound rings and a note
    jade = "#2fa36b"
    body = ("M -30 34 C -44 30 -46 12 -34 4 C -30 0 -30 -6 -24 -8 C -16 -10 -12 -4 -8 -8 "
            "C 0 -14 10 -6 6 6 C 4 14 10 18 4 26 C -4 36 -20 38 -30 34 Z")
    return [line("M 14 -4 A 22 22 0 0 1 14 30", CREAM, 5.0), line("M 26 -14 A 34 34 0 0 1 26 38", CREAM, 5.0),
            line("M 38 -22 A 46 46 0 0 1 38 42", GOLD, 4.0),
            line("M -14 4 L 22 -38", INK, 10.0), line("M -14 4 L 22 -38", "#b98a52", 5.0),
            fill("M 18 -40 L 28 -50 L 34 -44 L 24 -34 Z", INK, INK, 2.0),
            fill(body, jade, INK, 4.5), fill("M -26 22 C -30 14 -22 8 -16 12 C -12 18 -18 26 -26 22 Z", CREAM, None),
            line("M -24 16 L -10 2", INK, 3.0),
            fill("M -42 40 C -34 30 -14 28 0 36 C 10 40 20 38 26 42 Z", SHADE, INK, 3.5),
            line("M -2 -34 L -2 -16", INK, 3.5), ellipse(-7, -15, 6, 4.5, INK, None, rot=-20),
            line("M -2 -34 L 8 -30", INK, 3.5)]


def sig_mouse() -> list[str]:  # Cheesy Scurry: the running mouse over its cheese puddle
    return [fill("M -46 30 C -50 20 -30 16 -14 20 C 2 16 18 20 22 28 C 26 36 8 40 -6 38 "
                 "C -20 42 -42 40 -46 30 Z", GOLD, INK, 3.5),
            circle(-30, 28, 3.5, "#c9922a", None), circle(-8, 30, 4.5, "#c9922a", None), circle(10, 28, 3, "#c9922a", None),
            line("M -52 -14 L -26 -14 M -54 0 L -24 0", CREAM, 5.0),
            line("M -4 2 C -18 10 -24 18 -18 22", INK, 4.0),
            fill("M -8 0 C -8 -16 10 -22 26 -14 L 40 -2 L 26 8 C 10 14 -8 12 -8 0 Z"),
            circle(10, -18, 9), circle(10, -18, 4.5, SHADE, None),
            circle(40, -2, 3.5, INK, None), circle(24, -7, 2.8, INK, None)]


def sig_frog() -> list[str]:  # Ping-Pong Smash: the paddle smacks the ball back down the tongue's lane
    return [line("M -44 30 C -30 18 -22 18 -10 12", "#ff8fa3", 6.0),
            line("M 8 -6 L 30 34", INK, 12.0), line("M 8 -6 L 30 34", "#c79a5b", 6.0),
            circle(-2, -20, 22, "#d02a2e", INK, 4.5), circle(-8, -26, 6, CREAM, None),
            line("M 26 -24 C 32 -18 34 -12 32 -4 M 36 -30 C 44 -20 46 -8 42 2", CREAM, 3.5),
            circle(28, -36, 7, CREAM, INK, 3.0)]


def sig_duck() -> list[str]:  # Umbrella Glide: the open umbrella floating down, a hooked handle and drift lines
    canopy = ("M -44 -2 C -40 -30 -18 -44 0 -44 C 18 -44 40 -30 44 -2 "
              "C 36 -8 26 -8 22 -2 C 16 -8 6 -8 0 -2 C -6 -8 -16 -8 -22 -2 C -26 -8 -36 -8 -44 -2 Z")
    return [line("M -34 16 L -34 30 M -22 22 L -22 38 M 34 16 L 34 30", CREAM, 4.0),
            line("M 0 -44 L 0 28 C 0 38 -12 38 -12 30", INK, 8.0),
            line("M 0 -44 L 0 28 C 0 38 -12 38 -12 30", "#8e6a3a", 4.0),
            fill(canopy, "#d8588a", INK, 4.5),
            line("M 0 -44 L -22 -2 M 0 -44 L 22 -2", "#fbe7ee", 2.5),
            circle(0, -46, 3.5, GOLD, INK, 2.0)]


def sig_unicorn() -> list[str]:  # Horn Beam: a spiral horn firing a rainbow beam, sparkles off it
    bands = "".join(line(f"M -8 {-10 + 4 * i} L 52 {-10 + 4 * i}", c, 4.5) for i, c in enumerate(RAINBOW))
    return [line("M -8 -12 L 52 -12 L 52 12 L -8 12 Z", INK, 3.0), bands,
            fill("M -50 14 L -4 0 L -50 -14 Z", GOLD, INK, 4.0),
            line("M -40 -10 L -40 10 M -28 -7 L -28 7 M -16 -4 L -16 4", INK, 2.5),
            fill("M 30 -34 L 33 -27 L 40 -24 L 33 -21 L 30 -14 L 27 -21 L 20 -24 L 27 -27 Z", CREAM, INK, 2.0),
            fill("M 12 22 L 14 27 L 19 29 L 14 31 L 12 36 L 10 31 L 5 29 L 10 27 Z", CREAM, INK, 2.0)]


SIGNATURES = {
    "panda": sig_panda, "bear": sig_bear, "rhino": sig_rhino, "elephant": sig_elephant,
    "tiger": sig_tiger, "monkey": sig_monkey, "crane": sig_crane, "kangaroo": sig_kangaroo,
    "rabbit": sig_rabbit, "mouse": sig_mouse, "frog": sig_frog, "duck": sig_duck,
    "unicorn": sig_unicorn,
}


def sig_svg(animal: str) -> str:
    colour, dark = COLOURS[animal]
    knots = "".join(curl(50 * cx, 50 * cy, 4.5, CREAM, 2.2, cx * cy > 0)
                    for cx, cy in ((0.707, 0.707), (-0.707, 0.707), (0.707, -0.707), (-0.707, -0.707)))
    frame = (circle(0, 0, 63, GOLD, None) + circle(0, 0, 58, dark, None) + circle(0, 0, 55, colour, None)
             + f'<circle cx="0" cy="0" r="50" fill="none" stroke="{CREAM}" stroke-opacity="0.7" stroke-width="2"/>'
             + knots)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
            f'<g transform="translate(64 64)">{frame}{"".join(SIGNATURES[animal]())}</g></svg>\n')


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SIG_OUT, exist_ok=True)
    for animal in ANIMALS:
        with open(os.path.join(OUT, f"{animal}.svg"), "w") as f:
            f.write(svg(animal))
        with open(os.path.join(SIG_OUT, f"{animal}.svg"), "w") as f:
            f.write(sig_svg(animal))
    print(f"wrote {len(ANIMALS)} spirits and {len(SIGNATURES)} signature badges under assets/icons/")


if __name__ == "__main__":
    main()
