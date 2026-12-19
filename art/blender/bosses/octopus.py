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
    Bones of tentacle k: t<k>_0 (in the sea) .. t<k>_7 (the coil round the grip), and (round 4) a
    mid joint in each bone of the lower stalk: t<k>_0b, _1b, _2b, _3b (t_ib is t_i's child and
    t_i+1's parent, half-way between them). The clips key them (see CHAIN).
    Materials iris_l / iris_r: one per eye (the Rage glitch can turn one green).
Clips (24 fps): Idle, PracticeSwing, Swing, Clash, Heave, Ink, Regrip, Stunned, Rage, Defeated,
and for moving a tentacle between rail spots: Sink (18 frames), Slither (24, a loop), Rise (22, the
grip lands on the rail at frame RISE_GRIP = 12). The body's tracks in those three hold Idle.
Every clip moves all four tentacles alike; to swing one tentacle, play only the
tracks under that tentacle's node (see the review NOTES.md).

The animation pass (after round 3) redid the clips' motion and left the mesh, nodes, bones and
materials alone: the tentacles ripple, drag and follow through (see "Tentacle clips" below), Sink
and Rise corkscrew instead of going straight, the tentacles' Heave is a loop, the body's Swing is
front-loaded (the game starts it 0.1 s before the club lands) and its Clash pops on the first
frames. Two clips were added: ClubChange (72 frames, the Interlude: every tentacle changes its
club while the body rummages in its bag) and Sniff (18 frames, the body's, at a BLOCKED strike;
the tentacles hold Idle in it). What the game measures on the clips is unchanged and printed by
the build: Swing's club meets the deck at frame SNAKE_LAG = 0.15
SWING_IMPACT = 11 (0.46 s), 40 degrees round,
reaching 4.42 m (the SWING line marked "the impact"); Rise grips at frame RISE_GRIP = 12 (0.5 s);
Regrip has the club back in hand 0.55 of the way through. The scale of head, eye_* and lid_* is
keyed too (the Clash's squash and popping eyes). With the lower stalk's mid joints (round 4) the
tentacle clips key all twelve joints (CHAIN): Sink, Slither and Rise snake through them, the
Swing's whip, the Heave's bow, the Stunned drape and Idle's ripple use them.

Round 3 (the polish pass) changed the mesh only: one lofted head and mantle (SPINE), bigger
eyes with fatter pupils and brows, a bigger mouth, the bag's strap as a sash lying on the
mantle, fatter arms with curled tips. Size, nodes, bones, materials and clips are as before.
The soft shading baked into the vertex colour shows in the game since octopus_import.gd
switches it on.

Round 5 (read from the boss camera): the body mesh, the clubs (golf_club.py) and the tentacle skins: the mantle is a squat dome
1.5 m (sculpt) lower and leaning back less, the head broader at the face; the eyes are bigger
(R 0.84), higher and tilted up toward the camera, their lids' edges set against the camera's
line (LID_EDGE), fatter pupils and brows, a bigger monocle, a fatter cocked mouth; the visor
sits pushed back on the dome with a short upturned brim, the bag and strap lower. The mantle
bone and the head/mantle skin blend moved up with the face. The tentacles got a wider, lighter belly,
bigger suckers with dark cups (skin, no extra surface) and a tip curling on past the grip (on the last bone).
Nodes, bones, material names, clips and the measured swing as before.

Round 6 (v6): a modelled tongue, and 7,232 fewer triangles (48,354 -> 41,122) with no change from the
boss camera. The tongue is its own mesh "tongue" (material "lips", 240 triangles) skinned to the
body's armature on bones tongue_0 (its root, inside the mouth, a child of "mouth"), tongue_1, tongue_2;
octopus_import.gd hides it. Its clips TongueOut (24 frames: tucked in at frame 0, flopped out and
hanging on the last) and TongueLoll (48, a loop from that hang) key only those bones, and no other clip
keys them (octopus_import.gd strips the tracks the exporter samples across), so they can play on a
second AnimationPlayer over Stunned. The trim: each sucker is the dome that shows above the skin (the
flattened spheres buried half of theirs) with its dark cup a sunken fan, and the clubs' dark rim is one
capless loop (golf_club.build(light=True)) instead of a capped tube per edge.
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

SKIN = {"skin": "8c2f5e", "skin_dark": "571a42", "belly": "c46a90", "sucker": "f4d2da", "lips": "c4587a",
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


def dome(bm, base, normal, xdir, rings, top=None, segs=8):
    """A low dome on a surface (open underneath): rings [(radius, height over base)] from the
    rim inward, closed by a fan to a centre `top` high (or left open when top is None)."""
    m = frame_basis(normal, xdir)
    n = Vector(normal).normalized()
    vs = [[bm.verts.new(Vector(base) + m @ Vector((rad*cos(tau*j/segs), rad*sin(tau*j/segs), 0)) + n*h)
           for j in range(segs)] for rad, h in rings]
    for a, b in zip(vs, vs[1:]):
        for j in range(segs):
            k = (j + 1) % segs
            bm.faces.new((a[j], a[k], b[k], b[j]))
    if top is not None:
        cv = bm.verts.new(Vector(base) + n*top)
        for j in range(segs):
            bm.faces.new((vs[-1][j], vs[-1][(j + 1) % segs], cv))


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
          suckers=None, sucker_from=0.0, sucker_ang=0.38, sucker_size=0.36, sucker_cup=None):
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
            ang = sucker_ang * (1 if row % 2 else -1)
            d = (inner*cos(ang) + other*sin(ang)).normalized()
            rr = r * sucker_size
            # v6: only the dome that shows above the skin (the old flattened spheres buried half
            # their triangles in the arm), and the dark cup as a sunken fan in its top.
            base = c + d*r*0.98
            if sucker_cup:
                mesh.add("sucker", lambda tmp, base=base, d=d, t=t, rr=rr:
                         dome(tmp, base, d, t, ((rr*1.0, -rr*0.06), (rr*0.74, rr*0.22), (rr*0.45, rr*0.32))))
                mesh.add(sucker_cup, lambda tmp, base=base, d=d, t=t, rr=rr:
                         dome(tmp, base, d, t, ((rr*0.45, rr*0.32),), top=rr*0.24))
            else:
                mesh.add("sucker", lambda tmp, base=base, d=d, t=t, rr=rr:
                         dome(tmp, base, d, t, ((rr*1.0, -rr*0.06), (rr*0.7, rr*0.24)), top=rr*0.32))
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
    GC.build(parts, length=length, light=True)     # v6: the cheaper rim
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
# Round 5 (face from the boss camera): the mantle is a squat dome leaning back, its crown
# 1.5 m lower and leaning back less (from above, what leans back stands taller on screen), and the head is broader where the face is, the front sloping back above the eyes
# so the face looks up toward the camera.
SPINE = [(-2.0, 2.15, 0.55, 0.5), (-1.2, 2.05, 1.25, 1.05), (-0.2, 1.8, 1.55, 1.25), (0.95, 1.38, 1.86, 1.36),
         (2.0, 1.02, 2.18, 1.6), (2.85, 1.12, 2.22, 1.66), (3.55, 1.45, 2.08, 1.7), (4.1, 1.85, 1.9, 1.62),
         (4.5, 2.25, 1.55, 1.36), (4.72, 2.55, 1.0, 0.9), (4.8, 2.68, 0.5, 0.45)]
TOP = SPINE[-1][0]       # the crown's height in the sculpt (round 4: 6.3)
CAM = Vector((0, 0.55, -0.84)).normalized()   # toward the boss camera from the face (~33 degrees up)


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
    BODY["mantle"] = ((0, 3.8, 1.9), "head")
    meshes = Mesh()
    blob = K.blob("octo_head", head_shape, voxel=0.06, smooth=18, faces=5200, material=materials["skin"])
    tree = K.bvh_of(blob)

    # Ink-wash dapples over the mantle: darker spots, bigger toward the top.
    import random
    rnd = random.Random(8)
    for i in range(22):
        a = rnd.uniform(-2.4, 2.4)
        h = rnd.uniform(3.0, TOP - 0.3)
        dirv = Vector((sin(a), 0.25 + (h - 3) * 0.6, cos(a) * 0.9 + 0.25)).normalized()
        p, n = K.surface(tree, (0, h, 2.1), dirv)
        if p.z < 1.3 and p.y < 4.5:
            continue    # keep the face and visor clear
        r = 0.12 + 0.12 * (h - 3) / 2 + rnd.uniform(0, .08)
        meshes.add("skin_dark", lambda bm, p=p, n=n, r=r: flat(bm, p + n*0.01, n, (1, 0, 0), (r, r*0.8, 0.03), 10, 4))

    # Eyes: big, high on the broad front of the head, tilted up toward the camera, half-lidded and smug.
    eyes = {}
    R = 0.84
    for s, side in ((-1, "l"), (1, "r")):
        d = Vector((s*0.36, 0.42, -1)).normalized()
        hit, _ = K.surface(tree, (s*1.02, 2.72, 0.8), d)
        c = hit - d*0.36
        eyes[side] = (c, d)
        BODY["eye_" + side] = (tuple(c), "head")
        BODY["lid_" + side] = (tuple(c), "head")
        meshes.add("eye", lambda bm, c=c: ell(bm, c, (R, R, R), segs=18, rings=12))
        # Gazing out over the deck, a touch up: square enough to the camera that the iris reads.
        look = Vector((s*0.12, 0.27, -1)).normalized()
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


LID_EDGE = 30   # round 5: the lid's edge, degrees above level (the camera looks down at ~33)
LID = 52     # how far the upper lid's hood reaches down the eyeball (degrees): half-lidded, the pupil clear


def face(parts, tree, eyes, R):
    """Iris (bar pupils), lids, brows, monocle, mouth: each on its own bone."""
    for side, s in (("l", -1), ("r", 1)):
        c, d, look = eyes[side]
        m = parts[f"eye_{side}"]
        m.add(f"iris_{side}", lambda bm: cap_bm(bm, c, look, R*1.012, radians(37), 24, 5))
        # The octopus's pupil: a dark horizontal bar, fat enough to read from the boss camera.
        m.add("ink", lambda bm: flat(bm, c + look*R*1.022, look, (1, 0, 0), (0.36, 0.13, 0.03), 16, 4))
        m.add("eye", lambda bm: flat(bm, c + (look + Vector((-.3*s, .24, 0))).normalized()*R*1.03,
                                    look, (1, 0, 0), (0.11, 0.085, 0.02), 8, 4))
        # The upper lid: a skin hood down to just above the pupil (smug), a dark lash line on its rim.
        # Its edge sits LID_EDGE degrees up from straight ahead: just over the pupil as the camera sees it.
        up = Vector((0, 1, 0))
        flat_d = Vector((d.x, 0, d.z)).normalized()
        axis = (up*sin(radians(LID_EDGE + LID)) + flat_d*cos(radians(LID_EDGE + LID))).normalized()
        lid = parts[f"lid_{side}"]
        lid.add("skin", lambda bm: cap_bm(bm, c, axis, R*1.07, radians(LID), 24, 6))
        # The lash line: only the rim's front arc (round 5: with the lid tipped up toward the camera
        # the back of a closed ring pokes out of the head when the lids close).
        edge = lid_edge(c, axis, R*1.075, radians(LID), 40)
        keep = [(p - c).dot(flat_d) > -0.15*R for p in edge]
        start = next(i for i in range(len(edge)) if keep[i] and not keep[i - 1])
        arc = [edge[(start + i) % len(edge)] for i in range(len(edge)) if keep[(start + i) % len(edge)]]
        lash = [(*p, 0.09*min(1.0, 0.35 + 3*min(i, len(arc) - 1 - i)/len(arc))) for i, p in enumerate(arc)]
        sweep(lid, lash, colour="skin_dark", side=axis, sides=6, steps=1)
        # A lower lid, a fat soft cheek pushing up under the eye.
        low = (Vector((0, -1, 0)) + d*0.5).normalized()
        lid_low = parts["head"]
        lid_low.add("skin", lambda bm: cap_bm(bm, c, low, R*1.05, radians(33), 18, 4))
        # Brows: thick dark bars. The left lifted high (snooty), the right pinched low over the monocle.
        hi = 1.0 if side == "l" else 0.0
        BODY["brow_" + side] = (tuple(c + up*R*1.1), "head")
        pts = []
        for u in (-1.0, -0.5, 0.0, 0.5, 1.0):
            x = c.x + s*u*R*1.08
            lift = R*(1.32 + 0.22*(1 - u*u)) if hi else R*(1.0 + 0.1*(1 - u*u) + 0.16*u)
            q, n = K.surface(tree, (x, c.y + lift, c.z + 0.9), (s*0.3, 0.6, -1))
            pts.append((q + n*0.09, n))
        widths = (0.09, 0.2, 0.25, 0.2, 0.08)
        sweep(parts["brow_" + side], [(*p, w) for (p, _), w in zip(pts, widths)], colour="skin_dark", sides=10, steps=3)
    # Monocle on the right eye: a gold ring with a chain down to the mantle.
    c, d, look = eyes["r"]
    BODY["monocle"] = (tuple(c + d*R*1.1), "head")
    mono = parts["monocle"]
    rim = d.lerp(look, 0.6).normalized()      # square to the gaze, so the ring frames the iris from the deck
    ring_c = c + rim*R*1.12
    q = Vector((0, 0, 1)).rotation_difference(rim)
    pts = [ring_c + q @ Vector((R*0.98*cos(tau*j/28), R*0.98*sin(tau*j/28), 0)) for j in range(28)]
    mono.add("gold", lambda bm: closed_tube(bm, pts, 0.11, 8))
    low = min(pts, key=lambda p: p.y + 0.3*p.x)
    chain = [low]
    for k in range(1, 9):
        t = k / 8
        target = Vector((1.5, 1.0, 0.2))
        p = low.lerp(target, t) + Vector((0, -0.35*sin(t*pi), 0))
        hit, n = K.surface(tree, p, (p.x*0.6, 0, -1))
        chain.append(hit + n*0.06 if hit.z > p.z - 0.4 else p)
    for k, p in enumerate(chain):
        mono.add("gold", lambda bm, p=p, k=k: ell(bm, p, (0.06, 0.06, 0.06), segs=6, rings=4))
    # The mouth: a fat pursed funnel off-centre under the eyes, cocked up and to the side (smug).
    mdir = Vector((0.3, 0.05, -1)).normalized()
    base, n = K.surface(tree, (0.32, 1.55, 0.5), mdir)
    BODY["mouth"] = (tuple(base), "head")
    tip = base + mdir*0.58
    sweep(parts["mouth"], [(*(base - mdir*0.25), 0.5), (*(base + mdir*0.14), 0.44), (*(base + mdir*0.42), 0.34)], colour="skin", sides=18, steps=3)
    parts["mouth"].add("lips", lambda bm: flat(bm, tip - mdir*0.05, mdir, (1, 0, 0), (0.37, 0.27, 0.13), 18, 8))
    parts["mouth"].add("mouth", lambda bm: flat(bm, tip + mdir*0.04, mdir, (1, 0, 0), (0.2, 0.1, 0.04), 12, 4))
    build_tongue(tip, mdir)
    return tip, mdir


# --- The tongue (v6) ---------------------------------------------------------------------
# Its own mesh "tongue" on the body's armature (not joined into OctoBody, so the game can hide it),
# skinned to three bones in a chain off the mouth: tongue_0 (its root, just inside the lips),
# tongue_1, tongue_2. Bound straight out along the mouth's axis; only the clips TONGUE_CLIPS key
# those bones (no other clip touches them), so the game can play them over Stunned.
TONGUE = {}
TONGUE_BONES = ("tongue_0", "tongue_1", "tongue_2")
TONGUE_LEN = 1.2           # in the sculpt (x BODY_SCALE in the game: 1.5 m, like the code tongue)


def build_tongue(tip, mdir):
    t = Vector(mdir).normalized()
    wa = (Vector((1, 0, 0)) - t*t.x).normalized()     # across the tongue
    ua = wa.cross(t).normalized()                     # its top (up)
    root = tip - t*0.3                                # inside the funnel, behind the lips
    L = TONGUE_LEN
    # (u along it, half-width, half-thickness): narrow at the root, broad and flat, a round tip.
    rows = [(0.0, 0.16, 0.08), (0.12, 0.22, 0.085), (0.26, 0.27, 0.085), (0.42, 0.3, 0.08), (0.58, 0.315, 0.075),
            (0.72, 0.31, 0.07), (0.83, 0.28, 0.066), (0.91, 0.22, 0.06), (0.96, 0.15, 0.05), (0.99, 0.065, 0.034)]
    sides = 12
    m = Mesh()
    bm = m.bm
    rings = []
    for u, w, h in rows:
        c = root + t*(u*L)
        ring = []
        for j in range(sides):
            a = tau*j/sides
            x, y = w*cos(a), h*sin(a)
            if y > 0:      # a groove down the middle of the top
                y -= h*0.55*2.718**(-(cos(a)/0.28)**2) * min(1.0, u/0.1) * min(1.0, (1 - u)/0.2)
            ring.append(bm.verts.new(c + wa*x + ua*y))
        rings.append(ring)
    lips = m.idx("lips")
    faces = []
    for a, b in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            faces.append(bm.faces.new((a[j], a[k], b[k], b[j])))
    for ring, u in ((rings[0], 0.0), (rings[-1], 1.0)):
        cv = bm.verts.new(root + t*(u*L + (0.012 if u else -0.02)))
        for j in range(sides):
            faces.append(bm.faces.new((ring[j], ring[(j + 1) % sides], cv)))
    for f in faces:
        f.material_index = lips
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    heads = [root, root + t*(L*0.36), root + t*(L*0.68)]
    parent = "mouth"
    for name, h in zip(TONGUE_BONES, heads):
        BODY[name] = (tuple(h), parent)
        parent = name
    m.weights = chain_weights(list(zip(TONGUE_BONES, [tuple(h) for h in heads])), tuple(root + t*L))
    TONGUE.update(mesh=m, dir=t)


def hat(parts, tree):
    """Variant headwear on the mantle bone."""
    if V["hat"] == "visor":
        centre = Vector((0, 3.95, 1.8))
        tilt = Matrix.Rotation(radians(30), 3, "X")   # pushed back on the dome, off the brows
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
            outer.append(band[i] + dv*(0.32 + 0.72*max(0, f)**0.8) + Vector((0, 0.04 + 0.12*max(0, f), 0)))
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
        top, n = K.surface(tree, (0, 4.1, 2.2), (0, 0.9, 0.42))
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
    top = Vector((2.2, 3.8, 2.3))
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
    centre = Vector((0, 4.15, 2.2))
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
        if p.y > 3.75:
            u = max(0.0, min(1.0, (p.y - 3.75) / 0.8))
            return {"head": 1 - u, "mantle": u} if u < 1 else {"mantle": 1.0}
        return {"head": 1.0}
    assign(blob, head_w)
    tongue = TONGUE["mesh"].obj("tongue")
    assign(tongue, TONGUE["mesh"].weights)
    objs = [blob]
    for bone, mesh in parts.items():
        ob = mesh.obj(f"octo_{bone}")
        w = mesh.weights or (head_w if bone == "mantle" else (lambda p, b=bone: {b: 1.0}))
        assign(ob, w)
        objs.append(ob)
    # Sculpted at 1/BODY_SCALE; grown about the rail top so the arms still sit on it.
    grow = Matrix.Translation(BODY_PIVOT) @ Matrix.Diagonal((BODY_SCALE,) * 3 + (1,)) @ Matrix.Translation(-BODY_PIVOT)
    for ob in objs + [tongue]:
        ob.data.transform(K.G2B @ grow @ K.B2G)
    for bone, (head, parent) in list(BODY.items()):
        BODY[bone] = (tuple(grow @ Vector(head)), parent)
    bag_top, tip = grow @ bag_top, grow @ tip
    arm = make_armature("body", BODY)
    K.bake_ao(objs, rays=16, dist=0.7, floor=0.7, height=6.0, height_k=0.08)
    skin = skin_to(arm, objs)
    skin.name = "OctoBody"
    # The tongue: its own skinned mesh on the same armature (its soft shading baked alone, so it
    # leaves no shadow on the face when it is put away).
    K.bake_ao([tongue], rays=12, dist=0.3, floor=0.8)
    tongue.parent = arm
    tongue.matrix_parent_inverse = Matrix()
    tongue.matrix_basis = Matrix()
    tongue.modifiers.new("rig", "ARMATURE").object = arm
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
    for name, bone, pos in (("head_top", "mantle", tuple(grow @ Vector((0, TOP + 0.2, 3.0)))), ("ink_muzzle", "mouth", tuple(tip + mdir*0.1))):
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
    # Round 5: the tip doesn't end in the coil: it curls on out past the grip's butt, a little
    # fern-curl that reads from above (weighted to the last bone, like the coil).
    curl = []
    phi_end, rad_end = phi0 + tau*1.2, 0.085 + 0.08
    for k in range(1, 7):
        v = k / 6
        phi = phi_end + v * tau * 0.55
        s = 0.15 - 0.6*v
        rad = rad_end + 0.42*sin(v*pi*0.85)
        p = GRIP_O + GRIP_D*s + (e1*cos(phi) + e2*sin(phi)) * rad
        curl.append((*p, 0.1 - 0.07*v))
    return base + coil + curl


STALK_SPLIT = (0, 1, 2, 3)      # the bones of the lower stalk that get a mid joint, t<k>_<i>b


def stalk_weights(names, heads, end, split):
    """chain_weights for the eight main bones, with the bones in `split` cut in two: t_i keeps
    the lower half, t_ib (its child, the parent of t_i+1) takes the upper half, over a smooth
    ramp. With every t_ib at rest (following its parent) the skin moves exactly as it did with
    eight bones; turned, each bends the stalk half-way between two of the old joints."""
    old = chain_weights(list(zip(names, heads)), end)
    pts = [Vector(h) for h in heads] + [Vector(end)]

    def weights(p):
        out = {}
        for bone, w in old(p).items():
            i = names.index(bone)
            if i not in split:
                out[bone] = out.get(bone, 0.0) + w
                continue
            a, b = pts[i], pts[i + 1]
            u = (p - a).dot(b - a) / (b - a).length_squared        # 0 at t_i's head, 1 at t_i+1's
            up = max(0.0, min(1.0, (u - 0.2) / 0.6))
            up = up*up*(3 - 2*up)
            if w*(1 - up) > 1e-4:
                out[bone] = w*(1 - up)
            if w*up > 1e-4:
                out[bone + "b"] = w*up
        return out
    return weights


def build_tentacle(k):
    path = tentacle_path()
    names = [f"t{k}_{i}" for i in range(8)]
    heads = [path[i][:3] for i in (1, 2, 3, 4, 5, 6)] + [path[7][:3], path[10][:3]]
    joints = {}
    parent = None
    for i, (n, h) in enumerate(zip(names, heads)):
        joints[n] = (h, parent)
        parent = n
        if i in STALK_SPLIT:       # the mid joint, half-way to the next bone
            joints[n + "b"] = (tuple((Vector(h) + Vector(heads[i + 1])) / 2), n)
            parent = n + "b"
    a = radians(GRIPS[k])
    spot = Vector((RAIL_R*sin(a), 0, -RAIL_R + RAIL_R*cos(a)))
    place = Matrix.Translation(spot) @ Matrix.Rotation(a, 4, "Y")
    arm = make_armature(f"tentacle_{k}", joints, place)
    m = Mesh()
    # Round 5: a wider, lighter belly and bigger, denser suckers set wider apart (dark cups), so the
    # underside reads from the boss camera.
    sweep(m, path, colour="skin", belly="belly", suckers=0.8, sucker_from=0.2, sides=14, steps=4, belly_cos=0.35,
          sucker_ang=0.62, sucker_size=0.44, sucker_cup="skin")
    ob = m.obj(f"tentacle_{k}_skin")
    ob.matrix_world = arm.matrix_world
    assign_local(ob, stalk_weights(names, heads, path[13][:3], STALK_SPLIT))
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
         "Sink": 18, "Slither": 24, "Rise": 22,
         # The animation pass: the Interlude's change of clubs, and its sniff at a BLOCKED strike (the body's).
         "ClubChange": 72, "Sniff": 18}
TRAVEL = ("Sink", "Slither", "Rise")
RISE_GRIP = 12          # the frame of Rise where the grip slaps onto the rail

# Idle's held pose (its curl over the rail, the club held out): the clips that start and end
# near it (Heave, Ink, Regrip, Sink, Rise) are layered on it so they blend in and out of Idle.
IDLE_BASE = {3: (-26, 0, 0), 4: (-8, 0, 0), 5: (0, 0, 0), 6: (50, 0, 0), 7: (15, 0, 0)}
# Under the rail, outboard along the hull, as Sink ends, Slither loops and Rise starts.
SUB_SHIFT = (0, -4.3, 0.8)
SUB_BASE = {0: (10, 0, 0), 1: (10, 0, 0), 2: (30, 0, 0), 3: (45, 0, 0), 4: (20, 0, 0), 5: (0, 0, 0),
            6: (15, 0, 0), 7: (0, 0, 0)}


def body_idle(t, turn, shift, size):
    """Smug at rest: a slow, deep breath in through the nose and a quicker one out (the mantle
    swells, the head lifts a touch), a sideways glance each way, a raised brow, drumming arms."""
    w = sin(t*tau)
    breath = spline(t, [(0, 0), (.3, .7), (.52, 1), (.66, .55), (.82, .08), (1, 0)])     # in slowly, out quicker
    size["mantle"] = (1 + .05*breath, 1 + .075*breath, 1 + .05*breath)
    shift["root"] = (0, .07*breath, 0)
    turn["head"] = (2.5*breath - 1, 4*sin(t*tau + .6), 1.2*w)
    look = curve(t, [(0, 0), (.15, 0), (.22, 1), (.45, 1), (.52, -1), (.75, -1), (.82, 0), (1, 0)])
    for s in "lr":
        turn["eye_" + s] = (0, 18*look, 0)
    blink = curve(t, [(0, 0), (.86, 0), (.9, 1), (.95, 0), (1, 0)])
    for s in "lr":
        turn["lid_" + s] = (-38*blink, 0, 0)
    turn["brow_l"] = (0, 0, -8*curve(t, [(0, 0), (.3, 0), (.36, 1), (.5, 1), (.56, 0), (1, 0)]))
    for i, s in enumerate(("l0", "l1", "r0", "r1")):
        tap = max(0.0, sin((t*4 + i*0.25)*tau))
        turn[f"arm_{s}"] = (3*sin((t + i*.2)*tau), 0, 0)
        turn[f"arm_{s}b"] = (14*tap, 0, 0)
    turn["bag"] = (2.5*sin(t*tau - .9), 0, 2.5*sin(t*tau - .5))      # the bag swings a beat behind
    turn["monocle"] = (0, 0, 3*sin(t*tau*2))
    size["mouth"] = (1 + .04*breath, 1 - .05*breath, 1)


def body_pose(clip, t, turn, shift, size):
    if clip in TRAVEL:      # a tentacle travels; the body stays in Idle (don't play these on the body)
        clip, t = "Idle", (t * CLIPS[clip] / CLIPS["Idle"]) % 1.0
    w = sin(t*tau)
    f = t*CLIPS[clip]
    lids = lambda a: [turn.__setitem__("lid_" + s, (a, 0, 0)) for s in "lr"]
    if clip == "Idle":
        body_idle(t, turn, shift, size)
    elif clip == "Sniff":
        # A strike bounced off (BLOCKED): its nose goes up and away, eyes shut, one short sniff
        # (the mantle puffs), and back to Idle (which runs on under it).
        body_idle((f / CLIPS["Idle"]) % 1.0, turn, shift, size)
        up = spline(f, [(0, 0), (1, -.15), (4, 1.08), (6, 1), (11, 1), (15, .1), (18, 0)])
        sniff = bump(f, 3.5, 5.5, 8.5)
        hx, hy, hz = turn["head"]
        turn["head"] = (hx + 11*up + 3*sniff, hy*(1 - up) + 24*up, hz - 6*up)
        lids(-34*clamp01(up))
        for s in "lr":
            turn["eye_" + s] = (0, turn["eye_" + s][1]*(1 - clamp01(up)), 0)
        turn["brow_l"] = (0, 0, -12*up)
        turn["brow_r"] = (0, 0, 8*up)
        mx, my, mz = size["mantle"]
        size["mantle"] = (mx + .05*sniff, my + .09*sniff, mz + .05*sniff)
        size["mouth"] = (1 - .3*clamp01(up), 1 - .25*clamp01(up), 1)
        turn["monocle"] = (0, 0, 6*spring(f - 4, 4, 4))
        turn["bag"] = (4*spring(f - 4, 6, 5), 0, 0)
    elif clip == "PracticeSwing":
        watch = sin(t*tau*2)
        turn["head"] = (-4, -9*watch, 4*watch)
        lids(-10)
        turn["brow_l"] = (0, 0, -12)
        tsk = curve(t, [(0, 0), (.78, 0), (.84, 1), (.9, 0), (.95, 1), (1, 0)])
        size["mouth"] = (1 - .25*tsk, 1 + .1*tsk, 1)
        turn["mouth"] = (0, 18*tsk, 0)
        size["mantle"] = (1 + .02*w, 1 + .035*w, 1 + .02*w)
        turn["bag"] = (2*sin(t*tau*2 - .8), 0, 2*watch)
    elif clip == "Swing":
        # The game starts this as the club comes down (it lands 0.1 s in): the head and mantle
        # throw themselves into it at once, carry through, rock back and hold the finish.
        sw = spline(f, [(0, .35), (2.4, -.75), (5, -1.2), (9, -.92), (14, -1.02), (22, -1)])
        turn["head"] = (-7*abs(sw), -12*sw, 5*sw)
        turn["mantle"] = (0, 10*sw, -5*sw)
        stretch = bump(f, 0, 2.4, 7)
        size["mantle"] = (1 - .04*stretch, 1 + .07*stretch, 1 - .04*stretch)
        lids(8)
        for s in "lr":
            turn["brow_" + s] = (6, 0, 0)
        size["mouth"] = (.8, 1.1, 1)
        turn["bag"] = (0, 0, 9*spring(f - 2, 9, 7))
    elif clip == "Clash":
        # Out-swung: the shock hits on the first frames. The head snaps back and stretches, the
        # eyes pop, the brows fly up, the monocle springs off at once and dangles; then it sags
        # into an aghast quiver.
        jolt = spline(f, [(0, 0), (1.5, 1.2), (4, .88), (8, 1), (15, .9), (24, .55)])
        quiver = sin(f*tau/2.4) * bump(f, 3, 7, 24)
        turn["head"] = (14*jolt, 2.5*quiver, -6*jolt)
        turn["mantle"] = (8*jolt, 0, 3*quiver)
        pop = spline(f, [(0, 0), (1.5, 1.25), (3.5, .85), (5.5, 1.06), (8, 1), (24, .92)])
        size["head"] = (1 - .07*(pop - .85*bump(f, 1.5, 3.5, 7)), 1 + .13*pop - .16*bump(f, 1.5, 3.8, 7.5),
                        1 - .07*(pop - .85*bump(f, 1.5, 3.5, 7)))
        bulge = 1 + .32*spline(f, [(0, 0), (2, 1.2), (4.5, .8), (7, 1), (16, .85), (24, .45)])
        for s in "lr":
            size["eye_" + s] = (bulge, bulge, bulge)
            size["lid_" + s] = (bulge, bulge, bulge)
            turn["eye_" + s] = (-8*jolt, 0, 0)
            turn["brow_" + s] = (-15*jolt, 0, 0)
            shift["brow_" + s] = (0, .55*jolt, -.1*jolt)
        lids(32*min(jolt, 1.0))
        size["mouth"] = (1 + .5*jolt, 1 + .7*jolt, 1)
        off = spline(f, [(0, 0), (1, .1), (3.5, 1.1), (6, .82), (9, 1.04), (12, .96), (24, .95)])
        shift["monocle"] = (.05*off, -.75*off, -.45*off)
        turn["monocle"] = (-40*off, 0, 25*off + 14*spring(f - 3.5, 5, 6))
        turn["bag"] = (10*spring(f - 1, 6, 6), 0, 0)
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}"] = (26*jolt, 0, 0)
            turn[f"arm_{s}b"] = (18*jolt, 0, 0)
    elif clip == "Heave":
        tug = curve(t, [(0, 0), (.25, 1), (.4, .6), (.65, 1), (.8, .5), (1, 0)])
        strain = sin(t*tau*12) * tug
        shift["root"] = (0, -.4*tug, .2*tug)
        turn["head"] = (8*tug, 0, 1.5*strain)
        size["mantle"] = (1 + .08*tug, 1 - .1*tug, 1 + .08*tug)
        lids(-26*tug)
        for s, sg in (("l", -1), ("r", 1)):
            turn["brow_" + s] = (-10*tug, 0, sg*12*tug)
        size["mouth"] = (.75, .7, 1)
        for s in ("l0", "l1", "r0", "r1"):
            turn[f"arm_{s}"] = (-14*tug, 0, 0)
            turn[f"arm_{s}b"] = (-18*tug, 0, 0)
        turn["bag"] = (0, 0, 3*strain)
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
    elif clip == "ClubChange":
        # The Interlude ("Back nine. Now we play properly."): it draws itself up, eyes shut in
        # disdain, turns to rummage in its bag (the bag rattles), turns back, sets its monocle
        # straight with a raised brow and settles, smug, into Idle.
        tall = curve(t, [(0, 0), (.1, 1), (.72, 1), (.92, 0), (1, 0)])
        reach = curve(t, [(0, 0), (.16, 0), (.3, 1), (.52, 1), (.64, 0), (1, 0)])
        fuss = bump(t, .62, .7, .84)
        breath = .5 + .5*sin(t*tau*3)
        shift["root"] = (0, .32*tall, 0)
        size["mantle"] = (1 - .03*tall + .03*breath, 1 + .08*tall + .04*breath, 1 - .03*tall + .03*breath)
        turn["head"] = (9*tall - 6*reach, -24*reach + 5*fuss, -6*reach)
        shut = curve(t, [(0, 0), (.05, 0), (.1, 1), (.2, 1), (.26, 0), (1, 0)])
        lids(-36*shut - 6)
        for s in "lr":
            turn["eye_" + s] = (0, -25*reach, 0)
        turn["arm_r1"] = (55*reach, 0, 25*reach)
        turn["arm_r1b"] = (60*reach, 0, 0)
        rattle = sin(t*tau*14) * reach
        turn["bag"] = (7*rattle, 0, 6*rattle)
        turn["monocle"] = (0, 0, 12*sin(t*tau*10)*fuss)
        turn["brow_l"] = (0, 0, -14*fuss)
        turn["arm_l0"] = (-30*fuss, 0, 0)
        turn["arm_l0b"] = (-35*fuss, 0, 0)
        size["mouth"] = (1 + .12*tall, 1 - .2*tall, 1)
    elif clip == "Stunned":
        # Knocked silly (animation pass 2): slumped down onto the planks, the chin on the deck
        # and the face rolled UP to the boss camera (the old pose nodded it down, so the camera
        # saw the top of the mantle). The head lolls round in a slow drunken circle, the eyes
        # spin opposite ways (one lid drooping, the other wide), brows hoisted, the mouth hangs
        # open (the game hangs a lolling tongue out of it: OctopusBossView).
        loll, lollc = sin(t*tau), cos(t*tau)
        shift["root"] = (.06*loll, -1.5, -2.5)
        turn["root"] = (-4, 0, 5*loll)
        turn["head"] = (30 + 4*lollc, 7*sin(t*tau + .6), 13*loll)
        size["mantle"] = (1.08 + .03*loll, .88 - .03*loll, 1.08 + .03*loll)
        turn["mantle"] = (-14, 0, -8*sin(t*tau - .7))
        w2, c2 = sin(2*t*tau), cos(2*t*tau)
        turn["eye_l"] = (28*w2, 28*c2, 0)
        turn["eye_r"] = (-28*w2, -28*c2, 0)
        turn["lid_l"] = (-26 + 6*sin(t*tau + 1.0), 0, 0)
        turn["lid_r"] = (8, 0, 0)
        turn["brow_l"] = (0, 0, -16 + 4*loll)
        turn["brow_r"] = (0, 0, 14 - 4*loll)
        shift["brow_l"] = (0, .22, 0)
        shift["brow_r"] = (0, .12, 0)
        size["mouth"] = (1.25, 1.6 + .12*sin(2*t*tau), 1.1)
        turn["mouth"] = (0, 8*loll, 0)
        turn["monocle"] = (0, 0, 22*sin(t*tau - 1.1))
        shift["monocle"] = (0, -.35, -.2)
        turn["bag"] = (0, 0, 5*sin(t*tau - 1.4))
        for i, s in enumerate(("l0", "l1", "r0", "r1")):
            turn[f"arm_{s}b"] = (20 + 6*sin((t + i*.25)*tau), 0, 0)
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


# --- Tentacle clips (the animation pass) ---------------------------------------------------
# A tentacle pose is {bone index: [x, y, z] degrees}. Angles, on every bone, in the tentacle's
# frame: -x pitches forward and down toward the deck, +x back out over the sea; +y yaws toward
# the tentacle's -X (a swing sweeps toward +X, so its backswing is +y); z leans sideways.
# What makes them fluid: every drive is read a little later by each bone further up (the tip
# drags behind and arrives last: overlap and follow-through), a ripple runs from the sea to the
# tip in every held pose, and arrivals overshoot and spring back.

def clamp01(u):
    return max(0.0, min(1.0, u))


def ease(u):
    u = clamp01(u)
    return u*u*(3 - 2*u)


def spline(x, pts):
    """A smooth curve through pts ((x, y), ...) that keeps its speed through each point
    (Catmull-Rom), level at both ends: for a swing that must be fastest at its impact."""
    if x <= pts[0][0]:
        return pts[0][1]
    if x >= pts[-1][0]:
        return pts[-1][1]
    last = len(pts) - 1
    slope = lambda j: 0.0 if j in (0, last) else (pts[j + 1][1] - pts[j - 1][1]) / (pts[j + 1][0] - pts[j - 1][0])
    for i in range(last):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        if x <= x1:
            h = x1 - x0
            u = (x - x0) / h
            m0, m1 = slope(i)*h, slope(i + 1)*h
            return ((2*u**3 - 3*u*u + 1)*y0 + (u**3 - 2*u*u + u)*m0 + (-2*u**3 + 3*u*u)*y1 + (u**3 - u*u)*m1)


def bump(x, a, b, c):
    """0 at a, up to 1 at b, back to 0 at c (eased)."""
    return ease((x - a)/(b - a)) if x <= b else 1 - ease((x - b)/(c - b))


def spring(f, period, fade):
    """A damped wobble from f = 0 on (0 before it): sin, so it starts at 0 moving up."""
    return 0.0 if f <= 0 else sin(tau*f/period) * 2.718281828**(-f/fade)


# The chain from the sea to the tip: the eight bones and the lower stalk's four mid joints
# ("0b" is t<k>_0b, between t<k>_0 and t<k>_1). A pose has an entry for each.
CHAIN = (0, "0b", 1, "1b", 2, "2b", 3, "3b", 4, 5, 6, 7)


def along(key):
    """Where a joint is along the chain, in bones: 0b is 0.5."""
    return key if isinstance(key, int) else int(key[0]) + 0.5


def zero_pose():
    return {i: [0.0, 0.0, 0.0] for i in CHAIN}


def posed(base):
    P = zero_pose()
    for i, a in base.items():
        P[i] = list(a)
    return P


def mix(A, B, w):
    """From pose A to pose B: w a number, or a function of where the joint is along the chain
    (along(): per-joint lag)."""
    f = w if callable(w) else (lambda i: w)
    return {i: [a + (b - a)*f(along(i)) for a, b in zip(A[i], B[i])] for i in CHAIN}


def ripple(P, phase, amp_z, amp_x=None, lag=0.2, bones=(2, 3, 4, 5, 6)):
    """A wave running up the tentacle from the sea to the tip: an S that snakes sideways
    (z) and curls (x), each bone `lag` of a cycle behind the one below it."""
    for j, i in enumerate(bones):
        a = (phase - lag*j)*tau
        az = amp_z[j] if isinstance(amp_z, (tuple, list)) else amp_z
        ax = (amp_x[j] if isinstance(amp_x, (tuple, list)) else amp_x) if amp_x is not None else az*0.5
        P[i][0] += ax*sin(a + 1.3)
        P[i][2] += az*sin(a)


def tent_idle(t, k):
    """Idle: the club held out over the deck with a fussy waggle, the tentacle breathing and
    a slow S rippling up its length (bigger toward the tip, never enough to hide a Telegraph)."""
    ph = k*0.37
    a = (t + ph)*tau
    w = sin(a)
    P = posed(IDLE_BASE)
    P[3][0] += 4*w
    P[3][1] += 7*sin(a - 0.6)
    P[4][0] += 4*w
    P[5][0] -= 6*w
    P[6][1] += 14*sin(2*a)        # the waggle
    ripple(P, t + ph, (1.5, 2, 3, 3, 4, 6, 8, 10, 13, 11), (.5, 1, 1, 1, 1.5, 2, 3, 4, 6, 5), lag=0.11,
           bones=("0b", 1, "1b", 2, "2b", 3, "3b", 4, 5, 6))
    return P


def tent_slither(t, k):
    """Slither: under the rail along the hull, an undulation rolling down its length, the body
    bobbing and the tip breaking the surface once a cycle. Returns (pose, the root's shift)."""
    P = posed(SUB_BASE)
    for j, i in enumerate(CHAIN[1:11]):      # every joint from the sea end up: a serpent's S
        a = (t - 0.1*j)*tau
        P[i][0] += 6*sin(a + 1.0)
        P[i][2] += (9, 11, 13, 15, 16, 17, 18, 18, 20, 18)[j]*sin(a)
    breach = max(0.0, sin((t - .2)*tau))**2
    for i, a in ((3, -25), (4, -20), (5, -25), (6, -25)):
        P[i][0] += a*breach
    return P, (0, SUB_SHIFT[1] + .14*sin(t*tau), SUB_SHIFT[2])


def club_pose(y3, y5, y6, low, hold, y4=None):
    """The swinging poses: the club's yaw shared between the root of the free length (y3), the
    middle (y5) and the wrist (y6) (each of -1..1, read at its own moment for the whip), how
    low the club is (1 skims the deck, negative is up over the shoulder), and how much of
    Idle's held-out club is left."""
    P = zero_pose()
    y4 = y3 if y4 is None else y4
    P["0b"] = [0, 0, -5*y3]                 # the stalk bows against the swing, the length into it: an S
    P[1] = [0, 0, -6*y3]
    P["1b"] = [0, 0, 5*y3]
    P[2] = [-8*max(0.0, low), 0, 8*y3]
    P["2b"] = [0, 0, 6*y3]
    P[3] = [-22 - 37*low, 46*y3, 0]
    P["3b"] = [0, 24*y4, 6*y4]              # the root's yaw, shared with its mid joint a beat behind
    P[4] = [-12*low, 0, 12*y3]
    P[5] = [30*low, 22*y5, 12*y5]
    P[6] = [12 + 38*low + 24*hold, 30*y6, 0]
    P[7] = [25*max(0.0, low) + 15*hold, 0, 0]
    return P


# Sinking and rising, the whole length corkscrews (a wave SNAKE_LAG of a cycle apart from joint to
# joint, sideways and fore-and-aft at once): this many degrees at each joint of CHAIN from the sea
# end up. With the lower stalk's mid joints (round 4) that is one and a half S-bends along it.
SNAKE = (8, 20, 26, 28, 30, 28, 28, 26, 30, 30, 26)
SNAKE_LAG = 0.15
SWING_IMPACT = 11       # the frame of Swing where the club meets the deck (0.46 s: the game's GLB_SWING_IMPACT)
SWING_YAW = [(0, 0), (3, .55), (6, 1.0), (7.5, 1.05), (9, .75), (10, .3), (11, -.46), (12, -.95), (13.5, -1.12),
             (16, -.93), (19, -.99), (22, -.97)]
SWING_LOW = [(0, .5), (4, -.1), (7.5, -.5), (9.3, .3), (10, .95), (11, 1), (12, 1), (13, .6), (14.5, .1),
             (16.5, -.35), (19, -.2), (22, -.27)]
# How many frames the middle and the wrist read the yaw behind the root: dragging on the way
# back and down, level at the impact (so the club lands where the game expects), and leading
# through the follow-through (the tip wraps on round).
SWING_LAG = [(0, 0), (3, 1.0), (9, 1.3), (11, 0), (13, -.9), (17, 0), (22, 0)]


def tentacle_pose(clip, t, k, turn, shift):
    n = lambda i: f"t{k}_{i}"
    ph = k * 0.37
    F = CLIPS[clip]
    f = t*F
    root = (0, 0, 0)
    idle0 = tent_idle(0, k)
    idle_now = tent_idle((f / CLIPS["Idle"]) % 1.0, k)     # Idle running on under a short clip
    if clip == "Idle":
        P = tent_idle(t, k)
    elif clip == "Sink":
        # Let go: it rears and flicks its tip, leans back out over the sea, and the sea end
        # pulls it down: the base goes first, the tip trails behind in a hook (a wave goodbye)
        # and whips under last, snaking all the way.
        sub, sub_shift = tent_slither(0, k)
        ant = bump(t, 0, .13, .3)
        lean = ease((t - .08)/.3)
        drop = ease((t - .2)/.8)
        P = mix(idle0, sub, lambda i: lean if i <= 2 else ease((t - .14 - .05*(i - 2))/.5))
        P[3][0] += 10*ant
        P[4][0] += 8*ant
        P[6][0] -= 35*ant
        P[7][0] -= 20*ant
        trail = sin(pi*drop)
        P[1][0] += 20*trail
        P[2][0] += 16*trail
        P[4][0] -= 28*trail
        P[5][0] -= 40*trail
        P[6][0] -= 36*sin(pi*clamp01(drop - .08))
        for j, i in enumerate(CHAIN[:11]):       # the whole length snakes, from the sea end up: never a pole
            a = (1.5*t + ph - SNAKE_LAG*j)*tau
            P[i][2] += SNAKE[j]*trail*sin(a)
            P[i][0] += SNAKE[j]*trail*cos(a)
        root = (0, .3*ant + sub_shift[1]*drop, .05*ant + sub_shift[2]*drop)
    elif clip == "Slither":
        P, root = tent_slither(t, k)
    elif clip == "Rise":
        # Bursts up outboard uncurling from the base (the tip dragging), rears back over the
        # rail like a cobra, then whips down: the grip slaps the rail at frame RISE_GRIP, the
        # tip arrives after it, overshoots and springs back into Idle's hold.
        sub, sub_shift = tent_slither(0, k)
        rear = posed({0: (-8, 0, 0), "0b": (6, 0, 0), 1: (14, 0, 0), "1b": (14, 0, 0), 2: (18, 0, 0), "2b": (8, 0, 0),
                      3: (-10, 0, 0), "3b": (-16, 0, 0), 4: (-24, 0, 0), 5: (-28, 0, 0), 6: (40, 0, 0), 7: (10, 0, 0)})
        g = RISE_GRIP
        up = mix(sub, rear, lambda i: ease((f - .55*i)/5.5))
        land = lambda i: g + .8*max(0, i - 3)            # when each bone lands: the grip, then on up
        P = mix(up, idle0, lambda i: clamp01((f - (land(i) - 3.2))/3.2)**2)
        calm = 1 - ease((f - 18)/4)
        for i, a in ((3, 9), (4, 14), (5, 17), (6, 20), (7, 12)):
            s = spring(f - land(i), 7.5, 3.5)*calm
            P[i][0] -= a*s
            P[i][2] += .45*a*s*(1 if k % 2 else -1)
        live = sin(pi*clamp01(f/(g - 1)))
        for j, i in enumerate(CHAIN[:11]):       # the whole length snakes on its way up
            a = (1.6*t + ph - SNAKE_LAG*j)*tau
            P[i][2] += SNAKE[j]*live*sin(a)
            P[i][0] += SNAKE[j]*live*cos(a)
        if f <= 7:
            h = 1.1*(1 - (1 - f/7)**2.6)                # the burst: fast, easing out above the rail
        elif f <= g:
            h = 1.1 - .1*((f - 7)/(g - 7))**2           # and down onto it, gathering speed
        else:
            h = 1 - .04*spring(f - g, 6, 2.5)*calm      # the squash on the rail
        over = ease((f - 4.5)/(g - 5.5))
        y = SUB_SHIFT[1]*(1 - h) if h <= 1 else 4.5*(h - 1)
        root = (0, y, SUB_SHIFT[2]*(1 - over))
    elif clip == "PracticeSwing":
        # Addresses the ball and takes two fussy practice swings, the second fuller, the wrist
        # a beat behind the arm; then settles at the address (where Swing starts) with two
        # prim little taps of the club.
        yaw = lambda x: spline(x, [(0, 0), (.12, .5), (.27, -.38), (.42, .7), (.58, -.52), (.72, .18), (.84, 0),
                                   (1, 0)])
        low = spline(t, [(0, .1), (.12, .2), (.2, .78), (.27, .45), (.42, .15), (.5, .82), (.58, .45), (.72, .4),
                         (.84, .5), (1, .5)])
        hold = spline(t, [(0, 1), (.15, .5), (1, .5)])
        P = club_pose(yaw(t), yaw(t - .03), yaw(t - .06), low, hold, yaw(t - .015))
        if t > .86:
            P[6][0] += 7*max(0.0, sin((t - .86)/.14*tau*2))**2
        ripple(P, t*1.5 + ph, 3*(1 - ease((t - .8)/.2)), 1.5*(1 - ease((t - .8)/.2)))
    elif clip == "Swing":
        # From the address: back and up over the shoulder (the tip dragging behind), a beat at
        # the top, then the whip down and through, flat and low across the deck at the impact
        # (frame SWING_IMPACT), and a high finish that wraps on round, rocks back and holds.
        lag = spline(f, SWING_LAG)
        yaw = lambda x: spline(x, SWING_YAW)
        low = spline(f, SWING_LOW)
        P = club_pose(yaw(f), yaw(f - .5*lag), yaw(f - lag), low, .5*(1 - ease(f/5)), yaw(f - .25*lag))
        wrap = bump(f, SWING_IMPACT + .5, 14, 19)
        P[6][1] -= 22*wrap
        P[7][2] -= 18*wrap
    elif clip == "Clash":
        # The club is knocked out of its grip: it kicks back and up from the base to the tip
        # (a whip), the coil springs open, and the stung end flaps (ow, ow, ow) as it sags back.
        def kick(i):
            x = f - .55*(i - 3)
            if x <= 0:
                return 0.0
            return min(1.0, x/1.4) * (.25 + .75*2.718281828**(-max(0.0, x - 1.4)/6.5)) + .3*spring(x, 6, 5)
        P = zero_pose()
        P[1] = [6*kick(3), 0, 0]
        P["1b"] = [8*kick(3), 0, 0]
        P[2] = [12*kick(3), 0, 0]
        P["2b"] = [8*kick(3), 0, 0]
        P[3] = [26*kick(3), 0, 0]
        P["3b"] = [22*kick(3.5), 0, 10*spring(f - 1, 3.6, 8)]
        P[4] = [52*kick(4), 0, 0]
        P[5] = [40*kick(5), 0, 0]
        P[6] = [45*kick(6), 0, 0]
        sting = spring(f - 2, 3.6, 8)
        P[4][2] += 14*spring(f - 1.4, 3.6, 8)
        P[5][2] -= 26*sting
        P[6][2] += 34*spring(f - 2.6, 3.6, 8)
        P[6][1] += 24*sting
        P[7] = [0, 0, 40*min(1.0, f/1.5)]    # the coil springs open: an empty hand
    elif clip == "Heave":
        # Hauling the rail down (a loop for as long as it heaves): taut, two tugs a cycle, and
        # a quiver of strain along its length.
        s = .78 + .22*sin(2*t*tau - .5)
        q = sin(12*t*tau)
        P = mix(zero_pose(), posed(IDLE_BASE), 1 - .6*s)
        P[2][0] -= 10*s
        P[3][0] += 40*s
        P[4][0] += 25*s
        P[5][0] -= 10*s
        P[6][0] -= 25*s
        P["0b"][0] -= 9*s            # the stalk bows taut under the load
        P["1b"][0] += 11*s
        P["1b"][2] += 1.5*q
        P["2b"][2] -= 2*q
        P["3b"][0] += 8*s
        P[4][2] += 2.5*q
        P[5][2] -= 3.5*q
        P[6][2] += 4.5*q
        ripple(P, t + ph, 3, 1.5)
        root = (.02*q, -.7*s, .25*s)
    elif clip == "Ink":
        rear = curve(t, [(0, 0), (.35, 1), (.7, 1), (1, 0)])
        P = idle_now
        P[4][0] += 10*rear
        P[6][0] += 12*rear
    elif clip == "Regrip":
        dip = curve(t, [(0, 0), (.3, 1), (.55, 1), (.85, 0), (1, 0)])
        late = curve(max(0.0, t - .05), [(0, 0), (.3, 1), (.55, 1), (.85, 0), (1, 0)])    # the tip follows
        P = mix(idle_now, zero_pose(), lambda i: dip if i <= 4 else late)
        P[2][0] += 40*dip
        P[3][0] += 85*dip
        P[4][0] += 25*late
        P[6][1] += 30*sin(t*tau*3)*dip
        settle = spring(f - .85*F, 5, 2.5)
        P[5][0] -= 8*settle
        P[6][0] -= 12*settle
    elif clip == "ClubChange":
        # The Interlude: each tentacle in turn presents its club high, dips it back over the
        # rail into the bag, rummages, and brings the next one up with a full twirl and a waggle.
        u = clamp01((t - .05*k)/.85)
        present = bump(u, 0, .1, .22)
        dip = curve(u, [(0, 0), (.16, 0), (.34, 1), (.5, 1), (.64, 0), (1, 0)])
        late = curve(max(0.0, u - .035), [(0, 0), (.16, 0), (.34, 1), (.5, 1), (.64, 0), (1, 0)])
        twirl = ease((u - .6)/.24)
        P = mix(idle_now, zero_pose(), lambda i: dip if i <= 4 else late)
        P[3][0] += 12*present + 85*dip
        P[6][0] -= 38*present
        P[2][0] += 40*dip
        P[4][0] += 25*late
        P[6][1] += 30*sin(u*tau*9)*dip + 360*twirl
        settle = spring((u - .84)*F, 6, 4)
        P[5][0] -= 9*settle
        P[6][0] -= 14*settle
        P[6][1] += 16*settle
    elif clip == "Stunned":
        # Limp: draped over the rail and flopped flat on the planks in a slack S (each one its
        # own way), breathing a little, the tip twitching once a cycle.
        sg = 1 if k % 2 == 0 else -1
        w = sin((t + ph)*tau)
        P = zero_pose()
        P[2] = [-20, 0, 0]
        P["2b"] = [-12, 0, 0]
        P[1] = [0, 0, -5*sg]
        P["1b"] = [0, 0, 6*sg]
        P[3] = [-34 + 3*w, 16*sg + 4*w, 8*sg]
        P["3b"] = [-13, 12*sg, 0]
        P[4] = [-10, 20*sg, -14*sg + 5*w]
        P[5] = [-13 + 2*w, -58*sg, 10*sg]
        P[6] = [-4, -44*sg + 8*sin((t + ph)*tau - 1), 0]
        P[7] = [0, 0, 20]
        twitch = bump(t, .55, .62, .78)
        P[5][0] += 7*twitch
        P[6][0] += 22*twitch
        P[7][0] += 26*twitch
        ripple(P, t + ph, 2.5, 1.0)
    elif clip == "Rage":
        puff = ease(t/.2)
        th = lambda j: sin((t*3 + ph - .09*j)*tau)*puff      # a thrash that runs up it
        P = zero_pose()
        P[3] = [12*puff, 35*th(0), 0]
        P[4] = [20*puff, 0, 16*th(1)]
        P[5] = [-25*th(2), 0, -16*th(2)]
        P[6] = [25*puff, 30*th(3), 0]
        ripple(P, 3*t + ph, 6, 4)
    elif clip == "Defeated":
        # Slides off the rail into the sea, gone limp: the base first, the tip waving feebly.
        sink = curve(t, [(0, 0), (.3 + .1*k/3, .1), (1, 1)])
        late = curve(max(0.0, t - .08), [(0, 0), (.3 + .1*k/3, .1), (1, 1)])
        P = zero_pose()
        P[2][0] = 50*sink
        P[3][0] = 60*sink
        P[4][0] = 30*late
        P[5][0] = -20*bump(t, .1, .5, 1)
        P[6][2] = 30*late
        ripple(P, 2*t + ph, 10*bump(t, 0, .45, 1), 4*bump(t, 0, .45, 1))
        root = (0, -6.5*sink, 1.8*sink)
    else:       # a body-only clip (Sniff): the tentacles idle on under it
        P = idle_now
    for i in CHAIN:
        turn[n(i)] = tuple(P[i])
    shift[n(0)] = root


def key_armature(arm, turn, shift, size, keyed, bones=None):
    """Keys the pose bones (only those named in `bones`, when given; never the tongue's otherwise)."""
    for bone in arm.pose.bones:
        if (bone.name not in bones) if bones is not None else (bone.name in TONGUE_BONES):
            continue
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
    keyed = {"loc": {"root", "brow_l", "brow_r", "monocle", "tongue_0"} | {f"t{k}_0" for k in range(4)},
             "scale": {"mantle", "mouth", "head", "eye_l", "eye_r", "lid_l", "lid_r", "tongue_0"}}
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
    for name, duration in TONGUE_CLIPS.items():      # the body's alone, keying only the tongue
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        body.animation_data.action = action
        for frame in range(duration + 1):
            scene.frame_set(frame)
            turn, shift, size = {}, {}, {}
            tongue_pose(name, frame / duration, turn, shift, size)
            key_armature(body, turn, shift, size, keyed, bones=TONGUE_BONES)
    for rig in rigs:
        rig.animation_data.action = None
    scene.frame_set(0)


# The tongue's clips (v6). TongueOut (24 frames, not a loop): tucked inside the mouth at frame 0
# (shrunk to 0.12 and pulled 0.45 m back), slides out and flops down over the lower lip, landing
# at TONGUE_HANG on its last frame: hold it at any time to put it part way out. TongueLoll (48, a
# loop): the hung tongue lolls and swings side to side, starting and ending on TONGUE_HANG.
TONGUE_CLIPS = {"TongueOut": 24, "TongueLoll": 48}
TONGUE_HANG = {"tongue_0": (-20, 6, 8), "tongue_1": (-24, 0, 10), "tongue_2": (-22, 0, 6)}


def tongue_pose(clip, t, turn, shift, size):
    h0, h1, h2 = (TONGUE_HANG[b] for b in TONGUE_BONES)
    if clip == "TongueOut":
        out = ease(clamp01(t / 0.45))
        k = 0.12 + 0.88*out
        size["tongue_0"] = (k, k, k)
        shift["tongue_0"] = tuple(TONGUE["dir"] * (-0.45*(1 - out)))
        d1 = curve(t, [(0, .2), (.45, 1.15), (.7, .93), (1, 1)])
        d2 = curve(t, [(0, 0), (.5, .8), (.72, 1.2), (.88, .96), (1, 1)])
        turn["tongue_0"] = tuple(a*d1 for a in h0)
        turn["tongue_1"] = tuple(a*d2 for a in h1)
        turn["tongue_2"] = tuple(a*d2 for a in h2)
    elif clip == "TongueLoll":
        def w(f, lag):          # periodic over the clip, 0 at both ends
            return sin(f*tau*t - lag) + sin(lag)
        turn["tongue_0"] = (h0[0] + 4*w(2, 0), h0[1], h0[2] + 12*w(1, 0))
        turn["tongue_1"] = (h1[0] + 8*w(2, .9), h1[1], h1[2] + 15*w(1, .8))
        turn["tongue_2"] = (h2[0] + 10*w(2, 1.6), h2[1], h2[2] + 18*w(1, 1.5))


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
        if rig.name == "body":
            for name in TONGUE_CLIPS:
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
            if name == "Swing" and SWING_IMPACT - 4 <= f <= SWING_IMPACT + 4:
                print(f"SWING f{f:2d} head y {p.y:5.2f} reach {ds[-1]:4.2f} angle {ang[-1]:6.1f}"
                      + ("   <- the impact (GLB_SWING_IMPACT, GLB_SWING_IMPACT_DEG, GLB_SWING_REACH)" if f == SWING_IMPACT else ""))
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
    for name in ("Idle",) + TRAVEL + ("Stunned",):
        action = bpy.data.actions[name]
        ad = tentacle.animation_data
        ad.action = action
        ad.action_slot = next(s for s in action.slots if s.identifier == "OB" + tentacle.name)
        for f in range(0, CLIPS[name] + 1, 3 if name in TRAVEL else 48):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            pts = [K.B2G @ (inv @ (tentacle.matrix_world @ pb.head)) for pb in tentacle.pose.bones]
            pts.append(K.B2G @ (inv @ (tentacle.matrix_world @ tentacle.pose.bones[-1].tail)))
            c = K.B2G @ (inv @ (club.matrix_world @ (K.G2B @ tip)))
            print(f"TRAVEL {name:8s} f{f:2d} joints y " + " ".join(f"{p.y:5.2f}" for p in pts)
                  + "  z " + " ".join(f"{p.z:5.2f}" for p in pts) + "  x " + " ".join(f"{p.x:5.2f}" for p in pts)
                  + f"  club ({c.y:5.2f}, {c.z:5.2f})")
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
