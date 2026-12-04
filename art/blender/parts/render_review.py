"""Review renders of a Fighter's accessory set and Club (EEVEE, the kit's studio light
and ink outline), headless:

    blender -b --python art/blender/parts/render_review.py -- <animal> <out dir> \
        --body <body.glb> [--code <code model.glb>] [--club-y <y>] [--h <height>]

<body.glb> is what the parts are shown on: the current game model (the code model
exported by tools/export_code_model.gd) or the modeler's new Blender body. --code
is the code model as it is today, for the before panels and the match-camera check.
Writes <animal>_<shot>.png into <out dir>; review_sheets.py lays them out.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import parts_kit as P  # noqa: E402

K = P.K


def args():
    a = sys.argv[sys.argv.index("--") + 1:]
    out = {"animal": a[0], "out": a[1]}
    i = 2
    while i < len(a):
        out[a[i][2:]] = a[i + 1]
        i += 2
    return out


def load(path):
    """Imports a .glb; returns its top-level objects and all of them."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for ob in new:
        if ob.type == "MESH":
            me = ob.data
            if "Col" not in me.color_attributes:
                if len(me.color_attributes):
                    me.color_attributes[0].name = "Col"
                else:
                    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
                    for d in col.data:
                        d.color = (1, 1, 1, 1)
            me.color_attributes.active_color = me.color_attributes["Col"]
            for mt in me.materials:
                if mt and mt.use_nodes:
                    for nd in mt.node_tree.nodes:
                        if nd.type == "VERTEX_COLOR":
                            nd.layer_name = "Col"
                        elif nd.type == "ATTRIBUTE" and nd.attribute_type == "GEOMETRY":
                            nd.attribute_name = "Col"
    return [o for o in new if o.parent is None], new


def holder(tops, pos=(0, 0, 0), yaw=0.0, name="holder"):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.location = K.to_b(Vector(pos))
    e.rotation_euler = (0, 0, math.radians(yaw))
    for o in tops:
        o.parent = e
    return e


def show(objs, on):
    for o in objs:
        o.hide_render = not on


def hide_named(objs, root_name):
    """Hides the parts under the node called root_name (the code model's own Club)."""
    for o in objs:
        if o.name.split(".")[0] == root_name:
            for c in [o] + list(o.children_recursive):
                c.hide_render = True


def fighter(a, pos=(0, 0, 0), yaw=0.0, with_parts=True, body_key="body"):
    """One Fighter: body (+ parts and the new Club), at pos turned by yaw (degrees, Godot)."""
    tops, objs = [], []
    t, o = load(a[body_key])
    tops += t
    objs += o
    hide_named(o, "Club")
    if with_parts:
        t, o = load(a["acc"])
        tops += t
        objs += o
        t, o = load(a["club"])
        club_h = holder(t, (0, float(a["club-y"]), 0), 0, "club_at")
        tops.append(club_h)
        objs += o
    h = holder(tops, pos, yaw)
    return h, objs


def main():
    a = args()
    animal = a["animal"]
    out = a["out"]
    os.makedirs(out, exist_ok=True)
    a["acc"] = os.path.join(P.OUT, f"{animal}_acc.glb")
    a["club"] = os.path.join(P.OUT, f"{animal}_club.glb")
    h = float(a.get("h", 2.24))
    K.reset()
    sc = bpy.context.scene

    def shot(name, target, yaw, pitch, dist, res=(900, 1000), lens=60.0, ortho=None):
        sc.render.resolution_x, sc.render.resolution_y = res
        K.shoot(cam, os.path.join(out, f"{animal}_{name}.png"), target, yaw, pitch, dist, lens=lens, ortho=ortho)

    # 1. On the body: before (code model) and after, then the parts alone, then the Club.
    _, body_objs = load(a["body"])
    hide_named(body_objs, "Club")
    acc_tops, acc_objs = load(a["acc"])
    club_tops, club_objs = load(a["club"])
    holder(club_tops, (0, float(a["club-y"]), 0), 0, "club_at")
    code_objs = []
    if "code" in a and a["code"] != a["body"]:
        t, code_objs = load(a["code"])
        holder(t, (0, 0, 0), 0, "code")
        show(code_objs, False)
    cam = K.render_setup()
    sc.eevee.taa_render_samples = 32
    mid = (0, h * 0.5, 0)
    if code_objs:
        show(body_objs + acc_objs + club_objs, False)
        show(code_objs, True)
        hide_named(code_objs, "Club")
        shot("before_34", mid, 35, 14, 7.6)
        show(code_objs, False)
        show(body_objs + acc_objs + club_objs, True)
        hide_named(body_objs, "Club")
    else:
        show(acc_objs + club_objs, False)
        shot("before_34", mid, 35, 14, 7.6)
        show(acc_objs + club_objs, True)
    for name, yaw, pitch in (("front", 0, 8), ("34", 35, 14), ("side", 90, 8), ("back", 180, 14), ("back34", 215, 20),
                             ("top", 0, 62)):
        shot("on_" + name, mid, yaw, pitch, 8.2 if name == "top" else 7.6)
    # Close-ups of the parts on the body.
    shot("close_front", (0, h * 0.62, -0.2), 25, 12, 4.2, res=(1000, 1000))
    shot("close_back", (0, h * 0.55, 0.3), 200, 18, 4.2, res=(1000, 1000))
    # The parts alone.
    show(body_objs + club_objs, False)
    shot("parts_34", (0, h * 0.6, 0), 35, 16, 6.6)
    shot("parts_back", (0, h * 0.6, 0), 215, 18, 6.6)
    # The Club alone.
    show(acc_objs, False)
    show(club_objs, True)
    reach = float(a.get("reach", 2.3))
    cy = float(a["club-y"])
    zc = -reach * 0.5 + 0.05
    shot("club_side", (0, cy, zc), 90, 0, 6.0, res=(1500, 560), ortho=reach * 1.15)
    shot("club_top", (0, cy, zc), 90, 89, 6.0, res=(1500, 560), ortho=reach * 1.15)
    shot("club_34", (0, cy, zc), 55, 28, 6.0, res=(1500, 760), lens=50)
    shot("club_tip", (0, cy, -reach + 0.3), 150, 22, 2.2, res=(900, 760), lens=60)
    shot("club_grip", (0, cy, -0.15), 60, 20, 1.6, res=(900, 760), lens=60)
    match_cam(a, animal, out, h)


def match_cam(a, animal, out, h):
    """The match camera (client.gd CAMERA_POS / CAMERA_LOOK, 50 degree fov, 1280x720)
    over three Fighters before (the code model) and three after, on an arena-coloured floor."""
    K.reset()
    sc = bpy.context.scene
    code = a.get("code", a["body"])
    for i, yaw in enumerate((180, 90, 25)):
        fighter(dict(a, code=code), (-1.4 - i * 1.55, 0, 0.2 * i), yaw, False, "code")
        fighter(a, (1.4 + i * 1.55, 0, 0.2 * i), yaw, True)
    bpy.ops.mesh.primitive_plane_add(size=30)
    floor = bpy.context.active_object
    floor.data.materials.append(K.mat("_floor", "c9a46a", 0.9))
    col = floor.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    cam = K.render_setup()
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.render.line_thickness = 1.0
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle_y = math.radians(50)
    cam.location = K.to_b(Vector((0, 17, 13)))
    d = K.to_b(Vector((0, 0, 0.5))) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x, sc.render.border_max_x = 0.22, 0.78
    sc.render.border_min_y, sc.render.border_max_y = 0.38, 0.78
    sc.render.filepath = os.path.join(out, f"{animal}_match.png")
    bpy.ops.render.render(write_still=True)


main()
