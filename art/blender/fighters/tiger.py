"""Tig-Hu, the tiger ("Cats have nine lives. You have one."): a cocky golf-pro brawler.

The same Tig-Hu as the code model (client.gd _build_tiger): orange coat with black
stripes and a white muzzle and chest, round ears, white cheek ruffs, a white headband
with a red dot, the champion's medal, a long striped tail with a black tip, and the
smirk. Here he is a feature-animation athlete: a big round head with full cheek ruffs
and puffy whisker pads, a proud chest, strong mitt paws, and a kung-fu base costume in
golf-course colours: a sleeveless green crossover vest piped cream, charcoal trousers
with cream ankle wraps.

All positions are in Godot space (see tiger_kit); medium archetype numbers (medium.py).
"""

import math

import bmesh
from mathutils import Vector

import tiger_kit as K
import medium as M
from medium import R, H, dir_

ANIMAL = "tiger"
VARIANTS = ["kungfu"]

C = Vector((0.0, 1.6, 0.0))  # head centre
HK = 1.1                     # the head sculpted at 0.55, scaled up (a bigger, cuter head)
HR = 0.55 * HK


def sph(az, el):
    """A direction: az degrees round from the front (-Z) toward the right (+X), el up."""
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)))


def materials():
    return {
        "coat": K.mat("fur_coat", "f08a2c"),
        "white": K.mat("fur_white", "fbf3e6"),
        "black": K.mat("fur_stripe", "2a211d", 0.8),
        "pink": K.mat("nose", "ee8a96", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "vest": K.mat("vest", "2f6b4f", 0.85),
        "trim": K.mat("trim", "f1e3c2", 0.8),
        "pants": K.mat("pants", "3b3542", 0.9),
        "wrap": K.mat("wrap", "efe4cc", 0.9),
        "band": K.mat("headband", "fbf8f0", 0.85),
        "dot": K.mat("headband_dot", "d2312b", 0.7),
        "ribbon": K.mat("ribbon", "c62e2e", 0.7),
        "gold": K.mat("medal", "f0c34a", 0.35),
    }


# --- Body ------------------------------------------------------------------------------

def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 1.07, 0.0), (0.51, 0.34, 0.37))      # chest
        K.ellipsoid(bm, (0, 1.02, -0.15), (0.37, 0.27, 0.25))    # a proud, puffed chest
        K.ellipsoid(bm, (0, 0.76, 0.02), (0.36, 0.3, 0.32))      # waist
        K.ellipsoid(bm, (0, 0.5, 0.04), (0.43, 0.27, 0.37))      # hips
        for s in (-1, 1):
            K.ellipsoid(bm, (s * 0.35, 1.2, -0.02), (0.2, 0.16, 0.19))  # shoulders
        K.ellipsoid(bm, (0, 1.33, 0.02), (0.24, 0.13, 0.22))     # neck
        M.tuft(bm, Vector((0, 1.1, -0.33)), (0, 0.35, -1), 0.13, 0.06, 3, 0.5, droop=0.3)  # chest fluff
    return K.blob("GEO-torso", build, voxel=0.018, smooth=7, faces=1000, material=m["coat"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.6, 0.52, 0.53))
        K.ellipsoid(bm, C + Vector((0, 0.12, -0.04)), (0.52, 0.42, 0.48))          # round brow and crown
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.37, -0.13, -0.15)), (0.26, 0.21, 0.23))  # cheek ruffs
            M.tuft(bm, C + Vector((s * 0.55, -0.14, -0.04)), (s, -0.45, 0.15), 0.2, 0.075, 3, 0.45, droop=0.2)
            K.ellipsoid(bm, C + Vector((s * 0.095, -0.18, -0.44)), (0.12, 0.095, 0.11))  # whisker pads
        K.ellipsoid(bm, C + Vector((0, -0.27, -0.36)), (0.11, 0.07, 0.1))           # chin
        K.ellipsoid(bm, C + Vector((0, -0.08, -0.47)), (0.09, 0.08, 0.09))           # bridge of the nose
        M.tuft(bm, C + Vector((0, 0.5, 0.08)), (0, 1, 0.5), 0.1, 0.05, 3, 0.6, droop=0.2)  # a crown tuft
    ob = K.blob("GEO-head", build, voxel=0.015, smooth=9, faces=1700, material=m["coat"])
    M.scale_about(ob, C, HK)
    return ob


def head_paint(m, h):
    """White muzzle, chin and lower cheeks; orange above."""
    n = Vector((0, 1, 0.55)).normalized()
    p0 = C + Vector((0, -0.1, -0.2)) * HK
    yb = C.y - 0.09 * HK
    # The orange bridge of the nose: a wedge narrowing down to the nose.
    lo, hi = Vector((0.03, yb, 0)), Vector((0.15, C.y + 0.05, 0))
    d = (hi - lo).normalized()
    nb = Vector((d.y, -d.x, 0))  # out, toward +x
    nb_l = Vector((nb.x, -nb.y, 0))
    lo_l = Vector((-lo.x, lo.y, 0))
    nb_l = Vector((-nb.x, nb.y, 0))
    K.cut(h, [(p0, n), (C + Vector((0, 0, 0.06)), (0, 0, 1)), (lo, nb), (lo_l, nb_l), ((0, yb, 0), (0, 1, 0))])

    def region(p):
        bridge = p.y > yb and (p - lo).dot(nb) < 0 and (p - lo_l).dot(nb_l) < 0
        return 1 if (p - p0).dot(n) < 0 and p.z < C.z + 0.06 and not bridge else 0

    K.paint(h, region, [m["coat"], m["white"]])


def head_marks(m, h):
    """Black stripes on the crown and cheeks, the nose and whisker dots."""
    tree = K.bvh_of(h)
    bms = []
    # Three forehead stripes, the middle one longest.
    for az0, el0, el1 in ((-30, 62, 80), (0, 64, 86), (30, 62, 80)):
        smp = []
        for i in range(14):
            u = i / 13
            w = (0.06 if el0 > 50 else 0.04) * math.sin(math.pi * (0.04 + 0.92 * u)) + 0.006
            smp.append((C, sph(az0, el0 + (el1 - el0) * u), w))
        bms.append(M.strip(tree, smp, lift=0.008))
    # Two stripes on each cheek, sweeping back.
    for s in (-1, 1):
        for el, ln in ((8, 1.0), (-8, 0.8)):
            smp = []
            for i in range(12):
                u = i / 11
                az = s * (68 + 30 * u * ln)
                smp.append((C, sph(az, el - 4 * u), 0.05 * math.sin(math.pi * (0.05 + 0.9 * u)) + 0.006))
            bms.append(M.strip(tree, smp, lift=0.008))
        # A short stripe up the side of the crown.
        smp = [(C, sph(s * (52 + 1.5 * i), 40 + 2.5 * i), 0.045 * math.sin(math.pi * (0.05 + 0.9 * i / 11)) + 0.006)
               for i in range(12)]
        bms.append(M.strip(tree, smp, lift=0.008))
    stripes = K.obj_from_bm("GEO-head_stripes", M.merge_bms(bms), m["black"])
    # Nose and whisker dots.
    bn = bmesh.new()
    p, n = K.surface(tree, C + Vector((0, -0.1, 0)), dir_(0, 0.12))
    K.disc(bn, p + n * 0.012, n, (0.062, 0.042, 0.032), 14, 8)
    K.ellipsoid(bn, p + n * 0.02 + Vector((0, 0.012, 0)), (0.058, 0.025, 0.036), segs=12, rings=6)
    nose = K.obj_from_bm("GEO-nose", bn, m["pink"])
    bd = bmesh.new()
    for s in (-1, 1):
        for k, (x, y) in enumerate(((0.12, -0.22), (0.2, -0.26), (0.15, -0.31))):
            q, nq = K.surface(tree, C + Vector((s * 0.1, -0.2, -0.3)) * HK, Vector((s * x * 2.0, y, -1)).normalized())
            K.disc(bd, q + nq * 0.003, nq, (0.016, 0.016, 0.008), 8, 4)
    dots = K.obj_from_bm("GEO-whisker_dots", bd, m["black"])
    return [stripes, nose, dots]


def ears(m):
    bo, bi, bb = bmesh.new(), bmesh.new(), bmesh.new()
    bt_parts = []
    for s in (-1, 1):
        at = C + Vector((s * 0.37, 0.42, 0.06)) * HK
        n = Vector((s * 0.35, 0.2, -1.0)).normalized()
        K.disc(bo, at, n, (0.17, 0.18, 0.09), 14, 8)
        K.disc(bi, at + n * 0.06, n, (0.1, 0.11, 0.035), 10, 6)
        # A tiger's ear: black behind with a white spot, a tuft of white fur inside.
        K.disc(bb, at - n * 0.045, -n, (0.15, 0.16, 0.03), 14, 6)
        K.disc(bi, at - n * 0.08 + Vector((0, -0.02, 0)), -n, (0.055, 0.05, 0.012), 10, 5)
        tuft_bm = bmesh.new()
        M.tuft(tuft_bm, at + n * 0.05 + Vector((0, -0.07, 0)), (s * 0.2, 1, -0.5), 0.1, 0.03, 3, 0.5)
        bt_parts.append(K.blob(f"GEO-ear_tuft_{'l' if s < 0 else 'r'}", lambda b, t=tuft_bm: b.from_mesh(M._bm_to_mesh(t)),
                               voxel=0.01, smooth=2, faces=90, material=m["white"]))
    return (K.obj_from_bm("GEO-ears", bo, m["coat"]), K.obj_from_bm("GEO-ear_inner", bi, m["white"]),
            K.obj_from_bm("GEO-ear_backs", bb, m["black"]), bt_parts)


def arm(m, side, body):
    pivot_at, down = M.arm_frame(side)
    name = "arm_l" if side < 0 else "arm_r"
    pivot = K.empty(name, pivot_at, body)
    q = pivot_at + down * 0.6  # the paw: shorter, cuter arms than the code model's (0.71)
    fwd = Vector((0, 0, -1))
    out = Vector((side, 0, 0))

    def build(bm):
        elbow = pivot_at + down * 0.32 + fwd * 0.02
        K.chain(bm, [pivot_at + down * 0.02, elbow, q - down * 0.06], [0.135, 0.12, 0.125], step=0.3)
        K.ellipsoid(bm, q + down * 0.02, (0.15, 0.145, 0.16))
        for k in (-1, 0, 1):
            K.sphere(bm, q + down * 0.1 + fwd * 0.08 + Vector((k * 0.055, 0, 0)), 0.058, 12, 8)
        M.tuft(bm, elbow + Vector((0, 0, 0.09)), (side * 0.6, -0.3, 1), 0.1, 0.045, 2, 0.6)
    ob = K.blob(f"GEO-{name}", build, voxel=0.014, smooth=5, faces=440, material=m["coat"])
    wrist = 0.48
    K.cut(ob, [(pivot_at + down * wrist, down)])
    K.paint(ob, lambda p: 1 if (p - pivot_at).dot(down) > wrist else 0, [m["coat"], m["white"]])
    parts = K.split_by_material(ob, prefix=f"GEO-{name}")
    # Two stripes round the outside of the arm.
    tree = K.bvh_of(*parts)
    bms = []
    for d in (0.14, 0.26, 0.38):
        o = pivot_at + down * d
        side_v = out.cross(down).normalized()
        smp = []
        for i in range(17):
            a = math.radians(-100 + 200 * i / 16)
            dd = (out * math.cos(a) + side_v * math.sin(a)).normalized()
            smp.append((o, dd + down * 0.15 * math.sin(a), 0.045 * math.sin(math.pi * (0.04 + 0.92 * i / 16)) + 0.006))
        bms.append(M.strip(tree, smp, lift=0.01))
    stripes = K.obj_from_bm(f"GEO-{name}_stripes", M.merge_bms(bms), m["black"])
    # Pink pads: the palm (facing in and back) and three toe beans round the front of the mitt.
    palm = Vector((-side * 0.75, -0.35, 0.2)).normalized()
    spots = [(q, palm, (0.06, 0.05))]
    for k in (-1, 0, 1):
        spots.append((q + Vector((k * 0.055, 0, 0)), (down * 0.9 + fwd * 0.6 + Vector((k * 0.3 - side * 0.25, 0, 0))).normalized(),
                      (0.026, 0.022)))
    pad = M.pads(tree, spots, f"GEO-{name}_pads", m["pink"])
    return pivot, parts + [stripes, pad], q


def leg(m, side, body):
    hip = Vector((side * R * 0.5, R * 0.6, -R * 0.25))
    name = "leg_l" if side < 0 else "leg_r"
    pivot = K.empty(name, hip, body)
    foot = Vector((side * 0.29, 0.1, -0.2))
    yaw = -side * 0.18
    toe_dir = Vector((-math.sin(yaw), 0, -math.cos(yaw)))

    def build(bm):
        K.chain(bm, [hip + Vector((0, 0.06, 0.06)), foot + Vector((0, 0.12, 0.06))], [0.19, 0.14], step=0.3)
        K.ellipsoid(bm, foot, (0.16, 0.11, 0.23), (0, yaw, 0))
        sd = Vector((-toe_dir.z, 0, toe_dir.x))
        for k in (-1, 0, 1):
            K.sphere(bm, foot + toe_dir * 0.18 + sd * (k * 0.07) + Vector((0, -0.02, 0)), 0.065, 12, 8)
    ob = K.blob(f"GEO-{name}", build, voxel=0.014, smooth=5, faces=360, material=m["coat"])
    K.cut(ob, [((0, 0.2, 0), (0, 1, 0))])
    K.paint(ob, lambda p: 1 if p.y < 0.2 and (p - foot).dot(toe_dir) > 0.04 else 0, [m["coat"], m["white"]])
    # Trousers down to the ankle, a cream wrap at the ankle.
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.2, 0.27)]
    pants = K.shell(ob, f"GEO-{name}_pants", lambda p: p.y > 0.27, m["pants"], 0.03, 0.035, planes)
    wrap = K.shell(ob, f"GEO-{name}_wrap", lambda p: 0.2 < p.y < 0.27, m["wrap"], 0.036, 0.03, planes)
    M.folds(pants, hip, 7, 0.01, (0, 1, 0), lambda p: max(0.0, min(1.0, (0.33 - p.y) / 0.12 + 0.3)))
    tree = K.bvh_of(ob)
    sd = Vector((-toe_dir.z, 0, toe_dir.x))
    spots = [(foot - toe_dir * 0.02, Vector((0, -1, 0.25)), (0.08, 0.09))]
    for k in (-1, 0, 1):
        spots.append((foot + toe_dir * 0.15 + sd * k * 0.07, (toe_dir * 0.7 + Vector((0, -0.7, 0)) + sd * k * 0.25).normalized(),
                      (0.03, 0.026)))
    sole = M.pads(tree, spots, f"GEO-{name}_pads", m["pink"])
    parts = K.split_by_material(ob, prefix=f"GEO-{name}")
    return pivot, parts + [pants, wrap, sole]


def tail(m, body):
    root = Vector((0, 0.52, 0.4))
    pivot = K.empty("wiggle_tail", root, body)
    pts = [root, Vector((0, 0.36, 0.78)), Vector((0.04, 0.48, 1.1)), Vector((0.08, 0.76, 1.22)),
           Vector((0.06, 0.98, 1.12))]

    def build(bm):
        K.chain(bm, pts, [0.09, 0.08, 0.075, 0.072, 0.075], step=0.3)
        K.sphere(bm, pts[-1] + Vector((0, 0.04, -0.02)), 0.085)
        M.tuft(bm, pts[-1] + Vector((0, 0.06, -0.03)), (0, 1, -0.5), 0.1, 0.05, 3, 0.5)
    ob = K.blob("GEO-tail", build, voxel=0.014, smooth=5, faces=380, material=m["coat"])
    K.cut(ob, [(pts[-1] + Vector((0, -0.1, 0)), (0, 1, -0.2))])
    tip_n = Vector((0, 1, -0.2)).normalized()
    K.paint(ob, lambda p: 1 if (p - (pts[-1] + Vector((0, -0.1, 0)))).dot(tip_n) > 0 else 0, [m["coat"], m["black"]])
    parts = K.split_by_material(ob, prefix="GEO-tail")
    tree = K.bvh_of(*parts)
    bms = []
    for i in (1, 2, 3):
        a, b = pts[i - 1].lerp(pts[i], 0.7), pts[i].lerp(pts[i + 1], 0.3)
        mid = a.lerp(b, 0.5)
        t = (b - a).normalized()
        u = t.cross(Vector((1, 0, 0))).normalized()
        v = t.cross(u).normalized()
        smp = []
        for k in range(17):
            ang = 2 * math.pi * k / 16 * 0.94
            smp.append((mid, u * math.cos(ang) + v * math.sin(ang), 0.04))
        bms.append(M.strip(tree, smp, lift=0.01))
    stripes = K.obj_from_bm("GEO-tail_stripes", M.merge_bms(bms), m["black"])
    return pivot, parts + [stripes]


def torso_stripes(m, t):
    """Stripes on the flanks and back, below the vest's hem and on the shoulders."""
    tree = K.bvh_of(t)
    bms = []
    for y, az0, az1 in ((0.5, 95, 265), (0.42, 110, 250)):
        smp = []
        for i in range(17):
            az = az0 + (az1 - az0) * i / 16
            smp.append((Vector((0, y, 0.04)), sph(az, -6), 0.05 * math.sin(math.pi * (0.04 + 0.92 * i / 16)) + 0.006))
        bms.append(M.strip(tree, smp, lift=0.01))
    return K.obj_from_bm("GEO-torso_stripes", M.merge_bms(bms), m["black"])


# --- Costume ----------------------------------------------------------------------------

def vest(m, t):
    """A sleeveless crossover vest, the left panel over the right, opening in a V on the
    white chest; piped cream all round."""
    apex = Vector((-0.05, 0.9, 0))
    rt, lt = Vector((0.17, 1.42, 0)), Vector((-0.17, 1.42, 0))
    dr, dl = (rt - apex).normalized(), (lt - apex).normalized()
    nr = Vector((dr.y, -dr.x, 0))      # points out (+x) from the right edge
    nl = Vector((-dl.y, dl.x, 0))      # points out (-x) from the left edge
    tw, y0, hem = 0.05, 0.77, 0.05

    def opening(p):
        return p.z < 0 and (p - apex).dot(nr) < 0 and (p - apex).dot(nl) < 0

    def edge(p):
        return min((p - apex).dot(nr), (p - apex).dot(nl)) if p.z < 0 else 9.0

    planes = [(apex, nr), (apex, nl), (apex + nr * tw, nr), (apex + nl * tw, nl), ((0, y0, 0), (0, 1, 0)),
              ((0, y0 + hem, 0), (0, 1, 0)), ((0, 1.36, 0), (0, 1, 0))]
    inside = lambda p: y0 < p.y < 1.36 and not opening(p)
    trim_at = lambda p: p.y < y0 + hem or 0 <= edge(p) < tw
    cloth = K.shell(t, "GEO-vest", lambda p: inside(p) and not trim_at(p), m["vest"], 0.02, 0.035, planes)
    trim = K.shell(t, "GEO-vest_trim", lambda p: inside(p) and trim_at(p), m["trim"], 0.028, 0.035, planes)
    return [cloth, trim]


def trousers(m, t):
    planes = [((0, 0.6, 0), (0, 1, 0))]
    ob = K.shell(t, "GEO-trousers", lambda p: p.y < 0.6, m["pants"], 0.016, 0.03, planes)
    M.folds(ob, (0, 0, 0.04), 14, 0.012, fade=lambda p: max(0.0, min(1.0, (0.56 - p.y) / 0.2)))
    return ob


def headband(m, h, body):
    nrm = Vector((0, 1, 0.18)).normalized()
    centre = C + Vector((0, 0.36, 0)) * HK
    planes = [(centre + nrm * d, nrm) for d in (-0.05, 0.05)]
    band = K.shell(h, "GEO-headband", lambda p: abs((p - centre).dot(nrm)) < 0.05 and p.y > C.y, m["band"], 0.012,
                   0.03, planes)
    tree = K.bvh_of(h)
    p, n = K.surface(tree, centre, (0, -0.18, -1))
    bd = bmesh.new()
    K.disc(bd, p + n * 0.045, n, (0.055, 0.05, 0.02), 14, 6)
    dot = K.obj_from_bm("GEO-headband_dot", bd, m["dot"])
    p, n = K.surface(tree, centre + Vector((0, -0.06, 0)), (0, -0.1, 1))
    knot_at = p + n * 0.04
    bk = bmesh.new()
    K.disc(bk, knot_at, n, (0.07, 0.055, 0.05))
    knot = K.obj_from_bm("GEO-headband_knot", bk, m["band"])
    pivot = K.empty("wiggle_band", knot_at, body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.03, -0.02, 0.02))
        K.ribbon(bt, [o, o + Vector((k * 0.08, -0.1, 0.13)), o + Vector((k * 0.14, -0.24, 0.24))], [0.075, 0.08, 0.06],
                 normal_hint=(0, 0, 1), thick=0.02)
    tails = K.obj_from_bm("GEO-headband_tails", bt, m["band"])
    return [band, dot, knot], pivot, tails


def medal(m, t):
    """Placeholder for the detailers' medal: a red ribbon round the neck and a gold disc."""
    tree = K.bvh_of(t)
    medal_at = Vector((0, 1.0, -0.4))
    br = bmesh.new()
    for s in (-1, 1):
        smp = []
        for i in range(6):
            u = i / 5
            o = Vector((0, 1.0 + 0.3 * u, 0.0))
            d = Vector((s * (0.05 + 0.75 * u), 0.0, -1.0 + 0.4 * u)).normalized()
            smp.append((o, d, 0.05))
        b = M.strip(tree, smp, lift=0.05, thick=0.012)
        me = K.bpy.data.meshes.new("_r")
        b.to_mesh(me)
        b.free()
        br.from_mesh(me)
        K.bpy.data.meshes.remove(me)
    ribbon = K.obj_from_bm("GEO-ph_medal_ribbon", br, m["ribbon"])
    p, n = K.surface(tree, medal_at, (0, -0.1, -1))
    bg = bmesh.new()
    K.disc(bg, p + n * 0.07, n, (0.09, 0.09, 0.025), 16, 6)
    disc = K.obj_from_bm("GEO-ph_medal", bg, m["gold"])
    return [ribbon, disc]


# --- Assembly ---------------------------------------------------------------------------

def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still, on = [], {}
    sash_parts, sash_pivot, sash_tails = M.sash(m, t, body, 0.6, 0.72)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += vest(m, t)
    still.append(trousers(m, t))
    still += medal(m, t)
    still.append(torso_stripes(m, t))
    # The white chest under the vest's V.
    K.cut(t, [((0, 0, -0.14), (0, 0, 1))])
    K.paint(t, lambda p: 1 if p.z < -0.14 and 0.75 < p.y < 1.3 else 0, [m["coat"], m["white"]])
    still += K.split_by_material(t, prefix="GEO-torso")
    head_paint(m, h)
    marks = head_marks(m, h)
    still += K.split_by_material(h, prefix="GEO-head")
    head_parts = [o for o in still if o.name.startswith("GEO-head")]
    still += marks
    e, ei, eb, et = ears(m)
    still += [e, ei, eb] + et
    hb, hb_pivot, hb_tails = headband(m, head_parts[0], body)
    still += hb
    on[hb_pivot] = [hb_tails]
    wrists = {}
    for side in (-1, 1):
        pivot, parts, paw = arm(m, side, body)
        on[pivot] = parts
        wrists["wrist_l" if side < 0 else "wrist_r"] = (paw, pivot)
        lp, lparts = leg(m, side, body)
        on[lp] = lparts
    tp, tparts = tail(m, body)
    on[tp] = tparts
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    M.attach_points(body, (0, 1.05, -0.1), C, wrists)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=H)

    tree = K.bvh_of(*head_parts)
    spread, up = 0.36, 0.13
    out = M.eye_out(tree, C, HR, spread, up, 0.22)
    mouth_n = dir_(0, -0.33)
    mp, _ = K.surface(tree, C + Vector((0, -0.1, 0)), mouth_n)
    top = max((o.matrix_world @ v.co).z for o in head_parts + [e] for v in o.data.vertices)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "placeholders": ["GEO-ph_medal", "GEO-ph_medal_ribbon"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_band": {"axis": [0, 1, 0], "amp": 0.35, "speed": 3.0, "kind": "sway"},
            "wiggle_tail": {"axis": [0, 1, 0], "amp": 0.35, "speed": 1.8, "kind": "sway"},
        },
        "fur": ["fur_coat", "fur_white", "fur_stripe", "vest", "trim", "pants", "wrap", "headband"],
        "flat": [],
        "face": M.face_rig({"c": K.r3(C), "hr": HR, "spread": spread, "up": up, "size": 0.22, "out": round(out, 4),
                 "iris": "a8701c", "tilt": [0.3, -0.08], "brow_up": 0.0,
                 "brow_w": 0.9, "lid": 0.0, "lid_mat": "fur_coat", "skin": "fur_coat", "brow": "fur_stripe"}),
        "mouth": {"p": K.r3(mp + mouth_n * 0.004), "n": K.r3(mouth_n), "w": round(HR * 0.34, 4),
                  "lip": "fur_white", "tongue": "e9747f", "rest": "smile"},
    }
    return body, rig


def build_club():
    return M.club("driver")
