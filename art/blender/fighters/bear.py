"""Captain Salmon, the bear ("I've slapped bigger fish than you."), and a stand-in salmon Club.

The same gruff old fisherman captain as the code model (client.gd _build_bear),
rebuilt cute-but-heroic: a big round head with a long tan muzzle and a big nose,
shaggy cheek tufts, a scar over his left brow, bright alert eyes under heavy
brows, and a confident smirk. The captain's cap (white crown, navy band, black
peak, gold anchor), a grizzly hump, a tan belly, a navy sea-captain's wrap vest
trimmed in rope-gold, a rope over the shoulder holding the wicker creel on his
back (a salmon tail sticking out) and green rubber boots.

The detailers (detail-heavy) add the fine accessories and the real Club on the
attach points torso, head, wrist_l, wrist_r (Body) and grip (Club).
"""

import math

import bmesh
from mathutils import Vector, Euler, Matrix

import tiger_kit as K
import heavy_parts as P
from heavy_parts import R, H, dir_

ANIMAL = "bear"
VARIANTS = ["captain"]

REACH = 2.3
ARM_LEN = 0.38
C = Vector((0.0, 1.66, 0.0))   # head centre
HR = 0.62                      # head radius
MC = Vector((0.0, C.y - 0.2, -0.5))  # muzzle centre
CAP_TILT = -0.12


def materials():
    return {
        "coat": K.mat("fur_coat", "7d4a2a"),
        "tan": K.mat("fur_tan", "dcae74"),
        "pad": K.mat("fur_pad", "4e3226", 0.6),
        "nose": K.mat("nose", "241815", 0.35),
        "claw": K.mat("claw", "efe5cf", 0.5),
        "scar": K.mat("scar", "efcfa2"),
        "navy": K.mat("vest", "24395f", 0.85),
        "navy_fold": K.mat("vest_fold", "1a2b4a", 0.85),
        "trim": K.mat("trim", "dcb45a", 0.55),
        "cap": K.mat("cap", "f5f1e6", 0.7),
        "peak": K.mat("cap_peak", "1b1b22", 0.4),
        "boot": K.mat("boot", "3e6e48", 0.45),
        "boot_dark": K.mat("boot_cuff", "2d5436", 0.5),
        "rope": K.mat("rope", "cdb486", 0.9),
        "wicker": K.mat("wicker", "c39050", 0.85),
        "weave": K.mat("wicker_weave", "8d6334", 0.85),
        "fish": K.mat("salmon_skin", "e8836a", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
    }


# --- Body ----------------------------------------------------------------------------

def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.78, 0.03), (0.73, 0.74, 0.66))      # the round trunk
        K.ellipsoid(bm, (0, 0.7, -0.15), (0.62, 0.52, 0.57))      # a proud belly
        K.ellipsoid(bm, (0, 0.5, 0.05), (0.71, 0.36, 0.63))       # a broad seat
        K.ellipsoid(bm, (0, 1.17, 0.05), (0.68, 0.37, 0.54))      # big shoulders
        K.ellipsoid(bm, (0, 1.3, 0.3), (0.5, 0.3, 0.38))          # the grizzly hump
        K.ellipsoid(bm, (0, 1.38, 0.02), (0.4, 0.2, 0.36))        # neck, under the head
    return K.blob("GEO-torso", build, voxel=0.022, smooth=7, faces=1000, material=m["coat"])


def belly(m):
    """The pale belly and chest, a soft oval standing a little proud of the coat,
    with a shaggy tuft at the top of the vest's V."""
    def build(bm):
        K.ellipsoid(bm, (0, 0.8, -0.3), (0.47, 0.55, 0.45))
        P.tuft_chain(bm, Vector((0, 1.22, -0.52)), (0, 0.55, -1), 0.15, 0.055, 3, 0.5)
    return K.blob("GEO-belly", build, voxel=0.02, smooth=6, faces=500, material=m["tan"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.64, 0.585, 0.6))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.34, -0.2, -0.22)), (0.3, 0.27, 0.28))   # full jowls
            # Shaggy cheek tufts, flaring out and down.
            P.tuft_chain(bm, C + Vector((s * 0.56, -0.24, -0.08)), (s, -0.45, 0.1), 0.17, 0.075, 3, 0.55)
        K.ellipsoid(bm, MC + Vector((0, 0.04, 0.12)), (0.24, 0.17, 0.2))   # the muzzle's root
    return K.blob("GEO-head", build, voxel=0.016, smooth=8, faces=1500, material=m["coat"])


def muzzle(m):
    def build(bm):
        K.ellipsoid(bm, MC, (0.27, 0.19, 0.25))
        K.ellipsoid(bm, MC + Vector((0, -0.12, 0.06)), (0.2, 0.12, 0.18))  # chin
    return K.blob("GEO-muzzle", build, voxel=0.014, smooth=8, faces=520, material=m["tan"])


def nose(m, muz):
    tree = K.bvh_of(muz)
    p, n = K.surface(tree, MC, dir_(0, 0.5))
    bm = bmesh.new()
    K.disc(bm, p + n * 0.035, n, (0.12, 0.075, 0.07), 14, 8)
    K.ellipsoid(bm, p + n * 0.045 + Vector((0, 0.03, 0)), (0.1, 0.04, 0.06), segs=12, rings=6)
    # Its shine.
    return K.obj_from_bm("GEO-nose", bm, m["nose"])


def ears(m):
    bm, bi = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        at = C + Vector((s * 0.5, 0.3, 0.1))
        n = Vector((s * 0.55, 0.3, -1.0)).normalized()
        K.disc(bm, at, n, (0.17, 0.16, 0.1), 14, 8)
        K.disc(bi, at + n * 0.065, n, (0.1, 0.095, 0.04), 10, 6)
    return K.obj_from_bm("GEO-ears", bm, m["coat"]), K.obj_from_bm("GEO-ear_inner", bi, m["tan"])


def scar(m, head_ob):
    """An old scar slanting down his left cheek, with two stitches."""
    tree = K.bvh_of(head_ob)
    bm = bmesh.new()
    pts = []
    for i in range(6):
        u = i / 5
        x, y = -0.67 + 0.15 * u, 0.04 - 0.24 * u
        p, n = K.surface(tree, C, dir_(x, y))
        pts.append(p + n * 0.006)
    for i in range(len(pts) - 1):
        K.tube(bm, pts[i], pts[i + 1], 0.02 - 0.002 * i, 0.018 - 0.002 * i, 6)
    for u in (0.35, 0.7):
        i = u * 5
        a, b = pts[int(i)], pts[min(int(i) + 1, 5)]
        p = a.lerp(b, i - int(i))
        d = (b - a).normalized()
        across = d.cross((p - C).normalized()).normalized()
        K.tube(bm, p - across * 0.04, p + across * 0.04, 0.009, 0.009, 5)
    return K.obj_from_bm("GEO-scar", bm, m["scar"])


def cap(m):
    """The captain's cap, set on at a jaunty forward tilt: navy band, a full white
    crown, a black peak and a gold anchor badge."""
    base = C + Vector((0, 0.47, 0.05))
    rot = Euler((CAP_TILT, 0, 0), "XYZ").to_matrix().to_4x4()
    to_y = Euler((-math.pi / 2, 0, 0), "XYZ").to_matrix().to_4x4()  # lathe's +Z to +Y
    xf = Matrix.Translation(base) @ rot

    bb = bmesh.new()
    K.lathe(bb, 0.0, 0.17, lambda t: 0.5 + 0.02 * t, sides=28, rings=3, caps=False)
    bb.transform(xf @ to_y)
    band = K.obj_from_bm("GEO-cap_band", bb, m["navy"])

    bc = bmesh.new()

    def crown(t):
        # Out from the band, a soft overhang, then a gently domed top.
        if t < 0.55:
            return 0.52 + 0.11 * math.sin(t / 0.55 * math.pi * 0.5)
        u = (t - 0.55) / 0.45
        return 0.63 * math.sqrt(max(0.0, 1 - u * u)) + 0.001

    K.lathe(bc, 0.15, 0.36, crown, sides=28, rings=10, caps=True)
    bc.transform(xf @ to_y)
    crown_ob = K.obj_from_bm("GEO-cap_crown", bc, m["cap"])

    # Braid where the crown meets the band.
    bt = bmesh.new()
    K.lathe(bt, 0.145, 0.175, lambda t: 0.525 + 0.012 * math.sin(math.pi * t), sides=28, rings=2, caps=False)
    bt.transform(xf @ to_y)
    braid = K.obj_from_bm("GEO-cap_braid", bt, m["trim"])

    bp = bmesh.new()
    # The peak: a curved half-disc jutting forward from the band's foot, dipping a little.
    segs, rings = 16, 4
    grid = []
    for i in range(rings + 1):
        rf = i / rings
        row = []
        for j in range(segs + 1):
            a = math.pi * (0.1 + 0.8 * j / segs)
            r_in, r_out = 0.49, 0.49 + 0.27 * math.sin(a) ** 0.7
            rr = r_in + (r_out - r_in) * rf
            row.append(Vector((math.cos(a) * rr, -0.01 - 0.05 * rf * rf, -math.sin(a) * rr)))
        grid.append(row)
    top, bot = [], []
    for row in grid:
        top.append([bp.verts.new(xf @ (v + Vector((0, 0.012, 0)))) for v in row])
        bot.append([bp.verts.new(xf @ (v - Vector((0, 0.012, 0)))) for v in row])
    for i in range(rings):
        for j in range(segs):
            bp.faces.new((top[i][j], top[i][j + 1], top[i + 1][j + 1], top[i + 1][j]))
            bp.faces.new((bot[i][j], bot[i + 1][j], bot[i + 1][j + 1], bot[i][j + 1]))
    for j in range(segs):
        bp.faces.new((top[rings][j], top[rings][j + 1], bot[rings][j + 1], bot[rings][j]))
    for i in range(rings):
        for jj, flip in ((0, False), (segs, True)):
            q = (top[i][jj], bot[i][jj], bot[i + 1][jj], top[i + 1][jj])
            bp.faces.new(q if not flip else tuple(reversed(q)))
    bmesh.ops.recalc_face_normals(bp, faces=bp.faces[:])
    peak = K.obj_from_bm("GEO-cap_peak", bp, m["peak"])

    # The anchor badge on the front of the crown.
    ba = bmesh.new()
    front = xf @ Vector((0, 0.24, -0.575))
    n = (rot @ Vector((0, 0.15, -1, 0))).to_3d().normalized()
    up = (rot @ Vector((0, 1, 0, 0))).to_3d().normalized()
    right = Vector((1, 0, 0))
    K.tube(ba, front + up * 0.085, front - up * 0.075, 0.016, 0.016, 6)          # shank
    K.tube(ba, front + up * 0.045 - right * 0.055, front + up * 0.045 + right * 0.055, 0.013, 0.013, 6)  # stock
    K.sphere(ba, front + up * 0.1, 0.022, 8, 5)
    pts = [front - up * 0.03 - right * 0.07, front - up * 0.075 - right * 0.035, front - up * 0.085,
           front - up * 0.075 + right * 0.035, front - up * 0.03 + right * 0.07]
    for i in range(len(pts) - 1):
        K.tube(ba, pts[i] + n * 0.005, pts[i + 1] + n * 0.005, 0.014, 0.014, 6)
    for s in (-1, 1):
        K.sphere(ba, front - up * 0.03 + right * s * 0.07, 0.02, 8, 5)
    badge = K.obj_from_bm("GEO-cap_badge", ba, m["trim"])
    top_y = (xf @ Vector((0, 0.36, 0))).y
    return [band, crown_ob, braid, peak, badge], top_y


def rope_strap(m, torso_ob):
    """The creel's rope, over his right shoulder and across to the left hip."""
    centre = Vector((0, 0.98, 0.0))
    nrm = Euler((0.1, 0, -0.62), "XYZ").to_matrix() @ Vector((0, 1, 0))
    return P.band_on(torso_ob, "GEO-rope", m["rope"], centre, nrm, 0.04, off=0.065, thick=0.04,
                     keep=lambda p: p.y > 0.55)


def creel(m, body):
    """The wicker creel on his back, strapped on, with a salmon tail poking out of the lid."""
    at = Vector((0, 0.98, 0.84))
    w, hh, d = 0.36, 0.3, 0.19
    tilt = (0.12, 0, 0)
    bb = bmesh.new()
    P.rbox(bb, at, (w, hh, d), 0.3, rot=tilt)
    basket = K.obj_from_bm("GEO-creel", bb, m["wicker"])
    bands = (-0.17, 0.0, 0.17)
    planes = []
    for y in bands:
        planes += [((0, at.y + y - 0.025, 0), (0, 1, 0)), ((0, at.y + y + 0.025, 0), (0, 1, 0))]
    weave = K.shell(basket, "GEO-creel_weave", lambda p: any(abs(p.y - (at.y + y)) < 0.025 for y in bands),
                    m["weave"], 0.004, 0.016, planes)
    bl = bmesh.new()
    P.rbox(bl, at + Vector((0, hh + 0.005, 0.0)), (w + 0.025, 0.045, d + 0.025), 0.35, 16, 8, rot=tilt)
    lid = K.obj_from_bm("GEO-creel_lid", bl, m["weave"])
    bf = bmesh.new()
    # The salmon's tail: its wrist out of the lid and a big forked fin.
    root = at + Vector((0.14, hh + 0.02, -0.02))
    K.tube(bf, root - Vector((0, 0.04, 0)), root + Vector((0.03, 0.17, 0.0)), 0.07, 0.04, 10)
    tip = root + Vector((0.03, 0.18, 0))
    for s in (-1, 1):
        K.ribbon(bf, [tip, tip + Vector((s * 0.08, 0.08, 0)), tip + Vector((s * 0.17, 0.14, 0))], [0.06, 0.1, 0.05],
                 normal_hint=(0, 0, 1), thick=0.025)
    fish = K.obj_from_bm("GEO-creel_fish", bf, m["fish"])
    return [basket, weave, lid, fish]


def boots(m, leg_ob, side):
    """Green rubber boots up to the knee with a turned-down cuff: paints the leg."""
    K.cut(leg_ob, [((0, 0.3, 0), (0, 1, 0))])
    K.paint(leg_ob, lambda p: 1 if p.y < 0.3 else 0, [m["coat"], m["boot"]])
    tag = "l" if side < 0 else "r"
    cuff = P.band_on(leg_ob, f"GEO-boot_cuff_{tag}", m["boot_dark"], (0, 0.3, 0), (0, 1, 0), 0.045, off=0.018,
                     thick=0.03)
    parts = K.split_by_material(leg_ob, prefix=f"GEO-leg_{tag}")
    return parts + [cuff]


def build(variant="captain"):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    muz = muzzle(m)
    still = [h, muz, nose(m, muz), scar(m, h)]
    on = {}
    sash_parts, sash_pivot, sash_tails = P.sash(m, t, body, 0.6, 0.76, knot_x=-0.34)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += P.wrap_vest(m, t, "navy", "trim", 0.78, v_top=1.42, v_half=0.12, v_slope=0.9, tw=0.055)
    still.append(rope_strap(m, t))
    still += creel(m, body)
    still += [t, belly(m)]
    e, ei = ears(m)
    still += [e, ei]
    cap_parts, cap_top = cap(m)
    still += cap_parts
    wrists = {}
    for side in (-1, 1):
        pivot, obs, paw, down = P.arm(m, side, body, ARM_LEN, "coat", "pad", "claw")
        on[pivot] = obs
        wrists[side] = (pivot, paw - down * 0.2)
        hip = Vector((side * R * 0.48, R * 0.6, -R * 0.15))
        foot = Vector((side * 0.36, 0.17, -0.18))
        lp, lobs, _, _ = P.leg(m, side, body, hip, foot, "coat", "pad", toes=3, foot_r=(0.25, 0.18, 0.32),
                               pads=False, toe_size=0.08)
        on[lp] = boots(m, lobs[0], side) + lobs[1:]
    # Attach points for the detailers' parts.
    P.attach("torso", (0, 1.0, 0), body)
    P.attach("head", Vector((0, C.y - 0.5, C.z)) + (C - Vector((0, C.y - 0.5, C.z))) * P.HEAD_K, body)
    for side, (pv, at) in wrists.items():
        P.attach("wrist_l" if side < 0 else "wrist_r", at, pv)
    # More body: a stubby tail, the vest's folds.
    still += P.tail(m, "coat", "GEO-tail", (0, 0.5, 0.6), (0, 0.4, 1), 0.12, 0.1, "coat", 0.1)
    still.append(P.folds(m, t, "navy_fold", "GEO-vest_folds", 1.12, 0.84, (1.75, 2.35, 2.85, -1.75, -2.35, -2.85),
                         off=0.06))
    # A bigger, cuter head: everything on it scaled up about the neck.
    head_parts = [h, muz] + [o for o in still if o.name.startswith(("GEO-nose", "GEO-scar", "GEO-cap"))] + [e, ei]
    hp = Vector((0, C.y - 0.5, C.z))
    P.scale_about(head_parts, hp, P.HEAD_K)
    c2 = hp + (C - hp) * P.HEAD_K
    hr2 = HR * P.HEAD_K
    mc2 = hp + (MC - hp) * P.HEAD_K
    cap_top = hp.y + (cap_top - hp.y) * P.HEAD_K
    meshes = P.finish(body, still, on, H)

    tree = K.bvh_of(h)
    spread, up, size = 0.3, 0.14, 0.158
    p, _ = K.surface(tree, c2, dir_(spread, up))
    out = ((p - c2).length - size * hr2 * 0.22) / hr2  # set into the face, not bulging
    mn = dir_(0, -0.22)
    mp, _ = K.surface(K.bvh_of(muz), mc2, mn)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(cap_top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "wiggles": {"wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"}},
        "fur": [n for n in ("fur_coat", "fur_tan", "fur_pad", "vest", "trim", "cap", "rope", "wicker",
                            "wicker_weave") if n in [x.name for x in K._mats.values()]],
        "flat": [],
        "face": {"c": K.r3(c2), "hr": round(hr2, 4), "spread": spread, "up": up, "size": size, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 2.3, -6.0], "round": 0.88, "glint": 1.4, "tilt": [0.06, 0.06], "brow_up": -0.2,
                 "brow_w": 1.35, "lid": 0.0, "lid_roll": 0.1, "iris": "7a4a22", "lid_mat": "fur_coat",
                 "skin": "fur_coat", "brow": "nose"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(mn), "w": round(0.22 * P.HEAD_K, 4),
                  "lip": "fur_tan", "tongue": "e9747f", "rest": "smile"},
    }
    return body, rig


# --- Club: a stand-in salmon (detail-heavy makes the real one) ------------------------

def build_club():
    """A simple salmon along -Z: its tail fin at the grip (z = 0), its head at -REACH."""
    back = K.mat("salmon_back", "e07b5f", 0.6)
    belly = K.mat("salmon_belly", "f4eee2", 0.6)
    ink = K.mat("salmon_eye", "1e2226", 0.4)
    root = K.empty("Club", (0, 0, 0))
    K.empty("grip", (0, 0, 0), root)

    def prof(t):
        if t < 0.7:
            return 0.045 + 0.155 * math.sin(math.pi * 0.5 * t / 0.7) ** 0.9
        u = (t - 0.7) / 0.3
        return 0.2 * math.sqrt(max(0.0, 1 - u ** 2.2)) + 0.002

    bm = bmesh.new()
    K.lathe(bm, -0.14, -REACH, prof, sides=14, rings=22, caps=True)
    bm.transform(Matrix.Diagonal((0.72, 1.0, 1.0, 1.0)))
    fish = K.obj_from_bm("GEO-salmon", bm, back)
    K.cut(fish, [((0, -0.03, 0), (0, 1, 0))])
    K.paint(fish, lambda p: 1 if p.y < -0.03 else 0, [back, belly])
    parts = K.split_by_material(fish, prefix="GEO-salmon")
    bt = bmesh.new()
    for s in (-1, 1):
        K.ribbon(bt, [(0, 0, -0.2), (0, s * 0.06, -0.08), (0, s * 0.17, 0.05)], [0.05, 0.1, 0.07],
                 normal_hint=(1, 0, 0), thick=0.02)
    K.ribbon(bt, [(0, 0.12, -0.75), (0, 0.2, -0.95), (0, 0.15, -1.15)], [0.12, 0.16, 0.06], normal_hint=(1, 0, 0),
             thick=0.02)
    parts.append(K.obj_from_bm("GEO-salmon_fins", bt, back))
    be = bmesh.new()
    for s in (-1, 1):
        K.sphere(be, (s * 0.11, 0.04, -REACH + 0.16), 0.03, 8, 5)
    parts.append(K.obj_from_bm("GEO-salmon_eyes", be, ink))
    for o in parts:
        K.hang(o, root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
