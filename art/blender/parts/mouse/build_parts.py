"""Xiao Shu ("First in the zodiac. First in the fight."): outfit details and his chopstick Club.

The speedy zodiac rat in his navy kung-fu hood and red headband: a bronze zodiac
coin on a red cord over his chest (the rat is first of the twelve, so the top mark
is lit yellow), a cloth strap across the chest stitched with a lightning zigzag
that holds his throwing star on his back, wrapped forearms, wrapped ankles with
lightning flashes on the slippers, and a tan belt pouch with a wedge of cheese
peeking out. The chopstick is red lacquer, square at the grip and round at the
tip, with a lightning-yellow cord grip, gold bolts and a red-and-yellow tassel.
Element: lightning speed (yellow), worked in as the stitching, the flashes and the
cord.

    blender -b --python art/blender/parts/mouse/build_parts.py -- [--render <dir>]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

import acc_kit as A  # noqa: E402

K = A.K
gv = A.gv
ANIMAL = "mouse"
TITLE = "Xiao Shu"
R, H, REACH = A.R, A.H, A.REACH
TORSO_H = H * 0.6
HR = R * 0.92
C = Vector((0, TORSO_H + HR * 0.55, 0))  # head centre (client.gd _build_mouse, _trunk)
TOP = C.y + HR * 1.55
FOOT = {s: Vector((s * R * 0.42, R * 0.12, -R * 0.1)) for s in (-1, 1)}

PIVOTS = {
    "arm_l": A.arm_frame(-1)[0], "arm_r": A.arm_frame(1)[0],
    "foot_l": FOOT[-1], "foot_r": FOOT[1],
}

PARTS = {
    "acc_zodiac_coin": "A bronze zodiac coin on a red cord: first of the twelve, so the top mark (the rat's) is lit lightning-yellow.",
    "acc_strap": "A cloth strap across the chest, stitched with a yellow lightning zigzag: the ninja-quick courier, his element.",
    "acc_shuriken": "His throwing star, kept on his back by the strap, its hub a cash coin (zodiac again) bound in yellow cord.",
    "acc_wraps_l": "Forearm wraps in grey with a yellow binding: a scrappy little fighter, hands taped for speed.",
    "acc_wraps_r": "The same on the right arm.",
    "acc_ankle_l": "Wrapped ankle and a lightning flash on the slipper: fastest feet in the zodiac (fastest charge).",
    "acc_ankle_r": "The same on the right foot.",
    "acc_cheese_pouch": "A tan belt pouch with a wedge of cheese peeking out, tied with yellow cord: he never goes anywhere without a snack.",
    "prop_cheese": "Select screen only: the wedge he clutches (showcase_pose add_props), with its holes.",
}

CLOSEUPS = [
    ("zodiac coin on its red cord", (0, 1.0, -0.36), 18, 10, 1.25),
    ("lightning-stitched strap", (0.0, 0.85, -0.3), -25, 25, 1.9),
    ("throwing star on the back", (0, 0.82, 0.5), 180, 25, 1.35),
    ("cheese pouch on the belt", (0.36, 0.42, -0.36), 45, 14, 1.15),
    ("wraps, ankle flash (right)", (0.38, 0.45, -0.15), 70, 10, 1.9),
    ("cheese prop (select screen)", tuple(A.arm_frame(-1)[0] + A.arm_frame(-1)[1] * 0.56 + Vector((0, 0, -0.05))), -30, 15, 1.0),
]


def materials():
    m = A.shared()
    m.update({
        "bronze": A.mat("bronze", "b8873a", 0.4),
        "bronze_dark": A.mat("bronze_dark", "6e4f22", 0.5),
        "red": A.mat("cord_red", "d4352c", 0.7),
        "yellow": A.mat("bolt_yellow", "f2c230", 0.5),
        "strap": A.mat("strap_grey", "5d6078", 0.85),
        "wrap": A.mat("wrap_grey", "8d8fa6", 0.9),
        "steel": A.mat("steel", "c9ccd4", 0.3),
        "pouch": A.mat("pouch_tan", "b08a5a", 0.85),
        "cheese": A.mat("cheese", "f6c843", 0.6),
        "hole": A.mat("cheese_hole", "d9a62a", 0.7),
        "lacquer": A.mat("lacquer_red", "b82a2a", 0.3),
        "lacquer_dark": A.mat("lacquer_dark", "7d1c1c", 0.4),
        "wood": A.mat("chopstick_wood", "dcbc8e", 0.7),
        "px_suit": A.mat("px_mouse_suit", "343c68"),
        "px_coat": A.mat("px_mouse_coat", "a8aab2"),
        "px_pink": A.mat("px_mouse_pink", "f2a3b2"),
        "px_dark": A.mat("px_mouse_dark", "1f2238"),
        "px_band": A.mat("px_mouse_band", "d4352c"),
        "px_white": A.mat("px_eye_white", "fdfaf2", 0.4),
        "px_ink": A.mat("px_eye_ink", "17130f", 0.4),
        "px_sash": A.mat("px_sash_slot", "3b6fd1"),
    })
    return m


# --- The stand-in of the code model -------------------------------------------------------

def proxy(m):
    out = []
    torso = K.blob("PX-torso", lambda bm: (A.capsule(bm, (0, TORSO_H * 0.5, 0), R, TORSO_H),
                                           A.ell(bm, (0, H * 0.4, -R * 0.5), (R * 0.55, R * 0.66, R * 0.385))),
                   voxel=0.02, smooth=3, faces=900, material=m["px_suit"])
    out.append(torso)

    def suit(bm):
        A.ell(bm, C, (HR, HR, HR))
        for side in (-1, 1):
            pv, down = A.arm_frame(side)
            K.chain(bm, [pv, pv + down * 0.5], [R * 0.24, R * 0.24], step=0.3)
        snout = A.on_sphere(C, HR * 0.8, 0, -0.2)
        K.chain(bm, [snout + Vector((0, 0, 0.15)), snout + Vector((0, 0, -HR * 0.42))], [HR * 0.36, HR * 0.12], step=0.3)
    out.append(K.blob("PX-suit", suit, voxel=0.018, smooth=3, faces=1600, material=m["px_suit"]))

    def coat(bm):
        A.oriented_sphere(bm, A.on_sphere(C, HR * 0.62, 0, 0.16), A.dir_(0, 0.16), (HR * 0.87, HR * 0.37, HR * 0.45), 18, 10)
        for side in (-1, 1):
            p = Vector((side * HR * 0.78, C.y + HR * 0.88, 0.02))
            n = A.godot_euler((math.pi / 2 - 0.5, -0.3 * side, -0.3 * side)).to_3x3() @ Vector((0, 1, 0))
            K.disc(bm, p, n, (HR * 0.74, HR * 0.74, 0.03), 18, 6)
    out.append(K.blob("PX-coat", coat, voxel=0.014, smooth=2, faces=1200, material=m["px_coat"]))

    def pink(bm):
        for side in (-1, 1):
            p = Vector((side * HR * 0.78, C.y + HR * 0.88, 0.02))
            n = A.godot_euler((math.pi / 2 - 0.5, -0.3 * side, -0.3 * side)).to_3x3() @ Vector((0, 1, 0))
            K.disc(bm, p - n * 0.03, n, (HR * 0.53, HR * 0.53, 0.012), 16, 5)
        A.sphere(bm, A.on_sphere(C, HR * 0.8, 0, -0.2) + Vector((0, 0, -HR * 0.47)), HR * 0.14, 10, 6)
        tail = [Vector((0, H * 0.15, R * 0.9)), Vector((0, 0.06, R * 1.7)), Vector((R * 0.5, 0.05, R * 2.4)),
                Vector((R * 1.1, 0.1, R * 2.7))]
        for i in range(3):
            A.rev(bm, tail[i], tail[i + 1], lambda t, i=i: 0.045 - 0.005 * (i + t), sides=6, rings=1)
    out.append(A.obj("PX-pink", pink, m["px_pink"], smooth=True))

    def dark(bm):
        for side in (-1, 1):
            pv, down = A.arm_frame(side)
            A.ell(bm, pv + down * 0.5587, (R * 0.24, R * 0.22, R * 0.26), segs=12, rings=8)
            A.capsule(bm, FOOT[side] + Vector((0, 0, -R * 0.4)), R * 0.17, R * 0.9, (math.pi / 2, 0, 0))
    out.append(K.blob("PX-dark", dark, voxel=0.016, smooth=2, faces=900, material=m["px_dark"]))
    # The red headband (client.gd _headband at y = 0.5 of the head).
    y = 0.5
    rad = HR * math.sqrt(1 - y * y)
    out.append(A.obj("PX-band", lambda bm: A.torus(bm, C + Vector((0, HR * y, 0)), (0, 1, 0), rad * 1.03, 0.03, 24, 6,
                                                   scale=(1, 1.6, 1)), m["px_band"], smooth=True))
    out += A.eyes(C, HR, 0.34, 0.17, 0.17, m["px_white"], m["px_ink"], 1.04)
    out.append(A.slot_sash(m["px_sash"]))
    return out


# --- Accessories ------------------------------------------------------------------------

def zodiac_coin(m):
    at = Vector((0, 0.96, -0.392))
    n = Vector((0, 0.3, -1)).normalized()
    face, hole = bmesh.new(), bmesh.new()
    A.coin(face, hole, at, n, 0.085, 0.018)
    coin = A.obj_bm("acc_zodiac_coin", face, m["bronze"])
    A.auto_smooth(coin, 35)
    right, u, _ = A.frame(n)

    def marks(bm):  # four raised characters round the hole, as on a cash coin
        for d in (u, -u, right, -right):
            A.box(bm, at + d * 0.052 + n * 0.012, (0.022, 0.022, 0.008), basis=A.oriented(n, u).to_3x3())
    mk = A.obj("acc_zodiac_coin_marks", marks, m["bronze_dark"])
    hole_ob = A.obj_bm("acc_zodiac_coin_hole", hole, m["ink"])
    lit = A.obj("acc_zodiac_coin_rat", lambda bm: A.slab(bm, A.ring_pts(0.014, 8), at + u * 0.072 + n * 0.009, n, thick=0.006),
                m["yellow"])

    def cord(bm):
        top = at + u * 0.1
        A.pan_knot(bm, top, n, 0.022)
        A.torus(bm, (0, 1.05, 0.0), (0, 1, 0), 0.325, 0.009, segs=14, sides=4,
                arc=(-math.pi / 2 + 0.55, 1.5 * math.pi - 0.55))
        for s in (-1, 1):
            a = 0.55
            p = Vector((s * math.sin(a) * 0.325, 1.05, -math.cos(a) * 0.325))
            A.tube_path(bm, [p, Vector((s * 0.06, 1.03, -0.36)), top + u * 0.03], 0.009, 4)
    return [coin, mk, hole_ob, lit, A.obj("acc_zodiac_cord", cord, m["red"], smooth=True)]


STRAP_N = Vector((0.707, -0.707, 0))
STRAP_C = Vector((-0.025, 0.8, 0))
STRAP_W = 0.055


def strap(m, torso):
    keep = lambda p: abs((p - STRAP_C).dot(STRAP_N)) < STRAP_W and 0.71 < p.y < 1.13
    planes = [(STRAP_C + STRAP_N * d, STRAP_N) for d in (-STRAP_W, STRAP_W)] + [((0, 0.71, 0), (0, 1, 0))]
    band = K.shell(torso, "acc_strap", keep, m["strap"], 0.02, 0.028, planes)
    tree = K.bvh_of(torso)

    def stitch(bm):
        along = Vector((-0.707, -0.707, 0))
        pts = []
        for i in range(11):
            t = -0.24 + 0.042 * i
            o = STRAP_C + along * t + STRAP_N * (0.022 if i % 2 else -0.022)
            p, nn = K.surface(tree, Vector((o.x, o.y, 0)), (0, 0, -1))
            pts.append(p + nn * 0.052)
        A.tube_path(bm, pts, 0.007, 4)
    return [band, A.obj("acc_strap_stitch", stitch, m["yellow"], smooth=True)]


def shuriken_pts():
    pts = []
    for i in range(4):
        a = math.pi / 2 + i * math.pi / 2
        for rr, da in ((0.055, -0.78), (0.11, -0.42), (0.205, 0.0), (0.12, 0.05), (0.07, 0.45)):
            pts.append((math.cos(a + da) * rr, math.sin(a + da) * rr))
    return pts


def shuriken(m):
    at = Vector((0, 0.84, 0.505))
    n = Vector((0, 0.3, 1)).normalized()
    star = A.obj("acc_shuriken", lambda bm: A.slab(bm, shuriken_pts(), at, n, thick=0.008, back=0.008), m["steel"])
    A.auto_smooth(star, 30)
    hub, hole = bmesh.new(), bmesh.new()
    A.coin(hub, hole, at + n * 0.009, n, 0.05, 0.012)
    return [star, A.obj_bm("acc_shuriken_hub", hub, m["yellow"]), A.obj_bm("acc_shuriken_hole", hole, m["ink"])]


def wraps(m, side):
    pv, down = A.arm_frame(side)
    nm = "l" if side < 0 else "r"

    def build(bm):
        _, u, _ = A.frame(down, (0, 0, -1))
        for k, f in enumerate((0.35, 0.41)):
            tilt = (u * (0.25 if k % 2 else -0.25) + down).normalized()
            A.torus(bm, pv + down * f, tilt, 0.116, 0.019, segs=10, sides=3)
    bind = A.obj(f"acc_wraps_{nm}_bind", lambda bm: A.torus(bm, pv + down * 0.465, down, 0.112, 0.012, segs=10, sides=3),
                 m["yellow"], smooth=True)
    return [A.obj(f"acc_wraps_{nm}", build, m["wrap"], smooth=True), bind]


def ankle(m, side):
    f = FOOT[side]
    nm = "l" if side < 0 else "r"
    wrap = A.obj(f"acc_ankle_{nm}", lambda bm: (A.torus(bm, f + Vector((0, 0.01, -0.05)), (0, 0.25, -1), 0.088, 0.017, 10, 3),
                                                 A.torus(bm, f + Vector((0, 0.01, -0.1)), (0, -0.25, -1), 0.086, 0.016, 10, 3)),
                 m["wrap"], smooth=True)
    flash = A.obj(f"acc_ankle_{nm}_flash", lambda bm: A.slab(bm, [(y, x) for x, y in A.bolt_pts(0.16)],
                                                            f + Vector((side * 0.07, 0.0, -0.22)), (side, 0.35, 0),
                                                            up=(0, 0, -1), thick=0.008, back=0.01), m["yellow"])
    return [wrap, flash]


def cheese_wedge(bm_c, bm_h, at, rot, w, h, d, holes=True):
    """A wedge of cheese: a right triangle (w by h) in its XY, d deep along Z."""
    mtx = A.godot_euler(rot)
    tri = [Vector((-w / 2, h / 2, 0)), Vector((-w / 2, -h / 2, 0)), Vector((w / 2, -h / 2, 0))]
    vs = []
    for z in (-d / 2, d / 2):
        vs.append([bm_c.verts.new(gv(at) + (mtx.to_3x3() @ (p + Vector((0, 0, z))))) for p in tri])
    bm_c.faces.new(vs[0])
    bm_c.faces.new(list(reversed(vs[1])))
    for i in range(3):
        j = (i + 1) % 3
        bm_c.faces.new((vs[0][i], vs[0][j], vs[1][j], vs[1][i]))
    if holes:
        for x, y, z in ((-0.12, -0.05, -0.5), (0.1, -0.06, 0.5), (-0.2, 0.08, 0.5), (0.05, -0.2, -0.5)):
            p = gv(at) + mtx.to_3x3() @ Vector((x * w * 1.6, y * h * 2.2, z * d * 1.02))
            nn = mtx.to_3x3() @ Vector((0, 0, 1 if z > 0 else -1))
            K.disc(bm_h, p, nn, (w * 0.085, w * 0.085, 0.006), 8, 3)


def pouch(m):
    at = Vector((0.355, 0.415, -0.355))
    out_n = Vector((0.707, 0, -0.707))

    def sack(bm):
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0)
        for v in bm.verts:
            x, y, z = v.co.x, v.co.z, v.co.y
            pinch = 1.0 - 0.35 * max(0.0, y) ** 2
            v.co = Vector((x * 0.1 * pinch, y * 0.105, z * 0.075 * pinch))
        rot = A.oriented(out_n).to_3x3()
        for v in bm.verts:
            v.co = at + rot @ Vector((v.co.x, v.co.y, v.co.z))
    sk = A.obj("acc_cheese_pouch", sack, m["pouch"], smooth=True)
    cz, hz = bmesh.new(), bmesh.new()
    cheese_wedge(cz, hz, at + Vector((0.0, 0.12, 0.0)), (0.0, -0.78, 0.25), 0.11, 0.07, 0.06, holes=False)
    ch = A.obj_bm("acc_cheese_pouch_cheese", cz, m["cheese"])
    hz.free()

    def cord(bm):
        A.torus(bm, at + Vector((0, 0.08, 0)), (0, 1, 0), 0.058, 0.01, 10, 3)
        kb, fb = bm, bm
        A.tassel(kb, fb, at + Vector((0.03, 0.07, -0.06)), 0.07, 0.014)
        A.tube_path(bm, [at + Vector((0, 0.09, 0.05)), Vector((0.33, 0.55, -0.3))], 0.008, 4)
    return [sk, ch, A.obj("acc_cheese_pouch_cord", cord, m["yellow"], smooth=True)]


def prop_cheese(m):
    pv, down = A.arm_frame(-1)
    at = pv + down * (H * 0.3 * 0.96) + Vector((0, 0, -R * 0.12))
    cz, hz = bmesh.new(), bmesh.new()
    cheese_wedge(cz, hz, at, (0.0, 0.4, 0.15), R * 0.75, R * 0.5, R * 0.42)
    return [A.obj_bm("prop_cheese", cz, m["cheese"]), A.obj_bm("prop_cheese_holes", hz, m["hole"], smooth=True)]


def accessories(m, ctx):
    torso = ctx["proxy"][0]
    return [
        ("acc_zodiac_coin", "Body", zodiac_coin(m)),
        ("acc_strap", "Body", strap(m, torso)),
        ("acc_shuriken", "Body", shuriken(m)),
        ("acc_wraps_l", "arm_l", wraps(m, -1)),
        ("acc_wraps_r", "arm_r", wraps(m, 1)),
        ("acc_ankle_l", "foot_l", ankle(m, -1)),
        ("acc_ankle_r", "foot_r", ankle(m, 1)),
        ("acc_cheese_pouch", "Body", pouch(m)),
        ("prop_cheese", "arm_l", prop_cheese(m)),
    ]


# --- The Club: a giant lacquered chopstick ----------------------------------------------------

SQ = 0.053   # half-diagonal of the square section
SQUARE_END = -0.55
TIP_START = -1.28


def club(m, ctx):
    out = []
    sq = dict(sides=4, phase=math.pi / 4, up=(0, 1, 0))
    out.append(A.obj("club_lacquer", lambda bm: (A.rev(bm, (0, 0, 0.07), (0, 0, SQUARE_END), lambda t: SQ - 0.004 * t, rings=1, **sq),
                                                  A.rev(bm, (0, 0, SQUARE_END), (0, 0, TIP_START), lambda t: 0.043 - 0.009 * t,
                                                        sides=10, rings=2, up=(0, 1, 0))), m["lacquer"]))

    def gold(bm):
        A.rev(bm, (0, 0, 0.115), (0, 0, 0.065), lambda t: SQ + 0.006, rings=1, **sq)          # end cap
        A.cone(bm, (0, 0, 0.114), (0, 0, 0.15), SQ * 0.75, 0.0, 4)
        A.rev(bm, (0, 0, -0.12), (0, 0, -0.19), lambda t: SQ + 0.005, rings=1, **sq)          # ferrule
        A.rev(bm, (0, 0, SQUARE_END + 0.03), (0, 0, SQUARE_END - 0.03), lambda t: 0.05, sides=10, rings=1, up=(0, 1, 0))
        face = SQ * math.cos(math.pi / 4)
        for nrm, upv in (((0, 1, 0), (0, 0, -1)), ((1, 0, 0), (0, 0, -1))):  # lightning bolts down two faces
            c = Vector(nrm) * (face - 0.001) + Vector((0, 0, -0.37))
            A.slab(bm, [(x * 0.45, y) for x, y in A.bolt_pts(0.28)], c, nrm, upv, thick=0.004)
    out.append(A.obj("club_gold", gold, m["gold"]))

    def cord(bm):  # the yellow cord grip, wound round the square end
        for k in range(5):
            z = 0.04 - k * 0.032
            tilt = Vector((0, 0.18 if k % 2 else -0.18, -1)).normalized()
            A.torus(bm, (0, 0, z), tilt, SQ * 0.82, 0.012, segs=4, sides=3, arc=(math.pi / 4, math.pi / 4 + 2 * math.pi))
    out.append(A.obj("club_grip", cord, m["yellow"]))
    out.append(A.obj("club_tip_ring", lambda bm: A.rev(bm, (0, 0, TIP_START + 0.012), (0, 0, TIP_START - 0.012),
                                                      lambda t: 0.036, sides=10, rings=1), m["lacquer_dark"]))
    out.append(A.obj("club_tip", lambda bm: A.rev(bm, (0, 0, TIP_START), (0, 0, -REACH), lambda t: 0.034 - 0.02 * t ** 1.3,
                                                  sides=10, rings=3), m["wood"], smooth=True))
    kn, fr = bmesh.new(), bmesh.new()
    top = Vector((0, 0, 0.15))
    A.tube_path(kn, [top, top + Vector((0, -0.03, 0.03)), top + Vector((0, -0.08, 0.04))], 0.006, 4)
    A.pan_knot(kn, top + Vector((0, -0.11, 0.04)), (1, 0, 0), 0.024)
    A.tassel(kn, fr, top + Vector((0, -0.16, 0.04)), 0.13, 0.02)
    out.append(A.obj_bm("club_tassel_knot", kn, m["red"], smooth=True))
    out.append(A.obj_bm("club_tassel", fr, m["yellow"], smooth=True))
    return [(None, out)]


CLUB_GRIP_VIEW = (0, 0.0, -0.05)
CLUB_FAR_VIEW = (0, 0.0, -1.35)
_paw = A.arm_frame(1)[0] + A.arm_frame(1)[1] * 0.5587
HELD = (tuple(_paw + Vector((0, 0.05, -0.08))), A.aim((-0.12, -0.3, -1.0), (0, 1, 0)))

MANIFEST_NOTES = {
    "prop_cheese": "Select screen only (showcase_pose add_props builds a plain wedge there today); same place and turn.",
    "acc_strap": "Fitted to the code model's capsule torso; it tucks under the slot sash's top edge.",
    "club": "Grip (origin) on the yellow cord just below the gold end cap; the wooden tip ends at exactly -reach.",
}


if __name__ == "__main__":
    import sys as _s
    A.run(_s.modules[__name__])
