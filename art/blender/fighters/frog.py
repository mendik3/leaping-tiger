"""Lily-Za ("Ping. Pong. Gone."), the smug ping-pong champ frog, and a placeholder of
his paddle Club.

The same Lily-Za as the code model (client.gd _build_frog): the low, squat one,
green with a pale belly, a wide flat head with big eyes on top (each its own
FighterFace eye, as on stalks), a white sweatband with a red stripe, rosy
cheeks, a stalk of grass in the corner of his mouth, a lily pad with a pink
bloom on the back of his head, sporty wristbands, folded legs with webbed feet
(rig "leg_l"/"leg_r") and a gourd of cold tea swinging at his hip (rig
"gourd", his victory swig). Here he is a cute feature-animation frog: one soft
sculpted body, bright golden eyes wide open (no sleepy lids at rest; his
victory face still savours the swig), little brows for his smugness, a smirk,
and a kung-fu base: white sports shorts trimmed red under the slot-colour sash.

Detailers add the spots' detail, the grass, the gourd's cord and the paddle
(frog_acc.glb, frog_club.glb) on the sockets; the paddle here is a placeholder.
"""

import math
import bmesh
from mathutils import Vector

import tiger_kit as K
import light_kit as L
from light_kit import R, H, REACH, dir_

ANIMAL = "frog"
VARIANTS = ["champ"]

HC = Vector((0.0, 1.02, -0.06))     # head centre
EYE = Vector((0.27, 1.27, -0.2))   # the right eye bulge's centre
ER = 0.21                          # its radius


def materials():
    return {
        "skin": K.mat("skin", "62b43e"),
        "belly": K.mat("belly", "ecf0b4"),
        "spot": K.mat("skin_spot", "3f8f2c"),
        "cheek": K.mat("cheek", "f29a8f", 0.6),
        "terry": K.mat("terry", "f6f2e8", 0.95),
        "stripe": K.mat("stripe", "c93a2e", 0.8),
        "shorts": K.mat("shorts", "f4efe2", 0.9),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "pad": K.mat("lily_pad", "3f8f3a", 0.7),
        "bloom": K.mat("bloom", "f7b6cf", 0.6),
        "gourd": K.mat("gourd", "c98b3a", 0.6),
        "grass": K.mat("grass", "9bb83f", 0.7),
    }


def body_blob(m):
    """Body and head as one soft form: a squat pear, a wide flat head, eye bulges on top."""
    def build(bm):
        K.ellipsoid(bm, (0, 0.44, 0.03), (0.32, 0.33, 0.29))      # a slim, springy body
        K.ellipsoid(bm, (0, 0.68, 0.0), (0.29, 0.2, 0.26))
        K.ellipsoid(bm, (0, 0.82, -0.02), (0.24, 0.14, 0.22))     # a neck, under the big head
        K.ellipsoid(bm, HC, (0.53, 0.33, 0.45))                   # the big, round-wide head
        K.ellipsoid(bm, HC + Vector((0, -0.1, -0.1)), (0.49, 0.22, 0.39))  # and its wide jaw
        for s in (-1, 1):
            K.sphere(bm, Vector((s * EYE.x, EYE.y, EYE.z)), ER, 20, 12)
            K.ellipsoid(bm, HC + Vector((s * 0.36, -0.08, -0.2)), (0.16, 0.13, 0.15))  # cheeks
    return K.blob("GEO-body", build, voxel=0.015, smooth=7, faces=2200, material=m["skin"])


def belly_region(p):
    """A pale belly and throat down the front."""
    if p.z > -0.05:
        return 0
    return 1 if abs(p.x) < 0.17 and p.y < 0.86 else 0


def sweatband(m, ob):
    planes = [((0, y, 0), (0, 1, 0)) for y in (1.02, 1.045, 1.065, 1.09)]
    head = lambda p: p.y > 0.9
    band = K.shell(ob, "GEO-sweatband", lambda p: head(p) and (1.02 < p.y < 1.045 or 1.065 < p.y < 1.09), m["terry"],
                   0.006, 0.02, planes)
    stripe = K.shell(ob, "GEO-sweatband_stripe", lambda p: head(p) and 1.045 < p.y < 1.065, m["stripe"], 0.009, 0.02,
                     planes)
    return [band, stripe]


def shorts(m, ob):
    """White sports shorts from the waist down, a red trim at the hem."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.17, 0.22, 0.52)]
    s = K.shell(ob, "GEO-shorts", lambda p: 0.22 < p.y < 0.52, m["shorts"], 0.014, 0.024, planes)
    t = K.shell(ob, "GEO-shorts_trim", lambda p: 0.17 < p.y < 0.22, m["stripe"], 0.016, 0.024, planes)
    return [s, t]


def face_bits(m, ob):
    tree = K.bvh_of(ob)
    bc, bs, bg = bmesh.new(), bmesh.new(), bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, HC + Vector((s * 0.34, -0.1, -0.2)), (s * 0.4, -0.1, -1))
        K.disc(bc, p + n * 0.004, n, (0.08, 0.05, 0.012), 12, 5)
    # Spots on the back and the top of the head (they read from above).
    for x, y, z in ((0.22, 0.75, 0.35), (-0.25, 0.6, 0.38), (0.02, 0.9, 0.38), (-0.12, 0.42, 0.42), (0.3, 0.45, 0.36),
                    (-0.28, 1.16, 0.2), (0.24, 1.2, 0.22)):
        o = Vector((x, y, 0))
        p, n = K.surface(tree, o, (x * 0.6, 0.2 if y > 1 else 0, 1))
        K.disc(bs, p + n * 0.003, n, (0.065, 0.055, 0.01), 12, 5)
    # The stalk of grass from the right corner of the mouth, with a seed head.
    corner, cn = K.surface(tree, HC + Vector((0.3, -0.18, 0)), (0.5, -0.1, -1))
    tip = corner + Vector((0.25, 0.14, -0.2))
    K.tube(bg, corner + cn * 0.01, tip, 0.009, 0.006, 6)
    K.ellipsoid(bg, tip + Vector((0.02, 0.03, -0.01)), (0.022, 0.05, 0.022), (0, 0, -0.8), 8, 5)
    return [K.obj_from_bm("GEO-cheeks", bc, m["cheek"]), K.obj_from_bm("GEO-spots", bs, m["spot"]),
            K.obj_from_bm("GEO-grass", bg, m["grass"])]


def lily_pad(m, ob):
    tree = K.bvh_of(ob)
    p, n = K.surface(tree, HC, (0, 0.55, 1))
    at = p + n * 0.03
    bm = bmesh.new()
    # The pad: a flat disc with its notch toward the back.
    K.disc(bm, at, n, (0.27, 0.27, 0.018), 20, 6)
    pad = K.obj_from_bm("GEO-lily_pad", bm, m["pad"])
    bb = bmesh.new()
    bloom = at + n * 0.03 + Vector((0.1, 0, 0.02))
    for k in range(5):
        a = 2 * math.pi * k / 5
        d = Vector((math.cos(a), 0.0, math.sin(a)))
        L.oriented(bb, bloom + d * 0.045 + n * 0.035, n * 0.8 + d * 0.6, (0.035, 0.07, 0.018), d, 10, 6)
    K.sphere(bb, bloom + n * 0.03, 0.025, 8, 5)
    return [pad, K.obj_from_bm("GEO-bloom", bb, m["bloom"])]


def arms(m):
    """Little arms (not rigged, as on the code model) with terry wristbands."""
    arm_ob = K.blob("GEO-arms", lambda bm: _arms_build(bm), voxel=0.011, smooth=4, faces=600, material=m["skin"])
    bands = bmesh.new()
    for s in (-1, 1):
        a = Vector((s * 0.29, 0.7, -0.1))
        b = Vector((s * 0.4, 0.44, -0.27))
        c = a.lerp(b, 0.72)
        L.oriented(bands, c, b - a, (0.07, 0.045, 0.07), (0, 0, -1), 14, 6)
    return [arm_ob, K.obj_from_bm("GEO-wristbands", bands, m["terry"])]


def _arms_build(bm):
    for s in (-1, 1):
        a = Vector((s * 0.29, 0.7, -0.1))
        b = Vector((s * 0.4, 0.44, -0.27))
        K.chain(bm, [a, a.lerp(b, 0.5) + Vector((s * 0.03, 0, 0)), b], [0.06, 0.05, 0.055], step=0.3)
        for k in (-1, 0, 1):  # webbed fingers with round tips
            tip = b + Vector((s * 0.02 + k * 0.045, -0.09, -0.05))
            K.chain(bm, [b, tip], [0.025, 0.02], step=0.4, segs=8, rings=5)
            K.sphere(bm, tip, 0.03, 8, 5)
        L.oriented(bm, b + Vector((s * 0.02, -0.055, -0.03)), (0, -1, -0.5), (0.07, 0.04, 0.012), (0, 0.4, -1), 10, 5)


def leg(m, side, body):
    hip = Vector((side * R * 0.95, R * 0.55, R * 0.1))  # the code model's hip pivot
    pivot = K.empty("leg_l" if side < 0 else "leg_r", hip, body)
    foot = Vector((side * 0.36, 0.035, -0.27))

    def build(bm):
        knee = hip + Vector((side * 0.02, 0.1, -0.12))
        K.chain(bm, [hip + Vector((-side * 0.12, -0.02, 0.04)), knee], [0.11, 0.075], step=0.3)  # springy thigh, knee up
        K.sphere(bm, knee, 0.075, 12, 8)
        K.chain(bm, [knee, foot + Vector((0, 0.05, 0.1))], [0.065, 0.045], step=0.3)  # the shin, folded down
        K.ellipsoid(bm, foot, (0.1, 0.03, 0.1), (0, -side * 0.3, 0))
        for k in (-1, 0, 1):  # long toes with round tips
            d = Vector((k * 0.55 - side * 0.15, 0, -1)).normalized()
            K.chain(bm, [foot, foot + d * 0.2], [0.03, 0.022], step=0.4, segs=8, rings=5)
            K.sphere(bm, foot + d * 0.21, 0.032, 8, 5)
        # The webbing between the toes: a thin fan.
        L.oriented(bm, foot + Vector((-side * 0.02, -0.005, -0.12)), (0, 0, -1), (0.13, 0.11, 0.012), (0, 1, 0), 14, 5)
    return pivot, [K.blob(f"GEO-leg_{'l' if side < 0 else 'r'}", build, voxel=0.011, smooth=3, faces=520,
                          material=m["skin"])]


def gourd(m, body):
    at = Vector((-R * 1.0, H * 0.32, -R * 0.25))
    pivot = K.empty("gourd", at, body)
    size = R * 0.26
    c = at + Vector((-R * 0.08, -R * 0.6, 0))

    def build(bm):
        K.sphere(bm, c, size, 16, 10)
        K.sphere(bm, c + Vector((0, size * 1.3, 0)), size * 0.66, 14, 8)
        K.chain(bm, [c + Vector((0, size * 1.8, 0)), c + Vector((0, size * 2.2, 0))], [size * 0.18], step=0.4)
    g = K.blob("GEO-gourd", build, voxel=0.01, smooth=3, faces=300, material=m["gourd"])
    bc = bmesh.new()
    K.ellipsoid(bc, c + Vector((0, size * 0.85, 0)), (size * 0.4, size * 0.12, size * 0.4), segs=12, rings=5)
    K.tube(bc, at + Vector((0, 0.02, 0)), c + Vector((0, size * 1.9, 0)), 0.01, 0.01, 5)
    return pivot, [g, K.obj_from_bm("GEO-gourd_cord", bc, m["stripe"])]


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    ob = body_blob(m)
    still = []
    on = {}
    sash_parts, sash_pivot, tails = L.sash(m, ob, body, 0.5, 0.58, knot_x=-0.16, tail_len=0.2)
    still += sash_parts + sweatband(m, ob) + shorts(m, ob) + face_bits(m, ob) + lily_pad(m, ob) + arms(m)
    on[sash_pivot] = [tails]
    tree = K.bvh_of(ob)  # before painting: the face anchors measure the unsplit body
    K.cut(ob, [((0, 0.86, 0), (0, 1, 0)), ((0.17, 0, 0), (1, 0, 0)), ((-0.17, 0, 0), (1, 0, 0))])
    K.paint(ob, belly_region, [m["skin"], m["belly"]])
    still += K.split_by_material(ob, prefix="GEO-body")
    for side in (-1, 1):
        lp, lparts = leg(m, side, body)
        on[lp] = lparts
    gp, gparts = gourd(m, body)
    on[gp] = gparts
    wrists = {}
    for s in (-1, 1):
        a, b = Vector((s * 0.29, 0.7, -0.1)), Vector((s * 0.4, 0.44, -0.27))
        K.empty(f"socket_wrist_{'l' if s < 0 else 'r'}", a.lerp(b, 0.72), body)
    L.sockets(body, (0, 0.62, -0.38), HC + Vector((0, 0.3, 0.1)), {})
    meshes = L.finish(body, still, on, H)

    # One FighterFace eye on each bulge, looking ahead.
    size = 0.7
    each = []
    for s in (1, -1):
        e = Vector((s * EYE.x, EYE.y, EYE.z))
        p, _ = K.surface(tree, e, dir_(s * 0.12, 0.2))
        each.append({"c": K.r3(e), "hr": ER, "spread": round(0.12 * s, 3), "up": 0.2,
                     "out": round(((p - e).length + 0.004) / ER, 4), "size": size})
    mp, mn = K.surface(tree, HC + Vector((0, -0.04, 0)), (0, -0.2, -1))
    top = L.top_of(*[o for o in meshes if o.name.startswith("GEO-body")])
    # The face's own keys put a pair of stand-in eyes where these are, for the Blender renders.
    fc = Vector((0, 1.25, 0.0))
    t = Vector((EYE.x, EYE.y + 0.05, EYE.z - 0.17)) - fc
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["leg_l", "leg_r", "gourd"],
        "sockets": ["socket_torso", "socket_head", "socket_wrist_l", "socket_wrist_r"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "gourd": {"axis": [1, 0, 0.4], "amp": 0.18, "speed": 2.0, "kind": "sway"},
        },
        "fur": ["skin", "belly", "skin_spot", "terry", "shorts"],
        "flat": [],
        "face": {"c": K.r3(fc), "hr": round(t.length, 4), "spread": round(t.x / t.length, 4),
                 "up": round(t.y / t.length, 4), "size": round(ER * size / t.length, 4), "out": 1.0,
                 "each": each,
                 "look": [0.0, 0.0], "aim": [0.0, 1.8, -6.0], "round": 0.88, "glint": 1.4, "tilt": [0.2, -0.15], "brow_up": -0.45, "brow_w": 0.8,
                 "skin": "skin", "brow": "skin_spot", "iris": "e3b23a"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(mn), "w": 0.34,
                  "lip": "skin", "tongue": "e88a8a", "rest": "smile"},
    }
    return body, rig


def build_club():
    """A placeholder ping-pong paddle: a wooden handle at the grip, the round blade
    (red face up, black under) at the far end, its rim at exactly -REACH."""
    wood = K.mat("paddle_wood", "c79a5b", 0.6)
    red = K.mat("paddle_red", "d02a2e", 0.7)
    black = K.mat("paddle_black", "1d1d20", 0.7)
    root = K.empty("Club", (0, 0, 0))
    br = (REACH - 0.8) * 0.5
    bz = -(REACH - br)
    bw, brd, bbk = bmesh.new(), bmesh.new(), bmesh.new()
    K.lathe(bw, 0.06, -0.85, lambda t: 0.05 + 0.012 * math.sin(math.pi * min(1, t * 1.4)), sides=10, rings=6)
    K.ellipsoid(bw, (0, 0, bz), (br, 0.02, br), segs=24, rings=6)
    K.ellipsoid(brd, (0, 0.016, bz), (br * 0.97, 0.008, br * 0.97), segs=24, rings=4)
    K.ellipsoid(bbk, (0, -0.016, bz), (br * 0.97, 0.008, br * 0.97), segs=24, rings=4)
    parts = [K.obj_from_bm("GEO-paddle_wood", bw, wood), K.obj_from_bm("GEO-paddle_red", brd, red),
             K.obj_from_bm("GEO-paddle_black", bbk, black)]
    for o in parts:
        K.hang(o, root)
    L.grip_socket(root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
