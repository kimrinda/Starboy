"""GLB contract validation. The glTF parsing half is pure Python; check() and monster_contract() need Blender for evaluated pose sampling."""

import json
import math
import os
import re
import struct

try:
    import bpy
except ImportError:  # pure tests import this module without Blender
    bpy = None
try:
    from mathutils import Euler, Quaternion, Vector
except ImportError:
    Euler = Quaternion = Vector = None

COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
             5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
TYPE_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
VEHICLES = ("Car", "Car_B_Taxi", "Car_C_Van", "Car_Police",
            "Car_Ambulance", "Car_Delivery", "Car_Firetruck",
            "Car_Garbage", "Car_Truck", "Car_Hatchback",
            "Car_Sports", "EvacuationBus")
CLEAN_VEHICLES = VEHICLES[:-1]
CITY_KIT_NODES = (
    "Tree", "Tree_B_Blossom", "Tree_C_Pine", "Tree_D_Palm",
    "Building_A_Tower", "Building_B_Midrise", "Building_C_Shop",
    "Building_D_GlassTower", "Building_E_BrickWalkup",
    "Building_F_Cafe", "RoadSegment", "EvacuationBus",
    "Filler_LowA", "Filler_WideA", "Filler_SkyscraperA",
    "Filler_SkyscraperE", "Filler_KayKitA", "Filler_KayKitH",
    "ConstructionBarrier", "ConstructionCone", "ConstructionLight",
    "ConstructionFence", "StopSign", "CurvedStreetLamp",
    "ElectricityPole") + CLEAN_VEHICLES
MONSTER_CLIPS = ("Idle", "Walk", "Attack", "Death", "Roar", "Hurt",
                 "Stagger", "Kneel", "TailSweep")
MONSTER_BONES = ("base", "back1", "back2", "tail1", "tail2", "tail3",
                 "neck1", "neck2", "neck3", "jaw_lower", "jaw_upper",
                 "tongue", "leg_front_foot.L", "leg_front_foot.R",
                 "leg_back_foot.L", "leg_back_foot.R",
                 "wing_upper.L", "wing_upper.R")
WHEEL_NAMES = ("Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR")
FENDER_NAMES = ("Fender_FL", "Fender_FR", "Fender_RL", "Fender_RR")
PAINT_MATERIALS = ("BusPaint",)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def gltf_json(path):
    with open(path, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + json_len])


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


def gltf_binary(path, gltf):
    with open(path, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    offset = 20 + json_len
    bin_len = struct.unpack("<I", data[offset:offset + 4])[0]
    return data[offset + 8:offset + 8 + bin_len]


def vehicle_contract(path, gltf):
    """Wheel, fender and paint contract straight from the GLB graph.

    Blender reimport renames duplicate node names with suffixes, so
    this reads the exported node graph where every vehicle subtree
    carries the exact Wheel_FL style names.
    """
    binary = gltf_binary(path, gltf)
    nodes = gltf.get("nodes", [])
    materials = gltf.get("materials", [])
    contract = {"vehicles": {}, "wheel_arch_nodes": [
        n.get("name", "") for n in nodes
        if n.get("name", "").startswith("WheelArch")]}
    for index, node in enumerate(nodes):
        name = node.get("name", "")
        if name not in VEHICLES:
            continue
        children = [nodes[c] for c in node.get("children", [])]
        wheels = {}
        fenders = {}
        for child in children:
            child_name = child.get("name", "")
            if child_name in WHEEL_NAMES:
                wheels[child_name] = [round(v, 3) for v in
                                      child.get("translation", [0, 0, 0])]
            if child_name in FENDER_NAMES:
                fenders[child_name] = child
        # Fender band thickness and top half coverage from the paint
        # primitive positions in fender local space, Godot Y up.
        fender_stats = {}
        for fender_name, fender in fenders.items():
            mesh = gltf["meshes"][fender["mesh"]]
            for prim in mesh["primitives"]:
                mat_name = materials[prim["material"]].get("name", "")
                if mat_name not in PAINT_MATERIALS:
                    continue
                positions = read_accessor(
                    gltf, binary, prim["attributes"]["POSITION"])
                radii = [math.hypot(v[1], v[2]) for v in positions]
                fender_stats[fender_name] = {
                    "radial_thickness_m": round(max(radii) - min(radii), 4),
                    "min_local_y_m": round(min(v[1] for v in positions), 4),
                }
        # Bounds from the whole vehicle subtree. Clean fleet roots
        # carry no mesh of their own, the body is a child node.
        bounds_min = [1e9, 1e9, 1e9]
        bounds_max = [-1e9, -1e9, -1e9]
        stack = [(node, [0.0, 0.0, 0.0])]
        while stack:
            current, offset = stack.pop()
            trans = current.get("translation", [0.0, 0.0, 0.0])
            here = [offset[i] + trans[i] for i in range(3)]
            if "mesh" in current:
                for prim in gltf["meshes"][current["mesh"]]["primitives"]:
                    acc = gltf["accessors"][prim["attributes"]["POSITION"]]
                    for axis in range(3):
                        bounds_min[axis] = min(
                            bounds_min[axis], here[axis] + acc["min"][axis])
                        bounds_max[axis] = max(
                            bounds_max[axis], here[axis] + acc["max"][axis])
            for child_index in current.get("children", []):
                stack.append((nodes[child_index], here))
        size = [bounds_max[i] - bounds_min[i] for i in range(3)]
        contract["vehicles"][name] = {
            "child_nodes": sorted(c.get("name", "") for c in children),
            "wheels_godot_local": wheels,
            "fenders": fender_stats,
            "body_length_m": round(size[2], 3),
            "body_width_m": round(size[0], 3),
            "body_height_m": round(size[1], 3),
            "ground_min_y_m": round(bounds_min[1], 3),
        }
    contract["paint_materials"] = {}
    for material in materials:
        if material.get("name") in PAINT_MATERIALS:
            clearcoat = material.get("extensions", {}).get(
                "KHR_materials_clearcoat", {})
            pbr = material.get("pbrMetallicRoughness", {})
            contract["paint_materials"][material["name"]] = {
                "clearcoat": clearcoat.get("clearcoatFactor"),
                "clearcoat_roughness": clearcoat.get(
                    "clearcoatRoughnessFactor"),
                "metallic": pbr.get("metallicFactor"),
                "has_base_color_texture": "baseColorTexture" in pbr,
                "has_normal_texture": "normalTexture" in material,
            }
    contract["panel_paint_images"] = [
        i.get("name", "") for i in gltf.get("images", [])
        if "vehicle_" in i.get("name", "")
        and "paint" in i.get("name", "")]
    return contract


def monster_contract(arm, meshes, height_m):
    """Sole clearance, jaw reach and tail sweep from posed frames.

    Cethiel rig contract: foot bones are leg_front_foot and
    leg_back_foot, jaw bones are jaw_lower and jaw_upper, tail is
    tail1 to tail3. Blender forward is minus Y.
    """
    contract = {"foot_min_z_m": {}, "overall_min_z_m": {},
                "jaw": {}, "tail": {}}
    body = max(meshes, key=lambda o: len(o.data.vertices))
    group_names = {vg.index: vg.name for vg in body.vertex_groups}
    foot_indices = []
    for vert in body.data.vertices:
        for element in vert.groups:
            if "foot" in group_names.get(element.group, "") and \
                    element.weight > 0.5:
                foot_indices.append(vert.index)
                break
    actions = {a.name: a for a in bpy.data.actions}
    for clip in MONSTER_CLIPS:
        action = actions.get(clip)
        if action is None:
            continue
        start, end = action.frame_range
        arm.animation_data.action = action
        if action.slots:
            arm.animation_data.action_slot = action.slots[0]
        sole_lowest = 1e9
        overall_lowest = 1e9
        jaw_forward = 1e9
        jaw_lowest = 1e9
        tail_x = []
        for frame in range(int(start), int(end) + 1):
            bpy.context.scene.frame_set(frame)
            bpy.context.view_layer.update()
            depsgraph = bpy.context.evaluated_depsgraph_get()
            evaluated = body.evaluated_get(depsgraph)
            eval_mesh = evaluated.to_mesh()
            matrix = evaluated.matrix_world
            points = [matrix @ v.co for v in eval_mesh.vertices]
            sole_lowest = min(sole_lowest,
                              min(points[i].z for i in foot_indices))
            overall_lowest = min(overall_lowest,
                                 min(point.z for point in points))
            evaluated.to_mesh_clear()
            jaw_tip = arm.matrix_world @ arm.pose.bones["jaw_lower"].tail
            jaw_forward = min(jaw_forward, jaw_tip.y)
            jaw_lowest = min(jaw_lowest, jaw_tip.z)
            tail_tip = arm.matrix_world @ arm.pose.bones["tail3"].tail
            tail_x.append(tail_tip.x)
        contract["foot_min_z_m"][clip] = round(sole_lowest, 4)
        contract["overall_min_z_m"][clip] = round(overall_lowest, 4)
        contract["jaw"][clip] = {
            "forward_y_blender": round(jaw_forward, 3),
            "lowest_z_m": round(jaw_lowest, 3),
        }
        contract["tail"][clip] = {
            "lateral_x_span_m": [round(min(tail_x), 3),
                                 round(max(tail_x), 3)],
        }
    tail_length = 0.0
    for name in ("tail1", "tail2", "tail3"):
        bone = arm.data.bones[name]
        tail_length += (bone.tail_local - bone.head_local).length
    contract["tail_bone_length_m"] = round(tail_length, 3)
    contract["body_height_m"] = round(height_m, 3)
    contract["tail_to_height_ratio"] = round(tail_length / height_m, 4)
    return contract


def check(path, root):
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
        "file": os.path.relpath(path, root),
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
        "markers": {n.get("name", ""): n.get("translation", [0, 0, 0])
                    for n in gltf.get("nodes", [])
                    if n.get("name") in ("Grip", "Muzzle", "Tip",
                                         "ArrowRest")},
    }
    if os.path.basename(path) == "city_kit.glb":
        result["vehicle_contract"] = vehicle_contract(path, gltf)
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
        if os.path.basename(path) == "giant_monster.glb":
            height = result["rest_bbox_max"][2] - result["rest_bbox_min"][2]
            result["monster_contract"] = monster_contract(arm, meshes,
                                                          height)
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
        for mat_name in ("WeakPointCrystal", "WeakPointBasalt"):
            if z.get(mat_name, [0, 0])[0] < 0.2:
                failures.append("monster " + mat_name + " not at +Z Godot")
        for clip in MONSTER_CLIPS:
            if clip not in result["clips"]:
                failures.append("monster missing clip " + clip)
        for bone in MONSTER_BONES:
            if bone not in result.get("bones", []):
                failures.append("monster missing bone " + bone)
        weights = result.get("weights") or {}
        if weights.get("multi_influence_fraction", 0) < 0.35:
            failures.append(
                "monster smooth skinning below 35 percent: "
                + str(weights.get("multi_influence_fraction")))
        contract = result.get("monster_contract", {})
        for clip, lowest in contract.get("foot_min_z_m", {}).items():
            if lowest < -0.06:
                failures.append(
                    "monster foot penetration in " + clip + ": "
                    + str(lowest))
        jaw = contract.get("jaw", {}).get("Attack", {})
        if jaw and jaw.get("forward_y_blender", 0) > -10.0:
            failures.append("monster Attack jaw reach too short: "
                            + str(jaw.get("forward_y_blender")))
        tail = contract.get("tail", {}).get("TailSweep", {})
        if tail:
            span = tail["lateral_x_span_m"]
            if span[1] - span[0] < 15.0:
                failures.append("monster TailSweep span too small: "
                                + str(span))
        if contract.get("tail_to_height_ratio", 0) < 0.35:
            failures.append("monster tail too short: "
                            + str(contract.get("tail_to_height_ratio")))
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
    if "weapons" in result["file"] and name != "bow.glb":
        markers = result.get("markers", {})
        muzzle = markers.get("Muzzle", markers.get("Tip"))
        if muzzle is not None:
            if muzzle[2] <= 0:
                failures.append(name + " muzzle marker not toward +Z Godot")
        else:
            lo = min(v[0] for v in z.values())
            hi = max(v[1] for v in z.values())
            if hi < abs(lo):
                failures.append(name + " muzzle not toward +Z Godot")
    if name == "city_kit.glb":
        for mat_name in ("LeavesWindAlpha", "BlossomWindAlpha",
                         "PineNeedlesWindAlpha", "PalmFrondsWindAlpha"):
            if result["alpha_modes"].get(mat_name) != "MASK":
                failures.append(mat_name + " alphaMode is not MASK")
        for node in CITY_KIT_NODES:
            if node not in result["objects"]:
                failures.append("city_kit missing node " + node)
        contract = result.get("vehicle_contract", {})
        if contract.get("wheel_arch_nodes"):
            failures.append("city_kit still has WheelArch nodes: "
                            + str(contract["wheel_arch_nodes"]))
        for vehicle in VEHICLES:
            info = contract.get("vehicles", {}).get(vehicle)
            if info is None:
                failures.append("city_kit missing vehicle " + vehicle)
                continue
            wheels = info["wheels_godot_local"]
            if sorted(wheels) != sorted(WHEEL_NAMES):
                failures.append(vehicle + " wheel nodes are "
                                + str(sorted(wheels)))
            for wheel_name, pos in wheels.items():
                left = wheel_name.endswith("L")
                front = wheel_name[6] == "F"
                if left and pos[0] <= 0:
                    failures.append(vehicle + " " + wheel_name
                                    + " not on Godot +X left side")
                if not left and pos[0] >= 0:
                    failures.append(vehicle + " " + wheel_name
                                    + " not on Godot -X right side")
                if front and pos[2] <= 0:
                    failures.append(vehicle + " " + wheel_name
                                    + " not toward Godot +Z front")
                if not front and pos[2] >= 0:
                    failures.append(vehicle + " " + wheel_name
                                    + " not toward Godot -Z rear")
                if pos[1] <= 0.2:
                    failures.append(vehicle + " " + wheel_name
                                    + " origin not at axle height")
            if vehicle == "EvacuationBus" and \
                    sorted(info["fenders"]) != sorted(FENDER_NAMES):
                failures.append(vehicle + " fender nodes are "
                                + str(sorted(info["fenders"])))
            if info.get("ground_min_y_m", 0) < -0.08:
                failures.append(vehicle + " sinks below ground: "
                                + str(info.get("ground_min_y_m")))
            if vehicle in CLEAN_VEHICLES and \
                    not 4.2 <= info.get("body_length_m", 0) <= 8.0:
                failures.append(vehicle + " length outside adult "
                                "fleet range: "
                                + str(info.get("body_length_m")))
            for fender_name, stats in info["fenders"].items():
                if stats["radial_thickness_m"] > 0.032:
                    failures.append(vehicle + " " + fender_name
                                    + " fender too thick: "
                                    + str(stats["radial_thickness_m"]))
                if stats["min_local_y_m"] < -0.03:
                    failures.append(vehicle + " " + fender_name
                                    + " fender below axle, not top half")
        bus = contract.get("vehicles", {}).get("EvacuationBus", {})
        if bus.get("body_length_m", 0) < 7.5:
            failures.append("EvacuationBus is not a dedicated long bus: "
                            + str(bus.get("body_length_m")))
        for paint in PAINT_MATERIALS:
            info = contract.get("paint_materials", {}).get(paint)
            if info is None:
                failures.append("city_kit missing paint material " + paint)
                continue
            if not info["clearcoat"] or info["clearcoat"] < 0.6:
                failures.append(paint + " clearcoat missing or weak")
            if not info["has_base_color_texture"] or \
                    not info["has_normal_texture"]:
                failures.append(paint + " panel seam texture missing")
        if len(contract.get("panel_paint_images", [])) < 3:
            failures.append("vehicle panel paint images missing")
        if len(result["images"]) < 20:
            failures.append("city_kit embedded textures missing")
    return failures


def check_gltf_only(path, root):
    """Pure Python subset of check(): no Blender, no pose sampling.

    Covers file structure, material Godot Z ranges, skin weight stats,
    clip and bone name presence, and the vehicle contract. It cannot
    prove clips move or feet stay grounded; that still needs the
    Blender check() above. Clip entries carry max_bone_move_m None so
    callers must not treat them as frozen or as moving.
    """
    gltf = gltf_json(path)
    result = {
        "file": os.path.relpath(path, root),
        "objects": sorted(n.get("name", "") for n in gltf.get("nodes", [])),
        "images": [i.get("name", "") for i in gltf.get("images", [])],
        "alpha_modes": {m.get("name", ""): m.get("alphaMode", "OPAQUE")
                        for m in gltf.get("materials", [])
                        if m.get("alphaMode")},
        "material_godot_z": material_z_ranges(gltf),
        "clips": {a.get("name", ""): {"max_bone_move_m": None}
                  for a in gltf.get("animations", [])},
        "weights": weight_stats(path, gltf),
        "markers": {n.get("name", ""): n.get("translation", [0, 0, 0])
                    for n in gltf.get("nodes", [])
                    if n.get("name") in ("Grip", "Muzzle", "Tip",
                                         "ArrowRest")},
    }
    skins = gltf.get("skins", [])
    if skins:
        nodes = gltf.get("nodes", [])
        result["bones"] = [nodes[j].get("name", "")
                           for j in skins[0].get("joints", [])]
    if os.path.basename(path) == "city_kit.glb":
        result["vehicle_contract"] = vehicle_contract(path, gltf)
    return result


def default_glb_paths(root):
    import glob
    paths = sorted(glob.glob(os.path.join(
        str(root), "assets", "models", "*.glb")))
    paths += sorted(glob.glob(os.path.join(
        str(root), "assets", "models", "weapons", "*.glb")))
    return paths


def verify(root, paths=(), expected_version=None, gltf_only=False,
           check_metrics=True):
    """Run the contract checks. Returns a list of failure strings.

    Same failure semantics as the monolith verifier main(): frozen
    clips, orientation failures, and a metrics version mismatch all
    fail. expected_version defaults to core.config.VERSION so builder
    and verifier can no longer drift apart.
    """
    from .core.config import VERSION
    if expected_version is None:
        expected_version = VERSION
    paths = list(paths) or default_glb_paths(root)
    failures = []
    total = 0
    for path in paths:
        if gltf_only:
            result = check_gltf_only(path, root)
        else:
            if bpy is None:
                raise SystemExit(
                    "full verify needs Blender; use --gltf-only for the "
                    "pure Python subset")
            result = check(path, root)
            total += result["triangles"]
        print("VERIFY", json.dumps(result))
        for clip, info in result["clips"].items():
            move = info.get("max_bone_move_m")
            if move is not None and move < 0.01:
                failures.append(result["file"] + ":" + clip + " frozen")
        found = orientation_failures(result)
        if gltf_only:
            # Pose sampled checks cannot run without Blender. The
            # tail ratio failure fires on a missing contract, so drop
            # exactly that sentinel and keep every structural failure.
            found = [f for f in found
                     if not f.startswith("monster tail too short: None")]
        failures += found
    if not gltf_only:
        print("VERIFY_TOTAL_TRIS", total)
    if check_metrics:
        metrics_path = os.path.join(str(root), "docs",
                                    "asset_metrics.json")
        try:
            with open(metrics_path) as fh:
                metrics = json.load(fh)
            if metrics.get("version") != expected_version:
                failures.append("asset_metrics version is "
                                + str(metrics.get("version"))
                                + ", want " + str(expected_version))
            monster_entry = metrics.get("assets", {}).get(
                "giant_monster", {})
            for clip in MONSTER_CLIPS:
                if clip not in monster_entry.get("clips", {}):
                    failures.append("asset_metrics monster missing clip "
                                    + clip)
            city_entry = metrics.get("assets", {}).get("city_kit", {})
            if "EvacuationBus" not in city_entry.get("objects", []):
                failures.append("asset_metrics city_kit missing "
                                "EvacuationBus")
        except Exception as exc:
            failures.append("asset_metrics unreadable: " + str(exc))
    return failures
