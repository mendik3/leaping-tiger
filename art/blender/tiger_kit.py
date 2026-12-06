"""The Leaping Tiger Blender kit: shared helpers for building Fighter models as scripted,
reproducible Blender builds that export to the game (glTF .glb + a .rig.json).

Every fighter script under art/blender/fighters/ builds with these. Conventions:

* **Godot space.** Fighter scripts give every position in the game's own frame:
  metres, +Y up, the Fighter's front is -Z, its right is +X. The kit turns that
  into Blender's Z-up frame (G2B) when it makes objects, and the glTF exporter
  (export_yup) turns it back, so a point written here lands at the same place
  in Godot.
* **Hierarchy.** One root empty "Body" (and "Club" for the club file). Parts that
  animate hang on named pivot empties (arm_l, arm_r, leg_l, leg_r, wiggle_*),
  placed where the code models put them and never rotated: the animation code
  turns them from their rest pose.
* **Materials.** One Principled BSDF per colour, named for what it is; the game
  maps each by name to its own toon material (ModelKit.mat) and recolours "sash"
  in the player's slot colour. Each exported mesh object has a single material.
* **Soft shading.** Organic parts are unions of primitives, voxel-remeshed,
  smoothed and decimated ("blob"), so they read as one sculpted form. A baked
  ambient-occlusion pass goes into the vertex colour (COLOR_0), which the game
  multiplies in.
"""

import bpy
import bmesh
import json
import math
import os
import random
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

# Godot (x, y, z) -> Blender (x, -z, y).
G2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
B2G = G2B.inverted()


def gv(x, y=None, z=None):
    if y is None:
        return Vector(x)
    return Vector((x, y, z))


def to_b(p):
    return (G2B @ Vector(p).to_4d()).to_3d() if len(p) == 3 else G2B @ p


# --- Scene -------------------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(7)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


_mats = {}


def mat(name, hex_colour, rough=0.75):
    """A Principled BSDF material named name, in an sRGB hex colour."""
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    r, g, b = (srgb_to_linear(c) for c in hex_rgb(hex_colour))
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    m.diffuse_color = (r, g, b, 1.0)
    m["hex"] = hex_colour
    _mats[name] = m
    return m


def clear_mats():
    _mats.clear()


def empty(name, pos=(0, 0, 0), parent=None):
    """A pivot empty at pos (Godot space, relative to the body origin); never rotated."""
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.12
    bpy.context.collection.objects.link(e)
    world = to_b(gv(pos))
    if parent is not None:
        e.parent = parent
        e.location = world - parent.matrix_world.translation
    else:
        e.location = world
    e["godot_pos"] = list(pos)
    bpy.context.view_layer.update()
    return e


# --- Building meshes (in Godot space, inside a bmesh) ---------------------------

def ellipsoid(bm, centre, radii, rot=(0, 0, 0), segs=24, rings=14):
    from mathutils import Euler
    m = Matrix.Translation(gv(centre)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def sphere(bm, centre, rad, segs=16, rings=10):
    ellipsoid(bm, centre, (rad, rad, rad), segs=segs, rings=rings)


def chain(bm, pts, radii, step=0.35, segs=14, rings=8):
    """Spheres along a polyline, radius tapering through radii: a sausage once remeshed."""
    pts = [gv(p) for p in pts]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ra, rb = radii[min(i, len(radii) - 1)], radii[min(i + 1, len(radii) - 1)]
        n = max(1, int((b - a).length / (min(ra, rb) * step)))
        for k in range(n + 1):
            t = k / n
            sphere(bm, a.lerp(b, t), ra + (rb - ra) * t, segs, rings)


def lathe(bm, z0, z1, profile, sides=14, rings=24, axis="Z", offset=(0, 0, 0), caps=True):
    """A surface of revolution along Godot's Z (clubs lie along -Z): profile(t) gives
    the radius at t in 0..1 from z0 to z1. Returns the ring vert lists."""
    rings_v = []
    for i in range(rings + 1):
        t = i / rings
        z = z0 + (z1 - z0) * t
        r = profile(t)
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides
            ring.append(bm.verts.new(gv(offset) + Vector((math.cos(a) * r, math.sin(a) * r, z))))
        rings_v.append(ring)
    for i in range(rings):
        for s in range(sides):
            a, b = rings_v[i][s], rings_v[i][(s + 1) % sides]
            c, d = rings_v[i + 1][(s + 1) % sides], rings_v[i + 1][s]
            bm.faces.new((a, b, c, d))
    if caps:
        for ring, flip in ((rings_v[0], False), (rings_v[-1], True)):
            centre = sum((v.co for v in ring), Vector()) / len(ring)
            cv = bm.verts.new(centre)
            for s in range(sides):
                a, b = ring[s], ring[(s + 1) % sides]
                bm.faces.new((cv, b, a) if not flip else (cv, a, b))
    return rings_v


def disc(bm, centre, normal, radii, segs=10, rings=6):
    """A flattened ellipsoid lying on a surface: radii (across, along, thickness),
    its thin axis along normal (pads, patches, buttons)."""
    n = gv(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(n)
    m = Matrix.Translation(gv(centre)) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def tube(bm, a, b, r0, r1, sides=8):
    """A tapered tube from a to b, capped (twigs, cords, toggles)."""
    a, b = gv(a), gv(b)
    d = b - a
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    ring0, ring1 = [], []
    for s in range(sides):
        ang = 2 * math.pi * s / sides
        o = q @ Vector((math.cos(ang), math.sin(ang), 0))
        ring0.append(bm.verts.new(a + o * r0))
        ring1.append(bm.verts.new(b + o * r1))
    for s in range(sides):
        bm.faces.new((ring0[s], ring0[(s + 1) % sides], ring1[(s + 1) % sides], ring1[s]))
    bm.faces.new(list(reversed(ring0)))
    bm.faces.new(ring1)


def ribbon(bm, pts, widths, normal_hint=(0, 0, -1), thick=0.02):
    """A flat strip of cloth through pts (Godot space), widths per point, facing
    normal_hint, given thickness: sash tails, headband tails, leaves."""
    pts = [gv(p) for p in pts]
    nh = gv(normal_hint).normalized()
    top, bot = [], []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(nh).normalized()
        w = widths[min(i, len(widths) - 1)] * 0.5
        nrm = side.cross(d).normalized()
        for layer, off in ((top, thick * 0.5), (bot, -thick * 0.5)):
            layer.append((bm.verts.new(p + side * w + nrm * off), bm.verts.new(p - side * w + nrm * off)))
    for i in range(len(pts) - 1):
        a0, a1 = top[i]
        b0, b1 = top[i + 1]
        bm.faces.new((a0, a1, b1, b0))
        a0, a1 = bot[i]
        b0, b1 = bot[i + 1]
        bm.faces.new((a0, b0, b1, a1))
        bm.faces.new((top[i][0], top[i + 1][0], bot[i + 1][0], bot[i][0]))
        bm.faces.new((top[i][1], bot[i][1], bot[i + 1][1], top[i + 1][1]))
    bm.faces.new((top[0][0], bot[0][0], bot[0][1], top[0][1]))
    n = len(pts) - 1
    bm.faces.new((top[n][0], top[n][1], bot[n][1], bot[n][0]))


# --- Objects --------------------------------------------------------------------

def obj_from_bm(name, bm, material=None, smooth=True):
    """An object from a bmesh built in Godot space (body frame), at the origin."""
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.transform(G2B)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if material is not None:
        me.materials.append(material)
    if smooth:
        me.shade_smooth()
    return ob


def apply_mods(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = old.name
    bpy.data.meshes.remove(old)


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def blob(name, build, voxel=0.02, smooth=6, faces=1500, material=None):
    """A soft sculpted form: the primitives build(bm) adds, unioned by a voxel
    remesh, smoothed, and decimated to about `faces` triangles."""
    bm = bmesh.new()
    build(bm)
    ob = obj_from_bm(name, bm, material)
    rm = ob.modifiers.new("Remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.use_smooth_shade = True
    apply_mods(ob)
    if smooth:
        sm = ob.modifiers.new("Smooth", "LAPLACIANSMOOTH")
        sm.iterations = smooth
        sm.lambda_factor = 0.6
        sm.use_volume_preserve = True
        sm.use_normalized = True
        apply_mods(ob)
    t = tris(ob)
    if t > faces:
        dc = ob.modifiers.new("Decimate", "DECIMATE")
        dc.ratio = faces / t
        dc.use_symmetry = True
        dc.symmetry_axis = "X"
        apply_mods(ob)
    if material is not None and not ob.data.materials:
        ob.data.materials.append(material)
    ob.data.shade_smooth()
    return ob


def godot_bm(ob):
    """The object's mesh as a bmesh in Godot space (its world placement applied)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(B2G @ ob.matrix_world)
    return bm


def write_godot_bm(ob, bm):
    bm.transform((B2G @ ob.matrix_world).inverted())
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def bvh_of(*objs):
    """A BVH in Godot space over the given objects (for placing things on surfaces)."""
    bm = bmesh.new()
    for ob in objs:
        b = godot_bm(ob)
        me = bpy.data.meshes.new("_tmp")
        b.to_mesh(me)
        b.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


def surface(tree, origin, direction, fallback=None):
    """Where a ray from origin along direction leaves the surface: (point, normal).
    Casts from outside inward so it finds the outer skin."""
    d = gv(direction).normalized()
    start = gv(origin) + d * 3.0
    hit = tree.ray_cast(start, -d, 6.0)
    if hit[0] is None:
        return (fallback, d) if fallback is not None else (gv(origin), d)
    return hit[0], hit[1]


def paint(ob, region, materials):
    """Assigns each face the material region(centre in Godot space) names (an index
    into materials). Cut the mesh first (cut()) so the borders are crisp."""
    for m in materials:
        if m.name not in [x.name for x in ob.data.materials]:
            ob.data.materials.append(m)
    names = [m.name for m in ob.data.materials]
    bm = godot_bm(ob)
    for f in bm.faces:
        f.material_index = names.index(materials[region(f.calc_center_median())].name)
    write_godot_bm(ob, bm)


def cut(ob, planes):
    """Slices the mesh along planes [(point, normal)] in Godot space: crisp pattern borders."""
    bm = godot_bm(ob)
    for co, no in planes:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0005, plane_co=gv(co), plane_no=gv(no).normalized())
    write_godot_bm(ob, bm)


def split_by_material(ob, parent=None, prefix=None):
    """One object per material (the game wants a single material per mesh)."""
    out = []
    mats = list(ob.data.materials)
    if len(mats) <= 1:
        return [ob]
    for i, m in enumerate(mats):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != i], context="FACES")
        if not bm.faces:
            bm.free()
            continue
        for f in bm.faces:
            f.material_index = 0
        me = bpy.data.meshes.new(f"{prefix or ob.name}_{m.name}")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(m)
        o = bpy.data.objects.new(me.name, me)
        bpy.context.collection.objects.link(o)
        o.matrix_world = ob.matrix_world
        out.append(o)
    bpy.data.objects.remove(ob)
    return out


def _vertex_normals(bm, faces, smooth=2):
    """Area-weighted vertex normals over faces, evened out a little (for offsetting cloth)."""
    nrm = {}
    for f in faces:
        a = f.calc_area()
        for v in f.verts:
            nrm[v] = nrm.get(v, Vector()) + f.normal * a
    for v in nrm:
        if nrm[v].length > 1e-9:
            nrm[v].normalize()
    for _ in range(smooth):
        nxt = {}
        for v, n in nrm.items():
            acc = Vector(n)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o in nrm:
                    acc += nrm[o]
            nxt[v] = acc.normalized() if acc.length > 1e-9 else n
        nrm = nxt
    return nrm


def shell(src, name, keep, material, offset=0.03, thick=0.025, planes=(), smooth_iter=0):
    """Cloth that hugs a body part: the faces of src whose centre keep() accepts,
    pushed out by offset and given thickness (a raised edge). planes cut src's
    surface first so the cloth's edges are crisp (a band, a robe, a vest)."""
    bm = godot_bm(src)
    for co, no in planes:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0005, plane_co=gv(co), plane_no=gv(no).normalized())
    bmesh.ops.dissolve_degenerate(bm, dist=0.002, edges=bm.edges[:])
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    nrm = _vertex_normals(bm, bm.faces[:])
    for v, n in nrm.items():
        v.co += n * offset
    bm.normal_update()
    ext = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    top_faces = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMFace)]
    top_verts = {g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)}
    bm.normal_update()
    tn = _vertex_normals(bm, [f for f in bm.faces if all(v in top_verts for v in f.verts)])
    for v in top_verts:
        v.co += tn.get(v, Vector()) * thick
    # Drop the hidden underside (the extrusion keeps only the top and the raised edge).
    under = [f for f in bm.faces if not any(v in top_verts for v in f.verts)]
    bmesh.ops.delete(bm, geom=under, context="FACES_ONLY")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return obj_from_bm(name, bm, material)


def hang(ob, pivot):
    """Puts a world-placed object (built at the body origin) under pivot."""
    me = ob.data
    me.transform(ob.matrix_world)
    ob.matrix_world = Matrix()
    if pivot is not None:
        me.transform(Matrix.Translation(-pivot.matrix_world.translation))
        ob.parent = pivot
        ob.matrix_parent_inverse = Matrix()
        ob.matrix_basis = Matrix()
    bpy.context.view_layer.update()


# --- Ambient occlusion into vertex colour ----------------------------------------

def _hemi(n):
    rnd = random.Random(11)
    out = []
    for i in range(n):
        u, v = (i + 0.5) / n, rnd.random()
        r = math.sqrt(u)
        a = 2 * math.pi * v
        out.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - u)))))
    return out


def bake_ao(objs, rays=28, dist=0.45, floor=0.8, height=None, height_k=0.06):
    """Soft occlusion per vertex (rays against every object in objs, as posed now),
    written into a colour attribute "Col": 1 open, `floor` fully closed in. A light
    darkening toward the feet too (height: the fighter's height in metres)."""
    tree = bvh_of(*objs)
    dirs = _hemi(rays)
    up = Vector((0, 0, 1))
    for ob in objs:
        me = ob.data
        to_g = B2G @ ob.matrix_world
        nb = to_g.to_3x3().inverted().transposed()
        col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for v in me.vertices:
            p = to_g @ v.co
            n = (nb @ v.normal).normalized()
            q = up.rotation_difference(n)
            open_ = 0.0
            for d in dirs:
                w = q @ d
                hit = tree.ray_cast(p + n * 0.004, w, dist)
                if hit[0] is None:
                    open_ += 1.0
                else:
                    open_ += min(1.0, hit[3] / dist) ** 2
            ao = open_ / rays
            k = floor + (1.0 - floor) * ao
            if height:
                k *= (1.0 - height_k) + height_k * max(0.0, min(1.0, p.y / (height * 0.55)))
            col.data[v.index].color = (k, k * 0.985, k * 0.97, 1.0)
        me.color_attributes.active_color = col
        me.attributes.active_color = col


# --- Export ---------------------------------------------------------------------------

def select_tree(root):
    bpy.ops.object.select_all(action="DESELECT")
    stack = [root]
    while stack:
        o = stack.pop()
        o.select_set(True)
        stack.extend(o.children)


def export_glb(root, path):
    bpy.context.view_layer.update()
    select_tree(root)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_normals=True,
        export_tangents=False,
        export_texcoords=False,
        export_animations=False,
        export_skins=False,
        export_morph=False,
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )
    bpy.ops.object.select_all(action="DESELECT")
    print(f"[tiger_kit] exported {path} ({os.path.getsize(path) / 1024:.0f} KB)")


def count_tris(root):
    total, per = 0, {}
    stack = [root]
    while stack:
        o = stack.pop()
        stack.extend(o.children)
        if o.type == "MESH":
            t = tris(o)
            total += t
            per[o.name] = t
    return total, per


def write_json(path, data):
    with open(path, "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
        f.write("\n")
    print(f"[tiger_kit] wrote {path}")


def r3(v):
    return [round(float(x), 4) for x in v]


# --- A stand-in of the code-built face, for the Blender renders only --------------------

def face_preview(rig):
    """The game builds the eyes, brows and mouth itself (FighterFace) on the anchors in
    the .rig.json; this draws a close stand-in of its resting face (open eyes looking
    where they rest, brows, the resting mouth) so the Blender renders aren't blank.
    Not exported."""
    f = rig["face"]
    c, hr = gv(f["c"]), f["hr"]
    s_ = hr * f["size"]
    look = f.get("look", [0, 0])
    white = mat("_eye_white", "fdfaf2", 0.4)
    ink = mat("_eye_ink", "17130f", 0.4)
    brow = _mats.get(f.get("brow", ""), ink)
    dark = mat("_mouth", "3a1416", 0.6)
    mo = rig.get("mouth", {})  # a beak has no mouth (Lady Lotus)
    tongue = mat("_tongue", mo.get("tongue", "e9747f"), 0.6)
    lip = _mats.get(mo.get("lip", ""), white)
    out = []
    bw, bi, bb = bmesh.new(), bmesh.new(), bmesh.new()

    def dir_(x, y):
        return Vector((x, y, -math.sqrt(max(0.0, 1 - x * x - y * y))))

    aim = gv(f["aim"]) if "aim" in f else None
    rnd, gl = f.get("round", 1.0), f.get("glint", 1.0)  # optional: rounder whites, bigger catchlights
    for side in (1, -1):
        n = dir_(f["spread"] * side, f["up"])
        p = c + n * hr * f["out"]
        en = (aim - p).normalized() if aim is not None else n  # the eye turned to look at the aim point
        right = en.cross(Vector((0, 1, 0))).normalized()
        up = right.cross(en).normalized()
        disc(bw, p, en, (s_, s_ * 1.18 * rnd, s_ * 0.6), 18, 10)  # the loader turns the whole eye to the aim
        pp = p + (right * look[0] + up * look[1]) * s_ * 0.36 + en * s_ * 0.36
        if "iris" in f:
            bir = bmesh.new()
            disc(bir, pp - en * s_ * 0.02, en, (s_ * 0.66, s_ * 0.74, s_ * 0.3), 18, 8)
            ob = obj_from_bm("PREVIEW_iris", bir, mat("_iris", f["iris"], 0.4))
            col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
            for d in col.data:
                d.color = (1, 1, 1, 1)
            out.append(ob)
            disc(bi, pp + en * s_ * 0.06, en, (s_ * 0.4, s_ * 0.45, s_ * 0.2), 16, 8)
        else:
            disc(bi, pp, en, (s_ * 0.64, s_ * 0.72, s_ * 0.32), 16, 8)
        go = 1.0 + (gl - 1.0) * 0.3
        disc(bw, pp + (right * s_ * 0.2 + up * s_ * 0.26) * go + en * s_ * 0.2, en, (s_ * 0.2 * gl, s_ * 0.2 * gl, s_ * 0.1), 10, 6)
        disc(bw, pp - (right * s_ * 0.18 + up * s_ * 0.22) * go + en * s_ * 0.2, en, (s_ * 0.09 * gl, s_ * 0.09 * gl, s_ * 0.06), 8, 5)
        t = f["tilt"][0 if side > 0 else 1]
        bw_ = f.get("brow_w", 1.0)
        by = f["up"] + f["size"] * (1.5 + f.get("brow_up", 0.0))
        x0 = f["spread"] - f["size"] * 0.75 * bw_
        x1 = f["spread"] + f["size"] * 0.95 * bw_
        pts = []
        for i in range(5):
            u = i / 4
            x = x0 + (x1 - x0) * u
            y = by + (u - 0.5) * 2 * t * f["size"] * 0.75 - 0.25 * f["size"] * (2 * u - 1) ** 2
            pts.append(c + dir_(x * side, y) * hr * (f["out"] + f["size"] * 0.3))
        chain(bb, pts, [s_ * 0.24, s_ * 0.2], step=0.5, segs=8, rings=5)
    bm_d, bm_t, bm_l = bmesh.new(), bmesh.new(), bmesh.new()
    if mo:
        m = mo
        mp, mn, w = gv(m["p"]), gv(m["n"]).normalized(), m["w"]
        right = mn.cross(Vector((0, 1, 0))).normalized()
        up = right.cross(mn).normalized()
        # The resting grin: a crescent under a smiling top edge, a tongue in it.
        hw, k = w * 0.48, 0.55
        pts = []
        for i in range(13):
            t = -1 + 2 * i / 12
            pts.append((t * hw, w * (0.1 * t * t - 0.03)))
        for i in range(11, 0, -1):
            t = -1 + 2 * i / 12
            pts.append((t * hw * 0.97, w * (0.1 * t * t - 0.03) - k * hw * math.sqrt(max(0.0, 1 - t * t))))
        vs = [bm_d.verts.new(mp + (right * x + up * y) + mn * 0.006) for x, y in pts]
        bm_d.faces.new(vs)
        disc(bm_t, mp - up * w * 0.2 + mn * 0.004, mn, (w * 0.2, w * 0.09, 0.012), 12, 6)
    bm_l.free()
    for name, bmx, mt in (("_eyes", bw, white), ("_pupils", bi, ink), ("_brows", bb, brow), ("_mouth", bm_d, dark),
                          ("_tongue", bm_t, tongue)):
        ob = obj_from_bm("PREVIEW" + name, bmx, mt)
        col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        out.append(ob)
    return out


# --- Review renders (EEVEE, flat studio light, ink outline) ---------------------------

def render_setup(res=(900, 1000)):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("studio")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.95, 0.92, 0.86, 1)
    bg.inputs["Strength"].default_value = 0.9
    sc.world = world
    for name, rot, energy in (("key", (50, 0, 35), 3.0), ("fill", (60, 0, -140), 1.2), ("top", (0, 0, 0), 0.9)):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        ld.angle = math.radians(25)
        lo = bpy.data.objects.new(name, ld)
        lo.rotation_euler = [math.radians(a) for a in rot]
        sc.collection.objects.link(lo)
    sc.render.use_freestyle = True
    sc.render.line_thickness_mode = "ABSOLUTE"
    sc.render.line_thickness = 1.1
    vl = sc.view_layers[0]
    vl.use_freestyle = True
    fs = vl.freestyle_settings
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new("ink")
    ls.select_by_visibility = True
    ls.select_by_edge_types = True
    ls.select_silhouette = True
    ls.select_border = False
    ls.select_crease = False
    if ls.linestyle is None:
        ls.linestyle = bpy.data.linestyles.new("ink")
    ls.linestyle.color = (0.16, 0.12, 0.1)
    ls.linestyle.thickness = 1.1
    # Show the baked occlusion in the renders (the game multiplies it in too).
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None or bsdf.inputs["Base Color"].is_linked:
            continue
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
        nt.links.new(attr.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.2
    cam_d = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, path, target, yaw_deg, pitch_deg, dist, lens=60.0, ortho=None):
    """Renders from yaw (0: in front of the fighter, 90: its right) and pitch
    (degrees above the horizon), looking at target (Godot space)."""
    tg = to_b(gv(target))
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    # In Godot space the front is -Z; a camera in front sits at -Z.
    off_g = Vector((math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))) * dist
    cam.location = tg + to_b(off_g)
    direction = tg - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"[tiger_kit] rendered {path}")


# --- Posing for review renders (the game's FighterAnim conventions, in Godot space) ------

def euler_g(x, y, z):
    """Godot's Basis.from_euler (order YXZ) as a 4x4 matrix."""
    return (Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(z, 4, "Z"))


def body_xf(off=(0, 0, 0), rot=(0, 0, 0), scl=(1, 1, 1), pivot=0.0):
    """FighterAnim.body: offset, then a turn about a point pivot metres up, then scale about the feet."""
    t = Matrix.Translation(gv(off) + Vector((0, pivot, 0)))
    t = t @ euler_g(*rot) @ Matrix.Translation(Vector((0, -pivot, 0)))
    return t @ Matrix.Diagonal((*scl, 1.0))


def club_xf(club_y, tilt=0.0, yaw=0.0, height=1.0, roll=0.0, shift=(0, 0, 0), body=None):
    """FighterAnim.club: the club's transform in the fighter's frame (follow: carried by the body)."""
    local = Matrix.Translation(Vector((0, club_y * height, 0)) + gv(shift)) @ euler_g(tilt, yaw, roll)
    if body is not None:
        loc, rot, _ = body.decompose()
        local = Matrix.Translation(loc) @ rot.to_matrix().to_4x4() @ local
    return local


def place_g(ob, m_g):
    """Sets a root object's transform from a Godot-space matrix."""
    ob.matrix_basis = G2B @ m_g @ B2G
    bpy.context.view_layer.update()


def turn_pivot(empty, rot=(0, 0, 0), dpos=(0, 0, 0)):
    """FighterAnim.rig: a pivot turned from its rest pose (its rest place relative to its parent)."""
    rest = gv(empty["godot_pos"]) - (gv(empty.parent["godot_pos"]) if empty.parent and "godot_pos" in empty.parent else Vector())
    empty.matrix_basis = G2B @ Matrix.Translation(rest + gv(dpos)) @ euler_g(*rot) @ B2G
    bpy.context.view_layer.update()


def arms(body, fl, ol, fr, or_):
    """FighterAnim.arms: each arm forward/up by fwd, out to the side by out."""
    for name, rot in (("arm_l", (fl, 0, -ol)), ("arm_r", (fr, 0, or_))):
        e = bpy.data.objects.get(name)
        if e is not None:
            turn_pivot(e, rot)


def reset_pose(body, club):
    place_g(body, Matrix())
    for o in body.children_recursive:
        if o.type == "EMPTY" and "godot_pos" in o:
            turn_pivot(o)
    if club is not None:
        place_g(club, Matrix())


def arena_floor(radius):
    """A plain disc of the dojo's wood colour, for the match-camera renders."""
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=radius)
    bm.transform(B2G)  # lie flat in Godot space: the circle is made in Blender's XY plane
    ob = obj_from_bm("FLOOR", bm, mat("_floor", "8f6a48", 0.9), smooth=False)
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    return ob


def shoot_at(cam, path, pos, look, vfov):
    """Renders from pos looking at look (Godot space) with a vertical field of view (degrees)."""
    cam.data.type = "PERSP"
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle_y = math.radians(vfov)
    cam.location = to_b(gv(pos))
    cam.rotation_euler = (to_b(gv(look)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    cam.data.sensor_fit = "AUTO"
    print(f"[tiger_kit] rendered {path}")
