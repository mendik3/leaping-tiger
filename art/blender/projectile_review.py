"""Review renders of halfway-charge projectile models, headless:

    godot --headless --path . --script res://tools/projectile_export.gd -- <dir> unicorn,tiger,rabbit
    blender -b --python art/blender/projectile_review.py -- <dir> unicorn tiger,rabbit

Renders the first animal's projectile (the game's own geometry, exported by
tools/projectile_export.gd, at the game's ART_SCALE) close up from above, 3/4 and
the side, its particle, a line-up beside the others given for size, and in flight
between two Fighters from the match camera. Writes <dir>/proj_<shot>.png.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import tiger_kit as K  # noqa: E402

a = sys.argv[sys.argv.index("--") + 1:]
D, MAIN = a[0], a[1]
OTHERS = a[2].split(",") if len(a) > 2 else []
ART_SCALE = 1.15
SHOT_Y = 0.85

K.reset()
cam = K.render_setup()
sc = bpy.context.scene


def vc_material(name, glow):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    # Godot writes its sRGB vertex colours as they are (its shader linearises them): do the same.
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs["Gamma"].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gam.inputs["Color"])
    nt.links.new(gam.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(gam.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = glow
    bsdf.inputs["Roughness"].default_value = 0.5
    return m


def load(path, at=(0, 0, 0), yaw=0.0, scale=1.0, glow=0.35):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    mat = vc_material("vc_" + os.path.basename(path), glow)
    for o in new:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(mat)
            if o.data.color_attributes:
                o.data.color_attributes.active_color = o.data.color_attributes[0]
    for r in [o for o in new if o.parent is None]:
        r.matrix_world = K.G2B @ Matrix.Translation(Vector(at)) @ K.euler_g(0, yaw, 0) @ \
            Matrix.Diagonal((scale, scale, scale, 1)) @ K.B2G @ r.matrix_world
    return new


def vertex_colour_in(obs):
    """The game multiplies each mesh's vertex colour (occlusion; the unicorn's rainbow) into
    its material colour: do the same for imported Fighters."""
    for o in obs:
        if o.type != "MESH" or not o.data.color_attributes:
            continue
        for m in o.data.materials:
            if m is None or m.get("_vc"):
                continue
            m["_vc"] = True
            nt = m.node_tree
            bsdf = nt.nodes.get("Principled BSDF")
            if bsdf is None or bsdf.inputs["Base Color"].is_linked:
                continue
            attr = nt.nodes.new("ShaderNodeVertexColor")
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
            nt.links.new(attr.outputs["Color"], mix.inputs[7])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def clear(obs):
    for o in obs:
        bpy.data.objects.remove(o)


def res(w, h):
    sc.render.resolution_x, sc.render.resolution_y = w, h


def out(n):
    return os.path.join(D, f"proj_{n}.png")


# Close-ups of the main one.
obs = load(os.path.join(D, f"projectile_{MAIN}.glb"), scale=ART_SCALE)
res(900, 800)
K.shoot(cam, out("top"), (0, 0, 0), 0, 89, 4.0, ortho=1.9)
K.shoot(cam, out("34"), (0, 0, 0), 35, 35, 4.0, lens=55)
K.shoot(cam, out("side"), (0, 0, 0), 90, 4, 4.0, ortho=1.9)
K.shoot(cam, out("front"), (0, 0, 0), 0, 10, 4.0, ortho=1.9)
clear(obs)
kind = [f for f in os.listdir(D) if f.startswith("projectile_bit_")]
bit = load(os.path.join(D, "projectile_bit_twinkle.glb"), scale=1.4, glow=0.8) if "projectile_bit_twinkle.glb" in kind else []
if bit:
    res(500, 500)
    K.shoot(cam, out("bit"), (0, 0, 0), 30, 40, 2.0, ortho=0.5)
    clear(bit)

# A line-up with the others, from the match camera's angle, for size.
row = [MAIN] + OTHERS
xs = [(i - (len(row) - 1) / 2) * 1.8 for i in range(len(row))]
obs = []
for x, an in zip(xs, row):
    obs += load(os.path.join(D, f"projectile_{an}.glb"), at=(x, 0, 0), scale=ART_SCALE)
res(1400, 600)
K.shoot(cam, out("lineup"), (0, 0, 0), 0, 53, 8.0, ortho=1.8 * len(row) + 0.6)
clear(obs)

# In flight between Princess Sparkle and Tig-Hu, from the match camera.
fl = K.arena_floor(9.0)
fighters = []
for an, at, yaw in (("unicorn", (-2.4, 0, 0.6), -math.pi / 2 - 0.35), ("tiger", (2.4, 0, 0.2), math.pi / 2 + 0.45)):
    p = os.path.join(REPO, "assets", "fighters", f"{an}.glb")
    if os.path.exists(p):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=p)
        new = [o for o in bpy.data.objects if o not in before]
        for r in [o for o in new if o.parent is None]:
            r.matrix_world = K.G2B @ Matrix.Translation(Vector(at)) @ K.euler_g(0, yaw, 0) @ K.B2G @ r.matrix_world
        fighters += new
        vertex_colour_in(new)
shot = load(os.path.join(D, f"projectile_{MAIN}.glb"), at=(-0.4, SHOT_Y, 0.45), yaw=-math.pi / 2 + 0.1, scale=ART_SCALE)
res(1280, 720)
K.shoot_at(cam, out("match"), (0, 17, 13), (0, 0, 0.5), 50)
K.shoot_at(cam, out("match_close"), (0, 9.5, 7.5), (0, 0.6, 0.6), 32)
print("[projectile_review] done")
