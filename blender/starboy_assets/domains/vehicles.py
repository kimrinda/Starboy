"""Vehicles domain: four wheel contract, fenders, car, taxi, van, evacuation bus."""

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

from ..geometry import box, custom_mesh, cyl_x, cyl_y, join_parts, profile_prism, segment, sphere, torus
from ..core.config import D


def _fender_band(radius, width, x_center, material):
    """Thin top half fender flare, local origin at the axle hub.

    Radial thickness is 0.025 m and the band covers only the top
    180 degrees, so it never reads as a second black tire ring.
    """
    inner = radius + 0.055
    outer = inner + 0.025
    segments = 10
    verts = []
    for i in range(segments + 1):
        a = math.pi * i / segments
        cy, cz = -math.cos(a), math.sin(a)
        for x, r in ((x_center - width / 2, inner),
                     (x_center + width / 2, inner),
                     (x_center + width / 2, outer),
                     (x_center - width / 2, outer)):
            verts.append((x, cy * r, cz * r))
    faces = []
    for i in range(segments):
        a, b = i * 4, (i + 1) * 4
        faces.append((a + 3, a + 2, b + 2, b + 3))  # outer skin
        faces.append((a + 1, a + 0, b + 0, b + 1))  # inner skin
        faces.append((a + 0, a + 3, b + 3, b + 0))  # inboard edge
        faces.append((a + 2, a + 1, b + 1, b + 2))  # outboard edge
    faces.append((0, 1, 2, 3))
    last = segments * 4
    faces.append((last + 3, last + 2, last + 1, last + 0))
    return custom_mesh("FenderBand", verts, faces, material, smooth=True)


def _wheel_node(name, m, radius, width):
    """One complete wheel as a single mesh, origin on the axle hub.

    Local axes in Blender: X is the axle, the wheel rolls in the YZ
    plane. In Godot that becomes X axle, Y up, Z forward, so runtime
    spin is rotation around local X and steering yaw is around the
    vehicle Y axis applied by a parent pivot or composed rotation.
    """
    parts = [
        cyl_x("Tire", (0, 0, 0), radius, width, m["tire"], verts=20),
        cyl_x("Sidewall", (0, 0, 0), radius * 0.84, width * 0.94,
              m["tire"], verts=20),
        cyl_x("Rim", (0, 0, 0), radius * 0.57, width + 0.015, m["rim"],
              verts=16),
        cyl_x("Hub", (0, 0, 0), radius * 0.20, width + 0.05, m["dark"],
              verts=10),
    ]
    for i in range(5):
        a = i * 2 * math.pi / 5
        parts.append(box("Spoke", (0, 0, 0),
                         (width + 0.03, radius * 1.02, radius * 0.20),
                         m["rim"], rot=(a, 0, 0)))
    for i in range(12):
        a = i * 2 * math.pi / 12
        parts.append(box(
            "TreadBlock",
            (0, -math.cos(a) * radius * 0.99, math.sin(a) * radius * 0.99),
            (width * 0.92, radius * 0.20, radius * 0.10), m["tire"],
            rot=(a + math.pi / 2, 0, 0)))
    return join_parts(parts, name)


def _attach_wheels(body, m, xs, ys, radius, paint, width=0.26):
    """Parent exactly four named wheel nodes plus fender nodes to body.

    Blender front is -Y and left is +X, which exports to Godot front
    +Z and left +X. Wheel_FL is therefore (+xs, -ys) in Blender and
    (+xs, radius, +ys) in Godot local space. Origins sit on the axle
    hubs at ground contact height radius. Extraction by duplicate()
    in Godot keeps these children under the extracted piece.
    """
    corners = (("FL", 1, -1), ("FR", -1, -1), ("RL", 1, 1), ("RR", -1, 1))
    for label, sx, sy in corners:
        wheel = _wheel_node("Wheel_" + label, m, radius, width)
        wheel.location = (xs * sx, ys * sy, radius)
        wheel.parent = body
        well = cyl_x("WheelWell", (-sx * (width / 2 + 0.05), 0, 0),
                     radius + 0.06, 0.08, m["well"], verts=16)
        band = _fender_band(radius, 0.12, sx * (width / 2 - 0.02), paint)
        fender = join_parts([well, band], "Fender_" + label)
        fender.location = (xs * sx, ys * sy, radius)
        fender.parent = body
    return body


def _door_seams(P, m, x, seams_y, z0, z1, handles_y):
    """Geometric panel seams and handles on both vehicle sides."""
    for s in (1, -1):
        for y in seams_y:
            P.append(box("DoorSeam", (x * s, y, (z0 + z1) / 2),
                         (0.025, 0.035, z1 - z0), m["dark"]))
        P.append(box("SillSeam", (x * s, sum(seams_y) / len(seams_y), z0),
                     (0.025, max(seams_y) - min(seams_y), 0.035),
                     m["dark"]))
        P.append(box("CreaseLine", (x * s, 0, z1 - 0.10),
                     (0.02, max(seams_y) - min(seams_y) + 0.9, 0.03),
                     m["dark"]))
        for y in handles_y:
            P.append(box("DoorHandle", ((x + 0.01) * s, y, z1 - 0.04),
                         (0.04, 0.30, 0.07), m["dark"]))








def evacuation_bus(m):
    """Dedicated boxy shuttle bus, 8.8 m long, four wheels.

    Replaces scaling the van for the evacuation bus event. Front is
    Blender -Y, Godot +Z, origin at ground center, same contract as
    the other vehicles.
    """
    P = [profile_prism("BusBody", [(-4.40, 0.38), (-4.46, 1.05),
             (-4.30, 2.72), (-4.02, 3.08), (4.18, 3.08), (4.40, 2.86),
             (4.40, 0.38)], 2.55, m["bus_paint"], bevel=0.07),
         box("BusRoofBand", (0, 0.05, 3.02), (2.58, 8.30, 0.34),
             m["white"], bevel=0.06),
         box("BusRoofPod", (0, 0.55, 3.28), (1.55, 3.40, 0.22),
             m["white"], bevel=0.06),
         box("BusWindshield", (0, -4.42, 2.12), (2.24, 0.10, 1.28),
             m["vehicle_glass"], rot=(D(-7), 0, 0)),
         box("BusDestinationSign", (0, -4.48, 2.92), (1.85, 0.08, 0.34),
             m["dark"]),
         box("BusDestinationGlow", (0, -4.54, 2.92), (1.62, 0.04, 0.20),
             m["sign_cyan"]),
         box("BusFrontBumper", (0, -4.50, 0.48), (2.52, 0.22, 0.44),
             m["dark"], bevel=0.06),
         box("BusRearBumper", (0, 4.46, 0.50), (2.52, 0.22, 0.46),
             m["dark"], bevel=0.06),
         box("BusGrille", (0, -4.52, 1.02), (1.35, 0.07, 0.42), m["dark"]),
         box("BusRearWindow", (0, 4.44, 2.28), (1.85, 0.07, 0.92),
             m["vehicle_glass"])]
    for i in range(4):
        P.append(box("BusGrilleSlat", (0, -4.57, 0.88 + i * 0.10),
                     (1.24, 0.03, 0.04), m["metal"]))
    for s in (1, -1):
        # Window band with pillars, stripe, skirt and marker lights.
        for i in range(6):
            y = -3.05 + i * 1.22
            P.append(box("BusWindow", (1.29*s, y, 2.18),
                         (0.05, 1.02, 0.92), m["vehicle_glass"]))
            P.append(box("BusWindowPillar", (1.30*s, y + 0.58, 2.18),
                         (0.05, 0.14, 1.02), m["bus_paint"]))
        P.append(box("BusStripe", (1.29*s, 0.10, 1.34),
                     (0.05, 8.45, 0.34), m["white"]))
        P.append(box("BusSkirt", (1.26*s, 0, 0.42), (0.08, 4.15, 0.34),
                     m["dark"]))
        P.append(box("BusHeadlightHousing", (0.86*s, -4.50, 1.10),
                     (0.52, 0.09, 0.34), m["dark"]))
        P.append(sphere("BusHeadlight", (0.86*s, -4.55, 1.10),
                        (0.20, 0.07, 0.15), m["lamp_glow"], seg=10, rings=8))
        P.append(box("BusTailLight", (1.02*s, 4.47, 1.25),
                     (0.26, 0.07, 0.72), m["red_light"]))
        P.append(segment("BusMirrorArm", (1.24*s, -4.18, 2.52),
                         (1.46*s, -4.30, 2.52), 0.035, 0.035, m["dark"],
                         verts=6))
        P.append(box("BusMirror", (1.48*s, -4.32, 2.34), (0.12, 0.20, 0.48),
                     m["dark"]))
        for y, mat_key in ((-3.95, "amber_light"), (3.95, "red_light")):
            P.append(box("BusMarkerLight", (1.31*s, y, 0.92),
                         (0.05, 0.20, 0.12), m[mat_key]))
        for sy in (1, -1):
            P.append(box("BusMudflap", (1.10*s, 2.85*sy + 0.62*sy, 0.30),
                         (0.38, 0.07, 0.52), m["dark"]))
    # Double entry doors on the left side near the front, glass panels
    # with a center seam and step well.
    for dy in (-0.34, 0.34):
        P.append(box("BusDoorGlass", (1.30, -3.62 + dy, 1.72),
                     (0.05, 0.62, 1.95), m["vehicle_glass"]))
    P.append(box("BusDoorSeam", (1.32, -3.62, 1.62), (0.05, 0.06, 2.15),
                 m["dark"]))
    P.append(box("BusDoorStep", (1.34, -3.62, 0.30), (0.30, 1.30, 0.16),
                 m["dark"]))
    P.append(box("BusPlate", (0, -4.63, 0.48), (0.62, 0.04, 0.20),
                 m["white"]))
    _door_seams(P, m, 1.29, (-2.55, 0.65, 3.55), 0.62, 1.58, (-2.85,))
    body = join_parts(P, "EvacuationBus")
    return _attach_wheels(body, m, 1.08, 2.85, 0.48, m["bus_paint"],
                          width=0.34)
