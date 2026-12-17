"""Shared helpers for the Pearl Dragon's builds (dragon.py, dragon_pearl.py, cloud_sea.py):
multi-material bmesh parts, swept tubes, armatures and skinning, keyed clips.
Everything is in Godot space (metres, Y up, front -Z); tiger_kit turns it into Blender's.
(The same helpers the octopus build uses, gathered in one module.)
"""
from math import cos, sin, tau
import bmesh
import bpy
from mathutils import Matrix, Vector

import tiger_kit as K

MATERIALS = {}      # colour name -> bpy material (filled by the build script)


class Mesh:
    """A bmesh whose faces each carry a colour name; becomes one object, one material per colour."""

    def __init__(self):
        self.bm = bmesh.new()
        self.colours = []
        self.weights = None

    def idx(self, colour):
        if colour not in self.colours:
            self.colours.append(colour)
        return self.colours.index(colour)

    def add(self, colour, build):
        """Runs build(bm) on a scratch bmesh and merges it in, all faces in colour."""
        tmp = bmesh.new()
        build(tmp)
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        for p in me.polygons:
            p.material_index = self.idx(colour)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def obj(self, name, smooth=True):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        me.transform(K.G2B)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for c in self.colours:
            me.materials.append(MATERIALS[c])
        if smooth:
            me.shade_smooth()
        return ob


class Parts(dict):
    def __missing__(self, key):
        self[key] = Mesh()
        return self[key]


def frame_basis(normal, xdir):
    n = Vector(normal).normalized()
    x = (Vector(xdir) - n * Vector(xdir).dot(n)).normalized()
    y = n.cross(x)
    return Matrix((x, y, n)).transposed()


def flat(bm, centre, normal, xdir, radii, segs=12, rings=5):
    """A flattened ellipsoid on a surface: radii along xdir, across it, and along the normal."""
    m = Matrix.Translation(Vector(centre)) @ frame_basis(normal, xdir).to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)


def ell(bm, centre, radii, rot=(0, 0, 0), segs=20, rings=12):
    from math import radians
    K.ellipsoid(bm, centre, radii, tuple(radians(a) for a in rot), segs=segs, rings=rings)


def catmull(points, steps):
    pts = [Vector(p) for p in points]
    out = []
    for i, a in enumerate(pts[:-1]):
        p, b, q = pts[max(0, i - 1)], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(steps):
            t = s / steps
            out.append((2*a + (-p+b)*t + (2*p-5*a+4*b-q)*t*t + (-p+3*a-3*b+q)*t*t*t) * 0.5)
    out.append(pts[-1])
    return out


def sweep(mesh, sections, colour, side=(1, 0, 0), sides=10, steps=3, flatten=1.0, under=None, under_cos=0.6):
    """A tube through (x, y, z, radius) sections (Catmull-Rom). flatten < 1 squashes it
    across `side` into a ribbon-like tongue. Faces toward -inner get `under` if given.
    Returns the sampled centreline [(point, radius, tangent)]."""
    samples = catmull(sections, steps)
    bm = mesh.bm
    rings, line = [], []
    side = Vector(side)
    for i, s in enumerate(samples):
        c, r = Vector(tuple(s)[:3]), max(0.006, s[3])
        a = Vector(samples[max(i - 1, 0)][:3])
        b = Vector(samples[min(i + 1, len(samples) - 1)][:3])
        t = (b - a).normalized()
        inner = t.cross(side)
        if inner.length < 1e-4:
            inner = t.cross(Vector((0, 0, 1)))
        inner.normalize()
        other = t.cross(inner).normalized()
        ring = [bm.verts.new(c + (inner*cos(tau*j/sides)*flatten + other*sin(tau*j/sides)) * r) for j in range(sides)]
        rings.append(ring)
        line.append((c, r, t))
    ci = mesh.idx(colour)
    ui = mesh.idx(under) if under else None
    for i in range(len(rings) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            f = bm.faces.new((rings[i][j], rings[i][k], rings[i+1][k], rings[i+1][j]))
            f.material_index = ui if (ui is not None and cos(tau*(j + .5)/sides) < -under_cos) else ci
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        f = bm.faces.new(list(reversed(ring)) if flip else ring)
        f.material_index = ci
    return line


def cap_bm(bm, centre, normal, R, angle, segs=20, rings=5):
    """A spherical cap of radius R round normal, out to angle from it (lids, irises)."""
    from math import sin as s_, cos as c_
    d = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    c = Vector(centre)
    tip = bm.verts.new(c + q @ Vector((0, 0, R)))
    prev = None
    for i in range(1, rings + 1):
        a = angle * i / rings
        row = [bm.verts.new(c + q @ Vector((R*s_(a)*c_(tau*j/segs), R*s_(a)*s_(tau*j/segs), R*c_(a))))
               for j in range(segs)]
        for j in range(segs):
            k = (j + 1) % segs
            bm.faces.new((tip, row[j], row[k]) if prev is None else (prev[j], row[j], row[k], prev[k]))
        prev = row
    # close the cap's back so it is a solid shell
    back = bm.verts.new(c)
    for j in range(segs):
        bm.faces.new((prev[(j + 1) % segs], prev[j], back))


def closed_tube(bm, pts, r, sides=6):
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        u = t.cross(Vector((0, 1, 0)))
        if u.length < 1e-3:
            u = t.cross(Vector((1, 0, 0)))
        u.normalize()
        v = t.cross(u)
        rings.append([bm.verts.new(p + (u*cos(tau*j/sides) + v*sin(tau*j/sides))*r) for j in range(sides)])
    for i in range(n):
        a, b = rings[i], rings[(i + 1) % n]
        for j in range(sides):
            bm.faces.new((a[j], a[(j + 1) % sides], b[(j + 1) % sides], b[j]))


def chain_weights(heads, ends=None, blend=0.9):
    """Weights along a chain of bones [(name, head)] by the nearest bone segment,
    blending half-way into the neighbour at each joint."""
    names = [n for n, _ in heads]
    pts = [Vector(p) for _, p in heads] + ([Vector(ends)] if ends is not None else [])

    def weights(p):
        best, bi, bu = 1e9, 0, 0.0
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            u = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
            d = (a + ab*u - p).length
            if d < best:
                best, bi, bu = d, i, u
        if bi >= len(names):
            return {names[-1]: 1.0}
        if bu > .5 and bi + 1 < len(names):
            w = (bu - .5) * blend
            return {names[bi]: 1 - w, names[bi + 1]: w}
        if bu < .5 and bi > 0:
            w = (.5 - bu) * blend
            return {names[bi]: 1 - w, names[bi - 1]: w}
        return {names[bi]: 1.0}
    return weights


def assign_local(ob, weights):
    """Vertex groups from weights(p) for p in the object's own Godot frame."""
    groups = {}
    for v in ob.data.vertices:
        p = K.B2G @ v.co
        for bone, w in weights(p).items():
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([v.index], w, "REPLACE")


def make_armature(name, joints, matrix_g=Matrix()):
    """An armature object at matrix_g (Godot space) with bones {name: (head, parent)} in its frame."""
    scene = bpy.context.scene
    rig = bpy.data.armatures.new(name + "_rig")
    arm = bpy.data.objects.new(name, rig)
    scene.collection.objects.link(arm)
    arm.matrix_world = K.G2B @ matrix_g @ K.B2G
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for bone, (head, parent) in joints.items():
        eb = rig.edit_bones.new(bone)
        eb.head = K.to_b(Vector(head))
        eb.tail = eb.head + Vector((0, .2, 0))    # bone frame = the armature frame
        if parent:
            eb.parent = rig.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


def skin_to(arm, parts, name):
    """Joins the parts (built in the armature's frame, at the origin), parents and binds them."""
    bpy.ops.object.select_all(action="DESELECT")
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    skin = parts[0]
    skin.data.validate(verbose=False)
    skin.parent = arm
    skin.matrix_parent_inverse = Matrix()
    skin.matrix_basis = Matrix()
    mod = skin.modifiers.new("rig", "ARMATURE")
    mod.object = arm
    skin.name = name
    skin.data.name = name
    return skin


def attach(ob, arm, bone, matrix_g):
    """Hangs ob on a bone, at matrix_g in the armature's Godot frame."""
    ob.parent = arm
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = arm.matrix_world @ (K.G2B @ matrix_g @ K.B2G)
    bpy.context.view_layer.update()


def aim(origin, direction, up=(0, 1, 0)):
    """A Godot-space matrix at origin whose -Z points along direction."""
    z = -Vector(direction).normalized()
    x = Vector(up).cross(z)
    if x.length < 1e-4:
        x = Vector((1, 0, 0))
    x.normalize()
    y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def curve(t, values):
    """Smoothstepped keys [(t, value)]."""
    if t <= values[0][0]:
        return values[0][1]
    for (a, x), (b, y) in zip(values, values[1:]):
        if t <= b:
            u = max(0, (t-a)/(b-a))
            return x + (y-x)*u*u*(3-2*u)
    return values[-1][1]


def key_armature(arm, turn, shift, size, keyed):
    from math import radians
    for bone in arm.pose.bones:
        angles = [radians(a) for a in turn.get(bone.name, (0, 0, 0))]
        bone.rotation_quaternion = (K.G2B @ K.euler_g(*angles) @ K.B2G).to_quaternion()
        bone.location = K.to_b(Vector(shift.get(bone.name, (0, 0, 0))))
        sx, sy, sz = size.get(bone.name, (1, 1, 1))
        bone.scale = (sx, sz, sy)
        bone.keyframe_insert(data_path="rotation_quaternion")
        if bone.name in keyed["loc"]:
            bone.keyframe_insert(data_path="location")
        if bone.name in keyed["scale"]:
            bone.keyframe_insert(data_path="scale")


def to_nla(rigs, clips):
    """glTF export gathers one clip per action across every armature through NLA tracks."""
    for rig in rigs:
        rig.animation_data.action = None
        for name in clips:
            action = bpy.data.actions[name]
            track = rig.animation_data.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, 0, action)
            strip.action_slot = next(s for s in action.slots if s.identifier == "OB" + rig.name)
        for b in rig.pose.bones:
            b.rotation_quaternion = (1, 0, 0, 0)
            b.location = (0, 0, 0)
            b.scale = (1, 1, 1)
    bpy.context.scene.frame_set(0)


def white_col(ob):
    col = ob.data.color_attributes.get("Col") or ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    ob.data.color_attributes.active_color = col


def paint(ob, gloss=(), rough=0.62, gloss_rough=0.38):
    """Bakes every face's material colour into the vertex colour (times the occlusion already in
    "Col") and leaves the object with one white material, "paint" (and "paint_gloss" for faces
    whose colour name is in gloss): one draw call instead of one per colour. Godot's glTF
    import multiplies COLOR_0 into the albedo, so the game shows the same colours.
    Call it after bake_ao and any tone work on "Col", before joining or skinning."""
    me = ob.data
    for key, r in (("paint", rough), ("paint_gloss", gloss_rough)):
        if key not in MATERIALS:
            MATERIALS[key] = K.mat(key, "ffffff", r)
    old = me.color_attributes.get("Col")
    point = [tuple(d.color) for d in old.data] if old is not None else None
    corner = old is not None and old.domain == "CORNER"
    base, shiny = [], []
    for m in me.materials:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        base.append(tuple(bsdf.inputs["Base Color"].default_value)[:3])
        shiny.append(m.name in gloss)
    if old is not None:
        me.color_attributes.remove(old)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    slot = []
    for poly in me.polygons:
        b = base[poly.material_index]
        slot.append(1 if shiny[poly.material_index] else 0)
        for li in poly.loop_indices:
            k = (1, 1, 1) if point is None else point[li if corner else me.loops[li].vertex_index]
            col.data[li].color = (b[0]*k[0], b[1]*k[1], b[2]*k[2], 1.0)
    me.materials.clear()                      # (this resets every face to slot 0)
    me.materials.append(MATERIALS["paint"])
    if any(slot):
        me.materials.append(MATERIALS["paint_gloss"])
        for poly, k in zip(me.polygons, slot):
            poly.material_index = k
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = list(me.color_attributes).index(col)
    return ob


def glow(name, strength, colour=None):
    """Gives a material a soft emission, in its own colour or in the hex colour given
    (the Pearl, the glitch glyphs)."""
    m = MATERIALS[name]
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    c = bsdf.inputs["Base Color"].default_value
    if colour is not None:
        c = (*(K.srgb_to_linear(x) for x in K.hex_rgb(colour)), 1.0)
    bsdf.inputs["Emission Color"].default_value = c
    bsdf.inputs["Emission Strength"].default_value = strength


def export(path, animations=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB",
        export_animations=animations, export_animation_mode="ACTIONS", export_frame_range=False,
        export_force_sampling=True, export_optimize_animation_size=True,
        export_yup=True, export_texcoords=False, export_tangents=False,
        export_vertex_color="ACTIVE", export_cameras=False, export_lights=False, export_extras=True)
