"""Armature construction and smooth skinning weights."""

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


def smooth_skin(body, arm, blend_scale=0.42, min_radius=0.035,
                max_radius=0.18):
    """Blend rigid part weights across major joints.

    Every part starts assigned to one primary bone. Vertices near a joint
    shared with a parent or child bone gain that bone as a second, third
    or fourth influence with a smooth falloff, so elbows, knees, hips,
    shoulders, spine, neck, wrists, ankles, jaw and tail roots deform
    instead of folding at a hard seam. Accessories far from a joint keep
    their single rigid weight. Weights are pruned, capped at four
    influences and normalized for glTF JOINTS_0 and WEIGHTS_0.
    """
    bones = {b.name: b for b in arm.data.bones}
    children = {name: [] for name in bones}
    for bone in arm.data.bones:
        if bone.parent:
            children[bone.parent.name].append(bone.name)
    lengths = {name: max((b.tail_local - b.head_local).length, 0.01)
               for name, b in bones.items()}
    group_names = [vg.name for vg in body.vertex_groups]
    assignments = {}
    multi = 0
    total_influences = 0
    max_influences = 0
    for vert in body.data.vertices:
        primary = None
        best = -1.0
        for element in vert.groups:
            name = group_names[element.group]
            if name in bones and element.weight > best:
                primary = name
                best = element.weight
        if primary is None:
            continue
        weights = {primary: 1.0}
        neighbours = []
        parent = bones[primary].parent
        if parent:
            neighbours.append((parent.name, bones[primary].head_local, 1.0))
            # Siblings and the grandparent share the same joint area, so
            # shoulder, hip and spine vertices can reach three or four
            # influences instead of stopping at two.
            for sibling in children[parent.name]:
                if sibling != primary:
                    neighbours.append((sibling,
                                       bones[primary].head_local, 0.55))
            if parent.parent:
                neighbours.append((parent.parent.name,
                                   bones[parent.name].head_local, 0.6))
        for child in children[primary]:
            neighbours.append((child, bones[child].head_local, 1.0))
            for grandchild in children[child]:
                neighbours.append((grandchild,
                                   bones[child].head_local, 0.5))
        major = ("UpperArm", "Forearm", "Thigh", "Shin", "Spine",
                 "Chest", "Head", "Hips")
        for other, joint, strength in neighbours:
            # Never blend across the body midline. Sibling shoulders
            # and thighs used to steal opposite side influence and
            # drag deltoids and hips across the torso.
            if (primary.endswith(".L") and other.endswith(".R")) or \
                    (primary.endswith(".R") and other.endswith(".L")):
                continue
            # Shoulder, elbow, hip and knee seams get a wider, softer
            # blend than wrists, ankles, jaw and tail roots, so the
            # big joints fold like flesh instead of hinged parts.
            is_major = (primary.startswith(major)
                        and other.startswith(major))
            radius_scale = 1.38 if is_major else 1.0
            weight_scale = 0.66 if is_major else 0.52
            falloff_power = 1.12 if is_major else 1.35
            radius = min(max(blend_scale * radius_scale
                             * min(lengths[primary], lengths[other]),
                             min_radius), max_radius)
            dist = (vert.co - joint).length
            if dist < radius:
                falloff = 1.0 - dist / radius
                weights[other] = max(weights.get(other, 0.0),
                                     strength * weight_scale
                                     * falloff ** falloff_power)
        # Keep the primary plus the three strongest neighbours.
        ranked = sorted(weights.items(),
                        key=lambda item: (item[0] != primary, -item[1]))
        kept = dict(ranked[:4])
        kept = {k: v for k, v in kept.items() if v >= 0.02 or k == primary}
        total = sum(kept.values())
        kept = {k: v / total for k, v in kept.items()}
        if len(kept) > 1:
            multi += 1
        total_influences += len(kept)
        max_influences = max(max_influences, len(kept))
        for name, weight in kept.items():
            assignments.setdefault(name, []).append((vert.index, weight))
    all_indices = list(range(len(body.data.vertices)))
    for vg in body.vertex_groups:
        vg.remove(all_indices)
    for name, entries in assignments.items():
        vg = body.vertex_groups.get(name)
        if vg is None:
            vg = body.vertex_groups.new(name=name)
        by_weight = {}
        for index, weight in entries:
            by_weight.setdefault(round(weight, 4), []).append(index)
        for weight, indices in by_weight.items():
            vg.add(indices, weight, "REPLACE")
    stats = {
        "vertices": len(body.data.vertices),
        "multi_influence_vertices": multi,
        "multi_influence_fraction": round(
            multi / max(len(body.data.vertices), 1), 4),
        "average_influences": round(
            total_influences / max(len(body.data.vertices), 1), 3),
        "max_influences": max_influences,
    }
    body["skinning_stats"] = json.dumps(stats)
    print("SMOOTH_SKIN", body.name, stats)
    return stats
