"""Roo-Roo, the kangaroo ("You're about to go down under."): outfit details, Pouch Punch's
boxing gloves and the cricket bat.

    blender -b --python art/blender/parts/kangaroo/build_parts.py -- [--render <dir> --proxies <dir>]

The bouncy kid boxer; element: desert dust and sun.
  acc_glove_l/r     glove_l/glove_r  Pouch Punch's big red gloves: padded mitt and thumb, a
                               knuckle crease, a gold sun on the back, a laced white cuff with
                               a red rim. Hidden until the Signature pops them from the pouch.
  acc_handwrap_l/r  arm_l/arm_r  cloth hand wraps with spiral turns and red tape.
  acc_towel         Body       the corner-man's towel round the neck: terry loop, hanging ends
                               with blue stripes and fringe, a sun patch.
  acc_sweatband     Body       a terry sweatband between the ears, red stripe, sun badge.
  acc_trunks        Body       drawstring bow under the sash and a stitched sun on the trunks leg.
  acc_foot_tape     feet       athletic tape round both big feet.
  prop_ball         Body       a cricket ball at his feet (select screen).
Club: a shaped willow cricket bat (shoulders, spine, rounded toe), ribbed grip, twine
binding, a sun-burst sticker, and red ball marks and dust scuffs on the face.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import parts_common as P  # noqa: E402
from mathutils import Vector  # noqa: E402

K = P.K
R, H, REACH = P.R, P.H, P.REACH

TORSO_H = H * 0.62
HR = R * 0.74
C = Vector((0, TORSO_H + HR * 0.55, 0))
HEAD_SCALE = Vector((0.95, 0.92, 1.12))
ARM_AT = Vector((R * 0.6, H * 0.5, -R * 0.62))


def arm_axis(side):
    return P.basis_yxz((-0.7, 0, 0.2 * side)) @ Vector((0, 1, 0))


def fist(side):
    return Vector((ARM_AT.x * side, ARM_AT.y, ARM_AT.z)) + arm_axis(side) * H * 0.14


def elbow(side):
    return Vector((ARM_AT.x * side, ARM_AT.y, ARM_AT.z)) - arm_axis(side) * H * 0.12


def mats():
    return {
        "red": K.mat("glove_red", "e0242c", 0.45),
        "red_dark": K.mat("glove_red_dark", "a8161d", 0.5),
        "shine": K.mat("glove_shine", "ff7a72", 0.4),
        "cuff": K.mat("cuff_white", "f7f2e8", 0.7),
        "sun": K.mat("sun_gold", "f2b33a", 0.4),
        "wrap": K.mat("wrap_cloth", "f4efe4", 0.9),
        "tape": K.mat("tape_red", "d23a32", 0.7),
        "blue": K.mat("towel_blue", "4a6ab8", 0.85),
        "dust": K.mat("dust_ochre", "c98a4a", 0.9),
        "ball": K.mat("cricket_ball", "b0202a", 0.45),
    }


def surface_pt(c, radii, d):
    """Where direction d from c leaves an axis-aligned ellipsoid of these radii."""
    d = Vector(d).normalized()
    k = 1.0 / math.sqrt(sum((d[i] / radii[i]) ** 2 for i in range(3)))
    return c + d * k


def build_acc(acc):
    m = mats()

    # Pouch Punch's gloves, in each glove pivot's frame (the code glove's layout).
    for side in (-1, 1):
        f = fist(side)
        ax = arm_axis(side)
        g = acc.part("acc_glove_l" if side < 0 else "acc_glove_r", "glove_l" if side < 0 else "glove_r", f,
                     note="hidden until Pouch Punch; replaces the code glove")
        mc = f + Vector((0, R * 0.04, -R * 0.08))
        rad = (R * 0.6, R * 0.56, R * 0.68)
        P.ellipsoid(g(m["red"]), mc, rad, segs=12, rings=8)
        P.ellipsoid(g(m["red"]), f + Vector((-side * R * 0.48, R * 0.06, -R * 0.2)), (R * 0.2, R * 0.28, R * 0.25),
                    rot=(0, 0, side * 0.3), segs=8, rings=6)
        # The knuckle crease: a darker seam across the front.
        crease = [surface_pt(mc, rad, (side * 0.0 + x, -0.15, -1)) + Vector((0, 0, -0.004)) for x in (-0.75, -0.35, 0, 0.35, 0.75)]
        P.sweep(g(m["red_dark"]), crease, [0.012], sides=3)
        # A gold sun on the back of the glove, tipped up to the camera.
        sn = Vector((side * 0.15, 0.55, -1)).normalized()
        sp = surface_pt(mc, rad, sn)
        P.plate(g(m["sun"]), P.outline_sun(8, 0.3, 0.5), sp - sn * 0.01, sn, thick=0.02, size=0.2)
        P.plate(g(m["red_dark"]), P.outline_circle(0.5, 10), sp + sn * 0.008, sn, thick=0.01, size=0.07)
        hp = surface_pt(mc, rad, (side * 0.45, 0.7, -0.5))
        K.disc(g(m["shine"]), hp, (hp - mc).normalized(), (0.06, 0.035, 0.012), 8, 4)
        # The laced cuff along the forearm, a red rim.
        cc = f - ax * R * 0.58
        P.band(g(m["cuff"]), cc, ax, R * 0.36, R * 0.34, thick=0.02, segs=10, flare=0.02)
        P.ring(g(m["red"]), cc - ax * R * 0.18, ax, R * 0.37, 0.016, segs=10, sides=3)
        x, y, _ = P._frame(ax, (0, 0, -1))
        lace_side = (y * 0.0 + Vector((0, 0.3, 0.0)) - ax * ax.dot(Vector((0, 0.3, 0)))).normalized()
        for k in range(3):
            z0 = -0.12 + k * 0.08
            a = cc + ax * z0 + lace_side * (R * 0.37 + 0.01)
            b = cc + ax * (z0 + 0.06) + lace_side * (R * 0.37 + 0.01)
            P.sweep(g(m["wrap"]), [a - x * 0.04, b + x * 0.04], [0.007], sides=3)
            P.sweep(g(m["wrap"]), [a + x * 0.04, b - x * 0.04], [0.007], sides=3)

    # Hand wraps on the forearms (the elbow pivots), red tape.
    for side in (-1, 1):
        ax = arm_axis(side)
        at = Vector((ARM_AT.x * side, ARM_AT.y, ARM_AT.z))
        w = acc.part("acc_handwrap_l" if side < 0 else "acc_handwrap_r", "arm_l" if side < 0 else "arm_r", elbow(side),
                     note="over the code wraps")
        wc = at + ax * H * 0.06
        P.band(w(m["wrap"]), wc, ax, R * 0.165, H * 0.09, thick=0.012, segs=12)
        x, y, _ = P._frame(ax)
        pts = []
        for i in range(17):
            t = i / 16
            a = 2 * math.pi * 2.0 * t
            pts.append(wc + ax * (H * 0.09 * (t - 0.5)) + (x * math.cos(a) + y * math.sin(a)) * (R * 0.165 + 0.014))
        P.sweep(w(m["wrap"]), pts, [0.01], sides=3)
        P.band(w(m["tape"]), at + ax * H * 0.015, ax, R * 0.17, 0.045, thick=0.012, segs=12)

    # The towel: a terry loop round the neck, its ends hanging down the chest.
    tw = acc.part("acc_towel", "Body", note="replaces the code towel and its blue stripes")
    loop = []
    for i in range(17):
        a = 2 * math.pi * i / 16
        loop.append(Vector((math.sin(a) * 0.36, H * 0.63 + 0.06 * math.cos(a) - 0.02, -math.cos(a) * 0.32 + 0.02)))
    P.sweep(tw(m["wrap"]), loop, [0.075], sides=6, flat=0.55, caps=False)
    for side in (-1, 1):
        path = [Vector((side * 0.17, 1.27, -0.4)), Vector((side * 0.2, 1.13, -0.53)), Vector((side * 0.21, 0.98, -0.57))]
        K.ribbon(tw(m["wrap"]), path, [0.15, 0.15, 0.15], normal_hint=(0, 0.2, -1), thick=0.03)
        for t in (0.62, 0.8):
            pa = path[1].lerp(path[2], t)
            K.ribbon(tw(m["blue"]), [pa + Vector((-side * 0.0, 0.012, -0.018)), pa + Vector((0, -0.012, -0.018))],
                     [0.155], normal_hint=(0, 0.2, -1), thick=0.012)
        end = path[2]
        for k in range(5):
            x = -0.06 + 0.03 * k
            P.sweep(tw(m["wrap"]), [end + Vector((side * x, 0.01, -0.0)), end + Vector((side * x, -0.06, -0.01))], [0.008],
                    sides=3)
        if side > 0:
            P.plate(tw(m["sun"]), P.outline_sun(8, 0.32, 0.5), path[1].lerp(path[2], 0.25) + Vector((0, 0, -0.016)),
                    (0, 0.25, -1), thick=0.01, size=0.1)

    # The sweatband between the ears.
    sb = acc.part("acc_sweatband", "Body", note="sits above the brows; the ears rise through it")
    yb = 0.6
    bc = C + Vector((0, HR * HEAD_SCALE.y * yb, 0))
    f = math.sqrt(1 - yb * yb)
    sc = (HR * HEAD_SCALE.x * f, HR * HEAD_SCALE.z * f)
    P.band(sb(m["wrap"]), bc, (0, 1, 0), 1.0, 0.085, thick=0.03, segs=16, scale=(sc[0] + 0.012, sc[1] + 0.012),
           up=(0, 0, -1), flare=-0.06)
    P.ring(sb(m["tape"]), bc, (0, 1, 0), 1.0, 0.012, segs=16, sides=3, scale=(sc[0] + 0.03, sc[1] + 0.03), up=(0, 0, -1))
    fr = bc + Vector((0, 0, -(sc[1] + 0.04)))
    P.plate(sb(m["sun"]), P.outline_sun(8, 0.3, 0.5), fr, (0, 0.2, -1), thick=0.012, size=0.09)

    # The trunks: a drawstring bow under the sash and a stitched sun on the right leg.
    tr = acc.part("acc_trunks", "Body", note="on the code satin trunks, under the slot-colour sash")
    bow = Vector((0, 0.56, -0.58))
    P.ellipsoid(tr(m["wrap"]), bow, (0.022, 0.02, 0.02), segs=6, rings=4)
    for side in (-1, 1):
        P.ring(tr(m["wrap"]), bow + Vector((side * 0.04, 0.01, -0.004)), (0, 0.2, -1), 0.03, 0.008, segs=8, sides=3,
               scale=(1.3, 0.8))
        P.sweep(tr(m["wrap"]), [bow, bow + Vector((side * 0.025, -0.06, -0.01)), bow + Vector((side * 0.035, -0.11, -0.005))],
                [0.007], sides=3)
    sp = Vector((0.31, 0.4, -0.495))
    sn = Vector((0.45, 0.1, -1))
    P.plate(tr(m["sun"]), P.outline_sun(10, 0.3, 0.5), sp, sn, thick=0.012, size=0.15)
    P.plate(tr(m["tape"]), P.outline_circle(0.5, 10), sp + sn.normalized() * 0.01, sn, thick=0.008, size=0.065)

    # Tape round both feet near the heel.
    feet = Vector((0, R * 0.16, R * 0.1))
    ft = acc.part("acc_foot_tape", "feet", feet, note="on the feet pivot (kicks)")
    for side in (-1, 1):
        for k, z in enumerate((-0.05,)):
            c = Vector((side * R * 0.42, feet.y, z))
            P.band(ft(m["wrap"]), c, (0, 0, 1), R * 0.215, 0.09, thick=0.01, segs=10)
            if k == 0:
                P.ring(ft(m["tape"]), c, (0, 0, 1), R * 0.215 + 0.012, 0.008, segs=10, sides=3)
        K.disc(ft(m["dust"]), Vector((side * R * 0.42, feet.y + R * 0.2, -0.6)), (0, 1, 0.1), (0.06, 0.1, 0.008), 8, 3)

    # A cricket ball at his feet.
    pb = acc.part("prop_ball", "Body", note="select screen: on the ground beside the right foot")
    bp = Vector((0.62, 0.065, -0.75))
    P.ellipsoid(pb(m["ball"]), bp, (0.065, 0.065, 0.065), segs=10, rings=7)
    P.ring(pb(m["cuff"]), bp, (1, 0.1, 0), 0.066, 0.006, segs=12, sides=3)


def build_club():
    m = mats()
    rubber = K.mat("grip_rubber", "2a2a2e", 0.8)
    willow = K.mat("willow", "ead49c", 0.75)
    splice = K.mat("willow_dark", "d6bd82", 0.75)
    twine = K.mat("twine", "f4efe4", 0.9)
    cl = P.Club()
    # Ribbed rubber grip and the twine binding at the handle's base.
    K.lathe(cl.b(rubber), 0.08, -0.4, lambda t: 0.043 + 0.003 * math.sin(t * math.pi * 16), sides=10, rings=16)
    K.lathe(cl.b(m["tape"]), 0.095, 0.075, lambda t: 0.046, sides=10, rings=1)
    K.lathe(cl.b(twine), -0.38, -0.5, lambda t: 0.04 + 0.003 * math.sin(t * math.pi * 8), sides=10, rings=8)
    # The blade: shoulders, a raised spine on the back (-Y), a rounded toe; the face is +Y.
    z_sh, z_toe = -0.46, -REACH
    zs = [z_sh, z_sh - 0.03, z_sh - 0.07, z_sh - 0.12, -0.75, -1.05, -1.3, -1.55, -1.75, z_toe + 0.05, z_toe + 0.02, z_toe]

    def section(z):
        u = (z_sh - z) / 0.12
        w = 0.12 * (0.35 + 0.65 * math.sin(min(1.0, max(0.0, u)) * math.pi / 2))
        tz = (z - z_toe) / 0.05
        if tz < 1:
            w *= 0.82 + 0.18 * math.sqrt(max(0.0, tz))
        s = (z_sh - z) / (z_sh - z_toe)
        spine = 0.035 + 0.045 * math.sin(math.pi * min(1.0, s * 1.25)) ** 1.5
        ft = 0.035
        return [(-w, ft - 0.012), (-w * 0.6, ft), (0, ft), (w * 0.6, ft), (w, ft - 0.012), (w * 0.97, ft - 0.045),
                (w * 0.55, -spine * 0.7), (0, -spine), (-w * 0.55, -spine * 0.7), (-w * 0.97, ft - 0.045)]

    P.loft(cl.b(willow), zs, section)
    # The splice: a darker V where the handle goes into the blade.
    P.plate(cl.b(splice), [(-0.035, 0.0), (0.035, 0.0), (0.0, -0.2)], (0, 0.036, z_sh + 0.005), (0, 1, 0), up=(0, 0, 1),
            thick=0.004)
    # Sun-burst sticker and stripe on the face, red ball marks and dust scuffs.
    P.plate(cl.b(m["sun"]), P.outline_sun(10, 0.28, 0.5), (0, 0.036, -0.72), (0, 1, 0), up=(0, 0, -1), thick=0.005,
            size=0.17)
    P.plate(cl.b(m["tape"]), P.outline_circle(0.5, 10), (0, 0.04, -0.72), (0, 1, 0), up=(0, 0, -1), thick=0.004, size=0.07)
    P.box(cl.b(m["tape"]), (0, 0.038, -0.86), (0.2, 0.006, 0.035))
    P.box(cl.b(m["blue"]), (0, 0.038, -0.9), (0.2, 0.006, 0.02))
    for x, z, s in ((0.03, -1.32, 0.035), (-0.03, -1.45, 0.028)):
        K.disc(cl.b(m["ball"]), (x, 0.037, z), (0, 1, 0), (s, s * 0.8, 0.003), 8, 3)
    for x, z, s in ((-0.07, -1.78, 0.04), (0.07, -1.82, 0.035)):
        K.disc(cl.b(m["dust"]), (x, 0.037, z), (0, 1, 0), (s, s * 0.7, 0.003), 8, 3)
    root, parts = cl.finish()
    return root, parts, {"kind": "cricket_bat", "note": "face +Y (up, toward the match camera), spine -Y"}


STRIP = [
    ("e0242c", lambda p: True), ("ff7a72", lambda p: True), ("f7f2e8", lambda p: True),  # code gloves
    ("f4efe4", lambda p: p.y > 0.95 and abs(p.x) < 0.26 and p.z > -0.47
     and min((p - fist(-1)).length, (p - fist(1)).length) > 0.16),                       # towel loop and ends
    ("f4efe4", lambda p: p.y > 1.2 and abs(p.x) < 0.45 and p.z > -0.2),
    ("4a6ab8", lambda p: True),                                                          # towel stripes
]

CLOSEUPS = [
    ("Pouch Punch gloves (shown here; hidden at rest)", (0, 1.25, -0.6), 25, 20, 2.6, ()),
    ("hand wraps (gloves hidden at rest)", (0.28, 1.15, -0.45), 35, 15, 1.6),
    ("towel with stripes, fringe and sun patch", (0, 1.1, -0.45), 15, 10, 2.0),
    ("sweatband between the ears", (0, C.y + 0.25, -0.1), 25, 15, 1.8),
    ("trunks: drawstring bow, stitched sun", (0.15, 0.5, -0.5), 25, 5, 1.8),
    ("foot tape, and the cricket-ball prop", (0.35, 0.1, -0.5), 50, 20, 2.4),
]

if __name__ == "__main__":
    P.run("kangaroo", "Roo-Roo", build_acc, build_club, STRIP, CLOSEUPS, rest_hidden=("acc_glove_l", "acc_glove_r"))
