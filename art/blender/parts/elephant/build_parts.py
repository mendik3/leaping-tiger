"""Lao Heffalump (elephant): outfit details and the detailed palm-frond Club.

    blender -b --python art/blender/parts/elephant/build_parts.py [-- --fit <body.glb>]

"An elephant never forgets who pushed first." The serene, music-loving elder in a
straw hat; longest reach, slowest charge. Element: rain and monsoon. Exports
assets/fighters/parts/elephant_acc.glb and elephant_club.glb (+ .json manifests).

Fitted by ray-casting onto --fit (default: the game's Blender body if there is one,
else the code model exported by tools/export_code_model.gd). The code model
(client.gd _build_elephant): r 0.7, h 2.24, head centre (0, 1.876, 0) radius 0.56,
the straw hat's brim at (0, 2.324, 0.028) radius 0.896 rising 0.392 to its tip, the
ochre robe, the sash at y 0.851. Attach points: torso, head, wrist_l, wrist_r.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from mathutils import Matrix, Vector  # noqa: E402

import parts_kit as P  # noqa: E402

K = P.K
HERE = os.path.dirname(os.path.abspath(__file__))
ANIMAL = "elephant"
R, H, REACH = P.dims("heavy", 1.18)
ARM = 0.36
C = Vector((0, 1.876, 0))
HR = 0.56
BRIM = Vector((0, C.y + HR * 0.8, HR * 0.05))
BRIM_R = HR * 1.6
HAT_H = HR * 0.7


def materials():
    return {
        "drop": K.mat("rain_glass", "6fb7e0", 0.2),
        "drop_dark": K.mat("rain_deep", "3b7fb5", 0.3),
        "cord": K.mat("cord_indigo", "2f4a7a", 0.85),
        "bamboo": K.mat("bamboo", "c9b46a", 0.6),
        "bamboo_node": K.mat("bamboo_node", "8e7a3a", 0.6),
        "ink": K.mat("ink", "2a211b", 0.5),
        "red": K.mat("tassel_red", "c23a2a", 0.8),
        "bead": K.mat("bead_wood", "7a4a26", 0.55),
        "bronze": K.mat("bronze", "b98a45", 0.4),
        "stem": K.mat("frond_stem", "8a6a3a", 0.7),
        "fibre": K.mat("frond_fibre", "c9a36a", 0.9),
        "leaf": K.mat("leaf", "4f9a3a", 0.7),
        "leaf_light": K.mat("leaf_light", "6bb84a", 0.7),
        "midrib": K.mat("midrib", "3a6a2a", 0.7),
    }


def drop(bm, at, size, up=(0, 1, 0)):
    """A raindrop: round below, drawn to a point above."""
    u = Vector(up).normalized()
    K.sphere(bm, at, size, 8, 5)
    P.cone(bm, at + u * size * 0.3, at + u * size * 2.1, size * 0.93, sides=8)


def hat_drops(S, m, fit):
    """Rain charms: glass raindrops on indigo cords round the straw hat's brim, and an
    indigo band round the crown. They sway as he walks (the monsoon on his hat)."""
    g = S.group("hat_rain", "head", "raindrop charms on cords round the hat brim: the monsoon (element)")
    # The crown band: where the cone is a little above the brim.
    y = BRIM.y + HAT_H * 0.18
    rad = BRIM_R * (1 - 0.18) + BRIM_R * 0.04 * 0.18
    P.band(g.bm(m["cord"]), (0, y, BRIM.z), (0, 1, 0), rad + 0.008, 0.06, segs=20, thick=0.018)
    for i in range(7):
        a = 2 * math.pi * (i + 0.5) / 7 + 0.2
        top = Vector((math.cos(a) * BRIM_R * 0.92, BRIM.y - 0.01, BRIM.z + math.sin(a) * BRIM_R * 0.92))
        length = 0.13 + 0.05 * (i % 2)
        at = top + Vector((0, -length, 0))
        K.tube(g.bm(m["cord"]), top, at + Vector((0, 0.03, 0)), 0.007, 0.007, 4)
        drop(g.bm(m["drop"] if i % 2 else m["drop_dark"]), at, 0.032)


def flute(S, m, fit):
    """A bamboo dizi tucked through his sash at the back, a red tassel swinging from it:
    the old master's music (Monsoon Trumpet)."""
    g = S.group("flute", "torso", "a bamboo flute tucked in the sash, red tassel: the music-lover")
    p, n = fit.surface((0, 0.86, 0), (-0.75, 0, 0.66), 0.035)
    d = Vector((0.82, 0.5, 0.25)).normalized()
    a, b = p - d * 0.34, p + d * 0.34
    P.loft(g.bm(m["bamboo"]), [(a, 0.03, 0.03), (b, 0.028, 0.028)], sides=10)
    for t in (0.04, 0.45, 0.96):
        q = a.lerp(b, t)
        P.band(g.bm(m["bamboo_node"]), q, d, 0.03, 0.025, segs=10, thick=0.008)
    for k in range(6):  # finger holes, facing out
        q = a.lerp(b, 0.55 + k * 0.065) + n * 0.027
        K.disc(g.bm(m["ink"]), q, n, (0.009, 0.009, 0.004), 6, 3)
    K.disc(g.bm(m["ink"]), a.lerp(b, 0.2) + n * 0.027, n, (0.012, 0.012, 0.004), 6, 3)
    tt = a + d * 0.02
    K.tube(g.bm(m["red"]), tt, tt + Vector((0, -0.08, 0)), 0.006, 0.006, 4)
    K.sphere(g.bm(m["red"]), tt + Vector((0, -0.08, 0)), 0.02, 6, 4)
    P.cone(g.bm(m["red"]), tt + Vector((0, -0.08, 0)), tt + Vector((0, -0.2, 0)), 0.03, sides=6)


def beads(S, m, fit):
    """Wooden bead bracelets with one rain-glass bead each: calm counted breaths."""
    for side, s in ((-1, "l"), (1, "r")):
        g = S.group(f"beads_{s}", f"wrist_{s}", "wooden prayer-bead bracelets with a raindrop bead: the serene elder")
        at = fit.points[f"wrist_{s}"]
        _, down = P.arm_frame(side, R, H, ARM)
        rad = P.fit_radius(fit, at, down) + 0.012
        side_v = down.cross(Vector((0, 0, 1))).normalized()
        for i in range(12):
            d = (Matrix.Rotation(2 * math.pi * i / 12, 3, down) @ side_v).normalized()
            q = at + d * rad
            if i == 3:
                K.sphere(g.bm(m["drop"]), q, 0.034, 8, 5)
            else:
                K.sphere(g.bm(m["bead"]), q, 0.027, 6, 4)


def chime(S, m, fit):
    """A little bronze rain-chime hung from the sash at his right hip: a bell and three
    raindrop pendants that ring as he walks (music and rain)."""
    g = S.group("rain_chime", "torso", "a bronze bell with raindrop pendants: music and monsoon together")
    hang, n = fit.surface((0, 0.8, 0), (math.sin(0.8), 0, -math.cos(0.8)), 0.04)
    bell = hang + Vector((0, -0.12, 0)) + n * 0.03
    K.tube(g.bm(m["cord"]), hang, bell + Vector((0, 0.06, 0)), 0.008, 0.008, 4)
    P.loft(g.bm(m["bronze"]), [(bell + Vector((0, 0.06, 0)), 0.02, 0.02), (bell + Vector((0, 0.03, 0)), 0.045, 0.045),
                               (bell + Vector((0, -0.04, 0)), 0.06, 0.06)], sides=10, caps=(True, True))
    for k in range(3):
        a = 2 * math.pi * k / 3
        top = bell + Vector((math.cos(a) * 0.035, -0.04, math.sin(a) * 0.035))
        at = top + Vector((0, -0.08 - 0.03 * k, 0))
        K.tube(g.bm(m["cord"]), top, at + Vector((0, 0.025, 0)), 0.005, 0.005, 4)
        drop(g.bm(m["drop"]), at, 0.022)


def build_acc(S, m, fit):
    hat_drops(S, m, fit)
    flute(S, m, fit)
    beads(S, m, fit)
    chime(S, m, fit)


# --- Club -------------------------------------------------------------------------------

def club(S, m):
    """A big palm frond: a fibre-wrapped grip, a stem that arches a little, leaflets
    fanning out both sides with their midribs and split tips, and a few raindrops
    beaded on them (monsoon)."""
    stem = S.group("frond_stem", "Club", "the frond's stem, arching a little")
    pts = []
    for i in range(9):
        t = i / 8
        z = 0.06 - (REACH - 0.06) * t
        pts.append(Vector((0, 0.06 * math.sin(math.pi * t * 0.9), z)))
    P.loft(stem.bm(m["stem"]), [(p, 0.05 - 0.034 * i / 8, 0.045 - 0.03 * i / 8) for i, p in enumerate(pts)], sides=8)
    grip = S.group("frond_grip", "Club", "fibre-wrapped grip with an indigo cord")
    P.loft(grip.bm(m["fibre"]), [((0, 0, 0.07), 0.06, 0.056), ((0, 0.004, -0.3), 0.058, 0.054)], sides=10)
    for z in (0.03, -0.12, -0.27):
        P.band(grip.bm(m["cord"]), (0, 0.002, z), (0, 0, 1), 0.06, 0.03, segs=10, thick=0.012)
    leaves = S.group("frond_leaves", "Club", "leaflets with midribs, alternating shades")
    drops = S.group("frond_rain", "Club", "raindrops beaded on the leaflets (monsoon)")
    n = 11
    for i in range(n):
        t = i / (n - 1)
        z0 = -0.42 - t * (REACH - 0.62)
        base = Vector((0, 0.06 * math.sin(math.pi * (-z0 / REACH) * 0.9), z0))
        length = min(0.38 + 0.4 * math.sin(math.pi * (0.15 + 0.75 * t)), (REACH + z0) / 0.8)
        for side in (-1, 1):
            ang = 0.62 - 0.15 * t
            d = Vector((side * math.sin(ang), 0, -math.cos(ang)))
            fs = (0, 0.15, 0.35, 0.55, 0.75, 0.9, 1.0)
            lp = [base + d * length * f + Vector((0, -0.12 * f * f, 0)) for f in fs]
            mat = m["leaf"] if (i + (side > 0)) % 2 else m["leaf_light"]
            K.ribbon(leaves.bm(mat), lp, [0.02, 0.07, 0.085, 0.08, 0.06, 0.035, 0.004], normal_hint=(0, 1, 0),
                     thick=0.01)
            K.ribbon(leaves.bm(m["midrib"]), [q + Vector((0, 0.008, 0)) for q in lp[:5]], [0.012, 0.01, 0.009, 0.007, 0.004],
                     normal_hint=(0, 1, 0), thick=0.01)
            if (i + (side > 0)) % 3 == 0:
                q = lp[3] + Vector((0, 0.03, 0))
                K.sphere(drops.bm(m["drop"]), q, 0.024, 8, 5)
    # The tip leaflet straight on.
    tipb = pts[-1] + Vector((0, 0, 0.32))
    lp = [tipb + Vector((0, -0.02 * f, -0.32 * f)) for f in (0, 0.25, 0.5, 0.75, 1.0)]
    K.ribbon(leaves.bm(m["leaf"]), lp, [0.03, 0.08, 0.08, 0.05, 0.004], normal_hint=(0, 1, 0), thick=0.01)


def main():
    P.run_acc(ANIMAL, HERE, P.code_points(R, H, ARM, C), build_acc, materials)
    P.run_club(ANIMAL, HERE, club, REACH, "frond", materials)


main()
