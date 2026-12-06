"""Headless review stills, part 2: renders the posed models tools/model_export.gd wrote
(the game's own models, faces and poses, exported from a headless Godot) in Blender, so no
Godot window opens:

    blender -b --python art/blender/render_engine.py -- <dir> [WxH]

Reads <dir>/shots.json and writes <dir>/engine_<tag>_<shot>.png for each camera, with the
kit's studio light and ink outline (tiger_kit.render_setup), on the review paper colour.
"""

import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import tiger_kit as K  # noqa: E402


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    d = a[0]
    res = tuple(int(x) for x in (a[1] if len(a) > 1 else "640x640").split("x"))
    shots = json.load(open(os.path.join(d, "shots.json")))
    for s in shots:
        K.reset()
        bpy.ops.import_scene.gltf(filepath=os.path.join(d, s["glb"]))
        # The game multiplies the baked occlusion (vertex colour) into the colour; so do we.
        for m in bpy.data.materials:
            if not m.use_nodes:
                continue
            nt = m.node_tree
            bsdf = nt.nodes.get("Principled BSDF")
            if bsdf is not None and not bsdf.inputs["Base Color"].is_linked:
                attr = nt.nodes.new("ShaderNodeVertexColor")
                attr.layer_name = "Color"
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
                nt.links.new(attr.outputs["Color"], mix.inputs[7])
                nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        for o in bpy.data.objects:
            if o.type == "MESH" and not o.data.color_attributes:
                col = o.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
                for c in col.data:
                    c.color = (1, 1, 1, 1)
            elif o.type == "MESH" and o.data.color_attributes and "Color" not in o.data.color_attributes:
                o.data.color_attributes[0].name = "Color"
        # Hide the import's own non-mesh helpers (lights/cameras never come from Godot).
        cam = K.render_setup(res)
        for c in s["cams"]:
            K.shoot(cam, os.path.join(d, c["png"] + ".png"), c["target"], c["yaw"], c["pitch"], c["dist"], c["lens"])


main()
