"""Hero domain. One builder, ctx threaded."""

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

from ..animation import add_clips, gait_keys, strafe_keys, with_secondary
from ..core.scene import clear_scene
from ..export import export_glb
from ..geometry import box, cyl_y, join_parts, segment, sphere, spike, star_prism, torus
from ..materials import mat
from ..rigging import build_armature, smooth_skin
from ..core.config import D


def build_starboy(ctx):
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
    teal = mat("JacketTeal", (0.02, 0.62, 0.66), 0.72)
    coral = mat("Coral", (0.96, 0.36, 0.22), 0.72)
    pack_red = mat("BackpackRed", (0.80, 0.14, 0.16), 0.78)
    pack_dark = mat("BackpackDark", (0.16, 0.17, 0.24), 0.85)
    scarf = mat("ScarfYellow", (1.0, 0.66, 0.06), 0.85)
    gadget = mat("GadgetCyan", (0.15, 0.85, 0.95), 0.25,
                 emission=(0.05, 0.75, 1.0), emission_strength=2.6)
    glove = mat("Glove", (0.10, 0.11, 0.16), 0.8)

    bones = [
        ("Hips", (0, 0, 0.72), (0, 0, 0.87), None),
        ("Spine", (0, 0, 0.87), (0, 0, 0.99), "Hips"),
        ("Chest", (0, 0, 0.99), (0, 0, 1.11), "Spine"),
        ("Head", (0, 0, 1.08), (0, 0, 1.36), "Chest"),
    ]
    bones += [
        ("Hair", (0, 0.03, 1.34), (0, 0.02, 1.62), "Head"),
        ("Scarf", (0.10, 0.16, 1.08), (0.14, 0.24, 0.86), "Chest"),
        ("ScarfTip", (0.14, 0.24, 0.86), (0.17, 0.28, 0.68), "Scarf"),
        ("Backpack", (0, 0.22, 1.05), (0, 0.34, 0.78), "Chest"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        bones += [
            ("UpperArm." + side, (0.20*s, 0, 1.04), (0.34*s, 0.01, 0.82),
             "Chest"),
            ("Forearm." + side, (0.34*s, 0.01, 0.82), (0.40*s, 0.02, 0.62),
             "UpperArm." + side),
            ("Hand." + side, (0.40*s, 0.02, 0.62), (0.43*s, 0.02, 0.46),
             "Forearm." + side),
            ("Ear." + side, (0.19*s, 0.01, 1.20), (0.28*s, 0.01, 1.25),
             "Head"),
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
                        skin, group="Hand." + side))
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
                        skin, group="Ear." + ("L" if s > 0 else "R"),
                        seg=10, rings=8))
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
        P.append(spike("HairSpike", base, tip, radius, hair, group="Hair",
                       verts=7))
        if i < 5:
            mid = tuple(base[k] + (tip[k] - base[k]) * 0.68 for k in range(3))
            P.append(spike("HairTip", mid, tip, radius * 0.38, hair_tip,
                           group="Hair", verts=7))

    # 0.2.0 outfit layer: open jacket panels, scarf, gadget backpack,
    # pads, gloves, and chunkier shoe detail for a clearer silhouette.
    for s in (1, -1):
        P.append(box("JacketPanel", (0.175*s, -0.135, 0.96),
                     (0.13, 0.07, 0.40), teal, rot=(0, D(14*s), D(4*s)),
                     group="Chest", bevel=0.025))
        P.append(box("JacketStripe", (0.205*s, -0.165, 0.96),
                     (0.035, 0.03, 0.36), scarf, rot=(0, D(14*s), D(4*s)),
                     group="Chest"))
        P.append(sphere("ShoulderCap", (0.215*s, 0, 1.075),
                        (0.115, 0.115, 0.085), coral,
                        group="UpperArm." + ("L" if s > 0 else "R")))
        P.append(sphere("ElbowPad", (0.355*s, 0.045, 0.82),
                        (0.075, 0.075, 0.075), pack_dark,
                        group="Forearm." + ("L" if s > 0 else "R"),
                        seg=10, rings=8))
        P.append(box("GloveBack", (0.415*s, 0.005, 0.585),
                     (0.105, 0.10, 0.09), glove,
                     group="Hand." + ("L" if s > 0 else "R"), bevel=0.025))
        for f in range(3):
            P.append(segment("Finger", (0.415*s + (f-1)*0.034, -0.01, 0.535),
                             (0.415*s + (f-1)*0.036, -0.035, 0.465),
                             0.016, 0.013, skin,
                             group="Hand." + ("L" if s > 0 else "R"),
                             verts=6))
        P.append(sphere("KneePad", (0.13*s, -0.075, 0.40),
                        (0.085, 0.05, 0.095), teal,
                        group="Shin." + ("L" if s > 0 else "R"),
                        seg=12, rings=9))
        P.append(box("KneePadStar", (0.13*s, -0.125, 0.40),
                     (0.055, 0.02, 0.055), scarf,
                     group="Shin." + ("L" if s > 0 else "R")))
        P.append(box("ShoeSideStripe", (0.205*s, -0.03, 0.085),
                     (0.02, 0.20, 0.045), teal,
                     group="Foot." + ("L" if s > 0 else "R")))
        for i in range(3):
            P.append(box("ShoeLace", (0.13*s, -0.115 + i*0.055, 0.135),
                         (0.10, 0.028, 0.018), white,
                         group="Foot." + ("L" if s > 0 else "R")))
            P.append(box("SoleTread", (0.13*s, -0.14 + i*0.10, 0.012),
                         (0.16, 0.055, 0.028), coral,
                         group="Foot." + ("L" if s > 0 else "R")))
        # Backpack straps over the shoulders.
        P.append(segment("PackStrap", (0.14*s, 0.20, 1.08),
                         (0.15*s, -0.14, 0.88), 0.038, 0.038, pack_dark,
                         group="Chest", verts=8))
        P.append(box("StrapBuckle", (0.15*s, -0.155, 0.92),
                     (0.07, 0.03, 0.06), gadget, group="Chest"))
    # Wrist gadget on the left forearm.
    P.append(box("WristGadget", (0.395, -0.045, 0.70), (0.11, 0.05, 0.13),
                 pack_dark, group="Forearm.L", bevel=0.02))
    P.append(box("WristScreen", (0.395, -0.075, 0.70), (0.085, 0.015, 0.10),
                 gadget, group="Forearm.L"))
    # Scarf ring and flowing tail.
    P.append(torus("ScarfRing", (0, 0.01, 1.115), 0.145, 0.048, scarf,
                   group="Chest", rot=(D(84), 0, 0)))
    P.append(box("ScarfTail", (0.13, 0.20, 0.94), (0.13, 0.045, 0.42),
                 scarf, rot=(D(18), 0, D(-9)), group="Scarf", bevel=0.02))
    P.append(box("ScarfTailStripe", (0.155, 0.245, 0.78), (0.135, 0.05, 0.07),
                 coral, rot=(D(18), 0, D(-9)), group="ScarfTip"))
    # Gadget backpack: body, flap, glowing core, pockets, antenna, bedroll.
    P.append(box("Backpack", (0, 0.265, 0.94), (0.40, 0.20, 0.50), pack_red,
                 group="Backpack", bevel=0.07))
    P.append(box("BackpackFlap", (0, 0.285, 1.13), (0.42, 0.22, 0.16),
                 coral, group="Backpack", bevel=0.05))
    P.append(star_prism("BackpackStar", (0, 0.375, 0.96), 0.115, 0.03,
                        scarf, group="Backpack"))
    P.append(sphere("BackpackCore", (0, 0.39, 0.96), (0.045, 0.03, 0.045),
                    gadget, group="Backpack", seg=10, rings=8))
    for s in (1, -1):
        P.append(box("BackpackPocket", (0.225*s, 0.26, 0.86),
                     (0.09, 0.16, 0.24), pack_dark, group="Backpack",
                     bevel=0.03))
        P.append(cyl_y("BackpackCell", (0.225*s, 0.35, 0.86), 0.032, 0.05,
                       gadget, group="Backpack", verts=10))
    P.append(segment("Bedroll", (-0.17, 0.27, 1.26), (0.17, 0.27, 1.26),
                     0.075, 0.075, teal, group="Backpack", verts=12))
    P.append(segment("Antenna", (0.16, 0.30, 1.16), (0.30, 0.36, 1.58),
                     0.012, 0.008, pack_dark, group="Backpack", verts=6))
    P.append(sphere("AntennaTip", (0.30, 0.36, 1.60), (0.032, 0.032, 0.032),
                    gadget, group="Backpack", seg=10, rings=8))
    # Extra hair spikes front and back so the silhouette reads from behind.
    for base, tip, radius in (
            ((-0.13, -0.10, 1.36), (-0.26, -0.22, 1.56), 0.075),
            ((0.13, -0.10, 1.36), (0.27, -0.21, 1.54), 0.075),
            ((0.0, 0.16, 1.34), (-0.04, 0.34, 1.56), 0.085),
            ((-0.15, 0.13, 1.30), (-0.30, 0.28, 1.46), 0.075),
            ((0.15, 0.13, 1.30), (0.31, 0.27, 1.44), 0.075)):
        P.append(spike("HairSpikeExtra", base, tip, radius, hair,
                       group="Hair", verts=7))
    # Earpiece gadget on the right ear.
    P.append(sphere("Earpiece", (-0.225, 0.01, 1.21), (0.035, 0.045, 0.05),
                    pack_dark, group="Head", seg=10, rings=8))
    P.append(sphere("EarpieceLight", (-0.255, -0.01, 1.23),
                    (0.016, 0.016, 0.016), gadget, group="Head",
                    seg=8, rings=6))

    body = join_parts(P, "Starboy")
    smooth_skin(body, arm, blend_scale=0.62, min_radius=0.05,
                max_radius=0.21)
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
    walk_keys = gait_keys(24, thigh_amp=30, shin_bend=38, arm_amp=24,
                          arm_bend=22, lean=4, bob=0.022, roll=3.2)
    run_keys = gait_keys(20, thigh_amp=56, shin_bend=82, arm_amp=50,
                         arm_bend=66, lean=13, bob=0.055, roll=4.5)
    backpedal = gait_keys(20, thigh_amp=34, shin_bend=52, arm_amp=34,
                          arm_bend=48, lean=-5, bob=0.035, roll=3.5,
                          reverse=True)
    hurt_keys = [(1, pose(Chest=(2, 0, 0)), (0, 0, 0)),
                 (4, pose(Hips=(-10, 0, 8), Spine=(-8, 0, 5),
                          Chest=(-14, 0, 10), Head=(-26, 0, -12),
                          **{"UpperArm.L": (-96, -34, 0),
                             "Forearm.L": (-40, 0, 0),
                             "UpperArm.R": (-70, 38, 0),
                             "Forearm.R": (-58, 0, 0),
                             "Thigh.L": (-24, 0, 4), "Shin.L": (34, 0, 0),
                             "Thigh.R": (26, 0, -5), "Shin.R": (20, 0, 0)}),
                  (-0.04, 0.14, 0.05)),
                 (9, pose(Hips=(12, 0, -6), Chest=(18, 0, -8),
                          Head=(16, 0, 8),
                          **{"UpperArm.L": (34, -18, 0),
                             "Forearm.L": (-30, 0, 0),
                             "UpperArm.R": (26, 20, 0),
                             "Forearm.R": (-36, 0, 0),
                             "Thigh.L": (-38, 0, 0), "Shin.L": (52, 0, 0),
                             "Thigh.R": (-30, 0, 0), "Shin.R": (44, 0, 0)}),
                  (0.02, 0.10, -0.09)),
                 (14, pose(Chest=(-5, 0, 4), Head=(-12, 0, -5),
                           **{"UpperArm.L": (-42, -20, 0),
                              "UpperArm.R": (-34, 22, 0),
                              "Forearm.L": (-44, 0, 0),
                              "Forearm.R": (-40, 0, 0)}),
                  (0, 0.06, -0.02)),
                 (19, pose(Chest=(2, 0, 0)), (0, 0.03, 0))]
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
    reload_keys = [
        (1, aim_pose, (0, 0, -0.035)),
        (6, pose(Hips=(2, 0, -10), Chest=(10, 0, -4), Head=(18, 0, 10),
                 **{"UpperArm.R": (-52, 0, 16), "Forearm.R": (-64, 0, 0),
                    "UpperArm.L": (-38, 0, -34), "Forearm.L": (-92, 0, 0),
                    "Thigh.L": (-16, 0, 5), "Shin.L": (16, 0, 0),
                    "Thigh.R": (20, 0, -6), "Shin.R": (12, 0, 0)}),
         (0, 0.02, -0.06)),
        (12, pose(Hips=(0, 0, -12), Chest=(6, 0, -8), Head=(14, 0, 14),
                  **{"UpperArm.R": (-70, 0, 14), "Forearm.R": (-30, 0, 0),
                     "UpperArm.L": (-58, 0, -26), "Forearm.L": (-70, 0, 0),
                     "Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                     "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0)}),
         (0, 0, -0.05)),
        (18, pose(Hips=(-3, 0, -14), Chest=(-2, 0, -12), Head=(6, 0, 16),
                  **{"UpperArm.R": (-84, 0, 12), "Forearm.R": (-12, 0, 0),
                     "UpperArm.L": (-80, 0, -18), "Forearm.L": (-34, 0, 0),
                     "Thigh.L": (-16, 0, 5), "Shin.L": (14, 0, 0),
                     "Thigh.R": (20, 0, -6), "Shin.R": (10, 0, 0)}),
         (0, -0.02, -0.04)),
        (25, aim_pose, (0, 0, -0.035))]
    equip_keys = [
        (1, pose(Chest=(4, 0, 18), Head=(0, 0, -18),
                 **{"UpperArm.R": (58, 0, 42), "Forearm.R": (-118, 0, 0),
                    "UpperArm.L": (-18, 0, -24), "Forearm.L": (-36, 0, 0)}),
         (0, 0, -0.02)),
        (7, pose(Hips=(6, 0, 10), Chest=(12, 0, 24), Head=(-8, 0, -24),
                 **{"UpperArm.R": (-118, 0, 58), "Forearm.R": (-128, 0, 0),
                    "UpperArm.L": (-44, 0, -30), "Forearm.L": (-54, 0, 0),
                    "Thigh.L": (-22, 0, 4), "Shin.L": (28, 0, 0),
                    "Thigh.R": (14, 0, -4), "Shin.R": (16, 0, 0)}),
         (0, 0.04, -0.08)),
        (13, pose(Hips=(0, 0, -8), Chest=(6, 0, -6), Head=(4, 0, 10),
                  **{"UpperArm.R": (-96, 0, 20), "Forearm.R": (-42, 0, 0),
                     "UpperArm.L": (-72, 0, -22), "Forearm.L": (-40, 0, 0)}),
         (0, 0, -0.05)),
        (19, aim_pose, (0, 0, -0.035))]
    landing_keys = [
        (1, pose(Hips=(-4, 0, 0), Chest=(-6, 0, 0), Head=(6, 0, 0),
                 **{"Thigh.L": (-38, 0, 4), "Shin.L": (58, 0, 0),
                    "Thigh.R": (-30, 0, -4), "Shin.R": (66, 0, 0),
                    "Foot.L": (28, 0, 0), "Foot.R": (28, 0, 0),
                    "UpperArm.L": (-72, -24, 0), "UpperArm.R": (-72, 24, 0)}),
         (0, 0, 0.16)),
        (6, pose(Hips=(24, 0, 0), Spine=(12, 0, 0), Chest=(20, 0, 0),
                 Head=(-16, 0, 0),
                 **{"Thigh.L": (-78, 0, 7), "Shin.L": (104, 0, 0),
                    "Thigh.R": (-70, 0, -7), "Shin.R": (112, 0, 0),
                    "Foot.L": (-18, 0, 0), "Foot.R": (-18, 0, 0),
                    "UpperArm.L": (44, -30, 0), "Forearm.L": (-24, 0, 0),
                    "UpperArm.R": (44, 30, 0), "Forearm.R": (-24, 0, 0)}),
         (0, -0.06, -0.30)),
        (12, pose(Hips=(14, 0, 0), Chest=(12, 0, 0), Head=(-8, 0, 0),
                  **{"Thigh.L": (-48, 0, 5), "Shin.L": (64, 0, 0),
                     "Thigh.R": (-42, 0, -5), "Shin.R": (70, 0, 0),
                     "UpperArm.L": (-24, -18, 0), "UpperArm.R": (-24, 18, 0)}),
         (0, -0.03, -0.16)),
        (19, pose(Chest=(2, 0, 0)), (0, 0, 0))]

    def turn_keys(direction):
        keys = []
        for frame, yaw, step in ((1, 0, 0), (6, 14, 1), (11, 30, -1),
                                 (16, 44, 1), (21, 54, 0)):
            keys.append((frame, pose(
                Hips=(6, direction * 5, direction * yaw),
                Spine=(3, 0, direction * yaw * 0.35),
                Chest=(5, 0, direction * yaw * 0.55),
                Head=(-4, 0, direction * 16),
                **{"Thigh.L": (-34 * step, 0, direction * 8),
                   "Shin.L": (42 if step > 0 else 14, 0, 0),
                   "Thigh.R": (30 * step, 0, direction * 8),
                   "Shin.R": (14 if step > 0 else 46, 0, 0),
                   "UpperArm.L": (-42, -18, direction * 10),
                   "Forearm.L": (-48, 0, 0),
                   "UpperArm.R": (-30, 18, direction * 10),
                   "Forearm.R": (-58, 0, 0)}),
                (direction * 0.03 * step, 0, -0.05 + 0.03 * abs(step))))
        return keys

    death_keys = [
        (1, pose(Chest=(2, 0, 0)), (0, 0, 0)),
        (7, pose(Hips=(-16, 8, 14), Spine=(-12, 0, 8), Chest=(-22, 0, 18),
                 Head=(-34, 0, -16),
                 **{"UpperArm.L": (-128, -52, 0), "Forearm.L": (-30, 0, 0),
                    "UpperArm.R": (-96, 58, 0), "Forearm.R": (-44, 0, 0),
                    "Thigh.L": (-30, 0, 8), "Shin.L": (38, 0, 0),
                    "Thigh.R": (28, 0, -8), "Shin.R": (24, 0, 0)}),
         (-0.06, 0.20, 0.04)),
        (15, pose(Hips=(-42, 18, 30), Spine=(-18, 0, 14),
                  Chest=(-28, 0, 26), Head=(-42, 0, -22),
                  **{"UpperArm.L": (-150, -70, 0), "Forearm.L": (-18, 0, 0),
                     "UpperArm.R": (-62, 76, 0), "Forearm.R": (-30, 0, 0),
                     "Thigh.L": (-18, 0, 16), "Shin.L": (52, 0, 0),
                     "Thigh.R": (36, 0, -18), "Shin.R": (44, 0, 0)}),
         (-0.12, 0.34, -0.34)),
        (25, pose(Hips=(-72, 24, 38), Spine=(-14, 0, 16),
                  Chest=(-20, 0, 30), Head=(-48, 0, -26),
                  **{"UpperArm.L": (-162, -82, 0), "Forearm.L": (-10, 0, 0),
                     "UpperArm.R": (-38, 88, 0), "Forearm.R": (-16, 0, 0),
                     "Thigh.L": (-10, 0, 22), "Shin.L": (34, 0, 0),
                     "Thigh.R": (24, 0, -26), "Shin.R": (58, 0, 0)}),
         (-0.16, 0.42, -0.56)),
        (37, pose(Hips=(-76, 24, 40), Spine=(-12, 0, 16),
                  Chest=(-18, 0, 30), Head=(-50, 0, -28),
                  **{"UpperArm.L": (-164, -84, 0), "Forearm.L": (-8, 0, 0),
                     "UpperArm.R": (-34, 90, 0), "Forearm.R": (-12, 0, 0),
                     "Thigh.L": (-8, 0, 24), "Shin.L": (30, 0, 0),
                     "Thigh.R": (22, 0, -28), "Shin.R": (54, 0, 0)}),
         (-0.16, 0.44, -0.58))]
    hero_clips = {"Idle": idle, "Walk": walk_keys, "Run": run_keys,
                            "StrafeLeft": strafe_keys(1),
                            "StrafeRight": strafe_keys(-1),
                            "Backpedal": backpedal, "Jump": jump,
                            "Dash": dash, "Aim": aim, "Shoot": shoot,
                            "Hurt": hurt_keys, "Reload": reload_keys,
                            "Equip": equip_keys, "Landing": landing_keys,
                            "TurnLeft": turn_keys(1),
                            "TurnRight": turn_keys(-1),
                            "Death": death_keys}
    with_secondary(hero_clips, {
        "Scarf": ("Chest", -1.35, -1.7, 5.0, 0.32, 8.0, 0.0),
        "ScarfTip": ("Scarf", -1.15, -1.25, 6.0, 0.38, 6.0, 0.0),
        "Backpack": ("Chest", -0.55, -0.8, 1.4, 0.30, 0.0, 0.0),
        "Hair": ("Head", -0.65, -0.85, 3.0, 0.42, 0.0, 0.0),
        "Ear.L": ("Head", -0.5, -1.0, 2.0, 0.5, 0.0, 0.0),
        "Ear.R": ("Head", -0.5, -1.0, 2.0, 0.5, 0.0, 0.0),
        "Hand.L": ("Forearm.L", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
        "Hand.R": ("Forearm.R", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
    }, [b.name for b in arm.data.bones])
    clips = add_clips(arm, hero_clips)
    arm.animation_data.action = bpy.data.actions["Idle"]
    bpy.context.scene.frame_set(1)
    export_glb(ctx, "starboy", [arm, body], os.path.join(ctx.config.models_dir, "starboy.glb"),
               armature=arm, clips=clips, blend_name="starboy.blend",
               forward_godot="+Z", child_yaw_rad=math.pi)
