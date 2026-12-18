"""Lady Lung, the Pearl Dragon (Boss Rush rung 3, docs/boss-pearl-dragon.md):

    blender -b --python art/blender/bosses/dragon.py                           # recommended -> assets/bosses/dragon.glb
    blender -b --python art/blender/bosses/dragon.py -- --variant jade --out /tmp/d.glb --blend

--blend also saves the source as art/blender/bosses/dragon_<variant>.blend.
Review renders: dragon_review.py, then dragon_sheets.py + ../review_sheet.py.

Space: the game's metres, Y up, front -Z (tiger_kit), built at game size (scale 1.0).

The contract with the game:
    Dragon                       root (at rest the whole dragon lies straight along +Z behind the head)
      head                       armature: the head, jaw, lids, brows, mane, beard, whiskers.
                                 Origin = the neck joint, on the spine line at the TOP of the back;
                                 local -Z = the snout. Clips key only its bones.
        head_skin                the head mesh (skinned)
        whisker_l, whisker_r     the whiskers, separate skinned meshes: hide one when it breaks
        head_top, mouth_tip      empties (effects above the head; the mouth, its -Z out of the mouth)
      seg_00 .. seg_15           the body, one rigid mesh node per segment, SEG_LEN apart. Origin = the
                                 middle of the segment on the spine line at the top of the back (the
                                 walkable back is the plane y = 0 of the node, BACK_HALF[i] wide each
                                 side); local -Z toward the head. The client lays them along its path:
                                 seg_i's origin at arc length NECK + (i + 0.5) * SEG_LEN behind the
                                 head's origin. Each overlaps the next (a gold collar over a tucked
                                 front) so bends up to about 18 degrees per segment show no gaps.
        fore_legs   (on seg_02)  armature: bones fl_0..2, fr_0..2 (shoulder, elbow, wrist)
          claw_pearl             empty in the right fore claw: the Pearl's centre (PEARL_R 0.65)
        hind_legs   (on seg_10)  armature: bones hl_0..2, hr_0..2
      (seg_15 carries the flame tail.)
    Clips (24 fps), keyed on the head and leg bones only (the body follows the path):
    Idle, Laugh, DiveWindup, Dive, Crash, Stunned, Liftoff, Sulk, Bolt, Rage, Defeated, Intro.

Colours: every mesh has one white material, "paint" (the head a second, "paint_gloss", for its
eyes, teeth, horns and gold), and carries its colours, pattern and baked occlusion in the vertex
colour (dragon_kit.paint), which Godot's glTF import multiplies into the albedo. That is one draw
call per segment: 22 for the whole dragon. The variants differ only in those colours.
"""
import os
import sys
from math import cos, radians, sin, tau, pi, sqrt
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
from dragon_kit import Mesh, Parts, ell, flat, sweep, cap_bm, closed_tube, curve

RECOMMENDED = "jade"
NSEG = 16
SEG_LEN = 1.0
NECK = 0.0                 # seg_00's front end is at the head's origin
PEARL_R = 0.65             # = Rules.GONG_BALL_RADIUS: the Pearl is struck like the golf ball
SIDES = 24
BACK_LIFT = 0.06           # the back's top sits this far above the node origin (clears a cloud floor at y = 0)

BASE = {"eye": "fff6e6", "ink": "1d171d", "tooth": "fbf6ea", "mouth": "5a1a24", "tongue": "d8606a",
        "blush": "f29aa3", "horn": "f1e2b8"}
VARIANTS = {
    # Jade and gold, the spec's dragon (chosen in round 2; option B "imperial" was dropped): a jade
    # body, a red-orange flame mane and trim. Round 4 (the pale gold back read as a washed-out
    # plank when she lies as a bridge): a back of jade scales with deep jade rims ("scale",
    # "scale_rim"), an amber gold ridge down the spine ("ridge") and dark jade curbs at its edges.
    # "back" stays the pale gold of the head's forehead blaze.
    "jade": {"jade": "3e9a6b", "back": "f7de8e", "gold": "d39a3a",
             "scale": "4fae78", "scale_rim": "154a33", "ridge": "eaa21c",
             "belly": "f2dfaa", "flame": "e2542f", "flame_tip": "f7a93a",
             "whisker": "f3d273", "iris": "e9a92c"},
}
GLOSS = ("eye", "iris", "tooth", "horn", "gold")     # the head's shiny bits: its second surface
SHINY = {"eye": .25, "iris": .3, "tooth": .35, "gold": .4, "horn": .5, "back": .7, "whisker": .45,
         "scale": .5, "ridge": .35, "scale_rim": .8}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    variant, out, blend = os.environ.get("DRAGON_VARIANT", RECOMMENDED), None, False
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
        raise SystemExit(f"unknown dragon variant {variant!r}; one of {sorted(VARIANTS)}")
    if out is None:
        out = (ROOT / "assets" / "bosses" / "dragon.glb") if variant == RECOMMENDED \
            else (ROOT / "build" / "bosses" / f"dragon_{variant}.glb")
    return variant, Path(out), blend


VARIANT, DESTINATION, SAVE_BLEND = parse_args()
PALETTE = {**BASE, **VARIANTS[VARIANT]}

K.reset()
K.clear_mats()
scene = bpy.context.scene
scene.render.fps = 24
D.MATERIALS.update({k: K.mat(k, v, SHINY.get(k, 0.75)) for k, v in PALETTE.items()})


# --- The body: segments ------------------------------------------------------------------

def half_width(u):
    """The body's half-width along it, u = 0 at the neck to 1 at the end of seg_15."""
    return curve(u, [(0, .92), (.1, 1.08), (.25, 1.1), (.55, .96), (.8, .74), (1, .46)])


def depth(u):
    return 1.02 * half_width(u)


BACK_HALF = [round(0.78 * half_width((i + .5) / NSEG), 2) for i in range(NSEG)]


def section(w, d, a):
    """The body's cross-section at angle a: a flat back (y = 0 on top), a rounder belly."""
    c, s = cos(a), sin(a)
    x = w * (1 if c >= 0 else -1) * abs(c) ** (0.5 if s >= 0 else 0.8)
    if s >= 0:
        y = -d/2 + d/2 * abs(s) ** 0.5
    else:
        y = -d/2 - d/2 * abs(s) ** 0.85
    return Vector((x, y, 0))


# Rings along a segment: (z offset from its middle in SEG_LEN units or metres, scale, kind).
L2 = SEG_LEN / 2
RINGS = [(-L2 - 0.45, .84, "tuck"), (-L2 - 0.12, .93, "tuck"), (-L2 + 0.12, 1.0, "body"), (-L2 + 0.31, 1.0, "body"),
         (-0.06, 1.0, "body"), (0.13, 1.0, "body"), (L2 - 0.13, 1.0, "body"), (L2 - 0.04, 1.05, "collar"),
         (L2 + 0.14, 1.07, "collar"), (L2 + 0.24, 1.0, "lip"), (L2 + 0.26, .82, "lip")]


def segment_mesh(i):
    """seg_i in its own frame: origin on the back's top at the segment's middle, -Z toward the head."""
    m = Mesh()
    bm = m.bm
    u0 = i / NSEG
    rings = []
    for z, sc, kind in RINGS:
        u = max(0.0, min(1.0, u0 + (z + L2) / (NSEG * SEG_LEN)))
        w, d = half_width(u), depth(u)
        centre = Vector((0, -d/2, z))
        ring = []
        for j in range(SIDES):
            p = section(w, d, tau * j / SIDES + pi/2)
            ring.append(bm.verts.new(centre + (p - Vector((0, -d/2, 0))) * sc))
        rings.append(ring)
    tone = {}
    for r in range(len(rings) - 1):
        kind = RINGS[r][2] if RINGS[r][2] == RINGS[r + 1][2] else ("collar" if "collar" in (RINGS[r][2], RINGS[r+1][2]) else RINGS[r + 1][2])
        if RINGS[r][2] == "body" and RINGS[r + 1][2] == "collar":
            kind = "body"
        for j in range(SIDES):
            k = (j + 1) % SIDES
            f = bm.faces.new((rings[r][j], rings[r][k], rings[r + 1][k], rings[r + 1][j]))
            a = tau * (j + .5) / SIDES + pi/2          # j = 0 is the top of the back
            s, c = sin(a), cos(a)
            if s > 0.62:
                col = "scale_rim"           # deep jade between the scales
            elif s < -0.55:
                col = "belly"
            else:
                col = "jade"
            f.material_index = m.idx(col)
    # The pattern is a tone in the vertex colour (multiplied with the AO), not more materials:
    # soft belly plates and a faint diamond of darker scales on the flanks.
    for r, ring in enumerate(rings):
        for j, v in enumerate(ring):
            a = tau * j / SIDES + pi/2
            s_ = sin(a)
            if RINGS[r][2] == "lip":
                t = 0.8                     # a soft shadow where one segment tucks under the next
            elif s_ > 0.6:
                t = 1.0                     # the back: no bands; its scales are modelled (back_scales)
            elif s_ < -0.6:
                t = 1.0 if r % 2 == 0 else 0.92
            else:
                t = 1.0 if (j + r) % 2 == 0 else 0.88
            tone[v] = t
    # Caps on both ends (the front cap is hidden inside the segment ahead).
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        f = bm.faces.new(list(reversed(ring)) if flip else ring)
        f.material_index = m.idx("jade")
    # Flame fins along both edges of the back: one broad lick per side, lying back along the
    # body and overlapping the next segment's, so the edge reads as a flame trim (a rail), not
    # as rows of legs. Wide across (the top-down camera sees their flat), tips lifted.
    w = half_width(u0 + 0.5 / NSEG)
    fin = 0.75 + 0.25 * min(1.0, w / 0.9)
    for s in (-1, 1):
        pts = [(s*0.80*w, -0.20, -0.42, 0.15*fin), (s*0.97*w, 0.00, -0.18, 0.23*fin), (s*1.10*w, 0.13, 0.22, 0.19*fin),
               (s*1.17*w, 0.24, 0.62, 0.10*fin), (s*1.19*w, 0.33, 0.92, 0.02)]
        sweep(m, pts, "flame", side=(s, 0, 0), sides=8, steps=3, flatten=0.5)
        tip = [(s*1.11*w, 0.165, 0.26, 0.12*fin), (s*1.18*w, 0.27, 0.64, 0.08*fin), (s*1.20*w, 0.36, 0.98, 0.012)]
        sweep(m, tip, "flame_tip", side=(s, 0, 0), sides=8, steps=2, flatten=0.5)
    back_scales(m, u0)
    ridge(m, u0, i)
    curbs(m, u0)
    if i == NSEG - 1:
        tail(m, w)
    bmesh.ops.translate(bm, verts=list(bm.verts), vec=(0, BACK_LIFT, 0))
    bm.verts.index_update()
    m.tone = {v.index: t for v, t in tone.items()}
    return m


def _surf(x, w, d):
    """The back's top at x across (the section's upper half): (point y, normal) in the node frame."""
    def y_at(xx):
        c = min(1.0, (abs(xx) / w) ** 2)
        return -d/2 + d/2 * sqrt(max(0.0, 1 - c*c)) ** 0.5
    e = 0.01
    dy = (y_at(x + e) - y_at(x - e)) / (2*e)
    return y_at(x), Vector((-dy, 1, 0)).normalized()


def back_scales(m, u0):
    """Soft, round, overlapping scales over the walkable back: staggered rows of low domes, light
    jade with a deep jade rim (round 4; pale gold in rounds 2-3), each rounded edge lying toward the tail over the next row (like a
    carp's). They replace the round-1 plank bands; the flame trim along both edges stays the rail."""
    w = half_width(u0 + 0.5 / NSEG)
    d = depth(u0 + 0.5 / NSEG)
    bh = 0.8 * w
    ax, az = 0.33 * bh, 0.2
    for row, z in enumerate((-0.375, -0.125, 0.125, 0.375)):
        xs = (-0.62, 0.0, 0.62) if row % 2 == 0 else (-0.31, 0.31)
        for fx in xs:
            cx = fx * bh
            n_seg, fr = 14, (0.0, 0.5, 0.82, 1.0)
            hts = (0.05, 0.046, 0.032, -0.015)
            rows = []
            for k, f in enumerate(fr):
                ring = []
                for j in range(n_seg if k else 1):
                    phi = tau * j / n_seg
                    x = cx + ax * f * sin(phi)
                    zz = z + az * f * cos(phi)              # phi = 0 toward the tail (+Z)
                    y, nrm = _surf(max(-w*0.99, min(w*0.99, x)), w, d)
                    h = hts[k] + 0.018 * f * cos(phi)       # the tail-side edge lifts a little
                    ring.append(m.bm.verts.new(Vector((x, y, zz)) + nrm * h))
                rows.append(ring)
            top_i, rim_i = m.idx("scale"), m.idx("scale_rim")
            for j in range(n_seg):
                f = m.bm.faces.new((rows[0][0], rows[1][j], rows[1][(j + 1) % n_seg]))
                f.material_index = top_i
            for k in range(1, len(rows) - 1):
                for j in range(n_seg):
                    jj = (j + 1) % n_seg
                    f = m.bm.faces.new((rows[k][j], rows[k + 1][j], rows[k + 1][jj], rows[k][jj]))
                    f.material_index = rim_i if k == len(rows) - 2 else top_i


def ridge(m, u0, i):
    """The lit path down her spine: a low, wide, rounded rail of warm amber gold along x = 0, a few
    cm proud of the scales (Fighters stand on y = 0), on a wider band of deep jade that shows as a
    dark line down each side of it, so it reads as a lit stripe even under the client's pale bridge
    glow. It runs past both ends of the segment so it overlaps the next one's in a bend, with a stud
    at the segment's middle; on seg_00 it starts inside the neck."""
    w = half_width(u0 + 0.5 / NSEG)
    d = depth(u0 + 0.5 / NSEG)
    top, _ = _surf(0.0, w, d)
    r = 0.15 * (0.7 + 0.3 * min(1.0, w / 0.9))
    y = top + 0.02
    z0 = -L2 - (0.45 if i == 0 else 0.3)
    z1 = L2 + 0.26
    band = [(0, y - 0.05, z0, r * 0.9), (0, y - 0.025, z0 + 0.25, r * 1.6), (0, y - 0.025, 0.0, r * 1.65),
            (0, y - 0.025, z1 - 0.25, r * 1.6), (0, y - 0.05, z1, r * 0.9)]
    sweep(m, band, "scale_rim", side=(1, 0, 0), sides=12, steps=3, flatten=0.3)
    pts = [(0, y - 0.04, z0, r * 0.55), (0, y, z0 + 0.25, r), (0, y, 0.0, r * 1.05),
           (0, y, z1 - 0.25, r), (0, y - 0.04, z1, r * 0.55)]
    sweep(m, pts, "ridge", side=(1, 0, 0), sides=12, steps=3, flatten=0.4)
    m.add("ridge", lambda bm: ell(bm, (0, y + 0.015, 0.0), (r * 1.25, 0.075, r * 1.6), segs=14, rings=8))


def curbs(m, u0):
    """The back's edges: a low, dark jade curb along each side, just outside the walkable width
    (BACK_HALF) and inside the flame trim, so the edge of the path reads as an edge from above."""
    w = half_width(u0 + 0.5 / NSEG)
    d = depth(u0 + 0.5 / NSEG)
    for sg in (-1, 1):
        x = sg * 0.83 * w
        y, _ = _surf(abs(x), w, d)
        r = 0.075 * (0.75 + 0.25 * min(1.0, w / 0.9))
        pts = [(x, y - 0.03, -L2 - 0.18, r * 0.6), (x, y + 0.01, -L2 + 0.1, r), (x, y + 0.015, 0.0, r),
               (x, y + 0.01, L2 - 0.05, r), (x, y - 0.03, L2 + 0.2, r * 0.6)]
        sweep(m, pts, "scale_rim", side=(1, 0, 0), sides=10, steps=3, flatten=0.6)


def tail(m, w):
    """The flame tail out of seg_15's rear: a fan of tongues."""
    z0 = L2 + 0.1
    for k, (ang, lift, ln) in enumerate(((-38, .1, 1.5), (-18, .25, 1.9), (0, .35, 2.2), (18, .25, 1.9), (38, .1, 1.5))):
        a = radians(ang)
        d = Vector((sin(a), 0, cos(a)))
        base = Vector((0, -0.25, z0 - 0.2))
        wave = 0.18 * (1 if k % 2 else -1)
        pts = [(*base, 0.3), (*(base + d*ln*0.3 + Vector((0, lift*0.5, 0))), 0.26),
               (*(base + d*ln*0.62 + Vector((wave, lift, 0))), 0.17), (*(base + d*ln + Vector((-wave, lift*1.3, 0))), 0.03)]
        sweep(m, pts, "flame", side=(0, 1, 0), sides=8, steps=3, flatten=0.5)
        tip = [(*(base + d*ln*0.58 + Vector((wave*0.9, lift + 0.03, 0))), 0.14),
               (*(base + d*ln*0.8 + Vector((0, lift*1.15 + 0.03, 0))), 0.09),
               (*(base + d*ln*1.04 + Vector((-wave, lift*1.32 + 0.02, 0))), 0.01)]
        sweep(m, tip, "flame_tip", side=(0, 1, 0), sides=8, steps=2, flatten=0.5)


def build_segments(root):
    segs = []
    for i in range(NSEG):
        m = segment_mesh(i)
        ob = m.obj(f"seg_{i:02d}")
        K.bake_ao([ob], rays=8, dist=0.35, floor=0.78)
        col = ob.data.color_attributes["Col"]
        for vi, t in m.tone.items():
            r, g, b, a = col.data[vi].color
            col.data[vi].color = (r*t, g*t, b*t, a)
        D.paint(ob)
        ob.parent = root
        ob.location = K.to_b(Vector((0, 0, NECK + (i + .5) * SEG_LEN)))
        ob["back_half_width"] = BACK_HALF[i]
        segs.append(ob)
    return segs


# --- Legs ------------------------------------------------------------------------------

def hand(m, palm, a, side_hint, reach, wrap, talon_len, holds):
    """Fingers and gold talons cradling a ball of radius reach in front of the palm (along a)."""
    a = a.normalized()
    e1 = a.cross(Vector(side_hint)).normalized()
    e2 = a.cross(e1).normalized()
    centre = palm + a * reach
    m.add("jade", lambda bm: ell(bm, palm, (0.24, 0.24, 0.24), segs=12, rings=8))
    for k, phi in enumerate((0.0, 1.45, 3.14, 4.75)):
        rad = reach + 0.07
        def p(beta, r=rad):
            return centre + (-a*cos(beta) + (e1*cos(phi) + e2*sin(phi))*sin(beta)) * r
        b0, b1 = radians(16), radians(wrap[0])
        finger = [(*p(b0), 0.12), (*p((b0 + b1)/2), 0.11), (*p(b1), 0.095)]
        sweep(m, finger, "jade", sides=8, steps=2)
        b2 = radians(wrap[1])
        talon = [(*p(b1 - radians(4)), 0.1), (*p((b1 + b2)/2, rad + 0.02), 0.075), (*p(b2, rad - 0.04), 0.018)]
        sweep(m, talon, "horn", sides=8, steps=2)
    return centre


def leg(m, s, hip, knee, wrist, a, holds, scale=1.0):
    knee, wrist = Vector(knee), Vector(wrist)
    hip = Vector(hip)
    sweep(m, [(*hip, 0.34*scale), (*hip.lerp(knee, .5), 0.3*scale), (*knee, 0.24*scale)], "jade", sides=12, steps=2)
    sweep(m, [(*knee, 0.23*scale), (*knee.lerp(wrist, .5), 0.2*scale), (*wrist, 0.17*scale)], "jade", sides=12, steps=2)
    # a gold scale cuff at the wrist and a flame tuft off the elbow, streaming back
    m.add("gold", lambda bm: closed_tube(bm, _ring(wrist + (knee - wrist).normalized()*0.12, (knee - wrist), 0.2*scale), 0.05, 6))
    for k, (dx, dy) in enumerate(((0, 0), (0.1*s, 0.12))):
        b = knee + Vector((dx, dy, 0.05))
        pts = [(*b, 0.13*scale), (*(b + Vector((0.18*s, 0.05, 0.35))*scale), 0.1*scale),
               (*(b + Vector((0.2*s, 0.18, 0.75))*scale), 0.04*scale)]
        sweep(m, pts, "flame" if k == 0 else "flame_tip", side=(0, 1, 0), sides=6, steps=2, flatten=0.5)
    palm = wrist + Vector(a).normalized() * 0.16 * scale
    if holds:
        return hand(m, palm, Vector(a), (0, 1, 0), PEARL_R + 0.02, (60, 100), 0.4, True)
    return hand(m, palm, Vector(a), (0, 1, 0), 0.42*scale, (60, 100), 0.3, False)


def _ring(c, axis, r, n=14):
    d = Vector(axis).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    return [c + q @ Vector((r*cos(tau*j/n), r*sin(tau*j/n), 0)) for j in range(n)]


def build_legs(seg, prefix, i, fore):
    u = (i + .5) / NSEG
    w, d = half_width(u), depth(u)
    joints, parts = {}, Parts()
    centre = None
    for s, side in ((-1, "l"), (1, "r")):
        lift = Vector((0, BACK_LIFT, 0))
        hip = Vector((s*0.78*w, -0.62*d, 0)) + lift
        if fore:
            knee = Vector((s*(w + 0.45), -d - 0.35, -0.3)) + lift
            wrist = Vector((s*(w + 0.55), -d - 0.65, -1.0)) + lift
            a = Vector((-s*0.25, -0.2, -1))
        else:
            knee = Vector((s*(w + 0.4), -d - 0.2, 0.35)) + lift
            wrist = Vector((s*(w + 0.5), -d - 0.45, 1.0)) + lift
            a = Vector((s*0.1, -0.5, 1))
        names = [f"{prefix}{side}_{k}" for k in range(3)]
        joints[names[0]] = (tuple(hip), None)
        joints[names[1]] = (tuple(knee), names[0])
        joints[names[2]] = (tuple(wrist), names[1])
        mm = parts[side]
        c = leg(mm, s, hip, knee, wrist, a, holds=(fore and side == "r"), scale=1.0 if fore else 0.85)
        mm.weights = D.chain_weights([(names[0], hip), (names[1], knee), (names[2], wrist)], wrist + a*0.6, blend=0.6)
        if fore and side == "r":
            centre = (c, a.normalized())
    arm = D.make_armature("fore_legs" if fore else "hind_legs", joints)
    objs = []
    for side, mm in parts.items():
        ob = mm.obj(f"{prefix}_{side}_mesh")
        D.assign_local(ob, mm.weights)
        objs.append(ob)
    K.bake_ao(objs, rays=8, dist=0.3, floor=0.78)
    for ob in objs:
        D.paint(ob)
    skin = D.skin_to(arm, objs, "fore_legs_skin" if fore else "hind_legs_skin")
    arm.parent = seg
    arm.matrix_parent_inverse = Matrix()
    arm.matrix_basis = Matrix()
    bpy.context.view_layer.update()
    if centre is not None:
        e = bpy.data.objects.new("claw_pearl", None)
        scene.collection.objects.link(e)
        D.attach(e, arm, "fr_2", D.aim(centre[0], centre[1]))
    return arm


# --- The head ----------------------------------------------------------------------------

HEAD = {}          # bone -> (head, parent)
EYE_R = 0.33
HEAD_SCALE = 1.22
GROW = Matrix.Translation((0, BACK_LIFT, 0)) @ Matrix.Translation((0, -0.45, 0.3)) @ Matrix.Diagonal((HEAD_SCALE,) * 3 + (1,)) @ Matrix.Translation((0, 0.45, -0.3))


def head_shape(bm):
    ell(bm, (0, -0.44, 0.2), (0.86, 0.46, 0.75))            # the neck, into seg_00
    ell(bm, (0, -0.12, -0.75), (0.95, 0.66, 0.95))           # the cranium
    ell(bm, (0, 0.05, -1.25), (0.82, 0.62, 0.75))            # the forehead
    for s in (-1, 1):
        ell(bm, (s*0.7, -0.38, -1.25), (0.52, 0.5, 0.62))     # cheeks
        ell(bm, (s*0.47, 0.33, -1.55), (0.4, 0.26, 0.5), (8, 0, 0))   # brow ridges
    ell(bm, (0, -0.24, -2.05), (0.62, 0.44, 0.95))           # the snout
    ell(bm, (0, -0.02, -2.82), (0.74, 0.44, 0.44))           # the big upturned nose
    ell(bm, (0, -0.4, -2.95), (0.62, 0.22, 0.3))             # the upper lip, curling over the jaw


def build_head():
    HEAD["h_neck"] = ((0, -0.45, 0.35), None)
    HEAD["h_head"] = ((0, -0.3, -0.45), "h_neck")
    HEAD["h_jaw"] = ((0, -0.55, -0.75), "h_head")
    blob = K.blob("dragon_head", head_shape, voxel=0.045, smooth=14, faces=5600, material=D.MATERIALS["jade"])
    tree = K.bvh_of(blob)
    # The muzzle's underside and lip cream, a gold blaze up the forehead, the rest jade.
    def region(c):
        if c.z < -1.55 and c.y < -0.36:
            return 1
        if abs(c.x) < 0.22 + 0.1*max(0, -c.z - 1.6) and c.y > 0.05 and -2.55 < c.z < -0.2:
            return 2
        return 0
    K.paint(blob, region, [D.MATERIALS["jade"], D.MATERIALS["belly"], D.MATERIALS["back"]])
    parts = Parts()
    bone_of = {}

    # Eyes: big, high on the sides so the top camera sees them; long lashes (she knows it).
    eyes = {}
    for s, side in ((-1, "l"), (1, "r")):
        c = Vector((s*0.56, 0.26, -1.62))
        look = Vector((s*0.55, 0.5, -0.7)).normalized()
        eyes[side] = (c, look)
        m = parts["eye_" + side]
        bone_of["eye_" + side] = "h_head"
        m.add("eye", lambda bm, c=c: ell(bm, c, (EYE_R,)*3, segs=18, rings=12))
        fwd = (look + Vector((-s*0.12, -0.05, -0.12))).normalized()
        m.add("iris", lambda bm, c=c, fwd=fwd: cap_bm(bm, c, fwd, EYE_R*1.012, radians(42), 20, 4))
        m.add("ink", lambda bm, c=c, fwd=fwd: cap_bm(bm, c, fwd, EYE_R*1.022, radians(25), 16, 3))
        hl = (fwd + Vector((s*-0.2, 0.45, 0.05))).normalized()
        m.add("eye", lambda bm, c=c, hl=hl: flat(bm, c + hl*EYE_R*1.03, hl, (1, 0, 0), (0.06, 0.05, 0.015), 8, 4))
        # The upper lid on its own bone: a jade hood down to the top of the iris; lashes on its rim.
        HEAD["h_lid_" + side] = (tuple(c), "h_head")
        lid = parts["lid_" + side]
        bone_of["lid_" + side] = "h_lid_" + side
        axis = (Vector((0, 1, 0))*0.8 + look*0.45 + Vector((0, 0, 0.25))).normalized()
        lid.add("jade", lambda bm, c=c, axis=axis: cap_bm(bm, c, axis, EYE_R*1.08, radians(62), 22, 6))
        rim = D.closed_tube
        edge = _lid_edge(c, axis, EYE_R*1.085, radians(62))
        lid.add("ink", lambda bm, edge=edge: rim(bm, edge, 0.03, 6))
        # three sweeping lashes off the outer end of the rim
        outer = sorted(edge, key=lambda p: -s*p.x + 0.4*p.z)[:1][0]
        for k in range(3):
            q = edge[(edge.index(outer) + (k - 1) * 2) % len(edge)]
            out = (q - c).normalized()
            tip = q + out*0.2 + Vector((s*0.12, 0.16 + 0.05*k, 0.08*k))
            lid.add("ink", lambda bm, q=q, tip=tip, out=out: K.tube(bm, q, tip, 0.035, 0.008, 6))
        # Brows: flame tufts sweeping up and back off the brow ridge.
        HEAD["h_brow_" + side] = ((s*0.5, 0.55, -1.5), "h_head")
        bone_of["brow_" + side] = "h_brow_" + side
        b = Vector((s*0.36, 0.5, -1.72))
        for k, (o, ln, r) in enumerate(((0.0, 1.0, 0.13), (0.22, 0.8, 0.1))):
            p0 = b + Vector((s*o, -0.04*k, 0.18*k))
            pts = [(*p0, r), (*(p0 + Vector((s*0.3, 0.22, 0.35))*ln), r*0.85),
                   (*(p0 + Vector((s*0.5, 0.5, 0.85))*ln), r*0.45), (*(p0 + Vector((s*0.55, 0.62, 1.15))*ln), 0.015)]
            sweep(parts["brow_" + side], pts, "flame" if k == 0 else "flame_tip", side=(0, 1, 0), sides=7, steps=2, flatten=0.5)
        # A blush on the cheek.
        p, n = K.surface(tree, (s*0.75, -0.2, -1.3), (s*1, 0.2, -0.3))
        parts["face"].add("blush", lambda bm, p=p, n=n: flat(bm, p + n*0.012, n, (0, 1, 0), (0.13, 0.2, 0.02), 12, 4))
        bone_of["face"] = "h_head"
        # Nostrils: small dark slits on top of the nose (rings read as eyes from above).
        p, n = K.surface(tree, (s*0.3, 0.2, -2.9), (s*0.25, 1, -0.6))
        parts["face"].add("ink", lambda bm, p=p, n=n: flat(bm, p + n*0.005, n, (1, 0, 0.6*s), (0.11, 0.045, 0.03), 12, 4))
        # The smile: a dark line from under the cheek, curling up at the corner.
        smile = []
        for k in range(7):
            t = k / 6
            q, nn = K.surface(tree, (s*(0.3 + 0.32*t), -0.55 + 0.17*t*t, -2.4 + 1.15*t), (s*1, -0.6 + 0.6*t, -0.3))
            smile.append((*(q + nn*0.03), 0.035 + 0.02*sin(t*pi)))
        sweep(parts["face"], smile, "ink", sides=6, steps=2)
        # Fangs over the lip, a pair of little tusks on the jaw.
        f0 = Vector((s*0.34, -0.5, -3.02))
        parts["face"].add("tooth", lambda bm, f0=f0: K.tube(bm, f0, f0 + Vector((s*0.02, -0.3, -0.04)), 0.07, 0.012, 8))
    # Horns: ivory-gold antlers swept back, a tine each.
    for s, side in ((-1, "l"), (1, "r")):
        bone_of["horn_" + side] = "h_head"
        h = parts["horn_" + side]
        main = [(s*0.42, 0.4, -0.95, 0.19), (s*0.58, 0.95, -0.45, 0.16), (s*0.76, 1.3, 0.25, 0.12),
                (s*0.9, 1.42, 0.95, 0.075), (s*1.02, 1.62, 1.45, 0.02)]
        sweep(h, main, "horn", sides=10, steps=3)
        tine = [(s*0.62, 1.05, -0.3, 0.1), (s*0.6, 1.5, -0.25, 0.07), (s*0.52, 1.8, -0.05, 0.015)]
        sweep(h, tine, "horn", sides=8, steps=2)
        for k in range(3):     # gold rings at the base
            t = 0.08 + 0.07*k
            c = Vector(main[0][:3]).lerp(Vector(main[1][:3]), t)
            ax = Vector(main[1][:3]) - Vector(main[0][:3])
            h.add("gold", lambda bm, c=c, ax=ax, k=k: closed_tube(bm, _ring(c, ax, 0.19 - 0.01*k, 14), 0.035, 6))
    # Mane: flame tongues off the back and sides of the head, streaming back over the neck.
    for k in range(13):
        u = (k - 6) / 6.0              # -1 left .. 1 right, over the top
        ang = u * radians(105)
        bone = "h_mane_c" if abs(u) < 0.35 else ("h_mane_l" if u < 0 else "h_mane_r")
        bone_of[f"mane_{k}"] = bone
        rdir = Vector((sin(ang), cos(ang)*0.9 + 0.1, 0)).normalized()
        base, n = K.surface(tree, (0, -0.15, -0.4 + 0.15*abs(u)), rdir)
        base = base - n*0.15
        ln = 1.7 - 0.45*abs(u) + 0.15*(k % 2)
        out = rdir*0.6
        wave = 0.15 * (1 if k % 2 else -1)
        back = Vector((0, 0, 1))
        pts = [(*base, 0.34), (*(base + out*0.45 + back*ln*0.3), 0.3),
               (*(base + out*0.75 + back*ln*0.62 + Vector((wave, 0, 0))), 0.17), (*(base + out*0.85 + back*ln + Vector((-wave, 0.15, 0))), 0.02)]
        sweep(parts[f"mane_{k}"], pts, "flame", side=rdir, sides=8, steps=3, flatten=0.5)
        tip = [(*(base + out*0.72 + back*ln*0.58 + Vector((wave*.9, 0.04, 0))), 0.14),
               (*(base + out*0.8 + back*ln*0.8 + Vector((0, 0.1, 0))), 0.1), (*(base + out*0.88 + back*ln*1.04 + Vector((-wave, 0.17, 0))), 0.01)]
        sweep(parts[f"mane_{k}"], tip, "flame_tip", side=rdir, sides=8, steps=2, flatten=0.5)
    HEAD["h_mane_l"] = ((-0.7, 0.1, -0.3), "h_head")
    HEAD["h_mane_c"] = ((0, 0.6, -0.3), "h_head")
    HEAD["h_mane_r"] = ((0.7, 0.1, -0.3), "h_head")
    # The jaw: a cream-chinned lower jaw, the mouth and tongue inside, a little flame beard.
    jaw = parts["jaw"]
    bone_of["jaw"] = "h_jaw"
    jaw.add("jade", lambda bm: ell(bm, (0, -0.86, -1.85), (0.6, 0.24, 1.02)))
    jaw.add("belly", lambda bm: ell(bm, (0, -0.94, -1.95), (0.54, 0.2, 0.92)))
    jaw.add("mouth", lambda bm: ell(bm, (0, -0.665, -1.85), (0.5, 0.07, 0.9)))
    jaw.add("tongue", lambda bm: ell(bm, (0, -0.61, -1.8), (0.28, 0.06, 0.6)))
    # the roof of the mouth (on the head): a dark cavity when the jaw drops
    parts["face"].add("mouth", lambda bm: ell(bm, (0, -0.5, -1.95), (0.52, 0.12, 0.95)))
    for s in (-1, 1):
        t0 = Vector((s*0.36, -0.64, -2.5))
        jaw.add("tooth", lambda bm, t0=t0: K.tube(bm, t0, t0 + Vector((0, 0.2, -0.02)), 0.06, 0.012, 8))
    HEAD["h_beard"] = ((0, -1.0, -2.1), "h_jaw")
    for k, dx in enumerate((-0.22, 0.0, 0.22)):
        b = Vector((dx, -0.95, -2.3 + abs(dx)*0.5))
        pts = [(*b, 0.13), (*(b + Vector((dx*0.4, -0.35, 0.25))), 0.11), (*(b + Vector((dx*0.6, -0.55, 0.65))), 0.06),
               (*(b + Vector((dx*0.5, -0.6, 1.0))), 0.012)]
        sweep(parts["beard"], pts, "flame" if k != 1 else "flame_tip", side=(1, 0, 0), sides=7, steps=2, flatten=0.5)
    bone_of["beard"] = "h_beard"
    # Rows of small teeth along the gums, so a wide-open mouth reads as a mouth.
    for s in (-1, 1):
        for z, hgt in ((-2.15, 0.13), (-1.85, 0.11), (-1.55, 0.09)):
            hw = mouth_hw(z) - 0.03
            b = Vector((s*hw, -0.6, z))
            jaw.add("tooth", lambda bm, b=b, hgt=hgt: K.tube(bm, b, b + Vector((0, hgt, 0)), 0.05, 0.01, 6))
            t = Vector((s*hw, -0.5, z - 0.12))
            parts["face"].add("tooth", lambda bm, t=t, hgt=hgt: K.tube(bm, t, t - Vector((0, hgt*0.8, 0)), 0.045, 0.01, 6))

    # Assemble: the blob and every part, each on its bone (the blob blends neck to head).
    def blob_w(p):
        u = max(0.0, min(1.0, (p.z + 0.1) / 0.6))
        if u <= 0:
            return {"h_head": 1.0}
        if u >= 1:
            return {"h_neck": 1.0}
        return {"h_head": 1 - u, "h_neck": u}
    D.assign_local(blob, blob_w)
    objs = [blob]
    for name, mesh in parts.items():
        ob = mesh.obj(f"head_{name}")
        bone = bone_of[name]
        D.assign_local(ob, lambda p, b=bone: {b: 1.0})
        objs.append(ob)
    objs.append(mouth_sack())
    whiskers = []
    for s, side in ((-1, "l"), (1, "r")):
        path = [(s*0.62, -0.28, -2.78, 0.085), (s*1.1, -0.22, -2.68, 0.08), (s*1.7, -0.05, -2.15, 0.07),
                (s*2.1, -0.22, -1.2, 0.06), (s*2.3, -0.02, -0.15, 0.048), (s*2.62, -0.2, 0.85, 0.035),
                (s*2.8, 0.0, 1.85, 0.014)]
        names = [f"w{side}_{k}" for k in range(5)]
        for k, idx in enumerate((0, 2, 3, 4, 5)):
            HEAD[names[k]] = (path[idx][:3], names[k - 1] if k else "h_head")
        m = Mesh()
        sweep(m, path, "whisker", sides=8, steps=4)
        whiskers.append((side, m, names, path))
    wobjs = []
    for side, m, names, path in whiskers:
        ob = m.obj(f"whisker_{side}")
        D.assign_local(ob, D.chain_weights([(n, HEAD[n][0]) for n in names], path[-1][:3]))
        wobjs.append(ob)
    # Sculpted at 1/HEAD_SCALE; grown about the neck so it meets seg_00.
    for ob in objs + wobjs:
        ob.data.transform(K.G2B @ GROW @ K.B2G)
    for bone, (h, parent) in list(HEAD.items()):
        HEAD[bone] = (tuple(GROW @ Vector(h)), parent)
    arm = D.make_armature("head", HEAD)
    K.bake_ao(objs + wobjs, rays=12, dist=0.4, floor=0.74)
    for ob in objs + wobjs:
        D.paint(ob, gloss=GLOSS)
    skin = D.skin_to(arm, objs, "head_skin")
    for ob in wobjs:
        name = ob.name
        D.skin_to(arm, [ob], name)
    for name, pos, d in (("head_top", (0, 2.2, -1.0), (0, 0, -1)), ("mouth_tip", (0, -0.62, -3.05), (0, -0.15, -1))):
        e = bpy.data.objects.new(name, None)
        scene.collection.objects.link(e)
        D.attach(e, arm, "h_head", D.aim(GROW @ Vector(pos), Vector(d)))
    return arm, skin


def mouth_hw(z):
    return curve(-z, [(0.95, 0.3), (1.5, 0.46), (2.2, 0.44), (2.6, 0.3)])


def mouth_sack():
    """The inside of the mouth: a dark, double-sided sleeve from the throat to the lips, its roof on
    h_head and its floor on h_jaw, its sides blending between the two. Closed it lies flat between
    the roof and the jaw; as the jaw drops it stretches into the cheeks and throat, so a wide-open
    mouth (Laugh, Rage, Bolt) shows a deep mouth, not a gap."""
    m = Mesh()
    TOP, BOT = -0.5, -0.62
    prof = []
    for k in range(7):                       # the roof, right to left
        ph = pi * k / 6
        prof.append((cos(ph), TOP + 0.04*sin(ph)))
    for yy in (-0.54, -0.58):                # the left wall
        prof.append((-1.0, yy))
    for k in range(7):                       # the floor, left to right
        ph = pi + pi * k / 6
        prof.append((cos(ph), BOT + 0.02*sin(ph)))
    for yy in (-0.58, -0.54):                # the right wall
        prof.append((1.0, yy))
    zs = [-0.95 - 1.6 * t / 9 for t in range(10)]
    def build(bm):
        rings = [[bm.verts.new((mouth_hw(z) * x, y, z)) for x, y in prof] for z in zs]
        n = len(prof)
        walls = {6, 7, 8, 15, 16, 17}         # faces of the two side walls (between roof and floor)
        def keep(a, j):                       # cheeks only at the back: open sides toward the lips
            return j not in walls or a[0].co.z > -1.55
        for a, b in zip(rings, rings[1:]):
            for j in range(n):
                if keep(a, j):
                    bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
        bm.faces.new(rings[0])
        # the inner side: the same faces, wound the other way and set a hair inward
        inner = [[bm.verts.new(v.co.lerp(Vector((0, (TOP + BOT)/2, v.co.z)), 0.02)) for v in r] for r in rings]
        for a, b in zip(inner, inner[1:]):
            for j in range(n):
                if keep(a, j):
                    bm.faces.new((a[j], b[j], b[(j + 1) % n], a[(j + 1) % n]))
        bm.faces.new(list(reversed(inner[0])))
    m.add("mouth", build)
    ob = m.obj("head_mouth_sack")
    def w(p):
        u = max(0.0, min(1.0, (TOP - 0.01 - p.y) / (TOP - BOT - 0.02)))
        return {"h_head": 1 - u, "h_jaw": u} if 0 < u < 1 else ({"h_head": 1.0} if u <= 0 else {"h_jaw": 1.0})
    D.assign_local(ob, w)
    return ob


def _lid_edge(c, axis, R, angle, n=24):
    d = Vector(axis).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    return [c + q @ Vector((R*sin(angle)*cos(tau*j/n), R*sin(angle)*sin(tau*j/n), R*cos(angle))) for j in range(n)]


# --- Animation ---------------------------------------------------------------------------

CLIPS = {"Idle": 48, "Laugh": 36, "DiveWindup": 24, "Dive": 16, "Crash": 24, "Stunned": 48,
         "Liftoff": 24, "Sulk": 48, "Bolt": 20, "Rage": 36, "Defeated": 48, "Intro": 72}


def whiskers(turn, t, amp, droop=0.0, speed=1, back=0.0):
    """droop: degrees each joint sags (a positive pitch turns the trailing end down)."""
    for side, s in (("l", -1), ("r", 1)):
        for k in range(5):
            ph = t*tau*speed - k*0.9
            turn[f"w{side}_{k}"] = (amp*sin(ph) + 0.6*droop*(1 if k else 0.5), -s*(amp*0.7*cos(ph*1.1) + back), 0)


def mane(turn, size, t, amp, lift=0.0, sc=1.0, speed=2):
    for k, b in enumerate(("h_mane_l", "h_mane_c", "h_mane_r")):
        s = (-1, 0, 1)[k]
        turn[b] = (-lift + amp*sin(t*tau*speed + k*1.3), 0, s*(lift*0.6 + amp*0.5*sin(t*tau*speed + k)))
        if sc != 1.0:
            size[b] = (sc, sc, sc)


def lids(turn, a):
    turn["h_lid_l"] = (a, 0, 0)
    turn["h_lid_r"] = (a, 0, 0)


def legs(turn, prefix, l, r):
    """l, r: (shoulder (x, y, z), elbow pitch, wrist pitch) per side."""
    for side, v in (("l", l), ("r", r)):
        s = -1 if side == "l" else 1
        sh, el, wr = v
        turn[f"{prefix}{side}_0"] = (sh[0], s*sh[1], s*sh[2])
        turn[f"{prefix}{side}_1"] = (el, 0, 0)
        turn[f"{prefix}{side}_2"] = (wr, 0, 0)


def pose(clip, t, turn, shift, size):
    w = sin(t*tau)
    if clip == "Idle":
        # Flying, pleased with herself: a lazy bob, a tilt to show her good side, a slow blink.
        turn["h_neck"] = (4*w, 0, 0)
        turn["h_head"] = (-3*sin(t*tau + .7), 6*sin(t*tau + .3), 7*sin(t*tau))
        turn["h_jaw"] = (-3 - 2*w, 0, 0)
        blink = curve(t, [(0, 0), (.8, 0), (.85, 1), (.9, 0), (1, 0)])
        lids(turn, -8 - 55*blink)
        whiskers(turn, t, 9)
        mane(turn, size, t, 7)
        paddle = sin(t*tau*2)
        legs(turn, "f", ((20*paddle, 0, 0), -15 - 15*paddle, 10), ((8, 0, 0), -10, 0))
        legs(turn, "h", ((-15 + 12*sin(t*tau*2 + 1), 0, 0), 10, 10), ((-15 + 12*sin(t*tau*2 + 2.5), 0, 0), 10, 10))
    elif clip == "Laugh":
        # Head thrown back, jaw open, shoulders shaking; the free claw waves "oh, stop".
        ha = curve(t, [(0, 0), (.15, 1), (.8, 1), (1, 0)])
        bounce = sin(t*tau*5) * ha
        turn["h_neck"] = (22*ha + 4*bounce, 0, 0)
        turn["h_head"] = (14*ha + 6*bounce, 0, 10*sin(t*tau*1.5)*ha)
        turn["h_jaw"] = (-32*ha - 5*bounce, 0, 0)
        lids(turn, -38*ha)
        turn["h_brow_l"] = (10*ha, 0, 0)
        turn["h_brow_r"] = (10*ha, 0, 0)
        whiskers(turn, t, 14*ha + 4, speed=3)
        mane(turn, size, t, 10*ha, lift=8*ha, speed=4)
        wave = sin(t*tau*4)
        legs(turn, "f", ((60*ha, 25*wave*ha, 0), -60*ha, 30*wave*ha), ((10*ha, 0, 0), -10, 0))
        legs(turn, "h", ((-10, 0, 10*bounce), 10, 10), ((-10, 0, 10*bounce), 10, 10))
    elif clip == "DiveWindup":
        # Coils back and up, eyes on the Pearl, a cat's wiggle before the pounce.
        a = curve(t, [(0, 0), (.6, 1), (1, 1)])
        wig = sin(t*tau*4) * curve(t, [(0, 0), (.5, 0), (.7, 1), (1, 1)])
        turn["h_neck"] = (24*a, 0, 0)
        turn["h_head"] = (-16*a, 4*wig, 5*wig)
        turn["h_jaw"] = (-2, 0, 0)
        lids(turn, -26*a)
        turn["h_brow_l"] = (-14*a, 0, 0)
        turn["h_brow_r"] = (-14*a, 0, 0)
        whiskers(turn, t, 6, back=12*a, speed=2)
        mane(turn, size, t, 4, lift=-18*a, speed=3)
        legs(turn, "f", ((-40*a, 0, 0), -50*a, 30*a), ((-40*a, 0, 0), -50*a, 30*a))
        legs(turn, "h", ((-30*a, 0, 0), 30*a, 0), ((-30*a, 0, 0), 30*a, 0))
    elif clip == "Dive":
        # Straight down the lane: nose first, jaw open in glee, whiskers and mane streaming.
        a = curve(t, [(0, .3), (.3, 1), (1, 1)])
        turn["h_neck"] = (-14*a, 0, 0)
        turn["h_head"] = (-10*a, 0, 0)
        turn["h_jaw"] = (-20*a, 0, 0)
        lids(turn, 6*a)
        whiskers(turn, t, 4, back=28*a, speed=3)
        mane(turn, size, t, 3, lift=22*a, speed=5)
        legs(turn, "f", ((55*a, 0, 0), -10*a, -20*a), ((55*a, 0, 0), -10*a, -20*a))
        legs(turn, "h", ((-45*a, 0, 0), 20, 20), ((-45*a, 0, 0), 20, 20))
    elif clip == "Crash":
        # Face-first into the cloud: a squash, the jaw flaps, the eyes pop then go dizzy.
        hit = curve(t, [(0, 0), (.08, 1), (.3, .2), (.5, 0), (1, 0)])
        size["h_head"] = (1 + .14*hit, 1 - .2*hit, 1 + .08*hit)
        turn["h_neck"] = (-10*hit - 8*curve(t, [(0, 0), (.4, 1), (1, 1)]), 0, 0)
        flap = sin(t*tau*3) * curve(t, [(0, 0), (.1, 1), (.7, 0)])
        turn["h_jaw"] = (-12*abs(flap) - 5, 0, 0)
        turn["h_head"] = (0, 6*flap, 14*sin(t*tau*1.5)*curve(t, [(0, 0), (.3, 1), (1, .6)]))
        pop = curve(t, [(0, 0), (.1, 1), (.4, 1), (.6, 0), (1, 0)])
        dizzy = curve(t, [(0, 0), (.5, 0), (.75, 1), (1, 1)])
        lids(turn, 14*pop - 40*dizzy)
        # ends as Stunned starts: the head propped up on its cheek, out of the cloud
        lift = curve(t, [(0, 0), (.35, 0), (.85, 1), (1, 1)])
        shift["h_neck"] = (0, 0.9*lift, 0)
        turn["h_head"] = (0, 6*flap*(1 - lift), 14*sin(t*tau*1.5)*curve(t, [(0, 0), (.3, 1), (1, .6)])*(1 - lift) + 48*lift)
        whiskers(turn, t, 18*(1 - t), droop=20*dizzy, speed=3)
        mane(turn, size, t, 14*(1 - t), lift=-10*hit, speed=4)
        legs(turn, "f", ((30*hit, 45*hit + 30*dizzy, 0), -20, -30*hit), ((30*hit, 45*hit + 30*dizzy, 0), -20, -30*hit))
        legs(turn, "h", ((0, 40*dizzy, 0), 0, 0), ((0, 40*dizzy, 0), 0, 0))
    elif clip == "Stunned":
        # Lying across the gap, dazed: a slow head roll, half-shut eyes, slack whiskers and limbs.
        # (the head lies on its cheek on the cloud, lifted clear of the floor the body is flush with)
        shift["h_neck"] = (0, 0.9 + 0.04*sin(t*tau*2), 0)
        turn["h_neck"] = (-8, 0, 0)
        turn["h_head"] = (-4 + 3*sin(t*tau*2), 6*sin(t*tau), 48 + 6*sin(t*tau + .6))
        turn["h_jaw"] = (-9 - 3*sin(t*tau*2), 0, 0)
        lids(turn, -42 + 6*sin(t*tau*2))
        whiskers(turn, t, 4, droop=22)
        mane(turn, size, t, 3, lift=-12)
        legs(turn, "f", ((10, 60, 0), -10, -10), ((10, 60, 0), -10, -10))
        legs(turn, "h", ((0, 55, 0), 0, 0), ((0, 55, 0), 0, 0))
    elif clip == "Liftoff":
        # Shakes it off like a wet cat, then rises: mane flared, eyes bright.
        shake = sin(t*tau*5) * curve(t, [(0, 0), (.1, 1), (.45, 1), (.6, 0), (1, 0)])
        rise = curve(t, [(0, 0), (.45, 0), (.9, 1), (1, 1)])
        turn["h_neck"] = (-8*(1 - rise) + 18*rise, 0, 0)
        up = curve(t, [(0, 0), (.15, 1), (1, 1)])
        shift["h_neck"] = (0, 0.9*(1 - up), 0)
        turn["h_head"] = (6*rise, 22*shake, 48*(1 - up) + 14*shake)
        turn["h_jaw"] = (-4 - 10*rise, 0, 0)
        lids(turn, -30*(1 - rise) + 4*rise)
        whiskers(turn, t, 10 + 10*abs(shake), speed=4)
        mane(turn, size, t, 10*abs(shake) + 4, lift=16*rise, sc=1 + .12*rise, speed=5)
        legs(turn, "f", ((-30*rise, 60*(1 - rise), 0), -40*rise, 20*rise), ((-30*rise, 60*(1 - rise), 0), -40*rise, 20*rise))
        legs(turn, "h", ((-30*rise, 55*(1 - rise), 0), 20*rise, 0), ((-30*rise, 55*(1 - rise), 0), 20*rise, 0))
    elif clip == "Sulk":
        # Hit, offended: chin up, face turned away, eyes shut, a huff halfway.
        a = curve(t, [(0, 0), (.2, 1), (1, 1)])
        huff = curve(t, [(0, 0), (.45, 0), (.5, 1), (.6, 0), (1, 0)])
        turn["h_neck"] = (8*a, 0, 0)
        turn["h_head"] = (18*a + 6*huff, 38*a, -12*a)
        turn["h_jaw"] = (0, 0, 0)
        size["h_jaw"] = (1, 1 + .05*huff, 1)
        lids(turn, -62*a)
        turn["h_brow_l"] = (-10*a, 0, 0)
        turn["h_brow_r"] = (12*a, 0, 0)
        whiskers(turn, t, 3 + 8*huff, droop=10*a)
        mane(turn, size, t, 3 + 10*huff, lift=-6*a)
        legs(turn, "f", ((30*a, -20*a, 0), -70*a, 20*a), ((20*a, -20*a, 0), -60*a, 20*a))
        legs(turn, "h", ((-20, 0, 0), 10, 10), ((-20, 0, 0), 10, 10))
    elif clip == "Bolt":
        # Draws the Pearl claw back, flicks it forward (release at t = .45), a smug grin.
        back = curve(t, [(0, 0), (.3, 1), (.45, -1), (.7, -.6), (1, 0)])
        turn["h_neck"] = (6*max(0, back), 0, 0)
        turn["h_head"] = (-8*max(0, -back), 0, 6*back)
        turn["h_jaw"] = (-6 - 26*max(0, -back), 0, 0)
        lids(turn, -22)
        whiskers(turn, t, 8, speed=2)
        mane(turn, size, t, 6, lift=6*max(0, -back), speed=3)
        legs(turn, "f", ((10, 0, 0), -10, 0), ((-50*back, 10*back, 0), -40*max(0, back), 30*back))
        legs(turn, "h", ((-15, 0, 0), 10, 10), ((-15, 0, 0), 10, 10))
    elif clip == "Rage":
        # The mane blazes up, a roar, the head shakes, claws flex.
        a = curve(t, [(0, 0), (.2, 1), (1, 1)])
        sh = sin(t*tau*3)
        roar = curve(t, [(0, 0), (.2, 1), (.75, 1), (1, .5)])
        turn["h_neck"] = (16*a, 0, 0)
        turn["h_head"] = (8*roar, 10*sh*a, 6*sh*a)
        turn["h_jaw"] = (-40*roar, 0, 0)
        lids(turn, -18*a)
        turn["h_brow_l"] = (-20*a, 0, 0)
        turn["h_brow_r"] = (-20*a, 0, 0)
        whiskers(turn, t, 20*a, speed=4)
        mane(turn, size, t, 10*a, lift=26*a, sc=1 + .4*a, speed=6)
        flex = sin(t*tau*6)*a
        legs(turn, "f", ((20*a, 30*a, 0), -30*a + 10*flex, 40*a), ((20*a, 30*a, 0), -30*a - 10*flex, 40*a))
        legs(turn, "h", ((-10, 30*a, 0), 10, 10), ((-10, 30*a, 0), 10, 10))
    elif clip == "Defeated":
        # A diva's exit: a shocked "oh!", then a theatrical swoon, the back of one claw
        # to her brow, eyes shut, mane guttering out (the client coils her body, bursts
        # her Pearl and turns her into cloud and petals, tail first, head last).
        shock = curve(t, [(0, 0), (.04, 1), (.14, 1), (.24, 0), (1, 0)])
        swoon = curve(t, [(0, 0), (.12, 0), (.34, 1), (1, 1)])
        sway = sin(t*tau*1.5) * swoon
        a = curve(t, [(0, 0), (.4, .4), (1, 1)])
        turn["h_neck"] = (16*shock + 26*swoon - 6*a, 0, 0)
        turn["h_head"] = (12*shock + 18*swoon + 3*sway, 6*sway, 24*swoon + 4*sway)
        turn["h_jaw"] = (-30*shock - 10*swoon, 0, 0)
        lids(turn, 12*shock - 74*swoon)
        turn["h_brow_l"] = (16*shock + 14*swoon, 0, 0)
        turn["h_brow_r"] = (16*shock + 14*swoon, 0, 0)
        whiskers(turn, t, 18*shock + 4*(1 - a), droop=26*a, speed=1 + 3*shock)
        mane(turn, size, t, 4*(1 - a) + 8*shock, lift=14*shock - 14*a, sc=1 - .35*a)
        # left fore claw up to her brow, the right one limp
        legs(turn, "f", ((95*swoon + 20*shock, 30*swoon, 0), -95*swoon, 50*swoon),
             ((30*shock + 40*a, -20*a, 0), -30*shock - 70*a, 50*a))
        legs(turn, "h", ((40*a, -10*a, 0), -70*a, 50*a), ((40*a, -10*a, 0), -70*a, 50*a))
    elif clip == "Intro":
        # Her entrance, timed to the countdown (72 frames = 3 s, as dragon_moves.gd's
        # INTRO_*; the client moves her body): streamlined as she bursts up out of the
        # sea (1.0 to 1.75 s), a breath drawn at the top, a huge roar (1.95 to 2.45 s)
        # with her head shaking and her mane blazing, then a smug settle as she swoops off.
        rise = curve(t, [(0, 1), (.56, 1), (.62, 0), (1, 0)])
        ant = curve(t, [(0, 0), (.57, 0), (.62, 1), (.66, 0), (1, 0)])
        roar = curve(t, [(0, 0), (.64, 0), (.68, 1), (.79, 1), (.85, 0), (1, 0)])
        settle = curve(t, [(0, 0), (.82, 0), (.93, 1), (1, 1)])
        shake = sin(t*tau*12) * roar
        turn["h_neck"] = (-10*rise + 22*ant - 8*roar + 4*settle*sin(t*tau*2), 0, 0)
        turn["h_head"] = (-6*rise + 10*ant - 6*roar - 2*settle, 9*shake + 2*settle, 6*shake + 6*settle)
        turn["h_jaw"] = (-2*rise - 6*ant - 48*roar - 5*settle, 0, 0)
        lids(turn, -20*rise + 8*ant - 4*roar - 12*settle)
        turn["h_brow_l"] = (12*ant - 22*roar - 6*settle, 0, 0)
        turn["h_brow_r"] = (12*ant - 22*roar + 4*settle, 0, 0)
        whiskers(turn, t, 4*rise + 20*roar + 9*settle + 6*ant, back=30*rise, speed=5)
        mane(turn, size, t, 3*rise + 12*roar + 7*settle, lift=22*rise + 30*roar, sc=1 + .45*roar, speed=6)
        flex = sin(t*tau*8)*roar
        paddle = sin(t*tau*2)*settle
        legs(turn, "f", ((55*rise + 30*roar + 20*paddle*settle, 35*roar, 0), -10*rise - 25*roar + 10*flex - 15*settle, -20*rise + 40*roar + 10*settle),
             ((55*rise + 30*roar + 8*settle, 35*roar, 0), -10*rise - 25*roar - 10*flex - 10*settle, -20*rise + 40*roar))
        legs(turn, "h", ((-45*rise - 10*roar - 15*settle, 30*roar, 0), 20*rise + 10*settle + 10*roar, 20*rise + 10*settle + 10*roar),
             ((-45*rise - 10*roar - 15*settle, 30*roar, 0), 20*rise + 10*settle + 10*roar, 20*rise + 10*settle + 10*roar))


def animate(rigs):
    keyed = {"loc": {"h_neck"}, "scale": {"h_head", "h_jaw", "h_mane_l", "h_mane_c", "h_mane_r"}}
    for name, duration in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        for rig in rigs:
            rig.animation_data_create().action = action
        for frame in range(duration + 1):
            scene.frame_set(frame)
            t = frame / duration
            turn, shift, size = {}, {}, {}
            pose(name, t, turn, shift, size)
            for rig in rigs:
                D.key_armature(rig, turn, shift, size, keyed)
    for rig in rigs:
        rig.animation_data.action = None
    scene.frame_set(0)


# --- Build -----------------------------------------------------------------------------

root = bpy.data.objects.new("Dragon", None)
scene.collection.objects.link(root)
root["seg_len"] = SEG_LEN
root["seg_count"] = NSEG
root["pearl_radius"] = PEARL_R
head, head_skin = build_head()
head.parent = root
segs = build_segments(root)
bpy.context.view_layer.update()
fore = build_legs(segs[2], "f", 2, True)
hind = build_legs(segs[10], "h", 10, False)
rigs = [head, fore, hind]
animate(rigs)
D.to_nla(rigs, CLIPS)

tri = 0
for ob in scene.objects:
    if ob.type == "MESH":
        tri += K.tris(ob)
surfaces = sum(len(o.data.materials) for o in scene.objects if o.type == "MESH")
print(f"Dragon variant {VARIANT}: {tri} triangles, {surfaces} surfaces; head {K.tris(head_skin)} tris, "
      f"seg_00 {K.tris(segs[0])} tris; back half-widths {BACK_HALF}")
D.export(DESTINATION, animations=True)
if SAVE_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"dragon_{VARIANT}.blend"))
print("Dragon exported:", DESTINATION)
