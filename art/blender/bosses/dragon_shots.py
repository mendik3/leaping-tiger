"""Lady Lung's shots (docs/boss-pearl-dragon.md), built for the white cloud_sea floor:

    blender -b --python art/blender/bosses/dragon_shots.py
        -> assets/bosses/dragon_bolt.glb, dragon_imp_orb.glb, dragon_cloud_wave.glb

All in Godot space (metres, Y up). Every model is dark and saturated with a dark ink rim
(an inverted hull, so it outlines itself in game too, no shader), with one emissive accent:
at most two materials, so two draw calls each. "paint" is white and takes its colours from
the vertex colour (dragon_shots_import.gd turns that on, as dragon_pearl_import.gd does).

dragon_bolt.glb     PearlBolt   origin = the ball's centre, radius BOLT_R (Rules.DRAGON_BOLT_RADIUS).
    bolt_body       a deep teal pearl (bright teal crown, near-black navy underside, a toon
                    highlight top-front) in a dark ink rim
    bolt_glow       two gold flame swirls wrapped round it and a gold flame wisp trailing behind
                    (+Z): material "bolt_gold", emissive. Point -Z along the flight; the
                    vermilion outer tongues are in bolt_body. May spin about Z (its flight axis).
dragon_imp_orb.glb  ImpOrb      origin = centre, radius ORB_R (Rules.DRAGON_IMP_ORB_RADIUS).
    orb_core        a faceted near-black indigo thunder ball cracked with violet, in an ink rim,
                    with cyan spark tips on its arms
    orb_bolts       eight jagged lightning arms crackling out of it, a zigzag ring round its
                    middle and a short jagged trail behind (+Z): material "orb_spark", emissive
                    electric violet. Point -Z along the flight; spin or jitter it about Z.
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
    "teal": ("0f7a7c", .45), "ink_teal": ("06161e", .9), "flame": ("ffffff", .6),
    "bolt_gold": ("ffb81f", .4),
    # orb
    "indigo": ("1c1052", .5), "crack": ("6a2cff", .5), "ink_orb": ("0a0620", .9), "cyan": ("2ec8ff", .4),
    "orb_spark": ("7b45ff", .35),
    # wave
    "slate": ("3b4170", .8), "storm": ("1d2142", .85), "ink_wave": ("0d0f22", .9), "spark": ("ffc43a", .5),
    "foam": ("6ff0c4", .6), "wave_crest": ("17b58e", .45),
}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})
D.glow("bolt_gold", 1.4)
D.glow("orb_spark", 2.2)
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


# --- 1. The Pearl bolt ---------------------------------------------------------------------
TEAL_TOP, TEAL, TEAL_DEEP, NAVY, SHINE = lin("1fb5a2"), lin("0f7a7c"), lin("0b4658"), lin("0a1f33"), lin("b8fff0")

m = Mesh()
m.add("teal", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=BOLT_R))
m.add("ink_teal", lambda bm: inv_sphere(bm, (0, 0, 0), (BOLT_R * 1.09,) * 3, 20, 12))
body = m.obj("bolt_body")


def bolt_tone(p):
    n = p.normalized() if p.length > 1e-6 else Vector((0, 1, 0))
    h = n.y
    if h > 0.2:
        c = TEAL.lerp(TEAL_TOP, smooth((h - 0.2) / 0.7))
    elif h > -0.45:
        c = TEAL_DEEP.lerp(TEAL, smooth((h + 0.45) / 0.65))
    else:
        c = NAVY.lerp(TEAL_DEEP, smooth((h + 1.0) / 0.55))
    hl = n.dot(Vector((-0.35, 0.8, -0.48)).normalized())
    if hl > 0.9:
        c = c.lerp(SHINE, smooth((hl - 0.9) / 0.06))
    return tuple(x / max(1e-4, y) for x, y in zip(c, lin("0f7a7c")))   # relative to the "teal" base


shade(body, bolt_tone, {"teal"})
D.paint(body)

# The flame: a full fire wrapping the pearl. Tongues rise all round it just behind its equator,
# flare out to the sides and lick back along the flight (+Z), swirling one way round; three long
# ones stream off the back. Each tongue runs gold at the pearl, orange, vermilion, deep red at the
# tip (vertex colour, in "paint"); a bright emissive gold lick rides the outside of each, and a ring
# of gold petals hugs the pearl where they rise (the hot core). FLAME_FRAMES shapes of it, for a
# flicker: flame_0 shows, the others are hidden at import (cycle them, ~12 a second).
FLAME_FRAMES = 3
CORE, ORANGE, VERM, DEEPRED = lin("ffe066"), lin("ff8a1e"), lin("e8401c"), lin("9c1a10")


def flame_tone(p):
    d = p.length / BOLT_R
    if d < 1.15:
        c = CORE.lerp(ORANGE, smooth((d - 0.95) / 0.2))
    elif d < 1.55:
        c = ORANGE.lerp(VERM, smooth((d - 1.15) / 0.4))
    else:
        c = VERM.lerp(DEEPRED, smooth((d - 1.55) / 0.8))
    return tuple(c)


def tongue(mesh, colour, a, z0, ln, flare, twist, r0, ph, rad_off=0.0, frac=1.0, sides=6):
    rho0 = sqrt(max(0.0, BOLT_R ** 2 - z0 ** 2)) * 0.9
    pts = []
    n = 7
    for i in range(n):
        t = frac * i / (n - 1)
        rho = rho0 + flare * sin(pi * min(1.0, t * 1.15)) * (1 - 0.35 * t) + 0.035 * sin(t * 3 * pi + ph) + rad_off
        az = a + twist * t
        z = z0 + ln * t ** 1.35
        r = r0 * (0.55 + 0.75 * sin(pi * min(1.0, t * 1.1))) * (1 - t) ** 0.85 + 0.006
        pts.append((rho * cos(az), rho * sin(az), z, r))
    radial = Vector((cos(a), sin(a), 0))
    sweep(mesh, pts, colour, side=radial, sides=sides, steps=2, flatten=0.5)


flames = []
for fr in range(FLAME_FRAMES):
    fr_rnd = random.Random(500 + fr)
    fm, gm = Mesh(), Mesh()
    TONGUES = 10
    for k in range(TONGUES):
        a = k * tau / TONGUES + fr_rnd.uniform(-0.15, 0.15) + fr * 0.21
        up = 0.5 + 0.5 * sin(a)                 # the top (+Y, seen by the camera) burns taller
        ln = (0.42 + 0.3 * up) * fr_rnd.uniform(0.8, 1.2)
        flare = (0.13 + 0.1 * up) * fr_rnd.uniform(0.75, 1.25)
        z0 = fr_rnd.uniform(-0.04, 0.12)
        ph = fr_rnd.uniform(0, tau)
        tw = 0.55 + fr_rnd.uniform(-0.15, 0.2)
        r0 = 0.1 + 0.03 * up
        tongue(fm, "flame", a, z0, ln, flare, tw, r0, ph)
        tongue(gm, "bolt_gold", a, z0, ln, flare, tw, r0 * 0.5, ph, rad_off=0.03, frac=0.6, sides=5)
    for k in range(3):                         # the trail: three long tongues off the back
        a = pi / 2 + (k - 1) * 0.9 + fr_rnd.uniform(-0.2, 0.2)
        ln = (0.85 if k == 1 else 0.62) * fr_rnd.uniform(0.85, 1.15)
        tongue(fm, "flame", a, BOLT_R * 0.55, ln, 0.06, 0.4, 0.14 if k == 1 else 0.11, fr_rnd.uniform(0, tau))
        tongue(gm, "bolt_gold", a, BOLT_R * 0.55, ln, 0.06, 0.4, 0.06, fr_rnd.uniform(0, tau), rad_off=0.02, frac=0.55, sides=5)
    # the hot core: a ring of gold petals where the tongues rise
    for k in range(12):
        a = k * tau / 12 + fr * 0.13
        rho = BOLT_R * 0.97
        gm.add("bolt_gold", lambda bm, a=a, rho=rho: D.flat(bm, (rho * cos(a), rho * sin(a), 0.1),
               (cos(a), sin(a), 0.35), (0, 0, 1), (0.08, 0.06, 0.035), segs=8, rings=4))
    # two gold swirls wrapping the pearl (a flaming-pearl S), sitting just proud of the shell
    for k in range(2):
        pts = []
        for i in range(9):
            t = i / 8
            lon = k * pi + 1.6 * pi * t
            lat = 1.05 - 1.6 * t
            rr = BOLT_R * 1.03
            pts.append((rr * cos(lat) * sin(lon), rr * sin(lat), rr * cos(lat) * cos(lon), 0.012 + 0.05 * sin(pi * min(1.0, 0.1 + t)) ** 0.7))
        sweep(gm, pts, "bolt_gold", side=(0, 1, 0), sides=6, steps=2, flatten=0.4)
    fo = fm.obj(f"flame_{fr}_fire")
    shade(fo, flame_tone, {"flame"})
    D.paint(fo)
    go = gm.obj(f"flame_{fr}_glow")
    # one node per frame: join fire (paint) and glow (bolt_gold) into one mesh, two surfaces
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

finish("PearlBolt", [body, *flames], OUT / "dragon_bolt.glb")
for o in (body, *flames):
    o.hide_set(True)

# --- 2. The imp's lightning orb --------------------------------------------------------------
rr = random.Random(77)
m = Mesh()
CORE_R = ORB_R * 0.68


def core(bm):
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=CORE_R)
    for v in bm.verts:                      # a lumpy, crackling ball, not a clean sphere
        v.co *= 1.0 + rr.uniform(-0.07, 0.07)


m.add("indigo", core)
m.add("ink_orb", lambda bm: inv_sphere(bm, (0, 0, 0), (CORE_R * 1.16,) * 3, 16, 10))
orb_core = None

ARMS = []
for k in range(8):
    # eight arms, spread round and tilted up/down, the top ones longer (the camera is above)
    a = k * tau / 8 + rr.uniform(-0.2, 0.2)
    el = (0.55 if k % 2 == 0 else -0.25) + rr.uniform(-0.15, 0.15)
    d = Vector((cos(el) * sin(a), sin(el), cos(el) * cos(a)))
    ln = ORB_R * (1.55 if k % 2 == 0 else 1.25)
    ARMS.append((d, ln))
sp = Mesh()
for d, ln in ARMS:
    pts = jag(d * CORE_R * 0.8, d * ln, 4, 0.07, rr)
    bolt_tube(sp, pts, 0.06, 0.016, "orb_spark", side=d.cross(Vector((0, 1, 0.01))).normalized(), flatten=0.5)
    # a cyan spark at each tip (in the core mesh: no extra material)
    tip = pts[-1]
    m.add("cyan", lambda bm, tip=tip: bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.035,
          matrix=Matrix.Translation(tip)))
# a zigzag ring round its middle, tilted
ring = []
for i in range(19):
    t = i / 18
    a = tau * t
    r = ORB_R * (1.02 + (0.12 if i % 2 else -0.04))
    ring.append(Vector((r * cos(a), 0.08 * sin(a) + (0.05 if i % 2 else -0.05), r * sin(a))))
ring[-1] = ring[0].copy()
bolt_tube(sp, ring, 0.028, 0.028, "orb_spark", side=(0, 1, 0), flatten=0.6)
# the trail: three jagged streaks behind (+Z), tapering away, with two cyan sparks
for k, (ox, oy, ln) in enumerate(((0.0, 0.05, 1.0), (-0.14, -0.06, 0.7), (0.15, -0.03, 0.62))):
    a = Vector((ox, oy, CORE_R * 0.9))
    b = Vector((ox * 2.2, oy + 0.08, CORE_R + ln))
    pts = jag(a, b, 5, 0.09, rr)
    bolt_tube(sp, pts, 0.05 if k == 0 else 0.035, 0.006, "orb_spark", side=(0, 1, 0), flatten=0.45)
for c in ((0.12, 0.12, 0.85), (-0.16, 0.02, 0.62)):
    m.add("cyan", lambda bm, c=c: bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.03,
          matrix=Matrix.Translation(Vector(c))))
orb_core = m.obj("orb_core", smooth=False)
INDIGO, VIOLET_CRACK = lin("1c1052"), lin("5a28e0")


def orb_tone(p):
    if p.length < 1e-6:
        return (1, 1, 1)
    # violet cracks: bands where a few fixed waves cross zero; brighter on top
    w = sin(p.x * 31 + p.y * 7) * sin(p.z * 27 - p.y * 11) + 0.6 * sin((p.x + p.z) * 23 + p.y * 19)
    crack = smooth(1.0 - abs(w) / 0.28)
    top = smooth((p.normalized().y + 0.3) / 1.3)
    c = INDIGO * (0.55 + 0.6 * top)
    c = c.lerp(VIOLET_CRACK, crack * 0.9)
    return tuple(x / max(1e-4, y) for x, y in zip(c, INDIGO))


shade(orb_core, orb_tone, {"indigo"})
D.paint(orb_core)
orb_bolts = sp.obj("orb_bolts", smooth=False)
finish("ImpOrb", [orb_core, orb_bolts], OUT / "dragon_imp_orb.glb")
for o in (orb_core, orb_bolts):
    o.hide_set(True)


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
