"""Lao Heffalump, the elephant ("An elephant never forgets who pushed first."), and a
stand-in palm-frond Club.

The same serene, wise, music-loving elder as the code model (client.gd
_build_elephant), rebuilt cute-but-heroic with a round, huggable heffalump charm:
a big soft blue-grey head, huge rounded ears with pink insides that flap slowly,
a chubby trunk that curls up at the tip (on the "trunk" pivot the animation
raises), gold-ringed tusks, a wisp of white beard and white tufts at the temples,
long kind white brows over bright open eyes and a gentle smile. A wide woven straw
hat, an ochre kung-fu robe with a crossed collar and gold trim, short sleeves.

The detailers (detail-heavy) add the fine accessories and the real Club on the
attach points torso, head, wrist_l, wrist_r (Body) and grip (Club).
"""

import math

import bmesh
from mathutils import Vector, Matrix

import tiger_kit as K
import heavy_parts as P
from heavy_parts import R, H, dir_

ANIMAL = "elephant"
VARIANTS = ["elder"]

REACH = 2.714  # the heavy reach x his "longest reach" trait
ARM_LEN = 0.36
C = Vector((0.0, 1.62, -0.04))   # head centre
HR = 0.62
TRUNK = Vector((0.0, C.y - 0.06, C.z - 0.52))  # the trunk pivot
CHIN = Vector((0.0, C.y - 0.38, C.z - 0.36))


def materials():
    return {
        "skin": K.mat("skin", "93a2b8"),
        "pink": K.mat("skin_pink", "e7aeb0", 0.7),
        "pad": K.mat("skin_pad", "7d8ba0", 0.7),
        "ivory": K.mat("ivory", "f6efdc", 0.45),
        "snow": K.mat("snow", "fbf8f0", 0.9),
        "gold": K.mat("gold", "e2b54c", 0.3),
        "robe": K.mat("robe", "d0883a", 0.85),
        "trim": K.mat("robe_trim", "8a3f2a", 0.8),
        "robe_fold": K.mat("robe_fold", "ad6c2c", 0.85),
        "straw": K.mat("straw", "e6c37a", 0.9),
        "straw_dark": K.mat("straw_band", "a8743a", 0.85),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
    }


def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.78, 0.03), (0.74, 0.75, 0.67))
        K.ellipsoid(bm, (0, 0.68, -0.14), (0.63, 0.54, 0.57))
        K.ellipsoid(bm, (0, 0.46, 0.05), (0.74, 0.38, 0.64))
        K.ellipsoid(bm, (0, 1.16, 0.04), (0.66, 0.36, 0.52))
        K.ellipsoid(bm, (0, 1.36, 0.0), (0.42, 0.2, 0.38))
    return K.blob("GEO-torso", build, voxel=0.022, smooth=7, faces=1000, material=m["skin"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.64, 0.6, 0.6))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.33, -0.22, -0.22)), (0.29, 0.27, 0.27))   # round cheeks
        K.ellipsoid(bm, C + Vector((0, 0.22, -0.18)), (0.42, 0.3, 0.4))                 # a high, wise dome
        K.ellipsoid(bm, TRUNK + Vector((0, 0.02, 0.1)), (0.17, 0.18, 0.14))               # the trunk's root
        K.ellipsoid(bm, CHIN, (0.26, 0.13, 0.16))                                       # a soft chin for the smile
    return K.blob("GEO-head", build, voxel=0.016, smooth=8, faces=1400, material=m["skin"])


def trunk(m, body):
    pivot = K.empty("trunk", TRUNK, body)
    pts = [TRUNK + Vector(v) for v in ((0, 0.02, 0.05), (0.02, -0.15, -0.18), (0.07, -0.31, -0.3), (0.12, -0.44, -0.4),
                                        (0.15, -0.5, -0.53), (0.14, -0.43, -0.63))]  # curling to his right

    def build(bm):
        K.chain(bm, pts, [0.16, 0.145, 0.13, 0.115, 0.105, 0.1], step=0.3, segs=14, rings=8)
    ob = K.blob("GEO-trunk", build, voxel=0.014, smooth=6, faces=500, material=m["skin"])
    # Soft rings round it and a pink tip.
    rings = []
    tree = K.bvh_of(ob)
    for k, (a, b) in enumerate(zip(pts[1:4], pts[2:5])):
        d = (b - a).normalized()
        rings.append(P.band_on(ob, f"GEO-trunk_ring{k}", m["pad"], a.lerp(b, 0.5), d, 0.012, off=0.003, thick=0.008))
    bt = bmesh.new()
    p, n = K.surface(tree, pts[-1], (0, 0.3, -1))
    K.disc(bt, p + n * 0.005, n, (0.08, 0.07, 0.02), 12, 6)
    tip = K.obj_from_bm("GEO-trunk_tip", bt, m["pink"])
    return pivot, [ob, tip] + rings


def ears(m, body):
    out = {}
    for s in (-1, 1):
        tag = "l" if s < 0 else "r"
        at = Vector((s * HR * 0.6, C.y + 0.04, C.z + 0.12))
        pv = K.empty(f"wiggle_ear_{tag}", at, body)
        n = Vector((s * 0.55, 0.05, -1)).normalized()
        centre = at + Vector((s * 0.36, -0.04, 0.06))

        def build(bm, centre=centre, n=n):
            K.disc(bm, centre, n, (0.46, 0.5, 0.07), 24, 12)
            K.disc(bm, centre + Vector((s * 0.05, -0.18, 0.0)), n, (0.34, 0.34, 0.07), 20, 10)  # a lobe
        ob = K.blob(f"GEO-ear_{tag}", build, voxel=0.014, smooth=6, faces=420, material=m["skin"])
        tree = K.bvh_of(ob)
        p, nn = K.surface(tree, centre, n)
        bi = bmesh.new()
        K.disc(bi, p + nn * 0.004 + Vector((0, -0.04, 0)), nn, (0.34, 0.38, 0.015), 20, 6)
        inner = K.obj_from_bm(f"GEO-ear_inner_{tag}", bi, m["pink"])
        out[pv] = [ob, inner]
    return out


def tusks(m, head_ob):
    tree = K.bvh_of(head_ob)
    bt, bg = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, TRUNK, dir_(s * 0.62, -0.35))
        base = p - n * 0.04
        pts = [base, base + Vector((s * 0.03, -0.1, -0.08)), base + Vector((s * 0.05, -0.15, -0.2)),
               base + Vector((s * 0.05, -0.12, -0.3))]
        K.chain(bt, pts, [0.07, 0.058, 0.04, 0.016], step=0.4, segs=10, rings=6)
        ring_at = pts[1]
        d = (pts[2] - pts[0]).normalized()
        sub = bmesh.new()
        K.lathe(sub, -0.018, 0.018, lambda t: 0.075, sides=12, rings=1, caps=True)
        sub.transform(Matrix.Translation(ring_at) @ Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4())
        me = bmesh_to_mesh(sub)
        bg.from_mesh(me)
    tk = K.blob("GEO-tusks", lambda bm: bm.from_mesh(bmesh_to_mesh(bt)), voxel=0.01, smooth=3, faces=360,
                material=m["ivory"])
    return [tk, K.obj_from_bm("GEO-tusk_rings", bg, m["gold"])]


def bmesh_to_mesh(bm):
    import bpy
    me = bpy.data.meshes.new("_tmp")
    bm.to_mesh(me)
    bm.free()
    return me


def hair(m, head_ob):
    """A wisp of white beard under the trunk and soft white tufts at the temples."""
    tree = K.bvh_of(head_ob)

    def build(bm):
        p, n = K.surface(tree, C, dir_(0, -0.62))
        base = p + n * 0.02 + Vector((0, 0, 0.04))
        K.chain(bm, [base, base + Vector((0, -0.12, -0.04)), base + Vector((0, -0.24, -0.02)),
                     base + Vector((0.02, -0.32, 0.03))], [0.09, 0.07, 0.04, 0.012], step=0.35, segs=12, rings=8)
        for s in (-1, 1):
            p, n = K.surface(tree, C, Vector((s * 0.92, 0.25, 0.1)))
            P.tuft_chain(bm, p - n * 0.02, (s, -0.25, 0.25), 0.15, 0.06, 3, 0.55)
    return K.blob("GEO-hair", build, voxel=0.012, smooth=4, faces=500, material=m["snow"])


def hat(m):
    """A wide woven straw hat with a darker band and a knob at the top, tipped a little back."""
    base = C + Vector((0, 0.42, 0.04))
    tilt = Matrix.Rotation(0.1, 4, "X")
    to_y = Matrix.Rotation(-math.pi / 2, 4, "X")
    xf = Matrix.Translation(base) @ tilt

    def cone(t):
        return 0.92 * (1 - t) ** 1.15 + 0.03

    bs = bmesh.new()
    K.lathe(bs, 0.0, 0.42, cone, sides=32, rings=10, caps=True)
    # A slight upturn at the brim.
    for v in bs.verts:
        r = math.hypot(v.co.x, v.co.y)
        if r > 0.8:
            v.co.z += (r - 0.8) * 0.25
    bs.transform(xf @ to_y)
    straw = K.obj_from_bm("GEO-hat", bs, m["straw"])
    bb = bmesh.new()
    K.lathe(bb, 0.08, 0.15, lambda t: cone(0.08 / 0.42 + t * 0.07 / 0.42) + 0.012, sides=32, rings=2, caps=False)
    for k in range(4):  # woven rings
        z0 = 0.2 + k * 0.05
        K.lathe(bb, z0, z0 + 0.012, lambda t, z0=z0: cone(z0 / 0.42) + 0.006, sides=32, rings=1, caps=False)
    K.sphere(bb, (0, 0, 0.45), 0.05, 10, 6)
    bb.transform(xf @ to_y)
    band = K.obj_from_bm("GEO-hat_band", bb, m["straw_dark"])
    return [straw, band], (xf @ Vector((0, 0.5, 0))).y


def build(variant="elder"):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = [h, hair(m, h)]
    still += tusks(m, h)
    on = {}
    tp, tobs = trunk(m, body)
    on[tp] = tobs
    on.update(ears(m, body))
    hs, hat_top = hat(m)
    still += hs
    sash_parts, sash_pivot, sash_tails = P.sash(m, t, body, 0.62, 0.78, knot_x=-0.34)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += P.wrap_vest(m, t, "robe", "trim", 0.24, v_top=1.42, v_half=0.05, v_slope=0.38, tw=0.06, name="robe")
    still.append(t)
    wrists = {}
    for side in (-1, 1):
        tag = "l" if side < 0 else "r"
        pivot, obs, paw, down = P.arm(m, side, body, ARM_LEN, "skin", "pad", None)
        pv_at, _ = P.arm_frame(side, ARM_LEN)
        reach = H * ARM_LEN * P.ARM_K
        obs.append(P.band_on(obs[0], f"GEO-sleeve_{tag}", m["robe"], pv_at + down * reach * 0.18, down, 0.12,
                             off=0.02, thick=0.035))
        obs.append(P.band_on(obs[0], f"GEO-sleeve_trim_{tag}", m["trim"], pv_at + down * reach * 0.32, down, 0.025,
                             off=0.03, thick=0.035))
        on[pivot] = obs
        wrists[side] = (pivot, paw - down * 0.2)
        hip = Vector((side * R * 0.5, R * 0.6, -R * 0.2))
        foot = Vector((side * 0.37, 0.17, -0.2))
        lp, lobs, _, _ = P.leg(m, side, body, hip, foot, "skin", "pad", toe_mat="ivory", foot_r=(0.25, 0.18, 0.3),
                               thick=1.08)
        on[lp] = lobs
    P.attach("torso", (0, 1.0, 0), body)
    P.attach("head", Vector((0, C.y - 0.5, C.z)) + (C - Vector((0, C.y - 0.5, C.z))) * P.HEAD_K, body)
    for side, (pv, at) in wrists.items():
        P.attach("wrist_l" if side < 0 else "wrist_r", at, pv)
    # More body: a thin tail with a white tuft, folds falling down the robe's skirt.
    still += P.tail(m, "skin", "GEO-tail", (0, 0.48, 0.62), (0, -0.6, 1), 0.3, 0.04, "snow", 0.1)
    still.append(P.folds(m, t, "robe_fold", "GEO-robe_folds", 0.58, 0.3,
                         (0.45, 0.95, 1.5, 2.1, 2.7, -0.45, -0.95, -1.5, -2.1, -2.7), off=0.065, rad=0.02))
    # A bigger, cuter head: everything on it scaled up about the neck, ears and trunk included.
    head_parts = [h] + [o for o in still if o.name.startswith(("GEO-hair", "GEO-tusk", "GEO-hat"))]
    for pv in [tp] + [k for k in on if k.name.startswith("wiggle_ear")]:
        head_parts += [pv] + list(on[pv])
    hp = Vector((0, C.y - 0.5, C.z))
    P.scale_about(head_parts, hp, P.HEAD_K)
    c2 = hp + (C - hp) * P.HEAD_K
    hr2 = HR * P.HEAD_K
    chin2 = hp + (CHIN - hp) * P.HEAD_K
    hat_top = hp.y + (hat_top - hp.y) * P.HEAD_K
    P.finish(body, still, on, H)

    tree = K.bvh_of(h)
    spread, up, size = 0.32, 0.18, 0.155
    p, _ = K.surface(tree, c2, dir_(spread, up))
    out = ((p - c2).length - size * hr2 * 0.22) / hr2  # set into the face, not bulging
    mn = Vector((0, -0.25, -1)).normalized()
    mp, _ = K.surface(tree, chin2, mn)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(hat_top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r", "trunk"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "wiggles": {"wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
                    "wiggle_ear_l": {"axis": [0, -1, 0], "amp": 0.16, "speed": 1.4, "kind": "sway"},
                    "wiggle_ear_r": {"axis": [0, 1, 0], "amp": 0.16, "speed": 1.4, "kind": "sway"}},
        "fur": [n for n in ("skin", "skin_pink", "skin_pad", "robe", "snow") if n in [x.name for x in K._mats.values()]],
        "flat": [],
        "face": {"c": K.r3(c2), "hr": round(hr2, 4), "spread": spread, "up": up, "size": size, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 2.3, -6.0], "round": 0.88, "glint": 1.4, "tilt": [-0.22, -0.22], "brow_up": 0.15,
                 "brow_w": 1.7, "lid": 0.0, "lid_roll": -0.1, "lid_mat": "skin", "iris": "6b4a2e",
                 "skin": "skin", "brow": "snow"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(mn), "w": round(0.46 * P.HEAD_K, 4),
                  "lip": "skin", "tongue": "e9747f", "rest": "smile"},
    }
    return body, rig


# --- Club: a stand-in palm frond (detail-heavy makes the real one) --------------------

def build_club():
    stem = K.mat("frond_stem", "8f6c3a", 0.8)
    leaf = K.mat("frond_leaf", "5aa646", 0.7)
    leaf2 = K.mat("frond_leaf_light", "7cc25a", 0.7)
    root = K.empty("Club", (0, 0, 0))
    K.empty("grip", (0, 0, 0), root)
    bs = bmesh.new()
    K.lathe(bs, 0.06, -REACH, lambda t: 0.055 - 0.04 * t, sides=10, rings=12, caps=True)
    bl, bl2 = bmesh.new(), bmesh.new()
    n = 11
    for i in range(n):
        z = -0.75 - i * (REACH - 0.85) / (n - 1)
        ln = 0.42 * math.sin(math.pi * (0.25 + 0.75 * (i + 0.5) / n)) + 0.12
        for s in (-1, 1):
            tgt = bl if (i + (s > 0)) % 2 else bl2
            pts = [(s * 0.03, 0.0, z), (s * ln * 0.45, 0.04, z - ln * 0.25), (s * ln, -0.03, z - ln * 0.55)]
            K.ribbon(tgt, pts, [0.06, 0.09, 0.01], normal_hint=(0, 1, 0), thick=0.012)
    K.ribbon(bl, [(0, 0, -REACH + 0.25), (0, 0.02, -REACH + 0.1), (0, 0, -REACH)], [0.08, 0.07, 0.01],
             normal_hint=(0, 1, 0), thick=0.012)
    parts = [K.obj_from_bm("GEO-frond_stem", bs, stem), K.obj_from_bm("GEO-frond_leaves", bl, leaf),
             K.obj_from_bm("GEO-frond_leaves2", bl2, leaf2)]
    for o in parts:
        K.hang(o, root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
