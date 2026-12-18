"""Review renders of Lady Lung's shots (dragon_shots.py) against a white cloud_sea floor:

    blender -b --python art/blender/bosses/dragon_shots_review.py -- <out_dir>

Imports the exported glbs (what the game loads), and rebuilds the old look beside them (the
view's unshaded spheres: the pink-white Pearl bolt, the pale yellow imp orb with its gold
star). No Freestyle ink: the ink rim seen is the models' own inverted hull, as in game.
Writes <out_dir>/<subject>_<shot>.png.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

OUT = Path(sys.argv[sys.argv.index("--") + 1])
OUT.mkdir(parents=True, exist_ok=True)
A = ROOT / "assets"
K.reset()
sc = bpy.context.scene


def load(path, at=(0, 0, 0), yaw=0.0, scale=1.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    for r in roots:
        r.location = K.to_b(K.gv(at))
        r.rotation_euler = (0, 0, yaw)   # the importer already turned glTF Y-up to Z-up
        r.scale = (scale,) * 3
    for o in new:
        if o.type == "MESH":
            for m in o.data.materials:
                if not m or not m.use_nodes:
                    continue
                m.use_backface_culling = True     # as Godot draws it: the ink hull shows only as a rim
                nt = m.node_tree
                b = nt.nodes.get("Principled BSDF")
                if b is not None:                 # render_setup's matte look, for copies loaded after it too
                    b.inputs["Roughness"].default_value = 0.85
                    if "Specular IOR Level" in b.inputs:
                        b.inputs["Specular IOR Level"].default_value = 0.2
                if b is not None and not b.inputs["Base Color"].is_linked and len(o.data.color_attributes):
                    attr = nt.nodes.new("ShaderNodeVertexColor")
                    attr.layer_name = o.data.color_attributes[0].name
                    nt.links.new(attr.outputs["Color"], b.inputs["Base Color"])
    return roots


def place(roots, at, yaw=0.0, scale=1.0):
    for r in roots:
        r.location = K.to_b(K.gv(at))
        r.rotation_euler.z = yaw
        r.scale = (scale,) * 3


def dup(roots):
    out = []
    for r in roots:
        nr = r.copy()
        sc.collection.objects.link(nr)
        for ch in r.children:
            nc = ch.copy()
            sc.collection.objects.link(nc)
            nc.parent = nr
        out.append(nr)
    return out


# The new models, and fighters for scale.
bolt = load(A / "bosses" / "dragon_bolt.glb")
orb = load(A / "bosses" / "dragon_imp_orb.glb")
wave = load(A / "bosses" / "dragon_cloud_wave.glb")
tiger = load(A / "fighters" / "tiger.glb")
panda = load(A / "fighters" / "panda.glb")


cam = K.render_setup((900, 900))
sc.render.use_freestyle = False
sc.view_layers[0].use_freestyle = False
sc.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.86, 0.9, 0.97, 1)
sc.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0


def flat_mat(name, rgb, emit=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    lin = tuple(K.srgb_to_linear(c) for c in rgb)
    b.inputs["Base Color"].default_value = (*lin, 1)
    b.inputs["Roughness"].default_value = 0.9
    if emit:      # the view's SHADING_MODE_UNSHADED: flat colour, no light
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        b.inputs["Emission Color"].default_value = (*lin, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    return m


def mesh_obj(name, build, mat):
    bm = bmesh.new()
    build(bm)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob


# The cloud floor: near-white, with soft white cloud lumps round the edge (cloud_sea's look).
cloud = flat_mat("cloud", (0.97, 0.975, 0.99))
cloud_lump = flat_mat("cloud_lump", (1.0, 1.0, 1.0))
mesh_obj("floor", lambda bm: bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60), cloud)
import random
rr = random.Random(3)
for i in range(40):
    a = rr.uniform(0, math.tau)
    d = rr.uniform(4.0, 14.0)
    x, y = d * math.cos(a), d * math.sin(a)
    r = rr.uniform(0.6, 1.6)
    mesh_obj(f"lump{i}", lambda bm, x=x, y=y, r=r: bmesh.ops.create_uvsphere(
        bm, u_segments=16, v_segments=8, radius=1.0,
        matrix=Matrix.Translation((x, y, -r * 0.35)) @ Matrix.Diagonal((r * 1.4, r, r * 0.7, 1))), cloud_lump)

# The old look, rebuilt as the view draws it.
old_bolt = mesh_obj("old_bolt", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=0.4),
                    flat_mat("old_bolt", (1.0, 0.8, 0.95), emit=True))
old_orb = mesh_obj("old_orb", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=0.35),
                   flat_mat("old_orb", (1.0, 0.95, 0.6), emit=True))


def star(bm):
    rad, deep = 0.35 * 1.5, 0.05
    rim = []
    for i in range(10):
        a = math.pi / 2 + math.tau * i / 10
        d = rad if i % 2 == 0 else rad * 0.45
        rim.append(Vector((math.cos(a) * d, 0, math.sin(a) * d)))
    for face in (1.0, -1.0):
        c = bm.verts.new((0, deep * 0.5 * face, 0))
        vs = [bm.verts.new(p + Vector((0, deep * 0.15 * face, 0))) for p in rim]
        for i in range(10):
            f = (c, vs[i], vs[(i + 1) % 10]) if face > 0 else (c, vs[(i + 1) % 10], vs[i])
            bm.faces.new(f)


old_star = mesh_obj("old_star", star, flat_mat("old_star", (1.0, 0.82, 0.2), emit=True))
old_star.parent = old_orb
old_star.rotation_euler = (0.6, 0.4, 0.8)
old_orb_roots = [old_orb]
old_bolt_roots = [old_bolt]

HIDE_ALL = bolt + orb + wave + tiger + panda + [old_bolt, old_orb]


FRAME = ["flame_0"]     # which flicker frame of the Pearl bolt's flame shows


def show(*groups):
    vis = set()
    for g in groups:
        for r in g:
            vis.add(r)
            vis.update(r.children_recursive)
    for o in sc.objects:
        if o.type in ("MESH", "EMPTY") and not o.name.startswith(("floor", "lump")):
            o.hide_render = o not in vis or (o.name.startswith("flame_") and not o.name.startswith(FRAME[0]))


def shot(name, target, yaw, pitch, dist, lens=60):
    K.shoot(cam, str(OUT / f"{name}.png"), target, yaw, pitch, dist, lens=lens)


# --- close-ups: each shot at its in-game height (bolt 0.7, orb 0.65 above the floor) ------
TURN = (("3q", 35, 22), ("side", 90, 8), ("front", 0, 10), ("back", 180, 12), ("top", 0, 89))
for subj, roots, h, d in (("bolt_after", bolt, 0.7, 4.2), ("bolt_before", old_bolt_roots, 0.7, 4.2),
                          ("orb_after", orb, 0.65, 3.8), ("orb_before", old_orb_roots, 0.65, 3.8)):
    place(roots, (0, h, 0))
    show(roots)
    for tag, yaw, pitch in TURN:
        if subj.endswith("before") and tag in ("front", "back"):
            continue
        shot(f"{subj}_{tag}", (0, h, 0.15 if "after" in subj else 0), yaw, pitch, d)

# the flame's flicker frames, from the 3/4 and the top
place(bolt, (0, 0.7, 0))
for fr in range(3):
    FRAME[0] = f"flame_{fr}"
    show(bolt)
    shot(f"bolt_frame{fr}_3q", (0, 0.7, 0.15), 35, 22, 4.2)
    shot(f"bolt_frame{fr}_top", (0, 0.7, 0.15), 0, 89, 4.2)
FRAME[0] = "flame_0"

# the wave: three segments side by side, so the tiling shows
segs = [wave] + [load(A / "bosses" / "dragon_cloud_wave.glb") for _ in range(2)]
for i, s in enumerate(segs):
    place(s, ((i - 1) * 2.0, 0, 0))
for tag, yaw, pitch, dist in (("3q", 30, 22, 13.0), ("front", 0, 8, 13.0), ("side", 90, 10, 6.0),
                              ("back", 180, 15, 13.0), ("top", 0, 89, 13.0)):
    show(*segs)
    shot(f"wave_{tag}", (0, 0.5, 0), yaw, pitch, dist)

# --- at the match camera: two Fighters, bolts, orbs and a wave line on the cloud floor ------
place(tiger, (-1.6, 0, 1.2), yaw=math.radians(200))
place(panda, (1.8, 0, 0.6), yaw=math.radians(160))
bolts = [bolt, load(A / "bosses" / "dragon_bolt.glb")]
orbs = [orb] + [load(A / "bosses" / "dragon_imp_orb.glb") for _ in range(2)]
place(bolts[0], (-0.6, 0.7, -0.6))
place(bolts[1], (0.5, 0.7, -1.9), yaw=math.radians(30))
place(orbs[0], (2.6, 0.65, -1.0), yaw=math.radians(-60))
place(orbs[1], (-2.8, 0.65, -0.4), yaw=math.radians(80))
place(orbs[2], (0.2, 0.65, 1.6), yaw=math.radians(170))
line = segs + [load(A / "bosses" / "dragon_cloud_wave.glb") for _ in range(3)]
for i, s in enumerate(line):
    place(s, ((i - 2.5) * 2.0, 0, -4.0))
show(tiger, panda, *bolts, *orbs, *line)
shot("match_after", (0, 0, -1.2), 0, 58, 12.0, lens=36)
# before: the same spots with the old spheres (no wave existed)

ob2 = old_bolt.copy(); sc.collection.objects.link(ob2)
oo = [old_orb.copy() for _ in range(2)]
for o in oo:
    sc.collection.objects.link(o)
    s2 = old_star.copy(); sc.collection.objects.link(s2); s2.parent = o
place([old_bolt], (-0.6, 0.7, -0.6))
place([ob2], (0.5, 0.7, -1.9))
place([old_orb], (2.6, 0.65, -1.0))
place([oo[0]], (-2.8, 0.65, -0.4))
place([oo[1]], (0.2, 0.65, 1.6))
HIDE_ALL += [ob2, *oo]
show(tiger, panda, [old_bolt, ob2, old_orb, *oo])
shot("match_before", (0, 0, -1.2), 0, 58, 12.0, lens=36)
print("review renders in", OUT)
