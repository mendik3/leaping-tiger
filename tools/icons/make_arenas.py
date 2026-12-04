#!/usr/bin/env python3
"""Writes the Arena picker's logos: one round emblem per Arena to
assets/icons/arenas/<id>.svg, plus random.svg for the Room's "Random" choice.

The look matches the fighter spirits (tools/icons/make_spirits.py): a lacquer
and gold medallion, the Arena's own vivid colour as a brushed wash inside it,
and the Arena's motif cut from cream paper and edged in ink. The lower right
stays clear: the picker stamps the Arena's red seal character there at run
time (Godot's SVG renderer draws no text). The ink flecks are seeded, so a
rerun writes the same files. Run from the repo root:

    python3 tools/icons/make_arenas.py
"""
from __future__ import annotations

import math
import os
import random

CREAM = "#fff6e2"
SHADE = "#f1d9ab"
GOLD = "#f2bf3c"
INK = "#1e1a16"
LACQUER = "#a3271f"
LACQUER_DARK = "#6e1712"

# Each Arena's colour: (wash, its darker ink, its pale highlight).
COLOURS = {
    "random": ("#f5b800", "#9c6d00", "#ffe27a"),         # saffron
    "dojo": ("#c8662a", "#7a3410", "#f2a764"),           # cedar
    "zen_garden": ("#3f9f73", "#1d5e40", "#8fd8b0"),     # moss jade
    "frozen_pond": ("#2fa6e8", "#145f94", "#bfeaff"),    # glacier
    "bamboo_grove": ("#5cb83a", "#2b6b18", "#b8ea8a"),   # young bamboo
    "tea_house_roof": ("#ef7f3a", "#9c3f12", "#ffc48a"),  # sunset
    "hot_spring": ("#e85d8c", "#9a2550", "#ffb0cb"),     # plum blossom dusk
    "volcano_rim": ("#e0301e", "#7d1208", "#ff9a3c"),    # magma
    "lantern_raft": ("#3a49b8", "#1b2366", "#8f9cf0"),   # lantern night
}

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icons", "arenas")


# --- Drawing helpers ------------------------------------------------------

def fill(d: str, colour: str = CREAM, outline: str | None = INK, w: float = 4.0) -> str:
    stroke = f' stroke="{outline}" stroke-width="{w}" stroke-linejoin="round"' if outline else ""
    return f'<path d="{d}" fill="{colour}"{stroke}/>'


def line(d: str, colour: str = INK, w: float = 4.0, opacity: float = 1.0) -> str:
    op = f' stroke-opacity="{opacity}"' if opacity < 1.0 else ""
    return (f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w}" '
            f'stroke-linecap="round" stroke-linejoin="round"{op}/>')


def circle(x: float, y: float, r: float, colour: str = CREAM, outline: str | None = INK, w: float = 4.0,
           opacity: float = 1.0) -> str:
    stroke = f' stroke="{outline}" stroke-width="{w}"' if outline else ""
    op = f' fill-opacity="{opacity}"' if opacity < 1.0 else ""
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{colour}"{stroke}{op}/>'


def ellipse(x: float, y: float, rx: float, ry: float, colour: str = CREAM, outline: str | None = INK,
            w: float = 4.0, opacity: float = 1.0) -> str:
    stroke = f' stroke="{outline}" stroke-width="{w}"' if outline else ""
    op = f' fill-opacity="{opacity}"' if opacity < 1.0 else ""
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{colour}"{stroke}{op}/>'


def group(tx: float, ty: float, parts: list[str], s: float = 1.0, rot: float = 0.0) -> str:
    return f'<g transform="translate({tx} {ty}) rotate({rot}) scale({s})">{"".join(parts)}</g>'


def curl(x: float, y: float, r: float, colour: str = INK, w: float = 3.0, flip: bool = False) -> str:
    """A small cloud curl: shrinking half-turns into the centre."""
    sweep = 1 if flip else 0
    d = f"M {x + r:.1f} {y:.1f} A {r:.1f} {r:.1f} 0 0 {sweep} {x - r:.1f} {y:.1f} "
    d += f"A {r * 0.7:.1f} {r * 0.7:.1f} 0 0 {sweep} {x + r * 0.4:.1f} {y:.1f}"
    return line(d, colour, w)


def flecks(rng: random.Random, colour: str, n: int, r0: float, r1: float, size: float) -> str:
    """Loose ink flecks scattered in a ring, like a brush flicked over paper."""
    out = []
    for _ in range(n):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(r0, r1)
        out.append(circle(math.cos(a) * rr, math.sin(a) * rr, rng.uniform(size * 0.4, size), colour, None))
    return "".join(out)


# --- The medallion ---------------------------------------------------------

def medallion(arena: str, motif: list[str]) -> str:
    """The frame every logo shares: a lacquer rim with gold trim and eight
    cream studs, and inside it the Arena's colour as a radial wash with a few
    ink flecks, the motif clipped to the disc."""
    colour, dark, pale = COLOURS[arena]
    rng = random.Random(arena)
    studs = "".join(circle(math.cos(a) * 117, math.sin(a) * 117, 3.2, CREAM, None)
                    for a in (math.tau * i / 8 + math.tau / 16 for i in range(8)))
    defs = (f'<defs><radialGradient id="wash" cx="0.42" cy="0.36" r="0.7">'
            f'<stop offset="0" stop-color="{pale}"/><stop offset="0.55" stop-color="{colour}"/>'
            f'<stop offset="1" stop-color="{dark}"/></radialGradient>'
            f'<clipPath id="disc"><circle cx="0" cy="0" r="106"/></clipPath></defs>')
    inner = (f'<circle cx="0" cy="0" r="106" fill="url(#wash)"/>'
             + flecks(rng, dark, 14, 70, 104, 5.0)
             + flecks(rng, pale, 8, 30, 96, 3.0)
             + "".join(motif))
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">'
            f'{defs}<g transform="translate(128 128)">'
            + circle(0, 0, 126, INK, None)
            + circle(0, 0, 122, LACQUER, None)
            + f'<circle cx="0" cy="0" r="117" fill="none" stroke="{LACQUER_DARK}" stroke-width="5"/>'
            + studs
            + circle(0, 0, 111, GOLD, INK, 3.0)
            + f'<g clip-path="url(#disc)">{inner}</g>'
            + f'<circle cx="0" cy="0" r="106" fill="none" stroke="{INK}" stroke-width="3.5"/>'
            + '</g></svg>\n')


# --- The motifs ------------------------------------------------------------
# Each motif draws in a centred frame of about +-100. Keep the lower right
# (x > 40, y > 40) quiet: the seal goes there.

def motif_dojo() -> list[str]:
    """The dojo floor: tatami mats laid in a pinwheel round a half mat, under
    a big ink enso, the brush circle of the training hall."""
    straw, edge, weave = "#e6d69a", "#2f5d3a", "#b9a660"
    mats = []
    # Four 120 x 60 mats in a pinwheel round a 60 x 60 half mat, filling the disc.
    for x, y, w, h in ((-90, -90, 120, 60), (30, -90, 60, 120), (-30, 30, 120, 60), (-90, -30, 60, 120)):
        mats.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{straw}" stroke="{INK}" '
                    f'stroke-width="4"/>')
        # The dark cloth edging along the long sides, and the weave between.
        if w > h:
            mats.append(f'<rect x="{x}" y="{y}" width="{w}" height="8" fill="{edge}"/>')
            mats.append(f'<rect x="{x}" y="{y + h - 8}" width="{w}" height="8" fill="{edge}"/>')
            for k in range(1, 12):
                mats.append(line(f"M {x + k * w / 12} {y + 12} L {x + k * w / 12} {y + h - 12}", weave, 1.8))
        else:
            mats.append(f'<rect x="{x}" y="{y}" width="8" height="{h}" fill="{edge}"/>')
            mats.append(f'<rect x="{x + w - 8}" y="{y}" width="8" height="{h}" fill="{edge}"/>')
            for k in range(1, 12):
                mats.append(line(f"M {x + 12} {y + k * h / 12} L {x + w - 12} {y + k * h / 12}", weave, 1.8))
    mats.append(f'<rect x="-30" y="-30" width="60" height="60" fill="{SHADE}" stroke="{INK}" stroke-width="4"/>')
    enso = ("M 50 -36 C 66 0 50 50 4 58 C -40 66 -66 30 -60 -6 C -54 -42 -18 -64 20 -58 "
            "C 36 -54 46 -46 52 -38")
    return [f'<g transform="rotate(12)">{"".join(mats)}</g>',
            circle(0, 0, 66, CREAM, None, 0, 0.35),
            line(enso, CREAM, 18.0, 0.7), line(enso, INK, 11.0), line(enso, "#3a332c", 5.0),
            circle(54, -40, 6, INK, None), circle(63, -52, 2.5, INK, None)]


def motif_zen_garden() -> list[str]:
    """Raked sand: straight rake lines that ripple round a mossy rock."""
    sand, groove = "#f3e2b4", "#c9a66b"
    rx, ry = -14.0, -8.0
    parts = [f'<rect x="-110" y="-110" width="220" height="220" fill="{sand}"/>']
    # Straight furrows that bend round the rock's ripples.
    for k in range(-5, 7):
        y = k * 17.0
        if abs(y - ry) < 64:
            continue
        parts.append(line(f"M -110 {y} L 110 {y}", groove, 3.2))
    for i, rr in enumerate((40, 52, 64)):
        parts.append(ellipse(rx, ry, rr * 1.25, rr, "none", groove, 3.2))
        if i == 2:
            # The furrows join the outer ripple on both sides.
            for y in (ry - 51, ry + 51):
                parts.append(line(f"M -110 {y} L {rx - 72} {y} M {rx + 72} {y} L 110 {y}", groove, 3.2))
    rock = ("M -54 4 C -56 -18 -40 -34 -22 -36 C -4 -40 14 -30 22 -16 C 30 -4 28 12 18 18 "
            "C 2 26 -36 24 -50 16 C -54 12 -54 8 -54 4 Z")
    moss = "M -46 -10 C -40 -28 -20 -38 -4 -34 C 10 -30 18 -22 20 -14 C 4 -20 -24 -18 -46 -10 Z"
    pebble = "M 34 -64 C 40 -74 58 -74 62 -64 C 64 -56 52 -52 44 -54 C 38 -56 32 -58 34 -64 Z"
    return parts + [
        ellipse(rx - 2, 16, 52, 10, INK, None, 0, 0.18),
        fill(rock, "#6f6a63", INK, 4.0),
        line("M -36 -4 C -26 -12 -12 -10 -4 -2 M -20 10 C -12 6 0 8 8 12", "#4a4540", 3.0),
        fill(moss, "#4fa86a", INK, 3.0),
        circle(-30, -26, 3.0, "#8fd8b0", None), circle(-8, -30, 2.5, "#8fd8b0", None),
        fill(pebble, "#8a837a", INK, 3.0),
        ellipse(48, -56, 30, 22, "none", groove, 3.0),
        # A cherry petal or two drifting over the sand.
        fill("M -70 56 C -76 46 -64 40 -60 50 C -56 40 -44 46 -50 56 C -56 64 -64 64 -70 56 Z", "#f4a6b8", INK, 2.5),
        fill("M 64 -16 C 60 -24 70 -28 72 -20 C 76 -28 86 -22 80 -16 C 76 -10 68 -10 64 -16 Z", "#f4a6b8", INK, 2.0),
    ]


def motif_frozen_pond() -> list[str]:
    """A disc of ice with a branching crack and a big six-armed snowflake."""
    parts = [ellipse(0, 18, 92, 62, "#dff6ff", INK, 4.0),
             ellipse(0, 18, 80, 52, "#a8e2fb", None),
             fill("M -60 6 C -40 -14 0 -18 30 -8 C 10 -6 -30 0 -60 6 Z", CREAM, None),
             fill("M 20 52 C 40 48 58 40 66 28 C 64 44 46 56 20 52 Z", CREAM, None)]
    crack = ("M -70 30 L -40 22 L -22 38 L 4 26 L 20 44 L 44 30 L 70 36 "
             "M -22 38 L -26 58 M 4 26 L 0 2 L 14 -12 M 44 30 L 52 10")
    parts += [line(crack, CREAM, 7.0), line(crack, "#145f94", 3.0)]
    # The snowflake, cream paper edged in ink, above the pond.
    arm = [line("M 0 0 L 0 -46", INK, 11.0), line("M 0 0 L 0 -46", CREAM, 5.0),
           line("M 0 -22 L -12 -34 M 0 -22 L 12 -34 M 0 -36 L -8 -44 M 0 -36 L 8 -44", INK, 8.0),
           line("M 0 -22 L -12 -34 M 0 -22 L 12 -34 M 0 -36 L -8 -44 M 0 -36 L 8 -44", CREAM, 3.0)]
    flake = [group(0, 0, arm, 1.0, a) for a in range(0, 360, 60)]
    flake += [circle(0, 0, 9, CREAM, INK, 3.5), circle(0, 0, 3.5, "#2fa6e8", None)]
    stars = [circle(-62, -52, 4, CREAM, None), circle(66, -40, 3, CREAM, None), circle(-78, -14, 2.5, CREAM, None)]
    return parts + [group(-4, -40, flake, 0.9, 8)] + stars


def bamboo(x: float, top: float, bottom: float, w: float, lean: float, colour: str, node: str) -> str:
    """One bamboo stalk from top to bottom, leaning by `lean` degrees, with
    ink-edged joints every 38 units."""
    parts = [f'<rect x="{-w / 2}" y="{top}" width="{w}" height="{bottom - top}" rx="{w * 0.3}" '
             f'fill="{colour}" stroke="{INK}" stroke-width="4"/>',
             f'<rect x="{-w / 2 + 3}" y="{top + 4}" width="{w * 0.22}" height="{bottom - top - 8}" '
             f'fill="#ffffff" fill-opacity="0.35"/>']
    y = top + 30
    while y < bottom - 8:
        parts.append(line(f"M {-w / 2 - 2} {y} Q 0 {y + 5} {w / 2 + 2} {y}", INK, 4.5))
        parts.append(line(f"M {-w / 2 + 2} {y + 4} Q 0 {y + 8} {w / 2 - 2} {y + 4}", node, 2.5))
        y += 38
    return group(x, 0, parts, 1.0, lean)


def leaf(x: float, y: float, rot: float, s: float = 1.0, colour: str = INK) -> str:
    return group(x, y, [fill("M 0 0 C 10 -8 30 -10 46 -2 C 30 6 10 6 0 0 Z", colour, None)], s, rot)


def motif_bamboo_grove() -> list[str]:
    """Three bamboo stalks of different greens, with brushed ink leaves and a
    pale moon behind."""
    return [
        circle(36, -46, 30, "#fff1c4", None, 0, 0.85),
        bamboo(-58, -120, 120, 18, -4, "#7bb84a", "#cfe9a0"),
        bamboo(30, -120, 120, 20, 5, "#9ad35c", "#e2f5bc"),
        bamboo(-12, -120, 120, 28, 1, "#c8e88a", "#f2fbd8"),
        leaf(-6, -46, -150, 1.2), leaf(-6, -46, -120, 1.0), leaf(-50, -16, 20, 1.1),
        leaf(-50, -16, 50, 0.9), leaf(30, -70, -30, 1.0), leaf(30, -70, -60, 0.8),
        leaf(-12, 30, 160, 1.0, "#1d4a12"), leaf(-60, 62, -20, 0.9, "#1d4a12"),
    ]


def motif_tea_house_roof() -> list[str]:
    """A curved tile roof with upturned eaves and a gold ridge, a teapot on a
    tray in front, steam curling up."""
    slate, slate_dark = "#3e4a6b", "#283149"
    roof = ("M -98 -6 C -80 -10 -66 -16 -54 -34 L -30 -64 L 30 -64 L 54 -34 C 66 -16 80 -10 98 -6 "
            "C 84 4 62 2 44 -6 L -44 -6 C -62 2 -84 4 -98 -6 Z")
    parts = [fill(roof, slate, INK, 4.5)]
    for k in range(-5, 6):
        x = k * 10.0
        parts.append(line(f"M {x * 0.62} -60 L {x * 1.05} -10", slate_dark, 3.5))
    parts += [
        fill("M -36 -70 L 36 -70 L 40 -62 L -40 -62 Z", GOLD, INK, 3.0),
        fill("M -40 -70 C -46 -82 -56 -84 -60 -78 C -52 -78 -48 -74 -46 -66 Z", GOLD, INK, 2.5),
        fill("M 40 -70 C 46 -82 56 -84 60 -78 C 52 -78 48 -74 46 -66 Z", GOLD, INK, 2.5),
        line("M -96 -6 C -84 0 -62 2 -44 -6 L 44 -6 C 62 2 84 0 96 -6", GOLD, 3.0),
        # Lacquer pillars and a hanging lantern under the eaves.
        f'<rect x="-46" y="-6" width="10" height="36" fill="{LACQUER}" stroke="{INK}" stroke-width="3"/>',
        f'<rect x="36" y="-6" width="10" height="36" fill="{LACQUER}" stroke="{INK}" stroke-width="3"/>',
        line("M -66 -4 L -66 8", INK, 2.5),
        ellipse(-66, 16, 7, 9, LACQUER, INK, 2.5),
    ]
    # The teapot in front, jade glaze with a cream lid.
    pot = [
        ellipse(0, 0, 60, 8, INK, None, 0, 0.22),
        fill("M -40 -24 C -46 -4 -30 10 0 10 C 30 10 46 -4 40 -24 C 30 -40 -30 -40 -40 -24 Z", "#3f9f73", INK, 4.0),
        fill("M -32 -22 C -20 -30 -8 -32 0 -32 C -16 -28 -26 -20 -30 -10 Z", "#8fd8b0", None),
        fill("M 38 -20 C 52 -22 58 -34 66 -42 C 66 -30 60 -12 40 -6 Z", "#3f9f73", INK, 3.5),
        line("M -40 -18 C -60 -24 -60 0 -40 -4", INK, 5.0),
        ellipse(0, -36, 22, 6, CREAM, INK, 3.0),
        circle(0, -44, 5, GOLD, INK, 2.5),
        line("M -22 -14 C -10 -8 10 -8 22 -14", GOLD, 3.0),
    ]
    steam = [line("M -6 -54 C -14 -64 4 -70 -4 -82", CREAM, 4.0, 0.9)]
    return parts + [group(-6, 72, pot + steam, 0.82)]


def motif_hot_spring() -> list[str]:
    """A round pool among rocks, steam rising in three curls, a plum branch."""
    parts = [
        ellipse(0, 46, 100, 50, "#6f6a63", INK, 4.0),
        ellipse(0, 42, 84, 38, "#33c6c0", INK, 3.5),
        ellipse(-8, 36, 56, 20, "#9df0e6", None, 0, 0.75),
        line("M -50 50 C -30 44 -10 56 10 50 M 6 62 C 24 56 40 66 58 58", CREAM, 3.0, 0.9),
        ellipse(-78, 28, 22, 14, "#8a837a", INK, 3.5), ellipse(72, 22, 20, 12, "#8a837a", INK, 3.5),
        ellipse(-40, 84, 26, 12, "#8a837a", INK, 3.5),
    ]
    # Three steam wisps, cream ribbons with ink edges, curling at the tips.
    for x, s in ((-34, 1.0), (4, 1.2), (40, 0.95)):
        d = f"M {x} 22 C {x - 18} 4 {x + 18} -12 {x} -30 C {x - 14} -44 {x + 8} -58 {x - 2} -66"
        parts.append(line(d, CREAM, 18.0 * s, 0.35))
        parts.append(line(d, CREAM, 6.0 * s))
        parts.append(curl(x - 2, -72, 8 * s, CREAM, 4.5))
    # A plum branch reaching in from the upper left.
    parts.append(line("M -110 -60 C -84 -64 -66 -74 -50 -92 M -78 -66 C -76 -80 -70 -88 -62 -96", INK, 5.0))
    for bx, by in ((-56, -86), (-84, -64), (-70, -92)):
        parts += [circle(bx + math.cos(a) * 5, by + math.sin(a) * 5, 5, "#ffd0de", INK, 1.5)
                  for a in (math.tau * i / 5 for i in range(5))]
        parts.append(circle(bx, by, 3, GOLD, None))
    return parts


def motif_volcano_rim() -> list[str]:
    """A black peak spilling lava, a gold fire plume and glowing embers."""
    peak = "M -110 90 L -40 -26 C -30 -34 -22 -30 -16 -24 L 16 -24 C 24 -32 34 -32 40 -24 L 110 90 Z"
    lava = ("M -16 -24 C -12 -10 -20 6 -30 20 C -40 36 -34 56 -46 90 L -30 90 C -24 60 -14 40 -8 22 "
            "C -2 6 4 -6 2 -24 Z M 10 -24 C 16 0 28 14 30 36 C 32 56 44 70 50 90 L 62 90 "
            "C 52 64 46 40 40 20 C 34 2 24 -10 16 -24 Z")
    plume = ("M -24 -26 C -40 -50 -26 -70 -12 -66 C -16 -84 4 -98 16 -84 C 24 -100 50 -90 40 -66 "
             "C 56 -62 52 -36 30 -28 Z")
    return [
        circle(0, -60, 70, "#ffcf5a", None, 0, 0.35),
        fill(peak, "#2a2420", INK, 4.0),
        line("M -70 40 L -50 20 M 70 40 L 54 24 M -88 76 L -70 58", "#4a4038", 3.0),
        fill(lava, "#ff8a1c", INK, 3.0),
        line("M -12 -14 C -16 4 -24 18 -34 34 M 22 -8 C 30 10 36 30 42 50", "#ffe27a", 3.0),
        fill(plume, GOLD, INK, 3.5),
        fill("M -10 -32 C -18 -48 -6 -58 4 -52 C 8 -66 26 -64 26 -50 C 36 -48 34 -36 22 -32 Z", "#ff8a1c", None),
        fill("M 0 -36 C -2 -44 6 -48 10 -42 C 14 -48 20 -44 18 -36 Z", CREAM, None),
        circle(-48, -64, 5, "#ffe27a", INK, 2.0), circle(58, -76, 4, "#ffe27a", INK, 2.0),
        circle(-30, -90, 3.5, "#ff8a1c", INK, 2.0), circle(70, -46, 3, "#ff8a1c", INK, 2.0),
    ]


def motif_lantern_raft() -> list[str]:
    """A bamboo raft on night water, a red paper lantern glowing on its pole,
    its light on the ripples and a gold moon."""
    parts = [
        circle(-56, -58, 22, "#ffe9a8", None), circle(-48, -64, 20, "#3a49b8", None, 0, 0.0),
        f'<rect x="-110" y="34" width="220" height="80" fill="#1b2366" fill-opacity="0.7"/>',
        line("M -96 50 C -80 44 -64 56 -48 50 M 40 60 C 56 54 72 66 90 58 M -60 80 C -44 74 -28 86 -12 80", "#8f9cf0", 3.0),
        ellipse(22, 64, 30, 6, "#ffcf5a", None, 0, 0.55),
        ellipse(22, 80, 18, 4, "#ffcf5a", None, 0, 0.4),
    ]
    logs = []
    for k in range(6):
        y = 30 + k * 0.0
        x = -70 + k * 24
        logs.append(f'<rect x="{x}" y="20" width="22" height="22" rx="10" fill="#b8874a" stroke="{INK}" stroke-width="3.5"/>')
        logs.append(circle(x + 11, 31, 5, "#e6c08a", INK, 2.0))
    parts += [ellipse(4, 44, 84, 8, INK, None, 0, 0.3)] + logs
    parts += [line("M -60 30 L 76 30", INK, 3.0, 0.6),
              line("M 22 22 L 22 -40 L 0 -56", INK, 6.0),
              line("M 22 22 L 22 -40 L 0 -56", "#b8874a", 2.5)]
    # The lantern: a glowing halo, then the ribbed lacquer paper body.
    lantern = [
        circle(0, 0, 44, "#ffcf5a", None, 0, 0.28), circle(0, 0, 30, "#ffe27a", None, 0, 0.3),
        line("M 0 -42 L 0 -30", INK, 3.0),
        f'<rect x="-10" y="-32" width="20" height="7" rx="2" fill="{GOLD}" stroke="{INK}" stroke-width="2.5"/>',
        ellipse(0, 0, 24, 26, "#e0301e", INK, 4.0),
        ellipse(-6, -4, 9, 16, "#ff8a5c", None, 0, 0.8),
        line("M -12 -22 C -20 -8 -20 8 -12 22 M 12 -22 C 20 -8 20 8 12 22 M 0 -26 L 0 26", LACQUER_DARK, 2.5),
        f'<rect x="-10" y="25" width="20" height="7" rx="2" fill="{GOLD}" stroke="{INK}" stroke-width="2.5"/>',
        line("M -4 32 L -6 46 M 0 32 L 0 48 M 4 32 L 6 46", GOLD, 2.5),
    ]
    stars = [circle(60, -70, 3, CREAM, None), circle(80, -30, 2.5, CREAM, None), circle(-84, -18, 2.5, CREAM, None),
             circle(34, -92, 2, CREAM, None)]
    return parts + [group(0, -26, lantern)] + stars


def motif_random() -> list[str]:
    """A swirl of every Arena's colour, like a spun wheel, with a cream die
    tumbling over it."""
    ids = [a for a in COLOURS if a != "random"]
    parts = []
    n = len(ids)
    for i, arena in enumerate(ids):
        a0 = math.tau * i / n
        a1 = math.tau * (i + 1) / n
        r = 100.0
        # Curved wedges: each edge bends like a pinwheel blade.
        p0 = (math.cos(a0) * r, math.sin(a0) * r)
        p1 = (math.cos(a1) * r, math.sin(a1) * r)
        mid0 = (math.cos(a0 + 0.6) * r * 0.5, math.sin(a0 + 0.6) * r * 0.5)
        mid1 = (math.cos(a1 + 0.6) * r * 0.5, math.sin(a1 + 0.6) * r * 0.5)
        d = (f"M 0 0 Q {mid0[0]:.1f} {mid0[1]:.1f} {p0[0]:.1f} {p0[1]:.1f} "
             f"A {r} {r} 0 0 1 {p1[0]:.1f} {p1[1]:.1f} Q {mid1[0]:.1f} {mid1[1]:.1f} 0 0 Z")
        parts.append(fill(d, COLOURS[arena][0], INK, 3.0))
    parts.append(circle(0, 0, 100, "none", GOLD, 4.0))
    # The die, seen corner-on: three faces with ink pips.
    top = "M 0 -58 L 50 -32 L 0 -6 L -50 -32 Z"
    left = "M -50 -32 L 0 -6 L 0 52 L -50 26 Z"
    right = "M 50 -32 L 0 -6 L 0 52 L 50 26 Z"
    die = [ellipse(4, 58, 54, 10, INK, None, 0, 0.35),
           fill(left, SHADE, INK, 4.5), fill(right, "#e9c98c", INK, 4.5), fill(top, CREAM, INK, 4.5),
           # One pip on top, in lacquer red as on a real die.
           ellipse(0, -32, 9, 5, LACQUER, None)]
    for px, py in ((-36, -6), (-25, 9), (-14, 24)):           # three on the left face
        die.append(ellipse(px, py, 4.5, 5.5, INK, None))
    for px, py in ((14, 0), (36, -11), (14, 30), (36, 19), (25, 14)):  # five on the right
        die.append(ellipse(px, py, 4.5, 5.5, INK, None))
    return parts + [group(-4, 4, die, 1.0, -8),
                    curl(-70, -58, 10, CREAM, 3.5), curl(70, -60, 8, CREAM, 3.5, True)]


MOTIFS = {
    "random": motif_random,
    "dojo": motif_dojo,
    "zen_garden": motif_zen_garden,
    "frozen_pond": motif_frozen_pond,
    "bamboo_grove": motif_bamboo_grove,
    "tea_house_roof": motif_tea_house_roof,
    "hot_spring": motif_hot_spring,
    "volcano_rim": motif_volcano_rim,
    "lantern_raft": motif_lantern_raft,
}


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for arena, motif in MOTIFS.items():
        with open(os.path.join(OUT, f"{arena}.svg"), "w") as f:
            f.write(medallion(arena, motif()))
    print(f"wrote {len(MOTIFS)} Arena logos to assets/icons/arenas/")


if __name__ == "__main__":
    main()
