"""Shared helpers for the outfit-detail and Club builds (art/blender/parts/<animal>/build_parts.py).

Builds on the modeler's kit (tiger_kit): the repo's art/blender/tiger_kit.py when it
exists, else the snapshot in parts/_vendor/. Same conventions: every position is
in Godot space (metres, +Y up, the Fighter's front is -Z, its right +X), one
Principled material per colour named for what it is, one material per mesh,
baked occlusion in COLOR_0, the Club along -Z from its grip (the origin) to its
tip at exactly -reach.

Each animal's build_parts.py defines a SPEC module surface:
  ANIMAL, R, H, REACH
  materials()                 -> dict of materials
  proxy(m)                    -> list of mesh objects: a stand-in of today's code model
                                 (client.gd), for placing and reviewing only, never exported
  accessories(m, ctx)         -> list of (part name, pivot name, [objects])
  club(m, ctx)                -> list of (pivot name or None, [objects]) under the Club root
  PIVOTS                      -> {pivot name: Godot position} (where the game's pivots sit)
  CLUB_PIVOTS                 -> {pivot name: Godot position in the Club's frame}
  PARTS                       -> {part name: one line on the personality trait it shows}
  HELD                        -> (position, Godot euler) of the Club in the review pose
  CLOSEUPS                    -> [(label, target, yaw, pitch, dist)]

    blender -b --python art/blender/parts/<animal>/build_parts.py -- [--render <dir>]

exports assets/fighters/parts/<animal>_acc.glb (root "Body", the game's pivot
empties under it, acc_* meshes under those), <animal>_club.glb (root "Club"),
<animal>_acc.json (part -> pivot, triangles, materials, trait), saves the
.blend next to the script, and with --render writes the review sheets.
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
for _d in (os.path.join(REPO, "art", "blender"), os.path.join(HERE, "_vendor")):
    if os.path.exists(os.path.join(_d, "tiger_kit.py")):
        sys.path.insert(0, _d)
        break

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import tiger_kit as K  # noqa: E402

gv = K.gv
OUT_DIR = os.path.join(REPO, "assets", "fighters", "parts")

# Light archetype (Rules.ARCHETYPES["light"]): radius 0.45, reach 1.6; h = 1.4 + r * 1.2.
R = 0.45
H = 1.4 + R * 1.2
REACH = 1.6
CLUB_Y = H * 0.45

# --- Materials ----------------------------------------------------------------

_hexes = {}


def mat(name, hex_colour, rough=0.75):
    """K.mat, but a name always means one colour across every fighter (shared materials)."""
    if name in _hexes and _hexes[name] != hex_colour:
        raise ValueError(f"material {name} is {_hexes[name]}, not {hex_colour}")
    _hexes[name] = hex_colour
    return K.mat(name, hex_colour, rough)


def shared():
    """Materials every light fighter may use, with the same names and colours."""
    return {
        "gold": mat("metal_gold", "e3b44a", 0.35),
        "silver": mat("metal_silver", "d4d6dc", 0.3),
        "jade": mat("jade", "3fae7a", 0.35),
        "ink": mat("ink_dark", "1d1a1a", 0.6),
    }


# --- Frames and rotations ------------------------------------------------------------

def godot_euler(rot):
    """A Godot Node3D rotation (Euler YXZ: Z first, then X, then Y) as a matrix."""
    x, y, z = rot
    return (Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(z, 4, "Z"))


def frame(normal, up=(0, 1, 0)):
    """An orthonormal (right, up, n) facing along normal, up as near to up as it can:
    seen from outside (looking back along -n) right is to the viewer's right."""
    n = gv(normal).normalized()
    u = gv(up).normalized()
    if abs(n.dot(u)) > 0.98:
        u = Vector((0, 0, -1)) if abs(n.z) < 0.9 else Vector((0, 1, 0))
    right = u.cross(n).normalized()
    up2 = n.cross(right).normalized()
    return right, up2, n


def arm_frame(side, length=0.3):
    """client.gd _arms: the shoulder pivot of the arm on side (-1 left) and the unit
    vector down the arm."""
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def on_sphere(c, rad, x, y):
    """ModelKit.on: a point on the front of a sphere: x right, y up as fractions."""
    return gv(c) + dir_(x, y) * rad


def dir_(x, y):
    return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))


# --- Shapes (into a bmesh, Godot space) -------------------------------------------------

def slab(bm, pts, centre, normal, up=(0, 1, 0), thick=0.01, back=0.0, scale=1.0):
    """A flat 2D outline pts [(x, y)] lying on a surface at centre facing normal,
    raised thick along it (and sunk back behind): patches, badges, inlays."""
    right, u, n = frame(normal, up)
    c = gv(centre)
    front = [bm.verts.new(c + (right * x + u * y) * scale + n * thick) for x, y in pts]
    rear = [bm.verts.new(c + (right * x + u * y) * scale - n * back) for x, y in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(rear)))
    k = len(pts)
    for i in range(k):
        j = (i + 1) % k
        bm.faces.new((rear[i], rear[j], front[j], front[i]))


def ring_pts(rad, k=12, ry=None, phase=0.0):
    ry = rad if ry is None else ry
    return [(math.cos(phase + 2 * math.pi * i / k) * rad, math.sin(phase + 2 * math.pi * i / k) * ry) for i in range(k)]


def star_pts(r_out, r_in, points=5, phase=math.pi / 2):
    out = []
    for i in range(points * 2):
        a = phase + math.pi * i / points
        rr = r_out if i % 2 == 0 else r_in
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def flower_pts(rad, petals=5, k=30, depth=0.35, phase=math.pi / 2):
    """A blossom outline: petals rounded lobes (plum blossom, lotus from above)."""
    out = []
    for i in range(k):
        a = phase + 2 * math.pi * i / k
        rr = rad * (1 - depth + depth * abs(math.cos(petals * (a - phase) / 2)) ** 0.6)
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def bolt_pts(size):
    """A lightning bolt, pointing down, about size tall."""
    p = [(-0.12, 0.5), (0.22, 0.5), (0.04, 0.1), (0.24, 0.1), (-0.16, -0.5), (-0.02, -0.06), (-0.24, -0.06)]
    return [(x * size, y * size) for x, y in p]


def torus(bm, centre, axis, rad, tube, segs=16, sides=6, scale=(1, 1, 1), arc=(0.0, 2 * math.pi)):
    """A ring of radius rad round axis (tube thick). arc: a part of it (open ends capped flat)."""
    right, u, n = frame(axis)
    c = gv(centre)
    full = abs(arc[1] - arc[0] - 2 * math.pi) < 1e-6
    count = segs if full else segs + 1
    rings = []
    for i in range(count):
        a = arc[0] + (arc[1] - arc[0]) * i / segs
        d = right * math.cos(a) + u * math.sin(a)
        ring = []
        for s in range(sides):
            b = 2 * math.pi * s / sides
            p = d * (rad + tube * math.cos(b)) + n * tube * math.sin(b)
            p = Vector((p.x * scale[0], p.y * scale[1], p.z * scale[2]))
            ring.append(bm.verts.new(c + p))
        rings.append(ring)
    for i in range(segs):
        a, b = rings[i], rings[(i + 1) % count]
        for s in range(sides):
            bm.faces.new((a[s], a[(s + 1) % sides], b[(s + 1) % sides], b[s]))
    if not full:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def rev(bm, a, b, profile, sides=12, rings=8, caps=True, phase=0.0, ry=1.0, bump=None, up=(0, 1, 0)):
    """A surface of revolution from a to b: profile(t) is the radius at t in 0..1.
    ry squashes the section on its 'up' axis (flat ovals); bump(t, angle) scales
    the radius (pleats, flutes)."""
    a, b = gv(a), gv(b)
    d = b - a
    right, u, n = frame(d, up)
    rows = []
    for i in range(rings + 1):
        t = i / rings
        base = a + d * t
        rr = profile(t)
        row = []
        for s in range(sides):
            ang = phase + 2 * math.pi * s / sides
            k = bump(t, ang) if bump else 1.0
            row.append(bm.verts.new(base + (right * math.cos(ang) + u * math.sin(ang) * ry) * rr * k))
        rows.append(row)
    for i in range(rings):
        for s in range(sides):
            p, q = rows[i][s], rows[i][(s + 1) % sides]
            bm.faces.new((p, q, rows[i + 1][(s + 1) % sides], rows[i + 1][s]))
    if caps:
        for row, flip in ((rows[0], True), (rows[-1], False)):
            if profile(0 if flip else 1) <= 1e-5:
                continue
            bm.faces.new(list(reversed(row)) if flip else row)
    return rows


def box(bm, centre, size, rot=(0, 0, 0), basis=None):
    m = Matrix.Translation(gv(centre)) @ (basis.to_4x4() if basis is not None else godot_euler(rot)) @ \
        Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def oriented(normal, up=(0, 1, 0)):
    """A rotation turning +Z to normal and +Y toward up."""
    right, u, n = frame(normal, up)
    m = Matrix((right, u, n)).transposed()
    return m


def cone(bm, base, tip, r0, r1=0.0, sides=6):
    """A cone or frustum from base to tip (studs, spikes, fringe)."""
    base, tip = gv(base), gv(tip)
    d = tip - base
    m = Matrix.Translation(base + d * 0.5) @ oriented(d).to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=r0, radius2=r1,
                          depth=d.length, matrix=m)


def sphere(bm, c, rad, segs=8, rings=5, scale=(1, 1, 1), rot=(0, 0, 0)):
    m = Matrix.Translation(gv(c)) @ godot_euler(rot) @ Matrix.Diagonal((rad * scale[0], rad * scale[1], rad * scale[2], 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def oriented_sphere(bm, c, normal, radii, segs=8, rings=5, up=(0, 1, 0)):
    """An ellipsoid whose radii are (across, up, along normal)."""
    m = Matrix.Translation(gv(c)) @ oriented(normal, up).to_4x4() @ Matrix.Diagonal((*radii, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def tube_path(bm, pts, rad, sides=5):
    """A thin cord through pts (segments of K.tube)."""
    pts = [gv(p) for p in pts]
    for i in range(len(pts) - 1):
        K.tube(bm, pts[i], pts[i + 1], rad, rad, sides)


def tassel(bm_knot, bm_fringe, top, length, rad, down=(0, -1, 0)):
    """A wuxia tassel: a little knot bead at top, a cap, and a flared fringe below it."""
    d = gv(down).normalized()
    t = gv(top)
    sphere(bm_knot, t, rad * 0.85, 8, 5)
    cone(bm_fringe, t + d * rad * 0.6, t + d * (rad * 0.6 + length), rad * 0.45, rad * 1.05, 8)
    cone(bm_knot, t + d * rad * 0.55, t + d * rad * 1.15, rad * 0.62, rad * 0.62, 8)


def pan_knot(bm, centre, normal, size, up=(0, 1, 0)):
    """A flat Chinese knot (pan chang): a lozenge with four loops at its corners."""
    pts = [(0, size), (size, 0), (0, -size), (-size, 0)]
    slab(bm, pts, centre, normal, up, thick=size * 0.25, back=size * 0.05)
    right, u, n = frame(normal, up)
    for d in (right, -right, u, -u):
        oriented_sphere(bm, gv(centre) + d * size * 1.05, n, (size * 0.38, size * 0.38, size * 0.14), 6, 3, up)


def coin(bm_face, bm_hole, centre, normal, rad, thick, up=(0, 1, 0)):
    """A Chinese cash coin: a disc with a square hole (the hole as a dark inset)."""
    slab(bm_face, ring_pts(rad, 18), centre, normal, up, thick=thick * 0.5, back=thick * 0.5)
    hs = rad * 0.3
    slab(bm_hole, [(-hs, -hs), (hs, -hs), (hs, hs), (-hs, hs)], centre, normal, up, thick=thick * 0.55, back=thick * 0.55)


def sweep(bm, sections, closed=False, caps=True):
    """Joins a list of cross-sections (each a closed loop of points, same count) into
    a tube: collars, bands, hems that follow a path."""
    rows = [[bm.verts.new(gv(p)) for p in sec] for sec in sections]
    k = len(rows[0])
    n = len(rows) if closed else len(rows) - 1
    for i in range(n):
        a, b = rows[i], rows[(i + 1) % len(rows)]
        for s in range(k):
            bm.faces.new((a[s], a[(s + 1) % k], b[(s + 1) % k], b[s]))
    if caps and not closed:
        bm.faces.new(list(reversed(rows[0])))
        bm.faces.new(rows[-1])
    return rows


def capsule(bm, centre, rad, height, rot=(0, 0, 0), segs=14, rings=8):
    """A Godot CapsuleMesh (along its local Y, height at least 2 rad) as spheres, for blobs."""
    height = max(height, rad * 2)
    ax = godot_euler(rot).to_3x3() @ Vector((0, 1, 0))
    c = gv(centre)
    h = height / 2 - rad
    K.chain(bm, [c - ax * h, c + ax * h], [rad, rad], step=0.3, segs=segs, rings=rings)


def ell(bm, centre, radii, rot=(0, 0, 0), segs=18, rings=10):
    m = Matrix.Translation(gv(centre)) @ godot_euler(rot) @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def flatten(ob, lo, hi, axis=1):
    """Clamps an object's vertices to lo..hi on a Godot axis (flat faces on a pillowy blob)."""
    bm = K.godot_bm(ob)
    for v in bm.verts:
        c = v.co[axis]
        v.co[axis] = min(hi, max(lo, c))
    K.write_godot_bm(ob, bm)


def fit_far(ob, target, anchor):
    """Stretches an object along Z (about z = anchor) so its far end (min z) lands on target."""
    bm = K.godot_bm(ob)
    far = min(v.co.z for v in bm.verts)
    k = (target - anchor) / (far - anchor)
    for v in bm.verts:
        if v.co.z < anchor:
            v.co.z = anchor + (v.co.z - anchor) * k
    K.write_godot_bm(ob, bm)


def collar_section(a, y0, y1, r0, r1, thick, flare=0.0):
    """A cross-section of a band round the Y axis at angle a (0 = front, -Z): from
    (y0, r0) up to (y1, r1), thick, its top edge flaring out by flare."""
    d = Vector((math.sin(a), 0, -math.cos(a)))
    ym = (y0 + y1) * 0.5
    rm = (r0 + r1) * 0.5 + flare * 0.3
    pts = [(y0, r0), (ym, rm), (y1, r1 + flare)]
    outer = [d * r + Vector((0, y, 0)) for y, r in pts]
    inner = [d * (r - thick) + Vector((0, y, 0)) for y, r in reversed(pts)]
    return outer + inner


def slot_sash(material):
    """The game's own sash (default height and radius, in a stand-in slot colour) on the
    review stand-in, so nothing here covers it."""
    sy, sr = H * 0.32, R * 1.04
    return obj("PX-sash", lambda bm: rev(bm, (0, sy - 0.075, 0), (0, sy + 0.075, 0), lambda t: sr, sides=28, rings=1,
                                         up=(0, 0, -1)), material, smooth=True)


def eyes(c, hr, spread, up, size, white, ink, out=1.0):
    """Plain open eyes for the review stand-in (the game draws the real face)."""
    bw, bi = bmesh.new(), bmesh.new()
    for side in (-1, 1):
        n = dir_(side * spread, up)
        p = gv(c) + n * hr * out
        K.disc(bw, p, n, (hr * size, hr * size * 1.15, hr * size * 0.5), 14, 7)
        K.disc(bi, p + n * hr * size * 0.3, n, (hr * size * 0.6, hr * size * 0.7, hr * size * 0.3), 12, 6)
    return [K.obj_from_bm("PX-eyes", bw, white), K.obj_from_bm("PX-pupils", bi, ink)]


# --- Objects ---------------------------------------------------------------------------

def obj(name, build, material, smooth=False, recalc=True):
    """An object from build(bm), shaded flat by default (crisp, toy-like trims)."""
    bm = bmesh.new()
    build(bm)
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ob = K.obj_from_bm(name, bm, material, smooth=smooth)
    if not smooth:
        ob.data.shade_flat()
    return ob


def obj_bm(name, bm, material, smooth=False, recalc=True):
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ob = K.obj_from_bm(name, bm, material, smooth=smooth)
    if not smooth:
        ob.data.shade_flat()
    return ob


def auto_smooth(ob, angle=40):
    """Smooth shading with crisp edges past angle (rims, slabs)."""
    ob.data.shade_smooth()
    try:
        ob.data.shade_smooth_by_angle(angle=math.radians(angle)) if hasattr(ob.data, "shade_smooth_by_angle") else None
    except Exception:
        pass
    if hasattr(ob.data, "set_sharp_from_angle"):
        ob.data.set_sharp_from_angle(angle=math.radians(angle))
    return ob


def aim(direction, face=(0, 1, 0)):
    """A rotation that points a Club's -Z along direction, its +Y toward face."""
    zc = -gv(direction).normalized()
    f = gv(face)
    yc = (f - zc * f.dot(zc)).normalized()
    xc = yc.cross(zc).normalized()
    return Matrix((xc, yc, zc)).transposed().to_4x4()


def place(root, pos, rot):
    """Puts a root (built at the origin) at a Godot position and rotation (a Godot
    euler, or a matrix from aim())."""
    mg = Matrix.Translation(gv(pos)) @ (rot.to_4x4() if isinstance(rot, Matrix) else godot_euler(rot))
    root.matrix_world = K.G2B @ mg @ K.B2G
    bpy.context.view_layer.update()


def white_col(ob):
    col = ob.data.color_attributes.get("Col") or ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    ob.data.color_attributes.active_color = col


def meshes_under(root):
    return [o for o in [root] + list(root.children_recursive) if o.type == "MESH"]


# --- Build, export ----------------------------------------------------------------------

def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {}
    i = 0
    while i < len(a):
        if a[i].startswith("--"):
            v = a[i + 1] if i + 1 < len(a) and not a[i + 1].startswith("--") else True
            out[a[i][2:]] = v
            i += 2 if v is not True else 1
        else:
            i += 1
    return out


def build(spec, offset=None):
    """Builds spec's proxy, accessories and Club into the current scene. Returns a dict:
    body (root "Body"), club (root "Club"), proxy (root "Proxy"), parts, club_parts."""
    m = spec.materials()
    tag = f"_{spec.ANIMAL}" if offset is not None else ""
    proxy_root = K.empty(f"Proxy{tag}", (0, 0, 0))
    prox = spec.proxy(m)
    for o in prox:
        K.hang(o, proxy_root)
    body = K.empty(f"Body{tag}" if tag else "Body", (0, 0, 0))
    pivots = {"Body": body}
    for name, pos in spec.PIVOTS.items():
        pivots[name] = K.empty(name + tag, pos, body)
    ctx = {"proxy": prox, "pivots": pivots}
    parts = spec.accessories(m, ctx)
    for name, pv, obs in parts:
        for o in obs:
            K.hang(o, pivots[pv])
    club = K.empty(f"Club{tag}" if tag else "Club", (0, 0, 0))
    cpiv = {None: club}
    for name, pos in getattr(spec, "CLUB_PIVOTS", {}).items():
        cpiv[name] = K.empty(name + tag, pos, club)
    club_parts = spec.club(m, ctx)
    for pv, obs in club_parts:
        for o in obs:
            K.hang(o, cpiv[pv])
    acc_meshes = meshes_under(body)
    K.bake_ao(acc_meshes + meshes_under(proxy_root), rays=20, dist=0.3, floor=0.82, height=H)
    K.bake_ao(meshes_under(club), rays=16, dist=0.2, floor=0.8)
    return {"body": body, "club": club, "proxy": proxy_root, "parts": parts, "club_parts": club_parts, "m": m}


def manifest(spec, built):
    parts = {}
    for name, pv, obs in built["parts"]:
        t = sum(K.tris(o) for o in obs)
        parts[name] = {"pivot": pv, "tris": t, "meshes": sorted(o.name for o in obs),
                       "materials": sorted({o.data.materials[0].name for o in obs}),
                       "trait": spec.PARTS.get(name, "")}
        if name.startswith("prop_"):
            parts[name]["select_only"] = True
    club = {}
    for pv, obs in built["club_parts"]:
        for o in obs:
            club[o.name] = {"pivot": pv or "Club", "tris": K.tris(o), "material": o.data.materials[0].name}
    acc_tris = sum(p["tris"] for n, p in parts.items() if not n.startswith("prop_"))
    prop_tris = sum(p["tris"] for n, p in parts.items() if n.startswith("prop_"))
    club_tris = sum(c["tris"] for c in club.values())
    mats = sorted({o.data.materials[0].name for o in meshes_under(built["body"]) + meshes_under(built["club"])})
    return {
        "animal": spec.ANIMAL, "r": R, "h": H, "reach": REACH, "club_y": round(CLUB_Y, 4),
        "pivots": {k: K.r3(v) for k, v in spec.PIVOTS.items()},
        "club_pivots": {k: K.r3(v) for k, v in getattr(spec, "CLUB_PIVOTS", {}).items()},
        "club_grip": [0.0, 0.0, 0.0],
        "parts": parts, "club": club,
        "tris": {"accessories": acc_tris, "props": prop_tris, "club": club_tris},
        "materials": mats,
        "notes": getattr(spec, "MANIFEST_NOTES", {}),
    }


def check_club(spec, built):
    """The Club's far tip must sit at exactly -REACH along -Z."""
    zs = []
    for o in meshes_under(built["club"]):
        if o.parent is not None and o.parent.name.startswith("canopy"):
            continue
        for v in o.data.vertices:
            p = K.B2G @ (o.matrix_world @ v.co)
            zs.append(p.z)
    far = min(zs)
    print(f"[parts] {spec.ANIMAL} club spans z {max(zs):.3f} .. {far:.4f} (reach {REACH})")
    if abs(far + REACH) > 0.004:
        raise SystemExit(f"[parts] {spec.ANIMAL} club tip at {far:.4f}, not -{REACH}")


def export(spec, built):
    os.makedirs(OUT_DIR, exist_ok=True)
    proxy = built["proxy"]
    for o in [proxy] + list(proxy.children_recursive):
        o.select_set(False)
    K.export_glb(built["body"], os.path.join(OUT_DIR, f"{spec.ANIMAL}_acc.glb"))
    K.export_glb(built["club"], os.path.join(OUT_DIR, f"{spec.ANIMAL}_club.glb"))
    man = manifest(spec, built)
    K.write_json(os.path.join(OUT_DIR, f"{spec.ANIMAL}_acc.json"), man)
    print(f"[parts] {spec.ANIMAL}: accessories {man['tris']['accessories']} tris, props {man['tris']['props']}, "
          f"club {man['tris']['club']}")
    for n, p in man["parts"].items():
        print(f"[parts]   {n:22s} on {p['pivot']:8s} {p['tris']:5d} tris  {', '.join(p['materials'])}")
    return man


def run(spec):
    a = args()
    K.reset()
    K.clear_mats()
    _hexes.clear()
    built = build(spec)
    check_club(spec, built)
    man = export(spec, built)
    blend = os.path.join(HERE, spec.ANIMAL, f"{spec.ANIMAL}_parts.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
    if "render" in a:
        import review
        review.render_all(spec, built, man, a["render"])
