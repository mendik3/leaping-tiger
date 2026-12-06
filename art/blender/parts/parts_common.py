"""Shared helpers for the accessory and Club detail builds (art/blender/parts/<animal>/build_parts.py).

They sit on the modeler's kit (art/blender/tiger_kit.py) and keep its conventions:
Godot space in every position (metres, +Y up, front -Z, right +X), one material per
exported mesh, materials named for what they are, baked occlusion in "Col".

An accessory set exports as assets/fighters/parts/<animal>_acc.glb:

    Acc                      root, at the Body origin
      acc_<part>             an empty at the rest position of the pivot it hangs on
        acc_<part>__<mat>    one mesh per material, relative to that pivot
      prop_<name>            optional select-screen props, the same way

Each acc_<part> carries a custom property "attach" (the game's pivot name: Body,
arm_l, arm_r, leg_l, leg_r, wing_l, wing_r, feet, glove_l, glove_r, or a wiggle_*
for a swaying part). To fit one: put acc_<part> under that pivot at local position
zero (the pivots are never rotated at rest, so the frames line up). The Club exports
as <animal>_club.glb: root "Club" at the grip (the game's Club node, at h * 0.45),
the Club along -Z with its tip at exactly -reach, and a "grip" empty at the hand.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))


def _find_kit():
    """The modeler's kit: in this checkout once it has landed, else $TIGER_KIT, else
    the model-panda worktree next to this one (while it is still being written)."""
    for d in (os.path.join(REPO, "art", "blender"), os.environ.get("TIGER_KIT", ""),
              os.path.join(os.path.dirname(REPO), "model-panda", "art", "blender")):
        if d and os.path.exists(os.path.join(d, "tiger_kit.py")):
            return d
    raise SystemExit("tiger_kit.py not found: set TIGER_KIT to the folder that holds it")


sys.path.insert(0, _find_kit())
import tiger_kit as K  # noqa: E402

gv = K.gv

# The medium archetype (Rules.ARCHETYPES): radius 0.55, height 1.4 + r * 1.2, reach 1.9.
R = 0.55
H = 1.4 + R * 1.2
REACH = 1.9
CLUB_Y = H * 0.45


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, i = {}, 0
    while i < len(a):
        if a[i].startswith("--"):
            val = a[i + 1] if i + 1 < len(a) and not a[i + 1].startswith("--") else True
            out[a[i][2:]] = val
            i += 1 if val is True else 2
        else:
            i += 1
    return out


# --- Frames the code model builds with (client.gd) ---------------------------------

def arm_frame(length, side):
    """A _arms arm of this length: (shoulder pivot, unit vector down the arm)."""
    half = H * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * R * 0.95, H * (0.62 - length * 0.5), -R * 0.1))
    return centre + axis * half, -axis


def on(c, rad, x, y):
    """client.gd _on: a point on a sphere round c, x right and y up of its front."""
    return Vector(c) + Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y)))) * rad


def basis_yxz(rot):
    """Godot's Basis.from_euler (YXZ order) as a 3x3 matrix."""
    return (Matrix.Rotation(rot[1], 3, "Y") @ Matrix.Rotation(rot[0], 3, "X") @ Matrix.Rotation(rot[2], 3, "Z"))


# --- Geometry (Godot space, into a bmesh) ---------------------------------------------

def _frame(normal, up_hint=(0, 1, 0)):
    n = gv(normal).normalized()
    u = gv(up_hint)
    if abs(n.dot(u.normalized())) > 0.95:
        u = Vector((0, 0, -1)) if abs(n.z) < 0.95 else Vector((1, 0, 0))
    x = u.cross(n).normalized()
    y = n.cross(x).normalized()
    return x, y, n


def box(bm, centre, size, rot=(0, 0, 0)):
    m = Matrix.Translation(gv(centre)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def ellipsoid(bm, centre, radii, rot=(0, 0, 0), segs=10, rings=6):
    K.ellipsoid(bm, centre, radii, rot, segs, rings)


def ring(bm, centre, normal, radius, tube, segs=16, sides=5, scale=(1.0, 1.0), up=(0, 1, 0), tube_scale=(1.0, 1.0)):
    """A torus round normal; scale squashes it into an ellipse (x, y of its plane);
    tube_scale flattens its cross-section (radial, along normal)."""
    x, y, n = _frame(normal, up)
    rings_v = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        radial = (x * math.cos(a) * scale[0] + y * math.sin(a) * scale[1])
        rdir = radial.normalized()
        c = gv(centre) + radial * radius
        ring_ = []
        for k in range(sides):
            b = 2 * math.pi * k / sides
            ring_.append(bm.verts.new(c + rdir * math.cos(b) * tube * tube_scale[0] + n * math.sin(b) * tube * tube_scale[1]))
        rings_v.append(ring_)
    for i in range(segs):
        r0, r1 = rings_v[i], rings_v[(i + 1) % segs]
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))


def band(bm, centre, normal, radius, height, thick=0.012, segs=16, scale=(1.0, 1.0), up=(0, 1, 0), flare=0.0):
    """A cloth band: a short thick-walled tube round normal (headbands, cuffs, wraps).
    flare widens the far rim (a cone, for bands on tapering limbs)."""
    x, y, n = _frame(normal, up)
    c = gv(centre)
    loops = []
    for (hh, rr) in ((-height * 0.5, radius), (height * 0.5, radius + flare)):
        for off in (0.0, thick):
            lp = []
            for i in range(segs):
                a = 2 * math.pi * i / segs
                radial = (x * math.cos(a) * scale[0] + y * math.sin(a) * scale[1])
                lp.append(bm.verts.new(c + n * hh + radial * (rr + off)))
            loops.append(lp)
    inner0, outer0, inner1, outer1 = loops
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((outer0[i], outer0[j], outer1[j], outer1[i]))
        bm.faces.new((inner0[j], inner0[i], inner1[i], inner1[j]))
        bm.faces.new((inner0[i], inner0[j], outer0[j], outer0[i]))
        bm.faces.new((inner1[j], inner1[i], outer1[i], outer1[j]))


def sweep(bm, pts, radii, sides=6, caps=True, flat=1.0, up=(0, 1, 0)):
    """A tube along a polyline, its radius through radii (cords, curls, tails);
    flat < 1 flattens it across up (straps)."""
    pts = [gv(p) for p in pts]
    rings_v = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x, y, _ = _frame(d, up)
        r = radii[min(i, len(radii) - 1)]
        rings_v.append([bm.verts.new(p + (x * math.cos(2 * math.pi * k / sides) * flat
                                          + y * math.sin(2 * math.pi * k / sides)) * r) for k in range(sides)])
    for i in range(len(pts) - 1):
        for k in range(sides):
            a, b = rings_v[i][k], rings_v[i][(k + 1) % sides]
            bm.faces.new((a, b, rings_v[i + 1][(k + 1) % sides], rings_v[i + 1][k]))
    if caps:
        bm.faces.new(list(reversed(rings_v[0])))
        bm.faces.new(rings_v[-1])


def plate(bm, outline, centre, normal, thick=0.012, up=(0, 1, 0), size=1.0, bevel=0.35):
    """A flat emblem: the 2D outline (x right, y up, unit-ish) extruded thick along
    normal, its front edge chamfered by bevel (a stitched patch, a medal relief)."""
    x, y, n = _frame(normal, up)
    c = gv(centre)
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    back = [bm.verts.new(c + (x * px + y * py) * size) for px, py in outline]
    front = [bm.verts.new(c + (x * (cx + (px - cx) * (1 - bevel * 0.25)) + y * (cy + (py - cy) * (1 - bevel * 0.25))) * size
                          + n * thick) for px, py in outline]
    m = len(outline)
    for i in range(m):
        j = (i + 1) % m
        bm.faces.new((back[i], back[j], front[j], front[i]))
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))


def loft(bm, zs, section, caps=True):
    """Rings of section(z) -> [(x, y)] stacked along Godot z (bat blades, club heads)."""
    rings_v = [[bm.verts.new(Vector((px, py, z))) for px, py in section(z)] for z in zs]
    m = len(rings_v[0])
    for i in range(len(zs) - 1):
        for k in range(m):
            a, b = rings_v[i][k], rings_v[i][(k + 1) % m]
            bm.faces.new((a, b, rings_v[i + 1][(k + 1) % m], rings_v[i + 1][k]))
    if caps:
        for rg, flip in ((rings_v[0], False), (rings_v[-1], True)):
            centre = sum((v.co for v in rg), Vector()) / m
            cv = bm.verts.new(centre)
            for k in range(m):
                a, b = rg[k], rg[(k + 1) % m]
                bm.faces.new((cv, a, b) if flip else (cv, b, a))


def petal(bm, base, tip, width, normal_hint, curl=0.0, thick=0.01, n=5):
    """A pointed petal (or leaf, flame tongue): base to tip, widest a third of the way."""
    base, tip = gv(base), gv(tip)
    nh = gv(normal_hint).normalized()
    pts, ws = [], []
    for i in range(n + 1):
        t = i / n
        pts.append(base.lerp(tip, t) + nh * curl * math.sin(math.pi * t))
        ws.append(max(0.002, width * max(0.3 * (1 - t), math.sin(math.pi * t ** 0.7))))
    K.ribbon(bm, pts, ws, normal_hint=normal_hint, thick=thick)


# --- 2D outlines for plates -------------------------------------------------------------

def outline_flame(k=1.0):
    """A three-tongued flame, base down (unit high)."""
    pts = [(0.0, -0.5), (0.3, -0.42), (0.42, -0.2), (0.38, 0.05), (0.28, 0.2), (0.3, 0.0), (0.2, -0.05),
           (0.16, 0.22), (0.05, 0.5), (-0.02, 0.3), (-0.12, 0.12), (-0.2, 0.32), (-0.3, 0.12), (-0.4, -0.15),
           (-0.32, -0.4)]
    return [(x * k, y * k) for x, y in pts]


def outline_circle(rad=0.5, n=12, k=1.0):
    return [(math.cos(2 * math.pi * i / n) * rad * k, math.sin(2 * math.pi * i / n) * rad * k) for i in range(n)]


def outline_sun(rays=8, r0=0.3, r1=0.5):
    out = []
    for i in range(rays * 2):
        a = math.pi * i / rays
        rr = r1 if i % 2 == 0 else r0
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def outline_cloud():
    """A ruyi-style cloud puff: three lobes over a flat foot (our own motif)."""
    pts = []
    for cx, cy, rad, a0, a1 in ((-0.3, -0.02, 0.2, 200, 90), (0.0, 0.12, 0.24, 160, 20), (0.3, -0.02, 0.2, 90, -20)):
        for i in range(5):
            a = math.radians(a0 + (a1 - a0) * i / 4)
            pts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad))
    pts += [(0.42, -0.2), (0.1, -0.22), (-0.1, -0.22), (-0.42, -0.2)]
    return pts[::-1]


def spiral(centre, normal, r0, r1, turns, n=10, up=(0, 1, 0), start=0.0):
    """Points of a flat spiral (a cloud curl) round centre in the plane of normal."""
    x, y, nn = _frame(normal, up)
    out = []
    for i in range(n + 1):
        t = i / n
        a = start + 2 * math.pi * turns * t
        rr = r0 + (r1 - r0) * t
        out.append(gv(centre) + (x * math.cos(a) + y * math.sin(a)) * rr)
    return out


# --- Building a set --------------------------------------------------------------------

class Set:
    """Accessories (and props) of one fighter: part(name, attach, pivot_pos) returns a
    function m -> bmesh for each material m; finish() makes the objects."""

    def __init__(self, root_name="Acc"):
        self.root = K.empty(root_name, (0, 0, 0))
        self.parts = []  # (name, attach, pos, {mat: bm}, note)

    def part(self, name, attach, pos=(0, 0, 0), note=""):
        bms = {}

        def get(m):
            if m.name not in bms:
                bms[m.name] = (m, bmesh.new())
            return bms[m.name][1]

        self.parts.append((name, attach, tuple(pos), bms, note))
        return get

    def finish(self):
        made = []
        info = {}
        for name, attach, pos, bms, note in self.parts:
            e = K.empty(name, pos, parent=self.root)
            e["attach"] = attach
            obs = []
            for mname, (m, bm) in bms.items():
                if not bm.verts:
                    bm.free()
                    continue
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
                ob = K.obj_from_bm(f"{name}__{mname}", bm, m, smooth=True)
                K.hang(ob, e)
                obs.append(ob)
            made += obs
            info[name] = {"attach": attach, "pivot_pos": K.r3(pos), "note": note,
                          "tris": sum(K.tris(o) for o in obs), "materials": sorted(m for m in bms)}
        return made, info


def finish_all(acc, club_root, club_parts):
    """Bakes occlusion and returns (acc meshes, info)."""
    made, info = acc.finish()
    if made:
        K.bake_ao(made, rays=16, dist=0.12, floor=0.82)
    if club_parts:
        K.bake_ao(club_parts, rays=16, dist=0.15, floor=0.8)
    return made, info


def export(animal, acc_root, club_root, info, club_info):
    out = os.path.join(REPO, "assets", "fighters", "parts")
    os.makedirs(out, exist_ok=True)
    K.export_glb(acc_root, os.path.join(out, f"{animal}_acc.glb"))
    K.export_glb(club_root, os.path.join(out, f"{animal}_club.glb"))
    acc_tris = sum(v["tris"] for k, v in info.items() if k.startswith("acc_"))
    prop_tris = sum(v["tris"] for k, v in info.items() if k.startswith("prop_"))
    ct, _ = K.count_tris(club_root)
    K.write_json(os.path.join(out, f"{animal}_parts.json"), {
        "animal": animal, "acc_tris": acc_tris, "prop_tris": prop_tris, "club_tris": ct,
        "parts": info, "club": club_info,
        "materials": sorted({m for v in info.values() for m in v["materials"]}),
    })
    print(f"[parts] {animal}: accessories {acc_tris} tris, props {prop_tris}, club {ct}")
    for k in sorted(info):
        print(f"[parts]   {k} -> {info[k]['attach']}: {info[k]['tris']}")
    return acc_tris, prop_tris, ct


# --- Review renders ----------------------------------------------------------------------

def _linear_to_hex(c):
    def f(x):
        x = max(0.0, min(1.0, x))
        return x * 12.92 if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055
    return "".join(f"{int(round(f(v) * 255)):02x}" for v in c[:3])


def _hex_dist(a, b):
    ra, rb = K.hex_rgb(a), K.hex_rgb(b)
    return max(abs(x - y) for x, y in zip(ra, rb))


def _mat_hex(m):
    """A glTF-imported material's colour: its Base Color, or the factor the importer
    multiplies the vertex colour by (the game's merged meshes carry AO in it)."""
    if m is None or not m.use_nodes:
        return "000000"
    b = m.node_tree.nodes.get("Principled BSDF")
    if b is None:
        return "000000"
    inp = b.inputs["Base Color"]
    if inp.is_linked:
        n = inp.links[0].from_node
        if n.bl_idname == "ShaderNodeMix":
            for sock in n.inputs:
                if sock.enabled and sock.type == "RGBA" and not sock.is_linked:
                    return _linear_to_hex(sock.default_value)
        return "ffffff"
    return _linear_to_hex(inp.default_value)


def import_proxy(path, name, strip=()):
    """The current code model (exported by export_code_model.gd) under an empty `name`.
    Its own Club is dropped. strip: [(hex colour, region(p) -> bool)] faces of the code
    model to cut away because an accessory here replaces them (region in Godot space)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    top = [o for o in new if o.parent is None]
    holder = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(holder)
    for o in top:
        o.parent = holder
    bpy.context.view_layer.update()
    club = [o for o in new if o.name.startswith("Club")]
    for c in club:
        for o in [c] + list(c.children_recursive):
            o.hide_render = True
            o["never"] = True
    for o in new:
        if o.type != "MESH" or o.hide_render:
            continue
        me = o.data
        if strip:
            to_g = K.B2G @ o.matrix_world
            bm = bmesh.new()
            bm.from_mesh(me)
            hexes = [_mat_hex(m) for m in me.materials]
            kill = []
            for f in bm.faces:
                hx = hexes[f.material_index] if f.material_index < len(hexes) else "000000"
                p = to_g @ f.calc_center_median()
                for col, region in strip:
                    if _hex_dist(hx, col) < 0.02 and region(p):
                        kill.append(f)
                        break
            if kill:
                bmesh.ops.delete(bm, geom=kill, context="FACES")
                bm.to_mesh(me)
            bm.free()
        src = me.color_attributes.get("Color")
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, d in enumerate(col.data):
            d.color = (1, 1, 1, 1)
        if src is not None and src.domain == "POINT" and len(src.data) == len(col.data):
            for i, d in enumerate(src.data):
                c = d.color
                col.data[i].color = (c[0], c[1], c[2], 1)
        me.color_attributes.active_color = col
    return holder


def show(obj, on):
    for o in [obj] + list(obj.children_recursive):
        if o.get("never"):
            continue
        o.hide_render = not on


def label(text, size=22):
    sc = bpy.context.scene
    r = sc.render
    r.use_stamp = bool(text)
    for attr in dir(r):
        if attr.startswith("use_stamp_") and attr not in ("use_stamp_note", "use_stamp_labels"):
            try:
                setattr(r, attr, False)
            except (AttributeError, TypeError):
                pass
    r.use_stamp_note = True
    r.stamp_note_text = text
    r.stamp_font_size = size
    r.stamp_foreground = (0.1, 0.08, 0.06, 1)
    r.stamp_background = (0.98, 0.96, 0.9, 0.85)


def res(w, h):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.resolution_percentage = 100


def shoot(cam, path, target, yaw, pitch, dist, text, lens=60.0, ortho=None):
    label(text)
    K.shoot(cam, path, target, yaw, pitch, dist, lens=lens, ortho=ortho)


def match_camera(cam, path, text):
    """The game's match camera: at (0, 17, 13) looking at (0, 0, 0.5), 50 degrees
    vertical field of view, 1280x720."""
    label(text)
    res(1280, 720)
    cam.data.type = "PERSP"
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(50)
    pos, look = K.to_b(gv(0, 17, 13)), K.to_b(gv(0, 0, 0.5))
    cam.location = pos
    cam.rotation_euler = (look - pos).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    cam.data.sensor_fit = "AUTO"


def place(obj, pos=(0, 0, 0), yaw=0.0):
    """Moves a top-level group in Godot space and turns it about +Y (radians)."""
    obj.location = K.to_b(gv(pos))
    obj.rotation_euler = (0, 0, yaw)


# --- Sheets (numpy, no PIL in this Python) -----------------------------------------------

def _load(path):
    import numpy as np
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)


def _fit(a, w, h):
    """Nearest-neighbour resize into w x h, keeping the aspect (letterboxed in paper)."""
    import numpy as np
    sh, sw = a.shape[:2]
    k = min(w / sw, h / sh)
    nw, nh = max(1, int(sw * k)), max(1, int(sh * k))
    ys = (np.arange(nh) / k).astype(int).clip(0, sh - 1)
    xs = (np.arange(nw) / k).astype(int).clip(0, sw - 1)
    small = a[ys][:, xs]
    out = np.empty((h, w, 4), dtype=np.float32)
    out[:] = (0.95, 0.92, 0.86, 1.0)
    y0, x0 = (h - nh) // 2, (w - nw) // 2
    out[y0:y0 + nh, x0:x0 + nw] = small
    return out


def crop(path, out_path, x0, y0, x1, y1, scale=1):
    """Crops a render (pixel box from its top left) and blows it up by an integer scale."""
    import numpy as np
    a = _load(path)
    h = a.shape[0]
    c = a[h - y1:h - y0, x0:x1]
    if scale > 1:
        c = np.repeat(np.repeat(c, scale, axis=0), scale, axis=1)
    _save(c, out_path)


def _save(a, path):
    h, w = a.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set(a.reshape(-1))
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[parts] sheet {path}")


def sheet(paths, cols, out_path, cell=(700, 700), gap=8):
    import numpy as np
    rows = (len(paths) + cols - 1) // cols
    W, Hh = cols * cell[0] + (cols + 1) * gap, rows * cell[1] + (rows + 1) * gap
    out = np.empty((Hh, W, 4), dtype=np.float32)
    out[:] = (0.2, 0.17, 0.15, 1.0)
    for i, p in enumerate(paths):
        r, c = divmod(i, cols)
        tile = _fit(_load(p), *cell)
        y0 = Hh - (r + 1) * (cell[1] + gap)
        x0 = gap + c * (cell[0] + gap)
        out[y0:y0 + cell[1], x0:x0 + cell[0]] = tile
    _save(out, out_path)


# --- The review run (one fighter) ------------------------------------------------------------

def group(name, *objs):
    g = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(g)
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = g
        o.matrix_parent_inverse = Matrix()
        o.matrix_world = mw
    return g


def _px(cam, p_godot):
    from bpy_extras.object_utils import world_to_camera_view
    sc = bpy.context.scene
    co = world_to_camera_view(sc, cam, K.to_b(gv(p_godot)))
    return co.x * sc.render.resolution_x, (1 - co.y) * sc.render.resolution_y


def review(animal, title, acc_root, club_root, outdir, proxy_dir, strip=(), closeups=(), others=("tiger", "crane"),
           rest_hidden=()):
    """Writes the four review sheets of one fighter into outdir (and its panels into outdir/panels)."""
    pan = os.path.join(outdir, "panels")
    os.makedirs(pan, exist_ok=True)
    proxy = import_proxy(os.path.join(proxy_dir, f"{animal}_code.glb"), "_proxy", strip)
    before = import_proxy(os.path.join(proxy_dir, f"{animal}_code.glb"), "_before")
    other = [o for o in others if o != animal][0]
    neighbour = import_proxy(os.path.join(proxy_dir, f"{other}_code.glb"), "_neighbour")
    club_root.location = K.to_b(gv(0, CLUB_Y, 0))
    me = group("_new", proxy, acc_root, club_root)
    bpy.context.view_layer.update()
    cam = K.render_setup()
    sc = bpy.context.scene
    props = [o for o in acc_root.children if o.name.startswith("prop_")]
    P = lambda n: os.path.join(pan, f"{animal}_{n}.png")  # noqa: E731

    def solo(*keep):
        for g in (me, before, neighbour):
            show(g, False)
        for k in keep:
            show(k, True)

    # 1. The Club alone.
    solo(club_root)
    club_root.location = Vector()
    bpy.context.view_layer.update()
    shots = []
    res(1400, 560)
    for n, yaw, pitch, txt in (("club_side", 90, 6, "side"), ("club_top", 90, 80, "top (the match camera's side)"),
                               ("club_under", 90, -40, "underside"), ("club_front", 0, 6, "end on, from the tip")):
        if n == "club_front":
            res(700, 560)
            shoot(cam, P(n), (0, 0, -REACH * 0.5), yaw, pitch, 6.0, f"{title} Club: {txt}", ortho=0.9)
        else:
            shoot(cam, P(n), (0, 0, -REACH * 0.5 + 0.04), yaw, pitch, 6.0,
                  f"{title} Club: {txt} - grip at left, tip at -reach ({REACH} m)", ortho=REACH * 1.15)
        shots.append(P(n))
    res(900, 700)
    shoot(cam, P("club_34"), (0, 0, -REACH * 0.5), 130, 30, 3.6, f"{title} Club: 3/4", lens=40)
    shoot(cam, P("club_head"), (0, 0, -REACH + 0.25), 120, 35, 1.4, f"{title} Club: head close-up", lens=50)
    shoot(cam, P("club_grip"), (0, 0, -0.15), 60, 30, 1.2, f"{title} Club: grip close-up (grip empty at 0)", lens=50)
    shots += [P("club_34"), P("club_head"), P("club_grip")]
    sheet(shots, 2, os.path.join(outdir, f"{animal}_1_club_turnaround.png"), cell=(900, 560))

    # 2. The accessories alone, and close on the model.
    club_root.location = K.to_b(gv(0, CLUB_Y, 0))
    bpy.context.view_layer.update()
    solo(acc_root)
    res(900, 1000)
    shots = []
    shoot(cam, P("acc_front"), (0, H * 0.55, 0), 30, 12, 4.6, f"{title}: accessories alone, front 3/4")
    shoot(cam, P("acc_back"), (0, H * 0.55, 0), 200, 18, 4.6, f"{title}: accessories alone, back 3/4")
    shots += [P("acc_front"), P("acc_back")]
    solo(me)
    show(club_root, False)
    res(900, 800)
    for i, cu in enumerate(closeups):
        txt, target, yaw, pitch, dist = cu[:5]
        names = cu[5] if len(cu) > 5 else rest_hidden
        hide = [o for o in acc_root.children if o.name in names]
        for o in hide:
            show(o, False)
        shoot(cam, P(f"close_{i}"), target, yaw, pitch, dist, f"{title}: {txt}", lens=70)
        for o in hide:
            show(o, True)
        shots.append(P(f"close_{i}"))
    sheet(shots, 3, os.path.join(outdir, f"{animal}_2_accessory_closeup.png"), cell=(700, 760))

    # 3. On the current game model (its own parts that these replace cut away).
    solo(me)
    for o in acc_root.children:
        if o.name in rest_hidden:
            show(o, False)
    res(900, 1000)
    shots = []
    for n, yaw, pitch, dist in (("front", 0, 8, 5.4), ("34", 40, 15, 5.4), ("side", 90, 8, 5.8), ("back", 180, 12, 5.4),
                                ("top", 0, 62, 6.4)):
        shoot(cam, P(f"on_{n}"), (0, H * 0.5, -0.3), yaw, pitch, dist, f"{title} + accessories + Club: {n}")
        shots.append(P(f"on_{n}"))
    solo(before)
    shoot(cam, P("before_34"), (0, H * 0.5, -0.3), 40, 15, 5.4, f"{title} BEFORE (the code model today): 3/4")
    shots.append(P("before_34"))
    sheet(shots, 3, os.path.join(outdir, f"{animal}_3_on_model.png"), cell=(640, 711))

    # 4. The match camera at its real distance, with the code model today and a neighbour.
    solo(me, before, neighbour)
    for o in props:
        show(o, False)
    for o in acc_root.children:
        if o.name in rest_hidden:
            show(o, False)
    place(neighbour, (-2.6, 0, 0.6), math.radians(150))
    place(me, (0, 0, 0.6), math.radians(200))
    place(before, (2.6, 0, 0.6), math.radians(200))
    bpy.context.view_layer.update()
    match_camera(cam, P("match"), f"match camera, real size: {other} (code) | {title} NEW | {title} BEFORE")
    cx0, cy0 = _px(cam, (-3.8, 3.0, 0.6))
    cx1, cy1 = _px(cam, (3.8, 0.0, 2.6))
    x0, x1 = int(max(0, cx0)), int(min(1280, cx1))
    y0, y1 = int(max(0, cy0)), int(min(720, cy1))
    crop(P("match"), P("match_zoom"), x0, y0, x1, y1, scale=3)
    sheet([P("match"), P("match_zoom")], 1, os.path.join(outdir, f"{animal}_4_match_camera.png"), cell=(1280, 720))
    place(me)
    show(me, True)


def run(animal, title, build_acc, build_club, strip=(), closeups=(), rest_hidden=()):
    """The whole build: accessories + props, the Club, export, a .blend source, and the
    review sheets when given --render <dir> --proxies <dir of *_code.glb>."""
    a = args()
    K.reset()
    K.clear_mats()
    acc = Set("Acc")
    build_acc(acc)
    club_root, club_parts, club_info = build_club()
    grip = K.empty("grip", (0, 0, 0), parent=club_root)
    grip["note"] = "where the hand holds the Club (the game's Club node origin)"
    made, info = finish_all(acc, club_root, club_parts)
    club_info = dict(club_info, reach=REACH, tip_z=-REACH, grip=[0, 0, 0])
    export(animal, acc.root, club_root, info, club_info)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, animal, f"{animal}_parts.blend"), compress=True)
    if "render" in a:
        os.makedirs(a["render"], exist_ok=True)
        review(animal, title, acc.root, club_root, a["render"], a.get("proxies", os.path.join(a["render"], "proxies")),
               strip, closeups, rest_hidden=rest_hidden)


class Club:
    """A Club's meshes, one per material: b(m) is the bmesh for material m;
    finish() hangs them under the root "Club" empty and returns (root, meshes)."""

    def __init__(self):
        self.root = K.empty("Club", (0, 0, 0))
        self.bms = {}

    def b(self, m):
        if m.name not in self.bms:
            self.bms[m.name] = (m, bmesh.new())
        return self.bms[m.name][1]

    def finish(self):
        parts = []
        for name, (m, bm) in self.bms.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            ob = K.obj_from_bm(f"club_{name}", bm, m)
            K.hang(ob, self.root)
            parts.append(ob)
        return self.root, parts


def helix(z0, z1, rad, turns, n, phase=0.0):
    """Points winding round the Z axis (Clubs lie along Z) from z0 to z1; rad may be a function of t."""
    out = []
    for i in range(n + 1):
        t = i / n
        a = phase + 2 * math.pi * turns * t
        rr = rad(t) if callable(rad) else rad
        out.append(Vector((math.cos(a) * rr, math.sin(a) * rr, z0 + (z1 - z0) * t)))
    return out
