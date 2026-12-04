"""Master Bao (panda): small accessories and the detailed bamboo Club.

    blender -b --python art/blender/parts/panda/build_parts.py [-- --fit <body.glb>]

"Fight first. Snack after. Snack during." The jolly, dumpling-loving master; longer
parry window. Element: bamboo and wind. His body, face, robe, mala, headband and the
bun in his paw are the modeler's (model-panda, art/blender/fighters/panda.py); these
are only the small extras on top and the Club. Exports
assets/fighters/parts/panda_acc.glb and panda_club.glb (+ .json manifests).

Fitted by ray-casting onto --fit (default: the game's Blender body
assets/fighters/panda.glb): head centre (0, 1.63, 0) radius 0.602, the low sumo
sash from y 0.27 to 0.49 knotted at the front-left. Attach points torso, head,
wrist_l, wrist_r as the heavy bodies have them (placed by the same rule where the
body has none yet).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from mathutils import Matrix, Vector  # noqa: E402

import parts_kit as P  # noqa: E402

K = P.K
HERE = os.path.dirname(os.path.abspath(__file__))
ANIMAL = "panda"
R, H, REACH = P.dims("heavy")
ARM = 0.36
C = Vector((0, 1.63, 0))
HR = 0.602


def materials():
    return {
        "steamer": K.mat("steamer_bamboo", "d9b26a", 0.8),
        "steamer_dark": K.mat("steamer_weave", "a27c3c", 0.8),
        "bun": K.mat("bun", "fbf3e2", 0.7),
        "jade": K.mat("jade", "3f9a6c", 0.4),
        "jade_light": K.mat("jade_light", "8fd3a8", 0.4),
        "red": K.mat("tassel_red", "c23a2a", 0.8),
        "lacquer": K.mat("chopstick_lacquer", "8e2b22", 0.4),
        "gold": K.mat("gold", "e0b84e", 0.35),
        "green": K.mat("bamboo", "86b543", 0.6),
        "node": K.mat("bamboo_node", "5e8c2c", 0.6),
        "leaf": K.mat("leaf", "a3d45a", 0.7),
        "grip": K.mat("grip", "e9dcc0", 0.9),
        "band": K.mat("grip_band", "b5442e", 0.8),
        "wind": K.mat("wind_ribbon", "dff2e4", 0.8),
    }


def steamer(S, m, fit):
    """A little bamboo dim-sum steamer hung on his sash at the right hip, lid ajar and a
    bun peeking out: snack during."""
    g = S.group("steamer", "torso", "a dim-sum steamer at his hip, a bun peeking out: 'snack during'")
    hang, n = fit.surface((0, 0.44, 0), (1, 0, -0.35), 0.02)
    c = hang + n * 0.14 + Vector((0, -0.12, 0))
    up = Vector((0, 1, 0))
    P.loft(g.bm(m["steamer"]), [(c - up * 0.06, 0.14, 0.14), (c + up * 0.05, 0.14, 0.14)], sides=16)
    for y in (-0.05, 0.04):
        P.band(g.bm(m["steamer_dark"]), c + up * y, up, 0.14, 0.022, segs=16, thick=0.01)
    lid = c + up * 0.075
    lm = Matrix.Translation(lid) @ Matrix.Rotation(0.3, 4, "Z")
    P.transformed(g.bm(m["steamer"]), lambda b: P.loft(b, [((0, -0.015, 0), 0.15, 0.15), ((0, 0.02, 0), 0.12, 0.12),
                                                           ((0, 0.04, 0), 0.05, 0.05)], sides=16), lm)
    P.transformed(g.bm(m["steamer_dark"]), lambda b: K.sphere(b, (0, 0.05, 0), 0.025, 8, 5), lm)
    # The bun under the lifted lid's low side.
    K.ellipsoid(g.bm(m["bun"]), c + up * 0.06 + Vector((-0.06, 0, -0.03)), (0.07, 0.045, 0.07), segs=12, rings=6)
    K.tube(g.bm(m["red"]), c + up * 0.05 - n * 0.13, hang, 0.009, 0.009, 4)


def charm(S, m, fit):
    """A jade charm on the sash at the front-right: a bamboo leaf over a wind swirl, a
    red tassel below (the element)."""
    g = S.group("jade_charm", "torso", "jade bamboo-leaf and wind-swirl charm, red tassel (element: bamboo, wind)")
    a = 0.45
    hang, n = fit.surface((0, 0.42, 0), (math.sin(a), 0, -math.cos(a)), 0.035)
    disc_c = hang + Vector((0, -0.04, 0)) + n * 0.03
    K.disc(g.bm(m["jade"]), disc_c, n, (0.07, 0.07, 0.02), 14, 4)
    xf = P.upright(disc_c, n)
    swirl = []
    for i in range(10):
        t = i / 9
        ang = 0.3 + t * 4.2
        rr = 0.012 + 0.04 * t
        swirl.append(xf @ Vector((math.cos(ang) * rr, math.sin(ang) * rr, 0.014)))
    for i in range(9):
        K.tube(g.bm(m["jade_light"]), swirl[i], swirl[i + 1], 0.006, 0.006, 4)
    leaf = [(0.0, -0.05), (0.025, -0.01), (0.03, 0.03), (0.0, 0.08), (-0.03, 0.03), (-0.025, -0.01)]
    P.plate(g.bm(m["jade_light"]), leaf, 0.012, xf @ Matrix.Translation((0.0, 0.07, 0.006)) @ Matrix.Rotation(0.4, 4, "Z"))
    K.tube(g.bm(m["red"]), hang, disc_c + Vector((0, 0.07, 0)), 0.007, 0.007, 4)
    K.sphere(g.bm(m["red"]), disc_c + Vector((0, -0.08, 0)) + n * 0.005, 0.018, 6, 4)
    P.cone(g.bm(m["red"]), disc_c + Vector((0, -0.08, 0)) + n * 0.005, disc_c + Vector((0, -0.17, 0)) + n * 0.005,
           0.028, sides=6)


def chopsticks(S, m, fit):
    """A pair of lacquered chopsticks tucked behind his right ear, like a pencil: always
    ready for a snack. Gold tips, and they read as two little antennae from above."""
    g = S.group("chopsticks", "head", "chopsticks tucked behind the ear: always ready for a snack")
    for k, off in enumerate((-0.025, 0.025)):
        base = C + Vector((0.52, 0.3 + off, 0.02))
        d = Vector((0.12 + 0.05 * k, 0.45, -1)).normalized()
        a, b = base - d * 0.2, base + d * 0.26
        K.tube(g.bm(m["lacquer"]), a, b.lerp(a, 0.2), 0.016, 0.012, 6)
        K.tube(g.bm(m["gold"]), b.lerp(a, 0.2), b, 0.012, 0.008, 6)


def build_acc(S, m, fit):
    steamer(S, m, fit)
    charm(S, m, fit)
    chopsticks(S, m, fit)


# --- Club -------------------------------------------------------------------------------

def club(S, m):
    """The bamboo staff: four culms swelling at their nodes and tapering to a cut tip, a
    cloth-wrapped grip with red bands, a red tassel and a dumpling charm under the grip,
    leaf sprigs, and a pale wind ribbon tied near the tip streaming back."""
    segs = 4
    z0, z1 = 0.06, -REACH
    seg = (z0 - z1) / segs
    culm = S.group("bamboo", "Club", "four culms with swelling nodes and a cut tip")
    for i in range(segs):
        a = z0 - seg * i
        b = a - seg
        rad = 0.088 - 0.006 * i

        def prof(t, rad=rad):
            return rad * (1.0 - 0.06 * math.sin(math.pi * t)) + 0.012 * max(0.0, (t - 0.9) / 0.1) ** 2

        K.lathe(culm.bm(m["green"]), a, b + 0.012, prof, sides=12, rings=6, caps=(i == segs - 1))
        if i < segs - 1:
            K.lathe(culm.bm(m["node"]), b + 0.022, b - 0.022, lambda t, rad=rad: rad + 0.016 * math.sin(math.pi * t) + 0.004,
                    sides=12, rings=3, caps=False)
    rad = 0.088 - 0.006 * (segs - 1)
    K.lathe(culm.bm(m["node"]), z1 + 0.03, z1, lambda t: rad + 0.006, sides=12, rings=1, caps=False)
    K.disc(culm.bm(m["node"]), (0, 0, z1 + 0.003), (0, 0, -1), (rad * 0.7, rad * 0.7, 0.004), 12, 3)
    grip = S.group("bamboo_grip", "Club", "cloth-wrapped grip, red bands, tassel and dumpling charm")
    K.lathe(grip.bm(m["grip"]), 0.07, -0.31, lambda t: 0.099 + 0.004 * math.sin(t * math.pi * 14), sides=12, rings=21,
            caps=True)
    for z in (-0.04, -0.16, -0.28):
        K.lathe(grip.bm(m["band"]), z + 0.014, z - 0.014, lambda t: 0.106, sides=12, rings=1, caps=False)
    knot = Vector((0, -0.1, 0.05))
    K.sphere(grip.bm(m["band"]), knot, 0.022, 6, 4)
    K.tube(grip.bm(m["band"]), knot, knot + Vector((0, -0.09, 0.02)), 0.006, 0.006, 4)
    K.sphere(grip.bm(m["band"]), knot + Vector((0, -0.09, 0.02)), 0.02, 6, 4)
    P.cone(grip.bm(m["band"]), knot + Vector((0, -0.09, 0.02)), knot + Vector((0, -0.21, 0.03)), 0.032, sides=6)
    dump = knot + Vector((0.04, -0.06, 0.0))
    K.tube(grip.bm(m["band"]), knot, dump + Vector((0, 0.03, 0)), 0.005, 0.005, 4)
    K.ellipsoid(grip.bm(m["bun"]), dump, (0.035, 0.028, 0.035), segs=10, rings=6)
    P.cone(grip.bm(m["bun"]), dump + Vector((0, 0.015, 0)), dump + Vector((0, 0.04, 0)), 0.02, sides=6)
    leaves = S.group("bamboo_leaves", "Club", "sprigs of leaves off two nodes")
    for (zz, side, up) in ((z0 - seg * 3, 1, 0.3), (z0 - seg * 2, -1, 0.5)):
        base = Vector((side * 0.075, 0.02, zz))
        tip = base + Vector((side * 0.16, 0.05 + up * 0.08, -0.12))
        K.tube(leaves.bm(m["node"]), base - Vector((side * 0.03, 0, 0)), tip, 0.016, 0.009, 6)
        for k, (dx, dz, ln) in enumerate(((0.12, -0.2, 0.3), (0.2, 0.02, 0.26), (0.02, -0.26, 0.24))):
            d = Vector((side * dx, 0.02 + 0.04 * k, dz)).normalized()
            fs = (0, 0.12, 0.3, 0.5, 0.7, 0.88, 1.0)
            pts = [tip + d * ln * f + Vector((0, -0.07 * f * f, 0)) for f in fs]
            K.ribbon(leaves.bm(m["leaf"]), pts, [0.012, 0.05, 0.07, 0.068, 0.05, 0.026, 0.004], normal_hint=(0, 1, 0),
                     thick=0.008)
    wind = S.group("wind_ribbon", "Club", "a pale ribbon tied near the tip, streaming back: wind (element)")
    tz = -REACH + 0.42
    P.band(wind.bm(m["wind"]), (0, 0, tz), (0, 0, 1), rad + 0.004, 0.035, segs=12, thick=0.012)
    for k, ph in ((0, 0.0), (1, 1.6)):
        pts = []
        for i in range(7):
            t = i / 6
            pts.append(Vector((0.03 + 0.03 * k + 0.05 * math.sin(t * 5 + ph) * t, 0.07 + 0.04 * t + 0.02 * k,
                               tz + 0.02 + t * (0.55 - 0.12 * k))))
        K.ribbon(wind.bm(m["wind"]), pts, [0.04, 0.045, 0.045, 0.04, 0.035, 0.03, 0.006], normal_hint=(1, 0.3, 0),
                 thick=0.008)


def main():
    P.run_acc(ANIMAL, HERE, P.code_points(R, H, ARM, C), build_acc, materials)
    P.run_club(ANIMAL, HERE, club, REACH, "bamboo", materials)


main()
