"""Review renders of assets/bosses/ai_wall.glb (rendered from the exported file):

    blender -b --python art/blender/bosses/ai_wall_review.py -- <out_dir> [<glb>]

Front, 3/4, side and top views; the match camera at its real distance with the
wall at the back of the Jade Server Shrine (origin at z = -19.5) and three
Fighters for scale; intact vs broken close-ups of every Part_*; and a names
overlay. The game draws the faces; here the central 3x3 Faces get a stand-in
giant face (one drawing spread over them by world position) and the others
scrolling "text", only so the review reads. Compose with ai_wall_sheets.py.
"""
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from bpy_extras.object_utils import world_to_camera_view

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

WALL_Z = -19.5
FACE_COLS = (2, 3, 4)


def colour_as_col(objs):
    for o in objs:
        if o.type != "MESH":
            continue
        ca = o.data.color_attributes
        if "Col" in ca:
            continue
        col = ca.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)


def import_glb(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.context.scene.objects if o not in before]
    colour_as_col(new)
    return new, [o for o in new if o.parent is None]


def place(roots, pos, yaw_deg=0.0):
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Y")
    for r in roots:
        r.matrix_world = K.G2B @ m @ K.B2G


def gpos(o):
    return K.B2G @ o.matrix_world.translation


def node_by(new, name):
    return next(o for o in new if o.name == name or o.name.split(".")[0] == name and o.parent and o.parent.name == "AiWall")


def emission_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs[0])
    return m, nt, em


def face_material(centre_x, centre_y):
    """One giant face over the central block: drawn from world x and height (Blender x, z)."""
    m, nt, em = emission_mat("_review_face")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])

    def feature(cx, cy, rx, ry):
        """1 inside an ellipse at (cx, cy) with radii rx, ry (world, relative to the face centre)."""
        dx = nt.nodes.new("ShaderNodeMath"); dx.operation = "SUBTRACT"
        nt.links.new(sep.outputs[0], dx.inputs[0]); dx.inputs[1].default_value = centre_x + cx
        dy = nt.nodes.new("ShaderNodeMath"); dy.operation = "SUBTRACT"
        nt.links.new(sep.outputs[2], dy.inputs[0]); dy.inputs[1].default_value = centre_y + cy
        sx = nt.nodes.new("ShaderNodeMath"); sx.operation = "DIVIDE"
        nt.links.new(dx.outputs[0], sx.inputs[0]); sx.inputs[1].default_value = rx
        sy = nt.nodes.new("ShaderNodeMath"); sy.operation = "DIVIDE"
        nt.links.new(dy.outputs[0], sy.inputs[0]); sy.inputs[1].default_value = ry
        cv = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(sx.outputs[0], cv.inputs[0]); nt.links.new(sy.outputs[0], cv.inputs[1])
        ln = nt.nodes.new("ShaderNodeVectorMath"); ln.operation = "LENGTH"
        nt.links.new(cv.outputs[0], ln.inputs[0])
        return ln.outputs["Value"]

    def lt(sock, v):
        n = nt.nodes.new("ShaderNodeMath"); n.operation = "LESS_THAN"
        nt.links.new(sock, n.inputs[0]); n.inputs[1].default_value = v
        return n.outputs[0]

    def gt(sock, v):
        n = nt.nodes.new("ShaderNodeMath"); n.operation = "GREATER_THAN"
        nt.links.new(sock, n.inputs[0]); n.inputs[1].default_value = v
        return n.outputs[0]

    def op(a, b, kind):
        n = nt.nodes.new("ShaderNodeMath"); n.operation = kind
        nt.links.new(a, n.inputs[0]); nt.links.new(b, n.inputs[1])
        return n.outputs[0]

    eye_l = lt(feature(-2.7, .9, 1.0, 1.15), 1.0)
    eye_r = lt(feature(2.7, .9, 1.0, 1.15), 1.0)
    pup_l = lt(feature(-2.5, .75, .38, .45), 1.0)
    pup_r = lt(feature(2.9, .75, .38, .45), 1.0)
    ring = feature(0, 1.0, 3.1, 3.1)
    mouth = op(op(gt(ring, .86), lt(ring, 1.0), "MULTIPLY"), lt(sep.outputs[2], centre_y - 1.3), "MULTIPLY")
    bright = op(op(eye_l, eye_r, "MAXIMUM"), mouth, "MAXIMUM")
    dark = op(pup_l, pup_r, "MAXIMUM")
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    nt.links.new(bright, mix.inputs["Factor"])
    mix.inputs[6].default_value = (0.02, 0.09, 0.06, 1)
    mix.inputs[7].default_value = (0.55, 1.0, 0.75, 1)
    mix2 = nt.nodes.new("ShaderNodeMix"); mix2.data_type = "RGBA"
    nt.links.new(dark, mix2.inputs["Factor"])
    nt.links.new(mix.outputs[2], mix2.inputs[6])
    mix2.inputs[7].default_value = (0.01, 0.03, 0.02, 1)
    nt.links.new(mix2.outputs[2], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.4
    return m


def text_material():
    m, nt, em = emission_mat("_review_text")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    br = nt.nodes.new("ShaderNodeTexBrick")
    br.inputs["Scale"].default_value = 9.0
    br.inputs["Mortar Size"].default_value = 0.04
    br.inputs["Color1"].default_value = (0.15, 0.6, 0.4, 1)
    br.inputs["Color2"].default_value = (0.03, 0.15, 0.1, 1)
    br.inputs["Mortar"].default_value = (0.02, 0.07, 0.05, 1)
    br.inputs["Brick Width"].default_value = 0.35
    br.inputs["Row Height"].default_value = 0.12
    nt.links.new(tc.outputs["UV"], br.inputs["Vector"])
    nt.links.new(br.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0
    return m


def screens_of(new):
    out = {}
    for o in new:
        base = o.name.split(".")[0]
        if base.startswith("Screen_"):
            out[int(base[7:])] = o
    return out


def dress_faces(new):
    scr = screens_of(new)
    centre = [gpos(scr[i].children[0]) for i in (3, 10, 17)]
    cx, cy = 0.0, sum(c.y for c in centre) / 3
    fm, tm = face_material(cx, cy), text_material()
    for i, s in scr.items():
        col = i % 7
        face = s.children[0]
        face.data.materials.clear()
        face.data.materials.append(fm if col in FACE_COLS else tm)


def set_broken(new, broken):
    for o in new:
        base = o.name.split(".")[0]
        if o.parent is not None and o.parent.name.split(".")[0].startswith("Part_"):
            show = (base == "Broken") == broken
            for x in [o] + list(o.children_recursive):
                x.hide_render = not show


def floor():
    """The Jade Server Shrine's slate terrace (radius 18) with its gold kerb, on a darker apron."""
    objs = []
    for name, rad, y, hexc in (("FLOOR", 18.0, 0.0, "2b3332"), ("TERRACE", 26.0, -0.04, "18211f")):
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=True, segments=96, radius=rad)
        bm.transform(K.B2G)
        bm.transform(Matrix.Translation((0, y, 0)))
        objs.append(K.obj_from_bm(name, bm, K.mat("_" + name, hexc, .95), smooth=False))
    bpy.ops.mesh.primitive_torus_add(major_radius=17.15, minor_radius=0.08, major_segments=96, minor_segments=6,
                                     location=(0, 0, 0.03))
    t = bpy.context.active_object
    t.data.materials.append(K.mat("_kerb", "d9a441", .4))
    objs.append(t)
    colour_as_col(objs)
    return objs


def label(text, at_g, cam, size=0.32, colour=(0.05, 0.03, 0.02)):
    cu = bpy.data.curves.new("lbl", "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    ob = bpy.data.objects.new("lbl", cu)
    bpy.context.collection.objects.link(ob)
    m, nt, em = emission_mat("_lbl")
    em.inputs["Color"].default_value = (*colour, 1)
    cu.materials.append(m)
    ob.location = K.to_b(at_g)
    ob.rotation_euler = cam.rotation_euler
    return ob


def before(out, glb):
    """The code-built shrine monitor it replaces (exported from ai_boss_model.gd), for before/after."""
    K.reset()
    K.clear_mats()
    new, roots = import_glb(glb)
    place(roots, (0, 0, 0), 180)
    cam = K.render_setup((1600, 900))
    _, fr = import_glb(ROOT / "assets" / "fighters" / "tiger.glb")
    place(fr, (2.2, 0, 3.0), 180)
    K.shoot_at(cam, f"{out}/before_front.png", (0, 6.0, 34.0), (0, 5.2, 0), 26)
    K.shoot_at(cam, f"{out}/before_q34.png", (22, 10.0, 26.0), (0, 4.6, 0), 34)
    for o in fr:
        bpy.data.objects.remove(o)
    place(roots, (0, 0, -11.0), 180)
    floor()
    bpy.context.scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.06, 0.05, 1)
    for animal, at, yaw in (("tiger", (-3.5, 0, -5.0), 200), ("panda", (0.5, 0, -6.5), 160), ("monkey", (4.0, 0, -4.5), 180)):
        _, f2 = import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
        place(f2, at, yaw)
    K.shoot_at(cam, f"{out}/before_match_near.png", Vector((0, 17, 13)) * 1.7, Vector((0, 0, .5)), 50)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = argv[0]
    if len(argv) > 2 and argv[1] == "--before":
        before(out, argv[2])
        return
    glb = argv[1] if len(argv) > 1 else str(ROOT / "assets" / "bosses" / "ai_wall.glb")
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots = import_glb(glb)
    wall = roots[0]
    dress_faces(new)
    set_broken(new, False)
    cam = K.render_setup((1600, 900))
    sc = bpy.context.scene
    sc.render.line_thickness = 1.4
    # A Fighter at the foot of the wall for scale in the studio views.
    fnew, froots = import_glb(ROOT / "assets" / "fighters" / "tiger.glb")
    place(froots, (0, 0, 3.0), 180)
    K.shoot_at(cam, f"{out}/front.png", (0, 6.0, 34.0), (0, 5.2, 0), 26)
    K.shoot_at(cam, f"{out}/q34.png", (22, 10.0, 26.0), (0, 4.6, 0), 34)
    K.shoot_at(cam, f"{out}/side.png", (30, 6.0, 1.0), (0, 5.0, 0.5), 30)
    K.shoot_at(cam, f"{out}/top.png", (0, 40.0, 4.0), (0, 0, 1.5), 40)
    K.shoot_at(cam, f"{out}/back.png", (-14, 12.0, -26.0), (0, 4.6, 0), 34)
    # Intact vs broken, close.
    parts = {}
    for o in new:
        base = o.name.split(".")[0]
        if base.startswith("Part_") and o.parent is wall:
            parts[base] = gpos(o)
    shots = [("fan_l", parts["Part_fan_l"], (3.5, 2.0, 7.0), 22), ("screen_l", parts["Part_screen_l"], (3.5, 2.0, 7.0), 22),
             ("antenna", parts["Part_antenna"] + Vector((0, 1.2, 0)), (2.5, 3.0, 8.0), 24),
             ("fan_r", parts["Part_fan_r"], (-3.5, 2.0, 7.0), 22), ("screen_r", parts["Part_screen_r"], (-3.5, 2.0, 7.0), 22)]
    for broken in (False, True):
        set_broken(new, broken)
        tag = "broken" if broken else "intact"
        for name, at, off, fov in shots:
            K.shoot_at(cam, f"{out}/part_{name}_{tag}.png", at + Vector(off), at, fov)
        K.shoot_at(cam, f"{out}/q34_{tag}.png", (22, 10.0, 26.0), (0, 4.6, 0), 34)
    set_broken(new, False)
    # Names overlay: the front view with every named node labelled.
    for f in froots + fnew:
        f.hide_render = True
    sc.render.use_freestyle = False
    pos, look = Vector((0, 6.0, 34.0)), Vector((0, 5.2, 0))
    cam.location = K.to_b(pos)
    cam.rotation_euler = (K.to_b(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
    plain = text_material()
    for i, sc_ob in screens_of(new).items():
        sc_ob.children[0].data.materials[0] = plain
    lbls = []
    for o in new:
        base = o.name.split(".")[0]
        if o.parent is wall and (base.startswith(("Screen_", "Socket_", "Part_"))):
            p = gpos(o)
            if base.startswith("Screen_"):
                p = gpos(o.children[0])
                txt = f"{base}\nMuzzle_{base[7:]}"
            elif base.startswith("Part_"):
                txt = base + "\nIntact | Broken" + ("\nIntact > Blades" if "fan" in base else "")
                p = p + (Vector((2.4, 1.4, 1.0)) if "antenna" in base else
                         Vector((0, -1.45 if "screen" in base else 1.35, 1.0)))
            else:
                txt = base
                p = p + Vector((0, .75, .6))
            lbls.append(label(txt, p + Vector((0, 0, .8)), cam, .3 if base.startswith("Screen_") else .27,
                              (1, 1, 1) if base.startswith("Screen_") else
                              (0.05, 0.03, 0.02) if "antenna" in base else (1.0, 0.8, 0.1)))
    K.shoot_at(cam, f"{out}/names.png", pos, look, 29)
    for lb in lbls:
        bpy.data.objects.remove(lb)
    dress_faces(new)
    sc.render.use_freestyle = True
    # The match camera: the wall at the back of the shrine, three Fighters in front.
    for f in fnew:
        bpy.data.objects.remove(f)
    place([wall], (0, 0, WALL_Z))
    floor()
    sc.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.03, 0.06, 0.05, 1)
    for animal, at, yaw in (("tiger", (-3.5, 0, -11.0), 200), ("panda", (0.5, 0, -12.5), 160), ("monkey", (4.0, 0, -9.5), 180),
                            ("rabbit", (-1.0, 0, 2.0), 30), ("bear", (6.0, 0, 3.0), -40)):
        _, fr = import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
        place(fr, at, yaw)
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    for name, zoom, drift in (("match_near", 1.7, 0.0), ("match_far", 2.05, 0.0), ("match_drift", 1.7, -6.0),
                              ("match_usual", 1.0, 0.0)):
        at = Vector((0, 0, drift))
        K.shoot_at(cam, f"{out}/{name}.png", at + Vector((0, 17, 13)) * zoom, at + Vector((0, 0, .5)), 50)
    set_broken(new, True)
    K.shoot_at(cam, f"{out}/match_near_broken.png", Vector((0, 17, 13)) * 1.7, Vector((0, 0, .5)), 50)


main()
