"""GLB export, metrics entry construction, and the vehicle node rename postprocess. Takes ctx."""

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


def mesh_tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def bbox(objects):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for obj in objects:
        if obj.type != "MESH":
            continue
        for vert in obj.data.vertices:
            world = obj.matrix_world @ vert.co
            lo = Vector(map(min, lo, world))
            hi = Vector(map(max, hi, world))
    return [round(v, 3) for v in lo], [round(v, 3) for v in hi]


def _with_descendants(objects):
    """Top level pieces plus every child, for selection and budgets.

    Vehicle wheel and fender child nodes must export with their body
    piece so Godot extraction by duplicate() keeps them.
    """
    out = []
    stack = list(objects)
    while stack:
        obj = stack.pop(0)
        if obj in out:
            continue
        out.append(obj)
        stack.extend(obj.children)
    return out


def _clean_node_name(name):
    # Blender forces unique object names, so the second vehicle wheel
    # becomes Wheel_FL.001 in Blender. The GLB contract wants the exact
    # name Wheel_FL inside every vehicle subtree, and glTF node names
    # may repeat across subtrees.
    return re.sub(r"^((?:Wheel|Fender)_(?:FL|FR|RL|RR))\.\d+$", r"\1",
                  name)


def _rename_glb_vehicle_nodes(filepath):
    with open(filepath, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    changed = False
    for node in gltf.get("nodes", []):
        cleaned = _clean_node_name(node.get("name", ""))
        if cleaned != node.get("name", ""):
            node["name"] = cleaned
            changed = True
    for mesh in gltf.get("meshes", []):
        cleaned = _clean_node_name(mesh.get("name", ""))
        if cleaned != mesh.get("name", ""):
            mesh["name"] = cleaned
            changed = True
    if not changed:
        return
    payload = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    payload += b" " * ((4 - len(payload) % 4) % 4)
    rest = data[20 + json_len:]
    total = 12 + 8 + len(payload) + len(rest)
    with open(filepath, "wb") as fh:
        fh.write(b"glTF" + struct.pack("<II", 2, total))
        fh.write(struct.pack("<I", len(payload)) + b"JSON" + payload)
        fh.write(rest)


def export_glb(ctx, key, objects, filepath, armature=None, clips=None,
               blend_name=None, forward_godot=None, child_yaw_rad=None):
    bpy.context.view_layer.update()
    all_objects = _with_descendants(objects)
    lo, hi = bbox(all_objects)
    entry = {
        "file": os.path.relpath(filepath, ctx.config.root),
        "objects": [o.name for o in objects],
        "nodes": [_clean_node_name(o.name) for o in all_objects],
        "object_triangles": {o.name: mesh_tris(o) for o in all_objects
                             if o.type == "MESH"},
        "triangles": sum(mesh_tris(o) for o in all_objects
                         if o.type == "MESH"),
        "bbox_min": lo, "bbox_max": hi,
        "size_m": [round(hi[i] - lo[i], 3) for i in range(3)],
    }
    if armature:
        entry["bones"] = [b.name for b in armature.data.bones]
        entry["clips"] = clips or {}
        armature.data.pose_position = "POSE"
        for obj in all_objects:
            if obj.type == "MESH" and "skinning_stats" in obj:
                entry["skinning"] = json.loads(obj["skinning_stats"])
    if blend_name and not ctx.config.skip_blend:
        bpy.ops.wm.save_as_mainfile(
            filepath=os.path.join(ctx.config.blend_dir, blend_name),
            compress=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in all_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = armature or objects[0]
    bpy.ops.export_scene.gltf(
        filepath=filepath, export_format="GLB", export_yup=True,
        export_apply=False, export_animations=bool(armature),
        export_animation_mode="ACTIONS", export_skins=bool(armature),
        export_morph=False, export_cameras=False, export_lights=False,
        # Active vertex color only: tree Wind weights land in COLOR_0
        # instead of a fake white COLOR_0 plus COLOR_1.
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        use_selection=True)
    _rename_glb_vehicle_nodes(filepath)
    entry["bytes"] = os.path.getsize(filepath)
    if forward_godot is not None:
        entry["forward_godot"] = forward_godot
        entry["child_yaw_rad"] = child_yaw_rad
    # Embedded texture inventory straight from the exported file.
    with open(filepath, "rb") as fh:
        data = fh.read()
    json_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_len])
    images = []
    for image in gltf.get("images", []):
        view = gltf["bufferViews"][image["bufferView"]]
        info = dict(ctx.texture_inventory.get(image.get("name", ""), {}))
        info.update({"name": image.get("name", ""),
                     "mime": image.get("mimeType", ""),
                     "embedded_bytes": view["byteLength"]})
        images.append(info)
        ctx.metrics["textures"][image.get("name", "")] = info
    if images:
        entry["images"] = images
        entry["embedded_texture_bytes"] = sum(
            i["embedded_bytes"] for i in images)
    entry["materials"] = [m.get("name", "")
                          for m in gltf.get("materials", [])]
    ctx.metrics["assets"][key] = entry
    print("ASSET", key, entry["triangles"], "tris", entry["bytes"], "bytes")
    return entry
