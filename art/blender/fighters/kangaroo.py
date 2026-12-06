"""Roo-Roo, the kangaroo ("You're about to go down under."): the bouncy kid boxer.

The same Roo-Roo as the code model (client.gd _build_kangaroo): sandy-red coat with a cream
front and pouch, tall ears that twitch, a long snout, big eager eyes and a mouthguard grin,
wrapped fists up in guard on elbow pivots, satin trunks a size too big, a towel round the
neck, huge feet on one "feet" pivot, a thick tail, and Pouch Punch's big red cartoon
gloves (hidden pivots glove_l / glove_r that FighterAnim pops out of the pouch).
Here he is a springy feature-animation kid: a big round head with a soft snout and tall
leaf ears, a pear-shaped body with strong thighs, and a boxing-meets-kung-fu base costume:
the purple satin trunks with a white waistband striped red, cream ankle wraps, hand wraps
taped red, and the towel with blue stripes.
"""

import math

import bmesh
from mathutils import Vector

import tiger_kit as K
import medium as M
from medium import R, H, dir_

ANIMAL = "kangaroo"
VARIANTS = ["kungfu"]

C = Vector((0.0, 1.6, -0.02))
HK = 1.12                      # the head sculpted at 0.46, scaled up (a bigger, cuter head)
HR = 0.46 * HK
POUCH = Vector((0, H * 0.4, -R * 0.55))   # where the gloves start (code model)


def materials():
    return {
        "coat": K.mat("fur_coat", "c4733f"),
        "cream": K.mat("fur_cream", "f4dcb6"),
        "dark": K.mat("fur_dark", "4a2a1a", 0.8),
        "nose": K.mat("nose", "2a1d1a", 0.5),
        "pad": K.mat("fur_pad", "e39a86", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "satin": K.mat("satin", "5a3fa8", 0.45),
        "band": K.mat("waistband", "f6f1e6", 0.8),
        "tape": K.mat("tape", "c8302c", 0.7),
        "wrap": K.mat("wrap", "f4efe4", 0.9),
        "towel_stripe": K.mat("towel_stripe", "3f63b0", 0.8),
        "rim": K.mat("pouch_rim", "d9ad80", 0.8),
        "glove": K.mat("glove", "e0242c", 0.35),
        "shine": K.mat("glove_shine", "ff7a72", 0.3),
        "cuff": K.mat("glove_cuff", "f7f2e8", 0.8),
    }


def arm_frames(side):
    """client.gd _build_kangaroo: the forearm's axis, the elbow pivot and the fist."""
    ax = Vector((-math.sin(0.2 * side), math.cos(0.2) * math.cos(0.7), -math.cos(0.2) * math.sin(0.7)))
    arm_at = Vector((side * R * 0.6, H * 0.5, -R * 0.62))
    elbow = arm_at - ax * H * 0.12
    fist = arm_at + ax * H * 0.14
    return ax, elbow, fist


def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 1.07, 0.0), (0.39, 0.3, 0.33))       # chest
        K.ellipsoid(bm, (0, 0.78, -0.05), (0.43, 0.33, 0.38))    # belly
        K.ellipsoid(bm, (0, 0.5, 0.03), (0.5, 0.28, 0.42))       # hips
        for s in (-1, 1):
            K.ellipsoid(bm, (s * 0.31, 0.36, -0.02), (0.24, 0.27, 0.32))   # strong thighs
            K.ellipsoid(bm, (s * 0.3, 1.18, -0.02), (0.15, 0.12, 0.15))    # shoulders
            # The upper arm, down from the shoulder to the elbow (fixed, as on the code model).
            _, elbow, _ = arm_frames(s)
            K.chain(bm, [Vector((s * 0.33, 1.16, -0.03)), elbow], [0.1, 0.09], step=0.3)
        K.ellipsoid(bm, (0, 1.3, 0.0), (0.22, 0.13, 0.2))
        # The thick tail, behind and down to the floor.
        K.chain(bm, [(0, 0.62, 0.3), (0, 0.3, 0.85), (0, 0.1, 1.35)], [0.19, 0.13, 0.08], step=0.3)
        M.tuft(bm, Vector((0, 1.02, -0.3)), (0, 0.4, -1), 0.1, 0.045, 3, 0.5, droop=0.3)
    return K.blob("GEO-torso", build, voxel=0.018, smooth=7, faces=1200, material=m["coat"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.45, 0.44, 0.46))
        K.ellipsoid(bm, C + Vector((0, -0.15, -0.36)), (0.21, 0.17, 0.25))   # the snout
        K.ellipsoid(bm, C + Vector((0, -0.25, -0.33)), (0.15, 0.09, 0.17))   # chin
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.25, -0.12, -0.2)), (0.2, 0.18, 0.2))   # cheeks
            M.tuft(bm, C + Vector((s * 0.4, -0.14, -0.04)), (s, -0.4, 0.2), 0.12, 0.05, 2, 0.5, droop=0.2)
        M.tuft(bm, C + Vector((0, 0.4, -0.12)), (0, 0.7, -1), 0.17, 0.06, 3, 0.45)       # forelock
    ob = K.blob("GEO-head", build, voxel=0.014, smooth=8, faces=1500, material=m["coat"])
    M.scale_about(ob, C, HK)
    return ob


def face_bits(m, h):
    tree = K.bvh_of(h)
    muzzle = M.patch(tree, C, dir_(0, -0.42), 0.46, 0.4, lift=0.012, rings=7, segs=28)
    mz = K.obj_from_bm("GEO-muzzle", muzzle, m["cream"])
    bn = bmesh.new()
    p, n = K.surface(tree, C + Vector((0, -0.12, 0)), dir_(0, -0.12))
    K.disc(bn, p + n * 0.02, n, (0.075, 0.05, 0.04), 14, 8)
    K.ellipsoid(bn, p + n * 0.03 + Vector((0, 0.014, 0)), (0.07, 0.028, 0.045), segs=12, rings=6)
    nose = K.obj_from_bm("GEO-nose", bn, m["nose"])
    bd = bmesh.new()
    for s in (-1, 1):
        for k, (x, y) in enumerate(((0.16, -0.36), (0.24, -0.33))):
            q, nq = K.surface(tree, C, dir_(s * x, y))
            K.disc(bd, q + nq * 0.016, nq, (0.013, 0.013, 0.006), 8, 4)
    dots = K.obj_from_bm("GEO-whisker_dots", bd, m["dark"])
    return [mz, nose, dots]


def ears(m, body):
    out, wig = [], {}
    for s in (-1, 1):
        name = "wiggle_ear_l" if s < 0 else "wiggle_ear_r"
        base = C + Vector((s * 0.2, 0.34, 0.06)) * HK
        up = Vector((s * 0.28, 1, 0.12)).normalized()
        pivot = K.empty(name, base, body)
        n = Vector((s * 0.25, 0.05, -1)).normalized()
        bo, bi = bmesh.new(), bmesh.new()
        K.chain(bo, [base, base + up * 0.22, base + up * 0.42], [0.1, 0.11, 0.035], step=0.35)
        ob = K.blob(f"GEO-ear_{'l' if s < 0 else 'r'}", lambda b, bo=bo: (b.from_mesh(_bm_mesh(bo))),
                    voxel=0.012, smooth=4, faces=260, material=m["coat"])
        K.chain(bi, [base + up * 0.06 + n * 0.05, base + up * 0.22 + n * 0.06, base + up * 0.36 + n * 0.04],
                [0.055, 0.065, 0.02], step=0.4, segs=10, rings=6)
        inner = K.blob(f"GEO-ear_inner_{'l' if s < 0 else 'r'}", lambda b, bi=bi: (b.from_mesh(_bm_mesh(bi))),
                       voxel=0.01, smooth=3, faces=160, material=m["pad"])
        bt = bmesh.new()   # a little tuft of cream fur inside each ear
        M.tuft(bt, base + up * 0.04 + n * 0.06, (up + n * 0.4).normalized(), 0.12, 0.03, 3, 0.4, droop=0.1)
        tuft = K.blob(f"GEO-ear_tuft_{'l' if s < 0 else 'r'}", lambda b, bt=bt: (b.from_mesh(_bm_mesh(bt))),
                      voxel=0.01, smooth=3, faces=120, material=m["cream"])
        out.append((pivot, [ob, inner, tuft]))
        wig[name] = {"axis": [1, 0, 0], "amp": 0.4, "speed": round(0.9 + 0.3 * s, 2), "kind": "twitch"}
    return out, wig


def _bm_mesh(bm):
    me = K.bpy.data.meshes.new("_e")
    bm.to_mesh(me)
    bm.free()
    return me


def forearm(m, side, body):
    ax, elbow, fist = arm_frames(side)
    name = "arm_l" if side < 0 else "arm_r"
    pivot = K.empty(name, elbow, body)

    def build(bm):
        K.chain(bm, [elbow, fist - ax * 0.06], [0.085, 0.09], step=0.3)
        K.ellipsoid(bm, fist, (0.12, 0.11, 0.13))
    ob = K.blob(f"GEO-{name}", build, voxel=0.013, smooth=4, faces=360, material=m["coat"])
    d0 = (fist - elbow).length - 0.17
    planes = [(elbow + ax * d, ax) for d in (d0, d0 + 0.05, d0 + 0.08)]
    key = lambda p: (p - elbow).dot(ax)
    wrap = K.shell(ob, f"GEO-{name}_wrap", lambda p: key(p) > d0 + 0.08, m["wrap"], 0.014, 0.025, planes)
    tape = K.shell(ob, f"GEO-{name}_tape", lambda p: d0 + 0.03 < key(p) < d0 + 0.08, m["tape"], 0.02, 0.025, planes)
    return pivot, [ob, wrap, tape], fist


def glove(m, side, arm_pivot):
    """Pouch Punch's glove over the fist: hidden until FighterAnim pops it out of the pouch."""
    ax, elbow, fist = arm_frames(side)
    name = "glove_l" if side < 0 else "glove_r"
    g = K.empty(name, fist, arm_pivot)
    bg, bs, bc = bmesh.new(), bmesh.new(), bmesh.new()
    K.ellipsoid(bg, fist + Vector((0, R * 0.04, -R * 0.08)), (R * 0.62, R * 0.57, R * 0.69), segs=20, rings=12)
    K.ellipsoid(bg, fist + Vector((-side * R * 0.5, R * 0.08, -R * 0.18)), (R * 0.22, R * 0.3, R * 0.27))
    K.ellipsoid(bs, fist + Vector((side * R * 0.16, R * 0.42, -R * 0.4)), (R * 0.2, R * 0.1, R * 0.14), segs=12, rings=6)
    q = Vector((0, 0, 1)).rotation_difference(ax)
    bb = bmesh.new()
    for z0, z1, rr, b in ((0.42, 0.7, 0.36, bc), (0.66, 0.72, 0.39, bb)):
        K.lathe(b, -z0 * R, -z1 * R, lambda t, rr=rr: rr * R, sides=16, rings=1)
        # Built along -Z at the origin; turning +Z onto the forearm puts them behind the fist.
        b.transform(K.Matrix.Translation(fist) @ q.to_matrix().to_4x4())
    meshes = [K.obj_from_bm(f"GEO-{name}", bg, m["glove"]), K.obj_from_bm(f"GEO-{name}_shine", bs, m["shine"]),
              K.obj_from_bm(f"GEO-{name}_cuff", bc, m["cuff"]), K.obj_from_bm(f"GEO-{name}_band", bb, m["glove"])]
    return g, meshes, POUCH - fist


def feet(m, body):
    pivot = K.empty("feet", (0, R * 0.16, R * 0.1), body)
    parts = []

    def build(bm):
        for s in (-1, 1):
            heel = Vector((s * 0.24, 0.09, 0.05))
            toe = Vector((s * 0.25, 0.07, -0.62))
            K.chain(bm, [heel, toe], [0.11, 0.1], step=0.3)
            K.ellipsoid(bm, toe + Vector((0, -0.005, -0.04)), (0.12, 0.08, 0.12))
            for k in (-1, 0, 1):
                K.sphere(bm, toe + Vector((k * 0.055, -0.02, -0.12)), 0.045, 10, 6)
            K.chain(bm, [Vector((s * 0.26, 0.3, 0.0)), heel], [0.12, 0.1], step=0.3)   # the shin into the thigh
    ob = K.blob("GEO-feet", build, voxel=0.014, smooth=4, faces=600, material=m["coat"])
    tree = K.bvh_of(ob)
    claws = bmesh.new()
    for s in (-1, 1):
        toe = Vector((s * 0.25, 0.07, -0.62))
        for k in (-1, 0, 1):
            c = toe + Vector((k * 0.055, -0.02, -0.15))
            K.tube(claws, c, c + Vector((k * 0.01, -0.02, -0.05)), 0.018, 0.004, 8)
    parts.append(K.obj_from_bm("GEO-claws", claws, m["dark"]))
    soles = [(Vector((s * 0.25, 0.25, -0.35)), Vector((0, -1, 0)), (0.07, 0.2)) for s in (-1, 1)]
    parts.append(M.pads(tree, soles, "GEO-soles", m["pad"]))
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.16, 0.24)]
    wrap = K.shell(ob, "GEO-ankle_wraps", lambda p: 0.16 < p.y < 0.24 and p.z > -0.25, m["wrap"], 0.014, 0.025, planes)
    return pivot, [ob, wrap] + parts


def trunks(m, t):
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.2, 0.56, 0.6, 0.62, 0.66)] + [((0, 0, 0.44), (0, 0, 1))]
    # (the tail comes out of the trunks bare: no satin past the seat, z > 0.44)
    satin = K.shell(t, "GEO-trunks", lambda p: 0.2 < p.y < 0.56 and p.z > -0.3 * (0.56 - p.y) / 0.36 - 0.55
                    and not (p.z > 0.44 and abs(p.x) < 0.24), m["satin"],
                    0.025, 0.035, planes)
    band = K.shell(t, "GEO-trunks_band", lambda p: 0.56 < p.y < 0.66 and not (0.6 < p.y < 0.62), m["band"], 0.03,
                   0.035, planes)
    stripe = K.shell(t, "GEO-trunks_stripe", lambda p: 0.6 < p.y < 0.62, m["tape"], 0.034, 0.035, planes)
    M.folds(satin, (0, 0, 0.0), 12, 0.012, fade=lambda p: max(0.0, min(1.0, (0.5 - p.y) / 0.2)))
    return [satin, band, stripe]


def belly(m, t):
    tree = K.bvh_of(t)
    b = M.patch(tree, Vector((0, 0.95, 0)), (0, -0.1, -1), 0.42, 0.55, lift=0.012, rings=7, segs=28)
    patch = K.obj_from_bm("GEO-belly", b, m["cream"])
    # The pouch's rim: a stitched U across the lower belly.
    smp = []
    for i in range(15):
        a = math.radians(-70 + 140 * i / 14)
        smp.append((Vector((0, 0.9, 0.0)), Vector((math.sin(a) * 0.55, -0.35 - 0.35 * math.cos(a), -1)).normalized(), 0.035))
    rim = K.obj_from_bm("GEO-pouch_rim", M.strip(tree, smp, lift=0.012), m["rim"])
    return [patch, rim]


def towel(m):
    """The towel slung round the neck, its ends down the chest, striped blue."""
    at = Vector((0, 1.3, 0.0))
    bm = bmesh.new()
    n = Vector((0, 1, 0.25)).normalized()
    m4 = K.Matrix.Translation(at) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=22, radius1=0.3, radius2=0.24, depth=0.12, matrix=m4)
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.05)
    bs = bmesh.new()
    for s in (-1, 1):
        o = Vector((s * 0.17, 1.26, -0.26))
        pts = [o, o + Vector((s * 0.02, -0.15, -0.08)), o + Vector((s * 0.03, -0.3, -0.1))]
        K.ribbon(bm, pts, [0.14, 0.14, 0.14], normal_hint=(0, 0.2, -1), thick=0.04)
        K.ribbon(bs, [pts[2] + Vector((0, 0.05, -0.012)), pts[2] + Vector((0, 0.01, -0.014))], [0.145, 0.145],
                 normal_hint=(0, 0.2, -1), thick=0.046)
    return [K.obj_from_bm("GEO-towel", bm, m["wrap"]), K.obj_from_bm("GEO-towel_stripes", bs, m["towel_stripe"])]


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still, on = [], {}
    sash_parts, sash_pivot, sash_tails = M.sash(m, t, body, 0.68, 0.78, knot_x=-0.25)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += trunks(m, t)
    still += belly(m, t)
    still += towel(m)
    still += [t, h] + face_bits(m, h)
    ear_parts, ear_wig = ears(m, body)
    for pv, obs in ear_parts:
        on[pv] = obs
    wrists, metas = {}, {}
    for side in (-1, 1):
        pivot, parts, fist = forearm(m, side, body)
        on[pivot] = parts
        wrists["wrist_l" if side < 0 else "wrist_r"] = (fist, pivot)
        g, gparts, frm = glove(m, side, pivot)
        on[g] = gparts
        metas["glove_l" if side < 0 else "glove_r"] = {"from": K.r3(frm)}
        for o in gparts:
            o.hide_render = True  # hidden at rest in the game too
    fp, fparts = feet(m, body)
    on[fp] = fparts
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    M.attach_points(body, (0, 1.05, -0.1), C, wrists)
    meshes = [o for o in body.children_recursive if o.type == "MESH" and not o.name.startswith("GEO-glove")]
    K.bake_ao(meshes, height=H)
    gl = [o for o in body.children_recursive if o.type == "MESH" and o.name.startswith("GEO-glove")]
    K.bake_ao(gl, rays=12, dist=0.2)

    tree = K.bvh_of(h)
    spread, up, size = 0.36, 0.16, 0.27
    out = M.eye_out(tree, C, HR, spread, up, size)
    mouth_n = dir_(0, -0.5)
    mp, _ = K.surface(K.bvh_of(h), C + Vector((0, -0.12, 0)), mouth_n)
    top = max((o.matrix_world @ v.co).z for _, obs in ear_parts for o in obs for v in o.data.vertices)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "feet"],
        "rig_hidden": ["glove_l", "glove_r"],
        "rig_meta": metas,
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "placeholders": [],
        "wiggles": dict({"wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"}}, **ear_wig),
        "fur": ["fur_coat", "fur_cream", "fur_pad", "satin", "waistband", "wrap"],
        "flat": [],
        "face": M.face_rig({"c": K.r3(C), "hr": HR, "spread": spread, "up": up, "size": size, "out": round(out, 4),
                            "iris": "6a4222", "tilt": [-0.18, -0.18], "brow_up": 0.55, "brow_w": 0.9,
                            "skin": "fur_coat", "brow": "fur_dark"}),
        "mouth": {"p": K.r3(mp + mouth_n * 0.004), "n": K.r3(mouth_n), "w": round(HR * 0.34, 4),
                  "lip": "fur_cream", "tongue": "49a6e0", "rest": "smile"},
    }
    return body, rig


def build_club():
    return M.club("cricket_bat")
