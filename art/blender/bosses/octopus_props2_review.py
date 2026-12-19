"""Review renders of the octopus's grab coil and putter (octopus_props.py grab_wrap, putter),
from the exported .glb files, most of them from the match camera's angle (about 52 degrees down):

    blender -b --python art/blender/bosses/octopus_props2_review.py -- <out_dir> [--only turn,clips,hold,match]

Into <out_dir>/<prop>/: a turntable (front, 3/4, side, back, top, and two match-angle views),
five frames of each clip; for the coil, round a broad and a small Fighter, its stub stretched;
<out_dir>/match/: the boss camera at real distance (1.5 x (0, 17, 13), fov 50). Compose with
octopus_props2_sheets.py.
"""
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import tiger_kit as K
import octopus_review as OR

BOSS = OR.ASSETS / "bosses" / "octopus_props"
FIGHTERS = ROOT / "assets" / "fighters"
GAME_PITCH = 52.0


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
        m = Matrix.Translation(t) @ Quaternion((r[3], r[0], r[1], r[2])).to_matrix().to_4x4() @ Matrix.Diagonal((*sc, 1))
        out[nd.get("name")] = K.G2B @ m @ K.B2G
    return out


def load(path):
    before = set(bpy.data.actions)
    new, roots = OR.import_glb(path)
    acts = {a.name.split(".")[0]: a for a in bpy.data.actions if a not in before}
    trs = glb_rest(path)
    for o in new:
        if o.name.split(".")[0] in trs:
            o["rest_m"] = [list(r) for r in trs[o.name.split(".")[0]]]
    return new, roots, acts


def pose_clip(new, acts, clip, u):
    for o in [o for o in new if o.animation_data is not None]:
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
    pose_clip(new, acts, clip, u)
    for o in new:
        if o.animation_data is not None:
            o.animation_data_clear()


def find(new, name):
    return next(o for o in new if o.name.split(".")[0] == name)


def stretch_stub(new, length):
    """The view's job, done here by hand: the stub's Z (Blender's local -Y) scaled to `length` metres."""
    stub = find(new, "stub")
    stub.scale = (1, length, 1)
    bpy.context.view_layer.update()


def wrap_renders(out, only):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots, acts = load(BOSS / "grab_wrap.glb")
    deck_patch(2.4)
    cam = K.render_setup((640, 640))
    tg = (-0.2, 1.0, -0.3)
    if "turn" in only:
        pose_clip(new, acts, None, 0)
        for view, yaw, pitch in (("front", 0, 10), ("q34", 35, 22), ("side", 90, 8), ("back", 180, 14), ("top", 0, 89),
                                 ("game", 0, GAME_PITCH), ("game_q", 40, GAME_PITCH)):
            K.shoot(cam, f"{out}/turn_{view}.png", tg, yaw, pitch, 6.5, lens=50)
    if "clips" in only:
        for i, u in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
            pose_clip(new, acts, "Squeeze", u)
            K.shoot(cam, f"{out}/clip_Squeeze_{i}.png", tg, 20, GAME_PITCH, 6.5, lens=50)
    if "hold" in only:
        pose_clip(new, acts, None, 0)
        for animal in ("panda", "bear", "mouse", "tiger"):
            fnew, froots = OR.import_glb(FIGHTERS / f"{animal}.glb")
            K.shoot(cam, f"{out}/hold_{animal}.png", (0, 1.1, -0.2), 25, GAME_PITCH, 7.0, lens=50)
            K.shoot(cam, f"{out}/hold_{animal}_side.png", (0, 1.2, -0.2), 70, 12, 7.0, lens=50)
            if animal == "tiger":
                pose_clip(new, acts, "Squeeze", 0.4)
                K.shoot(cam, f"{out}/hold_tiger_squeeze.png", (0, 1.1, -0.2), 25, GAME_PITCH, 7.0, lens=50)
                pose_clip(new, acts, None, 0)
            for o in fnew:
                bpy.data.objects.remove(o)
        pose_clip(new, acts, None, 0)
        for animal, k in (("elephant", 1.0), ("frog", 1.0), ("frog", 0.7), ("mouse", 0.7)):
            fnew, froots = OR.import_glb(FIGHTERS / f"{animal}.glb")
            for r in roots:
                r.scale = (k, k, k)
            tag = f"{animal}" if k == 1.0 else f"{animal}_small"
            K.shoot(cam, f"{out}/hold_{tag}.png", (0, 1.1, -0.2), 25, GAME_PITCH, 7.0, lens=50)
            K.shoot(cam, f"{out}/hold_{tag}_side.png", (0, 1.2, -0.2), 70, 12, 7.0, lens=50)
            for o in fnew:
                bpy.data.objects.remove(o)
        for r in roots:
            r.scale = (1, 1, 1)
        stretch_stub(new, 4.0)
        K.shoot(cam, f"{out}/stub_4m.png", (-1.0, 1.0, -2.0), 30, GAME_PITCH, 10.0, lens=50)
        stretch_stub(new, 1.0)


def putter_renders(out, only):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots, acts = load(BOSS / "putter.glb")
    OR.place(roots, (0, 3.15, 0), 0)
    deck_patch(1.8)
    cam = K.render_setup((640, 640))
    tg = (-0.35, 1.6, 0)
    if "turn" in only:
        pose_clip(new, acts, None, 0)
        for view, yaw, pitch in (("front", 0, 8), ("q34", 35, 20), ("side", 90, 8), ("back", 180, 12), ("top", 0, 89),
                                 ("game", 0, GAME_PITCH), ("game_q", 40, GAME_PITCH)):
            K.shoot(cam, f"{out}/turn_{view}.png", tg, yaw, pitch, 6.0, lens=50)
        K.shoot(cam, f"{out}/grip.png", (0, 2.8, 0), 30, 25, 2.0, lens=50)
        K.shoot(cam, f"{out}/head.png", (-0.4, 0.2, 0), 30, 35, 2.4, lens=50)
        find(new, "tip").hide_render = True
        K.shoot(cam, f"{out}/turn_q34_notip.png", tg, 35, 20, 6.0, lens=50)
        find(new, "tip").hide_render = False
    if "clips" in only:
        for i, u in enumerate((0.0, 0.4, 0.57, 0.7, 1.0)):
            pose_clip(new, acts, "Putt", u)
            K.shoot(cam, f"{out}/clip_Putt_{i}.png", (-0.35, 1.5, 0), 90, 20, 6.5, lens=50)


def match_renders(out):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    onew, oroots, oacts = load(OR.ASSETS / "bosses" / "octopus.glb")
    freeze(onew, oacts, "Idle", 0.25)
    OR.place(oroots, OR.BOSS_AT, 180)
    OR.sea_and_mock_deck(True)
    for animal, pos, yaw in OR.FIGHTERS:
        if animal == "panda":
            continue
        fnew, froots = OR.import_glb(FIGHTERS / f"{animal}.glb")
        OR.place(froots, pos, yaw)
    # A held Panda, lifted 0.6 m near the stern, the coil round it and the stub run back to the rail.
    held = Vector((3.5, 0.5, -9.5))
    rail = Vector((5.2, 1.4, -14.3))
    d = rail - held
    yaw = math.degrees(math.atan2(-d.x, -d.z))
    fnew, froots = OR.import_glb(FIGHTERS / "panda.glb")
    OR.place(froots, held, yaw + 180)
    wnew, wroots, wacts = load(BOSS / "grab_wrap.glb")
    freeze(wnew, wacts, "Squeeze", 0.4)
    OR.place(wroots, held, yaw)
    exit_ = K.B2G @ glb_rest(BOSS / "grab_wrap.glb")["stub"] @ K.G2B
    ex = held + Matrix.Rotation(math.radians(yaw), 3, "Y") @ exit_.to_translation()
    stretch_stub(wnew, (Vector((rail.x, ex.y, rail.z)) - ex).length)
    # The putter in a spare spot by the octopus's side, head down at the deck.
    pnew, proots, pacts = load(BOSS / "putter.glb")
    freeze(pnew, pacts, "Putt", 0.4)
    OR.place(proots, (-2.2, 3.1, -9.0), 200)
    cam = K.render_setup((1280, 720))
    look = Vector((0, 0, -3.0))
    K.shoot_at(cam, f"{out}/match.png", look + Vector((0, 17, 13)) * 1.5, look, 50)
    K.shoot_at(cam, f"{out}/zoom_stern.png", look + Vector((0, 17, 13)) * 1.5, Vector((0, 1.0, -10.5)), 18)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    only = {"turn", "clips", "hold", "match"}
    if "--only" in argv:
        i = argv.index("--only")
        only = set(argv[i + 1].split(","))
        argv = argv[:i] + argv[i + 2:]
    out = argv[0]
    if only & {"turn", "clips", "hold"}:
        wrap_renders(os.path.join(out, "grab_wrap"), only)
        putter_renders(os.path.join(out, "putter"), only)
    if "match" in only:
        match_renders(os.path.join(out, "match"))


main()
