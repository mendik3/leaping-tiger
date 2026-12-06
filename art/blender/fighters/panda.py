"""Master Bao, the panda ("Fight first. Snack after. Snack during."), and his bamboo Club.

The same Master Bao as the code model (client.gd _build_panda): a heavy, round
dumpling-loving monk, belly out and proud above a low sumo-style belt, the black
yoke over his shoulders, drooping eye patches, a steamed bun in his left paw.
Here he is sculpted: one soft body, a chubby-cheeked head with a muzzle and a
curl of fur, mitt paws and feet with pink pads.

Variants:
  classic  the saffron robe slung over a shoulder and the mala of beads (his look today)
  gi       a sleeveless navy kung-fu vest with gold trim and frog buttons, cloth
           forearm wraps and a headband with tails that flutter

All positions are in Godot space (see tiger_kit). The numbers that the code model
and the animation share (radius, height, pivots) come from Rules: heavy radius 0.7,
height 1.4 + r * 1.2, reach 2.3.
"""

import math
from mathutils import Vector, Euler

import tiger_kit as K

ANIMAL = "panda"
VARIANTS = ["classic", "gi"]

R = 0.7
H = 1.4 + R * 1.2          # 2.24
REACH = 2.3
C = Vector((0.0, 1.75, 0.0))  # head centre (above the code model's 1.63: a big, cute head)
HR = 0.72                  # head radius (the code model's is r * 0.86 = 0.602): cute, head-heavy
S = HR / 0.665             # scale of the head's parts against round 1
ARM = 0.54                 # shoulder pivot to paw centre (round 1: 0.62)
MC = C + Vector((0.0, -0.17, -0.5)) * S  # the muzzle's centre

WHITE = "fdf9f0"
BLACK = "2b2a30"


def dir_(x, y):
    return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))


def arm_frame(side):
    """The code model's arm (client.gd _arms, length 0.36): its shoulder pivot and
    the unit vector down the arm."""
    length = 0.36
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def materials(variant):
    m = {
        "white": K.mat("fur_white", WHITE),
        "black": K.mat("fur_black", BLACK, 0.8),
        "pad": K.mat("fur_pad", "ee8f8f", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "bun": K.mat("bun", "fbf3e2", 0.7),
        "claw": K.mat("claw", "e9dfcc", 0.5),
    }
    if variant == "classic":
        m["robe"] = K.mat("robe", "e58a2a", 0.85)
        m["hem"] = K.mat("robe_hem", "b8611a", 0.85)
        m["bead"] = K.mat("bead", "7a4220", 0.5)
        m["jade"] = K.mat("jade", "3f9a6c", 0.4)
        m["wrap"] = K.mat("wrap", "efe6d2", 0.9)
    else:
        m["vest"] = K.mat("vest", "2c3e63", 0.85)
        m["trim"] = K.mat("trim", "d6a548", 0.55)
        m["wrap"] = K.mat("wrap", "efe6d2", 0.9)
    return m


# --- Body -------------------------------------------------------------------------

def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.74, 0.03), (0.72, 0.72, 0.66))       # the round trunk
        K.ellipsoid(bm, (0, 0.64, -0.2), (0.64, 0.57, 0.6))        # the plump, proud belly
        K.ellipsoid(bm, (0, 0.4, 0.05), (0.71, 0.36, 0.64))        # a broad seat
        K.ellipsoid(bm, (0, 1.17, 0.03), (0.6, 0.36, 0.52))        # shoulders
        K.ellipsoid(bm, (0, 1.36, 0.02), (0.38, 0.2, 0.36))        # neck, under the head
    return K.blob("GEO-torso", build, voxel=0.022, smooth=8, faces=1250, material=m["white"])


def yoke_region(p):
    """The black yoke: over the shoulders, low behind and higher in front so the
    white chest and belly show."""
    return 1 if p.y > 0.9 - 0.22 * p.z else 0


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (HR * 1.06, HR * 0.97, HR))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.37, -0.23, -0.3)) * S, (0.36 * S, 0.31 * S, 0.3 * S))    # full, round cheeks
            # Soft tufts of fur at the jowls.
            for k, (dy, dz) in enumerate(((-0.3, -0.16), (-0.39, -0.02))):
                base = C + Vector((s * 0.6, dy, dz)) * S
                K.chain(bm, [base, base + Vector((s * 0.12, -0.05 - 0.02 * k, 0.0))], [0.08, 0.025], step=0.3, segs=10,
                        rings=6)
        K.ellipsoid(bm, MC, (0.29 * S, 0.21 * S, 0.24 * S))                                         # a round muzzle
        K.ellipsoid(bm, MC + Vector((0, -0.09, 0.07)) * S, (0.22 * S, 0.12 * S, 0.17 * S))             # chin
        # A crisp three-flick tuft on the crown (reads in the top-down camera's silhouette).
        top = C + Vector((0, HR * 0.97 - 0.04, 0))
        for k, (dx, dz, ln) in enumerate(((0.0, -0.02, 1.0), (-0.07, 0.03, 0.75), (0.07, 0.04, 0.7))):
            b0 = top + Vector((dx, 0, dz))
            d = Vector((dx * 1.6, 1.0, -0.55 + dz * 2)).normalized()
            K.chain(bm, [b0, b0 + d * 0.09 * ln, b0 + d * 0.15 * ln + Vector((0, -0.02, -0.05 * ln))],
                    [0.05, 0.028, 0.012], step=0.25, segs=10, rings=6)
    return K.blob("GEO-head", build, voxel=0.016, smooth=10, faces=1800, material=m["white"])


def patches(m, head_ob):
    """Classic panda eye patches: teardrops round at the eye, tapering up and outward
    (bright and perky, not droopy), following the face's curve, puffed a little."""
    import bmesh
    tree = K.bvh_of(head_ob)
    bm = bmesh.new()
    rings, segs = 4, 20
    for side in (-1, 1):
        n0 = dir_(side * 0.355, 0.055).normalized()
        right = n0.cross(Vector((0, 1, 0))).normalized()
        up = right.cross(n0).normalized()
        tilt = 0.62
        tip = (up * math.cos(tilt) + right * side * math.sin(tilt)).normalized()
        across = tip.cross(n0).normalized()
        grid = []
        for i in range(rings + 1):
            rf = i / rings
            row = []
            for j in range(segs if i else 1):
                a = 2 * math.pi * j / segs
                ca, sa = math.cos(a), math.sin(a)
                rad = (0.15 + 0.12 * max(0.0, ca) ** 2.2) * HR / 0.602
                off = (tip * ca + across * sa * 0.98) * rad * rf
                d = (n0 * HR + off).normalized()
                p, nrm = K.surface(tree, C, d)
                row.append(bm.verts.new(p + nrm * (0.005 + 0.011 * (1 - rf * rf))))
            grid.append(row)
        for j in range(segs):
            bm.faces.new((grid[0][0], grid[1][j], grid[1][(j + 1) % segs]))
        for i in range(1, rings):
            for j in range(segs):
                a, b = grid[i][j], grid[i][(j + 1) % segs]
                c, d = grid[i + 1][(j + 1) % segs], grid[i + 1][j]
                bm.faces.new((a, d, c, b))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.normal.dot(f.calc_center_median() - C) < 0:
            f.normal_flip()
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.006)
    return K.obj_from_bm("GEO-eye_patches", bm, m["black"])


def ears(m):
    import bmesh
    bm, bi = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        at = C + Vector((s * 0.53, 0.47, 0.1)) * S   # small and round, on the sides of the crown
        n = Vector((s * 0.5, 0.3, -1.0)).normalized()
        K.disc(bm, at, n, (0.165 * S, 0.158 * S, 0.1 * S), 14, 8)
        K.disc(bi, at + n * (0.068 * S + 0.012), n, (0.1 * S, 0.095 * S, 0.035), 10, 6)
        K.disc(bm, at + Vector((s * 0.09, 0.13, 0.0)) * S, n, (0.05, 0.035, 0.03), 8, 5)   # a tuft on the rim
    return K.obj_from_bm("GEO-ears", bm, m["black"]), K.obj_from_bm("GEO-ear_inner", bi, m["pad"])


def face_bits(m, head_ob):
    """The nose and the pink cheeks."""
    import bmesh
    tree = K.bvh_of(head_ob)
    mc = MC
    p, n = K.surface(tree, mc, dir_(0, 0.42))
    bm = bmesh.new()
    K.disc(bm, p + n * 0.03, n, (0.095, 0.06, 0.055), 12, 8)
    K.ellipsoid(bm, p + n * 0.035 + Vector((0, 0.022, 0)), (0.08, 0.035, 0.05), segs=12, rings=6)  # a flatter top, like a bean
    nose = K.obj_from_bm("GEO-nose", bm, m["black"])
    bc = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, C, dir_(s * 0.62, -0.24))
        K.disc(bc, p + n * 0.002, n, (0.075, 0.05, 0.012), 12, 5)
    return nose, K.obj_from_bm("GEO-cheeks", bc, m["pad"])


def arm(m, side, body):
    pivot_at, down = arm_frame(side)
    pivot = K.empty("arm_l" if side < 0 else "arm_r", pivot_at, body)
    q = pivot_at + down * ARM  # the paw: short, chubby arms
    fwd = Vector((0, 0, -1))

    def build(bm):
        elbow = pivot_at + down * ARM * 0.52 + fwd * 0.03
        K.chain(bm, [pivot_at + down * 0.02, elbow, q], [0.22, 0.205, 0.21], step=0.3)
        # A soft tuft at the back of the elbow.
        out = Vector((side, 0, 0))
        K.chain(bm, [elbow + Vector((0, 0, 0.12)), elbow + Vector((0, -0.08, 0.24)) + out * 0.04], [0.07, 0.022],
                step=0.3, segs=10, rings=6)
        K.ellipsoid(bm, q + down * 0.02, (0.215, 0.205, 0.225))
        # Mitt knuckles round the front of the paw.
        for k in (-1, 0, 1):
            K.sphere(bm, q + down * 0.12 + fwd * 0.1 + Vector((k * 0.07, 0, 0)), 0.075, 12, 8)
    ob = K.blob(f"GEO-arm_{'l' if side < 0 else 'r'}", build, voxel=0.016, smooth=5, faces=560, material=m["black"])
    # Pink pads on the palm and the fingertips (the palm faces in and a little back).
    import bmesh
    tree = K.bvh_of(ob)
    bm = bmesh.new()
    palm_dir = Vector((-side * 0.75, -0.35, 0.2)).normalized()
    p, n = K.surface(tree, q, palm_dir)
    K.disc(bm, p + n * 0.004, n, (0.085, 0.07, 0.022))
    for k in (-1, 0, 1):
        d = (down * 0.9 + fwd * 0.55 + Vector((k * 0.32, 0, 0)) + Vector((-side * 0.3, 0, 0))).normalized()
        p, n = K.surface(tree, q + Vector((k * 0.05, 0, 0)), d)
        K.disc(bm, p + n * 0.003, n, (0.036, 0.03, 0.014), 10, 6)
    pads = K.obj_from_bm(f"GEO-paw_pads_{'l' if side < 0 else 'r'}", bm, m["pad"])
    return pivot, ob, pads, q


def leg(m, side, body):
    hip = Vector((side * R * 0.5, R * 0.6, -R * 0.18))
    pivot = K.empty("leg_l" if side < 0 else "leg_r", hip, body)
    foot, toe_dir = foot_frame(side)
    yaw = -side * 0.25

    def build(bm):
        K.chain(bm, [hip + Vector((0, 0.05, 0.03)), foot + Vector((0, 0.1, 0.06))], [0.25, 0.23], step=0.3)
        K.ellipsoid(bm, foot, (0.25, 0.19, 0.31), (0, yaw, 0))
        side_dir = Vector((toe_dir.z * -1, 0, toe_dir.x))
        # A fur tuft flicking back off the ankle.
        ank = foot + Vector((side * 0.06, 0.16, 0.18))
        K.chain(bm, [ank, ank + Vector((side * 0.06, -0.02, 0.1)), ank + Vector((side * 0.1, -0.08, 0.14))],
                [0.07, 0.035, 0.012], step=0.3, segs=10, rings=6)
        for k in (-1, 0, 1):
            K.sphere(bm, foot + toe_dir * 0.25 + side_dir * (k * 0.1) + Vector((0, -0.04, 0)), 0.09, 12, 8)
    ob = K.blob(f"GEO-leg_{'l' if side < 0 else 'r'}", build, voxel=0.016, smooth=5, faces=480, material=m["black"])
    # Sole pads: a big one and three toe beans, seen when he flops onto his back.
    import bmesh
    tree = K.bvh_of(ob)
    bm = bmesh.new()
    p, n = K.surface(tree, foot - toe_dir * 0.02, Vector((0, -1, 0.25)))
    K.disc(bm, p + n * 0.003, n, (0.12, 0.13, 0.02), 12, 6)
    side_dir = Vector((-toe_dir.z, 0, toe_dir.x))
    for k in (-1, 0, 1):
        d = (toe_dir * 0.75 + Vector((0, -0.7, 0)) + side_dir * k * 0.28).normalized()
        p, n = K.surface(tree, foot + toe_dir * 0.18 + side_dir * k * 0.09, d)
        K.disc(bm, p + n * 0.003, n, (0.045, 0.04, 0.015), 10, 6)
    pads = K.obj_from_bm(f"GEO-sole_pads_{'l' if side < 0 else 'r'}", bm, m["pad"])
    return pivot, ob, pads


def foot_frame(side):
    """The leg's foot centre and the direction its toes point (as leg() builds them)."""
    yaw = -side * 0.25
    return Vector((side * 0.38, 0.19, -0.2)), Vector((-math.sin(yaw), 0, -math.cos(yaw)))


def details(m, torso_ob, variant):
    """The small things that make him read at a glance: a fluffy tail, fur flicks along
    the black yoke's edge and a white chest fluff, little claws on paws and toes, and
    (classic) fold ridges in the robe. Returns (on the Body, {pivot name: [meshes]})."""
    import bmesh
    tree = K.bvh_of(torso_ob)
    still, on = [], {}
    # The tail: a round white puff with three flicks, low on his back.
    p, n = K.surface(tree, Vector((0, 0.52, 0)), Vector((0, 0.15, 1)))

    def tail(bm):
        c = p + n * 0.06
        K.ellipsoid(bm, c, (0.15, 0.13, 0.12))
        for dx, dy in ((0, 0.08), (-0.08, 0.02), (0.08, 0.03)):
            K.chain(bm, [c + Vector((dx * 0.6, dy * 0.6, 0.06)), c + Vector((dx * 1.4, dy * 1.5 + 0.03, 0.15))],
                    [0.06, 0.012], step=0.3, segs=10, rings=6)
    still.append(K.blob("GEO-tail", tail, voxel=0.014, smooth=4, faces=300, material=m["white"]))
    # Black fur flicks hanging over the yoke's front edge; a white fluff at the throat pointing up.
    bk, bw = bmesh.new(), bmesh.new()
    for x in (-0.46, -0.36, -0.25, -0.14, 0.14, 0.25, 0.36, 0.46):
        z0 = -0.6
        y0 = 0.9 - 0.22 * z0 + 0.01
        q, qn = K.surface(tree, Vector((x * 0.6, y0, 0)), Vector((x, 0, -0.62)))
        down = (Vector((0, -1, 0)) - qn * qn.dot(Vector((0, -1, 0)))).normalized()
        # A soft scallop half sunk in the fur, so the edge reads as fur, not a cut line.
        K.ellipsoid(bk, q + down * 0.03 - qn * 0.012, (0.05, 0.05, 0.03), segs=10, rings=6)
    bw.free()
    still.append(K.obj_from_bm("GEO-yoke_flicks", bk, m["black"]))
    # Claws: tiny cream points on each knuckle and toe.
    fwd = Vector((0, 0, -1))
    for side in (-1, 1):
        pivot_at, down = arm_frame(side)
        q = pivot_at + down * ARM
        bc = bmesh.new()
        for k in (-1, 0, 1):
            kn = q + down * 0.12 + fwd * 0.1 + Vector((k * 0.07, 0, 0))
            K.tube(bc, kn + fwd * 0.05 + down * 0.02, kn + fwd * 0.1 + down * 0.05, 0.02, 0.003, 6)
        on["arm_l" if side < 0 else "arm_r"] = [K.obj_from_bm(f"GEO-claws_{'l' if side < 0 else 'r'}", bc, m["claw"])]
        foot, toe = foot_frame(side)
        sd = Vector((-toe.z, 0, toe.x))
        bf = bmesh.new()
        for k in (-1, 0, 1):
            t = foot + toe * 0.25 + sd * (k * 0.1) + Vector((0, -0.04, 0))
            K.tube(bf, t + toe * 0.07 + Vector((0, 0.01, 0)), t + toe * 0.13 + Vector((0, -0.03, 0)), 0.024, 0.003, 6)
        on["leg_l" if side < 0 else "leg_r"] = [K.obj_from_bm(f"GEO-toe_claws_{'l' if side < 0 else 'r'}", bf, m["claw"])]
    return still, on


def robe_folds(robe_ob):
    """Soft fold ridges running along the robe band: the shell is subdivided once and
    pushed out in three ridges across its width, swelling and fading along its length."""
    import bmesh
    centre = Vector((0, 0.96, -0.03))
    nrm = Euler((0.12, 0, 0.62), "XYZ").to_matrix() @ Vector((0, 1, 0))
    u = nrm.cross(Vector((0, 0, 1))).normalized()
    v = nrm.cross(u).normalized()
    bm = K.godot_bm(robe_ob)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])  # (subdividing the shell's n-gons directly crashes)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=False)
    bm.normal_update()
    for vert in bm.verts:
        p = vert.co
        d = (p - centre).dot(nrm) / 0.105                   # -1..1 across the band
        r = p - centre
        a = math.atan2(r.dot(v), r.dot(u))                  # along the band
        ridge = max(0.0, math.cos(d * math.pi * 1.5)) ** 2
        swell = 0.55 + 0.45 * math.sin(a * 3.0 + d * 1.3)
        vert.co = p + vert.normal * 0.016 * ridge * swell
    K.write_godot_bm(robe_ob, bm)


def bun(m, paw):
    """A steamed bun with a pleated, twisted top, held up in the left paw."""
    import bmesh
    pivot_at, down = arm_frame(-1)
    at = pivot_at + down * (ARM + 0.16) + Vector((0, R * 0.08, -R * 0.3))
    bm = bmesh.new()
    rad = 0.2
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.z, v.co.y  # uv sphere is Z-up; y up here
        ang = math.atan2(z, x)
        top = max(0.0, y)
        pleat = 1.0 + 0.07 * top * top * math.cos(10 * ang + 3.0 * top)
        pinch = 1.0 - 0.45 * top ** 3
        flat = 0.78 if y > 0 else 0.62
        v.co = Vector((x * rad * pleat * pinch, y * rad * flat + 0.04 * top ** 6, z * rad * pleat * pinch))
    bm.transform(K.Matrix.Translation(at))
    return K.obj_from_bm("GEO-bun", bm, m["bun"]), at


def sash(m, torso_ob, body):
    """The belt, low under the belly (sumo style), piped darker at its edges, and the
    knot at the front-left with two tails that sway. Coloured in the slot colour by the game."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (0.27, 0.305, 0.455, 0.49)]
    band = K.shell(torso_ob, "GEO-sash", lambda p: 0.305 < p.y < 0.455, m["sash"], 0.018, 0.03, planes)
    edge = K.shell(torso_ob, "GEO-sash_edge", lambda p: 0.27 < p.y < 0.305 or 0.455 < p.y < 0.49, m["sash_dark"],
                   0.026, 0.03, planes)
    import bmesh
    tree = K.bvh_of(torso_ob)
    p, n = K.surface(tree, (-0.34, 0.39, 0), (0, 0, -1))
    knot_at = p + n * 0.07
    bm = bmesh.new()
    K.disc(bm, knot_at, n, (0.12, 0.1, 0.075), 12, 8)
    for s in (-1, 1):  # the bow's loops
        K.disc(bm, knot_at + Vector((s * 0.12, 0.02, 0.02)), n, (0.1, 0.07, 0.04))
    knot = K.obj_from_bm("GEO-sash_knot", bm, m["sash"])
    pivot = K.empty("wiggle_sash", knot_at + Vector((0, -0.04, -0.02)), body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.05, -0.05, -0.01))
        K.ribbon(bt, [o, o + Vector((k * 0.03, -0.14, -0.03)), o + Vector((k * 0.06, -0.3, -0.02))], [0.1, 0.11, 0.13],
                 normal_hint=(0, 0, -1), thick=0.025)
    tails = K.obj_from_bm("GEO-sash_tails", bt, m["sash"])
    return [band, edge, knot], pivot, tails


def robe(m, torso_ob):
    """The saffron robe slung across the chest and over the right shoulder, hemmed darker."""
    centre = Vector((0, 0.96, -0.03))
    nrm = Euler((0.12, 0, 0.62), "XYZ").to_matrix() @ Vector((0, 1, 0))
    planes = [(centre + nrm * d, nrm) for d in (-0.14, -0.105, 0.105, 0.14)]

    def dist(p):
        return (p - centre).dot(nrm)

    body = K.shell(torso_ob, "GEO-robe", lambda p: abs(dist(p)) < 0.105 and p.y > 0.4, m["robe"], 0.02, 0.035, planes)
    hem = K.shell(torso_ob, "GEO-robe_hem", lambda p: 0.105 < abs(dist(p)) < 0.14 and p.y > 0.4, m["hem"], 0.026,
                  0.035, planes)
    return [body, hem]


def mala(m, torso_ob):
    import bmesh
    tree = K.bvh_of(torso_ob)
    centre = Vector((0, 0.955, 0.03))
    scl = Vector((1.1, 0.66, 1.06))
    bm = bmesh.new()
    count = 18
    front = None
    for i in range(count):
        a = 2 * math.pi * i / count
        th = 0.85 + (1.12 - 0.85) * (math.cos(a) + 1) * 0.5
        d = Vector((math.sin(th) * math.sin(a), math.cos(th), -math.sin(th) * math.cos(a)))
        ideal = centre + Vector((d.x * scl.x, d.y * scl.y, d.z * scl.z)) * 0.686
        p, n = K.surface(tree, centre, ideal - centre)
        K.sphere(bm, p + n * 0.04, 0.05, 8, 5)
    th = 1.12 + 0.16
    d = Vector((0, math.cos(th), -math.sin(th)))
    p, n = K.surface(tree, centre, Vector((d.x * scl.x, d.y * scl.y, d.z * scl.z)))
    beads = K.obj_from_bm("GEO-mala", bm, m["bead"])
    bj = bmesh.new()
    K.sphere(bj, p + n * 0.075, 0.085, 10, 6)
    K.ellipsoid(bj, p + n * 0.06 + Vector((0, -0.14, 0)), (0.035, 0.08, 0.035), segs=8, rings=5)  # its tassel
    return [beads, K.obj_from_bm("GEO-mala_jade", bj, m["jade"])]


def vest(m, torso_ob):
    """A sleeveless navy kung-fu vest, open in a deep V so the belly shows, trimmed gold."""
    nr = Vector((1, 0.6875, 0)).normalized()
    nl = Vector((-1, 0.6875, 0)).normalized()
    pr, pl = Vector((0.1, 1.3, 0)), Vector((-0.1, 1.3, 0))
    tw = 0.05

    def edge(p):
        return min((p - pr).dot(nr), (p - pl).dot(nl)) if p.z < 0 else 9.0

    def opening(p):
        return p.z < 0 and (p - pr).dot(nr) < 0 and (p - pl).dot(nl) < 0

    planes = [(pr, nr), (pl, nl), (pr + nr * tw, nr), (pl + nl * tw, nl), ((0, 0.5, 0), (0, 1, 0)),
              ((0, 0.555, 0), (0, 1, 0))]
    inside = lambda p: p.y > 0.5 and not opening(p)
    cloth = K.shell(torso_ob, "GEO-vest", lambda p: inside(p) and p.y > 0.555 and not (0 <= edge(p) < tw), m["vest"],
                    0.02, 0.035, planes)
    trim = K.shell(torso_ob, "GEO-vest_trim", lambda p: inside(p) and (p.y < 0.555 or 0 <= edge(p) < tw), m["trim"],
                   0.028, 0.035, planes)
    # Two frog buttons across the top of the V.
    import bmesh
    tree = K.bvh_of(torso_ob)
    bm = bmesh.new()
    for y in (1.13, 0.99):
        x = 0.1 + 0.6875 * (1.3 - y) + tw * 0.5
        pts = []
        for k in range(7):
            u = -1 + 2 * k / 6
            p, n = K.surface(tree, (0, y, 0), (u * x, 0, -0.62))
            pts.append(p + n * 0.05)
        for i in range(len(pts) - 1):
            K.tube(bm, pts[i], pts[i + 1], 0.022, 0.022, 6)
        for u in (-1, 1):
            K.sphere(bm, pts[0 if u < 0 else -1], 0.04, 8, 5)
    frogs = K.obj_from_bm("GEO-frogs", bm, m["trim"])
    return [cloth, trim, frogs]


def wraps(m, arm_ob, side):
    pivot_at, down = arm_frame(side)
    lo, hi = ARM * 0.45, ARM * 0.78
    planes = [(pivot_at + down * d, down) for d in (lo, hi)]
    import bmesh
    key = lambda p: lo < (p - pivot_at).dot(down) < hi
    w = K.shell(arm_ob, f"GEO-wrap_{'l' if side < 0 else 'r'}", key, m["wrap"], 0.012, 0.022, planes)
    return w


def headband(m, head_ob, body):
    nrm = Vector((0, 1, 0.133)).normalized()
    centre = C + Vector((0, 0.26, 0)) * S
    planes = [(centre + nrm * d, nrm) for d in (-0.045, 0.045)]
    band = K.shell(head_ob, "GEO-headband", lambda p: abs((p - centre).dot(nrm)) < 0.045 and p.y > C.y - 0.08, m["vest"],
                   0.012, 0.028, planes)
    import bmesh
    tree = K.bvh_of(head_ob)
    p, n = K.surface(tree, centre + Vector((0, -0.08, 0)), (0, -0.05, 1))
    knot_at = p + n * 0.04
    bk = bmesh.new()
    K.disc(bk, knot_at, n, (0.075, 0.06, 0.05))
    knot = K.obj_from_bm("GEO-headband_knot", bk, m["vest"])
    pivot = K.empty("wiggle_band", knot_at, body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.03, -0.02, 0.02))
        K.ribbon(bt, [o, o + Vector((k * 0.07, -0.12, 0.12)), o + Vector((k * 0.12, -0.28, 0.2))], [0.08, 0.085, 0.07],
                 normal_hint=(0, 0, 1), thick=0.02)
    tails = K.obj_from_bm("GEO-headband_tails", bt, m["vest"])
    return [band, knot], pivot, tails


def build(variant):
    """Builds the Body hierarchy; returns (root, rig info for the .rig.json)."""
    m = materials(variant)
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = [h]  # meshes on the Body itself
    on = {}      # pivot -> meshes
    sash_parts, sash_pivot, sash_tails = sash(m, t, body)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    if variant == "classic":
        rb = robe(m, t)
        robe_folds(rb[0])
        still += rb + mala(m, t)
    else:
        still += vest(m, t)
    extra_still, extra_on = details(m, t, variant)
    still += extra_still
    K.cut(t, [((0, 0.9, 0), (0, 1, 0.22))])
    K.paint(t, lambda p: yoke_region(p), [m["white"], m["black"]])
    still += K.split_by_material(t, prefix="GEO-torso")
    still.append(patches(m, h))
    e, ei = ears(m)
    still += [e, ei]
    nose, cheeks = face_bits(m, h)
    still += [nose, cheeks]
    wiggles = {"wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"}}
    if variant == "gi":
        parts, pv, tails = headband(m, h, body)
        still += parts
        on[pv] = [tails]
        wiggles["wiggle_band"] = {"axis": [0, 1, 0], "amp": 0.35, "speed": 3.0, "kind": "sway"}
    for side in (-1, 1):
        pivot, ob, pads, paw = arm(m, side, body)
        on[pivot] = [ob, pads]
        on[pivot].append(wraps(m, ob, side))
        if side < 0:
            b, _ = bun(m, paw)
            on[pivot].append(b)
        lp, lo, lpads = leg(m, side, body)
        on[lp] = [lo, lpads]
    for pv in list(on):
        on[pv] += extra_on.get(pv.name, [])
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=H)

    # The face (eyes, brows, mouth shapes) is built by the game's FighterFace on these anchors,
    # so every expression works as on the code model.
    tree = K.bvh_of(h, *[o for o in meshes if o.name.startswith("GEO-eye_patches")])
    eye_n = dir_(0.37, 0.08)
    p, _ = K.surface(tree, C, eye_n)
    out = ((p - C).length + 0.004) / HR
    mp, mn = K.surface(K.bvh_of(h), MC, dir_(0, -0.3))
    top = max((o.matrix_world @ v.co).z for o in (h, e) for v in o.data.vertices)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "wiggles": wiggles,
        "fur": [n for n in ("fur_white", "fur_black", "fur_pad", "robe", "robe_hem", "vest", "trim", "wrap")
                if n in [x.name for x in K._mats.values()]],
        "flat": [],
        "face": {"c": K.r3(C), "hr": HR, "spread": 0.37, "up": 0.08, "size": 0.142, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 2.3, -6.0], "round": 0.88, "glint": 1.4, "iris": "6b4426", "tilt": [0.14, 0.14], "brow_up": 1.25,
                 "brow_w": 0.85,
                 "skin": "fur_black", "brow": "fur_black"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(dir_(0, -0.3)), "w": round(HR * 0.3, 4),
                  "lip": "fur_white", "tongue": "e9747f", "rest": "grin"},
    }
    return body, rig


# --- Club -------------------------------------------------------------------------

def build_club():
    """The bamboo staff along -Z from the grip (z = +0.06) to its tip at exactly -REACH:
    four culms that swell at their nodes, a cloth-wrapped grip with red bands, and two
    sprigs of leaves near the tip."""
    import bmesh
    green = K.mat("bamboo", "86b543", 0.6)
    node = K.mat("bamboo_node", "5e8c2c", 0.6)
    leaf = K.mat("leaf", "a3d45a", 0.7)
    wrap = K.mat("grip", "e9dcc0", 0.9)
    band = K.mat("grip_band", "b5442e", 0.8)
    root = K.empty("Club", (0, 0, 0))
    segs = 4
    z0, z1 = 0.06, -REACH
    seg = (z0 - z1) / segs
    bg, bn = bmesh.new(), bmesh.new()
    for i in range(segs):
        a = z0 - seg * i
        b = a - seg
        rad = 0.088 - 0.006 * i

        def prof(t, rad=rad):
            return rad * (1.0 - 0.06 * math.sin(math.pi * t)) + 0.012 * max(0.0, (t - 0.9) / 0.1) ** 2

        K.lathe(bg, a, b + 0.012, prof, sides=12, rings=8, caps=(i == segs - 1))
        if i < segs - 1:
            K.lathe(bn, b + 0.022, b - 0.022, lambda t, rad=rad: rad + 0.016 * math.sin(math.pi * t) + 0.004,
                    sides=12, rings=3, caps=False)
    # The cut tip: a darker rim and the hollow inside.
    rad = 0.088 - 0.006 * (segs - 1)
    K.lathe(bn, z1 + 0.03, z1, lambda t: rad + 0.006, sides=12, rings=1, caps=False)
    K.disc(bn, (0, 0, z1 + 0.002), (0, 0, -1), (rad * 0.7, rad * 0.7, 0.004), 12, 3)
    shaft = K.obj_from_bm("GEO-bamboo", bg, green)
    nodes = K.obj_from_bm("GEO-bamboo_nodes", bn, node)
    bw, bb = bmesh.new(), bmesh.new()
    K.lathe(bw, 0.07, -0.31, lambda t: 0.099 + 0.004 * math.sin(t * math.pi * 14), sides=12, rings=21, caps=True)
    for z in (-0.04, -0.16, -0.28):
        K.lathe(bb, z + 0.014, z - 0.014, lambda t: 0.106, sides=12, rings=1, caps=False)
    grip = K.obj_from_bm("GEO-grip", bw, wrap)
    bands = K.obj_from_bm("GEO-grip_bands", bb, band)
    # Sprigs: a twig off a node with three leaves.
    bl, bt = bmesh.new(), bmesh.new()
    for (zz, side, up) in ((z0 - seg * 3, 1, 0.3), (z0 - seg * 2, -1, 0.5)):
        base = Vector((side * 0.075, 0.02, zz))
        tip = base + Vector((side * 0.16, 0.05 + up * 0.08, -0.12))
        K.tube(bt, base - Vector((side * 0.03, 0, 0)), tip, 0.016, 0.009, 6)
        for k, (dx, dz, ln) in enumerate(((0.12, -0.2, 0.3), (0.2, 0.02, 0.26), (0.02, -0.26, 0.24))):
            d = Vector((side * dx, 0.02 + 0.04 * k, dz)).normalized()
            fs = (0, 0.12, 0.3, 0.5, 0.7, 0.88, 1.0)
            pts = [tip + d * ln * f + Vector((0, -0.07 * f * f, 0)) for f in fs]
            K.ribbon(bl, pts, [0.012, 0.05, 0.07, 0.068, 0.05, 0.026, 0.004], normal_hint=(0, 1, 0), thick=0.008)
    leaves = K.obj_from_bm("GEO-leaves", bl, leaf)
    twigs = K.obj_from_bm("GEO-twigs", bt, node)
    parts = [shaft, nodes, grip, bands, leaves, twigs]
    for o in parts:
        K.hang(o, root)
    K.bake_ao(parts, rays=16, dist=0.2, floor=0.8)
    return root, {"reach": REACH}


# --- Key poses for the review renders ------------------------------------------------
# Each mirrors the game's own numbers (FighterAnim / ShowcasePose for "panda") at one
# moment, so the renders show how the model deforms under the real animation:
# body = (offset, rotation, scale, pivot height) as FighterAnim.body; arms = (fwd_l,
# out_l, fwd_r, out_r) as FighterAnim.arms; club = (tilt, yaw, height, roll, shift) or None.

def poses():
    r, h = R, H
    return [
        ("select", "select-screen pose: belly out, bun up",
         {"body": ((0, 0, 0), (0.212, 0, 0.04), (1.048, 0.98, 1.068), 0.0), "arms": (1.97, -0.55, 0.63, -0.45),
          "club": (0.95, -2.5, 1.05, 0.0, (0, 0, 0))}),
        ("swing", "swing, through the hit (approx.)",
         {"body": ((0, 0, -0.08), (-0.18, -0.55, 0), (1, 1, 1), h * 0.42), "arms": (1.2, 0.2, 1.5, 0.1),
          "club": (-0.15, 0.25, 1.0, 0.0, (0, 0, 0))}),
        ("belly_bounce", "combo finisher: Belly Bounce",
         {"body": ((0, 0.06, -0.35), (0.32, 0, 0), (1.2, 0.92, 1.32), h * 0.42), "arms": (-0.4, 1.2, -0.4, 1.2),
          "club": (0.4, -2.2, 0.9, 0.0, (0, 0, 0))}),
        ("avalanche", "Signature: Dumpling Avalanche (rolling)",
         {"body": ((0, 0.05, 0), (-2.4, 0, 0.1), (1.15 * 1.25, 0.85 * 1.25, 1.15 * 1.25), h * 0.35 * 1.25),
          "arms": (1.9, -0.4, 1.9, -0.4), "club": None}),
        ("victory_roll", "victory: the belly-roll",
         {"body": ((0, r * 0.9, 0), (1.45, 0, -0.35), (1, 1, 1), r), "arms": (1.79, 0.1, 1.79, 0.1),
          "club": (0.2, -1.3, 0.9, 0.0, (0, 0, 0))}),
        ("victory_snack", "victory: sits up for a snack",
         {"body": ((0, 0, 0), (0.2, 0, 0), (1.1, 0.86, 1.1), r), "arms": (1.39, 0.1, 1.39, 0.1),
          "club": (1.05, 0.6, 1.79, 0.0, (0.1, 0, -r))}),
    ]
