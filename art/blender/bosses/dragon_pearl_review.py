"""Before / after renders of the Pearl (dragon_pearl.py) on a white cloud floor, at the match camera:

    blender -b --python art/blender/bosses/dragon_pearl_review.py -- <before.glb> <after.glb> <out_dir>

Imports the glbs as the game loads them (vertex colour as albedo, back faces culled, the glitch and
the hidden flicker frames off). Writes <out_dir>/pearl_<before|after>_<shot>.png and pearl_frame<n>_*.png.
"""
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

BEFORE, AFTER, OUT = sys.argv[sys.argv.index("--") + 1:][:3]
OUT = Path(OUT)
OUT.mkdir(parents=True, exist_ok=True)
R = 0.65
K.reset()
sc = bpy.context.scene


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type != "MESH":
            continue
        for m in o.data.materials:
            if not m or not m.use_nodes:
                continue
            m.use_backface_culling = True
            b = m.node_tree.nodes.get("Principled BSDF")
            if b is not None and not b.inputs["Base Color"].is_linked and len(o.data.color_attributes):
                attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
                attr.layer_name = o.data.color_attributes[0].name
                mix = m.node_tree.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                mix.inputs[6].default_value = b.inputs["Base Color"].default_value
                m.node_tree.links.new(attr.outputs["Color"], mix.inputs[7])
                m.node_tree.links.new(mix.outputs[2], b.inputs["Base Color"])
    return [o for o in new if o.parent is None], new


def place(roots, at, yaw=0.0):
    for r in roots:
        r.location = K.to_b(K.gv(at))
        r.rotation_euler.z = yaw


old_roots, old_all = load(BEFORE)
new_roots, new_all = load(AFTER)
tiger, t_all = load(ROOT / "assets" / "fighters" / "tiger.glb")
panda, p_all = load(ROOT / "assets" / "fighters" / "panda.glb")
cam = K.render_setup((900, 900))
sc.render.use_freestyle = False
sc.view_layers[0].use_freestyle = False
bg = sc.world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.86, 0.9, 0.97, 1)


def flat_mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*(K.srgb_to_linear(c) for c in rgb), 1)
    b.inputs["Roughness"].default_value = 0.9
    return m


def mesh_obj(name, build, mat):
    bm = bmesh.new()
    build(bm)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob


mesh_obj("floor", lambda bm: bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60), flat_mat("cloud", (0.97, 0.975, 0.99)))
rr = random.Random(3)
lump = flat_mat("lump", (1, 1, 1))
for i in range(40):
    a, d, r = rr.uniform(0, math.tau), rr.uniform(4.5, 14), rr.uniform(0.6, 1.6)
    x, y = d * math.cos(a), d * math.sin(a)
    mesh_obj(f"lump{i}", lambda bm, x=x, y=y, r=r: bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=1,
             matrix=Matrix.Translation((x, y, -r * 0.35)) @ Matrix.Diagonal((r * 1.4, r, r * 0.7, 1))), lump)

FRAME = ["flames"]


def show(objs):
    vis = set(objs)
    for o in sc.objects:
        if o.type in ("MESH", "EMPTY") and not o.name.startswith(("floor", "lump")):
            n = o.name.split(".")[0]
            hidden = n == "glitch" or (n.startswith("flames") and n != FRAME[0])
            o.hide_render = o not in vis or hidden


def shot(name, target, yaw, pitch, dist, lens=60):
    K.shoot(cam, str(OUT / f"{name}.png"), target, yaw, pitch, dist, lens=lens)


for tag, roots, objs in (("before", old_roots, old_all), ("after", new_roots, new_all)):
    place(roots, (0, R, 0))
    show(objs)
    shot(f"pearl_{tag}_3q", (0, R, 0), 35, 25, 6.5)
    shot(f"pearl_{tag}_side", (0, R + 0.2, 0), 90, 6, 6.5)
    shot(f"pearl_{tag}_top", (0, R, 0), 0, 89, 7.0)
    place(tiger, (-2.2, 0, 1.4), math.radians(200))
    place(panda, (2.4, 0, 0.9), math.radians(160))
    show(objs + t_all + p_all)
    shot(f"pearl_{tag}_match", (0, 0, 0.2), 0, 58, 12.0, lens=36)
    place(roots, (60, R, 60))
for fr, n in enumerate(("flames", "flames_1", "flames_2")):
    FRAME[0] = n
    place(new_roots, (0, R, 0))
    show(new_all)
    shot(f"pearl_frame{fr}_3q", (0, R, 0), 35, 25, 6.5)
print("pearl review renders in", OUT)
