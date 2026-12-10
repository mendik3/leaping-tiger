"""Rebuild the Bamboo Grove boar, guardian of the grove:

    blender -b --python art/blender/bosses/boar.py                         # the recommended variant -> assets/bosses/boar.glb
    blender -b --python art/blender/bosses/boar.py -- --variant guardian   # another variant -> build/bosses/boar_guardian.glb
    blender -b --python art/blender/bosses/boar.py -- --variant brute --out /tmp/b.glb --blend

(or BOAR_VARIANT=guardian in the environment). Variants: see VARIANTS below.
--blend also saves the source as art/blender/bosses/boar_<variant>.blend.
Review renders: boar_review.py, then boar_sheets.py + ../review_sheet.py.

All sculpt coordinates use the game's metres, Y up, nose along -Z. The armature
animates in place (no root motion) so the server owns the charge's trajectory.
Bones: Barrel is the root (at 0,1,0); Skull (with Jaw > Tongue, EyeL/EyeR,
EarL/EarR), Brush (tail), Bell, ForeL/ForeR/HindL/HindR and their *Shin bones
hang under it. Barrel and Tongue have location tracks, every bone rotation.
Clips: Idle, Windup, Charge, Crash, Stunned, Defeated (24 fps).

Shape: the mass is up front (a huge shoulder hump and a massive wedge of a head
on short thick legs, small hindquarters), so it reads as a giant from any
angle. The heading reads from above: pale blaze down the forehead and snout,
long curved ivory tusks out to the sides of the snout, a red rope collar
between head and hump. A baked occlusion pass sits in the "Col" vertex colour
(COLOR_0), as on the fighters.
"""
import os
import sys
from collections import defaultdict
from math import cos, radians, sin, tau, pi
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

RECOMMENDED = "brute"

# Each variant: its palette and its trappings. Everything else is shared.
VARIANTS = {
    # A scarred old bruiser: rust hide, near-black mane, chipped tusk, a scar
    # over the left eye, a torn ear, a frayed red rope collar with a bronze bell.
    "brute": {
        "palette": {
            "hide": "8a4a2e", "saddle": "53302b", "bristle": "1f171b", "blaze": "f2e2bd",
            "snout": "c98a72", "ivory": "fff1cb", "horn": "2a2128", "rope": "b8302a",
            "rope_dark": "7a1b1f", "bronze": "c99236", "bronze_dark": "6a451c",
            "eye": "fff6dc", "iris": "f0a320", "ink": "1d171d", "scar": "e9b098",
            "mouth": "4f1f2b", "tongue": "d46f7c", "inner_ear": "b9705e", "chip": "d9c08e",
            "tuft": "5a3022", "moss": "93a13c", "paper": "efd98e", "seal": "c3342b",
        },
        "hump": 1.0, "tusk_len": 1.0, "tusk_curl": 0.0, "chip": True, "scar": True,
        "torn_ear": True, "moss": 0, "tags": False, "seal": False,
    },
    # The grove's ancient keeper: ash-dun hide, moss growing in the mane, long
    # crescent tusks, pale cheek whiskers, a vermilion seal on the
    # blaze, talisman papers on the rope collar with the bronze bell.
    "guardian": {
        "palette": {
            "hide": "8d7763", "saddle": "3d3436", "bristle": "2b2428", "blaze": "f4e9cf",
            "snout": "c99482", "ivory": "fff4d6", "horn": "2b2427", "rope": "b8302a",
            "rope_dark": "7a1b1f", "bronze": "c99236", "bronze_dark": "6a451c",
            "eye": "fff6dc", "iris": "e0b23a", "ink": "1d171d", "scar": "e9b098",
            "mouth": "4f1f2b", "tongue": "d46f7c", "inner_ear": "b98a78", "chip": "d9c08e",
            "tuft": "a89886", "moss": "6e7b38", "paper": "efd98e", "seal": "c3342b",
        },
        "hump": 0.94, "tusk_len": 1.18, "tusk_curl": 1.0, "chip": False, "scar": False,
        "torn_ear": False, "moss": 7, "tags": True, "seal": True,
    },
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    variant = os.environ.get("BOAR_VARIANT", RECOMMENDED)
    out, blend = None, False
    i = 0
    while i < len(argv):
        if argv[i] == "--variant":
            variant, i = argv[i + 1], i + 1
        elif argv[i] == "--out":
            out, i = argv[i + 1], i + 1
        elif argv[i] == "--blend":
            blend = True
        i += 1
    if variant not in VARIANTS:
        raise SystemExit(f"unknown boar variant {variant!r}; one of {sorted(VARIANTS)}")
    if out is None:
        out = (ROOT / "assets" / "bosses" / "boar.glb") if variant == RECOMMENDED \
            else (ROOT / "build" / "bosses" / f"boar_{variant}.glb")
    return variant, Path(out), blend


VARIANT, DESTINATION, SAVE_BLEND = parse_args()
V = VARIANTS[VARIANT]

K.reset()
K.clear_mats()
scene = bpy.context.scene
scene.render.fps = 24
materials = {key: K.mat(key, value) for key, value in V["palette"].items()}
meshes = defaultdict(bmesh.new)   # (bone, colour) -> bmesh, rigidly bound
solids = []                       # (object, weight function) for sculpted blobs
joints = {}


def joint(name, centre, parent=None):
    joints[name] = (Vector(centre), parent)


def rigid(bone):
    return lambda p: {bone: 1.0}


def blend(a, b, z0, z1, most=0.5):
    """Bound to a, easing toward b (at most `most`) as z goes from z0 to z1."""
    def weights(p):
        u = max(0.0, min(1.0, (p.z - z0) / (z1 - z0)))
        u = u * u * (3 - 2 * u) * most
        return {a: 1.0 - u, b: u} if u > 0 else {a: 1.0}
    return weights


# --- Primitives (Godot space) ------------------------------------------------

def oval(bone, colour, centre, radius, rotation=(0, 0, 0), segs=16, rings=10):
    K.ellipsoid(meshes[bone, colour], centre, radius,
                tuple(radians(a) for a in rotation), segs=segs, rings=rings)


def sweep_bm(bm, sections, across=(1, 0, 0), sides=12, steps=3):
    """A solid through (x,y,z,half-width,half-depth) cross sections (Catmull-Rom)."""
    points = [Vector(s) for s in sections]
    samples = []
    for i, a in enumerate(points[:-1]):
        p, b, q = points[max(0, i - 1)], points[i + 1], points[min(i + 2, len(points) - 1)]
        for step in range(steps):
            t = step / steps
            samples.append((2*a + (-p+b)*t + (2*p-5*a+4*b-q)*t*t
                            + (-p+3*a-3*b+q)*t*t*t) * 0.5)
    samples.append(points[-1])
    centres = [Vector(p[:3]) for p in samples]
    rings = []
    for i, (centre, p) in enumerate(zip(centres, samples)):
        direction = (centres[min(i + 1, len(samples)-1)] - centres[max(i - 1, 0)]).normalized()
        v = direction.cross(Vector(across))
        if v.length < 1e-4:
            v = direction.cross(Vector((0, 0, 1)))
        v.normalize()
        u = v.cross(direction).normalized()
        ring = [bm.verts.new(centre + u * (max(0.002, p[3])*cos(tau*j/sides))
                             + v * (max(0.002, p[4])*sin(tau*j/sides))) for j in range(sides)]
        if rings:
            prev = rings[-1]
            for j in range(sides):
                k = (j + 1) % sides
                bm.faces.new((prev[j], prev[k], ring[k], ring[j]))
        rings.append(ring)
    bm.faces.new(reversed(rings[0]))
    bm.faces.new(rings[-1])


def sweep(bone, colour, sections, across=(1, 0, 0), sides=12, steps=3):
    sweep_bm(meshes[bone, colour], sections, across, sides, steps)


def cone(bone, colour, base, tip, r, bend=(0, 0, 0), sides=6):
    """A chunky round tuft: base radius r, tapering to a point, bowed by bend at its middle."""
    base, tip = Vector(base), Vector(tip)
    mid = base.lerp(tip, 0.5) + Vector(bend)
    sweep(bone, colour, [(*base, r, r), (*base.lerp(mid, .6), r*.8, r*.8), (*mid, r*.55, r*.55),
                         (*mid.lerp(tip, .55), r*.28, r*.28), (*tip, .006, .006)],
          sides=sides, steps=2)


def cap(bone, colour, centre, normal, R, angle, segs=18, rings=4):
    """A spherical cap of radius R about centre, facing normal, angle (rad) wide: iris, pupil."""
    bm = meshes[bone, colour]
    d = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    c = Vector(centre)
    tip = bm.verts.new(c + q @ Vector((0, 0, R)))
    prev = None
    for i in range(1, rings + 1):
        a = angle * i / rings
        row = [bm.verts.new(c + q @ Vector((R*sin(a)*cos(tau*j/segs), R*sin(a)*sin(tau*j/segs), R*cos(a))))
               for j in range(segs)]
        for j in range(segs):
            k = (j + 1) % segs
            if prev is None:
                bm.faces.new((tip, row[j], row[k]))
            else:
                bm.faces.new((prev[j], row[j], row[k], prev[k]))
        prev = row


def revolve(bone, colour, centre, profile, sides=20):
    """A surface of revolution about +Y through centre: profile [(radius, dy)], top to bottom, capped."""
    bm = meshes[bone, colour]
    c = Vector(centre)
    rings = [[bm.verts.new(c + Vector((r*cos(tau*j/sides), dy, r*sin(tau*j/sides)))) for j in range(sides)]
             for r, dy in profile]
    for a, b in zip(rings, rings[1:]):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((a[j], a[k], b[k], b[j]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))


def solid(name, colour, build, weights, voxel=0.03, smooth=5, faces=1500):
    ob = K.blob(name, build, voxel=voxel, smooth=smooth, faces=faces, material=materials[colour])
    solids.append((ob, weights))
    return ob


def ell(bm, centre, radii, rot=(0, 0, 0)):
    K.ellipsoid(bm, centre, radii, tuple(radians(a) for a in rot), segs=20, rings=12)


def paint(ob, region, planes=()):
    """Cuts ob along planes, then gives each face the colour region(centre, normal) names (None: keep)."""
    if planes:
        K.cut(ob, planes)
    names = [m.name for m in ob.data.materials]
    bm = K.godot_bm(ob)
    bm.normal_update()
    for f in bm.faces:
        colour = region(f.calc_center_median(), f.normal)
        if colour is None:
            continue
        if colour not in names:
            ob.data.materials.append(materials[colour])
            names.append(colour)
        f.material_index = names.index(colour)
    K.write_godot_bm(ob, bm)


# --- The sculpt ----------------------------------------------------------------

HUMP = V["hump"]


def torso(bm):
    ell(bm, (0, 1.95*HUMP + .05*(1-HUMP), -.40), (.86, .92*HUMP, .86))   # the shoulder hump
    ell(bm, (0, 1.80, -.92), (.64, .70, .50))                            # the bull neck
    ell(bm, (0, 1.25, -.62), (.74, .68, .66))                            # deep brisket
    ell(bm, (0, 1.42, .22), (.64, .68, .72))                             # barrel
    ell(bm, (0, 1.25, .86), (.52, .56, .56))                             # small hindquarters
    for s in (-1, 1):
        ell(bm, (s*.46, 1.28, -.55), (.34, .52, .44))                    # shoulder blades over the forelegs
        ell(bm, (s*.30, 1.26, .84), (.26, .40, .38))                     # hams


def head(bm):
    ell(bm, (0, 1.80, -1.22), (.68, .62, .58))            # cranium
    ell(bm, (0, 1.98, -1.05), (.50, .38, .42))            # crown into the hump
    for s in (-1, 1):
        ell(bm, (s*.45, 1.42, -1.32), (.38, .46, .48), (0, s*-12, s*8))   # heavy jowls
    for i in range(6):                                     # the tapering snout
        t = i / 5
        ell(bm, (0, 1.60 - .40*t, -1.45 - .42*t), (.45 - .13*t, .43 - .15*t, .27))


def leg_upper(x, z, front):
    def build(bm):
        if front:
            K.chain(bm, [(x, 1.25, z), (x*1.02, .78, z - .02), (x*1.03, .50, z)], [.31, .27, .23], step=.5)
        else:
            ell(bm, (x, 1.22, z), (.28, .40, .36))
            K.chain(bm, [(x, 1.10, z + .02), (x, .74, z + .14), (x, .50, z + .10)], [.29, .23, .20], step=.5)
    return build


def leg_lower(x, z):
    def build(bm):
        K.chain(bm, [(x, .52, z), (x, .30, z - .01), (x, .17, z - .02)], [.21, .19, .21], step=.5)
    return build


def sculpt():
    joint("Barrel", (0, 1, 0))
    joint("Skull", (0, 1.70, -.86), "Barrel")
    joint("Jaw", (0, 1.30, -1.28), "Skull")
    joint("Brush", (0, 1.55, 1.36), "Barrel")

    body = solid("torso", "hide", torso, blend("Barrel", "Skull", -.70, -1.30, .55), voxel=.035, faces=3200)
    skull = solid("head", "hide", head, blend("Skull", "Barrel", -1.0, -.70, .5), voxel=.028, faces=3000)
    solid("jaw", "saddle", lambda bm: ell(bm, (0, 1.06, -1.62), (.33, .19, .42), (8, 0, 0)),
          rigid("Jaw"), voxel=.025, faces=500)

    # Dark saddle over the hump, cut crisp along one tilted plane (lower at the withers).
    paint(body, lambda p, n: "saddle" if p.y - 2.0 - .12*p.z > 0 else None,
          planes=[((0, 2.0, 0), (0, 1, -.12))])
    # The blaze: a pale stripe from the brow down the bridge of the snout, the
    # brightest thing seen from above, pointing where the boar is going. Its
    # edges are the cut planes x = +-(.33 + .1 z): .13 wide at the nose, .22 at the brow.
    above_snout = lambda p: p.y > 1.62 + .95*(min(p.z, -1.45) + 1.45)
    paint(skull, lambda p, n: ("blaze" if abs(p.x) < .33 + .1*p.z and p.z < -1.0 and above_snout(p) else None),
          planes=[((.33, 0, 0), (1, 0, -.1)), ((-.33, 0, 0), (1, 0, .1)), ((0, 0, -1.0), (0, 0, 1))])

    tree = K.bvh_of(body, skull)
    head_tree = K.bvh_of(skull)

    # Nose disc and nostrils.
    oval("Skull", "snout", (0, 1.19, -2.03), (.30, .24, .11), (-14, 0, 0), segs=20, rings=10)
    for s in (-1, 1):
        oval("Skull", "ink", (s*.11, 1.18, -2.125), (.06, .085, .03), (-14, s*14, s*-12), segs=10, rings=6)
    # Mouth: a dark gap, the tongue on the jaw (shows when the jaw drops).
    oval("Skull", "mouth", (0, 1.13, -1.56), (.27, .10, .40), (6, 0, 0))
    # The tongue hangs on its own bone: tucked in at rest, lolling out when stunned.
    joint("Tongue", (0, 1.16, -1.38), "Jaw")
    oval("Tongue", "tongue", (0, 1.16, -1.64), (.15, .05, .28), (6, 0, 0))

    # Tusks: big ivory crescents out past the snout, seen from every angle.
    L, curl = V["tusk_len"], V["tusk_curl"]
    for s in (-1, 1):
        path = [(s*.22, 1.12, -1.80, .085, .095), (s*.45, 1.10, -1.92, .10, .105),
                (s*(.66 + .04*L), 1.24, -1.93 - .02*L, .092, .095),
                (s*(.80 + .06*L - .04*curl), 1.24 + .32*L, -1.82 - .05*curl, .072, .075),
                (s*(.80 + .04*L - .16*curl), 1.38 + .44*L + .05*curl, -1.62 - .20*curl, .045, .046),
                (s*(.72 - .26*curl), 1.50 + .44*L + .18*curl, -1.46 - .26*curl, .008, .008)]
        if V["chip"] and s > 0:
            # Chipped on a stump long ago: a blunt, flat, darker break.
            path = path[:4] + [(s*.81, 1.38 + .30*L, -1.74, .058, .06)]
            end, before = Vector(path[-1][:3]), Vector(path[-2][:3])
            K.disc(meshes["Skull", "chip"], end + (end - before).normalized()*.004, end - before,
                   (.052, .055, .01), segs=12, rings=3)
        sweep("Skull", "ivory", path, across=(0, 0, 1), sides=14)
        # Whetters: short upper tusks over the lip.
        cone("Skull", "ivory", (s*.20, 1.20, -1.90), (s*.33, 1.42, -1.86), .045, bend=(s*.04, 0, .02))

    # Eyes: big, set into the face under a heavy brow. The iris and pupil
    # ride the EyeL/EyeR bones round the eyeball, so they can cross and swim.
    for s in (-1, 1):
        side = "L" if s < 0 else "R"
        d = Vector((s*.74, .22, -.64)).normalized()
        hit, _ = K.surface(head_tree, (s*.18, 1.70, -1.30), d)
        R = .185
        c = hit - d*.085
        joint("Eye" + side, c, "Skull")
        oval("Skull", "eye", c, (R, R, R), segs=16, rings=10)
        # The eye looks ahead (where it charges), not out to the side.
        look = d.lerp(Vector((0, -.05, -1)), .38).normalized()
        cap("Eye" + side, "iris", c, look, R*1.012, radians(36))
        cap("Eye" + side, "ink", c, look, R*1.022, radians(20))
        glint = (Matrix.Rotation(radians(-14), 3, Vector((0, 1, 0)).cross(look)) @ look)
        glint = (Matrix.Rotation(radians(10*s), 3, Vector((0, 1, 0))) @ glint).normalized()
        oval("Eye" + side, "eye", c + glint*R*1.03, (.026, .03, .014), segs=10, rings=6)
        up = Vector((0, 1, 0))
        out = up.cross(d).normalized() * s * -1          # across the eye, toward the back of the head

        def onto(q, lift):
            """q pushed out along d onto the head or the lidded eyeball, whichever is outermost."""
            p, n = K.surface(head_tree, q, d)
            o = q - d
            oc = o - c
            b = oc.dot(d)
            disc = b*b - (oc.dot(oc) - (R*1.05)**2)
            if disc > 0:
                pe = o + d*(-b + disc**.5)
                if (pe - q).dot(d) > (p - q).dot(d):
                    p, n = pe, (pe - c).normalized()
            return p + n*lift

        # Upper lid: a dark hood over the top of the eye, lower at the nose end: a glower.
        lid = (up + out*-.95 + d*.15).normalized()
        cap("Skull", "saddle", c, lid, R*1.045, radians(66), segs=14, rings=4)
        # Brow: a heavy dark bar lying on the face, low over the inner corner, rising outward.
        brow = [onto(c + up*R*u - out*R*v, .035) for u, v in ((.55, 1.45), (.80, 1.05), (1.20, .30),
                                                                (1.50, -.50), (1.62, -1.25))]
        sweep("Skull", "saddle", [(*brow[0], .03, .04), (*brow[1], .055, .075), (*brow[2], .06, .085),
                                  (*brow[3], .05, .07), (*brow[4], .012, .015)], across=tuple(d), sides=10)
        if V["scar"] and s < 0:
            # A pale scar raked from the brow down across the lid, broken by the open eye, on down the cheek.
            def scar_at(t):
                return onto(c + up*R*(2.5 - 4.8*t) + out*R*(-.7 + 1.7*t), .014)
            for ts, width in (((0, .16, .32, .48), (.022, .046, .042, .016)), ((.75, .87, 1.0), (.02, .042, .014))):
                sweep("Skull", "scar", [(*scar_at(t), w, w*.8) for t, w in zip(ts, width)],
                      across=tuple(d), sides=8, steps=2)
        # Cheek tufts: two flat swept-back flames of fur that widen the head from above.
        for j in range(2):
            base = Vector((s*.62, 1.48 - j*.20, -1.24 + j*.08))
            p, n = K.surface(head_tree, base, (s, -.15*j, .2))
            tip = p + Vector((s*(.13 - .03*j), -.03 - .05*j, .36 + .03*j))
            mid = p.lerp(tip, .45) + n*.05
            sweep("Skull", "tuft", [(*(p - n*.07), .05, .13 - .02*j), (*mid, .045, .10 - .015*j),
                                    (*tip, .01, .01)], across=tuple(n), sides=8, steps=3)

    # Ears: thick leaves (never paper cards), pricked up and out above the brow.
    for s in (-1, 1):
        ear = "Ear" + ("L" if s < 0 else "R")
        joint(ear, (s*.40, 2.12, -1.00), "Skull")
        torn = V["torn_ear"] and s > 0
        tip = 1.0 if not torn else .72
        sweep(ear, "saddle", [(s*.36, 2.06, -.98, .19, .11), (s*.52, 2.26, -.96, .24, .10),
                              (s*.68, 2.46, -.90, .17, .075), (s*(.70 + .16*tip), 2.48 + .22*tip, -.84, .04*tip + .01, .03)],
              across=(0, 0, 1), sides=10)
        sweep(ear, "inner_ear", [(s*.46, 2.18, -1.06, .12, .03), (s*.56, 2.30, -1.04, .15, .04),
                                 (s*.68, 2.46, -.985, .10, .03), (s*(.70 + .12*tip), 2.48 + .16*tip, -.94, .01, .01)],
              across=(0, 0, 1), sides=8)

    # Mane: chunky round bristle tufts (three cones each) from the crown over
    # the hump, tallest on the hump.
    for i in range(13):
        z = -1.00 + i*.135
        bone = "Skull" if z < -.92 else "Barrel"
        top, n = K.surface(tree, (0, 1.6, z), (0, 1, 0))
        peak = max(0.0, 1 - abs(z + .40) / 1.0)
        length = .20 + .34*peak
        r = .07 + .045*peak
        lean = Vector((0, 1, .75)).normalized()
        for k, (ox, splay, f) in enumerate([(0, 0, 1.0), (-.12, -.30, .72), (.12, .30, .72)]):
            if (i % 3 or peak < .35) and k:
                continue
            base = top + Vector((ox, -.05, 0))
            tipv = base + (lean + Vector((splay, 0, 0))).normalized() * length * f
            cone(bone, "bristle", base, tipv, r*(1 if k == 0 else .8), bend=(0, .02, .06))
    # Moss in the mane (guardian).
    for i in range(V["moss"]):
        z = -.80 + i*.19
        x = (.22 if i % 2 else -.26) * (1 + .25*sin(i*1.7))
        p, n = K.surface(tree, (x, 1.6, z), (x*1.2, 1, 0))
        for j, (dx, dz, rr) in enumerate(((0, 0, 1.0), (.10, .12, .7), (-.08, -.10, .6))):
            q, m = K.surface(tree, p + Vector((dx, 0, dz)) - n*.2, n)
            K.disc(meshes["Barrel", "moss"], q + m*.012, m, (.18*rr, .15*rr, .04*rr), segs=8, rings=4)

    # Red rope collar between head and hump, knotted on the left, two frayed
    # tails; a bronze bell hangs from it under the throat.
    ring = []
    tilt = Matrix.Rotation(radians(4), 3, "X")
    centre = Vector((0, 1.58, -.95))
    for i in range(64):
        a = tau * i / 64
        dvec = tilt @ Vector((sin(a), cos(a), 0))
        p, _ = K.surface(tree, centre, dvec)
        ring.append(p + dvec*.035)
    twists = 14
    for k, colour in enumerate(("rope", "rope_dark")):
        sections = []
        for i in range(65):
            j = i % 64
            p = ring[j]
            t = (ring[(j + 1) % 64] - ring[(j - 1) % 64]).normalized()
            u = (p - centre).normalized()
            v = t.cross(u).normalized()
            ph = twists*tau*i/64 + k*pi
            sections.append(p + (u*cos(ph) + v*sin(ph))*.04)
        bm = meshes["Collar", colour]
        rings_v = []
        for i, p in enumerate(sections[:-1]):
            t = (sections[i + 1] - sections[i - 1]).normalized()
            u = (p - centre).normalized()
            v = t.cross(u).normalized()
            u = v.cross(t).normalized()
            rings_v.append([bm.verts.new(p + (u*cos(tau*j/6) + v*sin(tau*j/6))*.052) for j in range(6)])
        for i in range(len(rings_v)):
            a, b = rings_v[i], rings_v[(i + 1) % len(rings_v)]
            for j in range(6):
                bm.faces.new((a[j], a[(j + 1) % 6], b[(j + 1) % 6], b[j]))
    knot_i = 48  # a = 270 deg: the left side
    knot = ring[knot_i]
    out = (knot - centre).normalized()
    oval("Collar", "rope", knot + out*.05, (.10, .13, .12), (0, 0, 20), segs=12, rings=8)
    for k, (dz, length) in enumerate([(-.10, .62), (.10, .50)]):
        a = knot + out*.06 + Vector((0, -.05, dz))
        b = a + Vector((-.18, -length*.55, dz*.6))
        cpt = b + Vector((-.04, -length*.45, dz*.4))
        sweep("Barrel", "rope" if k == 0 else "rope_dark",
              [(*a, .05, .05), (*a.lerp(b, .5), .048, .048), (*b, .045, .045), (*cpt, .042, .042)],
              sides=7, steps=2)
        for f in range(4):   # frayed ends
            ang = tau*f/4 + k
            cone("Barrel", "rope", cpt + Vector((0, .02, 0)),
                 cpt + Vector((.07*cos(ang) - .02, -.17 - .03*(f % 2), .07*sin(ang))), .024, sides=5)
    bottom = min(ring, key=lambda p: p.y)
    joint("Bell", bottom, "Barrel")
    revolve("Bell", "rope_dark", bottom, [(.03, .03), (.05, .0), (.05, -.06), (.03, -.09)], sides=8)
    bc = bottom + Vector((0, -.08, -.02))
    revolve("Bell", "bronze", bc, [(.03, 0), (.08, -.02), (.12, -.07), (.135, -.16), (.15, -.25),
                                   (.18, -.31), (.17, -.33), (.12, -.32)], sides=20)
    revolve("Bell", "bronze_dark", bc + Vector((0, -.15, 0)), [(.142, .025), (.142, -.025)], sides=20)
    oval("Bell", "bronze_dark", bc + Vector((0, -.36, 0)), (.05, .05, .05), segs=10, rings=6)
    if V["tags"]:
        for a_deg, length in ((215, .42), (300, .36), (130, .40)):
            i = int(a_deg / 360 * 64)
            p = ring[i]
            out = (p - centre).normalized()
            top = p + out*.05
            pts = [top, top + Vector((0, -length*.5, .03)), top + Vector((0, -length, .05))]
            for colour, w, off in (("paper", .16, 0), ("seal", .07, .012)):
                bm = meshes["Collar", colour]
                K.ribbon(bm, [q + out*off for q in pts], [w], normal_hint=tuple(out), thick=.014)

    if V["seal"]:
        p, n = K.surface(head_tree, (0, 1.85, -1.45), (0, 1, -.35))
        K.disc(meshes["Skull", "seal"], p + n*.006, n, (.09, .12, .022), segs=4, rings=2)

    # Legs: short pillars, dark socks, cloven hooves.
    for s in (-1, 1):
        for front in (True, False):
            leg = ("Fore" if front else "Hind") + ("L" if s < 0 else "R")
            x, z = s*(.52 if front else .43), (-.55 if front else .90)
            joint(leg, (x, 1.15, z), "Barrel")
            kz = z if front else z + .10
            joint(leg + "Shin", (x, .50, kz), leg)
            solid(leg, "hide", leg_upper(x, z, front), rigid(leg), voxel=.025, faces=560)
            solid(leg + "Shin", "saddle", leg_lower(x*1.03 if front else x, kz), rigid(leg + "Shin"),
                  voxel=.022, faces=360)
            for toe in (-1, 1):
                hx = x*(1.03 if front else 1) + toe*.075
                sweep(leg + "Shin", "horn", [(hx, .17, kz + .02, .07, .08), (hx, .10, kz - .03, .095, .11),
                                             (hx, .04, kz - .07, .095, .12), (hx + toe*.01, .005, kz - .08, .085, .11)],
                      sides=10, steps=2)

    # Tail: a short whip with a bristle brush.
    sweep("Brush", "hide", [(0, 1.58, 1.30, .08, .08), (0, 1.60, 1.44, .06, .06), (.05, 1.48, 1.52, .045, .045),
                            (.08, 1.28, 1.55, .035, .035)], sides=8)
    cone("Brush", "bristle", (.08, 1.32, 1.55), (.13, .96, 1.60), .09, bend=(.03, 0, .03))
    cone("Brush", "bristle", (.08, 1.32, 1.54), (.01, 1.02, 1.61), .07)


def bind():
    rig = bpy.data.armatures.new("BoarSkeleton")
    arm = bpy.data.objects.new("GroveBoar", rig)
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (centre, parent) in joints.items():
        bone = rig.edit_bones.new(name)
        bone.head = K.to_b(centre)
        bone.tail = bone.head + Vector((0, .20, 0))
        if parent:
            bone.parent = rig.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = []
    for (bone, colour), bm in meshes.items():
        ob = K.obj_from_bm(bone + "_" + colour, bm, materials[colour])
        if bone == "Collar":   # the collar rides between hump and head
            weights = blend("Barrel", "Skull", -.70, -1.05, .45)
        else:
            weights = rigid(bone)
        solids.append((ob, weights))
    for ob, weights in solids:
        groups = {}
        for v in ob.data.vertices:
            p = K.B2G @ (ob.matrix_world @ v.co)
            for bone, w in weights(p).items():
                if bone not in groups:
                    groups[bone] = ob.vertex_groups.new(name=bone)
                groups[bone].add([v.index], w, "REPLACE")
        parts.append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    skin = parts[0]
    skin.name = "BoarHide"
    skin.data.validate(verbose=False)
    K.bake_ao([skin], rays=24, dist=.5, floor=.72, height=2.6, height_k=.10)
    skin.parent = arm
    modifier = skin.modifiers.new("BoarSkeleton", "ARMATURE")
    modifier.object = arm
    return arm, skin


# --- Animation -------------------------------------------------------------------

def curve(t, values):
    """Ease between hand-timed keys [(t, value)] and hold the last."""
    if t <= values[0][0]:
        return values[0][1]
    for (a, x), (b, y) in zip(values, values[1:]):
        if t <= b:
            u = max(0, (t-a)/(b-a))
            return x + (y-x)*u*u*(3-2*u)
    return values[-1][1]


CLIPS = {"Idle": 48, "Windup": 24, "Charge": 12, "Crash": 16, "Stunned": 30, "Defeated": 24}
LEGS = ["ForeL", "ForeR", "HindL", "HindR"]


def pose_idle(t, turn, shift):
    w = sin(t*tau)
    snort = curve(t, [(0, 0), (.52, 0), (.58, 1), (.70, 0), (1, 0)])
    shift["Barrel"] = (0, .025*w, 0)
    turn["Barrel"] = (1.2*w, 0, 0)
    turn["Skull"] = (-6 + 2.5*sin(t*tau + 1) + 7*snort, 5*sin(t*tau), 0)
    turn["Jaw"] = (-5*snort, 0, 0)
    flick_l = curve(t, [(0, 0), (.26, 0), (.32, 1), (.44, 0), (1, 0)])
    flick_r = curve(t, [(0, 0), (.76, 0), (.82, 1), (.92, 0), (1, 0)])
    turn["EarL"] = (12*flick_l, 0, -14*flick_l)
    turn["EarR"] = (12*flick_r, 0, 14*flick_r)
    look = curve(t, [(0, 0), (.10, 0), (.18, 1), (.40, 1), (.48, 0), (1, 0)])
    for e in ("EyeL", "EyeR"):
        turn[e] = (0, 16*look, 0)
    turn["Brush"] = (0, 22*sin(2*t*tau), 6*sin(2*t*tau))
    turn["Bell"] = (4*sin(t*tau + 1.2), 0, 3*sin(t*tau))
    turn["ForeR"] = (2.5*w, 0, 0)


def pose_windup(t, turn, shift):
    lower = curve(t, [(0, 0), (.30, .7), (.55, .62), (.85, 1), (1, 1)])
    paw = curve(t, [(0, 0), (.08, 0), (.20, 1), (.34, -.6), (.44, 0), (.56, 1), (.70, -.6), (.82, 0), (1, 0)])
    toss = sin(t*tau*2) * curve(t, [(0, 0), (.2, 1), (.8, 1), (1, .2)])
    shift["Barrel"] = (0, -.10*lower, .22*lower)
    turn["Barrel"] = (-6*lower, 0, -1.5*paw)
    turn["Skull"] = (-26*lower, 7*toss, -5*toss)
    turn["Jaw"] = (-10*lower, 0, 0)
    turn["ForeR"] = (30*max(paw, 0) - 18*max(-paw, 0), 0, 3*abs(paw))
    turn["ForeRShin"] = (-45*max(paw, 0), 0, 0)
    turn["ForeL"] = (6*lower, 0, -3*lower)
    for leg in LEGS[2:]:
        turn[leg] = (18*lower, 0, 0)
        turn[leg + "Shin"] = (-26*lower, 0, 0)
    turn["EarL"] = (40*lower, 0, -18*lower)
    turn["EarR"] = (40*lower, 0, 18*lower)
    for e in ("EyeL", "EyeR"):
        turn[e] = (-8*lower, 0, 0)
    turn["Brush"] = (55*lower, 10*sin(t*tau*3), 0)
    turn["Bell"] = (-10*paw, 0, 6*toss)


def pose_charge(t, turn, shift):
    wave = sin(t*tau)
    shift["Barrel"] = (0, .04 - .09*cos(t*tau), .05)
    turn["Barrel"] = (-4 + 6*wave, 0, 0)
    turn["Skull"] = (-28 - 4*wave, 0, 0)
    turn["Jaw"] = (-8 - 4*wave, 0, 0)
    for leg, phase in zip(LEGS, [0, .12, .50, .62]):
        stride = (t + phase)*tau
        fore = leg.startswith("Fore")
        turn[leg] = ((40 if fore else 42)*sin(stride), 0, 0)
        tuck = max(0, -cos(stride))
        turn[leg + "Shin"] = ((-55 if fore else 60)*tuck, 0, 0)
    turn["EarL"] = (55 + 8*wave, 0, -10)
    turn["EarR"] = (55 + 8*wave, 0, 10)
    turn["Brush"] = (70 + 12*wave, 0, 0)
    turn["Bell"] = (38 + 14*sin(t*tau*2), 0, 0)


def pose_crash(t, turn, shift):
    snap = curve(t, [(0, 0), (.22, 1), (.45, .8), (.8, .3), (1, .2)])
    stag = curve(t, [(0, 0), (.25, .15), (.62, 1), (1, .85)])
    # Thrown back off the stump, then staggering sideways; it ends close to
    # Stunned's first frame so the hand-over does not pop.
    shift["Barrel"] = (curve(t, [(0, 0), (.6, .12), (1, .05)]),
                       curve(t, [(0, -.05), (.22, .16), (.6, -.04), (1, -.08)]),
                       curve(t, [(0, .05), (.22, .46), (.6, .22), (1, .02)]))
    turn["Barrel"] = (curve(t, [(0, -4), (.22, 17), (.6, 2), (1, -4)]),
                      curve(t, [(0, 0), (.6, 11), (1, 6)]),
                      curve(t, [(0, 0), (.6, 10), (1, 3)]))
    turn["Skull"] = (curve(t, [(0, -28), (.20, 48), (.42, 36), (.75, -6), (1, -16)]),
                     curve(t, [(0, 0), (.30, 14), (.70, -12), (1, 8)]),
                     curve(t, [(0, 0), (.30, -14), (.72, 18), (1, 6)]))
    turn["Jaw"] = (curve(t, [(0, -8), (.20, -36), (.55, -28), (1, -20)]), 0, 0)
    cross = curve(t, [(0, 0), (.35, .3), (.8, 1), (1, 1)])
    turn["EyeL"] = (-12*cross, -32*cross, 0)
    turn["EyeR"] = (-4*cross, 32*cross, 0)
    shift["Tongue"] = (0, -.02*cross, -.16*cross)
    turn["Tongue"] = (-20*cross, 12*cross, 0)
    turn["EarL"] = (-50*snap + 20*stag, 0, -30*stag)
    turn["EarR"] = (-50*snap + 20*stag, 0, 30*stag)
    for leg in LEGS:
        fore = leg.startswith("Fore")
        s = -1 if leg.endswith("L") else 1
        turn[leg] = ((38 if fore else -26)*snap, 0, s*(16*stag))
        turn[leg + "Shin"] = ((-30 if fore else 34)*snap, 0, -s*6*stag)
    turn["Brush"] = (60*snap - 20*stag, 0, 0)
    turn["Bell"] = (curve(t, [(0, 38), (.22, -70), (.55, 30), (.85, -15), (1, -8)]), 0, 0)


def pose_stunned(t, turn, shift):
    w, c = sin(t*tau), cos(t*tau)
    # Dazed: the head lolls round like a pendulum (reads from above), legs
    # splayed and wobbling, jaw slack, tongue out, eyes crossed and swimming.
    shift["Barrel"] = (.08*w, -.10 + .02*c, 0)
    turn["Barrel"] = (-6 + 2*c, 6*c, 8*w)
    turn["Skull"] = (-20 + 5*c, 12*c, 24*w)
    turn["Jaw"] = (-24 + 5*w, 0, 5*w)
    shift["Tongue"] = (.04*w, -.05, -.38)
    turn["Tongue"] = (-38, 24 + 8*w, 14*w)
    w2, c2 = sin(2*t*tau), cos(2*t*tau)
    turn["EyeL"] = (-6 + 14*w2, -26 + 14*c2, 0)      # crossed, swimming round opposite ways
    turn["EyeR"] = (-6 + 14*w2, 26 - 14*c2, 0)
    turn["EarL"] = (10 + 8*w, 0, -50 - 10*c)
    turn["EarR"] = (10 - 8*w, 0, 50 + 10*c)
    for leg in LEGS:
        fore = leg.startswith("Fore")
        s = -1 if leg.endswith("L") else 1
        turn[leg] = ((6 if fore else -4) + 4*s*w, 0, s*((28 if fore else 20) + 5*s*w))
        turn[leg + "Shin"] = (-8 if fore else 8, 0, -s*12)
    turn["Brush"] = (-35, 10*w, 0)
    turn["Bell"] = (6*c, 0, 14*w)


def pose_defeated(t, turn, shift):
    fall = curve(t, [(0, 0), (.16, -.08), (.55, 1), (.68, .93), (.82, 1), (1, 1)])
    curl = curve(t, [(0, 0), (.38, .85), (.58, 1), (.86, .7), (1, .7)])
    shift["Barrel"] = (.55*fall, -.42*fall, 0)
    turn["Barrel"] = (3*fall, 0, -86*fall)
    turn["Skull"] = (-12*fall, 10*fall, -14*fall)
    turn["Jaw"] = (-26*curl, 0, 0)
    shift["Tongue"] = (0, -.02*curl, -.22*curl)
    turn["Tongue"] = (-30*curl, -20*curl, 0)
    for e in ("EyeL", "EyeR"):
        turn[e] = (50*fall, 0, 0)    # rolled up: out cold
    for i, leg in enumerate(LEGS):
        turn[leg] = ((26, -12, -30, 18)[i]*curl, 0, (-1 if i % 2 == 0 else 1)*10*curl)
        turn[leg + "Shin"] = ((-35, -20, 40, 30)[i]*curl, 0, 0)
    turn["EarL"] = (20*fall, 0, -40*fall)
    turn["EarR"] = (-10*fall, 0, 60*fall)
    turn["Brush"] = (-30*fall, 20*curl, 0)
    turn["Bell"] = (0, 0, 80*fall)


POSES = {"Idle": pose_idle, "Windup": pose_windup, "Charge": pose_charge, "Crash": pose_crash,
         "Stunned": pose_stunned, "Defeated": pose_defeated}


def pose(arm, clip, t):
    turn, shift = {}, {}
    POSES[clip](t, turn, shift)
    for bone in arm.pose.bones:
        angles = [radians(a) for a in turn.get(bone.name, (0, 0, 0))]
        bone.rotation_quaternion = (K.G2B @ K.euler_g(*angles) @ K.B2G).to_quaternion()
        bone.location = K.to_b(shift.get(bone.name, (0, 0, 0)))
        bone.keyframe_insert(data_path="rotation_quaternion")
        if bone.name in ("Barrel", "Tongue"):
            bone.keyframe_insert(data_path="location")


def animate(arm):
    ad = arm.animation_data_create()
    for name, duration in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        ad.action = action
        for frame in range(duration + 1):
            scene.frame_set(frame)
            pose(arm, name, frame / duration)
    ad.action = None
    for bone in arm.pose.bones:
        bone.matrix_basis.identity()
        bone.rotation_quaternion = (1, 0, 0, 0)
        bone.location = (0, 0, 0)
    scene.frame_set(0)


sculpt()
armature, hide = bind()
animate(armature)
print(f"Boar variant {VARIANT}: {K.tris(hide)} triangles, {len(hide.data.materials)} materials, "
      f"{len(armature.data.bones)} bones")
DESTINATION.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.export_scene.gltf(filepath=str(DESTINATION), export_format="GLB",
    export_animations=True, export_animation_mode="ACTIONS", export_frame_range=False,
    export_force_sampling=True, export_optimize_animation_size=True,
    export_yup=True, export_texcoords=False, export_tangents=False,
    export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
if SAVE_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"boar_{VARIANT}.blend"))
print("Boar exported:", DESTINATION)
