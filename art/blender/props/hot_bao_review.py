"""Review renders of the Hot Bao props (hot_bao.py), from the exported glbs as the game gets them:

    blender -b --python art/blender/props/hot_bao_review.py -- <out_dir>

Writes <out_dir>/bao_<shot>.png: a turntable, the swell and the three faces, the bun on Fighters
(tiger, mouse, bear) for size, the match camera (with panda and mouse for scale) on the dojo
floor and on a pale floor, and the steamer. Vertex colour is the albedo, back faces are culled
(the ink rims), so this is how the game's StandardMaterial3D shows them before any toon shader.
"""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

OUT = Path(sys.argv[sys.argv.index("--") + 1])
OUT.mkdir(parents=True, exist_ok=True)
K.reset()
K.clear_mats()
sc = bpy.context.scene
TINTS = {}


def vcol_mat(m, mesh, key):
    """Base colour = vertex colour x a tint (kept so the panic red can be shown)."""
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    for n in list(nt.nodes):
        if n.type in ("VERTEX_COLOR", "ATTRIBUTE", "MIX", "MIX_RGB"):
            nt.nodes.remove(n)
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = mesh.color_attributes[0].name
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = (1, 1, 1, 1)
    nt.links.new(attr.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    TINTS[key] = mix.inputs[6]


def load(path, props=False):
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
            if props:
                if m.name not in TINTS:
                    vcol_mat(m, o.data, m.name)
                continue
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
    roots = [o for o in new if o.parent is None]
    return roots[0], new


def place(root, at, yaw_deg=0.0, scale=1.0):
    root.matrix_world = K.G2B @ Matrix.Translation(K.gv(at)) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Y") @ Matrix.Scale(scale, 4) @ K.B2G
    bpy.context.view_layer.update()


def head_top(animal):
    return json.loads((ROOT / "assets" / "fighters" / f"{animal}.rig.json").read_text())["head_top"]


bao, bao_all = load(ROOT / "assets" / "twists" / "hot_bao.glb", props=True)
steamer, st_all = load(ROOT / "assets" / "twists" / "bao_steamer.glb", props=True)
# a second bun for the steamer shots
bao2, bao2_all = load(ROOT / "assets" / "twists" / "hot_bao.glb", props=True)
fighters = {a: load(ROOT / "assets" / "fighters" / f"{a}.glb") for a in ("tiger", "mouse", "bear", "panda")}
cam = K.render_setup((800, 800))
sc.render.use_freestyle = False
sc.view_layers[0].use_freestyle = False
floor = K.arena_floor(9.0)
pale = K.arena_floor(9.0)
pale.data.materials[0] = K.mat("_pale", "eef0f4", 0.9)
for o in (floor, pale):
    for d in o.data.color_attributes[0].data:
        d.color = (1, 1, 1, 1)

ALL = [bao] + [bao2, steamer] + [f[0] for f in fighters.values()]
FAR = (80, 0, 80)


def obj(group, name):
    for o in group:
        if o.name.split(".")[0] == name:
            return o
    return None


def state(group, swell=0.0, deflate=0.0, face="face_grumpy", tint=(1, 1, 1)):
    for o in group:
        if o.type != "MESH":
            continue
        n = o.name.split(".")[0]
        if n.startswith("face_"):
            o.hide_render = n != face
        if o.data.shape_keys:
            o.data.shape_keys.key_blocks["swell"].value = swell
            o.data.shape_keys.key_blocks["deflate"].value = deflate
    TINTS["bao"].default_value = (*(K.srgb_to_linear(c) for c in tint), 1)


def stage(*shown, floor_ob=floor):
    """Parks everything not shown far away."""
    for r in ALL:
        if r not in shown:
            place(r, FAR)
    floor.hide_render = floor_ob is not floor
    pale.hide_render = floor_ob is not pale


def shot(name, target, yaw, pitch, dist, lens=60):
    K.shoot(cam, str(OUT / f"bao_{name}.png"), target, yaw, pitch, dist, lens=lens)


PANIC = (1.0, 0.62, 0.56)
lid = obj(st_all, "lid")

# --- Turntable (resting, grumpy) -----------------------------------------------------------------
stage(bao)
place(bao, (0, 0, 0))
state(bao_all)
c = (0, 0.3, 0)
for name, yaw, pitch in (("front", 0, 10), ("3q", 35, 22), ("side", 90, 10), ("back", 180, 15), ("top", 0, 89)):
    shot(f"turn_{name}", c, yaw, pitch, 3.2)
# the swell, and the faces
state(bao_all, swell=0.5)
shot("swell_half", (0, 0.4, 0), 25, 22, 3.6)
state(bao_all, swell=1.0)
shot("swell_full_grumpy", (0, 0.4, 0), 25, 22, 3.6)
state(bao_all, swell=1.0, face="face_furious", tint=PANIC)
shot("swell_full_furious", (0, 0.4, 0), 25, 22, 3.6)
state(bao_all, deflate=1.0, face="face_deflated")
shot("deflated", (0, 0.1, 0), 20, 35, 3.2)
shot("deflated_top", (0, 0.1, 0), 0, 70, 3.2)
state(bao_all)
shot("rest_3q", (0, 0.4, 0), 25, 22, 3.6)
for face, kw in (("face_grumpy", {}), ("face_furious", {"tint": PANIC}), ("face_deflated", {"deflate": 1.0})):
    state(bao_all, face=face, **kw)
    if face == "face_deflated":
        shot(f"close_{face}", (0, 0.12, -0.2), 0, 45, 1.7)
    else:
        shot(f"close_{face}", (0, 0.3, -0.3), 0, 22, 1.6)
state(bao_all)

# --- Size: on Fighters' heads --------------------------------------------------------------------
for animal in ("tiger", "mouse", "bear"):
    froot = fighters[animal][0]
    stage(bao, froot)
    place(froot, (0, 0, 0))
    ht = head_top(animal) - 0.05
    place(bao, (0, ht, 0))
    state(bao_all)
    shot(f"size_{animal}", (0, ht * 0.62, 0), 25, 12, 7.0, lens=50)
    if animal == "tiger":
        state(bao_all, swell=1.0, face="face_furious", tint=PANIC)
        shot("size_tiger_swollen", (0, ht * 0.62, 0), 25, 12, 7.0, lens=50)
        state(bao_all)
        shot("size_tiger_side", (0, ht * 0.62, 0), 90, 8, 7.0, lens=50)

# --- Match camera (client.gd CAMERA_POS / CAMERA_LOOK, 50 degree fov) -----------------------------
tig, pan, mou = fighters["tiger"][0], fighters["panda"][0], fighters["mouse"][0]
for fl, tag in ((floor, "dojo"), (pale, "pale")):
    stage(bao, tig, pan, mou, floor_ob=fl)
    place(tig, (0.2, 0, 0.6), 200)
    place(pan, (-2.4, 0, -0.8), 120)
    place(mou, (2.3, 0, 1.4), 250)
    # the face looks at the camera (+Z), whatever way the holder faces
    place(bao, (0.2, head_top("tiger") - 0.05, 0.6), 180)
    for sw, face, tint, nm in ((0.0, "face_grumpy", (1, 1, 1), "rest"), (1.0, "face_furious", PANIC, "panic")):
        state(bao_all, swell=sw, face=face, tint=tint)
        K.shoot_at(cam, str(OUT / f"bao_match_{tag}_{nm}.png"), (0, 17, 13), (0, 0, 0.5), 50)
    state(bao_all)
    K.shoot_at(cam, str(OUT / f"bao_match_{tag}_close.png"), (0, 9.5, 7.5), (0, 0.6, 0.8), 32)

# --- The steamer ----------------------------------------------------------------------------------
stage(steamer, bao2)
place(steamer, (0, 0, 0))
place(bao2, FAR)
lid.rotation_euler = (0, 0, 0)
shot("steamer_closed", (0, 0.3, 0), 30, 25, 4.2)
shot("steamer_top", (0, 0.3, 0), 0, 89, 4.2)
# lid tipped up at the back edge, the bun peeking out
lid_rest = lid.matrix_basis.copy()
hinge = K.gv(0, 0, 0.83)
m_g = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(55), 4, "X") @ Matrix.Translation(-hinge)
lid.matrix_basis = K.G2B @ m_g @ K.B2G @ lid_rest
place(bao2, (0, 0.09, 0))
state(bao2_all)
for o in bao2_all:
    if o.type == "MESH" and o.name.split(".")[0].startswith("face_"):
        o.hide_render = o.name.split(".")[0] != "face_grumpy"
shot("steamer_open", (0, 0.45, 0), 25, 28, 4.6)
print("hot bao review renders in", OUT)
