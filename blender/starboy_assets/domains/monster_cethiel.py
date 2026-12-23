"""Cethiel monster domain.

Builds the shipping kaiju from the clean CC0 source blend stored in
blender/source/clean/cethiel-dragon. The source is scaled to avenue
size, repainted toward slate, olive and charcoal, given an original
fissure crystal weak point, and authored with original Roar, Hurt,
Stagger, Kneel and TailSweep clips on the existing 32 bone rig.
Idle, Walk, Attack and Death are preserved with measured ground
lift only. No conditional asset enters this domain.
"""
import json
import math
import os

try:
    import bpy
except ImportError:  # pure tests import this module without Blender
    bpy = None
try:
    from mathutils import Matrix, Quaternion, Vector
except ImportError:
    Matrix = Quaternion = Vector = None

FPS = 24
SCALE = 23.0
Z_OFFSET = 7.07


def _repaint_texture(image):
    """Warm brown source paint to slate, olive and charcoal.

    Bright amber pixels are preserved for the eye read. White UV
    background becomes dark slate so mip bleeding cannot halo the
    silhouette at avenue distance.
    """
    image.scale(944, 840)
    pixels = list(image.pixels)
    for i in range(0, len(pixels), 4):
        r, g, b = pixels[i], pixels[i + 1], pixels[i + 2]
        lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if r > 0.55 and 0.22 < g < 0.68 and b < 0.28:
            pixels[i] = min(1.0, r * 1.05)
            pixels[i + 1] = g * 0.92
            pixels[i + 2] = b * 0.65
            continue
        t = max(0.0, min(1.0, lum)) ** 0.78
        warmth = max(0.0, r - b)
        pixels[i] = 0.085 + 0.620 * t + 0.035 * warmth
        pixels[i + 1] = 0.105 + 0.710 * t + 0.045 * warmth
        pixels[i + 2] = 0.090 + 0.540 * t
        pixels[i + 3] = 1.0
    image.pixels = pixels
    image.name = "cethiel_dragon_body_944"
    image.pack()


def _prepare(ctx):
    source = ctx.config.clean_source_dir / "cethiel-dragon"
    bpy.ops.wm.open_mainfile(filepath=str(source / "dragon-2_80.blend"))
    bpy.context.scene.render.fps = FPS
    for obj in list(bpy.data.objects):
        if obj.name not in ("dragon", "Armature"):
            bpy.data.objects.remove(obj, do_unlink=True)
    arm = bpy.data.objects["Armature"]
    body = bpy.data.objects["dragon"]
    arm.name = "CethielDragonRig"
    body.name = "CethielDragon"
    arm.parent = None
    if arm.animation_data:
        for track in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(track)
    for modifier in list(body.modifiers):
        if modifier.type != "ARMATURE":
            body.modifiers.remove(modifier)
    if "Die" in bpy.data.actions:
        bpy.data.actions["Die"].name = "Death"
    for obj in (arm, body):
        obj.scale = (SCALE, SCALE, SCALE)
        obj.location.z += Z_OFFSET
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=False,
                                   scale=True)
    # Bake the ground offset into mesh vertices and rest bones so
    # both objects sit at the origin. The weak point authoring and
    # glTF skinning then share one world space, with no hidden
    # armature location shifting the fissure or bone markers.
    for vert in body.data.vertices:
        vert.co.z += body.location.z
    body.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in arm.data.edit_bones:
        bone.use_connect = False
    for bone in arm.data.edit_bones:
        bone.head.z += arm.location.z
        bone.tail.z += arm.location.z
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.location = (0.0, 0.0, 0.0)
    arm.data.pose_position = "POSE"
    # Body material and repainted texture.
    material = body.data.materials[0]
    material.name = "CethielDragonBody"
    image = bpy.data.images.get("dragon.png")
    if image is None:
        image = bpy.data.images.load(str(source / "dragon.png"))
    else:
        image.filepath = str(source / "dragon.png")
        image.reload()
    _repaint_texture(image)
    bsdf = material.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    for node in material.node_tree.nodes:
        if node.type == "TEX_IMAGE":
            node.image = image
    # Weak point placeholder. The fissure authoring below replaces
    # this mesh and keeps these two materials.
    crystal = bpy.data.materials.new("WeakPointCrystal")
    crystal.use_nodes = True
    cbsdf = crystal.node_tree.nodes["Principled BSDF"]
    cbsdf.inputs["Base Color"].default_value = (0.22, 0.045, 0.006, 1.0)
    cbsdf.inputs["Roughness"].default_value = 0.25
    cbsdf.inputs["Emission Color"].default_value = (1.0, 0.20, 0.01, 1.0)
    cbsdf.inputs["Emission Strength"].default_value = 1.7
    basalt = bpy.data.materials.new("WeakPointBasalt")
    basalt.use_nodes = True
    bbsdf = basalt.node_tree.nodes["Principled BSDF"]
    bbsdf.inputs["Base Color"].default_value = (0.028, 0.033, 0.033, 1.0)
    bbsdf.inputs["Roughness"].default_value = 0.95
    wp_mesh = bpy.data.meshes.new("WeakPointPlaceholder")
    wp = bpy.data.objects.new("WeakPoint", wp_mesh)
    bpy.context.collection.objects.link(wp)
    wp.parent = arm
    modifier = wp.modifiers.new("Armature", "ARMATURE")
    modifier.object = arm
    wp_mesh.materials.append(crystal)
    wp_mesh.materials.append(basalt)
    return arm, body, wp


def build_monster(ctx):
    if bpy is None:
        raise SystemExit("monster build needs Blender")
    arm, body, wp = _prepare(ctx)
    facts = _author(ctx, arm, body, wp)
    _record_metrics(ctx, arm, facts)
    return facts


def _record_metrics(ctx, arm, facts):
    from .external_clean import parse_glb, triangle_count
    path = ctx.config.models_dir / "giant_monster.glb"
    doc, buf = parse_glb(path.read_bytes())
    mins = [1e9] * 3
    maxs = [-1e9] * 3
    for node in doc.get("nodes", []):
        if "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            for axis in range(3):
                mins[axis] = min(mins[axis], acc["min"][axis])
                maxs[axis] = max(maxs[axis], acc["max"][axis])
    clips = {}
    for action in bpy.data.actions:
        start, end = action.frame_range
        clips[action.name] = {
            "frames": [int(round(start)), int(round(end))],
            "duration_s": round((end - start) / FPS, 3),
        }
    images = []
    for image in doc.get("images", []):
        view = doc["bufferViews"][image["bufferView"]]
        info = {"name": image.get("name", ""),
                "mime": image.get("mimeType", ""),
                "embedded_bytes": view["byteLength"]}
        images.append(info)
        ctx.metrics["textures"][info["name"]] = info
    entry = {
        "file": str(path.relative_to(ctx.config.root)),
        "objects": ["CethielDragonRig", "CethielDragon", "WeakPoint"],
        "nodes": [n.get("name", "") for n in doc.get("nodes", [])],
        "object_triangles": {},
        "triangles": triangle_count(doc),
        "bbox_min": [round(v, 3) for v in mins],
        "bbox_max": [round(v, 3) for v in maxs],
        "size_m": [round(maxs[i] - mins[i], 3) for i in range(3)],
        "bones": [b.name for b in arm.data.bones],
        "clips": clips,
        "bytes": path.stat().st_size,
        "forward_godot": "+Z",
        "child_yaw_rad": 0.0,
        "materials": [m.get("name", "")
                      for m in doc.get("materials", [])],
        "source": ("Cethiel Dragon CC0 reprocessed, original clips "
                   "and fissure weak point, see "
                   "docs/ASSET_LICENSES.md"),
        "author_facts": facts,
    }
    if images:
        entry["images"] = images
        entry["embedded_texture_bytes"] = sum(
            i["embedded_bytes"] for i in images)
    ctx.metrics["assets"]["giant_monster"] = entry
    print("ASSET giant_monster", entry["triangles"], "tris",
          entry["bytes"], "bytes")


def _author(ctx, arm, body, wp):
    gn = {g.index: g.name for g in body.vertex_groups}
    FOOT_IDX = [v.index for v in body.data.vertices
                if any("foot" in gn[g.group] and g.weight > 0.5
                       for g in v.groups)]

    def evaluated_points(obj):
        dg = bpy.context.evaluated_depsgraph_get()
        eo = obj.evaluated_get(dg)
        me = eo.to_mesh()
        pts = [eo.matrix_world @ v.co for v in me.vertices]
        eo.to_mesh_clear()
        return pts

    def set_action(name):
        act = bpy.data.actions[name]
        if arm.animation_data is None:
            arm.animation_data_create()
        arm.animation_data.action = act
        if act.slots:
            arm.animation_data.action_slot = act.slots[0]
        return act

    def channelbag(act):
        return act.layers[0].strips[0].channelbag(act.slots[0])

    # Neutral pose: Idle frame 1, shared start pose of every clip.
    set_action("Idle")
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    NEUTRAL = {}
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        NEUTRAL[pb.name] = (Vector(pb.location), Quaternion(pb.rotation_quaternion),
                            Vector(pb.scale))


    def reset_pose():
        for pb in arm.pose.bones:
            loc, quat, scale = NEUTRAL[pb.name]
            pb.location = loc
            pb.rotation_quaternion = quat
            pb.scale = scale
        bpy.context.view_layer.update()


    # Source actions are sparse. Bake the four preserved clips per
    # frame before ground correction, otherwise a lift keyed only
    # on sparse base keys interpolates away between keys and the
    # Death collapse still sinks through the road.
    for clip_name in ("Idle", "Walk", "Attack", "Death"):
        source_action = set_action(clip_name)
        f0 = int(round(source_action.frame_range[0]))
        f1 = int(round(source_action.frame_range[1]))
        samples = []
        for frame in range(f0, f1 + 1):
            bpy.context.scene.frame_set(frame)
            bpy.context.view_layer.update()
            samples.append({
                pb.name: (Vector(pb.location),
                          Quaternion(pb.rotation_quaternion),
                          Vector(pb.scale))
                for pb in arm.pose.bones})
        baked = bpy.data.actions.new(name=clip_name + "_baked")
        baked.use_fake_user = True
        arm.animation_data.action = baked
        if baked.slots:
            arm.animation_data.action_slot = baked.slots[0]
        for offset, sample in enumerate(samples):
            frame = f0 + offset
            for pb in arm.pose.bones:
                loc, quat, scale = sample[pb.name]
                pb.rotation_mode = "QUATERNION"
                pb.location = loc
                pb.rotation_quaternion = quat
                pb.scale = scale
                pb.keyframe_insert(data_path="location", frame=frame)
                pb.keyframe_insert(data_path="rotation_quaternion",
                                   frame=frame)
                pb.keyframe_insert(data_path="scale", frame=frame)
        source_action.name = clip_name + "_source"
        baked.name = clip_name
        bpy.data.actions.remove(source_action)
    # Return to Idle frame 1 before resetting. Resetting while the
    # Death action is still evaluated would let animation overwrite
    # the neutral pose and skew the fissure skin delta.
    set_action("Idle")
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    reset_pose()

    facts = {"source": "Cethiel Dragon CC0 source blend, recolored and scaled for Starboy",
             "existing_clip_ground_lift": {}, "new_clips": {}}

    # ---------------------------------------------------------------- fissure
    # Desired fissure placement in evaluated Idle frame 0 space. Chest front
    # surface sits near y -5.4 to -5.8 for z 4.5 to 7.5, head toward -Y.
    # Convert desired points into bind space for rigid neck1 skinning.
    neck1 = arm.pose.bones["neck1"]
    skin_delta = neck1.matrix @ arm.data.bones["neck1"].matrix_local.inverted()
    skin_delta_inv = skin_delta.inverted()

    verts = []
    faces = []
    face_material = []  # 0 crystal, 1 basalt


    def add_vert(p):
        verts.append(tuple(skin_delta_inv @ Vector(p)))
        return len(verts) - 1


    def add_octa(center, axis_xz, half_len, half_width, front_y, back_y):
        """Elongated octahedron lying in the XZ plane, tip toward -Y."""
        c = Vector(center)
        d = Vector((axis_xz[0], 0.0, axis_xz[1])).normalized()
        side = Vector((-d.z, 0.0, d.x))
        top = add_vert(c + d * half_len)
        bot = add_vert(c - d * half_len)
        left = add_vert(c + side * half_width)
        right = add_vert(c - side * half_width)
        front = add_vert((c.x, front_y, c.z))
        back = add_vert((c.x, back_y, c.z))
        for a, b in ((top, left), (left, bot), (bot, right), (right, top)):
            faces.append((front, b, a))
            face_material.append(0)
            faces.append((back, a, b))
            face_material.append(0)


    def add_lip(center, axis_xz, half_len, half_width, front_y, back_y):
        start_faces = len(faces)
        add_octa(center, axis_xz, half_len, half_width, front_y, back_y)
        for i in range(start_faces, len(faces)):
            face_material[i] = 1


    # Dark crack backing plate behind the crystal, a tall thin diamond strip.
    backing = [(0.0, -5.62, 7.78), (0.46, -5.55, 6.55), (0.34, -5.58, 5.35),
               (0.0, -5.62, 4.42), (-0.38, -5.58, 5.35), (-0.50, -5.55, 6.55)]
    bidx = [add_vert(p) for p in backing]
    center_idx = add_vert((0.0, -5.70, 6.10))
    for i in range(len(bidx)):
        faces.append((center_idx, bidx[i], bidx[(i + 1) % len(bidx)]))
        face_material.append(1)

    # Crystal shards along a zigzag vertical crack path.
    crack = [(0.06, 7.52), (-0.20, 6.92), (0.24, 6.32),
             (-0.14, 5.72), (0.16, 5.12), (-0.03, 4.62)]
    for i in range(len(crack) - 1):
        x0, z0 = crack[i]
        x1, z1 = crack[i + 1]
        mid = ((x0 + x1) / 2.0, -5.95, (z0 + z1) / 2.0)
        add_octa(mid, (x1 - x0, z1 - z0), 0.42, 0.13, -6.38, -5.25)
    # Two diagonal branch shards, angled down and out, never horizontal.
    add_octa((0.52, -5.88, 6.02), (0.85, -0.53), 0.44, 0.11, -6.22, -5.30)
    add_octa((-0.48, -5.88, 5.42), (-0.85, -0.53), 0.40, 0.10, -6.18, -5.30)
    add_octa((0.40, -5.86, 7.05), (0.72, 0.62), 0.34, 0.09, -6.14, -5.32)

    # Basalt lips flanking the crack, irregular and recessed.
    lip_specs = [
        ((0.62, -5.72, 7.05), (0.18, 1.0), 0.62, 0.34),
        ((0.70, -5.68, 5.95), (-0.22, 1.0), 0.66, 0.38),
        ((0.58, -5.72, 4.95), (0.26, 1.0), 0.55, 0.32),
        ((-0.64, -5.72, 6.85), (-0.20, 1.0), 0.58, 0.36),
        ((-0.68, -5.68, 5.75), (0.24, 1.0), 0.64, 0.37),
        ((-0.56, -5.72, 4.82), (-0.28, 1.0), 0.50, 0.30),
    ]
    for center, axis, hl, hw in lip_specs:
        add_lip(center, axis, hl, hw, -6.08, -4.85)

    old_mats = list(wp.data.materials)
    new_mesh = bpy.data.meshes.new("WeakPointMesh")
    new_mesh.from_pydata(verts, [], faces)
    new_mesh.update()
    for poly, mi in zip(new_mesh.polygons, face_material):
        poly.material_index = mi
        poly.use_smooth = False
    for m in old_mats:
        new_mesh.materials.append(m)
    old_mesh = wp.data
    wp.data = new_mesh
    bpy.data.meshes.remove(old_mesh)
    # Rigid skin to neck1, rigid to the chest bone.
    for group in list(wp.vertex_groups):
        wp.vertex_groups.remove(group)
    group = wp.vertex_groups.new(name="neck1")
    group.add(list(range(len(verts))), 1.0, "REPLACE")
    # Stronger emission so the fissure reads at avenue distance.
    crystal_mat = bpy.data.materials["WeakPointCrystal"]
    cbsdf = crystal_mat.node_tree.nodes["Principled BSDF"]
    cbsdf.inputs["Emission Color"].default_value = (1.0, 0.20, 0.010, 1.0)
    cbsdf.inputs["Emission Strength"].default_value = 1.7
    cbsdf.inputs["Base Color"].default_value = (0.22, 0.045, 0.006, 1.0)
    basalt_mat = bpy.data.materials["WeakPointBasalt"]
    bbsdf = basalt_mat.node_tree.nodes["Principled BSDF"]
    bbsdf.inputs["Base Color"].default_value = (0.028, 0.033, 0.033, 1.0)
    bbsdf.inputs["Roughness"].default_value = 0.95
    facts["weak_point"] = {
        "design": "recessed vertical zigzag fissure crystal, 8 shards, "
                  "6 basalt lips, dark crack backing, skinned rigid to neck1",
        "tris": len(faces), "verts": len(verts),
        "front_tip_y_idle": -6.38, "chest_surface_y_idle": -5.4,
    }

    # ------------------------------------------------- existing clip ground lift
    base_rest_rot = arm.data.bones["base"].matrix_local.to_3x3()
    for name in ["Idle", "Walk", "Attack", "Death"]:
        act = set_action(name)
        f0, f1 = int(round(act.frame_range[0])), int(round(act.frame_range[1]))
        needed = []
        for f in range(f0, f1 + 1):
            bpy.context.scene.frame_set(f)
            bpy.context.view_layer.update()
            pts = evaluated_points(body)
            sole_min = min(pts[i].z for i in FOOT_IDX)
            overall_min = min(p.z for p in pts)
            needed.append(max(0.0, -sole_min, -0.02 - overall_min))
        lift = []
        for i in range(len(needed)):
            window = needed[max(0, i - 2):i + 3]
            smoothed = sum(window) / len(window)
            lift.append(max(smoothed, needed[i] - 0.02))
        if max(lift) > 0.001:
            cb = channelbag(act)
            for axis in range(3):
                fc = None
                for cand in cb.fcurves:
                    if (cand.data_path == 'pose.bones["base"].location'
                            and cand.array_index == axis):
                        fc = cand
                        break
                for kp in fc.keyframe_points:
                    idx = int(round(kp.co.x)) - f0
                    if 0 <= idx < len(lift):
                        delta = base_rest_rot.inverted() @ Vector((0.0, 0.0, lift[idx]))
                        kp.co.y += delta[axis]
                        kp.handle_left.y += delta[axis]
                        kp.handle_right.y += delta[axis]
                fc.update()
        # Verify residual penetration after the lift.
        sole_after = []
        overall_after = []
        for f in range(f0, f1 + 1):
            bpy.context.scene.frame_set(f)
            bpy.context.view_layer.update()
            pts = evaluated_points(body)
            sole_after.append(min(pts[i].z for i in FOOT_IDX))
            overall_after.append(min(p.z for p in pts))
        facts["existing_clip_ground_lift"][name] = {
            "max_lift_m": round(max(lift), 3),
            "frames_lifted": sum(1 for v in lift if v > 0.005),
            "sole_min_after_m": round(min(sole_after), 3),
            "overall_min_after_m": round(min(overall_after), 3),
        }
        print("GROUND", name, facts["existing_clip_ground_lift"][name])

    # ------------------------------------------------------------ new clips
    ORDER = ["base", "back1", "back2", "neck1", "neck2", "neck3",
             "jaw_upper", "jaw_lower", "tongue",
             "wing_lower.L", "wing_upper.L", "wing_lower.R", "wing_upper.R",
             "leg_front_shoulder.L", "leg_front_upper.L", "leg_front_lower.L",
             "leg_front_foot.L", "leg_front_shoulder.R", "leg_front_upper.R",
             "leg_front_lower.R", "leg_front_foot.R",
             "leg_back_hip.L", "leg_back_upper.L", "leg_back_lower.L",
             "leg_back_foot.L", "leg_back_hip.R", "leg_back_upper.R",
             "leg_back_lower.R", "leg_back_foot.R",
             "tail1", "tail2", "tail3"]
    ORDER_IDX = {n: i for i, n in enumerate(ORDER)}
    X = Vector((1.0, 0.0, 0.0))
    Y = Vector((0.0, 1.0, 0.0))
    Z = Vector((0.0, 0.0, 1.0))


    def ss(a, b, t):
        if t <= a:
            return 0.0
        if t >= b:
            return 1.0
        u = (t - a) / (b - a)
        return u * u * (3.0 - 2.0 * u)


    def envelope(t, rise_a, rise_b, fall_a, fall_b):
        return ss(rise_a, rise_b, t) * (1.0 - ss(fall_a, fall_b, t))


    # Pose spec entries: (bone, world axis, degrees at amount 1, envelope key)
    # Sign conventions, head toward -Y, left +X, up +Z:
    # pitch nose up is -X, jaw open is jaw_lower +X, roll left side down is
    # +Y, yaw head toward left is +Z, tail lift is +X, tail yaw tip toward
    # right is +Z, front leg swing forward is -X, fold back is +X.
    CLIPS = {
        "Roar": {
            "duration": 2.5,
            "amounts": lambda t: {
                "crouch": envelope(t, 0.0, 0.45, 0.55, 0.95),
                "rear": envelope(t, 0.45, 1.05, 1.85, 2.5),
                "jaw": envelope(t, 0.55, 1.0, 1.8, 2.35),
                "tremble": (envelope(t, 1.0, 1.25, 1.7, 2.0)
                            * math.sin((t - 1.0) * math.tau * 5.0)),
                "settle": envelope(t, 1.85, 2.2, 2.35, 2.5),
            },
            "offset": lambda a: Vector((0.0, 0.6 * a["rear"] - 0.3 * a["crouch"],
                                        0.25 * a["rear"] - 0.25 * a["crouch"])),
            "spec": [
                ("base", X, 5.0, "crouch"), ("base", X, -4.5, "rear"),
                ("back1", X, 4.0, "crouch"), ("back1", X, -3.5, "rear"),
                ("back2", X, 3.0, "crouch"), ("back2", X, -2.5, "rear"),
                ("neck1", X, 10.0, "crouch"), ("neck1", X, -10.0, "rear"),
                ("neck2", X, 8.0, "crouch"), ("neck2", X, -11.0, "rear"),
                ("neck3", X, 6.0, "crouch"), ("neck3", X, -12.0, "rear"),
                ("neck3", X, 2.2, "tremble"),
                ("jaw_lower", X, 36.0, "jaw"), ("jaw_lower", X, 3.0, "tremble"),
                ("jaw_upper", X, -7.0, "jaw"), ("tongue", X, 12.0, "jaw"),
                ("wing_lower.L", Y, -24.0, "rear"), ("wing_lower.R", Y, 24.0, "rear"),
                ("wing_lower.L", Z, 10.0, "rear"), ("wing_lower.R", Z, -10.0, "rear"),
                ("wing_upper.L", Y, -14.0, "rear"), ("wing_upper.R", Y, 14.0, "rear"),
                ("wing_lower.L", Y, 6.0, "crouch"), ("wing_lower.R", Y, -6.0, "crouch"),
                ("leg_front_upper.L", X, -9.0, "rear"),
                ("leg_front_upper.R", X, -9.0, "rear"),
                ("leg_front_lower.L", X, 7.0, "rear"),
                ("leg_front_lower.R", X, 7.0, "rear"),
                ("leg_front_upper.L", X, 8.0, "crouch"),
                ("leg_front_upper.R", X, 8.0, "crouch"),
                ("leg_front_lower.L", X, 10.0, "crouch"),
                ("leg_front_lower.R", X, 10.0, "crouch"),
                ("leg_back_upper.L", X, 6.0, "crouch"),
                ("leg_back_upper.R", X, 6.0, "crouch"),
                ("leg_front_foot.L", X, -18.0, "crouch"),
                ("leg_front_foot.R", X, -18.0, "crouch"),
                ("leg_front_foot.L", X, 2.0, "rear"),
                ("leg_front_foot.R", X, 2.0, "rear"),
                ("leg_back_foot.L", X, -6.0, "crouch"),
                ("leg_back_foot.R", X, -6.0, "crouch"),
                ("tail1", X, -2.0, "rear"), ("tail2", X, -1.5, "rear"),
                ("tail3", X, 10.0, "rear"), ("tail1", Z, 5.0, "tremble"),
                ("tail2", Z, -6.0, "tremble"),
            ],
        },
        "Hurt": {
            "duration": 0.75,
            "amounts": lambda t: {
                "hit": envelope(t, 0.0, 0.10, 0.30, 0.75),
                "snap": envelope(t, 0.0, 0.08, 0.22, 0.55),
                "shake": (envelope(t, 0.08, 0.16, 0.45, 0.75)
                          * math.sin((t - 0.08) * math.tau * 7.0)),
            },
            "offset": lambda a: Vector((0.35 * a["hit"], 0.55 * a["hit"],
                                        -0.05 * a["hit"])),
            "spec": [
                ("base", Y, 3.0, "hit"), ("base", Z, -4.0, "hit"),
                ("back1", Y, 2.5, "hit"), ("back2", Y, 2.0, "hit"),
                ("neck1", Z, -13.0, "hit"), ("neck1", X, 9.0, "hit"),
                ("neck2", Z, -15.0, "hit"), ("neck2", X, 8.0, "hit"),
                ("neck3", Z, -12.0, "hit"), ("neck3", X, 7.0, "hit"),
                ("neck3", Z, 4.0, "shake"),
                ("jaw_lower", X, 16.0, "snap"), ("jaw_upper", X, -4.0, "snap"),
                ("wing_lower.L", Y, -14.0, "snap"), ("wing_lower.R", Y, 9.0, "snap"),
                ("wing_upper.L", Y, -10.0, "snap"), ("wing_upper.R", Y, 7.0, "snap"),
                ("leg_front_upper.R", X, -22.0, "hit"),
                ("leg_front_lower.R", X, 30.0, "hit"),
                ("leg_front_foot.R", X, -10.0, "hit"),
                ("leg_front_upper.L", X, 5.0, "hit"),
                ("leg_front_foot.L", X, -5.0, "hit"),
                ("tail1", Z, 9.0, "hit"), ("tail2", Z, 11.0, "hit"),
                ("tail3", Z, -8.0, "shake"),
            ],
        },
        "Stagger": {
            "duration": 1.75,
            "amounts": lambda t: {
                "roll": envelope(t, 0.0, 0.35, 1.05, 1.75),
                "step": envelope(t, 0.25, 0.65, 0.85, 1.30),
                "wobble": (envelope(t, 0.35, 0.55, 1.35, 1.75)
                           * math.sin((t - 0.35) * math.tau * 2.2)),
                "recover": envelope(t, 1.05, 1.45, 1.60, 1.75),
            },
            "offset": lambda a: Vector((-0.6 * a["roll"], 0.35 * a["roll"],
                                        -0.15 * a["roll"])),
            "spec": [
                ("base", Y, 6.5, "roll"), ("base", Z, 6.0, "roll"),
                ("base", Y, 3.5, "wobble"),
                ("back1", Y, 3.0, "roll"), ("back2", Y, 2.0, "roll"),
                ("back1", Z, 5.0, "roll"), ("back2", Z, -6.0, "roll"),
                ("neck1", Y, -9.0, "roll"), ("neck1", Z, -10.0, "roll"),
                ("neck2", Y, -8.0, "roll"), ("neck2", X, 10.0, "roll"),
                ("neck3", Z, -9.0, "roll"), ("neck3", X, 9.0, "roll"),
                ("neck3", Z, 5.0, "wobble"),
                ("jaw_lower", X, 13.0, "roll"),
                ("wing_lower.L", Y, -22.0, "roll"), ("wing_lower.R", Y, 12.0, "roll"),
                ("wing_upper.L", Y, -14.0, "roll"), ("wing_upper.R", Y, 9.0, "roll"),
                ("leg_front_upper.R", X, -24.0, "step"),
                ("leg_front_lower.R", X, 30.0, "step"),
                ("leg_front_shoulder.R", Y, 13.0, "step"),
                ("leg_front_upper.L", X, 7.0, "roll"),
                ("leg_front_lower.L", X, 9.0, "roll"),
                ("leg_back_upper.L", X, 8.0, "roll"),
                ("leg_back_lower.L", X, 10.0, "roll"),
                ("leg_back_upper.R", X, -7.0, "step"),
                ("leg_back_lower.R", X, 12.0, "step"),
                ("leg_front_foot.L", X, -16.0, "roll"),
                ("leg_back_foot.L", X, -18.0, "roll"),
                ("leg_front_foot.R", X, -6.0, "step"),
                ("leg_back_foot.R", X, -5.0, "step"),
                ("tail1", Z, -13.0, "roll"), ("tail2", Z, -15.0, "roll"),
                ("tail3", Z, 10.0, "wobble"), ("tail1", X, 7.0, "roll"),
            ],
        },
        "Kneel": {
            "duration": 2.5,
            "amounts": lambda t: {
                "sink": envelope(t, 0.0, 0.85, 1.80, 2.5),
                "bow": envelope(t, 0.25, 1.05, 1.75, 2.45),
                "breathe": (envelope(t, 0.9, 1.15, 1.65, 1.9)
                            * math.sin((t - 0.9) * math.tau * 0.9)),
            },
            "offset": lambda a: Vector((0.0, -0.6 * a["sink"],
                                        -3.2 * a["sink"])),
            "spec": [
                ("base", X, 4.0, "sink"), ("back1", X, 3.0, "sink"),
                ("back2", X, -5.0, "sink"),
                ("neck1", X, 20.0, "bow"), ("neck2", X, 18.0, "bow"),
                ("neck3", X, 15.0, "bow"), ("neck2", X, 2.0, "breathe"),
                ("jaw_lower", X, 9.0, "bow"),
                ("wing_lower.L", Y, 18.0, "sink"), ("wing_lower.R", Y, -18.0, "sink"),
                ("wing_upper.L", Y, 12.0, "sink"), ("wing_upper.R", Y, -12.0, "sink"),
                ("leg_front_upper.L", X, 30.0, "sink"),
                ("leg_front_upper.R", X, 30.0, "sink"),
                ("leg_front_lower.L", X, 55.0, "sink"),
                ("leg_front_lower.R", X, 55.0, "sink"),
                ("leg_front_foot.L", X, -75.0, "sink"),
                ("leg_front_foot.R", X, -75.0, "sink"),
                ("leg_back_upper.L", X, -26.0, "sink"),
                ("leg_back_upper.R", X, -26.0, "sink"),
                ("leg_back_lower.L", X, 48.0, "sink"),
                ("leg_back_lower.R", X, 48.0, "sink"),
                ("leg_back_foot.L", X, -28.0, "sink"),
                ("leg_back_foot.R", X, -28.0, "sink"),
                ("tail1", X, 6.0, "sink"), ("tail2", X, 5.0, "sink"),
                ("tail3", X, 8.0, "sink"), ("tail3", Z, 9.0, "sink"),
            ],
        },
        "TailSweep": {
            "duration": 2.0,
            "amounts": lambda t: {
                "wind": envelope(t, 0.0, 0.55, 0.62, 0.80),
                "sweep": envelope(t, 0.55, 0.95, 1.45, 2.0),
                "crouch": envelope(t, 0.0, 0.5, 1.5, 2.0),
                "follow": envelope(t, 0.8, 1.15, 1.55, 2.0),
            },
            "offset": lambda a: Vector((0.45 * a["wind"] - 0.35 * a["sweep"],
                                        0.25 * a["crouch"],
                                        -0.22 * a["crouch"])),
            "spec": [
                ("base", Y, -4.0, "crouch"), ("base", Z, -7.0, "wind"),
                ("base", Z, 9.0, "sweep"), ("base", X, 4.0, "crouch"),
                ("back1", Z, -9.0, "wind"), ("back1", Z, 11.0, "sweep"),
                ("back2", Z, -13.0, "wind"), ("back2", Z, 16.0, "sweep"),
                ("neck1", Z, 8.0, "wind"), ("neck1", Z, -10.0, "sweep"),
                ("neck2", Z, 7.0, "wind"), ("neck2", Z, -9.0, "sweep"),
                ("neck3", X, 8.0, "crouch"), ("jaw_lower", X, 10.0, "sweep"),
                ("wing_lower.L", Y, -12.0, "crouch"),
                ("wing_lower.R", Y, 12.0, "crouch"),
                ("leg_front_upper.L", X, 9.0, "crouch"),
                ("leg_front_upper.R", X, 9.0, "crouch"),
                ("leg_front_lower.L", X, 11.0, "crouch"),
                ("leg_front_lower.R", X, 11.0, "crouch"),
                ("leg_back_upper.L", X, 8.0, "crouch"),
                ("leg_back_upper.R", X, 8.0, "crouch"),
                ("leg_back_lower.L", X, 10.0, "crouch"),
                ("leg_back_lower.R", X, 10.0, "crouch"),
                ("leg_front_foot.L", X, -20.0, "crouch"),
                ("leg_front_foot.R", X, -20.0, "crouch"),
                ("leg_back_foot.L", X, -18.0, "crouch"),
                ("leg_back_foot.R", X, -18.0, "crouch"),
                ("tail1", Z, -26.0, "wind"), ("tail2", Z, -30.0, "wind"),
                ("tail3", Z, -26.0, "wind"),
                ("tail1", Z, 34.0, "sweep"), ("tail2", Z, 40.0, "sweep"),
                ("tail3", Z, 34.0, "follow"),
                ("tail1", X, -5.0, "crouch"), ("tail2", X, -4.0, "crouch"),
                ("tail3", X, -4.0, "sweep"),
            ],
        },
    }


    def apply_world_rotation(bone_name, axis, degrees):
        if abs(degrees) < 1e-6:
            return
        pb = arm.pose.bones[bone_name]
        bpy.context.view_layer.update()
        head = Vector(pb.head)
        rot = Matrix.Rotation(math.radians(degrees), 4, axis)
        m = (Matrix.Translation(head) @ rot @ Matrix.Translation(-head)
             @ pb.matrix)
        pb.matrix = m
        bpy.context.view_layer.update()


    for clip_name, clip in CLIPS.items():
        act = bpy.data.actions.new(name=clip_name)
        act.use_fake_user = True
        arm.animation_data.action = act
        if act.slots:
            arm.animation_data.action_slot = act.slots[0]
        frames = int(round(clip["duration"] * FPS))
        spec = sorted(clip["spec"], key=lambda s: ORDER_IDX[s[0]])
        max_lift = 0.0
        lift_frames = 0
        for f in range(frames + 1):
            t = f / FPS
            amounts = clip["amounts"](t)
            reset_pose()
            for bone_name, axis, degrees, key in spec:
                apply_world_rotation(bone_name, axis, degrees * amounts[key])
            offset = clip["offset"](amounts)
            if offset.length > 1e-6:
                pb = arm.pose.bones["base"]
                m = pb.matrix.copy()
                m.translation = m.translation + offset
                pb.matrix = m
                bpy.context.view_layer.update()
            # Ground correction: soles and overall body stay at or above
            # the ground plane, lift only, never push down.
            pts = evaluated_points(body)
            sole_min = min(pts[i].z for i in FOOT_IDX)
            overall_min = min(p.z for p in pts)
            if clip_name == "Kneel":
                lift = max(0.0, -0.01 - sole_min, -0.03 - overall_min)
            else:
                lift = max(0.0, -0.01 - sole_min)
            if lift > 0.001:
                pb = arm.pose.bones["base"]
                m = pb.matrix.copy()
                m.translation = m.translation + Vector((0.0, 0.0, lift))
                pb.matrix = m
                bpy.context.view_layer.update()
                max_lift = max(max_lift, lift)
                lift_frames += 1
            for pb in arm.pose.bones:
                pb.keyframe_insert(data_path="location", frame=f)
                pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
        facts["new_clips"][clip_name] = {
            "duration_s": clip["duration"], "frames": [0, frames],
            "max_ground_lift_m": round(max_lift, 3),
            "frames_lifted": lift_frames,
        }
        print("CLIP", clip_name, facts["new_clips"][clip_name])

    for name in ["Idle", "Walk", "Attack", "Death"] + list(CLIPS.keys()):
        bpy.data.actions[name].use_fake_user = True

    reset_pose()
    set_action("Idle")
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    arm.data.pose_position = "POSE"
    _wp_pts = evaluated_points(wp)
    print("WEAKPOINT_BOUNDS",
          [round(min(q[i] for q in _wp_pts), 3) for i in range(3)],
          [round(max(q[i] for q in _wp_pts), 3) for i in range(3)])
    for obj in (arm, body, wp):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    if not ctx.config.skip_blend:
        bpy.ops.wm.save_as_mainfile(
            filepath=str(ctx.config.blend_dir / "giant_monster.blend"),
            compress=True)
    out_path = ctx.config.models_dir / "giant_monster.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        export_copyright=("Cethiel Dragon by Drummyfish/Cethiel, CC0 "
                          "(opengameart.org/content/cethiels-dragon-3d). "
                          "Recolored and scaled for Starboy. Original Roar, "
                          "Stagger, Kneel, TailSweep and Hurt clips and "
                          "fissure weak point authored for Starboy."),
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_vertex_color="NONE",
        export_cameras=False,
        export_lights=False,
        use_selection=True,
        export_extras=False,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_frame_step=1,
        export_force_sampling=True,
        export_animation_mode="ACTIONS",
        export_nla_strips=False,
        export_def_bones=False,
        export_leaf_bone=False,
        export_optimize_animation_size=True,
        export_anim_slide_to_zero=True,
        export_bake_animation=False,
        export_reset_pose_bones=False,
        export_current_frame=False,
        export_rest_position_armature=False,
        export_skins=True,
        export_morph=False,
    )
    print("EXPORTED", out_path, out_path.stat().st_size)
    print("CETHIEL_FACTS", json.dumps(facts, sort_keys=True))
    return facts
