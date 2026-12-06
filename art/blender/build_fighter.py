"""Builds a Fighter's Blender model and exports it for the game.

    blender -b --python art/blender/build_fighter.py -- <animal> [--variants a,b] [--render <dir>]

For each variant of art/blender/fighters/<animal>.py it saves the source
art/blender/<animal>_<variant>.blend and exports
assets/fighters/<animal>[_<variant>].glb (the first variant has no suffix) with
its .rig.json (face anchors, wiggles, fur materials, head top), then the Club as
assets/fighters/<animal>_club.glb. --render also writes EEVEE review renders
(turntable, face close-up) of each variant into <dir>.
The game loads them with --model-variant <animal>:blender[_<variant>].
"""

import importlib
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "fighters"))

import bpy  # noqa: E402
import tiger_kit as K  # noqa: E402


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"animal": a[0] if a else "panda"}
    i = 1
    while i < len(a):
        if a[i].startswith("--"):
            out[a[i][2:]] = a[i + 1] if i + 1 < len(a) and not a[i + 1].startswith("--") else True
            i += 2 if out[a[i][2:]] is not True else 1
        else:
            i += 1
    return out


def _show(root, on):
    for o in [root] + list(root.children_recursive):
        o.hide_render = not on


def render_turntable(spec, variant, outdir, root, club_root, rig):
    for ob in K.face_preview(rig):  # a stand-in face, moving with the body
        K.hang(ob, root)
    cam = K.render_setup()
    sc = bpy.context.scene
    h = rig["h"]
    A = spec.ANIMAL
    out = lambda name: os.path.join(outdir, f"blender_{A}_{variant}_{name}.png")
    _show(club_root, False)
    target = (0, h * 0.5, 0)
    for name, yaw, pitch, dist in (("front", 0, 8, 7.0), ("34", 40, 15, 7.0), ("side", 90, 8, 7.0),
                                   ("back", 180, 12, 7.0), ("top", 0, 62, 8.5)):
        K.shoot(cam, out(name), target, yaw, pitch, dist)
    sc.render.resolution_x, sc.render.resolution_y = 900, 800
    c = rig["face"]["c"]
    K.shoot(cam, out("face"), (c[0], c[1] - 0.1, c[2]), 12, 6, 3.2, lens=70)
    K.shoot(cam, out("face34"), (c[0], c[1] - 0.1, c[2]), 38, 10, 3.2, lens=70)
    # Key poses, posed with the game's own numbers (fighter script's poses()).
    if hasattr(spec, "poses"):
        sc.render.resolution_x, sc.render.resolution_y = 800, 800
        for name, _label, p in spec.poses():
            K.reset_pose(root, club_root)
            bx = K.body_xf(*p["body"])
            K.place_g(root, bx)
            fl, ol, fr, or_ = p["arms"]
            K.arms(root, fl, ol, fr, or_)
            if p["club"] is not None:
                tilt, yaw, height, roll, shift = p["club"]
                _show(club_root, True)
                K.place_g(club_root, K.club_xf(h * 0.45, tilt, yaw, height, roll, shift, bx))
            else:
                _show(club_root, False)
            K.shoot(cam, out("pose_" + name), (0, h * 0.45, 0), 35, 16, 6.6, lens=50)
        K.reset_pose(root, club_root)
    # From the match camera (client.gd CAMERA_POS / CAMERA_LOOK, 50 degree fov) on a dojo-coloured
    # floor of the Arena's radius, holding the club at rest, standing on a spawn point; and closer.
    _show(club_root, True)
    bx = K.Matrix.Translation(K.Vector((0, 0, 0.6))) @ K.euler_g(0, math.pi * 0.95, 0)  # facing the camera
    K.place_g(root, bx)
    K.place_g(club_root, K.club_xf(h * 0.45, -0.35, math.radians(-50), body=bx))
    floor = K.arena_floor(9.0)
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    K.shoot_at(cam, out("match"), (0, 17, 13), (0, 0, 0.5), 50)
    K.shoot_at(cam, out("match_close"), (0, 9.5, 7.5), (0, 0.6, 0.8), 32)
    bpy.data.objects.remove(floor)
    K.reset_pose(root, club_root)
    # The Club alone, side on and from above.
    _show(root, False)
    K.place_g(club_root, K.Matrix())
    reach = rig["club"]["reach"]
    sc.render.resolution_x, sc.render.resolution_y = 1400, 500
    K.shoot(cam, os.path.join(outdir, f"blender_{A}_club.png"), (0, 0, -reach * 0.5 + 0.03), 70, 30, 6.0,
            ortho=reach * 1.12)
    _show(root, True)


def main():
    a = args()
    animal = a["animal"]
    spec = importlib.import_module(animal)
    variants = a.get("variants", ",".join(spec.VARIANTS)).split(",")
    out_dir = os.path.join(REPO, "assets", "fighters")
    for i, variant in enumerate(variants):
        K.reset()
        K.clear_mats()
        root, rig = spec.build(variant)
        club_root, club = spec.build_club()
        total, per = K.count_tris(root)
        ctotal, _ = K.count_tris(club_root)
        rig["tris"] = total
        rig["club_tris"] = ctotal
        rig["club"] = club
        suffix = "" if spec.VARIANTS.index(variant) == 0 else f"_{variant}"
        K.export_glb(root, os.path.join(out_dir, f"{animal}{suffix}.glb"))
        K.write_json(os.path.join(out_dir, f"{animal}{suffix}.rig.json"), rig)
        if spec.VARIANTS.index(variant) == 0:
            K.export_glb(club_root, os.path.join(out_dir, f"{animal}_club.glb"))
        print(f"[build] {animal}/{variant}: body {total} tris in {len(per)} meshes, club {ctotal} tris")
        for k in sorted(per):
            print(f"[build]   {k}: {per[k]}")
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, f"{animal}_{variant}.blend"), compress=True)
        if "render" in a:
            os.makedirs(a["render"], exist_ok=True)
            render_turntable(spec, variant, a["render"], root, club_root, rig)


main()
