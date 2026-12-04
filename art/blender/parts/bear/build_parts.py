"""Captain Salmon (bear): outfit details and the detailed frozen-salmon Club.

    blender -b --python art/blender/parts/bear/build_parts.py [-- --fit <body.glb>]

"I've slapped bigger fish than you." A gruff old river captain. Element: river water
and leaping salmon. Exports assets/fighters/parts/bear_acc.glb (+ .json manifest) and
bear_club.glb (+ .json), and saves the .blend sources next to this script.

The parts are fitted (ray-cast onto the surface) to the body in --fit, by default the
game's Blender body assets/fighters/bear.glb (model-heavy's Captain Salmon: the cap,
the wrap vest, the rope and the creel are his; these parts go on top of them), and
hang on its attach points: torso, head (on Body), wrist_l, wrist_r (on arm_l, arm_r).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from mathutils import Euler, Matrix, Vector  # noqa: E402

import parts_kit as P  # noqa: E402

K = P.K
HERE = os.path.dirname(os.path.abspath(__file__))
ANIMAL = "bear"
R, H, REACH = P.dims("heavy")
ARM = 0.38
# model-heavy bear.py: head centre and radius, the cap's base and tilt.
C = Vector((0, 1.66, 0))
HR = 0.62
CAP_BASE = C + Vector((0, 0.41, 0.03))
CAP_TILT = -0.12


def materials():
    return {
        "leather": K.mat("leather", "5c3a22", 0.7),
        "salmon": K.mat("salmon_back", "d9806a", 0.6),
        "belly": K.mat("salmon_belly", "eef1ef", 0.5),
        "fin": K.mat("salmon_fin", "b8604c", 0.6),
        "spot": K.mat("salmon_spot", "7a3a30", 0.6),
        "kerchief": K.mat("kerchief", "2e6f9e", 0.85),
        "foam": K.mat("wave_white", "f2efe6", 0.8),
        "cord": K.mat("rope", "c9b083", 0.9),
        "brass": K.mat("brass", "d9a441", 0.4),
        "glass": K.mat("float_glass", "62b8ad", 0.2),
        "red": K.mat("lure_red", "c8372d", 0.6),
        "ink": K.mat("ink", "1e2226", 0.5),
        "ice": K.mat("ice", "c8ecfa", 0.2),
    }


def fallback_points():
    """Where the attach points sit if the body has none (the code model)."""
    out = {"torso": (0, 1.0, 0), "head": tuple(C)}
    for side, s in ((-1, "l"), (1, "r")):
        pv, down = P.arm_frame(side, R, H, ARM)
        out[f"arm_{s}"] = tuple(pv)
        out[f"wrist_{s}"] = tuple(pv + down * (H * ARM * 0.96 - 0.2))
    return out


def rig(S, fit):
    S.pivot("torso", fit.points["torso"])
    S.pivot("head", fit.points["head"])
    for s in ("l", "r"):
        S.pivot(f"arm_{s}", fit.points[f"arm_{s}"])
        S.pivot(f"wrist_{s}", fit.points[f"wrist_{s}"], f"arm_{s}")


# --- Accessories ---------------------------------------------------------------------

def kerchief(S, m, fit):
    """A river-blue neckerchief knotted at the top of his vest's V, two short tails
    with white wave-crest tips that flap: a gruff captain's one bit of dash."""
    g = S.group("kerchief", "torso", "a captain's neckerchief, river-blue with white wave crests (element: river)")
    p, n = fit.surface((0, 1.12, 0), (0, 0.2, -1), 0.03)
    knot = p
    S.pivot("wiggle_kerchief", knot + Vector((0, -0.03, -0.02)), "torso")
    bm = g.bm(m["kerchief"])
    K.disc(bm, knot, n, (0.085, 0.07, 0.06), 12, 7)
    for s in (-1, 1):  # the scarf's two wings either side of the knot, lying on his chest
        q, qn = fit.surface((s * 0.11, knot.y + 0.03, 0), (s * 0.3, 0.1, -1), 0.018)
        K.disc(bm, q, qn, (0.1, 0.045, 0.03), 10, 5)
    tails = S.group("kerchief_tails", "wiggle_kerchief", "the neckerchief's tails, on a sway wiggle")
    tb = tails.bm(m["kerchief"])
    for k in (-1, 1):
        o = knot + Vector((k * 0.03, -0.04, -0.02))
        a, b = o + Vector((k * 0.05, -0.1, -0.03)), o + Vector((k * 0.09, -0.2, -0.03))
        K.ribbon(tb, [o, a, b], [0.08, 0.1, 0.12], normal_hint=(0, 0.2, -1), thick=0.02)
        K.ribbon(tails.bm(m["foam"]), [a.lerp(b, 0.6) + Vector((0, 0, -0.008)), b + Vector((k * 0.005, -0.012, -0.008))],
                 [0.11, 0.125], normal_hint=(0, 0.2, -1), thick=0.022)


def fit_radius(fit, centre, axis):
    """The body's radius round centre across axis (an arm's thickness at a point)."""
    axis = Vector(axis).normalized()
    side = axis.cross(Vector((0, 0, 1))).normalized()
    rs = []
    for i in range(10):
        d = (Matrix.Rotation(2 * math.pi * i / 10, 3, axis) @ side).normalized()
        hit = fit.tree.ray_cast(centre + d * 0.32, -d, 0.32)
        if hit[0] is not None:
            rs.append((hit[0] - centre).length)
    rs.sort()
    return rs[len(rs) // 2] if rs else 0.18


def wrist(S, m, fit, side):
    """Leather wrist cuffs lashed with rope: a fisherman's bracers. The right one has a
    brass hook charm, the left a knot of red line."""
    s = "l" if side < 0 else "r"
    g = S.group(f"wrist_{s}", f"wrist_{s}", "kung-fu bracers in a fisherman's leather and rope")
    at = fit.points[f"wrist_{s}"]
    _, down = P.arm_frame(side, R, H, ARM)
    rad = fit_radius(fit, at, down) + 0.015
    P.band(g.bm(m["leather"]), at, down, rad, 0.15, segs=14, thick=0.022)
    for k in (-0.058, 0.058):
        P.ring(g.bm(m["cord"]), at + down * k, down, rad + 0.022, 0.012, segs=12, sides=4)
    front = Vector((0, 0, -1))
    if side > 0:
        hb = g.bm(m["brass"])
        top = at + front * (rad + 0.03) + down * 0.06
        K.tube(hb, top, top + down * 0.08, 0.008, 0.008, 6)
        K.tube(hb, top + down * 0.08, top + down * 0.1 + front * 0.03, 0.008, 0.008, 6)
        K.tube(hb, top + down * 0.1 + front * 0.03, top + down * 0.065 + front * 0.05, 0.007, 0.002, 6)
        P.ring(hb, top - down * 0.005, Vector((1, 0, 0)), 0.013, 0.005, segs=8, sides=4)
    else:
        K.sphere(g.bm(m["red"]), at + front * (rad + 0.03) + down * 0.06, 0.032, 8, 5)
        K.tube(g.bm(m["red"]), at + front * (rad + 0.03) + down * 0.06, at + front * (rad + 0.05) + down * 0.17,
               0.011, 0.006, 5)


def float_charm(S, m, fit):
    """A sea-glass fishing float in a rope net, hung from his belt on the right hip
    (river water; the angler's lucky charm)."""
    g = S.group("float", "torso", "a glass fishing float in rope netting: river water, the angler's luck")
    d = Vector((math.sin(0.75), 0, -math.cos(0.75)))
    hang, n = fit.surface((0, 0.62, 0), d, 0.04)
    c = hang + Vector((0, -0.14, 0)) + n * 0.05
    K.sphere(g.bm(m["glass"]), c, 0.085, 12, 7)
    cb = g.bm(m["cord"])
    P.ring(cb, c, (0, 1, 0), 0.086, 0.009, segs=12, sides=4)
    P.ring(cb, c, (1, 0, 0.6), 0.086, 0.008, segs=12, sides=4)
    P.ring(cb, c, (-1, 0, 0.6), 0.086, 0.008, segs=12, sides=4)
    K.tube(cb, c + Vector((0, 0.085, 0)), hang, 0.011, 0.011, 5)
    K.sphere(cb, hang, 0.026, 6, 4)


def lure(S, m):
    """A feathered fishing fly hooked into his cap's band over the left ear: the old
    angler's trophy."""
    g = S.group("cap_lure", "head", "a fly hooked in his cap band: an old angler's trophy")
    xf = Matrix.Translation(CAP_BASE) @ Euler((CAP_TILT, 0, 0), "XYZ").to_matrix().to_4x4()
    a = math.radians(200)  # round the band from the right side: over the left ear, a little back
    at = xf @ Vector((math.cos(a) * 0.52, 0.085, -math.sin(a) * 0.52))
    out = (at - xf @ Vector((0, 0.085, 0))).normalized()
    up = Vector((0, 1, 0))
    back = out.cross(up).normalized() * -1
    shank_a, shank_b = at + out * 0.01 - back * 0.07, at + out * 0.025 + back * 0.06
    K.tube(g.bm(m["brass"]), shank_a, shank_b, 0.008, 0.008, 5)
    K.tube(g.bm(m["red"]), shank_a.lerp(shank_b, 0.15), shank_a.lerp(shank_b, 0.7), 0.02, 0.016, 6)
    for k, mat in ((0, "foam"), (1, "red"), (2, "kerchief")):
        d = (back * (0.7 + 0.15 * k) + up * (0.8 - 0.2 * k) + out * 0.25).normalized()
        P.cone(g.bm(m[mat]), shank_b, shank_b + d * (0.19 - 0.025 * k), 0.026, sides=6)
    # The hook's barb curling into the band.
    K.tube(g.bm(m["brass"]), shank_a, shank_a - out * 0.025 + back * 0.02, 0.007, 0.003, 5)


def upright(p, n):
    """A frame at p facing n (its local +Z), its local +Y as close to up as it can."""
    n = Vector(n).normalized()
    x = Vector((0, 1, 0)).cross(n).normalized()
    y = n.cross(x).normalized()
    m = Matrix((x, y, n)).transposed().to_4x4()
    m.translation = Vector(p)
    return m


def patch(S, m, fit):
    """An embroidered roundel on his right breast: a salmon leaping a wave, in a gold
    rope ring (the element, worn like a captain's insignia)."""
    g = S.group("chest_patch", "torso", "embroidered insignia: a salmon leaping a wave (element)")
    p, n = fit.surface((0.3, 1.06, 0), (0.42, 0.18, -1), 0.03)
    xf = upright(p, n)
    K.disc(g.bm(m["kerchief"]), p, n, (0.12, 0.12, 0.012), 16, 4)
    P.ring(g.bm(m["brass"]), p + n * 0.006, n, 0.12, 0.013, segs=18, sides=4)
    wave = [(-0.09, -0.03), (-0.05, -0.01), (-0.02, -0.04), (0.02, -0.015), (0.05, -0.045), (0.09, -0.02),
            (0.09, -0.06), (-0.09, -0.06)]
    P.plate(g.bm(m["foam"]), wave, 0.01, xf @ Matrix.Translation((0, 0, 0.012)))
    fish = [(-0.07, -0.0), (-0.03, 0.04), (0.02, 0.06), (0.06, 0.055), (0.085, 0.07), (0.075, 0.04), (0.09, 0.02),
            (0.06, 0.035), (0.02, 0.025), (-0.03, 0.005)]
    P.plate(g.bm(m["salmon"]), fish, 0.012, xf @ Matrix.Translation((0, 0, 0.016)))


# --- Club -------------------------------------------------------------------------------

# The salmon's body along -Z: (z, half-width, half-height, centre y).
FISH = [(-0.005, 0.03, 0.045, 0.0), (-0.12, 0.034, 0.055, 0.0), (-0.28, 0.048, 0.08, 0.0), (-0.5, 0.075, 0.13, 0.005),
        (-0.85, 0.105, 0.185, 0.01), (-1.25, 0.122, 0.215, 0.012), (-1.6, 0.12, 0.205, 0.01),
        (-1.9, 0.108, 0.18, 0.0), (-2.1, 0.088, 0.14, -0.01), (-2.22, 0.06, 0.09, -0.015), (-2.28, 0.035, 0.05, -0.02),
        (-2.3, 0.012, 0.015, -0.022)]


def fish_at(z, a):
    """A point on the fish's skin at z and angle a (0 its right side, pi/2 the back), and its normal."""
    for i in range(len(FISH) - 1):
        z0, w0, h0, y0 = FISH[i]
        z1, w1, h1, y1 = FISH[i + 1]
        if z1 <= z <= z0:
            t = (z0 - z) / (z0 - z1)
            w, hh, y = w0 + (w1 - w0) * t, h0 + (h1 - h0) * t, y0 + (y1 - y0) * t
            p = Vector((math.cos(a) * w, y + math.sin(a) * hh, z))
            n = Vector((math.cos(a) / w, math.sin(a) / hh, 0)).normalized()
            return p, n
    return Vector((0, 0, z)), Vector((0, 1, 0))


def club(S, m):
    fish = S.group("salmon", "Club", "the frozen salmon, held by the tail: pink back, silver belly")
    tmp = K.bmesh.new()
    P.loft(tmp, [((0, y, z), w, hh) for z, w, hh, y in FISH], sides=16, caps=(True, False))
    P.split_faces(tmp, lambda p: p.y > 0.0, fish.bm(m["salmon"]), fish.bm(m["belly"]))
    # Dark spots along the back (a coho's freckles).
    sp = fish.bm(m["spot"])
    for i in range(14):
        z = -0.45 - i * 0.105
        a = math.pi * (0.5 + (0.22 if i % 2 else -0.2) + 0.06 * math.sin(i * 2.3))
        p, n = fish_at(z, a)
        K.disc(sp, p + n * 0.004, n, (0.018, 0.024, 0.008), 8, 3)
        if i % 3 == 0:
            p, n = fish_at(z - 0.05, math.pi - a)
            K.disc(sp, p + n * 0.004, n, (0.015, 0.02, 0.008), 8, 3)
    fins = S.group("salmon_fins", "Club", "fins, and the forked tail beyond the fist")
    fb = fins.bm(m["fin"])
    side_plane = Matrix.Rotation(-math.pi / 2, 4, "Y")  # local X -> +Z (back toward the grip), Y up

    def fin(outline, at):
        P.plate(fb, outline, 0.016, Matrix.Translation(Vector(at)) @ side_plane)

    # Outlines in (z, y) offsets from at; +z runs back toward the grip.
    fin([(0.0, 0.03), (0.2, 0.15), (0.17, 0.04), (0.13, 0.0), (0.17, -0.04), (0.2, -0.15), (0.0, -0.03)],
        (0, 0, 0.0))                                                                   # forked tail
    fin([(0.0, 0.0), (0.16, 0.13), (0.38, 0.1), (0.3, 0.0)], (0, 0.2, -1.3))            # dorsal
    fin([(0.0, 0.0), (0.05, 0.05), (0.09, 0.0)], (0, 0.075, -0.5))                     # adipose
    fin([(0.0, 0.0), (0.1, -0.1), (0.2, -0.08), (0.17, 0.0)], (0, -0.12, -0.7))         # anal
    fin([(0.0, 0.0), (0.08, -0.08), (0.16, -0.07), (0.14, 0.0)], (0, -0.19, -1.3))      # pelvic
    for s in (-1, 1):                                                                 # pectorals
        p, n = fish_at(-1.86, (0.0 if s > 0 else math.pi) - s * 0.5)
        P.plate(fb, [(0, 0), (0.06, -0.04), (0.17, -0.06), (0.09, 0.0)], 0.014,
                P.frame(p, (0, -0.4, 1), (s, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    head = S.group("salmon_head", "Club", "a round, surprised eye and a gaping mouth: 'caught!'")
    gl = head.bm(m["fin"])
    for s in (-1, 1):
        pts = []
        for k in range(6):
            a = (0.0 if s > 0 else math.pi) + s * (-0.9 + 1.8 * k / 5)
            p, n = fish_at(-2.0 + 0.03 * math.cos(a), a)
            pts.append(p + n * 0.006)
        for i in range(5):
            K.tube(gl, pts[i], pts[i + 1], 0.009, 0.009, 5)
        p, n = fish_at(-2.13, (0.0 if s > 0 else math.pi) - s * 0.45)
        K.disc(head.bm(m["belly"]), p + n * 0.008, n, (0.05, 0.05, 0.02), 12, 5)
        K.disc(head.bm(m["ink"]), p + n * 0.024 + Vector((0, 0, -0.008)), n, (0.026, 0.026, 0.01), 10, 4)
    K.disc(head.bm(m["ink"]), (0, -0.03, -2.284), (0, -0.1, -1), (0.035, 0.026, 0.01), 10, 5)
    P.cone(head.bm(m["salmon"]), (0, -0.045, -2.24), (0, -0.012, -2.296), 0.025, sides=6)   # the kype
    # Catch of the Day: the hook still in its lip, a bit of line trailing back.
    hb = head.bm(m["brass"])
    hp = Vector((0.04, -0.03, -2.25))
    K.tube(hb, hp, hp + Vector((0.03, -0.05, 0.02)), 0.006, 0.006, 5)
    K.tube(hb, hp + Vector((0.03, -0.05, 0.02)), hp + Vector((0.0, -0.07, 0.04)), 0.006, 0.004, 5)
    line = head.bm(m["foam"])
    K.tube(line, hp, hp + Vector((0.08, 0.03, 0.2)), 0.004, 0.004, 4)
    K.tube(line, hp + Vector((0.08, 0.03, 0.2)), hp + Vector((0.1, -0.06, 0.42)), 0.004, 0.004, 4)
    # Frost: patches of rime on the back and flanks, a few crystals standing out of them.
    ice = S.group("frost", "Club", "frozen solid: rime patches and a few ice crystals")
    ib = ice.bm(m["ice"])
    for i, (z, a, sz) in enumerate(((-0.6, 1.35, 0.07), (-0.95, 1.85, 0.09), (-1.35, 1.2, 0.08), (-1.7, 1.75, 0.07),
                                    (-1.98, 1.45, 0.05), (-0.8, 2.7, 0.06), (-1.5, 0.25, 0.065), (-1.15, 3.3, 0.05))):
        p, n = fish_at(z, a)
        K.disc(ib, p, n, (sz, sz * 1.6, 0.012), 7, 3)
        if i % 2 == 0:
            q = Vector((0, 0, 1)).rotation_difference(n)
            m4 = Matrix.Translation(p + n * 0.008) @ q.to_matrix().to_4x4() @ Matrix.Rotation(i * 0.9, 4, "Z")
            P.transformed(ib, lambda b, sz=sz: K.bmesh.ops.create_cone(
                b, cap_ends=True, segments=4, radius1=sz * 0.35, radius2=0.0, depth=sz * 0.9,
                matrix=Matrix.Translation((0, 0, sz * 0.3))), m4)
    # The grip: rope lashed round the tail's wrist, a red band either end.
    grip = S.group("grip", "Club", "rope-lashed tail grip with red bands")
    for i in range(4):
        z = -0.03 - i * 0.055
        wz, hz = abs(fish_at(z, 0)[0].x), fish_at(z, math.pi / 2)[0].y
        P.band(grip.bm(m["cord"]), (0, 0, z), (0, 0, 1), 1.0, 0.045, segs=12, thick=0.014,
               scale=(wz + 0.002, hz + 0.002))
    for z in (-0.01, -0.245):
        wz, hz = abs(fish_at(z, 0)[0].x), fish_at(z, math.pi / 2)[0].y
        P.band(grip.bm(m["red"]), (0, 0, z), (0, 0, 1), 1.0, 0.028, segs=12, thick=0.022,
               scale=(wz + 0.004, hz + 0.004))


def main():
    a = P.cli()
    S = P.Set("Body")
    fit = P.Fit(P.fit_path(ANIMAL, a.get("fit")), fallback_points())
    rig(S, fit)
    m = materials()
    kerchief(S, m, fit)
    for side in (-1, 1):
        wrist(S, m, fit, side)
    float_charm(S, m, fit)
    lure(S, m)
    patch(S, m, fit)
    S.finish(blockers=fit.meshes)
    fit.remove()
    man = S.manifest({"animal": ANIMAL, "fitted_to": os.path.basename(fit.path),
                      "wiggles": {"wiggle_kerchief": {"axis": [0, 0, 1], "amp": 0.14, "speed": 2.1, "kind": "sway"}}})
    P.export(S.root, os.path.join(P.OUT, f"{ANIMAL}_acc.glb"), man)
    P.save_blend(os.path.join(HERE, f"{ANIMAL}_acc.blend"))
    print(f"[parts] {ANIMAL} acc: {man['tris']} tris; " + ", ".join(f"{k} {v['tris']}" for k, v in man["parts"].items()))

    S = P.Set("Club")
    m = materials()
    club(S, m)
    S.finish(prefix="GEO-", rays=14, dist=0.15)
    P.snap_tip(S.root, REACH)
    P.club_markers(S.root, REACH)
    lo, hi = P.club_extent(S.root)
    man = S.manifest({"animal": ANIMAL, "club": "salmon", "reach": REACH, "z_min": round(lo, 4), "z_max": round(hi, 4)})
    P.export(S.root, os.path.join(P.OUT, f"{ANIMAL}_club.glb"), man)
    P.save_blend(os.path.join(HERE, f"{ANIMAL}_club.blend"))
    print(f"[parts] {ANIMAL} club: {man['tris']} tris, z {lo:.3f}..{hi:.3f} (reach {REACH})")


main()
