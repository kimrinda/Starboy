"""Reimport exported GLBs and verify clips, orientation and textures.

Run: blender -b --factory-startup -noaudio --python blender/verify_assets.py
Prints one JSON object per file: objects, triangles, rest bbox, embedded
images, alpha modes, material front/back positions in Godot axes, skin
weight influence counts from JOINTS_0 and WEIGHTS_0, and for each
animation clip the largest pose-bone head movement between sampled
frames. A frozen clip, a wrong facing, a missing required clip or
secondary bone, more than four influences, or a rigged mesh with almost
no multi influence vertices fails the check.

Orientation contract checked here, in Godot axes after glTF conversion:
- starboy Glasses at positive Z, BackpackRed at negative Z (faces +Z,
  gameplay applies child yaw PI; do not flip the GLB)
- giant_monster ChestCore, MonsterEye and WeakPoint at positive Z
  (faces +Z, child yaw 0)
- weapons extend further toward positive Z than negative Z (muzzle +Z,
  gameplay applies child yaw PI)
- city leaf materials use alphaMode MASK with COLOR_0 wind weights
"""

import glob
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def gltf_json(path):
    with open(path, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + json_len])


COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
             5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
TYPE_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_accessor(gltf, binary, index):
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    fmt, size = COMPONENT[acc["componentType"]]
    count = TYPE_COUNT[acc["type"]]
    stride = view.get("byteStride", size * count)
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    values = []
    for i in range(acc["count"]):
        chunk = binary[base + i * stride:
                       base + i * stride + size * count]
        values.append(struct.unpack("<" + fmt * count, chunk))
    if acc.get("normalized"):
        peak = float(2 ** (8 * size) - 1)
        values = [tuple(v / peak for v in item) for item in values]
    return values


def weight_stats(path, gltf):
    """Influence counts straight from the exported skin attributes."""
    with open(path, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    offset = 20 + json_len
    bin_len = struct.unpack("<I", data[offset:offset + 4])[0]
    binary = data[offset + 8:offset + 8 + bin_len]
    verts = 0
    multi = 0
    max_influences = 0
    total_influences = 0
    for mesh in gltf.get("meshes", []):
        for prim in mesh["primitives"]:
            attrs = prim["attributes"]
            if "JOINTS_0" not in attrs or "WEIGHTS_0" not in attrs:
                continue
            weights = read_accessor(gltf, binary, attrs["WEIGHTS_0"])
            for item in weights:
                influences = sum(1 for w in item if w > 0.001)
                verts += 1
                multi += 1 if influences > 1 else 0
                total_influences += influences
                max_influences = max(max_influences, influences)
    if not verts:
        return None
    return {
        "skinned_vertices": verts,
        "multi_influence_vertices": multi,
        "multi_influence_fraction": round(multi / verts, 4),
        "average_influences": round(total_influences / verts, 3),
        "max_influences": max_influences,
    }


def material_z_ranges(gltf):
    """Godot Z range per material name, from POSITION accessor bounds."""
    ranges = {}
    for mesh in gltf.get("meshes", []):
        for prim in mesh["primitives"]:
            if "material" not in prim:
                continue
            name = gltf["materials"][prim["material"]].get("name", "")
            acc = gltf["accessors"][prim["attributes"]["POSITION"]]
            lo, hi = acc["min"][2], acc["max"][2]
            if name in ranges:
                lo = min(lo, ranges[name][0])
                hi = max(hi, ranges[name][1])
            ranges[name] = [round(lo, 3), round(hi, 3)]
    return ranges


def check(path):
    clear()
    bpy.ops.import_scene.gltf(filepath=path)
    # The glTF importer adds an Icosphere bone-shape helper; it is not in
    # the GLB file, so exclude it from counts and bounds.
    meshes = [o for o in bpy.data.objects
              if o.type == "MESH" and o.name != "Icosphere"]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons)
               for o in meshes)
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for obj in meshes:
        for vert in obj.data.vertices:
            world = obj.matrix_world @ vert.co
            lo = Vector(map(min, lo, world))
            hi = Vector(map(max, hi, world))
    gltf = gltf_json(path)
    result = {
        "file": os.path.relpath(path, ROOT),
        "objects": sorted(o.name for o in bpy.data.objects
                          if o.name != "Icosphere"),
        "triangles": tris,
        "rest_bbox_min": [round(v, 3) for v in lo],
        "rest_bbox_max": [round(v, 3) for v in hi],
        "images": [i.get("name", "") for i in gltf.get("images", [])],
        "alpha_modes": {m.get("name", ""): m.get("alphaMode", "OPAQUE")
                        for m in gltf.get("materials", [])
                        if m.get("alphaMode")},
        "material_godot_z": material_z_ranges(gltf),
        "clips": {},
        "weights": weight_stats(path, gltf),
    }
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if arms:
        arm = arms[0]
        result["bones"] = [b.name for b in arm.data.bones]
        if not arm.animation_data:
            arm.animation_data_create()
        for action in sorted(bpy.data.actions, key=lambda a: a.name):
            start, end = action.frame_range
            samples = []
            for step in range(9):
                frame = start + (end - start) * step / 8
                arm.animation_data.action = action
                bpy.context.scene.frame_set(int(round(frame)))
                bpy.context.view_layer.update()
                samples.append({
                    pb.name: (arm.matrix_world @ pb.head).copy()
                    for pb in arm.pose.bones})
            move = 0.0
            for bone in samples[0]:
                for a in samples:
                    for b in samples:
                        move = max(move, (a[bone] - b[bone]).length)
            result["clips"][action.name] = {
                "frames": [int(start), int(end)],
                "max_bone_move_m": round(move, 4),
            }
    return result


def orientation_failures(result):
    failures = []
    name = os.path.basename(result["file"])
    z = result["material_godot_z"]
    if name == "starboy.glb":
        if z.get("Glasses", [0, 0])[0] < -0.05:
            failures.append("starboy glasses not at +Z Godot")
        if z.get("BackpackRed", [0, 0])[1] > -0.05:
            failures.append("starboy backpack not at -Z Godot")
    if name == "giant_monster.glb":
        for mat_name in ("ChestCore", "MonsterEye", "WeakPoint"):
            if z.get(mat_name, [0, 0])[0] < 0.2:
                failures.append("monster " + mat_name + " not at +Z Godot")
        for clip in ("Walk", "Stagger", "Kneel", "Hurt", "Attack",
                     "Death", "Throw", "Climb", "Enrage"):
            if clip not in result["clips"]:
                failures.append("monster missing clip " + clip)
        for bone in ("Jaw", "Tail", "TailMid", "TailTip", "Ear.L",
                     "Ear.R", "Toe.L", "Toe.R"):
            if bone not in result.get("bones", []):
                failures.append("monster missing secondary bone " + bone)
        if not result["images"]:
            failures.append("monster has no embedded skin textures")
    if name == "starboy.glb":
        for clip in ("Idle", "Walk", "Run", "Aim", "Shoot", "Reload",
                     "Equip", "Landing", "TurnLeft", "TurnRight",
                     "Death"):
            if clip not in result["clips"]:
                failures.append("starboy missing clip " + clip)
        for bone in ("Scarf", "ScarfTip", "Backpack", "Hair", "Ear.L",
                     "Ear.R", "Hand.L", "Hand.R"):
            if bone not in result.get("bones", []):
                failures.append("starboy missing secondary bone " + bone)
    if name.startswith("npc_") and name.endswith(".glb"):
        for clip in ("Idle", "Walk", "Run", "Panic", "Fall", "Phone",
                     "Chat", "Wave", "Point"):
            if clip not in result["clips"]:
                failures.append(name + " missing clip " + clip)
        for bone in ("Hand.L", "Hand.R"):
            if bone not in result.get("bones", []):
                failures.append(name + " missing secondary bone " + bone)
        if not any(b in result.get("bones", [])
                   for b in ("Bag", "Backpack", "HairTail")):
            failures.append(name + " has no accessory secondary bone")
    weights = result.get("weights")
    if result.get("bones"):
        if not weights:
            failures.append(name + " has bones but no skin weights")
        else:
            if weights["max_influences"] > 4:
                failures.append(name + " exceeds four influences")
            if weights["multi_influence_fraction"] < 0.08:
                failures.append(
                    name + " skinning is effectively rigid: "
                    + str(weights["multi_influence_fraction"]))
    if "weapons" in result["file"]:
        lo = min(v[0] for v in z.values())
        hi = max(v[1] for v in z.values())
        if hi < abs(lo):
            failures.append(name + " muzzle not toward +Z Godot")
    if name == "city_kit.glb":
        for mat_name in ("LeavesWindAlpha", "BlossomWindAlpha",
                         "PineNeedlesWindAlpha", "PalmFrondsWindAlpha"):
            if result["alpha_modes"].get(mat_name) != "MASK":
                failures.append(mat_name + " alphaMode is not MASK")
        for node in ("Tree", "Tree_B_Blossom", "Tree_C_Pine",
                     "Tree_D_Palm", "Building_A_Tower",
                     "Building_D_GlassTower", "RoadSegment"):
            if node not in result["objects"]:
                failures.append("city_kit missing node " + node)
        if len(result["images"]) < 20:
            failures.append("city_kit embedded textures missing")
    return failures


def main():
    paths = sorted(glob.glob(os.path.join(ROOT, "assets", "models",
                                         "*.glb")))
    paths += sorted(glob.glob(os.path.join(
        ROOT, "assets", "models", "weapons", "*.glb")))
    failures = []
    total = 0
    for path in paths:
        result = check(path)
        total += result["triangles"]
        print("VERIFY", json.dumps(result))
        for clip, info in result["clips"].items():
            if info["max_bone_move_m"] < 0.01:
                failures.append(result["file"] + ":" + clip + " frozen")
        failures += orientation_failures(result)
    print("VERIFY_TOTAL_TRIS", total)
    if failures:
        print("VERIFY_FAILED", "; ".join(failures))
        sys.exit(1)
    print("VERIFY_OK clips move, orientation and textures checked")


main()
