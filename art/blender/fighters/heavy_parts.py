"""Shared body parts for the Heavy Fighters (bear, rhino, elephant), built the same
way as Master Bao (panda.py, the pipeline's reference): soft voxel-remeshed blobs,
cloth shells that hug them, pivots where the code models put theirs.

Heavy numbers from Rules: radius 0.7, height 1.4 + r * 1.2 = 2.24. All positions in
Godot space (see tiger_kit): metres, +Y up, front -Z, right +X.
"""

import math

import bmesh
from mathutils import Vector, Matrix

import tiger_kit as K

R = 0.7
H = 1.4 + R * 1.2  # 2.24
ARM_K = 0.8       # paws this far down the code arm (0.96 there): shorter, cuter arms
HEAD_K = 1.1      # heads scaled up this much about the neck (HEAD_PIVOT)


def dir_(x, y):
    """Like ModelKit.dir: a unit vector on the front of a sphere, x right, y up."""
    return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))


def arm_frame(side, length=0.36):
    """The code model's arm (client.gd _arms): its shoulder pivot and the unit
    vector down the arm."""
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def attach(name, pos, parent):
    """A bare attach point for the detailers' parts (acc_* glbs): never rotated."""
    return K.empty(name, pos, parent)


def arm(m, side, body, length=0.36, mat="coat", pad="pad", claw=None, thick=1.0, knuckles=3,
        name_suffix=""):
    """A chunky arm on its shoulder pivot (arm_l / arm_r), a mitt paw with pads on
    the palm, and optional claws. Returns (pivot, [meshes], paw centre, down)."""
    pivot_at, down = arm_frame(side, length)
    tag = "l" if side < 0 else "r"
    pivot = K.empty("arm_" + tag, pivot_at, body)
    reach = H * length * ARM_K
    q = pivot_at + down * reach
    fwd = Vector((0, 0, -1))

    def build(bm):
        elbow = pivot_at + down * reach * 0.55 + fwd * 0.03
        K.chain(bm, [pivot_at + down * 0.02, elbow, q], [0.21 * thick, 0.18 * thick, 0.19 * thick], step=0.3)
        K.ellipsoid(bm, q + down * 0.02, (0.205 * thick, 0.195 * thick, 0.215 * thick))
        for k in range(knuckles):
            u = k - (knuckles - 1) / 2
            K.sphere(bm, q + down * 0.12 + fwd * 0.1 + Vector((u * 0.07, 0, 0)), 0.075 * thick, 12, 8)
        # A soft tuft of fur at the elbow.
        out = Vector((side, 0, 0.6)).normalized()
        el = pivot_at + down * reach * 0.5
        for k, ln in enumerate((0.12, 0.09)):
            K.chain(bm, [el + out * 0.1, el + out * (0.15 + ln) + down * (0.06 + k * 0.05) + Vector((0, 0, 0.05))],
                    [0.06, 0.02], step=0.4, segs=10, rings=6)

    ob = K.blob(f"GEO-arm_{tag}{name_suffix}", build, voxel=0.016, smooth=5, faces=520, material=m[mat])
    out = [ob]
    tree = K.bvh_of(ob)
    bm = bmesh.new()
    palm_dir = Vector((-side * 0.75, -0.35, 0.2)).normalized()
    p, n = K.surface(tree, q, palm_dir)
    K.disc(bm, p + n * 0.004, n, (0.085, 0.07, 0.022), 10, 5)
    for k in (-1, 0, 1):
        d = (down * 0.9 + fwd * 0.55 + Vector((k * 0.32, 0, 0)) + Vector((-side * 0.3, 0, 0))).normalized()
        p, n = K.surface(tree, q + Vector((k * 0.05, 0, 0)), d)
        K.disc(bm, p + n * 0.003, n, (0.036, 0.03, 0.014), 8, 4)
    out.append(K.obj_from_bm(f"GEO-paw_pads_{tag}", bm, m[pad]))
    if claw is not None:
        bc = bmesh.new()
        for k in (-1, 0, 1):
            base = q + down * 0.16 + fwd * 0.13 + Vector((k * 0.07, 0, 0))
            p, n = K.surface(tree, base, (fwd * 0.8 + down * 0.6).normalized())
            K.tube(bc, p - n * 0.01, p + n * 0.05 + down * 0.035, 0.022, 0.004, 6)
        out.append(K.obj_from_bm(f"GEO-claws_{tag}", bc, m[claw]))
    return pivot, out, q, down


def leg(m, side, body, hip, foot, mat="coat", pad="pad", toe_mat=None, toes=3, foot_r=(0.25, 0.19, 0.31),
        thick=1.0, pads=True, toe_size=0.09):
    """A short sturdy leg on its hip pivot (leg_l / leg_r) and a round foot, with
    sole pads (seen when he flops) and optional toenails in toe_mat."""
    hip = Vector(hip)
    foot = Vector(foot)
    tag = "l" if hip.x < 0 else "r"
    pivot = K.empty("leg_" + tag, hip, body)
    yaw = -side * 0.25
    toe_dir = Vector((-math.sin(yaw), 0, -math.cos(yaw)))
    side_dir = Vector((-toe_dir.z, 0, toe_dir.x))

    def build(bm):
        K.chain(bm, [hip + Vector((0, 0.05, 0.03)), foot + Vector((0, 0.1, 0.06))], [0.25 * thick, 0.23 * thick],
                step=0.3)
        K.ellipsoid(bm, foot, foot_r, (0, yaw, 0))
        if toe_mat is None:
            for k in range(toes):
                u = k - (toes - 1) / 2
                K.sphere(bm, foot + toe_dir * 0.25 + side_dir * (u * 0.1) + Vector((0, -0.04, 0)), toe_size, 12, 8)

    ob = K.blob(f"GEO-leg_{tag}", build, voxel=0.016, smooth=5, faces=440, material=m[mat])
    out = [ob]
    tree = K.bvh_of(ob)
    if pads:
        bm = bmesh.new()
        p, n = K.surface(tree, foot - toe_dir * 0.02, Vector((0, -1, 0.25)))
        K.disc(bm, p + n * 0.003, n, (0.12, 0.13, 0.02), 12, 6)
        for k in (-1, 0, 1):
            d = (toe_dir * 0.75 + Vector((0, -0.7, 0)) + side_dir * k * 0.28).normalized()
            p, n = K.surface(tree, foot + toe_dir * 0.18 + side_dir * k * 0.09, d)
            K.disc(bm, p + n * 0.003, n, (0.045, 0.04, 0.015), 10, 6)
        out.append(K.obj_from_bm(f"GEO-sole_pads_{tag}", bm, m[pad]))
    if toe_mat is not None:
        bt = bmesh.new()
        for k in range(toes):
            u = k - (toes - 1) / 2
            d = (toe_dir + side_dir * u * 0.45 + Vector((0, -0.15, 0))).normalized()
            p, n = K.surface(tree, foot + Vector((0, -0.02, 0)), d)
            K.disc(bt, p + n * 0.012, n, (0.075 * thick, 0.06 * thick, 0.035), 12, 6)
        out.append(K.obj_from_bm(f"GEO-toenails_{tag}", bt, m[toe_mat]))
    return pivot, out, foot, toe_dir


def sash(m, torso_ob, body, y0, y1, edge=0.035, knot_x=-0.34, off=0.018, tails=0.3):
    """The belt in the slot colour (materials sash / sash_dark, recoloured by the
    game): a band piped darker at its edges, a knot at the front-left with two
    tails on wiggle_sash. Returns ([still meshes], pivot, tails mesh)."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (y0 - edge, y0, y1, y1 + edge)]
    band = K.shell(torso_ob, "GEO-sash", lambda p: y0 < p.y < y1, m["sash"], off, 0.03, planes)
    rim = K.shell(torso_ob, "GEO-sash_edge", lambda p: y0 - edge < p.y < y0 or y1 < p.y < y1 + edge,
                  m["sash_dark"], off + 0.008, 0.03, planes)
    tree = K.bvh_of(torso_ob)
    yc = (y0 + y1) * 0.5
    p, n = K.surface(tree, (knot_x, yc, 0), (0, 0, -1))
    knot_at = p + n * 0.07
    bm = bmesh.new()
    K.disc(bm, knot_at, n, (0.12, 0.1, 0.075), 12, 8)
    for s in (-1, 1):
        K.disc(bm, knot_at + Vector((s * 0.12, 0.02, 0.02)), n, (0.1, 0.07, 0.04))
    knot = K.obj_from_bm("GEO-sash_knot", bm, m["sash"])
    pivot = K.empty("wiggle_sash", knot_at + Vector((0, -0.04, -0.02)), body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.05, -0.05, -0.01))
        K.ribbon(bt, [o, o + Vector((k * 0.03, -tails * 0.47, -0.03)), o + Vector((k * 0.06, -tails, -0.02))],
                 [0.1, 0.11, 0.13], normal_hint=(0, 0, -1), thick=0.025)
    tail_ob = K.obj_from_bm("GEO-sash_tails", bt, m["sash"])
    return [band, rim, knot], pivot, tail_ob


def wrap_vest(m, torso_ob, cloth, trim, y_bottom, v_top=1.3, v_half=0.1, v_slope=0.6875, tw=0.05,
              hem=0.055, off=0.02, thick=0.035, name="vest"):
    """A sleeveless kung-fu vest over the torso, open in a V at the front, trimmed
    round the V and along its hem."""
    nr = Vector((1, v_slope, 0)).normalized()
    nl = Vector((-1, v_slope, 0)).normalized()
    pr, pl = Vector((v_half, v_top, 0)), Vector((-v_half, v_top, 0))

    def edge(p):
        return min((p - pr).dot(nr), (p - pl).dot(nl)) if p.z < 0 else 9.0

    def opening(p):
        return p.z < 0 and (p - pr).dot(nr) < 0 and (p - pl).dot(nl) < 0

    planes = [(pr, nr), (pl, nl), (pr + nr * tw, nr), (pl + nl * tw, nl), ((0, y_bottom, 0), (0, 1, 0)),
              ((0, y_bottom + hem, 0), (0, 1, 0))]

    def inside(p):
        return p.y > y_bottom and not opening(p)

    body = K.shell(torso_ob, f"GEO-{name}", lambda p: inside(p) and p.y > y_bottom + hem and not (0 <= edge(p) < tw),
                   m[cloth], off, thick, planes)
    tr = K.shell(torso_ob, f"GEO-{name}_trim",
                 lambda p: inside(p) and (p.y < y_bottom + hem or 0 <= edge(p) < tw), m[trim], off + 0.008, thick,
                 planes)
    return [body, tr]


def toggles(m, torso_ob, mat, ys, v_top=1.3, v_half=0.1, v_slope=0.6875, tw=0.05, name="frogs"):
    """Frog-button toggles across the vest's V at the heights ys."""
    tree = K.bvh_of(torso_ob)
    bm = bmesh.new()
    for y in ys:
        x = v_half + v_slope * (v_top - y) + tw * 0.5
        pts = []
        for k in range(7):
            u = -1 + 2 * k / 6
            p, n = K.surface(tree, (0, y, 0), (u * x, 0, -0.62))
            pts.append(p + n * 0.05)
        for i in range(len(pts) - 1):
            K.tube(bm, pts[i], pts[i + 1], 0.022, 0.022, 6)
        for u in (-1, 1):
            K.sphere(bm, pts[0 if u < 0 else -1], 0.04, 8, 5)
    return K.obj_from_bm(f"GEO-{name}", bm, m[mat])


def band_on(src, name, mat, centre, nrm, half, off=0.012, thick=0.025, keep=None):
    """A band of cloth round src between two parallel planes (a cuff, a headband)."""
    centre, nrm = Vector(centre), Vector(nrm).normalized()
    planes = [(centre + nrm * d, nrm) for d in (-half, half)]

    def k(p):
        return abs((p - centre).dot(nrm)) < half and (keep is None or keep(p))

    return K.shell(src, name, k, mat, off, thick, planes)


def tuft_chain(bm, root, d, length, rad, count=3, spread=0.5):
    """A little flame-shaped tuft of fur (a few tapering spikes) at root pointing along d."""
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    for i in range(count):
        u = (i - (count - 1) / 2) * spread
        tip = root + (d + side * u * 0.6).normalized() * length * (1.0 - 0.25 * abs(u))
        K.chain(bm, [root, root.lerp(tip, 0.55) + d * 0.01, tip], [rad, rad * 0.6, rad * 0.15], step=0.45, segs=10,
                rings=6)


def finish(body, still, on, height):
    """Hangs the parts on the Body or their pivots and bakes the occlusion."""
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=height)
    return meshes


def rbox(bm, centre, half, power=0.3, segs=20, rings=12, rot=(0, 0, 0)):
    """A rounded box (a superellipsoid): half sizes half, corners rounder as power grows to 1."""
    from mathutils import Euler, Matrix
    sub = bmesh.new()
    bmesh.ops.create_uvsphere(sub, u_segments=segs, v_segments=rings, radius=1.0)
    for v in sub.verts:
        v.co = Vector(tuple(math.copysign(abs(c) ** power, c) * h for c, h in zip(v.co, half)))
    sub.transform(Matrix.Translation(Vector(centre)) @ Euler(rot, "XYZ").to_matrix().to_4x4())
    me = __import__("bpy").data.meshes.new("_rbox")
    sub.to_mesh(me)
    sub.free()
    bm.from_mesh(me)
    __import__("bpy").data.meshes.remove(me)


def scale_about(objs, centre, k):
    """Scales world-placed objects (meshes built at the body origin, or empties)
    about centre (Godot space) by k: a bigger, cuter head with all it carries."""
    import bpy
    cb = K.to_b(Vector(centre))
    m = Matrix.Translation(cb) @ Matrix.Scale(k, 4) @ Matrix.Translation(-cb)
    for ob in objs:
        if ob.type == "MESH":
            ob.data.transform(m @ ob.matrix_world)
            ob.matrix_world = Matrix()
        else:
            ob.matrix_world = Matrix.Translation(m @ ob.matrix_world.translation)
            if "godot_pos" in ob:
                ob["godot_pos"] = list(B2G_point(ob.matrix_world.translation))
    bpy.context.view_layer.update()


def B2G_point(p):
    return (K.B2G @ Vector(p).to_4d()).to_3d()


def folds(m, src, mat, name, y0, y1, angles, off=0.05, rad=0.016, wobble=0.04):
    """Soft cloth folds: shallow creases running down a garment over src, at the
    given angles round the body (0 is straight ahead, -Z), from y0 down to y1."""
    tree = K.bvh_of(src)
    bm = bmesh.new()
    for a in angles:
        pts = []
        for i in range(6):
            u = i / 5
            y = y0 + (y1 - y0) * u
            aa = a + wobble * math.sin(u * math.pi * 1.5 + a * 3)
            p, n = K.surface(tree, (0, y, 0), (math.sin(aa), 0, -math.cos(aa)))
            pts.append(p + n * off)
        for i in range(len(pts) - 1):
            r0 = rad * (0.4 + 0.6 * math.sin(math.pi * (0.1 + 0.8 * i / 5)))
            r1 = rad * (0.4 + 0.6 * math.sin(math.pi * (0.1 + 0.8 * (i + 1) / 5)))
            K.tube(bm, pts[i], pts[i + 1], r0, r1, 6)
    return K.obj_from_bm(name, bm, m[mat])


def tail(m, mat, name, root, d, length, rad, tuft_mat=None, tuft_len=0.0):
    """A short tail from root along d (Godot space), soft, with an optional tuft."""
    d = Vector(d).normalized()
    root = Vector(root)

    def build(bm):
        K.chain(bm, [root, root + d * length * 0.5 + Vector((0, -0.02, 0)), root + d * length],
                [rad, rad * 0.8, rad * 0.55], step=0.35, segs=12, rings=8)
    out = [K.blob(name, build, voxel=0.012, smooth=4, faces=220, material=m[mat])]
    if tuft_mat is not None:
        bt = bmesh.new()
        tuft_chain(bt, root + d * length * 0.95, d + Vector((0, -0.6, 0)), tuft_len, rad * 0.7, 3, 0.5)
        out.append(K.blob(name + "_tuft", lambda bm: bm.from_mesh(_mesh(bt)), voxel=0.01, smooth=3, faces=200,
                          material=m[tuft_mat]))
    return out


def _mesh(bm):
    import bpy
    me = bpy.data.meshes.new("_tmp")
    bm.to_mesh(me)
    bm.free()
    return me
