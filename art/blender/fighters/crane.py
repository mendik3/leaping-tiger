"""Lady Lotus, the crane ("I need only one leg to beat you."): a graceful, serene lady.

The same Lady Lotus as the code model (client.gd _build_crane): a white egg-shaped body on
long dark legs, wings folded at her sides with black flight feathers, a black bustle of
tail feathers, a long black neck, a white head with a red crown and a long golden beak,
black crest plumes that sway, a pale silk scarf with a jade disc, a pink lotus by her crown
and a blush for her bow. Here she is a feature-animation lady: a bigger, softer head with
big bright eyes (open and alert now, long lashes, a serene look), a shorter graceful neck,
and a kung-fu base costume: a lotus-pink silk tunic with a crossed collar piped gold, its
skirt flaring in soft folds above her legs.

The lotus and the jade disc are simple placeholders for the detailers' parts. A crane has
no mouth for FighterFace: her face is her eyes and brows (as on the code model).
"""

import math

import bmesh
from mathutils import Matrix, Vector, Euler

import tiger_kit as K
import medium as M
from medium import R, H, dir_

ANIMAL = "crane"
VARIANTS = ["kungfu"]

BY = H * 0.36                        # the body's centre height (code model)
C = Vector((0.0, 1.9, -0.28))        # head centre
HK = 1.12                            # the head sculpted at 0.34, scaled up (a bigger, cuter head)
HR = 0.34 * HK
SHOULDER = Vector((R * 0.45, BY + R * 0.75, R * 0.05))   # wing pivots (code model)


def materials():
    return {
        "white": K.mat("feather_white", "fbf8f1"),
        "edge": K.mat("feather_edge", "b9c0cc", 0.8),
        "black": K.mat("feather_black", "2a2a33", 0.8),
        "red": K.mat("crown", "d83a32", 0.6),
        "beak": K.mat("beak", "d9b54c", 0.5),
        "leg": K.mat("leg", "3b3a44", 0.7),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "robe": K.mat("robe", "efa9bd", 0.85),
        "robe_dark": K.mat("robe_fold", "d98aa2", 0.85),
        "trim": K.mat("trim", "d9b45a", 0.5),
        "silk": K.mat("scarf", "a9c4dc", 0.8),
        "jade": K.mat("jade", "3f9a6c", 0.4),
        "petal": K.mat("lotus", "f29abb", 0.7),
        "heart": K.mat("lotus_heart", "f2d04a", 0.6),
        "blush": K.mat("blush", "f4a0b5", 0.9),
    }


def body_blob(m):
    def build(bm):
        K.ellipsoid(bm, (0, BY + 0.04, 0.02), (0.5, 0.6, 0.55))         # the egg
        K.ellipsoid(bm, (0, BY + 0.3, -0.18), (0.36, 0.34, 0.32))       # a proud breast
        K.ellipsoid(bm, (0, BY + 0.5, -0.12), (0.22, 0.2, 0.2))         # base of the neck
        M.tuft(bm, Vector((0, BY + 0.62, -0.24)), (0, 0.3, -1), 0.1, 0.05, 3, 0.6, droop=0.3)  # neck ruff
    return K.blob("GEO-body", build, voxel=0.018, smooth=7, faces=1000, material=m["white"])


def neck_head(m):
    def nbuild(bm):
        K.chain(bm, [(0, BY + 0.45, -0.12), (0, 1.48, -0.2), (0, 1.72, -0.26)], [0.19, 0.155, 0.14], step=0.3)
    neck = K.blob("GEO-neck", nbuild, voxel=0.014, smooth=5, faces=360, material=m["black"])

    def hbuild(bm):
        K.ellipsoid(bm, C, (0.34, 0.32, 0.35))
        K.ellipsoid(bm, C + Vector((0, -0.09, -0.12)), (0.27, 0.22, 0.24))     # soft cheeks
        M.tuft(bm, C + Vector((0, 0.05, 0.3)), (0, -0.2, 1), 0.12, 0.05, 3, 0.5, droop=0.2)  # a soft nape
    head = K.blob("GEO-head", hbuild, voxel=0.012, smooth=7, faces=1100, material=m["white"])
    M.scale_about(head, C, HK)
    tree = K.bvh_of(head)
    # The red crown: a cap on top, a little forward.
    bc = M.patch(tree, C, (0, 1, -0.35), 0.42, 0.42, lift=0.006, segs=18)
    crown = K.obj_from_bm("GEO-crown", bc, m["red"])
    bb = bmesh.new()
    base = C + Vector((0, -0.05, -0.28)) * HK
    tip = C + Vector((0, -0.16, -0.66)) * HK   # a little shorter: cuter
    K.chain(bb, [base, base.lerp(tip, 0.5) + Vector((0, 0.01, 0)), tip], [0.075, 0.05, 0.012], step=0.3, segs=12, rings=8)
    beak = K.blob("GEO-beak", lambda b: K.chain(b, [base, base.lerp(tip, 0.5) + Vector((0, 0.01, 0)), tip],
                                                [0.078, 0.05, 0.014], step=0.3, segs=12, rings=8),
                  voxel=0.01, smooth=3, faces=300, material=m["beak"])
    bb.free()
    return neck, head, crown, beak


def lashes(m, head):
    """Three long lashes at the outer top of each eye (a lady's), a little curled."""
    tree = K.bvh_of(head)
    bm = bmesh.new()
    for s in (-1, 1):
        for k in range(3):
            p, n = K.surface(tree, C, dir_(s * (0.62 + 0.07 * k), 0.36 - 0.08 * k))
            out = (n + Vector((s * 0.7, 0.6 - 0.3 * k, 0))).normalized()
            K.tube(bm, p - n * 0.01, p + out * 0.06, 0.012, 0.004, 6)
    return K.obj_from_bm("GEO-lashes", bm, m["black"])


def plumes(m, body):
    at = C + Vector((0, 0.2, 0.22)) * HK
    pivot = K.empty("wiggle_plumes", at, body)
    bm = bmesh.new()
    for x, up, ln in ((0.0, 0.1, 0.42), (0.09, 0.02, 0.34), (-0.09, 0.02, 0.34)):
        K.ribbon(bm, [at, at + Vector((x * 0.5, up * 0.8, ln * 0.45)), at + Vector((x, up, ln))], [0.05, 0.08, 0.012],
                 normal_hint=(0, 1, 0), thick=0.014)
    return pivot, K.obj_from_bm("GEO-plumes", bm, m["black"])


def wing(m, side, body):
    name = "wing_l" if side < 0 else "wing_r"
    sh = Vector((side * SHOULDER.x, SHOULDER.y, SHOULDER.z))
    pivot = K.empty(name, sh, body)
    rot = (0.3, 0, -side * 0.06)

    def build(bm):
        rot = (0.5, 0, -side * 0.05)
        K.ellipsoid(bm, (side * 0.53, BY + 0.2, 0.16), (0.075, 0.28, 0.46), rot)
        K.ellipsoid(bm, (side * 0.5, BY + 0.42, -0.02), (0.09, 0.15, 0.2), rot)   # the shoulder of the wing
        # Layered coverts down the wing.
        for k in range(3):
            K.ellipsoid(bm, (side * 0.58, BY + 0.34 - 0.12 * k, 0.04 + 0.14 * k), (0.045, 0.1, 0.2), rot)
    ob = K.blob(f"GEO-{name}", build, voxel=0.014, smooth=5, faces=420, material=m["white"])
    # Scalloped coverts on the outside of the wing: rows of round feather scales, each
    # over a slightly bigger grey-blue one, so every scallop has a crisp rim that reads
    # from the front and the match camera (round 1 was one soft white blob).
    bw, be = bmesh.new(), bmesh.new()
    tree = K.bvh_of(ob)

    def feather(bm, at, nrm, across, along, thick):
        # A rounded feather lying on the wing, its long axis pointing down and back.
        down = Vector((0, -0.75, 0.65))
        down = (down - nrm * down.dot(nrm)).normalized()
        acr = down.cross(nrm).normalized()
        mx = Matrix.Translation(at) @ Matrix((
            (acr.x * across, down.x * along, nrm.x * thick, 0), (acr.y * across, down.y * along, nrm.y * thick, 0),
            (acr.z * across, down.z * along, nrm.z * thick, 0), (0, 0, 0, 1)))
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=4, radius=1.0, matrix=mx)
        return down

    for row, y in enumerate((BY + 0.42, BY + 0.30, BY + 0.18, BY + 0.06)):
        lift = 0.012 * (4 - row)  # upper rows lie over the lower
        for k in range(5):
            z = -0.14 + 0.15 * k + (0.075 if row % 2 else 0.0)
            hit = tree.ray_cast(Vector((side * 1.5, y, z)), Vector((-side, 0, 0)), 2.0)
            if hit[0] is None:
                continue
            nrm = Vector(hit[1]).normalized()
            at = Vector(hit[0])
            d = feather(bw, at + nrm * (0.012 + lift), nrm, 0.07, 0.1, 0.018)
            feather(be, at + nrm * (0.008 + lift) + d * 0.022, nrm, 0.076, 0.108, 0.016)
    scales = K.obj_from_bm(f"GEO-{name}_coverts", bw, m["white"])
    rims = K.obj_from_bm(f"GEO-{name}_covert_rims", be, m["edge"])
    # Black flight feathers fanned out behind and below: long, pointed, five of them.
    bf = bmesh.new()
    for k in range(5):
        o = Vector((side * (0.575 + 0.008 * k), BY + 0.06 - 0.045 * k, 0.26 + 0.07 * k))
        d = Vector((side * (0.08 + 0.03 * k), -0.45 - 0.12 * k, 1.0)).normalized()
        K.ribbon(bf, [o, o + d * 0.18, o + d * 0.36], [0.1, 0.09, 0.015], normal_hint=(side, 0.2, 0), thick=0.02)
    tips = K.obj_from_bm(f"GEO-{name}_tips", bf, m["black"])
    # A row of white secondaries above the black flight feathers, scalloped.
    bs = bmesh.new()
    for k in range(4):
        o = Vector((side * (0.6 + 0.005 * k), BY + 0.22 - 0.05 * k, 0.1 + 0.07 * k))
        d = Vector((side * 0.04, -0.4 - 0.08 * k, 1.0)).normalized()
        K.ribbon(bs, [o, o + d * 0.1, o + d * 0.2], [0.08, 0.08, 0.03], normal_hint=(side, 0.2, 0), thick=0.016)
    secs = K.obj_from_bm(f"GEO-{name}_secondaries", bs, m["white"])
    wrist = Vector((side * 0.6, BY - 0.08, 0.3))
    return pivot, [ob, scales, rims, tips, secs], wrist


def leg(m, side, body):
    hip = Vector((side * R * 0.35, BY * 0.75, 0))
    name = "leg_l" if side < 0 else "leg_r"
    pivot = K.empty(name, hip, body)
    knee = Vector((side * R * 0.35, BY * 0.42, 0.02))
    foot = Vector((side * R * 0.35, 0.03, -0.06))

    def build(bm):
        K.chain(bm, [hip, knee, foot + Vector((0, 0.03, 0))], [0.05, 0.042, 0.036], step=0.35, segs=12, rings=8)
        K.sphere(bm, knee, 0.058, 12, 8)
        for k in (-1, 0, 1):
            d = Vector((k * 0.45, 0, -1)).normalized()
            K.chain(bm, [foot, foot + d * 0.2 + Vector((0, -0.01, 0))], [0.034, 0.022], step=0.4, segs=10, rings=6)
        K.chain(bm, [foot, foot + Vector((0, 0, 0.1))], [0.03, 0.02], step=0.4, segs=10, rings=6)
    return pivot, [K.blob(f"GEO-{name}", build, voxel=0.011, smooth=3, faces=360, material=m["leg"])]


def bustle(m):
    bm = bmesh.new()
    for k in range(7):
        u = (k - 3.0) * 0.72
        o = Vector((u * 0.08, BY + 0.12 - abs(u) * 0.03, 0.42))
        d = Vector((u * 0.18, -0.35, 1.0)).normalized()
        K.ribbon(bm, [o, o + d * 0.2 + Vector((0, 0.04, 0)), o + d * 0.42], [0.13, 0.15, 0.05], normal_hint=(0, 1, 0),
                 thick=0.03)
    return K.obj_from_bm("GEO-bustle", bm, m["black"])


# --- Costume ---------------------------------------------------------------------------

def tunic(m, b):
    """The bodice: silk over the body from the waist to the breast, a crossed collar piped gold."""
    apex = Vector((-0.04, BY + 0.24, 0))
    rt, lt = Vector((0.2, BY + 0.62, 0)), Vector((-0.2, BY + 0.62, 0))
    dr, dl = (rt - apex).normalized(), (lt - apex).normalized()
    nr = Vector((dr.y, -dr.x, 0))
    nl = Vector((-dl.y, dl.x, 0))
    tw = 0.045
    y0, y1 = BY - 0.12, BY + 0.5

    def opening(p):
        return p.z < 0 and (p - apex).dot(nr) < 0 and (p - apex).dot(nl) < 0

    def edge(p):
        return min((p - apex).dot(nr), (p - apex).dot(nl)) if p.z < 0 else 9.0

    planes = [(apex, nr), (apex, nl), (apex + nr * tw, nr), (apex + nl * tw, nl), ((0, y0, 0), (0, 1, 0)),
              ((0, y1, 0), (0, 1, 0))]
    inside = lambda p: y0 < p.y < y1 and not opening(p)
    trim_at = lambda p: 0 <= edge(p) < tw
    cloth = K.shell(b, "GEO-tunic", lambda p: inside(p) and not trim_at(p), m["robe"], 0.018, 0.03, planes)
    trim = K.shell(b, "GEO-tunic_trim", lambda p: inside(p) and trim_at(p), m["trim"], 0.026, 0.03, planes)
    return [cloth, trim]


def skirt(m):
    """The skirt: from under the sash, flaring in soft folds, a gold hem."""
    bm, bh = bmesh.new(), bmesh.new()
    segs, rows = 40, 7
    y_top, y_bot = BY - 0.08, 0.3
    rings = []
    for i in range(rows + 1):
        t = i / rows
        y = y_top + (y_bot - y_top) * t
        base = 0.52 + 0.06 * t * t
        ring = []
        for j in range(segs):
            a = 2 * math.pi * j / segs
            r = base * (1 + 0.045 * t * math.sin(9 * a))
            ring.append(Vector((math.sin(a) * r, y, -math.cos(a) * r * 1.02 + 0.02)))
        rings.append(ring)

    def band(b, r0, r1, thick):
        vs = [[b.verts.new(p) for p in r] for r in (r0, r1)]
        for j in range(segs):
            b.faces.new((vs[0][j], vs[0][(j + 1) % segs], vs[1][(j + 1) % segs], vs[1][j]))

    for i in range(rows - 1):
        band(bm, rings[i], rings[i + 1], 0)
    hem_bot = [p + (p - Vector((0, p.y, 0.02))).normalized() * 0.01 + Vector((0, -0.04, 0)) for p in rings[-1]]
    band(bh, rings[-2], rings[-1], 0)
    band(bh, rings[-1], hem_bot, 0)
    for b in (bm, bh):
        bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
        for f in b.faces:
            c = f.calc_center_median()
            if f.normal.dot(Vector((c.x, 0, c.z - 0.02))) < 0:
                f.normal_flip()
        bmesh.ops.solidify(b, geom=b.faces[:], thickness=0.02)
    return [K.obj_from_bm("GEO-skirt", bm, m["robe"]), K.obj_from_bm("GEO-skirt_hem", bh, m["trim"])]


def scarf(m, body):
    """The pale silk scarf round the base of the neck, one end trailing behind (wiggle_scarf),
    the jade disc (placeholder) at its front."""
    at = Vector((0, BY + 0.6, -0.14))
    bm = bmesh.new()
    n = Vector((0, 1, -0.3)).normalized()
    m4 = K.Matrix.Translation(at) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=20, radius1=0.2, radius2=0.17, depth=0.09, matrix=m4)
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.03)
    ring = K.obj_from_bm("GEO-scarf", bm, m["silk"])
    pivot = K.empty("wiggle_scarf", at + Vector((0.05, -0.02, 0.17)), body)
    bt = bmesh.new()
    o = at + Vector((0.05, -0.02, 0.17))
    K.ribbon(bt, [o, o + Vector((0.03, -0.1, 0.15)), o + Vector((0.06, -0.16, 0.36)), o + Vector((0.08, -0.17, 0.55))],
             [0.12, 0.12, 0.11, 0.09], normal_hint=(0, 1, 0.3), thick=0.022)
    tail = K.obj_from_bm("GEO-scarf_tail", bt, m["silk"])
    bj = bmesh.new()
    K.disc(bj, at + Vector((0, -0.1, -0.13)), (0, -0.3, -1), (0.075, 0.075, 0.02), 16, 6)
    jade = K.obj_from_bm("GEO-ph_jade", bj, m["jade"])
    return [ring, jade], pivot, tail


def lotus(m):
    """Placeholder for the detailers' lotus, pinned by her crown on the left."""
    at = C + Vector((-0.27, 0.2, 0.05))
    bp, bh = bmesh.new(), bmesh.new()
    for k in range(6):
        a = 2 * math.pi * k / 6
        K.ellipsoid(bp, at + Vector((math.cos(a), 0.4, math.sin(a))) * 0.06, (0.04, 0.075, 0.022),
                    (math.sin(a) * 0.6, 0, -math.cos(a) * 0.6), segs=10, rings=6)
    K.sphere(bh, at + Vector((0, 0.03, 0)), 0.03, 10, 6)
    return [K.obj_from_bm("GEO-ph_lotus", bp, m["petal"]), K.obj_from_bm("GEO-ph_lotus_heart", bh, m["heart"])]


def blush(m, head, body):
    """Her bow's blush, hidden until FighterFace shows it (a face extra named "blush")."""
    tree = K.bvh_of(head)
    bm = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, C, dir_(s * 0.6, -0.2))
        K.disc(bm, p + n * 0.004, n, (0.055, 0.032, 0.008), 12, 5)
    node = K.empty("blush", C, body)
    return node, K.obj_from_bm("GEO-blush", bm, m["blush"])


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    b = body_blob(m)
    still, on = [], {}
    sash_parts, sash_pivot, sash_tails = M.sash(m, b, body, BY - 0.12, BY - 0.02, knot_x=-0.22)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += tunic(m, b)
    still += skirt(m)
    still.append(b)
    neck, head, crown, beak = neck_head(m)
    still += [neck, head, crown, beak, lashes(m, head), bustle(m)]
    still += lotus(m)
    sc_parts, sc_pivot, sc_tail = scarf(m, body)
    still += sc_parts
    on[sc_pivot] = [sc_tail]
    pp, pl = plumes(m, body)
    on[pp] = [pl]
    bn, bl = blush(m, head, body)
    on[bn] = [bl]
    wrists = {}
    for side in (-1, 1):
        pivot, parts, wrist = wing(m, side, body)
        on[pivot] = parts
        wrists["wrist_l" if side < 0 else "wrist_r"] = (wrist, pivot)
        lp, lparts = leg(m, side, body)
        on[lp] = lparts
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    M.attach_points(body, (0, BY + 0.3, -0.1), C, wrists)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=H)

    tree = K.bvh_of(head)
    spread, up, size = 0.5, 0.14, 0.32
    out = M.eye_out(tree, C, HR, spread, up, size)
    top = max((o.matrix_world @ v.co).z for o in (head,) for v in o.data.vertices)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top + 0.05, 4),
        "sash_built": True,
        "rig": ["leg_l", "leg_r", "wing_l", "wing_r"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "placeholders": ["GEO-ph_lotus", "GEO-ph_lotus_heart", "GEO-ph_jade"],
        "face_extras": ["blush"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_plumes": {"axis": [0, 1, 0], "amp": 0.2, "speed": 1.2, "kind": "sway"},
            "wiggle_scarf": {"axis": [0, 1, 0], "amp": 0.3, "speed": 2.2, "kind": "sway"},
        },
        "fur": ["feather_white", "feather_edge", "feather_black", "robe", "robe_fold", "trim"],
        "flat": [],
        "face": M.face_rig({"c": K.r3(C), "hr": HR, "spread": spread, "up": up, "size": size, "out": round(out, 4),
                            "iris": "3a2a22", "tilt": [-0.12, -0.12], "brow_up": 0.4, "brow_w": 0.75,
                            "skin": "feather_white", "brow": "feather_black"}),
    }
    return body, rig


def build_club():
    return M.club("rod")
