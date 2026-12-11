"""Master Eight-Iron, the Giant Octopus (Boss Rush rung 2, docs/boss-octopus.md):

    blender -b --python art/blender/bosses/octopus.py                        # recommended -> assets/bosses/octopus.glb
    blender -b --python art/blender/bosses/octopus.py -- --variant laird     # -> build/bosses/octopus_laird.glb
    blender -b --python art/blender/bosses/octopus.py -- --variant pro --out /tmp/o.glb --blend

--blend also saves the source as art/blender/bosses/octopus_<variant>.blend.
Review renders: octopus_review.py, then octopus_sheets.py + ../review_sheet.py.

Space: the game's metres, Y up, front -Z (tiger_kit). The model is built at
its game size (scale 1.0). Its origin is on the deck plane (y = 0) at the
stern rail, front -Z toward the deck's centre, which is RAIL_R metres ahead at
(0, 0, -RAIL_R). The rail top is RAIL_TOP above the deck; the sea is below.

The contract with the game:
    Octopus                    root
      body                     the head, mantle, face, four short arms on the stern rail,
                               the caddy bag (an armature: Skeleton3D, skinned "OctoBody")
        spare_0 .. spare_2     the spare clubs in the bag (on the "bag" bone; hide them as it empties)
        head_top, ink_muzzle   empties: over the mantle (effects), at the mouth's tip (ink squirts along its -Z)
      tentacle_0 .. 3          one armature each, origin = its grip spot on the rail (deck level),
                               local -Z toward the deck's centre; placed by default at GRIPS degrees
                               round from the stern on a RAIL_R circle. Clips never key these nodes, only
                               their bones, so the game may move them to any rail spot.
        club_<k>               the held club (on the tip bone); octopus_import.gd renames it "club"
    Bones of tentacle k: t<k>_0 (in the sea) .. t<k>_7 (the coil round the grip).
    Materials iris_l / iris_r: one per eye (the Rage glitch can turn one green).
Clips (24 fps): Idle, PracticeSwing, Swing, Clash, Heave, Ink, Regrip, Stunned, Rage, Defeated,
and for moving a tentacle between rail spots: Sink (18 frames), Slither (24, a loop), Rise (22, the
grip lands on the rail at frame RISE_GRIP = 12). The body's tracks in those three hold Idle.
Every clip moves all four tentacles alike; to swing one tentacle, play only the
tracks under that tentacle's node (see the review NOTES.md).

Round 3 (the polish pass) changed the mesh only: one lofted head and mantle (SPINE), bigger
eyes with fatter pupils and brows, a bigger mouth, the bag's strap as a sash lying on the
mantle, fatter arms with curled tips. Size, nodes, bones, materials and clips are as before.
The soft shading baked into the vertex colour shows in the game since octopus_import.gd
switches it on.
"""
import os
import sys
from collections import defaultdict
from math import cos, radians, sin, tau, pi, sqrt
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import tiger_kit as K
import golf_club as GC

RECOMMENDED = "pro"
RAIL_R = 15.0
RAIL_TOP = 0.9
BODY_SCALE = 1.25                     # the body is sculpted small and grown about BODY_PIVOT
BODY_PIVOT = Vector((0, RAIL_TOP, 0))
GRIPS = [-62.0, -27.0, 27.0, 62.0]   # degrees round from the stern, the octopus's left to right

SKIN = {"skin": "8c2f5e", "skin_dark": "571a42", "belly": "9e3b69", "sucker": "dca0b2", "lips": "c4587a",
        "mouth": "3a1027", "eye": "fff6e6", "iris_l": "e9b23c", "iris_r": "e9b23c", "ink": "1d171d",
        "gold": "d9a441", "shell": "efe3c8", "shell_band": "c0643a", "shell_lip": "f6c9a8", "strap": "7a1b1f"}
VARIANTS = {
    # The club pro: a crisp white golf visor with a jade brim, a gold monocle.
    "pro": {"palette": {**SKIN, "band": "f5f1e6", "brim": "2f7a55", "brim_dark": "1f5a3e"}, "hat": "visor"},
    # The old laird of the links: a tweed flat cap and the same monocle.
    "laird": {"palette": {**SKIN, "band": "a8875a", "brim": "7c6141", "brim_dark": "4e3b28"}, "hat": "cap"},
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    variant, out, blend = os.environ.get("OCTOPUS_VARIANT", RECOMMENDED), None, False
    i = 0
    while i < len(argv):
        if argv[i] == "--variant":
            variant, i = argv[i + 1], i + 1
        elif argv[i] == "--out":
            out, i = argv[i + 1], i + 1
        elif argv[i] == "--blend":
            blend = True
        i += 1
    if variant not in VARIANTS:
        raise SystemExit(f"unknown octopus variant {variant!r}; one of {sorted(VARIANTS)}")
    if out is None:
        out = (ROOT / "assets" / "bosses" / "octopus.glb") if variant == RECOMMENDED \
            else (ROOT / "build" / "bosses" / f"octopus_{variant}.glb")
    return variant, Path(out), blend


VARIANT, DESTINATION, SAVE_BLEND = parse_args()
V = VARIANTS[VARIANT]
PALETTE = {**V["palette"], **GC.PALETTE}

K.reset()
K.clear_mats()
scene = bpy.context.scene
scene.render.fps = 24
materials = {key: K.mat(key, value, GC.SHINY.get(key, 0.75)) for key, value in PALETTE.items()}


def rail_z(x):
    """The stern rail's line in the body frame (it curves toward the deck's centre)."""
    return -(RAIL_R - sqrt(max(0.0, RAIL_R**2 - x * x)))


# --- Multi-material meshes (one bmesh, faces carry a colour) -------------------------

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

    def obj(self, name):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        me.transform(K.G2B)
        ob = bpy.data.objects.new(name, me)
        scene.collection.objects.link(ob)
        for c in self.colours:
            me.materials.append(materials[c])
        me.shade_smooth()
        return ob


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


def sweep(mesh, sections, colour="skin", belly=None, side=(1, 0, 0), sides=14, steps=4, belly_cos=0.72,
          suckers=None, sucker_from=0.0):
    """A tube through (x, y, z, radius) sections (Catmull-Rom), one bmesh. Faces on the
    inner side (tangent x side) get `belly`; suckers: pale discs in two rows along it.
    Returns the sampled centreline [(point, radius)]."""
    samples = catmull(sections, steps)
    bm = mesh.bm
    rings, line = [], []
    side = Vector(side)
    for i, s in enumerate(samples):
        c, r = Vector(tuple(s)[:3]), max(0.012, s[3])
        a = Vector(samples[max(i - 1, 0)][:3])
        b = Vector(samples[min(i + 1, len(samples) - 1)][:3])
        t = (b - a).normalized()
        inner = t.cross(side)
        if inner.length < 1e-4:
            inner = t.cross(Vector((0, 0, 1)))
        inner.normalize()
        other = t.cross(inner).normalized()
        ring = [bm.verts.new(c + (inner*cos(tau*j/sides) + other*sin(tau*j/sides)) * r) for j in range(sides)]
        rings.append(ring)
        line.append((c, r, t, inner, other))
    skin_i, belly_i = mesh.idx(colour), mesh.idx(belly) if belly else None
    for i in range(len(rings) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            f = bm.faces.new((rings[i][j], rings[i][k], rings[i+1][k], rings[i+1][j]))
            mid = cos(tau*(j + .5)/sides)
            f.material_index = belly_i if (belly_i is not None and mid > belly_cos) else skin_i
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        f = bm.faces.new(list(reversed(ring)) if flip else ring)
        f.material_index = skin_i
    if suckers:
        total = sum((line[i+1][0] - line[i][0]).length for i in range(len(line) - 1))
        run, nxt, row = 0.0, sucker_from * total, 0
        for i in range(len(line) - 1):
            c, r, t, inner, other = line[i]
            run += (line[i+1][0] - c).length
            if run < nxt or r < 0.07:
                continue
            ang = 0.38 * (1 if row % 2 else -1)
            d = (inner*cos(ang) + other*sin(ang)).normalized()
            rr = r * 0.36
            mesh.add("sucker", lambda tmp, c=c, d=d, t=t, r=r, rr=rr:
                     flat(tmp, c + d*r*0.98, d, t, (rr, rr, rr*0.32), segs=8, rings=4))
            nxt = run + max(0.13, r * suckers)
            row += 1
    return line


# --- Skinning helpers ------------------------------------------------------------------

def chain_weights(heads, ends=None):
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
            w = (bu - .5) * 0.9
            return {names[bi]: 1 - w, names[bi + 1]: w}
        if bu < .5 and bi > 0:
            w = (.5 - bu) * 0.9
            return {names[bi]: 1 - w, names[bi - 1]: w}
        return {names[bi]: 1.0}
    return weights


def assign(ob, weights):
    groups = {}
    to_g = K.B2G @ ob.matrix_world
    for v in ob.data.vertices:
        p = to_g @ v.co
        for bone, w in weights(p).items():
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([v.index], w, "REPLACE")


def make_armature(name, joints, matrix_g=Matrix()):
    """An armature object at matrix_g (Godot space) with bones {name: (head, parent)} in its frame."""
    rig = bpy.data.armatures.new(name + "_rig")
    arm = bpy.data.objects.new(name, rig)
    scene.collection.objects.link(arm)
    arm.matrix_world = K.G2B @ matrix_g @ K.B2G
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for bone, (head, parent) in joints.items():
        eb = rig.edit_bones.new(bone)
        eb.head = K.to_b(Vector(head))
        eb.tail = eb.head + Vector((0, .2, 0))
        if parent:
            eb.parent = rig.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


def skin_to(arm, parts):
    """Joins the parts (built in the armature's frame), parents and binds them."""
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
    return skin


def attach(ob, arm, bone, matrix_g):
    """Hangs ob on a bone, at matrix_g in the armature's Godot frame."""
    ob.parent = arm
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = arm.matrix_world @ (K.G2B @ matrix_g @ K.B2G)
    bpy.context.view_layer.update()


def club_object(name, length=GC.LENGTH):
    parts = defaultdict(bmesh.new)
    GC.build(parts, length=length)
    objs = [K.obj_from_bm(f"{name}_{c}", bm, materials[c]) for c, bm in parts.items()]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    return ob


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


# --- The body ------------------------------------------------------------------------

BODY = {}       # bone -> (head, parent)


# The head and mantle are ONE lofted form (round 3): ellipses along a spine that rises from the sea
# behind the rail, swells into the head over the rail, pinches a little where the visor sits and
# swells again into the mantle leaning back. Stacked ellipsoids (rounds 1-2) left soft bands on the back.
# (y, z of the spine, half-width in x, half-depth across the spine)
SPINE = [(-2.0, 2.15, 0.55, 0.5), (-1.2, 2.05, 1.25, 1.05), (-0.2, 1.8, 1.55, 1.25), (0.95, 1.38, 1.78, 1.32),
         (2.05, 0.98, 2.0, 1.56), (2.9, 1.3, 1.86, 1.52), (3.72, 1.78, 1.77, 1.48), (4.6, 2.3, 1.96, 1.68),
         (5.4, 2.75, 1.8, 1.58), (6.0, 3.05, 1.34, 1.2), (6.3, 3.2, 0.7, 0.65)]


def loft(bm, spine, around=32, steps=5):
    rows = catmull(spine, steps)
    rings = []
    for i, row in enumerate(rows):
        a, b = rows[max(i - 1, 0)], rows[min(i + 1, len(rows) - 1)]
        t = Vector((0, b[0] - a[0], b[1] - a[1])).normalized()
        depth = Vector((1, 0, 0)).cross(t).normalized()
        c = Vector((0, row[0], row[1]))
        rings.append([bm.verts.new(c + Vector((1, 0, 0))*row[2]*cos(tau*j/around) + depth*row[3]*sin(tau*j/around))
                      for j in range(around)])
    for a, b in zip(rings, rings[1:]):
        for j in range(around):
            k = (j + 1) % around
            bm.faces.new((a[j], a[k], b[k], b[j]))
    for ring, row, nxt in ((rings[0], rows[0], rows[1]), (rings[-1], rows[-1], rows[-2])):
        out = Vector((0, row[0] - nxt[0], row[1] - nxt[1])).normalized()
        tip = bm.verts.new(Vector((0, row[0], row[1])) + out*row[3]*0.6)
        for j in range(around):
            bm.faces.new((tip, ring[j], ring[(j + 1) % around]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def head_shape(bm):
    loft(bm, SPINE)
    for s in (-1, 1):
        ell(bm, (s*1.2, 1.7, 0.7), (0.95, 0.95, 0.95))             # cheeks


def build_body():
    BODY["root"] = ((0, 0.6, 1.5), None)
    BODY["head"] = ((0, 1.6, 1.1), "root")
    BODY["mantle"] = ((0, 3.2, 1.6), "head")
    meshes = Mesh()
    blob = K.blob("octo_head", head_shape, voxel=0.06, smooth=18, faces=5200, material=materials["skin"])
    tree = K.bvh_of(blob)

    # Ink-wash dapples over the mantle: darker spots, bigger toward the top.
    import random
    rnd = random.Random(8)
    for i in range(22):
        a = rnd.uniform(-2.4, 2.4)
        h = rnd.uniform(3.0, 6.0)
        dirv = Vector((sin(a), 0.25 + (h - 3) * 0.35, cos(a) * 0.9 + 0.25)).normalized()
        p, n = K.surface(tree, (0, h, 2.1), dirv)
        if p.z < 0.6 and p.y < 3.9:
            continue    # keep the face clear
        r = 0.12 + 0.12 * (h - 3) / 3 + rnd.uniform(0, .08)
        meshes.add("skin_dark", lambda bm, p=p, n=n, r=r: flat(bm, p + n*0.01, n, (1, 0, 0), (r, r*0.8, 0.03), 10, 4))

    # Eyes: big, set low on the front of the head over the rail, half-lidded and smug.
    eyes = {}
    R = 0.62
    for s, side in ((-1, "l"), (1, "r")):
        d = Vector((s*0.42, 0.12, -1)).normalized()
        hit, _ = K.surface(tree, (s*0.8, 2.22, 0.6), d)
        c = hit - d*0.27
        eyes[side] = (c, d)
        BODY["eye_" + side] = (tuple(c), "head")
        BODY["lid_" + side] = (tuple(c), "head")
        meshes.add("eye", lambda bm, c=c: ell(bm, c, (R, R, R), segs=18, rings=12))
        look = d.lerp(Vector((0, -0.3, -1)).normalized(), 0.45).normalized()
        eyes[side] = (c, d, look)
    return meshes, blob, tree, eyes, R


def cap_bm(bm, centre, normal, R, angle, segs=20, rings=5):
    d = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    c = Vector(centre)
    tip = bm.verts.new(c + q @ Vector((0, 0, R)))
    prev = None
    for i in range(1, rings + 1):
        a = angle * i / rings
        row = [bm.verts.new(c + q @ Vector((R*sin(a)*cos(tau*j/segs), R*sin(a)*sin(tau*j/segs), R*cos(a))))
               for j in range(segs)]
        for j in range(segs):
            k = (j + 1) % segs
            bm.faces.new((tip, row[j], row[k]) if prev is None else (prev[j], row[j], row[k], prev[k]))
        prev = row


def lid_edge(c, axis, R, angle, n=24):
    d = Vector(axis).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    return [c + q @ Vector((R*sin(angle)*cos(tau*j/n), R*sin(angle)*sin(tau*j/n), R*cos(angle))) for j in range(n)]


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


LID = 52     # how far the upper lid's hood reaches down the eyeball (degrees): half-lidded, the pupil clear


def face(parts, tree, eyes, R):
    """Iris (bar pupils), lids, brows, monocle, mouth: each on its own bone."""
    for side, s in (("l", -1), ("r", 1)):
        c, d, look = eyes[side]
        m = parts[f"eye_{side}"]
        m.add(f"iris_{side}", lambda bm: cap_bm(bm, c, look, R*1.012, radians(37), 24, 5))
        # The octopus's pupil: a dark horizontal bar, fat enough to read from the boss camera.
        m.add("ink", lambda bm: flat(bm, c + look*R*1.022, look, (1, 0, 0), (0.25, 0.085, 0.025), 16, 4))
        m.add("eye", lambda bm: flat(bm, c + (look + Vector((-.3*s, .22, 0))).normalized()*R*1.03,
                                    look, (1, 0, 0), (0.075, 0.06, 0.018), 8, 4))
        # The upper lid: a skin hood down to just above the pupil (smug), a dark lash line on its rim.
        up = Vector((0, 1, 0))
        axis = (up*cos(radians(28)) + d*sin(radians(28))).normalized()
        lid = parts[f"lid_{side}"]
        lid.add("skin", lambda bm: cap_bm(bm, c, axis, R*1.07, radians(LID), 24, 6))
        edge = lid_edge(c, axis, R*1.075, radians(LID))
        lid.add("skin_dark", lambda bm: closed_tube(bm, edge, 0.06, 6))
        # A lower lid, a fat soft cheek pushing up under the eye.
        low = (Vector((0, -1, 0)) + d*0.5).normalized()
        lid_low = parts["head"]
        lid_low.add("skin", lambda bm: cap_bm(bm, c, low, R*1.05, radians(33), 18, 4))
        # Brows: thick dark bars. The left lifted high (snooty), the right pinched low over the monocle.
        hi = 1.0 if side == "l" else 0.0
        BODY["brow_" + side] = (tuple(c + up*R*1.15), "head")
        pts = []
        for u in (-1.0, -0.5, 0.0, 0.5, 1.0):
            x = c.x + s*u*R*1.05
            lift = R*(1.55 + 0.25*(1 - u*u)) if hi else R*(1.12 + 0.1*(1 - u*u) + 0.14*u)
            q, n = K.surface(tree, (x, c.y + lift, c.z + 0.7), (s*0.3, 0.25, -1))
            pts.append((q + n*0.07, n))
        widths = (0.06, 0.14, 0.18, 0.14, 0.05)
        sweep(parts["brow_" + side], [(*p, w) for (p, _), w in zip(pts, widths)], colour="skin_dark", sides=10, steps=3)
    # Monocle on the right eye: a gold ring with a chain down to the mantle.
    c, d, look = eyes["r"]
    BODY["monocle"] = (tuple(c + d*R*1.1), "head")
    mono = parts["monocle"]
    rim = d.lerp(look, 0.6).normalized()      # square to the gaze, so the ring frames the iris from the deck
    ring_c = c + rim*R*1.12
    q = Vector((0, 0, 1)).rotation_difference(rim)
    pts = [ring_c + q @ Vector((R*0.92*cos(tau*j/28), R*0.92*sin(tau*j/28), 0)) for j in range(28)]
    mono.add("gold", lambda bm: closed_tube(bm, pts, 0.07, 8))
    low = min(pts, key=lambda p: p.y + 0.3*p.x)
    chain = [low]
    for k in range(1, 9):
        t = k / 8
        target = Vector((1.5, 1.0, 0.2))
        p = low.lerp(target, t) + Vector((0, -0.35*sin(t*pi), 0))
        hit, n = K.surface(tree, p, (p.x*0.6, 0, -1))
        chain.append(hit + n*0.06 if hit.z > p.z - 0.4 else p)
    for k, p in enumerate(chain):
        mono.add("gold", lambda bm, p=p, k=k: ell(bm, p, (0.045, 0.045, 0.045), segs=6, rings=4))
    # The mouth: a small pursed funnel just off-centre under the eyes.
    mdir = Vector((0.18, -0.22, -1)).normalized()
    base, n = K.surface(tree, (0.2, 1.38, 0.5), mdir)
    BODY["mouth"] = (tuple(base), "head")
    tip = base + mdir*0.5
    sweep(parts["mouth"], [(*(base - mdir*0.25), 0.4), (*(base + mdir*0.12), 0.35), (*(base + mdir*0.36), 0.27)], colour="skin", sides=18, steps=3)
    parts["mouth"].add("lips", lambda bm: flat(bm, tip - mdir*0.05, mdir, (1, 0, 0), (0.29, 0.21, 0.11), 18, 8))
    parts["mouth"].add("mouth", lambda bm: flat(bm, tip + mdir*0.035, mdir, (1, 0, 0), (0.14, 0.075, 0.035), 12, 4))
    return tip, mdir


def hat(parts, tree):
    """Variant headwear on the mantle bone."""
    if V["hat"] == "visor":
        centre = Vector((0, 3.72, 1.7))
        tilt = Matrix.Rotation(radians(14), 3, "X")
        band = []
        for i in range(48):
            a = tau * i / 48
            dv = tilt @ Vector((sin(a), 0, -cos(a)))
            p, _ = K.surface(tree, centre, dv)
            band.append(p + dv*0.02)
        hm = parts["mantle"]
        for k, (dy, r) in enumerate(((-0.12, 0.09), (0.0, 0.10), (0.12, 0.09))):
            hm.add("band", lambda bm, dy=dy, r=r: closed_tube(bm, [p + Vector((0, dy, 0)) for p in band], r, 6))
        # The brim: a broad jade shade out over the eyes (the brightest thing from above, pointing ahead).
        fr = [i for i in range(48) if i <= 11 or i >= 37]
        fr = fr[fr.index(37):] + fr[:fr.index(37)]
        inner = [band[i] + Vector((0, -0.08, 0)) for i in fr]
        outer = []
        for k, i in enumerate(fr):
            a = tau * i / 48
            f = cos(a)
            dv = Vector((sin(a)*0.6, 0, -1)).normalized()
            outer.append(band[i] + dv*(0.35 + 0.75*max(0, f)**0.8) + Vector((0, -0.3 - 0.15*max(0, f), 0)))
        def brim(bm, inner=inner, outer=outer):
            top = [(bm.verts.new(a + Vector((0, .035, 0))), bm.verts.new(b + Vector((0, .035, 0)))) for a, b in zip(inner, outer)]
            bot = [(bm.verts.new(a - Vector((0, .035, 0))), bm.verts.new(b - Vector((0, .035, 0)))) for a, b in zip(inner, outer)]
            for i in range(len(top) - 1):
                bm.faces.new((top[i][0], top[i+1][0], top[i+1][1], top[i][1]))
                bm.faces.new((bot[i][1], bot[i+1][1], bot[i+1][0], bot[i][0]))
                bm.faces.new((top[i][1], top[i+1][1], bot[i+1][1], bot[i][1]))
                bm.faces.new((bot[i][0], bot[i+1][0], top[i+1][0], top[i][0]))
            bm.faces.new((top[0][0], top[0][1], bot[0][1], bot[0][0]))
            bm.faces.new((bot[-1][0], bot[-1][1], top[-1][1], top[-1][0]))
        hm.add("brim", brim)
        p = band[0]
        hm.add("brim_dark", lambda bm: flat(bm, p + Vector((0, 0.02, -0.11)), (0, 0, -1), (1, 0, 0), (0.18, 0.14, 0.04), 12, 4))
    else:
        top, n = K.surface(tree, (0, 4.6, 2.3), (0, 0.9, 0.42))
        hm = parts["mantle"]
        seat = top - n*0.3
        hm.add("band", lambda bm: flat(bm, seat, n, (1, 0, 0), (1.42, 1.5, 0.62), 22, 10))
        hm.add("brim_dark", lambda bm: closed_tube(bm, lid_edge(seat - n*0.02, n, 1.38, radians(90), 40), 0.09, 6))
        peak = seat + Vector((0, 0.05, -1.25))
        hm.add("brim", lambda bm: flat(bm, peak, (n + Vector((0, 0, -0.6))).normalized(), (1, 0, 0), (0.95, 0.55, 0.07), 18, 6))
        hm.add("brim", lambda bm: flat(bm, seat + n*0.62, n, (1, 0, 0), (0.12, 0.12, 0.07), 10, 4))


def surface_band(bm, pts, width, thick):
    """A closed band lying on a surface: pts [(point, normal)] round the loop."""
    n = len(pts)
    rows = []
    for i, (p, nrm) in enumerate(pts):
        t = (pts[(i + 1) % n][0] - pts[i - 1][0]).normalized()
        side = nrm.cross(t).normalized()
        a, b = p + side*width/2, p - side*width/2
        rows.append((bm.verts.new(a - nrm*thick), bm.verts.new(a + nrm*thick), bm.verts.new(b + nrm*thick), bm.verts.new(b - nrm*thick)))
    for i in range(n):
        r0, r1 = rows[i], rows[(i + 1) % n]
        for j in range(4):
            k = (j + 1) % 4
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def caddy(parts, tree):
    """A tall auger shell slung on the right shoulder as a golf bag, a red strap across the mantle."""
    top = Vector((2.2, 4.35, 2.6))
    axis = Vector((0.42, -1, 0.42)).normalized()
    BODY["bag"] = (tuple(top - axis*0.3), "mantle")
    L = 3.0
    sections = []
    for i in range(25):
        t = i / 24
        whorl = (t * 6) % 1.0
        r = (0.66 - 0.5*t) * (0.86 + 0.14*(1 - whorl)**0.5)
        sections.append((*(top + axis*L*t), r))
    sections.append((*(top + axis*(L + 0.2)), 0.02))
    m = parts["bag"]
    line = sweep(m, sections, colour="shell", sides=16, steps=1)
    # Rust bands along the bottom of each whorl, painted afterward by height along the axis.
    lip = [top + (Vector((cos(a), 0, sin(a))) - axis*Vector((cos(a), 0, sin(a))).dot(axis)).normalized()*0.7
           for a in [tau*j/24 for j in range(24)]]
    m.add("shell_lip", lambda bm: closed_tube(bm, lip, 0.11, 8))
    for w in range(1, 6):
        t = w / 6 - 0.03
        c = top + axis*L*t
        r = (0.66 - 0.5*t) * 0.99
        ring = [c + (Vector((cos(a), 0, sin(a))) - axis*Vector((cos(a), 0, sin(a))).dot(axis)).normalized()*r
                for a in [tau*j/20 for j in range(20)]]
        m.add("shell_band", lambda bm, ring=ring, r=r: closed_tube(bm, ring, 0.07 * (1 - t*0.5), 6))
    # The strap: from the bag's top, over the mantle's front, round under the left.
    # A closed sash over the mantle, all of it above the visor: low on the right where the bag
    # hangs, up across the front of the dome and over its left shoulder, back down behind.
    pts = []
    n_strap = 44
    centre = Vector((0, 5.05, 2.5))
    fwd, slope = Vector((0, 0.12, -1)).normalized(), Vector((0.84, -0.54, 0)).normalized()
    for k in range(n_strap):
        a = tau * k / n_strap
        p, n = K.surface(tree, centre, slope*cos(a) + fwd*sin(a))
        pts.append((p, n))
    strap = parts["mantle"]
    strap.add("strap", lambda bm: surface_band(bm, pts, 0.32, 0.07))
    return top, axis


def body_arms(parts):
    """Four short arms over the stern rail, on either side of the head; suckers grip the rail."""
    for s, side in ((-1, "l"), (1, "r")):
        for k, xr in enumerate((1.85, 3.05)):
            x = s*xr
            zr = rail_z(x)
            name = f"arm_{side}{k}"
            curl = s*(0.55 if k else -0.42)
            path = [(x*0.45, 0.0, 1.5, 0.6), (x*0.8, 0.55, 0.9, 0.54), (x, RAIL_TOP + 0.36, zr + 0.25, 0.45),
                    (x*1.03, 0.8, zr - 0.6, 0.36), (x*1.06, 0.27, zr - 1.2, 0.26),
                    (x*1.08 + curl*0.35, 0.17, zr - 1.75, 0.17), (x*1.08 + curl*0.95, 0.2, zr - 1.98, 0.105),
                    (x*1.08 + curl*1.35, 0.36, zr - 1.72, 0.06), (x*1.08 + curl*1.05, 0.5, zr - 1.5, 0.03)]
            BODY[name] = (path[1][:3], "root")
            BODY[name + "b"] = (path[3][:3], name)
            m = parts[name]
            sweep(m, path, colour="skin", belly="belly", suckers=1.1,
                  sucker_from=0.25)
            parts[name].weights = chain_weights([(name, path[1][:3]), (name + "b", path[3][:3])], path[-1][:3])


class Parts(dict):
    def __missing__(self, key):
        self[key] = Mesh()
        return self[key]


def build_body_object():
    meshes, blob, tree, eyes, R = build_body()
    parts = Parts()
    parts["mantle"] = meshes   # the dapples ride the mantle
    tip, mdir = face(parts, tree, eyes, R)
    hat(parts, tree)
    bag_top, bag_axis = caddy(parts, tree)
    body_arms(parts)
    # Head blob: root low, head, mantle above.
    def head_w(p):
        if p.y < 0.4:
            u = max(0.0, min(1.0, (p.y + 0.6) / 1.0))
            return {"root": 1 - u, "head": u} if u > 0 else {"root": 1.0}
        if p.y > 2.9:
            u = max(0.0, min(1.0, (p.y - 2.9) / 0.9))
            return {"head": 1 - u, "mantle": u} if u < 1 else {"mantle": 1.0}
        return {"head": 1.0}
    assign(blob, head_w)
    objs = [blob]
    for bone, mesh in parts.items():
        ob = mesh.obj(f"octo_{bone}")
        w = mesh.weights or (head_w if bone == "mantle" else (lambda p, b=bone: {b: 1.0}))
        assign(ob, w)
        objs.append(ob)
    # Sculpted at 1/BODY_SCALE; grown about the rail top so the arms still sit on it.
    grow = Matrix.Translation(BODY_PIVOT) @ Matrix.Diagonal((BODY_SCALE,) * 3 + (1,)) @ Matrix.Translation(-BODY_PIVOT)
    for ob in objs:
        ob.data.transform(K.G2B @ grow @ K.B2G)
    for bone, (head, parent) in list(BODY.items()):
        BODY[bone] = (tuple(grow @ Vector(head)), parent)
    bag_top, tip = grow @ bag_top, grow @ tip
    arm = make_armature("body", BODY)
    K.bake_ao(objs, rays=16, dist=0.7, floor=0.7, height=6.0, height_k=0.08)
    skin = skin_to(arm, objs)
    skin.name = "OctoBody"
    # Spare clubs in the bag, heads up.
    spares = []
    for i, (dx, dz, lean) in enumerate(((-0.18, 0.12, 6), (0.2, 0.0, -4), (0.0, -0.2, 0))):
        ob = club_object(f"spare_{i}", length=1.9)
        head = bag_top + Vector((dx, 0.95 + 0.12*i, dz)) - bag_axis*0.0
        grip = head + bag_axis*1.9
        m = aim(grip, head - grip, up=(1, 0, 0))
        attach(ob, arm, "bag", m @ Matrix.Rotation(radians(60*i - 40), 4, "Z"))
        spares.append(ob)
    # Effect anchors.
    for name, bone, pos in (("head_top", "mantle", tuple(grow @ Vector((0, 6.5, 3.0)))), ("ink_muzzle", "mouth", tuple(tip + mdir*0.1))):
        e = bpy.data.objects.new(name, None)
        scene.collection.objects.link(e)
        m = aim(Vector(pos), mdir if name == "ink_muzzle" else Vector((0, 0, -1)))
        attach(e, arm, bone, m)
    return arm, skin


# --- Tentacles -------------------------------------------------------------------------

GRIP_O = Vector((0, 4.62, -1.08))        # the club's butt in the tentacle's frame, at rest
GRIP_D = Vector((0, -1, -0.42)).normalized()


def tentacle_path():
    """The rest centreline: up out of the sea, over the rail, rearing up; a coil round the grip."""
    base = [(0, -2.7, 1.55, 0.68), (0, -1.25, 1.1, 0.65), (0, 0.25, 0.72, 0.6), (0, RAIL_TOP + 0.5, 0.1, 0.54),
            (0, 1.62, -0.8, 0.48), (0, 2.35, -1.45, 0.41), (0, 3.3, -1.6, 0.32)]
    e1 = GRIP_D.cross(Vector((1, 0, 0))).normalized()
    e2 = GRIP_D.cross(e1).normalized()
    incoming = Vector(base[-1][:3])
    axis_pt = GRIP_O + GRIP_D*0.55
    off = (incoming - axis_pt)
    off = (off - GRIP_D*off.dot(GRIP_D)).normalized()
    phi0 = Vector((off.dot(e1), off.dot(e2))).angle_signed(Vector((1, 0))) * -1
    coil = []
    n = 7
    for k in range(n):
        u = k / (n - 1)
        phi = phi0 + u * tau * 1.2
        s = 0.6 - 0.45*u
        r = 0.2 - 0.12*u
        p = GRIP_O + GRIP_D*s + (e1*cos(phi) + e2*sin(phi)) * (0.085 + r)
        coil.append((*p, r))
    return base + coil


def build_tentacle(k):
    path = tentacle_path()
    names = [f"t{k}_{i}" for i in range(8)]
    heads = [path[i][:3] for i in (1, 2, 3, 4, 5, 6)] + [path[7][:3], path[10][:3]]
    joints = {}
    for i, (n, h) in enumerate(zip(names, heads)):
        joints[n] = (h, names[i - 1] if i else None)
    a = radians(GRIPS[k])
    spot = Vector((RAIL_R*sin(a), 0, -RAIL_R + RAIL_R*cos(a)))
    place = Matrix.Translation(spot) @ Matrix.Rotation(a, 4, "Y")
    arm = make_armature(f"tentacle_{k}", joints, place)
    m = Mesh()
    sweep(m, path, colour="skin", belly="belly", suckers=1.05, sucker_from=0.2, sides=14, steps=4)
    ob = m.obj(f"tentacle_{k}_skin")
    ob.matrix_world = arm.matrix_world
    assign_local(ob, chain_weights(list(zip(names, heads)), path[-1][:3]))
    K.bake_ao([ob], rays=12, dist=0.5, floor=0.75)
    skin = skin_to(arm, [ob])
    skin.name = f"tentacle_{k}_skin"
    club = club_object(f"club_{k}")
    attach(club, arm, names[-1], aim(GRIP_O, GRIP_D, up=(1, 0, 0)))
    return arm, club


def assign_local(ob, weights):
    """Like assign(), but in the object's own (armature-local) Godot frame."""
    groups = {}
    for v in ob.data.vertices:
        p = K.B2G @ v.co
        for bone, w in weights(p).items():
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([v.index], w, "REPLACE")


# --- Animation -------------------------------------------------------------------------

def curve(t, values):
    if t <= values[0][0]:
        return values[0][1]
    for (a, x), (b, y) in zip(values, values[1:]):
        if t <= b:
            u = max(0, (t-a)/(b-a))
            return x + (y-x)*u*u*(3-2*u)
    return values[-1][1]


CLIPS = {"Idle": 48, "PracticeSwing": 36, "Swing": 22, "Clash": 24, "Heave": 36, "Ink": 24,
         "Regrip": 30, "Stunned": 36, "Rage": 36, "Defeated": 48,
         # Moving a tentacle to another rail spot (round 2): one tentacle's tracks only.
         "Sink": 18, "Slither": 24, "Rise": 22}
TRAVEL = ("Sink", "Slither", "Rise")
RISE_GRIP = 12          # the frame of Rise where the grip slaps onto the rail

# Idle's held pose (its curl over the rail, the club held out): the clips that start and end
# near it (Heave, Ink, Regrip, Sink, Rise) are layered on it so they blend in and out of Idle.
IDLE_BASE = {3: (-26, 0, 0), 4: (-8, 0, 0), 5: (0, 0, 0), 6: (50, 0, 0), 7: (15, 0, 0)}
# Under the rail, outboard along the hull, as Sink ends, Slither loops and Rise starts.
SUB_SHIFT = (0, -4.3, 0.8)
SUB_BASE = {0: (10, 0, 0), 1: (10, 0, 0), 2: (30, 0, 0), 3: (45, 0, 0), 4: (20, 0, 0), 5: (0, 0, 0),
            6: (15, 0, 0), 7: (0, 0, 0)}


def body_pose(clip, t, turn, shift, size):
    if clip in TRAVEL:      # a tentacle travels; the body stays in Idle (don't play these on the body)
        clip, t = "Idle", (t * CLIPS[clip] / CLIPS["Idle"]) % 1.0
    w = sin(t*tau)
    lids = lambda a: [turn.__setitem__("lid_" + s, (a, 0, 0)) for s in "lr"]
    if clip == "Idle":
        size["mantle"] = (1 + .03*w, 1 + .045*w, 1 + .03*w)
        turn["head"] = (1.5*w, 4*sin(t*tau + .6), 0)
        look = curve(t, [(0, 0), (.15, 0), (.22, 1), (.45, 1), (.52, -1), (.75, -1), (.82, 0), (1, 0)])
        for s in "lr":
            turn["eye_" + s] = (0, 18*look, 0)
        blink = curve(t, [(0, 0), (.86, 0), (.9, 1), (.95, 0), (1, 0)])
        lids(-38*blink)
        turn["brow_l"] = (0, 0, -8*curve(t, [(0, 0), (.3, 0), (.36, 1), (.5, 1), (.56, 0), (1, 0)]))
        for i, s in enumerate(("l0", "l1", "r0", "r1")):
            tap = max(0.0, sin((t*4 + i*0.25)*tau))
            turn[f"arm_{s}b"] = (14*tap, 0, 0)
        turn["bag"] = (2*sin(t*tau + 1), 0, 2*w)
        turn["monocle"] = (0, 0, 3*sin(t*tau*2))
    elif clip == "PracticeSwing":
        watch = sin(t*tau*2)
        turn["head"] = (-4, -9*watch, 4*watch)
        lids(-10)
        turn["brow_l"] = (0, 0, -12)
        tsk = curve(t, [(0, 0), (.78, 0), (.84, 1), (.9, 0), (.95, 1), (1, 0)])
        size["mouth"] = (1 - .25*tsk, 1 + .1*tsk, 1)
        turn["mouth"] = (0, 18*tsk, 0)
        size["mantle"] = (1, 1 + .02*w, 1)
    elif clip == "Swing":
        sw = curve(t, [(0, 0), (.35, 1), (.55, -1), (1, -1.2)])
        turn["head"] = (-6*abs(sw), -12*sw, 5*sw)
        turn["mantle"] = (0, 10*sw, -5*sw)
        lids(8)
        for s in "lr":
            turn["brow_" + s] = (6, 0, 0)
        size["mouth"] = (.8, 1.1, 1)
    elif clip == "Clash":
        jolt = curve(t, [(0, 0), (.1, 1), (.6, .9), (1, .55)])
        turn["head"] = (14*jolt, 0, -6*jolt)
        turn["mantle"] = (8*jolt, 0, 0)
        lids(32*jolt)
        for s in "lr":
            turn["eye_" + s] = (-8*jolt, 0, 0)
            turn["brow_" + s] = (-15*jolt, 0, 0)
            shift["brow_" + s] = (0, .55*jolt, -.1*jolt)
        size["mouth"] = (1 + .5*jolt, 1 + .7*jolt, 1)
        pop = curve(t, [(0, 0), (.12, 0), (.32, 1), (.55, .82), (.75, 1), (1, .95)])
        shift["monocle"] = (.05*pop, -.75*pop, -.45*pop)
        turn["monocle"] = (-40*pop, 0, 25*pop)
    elif clip == "Heave":
        tug = curve(t, [(0, 0), (.25, 1), (.4, .6), (.65, 1), (.8, .5), (1, 0)])
        shift["root"] = (0, -.4*tug, .2*tug)
        turn["head"] = (8*tug, 0, 0)
        size["mantle"] = (1 + .08*tug, 1 - .1*tug, 1 + .08*tug)
        lids(-26*tug)
        for s, sg in (("l", -1), ("r", 1)):
            turn["brow_" + s] = (-10*tug, 0, sg*12*tug)
        size["mouth"] = (.75, .7, 1)
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}"] = (-14*tug, 0, 0)
            turn[f"arm_{s}b"] = (-18*tug, 0, 0)
    elif clip == "Ink":
        squeeze = curve(t, [(0, 0), (.3, 1), (.42, -1), (.7, -.6), (1, 0)])
        size["mantle"] = (1 + .1*squeeze, 1 + .14*squeeze, 1 + .1*squeeze)
        turn["head"] = (-12*max(0, -squeeze), 0, 0)
        lids(-30*max(0, squeeze))
        blow = curve(t, [(0, 0), (.35, 0), (.45, 1), (.7, 1), (1, 0)])
        size["mouth"] = (1 + .4*blow, 1 + .4*blow, 1 + .9*blow)
    elif clip == "Regrip":
        reach = curve(t, [(0, 0), (.25, 1), (.6, 1), (.85, 0), (1, 0)])
        turn["head"] = (0, -24*reach, -6*reach)
        for s in "lr":
            turn["eye_" + s] = (0, -25*reach, 0)
        turn["arm_r1"] = (55*reach, 0, 25*reach)
        turn["arm_r1b"] = (60*reach, 0, 0)
        rattle = sin(t*tau*6) * reach
        turn["bag"] = (6*rattle, 0, 5*rattle)
        lids(-6)
    elif clip == "Stunned":
        shift["root"] = (.05*w, -.7, -.95)
        turn["root"] = (-9, 0, 4*w)
        turn["head"] = (-14 + 2*cos(t*tau), 0, 7*w)
        size["mantle"] = (1.05, .92, 1.05)
        turn["mantle"] = (-8, 0, -6*w)
        w2, c2 = sin(2*t*tau), cos(2*t*tau)
        turn["eye_l"] = (22*w2, 22*c2, 0)
        turn["eye_r"] = (-22*w2, -22*c2, 0)
        lids(-20)
        size["mouth"] = (1.1, 1.35, 1)
        turn["monocle"] = (0, 0, 22*w)
        shift["monocle"] = (0, -.35, -.2)
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}b"] = (20, 0, 0)
    elif clip == "Rage":
        puff = curve(t, [(0, 0), (.25, 1), (1, 1)])
        pound = max(0.0, sin(t*tau*3)) * curve(t, [(0, 0), (.2, 1), (1, 1)])
        size["mantle"] = (1 + .16*puff, 1 + .12*puff, 1 + .16*puff)
        turn["head"] = (-8*puff + 3*sin(t*tau*6), 0, 0)
        lids(26*puff)
        for s, sg in (("l", -1), ("r", 1)):
            turn["brow_" + s] = (10*puff, 0, sg*-34*puff)
            shift["brow_" + s] = (sg*-.12*puff, (-.3 if s == "l" else -.12)*puff, -.08*puff)
        size["mouth"] = (1 + .5*puff, 1 + .9*puff, 1 + .3*puff)
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}"] = (-30*pound, 0, 0)
            turn[f"arm_{s}b"] = (-20*pound, 0, 0)
        turn["bag"] = (6*sin(t*tau*6)*puff, 0, 0)
    elif clip == "Defeated":
        sink = curve(t, [(0, 0), (.25, .1), (1, 1)])
        shift["root"] = (0, -6.8*sink, 2.4*sink)
        turn["root"] = (22*sink, 0, 8*sin(t*tau*1.5)*sink)
        turn["head"] = (-10*curve(t, [(0, 0), (.2, 1), (1, .4)]), 0, 0)
        w2, c2 = sin(2*t*tau), cos(2*t*tau)
        turn["eye_l"] = (22*w2, 22*c2, 0)
        turn["eye_r"] = (-22*w2, -22*c2, 0)
        lids(-24)
        size["mouth"] = (1.2, 1.4, 1)
        drag = curve(t, [(0, 0), (.5, .3), (1, 1)])
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}"] = (30*drag, 0, 0)
            turn[f"arm_{s}b"] = (-40*drag, 0, 0)


def layer(turn, n, base, weight=1.0):
    """Adds base (a {bone index: angles} pose) under what the clip set, by weight."""
    for i, a in base.items():
        cur = turn.get(n(i), (0, 0, 0))
        turn[n(i)] = tuple(c + x*weight for c, x in zip(cur, a))


def curl_wave(turn, n, t, ph, amp, cycles=1, bones=(1, 2, 3, 4, 5)):
    """A wave travelling up the tentacle (from the sea to the tip): a slow side sway and a curl,
    whole cycles per clip so loops close."""
    for j, i in enumerate(bones):
        a = (cycles*t + ph - 0.13*j)*tau
        cur = turn.get(n(i), (0, 0, 0))
        turn[n(i)] = (cur[0] + amp*0.6*sin(a + 1.3), cur[1], cur[2] + amp*sin(a))


def tentacle_pose(clip, t, k, turn, shift):
    n = lambda i: f"t{k}_{i}"
    ph = k * 0.37
    w = sin((t + ph)*tau)
    if clip == "Idle":
        turn[n(3)] = (-26 + 4*w, 8*sin((t + ph)*tau), 0)
        turn[n(4)] = (-8 + 4*w, 0, 0)
        turn[n(5)] = (-6*w, 0, 0)
        turn[n(6)] = (50, 14*sin(2*(t + ph)*tau), 0)     # the waggle, the club held out over the deck
        turn[n(7)] = (15, 0, 0)
        curl_wave(turn, n, t, ph, 5, cycles=1)            # a slow sway rolling up the length
    elif clip == "Sink":
        # Let go: a little lift and a flick of the tip, then slide down outboard, out of sight.
        lift = curve(t, [(0, 0), (.15, 1), (.3, 0), (1, 0)])
        flick = curve(t, [(0, 0), (.1, 0), (.2, 1), (.32, -.6), (.45, 0), (1, 0)])
        go = curve(t, [(0, 0), (.18, 0), (1, 1)])
        layer(turn, n, IDLE_BASE, 1 - go)
        layer(turn, n, SUB_BASE, go)
        turn[n(6)] = (turn[n(6)][0] - 45*flick, 25*flick, 0)
        turn[n(7)] = (turn[n(7)][0] - 50*flick, 0, 30*flick)
        turn[n(5)] = (turn[n(5)][0] + 20*flick, 0, 0)
        shift[n(0)] = (0, .3*lift + SUB_SHIFT[1]*go, .05*lift + SUB_SHIFT[2]*go)
        curl_wave(turn, n, t, ph, 6*go, cycles=1)
    elif clip == "Slither":
        # Travelling along the hull under the rail: an undulation rolling down the length,
        # the body bobbing, and the tip breaking the surface once a cycle.
        layer(turn, n, SUB_BASE)
        for j, i in enumerate((1, 2, 3, 4, 5, 6)):
            a = (t - 0.16*j)*tau
            cur = turn[n(i)]
            turn[n(i)] = (cur[0] + 7*sin(a + 1.0), cur[1], cur[2] + 16*sin(a))
        breach = max(0.0, sin((t - .2)*tau))**2
        for i, a in ((3, -25), (4, -20), (5, -25), (6, -25)):
            turn[n(i)] = (turn[n(i)][0] + a*breach, turn[n(i)][1], turn[n(i)][2])
        shift[n(0)] = (0, SUB_SHIFT[1] + .12*sin(t*tau), SUB_SHIFT[2])
    elif clip == "Rise":
        # Burst up outboard, arc over the rail and slap the grip down on it (frame RISE_GRIP),
        # squash, and settle into Idle's held pose.
        g = RISE_GRIP / CLIPS["Rise"]
        up = curve(t, [(0, 0), (.32, .85), (.45, 1.08), (g, 1), (1, 1)])
        over = curve(t, [(0, 0), (.3, 0), (g, 1), (1, 1)])
        slap = curve(t, [(0, 0), (g - .04, 0), (g, 1), (g + .12, -.35), (g + .24, .12), (.9, 0), (1, 0)])
        layer(turn, n, SUB_BASE, 1 - over)
        layer(turn, n, IDLE_BASE, over)
        rear = curve(t, [(0, 0), (.25, 1), (g - .02, .6), (g, 0), (1, 0)])
        turn[n(3)] = (turn[n(3)][0] - 25*rear + 12*slap, 0, 0)
        turn[n(4)] = (turn[n(4)][0] - 20*rear + 10*slap, 0, 0)
        turn[n(6)] = (turn[n(6)][0] + 30*rear - 12*slap, 0, 0)
        shift[n(0)] = (0, SUB_SHIFT[1]*(1 - up) + .5*max(0.0, up - 1)*4 - .2*max(0.0, slap),
                       SUB_SHIFT[2]*(1 - over))
        curl_wave(turn, n, t, ph, 5*curve(t, [(0, 0), (.8, 0), (1, 1)]), cycles=1)
    elif clip == "PracticeSwing":
        sw = curve(t, [(0, 0), (.15, 1), (.32, -.7), (.5, .9), (.68, -.6), (.85, .1), (1, 0)])
        turn[n(3)] = (-30 + 8*abs(sw), 40*sw, 0)
        turn[n(4)] = (-10, 0, 0)
        turn[n(5)] = (-4, 10*sw, 0)
        turn[n(6)] = (24 + 26*(1 - min(1.0, abs(sw)*3)), 18*sw, 0)
        turn[n(7)] = (15*(1 - min(1.0, abs(sw)*3)), 0, 0)
    elif clip == "Swing":
        # Back and up over the shoulder, then a big flat sweep across the deck in front,
        # low through impact (t .45-.55), and a high follow-through on the far side.
        sw = curve(t, [(0, 0), (.36, 1), (.56, -.9), (1, -1.25)])
        low = curve(t, [(0, .35), (.36, -.35), (.47, 1), (.56, 1), (1, -.2)])
        turn[n(2)] = (-8*max(0, low), 0, 0)
        turn[n(3)] = (-22 - 37*low, 82*sw, 0)
        turn[n(4)] = (-12*low, 0, 0)
        turn[n(5)] = (30*low, 10*sw, 0)
        hold = curve(t, [(0, 1), (.3, 0), (1, 0)])     # from Idle's held-out club
        turn[n(6)] = (12 + 38*low + 24*hold, 30*sw, 0)
        turn[n(7)] = (25*max(0, low) + 15*hold, 0, 0)
    elif clip == "Clash":
        rec = curve(t, [(0, 0), (.12, 1), (.5, .7), (1, .2)])
        flail = sin(t*tau*3) * (1 - t)
        turn[n(3)] = (14*rec, -20 + 25*rec, 0)
        turn[n(4)] = (30*rec, 0, 10*flail)
        turn[n(5)] = (20*rec + 15*flail, 0, 0)
        turn[n(6)] = (25*rec - 20*flail, 30*flail, 0)
        turn[n(7)] = (0, 0, 40*rec)    # the coil springs open: an empty hand
    elif clip == "Heave":
        tug = curve(t, [(0, 0), (.25, 1), (.4, .6), (.65, 1), (.8, .5), (1, 0)])
        shift[n(0)] = (0, -.7*tug, .25*tug)
        turn[n(2)] = (-10*tug, 0, 0)
        turn[n(3)] = (40*tug, 0, 0)
        turn[n(4)] = (25*tug, 0, 0)
        turn[n(5)] = (-10*tug, 0, 0)
        turn[n(6)] = (-25*tug, 0, 0)
        layer(turn, n, IDLE_BASE, 1 - .6*tug)
        curl_wave(turn, n, t, ph, 4, cycles=1)
    elif clip == "Ink":
        rear = curve(t, [(0, 0), (.35, 1), (.7, 1), (1, 0)])
        turn[n(4)] = (10*rear, 0, 0)
        turn[n(6)] = (12*rear, 0, 0)
        layer(turn, n, IDLE_BASE)
        curl_wave(turn, n, t, ph, 4, cycles=1)
    elif clip == "Regrip":
        dip = curve(t, [(0, 0), (.3, 1), (.55, 1), (.85, 0), (1, 0)])
        turn[n(2)] = (40*dip, 0, 0)
        turn[n(3)] = (85*dip, 0, 0)
        turn[n(4)] = (25*dip, 0, 0)
        turn[n(6)] = (0, 30*sin(t*tau*3)*dip, 0)
        layer(turn, n, IDLE_BASE, 1 - dip)
        curl_wave(turn, n, t, ph, 4, cycles=1)
    elif clip == "Stunned":
        turn[n(3)] = (-55 + 3*w, 6*w, 0)
        turn[n(4)] = (-35, 0, 8*w)
        turn[n(5)] = (-20, 0, 0)
        turn[n(6)] = (-10, 0, 0)
        turn[n(7)] = (0, 0, 20)
        curl_wave(turn, n, t, ph, 4, cycles=1)
    elif clip == "Rage":
        puff = curve(t, [(0, 0), (.2, 1), (1, 1)])
        thrash = sin((t*3 + ph)*tau)
        turn[n(3)] = (12*puff, 35*thrash*puff, 0)
        turn[n(4)] = (20*puff, 0, 0)
        turn[n(5)] = (-25*thrash*puff, 0, 0)
        turn[n(6)] = (25*puff, 30*thrash*puff, 0)
        curl_wave(turn, n, t, ph, 6, cycles=3)
    elif clip == "Defeated":
        sink = curve(t, [(0, 0), (.3 + .1*k/3, .1), (1, 1)])
        shift[n(0)] = (0, -6.5*sink, 1.8*sink)
        turn[n(2)] = (50*sink, 0, 0)
        turn[n(3)] = (60*sink, 0, 0)
        turn[n(4)] = (30*sink, 0, 0)
        turn[n(6)] = (0, 0, 30*sink)


def key_armature(arm, turn, shift, size, keyed):
    for bone in arm.pose.bones:
        angles = [radians(a) for a in turn.get(bone.name, (0, 0, 0))]
        bone.rotation_quaternion = (K.G2B @ K.euler_g(*angles) @ K.B2G).to_quaternion()
        bone.location = K.to_b(Vector(shift.get(bone.name, (0, 0, 0))))
        sx, sy, sz = size.get(bone.name, (1, 1, 1))
        bone.scale = (sx, sz, sy)      # Godot (x, y, z) -> Blender (x, z, y), lengths only
        bone.keyframe_insert(data_path="rotation_quaternion")
        if bone.name in keyed["loc"]:
            bone.keyframe_insert(data_path="location")
        if bone.name in keyed["scale"]:
            bone.keyframe_insert(data_path="scale")


def animate(body, tentacles):
    keyed = {"loc": {"root", "brow_l", "brow_r", "monocle"} | {f"t{k}_0" for k in range(4)},
             "scale": {"mantle", "mouth"}}
    rigs = [body] + tentacles
    for name, duration in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        for rig in rigs:
            rig.animation_data_create().action = action
        for frame in range(duration + 1):
            scene.frame_set(frame)
            t = frame / duration
            turn, shift, size = {}, {}, {}
            body_pose(name, t, turn, shift, size)
            key_armature(body, turn, shift, size, keyed)
            for k, rig in enumerate(tentacles):
                turn, shift = {}, {}
                tentacle_pose(name, t, k, turn, shift)
                key_armature(rig, turn, shift, {}, keyed)
    for rig in rigs:
        rig.animation_data.action = None
    scene.frame_set(0)


def to_nla(rigs):
    """glTF export gathers one clip per action across every armature through NLA tracks."""
    for rig in rigs:
        rig.animation_data.action = None
        for name in CLIPS:
            action = bpy.data.actions[name]
            track = rig.animation_data.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, 0, action)
            strip.action_slot = next(s for s in action.slots if s.identifier == "OB" + rig.name)
        for b in rig.pose.bones:
            b.rotation_quaternion = (1, 0, 0, 0)
            b.location = (0, 0, 0)
            b.scale = (1, 1, 1)
    scene.frame_set(0)


def probe(tentacle, club, clips=("Idle", "PracticeSwing", "Swing", "Clash", "Stunned")):
    """Prints where the club's sweet spot travels in each clip (the tentacle's own frame)."""
    inv = tentacle.matrix_world.inverted()
    tip = GC.head_point()
    for name in clips:
        action = bpy.data.actions[name]
        ad = tentacle.animation_data
        ad.action = action
        ad.action_slot = next(s for s in action.slots if s.identifier == "OB" + tentacle.name)
        ys, ds, ang = [], [], []
        for f in range(CLIPS[name] + 1):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            p = K.B2G @ (inv @ (club.matrix_world @ (K.G2B @ tip)))
            ys.append(p.y)
            ds.append(Vector((p.x, p.z)).length)
            if f == round(CLIPS[name] * 0.5):
                mid = (p.y, Vector((p.x, p.z)).length)
            ang.append(Vector((p.x, -p.z)).angle_signed(Vector((0, 1)), 0) * 180 / pi if ds[-1] > .1 else 0)
        print(f"PROBE {name:14s} head y {min(ys):5.2f}..{max(ys):5.2f}  reach {min(ds):4.2f}..{max(ds):4.2f} "
              f"angle {min(ang):6.1f}..{max(ang):6.1f}  mid y {mid[0]:.2f} reach {mid[1]:.2f}")
        ad.action = None
    for b in tentacle.pose.bones:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    scene.frame_set(0)


def probe_travel(tentacle, club):
    """Prints, for the travel clips, the highest and lowest bone joint and the club's sweet spot
    (the tentacle's own frame: y up from the deck, z outboard from the rail)."""
    inv = tentacle.matrix_world.inverted()
    tip = GC.head_point()
    for name in ("Idle",) + TRAVEL:
        action = bpy.data.actions[name]
        ad = tentacle.animation_data
        ad.action = action
        ad.action_slot = next(s for s in action.slots if s.identifier == "OB" + tentacle.name)
        for f in range(0, CLIPS[name] + 1, 3 if name != "Idle" else 48):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            pts = [K.B2G @ (inv @ (tentacle.matrix_world @ pb.head)) for pb in tentacle.pose.bones]
            pts.append(K.B2G @ (inv @ (tentacle.matrix_world @ tentacle.pose.bones[-1].tail)))
            c = K.B2G @ (inv @ (club.matrix_world @ (K.G2B @ tip)))
            print(f"TRAVEL {name:8s} f{f:2d} joints y " + " ".join(f"{p.y:5.2f}" for p in pts)
                  + "  z " + " ".join(f"{p.z:5.2f}" for p in pts) + f"  club ({c.y:5.2f}, {c.z:5.2f})")
        ad.action = None
    for b in tentacle.pose.bones:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    scene.frame_set(0)


# --- Build -----------------------------------------------------------------------------

root = bpy.data.objects.new("Octopus", None)
scene.collection.objects.link(root)
body, body_skin = build_body_object()
tentacles, clubs = [], []
for k in range(4):
    arm, club = build_tentacle(k)
    tentacles.append(arm)
    clubs.append(club)
for rig in [body] + tentacles:
    mw = rig.matrix_world.copy()
    rig.parent = root
    rig.matrix_world = mw
animate(body, tentacles)
probe(tentacles[1], clubs[1])
probe_travel(tentacles[1], clubs[1])
to_nla([body] + tentacles)

tri = 0
for ob in scene.objects:
    if ob.type == "MESH":
        tri += K.tris(ob)
print(f"Octopus variant {VARIANT}: {tri} triangles, body {K.tris(body_skin)} tris "
      f"{len(body_skin.data.materials)} materials, {len(body.data.bones)} body bones")
DESTINATION.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=str(DESTINATION), export_format="GLB",
    export_animations=True, export_animation_mode="ACTIONS", export_frame_range=False,
    export_force_sampling=True, export_optimize_animation_size=True,
    export_yup=True, export_texcoords=False, export_tangents=False,
    export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
if SAVE_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"octopus_{VARIANT}.blend"))
print("Octopus exported:", DESTINATION)
