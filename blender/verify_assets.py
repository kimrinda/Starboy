"""Reimport exported GLBs and verify clips actually move bones.

Run: blender -b --factory-startup -noaudio --python blender/verify_assets.py
Prints one JSON object per file: objects, triangles, rest bbox, and for
each animation clip the largest pose-bone head movement between sampled
frames. A clip with near-zero movement is frozen and fails the check.
"""

import glob
import json
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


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
    result = {
        "file": os.path.relpath(path, ROOT),
        "objects": sorted(o.name for o in bpy.data.objects
                          if o.name != "Icosphere"),
        "triangles": tris,
        "rest_bbox_min": [round(v, 3) for v in lo],
        "rest_bbox_max": [round(v, 3) for v in hi],
        "clips": {},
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


def main():
    paths = sorted(glob.glob(os.path.join(ROOT, "assets", "models", "*.glb")))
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
                failures.append(result["file"] + ":" + clip)
    print("VERIFY_TOTAL_TRIS", total)
    if failures:
        print("VERIFY_FAILED frozen clips:", ", ".join(failures))
        sys.exit(1)
    print("VERIFY_OK all clips move")


main()
