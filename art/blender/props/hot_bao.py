"""The Hot Bao Twist's props (docs/twist-hot-bao.md, "Look"): the angry bun and its bamboo steamer.

    blender -b --python art/blender/props/hot_bao.py
        -> assets/twists/hot_bao.glb       the bun
        -> assets/twists/bao_steamer.glb   the steamer basket (base + lid)
        -> assets/twists/hot_bao.json      sizes the client needs (top of the bun per state, radius)
        -> art/blender/props/hot_bao.blend the saved source (generated; rebuild rather than edit)

Godot space throughout (metres, +Y up, front is -Z), as in tiger_kit.

HotBao                root; origin = the middle of the bun's flat bottom (put it on the holder's
                      head_top). Its face looks along -Z: turn the root so the face looks at the
                      match camera (+Z), not where the holder faces.
  bun                 the dough (12 pleats twisting into a knot on top, puffed cheeks) and its ink
                      rim (an inverted hull) in one surface, material "bao" (white; colour in the
                      vertex colour). Tint the material's albedo pink-red for the panic.
  face_grumpy         angry slanted eyes, a frown, blush: the state while the fuse runs.
  face_furious        shrunk pupils, steeper brows, a shouting mouth, a red anger vein: the last
                      BAO_PANIC seconds.
  face_deflated       X eyes, a wobbly mouth with the tongue out: after the blast.
                      All three faces are material "bao_face" (white; colour in vertex colour).
                      Show one at a time; the glb has all three visible.
  steam_top           empty at the top of the knot in the rest shape: where the steam column
                      starts (hot_bao.json gives its height in each shape).
Every mesh carries two shape keys (glTF morph targets, Godot blend shapes) with the same names:
  swell     0 -> 1 as the fuse runs down: a third wider, nearly half again as tall, the pleats
            stretched shallow, the cheeks puffed. The bottom stays at the origin.
  deflate   the sad flat bun after the POMF: a wrinkly pancake, its face slid up on top.
Set the same value on all four meshes. The design also takes plain root scaling (a uniform
scale reads as swelling too) if blend shapes are not wanted.

Steamer               root; origin = the middle of the basket's bottom on the floor.
  base                the basket: woven wall, two lashed binding bands, slatted floor, a paper
                      liner, ink rim. Material "bamboo" (vertex colour).
  lid                 the lid, its origin at the middle of its rim bottom (lift / tip it from
                      there). Woven top in rings, eight ribs, rim band, ink rim.
  bun_seat            empty on the paper liner where the bun sits.
"""
import json
import sys
from math import sin, cos, pi, tau, exp, sqrt
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

OUT = ROOT / "assets" / "twists"


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


def lin(h):
    return tuple(K.srgb_to_linear(x) for x in K.hex_rgb(h))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


# --- The bun's shape, as a function of (phi, theta) and a state ---------------------------------
# phi: angle round the bun, 0 = front (-Z), positive toward the bun's right (+X).
# theta: 0 at the bottom middle, pi at the top of the knot.
REST = dict(R=0.45, lo=0.19, hi=0.35, n_lo=3.2, n_hi=2.05, pleat=0.06, twist=1.25, knot=0.06,
            cheek=0.03, wob=0.0, face_dt=0.0, face_lift=0.0)
SWELL = dict(R=0.61, lo=0.25, hi=0.52, n_lo=2.7, n_hi=1.9, pleat=0.024, twist=1.55, knot=0.07,
             cheek=0.06, wob=0.0, face_dt=0.03, face_lift=0.0)
DEFLATE = dict(R=0.6, lo=0.05, hi=0.11, n_lo=4.0, n_hi=2.6, pleat=0.03, twist=0.7, knot=0.02,
               cheek=0.0, wob=0.06, face_dt=0.2 * pi, face_lift=0.006)
STATES = {"rest": REST, "swell": SWELL, "deflate": DEFLATE}
PLEATS = 12
PLEAT_FROM = 0.6 * pi           # pleats start a little above the equator, over the face


def pleat_lobe(phi, t, st):
    psi = phi + st["twist"] * t * t
    return abs(sin(PLEATS / 2 * psi)) ** 0.7      # round lobes, sharp creases between them


def body(phi, th, st, pleats=True):
    """A point on the bun's surface (Godot space) and its crease value (0 in a crease, 1 on a lobe)."""
    s, c = abs(sin(th)), cos(th)
    R, lo, hi = st["R"], st["lo"], st["hi"]
    if c >= 0:
        r = R * s ** (2 / st["n_lo"])
        y = lo - lo * c ** (2 / st["n_lo"])
        H = lo
    else:
        r = R * s ** (2 / st["n_hi"])
        y = lo + hi * (-c) ** (2 / st["n_hi"])
        H = hi
    # a sagging, wobbly rim (the deflated bun)
    r *= 1 + st["wob"] * sin(5 * phi + 0.7) * smooth(1 - abs(th - pi / 2) / (pi / 2))
    # puffed cheeks either side of the face
    for pc in (-0.62, 0.62):
        dphi = (phi - pc + pi) % tau - pi
        r += st["cheek"] * exp(-(dphi / 0.34) ** 2 - ((th - 0.47 * pi) / 0.3) ** 2)
    t = max(0.0, (th - PLEAT_FROM) / (pi - PLEAT_FROM))
    y += st["knot"] * smooth((t - 0.72) / 0.28)
    p = Vector((r * sin(phi), y, -r * cos(phi)))
    lobe = 1.0
    if pleats and t > 0:
        n = Vector((p.x / R ** 2, (y - lo) / H ** 2, p.z / R ** 2)).normalized()
        lobe = pleat_lobe(phi, t, st)
        amp = st["pleat"] * smooth(t / 0.35) * (1 - 0.75 * smooth((t - 0.8) / 0.2))
        p += n * (amp * (lobe - 0.6))
        lobe = 1 - (1 - lobe) * smooth(t / 0.35)
    return p, lobe


def normal(phi, th, st, pleats=True):
    e = 1e-3
    p = body(phi, th, st, pleats)[0]
    tp = body(phi + e, th, st, pleats)[0] - body(phi - e, th, st, pleats)[0]
    tt = body(phi, th + e, st, pleats)[0] - body(phi, th - e, st, pleats)[0]
    n = tt.cross(tp)
    if n.length < 1e-9:
        n = p - Vector((0, st["lo"], 0))
    n.normalize()
    if n.dot(p - Vector((0, st["lo"], 0))) < 0:
        n = -n
    return n


# --- Param meshes: vertices given as parameters, evaluated in every state (shape keys) -----------
class PMesh:
    def __init__(self, name):
        self.name = name
        self.params = []    # whatever the evaluator takes
        self.cols = []
        self.faces = []
        self.fmat = {}      # face index -> material slot (default 0)

    def vert(self, prm, col):
        self.params.append(prm)
        self.cols.append(col)
        return len(self.params) - 1

    def build(self, evaluate, material, smooth_shade=True):
        """evaluate(prm, state) -> Godot point. Rest positions make the mesh; swell and deflate
        become shape keys with the same vertex order."""
        pos = {k: [evaluate(p, st) for p in self.params] for k, st in STATES.items()}
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(K.to_b(v)) for v in pos["rest"]], [], self.faces)
        me.validate()
        for m in (material if isinstance(material, (list, tuple)) else [material]):
            me.materials.append(m)
        for fi, slot in self.fmat.items():
            me.polygons[fi].material_index = slot
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.cols):
            col.data[i].color = (*c, 1.0)
        me.color_attributes.active_color = col
        me.attributes.active_color = col
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if smooth_shade:
            me.shade_smooth()
        ob.shape_key_add(name="Basis", from_mix=False)
        for k in ("swell", "deflate"):
            kb = ob.shape_key_add(name=k, from_mix=False)
            for i, v in enumerate(pos[k]):
                kb.data[i].co = K.to_b(v)
        return ob


def grid_sphere(pm, segs, rings, col_fn, bias=1.0):
    """A (phi, theta) grid closed by two poles; faces wound outward."""
    bot = pm.vert((0.0, 0.0), col_fn(0.0, 0.0))
    rows = []
    for i in range(1, rings):
        th = pi * (i / rings) ** bias        # bias < 1: rings closer together toward the top
        rows.append([pm.vert((tau * j / segs, th), col_fn(tau * j / segs, th)) for j in range(segs)])
    top = pm.vert((0.0, pi), col_fn(0.0, pi))
    # outward winding: with phi turning toward +X from -Z and theta going up, (d theta, d phi)
    # is a right-handed pair about the outward normal
    for j in range(segs):
        k = (j + 1) % segs
        pm.faces.append((bot, rows[0][j], rows[0][k]))
        pm.faces.append((top, rows[-1][k], rows[-1][j]))
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        for j in range(segs):
            k = (j + 1) % segs
            pm.faces.append((a[j], b[j], b[k], a[k]))


K.reset()
K.clear_mats()
scene = bpy.context.scene

INK = lin("2a1c16")
DOUGH_TOP, DOUGH_BOT = lin("fbf6ea"), lin("eadfc8")
CREASE = lin("d9c9a8")


def dough_col(phi, th):
    p, lobe = body(phi, th, REST)
    h = smooth(p.y / (REST["lo"] + REST["hi"]))
    c = mix(DOUGH_BOT, DOUGH_TOP, h)
    return mix(CREASE, c, 0.25 + 0.75 * lobe)


bao_mat = K.mat("bao", "ffffff", 0.45)
ink_mat = K.mat("bao_ink", "ffffff", 1.0)      # the ink rim: matte, so it stays dark
face_mat = K.mat("bao_face", "ffffff", 0.4)

# the dough
pm = PMesh("bun")
grid_sphere(pm, 96, 34, dough_col, bias=0.8)
n_dough = len(pm.params)
# the ink rim: a smooth hull (no pleats) a little outside, faces turned inward
INK_OFF = 0.026
hull_start = len(pm.params)
hull = PMesh("tmp")
grid_sphere(hull, 40, 22, lambda a, b: INK)
for prm, c in zip(hull.params, hull.cols):
    pm.vert(("hull",) + prm, c)
for f in hull.faces:
    pm.fmat[len(pm.faces)] = 1
    pm.faces.append(tuple(hull_start + i for i in reversed(f)))


def eval_bun(prm, st):
    if prm[0] == "hull":
        phi, th = prm[1], prm[2]
        return body(phi, th, st, pleats=False)[0] + normal(phi, th, st, pleats=False) * INK_OFF
    return body(prm[0], prm[1], st)[0]


root = bpy.data.objects.new("HotBao", None)
scene.collection.objects.link(root)
bun = pm.build(eval_bun, [bao_mat, ink_mat])
bun.parent = root


# --- The faces: flat features laid on the dough ---------------------------------------------------
# Drawn in face coordinates (u to the viewer's right, v up, metres at the rest size); h is the
# height off the dough. Each feature is a thin prism sunk a little into the dough.
FACE_THETA = 0.53 * pi
KU, KV = 1 / 0.45, 1 / 0.39
WHITE, MOUTH, TONGUE = lin("fffdf6"), lin("6a171c"), lin("ee7480")
BLUSH, BLUSH_HOT, VEIN = lin("f6a49c"), lin("ff5a4e"), lin("d8262a")
BOT = -0.012


def eval_face(prm, st):
    u, v, h = prm
    phi = -u * KU
    th = FACE_THETA + v * KV + st["face_dt"]
    return body(phi, th, st)[0] + normal(phi, th, st) * (h + st["face_lift"])


def clip(pts, a, b):
    """Keeps the part of a convex polygon below the line a->b (to its right when walking a->b)."""
    def side(p):
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
    out = []
    for i, p in enumerate(pts):
        q = pts[(i + 1) % len(pts)]
        sp, sq = side(p), side(q)
        if sp <= 0:
            out.append(p)
        if (sp < 0) != (sq < 0) and sp != sq:
            t = sp / (sp - sq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


class Face(PMesh):
    def prism(self, pts, h, col, bot=BOT):
        """A convex polygon (counter-clockwise in u, v) raised to h."""
        cu = sum(p[0] for p in pts) / len(pts)
        cv = sum(p[1] for p in pts) / len(pts)
        c = self.vert((cu, cv, h), col)
        top = [self.vert((u, v, h), col) for u, v in pts]
        low = [self.vert((u, v, bot), col) for u, v in pts]
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            self.faces.append((c, top[i], top[j]))
            self.faces.append((low[i], low[j], top[j], top[i]))

    def ellipse(self, cu, cv, ru, rv, h, col, rot=0.0, segs=20, cut=None, grow=0.0):
        pts = []
        for i in range(segs):
            a = tau * i / segs
            x, y = (ru + grow) * cos(a), (rv + grow) * sin(a)
            pts.append((cu + x * cos(rot) - y * sin(rot), cv + x * sin(rot) + y * cos(rot)))
        if cut is not None:
            (a, b) = cut
            if grow:
                # move the cut line out by grow too (along its upward normal)
                dx, dy = b[0] - a[0], b[1] - a[1]
                ln = sqrt(dx * dx + dy * dy)
                nx, ny = -dy / ln, dx / ln
                if ny < 0:
                    nx, ny = -nx, -ny
                a, b = (a[0] + nx * grow, a[1] + ny * grow), (b[0] + nx * grow, b[1] + ny * grow)
            pts = clip(pts, a, b) if (b[0] - a[0]) > 0 else clip(pts, b, a)
        self.prism(pts, h, col)

    def stroke(self, pts, w, h, col, caps=True, bot=BOT):
        """A thick line through pts (u, v), w wide (a number or one per point), round ends."""
        ws = w if isinstance(w, (list, tuple)) else [w] * len(pts)
        # resample so no segment is longer than 1.2 cm: the prism then follows the dough's curve
        dp, dw = [pts[0]], [ws[0]]
        for i in range(len(pts) - 1):
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            n = max(1, int(sqrt((x1 - x0) ** 2 + (y1 - y0) ** 2) / 0.012))
            for k in range(1, n + 1):
                t = k / n
                dp.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
                dw.append(ws[i] + (ws[i + 1] - ws[i]) * t)
        pts, ws = dp, dw
        L, R = [], []
        for i, p in enumerate(pts):
            a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
            tx, ty = b[0] - a[0], b[1] - a[1]
            ln = sqrt(tx * tx + ty * ty) or 1.0
            nx, ny = -ty / ln * ws[i] / 2, tx / ln * ws[i] / 2
            L.append((p[0] + nx, p[1] + ny))
            R.append((p[0] - nx, p[1] - ny))
        Lt = [self.vert((*q, h), col) for q in L]
        Rt = [self.vert((*q, h), col) for q in R]
        Lb = [self.vert((*q, bot), col) for q in L]
        Rb = [self.vert((*q, bot), col) for q in R]
        for i in range(len(pts) - 1):
            self.faces.append((Rt[i], Rt[i + 1], Lt[i + 1], Lt[i]))
            self.faces.append((Rb[i], Rb[i + 1], Rt[i + 1], Rt[i]))
            self.faces.append((Lb[i + 1], Lb[i], Lt[i], Lt[i + 1]))
        if caps:
            for i in (0, len(pts) - 1):
                self.ellipse(pts[i][0], pts[i][1], ws[i] / 2, ws[i] / 2, h - 0.0005, col, segs=12)


def angry_eye(f, cu, cv, r, cut_in, cut_out, pupil, pdx=0.0, pdy=0.0, brow_w=0.04, brow_lift=0.022):
    """An eye on the viewer's right if cu > 0 (mirrored for cu < 0): a white cut flat on top by a
    slanted line (inner end lower: angry), an ink rim, a pupil tucked under the line, a glint and a
    thick brow along the line."""
    sgn = 1 if cu > 0 else -1
    a = (cu - sgn * r * 1.1, cv + cut_in)    # inner end of the lid line
    b = (cu + sgn * r * 1.1, cv + cut_out)   # outer end
    line = (a, b) if sgn > 0 else (b, a)
    f.ellipse(cu, cv, r, r * 1.08, 0.006, INK, cut=line, grow=0.016, segs=24)
    f.ellipse(cu, cv, r, r * 1.08, 0.012, WHITE, cut=line, segs=24)
    f.ellipse(cu + sgn * pdx, cv + pdy, pupil, pupil * 1.12, 0.017, INK, cut=line, segs=16)
    f.ellipse(cu + sgn * pdx + pupil * 0.35, cv + pdy + pupil * 0.3, pupil * 0.3, pupil * 0.3, 0.02, WHITE, segs=10)
    # brow: along the lid line, a touch above it, thicker at the inner end
    lift = brow_lift
    ia = (a[0] - sgn * 0.01, a[1] + lift * 0.6)
    ob = (b[0] + sgn * 0.015, b[1] + lift + 0.01)
    mid = ((ia[0] + ob[0]) / 2, (ia[1] + ob[1]) / 2 + 0.008)
    f.stroke([ia, mid, ob], [brow_w * 1.15, brow_w, brow_w * 0.7], 0.022, INK)


def face_grumpy():
    f = Face("face_grumpy")
    for s in (-1, 1):
        angry_eye(f, s * 0.13, 0.035, 0.082, cut_in=0.005, cut_out=0.075, pupil=0.04, pdx=-0.012, pdy=-0.012)
        f.ellipse(s * 0.225, -0.075, 0.055, 0.032, 0.006, BLUSH, segs=16)
    # a sulky frown, its corners turned down
    pts = [(-0.085 + 0.17 * i / 8, 0.0) for i in range(9)]
    pts = [(u, -0.135 + 0.032 * (1 - (u / 0.085) ** 2)) for u, _ in pts]
    f.stroke(pts, 0.03, 0.014, INK)
    return f


def face_furious():
    f = Face("face_furious")
    for s in (-1, 1):
        angry_eye(f, s * 0.13, 0.04, 0.09, cut_in=-0.02, cut_out=0.09, pupil=0.024, pdx=-0.02, pdy=-0.02,
                  brow_w=0.055, brow_lift=0.02)
        f.ellipse(s * 0.23, -0.08, 0.07, 0.04, 0.006, BLUSH_HOT, segs=16)
    # shouting mouth: ink rim, dark inside, a row of teeth on top, the tongue at the bottom
    mc, mru, mrv = -0.145, 0.11, 0.08
    f.ellipse(0, mc, mru, mrv, 0.007, INK, grow=0.014, segs=28)
    f.ellipse(0, mc, mru, mrv, 0.011, MOUTH, segs=28)
    teeth = [(mru * 0.96 * cos(a), mc + mrv * 0.96 * sin(a)) for a in (tau * i / 28 for i in range(28))]
    ty = mc + mrv * 0.4
    f.prism(clip(teeth, (1, ty), (-1, ty)), 0.015, WHITE)      # keeps the part above the line
    f.ellipse(0, mc - mrv * 0.42, 0.055, 0.026, 0.015, TONGUE, segs=18)
    # the anger vein: four red ticks in a cross, up at the side of the forehead
    vc = (-0.25, 0.19)
    for k in range(4):
        a = pi / 4 + k * pi / 2
        dx, dy = cos(a), sin(a)
        px, py = -dy, dx
        # the tick bends round the middle: each is an arc whose ends point back toward it
        pts = [(vc[0] + dx * 0.03 + px * 0.042 * (t * 2 - 1) + dx * 0.03 * (t * 2 - 1) ** 2,
                vc[1] + dy * 0.03 + py * 0.042 * (t * 2 - 1) + dy * 0.03 * (t * 2 - 1) ** 2)
               for t in (i / 6 for i in range(7))]
        f.stroke(pts, 0.026, 0.014, VEIN)
    return f


def face_deflated():
    f = Face("face_deflated")
    for s in (-1, 1):
        cu, cv, r = s * 0.135, 0.03, 0.065
        for d in (1, -1):
            f.stroke([(cu - r, cv - d * r), (cu + r, cv + d * r)], 0.036, 0.014 + (0.002 if d > 0 else 0), INK)
    # a wobbly mouth with the tongue lolling out of one side
    pts = [(-0.09 + 0.18 * i / 10, 0.0) for i in range(11)]
    pts = [(u, -0.12 + 0.012 * sin(u * 70) - 0.02 * (u / 0.09) ** 2) for u, _ in pts]
    f.ellipse(0.035, -0.155, 0.035, 0.042, 0.011, INK, grow=0.012, segs=16)
    f.ellipse(0.035, -0.155, 0.035, 0.042, 0.013, TONGUE, segs=16)
    f.stroke([(0.035, -0.135), (0.035, -0.175)], 0.008, 0.015, lin("c4505c"), caps=False)
    f.stroke(pts, 0.026, 0.016, INK)
    return f


faces = {}
for fn in (face_grumpy, face_furious, face_deflated):
    fm = fn()
    ob = fm.build(eval_face, face_mat)
    ob.parent = root
    faces[ob.name] = ob

top_rest = body(0.0, pi, REST)[0].y
st_top = K.empty("steam_top", (0, top_rest, 0), root)

# --- The steamer basket -------------------------------------------------------------------------
BAMBOO, BAMBOO_D, BAMBOO_DD = lin("e2c07c"), lin("b98945"), lin("7d5426")
WEAVE_A, WEAVE_B, PAPER, HOLE = lin("e8c987"), lin("cfa560"), lin("f3e7c9"), lin("bfa57a")
S_R, S_H = 0.78, 0.42          # basket radius and wall height
L_H = 0.17                     # lid rim height


class Solid:
    """A plain bmesh in Godot space with a per-vertex colour."""

    def __init__(self):
        self.bm = bmesh.new()
        self.col = {}

    def add(self, verts, col):
        for v in verts:
            self.col[v] = col

    def ring_wall(self, r_out, r_in, y0, y1, col, sides=48, hull=False):
        """An annular cylinder (wall with a top and bottom lip)."""
        bm = self.bm
        rings = []
        for r, y in ((r_out, y0), (r_out, y1), (r_in, y1), (r_in, y0)):
            rings.append([bm.verts.new((r * sin(tau * j / sides), y, -r * cos(tau * j / sides))) for j in range(sides)])
        for ring in rings:
            self.add(ring, col)
        for k in range(4):
            a, b = rings[k], rings[(k + 1) % 4]
            for j in range(sides):
                i2 = (j + 1) % sides
                f = (a[j], b[j], b[i2], a[i2])
                face = bm.faces.new(f if not hull else tuple(reversed(f)))
                face.material_index = 1 if hull else 0      # the ink rim: slot 1

    def disc(self, r, y, col, sides=48, thick=0.0, down=False):
        bm = self.bm
        c = bm.verts.new((0, y, 0))
        ring = [bm.verts.new((r * sin(tau * j / sides), y, -r * cos(tau * j / sides))) for j in range(sides)]
        self.add([c] + ring, col)
        for j in range(sides):
            f = (c, ring[(j + 1) % sides], ring[j])
            bm.faces.new(tuple(reversed(f)) if down else f)

    def box(self, centre, size, col, yaw=0.0):
        bm = self.bm
        res = bmesh.ops.create_cube(bm, size=1.0)
        vs = res["verts"]
        for v in vs:
            x, y, z = v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]
            v.co = Vector((centre[0] + x * cos(yaw) + z * sin(yaw), centre[1] + y, centre[2] - x * sin(yaw) + z * cos(yaw)))
        self.add(vs, col)

    def lathe(self, profile, col_fn, sides=48, hull=0.0):
        """profile: list of (r, y) from the middle out; col_fn(i) per ring. Faces up/out."""
        bm = self.bm
        rows = []
        for i, (r, y) in enumerate(profile):
            if r < 1e-6:
                v = bm.verts.new((0, y, 0))
                rows.append([v] * sides)
                self.add([v], col_fn(i))
            else:
                row = [bm.verts.new(((r + hull) * sin(tau * j / sides), y + hull * 0.0, -(r + hull) * cos(tau * j / sides))) for j in range(sides)]
                self.add(row, col_fn(i))
                rows.append(row)
        for i in range(len(rows) - 1):
            a, b = rows[i], rows[i + 1]
            for j in range(sides):
                k = (j + 1) % sides
                quad = [a[j], a[k], b[k], b[j]]
                uniq = []
                for v in quad:
                    if v not in uniq:
                        uniq.append(v)
                if len(uniq) >= 3:
                    bm.faces.new(uniq)

    def obj(self, name, material, origin=(0, 0, 0)):
        bm = self.bm
        for v in bm.verts:
            v.co -= Vector(origin)
        bm.normal_update()
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        layer = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, v in enumerate(bm.verts):
            layer.data[i].color = (*self.col.get(v, (1, 1, 1)), 1.0)
        me.color_attributes.active_color = layer
        me.attributes.active_color = layer
        bm.free()
        me.transform(K.G2B)
        for m in material:
            me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        scene.collection.objects.link(ob)
        ob.location = K.to_b(Vector(origin))
        return ob


bamboo_mat = K.mat("bamboo", "ffffff", 0.6)
bamboo_ink = K.mat("bamboo_ink", "ffffff", 1.0)
steamer = bpy.data.objects.new("Steamer", None)
scene.collection.objects.link(steamer)

# base
LID_Y = S_H - 0.07             # the lid's rim bottom: it sits over the top band
b = Solid()
SIDES = 44
# woven wall: alternating light / mid courses, a thin wall
course = 6
for k in range(course):
    y0 = 0.02 + (S_H - 0.04) * k / course
    y1 = 0.02 + (S_H - 0.04) * (k + 1) / course
    b.ring_wall(S_R - 0.005 * (k % 2), S_R - 0.05, y0, y1, WEAVE_A if k % 2 == 0 else WEAVE_B, SIDES)
# the binding bands, top and bottom, and the lashing round them
for y0, y1 in ((0.0, 0.09), (S_H - 0.09, S_H)):
    b.ring_wall(S_R + 0.022, S_R - 0.055, y0, y1, BAMBOO_D, SIDES)
    for j in range(16):
        a = tau * (j + 0.5) / 16
        b.box((sin(a) * (S_R + 0.024), (y0 + y1) / 2, -cos(a) * (S_R + 0.024)), (0.035, y1 - y0 + 0.02, 0.016), BAMBOO_DD, yaw=-a)
# slatted floor
for i in range(-7, 8):
    x = i * 0.1
    half = sqrt(max(0.0, (S_R - 0.05) ** 2 - x * x))
    if half > 0.05:
        b.box((x, 0.07, 0), (0.07, 0.03, half * 2), BAMBOO)
for z in (-0.35, 0.0, 0.35):
    half = sqrt(max(0.0, (S_R - 0.05) ** 2 - z * z))
    b.box((0, 0.04, z), (half * 2, 0.03, 0.06), BAMBOO_D)
# paper liner with steam holes
b.disc(S_R - 0.14, 0.088, PAPER, SIDES)
for ring_r, n in ((0.18, 6), (0.36, 12), (0.52, 16)):
    for j in range(n):
        a = tau * (j + 0.25 * (ring_r > 0.3)) / n
        b.box((sin(a) * ring_r, 0.089, -cos(a) * ring_r), (0.028, 0.002, 0.028), HOLE, yaw=a)
# ink rim round the wall
b.ring_wall(S_R + 0.05, S_R - 0.075, -0.02, LID_Y + 0.02, INK, 40, hull=True)
base = b.obj("base", [bamboo_mat, bamboo_ink])
base.parent = steamer

# lid: origin at the middle of its rim bottom
l = Solid()
l.ring_wall(S_R + 0.05, S_R + 0.025, LID_Y, LID_Y + L_H, BAMBOO_D, SIDES)
for j in range(16):
    a = tau * j / 16
    l.box((sin(a) * (S_R + 0.052), LID_Y + L_H * 0.5, -cos(a) * (S_R + 0.052)), (0.035, L_H + 0.01, 0.014), BAMBOO_DD, yaw=-a)
TOP = LID_Y + L_H
prof = []
NR = 14
for i in range(NR + 1):
    t = i / NR
    r = (S_R + 0.05) * t
    prof.append((r, TOP + 0.07 * (1 - t ** 2)))
for i in range(NR):      # each weave course its own band of vertices, so the colours stay crisp
    l.lathe(prof[i:i + 2], lambda k, i=i: WEAVE_A if i % 2 == 0 else WEAVE_B, SIDES)
# under side of the lid top
l.disc(S_R + 0.025, TOP - 0.004, BAMBOO_D, SIDES, down=True)
for j in range(8):
    a = tau * j / 8
    for k in range(6):
        t0, t1 = k / 6, (k + 1) / 6
        rm = (S_R + 0.04) * (t0 + t1) / 2
        ym = TOP + 0.07 * (1 - ((t0 + t1) / 2) ** 2) + 0.01
        l.box((sin(a) * rm, ym, -cos(a) * rm), (0.03, 0.022, (S_R + 0.04) / 6 + 0.01), BAMBOO_D, yaw=-a)
# a little knob of bamboo node on top
l.lathe([(0, TOP + 0.13), (0.06, TOP + 0.125), (0.075, TOP + 0.1), (0.075, TOP + 0.07)], lambda i: BAMBOO, 16)
l.ring_wall(S_R + 0.08, S_R - 0.0, LID_Y - 0.02, TOP + 0.004, INK, 40, hull=True)
lid = l.obj("lid", [bamboo_mat, bamboo_ink], origin=(0, LID_Y, 0))
lid.parent = steamer
seat = K.empty("bun_seat", (0, 0.09, 0), steamer)

# --- Export ----------------------------------------------------------------------------------------
for mt in bpy.data.materials:
    mt.use_backface_culling = True      # the ink hulls must not draw their front faces


def export(root_ob, path):
    bpy.context.view_layer.update()
    K.select_tree(root_ob)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=False, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_normals=True, export_tangents=False,
                              export_texcoords=False, export_animations=False, export_skins=False,
                              export_morph=True, export_morph_normal=True, export_extras=False,
                              export_cameras=False, export_lights=False)
    bpy.ops.object.select_all(action="DESELECT")
    print(f"[hot_bao] exported {path}")


bun_tris, per = K.count_tris(root)
st_tris, st_per = K.count_tris(steamer)
export(root, OUT / "hot_bao.glb")
export(steamer, OUT / "bao_steamer.glb")


def top_of(st):
    return round(body(0.0, pi, st)[0].y, 4)


info = {
    "bun": {
        "origin": "middle of the flat bottom; sit it on the holder's head_top",
        "front": "-Z (turn it to face the camera)",
        "radius": {k: round(st["R"] + st["cheek"], 3) for k, st in STATES.items()},
        "top": {k: top_of(st) for k, st in STATES.items()},
        "shape_keys": ["swell", "deflate"],
        "faces": ["face_grumpy", "face_furious", "face_deflated"],
        "materials": {"bao": "dough + ink rim; tint albedo for the panic", "bao_face": "the faces"},
        "tris": bun_tris, "tris_per_mesh": per,
    },
    "steamer": {"radius": S_R + 0.05, "height": round(TOP + 0.13, 3), "lid_origin_y": LID_Y,
                "bun_seat_y": 0.09, "tris": st_tris, "tris_per_mesh": st_per},
}
K.write_json(str(OUT / "hot_bao.json"), info)
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "hot_bao.blend"))
print(f"[hot_bao] bun {bun_tris} tris {per}; steamer {st_tris} tris {st_per}")
