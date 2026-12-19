"""Round-2 props for the Giant Octopus fight (docs/boss-octopus.md, "Round 2"):

    blender -b --python art/blender/bosses/octopus_props.py                   # every prop
    blender -b --python art/blender/bosses/octopus_props.py -- crab gull      # some of them
    blender -b --python art/blender/bosses/octopus_props.py -- --blend        # also saves octopus_props.blend

Space: the game's metres, Y up, front -Z (tiger_kit). Built at game size (scale 1.0).
Toy-like rigid parts: every moving part is its own node, pivoted where it turns,
animated by node transforms (no skins). Clips are 24 fps; loops end on their first pose.

Draw calls: every mesh is ONE surface. The palette colour of each face and a soft baked
occlusion are written into the vertex colour ("Col", per corner, linear), and the mesh
gets the one white material "prop" (the crab's club "prop_steel", shinier). Godot
multiplies the vertex colour into the albedo of a glTF material on import. So a crab is
11 draw calls (body, eyes, 2 claws, 6 legs, club) and a sailor 6.

    assets/bosses/octopus_props/
      crab.glb     Crab        origin on the deck under its middle; face -Z; 1.3x its round-2 size. A crab walks sideways:
                               its legs step toward +X, so turn the node to put +X along its path.
                     body      the shell, face, eye stalks, caddy cap (bob/roll pivot)
                       eyes    the eyeballs (scaled for the panic and the squint)
                       claw_l, claw_r      pivots at the shoulders
                       leg_l0..2, leg_r0..2  pivots at the hips
                       club    the carried club (0.55 x 1.3 of the octopus's iron), over the head
                               along X; hide it when the crab carries nothing
                   Clips: Scuttle (0.5 s loop, claws in front, club meant hidden), Carry (0.67 s loop,
                   club overhead), Launched (0.5 s loop, flailing and spinning), Deliver (1.0 s, one-shot:
                   it springs and offers the club up and forward; the hand-off is at 0.58 s, frame 14,
                   when the club is highest; hide `club` there).
      barrel.glb   Barrel      origin at its centre; its axis along X (it rolls about X along Z), 1.2 m long
      tee.glb      Tee         origin on the deck at the peg; `seat` = where the barrel's centre sits on it
    assets/arenas/junk_deck/
      crate.glb    Crate       origin on the deck under its middle; 1.6 x 1.6, 1.3 high
                     crate     the box
                     lashing   the ropes and deck ring bolts (hide when the crate comes loose)
      sailor.glb   Sailor      origin on the deck between the feet; face -Z, about 1.2 m to the hat's top
                     body (hips) > head (with the straw hat), arm_l, arm_r, leg_l, leg_r
                   Clips: Cower (1.0 s loop, sat down, hands on the hat, trembling), Flee (0.5 s loop,
                   running, arms up; it runs on the spot, the game moves it), Cheer (0.67 s loop, hops)
      gull.glb     Gull        origin at the body's middle; face -Z; 1.5 m wingspan
                     body > wing_l, wing_r (pivots at the shoulders)
                   Clips: Fly (1.0 s loop, slow flaps and a glide), Scatter (0.33 s loop, frantic, climbing)
      lantern.glb  Lantern     origin = the hang point
                     pivot     at the hang point; swing it (the lantern hangs 1.25 m down its -Y)
    assets/bosses/octopus_props/ (the octopus's own skin, on the glossier white material "prop_wet")
      grab_wrap.glb  GrabWrap  origin on the coil's axis at the held Fighter's feet; sized for the Fighters at their
                               game size (a 1.7 m clear core); scale the whole GrabWrap ~0.7 for small Fighters
                     coil      2.25 turns, suckers inward; origin where it leaves for the stub (-1.11, 1.5, 0)
                     stub      same origin, 1.0 m along its -Z (scale Z = its length in m): aim the GrabWrap's yaw at
                               the rail, then stretch this
                   Clip: Squeeze (1.0 s loop, coil only, scaled about the stub's root: the core drifts ~0.14 m
                   toward -X at the tightest)
      putter.glb   Putter      origin at the grip's top
                     putter    the club (prop_steel), 3.0 m: shaft along -Y, blade face -Z, toe -X
                       tip     the octopus's tentacle tip wound round the grip; hide it when its own arm holds it
                   Clip: Putt (1.25 s, one-shot from address to address; impact at frame 17 = 0.71 s)
"""
import os
import sys
from collections import defaultdict
from math import cos, pi, radians, sin, tau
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

ASSETS = Path(os.environ.get("OCTOPUS_ASSETS", ROOT / "assets"))     # a trial build goes elsewhere
BOSS_OUT = ASSETS / "bosses" / "octopus_props"
ARENA_OUT = ASSETS / "arenas" / "junk_deck"
FPS = 24

PALETTE = {
    # Crab: hot orange-red against the honey deck, the octopus pro's white-and-jade for its caddy cap.
    "crab": ("f0532c", .6), "crab_light": ("ff8a4a", .6), "crab_dark": ("a8301c", .7), "crab_belly": ("f6d9a8", .8),
    "eye": ("fffaf0", .4), "ink": ("1d171d", .6), "cap": ("f5f1e6", .8), "brim": ("2f7a55", .7),
    # Barrel and tee.
    "stave_a": ("c99256", .85), "stave_b": ("9a6236", .85), "hoop": ("2e2622", .5), "band_red": ("cf3326", .6),
    "lid": ("b07a45", .85), "seal": ("d93a2c", .7), "tee": ("f3ede0", .5), "tee_band": ("cf3326", .6),
    "crack": ("4a3020", .9),
    # Crate.
    "crate_board": ("8c5a34", .9), "crate_board_b": ("7a4c2b", .9), "crate_frame": ("4a301f", .9),
    "rope": ("eadcae", .9), "bolt": ("3a3330", .5), "label": ("d83b2b", .8),
    # Sailor.
    "skin": ("f2c49a", .7), "tunic": ("3f5f8c", .85), "tunic_dark": ("2c4466", .85), "trousers": ("e8dcc0", .85),
    "straw": ("dcb468", .85), "straw_dark": ("a8823f", .85), "hair": ("2a211d", .8), "cheek": ("ee9a86", .8),
    "sash_white": ("f5efe0", .8),
    # Gull.
    "gull": ("fbfaf5", .7), "gull_wing": ("aeb8c0", .7), "gull_tip": ("2b2a2e", .7), "beak": ("f2b631", .5),
    "beak_spot": ("d9342a", .6), "foot": ("ef8f3a", .6),
    # Lantern.
    "lantern": ("d8322a", .6), "lantern_seam": ("8e1c1a", .7), "lantern_gold": ("e0a93e", .45), "cord": ("3a2a22", .8),
    **{k: (v, GC.SHINY.get(k, .5)) for k, v in GC.PALETTE.items()},
    # The octopus's own skin (octopus.py SKIN) for its grab coil and the tip holding its putter.
    "octo_skin": ("8c2f5e", .45), "octo_dark": ("571a42", .45), "octo_belly": ("9e3b69", .45),
    "octo_sucker": ("dca0b2", .45), "putter_dark": ("3d434b", .4),
}

K.reset()
K.clear_mats()
scene = bpy.context.scene
scene.render.fps = FPS
M = {k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()}
LINEAR = {k: tuple(K.srgb_to_linear(c) for c in K.hex_rgb(h)) for k, (h, _) in PALETTE.items()}
SURFACE = {"prop": .78, "prop_steel": .3, "prop_wet": .42}     # prop_wet: the octopus's skin     # the materials the game gets: name -> roughness
SCALE = 1.0     # node() and pose() grow what they are given by this (the crab's 1.3)
SHARP = radians(62)     # edges sharper than this stay crisp (box edges, hoops, tube ends)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SAVE_BLEND = "--blend" in ARGS
WANT = [a for a in ARGS if not a.startswith("--")]


# --- Meshes with a colour per face, objects pivoted where they turn -------------------------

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

    def add_bm(self, colour_of_face, tmp):
        """Merges a scratch bmesh whose faces are coloured by colour_of_face(face)."""
        me = bpy.data.meshes.new("_tmp")
        tmp.normal_update()
        cols = [self.idx(colour_of_face(f)) for f in tmp.faces]
        tmp.to_mesh(me)
        tmp.free()
        for p, c in zip(me.polygons, cols):
            p.material_index = c
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)


def node(name, parent=None, pivot=(0, 0, 0), mesh=None, smooth=True, surface="prop"):
    """An object whose origin is pivot (the model's Godot space); mesh is built in model space."""
    pivot = Vector(pivot) * SCALE
    data = None
    if mesh is not None:
        data = bpy.data.meshes.new(name)
        mesh.bm.transform(Matrix.Translation(-pivot) @ Matrix.Diagonal((SCALE,) * 3 + (1,)))
        mesh.bm.normal_update()
        mesh.bm.to_mesh(data)
        mesh.bm.free()
        data.transform(K.G2B)
        for c in mesh.colours:
            data.materials.append(M[c])
        if smooth:
            data.shade_smooth()
            data.set_sharp_from_angle(angle=SHARP)
        else:
            data.shade_flat()
    ob = bpy.data.objects.new(name, data)
    scene.collection.objects.link(ob)
    ob.rotation_mode = "QUATERNION"
    parent_pivot = Vector(parent["pivot"]) if parent is not None else Vector()
    rest = pivot - parent_pivot
    ob["pivot"] = list(pivot)
    ob["rest"] = list(rest)
    ob["grow"] = SCALE
    ob["surface"] = surface
    if parent is not None:
        ob.parent = parent
    ob.matrix_basis = K.G2B @ Matrix.Translation(rest) @ K.B2G
    return ob


def pose(ob, d=(0, 0, 0), rot=(0, 0, 0), scl=(1, 1, 1), key=True):
    """Sets ob from its rest: moved by d, turned by rot (degrees, Godot YXZ), scaled (Godot axes)."""
    m = Matrix.Translation(Vector(ob["rest"]) + Vector(d) * ob["grow"]) @ K.euler_g(*[radians(a) for a in rot]) \
        @ Matrix.Diagonal((*scl, 1.0))
    ob.matrix_basis = K.G2B @ m @ K.B2G
    if key:
        ob.keyframe_insert(data_path="location")
        ob.keyframe_insert(data_path="rotation_quaternion")
        ob.keyframe_insert(data_path="scale")


def finish(root, ao_dist=0.3, ao_floor=0.6, ground=None, alone=()):
    """Bakes each mesh's face colours times a soft occlusion into its vertex colour and leaves it
    one material, so it is one draw call. ground: the height of a floor that shades what stands on
    it (None: it flies or rolls). alone: nodes that occlude nothing and are shaded by nothing but
    themselves (parts the game hides or moves away: the crab's club, the crate's lashing)."""
    bpy.context.view_layer.update()
    meshes = [o for o in tree(root) if o.type == "MESH"]
    floor_ob = None
    if ground is not None:
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=6)
        bm.transform(Matrix.Translation((0, ground, 0)) @ K.B2G)
        floor_ob = K.obj_from_bm("_ground", bm, None, smooth=False)
    together = [o for o in meshes if o.name not in alone]
    K.bake_ao(together + ([floor_ob] if floor_ob else []), rays=20, dist=ao_dist, floor=ao_floor)
    for o in meshes:
        if o.name in alone:
            K.bake_ao([o], rays=20, dist=ao_dist, floor=ao_floor)
    if floor_ob:
        bpy.data.objects.remove(floor_ob)
    for ob in meshes:
        me = ob.data
        shade = [tuple(d.color)[:3] for d in me.color_attributes["Col"].data]
        me.color_attributes.remove(me.color_attributes["Col"])
        names = [m.name for m in me.materials]
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for p in me.polygons:
            rgb = LINEAR[names[p.material_index]]
            for li in p.loop_indices:
                a = shade[me.loops[li].vertex_index]
                col.data[li].color = (rgb[0] * a[0], rgb[1] * a[1], rgb[2] * a[2], 1.0)
            p.material_index = 0
        me.materials.clear()
        me.materials.append(K.mat(ob["surface"], "ffffff", SURFACE[ob["surface"]]))
        me.color_attributes.active_color = col
        me.attributes.active_color = col


def animate(objs, clips):
    """clips: {name: (frames, fn(t) -> {object name: (d, rot, scl)})}. One action per clip,
    one slot per object, gathered through NLA tracks for the glTF exporter."""
    for name, (frames, fn) in clips.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        for ob in objs:
            ob.animation_data_create().action = action
        for f in range(frames + 1):
            scene.frame_set(f)
            p = fn(f / frames)
            for ob in objs:
                d, rot, scl = p.get(ob.name, ((0, 0, 0), (0, 0, 0), (1, 1, 1)))
                pose(ob, d, rot, scl)
        for ob in objs:
            ob.animation_data.action = None
    for ob in objs:
        for name in clips:
            action = bpy.data.actions[name]
            track = ob.animation_data.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, 0, action)
            strip.action_slot = next(s for s in action.slots if s.identifier == "OB" + ob.name)
            strip.extrapolation = "NOTHING"     # so the exported rest is the model's, not a clip's
    scene.frame_set(-10)
    for ob in objs:
        pose(ob, key=False)


def P(d=(0, 0, 0), rot=(0, 0, 0), scl=(1, 1, 1)):
    return (tuple(d), tuple(rot), tuple(scl))


def tree(root):
    out, stack = [], [root]
    while stack:
        o = stack.pop()
        out.append(o)
        stack.extend(o.children)
    return out


def export(root, path, animated):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.view_layer.update()
    K.select_tree(root)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_animations=animated, export_animation_mode="ACTIONS",
                              export_frame_range=False, export_force_sampling=True,
                              export_optimize_animation_size=True,
                              export_yup=True, export_texcoords=False, export_tangents=False,
                              export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
    if animated:
        fix_rest(path, {o.name: o["rest"] for o in tree(root) if "rest" in o})
    meshes = [o for o in tree(root) if o.type == "MESH"]
    tri = sum(K.tris(o) for o in meshes)
    surf = sum(len(o.data.materials) for o in meshes)
    print(f"PROP {path.name}: {tri} triangles, {len(meshes)} meshes, {surf} surfaces (draw calls)")


def fix_rest(path, rests):
    """The exporter writes each animated node's rest as the last frame it sampled; put back the
    model's own rest (a translation, no turn, no scale) in the glb's JSON chunk."""
    import json
    import struct
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    gl = json.loads(data[20:20 + n])
    binary = data[20 + n:]
    for nd in gl["nodes"]:
        if nd.get("name") in rests:
            nd["translation"] = [float(v) for v in rests[nd["name"]]]
            nd.pop("rotation", None)
            nd.pop("scale", None)
    js = json.dumps(gl, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + len(binary)
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(js), 0x4E4F534A) + js + binary)


def wave(t, k=1.0, ph=0.0):
    return sin(tau * (k * t + ph))


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def seg(t, a, b):
    return ease((t - a) / (b - a))


# --- The caddy crab ------------------------------------------------------------------

CRAB_BODY = Vector((0, 0.30, 0))
CRAB_HIPS = [-0.07, 0.04, 0.14]
CRAB_CLUB_SCALE = 0.55      # of the octopus's iron, before CRAB_SCALE
CRAB_SCALE = 1.3            # the user's round-2 decision: the thing players chase must be easy to spot
CRAB_CLUB_Y = 0.86


def crab():
    global SCALE
    SCALE = CRAB_SCALE
    root = node("Crab")
    # The shell: a flattened dome, a cream underside, lighter speckles and a dark rim line.
    m = Mesh()
    m.add("crab", lambda bm: K.ellipsoid(bm, (0, 0.31, 0.01), (0.34, 0.18, 0.27), segs=24, rings=12))
    m.add("crab_belly", lambda bm: K.ellipsoid(bm, (0, 0.24, 0.01), (0.29, 0.09, 0.22), segs=16, rings=6))
    m.add("crab_dark", lambda bm: K.ellipsoid(bm, (0, 0.28, 0.01), (0.352, 0.04, 0.282), segs=24, rings=4))
    # Two blunt horns on the shell's shoulders: a crab's outline from above, not a plain oval.
    for s in (-1, 1):
        m.add("crab", lambda bm, s=s: K.tube(bm, (s * 0.26, 0.31, -0.1), (s * 0.4, 0.33, -0.17), 0.075, 0.02, sides=8))
    for x, z, r in ((-0.15, 0.06, 0.05), (0.14, 0.09, 0.045), (0.02, 0.13, 0.04), (-0.05, -0.02, 0.035),
                    (0.19, -0.04, 0.03)):
        y = 0.31 + 0.17 * (1 - (x / 0.33) ** 2 - (z / 0.26) ** 2) ** 0.5
        m.add("crab_light", lambda bm, x=x, y=y, z=z, r=r: K.disc(bm, (x, y - 0.005, z), (x * 1.2, 1, z * 1.2), (r, r, 0.012), segs=8, rings=3))
    # A face on the front: a wide grin and little cheeks.
    m.add("ink", lambda bm: K.ribbon(bm, [(-0.09, 0.3, -0.237), (-0.045, 0.275, -0.252), (0, 0.27, -0.256),
                                          (0.045, 0.275, -0.252), (0.09, 0.3, -0.237)], [0.025], normal_hint=(0, 0, -1), thick=0.02))
    # Eye stalks.
    for s in (-1, 1):
        m.add("crab", lambda bm, s=s: K.tube(bm, (s * 0.08, 0.4, -0.14), (s * 0.12, 0.58, -0.16), 0.04, 0.035, sides=6))
    # The caddy cap: white crown, jade brim and button, set back between the stalks.
    m.add("cap", lambda bm: K.ellipsoid(bm, (0, 0.475, 0.06), (0.15, 0.09, 0.14), segs=16, rings=8))
    m.add("brim", lambda bm: K.disc(bm, (0, 0.485, -0.07), (0, 1, -0.25), (0.14, 0.11, 0.02), segs=14, rings=3))
    m.add("brim", lambda bm: K.ellipsoid(bm, (0, 0.565, 0.06), (0.035, 0.022, 0.035), segs=8, rings=4))
    body = node("body", root, CRAB_BODY, m)
    # The eyes: big and white, pupils looking ahead and a little up.
    m = Mesh()
    for s in (-1, 1):
        m.add("eye", lambda bm, s=s: K.sphere(bm, (s * 0.12, 0.61, -0.16), 0.08, segs=12, rings=8))
        m.add("ink", lambda bm, s=s: K.disc(bm, (s * 0.115, 0.625, -0.232), (s * 0.1, 0.2, -1), (0.037, 0.045, 0.015), segs=10, rings=4))
    node("eyes", body, (0, 0.61, -0.16), m)
    # The walking legs: two segments, the tips dark.
    for s, side in ((-1, "l"), (1, "r")):
        for i, z in enumerate(CRAB_HIPS):
            hip = Vector((s * 0.24, 0.27, z))
            knee = Vector((s * 0.40, 0.40, z + 0.035 * (i - 1)))
            foot = Vector((s * 0.47, 0.01, z + 0.08 * (i - 1)))
            m = Mesh()
            m.add("crab", lambda bm, hip=hip, knee=knee: K.tube(bm, hip, knee, 0.062, 0.055, sides=8))
            m.add("crab", lambda bm, knee=knee: K.sphere(bm, knee, 0.06, segs=10, rings=6))
            m.add("crab_dark", lambda bm, knee=knee, foot=foot: K.tube(bm, knee, foot, 0.055, 0.02, sides=8))
            node(f"leg_{side}{i}", body, hip, m)
    # The claws, raised to hold the club over the head; a big pincer each.
    for s, side in ((-1, "l"), (1, "r")):
        sh = Vector((s * 0.27, 0.31, -0.1))
        el = Vector((s * 0.36, 0.52, -0.12))
        hand = Vector((s * 0.33, CRAB_CLUB_Y - 0.06, -0.08))
        m = Mesh()
        m.add("crab", lambda bm, sh=sh, el=el: K.tube(bm, sh, el, 0.065, 0.06, sides=8))
        m.add("crab", lambda bm, el=el: K.sphere(bm, el, 0.064, segs=10, rings=6))
        m.add("crab", lambda bm, el=el, hand=hand: K.tube(bm, el, hand, 0.06, 0.07, sides=8))
        # A big round pincer: the palm under the shaft, two fat fingers closed round it.
        m.add("crab", lambda bm, hand=hand: K.ellipsoid(bm, hand + Vector((0, -0.02, 0)), (0.115, 0.12, 0.11), segs=12, rings=8))
        tip = Vector((s * 0.33, CRAB_CLUB_Y + 0.02, -0.08))
        m.add("crab_light", lambda bm, tip=tip: K.tube(bm, tip + Vector((0, -0.04, -0.085)), tip + Vector((0, 0.12, -0.03)), 0.05, 0.016, sides=8))
        m.add("crab_light", lambda bm, tip=tip: K.tube(bm, tip + Vector((0, -0.04, 0.085)), tip + Vector((0, 0.12, 0.03)), 0.05, 0.016, sides=8))
        node(f"claw_{side}", body, sh, m)
    # The club: the octopus's iron at 0.55, its shaft across the head along X, the blade to the crab's
    # right, lying flat (face down, toe back) so it reads from the camera above.
    parts = defaultdict(bmesh.new)
    GC.build(parts)
    L = GC.LENGTH * CRAB_CLUB_SCALE
    lay = (Matrix.Translation((-L * 0.5, CRAB_CLUB_Y, -0.08)) @ Matrix.Rotation(radians(-90), 4, "Y")
           @ Matrix.Diagonal((CRAB_CLUB_SCALE,) * 3 + (1,)))
    m = Mesh()
    for colour, bm in parts.items():
        bm.transform(lay)
        m.add_bm(lambda f, colour=colour: colour, bm)
    club = node("club", body, (0, CRAB_CLUB_Y, -0.08), m, surface="prop_steel")
    parts_ = [o for o in tree(root) if o is not root]

    def legs(t, lift, swing, rate=1.0):
        out = {}
        for s, side in ((-1, "l"), (1, "r")):
            for i in range(3):
                ph = 0.0 if (i + (s > 0)) % 2 == 0 else 0.5
                w = wave(t, rate, ph)
                up = max(0.0, w) * lift
                out[f"leg_{side}{i}"] = P(rot=(0, swing * wave(t, rate, ph + 0.25) * -s, s * up))
        return out

    def squash(v):
        """A body scale that keeps its volume: v > 0 stretches up, v < 0 squashes flat."""
        return (1 - 0.5 * v, 1 + v, 1 - 0.5 * v)

    def scuttle(t):
        # Empty-clawed and quick: a springy bounce on every step (squash on the planks, stretch
        # off them), the shell rocking, the eyes bobbing a beat behind, the claws snapping in turn.
        p = legs(t, 40, 18, 2)
        bounce = abs(wave(t, 2))
        p["body"] = P((0, 0.04 * bounce, 0), (4 * wave(t, 2, 0.1), 0, 7 * wave(t, 2)), squash(0.1 * (bounce - 0.5)))
        snap_l = 16 * max(0.0, wave(t, 2, 0.1))
        snap_r = 16 * max(0.0, wave(t, 2, 0.6))
        p["claw_l"] = P(rot=(-82 + 6 * wave(t, 2, 0.3), 8, -20 + snap_l))
        p["claw_r"] = P(rot=(-82 - 6 * wave(t, 2, 0.3), -8, 20 - snap_r))
        p["club"] = P((0, -0.25, 0), scl=(0.01, 0.01, 0.01))   # hidden in the game; tucked away if not
        p["eyes"] = P((0, 0.012 * wave(t, 2, -0.2), 0), (0, 0, 7 * wave(t, 2, -0.15)))
        return p

    def carry(t):
        # Staggering under a club far too big for it: low and wide, the club swaying a beat
        # behind the shell and the claws straining to keep it up, the eyes fixed on the load.
        p = legs(t, 28, 12, 2)
        step = abs(wave(t, 2))
        sway = wave(t, 1)
        p["body"] = P((0.012 * sway, -0.02 + 0.03 * step, 0), (0, 0, 5 * sway + 2 * wave(t, 2)), squash(-0.06 + 0.07 * step))
        tilt = 11 * wave(t, 1, -0.14)       # the club lags the shell: heavy
        p["club"] = P((0.02 * wave(t, 1, -0.14), 0.035 * wave(t, 2, 0.15), 0), (0, 4 * wave(t, 1, -0.2), tilt))
        p["claw_l"] = P(rot=(0, 0, tilt * 0.8 - 4 * wave(t, 2, 0.15)))
        p["claw_r"] = P(rot=(0, 0, tilt * 0.8 + 4 * wave(t, 2, 0.15)))
        p["eyes"] = P((0, 0.01 * step, 0), (-8, 0, -6 * wave(t, 1, -0.14)), (1.08, 1.08, 1.08))
        return p

    def launched(t):
        # Knocked flying: tumbling end over end, every leg pedalling at its own speed, the claws
        # windmilling, the eyes out on stalks and popping, the shell pulsing.
        p = {}
        for s, side in ((-1, "l"), (1, "r")):
            for i in range(3):
                p[f"leg_{side}{i}"] = P(rot=(40 * wave(t, 3, i * 0.3 + (0.5 if s > 0 else 0.0)), 28 * wave(t, 3, 0.2 + i * 0.25),
                                             s * (40 + 34 * wave(t, 4, i * 0.37))))
        pulse = wave(t, 4)
        p["body"] = P((0, 0.15 + 0.03 * wave(t, 2), 0), (30 + 22 * wave(t, 2), 360 * t, 24 * wave(t, 1, 0.25)), squash(0.12 * pulse))
        p["claw_l"] = P(rot=(360 * t + 30 * wave(t, 2), 0, -55 + 30 * wave(t, 3, 0.1)))
        p["claw_r"] = P(rot=(-360 * t + 30 * wave(t, 2, 0.5), 0, 55 - 30 * wave(t, 3, 0.6)))
        p["club"] = P((0, 0.06 + 0.03 * wave(t, 2, 0.3), 0), (0, 40 * wave(t, 1), 30 * wave(t, 2)))
        pop = 1.5 + 0.22 * wave(t, 4, 0.2)
        p["eyes"] = P((0, 0.035 + 0.012 * wave(t, 4), 0), (0, 0, 10 * wave(t, 3)), (pop, pop, pop))
        return p

    HANDOFF = 14 / 24

    def deliver(t):
        # A proud little butler: it squats (anticipation), springs up stretched to offer the
        # club high and forward (the hand-off at its highest, frame 14), lands with a squash and
        # a wobble, and tips its cap with a bow.
        crouch = seg(t, 0.0, 0.22) - seg(t, 0.28, 0.4)
        spring = seg(t, 0.28, 0.5) - seg(t, 0.62, 0.78)
        land = seg(t, 0.72, 0.8) - seg(t, 0.8, 0.92)
        p = {}
        for s, side in ((-1, "l"), (1, "r")):
            for i in range(3):
                p[f"leg_{side}{i}"] = P(rot=(0, 0, s * (-18 * crouch + 26 * spring - 10 * land)))
        up = seg(t, 0.3, HANDOFF)
        p["club"] = P((0, 0.75 * up, -0.45 * up), (-25 * up, 0, 6 * wave(t, 3) * crouch))
        reach = seg(t, 0.3, HANDOFF) - seg(t, 0.7, 0.9)
        p["claw_l"] = P(rot=(-35 * reach, 0, -12 * reach))
        # After the hand-off the right claw comes down to tip the cap: a little bow.
        tip = seg(t, 0.72, 0.85) - seg(t, 0.92, 1.0)
        p["claw_r"] = P(rot=(-35 * reach - 20 * tip, 0, 12 * reach - 25 * tip))
        p["eyes"] = P(rot=(-10 * up * (1 - seg(t, 0.7, 0.8)), 0, 0), scl=(1 + 0.15 * spring, 1 - 0.4 * crouch + 0.15 * spring, 1 + 0.15 * spring))
        p["body"] = P((0, -0.09 * crouch + 0.16 * spring - 0.04 * land, 0), (-12 * crouch + 9 * spring + 14 * tip, 0, 0),
                      squash(-0.16 * crouch + 0.14 * spring - 0.12 * land))
        return p

    finish(root, ao_dist=0.3, ao_floor=0.58, ground=0.0, alone=("club",))
    animate(parts_, {"Scuttle": (12, scuttle), "Carry": (16, carry), "Launched": (12, launched), "Deliver": (24, deliver)})
    SCALE = 1.0
    export(root, BOSS_OUT / "crab.glb", True)


# --- The barrel and the tee ----------------------------------------------------------------

BARREL_L = 1.2
BARREL_R = (0.4, 0.49)   # ends, belly
STAVES = 14


def barrel_radius(u):
    return BARREL_R[0] + (BARREL_R[1] - BARREL_R[0]) * sin(pi * u)


def barrel():
    root = node("Barrel")
    m = Mesh()
    # The body: a lathe along X, staves in two woods so the spin shows.
    bm = bmesh.new()
    n_r = 12
    rings = []
    for i in range(n_r + 1):
        u = i / n_r
        x = -BARREL_L / 2 + BARREL_L * u
        r = barrel_radius(u)
        rings.append([bm.verts.new((x, r * cos(tau * j / STAVES), r * sin(tau * j / STAVES))) for j in range(STAVES)])
    for i in range(n_r):
        for j in range(STAVES):
            k = (j + 1) % STAVES
            f = bm.faces.new((rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k]))
            f.material_index = j % 2
    m.add_bm(lambda f: ("stave_a", "stave_b")[f.material_index], bm)
    # Hoops: dark iron at the ends, two broad red lacquer bands on the belly.
    for u, colour, w, th in ((0.07, "hoop", 0.05, 0.03), (0.93, "hoop", 0.05, 0.03),
                             (0.3, "band_red", 0.1, 0.035), (0.7, "band_red", 0.1, 0.035)):
        x = -BARREL_L / 2 + BARREL_L * u
        r = barrel_radius(u) + th
        m.add(colour, lambda bm, x=x, r=r, w=w: _hoop(bm, x, w, r))
    # The lids: a dark rim, a red paper seal (a diamond) with an ink ring and a bung.
    for s in (-1, 1):
        x = s * (BARREL_L / 2 - 0.02)
        m.add("lid", lambda bm, x=x, s=s: K.disc(bm, (x, 0, 0), (s, 0, 0), (BARREL_R[0] * 0.92, BARREL_R[0] * 0.92, 0.03), segs=16, rings=3))
        m.add("hoop", lambda bm, x=x: _hoop(bm, x, 0.04, BARREL_R[0] + 0.01))
        m.add("seal", lambda bm, x=x, s=s: _diamond(bm, x + s * 0.03, 0.26, s))
        m.add("ink", lambda bm, x=x, s=s: _ring_x(bm, x + s * 0.045, 0.13, 0.03, s))
        m.add("ink", lambda bm, x=x, s=s: K.disc(bm, (x + s * 0.045, 0, 0), (s, 0, 0), (0.045, 0.045, 0.012), segs=8, rings=3))
    node("barrel", root, (0, 0, 0), m)
    finish(root, ao_dist=0.3, ao_floor=0.6)
    export(root, BOSS_OUT / "barrel.glb", False)


def _hoop(bm, x, w, r, sides=STAVES * 2):
    ring = []
    for dx, rr in ((-w / 2, r - 0.02), (-w / 2, r), (w / 2, r), (w / 2, r - 0.02)):
        ring.append([bm.verts.new((x + dx, rr * cos(tau * j / sides), rr * sin(tau * j / sides))) for j in range(sides)])
    for a in range(4):
        b = (a + 1) % 4
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((ring[a][j], ring[b][j], ring[b][k], ring[a][k]))


def _diamond(bm, x, r, s):
    """A red paper seal, a square turned 45 degrees, on the lid at x facing +-X."""
    pts = [(x, r * cos(a), r * sin(a)) for a in (0, pi / 2, pi, 3 * pi / 2)]
    v = [bm.verts.new(p) for p in pts]
    w = [bm.verts.new((p[0] - s * 0.012, p[1], p[2])) for p in pts]
    bm.faces.new(v if s > 0 else list(reversed(v)))
    bm.faces.new(list(reversed(w)) if s > 0 else w)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((v[i], w[i], w[j], v[j]) if s < 0 else (v[j], w[j], w[i], v[i]))


def _ring_x(bm, x, r, w, s, sides=16):
    inner = [bm.verts.new((x, (r - w / 2) * cos(tau * j / sides), (r - w / 2) * sin(tau * j / sides))) for j in range(sides)]
    outer = [bm.verts.new((x, (r + w / 2) * cos(tau * j / sides), (r + w / 2) * sin(tau * j / sides))) for j in range(sides)]
    for j in range(sides):
        k = (j + 1) % sides
        q = (inner[j], outer[j], outer[k], inner[k])
        bm.faces.new(q if s > 0 else tuple(reversed(q)))


TEE_TOP = 0.5


def tee():
    root = node("Tee")
    m = Mesh()
    # The peg: a slim stem flaring into a wide cup, white with a red ring.
    prof = lambda t: 0.07 + 0.04 * t + 0.24 * max(0.0, (t - 0.68) / 0.32) ** 2.2
    bm = bmesh.new()
    rings = K.lathe(bm, 0.0, TEE_TOP, prof, sides=16, rings=10, caps=True)
    bm.transform(Matrix.Rotation(radians(-90), 4, "X"))     # lathe along Z -> along +Y
    m.add_bm(lambda f: "tee_band" if 0.2 < f.calc_center_median().y < 0.27 else "tee", bm)
    # The cup's dish: a darker shallow hollow so the top reads from above.
    m.add("tee_band", lambda bm: K.disc(bm, (0, TEE_TOP + 0.005, 0), (0, 1, 0), (0.2, 0.2, 0.012), segs=14, rings=3))
    # Where it's driven into the deck: a splintered dark star.
    for k in range(6):
        a = tau * k / 6 + 0.3
        m.add("crack", lambda bm, a=a: K.ribbon(bm, [(0.06 * cos(a), 0.005, 0.06 * sin(a)),
                                                    (0.2 * cos(a + 0.1), 0.005, 0.2 * sin(a + 0.1)),
                                                    (0.3 * cos(a - 0.05), 0.005, 0.3 * sin(a - 0.05))],
                                                [0.05, 0.03, 0.005], normal_hint=(0, 1, 0), thick=0.01))
    node("tee", root, (0, 0, 0), m)
    seat = node("seat", root, (0, TEE_TOP + BARREL_R[1] - 0.06, 0))
    finish(root, ao_dist=0.3, ao_floor=0.6, ground=0.0)
    export(root, BOSS_OUT / "tee.glb", False)


# --- The cargo crate -----------------------------------------------------------------------

CRATE_W = 1.6
CRATE_H = 1.3


def box(bm, lo, hi):
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((Vector(lo) + Vector(hi)) / 2)
                          @ Matrix.Diagonal((*(Vector(hi) - Vector(lo)), 1)))


def crate():
    root = node("Crate")
    m = Mesh()
    w, h = CRATE_W / 2, CRATE_H
    # The boards: the core box, its faces cut into planks of two tones.
    bm = bmesh.new()
    box(bm, (-w + 0.04, 0, -w + 0.04), (w - 0.04, h - 0.04, w - 0.04))
    for y in (0.26, 0.52, 0.78, 1.04):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0))
    for x in (-0.48, -0.16, 0.16, 0.48):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))

    def board(f):
        c = f.calc_center_median()
        k = int((c.x + 2) / 0.32) if f.normal.y > 0.5 else int((c.y + 2) / 0.26)
        return ("crate_board", "crate_board_b")[k % 2]
    m.add_bm(board, bm)
    # The frame: thick dark battens along every edge, and a Z brace on each side.
    t = 0.09
    edges = []
    for a in (-1, 1):
        for b in (-1, 1):
            edges.append(((a * w - t * (a > 0) , 0, b * w - t * (b > 0)), (a * w + t * (a < 0), h, b * w + t * (b < 0))))
    for y0 in (0, h - t):
        for b in (-1, 1):
            edges.append(((-w, y0, b * w - t * (b > 0)), (w, y0 + t, b * w + t * (b < 0))))
            edges.append(((b * w - t * (b > 0), y0, -w), (b * w + t * (b < 0), y0 + t, w)))
    for lo, hi in edges:
        m.add("crate_frame", lambda bm, lo=lo, hi=hi: box(bm, [min(p, q) for p, q in zip(lo, hi)], [max(p, q) for p, q in zip(lo, hi)]))
    for n in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)):
        n = Vector(n)
        side = Vector((0, 1, 0)).cross(n)
        a = n * (w + 0.01) + side * (w - 0.12) + Vector((0, t + 0.03, 0))
        b = n * (w + 0.01) - side * (w - 0.12) + Vector((0, h - t - 0.03, 0))
        m.add("crate_frame", lambda bm, a=a, b=b: K.tube(bm, a, b, 0.055, 0.055, sides=4))
    # A red cargo label on the lid with an ink mark (a ring and a bar).
    m.add("label", lambda bm: box(bm, (-0.3, h - 0.04, -0.3), (0.3, h + 0.005, 0.3)))
    m.add("ink", lambda bm: _flat_ring(bm, (0, h + 0.01, 0), 0.17, 0.045))
    m.add("ink", lambda bm: box(bm, (-0.025, h + 0.002, -0.22), (0.025, h + 0.02, 0.22)))
    node("crate", root, (0, 0, 0), m)
    # The lashing: two ropes over the lid (one each way), down the sides to ring bolts on the deck.
    m = Mesh()
    r = 0.045
    for axis in ("x", "z"):
        for off in (-0.42, 0.42):
            def q(a, y, b):
                return (a, y, b) if axis == "x" else (b, y, a)
            pts = [q(-w - 0.32, 0.04, off * 1.3), q(-w - 0.04, h * 0.45, off), q(-w + 0.02, h + 0.03, off),
                   q(w - 0.02, h + 0.03, off), q(w + 0.04, h * 0.45, off), q(w + 0.32, 0.04, off * 1.3)]
            for a, b in zip(pts, pts[1:]):
                m.add("rope", lambda bm, a=a, b=b: K.tube(bm, a, b, r, r, sides=6))
            for p in pts[1:-1]:
                m.add("rope", lambda bm, p=p: K.sphere(bm, p, r, segs=6, rings=4))
            for p in (pts[0], pts[-1]):
                m.add("bolt", lambda bm, p=p: _flat_ring(bm, (p[0], 0.02, p[2]), 0.08, 0.035))
                m.add("bolt", lambda bm, p=p: K.disc(bm, (p[0], 0.0, p[2]), (0, 1, 0), (0.12, 0.12, 0.02), segs=8, rings=2))
    # Knots where the ropes cross on the lid, and a loose tail.
    for a in (-0.42, 0.42):
        for b in (-0.42, 0.42):
            m.add("rope", lambda bm, a=a, b=b: K.ellipsoid(bm, (a, h + 0.05, b), (0.075, 0.05, 0.075), segs=8, rings=5))
    m.add("rope", lambda bm: K.tube(bm, (0.42, h + 0.05, -0.42), (0.6, h + 0.02, -0.62), 0.035, 0.025, sides=6))
    m.add("rope", lambda bm: K.tube(bm, (0.6, h + 0.02, -0.62), (0.66, h - 0.35, -w - 0.06), 0.025, 0.02, sides=6))
    node("lashing", root, (0, 0, 0), m)
    finish(root, ao_dist=0.5, ao_floor=0.6, ground=0.0, alone=("lashing",))
    export(root, ARENA_OUT / "crate.glb", False)


def _flat_ring(bm, c, r, w, thick=0.012, sides=16):
    c = Vector(c)
    for j in range(sides):
        a0, a1 = tau * j / sides, tau * (j + 1) / sides
        K.tube(bm, c + Vector((r * cos(a0), 0, r * sin(a0))), c + Vector((r * cos(a1), 0, r * sin(a1))), w / 2, w / 2, sides=4)


# --- The sailor ----------------------------------------------------------------------------

HIPS = Vector((0, 0.46, 0))
NECK = Vector((0, 0.76, 0))


def sailor():
    root = node("Sailor")
    # Body: a round tunic, a white waist tie; short rolled trousers are the legs'.
    m = Mesh()
    m.add("tunic", lambda bm: K.ellipsoid(bm, (0, 0.62, 0.01), (0.2, 0.2, 0.16), segs=16, rings=10))
    m.add("tunic_dark", lambda bm: K.ellipsoid(bm, (0, 0.5, 0.01), (0.19, 0.07, 0.155), segs=16, rings=6))
    m.add("sash_white", lambda bm: K.tube(bm, (0, 0.52, 0.01), (0, 0.565, 0.01), 0.197, 0.2, sides=16))
    m.add("sash_white", lambda bm: K.ribbon(bm, [(0.08, 0.54, -0.16), (0.12, 0.45, -0.18), (0.13, 0.38, -0.17)], [0.06, 0.05, 0.04],
                                            normal_hint=(0, 0, -1), thick=0.015))
    # The crossed collar of the tunic.
    m.add("tunic_dark", lambda bm: K.ribbon(bm, [(-0.09, 0.78, -0.08), (0.0, 0.68, -0.16), (0.08, 0.6, -0.17)], [0.05],
                                            normal_hint=(0, 0.3, -1), thick=0.02))
    body = node("body", root, HIPS, m)
    # Head: big, round, worried; a wispy moustache, and a wide conical straw hat.
    m = Mesh()
    hc = Vector((0, 0.96, 0))
    m.add("skin", lambda bm: K.ellipsoid(bm, hc, (0.2, 0.19, 0.18), segs=16, rings=10))
    for s in (-1, 1):
        m.add("skin", lambda bm, s=s: K.ellipsoid(bm, hc + Vector((s * 0.195, -0.01, 0.01)), (0.035, 0.05, 0.03), segs=8, rings=5))
        m.add("eye", lambda bm, s=s: K.disc(bm, hc + Vector((s * 0.075, 0.02, -0.168)), (s * 0.25, 0.05, -1), (0.05, 0.06, 0.02), segs=10, rings=4))
        m.add("ink", lambda bm, s=s: K.disc(bm, hc + Vector((s * 0.07, 0.03, -0.185)), (s * 0.25, 0.05, -1), (0.022, 0.028, 0.012), segs=8, rings=3))
        # Worried brows, high in the middle.
        m.add("hair", lambda bm, s=s: K.ribbon(bm, [hc + Vector((s * 0.03, 0.115, -0.165)), hc + Vector((s * 0.12, 0.085, -0.158))],
                                               [0.022, 0.016], normal_hint=(0, 0.2, -1), thick=0.012))
        m.add("cheek", lambda bm, s=s: K.disc(bm, hc + Vector((s * 0.12, -0.05, -0.14)), (s * 0.6, 0, -1), (0.035, 0.022, 0.01), segs=8, rings=3))
        # The drooping moustache.
        m.add("hair", lambda bm, s=s: K.ribbon(bm, [hc + Vector((s * 0.01, -0.06, -0.182)), hc + Vector((s * 0.06, -0.075, -0.17)),
                                                   hc + Vector((s * 0.09, -0.14, -0.15))], [0.025, 0.018, 0.006],
                                               normal_hint=(0, 0, -1), thick=0.012))
    m.add("ink", lambda bm: K.disc(bm, hc + Vector((0, -0.1, -0.168)), (0, -0.2, -1), (0.025, 0.03, 0.01), segs=8, rings=3))
    m.add("skin", lambda bm: K.ellipsoid(bm, hc + Vector((0, -0.02, -0.19)), (0.03, 0.028, 0.025), segs=8, rings=5))
    # The douli: a shallow cone with a darker rim and band, its chin cord.
    top = hc + Vector((0, 0.35, 0))
    m.add("straw", lambda bm: _cone(bm, top, hc + Vector((0, 0.13, 0)), 0.39, 16))
    m.add("hair", lambda bm: K.tube(bm, hc + Vector((0, 0.122, 0)), hc + Vector((0, 0.15, 0)), 0.405, 0.395, sides=16))
    m.add("tunic", lambda bm: _cone_band(bm, top, hc + Vector((0, 0.13, 0)), 0.39, 0.42, 0.68, 16))
    m.add("straw_dark", lambda bm: _cone_band(bm, top, hc + Vector((0, 0.13, 0)), 0.39, 0.86, 0.93, 16))
    m.add("straw_dark", lambda bm: K.sphere(bm, top + Vector((0, 0.01, 0)), 0.03, segs=6, rings=4))
    for s in (-1, 1):
        m.add("cord", lambda bm, s=s: K.tube(bm, hc + Vector((s * 0.17, 0.1, 0)), hc + Vector((0, -0.19, -0.04)), 0.008, 0.008, sides=4))
    node("head", body, NECK, m)
    # Arms: a sleeve each and a round hand, hanging.
    for s, side in ((-1, "l"), (1, "r")):
        sh = Vector((s * 0.17, 0.72, 0.0))
        m = Mesh()
        m.add("tunic", lambda bm, sh=sh, s=s: K.tube(bm, sh, sh + Vector((s * 0.06, -0.27, -0.01)), 0.07, 0.065, sides=8))
        m.add("tunic", lambda bm, sh=sh: K.sphere(bm, sh, 0.07, segs=8, rings=6))
        m.add("skin", lambda bm, sh=sh, s=s: K.sphere(bm, sh + Vector((s * 0.07, -0.33, -0.01)), 0.06, segs=10, rings=6))
        node(f"arm_{side}", body, sh, m)
    # Legs: rolled trousers, bare shins and feet.
    for s, side in ((-1, "l"), (1, "r")):
        hip = Vector((s * 0.09, 0.48, 0))
        m = Mesh()
        m.add("trousers", lambda bm, hip=hip, s=s: K.tube(bm, hip, Vector((s * 0.1, 0.2, 0)), 0.085, 0.08, sides=8))
        m.add("trousers", lambda bm, s=s: K.tube(bm, (s * 0.1, 0.22, 0), (s * 0.1, 0.17, 0), 0.09, 0.09, sides=8))
        m.add("skin", lambda bm, s=s: K.tube(bm, (s * 0.1, 0.2, 0), (s * 0.1, 0.05, 0), 0.045, 0.04, sides=6))
        m.add("skin", lambda bm, s=s: K.ellipsoid(bm, (s * 0.1, 0.035, -0.04), (0.055, 0.035, 0.09), segs=8, rings=5))
        node(f"leg_{side}", body, hip, m)
    parts_ = [o for o in tree(root) if o is not root]

    def squash(v):
        return (1 - 0.5 * v, 1 + v, 1 - 0.5 * v)

    def cower(t):
        # Sat down small, hands clamped on the hat, shaking; once a loop it dares a peek up from
        # under the brim, sees too much, and ducks back lower still.
        tr = wave(t, 8)
        peek = seg(t, 0.3, 0.42) - seg(t, 0.56, 0.62)
        duck = seg(t, 0.56, 0.66) - seg(t, 0.8, 1.0)
        shake = 1 - 0.7 * peek
        p = {"body": P((0.01 * tr * shake, -0.24 - 0.03 * duck + 0.02 * peek, 0.04), (-18 - 8 * duck + 5 * peek, 0, 2.5 * wave(t, 8, 0.3) * shake),
                       squash(-0.1 * duck + 0.04 * peek)),
             "head": P((0, -0.02 * duck, 0), (18 + 16 * peek - 10 * duck, 14 * peek * wave(t, 2), 0)),
             "arm_l": P(rot=(150 - 6 * peek, 0, 32 + 4 * tr * shake)), "arm_r": P(rot=(150 - 6 * peek, 0, -32 - 4 * tr * shake)),
             "leg_l": P(rot=(80, 0, -10 + 5 * wave(t, 8, 0.2) * shake)), "leg_r": P(rot=(80, 0, 10 - 5 * wave(t, 8, 0.7) * shake))}
        return p

    def flee(t):
        # Running for its life: a long bounding stride, leaning into it, both arms flailing
        # overhead out of step, the head thrown back over its shoulder, the hat bouncing behind.
        w = wave(t)
        stride = abs(wave(t, 1, 0.25))             # 1 at each push-off
        p = {"body": P((0, 0.07 * stride, 0), (-20 + 5 * wave(t, 2), 12 * w, 5 * w), squash(0.1 * (stride - 0.45))),
             "head": P((0, 0.012 * wave(t, 2, -0.2), 0), (4 + 6 * wave(t, 2, -0.2), -40 + 12 * w, 0)),   # looking back in fright
             "arm_l": P(rot=(155 + 30 * wave(t, 2, 0.1), 0, -50 + 22 * w)), "arm_r": P(rot=(155 + 30 * wave(t, 2, 0.6), 0, 50 + 22 * w)),
             "leg_l": P(rot=(-62 * w, 0, -4)), "leg_r": P(rot=(62 * w, 0, 4))}
        return p

    def cheer(t):
        # It is Stunned! A squat, a big star jump (stretched, arms flung wide, head back), a
        # squashy landing and a fist-pump.
        squat = seg(t, 0.0, 0.16) - seg(t, 0.16, 0.3)
        air = sin(pi * seg(t, 0.2, 0.74)) if 0.2 < t < 0.74 else 0.0
        land = seg(t, 0.7, 0.8) - seg(t, 0.8, 1.0)
        fling = seg(t, 0.18, 0.4) - seg(t, 0.62, 0.9)
        p = {"body": P((0, 0.24 * air - 0.05 * squat - 0.04 * land, 0), (6 * air - 6 * squat, 0, 5 * wave(t)),
                       squash(0.14 * air - 0.14 * squat - 0.12 * land)),
             "head": P(rot=(16 * air - 8 * squat, 0, 8 * wave(t))),
             "arm_l": P(rot=(95 + 70 * fling, 0, -30 - 50 * fling - 10 * wave(t, 3) * air)),
             "arm_r": P(rot=(95 + 70 * fling, 0, 30 + 50 * fling + 10 * wave(t, 3, 0.5) * air)),
             "leg_l": P(rot=(-12 * air + 24 * squat + 14 * land, 0, -26 * air)),
             "leg_r": P(rot=(-12 * air + 24 * squat + 14 * land, 0, 26 * air))}
        return p

    finish(root, ao_dist=0.2, ao_floor=0.74, ground=0.0)
    animate(parts_, {"Cower": (24, cower), "Flee": (12, flee), "Cheer": (16, cheer)})
    export(root, ARENA_OUT / "sailor.glb", True)


def _cone_band(bm, apex, base_c, r, u0, u1, sides, lift=0.008):
    """A painted band on a _cone, from u0 to u1 of the way down from the apex to the rim."""
    apex, base_c = Vector(apex), Vector(base_c)
    rows = []
    for u in (u0, u1):
        c = apex.lerp(base_c, u) + Vector((0, lift, 0))
        rows.append([bm.verts.new(c + Vector((r * u * cos(tau * j / sides), 0, r * u * sin(tau * j / sides))))
                     for j in range(sides)])
    for j in range(sides):
        k = (j + 1) % sides
        bm.faces.new((rows[0][k], rows[1][k], rows[1][j], rows[0][j]))


def _cone(bm, apex, base_c, r, sides):
    apex, base_c = Vector(apex), Vector(base_c)
    ring = [bm.verts.new(base_c + Vector((r * cos(tau * j / sides), 0, r * sin(tau * j / sides)))) for j in range(sides)]
    a = bm.verts.new(apex)
    b = bm.verts.new(base_c + Vector((0, 0.03, 0)))
    for j in range(sides):
        k = (j + 1) % sides
        bm.faces.new((a, ring[k], ring[j]))
        bm.faces.new((b, ring[j], ring[k]))


# --- The gull --------------------------------------------------------------------------------

def gull():
    root = node("Gull")
    m = Mesh()
    m.add("gull", lambda bm: K.ellipsoid(bm, (0, 0, 0.02), (0.13, 0.12, 0.3), segs=14, rings=8))
    m.add("gull", lambda bm: K.sphere(bm, (0, 0.1, -0.27), 0.11, segs=12, rings=8))
    m.add("gull_wing", lambda bm: K.ribbon(bm, [(0, 0.06, 0.22), (0, 0.02, 0.42)], [0.2, 0.12], normal_hint=(0, 1, 0), thick=0.03))
    m.add("gull_tip", lambda bm: K.ribbon(bm, [(0, 0.02, 0.4), (0, 0.0, 0.48)], [0.12, 0.04], normal_hint=(0, 1, 0), thick=0.03))
    m.add("beak", lambda bm: K.tube(bm, (0, 0.08, -0.35), (0, 0.06, -0.52), 0.04, 0.012, sides=6))
    m.add("beak_spot", lambda bm: K.sphere(bm, (0, 0.045, -0.46), 0.018, segs=6, rings=4))
    for s in (-1, 1):
        m.add("ink", lambda bm, s=s: K.disc(bm, (s * 0.085, 0.14, -0.32), (s, 0.3, -0.5), (0.024, 0.028, 0.01), segs=8, rings=3))
        m.add("foot", lambda bm, s=s: K.ellipsoid(bm, (s * 0.05, -0.1, 0.2), (0.035, 0.02, 0.08), segs=6, rings=4))
    body = node("body", root, (0, 0, 0), m)
    for s, side in ((-1, "l"), (1, "r")):
        sh = Vector((s * 0.1, 0.05, -0.06))
        m = Mesh()
        # The arm rises to the wrist, the hand droops and sweeps back to a point: a gull's M from the front.
        span = [(0.1, 0.05, -0.06, 0.30), (0.22, 0.10, -0.085, 0.31), (0.34, 0.135, -0.09, 0.29),
                (0.46, 0.135, -0.07, 0.25), (0.56, 0.105, -0.03, 0.21), (0.63, 0.075, 0.015, 0.17)]
        hand = [(0.62, 0.08, 0.01, 0.18), (0.70, 0.05, 0.07, 0.12), (0.77, 0.025, 0.14, 0.07), (0.82, 0.01, 0.2, 0.015)]
        m.add("gull_wing", lambda bm, s=s: K.ribbon(bm, [(s * x, y, z) for x, y, z, _ in span], [w for *_, w in span],
                                                    normal_hint=(0, 1, 0), thick=0.04))
        m.add("gull_tip", lambda bm, s=s: K.ribbon(bm, [(s * x, y, z) for x, y, z, _ in hand], [w for *_, w in hand],
                                                   normal_hint=(0, 1, 0), thick=0.04))
        # A white leading edge so the wing reads as a gull's from below.
        m.add("gull", lambda bm, s=s: K.ribbon(bm, [(s * x, y + 0.006, z - w * 0.37) for x, y, z, w in span[:5]],
                                               [w * 0.3 for *_, w in span[:5]], normal_hint=(0, 1, 0), thick=0.05))
        node(f"wing_{side}", body, sh, m)
    parts_ = [o for o in tree(root) if o is not root]

    def fly(t):
        # Two deep flaps (the body dipping as the wings rise, lifting as they beat down, the wings
        # sweeping back on the upstroke) and a long glide, banking a little, wings held up.
        gone = 1 - seg(t, 0.45, 0.55)
        flap = wave(t, 2) * gone
        sweep = wave(t, 2, 0.25) * gone * seg(t, 0.0, 0.1)
        hold = 12 * seg(t, 0.5, 0.62) * (1 - seg(t, 0.88, 1.0))
        bank = 7 * sin(pi * seg(t, 0.55, 0.95)) if t > 0.55 else 0.0
        a = 46 * flap + hold
        return {"body": P((0, -0.07 * flap, 0), (5 * sweep - 3 * seg(t, 0.5, 0.6) * (1 - seg(t, 0.9, 1.0)), 0, 4 * wave(t) + bank)),
                "wing_l": P(rot=(0, 14 * sweep, -a + 3 * wave(t, 3) * (1 - gone))),
                "wing_r": P(rot=(0, -14 * sweep, a + 3 * wave(t, 3) * (1 - gone)))}

    def scatter(t):
        # Startled: beating hard and climbing, tail down, lurching, each wing a hair out of time.
        a = 68 * wave(t)
        b = 68 * wave(t, 1, 0.06)
        return {"body": P((0.02 * wave(t, 1, 0.3), -0.08 * wave(t), 0), (28 + 8 * wave(t, 1, 0.2), 0, 14 * wave(t, 1, 0.25)),
                          (1, 1 + 0.08 * wave(t, 1, 0.5), 1)),
                "wing_l": P(rot=(0, -14 * wave(t, 1, 0.2), -a)), "wing_r": P(rot=(0, 14 * wave(t, 1, 0.26), b))}

    finish(root, ao_dist=0.25, ao_floor=0.7)
    animate(parts_, {"Fly": (24, fly), "Scatter": (8, scatter)})
    export(root, ARENA_OUT / "gull.glb", True)


# --- The ship lantern --------------------------------------------------------------------------

def lantern():
    root = node("Lantern")
    m = Mesh()
    m.add("cord", lambda bm: K.tube(bm, (0, 0.03, 0), (0, -0.26, 0), 0.018, 0.018, sides=6))
    m.add("lantern_gold", lambda bm: K.tube(bm, (0, 0.06, 0), (0, 0.0, 0), 0.05, 0.05, sides=8))
    c = Vector((0, -0.62, 0))
    # The paper body: a pumpkin of 12 lobes, darker in the seams.
    bm = bmesh.new()
    lobes, segs, rings = 12, 36, 12
    grid = []
    for i in range(rings + 1):
        v = i / rings
        phi = -pi / 2 + pi * v
        row = []
        for j in range(segs):
            th = tau * j / segs
            bulge = 1 - 0.07 * (1 - abs(cos(lobes * th / 2)))
            r = 0.33 * cos(phi) * bulge + 0.09
            y = 0.31 * sin(phi)
            row.append(bm.verts.new(c + Vector((r * cos(th), y, r * sin(th)))))
        grid.append(row)
    for i in range(rings):
        for j in range(segs):
            k = (j + 1) % segs
            f = bm.faces.new((grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]))
            f.material_index = 1 if j % (segs // lobes) == 0 else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m.add_bm(lambda f: ("lantern", "lantern_seam")[f.material_index], bm)
    for y, r in ((-0.31, 0.15), (-0.93, 0.15)):
        m.add("lantern_gold", lambda bm, y=y, r=r: K.tube(bm, (0, y + 0.04, 0), (0, y - 0.04, 0), r, r, sides=14))
        m.add("lantern_gold", lambda bm, y=y, r=r: K.tube(bm, (0, y + 0.05, 0), (0, y - 0.05, 0), r * 0.75, r * 0.75, sides=14))
    # A gold diamond on the front and back, a red one inside it: the shop sign of the junk.
    for s in (-1, 1):
        z = s * 0.415
        m.add("lantern_gold", lambda bm, z=z, s=s: K.disc(bm, c + Vector((0, 0, z)), (0, 0, s), (0.13, 0.13, 0.02), segs=4, rings=2))
        m.add("lantern_seam", lambda bm, z=z, s=s: K.disc(bm, c + Vector((0, 0, z + s * 0.012)), (0, 0, s), (0.075, 0.075, 0.012), segs=4, rings=2))
    # The tassel.
    m.add("lantern_gold", lambda bm: K.sphere(bm, (0, -1.0, 0), 0.045, segs=8, rings=5))
    m.add("lantern", lambda bm: K.tube(bm, (0, -1.02, 0), (0, -1.28, 0), 0.05, 0.08, sides=10))
    node("pivot", root, (0, 0, 0), m)
    finish(root, ao_dist=0.35, ao_floor=0.62)
    export(root, ARENA_OUT / "lantern.glb", False)


# --- The octopus's grab coil and its putter -----------------------------------------------------

def catmull(points, steps):
    """Catmull-Rom through points, `steps` samples per span (octopus.py's)."""
    pts = [Vector(p) for p in points]
    out = []
    for i, a in enumerate(pts[:-1]):
        p, b, q = pts[max(0, i - 1)], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            out.append((2 * a + (-p + b) * t + (2 * p - 5 * a + 4 * b - q) * t * t + (-p + 3 * a - 3 * b + q) * t * t * t) * 0.5)
    out.append(pts[-1])
    return out


def tentacle(m, line, sides=14, suckers=True, sucker_from=0.0, spacing=1.1, tip=True):
    """A tentacle tube through line = [(centre, radius, inner)] (dense samples, Godot space):
    the faces toward `inner` are the paler belly, with suckers in two staggered rows on it.
    The thin end (tip=True: the first sample) is rounded off with a little ball."""
    bm = bmesh.new()
    cols, rings, frames = [], [], []
    for i, (c, r, inner) in enumerate(line):
        a = line[max(i - 1, 0)][0]
        b = line[min(i + 1, len(line) - 1)][0]
        t = (b - a).normalized()
        n = (inner - t * inner.dot(t)).normalized()
        o = t.cross(n).normalized()
        rings.append([bm.verts.new(c + (n * cos(tau * j / sides) + o * sin(tau * j / sides)) * r) for j in range(sides)])
        frames.append((c, r, t, n, o))
    for i in range(len(rings) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            mid = cos(tau * (j + .5) / sides)
            cols.append("octo_belly" if mid > 0.72 else "octo_dark" if mid < -0.9 else "octo_skin")
    for ring, flip in ((rings[0], True), (rings[-1], False)):
        bm.faces.new(list(reversed(ring)) if flip else ring)
        cols.append("octo_skin")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m.add_bm(lambda f: cols[f.index], bm)
    if tip:
        c, r = line[0][0], line[0][1]
        m.add("octo_skin", lambda tb: K.sphere(tb, c, r * 1.02, segs=10, rings=6))
    if suckers:
        total = sum((line[i + 1][0] - line[i][0]).length for i in range(len(line) - 1))
        run, nxt, row = 0.0, sucker_from * total, 0
        for i in range(len(frames) - 1):
            c, r, t, n, o = frames[i]
            run += (frames[i + 1][0] - c).length
            if run < nxt or r < 0.045:
                continue
            ang = 0.4 * (1 if row % 2 else -1)
            d = (n * cos(ang) + o * sin(ang)).normalized()
            rr = r * 0.38
            m.add("octo_sucker", lambda tb, c=c, d=d, r=r, rr=rr: K.disc(tb, c + d * r * 0.97, d, (rr, rr, rr * 0.34), segs=8, rings=4))
            nxt = run + max(0.085, r * spacing)
            row += 1


# Sized for the Fighters as they are in the game (their .glb at scale 1): 1.8 to 2.8 m tall and,
# arms and belly, 1.1 to 2 m across (the mouse, duck, frog and rabbit about 1.2, the bear and
# panda about 1.7). The core is 1.7 m across: it closes round the heavies' bellies and arms;
# for the small Fighters the view may scale the coil (not the stub) down, about 0.7.
WRAP_CLEAR = 0.85       # the clear radius of the coil's core
WRAP_TURNS = 2.25
WRAP_Y = (0.4, 1.5)     # the coil's centreline from the tip (bottom) to where it leaves (top)
WRAP_R = (0.1, 0.26)    # the tentacle's radius at the tip and where it leaves the coil
STUB_LEN = 1.0          # the stub, along its -Z: scale its Z by the distance in metres


def wrap_exit():
    return Vector((-(WRAP_CLEAR + WRAP_R[1]), WRAP_Y[1], 0.0))


def grab_wrap():
    """The coil round a held Fighter: origin on the axis at the Fighter's feet. The coil leaves
    on its -X side heading -Z, where `stub` starts."""
    root = node("GrabWrap")
    m = Mesh()
    line, n = [], 120
    for i in range(n + 1):
        u = i / n
        phi = pi - (1 - u) * WRAP_TURNS * tau          # ends at pi: at (-R, y, 0), heading -Z
        r = WRAP_R[0] + (WRAP_R[1] - WRAP_R[0]) * (1 - (1 - u) ** 1.6)
        # A living coil, not a spring: the turns lean and swell a little, calming toward the exit.
        calm = 1 - seg(u, 0.75, 1.0)
        rc = WRAP_CLEAR + r + 0.05 * sin(3 * phi + 0.7) * calm
        y = WRAP_Y[0] + (WRAP_Y[1] - WRAP_Y[0]) * u + 0.07 * sin(phi + 1.2) * calm
        r *= 1 + 0.08 * sin(5 * phi) * calm
        line.append((Vector((rc * cos(phi), y, rc * sin(phi))), r, Vector((-cos(phi), 0, -sin(phi)))))
    tentacle(m, line, sides=14, spacing=1.05)
    ex = wrap_exit()
    coil = node("coil", root, ex, m, surface="prop_wet")
    # The stub: on along -Z from the exit, a touch thicker toward the octopus; its first part
    # (0.2 m) tucked back inside the coil so no seam opens when the coil squeezes or the stub turns.
    m = Mesh()
    line = []
    for i in range(15):
        u = i / 14
        z = 0.2 - (STUB_LEN + 0.2) * u
        r = WRAP_R[1] * (1 + 0.12 * u)
        line.append((ex + Vector((0, 0, z)), r, Vector((0.35, -1, 0)).normalized()))
    tentacle(m, line, sides=14, spacing=1.0, sucker_from=0.18, tip=False)
    node("stub", root, ex, m, surface="prop_wet")
    finish(root, ao_dist=0.3, ao_floor=0.62)

    def squeeze(t):
        # Tighten (0-0.3), hold with a straining tremble, relax (0.65-1.0). Scaled about the exit,
        # so the coil hauls its catch toward the stub and the stub never moves (the view aims it).
        k = seg(t, 0.0, 0.3) * (1 - seg(t, 0.62, 1.0))
        tremble = k * wave(t, 6) * (1 - seg(t, 0.55, 0.7))
        s = 1 - 0.13 * k - 0.015 * tremble
        return {"coil": P(rot=(1.5 * tremble, 0, -3 * k), scl=(s, 1 + 0.08 * k, s))}

    animate([coil], {"Squeeze": (24, squeeze)})
    export(root, BOSS_OUT / "grab_wrap.glb", True)


PUTTER_LEN = 3.0        # grip top to the sole (the iron is 3.1)
PUTTER_BLADE = (1.25, 0.3, 0.44)   # toe length (along -X), height, depth (m): deep, to read from above


def putter():
    """Built in golf_club's frame (butt at the origin, shaft along -Z, face -Y, toe +X), then
    stood up: shaft along -Y, the face toward -Z, the toe toward -X."""
    L = PUTTER_LEN
    tl, th, td = PUTTER_BLADE
    parts = defaultdict(bmesh.new)
    # A fat pistol grip, its wrap ridges, the gold ferrule, the silver shaft with two step rings.
    K.lathe(parts["grip"], 0.0, -0.85, lambda t: 0.13 - 0.03 * t, sides=12, rings=3)
    K.lathe(parts["grip"], 0.02, 0.0, lambda t: 0.1 + 0.03 * t, sides=12, rings=1)
    for k in range(5):
        z = -0.1 - 0.15 * k
        K.lathe(parts["grip_wrap"], z, z - 0.06, lambda t, k=k: 0.133 - 0.006 * k, sides=12, rings=1)
    K.lathe(parts["ferrule"], -0.83, -0.94, lambda t: 0.1, sides=12, rings=1)
    K.lathe(parts["shaft"], -0.9, -L + th + 0.18, lambda t: 0.085 - 0.015 * t, sides=10, rings=4)
    for z in (-1.45, -1.95):
        K.lathe(parts["shaft"], z, z - 0.05, lambda t: 0.09, sides=10, rings=1)
    # A plumber's neck: a gold collar, then the hosel jogs forward and down to the heel.
    nz = -L + th + 0.18
    K.lathe(parts["ferrule"], nz + 0.06, nz - 0.03, lambda t: 0.09, sides=12, rings=1)
    K.tube(parts["iron"], (0, 0, nz), (0.0, -0.07, nz - 0.07), 0.07, 0.07, sides=10)
    K.sphere(parts["iron"], (0.0, -0.07, nz - 0.07), 0.07, segs=10, rings=6)
    K.tube(parts["iron"], (0.0, -0.07, nz - 0.07), (0.1, -0.07, -L + th - 0.02), 0.07, 0.065, sides=10)
    # The blade: a chunky bevelled slab, the heel at the shaft, out to the toe; a flange behind
    # the sole, a dark face insert, a dark sight line across the top (the aim line, face to back) and a gold badge on the back.
    x0 = -0.12
    cx, cz = x0 + tl / 2, -L + th / 2
    blade = parts["iron"]
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0, matrix=Matrix.Translation((cx, 0, cz)) @ Matrix.Diagonal((tl, td, th, 1)))
    bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=0.045, segments=2, affect="EDGES", profile=0.5)
    me = bpy.data.meshes.new("_t")
    tmp.to_mesh(me)
    tmp.free()
    blade.from_mesh(me)
    bpy.data.meshes.remove(me)
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0, matrix=Matrix.Translation((cx, td / 2 + 0.05, -L + 0.08)) @ Matrix.Diagonal((tl * 0.86, 0.2, 0.15, 1)))
    bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=0.04, segments=2, affect="EDGES", profile=0.5)
    me = bpy.data.meshes.new("_t")
    tmp.to_mesh(me)
    tmp.free()
    blade.from_mesh(me)
    bpy.data.meshes.remove(me)
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0, matrix=Matrix.Translation((cx, -td / 2 - 0.005, cz)) @ Matrix.Diagonal((tl * 0.8, 0.02, th * 0.6, 1)))
    me = bpy.data.meshes.new("_t")
    tmp.to_mesh(me)
    tmp.free()
    parts["putter_dark"].from_mesh(me)
    bpy.data.meshes.remove(me)
    K.tube(parts["putter_dark"], (cx, -td / 2 + 0.07, -L + th + 0.004), (cx, td / 2 - 0.07, -L + th + 0.004), 0.035, 0.035, sides=6)
    K.disc(parts["ferrule"], (cx + 0.15, td / 2 + 0.005, cz + 0.04), (0, 1, 0), (0.09, 0.07, 0.02), segs=10, rings=3)
    # Stand it up: -Z -> -Y (shaft), -Y -> -Z (face), +X -> -X (toe).
    stand = Matrix.Rotation(pi, 4, "Y") @ Matrix.Rotation(-pi / 2, 4, "X")
    root = node("Putter")
    m = Mesh()
    for colour, bm in parts.items():
        bm.transform(stand)
        m.add_bm(lambda f, colour=colour: colour, bm)
    club = node("putter", root, (0, 0, 0), m, surface="prop_steel")
    # The octopus's tentacle tip, coming down from above and wound round the grip, a curl at its
    # end. Its own node: hide it when the octopus's own arm holds the putter.
    m = Mesh()
    pts = [Vector((0.42, 0.95, 0.30)), Vector((0.3, 0.45, 0.2))]
    turns, n = 1.6, 60
    for i in range(n + 1):
        u = i / n
        phi = 0.6 - u * turns * tau
        y = -0.06 - 0.6 * u
        r = 0.105 - 0.055 * u
        rc = 0.13 - 0.03 * (-y / 0.85) + r - 0.012
        pts.append(Vector((rc * cos(phi), y, rc * sin(phi))))
    line = []
    # The lead-in eases into the helix: drop the helix's first samples so the arm can curve in.
    pts = pts[:2] + pts[6:]
    dense = [Vector(p) for p in catmull(pts[:4], 8)[:-1]] + pts[3:]
    for i, p in enumerate(dense):
        u = i / (len(dense) - 1)
        r = 0.12 * (1 - u) + 0.05 * u
        h = Vector((-p.x, 0, -p.z))
        inner = h.normalized() if h.length > 0.05 else Vector((0, 0, -1))
        line.append((p, r, inner))
    line.reverse()                       # the thin tip first
    tentacle(m, line, sides=12, spacing=1.2)
    node("tip", club, (0, 0, 0), m, surface="prop_wet")
    finish(root, ao_dist=0.25, ao_floor=0.65, alone=("tip",))

    def putt(t):
        # Address, a slow smooth take-back, an accelerating stroke through the ball (impact at
        # frame 17 = 0.71 s), a held follow-through, then it eases back to address.
        f = t * 30
        if f <= 12:
            a = -16 * ease(f / 12)
        elif f <= 21:
            u = (f - 12) / 9
            a = -16 + 38 * u * u * (1.6 - 0.6 * u)     # ~0 at f 17, +22 at f 21, still moving
        elif f <= 24:
            a = 22 - 3 * ease((f - 21) / 3)
        else:
            a = 19 * (1 - ease((f - 24) / 6))
        return {"putter": P(rot=(a, 0, 0))}

    animate([club], {"Putt": (30, putt)})
    export(root, BOSS_OUT / "putter.glb", True)


BUILD = {"grab_wrap": grab_wrap, "putter": putter, "crab": crab, "barrel": barrel, "tee": tee, "crate": crate, "sailor": sailor, "gull": gull, "lantern": lantern}
for name in (WANT or list(BUILD)):
    K.reset()
    K.clear_mats()
    scene = bpy.context.scene
    scene.render.fps = FPS
    M = {k: K.mat(k, h, r) for k, (h, r) in PALETTE.items()}
    BUILD[name]()
    if SAVE_BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"octopus_props_{name}.blend"))
