"""Review renders of the dragon .glb files, the Pearl and the Sea of Clouds' pieces (rendered
from the exported files, so what the game loads is what you see):

    blender -b --python art/blender/bosses/dragon_review.py -- <out_dir> <label>=<glb> [...] [--only turn,face,clips,match,arena,pearl]

The body is laid along a path the way the client will lay it (lay()): seg_i's origin at arc
length (i + 0.5) * SEG_LEN behind the head's origin, its -Z toward the head, the top of its
back on the path. Paths: a flying S-curve, a dive, the crashed bridge (back flush with the
floor at y = 0, from the main floor over the void to a drifting cloud) and a curl.
Per glb, into <out_dir>/<label>/. Compose with dragon_sheets.py.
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

# DRAGON_REVIEW_ASSETS=<dir> renders another build's Pearl and arena (<dir>/dragon_pearl.glb,
# <dir>/cloud_sea/*.glb) instead of the ones in assets/: for "before" shots.
_ALT = os.environ.get("DRAGON_REVIEW_ASSETS")
ARENA = Path(_ALT) / "cloud_sea" if _ALT else ROOT / "assets" / "arenas" / "cloud_sea"
PEARL = Path(_ALT) / "dragon_pearl.glb" if _ALT else ROOT / "assets" / "bosses" / "dragon_pearl.glb"
SEG_LEN, NSEG = 1.0, 16
CLIP_FRAMES = {"Idle": 48, "Laugh": 36, "DiveWindup": 24, "Dive": 16, "Crash": 24, "Stunned": 48,
               "Liftoff": 24, "Sulk": 48, "Bolt": 20, "Rage": 36, "Defeated": 48}
FIGHTERS = [("tiger", (-3.5, 0, 4.0), 160), ("panda", (3.0, 0, 2.0), 200), ("rabbit", (-6.5, 0, -4.5), 120)]
# Where the drifting clouds sit in the review (the sim drives them in the game).
DRIFTS = [("drift_0", (0.0, 0, -27.0)), ("drift_1", (24.0, 0, -6.0)), ("drift_2", (-21.0, 0, 11.0))]


def colour_as_col(objs):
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


def place(roots, pos, yaw_deg, scale=1.0):
    m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Y") @ Matrix.Scale(scale, 4)
    for r in roots:
        r.matrix_world = K.G2B @ m @ K.B2G @ r.matrix_world


def actions_for(name):
    return [a for a in bpy.data.actions if a.name == name or a.name.startswith(name + "_") or a.name.startswith(name + ".")]


def set_clip(rigs, name, u):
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
        bpy.context.scene.frame_set(int(round(CLIP_FRAMES.get(name, 24) * u)))
    bpy.context.view_layer.update()


# --- Laying the body along a path ---------------------------------------------------------

def catmull(points, steps=12):
    pts = [Vector(p) for p in points]
    out = []
    for i, a in enumerate(pts[:-1]):
        p, b, q = pts[max(0, i - 1)], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(steps):
            t = s / steps
            out.append((2*a + (-p+b)*t + (2*p-5*a+4*b-q)*t*t + (-p+3*a-3*b+q)*t*t*t) * 0.5)
    out.append(pts[-1])
    return out


class Path3:
    """A polyline from the head backward, sampled by arc length."""

    def __init__(self, points, extend=True):
        self.p = catmull(points)
        if extend:      # carry on straight past the last point so the tail always has a path
            d = (self.p[-1] - self.p[-2]).normalized()
            for k in range(1, 30):
                self.p.append(self.p[-1] + d)
        self.s = [0.0]
        for a, b in zip(self.p, self.p[1:]):
            self.s.append(self.s[-1] + (b - a).length)

    def at(self, s):
        for i in range(len(self.s) - 1):
            if self.s[i + 1] >= s:
                u = (s - self.s[i]) / max(1e-6, self.s[i + 1] - self.s[i])
                return self.p[i].lerp(self.p[i + 1], u)
        return self.p[-1]

    def frame(self, s, roll=0.0):
        p = self.at(s)
        back = (self.at(s + 0.25) - self.at(max(0.0, s - 0.25))).normalized()     # local +Z
        x = Vector((0, 1, 0)).cross(back)
        if x.length < 1e-4:
            x = Vector((1, 0, 0))
        x.normalize()
        y = back.cross(x)
        m = Matrix((x, y, back)).transposed().to_4x4() @ Matrix.Rotation(math.radians(roll), 4, "Z")
        m.translation = p
        return m


def lay(by, path, roll=0.0):
    """Places the head and every segment on the path (Godot space)."""
    bpy.context.view_layer.update()
    for name, s in [("head", 0.0)] + [(f"seg_{i:02d}", (i + .5) * SEG_LEN) for i in range(NSEG)]:
        ob = by[name]
        ob.matrix_world = K.G2B @ path.frame(s, roll) @ K.B2G
        bpy.context.view_layer.update()


def fly_path(at=(0, 5, 0), yaw=0.0, amp=2.2, waves=1.0, rise=1.0):
    """Head at `at` looking along yaw (0: -Z), the body trailing back in an S, with a vertical swell."""
    pts = []
    for k in range(10):
        z = k * 2.2
        x = amp * math.sin(k / 9 * math.pi * 2 * waves) * min(1, k / 2)
        y = rise * math.sin(k / 9 * math.pi * 1.5) * min(1, k / 2)
        pts.append(Vector((x, y, z)))
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.radians(yaw), 4, "Y")
    return Path3([m @ p for p in pts])


def to_path(points):
    return Path3([Vector(p) for p in points])


def curl_path(centre=(0, 0.6, 0), r0=3.4):
    pts = []
    for k in range(26):
        a = k * 0.55
        r = r0 - 0.07*k
        pts.append(Vector((centre[0] + r*math.cos(a), centre[1] - 0.012*k, centre[2] + r*math.sin(a))))
    return Path3(list(reversed(pts)), extend=False)


# --- Scenery --------------------------------------------------------------------------------

def sky(objs):
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=160)
    bm.transform(K.B2G)
    ob = K.obj_from_bm("SKY", bm, K.mat("_sky", "a9bfd6", .9), smooth=False)
    ob.location = K.to_b(Vector((0, -14, 0)))
    objs.append(ob)


def arena(with_drifts=True):
    objs = []
    sky(objs)
    path = ARENA / "floor.glb"
    if path.exists():
        new, roots = import_glb(path)
        objs += new
    else:
        f = K.arena_floor(16.0)
        f.data.materials[0] = K.mat("_cloud", "f1ece0", .9)
        objs.append(f)
    if with_drifts:
        for name, pos in DRIFTS:
            p = ARENA / f"{name}.glb"
            if p.exists():
                new, roots = import_glb(p)
                place(roots, pos, 0)
                objs += new
    for o in objs:
        if o.type == "MESH":
            o.visible_shadow = False
        if o.type == "MESH" and "Col" not in o.data.color_attributes:
            col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
            for d in col.data:
                d.color = (1, 1, 1, 1)
    return objs


def fighters():
    objs = []
    for animal, pos, yaw in FIGHTERS:
        fnew, froots = import_glb(ROOT / "assets" / "fighters" / f"{animal}.glb")
        place(froots, pos, yaw)
        objs += fnew
    return objs


def pearl_at(pos, glitch=False, held=False):
    if not PEARL.exists():
        return []
    new, roots = import_glb(PEARL)
    place(roots, pos, 0)
    for o in new:
        if o.name.startswith("glitch"):
            o.hide_render = not glitch
        if held and o.name.startswith("ground_glow"):      # the seal lies on the floor only
            o.hide_render = True
        if glitch and o.name.startswith("pearl_body"):
            o.hide_render = True
    return new


def pearl_in_claw(by, glitch=False):
    e = by.get("claw_pearl")
    if e is None:
        return []
    m = K.B2G @ e.matrix_world
    return pearl_at(tuple(m.to_translation()), glitch, held=True)


def remove(objs):
    for o in objs:
        try:
            bpy.data.objects.remove(o)
        except ReferenceError:
            pass


# --- Shots ------------------------------------------------------------------------------------

def render(label, glb, out, only):
    os.makedirs(out, exist_ok=True)
    K.reset()
    K.clear_mats()
    new, roots = import_glb(glb)
    rigs = [o for o in new if o.type == "ARMATURE"]
    by = {o.name: o for o in new}
    set_clip(rigs, None, 0)
    cam = K.render_setup((640, 640))
    sc = bpy.context.scene
    for light in bpy.data.lights:          # the kit's studio light clips pale cloud to white
        light.energy *= 0.72
    sc.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7

    if "turn" in only or "face" in only:
        lay(by, fly_path(at=(0, 0, 0), amp=2.0, rise=0.8))
        set_clip(rigs, "Idle", 0.0)
        extra = pearl_in_claw(by)
        if "turn" in only:
            tg = (0, 0.3, 4.5)
            for name, yaw, pitch in (("front", 0, 8), ("q34", 35, 20), ("side", 90, 8), ("back", 180, 18), ("top", 0, 89)):
                K.shoot(cam, f"{out}/turn_{name}.png", tg, yaw, pitch, 30, lens=50)
            sc.render.resolution_x, sc.render.resolution_y = 640, 640
            K.shoot(cam, f"{out}/head_q34.png", (0, 0.1, -1.2), 40, 22, 9.5, lens=50)
            K.shoot(cam, f"{out}/head_top.png", (0, 0, -0.5), 0, 89, 10, lens=50)
            K.shoot(cam, f"{out}/head_side.png", (0, 0.1, -1.0), 90, 6, 9.5, lens=50)
            # Seams: the body on a tight arc (radius 3.6 m, about 16 degrees a segment), close up.
            remove(extra)
            extra = []
            arc = [Vector((3.6 - 3.6*math.cos(k*0.3), 0.5*math.sin(k*0.45), 3.6*math.sin(k*0.3))) for k in range(16)]
            lay(by, Path3(arc))
            K.shoot(cam, f"{out}/seam_top.png", (2.6, 0, 3.4), 0, 80, 13, lens=50)
            K.shoot(cam, f"{out}/seam_out.png", (2.6, -0.3, 3.4), -60, 12, 11, lens=50)
            K.shoot(cam, f"{out}/seam_in.png", (2.6, -0.3, 3.4), 120, 25, 11, lens=50)
            lay(by, fly_path(at=(0, 0, 0), amp=2.0, rise=0.8))
        remove(extra)
        if "face" in only:
            fc = (0, 0.0, -1.8)
            for clip, u, tag in ((None, 0, "rest"), ("Idle", .87, "blink"), ("Laugh", .5, "laugh"), ("Sulk", .6, "sulk"),
                                 ("DiveWindup", .8, "windup"), ("Crash", .1, "crash"), ("Stunned", .25, "stunned"),
                                 ("Rage", .6, "rage"), ("Bolt", .45, "bolt"), ("Defeated", 1.0, "defeated")):
                set_clip(rigs, clip, u)
                K.shoot(cam, f"{out}/face_{tag}.png", fc, 28, 16, 7.5, lens=50)
            set_clip(rigs, None, 0)
            K.shoot(cam, f"{out}/face_front.png", fc, 0, 8, 7.0, lens=50)

    if "clips" in only:
        lay(by, fly_path(at=(0, 0, 0), amp=2.0, rise=0.8))
        for clip in CLIP_FRAMES:
            for i, u in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
                set_clip(rigs, clip, u)
                extra = pearl_in_claw(by) if clip in ("Idle", "Bolt", "DiveWindup", "Rage") else []
                K.shoot(cam, f"{out}/clip_{clip}_{i}.png", (0, -0.3, 0.2), 40, 24, 13, lens=50)
                remove(extra)
        set_clip(rigs, None, 0)

    if "match" in only or "arena" in only or "bridge" in only:
        scenery = arena()
        fobs = fighters()
        sc.render.resolution_x, sc.render.resolution_y = 1280, 720
        cam_pos = Vector((0, 17, 13)) * 1.6
        look = Vector((0, 0, -2.0))
        shots = []
        if "match" in only:
            # Flying high over the far side, the Pearl in her claw.
            shots.append(("fly", fly_path(at=(-5, 6.5, -6), yaw=-70, amp=2.5, rise=1.2), "Idle", .25, "claw", None))
            # Coiled up for the dive at a Pearl on the floor, then the dive itself.
            shots.append(("windup", to_path([(4, 6, -2), (6, 8, 2), (9, 8.5, 6), (13, 7.5, 9), (16, 6.5, 13), (19, 6, 16)]),
                          "DiveWindup", .8, (0, 0.65, 3), None))
            shots.append(("dive", to_path([(1.0, 2.0, 1.5), (3, 4.5, -1), (6, 7, -4), (9, 8.5, -7), (13, 9, -9), (17, 9, -11)]),
                          "Dive", .5, (0, 0.65, 3), None))
            # Laughing with the Pearl, Sulking, Bolt.
            shots.append(("laugh", fly_path(at=(2, 5.5, -5), yaw=200, amp=2.2, rise=1.0), "Laugh", .5, "claw", None))
            shots.append(("bolt", fly_path(at=(-2, 6, -7), yaw=0, amp=2.0, rise=1.0), "Bolt", .45, "claw", None))
            shots.append(("defeated", curl_path((2, 0.6, -6)), "Defeated", 1.0, None, None))
        if "bridge" in only or "match" in only:
            # Crashed: from the main floor, over the void, head on drift_0 (0, 0, -27).
            br = to_path([(0, 0, -24.5), (0, 0, -20), (0.3, 0, -15), (0.2, 0, -10), (-0.2, 0, -6)])
            shots.append(("bridge", br, "Stunned", .25, (-6.0, 0.65, -13.0), "bridge"))
        for tag, path, clip, u, pearl, special in shots:
            lay(by, path)
            set_clip(rigs, clip, u)
            extra = []
            if pearl == "claw":
                extra = pearl_in_claw(by)
            elif pearl is not None:
                extra = pearl_at(pearl)
            if special == "bridge":
                lk = Vector((0, 0, -13))
                K.shoot_at(cam, f"{out}/match_bridge.png", lk + cam_pos*1.15, lk, 50)
                K.shoot_at(cam, f"{out}/match_bridge_near.png", Vector((5, 9, -5)), Vector((0, 0, -16)), 50)
                K.shoot(cam, f"{out}/bridge_top.png", (0, 0, -15), 180, 89.5, 30, lens=50)
                K.shoot(cam, f"{out}/bridge_side.png", (0, -0.6, -16), 90, 10, 22, lens=50)
                K.shoot(cam, f"{out}/bridge_head.png", (0, 0.5, -26.5), 160, 35, 11, lens=50)
            else:
                K.shoot_at(cam, f"{out}/match_{tag}.png", look + cam_pos, look, 50)
                if tag == "windup":      # the same boss camera, zoomed in on the Pearl lying on the floor
                    K.shoot_at(cam, f"{out}/pearl_floor.png", look + cam_pos, Vector((0, 0.3, 2.6)), 13)
            remove(extra)
        if "arena" in only:
            # Out of the way, for the arena on its own.
            lay(by, fly_path(at=(0, 200, 0)))
            remove(fobs)
            sc.render.resolution_x, sc.render.resolution_y = 1280, 1280
            K.shoot(cam, f"{out}/arena_top.png", (0, 0, -4), 180, 89.5, 75, lens=50)
            sc.render.resolution_x, sc.render.resolution_y = 1280, 720
            K.shoot(cam, f"{out}/arena_q34.png", (0, -1, -4), 150, 24, 62, lens=50)
            K.shoot(cam, f"{out}/arena_edge.png", (0, -0.5, -15), 20, 14, 18, lens=50)
            K.shoot_at(cam, f"{out}/arena_match.png", look + cam_pos, look, 50)
            K.shoot_at(cam, f"{out}/arena_drift.png", look + cam_pos, Vector((24, -0.5, -5.2)), 13)
            # The Crumbling rim: the outer ring gone (2/3 health), then both (1/3).
            for step, ring in ((1, "rim_2_"), (2, "rim_1_")):
                for o in scenery:
                    if o.name.startswith(ring):
                        o.hide_render = True
                K.shoot_at(cam, f"{out}/arena_crumble{step}.png", look + cam_pos, look, 50)
        remove(scenery)

    if "pearl" in only:
        lay(by, fly_path(at=(0, 200, 0)))
        sc.render.resolution_x, sc.render.resolution_y = 640, 640
        p = pearl_at((0, 0, 0))
        K.shoot(cam, f"{out}/pearl.png", (0, 0.1, 0), 20, 18, 4.2, lens=50)
        K.shoot(cam, f"{out}/pearl_top.png", (0, 0.1, 0), 0, 85, 4.2, lens=50)
        remove(p)
        p = pearl_at((0, 0, 0), glitch=True)
        K.shoot(cam, f"{out}/pearl_glitch.png", (0, 0.1, 0), 20, 18, 4.2, lens=50)
        remove(p)
        lay(by, fly_path(at=(0, 0, 0), amp=2.0, rise=0.8))
        set_clip(rigs, "Idle", 0.0)
        p = pearl_in_claw(by)
        c = K.B2G @ by["claw_pearl"].matrix_world.to_translation()
        K.shoot(cam, f"{out}/pearl_claw.png", tuple(c), 50, 20, 6.0, lens=50)
        remove(p)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    only = {"turn", "match", "clips", "face", "arena", "pearl", "bridge"}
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
