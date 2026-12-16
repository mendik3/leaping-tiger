"""The Pearl Dragon's Pearl (docs/boss-pearl-dragon.md):

    blender -b --python art/blender/bosses/dragon_pearl.py     # -> assets/bosses/dragon_pearl.glb

    Pearl            root; origin = the Pearl's centre (radius PEARL_R = Rules.GONG_BALL_RADIUS)
      pearl_body     the glowing pearl (material "pearl", emissive): its vertex colour runs from a
                     white-hot crown through rose to a deep violet underside, so it reads as a lit
                     orb on pale cloud from the boss camera. Keep it upright (a smooth ball needs
                     no roll), or let it roll: the dark half then shows the spin.
      flames         a bold crown of eight big flame petals and eight short gold ones leaning out all round it (the "flaming pearl"),
                     the same from every side; keep this node upright (it may spin about Y), or hide it
      ground_glow    a flat sun-seal on the floor under the Pearl (a gold disc and ring outlined in dark ink, eight flame points,
                     out to GLOW_R): the Pearl's mark from the top-down camera. Its origin is the
                     Pearl's centre and the seal lies PEARL_R below; keep it upright and ON THE
                     FLOOR (when the Pearl flies, leave it at floor height under it, or shrink or
                     hide it; hide it while the dragon holds the Pearl)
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
GLOW_R = 2.4              # how far the ground_glow seal reaches (the ball itself stays PEARL_R)
OUT = ROOT / "assets" / "bosses" / "dragon_pearl.glb"
PALETTE = {"pearl": ("ffffff", .2), "flame": ("ff4a1c", .75), "flame_tip": ("ffc43a", .75),
           "seal": ("f0a01c", .8), "seal_core": ("ffe48c", .8), "seal_point": ("f03c18", .8), "seal_ink": ("7a1a12", .8),
           "pearl_glitch": ("0d3b24", .35), "glyph": ("4dff8a", .4)}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})
D.glow("pearl", 0.22, "c89cff")       # a violet-rose inner light: the dark underside glows, never goes dead
D.glow("pearl_glitch", 0.6)
D.glow("glyph", 2.5)

def glow_mat(ob):
    """The halo and the seal: the painted white material with a soft warm emission, so the petals
    and seal read bright from the boss camera (one surface each, as before)."""
    if "paint_glow" not in D.MATERIALS:
        D.MATERIALS["paint_glow"] = K.mat("paint_glow", "ffffff", 0.6)
        D.glow("paint_glow", 0.35, "ffb070")
    ob.data.materials[0] = D.MATERIALS["paint_glow"]


root = bpy.data.objects.new("Pearl", None)
scene.collection.objects.link(root)

# The pearl: a smooth ball. Its colour is a lit orb's: a white-hot crown, a rose band, a deep
# violet underside (the value and hue contrast it needs on pale cloud, without growing the ball).
def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


CROWN, ROSE, VIOLET, DEEP = Vector((1.0, 0.97, 0.92)), Vector((0.98, 0.42, 0.62)), Vector((0.36, 0.16, 0.62)), Vector((0.13, 0.07, 0.33))
m = Mesh()
m.add("pearl", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=PEARL_R))
body = m.obj("pearl_body")
col = body.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for v in body.data.vertices:
    p = (K.B2G @ v.co).normalized()
    h = p.y + 0.12 * p.x                       # a slight lean, so the lustre isn't a flat stripe
    if h > 0.35:
        c = ROSE.lerp(CROWN, smooth((h - 0.35) / 0.55))
    elif h > -0.25:
        c = VIOLET.lerp(ROSE, smooth((h + 0.25) / 0.6))
    else:
        c = DEEP.lerp(VIOLET, smooth((h + 1.0) / 0.75))
    col.data[v.index].color = (*c, 1)
body.data.color_attributes.active_color = col
body.parent = root

# Flames: a crown of eight petals rising from under the equator, leaning out and swirling one
# way round, so the Pearl is a little sun from above and the same from every side.
f = Mesh()
for k in range(8):
    a0 = k * tau / 8
    tall = 1.0 if k % 2 == 0 else 0.8
    pts = []
    for i in range(6):
        t = i / 5
        a = a0 + 0.6 * t * t
        r = PEARL_R * (1.05 + 1.15 * t ** 0.85) + 0.03      # leaning far out: a bold sun round the ball
        y = PEARL_R * (-0.55 + 1.05 * t * tall)
        pts.append((r * cos(a), y, r * sin(a), 0.05 + 0.25 * sin(min(1.0, 0.15 + t) * pi) ** 0.8))
    pts[-1] = (*pts[-1][:3], 0.015)
    radial = Vector((cos(a0 + 0.3), 0, sin(a0 + 0.3)))
    side = radial.cross(Vector((0, 1, 0)))
    sweep(f, pts, "flame", side=side, sides=8, steps=3, flatten=0.3)
    tip = [(pts[i][0]*1.03, pts[i][1] + 0.03, pts[i][2]*1.03, w) for i, w in ((3, 0.17), (4, 0.12))] \
        + [(pts[5][0]*1.02, pts[5][1] + 0.08, pts[5][2]*1.02, 0.01)]
    sweep(f, tip, "flame_tip", side=side, sides=8, steps=3, flatten=0.3)
    # a short gold petal between each pair of big ones
    b0 = a0 + tau / 16
    gp = [(PEARL_R * (1.02 + 0.6 * t) * cos(b0 + 0.4 * t * t), PEARL_R * (-0.45 + 0.6 * t),
           PEARL_R * (1.02 + 0.6 * t) * sin(b0 + 0.4 * t * t), 0.04 + 0.13 * sin(min(1.0, 0.2 + t) * pi)) for t in (0, .33, .66, 1)]
    gp[-1] = (*gp[-1][:3], 0.012)
    sweep(f, gp, "flame_tip", side=Vector((cos(b0), 0, sin(b0))).cross(Vector((0, 1, 0))), sides=8, steps=3, flatten=0.3)
flames = f.obj("flames")
D.white_col(flames)
D.paint(flames)
glow_mat(flames)
flames.parent = root

# The ground glow: a flat sun-seal on the floor under the Pearl. From the top-down camera it
# more than doubles the Pearl's footprint (to GLOW_R) in the dragon's own gold and vermilion.
def fan(bm, pts, y):
    vs = [bm.verts.new((x, y, z)) for x, z in pts]
    bm.faces.new(list(reversed(vs)))          # wound to face up (+Y)


gl = Mesh()
Y0 = -PEARL_R + 0.02
N = 48
gl.add("seal_core", lambda bm: fan(bm, [(1.2 * cos(tau*j/N), 0.9 * sin(tau*j/N)) for j in range(N)], Y0))
def ring(bm, r0, r1, y):
    for j in range(N):
        a, b = tau*j/N, tau*(j + 1)/N
        fan(bm, [(r0*cos(a), r0*sin(a)), (r1*cos(a), r1*sin(a)), (r1*cos(b), r1*sin(b)), (r0*cos(b), r0*sin(b))], y)
gl.add("seal", lambda bm: ring(bm, 1.15, 1.42, Y0 + 0.004))
gl.add("seal_ink", lambda bm: ring(bm, 1.42, 1.52, Y0 + 0.006))
gl.add("seal_ink", lambda bm: ring(bm, 0.66, 0.74, Y0 + 0.006))
for k in range(8):
    a0 = k * tau / 8
    def point(bm, a0=a0):
        # a curved flame point: wide on the ring, hooked the way the petals swirl
        n = 6
        left = [(1.48 + (GLOW_R - 1.48) * (i/n), a0 - 0.3 * (1 - i/n) ** 1.4 + 0.3 * (i/n) ** 2) for i in range(n + 1)]
        right = [(1.48 + (GLOW_R - 1.48) * (i/n), a0 + 0.3 * (1 - i/n) ** 0.8 + 0.3 * (i/n) ** 2) for i in range(n)]
        for i in range(n):
            (r0, la0), (r1, la1) = left[i], left[i + 1]
            ra0 = right[i][1]
            ra1 = right[i + 1][1] if i + 1 < n else la1
            quad = [(r0*cos(la0), r0*sin(la0)), (r1*cos(la1), r1*sin(la1)), (r1*cos(ra1), r1*sin(ra1)), (r0*cos(ra0), r0*sin(ra0))]
            if i + 1 == n:
                quad = quad[:2] + quad[3:]
            fan(bm, quad, Y0 + 0.002)
    gl.add("seal_point", point)
glow_ob = gl.obj("ground_glow", smooth=False)
D.white_col(glow_ob)
D.paint(glow_ob)
glow_mat(glow_ob)
glow_ob.parent = root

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

tri = sum(K.tris(o) for o in (body, flames, glow_ob, glitch))
print(f"Pearl: {tri} triangles (pearl_body {K.tris(body)}, flames {K.tris(flames)}, ground_glow {K.tris(glow_ob)}, glitch {K.tris(glitch)})")
D.export(OUT)
print("Pearl exported:", OUT)
