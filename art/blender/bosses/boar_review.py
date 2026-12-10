"""Review renders of boar .glb files (rendered from the exported file, so what
the game loads is what you see):

    blender -b --python art/blender/bosses/boar_review.py -- <out_dir> <label>=<glb> [<label>=<glb> ...]

Per glb, into <out_dir>/<label>/: a turntable (front, 3/4, side, back, top), a
face close-up (front, 3/4), key frames of every clip, and the match camera at
its real distance (CAMERA_POS 0,17,13 looking at 0,0,0.5, fov 50) on a Bamboo
Grove-green floor beside two Fighters for scale. Then compose the sheets with
art/blender/review_sheet.py.
"""
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

FIGHTERS = [("tiger", (-3.0, 0, 2.4), 200), ("panda", (3.2, 0, 2.0), 150)]
KEYS = [("Idle", .25), ("Windup", 1.0), ("Charge", .25), ("Crash", .25), ("Crash", 1.0),
        ("Stunned", .25), ("Stunned", .75), ("Defeated", 1.0)]


def colour_as_col(objs):
    """The kit's render multiplies a "Col" vertex colour: rename the imported one, or add white."""
    for o in objs:
        if o.type != "MESH":
            continue
        ca = o.data.color_attributes
        if "Col" in ca:
            continue
        if len(ca):
            src = ca[0]
            col = ca.new("Col", "FLOAT_COLOR", "POINT")
            if src.domain == "POINT":
                for d, e in zip(col.data, src.data):
                    d.color = e.color
            else:
                loops = o.data.loops
                for li, e in enumerate(src.data):
                    col.data[loops[li].vertex_index].color = e.color
        else:
            col = ca.new("Col", "FLOAT_COLOR", "POINT")
            for d in col.data:
                d.color = (1, 1, 1, 1)


def import_glb(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.context.scene.objects if o not in before]
    colour_as_col(new)
    roots = [o for o in new if o.parent is None]
    return new, roots


def set_clip(arm, name, u):
    ad = arm.animation_data or arm.animation_data_create()
    if name is None:
        ad.action = None
        for b in arm.pose.bones:
            b.matrix_basis.identity()
        bpy.context.view_layer.update()
        return
    act = next(a for a in bpy.data.actions if a.name == name or a.name.startswith(name + "_"))
    ad.action = act
    if hasattr(ad, "action_slot") and len(getattr(act, "slots", [])):
        ad.action_slot = act.slots[0]
    a, b = act.frame_range
    bpy.context.scene.frame_set(int(round(a + (b - a) * u)))
    bpy.context.view_layer.update()


def place(roots, pos, yaw_deg):
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Y")
    for r in roots:
        r.matrix_world = K.G2B @ m @ K.B2G @ r.matrix_world


def floor():
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=9.0)
    bm.transform(K.B2G)
    ob = K.obj_from_bm("FLOOR", bm, K.mat("_grove_floor", "2f5527", .95), smooth=False)
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    bm = bmesh.new()
    for x, z in ((-5.5, -3.5), (-6.2, -2.6), (5.8, -4.2), (6.6, -3.0), (-7.0, 3.0), (6.8, 4.4)):
        K.lathe(bm, 0, 1, lambda t: .16, sides=10, rings=1, offset=(0, 0, 0))
        for v in bm.verts[-22:]:
            v.co = Vector((v.co.x + x, v.co.z * 5.5, v.co.y + z))
    ob2 = K.obj_from_bm("STALKS", bm, K.mat("_stalk", "6f9a3a", .9), smooth=True)
    col = ob2.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    return [ob, ob2]


def size_of(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in objs:
        if o.type != "MESH" or o.name.startswith("Icosphere"):
            continue
        e = o.evaluated_get(dg)
        me = e.to_mesh()
        pts += [K.B2G @ (o.matrix_world @ v.co) for v in me.vertices]
        e.to_mesh_clear()
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def render(label, glb, out):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots = import_glb(glb)
    arm = next((o for o in new if o.type == "ARMATURE"), None)
    set_clip(arm, None, 0)
    lo, hi = size_of(new)
    tris = 0
    dg = bpy.context.evaluated_depsgraph_get()
    for o in new:
        if o.type == "MESH" and not o.name.startswith("Icosphere"):
            me = o.evaluated_get(dg).to_mesh()
            tris += sum(len(p.vertices) - 2 for p in me.polygons)
            o.evaluated_get(dg).to_mesh_clear()
    print(f"SIZE {label}: x {lo.x:.2f}..{hi.x:.2f}  y {lo.y:.2f}..{hi.y:.2f}  z {lo.z:.2f}..{hi.z:.2f}  tris {tris}")
    cam = K.render_setup((640, 640))
    tg = (0, 1.25, -.1)
    for name, yaw, pitch in (("front", 0, 8), ("q34", 40, 16), ("side", 90, 4), ("back", 180, 12), ("top", 0, 89)):
        K.shoot(cam, f"{out}/turn_{name}.png", tg, yaw, pitch, 7.6, lens=50)
    K.shoot(cam, f"{out}/face_front.png", (0, 1.6, -1.6), 0, 6, 4.2, lens=50)
    K.shoot(cam, f"{out}/face_q34.png", (0, 1.6, -1.5), 35, 14, 4.4, lens=50)
    for clip, u in KEYS:
        set_clip(arm, clip, u)
        tag = f"{clip}_{int(u*100):03d}"
        K.shoot(cam, f"{out}/pose_{tag}.png", tg, 50, 14, 8.0, lens=50)
        if clip in ("Stunned", "Crash", "Windup") and (u > .5 or clip == "Stunned"):
            K.shoot(cam, f"{out}/poseface_{tag}.png", (0, 1.2, -1.6), 0, 4, 4.8, lens=50)
    set_clip(arm, None, 0)
    # The match camera: the boar at the centre, two Fighters for scale.
    for o in floor():
        pass
    for animal, pos, yaw in FIGHTERS:
        fnew, froots = import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
        place(froots, pos, yaw)
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1280, 720
    # Yaw (degrees about +Y): 0 faces away from the camera (-Z), 180 toward it, 90 to screen left.
    for name, yaw in (("match_left", 90), ("match_toward", 200), ("match_away", -25)):
        for r in roots:
            r.matrix_world = Matrix.Identity(4)
        place(roots, (0, 0, -.5), yaw)
        K.shoot_at(cam, f"{out}/{name}.png", (0, 17, 13), (0, 0, .5), 50)
        # The same camera, zoomed on the middle of the frame (a crop at the game's distance).
        K.shoot_at(cam, f"{out}/{name}_zoom.png", (0, 17, 13), (0, 0, .5), 20)
    for r in roots:
        r.matrix_world = Matrix.Identity(4)
    place(roots, (0, 0, -.5), -60)
    for clip, u in (("Windup", 1.0), ("Charge", .25), ("Stunned", .25), ("Crash", .25)):
        set_clip(arm, clip, u)
        K.shoot_at(cam, f"{out}/match_{clip}_zoom.png", (0, 17, 13), (0, 0, .5), 20)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = argv[0]
    for pair in argv[1:]:
        label, glb = pair.split("=", 1)
        render(label, glb, os.path.join(out, label))


main()
