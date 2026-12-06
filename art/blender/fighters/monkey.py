"""Xiao Wukong, the monkey ("Quit monkeying around, there are bananas on the line."): the
cheeky would-be Monkey King and trickster.

The same Xiao Wukong as the code model (client.gd _build_monkey): brown fur, a pale
heart-shaped face and muzzle, big round side ears, a crest of hair spiking up, the red
vest trimmed gold over a pale chest, long arms, a gold circlet, a wide cheeky grin and a
long curled tail with a stolen peach in its curl. Here he is a wiry, bouncy little
acrobat: a big round head, a pale mask that frames big eyes, a flame-like hair crest,
long arms with pale hands, bare hand-like feet, and a kung-fu base costume: the open red
vest piped gold, indigo trousers wrapped gold-brown at the shins.

The circlet and the peach are simple placeholders for the detailers' parts.
"""

import math

import bmesh
from mathutils import Vector

import tiger_kit as K
import medium as M
from medium import R, H, dir_

ANIMAL = "monkey"
VARIANTS = ["kungfu"]

C = Vector((0.0, 1.58, -0.02))
HK = 1.12                      # the head sculpted at 0.54, scaled up (a bigger, cuter head)
HR = 0.54 * HK
ARM = 0.46  # the code model's long arms (client.gd _arms length)


def materials():
    return {
        "coat": K.mat("fur_coat", "7a4f33"),
        "face": K.mat("skin_face", "f3d3a8"),
        "palm": K.mat("skin_palm", "dcae84", 0.7),
        "dark": K.mat("fur_dark", "3a2418", 0.8),
        "nose": K.mat("nose", "5a3424", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "vest": K.mat("vest", "b8322a", 0.85),
        "trim": K.mat("trim", "e3b44a", 0.5),
        "pants": K.mat("pants", "34406a", 0.9),
        "wrap": K.mat("wrap", "c79a5a", 0.9),
        "gold": K.mat("circlet", "e8bb4a", 0.35),
        "peach": K.mat("peach", "f7a582", 0.6),
        "blush": K.mat("peach_blush", "ee6f6c", 0.6),
        "leaf": K.mat("leaf", "5c9a3a", 0.7),
    }


def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 1.05, 0.0), (0.44, 0.32, 0.34))     # chest
        K.ellipsoid(bm, (0, 0.98, -0.12), (0.32, 0.25, 0.24))   # front of the chest
        K.ellipsoid(bm, (0, 0.74, -0.02), (0.36, 0.3, 0.32))    # a little round belly
        K.ellipsoid(bm, (0, 0.5, 0.03), (0.4, 0.26, 0.35))      # hips
        for s in (-1, 1):
            K.ellipsoid(bm, (s * 0.32, 1.2, -0.03), (0.17, 0.14, 0.17))
        K.ellipsoid(bm, (0, 1.32, 0.0), (0.22, 0.13, 0.2))
        M.tuft(bm, Vector((0, 1.0, 0.33)), (0, 0.4, 1), 0.1, 0.05, 3, 0.5, droop=0.4)  # shaggy back
    return K.blob("GEO-torso", build, voxel=0.018, smooth=7, faces=1000, material=m["coat"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.56, 0.52, 0.52))
        K.ellipsoid(bm, C + Vector((0, -0.2, -0.36)), (0.27, 0.19, 0.22))     # muzzle
        K.ellipsoid(bm, C + Vector((0, -0.3, -0.3)), (0.19, 0.11, 0.15))      # chin
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.3, -0.12, -0.24)), (0.22, 0.2, 0.2))   # cheeks
            # Shaggy sideburns.
            M.tuft(bm, C + Vector((s * 0.48, -0.16, -0.06)), (s, -0.55, 0.1), 0.16, 0.06, 3, 0.4, droop=0.2)
        # The crest: three flame-like spikes swept up and back.
        for k, (x, lean, ln) in enumerate(((-0.13, -0.5, 0.26), (0.0, 0.0, 0.34), (0.13, 0.5, 0.26))):
            base = C + Vector((x, 0.44, 0.02))
            tip = base + Vector((lean * 0.12, ln, 0.1))
            K.chain(bm, [base, base.lerp(tip, 0.5) + Vector((lean * 0.03, 0, -0.03)), tip], [0.1, 0.06, 0.018],
                    step=0.35, segs=12, rings=7)
        for x, lean in ((-0.22, -1.0), (0.22, 1.0)):  # two little side spikes
            base = C + Vector((x, 0.38, 0.06))
            K.chain(bm, [base, base + Vector((lean * 0.1, 0.16, 0.08))], [0.07, 0.016], step=0.35, segs=10, rings=6)
    ob = K.blob("GEO-head", build, voxel=0.014, smooth=8, faces=1700, material=m["coat"])
    M.scale_about(ob, C, HK)
    return ob


def face_mask(m, h):
    """The pale heart-shaped face: two lobes round the eyes and the muzzle below."""
    tree = K.bvh_of(h)
    bms = [M.patch(tree, C, dir_(s * 0.28, 0.1), 0.36, 0.34, lift=0.01 + 0.002 * (s > 0), rings=6) for s in (-1, 1)]
    bms.append(M.patch(tree, C, dir_(0, -0.26), 0.52, 0.42, lift=0.014, rings=7, segs=28))
    mask = K.obj_from_bm("GEO-face_mask", M.merge_bms(bms), m["face"])
    bn = bmesh.new()
    p, n = K.surface(tree, C + Vector((0, -0.2, 0)), dir_(0, -0.08))
    for s in (-1, 1):
        K.disc(bn, p + n * 0.014 + Vector((s * 0.035, 0, 0)), n, (0.026, 0.018, 0.012), 10, 5)  # nostrils
    nose = K.obj_from_bm("GEO-nose", bn, m["nose"])
    return mask, nose


def ears(m):
    bo, bi = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        at = C + Vector((s * 0.56, 0.02, 0.02)) * HK
        n = Vector((s * 0.8, 0.1, -0.6)).normalized()
        K.disc(bo, at, n, (0.17, 0.2, 0.08), 16, 8)
        K.disc(bi, at + n * 0.05, n, (0.11, 0.135, 0.035), 12, 6)
    return K.obj_from_bm("GEO-ears", bo, m["coat"]), K.obj_from_bm("GEO-ear_inner", bi, m["face"])


def arm(m, side, body):
    pivot_at, down = M.arm_frame(side, ARM)
    name = "arm_l" if side < 0 else "arm_r"
    pivot = K.empty(name, pivot_at, body)
    reach = H * ARM * 0.96 * 0.8  # shorter, cuter arms than the code model's
    q = pivot_at + down * reach
    fwd = Vector((0, 0, -1))

    def build(bm):
        elbow = pivot_at + down * reach * 0.5 + fwd * 0.03
        K.chain(bm, [pivot_at + down * 0.02, elbow, q - down * 0.08], [0.11, 0.095, 0.09], step=0.3)
        K.ellipsoid(bm, q, (0.115, 0.12, 0.12))
        for k in (-1, 0, 1):  # long fingers curling forward
            K.chain(bm, [q + down * 0.05 + Vector((k * 0.045, 0, -0.04)), q + down * 0.13 + Vector((k * 0.05, 0, -0.08))],
                    [0.035, 0.03], step=0.4, segs=10, rings=6)
        K.chain(bm, [q + Vector((-side * 0.07, 0, -0.05)), q + Vector((-side * 0.1, -0.06, -0.1))], [0.035, 0.03],
                step=0.4, segs=10, rings=6)
        M.tuft(bm, elbow + Vector((0, 0, 0.07)), (side * 0.5, -0.4, 1), 0.09, 0.04, 2, 0.6)
    ob = K.blob(f"GEO-{name}", build, voxel=0.013, smooth=5, faces=480, material=m["coat"])
    wrist = reach - 0.1
    K.cut(ob, [(pivot_at + down * wrist, down)])
    K.paint(ob, lambda p: 1 if (p - pivot_at).dot(down) > wrist else 0, [m["coat"], m["face"]])
    parts = K.split_by_material(ob, prefix=f"GEO-{name}")
    tree = K.bvh_of(*parts)
    palm = Vector((-side * 0.75, -0.3, 0.2)).normalized()
    pad = M.pads(tree, [(q, palm, (0.055, 0.06))], f"GEO-{name}_palm", m["palm"])
    return pivot, parts + [pad], q


def leg(m, side, body):
    hip = Vector((side * R * 0.5, R * 0.6, -R * 0.2))
    name = "leg_l" if side < 0 else "leg_r"
    pivot = K.empty(name, hip, body)
    foot = Vector((side * 0.28, 0.08, -0.17))
    yaw = -side * 0.3
    toe_dir = Vector((-math.sin(yaw), 0, -math.cos(yaw)))
    sd = Vector((-toe_dir.z, 0, toe_dir.x))

    def build(bm):
        K.chain(bm, [hip + Vector((0, 0.05, 0.05)), foot + Vector((0, 0.13, 0.06))], [0.16, 0.11], step=0.3)
        K.ellipsoid(bm, foot, (0.12, 0.08, 0.2), (0, yaw, 0))
        for k in (-1, 0, 1):  # long, hand-like toes
            K.chain(bm, [foot + toe_dir * 0.12 + sd * (k * 0.055), foot + toe_dir * 0.24 + sd * (k * 0.065) +
                         Vector((0, -0.03, 0))], [0.04, 0.034], step=0.4, segs=10, rings=6)
        K.chain(bm, [foot + sd * (side * 0.08), foot + sd * (side * 0.15) + toe_dir * 0.08], [0.04, 0.033],
                step=0.4, segs=10, rings=6)
    ob = K.blob(f"GEO-{name}", build, voxel=0.013, smooth=5, faces=380, material=m["coat"])
    K.cut(ob, [((0, 0.17, 0), (0, 1, 0))])
    K.paint(ob, lambda p: 1 if p.y < 0.17 else 0, [m["coat"], m["face"]])
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.17, 0.27)]
    pants = K.shell(ob, f"GEO-{name}_pants", lambda p: p.y > 0.27, m["pants"], 0.03, 0.035, planes)
    wrap = K.shell(ob, f"GEO-{name}_wrap", lambda p: 0.17 < p.y < 0.27, m["wrap"], 0.034, 0.03, planes)
    M.folds(pants, hip, 7, 0.01, (0, 1, 0), lambda p: max(0.0, min(1.0, (0.33 - p.y) / 0.12 + 0.3)))
    tree = K.bvh_of(ob)
    sole = M.pads(tree, [(foot, Vector((0, -1, 0.2)), (0.07, 0.11))], f"GEO-{name}_sole", m["palm"])
    return pivot, K.split_by_material(ob, prefix=f"GEO-{name}") + [pants, wrap, sole]


def tail(m, body):
    root = Vector((0, H * 0.18, R * 0.9))
    pivot = K.empty("wiggle_tail", root, body)
    pts = [root, Vector((R * 0.15, H * 0.12, R * 1.6)), Vector((R * 0.6, H * 0.16, R * 2.15)),
           Vector((R * 1.2, H * 0.26, R * 2.1)), Vector((R * 1.4, H * 0.38, R * 1.6)), Vector((R * 1.1, H * 0.46, R * 1.35))]

    def build(bm):
        K.chain(bm, pts, [0.075, 0.068, 0.062, 0.058, 0.055, 0.05], step=0.3)
    ob = K.blob("GEO-tail", build, voxel=0.013, smooth=4, faces=380, material=m["coat"])
    # A darker tuft at the tip (also the brows' material: FighterGlb takes face materials
    # from the meshes, so fur_dark must be on one).
    tip = K.blob("GEO-tail_tip", lambda bm: M.tuft(bm, pts[-1], (-0.4, 0.6, -0.3), 0.13, 0.05, 4, 0.55),
                 voxel=0.011, smooth=3, faces=160, material=m["dark"])
    # Placeholder: the stolen peach in the curl.
    peach_at = pts[-1] + Vector((-R * 0.05, R * 0.3, 0))
    bp, bb, bl = bmesh.new(), bmesh.new(), bmesh.new()
    K.ellipsoid(bp, peach_at, (0.13, 0.12, 0.13), segs=16, rings=10)
    K.ellipsoid(bb, peach_at + Vector((0.06, 0.01, -0.05)), (0.08, 0.09, 0.08), segs=12, rings=8)
    K.disc(bl, peach_at + Vector((-0.04, 0.13, 0)), (0.3, 1, 0.2), (0.07, 0.035, 0.012), 10, 4)
    return pivot, [ob, tip, K.obj_from_bm("GEO-ph_peach", bp, m["peach"]), K.obj_from_bm("GEO-ph_peach_blush", bb, m["blush"]),
                   K.obj_from_bm("GEO-ph_peach_leaf", bl, m["leaf"])]


def vest(m, t):
    """The red vest, open all down the front over the pale chest, piped gold, sleeveless."""
    gap = 0.15
    tw, y0, hem = 0.045, 0.78, 0.045

    def opening(p):
        return p.z < 0 and abs(p.x) < gap + 0.1 * max(0.0, 1.3 - p.y)

    def edge(p):
        return abs(p.x) - (gap + 0.1 * max(0.0, 1.3 - p.y)) if p.z < 0 else 9.0

    planes = [((0, y0, 0), (0, 1, 0)), ((0, y0 + hem, 0), (0, 1, 0)), ((0, 1.36, 0), (0, 1, 0))]
    for s in (-1, 1):
        for w in (0.0, tw):
            # The front edges lean out toward the hem.
            planes.append((Vector((s * (gap + w), 1.3, 0)), Vector((s * 1.0, 0.1, 0)).normalized()))
    inside = lambda p: y0 < p.y < 1.36 and not opening(p)
    trim_at = lambda p: p.y < y0 + hem or 0 <= edge(p) < tw
    cloth = K.shell(t, "GEO-vest", lambda p: inside(p) and not trim_at(p), m["vest"], 0.02, 0.035, planes)
    trim = K.shell(t, "GEO-vest_trim", lambda p: inside(p) and trim_at(p), m["trim"], 0.028, 0.035, planes)
    return [cloth, trim]


def trousers(m, t):
    ob = K.shell(t, "GEO-trousers", lambda p: p.y < 0.6, m["pants"], 0.016, 0.03, [((0, 0.6, 0), (0, 1, 0))])
    M.folds(ob, (0, 0, 0.03), 14, 0.012, fade=lambda p: max(0.0, min(1.0, (0.56 - p.y) / 0.2)))
    return ob


def circlet(m, head_parts):
    """Placeholder for the detailers' circlet: a gold band round the brow, a stud at each temple."""
    nrm = Vector((0, 1, 0.12)).normalized()
    centre = C + Vector((0, 0.36, 0)) * HK
    planes = [(centre + nrm * d, nrm) for d in (-0.035, 0.035)]
    band = K.shell(head_parts[0], "GEO-ph_circlet", lambda p: abs((p - centre).dot(nrm)) < 0.035, m["gold"], 0.014,
                   0.03, planes)
    tree = K.bvh_of(*head_parts)
    bs = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, centre, (s * 0.7, 0, -0.7))
        K.disc(bs, p + n * 0.04, n, (0.05, 0.05, 0.03), 12, 6)
    return [band, K.obj_from_bm("GEO-ph_circlet_studs", bs, m["gold"])]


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
    K.cut(t, [((0, 0, -0.12), (0, 0, 1))])
    K.paint(t, lambda p: 1 if p.z < -0.12 and 0.6 < p.y < 1.3 else 0, [m["coat"], m["face"]])
    still += K.split_by_material(t, prefix="GEO-torso")
    mask, nose = face_mask(m, h)
    still += [h, mask, nose]
    e, ei = ears(m)
    still += [e, ei]
    still += circlet(m, [h])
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

    tree = K.bvh_of(h, mask)
    spread, up, size = 0.3, 0.12, 0.23
    out = M.eye_out(tree, C, HR, spread, up, size)
    mouth_n = dir_(0, -0.33)
    mp, _ = K.surface(tree, C + Vector((0, -0.12, 0)), mouth_n)
    top = max((o.matrix_world @ v.co).z for o in (h,) for v in o.data.vertices)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "placeholders": ["GEO-ph_circlet", "GEO-ph_circlet_studs", "GEO-ph_peach", "GEO-ph_peach_blush",
                         "GEO-ph_peach_leaf"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_tail": {"axis": [0, 1, 0], "amp": 0.25, "speed": 1.5, "kind": "sway"},
        },
        "fur": ["fur_coat", "skin_face", "vest", "trim", "pants", "wrap"],
        "flat": [],
        "face": M.face_rig({"c": K.r3(C), "hr": HR, "spread": spread, "up": up, "size": size, "out": round(out, 4),
                            "iris": "8a5a1e", "tilt": [0.15, -0.3], "brow_up": 0.3, "brow_w": 0.9,
                            "skin": "skin_face", "brow": "fur_dark"}),
        "mouth": {"p": K.r3(mp + mouth_n * 0.004), "n": K.r3(mouth_n), "w": round(HR * 0.36, 4),
                  "lip": "skin_face", "tongue": "d9666e", "rest": "smile"},
    }
    return body, rig


def build_club():
    return M.club("staff")
