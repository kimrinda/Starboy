"""Clip keying plus pure gait and secondary motion pose math. The pose math runs without Blender."""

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


def add_clips(arm, clips, root_bone="Hips"):
    """clips: {name: [(frame, {bone: (rx, ry, rz) degrees}, hips_offset)]}.

    Rotations are world-axis deltas from rest, converted into bone local
    space. Sign guide: Rx positive leans an upright bone forward and swings
    a downward limb backward, so limbs raise forward with negative Rx.
    """
    rest = {pb.name: pb.bone.matrix_local.to_quaternion()
            for pb in arm.pose.bones}
    if not arm.animation_data:
        arm.animation_data_create()
    info = {}
    for clip_name, keys in clips.items():
        action = bpy.data.actions.new(clip_name)
        action.use_fake_user = True
        arm.animation_data.action = action
        for frame, pose, offset in keys:
            for pb in arm.pose.bones:
                pb.rotation_quaternion = Quaternion()
                pb.location = (0, 0, 0)
            for bone_name, (rx, ry, rz) in pose.items():
                pb = arm.pose.bones[bone_name]
                q_world = (Quaternion((0, 0, 1), D(rz)) @
                           Quaternion((0, 1, 0), D(ry)) @
                           Quaternion((1, 0, 0), D(rx)))
                r = rest[bone_name]
                pb.rotation_quaternion = r.inverted() @ q_world @ r
            dx, dy, dz = offset
            arm.pose.bones[root_bone].location = (dx, dz, -dy)
            # No frame_set here: evaluating the scene would overwrite the
            # pose just set with interpolation from keys already inserted.
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
            arm.pose.bones[root_bone].keyframe_insert("location",
                                                      frame=frame)
        frames = [k[0] for k in keys]
        info[clip_name] = {"frames": [min(frames), max(frames)],
                           "seconds": round((max(frames) - min(frames)) / 24, 3)}
    return info


def with_secondary(clips, specs, valid_bones):
    """Add lagged secondary bone keys to every clip.

    specs maps bone name to (source bone, pitch factor, yaw factor, sway
    degrees, sway frequency, base pitch, base yaw). The secondary bone
    follows the source bone rotation from the previous key, so scarves,
    backpacks, hair, ears, bags and hands trail the body instead of
    moving as one rigid block. Bones already keyed by a clip, such as
    the monster jaw and tail, are left alone.
    """
    active = {k: v for k, v in specs.items() if k in valid_bones}
    for keys in clips.values():
        previous = {}
        for frame, pose, offset in keys:
            for bone, spec in active.items():
                if bone in pose:
                    continue
                source, pitch_f, yaw_f, sway, freq, base_p, base_y = spec
                prev = previous.get(bone, (0.0, 0.0, 0.0))
                pose[bone] = (
                    base_p + prev[0] * pitch_f
                    + math.sin(frame * freq) * sway,
                    prev[1] * pitch_f * 0.5,
                    base_y + prev[2] * yaw_f
                    + math.cos(frame * freq * 0.83) * sway * 0.7)
            for bone, spec in active.items():
                previous[bone] = pose.get(spec[0], (0.0, 0.0, 0.0))
    return clips


def _cycle_table(phase, table):
    """Smooth cyclic interpolation through golden pose values.

    table is a list of (phase, value) sorted by phase in [0, 1). Cosine
    easing between keys gives anticipation and settle instead of the
    constant velocity sine joints that read as wooden blocks.
    """
    p = phase % 1.0
    for i in range(len(table)):
        p0, v0 = table[i]
        p1, v1 = table[(i + 1) % len(table)]
        span = (p1 - p0) % 1.0
        if span == 0:
            span = 1.0
        local = (p - p0) % 1.0
        if local <= span:
            t = local / span
            eased = 0.5 - 0.5 * math.cos(math.pi * t)
            return v0 + (v1 - v0) * eased
    return table[0][1]


def _leg_gait(phase, thigh_amp, shin_bend, reverse=False):
    """One leg through contact, down, passing, up and toe off.

    Phase 0 is heel contact with the thigh forward. The knee loads,
    extends through midstance, flexes for heel rise and toe off, peaks
    in swing for clearance, then extends before the next contact. The
    foot rolls heel strike to flat to heel rise to toe off instead of
    staying locked to the shin.
    """
    sign = -1.0 if reverse else 1.0
    thigh = -thigh_amp * math.cos(2 * math.pi * phase) * sign
    shin_table = [
        (0.00, 0.16), (0.10, 0.34), (0.25, 0.12), (0.40, 0.42),
        (0.50, 0.62), (0.68, 1.00), (0.82, 0.72), (0.93, 0.24),
    ]
    shin = 4.0 + shin_bend * _cycle_table(phase, shin_table)
    foot_table = [
        (0.00, 13.0), (0.10, 1.0), (0.25, 3.0), (0.40, -17.0),
        (0.50, -34.0), (0.66, 4.0), (0.82, 10.0), (0.93, 14.0),
    ]
    foot = _cycle_table(phase, foot_table) * sign
    if reverse:
        foot = _cycle_table(1.0 - phase, foot_table) * -1.0
    return thigh, shin, foot


def gait_keys(duration_frames, thigh_amp=34, shin_bend=46, arm_amp=30,
              arm_bend=34, lean=6, bob=0.03, roll=3.0, sway=0.0,
              reverse=False, arms_up=0, head_yaw=0, steps=16):
    """Pose to pose biped gait with weight shift and counter rotation.

    Sixteen samples per cycle capture contact, loading, passing, heel
    rise, toe off and swing clearance for both legs. Pelvis yaw and
    roll lead, chest counter rotates with a small lag, arms swing
    against the legs with forearm follow through, and the head stays
    steadier than the chest. The last key repeats the first.
    """
    keys = []
    for i in range(steps + 1):
        t = (i % steps) / steps
        frame = 1 + round(duration_frames * i / steps)
        swing = math.sin(2 * math.pi * t)
        swing_lag = math.sin(2 * math.pi * (t - 0.045))
        # Left contact at t 0.25, right contact at t 0.75.
        thigh_l, shin_l, foot_l = _leg_gait(t - 0.25, thigh_amp,
                                            shin_bend, reverse)
        thigh_r, shin_r, foot_r = _leg_gait(t - 0.75, thigh_amp,
                                            shin_bend, reverse)
        if reverse:
            thigh_l, thigh_r = -thigh_l, -thigh_r
        # Pelvis is lowest in double support, highest in midstance.
        bob_z = -bob * (0.55 + 0.45 * math.cos(4 * math.pi * t))
        weight_shift = sway * swing + 0.012 * swing
        arm_l = arm_amp * swing_lag - arms_up
        arm_r = -arm_amp * swing_lag - arms_up
        pose = {
            "Hips": (lean * 0.55, roll * 0.45 * swing, roll * swing),
            "Spine": (lean * 0.45, -roll * 0.35 * swing_lag,
                      -roll * 0.55 * swing_lag),
            "Chest": (lean * 0.65, -roll * 0.85 * swing_lag,
                      -roll * 1.55 * swing_lag),
            "Head": (-lean * 0.9, roll * 0.45 * swing_lag,
                     head_yaw + roll * 0.75 * swing_lag),
            "Thigh.L": (thigh_l, 0, 2.5),
            "Shin.L": (shin_l, 0, 0),
            "Foot.L": (foot_l, 0, 0),
            "Thigh.R": (thigh_r, 0, -2.5),
            "Shin.R": (shin_r, 0, 0),
            "Foot.R": (foot_r, 0, 0),
            "UpperArm.L": (arm_l, -6 - arms_up * 0.35, 0),
            "Forearm.L": (-arm_bend - 18 * max(0.0, swing_lag)
                          - arms_up * 0.3, 0, 0),
            "UpperArm.R": (arm_r, 6 + arms_up * 0.35, 0),
            "Forearm.R": (-arm_bend - 18 * max(0.0, -swing_lag)
                          - arms_up * 0.3, 0, 0),
        }
        keys.append((frame, pose, (weight_shift, 0, bob_z)))
    return keys


def strafe_keys(direction, duration_frames=16, steps=16):
    """Sideways shuffle with lead and trail leg roles.

    The lead leg reaches, plants and pulls; the trail leg pushes and
    recovers. Torso leans into travel, chest counter rotates, and the
    weapon arms stay up instead of swinging like a walk cycle.
    """
    keys = []
    for i in range(steps + 1):
        t = (i % steps) / steps
        frame = 1 + round(duration_frames * i / steps)
        swing = math.sin(2 * math.pi * t)
        swing_lag = math.sin(2 * math.pi * (t - 0.05))
        lead_phase = t - 0.25
        trail_phase = t - 0.75
        _, shin_lead, foot_lead = _leg_gait(lead_phase, 20, 42)
        _, shin_trail, foot_trail = _leg_gait(trail_phase, 20, 42)
        shin_l = shin_lead if direction > 0 else shin_trail
        shin_r = shin_trail if direction > 0 else shin_lead
        foot_l = foot_lead if direction > 0 else foot_trail
        foot_r = foot_trail if direction > 0 else foot_lead
        pose = {
            "Hips": (4, direction * 7, direction * 4 * swing),
            "Spine": (3, direction * 5, -direction * 3 * swing_lag),
            "Chest": (6, direction * 8, -direction * 14),
            "Head": (-6, -direction * 6, direction * 12),
            "Thigh.L": (-8, -27 * swing * direction, 3),
            "Shin.L": (shin_l, 0, 0),
            "Foot.L": (foot_l * 0.55, -10 * swing * direction, 0),
            "Thigh.R": (-8, 27 * swing * direction, -3),
            "Shin.R": (shin_r, 0, 0),
            "Foot.R": (foot_r * 0.55, 10 * swing * direction, 0),
            "UpperArm.L": (-42 - 12 * swing_lag, -16, 0),
            "Forearm.L": (-58 - 10 * max(0.0, swing_lag), 0, 0),
            "UpperArm.R": (-42 + 12 * swing_lag, 16, 0),
            "Forearm.R": (-58 - 10 * max(0.0, -swing_lag), 0, 0),
        }
        bob_z = -0.035 * (0.55 + 0.45 * math.cos(4 * math.pi * t))
        keys.append((frame, pose,
                     (direction * 0.04 * swing, 0, bob_z)))
    return keys
