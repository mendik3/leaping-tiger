"""The Marionette Nian, Boss of rung 4 of the Boss Rush ladder (docs/boss-nian.md):

    blender -b --python art/blender/bosses/nian.py                       # -> assets/bosses/nian.glb
    blender -b --python art/blender/bosses/nian.py -- --blend            # also saves art/blender/bosses/nian.blend
    blender -b --python art/blender/bosses/nian.py -- --out /tmp/n.glb --render /tmp/nian_renders

--render <dir> also renders the review frames (nian_sheets.py lays them out).

Space: the game's metres, Y up, the snout along -Z, its right is +X (tiger_kit's
G2B turns that into Blender's frame and the glTF exporter turns it back). Built at
1:1 for the game: about 8.1 m nose to tail, 4.8 m wide at the paws, 6.9 m to the
horn tip. Styled after concept option 2 (art/concepts/nian/option_2.jpg), the shadow puppet. Origin on the floor under the middle of its body; paws on the floor (y = 0)
at rest, and every clip hangs it HANG m higher, dangling, except Collapse.

A marionette, so it is rigid parts on hinges, no skin: every part is a mesh hanging
on a pivot node that the clips turn (object animation, not bones). The contract:

    Nian                         root (never animated)
      body                       chest and middle barrel; the root of the motion
        head                     neck hinge > jaw, ear_l, ear_r; string_head on its crown
        leg_fl, leg_fr           shoulder hinges > shin_f? (knee) > paw_f? (ankle);
                                 string_fl / string_fr on top of each knee
        hips                     the rump segment's hinge
          leg_hl, leg_hr         hip hinges > shin_h? > paw_h?; string_hl / string_hr on the knees
          tail > tail_2 > tail_3
    <pivot>_mesh                 the meshes of each pivot (one per pivot, a surface per material)

The string_* nodes are empties at the centre of a gold eyelet ring: the client draws
the green cables from them up into the sky. Clips (60 fps, see CLIPS): Idle, Swipe_L,
Swipe_R, Stomp_L, Stomp_R, HornCharge, HornRun, Dance, Flinch, Cower, Rage,
Collapse, and per limb (fl, fr, hl, hr, head) LimbCut_<limb> (the one-shot flop when its
string is cut) and LimbLimp_<limb> (the looping dangle after). LimbCut_/LimbLimp_ key
only that limb's nodes, as absolute local poses: play them over the main clip (a
second AnimationPlayer after the first, or an AnimationTree filter) so the limb flops
whatever the rest does.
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

FPS = 60              # keyed every frame the game draws, so a snap's ease and overshoot show (24 lost them)
HANG = 0.12            # how high its strings hold it in every clip: the paws dangle just off the floor


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, blend, render = ROOT / "assets" / "bosses" / "nian.glb", False, None
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out, i = Path(argv[i + 1]), i + 1
        elif argv[i] == "--blend":
            blend = True
        elif argv[i] == "--render":
            render, i = argv[i + 1], i + 1
        i += 1
    return out, blend, render


# Limited palette (concept option 2, the shadow puppet): orange, red, teal and cream painted
# plates on a dark wooden frame, gold rivets and horn.
PALETTE = {
    "orange": ("e3832b", .45), "red": ("c23b2b", .45), "teal": ("2a9184", .5), "cream": ("f0e0bd", .55),
    "wood": ("5e3a24", .6), "gold": ("e3ab3c", .3), "brow": ("33201a", .5), "iris": ("c98a2a", .35),
    "pupil": ("120e10", .25), "mouth": ("3b0f15", .7), "tongue": ("d9586a", .5), "claw": ("4a2e22", .5),
}
METAL = {"gold": .45}

meshes = defaultdict(bmesh.new)          # (pivot, material) -> bmesh, in Godot world space
pivots = {}                              # name -> (Godot world position, parent name)
order = []


def pivot(name, pos, parent):
    pivots[name] = (Vector(pos), parent)
    order.append(name)


# --- Primitives (Godot space) ------------------------------------------------------

def frame_of(d):
    d = Vector(d).normalized()
    ref = Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))
    u = d.cross(ref).normalized()
    v = d.cross(u).normalized()
    return u, v


def lathe(piv, col, a, b, profile, sides=16, ridge=0.0):
    """A surface of revolution from a to b: profile [(t, r)], t 0..1 along it. Capped."""
    bm = meshes[piv, col]
    a, b = Vector(a), Vector(b)
    d = b - a
    u, v = frame_of(d)
    rings = []
    for t, r in profile:
        c = a + d * t
        ring = []
        for j in range(sides):
            ang = tau * j / sides
            rr = max(r, .002) * (1 + ridge * (1 if j % 2 else -1))
            ring.append(bm.verts.new(c + (u * cos(ang) + v * sin(ang)) * rr))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def cyl(piv, col, a, b, r0, r1=None, sides=16):
    lathe(piv, col, a, b, [(0, r0), (1, r0 if r1 is None else r1)], sides)


def oval(piv, col, centre, radii, rot=(0, 0, 0), segs=16, rings=10):
    K.ellipsoid(meshes[piv, col], centre, radii, tuple(radians(x) for x in rot), segs=segs, rings=rings)


def ball(piv, col, centre, r, segs=8, rings=5):
    oval(piv, col, centre, (r, r, r), segs=segs, rings=rings)


def torus(piv, col, centre, normal, R, r, segs=24, sides=8):
    bm = meshes[piv, col]
    c = Vector(centre)
    u, v = frame_of(normal)
    n = Vector(normal).normalized()
    rings = []
    for i in range(segs):
        a = tau * i / segs
        radial = u * cos(a) + v * sin(a)
        rings.append([bm.verts.new(c + radial * (R + r * cos(tau * j / sides)) + n * r * sin(tau * j / sides))
                      for j in range(sides)])
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % segs]
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r1[j], r1[k], r0[k]))


def rbox(piv, col, centre, size, rot=(0, 0, 0), bevel=.05, segs=2):
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1.0)
    for vert in t.verts:
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
    bmesh.ops.bevel(t, geom=t.edges[:], offset=min(bevel, min(size) * .45), segments=segs, affect="EDGES",
                    profile=.5, clamp_overlap=True)
    t.transform(Matrix.Translation(Vector(centre)) @ Euler([radians(x) for x in rot], "YXZ").to_matrix().to_4x4())
    me = bpy.data.meshes.new("_t")
    t.to_mesh(me)
    t.free()
    meshes[piv, col].from_mesh(me)
    bpy.data.meshes.remove(me)


def sweep(piv, col, sections, across=(1, 0, 0), sides=12, steps=3):
    """A solid through (x, y, z, half-width, half-depth) sections (Catmull-Rom), capped."""
    bm = meshes[piv, col]
    points = [Vector(s) for s in sections]
    samples = []
    for i, a in enumerate(points[:-1]):
        p, b, q = points[max(0, i - 1)], points[i + 1], points[min(i + 2, len(points) - 1)]
        for step in range(steps):
            t = step / steps
            samples.append((2 * a + (-p + b) * t + (2 * p - 5 * a + 4 * b - q) * t * t
                            + (-p + 3 * a - 3 * b + q) * t * t * t) * .5)
    samples.append(points[-1])
    centres = [Vector(s[:3]) for s in samples]
    rings = []
    for i, (c, s) in enumerate(zip(centres, samples)):
        d = (centres[min(i + 1, len(samples) - 1)] - centres[max(i - 1, 0)]).normalized()
        v = d.cross(Vector(across))
        if v.length < 1e-4:
            v = d.cross(Vector((0, 0, 1)))
        v.normalize()
        u = v.cross(d).normalized()
        rings.append([bm.verts.new(c + u * (max(.002, s[3]) * cos(tau * j / sides))
                                   + v * (max(.002, s[4]) * sin(tau * j / sides))) for j in range(sides)])
    for r0, r1 in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def eyelet(piv, at):
    """The gold ring a green cable threads through, on a short black post."""
    at = Vector(at)
    cyl(piv, "wood", at - Vector((0, .22, 0)), at - Vector((0, .05, 0)), .09, .07, sides=10)
    torus(piv, "gold", at + Vector((0, .04, 0)), (0, 1, 0), .17, .045, segs=20, sides=8)
    ball(piv, "gold", at - Vector((0, .02, 0)), .09)


def petal(piv, col, base, d, n, length, width, thick=.04, curl=0.0):
    """A flat painted frill petal (a shadow-puppet plate) from base along d, lying in the
    plane with normal n, its tip curling along n by curl x length."""
    base, d, n = Vector(base), Vector(d).normalized(), Vector(n).normalized()
    secs = []
    for t, k in ((0, .40), (.3, 1.0), (.62, .88), (.86, .48), (1, .05)):
        p = base + d * length * t + n * curl * length * t * t
        secs.append((p.x, p.y, p.z, thick, width * k))
    sweep(piv, col, secs, across=tuple(n), sides=6, steps=1)


def frill(piv, base, d, n, length, width, outer="teal", inner="cream", curl=.15):
    """A two-tone frill petal: a coloured plate with a smaller cream plate painted on it."""
    n = Vector(n).normalized()
    petal(piv, outer, base, d, n, length, width, curl=curl)
    petal(piv, inner, Vector(base) + n * .05 + Vector(d).normalized() * length * .06, d, n,
          length * .66, width * .55, thick=.03, curl=curl)


def hinge(piv, centre, axis, R, pins=6):
    """A riveted joint medallion, painted like the puppet's: a cream rim, a red ring, a gold boss."""
    c = Vector(centre)
    n = Vector(axis).normalized()
    K.disc(meshes[piv, "cream"], c, n, (R, R, R * .22), segs=16, rings=5)
    K.disc(meshes[piv, "red"], c + n * R * .12, n, (R * .72, R * .72, R * .16), segs=16, rings=4)
    K.disc(meshes[piv, "gold"], c + n * R * .24, n, (R * .30, R * .30, R * .14), segs=12, rings=4)
    u, v = frame_of(n)
    for i in range(pins):
        a = tau * (i + .5) / pins
        ball(piv, "gold", c + n * R * .14 + (u * cos(a) + v * sin(a)) * R * .86, R * .075, segs=6, rings=4)


# --- The body: a barrel of painted plates on a wooden frame, petal scales down its back ---

BODY_Y = 2.9
SEGMENTS = [("body", -1.75, -0.55), ("body", -0.43, 0.47), ("hips", 0.59, 1.70)]


def radii_at(z):
    """The barrel's half-width and half-height at z: full in the chest, rounding off at the rump."""
    rx = 1.22 - .10 * max(0.0, (z - .6) / 1.1) ** 2
    ry = .96 - .12 * max(0.0, (z - .6) / 1.1) ** 2 + .04 * max(0.0, (-z - .6) / 1.2)
    return rx, ry


def se(theta, rx, ry, n=2.6):
    """A superellipse point (boxy oval) at angle theta from the top, toward +X."""
    s, c = sin(theta), cos(theta)
    x = rx * math.copysign(abs(s) ** (2 / n), s)
    y = ry * math.copysign(abs(c) ** (2 / n), c)
    return x, y


def panel(piv, col, z0, z1, a0, a1, lift=.05, thick=.07, nu=5, nz=2):
    """A flat-faceted plate on the barrel between angles a0..a1 (deg from the top) and z0..z1."""
    bm = meshes[piv, col]
    outer, inner = [], []
    for i in range(nz + 1):
        z = z0 + (z1 - z0) * i / nz
        rx, ry = radii_at(z)
        orow, irow = [], []
        for j in range(nu + 1):
            th = radians(a0 + (a1 - a0) * j / nu)
            x, y = se(th, rx, ry)
            n = Vector((x / rx ** 2, y / ry ** 2, 0)).normalized()
            p = Vector((x, BODY_Y + y, z))
            irow.append(bm.verts.new(p + n * lift))
            orow.append(bm.verts.new(p + n * (lift + thick)))
        outer.append(orow)
        inner.append(irow)
    for i in range(nz):
        for j in range(nu):
            bm.faces.new((outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]))
            bm.faces.new((inner[i][j], inner[i + 1][j], inner[i + 1][j + 1], inner[i][j + 1]))
    for i in range(nz):   # the plate's edges
        for j in (0, nu):
            bm.faces.new((outer[i][j], outer[i + 1][j], inner[i + 1][j], inner[i][j]))
    for i in (0, nz):
        for j in range(nu):
            bm.faces.new((outer[i][j], inner[i][j], inner[i][j + 1], outer[i][j + 1]))


def on_barrel(theta_deg, z, lift):
    rx, ry = radii_at(z)
    th = radians(theta_deg)
    x, y = se(th, rx, ry)
    n = Vector((x / rx ** 2, y / ry ** 2, 0)).normalized()
    return Vector((x, BODY_Y + y, z)) + n * lift, n


def barrel_ring(piv, col, z, lift, r, n=28):
    bm = meshes[piv, col]
    pts = [on_barrel(360 * i / n, z, lift)[0] for i in range(n)]
    rings = []
    for i, p in enumerate(pts):
        t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        out = on_barrel(360 * i / n, z, 0)[1]
        v = t.cross(out).normalized()
        rings.append([bm.verts.new(p + (out * cos(tau * j / 6) + v * sin(tau * j / 6)) * r) for j in range(6)])
    for i in range(n):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for j in range(6):
            k = (j + 1) % 6
            bm.faces.new((r0[j], r0[k], r1[k], r1[j]))


PANELS = [(-58, 58, "orange"), (63, 118, "red"), (-118, -63, "red"),
          (123, 168, "cream"), (-168, -123, "cream")]
SCALE_COLS = ["red", "teal", "orange", "red", "cream"]


def back_scales(piv, z0, z1, row0):
    """Rows of petal plates lying back along the spine, like the puppet's painted scales:
    the colourful top the match camera looks down on."""
    rows = max(1, int(round((z1 - z0) / .36)))
    for r in range(rows):
        z = z0 + (z1 - z0) * r / rows
        col = SCALE_COLS[(row0 + r) % len(SCALE_COLS)]
        off = 8 if (row0 + r) % 2 else 0
        for a in range(-72 + off, 73, 16):
            p, n = on_barrel(a, z, .14)
            d = Vector((0, 0, 1)) + n * .18
            petal(piv, col, p, d, n, .62, .30, thick=.035, curl=-.12)


def build_body():
    row = 0
    for piv, z0, z1 in SEGMENTS:
        # The wooden frame under the plates.
        secs = []
        for i in range(7):
            z = z0 - .05 + (z1 - z0 + .1) * i / 6
            rx, ry = radii_at(z)
            secs.append((0, BODY_Y, z, rx * .97, ry * .97))
        sweep(piv, "wood", secs, across=(1, 0, 0), sides=20, steps=2)
        for a0, a1, col in PANELS:
            panel(piv, col, z0 + .05, z1 - .05, a0, a1)
            # Gold rivets at the plate's corners; a painted swirl boss on the side plates.
            for zz in (z0 + .14, z1 - .14):
                for aa in (a0 + 5, a1 - 5):
                    p, n = on_barrel(aa, zz, .13)
                    ball(piv, "gold", p, .055, segs=6, rings=4)
            if col == "red":
                p, n = on_barrel((a0 + a1) / 2, (z0 + z1) / 2, .12)
                K.disc(meshes[piv, "cream"], p, n, (.26, .26, .05), segs=12, rings=4)
                K.disc(meshes[piv, "orange"], p + n * .04, n, (.16, .16, .03), segs=10, rings=3)
                K.disc(meshes[piv, "gold"], p + n * .07, n, (.06, .06, .03), segs=6, rings=2)
        for z in (z0, z1):
            barrel_ring(piv, "gold", z, .07, .06)
        back_scales(piv, z0 + .1, z1 - .02, row)
        row += 3
    # Domed caps on the chest and the rump.
    oval("body", "red", (0, BODY_Y, -1.82), (1.05, .84, .26), segs=16, rings=8)
    oval("hips", "orange", (0, BODY_Y - .02, 1.71), (1.0, .76, .34), segs=16, rings=8)
    K.disc(meshes["hips", "cream"], (0, BODY_Y, 2.03), (0, 0, 1), (.34, .34, .05), segs=12, rings=4)
    K.disc(meshes["hips", "red"], (0, BODY_Y, 2.07), (0, 0, 1), (.20, .20, .04), segs=10, rings=3)
    # The wooden keel under the belly (the puppet's frame), and the neck: gold and wood rings.
    cyl("body", "wood", (0, BODY_Y - .92, -1.6), (0, BODY_Y - .92, .45), .09, sides=8)
    for k in range(3):
        z = -1.98 - k * .17
        torus("body", "wood" if k % 2 else "gold", (0, 3.12 + k * .05, z), (0, .2, -1), .55 - k * .03, .09,
              segs=20, sides=6)
    cyl("body", "wood", (0, 3.05, -1.85), (0, 3.25, -2.35), .5, .46, sides=12)


# --- Legs -------------------------------------------------------------------------------

def build_leg(side, front):
    """side -1 left, +1 right. Pivots: leg_xx (shoulder or hip), shin_xx (knee), paw_xx (ankle)."""
    tag = ("f" if front else "h") + ("l" if side < 0 else "r")
    parent = "body" if front else "hips"
    s = side
    if front:
        S = Vector((s * 1.22, 2.55, -1.15))
        Kn = Vector((s * 1.92, 1.36, -1.32))
        A = Vector((s * 1.98, .44, -1.44))
        r_up, r_low = (.46, .33), (.32, .27)
    else:
        S = Vector((s * 1.18, 2.50, 1.15))
        Kn = Vector((s * 1.86, 1.50, .74))
        A = Vector((s * 1.94, .44, 1.20))
        r_up, r_low = (.52, .35), (.32, .27)
    pivot("leg_" + tag, S, parent)
    pivot("shin_" + tag, Kn, "leg_" + tag)
    pivot("paw_" + tag, A, "shin_" + tag)
    leg, shin, paw = "leg_" + tag, "shin_" + tag, "paw_" + tag
    # The big riveted joint medallion on the barrel's side, the thigh hanging from it.
    out = Vector((s, -.15, 0)).normalized()
    hinge(parent, S + out * .16, out, .64, pins=8)
    d = (Kn - S).normalized()
    # Faceted (8-sided) limbs: flat plates made solid.
    lathe(leg, "orange", S + d * .05, Kn - d * .12,
          [(0, r_up[0] * .92), (.12, r_up[0]), (.6, (r_up[0] + r_up[1]) / 2 + .02), (1, r_up[1])], sides=8)
    lathe(leg, "gold", Kn - d * .34, Kn - d * .22, [(0, r_up[1] * 1.12), (1, r_up[1] * 1.12)], sides=8)
    # A red plate riveted down the outside of the thigh.
    mid = S.lerp(Kn, .55)
    K.disc(meshes[leg, "red"], mid + out * ((r_up[0] + r_up[1]) / 2 + .01), out, (.24, .36, .06), segs=6, rings=2)
    ball(leg, "gold", mid + out * ((r_up[0] + r_up[1]) / 2 + .07), .06, segs=6, rings=4)
    # The knee: a wooden ball with medallions both sides (axis across the leg).
    ball(shin, "wood", Kn, .27, segs=10, rings=6)
    axis = Vector((1, 0, 0))
    hinge(shin, Kn + axis * s * .25, axis * s, .24, pins=5)
    hinge(shin, Kn - axis * s * .25, -axis * s, .18, pins=4)
    # The string's eyelet on top of the knee: on the thigh, so a yank lifts the knee.
    eye_at = Kn + Vector((s * .10, .42, 0))
    eyelet(leg, eye_at)
    pivot("string_" + tag, eye_at + Vector((0, .06, 0)), leg)
    # The shin: a red six-sided greave, gold bands, a cream cuff at the ankle.
    e = (A - Kn).normalized()
    lathe(shin, "red", Kn + e * .1, A - e * .1, [(0, r_low[0]), (.5, (r_low[0] + r_low[1]) / 2 + .02), (1, r_low[1])],
          sides=6)
    for t in (.2, .78):
        lathe(shin, "gold", Kn.lerp(A, t - .04), Kn.lerp(A, t + .04), [(0, r_low[0] * 1.1), (1, r_low[1] * 1.12)],
              sides=6)
    # The paw: an ankle ball, a cream carved paw, four dark claws forward.
    ball(paw, "wood", A, .24, segs=10, rings=6)
    torus(paw, "gold", A + Vector((0, -.08, 0)), (0, 1, 0), .29, .07, segs=12, sides=6)
    pc = A + Vector((0, -.22, -.22))
    rbox(paw, "cream", pc, (.84, .42, 1.0), bevel=.17, segs=2)
    rbox(paw, "wood", pc + Vector((0, -.19, .02)), (.86, .06, 1.02), bevel=.03, segs=1)
    for k in (-1.5, -.5, .5, 1.5):
        base = pc + Vector((k * .19, -.06, -.47))
        sweep(paw, "claw", [(*base, .065, .06), (*(base + Vector((0, -.04, -.12))), .05, .045),
                            (*(base + Vector((0, -.12, -.20))), .01, .01)], across=(1, 0, 0), sides=6, steps=2)
    return S, Kn, A


# --- The head -----------------------------------------------------------------------------

NECK = Vector((0, 3.25, -2.15))
HEAD_SCALE = 1.24
JAW_OPEN = 16
HEAD_PARTS = ["head", "jaw", "ear_l", "ear_r"]


def build_head():
    pivot("head", NECK, "body")
    pivot("jaw", (0, 3.42, -2.55), "head")
    h = "head"
    # The lion-dance skull: a broad, high orange dome, a cream muzzle below the eyes.
    oval(h, "orange", (0, 4.00, -2.95), (1.12, .98, .95), segs=16, rings=10)
    oval(h, "orange", (0, 4.45, -3.05), (.92, .60, .78), segs=16, rings=8)
    oval(h, "cream", (0, 3.72, -3.62), (.88, .46, .50), segs=16, rings=8)      # the muzzle
    oval(h, "red", (0, 3.95, -2.40), (1.02, .92, .45), segs=16, rings=8)        # behind the collar
    # Puffed cream cheeks, a red swirl painted on each.
    for s in (-1, 1):
        c = Vector((s * .92, 3.62, -3.22))
        oval(h, "cream", c, (.46, .42, .46), segs=12, rings=8)
        n = Vector((s * .8, .1, -.6)).normalized()
        K.disc(meshes[h, "red"], c + n * .44, n, (.18, .18, .04), segs=10, rings=3)
        K.disc(meshes[h, "cream"], c + n * .47, n, (.08, .08, .03), segs=8, rings=2)
    # Big round painted eyes high on the head (they read from the match camera above):
    # cream, an amber iris, a dark outline, a red lid, and bold dark brows with cream flicks.
    for s in (-1, 1):
        c = Vector((s * .52, 4.42, -3.48))
        R = .42
        ball(h, "cream", c, R, segs=14, rings=8)
        look = Vector((s * .10, .22, -1)).normalized()
        cap = c + look * R * .80
        K.disc(meshes[h, "iris"], cap, look, (R * .60, R * .60, R * .28), segs=14, rings=5)
        K.disc(meshes[h, "pupil"], cap + look * .11, look, (R * .34, R * .34, R * .08), segs=10, rings=4)
        K.disc(meshes[h, "cream"], cap + look * .16 + Vector((-s * .07, .09, 0)), look, (.06, .07, .03), segs=8, rings=3)
        torus(h, "brow", c + Vector((0, 0, -.08)), (s * .15, .35, -1), R * .98, .06, segs=18, sides=6)
        lid = Vector((s * .15, 1, -.1)).normalized()
        K.disc(meshes[h, "red"], c + lid * R * .90, lid, (R * .90, R * .50, R * .18), segs=14, rings=6)
        sweep(h, "brow", [(s * .10, 4.86, -3.74, .09, .10), (s * .42, 5.02, -3.70, .16, .14),
                          (s * .78, 5.04, -3.44, .15, .13), (s * 1.02, 5.14, -3.06, .09, .08),
                          (s * 1.10, 5.30, -2.90, .02, .02)], across=(0, 0, 1), sides=8)
        # The cream fur painted above the brow (the mask's white flash).
        sweep(h, "cream", [(s * .16, 4.98, -3.62, .07, .05), (s * .46, 5.14, -3.56, .13, .07),
                           (s * .80, 5.15, -3.30, .12, .07), (s * 1.0, 5.22, -2.96, .06, .04),
                           (s * 1.04, 5.34, -2.82, .015, .015)], across=(0, 0, 1), sides=6)
    # The nose: a big red ball, dark nostrils, a teal mark painted up the bridge.
    ball(h, "red", (0, 3.92, -4.06), .28, segs=12, rings=8)
    for s in (-1, 1):
        K.disc(meshes[h, "brow"], (s * .11, 3.82, -4.26), (s * .3, -.4, -1), (.07, .05, .03), segs=8, rings=3)
    K.disc(meshes[h, "teal"], (0, 4.26, -3.93), (0, .45, -1), (.14, .24, .05), segs=8, rings=3)
    # The single gold horn: a faceted cone rising off the forehead from a red jewel collar.
    path = [(0, 4.86, -3.05, .32, .32), (0, 5.32, -3.14, .25, .25), (0, 5.76, -3.24, .15, .15),
            (0, 6.08, -3.34, .05, .05), (0, 6.22, -3.38, .01, .01)]
    sweep(h, "gold", path, across=(1, 0, 0), sides=8, steps=3)
    lathe(h, "red", Vector((0, 4.86, -3.05)), Vector((0, 5.08, -3.09)), [(0, .40), (1, .36)], sides=8)
    K.disc(meshes[h, "red"], (0, 4.70, -3.30), (0, .6, -.8), (.20, .20, .06), segs=10, rings=3)
    torus(h, "gold", (0, 4.72, -3.32), (0, .6, -.8), .21, .04, segs=12, sides=6)
    # The painted grin: a red lip sweeping up at the corners, square cream teeth, fangs.
    lip = []
    for i in range(11):
        u = -1 + 2 * i / 10
        lip.append(Vector((u * .98, 3.40 + .30 * u ** 4 + .05 * u ** 2, -3.98 + .78 * u ** 2)))
    sweep(h, "red", [(*p, .09, .09) for p in lip], across=(0, 0, 1), sides=6, steps=3)
    for i in range(1, 10):
        p = lip[i]
        if i in (2, 8):
            sweep(h, "cream", [(p.x, p.y - .02, p.z, .08, .07), (p.x * 1.02, p.y - .22, p.z - .02, .05, .045),
                               (p.x * 1.04, p.y - .38, p.z - .04, .01, .01)], across=(1, 0, 0), sides=6, steps=2)
        else:
            rbox(h, "cream", p + Vector((0, -.11, .03)), (.15, .16, .12), rot=(0, -math.degrees(math.atan2(p.x, 1.5)), 0),
                 bevel=.035, segs=1)
    oval(h, "mouth", (0, 3.30, -3.30), (.86, .34, .62), segs=14, rings=8)
    # The jaw: a cream chin on its hinge, a red lip, lower teeth, a tongue, a frilled beard.
    j = "jaw"
    oval(j, "cream", (0, 3.00, -3.30), (.86, .26, .74), segs=16, rings=8)
    oval(j, "tongue", (0, 3.20, -3.32), (.46, .07, .48), segs=12, rings=6)
    jlip = []
    for i in range(11):
        u = -1 + 2 * i / 10
        jlip.append(Vector((u * .90, 3.20 + .22 * u ** 4, -3.96 + .74 * u ** 2)))
    sweep(j, "red", [(*p, .08, .08) for p in jlip], across=(0, 0, 1), sides=6, steps=3)
    for i in range(2, 9):
        p = jlip[i]
        rbox(j, "cream", p + Vector((0, .09, .03)), (.13, .13, .11), rot=(0, -math.degrees(math.atan2(p.x, 1.5)), 0),
             bevel=.03, segs=1)
    for x in (-.40, 0, .40):
        b = Vector((x, 2.86, -3.50 + abs(x) * .3))
        frill(j, b, (x * .5, -1, -.25), (0, -.25, -1), .70 if x else .82, .26, curl=.2)
    # Ears: upright orange cat ears on hinges, cream inside with a red mark.
    for s in (-1, 1):
        e = "ear_" + ("l" if s < 0 else "r")
        base = Vector((s * .86, 4.74, -2.68))
        pivot(e, base, "head")
        sweep(e, "orange", [(*base, .24, .12), (*(base + Vector((s * .16, .34, -.02))), .26, .11),
                            (*(base + Vector((s * .26, .66, .02))), .03, .03)], across=(0, 0, 1), sides=6)
        sweep(e, "cream", [(*(base + Vector((0, .06, -.10))), .14, .04),
                           (*(base + Vector((s * .15, .36, -.11))), .15, .04),
                           (*(base + Vector((s * .23, .58, -.07))), .02, .02)], across=(0, 0, 1), sides=6)
        K.disc(meshes[e, "red"], base + Vector((s * .12, .28, -.17)), (0, .1, -1), (.06, .10, .03), segs=8, rings=2)
    # The frilled collar: a ring of teal-and-cream petal plates round the face, red and orange
    # ones lying back over the crown and neck as the mane, so the head reads as a lion's from above.
    C = Vector((0, 3.86, -2.62))
    for ring, (n_p, rr, length, width, off) in enumerate(((16, 1.0, 1.05, .34, 0.0), (16, .92, .80, .26, .5))):
        for i in range(n_p):
            a = tau * (i + off) / n_p - math.pi      # 0 at the bottom, round through the sides
            a_top = abs(((a + math.pi) % tau) - math.pi)   # 0 at the top
            r = Vector((sin(a), cos(a), 0))
            base = C + Vector((r.x * 1.06 * rr, r.y * .98 * rr, .10 * ring))
            tang = Vector((cos(a), -sin(a), 0))
            if a_top < radians(55):            # the mane: lying back over the crown
                d = (r * .35 + Vector((0, .05, 1))).normalized()
                outer, inner = ("red", "orange") if i % 2 else ("orange", "red")
            else:
                d = (r * .85 + Vector((0, 0, .55))).normalized()
                outer, inner = ("teal", "cream") if ring == 0 else ("red", "orange")
            n = d.cross(tang).normalized()
            if n.z > 0:
                n = -n
            frill(h, base, d, n, length * (1.12 if a_top < radians(55) else 1.0), width, outer, inner,
                  curl=.18 if ring == 0 else .10)
    # A second row of mane plates down the back of the neck.
    for k, a in enumerate(range(-50, 51, 25)):
        ar = radians(a)
        base = Vector((sin(ar) * .85, 3.86 + cos(ar) * .78, -2.05))
        d = Vector((sin(ar) * .4, -.05, 1)).normalized()
        n = Vector((sin(ar), cos(ar), 0)).normalized()
        petal(h, "teal" if k % 2 else "red", base, d, n, .95, .32, curl=.1)
    # The crown: the head's string eyelet, behind the horn.
    at = Vector((0, 5.10, -2.62))
    eyelet(h, at)
    pivot("string_head", at + Vector((0, .06, 0)), "head")


# --- Tail ---------------------------------------------------------------------------------

def build_tail():
    pts = [Vector((0, 3.30, 1.96)), Vector((0, 3.72, 2.44)), Vector((0, 4.20, 2.68)), Vector((0, 4.62, 2.58))]
    names = ["tail", "tail_2", "tail_3"]
    for k, nm in enumerate(names):
        pivot(nm, pts[k], "hips" if k == 0 else names[k - 1])
        a, b = pts[k], pts[k + 1]
        d = (b - a).normalized()
        ball(nm, "wood", a, .17 - .025 * k, segs=8, rings=5)
        lathe(nm, "orange" if k != 1 else "red", a + d * .1, b - d * .08,
              [(0, .17 - .03 * k), (1, .14 - .03 * k)], sides=6)
        lathe(nm, "gold", a.lerp(b, .5) - d * .04, a.lerp(b, .5) + d * .04, [(0, .18 - .03 * k), (1, .18 - .03 * k)],
              sides=6)
    tip = pts[-1]
    ball("tail_3", "gold", tip, .14, segs=8, rings=5)
    # The tuft: a fan of frilled plates, like the puppet's painted flame.
    for k, a in enumerate(range(-70, 71, 28)):
        ar = radians(a)
        d = Vector((sin(ar) * .9, cos(ar) * .7 + .3, .45)).normalized()
        frill("tail_3", tip, d, (0, 0, -1) if abs(a) < 60 else (cos(ar) * .3, 0, -1), .80, .30,
              ("red", "teal", "orange")[k % 3], "cream", curl=.15)


# --- Assembly -------------------------------------------------------------------------------

def build():
    pivot("body", (0, BODY_Y, -.40), None)
    pivot("hips", (0, BODY_Y, .53), "body")
    build_body()
    for s in (-1, 1):
        build_leg(s, True)
        build_leg(s, False)
    build_head()
    build_tail()
    # The jaw hangs open at rest: the big painted grin, teeth and tongue on show.
    jaw_at = pivots["jaw"][0]
    m = Matrix.Translation(jaw_at) @ Matrix.Rotation(radians(-JAW_OPEN), 4, "X") @ Matrix.Translation(-jaw_at)
    for (piv, col), bm in meshes.items():
        if piv == "jaw":
            bm.transform(m)
    # A big head for a toy-like read: scaled up about the neck hinge.
    m = Matrix.Translation(NECK) @ Matrix.Scale(HEAD_SCALE, 4) @ Matrix.Translation(-NECK)
    for (piv, col), bm in meshes.items():
        if piv in HEAD_PARTS:
            bm.transform(m)
    for n in HEAD_PARTS + ["string_head"]:
        if n != "head":
            pos, parent = pivots[n]
            pivots[n] = (m @ pos, parent)


def make_objects():
    mats = {}
    for name, (hexc, rough) in PALETTE.items():
        m = K.mat(name, hexc, rough)
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Metallic"].default_value = METAL.get(name, 0.0)
        mats[name] = m
    root = bpy.data.objects.new("Nian", None)
    bpy.context.collection.objects.link(root)
    empties = {}
    for name in order:
        pos, parent = pivots[name]
        empties[name] = K.empty(name, tuple(pos), empties[parent] if parent else root)
    by_pivot = defaultdict(list)
    for (piv, col), bm in meshes.items():
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ob = K.obj_from_bm(f"{piv}_{col}", bm, mats[col])
        by_pivot[piv].append(ob)
    parts = []
    for piv, obs in by_pivot.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = obs[0]
        ob.name = ob.data.name = piv + "_mesh"
        ob.data.set_sharp_from_angle(angle=radians(48))
        parts.append((ob, piv))
    K.bake_ao([p for p, _ in parts], rays=16, dist=.6, floor=.62, height=4.0, height_k=.12)
    for ob, piv in parts:
        K.hang(ob, empties[piv])
    return root, empties, [p for p, _ in parts]


# --- Animation ------------------------------------------------------------------------------

LIMBS = {"fl": ["leg_fl", "shin_fl", "paw_fl"], "fr": ["leg_fr", "shin_fr", "paw_fr"],
         "hl": ["leg_hl", "shin_hl", "paw_hl"], "hr": ["leg_hr", "shin_hr", "paw_hr"],
         "head": ["head", "jaw", "ear_l", "ear_r"]}
ANIMATED = ["body", "hips", "head", "jaw", "ear_l", "ear_r", "tail", "tail_2", "tail_3"] + \
    [n for k in ("fl", "fr", "hl", "hr") for n in LIMBS[k]]
# Children trail their parent's snap a moment (a puppet's loose joints).
LAG = {"shin": .035, "paw": .07, "jaw": .04, "ear": .06, "tail_2": .05, "tail_3": .10, "tail": .02}


def lag_of(name):
    for k, v in LAG.items():
        if name.startswith(k):
            return v
    return 0.0


def snap_e(tau_s, span):
    """A string yank: there in ~0.06 s, overshooting about 13 %, settled in ~0.3 s (a touch softer than
    a pop, so the yank reads as travel, not a cut between poses)."""
    return 1 - exp(-tau_s / .06) * cos(tau * tau_s / .24)


def ease(kind, u, tau_s, span):
    if kind == "snap":
        return snap_e(tau_s, span)
    if kind == "flop":     # a cut string: a heavier, bouncier fall
        return 1 - exp(-tau_s / .12) * cos(tau * tau_s / .34)
    if kind == "in":       # falling: accelerating
        return u * u
    if kind == "lin":
        return u
    if kind == "hold":
        return 0.0
    return u * u * (3 - 2 * u)


def vec6(v):
    v = tuple(v)
    return v + (0,) * (6 - len(v))


def mirror_name(n):
    for a, b in (("_fl", "_fr"), ("_fr", "_fl"), ("_hl", "_hr"), ("_hr", "_hl"), ("_l", "_r"), ("_r", "_l")):
        if n.endswith(a):
            return n[:-len(a)] + b
    return n


def mirror_pose(p):
    out = {}
    for n, v in p.items():
        rx, ry, rz, dx, dy, dz = vec6(v)
        out[mirror_name(n)] = (rx, -ry, -rz, -dx, dy, dz)
    return out


SNAP_LEAD = .07   # a snap starts this long before its key, so it lands on the key's time


def timeline(keys, name, t):
    """keys: [(time, pose dict, ease)]; the channel values of name at t (a pose missing name is rest).
    Every key adds its change on top of the ones before, each with its own ease, so a snap's
    overshoot rings on past its key instead of being cut off. A "snap" or "flop" key holds the
    old pose until SNAP_LEAD before its time and lands on it; the others ease across the gap."""
    v = list(vec6(keys[0][1].get(name, ())))
    for (t0, p0, _), (t1, p1, e) in zip(keys, keys[1:]):
        a, b = vec6(p0.get(name, ())), vec6(p1.get(name, ()))
        if a == b:
            continue
        if e in ("snap", "flop"):
            start = max(t0, t1 - SNAP_LEAD)
            k = ease(e, 0, t - start, 0) if t > start else 0.0
        elif e == "hold":
            k = 1.0 if t >= t1 else 0.0
        else:
            u = min(1.0, max(0.0, (t - t0) / max(1e-6, t1 - t0)))
            k = ease(e, u, t - t0, t1 - t0)
        for i in range(6):
            v[i] += (b[i] - a[i]) * k
    return tuple(v)


def add(a, b):
    return tuple(x + y for x, y in zip(vec6(a), vec6(b)))


def jitter(name, t, amp):
    """A deterministic tremble, different per node."""
    h = sum(ord(c) * (i + 1) for i, c in enumerate(name))
    return (amp * sin(t * 41.0 + h), amp * .7 * sin(t * 37.0 + h * 1.7), amp * .8 * sin(t * 47.0 + h * 2.3))


def hang_pose(p):
    p = dict(p)
    b = vec6(p.get("body", ()))
    p["body"] = b[:4] + (b[4] + HANG, b[5])
    return p


REST = hang_pose({})


def sway(t, dur, amp=1.0):
    """The dangling base: the body bobs and rocks on its strings, the legs swing like pendulums."""
    w = tau / dur
    out = {"body": (1.2 * amp * sin(2 * w * t + 1), 3 * amp * sin(w * t), 2.5 * amp * sin(w * t), 0,
                    .045 * amp * sin(2 * w * t), 0),
           "hips": (0, -2 * amp * sin(w * t - .6), -1.5 * amp * sin(w * t - .5)),
           "tail": (-3 * amp * sin(2 * w * t), 9 * amp * sin(w * t - .8), 0),
           "tail_2": (-4 * amp * sin(2 * w * t - .7), 7 * amp * sin(w * t - 1.4), 0),
           "tail_3": (-5 * amp * sin(2 * w * t - 1.3), 8 * amp * sin(w * t - 2.0), 0)}
    for i, limb in enumerate(("fl", "fr", "hl", "hr")):
        ph = i * 1.3
        sd = -1 if limb.endswith("l") else 1
        leg, shin, paw = LIMBS[limb]
        out[leg] = (5 * amp * sin(w * t + ph), 0, sd * 2.5 * amp * sin(2 * w * t + ph))
        out[shin] = (-5 * amp * sin(w * t + ph - .7), 0, 0)
        out[paw] = (9 * amp * sin(w * t + ph - 1.4), 0, sd * 4 * amp * sin(w * t + ph - 1.0))
    return out


def layered(keys, base=None, tremble=.5, extra=None):
    """A clip function: key poses, plus the dangle, plus a tremble (and any extra layer)."""
    def f(t, dur):
        res = {}
        b = base(t, dur) if base else {}
        x = extra(t, dur) if extra else {}
        for n in ANIMATED:
            v = timeline(keys, n, max(0.0, t - lag_of(n)))
            v = add(v, b.get(n, ()))
            v = add(v, x.get(n, ()))
            v = add(v, jitter(n, t, tremble))
            res[n] = v
        return res
    return f


def P(**kw):
    return hang_pose(kw)


# Idle: hanging on its strings, swaying, the head snapping round to look, the jaw clacking.
def idle():
    keys = [(0, P(), "snap"),
            (.70, P(head=(0, 18, -7), ear_l=(0, 0, -10), ear_r=(0, 0, 18)), "snap"),
            (1.10, P(head=(0, 18, -7), jaw=(-22,), ear_l=(0, 0, -10), ear_r=(0, 0, 18)), "snap"),
            (1.24, P(head=(0, 18, -7), ear_l=(0, 0, -10), ear_r=(0, 0, 18)), "snap"),
            (1.55, P(head=(4, -17, 8), ear_l=(0, 0, -18), ear_r=(0, 0, 8)), "snap"),
            (2.35, P(head=(8, -2, 0)), "snap"),
            (2.55, P(head=(8, -2, 0), jaw=(-14,)), "snap"),
            (2.66, P(head=(8, -2, 0)), "snap"),
            (2.88, P(), "snap"),
            (3.0, P(), "hold")]
    return layered(keys, base=sway, tremble=.35), 3.0


def swipe_l():
    wind = P(body=(4, 12, -9, 0, .40, 0), leg_fl=(25, 0, -75), shin_fl=(-70,), paw_fl=(-40,), leg_fr=(5, 0, 8),
             head=(8, 25, -8), jaw=(-15,), tail=(0, -20, 0), ear_l=(0, 0, -25))
    hitch = P(body=(5, 16, -11, 0, .52, 0), leg_fl=(35, 0, -90), shin_fl=(-82,), paw_fl=(-50,), leg_fr=(5, 0, 10),
              head=(10, 32, -10), jaw=(-20,), tail=(0, -26, 0), ear_l=(0, 0, -25))
    strike = P(body=(-4, -28, 6), leg_fl=(72, 0, 22), shin_fl=(-4,), paw_fl=(32,), leg_fr=(-10, 0, 12),
               leg_hl=(6, 0, -8), leg_hr=(-6, 0, 6),
               head=(-6, -25, 6), jaw=(-26,), tail=(0, 26, 0), ear_l=(0, 0, 12), ear_r=(0, 0, 20))
    keys = [(0, P(), "snap"), (.18, wind, "snap"), (.55, hitch, "snap"), (.70, strike, "snap"),
            (1.00, strike, "hold"), (1.22, P(), "snap"), (1.40, P(), "hold")]
    return layered(keys, base=lambda t, d: sway(t, 1.4, .4), tremble=.5), 1.4


def stomp_l():
    rear = P(body=(16, 4, -6, 0, 1.05, .2), hips=(-6,), leg_hl=(40, 0, -40), shin_hl=(-58,), paw_hl=(-30,),
             leg_fl=(35, 0, -10), leg_fr=(35, 0, 10), shin_fl=(-45,), shin_fr=(-45,), paw_fl=(-30,), paw_fr=(-30,),
             head=(18, 10, 0), jaw=(-28,), tail=(-25,), ear_l=(0, 0, -20), ear_r=(0, 0, 20))
    high = P(body=(21, 5, -8, 0, 1.40, .25), hips=(-8,), leg_hl=(56, 0, -48), shin_hl=(-72,), paw_hl=(-36,),
             leg_fl=(42, 0, -12), leg_fr=(42, 0, 12), shin_fl=(-52,), shin_fr=(-52,), paw_fl=(-34,), paw_fr=(-34,),
             head=(22, 12, 0), jaw=(-32,), tail=(-32,), ear_l=(0, 0, -24), ear_r=(0, 0, 24))
    stamp = P(body=(-5, -2, 4, 0, .06, 0), hips=(4,), leg_hl=(-8, 0, -14), shin_hl=(2,), paw_hl=(0,),
              leg_fl=(-6, 0, -6), leg_fr=(-6, 0, 6), head=(-14, -6, 0), jaw=(0,), tail=(10,),
              ear_l=(0, 0, 15), ear_r=(0, 0, -15))
    keys = [(0, P(), "snap"), (.20, rear, "snap"), (.55, high, "snap"), (.85, stamp, "snap"),
            (1.10, stamp, "hold"), (1.30, P(), "snap"), (1.50, P(), "hold")]

    def rattle(t, d):   # its rivets rattle after the stamp
        k = max(0.0, 1 - abs(t - 1.0) / .2) if t > .85 else 0.0
        return {n: jitter(n + "r", t * 2.2, 3.0 * k) for n in ANIMATED}
    return layered(keys, base=lambda t, d: sway(t, 1.5, .3), tremble=.4, extra=rattle), 1.5


def horn_pose():
    return P(body=(-12, 0, 0, 0, -.05, -.7), head=(-42,), jaw=(0,), leg_fl=(45, 0, -8), leg_fr=(45, 0, 8),
             shin_fl=(-10,), shin_fr=(-10,), paw_fl=(20,), paw_fr=(20,), leg_hl=(-45, 0, -6), leg_hr=(-45, 0, 6),
             shin_hl=(20,), shin_hr=(20,), paw_hl=(-20,), paw_hr=(-20,), tail=(-45,), tail_2=(-10,),
             ear_l=(-30, 0, 10), ear_r=(-30, 0, -10))


def horn_charge():
    back = P(body=(8, 0, 0, 0, .10, .45), head=(28,), jaw=(-30,), leg_fl=(-18,), leg_fr=(-18,),
             shin_fl=(-20,), shin_fr=(-20,), leg_hl=(15,), leg_hr=(15,), tail=(-30,),
             ear_l=(-20, 0, 15), ear_r=(-20, 0, -15))
    scrape = dict(back)
    scrape["leg_fr"] = (-34,)
    scrape["shin_fr"] = (-50,)
    lower = P(body=(-6, 0, 0, 0, .06, .30), head=(-40,), jaw=(0,), leg_fl=(-10,), leg_fr=(-10,),
              leg_hl=(10,), leg_hr=(10,), tail=(-40,), ear_l=(-30, 0, 10), ear_r=(-30, 0, -10))
    keys = [(0, P(), "snap"), (.15, back, "snap"), (.42, scrape, "snap"), (.52, back, "snap"),
            (.62, lower, "snap"), (.78, horn_pose(), "snap"), (1.30, horn_pose(), "hold")]
    return layered(keys, base=lambda t, d: sway(t, 1.3, .3), tremble=.6), 1.3


def horn_loop():
    pose = horn_pose()
    keys = [(0, pose, "hold"), (.6, pose, "hold")]

    def scrabble(t, d):
        w = tau / d
        out = {"body": (2 * sin(2 * w * t), 0, 2 * sin(w * t), 0, .06 * abs(sin(w * t)), 0),
               "head": (3 * sin(2 * w * t + 1), 2 * sin(w * t), 0)}
        for i, limb in enumerate(("fl", "fr", "hl", "hr")):
            ph = (0, 3.14, 1.6, 4.7)[i]
            leg, shin, paw = LIMBS[limb]
            out[leg] = (22 * sin(w * t + ph),)
            out[shin] = (-18 * max(0.0, sin(w * t + ph + 1.2)),)
            out[paw] = (15 * sin(w * t + ph - .8),)
        return out
    return layered(keys, extra=scrabble, tremble=1.2), .6


def dance():
    A = dict(leg_fl=(10, 0, -82), leg_fr=(10, 0, 82), shin_fl=(-30,), shin_fr=(-30,), paw_fl=(-30,),
             paw_fr=(-30,), leg_hl=(-10, 0, -32), leg_hr=(-10, 0, 32), shin_hl=(-25,), shin_hr=(-25,),
             head=(14, 25, -12), jaw=(-30,), tail=(-30, -40, 0), ear_l=(0, 0, -30), ear_r=(0, 0, 10))
    B = dict(leg_fl=(62, 0, -40), leg_fr=(62, 0, 40), shin_fl=(-8,), shin_fr=(-8,), paw_fl=(20,), paw_fr=(20,),
             leg_hl=(-30, 0, -72), leg_hr=(-30, 0, 72), shin_hl=(-50,), shin_hr=(-50,),
             head=(4, -25, 12), jaw=(0,), tail=(-30, 40, 0), ear_l=(0, 0, -10), ear_r=(0, 0, 30))
    keys = []
    for k in range(8):
        t = k * .25
        p = dict(A if k % 2 == 0 else B)
        turn = 90 * (k // 2) + (45 if k % 2 else 0)
        p["body"] = (6 if k % 2 else -4, turn, 8 if k % 2 else -8, 0, .55 if k % 2 == 0 else .25, 0)
        keys.append((t, hang_pose(p), "snap"))
    end = dict(keys[0][1])
    b = end["body"]
    end["body"] = (b[0], 360, b[2], b[3], b[4], b[5])
    keys.append((2.0, end, "snap"))
    return layered(keys, tremble=.8), 2.0


def cower_pose():
    return P(body=(-8, 6, 4, 0, .12, .15), leg_fl=(-15, 0, 12), leg_fr=(-15, 0, -12), shin_fl=(-50,),
             shin_fr=(-50,), paw_fl=(-20,), paw_fr=(-20,), leg_hl=(25, 0, 10), leg_hr=(25, 0, -10),
             shin_hl=(-45,), shin_hr=(-45,), head=(-24, 22, -10), jaw=(0,), tail=(25,), tail_2=(20,),
             ear_l=(-40, 0, 30), ear_r=(-40, 0, -30))


def flinch():
    jump = P(body=(10, 0, 0, 0, .8, 0), leg_fl=(20, 0, -45), leg_fr=(20, 0, 45), leg_hl=(-20, 0, -40),
             leg_hr=(-20, 0, 40), shin_fl=(-20,), shin_fr=(-20,), shin_hl=(30,), shin_hr=(30,),
             paw_fl=(-40,), paw_fr=(-40,), paw_hl=(-40,), paw_hr=(-40,), head=(30,), jaw=(-42,),
             tail=(-50,), tail_2=(-20,), ear_l=(0, 0, 30), ear_r=(0, 0, -30))
    keys = [(0, P(), "snap"), (.06, jump, "snap"), (.42, jump, "hold"), (.52, cower_pose(), "snap"),
            (1.1, cower_pose(), "hold")]

    def rattle(t, d):   # every joint rattling in the air
        k = max(0.0, min(1.0, t / .08)) * max(0.0, 1 - max(0.0, t - .3) / .2)
        return {n: jitter(n + "x", t * 1.6, 7.0 * k) for n in ANIMATED}
    return layered(keys, tremble=1.0, extra=rattle), 1.1


def cower():
    pose = cower_pose()
    return layered([(0, pose, "hold"), (1.0, pose, "hold")], tremble=1.8,
                   base=lambda t, d: {"body": (0, 0, 1.5 * sin(tau * t / d * 2), 0, .02 * sin(tau * t / d * 4), 0)}), 1.0


def rage():
    lift = P(body=(6, 0, 0, 0, 1.4, 0), leg_fl=(10, 0, -25), leg_fr=(10, 0, 25), leg_hl=(-10, 0, -25),
             leg_hr=(-10, 0, 25), shin_fl=(-20,), shin_fr=(-20,), shin_hl=(-20,), shin_hr=(-20,),
             paw_fl=(-30,), paw_fr=(-30,), paw_hl=(-30,), paw_hr=(-30,), head=(20,), jaw=(-45,),
             tail=(-40,), ear_l=(0, 0, -30), ear_r=(0, 0, 30))
    keys = [(0, P(), "snap"), (.08, lift, "snap")]
    for k in range(7):
        p = dict(lift)
        s = 1 if k % 2 == 0 else -1
        b = p["body"]
        p["body"] = (b[0], 10 * s, 8 * s, b[3], b[4] + .1 * s, b[5])
        p["head"] = (20, 28 * s, -10 * s)
        p["jaw"] = (-45 + 10 * s,)
        p["leg_fl"] = (10 + 10 * s, 0, -25 - 15 * s)
        p["leg_fr"] = (10 - 10 * s, 0, 25 - 15 * s)
        p["leg_hl"] = (-10 - 8 * s, 0, -25 + 12 * s)
        p["leg_hr"] = (-10 + 8 * s, 0, 25 + 12 * s)
        keys.append((.22 + k * .1, p, "snap"))
    slam = P(body=(-6, 0, 0, 0, -.25, 0), leg_fl=(15, 0, -25), leg_fr=(15, 0, 25), leg_hl=(-15, 0, -25),
             leg_hr=(-15, 0, 25), head=(-10,), jaw=(-45,), tail=(-60,), tail_2=(-10,), tail_3=(10,),
             ear_l=(-35, 0, 10), ear_r=(-35, 0, -10))
    keys += [(1.05, slam, "snap"), (1.45, slam, "hold"), (1.80, P(), "snap")]

    def shake(t, d):
        k = max(0.0, 1 - abs(t - 1.2) / .25)
        return {n: jitter(n + "g", t * 2.0, 4.0 * k) for n in ANIMATED}
    return layered(keys, tremble=.8, extra=shake), 1.8


def collapse():
    yank = P(body=(4, 0, 0, 0, .35, 0), head=(12,), jaw=(-10,))
    heap = {"body": (-4, 6, 10, 0, -1.02, 0), "hips": (6, 0, -6),
            "leg_fl": (34, 0, -70), "leg_fr": (30, 0, 66), "shin_fl": (-30,), "shin_fr": (-30,),
            "paw_fl": (-30,), "paw_fr": (-40,),
            "leg_hl": (-36, 0, -60), "leg_hr": (-28, 0, 62), "shin_hl": (30,), "shin_hr": (26,),
            "paw_hl": (-20,), "paw_hr": (-30,),
            "head": (-16, 14, 14), "jaw": (-30,), "ear_l": (0, 0, -60), "ear_r": (0, 0, 60),
            "tail": (40,), "tail_2": (25,), "tail_3": (30,)}

    def with_(p, **kw):
        q = dict(p)
        q.update(kw)
        return q
    bounce = with_(heap, body=(-4, 6, 9, 0, -.86, 0), head=(-8, 14, 10))
    keys = [(0, P(), "snap"), (.10, yank, "snap"), (.22, yank, "hold"), (.55, heap, "in"),
            (.64, bounce, "snap"), (.76, heap, "snap"),
            (1.10, with_(heap, head=(-6, 18, 12)), "snap"), (1.26, heap, "snap"),
            (1.58, with_(heap, jaw=(0,)), "snap"), (1.74, heap, "snap"),
            (1.98, with_(heap, tail=(-10,), tail_2=(-10,)), "snap"), (2.16, heap, "snap"),
            (2.40, heap, "hold")]
    return layered(keys, tremble=0.0), 2.4


# Cut strings. The limp pose of each limb (absolute local), a cut's flop into it, and the dangle after.
LIMP = {"fl": {"leg_fl": (-4, 0, 27), "shin_fl": (-30,), "paw_fl": (-50,)},
        "hl": {"leg_hl": (-12, 0, 24), "shin_hl": (-12,), "paw_hl": (-55,)},
        "head": {"head": (-30, 4, 6), "jaw": (-28,), "ear_l": (0, 0, -55), "ear_r": (0, 0, 55)}}
LIMP["fr"] = mirror_pose(LIMP["fl"])
LIMP["hr"] = mirror_pose(LIMP["hl"])


def limb_cut(limb):
    nodes = LIMBS[limb]
    limp = LIMP[limb]

    def f(t, dur):
        res = {}
        for n in nodes:
            tt = max(0.0, t - lag_of(n) * 1.5)
            k = 1 - exp(-tt / .10) * cos(tau * tt / .30)
            res[n] = tuple(v * k for v in vec6(limp.get(n, ())))
        return res
    return f, .9


def limb_limp(limb):
    nodes = LIMBS[limb]
    limp = LIMP[limb]

    def f(t, dur):
        w = tau / dur
        res = {}
        for i, n in enumerate(nodes):
            ph = .8 * i
            amp = (7, 10, 16, 12)[i] if limb != "head" else (7, 6, 14, 14)[i]

            def osc(k, p):
                return sin(k * w * t - p) - sin(-p)
            v = vec6(limp.get(n, ()))
            res[n] = (v[0] + amp * osc(1, ph), v[1] + amp * .6 * osc(1, ph + .4), v[2] + amp * .45 * osc(2, ph),
                      0, 0, 0)
        return res
    return f, 2.0


CLIPS = {"Idle": idle(), "Swipe_L": swipe_l(), "Stomp_L": stomp_l(), "HornCharge": horn_charge(),
         "HornRun": horn_loop(), "Dance": dance(), "Flinch": flinch(), "Cower": cower(), "Rage": rage(),
         "Collapse": collapse()}


def mirrored(clip):
    f, d = clip

    def g(t, dur):
        return mirror_pose(f(t, dur))
    return g, d


CLIPS["Swipe_R"] = mirrored(CLIPS["Swipe_L"])
CLIPS["Stomp_R"] = mirrored(CLIPS["Stomp_L"])
for _limb in ("fl", "fr", "hl", "hr", "head"):
    CLIPS["LimbCut_" + _limb] = limb_cut(_limb)
    CLIPS["LimbLimp_" + _limb] = limb_limp(_limb)
LOOPING = ["Idle", "HornRun", "Dance", "Cower"] + ["LimbLimp_" + k for k in LIMBS]
# When each one-shot lands its blow (s): for the sim's timing and the shadow Telegraph.
STRIKES = {"Swipe_L": .70, "Swipe_R": .70, "Stomp_L": .85, "Stomp_R": .85, "HornCharge": .78, "Rage": 1.05,
           "Collapse": .55}


def apply_pose(empties, pose):
    for n, v in pose.items():
        e = empties[n]
        rest = Vector(e["godot_pos"]) - (Vector(e.parent["godot_pos"]) if "godot_pos" in e.parent else Vector())
        rx, ry, rz, dx, dy, dz = vec6(v)
        e.matrix_basis = K.G2B @ Matrix.Translation(rest + Vector((dx, dy, dz))) @ \
            K.euler_g(radians(rx), radians(ry), radians(rz)) @ K.B2G


def rest_pose(empties):
    apply_pose(empties, {n: () for n in ANIMATED})
    bpy.context.view_layer.update()


def pose_at(clip, t):
    f, d = CLIPS[clip]
    return f(t % d if clip in LOOPING and t >= d else min(t, d), d)


def animate(empties):
    scene = bpy.context.scene
    scene.render.fps = FPS
    for e in empties.values():
        e.rotation_mode = "QUATERNION"
    for clip, (f, dur) in CLIPS.items():
        frames = int(round(dur * FPS))
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        pose0 = f(0, dur)
        keyed = [empties[n] for n in pose0]
        for e in keyed:
            e.animation_data_create().action = action
        for fr in range(frames + 1):
            t = fr / FPS
            if clip in LOOPING and fr == frames:
                t = 0.0   # the loop's last key equals its first
            apply_pose(empties, f(t, dur))
            for e in keyed:
                e.keyframe_insert("location", frame=fr)
                e.keyframe_insert("rotation_quaternion", frame=fr)
        for e in keyed:
            ad = e.animation_data
            # Keep quaternion signs continuous so the spins don't flip.
            track = ad.nla_tracks.new()
            track.name = clip
            strip = track.strips.new(clip, 0, action)
            strip.action_slot = ad.action_slot
            ad.action = None
        print(f"[nian] clip {clip}: {dur:.2f} s, {frames} frames, {len(keyed)} nodes")
    # The clips live in NLA tracks now; stop evaluating them so the exported rest is the rest pose.
    for e in keyed_all(empties):
        e.animation_data.use_nla = False
    rest_pose(empties)
    scene.frame_set(0)


def keyed_all(empties):
    return [e for e in empties.values() if e.animation_data]


def export(root, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    K.select_tree(root)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True, export_yup=True,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
        export_optimize_animation_size=False, export_frame_range=False,
        export_texcoords=False, export_tangents=False, export_normals=True,
        export_vertex_color="ACTIVE", export_cameras=False, export_lights=False, export_extras=False)
    bpy.ops.object.select_all(action="DESELECT")
    print(f"[nian] exported {path} ({os.path.getsize(path) / 1024:.0f} KB)")


def main():
    out, blend, render = parse_args()
    K.reset()
    K.clear_mats()
    build()
    root, empties, parts = make_objects()
    animate(empties)
    tris = sum(K.tris(p) for p in parts)
    surfaces = sum(len(p.data.materials) for p in parts)
    print(f"[nian] {tris} triangles, {len(parts)} meshes, {surfaces} surfaces, {len(PALETTE)} materials")
    export(root, out)
    if blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "nian.blend"))
    if render:
        import nian_review
        nian_review.render_all(render, root, empties, parts)


if __name__ == "__main__":
    sys.path.insert(0, str(HERE))
    main()
