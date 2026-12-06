"""Iron Horn, the rhino ("Iron horn. Iron hide. Iron will."), and a stand-in pillar Club.

The same stern armoured temple guard as the code model (client.gd _build_rhino),
rebuilt cute-but-heroic: a big round head with a broad snout, the great front horn
bound with iron bands and a small one behind it, ears poking out under a bronze
helmet with a gold rim and a red plume that sways, bright determined eyes under
strong brows and a proud little smile. Red lacquered armour: a lamellar vest
trimmed in gold with the polished heart-mirror on the chest, studded pauldrons,
skirt plates under the belt, bronze cuffs, and thick-hided legs with big nails.

The detailers (detail-heavy) add the fine accessories and the real Club on the
attach points torso, head, wrist_l, wrist_r (Body) and grip (Club).
"""

import math

import bmesh
from mathutils import Vector, Matrix, Euler

import tiger_kit as K
import heavy_parts as P
from heavy_parts import R, H, dir_

ANIMAL = "rhino"
VARIANTS = ["guard"]

REACH = 2.3
ARM_LEN = 0.36
C = Vector((0.0, 1.6, -0.1))    # head centre
HR = 0.6                        # head radius
SC = Vector((0.0, C.y - 0.2, C.z - 0.48))  # snout centre


def materials():
    return {
        "hide": K.mat("hide", "9c9288"),
        "fold": K.mat("hide_fold", "837a72"),
        "pad": K.mat("hide_pad", "6e6560", 0.7),
        "horn": K.mat("horn", "f1e7d0", 0.5),
        "nail": K.mat("nail", "4c4541", 0.5),
        "iron": K.mat("iron", "5b616b", 0.35),
        "bronze": K.mat("bronze", "c08f48", 0.35),
        "gold": K.mat("gold", "e6bd52", 0.3),
        "lacquer": K.mat("lacquer", "a3302a", 0.45),
        "plume": K.mat("plume", "c9332c", 0.9),
        "belly": K.mat("hide_belly", "c9bfb2"),
        "lacq_fold": K.mat("lacquer_fold", "7f2420", 0.5),
        "ear": K.mat("ear_inner", "d39b93", 0.7),
        "sash": K.mat("sash", "e8574b"),
        "sash_dark": K.mat("sash_dark", "ae4138"),
    }


def torso(m):
    def build(bm):
        K.ellipsoid(bm, (0, 0.8, 0.03), (0.74, 0.76, 0.66))
        K.ellipsoid(bm, (0, 0.72, -0.12), (0.62, 0.52, 0.56))
        K.ellipsoid(bm, (0, 0.5, 0.05), (0.72, 0.36, 0.63))
        K.ellipsoid(bm, (0, 1.18, 0.04), (0.72, 0.36, 0.54))
        K.ellipsoid(bm, (0, 1.36, -0.02), (0.42, 0.22, 0.38))
    return K.blob("GEO-torso", build, voxel=0.022, smooth=7, faces=1000, material=m["hide"])


def head(m):
    def build(bm):
        K.ellipsoid(bm, C, (0.6, 0.56, 0.58))
        for s in (-1, 1):
            K.ellipsoid(bm, C + Vector((s * 0.32, -0.22, -0.2)), (0.28, 0.25, 0.27))   # full cheeks
            K.ellipsoid(bm, C + Vector((s * 0.2, 0.17, -0.42)), (0.17, 0.08, 0.11))   # a stern brow ridge
        K.ellipsoid(bm, SC, (0.34, 0.27, 0.3))                                          # the broad snout
        K.ellipsoid(bm, SC + Vector((0, -0.12, 0.06)), (0.25, 0.14, 0.24))              # chin
    return K.blob("GEO-head", build, voxel=0.016, smooth=8, faces=1500, material=m["hide"])


def horn_pts(base, length, lean, curl):
    """A horn's spine from base: up and forward by lean (radians from vertical),
    curling back by curl toward the tip."""
    pts = []
    for i in range(7):
        u = i / 6
        a = lean - curl * u * u
        pts.append(Vector(base) + Vector((0, math.cos(a), -math.sin(a))) * length * u)
    return pts


def horns(m, head_ob):
    tree = K.bvh_of(head_ob)
    out = []
    bh = bmesh.new()
    p, _ = K.surface(tree, SC, dir_(0, 0.5))
    front = horn_pts(p - Vector((0, 0.04, -0.02)), 0.48, 0.72, 0.55)
    K.chain(bh, front, [0.15, 0.13, 0.11, 0.085, 0.06, 0.035, 0.01], step=0.4, segs=14, rings=8)
    p2, _ = K.surface(tree, C, dir_(0, 0.42))
    back = horn_pts(p2 - Vector((0, 0.03, 0)), 0.2, 0.45, 0.25)
    K.chain(bh, back, [0.085, 0.075, 0.06, 0.045, 0.03, 0.018, 0.006], step=0.4, segs=12, rings=8)
    hob = K.blob("GEO-horns", lambda bm: bm.from_mesh(_tmp_mesh(bh)), voxel=0.012, smooth=3, faces=700,
                 material=m["horn"])
    out.append(hob)
    # Two iron bands round the front horn.
    bands = bmesh.new()
    for u, rad in ((0.2, 0.135), (0.42, 0.112)):
        i = u * 6
        a, b = front[int(i)], front[int(i) + 1]
        at = a.lerp(b, i - int(i))
        d = (b - a).normalized()
        q = Vector((0, 0, 1)).rotation_difference(d)
        sub = bmesh.new()
        K.lathe(sub, -0.028, 0.028, lambda t, rad=rad: rad + 0.014, sides=16, rings=1, caps=True)
        sub.transform(Matrix.Translation(at) @ q.to_matrix().to_4x4())
        me = _tmp_mesh(sub)
        bands.from_mesh(me)
    out.append(K.obj_from_bm("GEO-horn_bands", bands, m["iron"]))
    return out, max(pt.y for pt in front)


_tmps = []


def _tmp_mesh(bm):
    import bpy
    me = bpy.data.meshes.new("_tmp")
    bm.to_mesh(me)
    bm.free()
    _tmps.append(me)
    return me


def nostrils(m, head_ob):
    tree = K.bvh_of(head_ob)
    bm = bmesh.new()
    for s in (-1, 1):
        p, n = K.surface(tree, SC, dir_(s * 0.42, 0.05))
        K.disc(bm, p + n * 0.005, n, (0.035, 0.05, 0.02), 10, 5)
    return K.obj_from_bm("GEO-nostrils", bm, m["nail"])


def helmet(m, head_ob, body):
    """A bronze helmet over the back and top of the head, rimmed gold, a red plume on top."""
    hc = C + Vector((0, 0.3, 0.05))
    nrm = Vector((0, 1, 0.55)).normalized()   # the rim plane leans back: the brow stays bare

    def side(p):
        return (p - hc).dot(nrm)

    planes = [(hc + nrm * d, nrm) for d in (0.0, 0.07)]
    shell = K.shell(head_ob, "GEO-helmet", lambda p: side(p) > 0.07 and p.y > C.y - 0.15, m["bronze"], 0.02, 0.05,
                    planes)
    rim = K.shell(head_ob, "GEO-helmet_rim", lambda p: 0.0 < side(p) < 0.07 and p.y > C.y - 0.15, m["gold"], 0.03,
                  0.05, planes)
    tree = K.bvh_of(head_ob)
    top, n = K.surface(tree, C, (0, 1, 0.45))
    bs = bmesh.new()
    K.lathe(bs, 0.0, 0.14, lambda t: 0.07 - 0.025 * t, sides=12, rings=2, caps=True)
    bs.transform(Matrix.Translation(top + n * 0.03) @ Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4())
    socket = K.obj_from_bm("GEO-plume_socket", bs, m["gold"])
    at = top + n * 0.17
    pivot = K.empty("wiggle_plume", at, body)

    def build(bm):
        K.chain(bm, [at, at + Vector((0, 0.1, 0.08)), at + Vector((0, 0.08, 0.28)), at + Vector((0, -0.05, 0.42))],
                [0.09, 0.12, 0.1, 0.05], step=0.35, segs=12, rings=8)
        for k in (-1, 1):
            K.chain(bm, [at + Vector((0, 0.06, 0.12)), at + Vector((k * 0.1, 0.0, 0.32))], [0.06, 0.02], step=0.4,
                    segs=10, rings=6)
    plume = K.blob("GEO-plume", build, voxel=0.014, smooth=4, faces=500, material=m["plume"])
    return [shell, rim, socket], pivot, plume, (at + Vector((0, 0.15, 0))).y


def ears(m):
    be, bi = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        base = C + Vector((s * 0.4, 0.36, 0.12))
        d = Vector((s * 0.7, 0.75, 0.1)).normalized()
        K.chain(be, [base, base + d * 0.14, base + d * 0.24], [0.1, 0.08, 0.02], step=0.4, segs=12, rings=8)
        n = Vector((s * 0.2, 0.1, -1)).normalized()
        K.disc(bi, base + d * 0.12 + n * 0.06, n, (0.045, 0.08, 0.02), 10, 5)
    ear = K.blob("GEO-ears", lambda bm: bm.from_mesh(_tmp_mesh(be)), voxel=0.012, smooth=3, faces=300,
                 material=m["hide"])
    return ear, K.obj_from_bm("GEO-ear_inner", bi, m["ear"])


def armour(m, t):
    """The red lacquered lamellar vest trimmed gold, the heart-mirror, the pauldrons."""
    parts = P.wrap_vest(m, t, "lacquer", "gold", 0.78, v_top=1.5, v_half=0.16, v_slope=1.3, tw=0.05, name="armour")
    # Lamellar rows: thin gold lines across the vest's back and sides.
    tree = K.bvh_of(t)
    chest = Vector((0, 1.0, 0))
    p, n = K.surface(tree, chest, (0, 0.05, -1))
    bm, bg = bmesh.new(), bmesh.new()
    K.lathe(bm, 0.0, 0.05, lambda tt: 0.27, sides=24, rings=1, caps=True)
    bm.transform(Matrix.Translation(p + n * 0.07) @ Vector((0, 0, -1)).rotation_difference(n).to_matrix().to_4x4())
    mirror = K.obj_from_bm("GEO-mirror", bm, m["bronze"])
    rot = Matrix.Translation(p + n * 0.1) @ Vector((0, 0, -1)).rotation_difference(n).to_matrix().to_4x4()
    sub = bmesh.new()
    K.lathe(sub, -0.03, 0.03, lambda tt: 0.29 + 0.02 * math.sin(math.pi * tt), sides=24, rings=3, caps=False)
    sub.transform(rot)
    bg.from_mesh(_tmp_mesh(sub))
    K.disc(bg, p + n * 0.13, n, (0.06, 0.06, 0.03), 12, 6)
    mirror_rim = K.obj_from_bm("GEO-mirror_rim", bg, m["gold"])
    parts += [mirror, mirror_rim]
    bp, bs = bmesh.new(), bmesh.new()
    for s in (-1, 1):
        at = Vector((s * 0.62, 1.3, 0.02))
        P.rbox(bp, at, (0.27, 0.12, 0.33), 0.55, 14, 8, rot=(0, 0, -0.45 * s))
        P.rbox(bp, at + Vector((s * 0.1, -0.13, 0)), (0.24, 0.1, 0.3), 0.55, 14, 8, rot=(0, 0, -0.75 * s))
        for dz in (-0.18, 0.0, 0.18):
            K.sphere(bs, at + Vector((s * 0.02, 0.14, dz)), 0.04, 8, 5)
    parts.append(K.obj_from_bm("GEO-pauldrons", bp, m["lacquer"]))
    parts.append(K.obj_from_bm("GEO-studs", bs, m["gold"]))
    return parts


def skirt(m, t):
    """Lacquered plates hanging from under the belt, each edged with gold."""
    tree = K.bvh_of(t)
    bp, bg = bmesh.new(), bmesh.new()
    for i in range(7):
        a = (i - 3) * 0.48
        d = Vector((math.sin(a), 0, -math.cos(a)))
        p, n = K.surface(tree, (0, 0.5, 0), d)
        at = p + n * 0.05
        rot = (-0.2, -a, 0)
        P.rbox(bp, at, (0.15, 0.14, 0.025), 0.4, 10, 6, rot=rot)
        P.rbox(bg, at + Vector((0, -0.13, 0)) + n * 0.02, (0.155, 0.02, 0.03), 0.4, 8, 4, rot=rot)
    return [K.obj_from_bm("GEO-skirt", bp, m["lacquer"]), K.obj_from_bm("GEO-skirt_trim", bg, m["gold"])]


def build(variant="guard"):
    m = materials()
    body = K.empty("Body", (0, 0, 0))
    t = torso(m)
    h = head(m)
    still = [h, nostrils(m, h)]
    on = {}
    hs, horn_top = horns(m, h)
    still += hs
    hl, plume_pivot, plume, plume_top = helmet(m, h, body)
    still += hl
    on[plume_pivot] = [plume]
    e, ei = ears(m)
    still += [e, ei]
    sash_parts, sash_pivot, sash_tails = P.sash(m, t, body, 0.6, 0.76, knot_x=-0.34)
    still += sash_parts
    on[sash_pivot] = [sash_tails]
    still += armour(m, t)
    still += skirt(m, t)
    still.append(t)
    wrists = {}
    for side in (-1, 1):
        pivot, obs, paw, down = P.arm(m, side, body, ARM_LEN, "hide", "pad", "nail", thick=1.05)
        pv_at, _ = P.arm_frame(side, ARM_LEN)
        reach = H * ARM_LEN * P.ARM_K
        obs.append(P.band_on(obs[0], f"GEO-cuff_{'l' if side < 0 else 'r'}", m["bronze"], pv_at + down * reach * 0.68,
                             down, 0.07, off=0.012, thick=0.03))
        on[pivot] = obs
        wrists[side] = (pivot, paw - down * 0.2)
        hip = Vector((side * R * 0.5, R * 0.6, -R * 0.2))
        foot = Vector((side * 0.37, 0.18, -0.2))
        lp, lobs, _, _ = P.leg(m, side, body, hip, foot, "fold", "pad", toe_mat="nail", foot_r=(0.25, 0.18, 0.3),
                               thick=1.08)
        on[lp] = lobs
    P.attach("torso", (0, 1.0, 0), body)
    P.attach("head", Vector((0, C.y - 0.5, C.z)) + (C - Vector((0, C.y - 0.5, C.z))) * P.HEAD_K, body)
    for side, (pv, at) in wrists.items():
        P.attach("wrist_l" if side < 0 else "wrist_r", at, pv)
    # More body: a pale belly plate under the armour's V, a tail with a tuft, folds in the skirt cloth.
    tree_t = K.bvh_of(t)
    pb, nb = K.surface(tree_t, (0, 1.0, 0), (0, 0.1, -1))
    bb = bmesh.new()
    K.disc(bb, pb + nb * 0.012 + Vector((0, -0.12, 0)), nb, (0.3, 0.42, 0.03), 18, 8)
    still.append(K.obj_from_bm("GEO-belly", bb, m["belly"]))
    still += P.tail(m, "hide", "GEO-tail", (0, 0.5, 0.6), (0, -0.4, 1), 0.2, 0.05, "nail", 0.09)
    still.append(P.folds(m, t, "lacq_fold", "GEO-armour_folds", 1.1, 0.84, (1.9, 2.5, -1.9, -2.5, 3.14), off=0.06))
    # A bigger, cuter head: everything on it scaled up about the neck.
    head_parts = [h] + [o for o in still if o.name.startswith(("GEO-nostrils", "GEO-horn", "GEO-helmet", "GEO-plume",
                                                               "GEO-ear"))] + list(on[plume_pivot]) + [plume_pivot]
    hp = Vector((0, C.y - 0.5, C.z))
    P.scale_about(head_parts, hp, P.HEAD_K)
    c2 = hp + (C - hp) * P.HEAD_K
    hr2 = HR * P.HEAD_K
    sc2 = hp + (SC - hp) * P.HEAD_K
    horn_top = hp.y + (horn_top - hp.y) * P.HEAD_K
    plume_top = hp.y + (plume_top - hp.y) * P.HEAD_K
    P.finish(body, still, on, H)
    import bpy
    for me in _tmps:
        if me.users == 0:
            bpy.data.meshes.remove(me)
    _tmps.clear()

    tree = K.bvh_of(h)
    spread, up, size = 0.31, 0.17, 0.152
    p, _ = K.surface(tree, c2, dir_(spread, up))
    out = ((p - c2).length - size * hr2 * 0.22) / hr2  # set into the face, not bulging
    mn = dir_(0, -0.5)
    mp, _ = K.surface(tree, sc2, mn)
    rig = {
        "animal": ANIMAL, "variant": variant,
        "r": R, "h": H, "head_top": round(max(horn_top, plume_top), 4),
        "sash_built": True,
        "no_shadow": ["GEO-horn"],
        "rig": ["arm_l", "arm_r", "leg_l", "leg_r"],
        "attach": ["torso", "head", "wrist_l", "wrist_r"],
        "wiggles": {"wiggle_sash": {"axis": [0, 0, 1], "amp": 0.12, "speed": 1.7, "kind": "sway"},
                    "wiggle_plume": {"axis": [1, 0, 0], "amp": 0.12, "speed": 1.6, "kind": "sway"}},
        "fur": [n for n in ("hide", "hide_fold", "hide_pad", "lacquer", "plume", "ear_inner")
                if n in [x.name for x in K._mats.values()]],
        "flat": [],
        "face": {"c": K.r3(c2), "hr": round(hr2, 4), "spread": spread, "up": up, "size": size, "out": round(out, 4),
                 "look": [0.0, 0.0], "aim": [0.0, 2.3, -6.0], "round": 0.88, "glint": 1.4, "tilt": [0.18, 0.18], "brow_up": -0.1,
                 "brow_w": 1.3, "lid": 0.0, "lid_roll": 0.1, "iris": "3f6e8c", "lid_mat": "hide",
                 "skin": "hide", "brow": "nail"},
        "mouth": {"p": K.r3(mp + mn * 0.004), "n": K.r3(mn), "w": round(0.26 * P.HEAD_K, 4),
                  "lip": "hide", "tongue": "d9737a", "rest": "smile"},
    }
    return body, rig


# --- Club: a stand-in temple pillar (detail-heavy makes the real one) -----------------

def build_club():
    stone = K.mat("stone", "cfc7b6", 0.85)
    groove = K.mat("stone_dark", "9a9183", 0.85)
    bronze = K.mat("club_bronze", "c08f48", 0.35)
    root = K.empty("Club", (0, 0, 0))
    K.empty("grip", (0, 0, 0), root)
    cap = 0.22
    bs, bg, bb = bmesh.new(), bmesh.new(), bmesh.new()
    K.lathe(bs, 0.06, -(REACH - cap), lambda t: 0.12 + 0.012 * t + 0.006 * math.cos(t * math.pi * 16), sides=12,
            rings=24, caps=True)
    P.rbox(bs, (0, 0, -(REACH - cap * 0.5)), (0.2, 0.2, cap * 0.5), 0.3, 16, 10)
    K.lathe(bg, -(REACH - cap) + 0.05, -(REACH - cap) - 0.01, lambda t: 0.17, sides=12, rings=1, caps=True)
    K.lathe(bb, 0.07, -0.34, lambda t: 0.14, sides=12, rings=2, caps=True)
    K.lathe(bb, -0.5, -0.56, lambda t: 0.142, sides=12, rings=1, caps=False)
    parts = [K.obj_from_bm("GEO-pillar", bs, stone), K.obj_from_bm("GEO-pillar_ring", bg, groove),
             K.obj_from_bm("GEO-pillar_grip", bb, bronze)]
    for o in parts:
        K.hang(o, root)
    K.bake_ao(parts, rays=12, dist=0.2, floor=0.85)
    return root, {"reach": REACH}
