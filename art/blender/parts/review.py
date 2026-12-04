"""Review renders for the outfit-detail and Club builds: headless EEVEE with the kit's
flat studio light and ink outline, a label on every panel, and contact sheets
composed with numpy (no PIL needed).

Per fighter, into <dir>:
  <animal>_club.png       the Club turnaround (side, top, 3/4, grip, far end; the
                          duck's canopy open too)
  <animal>_closeup.png    accessory close-ups, and the accessories alone
  <animal>_on_body.png    the accessories on a stand-in of today's code model
                          (front, 3/4, side, back, top), and that stand-in bare
  <animal>_match.png      at the match camera's real distance and lens, four facings,
                          the pixels it actually gets blown up 3x
  panels/                 every panel on its own
"""

import math
import os

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

import acc_kit as A

K = A.K
BG = (0.95, 0.92, 0.86, 1.0)
CAMERA_POS = (0, 17, 13)    # client.gd CAMERA_POS
CAMERA_LOOK = (0, 0, 0.5)   # client.gd CAMERA_LOOK
CAMERA_FOV = 50.0           # vertical, Godot's default keep-height


# --- Rendering ---------------------------------------------------------------------

_label = None


def label_obj(cam):
    global _label
    if _label is None:
        cu = bpy.data.curves.new("label", "FONT")
        cu.body = ""
        ob = bpy.data.objects.new("label", cu)
        bpy.context.scene.collection.objects.link(ob)
        m = bpy.data.materials.new("_label")
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (0.05, 0.035, 0.03, 1)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(em.outputs[0], out.inputs[0])
        cu.materials.append(m)
        ob.parent = cam
        _label = ob
    return _label


def _set_label(cam, text):
    ob = label_obj(cam)
    ob.data.body = text
    sc = bpy.context.scene
    rx, ry = sc.render.resolution_x, sc.render.resolution_y
    d = 0.5
    if cam.data.type == "ORTHO":
        span = cam.data.ortho_scale * 0.5
    else:
        span = d * math.tan(cam.data.angle * 0.5)
    if rx >= ry:
        hw, hh = span, span * ry / rx
    else:
        hh, hw = span, span * rx / ry
    if cam.data.type == "ORTHO":
        d = cam.data.clip_start + 0.05
    ob.location = (-hw * 0.95, hh * 0.86, -d)
    ob.rotation_euler = (0, 0, 0)
    size = hh * 0.075 if rx >= ry else hw * 0.06
    ob.scale = (size, size, size)
    ob.hide_render = not text
    # A pale plate behind the text so it reads on dark parts too.
    bpy.context.view_layer.update()
    plate = _plate(cam)
    w, h = ob.dimensions.x, ob.dimensions.y
    pad = size * 0.35
    plate.location = (ob.location.x - pad + (w + 2 * pad) * 0.5, ob.location.y + size * 0.3, ob.location.z - 0.001)
    plate.scale = ((w + 2 * pad) * 0.5, (size * 1.35) * 0.5, 1)
    plate.hide_render = not text


_plate_ob = None


def _plate(cam):
    global _plate_ob
    if _plate_ob is None:
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=1.0)
        me = bpy.data.meshes.new("_plate")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("_plate", me)
        bpy.context.scene.collection.objects.link(ob)
        m = bpy.data.materials.new("_plate")
        m.use_nodes = True
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (0.93, 0.88, 0.78, 1)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(em.outputs[0], out.inputs[0])
        me.materials.append(m)
        ob.parent = cam
        _plate_ob = ob
    return _plate_ob


def shoot(cam, path, target, yaw, pitch, dist, text, res=(900, 1000), lens=60.0, ortho=None):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    tg = K.to_b(K.gv(target))
    y, p = math.radians(yaw), math.radians(pitch)
    off = Vector((math.sin(y) * math.cos(p), math.sin(p), -math.cos(y) * math.cos(p))) * dist
    cam.location = tg + K.to_b(off)
    up = "Y"
    cam.rotation_euler = (tg - cam.location).to_track_quat("-Z", up).to_euler()
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = "PERSP"
        cam.data.sensor_fit = "AUTO"
        cam.data.lens = lens
    bpy.context.view_layer.update()
    _set_label(cam, text)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"[review] {path}")
    return path


def show(root, on):
    for o in [root] + list(root.children_recursive):
        o.hide_render = not on


# --- Images ----------------------------------------------------------------------

def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)


def save(arr, path):
    h, w, _ = arr.shape
    img = bpy.data.images.new("_out", w, h, alpha=False)
    img.pixels.foreach_set(np.ascontiguousarray(arr, np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[review] sheet {path}")


def sheet(rows, path, gap=12):
    """rows: lists of image paths (or arrays); composes them top to bottom."""
    imgs = [[load(p) if isinstance(p, str) else p for p in row] for row in rows]
    widths = [sum(i.shape[1] for i in row) + gap * (len(row) + 1) for row in imgs]
    heights = [max(i.shape[0] for i in row) for row in imgs]
    W = max(widths)
    Hh = sum(heights) + gap * (len(rows) + 1)
    out = np.empty((Hh, W, 4), np.float32)
    out[:] = (0.82, 0.78, 0.7, 1.0)
    y = Hh - gap  # rows are bottom-up in Blender's pixel order
    for row, hgt in zip(imgs, heights):
        y -= hgt
        x = gap
        for im in row:
            h, w, _ = im.shape
            out[y + (hgt - h):y + hgt, x:x + w] = im
            x += w + gap
        y -= gap
    save(out, path)
    return out


def scale_to(arr, w):
    """Nearest-neighbour resize to width w (thumbnails for the index)."""
    h0, w0, _ = arr.shape
    h = int(round(h0 * w / w0))
    ys = (np.arange(h) * h0 / h).astype(int)
    xs = (np.arange(w) * w0 / w).astype(int)
    return arr[ys][:, xs]


# --- Scenes ----------------------------------------------------------------------

def floor():
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=64, radius=9.0)
    me = bpy.data.meshes.new("floor")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("floor", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("_floor")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.58, 0.37, 0.15, 1)  # #c9a46a, the arena top
    b.inputs["Roughness"].default_value = 0.9
    me.materials.append(m)
    ob.hide_render = True
    return ob


def match_cam(cam):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
    cam.data.type = "PERSP"
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 24.0
    cam.data.lens = 12.0 / math.tan(math.radians(CAMERA_FOV) * 0.5)
    cam.location = K.to_b(K.gv(CAMERA_POS))
    cam.rotation_euler = (K.to_b(K.gv(CAMERA_LOOK)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()


def pixel_of(cam, p_g):
    sc = bpy.context.scene
    v = world_to_camera_view(sc, cam, K.to_b(K.gv(p_g)))
    return v.x * sc.render.resolution_x, v.y * sc.render.resolution_y


def crop(arr, cx, cy, w, h):
    H_, W_, _ = arr.shape
    x0 = int(max(0, min(W_ - w, cx - w / 2)))
    y0 = int(max(0, min(H_ - h, cy - h / 2)))
    return arr[y0:y0 + h, x0:x0 + w]


def blow_up(arr, k):
    return np.repeat(np.repeat(arr, k, axis=0), k, axis=1)


# --- The sheets for one fighter ------------------------------------------------------------

def render_all(spec, built, man, outdir):
    os.makedirs(os.path.join(outdir, "panels"), exist_ok=True)
    pdir = os.path.join(outdir, "panels")
    an = spec.ANIMAL
    title = spec.TITLE
    body, club, proxy = built["body"], built["club"], built["proxy"]
    cam = K.render_setup((900, 1000))
    fl = floor()
    top = spec.TOP
    tgt = (0, top * 0.48, 0)

    # The open canopy (duck) is hidden at rest, as in the game.
    canopy = [o for o in club.children_recursive if o.name.startswith("canopy")]
    furled = [o for o in club.children_recursive if o.name.startswith("furled")]
    for c in canopy:
        show(c, False)

    # 1. On the code-model stand-in.
    A.place(club, *spec.HELD)
    on = []
    for name, yaw, pitch, dist in (("front", 0, 8, 6.2), ("3/4", 38, 16, 6.2), ("side", 90, 8, 6.2),
                                   ("back", 180, 14, 6.2), ("top", 20, 62, 7.0)):
        p = os.path.join(pdir, f"{an}_body_{name.replace('/', '')}.png")
        on.append(shoot(cam, p, tgt, yaw, pitch, dist, f"{title}: on the code model - {name}"))
    show(body, False)
    show(club, False)
    p = os.path.join(pdir, f"{an}_body_bare.png")
    on.append(shoot(cam, p, tgt, 38, 16, 6.2, f"{title}: code-model stand-in, bare"))
    show(body, True)
    show(club, True)
    for c in canopy:
        show(c, False)
    sheet([on[:3], on[3:]], os.path.join(outdir, f"{an}_on_body.png"))

    # 2. Close-ups.
    show(club, False)
    cl = []
    for lbl, target, yaw, pitch, dist in spec.CLOSEUPS:
        p = os.path.join(pdir, f"{an}_close_{len(cl)}.png")
        cl.append(shoot(cam, p, target, yaw, pitch, dist, f"{title}: {lbl}", res=(800, 800), lens=70))
    show(proxy, False)
    show(club, False)
    for lbl, yaw in (("accessories alone, front 3/4", 35), ("accessories alone, back 3/4", 150)):
        p = os.path.join(pdir, f"{an}_close_{len(cl)}.png")
        cl.append(shoot(cam, p, tgt, yaw, 14, 6.0, f"{title}: {lbl}", res=(800, 800), lens=60))
    show(proxy, True)
    show(club, True)
    for c in canopy:
        show(c, False)
    per = 3 if len(cl) <= 6 else 4
    sheet([cl[i:i + per] for i in range(0, len(cl), per)], os.path.join(outdir, f"{an}_closeup.png"))

    # 3. The Club turnaround, alone at the origin.
    A.place(club, (0, 0, 0), (0, 0, 0))
    show(body, False)
    show(proxy, False)
    reach = A.REACH
    mid = (0, 0, -reach * 0.5 + 0.05)
    cs = []
    res = (1200, 700)
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_side.png"), mid, 90, 0, 6, f"{title} Club: side, reach {reach} m",
                    res, ortho=reach * 1.3))
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_top.png"), mid, 0.01, 89.9, 6, f"{title} Club: top", res,
                    ortho=reach * 1.3))
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_34.png"), mid, 40, 24, 4.2, f"{title} Club: 3/4", res, lens=50))
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_grip.png"), spec.CLUB_GRIP_VIEW, 120, 28, 1.3,
                    f"{title} Club: grip (origin) end", res, lens=50))
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_far.png"), spec.CLUB_FAR_VIEW, -35, 30, 1.5,
                    f"{title} Club: far end", res, lens=50))
    cs.append(shoot(cam, os.path.join(pdir, f"{an}_club_under.png"), mid, 200, -30, 4.2, f"{title} Club: from below",
                    res, lens=50))
    rows = [cs[:3], cs[3:]]
    if canopy:
        for c in canopy:
            show(c, True)
        for f in furled:
            show(f, False)
        cz = (0, 0, -reach + 0.35)
        op = [shoot(cam, os.path.join(pdir, f"{an}_canopy_34.png"), cz, 40, 30, 4.4, f"{title}: canopy open (Umbrella Glide), 3/4", res, lens=50),
              shoot(cam, os.path.join(pdir, f"{an}_canopy_top.png"), (0, 0, -reach + 0.3), 0, 2, 4.4,
                    f"{title}: canopy open, from its top (what the match camera sees)", res, lens=50),
              shoot(cam, os.path.join(pdir, f"{an}_canopy_under.png"), (0, 0, -reach + 0.3), 180, -8, 3.6,
                    f"{title}: canopy open, underneath (ribs, stretchers)", res, lens=50)]
        rows.append(op)
        for c in canopy:
            show(c, False)
        for f in furled:
            show(f, True)
    sheet(rows, os.path.join(outdir, f"{an}_club.png"))
    show(body, True)
    show(proxy, True)

    # 4. The match camera: real distance and lens, four facings, then the canopy open.
    rig = bpy.data.objects.new("_fighter", None)
    bpy.context.scene.collection.objects.link(rig)
    for r in (body, proxy, club):
        r.parent = rig
    A.place(club, *spec.HELD)
    fl.hide_render = False
    bpy.context.scene.view_settings.exposure = -0.6  # the sun-lit floor otherwise washes it out
    match_cam(cam)
    _label.hide_render = True
    _plate_ob.hide_render = True
    full = None
    crops = []
    for name, yaw in (("facing the camera", 180), ("facing away", 0), ("facing left", 90), ("facing right", -90)):
        A.place(rig, (0, 0, 0), (0, math.radians(yaw), 0))
        p = os.path.join(pdir, f"{an}_match_{len(crops)}.png")
        bpy.context.scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        img = load(p)
        if full is None:
            full = img
        cx, cy = pixel_of(cam, (0, top * 0.5, 0))
        crops.append(blow_up(crop(img, cx, cy, 150, 170), 3))
    rows = [crops]
    if canopy:
        for c in canopy:
            show(c, True)
        for f in furled:
            show(f, False)
        A.place(club, spec.GLIDE[0], spec.GLIDE[1])
        out = []
        for yaw in (180, 0):
            A.place(rig, (0, 0, 0), (0, math.radians(yaw), 0))
            p = os.path.join(pdir, f"{an}_match_glide_{yaw}.png")
            bpy.context.scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            img = load(p)
            cx, cy = pixel_of(cam, (0, top * 0.6, 0))
            out.append(blow_up(crop(img, cx, cy, 150, 170), 3))
        rows.append(out)
    # The whole frame at half size, for the sense of scale.
    small = scale_to(full, 960)
    sheet(rows + [[small]], os.path.join(outdir, f"{an}_match.png"))
    print(f"[review] {an}: match crops are 150x170 px of a 1920x1080 frame, shown 3x")
