"""Lady Lung's shots (docs/boss-pearl-dragon.md), built for the white cloud_sea floor:

    blender -b --python art/blender/bosses/dragon_shots.py
        -> assets/bosses/dragon_bolt.glb, dragon_imp_orb.glb, dragon_cloud_wave.glb

All in Godot space (metres, Y up). Every model is dark and saturated with a dark ink rim
(an inverted hull, so it outlines itself in game too, no shader), with one emissive accent:
at most two materials, so two draw calls each. "paint" is white and takes its colours from
the vertex colour (dragon_shots_import.gd turns that on, as dragon_pearl_import.gd does).

dragon_bolt.glb     PearlBolt   origin = the ball's centre, radius BOLT_R (Rules.DRAGON_BOLT_RADIUS).
    bolt_body       round 3: a hot-magenta pearl (pink crown, plum underside, a white highlight
                    top-front) in a dark plum ink rim; it never rolls, so the highlight stays up
    flame_0         a comet of seven pink-gold flame tongues streaming back from its equator (+Z),
                    gold where they leave the ball, orange, hot pink, magenta tips ("paint"), and a
                    glowing gold collar round the ball (material "bolt_gold", emissive). Point -Z
                    along the flight; the view shortens it along Z. flame_1 and flame_2 are its
                    other flicker frames, hidden at import.
dragon_imp_orb.glb  ImpOrb      origin = centre, radius ORB_R (Rules.DRAGON_IMP_ORB_RADIUS).
    orb_core        round 2: lightning in a ball. A glowing cyan heart (material "orb_glow",
                    emissive) in a dark indigo ink rim ("paint")
    orb_bolts       three chunky zigzag arcs caging it, eight forked sparks crackling out evenly
                    all round and two jagged streaks behind (+Z): material "orb_spark", emissive
                    electric violet. Point -Z along the flight; it rolls about Z (any roll reads).
Back-face culling is on for these two (cull_backs): a double-sided ink hull covers its ball.
NOTE: rerunning this script does not reproduce the committed dragon_cloud_wave.glb byte for byte;
if only the bolt or orb changed, restore the wave (git checkout assets/bosses/dragon_cloud_wave.glb).
dragon_cloud_wave.glb  CloudWave  one WAVE_LEN m segment of a rolling storm-cloud front, X from
                    -WAVE_LEN/2 to +WAVE_LEN/2, front -Z (the way it rolls), base on the floor
                    (y = 0), WAVE_H m tall. Segments tile along X with no seam (lay them WAVE_LEN
                    apart, or use a MultiMesh: one draw call per material for the whole line).
    wave_body       slate-indigo puffs over a near-black storm skirt, ink rim, gold sparks
    wave_crest      the curling jade crest along its top and a jade cloud-scroll (ruyi) spiral
                    on each front puff: material "wave_crest", emissive
"""
import random
import sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import tiger_kit as K
import dragon_kit as D
from dragon_kit import Mesh, sweep

BOLT_R = 0.4
ORB_R = 0.35
WAVE_LEN = 2.0
WAVE_H = 1.0
OUT = ROOT / "assets" / "bosses"

PALETTE = {
    # bolt
    "bolt_pink": ("ff4ab4", .3), "ink_bolt": ("2a0626", .9), "bolt_fire": ("ff5fb0", .6),
    "bolt_gold": ("ffd84a", .4),
    # orb
    "orb_heart": ("9eeaff", .4), "ink_orb": ("140a3c", .9), "orb_glow": ("8fe6ff", .3),
    "orb_spark": ("6a2cff", .35),
    # wave
    "slate": ("3b4170", .8), "storm": ("1d2142", .85), "ink_wave": ("0d0f22", .9), "spark": ("ffc43a", .5),
    "foam": ("6ff0c4", .6), "wave_crest": ("17b58e", .45),
}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})
D.glow("bolt_gold", 1.6)
D.glow("orb_glow", 0.9, "6fdcff")
D.glow("orb_spark", 0.8, "7a3cff")
D.glow("wave_crest", 1.1)
rnd = random.Random(1717)


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)



def inv_sphere(bm, centre, radii, segs=20, rings=12):
    """An inverted-hull ellipsoid: its faces point inward, so only its far side draws (the rim)."""
    tmp = bmesh.new()
    bmesh.ops.create_uvsphere(tmp, u_segments=segs, v_segments=rings, radius=1.0)
    for v in tmp.verts:
        v.co = Vector((centre[0] + v.co.x * radii[0], centre[1] + v.co.y * radii[1], centre[2] + v.co.z * radii[2]))
    bmesh.ops.reverse_faces(tmp, faces=tmp.faces)
    me = bpy.data.meshes.new("_inv")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def ellipsoid(bm, centre, radii, segs=20, rings=12):
    tmp = bmesh.new()
    bmesh.ops.create_uvsphere(tmp, u_segments=segs, v_segments=rings, radius=1.0)
    for v in tmp.verts:
        v.co = Vector((centre[0] + v.co.x * radii[0], centre[1] + v.co.y * radii[1], centre[2] + v.co.z * radii[2]))
    me = bpy.data.meshes.new("_ell")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def shade(ob, fn, only):
    """A per-corner tone fn(p_godot) -> (r, g, b) in "Col", on faces whose colour is in only
    (white elsewhere); D.paint then multiplies each face's colour into it."""
    me = ob.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    names = [mt.name for mt in me.materials]
    for poly in me.polygons:
        on = names[poly.material_index] in only
        for li in poly.loop_indices:
            c = fn(K.B2G @ me.vertices[me.loops[li].vertex_index].co) if on else (1, 1, 1)
            col.data[li].color = (*c, 1)
    me.color_attributes.active_color = col


def lin(h):
    return Vector(tuple(K.srgb_to_linear(x) for x in K.hex_rgb(h)))


def jag(a, b, n, amp, rr):
    """A zigzag from a to b: n kinks, each pushed off the line by up to amp (sharp, no smoothing)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    s1 = d.cross(Vector((0, 1, 0)))
    if s1.length < 0.1:
        s1 = d.cross(Vector((1, 0, 0)))
    s1.normalize()
    s2 = d.cross(s1).normalized()
    pts = [a]
    for i in range(1, n):
        t = i / n
        side = 1 if i % 2 else -1
        off = s1 * side * amp * rr.uniform(0.6, 1.0) + s2 * amp * rr.uniform(-0.5, 0.5)
        pts.append(a.lerp(b, t) + off * (1 - 0.4 * t))
    pts.append(b)
    return pts


def bolt_tube(mesh, pts, r0, r1, colour, side=(0, 1, 0), flatten=0.45, tips=None):
    """A sharp tapering ribbon through pts (straight segments). The last stretch in tips if given."""
    n = len(pts)
    secs = [(p.x, p.y, p.z, r0 + (r1 - r0) * (i / (n - 1))) for i, p in enumerate(pts)]
    if tips is None:
        sweep(mesh, secs, colour, side=side, sides=5, steps=1, flatten=flatten)
    else:
        sweep(mesh, secs[:-1], colour, side=side, sides=5, steps=1, flatten=flatten)
        sweep(mesh, secs[-2:], tips, side=side, sides=5, steps=1, flatten=flatten)


def count(*obs):
    return sum(K.tris(o) for o in obs)


def finish(root_name, parts, path):
    root = bpy.data.objects.new(root_name, None)
    scene.collection.objects.link(root)
    for ob in parts:
        ob.parent = root
    bpy.ops.object.select_all(action="DESELECT")
    # export only this model: hide the rest from the exporter
    for o in scene.objects:
        o.hide_set(False)
    keep = {root, *parts}
    for o in list(scene.objects):
        o.select_set(o in keep)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
        export_animations=False, export_yup=True, export_texcoords=False, export_tangents=False,
        export_vertex_color="ACTIVE", export_cameras=False, export_lights=False, export_extras=True)
    print(f"{root_name}: {count(*parts)} triangles ({', '.join(f'{o.name} {K.tris(o)}' for o in parts)}) -> {path}")
    return root


def cull_backs(on):
    """Back-face culling on every material: the glTF exporter writes doubleSided for materials
    without it, and a double-sided inverted hull covers its ball in solid ink (the round-1 bolt and
    orb came out near-black in game). The cloud wave was signed off double-sided, so it is
    exported as before (cull_backs(False))."""
    for mt in bpy.data.materials:
        mt.use_backface_culling = on


cull_backs(True)

# --- 1. The Pearl bolt ---------------------------------------------------------------------
# Round 3: a small hot-magenta pearl (a chip of her Pearl's fire) with a comet of pink-gold flame
# streaming behind (+Z). Warm and bright inside a dark plum ink rim, so it reads on the pale
# cloud floor and never against the jade "sent back" tint. It never rolls in game: the top (the
# camera's side) carries the highlight and the fattest tongues.
B_CROWN, B_HOT, B_MAG, B_PLUM, B_SHINE = lin("ff5cc4"), lin("d81896"), lin("8e0a6a"), lin("3a0640"), lin("fff0fa")
B_GOLD, B_PINK, B_MAGF, B_VIO = lin("ffe36a"), lin("ffa040"), lin("ff4aa8"), lin("b01890")

m = Mesh()
m.add("bolt_pink", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=18, radius=BOLT_R))
m.add("ink_bolt", lambda bm: inv_sphere(bm, (0, 0, 0), (BOLT_R * 1.085,) * 3, 22, 14))
body = m.obj("bolt_body")


def bolt_tone(p):
    n = p.normalized() if p.length > 1e-6 else Vector((0, 1, 0))
    h = n.y + 0.15 * -n.z
    if h > 0.25:
        c = B_HOT.lerp(B_CROWN, smooth((h - 0.25) / 0.6))
    elif h > -0.4:
        c = B_MAG.lerp(B_HOT, smooth((h + 0.4) / 0.65))
    else:
        c = B_PLUM.lerp(B_MAG, smooth((h + 1.0) / 0.6))
    hl = n.dot(Vector((-0.4, 0.78, -0.48)).normalized())
    if hl > 0.86:
        c = c.lerp(B_SHINE, smooth((hl - 0.86) / 0.07))
    base = lin("ff4ab4")
    return tuple(x / max(1e-4, y) for x, y in zip(c, base))


shade(body, bolt_tone, {"bolt_pink"})
D.paint(body)

FLAME_FRAMES = 3


def bolt_fire_tone(p):
    # along the trail: gold where it leaves the ball, hot pink, magenta, violet at the tips
    d = (p.z + BOLT_R * 0.2) / 1.05
    if d < 0.25:
        c = B_GOLD.lerp(B_PINK, smooth(d / 0.25))
    elif d < 0.6:
        c = B_PINK.lerp(B_MAGF, smooth((d - 0.25) / 0.35))
    else:
        c = B_MAGF.lerp(B_VIO, smooth((d - 0.6) / 0.4))
    return tuple(x / max(1e-4, y) for x, y in zip(c, lin("ff5fb0")))


def flame_tongue(mesh, colour, a, ln, r0, swirl):
    """One flame tongue leaving the ball at the equator, at angle a round the flight axis (pi/2 =
    top), sweeping back along +Z and in toward the axis, its tip swirling a little."""
    pts = []
    n = 8
    for i in range(n):
        t = i / (n - 1)
        rho = BOLT_R * (1.0 - 0.55 * t ** 1.4) + 0.07 * sin(pi * t)
        z = -BOLT_R * 0.05 + ln * t ** 1.1
        az = a + swirl * t * t
        r = r0 * (0.75 + 0.5 * sin(pi * min(1.0, 0.2 + t))) * (1 - t) ** 0.7 + 0.012
        pts.append((rho * cos(az), rho * sin(az), z, r))
    sweep(mesh, pts, colour, side=Vector((-sin(a + swirl * 0.5), cos(a + swirl * 0.5), 0)), sides=8, steps=2, flatten=0.42)


flames = []
for fr in range(FLAME_FRAMES):
    fr_rnd = random.Random(500 + fr)
    fm, gm = Mesh(), Mesh()
    # a comet's sheath of fire round the back of the ball, splitting into tongues behind it
    # (the top ones longest: the camera sees the top), and a glowing gold collar where it leaves the ball
    for k in range(7):
        a = pi / 2 + k * tau / 7 + fr * 0.3 + fr_rnd.uniform(-0.1, 0.1)
        top = 0.5 + 0.5 * sin(a)
        ln = (0.75 + 0.6 * top) * fr_rnd.uniform(0.85, 1.15)
        r0 = 0.12 + 0.05 * top
        flame_tongue(fm, "bolt_fire", a, ln, r0, fr_rnd.uniform(0.25, 0.45))
    pts = []
    for i in range(29):
        a = tau * i / 28
        rho = BOLT_R * 1.04 + 0.02 * sin(5 * a + fr)
        pts.append((rho * cos(a), rho * sin(a), -BOLT_R * 0.02, 0.05))
    sweep(gm, pts, "bolt_gold", side=(0, 0, 1), sides=6, steps=1, flatten=0.55)
    fo = fm.obj(f"flame_{fr}_fire")
    shade(fo, bolt_fire_tone, {"bolt_fire"})
    D.paint(fo)
    go = gm.obj(f"flame_{fr}_glow")
    bpy.ops.object.select_all(action="DESELECT")
    go.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in go.data.color_attributes["Col"].data:
        d.color = (1, 1, 1, 1)
    fo.select_set(True)
    go.select_set(True)
    bpy.context.view_layer.objects.active = fo
    bpy.ops.object.join()
    fo.name = f"flame_{fr}"
    flames.append(fo)

cull_backs(True)    # (D.paint makes "paint" late, so set it again here)
finish("PearlBolt", [body, *flames], OUT / "dragon_bolt.glb")
for o in (body, *flames):
    o.hide_set(True)

# --- 2. The imp's lightning orb --------------------------------------------------------------
# Round 2: lightning in a ball. A white-cyan glowing heart (emissive "orb_glow") inside a dark
# indigo ink rim, caged by three chunky zigzag arcs of electric violet looping round it (emissive
# "orb_spark"), with eight forked sparks crackling out all round (even on a sphere, since the orb
# rolls about its flight) and two short jagged streaks behind (+Z). It rolls about Z: nothing
# depends on which way is up.
rr = random.Random(77)
HEART_R = ORB_R * 0.62
m = Mesh()
m.add("orb_heart", lambda bm: bmesh.ops.create_icosphere(bm, subdivisions=3, radius=HEART_R))
m.add("ink_orb", lambda bm: inv_sphere(bm, (0, 0, 0), (HEART_R * 1.16,) * 3, 18, 12))
orb_core = m.obj("orb_core")
# the heart in its own emissive material, the rim baked into "paint"
D.paint(orb_core)
orb_core.data.materials.append(D.MATERIALS["orb_glow"])
heart_slot = len(orb_core.data.materials) - 1
for poly in orb_core.data.polygons:
    v = K.B2G @ poly.center
    if v.length < HEART_R * 1.05 and poly.normal.dot(poly.center) > 0:
        poly.material_index = heart_slot

sp = Mesh()


def arc_loop(axis, tilt, n=16, amp=0.045, rad=ORB_R * 0.98):
    """A closed zigzag ring round the ball, in the plane normal to axis."""
    ax = Vector(axis).normalized()
    u = ax.cross(Vector((0.3, 1, 0.2))).normalized()
    v = ax.cross(u).normalized()
    pts = []
    for i in range(n + 1):
        th = tau * i / n + tilt
        r = rad + (amp if i % 2 else -amp * 0.6)
        lift = (0.07 if i % 2 else -0.07) * rad
        pts.append(u * cos(th) * r + v * sin(th) * r + ax * lift)
    pts[-1] = pts[0].copy()
    return pts


for axis, tilt in (((0, 0, 1), 0.0), ((1, 0.2, 0.3), 0.7), ((-0.4, 1, 0.5), 1.9)):
    pts = arc_loop(axis, tilt)
    secs = [(p.x, p.y, p.z, 0.055) for p in pts]
    sweep(sp, secs, "orb_spark", side=Vector(axis), sides=5, steps=1, flatten=0.7)

# eight forked sparks, evenly spread (a Fibonacci sphere), each a jagged arm with a fork
N_ARMS = 8
for k in range(N_ARMS):
    y = 1 - 2 * (k + 0.5) / N_ARMS
    r = sqrt(1 - y * y)
    th = k * 2.39996
    d = Vector((r * cos(th), y, r * sin(th)))
    if d.z > 0.75:            # leave the trail's side to the streaks
        d = (d + Vector((0, 0, -0.6))).normalized()
    ln = ORB_R * rr.uniform(1.5, 1.75)
    pts = jag(d * HEART_R * 0.9, d * ln, 3, 0.06, rr)
    bolt_tube(sp, pts, 0.065, 0.025, "orb_spark", side=d.cross(Vector((0.1, 1, 0.3))).normalized(), flatten=0.6)
    f0 = pts[2]
    fork = (d + d.cross(Vector((0.2, 1, 0.1))).normalized() * 0.8).normalized()
    fpts = jag(f0, f0 + fork * ORB_R * 0.45, 2, 0.03, rr)
    bolt_tube(sp, fpts, 0.035, 0.015, "orb_spark", side=fork.cross(Vector((0.1, 1, 0.3))).normalized(), flatten=0.6)

# the trail: two jagged streaks behind (+Z)
for k, (ox, oy, ln) in enumerate(((0.06, 0.04, 0.75), (-0.08, -0.05, 0.55))):
    a = Vector((ox, oy, HEART_R * 0.9))
    b = Vector((ox * 2.0, oy * 1.5, ORB_R + ln))
    pts = jag(a, b, 4, 0.08, rr)
    bolt_tube(sp, pts, 0.055 if k == 0 else 0.045, 0.012, "orb_spark", side=(0, 1, 0), flatten=0.55)
orb_bolts = sp.obj("orb_bolts", smooth=False)
cull_backs(True)    # (D.paint makes "paint" late, so set it again here)
finish("ImpOrb", [orb_core, orb_bolts], OUT / "dragon_imp_orb.glb")
for o in (orb_core, orb_bolts):
    o.hide_set(True)


cull_backs(False)

# --- 3. The cloud wave -----------------------------------------------------------------------
HL = WAVE_LEN / 2
m = Mesh()
FRONT = []          # (centre, radii) of the front puffs, for the scroll spirals
# the storm skirt: a low dark roll along the floor, long enough to meet the next segment
m.add("storm", lambda bm: ellipsoid(bm, (0, 0.2, 0.02), (HL * 1.06, 0.24, 0.46), 24, 8))
m.add("ink_wave", lambda bm: inv_sphere(bm, (0, 0.2, 0.02), (HL * 1.08, 0.27, 0.5), 20, 7))
# back row (taller) and front row (lower, leaning forward); x positions repeat every WAVE_LEN
for x, y, rx, ry, rz in ((-1.0, 0.6, 0.42, 0.36, 0.36), (-0.5, 0.64, 0.4, 0.34, 0.34), (0.0, 0.6, 0.42, 0.36, 0.36),
                         (0.5, 0.64, 0.4, 0.34, 0.34)):
    m.add("slate", lambda bm, c=(x, y, 0.12), r=(rx, ry, rz): ellipsoid(bm, c, r, 14, 8))
    m.add("ink_wave", lambda bm, c=(x, y, 0.12), r=(rx * 1.06, ry * 1.07, rz * 1.07): inv_sphere(bm, c, r, 12, 7))
for x, y, rx, ry, rz in ((-0.75, 0.42, 0.34, 0.3, 0.3), (-0.25, 0.4, 0.33, 0.29, 0.3), (0.25, 0.42, 0.34, 0.3, 0.3),
                         (0.75, 0.4, 0.33, 0.29, 0.3)):
    c = (x, y, -0.16)
    FRONT.append((Vector(c), Vector((rx, ry, rz))))
    m.add("slate", lambda bm, c=c, r=(rx, ry, rz): ellipsoid(bm, c, r, 14, 8))
    m.add("ink_wave", lambda bm, c=c, r=(rx * 1.07, ry * 1.08, rz * 1.08): inv_sphere(bm, c, r, 12, 7))
# gold sparks flickering in its front face (one per segment, offset so a line of them isn't a fence)
for a, b in (((-0.55, 0.5, -0.44), (-0.4, 0.22, -0.43)),):
    pts = jag(a, b, 3, 0.05, rnd)
    for p in pts:
        p.z = -0.36 - 0.06 * (1 - abs(p.x + 0.5) / 0.2)
    bolt_tube(m, pts, 0.03, 0.012, "spark", side=(0, 0, 1), flatten=0.5)
# foam tufts along the crest, in pale jade, under the glowing lip
for x in (-0.875, -0.625, -0.375, -0.125, 0.125, 0.375, 0.625, 0.875):
    m.add("foam", lambda bm, x=x: ellipsoid(bm, (x, 0.9 + (0.02 if x * 4 % 2 > 1 else 0), 0.02), (0.13, 0.08, 0.12), 10, 6))
wave_body = m.obj("wave_body")
SLATE, STORM = lin("3b4170"), lin("1d2142")


def wave_tone(p):
    # darker toward the floor and the back, a touch lighter up top: rolls read as volume from above
    k = 0.55 + 0.6 * smooth(p.y / 0.95) - 0.15 * smooth((p.z + 0.1) / 0.5)
    return (k, k, k * 1.05)


shade(wave_body, wave_tone, {"slate", "storm"})
D.paint(wave_body)

c = Mesh()
# the curling crest: a lip along the top, leaning forward, with a slow bob that repeats every WAVE_LEN
pts = []
for i in range(17):
    t = i / 16
    x = -HL + WAVE_LEN * t
    pts.append((x, 0.94 + 0.035 * sin(tau * 2 * t), -0.1 + 0.03 * cos(tau * 2 * t), 0.075))
c_line = pts
sweep(c, pts, "wave_crest", side=(0, 1, 0), sides=8, steps=1, flatten=0.55)
# under-curl: a thinner lip curling over the front, below the crest
pts = [(-HL + WAVE_LEN * i / 16, 0.83 + 0.03 * sin(tau * 2 * i / 16 + 1), -0.27, 0.04) for i in range(17)]
sweep(c, pts, "wave_crest", side=(0, 1, 0), sides=6, steps=1, flatten=0.5)
# a cloud-scroll spiral on each front puff (the ruyi cloud motif): her jade, on the slate
for ctr, r in FRONT:
    sp_pts = []
    n = 14
    for i in range(n + 1):
        t = i / n
        th = 0.4 + 1.7 * tau * t
        rho = 0.78 * (1 - 0.85 * t)
        u, v = rho * cos(th), rho * sin(th)
        w = sqrt(max(0.0, 1 - u * u - v * v))
        sp_pts.append((ctr.x + u * r.x * 1.0, ctr.y + v * r.y * 1.0, ctr.z - w * r.z * 1.04 - 0.012,
                       0.028 * (1 - 0.5 * t) + 0.008))
    sweep(c, sp_pts, "wave_crest", side=(0, 0, 1), sides=5, steps=2, flatten=0.45)
wave_crest = c.obj("wave_crest")
finish("CloudWave", [wave_body, wave_crest], OUT / "dragon_cloud_wave.glb")

bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "dragon_shots.blend"))
