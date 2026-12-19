"""Master Eight-Iron's golf club (an iron), shared by octopus.py (the four held
clubs and the spares in its caddy bag) and junk_deck.py (the loose club Prop).

Built in the club's own frame, Godot space: the butt of the grip at the origin,
the shaft along -Z, the head at -Z `length`; the blade runs out toward +X
(the toe), its striking face toward -Y. One bmesh per colour.
"""
from math import cos, sin, tau

import bmesh
from mathutils import Vector

import tiger_kit as K

# The held clubs are what the Club clash is about, so they must read from the match camera on a pale
# honey deck (round 5: the all-white clubs got lost on the planks): an ink-dark shaft, a chunky bright
# steel head ringed in a dark rim, a bold jade grip with cream wraps, a gold ferrule.
PALETTE = {"grip": "1f9e6a", "grip_wrap": "f6f1e4", "shaft": "2b2433", "iron": "eef2f6", "iron_dark": "262a33",
           "ferrule": "e2ad3f"}
SHINY = {"shaft": 0.3, "iron": 0.22, "ferrule": 0.35}

LENGTH = 3.1           # butt to the sole (m)
BLADE = (1.6, 0.95)    # toe length, blade height (m): oversized so it reads from the match camera
SWEET = 0.58           # the sweet spot's distance toward the toe (m): fixed, so the clips' measured reach stays


def _ring(bm, z0, z1, r0, r1, sides=10):
    K.lathe(bm, z0, z1, lambda t: r0 + (r1 - r0) * t, sides=sides, rings=1)


def _rim_loop(bm, pts, half):
    """One closed, capless loop of square section (half-width `half`) through pts (Godot space,
    in the blade's XZ plane): the rim in 4 sides per point instead of a capped tube per edge."""
    n = len(pts)
    y = Vector((0, 1, 0))
    rings = []
    for i in range(n):
        a, b = pts[i - 1], pts[(i + 1) % n]
        t = (b - a).normalized()
        u = t.cross(y).normalized()          # in the blade's plane, across the rim
        t0, t1 = (pts[i] - a).normalized(), (b - pts[i]).normalized()
        miter = 1.0 / max(0.5, t0.dot(t))    # keep its width through the corners
        rings.append([bm.verts.new(pts[i] + u*(half*miter*c) + y*(half*s)) for c, s in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
    faces = []
    for i in range(n):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for j in range(4):
            k = (j + 1) % 4
            faces.append(bm.faces.new((r0[j], r0[k], r1[k], r1[j])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)      # a closed loop: points them all outward


def _blade(bm, dark, length, toe, height, light=False):
    """An iron's blade: a rounded slab, thicker at the sole (a cavity back), plus a dark back panel."""
    # Outline in (x toward the toe, h up the blade from the sole).
    outline = []
    for i in range(14):                      # sole, heel to toe, a gentle camber
        u = i / 13
        outline.append((-0.05 + (toe + 0.05) * u * 0.92, 0.035 * (2*u - 1)**2 - 0.03))
    for i in range(1, 8):                    # the rounded toe
        a = -0.5 + i / 8 * 1.35
        outline.append((toe * 0.86 + 0.09 * cos(a * 1.1), height * 0.5 + height * 0.5 * sin(a)))
    for i in range(1, 8):                    # the top line, falling to the hosel
        u = i / 7
        outline.append((toe * 0.86 * (1 - u) + 0.02, height * (1.0 - 0.45 * u)))
    ups, downs = [], []
    for x, h in outline:
        t = 0.11 + 0.07 * max(0.0, 1 - h / (height * 0.5))   # thicker toward the sole: a chunky cavity back
        ups.append(bm.verts.new(Vector((x, t, -length + h))))
        downs.append(bm.verts.new(Vector((x, -t * 0.7, -length + h))))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((ups[i], ups[j], downs[j], downs[i]))
    bm.faces.new(list(reversed(ups)))
    bm.faces.new(downs)
    # A dark rim round the blade's edge, so the bright head reads on the pale deck and on the sea.
    # light (the octopus, v6): one capless square loop, 4 sides a point (224 triangles, not 560).
    if light:
        _rim_loop(dark, [Vector((x, 0.02, -length + h)) for x, h in outline], 0.085)
    else:
        for i in range(n):
            (x0, h0), (x1, h1) = outline[i], outline[(i + 1) % n]
            K.tube(dark, (x0, 0.02, -length + h0), (x1, 0.02, -length + h1), 0.085, 0.085, sides=6)
    # The dark back panel (cavity) and the face's score lines.
    cx = toe * 0.46
    K.disc(dark, (cx, 0.13, -length + height * 0.42), (0, 1, 0), (toe * 0.34, height * 0.26, 0.03), segs=12, rings=4)
    for k in range(4):
        h = height * (0.22 + 0.15 * k)
        K.tube(dark, (0.08, -0.06, -length + h), (toe * 0.76, -0.06, -length + h), 0.02, 0.02, sides=4)


def build(meshes, key=lambda colour: colour, length=LENGTH, blade=BLADE, light=False):
    """Adds a club to meshes[key(colour)] (bmeshes) in the club frame. light: the cheaper rim
    (octopus.py, v6); the other users keep the old one until they are rebuilt on purpose."""
    toe, height = blade
    grip = meshes[key("grip")]
    K.lathe(grip, 0.0, -0.82, lambda t: 0.15 - 0.03 * t, sides=12, rings=3)
    for k in range(4):     # the wrap ridges of the grip
        z = -0.1 - 0.18 * k
        _ring(meshes[key("grip_wrap")], z, z - 0.06, 0.155 - 0.007 * k, 0.155 - 0.007 * k, sides=12)
    K.lathe(meshes[key("ferrule")], -0.8, -0.9, lambda t: 0.13, sides=12, rings=1)
    K.lathe(meshes[key("shaft")], -0.84, -length + height * 0.55, lambda t: 0.11 - 0.025 * t, sides=10, rings=4)
    # Step rings on the shaft, and the gold ferrule over the hosel.
    for z in (-1.4, -1.9):
        _ring(meshes[key("shaft")], z, z - 0.05, 0.115, 0.115, sides=10)
    hosel_top = -length + height * 0.62
    K.lathe(meshes[key("ferrule")], hosel_top + 0.1, hosel_top - 0.02, lambda t: 0.12, sides=12, rings=1)
    K.lathe(meshes[key("iron")], hosel_top - 0.02, -length + 0.05, lambda t: 0.1 + 0.05 * t, sides=12, rings=2)
    _blade(meshes[key("iron")], meshes[key("iron_dark")], length, toe, height, light)


def head_point(length=LENGTH, blade=BLADE):
    """The blade's sole at the sweet spot, in the club frame (fixed at SWEET, round 4's spot)."""
    return Vector((SWEET, 0.0, -length))
