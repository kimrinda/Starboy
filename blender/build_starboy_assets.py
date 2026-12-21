"""Original low-poly Blender assets for the Starboy Godot prototype.

Everything here is modelled from primitives in this script. No external
models, textures, or copied character designs are used.

Conventions
- Meters, Z up, characters and weapons face -Y in Blender.
- Character origins sit on the ground between the feet.
- Weapon origins sit at the main grip, muzzle or tip toward -Y, up is +Z.
- City kit pieces are separate named objects, each with its origin at the
  ground center of the piece, laid out in a row only for preview.
- Armatures export with pose_position POSE so glTF actions keep their motion.

Run:
  blender -b --factory-startup -noaudio --python build_starboy_assets.py
"""

import json
import math
import os

import bpy
from mathutils import Euler, Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
WEAPONS = os.path.join(MODELS, "weapons")
DOCS = os.path.join(ROOT, "docs")
BLEND_DIR = os.path.join(ROOT, "blender")
for path in (MODELS, WEAPONS, DOCS):
    os.makedirs(path, exist_ok=True)

METRICS = {"generator": "blender/build_starboy_assets.py", "units": "meters",
           "forward_blender": "-Y", "fps": 24, "assets": {}}
D = math.radians


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 24
    scene.unit_settings.system = "METRIC"


def mat(name, color, roughness=0.72, metallic=0.0, emission=None,
        emission_strength=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        m.surface_render_method = "BLENDED"
    return m


def finish(obj, material, group=None, smooth=False, bevel=0.0):
    if material:
        obj.data.materials.append(material)
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    if bevel > 0:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("soft_edges", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if group:
        vg = obj.vertex_groups.new(name=group)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    return obj


def box(name, loc, size, material, rot=(0, 0, 0), group=None, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.dimensions = size
    obj.rotation_euler = Euler(rot)
    return finish(obj, material, group, bevel=bevel)


def sphere(name, loc, scale, material, group=None, seg=14, rings=10,
           rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings,
                                         location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = Euler(rot)
    return finish(obj, material, group, smooth=True)


def segment(name, p1, p2, r1, r2, material, group=None, verts=10):
    """Tapered cylinder from p1 (radius r1) to p2 (radius r2)."""
    a, b = Vector(p1), Vector(p2)
    direction = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2,
                                    depth=direction.length,
                                    location=(a + b) / 2)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = direction.to_track_quat("Z", "Y")
    return finish(obj, material, group, smooth=True)


def spike(name, base, tip, radius, material, group=None, verts=8):
    return segment(name, base, tip, radius, 0.008, material, group, verts)


def cyl_y(name, loc, radius, length, material, group=None, verts=14,
          radius2=None):
    return segment(name, (loc[0], loc[1] + length / 2, loc[2]),
                   (loc[0], loc[1] - length / 2, loc[2]),
                   radius, radius if radius2 is None else radius2,
                   material, group, verts)


def cyl_x(name, loc, radius, length, material, group=None, verts=14):
    return segment(name, (loc[0] - length / 2, loc[1], loc[2]),
                   (loc[0] + length / 2, loc[1], loc[2]),
                   radius, radius, material, group, verts)


def torus(name, loc, major, minor, material, group=None, rot=(D(90), 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_segments=18, minor_segments=6,
                                     major_radius=major, minor_radius=minor,
                                     location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = Euler(rot)
    return finish(obj, material, group, smooth=True)


def custom_mesh(name, verts, faces, material, group=None, loc=(0, 0, 0),
                smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    return finish(obj, material, group, smooth=smooth)


def star_prism(name, loc, radius, depth, material, group=None, rot_z=0.0):
    """Five point star in the XZ plane, extruded along Y."""
    pts = []
    for i in range(10):
        r = radius if i % 2 == 0 else radius * 0.46
        a = math.pi / 2 + i * math.pi / 5 + rot_z
        pts.append((r * math.cos(a), r * math.sin(a)))
    verts = [(x, -depth / 2, z) for x, z in pts] + \
            [(x, depth / 2, z) for x, z in pts]
    faces = [tuple(range(9, -1, -1)), tuple(range(10, 20))]
    for i in range(10):
        j = (i + 1) % 10
        faces.append((i, j, j + 10, i + 10))
    return custom_mesh(name, verts, faces, material, group, loc=loc)


def tapered_box(name, loc, size_bottom, size_top, height, material,
                group=None, top_offset=(0, 0)):
    bw, bd = size_bottom
    tw, td = size_top
    ox, oy = top_offset
    h = height / 2
    verts = [(-bw/2, -bd/2, -h), (bw/2, -bd/2, -h), (bw/2, bd/2, -h),
             (-bw/2, bd/2, -h),
             (-tw/2+ox, -td/2+oy, h), (tw/2+ox, -td/2+oy, h),
             (tw/2+ox, td/2+oy, h), (-tw/2+ox, td/2+oy, h)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
             (2, 3, 7, 6), (3, 0, 4, 7)]
    return custom_mesh(name, verts, faces, material, group, loc=loc)


def join_parts(parts, name):
    for obj in parts:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=False, rotation=True,
                                       scale=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = name
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return joined


def build_armature(name, bones):
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone_name, head, tail, parent in bones:
        bone = data.edit_bones.new(bone_name)
        bone.head = head
        bone.tail = tail
        bone.use_connect = False
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    arm.data.pose_position = "POSE"
    return arm


def add_clips(arm, clips, root_bone="Hips"):
    """clips: {name: [(frame, {bone: (rx, ry, rz) degrees}, hips_offset)]}.

    Rotations are world-axis deltas from rest, converted into bone local
    space. Sign guide: Rx positive leans an upright bone forward and swings
    a downward limb backward, so limbs raise forward with negative Rx.
    """
    rest = {pb.name: pb.bone.matrix_local.to_quaternion()
            for pb in arm.pose.bones}
    if not arm.animation_data:
        arm.animation_data_create()
    info = {}
    for clip_name, keys in clips.items():
        action = bpy.data.actions.new(clip_name)
        action.use_fake_user = True
        arm.animation_data.action = action
        for frame, pose, offset in keys:
            for pb in arm.pose.bones:
                pb.rotation_quaternion = Quaternion()
                pb.location = (0, 0, 0)
            for bone_name, (rx, ry, rz) in pose.items():
                pb = arm.pose.bones[bone_name]
                q_world = (Quaternion((0, 0, 1), D(rz)) @
                           Quaternion((0, 1, 0), D(ry)) @
                           Quaternion((1, 0, 0), D(rx)))
                r = rest[bone_name]
                pb.rotation_quaternion = r.inverted() @ q_world @ r
            dx, dy, dz = offset
            arm.pose.bones[root_bone].location = (dx, dz, -dy)
            # No frame_set here: evaluating the scene would overwrite the
            # pose just set with interpolation from keys already inserted.
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
            arm.pose.bones[root_bone].keyframe_insert("location",
                                                      frame=frame)
        frames = [k[0] for k in keys]
        info[clip_name] = {"frames": [min(frames), max(frames)],
                           "seconds": round((max(frames) - min(frames)) / 24, 3)}
    return info


def mesh_tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def bbox(objects):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for obj in objects:
        if obj.type != "MESH":
            continue
        for corner in obj.bound_box:
            world = obj.matrix_world @ Vector(corner)
            lo = Vector(map(min, lo, world))
            hi = Vector(map(max, hi, world))
    return [round(v, 3) for v in lo], [round(v, 3) for v in hi]


def export_glb(key, objects, filepath, armature=None, clips=None,
               blend_name=None):
    bpy.context.view_layer.update()
    lo, hi = bbox(objects)
    entry = {
        "file": os.path.relpath(filepath, ROOT),
        "objects": [o.name for o in objects],
        "triangles": sum(mesh_tris(o) for o in objects if o.type == "MESH"),
        "bbox_min": lo, "bbox_max": hi,
        "size_m": [round(hi[i] - lo[i], 3) for i in range(3)],
    }
    if armature:
        entry["bones"] = [b.name for b in armature.data.bones]
        entry["clips"] = clips or {}
        armature.data.pose_position = "POSE"
    if blend_name:
        bpy.ops.wm.save_as_mainfile(
            filepath=os.path.join(BLEND_DIR, blend_name))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = armature or objects[0]
    bpy.ops.export_scene.gltf(
        filepath=filepath, export_format="GLB", export_yup=True,
        export_apply=False, export_animations=bool(armature),
        export_animation_mode="ACTIONS", export_skins=bool(armature),
        export_morph=False, export_cameras=False, export_lights=False,
        use_selection=True)
    entry["bytes"] = os.path.getsize(filepath)
    METRICS["assets"][key] = entry
    print("ASSET", key, entry["triangles"], "tris", entry["bytes"], "bytes")
    return entry


# ------------------------------------------------------------------ Starboy

def build_starboy():
    clear_scene()
    skin = mat("Skin", (0.72, 0.45, 0.30), 0.62)
    hair = mat("Hair", (0.045, 0.055, 0.10), 0.5)
    hair_tip = mat("HairTip", (0.0, 0.55, 0.62), 0.45)
    hoodie = mat("Hoodie", (0.05, 0.22, 0.72), 0.8)
    hoodie_dark = mat("HoodieDark", (0.03, 0.13, 0.45), 0.85)
    star_yellow = mat("StarYellow", (1.0, 0.72, 0.05), 0.55)
    shorts = mat("Shorts", (0.85, 0.22, 0.16), 0.8)
    white = mat("White", (0.94, 0.94, 0.92), 0.6)
    shoe_red = mat("ShoeRed", (0.78, 0.08, 0.10), 0.55)
    dark = mat("Dark", (0.05, 0.05, 0.07), 0.5)
    glass_frame = mat("Glasses", (0.95, 0.45, 0.05), 0.35, metallic=0.25)
    lens = mat("Lens", (0.55, 0.85, 1.0), 0.12, alpha=0.30)
    cheek = mat("Cheek", (0.92, 0.45, 0.38), 0.7)

    bones = [
        ("Hips", (0, 0, 0.72), (0, 0, 0.87), None),
        ("Spine", (0, 0, 0.87), (0, 0, 0.99), "Hips"),
        ("Chest", (0, 0, 0.99), (0, 0, 1.11), "Spine"),
        ("Head", (0, 0, 1.08), (0, 0, 1.36), "Chest"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        bones += [
            ("UpperArm." + side, (0.20*s, 0, 1.04), (0.34*s, 0.01, 0.82),
             "Chest"),
            ("Forearm." + side, (0.34*s, 0.01, 0.82), (0.40*s, 0.02, 0.62),
             "UpperArm." + side),
            ("Thigh." + side, (0.11*s, 0, 0.70), (0.13*s, 0, 0.40), "Hips"),
            ("Shin." + side, (0.13*s, 0, 0.40), (0.13*s, 0, 0.10),
             "Thigh." + side),
            ("Foot." + side, (0.13*s, 0, 0.10), (0.13*s, -0.16, 0.05),
             "Shin." + side),
        ]
    arm = build_armature("StarboyRig", bones)
    P = []

    # Torso: hoodie, hood, pocket, zipper, star emblem, drawstrings.
    P.append(box("HoodieBody", (0, 0, 0.94), (0.44, 0.29, 0.44), hoodie,
                 group="Chest", bevel=0.055))
    P.append(sphere("HoodieBelly", (0, -0.015, 0.84), (0.215, 0.145, 0.19),
                    hoodie, group="Spine"))
    P.append(sphere("Hood", (0, 0.145, 1.10), (0.19, 0.11, 0.17),
                    hoodie_dark, group="Chest"))
    P.append(torus("HoodRim", (0, 0.045, 1.13), 0.155, 0.035, hoodie_dark,
                   group="Chest", rot=(D(72), 0, 0)))
    P.append(box("Pocket", (0, -0.155, 0.80), (0.26, 0.045, 0.15),
                 hoodie_dark, group="Spine", bevel=0.02))
    P.append(box("Zipper", (0, -0.152, 1.02), (0.028, 0.02, 0.30), white,
                 group="Chest"))
    P.append(star_prism("ChestStar", (0, -0.158, 1.045), 0.105, 0.025,
                        star_yellow, group="Chest"))
    for s in (1, -1):
        P.append(segment("Drawstring", (0.055*s, -0.15, 1.10),
                         (0.075*s, -0.17, 0.96), 0.011, 0.011, white,
                         group="Chest", verts=6))
        P.append(sphere("StringTip", (0.075*s, -0.17, 0.95),
                        (0.018, 0.018, 0.018), star_yellow, group="Chest",
                        seg=8, rings=6))
    # Shorts and belt.
    P.append(box("ShortsPelvis", (0, 0, 0.705), (0.37, 0.26, 0.24), shorts,
                 group="Hips", bevel=0.045))
    P.append(box("Belt", (0, 0, 0.815), (0.39, 0.28, 0.055), dark,
                 group="Hips", bevel=0.015))
    P.append(star_prism("BeltStar", (0, -0.148, 0.815), 0.042, 0.02,
                        star_yellow, group="Hips"))

    for side, s in (("L", 1), ("R", -1)):
        shoulder = (0.20*s, 0, 1.04)
        elbow = (0.34*s, 0.01, 0.82)
        wrist = (0.40*s, 0.02, 0.62)
        P.append(sphere("ShoulderPad", shoulder, (0.105, 0.105, 0.105),
                        hoodie, group="UpperArm." + side))
        P.append(segment("Sleeve", shoulder, elbow, 0.088, 0.072, hoodie,
                         group="UpperArm." + side))
        P.append(segment("Cuff", (0.325*s, 0.009, 0.845), elbow, 0.078,
                         0.078, star_yellow, group="Forearm." + side))
        P.append(segment("ForearmSkin", elbow, wrist, 0.056, 0.048, skin,
                         group="Forearm." + side))
        P.append(sphere("Hand", (0.415*s, 0.02, 0.565), (0.058, 0.052, 0.075),
                        skin, group="Forearm." + side))
        # Legs, shorts legs, socks, chunky shoes.
        hip = (0.11*s, 0, 0.70)
        knee = (0.13*s, 0, 0.40)
        ankle = (0.13*s, 0, 0.10)
        P.append(segment("ShortsLeg", (0.115*s, 0, 0.68), (0.125*s, 0, 0.50),
                         0.115, 0.105, shorts, group="Thigh." + side))
        P.append(segment("ThighSkin", (0.125*s, 0, 0.52), knee, 0.078, 0.066,
                         skin, group="Thigh." + side))
        P.append(segment("ShinSkin", knee, ankle, 0.064, 0.050, skin,
                         group="Shin." + side))
        P.append(segment("Sock", (0.13*s, 0, 0.19), (0.13*s, 0, 0.10), 0.058,
                         0.055, white, group="Shin." + side))
        P.append(box("ShoeSole", (0.13*s, -0.045, 0.028), (0.155, 0.31, 0.055),
                     white, group="Foot." + side, bevel=0.02))
        P.append(box("ShoeBody", (0.13*s, -0.03, 0.085), (0.145, 0.27, 0.085),
                     shoe_red, group="Foot." + side, bevel=0.03))
        P.append(sphere("ShoeToe", (0.13*s, -0.165, 0.07),
                        (0.073, 0.06, 0.05), white, group="Foot." + side))
        P.append(box("ShoeStrap", (0.13*s, -0.055, 0.132), (0.15, 0.07, 0.025),
                     star_yellow, group="Foot." + side))

    # Head, face, big round glasses.
    P.append(segment("Neck", (0, 0, 1.06), (0, 0, 1.16), 0.062, 0.058, skin,
                     group="Head"))
    P.append(sphere("HeadMesh", (0, -0.005, 1.215), (0.205, 0.19, 0.215),
                    skin, group="Head", seg=18, rings=12))
    for s in (1, -1):
        P.append(sphere("Ear", (0.205*s, 0.01, 1.20), (0.04, 0.05, 0.06),
                        skin, group="Head", seg=10, rings=8))
        P.append(sphere("Eye", (0.082*s, -0.182, 1.225), (0.026, 0.016, 0.038),
                        dark, group="Head", seg=10, rings=8))
        P.append(sphere("EyeShine", (0.074*s, -0.196, 1.24),
                        (0.008, 0.006, 0.011), white, group="Head",
                        seg=8, rings=6))
        P.append(box("Brow", (0.085*s, -0.185, 1.305), (0.085, 0.018, 0.02),
                     hair, rot=(0, 0, D(-10*s)), group="Head"))
        P.append(sphere("Cheek", (0.135*s, -0.165, 1.145),
                        (0.038, 0.014, 0.026), cheek, group="Head",
                        seg=10, rings=8))
        P.append(torus("GlassesRing", (0.092*s, -0.20, 1.23), 0.088, 0.0135,
                       glass_frame, group="Head"))
        P.append(cyl_y("Lens", (0.092*s, -0.198, 1.23), 0.080, 0.006, lens,
                       group="Head", verts=18))
        P.append(segment("GlassesTemple", (0.18*s, -0.20, 1.26),
                         (0.205*s, 0.03, 1.24), 0.010, 0.010, glass_frame,
                         group="Head", verts=6))
    P.append(segment("GlassesBridge", (-0.02, -0.205, 1.255),
                     (0.02, -0.205, 1.255), 0.011, 0.011, glass_frame,
                     group="Head", verts=6))
    P.append(sphere("Nose", (0, -0.195, 1.175), (0.028, 0.03, 0.032), skin,
                    group="Head", seg=10, rings=8))
    P.append(box("Mouth", (0.012, -0.188, 1.105), (0.075, 0.014, 0.016),
                 mat("Mouth", (0.35, 0.10, 0.10), 0.6), rot=(0, 0, D(-7)),
                 group="Head"))
    # Tall original spiky hair: cap plus swept spikes with teal tips.
    P.append(sphere("HairCap", (0, 0.045, 1.315), (0.222, 0.205, 0.20), hair,
                    group="Head", seg=18, rings=12))
    spikes = [
        ((0.0, 0.02, 1.44), (-0.03, -0.06, 1.74), 0.105),
        ((-0.10, 0.03, 1.42), (-0.24, -0.03, 1.68), 0.095),
        ((0.10, 0.03, 1.42), (0.26, -0.02, 1.66), 0.095),
        ((-0.16, 0.06, 1.34), (-0.34, 0.05, 1.52), 0.085),
        ((0.16, 0.06, 1.34), (0.35, 0.06, 1.50), 0.085),
        ((0.0, -0.10, 1.40), (0.05, -0.24, 1.60), 0.080),
        ((-0.07, 0.12, 1.42), (-0.13, 0.22, 1.66), 0.085),
        ((0.08, 0.12, 1.42), (0.15, 0.23, 1.63), 0.085),
        ((-0.19, -0.02, 1.28), (-0.30, -0.10, 1.40), 0.070),
        ((0.19, -0.02, 1.28), (0.31, -0.09, 1.38), 0.070),
    ]
    for i, (base, tip, radius) in enumerate(spikes):
        P.append(spike("HairSpike", base, tip, radius, hair, group="Head",
                       verts=7))
        if i < 5:
            mid = tuple(base[k] + (tip[k] - base[k]) * 0.68 for k in range(3))
            P.append(spike("HairTip", mid, tip, radius * 0.38, hair_tip,
                           group="Head", verts=7))

    body = join_parts(P, "Starboy")
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm

    def pose(**kw):
        return kw
    idle = [(1, pose(Chest=(2, 0, 0), Head=(0, 0, 2),
                     **{"UpperArm.L": (-4, 0, 0), "UpperArm.R": (4, 0, 0),
                        "Forearm.L": (-10, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, 0, 0)),
            (13, pose(Chest=(4, 0, 0), Head=(-2, 0, -2),
                      **{"UpperArm.L": (4, 0, 0), "UpperArm.R": (-4, 0, 0),
                         "Forearm.L": (-14, 0, 0), "Forearm.R": (-7, 0, 0)}),
             (0, 0, -0.018)),
            (25, pose(Chest=(2, 0, 0), Head=(0, 0, 2),
                      **{"UpperArm.L": (-4, 0, 0), "UpperArm.R": (4, 0, 0),
                         "Forearm.L": (-10, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, 0, 0))]
    run_keys = []
    for i, frame in enumerate((1, 7, 13, 19, 25)):
        phase = i % 2 == 0
        s = 1 if phase else -1
        run_keys.append((frame, pose(
            Hips=(8, 0, 3*s), Spine=(6, 0, 0), Chest=(10, 0, -6*s),
            Head=(-12, 0, 0),
            **{"Thigh.L": (-58*s, 0, 0), "Shin.L": (28 if phase else 78, 0, 0),
               "Foot.L": (18*s, 0, 0),
               "Thigh.R": (48*s, 0, 0), "Shin.R": (78 if phase else 28, 0, 0),
               "Foot.R": (-14*s, 0, 0),
               "UpperArm.L": (46*s, 0, 0), "Forearm.L": (-72, 0, 0),
               "UpperArm.R": (-52*s, 0, 0), "Forearm.R": (-80, 0, 0)}),
            (0, 0, 0.035 if i % 2 == 0 else -0.01)))
    jump = [(1, pose(), (0, 0, 0)),
            (7, pose(Hips=(16, 0, 0), Chest=(20, 0, 0), Head=(-14, 0, 0),
                     **{"Thigh.L": (-52, 0, 0), "Thigh.R": (-52, 0, 0),
                        "Shin.L": (82, 0, 0), "Shin.R": (82, 0, 0),
                        "UpperArm.L": (38, 0, 0), "UpperArm.R": (38, 0, 0)}),
             (0, 0, -0.20)),
            (13, pose(Hips=(-4, 0, 0), Chest=(-6, 0, 0), Head=(4, 0, 0),
                      **{"Thigh.L": (18, 0, 0), "Thigh.R": (24, 0, 0),
                         "Shin.L": (22, 0, 0), "Shin.R": (30, 0, 0),
                         "Foot.L": (34, 0, 0), "Foot.R": (34, 0, 0),
                         "UpperArm.L": (-158, 0, 0),
                         "UpperArm.R": (-166, 0, 0),
                         "Forearm.L": (-12, 0, 0), "Forearm.R": (-8, 0, 0)}),
             (0, -0.05, 0.34)),
            (19, pose(Chest=(8, 0, 0), Head=(-6, 0, 0),
                      **{"Thigh.L": (-64, 0, 0), "Thigh.R": (-48, 0, 0),
                         "Shin.L": (88, 0, 0), "Shin.R": (96, 0, 0),
                         "UpperArm.L": (-72, -18, 0),
                         "UpperArm.R": (-58, 18, 0),
                         "Forearm.L": (-24, 0, 0), "Forearm.R": (-30, 0, 0)}),
             (0, -0.08, 0.30)),
            (25, pose(Hips=(14, 0, 0), Chest=(18, 0, 0), Head=(-12, 0, 0),
                      **{"Thigh.L": (-48, 0, 0), "Thigh.R": (-48, 0, 0),
                         "Shin.L": (76, 0, 0), "Shin.R": (76, 0, 0),
                         "UpperArm.L": (-38, 0, 0),
                         "UpperArm.R": (-38, 0, 0)}),
             (0, 0, -0.17)),
            (31, pose(), (0, 0, 0))]
    dash = [(1, pose(Chest=(6, 0, 0), **{"Thigh.L": (-24, 0, 0),
                     "Thigh.R": (18, 0, 0)}), (0, 0, -0.03)),
            (5, pose(Hips=(24, 0, 0), Spine=(10, 0, 0), Chest=(16, 0, -8),
                     Head=(-30, 0, 0),
                     **{"Thigh.L": (-78, 0, 0), "Shin.L": (64, 0, 0),
                        "Thigh.R": (56, 0, 0), "Shin.R": (18, 0, 0),
                        "Foot.R": (38, 0, 0),
                        "UpperArm.L": (64, -14, 0),
                        "UpperArm.R": (70, 14, 0),
                        "Forearm.L": (-16, 0, 0), "Forearm.R": (-10, 0, 0)}),
             (0, -0.22, -0.07)),
            (11, pose(Hips=(24, 0, 0), Spine=(10, 0, 0), Chest=(16, 0, 8),
                      Head=(-30, 0, 0),
                      **{"Thigh.L": (52, 0, 0), "Shin.L": (24, 0, 0),
                         "Thigh.R": (-72, 0, 0), "Shin.R": (70, 0, 0),
                         "UpperArm.L": (70, -14, 0),
                         "UpperArm.R": (64, 14, 0),
                         "Forearm.L": (-10, 0, 0), "Forearm.R": (-16, 0, 0)}),
             (0, -0.30, -0.05)),
            (17, pose(Chest=(6, 0, 0), **{"Thigh.L": (-18, 0, 0),
                      "Thigh.R": (14, 0, 0)}), (0, -0.32, -0.02))]
    aim_pose = pose(Hips=(0, 0, -14), Spine=(2, 0, -6), Chest=(4, 0, -12),
                    Head=(0, 0, 16),
                    **{"Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                       "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0),
                       "UpperArm.R": (-88, 0, 12), "Forearm.R": (-4, 0, 0),
                       "UpperArm.L": (-74, 0, -20), "Forearm.L": (-22, 0, 0)})
    aim = [(1, aim_pose, (0, 0, -0.035)),
           (13, pose(Hips=(0, 0, -14), Spine=(3, 0, -6), Chest=(5, 0, -12),
                     Head=(-2, 0, 16),
                     **{"Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                        "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0),
                        "UpperArm.R": (-90, 0, 12), "Forearm.R": (-4, 0, 0),
                        "UpperArm.L": (-76, 0, -20),
                        "Forearm.L": (-22, 0, 0)}), (0, 0, -0.045)),
           (25, aim_pose, (0, 0, -0.035))]
    recoil = pose(Hips=(-4, 0, -14), Spine=(-3, 0, -6), Chest=(-5, 0, -12),
                  Head=(-9, 0, 16),
                  **{"Thigh.L": (-18, 0, 5), "Shin.L": (16, 0, 0),
                     "Thigh.R": (24, 0, -6), "Shin.R": (12, 0, 0),
                     "UpperArm.R": (-74, 0, 12), "Forearm.R": (-18, 0, 0),
                     "UpperArm.L": (-62, 0, -20), "Forearm.L": (-34, 0, 0)})
    shoot = [(1, aim_pose, (0, 0, -0.035)),
             (3, recoil, (0, 0.055, -0.02)),
             (7, aim_pose, (0, 0, -0.035)),
             (9, recoil, (0, 0.055, -0.02)),
             (13, aim_pose, (0, 0, -0.035))]
    clips = add_clips(arm, {"Idle": idle, "Run": run_keys, "Jump": jump,
                            "Dash": dash, "Aim": aim, "Shoot": shoot})
    arm.animation_data.action = bpy.data.actions["Idle"]
    bpy.context.scene.frame_set(1)
    export_glb("starboy", [arm, body], os.path.join(MODELS, "starboy.glb"),
               armature=arm, clips=clips, blend_name="starboy.blend")


# ------------------------------------------------------------- Giant monster

def build_monster():
    clear_scene()
    hide = mat("MonsterHide", (0.23, 0.30, 0.27), 0.92)
    hide_dark = mat("MonsterHideDark", (0.13, 0.17, 0.16), 0.95)
    belly = mat("MonsterBelly", (0.55, 0.52, 0.42), 0.9)
    plate = mat("BasaltPlate", (0.10, 0.11, 0.13), 0.85)
    bone_mat = mat("MonsterBone", (0.82, 0.76, 0.62), 0.8)
    core = mat("ChestCore", (0.1, 0.8, 0.9), 0.25,
               emission=(0.05, 0.75, 0.95), emission_strength=3.2)
    weak = mat("WeakPoint", (1.0, 0.55, 0.08), 0.3,
               emission=(1.0, 0.42, 0.04), emission_strength=3.0)
    eye = mat("MonsterEye", (1.0, 0.65, 0.1), 0.3,
              emission=(1.0, 0.5, 0.05), emission_strength=2.4)
    mouth_mat = mat("MonsterMouth", (0.25, 0.05, 0.06), 0.9)

    bones = [
        ("Hips", (0, 0, 5.1), (0, 0, 6.2), None),
        ("Spine", (0, 0, 6.2), (0, 0, 7.3), "Hips"),
        ("Chest", (0, 0, 7.3), (0, 0, 8.5), "Spine"),
        ("Head", (0, 0, 8.6), (0, -0.15, 9.9), "Chest"),
        ("Jaw", (0, 0.25, 9.15), (0, -0.95, 8.95), "Head"),
        ("Tail", (0, 0.9, 5.3), (0, 3.6, 2.2), "Hips"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        bones += [
            ("UpperArm." + side, (2.05*s, 0, 8.15), (3.0*s, 0.25, 5.7),
             "Chest"),
            ("Forearm." + side, (3.0*s, 0.25, 5.7), (3.25*s, -0.15, 3.15),
             "UpperArm." + side),
            ("Thigh." + side, (1.12*s, 0, 5.0), (1.35*s, -0.1, 2.75), "Hips"),
            ("Shin." + side, (1.35*s, -0.1, 2.75), (1.45*s, 0.05, 0.7),
             "Thigh." + side),
            ("Foot." + side, (1.45*s, 0.05, 0.7), (1.45*s, -1.25, 0.35),
             "Shin." + side),
        ]
    arm = build_armature("GiantMonsterRig", bones)
    P = []

    # Massive torso, pelvis, belly, chest core with armored ring.
    P.append(sphere("Pelvis", (0, 0.1, 5.35), (1.85, 1.35, 1.35), hide,
                    group="Hips", seg=16, rings=12))
    P.append(sphere("Torso", (0, 0, 7.15), (2.35, 1.60, 2.05), hide,
                    group="Chest", seg=18, rings=12))
    P.append(sphere("Belly", (0, -0.85, 6.15), (1.55, 0.95, 1.35), belly,
                    group="Spine", seg=16, rings=12))
    for i in range(3):
        P.append(box("BellyPlate", (0, -1.62 + i*0.10, 5.55 + i*0.72),
                     (1.7 - i*0.25, 0.22, 0.5), hide_dark, rot=(D(-12), 0, 0),
                     group="Spine", bevel=0.06))
    for s in (1, -1):
        P.append(sphere("Pec", (1.25*s, -1.15, 8.05), (1.05, 0.72, 0.85),
                        hide, group="Chest", seg=14, rings=10))
        P.append(box("ChestPlate", (1.55*s, -1.52, 8.35), (1.35, 0.28, 1.15),
                     plate, rot=(D(-14), 0, D(10*s)), group="Chest",
                     bevel=0.08))
        P.append(spike("ShoulderSpike", (2.25*s, 0.35, 8.75),
                       (2.85*s, 0.75, 10.15), 0.42, plate, group="Chest"))
        P.append(spike("ShoulderSpikeSmall", (1.75*s, 0.65, 8.9),
                       (2.05*s, 1.05, 10.0), 0.30, plate, group="Chest"))
    P.append(sphere("ChestCoreMesh", (0, -1.62, 7.55), (0.62, 0.42, 0.72),
                    core, group="Chest", seg=16, rings=12))
    P.append(torus("CoreRing", (0, -1.70, 7.55), 0.78, 0.14, plate,
                   group="Chest"))
    for i in range(6):
        a = i * math.pi / 3
        P.append(spike("CoreShard",
                       (0.82*math.cos(a), -1.66, 7.55 + 0.82*math.sin(a)),
                       (1.12*math.cos(a), -1.72, 7.55 + 1.12*math.sin(a)),
                       0.13, plate, group="Chest", verts=6))
    # Back plates down the spine.
    for i, (z, size) in enumerate(((9.0, 1.15), (8.15, 1.35), (7.25, 1.3),
                                   (6.35, 1.1), (5.55, 0.9))):
        P.append(spike("BackPlate", (0, 1.15, z - 0.4),
                       (0, 1.85, z + size*0.55), 0.34 + size*0.16, plate,
                       group="Chest" if z > 6.8 else "Spine", verts=6))

    # Head: heavy brow, glowing eyes, jaw with teeth, crest and ear fins.
    P.append(segment("Neck", (0, 0.15, 8.35), (0, 0, 9.25), 0.85, 0.72, hide,
                     group="Head", verts=12))
    P.append(sphere("Skull", (0, -0.05, 9.55), (0.98, 0.92, 0.82), hide,
                    group="Head", seg=16, rings=12))
    P.append(box("Brow", (0, -0.82, 9.85), (1.55, 0.42, 0.42), hide_dark,
                 rot=(D(10), 0, 0), group="Head", bevel=0.09))
    P.append(box("Snout", (0, -0.88, 9.30), (1.05, 0.62, 0.55), hide,
                 group="Head", bevel=0.12))
    for s in (1, -1):
        P.append(sphere("MonsterEyeMesh", (0.42*s, -0.92, 9.72),
                        (0.13, 0.09, 0.13), eye, group="Head", seg=10,
                        rings=8))
        P.append(sphere("Nostril", (0.24*s, -1.16, 9.42), (0.09, 0.06, 0.07),
                        mouth_mat, group="Head", seg=8, rings=6))
        P.append(spike("EarFin", (0.92*s, 0.15, 9.65), (1.65*s, 0.55, 10.25),
                       0.30, hide_dark, group="Head", verts=6))
        P.append(spike("CheekSpike", (0.88*s, -0.35, 9.25),
                       (1.45*s, -0.55, 9.05), 0.16, bone_mat, group="Head",
                       verts=6))
        for j in range(3):
            P.append(spike("UpperTooth", (0.42*s - j*0.05*s, -1.02 - j*0.04,
                                          9.08),
                           (0.42*s - j*0.05*s, -1.05 - j*0.04, 8.72),
                           0.075, bone_mat, group="Head", verts=6))
    for i, (x, z, h) in enumerate(((-0.45, 10.15, 0.85), (0, 10.3, 1.15),
                                   (0.45, 10.15, 0.85))):
        P.append(spike("CrestSpike", (x, 0.25, z), (x*1.25, 0.75, z + h),
                       0.24, plate, group="Head", verts=6))
    P.append(box("JawMesh", (0, -0.62, 8.92), (1.0, 1.05, 0.34), hide_dark,
                 group="Jaw", bevel=0.10))
    P.append(box("MouthCavity", (0, -0.78, 9.12), (0.82, 0.75, 0.20),
                 mouth_mat, group="Jaw"))
    for s in (1, -1):
        for j in range(3):
            P.append(spike("LowerTooth", (0.36*s, -0.95 + j*0.22, 9.05),
                           (0.36*s, -0.95 + j*0.22, 9.38), 0.07, bone_mat,
                           group="Jaw", verts=6))

    for side, s in (("L", 1), ("R", -1)):
        shoulder = (2.05*s, 0, 8.15)
        elbow = (3.0*s, 0.25, 5.7)
        wrist = (3.25*s, -0.15, 3.15)
        P.append(sphere("Deltoid", shoulder, (0.95, 0.92, 0.98), hide,
                        group="UpperArm." + side, seg=14, rings=10))
        P.append(segment("UpperArmMesh", shoulder, elbow, 0.72, 0.58, hide,
                         group="UpperArm." + side, verts=12))
        P.append(sphere("Elbow", elbow, (0.58, 0.58, 0.58), hide_dark,
                        group="Forearm." + side, seg=12, rings=10))
        P.append(spike("ElbowSpike", elbow, (3.55*s, 0.95, 5.95), 0.24,
                       plate, group="Forearm." + side, verts=6))
        P.append(segment("ForearmMesh", elbow, wrist, 0.66, 0.52, hide,
                         group="Forearm." + side, verts=12))
        P.append(sphere("Fist", (3.3*s, -0.25, 2.55), (0.68, 0.72, 0.78),
                        hide_dark, group="Forearm." + side, seg=14, rings=10))
        for f in range(3):
            fx = 3.3*s + (f - 1) * 0.42
            P.append(segment("Finger", (fx, -0.55, 2.15), (fx, -0.85, 1.55),
                             0.17, 0.14, hide_dark,
                             group="Forearm." + side, verts=8))
            P.append(spike("Claw", (fx, -0.85, 1.58), (fx, -1.25, 1.12),
                           0.13, bone_mat, group="Forearm." + side, verts=6))
        P.append(spike("ThumbClaw", (2.75*s, -0.75, 2.35),
                       (2.35*s, -1.25, 1.95), 0.15, bone_mat,
                       group="Forearm." + side, verts=6))
        # Legs with glowing weak points on knee and shin.
        hip = (1.12*s, 0, 5.0)
        knee = (1.35*s, -0.1, 2.75)
        ankle = (1.45*s, 0.05, 0.7)
        P.append(segment("ThighMesh", hip, knee, 0.98, 0.78, hide,
                         group="Thigh." + side, verts=12))
        P.append(sphere("KneeMesh", knee, (0.72, 0.68, 0.72), hide_dark,
                        group="Shin." + side, seg=12, rings=10))
        P.append(segment("ShinMesh", knee, ankle, 0.72, 0.55, hide,
                         group="Shin." + side, verts=12))
        P.append(sphere("KneeWeakPoint", (1.35*s, -0.78, 2.78),
                        (0.34, 0.20, 0.38), weak, group="Shin." + side,
                        seg=12, rings=10))
        P.append(torus("KneeWeakRing", (1.35*s, -0.82, 2.78), 0.44, 0.09,
                       plate, group="Shin." + side))
        P.append(sphere("ShinWeakPoint", (1.42*s, -0.62, 1.55),
                        (0.28, 0.17, 0.34), weak, group="Shin." + side,
                        seg=12, rings=10))
        P.append(torus("ShinWeakRing", (1.42*s, -0.66, 1.55), 0.38, 0.08,
                       plate, group="Shin." + side))
        for j in range(3):
            P.append(spike("ShinPlate", (1.45*s, 0.55, 2.3 - j*0.62),
                           (1.45*s, 1.05, 2.55 - j*0.62), 0.20, plate,
                           group="Shin." + side, verts=6))
        P.append(box("FootMesh", (1.45*s, -0.42, 0.32), (1.15, 1.95, 0.62),
                     hide_dark, group="Foot." + side, bevel=0.16))
        for f in range(3):
            fx = 1.45*s + (f - 1) * 0.40
            P.append(spike("ToeClaw", (fx, -1.30, 0.30), (fx, -1.95, 0.12),
                           0.16, bone_mat, group="Foot." + side, verts=6))
    # Tail segments dragging behind.
    tail_pts = [(0, 0.9, 5.3), (0, 2.1, 4.1), (0, 3.2, 2.7), (0, 4.2, 1.5),
                (0, 5.2, 0.65)]
    for i in range(len(tail_pts) - 1):
        P.append(segment("TailMesh", tail_pts[i], tail_pts[i+1],
                         0.72 - i*0.14, 0.58 - i*0.14, hide, group="Tail",
                         verts=10))
    P.append(spike("TailBlade", (0, 5.1, 0.7), (0, 6.3, 1.15), 0.30, plate,
                   group="Tail", verts=6))

    body = join_parts(P, "GiantMonster")
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm

    walk = []
    for i, frame in enumerate((1, 13, 25, 37, 49)):
        s = 1 if i % 2 == 0 else -1
        walk.append((frame, {
            "Hips": (4, 0, 3.5*s), "Spine": (3, 0, -2*s),
            "Chest": (6, 0, -4*s), "Head": (-7, 0, 2*s), "Jaw": (6, 0, 0),
            "Tail": (0, 0, 7*s),
            "Thigh.L": (-27*s, 0, 0), "Shin.L": (14 if s > 0 else 42, 0, 0),
            "Foot.L": (10*s, 0, 0),
            "Thigh.R": (24*s, 0, 0), "Shin.R": (42 if s > 0 else 14, 0, 0),
            "Foot.R": (-8*s, 0, 0),
            "UpperArm.L": (17*s, -5, 0), "Forearm.L": (-12, 0, 0),
            "UpperArm.R": (-15*s, 5, 0), "Forearm.R": (-16, 0, 0)},
            (0.14*s, 0, -0.10 if i % 2 else 0.02)))
    stagger = [(1, {"Chest": (6, 0, 0), "Head": (-6, 0, 0)}, (0, 0, 0)),
               (9, {"Hips": (-8, 0, 6), "Spine": (-8, 0, 4),
                    "Chest": (-13, 0, 8), "Head": (-22, 0, -8),
                    "Jaw": (30, 0, 0), "Tail": (0, 0, -12),
                    "Thigh.L": (-34, 0, 6), "Shin.L": (30, 0, 0),
                    "Thigh.R": (26, 0, -8), "Shin.R": (18, 0, 0),
                    "UpperArm.L": (-58, -34, 0), "Forearm.L": (-38, 0, 0),
                    "UpperArm.R": (42, 38, 0), "Forearm.R": (-24, 0, 0)},
                (-0.35, 0.85, 0.12)),
               (19, {"Hips": (7, 0, -5), "Chest": (11, 0, -7),
                     "Head": (9, 0, 6), "Jaw": (16, 0, 0),
                     "Tail": (0, 0, 10),
                     "Thigh.L": (20, 0, 0), "Shin.L": (34, 0, 0),
                     "Thigh.R": (-30, 0, 0), "Shin.R": (24, 0, 0),
                     "UpperArm.L": (30, -18, 0), "Forearm.L": (-20, 0, 0),
                     "UpperArm.R": (-36, 20, 0), "Forearm.R": (-30, 0, 0)},
                (0.25, 1.15, -0.28)),
               (29, {"Chest": (-6, 0, 4), "Head": (-12, 0, -4),
                     "Jaw": (22, 0, 0),
                     "UpperArm.L": (-30, -22, 0), "UpperArm.R": (22, 24, 0)},
                (0, 1.30, -0.05)),
               (37, {"Chest": (5, 0, 0), "Head": (-5, 0, 0), "Jaw": (8, 0, 0)},
                (0, 1.35, -0.02))]
    kneel_pose = {"Hips": (14, 0, 0), "Spine": (10, 0, 0),
                  "Chest": (16, 0, 0), "Head": (20, 0, 0), "Jaw": (14, 0, 0),
                  "Tail": (0, 0, 6),
                  "Thigh.L": (-82, 0, 4), "Shin.L": (72, 0, 0),
                  "Foot.L": (8, 0, 0),
                  "Thigh.R": (28, 0, -5), "Shin.R": (112, 0, 0),
                  "Foot.R": (52, 0, 0),
                  "UpperArm.L": (-46, -8, 0), "Forearm.L": (-18, 0, 0),
                  "UpperArm.R": (18, 10, 0), "Forearm.R": (-26, 0, 0)}
    kneel = [(1, {"Chest": (6, 0, 0)}, (0, 0, 0)),
             (13, {"Hips": (8, 0, 4), "Chest": (12, 0, 0), "Head": (10, 0, 0),
                   "Thigh.L": (-44, 0, 0), "Shin.L": (52, 0, 0),
                   "Thigh.R": (16, 0, 0), "Shin.R": (66, 0, 0),
                   "UpperArm.L": (-30, -10, 0), "UpperArm.R": (14, 12, 0)},
              (0, 0.25, -1.15)),
             (25, kneel_pose, (0, 0.45, -2.35)),
             (37, dict(kneel_pose, Chest=(19, 0, 0), Head=(25, 0, 0),
                       Jaw=(20, 0, 0)), (0, 0.45, -2.45)),
             (49, dict(kneel_pose, Chest=(17, 0, 0), Head=(22, 0, 0)),
              (0, 0.45, -2.40))]
    hurt = [(1, {"Chest": (6, 0, 0), "Head": (-6, 0, 0)}, (0, 0, 0)),
            (5, {"Hips": (-5, 0, 7), "Spine": (-7, 0, 5),
                 "Chest": (-11, 0, 9), "Head": (-24, 0, -10),
                 "Jaw": (34, 0, 0), "Tail": (0, 0, -14),
                 "UpperArm.L": (-66, -30, 0), "Forearm.L": (-44, 0, 0),
                 "UpperArm.R": (-48, 34, 0), "Forearm.R": (-52, 0, 0),
                 "Thigh.L": (-18, 0, 0), "Shin.L": (26, 0, 0)},
             (-0.2, 0.38, 0.10)),
            (11, {"Chest": (13, 0, -8), "Head": (14, 0, 8), "Jaw": (12, 0, 0),
                  "UpperArm.L": (26, -14, 0), "UpperArm.R": (20, 16, 0),
                  "Forearm.L": (-28, 0, 0), "Forearm.R": (-24, 0, 0)},
             (0.1, 0.30, -0.22)),
            (17, {"Chest": (-4, 0, 5), "Head": (-13, 0, -5), "Jaw": (24, 0, 0),
                  "UpperArm.L": (-34, -20, 0), "UpperArm.R": (-26, 22, 0)},
             (0, 0.34, -0.04)),
            (25, {"Chest": (6, 0, 0), "Head": (-6, 0, 0), "Jaw": (7, 0, 0)},
             (0, 0.36, 0))]
    clips = add_clips(arm, {"Walk": walk, "Stagger": stagger,
                            "Kneel": kneel, "Hurt": hurt})
    arm.animation_data.action = bpy.data.actions["Walk"]
    bpy.context.scene.frame_set(1)
    export_glb("giant_monster", [arm, body],
               os.path.join(MODELS, "giant_monster.glb"),
               armature=arm, clips=clips, blend_name="giant_monster.blend")


# ------------------------------------------------------------------ Weapons

def weapon_materials():
    return {
        "gunmetal": mat("Gunmetal", (0.13, 0.14, 0.16), 0.42, metallic=0.65),
        "steel": mat("Steel", (0.55, 0.58, 0.62), 0.32, metallic=0.8),
        "olive": mat("Olive", (0.28, 0.34, 0.18), 0.75),
        "tan": mat("Tan", (0.62, 0.48, 0.30), 0.8),
        "wood": mat("Wood", (0.42, 0.24, 0.11), 0.82),
        "dark": mat("WeaponDark", (0.05, 0.05, 0.06), 0.55),
        "red": mat("WeaponRed", (0.78, 0.10, 0.10), 0.55),
        "yellow": mat("WeaponYellow", (1.0, 0.72, 0.05), 0.55),
        "blue": mat("WeaponBlue", (0.06, 0.24, 0.72), 0.55),
        "cyan": mat("LaserCyan", (0.1, 0.85, 0.95), 0.2,
                    emission=(0.05, 0.8, 1.0), emission_strength=3.5),
        "orange": mat("WeaponOrange", (0.95, 0.45, 0.05), 0.55),
        "white": mat("WeaponWhite", (0.92, 0.92, 0.90), 0.6),
    }


def grip(P, m, loc=(0, 0.02, -0.10), tilt=D(18)):
    P.append(box("Grip", loc, (0.055, 0.075, 0.20), m["dark"],
                 rot=(tilt, 0, 0), bevel=0.015))
    P.append(torus("TriggerGuard", (0, -0.055, -0.055), 0.045, 0.008,
                   m["gunmetal"], rot=(0, D(90), 0)))


def build_bazooka(m):
    P = []
    P.append(cyl_y("Tube", (0, -0.22, 0.06), 0.095, 1.12, m["olive"],
                   verts=16))
    P.append(cyl_y("MuzzleFlare", (0, -0.82, 0.06), 0.095, 0.14,
                   m["gunmetal"], verts=16, radius2=0.135))
    P.append(cyl_y("RearCone", (0, 0.40, 0.06), 0.13, 0.16, m["gunmetal"],
                   verts=16, radius2=0.095))
    P.append(cyl_y("Warhead", (0, -0.86, 0.06), 0.062, 0.10, m["orange"],
                   verts=12, radius2=0.012))
    for y in (-0.55, -0.05, 0.28):
        P.append(torus("TubeBand", (0, y, 0.06), 0.10, 0.016, m["tan"]))
    P.append(box("Sight", (0, -0.28, 0.20), (0.045, 0.16, 0.07),
                 m["gunmetal"], bevel=0.01))
    P.append(box("SightGlass", (0, -0.37, 0.20), (0.05, 0.015, 0.045),
                 m["cyan"]))
    P.append(box("ShoulderPad", (0, 0.18, -0.045), (0.13, 0.30, 0.05),
                 m["dark"], bevel=0.015))
    P.append(star_prism("SideStar", (0.098, -0.22, 0.06), 0.062, 0.015,
                        m["yellow"]))
    # Rotate the star to lie on the tube side.
    P[-1].rotation_euler = Euler((0, D(90), 0))
    grip(P, m, (0, 0.05, -0.10))
    P.append(box("FrontGrip", (0, -0.42, -0.07), (0.05, 0.06, 0.16),
                 m["dark"], rot=(D(-14), 0, 0), bevel=0.012))
    return join_parts(P, "Bazooka")


def build_rocket_launcher(m):
    P = []
    P.append(box("LauncherBody", (0, -0.18, 0.08), (0.30, 0.92, 0.34),
                 m["gunmetal"], bevel=0.035))
    P.append(box("TopRail", (0, -0.20, 0.29), (0.10, 0.70, 0.06), m["dark"]))
    for sx in (1, -1):
        for sz in (1, -1):
            x, z = 0.082*sx, 0.08 + 0.088*sz
            P.append(cyl_y("RocketTube", (x, -0.62, z), 0.068, 0.22,
                           m["steel"], verts=14))
            P.append(cyl_y("RocketTip", (x, -0.74, z), 0.052, 0.13,
                           m["red"], verts=12, radius2=0.010))
            P.append(cyl_y("RocketBody", (x, -0.66, z), 0.052, 0.08,
                           m["white"], verts=12))
    P.append(box("RearPlate", (0, 0.30, 0.08), (0.34, 0.06, 0.38), m["olive"],
                 bevel=0.02))
    P.append(box("SideBox", (0.19, -0.05, 0.02), (0.07, 0.34, 0.20),
                 m["olive"], bevel=0.015))
    P.append(box("AmmoLight", (0.23, -0.18, 0.10), (0.015, 0.05, 0.05),
                 m["cyan"]))
    P.append(box("Scope", (0, -0.34, 0.37), (0.07, 0.24, 0.09),
                 m["gunmetal"], bevel=0.015))
    grip(P, m, (0, 0.10, -0.16))
    P.append(box("CarryHandle", (0, 0.08, 0.34), (0.05, 0.34, 0.05),
                 m["dark"]))
    return join_parts(P, "RocketLauncher")


def build_laser(m):
    P = []
    P.append(tapered_box("LaserBody", (0, -0.18, 0.05), (0.13, 0.20),
                         (0.09, 0.14), 0.62, m["white"],
                         top_offset=(0, -0.02)))
    # tapered_box tapers in Z; rotate so the taper runs along the barrel.
    P[-1].rotation_euler = Euler((D(90), 0, 0))
    P.append(box("LaserCore", (0, -0.20, 0.05), (0.145, 0.34, 0.07),
                 m["cyan"], bevel=0.015))
    P.append(cyl_y("Emitter", (0, -0.58, 0.05), 0.075, 0.20, m["blue"],
                   verts=14, radius2=0.045))
    P.append(sphere("EmitterOrb", (0, -0.70, 0.05), (0.052, 0.052, 0.052),
                    m["cyan"], seg=12, rings=10))
    P.append(torus("EmitterRing", (0, -0.64, 0.05), 0.085, 0.014,
                   m["yellow"]))
    for s in (1, -1):
        P.append(box("Fin", (0.10*s, 0.10, 0.10), (0.02, 0.24, 0.20),
                     m["blue"], rot=(0, 0, D(24*s)), bevel=0.008))
        P.append(cyl_y("PowerCell", (0.075*s, -0.02, -0.045), 0.032, 0.30,
                       m["cyan"], verts=10))
    P.append(box("TopFin", (0, -0.05, 0.20), (0.025, 0.36, 0.10), m["blue"],
                 bevel=0.008))
    P.append(star_prism("LaserStar", (0.072, -0.28, 0.08), 0.045, 0.012,
                        m["yellow"]))
    P[-1].rotation_euler = Euler((0, D(90), 0))
    grip(P, m, (0, 0.08, -0.12))
    return join_parts(P, "LaserBlaster")


def build_sniper(m):
    P = []
    P.append(box("Receiver", (0, -0.05, 0.02), (0.085, 0.52, 0.13),
                 m["gunmetal"], bevel=0.02))
    P.append(cyl_y("Barrel", (0, -0.72, 0.055), 0.026, 0.85, m["steel"],
                   verts=12))
    P.append(cyl_y("MuzzleBrake", (0, -1.16, 0.055), 0.042, 0.14,
                   m["gunmetal"], verts=12))
    P.append(box("Handguard", (0, -0.42, 0.01), (0.095, 0.42, 0.11),
                 m["olive"], bevel=0.02))
    P.append(cyl_y("Scope", (0, -0.08, 0.16), 0.038, 0.34, m["dark"],
                   verts=12))
    P.append(cyl_y("ScopeLens", (0, -0.26, 0.16), 0.042, 0.03, m["cyan"],
                   verts=12))
    P.append(box("ScopeMount", (0, -0.08, 0.105), (0.04, 0.16, 0.05),
                 m["gunmetal"]))
    P.append(box("Stock", (0, 0.34, -0.015), (0.075, 0.34, 0.16), m["olive"],
                 rot=(D(8), 0, 0), bevel=0.025))
    P.append(box("CheekRest", (0, 0.28, 0.075), (0.09, 0.24, 0.05),
                 m["dark"], bevel=0.015))
    P.append(box("Magazine", (0, -0.16, -0.11), (0.06, 0.11, 0.20),
                 m["gunmetal"], rot=(D(-12), 0, 0), bevel=0.012))
    for s in (1, -1):
        P.append(segment("BipodLeg", (0.03*s, -0.55, -0.04),
                         (0.16*s, -0.62, -0.34), 0.014, 0.011, m["steel"],
                         verts=8))
    grip(P, m, (0, 0.10, -0.11))
    return join_parts(P, "SniperRifle")


def build_shotgun(m):
    P = []
    P.append(cyl_y("ShotgunBarrel", (0, -0.48, 0.075), 0.042, 0.78,
                   m["steel"], verts=14))
    P.append(cyl_y("MagTube", (0, -0.42, 0.005), 0.032, 0.68,
                   m["gunmetal"], verts=12))
    P.append(cyl_y("Pump", (0, -0.40, 0.005), 0.052, 0.30, m["wood"],
                   verts=12))
    for i in range(4):
        P.append(torus("PumpGroove", (0, -0.51 + i*0.075, 0.005), 0.054,
                       0.007, m["dark"]))
    P.append(box("ShotgunReceiver", (0, 0.02, 0.03), (0.095, 0.34, 0.15),
                  m["gunmetal"], bevel=0.02))
    P.append(box("ShotgunStock", (0, 0.36, -0.02), (0.085, 0.38, 0.19),
                  m["wood"], rot=(D(10), 0, 0), bevel=0.03))
    P.append(sphere("BeadSight", (0, -0.84, 0.13), (0.016, 0.016, 0.016),
                    m["orange"], seg=8, rings=6))
    for i in range(4):
        P.append(cyl_y("Shell", (0.062, 0.10 - i*0.055, -0.02), 0.020, 0.045,
                       m["red"], verts=8))
    grip(P, m, (0, 0.14, -0.11))
    return join_parts(P, "Shotgun")


def build_bow(m):
    P = []
    # Curved limbs in the XZ plane, belly toward +Y, tips swept forward.
    pts = [(0, -0.30, 0.78), (0, -0.16, 0.58), (0, -0.05, 0.34),
           (0, 0.0, 0.10), (0, 0.0, -0.10), (0, -0.05, -0.34),
           (0, -0.16, -0.58), (0, -0.30, -0.78)]
    radii = [0.020, 0.030, 0.038, 0.042, 0.042, 0.038, 0.030, 0.020]
    for i in range(len(pts) - 1):
        P.append(segment("BowLimb", pts[i], pts[i+1], radii[i], radii[i+1],
                         m["wood"], verts=8))
    P.append(cyl_y("BowGrip", (0, 0, 0), 0.048, 0.10, m["dark"], verts=10))
    P[-1].rotation_euler = Euler((D(90), 0, 0))
    for tip in (pts[0], pts[-1]):
        P.append(sphere("BowTip", tip, (0.035, 0.035, 0.035), m["yellow"],
                        seg=8, rings=6))
        P.append(segment("BowString", tip, (0, 0.16, 0), 0.006, 0.006,
                         m["white"], verts=5))
    # Nocked arrow pointing -Y.
    P.append(cyl_y("ArrowShaft", (0.035, -0.28, 0), 0.011, 0.85, m["tan"],
                   verts=8))
    P.append(cyl_y("ArrowHead", (0.035, -0.75, 0), 0.030, 0.11, m["steel"],
                   verts=8, radius2=0.004))
    for a in (0, 120, 240):
        P.append(box("Fletching", (0.035, 0.10, 0), (0.006, 0.13, 0.075),
                     m["red"], rot=(D(a), 0, 0)))
    P.append(star_prism("BowStar", (0.05, 0, 0.16), 0.045, 0.012,
                        m["yellow"]))
    P[-1].rotation_euler = Euler((0, D(90), 0))
    return join_parts(P, "Bow")


def build_sword(m):
    P = []
    # Blade along -Y: tapered flat prism with a glowing edge.
    verts = [(-0.055, 0, -0.012), (0.055, 0, -0.012), (0.055, 0, 0.012),
             (-0.055, 0, 0.012),
             (-0.038, -0.78, -0.008), (0.038, -0.78, -0.008),
             (0.038, -0.78, 0.008), (-0.038, -0.78, 0.008),
             (0, -0.98, 0)]
    faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
             (4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8), (0, 3, 2, 1)]
    P.append(custom_mesh("Blade", verts, faces, m["steel"]))
    P.append(box("BladeFuller", (0, -0.38, 0.014), (0.018, 0.70, 0.006),
                 m["cyan"]))
    P.append(box("Guard", (0, 0.035, 0), (0.30, 0.045, 0.055), m["yellow"],
                 bevel=0.012))
    for s in (1, -1):
        P.append(sphere("GuardTip", (0.16*s, 0.035, 0), (0.032, 0.032, 0.032),
                        m["yellow"], seg=8, rings=6))
    P.append(cyl_y("SwordGrip", (0, 0.16, 0), 0.034, 0.22, m["blue"],
                   verts=10))
    for i in range(3):
        P.append(torus("GripWrap", (0, 0.09 + i*0.07, 0), 0.037, 0.008,
                       m["dark"]))
    P.append(star_prism("PommelStar", (0, 0.32, 0), 0.065, 0.035,
                        m["yellow"]))
    return join_parts(P, "StarSword")


def build_weapons():
    builders = [("bazooka", build_bazooka),
                ("rocket_launcher", build_rocket_launcher),
                ("laser", build_laser),
                ("sniper", build_sniper),
                ("shotgun", build_shotgun),
                ("bow", build_bow),
                ("sword", build_sword)]
    for key, builder in builders:
        clear_scene()
        m = weapon_materials()
        obj = builder(m)
        export_glb("weapon_" + key, [obj],
                   os.path.join(WEAPONS, key + ".glb"),
                   blend_name="weapon_" + key + ".blend")


# ----------------------------------------------------------------- City kit

def city_materials():
    return {
        "concrete": mat("Concrete", (0.62, 0.63, 0.64), 0.9),
        "concrete_dark": mat("ConcreteDark", (0.38, 0.39, 0.41), 0.9),
        "glass": mat("BuildingGlass", (0.16, 0.38, 0.55), 0.25,
                     metallic=0.35),
        "glass_lit": mat("WindowLit", (0.95, 0.78, 0.42), 0.4,
                         emission=(0.9, 0.65, 0.25), emission_strength=0.55),
        "brick": mat("Brick", (0.55, 0.28, 0.20), 0.9),
        "cream": mat("CreamWall", (0.88, 0.80, 0.66), 0.9),
        "roof": mat("Roof", (0.30, 0.16, 0.13), 0.9),
        "teal": mat("CityTeal", (0.05, 0.48, 0.52), 0.7),
        "coral": mat("CityCoral", (0.88, 0.36, 0.24), 0.7),
        "yellow": mat("CityYellow", (0.98, 0.72, 0.10), 0.65),
        "asphalt": mat("Asphalt", (0.13, 0.13, 0.15), 0.95),
        "sidewalk": mat("Sidewalk", (0.55, 0.55, 0.54), 0.95),
        "white": mat("CityWhite", (0.93, 0.93, 0.91), 0.7),
        "dark": mat("CityDark", (0.07, 0.07, 0.09), 0.6),
        "trunk": mat("Trunk", (0.32, 0.20, 0.12), 0.95),
        "leaf": mat("Leaves", (0.16, 0.48, 0.20), 0.9),
        "leaf_light": mat("LeavesLight", (0.30, 0.62, 0.24), 0.9),
        "lamp_glow": mat("LampGlow", (1.0, 0.85, 0.55), 0.3,
                         emission=(1.0, 0.8, 0.45), emission_strength=2.2),
        "red_light": mat("TrafficRed", (0.9, 0.1, 0.08), 0.3,
                         emission=(0.9, 0.08, 0.05), emission_strength=2.0),
        "amber_light": mat("TrafficAmber", (0.95, 0.6, 0.08), 0.3,
                           emission=(0.95, 0.55, 0.05),
                           emission_strength=1.2),
        "green_light": mat("TrafficGreen", (0.1, 0.85, 0.3), 0.3,
                           emission=(0.05, 0.8, 0.25),
                           emission_strength=2.0),
        "skin_a": mat("NpcSkinA", (0.72, 0.45, 0.30), 0.65),
        "skin_b": mat("NpcSkinB", (0.45, 0.28, 0.18), 0.65),
        "hair": mat("NpcHair", (0.08, 0.06, 0.05), 0.7),
    }


def window_grid(P, m, face_y, width, floors, cols, z0, floor_h,
                lit_every=5):
    for f in range(floors):
        for c in range(cols):
            x = -width/2 + (c + 0.5) * width / cols
            material = m["glass_lit"] if (f * cols + c) % lit_every == 0 \
                else m["glass"]
            P.append(box("Window", (x, face_y, z0 + f * floor_h),
                         (width/cols*0.58, 0.08, floor_h*0.55), material))


def building_a(m):
    P = [box("TowerBody", (0, 0, 13), (11, 11, 26), m["concrete"],
             bevel=0.12)]
    window_grid(P, m, -5.54, 10.2, 9, 5, 3.2, 2.55)
    for f in range(9):
        for c in range(5):
            y = -4.08 + c * 2.04
            material = m["glass_lit"] if (f + c) % 6 == 0 else m["glass"]
            P.append(box("WindowSide", (5.54, y, 3.2 + f*2.55),
                         (0.08, 1.18, 1.4), material))
    P.append(box("TowerBase", (0, 0, 1.1), (12.2, 12.2, 2.2),
                 m["concrete_dark"], bevel=0.1))
    P.append(box("Entrance", (0, -6.0, 1.35), (3.4, 0.5, 2.7), m["glass"]))
    P.append(box("Canopy", (0, -6.45, 2.95), (4.4, 1.5, 0.22), m["teal"]))
    P.append(box("RoofSlab", (0, 0, 26.35), (11.7, 11.7, 0.7),
                 m["concrete_dark"]))
    P.append(box("RoofUnit", (-2.6, 1.8, 27.4), (3.2, 2.6, 1.4),
                 m["concrete_dark"], bevel=0.08))
    P.append(box("RoofUnit2", (2.8, -1.6, 27.15), (2.2, 2.0, 0.9),
                 m["concrete"], bevel=0.08))
    P.append(segment("Antenna", (3.6, 3.4, 26.7), (3.6, 3.4, 30.6), 0.07,
                     0.03, m["dark"], verts=6))
    P.append(sphere("AntennaLight", (3.6, 3.4, 30.7), (0.16, 0.16, 0.16),
                    m["red_light"], seg=8, rings=6))
    P.append(box("TowerSign", (0, -5.62, 24.6), (5.6, 0.18, 1.1), m["teal"]))
    P.append(star_prism("TowerStar", (0, -5.76, 24.6), 0.42, 0.1,
                        m["yellow"]))
    return join_parts(P, "Building_A_Tower")


def building_b(m):
    P = [box("MidBody", (0, 0, 7.5), (13, 10, 15), m["brick"], bevel=0.1)]
    window_grid(P, m, -5.04, 12.0, 4, 6, 5.4, 2.7, lit_every=4)
    P.append(box("Storefront", (0, -5.15, 1.7), (11.4, 0.35, 3.2), m["glass"]))
    for x in (-4.4, -2.2, 0, 2.2, 4.4):
        P.append(box("StoreMullion", (x, -5.36, 1.7), (0.16, 0.1, 3.2),
                     m["dark"]))
    P.append(box("Awning", (0, -5.85, 3.65), (12.0, 1.7, 0.18), m["coral"],
                 rot=(D(-16), 0, 0)))
    P.append(box("ShopSign", (0, -5.18, 4.35), (7.5, 0.22, 0.85),
                 m["yellow"]))
    P.append(box("Cornice", (0, 0, 15.25), (13.7, 10.7, 0.55), m["cream"]))
    P.append(box("RoofBox", (-3.4, 1.5, 16.1), (3.4, 2.8, 1.2),
                 m["concrete_dark"], bevel=0.08))
    P.append(segment("WaterTankLegs", (3.8, 2.2, 15.5), (3.8, 2.2, 17.0),
                     0.5, 0.5, m["dark"], verts=8))
    P.append(segment("WaterTank", (3.8, 2.2, 17.0), (3.8, 2.2, 19.0), 1.25,
                     1.05, m["trunk"], verts=12))
    P.append(spike("TankRoof", (3.8, 2.2, 19.0), (3.8, 2.2, 19.9), 1.3,
                   m["roof"], verts=12))
    return join_parts(P, "Building_B_Midrise")


def building_c(m):
    P = [box("ShopBody", (0, 0, 2.6), (9, 7.5, 5.2), m["cream"],
             bevel=0.08)]
    # Pitched roof prism.
    verts = [(-5.0, -4.3, 5.2), (5.0, -4.3, 5.2), (5.0, 4.3, 5.2),
             (-5.0, 4.3, 5.2), (-5.0, 0, 7.6), (5.0, 0, 7.6)]
    faces = [(0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5),
             (0, 3, 2, 1)]
    P.append(custom_mesh("ShopRoof", verts, faces, m["roof"]))
    P.append(box("ShopGlass", (-1.9, -3.82, 1.75), (4.6, 0.18, 2.9),
                 m["glass"]))
    P.append(box("ShopDoor", (2.7, -3.82, 1.55), (1.5, 0.18, 3.1),
                 m["teal"]))
    P.append(box("ShopSignBoard", (0, -3.95, 4.15), (6.8, 0.2, 1.0),
                 m["coral"]))
    P.append(star_prism("ShopStar", (-2.7, -4.08, 4.15), 0.36, 0.1,
                        m["yellow"]))
    for x in (-3.1, 3.1):
        P.append(box("UpperWindow", (x, -3.82, 3.1), (1.3, 0.16, 1.1),
                     m["glass_lit"]))
    P.append(box("Planter", (-1.9, -4.35, 0.35), (4.8, 0.7, 0.7),
                 m["concrete_dark"], bevel=0.05))
    for x in (-3.6, -1.9, -0.2):
        P.append(sphere("Shrub", (x, -4.35, 0.95), (0.55, 0.45, 0.42),
                        m["leaf"], seg=10, rings=8))
    return join_parts(P, "Building_C_Shop")


def car(m):
    P = []
    P.append(box("CarBody", (0, 0, 0.55), (1.82, 4.25, 0.62), m["coral"],
                 bevel=0.16))
    P.append(box("CarNose", (0, -1.95, 0.48), (1.7, 0.65, 0.5), m["coral"],
                 bevel=0.14))
    P.append(box("CarCabin", (0, 0.18, 1.08), (1.62, 2.15, 0.62), m["glass"],
                 bevel=0.14))
    P.append(box("CarRoof", (0, 0.22, 1.43), (1.5, 1.85, 0.12), m["coral"],
                 bevel=0.05))
    for sx in (1, -1):
        for sy in (1, -1):
            P.append(cyl_x("Wheel", (0.88*sx, 1.42*sy, 0.36), 0.36, 0.24,
                           m["dark"], verts=14))
            P.append(cyl_x("Hubcap", (1.01*sx, 1.42*sy, 0.36), 0.17, 0.03,
                           m["white"], verts=10))
        P.append(sphere("Headlight", (0.58*sx, -2.28, 0.62),
                        (0.17, 0.07, 0.13), m["lamp_glow"], seg=10, rings=8))
        P.append(box("TailLight", (0.58*sx, 2.14, 0.68), (0.36, 0.06, 0.14),
                     m["red_light"]))
        P.append(box("Mirror", (1.0*sx, -0.72, 1.12), (0.2, 0.08, 0.14),
                     m["dark"]))
    P.append(box("Grille", (0, -2.3, 0.42), (0.95, 0.06, 0.22), m["dark"]))
    P.append(box("Plate", (0, -2.32, 0.24), (0.52, 0.04, 0.16), m["white"]))
    return join_parts(P, "Car")


def npc(m, name, skin_key, shirt, pants, hair_style):
    P = []
    for s in (1, -1):
        P.append(segment("NpcLeg", (0.11*s, 0, 0.82), (0.12*s, 0, 0.10),
                         0.085, 0.065, pants, verts=8))
        P.append(box("NpcShoe", (0.12*s, -0.05, 0.05), (0.13, 0.27, 0.10),
                     m["white"], bevel=0.03))
        P.append(segment("NpcArm", (0.27*s, 0, 1.34), (0.36*s, 0.02, 0.86),
                         0.065, 0.052, shirt, verts=8))
        P.append(sphere("NpcHand", (0.37*s, 0.02, 0.80), (0.055, 0.05, 0.07),
                        m[skin_key], seg=8, rings=6))
    P.append(box("NpcTorso", (0, 0, 1.12), (0.46, 0.27, 0.62), shirt,
                 bevel=0.07))
    P.append(sphere("NpcHead", (0, 0, 1.62), (0.155, 0.145, 0.17),
                    m[skin_key], seg=12, rings=10))
    if hair_style == "cap":
        P.append(sphere("NpcHair", (0, 0.025, 1.70), (0.165, 0.155, 0.13),
                        m["hair"], seg=12, rings=10))
        P.append(box("CapBrim", (0, -0.19, 1.72), (0.24, 0.16, 0.035),
                     m["coral"]))
    else:
        P.append(sphere("NpcHair", (0, 0.04, 1.68), (0.17, 0.16, 0.17),
                        m["hair"], seg=12, rings=10))
        P.append(sphere("HairBun", (0, 0.16, 1.80), (0.09, 0.09, 0.09),
                        m["hair"], seg=10, rings=8))
    for s in (1, -1):
        P.append(sphere("NpcEye", (0.055*s, -0.14, 1.64), (0.016, 0.01, 0.022),
                        m["dark"], seg=8, rings=6))
    return join_parts(P, name)


def tree(m):
    P = [segment("Trunk", (0, 0, 0), (0.12, 0.05, 2.3), 0.30, 0.19,
                 m["trunk"], verts=9)]
    branches = [((0.1, 0.04, 1.9), (-1.05, -0.3, 3.1)),
                ((0.12, 0.05, 2.15), (1.15, 0.25, 3.35)),
                ((0.12, 0.05, 2.3), (0.15, -0.75, 3.8)),
                ((0.1, 0.04, 2.0), (-0.25, 0.95, 3.3))]
    for a, b in branches:
        P.append(segment("Branch", a, b, 0.13, 0.07, m["trunk"], verts=7))
    canopy = [((0, 0, 4.15), (1.75, 1.6, 1.45), "leaf"),
              ((-1.25, -0.35, 3.55), (1.1, 1.0, 0.95), "leaf_light"),
              ((1.3, 0.3, 3.8), (1.15, 1.05, 1.0), "leaf"),
              ((0.15, -1.05, 3.7), (1.0, 0.9, 0.9), "leaf_light"),
              ((-0.2, 1.05, 3.85), (1.05, 0.95, 0.92), "leaf")]
    for loc, scale, key in canopy:
        P.append(sphere("Canopy", loc, scale, m[key], seg=12, rings=9))
    P.append(segment("PlanterRing", (0, 0, 0.02), (0, 0, 0.30), 0.85, 0.95,
                     m["concrete_dark"], verts=14))
    return join_parts(P, "Tree")


def lamp(m):
    P = [segment("LampPole", (0, 0, 0), (0, 0, 5.6), 0.11, 0.08, m["dark"],
                 verts=10),
         segment("LampBase", (0, 0, 0), (0, 0, 0.55), 0.24, 0.16, m["dark"],
                 verts=10),
         segment("LampArm", (0, 0, 5.55), (0, -1.55, 5.95), 0.07, 0.055,
                 m["dark"], verts=8),
         box("LampHead", (0, -1.75, 5.92), (0.42, 0.85, 0.18), m["dark"],
             bevel=0.05),
         box("LampBulb", (0, -1.75, 5.80), (0.32, 0.68, 0.08),
             m["lamp_glow"])]
    return join_parts(P, "StreetLamp")


def sign(m):
    P = [segment("SignPole", (0, 0, 0), (0, 0, 3.4), 0.07, 0.06, m["dark"],
                 verts=8),
         box("SignBoard", (0, 0, 3.05), (2.3, 0.12, 0.95), m["teal"],
             bevel=0.05),
         box("SignStripe", (0.25, -0.075, 3.05), (1.45, 0.03, 0.34),
             m["white"]),
         star_prism("SignStar", (-0.82, -0.09, 3.05), 0.30, 0.05,
                    m["yellow"]),
         box("SignArrow", (0.62, -0.08, 2.42), (1.15, 0.08, 0.34),
             m["yellow"], bevel=0.03)]
    P.append(spike("ArrowTip", (1.2, -0.08, 2.42), (1.62, -0.08, 2.42), 0.24,
                   m["yellow"], verts=4))
    return join_parts(P, "CitySign")


def traffic_light(m):
    P = [segment("TrafficPole", (0, 0, 0), (0, 0, 5.4), 0.10, 0.08,
                 m["dark"], verts=10),
         segment("TrafficArm", (0, 0, 5.35), (0, -3.1, 5.55), 0.07, 0.06,
                 m["dark"], verts=8),
         box("TrafficBox", (0, -3.1, 4.85), (0.42, 0.34, 1.15), m["dark"],
             bevel=0.05)]
    for i, key in enumerate(("red_light", "amber_light", "green_light")):
        P.append(cyl_y("TrafficLamp", (0, -3.30, 5.22 - i*0.38), 0.125, 0.07,
                       m[key], verts=12))
    return join_parts(P, "TrafficLight")


def road(m):
    P = [box("RoadSlab", (0, 0, 0.03), (9, 14, 0.06), m["asphalt"]),
         box("SidewalkL", (-5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"]),
         box("SidewalkR", (5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"])]
    for i in range(5):
        P.append(box("LaneDash", (0, -5.6 + i*2.8, 0.075), (0.22, 1.5, 0.03),
                     m["yellow"]))
    for i in range(6):
        P.append(box("CrosswalkStripe", (-3.6 + i*1.45, -6.1, 0.075),
                     (0.85, 1.1, 0.03), m["white"]))
    return join_parts(P, "RoadSegment")


def build_city():
    clear_scene()
    m = city_materials()
    shirt_a = mat("NpcShirtA", (0.10, 0.55, 0.75), 0.8)
    pants_a = mat("NpcPantsA", (0.16, 0.18, 0.30), 0.85)
    shirt_b = mat("NpcShirtB", (0.85, 0.55, 0.12), 0.8)
    pants_b = mat("NpcPantsB", (0.25, 0.45, 0.30), 0.85)
    pieces = [building_a(m), building_b(m), building_c(m), car(m),
              npc(m, "NPC_A", "skin_a", shirt_a, pants_a, "cap"),
              npc(m, "NPC_B", "skin_b", shirt_b, pants_b, "bun"),
              tree(m), lamp(m), sign(m), traffic_light(m), road(m)]
    # Preview lineup along X. Each piece keeps its own ground-center origin,
    # so Godot code can place the named nodes anywhere.
    offsets = [-42, -27, -15.5, -8.5, -5.6, -4.4, -1.8, 1.2, 4.2, 7.4, 15.5]
    for obj, x in zip(pieces, offsets):
        obj.location.x = x
    export_glb("city_kit", pieces, os.path.join(MODELS, "city_kit.glb"),
               blend_name="city_kit.blend")


def main():
    build_starboy()
    build_monster()
    build_weapons()
    build_city()
    METRICS["limitations"] = [
        "Rigid vertex-group skinning: each body part follows one bone, so "
        "joints stay chunky-stylized rather than smoothly deforming.",
        "No facial blendshapes, finger bones, or cloth simulation.",
        "NPCs in the city kit are static poses without rigs.",
        "Materials are flat colors with emissive accents; no textures.",
        "Weapons are separate GLB files with grip origins; attach them to a "
        "hand bone in Godot and tune the offset per weapon.",
        "City kit pieces arrive in a preview lineup; reposition the named "
        "nodes when building streets.",
    ]
    with open(os.path.join(DOCS, "asset_metrics.json"), "w") as fh:
        json.dump(METRICS, fh, indent=2)
    print("METRICS written", os.path.join(DOCS, "asset_metrics.json"))


main()
