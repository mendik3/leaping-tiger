"""The Pearl Dragon's Pearl (docs/boss-pearl-dragon.md):

    blender -b --python art/blender/bosses/dragon_pearl.py     # -> assets/bosses/dragon_pearl.glb

    Pearl            root; origin = the Pearl's centre (radius PEARL_R = Rules.GONG_BALL_RADIUS)
      pearl_body     the glowing pearl (material "pearl"; a pink-to-blue lustre in its vertex colour)
      flames         three flame wisps curling round it (the "flaming pearl"); the client may keep
                     this node upright while pearl_body rolls, or hide it
      glitch         the AI glitch: the same ball in material "pearl_glitch" (dark terminal green)
                     wrapped in rows of bright green pixel glyphs (material "glyph").
                     dragon_pearl_import.gd hides it at import; show it (and hide pearl_body)
                     for a flicker.
"""
import random
import sys
from math import asin, cos, radians, sin, tau, pi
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
PALETTE = {"pearl": ("f8eeee", .2), "flame": ("e2542f", .75), "flame_tip": ("f7a93a", .75),
           "pearl_glitch": ("0d3b24", .35), "glyph": ("4dff8a", .4)}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})
D.glow("pearl", 0.12)
D.glow("pearl_glitch", 0.6)
D.glow("glyph", 2.5)

root = bpy.data.objects.new("Pearl", None)
scene.collection.objects.link(root)

# The pearl: a smooth ball, a soft lustre from pink (lower left) to blue (upper right).
m = Mesh()
m.add("pearl", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=18, radius=PEARL_R))
body = m.obj("pearl_body")
col = body.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for v in body.data.vertices:
    p = (K.B2G @ v.co).normalized()
    u = 0.5 + 0.5 * (p.x * 0.6 + p.y * 0.8)
    pink, blue = Vector((1.0, 0.8, 0.86)), Vector((0.8, 0.9, 1.0))
    c = pink.lerp(blue, u)
    col.data[v.index].color = (*c, 1)
body.data.color_attributes.active_color = col
body.parent = root

# Flames: five wavy tongues rising behind and round the ball, a halo of fire (the flaming pearl).
f = Mesh()
for k in range(5):
    a0 = pi/2 + (k - 2) * 0.62          # fanned round the back (+Z) half
    ln = (1.0, 1.25, 1.45, 1.25, 1.0)[k]
    pts = []
    for i in range(6):
        t = i / 5
        r = (PEARL_R + 0.05) * (1 - 0.35 * t * t) + 0.03
        a = a0 + 0.18 * sin(t * pi * 1.6 + k) * t
        y = -0.25 * PEARL_R + t * ln * PEARL_R * 1.2
        pts.append((r * cos(a), y, r * sin(a) + 0.05 * t, 0.12 * sin(min(1.0, 0.25 + t) * pi * 0.9) + 0.02))
    pts[-1] = (*pts[-1][:3], 0.012)
    sweep(f, pts, "flame", side=(cos(a0), 0, sin(a0)), sides=8, steps=3, flatten=0.4)
    tip = [(pts[3][0]*1.02, pts[3][1], pts[3][2]*1.02, 0.07), (pts[4][0]*1.02, pts[4][1], pts[4][2]*1.02, 0.05),
           (pts[5][0], pts[5][1] + 0.06, pts[5][2], 0.008)]
    sweep(f, tip, "flame_tip", side=(cos(a0), 0, sin(a0)), sides=8, steps=3, flatten=0.4)
flames = f.obj("flames")
D.white_col(flames)
flames.parent = root

# The glitch: a dark green ball wrapped in rows of pixel glyphs.
g = Mesh()
g.add("pearl_glitch", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=18, radius=PEARL_R * 1.006))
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
D.white_col(glitch)
glitch.parent = root

tri = sum(K.tris(o) for o in (body, flames, glitch))
print(f"Pearl: {tri} triangles (pearl_body {K.tris(body)}, flames {K.tris(flames)}, glitch {K.tris(glitch)})")
D.export(OUT)
print("Pearl exported:", OUT)
