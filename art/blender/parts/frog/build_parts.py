"""Lily-Za ("Ping. Pong. Gone."): outfit details and the ping-pong paddle Club.

The laid-back ping-pong champ: a ribbed terry sweatband with a red stripe and a
lily-pad badge, his lily pad worn like a hat on the back of his head with a lotus
in bloom and a drop of pond water on it, terry wristbands, a champion's medal on a
red ribbon (a paddle embossed on it), a net of spare balls on his right hip and his
gourd of cold tea on the left, corked with a leaf and tied with red cord. The
paddle is a giant Chinese-style blade: layered wood with green edge tape, red
rubber with pond-ripple rings and a lily-pad logo, black on the back, and a red
knot tassel on the handle. Element: pond water and lily pads.

    blender -b --python art/blender/parts/frog/build_parts.py -- [--render <dir>]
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
ANIMAL = "frog"
TITLE = "Lily-Za"
R, H, REACH = A.R, A.H, A.REACH
BODY_C = Vector((0, R * 1.1, 0))
BODY_RAD = Vector((R * 1.05, R * 1.15, R))
HC = Vector((0, R * 2.35, -R * 0.15))           # head centre (client.gd _build_frog)
HEAD_RAD = Vector((R * 1.45, R * 0.62, R * 1.18))
EYE = Vector((R * 0.6, R * 2.35 + R * 0.45, -R * 0.4))
TOP = EYE.y + R * 0.36
GOURD = Vector((-R * 1.0, H * 0.32, -R * 0.25))  # rig "gourd"
PAD = HC + Vector((0, R * 0.55, R * 0.45))
PAD_ROT = (0.35, 0, 0.1)


def arm_ends(side):
    return Vector((side * R * 0.85, R * 1.45, -R * 0.2)), Vector((side * R * 1.05, R * 0.85, -R * 0.55))


PIVOTS = {"gourd": GOURD}

PARTS = {
    "acc_sweatband": "A ribbed terry sweatband with a red stripe: the sporty champ, even if he barely breaks a sweat.",
    "acc_sweatband_badge": "A lily-pad badge on its front: his pond, his brand.",
    "acc_lilypad": "His lily pad worn like a hat, veined, a lotus in bloom and a bead of pond water on it: laid-back and at home.",
    "acc_wristbands": "Terry wristbands with red stripes: a ping-pong player's kit (the arms are on the body in the code model).",
    "acc_medal": "A champion's gold medal pinned under his belt on a red ribbon, a paddle embossed on it: he's the champ and he knows it.",
    "acc_ball_net": "A net of spare orange balls on the right hip: always ready for the next point (Ping. Pong. Gone.).",
    "acc_gourd": "His gourd of cold tea, corked with a leaf and tied with red cord: the unhurried sip between rallies.",
}

CLOSEUPS = [
    ("sweatband and lily-pad badge", (0, 1.1, -0.55), 18, 10, 1.4),
    ("lily-pad hat, lotus, water drop", (0.05, 1.32, 0.12), 150, 48, 1.4),
    ("champion's medal, pinned under the sash", (0.12, 0.5, -0.45), 15, 6, 1.1),
    ("terry wristband (right)", (0.46, 0.44, -0.22), 55, 15, 1.0),
    ("gourd of cold tea (left hip)", (-0.5, 0.43, -0.12), -65, 10, 1.15),
    ("net of spare balls (right hip)", (0.5, 0.42, -0.08), 75, 12, 1.15),
]


def materials():
    m = A.shared()
    m.update({
        "terry": A.mat("terry_white", "f4f1e8", 0.95),
        "red": A.mat("band_red", "d0362e", 0.7),
        "lily": A.mat("lily_green", "3f8f3a", 0.6),
        "lily_light": A.mat("lily_light", "6fbf4a", 0.6),
        "lotus": A.mat("lotus_pink", "f7b6cf", 0.6),
        "lotus_gold": A.mat("lotus_gold", "f2d04a", 0.5),
        "water": A.mat("water_drop", "9fd8f5", 0.1),
        "ball": A.mat("ball_orange", "f5a03a", 0.4),
        "net": A.mat("net_cord", "e9e2cf", 0.9),
        "gourd": A.mat("gourd_shell", "c98b3a", 0.5),
        "cord": A.mat("cord_dark_red", "8b1e1e", 0.7),
        "cork": A.mat("cork", "6b4a2a", 0.9),
        "wood": A.mat("paddle_wood", "c79a5b", 0.6),
        "wood_dark": A.mat("paddle_wood_dark", "8e6a3a", 0.6),
        "rubber_red": A.mat("rubber_red", "d02a2e", 0.55),
        "rubber_red_dark": A.mat("rubber_red_dark", "a01f24", 0.6),
        "rubber_black": A.mat("rubber_black", "1d1d20", 0.6),
        "px_skin": A.mat("px_frog_skin", "5fae3c"),
        "px_belly": A.mat("px_frog_belly", "e2eaa6"),
        "px_white": A.mat("px_eye_white", "fdfaf2", 0.4),
        "px_ink": A.mat("px_eye_ink", "17130f", 0.4),
        "px_sash": A.mat("px_sash_slot", "3b6fd1"),
    })
    return m


# --- The stand-in of the code model -------------------------------------------------------

def proxy(m):
    out = []

    def skin(bm):
        A.ell(bm, BODY_C, BODY_RAD)
        A.ell(bm, HC, HEAD_RAD, segs=24, rings=12)
        for s in (-1, 1):
            A.ell(bm, Vector((s * EYE.x, EYE.y, EYE.z)), (R * 0.36,) * 3)
            A.ell(bm, (s * R * 0.95, R * 0.35, R * 0.1), (R * 0.3, R * 0.3, R * 0.7))
            A.ell(bm, (s * R * 0.8, 0.04, -R * 0.6), (R * 0.42, R * 0.08, R * 0.38), (0, -0.3 * s, 0))
            a, b = arm_ends(s)
            K.chain(bm, [a, b], [R * 0.15, R * 0.15], step=0.3)
    out.append(K.blob("PX-skin", skin, voxel=0.018, smooth=3, faces=2400, material=m["px_skin"]))

    def belly(bm):
        A.ell(bm, (0, R * 0.95, -R * 0.4), (R * 0.72, R * 0.79, R * 0.576))
        A.ell(bm, HC + Vector((0, -R * 0.2, -R * 0.18)), (R * 1.275, R * 0.38, R * 0.935))
    out.append(K.blob("PX-belly", belly, voxel=0.018, smooth=2, faces=1000, material=m["px_belly"]))
    for s in (-1, 1):
        e = Vector((s * EYE.x, EYE.y, EYE.z))
        n = A.dir_(0.08 * s + 0.2 * s, 0.3)
        out.append(A.obj(f"PX-eye{s}", lambda bm, e=e, n=n: K.disc(bm, e + n * R * 0.3, n, (R * 0.2, R * 0.2, R * 0.08), 12, 6),
                         m["px_white"], smooth=True))
        out.append(A.obj(f"PX-pupil{s}", lambda bm, e=e, n=n: K.disc(bm, e + n * R * 0.36, n, (R * 0.1, R * 0.12, R * 0.05),
                                                                    10, 5), m["px_ink"], smooth=True))
    grin = []
    for i in range(9):
        k = -1 + 2 * i / 8
        grin.append(HC + Vector((k * R * 1.02, -R * 0.2 + R * 0.12 * k * k + 0.03 * k, -R * 1.13 * math.sqrt(1 - 0.55 * k * k))))
    out.append(A.obj("PX-grin", lambda bm: A.tube_path(bm, grin, 0.022, 5), m["px_ink"], smooth=True))
    out.append(A.slot_sash(m["px_sash"]))
    return out


# --- Accessories ------------------------------------------------------------------------

BAND_Y = HC.y + R * 0.08


def _band_point(a, off, h):
    rx = HEAD_RAD.x * math.sqrt(1 - ((BAND_Y - HC.y) / HEAD_RAD.y) ** 2)
    rz = HEAD_RAD.z * rx / HEAD_RAD.x
    p = Vector((math.sin(a) * rx, BAND_Y, HC.z - math.cos(a) * rz))
    d = Vector((math.sin(a) / rx, 0, -math.cos(a) / rz)).normalized()
    return p + d * off + Vector((0, h, 0))


def sweatband(m):
    steps = 16
    sec = [(-0.03, -0.04), (0.008, -0.042), (0.016, 0.0), (0.008, 0.042), (-0.03, 0.04), (-0.035, 0.0)]
    band = A.obj("acc_sweatband", lambda bm: A.sweep(bm, [[_band_point(2 * math.pi * i / steps, o + (0.004 if i % 2 else 0), h)
                                                           for o, h in sec] for i in range(steps)], closed=True),
                 m["terry"], smooth=True)
    st = [(0.01, -0.013), (0.024, -0.013), (0.024, 0.013), (0.01, 0.013)]
    stripe = A.obj("acc_sweatband_stripe", lambda bm: A.sweep(bm, [[_band_point(2 * math.pi * i / steps, o, h) for o, h in st]
                                                                   for i in range(steps)], closed=True), m["red"])

    def badge(bm):
        at = _band_point(0, 0.024, 0)
        A.slab(bm, pad_pts(0.06, 14), at, (0, 0, -1), thick=0.01)
    bl = A.obj("acc_sweatband_badge", badge, m["lily"])
    dot = A.obj("acc_sweatband_badge_bloom", lambda bm: A.slab(bm, A.flower_pts(0.018, 5, 10), _band_point(0, 0.034, 0.012) +
                                                               Vector((0.015, 0, 0)), (0, 0, -1), thick=0.006), m["lotus"])
    return [band, stripe], [bl, dot]


def pad_pts(rad, k=16, notch=0.5):
    """A lily pad: a disc with a wedge notched out of it at the bottom."""
    pts = [(0.0, -rad * 0.05)]
    for i in range(k + 1):
        a = -math.pi / 2 + notch / 2 + (2 * math.pi - notch) * i / k
        pts.append((math.cos(a) * rad, math.sin(a) * rad))
    return pts


def lilypad(m):
    rot = A.godot_euler(PAD_ROT).to_3x3()
    n = rot @ Vector((0, 1, 0))
    fwd = rot @ Vector((0, 0, -1))  # the notch points back (toward +Z), so 'up' in the pad's plane is forward
    pad = A.obj("acc_lilypad", lambda bm: A.slab(bm, pad_pts(R * 0.8, 22, 0.55), PAD, n, fwd, thick=0.016, back=0.016),
                m["lily"])
    A.auto_smooth(pad, 30)

    def veins(bm):
        right, u, _ = A.frame(n, fwd)
        for ang in (-1.9, -1.1, -0.35, 0.35, 1.1, 1.9, 3.0):
            d = u * math.cos(ang) + right * math.sin(ang)
            A.slab(bm, [(-0.008, 0.02), (0.008, 0.02), (0.003, R * 0.68), (-0.003, R * 0.68)], PAD + n * 0.016, n, d, thick=0.005)
    bloom_at = PAD + Vector((R * 0.35, R * 0.1, R * 0.05)) + n * 0.01

    def petals(bm):
        right, u, _ = A.frame(n, fwd)
        for ring, (cnt, tilt, size) in enumerate(((6, 0.55, 1.0), (4, 0.25, 0.8))):
            for k in range(cnt):
                a = 2 * math.pi * (k + 0.5 * ring) / cnt
                out = right * math.cos(a) + u * math.sin(a)
                axis = (n * math.cos(tilt) + out * math.sin(tilt)).normalized()
                A.oriented_sphere(bm, bloom_at + out * 0.05 * size + axis * 0.05 * size, out,
                                  (0.035 * size, 0.06 * size, 0.012), 5, 3, axis)
    drop = A.obj("acc_lilypad_drop", lambda bm: (A.sphere(bm, PAD + n * 0.035 - A.frame(n, fwd)[0] * 0.12 + fwd * 0.05, 0.03, 8, 5),
                                                  A.cone(bm, PAD + n * 0.05 - A.frame(n, fwd)[0] * 0.12 + fwd * 0.05,
                                                         PAD + n * 0.085 - A.frame(n, fwd)[0] * 0.12 + fwd * 0.05, 0.024, 0.0, 8)),
                 m["water"], smooth=True)
    return [pad, A.obj("acc_lilypad_veins", veins, m["lily_light"]), A.obj("acc_lilypad_lotus", petals, m["lotus"], smooth=True),
            A.obj("acc_lilypad_lotus_heart", lambda bm: A.sphere(bm, bloom_at + n * 0.03, 0.028, 8, 5, (1, 0.6, 1)),
                  m["lotus_gold"], smooth=True), drop]


def wristbands(m):
    terry, red = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        a, b = arm_ends(s)
        axis = (b - a).normalized()
        at = a.lerp(b, 0.75)
        A.torus(terry, at, axis, R * 0.175, R * 0.045, segs=10, sides=4)
        A.torus(red, at, axis, R * 0.205, R * 0.018, segs=10, sides=3)
    return [A.obj_bm("acc_wristbands", terry, m["terry"], smooth=True), A.obj_bm("acc_wristbands_stripe", red, m["red"], smooth=True)]


def medal(m):
    # Pinned under the slot sash's front edge, right of its knot: a belt medal.
    at = Vector((0.13, 0.45, -0.468))
    n = Vector((0.25, 0.05, -1)).normalized()
    disc = A.obj("acc_medal", lambda bm: A.slab(bm, A.ring_pts(0.068, 16), at, n, thick=0.008, back=0.008), m["gold"])
    A.auto_smooth(disc, 35)
    right, u, _ = A.frame(n)

    def paddle(bm):
        A.slab(bm, A.ring_pts(0.03, 12), at + u * 0.01 + n * 0.008, n, thick=0.005)
        A.slab(bm, [(-0.008, -0.012), (0.008, -0.012), (0.009, -0.05), (-0.009, -0.05)], at + u * 0.01 + n * 0.008, n, thick=0.005)
    emb = A.obj("acc_medal_paddle", paddle, m["red"])

    def ribbon(bm):
        top = at + u * 0.07
        A.torus(bm, top - u * 0.004, right, 0.012, 0.004, 8, 3)
        for s in (-1, 1):  # a short ribbon in a V up under the sash
            K.ribbon(bm, [top + right * s * 0.01 + u * 0.008, top + right * s * 0.03 + u * 0.05 + n * 0.004,
                          top + right * s * 0.045 + u * 0.1 + n * 0.006], [0.03, 0.032, 0.032], normal_hint=n, thick=0.006)
    return [disc, emb, A.obj("acc_medal_ribbon", ribbon, m["red"])]


def ball_net(m):
    c = Vector((0.505, 0.4, -0.1))
    balls = A.obj("acc_ball_net", lambda bm: [A.sphere(bm, c + d, 0.048, 7, 4) for d in
                                              (Vector((0, 0.04, -0.03)), Vector((0.02, -0.035, 0.035)), Vector((-0.02, -0.04, -0.05)))],
                  m["ball"], smooth=True)

    def net(bm):
        A.torus(bm, c, (0, 1, 0), 0.075, 0.005, 10, 3, scale=(1, 1, 1))
        A.torus(bm, c, (1, 0, 0.2), 0.09, 0.005, 10, 3)
        A.torus(bm, c, (0, 0, 1), 0.088, 0.005, 10, 3)
        A.tube_path(bm, [c + Vector((0, 0.09, 0)), Vector((0.47, 0.55, -0.08))], 0.007, 4)
    return [balls, A.obj("acc_ball_net_cord", net, m["net"], smooth=True)]


def gourd(m):
    base = GOURD + Vector((-R * 0.08, -R * 0.6, 0))
    s = R * 0.26
    y0, y1 = base.y - s, base.y + s * 2.0

    def prof(t):
        y = y0 + (y1 - y0) * t
        lower = math.sqrt(max(0.0, s * s - (y - base.y) ** 2))
        uc = base.y + s * 1.3
        upper = math.sqrt(max(0.0, (s * 0.66) ** 2 - (y - uc) ** 2))
        return max(lower, upper, s * 0.3 if y < y1 - 0.01 else s * 0.28)

    shell = A.obj("acc_gourd", lambda bm: A.rev(bm, (base.x, y0, base.z), (base.x, y1, base.z), prof, sides=9, rings=9,
                                                up=(0, 0, -1)), m["gourd"], smooth=True)

    def cord(bm):
        waist = Vector((base.x, base.y + s * 0.85, base.z))
        A.torus(bm, waist, (0, 1, 0), s * 0.38, 0.012, 10, 3)
        front = waist + Vector((0.0, 0, -s * 0.4))
        A.sphere(bm, front, 0.018, 6, 4)
        for k in (-1, 1):
            A.tube_path(bm, [front, front + Vector((k * 0.02, -0.06, -0.01)), front + Vector((k * 0.03, -0.11, 0.0))], 0.007, 4)
        A.tube_path(bm, [Vector((base.x, y1, base.z)), GOURD], 0.008, 4)
    stopper = A.obj("acc_gourd_cork", lambda bm: A.rev(bm, (base.x, y1 - 0.01, base.z), (base.x, y1 + s * 0.35, base.z),
                                                      lambda t: s * 0.2 - s * 0.04 * t, sides=8, rings=1), m["cork"])
    leaf = A.obj("acc_gourd_leaf", lambda bm: K.ribbon(bm, [Vector((base.x, y1 + s * 0.3, base.z)),
                                                           Vector((base.x - 0.04, y1 + s * 0.5, base.z - 0.03)),
                                                           Vector((base.x - 0.09, y1 + s * 0.45, base.z - 0.05))],
                                                      [0.01, 0.035, 0.004], normal_hint=(0, 1, 0), thick=0.006), m["lily_light"])
    return [shell, A.obj("acc_gourd_cord", cord, m["cord"], smooth=True), stopper, leaf]


def accessories(m, ctx):
    band, badge = sweatband(m)
    return [
        ("acc_sweatband", "Body", band),
        ("acc_sweatband_badge", "Body", badge),
        ("acc_lilypad", "Body", lilypad(m)),
        ("acc_wristbands", "Body", wristbands(m)),
        ("acc_medal", "Body", medal(m)),
        ("acc_ball_net", "Body", ball_net(m)),
        ("acc_gourd", "gourd", gourd(m)),
    ]


# --- The Club: a giant ping-pong paddle --------------------------------------------------

BR = (REACH - 0.8) * 0.5      # blade radius, 0.4
BZ = -(REACH - BR)            # blade centre, -1.2


def club(m, ctx):
    out = []

    def handle_prof(t):
        if t < 0.12:
            return 0.068 - 0.15 * t
        if t > 0.9:
            return 0.05 + 0.25 * (t - 0.9)
        return 0.05
    out.append(A.obj("club_handle", lambda bm: A.rev(bm, (0, 0, 0.06), (0, 0, BZ + BR - 0.06), handle_prof, sides=10, rings=8,
                                                    ry=0.75, up=(0, 1, 0)), m["wood"], smooth=True))

    def dark(bm):
        for z in (0.0, -0.06):
            A.rev(bm, (0, 0, z + 0.012), (0, 0, z - 0.012), lambda t: 0.06, sides=10, rings=1, ry=0.78, up=(0, 1, 0))
        A.rev(bm, (0, 0, 0.065), (0, 0, 0.055), lambda t: 0.072, sides=10, rings=1, ry=0.78, up=(0, 1, 0))
    out.append(A.obj("club_handle_bands", dark, m["wood_dark"], smooth=True))
    up = (0, 0, -1)
    out.append(A.obj("club_handle_logo", lambda bm: A.slab(bm, pad_pts(0.03, 10), (0, 0.036, -0.4), (0, 1, 0), up, thick=0.006),
                     m["lily"]))
    out.append(A.obj("club_blade", lambda bm: A.slab(bm, A.ring_pts(BR - 0.012, 32), (0, -0.015, BZ), (0, 1, 0), up, thick=0.03),
                     m["wood"]))
    out.append(A.obj("club_edge_tape", lambda bm: A.slab(bm, A.ring_pts(BR, 32), (0, -0.011, BZ), (0, 1, 0), up, thick=0.022),
                     m["lily"]))
    out.append(A.obj("club_rubber_red", lambda bm: A.slab(bm, A.ring_pts(BR - 0.02, 32), (0, 0.015, BZ), (0, 1, 0), up,
                                                         thick=0.01), m["rubber_red"]))
    out.append(A.obj("club_rubber_black", lambda bm: A.slab(bm, A.ring_pts(BR - 0.02, 32), (0, -0.025, BZ), (0, 1, 0), up,
                                                           thick=0.01), m["rubber_black"]))
    out.append(A.obj("club_ripples", lambda bm: [A.torus(bm, (0.04, 0.025, BZ + 0.03), (0, 1, 0), r, 0.007, 24, 3,
                                                         scale=(1, 0.5, 1)) for r in (0.16, 0.26)], m["rubber_red_dark"], smooth=True))
    out.append(A.obj("club_logo", lambda bm: A.slab(bm, pad_pts(0.07, 14), (-0.2, 0.025, BZ + 0.16), (0, 1, 0), up, thick=0.006),
                     m["lily"]))
    out.append(A.obj("club_logo_bloom", lambda bm: A.slab(bm, A.flower_pts(0.03, 5, 15), (-0.17, 0.031, BZ + 0.14), (0, 1, 0), up,
                                                         thick=0.005), m["lotus"]))
    kn, fr = bmesh.new(), bmesh.new()
    top = Vector((0, -0.04, 0.07))
    A.tube_path(kn, [top, top + Vector((0, -0.05, 0.02))], 0.006, 4)
    A.pan_knot(kn, top + Vector((0, -0.08, 0.025)), (1, 0, 0), 0.024)
    A.tassel(kn, fr, top + Vector((0, -0.13, 0.025)), 0.12, 0.02)
    out.append(A.obj_bm("club_tassel_knot", kn, m["red"], smooth=True))
    out.append(A.obj_bm("club_tassel", fr, m["lotus_gold"], smooth=True))
    return [(None, out)]


CLUB_GRIP_VIEW = (0, 0.0, -0.1)
CLUB_FAR_VIEW = (0, 0.0, BZ)
HELD = (tuple(arm_ends(1)[1] + Vector((0.03, 0.05, -0.05))), A.aim((-0.2, 0.05, -1.0), (1, 0.4, 0)))

MANIFEST_NOTES = {
    "arms": "The code model's frog arms are static limbs on the body (no arm pivots), so the wristbands hang on Body.",
    "club": "Grip (origin) at the flared handle end; the edge tape's far rim is at exactly -reach.",
}


if __name__ == "__main__":
    import sys as _s
    A.run(_s.modules[__name__])
