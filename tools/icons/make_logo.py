#!/usr/bin/env python3
"""Writes the game's logo, in the same sumi-e paper-cut spirit as the fighter
emblems (tools/icons/make_spirits.py):

- assets/icons/logo.svg: the full logo for the main menu. An ink tiger with
  amber stripes leaps across a vermilion sun, bursting out through a dry-brush
  ink ring (an enso) that shatters where its claws break through. Under it the
  title LEAPING TIGER in bold, slanted brush capitals, and beside the sun a
  tall red seal reading 跃虎 ("leaping tiger").
- assets/icons/logo_emblem.svg: the square emblem alone (sun, ring, tiger and
  seal), for the app and window icon.

Nothing comes from a font: every letter and both seal characters are drawn as
brush strokes here, so the files look the same on every machine. Randomness
is seeded, so a rerun writes the same files. Run from the repo root:

    python3 tools/icons/make_logo.py
"""
from __future__ import annotations

import math
import os
import random

INK = "#1e1a16"
CREAM = "#fff6e2"
GOLD = "#f2bf3c"
AMBER = "#f08a24"      # the tiger's stripes
SUN = "#e0391f"        # vermilion
SUN_HOT = "#ff7a3a"
SUN_DEEP = "#a81d14"
LACQUER = "#a3271f"
LACQUER_DARK = "#6e1712"

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icons")

Pt = tuple[float, float]


# --- Geometry --------------------------------------------------------------

def catmull(pts: list[Pt], steps: int = 10) -> list[Pt]:
    """An open Catmull-Rom curve through pts, sampled `steps` times a span."""
    if len(pts) < 3:
        a, b = pts[0], pts[-1]
        return [(a[0] + (b[0] - a[0]) * i / (steps * 2), a[1] + (b[1] - a[1]) * i / (steps * 2))
                for i in range(steps * 2 + 1)]
    ext = [pts[0]] + pts + [pts[-1]]
    out: list[Pt] = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1)))
    out.append(pts[-1])
    return out


def smooth(pts: list[tuple], closed: bool = True) -> str:
    """A smooth closed outline through pts. A point given as (x, y, True) is
    a sharp corner (a claw tip, a mouth corner)."""
    n = len(pts)
    d = f"M {pts[0][0]:.1f} {pts[0][1]:.1f} "
    for i in range(n if closed else n - 1):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        sharp1 = len(p1) > 2 and p1[2]
        sharp2 = len(p2) > 2 and p2[2]
        c1 = p1[:2] if sharp1 else (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = p2[:2] if sharp2 else (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f"C {c1[0]:.1f} {c1[1]:.1f} {c2[0]:.1f} {c2[1]:.1f} {p2[0]:.1f} {p2[1]:.1f} "
    return d + ("Z" if closed else "")


def poly(pts: list[Pt]) -> str:
    return "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in pts) + " Z"


def _normals(c: list[Pt]) -> list[Pt]:
    out = []
    for i in range(len(c)):
        a = c[max(i - 1, 0)]
        b = c[min(i + 1, len(c) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy) or 1.0
        out.append((-dy / ln, dx / ln))
    return out


def brush(pts: list[Pt], w0: float, w1: float, press: float = 1.18, rng: random.Random | None = None,
          curve: list[Pt] | None = None, hold: float = 0.0, nib: float = 0.0) -> str:
    """One brush stroke along pts: it lands with a little press (a fat start),
    runs at w0 and lifts off toward w1, with round ends. With hold it keeps
    w0 for that share of its length before lifting; with nib the landing
    bulges up and to the left, where a slanted brush tip first touches."""
    c = curve if curve is not None else catmull(pts)
    lens = [0.0]
    for i in range(1, len(c)):
        lens.append(lens[-1] + math.hypot(c[i][0] - c[i - 1][0], c[i][1] - c[i - 1][1]))
    total = lens[-1] or 1.0
    phase = rng.uniform(0, math.tau) if rng else 0.0
    wob = 0.06 if rng else 0.0
    nrm = _normals(c)
    left, right, widths = [], [], []
    for p, n, ln in zip(c, nrm, lens):
        t = ln / total
        lift = max(0.0, (t - hold) / (1.0 - hold)) ** 1.6 if hold > 0.0 else t
        w = (w0 + (w1 - w0) * lift) * (1.0 + (press - 1.0) * math.exp(-(t / 0.1) ** 2))
        w *= 1.0 + wob * math.sin(t * 9.0 + phase)
        h = w * 0.5
        widths.append(h)
        left.append((p[0] + n[0] * h, p[1] + n[1] * h))
        right.append((p[0] - n[0] * h, p[1] - n[1] * h))
    out = left[:]
    # End cap: half a turn from the left edge to the right one.
    out += _cap(c[-1], nrm[-1], widths[-1], 1.0)
    out += right[::-1]
    start = _cap(c[0], nrm[0], widths[0], -1.0)
    if nib > 0.0:
        h0 = widths[0]
        pushed = []
        for x, y in start:
            ux, uy = (x - c[0][0]) / h0, (y - c[0][1]) / h0
            k = max(0.0, -0.707 * ux - 0.707 * uy) * nib * h0
            pushed.append((x - 0.707 * k, y - 0.707 * k))
        start = pushed
    out += start
    return poly(out)


def _cap(p: Pt, n: Pt, h: float, ahead: float) -> list[Pt]:
    """Points of a round cap at p, from the +n side to the -n side, bulging
    forward (ahead=1) or back (ahead=-1) along the stroke."""
    fx, fy = n[1] * ahead, -n[0] * ahead  # forward (or back) along the stroke
    sx, sy = n[0] * ahead, n[1] * ahead   # the side the cap starts from
    out = []
    for k in range(1, 8):
        a = math.pi * k / 8
        ca, sa = math.cos(a), math.sin(a)
        out.append((p[0] + (sx * ca + fx * sa) * h, p[1] + (sy * ca + fy * sa) * h))
    return out


def path(d: str, colour: str, extra: str = "") -> str:
    return f'<path d="{d}" fill="{colour}"{extra}/>'


def group(parts: list[str] | str, tx: float = 0.0, ty: float = 0.0, rot: float = 0.0, s: float = 1.0,
          extra: str = "") -> str:
    body = parts if isinstance(parts, str) else "".join(parts)
    return f'<g transform="translate({tx:.1f} {ty:.1f}) rotate({rot:.1f}) scale({s})"{extra}>{body}</g>'


# --- The sun and the ring ----------------------------------------------------

def sun(r: float) -> str:
    grad = (f'<radialGradient id="sun" cx="0.42" cy="0.38" r="0.7">'
            f'<stop offset="0" stop-color="{SUN_HOT}"/><stop offset="0.55" stop-color="{SUN}"/>'
            f'<stop offset="1" stop-color="{SUN_DEEP}"/></radialGradient>')
    return (f"<defs>{grad}</defs>"
            f'<circle cx="0" cy="0" r="{r:.1f}" fill="url(#sun)"/>')


def enso(r: float, start: float, sweep: float, w: float, seed: str) -> str:
    """A dry-brush ink ring: a solid band that breaks into separate bristle
    streaks as the brush runs dry toward the end."""
    rng = random.Random(seed)
    steps = 160

    def arc(t0: float, t1: float, off: float) -> list[Pt]:
        out = []
        for i in range(steps + 1):
            t = t0 + (t1 - t0) * i / steps
            a = math.radians(start + sweep * t)
            rr = r + off * width(t) * 0.5 + 1.5 * math.sin(t * 7.0)
            out.append((math.cos(a) * rr, math.sin(a) * rr))
        return out

    def width(t: float) -> float:
        return w * (0.55 + 0.6 * math.sin(math.pi * min(1.0, t * 1.6 + 0.2)) ** 0.7) * (1.0 - 0.35 * t)

    parts = []
    core = arc(0.0, 0.5, 0.0)
    cw = [width(i / steps * 0.5) for i in range(steps + 1)]
    nrm = _normals(core)
    left = [(p[0] + n[0] * h * 0.5, p[1] + n[1] * h * 0.5) for p, n, h in zip(core, nrm, cw)]
    right = [(p[0] - n[0] * h * 0.5, p[1] - n[1] * h * 0.5) for p, n, h in zip(core, nrm, cw)]
    parts.append(path(poly(left + right[::-1]), INK))
    bristles = 10
    for k in range(bristles):
        off = -1.0 + 2.0 * k / (bristles - 1)
        t0 = rng.uniform(0.0, 0.4)
        t1 = rng.uniform(0.7, 1.0) if abs(off) < 0.6 else rng.uniform(0.56, 0.8)
        segs = [(t0, t1)]
        if t1 > 0.66 and rng.random() < 0.8:  # a skip where the bristle ran dry
            g = rng.uniform(0.56, t1 - 0.06)
            segs = [(t0, g), (g + rng.uniform(0.03, 0.07), t1)]
        for a, b in segs:
            pts = arc(a, b, off)
            bw = w / bristles * 1.9
            parts.append(path(brush(pts, bw, bw * 0.35, 1.0, curve=pts), INK))
    return "".join(parts)


def shards(r: float, angle: float, seed: str) -> str:
    """Bits of the ring flung out where the tiger breaks through, and ink and
    gold flecks with them."""
    rng = random.Random(seed)
    out = []
    for i in range(7):
        a = math.radians(angle + rng.uniform(-22, 22))
        d = r + rng.uniform(10, 70)
        x, y = math.cos(a) * d, math.sin(a) * d
        s = rng.uniform(6, 15) * (1.0 - (d - r) / 110)
        rot = math.degrees(a) + rng.uniform(-40, 40)
        shard = [(-s * 1.6, -s * 0.3), (s * 0.2, -s * 0.7), (s * 1.4, s * 0.1), (-s * 0.4, s * 0.6)]
        out.append(group(path(poly(shard), INK), x, y, rot))
    for i in range(16):
        a = math.radians(angle + rng.uniform(-35, 35))
        d = r + rng.uniform(4, 95)
        colour = GOLD if i % 3 == 0 else INK
        out.append(f'<circle cx="{math.cos(a) * d:.1f}" cy="{math.sin(a) * d:.1f}" '
                   f'r="{rng.uniform(1.6, 5.0) * (1.0 - (d - r) / 140):.1f}" fill="{colour}"/>')
    return "".join(out)


# --- The tiger -----------------------------------------------------------------
# Drawn facing right, flat out mid-leap; the caller turns it up the diagonal.

TORSO = [(-172, -16), (-152, -44), (-104, -54), (-44, -46), (14, -58), (66, -70), (104, -64), (124, -42),
         (120, -12), (98, 10), (60, 22), (10, 18), (-40, 26), (-92, 32), (-138, 30), (-166, 14)]
HEAD_SCALE = 1.24
HEAD_PIVOT = (104.0, -50.0)
HEAD_T = (f' transform="translate({HEAD_PIVOT[0]} {HEAD_PIVOT[1]}) scale({HEAD_SCALE}) '
          f'translate({-HEAD_PIVOT[0]} {-HEAD_PIVOT[1]})"')


def big(pts: list[tuple]) -> list[tuple]:
    """Head points, scaled up about the neck: the head reads bigger than life."""
    px, py = HEAD_PIVOT
    return [(px + (p[0] - px) * HEAD_SCALE, py + (p[1] - py) * HEAD_SCALE) + tuple(p[2:]) for p in pts]


# A snarling profile: a long muzzle, the jaw thrown open, ears laid back.
HEAD = [(98, -66), (118, -90), (150, -96), (174, -88), (196, -76), (212, -68, True), (212, -58),
        (198, -54), (162, -46, True), (190, -38), (200, -34, True), (194, -24), (164, -14), (124, -10),
        (100, -30)]
EARS = [[(108, -82), (94, -108, True), (130, -92)], [(126, -92), (122, -114, True), (152, -96)]]
MOUTH = [(160, -46), (202, -56), (198, -35)]
RUFF = [(162, -44), (148, -40), (130, -32, True), (146, -30), (134, -18, True), (154, -24), (168, -34)]
MUZZLE = [(190, -64), (206, -64), (208, -58), (194, -56)]
LEGS = [  # centreline, width at the body, width at the paw
    ([(72, -12), (122, 6), (176, 12), (232, 4)], 40.0, 19.0),
    ([(52, 8), (100, 34), (150, 48), (202, 50)], 36.0, 17.0),
    ([(-118, -2), (-174, 28), (-232, 46), (-292, 50)], 58.0, 18.0),
    ([(-96, 14), (-148, 52), (-204, 78), (-262, 90)], 48.0, 16.0),
]
TAIL = [(-162, -24), (-208, -44), (-250, -34), (-286, -50), (-306, -92), (-296, -122)]


def _paw(x: float, y: float, rot: float, s: float) -> tuple[str, str]:
    """A paw (ink) and its three hooked claws (cream), reaching along rot."""
    pad = smooth([(-10, -15), (12, -14), (22, -4), (20, 10), (4, 15), (-12, 12)])
    claws = "".join(path(smooth([(14, dy - 4), (30, dy + 2, True), (16, dy + 4)]), CREAM)
                    for dy in (-10, 0, 10))
    return group(path(pad, INK), x, y, rot, s), group(claws, x, y, rot, s)


def tiger_shapes() -> list[str]:
    """Every ink shape of the tiger's silhouette, as path data."""
    rng = random.Random("tiger-body")
    shapes = [smooth(TORSO), smooth(big(HEAD))] + [smooth(big(e)) for e in EARS]
    for pts, w0, w1 in LEGS:
        shapes.append(brush(pts, w0, w1, 1.0, rng))
    shapes.append(brush(TAIL, 22.0, 9.0, 1.05, rng))
    return shapes


def tiger() -> str:
    shapes = tiger_shapes()
    paws, claws = [], []
    for (pts, _, w1) in LEGS:
        (x0, y0), (x1, y1) = pts[-2], pts[-1]
        rot = math.degrees(math.atan2(y1 - y0, x1 - x0))
        p, c = _paw(x1, y1, rot, w1 / 18.0)
        paws.append(p)
        claws.append(c)
    # A gold rim all round, so the ink reads on the red sun and on dark skies.
    rim = "".join(f'<path d="{d}" fill="{GOLD}" stroke="{GOLD}" stroke-width="9" stroke-linejoin="round"/>'
                  for d in shapes)
    rim += group(paws, extra=f' stroke="{GOLD}" stroke-width="9" stroke-linejoin="round"').replace(
        f'fill="{INK}"', f'fill="{GOLD}"')
    mouth = path(poly(big(MOUTH)), LACQUER_DARK, ' stroke="#3a0c08" stroke-width="2"')
    fangs = path(poly(big([(203, -56), (199, -44), (195, -55)])), CREAM) + path(
        poly(big([(196, -35), (193, -46), (189, -36)])), CREAM)
    clip = "".join(f'<path d="{d}"/>' for d in shapes)
    body = "".join(path(d, INK) for d in shapes) + "".join(paws)
    return (f'<defs><clipPath id="tigerclip">{clip}</clipPath></defs>'
            + rim + mouth + fangs + body
            + f'<g clip-path="url(#tigerclip)">{stripes()}</g>'
            + f'<g{HEAD_T}>{_face()}{_whiskers()}</g>' + "".join(claws))


def stripes() -> str:
    """Amber brush stripes: down from the back, round the legs, ringing the tail."""
    rng = random.Random("stripes")
    out = []
    # Down the back, leaning back as the brush pulls through.
    for i, x in enumerate(range(-150, 101, 26)):
        top = -62 if x > 0 else -56
        ln = rng.uniform(34, 54) * (0.75 if i % 2 else 1.0)
        out.append(brush([(x + 6, top), (x, top + ln * 0.5), (x - 10, top + ln)], 13.0, 1.5, 1.0, rng))
    # Under the belly, rising.
    for x in range(-120, 61, 34):
        out.append(brush([(x, 36), (x - 4, 22), (x - 2, 8)], 10.0, 1.0, 1.0, rng))
    # Thighs: curved slashes.
    for cx, cy in ((-150, 14), (-176, 34), (-204, 46), (-136, 34), (-168, 58), (-196, 74)):
        out.append(brush([(cx + 8, cy - 18), (cx, cy), (cx + 6, cy + 16)], 9.0, 1.0, 1.0, rng))
    # Fore legs.
    for cx, cy in ((116, -18), (148, -14), (180, -14), (98, 18), (130, 30), (162, 34)):
        out.append(brush([(cx, cy), (cx - 3, cy + 14), (cx + 2, cy + 26)], 8.0, 1.0, 1.0, rng))
    # Tail rings.
    for t in (0.18, 0.34, 0.5, 0.64, 0.78):
        c = catmull(TAIL)
        i = int(t * (len(c) - 1))
        (x0, y0), (x1, y1) = c[i - 1], c[i + 1]
        dx, dy = x1 - x0, y1 - y0
        ln = math.hypot(dx, dy)
        nx, ny = -dy / ln * 16, dx / ln * 16
        px, py = c[i]
        out.append(brush([(px + nx, py + ny), (px - nx, py - ny)], 8.0, 3.0, 1.0, rng))
    # Brow and cheek marks.
    for pts in ([(122, -90), (128, -76), (124, -64)], [(140, -96), (144, -82)], [(158, -96), (156, -88)],
                [(110, -54), (124, -48), (132, -40)]):
        out.append(brush(big(pts), 8.0 * HEAD_SCALE, 1.0, 1.0, rng))
    return "".join(path(d, AMBER) for d in out)


def _face() -> str:
    """Cream cheek ruff and whisker pad, a fierce gold eye under a hard brow,
    the nose."""
    eye = smooth([(-11, 3), (-1, -6), (13, -5, True), (3, 5)])
    return (path(smooth(RUFF), CREAM)
            + path(brush([(150, -34), (136, -28)], 4.0, 1.0, 1.0), AMBER)
            + path(smooth(MUZZLE), CREAM)
            + group(path(eye, GOLD, f' stroke="{CREAM}" stroke-width="1.5"')
                    + path(smooth([(2, -5), (5, 0), (2, 5), (-1, 0)]), INK), 168, -76, 14)
            + path(brush([(150, -88), (166, -86), (184, -78)], 5.5, 1.0, 1.0), CREAM)
            + path(smooth([(204, -72), (215, -69, True), (212, -62), (204, -64)]), INK))


def _whiskers() -> str:
    out = []
    for dy, ln in ((-4, 30), (1, 36), (6, 26)):
        out.append(brush([(196, -62 + dy * 0.4), (196 + ln * 0.6, -64 + dy * 1.5), (196 + ln, -60 + dy * 3.0)],
                         2.4, 0.4, 1.0))
    return "".join(path(d, CREAM, ' fill-opacity="0.9"') for d in out)


def speed_lines(seed: str) -> str:
    """Cream and gold brush streaks trailing the leap."""
    rng = random.Random(seed)
    out = []
    for i, (y, x0, ln) in enumerate(((-40, -200, 120), (6, -230, 150), (60, -240, 110), (106, -250, 90))):
        colour = GOLD if i % 2 == 0 else CREAM
        pts = [(x0, y), (x0 - ln * 0.5, y + 8), (x0 - ln, y + 20)]
        out.append(path(brush(pts, 7.0, 0.8, 1.1, rng), colour, ' fill-opacity="0.85"'))
    return "".join(out)


# --- Brush capitals ----------------------------------------------------------------
# Each letter on a cap height of 100: (advance, strokes); a stroke is a
# centreline and a weight (horizontals run lighter, as a brush does).

LETTERS: dict[str, tuple[float, list[tuple[list[Pt], float]]]] = {
    "L": (58, [([(6, 0), (4, 100)], 1.0), ([(4, 96), (36, 94), (60, 84)], 0.8)]),
    "E": (58, [([(6, 0), (5, 100)], 1.0), ([(6, 4), (56, -2)], 0.75), ([(6, 50), (46, 47)], 0.7),
               ([(5, 97), (60, 91)], 0.8)]),
    "A": (72, [([(38, -2), (20, 50), (2, 100)], 1.0), ([(34, -2), (54, 50), (72, 100)], 1.0),
               ([(20, 66), (56, 62)], 0.7)]),
    "P": (58, [([(6, 0), (5, 100)], 1.0), ([(6, 3), (38, 0), (58, 14), (56, 38), (38, 52), (8, 54)], 0.8)]),
    "I": (18, [([(10, 0), (9, 100)], 1.0)]),
    "N": (68, [([(6, 2), (5, 100)], 1.0), ([(8, 0), (64, 100)], 0.9), ([(66, 100), (67, -2)], 0.85)]),
    "G": (70, [([(64, 16), (46, 0), (22, 4), (5, 30), (3, 62), (18, 92), (44, 100), (64, 90), (68, 62)], 1.0),
               ([(38, 60), (72, 57)], 0.7)]),
    "T": (70, [([(0, 5), (66, -2)], 0.8), ([(33, 0), (32, 100)], 1.0)]),
    "R": (64, [([(6, 0), (5, 100)], 1.0), ([(6, 3), (38, 0), (58, 14), (56, 36), (38, 50), (8, 52)], 0.8),
               ([(26, 52), (46, 74), (68, 100)], 0.95)]),
}
SPACE = 34.0
GAP = 24.0
SLANT = 0.14


def title(text: str, cx: float, base: float, cap: float, weight: float, seed: str) -> str:
    """The title in brush capitals centred on cx, sitting on base: a lacquer
    shadow, a cream edge, then the ink."""
    rng = random.Random(seed)
    s = cap / 100.0
    words = text.split(" ")
    total = sum(sum(LETTERS[c][0] for c in w) + GAP * (len(w) - 1) for w in words) + SPACE * (len(words) - 1)
    x = cx - total * s * 0.5
    layers: dict[str, list[str]] = {"shadow": [], "edge": [], "ink": [], "dry": []}
    for wi, w in enumerate(words):
        for ci, ch in enumerate(w):
            adv, strokes = LETTERS[ch]
            big = 1.12 if ci == 0 else 1.0  # the first letter of each word stands taller
            ls = s * big
            dy = rng.uniform(-3, 3)
            rot = rng.uniform(-2.5, 2.5)
            for pts, wt in strokes:
                sk = [(px + SLANT * (100 - py), py - 100) for px, py in pts]  # slant, baseline at 0
                stroke_rng = random.Random(f"{seed}{wi}{ci}{pts[0]}")
                seed_ink, seed_edge = stroke_rng.random(), stroke_rng.random()
                ww = weight * wt
                ink = brush(sk, ww, ww * 0.42, 1.25, random.Random(seed_ink), hold=0.62, nib=0.7)
                edge = brush(sk, ww + 12, ww * 0.42 + 12, 1.15, random.Random(seed_edge), hold=0.62, nib=0.5)
                streaks = []
                c = catmull(sk)
                length = sum(math.hypot(c[i][0] - c[i - 1][0], c[i][1] - c[i - 1][1]) for i in range(1, len(c)))
                if length > 70:  # flying white: the brush runs dry toward the end
                    nrm = _normals(c)
                    for off, a, b in ((0.2, 0.55, 0.97), (-0.12, 0.7, 0.95)):
                        i0, i1 = int(a * (len(c) - 1)), int(b * (len(c) - 1))
                        seg = [(c[i][0] + nrm[i][0] * ww * off, c[i][1] + nrm[i][1] * ww * off)
                               for i in range(i0, i1 + 1)]
                        streaks.append(brush(seg, 0.4, 2.2, 1.0, curve=seg))
                for key, d in [("shadow", edge), ("edge", edge), ("ink", ink)] + [("dry", d) for d in streaks]:
                    tx = x + (6 if key == "shadow" else 0)
                    ty = base + dy + (7 if key == "shadow" else 0)
                    layers[key].append(f'<path d="{d}" transform="translate({tx:.1f} {ty:.1f}) '
                                       f'rotate({rot:.1f}) scale({ls:.3f})"/>')
            x += (adv + GAP) * s * (1.06 if ci == 0 else 1.0)
        x += (SPACE - GAP) * s
    return (f'<g fill="{LACQUER_DARK}" fill-opacity="0.85">{"".join(layers["shadow"])}</g>'
            f'<g fill="{CREAM}">{"".join(layers["edge"])}</g>'
            f'<g fill="{INK}">{"".join(layers["ink"])}</g>'
            f'<g fill="{CREAM}" fill-opacity="0.75">{"".join(layers["dry"])}</g>')


# --- The seal ---------------------------------------------------------------------
# 跃 over 虎, as square-ended strokes on a 100 x 100 box each.

YUE = [  # 跃: the foot radical 足 on the left, 夭 on the right
    [(8, 6), (8, 34)], [(8, 6), (36, 6), (36, 34)], [(8, 32), (36, 32)],
    [(22, 32), (22, 84)], [(22, 58), (38, 58)], [(8, 52), (8, 86)], [(2, 94), (42, 76)],
    [(90, 4), (58, 18)], [(52, 42), (98, 42)], [(76, 18), (76, 48), (54, 96)], [(78, 54), (98, 96)],
]
HU = [  # 虎
    [(42, 2), (42, 20)], [(42, 11), (68, 11)], [(10, 24), (88, 24), (82, 36)], [(12, 24), (12, 62), (2, 96)],
    [(28, 38), (72, 36)], [(46, 30), (46, 50), (78, 50)],
    [(38, 60), (38, 80), (22, 98)], [(38, 60), (64, 60), (64, 90), (94, 94), (94, 80)],
]


def seal(x: float, y: float, w: float, h: float, rot: float, seed: str) -> str:
    """A tall red seal with a worn edge, a cream border and the two characters."""
    rng = random.Random(seed)
    edge = []
    corners = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
    for i in range(4):
        (ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
        for k in range(10):
            t = k / 10
            edge.append((ax + (bx - ax) * t + rng.uniform(-1.2, 1.2), ay + (by - ay) * t + rng.uniform(-1.2, 1.2)))
    inner = w * 0.09
    g = w - inner * 3.2  # each character's box
    parts = [path(poly(edge), LACQUER),
             f'<rect x="{-w / 2 + inner:.1f}" y="{-h / 2 + inner:.1f}" width="{w - 2 * inner:.1f}" '
             f'height="{h - 2 * inner:.1f}" fill="none" stroke="{CREAM}" stroke-width="{w * 0.04:.1f}"/>']
    for glyph, cy in ((YUE, -h / 4 + inner * 0.3), (HU, h / 4 - inner * 0.3)):
        k = g / 100.0
        d = " ".join("M " + " L ".join(f"{(px - 50) * k:.1f} {(py - 50) * k + cy:.1f}" for px, py in s) for s in glyph)
        parts.append(f'<path d="{d}" fill="none" stroke="{CREAM}" stroke-width="{9 * k:.1f}" '
                     f'stroke-linecap="square" stroke-linejoin="miter"/>')
    # Wear: specks where the stamp missed the paper.
    for _ in range(14):
        parts.append(f'<circle cx="{rng.uniform(-w / 2, w / 2):.1f}" cy="{rng.uniform(-h / 2, h / 2):.1f}" '
                     f'r="{rng.uniform(0.6, 1.8):.1f}" fill="{LACQUER}"/>')
    return group(parts, x, y, rot)


# --- Compositions -------------------------------------------------------------------

SUN_R = 178.0
RING_R = 202.0
BREAK = -38.0  # degrees: where the tiger bursts out through the ring


def emblem() -> str:
    """Sun, ring, tiger and speed streaks, centred on the sun."""
    return (sun(SUN_R)
            + enso(RING_R, BREAK + 16, 318, 30, "enso")
            + group([speed_lines("speed"), tiger()], 30, -10, -24, 1.0)
            + shards(RING_R, BREAK - 6, "shards"))


def logo_svg() -> str:
    w, h = 1100, 660
    body = (group(emblem(), 550, 268)
            + seal(860, 330, 50, 98, 4, "seal")
            + title("LEAPING TIGER", 550, 622, 96, 23, "title"))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f"{body}</svg>\n")


def emblem_svg() -> str:
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">'
            + group(emblem(), 270, 258, 0, 0.78)
            + seal(438, 430, 46, 90, 4, "seal")
            + "</svg>\n")


def main() -> None:
    os.makedirs(ROOT, exist_ok=True)
    with open(os.path.join(ROOT, "logo.svg"), "w") as f:
        f.write(logo_svg())
    with open(os.path.join(ROOT, "logo_emblem.svg"), "w") as f:
        f.write(emblem_svg())
    print("wrote assets/icons/logo.svg and assets/icons/logo_emblem.svg")


if __name__ == "__main__":
    main()
