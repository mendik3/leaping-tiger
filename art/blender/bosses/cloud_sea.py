"""The Sea of Clouds (cloud_sea), the Pearl Dragon's arena: its set pieces.

    blender -b --python art/blender/bosses/cloud_sea.py              # -> assets/arenas/cloud_sea/*.glb
    blender -b --python art/blender/bosses/cloud_sea.py -- --blend   # also saves art/blender/bosses/cloud_sea.blend

Space: the game's metres, Y up, the floor's top at y = 0 (the sim's floor), the main floor's
centre at the origin. Everything walkable is the flat top at y = 0; the billows are below it and
never reach past a piece's radius, so what looks like floor is floor.

    floor.glb    CloudSea
                   core                    packed cloud out to RINGS[0]
                   rim_1_00 .. rim_1_11    the ring RINGS[0]..RINGS[1] in 12 sectors
                   rim_2_00 .. rim_2_11    the outer ring RINGS[1]..RINGS[2] in 12 sectors
                                           (sector k spans 30k..30(k+1) degrees, from +X toward -Z)
                 Drop rim_2 sectors at 2/3 of the Boss's health and rim_1 at 1/3 (the Crumbling rim).
                 Each ring has its own billows under its outer edge, so a crumbled rim still looks finished.
    drift_0.glb  DriftCloud0, radius DRIFT_R[0]: a flat island, origin at the centre of its top
    drift_1.glb  DriftCloud1, radius DRIFT_R[1]
    drift_2.glb  DriftCloud2, radius DRIFT_R[2]
                 Each trails a flat xiangyun curl of puffs toward its +Z (turn it so +Z points away from where it drifts).
"""
import random
import sys
from math import atan2, cos, radians, sin, sqrt, tau, pi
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
from dragon_kit import Mesh, ell, flat

OUT = ROOT / "assets" / "arenas" / "cloud_sea"
RINGS = [13.0, 14.5, 16.0]
SECTORS = 12
DRIFT_R = [4.0, 3.4, 3.0]
SAVE_BLEND = "--blend" in sys.argv

# cloud_edge: the ink-wash band drawn along every piece's outer edge on its top; cloud_ink: the lip
# rolling down from it. Together they are the line where you fall off. cloud_edge_soft: the faint
# seam line between the floor's rings (see top()).
PALETTE = {"cloud": ("efe7d8", .95), "cloud_shade": ("a29dcc", .95), "cloud_deep": ("6a65a6", .95),
           "cloud_edge": ("4c4898", .95), "cloud_edge_soft": ("c3bee0", .95), "cloud_ink": ("2a2862", .95),
           "swirl": ("b9aed3", .9), "swirl_gold": ("e3c27a", .8)}

K.reset()
K.clear_mats()
scene = bpy.context.scene
D.MATERIALS.update({k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()})


SCALLOP = 0.24


def scallops(r):
    return max(6, round(tau * r / 1.8))


def scallop(a, r):
    """How far a cloud's edge dips in at angle a (0 at each puff's middle, SCALLOP between)."""
    return SCALLOP * sin(a * scallops(r) / 2) ** 2


COVER_LIFT = 0.02


def top(m, r0, r1, a0, a1, edge_dark=0.6, segs_per_rad=10, rings=None):
    """The flat walkable top: an annular sector (a disc when r0 = 0) at y = 0, with a rounded lip
    rolling down at its outer edge. The outer edge_dark metres of the top are an ink-wash band
    (cloud_edge; still floor: it is the edge's drawn line) and the lip below it is cloud_ink.
    Every piece has that bold edge. A ring (r0 > 0) also carries a thin cream cover, COVER_LIFT
    above the floor, reaching in over the edge band of the piece inside it, with a faint line
    (cloud_edge_soft) where the two meet: while the ring is there the seam is only that faint
    line, and when the ring crumbles away the cover goes with it and the inner piece's bold
    edge shows. Returns {vertex: tone}."""
    bm = m.bm
    n = max(3, int((a1 - a0) * segs_per_rad * (1 + r1 / 8)), int((a1 - a0) / tau * scallops(r1) * 8))
    radii = rings or ([r0] if r0 > 0 else []) + [r0 + (r1 - r0) * t for t in (0.35, 0.7)] + [r1 - edge_dark, r1 - 0.12]
    radii = sorted(set(round(r, 3) for r in radii if r0 <= r <= r1
                       and not (r1 - edge_dark - SCALLOP - 0.1 < r < r1 - edge_dark - 1e-6)))   # no folds at the dips
    # The profile from the inside out: (radius, height, whose scallop it follows, the colour of the face to the next row)
    profile = []
    if r0 > 0:
        profile += [(r0 - edge_dark - 0.17, COVER_LIFT, "inner", "cloud"), (r0 - 0.14, COVER_LIFT, "inner", "cloud_edge_soft"),
                    (r0, COVER_LIFT, "inner", "cloud")]
    for r in radii:
        if r > 0:
            band = r >= r1 - edge_dark - 1e-6
            profile.append((r, 0.0, "outer" if band else None, "cloud_edge" if band else "cloud"))
    profile[-1] = (*profile[-1][:3], "cloud_ink")
    for bnd in (radians(35), radians(65), radians(90)):
        profile.append((r1 - 0.12 + 0.12 * sin(bnd), -0.12 + 0.12 * cos(bnd), "outer", "cloud_ink"))
    profile.append((r1 - 0.02, -0.32, "outer", "cloud_ink"))
    tone = {}
    rows = []
    centre = None
    if r0 <= 0:
        centre = bm.verts.new((0, 0, 0))
        tone[centre] = 1.0
    for r, y, follows, _ in profile:
        row = []
        for i in range(n + 1):
            a = a0 + (a1 - a0) * i / n
            rr = r
            if follows == "outer":
                rr = r - scallop(a, r1)          # the soft scalloped edge of a cloud
            elif follows == "inner":
                rr = r - scallop(a, r0)          # ... and of the piece inside this one
            v = bm.verts.new((rr * cos(a), y, -rr * sin(a)))
            tone[v] = 1.0
            row.append(v)
        rows.append(row)
    if centre is not None:
        for i in range(n):
            f = bm.faces.new((centre, rows[0][i + 1], rows[0][i]))
            f.material_index = m.idx("cloud")
    for ra, rb, (_, _, _, colour) in zip(rows, rows[1:], profile):
        kind = m.idx(colour)
        for i in range(n):
            f = bm.faces.new((ra[i], ra[i + 1], rb[i + 1], rb[i]))
            f.material_index = kind
    # close the underside roughly (never seen: the billows hide it)
    under = [bm.verts.new((rows[-1][i].co.x * 0.97, -0.34, rows[-1][i].co.z * 0.97)) for i in range(n + 1)]
    for i in range(n):
        f = bm.faces.new((rows[-1][i], rows[-1][i + 1], under[i + 1], under[i]))
        f.material_index = m.idx("cloud_ink")
    return tone


def billows(m, r0, r1, a0, a1, rnd, deep=1.0, bottom=True):
    """Puffs under the outer edge (never past r1) and, for wide pieces, a lumpy belly below."""
    span = (a1 - a0) * r1
    pr = 0.85
    k = max(2, int(span / (pr * 1.25)))
    for i in range(k):
        a = a0 + (a1 - a0) * (i + 0.5) / k + rnd.uniform(-0.02, 0.02)
        rr = pr * rnd.uniform(0.85, 1.1)
        c = Vector(((r1 - rr) * cos(a), -0.32 - rr * 0.45, -(r1 - rr) * sin(a)))
        m.add("cloud_shade", lambda bm, c=c, rr=rr: ell(bm, c, (rr, rr * 0.6, rr), segs=10, rings=6))
        if bottom:
            r2 = rr * rnd.uniform(1.05, 1.35)
            c2 = Vector(((r1 - r2 * 1.3) * cos(a + 0.5 * (a1 - a0) / k), -0.9 - r2 * 0.4 * deep,
                         -(r1 - r2 * 1.3) * sin(a + 0.5 * (a1 - a0) / k)))
            m.add("cloud_deep", lambda bm, c=c2, rr=r2: ell(bm, c, (rr, rr * 0.7, rr), segs=10, rings=6))


def swirl(m, centre, size, turn, colour="swirl", width=0.16, mirror=1):
    """A xiangyun (auspicious cloud) curl drawn flat on the floor: a big curl and a smaller
    one joined along the bottom, and a tapering tail trailing off from the join."""
    cx, cz = centre[0], centre[2]
    rot = Matrix.Rotation(turn, 3, "Y")
    def r_(x, y):
        q = rot @ Vector((mirror * x, 0, -y))
        return Vector((cx + q.x, 0.012, cz + q.z))
    pts = []
    n = 20
    for i in range(n + 1):                      # the big curl, from its eye out to the bottom
        t = i / n
        ang = -pi/2 - (1 - t) * 1.2 * tau
        r = 0.7 * size * (0.18 + 0.82 * t)
        pts.append(r_(-0.7*size + r*cos(ang), r*sin(ang)))
    for i in range(1, n + 1):                   # along the bottom and into the small curl
        u = i / n
        ang = -pi/2 + u * 1.15 * tau
        r = 0.48 * size * (1 - 0.8 * u)
        pts.append(r_(0.5*size + r*cos(ang), -0.22*size + r*sin(ang)))
    k = len(pts)
    widths = [width * (0.3 + 0.7 * min(1, i / 5)) * (0.3 + 0.7 * min(1, (k - 1 - i) / 6)) for i in range(k)]
    m.add(colour, lambda bm: K.ribbon(bm, pts, widths, normal_hint=(0, 1, 0), thick=0.01))
    tail = [r_(0.15*size, -0.7*size), r_(-0.5*size, -1.12*size), r_(-1.3*size, -1.3*size), r_(-2.1*size, -1.22*size)]
    m.add(colour, lambda bm: K.ribbon(bm, tail, [width*0.9, width*0.75, width*0.5, width*0.15], normal_hint=(0, 1, 0), thick=0.01))


def finish(m, name, tone, parent=None, smooth=True):
    ob = m.obj(name, smooth=smooth)
    K.bake_ao([ob], rays=6, dist=0.6, floor=0.85)
    col = ob.data.color_attributes["Col"]
    for i, t in tone.items():
        r, g, b, a = col.data[i].color
        col.data[i].color = (r * t, g * t, b * t, a)
    D.paint(ob, rough=0.95)       # every colour in the vertex colour: one surface per piece
    if parent is not None:
        ob.parent = parent
    return ob


def tone_index(m, tone):
    m.bm.verts.index_update()
    return {v.index: t for v, t in tone.items()}


def floor():
    rnd = random.Random(16)
    root = bpy.data.objects.new("CloudSea", None)
    scene.collection.objects.link(root)
    m = Mesh()
    tone = top(m, 0, RINGS[0], 0, tau, rings=[2.5, 5.5, 8.5, 11.0, RINGS[0] - 0.6])
    # The core's belly: big lumps below, so the floor floats.
    for i in range(26):
        a = rnd.uniform(0, tau)
        r = rnd.uniform(0, RINGS[0] - 3.5)
        rr = rnd.uniform(2.2, 3.4)
        c = Vector((r * cos(a), -1.3 - rr * 0.5, -r * sin(a)))
        m.add("cloud_deep" if i % 3 == 0 else "cloud_shade", lambda bm, c=c, rr=rr: ell(bm, c, (rr, rr * 0.55, rr), segs=12, rings=7))
    # Curls drawn on the floor: one big pair in the middle, smaller ones round.
    swirl(m, (-1.6, 0, 0.9), 1.5, 0.0, mirror=1, width=0.24)
    swirl(m, (1.6, 0, -0.9), 1.5, pi, mirror=1, width=0.24)
    for k in range(6):
        a = k * tau / 6 + 0.5
        swirl(m, (8.6 * cos(a), 0, -8.6 * sin(a)), 0.85, -a + pi, mirror=1 if k % 2 else -1, width=0.15)
    tidx = tone_index(m, tone)
    core = finish(m, "core", tidx, root)
    for ring in (1, 2):
        r0, r1 = RINGS[ring - 1], RINGS[ring]
        for s in range(SECTORS):
            a0, a1 = s * tau / SECTORS, (s + 1) * tau / SECTORS
            m = Mesh()
            tone = top(m, r0, r1, a0, a1)
            billows(m, r0, r1, a0, a1, rnd, deep=1.0 if ring == 2 else 0.7)
            if ring == 2 and s % 2 == 0:
                mid = (a0 + a1) / 2
                swirl(m, ((r0 + 0.6) * cos(mid), 0, -(r0 + 0.6) * sin(mid)), 0.3, -mid + pi / 2, width=0.09,
                      mirror=1 if s % 4 else -1)
            finish(m, f"rim_{ring}_{s:02d}", tone_index(m, tone), root)
    return root


def drift(k):
    rnd = random.Random(100 + k)
    R = DRIFT_R[k]
    root = bpy.data.objects.new(f"DriftCloud{k}", None)
    scene.collection.objects.link(root)
    m = Mesh()
    tone = top(m, 0, R, 0, tau, rings=[R * 0.4, R * 0.75, R - 0.6])
    billows(m, 0, R, 0, tau, rnd, deep=1.2)
    for i in range(5):
        rr = rnd.uniform(1.0, 1.6) * R / 3.4
        a = rnd.uniform(0, tau)
        c = Vector((R * 0.35 * cos(a), -1.2 - rr * 0.4, -R * 0.35 * sin(a)))
        m.add("cloud_shade", lambda bm, c=c, rr=rr: ell(bm, c, (rr, rr * 0.6, rr), segs=12, rings=7))
    # A trailing tail (+Z): a xiangyun curl, a flat spiral of overlapping puffs that leaves the rim
    # and winds inward on itself, shrinking. A curl reads as cloud from the boss camera; straight
    # wisps or a comma with a round end read as legs or feet. Its top stays well under the floor's
    # top and its colours are the dark underside's, so it is never mistaken for floor.
    side = 1 if k % 2 else -1
    sc = R / 3.4
    cx, cz, r_sp = side * 0.9 * sc, R + 0.55 * sc, 1.05 * sc
    n = 11
    for i in range(n):
        t = i / (n - 1)
        th = atan2(-cz, -cx) + side * 1.6 * pi * t     # from the cloud's side of the curl, winding round
        rad = r_sp * (1 - 0.72 * t)
        c = Vector((cx + rad * cos(th), -0.42 - 0.05 * t, cz + rad * sin(th)))
        rr = 0.62 * sc * (1 - 0.55 * t)
        m.add("cloud_shade" if i % 3 != 2 else "cloud_deep",
              lambda bm, c=c, rr=rr: ell(bm, c, (rr, rr * 0.38, rr), segs=12, rings=6))
    swirl(m, (-R * 0.3, 0, 0.1), R * 0.3, k * 1.7, mirror=1 if k % 2 else -1, width=0.16)
    finish(m, f"drift_{k}_mesh", tone_index(m, tone), root)
    return root


def export_root(root, name):
    bpy.ops.object.select_all(action="DESELECT")
    stack = [root]
    while stack:
        o = stack.pop()
        o.select_set(True)
        stack.extend(o.children)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_texcoords=False, export_tangents=False,
                              export_vertex_color="ACTIVE", export_animations=False, export_cameras=False,
                              export_lights=False)
    tri = sum(K.tris(o) for o in root.children_recursive if o.type == "MESH")
    surf = sum(len(o.data.materials) for o in root.children_recursive if o.type == "MESH")
    print(f"cloud_sea/{name}.glb: {tri} triangles, {surf} surfaces")


f = floor()
export_root(f, "floor")
drifts = [drift(k) for k in range(3)]
for k, d in enumerate(drifts):
    export_root(d, f"drift_{k}")
if SAVE_BLEND:
    for k, d in enumerate(drifts):
        d.location = K.to_b(Vector((24 * cos(k * 2.1), 0, 24 * sin(k * 2.1))))
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "cloud_sea.blend"))
