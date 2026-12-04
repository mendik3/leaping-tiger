"""Tig-Hu, the tiger ("Cats have nine lives. You have one."): outfit details and the driver.

    blender -b --python art/blender/parts/tiger/build_parts.py -- [--render <dir> --proxies <dir>]

Cocky golf pro turned kung-fu champ; element: roaring flames.
  acc_headband        Body     cream cloth headband (follows the head), crimson piping,
                               a flame badge at the brow: the champion's swagger.
  acc_headband_tails  wiggle_band  the knotted tails, flame-red tips, swaying.
  acc_medal           Body     the champion's medal: crimson ribbon with a gold stripe,
                               a gold medal with an enamel flame. He never takes it off.
  acc_glove_l         arm_l    a golf glove on the lead (left) paw, crimson strap, gold snap.
  acc_wrap_r          arm_r    crimson kung-fu wrist wrap with a cross strap.
  acc_charm           Body     a golf-ball charm with a crimson tassel on the sash.
  acc_tail_ring       wiggle_tail  a gold ring near the tail tip: bling.
  prop_tee            Body     a ball on a tee at his feet (select screen).
Club: a gold persimmon-style driver, flame inlay on the crown, black leather grip with a
crimson spiral wrap.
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
HR = R * 0.88
C = Vector((0, TORSO_H + HR * 0.55, 0))
ARM_LEN = 0.36


def mats():
    return {
        "cream": K.mat("cloth_cream", "fbf6ea", 0.85),
        "crimson": K.mat("cloth_crimson", "c62e2e", 0.8),
        "gold": K.mat("gold", "f0c34a", 0.35),
        "flame": K.mat("enamel_flame", "ff7a1a", 0.5),
        "flame_hot": K.mat("enamel_flame_hot", "ffc23a", 0.5),
        "ivory": K.mat("leather_ivory", "fffaf0", 0.6),
        "ink": K.mat("ink", "221c1a", 0.7),
        "ball": K.mat("golf_ball", "fdfdfb", 0.5),
    }


def build_acc(acc):
    m = mats()

    # Headband: a cone-shaped band hugging the round head just under the ears.
    yb = C.y + HR * 0.62
    part = acc.part("acc_headband", "Body", note="replaces the code headband and its red brow jewel")
    P.band(part(m["cream"]), (0, yb, 0), (0, 1, 0), HR * 0.86, 0.1, thick=0.02, segs=16, flare=-0.08)
    P.ring(part(m["crimson"]), (0, yb - 0.05, 0), (0, 1, 0), HR * 0.86 + 0.02, 0.011, segs=16, sides=3)
    P.ring(part(m["crimson"]), (0, yb + 0.05, 0), (0, 1, 0), HR * 0.86 - 0.06, 0.011, segs=16, sides=3)
    front = P.on(C, HR * 1.0, 0, 0.6)
    n = (front - C).normalized()
    front = front + n * 0.03
    P.plate(part(m["gold"]), P.outline_circle(0.5, 10), front, n, thick=0.016, size=0.16)
    P.plate(part(m["crimson"]), P.outline_flame(), front + n * 0.014, n, thick=0.012, size=0.13)
    P.plate(part(m["flame"]), P.outline_flame(0.6), front + n * 0.024 + Vector((0, -0.012, 0)), n, thick=0.008,
            size=0.13)
    back = Vector((0, yb, HR * 0.86 * 0.93))
    P.ellipsoid(part(m["cream"]), back + Vector((0, 0, 0.03)), (0.06, 0.05, 0.045))

    # Tails on the headband's wiggle (the code model's sway at the back knot).
    tails = acc.part("acc_headband_tails", "wiggle_band", back, note="sways like the code headband's tails")
    for side in (-1, 1):
        pts = [back + Vector((side * 0.03, -0.02, 0.06)), back + Vector((side * 0.12, -0.08, 0.2)),
               back + Vector((side * 0.22, -0.18, 0.33)), back + Vector((side * 0.3, -0.3, 0.42))]
        K.ribbon(tails(m["cream"]), pts[:3] + [pts[2].lerp(pts[3], 0.55)], [0.07, 0.075, 0.07, 0.068],
                 normal_hint=(side * 0.3, 0.2, 1), thick=0.014)
        K.ribbon(tails(m["crimson"]), [pts[2].lerp(pts[3], 0.5), pts[3]], [0.07, 0.05], normal_hint=(side * 0.3, 0.2, 1),
                 thick=0.016)

    # The medal: ribbons up over the chest to the shoulders, the disc tilted up to the camera.
    med = acc.part("acc_medal", "Body", note="replaces the code medal and ribbon")
    M = Vector((0, H * 0.44, -R * 1.03))
    mn = Vector((0, 0.3, -1)).normalized()
    for side in (-1, 1):
        path = [Vector((side * 0.035, 0.99, -0.585)), Vector((side * 0.12, 1.1, -0.5)), Vector((side * 0.2, 1.2, -0.39)),
                Vector((side * 0.245, 1.27, -0.3))]
        K.ribbon(med(m["crimson"]), path, [0.07, 0.075, 0.075, 0.07], normal_hint=(side * 0.25, 0.45, -1), thick=0.012)
        K.ribbon(med(m["gold"]), [p + Vector((side * 0.0, 0.006, -0.009)) for p in path], [0.022],
                 normal_hint=(side * 0.25, 0.45, -1), thick=0.012)
    K.ribbon(med(m["crimson"]), [Vector((-0.04, 0.995, -0.585)), Vector((0, 0.96, -0.592)), Vector((0.04, 0.995, -0.585))],
             [0.06], normal_hint=(0, 0.2, -1), thick=0.014)
    P.plate(med(m["gold"]), P.outline_circle(0.5, 14), M - mn * 0.015, mn, thick=0.032, size=0.2, bevel=0.5)
    P.ring(med(m["gold"]), M + mn * 0.018, mn, 0.088, 0.01, segs=12, sides=3)
    P.plate(med(m["crimson"]), P.outline_flame(), M + mn * 0.015, mn, thick=0.01, size=0.15)
    P.plate(med(m["flame"]), P.outline_flame(0.55), M + mn * 0.024 + Vector((0, -0.015, 0)), mn, thick=0.008, size=0.15)
    P.ellipsoid(med(m["gold"]), M + Vector((0, 0.1, -0.012)), (0.022, 0.018, 0.018), segs=8, rings=5)

    # The paws: a golf glove on the lead (left) paw, a kung-fu wrist wrap on the right.
    for side in (-1, 1):
        piv, d = P.arm_frame(ARM_LEN, side)
        paw = piv + d * H * ARM_LEN * 0.96
        wrist = piv + d * H * ARM_LEN * 0.76
        out = Vector((side, 0, 0))
        if side < 0:
            g = acc.part("acc_glove_l", "arm_l", piv, note="golf glove on the lead paw; claws poke through")
            P.ellipsoid(g(m["ivory"]), paw + Vector((0, 0.01, 0)), (0.142, 0.128, 0.156), segs=10, rings=7)
            P.band(g(m["crimson"]), wrist + d * 0.07, d, 0.135, 0.07, thick=0.016, segs=14)
            tab = paw + out * 0.135 + Vector((0, 0.06, -0.01))
            P.plate(g(m["crimson"]), [(-0.5, -0.3), (0.5, -0.3), (0.6, 0.0), (0.5, 0.3), (-0.5, 0.3)], tab, out,
                    thick=0.014, size=0.11, up=(0, 0.3, -1))
            P.plate(g(m["gold"]), P.outline_circle(0.5, 8), tab + out * 0.014 + Vector((0, 0, -0.03)), out, thick=0.008,
                    size=0.035)
            for k in range(3):  # perforations: a row of dark dots over the knuckles
                P.ellipsoid(g(m["ink"]), P.on(paw, 0.15, -0.25 + 0.25 * k, 0.35), (0.009, 0.009, 0.004), segs=6, rings=4)
        else:
            w = acc.part("acc_wrap_r", "arm_r", piv, note="replaces the code red wrist tape")
            P.band(w(m["crimson"]), wrist, d, 0.135, 0.1, thick=0.018, segs=14)
            P.ring(w(m["cream"]), wrist - d * 0.035, d, 0.155, 0.009, segs=14, sides=4)
            P.ring(w(m["cream"]), wrist + d * 0.035, d, 0.155, 0.009, segs=14, sides=4)
            for k in (-1, 1):  # a cross strap over the back of the paw
                a = wrist + d * 0.05 + Vector((0, 0, k * 0.11)) + out * 0.08
                b = paw + d * 0.04 + Vector((0, 0, -k * 0.1)) + out * 0.1
                mid = a.lerp(b, 0.5) + out * 0.05
                P.sweep(w(m["crimson"]), [a, mid, b], [0.018], sides=4, flat=0.4, up=out)

    # A golf-ball charm on the sash, front right.
    ch = acc.part("acc_charm", "Body", note="hangs off the slot-colour sash; the sash itself stays the game's")
    sr, sy = R * 1.04, H * 0.32
    ang = math.radians(42)
    top = Vector((sr * math.sin(ang), sy - 0.03, -sr * math.cos(ang))) + Vector((0.02, 0, -0.03))
    ball = top + Vector((0.015, -0.14, -0.04))
    P.sweep(ch(m["gold"]), [top, top.lerp(ball, 0.5) + Vector((0.01, 0, -0.01)), ball + Vector((0, 0.04, 0))], [0.008],
            sides=5)
    P.ring(ch(m["gold"]), top, (0, 0, 1), 0.02, 0.007, segs=8, sides=4)
    P.ellipsoid(ch(m["ball"]), ball, (0.045, 0.045, 0.045), segs=8, rings=6)
    P.ring(ch(m["gold"]), ball + Vector((0, -0.045, 0)), (0, 1, 0), 0.016, 0.006, segs=8, sides=4)
    P.sweep(ch(m["crimson"]), [ball + Vector((0, -0.05, 0)), ball + Vector((0.004, -0.1, -0.004)),
                               ball + Vector((0.008, -0.15, -0.008))], [0.012, 0.024, 0.032], sides=7)

    # Gold ring near the tail tip, on the tail's sway.
    root = Vector((0, H * 0.25, R * 0.85))
    t2, t3 = Vector((0, H * 0.28, R * 2.2)), Vector((0, H * 0.42, R * 2.4))
    tr = acc.part("acc_tail_ring", "wiggle_tail", root, note="the code tail's sway pivot")
    P.ring(tr(m["gold"]), t2.lerp(t3, 0.42), t3 - t2, 0.088, 0.02, segs=10, sides=4)
    P.ring(tr(m["crimson"]), t2.lerp(t3, 0.42) + (t3 - t2).normalized() * 0.03, t3 - t2, 0.086, 0.01, segs=10, sides=3)

    # A ball on a tee in front of him (select screen).
    tee = acc.part("prop_tee", "Body", note="select screen: sits on the ground in front of the crouch")
    base = Vector((0.5, 0, -0.85))
    P.sweep(tee(m["crimson"]), [base, base + Vector((0, 0.06, 0)), base + Vector((0, 0.085, 0))], [0.006, 0.01, 0.024],
            sides=6)
    P.ellipsoid(tee(m["ball"]), base + Vector((0, 0.13, 0)), (0.045, 0.045, 0.045), segs=10, rings=7)
    P.plate(tee(m["flame"]), P.outline_flame(), base + Vector((0, 0.13, -0.044)), (0, 0.1, -1), thick=0.004, size=0.04)


def build_club():
    import bmesh
    m = mats()
    leather = K.mat("grip_leather", "1f1f22", 0.7)
    steel = K.mat("steel", "d4d7dd", 0.3)
    root = K.empty("Club", (0, 0, 0))
    bms = {}

    def b(mt):
        if mt.name not in bms:
            bms[mt.name] = (mt, bmesh.new())
        return bms[mt.name][1]

    # Grip: tapered leather, a crimson spiral wrap, a gold cap.
    K.lathe(b(leather), 0.06, -0.32, lambda t: 0.047 - 0.01 * t, sides=10, rings=8)
    pts = []
    for i in range(31):
        t = i / 30
        a = 2 * math.pi * 2.5 * t
        z = 0.04 - 0.34 * t
        rr = 0.047 - 0.01 * (0.06 - z) / 0.38 + 0.002
        pts.append(Vector((math.cos(a) * rr, math.sin(a) * rr, z)))
    P.sweep(b(m["crimson"]), pts, [0.007], sides=4)
    K.lathe(b(m["gold"]), 0.075, 0.05, lambda t: 0.05, sides=10, rings=1)
    P.plate(b(m["flame"]), P.outline_flame(), (0, 0, 0.076), (0, 0, 1), thick=0.004, size=0.06)
    # Shaft with two step-downs, a gold ferrule at the hosel.
    K.lathe(b(steel), -0.3, -(REACH - 0.17), lambda t: 0.021 - 0.008 * t, sides=8, rings=4)
    for z in (-0.75, -1.15):
        K.lathe(b(steel), z + 0.008, z - 0.008, lambda t: 0.024 - 0.004 * (z + 0.75) / -0.4, sides=8, rings=1, caps=False)
    K.lathe(b(m["gold"]), -(REACH - 0.2), -(REACH - 0.07), lambda t: 0.016 + 0.01 * t, sides=8, rings=2)
    # The head: a gold persimmon wood, flat sole and face, toe out to +X.
    gb = b(m["gold"])
    n0 = len(gb.verts)
    hc = Vector((0.09, -0.012, -(REACH - 0.08)))
    K.ellipsoid(gb, hc, (0.19, 0.075, 0.125), segs=16, rings=8)
    gb.verts.ensure_lookup_table()
    for v in gb.verts[n0:]:
        v.co.y = max(v.co.y, hc.y - 0.055)
        v.co.z = max(v.co.z, -REACH)
    # Crown inlay: a flame across the top, readable from the match camera.
    P.plate(b(m["crimson"]), P.outline_flame(), hc + Vector((0, 0.064, 0.0)), (0, 1, 0), up=(0, 0, -1), thick=0.01,
            size=0.17)
    P.plate(b(m["flame"]), P.outline_flame(0.62), hc + Vector((0, 0.072, -0.01)), (0, 1, 0), up=(0, 0, -1), thick=0.008,
            size=0.17)
    # Face insert with gold score lines, a dark sole plate.
    P.box(b(m["ink"]), (hc.x, hc.y - 0.004, -REACH + 0.008), (0.2, 0.07, 0.01))
    for k in range(4):
        P.box(b(m["gold"]), (hc.x, hc.y - 0.027 + k * 0.016, -REACH + 0.002), (0.16, 0.006, 0.004))
    P.plate(b(steel), P.outline_circle(0.5, 14), (hc.x, hc.y - 0.06, hc.z + 0.01), (0, -1, 0), up=(0, 0, -1),
            thick=0.006, size=0.22)
    parts = []
    for name, (mt, bm) in bms.items():
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ob = K.obj_from_bm(f"club_{name}", bm, mt)
        K.hang(ob, root)
        parts.append(ob)
    return root, parts, {"kind": "driver", "note": "gold head toe-out to +X, crown flame faces +Y (up)"}


STRIP = [
    ("fbf8f0", lambda p: p.y > 1.75 or (p.y > 1.1 and p.z > 0.25)),  # the code headband and tails
    ("d2312b", lambda p: p.y > 1.7),                                # its brow jewel
    ("c62e2e", lambda p: p.z < -0.2 and abs(p.x) < 0.32 and 0.8 < p.y < 1.35),  # medal ribbon
    ("f0c34a", lambda p: p.z < -0.4 and abs(p.x) < 0.2 and 0.75 < p.y < 1.1),   # medal + stripe
    ("c99a2a", lambda p: p.z < -0.4 and abs(p.x) < 0.2),
    ("c62e2e", lambda p: abs(p.x) > 0.45 and p.y < 0.95),           # wrist tape
]

CLOSEUPS = [
    ("headband and flame badge", (0, C.y + 0.15, -0.1), 25, 15, 2.2),
    ("medal, ribbon, golf-ball charm", (0.1, 0.85, -0.4), 20, 12, 2.4),
    ("golf glove on the lead (left) paw", (-0.62, 0.62, -0.05), -55, 20, 1.6),
    ("crimson wrist wrap, right paw", (0.62, 0.66, -0.05), 55, 20, 1.6),
    ("tail ring and headband tails, from behind", (0, 1.1, 0.8), 160, 25, 3.4),
]

if __name__ == "__main__":
    P.run("tiger", "Tig-Hu", build_acc, build_club, STRIP, CLOSEUPS)
