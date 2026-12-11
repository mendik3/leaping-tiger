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

# Bright on purpose: the held clubs are what the Club clash is about, so they must read from the match
# camera on a honey deck. Shiny steel, a cream grip with a jade wrap, a gold ferrule.
PALETTE = {"grip": "f6f1e4", "grip_wrap": "2f7a55", "shaft": "d5dade", "iron": "f4f7fa", "iron_dark": "6f7883",
           "ferrule": "e2ad3f"}
SHINY = {"shaft": 0.3, "iron": 0.22, "ferrule": 0.35}

LENGTH = 3.1           # butt to the sole (m)
BLADE = (1.45, 0.72)   # toe length, blade height (m): oversized so it reads from the match camera


def _ring(bm, z0, z1, r0, r1, sides=10):
    K.lathe(bm, z0, z1, lambda t: r0 + (r1 - r0) * t, sides=sides, rings=1)


def _blade(bm, dark, length, toe, height):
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
        t = 0.08 + 0.05 * max(0.0, 1 - h / (height * 0.5))   # thicker toward the sole
        ups.append(bm.verts.new(Vector((x, t, -length + h))))
        downs.append(bm.verts.new(Vector((x, -t * 0.7, -length + h))))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((ups[i], ups[j], downs[j], downs[i]))
    bm.faces.new(list(reversed(ups)))
    bm.faces.new(downs)
    # The dark back panel (cavity) and the face's score lines.
    cx = toe * 0.46
    K.disc(dark, (cx, 0.10, -length + height * 0.42), (0, 1, 0), (toe * 0.36, height * 0.27, 0.025), segs=12, rings=4)
    for k in range(4):
        h = height * (0.22 + 0.15 * k)
        K.tube(dark, (0.06, -0.04, -length + h), (toe * 0.78, -0.04, -length + h), 0.012, 0.012, sides=4)


def build(meshes, key=lambda colour: colour, length=LENGTH, blade=BLADE):
    """Adds a club to meshes[key(colour)] (bmeshes) in the club frame."""
    toe, height = blade
    grip = meshes[key("grip")]
    K.lathe(grip, 0.0, -0.78, lambda t: 0.115 - 0.025 * t, sides=12, rings=3)
    for k in range(5):     # the wrap ridges of the grip
        z = -0.08 - 0.15 * k
        _ring(meshes[key("grip_wrap")], z, z - 0.06, 0.12 - 0.005 * k, 0.12 - 0.005 * k, sides=12)
    K.lathe(meshes[key("ferrule")], -0.76, -0.86, lambda t: 0.1, sides=12, rings=1)
    K.lathe(meshes[key("shaft")], -0.80, -length + height * 0.55, lambda t: 0.09 - 0.02 * t, sides=10, rings=4)
    # Step rings on the shaft, and the gold ferrule over the hosel.
    for z in (-1.4, -1.9):
        _ring(meshes[key("shaft")], z, z - 0.05, 0.095, 0.095, sides=10)
    hosel_top = -length + height * 0.62
    K.lathe(meshes[key("ferrule")], hosel_top + 0.08, hosel_top - 0.02, lambda t: 0.1, sides=12, rings=1)
    K.lathe(meshes[key("iron")], hosel_top - 0.02, -length + 0.05, lambda t: 0.085 + 0.04 * t, sides=12, rings=2)
    _blade(meshes[key("iron")], meshes[key("iron_dark")], length, toe, height)


def head_point(length=LENGTH, blade=BLADE):
    """The middle of the blade's sole, in the club frame (the sweet spot)."""
    return Vector((blade[0] * 0.4, 0.0, -length))
