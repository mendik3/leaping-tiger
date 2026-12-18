"""The Pearl Dragon's Pearl (docs/boss-pearl-dragon.md):

    blender -b --python art/blender/bosses/dragon_pearl.py     # -> assets/bosses/dragon_pearl.glb

    Pearl            root; origin = the Pearl's centre (radius PEARL_R = Rules.GONG_BALL_RADIUS)
      pearl_body     the glowing pearl (material "pearl", emissive): a white-hot crown, a rose band
                     and a lavender-violet underside, with a three-armed rose swirl on its crown (the
                     flaming pearl's spiral, so it reads as a pearl and not a plain ball from the boss
                     camera) and a dark plum ink rim (an inverted hull, material "pearl_ink"), so it
                     holds its edge on the pale cloud floor. Keep it upright (it may spin about Y).
      flames         round 5: the flaming pearl's fire. Seven broad flame tongues rise from under
                     its equator and sweep out and round like a pinwheel, each a vermilion-to-deep-
                     red tongue (vertex colour, "paint") with a white-gold lick inside it (emissive
                     "fire_core") and a gold collar where they leave the ball. Built tall: the view
                     squashes it to PEARL_FLAME_H (0.5) in Y about the centre and turns it about Y,
                     so in game it is a low corona round the ball, open on top so the Pearl shows.
                     flames_1 and flames_2 are its other flicker frames, hidden at import.
      glitch         the AI glitch: the same ball in material "pearl_glitch" (dark terminal green)
                     wrapped in rows of bright green pixel glyphs (material "glyph"), in the same ink
                     rim. dragon_pearl_import.gd hides it at import; show it (and hide pearl_body)
                     for a flicker.

Round 5 dropped ground_glow's scorched floor ring (the node stays, an empty, as dragon_check.gd
looks it up): the view never hid it, so it floated under
the Pearl in her claw and read as a bowl on the floor. The Pearl's real shadow does that job now.
Every mesh carries a "Col" vertex colour (dragon_pearl_import.gd turns vertex colour on for all
materials).
"""
import random
import sys
from math import cos, sin, sqrt, tau, pi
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

PEARL_R = 0.65
OUT = ROOT / "assets" / "bosses" / "dragon_pearl.glb"
PALETTE = {"pearl": ("ffffff", .2), "pearl_ink": ("ffffff", .9),
           "pearl_glitch": ("0d3b24", .35), "glyph": ("4dff8a", .4)}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})
D.glow("pearl", 0.28, "d8a8ff")       # a violet-rose inner light: the dark underside glows, never goes dead
D.glow("pearl_glitch", 0.6)
D.glow("glyph", 2.5)


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


def lin(h):
    return Vector(tuple(K.srgb_to_linear(x) for x in K.hex_rgb(h)))


def inv_sphere(bm, r, segs=28, rings=16):
    """An inverted-hull sphere: its faces point inward, so only its far side draws (the ink rim)."""
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r)
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])


def colour_by_material(ob, fns):
    """A per-corner "Col": fns[material name](p_godot) -> (r, g, b)."""
    me = ob.data
    col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    names = [mt.name for mt in me.materials]
    for poly in me.polygons:
        fn = fns[names[poly.material_index]]
        for li in poly.loop_indices:
            c = fn(K.B2G @ me.vertices[me.loops[li].vertex_index].co)
            col.data[li].color = (*c, 1)
    me.color_attributes.active_color = col


root = bpy.data.objects.new("Pearl", None)
scene.collection.objects.link(root)

# --- The pearl ------------------------------------------------------------------------------
CROWN, ROSE, VIOLET, DEEP = lin("fff6fb"), lin("ff8cbc"), lin("9b6ae6"), lin("3b1d78")
SWIRL, SWIRL_EDGE = lin("c81e74"), lin("8a1458")
INK = lin("2a0f3e")


def pearl_tone(p):
    n = p.normalized()
    h = n.y + 0.12 * n.x                       # a slight lean, so the lustre isn't a flat stripe
    if h > 0.3:
        c = ROSE.lerp(CROWN, smooth((h - 0.3) / 0.55))
    elif h > -0.3:
        c = VIOLET.lerp(ROSE, smooth((h + 0.3) / 0.6))
    else:
        c = DEEP.lerp(VIOLET, smooth((h + 1.0) / 0.7))
    return tuple(c)


def swirl_arm(bm, k, arms=3):
    """One arm of the crown's swirl: a flat strip lying just proud of the ball, from near the crown
    spiralling out and down to ~50 degrees from the top, widening as it goes (a comma stroke)."""
    n = 22
    rad = PEARL_R * 1.012
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        polar = 0.12 + 0.82 * t                  # angle from the top (rad)
        lon = k * tau / arms + 2.1 * t
        c = Vector((sin(polar) * cos(lon), cos(polar), sin(polar) * sin(lon)))
        dc = Vector((cos(polar) * cos(lon) * 0.82 - sin(polar) * sin(lon) * 2.1, -sin(polar) * 0.82,
                     cos(polar) * sin(lon) * 0.82 + sin(polar) * cos(lon) * 2.1)).normalized()
        across = c.cross(dc).normalized()
        w = 0.025 + 0.075 * sin(pi * min(1.0, t * 1.25)) ** 0.8 * (1 - 0.35 * t)
        left.append(bm.verts.new(c * rad + across * w))
        right.append(bm.verts.new(c * rad - across * w))
    for i in range(n):
        f = bm.faces.new((left[i], left[i + 1], right[i + 1], right[i]))
        f.normal_update()
        if f.normal.dot(f.calc_center_median()) < 0:
            f.normal_flip()


m = Mesh()
m.add("pearl", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=28, radius=PEARL_R))
for k in range(3):
    m.add("pearl", lambda bm, k=k: swirl_arm(bm, k))      # same surface: one draw call
m.add("pearl_ink", lambda bm: inv_sphere(bm, PEARL_R * 1.055))
body = m.obj("pearl_body")
def body_tone(p):
    if p.length > PEARL_R * 1.006:            # the swirl's strips lie just proud of the ball
        return tuple(SWIRL.lerp(SWIRL_EDGE, smooth((0.6 - p.normalized().y) / 0.5)))
    return pearl_tone(p)


colour_by_material(body, {"pearl": body_tone, "pearl_ink": lambda p: tuple(INK)})
body.parent = root

# --- The flames -----------------------------------------------------------------------------
# The flaming pearl's fire, as on temple roofs and robes: broad tongues leaving the ball below its
# equator, sweeping out and up and round one way, their tips curling back. Built tall; the view
# squashes them to half height, so from the boss camera they are a pinwheel corona round the ball.
FLAME_FRAMES = 3
WHITE_GOLD, GOLD, ORANGE, VERM, DEEPRED = (lin(h) for h in ("fff3b0", "ffc02a", "ff7a14", "e2361a", "8a1610"))
D.MATERIALS["fire"] = K.mat("fire", "ffffff", 0.6)
D.MATERIALS["fire_core"] = K.mat("fire_core", "ffe48a", 0.5)
D.glow("fire_core", 1.4, "fff0b0")
TONGUES = 7


def tongue_path(a, ln, out, twist, y0, frac=1.0, r0=0.17, lift=0.0, n=8):
    """(x, y, z, r) sections of one flame tongue rooted at azimuth a on the ball."""
    pts = []
    for i in range(n):
        t = frac * i / (n - 1)
        az = a + twist * t + 0.35 * twist * t * t
        rho = PEARL_R * 0.86 + out * sin(pi * 0.5 * min(1.0, t * 1.2)) - 0.12 * out * t * t + lift
        y = y0 + ln * t ** 1.15
        r = r0 * (0.75 + 0.5 * sin(pi * min(1.0, 0.2 + t))) * (1 - t) ** 0.7 + 0.012
        pts.append((rho * cos(az), y, rho * sin(az), r))
    return pts


def tangent_side(a):
    return Vector((-sin(a), 0, cos(a)))


def fire_tone(p):
    # by height (as built, before the view's squash): gold at the root, orange, vermilion, deep red tips
    h = (p.y + PEARL_R * 0.5) / (PEARL_R * 2.3)
    if h < 0.25:
        c = GOLD.lerp(ORANGE, smooth(h / 0.25))
    elif h < 0.6:
        c = ORANGE.lerp(VERM, smooth((h - 0.25) / 0.35))
    else:
        c = VERM.lerp(DEEPRED, smooth((h - 0.6) / 0.4))
    return tuple(c)


def fire_frame(fr, name):
    rr = random.Random(700 + fr)
    fm = Mesh()
    for k in range(TONGUES):
        a = k * tau / TONGUES + fr * 0.17 + rr.uniform(-0.08, 0.08)
        ln = PEARL_R * 2.1 * rr.uniform(0.85, 1.12)
        out = PEARL_R * 0.62 * rr.uniform(0.85, 1.15)
        tw = 0.75 + rr.uniform(-0.1, 0.12)
        y0 = -PEARL_R * 0.5
        mid = a + tw * 0.5
        sweep(fm, tongue_path(a, ln, out, tw, y0), "fire", side=tangent_side(mid), sides=8, steps=2, flatten=0.42)
        # the hot lick inside it: shorter, thinner, just outside the tongue's inner face, so it shows
        # from above between the tongue and the ball
        sweep(fm, tongue_path(a + 0.05, ln * 0.62, out * 0.8, tw * 0.9, y0 + 0.05, frac=1.0, r0=0.085, lift=0.04),
              "fire_core", side=tangent_side(mid), sides=6, steps=2, flatten=0.5)
    # a gold collar hugging the ball where the tongues leave it
    pts = []
    for i in range(33):
        t = i / 32
        a = tau * t
        rho = PEARL_R * 0.93 + 0.025 * sin(TONGUES * a + fr)
        pts.append((rho * cos(a), -PEARL_R * 0.32, rho * sin(a), 0.07))
    sweep(fm, pts, "fire_core", side=(0, 1, 0), sides=6, steps=1, flatten=0.6)
    fo = fm.obj(name)
    colour_by_material(fo, {"fire": fire_tone, "fire_core": lambda p: (1, 1, 1)})
    fo.parent = root
    return fo


frames = [fire_frame(fr, "flames" if fr == 0 else f"flames_{fr}") for fr in range(FLAME_FRAMES)]
flames = frames[0]

# --- The glitch: a dark green ball wrapped in rows of pixel glyphs --------------------------
g = Mesh()
g.add("pearl_glitch", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=18, radius=PEARL_R * 1.006))
g.add("pearl_ink", lambda bm: inv_sphere(bm, PEARL_R * 1.06))
rnd = random.Random(9000)
PIX = 0.034


def glyph_px(bm, lat, lon, size):
    n = Vector((cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon)))
    c = n * PEARL_R * 1.012
    xa = Vector((0, 1, 0)).cross(n).normalized()
    ya = n.cross(xa).normalized()
    vs = [bm.verts.new(c + (xa * dx + ya * dy) * size * 0.5) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bm.faces.new(vs)


for row in range(-3, 4):
    lat_c = row * (PIX * 7.5) / PEARL_R
    ncols = int(tau * PEARL_R * cos(lat_c) / (PIX * 5))
    for col_i in range(ncols):
        if rnd.random() < 0.2:
            continue                     # gaps between words
        bits = [rnd.random() < 0.5 for _ in range(15)]
        lon_c = col_i * tau / ncols
        for b, on in enumerate(bits):
            if not on:
                continue
            bx, by = b % 3, b // 3
            lat = lat_c + (2 - by) * PIX / PEARL_R
            lon = lon_c + (bx - 1) * PIX / (PEARL_R * cos(lat))
            g.add("glyph", lambda bm, lat=lat, lon=lon: glyph_px(bm, lat, lon, PIX * 0.9))
glitch = g.obj("glitch")
colour_by_material(glitch, {"pearl_glitch": lambda p: (1, 1, 1), "glyph": lambda p: (1, 1, 1),
                            "pearl_ink": lambda p: tuple(lin("04140c"))})
glitch.parent = root

# ground_glow stays as an empty node (no mesh, nothing draws): dragon_check.gd still looks it up.
gg = bpy.data.objects.new("ground_glow", None)
scene.collection.objects.link(gg)
gg.parent = root

tri = sum(K.tris(o) for o in (body, *frames, glitch))
print(f"Pearl: {tri} triangles (pearl_body {K.tris(body)}, flames {K.tris(flames)} x{len(frames)} frames, glitch {K.tris(glitch)})")
# Back-face culling on: the glTF exporter writes doubleSided otherwise, and a double-sided ink
# hull would cover the ball in solid ink.
for mt in bpy.data.materials:
    mt.use_backface_culling = True
D.export(OUT)
print("Pearl exported:", OUT)
