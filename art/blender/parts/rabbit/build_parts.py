"""Jade Rabbit ("You want an encore? Too bad."): outfit details and her jade guitar Club.

The rock star of the light Fighters, in wuxia dress: the studded leather vest gets a
stand-up mandarin collar fastened with a neon-pink frog button, her star shades,
a jade guitar pick on a cord (the Jade Rabbit of the moon), a moon-and-star patch
stitched on the back, a studded bracer on the fretting arm and cloth wraps on the
strumming one. The guitar is jade lacquer with neon binding, a ruyi-cloud headstock
and a sword tassel, because to her a guitar is a sword. Element: neon stage lights,
worked in as the hot pink of the binding, the star inlays and the clasp.

    blender -b --python art/blender/parts/rabbit/build_parts.py -- [--render <dir>]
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
ANIMAL = "rabbit"
TITLE = "Jade Rabbit"
R, H, REACH = A.R, A.H, A.REACH
TORSO_H = H * 0.6
HR = R * 0.9
C = Vector((0, TORSO_H + HR * 0.55, 0))  # head centre (client.gd _build_rabbit)
EAR_LEN = H * 0.42
TOP = C.y + HR * 0.62 + EAR_LEN * 0.9

PIVOTS = {
    "arm_l": A.arm_frame(-1)[0], "arm_r": A.arm_frame(1)[0],
    "shades": Vector((0, 0, 0)),  # FighterFace.extra "shades": slides down the nose to peek over
}

PARTS = {
    "acc_collar": "Rock-star swagger in kung-fu cut: a stand-up mandarin collar on the leather vest, studded, piped in jade.",
    "acc_clasp": "The neon-pink frog button (pankou) that fastens it: stage lights, her element.",
    "acc_shades": "Her signature star shades, now with a pink star rim, a star lens and a glint: the diva who won't do an encore.",
    "acc_pick_pendant": "A jade guitar pick on a cord, a pink star inlaid: she is the Jade Rabbit of the moon, and a guitarist.",
    "acc_back_patch": "A moon-and-star patch stitched on the vest's back, like a band's back patch: the jade moon, the neon star.",
    "acc_bracer_l": "A studded leather bracer on the fretting arm (the studded wristband she already wore), jade-edged.",
    "acc_wrap_r": "Kung-fu cloth wraps on the strumming wrist, a loose end flicking: she plays hard and fights fast (shortest dodge cooldown).",
}

CLOSEUPS = [
    ("collar, frog clasp, jade pick", (0, 1.0, -0.3), 22, 12, 1.7),
    ("star shades", (0, 1.45, -0.3), 28, 8, 1.4),
    ("studded bracer, left wrist", (-0.46, 0.82, -0.05), -62, 12, 1.25),
    ("cloth wraps, right wrist", (0.46, 0.82, -0.05), 62, 12, 1.25),
    ("moon-and-star back patch", (0, 0.86, 0.45), 180, 16, 1.4),
]


def materials():
    m = A.shared()
    m.update({
        "leather": A.mat("leather_black", "26232b", 0.55),
        "pink": A.mat("neon_pink", "e83a7a", 0.4),
        "lens": A.mat("lens_dark", "1b1622", 0.15),
        "wrap": A.mat("wrap_cream", "f1e6d4", 0.9),
        "cream": A.mat("patch_cream", "f6efe2", 0.85),
        "paint": A.mat("guitar_jade", "2fa36b", 0.3),
        "rosewood": A.mat("rosewood", "3a2420", 0.6),
        "lacquer": A.mat("lacquer_black", "1d1514", 0.3),
        "white": A.mat("glint_white", "fdfaf2", 0.3),
        # The stand-in of today's code model (never exported).
        "px_coat": A.mat("px_rabbit_coat", "dcc6a6"),
        "px_cream": A.mat("px_rabbit_cream", "f7efe2"),
        "px_pink": A.mat("px_rabbit_pink", "ea8f9b"),
        "px_vest": A.mat("px_rabbit_vest", "26232b"),
        "px_sash": A.mat("px_sash_slot", "3b6fd1"),
    })
    return m


# --- The stand-in of the code model -------------------------------------------------------

def proxy(m):
    out = []

    def coat(bm):
        A.capsule(bm, (0, TORSO_H * 0.5, 0), R, TORSO_H)
        A.ell(bm, C, (HR * 1.04, HR * 0.98, HR))
        for side in (-1, 1):
            pv, down = A.arm_frame(side)
            K.chain(bm, [pv, pv + down * 0.5], [R * 0.24, R * 0.24], step=0.3)
            A.capsule(bm, (side * R * 0.45, R * 0.18, -R * 0.45), R * 0.23, R * 1.35, (math.pi / 2, 0, 0))
            # Ears: the left stands, the right flops over halfway up.
            tilt = A.godot_euler((-0.15, 0, side * -0.2))
            base = Vector((side * HR * 0.36, C.y + HR * 0.62, HR * 0.05))
            seg = EAR_LEN if side < 0 else EAR_LEN * 0.5
            ax = tilt.to_3x3() @ Vector((0, 1, 0))
            K.chain(bm, [base, base + ax * seg * 0.95], [HR * 0.2, HR * 0.17], step=0.3)
            if side > 0:
                bend = tilt @ A.godot_euler((-0.3, 0, -2.1))
                ax2 = bend.to_3x3() @ Vector((0, 1, 0))
                b0 = base + ax * seg * 0.85
                K.chain(bm, [b0, b0 + ax2 * seg * 0.9], [HR * 0.17, HR * 0.15], step=0.3)
    out.append(K.blob("PX-coat", coat, voxel=0.02, smooth=4, faces=2600, material=m["px_coat"]))

    def cream(bm):
        A.ell(bm, (0, TORSO_H * 0.42, -R * 0.42), (R * 0.7, R * 0.7, R * 0.42))
        A.ell(bm, (0, TORSO_H * 0.55, -R * 0.68), (R * 0.35, R * 0.6, R * 0.25))
        A.ell(bm, (0, TORSO_H * 0.3, R * 0.98), (R * 0.34,) * 3)
        mc = A.on_sphere(C, HR * 0.74, 0, -0.32)
        A.ell(bm, mc, (HR * 0.4, HR * 0.27, HR * 0.29))
        for side in (-1, 1):
            pv, down = A.arm_frame(side)
            A.ell(bm, pv + down * 0.5587, (R * 0.25, R * 0.225, R * 0.275))
    out.append(K.blob("PX-cream", cream, voxel=0.018, smooth=3, faces=1200, material=m["px_cream"]))
    out.append(K.blob("PX-vest", lambda bm: A.ell(bm, (0, TORSO_H * 0.62, R * 0.03), (R * 1.05, R * 1.05, R * 1.05)),
                      voxel=0.02, smooth=2, faces=600, material=m["px_vest"]))
    out.append(A.obj("PX-nose", lambda bm: A.sphere(bm, A.on_sphere(A.on_sphere(C, HR * 0.74, 0, -0.32), HR * 0.33, 0, 0.5),
                                                    HR * 0.11, 10, 6), m["px_pink"], smooth=True))
    out.append(_slot_sash(m))
    return out


def _slot_sash(m):
    """The game's own sash (slot colour), so nothing here covers it."""
    sy, sr = H * 0.32, R * 1.04
    return A.obj("PX-sash", lambda bm: A.rev(bm, (0, sy - 0.075, 0), (0, sy + 0.075, 0), lambda t: sr, sides=28, rings=1,
                                            up=(0, 0, -1)), m["px_sash"], smooth=True)


# --- Accessories ------------------------------------------------------------------------

GAP = 0.42  # the collar's opening at the front, radians either side


def collar(m):
    angles = [GAP + (2 * math.pi - 2 * GAP) * i / 16 for i in range(17)]
    band = A.obj("acc_collar", lambda bm: A.sweep(bm, [A.collar_section(a, 0.975, 1.125, 0.405, 0.35, 0.024, 0.012)
                                                       for a in angles]), m["leather"], smooth=True)
    A.auto_smooth(band, 50)

    def piping(bm):
        A.torus(bm, (0, 1.127, 0), (0, 1, 0), 0.357, 0.012, segs=16, sides=4,
                arc=(-math.pi / 2 + GAP, 1.5 * math.pi - GAP))
    pipe = A.obj("acc_collar_piping", piping, m["jade"], smooth=True)

    def studs(bm):
        for a in (0.95, 1.55, 2.25, -0.95, -1.55, -2.25):
            d = Vector((math.sin(a), 0, -math.cos(a)))
            p = d * 0.395 + Vector((0, 1.035, 0))
            n = (d + Vector((0, 0.32, 0))).normalized()
            A.cone(bm, p - n * 0.004, p + n * 0.03, 0.019, 0.0, 4)
    st = A.obj("acc_collar_studs", studs, m["silver"])
    return [band, pipe, st]


def clasp(m):
    """A frog button across the collar's opening: a knot ball on the left, a loop on the right."""
    y = 1.04
    rad = 0.39

    def at(a):
        return Vector((math.sin(a) * rad, y, -math.cos(a) * rad))

    def build(bm):
        left, right = at(-GAP - 0.02), at(GAP + 0.02)
        A.sphere(bm, left + Vector((0.01, 0, -0.012)), 0.026, 6, 4)
        mid = (left + right) * 0.5 + Vector((0, 0, -0.035))
        A.tube_path(bm, [left, mid, right + Vector((-0.02, 0, -0.005))], 0.011, 5)
        A.torus(bm, right + Vector((-0.01, 0, -0.012)), (0, 0, -1), 0.022, 0.009, segs=8, sides=4)
        for p, s in ((left, -1), (right, 1)):  # the coiled ends sewn on each side
            A.oriented_sphere(bm, p + Vector((s * 0.035, -0.01, 0.005)), (s * 0.4, 0, -1), (0.03, 0.022, 0.01), 6, 3)
    return A.obj("acc_clasp", build, m["pink"], smooth=True)


def shades(m):
    """Star shades on FighterFace's "shades" pivot (the body origin)."""
    rim, lens, glint, arms = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    for side in (-1, 1):
        n = A.dir_(side * 0.36, 0.14)
        at = C + n * HR * 1.06
        A.slab(rim, A.star_pts(HR * 0.32, HR * 0.15), at, n, thick=0.018, back=0.012)
        A.slab(lens, A.star_pts(HR * 0.25, HR * 0.115), at + n * 0.018, n, thick=0.008)
        right, u, _ = A.frame(n)
        A.slab(glint, A.ring_pts(HR * 0.035, 6), at + n * 0.027 + (u * 0.6 - right * 0.35) * HR * 0.12, n, thick=0.004)
        # The temple arm from the outer star tip back to above the ear.
        side_pt = Vector((side * HR * 0.98, C.y + HR * 0.12, -HR * 0.1))
        A.tube_path(arms, [at + Vector((side * HR * 0.22, HR * 0.05, HR * 0.05)), side_pt,
                           Vector((side * HR * 0.9, C.y + HR * 0.15, HR * 0.3))], 0.011, 4)
    A.tube_path(rim, [A.on_sphere(C, HR * 1.12, -0.12, 0.17), A.on_sphere(C, HR * 1.14, 0, 0.19),
                      A.on_sphere(C, HR * 1.12, 0.12, 0.17)], 0.013, 5)
    return [A.obj_bm("acc_shades", rim, m["pink"]), A.obj_bm("acc_shades_lens", lens, m["lens"]),
            A.obj_bm("acc_shades_glint", glint, m["white"]), A.obj_bm("acc_shades_arms", arms, m["pink"], smooth=True)]


def pick_shape(s):
    pts = []
    for i in range(11):
        a = math.radians(-25 + 230 * i / 10)
        pts.append((math.cos(a) * 0.045 * s, (0.008 + math.sin(a) * 0.04) * s))
    pts.append((0, -0.062 * s))
    return pts


def pick_pendant(m):
    at = Vector((0, 0.89, -0.448))
    n = Vector((0, 0.18, -1)).normalized()
    pick = A.obj("acc_pick_pendant", lambda bm: A.slab(bm, pick_shape(1.15), at, n, thick=0.009, back=0.009), m["jade"])
    A.auto_smooth(pick, 35)
    star = A.obj("acc_pick_star", lambda bm: A.slab(bm, A.star_pts(0.024, 0.011), at + n * 0.009 + Vector((0, 0.002, 0)), n,
                                                   thick=0.004), m["pink"])

    def cord(bm):
        top = at + Vector((0, 0.06, 0.004))
        A.torus(bm, top, (1, 0, 0), 0.013, 0.004, segs=8, sides=4)
        for s in (-1, 1):
            A.tube_path(bm, [top + Vector((0, 0.012, 0)), Vector((s * 0.1, 0.96, -0.452)), Vector((s * 0.2, 1.0, -0.36))],
                        0.0065, 4)
    return [pick, star, A.obj("acc_pick_cord", cord, m["ink"], smooth=True)]


def back_patch(m):
    at = Vector((0, 0.84, 0.47))
    n = Vector((0, 0.22, 1)).normalized()
    base = A.obj("acc_back_patch", lambda bm: A.slab(bm, A.ring_pts(0.145, 20), at, n, thick=0.008, back=0.004), m["cream"])
    moon = A.obj("acc_back_patch_moon", lambda bm: A.slab(bm, A.ring_pts(0.092, 16), at + n * 0.008 + Vector((0.018, 0.02, 0)),
                                                         n, thick=0.006), m["jade"])

    def star(bm):
        right, u, _ = A.frame(n)
        c = at + n * 0.012 - right * 0.06 - u * 0.055
        A.slab(bm, A.star_pts(0.055, 0.024, phase=math.pi / 2 + 0.2), c, n, thick=0.006)
        for k, ang in enumerate((-0.5, 0.0, 0.5)):  # three beams of a stage light
            d = right * math.sin(ang) - u * math.cos(ang) * -1
            p0 = c + d * 0.07
            A.slab(bm, [(-0.006, 0), (0.006, 0), (0.0035, 0.045), (-0.0035, 0.045)], p0, n,
                   up=d, thick=0.004)
    st = A.obj("acc_back_patch_star", star, m["pink"])

    rim = A.obj("acc_back_patch_rim", lambda bm: A.slab(bm, A.ring_pts(0.162, 20), at - n * 0.002, n, thick=0.007,
                                                        back=0.008), m["gold"])
    return [base, moon, st, rim]


def bracer(m):
    pv, down = A.arm_frame(-1)
    a, b = pv + down * 0.33, pv + down * 0.47
    band = A.obj("acc_bracer_l", lambda bm: A.rev(bm, a, b, lambda t: 0.131 - 0.008 * t, sides=10, rings=1, up=(0, 0, -1)),
                 m["leather"], smooth=True)

    def edges(bm):
        for p, r in ((a, 0.133), (b, 0.125)):
            A.torus(bm, p, down, r, 0.011, segs=10, sides=3)
    ed = A.obj("acc_bracer_l_edge", edges, m["jade"], smooth=True)

    def studs(bm):
        right, u, n = A.frame(down, (0, 0, -1))
        for row, f in enumerate((0.38, 0.44)):
            c = pv + down * f
            for k in range(5):
                ang = math.radians(-70 + 35 * k + (17 if row else 0))
                d = right * math.sin(ang) + u * math.cos(ang)  # round the front and outside
                d = (d * 1.0)
                p = c + d * 0.128
                A.cone(bm, p - d * 0.003, p + d * 0.024, 0.016, 0.0, 4)
    return [band, ed, A.obj("acc_bracer_l_studs", studs, m["silver"])]


def wrap(m):
    pv, down = A.arm_frame(1)

    def build(bm):
        right, u, _ = A.frame(down, (0, 0, -1))
        for k, f in enumerate((0.34, 0.395, 0.45)):
            tilt = (u * (0.22 if k % 2 else -0.22) + down).normalized()
            A.torus(bm, pv + down * f, tilt, 0.118, 0.02, segs=10, sides=3)
    wr = A.obj("acc_wrap_r", build, m["wrap"], smooth=True)

    def tail(bm):
        o = pv + down * 0.44 + Vector((0.1, 0, 0.03))
        K.ribbon(bm, [o, o + Vector((0.03, -0.06, 0.03)), o + Vector((0.02, -0.13, 0.07))], [0.04, 0.035, 0.03],
                 normal_hint=(1, 0, 0), thick=0.01)
    return [wr, A.obj("acc_wrap_r_tail", tail, m["wrap"])]


def accessories(m, ctx):
    return [
        ("acc_collar", "Body", collar(m)),
        ("acc_clasp", "Body", [clasp(m)]),
        ("acc_shades", "shades", shades(m)),
        ("acc_pick_pendant", "Body", pick_pendant(m)),
        ("acc_back_patch", "Body", back_patch(m)),
        ("acc_bracer_l", "arm_l", bracer(m)),
        ("acc_wrap_r", "arm_r", wrap(m)),
    ]


# --- The Club: a jade electric guitar ----------------------------------------------------

LOWER_Z, UPPER_Z = -(REACH - 0.3), -(REACH - 0.3) + 0.3 + 0.115
TILT = 0.12  # the headstock's angle back
TOP_Y = 0.045


def _in_body(x, z):
    def e(cx, cz, rx, rz, rot=0.0):
        dx, dz = x - cx, z - cz
        c, s_ = math.cos(rot), math.sin(rot)
        u, v = dx * c - dz * s_, dx * s_ + dz * c
        return (u / rx) ** 2 + (v / rz) ** 2 <= 1.0
    return (e(0, LOWER_Z, 0.288, 0.288) or e(0, UPPER_Z, 0.222, 0.222) or e(0, -1.09, 0.232, 0.2)
            or e(0.15, -0.73, 0.06, 0.13, 0.35) or e(-0.15, -0.73, 0.06, 0.13, -0.35))


def body_outline(k=60):
    """The double-cutaway outline (x, -z): the farthest point of the union of bouts and
    horns along rays from the waist."""
    o = (0.0, -1.1)
    pts = []
    for i in range(k):
        a = 2 * math.pi * i / k
        dx, dz = math.sin(a), math.cos(a)
        t = 0.0
        for j in range(400):
            tt = j * 0.0016
            if _in_body(o[0] + dx * tt, o[1] + dz * tt):
                t = tt
        pts.append((o[0] + dx * t, -(o[1] + dz * t)))
    # The far edge exactly at REACH once the binding (0.012) wraps it.
    far = max(y for _, y in pts)
    k = (REACH - 0.012 - 1.1) / (far - 1.1)
    return [(x, 1.1 + (y - 1.1) * k) if y > 1.1 else (x, y) for x, y in pts]


def offset(pts, d):
    out = []
    k = len(pts)
    for i in range(k):
        (x0, y0), (x1, y1), (x2, y2) = pts[i - 1], pts[i], pts[(i + 1) % k]
        tx, ty = x2 - x0, y2 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = ty / ln, -tx / ln  # outward for a counter-clockwise outline
        out.append((x1 + nx * d, y1 + ny * d))
    return out


def guitar_body(m):
    pts = body_outline()
    # Keep it counter-clockwise seen from above (+Y) for the outward offset.
    area = sum(pts[i - 1][0] * pts[i][1] - pts[i][0] * pts[i - 1][1] for i in range(len(pts)))
    if area < 0:
        pts.reverse()
    up = (0, 0, -1)
    body = A.obj("club_body", lambda bm: A.slab(bm, pts, (0, -TOP_Y, 0), (0, 1, 0), up, thick=TOP_Y * 2), m["paint"])
    bind = A.obj("club_binding", lambda bm: A.slab(bm, offset(pts, 0.012), (0, -0.03, 0), (0, 1, 0), up, thick=0.06),
                 m["pink"])
    return [body, bind]


def guard_pts():
    pts = [(-0.09, 0.84), (0.05, 0.8), (0.17, 0.86), (0.23, 0.99), (0.25, 1.15), (0.22, 1.3), (0.12, 1.4),
           (0.0, 1.41), (-0.07, 1.33), (-0.05, 1.22), (-0.12, 1.13), (-0.16, 1.0), (-0.14, 0.9)]
    return [(0.05 + (x - 0.05) * 0.8, 1.14 + (y - 1.14) * 0.8) for x, y in pts]


def club(m, ctx):
    out = guitar_body(m)
    up = (0, 0, -1)  # slab 'up' along the guitar (-Z), so 2D (x, y) lands at (x, ., -y)
    out.append(A.obj("club_guard", lambda bm: A.slab(bm, guard_pts(), (0, TOP_Y - 0.002, 0), (0, 1, 0), up, thick=0.008),
                     m["cream"]))
    out.append(A.obj("club_star", lambda bm: A.slab(bm, A.star_pts(0.06, 0.026), (-0.17, TOP_Y - 0.001, -1.36), (0, 1, 0),
                                                    up, thick=0.006), m["pink"]))

    def hardware(bm):
        A.box(bm, (0, TOP_Y + 0.012, -1.43), (0.17, 0.022, 0.035))       # bridge
        A.box(bm, (0, TOP_Y + 0.008, -1.5), (0.15, 0.016, 0.022))        # tailpiece
        A.box(bm, (0, 0.06, -0.025), (0.095, 0.014, 0.012))              # nut (silver here)
        for k in range(3):                                                # tuning pegs, both sides
            for s in (-1, 1):
                z = 0.07 + k * 0.06
                y = 0.012 - math.sin(TILT) * z
                A.rev(bm, (s * 0.06, y, z), (s * 0.115, y, z), lambda t: 0.011, sides=6, rings=1)
                A.box(bm, (s * 0.125, y, z), (0.012, 0.034, 0.024))
        for x in (-0.034, -0.02, -0.007, 0.007, 0.02, 0.034):              # strings
            K.tube(bm, (x * 0.85, 0.058, -0.03), (x * 1.6, TOP_Y + 0.024, -1.43), 0.0028, 0.0028, 3)
    out.append(A.obj("club_hardware", hardware, m["silver"]))

    def dark(bm):
        for z in (-1.04, -1.24):
            A.box(bm, (0, TOP_Y + 0.009, z), (0.17, 0.02, 0.055))
    out.append(A.obj("club_pickups", dark, m["ink"]))

    def knobs(bm):
        for x, z in ((0.17, -1.42), (0.21, -1.32), (0.12, -1.52)):
            A.rev(bm, (x, TOP_Y, z), (x, TOP_Y + 0.03, z), lambda t: 0.026 - 0.006 * t, sides=8, rings=1, up=(0, 0, -1))
    out.append(A.obj("club_knobs", knobs, m["gold"]))
    # The neck and fretboard.
    out.append(A.obj("club_neck", lambda bm: A.rev(bm, (0, 0.0, 0.02), (0, 0.0, -0.8), lambda t: 0.046 - 0.002 * t,
                                                   sides=8, rings=2, ry=0.6, up=(0, 1, 0)), m["rosewood"], smooth=True))
    out.append(A.obj("club_fretboard", lambda bm: A.box(bm, (0, 0.034, -0.4), (0.094, 0.014, 0.76)), m["rosewood"]))

    def frets(bm):
        for k in range(1, 12):
            z = -0.035 - 1.25 * (1 - 2 ** (-k / 12))
            A.box(bm, (0, 0.043, z), (0.096, 0.006, 0.007))
    out.append(A.obj("club_frets", frets, m["silver"]))

    def inlays(bm):
        for k in (3, 5, 7, 9):
            z = -0.035 - 1.25 * (1 - 2 ** (-(k - 0.5) / 12))
            A.slab(bm, A.star_pts(0.017, 0.0075), (0, 0.041, z), (0, 1, 0), up, thick=0.004)
    out.append(A.obj("club_inlays", inlays, m["pink"]))
    # The headstock: a ruyi-cloud head, tilted back, black lacquer with a gold emblem.
    n = Vector((0, math.cos(TILT), math.sin(TILT)))
    t = Vector((0, -math.sin(TILT), math.cos(TILT)))

    def ruyi():
        pts = [(0.048, 0.0), (0.06, 0.08), (0.075, 0.15), (0.095, 0.19), (0.1, 0.225), (0.08, 0.255), (0.05, 0.255),
               (0.03, 0.24), (0.0, 0.265)]
        right = [(x, y) for x, y in pts]
        left = [(-x, y) for x, y in reversed(pts[:-1])]
        return right + left

    out.append(A.obj("club_headstock", lambda bm: A.slab(bm, ruyi(), (0, 0.012, -0.02), n, t, thick=0.02, back=0.02),
                     m["lacquer"]))
    out.append(A.obj("club_emblem", lambda bm: A.slab(bm, A.flower_pts(0.03, 4, 16, 0.3), Vector((0, 0.012, -0.02)) + t * 0.19,
                                                      n, t, thick=0.025), m["gold"]))

    # A sword tassel hanging off the headstock's tip: to her the guitar is a sword.
    kn, fr = bmesh.new(), bmesh.new()
    tip = Vector((0, 0.012, -0.02)) + t * 0.27
    A.tube_path(kn, [tip, tip + Vector((0, -0.05, 0.02))], 0.006, 4)
    A.pan_knot(kn, tip + Vector((0, -0.085, 0.025)), (1, 0, 0), 0.026)
    A.tassel(kn, fr, tip + Vector((0, -0.135, 0.025)), 0.15, 0.022)
    out.append(A.obj_bm("club_tassel_knot", kn, m["pink"], smooth=True))
    out.append(A.obj_bm("club_tassel", fr, m["pink"], smooth=True))
    return [(None, out)]


CLUB_GRIP_VIEW = (0, 0.02, 0.0)
CLUB_FAR_VIEW = (0, 0.0, -1.3)

# The review pose: by the neck in her right paw, the guitar slung across in front.
HELD = ((0.42, 0.95, -0.42), A.aim((-0.62, -0.38, -0.69), (0.1, 0.55, -0.8)))

MANIFEST_NOTES = {
    "shades": "acc_shades hangs on FighterFace's 'shades' extra (at the body origin), so they still slide down the nose.",
    "club": "Grip (origin) on the neck by the headstock; the lower bout's edge is the far tip at -reach.",
}


if __name__ == "__main__":
    import sys as _s
    A.run(_s.modules[__name__])
