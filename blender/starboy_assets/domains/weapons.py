"""Weapons domain. Eleven builders, one registry loop in build_weapons."""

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

from ..core.scene import clear_scene
from ..export import export_glb
from ..geometry import box, custom_mesh, cyl_y, join_parts, segment, sphere, spike, star_prism, tapered_box, torus
from ..materials import mat
from ..core.config import D


def weapon_materials():
    return {
        "gunmetal": mat("Gunmetal", (0.13, 0.14, 0.16), 0.42, metallic=0.65),
        "steel": mat("Steel", (0.55, 0.58, 0.62), 0.32, metallic=0.8),
        "olive": mat("Olive", (0.28, 0.34, 0.18), 0.75),
        "tan": mat("Tan", (0.62, 0.48, 0.30), 0.8),
        "wood": mat("Wood", (0.42, 0.24, 0.11), 0.82),
        "dark": mat("WeaponDark", (0.05, 0.05, 0.06), 0.55),
        "red": mat("WeaponRed", (0.48, 0.16, 0.13), 0.62),
        "yellow": mat("WeaponYellow", (0.72, 0.52, 0.18), 0.62),
        "blue": mat("WeaponBlue", (0.16, 0.28, 0.42), 0.62),
        "cyan": mat("LaserCyan", (0.1, 0.85, 0.95), 0.2,
                    emission=(0.05, 0.8, 1.0), emission_strength=3.5),
        "orange": mat("WeaponOrange", (0.62, 0.34, 0.14), 0.62),
        "white": mat("WeaponWhite", (0.92, 0.92, 0.90), 0.6),
        "violet": mat("RailViolet", (0.42, 0.22, 0.95), 0.25,
                      emission=(0.45, 0.2, 1.0), emission_strength=2.8),
        "ice": mat("CryoIce", (0.55, 0.88, 1.0), 0.18,
                   emission=(0.25, 0.75, 1.0), emission_strength=2.2),
        "green": mat("GrenadeGreen", (0.24, 0.38, 0.22), 0.68),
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






def build_minigun(m):
    P = []
    P.append(box("MinigunBody", (0, -0.08, 0.04), (0.30, 0.62, 0.34),
                 m["gunmetal"], bevel=0.035))
    P.append(cyl_y("BarrelHub", (0, -0.48, 0.04), 0.17, 0.18, m["dark"],
                   verts=16))
    for i in range(6):
        a = math.tau * i / 6.0
        x, z = math.sin(a) * 0.105, 0.04 + math.cos(a) * 0.105
        P.append(cyl_y("MinigunBarrel", (x, -0.82, z), 0.030, 0.72,
                       m["steel"], verts=10))
        P.append(cyl_y("MinigunMuzzle", (x, -1.18, z), 0.040, 0.10,
                       m["gunmetal"], verts=10))
    for y in (-0.58, -0.98):
        P.append(torus("BarrelRing", (0, y, 0.04), 0.155, 0.020, m["yellow"]))
    P.append(box("AmmoDrum", (0.27, 0.02, -0.18), (0.24, 0.42, 0.36),
                 m["olive"], bevel=0.035))
    P.append(box("BeltGuide", (0.17, -0.08, 0.02), (0.16, 0.34, 0.10),
                 m["dark"], rot=(0, 0, D(-18)), bevel=0.015))
    for i in range(5):
        P.append(cyl_y("BeltRound", (0.20, -0.20 + i * 0.07, -0.03),
                       0.026, 0.11, m["yellow"], verts=8))
    P.append(box("TopHandle", (0, -0.02, 0.29), (0.07, 0.42, 0.06), m["dark"]))
    P.append(box("MotorBox", (0, 0.28, 0.02), (0.34, 0.24, 0.36),
                 m["red"], bevel=0.03))
    grip(P, m, (0, 0.16, -0.18))
    P.append(box("FrontGrip", (0, -0.34, -0.20), (0.06, 0.07, 0.24),
                 m["dark"], rot=(D(-12), 0, 0), bevel=0.012))
    return join_parts(P, "Minigun")


def build_grenade_launcher(m):
    P = []
    P.append(cyl_y("GrenadeTube", (0, -0.34, 0.08), 0.125, 0.82, m["olive"],
                   verts=16))
    P.append(cyl_y("GrenadeMuzzle", (0, -0.78, 0.08), 0.145, 0.13,
                   m["gunmetal"], verts=16, radius2=0.125))
    P.append(sphere("LoadedGrenade", (0, -0.82, 0.08), (0.085, 0.10, 0.085),
                    m["green"], seg=12, rings=10))
    drum = cyl_y("GrenadeDrum", (0, -0.02, -0.13), 0.25, 0.20, m["gunmetal"],
                 verts=18)
    drum.rotation_euler = Euler((0, D(90), 0))
    P.append(drum)
    for i in range(6):
        a = math.tau * i / 6.0
        P.append(sphere("DrumGrenade", (0.115, -0.02 + math.sin(a) * 0.16,
                                        -0.13 + math.cos(a) * 0.16),
                        (0.055, 0.055, 0.055), m["green"], seg=10, rings=8))
    P.append(box("GrenadeReceiver", (0, 0.18, 0.02), (0.18, 0.42, 0.28),
                 m["gunmetal"], bevel=0.03))
    P.append(box("LeafSight", (0, -0.48, 0.27), (0.035, 0.05, 0.20), m["dark"]))
    P.append(box("SightBar", (0, -0.48, 0.36), (0.20, 0.035, 0.035),
                 m["yellow"]))
    P.append(box("Stock", (0, 0.48, -0.02), (0.11, 0.34, 0.22), m["tan"],
                 rot=(D(8), 0, 0), bevel=0.03))
    grip(P, m, (0, 0.22, -0.18))
    return join_parts(P, "GrenadeLauncher")






def build_weapons(ctx):
    # Bow, sword, laser, railgun and cryo ship as reprocessed clean
    # CC0 silhouettes installed by domains/external_clean.py after
    # this authored pass. The remaining heavy weapons stay original
    # Starboy models in the same adult proportions.
    builders = [("bazooka", build_bazooka),
                ("rocket_launcher", build_rocket_launcher),
                ("sniper", build_sniper),
                ("shotgun", build_shotgun),
                ("minigun", build_minigun),
                ("grenade_launcher", build_grenade_launcher)]
    for key, builder in builders:
        clear_scene()
        m = weapon_materials()
        obj = builder(m)
        export_glb(ctx, "weapon_" + key, [obj],
                   os.path.join(ctx.config.weapons_dir, key + ".glb"),
                   blend_name="weapon_" + key + ".blend",
                   forward_godot="+Z muzzle", child_yaw_rad=math.pi)
