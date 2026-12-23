"""Rigged NPC domain, five variants from one parameterised builder."""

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

from ..animation import add_clips, gait_keys, with_secondary
from ..core.scene import clear_scene
from ..export import export_glb
from ..geometry import box, join_parts, segment, sphere, torus
from ..materials import mat
from ..rigging import build_armature, smooth_skin
from ..core.config import D


def npc_clips():
    idle = [(1, {"Chest": (2, 0, 0), "Head": (0, 0, 3),
                 "UpperArm.L": (-3, -4, 0), "UpperArm.R": (3, 4, 0),
                 "Forearm.L": (-12, 0, 0), "Forearm.R": (-9, 0, 0)},
             (0, 0, 0)),
            (17, {"Chest": (4, 0, 0), "Head": (-2, 0, -4),
                  "UpperArm.L": (4, -4, 0), "UpperArm.R": (-4, 4, 0),
                  "Forearm.L": (-8, 0, 0), "Forearm.R": (-14, 0, 0)},
             (0.012, 0, -0.014)),
            (33, {"Chest": (2, 0, 0), "Head": (0, 0, 3),
                  "UpperArm.L": (-3, -4, 0), "UpperArm.R": (3, 4, 0),
                  "Forearm.L": (-12, 0, 0), "Forearm.R": (-9, 0, 0)},
             (0, 0, 0))]
    fall = [(1, {"Chest": (4, 0, 0),
                 "Thigh.L": (-26, 0, 0), "Shin.L": (30, 0, 0),
                 "Thigh.R": (20, 0, 0), "Shin.R": (18, 0, 0),
                 "UpperArm.L": (24, -14, 0), "UpperArm.R": (-30, 14, 0)},
             (0, 0, 0)),
            (7, {"Hips": (18, 0, 7), "Chest": (24, 0, -8),
                 "Head": (-18, 0, 10),
                 "Thigh.L": (-48, 0, 6), "Shin.L": (66, 0, 0),
                 "Thigh.R": (34, 0, -7), "Shin.R": (24, 0, 0),
                 "UpperArm.L": (-128, -44, 0), "Forearm.L": (-30, 0, 0),
                 "UpperArm.R": (-96, 48, 0), "Forearm.R": (-44, 0, 0)},
             (0.05, -0.16, -0.10)),
            (13, {"Hips": (52, 0, 5), "Spine": (12, 0, -4),
                  "Chest": (16, 0, -6), "Head": (-24, 0, 8),
                  "Thigh.L": (-20, 0, 8), "Shin.L": (36, 0, 0),
                  "Thigh.R": (26, 0, -8), "Shin.R": (48, 0, 0),
                  "UpperArm.L": (-104, -52, 0), "Forearm.L": (-16, 0, 0),
                  "UpperArm.R": (-112, 54, 0), "Forearm.R": (-20, 0, 0)},
             (0.06, -0.34, -0.42)),
            (19, {"Hips": (74, 0, 4), "Spine": (8, 0, -3),
                  "Chest": (10, 0, -5), "Head": (-30, 0, 9),
                  "Thigh.L": (-12, 0, 9), "Shin.L": (28, 0, 0),
                  "Thigh.R": (30, 0, -9), "Shin.R": (40, 0, 0),
                  "UpperArm.L": (-96, -58, 0), "Forearm.L": (-12, 0, 0),
                  "UpperArm.R": (-100, 60, 0), "Forearm.R": (-14, 0, 0)},
             (0.06, -0.48, -0.62)),
            (27, {"Hips": (78, 0, 4), "Spine": (7, 0, -3),
                  "Chest": (9, 0, -5), "Head": (-34, 0, 11),
                  "Thigh.L": (-10, 0, 9), "Shin.L": (24, 0, 0),
                  "Thigh.R": (34, 0, -9), "Shin.R": (36, 0, 0),
                  "UpperArm.L": (-90, -60, 0), "Forearm.L": (-10, 0, 0),
                  "UpperArm.R": (-94, 62, 0), "Forearm.R": (-12, 0, 0)},
             (0.06, -0.52, -0.66))]
    phone = [(1, {"Chest": (10, 0, 0), "Head": (26, 0, -4),
                  "UpperArm.R": (-42, 8, 0), "Forearm.R": (-96, 0, 0),
                  "UpperArm.L": (-8, -6, 0), "Forearm.L": (-18, 0, 0)},
              (0, 0, -0.01)),
             (15, {"Chest": (12, 0, 2), "Head": (30, 0, 5),
                   "UpperArm.R": (-46, 8, 0), "Forearm.R": (-102, 0, 0),
                   "UpperArm.L": (-20, -10, 0), "Forearm.L": (-64, 0, 0)},
              (0.01, 0, -0.02)),
             (29, {"Chest": (10, 0, 0), "Head": (26, 0, -4),
                   "UpperArm.R": (-42, 8, 0), "Forearm.R": (-96, 0, 0),
                   "UpperArm.L": (-8, -6, 0), "Forearm.L": (-18, 0, 0)},
              (0, 0, -0.01))]
    chat = [(1, {"Chest": (3, 0, -6), "Head": (0, 0, 10),
                 "UpperArm.L": (-34, -22, 0), "Forearm.L": (-58, 0, 0),
                 "UpperArm.R": (-12, 14, 0), "Forearm.R": (-30, 0, 0)},
             (0, 0, 0)),
            (9, {"Chest": (5, 0, 6), "Head": (-4, 0, -12),
                 "UpperArm.L": (-14, -16, 0), "Forearm.L": (-34, 0, 0),
                 "UpperArm.R": (-44, 26, 0), "Forearm.R": (-72, 0, 0)},
             (0.015, 0, -0.015)),
            (17, {"Chest": (2, 0, -4), "Head": (8, 0, 14),
                  "UpperArm.L": (-52, -30, 0), "Forearm.L": (-44, 0, 0),
                  "UpperArm.R": (-20, 18, 0), "Forearm.R": (-52, 0, 0)},
             (-0.01, 0, -0.01)),
            (25, {"Chest": (3, 0, -6), "Head": (0, 0, 10),
                  "UpperArm.L": (-34, -22, 0), "Forearm.L": (-58, 0, 0),
                  "UpperArm.R": (-12, 14, 0), "Forearm.R": (-30, 0, 0)},
             (0, 0, 0))]
    wave = [(1, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                 "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                 "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02)),
            (7, {"Chest": (0, 0, -8), "Head": (-8, 0, 10),
                 "UpperArm.L": (-166, -58, 0), "Forearm.L": (-42, 0, 0),
                 "UpperArm.R": (-146, 20, 0), "Forearm.R": (-8, 0, 0),
                 "Thigh.L": (-18, 0, 4), "Shin.L": (26, 0, 0)},
             (0.03, 0, 0.07)),
            (13, {"Chest": (0, 0, 8), "Head": (-8, 0, -10),
                  "UpperArm.L": (-146, -20, 0), "Forearm.L": (-8, 0, 0),
                  "UpperArm.R": (-166, 58, 0), "Forearm.R": (-42, 0, 0),
                  "Thigh.R": (-18, 0, -4), "Shin.R": (26, 0, 0)},
             (-0.03, 0, 0.07)),
            (19, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                  "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                  "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02)),
            (25, {"Chest": (2, 0, 0), "Head": (-6, 0, 0),
                  "UpperArm.L": (-156, -38, 0), "Forearm.L": (-18, 0, 0),
                  "UpperArm.R": (-156, 38, 0), "Forearm.R": (-18, 0, 0)},
             (0, 0, 0.02))]
    point = [(1, {"Chest": (6, 0, -18), "Head": (-4, 0, 24),
                  "UpperArm.R": (-92, 6, 0), "Forearm.R": (-4, 0, 0),
                  "UpperArm.L": (28, -30, 0), "Forearm.L": (-24, 0, 0),
                  "Thigh.L": (-24, 0, 5), "Shin.L": (30, 0, 0),
                  "Thigh.R": (22, 0, -5), "Shin.R": (18, 0, 0)},
              (0, 0, -0.04)),
             (9, {"Chest": (8, 0, -22), "Head": (-6, 0, 28),
                  "UpperArm.R": (-98, 6, 0), "Forearm.R": (-2, 0, 0),
                  "UpperArm.L": (36, -36, 0), "Forearm.L": (-30, 0, 0)},
              (0.02, 0, -0.05)),
             (17, {"Chest": (6, 0, -18), "Head": (-4, 0, 24),
                   "UpperArm.R": (-92, 6, 0), "Forearm.R": (-4, 0, 0),
                   "UpperArm.L": (28, -30, 0), "Forearm.L": (-24, 0, 0)},
              (0, 0, -0.04))]
    return {
        "Idle": idle,
        "Walk": gait_keys(26, thigh_amp=30, shin_bend=40, arm_amp=26,
                          arm_bend=24, lean=5, bob=0.024, roll=3.4),
        "Run": gait_keys(19, thigh_amp=52, shin_bend=78, arm_amp=46,
                         arm_bend=62, lean=12, bob=0.05, roll=4.4),
        "Panic": gait_keys(17, thigh_amp=58, shin_bend=86, arm_amp=38,
                           arm_bend=30, lean=15, bob=0.065, roll=6.0,
                           arms_up=118, head_yaw=34),
        "Fall": fall,
        "Phone": phone,
        "Chat": chat,
        "Wave": wave,
        "Point": point,
    }


def build_npc(ctx, key, label, height, width, skin_c, top_c, bottom_c, hair_c,
              style):
    """One rigged civilian. style: cap, bun, headphones, hood, or vest."""
    clear_scene()
    skin = mat(label + "Skin", skin_c, 0.62)
    top = mat(label + "Top", top_c, 0.82)
    bottom = mat(label + "Bottom", bottom_c, 0.85)
    hair_m = mat(label + "Hair", hair_c, 0.72)
    white = mat(label + "White", (0.94, 0.94, 0.92), 0.65)
    dark = mat(label + "Dark", (0.07, 0.07, 0.09), 0.6)
    accent = mat(label + "Accent", (0.96, 0.42, 0.14), 0.7)
    h = height
    hip_z, chest_z = 0.50 * h, 0.68 * h
    shoulder_z, head_z = 0.76 * h, 0.88 * h
    head_r = 0.095 * h * (1.18 if style == "headphones" else 1.0)
    sx = 0.145 * h * width
    lx = 0.068 * h * width
    bones = [
        ("Hips", (0, 0, hip_z), (0, 0, hip_z + 0.09 * h), None),
        ("Spine", (0, 0, hip_z + 0.09 * h), (0, 0, chest_z), "Hips"),
        ("Chest", (0, 0, chest_z), (0, 0, shoulder_z + 0.03 * h), "Spine"),
        ("Head", (0, 0, shoulder_z), (0, 0, head_z + head_r), "Chest"),
    ]
    for side, s in (("L", 1), ("R", -1)):
        elbow = (sx + 0.055 * h * s, 0.01, shoulder_z - 0.17 * h)
        wrist = (sx + 0.085 * h * s, 0.02, shoulder_z - 0.33 * h)
        knee_z, ankle_z = 0.27 * h, 0.055 * h
        bones += [
            ("UpperArm." + side, (sx * s, 0, shoulder_z), elbow, "Chest"),
            ("Forearm." + side, elbow, wrist, "UpperArm." + side),
            ("Hand." + side, wrist,
             (wrist[0], wrist[1], wrist[2] - 0.09 * h),
             "Forearm." + side),
            ("Thigh." + side, (lx * s, 0, hip_z - 0.02 * h),
             (lx * s, 0, knee_z), "Hips"),
            ("Shin." + side, (lx * s, 0, knee_z), (lx * s, 0, ankle_z),
             "Thigh." + side),
            ("Foot." + side, (lx * s, 0, ankle_z),
             (lx * s, -0.10 * h, 0.03 * h), "Shin." + side),
        ]
    if style in ("cap", "vest"):
        bones.append(("Bag", (0.10 * h, 0.03, hip_z + 0.12 * h),
                      (0.17 * h, 0.04, hip_z - 0.08 * h), "Hips"))
        bones.append(("CapBrim", (0, -head_r * 0.55,
                                  head_z + head_r * 0.55),
                      (0, -head_r * 1.45, head_z + head_r * 0.42), "Head"))
    if style in ("headphones", "hood"):
        bones.append(("Backpack", (0, 0.10 * h, chest_z + 0.10 * h),
                      (0, 0.16 * h, chest_z - 0.10 * h), "Chest"))
    if style in ("bun", "hood"):
        bones.append(("HairTail", (0, head_r * 0.55, head_z + head_r * 0.75),
                      (0, head_r * 0.95, head_z - head_r * 0.85), "Head"))
    arm = build_armature(label + "Rig", bones)
    P = []
    torso_w = 0.27 * h * width
    P.append(box("Torso", (0, 0, (hip_z + shoulder_z) / 2 + 0.02 * h),
                 (torso_w, 0.155 * h, 0.34 * h), top, group="Chest",
                 bevel=0.035 * h))
    P.append(box("Pelvis", (0, 0, hip_z), (torso_w * 0.92, 0.145 * h,
                 0.15 * h), bottom, group="Hips", bevel=0.03 * h))
    if style == "bun":
        # Flared skirt cone over leggings: a clearly different silhouette.
        P.append(segment("Skirt", (0, 0, hip_z + 0.10 * h),
                         (0, 0, hip_z - 0.16 * h), 0.115 * h, 0.20 * h,
                         accent, group="Hips", verts=14))
        P.append(torus("Scarf", (0, 0, shoulder_z + 0.015 * h), 0.075 * h,
                       0.026 * h, white, group="Chest", rot=(D(86), 0, 0)))
        P.append(box("ScarfTail", (0.06 * h, 0.09 * h, chest_z),
                     (0.07 * h, 0.025 * h, 0.24 * h), white,
                     rot=(D(14), 0, D(-8)), group="HairTail",
                     bevel=0.012 * h))
    if style == "cap":
        P.append(box("JacketZip", (0, -0.082 * h, chest_z + 0.03 * h),
                     (0.018 * h, 0.014 * h, 0.24 * h), white, group="Chest"))
        P.append(box("MessengerBag", (0.16 * h, 0.03, hip_z + 0.02 * h),
                     (0.07 * h, 0.20 * h, 0.24 * h), accent, group="Bag",
                     bevel=0.02 * h))
        P.append(segment("BagStrap", (-0.10 * h, -0.085 * h,
                                      shoulder_z - 0.02 * h),
                         (0.15 * h, -0.06 * h, hip_z + 0.10 * h),
                         0.020 * h, 0.020 * h, dark, group="Chest", verts=6))
    if style == "headphones":
        P.append(box("Backpack", (0, 0.135 * h, chest_z + 0.02 * h),
                     (0.24 * h, 0.11 * h, 0.30 * h), accent,
                     group="Backpack", bevel=0.035 * h))
        P.append(box("HoodiePocket", (0, -0.085 * h, hip_z + 0.10 * h),
                     (0.16 * h, 0.03 * h, 0.09 * h), bottom, group="Spine",
                     bevel=0.015 * h))
    if style == "hood":
        P.append(box("Backpack", (0, 0.135 * h, chest_z + 0.02 * h),
                     (0.25 * h, 0.12 * h, 0.32 * h), accent,
                     group="Backpack", bevel=0.035 * h))
        P.append(box("HoodiePocket", (0, -0.085 * h, hip_z + 0.10 * h),
                     (0.17 * h, 0.03 * h, 0.10 * h), bottom, group="Spine",
                     bevel=0.015 * h))
        P.append(segment("HoodDrawstring", (-0.035 * h, -0.085 * h,
                                            shoulder_z - 0.02 * h),
                         (-0.045 * h, -0.095 * h, chest_z + 0.02 * h),
                         0.012 * h, 0.012 * h, white, group="Chest", verts=6))
        P.append(segment("HoodDrawstring", (0.035 * h, -0.085 * h,
                                            shoulder_z - 0.02 * h),
                         (0.045 * h, -0.095 * h, chest_z + 0.02 * h),
                         0.012 * h, 0.012 * h, white, group="Chest", verts=6))
    if style == "vest":
        for s in (1, -1):
            P.append(box("VestPanel", (0.068 * h * s, -0.082 * h,
                                       chest_z + 0.02 * h),
                         (0.115 * h, 0.025 * h, 0.30 * h), accent,
                         group="Chest", bevel=0.012 * h))
            P.append(box("VestStripe", (0.068 * h * s, -0.098 * h,
                                        chest_z - 0.02 * h),
                         (0.115 * h, 0.012 * h, 0.035 * h), white,
                         group="Chest"))
        P.append(box("Satchel", (0.16 * h, 0.03, hip_z + 0.02 * h),
                     (0.07 * h, 0.20 * h, 0.24 * h), bottom, group="Bag",
                     bevel=0.02 * h))
        P.append(segment("SatchelStrap", (-0.10 * h, -0.085 * h,
                                          shoulder_z - 0.02 * h),
                         (0.15 * h, -0.06 * h, hip_z + 0.10 * h),
                         0.020 * h, 0.020 * h, dark, group="Chest", verts=6))
    for side, s in (("L", 1), ("R", -1)):
        shoulder = (sx * s, 0, shoulder_z)
        elbow = (sx + 0.055 * h * s, 0.01, shoulder_z - 0.17 * h)
        wrist = (sx + 0.085 * h * s, 0.02, shoulder_z - 0.33 * h)
        P.append(sphere("Shoulder", shoulder, (0.058 * h,) * 3, top,
                        group="UpperArm." + side, seg=10, rings=8))
        P.append(segment("UpperArmMesh", shoulder, elbow, 0.048 * h,
                         0.040 * h, top, group="UpperArm." + side, verts=9))
        forearm_mat = skin if style != "cap" else top
        P.append(segment("ForearmMesh", elbow, wrist, 0.038 * h, 0.032 * h,
                         forearm_mat, group="Forearm." + side, verts=9))
        P.append(sphere("Hand", (wrist[0], wrist[1], wrist[2] - 0.035 * h),
                        (0.038 * h, 0.034 * h, 0.05 * h), skin,
                        group="Hand." + side, seg=9, rings=7))
        hip = (lx * s, 0, hip_z - 0.02 * h)
        knee = (lx * s, 0, 0.27 * h)
        ankle = (lx * s, 0, 0.055 * h)
        if style == "headphones":
            P.append(segment("ShortsLeg", hip, (lx * s, 0, 0.36 * h),
                             0.068 * h, 0.060 * h, bottom,
                             group="Thigh." + side, verts=9))
            P.append(segment("ThighSkin", (lx * s, 0, 0.38 * h), knee,
                             0.048 * h, 0.042 * h, skin,
                             group="Thigh." + side, verts=9))
        else:
            P.append(segment("ThighMesh", hip, knee, 0.062 * h, 0.050 * h,
                             bottom, group="Thigh." + side, verts=9))
        shin_mat = skin if style == "headphones" else bottom
        P.append(segment("ShinMesh", knee, ankle, 0.046 * h, 0.036 * h,
                         shin_mat, group="Shin." + side, verts=9))
        shoe_c = accent if style == "headphones" else white
        P.append(box("Shoe", (lx * s, -0.035 * h, 0.032 * h),
                     (0.085 * h, 0.17 * h, 0.06 * h), shoe_c,
                     group="Foot." + side, bevel=0.018 * h))
        P.append(box("Sole", (lx * s, -0.035 * h, 0.010 * h),
                     (0.09 * h, 0.18 * h, 0.022 * h), white,
                     group="Foot." + side))
    # Head, face, and per-variant hair or headgear.
    P.append(segment("Neck", (0, 0, shoulder_z), (0, 0, head_z - head_r * 0.6),
                     0.038 * h, 0.036 * h, skin, group="Head", verts=9))
    P.append(sphere("HeadMesh", (0, -0.004 * h, head_z),
                    (head_r * 0.92, head_r * 0.88, head_r), skin,
                    group="Head", seg=14, rings=11))
    for s in (1, -1):
        P.append(sphere("Eye", (head_r * 0.38 * s, -head_r * 0.84,
                                head_z + head_r * 0.08),
                        (0.013 * h, 0.009 * h, 0.018 * h), dark,
                        group="Head", seg=8, rings=6))
        P.append(sphere("Ear", (head_r * 0.92 * s, 0, head_z),
                        (0.022 * h, 0.028 * h, 0.034 * h), skin,
                        group="Head", seg=8, rings=6))
    P.append(box("Mouth", (0, -head_r * 0.86, head_z - head_r * 0.42),
                 (0.045 * h, 0.010 * h, 0.012 * h), dark, group="Head"))
    if style == "cap":
        P.append(sphere("Hair", (0, head_r * 0.22, head_z + head_r * 0.42),
                        (head_r * 0.96, head_r * 0.92, head_r * 0.72),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("CapTop", (0, head_r * 0.05, head_z + head_r * 0.72),
                        (head_r * 1.0, head_r * 0.98, head_r * 0.55),
                        accent, group="Head", seg=14, rings=11))
        P.append(box("CapBrim", (0, -head_r * 1.25, head_z + head_r * 0.55),
                     (head_r * 1.5, head_r * 0.85, 0.016 * h), accent,
                     group="CapBrim", bevel=0.01 * h))
    elif style == "bun":
        P.append(sphere("Hair", (0, head_r * 0.30, head_z + head_r * 0.34),
                        (head_r * 1.0, head_r * 0.96, head_r * 0.94),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("HairBun", (0, head_r * 0.78, head_z + head_r * 0.95),
                        (head_r * 0.48,) * 3, hair_m, group="HairTail",
                        seg=11, rings=9))
        for s in (1, -1):
            P.append(segment("HairFall", (head_r * 0.88 * s, head_r * 0.25,
                                          head_z + head_r * 0.5),
                             (head_r * 0.95 * s, head_r * 0.35,
                              head_z - head_r * 1.15), 0.030 * h, 0.024 * h,
                             hair_m, group="HairTail", verts=8))
            P.append(sphere("Earring", (head_r * 0.95 * s, -0.01,
                                        head_z - head_r * 0.38),
                            (0.014 * h,) * 3, accent, group="Head",
                            seg=8, rings=6))
    elif style == "hood":
        P.append(sphere("Hair", (0, head_r * 0.18, head_z + head_r * 0.40),
                        (head_r * 0.98, head_r * 0.94, head_r * 0.78),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(torus("HoodRim", (0, head_r * 0.30, head_z + head_r * 0.10),
                       head_r * 1.02, 0.030 * h, top, group="Head",
                       rot=(D(78), 0, 0)))
        P.append(sphere("HoodBack", (0, head_r * 0.72, head_z + head_r * 0.28),
                        (head_r * 0.92, head_r * 0.62, head_r * 1.0),
                        top, group="HairTail", seg=12, rings=9))
        P.append(box("HoodTail", (0, head_r * 0.95, head_z - head_r * 0.75),
                     (head_r * 1.15, 0.035 * h, head_r * 1.25), top,
                     rot=(D(12), 0, 0), group="HairTail",
                     bevel=0.014 * h))
    elif style == "vest":
        P.append(sphere("Hair", (0, head_r * 0.20, head_z + head_r * 0.42),
                        (head_r * 0.96, head_r * 0.92, head_r * 0.70),
                        hair_m, group="Head", seg=14, rings=11))
        P.append(sphere("HardHat", (0, 0, head_z + head_r * 0.62),
                        (head_r * 1.08, head_r * 1.05, head_r * 0.62),
                        accent, group="Head", seg=14, rings=10))
        P.append(box("HardHatBrim", (0, -head_r * 0.95,
                                     head_z + head_r * 0.48),
                     (head_r * 1.9, head_r * 1.15, 0.018 * h), accent,
                     group="CapBrim", bevel=0.01 * h))
        P.append(box("HardHatRidge", (0, 0, head_z + head_r * 1.18),
                     (0.035 * h, head_r * 1.5, 0.030 * h), accent,
                     group="Head"))
    else:
        # Curly hair puffs plus chunky headphones.
        for dx, dy, dz, r in ((0, 0.1, 0.95, 0.62), (-0.62, 0.05, 0.72, 0.5),
                              (0.62, 0.05, 0.72, 0.5), (-0.35, -0.42, 0.78, 0.46),
                              (0.35, -0.42, 0.78, 0.46), (0, 0.62, 0.72, 0.52)):
            P.append(sphere("HairPuff", (head_r * dx, head_r * dy,
                                         head_z + head_r * dz),
                            (head_r * r,) * 3, hair_m, group="Head",
                            seg=10, rings=8))
        band = torus("HeadphoneBand", (0, 0, head_z + head_r * 0.18),
                     head_r * 1.08, 0.020 * h, dark, group="Head",
                     rot=(0, D(90), 0))
        P.append(band)
        for s in (1, -1):
            P.append(segment("HeadphoneCup", (head_r * 1.02 * s, 0, head_z),
                             (head_r * 1.22 * s, 0, head_z), head_r * 0.52,
                             head_r * 0.52, accent, group="Head", verts=12))
    body = join_parts(P, label)
    smooth_skin(body, arm, blend_scale=0.62, min_radius=0.05,
                max_radius=0.19)
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm
    npc_clip_map = npc_clips()
    with_secondary(npc_clip_map, {
        "Bag": ("Hips", -1.1, -1.4, 4.0, 0.36, 4.0, 0.0),
        "Backpack": ("Chest", -0.55, -0.8, 1.4, 0.30, 0.0, 0.0),
        "HairTail": ("Head", -0.9, -1.2, 4.5, 0.40, 4.0, 0.0),
        "CapBrim": ("Head", -0.35, -0.5, 1.2, 0.5, 0.0, 0.0),
        "Hand.L": ("Forearm.L", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
        "Hand.R": ("Forearm.R", -0.32, -0.4, 1.6, 0.45, 0.0, 0.0),
    }, [b.name for b in arm.data.bones])
    clips = add_clips(arm, npc_clip_map)
    arm.animation_data.action = bpy.data.actions["Idle"]
    bpy.context.scene.frame_set(1)
    export_glb(ctx, key, [arm, body], os.path.join(ctx.config.models_dir, key + ".glb"),
               armature=arm, clips=clips, blend_name=key + ".blend",
               forward_godot="+Z", child_yaw_rad=math.pi)


def build_npcs(ctx):
    build_npc(ctx, "npc_a", "NPC_A_Rigged", 1.78, 1.02, (0.72, 0.45, 0.30),
              (0.08, 0.42, 0.78), (0.14, 0.16, 0.30), (0.08, 0.06, 0.05),
              "cap")
    build_npc(ctx, "npc_b", "NPC_B_Rigged", 1.66, 0.94, (0.45, 0.28, 0.18),
              (0.88, 0.62, 0.10), (0.20, 0.22, 0.28), (0.05, 0.04, 0.04),
              "bun")
    build_npc(ctx, "npc_c", "NPC_C_Rigged", 1.42, 1.08, (0.82, 0.56, 0.38),
              (0.16, 0.72, 0.42), (0.85, 0.30, 0.22), (0.10, 0.07, 0.05),
              "headphones")
    build_npc(ctx, "npc_d", "NPC_D_Rigged", 1.70, 0.92, (0.58, 0.38, 0.26),
              (0.42, 0.24, 0.72), (0.18, 0.20, 0.30), (0.12, 0.08, 0.16),
              "hood")
    build_npc(ctx, "npc_e", "NPC_E_Rigged", 1.74, 1.14, (0.86, 0.62, 0.44),
              (0.20, 0.34, 0.52), (0.30, 0.30, 0.34), (0.42, 0.28, 0.16),
              "vest")
