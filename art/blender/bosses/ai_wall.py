"""LAO-9000, the Giant AI, as the final boss: a towering curved wall of monitors.

    blender -b --python art/blender/bosses/ai_wall.py              # -> assets/bosses/ai_wall.glb
    blender -b --python art/blender/bosses/ai_wall.py -- --blend   # also saves art/blender/bosses/ai_wall.blend
    blender -b --python art/blender/bosses/ai_wall.py -- --out /tmp/w.glb

Review renders: ai_wall_review.py, then ai_wall_sheets.py + ../review_sheet.py.

Space: the game's metres, Y up (tiger_kit's G2B turns it into Blender's frame and
the glTF exporter turns it back). The wall stands at the back of the arena and
faces +Z toward the arena's centre. Its origin is on the floor at the middle of
the arc; the arc is a circle of ARC_R metres around (0, 0, +ARC_R), so placed at
(0, 0, -ARC_R) it is concentric with the arena and its ends curve toward +Z.

The contract with the game (see the review NOTES.md):
    AiWall                       root
      Shell                      every static piece: plinth, backing, posts, towers, roofs
      Cables, Trim               vine cables; talismans, bonsai and studs
      Screen_00 .. Screen_20     monitors, left to right as seen from the arena (-X to +X),
        Face                     top row first; each has a quad "Face", UVs 0..1, facing local +Z
      Muzzle_00 .. Muzzle_20     empties at the centre front of each Screen (same index)
      Part_fan_l / Part_fan_r    Intact (housing) > Blades (spin about local Z), and Broken
      Part_antenna               Intact, Broken
      Part_screen_l / _r         Intact, Broken
      Socket_0 .. Socket_3       empties on the plinth front where floor cables plug in
"""
import math
import os
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

G2B, B2G = K.G2B, K.B2G

# --- Layout (metres) -------------------------------------------------------------------
ARC_R = 19.5                      # the arc's radius: concentric with an 18 m arena at z = -ARC_R
LEAN = math.radians(14.0)         # the monitor face leans back, toward the high match camera
COL_W = [2.2, 2.6, 3.3, 3.3, 3.3, 2.6, 2.2]
COL_GAP = [0.32, 0.32, 0.08, 0.08, 0.32, 0.32]   # between columns; the face block is tight
ROW_H = [2.35, 2.35, 2.35]        # top row first
ROW_GAP = 0.08
BASE_Y = 1.0                      # the bottom of the bottom row
FRONT_D = 0.15                    # the face plane's depth (behind the origin) at BASE_Y
TOWER_W = 1.9
TOWER_GAP = 0.22
PLINTH_H = 0.9
EAVE_Y = 8.55
# Monitor kind per (row, col): panel = flat lacquer panel, crt = chunky beige CRT.
KINDS = [
    ["crt", "panel", "panel", "panel", "panel", "crt", "crt"],
    ["crt", "crt", "panel", "panel", "panel", "panel", "crt"],
    ["crt", "crt", "panel", "panel", "panel", "crt", "crt"],
]
FACE_COLS = (2, 3, 4)             # the giant face spreads over these columns, every row

PALETTE = {
    "beige": ("d9cfb4", .62), "beige_dark": ("a89c80", .7), "lacquer": ("221d22", .45),
    "lacquer_red": ("a3302a", .45), "red_cap": ("b8392c", .5), "gold": ("d9a441", .35),
    "stone": ("3d4441", .9), "stone_dark": ("2a302e", .9), "tile": ("2b2f35", .7),
    "glass": ("0b1513", .2), "glass_shard": ("5e7f7a", .2), "cable": ("1d2224", .6), "cable_jade": ("2f6b57", .6),
    "paper": ("efd98e", .9), "seal": ("c3342b", .9), "ink": ("1d171d", .9),
    "leaf": ("4f7d3a", .9), "bark": ("4a3328", .9), "soot": ("141212", .95),
}
GLOW = {"glow_jade": ("6dffb0", 3.0), "glow_amber": ("ffb347", 2.5), "face": ("123b2e", 0.6),
        "glow_crack": ("c8ffe6", 2.0)}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, blend = ROOT / "assets" / "bosses" / "ai_wall.glb", False
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out, i = Path(argv[i + 1]), i + 1
        elif argv[i] == "--blend":
            blend = True
        i += 1
    return out, blend


DESTINATION, SAVE_BLEND = parse_args()
K.reset()
K.clear_mats()
random.seed(9000)
MATS = {k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()}
for k, (h, e) in GLOW.items():
    m = K.mat(k, h, .4)
    bsdf = m.node_tree.nodes["Principled BSDF"]
    r, g, b = (K.srgb_to_linear(c) for c in K.hex_rgb(h))
    bsdf.inputs["Emission Color"].default_value = (r, g, b, 1)
    bsdf.inputs["Emission Strength"].default_value = e
    MATS[k] = m


# --- Godot-space frames on the arc ------------------------------------------------------

def arc_p(u, y, d):
    """The point u metres along the arc (+ to +X), y up, d metres behind the front line."""
    a = u / ARC_R
    return Vector((math.sin(a) * (ARC_R + d), y, ARC_R - math.cos(a) * (ARC_R + d)))


def arc_frame(u, y, d, tilt=0.0, yaw=0.0, roll=0.0):
    """A frame at arc_p facing the arena (+Z local = toward the centre); tilt > 0 faces up."""
    a = u / ARC_R
    rot = (Matrix.Rotation(-a + yaw, 4, "Y") @ Matrix.Rotation(-tilt, 4, "X") @ Matrix.Rotation(roll, 4, "Z"))
    return Matrix.Translation(arc_p(u, y, d)) @ rot


def face_d(y):
    return FRONT_D + (y - BASE_Y) * math.tan(LEAN)


def col_centres():
    total = sum(COL_W) + sum(COL_GAP)
    u, out = -total / 2, []
    for i, w in enumerate(COL_W):
        out.append(u + w / 2)
        u += w + (COL_GAP[i] if i < len(COL_GAP) else 0)
    return out, total


def row_centres():
    out, y = [], BASE_Y
    for h in reversed(ROW_H):
        out.append(y + h / 2)
        y += h + ROW_GAP
    return list(reversed(out)), y - ROW_GAP


COLS, SCREENS_W = col_centres()
ROWS, SCREENS_TOP = row_centres()
TOWER_U = SCREENS_W / 2 + TOWER_GAP + TOWER_W / 2
HALF_U = TOWER_U + TOWER_W / 2 + 0.35        # the plinth's and roof's half length along the arc


# --- Mesh building -----------------------------------------------------------------------

class Mesh:
    """A bmesh in a node's local Godot space, with a material per face."""

    def __init__(self):
        self.bm = bmesh.new()
        self.done = self.bm.faces.layers.int.new("done")   # bmesh ops clear .tag, so not that
        self.mats = []
        self.cur = 0

    def use(self, key):
        m = MATS[key]
        if m not in self.mats:
            self.mats.append(m)
        self.cur = self.mats.index(m)
        return self

    def _tag(self):
        for f in self.bm.faces:
            if not f[self.done]:
                f.material_index = self.cur
                f[self.done] = 1

    def box(self, m, size, bevel=0.0):
        """A box of size (x, y, z) at matrix m (Godot space), its edges chamfered by bevel."""
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m @ Matrix.Diagonal((*size, 1.0)))
        if bevel > 0:
            vs = r["verts"]
            es = list({e for v in vs for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=vs + es, offset=bevel, segments=1, affect="EDGES", profile=.5)
        self._tag()
        return self

    def frustum(self, m, w0, h0, w1, h1, length, z0=0.0):
        """A tapered box along -Z from z0 (w0 x h0) to z0 - length (w1 x h1): a CRT's hood."""
        pts = []
        for z, w, h in ((z0, w0, h0), (z0 - length, w1, h1)):
            pts.append([self.bm.verts.new(m @ Vector((sx * w / 2, sy * h / 2, z)))
                        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        a, b = pts
        for i in range(4):
            self.bm.faces.new((a[i], b[i], b[(i + 1) % 4], a[(i + 1) % 4]))
        self.bm.faces.new(list(reversed(b)))
        self.bm.faces.new(a)
        self._tag()
        return self

    def cyl(self, a, b, r0, r1=None, sides=10):
        K.tube(self.bm, a, b, r0, r0 if r1 is None else r1, sides)
        self._tag()
        return self

    def ring(self, m, r_in, r_out, z0, z1, sides=16):
        """A flat ring (annulus) along local Z from z0 to z1: a fan's shroud."""
        prof = [(r_in, z0), (r_out, z0), (r_out, z1), (r_in, z1)]
        rings = [[self.bm.verts.new(m @ Vector((math.cos(a) * r, math.sin(a) * r, z))) for r, z in prof]
                 for a in (math.tau * k / sides for k in range(sides))]
        for k in range(sides):
            a, b = rings[k], rings[(k + 1) % sides]
            for i in range(4):
                self.bm.faces.new((a[i], b[i], b[(i + 1) % 4], a[(i + 1) % 4]))
        self._tag()
        return self

    def sphere(self, m, radii, segs=10, rings=6):
        bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=1.0,
                                  matrix=m @ Matrix.Diagonal((*radii, 1.0)))
        self._tag()
        return self

    def poly(self, pts):
        self.bm.faces.new([self.bm.verts.new(Vector(p)) for p in pts])
        self._tag()
        return self

    def tube_path(self, pts, r, sides=8, rmul=None):
        """A tube through pts (smoothed), radius r (rmul(t) scales it along), capped."""
        pts = [Vector(p) for p in pts]
        if len(pts) > 2:
            pts = catmull(pts, 4)
        rings = []
        n = len(pts)
        prev_side = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))
            side = d.cross(ref).normalized() if prev_side is None else (prev_side - d * prev_side.dot(d)).normalized()
            prev_side = side
            up = side.cross(d).normalized()
            rr = r * (rmul(i / (n - 1)) if rmul else 1.0)
            rings.append([self.bm.verts.new(p + (side * math.cos(t) + up * math.sin(t)) * rr)
                          for t in (2 * math.pi * s / sides for s in range(sides))])
        for i in range(n - 1):
            for s in range(sides):
                self.bm.faces.new((rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][(s + 1) % sides], rings[i + 1][s]))
        self.bm.faces.new(list(reversed(rings[0])))
        self.bm.faces.new(rings[-1])
        self._tag()
        return self

    def sweep(self, profile, u0, u1, segs, lift=None):
        """A closed (d, y) profile swept along the arc from u0 to u1; lift(u, d) raises points."""
        rings = []
        for k in range(segs + 1):
            u = u0 + (u1 - u0) * k / segs
            rings.append([self.bm.verts.new(arc_p(u, y + (lift(u, d) if lift else 0.0), d)) for d, y in profile])
        n = len(profile)
        for k in range(segs):
            for i in range(n):
                self.bm.faces.new((rings[k][i], rings[k][(i + 1) % n], rings[k + 1][(i + 1) % n], rings[k + 1][i]))
        self.bm.faces.new(rings[0])
        self.bm.faces.new(list(reversed(rings[-1])))
        self._tag()
        return self

    def object(self, name, parent=None, m_local=Matrix(), uv=False):
        bm = self.bm
        bm.faces.layers.int.remove(self.done)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.transform(G2B)
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        place(ob, parent, m_local)
        for p in me.polygons:
            p.use_smooth = False
        return ob


def catmull(pts, sub):
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(sub):
            t = s / sub
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1])
    return out


def place(ob, parent, m_local):
    if parent is not None:
        ob.parent = parent
        ob.matrix_parent_inverse = Matrix()
    ob.matrix_basis = G2B @ m_local @ B2G


def node(name, parent=None, m_local=Matrix()):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.3
    bpy.context.collection.objects.link(e)
    place(e, parent, m_local)
    return e


def face_quad(name, parent, w, h, z):
    """A quad w x h facing local +Z at depth z, UVs 0..1 (glTF: (0,0) is its top-left)."""
    bm = bmesh.new()
    vs = [bm.verts.new(Vector((x * w / 2, y * h / 2, z))) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = bm.faces.new(vs)
    uvl = bm.loops.layers.uv.new("UVMap")
    for loop, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uvl].uv = uv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.transform(G2B)
    me.materials.append(MATS["face"])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    place(ob, parent, Matrix())
    return ob


T = Matrix.Translation


def R(x=0.0, y=0.0, z=0.0):
    return Euler((x, y, z), "XYZ").to_matrix().to_4x4()


# --- The monitors ----------------------------------------------------------------------------

def crt(w, h, broken=False):
    """A chunky beige CRT, its glass front at z = 0; returns (mesh, face rect (cx, cy, w, h))."""
    me = Mesh()
    bz, chin = 0.17 * min(w, h) / 2.0 + .08, 0.28 * h / 2.35 + .1
    me.use("beige").box(T((0, 0, -.2)), (w, h, .4), bevel=.07)
    me.use("beige_dark").frustum(Matrix(), w * .9, h * .88, w * .55, h * .55, 1.0, z0=-.4)
    # A recessed glass, slightly bulged by a second inset.
    gw, gh, gy = w - 2 * bz, h - bz - chin, (chin - bz) / 2
    me.use("glass").box(T((0, gy, -.01)), (gw + .04, gh + .04, .04))
    # Chin: a jade power light, two knobs and a vent.
    me.use("glow_jade").box(T((w / 2 - bz - .12, -h / 2 + chin * .45, .01)), (.14, .07, .04))
    me.use("beige_dark")
    for k in (0, 1):
        x = w / 2 - bz - .42 - k * .26
        me.cyl((x, -h / 2 + chin * .45, -.01), (x, -h / 2 + chin * .45, .06), .08, .07, 8)
    for k in range(5):
        me.box(T((-w / 2 + bz + .12 + k * .14, -h / 2 + chin * .45, .0)), (.05, chin * .5, .03))
    # Vent slots on top (the camera looks down on them).
    me.use("beige_dark")
    for k in range(6):
        me.box(T((-w * .3 + k * w * .12, h / 2 + .005, -.22)), (w * .07, .02, .22))
    if broken:
        crack(me, gw, gh, gy)
    return me, (0.0, gy, gw, gh)


def panel(w, h):
    """A flat lacquer panel with a thin bezel and gold corner studs."""
    me = Mesh()
    bz = .1
    me.use("lacquer").box(T((0, 0, -.16)), (w, h, .32), bevel=.04)
    me.use("lacquer").box(T((0, 0, -.5)), (w * .55, h * .5, .4), bevel=.05)
    me.use("glass").box(T((0, 0, -.01)), (w - 2 * bz + .02, h - 2 * bz + .02, .04))
    me.use("gold")
    for sx in (-1, 1):
        for sy in (-1, 1):
            me.box(T((sx * (w / 2 - .05), sy * (h / 2 - .05), .01)), (.08, .08, .04))
    return me, (0.0, 0.0, w - 2 * bz, h - 2 * bz)


def crack(me, gw, gh, gy):
    """Shattered glass: a black hole with jagged glowing cracks out of it, some shards."""
    cx, cy = gw * .12, gy + gh * .1
    me.use("glass_shard").box(T((0, gy, .012)), (gw, gh, .02))
    me.use("soot").sphere(T((cx, cy, .03)) @ R(z=.4), (.3 * min(gw, gh), .22 * min(gw, gh), .03), 7, 3)
    me.use("glow_amber")
    for k in range(3):
        me.box(T((cx + random.uniform(-.12, .12), cy + random.uniform(-.1, .1), .06)) @ R(z=random.uniform(0, 3)), (.14, .04, .03))
    me.use("glow_crack")
    for k in range(9):
        a = k / 9 * math.tau + random.uniform(-.2, .2)
        r0 = .3 * min(gw, gh)
        ln = random.uniform(.35, .7) * max(gw, gh) * .5
        x0, y0 = cx + math.cos(a) * r0, cy + math.sin(a) * r0 * .8
        x1 = max(-gw / 2 + .05, min(gw / 2 - .05, x0 + math.cos(a) * ln))
        y1 = max(gy - gh / 2 + .05, min(gy + gh / 2 - .05, y0 + math.sin(a) * ln))
        mid = ((x0 + x1) / 2 + random.uniform(-.08, .08), (y0 + y1) / 2 + random.uniform(-.08, .08))
        for (ax, ay), (bx, by) in (((x0, y0), mid), (mid, (x1, y1))):
            dx, dy = bx - ax, by - ay
            ln2 = math.hypot(dx, dy)
            me.box(T(((ax + bx) / 2, (ay + by) / 2, .04)) @ R(z=math.atan2(dy, dx)), (ln2, .05, .02))
    me.use("glass_shard")
    for k in range(4):
        me.box(T((cx + random.uniform(-.3, .3), cy - .1 + random.uniform(-.2, .2), .08)) @ R(random.uniform(-.6, .6), random.uniform(-.6, .6), random.uniform(0, 3)),
               (.18, .12, .02))


def build_screens(root):
    order = 0
    info = []
    for r, yc in enumerate(ROWS):
        for c, uc in enumerate(COLS):
            kind = KINDS[r][c]
            w, h = COL_W[c], ROW_H[r]
            yaw = roll = 0.0
            dy = 0.0
            if c not in FACE_COLS:
                # Hand-stacked: the outer monitors a little smaller and a little askew.
                w, h = w * random.uniform(.9, .96), h * random.uniform(.88, .95)
                yaw, roll = random.uniform(-.05, .05), random.uniform(-.035, .035)
                dy = -(ROW_H[r] - h) / 2 + .02
            y = yc + dy
            m = arc_frame(uc, y, face_d(y), LEAN, yaw, roll)
            me, (fx, fy, fw, fh) = crt(w, h) if kind == "crt" else panel(w, h)
            ob = me.object(f"Screen_{order:02d}", root, m)
            face_quad("Face", ob, fw, fh, .035)
            ob.children[0].location = G2B.to_3x3() @ Vector((fx, fy, 0))
            node(f"Muzzle_{order:02d}", root, m @ T((fx, fy, .1)))
            info.append((order, r, c, kind, w, h, fw, fh, m @ Vector((fx, fy, .035))))
            order += 1
    # Blender suffixes the repeated names (Face.001 ...); the export below strips that, and
    # assets/bosses/ai_wall_import.gd undoes Godot's own renaming (Face2 ...) on import.
    return info


# --- The shell: plinth, backing, posts, towers, roof -------------------------------------------

def lift_eave(u, d):
    """The roof's corners sweep up, as on a shrine."""
    k = max(0.0, (abs(u) - (HALF_U - 3.0)) / 3.0)
    return 0.9 * k * k * max(0.0, 1.0 - (d + 1.6) / 3.0)


def build_shell(root):
    me = Mesh()
    segs = 36
    # The plinth: a stone step the whole length, a jade strip and a gold line on its lip.
    me.use("stone").sweep([(-.55, 0), (3.4, 0), (3.4, PLINTH_H), (-.35, PLINTH_H), (-.55, PLINTH_H - .2)],
                          -HALF_U, HALF_U, segs)
    me.use("stone_dark").sweep([(-.8, 0), (-.55, 0), (-.55, .25), (-.8, .2)], -HALF_U + .2, HALF_U - .2, segs)
    me.use("glow_jade").sweep([(-.6, .52), (-.54, .52), (-.54, .6), (-.6, .6)],
                              -HALF_U + .3, HALF_U - .3, segs)
    me.use("gold").sweep([(-.36, PLINTH_H - .02), (-.2, PLINTH_H - .02), (-.2, PLINTH_H + .03), (-.36, PLINTH_H + .03)],
                         -HALF_U + .3, HALF_U - .3, segs)
    # The backing behind the monitors: dark lacquer, leaning back with them.
    top = SCREENS_TOP + .25
    me.use("lacquer").sweep([(face_d(PLINTH_H) + .35, PLINTH_H), (3.3, PLINTH_H), (3.3, top), (face_d(top) + .35, top)],
                            -SCREENS_W / 2 - .2, SCREENS_W / 2 + .2, segs)
    # Posts between the column groups: red lacquer with gold caps, leaning with the face.
    cu, _ = COLS, None
    for i, gap in enumerate(COL_GAP):
        u = COLS[i] + COL_W[i] / 2 + gap / 2
        wide = gap > .2
        pw = .3 if wide else .1
        y0, y1 = PLINTH_H, SCREENS_TOP + .1
        a, b = arc_p(u, y0, face_d(y0) + .1), arc_p(u, y1, face_d(y1) + .1)
        if wide:
            me.use("lacquer_red").cyl(a, b, pw / 2, pw / 2, 6)
            me.use("gold").cyl(b, b + Vector((0, .12, 0)), pw / 2 + .04, pw / 2 + .04, 6)
            me.use("gold").cyl(a, a + Vector((0, .1, 0)), pw / 2 + .04, pw / 2 + .04, 6)
    # A red lintel above the top row and a gold line along it.
    y = SCREENS_TOP + .18
    me.use("lacquer_red").sweep([(face_d(y) - .05, y - .14), (face_d(y) + .4, y - .14), (face_d(y) + .4, y + .22), (face_d(y) - .05, y + .22)],
                                -SCREENS_W / 2 - .2, SCREENS_W / 2 + .2, segs)
    # The towers either side: dark lacquer racks with beige drive bays.
    for s in (-1, 1):
        u = s * TOWER_U
        f = arc_frame(u, 0, 0)
        hgt = 8.6
        me.use("lacquer").box(f @ T((0, PLINTH_H + (hgt - PLINTH_H) / 2, -1.45)), (TOWER_W, hgt - PLINTH_H, 2.9), bevel=.06)
        me.use("lacquer_red")
        for x in (-1, 1):
            me.box(f @ T((x * (TOWER_W / 2 - .06), PLINTH_H + (hgt - PLINTH_H) / 2, .02)), (.16, hgt - PLINTH_H, .14))
        me.use("gold")
        for yy in (PLINTH_H + .05, hgt - .05):
            me.box(f @ T((0, yy, .04)), (TOWER_W + .02, .08, .12))
        # Drive bays with lights, between the side screen and the fan.
        for k in range(4):
            yy = 4.05 + k * .36
            me.use("beige").box(f @ T((0, yy, -.02)), (TOWER_W - .42, .3, .2), bevel=.03)
            me.use("glow_jade" if (k + (s > 0)) % 2 else "glow_amber").box(f @ T((TOWER_W / 2 - .38, yy, .09)), (.1, .08, .04))
            me.use("lacquer").box(f @ T((-.2, yy, .085)), (.7, .04, .02))
        # The fan's square frame (the fan itself is Part_fan_*).
        me.use("lacquer_red").box(f @ T((0, 6.55, -.06)), (TOWER_W - .2, 1.75, .2), bevel=.04)
        # The tower cap: a red two-tier shrine roof with a gold finial.
        for tier, (yb, ww, hh) in enumerate(((hgt, 2.9, .55), (hgt + .75, 1.9, .5))):
            c = f @ T((0, yb, -1.45))
            me.use("lacquer").box(c @ T((0, .1, 0)), (ww - .9, .3, ww * .9), bevel=.03)
            me.use("red_cap").frustum(c @ T((0, .2, 0)) @ R(x=math.pi / 2), ww, ww * 1.25, .25, .25, hh, z0=0)
            me.use("gold").box(c @ T((0, .2, 0)), (ww + .02, .07, ww * 1.25 + .02))
        tip = f @ Vector((0, hgt + 1.45, -1.45))
        me.use("gold").cyl(tip, tip + Vector((0, .55, 0)), .1, .03, 8)
        me.use("gold").sphere(T(tip + Vector((0, .25, 0))), (.16, .16, .16), 8, 5)
    # The main roof over the monitors: dark tiles from a red fascia up to a ridge,
    # its corners swept up.
    eave = EAVE_Y
    me.use("lacquer_red").sweep([(-.75, eave - .35), (-.1, eave - .35), (-.1, eave + .1), (-.75, eave + .1)],
                                -TOWER_U + TOWER_W / 2, TOWER_U - TOWER_W / 2, segs, lift_eave)
    me.use("gold").sweep([(-.8, eave - .12), (-.73, eave - .12), (-.73, eave - .02), (-.8, eave - .02)],
                         -TOWER_U + TOWER_W / 2, TOWER_U - TOWER_W / 2, segs, lift_eave)
    roof_u = TOWER_U - TOWER_W / 2 + .1
    me.use("tile").sweep([(-1.3, eave + .05), (-.6, eave + .4), (1.3, eave + 1.25), (3.4, eave + .55),
                          (3.4, eave + .25), (1.3, eave + .95), (-.6, eave + .12), (-1.3, eave - .15)],
                         -roof_u, roof_u, segs, lift_eave)
    # Tile ribs down the front slope.
    me.use("tile")
    n = int(2 * roof_u / .55)
    for k in range(n + 1):
        u = -roof_u + .15 + k * (2 * roof_u - .3) / n
        pts = [arc_p(u, eave + .08 + lift_eave(u, -1.25) + .05, -1.25), arc_p(u, eave + .44 + lift_eave(u, -.6), -.58),
               arc_p(u, eave + 1.3 + lift_eave(u, 1.25), 1.25)]
        me.tube_path(pts[:1] + pts[1:], .08, 5)
    # The ridge: red with gold, curling up at the ends like a shrine's ridge beasts.
    me.use("red_cap").sweep([(1.05, eave + 1.2), (1.55, eave + 1.2), (1.55, eave + 1.55), (1.05, eave + 1.55)],
                            -roof_u + .3, roof_u - .3, segs)
    me.use("gold").sweep([(1.0, eave + 1.5), (1.6, eave + 1.5), (1.6, eave + 1.6), (1.0, eave + 1.6)],
                         -roof_u + .3, roof_u - .3, segs)
    for s in (-1, 1):
        u = s * (roof_u - .3)
        base = arc_p(u, eave + 1.4, 1.3)
        out = arc_p(u + s * .5, eave + 1.9, 1.3)
        curl = arc_p(u + s * .2, eave + 2.4, 1.3)
        tipp = arc_p(u - s * .15, eave + 2.15, 1.3)
        me.use("red_cap").tube_path([base, out, curl, tipp], .2, 8, lambda t: 1.0 - .6 * t)
    # A plaque at the middle of the fascia: red board, gold border, a jade eye.
    f = arc_frame(0, eave + .05, -.85, math.radians(8))
    me.use("gold").box(f @ T((0, 0, 0)), (2.3, 1.0, .12), bevel=.04)
    me.use("lacquer_red").box(f @ T((0, 0, .05)), (2.05, .78, .1))
    me.use("glow_jade").sphere(f @ T((0, 0, .1)), (.26, .26, .08), 12, 6)
    me.use("ink").sphere(f @ T((0, 0, .16)), (.1, .1, .04), 10, 5)
    # Sockets: gold flanges with dark mouths, on the plinth's face.
    sockets = []
    for i, u in enumerate((-6.6, -2.2, 2.2, 6.6)):
        f = arc_frame(u, .36, -.55)
        me.use("gold").cyl(f @ Vector((0, 0, -.02)), f @ Vector((0, 0, .08)), .34, .34, 8)
        me.use("ink").cyl(f @ Vector((0, 0, .07)), f @ Vector((0, 0, .1)), .24, .24, 8)
        sockets.append(f)
    return me.object("Shell", root), sockets


# --- Cables, papers, bonsai -----------------------------------------------------------------------

def build_cables(root, sockets):
    me = Mesh()
    # Stubs out of each socket: thick cables over the plinth's foot, onto the floor.
    for i, f in enumerate(sockets):
        a = f @ Vector((0, 0, .05))
        pts = [a, f @ Vector((0, -.02, .4)), f @ Vector((0, -.1, .75)), f @ Vector((0, -.16, 1.2)), f @ Vector((0, -.16, 1.6))]
        me.use("cable").tube_path(pts, .2, 10)
        me.use("gold").cyl(f @ Vector((0, -.14, 1.45)), f @ Vector((0, -.14, 1.7)), .25, .25, 10)
        me.use("cable_jade").cyl(f @ Vector((0, -.15, 1.0)), f @ Vector((0, -.15, 1.1)), .22, .22, 10)
    # Vines: cables hanging from the eave down the wide posts, and swagged across the towers.
    for i, gap in enumerate(COL_GAP):
        if gap < .2:
            continue
        u = COLS[i] + COL_W[i] / 2 + gap / 2
        s = 1 if u > 0 else -1
        pts = [arc_p(u, EAVE_Y - .2, -.2), arc_p(u + .15 * s, EAVE_Y - 1.4, face_d(EAVE_Y - 1.4) - .12),
               arc_p(u - .1 * s, 5.5, face_d(5.5) - .1), arc_p(u + .12 * s, 3.4, face_d(3.4) - .12),
               arc_p(u, 1.3, face_d(1.3) - .15), arc_p(u + .3 * s, PLINTH_H + .1, -.25), arc_p(u + .5 * s, .4, -.75),
               arc_p(u + .8 * s, .12, -1.2)]
        me.use("cable" if i % 2 else "cable_jade").tube_path(pts, .11, 7)
    for s in (-1, 1):
        u = s * TOWER_U
        # A swag across the tower front, under the fan.
        pts = [arc_p(u - TOWER_W / 2 + .1, 5.7, -.15), arc_p(u, 5.25, -.3), arc_p(u + TOWER_W / 2 - .1, 5.7, -.15)]
        me.use("cable").tube_path(pts, .09, 6)
        # Cables off the far side of each tower, down to the floor and away.
        o = s * (TOWER_U + TOWER_W / 2 + .1)
        pts = [arc_p(o, 7.8, -.0), arc_p(o + .3 * s, 5.0, .2), arc_p(o + .2 * s, 2.0, .3), arc_p(o + .5 * s, PLINTH_H + .05, .5),
               arc_p(o + 1.2 * s, .17, .4), arc_p(o + 2.2 * s, .17, -.3)]
        me.use("cable_jade").tube_path(pts, .16, 8)
        pts = [arc_p(o, 6.6, 1.0), arc_p(o + .35 * s, 4.0, 1.4), arc_p(o + .3 * s, 1.0, 1.6), arc_p(o + 1.0 * s, .2, 1.8),
               arc_p(o + 2.0 * s, .2, 2.4)]
        me.use("cable").tube_path(pts, .2, 8)
    # Cables spilling over the roof's ridge at the back.
    for u in (-6.0, -1.3, 3.2, 7.4):
        pts = [arc_p(u, EAVE_Y + 1.55, 1.3), arc_p(u + .4, EAVE_Y + 1.0, 2.6), arc_p(u + .5, 6.0, 3.6), arc_p(u + .7, .14, 3.8)]
        me.use("cable").tube_path(pts, .13, 6)
    return me.object("Cables", root)


def build_trim(root):
    me = Mesh()
    # Talismans hang from the fascia over the posts and the outer monitors (never over the face).
    spots = []
    for c in (0, 1, 5, 6):
        spots += [COLS[c] - COL_W[c] * .28, COLS[c] + COL_W[c] * .28]
    for c in (2, 4):
        spots.append(COLS[c] + (-1 if c == 2 else 1) * COL_W[c] * .5)
    for u in spots:
        L = random.uniform(.6, .8)
        y = EAVE_Y - .35 + lift_eave(u, -.6)
        f = arc_frame(u, y, -.62, math.radians(4), roll=random.uniform(-.1, .1))
        me.use("paper").box(f @ T((0, -L / 2, 0)), (.26, L, .02))
        me.use("seal").box(f @ T((0, -L * .3, .015)), (.14, .14, .01))
        me.use("ink").box(f @ T((0, -L * .65, .015)), (.04, L * .45, .01))
    # Talismans slapped on the CRT casings and the towers.
    for u, y, rot in ((COLS[0] - .7, 6.4, .2), (COLS[6] + .6, 3.0, -.25), (COLS[1] + .9, 1.6, .1), (COLS[5] - .9, 5.95, -.15),
                      (-TOWER_U + .55, 2.0, .15), (TOWER_U - .55, 7.7, -.1)):
        f = arc_frame(u, y, face_d(y) - .05, LEAN, roll=rot)
        if abs(u) > SCREENS_W / 2:
            f = arc_frame(u, y, -.1, 0, roll=rot)
        me.use("paper").box(f @ T((0, 0, .02)), (.28, .7, .02))
        me.use("seal").box(f @ T((0, .12, .035)), (.15, .15, .01))
        me.use("ink").box(f @ T((0, -.15, .035)), (.04, .3, .01))
    # A bonsai pine growing out of a vent high on the left tower's outer side, leaning
    # out over the edge like a cliff pine (top and front: where the camera sees it).
    f = arc_frame(-TOWER_U - TOWER_W / 2, 7.35, .5)
    me.use("beige_dark").box(f @ T((-.12, 0, 0)), (.3, .6, 1.0), bevel=.04)
    me.use("lacquer")
    for k in range(4):
        me.box(f @ T((-.27, -.2 + k * .13, 0)), (.02, .06, .8))
    trunk = [f @ Vector((-.2, 0, 0)), f @ Vector((-.7, .35, .1)), f @ Vector((-.9, .9, .3)), f @ Vector((-1.4, 1.2, .45)),
             f @ Vector((-1.9, 1.05, .55))]
    me.use("bark").tube_path(trunk, .13, 7, lambda t: 1.0 - .55 * t)
    me.use("bark").tube_path([f @ Vector((-.85, .8, .28)), f @ Vector((-.5, 1.3, .5)), f @ Vector((-.3, 1.55, .75))], .06, 6)
    me.use("leaf")
    for p, r in (((-1.95, 1.2, .55), (.6, .2, .5)), ((-.3, 1.65, .75), (.5, .18, .42)), ((-1.2, 1.45, .2), (.45, .17, .4)),
                 ((-.75, .55, .55), (.32, .13, .3))):
        me.sphere(f @ T(p), r, 10, 5)
    return me.object("Trim", root)


# --- The breakable parts ----------------------------------------------------------------------------

def fan_housing(broken):
    me = Mesh()
    r = .72
    me.use("beige").ring(Matrix(), r, r + .12, -.14, .1, 20)
    me.use("ink").cyl((0, 0, -.13), (0, 0, -.09), r + .02, r + .02, 20)   # the dark back of the throat
    me.use("gold")
    for a in (math.pi / 4, -math.pi / 4):
        me.box(R(z=a) @ T((0, 0, .18)), (2 * r + .1, .06, .05))
    me.cyl((0, 0, .1), (0, 0, .2), .14, .14, 10)
    if broken:
        me.use("soot").sphere(T((.35, .3, .1)), (.4, .3, .05), 9, 4)
        me.use("glow_amber").box(T((.3, .2, .14)) @ R(z=.5), (.16, .05, .03))
        me.use("glow_amber").box(T((.42, .36, .14)) @ R(z=-.7), (.12, .05, .03))
        me.use("gold").box(T((.4, -.45, .3)) @ R(.5, .3, .9), (.8, .06, .05))
    return me


def fan_blades(broken):
    me = Mesh()
    me.use("ink").cyl((0, 0, -.05), (0, 0, .09), .2, .18, 10)
    me.use("glow_jade").cyl((0, 0, .09), (0, 0, .11), .1, .1, 8)
    n = 5
    for k in range(n):
        if broken and k == 2:
            continue
        a = k / n * math.tau
        bend = R(.0, .0, .0)
        if broken:
            bend = R(random.uniform(-.6, .6), random.uniform(-.4, .4), 0)
        me.use("beige").box(R(z=a) @ bend @ T((.4, 0, 0)) @ R(x=.45), (.52, .3, .04))
    return me


def build_fans(root):
    for s, name in ((-1, "Part_fan_l"), (1, "Part_fan_r")):
        f = arc_frame(s * TOWER_U, 6.55, -.15)
        part = node(name, root, f)
        intact = fan_housing(False).object("Intact", part)
        fan_blades(False).object("Blades", intact)
        broken = fan_housing(True).object("Broken", part)
        fan_blades(True).object("BentBlades", broken, R(z=.3))


def build_antenna(root):
    base_y = EAVE_Y + 1.6
    f = arc_frame(0, base_y, 1.3)
    part = node("Part_antenna", root, f)
    for name, broken in (("Intact", False), ("Broken", True)):
        me = Mesh()
        me.use("gold").cyl((0, 0, 0), (0, .25, 0), .38, .3, 10)
        h = 1.35 if broken else 2.5
        me.use("lacquer_red").cyl((0, .2, 0), (0, h, 0), .12, .09, 8)
        for y in (.9, 1.25 if broken else 1.9):
            me.use("gold").cyl((0, y, 0), (0, y + .08, 0), .15, .15, 8)
        if not broken:
            # Crossbars with dangling talismans, a little dish facing the arena, a jade orb.
            for y, w in ((1.75, 1.6), (2.2, 1.0)):
                me.use("gold").box(T((0, y, 0)), (w, .07, .07))
                for sx in (-1, 1):
                    me.use("paper").box(T((sx * w / 2, y - .32, 0)), (.16, .5, .02))
                    me.use("seal").box(T((sx * w / 2, y - .24, .015)), (.1, .1, .01))
            me.use("beige").sphere(T((0, 1.2, .25)) @ R(x=-.3), (.6, .6, .18), 14, 5)
            me.use("gold").cyl((0, 1.2, .25), (0, 1.32, .75), .04, .03, 6)
            me.use("glow_jade").sphere(T((0, 2.65, 0)), (.24, .24, .24), 12, 7)
        else:
            # Snapped: a jagged stump, the top bent over and hanging down the back of the roof.
            me.use("soot").box(T((0, h + .02, 0)) @ R(.3, 0, .4), (.24, .1, .2))
            top = [Vector((0, h + .02, .05)), Vector((.25, h + .45, .5)), Vector((.5, h + .3, 1.1)), Vector((.6, h - .3, 1.5))]
            me.use("lacquer_red").tube_path(top, .08, 7)
            me.use("beige").sphere(T((-.4, .45, .5)) @ R(1.1, .3, .4), (.55, .55, .14), 14, 5)
            me.use("ink").sphere(T((.62, h - .5, 1.55)), (.2, .2, .2), 10, 6)
            me.use("paper").box(T((.55, h - .1, 1.3)) @ R(.2, .3, .5), (.16, .5, .02))
            me.use("gold").box(T((-.5, .3, -.3)) @ R(0, .4, .2), (1.0, .07, .07))
        me.object(name, part)


def build_side_screens(root):
    for s, name in ((-1, "Part_screen_l"), (1, "Part_screen_r")):
        f = arc_frame(s * TOWER_U, 2.55, -.25, math.radians(8))
        part = node(name, root, f)
        for nm, broken in (("Intact", False), ("Broken", True)):
            me, (fx, fy, fw, fh) = crt(1.75, 1.5, broken)
            if not broken:
                me.use("glow_jade").box(T((fx, fy, .02)), (fw * .92, fh * .9, .02))
                me.use("glass")
                for k in range(4):
                    me.box(T((fx - fw * .12, fy + fh * (.3 - k * .18), .035)), (fw * (.6 - .1 * (k % 2)), .06, .01))
            m = Matrix()
            if broken:
                m = T((.04, -.06, -.04)) @ R(.08, -.06, -.07)
            me.object(nm, part, m)


# --- Build, check, export ------------------------------------------------------------------------

root = node("AiWall")
screens = build_screens(root)
shell, sockets = build_shell(root)
for i, f in enumerate(sockets):
    node(f"Socket_{i}", root, f @ T((0, 0, .1)))
build_cables(root, sockets)
build_trim(root)
build_fans(root)
build_antenna(root)
build_side_screens(root)
bpy.context.view_layer.update()

# Blender needs unique object names; glTF does not. Rename the screens' faces and the
# parts' children after export by writing the node names straight into the glb (below).
total, per = K.count_tris(root)
print(f"[ai_wall] {total} triangles in {sum(1 for o in root.children_recursive if o.type == 'MESH')} meshes")
dg = bpy.context.evaluated_depsgraph_get()
pts = [B2G @ (o.matrix_world @ v.co) for o in root.children_recursive if o.type == "MESH" for v in o.data.vertices]
lo = Vector([min(p[i] for p in pts) for i in range(3)])
hi = Vector([max(p[i] for p in pts) for i in range(3)])
print(f"[ai_wall] bounds x {lo.x:.2f}..{hi.x:.2f}  y {lo.y:.2f}..{hi.y:.2f}  z {lo.z:.2f}..{hi.z:.2f}")
print(f"[ai_wall] arc length of the screens {SCREENS_W:.2f}, overall {2 * HALF_U:.2f}, screens top {SCREENS_TOP:.2f}")
for o in screens:
    p = o[8]
    print(f"[ai_wall] Screen_{o[0]:02d} row {o[1]} col {o[2]} {o[3]:5s} {o[4]:.2f}x{o[5]:.2f} face {o[6]:.2f}x{o[7]:.2f} at ({p.x:.2f}, {p.y:.2f}, {p.z:.2f})")

K.select_tree(root)
os.makedirs(DESTINATION.parent, exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=str(DESTINATION), export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
    export_materials="EXPORT", export_texcoords=True, export_normals=True, export_tangents=False,
    export_vertex_color="NONE", export_animations=False, export_skins=False, export_morph=False,
    export_extras=False, export_cameras=False, export_lights=False)
bpy.ops.object.select_all(action="DESELECT")

# Fix the names Blender had to make unique (Face.001, Intact.001, ...) inside the .glb.
import json
import re
import struct

data = DESTINATION.read_bytes()
magic, version, length = struct.unpack_from("<III", data, 0)
jlen, jtype = struct.unpack_from("<II", data, 12)
gltf = json.loads(data[20:20 + jlen])
for n in gltf["nodes"]:
    n["name"] = re.sub(r"\.\d{3}$", "", n["name"])
js = json.dumps(gltf, separators=(",", ":")).encode()
js += b" " * ((4 - len(js) % 4) % 4)
rest = data[20 + jlen:]
out = struct.pack("<III", magic, version, 12 + 8 + len(js) + len(rest)) + struct.pack("<II", len(js), jtype) + js + rest
DESTINATION.write_bytes(out)
print(f"[ai_wall] exported {DESTINATION} ({len(out) / 1024:.0f} KB)")

if SAVE_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "ai_wall.blend"))
