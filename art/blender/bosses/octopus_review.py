"""Review renders of the octopus .glb files and the Drifting Junk's pieces (rendered from
the exported files, so what the game loads is what you see):

    blender -b --python art/blender/bosses/octopus_review.py -- <out_dir> <label>=<glb> [...] [--only turn,match,clips,face,arena]

Per glb, into <out_dir>/<label>/: a turntable (front, 3/4, side, back, top) of the body
at the stern rail, the whole boss on the deck from above, face close-ups, clip strips
(five frames of every clip, one tentacle in close), and the match camera at real
distance (the boss camera: 1.5 x CAMERA_POS (0, 17, 13) looking at the deck, fov 50)
with three Fighters on the deck for scale. Arena pieces from assets/arenas/junk_deck/
(deck, mast, club Prop) are loaded when present. Compose with octopus_sheets.py.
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

ASSETS = Path(os.environ.get("OCTOPUS_ASSETS", ROOT / "assets"))     # a trial build, or the "before" copies
ARENA = ASSETS / "arenas" / "junk_deck"
DECK_R = 15.0
# The octopus sits at the far (stern) rail, facing the camera (+Z): its root at (0, 0, -15) turned 180.
BOSS_AT = (0.0, 0.0, -DECK_R)
FIGHTERS = [("tiger", (-3.2, 0, 3.0), 160), ("panda", (2.6, 0, 1.2), 200), ("rabbit", (6.5, 0, -6.5), 230)]
CLIP_FRAMES = {"Idle": 48, "PracticeSwing": 36, "Swing": 22, "Clash": 24, "Heave": 36, "Ink": 24,
               "Regrip": 30, "Stunned": 36, "Rage": 36, "Defeated": 48, "Sink": 18, "Slither": 24, "Rise": 22}
TRAVEL = ("Sink", "Slither", "Rise")
SEA_Y = -1.4     # the game's sea level (junk_deck.gd SEA_Y)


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
    for m in bpy.data.materials:      # one flat studio look for every file, whatever its roughness
        bsdf = m.node_tree.nodes.get("Principled BSDF") if m.use_nodes else None
        if bsdf is not None:
            bsdf.inputs["Roughness"].default_value = 0.85
            if "Specular IOR Level" in bsdf.inputs:
                bsdf.inputs["Specular IOR Level"].default_value = 0.2
    roots = [o for o in new if o.parent is None]
    return new, roots


def _unused_set_clip(arm, name, u):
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



def actions_for(name):
    return [a for a in bpy.data.actions if a.name == name or a.name.startswith(name + "_") or a.name.startswith(name + ".")]


def set_clip(rigs, name, u):
    """Puts every imported armature on the clip (the importer makes one action per object per clip)."""
    for arm in rigs:
        ad = arm.animation_data or arm.animation_data_create()
        for tr in list(ad.nla_tracks):
            ad.nla_tracks.remove(tr)
        if name is None:
            ad.action = None
            for b in arm.pose.bones:
                b.matrix_basis.identity()
            continue
        acts = actions_for(name)
        chosen = None
        for act in acts:
            for sl in getattr(act, "slots", []):
                if sl.identifier == "OB" + arm.name:
                    chosen = (act, sl)
        if chosen is None:
            for act in acts:
                if arm.name in act.name:
                    chosen = (act, act.slots[0] if len(getattr(act, "slots", [])) else None)
        if chosen is None:
            continue
        ad.action = chosen[0]
        if chosen[1] is not None:
            try:
                ad.action_slot = chosen[1]
            except Exception:
                pass
    if name is not None:
        a, b = 0, CLIP_FRAMES.get(name, 24)
        bpy.context.scene.frame_set(int(round(a + (b - a) * u)))
    bpy.context.view_layer.update()


def sea_and_mock_deck(with_arena):
    objs = []
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=80)
    bm.transform(K.B2G)
    ob = K.obj_from_bm("SEA", bm, K.mat("_sea", "5f8f96", .6), smooth=False)
    ob.location = K.to_b(Vector((0, -2.3, 0)))
    objs.append(ob)
    if with_arena:
        for piece, pos in (("deck", (0, 0, 0)), ("mast", (0, 0, 0)), ("club_prop", (-5.0, 0, 6.0))):
            path = ARENA / f"{piece}.glb"
            if path.exists():
                new, roots = import_glb(path)
                place(roots, pos, 35 if piece == "club_prop" else 0)
                objs += new
            elif piece == "deck":
                objs.append(K.arena_floor(DECK_R))
    else:
        objs.append(K.arena_floor(DECK_R))
    for o in objs:
        if o.type == "MESH":
            o.visible_shadow = False     # a big flat deck shadowing itself bands in EEVEE
        if o.type == "MESH" and "Col" not in o.data.color_attributes:
            col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
            for d in col.data:
                d.color = (1, 1, 1, 1)
    return objs


def stern_rail():
    """A stand-in stern rail for the turntable (the deck's real rail when it is loaded)."""
    bm = bmesh.new()
    for i in range(41):
        x = -6 + 12 * i / 40
        z = -(DECK_R - math.sqrt(DECK_R**2 - x*x))
        if i % 4 == 0:
            K.tube(bm, (x, 0, z), (x, 0.9, z), .07, .07)
    pts = [(-6 + 12 * i / 40, 0.9, -(DECK_R - math.sqrt(DECK_R**2 - (-6 + 12*i/40)**2))) for i in range(41)]
    for a, b in zip(pts, pts[1:]):
        K.tube(bm, a, b, .1, .1)
    bm2 = bmesh.new()
    bmesh.ops.create_grid(bm2, x_segments=1, y_segments=1, size=6)
    bm2.transform(Matrix.Translation((0, -3.5, 0)) @ Matrix.Diagonal((1.0, 0.6, 1, 1)))
    rail = K.obj_from_bm("RAIL", bm, K.mat("_rail", "5a3b28", .8))
    deck = K.obj_from_bm("DECKBIT", bm2, K.mat("_deckbit", "b08a5a", .9), smooth=False)
    deck.location = (0, 0, 0)
    for o in (rail, deck):
        col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
    return [rail, deck]


def deck_behind():
    """The real deck (if built) with its stern rail under the octopus at the origin."""
    path = ARENA / "deck.glb"
    if not path.exists():
        return stern_rail()
    new, roots = import_glb(path)
    place(roots, (0, 0, -DECK_R), 180)
    for o in new:
        if o.type == "MESH":
            o.visible_shadow = False
    return new


def label_of(path):
    return Path(path).stem


def render(label, glb, out, only):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots = import_glb(glb)
    rigs = [o for o in new if o.type == "ARMATURE"]
    by = {o.name: o for o in new}
    set_clip(rigs, None, 0)
    cam = K.render_setup((640, 640))
    sea = None
    if "turn" in only or "face" in only:
        # Only the body and its two nearest tentacles at the stern rail, the rest hidden.
        extras = deck_behind()
        hide = [o for o in new if any(o.name.startswith(f"tentacle_{k}") or o.name.startswith(f"club_{k}") for k in (0, 3))]
        for o in hide:
            o.hide_render = True
        for p in hide:
            for c in p.children_recursive:
                c.hide_render = True
        tg = (0, 2.6, -1.5)
        if "turn" in only:
            for name, yaw, pitch in (("front", 0, 10), ("q34", 35, 18), ("side", 90, 6), ("back", 180, 14), ("top", 0, 89)):
                K.shoot(cam, f"{out}/turn_{name}.png", tg, yaw, pitch, 21, lens=50)
        if "face" in only:
            fc = (0.1, 2.3, -0.6)
            K.shoot(cam, f"{out}/face_front.png", fc, 0, 8, 6.5, lens=50)
            K.shoot(cam, f"{out}/face_q34.png", fc, 30, 14, 6.5, lens=50)
            for clip, u, tag in (("Clash", .5, "clash"), ("Rage", .8, "rage"), ("Stunned", .25, "stunned"),
                                 ("PracticeSwing", .85, "tsk"), ("Heave", .25, "heave")):
                set_clip(rigs, clip, u)
                if clip == "Stunned":
                    K.shoot(cam, f"{out}/face_{tag}.png", (0.1, 1.0, -2.6), 15, 30, 8.5, lens=50)
                else:
                    K.shoot(cam, f"{out}/face_{tag}.png", fc, 15, 12, 7.0, lens=50)
            set_clip(rigs, None, 0)
        for o in extras:
            bpy.data.objects.remove(o)
        for o in hide:
            o.hide_render = False
            for c in o.children_recursive:
                c.hide_render = False
    if "clips" in only:
        # One tentacle in close (tentacle_1, from the deck), and the body, for every clip.
        extras = deck_behind()
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=40)
        bm.transform(K.B2G)
        sea_ob = K.obj_from_bm("SEA_CLIPS", bm, K.mat("_sea_c", "5f8f96", .6), smooth=False)
        sea_ob.location = K.to_b(Vector((0, SEA_Y, 0)))
        col = sea_ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        extras.append(sea_ob)
        clip_only = os.environ.get("OCTOPUS_CLIPS")      # e.g. "Sink,Slither,Rise"
        t1 = by.get("tentacle_1")
        m = (K.B2G @ t1.matrix_world).to_translation()
        inward = (Vector((0, 0, -DECK_R)) - m).normalized()
        tg = m + inward*2.0 + Vector((0, 1.8, 0))
        for clip, n in CLIP_FRAMES.items():
            if clip_only and clip not in clip_only.split(","):
                continue
            for i, u in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
                set_clip(rigs, clip, u)
                K.shoot(cam, f"{out}/clip_{clip}_{i}.png", tuple(tg), 40, 34, 12.5, lens=50)
                if clip in TRAVEL:
                    # From outboard, past the stern, low over the sea: the tentacle under the rail.
                    K.shoot(cam, f"{out}/clipbody_{clip}_{i}.png", tuple(m + Vector((0, 0.0, 0))), 200, 14, 13, lens=50)
                else:
                    K.shoot(cam, f"{out}/clipbody_{clip}_{i}.png", (0, 2.6, -1.4), 20, 16, 19, lens=50)
        set_clip(rigs, None, 0)
        for o in extras:
            bpy.data.objects.remove(o)
    if "match" in only or "arena" in only:
        # The whole boss on the deck: placed at the stern rail, facing the camera.
        for r in roots:
            r.matrix_world = Matrix.Identity(4)
        place(roots, BOSS_AT, 180)
        sea = sea_and_mock_deck(True)
        for animal, pos, yaw in FIGHTERS:
            fnew, froots = import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
            place(froots, pos, yaw)
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 1280, 720
        cam_pos = Vector((0, 17, 13)) * 1.5
        look = Vector((0, 0, -3.0))
        if "match" in only:
            for clip, u, tag in ((None, 0, "rest"), ("Idle", .25, "idle"), ("Swing", .5, "swing"),
                                 ("Heave", .25, "heave"), ("Stunned", .25, "stunned")):
                set_clip(rigs, clip, u)
                K.shoot_at(cam, f"{out}/match_{tag}.png", look + cam_pos, look, 50)
            set_clip(rigs, "Idle", .25)
            K.shoot_at(cam, f"{out}/match_near.png", look + Vector((0, 17, 13)) * 1.25, look, 50)
            K.shoot_at(cam, f"{out}/match_zoom.png", look + cam_pos, Vector((0, 1.0, -9.0)), 22)
        if "arena" in only:
            sc.render.resolution_x, sc.render.resolution_y = 1280, 1280
            K.shoot(cam, f"{out}/arena_top.png", (0, 0, 0), 180, 89.5, 48, lens=50)
            sc.render.resolution_x, sc.render.resolution_y = 1280, 720
            K.shoot(cam, f"{out}/arena_q34.png", (0, 1, -2), 150, 26, 44, lens=50)
            K.shoot(cam, f"{out}/arena_bow.png", (0, 1, 0), 0, 18, 40, lens=50)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    only = {"turn", "match", "clips", "face", "arena"}
    if "--only" in argv:
        i = argv.index("--only")
        only = set(argv[i + 1].split(","))
        argv = argv[:i] + argv[i + 2:]
    out = argv[0]
    for pair in argv[1:]:
        label, glb = pair.split("=", 1)
        render(label, glb, os.path.join(out, label), only)


if __name__ == "__main__":
    main()
