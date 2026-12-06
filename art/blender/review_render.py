"""Headless review stills, step 2 of 2: renders the scenes tools/review_export.gd
exported from the game (the real face, poses and materials, no Godot window) and
lays them out in labelled sheets with review_sheet.py.

    blender -b --python art/blender/review_render.py -- <dir>/manifest.json [<out dir>]

Each shot: a camera at "from" looking at "at" (Godot space), vertical fov in
degrees, EEVEE with the kit's studio light and ink outline. Sheets go to
<out dir> (default <dir>): before_after.png, turntable.png, faces.png, poses.png,
match.png and index.png.
"""

import array
import json
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import tiger_kit as K  # noqa: E402
import review_sheet as RS  # noqa: E402


def setup(size):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = size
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
    fs = sc.view_layers[0].freestyle_settings
    sc.view_layers[0].use_freestyle = True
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
    for m in bpy.data.materials:
        if m.use_nodes:
            b = m.node_tree.nodes.get("Principled BSDF")
            if b is not None:
                b.inputs["Roughness"].default_value = 0.85
                if "Specular IOR Level" in b.inputs:
                    b.inputs["Specular IOR Level"].default_value = 0.2
    # A floor disc, like the dojo's.
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=9, depth=0.1, location=(0, 0, -0.05))
    fl = bpy.context.object
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.48, 0.33, 0.15, 1)
    fl.data.materials.append(fm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, s):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = s["size"]
    frm, at = K.to_b(Vector(s["from"])), K.to_b(Vector(s["at"]))
    cam.location = frm
    cam.rotation_euler = (at - frm).to_track_quat("-Z", "Y").to_euler()
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(s["fov"])
    sc.render.filepath = s["png"]
    bpy.ops.render.render(write_still=True)


def _lin(c):
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c[:3]]


def load_scene(path):
    """Builds the meshes review_export.gd wrote (world space, Godot axes, float32
    and int32 blocks in the .bin beside the .json) with materials of their colours,
    the baked occlusion in vertex colour multiplied in."""
    data = json.load(open(path))
    raw = open(os.path.join(os.path.dirname(path), data["bin"]), "rb").read()

    def block(e, kind):
        at, size = e[kind]
        return array.array("i" if kind == "i" else "f", raw[at:at + size])
    mats = {}
    for k, m in enumerate(data["meshes"]):
        ix = block(m, "i")
        if len(ix) < 3:
            continue
        v = block(m, "v")
        verts = [(v[j], -v[j + 2], v[j + 1]) for j in range(0, len(v), 3)]  # Godot (x, y, z) -> Blender (x, -z, y)
        if m.get("flip"):
            faces = [(ix[j], ix[j + 1], ix[j + 2]) for j in range(0, len(ix) - 2, 3)]
        else:
            faces = [(ix[j], ix[j + 2], ix[j + 1]) for j in range(0, len(ix) - 2, 3)]  # Godot's front is clockwise
        me = bpy.data.meshes.new(f"{m['name']}_{k}")
        me.from_pydata(verts, [], faces)
        if "n" in m:
            n = block(m, "n")
            nv = [Vector((n[j], -n[j + 2], n[j + 1])).normalized() for j in range(0, len(n), 3)]
            me.normals_split_custom_set_from_vertices(nv)
        me.shade_smooth()
        ao = "ao" in m and bool(m.get("vc"))
        if ao:
            c = block(m, "ao")
            a = me.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
            a.data.foreach_set("color", [x if (j % 4) == 3 else _lin([x])[0] for j, x in enumerate(c)])
        key = (tuple(round(x, 4) for x in m["color"]), ao, bool(m.get("unshaded")))
        if key not in mats:
            mat = bpy.data.materials.new(f"m{len(mats)}")
            mat.use_nodes = True
            nt = mat.node_tree
            bsdf = nt.nodes["Principled BSDF"]
            col = (*_lin(m["color"]), 1.0)
            if key[2]:
                em = nt.nodes.new("ShaderNodeEmission")
                em.inputs["Color"].default_value = col
                nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs["Surface"])
            elif ao:
                at = nt.nodes.new("ShaderNodeVertexColor")
                at.layer_name = "ao"
                mul = nt.nodes.new("ShaderNodeMix")
                mul.data_type = "RGBA"
                mul.blend_type = "MULTIPLY"
                mul.inputs["Factor"].default_value = 1.0
                mul.inputs[6].default_value = col
                nt.links.new(at.outputs["Color"], mul.inputs[7])
                nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
            else:
                bsdf.inputs["Base Color"].default_value = col
            mats[key] = mat
        me.materials.append(mats[key])
        ob = bpy.data.objects.new(me.name, me)
        bpy.context.collection.objects.link(ob)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    man = json.load(open(a[0]))
    out = a[1] if len(a) > 1 else man["dir"]
    os.makedirs(os.path.join(man["dir"], "shots"), exist_ok=True)
    by_glb = {}
    for s in man["shots"]:
        by_glb.setdefault(s["glb"], []).append(s)
    for glb, shots in by_glb.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        load_scene(glb)
        cam = setup(shots[0]["size"])
        for s in shots:
            shoot(cam, s)
    title = man["title"]
    if "sheets" in man:  # a manifest that lays out its own sheets (tools/roster_export.gd)
        by_name = {}
        for s in man["shots"]:
            by_name.setdefault(s["sheet"], []).append(s)
        outs = []
        for sp in man["sheets"]:
            cells = []
            for name in sp["from"]:
                cells += [{"img": c["png"], "label": c["label"]} for c in by_name.get(name, [])]
            spec = {"out": os.path.join(out, sp["name"] + ".png"), "title": sp["title"], "cols": sp["cols"],
                    "cell": sp["cell"], "note": sp.get("note", "rendered from the game's own scene, headless"),
                    "cells": cells}
            RS.sheet(spec)
            outs.append(spec["out"])
        if man.get("index", True):
            RS.sheet({"out": os.path.join(out, "index.png"), "title": f"{title}", "cols": 1, "cell": [1500, 700],
                      "cells": [{"img": p, "label": os.path.basename(p)} for p in outs]})
        return
    groups = {}
    for s in man["shots"]:
        groups.setdefault(s["sheet"], []).append(s)
    specs = [
        ("before_after", f"{title}: before (code model) and after (Blender)", 4, [400, 400], groups["before_after"]),
        ("turntable", f"{title}: turntable (after)", 5, [360, 400], groups["turntable"]),
        ("faces", f"{title}: the expressions the game uses, before (top) and after", 7, [300, 300],
         groups["faces_before"] + groups["faces_after"]),
        ("poses", f"{title}: key poses, before (top) and after", 6, [320, 340],
         groups["poses_before"] + groups["poses_after"]),
        ("match", f"{title}: the match camera at its real distance, beside two others", 2, [640, 360],
         groups["match"]),
    ]
    sheets = []
    for name, t, cols, cell, cells in specs:
        spec = {"out": os.path.join(out, f"{name}.png"), "title": t, "cols": cols, "cell": cell,
                "note": "rendered from the game's own scene (FighterFace, poses), headless",
                "cells": [{"img": c["png"], "label": c["label"]} for c in cells]}
        RS.sheet(spec)
        sheets.append(spec["out"])
    RS.sheet({"out": os.path.join(out, "index.png"), "title": f"{title}: review", "cols": 1, "cell": [1500, 700],
              "cells": [{"img": p, "label": os.path.basename(p)} for p in sheets]})


main()
