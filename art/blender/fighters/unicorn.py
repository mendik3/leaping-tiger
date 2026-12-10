"""Princess Sparkle, the secret unicorn (docs/princess-sparkle.md): a vain, dramatic diva
who thinks the tournament is her fan club.

A classic rainbow unicorn, not a Qilin, and the only Fighter on four legs. Leaner and
more horse-like than the round bipeds on purpose: a longer barrel with a defined, deep
chest, a proud arched neck, slim legs with lilac hooves and white feathering; the
head stays big and cute. A warm white coat, a pastel rainbow mane and tail with
glitter in them, a long spiral pearl horn with a gold coronet at its root, big violet
eyes with diva lashes. Costume: a plum silk saddle-cloth piped in champagne with pearl
studs, gold bangles above the front hooves; the sash in the slot colour is her girth,
knotted on her left side, its tails swaying.

The rig keeps the bipeds' contract wherever it can (see NOTES in the review folder):
  Body            the root, as for everyone; FighterAnim.body turns it whole (horn
                  thrusts, head tosses, rearing, Dodge, knockback).
  arm_l, arm_r    the FRONT legs, pivots at the shoulders: FighterAnim.arms' "forward"
                  lifts a foreleg forward and up (pawing, rearing), "out" splays it.
  leg_l, leg_r    the HIND legs, pivots at the hips, feet planted by FighterMotion.
                  A biped's arm swing runs opposite its legs, which on her is a
                  trot's diagonal pairs (left hind with right fore).
  horn            the Club: its own pivot at the horn's root (never rotated), empty
                  horn_tip at its point. The required "Club" file is bare (grip and tip
                  empties along -Z to exactly reach, no geometry).
  wrist_l/_r      attach points at the front hooves (under arm_l / arm_r).
  wiggle_*        sash tails, tail, mane, sparkles round the horn.
No neck or head pivot: FighterFace builds the eyes and mouth on Body, so the head
moves only with the Body.

The rainbow costs one draw call: the mane, forelock and tail share one white
material "mane" and carry their pastel colours in the vertex colour (times the baked
occlusion), which the game multiplies in as it does the occlusion everywhere.

Her walk, a high-stepping, bouncy four-legged trot, is keyed in the .blend (action
"prance", on the same pivots the game moves) by unicorn_review.py and described for
FighterMotion in the rig json ("prance"); the game's walk is procedural, so wiring
it is an animation follow-up.

All positions are in Godot space (see tiger_kit); medium archetype numbers (medium.py).
"""

import math

import bmesh
from mathutils import Vector

import tiger_kit as K
import medium as M
from medium import R, H, dir_

ANIMAL = "unicorn"
VARIANTS = ["diva"]

C = Vector((0.0, 1.7, -0.72))  # head centre: up on the neck, ahead of the chest
HK = 0.84
HR = 0.55 * HK

# The horn: root on the forehead, pointing up and forward.
HORN_AXIS = Vector((0.0, 0.74, -0.67)).normalized()
HORN_LEN = 0.64
HORN_R = 0.088

# The four legs: pivots at the shoulders (front, arm_*) and hips (hind, leg_*), hooves
# on the floor. The body's footprint stays the Medium's (radius 0.55): chest to rump
# about 1.15 m, the head out in front.
LEG_TOP = 0.8
FORE_Z, HIND_Z, LEG_X = -0.36, 0.38, 0.15

# Pastel rainbow, front to back (sRGB hex). None of the four slot colours.
RAINBOW = ["f8a5c6", "ffc49c", "fde89a", "aee6c4", "a4d0f6", "c6adf1"]


def sph(az, el):
    """A direction: az degrees round from the front (-Z) toward the right (+X), el up."""
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)))


def materials():
    return {
        "coat": K.mat("fur_coat", "fbf5f1"),
        "muzzle": K.mat("muzzle", "f6d2dc", 0.7),
        "nostril": K.mat("nostril", "c47790", 0.7),
        "hoof": K.mat("hoof", "b9a2dd", 0.45),
        "mane": K.mat("mane", "ffffff", 0.7),
        "horn": K.mat("horn", "efdcf0", 0.3),
        "horn_hi": K.mat("horn_pearl", "fffafd", 0.25),
        "gold": K.mat("gold", "e8bf62", 0.35),
        "pearl": K.mat("pearl", "fff7f2", 0.3),
        "lash": K.mat("lash", "3e2148", 0.6),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
        "silk": K.mat("silk", "7a3a92", 0.55),
        "trim": K.mat("trim", "f4dca6", 0.6),
    }


def lin(hexc, k=1.0):
    r, g, b = K.hex_rgb(hexc)
    return tuple(K.srgb_to_linear(c) * k for c in (r, g, b))


def tint(ob, colour_of):
    """Multiplies each vertex colour (the baked occlusion) by colour_of(point in Godot
    space) -> linear (r, g, b): the rainbow in the mane's one material."""
    me = ob.data
    col = me.color_attributes.get("Col")
    to_g = K.B2G @ ob.matrix_world
    for v in me.vertices:
        c = colour_of(to_g @ v.co)
        o = col.data[v.index].color
        col.data[v.index].color = (o[0] * c[0], o[1] * c[1], o[2] * c[2], 1.0)


def star(bm, c, n, size, thick=0.012, roll=0.0, points=4, inner=0.32):
    """A flat little star (a sparkle) at c facing n."""
    n = Vector(n).normalized()
    ref = Vector((0, 1, 0)) if abs(n.y) < 0.9 else Vector((1, 0, 0))
    u = n.cross(ref).normalized()
    v = n.cross(u).normalized()
    top, bot = [], []
    for i in range(points * 2):
        a = roll + math.pi * i / points
        r = size if i % 2 == 0 else size * inner
        p = Vector(c) + (u * math.cos(a) + v * math.sin(a)) * r
        top.append(bm.verts.new(p + n * thick * 0.5))
        bot.append(bm.verts.new(p - n * thick * 0.5))
    ct = bm.verts.new(Vector(c) + n * thick * 1.4)
    cb = bm.verts.new(Vector(c) - n * thick * 1.4)
    k = len(top)
    for i in range(k):
        j = (i + 1) % k
        bm.faces.new((ct, top[i], top[j]))
        bm.faces.new((cb, bot[j], bot[i]))
        bm.faces.new((top[i], bot[i], bot[j], top[j]))


def lock_bm(bm, pts, r0, r1, belly=1.25):
    """A lock of hair along pts: fat in its first third, tapering to a soft point."""
    n = len(pts)
    radii = []
    for i in range(n):
        t = i / (n - 1)
        swell = 1.0 + (belly - 1.0) * math.sin(math.pi * min(1.0, t * 1.6))
        radii.append((r0 + (r1 - r0) * t ** 0.9) * swell)
    K.chain(bm, pts, radii, step=0.35, segs=12, rings=7)


def spline(ctrl, n):
    """A Catmull-Rom curve through the control points, n points long."""
    ctrl = [Vector(c) for c in ctrl]
    pts = []
    seg = len(ctrl) - 1
    for i in range(n):
        u = i / (n - 1) * seg
        k = min(int(u), seg - 1)
        t = u - k
        p0, p1, p2 = ctrl[max(k - 1, 0)], ctrl[k], ctrl[k + 1]
        p3 = ctrl[min(k + 2, seg)]
        pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                          (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    return pts


def ringlet(start, out, down, length, flip=1.0, n=14):
    """A lock leaving start along out, falling along down, its end curling back in and up
    (a J-shaped ringlet): points along it."""
    out, down = Vector(out).normalized(), Vector(down).normalized()
    L = length
    ctrl = [start, start + out * 0.28 * L + down * 0.04 * L, start + out * 0.45 * L + down * 0.32 * L,
            start + out * 0.48 * L + down * 0.62 * L, start + out * 0.38 * L * flip + down * 0.86 * L,
            start + out * 0.22 * L + down * 0.84 * L, start + out * 0.2 * L + down * 0.7 * L]
    return spline(ctrl, n)


# --- Body ------------------------------------------------------------------------------

def torso(m):
    """The horse body: a long, lean barrel, a deep defined chest, a round rump, the neck
    arching up to the head."""
    def build(bm):
        K.ellipsoid(bm, (0, 0.96, 0.02), (0.27, 0.27, 0.5))        # barrel, long and lean
        K.ellipsoid(bm, (0, 0.94, -0.36), (0.27, 0.3, 0.22))       # a deep chest
        K.ellipsoid(bm, (0, 0.9, -0.47), (0.21, 0.23, 0.13))       # the breast, forward
        K.ellipsoid(bm, (0, 1.0, 0.4), (0.28, 0.27, 0.22))         # rump
        K.ellipsoid(bm, (0, 0.84, 0.04), (0.21, 0.16, 0.36))       # belly, tucked up
        for s in (-1, 1):
            K.ellipsoid(bm, (s * 0.13, 0.84, FORE_Z), (0.12, 0.2, 0.13))   # shoulders
            K.ellipsoid(bm, (s * 0.14, 0.88, HIND_Z), (0.14, 0.22, 0.17))  # haunches
        K.chain(bm, [(0, 1.04, -0.38), (0, 1.26, -0.52), (0, 1.46, -0.62)], [0.2, 0.165, 0.15], step=0.3)  # neck
        K.ellipsoid(bm, (0, 1.26, -0.46), (0.14, 0.2, 0.13))       # the crest's arch
    return K.blob("GEO-torso", build, voxel=0.016, smooth=6, faces=1200, material=m["coat"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.5, 0.47, 0.47))                                       # cranium
        K.ellipsoid(bm, C + Vector((0, 0.1, -0.05)), (0.44, 0.38, 0.42))            # a round brow
        K.ellipsoid(bm, C + Vector((0, -0.2, -0.36)), (0.24, 0.24, 0.32))            # the long horse muzzle
        K.ellipsoid(bm, C + Vector((0, -0.27, -0.55)), (0.21, 0.18, 0.18))          # its soft round end
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.3, -0.14, -0.08)), (0.22, 0.22, 0.24))  # full cheeks
            M.tuft(bm, C + Vector((s * 0.45, -0.2, 0.02)), (s, -0.5, 0.2), 0.15, 0.06, 3, 0.45, droop=0.2)
            K.ellipsoid(bm, C + Vector((s * 0.12, -0.2, -0.6)), (0.09, 0.09, 0.1))  # nostril flares
        K.ellipsoid(bm, C + Vector((0, -0.4, -0.42)), (0.13, 0.07, 0.11))            # chin
    ob = K.blob("GEO-head", build, voxel=0.015, smooth=9, faces=1700, material=m["coat"])
    M.scale_about(ob, C, HK)
    return ob


MUZZLE_P = C + Vector((0, -0.26, -0.6)) * HK
MUZZLE_N = Vector((0, 0.12, -1)).normalized()


def head_paint(m, h):
    """A soft pink muzzle tip, cut crisp across the snout."""
    K.cut(h, [(MUZZLE_P, MUZZLE_N)])
    K.paint(h, lambda p: 1 if (p - MUZZLE_P).dot(MUZZLE_N) > 0 else 0, [m["coat"], m["muzzle"]])


def nostrils(m, tree):
    bm = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, C + Vector((0, -0.2, -0.45)) * HK, Vector((s * 0.55, 0.05, -1)).normalized())
        K.disc(bm, p + n * 0.004, n, (0.022, 0.045, 0.014), 10, 5)
    return K.obj_from_bm("GEO-nostrils", bm, m["nostril"])


def ears(m):
    """Tall, pointed horse ears, cupped forward, pink inside."""
    obs = []
    bi = bmesh.new()
    for s in (-1, 1):
        base = C + Vector((s * 0.27, 0.36, 0.06)) * HK
        up = Vector((s * 0.32, 1.0, 0.05)).normalized()
        front = Vector((s * 0.25, 0.0, -1.0)).normalized()
        side = up.cross(front).normalized()

        def build(bm, base=base, up=up, front=front, side=side):
            for i in range(7):
                t = i / 6
                w = 0.115 * math.sin(math.pi * (0.35 + 0.65 * t)) ** 0.8 + 0.012
                K.ellipsoid(bm, base + up * (0.33 * t), (w, 0.07, 0.06 * (1 - 0.5 * t) + 0.015))
        ob = K.blob(f"GEO-ear_{'l' if s < 0 else 'r'}", build, voxel=0.012, smooth=4, faces=260, material=m["coat"])
        obs.append(ob)
        tree = K.bvh_of(ob)
        for i in range(5):
            t = 0.12 + 0.62 * i / 4
            p, n = K.surface(tree, base + up * (0.33 * t), front)
            w = 0.07 * math.sin(math.pi * (0.35 + 0.65 * t)) ** 0.8 + 0.008
            K.disc(bi, p + n * 0.004, n, (w, 0.06, 0.012), 8, 4)
    obs.append(K.obj_from_bm("GEO-ear_inner", bi, m["muzzle"]))
    return obs


def horn(m, body):
    """The spiral pearl horn on its own pivot (the horn is her Club), a gold coronet round
    its root, an empty at its tip."""
    root = C + Vector((0, 0.43, -0.22)) * HK
    root = root - HORN_AXIS * 0.06  # sunk into the forelock a little
    pivot = K.empty("horn", root, body)
    a = HORN_AXIS
    ref = Vector((1, 0, 0))
    u = a.cross(ref).normalized()
    v = a.cross(u).normalized()
    bm = bmesh.new()
    rings, sides, turns = 30, 14, 3.2
    grid = []
    for i in range(rings + 1):
        t = i / rings
        base_r = HORN_R * (1.0 - t) ** 0.85 + 0.004
        row = []
        for j in range(sides):
            th = 2 * math.pi * j / sides
            # A twisted ridge, two starts, like a narwhal tusk.
            k = 1.0 + 0.16 * math.cos(2 * (th - 2 * math.pi * turns * t))
            p = root + a * (HORN_LEN * t) + (u * math.cos(th) + v * math.sin(th)) * base_r * k
            row.append(bm.verts.new(p))
        grid.append(row)
    for i in range(rings):
        for j in range(sides):
            jn = (j + 1) % sides
            bm.faces.new((grid[i][j], grid[i][jn], grid[i + 1][jn], grid[i + 1][j]))
    tip = bm.verts.new(root + a * (HORN_LEN + 0.012))
    for j in range(sides):
        bm.faces.new((grid[rings][j], grid[rings][(j + 1) % sides], tip))
    cap = bm.verts.new(root - a * 0.01)
    for j in range(sides):
        bm.faces.new((grid[0][(j + 1) % sides], grid[0][j], cap))
    ob = K.obj_from_bm("GEO-horn", bm, m["horn"])
    # Paint the ridge pearl-white and the groove pinkish lilac: the spiral reads from afar.
    ob.data.materials.append(m["horn_hi"])
    bmg = K.godot_bm(ob)
    for f in bmg.faces:
        cpt = f.calc_center_median() - root
        t = max(0.0, min(1.0, cpt.dot(a) / HORN_LEN))
        rad = cpt - a * cpt.dot(a)
        th = math.atan2(rad.dot(v), rad.dot(u))
        f.material_index = 1 if math.cos(2 * (th - 2 * math.pi * turns * t)) > -0.1 else 0
    K.write_godot_bm(ob, bmg)
    parts = K.split_by_material(ob, prefix="GEO-horn")
    # The gold coronet: a ring with little points, and a pearl in front.
    bc = bmesh.new()
    ring = []
    for j in range(16):
        th = 2 * math.pi * j / 16
        ring.append(root + a * 0.035 + (u * math.cos(th) + v * math.sin(th)) * (HORN_R + 0.03))
    for j in range(16):
        K.tube(bc, ring[j], ring[(j + 1) % 16], 0.022, 0.022, 6)
    for j in range(6):
        th = 2 * math.pi * (j + 0.5) / 6
        o = u * math.cos(th) + v * math.sin(th)
        K.tube(bc, root + a * 0.045 + o * (HORN_R + 0.03), root + a * 0.12 + o * (HORN_R + 0.005), 0.02, 0.004, 5)
    coronet = K.obj_from_bm("GEO-horn_coronet", bc, m["gold"])
    tip_e = K.empty("horn_tip", root + a * HORN_LEN, pivot)
    return pivot, parts + [coronet], root, tip_e


def lashes(m, face):
    """Three diva lashes flicking up off the outer top corner of each eye."""
    bm = bmesh.new()
    c, hr, size, out = Vector(face["c"]), face["hr"], face["size"], face["out"]
    s_ = hr * size
    for side in (-1, 1):
        n = dir_(face["spread"] * side, face["up"])
        p = c + n * hr * out
        right = n.cross(Vector((0, 1, 0))).normalized() * (-side)  # toward the outside of the face
        if right.dot(Vector((side, 0, 0))) < 0:
            right = -right
        upv = right.cross(n).normalized()
        if upv.y < 0:
            upv = -upv
        for k, (ang, ln) in enumerate(((35, 0.75), (60, 0.85), (85, 0.7))):
            a = math.radians(ang)
            d = (right * math.cos(a) + upv * math.sin(a)).normalized()
            o = p + d * s_ * 1.02 + n * s_ * 0.05
            tipp = o + (d * 1.0 + upv * 0.35 + n * 0.25).normalized() * s_ * ln * 0.75
            mid = o.lerp(tipp, 0.5) + upv * s_ * 0.06
            K.tube(bm, o, mid, s_ * 0.075, s_ * 0.06, 6)
            K.tube(bm, mid, tipp, s_ * 0.06, s_ * 0.012, 6)
    return K.obj_from_bm("GEO-lashes", bm, m["lash"])


def limb(m, name, top, body, hind, bangle_m=None):
    """One leg from its pivot at top down to a hoof on the floor: a muscled upper leg, a
    slim cannon, white feathering over a lilac hoof. Hind legs bend back at the hock."""
    pivot = K.empty(name, top, body)
    x, z = top.x, top.z
    knee = Vector((x, 0.42, z + (0.07 if hind else -0.015)))
    fet = Vector((x, 0.19, z - 0.01))
    hoof = Vector((x, 0.06, z - 0.025))

    def build(bm):
        K.chain(bm, [top + Vector((0, 0.04, 0)), knee], [0.13, 0.075], step=0.3)
        K.chain(bm, [knee, fet], [0.07, 0.058], step=0.3)
        K.ellipsoid(bm, hoof, (0.08, 0.07, 0.09))
        for k in range(6):  # fetlock feathering falling over the hoof
            a = 2 * math.pi * (k + 0.3) / 6
            o = Vector((math.cos(a), 0, math.sin(a)))
            M.tuft(bm, fet + o * 0.04, o * 1.1 + Vector((0, -1, 0)), 0.065, 0.032, 1, 0.0)
    ob = K.blob(f"GEO-{name}", build, voxel=0.011, smooth=5, faces=360, material=m["coat"])
    K.cut(ob, [((0, 0.105, 0), (0, 1, 0))])
    K.paint(ob, lambda p: 1 if p.y < 0.105 else 0, [m["coat"], m["hoof"]])
    parts = K.split_by_material(ob, prefix=f"GEO-{name}")
    if bangle_m is not None:  # a gold bangle above the fetlock
        bb = bmesh.new()
        cen = Vector((x, 0.29, z - 0.01))
        ring = [cen + Vector((math.cos(2 * math.pi * j / 12), 0, math.sin(2 * math.pi * j / 12))) * 0.066
                for j in range(12)]
        for j in range(12):
            K.tube(bb, ring[j], ring[(j + 1) % 12], 0.016, 0.016, 6)
        parts.append(K.obj_from_bm(f"GEO-{name}_bangle", bb, bangle_m))
    return pivot, parts, hoof


def mane(m, body):
    """A big glamorous rainbow mane: bands of fat ringlets along the crest, from behind the
    horn down the back of the neck, the rainbow running front to back; a swept forelock.
    Returns (still locks, wiggling locks, the wiggle pivot, colours by object name)."""
    crest = spline([C + Vector((0, 0.44, -0.08)) * HK, C + Vector((0, 0.5, 0.16)) * HK, C + Vector((0, 0.34, 0.42)) * HK,
                    Vector((0, 1.52, -0.5)), Vector((0, 1.38, -0.4)), Vector((0, 1.22, -0.28))], 6)
    still, swing = [], []
    colours = {}

    def make(name, pts, r0, r1, hexc, into, belly=1.25):
        ob = K.blob(name, lambda bm: lock_bm(bm, pts, r0, r1, belly), voxel=0.016, smooth=4, faces=120,
                    material=m["mane"])
        colours[name] = hexc
        into.append(ob)

    for i, base in enumerate(crest):
        hexc = RAINBOW[i]
        t = i / (len(crest) - 1)
        into = still if i < 3 else swing
        for s in (-1, 1):
            # Two ringlets a side per band: one falling wide, one tucked in behind it.
            for k, (wide, ln, r0) in enumerate(((0.8, 0.48 - 0.1 * t, 0.13), (0.45, 0.38 - 0.08 * t, 0.105))):
                out = Vector((s * wide, 0.35 - 0.25 * t, 0.45 + 0.3 * t + 0.25 * k))
                down = Vector((s * 0.25, -1, 0.15 + 0.2 * t))
                pts = ringlet(base + Vector((s * 0.04, 0.02, 0.05 * k)), out, down, ln)
                make(f"GEO-mane_{i}_{'lr'[s > 0]}{k}", pts, r0 - 0.02 * t, 0.045, hexc, into)
        # A crest puff standing up along the middle.
        tip = base + Vector((0, 0.13 - 0.05 * t, 0.12))
        make(f"GEO-mane_{i}_crest", [base, base.lerp(tip, 0.55) + Vector((0, 0.02, 0)), tip], 0.14 - 0.03 * t, 0.07,
             hexc, into, 1.1)
    # The forelock: a big diva swoop over the brow to her right, curling up beside the horn,
    # a lavender one tucked under it to the left.
    f0 = C + Vector((0.0, 0.45, -0.18)) * HK
    fore = spline([f0, f0 + Vector((0.13, 0.06, -0.12)), f0 + Vector((0.28, 0.0, -0.18)), f0 + Vector((0.4, -0.12, -0.14)),
                   f0 + Vector((0.47, -0.27, -0.06)), f0 + Vector((0.47, -0.4, 0.0)), f0 + Vector((0.42, -0.46, -0.04))], 14)
    make("GEO-forelock_a", fore, 0.13, 0.045, RAINBOW[0], still, 1.15)
    fore2 = spline([f0 + Vector((0.0, 0.0, 0.04)), f0 + Vector((-0.13, 0.04, -0.08)), f0 + Vector((-0.27, -0.04, -0.1)),
                    f0 + Vector((-0.35, -0.15, -0.04)), f0 + Vector((-0.33, -0.23, 0.03))], 12)
    make("GEO-forelock_b", fore2, 0.11, 0.04, RAINBOW[5], still, 1.15)
    pivot = K.empty("wiggle_mane", Vector((0, 1.52, -0.5)), body)
    return still, swing, pivot, colours


def tail(m, body):
    """A rainbow tail: six fat locks laid side by side like a ribbon, up and back from the
    root, cascading down in an S and curling under at the end."""
    root = Vector((0, 1.12, 0.6))
    pivot = K.empty("wiggle_tail", root, body)
    obs, colours = [], {}
    for i, hexc in enumerate(RAINBOW):
        u = (i - 2.5) * 0.075  # across the ribbon: overlapping locks
        lift = 0.03 * math.cos((i - 2.5) * 0.9)  # the middle ones ride a little higher
        ctrl = [root + Vector((u * 0.6, lift, -0.02)), root + Vector((u, 0.26 + lift, 0.26)),
                root + Vector((u * 1.1, 0.36 + lift, 0.56)), root + Vector((u * 1.2, 0.18 + lift, 0.84)),
                root + Vector((u * 1.3, -0.12 + lift, 0.94)), root + Vector((u * 1.3, -0.34 + lift, 0.86)),
                root + Vector((u * 1.2, -0.4 + lift, 0.7)), root + Vector((u * 1.1, -0.3 + lift, 0.62))]
        pts = spline(ctrl, 18)
        name = f"GEO-tail_{i}"
        ob = K.blob(name, lambda bm, p=pts: lock_bm(bm, p, 0.1, 0.04, 1.3), voxel=0.016, smooth=4, faces=220,
                    material=m["mane"])
        colours[name] = hexc
        obs.append(ob)
    return pivot, obs, colours


def join(name, obs, material):
    """Several objects (one material) as one mesh."""
    bm = bmesh.new()
    for ob in obs:
        b = K.godot_bm(ob)
        me = K.bpy.data.meshes.new("_j")
        b.to_mesh(me)
        b.free()
        bm.from_mesh(me)
        K.bpy.data.meshes.remove(me)
        K.bpy.data.objects.remove(ob)
    out = K.obj_from_bm(name, bm, material)
    col = out.data.color_attributes.get("Col")
    if col is not None:
        out.data.color_attributes.active_color = col
        out.data.attributes.active_color = col
        out.data.color_attributes.render_color_index = out.data.color_attributes.active_color_index
    return out


def glitter(m, lock_obs, count, seed):
    """Little pearly stars caught in the locks, on their outside where the camera sees them."""
    import random
    rnd = random.Random(seed)
    bm = bmesh.new()
    placed = []
    tries = 0
    while len(placed) < count and tries < count * 40:
        tries += 1
        ob = lock_obs[rnd.randrange(len(lock_obs))]
        to_g = K.B2G @ ob.matrix_world
        nb = to_g.to_3x3().inverted().transposed()
        v = ob.data.vertices[rnd.randrange(len(ob.data.vertices))]
        p = to_g @ v.co
        n = (nb @ v.normal).normalized()
        if n.y < 0.1 or any((p - q).length < 0.14 for q in placed):
            continue  # only where it faces up (the camera) and not crowded
        placed.append(p)
        star(bm, p + n * 0.01, n, rnd.uniform(0.035, 0.05), 0.012, rnd.uniform(0, 1))
    return bm


# --- Costume ----------------------------------------------------------------------------

def saddle_cloth(m, t):
    """A plum silk saddle-cloth over her back, piped champagne, pearl studs along its hem."""
    z0, z1, y0, tw = -0.3, 0.3, 0.8, 0.035

    def inside(p):
        return z0 < p.z < z1 and p.y > y0

    def at_edge(p):
        return p.z < z0 + tw or p.z > z1 - tw or p.y < y0 + tw

    planes = [((0, 0, z0), (0, 0, 1)), ((0, 0, z0 + tw), (0, 0, 1)), ((0, 0, z1), (0, 0, 1)),
              ((0, 0, z1 - tw), (0, 0, 1)), ((0, y0, 0), (0, 1, 0)), ((0, y0 + tw, 0), (0, 1, 0))]
    cloth = K.shell(t, "GEO-saddle", lambda p: inside(p) and not at_edge(p), m["silk"], 0.03, 0.025, planes)
    trim = K.shell(t, "GEO-saddle_trim", lambda p: inside(p) and at_edge(p), m["trim"], 0.04, 0.025, planes)
    tree = K.bvh_of(trim)
    bp = bmesh.new()
    for s in (-1, 1):
        for k in range(4):
            z = z0 + 0.06 + (z1 - z0 - 0.12) * k / 3
            p, n = K.surface(tree, (0, y0 + tw * 0.5, z), (s, 0, 0))
            K.sphere(bp, p + n * 0.018, 0.022, 8, 6)
    studs = K.obj_from_bm("GEO-saddle_studs", bp, m["pearl"])
    return [cloth, trim, studs]


def girth(m, t, body):
    """The sash in the slot colour as her girth, round the barrel behind the forelegs and
    over the saddle-cloth, knotted on her left side with two tails that sway."""
    z0, z1, edge = -0.1, 0.0, 0.022
    planes = [((0, 0, z), (0, 0, 1)) for z in (z0 - edge, z0, z1, z1 + edge)]
    band = K.shell(t, "GEO-sash", lambda p: z0 < p.z < z1 and p.y > 0.62, m["sash"], 0.055, 0.028, planes)
    edge_ob = K.shell(t, "GEO-sash_edge", lambda p: (z0 - edge < p.z < z0 or z1 < p.z < z1 + edge) and p.y > 0.62,
                      m["sash_dark"], 0.06, 0.028, planes)
    tree = K.bvh_of(t)
    zm = (z0 + z1) * 0.5
    p, n = K.surface(tree, (0, 0.92, zm), (-1, -0.1, 0))
    knot_at = p + n * 0.08
    bm = bmesh.new()
    K.disc(bm, knot_at, n, (0.08, 0.07, 0.055), 12, 8)
    for s in (-1, 1):
        K.disc(bm, knot_at + Vector((0.01, 0.02, s * 0.08)), n, (0.07, 0.05, 0.03))
    knot = K.obj_from_bm("GEO-sash_knot", bm, m["sash"])
    pivot = K.empty("wiggle_sash", knot_at + Vector((-0.02, -0.04, 0)), body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((-0.01, -0.05, k * 0.035))
        K.ribbon(bt, [o, o + Vector((-0.03, -0.13, k * 0.025)), o + Vector((-0.02, -0.27, k * 0.05))],
                 [0.075, 0.085, 0.095], normal_hint=(-1, 0, 0), thick=0.02)
    tails = K.obj_from_bm("GEO-sash_tails", bt, m["sash"])
    return [band, edge_ob, knot], pivot, tails


def build(variant):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still, on = [], {}
    still += saddle_cloth(m, t)
    sash_parts, sash_pivot, sash_tails = girth(m, t, body)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += K.split_by_material(t, prefix="GEO-torso")
    head_paint(m, h)
    head_parts = K.split_by_material(h, prefix="GEO-head")
    still += head_parts
    tree = K.bvh_of(*head_parts)
    still.append(nostrils(m, tree))
    ear_obs = ears(m)
    still += ear_obs
    hp, horn_parts, horn_root, horn_tip = horn(m, body)
    on[hp] = horn_parts
    # The rainbow mane and tail: blobs, occlusion, then the colours, then joined.
    mane_still, mane_swing, mane_pivot, mcols = mane(m, body)
    tp, tail_obs, tcols = tail(m, body)
    wrists = {}
    for side in (-1, 1):
        sd = "l" if side < 0 else "r"  # the fighter's left is -X
        pivot, parts, hoof = limb(m, f"arm_{sd}", Vector((side * LEG_X, LEG_TOP, FORE_Z)), body, False, m["gold"])
        on[pivot] = parts
        wrists[f"wrist_{sd}"] = (hoof, pivot)
        lp, lparts, _ = limb(m, f"leg_{sd}", Vector((side * LEG_X, LEG_TOP + 0.04, HIND_Z)), body, True)
        on[lp] = lparts
    # Eyes (FighterFace builds them on these anchors) and the lashes off them.
    spread, up, size = 0.4, 0.2, 0.25
    out = M.eye_out(tree, C, HR, spread, up, size)
    face = M.face_rig({"c": K.r3(C), "hr": HR, "spread": spread, "up": up, "size": size, "out": round(out, 4),
                       "iris": "8a55c9", "tilt": [-0.12, 0.22], "brow_up": 0.25, "brow_w": 0.85, "lid": 0.0,
                       "lid_mat": "fur_coat", "skin": "fur_coat", "brow": "lash", "glint": 1.6})
    still.append(lashes(m, face))
    gl_bm = glitter(m, mane_still + mane_swing, 14, 3)
    tl_bm = glitter(m, tail_obs, 8, 5)
    # Sparkles twinkling round the horn (a wiggle that turns them about it).
    sp_pivot = K.empty("wiggle_sparkle", horn_root + HORN_AXIS * 0.3, hp)
    bs = bmesh.new()
    for k, (az, dist, el, sz) in enumerate(((60, 0.17, 0.1, 0.055), (200, 0.19, 0.22, 0.045), (310, 0.15, -0.1, 0.04))):
        a = math.radians(az)
        o = horn_root + HORN_AXIS * (0.3 + el) + Vector((math.cos(a), 0, math.sin(a))) * dist
        star(bs, o, Vector((math.cos(a) * 0.3, 0.4, -1)), sz, 0.014, k * 0.4)
    sparkles = K.obj_from_bm("GEO-sparkles", bs, m["pearl"])
    on[sp_pivot] = [sparkles]

    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    for ob in mane_still:
        K.hang(ob, body)
    for ob in mane_swing:
        K.hang(ob, mane_pivot)
    for ob in tail_obs:
        K.hang(ob, tp)
    M.attach_points(body, (0, 1.06, 0.0), C, wrists)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=H)
    # Rainbow into the locks' vertex colour, then join
    # each group into one mesh.
    for ob in mane_still + mane_swing + tail_obs:
        base = lin((mcols | tcols)[ob.name])
        tint(ob, lambda p, base=base: base)
    mane_a = join("GEO-mane", mane_still, m["mane"])
    K.hang(mane_a, body)
    mane_b = join("GEO-mane_back", mane_swing, m["mane"])
    K.hang(mane_b, mane_pivot)
    tail_ob = join("GEO-tail", tail_obs, m["mane"])
    K.hang(tail_ob, tp)
    glit = K.obj_from_bm("GEO-glitter", gl_bm, m["pearl"])
    K.hang(glit, body)
    tglit = K.obj_from_bm("GEO-tail_glitter", tl_bm, m["pearl"])
    K.hang(tglit, tp)
    for ob in (glit, tglit):
        col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        ob.data.color_attributes.active_color = col
        ob.data.color_attributes.render_color_index = ob.data.color_attributes.active_color_index

    mouth_n = dir_(0, -0.42)
    mp, _ = K.surface(tree, C + Vector((0, -0.3, -0.42)) * HK, mouth_n)
    top = max((o.matrix_world @ v.co).z for o in head_parts + ear_obs for v in o.data.vertices)
    tip_g = horn_root + HORN_AXIS * HORN_LEN
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(top, 4),
        "horn_top": round(tip_g.y, 4),
        "sash_built": True,
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r", "horn"],
        "quadruped": {"arm_l": "foreleg_l", "arm_r": "foreleg_r", "leg_l": "hindleg_l", "leg_r": "hindleg_r",
                      "club": "horn"},
        "rig_meta": {"horn": {"tip": K.r3(tip_g - horn_root), "axis": K.r3(HORN_AXIS), "length": HORN_LEN}},
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "wiggles": {
            "wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
            "wiggle_tail": {"axis": [0, 1, 0], "amp": 0.3, "speed": 1.6, "kind": "sway"},
            "wiggle_mane": {"axis": [0, 0, 1], "amp": 0.08, "speed": 1.3, "kind": "sway"},
            "wiggle_sparkle": {"axis": K.r3(HORN_AXIS), "amp": 0.6, "speed": 0.9, "kind": "sway"},
        },
        "fur": ["fur_coat", "muzzle", "silk", "trim"],
        "flat": [],
        "face": face,
        "mouth": {"p": K.r3(mp + mouth_n * 0.004), "n": K.r3(mouth_n), "w": round(HR * 0.3, 4),
                  "lip": "muzzle", "tongue": "e8798f", "rest": "smile"},
        "prance": prance_spec(),
    }
    return body, rig


def prance_spec():
    """Her walk for FighterMotion (an animation follow-up: the game's walk is procedural).
    A proposed ANIMAL_GAITS entry in its own terms (style "trot": arm_* are her forelegs and
    swing in diagonal pairs with the hind legs), a PERSONAS entry, and a note."""
    return {
        "gait": {"style": "trot", "reach": [0.7, 0.85], "lift": [0.75, 0.9], "duty": [0.42, 0.32],
                 "bob": [0.1, 0.16], "squash": [0.05, 0.08], "roll": [0.03, 0.03], "shift": [0.02, 0.02],
                 "lean": [-0.05, 0.0], "arm": [1.1, 1.2], "out": 0.0, "twist": [0.06, 0.05], "spread": 1.0,
                 "turn": 0.0},
        "persona": {"low": 0.0, "wide": 0.0, "stagger": 0.0, "lean": -0.06, "guard": [0.0, 0.0, 0.0],
                    "club": [0.0, 0.0], "bounce": [0.015, 2.2], "sway": 0.04, "tempo": 0.95, "spring": 1.3},
        "trot": "diagonal pairs: leg_l with arm_r, leg_r with arm_l; forelegs lift high (up to 1.1 rad "
                "forward, +0.2 m) with a hang at the top, hind legs lower (0.6 rad, +0.1 m); two bounces "
                "a cycle with a flight between, chin up, tail and mane bouncing. prance_frame() in "
                "art/blender/fighters/unicorn.py has the exact numbers.",
        "note": "Walks ~15% faster (Prance): the cycle's cadence follows ground speed, so the same stride "
                "just runs quicker.",
    }


# --- Key poses and the trot (review renders and the .blend action) ----------------------

def _pin(theta, foot):
    """The body offset that keeps foot (Godot space) where it is when the body pitches by
    theta about the origin (rearing on the hind hooves, dipping on the fore)."""
    y, z = foot
    return (0.0, y - (y * math.cos(theta) - z * math.sin(theta)), z - (y * math.sin(theta) + z * math.cos(theta)))


def review_poses():
    """[(name, label, {"body": (off, rot, scl, pivot), "legs": {pivot: (rot, dpos)}})], in
    FighterAnim's terms (arm_* are the forelegs)."""
    rear = 0.72
    thrust = -0.3
    return [
        ("stand", "standing: chin up, a front hoof raised, dainty",
         {"body": ((0, 0, 0), (0.03, 0.12, 0), (1, 1, 1), 0.0),
          "legs": {"arm_r": ((0.7, 0, 0), (0, 0.1, -0.04)), "leg_l": ((0.08, 0, 0), (0, 0, 0))}}),
        ("thrust", "Swing: horn thrust (head down, lunging, hind legs driving)",
         {"body": (tuple(a + b for a, b in zip(_pin(thrust, (0.06, -0.4)), (0, 0, -0.32))), (thrust, 0, 0), (1, 1, 1), 0.0),
          "legs": {"arm_l": ((0.55 + thrust, 0, 0), (0, 0, 0)), "arm_r": ((0.35 + thrust, 0, 0), (0, 0, 0)),
                   "leg_l": ((-0.6 - thrust, 0, 0), (0, 0, 0)), "leg_r": ((-0.4 - thrust, 0, 0), (0, 0, 0))}}),
        ("toss", "Combo: the head toss",
         {"body": ((0, 0.05, 0), (0.2, -0.45, -0.12), (1, 1, 1), 0.9),
          "legs": {"arm_l": ((0.5, 0, 0.2), (0, 0.08, 0)), "leg_r": ((-0.25, 0, 0), (0, 0, 0))}}),
        ("rear", "Horn Beam telegraph: rearing up",
         {"body": (_pin(rear, (0.06, 0.38)), (rear, 0, 0), (1, 1, 1), 0.0),
          "legs": {"arm_l": ((1.4, 0, 0), (0, 0, 0)), "arm_r": ((0.8, 0, 0), (0, 0, 0)),
                   "leg_l": ((-rear + 0.1, 0, 0), (0, 0, 0)), "leg_r": ((-rear - 0.1, 0, 0), (0, 0, 0))}}),
        ("victory", "victory: the diva pose, chin high, a hoof up, tail flicked",
         {"body": ((0, 0.02, 0), (0.12, 0.5, 0.06), (1, 1, 1), 0.9),
          "legs": {"arm_l": ((1.2, 0, -0.15), (0, 0.16, -0.06)), "leg_r": ((0.15, 0, 0), (0, 0, 0))},
          "wiggles": {"wiggle_tail": (0.2, 0.5, 0.0)}}),
    ]


def prance_frame(t):
    """The high-stepping trot at cycle time t (0..1): body off/rot/scale and pivot turns,
    Godot space. Diagonal pairs: leg_l with arm_r (first half), leg_r with arm_l."""
    c = math.cos(2 * math.pi * t)

    def swing(ph, up, lift, back):
        u = (t + ph) % 1.0
        if u < 0.5:  # in the air: lift, reach forward, hang a moment at the top
            k = math.sin(math.pi * u / 0.5) ** 0.7
            return ((up * k - back * (1 - k) * (0.5 - u) * 2, 0.0, 0.0), (0.0, lift * k, -0.04 * k))
        k = (u - 0.5) / 0.5  # planted: the body passes over it, it ends pushed back
        return ((back * (0.4 - 1.2 * k) * 0.8, 0.0, 0.0), (0.0, 0.0, 0.0))
    legs = {"leg_l": swing(0.0, 0.6, 0.1, 0.35), "arm_r": swing(0.0, 1.1, 0.2, 0.3),
            "leg_r": swing(0.5, 0.6, 0.1, 0.35), "arm_l": swing(0.5, 1.1, 0.2, 0.3)}
    bounce = abs(math.sin(2 * math.pi * t))  # two bounces a cycle (one per diagonal pair)
    land = (1 - bounce) ** 3
    body_off = (0.0, 0.15 * bounce ** 0.8 - 0.02, 0.0)
    body_rot = (0.05 + 0.03 * bounce, 0.03 * math.sin(2 * math.pi * t), 0.03 * math.sin(2 * math.pi * t))
    scl = (1.0 + 0.03 * land, 1.0 - 0.05 * land, 1.0 + 0.03 * land)
    return {"body": (body_off, body_rot, scl, 1.0), "legs": legs,
            "wiggles": {"wiggle_tail": (0.25 * c, 0.2 * c, 0.0), "wiggle_mane": (0.0, 0.0, 0.1 * c)}}


def build_club():
    """No held Club: the horn is her Club. The loader needs a "Club" node, so this one is
    bare: its grip and tip empties along -Z to exactly reach, and no geometry."""
    root = K.empty("Club", (0, 0, 0))
    K.empty("grip", (0, 0, -0.12), root)
    K.empty("tip", (0, 0, -M.REACH), root)
    return root, {"reach": M.REACH, "held": False, "horn": "horn", "horn_tip": "horn_tip",
                  "horn_axis": K.r3(HORN_AXIS), "horn_length": HORN_LEN}
