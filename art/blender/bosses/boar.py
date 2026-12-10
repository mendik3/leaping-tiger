"""Rebuild the Bamboo Grove boar: blender -b --python art/blender/bosses/boar.py

All sculpt coordinates use the game's metres, Y up, nose along -Z. The
armature animates in place so the server can own the charge's trajectory.
"""
from collections import defaultdict
from math import cos, radians, sin, tau
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import tiger_kit as K

K.reset()
scene = bpy.context.scene
scene.render.fps = 24
palette = {
    "chestnut": "885241", "umber": "50343a", "bristle": "433039",
    "copper": "b47652", "flax": "dfab73", "leather": "ba7765",
    "horn": "302830", "ivory": "fff0c8", "amber": "d59531",
    "cream": "fff7dd", "ink": "251f29",
}
materials = {key: K.mat(key, value) for key, value in palette.items()}
meshes = defaultdict(bmesh.new)
joints = {}


def joint(name, centre, parent=None):
    joints[name] = (centre, parent)


def oval(bone, colour, centre, radius, rotation=(0, 0, 0)):
    K.ellipsoid(meshes[bone, colour], centre, radius,
                tuple(radians(a) for a in rotation), segs=16, rings=10)


def sweep(bone, colour, sections, across=(1, 0, 0), sides=12, steps=3):
    """Sculpt a solid through (x,y,z,half-width,half-depth) cross sections."""
    bm = meshes[bone, colour]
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
        v = direction.cross(Vector(across)).normalized()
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


def sculpt():
    joint("Barrel", (0, 1, 0))
    joint("Skull", (0, 1.37, -0.75), "Barrel")
    joint("Brush", (0, 1.34, 1.18), "Barrel")
    # Continuous spindle silhouette: slab shoulders, deep brisket and lean loin.
    sweep("Barrel", "chestnut", [(0,1.30,-1.06,.08,.14),(0,1.34,-.81,.59,.65),
          (0,1.34,-.46,.75,.72),(0,1.29,-.06,.73,.68),(0,1.21,.43,.61,.53),
          (0,1.18,.88,.55,.49),(0,1.18,1.18,.43,.39),(0,1.19,1.39,.12,.17),
          (0,1.19,1.42,.02,.03)], sides=24)
    # A saddle of coarse raised guard hair, with a copper edge up the spine.
    sweep("Barrel", "umber", [(0,1.74,-.99,.04,.05),(0,1.83,-.75,.41,.22),
          (0,1.84,-.43,.58,.28),(0,1.82,-.16,.52,.24),(0,1.75,.16,.40,.19),
          (0,1.63,.43,.28,.13),(0,1.57,.79,.02,.035)], sides=18)
    for i in range(6):
        z = -.77 + i*.227
        y = 2.00 - max(0, i-1)*.091
        sweep("Barrel", "copper" if i in (0, 3) else "bristle", [
              (0,y-.16,z-.13,.15,.13),(0,y+.016,z-.04,.20,.14),
              (0,y+.15,z+.13,.116,.085),(0,y+.206,z+.29,.008,.008)])
    # Tapered bridge of the nose and the tucked lower lip project beyond the face.
    sweep("Skull", "chestnut", [(0,1.39,-.66,.25,.32),(0,1.41,-.89,.59,.61),
          (0,1.38,-1.12,.62,.58),(0,1.31,-1.36,.51,.46),
          (0,1.19,-1.56,.36,.33),(0,1.10,-1.84,.29,.22),
          (0,1.10,-1.97,.25,.16)], sides=22)
    oval("Skull", "umber", (0,.955,-1.65), (.34,.145,.32), (-8,0,0))
    oval("Skull", "leather", (0,1.115,-1.952), (.332,.195,.129), (-10,0,0))
    for s in (-1, 1):
        oval("Skull","ink",(s*.144,1.134,-2.059),(.070,.075,.026),(-12,s*17,s*-15))
        # Wide crescent lowers, tipped in toward the face, visible head-on and from above.
        sweep("Skull","ivory",[(s*.30,1.015,-1.60,.105,.13),(s*.51,.98,-1.67,.116,.132),
              (s*.69,1.015,-1.74,.116,.113),(s*.78,1.145,-1.76,.086,.084),
              (s*.80,1.28,-1.73,.049,.052),(s*.76,1.398,-1.675,.008,.009)],
              across=(0,0,1), sides=14)
        # Angled face planes and swept cheek whiskers frame the eyes from overhead.
        for j in range(3):
            y, z = 1.30-j*.084, -1.32+j*.055
            sweep("Skull","copper",[(s*.40,y+.10,z-.09,.06,.06),(s*.51,y+.035,z,.091,.11),
                  (s*(.65-j*.017),y-.065,z+.13,.065,.09),
                  (s*(.72-j*.014),y-.10,z+.28,.008,.008)], across=(0,1,0))
        centre = Vector((s*.449,1.54,-1.434))
        outward = Vector((s*.82,.23,-.55)).normalized()
        for colour, forward, radii in [("umber",.003,(.177,.147,.05)),
                                       ("cream",.036,(.142,.110,.041)),
                                       ("amber",.071,(.088,.090,.028)),
                                       ("ink",.093,(.051,.062,.015))]:
            oval("Skull",colour,centre + outward*forward,radii, (9,-s*52,s*-5))
        oval("Skull","cream",centre + outward*.112 + Vector((-s*.019,.035,-.011)),
             (.022,.025,.014), (0,-s*52,0))
        sweep("Skull","umber",[(s*.257,1.624,-1.535,.023,.022),
              (s*.43,1.679,-1.447,.066,.081),(s*.565,1.71,-1.302,.067,.067),
              (s*.60,1.71,-1.194,.01,.01)], across=(0,1,0))
        ear = "Ear" + ("L" if s<0 else "R")
        joint(ear,(s*.38,1.72,-.93),"Skull")
        sweep(ear,"umber",[(s*.34,1.70,-.92,.17,.13),(s*.49,1.84,-.89,.19,.132),
              (s*.65,2.01,-.81,.14,.086),(s*.765,2.17,-.74,.016,.018)],
              across=(1,0,0))
        sweep(ear,"leather",[(s*.44,1.78,-1.013,.064,.03),
              (s*.55,1.90,-.986,.118,.043),(s*.65,2.02,-.896,.081,.033),
              (s*.718,2.105,-.815,.007,.008)], across=(1,0,0))
        for front in (True,False):
            leg = ("Fore" if front else "Hind")+("L" if s<0 else "R")
            x, z = s*(.475 if front else .405), -.56 if front else .85
            hip = (x,1.15,z)
            hock_z = z+(.08 if front else .21)
            joint(leg,hip,"Barrel")
            joint(leg+"Shin",(x,.54,hock_z),leg)
            sweep(leg,"chestnut",[(x,1.42,z,.155,.20),(x,1.18,z,.24,.31),
                  (x, .86,z-(.00 if front else .10),.19,.24),
                  (x,.58,hock_z,.14,.153),(x,.48,hock_z,.11,.12)])
            sweep(leg+"Shin","umber",[(x,.63,hock_z,.106,.12),(x,.49,hock_z,.142,.135),
                  (x,.30,z+.055,.105,.102),(x,.17,z+.015,.102,.107),
                  (x,.13,z-.005,.095,.10)])
            for toe in (-1,1):
                sweep(leg+"Shin","horn",[(x+toe*.05,.205,z+.02,.05,.083),
                      (x+toe*.066,.132,z-.011,.075,.112),
                      (x+toe*.075,.06,z-.055,.078,.147),
                      (x+toe*.077,.007,z-.066,.07,.131)])
    sweep("Brush","umber",[(0,1.36,1.23,.094,.084),(.01,1.34,1.47,.055,.057),
          (.068,1.23,1.56,.042,.042),(.14,1.04,1.58,.025,.025)])
    sweep("Brush","bristle",[(.14,1.09,1.575,.035,.038),(.15,.998,1.595,.083,.086),
          (.16,.904,1.609,.067,.069),(.205,.799,1.63,.008,.008)])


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
        bone.tail = bone.head + Vector((0,.20,0))
        if parent:
            bone.parent = rig.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = []
    for (name, colour), bm in meshes.items():
        obj = K.obj_from_bm(name+"_"+colour,bm,materials[colour])
        weight = obj.vertex_groups.new(name=name)
        weight.add(range(len(obj.data.vertices)),1,"REPLACE")
        parts.append(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    skin = parts[0]
    skin.name = "BoarHide"
    skin.parent = arm
    modifier = skin.modifiers.new("BoarSkeleton","ARMATURE")
    modifier.object = arm
    return arm


def curve(t, values):
    """Ease between hand-timed poses and hold the final pose."""
    for (a,x),(b,y) in zip(values, values[1:]):
        if t <= b:
            u = max(0, (t-a)/(b-a))
            return x + (y-x)*u*u*(3-2*u)
    return values[-1][1]


CLIPS = {"Idle":48, "Windup":24, "Charge":12, "Crash":9, "Stunned":30, "Defeated":24}


def pose(arm, clip, t):
    turn, shift = {}, {}
    wave = sin(t*tau)
    legs = ["ForeL","ForeR","HindL","HindR"]
    if clip == "Idle":
        shift["Barrel"] = (0,.011*(1-cos(t*tau)),0)
        turn["Skull"] = (2*wave,2.4*wave,0)
        turn["Brush"] = (0,15*sin(2*t*tau),0)
        flick = curve(t,[(0,0),(.29,0),(.39,16),(.54,0),(1,0)])
        turn["EarL"] = (0,flick,-flick*.4)
    elif clip == "Windup":
        lower = curve(t,[(0,0),(.24,.45),(.50,.37),(.84,1),(1,1)])
        paw = curve(t,[(0,0),(.14,0),(.33,1),(.48,.91),(.62,0),
                     (.74,-.62),(.93,-.33),(1,-.28)])
        shift["Barrel"] = (0,-.045*lower,.048*lower)
        turn["Barrel"] = (-5*lower,0,-1.7*lower)
        turn["Skull"] = (-18*lower,-2*lower,0)
        turn["ForeR"] = (31*paw,0,3*paw)
        turn["ForeRShin"] = (-39*max(paw,0),0,0)
        turn["ForeL"] = (2*lower,0,0)
        for leg in legs[2:]:
            turn[leg] = (13*lower,0,0)
            turn[leg+"Shin"] = (-20*lower,0,0)
        turn["EarL"] = (-10*lower,0,-12*lower)
        turn["EarR"] = (-16*lower,0,12*lower)
        turn["Brush"] = (19*lower,8*wave,0)
    elif clip == "Charge":
        shift["Barrel"] = (0,.045-.077*cos(t*tau),0)
        turn["Barrel"] = (-3+5.5*wave,0,0)
        turn["Skull"] = (-15-3*wave,0,0)
        for leg, phase in zip(legs, [0,.16,.51,.68]):
            stride = (t + phase)*tau
            fore = leg.startswith("Fore")
            turn[leg] = ((34 if fore else 38)*sin(stride),0,0)
            tuck = max(0,-cos(stride))
            turn[leg+"Shin"] = ((-42 if fore else 48)*tuck,0,0)
        turn["EarL"] = (-12-5*wave,0,-9)
        turn["EarR"] = (-12-5*wave,0,9)
        turn["Brush"] = (20+15*wave,0,0)
    elif clip == "Crash":
        recoil = curve(t,[(0,0),(.24,1),(.60,-.20),(1,0)])
        settle = curve(t,[(0,0),(.58,.8),(.88,1),(1,1)])
        shift["Barrel"] = (0,-.045+.15*recoil-.035*settle,.16*recoil)
        turn["Barrel"] = (-3+13*recoil-2*settle,0,0)
        turn["Skull"] = (-15+38*recoil+6*settle,7*recoil,6*settle)
        for leg in legs:
            fore = leg.startswith("Fore")
            side = -1 if leg.endswith("L") else 1
            turn[leg] = ((24 if fore else -22)*recoil,0,side*(8*recoil+5*settle))
            turn[leg+"Shin"] = ((-24 if fore else 30)*recoil,0,0)
        turn["Brush"] = (30*recoil,0,0)
    elif clip == "Stunned":
        shift["Barrel"] = (.04*wave,-.08+.012*wave,0)
        turn["Barrel"] = (-5,0,2.6*wave)
        turn["Skull"] = (-10+4*(1-cos(t*tau)),9*wave,6*cos(t*tau))
        for leg in legs:
            turn[leg] = (0,0,-5 if leg.endswith("L") else 5)
        turn["EarL"] = (-11*wave,0,-8)
        turn["EarR"] = (11*wave,0,8)
    else:
        fall = curve(t,[(0,0),(.18,.06),(.56,1),(.69,.90),(.88,1),(1,1)])
        curl = curve(t,[(0,0),(.36,.88),(.57,1),(.86,.61),(1,.61)])
        shift["Barrel"] = (.23*fall,-.31*fall,0)
        turn["Barrel"] = (4*fall,0,-83*fall)
        turn["Skull"] = (-9*fall,8*fall,-5*curl)
        for i,leg in enumerate(legs):
            turn[leg] = (((24,-15,35,-22)[i])*curl,0,0)
            turn[leg+"Shin"] = ((-47 if i<2 else 54)*curl,0,0)
        turn["Brush"] = (-12*fall,17*curl,0)
        turn["EarR"] = (-18*fall,0,-14*fall)
    for bone in arm.pose.bones:
        angles = [radians(a) for a in turn.get(bone.name,(0,0,0))]
        bone.rotation_quaternion = (K.G2B @ K.euler_g(*angles) @ K.B2G).to_quaternion()
        bone.location = K.to_b(shift.get(bone.name,(0,0,0)))
        bone.keyframe_insert(data_path="rotation_quaternion")
        if bone.name == "Barrel":
            bone.keyframe_insert(data_path="location")


def animate(arm):
    ad = arm.animation_data_create()
    for name, duration in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        ad.action = action
        for frame in range(duration+1):
            scene.frame_set(frame)
            pose(arm,name,frame/duration)
    ad.action = None
    for bone in arm.pose.bones:
        bone.matrix_basis.identity()
        bone.rotation_quaternion = (1,0,0,0)
        bone.location = (0,0,0)
    scene.frame_set(0)


sculpt()
armature = bind()
animate(armature)
destination = HERE.parents[2] / "assets" / "bosses" / "boar.glb"
destination.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(destination), export_format="GLB",
    export_animations=True, export_animation_mode="ACTIONS", export_frame_range=False,
    export_force_sampling=True, export_optimize_animation_size=True,
    export_yup=True, export_texcoords=False, export_tangents=False,
    export_cameras=False, export_lights=False)
print("Boar exported:", destination)
