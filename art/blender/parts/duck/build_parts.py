"""Auntie Yaya ("Did you eat? No? Then why are you fighting?"): outfit details and her umbrella.

The scolding auntie who feeds everyone: a structured red purse with a gold
kiss-lock and an embroidered plum blossom, a steamed bun peeking out of it; her
string of pearls with a jade bi pendant; cat-eye glasses with rhinestone tips on a
gold chain; a cream cook's half-apron below the sash, hemmed in plum, wind-scroll
embroidery on it and chopsticks in the pocket; a jade hairpin with a plum blossom
and a red tassel through her headscarf. Her Club keeps its pink floral
umbrella (her look today), detailed oil-paper style: bamboo hook handle bound in
red thread, the paper furled in pleats with pale blossoms painted on it, and open
(Umbrella Glide) a shallow ribbed canopy with a pale pink rim, painted blossoms,
bamboo ribs and stretchers underneath. Element: wind and paper umbrellas.

    blender -b --python art/blender/parts/duck/build_parts.py -- [--render <dir>]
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
ANIMAL = "duck"
TITLE = "Auntie Yaya"
R, H, REACH = A.R, A.H, A.REACH
BODY_C = Vector((0, R * 1.15, 0))
BODY_RAD = Vector((R * 1.05 * 1.0, R * 1.12, R * 1.05))
HR = R * 0.78
C = Vector((0, R * 2.35 + HR * 0.5, -R * 0.15))   # head centre (client.gd _build_duck)
CAP = C + Vector((0, HR * 0.28, HR * 0.26))         # the headscarf's dome
CAP_RAD = Vector((HR * 1.02 * 1.04, HR * 1.02 * 0.92, HR * 1.02 * 1.02))
TOP = CAP.y + HR * 0.95
WING = {s: Vector((s * R * 0.6, R * 1.6, R * 0.1)) for s in (-1, 1)}
BAG = Vector((-R * 1.15, R * 0.95, -R * 0.05))
CANOPY_Z = -(REACH - 0.3)

PIVOTS = {"wing_l": WING[-1], "wing_r": WING[1]}
CLUB_PIVOTS = {"furled": Vector((0, 0, 0)), "canopy": Vector((0, 0, CANOPY_Z))}

PARTS = {
    "acc_purse": "Her handbag, now a structured red purse with a gold kiss-lock and an embroidered plum blossom, a steamed bun peeking out: she always has food for you.",
    "acc_pearls": "Her string of pearls with a jade bi pendant: a proper auntie, dressed up even to fight.",
    "acc_glasses": "Cat-eye glasses with rhinestone tips on a gold chain, for looking down her bill at you.",
    "acc_apron": "A cream cook's half-apron below the sash, hemmed in plum, wind scrolls stitched on it and chopsticks in the pocket: 'Did you eat?'",
    "acc_hairpin": "A jade hairpin through the headscarf with a plum blossom and a little red tassel: wind-swung and very proper.",
    "prop_rice_bowl": "Select screen only (optional): a blue-banded bowl heaped with rice, chopsticks stuck in, held out to whoever she's scolding.",
}

CLOSEUPS = [
    ("purse, kiss-lock, bun peeking out", (-0.56, 0.47, -0.05), -78, 12, 1.2),
    ("pearls, jade bi, glasses on a chain", (0, 1.05, -0.3), 18, 6, 1.5),
    ("cook's apron, pocket, chopsticks", (0.02, 0.36, -0.4), 15, 10, 1.4),
    ("jade hairpin in the headscarf", (0.12, 1.55, 0.12), 145, 28, 1.2),
    ("rice bowl (select-screen prop)", (-0.5, 0.62, -0.42), -30, 25, 0.9),
]


def materials():
    m = A.shared()
    m.update({
        "purse": A.mat("purse_red", "a23a3a", 0.5),
        "purse_dark": A.mat("purse_dark", "7a2828", 0.55),
        "bun": A.mat("bun", "fbf3e2", 0.7),
        "pearl": A.mat("pearl", "fbf7ef", 0.25),
        "plum": A.mat("plum_pink", "f4a6c0", 0.6),
        "glasses": A.mat("glasses_plum", "6a2a5e", 0.35),
        "apron": A.mat("apron_cream", "f3e9d6", 0.9),
        "scarf": A.mat("scarf_plum", "8e3d86", 0.8),
        "chopstick": A.mat("chopstick_wood", "dcbc8e", 0.7),
        "red": A.mat("cord_red", "d4352c", 0.7),
        "paper": A.mat("umbrella_pink", "d8588a", 0.6),
        "paper_dark": A.mat("umbrella_pink_dark", "a83a66", 0.6),
        "trim": A.mat("umbrella_trim", "fbe7ee", 0.6),
        "bamboo": A.mat("bamboo_tan", "c9a66b", 0.6),
        "node": A.mat("bamboo_node_dark", "6b4a2e", 0.5),
        "porcelain": A.mat("porcelain", "f4f2ea", 0.25),
        "blue": A.mat("porcelain_blue", "3a5fa8", 0.3),
        "rice": A.mat("rice", "fffdf6", 0.8),
        "px_down": A.mat("px_duck_down", "f5d040"),
        "px_wing": A.mat("px_duck_wing", "dc9c22"),
        "px_bill": A.mat("px_duck_bill", "f28c26"),
        "px_scarf": A.mat("px_duck_scarf", "8e3d86"),
        "px_dot": A.mat("px_duck_dot", "f6e6f0"),
        "px_white": A.mat("px_eye_white", "fdfaf2", 0.4),
        "px_ink": A.mat("px_eye_ink", "17130f", 0.4),
        "px_sash": A.mat("px_sash_slot", "3b6fd1"),
    })
    return m


# --- The stand-in of the code model -------------------------------------------------------

def proxy(m):
    out = [K.blob("PX-body", lambda bm: A.ell(bm, BODY_C, BODY_RAD, segs=28, rings=16), voxel=0.02, smooth=2, faces=800,
                  material=m["px_down"])]
    out.append(K.blob("PX-head", lambda bm: A.ell(bm, C, (HR, HR, HR)), voxel=0.016, smooth=2, faces=900, material=m["px_down"]))

    def wings(bm):
        for s in (-1, 1):
            A.ell(bm, (s * R * 0.8, R * 1.2, R * 0.15), (R * 0.22, R * 0.41, R * 0.77), (0.3, 0, 0))
        A.cone(bm, (0, R * 1.45, R * 0.95), (0, R * 1.75, R * 1.6), R * 0.4, 0.02, 10)
    out.append(K.blob("PX-wings", wings, voxel=0.016, smooth=2, faces=900, material=m["px_wing"]))

    def bill(bm):
        beak = C + Vector((0, -HR * 0.32, -HR * 0.62))
        A.ell(bm, beak + Vector((0, HR * 0.04, -HR * 0.43)), (HR * 0.425, HR * 0.11, HR * 0.5), (0.12, 0, 0))
        A.ell(bm, beak + Vector((0, -HR * 0.1, -HR * 0.33)), (HR * 0.31, HR * 0.08, HR * 0.35), (-0.1, 0, 0))
        for s in (-1, 1):
            A.ell(bm, (s * R * 0.4, 0.03, -R * 0.45), (R * 0.33, R * 0.075, R * 0.45))
    out.append(K.blob("PX-bill", bill, voxel=0.012, smooth=2, faces=900, material=m["px_bill"]))

    def scarf(bm):
        A.ell(bm, CAP, CAP_RAD, (0.25, 0, 0), segs=24, rings=12)
        for s in (-1, 1):
            K.chain(bm, [C + Vector((s * HR * 0.92, -HR * 0.1, HR * 0.1)), C + Vector((s * HR * 0.32, -HR * 0.78, -HR * 0.45))],
                    [HR * 0.1, HR * 0.1], step=0.3)
        A.ell(bm, C + Vector((0, -HR * 0.82, -HR * 0.42)), (HR * 0.15,) * 3)
    out.append(K.blob("PX-scarf", scarf, voxel=0.016, smooth=2, faces=1100, material=m["px_scarf"]))
    out += A.eyes(C, HR, 0.4, 0.2, 0.14, m["px_white"], m["px_ink"], 1.0)
    out.append(A.slot_sash(m["px_sash"]))
    return out


# --- Accessories ------------------------------------------------------------------------

def purse(m):
    n = Vector((-1, 0, 0))
    up = (0, 1, 0)
    face = [(-0.13, -0.08), (-0.135, 0.0), (-0.11, 0.09), (0.11, 0.09), (0.135, 0.0), (0.13, -0.08), (0.1, -0.1),
            (-0.1, -0.1)]
    body = A.obj("acc_purse", lambda bm: A.slab(bm, face, BAG + Vector((0.045, 0, 0)), n, up, thick=0.09), m["purse"])
    A.auto_smooth(body, 30)
    flap = [(-0.112, 0.03), (0.112, 0.03), (0.112, 0.092), (-0.112, 0.092)]
    fl = A.obj("acc_purse_flap", lambda bm: A.slab(bm, flap, BAG + Vector((-0.046, 0, 0)), n, up, thick=0.006), m["purse_dark"])
    bloom = A.obj("acc_purse_bloom", lambda bm: A.slab(bm, A.flower_pts(0.042, 5, 15), BAG + Vector((-0.047, -0.03, 0.01)), n, up,
                                                      thick=0.006), m["plum"])
    top = BAG + Vector((0, 0.095, 0))

    def gold(bm):
        A.tube_path(bm, [top + Vector((0, 0, -0.105)), top + Vector((0, 0, 0.105))], 0.011, 4)
        for z in (-0.012, 0.012):
            A.sphere(bm, top + Vector((0, 0.018, z)), 0.014, 6, 4)
        A.torus(bm, top + Vector((0, 0.005, 0)), (1, 0, 0), 0.085, 0.009, segs=10, sides=3, arc=(0.0, math.pi))
        A.slab(bm, A.ring_pts(0.008, 6), BAG + Vector((-0.053, -0.03, 0.01)), n, up, thick=0.004)
    g = A.obj("acc_purse_gold", gold, m["gold"], smooth=True)

    def bun(bm):
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=5, radius=1.0)
        at = top + Vector((0.0, 0.025, 0.05))
        for v in bm.verts:
            x, y, z = v.co.x, v.co.z, v.co.y
            t = max(0.0, y)
            pinch = 1.0 - 0.4 * t ** 3
            v.co = at + Vector((x * 0.06 * pinch, y * 0.045 + 0.012 * t ** 6, z * 0.06 * pinch))
    return [body, fl, bloom, g, A.obj("acc_purse_bun", bun, m["bun"], smooth=True)]


def _body_r(y):
    return BODY_RAD.x * math.sqrt(max(0.0, 1 - ((y - BODY_C.y) / BODY_RAD.y) ** 2))


def pearls(m):
    pb = bmesh.new()
    count = 12
    for i in range(count):
        a = 2 * math.pi * i / count
        y = 0.875 - math.cos(a) * 0.05
        rr = _body_r(y) + 0.022
        A.sphere(pb, (math.sin(a) * rr, y, -math.cos(a) * rr), 0.033, 6, 4)
    pr = A.obj_bm("acc_pearls", pb, m["pearl"], smooth=True)
    y = 0.79
    at = Vector((0, y, -_body_r(y) - 0.03))
    n = Vector((0, 0.35, -1)).normalized()
    bi = A.obj("acc_pearls_bi", lambda bm: A.slab(bm, A.ring_pts(0.042, 12), at, n, thick=0.008, back=0.008), m["jade"])
    hole = A.obj("acc_pearls_bi_hole", lambda bm: A.slab(bm, A.ring_pts(0.014, 8), at, n, thick=0.0095, back=0.0095), m["ink"])
    cap = A.obj("acc_pearls_clasp", lambda bm: A.sphere(bm, at + A.frame(n)[1] * 0.05, 0.016, 6, 4), m["gold"], smooth=True)
    return [pr, bi, hole, cap]


def glasses(m):
    rims, gold, stones = bmesh.new(), bmesh.new(), bmesh.new()
    for s in (-1, 1):
        n = A.dir_(s * 0.4, 0.2)
        at = C + n * HR * 1.08
        A.torus(rims, at, n, HR * 0.175, HR * 0.028, segs=12, sides=3)
        right, u, _ = A.frame(n)
        corner = at + right * (-s) * HR * 0.0 + Vector((s * HR * 0.17, HR * 0.1, 0))
        A.cone(rims, corner - Vector((s * 0.01, 0.006, 0)), corner + Vector((s * HR * 0.13, HR * 0.1, 0.01)), HR * 0.045, 0.0, 4)
        A.sphere(stones, corner + Vector((s * HR * 0.07, HR * 0.055, -0.006)), 0.011, 6, 3)
        A.tube_path(gold, [at + Vector((s * HR * 0.18, -0.01, HR * 0.05)), Vector((s * HR * 0.75, C.y - HR * 0.7, C.z + HR * 0.1)),
                           Vector((s * R * 0.5, 0.88, -R * 0.2))], 0.0055, 3)
    A.tube_path(rims, [A.on_sphere(C, HR * 1.1, -0.1, 0.22), A.on_sphere(C, HR * 1.13, 0, 0.24), A.on_sphere(C, HR * 1.1, 0.1, 0.22)],
                0.009, 4)
    return [A.obj_bm("acc_glasses", rims, m["glasses"], smooth=True), A.obj_bm("acc_glasses_chain", gold, m["gold"], smooth=True),
            A.obj_bm("acc_glasses_stones", stones, m["silver"], smooth=True)]


APRON_A = 0.95  # half the apron's width, radians round the front
APRON_Y = (0.17, 0.215, 0.535)


def apron(m, body):
    def ang(p):
        return math.atan2(p.x, -p.z)
    planes = [((0, y, 0), (0, 1, 0)) for y in APRON_Y]
    planes += [((0, 0, 0), (math.cos(a), 0, math.sin(a))) for a in (APRON_A, -APRON_A)]
    front = lambda p: abs(ang(p)) < APRON_A and p.z < 0
    cloth = K.shell(body, "acc_apron", lambda p: front(p) and APRON_Y[1] < p.y < APRON_Y[2], m["apron"], 0.016, 0.02, planes)
    hem = K.shell(body, "acc_apron_hem", lambda p: front(p) and APRON_Y[0] < p.y < APRON_Y[1], m["scarf"], 0.02, 0.022, planes)
    tree = K.bvh_of(body)

    def on(x, y, out=0.04):
        p, nn = K.surface(tree, Vector((x * 0.0, y, 0)), (math.sin(x), 0, -math.cos(x)))
        return p + nn * out, nn

    pk, pn = on(0.38, 0.33, 0.042)
    pocket = A.obj("acc_apron_pocket", lambda bm: A.slab(bm, [(-0.075, -0.07), (0.075, -0.07), (0.08, 0.05), (-0.08, 0.05)], pk, pn,
                                                        thick=0.012), m["apron"])

    def plum(bm):  # the pocket's trim and two wind scrolls stitched on the other side
        A.slab(bm, [(-0.082, 0.04), (0.082, 0.04), (0.082, 0.056), (-0.082, 0.056)], pk, pn, thick=0.016)
        for cx, cy in ((-0.4, 0.37), (-0.15, 0.28)):
            pts = []
            for i in range(12):
                t = i / 11
                ang = 1.2 + t * 6.0
                rr = 0.055 * (1 - t * 0.8)
                pts.append(on(cx + 0.25 * t + rr * math.cos(ang) * 1.4, cy + rr * math.sin(ang), 0.044)[0])
            A.tube_path(bm, pts, 0.008, 3)
    sticks = A.obj("acc_apron_chopsticks", lambda bm: [K.tube(bm, pk + pn * 0.008 + Vector((dx, -0.03, 0)),
                                                               pk + pn * 0.02 + Vector((dx + 0.03 + dx, 0.13, 0.0)), 0.007, 0.005, 5)
                                                       for dx in (-0.012, 0.012)], m["chopstick"])
    return [cloth, hem, pocket, A.obj("acc_apron_trim", plum, m["scarf"], smooth=True), sticks]


def hairpin(m):
    rot = A.godot_euler((0.25, 0, 0)).to_3x3()
    d = Vector((0.45, 0.62, 0.65)).normalized()
    local = Vector((d.x * CAP_RAD.x, d.y * CAP_RAD.y, d.z * CAP_RAD.z))
    p = CAP + rot @ local
    t = Vector((0.85, 0.45, -0.3)).normalized()
    a, b = p - t * 0.14, p + t * 0.16
    pin = A.obj("acc_hairpin", lambda bm: A.rev(bm, a, b, lambda s: 0.011 - 0.006 * (1 - s) ** 3, sides=6, rings=2), m["jade"],
                smooth=True)
    head = b + t * 0.01
    bloom = A.obj("acc_hairpin_bloom", lambda bm: A.slab(bm, A.flower_pts(0.04, 5, 15), head, t, (0, 1, 0), thick=0.007,
                                                        back=0.004), m["plum"])
    kn, fr = bmesh.new(), bmesh.new()
    A.sphere(kn, head + t * 0.01, 0.014, 6, 4)
    A.tube_path(kn, [head, head + Vector((0, -0.05, 0.005))], 0.004, 3)
    A.tassel(kn, fr, head + Vector((0, -0.065, 0.005)), 0.07, 0.014)
    return [pin, bloom, A.obj_bm("acc_hairpin_knot", kn, m["gold"], smooth=True), A.obj_bm("acc_hairpin_tassel", fr, m["red"], smooth=True)]


def rice_bowl(m):
    at = Vector((-0.5, 0.58, -0.42))
    bowl = A.obj("prop_rice_bowl", lambda bm: A.rev(bm, at, at + Vector((0, 0.1, 0)),
                                                   lambda t: 0.04 + 0.075 * math.sin(t * math.pi / 2) ** 0.7, sides=12, rings=4,
                                                   up=(0, 0, -1)), m["porcelain"], smooth=True)
    band = A.obj("prop_rice_bowl_band", lambda bm: A.torus(bm, at + Vector((0, 0.085, 0)), (0, 1, 0), 0.111, 0.007, 12, 3),
                 m["blue"], smooth=True)
    rice = A.obj("prop_rice_bowl_rice", lambda bm: A.sphere(bm, at + Vector((0, 0.1, 0)), 0.105, 10, 5, (1, 0.55, 1)),
                 m["rice"], smooth=True)
    sticks = A.obj("prop_rice_bowl_chopsticks", lambda bm: [K.tube(bm, at + Vector((dx, 0.11, 0.02)),
                                                                   at + Vector((dx * 3 + 0.05, 0.3, 0.09)), 0.006, 0.004, 5)
                                                            for dx in (-0.015, 0.015)], m["chopstick"])
    return [bowl, band, rice, sticks]


def accessories(m, ctx):
    body = ctx["proxy"][0]
    return [
        ("acc_purse", "wing_l", purse(m)),
        ("acc_pearls", "Body", pearls(m)),
        ("acc_glasses", "Body", glasses(m)),
        ("acc_apron", "Body", apron(m, body)),
        ("acc_hairpin", "Body", hairpin(m)),
        ("prop_rice_bowl", "wing_l", rice_bowl(m)),
    ]


# --- The Club: her pink floral umbrella, oil-paper style, furled and open ------------------------------------------

def furled_prof(t):
    if t < 0.12:
        return 0.06 + 0.09 * (t / 0.12) ** 0.6
    return 0.15 - 0.122 * ((t - 0.12) / 0.88) ** 1.2


FZ0, FZ1 = -0.4, -(REACH - 0.12)


def club(m, ctx):
    base = []
    # The hooked bamboo handle, bound in red thread, with a plum silk tassel.
    hook = [Vector((0, 0, -0.16)), Vector((0, 0, 0.08)), Vector((0, -0.07, 0.17)), Vector((0, -0.16, 0.15)), Vector((0, -0.2, 0.08))]

    def handle(bm):
        for i in range(len(hook) - 1):
            ra, rb = 0.038 - 0.0015 * i, 0.038 - 0.0015 * (i + 1)
            A.rev(bm, hook[i], hook[i + 1], lambda t, ra=ra, rb=rb: ra + (rb - ra) * t, sides=8, rings=1, caps=False)
            A.sphere(bm, hook[i + 1], rb, 8, 5)
        A.sphere(bm, hook[0], 0.038, 8, 5)
    base.append(A.obj("club_handle", handle, m["bamboo"], smooth=True))
    base.append(A.obj("club_handle_nodes", lambda bm: [A.torus(bm, (0, 0, z), (0, 0, 1), 0.039, 0.007, 8, 3) for z in (0.075, -0.15)],
                      m["node"], smooth=True))
    base.append(A.obj("club_handle_thread", lambda bm: [A.torus(bm, (0, 0, z), (0, 0.15 * (1 if k % 2 else -1), 1), 0.04, 0.006, 8, 3)
                                                        for k, z in enumerate((0.03, 0.0, -0.03, -0.06, -0.09))], m["red"],
                      smooth=True))
    kn, fr = bmesh.new(), bmesh.new()
    A.tube_path(kn, [hook[-1], hook[-1] + Vector((0, -0.04, 0))], 0.005, 3)
    A.tassel(kn, fr, hook[-1] + Vector((0, -0.055, 0)), 0.09, 0.018)
    base.append(A.obj_bm("club_tassel_knot", kn, m["scarf"], smooth=True))
    base.append(A.obj_bm("club_tassel", fr, m["scarf"], smooth=True))
    # The bamboo shaft (inside the furled paper), and the gold-capped crown at the tip.
    base.append(A.obj("club_shaft", lambda bm: A.rev(bm, (0, 0, -0.15), (0, 0, -1.5), lambda t: 0.018, sides=6, rings=1),
                      m["bamboo"], smooth=True))
    base.append(A.obj("club_tip", lambda bm: A.rev(bm, (0, 0, -1.47), (0, 0, -REACH), lambda t: 0.028 - 0.02 * t ** 1.5, sides=8,
                                                   rings=3), m["gold"], smooth=True))

    furled = []
    furled.append(A.obj("furled_paper", lambda bm: A.rev(bm, (0, 0, FZ0), (0, 0, FZ1), furled_prof, sides=32, rings=6,
                                                       bump=lambda t, a: 0.86 + 0.14 * math.cos(16 * a), up=(0, 1, 0)),
                        m["paper"]))

    def blossoms(bm):
        for zt, a in ((0.2, 0.3), (0.32, 2.4), (0.45, 4.2), (0.58, 1.3), (0.7, 3.3), (0.82, 5.3)):
            r = furled_prof(zt) * 0.99
            z = FZ0 + (FZ1 - FZ0) * zt
            nrm = Vector((math.cos(a), math.sin(a), 0))
            A.slab(bm, A.flower_pts(0.032 * (1.2 - zt * 0.5), 5, 10), nrm * r + Vector((0, 0, z)), nrm, (0, 0, -1), thick=0.006)
    furled.append(A.obj("furled_blossoms", blossoms, m["trim"]))
    furled.append(A.obj("furled_runner", lambda bm: (A.rev(bm, (0, 0, -0.36), (0, 0, -0.42), lambda t: 0.065, sides=10, rings=1),),
                        m["bamboo"], smooth=True))
    furled.append(A.obj("furled_runner_thread", lambda bm: A.torus(bm, (0, 0, -0.39), (0, 0, 1), 0.067, 0.008, 10, 3), m["red"],
                        smooth=True))
    furled.append(A.obj("furled_strap", lambda bm: A.rev(bm, (0, 0, -0.75), (0, 0, -0.82), lambda t: furled_prof(0.33) + 0.008,
                                                       sides=12, rings=1, caps=False), m["scarf"]))
    furled.append(A.obj("furled_button", lambda bm: A.sphere(bm, (0, furled_prof(0.33) + 0.014, -0.785), 0.022, 6, 4), m["gold"],
                        smooth=True))
    return [(None, base), ("furled", furled), ("canopy", canopy(m))]


# The open canopy (rig "canopy", hidden until Umbrella Glide opens it): rim at the
# code model's (z = CANOPY_Z + 0.25, radius 0.85), its crown 0.47 beyond.
RIM_Z = CANOPY_Z + 0.25
APEX_Z = CANOPY_Z - 0.2175
RIM_R = 0.85


def canopy_point(s, a, sag=True):
    """s: 0 at the crown to 1 at the rim; a: angle round the shaft (ribs at multiples of pi/8)."""
    r = RIM_R * s
    z = APEX_Z + (RIM_Z - APEX_Z) * s ** 1.5
    if sag:
        between = 1 - abs(math.cos(8 * a))  # 0 on a rib, 1 midway
        r *= 1 - 0.035 * between * s
        z += 0.025 * between * s * s
    return Vector((math.cos(a) * r, math.sin(a) * r, z))


def canopy_normal(s, a):
    e = 1e-3
    p = canopy_point(s, a, False)
    ds = canopy_point(min(1, s + e), a, False) - p
    da = canopy_point(s, a + e, False) - p
    n = da.cross(ds).normalized()
    return n if n.z < 0 else -n  # outward = toward the crown side (-Z)


def canopy(m):
    sides, rings = 32, 4
    bm = bmesh.new()
    rows = []
    for i in range(rings + 1):
        s = 0.06 + 0.94 * i / rings
        rows.append([bm.verts.new(canopy_point(s, 2 * math.pi * k / sides)) for k in range(sides)])
    for i in range(rings):
        for k in range(sides):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % sides], rows[i + 1][(k + 1) % sides], rows[i + 1][k]))
    bm.faces.new(list(rows[0]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.012)
    paper = K.obj_from_bm("canopy_paper", bm, m["paper"])
    paper.data.shade_flat()
    # A pale frilled rim band (the code model's trim colour): paint the faces past 84% of the radius.
    K.paint(paper, lambda p: 1 if math.hypot(p.x, p.y) > RIM_R * 0.84 else 0, [m["paper"], m["trim"]])
    parts = K.split_by_material(paper, prefix="canopy_paper")
    for o in parts:
        o.name = "canopy_paper" if o.data.materials[0] == m["paper"] else "canopy_rim"

    def ribs(bm):  # the ribs pressed through the paper on top
        for k in range(16):
            a = 2 * math.pi * k / 16
            pts = [canopy_point(s, a) + canopy_normal(s, a) * 0.01 for s in (0.08, 0.4, 0.72, 0.99)]
            A.tube_path(bm, pts, 0.0065, 3)
    parts.append(A.obj("canopy_ribs", ribs, m["paper_dark"], smooth=True))

    def blossoms(bm):
        for k in range(6):
            a = 2 * math.pi * (k + 0.5) / 6
            for s, size in ((0.6, 0.085),):
                aa = a
                A.slab(bm, A.flower_pts(size, 5, 10), canopy_point(s, aa) + canopy_normal(s, aa) * 0.012, canopy_normal(s, aa),
                       (math.cos(aa), math.sin(aa), 0), thick=0.004)
    parts.append(A.obj("canopy_blossoms", blossoms, m["trim"]))

    def bamboo(bm):  # underneath: the runner pushed up the shaft, and the stretchers to every other rib
        run = Vector((0, 0, RIM_Z + 0.22))
        A.rev(bm, run + Vector((0, 0, 0.03)), run - Vector((0, 0, 0.03)), lambda t: 0.04, sides=8, rings=1)
        for k in range(8):
            a = 2 * math.pi * k / 8
            tip = canopy_point(0.55, a) - canopy_normal(0.55, a) * 0.012
            K.tube(bm, run + Vector((math.cos(a), math.sin(a), 0)) * 0.035, tip, 0.008, 0.007, 4)
        A.rev(bm, (0, 0, APEX_Z - 0.03), (0, 0, APEX_Z + 0.04), lambda t: 0.05 - 0.02 * t, sides=10, rings=1)
    parts.append(A.obj("canopy_bamboo", bamboo, m["bamboo"], smooth=True))
    parts.append(A.obj("canopy_crown", lambda bm: A.torus(bm, (0, 0, APEX_Z - 0.01), (0, 0, 1), 0.05, 0.01, 10, 3), m["red"],
                       smooth=True))
    return parts


CLUB_GRIP_VIEW = (0, -0.05, 0.02)
CLUB_FAR_VIEW = (0, 0.0, -1.2)
HELD = ((R * 1.05, R * 1.3, -R * 0.35), A.aim((-0.08, -0.12, -1.0), (0, 1, 0)))
GLIDE = ((R * 0.6, R * 2.0, -R * 0.1), A.aim((-0.1, 1.0, 0.05), (0, 0, -1)))

MANIFEST_NOTES = {
    "canopy": "The open canopy hangs on the club pivot 'canopy' (z = -(reach - 0.3)), hidden until Umbrella Glide shows it, as today.",
    "furled": "The furled paper hangs on a new club pivot 'furled' at the grip. FOLLOW-UP (animation): hide 'furled' while 'canopy' "
              "is shown, or the folded paper shows under the open canopy.",
    "colour": "The umbrella stays today's pink (d8588a) with the pale trim (fbe7ee) on the rim and blossoms.",
    "glasses": "The cat-eye glasses and their chain sit where the code model's are (the head isn't rebuilt here).",
    "club": "Grip (origin) on the red-thread binding below the hook; the gold crown tip ends at exactly -reach.",
}


if __name__ == "__main__":
    import sys as _s
    A.run(_s.modules[__name__])
