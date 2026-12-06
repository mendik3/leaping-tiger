"""Shared pieces for the medium Fighters (Tig-Hu, Xiao Wukong, Lady Lotus, Roo-Roo).

The medium archetype from Rules: radius 0.55, height 1.4 + r * 1.2 = 2.06, reach 1.9.
Pivots sit where the code models (client.gd _arms, _legs, the crane's wings and
legs, the kangaroo's elbows and feet) put them, so FighterAnim and ShowcasePose move
them exactly as before. Built with tiger_kit; positions in Godot space.

Attach points for the detailers' parts (assets/fighters/parts/<animal>_acc.glb):
empties "torso" and "head" on the Body, "wrist_l" / "wrist_r" under the arm (or wing)
pivots, and "grip" on the Club. They carry no geometry.
"""

import math

import bmesh
from mathutils import Vector

import tiger_kit as K

R = 0.55
H = 1.4 + R * 1.2  # 2.06
REACH = 1.9


def dir_(x, y):
    return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))


def arm_frame(side, length=0.36):
    """client.gd _arms: the shoulder pivot and the unit vector down the arm."""
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def tuft(bm, base, direction, length, rad, n=3, spread=0.35, droop=0.0):
    """A soft fan of fur spikes from base along direction: chains tapering to a point."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 1, 0)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    for k in range(n):
        u = 0.0 if n == 1 else (k / (n - 1)) * 2 - 1
        dd = (d + side * u * spread).normalized()
        ln = length * (1.0 - 0.25 * abs(u))
        tip = Vector(base) + dd * ln + Vector((0, -droop * ln, 0))
        mid = Vector(base) + dd * ln * 0.5 + Vector((0, -droop * ln * 0.2, 0))
        K.chain(bm, [base, mid, tip], [rad, rad * 0.6, rad * 0.22], step=0.4, segs=10, rings=6)


def strip(tree, samples, lift=0.008, thick=0.0):
    """A painted band on a surface (stripes, markings): samples [(origin, direction, width)],
    each cast onto the surface; returns a bmesh (Godot space)."""
    bm = bmesh.new()
    pts, nrms = [], []
    for o, d, _w in samples:
        p, n = K.surface(tree, o, d)
        pts.append(Vector(p))
        nrms.append(Vector(n).normalized())
    left, right = [], []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        sd = t.cross(nrms[i]).normalized()
        w = samples[i][2] * 0.5
        left.append(bm.verts.new(p + sd * w + nrms[i] * lift))
        right.append(bm.verts.new(p - sd * w + nrms[i] * lift))
    for i in range(len(pts) - 1):
        f = bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))
        f.normal_update()
        if f.normal.dot(nrms[i]) < 0:
            f.normal_flip()
    if thick > 0:
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
    return bm


def merge_bms(bms):
    out = bmesh.new()
    for b in bms:
        me = K.bpy.data.meshes.new("_m")
        b.to_mesh(me)
        b.free()
        out.from_mesh(me)
        K.bpy.data.meshes.remove(me)
    return out


def sash(m, torso_ob, body, y0, y1, knot_x=-0.26, edge=0.03):
    """The belt in the slot colour, piped darker, knotted at the front-left with two
    tails that sway (pivot wiggle_sash), like the panda's."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (y0 - edge, y0, y1, y1 + edge)]
    band = K.shell(torso_ob, "GEO-sash", lambda p: y0 < p.y < y1, m["sash"], 0.02, 0.03, planes)
    edge_ob = K.shell(torso_ob, "GEO-sash_edge", lambda p: y0 - edge < p.y < y0 or y1 < p.y < y1 + edge,
                      m["sash_dark"], 0.028, 0.03, planes)
    tree = K.bvh_of(torso_ob)
    ym = (y0 + y1) * 0.5
    p, n = K.surface(tree, (knot_x, ym, 0), (0, 0, -1))
    knot_at = p + n * 0.06
    bm = bmesh.new()
    K.disc(bm, knot_at, n, (0.1, 0.085, 0.065), 12, 8)
    for s in (-1, 1):
        K.disc(bm, knot_at + Vector((s * 0.1, 0.02, 0.02)), n, (0.085, 0.06, 0.035))
    knot = K.obj_from_bm("GEO-sash_knot", bm, m["sash"])
    pivot = K.empty("wiggle_sash", knot_at + Vector((0, -0.04, -0.02)), body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.045, -0.05, -0.01))
        K.ribbon(bt, [o, o + Vector((k * 0.025, -0.13, -0.03)), o + Vector((k * 0.05, -0.27, -0.02))],
                 [0.085, 0.095, 0.11], normal_hint=(0, 0, -1), thick=0.022)
    tails = K.obj_from_bm("GEO-sash_tails", bt, m["sash"])
    return [band, edge_ob, knot], pivot, tails


def attach_points(body, chest, head_c, wrists):
    """Empties for the detailers' parts: torso, head and the wrists (under their pivots)."""
    out = {"torso": K.empty("torso", chest, body), "head": K.empty("head", head_c, body)}
    for name, (at, pivot) in wrists.items():
        out[name] = K.empty(name, at, pivot)
    return out


def eye_out(tree, c, hr, spread, up, size=0.0, sink=0.2):
    """How far out (in hr) the eye anchors sit: on the sculpted face, sunk by sink eye
    sizes so FighterFace's lids tuck into the head rather than float over it."""
    p, _ = K.surface(tree, c, dir_(spread, up))
    return ((p - Vector(c)).length + 0.004) / hr - sink * size


# --- Placeholder Clubs (the detailers make the real ones) ---------------------------

def club(kind, reach=REACH):
    """A simple stand-in Club along -Z from the grip (z = +0.06) to exactly -reach, so the
    review sheets read; the detailers' <animal>_club.glb replaces it. Returns (root, info)."""
    root = K.empty("Club", (0, 0, 0))
    K.empty("grip", (0, 0, -0.12), root)
    parts = []
    grip_m = K.mat("grip", "e9dcc0", 0.9)
    bw = bmesh.new()
    K.lathe(bw, 0.06, -0.3, lambda t: 0.05, sides=10, rings=2)
    parts.append(K.obj_from_bm("GEO-grip", bw, grip_m))
    if kind == "driver":
        shaft = K.mat("shaft", "c8ccd2", 0.35)
        head_m = K.mat("club_head", "2c2c34", 0.4)
        b = bmesh.new()
        K.lathe(b, -0.28, -reach + 0.14, lambda t: 0.028 - 0.012 * t, sides=10, rings=3)
        parts.append(K.obj_from_bm("GEO-shaft", b, shaft))
        b = bmesh.new()
        K.ellipsoid(b, (0.06, -0.02, -reach + 0.1), (0.13, 0.08, 0.1), segs=16, rings=10)
        parts.append(K.obj_from_bm("GEO-club_head", b, head_m))
    elif kind == "staff":
        wood = K.mat("staff", "b5462f", 0.6)
        gold = K.mat("staff_gold", "e3b44a", 0.35)
        b = bmesh.new()
        K.lathe(b, 0.12, -reach + 0.12, lambda t: 0.045, sides=10, rings=2)
        parts.append(K.obj_from_bm("GEO-staff", b, wood))
        b = bmesh.new()
        for z0, z1 in ((0.2, 0.06), (-reach + 0.16, -reach)):
            K.lathe(b, z0, z1, lambda t: 0.06, sides=10, rings=1)
        parts.append(K.obj_from_bm("GEO-staff_caps", b, gold))
    elif kind == "rod":
        cane = K.mat("rod", "c9a865", 0.6)
        reel = K.mat("reel", "3d6f8f", 0.5)
        b = bmesh.new()
        K.lathe(b, -0.28, -reach, lambda t: 0.03 - 0.022 * t, sides=8, rings=4)
        parts.append(K.obj_from_bm("GEO-rod", b, cane))
        b = bmesh.new()
        K.lathe(b, -0.05, -0.15, lambda t: 0.07, sides=12, rings=1, offset=(0, 0.07, 0))
        parts.append(K.obj_from_bm("GEO-reel", b, reel))
    elif kind == "cricket_bat":
        willow = K.mat("willow", "e8cf98", 0.7)
        b = bmesh.new()
        K.lathe(b, -0.28, -0.6, lambda t: 0.04, sides=10, rings=1)
        bmesh.ops.create_cube(b, size=1.0, matrix=K.Matrix.Translation((0, 0, -0.6 - (reach - 0.6) * 0.5))
                              @ K.Matrix.Diagonal((0.2, 0.06, reach - 0.6, 1)))
        parts.append(K.obj_from_bm("GEO-bat", b, willow, smooth=False))
    for o in parts:
        K.hang(o, root)
    for o in parts:
        col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        o.data.color_attributes.active_color = col
    return root, {"reach": reach, "placeholder": True}


def patch(tree, c, n0, rx, ry, lift=0.005, rings=4, segs=20, roll=0.0, shape=None):
    """A soft-edged marking that follows a surface (a face mask, a belly patch): an ellipse
    rx across by ry up round the direction n0 from c, every vertex cast onto the surface.
    shape(a) scales the radius at angle a (0 = up, clockwise looking at it). Returns a bmesh."""
    bm = bmesh.new()
    n0 = Vector(n0).normalized()
    right = n0.cross(Vector((0, 1, 0)))
    if right.length < 1e-4:
        right = Vector((1, 0, 0))
    right.normalize()
    up = right.cross(n0).normalized()
    if roll:
        q = K.Quaternion(n0, roll)
        right, up = q @ right, q @ up
    c = Vector(c)
    dist = 1.0
    grid = []
    for i in range(rings + 1):
        rf = i / rings
        row = []
        for j in range(segs if i else 1):
            a = 2 * math.pi * j / segs
            k = shape(a) if shape else 1.0
            off = (up * math.cos(a) * ry + right * math.sin(a) * rx) * k * rf
            p, nrm = K.surface(tree, c, (n0 * dist + off).normalized())
            row.append(bm.verts.new(Vector(p) + Vector(nrm) * lift))
        grid.append(row)
    for j in range(segs):
        bm.faces.new((grid[0][0], grid[1][j], grid[1][(j + 1) % segs]))
    for i in range(1, rings):
        for j in range(segs):
            bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][(j + 1) % segs], grid[i][(j + 1) % segs]))
    bm.normal_update()
    for f in bm.faces:
        if f.normal.dot(f.calc_center_median() - c) < 0:
            f.normal_flip()
    return bm


def folds(ob, centre, count=9, amp=0.012, axis=(0, 1, 0), fade=None, phase=0.0):
    """Soft cloth folds on a shell (trousers, a skirt, a vest's hem): its vertices pushed in
    and out round axis through centre, count waves to the turn; fade(p) in 0..1 scales them
    (1 where the cloth hangs free)."""
    bm = K.godot_bm(ob)
    ax = Vector(axis).normalized()
    c = Vector(centre)
    ref = Vector((1, 0, 0)) if abs(ax.x) < 0.9 else Vector((0, 0, 1))
    u = (ref - ax * ref.dot(ax)).normalized()
    v = ax.cross(u)
    for vert in bm.verts:
        d = vert.co - c
        a = math.atan2(d.dot(v), d.dot(u))
        radial = d - ax * d.dot(ax)
        if radial.length < 1e-6:
            continue
        k = fade(vert.co) if fade else 1.0
        vert.co += radial.normalized() * amp * k * math.sin(count * a + phase)
    K.write_godot_bm(ob, bm)


def pads(tree, spots, name, material, lift=0.004):
    """Pads on paws and soles (and toe beans): spots [(origin, direction, (across, along))]."""
    bm = bmesh.new()
    for o, d, (a, b) in spots:
        p, n = K.surface(tree, o, d)
        K.disc(bm, Vector(p) + Vector(n) * lift, n, (a, b, min(a, b) * 0.3), 12, 6)
    return K.obj_from_bm(name, bm, material)


def face_rig(face, aim_y=2.4):
    """The shared eye look for the mediums (the panda's notes): big round sparkly eyes that
    look at the camera, lids up."""
    face.setdefault("round", 0.88)
    face.setdefault("glint", 1.4)
    face["look"] = [0.0, 0.0]
    face["aim"] = [0.0, aim_y, -6.0]
    return face


def scale_about(ob, centre, k):
    """Scales an object's mesh about a point (Godot space): a bigger head without re-placing
    every primitive."""
    bm = K.godot_bm(ob)
    c = Vector(centre)
    for v in bm.verts:
        v.co = c + (v.co - c) * k
    K.write_godot_bm(ob, bm)


def _bm_to_mesh(bm):
    """A bmesh as a throwaway mesh (to feed K.blob's build from a prepared bmesh)."""
    me = K.bpy.data.meshes.new("_t")
    bm.to_mesh(me)
    bm.free()
    return me
