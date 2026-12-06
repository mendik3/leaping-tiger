"""Jade Rabbit ("You want an encore? Too bad."), the rock-star moon rabbit, and a
placeholder of her guitar Club.

The same Jade Rabbit as the code model (client.gd _build_rabbit): a tan rabbit
with a cream muzzle, chest and tail, a rocker's quiff, one ear standing tall
(it twitches) and the other flopped over halfway, star-shaped shades, a black
vest and a cocky buck-toothed grin. Here she is sculpted in a cuter, feature-
animation shape: a big head with full cheeks and tufts, a small pear body,
big bunny feet. Her vest becomes a kung-fu one: a black sleeveless jacket with
a mandarin collar and jade-green trim over a cream chest, with cloth wraps on
the forearms. The star shades are pushed up on her quiff (they slide down to
peek over in her victory, FighterFace "shades"), so her eyes show.

Detailers add the studs, pick, ear ring and wristband (rabbit_acc.glb) on the
sockets; the guitar here is a simple placeholder (rabbit_club.glb by them).
"""

import math
import bmesh
from mathutils import Vector

import tiger_kit as K
import light_kit as L
from light_kit import R, H, REACH, dir_

ANIMAL = "rabbit"
VARIANTS = ["rock"]

C = Vector((0.0, 1.43, 0.0))   # head centre
HR = 0.5                        # head radius (before GROW)
GROW = 1.14                     # the head scaled up about the jaw: cuter proportions
ARM_LEN = 0.3


def materials():
    return {
        "coat": K.mat("fur_coat", "dfbf94"),
        "cream": K.mat("fur_cream", "fbf0dc"),
        "quiff": K.mat("fur_quiff", "b98552"),
        "pink": K.mat("skin_pink", "ef8d9c", 0.6),
        "vest": K.mat("vest", "25222c", 0.7),
        "trim": K.mat("trim", "36b07a", 0.5),
        "wrap": K.mat("wrap", "efe4d0", 0.9),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "rim": K.mat("shades_rim", "ec3c80", 0.4),
        "lens": K.mat("shades_lens", "241a30", 0.2),
    }


# --- Body ---------------------------------------------------------------------

def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.5, 0.02), (0.4, 0.36, 0.37))       # a round seat
        K.ellipsoid(bm, (0, 0.72, 0.0), (0.37, 0.34, 0.33))      # the trunk
        K.ellipsoid(bm, (0, 0.64, -0.1), (0.3, 0.27, 0.28))      # a little tummy
        K.ellipsoid(bm, (0, 0.97, 0.01), (0.31, 0.18, 0.26))     # shoulders
        K.ellipsoid(bm, (0, 1.1, 0.01), (0.17, 0.14, 0.16))      # neck
        # The puff of a tail, soft lobes with tufts flicking out of it.
        tail = Vector((0, 0.42, 0.37))
        for d in ((0, 0, 0), (0.06, 0.05, 0.03), (-0.06, 0.04, 0.03), (0, 0.08, 0.05)):
            K.sphere(bm, tail + Vector(d), 0.12)
        for d in ((0, 0.5, 1), (0.8, 0.2, 0.7), (-0.8, 0.2, 0.7), (0.3, -0.5, 0.8), (-0.3, -0.5, 0.8)):
            L.tuft(bm, tail + Vector(d).normalized() * 0.08, d, 0.1, 0.045, 2, 0.5)
        # A chest fluff at the jacket's V.
        L.tuft(bm, Vector((0, 0.96, -0.24)), (0, -0.35, -1), 0.12, 0.05, 3, 0.45)
    return K.blob("GEO-torso", build, voxel=0.016, smooth=7, faces=1300, material=m["coat"])


def cream_region(p):
    """The cream chest and tummy down the front, and the tail."""
    if p.z > 0.3 and p.y < 0.62:
        return 1
    x, y = p.x / 0.2, (p.y - 0.8) / 0.3
    return 1 if p.z < -0.12 and p.y > 0.62 and x * x + y * y < 1.0 else 0


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.52, 0.47, 0.48))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.25, -0.15, -0.2)), (0.2, 0.18, 0.2))  # full cheeks
            # Cheek tufts, swept back.
            L.tuft(bm, C + Vector((s * 0.44, -0.14, -0.04)), (s, -0.3, 0.35), 0.14, 0.06, 3, 0.55, (0, 0, 1))
        L.tuft(bm, C + Vector((0, -0.22, 0.38)), (0, -0.5, 1), 0.12, 0.05, 3, 0.5)  # a nape tuft
    return K.blob("GEO-head", build, voxel=0.014, smooth=8, faces=1800, material=m["coat"])


def muzzle(m, head_ob):
    def build(bm):
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.075, -0.13, -0.4)), (0.11, 0.085, 0.09))
        K.ellipsoid(bm, C + Vector((0, -0.21, -0.37)), (0.08, 0.06, 0.07))  # chin
    mz = K.blob("GEO-muzzle", build, voxel=0.01, smooth=5, faces=500, material=m["cream"])
    tree = K.bvh_of(mz, head_ob)
    p, n = K.surface(tree, C + Vector((0, -0.06, 0)), (0, -0.05, -1))
    bm = bmesh.new()
    K.disc(bm, p + n * 0.01, n, (0.055, 0.038, 0.03), 12, 8)  # a pink nose, a little heart
    for s in (-1, 1):
        K.disc(bm, p + n * 0.014 + Vector((s * 0.024, 0.012, 0)), n, (0.032, 0.028, 0.02), 10, 6)
    nose = K.obj_from_bm("GEO-nose", bm, m["pink"])
    bc = bmesh.new()
    ht = K.bvh_of(head_ob)
    for s in (-1, 1):
        q, qn = K.surface(ht, C, dir_(s * 0.62, -0.22))
        K.disc(bc, q + qn * 0.003, qn, (0.07, 0.045, 0.012), 12, 5)
    cheeks = K.obj_from_bm("GEO-cheeks", bc, m["pink"])
    return mz, nose, cheeks


def quiff(m):
    """The rocker's quiff: a swoop of fur swept up from the crown and rolled forward."""
    def build(bm):
        K.chain(bm, [C + Vector((0, 0.3, 0.24)), C + Vector((0, 0.48, 0.05)), C + Vector((0, 0.53, -0.14)),
                     C + Vector((0, 0.46, -0.3)), C + Vector((0, 0.36, -0.33))], [0.13, 0.15, 0.13, 0.1, 0.07],
                step=0.3)
        for s in (-1, 1):
            K.chain(bm, [C + Vector((s * 0.12, 0.38, 0.12)), C + Vector((s * 0.1, 0.48, -0.08)),
                         C + Vector((s * 0.08, 0.42, -0.24))], [0.09, 0.09, 0.05], step=0.3)
    return K.blob("GEO-quiff", build, voxel=0.012, smooth=5, faces=700, material=m["quiff"])


def ear_pts(side):
    base = Vector((side * 0.18, C.y + 0.36, 0.03))
    if side < 0:  # standing tall, a little out and back
        return base, [base, base + Vector((-0.06, 0.3, 0.04)), base + Vector((-0.11, 0.58, 0.07)),
                      base + Vector((-0.12, 0.78, 0.06))]
    # Up a third, then flopped over outward and down.
    return base, [base, base + Vector((0.05, 0.26, 0.03)), base + Vector((0.16, 0.38, 0.03)),
                  base + Vector((0.32, 0.33, 0.02)), base + Vector((0.42, 0.2, 0.0))]


def ears(m, body):
    pivots, outer, inner = [], [], []
    for side in (-1, 1):
        base, pts = ear_pts(side)
        pv = K.empty("wiggle_ear_l" if side < 0 else "wiggle_ear_r", base, body)
        widths = [0.08, 0.115, 0.11, 0.06] if side < 0 else [0.08, 0.11, 0.115, 0.1, 0.055]
        z_hint = (0, 0, -1) if side < 0 else (0, 0.6, -1)

        def build(bm, pts=pts, widths=widths, z_hint=z_hint):
            L.flat_chain(bm, pts, widths, 0.42, z_hint, step=0.35)
        o = K.blob(f"GEO-ear_{'l' if side < 0 else 'r'}", build, voxel=0.012, smooth=4, faces=420, material=m["coat"])
        # The pink inside, a narrower strip on the front face.
        zh = Vector(z_hint).normalized()
        ipts = [pts[0] + (pts[1] - pts[0]) * 0.35] + pts[1:-1] + [pts[-1] + (pts[-2] - pts[-1]) * 0.3]
        ipts = [q + zh * widths[min(i, len(widths) - 1)] * 0.36 for i, q in enumerate(ipts)]

        def ibuild(bm, ipts=ipts, widths=widths, z_hint=z_hint):
            L.flat_chain(bm, ipts, [w * 0.55 for w in widths], 0.45, z_hint, step=0.35)
        ib = K.blob(f"GEO-ear_inner_{'l' if side < 0 else 'r'}", ibuild, voxel=0.01, smooth=3, faces=260,
                    material=m["pink"])
        pivots.append(pv)
        outer.append(o)
        inner.append(ib)
    return pivots, outer, inner


def _mesh(bm):
    import bpy
    me = bpy.data.meshes.new("_tmp_bm")
    bm.to_mesh(me)
    bm.free()
    return me


def arm(m, side, body):
    pivot_at, down = L.arm_frame(side, ARM_LEN)
    pivot = K.empty("arm_l" if side < 0 else "arm_r", pivot_at, body)
    reach = H * ARM_LEN * 0.96 * 0.82  # short, chubby arms
    q = pivot_at + down * reach
    fwd = Vector((0, 0, -1))
    out = Vector((side, 0, 0))

    def build(bm):
        elbow = pivot_at + down * reach * 0.5 + Vector((0, 0, 0.02))
        K.chain(bm, [pivot_at + down * 0.02, elbow, q - down * 0.05], [0.11, 0.1, 0.1], step=0.3)
        # An elbow tuft, swept back.
        L.tuft(bm, elbow + Vector((0, 0, 0.05)), (side * 0.3, -0.3, 1), 0.09, 0.04, 2, 0.6)
    ob = K.blob(f"GEO-arm_{'l' if side < 0 else 'r'}", build, voxel=0.011, smooth=4, faces=380, material=m["coat"])

    def paw(bm):
        K.ellipsoid(bm, q, (0.1, 0.11, 0.105))
        for k in (-1, 0, 1):
            K.sphere(bm, q + down * 0.07 + fwd * 0.06 + out * (k * 0.045 - side * 0.01), 0.04, 10, 6)
    pw = K.blob(f"GEO-paw_{'l' if side < 0 else 'r'}", paw, voxel=0.009, smooth=3, faces=260, material=m["cream"])
    # Pink pads: the palm (facing in and back) and a bean on each finger.
    tree = K.bvh_of(pw)
    bp = bmesh.new()
    p, n = K.surface(tree, q, Vector((-side * 0.75, -0.35, 0.2)).normalized())
    K.disc(bp, p + n * 0.003, n, (0.045, 0.04, 0.012), 10, 5)
    for k in (-1, 0, 1):
        p, n = K.surface(tree, q + down * 0.07 + fwd * 0.06 + out * (k * 0.045 - side * 0.01), down * 0.6 + fwd)
        K.disc(bp, p + n * 0.002, n, (0.018, 0.016, 0.008), 8, 4)
    pads = K.obj_from_bm(f"GEO-paw_pads_{'l' if side < 0 else 'r'}", bp, m["pink"])
    planes = [(pivot_at + down * d, down) for d in (reach * 0.58, reach * 0.88)]
    wrap = K.shell(ob, f"GEO-wrap_{'l' if side < 0 else 'r'}",
                   lambda p: reach * 0.58 < (p - pivot_at).dot(down) < reach * 0.88, m["wrap"], 0.008, 0.016, planes)
    return pivot, [ob, pw, pads, wrap], q


def leg(m, side, body):
    hip = Vector((side * R * 0.45, R * 0.55, -R * 0.45))  # the code model's hip pivot
    pivot = K.empty("leg_l" if side < 0 else "leg_r", hip, body)
    foot = Vector((side * 0.2, 0.085, -0.25))

    def build(bm):
        K.chain(bm, [hip + Vector((0, 0.08, 0.12)), foot + Vector((0, 0.06, 0.1))], [0.15, 0.12], step=0.3)
        K.ellipsoid(bm, foot, (0.125, 0.09, 0.27), (0, -side * 0.12, 0))  # big bunny feet
        L.tuft(bm, foot + Vector((side * 0.08, 0.06, 0.12)), (side, 0.3, 0.6), 0.09, 0.04, 2, 0.6)  # heel tuft
        for k in (-1, 0, 1):
            K.sphere(bm, foot + Vector((k * 0.055 - side * 0.01, -0.01, -0.22)), 0.055, 10, 6)
    ob = K.blob(f"GEO-leg_{'l' if side < 0 else 'r'}", build, voxel=0.011, smooth=4, faces=420, material=m["coat"])
    tree = K.bvh_of(ob)
    bm = bmesh.new()
    p, n = K.surface(tree, foot + Vector((0, 0, 0.06)), (0, -1, 0.3))
    K.disc(bm, p + n * 0.003, n, (0.07, 0.1, 0.012), 12, 6)
    for k in (-1, 0, 1):
        p, n = K.surface(tree, foot + Vector((k * 0.055, 0, -0.2)), (0, -0.7, -0.7))
        K.disc(bm, p + n * 0.003, n, (0.03, 0.026, 0.01), 8, 5)
    pads = K.obj_from_bm(f"GEO-sole_pads_{'l' if side < 0 else 'r'}", bm, m["pink"])
    return pivot, [ob, pads]


def vest(m, torso_ob):
    """A sleeveless kung-fu jacket, black, open in a V over the cream chest, trimmed in
    jade along its opening and hem, with a little mandarin collar."""
    nr = Vector((1, 0.45, 0)).normalized()
    nl = Vector((-1, 0.45, 0)).normalized()
    pr, pl = Vector((0.05, 1.02, 0)), Vector((-0.05, 1.02, 0))
    tw = 0.055
    hem0, hem1 = 0.59, 0.65

    def edge(p):
        return min((p - pr).dot(nr), (p - pl).dot(nl)) if p.z < 0 else 9.0

    def opening(p):
        return p.z < 0 and (p - pr).dot(nr) < 0 and (p - pl).dot(nl) < 0

    planes = [(pr, nr), (pl, nl), (pr + nr * tw, nr), (pl + nl * tw, nl), ((0, hem0, 0), (0, 1, 0)),
              ((0, hem1, 0), (0, 1, 0)), ((0, 1.1, 0), (0, 1, 0))]

    def inside(p):
        return hem0 < p.y < 1.1 and not opening(p)
    cloth = K.shell(torso_ob, "GEO-vest", lambda p: inside(p) and p.y > hem1 and not (0 <= edge(p) < tw), m["vest"],
                    0.016, 0.026, planes)
    trim = K.shell(torso_ob, "GEO-vest_trim", lambda p: inside(p) and (p.y < hem1 or 0 <= edge(p) < tw), m["trim"],
                   0.022, 0.026, planes)
    # The mandarin collar: a short band round the neck, open at the front.
    tree = K.bvh_of(torso_ob)
    bm = bmesh.new()
    for i in range(15):
        a = math.radians(-150 + 300 * i / 14)
        d = Vector((math.sin(a), 0, math.cos(a)))
        p, n = K.surface(tree, (0, 1.07, 0), d)
        K.ellipsoid(bm, p + n * 0.02, (0.03, 0.045, 0.03), segs=8, rings=5)
    collar = K.blob("GEO-collar", lambda b: b.from_mesh(_mesh(bm)), voxel=0.01, smooth=3, faces=300,
                    material=m["trim"])
    # Creases down the front panels and the back seam, and a jade moon on the back.
    bf = bmesh.new()
    for x0, x1 in ((0.2, 0.17), (-0.2, -0.17), (0.27, 0.25), (-0.27, -0.25)):
        L.surface_line(bf, tree, [Vector((x0 + (x1 - x0) * t, 0.92 - 0.24 * t, 0)) for t in (0, 0.5, 1)], (0, 0, -1),
                       0.009, lift=0.03)
    L.surface_line(bf, tree, [Vector((0, y, 0)) for y in (1.02, 0.85, 0.68)], (0, 0, 1), 0.009, lift=0.03)
    folds = L.bm_blob("GEO-vest_folds", bf, m["vest"], voxel=0.007, smooth=2, faces=500)
    p, n = K.surface(tree, (0, 0.86, 0), (0, 0, 1))
    bmo = bmesh.new()
    K.disc(bmo, p + n * 0.046, n, (0.1, 0.1, 0.01), 18, 4)
    moon = K.obj_from_bm("GEO-moon", bmo, m["trim"])
    bmc = bmesh.new()
    K.disc(bmc, p + n * 0.05 + Vector((0.045, 0.03, 0)), n, (0.085, 0.085, 0.01), 18, 4)
    cut = K.obj_from_bm("GEO-moon_cut", bmc, m["vest"])
    return [cloth, trim, collar, folds, moon, cut]


def shades(m, head_ob, body):
    """Star shades pushed up on the quiff, on their own pivot (FighterFace "shades")."""
    tree = K.bvh_of(head_ob)
    at_c = C + Vector((0, 0.36, -0.25))
    pivot = K.empty("shades", at_c, body)
    br, bl = bmesh.new(), bmesh.new()
    for side in (-1, 1):
        n = dir_(side * 0.3, 0.76)
        p, sn = K.surface(tree, C, n)
        at = p + sn * 0.05
        nn = (sn + Vector((0, 0.0, -0.4))).normalized()
        right = nn.cross(Vector((0, 1, 0))).normalized()
        up = right.cross(nn).normalized()
        pts = []
        for i in range(11):
            a = math.pi / 2 + 2 * math.pi * i / 10
            d = 0.12 if i % 2 == 0 else 0.06
            pts.append(at + (right * math.cos(a) + up * math.sin(a)) * d)
        K.chain(br, pts, [0.022], step=0.5, segs=8, rings=5)
        K.disc(bl, at + nn * 0.004, nn, (0.07, 0.07, 0.012), 14, 5)
    # The bridge between them.
    pa = K.surface(tree, C, dir_(-0.1, 0.8))[0]
    pb = K.surface(tree, C, dir_(0.1, 0.8))[0]
    K.chain(br, [pa + Vector((0, 0.01, -0.05)), (pa + pb) * 0.5 + Vector((0, 0.03, -0.06)), pb + Vector((0, 0.01, -0.05))],
            [0.016], step=0.5, segs=8, rings=5)
    rim = K.blob("GEO-shades_rim", lambda b: b.from_mesh(_mesh(br)), voxel=0.008, smooth=2, faces=700,
                 material=m["rim"])
    lens = K.obj_from_bm("GEO-shades_lens", bl, m["lens"])
    return pivot, [rim, lens]


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = [h]
    on = {}
    sash_parts, sash_pivot, tails = L.sash(m, t, body, 0.5, 0.6, knot_x=-0.15, tail_len=0.24)
    still += sash_parts
    on[sash_pivot] = [tails]
    still += vest(m, t)
    K.cut(t, [((0, 0.62, 0), (0, 1, 0))])
    K.paint(t, cream_region, [m["coat"], m["cream"]])
    still += K.split_by_material(t, prefix="GEO-torso")
    mz, nose, cheeks = muzzle(m, h)
    still += [mz, nose, cheeks, quiff(m)]
    ear_pv, ear_o, ear_i = ears(m, body)
    for pv, o, i in zip(ear_pv, ear_o, ear_i):
        on[pv] = [o, i]
    sh_pv, sh = shades(m, h, body)
    on[sh_pv] = sh
    # A bigger head (cuter proportions), grown about the jaw so it still sits on the neck.
    g = L.grow([h, mz, nose, cheeks, still[-1]] + ear_o + ear_i + sh, ear_pv + [sh_pv], C + Vector((0, -0.32, 0)), GROW)
    wrists = {}
    for side in (-1, 1):
        pv, parts, paw = arm(m, side, body)
        on[pv] = parts
        wrists[side] = (pv, paw - L.arm_frame(side, ARM_LEN)[1] * 0.1)
        lp, lparts = leg(m, side, body)
        on[lp] = lparts
    L.sockets(body, (0, 0.85, -0.3), g(C + Vector((0, 0.45, 0))), wrists)
    meshes = L.finish(body, still, on, H)

    c, hr = g(C), HR * GROW
    tree = K.bvh_of(h)
    spread, up = 0.37, 0.1
    p, _ = K.surface(tree, c, dir_(spread, up))
    out = ((p - c).length + 0.006) / hr
    mtree = K.bvh_of(*[o for o in meshes if o.name.startswith("GEO-muzzle")], h)
    mp, mn = K.surface(mtree, c + Vector((0, -0.12, 0)) * GROW, dir_(0, -0.3))
    top = L.top_of(*ear_o, h)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "sockets": ["socket_torso", "socket_head", "socket_wrist_l", "socket_wrist_r"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_ear_l": {"axis": [1, 0, 0], "amp": 0.3, "speed": 1.1, "kind": "twitch"},
            "wiggle_ear_r": {"axis": [1, 0, 0], "amp": 0.08, "speed": 2.2, "kind": "sway"},
        },
        "fur": ["fur_coat", "fur_cream", "fur_quiff", "vest", "trim", "wrap"],
        "flat": [],
        "extras": {"shades": "shades"},
        "face": {"c": K.r3(c), "hr": round(hr, 4), "spread": spread, "up": up, "size": 0.215, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 1.8, -6.0], "round": 0.88, "glint": 1.4, "tilt": [-0.3, 0.05], "brow_up": 0.0,
                 "brow_w": 0.9, "skin": "fur_coat", "brow": "fur_quiff", "iris": "2f9e6a"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(dir_(0, -0.3)), "w": round(hr * 0.32, 4),
                  "lip": "fur_cream", "tongue": "e06f7c", "rest": "smile"},
    }
    return body, rig


# --- Club (placeholder) ---------------------------------------------------------------

def build_club():
    """A simple jade-green guitar held by the neck: the headstock at the grip, the
    double-cutaway body at the far end, its tip at exactly -REACH."""
    paint = K.mat("guitar_paint", "2fa36b", 0.35)
    neck_m = K.mat("guitar_neck", "6a4524", 0.6)
    dark = K.mat("guitar_dark", "1d1514", 0.5)
    guard = K.mat("guitar_guard", "f6efe2", 0.5)
    root = K.empty("Club", (0, 0, 0))
    lower, upper = 0.3, 0.23
    lower_z = -(REACH - lower)
    upper_z = lower_z + lower + upper * 0.5
    bn, bb, bd, bg = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    K.lathe(bn, 0.02, upper_z, lambda t: 0.04, sides=8, rings=4)
    K.ellipsoid(bd, (0, 0, 0.1), (0.075, 0.025, 0.13), segs=10, rings=6)
    def body_shape(bm):
        K.ellipsoid(bm, (0, 0, lower_z), (lower, 0.055, lower), segs=24, rings=10)
        K.ellipsoid(bm, (0, 0, upper_z), (upper, 0.05, upper), segs=20, rings=10)
        for s in (-1, 1):
            K.ellipsoid(bm, (s * upper * 0.8, 0, upper_z - upper * 0.55), (0.07, 0.04, 0.13))
    gbody = K.blob("GEO-guitar_body", body_shape, voxel=0.014, smooth=4, faces=700, material=paint)
    K.disc(bg, (lower * 0.22, 0.052, lower_z + 0.04), (0, 1, 0), (lower * 0.6, lower * 0.6, 0.008), 16, 4)
    for z in (lower_z + 0.15, lower_z + 0.02):
        K.ellipsoid(bd, (0, 0.06, z), (0.07, 0.012, 0.025), segs=8, rings=4)
    parts = [K.obj_from_bm("GEO-guitar_neck", bn, neck_m), gbody, K.obj_from_bm("GEO-guitar_dark", bd, dark),
             K.obj_from_bm("GEO-guitar_guard", bg, guard)]
    for o in parts:
        K.hang(o, root)
    L.grip_socket(root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
