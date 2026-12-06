"""Shared helpers for the Fighters' outfit-detail parts and detailed Clubs.

Builds on the modeler's tiger_kit (art/blender/tiger_kit.py once it lands; until then
the snapshot in vendor/), with the same conventions:

* Positions in Godot space: metres, +Y up, the Fighter's front is -Z, its right +X.
* Accessory files: a root "Body" holding the game's rig pivots (arm_l, arm_r, leg_l,
  leg_r, trunk...) at the code model's places, never rotated. Each accessory is an
  empty "acc_<part>" on the pivot it rides (or on Body itself for the torso and
  head, which have no pivot of their own), holding one mesh per material named
  "acc_<part>__<material>" (the game gives each mesh one material, by name).
* Club files: a root "Club" with the Club along -Z, the tip at exactly -reach, the
  grip at the origin (an empty "grip" marks it, "tip" the far end).
* Materials: tiger_kit.mat, one flat colour each, named for what they are. Never
  "sash": the slot colour stays on the sash and the name tag.
* Baked ambient occlusion in the vertex colour "Col", as on the bodies.

Every build is reproducible:  blender -b --python art/blender/parts/<animal>/build_parts.py
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
for _p in (os.path.join(REPO, "art", "blender"), os.path.join(HERE, "vendor")):
    if os.path.exists(os.path.join(_p, "tiger_kit.py")):
        sys.path.insert(0, _p)
        break

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

import tiger_kit as K  # noqa: E402

OUT = os.path.join(REPO, "assets", "fighters", "parts")

# Rules.ARCHETYPES (scripts/shared/rules.gd) and build_fighter_model: h = 1.4 + r * 1.2.
ARCH = {"heavy": {"r": 0.7, "reach": 2.3}, "medium": {"r": 0.55, "reach": 1.9}, "light": {"r": 0.45, "reach": 1.6}}


def dims(arch, reach_mod=1.0):
    r = ARCH[arch]["r"]
    return r, 1.4 + r * 1.2, ARCH[arch]["reach"] * reach_mod


# --- The code model's rig (client.gd _arms, _legs) -----------------------------------

def arm_frame(side, r, h, length):
    """The shoulder pivot of a client.gd _arms arm and the unit vector down it."""
    half = h * length * 0.5
    rot = 0.3 * side
    axis = Vector((-math.sin(rot), math.cos(rot), 0.0))
    centre = Vector((side * r * 0.95, h * (0.62 - length * 0.5), -r * 0.1))
    return centre + axis * half, -axis


def along_arm(side, r, h, length, k):
    """The point k of the way down the arm (FighterDetail puts the paw at 0.96)."""
    p, d = arm_frame(side, r, h, length)
    return p + d * (h * length * k)


# --- Geometry ----------------------------------------------------------------------

def loft(bm, sections, sides=12, caps=(True, True), squash=None):
    """A tube through cross-sections [(centre (Godot), half-width x, half-height y)],
    each an ellipse in the plane facing along the path. squash(t, angle) -> radius
    factor lets a profile pinch (ridges, fins). Returns the ring vert lists."""
    rings = []
    pts = [Vector(s[0]) for s in sections]
    n = len(pts)
    for i, (c, w, hgt) in enumerate(sections):
        c = Vector(c)
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        up = Vector((0, 1, 0))
        if abs(d.dot(up)) > 0.95:
            up = Vector((0, 0, -1))
        side = d.cross(up).normalized()
        up = side.cross(d).normalized()
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides
            k = squash(i / max(1, n - 1), a) if squash else 1.0
            ring.append(bm.verts.new(c + side * math.cos(a) * w * k + up * math.sin(a) * hgt * k))
        rings.append(ring)
    for i in range(n - 1):
        for s in range(sides):
            a, b = rings[i][s], rings[i][(s + 1) % sides]
            cc, dd = rings[i + 1][(s + 1) % sides], rings[i + 1][s]
            bm.faces.new((a, b, cc, dd))
    for ring, on, flip in ((rings[0], caps[0], True), (rings[-1], caps[1], False)):
        if on:
            centre = sum((v.co for v in ring), Vector()) / len(ring)
            cv = bm.verts.new(centre)
            for s in range(sides):
                a, b = ring[s], ring[(s + 1) % sides]
                bm.faces.new((cv, a, b) if flip else (cv, b, a))
    return rings


def ring(bm, centre, normal, rad, thick, segs=14, sides=6, scale=(1.0, 1.0)):
    """A torus of cord or a band, round normal (Godot space)."""
    n = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(n)
    m = Matrix.Translation(Vector(centre)) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((scale[0], scale[1], 1, 1))
    verts = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        row = []
        for j in range(sides):
            b = 2 * math.pi * j / sides
            rr = rad + thick * math.cos(b)
            row.append(bm.verts.new(m @ Vector((ca * rr, sa * rr, thick * math.sin(b)))))
        verts.append(row)
    for i in range(segs):
        for j in range(sides):
            a, b = verts[i][j], verts[i][(j + 1) % sides]
            c, d = verts[(i + 1) % segs][(j + 1) % sides], verts[(i + 1) % segs][j]
            bm.faces.new((a, b, c, d))


def band(bm, centre, normal, rad, width, segs=14, thick=0.012, scale=(1.0, 1.0)):
    """A flat band (a short open cylinder with a raised, chamfered face) round normal:
    cuffs, bracers, grip wraps. scale stretches the radius into an ellipse; thick and
    width stay absolute."""
    n = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(n)
    m = Matrix.Translation(Vector(centre)) @ q.to_matrix().to_4x4()
    ch = min(thick * 0.6, width * 0.3)
    prof = [(0.0, -width / 2), (thick, -width / 2 + ch), (thick, width / 2 - ch), (0.0, width / 2)]
    rows = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        rows.append([bm.verts.new(m @ Vector((ca * (rad * scale[0] + t), sa * (rad * scale[1] + t), z)))
                     for t, z in prof])
    for i in range(segs):
        for j in range(len(prof) - 1):
            a, b = rows[i][j], rows[i][j + 1]
            c, d = rows[(i + 1) % segs][j + 1], rows[(i + 1) % segs][j]
            bm.faces.new((a, b, c, d))


def box(bm, centre, size, rot=(0, 0, 0)):
    m = Matrix.Translation(Vector(centre)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def rounded_box(bm, centre, size, rot=(0, 0, 0), bevel=0.25, segs=1):
    """A box with chamfered edges (bevel: a fraction of the smallest side)."""
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel * 0.5, segments=segs, affect="EDGES", profile=0.5)
    m = Matrix.Translation(Vector(centre)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    tmp.transform(m)
    _append(bm, tmp)


def cone(bm, base, tip, r0, sides=8):
    K.tube(bm, base, tip, r0, 0.0005, sides)


def plate(bm, outline, thick, matrix):
    """A flat shape: outline [(x, y)] in matrix's local XY plane, thick along its local Z
    (fins, leaves, plaques)."""
    top = [bm.verts.new(matrix @ Vector((x, y, thick * 0.5))) for x, y in outline]
    bot = [bm.verts.new(matrix @ Vector((x, y, -thick * 0.5))) for x, y in outline]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))


def split_faces(tmp, pred, a, b):
    """Copies tmp's faces whose centre pred() accepts into bmesh a, the rest into b; frees tmp."""
    for target, keep in ((a, True), (b, False)):
        c = tmp.copy()
        bmesh.ops.delete(c, geom=[f for f in c.faces if bool(pred(f.calc_center_median())) != keep],
                         context="FACES")
        _append(target, c)
    tmp.free()


def _append(bm, other):
    me = bpy.data.meshes.new("_tmp")
    other.to_mesh(me)
    other.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def transformed(bm, build, matrix):
    """Runs build(tmp) into a fresh bmesh, transforms it by matrix and adds it to bm."""
    tmp = bmesh.new()
    build(tmp)
    tmp.transform(matrix)
    _append(bm, tmp)


def frame(origin, fwd, up=(0, 1, 0)):
    """A matrix whose -Z is fwd and Y is as close to up as it can (Godot space)."""
    f = Vector(fwd).normalized()
    u = Vector(up)
    x = u.cross(-f).normalized()
    if x.length < 1e-6:
        x = Vector((1, 0, 0))
    y = (-f).cross(x).normalized()
    m = Matrix((x, y, -f)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


# --- Accessory sets -------------------------------------------------------------------

class Group:
    """One accessory: an empty acc_<name> on a pivot, a bmesh per material."""

    def __init__(self, name, pivot, note=""):
        self.name, self.pivot, self.note = name, pivot, note
        self.bms = {}  # material name -> (material, bmesh)
        self.wiggle = None

    def bm(self, material):
        if material.name not in self.bms:
            self.bms[material.name] = (material, bmesh.new())
        return self.bms[material.name][1]


class Fit:
    """The body the parts are fitted to, imported from a .glb (the modeler's new body,
    or the code model exported by tools/export_code_model.gd): its named nodes' places
    (pivots and attach points) and a BVH of its surface, both in Godot space. Its
    objects are renamed FIT-* so they never clash with the exported names."""

    def __init__(self, path, fallback=None):
        self.path = path
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        self.objs = [o for o in bpy.data.objects if o not in before]
        bpy.context.view_layer.update()
        self.points = {}
        hidden = set()
        for o in self.objs:
            base = o.name.split(".")[0]
            if base == "Club":
                hidden |= {o} | set(o.children_recursive)
            if base not in self.points:
                self.points[base] = (K.B2G @ o.matrix_world).translation.copy()
        for o in self.objs:
            o.name = "FIT-" + o.name
            if o.type == "MESH":
                o.data.name = "FIT-" + o.data.name
                for m in o.data.materials:
                    if m is not None and not m.name.startswith("FIT-"):
                        m.name = "FIT-" + m.name
        for k, v in (fallback or {}).items():
            self.points.setdefault(k, Vector(v))
        self.meshes = [o for o in self.objs if o.type == "MESH" and o not in hidden]
        self.tree = K.bvh_of(*self.meshes)

    def surface(self, origin, direction, lift=0.0):
        """Where a ray from outside along -direction meets the body: (point + normal * lift, normal)."""
        p, n = K.surface(self.tree, Vector(origin), Vector(direction))
        return p + n * lift, n

    def surface_out(self, origin, direction, lift=0.0):
        """The first surface a ray from inside (origin) outward along direction meets."""
        d = Vector(direction).normalized()
        hit = self.tree.ray_cast(Vector(origin), d, 3.0)
        if hit[0] is None:
            return Vector(origin), d
        n = hit[1] if hit[1].dot(d) > 0 else -hit[1]
        return hit[0] + n * lift, n

    def remove(self):
        for o in self.objs:
            bpy.data.objects.remove(o)
        for m in list(bpy.data.materials):
            if m.name.startswith("FIT-") and m.users == 0:
                bpy.data.materials.remove(m)


def fit_path(animal, given=None):
    """The body to fit: given, else the game's Blender body (assets/fighters/<animal>.glb),
    else the code model exported to build/code_models/."""
    for p in (given, os.path.join(REPO, "assets", "fighters", f"{animal}.glb"),
              os.path.join(REPO, "build", "code_models", f"{animal}_code.glb")):
        if p and os.path.exists(p):
            return p
    raise SystemExit(f"no body to fit for {animal}: run godot --headless --path . -s res://tools/export_code_model.gd"
                     f" -- build/code_models {animal}")


def cli():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {}
    for i in range(0, len(a) - 1, 2):
        out[a[i].lstrip("-")] = a[i + 1]
    return out


def bake_ao(targets, blockers=(), rays=20, dist=0.3, floor=0.78):
    """tiger_kit.bake_ao for targets only, occluded by targets and blockers (the body)."""
    tree = K.bvh_of(*targets, *blockers)
    dirs = K._hemi(rays)
    up = Vector((0, 0, 1))
    for ob in targets:
        me = ob.data
        to_g = K.B2G @ ob.matrix_world
        nb = to_g.to_3x3().inverted().transposed()
        col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for v in me.vertices:
            p = to_g @ v.co
            n = (nb @ v.normal).normalized()
            q = up.rotation_difference(n)
            open_ = 0.0
            for d in dirs:
                hit = tree.ray_cast(p + n * 0.004, q @ d, dist)
                open_ += 1.0 if hit[0] is None else min(1.0, hit[3] / dist) ** 2
            k = floor + (1.0 - floor) * open_ / rays
            col.data[v.index].color = (k, k * 0.985, k * 0.97, 1.0)
        me.color_attributes.active_color = col
        me.attributes.active_color = col


class Set:
    """The accessory set of one Fighter (or a Club): reset the scene, add pivots, build
    parts with group(), then finish()."""

    def __init__(self, root_name):
        K.reset()
        K.clear_mats()
        self.root = K.empty(root_name, (0, 0, 0))
        self.pivots = {root_name: self.root}
        self.groups = []
        self.objects = []
        self.prefix = "acc_"

    def pivot(self, name, pos, parent=None):
        self.pivots[name] = K.empty(name, tuple(pos), self.pivots[parent] if parent else self.root)
        return self.pivots[name]

    def group(self, name, pivot, note=""):
        g = Group(name, pivot, note)
        self.groups.append(g)
        return g

    def finish(self, prefix="acc_", blockers=(), ao=True, rays=20, dist=0.3, sharp=40):
        self.prefix = prefix
        made = {}
        for g in self.groups:
            pv = self.pivots[g.pivot]
            holder = bpy.data.objects.new(prefix + g.name, None)
            holder.empty_display_type = "PLAIN_AXES"
            holder.empty_display_size = 0.05
            bpy.context.collection.objects.link(holder)
            holder.parent = pv
            holder.matrix_parent_inverse = Matrix()
            holder.matrix_basis = Matrix()
            obs = []
            for mname, (m, bmx) in g.bms.items():
                if not bmx.verts:
                    bmx.free()
                    continue
                bmesh.ops.remove_doubles(bmx, verts=bmx.verts[:], dist=0.0001)
                bmesh.ops.recalc_face_normals(bmx, faces=bmx.faces[:])
                ob = K.obj_from_bm(f"{prefix}{g.name}__{mname}", bmx, m)
                ob.data.set_sharp_from_angle(angle=math.radians(sharp))
                obs.append(ob)
            bpy.context.view_layer.update()
            for ob in obs:
                ob.data.transform(Matrix.Translation(-pv.matrix_world.translation))
                ob.parent = holder
                ob.matrix_parent_inverse = Matrix()
                ob.matrix_basis = Matrix()
            made[g.name] = (holder, obs)
            self.objects += obs
        bpy.context.view_layer.update()
        if ao:
            bake_ao(self.objects, blockers, rays=rays, dist=dist)
        return made

    def manifest(self, extra=None):
        out = {"parts": {}, "pivots": {}}
        for name, e in self.pivots.items():
            if e is not self.root:
                out["pivots"][name] = {"parent": e.parent.name, "pos": K.r3((K.B2G @ e.matrix_world).translation)}
        for g in self.groups:
            tris = sum(K.tris(o) for o in self.objects if o.name.startswith(f"{self.prefix}{g.name}__"))
            out["parts"][self.prefix + g.name] = {"pivot": g.pivot, "tris": tris, "note": g.note,
                                                  "materials": sorted(g.bms.keys())}
        out["tris"] = sum(K.tris(o) for o in self.objects)
        out["materials"] = sorted({m.name for o in self.objects for m in o.data.materials})
        if extra:
            out.update(extra)
        return out


def export(root, path, manifest=None):
    K.export_glb(root, path)
    if manifest is not None:
        K.write_json(os.path.splitext(path)[0] + ".json", manifest)


def save_blend(path):
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)


def club_markers(root, reach):
    for name, pos in (("grip", (0, 0, 0)), ("tip", (0, 0, -reach))):
        K.empty(name, pos, root)


def club_extent(root):
    """The Club's extent along Godot Z (min, max) over its meshes."""
    lo, hi = 1e9, -1e9
    for o in root.children_recursive:
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            gz = (K.B2G @ (o.matrix_world @ v.co)).z
            lo, hi = min(lo, gz), max(hi, gz)
    return lo, hi


def snap_tip(root, reach):
    """Scales the Club's meshes along Z so the far end lands exactly on -reach."""
    lo, _ = club_extent(root)
    k = reach / -lo
    for o in root.children_recursive:
        if o.type == "MESH":
            me = o.data
            mw = o.matrix_world
            to_g = K.B2G @ mw
            me.transform(to_g)
            me.transform(Matrix.Diagonal((1, 1, k, 1)))
            me.transform(to_g.inverted())
    bpy.context.view_layer.update()


def fit_radius(fit, centre, axis, reach=0.32):
    """The body's radius round centre across axis (an arm's thickness at a point)."""
    axis = Vector(axis).normalized()
    side = axis.cross(Vector((0, 0, 1))).normalized()
    rs = []
    for i in range(10):
        d = (Matrix.Rotation(2 * math.pi * i / 10, 3, axis) @ side).normalized()
        hit = fit.tree.ray_cast(Vector(centre) + d * reach, -d, reach)
        if hit[0] is not None:
            rs.append((hit[0] - Vector(centre)).length)
    rs.sort()
    return rs[len(rs) // 2] if rs else 0.18


def upright(p, n):
    """A frame at p facing n (its local +Z), its local +Y as close to up as it can."""
    n = Vector(n).normalized()
    x = Vector((0, 1, 0)).cross(n).normalized()
    y = n.cross(x).normalized()
    m = Matrix((x, y, n)).transposed().to_4x4()
    m.translation = Vector(p)
    return m


def code_points(r, h, arm, head):
    """The attach points on a code model (which has none): torso, head, the wrists."""
    out = {"torso": (0, 1.0, 0), "head": tuple(head)}
    for side, s in ((-1, "l"), (1, "r")):
        pv, down = arm_frame(side, r, h, arm)
        out[f"arm_{s}"] = tuple(pv)
        out[f"wrist_{s}"] = tuple(pv + down * (h * arm * 0.96 - 0.2))
    return out


def std_rig(S, fit):
    """The attach points the heavy modeler's bodies carry: torso and head on Body,
    wrist_l / wrist_r on arm_l / arm_r."""
    S.pivot("torso", fit.points["torso"])
    S.pivot("head", fit.points["head"])
    for s in ("l", "r"):
        S.pivot(f"arm_{s}", fit.points[f"arm_{s}"])
        S.pivot(f"wrist_{s}", fit.points[f"wrist_{s}"], f"arm_{s}")


def run_club(animal, here, build, reach, kind, mats):
    S = Set("Club")
    m = mats()
    build(S, m)
    S.finish(prefix="GEO-", rays=14, dist=0.15)
    snap_tip(S.root, reach)
    club_markers(S.root, reach)
    lo, hi = club_extent(S.root)
    man = S.manifest({"animal": animal, "club": kind, "reach": reach, "z_min": round(lo, 4), "z_max": round(hi, 4)})
    export(S.root, os.path.join(OUT, f"{animal}_club.glb"), man)
    save_blend(os.path.join(here, f"{animal}_club.blend"))
    print(f"[parts] {animal} club: {man['tris']} tris, z {lo:.3f}..{hi:.3f} (reach {reach})")


def run_acc(animal, here, fallback, build, mats, wiggles=None):
    a = cli()
    S = Set("Body")
    fit = Fit(fit_path(animal, a.get("fit")), fallback)
    std_rig(S, fit)
    m = mats()
    build(S, m, fit)
    S.finish(blockers=fit.meshes)
    fit.remove()
    man = S.manifest({"animal": animal, "fitted_to": os.path.basename(fit.path), "wiggles": wiggles or {}})
    export(S.root, os.path.join(OUT, f"{animal}_acc.glb"), man)
    save_blend(os.path.join(here, f"{animal}_acc.blend"))
    print(f"[parts] {animal} acc: {man['tris']} tris; " + ", ".join(f"{k} {v['tris']}" for k, v in man["parts"].items()))
