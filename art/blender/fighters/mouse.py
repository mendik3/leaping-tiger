"""Xiao Shu ("First in the zodiac. First in the fight."), the speedy zodiac rat
ninja, and a placeholder of his chopstick Club.

The same Xiao Shu as the code model (client.gd _build_mouse): a small grey
mouse in a navy ninja suit and hood, big round pink-lined ears poking out of
it, a red headband with long tails that stream, wraps on his forearms and
shins, a pink nose and whiskers, a long pink tail (rig "tail"), feet on their
own heel pivots (the Scurry's patter) and a nervous sweat drop FighterFace
shows when he frets. Here he is a cute, eager feature-animation mouse: a big
head, the hood open round his face so the expressions read (the code model's
mask hid his mouth), bright blue eyes and an eager grin.

Detailers add the shuriken, pouch, stitching and the cheese charm
(mouse_acc.glb) on the sockets; the chopstick here is a placeholder.
"""

import math
import bmesh
from mathutils import Vector

import tiger_kit as K
import light_kit as L
from light_kit import R, H, REACH, dir_

ANIMAL = "mouse"
VARIANTS = ["ninja"]

C = Vector((0.0, 1.4, 0.0))
HR = 0.5                        # head radius (before GROW)
GROW = 1.14                     # the head scaled up about the jaw: cuter proportions
ARM_LEN = 0.3


def materials():
    return {
        "coat": K.mat("fur_grey", "b7b2b8"),
        "light": K.mat("fur_light", "f1ece6"),
        "pink": K.mat("skin_pink", "f2a0b0", 0.6),
        "suit": K.mat("suit", "353f74", 0.85),
        "dark": K.mat("suit_dark", "222744", 0.85),
        "wrap": K.mat("wrap", "9a9cb6", 0.9),
        "band": K.mat("headband", "d43a2e", 0.8),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "drop": K.mat("sweat", "9fd8f5", 0.15),
        "bean": K.mat("paw_bean", "e07d95", 0.6),
    }


def torso(m):
    """The suited body, with short legs down to his feet (the feet move, the legs don't)."""
    def build(bm):
        K.ellipsoid(bm, (0, 0.52, 0.02), (0.36, 0.3, 0.33))
        K.ellipsoid(bm, (0, 0.74, 0.0), (0.33, 0.3, 0.3))
        K.ellipsoid(bm, (0, 0.95, 0.0), (0.29, 0.17, 0.25))   # shoulders
        K.ellipsoid(bm, (0, 1.08, 0.0), (0.16, 0.13, 0.15))   # neck
        for s in (-1, 1):
            K.chain(bm, [(s * 0.17, 0.4, 0.0), (s * 0.19, 0.12, -0.03)], [0.13, 0.1], step=0.3)
    return K.blob("GEO-torso", build, voxel=0.015, smooth=6, faces=1100, material=m["suit"])


def gi_trim(m, torso_ob):
    """The crossed collar of the ninja jacket (right over left), in the wrap grey,
    and wraps round the shins."""
    out = []
    a, b = Vector((0.2, 1.06, -0.12)), Vector((-0.12, 0.62, -0.3))
    d = (b - a).normalized()
    nrm = d.cross(Vector((0, 0, 1))).normalized()
    planes = [(a + nrm * k, nrm) for k in (-0.035, 0.035)]
    out.append(K.shell(torso_ob, "GEO-collar_r", lambda p: abs((p - a).dot(nrm)) < 0.035 and p.z < 0 and p.y > 0.62,
                       m["wrap"], 0.014, 0.022, planes))
    a2, b2 = Vector((-0.2, 1.06, -0.12)), Vector((0.02, 0.78, -0.33))
    d2 = (b2 - a2).normalized()
    n2 = d2.cross(Vector((0, 0, 1))).normalized()
    planes2 = [(a2 + n2 * k, n2) for k in (-0.035, 0.035)]
    # Under the right lapel, so only its upper part shows.
    out.append(K.shell(torso_ob, "GEO-collar_l", lambda p: abs((p - a2).dot(n2)) < 0.035 and p.z < 0 and p.y > 0.82
                       and (p - a).dot(nrm) > 0.035, m["wrap"], 0.01, 0.02, planes2))
    # Folds: the jacket bunched under the sash and the trousers creased at the knee.
    tree = K.bvh_of(torso_ob)
    bf = bmesh.new()
    for s in (-1, 1):
        for k, (y0, y1) in enumerate(((0.8, 0.66), (0.86, 0.68))):
            x = s * (0.2 + k * 0.07)
            L.surface_line(bf, tree, [Vector((x, y0, 0)), Vector((x + s * 0.02, (y0 + y1) * 0.5, 0)),
                                      Vector((x + s * 0.01, y1, 0))], (s * 0.25, 0, -1), 0.007)
        for dx in (-0.03, 0.03):
            L.surface_line(bf, tree, [Vector((s * 0.15 + dx, 0.4, 0)), Vector((s * 0.18 + dx * 1.5, 0.33, 0)),
                                      Vector((s * 0.2 + dx, 0.29, 0))], (s * 0.1, 0, -1), 0.0065)
    out.append(L.bm_blob("GEO-suit_folds", bf, m["dark"], voxel=0.006, smooth=2, faces=500))
    # A tuft of chest fur peeking from the collar's V.
    out.append(K.blob("GEO-chest_tuft", lambda bm: L.tuft(bm, Vector((0.03, 0.97, -0.21)), (0, 0.6, -1), 0.1, 0.042, 3,
                                                          0.5), voxel=0.008, smooth=2, faces=160, material=m["light"]))
    planes3 = [((0, y, 0), (0, 1, 0)) for y in (0.14, 0.27)]
    out.append(K.shell(torso_ob, "GEO-shin_wraps", lambda p: 0.14 < p.y < 0.27, m["wrap"], 0.01, 0.02, planes3))
    return out


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.5, 0.46, 0.47))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.24, -0.15, -0.2)), (0.2, 0.17, 0.2))   # cheeks
            L.tuft(bm, C + Vector((s * 0.42, -0.16, -0.1)), (s, -0.2, 0.3), 0.13, 0.055, 3, 0.55, (0, 0, 1))
        # The snout, pointing forward.
        K.ellipsoid(bm, C + Vector((0, -0.12, -0.38)), (0.18, 0.14, 0.18))
        K.ellipsoid(bm, C + Vector((0, -0.1, -0.52)), (0.09, 0.08, 0.09))
    return K.blob("GEO-head", build, voxel=0.013, smooth=8, faces=1700, material=m["coat"])


def face_bits(m, head_ob):
    tree = K.bvh_of(head_ob)
    p, n = K.surface(tree, C + Vector((0, -0.08, 0)), (0, 0.1, -1))
    bm = bmesh.new()
    K.ellipsoid(bm, p + n * 0.025, (0.055, 0.045, 0.045), segs=12, rings=8)
    nose = K.obj_from_bm("GEO-nose", bm, m["pink"])
    bw = bmesh.new()
    for s in (-1, 1):
        q, qn = K.surface(tree, C + Vector((s * 0.1, -0.13, -0.3)), (s * 0.6, 0, -1))
        for k in (-1, 1):
            K.tube(bw, q + qn * 0.005, q + Vector((s * 0.26, 0.04 * k + 0.02, 0.02)), 0.008, 0.003, 5)
    whiskers = K.obj_from_bm("GEO-whiskers", bw, m["dark"])
    bc = bmesh.new()
    for s in (-1, 1):
        q, qn = K.surface(tree, C, dir_(s * 0.6, -0.22))
        K.disc(bc, q + qn * 0.003, qn, (0.065, 0.042, 0.012), 12, 5)
    cheeks = K.obj_from_bm("GEO-cheeks", bc, m["pink"])
    return [nose, whiskers, cheeks]


def hood(m, head_ob):
    """The hood: over the crown, sides and back, open round the face (its top edge
    hidden under the headband), cut crisp by planes."""
    top, bot, sx, fz = C.y + 0.26, C.y - 0.4, 0.4, -0.1
    planes = [((0, top, 0), (0, 1, 0)), ((0, bot, 0), (0, 1, 0)), ((sx, 0, 0), (1, 0, 0)), ((-sx, 0, 0), (1, 0, 0)),
              ((0, 0, fz), (0, 0, 1))]

    def keep(p):
        face = p.z < fz and p.y < top and abs(p.x) < sx
        return not face and p.y > bot
    hd = K.shell(head_ob, "GEO-hood", keep, m["suit"], 0.022, 0.03, planes)
    # A seam down the back of the hood (its crown is under the headband).
    tree = K.bvh_of(hd)
    bm = bmesh.new()
    L.surface_line(bm, tree, [C + Vector((0, y, 0)) for y in (0.3, 0.1, -0.1, -0.3)], (0, 0, 1), 0.008, 0.003)
    return [hd, L.bm_blob("GEO-hood_seam", bm, m["dark"], voxel=0.007, smooth=2, faces=240)]


def muzzle(m):
    def build(bm):
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.07, -0.19, -0.45)), (0.1, 0.075, 0.09))
        K.ellipsoid(bm, C + Vector((0, -0.26, -0.4)), (0.08, 0.055, 0.07))
    return K.blob("GEO-muzzle", build, voxel=0.01, smooth=5, faces=450, material=m["light"])


def headband(m, head_ob, body):
    nrm = Vector((0, 1, 0.3)).normalized()
    centre = C + Vector((0, 0.26, 0))
    w = 0.05
    planes = [(centre + nrm * d, nrm) for d in (-w, w)]
    band = K.shell(head_ob, "GEO-headband", lambda p: abs((p - centre).dot(nrm)) < w and p.y > C.y, m["band"], 0.062,
                   0.03, planes)
    tree = K.bvh_of(head_ob)
    p, n = K.surface(tree, centre, (0, -0.25, 1))
    knot_at = p + n * 0.08
    bk = bmesh.new()
    K.disc(bk, knot_at, n, (0.07, 0.06, 0.05))
    knot = K.obj_from_bm("GEO-headband_knot", bk, m["band"])
    pivot = K.empty("wiggle_band", knot_at, body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.03, -0.01, 0.02))
        K.ribbon(bt, [o, o + Vector((k * 0.1, -0.08, 0.25)), o + Vector((k * 0.18, -0.14, 0.52)),
                      o + Vector((k * 0.22, -0.12, 0.8))], [0.08, 0.085, 0.08, 0.06], normal_hint=(0, 1, 0.3),
                 thick=0.02)
    tails = K.obj_from_bm("GEO-headband_tails", bt, m["band"])
    return [band, knot], pivot, tails


def ears(m):
    bm, bi = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        at = C + Vector((s * 0.4, 0.4, 0.04))
        n = Vector((s * 0.35, 0.15, -1.0)).normalized()
        K.disc(bm, at, n, (0.28, 0.27, 0.06), 20, 10)
        K.disc(bi, at + n * 0.035, n, (0.2, 0.19, 0.03), 16, 8)
    return [K.obj_from_bm("GEO-ears", bm, m["coat"]), K.obj_from_bm("GEO-ear_inner", bi, m["pink"])]


def arm(m, side, body):
    pivot_at, down = L.arm_frame(side, ARM_LEN)
    pivot = K.empty("arm_l" if side < 0 else "arm_r", pivot_at, body)
    reach = H * ARM_LEN * 0.96 * 0.82  # short, chubby arms
    q = pivot_at + down * reach
    fwd = Vector((0, 0, -1))
    out = Vector((side, 0, 0))

    def build(bm):
        elbow = pivot_at + down * reach * 0.5 + Vector((0, 0, 0.02))
        K.chain(bm, [pivot_at + down * 0.02, elbow, q - down * 0.06], [0.11, 0.1, 0.1], step=0.3)
        L.tuft(bm, elbow + Vector((0, 0, 0.05)), (side * 0.3, -0.3, 1), 0.08, 0.035, 2, 0.6)
    ob = K.blob(f"GEO-arm_{'l' if side < 0 else 'r'}", build, voxel=0.011, smooth=4, faces=340, material=m["suit"])

    def paw(bm):
        K.ellipsoid(bm, q, (0.095, 0.1, 0.1))
        for k in (-1, 0, 1):
            K.sphere(bm, q + down * 0.07 + fwd * 0.05 + Vector((k * 0.04, 0, 0)), 0.035, 10, 6)
    pw = K.blob(f"GEO-paw_{'l' if side < 0 else 'r'}", paw, voxel=0.009, smooth=3, faces=240, material=m["pink"])
    # Rosy beans: the palm and a pad on each finger.
    tree = K.bvh_of(pw)
    bp = bmesh.new()
    p, n = K.surface(tree, q, Vector((-side * 0.75, -0.35, 0.2)).normalized())
    K.disc(bp, p + n * 0.003, n, (0.042, 0.038, 0.012), 10, 5)
    for k in (-1, 0, 1):
        p, n = K.surface(tree, q + down * 0.07 + fwd * 0.05 + Vector((k * 0.04, 0, 0)), down * 0.6 + fwd)
        K.disc(bp, p + n * 0.002, n, (0.017, 0.015, 0.008), 8, 4)
    pads = K.obj_from_bm(f"GEO-paw_pads_{'l' if side < 0 else 'r'}", bp, m["bean"])
    planes = [(pivot_at + down * d, down) for d in (reach * 0.5, reach * 0.86)]
    wrap = K.shell(ob, f"GEO-wrap_{'l' if side < 0 else 'r'}",
                   lambda p: reach * 0.5 < (p - pivot_at).dot(down) < reach * 0.86, m["wrap"], 0.008, 0.016, planes)
    return pivot, [ob, pw, pads, wrap], q


def foot(m, side, body):
    at = Vector((side * R * 0.42, R * 0.12, -R * 0.1))  # the code model's heel pivot
    pivot = K.empty("foot_l" if side < 0 else "foot_r", at, body)

    def build(bm):
        K.ellipsoid(bm, at + Vector((0, 0.0, -0.08)), (0.1, 0.07, 0.15))
        K.ellipsoid(bm, at + Vector((0, 0.03, 0.0)), (0.09, 0.07, 0.09))
        # Tabi: the big toe apart from the rest (the split reads as a notch at the tip).
        K.ellipsoid(bm, at + Vector((-side * 0.045, 0.0, -0.2)), (0.04, 0.05, 0.07))
        K.ellipsoid(bm, at + Vector((side * 0.035, -0.005, -0.19)), (0.06, 0.05, 0.075))
    ob = K.blob(f"GEO-foot_{'l' if side < 0 else 'r'}", build, voxel=0.008, smooth=2, faces=360, material=m["dark"])
    # The ankle tie.
    planes = [(at + Vector((0, y, 0)), (0, 1, 0)) for y in (0.035, 0.06)]
    tie = K.shell(ob, f"GEO-foot_tie_{'l' if side < 0 else 'r'}", lambda p: 0.035 < p.y - at.y < 0.06 and p.z > at.z - 0.07,
                  m["wrap"], 0.006, 0.012, planes)
    return pivot, [ob, tie]


def tail(m, body):
    root = Vector((0, H * 0.15, R * 0.9))
    pivot = K.empty("tail", root, body)
    pts = [root, Vector((0, 0.06, R * 1.7)), Vector((R * 0.5, 0.05, R * 2.4)), Vector((R * 1.1, 0.1, R * 2.7)),
           Vector((R * 1.4, 0.22, R * 2.6))]

    def build(bm):
        K.chain(bm, pts, [0.05, 0.042, 0.034, 0.026, 0.016], step=0.4, segs=10, rings=6)
    return pivot, [K.blob("GEO-tail", build, voxel=0.01, smooth=3, faces=360, material=m["pink"])]


def sweat(m, body):
    at = C + dir_(-0.7, 0.2) * HR * 1.04
    pivot = K.empty("sweat", at, body)
    bm = bmesh.new()
    K.sphere(bm, at, 0.04, 10, 6)
    K.tube(bm, at + Vector((0, 0.02, 0)), at + Vector((0, 0.08, 0)), 0.036, 0.0, 10)
    ob = K.obj_from_bm("GEO-sweat", bm, m["drop"])
    ob.hide_render = True  # shown only when he frets (FighterFace)
    return pivot, [ob]


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = []
    on = {}
    sash_parts, sash_pivot, tails = L.sash(m, t, body, 0.5, 0.6, knot_x=-0.15, tail_len=0.22)
    still += sash_parts + gi_trim(m, t) + [t]
    on[sash_pivot] = [tails]
    hd = hood(m, h)
    fb = face_bits(m, h)
    er = ears(m)
    still += hd + fb + er
    hb, hb_pv, hb_tails = headband(m, h, body)
    still += hb
    on[hb_pv] = [hb_tails]
    mz = muzzle(m)
    still += [h, mz]
    wrists = {}
    for side in (-1, 1):
        pv, parts, paw = arm(m, side, body)
        on[pv] = parts
        wrists[side] = (pv, paw - L.arm_frame(side, ARM_LEN)[1] * 0.1)
        fp, fparts = foot(m, side, body)
        on[fp] = fparts
    tp, tparts = tail(m, body)
    on[tp] = tparts
    sp, sparts = sweat(m, body)
    on[sp] = sparts
    # A bigger head (cuter proportions), grown about the jaw so it still sits on the neck.
    g = L.grow([h, mz] + hd + fb + er + hb + [hb_tails] + sparts, [hb_pv, sp], C + Vector((0, -0.32, 0)), GROW)
    L.sockets(body, (0, 0.8, 0.3), g(C + Vector((0, 0.45, 0))), wrists)
    meshes = L.finish(body, still, on, H)

    c, hr = g(C), HR * GROW
    tree = K.bvh_of(h)
    spread, up = 0.34, 0.12
    p, _ = K.surface(tree, c, dir_(spread, up))
    out = ((p - c).length + 0.006) / hr
    mp, mn = K.surface(K.bvh_of(h, mz), c + Vector((0, -0.25, 0)) * GROW, (0, -0.3, -1))
    mn = dir_(0, -0.3)
    top = L.top_of(*[o for o in meshes if o.name in ("GEO-ears", "GEO-hood")])
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "foot_l", "foot_r", "tail"],
        "sockets": ["socket_torso", "socket_head", "socket_wrist_l", "socket_wrist_r"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_band": {"axis": [0, 1, 0], "amp": 0.35, "speed": 3.0, "kind": "sway"},
            "tail": {"axis": [0, 1, 0], "amp": 0.4, "speed": 2.4, "kind": "sway"},
        },
        "fur": ["fur_grey", "fur_light", "suit", "suit_dark", "wrap", "headband"],
        "flat": [],
        "extras": {"sweat": "sweat"},
        "face": {"c": K.r3(c), "hr": round(hr, 4), "spread": spread, "up": up, "size": 0.21, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 1.8, -6.0], "round": 0.88, "glint": 1.4, "tilt": [0.12, 0.12], "brow_up": 0.1,
                 "brow_w": 0.9, "skin": "fur_grey", "brow": "suit_dark", "iris": "3d7fd0"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(mn), "w": round(hr * 0.3, 4),
                  "lip": "fur_light", "tongue": "e9747f", "rest": "smile"},
    }
    return body, rig


def build_club():
    """A placeholder lacquered chopstick: red with gold bands, a pale wooden tip at -REACH."""
    lacquer = K.mat("lacquer", "b82a2a", 0.35)
    gold = K.mat("gold", "e3b44a", 0.3)
    wood = K.mat("chop_wood", "dcbc8e", 0.6)
    root = K.empty("Club", (0, 0, 0))
    bl, bg, bw = bmesh.new(), bmesh.new(), bmesh.new()
    z1 = -REACH * 0.8
    K.lathe(bl, 0.05, z1, lambda t: 0.055 + (0.034 - 0.055) * t, sides=10, rings=6)
    for a, b in ((0.05, 0.0), (-0.12, -0.19)):
        K.lathe(bg, a, b, lambda t: 0.061, sides=10, rings=1)
    K.lathe(bw, z1, -REACH, lambda t: 0.034 + (0.012 - 0.034) * t, sides=10, rings=4)
    parts = [K.obj_from_bm("GEO-chopstick", bl, lacquer), K.obj_from_bm("GEO-chop_gold", bg, gold),
             K.obj_from_bm("GEO-chop_tip", bw, wood)]
    for o in parts:
        K.hang(o, root)
    L.grip_socket(root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
