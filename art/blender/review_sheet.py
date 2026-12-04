"""Lays PNGs out in labelled review sheets, headless (no Godot window, no PIL):

    blender -b --python art/blender/review_sheet.py -- <spec.json>

spec.json: a list of sheets (or one sheet), each
    {"out": "<png>", "title": "Master Bao: turntable", "cols": 5, "cell": [360, 400],
     "cells": [{"img": "<png>", "label": "front"}, {"label": "a header cell, no image"}, ...],
     "note": "an optional line under the title"}
Each image is fitted into its cell, its label under it; the sheet is rendered by
EEVEE as flat emissive planes (colours unchanged, Standard view transform).
"""

import json
import math
import os
import sys

import bmesh
import bpy

S = 100.0  # pixels per Blender unit
BG = (0.957, 0.894, 0.757)  # the review paper colour (f4e4c1)
INK = (0.1, 0.07, 0.05)


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def emissive(name, image=None, colour=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        tex.interpolation = "Cubic"
        nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = (*lin(colour), 1.0)
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def plane(name, cx, cy, w, h, mat):
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=0.5, calc_uvs=True)
    for v in bm.verts:
        v.co.x = cx + v.co.x * w
        v.co.y = cy + v.co.y * h
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def text(body, x, y, size, mat, align="CENTER"):
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = body
    cu.size = size
    cu.align_x = align
    cu.align_y = "CENTER"
    ob = bpy.data.objects.new("t", cu)
    ob.location = (x, y, 0.01)
    cu.materials.append(mat)
    bpy.context.collection.objects.link(ob)
    return ob


def sheet(spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cols = int(spec.get("cols", 4))
    cw, ch = spec.get("cell", [360, 400])
    cells = spec["cells"]
    rows = math.ceil(len(cells) / cols)
    pad, label_h = 18, 34
    title_h = 64 if spec.get("title") else 0
    note_h = 30 if spec.get("note") else 0
    W = cols * cw + (cols + 1) * pad
    H = title_h + note_h + rows * (ch + label_h + pad) + pad
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (*lin(BG), 1)
    sc.world = world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(W, H) / S
    cam.location = (W / 2 / S, -H / 2 / S, 5)
    sc.collection.objects.link(cam)
    sc.camera = cam
    ink = emissive("ink", colour=INK)
    grey = emissive("grey", colour=(0.35, 0.3, 0.26))
    card = emissive("card", colour=(0.99, 0.97, 0.92))
    if spec.get("title"):
        text(spec["title"], pad / S, -(title_h * 0.55) / S, 34 / S, ink, "LEFT")
    if spec.get("note"):
        text(spec["note"], pad / S, -(title_h + note_h * 0.45) / S, 19 / S, grey, "LEFT")
    top = title_h + note_h
    for i, c in enumerate(cells):
        r, k = divmod(i, cols)
        x0 = pad + k * (cw + pad)
        y0 = top + pad + r * (ch + label_h + pad)
        cx = (x0 + cw / 2) / S
        cy = -(y0 + ch / 2) / S
        plane(f"card{i}", cx, cy, cw / S, ch / S, card)
        if c.get("img") and os.path.exists(c["img"]):
            img = bpy.data.images.load(c["img"])
            iw, ih = img.size
            fit = min(cw / iw, ch / ih)
            plane(f"img{i}", cx, cy, iw * fit / S, ih * fit / S, emissive(f"m{i}", image=img)).location.z = 0.005
        elif c.get("big"):
            text(c["big"], cx, cy, 30 / S, ink)
        if c.get("label"):
            text(c["label"], cx, -(y0 + ch + label_h * 0.5) / S, 20 / S, ink)
    sc.render.filepath = spec["out"]
    os.makedirs(os.path.dirname(spec["out"]), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print(f"[review_sheet] wrote {spec['out']} ({W}x{H})")


def main():
    path = sys.argv[sys.argv.index("--") + 1]
    data = json.load(open(path))
    for s in data if isinstance(data, list) else [data]:
        sheet(s)


if __name__ == "__main__":
    main()
