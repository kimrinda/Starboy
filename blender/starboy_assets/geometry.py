"""Primitive and profile geometry helpers. No ctx: these functions were already pure apart from bpy."""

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

from .core.config import D
from .core.rng import rng as _rng


def finish(obj, material, group=None, smooth=False, bevel=0.0):
    if material:
        obj.data.materials.append(material)
    if smooth or bevel > 0:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    if bevel > 0:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("soft_edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        weighted = obj.modifiers.new("weighted_normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=weighted.name)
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
           rot=(0, 0, 0), rough=0.0, rough_seed=1):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings,
                                         location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = Euler(rot)
    obj = finish(obj, material, group, smooth=True)
    if rough:
        roughen(obj, rough, rough_seed)
    return obj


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
    # Box projected UVs so textured materials work on custom geometry.
    uv = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        n = poly.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        others = [i for i in range(3) if i != axis]
        for loop_index in poly.loop_indices:
            vert = mesh.vertices[mesh.loops[loop_index].vertex_index]
            uv.data[loop_index].uv = (vert.co[others[0]] * 0.25 + 0.5,
                                      vert.co[others[1]] * 0.25 + 0.5)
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


def profile_prism(name, profile, width, material, group=None, bevel=0.035):
    """Extrude a vehicle side profile (y,z points) across x width."""
    half = width / 2
    verts = [(-half, y, z) for y, z in profile] + [(half, y, z) for y, z in profile]
    count = len(profile)
    faces = [tuple(range(count - 1, -1, -1)), tuple(range(count, count * 2))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, j, j + count, i + count))
    obj = custom_mesh(name, verts, faces, material, group=group, smooth=True)
    if bevel > 0:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mod = obj.modifiers.new("panel_soft_edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        weighted = obj.modifiers.new("weighted_normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=weighted.name)
        obj.select_set(False)
    return obj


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


def roughen(obj, amp, seed):
    """Deterministic vertex jitter along normals, breaks balloon forms."""
    rng = _rng(seed)
    mesh = obj.data
    mesh.calc_loop_triangles()
    for vert in mesh.vertices:
        n = vert.normal
        d = float(rng.uniform(-amp, amp))
        vert.co = (vert.co.x + n.x * d, vert.co.y + n.y * d,
                   vert.co.z + n.z * d)
    mesh.update()
    return obj


def quad(name, center, right, up, material, group=None, wind=0.0):
    """Single UV quad from center plus right and up half vectors."""
    c, r, u = Vector(center), Vector(right), Vector(up)
    verts = [tuple(c - r - u), tuple(c + r - u), tuple(c + r + u),
             tuple(c - r + u)]
    obj = custom_mesh(name, verts, [(0, 1, 2, 3)], material, group=group)
    uv = obj.data.uv_layers.active
    if uv is None:
        uv = obj.data.uv_layers.new(name="UVMap")
    for loop, coord in zip(obj.data.loops,
                           [(0, 0), (1, 0), (1, 1), (0, 1)]):
        uv.data[loop.index].uv = coord
    if wind:
        set_wind_color(obj, wind, wind_tip=wind)
    return obj


def set_wind_color(obj, base_wind, wind_tip=None):
    """COLOR_0 red channel is the wind sway weight, 0 at trunk, 1 at tips.

    Green and blue carry a soft tint near 1 so the attribute stays safe
    if a shader multiplies vertex color into albedo.
    """
    mesh = obj.data
    attr = mesh.color_attributes.get("Wind")
    if attr is None:
        attr = mesh.color_attributes.new(name="Wind", type="FLOAT_COLOR",
                                         domain="POINT")
    tip = base_wind if wind_tip is None else wind_tip
    zs = [v.co.z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    for i, vert in enumerate(mesh.vertices):
        t = 0.0 if z1 - z0 < 1e-6 else (vert.co.z - z0) / (z1 - z0)
        w = base_wind + (tip - base_wind) * t
        attr.data[i].color = (w, 0.92 + 0.08 * w, 0.92 + 0.08 * w, 1.0)
    mesh.color_attributes.active_color = attr
    return obj


def leaf_cluster(P, center, radius, material, seed, cards=4):
    """Crossed alpha cards around a branch end, wind weighted to tips."""
    rng = _rng(seed)
    cx, cy, cz = center
    for i in range(cards):
        yaw = i * math.pi / cards + float(rng.uniform(-0.25, 0.25))
        tilt = float(rng.uniform(-0.35, 0.35))
        r = radius * float(rng.uniform(0.82, 1.08))
        right = (math.cos(yaw) * r, math.sin(yaw) * r, tilt * r * 0.4)
        up = (-math.sin(yaw) * tilt * r * 0.5,
              math.cos(yaw) * tilt * r * 0.5, r * 0.82)
        card = quad("LeafCard", (cx + float(rng.uniform(-0.14, 0.14)),
                                 cy + float(rng.uniform(-0.14, 0.14)),
                                 cz + float(rng.uniform(-0.10, 0.16))),
                    right, up, material, wind=0.85)
        set_wind_color(card, 0.45, wind_tip=1.0)
        P.append(card)
