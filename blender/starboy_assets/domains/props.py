"""Props domain: trees, street furniture, road."""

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

from ..geometry import box, cyl_y, join_parts, leaf_cluster, roughen, segment, set_wind_color, sphere, spike, star_prism, torus
from ..core.config import D


def ac_unit(P, m, loc, scale=1.0):
    x, y, z = loc
    P.append(box("ACUnit", loc, (1.15*scale, 0.85*scale, 0.85*scale),
                 m["metal"], bevel=0.05*scale))
    P.append(torus("ACFanRing", (x, y - 0.45*scale, z), 0.30*scale,
                   0.035*scale, m["dark"]))
    for i in range(3):
        P.append(box("ACGrille", (x, y - 0.46*scale,
                                  z - 0.22*scale + i*0.22*scale),
                     (0.72*scale, 0.03, 0.07*scale), m["dark"]))


def sign_board(P, m, center, width, height, board_mat, letter_mat,
               letters=6):
    P.append(box("SignBoard", center, (width, 0.20, height), board_mat,
                 bevel=0.05))
    lw = width * 0.72 / letters
    for i in range(letters):
        x = center[0] - width*0.36 + (i + 0.5) * lw
        h = height * (0.52 if i % 3 else 0.38)
        P.append(box("SignLetter", (x, center[1] - 0.13, center[2]),
                     (lw*0.62, 0.05, h), letter_mat))


def _tree_trunk(P, m, top, radius=0.30, lean=(0.12, 0.05)):
    """Tapered trunk with root flares and a bark texture."""
    base = (0, 0, -0.05)
    mid = (lean[0] * 0.4, lean[1] * 0.4, top * 0.55)
    tip = (lean[0], lean[1], top)
    P.append(segment("Trunk", base, mid, radius, radius * 0.72, m["trunk"],
                     verts=11))
    P.append(segment("TrunkUpper", mid, tip, radius * 0.72, radius * 0.48,
                     m["trunk"], verts=10))
    for i in range(6):
        a = i * math.pi / 3 + 0.35
        P.append(segment("RootFlare",
                         (math.cos(a) * radius * 0.55,
                          math.sin(a) * radius * 0.55, 0.34),
                         (math.cos(a) * (radius + 0.42),
                          math.sin(a) * (radius + 0.42), -0.02),
                         radius * 0.42, 0.045, m["trunk"], verts=7))
    P.append(segment("PlanterRing", (0, 0, 0.0), (0, 0, 0.26), 0.88, 0.98,
                     m["concrete_dark"], verts=16))
    P.append(segment("PlanterSoil", (0, 0, 0.24), (0, 0, 0.30), 0.82, 0.82,
                     m["soil"], verts=16))
    return tip


def _branch_canopy(P, m, trunk_tip, ends, leaf_keys, seed, radius=1.25):
    """Two levels of branches ending in layered alpha leaf clusters."""
    for i, end in enumerate(ends):
        mid = ((trunk_tip[0] + end[0]) / 2 + (0.18 if i % 2 else -0.14),
               (trunk_tip[1] + end[1]) / 2,
               (trunk_tip[2] + end[2]) / 2 - 0.12)
        P.append(segment("Branch", trunk_tip, mid, 0.13, 0.085, m["trunk"],
                         verts=8))
        P.append(segment("BranchOuter", mid, end, 0.085, 0.045, m["trunk"],
                         verts=7))
        for j, off in enumerate(((0.55, 0.25, 0.42), (-0.48, -0.30, 0.36))):
            twig_end = (end[0] + off[0], end[1] + off[1], end[2] + off[2])
            P.append(segment("Twig", end, twig_end, 0.042, 0.022,
                             m["trunk"], verts=6))
            leaf_cluster(P, twig_end, radius * 0.86,
                         m[leaf_keys[(i + j) % len(leaf_keys)]],
                         seed + i * 17 + j * 7, cards=3)
        leaf_cluster(P, (end[0], end[1], end[2] + 0.28), radius * 1.18,
                     m[leaf_keys[i % len(leaf_keys)]], seed + i * 31,
                     cards=4)
    # Inner dark clump gives the canopy depth behind the alpha cards.
    core = sphere("CanopyCore", (trunk_tip[0], trunk_tip[1],
                                 trunk_tip[2] + 1.55),
                  (radius * 0.76, radius * 0.68, radius * 0.62),
                  m["leaf_clump"], seg=11, rings=8)
    roughen(core, 0.07, seed + 99)
    for poly in core.data.polygons:
        poly.use_smooth = True
    P.append(core)


def _finish_tree(P, name):
    for part in P:
        if part.data.color_attributes.get("Wind") is None:
            weight = 0.35 if part.name.startswith(
                ("CanopyCore", "PineCore")) else 0.0
            set_wind_color(part, weight, wind_tip=weight)
    obj = join_parts(P, name)
    # Keep only the Wind attribute so it exports as COLOR_0. A default
    # all white color attribute would otherwise take COLOR_0 and push
    # the wind weights to COLOR_1, where a Godot shader cannot read
    # them through the standard COLOR input.
    for attr in list(obj.data.color_attributes):
        if attr.name != "Wind":
            obj.data.color_attributes.remove(attr)
    attr = obj.data.color_attributes.get("Wind")
    if attr is None:
        set_wind_color(obj, 0.0, wind_tip=0.85)
    else:
        obj.data.color_attributes.active_color = attr
    return obj


def tree(m):
    """Broadleaf street tree: roots, branch hierarchy, layered canopy."""
    P = []
    tip = _tree_trunk(P, m, 2.45, radius=0.31)
    ends = [(-1.35, -0.45, 3.75), (1.45, 0.35, 3.95), (0.20, -1.15, 4.25),
            (-0.35, 1.20, 4.10), (0.75, -0.55, 4.75), (-0.85, 0.55, 4.80)]
    _branch_canopy(P, m, tip, ends, ("leaf", "leaf_light"), seed=401,
                   radius=1.28)
    return _finish_tree(P, "Tree")


def tree_b(m):
    """Blossom tree with pink and green alpha clusters."""
    P = []
    tip = _tree_trunk(P, m, 2.60, radius=0.27, lean=(-0.18, 0.08))
    ends = [(-1.45, -0.50, 3.90), (1.30, 0.45, 4.10), (0.10, -1.20, 4.35),
            (-0.45, 1.15, 4.25), (0.55, 0.10, 4.95)]
    _branch_canopy(P, m, tip, ends, ("blossom", "leaf_light", "blossom"),
                   seed=503, radius=1.22)
    for i in range(12):
        a = i * 2.4
        P.append(sphere("FallenPetal", (1.45*math.cos(a), 1.45*math.sin(a),
                                        0.05), (0.24, 0.19, 0.045),
                        m["flower"], seg=8, rings=6))
    return _finish_tree(P, "Tree_B_Blossom")


def tree_c(m):
    """Pine: straight trunk, tiered needle card whorls, cone core."""
    P = []
    tip = _tree_trunk(P, m, 5.6, radius=0.24, lean=(0.05, 0.02))
    core = spike("PineCore", (0.02, 0.01, 1.55), (0.06, 0.03, 6.35), 1.28,
                 m["leaf_clump"], verts=10)
    roughen(core, 0.08, 601)
    for poly in core.data.polygons:
        poly.use_smooth = True
    P.append(core)
    for tier in range(6):
        z = 2.05 + tier * 0.72
        r = 1.72 - tier * 0.235
        for i in range(5):
            a = i * math.pi * 2 / 5 + tier * 0.65
            end = (math.cos(a) * r, math.sin(a) * r, z + 0.18)
            P.append(segment("PineBranch", (0.03, 0.01, z), end, 0.055,
                             0.028, m["trunk"], verts=6))
            leaf_cluster(P, end, r * 0.66, m["pine"],
                         607 + tier * 23 + i * 5, cards=3)
    leaf_cluster(P, (0.06, 0.03, 6.30), 0.62, m["pine"], 701, cards=4)
    return _finish_tree(P, "Tree_C_Pine")


def tree_d(m):
    """Palm: curved ringed trunk, arcing frond cards, coconut cluster."""
    P = []
    pts = [(0, 0, -0.05), (0.10, 0.03, 1.5), (0.30, 0.08, 3.0),
           (0.62, 0.14, 4.35), (1.02, 0.20, 5.45)]
    for i in range(len(pts) - 1):
        P.append(segment("PalmTrunk", pts[i], pts[i + 1],
                         0.26 - i * 0.035, 0.225 - i * 0.035, m["trunk"],
                         verts=10))
    for i in range(7):
        z = 0.55 + i * 0.72
        x = 0.04 + z * z * 0.030
        P.append(torus("PalmRing", (x, 0.02 + z * 0.03, z), 0.255 - i*0.012,
                       0.028, m["soil"], rot=(0, 0, 0)))
    for i in range(6):
        a = i * math.pi / 3 + 0.4
        P.append(segment("RootFlare", (math.cos(a) * 0.14,
                                       math.sin(a) * 0.14, 0.32),
                         (math.cos(a) * 0.62, math.sin(a) * 0.62, -0.02),
                         0.11, 0.04, m["trunk"], verts=7))
    P.append(segment("PlanterRing", (0, 0, 0.0), (0, 0, 0.26), 0.88, 0.98,
                     m["concrete_dark"], verts=16))
    crown = pts[-1]
    for i in range(9):
        a = i * math.pi * 2 / 9 + 0.22
        droop = 0.55 + (i % 3) * 0.28
        mid = (crown[0] + math.cos(a) * 1.15, crown[1] + math.sin(a) * 1.15,
               crown[2] + 0.72)
        end = (crown[0] + math.cos(a) * 2.35, crown[1] + math.sin(a) * 2.35,
               crown[2] + 0.72 - droop)
        P.append(segment("FrondStem", crown, mid, 0.045, 0.030, m["trunk"],
                         verts=6))
        P.append(segment("FrondStemOuter", mid, end, 0.030, 0.016,
                         m["trunk"], verts=6))
        for t in (0.45, 0.78, 1.0):
            pos = (mid[0] + (end[0] - mid[0]) * t,
                   mid[1] + (end[1] - mid[1]) * t,
                   mid[2] + (end[2] - mid[2]) * t)
            leaf_cluster(P, pos, 0.98 - t * 0.26, m["palm"],
                         809 + i * 19 + int(t * 10), cards=2)
    for dx, dy in ((-0.24, 0.10), (0.22, -0.14), (0.02, 0.28)):
        P.append(sphere("Coconut", (crown[0] + dx, crown[1] + dy,
                                    crown[2] - 0.28), (0.17, 0.17, 0.19),
                        m["soil"], seg=10, rings=8))
    return _finish_tree(P, "Tree_D_Palm")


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
    P.append(segment("LampBannerArm", (0, 0, 4.9), (1.05, 0, 4.9), 0.04,
                     0.04, m["dark"], verts=7))
    P.append(box("LampBanner", (0.62, 0, 4.05), (0.78, 0.06, 1.65),
                 m["coral"], bevel=0.03))
    P.append(star_prism("LampBannerStar", (0.62, -0.055, 4.25), 0.26, 0.04,
                        m["yellow"]))
    P.append(box("LampBannerStripe", (0.62, -0.055, 3.62), (0.58, 0.04, 0.16),
                 m["white"]))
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
        P.append(box("TrafficVisor", (0, -3.38, 5.36 - i*0.38),
                     (0.36, 0.30, 0.06), m["dark"], rot=(D(18), 0, 0)))
    P.append(box("PedSignalBox", (0.42, 0, 3.15), (0.52, 0.30, 0.72),
                 m["dark"], bevel=0.05))
    P.append(box("PedSignalHand", (0.42, -0.17, 3.32), (0.30, 0.04, 0.24),
                 m["amber_light"]))
    P.append(box("PedSignalWalk", (0.42, -0.17, 2.98), (0.30, 0.04, 0.24),
                 m["green_light"]))
    P.append(box("StreetNameSign", (0, -1.5, 5.72), (0.08, 2.1, 0.42),
                 m["teal"]))
    return join_parts(P, "TrafficLight")


def road(m):
    """Black asphalt segment, 9 m carriageway by 14 m, sidewalks included.

    Length runs along Blender Y, which is Godot Z, matching an avenue
    along Z. Tile it end to end; scale X by 2 for an 18 m carriageway.
    Cracks, patches and oil stains live in the asphalt texture, with
    geometry markings, curbs, drains and a manhole on top.
    """
    P = [box("RoadSlab", (0, 0, 0.03), (9, 14, 0.06), m["asphalt"]),
         box("SidewalkL", (-5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"]),
         box("SidewalkR", (5.6, 0, 0.09), (2.2, 14, 0.18), m["sidewalk"])]
    # Double yellow center line and white lane dashes.
    for x in (-0.22, 0.22):
        P.append(box("CenterLine", (x, 0, 0.072), (0.16, 14, 0.025),
                     m["yellow"]))
    for x in (-2.35, 2.35):
        for i in range(4):
            P.append(box("LaneDash", (x, -5.25 + i*3.5, 0.072),
                         (0.18, 1.7, 0.025), m["road_white"]))
    for s in (1, -1):
        # Edge line, concrete curb and gutter.
        P.append(box("EdgeLine", (4.18*s, 0, 0.070), (0.16, 14, 0.022),
                     m["road_white"]))
        P.append(box("Curb", (4.62*s, 0, 0.11), (0.30, 14, 0.22),
                     m["concrete"]))
        P.append(box("Gutter", (4.38*s, 0, 0.058), (0.34, 14, 0.018),
                     m["concrete_dark"]))
        # Parking ticks instead of the old green bike lane.
        for i in range(5):
            P.append(box("ParkingTick", (3.72*s, -5.6 + i*2.8, 0.068),
                         (0.85, 0.14, 0.02), m["road_white"]))
        for y in (-4.5, 0.5, 5.0):
            P.append(box("DrainGrate", (4.30*s, y, 0.082),
                         (0.52, 0.90, 0.03), m["dark"]))
            for slot in range(4):
                P.append(box("DrainSlot", (4.30*s, y - 0.30 + slot*0.20,
                                           0.100), (0.38, 0.07, 0.012),
                             m["metal"]))
    # Crosswalk and stop line at the south end.
    for i in range(6):
        P.append(box("CrosswalkStripe", (-3.6 + i*1.45, -6.05, 0.072),
                     (0.88, 1.15, 0.025), m["road_white"]))
    P.append(box("StopLine", (2.25, -4.85, 0.072), (4.1, 0.42, 0.025),
                 m["road_white"]))
    # Manhole with raised ring and lid ribs.
    P.append(segment("ManholeLid", (-1.6, 2.8, 0.06), (-1.6, 2.8, 0.105),
                     0.52, 0.52, m["dark"], verts=18))
    P.append(torus("ManholeRing", (-1.6, 2.8, 0.105), 0.42, 0.035,
                   m["metal"], rot=(0, 0, 0)))
    P.append(box("ManholeRib", (-1.6, 2.8, 0.108), (0.72, 0.09, 0.015),
                 m["metal"]))
    P.append(box("ManholeRibCross", (-1.6, 2.8, 0.108), (0.09, 0.72, 0.015),
                 m["metal"]))
    # Geometry crack strips and a tar patch over the textured asphalt.
    for x, y, rot, length in ((1.7, 4.4, 24, 2.6), (-2.9, -1.8, -38, 2.1),
                              (3.1, -3.2, 68, 1.7), (-0.8, 6.0, 12, 2.3)):
        P.append(box("RoadCrack", (x, y, 0.066), (length, 0.09, 0.014),
                     m["dark"], rot=(0, 0, D(rot))))
    P.append(box("TarPatch", (1.85, 1.15, 0.064), (2.3, 1.7, 0.016),
                 m["concrete_dark"], rot=(0, 0, D(6))))
    # Sidewalk expansion joints and tactile paving near the crosswalk.
    for s in (1, -1):
        for i in range(7):
            P.append(box("SidewalkJoint", (5.6*s, -6.0 + i*2.0, 0.185),
                         (2.2, 0.07, 0.012), m["concrete_dark"]))
        P.append(box("TactilePaving", (5.15*s, -6.05, 0.188),
                     (1.15, 1.15, 0.018), m["yellow"]))
    return join_parts(P, "RoadSegment")


def bus_stop(m):
    P = []
    for x in (-1.9, 1.9):
        P.append(segment("BusStopPost", (x, 0.55, 0), (x, 0.55, 2.75),
                         0.07, 0.07, m["dark"], verts=9))
        P.append(segment("BusStopFrontPost", (x, -0.75, 0), (x, -0.75, 2.75),
                         0.06, 0.06, m["dark"], verts=9))
    P.append(box("BusStopRoof", (0, -0.1, 2.88), (4.5, 1.95, 0.16),
                 m["teal"], rot=(D(5), 0, 0), bevel=0.05))
    P.append(box("BusStopGlass", (0, 0.60, 1.45), (4.0, 0.07, 2.2),
                 m["glass_cool"]))
    P.append(box("BusStopAd", (-1.25, 0.52, 1.45), (1.35, 0.06, 1.85),
                 m["sign_pink"]))
    P.append(star_prism("BusStopAdStar", (-1.25, 0.46, 1.75), 0.42, 0.06,
                        m["yellow"]))
    P.append(box("BusStopBench", (0.75, 0.28, 0.62), (2.5, 0.55, 0.12),
                 m["trunk"], bevel=0.04))
    for x in (-0.25, 1.75):
        P.append(box("BusStopBenchLeg", (x, 0.28, 0.30), (0.14, 0.5, 0.6),
                     m["dark"]))
    sign_board(P, m, (0, -0.92, 2.45), 3.4, 0.62, m["dark"],
               m["sign_cyan"], letters=5)
    P.append(segment("BusSignPole", (2.55, -0.7, 0), (2.55, -0.7, 3.3),
                     0.055, 0.055, m["dark"], verts=8))
    P.append(box("BusSign", (2.55, -0.7, 3.05), (0.85, 0.09, 0.85),
                 m["yellow"], bevel=0.05))
    P.append(box("BusSignBus", (2.55, -0.76, 3.02), (0.58, 0.04, 0.38),
                 m["dark"]))
    return join_parts(P, "BusStop")


def fire_hydrant(m):
    P = [segment("HydrantBase", (0, 0, 0), (0, 0, 0.14), 0.30, 0.26,
                 m["hydrant"], verts=12),
         segment("HydrantBody", (0, 0, 0.12), (0, 0, 0.72), 0.21, 0.18,
                 m["hydrant"], verts=12),
         sphere("HydrantDome", (0, 0, 0.78), (0.20, 0.20, 0.18),
                m["yellow"], seg=12, rings=9),
         segment("HydrantTopNut", (0, 0, 0.90), (0, 0, 1.02), 0.07, 0.07,
                 m["metal"], verts=6)]
    for s in (1, -1):
        P.append(segment("HydrantCap", (0.16*s, 0, 0.55), (0.34*s, 0, 0.55),
                         0.11, 0.11, m["yellow"], verts=10))
        P.append(torus("HydrantChain", (0.30*s, -0.10, 0.42), 0.11, 0.022,
                       m["metal"], rot=(0, D(70), 0)))
    P.append(segment("HydrantFrontCap", (0, -0.16, 0.48), (0, -0.34, 0.48),
                     0.13, 0.13, m["yellow"], verts=10))
    P.append(torus("HydrantRing", (0, 0, 0.30), 0.225, 0.035, m["yellow"],
                   rot=(0, 0, 0)))
    return join_parts(P, "FireHydrant")


def trash_bin(m):
    P = [segment("BinBody", (0, 0, 0.06), (0, 0, 1.02), 0.34, 0.40,
                 m["teal"], verts=14),
         segment("BinRim", (0, 0, 1.0), (0, 0, 1.12), 0.44, 0.44,
                 m["dark"], verts=14),
         sphere("BinLid", (0, 0, 1.14), (0.40, 0.40, 0.16), m["dark"],
                seg=13, rings=9),
         box("BinSlot", (0, -0.42, 0.82), (0.44, 0.06, 0.16), m["dark"])]
    for i in range(8):
        a = i * math.pi / 4
        P.append(box("BinSlat", (0.40*math.cos(a), 0.40*math.sin(a), 0.55),
                     (0.07, 0.07, 0.86), m["dark"], rot=(0, 0, a)))
    P.append(star_prism("BinStar", (0, -0.43, 0.48), 0.15, 0.04,
                        m["yellow"]))
    return join_parts(P, "TrashBin")


def road_barrier(m):
    P = [box("BarrierBoard", (0, 0, 0.92), (2.6, 0.10, 0.42), m["white"],
             bevel=0.04)]
    for i in range(5):
        P.append(box("BarrierStripe", (-1.05 + i*0.52, -0.07, 0.92),
                     (0.30, 0.04, 0.44), m["coral"], rot=(0, 0, D(28))))
    for x in (-1.05, 1.05):
        P.append(segment("BarrierLeg", (x, 0.42, 0), (x, 0, 0.78), 0.055,
                         0.055, m["metal"], verts=8))
        P.append(segment("BarrierLegBack", (x, -0.42, 0), (x, 0, 0.78),
                         0.055, 0.055, m["metal"], verts=8))
        P.append(box("BarrierFoot", (x, 0, 0.05), (0.34, 1.05, 0.10),
                     m["dark"]))
    for x in (-0.85, 0, 0.85):
        P.append(sphere("BarrierLight", (x, -0.12, 1.28), (0.11, 0.09, 0.11),
                        m["amber_light"], seg=9, rings=7))
        P.append(segment("BarrierLightPost", (x, 0, 1.12), (x, -0.08, 1.24),
                         0.035, 0.035, m["dark"], verts=6))
    return join_parts(P, "RoadBarrier")


def bench(m):
    P = []
    for i in range(3):
        P.append(box("BenchSlat", (0, -0.28 + i*0.28, 0.62), (2.3, 0.22, 0.09),
                     m["trunk"], bevel=0.03))
    for i in range(2):
        P.append(box("BenchBackSlat", (0, 0.42 + i*0.07, 1.02 + i*0.34),
                     (2.3, 0.09, 0.26), m["trunk"], rot=(D(-12), 0, 0),
                     bevel=0.03))
    for x in (-0.95, 0.95):
        P.append(box("BenchLeg", (x, 0, 0.30), (0.14, 0.85, 0.60),
                     m["dark"]))
        P.append(segment("BenchBackPost", (x, 0.38, 0.55), (x, 0.55, 1.45),
                         0.055, 0.055, m["dark"], verts=8))
        P.append(box("BenchArm", (x, -0.05, 0.92), (0.10, 0.85, 0.08),
                     m["metal"]))
    return join_parts(P, "Bench")


def planter_box(m):
    P = [box("PlanterBody", (0, 0, 0.42), (2.6, 0.95, 0.84),
             m["concrete_dark"], bevel=0.07),
         box("PlanterSoil", (0, 0, 0.87), (2.42, 0.78, 0.08), m["soil"]),
         box("PlanterTrim", (0, -0.50, 0.72), (2.64, 0.06, 0.16),
             m["yellow"])]
    for x in (-0.95, -0.32, 0.32, 0.95):
        shrub = sphere("PlanterShrub", (x, 0, 1.22), (0.42, 0.40, 0.40),
                       m["leaf_clump"], seg=11, rings=9)
        roughen(shrub, 0.08, 990 + int((x + 2) * 10))
        P.append(shrub)
        for dx, dy in ((-0.22, -0.28), (0.18, -0.30), (0.0, 0.30)):
            P.append(sphere("PlanterFlower", (x + dx, dy, 1.38),
                            (0.09, 0.09, 0.09),
                            m["flower"] if dx < 0 else m["sign_pink"],
                            seg=8, rings=6))
    return join_parts(P, "PlanterBox")


def crosswalk_sign(m):
    P = [segment("CrosswalkPole", (0, 0, 0), (0, 0, 3.15), 0.06, 0.055,
                 m["metal"], verts=9),
         box("CrosswalkDiamond", (0, 0, 2.72), (1.05, 0.09, 1.05),
             m["yellow"], rot=(0, 0, D(45)), bevel=0.05),
         box("CrosswalkDiamondInner", (0, -0.06, 2.72), (0.88, 0.04, 0.88),
             m["white"], rot=(0, 0, D(45)))]
    # Simple walking figure from blocks on the diamond.
    P.append(sphere("WalkerHead", (0.05, -0.11, 3.02), (0.11, 0.05, 0.11),
                    m["dark"], seg=9, rings=7))
    P.append(segment("WalkerBody", (0.02, -0.11, 2.92), (-0.06, -0.11, 2.62),
                     0.055, 0.05, m["dark"], verts=7))
    P.append(segment("WalkerLegA", (-0.06, -0.11, 2.62), (0.20, -0.11, 2.34),
                     0.045, 0.04, m["dark"], verts=7))
    P.append(segment("WalkerLegB", (-0.06, -0.11, 2.62), (-0.28, -0.11, 2.40),
                     0.045, 0.04, m["dark"], verts=7))
    P.append(segment("WalkerArm", (0.0, -0.11, 2.86), (0.26, -0.11, 2.66),
                     0.04, 0.035, m["dark"], verts=7))
    for i in range(3):
        P.append(box("CrosswalkStripeMark", (-0.28 + i*0.28, -0.11, 2.28),
                     (0.16, 0.04, 0.07), m["dark"]))
    P.append(box("CrosswalkPlaque", (0, -0.02, 1.72), (0.95, 0.08, 0.42),
                 m["teal"], bevel=0.04))
    return join_parts(P, "CrosswalkSign")


def water_tower(m):
    P = []
    for x in (-1.7, 1.7):
        for y in (-1.7, 1.7):
            P.append(segment("TowerLeg", (x*1.25, y*1.25, 0), (x, y, 7.6),
                             0.16, 0.14, m["dark"], verts=8))
    for z in (2.2, 4.6, 7.0):
        P.append(box("TowerBraceX", (0, -1.95 + z*0.03, z), (4.4, 0.12, 0.12),
                     m["metal"]))
        P.append(box("TowerBraceBack", (0, 1.95 - z*0.03, z),
                     (4.4, 0.12, 0.12), m["metal"]))
    P.append(segment("TowerTank", (0, 0, 7.6), (0, 0, 11.2), 2.55, 2.30,
                     m["trunk"], verts=16))
    for z in (8.4, 9.6, 10.8):
        P.append(torus("TankBand", (0, 0, z), 2.52 - (z-8.4)*0.09, 0.07,
                       m["dark"], rot=(0, 0, 0)))
    P.append(spike("TowerRoof", (0, 0, 11.2), (0, 0, 12.9), 2.75, m["roof"],
                   verts=16))
    P.append(star_prism("TowerStar", (0, -2.52, 9.6), 0.85, 0.12,
                        m["yellow"]))
    P.append(segment("TowerLadder", (2.35, -0.6, 0), (2.05, -0.6, 8.2),
                     0.05, 0.05, m["metal"], verts=6))
    P.append(segment("TowerLadderRail", (2.35, -1.05, 0), (2.05, -1.05, 8.2),
                     0.05, 0.05, m["metal"], verts=6))
    for i in range(9):
        z = 0.7 + i*0.85
        P.append(box("TowerRung", (2.32 - i*0.033, -0.82, z),
                     (0.06, 0.48, 0.06), m["metal"]))
    P.append(sphere("TowerBeacon", (0, 0, 13.05), (0.17, 0.17, 0.17),
                    m["red_light"], seg=9, rings=7))
    return join_parts(P, "WaterTower")


def ac_unit_standalone(m):
    P = []
    ac_unit(P, m, (0, 0, 0.62), 1.45)
    P.append(box("ACStand", (0, 0, 0.10), (1.85, 1.35, 0.20),
                 m["concrete_dark"]))
    P.append(segment("ACPipe", (0.75, 0.45, 0.85), (1.25, 0.85, 1.55),
                     0.09, 0.09, m["metal"], verts=8))
    return join_parts(P, "ACUnit")


def traffic_cone(m):
    P = [box("ConeBase", (0, 0, 0.05), (0.62, 0.62, 0.10), m["coral"],
             bevel=0.03),
         spike("ConeBody", (0, 0, 0.08), (0, 0, 0.92), 0.30, m["coral"],
               verts=13),
         segment("ConeStripe", (0, 0, 0.42), (0, 0, 0.62), 0.205, 0.155,
                 m["white"], verts=13)]
    return join_parts(P, "TrafficCone")
