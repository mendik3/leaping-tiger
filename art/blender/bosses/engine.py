"""Build the Engine's bronze cabinet and game export.

Model coordinates are Godot metres. The console faces +Z, toward the default
match camera. Its display and moving armillary rings are driven by BossView.
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

K.reset()

palette = {
    "Basalt": ("18282b", 0.66, 0.11),
    "Black bronze": ("354745", 0.42, 0.53),
    "Hammered bronze": ("a9713d", 0.44, 0.62),
    "Brass edges": ("dab274", 0.33, 0.68),
    "Cinnabar": ("963b2a", 0.39, 0.12),
    "Ceramic jade": ("407467", 0.32, 0.18),
    "Cracked clay": ("65302d", 0.58, 0.05),
    "Ivory porcelain": ("d7c6a9", 0.38, 0.04),
    "Circuit glass": ("1b4e43", 0.29, 0.26),
    "Jade light": ("4cc49c", 0.24, 0.0),
}
materials = {}
for name, (color, roughness, metallic) in palette.items():
    material = K.mat(name, color, roughness)
    material.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = metallic
    materials[name] = material


def rounded(name, material, pos, dimensions, bevel=0.07, tilt=0):
    """Bevel a panel in its own axes so the trim stays sharp under match lights."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=K.to_b(pos))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions[0], dimensions[2], dimensions[1]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler.x = radians(tilt)
    obj.data.materials.append(materials[material])
    modifier = obj.modifiers.new("Rounded casting edges", "BEVEL")
    modifier.width = bevel
    modifier.segments = 3
    normal = obj.modifiers.new("Weighted cast normals", "WEIGHTED_NORMAL")
    normal.keep_sharp = True
    return obj


def disc(name, material, y, height, bottom, top, z=0.0, x=0.0, sides=8):
    bm = bmesh.new()
    K.lathe(bm, y, y + height, lambda t: bottom + (top - bottom) * t,
            sides=sides, rings=2)
    for vert in bm.verts:
        u, v, w = vert.co
        vert.co = (x + u, w, z - v)
    return K.obj_from_bm(name, bm, materials[material])


def orb(name, material, pos, radius):
    bm = bmesh.new()
    K.ellipsoid(bm, pos, radius, segs=20, rings=12)
    return K.obj_from_bm(name, bm, materials[material])


def casing():
    # The low, broad foundation carries an octagonal pressure drum.
    for name, material, y, height, bottom, top in [
        ("Stone foundation", "Basalt", 0.00, 0.18, 1.65, 1.63),
        ("Copper footing", "Hammered bronze", 0.18, 0.11, 1.64, 1.48),
        ("Lower lacquer collar", "Cinnabar", 0.28, 0.26, 1.48, 1.42),
        ("Casting shell", "Black bronze", 0.54, 1.66, 1.42, 1.32),
        ("Crown plate", "Hammered bronze", 2.17, 0.11, 1.34, 1.27),
        ("Upper jade collar", "Ceramic jade", 2.28, 0.22, 1.26, 1.12),
        ("Instrument bed", "Basalt", 2.49, 0.14, 1.12, 0.86),
    ]:
        disc(name, material, y, height, bottom, top)
    # Ribbed bronze castings set against the much simpler dark drum.
    for i in range(8):
        angle = pi * (i + 0.5) / 4
        x, z = 1.24 * sin(angle), 1.24 * cos(angle)
        rib = rounded("Vented structural rib", "Hammered bronze", (x, 1.22, z), (0.25, 1.47, 0.26))
        rib.rotation_euler.z = angle
        for y in (0.72, 1.73):
            orb("Rivet head", "Brass edges", (x * 1.10, y, z * 1.10), (0.071,) * 3)
    for y in (0.62, 1.38, 2.05):
        disc("Engraved retaining band", "Hammered bronze", y, 0.06, 1.44 - (y-0.62)*0.065, 1.42 - (y-0.62)*0.065)


def console():
    # Sloped terminal glass faces both players and the high gameplay camera.
    front = 0.265
    for name, material, pos, size, bevel in [
        ("Console backing", "Cinnabar", (0, 1.61, 1.00), (2.47, 1.29, 0.39), 0.14),
        ("Screen bezel", "Hammered bronze", (0, 1.69, 1.24), (2.26, 1.10, 0.20), 0.12),
        ("Inset terminal gasket", "Basalt", (0, 1.74, 1.35), (2.06, 0.91, 0.115), 0.10),
        ("Green glass", "Circuit glass", (0, 1.78, 1.409), (1.87, 0.75, 0.06), 0.095),
    ]:
        x, y, z = pos
        rounded(name, material, (x, y, z + front), size, bevel, -37)
    mount = bpy.data.objects.new("ScreenMount", None)
    bpy.context.collection.objects.link(mount)
    mount.location = K.to_b((0, 1.78, 1.409 + front))
    mount.rotation_euler.x = radians(-37)
    for side in (-1, 1):
        rounded("Console mounting bracket", "Black bronze", (side * 0.74, 1.18, 1.31),
                (0.32, 0.51, 0.66), 0.07, -23)
    rounded("Keyboard shelf", "Hammered bronze", (0, 0.91, 1.38 + front), (1.92, 0.18, 0.56), 0.09)
    rounded("Keyboard tray", "Black bronze", (0, 1.008, 1.40 + front), (1.69, 0.06, 0.43), 0.025)
    for row in range(2):
        for key in range(9):
            color = "Cracked clay" if key in (0, 8) else "Ivory porcelain"
            rounded("Porcelain key", color,
                    ((key-4)*0.171 + (row-.5)*0.026, 1.065, 1.30 + front + row*0.16),
                    (0.135, 0.071, 0.116), 0.025)


def insulators():
    for side in (-1, 1):
        for name, material, y, height, bottom, top in [
            ("Bushing foot", "Black bronze", 0.46, 0.18, 0.42, 0.38),
            ("Copper post", "Hammered bronze", 0.62, 1.68, 0.26, 0.22),
            ("Cap bracket", "Cinnabar", 2.30, 0.22, 0.34, 0.28),
            ("Upper bushing", "Brass edges", 2.51, 0.12, 0.27, 0.24),
        ]:
            disc(name, material, y, height, bottom, top, x=side*1.63, z=-0.13)
        for i in range(5):
            y = 0.91 + 0.24 * i
            disc("Porcelain insulator", "Ceramic jade", y, 0.13, 0.356, 0.31,
                 x=side*1.63, z=-0.13, sides=12)
        orb("Cast bronze electrode", "Hammered bronze", (side*1.63, 2.73, -0.13), (0.23, 0.19, 0.23))
        for i in range(2):
            orb("Carved rivet", "Brass edges", (side*1.03, 1.44+i*0.48, 1.15), (0.063,) * 3)


def armillary():
    """The core and concentric bands remain independently movable in Godot."""
    disc("Armillary pedestal", "Black bronze", 2.45, 0.52, 0.71, 0.48, z=-0.21)
    disc("Pedestal cap", "Hammered bronze", 2.89, 0.085, 0.54, 0.49, z=-0.21)
    crown = bpy.data.objects.new("Armillary", None)
    bpy.context.collection.objects.link(crown)
    crown.location = K.to_b((0, 3.50, -0.21))
    light_shader = materials["Jade light"].node_tree.nodes["Principled BSDF"]
    light_shader.inputs["Emission Color"].default_value = (0.10, 0.62, 0.38, 1)
    light_shader.inputs["Emission Strength"].default_value = 1.1
    core = orb("Resonant jade core", "Jade light", (0, 0, 0), (0.46,) * 3)
    core.parent = crown
    for i in range(3):
        radius = 0.58 + i * 0.168
        bpy.ops.mesh.primitive_torus_add(major_segments=64, minor_segments=10,
                                         major_radius=radius, minor_radius=0.052 - i * 0.006)
        band = bpy.context.object
        band.name = f"ArmillaryBand{i + 1}"
        band.parent = crown
        band.location = (0.0, 0.0, 0.0)
        band.rotation_euler = (0.42 + i * 0.54, 0.16 - i * 0.24, i * 1.17)
        band.data.materials.append(materials["Brass edges"] if i == 1 else materials["Hammered bronze"])
        band.data.shade_smooth()
        for j in range(4):
            angle = j * pi / 2 + i * 0.33
            cap = orb("Band retainer", "Ceramic jade", (radius*cos(angle), 0, radius*sin(angle)),
                      (0.085, 0.061, 0.085))
            cap.parent = band


casing()
console()
insulators()
armillary()

assets = HERE.parents[2] / "assets" / "bosses"
bpy.ops.export_scene.gltf(filepath=str(assets / "engine.glb"), export_format="GLB",
                          export_animations=False, export_texcoords=False, export_tangents=False,
                          export_cameras=False, export_lights=False)
bpy.ops.object.select_all(action="DESELECT")
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            view = area.spaces.active
            view.shading.color_type = "MATERIAL"
            view.overlay.show_overlays = False
            view.region_3d.view_distance = 7.8
            view.region_3d.view_location = K.to_b((0, 2.10, 0))
            view.region_3d.view_rotation = K.to_b((3.5, 3.2, 5.1)).to_track_quat("Z", "Y")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "engine.blend"), compress=True)
