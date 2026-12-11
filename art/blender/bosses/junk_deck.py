"""The Drifting Junk (junk_deck), Master Eight-Iron's arena: its set pieces.

    blender -b --python art/blender/bosses/junk_deck.py              # -> assets/arenas/junk_deck/*.glb
    blender -b --python art/blender/bosses/junk_deck.py -- --blend   # also saves art/blender/bosses/junk_deck.blend

Space: the game's metres, Y up, the deck's top at y = 0, the deck's centre at the
origin; the bow is +Z (toward the match camera), the stern -Z (where the octopus
clings). The sim's arena is a disc of DECK_R; drawing it as a ship only adds hull
and bow beyond the rail, never walkable deck.

    deck.glb     JunkDeck
                   deck_core               planks out to RINGS[0]
                   rim_1_00 .. rim_1_11    the plank ring RINGS[0]..RINGS[1], in 12 sectors
                   rim_2_00 .. rim_2_11    the outer ring RINGS[1]..RINGS[2] with its rail
                                           (sector k spans 30k..30(k+1) degrees from +X toward -Z... see NOTES)
                   hull                    the hull under the deck down past the waterline, the raised bow
                 Tilt it as a whole (the deck-tilt Hazard); drop rim sectors when the rim crumbles.
    mast.glb     Mast: the mast, its base (a solid obstacle, radius MAST_BASE_R) and the battened sail
                 (reefed low enough not to hide the octopus from the match camera)
    club_prop.glb  ClubProp: a loose golf club lying on the deck, origin at its middle
"""
import os
import sys
from collections import defaultdict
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
import golf_club as GC

OUT = ROOT / "assets" / "arenas" / "junk_deck"
RINGS = [13.0, 14.0, 15.0]      # deck_core, rim_1, rim_2 outer radii (the crumbling-rim steps)
SECTORS = 12
PLANK = 0.55                    # plank width (m)
THICK = 0.32                    # deck thickness
RAIL_TOP = 0.9
MAST_BASE_R = 0.9
MAST_H = 8.0

PALETTE = {
    "plank_a": ("bb8f5c", .9), "plank_b": ("a97f4f", .9), "plank_c": ("c49d69", .9), "seam": ("5b3d27", .9),
    "plank_edge": ("7a5434", .9), "hull": ("4b3426", .85), "hull_band": ("b8452c", .7), "hull_dark": ("33241b", .9),
    "rail": ("5a3626", .8), "rail_cap": ("a4452c", .6), "eye_white": ("f3ead6", .7), "ink": ("1d171d", .9),
    "lantern": ("d23a2a", .6), "lantern_gold": ("d9a441", .5), "rope": ("c9b48a", .9),
    "mast": ("6b4a30", .85), "mast_dark": ("3e2a1d", .9), "sail_a": ("b5552e", .9), "sail_b": ("c46a3d", .9),
    "batten": ("3d2c22", .85), "pennant": ("c3342b", .8),
    **{k: (v, .5) for k, v in GC.PALETTE.items()},
}

K.reset()
K.clear_mats()
M = {k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()}
SAVE_BLEND = "--blend" in sys.argv


class Mesh:
    def __init__(self):
        self.bm = bmesh.new()
        self.colours = []

    def idx(self, colour):
        if colour not in self.colours:
            self.colours.append(colour)
        return self.colours.index(colour)

    def add(self, colour, build):
        tmp = bmesh.new()
        build(tmp)
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        for p in me.polygons:
            p.material_index = self.idx(colour)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def obj(self, name, parent=None, smooth=False):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        me.transform(K.G2B)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for c in self.colours:
            me.materials.append(M[c])
        if smooth:
            me.shade_smooth()
        if parent is not None:
            ob.parent = parent
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        return ob


def root(name):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    return e


def plank_tone(x, z):
    k = int((x + 100) // PLANK)
    return ("plank_a", "plank_b", "plank_c", "plank_a", "plank_b")[(k * 7) % 5]


def sector_solid(m, r0, r1, a0, a1, segs):
    """A deck slab between radii r0..r1 and angles a0..a1 (radians, from +X toward +Z), top at y 0."""
    bm = bmesh.new()
    nr = max(1, int(round((r1 - r0) / 1.0)))
    grid = []
    for i in range(nr + 1):
        r = r0 + (r1 - r0) * i / nr
        if r < 1e-6:
            centre = bm.verts.new((0.0, 0.0, 0.0))
            grid.append([centre] * (segs + 1))
            continue
        row = []
        for j in range(segs + 1):
            a = a0 + (a1 - a0) * j / segs
            row.append(bm.verts.new((r * cos(a), 0.0, r * sin(a))))
        grid.append(row)
    for i in range(nr):
        for j in range(segs):
            q = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
            vs = list(dict.fromkeys(q))
            if len(vs) >= 3:
                bm.faces.new(vs)
    # Bottom and walls: extrude the top down.
    top = list(bm.faces)
    ret = bmesh.ops.extrude_face_region(bm, geom=top)
    for v in [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y -= THICK
    bmesh.ops.reverse_faces(bm, faces=top)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # Plank seams along Z: cut at every plank edge, either side of a thin seam.
    xs = []
    lo = -RINGS[-1] - 1
    k = 0
    while lo + k * PLANK < RINGS[-1] + 1:
        x = lo + k * PLANK
        xs += [x - 0.022, x + 0.022]
        k += 1
    for x in xs:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    me = bpy.data.meshes.new("_s")
    bm.normal_update()
    for f in bm.faces:
        c = f.calc_center_median()
        if f.normal.y > 0.9:
            frac = ((c.x - lo) / PLANK) % 1.0
            colour = "seam" if (frac < 0.045 or frac > 0.955) else plank_tone(c.x, c.z)
        else:
            colour = "plank_edge"
        f.material_index = m.idx(colour)
    bm.to_mesh(me)
    bm.free()
    m.bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def rail_on(m, r, a0, a1, posts=True):
    """The rail along radius r over angles a0..a1: posts, a mid rail, a lacquered top rail."""
    n = max(2, int(abs(a1 - a0) * r / 1.6))
    pts = [Vector((r * cos(a0 + (a1 - a0) * i / n), 0, r * sin(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
    if posts:
        for p in pts[:-1]:
            m.add("rail", lambda bm, p=p: K.tube(bm, p, p + Vector((0, RAIL_TOP, 0)), 0.09, 0.08, sides=6))
    for a, b in zip(pts, pts[1:]):
        m.add("rail", lambda bm, a=a, b=b: K.tube(bm, a + Vector((0, 0.45, 0)), b + Vector((0, 0.45, 0)), 0.05, 0.05, sides=6))
        m.add("rail_cap", lambda bm, a=a, b=b: K.tube(bm, a + Vector((0, RAIL_TOP, 0)), b + Vector((0, RAIL_TOP, 0)), 0.11, 0.11, sides=8))
        m.add("rail", lambda bm, a=a, b=b: K.tube(bm, a + Vector((0, 0.02, 0)), b + Vector((0, 0.02, 0)), 0.1, 0.1, sides=6))


def lantern(m, p):
    top = p + Vector((0, RAIL_TOP, 0))
    m.add("rail", lambda bm: K.tube(bm, top, top + Vector((0, 1.1, 0)), 0.07, 0.06, sides=6))
    c = top + Vector((0, 1.1 - 0.45, 0))
    m.add("lantern", lambda bm: K.ellipsoid(bm, c, (0.32, 0.38, 0.32), segs=14, rings=8))
    for dy in (0.36, -0.36):
        m.add("lantern_gold", lambda bm, dy=dy: K.ellipsoid(bm, c + Vector((0, dy, 0)), (0.18, 0.05, 0.18), segs=10, rings=4))
    m.add("lantern_gold", lambda bm: K.tube(bm, c + Vector((0, -0.4, 0)), c + Vector((0, -0.75, 0)), 0.03, 0.01, sides=4))


def deck():
    r = root("JunkDeck")
    m = Mesh()
    sector_solid(m, 0.0, RINGS[0], 0.0, tau, 120)
    m.obj("deck_core", r)
    step = tau / SECTORS
    for ring in (1, 2):
        r0, r1 = RINGS[ring - 1], RINGS[ring]
        for k in range(SECTORS):
            a0, a1 = k * step, (k + 1) * step
            m = Mesh()
            sector_solid(m, r0, r1, a0, a1, 10)
            if ring == 2:
                rail_on(m, r1 - 0.12, a0, a1)
                mid = (a0 + a1) / 2
                if k in (7, 10):     # lanterns on the stern quarters, either side of the octopus
                    lantern(m, Vector(((r1 - 0.12) * cos(mid), 0, (r1 - 0.12) * sin(mid))))
            m.obj(f"rim_{ring}_{k:02d}", r)
    hull(r)
    return r


def hull_outline(a):
    """The hull's half-breadth in plan: the deck circle, drawn out to a squared bow at +Z."""
    x, z = cos(a), sin(a)
    rr = RINGS[-1] + 0.15
    if z > 0.55:
        # The bow: squared off at z = BOW_Z between x = +-BOW_W, faired into the circle.
        t = min(1.0, (z - 0.55) / 0.3)
        bow = min(17.6 / max(z, 1e-3), 6.2 / max(abs(x), 1e-3), rr * 1.18)
        rr = rr + max(0.0, bow - rr) * t * t * (3 - 2 * t)
    return rr


def hull(parent):
    m = Mesh()
    bm = bmesh.new()
    n = 96
    # Rows: the top edge (just under the deck), the turn of the bilge, below the waterline.
    rows = [(0.0, 1.0, 0.0), (-0.55, 0.985, 0.0), (-1.4, 0.93, 0.0), (-2.7, 0.84, 0.0)]
    grid = []
    for y, k, _ in rows:
        row = []
        for j in range(n):
            a = tau * j / n
            rr = hull_outline(a) * k
            lift = 0.0
            if sin(a) > 0.55 and y == 0.0:
                lift = 1.3 * ((sin(a) - 0.55) / 0.45) ** 1.5 * min(1.0, (hull_outline(a) - RINGS[-1] - 0.15) / 1.5)
            row.append(bm.verts.new((rr * cos(a), y + lift - 0.02, rr * sin(a))))
        grid.append(row)
    for i in range(len(grid) - 1):
        for j in range(n):
            bm.faces.new((grid[i][j], grid[i][(j + 1) % n], grid[i + 1][(j + 1) % n], grid[i + 1][j]))
    bm.normal_update()
    me = bpy.data.meshes.new("_h")
    for f in bm.faces:
        c = f.calc_center_median()
        f.material_index = m.idx("hull_band" if -0.5 < c.y < 0.1 else ("hull_dark" if c.y < -1.6 else "hull"))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    m.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    # The bow deck: a raised plank wedge beyond the rail (never walkable: past the ring-out edge).
    bow = bmesh.new()
    pts = []
    for j in range(n):
        a = tau * j / n
        if sin(a) > 0.5:
            rr = hull_outline(a)
            lift = (1.3 * max(0.0, (sin(a) - 0.55) / 0.45) ** 1.5 * min(1.0, (rr - RINGS[-1] - 0.15) / 1.5)
                    if sin(a) > 0.55 else 0.0)
            pts.append((a, Vector((rr * cos(a), lift - 0.02, rr * sin(a)))))
    pts.sort(key=lambda q: q[0])
    inner = [Vector(((RINGS[-1]) * cos(a), 0.0, (RINGS[-1]) * sin(a))) for a, _ in pts]
    outer = [p for _, p in pts]
    vi = [bow.verts.new(p + Vector((0, -0.01, 0))) for p in inner]
    vo = [bow.verts.new(p) for p in outer]
    for i in range(len(vi) - 1):
        bow.faces.new((vi[i], vo[i], vo[i + 1], vi[i + 1]))
    me = bpy.data.meshes.new("_b")
    bow.normal_update()
    for f in bow.faces:
        f.material_index = m.idx("plank_b")
    bow.to_mesh(me)
    bow.free()
    m.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    # A bulwark rail round the bow's outline.
    up = Vector((0, RAIL_TOP, 0))
    for i, (p, q) in enumerate(zip(outer, outer[1:])):
        if i % 2 == 0:
            m.add("rail", lambda bm, p=p: K.tube(bm, p, p + up, 0.09, 0.08, sides=6))
        m.add("rail_cap", lambda bm, p=p, q=q: K.tube(bm, p + up, q + up, 0.11, 0.11, sides=8))
        m.add("rail", lambda bm, p=p, q=q: K.tube(bm, p + up*0.5, q + up*0.5, 0.05, 0.05, sides=6))
    # The bow's painted eyes (a junk's oculi), one on each bow quarter.
    for s in (-1, 1):
        a = radians(90 - s * 24)
        rr = hull_outline(a) * 0.995
        p = Vector((rr * cos(a), -0.95, rr * sin(a)))
        nrm = Vector((cos(a), 0, sin(a))).normalized()
        m.add("eye_white", lambda bm, p=p, nrm=nrm: K.disc(bm, p + nrm * 0.12, nrm, (0.95, 0.6, 0.12), segs=16, rings=5))
        m.add("ink", lambda bm, p=p, nrm=nrm: K.disc(bm, p + nrm * 0.2, nrm, (0.42, 0.42, 0.1), segs=12, rings=4))
    ob = m.obj("hull", parent)
    return ob


def mast():
    r = root("Mast")
    m = Mesh()
    m.add("mast_dark", lambda bm: K.tube(bm, (0, 0, 0), (0, 0.5, 0), MAST_BASE_R, MAST_BASE_R * 0.85, sides=8))
    m.add("mast", lambda bm: K.tube(bm, (0, 0.5, 0), (0, 0.7, 0), MAST_BASE_R * 0.7, MAST_BASE_R * 0.55, sides=8))
    m.add("mast", lambda bm: K.tube(bm, (0, 0.6, 0), (0, MAST_H, 0), 0.3, 0.2, sides=12))
    for y in (1.2, 1.5, 4.2, 6.6):
        m.add("rope", lambda bm, y=y: K.tube(bm, (0, y, 0), (0, y + 0.14, 0), 0.33 - 0.012 * y, 0.33 - 0.012 * y, sides=12))
    m.add("pennant", lambda bm: K.ribbon(bm, [(0, MAST_H - 0.1, 0), (0.1, MAST_H - 0.15, 0.7), (0.35, MAST_H - 0.3, 1.5),
                                              (0.7, MAST_H - 0.55, 2.2)], [0.5, 0.4, 0.28, 0.06], normal_hint=(1, 0, 0), thick=0.03))
    m.add("mast_dark", lambda bm: K.ellipsoid(bm, (0, MAST_H + 0.05, 0), (0.26, 0.14, 0.26), segs=10, rings=5))
    # The battened sail: a fan of panels aft of the mast in a plane turned 25 degrees off the
    # centreline, reefed from y 1.9 to 6.9, bulging a little between dark bamboo battens.
    turn = Matrix.Rotation(radians(25), 4, "Y")
    battens = [1.9, 2.75, 3.6, 4.45, 5.3, 6.1, 6.9]
    def leech(y):
        u = (y - battens[0]) / (battens[-1] - battens[0])
        return 4.1 - 1.4 * u ** 1.4
    sail = bmesh.new()
    for i in range(len(battens) - 1):
        y0, y1 = battens[i], battens[i + 1]
        cols = 8
        grid = []
        for a in range(4):
            v = a / 3
            y = y0 + (y1 - y0) * v
            row = []
            for b in range(cols + 1):
                u = b / cols
                z = 0.25 + (leech(y) - 0.25) * u
                bulge = 0.22 * sin(pi * v) * sin(pi * u)
                row.append(sail.verts.new(turn @ Vector((bulge, y, z))))
            grid.append(row)
        for a in range(3):
            for b in range(cols):
                f = sail.faces.new((grid[a][b], grid[a][b + 1], grid[a + 1][b + 1], grid[a + 1][b]))
                f.material_index = i % 2
    bmesh.ops.solidify(sail, geom=sail.faces[:], thickness=0.03)
    me = bpy.data.meshes.new("_sail")
    sail.normal_update()
    sail.to_mesh(me)
    sail.free()
    ia, ib = m.idx("sail_a"), m.idx("sail_b")
    for p in me.polygons:
        p.material_index = ia if p.material_index == 0 else ib
    m.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    for y in battens:
        a = turn @ Vector((0, y, 0.15))
        b = turn @ Vector((0, y, leech(y) + 0.25))
        m.add("batten", lambda bm, a=a, b=b: K.tube(bm, a, b, 0.07, 0.06, sides=6))
        # Sheet lines from each batten's end gather to one block low on the mast's aft side.
        end = turn @ Vector((0, y, leech(y) + 0.2))
        m.add("rope", lambda bm, end=end: K.tube(bm, end, turn @ Vector((0, 1.1, 1.0)), 0.025, 0.025, sides=4))
    ob = m.obj("mast_and_sail", r)
    ob.data.shade_flat()
    return r


def club_prop():
    r = root("ClubProp")
    parts = defaultdict(bmesh.new)
    GC.build(parts)
    m = Mesh()
    lay = Matrix.Translation((GC.LENGTH * 0.5 - 0.1, 0.09, 0)) @ Matrix.Rotation(radians(-90), 4, "Y")
    for colour, bm in parts.items():
        bm.transform(lay)
        me = bpy.data.meshes.new("_c")
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.material_index = m.idx(colour)
        m.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    m.obj("club", r, smooth=True)
    return r


def export(rootob, name):
    path = OUT / f"{name}.glb"
    os.makedirs(OUT, exist_ok=True)
    K.select_tree(rootob)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_yup=True, export_texcoords=False, export_tangents=False,
                              export_vertex_color="ACTIVE", export_animations=False,
                              export_cameras=False, export_lights=False)
    tri = sum(K.tris(o) for o in rootob.children_recursive if o.type == "MESH")
    print(f"JUNK {name}: {tri} triangles, {len([o for o in rootob.children_recursive if o.type == 'MESH'])} meshes")


export(deck(), "deck")
export(mast(), "mast")
export(club_prop(), "club_prop")
if SAVE_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "junk_deck.blend"))
