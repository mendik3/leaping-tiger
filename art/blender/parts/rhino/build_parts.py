"""Iron Horn (rhino): outfit details and the detailed temple-pillar Club.

    blender -b --python art/blender/parts/rhino/build_parts.py [-- --fit <body.glb>]

"Iron horn. Iron hide. Iron will." The stern, armoured temple guard; hardest to
shove. Element: metal, forge and sparks. Exports assets/fighters/parts/rhino_acc.glb
and rhino_club.glb (+ .json manifests), and saves the .blend sources here.

Fitted by ray-casting onto --fit (default: the game's Blender body,
assets/fighters/rhino.glb: model-heavy's Iron Horn, whose helmet, lamellar vest,
heart-mirror, pauldrons and skirt plates these parts sit on): head centre
(0, 1.6, -0.1) radius 0.6, the helmet round (0, 1.9, -0.05), the mirror at chest
height 1.0. Attach points: torso, head, wrist_l, wrist_r.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from mathutils import Matrix, Vector  # noqa: E402

import parts_kit as P  # noqa: E402

K = P.K
HERE = os.path.dirname(os.path.abspath(__file__))
ANIMAL = "rhino"
R, H, REACH = P.dims("heavy")
ARM = 0.36
# model-heavy rhino.py: head centre and radius, the helmet's centre, the heart-mirror's height.
C = Vector((0, 1.6, -0.1))
HR = 0.6
HELM = C + Vector((0, 0.3, 0.05))
CHEST = Vector((0, 1.0, 0))


def materials():
    return {
        "iron": K.mat("iron", "4f545c", 0.45),
        "iron_dark": K.mat("iron_dark", "2f3237", 0.5),
        "rivet": K.mat("rivet", "a9adb3", 0.35),
        "gold": K.mat("gold", "e0b84e", 0.35),
        "lacquer": K.mat("lacquer", "a32c26", 0.5),
        "ember": K.mat("ember", "ff7a1f", 0.4),
        "leather": K.mat("leather", "4a2e1e", 0.7),
        "wood": K.mat("wood", "7a5232", 0.7),
        "stone": K.mat("stone", "cbc4b5", 0.9),
        "stone_dark": K.mat("stone_dark", "958d80", 0.9),
        "cord": K.mat("cord_red", "c23a2a", 0.8),
    }


def bracers(S, m, fit):
    """Iron bracers riveted over red lacquer cuffs: armour down to the wrist, with a
    thin ember-orange inlay line (the forge)."""
    for side, s in ((-1, "l"), (1, "r")):
        g = S.group(f"bracer_{s}", f"wrist_{s}", "riveted iron bracers with an ember inlay: iron hide, forge")
        at = fit.points[f"wrist_{s}"]
        _, down = P.arm_frame(side, R, H, ARM)
        rad = P.fit_radius(fit, at, down) + 0.012
        P.band(g.bm(m["iron"]), at - down * 0.04, down, rad + 0.006, 0.2, segs=12, thick=0.03)
        P.band(g.bm(m["lacquer"]), at + down * 0.085, down, rad, 0.05, segs=12, thick=0.024)
        P.band(g.bm(m["ember"]), at - down * 0.04, down, rad + 0.034, 0.018, segs=12, thick=0.006)
        side_v = down.cross(Vector((0, 0, 1))).normalized()
        for i in range(6):
            d = (Matrix.Rotation(2 * math.pi * i / 6, 3, down) @ side_v).normalized()
            for k in (-0.11, 0.03):
                K.sphere(g.bm(m["rivet"]), at + down * k + d * (rad + 0.034), 0.016, 5, 3)


def chain(S, m, fit):
    """A heavy iron chain slung low across the front of the skirt, hip to hip: iron will,
    and weight (the hardest to shove)."""
    g = S.group("chain", "torso", "a heavy iron chain slung over the skirt: weight and iron will")
    n_links = 11
    pts = []
    for i in range(n_links):
        u = i / (n_links - 1)
        a = math.radians(-70 + 140 * u)
        y = 0.62 - 0.17 * math.sin(math.pi * u)
        p, nn = fit.surface((0, y, 0), (math.sin(a), 0, -math.cos(a)), 0.04)
        pts.append((p, nn))
    for i, (p, nn) in enumerate(pts):
        nxt = pts[min(i + 1, len(pts) - 1)][0]
        prv = pts[max(i - 1, 0)][0]
        along = (nxt - prv).normalized()
        # Links lie along the chain, every other one turned edge-on to the body.
        x = along
        z = nn if i % 2 == 0 else along.cross(nn).normalized()
        y = z.cross(x).normalized()
        xf = Matrix((x, y, z.cross(y).cross(x) * 0 + x.cross(y))).transposed().to_4x4()
        xf.translation = p
        P.transformed(g.bm(m["iron_dark"]), lambda b: P.ring(b, (0, 0, 0), (0, 0, 1), 0.045, 0.015, segs=8, sides=3,
                                                               scale=(1.5, 1.0)), xf)
    # The hammer: a small smith's hammer hung on the chain at the right hip.
    hp, hn = pts[-2]
    head = hp + Vector((0, -0.22, 0)) + hn * 0.04
    K.tube(g.bm(m["wood"]), hp + Vector((0, -0.03, 0)) + hn * 0.03, head, 0.018, 0.02, 6)
    P.rounded_box(g.bm(m["iron"]), head + Vector((0, -0.03, 0)), (0.16, 0.07, 0.07), bevel=0.3)


def mirror_emblem(S, m, fit):
    """A forge flame raised on the heart-mirror, three gold sparks over it: the element
    worn on his heart."""
    g = S.group("mirror_flame", "torso", "a forge flame and sparks raised on the heart-mirror (element)")
    p, n = fit.surface(CHEST + Vector((0, 0, 0.6)), (0, 0.05, -1), 0.012)
    xf = P.upright(p, n)
    flame = [(0.0, 0.13), (0.035, 0.06), (0.07, 0.02), (0.06, -0.05), (0.0, -0.08), (-0.06, -0.05), (-0.07, 0.02),
             (-0.03, 0.04), (-0.02, 0.09)]
    P.plate(g.bm(m["ember"]), flame, 0.02, xf @ Matrix.Translation((0, -0.01, 0.01)))
    inner = [(0.0, 0.05), (0.03, -0.01), (0.0, -0.05), (-0.03, -0.01)]
    P.plate(g.bm(m["gold"]), inner, 0.02, xf @ Matrix.Translation((0, -0.02, 0.02)))
    for x, y in ((-0.12, 0.1), (0.11, 0.13), (0.14, 0.02)):
        K.sphere(g.bm(m["gold"]), xf @ Vector((x, y, 0.012)), 0.018, 6, 4)


def crest(S, m, fit):
    """A gold crest on the helmet's brow with an ember stone: the forge's spark over his glare."""
    g = S.group("helm_crest", "head", "a gold brow crest with an ember stone (forge spark)")
    p, n = fit.surface(HELM, (0, 0.85, -0.55), 0.0)
    xf = P.upright(p, n)
    wing = [(0.0, 0.0), (0.06, 0.03), (0.15, 0.1), (0.1, 0.02), (0.06, -0.03), (0.0, -0.05),
            (-0.06, -0.03), (-0.1, 0.02), (-0.15, 0.1), (-0.06, 0.03)]
    P.plate(g.bm(m["gold"]), wing, 0.02, xf @ Matrix.Translation((0, 0.0, 0.008)))
    K.disc(g.bm(m["ember"]), xf @ Vector((0, -0.005, 0.022)), n, (0.03, 0.03, 0.016), 8, 4)


def build_acc(S, m, fit):
    bracers(S, m, fit)
    chain(S, m, fit)
    mirror_emblem(S, m, fit)
    crest(S, m, fit)


# --- Club -------------------------------------------------------------------------------

def club(S, m):
    """A temple column: a fluted stone shaft, an iron-banded leather grip with a butt cap,
    a gold cloud band, and an iron-shod capital with a red lacquer band and an ember
    crack glowing in the stone (forged, not quarried)."""
    cap_len = 0.26
    shaft = S.group("pillar_shaft", "Club", "fluted stone shaft")
    z0, z1 = -0.36, -(REACH - cap_len)

    def flute(t, a):
        return 1.0 - 0.1 * max(0.0, math.cos(8 * a)) ** 6

    secs = []
    for i in range(9):
        t = i / 8
        z = z0 + (z1 - z0) * t
        r = 0.115 + 0.018 * t
        secs.append(((0, 0, z), r, r))
    P.loft(shaft.bm(m["stone"]), secs, sides=32, caps=(True, False), squash=flute)
    grip = S.group("pillar_grip", "Club", "leather grip between iron bands, rivets, an iron butt cap")
    P.loft(grip.bm(m["leather"]), [((0, 0, 0.06), 0.112, 0.112), ((0, 0, -0.38), 0.112, 0.112)], sides=12)
    for z in (0.08, -0.13, -0.36):
        P.band(grip.bm(m["iron"]), (0, 0, z), (0, 0, 1), 0.112, 0.05, segs=12, thick=0.022)
        for i in range(6):
            a = 2 * math.pi * i / 6
            K.sphere(grip.bm(m["rivet"]), (math.cos(a) * 0.136, math.sin(a) * 0.136, z), 0.012, 6, 4)
    P.loft(grip.bm(m["iron_dark"]), [((0, 0, 0.1), 0.12, 0.12), ((0, 0, 0.13), 0.09, 0.09)], sides=12)
    deco = S.group("pillar_bands", "Club", "a gold cloud band and a red lacquer band up the shaft")
    for k, z in enumerate((-0.95, -1.5)):
        mat = m["gold"] if k == 0 else m["lacquer"]
        r = 0.115 + 0.018 * (z - z0) / (z1 - z0)
        P.band(deco.bm(mat), (0, 0, z), (0, 0, 1), r, 0.06, segs=16, thick=0.018)
        if k == 0:
            for i in range(4):
                a = 2 * math.pi * i / 4 + 0.4
                K.disc(deco.bm(m["gold"]), (math.cos(a) * (r + 0.02), math.sin(a) * (r + 0.02), z - 0.05),
                       (math.cos(a), math.sin(a), 0), (0.035, 0.03, 0.012), 8, 4)
    cap = S.group("pillar_capital", "Club", "the capital: stone block, iron shoes, red band, ember crack")
    cz = -(REACH - cap_len * 0.5)
    P.rounded_box(cap.bm(m["stone"]), (0, 0, cz), (0.36, 0.36, cap_len), bevel=0.2)
    P.rounded_box(cap.bm(m["lacquer"]), (0, 0, cz + 0.08), (0.375, 0.375, 0.05), bevel=0.3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            P.rounded_box(cap.bm(m["iron"]), (sx * 0.15, sy * 0.15, -(REACH - 0.05)), (0.09, 0.09, 0.11), bevel=0.4)
    P.rounded_box(cap.bm(m["iron_dark"]), (0, 0, -(REACH - 0.015)), (0.3, 0.3, 0.03), bevel=0.4)
    crack = [(0.0, 0.0), (0.04, 0.03), (0.03, 0.07), (0.07, 0.11), (0.05, 0.12), (0.01, 0.08), (0.015, 0.04), (-0.02, 0.01)]
    for side in (1, -1):
        xf = Matrix.Translation((side * 0.181, 0.0, cz - 0.08)) @ Matrix.Rotation(side * math.pi / 2, 4, "Y") \
            @ Matrix.Rotation(math.pi / 2, 4, "Z")
        P.plate(cap.bm(m["ember"]), crack, 0.01, xf)


def main():
    P.run_acc(ANIMAL, HERE, P.code_points(R, H, ARM, C), build_acc, materials)
    P.run_club(ANIMAL, HERE, club, REACH, "pillar", materials)


main()
