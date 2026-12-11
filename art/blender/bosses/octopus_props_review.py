"""Review renders of the round-2 octopus props, from the exported .glb files:

    blender -b --python art/blender/bosses/octopus_props_review.py -- <out_dir> [--only turn,clips,match]

Into <out_dir>/<prop>/: a turntable (front, 3/4, side, back, top) on a patch of deck, and
five frames of every clip. Into <out_dir>/match/: the boss camera at real distance
(1.5 x (0, 17, 13), fov 50) with the props on the deck next to the octopus and three
Fighters, the same without the props (before), and zooms. Compose with octopus_props_sheets.py.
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
sys.path.insert(0, str(HERE))
import tiger_kit as K
import octopus_review as OR

BOSS = ROOT / "assets" / "bosses" / "octopus_props"
ARENA = ROOT / "assets" / "arenas" / "junk_deck"
PROPS = {
    # name: (path, turntable target, distance, origin height above the deck, clips)
    "crab": (BOSS / "crab.glb", (0, 0.45, 0), 3.2, 0.0, ["Scuttle", "Carry", "Launched", "Deliver"]),
    "barrel": (BOSS / "barrel.glb", (0, 0.49, 0), 4.2, 0.49, []),
    "tee": (BOSS / "tee.glb", (0, 0.4, 0), 3.0, 0.0, []),
    "crate": (ARENA / "crate.glb", (0, 0.65, 0), 6.5, 0.0, []),
    "sailor": (ARENA / "sailor.glb", (0, 0.62, 0), 3.6, 0.0, ["Cower", "Flee", "Cheer"]),
    "gull": (ARENA / "gull.glb", (0, 1.2, 0), 3.0, 1.2, ["Fly", "Scatter"]),
    "lantern": (ARENA / "lantern.glb", (0, 1.25, 0), 3.4, 1.9, []),
}


def deck_patch(r=2.5):
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=40, radius=r)
    bm.transform(K.B2G)
    ob = K.obj_from_bm("PATCH", bm, K.mat("_patch", "bb8f5c", .9), smooth=False)
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    return ob


def glb_rest(path):
    """{node name: its rest matrix (Blender space)} read from the glb's JSON."""
    import json
    import struct
    data = Path(path).read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    gl = json.loads(data[20:20 + n])
    out = {}
    for nd in gl.get("nodes", []):
        t = Vector(nd.get("translation", (0, 0, 0)))
        r = nd.get("rotation", (0, 0, 0, 1))
        sc = nd.get("scale", (1, 1, 1))
        from mathutils import Quaternion
        m = Matrix.Translation(t) @ Quaternion((r[3], r[0], r[1], r[2])).to_matrix().to_4x4() \
            @ Matrix.Diagonal((*sc, 1))
        out[nd.get("name")] = K.G2B @ m @ K.B2G
    return out


def load(path):
    """Imports a glb; returns its objects, roots and {clip: action} for this file only."""
    before = set(bpy.data.actions)
    new, roots = OR.import_glb(path)
    acts = {}
    for a in bpy.data.actions:
        if a not in before:
            acts[a.name.split(".")[0]] = a
    return new, roots, acts


def pose_clip(new, acts, clip, u):
    """Puts every animated object of one import on clip at u (0..1); clip None: the rest pose."""
    rigs = [o for o in new if o.animation_data is not None]
    for o in rigs:
        ad = o.animation_data
        if "slot_id" not in o:
            o["slot_id"] = ad.action_slot.identifier if ad.action_slot else "OB" + o.name
        for tr in list(ad.nla_tracks):
            ad.nla_tracks.remove(tr)
        if clip is None:
            ad.action = None
            if "rest_m" in o:
                o.matrix_basis = Matrix([list(r) for r in o["rest_m"]])
            continue
        act = acts[clip]
        ad.action = act
        sl = next((s for s in act.slots if s.identifier == o["slot_id"]), None)
        if sl is not None:
            ad.action_slot = sl
    if clip is not None:
        a, b = acts[clip].frame_range
        bpy.context.scene.frame_set(int(round(a + (b - a) * u)))
    bpy.context.view_layer.update()


def freeze(new, acts, clip, u):
    """Poses one import on clip at u, then drops its animation (the pose stays)."""
    if clip is not None:
        pose_clip(new, acts, clip, u)
    for o in new:
        if o.animation_data is not None:
            o.animation_data_clear()


def hide(new, name):
    for o in new:
        if o.name == name or o.name.startswith(name + "."):
            o.hide_render = True
            for c in o.children_recursive:
                c.hide_render = True


def prop_renders(name, out, only):
    path, tg, dist, lift, clips = PROPS[name]
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots, acts = load(path)
    trs = glb_rest(path)
    for o in new:
        if o.name in trs:
            o["rest_m"] = [list(r) for r in trs[o.name]]
    OR.place(roots, (0, lift, 0), 0)
    deck_patch(max(1.2, dist * 0.45))
    cam = K.render_setup((640, 640))
    rigs = [o for o in new if o.animation_data is not None]
    if "turn" in only:
        if rigs:
            pose_clip(new, acts, "Carry" if name == "crab" else None, 0.0)
        for view, yaw, pitch in (("front", 0, 10), ("q34", 35, 22), ("side", 90, 8), ("back", 180, 14), ("top", 0, 89)):
            K.shoot(cam, f"{out}/turn_{view}.png", tg, yaw, pitch, dist, lens=50)
        if name in ("crab", "sailor"):
            face = (0, 0.5, -0.1) if name == "crab" else (0, 0.95, -0.1)
            K.shoot(cam, f"{out}/face.png", face, 12, 10 if name == "crab" else -4, dist * 0.45, lens=50)
    if "clips" in only:
        for clip in clips:
            for i, u in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
                pose_clip(new, acts, clip, u)
                if name == "crab" and clip == "Launched":
                    K.shoot(cam, f"{out}/clip_{clip}_{i}.png", (0, 0.6, 0), 35, 22, dist, lens=50)
                elif name == "gull":
                    K.shoot(cam, f"{out}/clip_{clip}_{i}.png", tg, 20, 30, dist, lens=50)
                else:
                    K.shoot(cam, f"{out}/clip_{clip}_{i}.png", tg, 35, 22, dist, lens=50)


# Where the props stand in the match scene (Godot space, bow +Z toward the camera, the octopus at -Z).
LAYOUT = [
    ("crab", (-8.6, 0, -9.6), 120, "Carry", 0.2, ()),
    ("crab", (9.4, 0, -8.2), 230, "Carry", 0.6, ()),
    ("crab", (3.2, 2.6, 0.5), 40, "Launched", 0.3, ()),
    ("tee", (0, 0, -10.8), 0, None, 0, ()),
    ("barrel", (0, 0.5 + 0.43, -10.8), 0, None, 0, ()),
    ("barrel", (-2.6, 0.49, -4.5), 15, None, 0, ()),
    ("crate", (4.2, 0, 1.8), 8, None, 0, ()),
    ("crate", (-4.6, 0, -0.8), 28, None, 0, ("lashing",)),
    ("crate", (6.8, 0, 7.4), -12, None, 0, ()),
    ("sailor", (-1.25, 0, 1.0), 200, "Cower", 0.3, ()),
    ("sailor", (5.1, 0, 3.6), 170, "Cower", 0.6, ()),
    ("sailor", (-7.5, 0, 8.6), 160, "Cheer", 0.5, ()),
    ("sailor", (-3.6, 0, 5.2), 210, "Flee", 0.25, ()),
    ("gull", (-6.0, 7.5, -3.0), 120, "Fly", 0.1, ()),
    ("gull", (7.0, 8.0, -5.0), 230, "Scatter", 0.3, ()),
    ("gull", (1.5, 6.5, 5.0), 300, "Fly", 0.7, ()),
    ("lantern", (0.75, 4.2, 0.0), 0, None, 0, ()),
    ("lantern", (-0.75, 4.2, 0.0), 0, None, 0, ()),
]


def match_renders(out, with_props):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    onew, oroots, oacts = load(ROOT / "assets" / "bosses" / "octopus.glb")
    freeze(onew, oacts, "Idle", 0.25)
    OR.place(oroots, OR.BOSS_AT, 180)
    OR.sea_and_mock_deck(True)
    for animal, pos, yaw in OR.FIGHTERS:
        fnew, froots = OR.import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
        OR.place(froots, pos, yaw)
    if with_props:
        for name, pos, yaw, clip, u, hidden in LAYOUT:
            new, roots, acts = load(PROPS[name][0])
            freeze(new, acts, clip, u)
            for h in hidden:
                hide(new, h)
            OR.place(roots, pos, yaw)
    cam = K.render_setup((1280, 720))
    tag = "after" if with_props else "before"
    cam_pos = Vector((0, 17, 13)) * 1.5
    look = Vector((0, 0, -3.0))
    K.shoot_at(cam, f"{out}/match_{tag}.png", look + cam_pos, look, 50)
    if with_props:
        K.shoot_at(cam, f"{out}/match_near.png", look + Vector((0, 17, 13)) * 1.25, look, 50)
        K.shoot_at(cam, f"{out}/zoom_stern.png", look + cam_pos, Vector((0, 0.5, -9.5)), 20)
        K.shoot_at(cam, f"{out}/zoom_mast.png", look + cam_pos, Vector((1.5, 0.5, 2.0)), 20)
        K.shoot_at(cam, f"{out}/zoom_bow.png", look + cam_pos, Vector((-3.5, 0.5, 6.5)), 20)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    only = {"turn", "clips", "match"}
    if "--only" in argv:
        i = argv.index("--only")
        only = set(argv[i + 1].split(","))
        argv = argv[:i] + argv[i + 2:]
    out = argv[0]
    names = argv[1:] or list(PROPS)
    if only & {"turn", "clips"}:
        for name in names:
            prop_renders(name, os.path.join(out, name), only)
    if "match" in only:
        match_renders(os.path.join(out, "match"), False)
        match_renders(os.path.join(out, "match"), True)


main()
