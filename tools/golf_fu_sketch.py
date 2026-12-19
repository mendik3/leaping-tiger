#!/usr/bin/env python3
"""Rough top-down sketches of the redesigned Golf-Fu course (docs/golf-fu-course.md).

Plain Python, no dependencies. Writes one SVG per hole plus an overview sheet of
all holes at the same scale into docs/golf-fu-sketches/, then (on a Mac) renders
each to PNG with qlmanage. Run from the repo root:

    python3 tools/golf_fu_sketch.py

The centreline is built the way GolfFu._build_shape builds it (each waypoint's
corner rounded into an arc of up to `bend` m, less where a straight is short),
and every hole is checked the way tests/hazards/test_golf_fu_winding.gd checks
it: separate legs at least GOLF_FU_LEG_GAP (5 m) apart edge to edge, every arc
wider than the half-width plus 0.5 m, and a length between 130 and 300 m.
Sketch coordinates are the game's: x to the right, z toward the camera (down
the page). Furniture is placed in path coordinates: s m along the path from
the tee end, `off` m across it (+ to the golfer's right as they play).
"""
import math
import os
import subprocess
import sys

GAP = 5.0
MIN_LEN, MAX_LEN = 130.0, 300.0
OUT = os.path.join(os.path.dirname(__file__), "..", "docs", "golf-fu-sketches")


# --- Centreline (a port of GolfFu._build_shape / path_at / path_height) -------

def _angle_to(u, v):
    return math.atan2(u[0] * v[1] - u[1] * v[0], u[0] * v[0] + u[1] * v[1])


def _dir(a, b):
    d = math.dist(a, b)
    return ((b[0] - a[0]) / d, (b[1] - a[1]) / d)


def build_shape(points, bend):
    pieces, knots, s = [], [0.0], 0.0
    cur = points[0]
    last = len(points) - 1
    for i in range(1, last + 1):
        p = points[i]
        if i == last:
            s = _straight(pieces, cur, p, s)
            knots.append(s)
            break
        before, after = points[i - 1], points[i + 1]
        u, v = _dir(before, p), _dir(p, after)
        turn = _angle_to(u, v)
        if abs(turn) < 1e-4:
            s = _straight(pieces, cur, p, s)
            knots.append(s)
            cur = p
            continue
        tn = math.tan(abs(turn) * 0.5)
        room_in = math.dist(before, p) * (1.0 if i == 1 else 0.5)
        room_out = math.dist(p, after) * (1.0 if i + 1 == last else 0.5)
        t = min(bend * tn, room_in, room_out)
        radius = t / tn
        start = (p[0] - u[0] * t, p[1] - u[1] * t)
        s = _straight(pieces, cur, start, s)
        side = math.copysign(1.0, turn)
        centre = (start[0] - u[1] * side * radius, start[1] + u[0] * side * radius)
        length = radius * abs(turn)
        a0 = math.atan2(start[1] - centre[1], start[0] - centre[0])
        pieces.append(("arc", centre, radius, a0, turn, s, length))
        knots.append(s + length * 0.5)
        s += length
        cur = (p[0] + v[0] * t, p[1] + v[1] * t)
    return {"pieces": pieces, "knots": knots, "length": s}


def _straight(pieces, a, b, s):
    length = math.dist(a, b)
    if length > 1e-4:
        pieces.append(("line", a, b, s, length))
    return s + length


def path_at(shape, s):
    pieces = shape["pieces"]
    s = max(0.0, min(s, shape["length"]))
    for k, pc in enumerate(pieces):
        s0, length = (pc[3], pc[4]) if pc[0] == "line" else (pc[5], pc[6])
        if s > s0 + length and k < len(pieces) - 1:
            continue
        t = max(0.0, min(1.0, (s - s0) / length))
        if pc[0] == "line":
            a, b = pc[1], pc[2]
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), _dir(a, b)
        ang = pc[3] + pc[4] * t
        out = (math.cos(ang), math.sin(ang))
        sg = math.copysign(1.0, pc[4])
        return (pc[1][0] + out[0] * pc[2], pc[1][1] + out[1] * pc[2]), (-out[1] * sg, out[0] * sg)
    return (0.0, 0.0), (1.0, 0.0)


def eased(knots, values, s):
    if s <= knots[0]:
        return values[0]
    for i in range(1, len(knots)):
        if s <= knots[i]:
            span = knots[i] - knots[i - 1]
            u = (s - knots[i - 1]) / span if span > 1e-4 else 1.0
            return values[i - 1] + (values[i] - values[i - 1]) * u * u * (3 - 2 * u)
    return values[-1]


# --- A hole --------------------------------------------------------------------

class Hole:
    def __init__(self, d):
        self.__dict__.update(d)
        self.shape = build_shape(self.path, self.bend)
        self.L = self.shape["length"]
        # stations: (s, half-width) pairs; between two, the width tapers
        # smoothly (smoothstep); before the first and after the last it holds.
        self.stations = d.get("stations", [(0.0, self.width)])
        assert len(self.heights) == len(self.path), self.id

    def h(self, s):
        return eased(self.shape["knots"], self.heights, s)

    def w(self, s):
        return eased([a for a, _ in self.stations], [b for _, b in self.stations], s)

    def at(self, s, off=0.0):
        p, d = path_at(self.shape, s)
        n = (-d[1], d[0])  # the golfer's right (z runs toward the camera)
        return (p[0] + n[0] * off, p[1] + n[1] * off)

    def dir(self, s):
        return path_at(self.shape, s)[1]

    def beam_ends(self, beam):
        return self.at(beam["s"][0]), self.at(beam["s"][1])

    # The checks a builder's test would make.
    def check(self):
        problems = []
        if not MIN_LEN <= self.L <= MAX_LEN:
            problems.append("length %.0f m outside %d-%d" % (self.L, MIN_LEN, MAX_LEN))
        for pc in self.shape["pieces"]:
            if pc[0] == "arc":
                mid = pc[5] + pc[6] * 0.5
                if pc[2] <= self.w(mid) + 0.5:
                    problems.append("arc at s=%.0f radius %.1f <= half-width %.1f + 0.5" % (mid, pc[2], self.w(mid)))
        for (s0, w0), (s1, w1) in zip(self.stations, self.stations[1:]):
            if abs(w1 - w0) < 1e-6:
                continue
            for pc in self.shape["pieces"]:
                if pc[0] == "arc" and pc[5] < s1 and pc[5] + pc[6] > s0:
                    problems.append("width taper s=%.0f-%.0f runs into a bend" % (s0, s1))
        pts = []
        s = 0.0
        while s <= self.L:
            pts.append((s, self.at(s), self.w(s)))
            s += 0.5
        worst = None
        for i in range(len(pts)):
            si, pi, wi = pts[i]
            for j in range(i + 1, len(pts)):
                sj, pj, wj = pts[j]
                d = math.dist(pi, pj)
                if d < wi + wj + GAP and (sj - si) > d * math.pi * 0.5 + 0.01:
                    if worst is None or d < worst[0]:
                        worst = (d, si, sj)
        if worst:
            problems.append("legs too close: %.1f m centre to centre at s=%.0f and s=%.0f" % worst)
        for beam in getattr(self, "beams", []):
            a, b = self.beam_ends(beam)
            seg = (a, b)
            for s, p, w in pts:
                if min(abs(s - beam["s"][0]), abs(s - beam["s"][1])) < 24.0:
                    continue
                d = _seg_dist(p, seg)
                if d < w + beam["half"] + GAP:
                    problems.append("beam too close to the leg at s=%.0f (%.1f m)" % (s, d))
                    break
        return problems


Rules_BALL_GAP = 1.2  # less than a ball's width (1.3 m)
G = 30.0              # Rules.GRAVITY
DRUM_POP = 16.0       # proposed GOLF_FU_DRUM_POP, m/s up
BALL = 0.65           # Rules.GONG_BALL_RADIUS
FAST = 15.0           # the hardest a ball realistically reaches a drum (m/s; a full Swing launches 14-16)


def hop_report(hole, it, window=15.0):
    """A drum's set throw line: where along it the ball comes down on the target
    leg, and the speeds (m/s) that land it there. None if it never can."""
    d0 = hole.at(it["s"], it["off"])
    tgt = hole.at(*it["to"])
    u = _unit((tgt[0] - d0[0], tgt[1] - d0[1]))
    dh = hole.h(it["to"][0]) - hole.h(it["s"])
    pop = it.get("lift", DRUM_POP)
    disc = pop ** 2 - 2 * G * dh
    if disc < 0:
        return None
    t = (pop + math.sqrt(disc)) / G
    near = far = None
    k = 0.0
    while k < 40.0:
        q = (d0[0] + u[0] * k, d0[1] + u[1] * k)
        s = s_near(hole, q)
        if abs(s - it["to"][0]) < window and math.dist(q, hole.at(s)) <= hole.w(s) - BALL:
            near = k if near is None else near
            far = k
        k += 0.25
    if near is None:
        return None
    return dict(time=t, near=near, far=far, vmin=near / t, vmax=far / t, climb=dh)


def furniture_problems(hole):
    out = []
    for it in hole.items:
        k = it["k"]
        if k in ("bumper", "riser", "knob", "pond", "drum", "dummy"):
            room = hole.w(it["s"]) - abs(it["off"]) - it["r"]
            need = 1.0 if k == "dummy" else 0.0
            if room < need:
                out.append("%s at s=%.0f reaches %.1f m past its limit" % (k, it["s"], need - room))
        elif k == "gdummy":
            # Gauntlet arms reach to within half a ball of its bamboo walls, so
            # no ball slips past them; the walls stop fighters (no Ring-out).
            room = hole.w(it["s"]) - abs(it["off"]) - it["r"]
            if not 0.3 <= room <= Rules_BALL_GAP:
                out.append("gauntlet dummy at s=%.0f leaves %.1f m to the wall" % (it["s"], room))
        elif k in ("sand", "stream"):
            for s in it["s"]:
                if max(abs(o) for o in it["off"]) > hole.w(s) + 0.01:
                    out.append("%s at s=%.0f overhangs the rail" % (k, s))
        elif k == "wheel":
            if max(abs(o) for o in it["off"]) > hole.w(it["s"]) + 0.01:
                out.append("wheel at s=%.0f overhangs the rail" % it["s"])
        elif k == "slider":
            if max(abs(o) for o in it["off"]) + it["r"] + 2.0 > hole.w(it["s"]) + 0.01:
                out.append("slider at s=%.0f comes within 2 m of a rail" % it["s"])
        if k == "drum" and it.get("to"):
            hop = hop_report(hole, it)
            if hop is None or hop["vmin"] > FAST:
                out.append("drum at s=%.0f cannot reach its landing" % it["s"])
    return out


def _seg_dist(p, seg):
    a, b = seg
    ab = (b[0] - a[0], b[1] - a[1])
    t = ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / (ab[0] ** 2 + ab[1] ** 2)
    t = max(0.0, min(1.0, t))
    return math.dist(p, (a[0] + ab[0] * t, a[1] + ab[1] * t))


def s_near(hole, p):
    """The path distance of the centreline point nearest p (sampled every 0.5 m)."""
    best, s = None, 0.0
    while s <= hole.L:
        d = math.dist(hole.at(s), p)
        if best is None or d < best[0]:
            best = (d, s)
        s += 0.5
    return best[1]


# --- The holes -----------------------------------------------------------------
# widths: the half-width at each waypoint (at a bend, its middle), eased between
# like heights. Items: kind, s, off, plus what each kind needs (see draw_item).

HOLES = [
    dict(n=1, id="bamboo_bend", title="Bamboo Bend",
         mood="misty jade dawn in a bamboo grove; soft gold light, birds",
         main="wooden dummies (mook jongs)",
         path=[(-72, -12), (-64, -12), (-44, -12), (-26, -12), (-4, 8), (16, 8), (30, 8), (48, -10), (66, -10)],
         bend=16, heights=[0, 0, 0, 0, 0.6, 0.6, 0.6, 0, 0],
         stations=[(0, 6.5), (18, 6.5), (38, 4.5), (81.5, 4.5), (89, 3.0), (116, 3.0), (126.5, 4.5), (139.5, 4.5), (150, 5.5)],
         tee=4, cup=146, lanes=[(12, -2.5, 1.0), (17, -2.5, 1.0), (22, -2.5, 1.0)],
         items=[
             dict(k="bumper", s=12, off=-2.5, r=1.0), dict(k="bumper", s=17, off=-2.5, r=1.0),
             dict(k="bumper", s=22, off=-2.5, r=1.0),
             dict(k="sand", s=(27, 35), off=(-4.6, -2.0)),
             dict(k="dummy", s=60, off=0, r=2.4),
             dict(k="gwalls", s=(88.5, 102.5)),
             dict(k="gdummy", s=91, off=0, r=2.3, spin=1), dict(k="gdummy", s=95.5, off=0, r=2.3, spin=-1),
             dict(k="gdummy", s=100, off=0, r=2.3, spin=1),
             dict(k="mark", s=80, off=1.5),
             dict(k="jump", s=86, off=-1.6, r=1.1, to=(109, 0), lift=19.0, win=6.0),
             dict(k="sand", s=(118, 125), off=(-2.9, -1.0)),
             dict(k="bumper", s=131, off=2.2, r=1.1),
             dict(k="dummy", s=146, off=-1.8, r=2.3),
         ],
         brawl=[(16, 1.5, 4.5, "opening scrum"), (60, 0, 4.0, ""), (95.5, 0, 6.5, "the gauntlet")],
         inset=dict(title="Close-up: the dummy gauntlet and the ski-jump over it", centre=95.0, scale=15.0,
                    at=(20, 520), w=560, h=300,
                    timeline=dict(cycle=4.0,
                                  rows=[("dummy 1", [(3.0, 3.75)]), ("dummy 2", [(3.6, 4.35)]), ("dummy 3", [(4.2, 4.95)])],
                                  beats=[(0.0, "clack"), (1.0, "clack"), (2.0, "clack"), (3.0, "DONG")],
                                  notes=["The gap runs down the line at ~7.5 m/s: a ball entering dummy 1 as it",
                                         "opens at about 8 m/s (a half-charge Swing from the pace mark) meets",
                                         "each next dummy just as it opens. Early or late: batted back.",
                                         "Fighters sprint the same wave (7.4 m/s) or Dodge through.",
                                         "Neighbours spin opposite ways, like gears; one shared phase."])),
         notes=[(16, -5.0, "quiet lane behind the bamboo row: no scrum, but it ends in sand", -6, -9),
                (60, 2.0, "wooden dummy mid-fairway: go round, or knock a rival into it", 10, -14),
                (95.5, 0, "the gauntlet: three dummies, one rhythm; ride the opening wave", 0, 10),
                (80, 1.5, "pace mark: a half-charge Swing from here meets the wave", -16, 10),
                (86, -1.6, "bamboo ski-jump: ~13.5+ m/s at the lip clears all three dummies; short lands among the arms", 6, -12),
                (146, -1.8, "the twist: a wooden dummy's arms sweep over the cup", -10, -9)]),

    dict(n=2, id="lantern_banks", title="Lantern Banks",
         mood="warm lantern-lit evening garden; red lanterns on still koi water, willows",
         main="stream channel, koi ponds",
         path=[(-46, -22), (-38, -22), (-14, -22), (20, -22), (38, -4), (38, 6), (22, 22), (-30, 22), (-42, 10)],
         bend=14, heights=[0, 0, 0, 0.2, 0.2, 0.2, 0.4, 0.4, 0.2],
         stations=[(0, 6.5), (24, 6.5), (44, 4.5), (71.5, 4.5), (85.5, 6.5), (105.5, 6.5), (116.5, 4.5),
                   (155, 4.5), (165, 3.2), (180, 3.2), (186, 5.0)],
         tee=4, cup=183,
         items=[
             dict(k="stream", s=(8, 86), off=(2.0, 4.2)),
             dict(k="pond", s=94, off=3.3, r=3.0),
             dict(k="bumper", s=20, off=-3.0, r=1.2), dict(k="bumper", s=46, off=-1.5, r=1.2),
             dict(k="bumper", s=112, off=-3.0, r=1.0),
             dict(k="riser", s=99, off=-3.6, r=1.0),
             dict(k="slider", s=140, off=(-1.0, 1.0), r=0.9),
             dict(k="sand", s=(146, 153), off=(0.8, 3.0)),
             dict(k="ice", s=(162, 180), off=(-3.2, 3.2)),
             dict(k="wind", s=(160, 178), off=(-3.4, 3.4), push=-1, src=1),
             dict(k="pond", s=187.5, off=-2.6, r=1.3),
             dict(k="bowl", s=183, off=0, r=3.0),
         ],
         brawl=[(16, -2.0, 4.5, "opening scrum"), (96, -3.5, 3.0, "outside lane"), (172, 0, 3.0, "causeway")],
         notes=[(30, 3.1, "fast lane: the stream carries a ball with no strokes, then pours into the pond", 2, 10),
                (94, 3.3, "koi pond fills the inside corner", -20, 0),
                (172, 0, "lacquered causeway: a jade wind dragon breathes gusts across it, toward the pond side", 0, 9),
                (187.5, -2.6, "second pond behind the green", -2, -8)]),

    dict(n=3, id="thunder_drums", title="Thunder Drums",
         mood="festival afternoon; red-lacquer drum towers, banners, warm orange haze",
         main="taiko drums, banked hairpins",
         path=[(-26, 18), (-18, 18), (-6, 18), (21, 18), (21, 0), (-24, 0), (-24, -15), (-2, -15), (0, -15), (8, -15)],
         bend=8, heights=[0, 0, 0, 0, 1.2, 1.2, 2.4, 2.4, 2.9, 2.9],
         stations=[(0, 6.5), (16, 6.5), (34, 4.5), (122, 4.5), (134, 5.0)],
         tee=4, cup=139, banks=[(39, 66), (96, 119)],
         items=[
             dict(k="drum", s=13, off=-4.2, r=1.2, to=(92, 0)),
             dict(k="drum", s=95, off=2.6, r=1.2, to=(119.5, 0)),
             dict(k="jump", s=126, off=0, r=1.8, to=(139, 0), lift=12.0, win=5.0),
             dict(k="step", s=134.5), dict(k="bowl", s=139, off=0, r=2.4),
             dict(k="slider", s=130.5, off=(-1.6, 1.6), r=0.9),
             dict(k="bumper", s=74, off=0, r=1.1), dict(k="bumper", s=34, off=1.5, r=1.0),
         ],
         brawl=[(10, 2.5, 4.0, ""), (13, -4.2, 2.6, ""), (52, 0, 3.5, "")],
         notes=[(13, -4.2, "drum A: hop onto leg 2 (saves ~1 stroke; a miss Splashes)", 16, -4.5),
                (95, 2.6, "drum B hops onto the top terrace", -8, -12),
                (126, 0, "kicker ramp: hard enough flies the Slider onto the dais; soft rolls back", 4, 9),
                (52, 0, "banked hairpin with a balustrade: one hard shot whips round it, no Ring-outs", 9, 0)]),

    dict(n=4, id="dragon_spine", title="Dragon Spine",
         mood="ember twilight; basalt cliffs, glowing lava seams, a stone dragon coiled in the void",
         main="dragon mouth, war drum, the spine ridge",
         path=[(-44, 22), (-36, 22), (-14, 22), (26, 22), (36, 10), (36, -22), (-40, -22), (-40, -2), (4, -2)],
         bend=10, heights=[0, 0, 0, 0, 0.5, 1.5, 3.2, 1.2, 0.4],
         stations=[(0, 6.5), (20, 6.5), (40, 4.5), (123, 4.5), (137, 3.5), (163, 3.5), (177, 4.5), (211, 4.5), (225, 5.0)],
         tee=4, cup=239, lanes=[(13, 2.5, 1.0), (20, 2.5, 1.0), (27, 2.5, 1.0)],
         items=[
             dict(k="bumper", s=13, off=2.5, r=1.0), dict(k="bumper", s=20, off=2.5, r=1.0),
             dict(k="bumper", s=27, off=2.5, r=1.0),
             dict(k="slider", s=50, off=(-1.5, 1.5), r=0.9),
             dict(k="lip", s=(96, 100), off=(-4.0, -0.4)),
             dict(k="tunnel", s=100, off=-2.2, to=(150, -2.0)),
             dict(k="slider", s=91, off=(-1.5, 1.5), r=0.9),
             dict(k="drum", s=114, off=0, r=1.2, to=(132, 0)),
             dict(k="knob", s=128, off=1.2, r=1.4), dict(k="knob", s=140, off=1.2, r=1.4),
             dict(k="knob", s=160, off=1.2, r=1.4), dict(k="knob", s=173, off=-1.2, r=1.4),
             dict(k="jump", s=175, off=-1.5, r=1.4, to=(212, 0), lift=16.0, win=8.0),
             dict(k="riser", s=226, off=-2.0, r=1.0),
             dict(k="sand", s=(228, 234), off=(1.2, 3.8)),
             dict(k="bowl", s=239, off=0, r=3.0),
         ],
         brawl=[(16, -1.5, 4.5, "opening scrum"), (100, 0, 3.0, ""), (150, 0, 3.0, "the spine")],
         notes=[(14, 5.0, "quiet lane: outside the basalt row", -4, 9),
                (100, -2.2, "mouth up a lip: takes a ball at 4-7 m/s with jaws open, skips 50 m; a miss rolls back", 8, -5),
                (114, 0, "long way: war drum throws a ball ~18 m along the spine", -16, 12),
                (150, -2.0, "tail: the ball lands among the spine brawl; its fighter runs round", -10, 8),
                (175, -1.5, "dragon-tongue kicker: 12.5+ m/s jumps the corner to the last leg; short Splashes", -6, 10)]),

    dict(n=5, id="waterfall_run", title="Waterfall Run",
         mood="bright mountain noon; a bamboo mill, white falls, rainbow spray, pines",
         main="bamboo water wheels, streams",
         path=[(-46, -44), (-38, -44), (-10, -44), (24, -44), (40, -28), (18, -12), (-34, -12), (-46, 4), (-26, 20), (44, 20)],
         bend=12, heights=[6.5, 6.5, 6.3, 6.0, 4.6, 4.0, 2.8, 1.6, 0.8, 0.0],
         stations=[(0, 6.5), (26, 6.5), (48, 4.5), (250, 4.5), (264, 5.5)],
         tee=4, cup=270,
         items=[
             dict(k="stream", s=(6, 104), off=(-0.8, 1.6)),
             dict(k="pond", s=111, off=2.4, r=1.9),
             dict(k="stream", s=(118, 160), off=(1.4, 4.0)),
             dict(k="wheel", s=136, off=(0.6, 4.4)),
             dict(k="pond", s=166, off=2.6, r=1.8),
             dict(k="stream", s=(210, 262), off=(1.4, 4.0)),
             dict(k="wheel", s=236, off=(0.6, 4.4)),
             dict(k="pond", s=266, off=3.0, r=1.6),
             dict(k="bumper", s=40, off=-3.6, r=1.1), dict(k="boost", s=(146, 150), off=(-4.0, -0.8)),
             dict(k="boost", s=(244, 248), off=(-4.0, -0.8)),
             dict(k="sand", s=(220, 228), off=(-4.0, -1.5)),
             dict(k="kicker", s=82, off=0),
             dict(k="bowl", s=270, off=-0.5, r=3.6),
         ],
         brawl=[(16, -3.0, 3.5, "opening scrum"), (136, 2.4, 3.0, ""), (236, 2.4, 3.0, "")],
         notes=[(30, 0.4, "fast lane: the stream carries a ball down with no strokes (get out before the plunge pool)", -4, 12),
                (136, 2.5, "wheel over the wet lane; the dry lane beside it", 0, -9),
                (236, 2.5, "second wheel", 0, 9),
                (148, -2.4, "dry lane: firecracker strip boosts a ball on", 0, 9),
                (82, 0, "cascade: steep drop, balls fly", 10, 0)]),

    dict(n=6, id="cloud_stair", title="Cloud Stair",
         mood="golden sunset above a sea of clouds; a pagoda at the top, cranes, bells",
         main="fork: Planks or banked hairpins",
         path=[(-38, 26), (-30, 26), (-12, 26), (32, 26), (32, 8), (-38, 8), (-38, -8), (32, -8), (32, -24), (-2, -24), (-5, -24), (-26, -24)],
         bend=8, heights=[0, 0, 0.4, 1.2, 1.5, 2.7, 3.0, 4.2, 4.5, 4.6, 5.3, 5.3],
         stations=[(0, 6.5), (18, 6.5), (40, 4.5), (255, 4.5), (271, 5.5)],
         tee=4, cup=292, banks=[(62, 89), (143, 168), (222, 247)],
         beams=[dict(s=(52, 99), half=1.3), dict(s=(212.5, 257.5), half=1.3)],
         items=[
             dict(k="bumper", s=12, off=3.5, r=1.1),
             dict(k="riser", s=125, off=1.5, r=1.0), dict(k="riser", s=195, off=-1.5, r=1.0),
             dict(k="slider", s=135, off=(-1.5, 1.5), r=0.9),
             dict(k="slider", s=202, off=(-1.5, 1.5), r=0.9),
             dict(k="sand", s=(108, 115), off=(1.0, 3.4)),
             dict(k="bumper", s=180, off=-2.0, r=1.0),
             dict(k="step", s=284), dict(k="bowl", s=292, off=0, r=2.5),
         ],
         brawl=[(14, -1.5, 4.5, "opening scrum")],
         gusts=[dict(beam=0, push=1)],
         notes=[(75, 0, "banked hairpin with a balustrade: a hard shot whips round, no Ring-outs", 2, 8),
                (52, -9, "Plank: 18 m, no rails, saves ~29 m; a cloud wind dragon gusts across it (time a gap)", 8, -5.5),
                (212.5, -9, "second Plank: saves ~29 m", 6, -3)]),
]


# --- Drawing -------------------------------------------------------------------

HEIGHT_STOPS = [(0.0, (111, 163, 90)), (2.0, (167, 184, 92)), (4.0, (214, 178, 94)), (6.5, (232, 214, 168))]
INK = "#3b2a1a"
FONT = 'font-family="Helvetica, Arial, sans-serif"'


def height_colour(h):
    for (h0, c0), (h1, c1) in zip(HEIGHT_STOPS, HEIGHT_STOPS[1:]):
        if h <= h1:
            u = max(0.0, (h - h0) / (h1 - h0))
            return "#%02x%02x%02x" % tuple(int(a + (b - a) * u) for a, b in zip(c0, c1))
    return "#%02x%02x%02x" % HEIGHT_STOPS[-1][1]


class Canvas:
    def __init__(self, scale, ox, oz):
        self.S, self.ox, self.oz, self.out = scale, ox, oz, []

    def p(self, pt):
        return (self.ox + pt[0] * self.S, self.oz + pt[1] * self.S)

    def add(self, s):
        self.out.append(s)

    def poly(self, pts, fill, stroke="none", sw=1.0, extra=""):
        d = " ".join("%.1f,%.1f" % self.p(q) for q in pts)
        self.add('<polygon points="%s" fill="%s" stroke="%s" stroke-width="%.1f" %s/>' % (d, fill, stroke, sw, extra))

    def line(self, pts, stroke, sw=1.0, extra=""):
        d = " ".join("%.1f,%.1f" % self.p(q) for q in pts)
        self.add('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.1f" %s/>' % (d, stroke, sw, extra))

    def circle(self, c, r, fill, stroke="none", sw=1.0, extra=""):
        x, y = self.p(c)
        self.add('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="%s" stroke-width="%.1f" %s/>'
                 % (x, y, r * self.S, fill, stroke, sw, extra))

    def text(self, pt, s, size=13, anchor="start", fill=INK, weight="normal", raw=False):
        x, y = pt if raw else self.p(pt)
        s = s.replace("&", "&amp;").replace("<", "&lt;")
        self.add('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="%s" fill="%s" font-weight="%s" %s>%s</text>'
                 % (x, y, size, anchor, fill, weight, FONT, s))


def band(hole, s0, s1, a, b, step=1.0):
    """A strip along the path between offsets a and b, from s0 to s1."""
    left, right = [], []
    s = s0
    while True:
        left.append(hole.at(s, a))
        right.append(hole.at(s, b))
        if s >= s1:
            break
        s = min(s1, s + step)
    return left + right[::-1]


def draw_hole(c, hole, detail=True):
    L = hole.L
    # Fairway ribbon, coloured by height, with its rails.
    s = 0.0
    while s < L:
        s1 = min(L, s + 0.5)
        w0, w1 = hole.w(s), hole.w(s1)
        quad = [hole.at(s, -w0), hole.at(s1, -w1), hole.at(s1, w1), hole.at(s, w0)]
        col = height_colour(hole.h((s + s1) * 0.5))
        c.poly(quad, col, col, 0.6)
        s = s1
    for side in (-1, 1):
        pts, s = [], 0.0
        while s <= L:
            pts.append(hole.at(s, side * hole.w(s)))
            s += 0.5
        pts.append(hole.at(L, side * hole.w(L)))
        c.line(pts, INK, 2.2 if detail else 1.4, 'stroke-linejoin="round"')
    # Banked hairpins: the outer half rises like a half-pipe wall, and a stone
    # balustrade along the outer rail stops fighters as well as balls.
    for s0, s1 in getattr(hole, "banks", []):
        for pc in hole.shape["pieces"]:
            if pc[0] != "arc" or pc[5] >= s1 or pc[5] + pc[6] <= s0:
                continue
            outer = -math.copysign(1.0, pc[4])
            a, b = max(s0, pc[5]), min(s1, pc[5] + pc[6])
            for frac, alpha in ((0.35, 0.12), (0.6, 0.18), (0.82, 0.26)):
                strip = band(hole, a, b, outer * hole.w(a) * frac, outer * hole.w(a), 0.5)
                c.poly(strip, "#5b3a1e", "none", 0, 'fill-opacity="%.2f"' % alpha)
            wall, s = [], a
            while s <= b:
                wall.append(hole.at(s, outer * (hole.w(s) + 0.25)))
                s += 0.5
            c.line(wall, "#efe6d2", 5.0 if detail else 3.0, 'stroke-linecap="round"')
            c.line(wall, INK, 1.2)
    for end in (0.0, L):
        c.line([hole.at(end, -hole.w(end)), hole.at(end, hole.w(end))], INK, 2.2 if detail else 1.4)
    # Plank beams (no rails).
    for beam in getattr(hole, "beams", []):
        a, b = hole.beam_ends(beam)
        d = _unit((b[0] - a[0], b[1] - a[1]))
        n = (-d[1] * beam["half"], d[0] * beam["half"])
        c.poly([(a[0] + n[0], a[1] + n[1]), (b[0] + n[0], b[1] + n[1]), (b[0] - n[0], b[1] - n[1]), (a[0] - n[0], a[1] - n[1])],
               "#b07a45", "#6b4423", 1.5)
        if detail:
            k = 0.0
            span = math.dist(a, b)
            while k < span:
                m = (a[0] + d[0] * k, a[1] + d[1] * k)
                c.line([(m[0] + n[0], m[1] + n[1]), (m[0] - n[0], m[1] - n[1])], "#6b4423", 0.8)
                k += 1.0
    for g in getattr(hole, "gusts", []):
        a, b = hole.beam_ends(hole.beams[g["beam"]])
        d = _unit((b[0] - a[0], b[1] - a[1]))
        n = (-d[1], d[0])
        m0 = (a[0] + d[0] * 5.0, a[1] + d[1] * 5.0)
        m1 = (b[0] - d[0] * 5.0, b[1] - d[1] * 5.0)
        w = 3.5
        push = g["push"]
        c.poly([(m0[0] + n[0] * w, m0[1] + n[1] * w), (m1[0] + n[0] * w, m1[1] + n[1] * w),
                (m1[0] - n[0] * w, m1[1] - n[1] * w), (m0[0] - n[0] * w, m0[1] - n[1] * w)],
               "#a9cce3", "#5d8aa8", 1.0, 'fill-opacity="0.35" stroke-dasharray="4,3"')
        for k in range(3):
            q = (m0[0] + (m1[0] - m0[0]) * (k + 0.5) / 3, m0[1] + (m1[1] - m0[1]) * (k + 0.5) / 3)
            c.line([(q[0] - n[0] * push * 2.2, q[1] - n[1] * push * 2.2), (q[0] + n[0] * push * 2.2, q[1] + n[1] * push * 2.2)],
                   "#2e5e80", 1.8, 'marker-end="url(#wind)"')
        mid = ((m0[0] + m1[0]) / 2, (m0[1] + m1[1]) / 2)
        _wind_dragon(c, (mid[0] - n[0] * push * 5.5, mid[1] - n[1] * push * 5.5))
    # Centreline and which way it heads.
    pts, s = [], 0.0
    while s <= L:
        pts.append(hole.at(s))
        s += 1.0
    c.line(pts, "#ffffff", 1.4 if detail else 1.0, 'stroke-dasharray="6,5" stroke-opacity="0.8"')
    if detail:
        s = 15.0
        while s < L - 8:
            _chevron(c, hole, s)
            s += 15.0
    for it in hole.items:
        draw_item(c, hole, it, detail)
    # Tee and cup.
    tee = hole.at(hole.tee)
    # Four golfers on a 13 m tee: two rows of two, the second a strike's
    # reach (about 4 m) further along the path; three fit side by side.
    for row in (0, 1):
        for k in (-1, 1):
            c.circle(hole.at(hole.tee + row * 4.0, k * 2.1), 0.65, "#ffffff", INK, 1.0)
    cup = hole.at(hole.cup)
    c.circle(cup, 1.0, "#111111")
    x, y = c.p(cup)
    c.add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2"/>' % (x, y, x, y - 26, INK))
    c.add('<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="#d63031"/>' % (x, y - 26, x + 15, y - 21, x, y - 16))
    if detail:
        p0, d0 = hole.at(0.0), hole.dir(0.0)
        c.text((p0[0] - d0[0] * 4.0, p0[1] - d0[1] * 4.0 + 0.6), "TEE", 14, "middle", weight="bold")
        for b in hole.brawl:
            c.circle(hole.at(b[0], b[1]), b[2], "#d63031", "#d63031", 2.0,
                     'fill-opacity="0.08" stroke-dasharray="7,4"')
            if b[3]:
                q = hole.at(b[0], b[1])
                c.text((q[0], q[1] - b[2] - 0.6), b[3], 12, "middle", "#b71c1c", "bold")
        for beam in getattr(hole, "beams", []):
            a, b = hole.beam_ends(beam)
            m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            c.circle(m, 3.0, "#d63031", "#d63031", 2.0, 'fill-opacity="0.08" stroke-dasharray="7,4"')
        _height_labels(c, hole)


def _wind_band(c, hole, s0, s1, a, b, push, detail):
    """A wind zone: pale band with streaks blowing across the path (push +1:
    toward the golfer's right)."""
    c.poly(band(hole, s0, s1, a, b), "#a9cce3", "#5d8aa8", 1.0, 'fill-opacity="0.35" stroke-dasharray="4,3"')
    s = s0 + 1.5
    while s < s1 - 0.5:
        for off in (a * 0.5, b * 0.5):
            p = hole.at(s, off - push * 0.9)
            q = hole.at(s, off + push * 0.9)
            c.line([p, q], "#2e5e80", 1.6, 'marker-end="url(#wind)"')
        s += 3.0


def _wind_dragon(c, at):
    """The wind's source: a pale jade cloud-dragon head (not the ember tunnel dragon)."""
    c.circle(at, 1.5, "#a3e4d7", "#117a65", 1.8)
    x, y = c.p(at)
    r = 1.5 * c.S
    c.add('<path d="M%.1f,%.1f q%.1f,%.1f %.1f,%.1f M%.1f,%.1f q%.1f,%.1f %.1f,%.1f" fill="none" stroke="#117a65" stroke-width="1.5"/>'
          % (x - r * 0.5, y - r * 0.8, -r * 0.3, -r * 0.6, -r * 0.1, -r * 0.9, x + r * 0.5, y - r * 0.8, r * 0.3, -r * 0.6, r * 0.1, -r * 0.9))
    c.circle(at, 0.4, "#117a65")


def _unit(v):
    d = math.hypot(*v)
    return (v[0] / d, v[1] / d) if d > 1e-9 else (1.0, 0.0)


def _chevron(c, hole, s):
    p, d = hole.at(s), hole.dir(s)
    n = (-d[1], d[0])
    tip = (p[0] + d[0] * 1.0, p[1] + d[1] * 1.0)
    a = (p[0] - d[0] * 0.6 + n[0] * 1.0, p[1] - d[1] * 0.6 + n[1] * 1.0)
    b = (p[0] - d[0] * 0.6 - n[0] * 1.0, p[1] - d[1] * 0.6 - n[1] * 1.0)
    c.line([a, tip, b], "#ffffff", 2.2, 'stroke-opacity="0.9"')


def _height_labels(c, hole):
    shown = None
    for k, s in enumerate(hole.shape["knots"]):
        h = hole.heights[k]
        if shown is not None and abs(h - shown) < 0.05:
            continue
        shown = h
        side = 1 if k % 2 else -1
        q = hole.at(s, side * (hole.w(s) + 2.2))
        c.text((q[0], q[1] + 0.5), "%.1f m" % h, 12, "middle", "#1e3a5f", "bold")


def draw_item(c, hole, it, detail):
    k = it["k"]
    if k in ("bumper", "riser", "knob", "dummy", "pond", "drum", "tunnel", "kicker"):
        at = hole.at(it["s"], it["off"])
    if k == "bumper":
        c.circle(at, it["r"], "#8d8d8d", INK, 1.2)
    elif k == "knob":
        c.circle(at, it["r"], "#7b5a3c", INK, 1.0, 'fill-opacity="0.75"')
    elif k == "riser":
        c.circle(at, it["r"], "#9b59b6", "#5e2b73", 1.5, 'fill-opacity="0.55" stroke-dasharray="3,2"')
    elif k == "sand":
        c.poly(band(hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1]), "#ecd9a0", "#b8964f", 1.0)
    elif k == "slider":
        a, b = hole.at(it["s"], it["off"][0]), hole.at(it["s"], it["off"][1])
        c.line([a, b], "#444444", 2.0, 'stroke-dasharray="4,3"')
        c.circle(a, it["r"], "none", "#444444", 1.0, 'stroke-dasharray="2,2"')
        c.circle(b, it["r"], "#444444", INK, 1.0)
    elif k == "dummy":
        c.circle(at, it["r"], "#c0841a", "#8a5a12", 1.5, 'fill-opacity="0.12" stroke-dasharray="5,3"')
        for j in range(3):
            ang = j * 2 * math.pi / 3 + 0.3
            tip = (at[0] + math.cos(ang) * it["r"], at[1] + math.sin(ang) * it["r"])
            c.line([at, tip], "#8a5a12", 3.0 if detail else 2.0)
        c.circle(at, 0.55, "#8a5a12", INK, 1.0)
    elif k == "pond":
        c.circle(at, it["r"], "#4f9fd8", "#2c6e9e", 1.5)
        if detail:
            for j in range(3):
                ang = j * 2.1 + 0.4
                f = (at[0] + math.cos(ang) * it["r"] * 0.5, at[1] + math.sin(ang) * it["r"] * 0.5)
                c.circle(f, 0.28, "#f39c12")
    elif k == "stream":
        c.poly(band(hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1]), "#7fcbe9", "#2c6e9e", 1.0, 'fill-opacity="0.9"')
        mid = (it["off"][0] + it["off"][1]) * 0.5
        s = it["s"][0] + 4
        while detail and s < it["s"][1] - 2:
            p, d = hole.at(s, mid), hole.dir(s)
            n = (-d[1], d[0])
            c.line([(p[0] - d[0] * 0.5 + n[0] * 0.6, p[1] - d[1] * 0.5 + n[1] * 0.6), (p[0] + d[0] * 0.4, p[1] + d[1] * 0.4),
                    (p[0] - d[0] * 0.5 - n[0] * 0.6, p[1] - d[1] * 0.5 - n[1] * 0.6)], "#1f5f8b", 1.6)
            s += 6
    elif k == "wheel":
        a, b = hole.at(it["s"] - 0.8, it["off"][0]), hole.at(it["s"] - 0.8, it["off"][1])
        b2, a2 = hole.at(it["s"] + 0.8, it["off"][1]), hole.at(it["s"] + 0.8, it["off"][0])
        c.poly([a, b, b2, a2], "#a0703a", INK, 1.5)
        for j in range(1, 6):
            u = j / 6.0
            off = it["off"][0] + (it["off"][1] - it["off"][0]) * u
            c.line([hole.at(it["s"] - 0.8, off), hole.at(it["s"] + 0.8, off)], INK, 1.0)
        # The axle, out past the fairway to its frame.
        c.line([hole.at(it["s"], it["off"][0] - 0.4), hole.at(it["s"], it["off"][1] + 0.6)], INK, 2.5)
    elif k == "drum":
        c.circle(at, it["r"], "#c0392b", INK, 1.5)
        c.circle(at, it["r"] * 0.6, "#f3dfb0", "none")
        if it.get("to"):
            to = hole.at(*it["to"])
            mid = ((at[0] + to[0]) / 2, (at[1] + to[1]) / 2)
            d = _unit((to[0] - at[0], to[1] - at[1]))
            bulge = (mid[0] + d[1] * 3.0, mid[1] - d[0] * 3.0)
            x0, y0 = c.p(at)
            x1, y1 = c.p(bulge)
            x2, y2 = c.p(to)
            c.add('<path d="M%.1f,%.1f Q%.1f,%.1f %.1f,%.1f" fill="none" stroke="#e67e22" stroke-width="2.4" stroke-dasharray="6,4"/>'
                  % (x0, y0, x1, y1, x2, y2))
            c.circle(to, 0.9, "none", "#e67e22", 2.0)
    elif k == "tunnel":
        tail = hole.at(*it["to"])
        # The dragon's body coils through the void between them (scenery).
        x0, y0 = c.p(at)
        x2, y2 = c.p(tail)
        cx, cz = (at[0] + tail[0]) / 2, (at[1] + tail[1]) / 2 + 10
        x1, y1 = c.p((cx, cz))
        c.add('<path d="M%.1f,%.1f Q%.1f,%.1f %.1f,%.1f" fill="none" stroke="#a93226" stroke-width="%.1f" stroke-opacity="0.35" stroke-linecap="round"/>'
              % (x0, y0, x1, y1, x2, y2, 2.4 * c.S))
        c.add('<path d="M%.1f,%.1f Q%.1f,%.1f %.1f,%.1f" fill="none" stroke="#a93226" stroke-width="2" stroke-dasharray="3,4"/>'
              % (x0, y0, x1, y1, x2, y2))
        c.circle(at, 1.6, "#a93226", INK, 1.5)
        c.circle(at, 0.7, "#111111")
        c.circle(tail, 1.1, "#d4ac0d", INK, 1.5)
        if detail:
            c.text((at[0] + 2.0, at[1] + 0.5), "MOUTH", 12, "start", "#7b241c", "bold")
            c.text((tail[0], tail[1] + 2.6), "TAIL", 12, "middle", "#7b241c", "bold")
    elif k == "boost":
        c.poly(band(hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1]), "#e74c3c", "#922b21", 1.0, 'fill-opacity="0.75"')
        for j in range(4):
            q = hole.at(it["s"][0] + (it["s"][1] - it["s"][0]) * (j + 0.5) / 4, (it["off"][0] + it["off"][1]) / 2)
            c.circle(q, 0.3, "#f9e79f")
    elif k == "ice":
        c.poly(band(hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1]), "#c0392b", "none", 0, 'fill-opacity="0.18"')
        s = it["s"][0] + 1.5
        while s < it["s"][1]:
            c.line([hole.at(s, it["off"][0] * 0.8), hole.at(s + 1.2, it["off"][0] * 0.4)], "#ffffff", 1.2, 'stroke-opacity="0.7"')
            s += 3.0
    elif k == "gwalls":
        # The gauntlet's bamboo walls: they stop fighters as well as balls.
        for side in (-1, 1):
            c.line([hole.at(s0, side * (hole.w(s0) + 0.25)) for s0 in [it["s"][0] + 0.5 * j for j in range(int((it["s"][1] - it["s"][0]) * 2) + 1)]],
                   "#3d5a12", 4.0)
    elif k == "gdummy":
        at = hole.at(it["s"], it["off"])
        c.circle(at, it["r"], "#c0841a", "#8a5a12", 1.5, 'fill-opacity="0.16" stroke-dasharray="5,3"')
        for j in range(3):
            ang = j * 2 * math.pi / 3 + (0.3 if it["spin"] > 0 else 0.9)
            tip = (at[0] + math.cos(ang) * it["r"], at[1] + math.sin(ang) * it["r"])
            c.line([at, tip], "#8a5a12", 3.0 if detail else 2.0)
        c.circle(at, 0.55, "#8a5a12", INK, 1.0)
        if detail:
            x, y = c.p(at)
            r = it["r"] * c.S + 6
            sweep = 1 if it["spin"] > 0 else 0
            c.add('<path d="M%.1f,%.1f A%.1f,%.1f 0 0 %d %.1f,%.1f" fill="none" stroke="#8a5a12" stroke-width="1.5" marker-end="url(#arr)"/>'
                  % (x + r, y, r, r, sweep, x, y + (r if sweep else -r)))
    elif k == "jump":
        # A kicker ramp: a wedge rising to a lip, and its flight to the landing.
        at = hole.at(it["s"], it["off"])
        d = hole.dir(it["s"])
        n = (-d[1], d[0])
        r = it["r"]
        back = (at[0] - d[0] * 2.0, at[1] - d[1] * 2.0)
        c.poly([(back[0] + n[0] * r, back[1] + n[1] * r), (at[0] + n[0] * r, at[1] + n[1] * r),
                (at[0] - n[0] * r, at[1] - n[1] * r), (back[0] - n[0] * r, back[1] - n[1] * r)], "#d4a35a", INK, 1.2)
        c.line([(at[0] + n[0] * r, at[1] + n[1] * r), (at[0] - n[0] * r, at[1] - n[1] * r)], "#7b241c", 3.0)
        mid = (back[0] * 0.5 + at[0] * 0.5, back[1] * 0.5 + at[1] * 0.5)
        c.line([(mid[0] - d[0] * 0.6 + n[0] * 0.6, mid[1] - d[1] * 0.6 + n[1] * 0.6), (mid[0] + d[0] * 0.4, mid[1] + d[1] * 0.4),
                (mid[0] - d[0] * 0.6 - n[0] * 0.6, mid[1] - d[1] * 0.6 - n[1] * 0.6)], "#7b241c", 1.6)
        to = hole.at(*it["to"])
        x0, y0 = c.p(at)
        x2, y2 = c.p(to)
        u = _unit((to[0] - at[0], to[1] - at[1]))
        m = ((at[0] + to[0]) / 2 + u[1] * 3.0, (at[1] + to[1]) / 2 - u[0] * 3.0)
        x1, y1 = c.p(m)
        c.add('<path d="M%.1f,%.1f Q%.1f,%.1f %.1f,%.1f" fill="none" stroke="#7b241c" stroke-width="2.2" stroke-dasharray="2,4"/>' % (x0, y0, x1, y1, x2, y2))
        c.circle(to, 1.2, "none", "#7b241c", 2.0, 'stroke-dasharray="3,2"')
    elif k == "wind":
        _wind_band(c, hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1], it["push"], detail)
        if it.get("src"):
            mid = (it["s"][0] + it["s"][1]) / 2
            _wind_dragon(c, hole.at(mid, -it["push"] * (hole.w(mid) + 2.0)))
    elif k == "mark":
        at = hole.at(it["s"], it["off"])
        c.circle(at, 0.9, "none", "#ffffff", 2.0)
        c.circle(at, 0.25, "#ffffff")
    elif k == "lip":
        c.poly(band(hole, it["s"][0], it["s"][1], it["off"][0], it["off"][1]), "#7b5a3c", "#5b3a1e", 1.0, 'fill-opacity="0.45"')
    elif k == "bowl":
        at = hole.at(it["s"], it["off"])
        for frac in (1.0, 0.66, 0.33):
            c.circle(at, it["r"] * frac, "none", "#1e3a5f", 1.0, 'stroke-dasharray="3,3"')
    elif k == "step":
        w = hole.w(it["s"])
        for d in (-0.4, 0.4):
            c.line([hole.at(it["s"] + d, -w), hole.at(it["s"] + d, w)], "#5b3a1e", 2.0)
    elif k == "kicker":
        w = hole.w(it["s"])
        c.line([hole.at(it["s"], -w), hole.at(it["s"], w)], "#1e3a5f", 3.0, 'stroke-dasharray="2,3"')


LEGEND = [
    ("tee", "Tee: four start in two rows"), ("cup", "Cup and flag"), ("brawl", "Where the fighting happens"),
    ("bumper", "Bumper (rock, lantern, bamboo)"), ("riser", "Riser"), ("slider", "Slider and its track"),
    ("sand", "Sand"), ("dummy", "Wooden dummy (mook_jong), arm sweep"), ("pond", "Koi pond (Splash: ball back, +1)"),
    ("stream", "Stream channel, flow arrows"), ("wheel", "Bamboo water wheel"), ("drum", "Taiko drum, hop line"),
    ("tunnel", "Dragon mouth, tail (ball only)"), ("beam", "Plank (no rails)"), ("kicker", "Crest or cascade: balls fly"),
    ("knob", "Spine knob (a mound)"), ("bank", "Banked hairpin, balustrade"), ("bowl", "Bowl feeding the cup"),
    ("step", "Tier step (green on two levels)"), ("gdummy", "Gauntlet: dummies in step, bamboo walls"), ("mark", "Pace mark"), ("jump", "Kicker ramp, lip and flight"), ("wind", "Wind dragon (jade) and its gust zone"), ("boost", "Firecracker strip (boost)"), ("ice", "Lacquered floor (slick)"), ("lip", "Lip ramp up to the mouth"),
]


def draw_legend(out, x, y, scale=9.0):
    out.append('<text x="%d" y="%d" font-size="15" font-weight="bold" fill="%s" %s>Legend</text>' % (x, y, INK, FONT))
    y += 14
    for kind, label in LEGEND:
        cx, cy = x + 14, y + 10
        if kind == "tee":
            out.append('<circle cx="%d" cy="%d" r="6" fill="#fff" stroke="%s"/>' % (cx, cy, INK))
        elif kind == "cup":
            out.append('<circle cx="%d" cy="%d" r="6" fill="#111"/><polygon points="%d,%d %d,%d %d,%d" fill="#d63031"/>'
                       % (cx, cy, cx, cy - 12, cx + 10, cy - 8, cx, cy - 4))
        elif kind == "brawl":
            out.append('<circle cx="%d" cy="%d" r="9" fill="#d63031" fill-opacity="0.08" stroke="#d63031" stroke-width="2" stroke-dasharray="5,3"/>' % (cx, cy))
        elif kind == "bumper":
            out.append('<circle cx="%d" cy="%d" r="7" fill="#8d8d8d" stroke="%s"/>' % (cx, cy, INK))
        elif kind == "riser":
            out.append('<circle cx="%d" cy="%d" r="7" fill="#9b59b6" fill-opacity="0.55" stroke="#5e2b73" stroke-dasharray="3,2"/>' % (cx, cy))
        elif kind == "slider":
            out.append('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#444" stroke-width="2" stroke-dasharray="4,3"/><circle cx="%d" cy="%d" r="6" fill="#444"/>'
                       % (cx - 12, cy, cx + 8, cy, cx + 8, cy))
        elif kind == "sand":
            out.append('<rect x="%d" y="%d" width="22" height="12" fill="#ecd9a0" stroke="#b8964f"/>' % (cx - 11, cy - 6))
        elif kind == "dummy":
            out.append('<circle cx="%d" cy="%d" r="10" fill="#c0841a" fill-opacity="0.12" stroke="#8a5a12" stroke-dasharray="4,2"/>' % (cx, cy))
            for j in range(3):
                a = j * 2.094 + 0.3
                out.append('<line x1="%d" y1="%d" x2="%.1f" y2="%.1f" stroke="#8a5a12" stroke-width="2.5"/>' % (cx, cy, cx + 10 * math.cos(a), cy + 10 * math.sin(a)))
        elif kind == "pond":
            out.append('<circle cx="%d" cy="%d" r="9" fill="#4f9fd8" stroke="#2c6e9e"/><circle cx="%d" cy="%d" r="2.5" fill="#f39c12"/>' % (cx, cy, cx + 3, cy - 2))
        elif kind == "stream":
            out.append('<rect x="%d" y="%d" width="24" height="12" fill="#7fcbe9" stroke="#2c6e9e"/><polyline points="%d,%d %d,%d %d,%d" fill="none" stroke="#1f5f8b" stroke-width="1.6"/>'
                       % (cx - 12, cy - 6, cx - 3, cy - 4, cx + 3, cy, cx - 3, cy + 4))
        elif kind == "wheel":
            out.append('<rect x="%d" y="%d" width="8" height="22" fill="#a0703a" stroke="%s"/>' % (cx - 4, cy - 11, INK))
        elif kind == "drum":
            out.append('<circle cx="%d" cy="%d" r="9" fill="#c0392b" stroke="%s"/><circle cx="%d" cy="%d" r="5" fill="#f3dfb0"/>' % (cx, cy, INK, cx, cy))
        elif kind == "tunnel":
            out.append('<circle cx="%d" cy="%d" r="8" fill="#a93226" stroke="%s"/><circle cx="%d" cy="%d" r="3" fill="#111"/><circle cx="%d" cy="%d" r="5" fill="#d4ac0d" stroke="%s"/>'
                       % (cx - 4, cy, INK, cx - 4, cy, cx + 10, cy, INK))
        elif kind == "beam":
            out.append('<rect x="%d" y="%d" width="24" height="9" fill="#b07a45" stroke="#6b4423"/>' % (cx - 12, cy - 4))
        elif kind == "kicker":
            out.append('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#1e3a5f" stroke-width="3" stroke-dasharray="2,3"/>' % (cx, cy - 10, cx, cy + 10))
        elif kind == "bank":
            out.append('<rect x="%d" y="%d" width="24" height="12" fill="#5b3a1e" fill-opacity="0.3"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#efe6d2" stroke-width="5"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="%s" stroke-width="1.2"/>'
                       % (cx - 12, cy - 6, cx - 12, cy - 7, cx + 12, cy - 7, cx - 12, cy - 7, cx + 12, cy - 7, INK))
        elif kind == "bowl":
            for r in (9, 6, 3):
                out.append('<circle cx="%d" cy="%d" r="%d" fill="none" stroke="#1e3a5f" stroke-dasharray="3,3"/>' % (cx, cy, r))
        elif kind == "step":
            out.append('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#5b3a1e" stroke-width="2"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#5b3a1e" stroke-width="2"/>'
                       % (cx - 3, cy - 10, cx - 3, cy + 10, cx + 3, cy - 10, cx + 3, cy + 10))
        elif kind == "boost":
            out.append('<rect x="%d" y="%d" width="22" height="12" fill="#e74c3c" fill-opacity="0.75" stroke="#922b21"/>' % (cx - 11, cy - 6))
        elif kind == "ice":
            out.append('<rect x="%d" y="%d" width="22" height="12" fill="#c0392b" fill-opacity="0.18" stroke="#c0392b"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#fff" stroke-width="1.5"/>' % (cx - 11, cy - 6, cx - 7, cy + 3, cx - 1, cy - 3))
        elif kind == "gdummy":
            out.append('<rect x="%d" y="%d" width="24" height="16" fill="none" stroke="#3d5a12" stroke-width="2"/>' % (cx - 12, cy - 8))
            for j in range(3):
                a = j * 2.094 + 0.3
                out.append('<line x1="%d" y1="%d" x2="%.1f" y2="%.1f" stroke="#8a5a12" stroke-width="2"/>' % (cx, cy, cx + 7 * math.cos(a), cy + 7 * math.sin(a)))
        elif kind == "jump":
            out.append('<polygon points="%d,%d %d,%d %d,%d %d,%d" fill="#d4a35a" stroke="%s"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#7b241c" stroke-width="3"/>'
                       % (cx - 12, cy - 7, cx + 4, cy - 7, cx + 4, cy + 7, cx - 12, cy + 7, INK, cx + 4, cy - 7, cx + 4, cy + 7))
        elif kind == "wind":
            out.append('<rect x="%d" y="%d" width="24" height="14" fill="#a9cce3" fill-opacity="0.5" stroke="#5d8aa8" stroke-dasharray="3,2"/><circle cx="%d" cy="%d" r="5" fill="#a3e4d7" stroke="#117a65" stroke-width="1.5"/><line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#2e5e80" stroke-width="1.8" marker-end="url(#wind)"/>'
                       % (cx - 6, cy - 7, cx - 10, cy, cx - 4, cy, cx + 12, cy))
        elif kind == "mark":
            out.append('<circle cx="%d" cy="%d" r="7" fill="#7fae5a" stroke="#fff" stroke-width="2"/>' % (cx, cy))
        elif kind == "lip":
            out.append('<rect x="%d" y="%d" width="22" height="12" fill="#7b5a3c" fill-opacity="0.45" stroke="#5b3a1e"/>' % (cx - 11, cy - 6))
        elif kind == "knob":
            out.append('<circle cx="%d" cy="%d" r="7" fill="#7b5a3c" fill-opacity="0.75" stroke="%s"/>' % (cx, cy, INK))
        out.append('<text x="%d" y="%d" font-size="13" fill="%s" %s>%s</text>' % (x + 34, y + 14, INK, FONT, label))
        y += 26
    # Height key.
    y += 6
    out.append('<text x="%d" y="%d" font-size="13" fill="%s" %s>Fairway colour = ground height</text>' % (x, y, INK, FONT))
    y += 8
    for j, h in enumerate([0, 1, 2, 3, 4, 5, 6]):
        out.append('<rect x="%d" y="%d" width="30" height="14" fill="%s"/>' % (x + j * 30, y, height_colour(h)))
        out.append('<text x="%d" y="%d" font-size="11" text-anchor="middle" fill="%s" %s>%d m</text>' % (x + j * 30 + 15, y + 28, INK, FONT, h))
    return y + 40


def scale_bar(out, x, y, S):
    out.append('<line x1="%d" y1="%d" x2="%.1f" y2="%d" stroke="%s" stroke-width="4"/>' % (x, y, x + 10 * S, y, INK))
    for k in (0, 5, 10):
        out.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" stroke="%s" stroke-width="2"/>' % (x + k * S, y - 6, x + k * S, y + 6, INK))
    out.append('<text x="%.1f" y="%d" font-size="13" fill="%s" %s>10 m (a fighter is about 1 m wide)</text>' % (x + 10 * S + 10, y + 5, INK, FONT))


def bounds(hole):
    xs, zs = [], []
    s = 0.0
    while s <= hole.L:
        for off in (-hole.w(s), hole.w(s)):
            q = hole.at(s, off)
            xs.append(q[0])
            zs.append(q[1])
        s += 1.0
    return min(xs), max(xs), min(zs), max(zs)


def hole_sheet(hole):
    W, legend_w = 1500, 330
    x0, x1, z0, z1 = bounds(hole)
    pad = 14.0
    S = min((W - legend_w - 40) / (x1 - x0 + 2 * pad), 820 / (z1 - z0 + 2 * pad))
    map_h = (z1 - z0 + 2 * pad) * S
    top = 120
    H = int(max(top + map_h + 70, top + 800))
    if getattr(hole, "inset", None):
        H = max(H, int(top + map_h + hole.inset["h"] + 60))
    c = Canvas(S, 20 + (pad - x0) * S, top + (pad - z0) * S)
    c.add('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (W, W, W, W))
    c.add('<!-- content height %d -->' % H)
    c.add('<defs><marker id="arr" markerWidth="8" markerHeight="8" refX="4" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="#8a5a12"/></marker><marker id="wind" markerWidth="7" markerHeight="7" refX="3.5" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 z" fill="#2e5e80"/></marker></defs>')
    c.add('<rect width="100%%" height="100%%" fill="#f6efe0"/><g transform="translate(0 %d)">' % ((W - H) // 2))
    c.add('<rect width="100%" height="100%" fill="#f6efe0"/>')
    c.add('<text x="20" y="38" font-size="26" font-weight="bold" fill="%s" %s>Hole %d: %s</text>' % (INK, FONT, hole.n, hole.title))
    hs = [hole.h(s) for s in range(int(hole.L) + 1)]
    widths = [hole.w(s) for s in range(int(hole.L) + 1)]
    c.add('<text x="20" y="64" font-size="15" fill="%s" %s>%.0f m of path, ground %.1f to %.1f m, fairway %.1f to %.0f m wide (tee box %.0f m). Built round: %s.</text>'
          % (INK, FONT, hole.L, min(hs), max(hs), 2 * min(widths), 2 * max(widths), 2 * hole.w(0), hole.main))
    c.add('<text x="20" y="86" font-size="14" font-style="italic" fill="#6b4f2a" %s>Mood: %s. Rough sketch, top-down; the camera looks from the bottom of the page.</text>' % (FONT, hole.mood))
    c.right = W - legend_w - 8
    draw_hole(c, hole, True)
    for s, off, label, dx, dz in hole.notes:
        q = hole.at(s, off)
        t = (q[0] + dx, q[1] + dz)
        if dx or dz:
            c.line([q, t], "#6b4f2a", 1.0, 'stroke-dasharray="2,2"')
        anchor = "middle" if abs(dx) < 3 else ("start" if dx > 0 else "end")
        _boxed(c, t, label, anchor)
    legend_end = draw_legend(c.out, W - legend_w + 10, top - 4)
    scale_bar(c.out, W - legend_w + 10, max(H - 30, legend_end + 20), S)
    if getattr(hole, "inset", None):
        _inset(c, hole, hole.inset)
    c.add('</g></svg>')
    return "\n".join(c.out)


def _inset(c, hole, spec):
    """A close-up of part of a hole (drawn again at a bigger scale, clipped),
    with an optional rhythm timeline beside it."""
    x0, y0 = spec["at"]
    w, h = spec["w"], spec["h"]
    centre = hole.at(spec["centre"])
    S = spec["scale"]
    c.add('<clipPath id="inset"><rect x="%d" y="%d" width="%d" height="%d"/></clipPath>' % (x0, y0, w, h))
    c.add('<rect x="%d" y="%d" width="%d" height="%d" fill="#efe6d2" stroke="%s" stroke-width="1.5"/>' % (x0, y0, w, h, INK))
    sub = Canvas(S, x0 + w / 2 - centre[0] * S, y0 + h / 2 - centre[1] * S)
    draw_hole(sub, hole, True)
    c.add('<g clip-path="url(#inset)">' + "\n".join(sub.out) + '</g>')
    c.add('<text x="%d" y="%d" font-size="14" font-weight="bold" fill="%s" %s>%s</text>' % (x0, y0 - 8, INK, FONT, spec["title"]))
    c.add('<line x1="%d" y1="%d" x2="%.1f" y2="%d" stroke="%s" stroke-width="3"/><text x="%.1f" y="%d" font-size="12" fill="%s" %s>5 m</text>'
          % (x0 + 10, y0 + h - 12, x0 + 10 + 5 * S, y0 + h - 12, INK, x0 + 16 + 5 * S, y0 + h - 8, INK, FONT))
    if "timeline" in spec:
        _timeline(c, spec["timeline"], x0 + w + 30, y0)


def _timeline(c, tl, x, y):
    """Each gauntlet dummy's open windows over two cycles, with the cue beats."""
    px = 52.0  # per second
    cycle, rows = tl["cycle"], tl["rows"]
    c.add('<text x="%d" y="%d" font-size="13" font-weight="bold" fill="%s" %s>Rhythm (two %.0f s cycles)</text>' % (x, y + 4, INK, FONT, cycle))
    y += 26
    for i, (name, opens) in enumerate(rows):
        ry = y + i * 30
        c.add('<text x="%d" y="%d" font-size="12" fill="%s" %s>%s</text>' % (x, ry + 14, INK, FONT, name))
        c.add('<rect x="%d" y="%d" width="%.0f" height="18" fill="#c0841a" fill-opacity="0.35"/>' % (x + 80, ry, 2 * cycle * px))
        for k in range(3):
            for a, b in opens:
                s0, s1 = a + k * cycle, b + k * cycle
                s0, s1 = max(0.0, s0), min(2 * cycle, s1)
                if s1 > s0:
                    c.add('<rect x="%.1f" y="%d" width="%.1f" height="18" fill="#7fae5a" stroke="#3d5a12"/>' % (x + 80 + s0 * px, ry, (s1 - s0) * px))
    by = y + len(rows) * 30 + 6
    for k in range(2):
        for b, label in tl["beats"]:
            bx = x + 80 + (b + k * cycle) * px
            c.add('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" stroke="%s" stroke-dasharray="2,2"/>' % (bx, y - 4, bx, by, INK))
            c.add('<text x="%.1f" y="%d" font-size="11" text-anchor="middle" fill="%s" %s>%s</text>' % (bx, by + 14, INK, FONT, label))
    for j in range(int(2 * cycle) + 1):
        c.add('<text x="%.1f" y="%d" font-size="10" text-anchor="middle" fill="#6b4f2a" %s>%d s</text>' % (x + 80 + j * px, by + 30, FONT, j))
    c.add('<rect x="%d" y="%d" width="14" height="10" fill="#7fae5a" stroke="#3d5a12"/><text x="%d" y="%d" font-size="12" fill="%s" %s>arms up: open</text>'
          % (x + 80, by + 42, x + 98, by + 51, INK, FONT))
    c.add('<rect x="%d" y="%d" width="14" height="10" fill="#c0841a" fill-opacity="0.35"/><text x="%d" y="%d" font-size="12" fill="%s" %s>arms whirling: bats balls back, strikes fighters</text>'
          % (x + 200, by + 42, x + 218, by + 51, INK, FONT))
    for j, line in enumerate(tl["notes"]):
        c.add('<text x="%d" y="%d" font-size="12" fill="%s" %s>%s</text>' % (x, by + 76 + j * 17, INK, FONT, line))


def _boxed(c, t, label, anchor):
    x, y = c.p(t)
    w = 6.6 * len(label) + 10
    bx = x - w / 2 if anchor == "middle" else (x if anchor == "start" else x - w)
    bx = max(8.0, min(bx, getattr(c, "right", 1e9) - w))  # kept on the sheet, clear of the legend
    c.add('<rect x="%.1f" y="%.1f" width="%.1f" height="20" rx="4" fill="#fffaf0" fill-opacity="0.92" stroke="#6b4f2a" stroke-width="0.8"/>' % (bx, y - 14, w))
    c.text((bx + w / 2, y + 1), label, 12, "middle", raw=True)


def overview(holes):
    S = 4.6
    cols, cell_w = 3, 0
    boxes = [bounds(h) for h in holes]
    cell_w = max(b[1] - b[0] for b in boxes) * S + 60
    cell_h = max(b[3] - b[2] for b in boxes) * S + 110
    W = int(cols * cell_w + 40)
    rows = (len(holes) + cols - 1) // cols
    H = int(130 + rows * cell_h + 60)
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (W, W, W, W),
           '<!-- content height %d -->' % H,
           '<defs><marker id="wind" markerWidth="7" markerHeight="7" refX="3.5" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 z" fill="#2e5e80"/></marker></defs>',
           '<rect width="100%%" height="100%%" fill="#f6efe0"/><g transform="translate(0 %d)">' % ((W - H) // 2),
           '<rect width="100%" height="100%" fill="#f6efe0"/>',
           '<text x="20" y="40" font-size="30" font-weight="bold" fill="%s" %s>Golf-Fu course redesign: all six holes at the same scale</text>' % (INK, FONT)]
    total = sum(h.L for h in holes)
    out.append('<text x="20" y="72" font-size="18" fill="%s" %s>%.0f m of path in all; no time limits (a hole ends when a ball drops). Colour: ground height (green low, ochre high); white balls: the tee; flag: the cup. Icons as in each hole sheet.</text>'
               % (INK, FONT, total))
    for i, (h, b) in enumerate(zip(holes, boxes)):
        col, row = i % cols, i // cols
        cx = 20 + col * cell_w + 20
        cy = 130 + row * cell_h + 50
        c = Canvas(S, cx - b[0] * S, cy - b[2] * S)
        draw_hole(c, h, False)
        out.append('<text x="%.0f" y="%.0f" font-size="20" font-weight="bold" fill="%s" %s>%d. %s</text>' % (cx, cy - 26, INK, FONT, h.n, h.title))
        out.append('<text x="%.0f" y="%.0f" font-size="15" fill="%s" %s>%.0f m: %s</text>' % (cx, cy - 6, INK, FONT, h.L, h.main))
        out.extend(c.out)
    scale_bar(out, 30, H - 25, S)
    out.append('</g></svg>')
    return "\n".join(out)


def main():
    holes = []
    bad = False
    for d in HOLES:
        d.setdefault("width", 4.5)
        h = Hole(d)
        problems = h.check() + furniture_problems(h)
        print("%d %-14s %5.0f m  %s" % (h.n, h.title, h.L, "ok" if not problems else "; ".join(problems)))
        bad = bad or bool(problems)
        for beam in getattr(h, "beams", []):
            a, b = h.beam_ends(beam)
            print("   beam s %.0f->%.0f: %.1f m long, saves %.0f m of path, climbs %.1f m"
                  % (beam["s"][0], beam["s"][1], math.dist(a, b), beam["s"][1] - beam["s"][0] - math.dist(a, b), h.h(beam["s"][1]) - h.h(beam["s"][0])))
        for it in h.items:
            if it["k"] in ("drum", "jump") and it.get("to"):
                hop = hop_report(h, it, it.get("win", 15.0))
                if hop:
                    print("   " + it["k"] + " s %.0f: %.2f s in the air, climbs %.1f m, lands %.1f-%.1f m on at %.1f-%.1f m/s"
                          % (it["s"], hop["time"], hop["climb"], hop["near"], hop["far"], hop["vmin"], hop["vmax"]))
        for lane in getattr(h, "lanes", []):
            s, off, r = lane
            print("   quiet lane at s %.0f: %.1f m between the row and the rail" % (s, h.w(s) - abs(off) - r))
        holes.append(h)
    os.makedirs(OUT, exist_ok=True)
    files = []
    for h in holes:
        name = os.path.join(OUT, "hole-%d-%s.svg" % (h.n, h.id.replace("_", "-")))
        open(name, "w").write(hole_sheet(h))
        files.append((name, 1500))
    name = os.path.join(OUT, "overview.svg")
    open(name, "w").write(overview(holes))
    files.append((name, int(open(name).read().split('width="')[1].split('"')[0])))
    if sys.platform == "darwin":
        for name, size in files:
            subprocess.run(["qlmanage", "-t", "-s", str(size), "-o", OUT, name], capture_output=True)
            png = name + ".png"
            if os.path.exists(png):
                final = name[:-4] + ".png"
                os.replace(png, final)
                # The SVG is square (qlmanage draws square thumbnails), the content in its
                # middle; sips crops round the middle.
                height = int(open(name).read().split("content height ")[1].split(" ")[0])
                subprocess.run(["sips", "-c", str(height), str(size), final], capture_output=True)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
