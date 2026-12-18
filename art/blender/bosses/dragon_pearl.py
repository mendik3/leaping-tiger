"""The Pearl Dragon's Pearl (docs/boss-pearl-dragon.md):

    blender -b --python art/blender/bosses/dragon_pearl.py     # -> assets/bosses/dragon_pearl.glb

    Pearl            root; origin = the Pearl's centre (radius PEARL_R = Rules.GONG_BALL_RADIUS)
      pearl_body     the glowing pearl (material "pearl", emissive): its vertex colour runs from a
                     white-hot crown through rose to a deep violet underside, so it reads as a lit
                     orb on pale cloud from the boss camera. Keep it upright (a smooth ball needs
                     no roll), or let it roll: the dark half then shows the spin.
      flames         a blazing 3D fire aura round the ball (round 4): three nested ragged walls of fire,
                     white-gold core (emissive), orange, vermilion to deep red, open on top, with
                     embers; keep it upright (it may spin about Y), or hide it. flames_1 and
                     flames_2 are its other flicker frames, hidden at import: cycle the three.
      ground_glow    a scorched ring on the floor under the Pearl (deep red, ink-edged) with a ring of
                     short fire licks standing on it, out to GLOW_R (1.5 m, was a 2.4 m flat seal).
                     Its origin is the Pearl's centre and it lies PEARL_R below; keep it upright and
                     ON THE FLOOR (hide it while the dragon holds the Pearl)
      glitch         the AI glitch: the same ball in material "pearl_glitch" (dark terminal green)
                     wrapped in rows of bright green pixel glyphs (material "glyph").
                     dragon_pearl_import.gd hides it at import; show it (and hide pearl_body)
                     for a flicker.
"""
import random
import sys
from math import asin, cos, radians, sin, sqrt, tau, pi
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

# The flames: a blazing fire aura wrapping the Pearl (round 4; it was a crown of flat petals and a
# flat sun-seal). Three nested ragged walls of fire rise round the ball from below its equator and
# lick up past its crown, open at the top so the Pearl shows from the boss camera. Each wall has
# thickness (an outer and an inner face joined at its ragged rim), so from above it reads as a
# ring of solid fire, not a line. The outer wall (orange to vermilion to deep red at its tips) is
# deeply notched, so the orange wall licks through its valleys, and that one's valleys show the
# white-gold core (emissive). Tongues twist round, each wall the other way, and merge at their
# roots. Embers rise above. FLAME_FRAMES shapes for a flicker: "flames" shows, "flames_1" and
# "flames_2" are hidden at import (cycle the three, ~12 a second).
FLAME_FRAMES = 3
WHITE_GOLD, GOLD, ORANGE, VERM, DEEPRED = (Vector(tuple(K.srgb_to_linear(c) for c in K.hex_rgb(h)))
    for h in ("fff3b0", "ffc02a", "ff7a14", "e2361a", "8a1610"))
ANG, ROWS = 44, 14
D.MATERIALS.update({k: K.mat(k, "ffffff", 0.6) for k in ("fire_out", "fire_mid")})
if "fire_core" not in D.MATERIALS:
    D.MATERIALS["fire_core"] = K.mat("fire_core", "ffe48a", 0.5)
    D.glow("fire_core", 1.3, "fff0b0")


def hug(y):
    return sqrt(max(0.0, PEARL_R ** 2 - y * y))


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


def fire_wall(mesh, colour, y0, height, gap, bulge, valley, tongues, twist, phase, lick, thick, seed):
    """A ragged wall of fire round the Y axis, from y0 up: ROWS rings of ANG points, outer face and
    inner face joined along the ragged top and the bottom. A tongue's crest (f = 1) reaches the full
    height; the notches between stop at (1 - lick) of it."""
    rr = random.Random(seed)
    jit = [rr.uniform(0.7, 1.3) for _ in range(tongues)]
    bm = mesh.bm
    ci = mesh.idx(colour)
    outer, inner = [], []
    for i in range(ROWS + 1):
        s = i / ROWS
        ro, ri = [], []
        for j in range(ANG):
            th = tau * j / ANG
            u = (th + twist * s * s + phase) * tongues / tau
            f = abs(sin(pi * u)) ** 1.5 * jit[int(u) % tongues]
            y = y0 + height * (1.0 - lick + lick * min(f, 1.2)) * s
            swell = sin(pi * min(1.0, 0.25 + 0.75 * s)) * (1 - 0.55 * s)
            base = max(hug(y), PEARL_R * 0.78) + gap
            w = bulge * swell * (valley + (1 - valley) * f)
            # tongues lean out as they rise and taper to a ragged lip
            r_out = base + w + 0.32 * s * s * (0.4 + f)
            t = thick * (1 - s) ** 0.7 + 0.01
            r_in = max(base - gap * 0.5, r_out - t)
            wob = 0.03 * sin(s * 6 + th * 3 + phase) * s
            ro.append(bm.verts.new(((r_out + wob) * cos(th), y, (r_out + wob) * sin(th))))
            ri.append(bm.verts.new(((r_in + wob) * cos(th), y - 0.02 * s, (r_in + wob) * sin(th))))
        outer.append(ro)
        inner.append(ri)

    def quad(a, b, c, d):
        f = bm.faces.new((a, b, c, d))
        f.material_index = ci

    for i in range(ROWS):
        for j in range(ANG):
            k = (j + 1) % ANG
            quad(outer[i][j], outer[i][k], outer[i + 1][k], outer[i + 1][j])      # out
            quad(inner[i][j], inner[i + 1][j], inner[i + 1][k], inner[i][k])      # in (faces the axis)
    for j in range(ANG):
        k = (j + 1) % ANG
        quad(outer[ROWS][j], outer[ROWS][k], inner[ROWS][k], inner[ROWS][j])    # the ragged lip
        quad(outer[0][j], inner[0][j], inner[0][k], outer[0][k])                # the root
    bm.normal_update()


def out_tone(p):
    h = (p.y + PEARL_R * 0.6) / (PEARL_R * 1.8)
    if h < 0.35:
        c = ORANGE.lerp(VERM, smooth(h / 0.35))
    else:
        c = VERM.lerp(DEEPRED, smooth((h - 0.35) / 0.6))
    return c


def mid_tone(p):
    h = (p.y + PEARL_R * 0.7) / (PEARL_R * 1.5)
    return GOLD.lerp(ORANGE, smooth(h * 1.2)) if h < 0.75 else ORANGE.lerp(VERM, smooth((h - 0.75) / 0.4))


def fire_frame(fr, name):
    fr_rnd = random.Random(700 + fr)
    ph = fr * 0.85
    fm, gm = Mesh(), Mesh()
    fire_wall(fm, "fire_out", -PEARL_R * 0.55, PEARL_R * 1.75 * fr_rnd.uniform(0.92, 1.08), 0.1, 0.42, 0.25,
              7, 1.6, ph, 0.5, 0.16, 10 + fr)
    fire_wall(fm, "fire_mid", -PEARL_R * 0.65, PEARL_R * 1.4 * fr_rnd.uniform(0.9, 1.1), 0.06, 0.28, 0.35,
              6, -1.3, ph + 0.6, 0.45, 0.12, 20 + fr)
    fire_wall(gm, "fire_core", -PEARL_R * 0.7, PEARL_R * 1.05 * fr_rnd.uniform(0.9, 1.1), 0.025, 0.14, 0.4,
              5, 0.9, ph + 1.3, 0.4, 0.08, 30 + fr)
    for e in range(7):                       # embers: gold sparks rising off the tips
        a = fr_rnd.uniform(0, tau)
        rad = fr_rnd.uniform(0.5, 1.1)
        y = fr_rnd.uniform(PEARL_R * 1.2, PEARL_R * 2.2)
        sz = fr_rnd.uniform(0.03, 0.06)
        c = Vector((rad * cos(a), y, rad * sin(a)))
        gm.add("fire_core", lambda bm, c=c, sz=sz: bmesh.ops.create_icosphere(bm, subdivisions=0, radius=sz,
               matrix=Matrix.Translation(c) @ Matrix.Diagonal((0.8, 1.9, 0.8, 1))))
    fo = fm.obj(name + "_fire")
    me = fo.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    names = [mt.name for mt in me.materials]
    for poly in me.polygons:
        fn = out_tone if names[poly.material_index] == "fire_out" else mid_tone
        for li in poly.loop_indices:
            col.data[li].color = (*fn(K.B2G @ me.vertices[me.loops[li].vertex_index].co), 1)
    me.color_attributes.active_color = col
    D.paint(fo)
    go = gm.obj(name + "_core")
    D.white_col(go)
    gcol = go.data.color_attributes["Col"]
    bpy.ops.object.select_all(action="DESELECT")
    fo.select_set(True)
    go.select_set(True)
    bpy.context.view_layer.objects.active = fo
    bpy.ops.object.join()
    fo.name = name
    fo.parent = root
    return fo


frames = [fire_frame(fr, "flames" if fr == 0 else f"flames_{fr}") for fr in range(FLAME_FRAMES)]
flames = frames[0]

# The ground glow: no flat seal now. A scorched ring on the floor (deep red into ink, flat: it is
# the floor's burn) with a ring of short fire licks standing on it, out to GLOW_R: the Pearl's mark
# from the top-down camera, in 3D.
GLOW_R = 1.5
D.MATERIALS.update({k: K.mat(k, h, 0.8) for k, h in (("scorch", "5a120c"), ("scorch_ink", "2a0806"))})
gl = Mesh()
Y0 = -PEARL_R + 0.02
N = 48


def fan(bm, pts, y):
    vs = [bm.verts.new((x, y, z)) for x, z in pts]
    bm.faces.new(list(reversed(vs)))


def ring(bm, r0, r1, y):
    for j in range(N):
        a, b = tau * j / N, tau * (j + 1) / N
        fan(bm, [(r0 * cos(a), r0 * sin(a)), (r1 * cos(a), r1 * sin(a)), (r1 * cos(b), r1 * sin(b)), (r0 * cos(b), r0 * sin(b))], y)


gl.add("scorch", lambda bm: ring(bm, 0.75, 1.25, Y0))
gl.add("scorch_ink", lambda bm: ring(bm, 1.25, 1.33, Y0 + 0.003))
gl.add("scorch_ink", lambda bm: ring(bm, 0.68, 0.75, Y0 + 0.003))
glow_ob = gl.obj("ground_glow", smooth=False)
D.white_col(glow_ob)
D.paint(glow_ob)
licks = Mesh()
rr_l = random.Random(42)
for k in range(14):
    a = k * tau / 14 + rr_l.uniform(-0.1, 0.1)
    rad = 1.0 + rr_l.uniform(-0.05, 0.08)
    hgt = rr_l.uniform(0.22, 0.38)
    lean = Vector((cos(a), 0, sin(a))) * 0.08
    base = Vector((rad * cos(a), Y0, rad * sin(a)))
    pts = [(*(base + lean * t * t + Vector((0, hgt * t, 0)) + Vector((-sin(a), 0, cos(a))) * 0.04 * sin(t * 4 + k)),
            0.1 * (0.6 + 0.6 * sin(pi * min(1.0, 0.3 + t))) * (1 - t) ** 0.8 + 0.006) for t in (0, .25, .5, .75, 1)]
    sweep(licks, pts, "fire_out", side=Vector((cos(a), 0, sin(a))), sides=7, steps=2, flatten=0.6)
    pts2 = [(p[0] + cos(a) * 0.035, p[1], p[2] + sin(a) * 0.035, p[3] * 0.55) for p in pts[:4]]
    sweep(licks, pts2, "fire_core", side=Vector((cos(a), 0, sin(a))), sides=5, steps=2, flatten=0.6)
lo = licks.obj("ground_licks")
me = lo.data
col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
names = [mt.name for mt in me.materials]
for poly in me.polygons:
    on = names[poly.material_index] == "fire_out"
    for li in poly.loop_indices:
        p = K.B2G @ me.vertices[me.loops[li].vertex_index].co
        h = (p.y - Y0) / 0.38
        c = ORANGE.lerp(VERM, smooth(h * 1.4)).lerp(DEEPRED, smooth((h - 0.6) / 0.4)) if on else Vector((1, 1, 1))
        col.data[li].color = (*c, 1)
me.color_attributes.active_color = col
# fire_out faces take their colour from Col: hand them "paint" (white) via D.paint
D.paint(lo, gloss=("fire_core",))
D.MATERIALS["paint_gloss"] = D.MATERIALS["fire_core"]
# D.paint put fire_core faces in "paint_gloss" (white, rough): swap that slot for the glowing core
lo.data.materials[1] = D.MATERIALS["fire_core"]
bpy.ops.object.select_all(action="DESELECT")
glow_ob.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = glow_ob
bpy.ops.object.join()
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

tri = sum(K.tris(o) for o in (body, *frames, glow_ob, glitch))
print(f"Pearl: {tri} triangles (pearl_body {K.tris(body)}, flames {K.tris(flames)} x{len(frames)} frames, ground_glow {K.tris(glow_ob)}, glitch {K.tris(glitch)})")
D.export(OUT)
print("Pearl exported:", OUT)
