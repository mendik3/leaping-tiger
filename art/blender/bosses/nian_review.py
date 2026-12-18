"""Review renders of the Marionette Nian, called by nian.py --render <dir> after it has
exported (the same scene, posed with the same pose functions that keyed the clips).

Into <dir>: a turntable (front, 3/4, side, back, top) against the night sky, face
close-ups, key frames of every clip, and the match camera (Client.CAMERA_POS 0,17,13
times the Boss camera's zoom, fov 50) on the Shadow Puppet Stage with the paper
screen, firecracker bundles and two Fighters for scale. The green cables are stand-ins
drawn here only (straight up from each string_* node); the client draws the real ones.
Needs assets/arenas/puppet_stage/*.glb (puppet_stage.py) for the match frames.
"""
import math
import os
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

import __main__ as N
import tiger_kit as K

ROOT = Path(__file__).resolve().parents[3]
STAGE = ROOT / "assets" / "arenas" / "puppet_stage"
NIGHT = (0.012, 0.016, 0.04)
STRINGS = ["string_fl", "string_fr", "string_hl", "string_hr", "string_head"]
KEYS = [("Idle", .7), ("Idle", 1.6), ("Swipe_L", .55), ("Swipe_L", .74), ("Swipe_R", .74), ("Stomp_L", .6),
        ("Stomp_L", .9), ("HornCharge", .5), ("HornCharge", 1.0), ("HornRun", .2), ("Dance", .3),
        ("Dance", 1.05), ("Flinch", .2), ("Cower", .5), ("Rage", .45), ("Rage", 1.2), ("Collapse", .4),
        ("Collapse", 2.4)]


def night(cam_scene):
    w = cam_scene.world
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (*NIGHT, 1)
    bg.inputs["Strength"].default_value = 1.0
    # A cool moon fill from the front so the lacquer is not lost in the dark.
    ld = bpy.data.lights.new("moon", "SUN")
    ld.energy = 1.2
    ld.color = (.7, .78, 1.0)
    lo = bpy.data.objects.new("moon", ld)
    lo.rotation_euler = (math.radians(-35), 0, math.radians(180))
    cam_scene.collection.objects.link(lo)


def cable_mat():
    m = bpy.data.materials.get("_cable")
    if m:
        return m
    m = bpy.data.materials.new("_cable")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (.05, .8, .35, 1)
    b.inputs["Emission Color"].default_value = (.1, 1.0, .45, 1)
    b.inputs["Emission Strength"].default_value = 2.5
    return m


_cables = []


def cables(empties, cut=()):
    for o in _cables:
        bpy.data.objects.remove(o)
    _cables.clear()
    bpy.context.view_layer.update()
    for name in STRINGS:
        if name[len("string_"):] in cut:
            continue
        p = K.B2G @ empties[name].matrix_world.translation
        bm = bmesh.new()
        K.tube(bm, p, p + Vector((0, 60, 0)), .06, .06, sides=6)
        ob = K.obj_from_bm("_cable_" + name, bm, cable_mat(), smooth=False)
        col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        _cables.append(ob)


def pose(empties, clip, t):
    N.rest_pose(empties)
    if clip:
        N.apply_pose(empties, N.pose_at(clip, t))
    bpy.context.view_layer.update()


def colour_as_col(objs):
    for o in objs:
        if o.type != "MESH":
            continue
        ca = o.data.color_attributes
        if "Col" in ca:
            continue
        col = ca.new("Col", "FLOAT_COLOR", "POINT")
        if len(ca) > 1:
            src = ca[0]
            if src.domain == "POINT":
                for d, e in zip(col.data, src.data):
                    d.color = e.color
            else:
                for li, e in enumerate(src.data):
                    col.data[o.data.loops[li].vertex_index].color = e.color
        else:
            for d in col.data:
                d.color = (1, 1, 1, 1)


def import_glb(path, pos=(0, 0, 0), yaw=0.0):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.context.scene.objects if o not in before]
    colour_as_col(new)
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(yaw), 4, "Y")
    for r in [o for o in new if o.parent is None]:
        r.matrix_world = K.G2B @ m @ K.B2G @ r.matrix_world
    for o in new:
        if o.animation_data:
            o.animation_data.action = None
    return new


BIG = 1.4


def place_root(root, pos=(0, 0, 0), yaw=0.0, scale=1.0):
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Scale(scale, 4)
    root.matrix_world = K.G2B @ m @ K.B2G
    bpy.context.view_layer.update()


def lowest(parts):
    dg = bpy.context.evaluated_depsgraph_get()
    lo, who = 1e9, ""
    for o in parts:
        mw = K.B2G @ o.matrix_world
        y = min((mw @ v.co).y for v in o.data.vertices)
        if y < lo:
            lo, who = y, o.name
    return lo, who


def stage_floor():
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=7.5)
    bm.transform(K.B2G)
    ob = K.obj_from_bm("_floor", bm, K.mat("_stage_floor", "8a6845", .9), smooth=False)
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    return ob


def render_all(out, root, empties, parts):
    out = str(out)
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    for e in empties.values():
        if e.animation_data:
            e.animation_data.use_nla = False   # pose by hand, not by the clips' NLA tracks
            e.animation_data.action = None
    cam = K.render_setup((640, 640))
    night(sc)
    tg = (0, 2.8, -.8)
    pose(empties, "Idle", 0)
    cables(empties)
    for name, yaw, pitch in (("front", 0, 10), ("q34", 40, 18), ("side", 90, 6), ("back", 180, 14), ("top", 0, 89)):
        K.shoot(cam, f"{out}/turn_{name}.png", tg, yaw, pitch, 15.5, lens=50)
    K.shoot(cam, f"{out}/face_front.png", (0, 4.2, -3.2), 0, 8, 6.4, lens=50)
    K.shoot(cam, f"{out}/face_q34.png", (0, 4.2, -3.0), 35, 22, 6.8, lens=50)
    K.shoot(cam, f"{out}/face_top.png", (0, 4.2, -3.0), 10, 55, 7.5, lens=50)
    floor = stage_floor()
    for clip, t in KEYS:
        pose(empties, clip, t)
        print(f"[nian_review] {clip} @ {t:.2f}: lowest point (y, part) = {lowest(parts)}")
        cables(empties)
        K.shoot(cam, f"{out}/pose_{clip}_{int(t * 100):03d}.png", (0, 2.6, -.6), 45, 20, 16.5, lens=50)
    for limb in ("fl", "hr", "head"):
        pose(empties, "Idle", .3)
        N.apply_pose(empties, N.pose_at("LimbCut_" + limb, .12))
        bpy.context.view_layer.update()
        cables(empties, cut=(limb,))
        K.shoot(cam, f"{out}/pose_LimbCut_{limb}_012.png", (0, 2.6, -.6), 45, 20, 16.5, lens=50)
        pose(empties, "Idle", .3)
        N.apply_pose(empties, N.pose_at("LimbLimp_" + limb, .5))
        bpy.context.view_layer.update()
        cables(empties, cut=(limb,))
        K.shoot(cam, f"{out}/pose_LimbLimp_{limb}_050.png", (0, 2.6, -.6), 45, 20, 16.5, lens=50)
    # A Swipe with every string but one cut: the limp limbs while it still moves.
    pose(empties, "Swipe_R", .74)
    for limb in ("fl", "hl", "head"):
        N.apply_pose(empties, N.pose_at("LimbLimp_" + limb, .7))
    bpy.context.view_layer.update()
    cables(empties, cut=("fl", "hl", "head"))
    K.shoot(cam, f"{out}/pose_ThreeCut_Swipe_R.png", (0, 2.6, -.6), 45, 20, 16.5, lens=50)
    bpy.data.objects.remove(floor)
    # The match camera on the stage, beside two Fighters.
    if not (STAGE / "stage.glb").exists():
        print("[nian_review] no stage pieces yet: skipping the match frames")
        return
    import_glb(STAGE / "stage.glb")
    import_glb(STAGE / "screen_frame.glb", (0, 0, -16.6))
    for p in ((-6.5, .55, 1.5), (7.5, .55, -4.0), (3.0, .55, 7.5)):
        import_glb(STAGE / "firecracker.glb", p, 30)
    import_glb(ROOT / "assets" / "fighters" / "tiger.glb", (-4.0, 0, 5.0), 200)
    import_glb(ROOT / "assets" / "fighters" / "panda.glb", (4.6, 0, 4.0), 150)
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    for clip, t, yaw, tag in (("Idle", .7, 200, "toward"), ("Idle", .7, 90, "left"), ("Swipe_L", .74, 200, "swipe"),
                              ("Stomp_R", .6, 160, "stomp"), ("Dance", 1.05, 200, "dance"),
                              ("Collapse", 2.4, 200, "collapse")):
        place_root(root, (0, 0, -1.5), yaw)
        pose(empties, clip, t)
        cables(empties, cut=() if clip != "Collapse" else ("fl", "fr", "hl", "hr", "head"))
        for zoom in (1.4, 1.85):
            if zoom == 1.85 and tag not in ("toward", "swipe"):
                continue
            pos = Vector((0, 17, 13)) * zoom
            K.shoot_at(cam, f"{out}/match_{tag}_{int(zoom * 100)}.png", tuple(pos), (0, 0, 0), 50)
    place_root(root, (0, 0, -1.5), 200)
    pose(empties, "Idle", .7)
    cables(empties)
    K.shoot_at(cam, f"{out}/match_toward_zoom.png", tuple(Vector((0, 17, 13)) * 1.4), (0, 0, -1.0), 24)
    # What raising the sim's Nian 1.4x (body, head, legs, reaches) would look like at the same camera.
    for clip, t, tag in (("Idle", .7, "toward"), ("Swipe_L", .74, "swipe")):
        place_root(root, (0, 0, -2.5), 200, BIG)
        pose(empties, clip, t)
        cables(empties)
        K.shoot_at(cam, f"{out}/match_big_{tag}_140.png", tuple(Vector((0, 17, 13)) * 1.4), (0, 0, 0), 50)
    place_root(root)
