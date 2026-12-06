"""Shared bits for the Light Fighters' builds (rabbit, mouse, frog, duck), on top of
tiger_kit and its conventions (Godot space, pivots never rotated, one material
per mesh, AO in COLOR_0). Nothing here changes a convention; it only saves
repeating the same arm frame, sash and attach sockets four times.

Light archetype (Rules): radius 0.45, height 1.4 + r * 1.2 = 1.94, reach 1.6.
"""

import math
import bmesh
from mathutils import Vector, Matrix

import tiger_kit as K

R = 0.45
H = 1.4 + R * 1.2  # 1.94
REACH = 1.6


def dir_(x, y):
    return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))


def arm_frame(side, length):
    """The code model's arm (client.gd _arms): its shoulder pivot and the unit vector
    down the arm. The paw sits h * length * 0.96 down it (FighterDetail._paw_at)."""
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def oriented(bm, centre, y_dir, radii, z_hint=(0, 0, -1), segs=16, rings=10):
    """An ellipsoid whose own Y runs along y_dir and Z toward z_hint (made square
    to it): radii (across, along, thickness)."""
    y = Vector(y_dir).normalized()
    z = Vector(z_hint)
    z = (z - y * z.dot(y)).normalized()
    x = y.cross(z).normalized()
    rot = Matrix((x, y, z)).transposed().to_4x4()
    m = Matrix.Translation(Vector(centre)) @ rot @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def flat_chain(bm, pts, widths, thick, z_hint=(0, 0, -1), step=0.5, segs=14, rings=8):
    """Flat ellipsoids overlapping along a polyline, thin toward z_hint: ears,
    feathers, petals. widths per point; thick a fraction of the width."""
    pts = [Vector(p) for p in pts]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        wa, wb = widths[min(i, len(widths) - 1)], widths[min(i + 1, len(widths) - 1)]
        d = b - a
        n = max(1, int(d.length / (min(wa, wb) * step)))
        for k in range(n + 1):
            t = k / n
            w = wa + (wb - wa) * t
            oriented(bm, a.lerp(b, t), d, (w, max(w, d.length / n) * 0.9, w * thick), z_hint, segs, rings)


def tuft(bm, base, direction, length, rad, count=3, spread=0.5, z_hint=(0, 1, 0)):
    """A soft tuft of fur: count tapering points fanned about direction."""
    d = Vector(direction).normalized()
    side = d.cross(Vector(z_hint)).normalized()
    if side.length < 0.1:
        side = d.cross(Vector((1, 0, 0))).normalized()
    for k in range(count):
        u = (k - (count - 1) * 0.5)
        dd = (d + side * u * spread).normalized()
        K.chain(bm, [Vector(base), Vector(base) + dd * length * (1.0 - 0.15 * abs(u))], [rad, rad * 0.25], step=0.3,
                segs=10, rings=6)


def sash(m, torso_ob, body, y0, y1, edge=0.03, knot_x=-0.17, tail_len=0.26, offset=0.016):
    """The belt round torso_ob between heights y0 and y1, piped darker at its edges,
    knotted at the front-left with two tails on a wiggle pivot (the code model's
    "wiggle_sash" sway). Its materials "sash"/"sash_dark" take the slot colour."""
    planes = [((0, y, 0), (0, 1, 0)) for y in (y0 - edge, y0, y1, y1 + edge)]
    band = K.shell(torso_ob, "GEO-sash", lambda p: y0 < p.y < y1, m["sash"], offset, 0.026, planes)
    trim = K.shell(torso_ob, "GEO-sash_edge", lambda p: y0 - edge < p.y < y0 or y1 < p.y < y1 + edge, m["sash_dark"],
                   offset + 0.008, 0.026, planes)
    tree = K.bvh_of(torso_ob)
    ym = (y0 + y1) * 0.5
    p, n = K.surface(tree, (knot_x, ym, 0), (0, 0, -1))
    knot_at = p + n * 0.05
    bk = bmesh.new()
    K.disc(bk, knot_at, n, (0.075, 0.065, 0.05), 12, 8)
    for s in (-1, 1):
        K.disc(bk, knot_at + Vector((s * 0.075, 0.012, 0.012)), n, (0.065, 0.045, 0.028))
    knot = K.obj_from_bm("GEO-sash_knot", bk, m["sash"])
    pivot = K.empty("wiggle_sash", knot_at + Vector((0, -0.03, -0.01)), body)
    bt = bmesh.new()
    for k in (-1, 1):
        o = knot_at + Vector((k * 0.03, -0.03, -0.006))
        K.ribbon(bt, [o, o + Vector((k * 0.02, -tail_len * 0.45, -0.02)), o + Vector((k * 0.045, -tail_len, -0.012))],
                 [0.065, 0.072, 0.085], normal_hint=(0, 0, -1), thick=0.018)
    tails = K.obj_from_bm("GEO-sash_tails", bt, m["sash"])
    return [band, trim, knot], pivot, tails


def sockets(body, torso_at, head_at, wrists, head_parent=None):
    """Attach points for the detailers' accessory parts (assets/fighters/parts/
    <animal>_acc.glb): "socket_torso", "socket_head", and "socket_wrist_l/_r" under
    the arm pivots (wrists: {side: (pivot, point)}). Empties, no meshes."""
    K.empty("socket_torso", torso_at, body)
    K.empty("socket_head", head_at, head_parent or body)
    for side, (pivot, at) in wrists.items():
        if pivot is not None:
            K.empty(f"socket_wrist_{'l' if side < 0 else 'r'}", at, pivot)


def finish(body, still, on, height):
    """Hangs the meshes (still ones on the Body, the rest on their pivots) and bakes AO."""
    for ob in still:
        K.hang(ob, body)
    for pv, obs in on.items():
        for ob in obs:
            K.hang(ob, pv)
    meshes = [o for o in body.children_recursive if o.type == "MESH"]
    K.bake_ao(meshes, height=height)
    return meshes


def top_of(*objs):
    return max((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)


def grip_socket(root):
    """The Club's grip, where the paw closes (its origin), for the detailers' Club parts."""
    K.empty("socket_grip", (0, 0, 0), root)


def bm_blob(name, bm, material, voxel=0.01, smooth=3, faces=400):
    """K.blob over primitives already in a bmesh (built with surface rays first)."""
    import bpy

    def build(b):
        me = bpy.data.meshes.new("_tmp_bm")
        bm.to_mesh(me)
        bm.free()
        b.from_mesh(me)
        bpy.data.meshes.remove(me)
    return K.blob(name, build, voxel=voxel, smooth=smooth, faces=faces, material=material)


def grow(objs, empties, at, s):
    """Scales built parts (meshes still at the body origin) and pivot empties by s
    about the point at (Godot space): a bigger head without re-deriving every offset.
    Returns the function that maps a Godot-space point the same way (for anchors)."""
    pb = K.to_b(Vector(at))
    m = Matrix.Translation(pb) @ Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Translation(-pb)
    for o in objs:
        o.data.transform(m)
    for e in empties:
        if e.parent is not None and e.parent.name != "Body":
            e.location = e.location * s  # relative to a pivot that moves too
        else:
            e.location = pb + (e.location - pb) * s
        if "godot_pos" in e:
            e["godot_pos"] = list(Vector(at) + (Vector(e["godot_pos"]) - Vector(at)) * s)
    import bpy
    bpy.context.view_layer.update()
    return lambda p: Vector(at) + (Vector(p) - Vector(at)) * s


def surface_line(bm, tree, origins, direction, rad, lift=0.004, segs=8, rings=5):
    """A raised line on a surface (a crease, seam or stitch): each origin cast onto
    the surface along direction (from outside), chained."""
    pts = []
    for o in origins:
        p, n = K.surface(tree, o, direction)
        pts.append(p + n * lift)
    K.chain(bm, pts, [rad], step=0.6, segs=segs, rings=rings)
    return pts
