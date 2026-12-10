"""Princess Sparkle's review renders and her prance cycle, headless.

    blender -b art/blender/unicorn_diva.blend --python art/blender/unicorn_review.py -- <render dir>

Run after build_fighter.py -- unicorn (which saves the .blend and exports the .glb). It:
* keys the "prance" walk cycle (fighters/unicorn.py prance_frame) on the pivots the game
  moves, saves it in the .blend (the static pose stays the rest pose: the action is kept
  on a fake user and unassigned) and exports it as art/blender/unicorn_prance.glb, an
  animated preview for the animation follow-up (not read by the game);
* renders the turntable, face and horn close-ups, the key poses, the prance as two
  filmstrips, the match camera beside Tig-Hu and Captain Salmon (their .glb), and the
  horn-as-Club contract diagram, into <render dir> as unicorn_<shot>.png.
"""

import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "fighters"))

import bpy  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import tiger_kit as K  # noqa: E402
import unicorn as U  # noqa: E402

OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
RIG = json.load(open(os.path.join(REPO, "assets", "fighters", "unicorn.rig.json")))
H = RIG["h"]
for mt in bpy.data.materials:
    K._mats[mt.name] = mt

body = bpy.data.objects["Body"]
club = bpy.data.objects["Club"]
PIVOTS = ["leg_l", "leg_r", "arm_l", "arm_r", "wiggle_tail", "wiggle_mane", "horn"]


def out(name):
    return os.path.join(OUT, f"unicorn_{name}.png")


def pose(p):
    """Poses the body the way FighterAnim does: body transform, arms, legs (rot, dpos), wiggles."""
    K.reset_pose(body, club)
    K.place_g(body, K.body_xf(*p["body"]))
    if "arms" in p:
        K.arms(body, *p["arms"])
    for name, v in p.get("legs", {}).items():
        rot, d = (v, (0, 0, 0)) if not isinstance(v[0], tuple) else v
        K.turn_pivot(bpy.data.objects[name], rot, d)
    for name, rot in p.get("wiggles", {}).items():
        K.turn_pivot(bpy.data.objects[name], rot)


# --- The prance action ----------------------------------------------------------------

def key_prance(frames=24):
    sc = bpy.context.scene
    sc.render.fps = 24
    sc.frame_start, sc.frame_end = 0, frames
    obs = [body] + [bpy.data.objects[n] for n in PIVOTS if n in bpy.data.objects]
    for f in range(frames + 1):
        pose(U.prance_frame((f % frames) / frames))
        for ob in obs:
            ob.keyframe_insert("location", frame=f)
            ob.keyframe_insert("rotation_euler", frame=f)
            ob.keyframe_insert("scale", frame=f)
    acts = []
    for ob in obs:
        ad = ob.animation_data
        if ad and ad.action:
            ad.action.use_fake_user = True
            ad.action.name = f"prance_{ob.name}"
            acts.append((ob, ad.action, getattr(ad, "action_slot", None)))
    return acts


def detach(acts):
    for ob, _a, _s in acts:
        ob.animation_data.action = None
    K.reset_pose(body, club)


def attach(acts):
    for ob, a, slot in acts:
        ob.animation_data.action = a
        if slot is not None:
            ob.animation_data.action_slot = slot


acts = key_prance()
# An animated preview .glb for the animators (art/ is ignored by Godot).
bpy.context.scene.frame_set(0)
K.select_tree(body)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "unicorn_prance.glb"), export_format="GLB",
                          use_selection=True, export_yup=True, export_animations=True,
                          export_animation_mode="SCENE", export_vertex_color="ACTIVE", export_texcoords=False,
                          export_cameras=False, export_lights=False)
detach(acts)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "unicorn_diva.blend"), compress=True)

# --- Renders --------------------------------------------------------------------------

for ob in K.face_preview(RIG):
    K.hang(ob, body)
cam = K.render_setup()
sc = bpy.context.scene


def show(ob, on):
    for o in [ob] + list(ob.children_recursive):
        o.hide_render = not on


def res(w, h):
    sc.render.resolution_x, sc.render.resolution_y = w, h


target = (0, H * 0.55, 0)
res(900, 1000)
for name, yaw, pitch, dist in (("front", 0, 8, 6.0), ("34", 40, 15, 6.0), ("side", 90, 8, 6.0),
                               ("back", 180, 12, 6.0), ("top", 0, 62, 7.0)):
    K.shoot(cam, out(name), target, yaw, pitch, dist)
res(900, 800)
c = RIG["face"]["c"]
K.shoot(cam, out("face"), (c[0], c[1] - 0.05, c[2]), 10, 6, 3.6, lens=70)
K.shoot(cam, out("face34"), (c[0], c[1] - 0.05, c[2]), 38, 10, 3.6, lens=70)
K.shoot(cam, out("face_side"), (c[0], c[1] + 0.1, c[2] - 0.1), 90, 5, 4.4, lens=60)
K.shoot(cam, out("face_top"), (c[0], c[1] + 0.2, c[2]), 0, 70, 3.8, lens=60)

res(800, 800)
for name, label, p in U.review_poses():
    pose(p)
    K.shoot(cam, out("pose_" + name), (0, 1.15, -0.1), 50, 12, 6.4, lens=50)
K.reset_pose(body, club)

# The prance: eight frames from the side and from the front three-quarter.
res(640, 560)
for k in range(8):
    pose(U.prance_frame(k / 8))
    K.shoot(cam, out(f"prance_side_{k}"), (0, 1.15, -0.1), -90, 4, 6.4, lens=50)
    K.shoot(cam, out(f"prance_34_{k}"), (0, 1.15, -0.1), 40, 14, 6.6, lens=50)
K.reset_pose(body, club)

# The match camera at real size, Tig-Hu and Captain Salmon either side for scale.
others = []
for animal, at, yaw in (("tiger", (-2.6, 0, 0.4), math.pi * 0.88), ("bear", (2.6, 0, 0.9), math.pi * 1.12)):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, "assets", "fighters", f"{animal}.glb"))
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    for r in roots:
        r.matrix_world = K.G2B @ Matrix.Translation(Vector(at)) @ K.euler_g(0, yaw, 0) @ K.B2G @ r.matrix_world
    others += new
K.place_g(body, Matrix.Translation(Vector((0, 0, 0.6))) @ K.euler_g(0, math.pi * 0.95, 0))
floor = K.arena_floor(9.0)
res(1280, 720)
K.shoot_at(cam, out("match"), (0, 17, 13), (0, 0, 0.5), 50)
K.shoot_at(cam, out("match_close"), (0, 9.5, 7.5), (0, 0.6, 0.8), 32)
# The prance from the match camera, mid-step.
pose(U.prance_frame(0.25))
K.place_g(body, Matrix.Translation(Vector((0, 0, 0.6))) @ K.euler_g(0, math.pi * 0.95, 0) @ K.body_xf(*U.prance_frame(0.25)["body"]))
K.shoot_at(cam, out("match_prance"), (0, 9.5, 7.5), (0, 0.6, 0.8), 32)
K.reset_pose(body, club)
# Side by side with Tig-Hu (a Medium too) for scale, her Medium footprint (radius 0.55)
# drawn on the floor under each.
bpy.data.objects.remove(floor)
floor = K.arena_floor(9.0)
rings = []
for x in (0.0, -1.6):
    bm = bmesh.new()
    pts = [Vector((x + 0.55 * math.cos(2 * math.pi * k / 40), 0.012, 0.55 * math.sin(2 * math.pi * k / 40))) for k in range(40)]
    for k in range(40):
        K.tube(bm, pts[k], pts[(k + 1) % 40], 0.012, 0.012, 4)
    ob = K.obj_from_bm(f"GUIDE-ring{x}", bm, K.mat("_ring", "2b2420", 0.9))
    col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    rings.append(ob)
tiger_roots = [o for o in others if o.parent is None][:1]
for r in tiger_roots:
    r.matrix_world = K.G2B @ Matrix.Translation(Vector((-1.6, 0, 0))) @ K.B2G
K.place_g(body, Matrix())
for o in others:
    if o.parent is None and o not in tiger_roots:
        o.hide_render = True
        for ch in o.children_recursive:
            ch.hide_render = True
res(1400, 800)
K.shoot(cam, out("scale_34"), (-0.8, 1.1, 0), 30, 14, 7.5, lens=50)
K.shoot(cam, out("scale_front"), (-0.8, 1.1, 0), 8, 6, 7.5, lens=50)
K.shoot(cam, out("scale_top"), (-0.8, 0, 0), 0, 89, 7.5, ortho=4.0)
for o in rings:
    bpy.data.objects.remove(o)
for o in others:
    bpy.data.objects.remove(o)
bpy.data.objects.remove(floor)

# The horn-as-Club contract: the game's (empty) Club along -Z at its grip height, drawn
# as a faint red rod with its reach marked, the horn and its tip marker in place.
bm = bmesh.new()
cy = H * 0.45
K.lathe(bm, 0.06, -RIG["club"]["reach"], lambda t: 0.018, sides=8, rings=1, offset=(0, cy, 0))
rod = K.obj_from_bm("GUIDE-club", bm, K.mat("_guide", "e0483c", 0.9))
bm = bmesh.new()
horn = bpy.data.objects["horn"]
hp = Vector(horn["godot_pos"])
tip = hp + Vector(RIG["rig_meta"]["horn"]["tip"])
K.sphere(bm, tip, 0.045)
K.sphere(bm, hp, 0.045)
K.sphere(bm, (0, cy, -RIG["club"]["reach"]), 0.05)
mk = K.obj_from_bm("GUIDE-marks", bm, K.mat("_guide2", "2b7bd8", 0.9))
for o in (rod, mk):
    col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
res(1400, 900)
K.shoot(cam, out("contract_side"), (0, H * 0.6, -0.6), 90, 3, 8.0, ortho=4.4)
K.shoot(cam, out("contract_top"), (0, 0, -0.6), 0, 89, 8.0, ortho=4.4)
print("[unicorn_review] done")
