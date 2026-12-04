"""Lady Lotus, the crane ("I need only one leg to beat you."): outfit details and the rod.

    blender -b --python art/blender/parts/crane/build_parts.py -- [--render <dir> --proxies <dir>]

A graceful dancer-sage; element: lotus petals and wind.
  acc_lotus_pin    Body        a full lotus (pink outer petals, blush inner petals, a gold
                               seed pod) on a gold hairpin with two jade drops that dangle.
  acc_scarf        Body        pale silk collar with a gold edge, a knot, a jade bi-disc on
                               a red cord and a red tassel.
  acc_scarf_tail   wiggle_scarf  the trailing silk end with a pink hem: the wind.
  acc_petal_skirt  Body        a skirt of lotus-petal panels under the sash, pink and blush.
  acc_anklet_r     leg_r       one gold anklet with a lotus bead, on the leg she stands on.
  prop_fan         wing_r      a half-open silk fan painted with a lotus (Wing Fan).
Club: navy lacquer rod with gold windings, cork grip with gold checks, a wooden reel,
a silk wind-ribbon at the grip, and a lotus-bud bobber.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import parts_common as P  # noqa: E402
from mathutils import Vector  # noqa: E402

K = P.K
R, H, REACH = P.R, P.H, P.REACH

BY = H * 0.36
HR = R * 0.38
HEAD = Vector((0, H * 1.1, -R * 0.8))
NECK_BASE = Vector((0, BY + R * 0.85, -R * 0.35))
NECK_MID = Vector((0, H * 0.86, -R * 0.55))
SCARF = NECK_BASE.lerp(NECK_MID, 0.4)


def mats():
    return {
        "petal": K.mat("petal_pink", "f29abb", 0.7),
        "blush": K.mat("petal_blush", "fbd6e4", 0.7),
        "deep": K.mat("petal_deep", "d9658f", 0.7),
        "pod": K.mat("lotus_pod", "f2d04a", 0.6),
        "gold": K.mat("gold", "e0b84e", 0.35),
        "jade": K.mat("jade", "4fa07a", 0.35),
        "silk": K.mat("silk_blue", "a9c4dc", 0.75),
        "red": K.mat("cord_red", "d42a2a", 0.7),
        "paper": K.mat("fan_silk", "fbf4e6", 0.8),
        "wood": K.mat("dark_wood", "5a3a22", 0.6),
        "leaf": K.mat("lotus_leaf", "5f9a52", 0.7),
    }


def lotus(get_outer, get_inner, get_pod, c, up, size, outer=6, inner=5):
    """A lotus at c opening toward up: outer and inner rings of petals and a seed pod."""
    up = Vector(up).normalized()
    x, y, _ = P._frame(up, (0, 0, -1))
    for k in range(outer):
        a = 2 * math.pi * k / outer
        rad = x * math.cos(a) + y * math.sin(a)
        d = (rad * 0.75 + up * 0.65).normalized()
        n = (up - d * d.dot(up)).normalized()
        P.petal(get_outer, c + rad * size * 0.12, c + d * size, size * 0.5, n, curl=size * 0.12, thick=0.008, n=4)
    for k in range(inner):
        a = 2 * math.pi * (k + 0.5) / inner
        rad = x * math.cos(a) + y * math.sin(a)
        d = (rad * 0.4 + up * 0.92).normalized()
        n = (up - d * d.dot(up)).normalized()
        P.petal(get_inner, c + rad * size * 0.08, c + d * size * 0.8, size * 0.45, n, curl=size * 0.08, thick=0.008, n=4)
    P.ellipsoid(get_pod, c + up * size * 0.25, (size * 0.22, size * 0.22, size * 0.22), segs=8, rings=5)


def build_acc(acc):
    m = mats()

    # The lotus on a gold hairpin, with jade drops.
    L = HEAD + Vector((-HR * 0.7, HR * 0.6, HR * 0.15))
    lp = acc.part("acc_lotus_pin", "Body", note="replaces the code lotus beside the crown")
    lotus(lp(m["petal"]), lp(m["blush"]), lp(m["pod"]), L, (-0.45, 1, 0.1), 0.11)
    pin_in = L + Vector((0.09, -0.02, 0.06))
    pin_out = L + Vector((-0.09, -0.03, -0.07))
    P.sweep(lp(m["gold"]), [pin_in, pin_out], [0.008], sides=4)
    P.ellipsoid(lp(m["gold"]), pin_out, (0.016, 0.016, 0.016), segs=6, rings=4)
    for k, dz in enumerate((-0.012, 0.014)):
        top = pin_out + Vector((0, -0.01, dz))
        bot = top + Vector((-0.01, -0.07 - 0.025 * k, 0))
        P.sweep(lp(m["gold"]), [top, bot], [0.0035], sides=3)
        P.ellipsoid(lp(m["jade"]), bot + Vector((0, -0.012, 0)), (0.012, 0.016, 0.012), segs=6, rings=4)

    # The scarf: a soft silk collar round the neck, gold edge, knot, jade bi-disc and tassel.
    sc = acc.part("acc_scarf", "Body", note="replaces the code scarf ring and jade disc")
    nd = (NECK_MID - NECK_BASE).normalized()
    P.ring(sc(m["silk"]), SCARF, nd, 0.115, 0.034, segs=14, sides=6, tube_scale=(1.0, 1.3))
    P.ring(sc(m["gold"]), SCARF - nd * 0.042, nd, 0.13, 0.008, segs=14, sides=3)
    knot = SCARF + Vector((0, -0.03, -0.145))
    P.ellipsoid(sc(m["silk"]), knot, (0.05, 0.04, 0.035), segs=8, rings=5)
    for side in (-1, 1):  # the bow's two loops
        P.ellipsoid(sc(m["silk"]), knot + Vector((side * 0.06, 0.012, 0.01)), (0.05, 0.03, 0.02), rot=(0, 0, side * 0.4),
                    segs=8, rings=5)
    disc_c = knot + Vector((0, -0.11, -0.02))
    P.sweep(sc(m["red"]), [knot + Vector((0, -0.03, 0)), disc_c + Vector((0, 0.045, 0))], [0.006], sides=4)
    P.ring(sc(m["jade"]), disc_c, (0, 0.25, -1), 0.034, 0.016, segs=12, sides=5, tube_scale=(1.0, 0.6))
    P.ellipsoid(sc(m["gold"]), disc_c + Vector((0, -0.05, 0)), (0.012, 0.012, 0.012), segs=6, rings=4)
    P.sweep(sc(m["red"]), [disc_c + Vector((0, -0.058, 0)), disc_c + Vector((0, -0.1, 0.004)),
                           disc_c + Vector((0, -0.14, 0.008))], [0.008, 0.018, 0.024], sides=6)

    # The trailing silk end on the scarf's sway, a pink hem.
    tp = SCARF + Vector((0, 0, 0.13))
    st = acc.part("acc_scarf_tail", "wiggle_scarf", tp, note="the code scarf trail's sway pivot")
    pts = [tp + Vector((0, 0.0, 0.0)), tp + Vector((0.02, -0.02, 0.18)), tp + Vector((0.06, -0.05, 0.36)),
           tp + Vector((0.11, -0.07, 0.52))]
    K.ribbon(st(m["silk"]), pts, [0.1, 0.12, 0.13, 0.13], normal_hint=(0, 1, 0.3), thick=0.014)
    end = pts[3] + (pts[3] - pts[2]).normalized() * 0.07
    K.ribbon(st(m["deep"]), [pts[3] - (pts[3] - pts[2]).normalized() * 0.005, end], [0.13, 0.13],
             normal_hint=(0, 1, 0.3), thick=0.018)

    # A skirt of petals under the sash, alternating pink and blush.
    sk = acc.part("acc_petal_skirt", "Body", note="below the slot-colour sash; the raised leg may brush the front petals")
    n_pet = 9
    for k in range(n_pet):
        a = 2 * math.pi * (k + 0.5) / n_pet
        s, c = math.sin(a), -math.cos(a)
        base = Vector((s * 0.565, H * 0.3, c * 0.59))
        tip = Vector((s * 0.55, 0.3, c * 0.57))
        mid_out = Vector((s, 0.25, c))
        P.petal(sk(m["petal"] if k % 2 == 0 else m["blush"]), base, tip, 0.34, mid_out, curl=0.05, thick=0.012, n=5)
        P.sweep(sk(m["deep"]), [base.lerp(tip, 0.15) + mid_out * 0.018, base.lerp(tip, 0.75) + mid_out * 0.04],
                [0.006], sides=3)

    # One gold anklet with a lotus bead, on the leg she stands on.
    hip = Vector((R * 0.35, BY * 0.75, 0))
    an = acc.part("acc_anklet_r", "leg_r", hip, note="the standing leg in the select pose")
    ank = Vector((hip.x, 0.15, 0))
    P.ring(an(m["gold"]), ank, (0, 1, 0), 0.056, 0.012, segs=12, sides=4)
    P.ellipsoid(an(m["petal"]), ank + Vector((0, -0.025, -0.065)), (0.02, 0.024, 0.02), segs=6, rings=5)
    P.ellipsoid(an(m["gold"]), ank + Vector((0, -0.002, -0.064)), (0.01, 0.01, 0.01), segs=5, rings=3)

    # A half-open fan held at the right wing's front edge (select screen).
    piv = Vector((R * 0.45, BY + R * 0.75, R * 0.05))
    fan = acc.part("prop_fan", "wing_r", piv, note="select screen: Wing Fan, opens like a petal")
    hub = Vector((0.46, 0.92, -0.3))
    nrm = (1, 0, 0)
    sector = []
    for i in range(9):
        a = math.radians(15 + 150 * i / 8)
        sector.append((math.cos(a) * 0.3, math.sin(a) * 0.3))
    for i in range(9):
        a = math.radians(165 - 150 * i / 8)
        sector.append((math.cos(a) * 0.1, math.sin(a) * 0.1))
    P.plate(fan(m["paper"]), sector, hub, nrm, thick=0.008, bevel=0.0)
    x, y, n = P._frame(nrm)
    for i in range(7):
        a = math.radians(15 + 150 * i / 6)
        d = x * math.cos(a) + y * math.sin(a)
        P.sweep(fan(m["wood"]), [hub - n * 0.002, hub + d * 0.3 - n * 0.002], [0.005], sides=3)
    for k, (fx, fy, sz) in enumerate(((0.0, 0.21, 0.07), (-0.1, 0.16, 0.05), (0.1, 0.16, 0.05))):
        c = hub + x * fx + y * fy + n * 0.012
        P.plate(fan(m["petal"] if k == 0 else m["deep"]), [(0, -0.5), (0.35, -0.1), (0.25, 0.25), (0, 0.5), (-0.25, 0.25),
                                                            (-0.35, -0.1)], c, nrm, thick=0.004, size=sz)
    P.plate(fan(m["leaf"]), P.outline_circle(0.5, 9), hub + x * 0.0 + y * 0.13 + n * 0.01, nrm, thick=0.003, size=0.07)
    P.ellipsoid(fan(m["gold"]), hub, (0.015, 0.015, 0.015), segs=6, rings=4)
    P.sweep(fan(m["red"]), [hub, hub - y * 0.05, hub - y * 0.11 + x * 0.005], [0.006, 0.014, 0.02], sides=5)


def build_club():
    m = mats()
    cork = K.mat("cork", "c8a070", 0.85)
    navy = K.mat("lacquer_navy", "23324a", 0.35)
    line = K.mat("line", "f3f3ef", 0.6)
    cl = P.Club()
    # Cork grip with gold winding checks; a lotus-bud butt cap.
    K.lathe(cl.b(cork), 0.07, -0.3, lambda t: 0.05 - 0.008 * t + 0.003 * math.sin(t * math.pi * 6), sides=10, rings=8)
    for z in (0.07, -0.12, -0.3):
        K.lathe(cl.b(m["gold"]), z + 0.012, z - 0.012, lambda t: 0.055, sides=10, rings=1)
    K.lathe(cl.b(m["petal"]), 0.11, 0.07, lambda t: 0.045 * math.sin(math.pi * (0.15 + 0.85 * t)), sides=10, rings=3)
    # The blank: navy lacquer tapering to the tip, gold thread at each guide, guides under (-Y).
    K.lathe(cl.b(navy), -0.3, -REACH, lambda t: 0.03 - 0.018 * t, sides=8, rings=6)
    for k in range(4):
        z = -0.6 - k * (REACH - 0.8) / 3.0
        rr = 0.03 - 0.018 * ((-z - 0.3) / (REACH - 0.3))
        K.lathe(cl.b(m["gold"]), z + 0.025, z - 0.025, lambda t, rr=rr: rr + 0.004, sides=8, rings=1)
        P.ring(cl.b(m["gold"]), (0, -rr - 0.02, z), (0, 0, 1), 0.012, 0.004, segs=8, sides=3)
    # A wooden reel under the grip.
    reel = Vector((0, -0.1, -0.2))
    P.sweep(cl.b(m["wood"]), [Vector((0, -0.03, -0.2)), reel + Vector((0, 0.03, 0))], [0.014], sides=5)
    P.ring(cl.b(m["wood"]), reel, (1, 0, 0), 0.07, 0.02, segs=12, sides=5)
    P.band(cl.b(m["gold"]), reel, (1, 0, 0), 0.05, 0.05, thick=0.02, segs=12)
    P.ellipsoid(cl.b(line), reel, (0.028, 0.052, 0.052), segs=8, rings=5)
    P.sweep(cl.b(m["gold"]), [reel + Vector((0.03, 0, 0)), reel + Vector((0.05, 0.0, -0.06))], [0.007], sides=4)
    P.ellipsoid(cl.b(m["wood"]), reel + Vector((0.06, 0, -0.065)), (0.016, 0.016, 0.022), segs=6, rings=4)
    # A pale silk wind-ribbon tied at the grip's top.
    tie = Vector((0, 0.05, -0.31))
    P.ring(cl.b(m["silk"]), (0, 0, -0.31), (0, 0, 1), 0.05, 0.012, segs=10, sides=3)
    for side in (-1, 1):
        K.ribbon(cl.b(m["silk"]), [tie, tie + Vector((side * 0.05, 0.02, -0.08)), tie + Vector((side * 0.07, 0.0, -0.18))],
                 [0.035, 0.035, 0.03], normal_hint=(0, 1, 0), thick=0.006)
    # The line and a lotus-bud bobber.
    tip = Vector((0, 0, -REACH + 0.01))
    P.sweep(cl.b(line), [tip, tip + Vector((0, -0.3, 0))], [0.004], sides=3)
    bob = tip + Vector((0, -0.38, 0))
    P.ellipsoid(cl.b(m["petal"]), bob + Vector((0, 0.02, 0)), (0.06, 0.07, 0.06), segs=10, rings=6)
    for k in range(5):
        a = 2 * math.pi * k / 5
        d = Vector((math.cos(a), 0, math.sin(a)))
        P.petal(cl.b(m["deep"]), bob + d * 0.03 + Vector((0, -0.02, 0)), bob + d * 0.045 + Vector((0, 0.08, 0)), 0.05,
                d, curl=0.01, thick=0.006, n=3)
    P.ellipsoid(cl.b(line), bob + Vector((0, -0.05, 0)), (0.05, 0.035, 0.05), segs=10, rings=5)
    P.ellipsoid(cl.b(m["leaf"]), bob + Vector((0, 0.1, 0)), (0.012, 0.02, 0.012), segs=6, rings=3)
    root, parts = cl.finish()
    return root, parts, {"kind": "rod", "note": "line and bobber hang below (-Y) from the tip"}


STRIP = [
    ("f29abb", lambda p: p.y > 2.0),   # the code lotus
    ("f2d04a", lambda p: p.y > 2.0),
    ("a9c4dc", lambda p: True),        # the code scarf and its trail
    ("4fa07a", lambda p: True),        # its jade disc
]

CLOSEUPS = [
    ("lotus hairpin with jade drops", HEAD + Vector((-0.1, 0.1, 0.0)), -50, 15, 1.4),
    ("silk scarf, knot, jade bi-disc, tassel", SCARF + Vector((0, -0.1, -0.1)), 25, 10, 1.6),
    ("scarf tail in the wind, from behind", SCARF + Vector((0, -0.2, 0.4)), 150, 20, 2.0),
    ("lotus-petal skirt under the sash", (0, 0.5, 0), 20, 15, 3.0),
    ("gold anklet on the standing (right) leg", (0.19, 0.15, -0.05), 40, 15, 1.2),
    ("prop: lotus fan at the right wing", (0.46, 1.05, -0.3), 75, 15, 1.6),
]

if __name__ == "__main__":
    P.run("crane", "Lady Lotus", build_acc, build_club, STRIP, CLOSEUPS)
