"""Xiao Wukong, the monkey ("Quit monkeying around, there are bananas on the line."):
outfit details and the staff.

    blender -b --python art/blender/parts/monkey/build_parts.py -- [--render <dir> --proxies <dir>]

The little would-be Monkey King, a trickster; element: golden somersault clouds.
  acc_circlet     Body         gold circlet with our own cloud-curl crest and a red jewel
                               (Monkey-King vibes, not the classic hoop).
  acc_vest_cloud  Body         a gold somersault cloud embroidered across the vest's back,
                               the big read from the match camera.
  acc_bracer_l/r  arm_l/arm_r  cloth forearm wraps with a red spiral cord, gold cuffs with studs.
  acc_banana      Body         a banana tucked into the sash: "bananas on the line".
  acc_tail_ring   wiggle_tail  a gold ring that holds the stolen peach in the tail's curl.
  prop_cloud      Body         a little golden cloud under his feet for the select-screen hop.
Club: red lacquer bo staff, gold cloud-curl end caps, a gold cloud line winding the shaft,
a cloth grip and a red tassel on the butt.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import parts_common as P  # noqa: E402
from mathutils import Vector  # noqa: E402

K = P.K
R, H, REACH = P.R, P.H, P.REACH

TORSO_H = H * 0.64
HR = R * 0.86
C = Vector((0, TORSO_H + HR * 0.55, 0))
ARM_LEN = 0.46
VEST_C = Vector((0, H * 0.48, R * 0.02))
VEST_R = R * 1.04


def mats():
    return {
        "gold": K.mat("gold", "e3b44a", 0.35),
        "jewel": K.mat("jewel_red", "d8262e", 0.3),
        "cream": K.mat("cloth_cream", "f3e6c8", 0.85),
        "red": K.mat("cloth_red", "b8322a", 0.8),
        "cloud": K.mat("cloud_cream", "fff3d6", 0.8),
        "banana": K.mat("banana", "f4d34a", 0.6),
        "stem": K.mat("banana_stem", "5a4a22", 0.7),
    }


def build_acc(acc):
    m = mats()
    tilt = 0.1
    nrm = Vector((0, math.cos(tilt), math.sin(tilt)))
    cc = C + Vector((0, HR * 0.42, 0))

    # Circlet: a gold band, tilted up at the front like the code one, a crest on the brow.
    ci = acc.part("acc_circlet", "Body", note="replaces the code circlet torus and its temple studs")
    P.band(ci(m["gold"]), cc, nrm, HR * 0.93, 0.06, thick=0.016, segs=14, flare=-0.035)
    P.ring(ci(m["gold"]), cc - nrm * 0.03, nrm, HR * 0.93 + 0.016, 0.009, segs=14, sides=3)
    fwd = Vector((0, -math.sin(tilt), -math.cos(tilt)))
    front = cc + fwd * (HR * 0.93 + 0.02) + nrm * 0.015
    P.ellipsoid(ci(m["jewel"]), front + fwd * 0.012, (0.035, 0.042, 0.022), segs=8, rings=6)
    P.ring(ci(m["gold"]), front + fwd * 0.008, fwd, 0.04, 0.008, segs=10, sides=3)
    base = front + Vector((0.05, 0.0, 0.0))
    curl = P.spiral(base + Vector((0.045, 0.06, 0)), fwd, 0.055, 0.01, 1.1, n=12, start=math.pi)
    for side in (-1, 1):  # two cloud curls flaring up from the jewel, mirrored
        pts = [Vector((p.x * side, p.y, p.z)) for p in curl]
        P.sweep(ci(m["gold"]), pts, [0.014, 0.012, 0.01, 0.008], sides=4)
    for side in (-1, 1):  # small curls at the temples
        t = cc + Vector((side * HR * 0.93, 0, 0)) + Vector((side * 0.02, 0, 0))
        P.sweep(ci(m["gold"]), P.spiral(t, (side, 0, 0), 0.03, 0.008, 1.0, n=8), [0.01, 0.007], sides=4)

    # A somersault cloud across the back of the vest, gold with cream curls.
    vc = acc.part("acc_vest_cloud", "Body", note="embroidery on the code vest's back")

    def on_vest(x, y, lift=0.004):
        d = Vector((x, y, 1)).normalized()
        return VEST_C + d * (VEST_R + lift), d

    for x, y, rx, ry in ((0.0, 0.28, 0.15, 0.11), (-0.3, 0.16, 0.12, 0.09), (0.3, 0.16, 0.12, 0.09),
                         (-0.15, 0.02, 0.13, 0.08), (0.15, 0.02, 0.13, 0.08)):
        p, d = on_vest(x, y)
        K.disc(vc(m["gold"]), p, d, (rx, ry, 0.012), 12, 4)
    for x, y, s in ((0.0, 0.3, 1), (-0.3, 0.17, -1), (0.3, 0.17, 1)):
        p, d = on_vest(x, y, 0.016)
        P.sweep(vc(m["cloud"]), P.spiral(p, d, 0.06, 0.012, 1.2 * s, n=10), [0.009, 0.006], sides=3)
    # The cloud's trailing tail sweeping down to one side.
    tail = [on_vest(0.3 + 0.1 * t, 0.0 - 0.35 * t, 0.01)[0] for t in (0, 0.33, 0.66, 1.0)]
    P.sweep(vc(m["gold"]), tail, [0.04, 0.03, 0.02, 0.008], sides=4, flat=0.4)

    # Forearm wraps with a red cord spiral, a gold cuff with studs where the code bracelet sits.
    for side in (-1, 1):
        piv, d = P.arm_frame(ARM_LEN, side)
        arm_l = H * ARM_LEN
        name = "acc_bracer_l" if side < 0 else "acc_bracer_r"
        br = acc.part(name, "arm_l" if side < 0 else "arm_r", piv, note="over the code gold bracelet")
        mid = piv + d * arm_l * 0.62
        P.band(br(m["cream"]), mid, d, 0.136, arm_l * 0.22, thick=0.012, segs=12, flare=0.006)
        x, y, _ = P._frame(d)
        pts = []
        for i in range(19):
            t = i / 18
            a = 2 * math.pi * 2.0 * t
            pts.append(mid + d * (arm_l * 0.22 * (t - 0.5)) + (x * math.cos(a) + y * math.sin(a)) * 0.152)
        P.sweep(br(m["red"]), pts, [0.009], sides=3)
        cuff = piv + d * arm_l * 0.78
        P.band(br(m["gold"]), cuff, d, 0.14, 0.05, thick=0.018, segs=12)
        for k in range(3):
            a = 2 * math.pi * k / 3 + 0.4
            P.ellipsoid(br(m["gold"]), cuff + (x * math.cos(a) + y * math.sin(a)) * 0.162, (0.015, 0.015, 0.015),
                        segs=5, rings=3)

    # A banana tucked into the sash at the front right.
    ba = acc.part("acc_banana", "Body", note="tucked under the slot-colour sash")
    pts = [Vector((0.22, 0.9, -0.5)), Vector((0.29, 0.8, -0.54)), Vector((0.38, 0.68, -0.55)),
           Vector((0.44, 0.55, -0.5)), Vector((0.44, 0.45, -0.42))]
    P.sweep(ba(m["banana"]), pts[1:], [0.04, 0.055, 0.048, 0.014], sides=7)
    P.sweep(ba(m["stem"]), [pts[0], pts[1] + (pts[0] - pts[1]) * 0.1], [0.012, 0.016], sides=5)
    P.ellipsoid(ba(m["stem"]), pts[4], (0.012, 0.012, 0.012), segs=6, rings=4)

    # A gold ring holding the peach in the tail's curl.
    root = Vector((0, H * 0.18, R * 0.9))
    t4, t5 = Vector((R * 1.4, H * 0.34, R * 1.6)), Vector((R * 1.05, H * 0.42, R * 1.38))
    tr = acc.part("acc_tail_ring", "wiggle_tail", root, note="the code tail's sway pivot")
    P.ring(tr(m["gold"]), t4.lerp(t5, 0.45), t5 - t4, 0.08, 0.017, segs=10, sides=4)
    P.ring(tr(m["red"]), t4.lerp(t5, 0.45) + (t5 - t4).normalized() * 0.03, t5 - t4, 0.075, 0.009, segs=10, sides=3)

    # A golden cloud under his feet (select screen: the hop lands on it).
    cl = acc.part("prop_cloud", "Body", note="select screen: under the feet, the hop's landing")
    for x, z, r in ((0, -0.05, 0.22), (-0.3, 0.05, 0.16), (0.3, 0.04, 0.17), (-0.15, -0.25, 0.14), (0.18, -0.24, 0.15)):
        P.ellipsoid(cl(m["cloud"]), (x, 0.05, z), (r, r * 0.42, r), segs=10, rings=5)
    for side in (-1, 1):
        p = Vector((side * 0.46, 0.06, 0.05))
        P.sweep(cl(m["gold"]), P.spiral(p, (side, 0, 0), 0.07, 0.015, 1.3, n=10, up=(0, 0, -1)), [0.018, 0.01],
                sides=4)


def build_club():
    m = mats()
    lacquer = K.mat("lacquer_red", "a42e22", 0.35)
    cl = P.Club()
    z0, z1 = 0.1, -REACH
    K.lathe(cl.b(lacquer), z0 - 0.06, z1 + 0.06, lambda t: 0.054, sides=10, rings=6)
    # Cloud-curl end caps.
    for zc, s in ((z0, 1), (z1, -1)):
        K.lathe(cl.b(m["gold"]), zc, zc - s * 0.11, lambda t: 0.06 + 0.012 * math.sin(math.pi * t) - 0.008 * (t < 0.08),
                sides=10, rings=4)
        P.ring(cl.b(m["gold"]), (0, 0, zc - s * 0.12), (0, 0, 1), 0.06, 0.012, segs=10, sides=3)
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            c = Vector((math.cos(a) * 0.07, math.sin(a) * 0.07, zc - s * 0.055))
            P.sweep(cl.b(m["gold"]), P.spiral(c, (math.cos(a), math.sin(a), 0), 0.03, 0.006, 1.0, n=7, up=(0, 0, 1)),
                    [0.009, 0.006], sides=3)
    # Twin gold bands at the middle.
    for z in (-REACH * 0.5 + 0.06, -REACH * 0.5 - 0.06):
        K.lathe(cl.b(m["gold"]), z + 0.025, z - 0.025, lambda t: 0.064, sides=10, rings=1)
    # A gold cloud line winding the lacquer between the grip and the middle, and on toward the tip.
    for a, b_ in ((-0.42, -REACH * 0.5 + 0.1), (-REACH * 0.5 - 0.1, -REACH + 0.18)):
        P.sweep(cl.b(m["gold"]), P.helix(a, b_, 0.057, 1.25, 22), [0.008], sides=3, caps=False)
    # Cloth grip with a red cord, and a red tassel off the butt.
    K.lathe(cl.b(m["cream"]), -0.1, -0.38, lambda t: 0.06 + 0.003 * math.sin(t * math.pi * 10), sides=10, rings=10)
    P.sweep(cl.b(m["red"]), P.helix(-0.1, -0.38, 0.063, 2.0, 20), [0.007], sides=3, caps=False)
    knot = Vector((0, -0.07, z0 - 0.02))
    P.sweep(cl.b(m["red"]), [Vector((0, -0.05, z0 - 0.02)), knot, knot + Vector((0, -0.05, 0.01))], [0.008], sides=4)
    P.ellipsoid(cl.b(m["gold"]), knot + Vector((0, -0.06, 0.01)), (0.018, 0.018, 0.018), segs=6, rings=4)
    P.sweep(cl.b(m["red"]), [knot + Vector((0, -0.075, 0.01)), knot + Vector((0, -0.13, 0.015)),
                              knot + Vector((0, -0.19, 0.02))], [0.012, 0.026, 0.034], sides=7)
    root, parts = cl.finish()
    return root, parts, {"kind": "staff", "note": "red tassel hangs below (-Y) from the butt cap"}


STRIP = [
    ("e3b44a", lambda p: p.y > 1.6),  # the code circlet and its studs
]

CLOSEUPS = [
    ("circlet, cloud-curl crest and red jewel", (0, C.y + 0.15, -0.15), 20, 12, 2.0),
    ("somersault cloud on the vest's back", (0, 1.05, 0.3), 180, 30, 2.6),
    ("bracers: cloth wrap, red cord, gold cuff", (0.55, 0.65, -0.05), 50, 15, 1.8),
    ("banana in the sash", (0.3, 0.65, -0.4), 30, 10, 1.6),
    ("tail ring holding the peach", (0.6, 0.8, 0.85), 130, 25, 1.8),
    ("prop: golden cloud under the feet", (0, 0.1, -0.3), 25, 8, 3.2),
]

if __name__ == "__main__":
    P.run("monkey", "Xiao Wukong", build_acc, build_club, STRIP, CLOSEUPS)
