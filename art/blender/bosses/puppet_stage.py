"""The Shadow Puppet Stage's pieces (arena `puppet_stage`, docs/boss-nian.md):

    blender -b --python art/blender/bosses/puppet_stage.py                      # -> assets/arenas/puppet_stage/*.glb
    blender -b --python art/blender/bosses/puppet_stage.py -- --blend           # also saves art/blender/bosses/puppet_stage_<piece>.blend
    blender -b --python art/blender/bosses/puppet_stage.py -- --render <dir>    # + review renders of each piece

Space: the game's metres, Y up, the camera's side is +Z (tiger_kit's G2B and the
glTF exporter's +Y up keep a point here where Godot puts it). Four files:

stage.glb         PuppetStage, origin at the floor's centre, its top at y = 0, radius R_OUT.
                    stage_core              the boards inside R_CORE, the base and the floating underframe
                    rim_outer > rim_outer_00..15   board sectors R_MID..R_OUT, with the red skirting;
                                            these drop away first (at 2/3 health), each about its own centre
                    rim_inner > rim_inner_00..11   board sectors R_CORE..R_MID; these drop at 1/3
screen_frame.glb  ScreenFrame, origin on the floor at the middle of its foot, facing +Z
                    (stand it at about (0, 0, -16.6) behind the stage). It leans back LEAN deg.
                    frame                   posts, beams, roof, fretwork, tassels
                    Paper                   the paper: a quad SCREEN_W x SCREEN_H, UVs 0..1 with (0, 0)
                                            at its top-left as seen from the stage, facing local +Z;
                                            an emissive lamp-lit paper material the client can replace
                                            with the shadow Telegraph's
firecracker.glb   Firecracker, origin at the bundle's centre (it spins about it when golfed),
                    about 0.55 m in radius and 1.15 m tall.
                    bundle, fuse_tip (an empty at the fuse's end, for the spark)
green_eye.glb     GreenEye, origin at the eyeball's centre, facing +Z, about 22 m wide with its
                    clouds. eyeball, iris (turn it to look), lid_top / lid_bottom (cloud lids, they
                    turn about X), clouds. Clips: Closed, Open, Blink, Look (loop).
"""
import math
import os
import sys
from collections import defaultdict
from math import cos, radians, sin, tau, exp
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

OUT = ROOT / "assets" / "arenas" / "puppet_stage"
R_CORE, R_MID, R_OUT = 13.0, 14.5, 16.0
BOARD_W = 0.72
SCREEN_W, SCREEN_H, SCREEN_Y, LEAN = 26.0, 8.0, 1.2, 12.0

PALETTE = {
    "boards": ("b08457", .75), "board_seam": ("2a1c16", .9), "wood_dark": ("3e2a20", .85),
    "lacquer": ("a8261e", .35), "lacquer_dark": ("5e1416", .4), "black": ("1d181b", .35),
    "gold": ("e3ab3c", .3), "brass": ("9a7432", .4), "tile": ("2c2f3a", .6),
    "tassel": ("d8352a", .85), "paper_red": ("c8231b", .8), "paper_gold": ("f0c24e", .7),
    "fuse": ("3a2a1e", .9), "cloud": ("4d5b7c", .9), "cloud_light": ("a3b0cc", .9),
    "eye_dark": ("071612", .4), "pupil": ("030806", .3),
}
GLOW = {"paper_lit": ("f6dfa6", 1.2), "iris": ("2fe08f", 4.0), "iris_ring": ("b8ffd9", 6.0),
        "sclera": ("0f3a2b", 0.8), "spark": ("ffd36a", 4.0)}
METAL = {"gold": .45, "brass": .5}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    blend, render = False, None
    i = 0
    while i < len(argv):
        if argv[i] == "--blend":
            blend = True
        elif argv[i] == "--render":
            render, i = argv[i + 1], i + 1
        i += 1
    return blend, render


meshes = defaultdict(bmesh.new)


def reset():
    K.reset()
    K.clear_mats()
    meshes.clear()


def materials():
    mats = {}
    for name, (hexc, rough) in PALETTE.items():
        m = K.mat(name, hexc, rough)
        m.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = METAL.get(name, 0.0)
        mats[name] = m
    for name, (hexc, strength) in GLOW.items():
        m = K.mat(name, hexc, .6)
        b = m.node_tree.nodes["Principled BSDF"]
        r, g, bl = (K.srgb_to_linear(c) for c in K.hex_rgb(hexc))
        b.inputs["Emission Color"].default_value = (r, g, bl, 1)
        b.inputs["Emission Strength"].default_value = strength
        mats[name] = m
    return mats


# --- Primitives (Godot space), as in nian.py --------------------------------------------

def frame_of(d):
    d = Vector(d).normalized()
    ref = Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))
    u = d.cross(ref).normalized()
    return u, d.cross(u).normalized()


def lathe(key, a, b, profile, sides=16):
    bm = meshes[key]
    a, b = Vector(a), Vector(b)
    d = b - a
    u, v = frame_of(d)
    rings = [[bm.verts.new(a + d * t + (u * cos(tau * j / sides) + v * sin(tau * j / sides)) * max(r, .002))
              for j in range(sides)] for t, r in profile]
    for r0, r1 in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def cyl(key, a, b, r0, r1=None, sides=16):
    lathe(key, a, b, [(0, r0), (1, r0 if r1 is None else r1)], sides)


def oval(key, centre, radii, rot=(0, 0, 0), segs=16, rings=10):
    K.ellipsoid(meshes[key], centre, radii, tuple(radians(x) for x in rot), segs=segs, rings=rings)


def torus(key, centre, normal, R, r, segs=24, sides=8):
    bm = meshes[key]
    c, n = Vector(centre), Vector(normal).normalized()
    u, v = frame_of(n)
    rings = []
    for i in range(segs):
        a = tau * i / segs
        rad = u * cos(a) + v * sin(a)
        rings.append([bm.verts.new(c + rad * (R + r * cos(tau * j / sides)) + n * r * sin(tau * j / sides))
                      for j in range(sides)])
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % segs]
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r1[j], r1[k], r0[k]))


def rbox(key, centre, size, rot=(0, 0, 0), bevel=.04, segs=1):
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1.0)
    for vert in t.verts:
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
    if bevel > 0:
        bmesh.ops.bevel(t, geom=t.edges[:], offset=min(bevel, min(size) * .45), segments=segs, affect="EDGES",
                        profile=.5, clamp_overlap=True)
    t.transform(Matrix.Translation(Vector(centre)) @ Euler([radians(x) for x in rot], "YXZ").to_matrix().to_4x4())
    me = bpy.data.meshes.new("_t")
    t.to_mesh(me)
    t.free()
    meshes[key].from_mesh(me)
    bpy.data.meshes.remove(me)


def sweep(key, sections, across=(1, 0, 0), sides=10, steps=3):
    bm = meshes[key]
    pts = [Vector(s) for s in sections]
    samples = []
    for i, a in enumerate(pts[:-1]):
        p, b, q = pts[max(0, i - 1)], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for step in range(steps):
            t = step / steps
            samples.append((2 * a + (-p + b) * t + (2 * p - 5 * a + 4 * b - q) * t * t
                            + (-p + 3 * a - 3 * b + q) * t * t * t) * .5)
    samples.append(pts[-1])
    cs = [Vector(s[:3]) for s in samples]
    rings = []
    for i, (c, s) in enumerate(zip(cs, samples)):
        d = (cs[min(i + 1, len(cs) - 1)] - cs[max(i - 1, 0)]).normalized()
        v = d.cross(Vector(across))
        if v.length < 1e-4:
            v = d.cross(Vector((0, 0, 1)))
        v.normalize()
        u = v.cross(d).normalized()
        rings.append([bm.verts.new(c + u * max(.002, s[3]) * cos(tau * j / sides)
                                   + v * max(.002, s[4]) * sin(tau * j / sides)) for j in range(sides)])
    for r0, r1 in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def tassel(key_col, top, length, r=.16, bead=None):
    piece, col = key_col
    top = Vector(top)
    oval((piece, bead or "gold"), top, (r * .8, r * .8, r * .8), segs=8, rings=5)
    lathe((piece, col), top - Vector((0, r * .4, 0)), top - Vector((0, length, 0)),
          [(0, r * .5), (.15, r * .8), (.5, r * 1.0), (.9, r * 1.2), (1, r * .8)], sides=10)


def prism(key, outline, y0, y1, tone=None):
    """A slab: the polygon outline [(x, z)] (counter-clockwise seen from above) from y0 up to y1."""
    bm = meshes[key]
    bot = [bm.verts.new((x, y0, z)) for x, z in outline]
    top = [bm.verts.new((x, y1, z)) for x, z in outline]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))


def annulus(key, r0, r1, a0, a1, y0, y1, steps=8):
    """A slab over the ring r0..r1 between angles a0..a1 (rad, from +X toward +Z); r0 = 0 makes a disc."""
    bm = meshes[key]
    full = abs(a1 - a0 - tau) < 1e-6
    n = steps if full else steps + 1
    angs = [a0 + (a1 - a0) * i / steps for i in range(n)]

    def ring(r, y):
        if r <= 0:
            return [bm.verts.new((0, y, 0))] * n
        return [bm.verts.new((r * cos(a), y, r * sin(a))) for a in angs]
    ot, ob, it, ib = ring(r1, y1), ring(r1, y0), ring(r0, y1), ring(r0, y0)
    m = steps
    for i in range(m):
        j = (i + 1) % n
        for quad in ((ot[i], ot[j], it[j], it[i]), (ob[i], ib[i], ib[j], ob[j]), (ob[i], ob[j], ot[j], ot[i]),
                     (ib[i], it[i], it[j], ib[j])):
            vs = []
            for v in quad:
                if v not in vs:
                    vs.append(v)
            if len(vs) >= 3:
                bm.faces.new(vs)
    if not full:
        for k in (0, n - 1):
            vs = []
            for v in (ot[k], ob[k], ib[k], it[k]):
                if v not in vs:
                    vs.append(v)
            if len(vs) >= 3:
                bm.faces.new(vs)


def band(key, r, a0, a1, y0, y1, out=.0, steps=8):
    """A thin vertical band on the circle r between angles a0..a1, its face out from r by out."""
    annulus(key, r, r + max(out, .04), a0, a1, y0, y1, steps)


# --- Objects ---------------------------------------------------------------------------

def finish(piece, mats, parent, origin=None, ao=True, sharp=40):
    """Joins every (piece, colour) bmesh into one object named piece, under parent."""
    obs = []
    for (p, col), bm in list(meshes.items()):
        if p != piece:
            continue
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        obs.append(K.obj_from_bm(f"{piece}_{col}", bm, mats[col]))
        del meshes[p, col]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = obs[0]
    ob.name = ob.data.name = piece
    ob.data.set_sharp_from_angle(angle=radians(sharp))
    world = Matrix()
    if origin is not None:
        o = K.to_b(Vector(origin))
        ob.data.transform(Matrix.Translation(-o))
        world = Matrix.Translation(o)
    if parent is not None:
        bpy.context.view_layer.update()
        ob.parent = parent
        ob.matrix_parent_inverse = Matrix()
        ob.matrix_basis = parent.matrix_world.inverted() @ world
    else:
        ob.matrix_basis = world
    bpy.context.view_layer.update()
    if ao:
        col = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for d in col.data:
            d.color = (1, 1, 1, 1)
        ob.data.color_attributes.active_color = col
        ob.data.attributes.active_color = col
    return ob


def tone(ob, fn):
    """Multiplies the vertex colour by fn(Godot position) (board-to-board tone, soft occlusion)."""
    col = ob.data.color_attributes["Col"]
    to_g = K.B2G @ ob.matrix_world
    for v in ob.data.vertices:
        k = fn(to_g @ v.co)
        c = col.data[v.index].color
        col.data[v.index].color = (c[0] * k, c[1] * k * .99, c[2] * k * .97, 1)


def node(name, parent=None, pos=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.location = K.to_b(Vector(pos))
    if parent is not None:
        e.parent = parent
        e.location = K.to_b(Vector(pos)) - parent.matrix_world.translation
    bpy.context.view_layer.update()
    return e


def export(root, path, anims=False, uvs=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    K.select_tree(root)
    kw = dict(export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
              export_frame_range=False) if anims else dict(export_animations=False)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True,
                              export_texcoords=uvs, export_tangents=False, export_normals=True,
                              export_vertex_color="ACTIVE", export_cameras=False, export_lights=False,
                              export_extras=False, **kw)
    bpy.ops.object.select_all(action="DESELECT")
    tris = sum(K.tris(o) for o in [root] + list(root.children_recursive) if o.type == "MESH")
    surf = sum(len(o.data.materials) for o in [root] + list(root.children_recursive) if o.type == "MESH")
    print(f"[puppet_stage] {path.name}: {tris} triangles, {surf} surfaces, {os.path.getsize(path) / 1024:.0f} KB")


# --- The stage ---------------------------------------------------------------------------

def board_tone(i):
    return .86 + .14 * ((i * 7919) % 13) / 12


def build_stage(mats):
    root = node("PuppetStage")
    # The core: parallel boards running across (along X), clipped to R_CORE, with staggered joints.
    n = int(2 * R_CORE / BOARD_W) + 1
    tones = []
    for i in range(n):
        z0 = -R_CORE + i * BOARD_W + .015
        z1 = min(R_CORE, z0 + BOARD_W - .03)
        if z1 <= z0:
            continue
        zs = [z0 + (z1 - z0) * k / 3 for k in range(4)]
        half = [math.sqrt(max(0.0, R_CORE ** 2 - z * z)) - .02 for z in zs]
        if min(half) < .3:
            continue
        cut = (-4.5 + 3.1 * ((i * 5) % 4)) if max(half) > 6 else None
        pieces = [(-1, cut), (cut, 1)] if cut is not None else [(-1, 1)]
        for k, (a, b) in enumerate(pieces):
            left = [(-h if a == -1 else a + .015, z) for h, z in zip(half, zs)]
            right = [(h if b == 1 else b - .015, z) for h, z in zip(half, zs)]
            outline = [p for p in left] + [p for p in reversed(right)]
            # counter-clockwise seen from above (+Y): x right, z toward the camera.
            prism(("stage_core", "boards"), list(reversed(outline)), -.10, 0.0)
            tones.append(((z0, z1), (left[0][0], right[0][0]), board_tone(i * 3 + k)))
    # The dark base under the boards (seen in the seams), the core's lacquer edge, a brass inlay ring.
    annulus(("stage_core", "board_seam"), 0, R_CORE, 0, tau, -.30, -.09, steps=96)
    band(("stage_core", "lacquer_dark"), R_CORE - .06, 0, tau, -1.0, -.02, out=.06, steps=96)
    band(("stage_core", "brass"), R_CORE - .14, 0, tau, -.02, .012, out=.12, steps=96)
    # The floating underframe: stepped dark timber tiers, radial ribs, a hanging lantern.
    for k, (r, y0, y1) in enumerate([(R_CORE - .1, -1.0, -.30), (10.5, -1.8, -1.0), (7.5, -2.6, -1.8),
                                     (4.5, -3.3, -2.6)]):
        annulus(("stage_core", "wood_dark"), 0, r, 0, tau, y0, y1, steps=64)
        band(("stage_core", "gold"), r - .02, 0, tau, y0 + .02, y0 + .14, out=.06, steps=64)
    for k in range(12):
        a = tau * k / 12
        d = Vector((cos(a), 0, sin(a)))
        sweep(("stage_core", "lacquer_dark"), [(*(d * 12.4 + Vector((0, -.9, 0))), .18, .22),
                                               (*(d * 8.0 + Vector((0, -2.3, 0))), .18, .22),
                                               (*(d * 3.0 + Vector((0, -3.6, 0))), .16, .2)], sides=6, steps=2)
    cyl(("stage_core", "black"), (0, -3.3, 0), (0, -4.3, 0), .12, sides=8)
    oval(("stage_core", "lacquer"), (0, -5.1, 0), (1.0, .9, 1.0), segs=20, rings=10)
    for y in (-4.25, -5.95):
        cyl(("stage_core", "gold"), (0, y - .1, 0), (0, y + .1, 0), .55, sides=20)
    tassel(("stage_core", "tassel"), (0, -6.15, 0), 1.3, r=.22)
    core = finish("stage_core", mats, root)

    def core_tone(p):
        if p.y < -.11:
            return 1.0
        for (z0, z1), (x0, x1), t in tones:
            if z0 - .01 <= p.z <= z1 + .01 and x0 - .01 <= p.x <= x1 + .01:
                return t
        return 1.0
    tone(core, core_tone)

    # The rims: arc planks in sectors, each sector its own node about its own centre.
    for ring, (r0, r1, count, skirt) in (("rim_inner", (R_CORE, R_MID, 8, False)),
                                         ("rim_outer", (R_MID, R_OUT, 10, True))):
        group = node(ring, root)
        for s in range(count):
            a0, a1 = tau * s / count + .0015 * 0, tau * (s + 1) / count
            name = f"{ring}_{s:02d}"
            key = name
            rm = (r0 + r1) / 2
            gap = .02 / rm
            for k, (p0, p1) in enumerate(((r0 + .02, rm - .015), (rm + .015, r1 - .02))):
                off = (gap * 2 if k else gap)
                annulus((key, "boards"), p0, p1, a0 + off, a1 - off, -.10, 0.0, steps=10)
            annulus((key, "wood_dark"), r0, r1, a0, a1, -.30, -.09, steps=10)
            annulus((key, "wood_dark"), r0 + .1, r1 - .1, a0 + .01, a1 - .01, -.95, -.30, steps=10)
            if skirt:
                # The red lacquer skirting with gold trim and studs, and a tassel under each sector.
                band((key, "lacquer"), R_OUT - .02, a0, a1, -1.05, -.02, out=.08, steps=10)
                band((key, "gold"), R_OUT + .02, a0, a1, -.16, -.02, out=.08, steps=10)
                band((key, "gold"), R_OUT + .02, a0, a1, -1.1, -.96, out=.08, steps=10)
                for k in range(4):
                    a = a0 + (a1 - a0) * (k + .5) / 4
                    p = Vector((cos(a), 0, sin(a)))
                    K.disc(meshes[key, "gold"], p * (R_OUT + .1) + Vector((0, -.56, 0)), p, (.13, .13, .05),
                           segs=10, rings=4)
                am = (a0 + a1) / 2
                p = Vector((cos(am), 0, sin(am))) * (R_OUT - .3)
                tassel((key, "lacquer"), p + Vector((0, -1.0, 0)), .9, r=.16)
            else:
                band((key, "lacquer_dark"), R_MID - .06, a0, a1, -.95, -.02, out=.06, steps=10)
            # Gold studs where the planks are nailed.
            for k in range(2):
                a = a0 + (a1 - a0) * (.25 + .5 * k)
                for rr in (r0 + .35, r1 - .35):
                    oval((key, "gold"), (rr * cos(a), .005, rr * sin(a)), (.06, .02, .06), segs=8, rings=4)
            am = (a0 + a1) / 2
            centre = (rm * cos(am), -.4, rm * sin(am))
            ob = finish(key, mats, group, origin=centre)
            tone(ob, lambda p, s=s, ring=ring: (.88 + .12 * ((s * 37 + len(ring) * 11) % 7) / 6)
                 if p.y > -.11 else 1.0)
    return root


# --- The paper screen ---------------------------------------------------------------------

def build_screen(mats):
    root = node("ScreenFrame")
    W, H, Y0 = SCREEN_W, SCREEN_H, SCREEN_Y
    hw = W / 2
    post_x = hw + .55
    f = "frame"
    for s in (-1, 1):
        x = s * post_x
        rbox((f, "lacquer"), (x, (Y0 + H + 1.6 - 3.0) / 2, 0), (.8, Y0 + H + 1.6 + 3.0, .8), bevel=.08, segs=2)
        for y in (Y0 - .2, Y0 + H + .2, -2.6):
            rbox((f, "gold"), (x, y, 0), (.92, .22, .92), bevel=.04)
        oval((f, "gold"), (x, Y0 + H + 1.85, 0), (.42, .42, .42), segs=16, rings=8)
        cyl((f, "gold"), (x, Y0 + H + 1.55, 0), (x, Y0 + H + 1.75, 0), .5, sides=16)
        # A stone-lion-style bracket: gold cloud scrolls in the top corners.
        for k in range(3):
            sweep((f, "gold"), [(x - s * (.4 + .6 * k), Y0 + H - .05, .25, .07, .07),
                                (x - s * (.7 + .6 * k), Y0 + H - .45 + .1 * k, .25, .08, .08),
                                (x - s * (.5 + .6 * k), Y0 + H - .75 + .1 * k, .25, .07, .07),
                                (x - s * (.25 + .6 * k), Y0 + H - .55 + .1 * k, .25, .03, .03)], across=(0, 0, 1))
        tassel((f, "tassel"), (x, Y0 + H + 1.0, .55), 1.6, r=.24)
    # Beams: black lacquer, gold-edged; the roof with upturned eaves and a gold ridge.
    rbox((f, "black"), (0, Y0 + H + .55, 0), (W + 2.6, .7, .7), bevel=.06, segs=2)
    rbox((f, "gold"), (0, Y0 + H + .19, .12), (W + .2, .12, .6), bevel=.03)
    rbox((f, "black"), (0, Y0 - .35, 0), (W + 1.2, .5, .6), bevel=.05, segs=2)
    rbox((f, "gold"), (0, Y0 - .08, .1), (W + .2, .1, .5), bevel=.03)
    rbox((f, "black"), (0, -2.0, 0), (W + 1.2, .5, .6), bevel=.05, segs=2)
    eave = []
    for i in range(13):
        u = -1 + 2 * i / 12
        eave.append((u * (hw + 2.2), Y0 + H + 1.25 + .9 * abs(u) ** 6, .15, .5, 1.1 - .35 * abs(u) ** 4))
    sweep((f, "tile"), eave, across=(0, 1, 0), sides=6, steps=2)
    sweep((f, "gold"), [(x, y + .45, z, .09, .09) for x, y, z, _, _ in eave], across=(0, 0, 1), sides=8, steps=2)
    for s in (-1, 1):
        oval((f, "gold"), (s * (hw + 2.3), Y0 + H + 2.25, .15), (.22, .22, .22), segs=10, rings=6)
    # The fretwork border: gold bars round the paper, a "hui" key pattern along the top.
    m = .35
    for y in (Y0 + m, Y0 + H - m):
        rbox((f, "gold"), (0, y, .06), (W - .1, .07, .07), bevel=0)
    for s in (-1, 1):
        rbox((f, "gold"), (s * (hw - m), Y0 + H / 2, .06), (.07, H - .1, .07), bevel=0)
        rbox((f, "black"), (s * (hw + .02), Y0 + H / 2, 0), (.18, H + .2, .3), bevel=.03)
    rbox((f, "black"), (0, Y0 + H + .02, 0), (W + .2, .18, .3), bevel=.03)
    rbox((f, "black"), (0, Y0 - .02, 0), (W + .2, .18, .3), bevel=.03)
    for k in range(int(W / 1.3)):
        x = -hw + .65 + k * 1.3
        for (dx, dy, w, h) in ((0, .17, .9, .06), (-.42, 0, .06, .4), (.42, 0, .06, .4), (0, -.17, .5, .06),
                               (.2, -.05, .06, .2)):
            rbox((f, "gold"), (x + dx, Y0 + H - m / 2 + .5 + dy, .3), (w, h, .06), bevel=0)
    rbox((f, "black"), (0, Y0 + H + .5, .2), (W, .55, .1), bevel=.02)
    frame = finish(f, mats, root)
    # The paper: one quad, UV (0, 0) top-left as seen from the stage (looking toward -Z).
    me = bpy.data.meshes.new("Paper")
    verts = [K.to_b(Vector(p)) for p in ((-hw, Y0 + H, -.04), (hw, Y0 + H, -.04), (hw, Y0, -.04), (-hw, Y0, -.04))]
    me.from_pydata(verts, [], [(3, 2, 1, 0)])
    uv = me.uv_layers.new(name="UVMap")
    # Blender's v runs up, glTF's down: top-left (0, 0) in the game is (0, 1) here.
    for li, vi in enumerate(me.polygons[0].vertices):
        uv.data[li].uv = {0: (0, 1), 1: (1, 1), 2: (1, 0), 3: (0, 0)}[vi]
    me.materials.append(mats["paper_lit"])
    paper = bpy.data.objects.new("Paper", me)
    bpy.context.collection.objects.link(paper)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for d in col.data:
        d.color = (1, 1, 1, 1)
    paper.parent = root
    # Lean the whole frame back toward the high camera, about its foot.
    root.rotation_euler = (0, 0, 0)
    lean = K.G2B @ Matrix.Rotation(radians(-LEAN), 4, "X") @ K.B2G
    for o in (frame, paper):
        o.data.transform(lean)
    tone(frame, lambda p: .78 + .22 * min(1.0, max(0.0, (p.y + 3) / 6)))
    return root


# --- The firecracker bundle ---------------------------------------------------------------

def build_firecracker(mats):
    root = node("Firecracker")
    b = "bundle"
    H = 1.0
    rr = .17
    spots = [(0, 0)] + [(.355 * cos(tau * k / 6), .355 * sin(tau * k / 6)) for k in range(6)]
    for k, (x, z) in enumerate(spots):
        top = H / 2 + (.06 if k == 0 else -.02 * (k % 2))
        cyl((b, "paper_red"), (x, -H / 2, z), (x, top, z), rr, sides=14)
        for y in (top - .04, -H / 2 + .04):
            torus((b, "paper_gold"), (x, y, z), (0, 1, 0), rr, .03, segs=16, sides=5)
        K.disc(meshes[b, "black"], (x, top, z), (0, 1, 0), (rr * .45, rr * .45, .02), segs=10, rings=3)
        if k:
            sweep((b, "fuse"), [(x, top, z, .025, .025), (x * .9, top + .1, z * .9, .022, .022),
                                (x * .6, top + .14, z * .6, .02, .02)], sides=5, steps=2)
    # The paper wrap with a gold diamond label and twine ties.
    cyl((b, "paper_gold"), (0, -.14, 0), (0, .14, 0), .54, sides=28)
    torus((b, "lacquer_dark"), (0, .19, 0), (0, 1, 0), .53, .035, segs=28, sides=6)
    torus((b, "lacquer_dark"), (0, -.19, 0), (0, 1, 0), .53, .035, segs=28, sides=6)
    for a in (90, 270):
        n = Vector((cos(radians(a)), 0, sin(radians(a))))
        rbox((b, "paper_red"), n * .55, (.26, .26, .03), rot=(0, 90 - a, 45), bevel=.0)
        rbox((b, "paper_gold"), n * .57, (.12, .12, .02), rot=(0, 90 - a, 45), bevel=.0)
    # The main fuse: twisted, curling up from the middle.
    pts = [(0, H / 2 + .06, 0), (.05, H / 2 + .25, .02), (.13, H / 2 + .38, -.03), (.22, H / 2 + .42, -.02)]
    sweep((b, "fuse"), [(*p, .04, .04) for p in pts[:-1]] + [(*pts[-1], .03, .03)], sides=6, steps=3)
    oval((b, "spark"), pts[-1], (.06, .06, .06), segs=8, rings=5)
    finish(b, mats, root, sharp=50)
    node("fuse_tip", root, pts[-1])
    return root


# --- The green eye ---------------------------------------------------------------------------

EYE_R = 4.0


def lid(key, top):
    """A cloud lid: a spherical shell over the eyeball on one side of its edge (at angle 0, the
    equator), with a rolling edge of cloud puffs. Turning it about X opens or shuts it."""
    s = 1 if top else -1
    R = EYE_R * 1.08
    bm = meshes[key, "cloud"]
    rows = []
    for i in range(9):
        el = radians(s * (2 + 86 * i / 8))
        row = []
        for j in range(25):
            az = radians(-80 + 160 * j / 24)
            row.append(bm.verts.new((R * cos(el) * sin(az), R * sin(el), R * cos(el) * cos(az))))
        rows.append(row)
    for r0, r1 in zip(rows, rows[1:]):
        for j in range(24):
            q = (r0[j], r0[j + 1], r1[j + 1], r1[j])
            bm.faces.new(q if top else q[::-1])
    # Puffs along the edge (light-topped) and over the shell (darker).
    for j in range(15):
        az = radians(-74 + 148 * j / 14)
        rad = .95 + .35 * ((j * 7) % 3) / 2
        p = Vector((R * sin(az), 0, R * cos(az))) * 1.02
        oval((key, "cloud_light" if top else "cloud"), p + Vector((0, s * rad * .05, 0)), (rad, rad * .7, rad * .8),
             segs=12, rings=8)
    for j in range(9):
        az = radians(-60 + 120 * j / 8)
        el = radians(s * 40)
        p = Vector((R * cos(el) * sin(az), R * sin(el), R * cos(el) * cos(az))) * 1.05
        rad = 1.2 + .3 * (j % 2)
        oval((key, "cloud"), p, (rad, rad * .8, rad * .8), segs=12, rings=8)


def build_eye(mats):
    root = node("GreenEye")
    # The eyeball: a dark glassy sphere, glowing faintly green.
    oval(("eyeball", "sclera"), (0, 0, 0), (EYE_R, EYE_R, EYE_R), segs=40, rings=24)
    # The iris (a pivot at the centre, so turning it makes it look): a glowing jade disc on the
    # ball, a bright ring, a black pupil with a jade core, a ring of pixel ticks.
    iris = node("iris", root)
    c = Vector((0, 0, EYE_R))
    K.disc(meshes["iris_mesh", "iris"], c * .985, (0, 0, 1), (1.9, 1.9, .32), segs=36, rings=10)
    torus(("iris_mesh", "iris_ring"), c * 1.0 + Vector((0, 0, -.18)), (0, 0, 1), 1.85, .09, segs=48, sides=6)
    torus(("iris_mesh", "iris_ring"), c * 1.0 + Vector((0, 0, .05)), (0, 0, 1), 1.1, .05, segs=40, sides=6)
    K.disc(meshes["iris_mesh", "pupil"], c * 1.03, (0, 0, 1), (.85, .85, .2), segs=28, rings=8)
    K.disc(meshes["iris_mesh", "iris"], c * 1.065, (0, 0, 1), (.18, .18, .06), segs=12, rings=4)
    for k in range(16):
        a = tau * k / 16
        p = c + Vector((cos(a) * 1.45, sin(a) * 1.45, .1))
        rbox(("iris_mesh", "iris_ring"), p, (.18, .18, .1), rot=(0, 0, math.degrees(a)), bevel=0)
    # The cloud lids and the cloud bank round the eye (an almond opening, wider than tall).
    lt = node("lid_top", root)
    lb = node("lid_bottom", root)
    lid("lid_top_mesh", True)
    lid("lid_bottom_mesh", False)
    for k in range(18):
        a = tau * k / 18
        ex, ey = cos(a) * (EYE_R * 2.0), sin(a) * (EYE_R * 1.05)
        rad = 2.2 + .9 * ((k * 5) % 3) / 2
        oval(("clouds", "cloud" if k % 3 else "cloud_light"), (ex * 1.05, ey * 1.2, -.5 + .4 * (k % 2)),
             (rad * 1.3, rad, rad), segs=14, rings=8)
    for s in (-1, 1):
        for k in range(3):
            oval(("clouds", "cloud"), (s * (EYE_R * (.95 + .35 * k)), (k - 1) * .6, EYE_R * .3),
                 (1.6 + .2 * k, 1.3, 1.3), segs=14, rings=8)
    finish("eyeball", mats, root, sharp=80)
    finish("iris_mesh", mats, iris, sharp=80)
    finish("lid_top_mesh", mats, lt, sharp=80)
    finish("lid_bottom_mesh", mats, lb, sharp=80)
    finish("clouds", mats, root, sharp=80)
    animate_eye({"iris": iris, "lid_top": lt, "lid_bottom": lb})
    return root


OPEN_TOP, OPEN_BOTTOM = 34.0, -24.0
SHUT_TOP, SHUT_BOTTOM = -13.0, 13.0


def animate_eye(nodes):
    """Clips: Closed (shut), Open (it shudders open), Blink, Look (loop: the iris snaps round)."""
    def snap(t):
        return 1 - exp(-t / .06) * cos(tau * t / .22) if t > 0 else 0.0

    def closed(t):   # shut, but stirring: the lids twitch, the eye rolls behind them
        w = tau * t / 2.0
        return {"lid_top": SHUT_TOP + .8 * sin(w * 3), "lid_bottom": SHUT_BOTTOM - .6 * sin(w * 2),
                "iris": (8 * sin(w), 3 * sin(2 * w))}

    def opening(t):
        k = 0.0
        if t > .3:
            k = .25 * snap(t - .3)
        if t > .75:
            k = .25 + .75 * snap(t - .75) if t < 1.6 else 1.0
        return {"lid_top": SHUT_TOP + (OPEN_TOP - SHUT_TOP) * k,
                "lid_bottom": SHUT_BOTTOM + (OPEN_BOTTOM - SHUT_BOTTOM) * k, "iris": (0, 0)}

    def blink(t):
        k = 1 - (sin(math.pi * min(1.0, t / .35)) if t < .35 else 0.0)
        return {"lid_top": SHUT_TOP + (OPEN_TOP - SHUT_TOP) * k,
                "lid_bottom": SHUT_BOTTOM + (OPEN_BOTTOM - SHUT_BOTTOM) * k, "iris": (0, 0)}

    LOOKS = [(0, 0), (-14, 8), (-14, 8), (6, -12), (10, 4), (0, 0)]

    def look(t):
        i = min(int(t / .8), len(LOOKS) - 2)
        a, b = LOOKS[i], LOOKS[i + 1]
        k = min(1.0, snap(t - i * .8))
        return {"lid_top": OPEN_TOP, "lid_bottom": OPEN_BOTTOM,
                "iris": (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k)}
    clips = {"Closed": (closed, 2.0), "Open": (opening, 1.6), "Blink": (blink, .5), "Look": (look, 4.0)}
    for e in nodes.values():
        e.rotation_mode = "QUATERNION"
    for clip, (f, dur) in clips.items():
        act = bpy.data.actions.new(clip)
        act.use_fake_user = True
        for e in nodes.values():
            e.animation_data_create().action = act
        frames = int(round(dur * 24))
        for fr in range(frames + 1):
            p = f(fr / 24 if not (clip in ("Look", "Closed") and fr == frames) else 0.0)
            rots = {"lid_top": (radians(-p["lid_top"]), 0, 0), "lid_bottom": (radians(-p["lid_bottom"]), 0, 0),
                    "iris": (radians(-p["iris"][1]), radians(p["iris"][0]), 0)}
            for n, e in nodes.items():
                loc = e.location.copy()
                e.matrix_basis = K.G2B @ K.euler_g(*rots[n]) @ K.B2G
                e.location = loc
                e.keyframe_insert("location", frame=fr)
                e.keyframe_insert("rotation_quaternion", frame=fr)
        for e in nodes.values():
            ad = e.animation_data
            tr = ad.nla_tracks.new()
            tr.name = clip
            st = tr.strips.new(clip, 0, act)
            st.action_slot = ad.action_slot
            ad.action = None
    # Rest: open, looking ahead.
    for n, e in nodes.items():
        loc = e.location.copy()
        r = {"lid_top": (radians(-OPEN_TOP), 0, 0), "lid_bottom": (radians(-OPEN_BOTTOM), 0, 0)}.get(n, (0, 0, 0))
        e.matrix_basis = K.G2B @ K.euler_g(*r) @ K.B2G
        e.location = loc


def render_piece(name, root, out):
    """Review renders of one piece against the night sky."""
    os.makedirs(out, exist_ok=True)
    cam = K.render_setup((800, 600))
    bg = bpy.context.scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.012, 0.016, 0.04, 1)
    shots = {"stage": [("top", (0, 0, 0), 0, 89, 46), ("q34", (0, -1, 0), 30, 28, 44), ("edge", (2, -.6, 15.6), 200, 14, 7)],
             "screen_frame": [("front", (0, 4, 0), 180, 10, 44), ("q34", (0, 4, 0), 145, 25, 44)],
             "firecracker": [("q34", (0, 0, 0), 30, 30, 3.4), ("top", (0, 0, 0), 0, 80, 3.4)],
             "green_eye": [("front", (0, 0, 0), 180, 0, 40)]}[name]
    for tag, tg, yaw, pitch, dist in shots:
        K.shoot(cam, f"{out}/{name}_{tag}.png", tg, yaw, pitch, dist, lens=50)
    if name == "green_eye":
        for e in [o for o in root.children_recursive if o.name in ("lid_top", "lid_bottom")]:
            e.animation_data.use_nla = False
            loc = e.location.copy()
            e.matrix_basis = K.G2B @ K.euler_g(radians(-SHUT_TOP if e.name == "lid_top" else -SHUT_BOTTOM), 0, 0) @ K.B2G
            e.location = loc
        bpy.context.view_layer.update()
        K.shoot(cam, f"{out}/{name}_closed.png", (0, 0, 0), 180, 0, 40, lens=50)


PIECES = {"stage": build_stage, "screen_frame": build_screen, "firecracker": build_firecracker,
          "green_eye": build_eye}


def main():
    blend, render = parse_args()
    for name, fn in PIECES.items():
        reset()
        mats = materials()
        root = fn(mats)
        bpy.context.view_layer.update()
        export(root, OUT / f"{name}.glb", anims=(name == "green_eye"), uvs=(name == "screen_frame"))
        if blend:
            bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"puppet_stage_{name}.blend"))
        if render:
            render_piece(name, root, render)


if __name__ == "__main__":
    sys.path.insert(0, str(HERE))
    main()
