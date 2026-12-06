"""Auntie Yaya ("Did you eat? No? Then why are you fighting?"), the scolding, feeding
auntie duck, and a placeholder of her umbrella Club.

The same Auntie Yaya as the code model (client.gd _build_duck): a round yellow
duck with amber wings on their own shoulder pivots (rig "wing_l"/"wing_r", the
flap), a perky tail that wags, orange feet on hip pivots, a polka-dot plum
headscarf knotted under her bill, and a bill that purses for a pout and drops
open (FighterFace "bill" and "jaw"). Here she is a cute, plump feature-animation
auntie: a big round head, bright brown eyes wide open with one brow arched (the
auntie look, not a droopy one), rosy cheeks (FighterFace "blush" for her
victory), and a kung-fu base: a padded teal jacket with a mandarin collar,
gold trim and frog buttons.

Detailers add the cat-eye glasses and their chain, the pearls and the handbag
(duck_acc.glb) on the sockets; the umbrella here is a placeholder (the game
still adds the open canopy for her Umbrella Glide).
"""

import math
import bmesh
from mathutils import Vector

import tiger_kit as K
import light_kit as L
from light_kit import R, H, REACH, dir_

ANIMAL = "duck"
VARIANTS = ["auntie"]

C = Vector((0.0, 1.26, -0.06))
HR = 0.42                       # head radius (before GROW)
GROW = 1.14                     # the head scaled up about the neck: cuter proportions


def materials():
    return {
        "down": K.mat("down", "f7d046"),
        "wing": K.mat("wing", "e0a02a"),
        "tip": K.mat("wing_tip", "c07c18"),
        "bill": K.mat("bill", "f28c26", 0.6),
        "jaw": K.mat("bill_low", "dc7420", 0.6),
        "mouth": K.mat("mouth", "5a1a1a", 0.7),
        "scarf": K.mat("scarf", "8e3d86", 0.85),
        "dot": K.mat("scarf_dot", "f6e6f0", 0.85),
        "jacket": K.mat("jacket", "2e7d78", 0.85),
        "quilt": K.mat("jacket_quilt", "22605c", 0.85),
        "trim": K.mat("trim", "e3b44a", 0.5),
        "blush": K.mat("blush", "f4a0b5", 0.6),
        "glasses": K.mat("glasses_plum", "6a2a5e", 0.45),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
    }


def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.52, 0.0), (0.48, 0.48, 0.47))      # round and plump
        K.ellipsoid(bm, (0, 0.46, -0.1), (0.42, 0.36, 0.4))       # her front
        K.ellipsoid(bm, (0, 0.9, -0.03), (0.28, 0.18, 0.26))      # shoulders
        K.ellipsoid(bm, (0, 1.02, -0.05), (0.2, 0.14, 0.2))       # neck
    return K.blob("GEO-torso", build, voxel=0.016, smooth=7, faces=1200, material=m["down"])


def jacket(m, torso_ob):
    """A padded kung-fu jacket over the body: a curved front edge to her right
    (as on a qipao-style jacket), gold trim, a mandarin collar, frog buttons."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.3, 0.35, 0.97)]
    nr = Vector((1, 0.35, 0)).normalized()
    po = Vector((0.08, 0.8, 0))
    planes += [(po - nr * 0.025, nr), (po + nr * 0.025, nr)]

    def edge(p):
        return p.z < -0.1 and abs((p - po).dot(nr)) < 0.025 and p.y > 0.5

    cloth = K.shell(torso_ob, "GEO-jacket", lambda p: 0.35 < p.y < 0.97 and not edge(p), m["jacket"], 0.02, 0.03,
                    planes)
    trim = K.shell(torso_ob, "GEO-jacket_trim", lambda p: 0.3 < p.y < 0.35 or (edge(p) and p.y < 0.97), m["trim"],
                   0.026, 0.03, planes)
    tree = K.bvh_of(torso_ob)
    bm = bmesh.new()
    for i in range(13):
        a = math.radians(-140 + 280 * i / 12)
        p, n = K.surface(tree, (0, 0.98, -0.05), (math.sin(a), 0, math.cos(a)))
        K.ellipsoid(bm, p + n * 0.02, (0.03, 0.04, 0.03), segs=8, rings=5)
    collar = L.bm_blob("GEO-collar", bm, m["jacket"], voxel=0.01, smooth=3, faces=260)
    bf = bmesh.new()
    for y in (0.86, 0.74, 0.62):
        p, n = K.surface(tree, (0.08 - (y - 0.8) * 0.35 + 0.02, y, 0), (0, 0, -1))
        a, b = p + n * 0.05 + Vector((-0.05, 0, 0)), p + n * 0.05 + Vector((0.05, 0, 0))
        K.tube(bf, a, b, 0.014, 0.014, 6)
        K.sphere(bf, a, 0.025, 8, 5)
        K.sphere(bf, b, 0.025, 8, 5)
    # Quilting: the padded jacket stitched in channels round the body (not over the trim edge).
    ctree = K.bvh_of(cloth)
    bq = bmesh.new()
    for y in (0.5, 0.64, 0.78):
        run = []
        for i in range(25):
            a = math.radians(-125 + 250 * i / 24)  # round the back to the sides (the wings cover the rest)
            hit, n = K.surface(ctree, (0, y, 0), (math.sin(a), 0, math.cos(a)))
            near_edge = (hit.z < -0.1 and abs((hit - po).dot(nr)) < 0.06) or Vector((hit.x, 0, hit.z)).length > 0.56
            if near_edge:
                if len(run) > 1:
                    K.chain(bq, run, [0.008], step=0.6, segs=8, rings=5)
                run = []
                continue
            run.append(hit + n * 0.006)
        if len(run) > 1:
            K.chain(bq, run, [0.008], step=0.6, segs=8, rings=5)
    quilt = L.bm_blob("GEO-jacket_quilt", bq, m["quilt"], voxel=0.006, smooth=2, faces=700)
    return [cloth, trim, collar, quilt, K.obj_from_bm("GEO-frogs", bf, m["trim"])]


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (HR * 1.02, HR * 0.96, HR))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.2, -0.12, -0.18)), (0.16, 0.14, 0.16))  # full cheeks
    return K.blob("GEO-head", build, voxel=0.012, smooth=8, faces=1500, material=m["down"])


def scarf(m, head_ob, body):
    """The headscarf over her crown and back of the head, its edge framing the face,
    dotted, knotted under the bill with two short tails."""
    fz, sy, oy, ox, oh = -0.1, C.y - 0.3, C.y - 0.03, 0.33, 0.28
    planes = [((0, sy, 0), (0, 1, 0))]

    def keep(p):
        front = p.z < C.z + fz and (p.x / ox) ** 2 + ((p.y - oy) / oh) ** 2 < 1.0
        return not front and p.y > sy
    cap = K.shell(head_ob, "GEO-scarf", keep, m["scarf"], 0.02, 0.03, planes)
    tree = K.bvh_of(cap)
    bd = bmesh.new()
    for i in range(16):
        a = 2 * math.pi * i / 8 + (0.4 if i >= 8 else 0)
        tilt = 0.45 if i < 8 else 1.05
        d = Vector((math.sin(a) * math.sin(tilt), math.cos(tilt), math.cos(a) * math.sin(tilt)))
        p, n = K.surface(tree, C, d)
        if not keep(p - n * 0.03):
            continue
        K.disc(bd, p + n * 0.002, n, (0.035, 0.035, 0.008), 10, 4)
    dots = K.obj_from_bm("GEO-scarf_dots", bd, m["dot"])
    # A rolled hem round the face (a clean edge), and the ends down each side to
    # the knot under the bill.
    bk = bmesh.new()
    htree = K.bvh_of(head_ob)
    hem = []
    for i in range(29):
        a = math.radians(-215 + 250 * i / 28)
        hp, hn = K.surface(htree, (ox * math.cos(a), oy + oh * math.sin(a), C.z), (0, 0, -1))
        hem.append(hp + hn * 0.04)
    K.chain(bk, hem, [0.04], step=0.6, segs=10, rings=6)
    knot = C + Vector((0, -0.34, -0.27))
    for s in (-1, 1):
        K.chain(bk, [hem[0 if s < 0 else -1], C + Vector((s * 0.2, -0.33, -0.2)), knot], [0.045, 0.045, 0.045],
                step=0.4)
    K.ellipsoid(bk, knot, (0.065, 0.055, 0.05))
    ties = L.bm_blob("GEO-scarf_ties", bk, m["scarf"], voxel=0.01, smooth=3, faces=600)
    bt = bmesh.new()
    for s in (-1, 1):
        o = knot + Vector((s * 0.02, -0.03, 0))
        K.ribbon(bt, [o, o + Vector((s * 0.05, -0.08, -0.03)), o + Vector((s * 0.09, -0.16, -0.02))], [0.05, 0.06, 0.07],
                 normal_hint=(0, 0, -1), thick=0.016)
    tails = K.obj_from_bm("GEO-scarf_tails", bt, m["scarf"])
    # A kiss curl of down escaping the scarf over her brow.
    cp, cn = K.surface(htree, (0.06, oy + oh - 0.02, C.z), (0, 0, -1))
    curl = K.blob("GEO-curl", lambda bm: K.chain(bm, [cp - cn * 0.01, cp + cn * 0.05 + Vector((0.03, -0.02, 0)),
                                                       cp + cn * 0.07 + Vector((-0.01, -0.07, 0)),
                                                       cp + cn * 0.05 + Vector((-0.04, -0.05, 0))],
                                                   [0.028, 0.024, 0.018, 0.012], step=0.3, segs=10, rings=6),
                  voxel=0.007, smooth=2, faces=200, material=m["down"])
    return [cap, dots, ties, tails, curl]


def bill(m, body):
    """The bill on its own pivot ("bill" purses), the lower half on "jaw" (drops open)."""
    at = C + Vector((0, -HR * 0.3, -HR * 0.62))
    bp = K.empty("bill", at, body)
    jp = K.empty("jaw", at + Vector((0, -HR * 0.08, 0)), bp)
    jaw_at = at + Vector((0, -HR * 0.08, 0))

    def upper(bm):
        K.ellipsoid(bm, at + Vector((0, HR * 0.05, -HR * 0.38)), (HR * 0.4, HR * 0.13, HR * 0.46), (0.12, 0, 0))
        K.ellipsoid(bm, at + Vector((0, HR * 0.08, -HR * 0.1)), (HR * 0.34, HR * 0.14, HR * 0.2))
    up = K.blob("GEO-bill", upper, voxel=0.009, smooth=4, faces=400, material=m["bill"])

    def lower(bm):
        K.ellipsoid(bm, jaw_at + Vector((0, -HR * 0.03, -HR * 0.3)), (HR * 0.32, HR * 0.08, HR * 0.36), (-0.1, 0, 0))
    lo = K.blob("GEO-bill_low", lower, voxel=0.008, smooth=3, faces=260, material=m["jaw"])
    bmo = bmesh.new()
    K.ellipsoid(bmo, jaw_at + Vector((0, HR * 0.03, -HR * 0.28)), (HR * 0.26, HR * 0.03, HR * 0.28), (-0.1, 0, 0), 12, 5)
    inner = K.obj_from_bm("GEO-bill_inside", bmo, m["mouth"])
    # Nostrils.
    bn = bmesh.new()
    for s in (-1, 1):
        K.ellipsoid(bn, at + Vector((s * HR * 0.1, HR * 0.17, -HR * 0.45)), (0.012, 0.006, 0.02), segs=8, rings=4)
    return bp, jp, [up, K.obj_from_bm("GEO-nostrils", bn, m["jaw"])], [lo, inner]


def blush(m, head_ob, body):
    tree = K.bvh_of(head_ob)
    pv = K.empty("blush", C + Vector((0, -0.1, -0.3)), body)
    bm = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, C, dir_(s * 0.62, -0.2))
        K.disc(bm, p + n * 0.004, n, (0.075, 0.045, 0.012), 12, 5)
    ob = K.obj_from_bm("GEO-blush", bm, m["blush"])
    ob.hide_render = True  # shown by her victory face (FighterFace "blush")
    return pv, [ob]


def wing(m, side, body):
    sh = Vector((side * R * 0.6, R * 1.6, R * 0.1))   # the code model's shoulder pivot
    pivot = K.empty("wing_l" if side < 0 else "wing_r", sh, body)
    root = Vector((side * 0.4, 0.82, 0.02))
    pts = [root, root + Vector((side * 0.08, -0.2, 0.04)), root + Vector((side * 0.1, -0.4, 0.1)),
           root + Vector((side * 0.06, -0.52, 0.18))]

    def build(bm):
        L.flat_chain(bm, pts, [0.16, 0.17, 0.13, 0.06], 0.4, (side, 0, -0.2), step=0.35)
    w = K.blob(f"GEO-wing_{'l' if side < 0 else 'r'}", build, voxel=0.011, smooth=4, faces=420, material=m["wing"])
    # Layered feathers: a row of rounded coverts over the wing, then the long dark primaries.
    tree = K.bvh_of(w)
    bc = bmesh.new()
    for k in range(4):
        o = pts[1] + Vector((0, -0.02 + 0.02 * k, -0.08 + 0.09 * k))
        p, n = K.surface(tree, o, (side, 0, 0))
        L.oriented(bc, p + n * 0.012, (side * 0.1, -1, 0.15), (0.05, 0.08, 0.016), (side, 0, -0.2), 10, 6)
    coverts = L.bm_blob(f"GEO-wing_coverts_{'l' if side < 0 else 'r'}", bc, m["wing"], voxel=0.007, smooth=2,
                        faces=300)
    bt = bmesh.new()
    for k in range(4):
        q = pts[2] + Vector((side * 0.06, -0.04 - 0.045 * k, -0.02 + 0.06 * k))
        L.oriented(bt, q, (side * 0.15, -1, 0.4), (0.045, 0.12 - 0.01 * k, 0.02), (side, 0, -0.2), 10, 6)
    tips = L.bm_blob(f"GEO-wing_tips_{'l' if side < 0 else 'r'}", bt, m["tip"], voxel=0.008, smooth=2, faces=300)
    return pivot, [w, coverts, tips]


def leg(m, side, body):
    hip = Vector((side * R * 0.4, R * 0.7, -R * 0.45))
    pivot = K.empty("leg_l" if side < 0 else "leg_r", hip, body)
    foot = Vector((side * R * 0.4, 0.03, -R * 0.45 - 0.05))

    def build(bm):
        K.chain(bm, [hip + Vector((0, -0.05, 0.05)), foot + Vector((0, 0.03, 0.05))], [0.045, 0.04], step=0.4)
        K.ellipsoid(bm, foot + Vector((0, 0.01, 0.02)), (0.07, 0.035, 0.08))           # the heel pad
        # Three toes fanned forward, a ridge each, with the webbing as a thin fan between.
        for k in (-1, 0, 1):
            tip = foot + Vector((k * 0.09 - side * 0.01, 0.0, -0.17 + abs(k) * 0.035))
            K.chain(bm, [foot + Vector((0, 0.015, 0.0)), tip], [0.03, 0.022], step=0.4, segs=10, rings=6)
            K.sphere(bm, tip, 0.026, 8, 5)
        K.ellipsoid(bm, foot + Vector((0, -0.005, -0.08)), (0.11, 0.012, 0.09))
    return pivot, [K.blob(f"GEO-foot_{'l' if side < 0 else 'r'}", build, voxel=0.007, smooth=2, faces=420,
                          material=m["bill"])]


def tail(m, body):
    at = Vector((0, R * 1.4, R * 0.85))
    pivot = K.empty("wiggle_tail", at, body)

    def build(bm):
        for s in (-2, -1, 0, 1, 2):
            L.oriented(bm, at + Vector((s * 0.05, 0.07 - abs(s) * 0.015, 0.1)), (s * 0.35, 1, 0.9),
                       (0.05, 0.14 - abs(s) * 0.02, 0.025), (0, 1, -1), 10, 6)
        L.oriented(bm, at + Vector((0, 0.16, 0.16)), (0, 1, 0.3), (0.03, 0.08, 0.02), (0, 0, -1), 8, 5)  # the curl
    return pivot, [K.blob("GEO-tail", build, voxel=0.01, smooth=3, faces=360, material=m["wing"])]


def glasses(m, c, hr, spread, up, out, size, aim):
    """Her cat-eye glasses (the code model's, the auntie's mark): a plum frame round
    each of FighterFace's eyes, just in front of it and turned with it to the aim, the
    outer top corners swept up, a bridge over the bill and short arms back into the
    scarf. Still on the head; the eyes blink and look about behind them."""
    bm = bmesh.new()
    s_ = hr * size
    rim = 0.016
    centres = []
    for side in (1, -1):
        n = dir_(spread * side, up)
        p = c + n * hr * out
        en = (aim - p).normalized()
        right = en.cross(Vector((0, 1, 0))).normalized()
        upv = right.cross(en).normalized()
        o = p + en * s_ * 0.62
        pts = []
        steps = 22
        for i in range(steps):
            a = 2 * math.pi * i / steps
            x, y = math.cos(a), math.sin(a)
            outer = max(0.0, x * side) * max(0.0, y)  # the swept-up outer top corner
            rx, ry = s_ * (1.28 + 0.3 * outer), s_ * (1.12 + 0.45 * outer)
            pts.append(o + right * (x * rx) + upv * (y * ry - 0.15 * s_ * max(0.0, -y)))
        for i in range(steps):
            K.tube(bm, pts[i], pts[(i + 1) % steps], rim, rim, sides=6)
        centres.append((o, right, upv, s_))
    (o1, r1, u1, _), (o2, r2, u2, _) = centres
    a, b = o1 + (o2 - o1).normalized() * s_ * 1.28, o2 + (o1 - o2).normalized() * s_ * 1.28
    mid = (a + b) * 0.5 + Vector((0, s_ * 0.18, -s_ * 0.05))
    K.tube(bm, a, mid, rim, rim, sides=6)
    K.tube(bm, mid, b, rim, rim, sides=6)
    for o, right, upv, s in centres:
        side = 1 if (o - c).x > 0 else -1
        e = o + (o - c).normalized() * 0 + Vector((side * s * 1.45, s * 0.25, 0))
        K.tube(bm, e, e + Vector((side * 0.03, 0.0, 0.2)), rim, rim, sides=6)
    return K.obj_from_bm("GEO-glasses", bm, m["glasses"])


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = [t, h]
    on = {}
    sash_parts, sash_pivot, tails = L.sash(m, t, body, 0.42, 0.5, knot_x=-0.2, tail_len=0.2, offset=0.05)
    sc = scarf(m, h, body)
    still += sash_parts + jacket(m, t) + sc
    on[sash_pivot] = [tails]
    bp, jp, bparts, jparts = bill(m, body)
    on[bp] = bparts
    on[jp] = jparts
    blp, blparts = blush(m, h, body)
    on[blp] = blparts
    for side in (-1, 1):
        wp, wparts = wing(m, side, body)
        on[wp] = wparts
        lp, lparts = leg(m, side, body)
        on[lp] = lparts
    tp, tparts = tail(m, body)
    on[tp] = tparts
    # A bigger head (cuter proportions), grown about the neck so it still sits on it.
    g = L.grow([h] + sc + bparts + jparts + blparts, [bp, jp, blp], C + Vector((0, -0.3, 0)), GROW)
    K.empty("socket_wrist_l", (-0.48, 0.4, 0.1), body)  # the wing tips (the handbag hangs on the left)
    K.empty("socket_wrist_r", (0.48, 0.4, 0.1), body)
    L.sockets(body, (0, 0.95, -0.3), g(C + Vector((0, HR * 0.95, 0.05))), {})
    c, hr = g(C), HR * GROW
    tree = K.bvh_of(h)
    spread, up = 0.4, 0.16
    p, _ = K.surface(tree, c, dir_(spread, up))
    out = ((p - c).length + 0.006) / hr
    still.append(glasses(m, c, hr, spread, up, out, 0.225, Vector((0.0, 1.8, -6.0))))
    meshes = L.finish(body, still, on, H)
    top = L.top_of(*[o for o in meshes if o.name == "GEO-scarf"])
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["wing_l", "wing_r", "leg_l", "leg_r"],
        "sockets": ["socket_torso", "socket_head", "socket_wrist_l", "socket_wrist_r"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_tail": {"axis": [0, 1, 0], "amp": 0.3, "speed": 3.0, "kind": "sway"},
        },
        "fur": ["down", "wing", "wing_tip", "scarf", "jacket"],
        "flat": [],
        "extras": {"bill": "bill", "jaw": "jaw", "blush": "blush"},
        "face": {"c": K.r3(c), "hr": round(hr, 4), "spread": spread, "up": up, "size": 0.225, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 1.8, -6.0], "round": 0.88, "glint": 1.4, "tilt": [-0.4, 0.1], "brow_up": 0.2, "brow_w": 0.9,
                 "skin": "down", "brow": "mouth", "iris": "8a5a2a"},
        # No "mouth": her bill is the mouth (FighterFace's "bill" and "jaw"), as on the code model.
    }
    return body, rig


def build_club():
    """A placeholder closed umbrella held by its hooked handle: the furled pink
    canopy along -Z to a metal tip at exactly -REACH."""
    wood = K.mat("umbrella_wood", "6b4a2e", 0.45)
    canopy = K.mat("umbrella_canopy", "d8588a", 0.7)
    trim = K.mat("umbrella_trim", "fbe7ee", 0.7)
    metal = K.mat("umbrella_metal", "c9ccd2", 0.3)
    root = K.empty("Club", (0, 0, 0))
    bw, bc, bt, bm_ = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    K.chain(bw, [(0, 0, -0.15), (0, 0, 0.08), (0, -0.07, 0.17), (0, -0.16, 0.15), (0, -0.2, 0.08)], [0.038, 0.032],
            step=1.2, segs=8, rings=5)
    K.lathe(bm_, -0.15, -0.45, lambda t: 0.02, sides=8, rings=1)
    K.lathe(bc, -0.4, -(REACH - 0.12), lambda t: 0.15 + (0.026 - 0.15) * t, sides=12, rings=8)
    K.lathe(bt, -0.38, -0.43, lambda t: 0.16, sides=12, rings=1)
    K.lathe(bt, -0.75, -0.82, lambda t: 0.122, sides=12, rings=1)
    K.lathe(bm_, -(REACH - 0.12), -REACH, lambda t: 0.022 + (0.006 - 0.022) * t, sides=8, rings=2)
    parts = [K.obj_from_bm("GEO-umbrella_handle", bw, wood), K.obj_from_bm("GEO-umbrella_canopy", bc, canopy),
             K.obj_from_bm("GEO-umbrella_trim", bt, trim), K.obj_from_bm("GEO-umbrella_metal", bm_, metal)]
    for o in parts:
        K.hang(o, root)
    L.grip_socket(root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
