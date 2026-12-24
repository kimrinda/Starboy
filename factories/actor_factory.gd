class_name ActorFactory
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")
const RigRuntime := preload("res://factories/actor_rig_runtime.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

const UPPER_CLIPS: Array = [
	"Aim", "Shoot", "Reload", "Equip", "Phone", "Chat", "Wave", "Point",
]
const UPPER_BONES: Array = [
	"Spine", "Chest", "Head", "Hair", "Scarf", "ScarfTip", "Backpack",
	"Ear.L", "Ear.R", "UpperArm.L", "Forearm.L", "Hand.L",
	"UpperArm.R", "Forearm.R", "Hand.R", "Bag", "CapBrim", "HairTail",
	"Jaw", "Neck",
]

static func build_player(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "StarboyVisual"
	parent.add_child(root)
	var glb := MF.try_load_glb(root, "res://assets/models/starboy.glb", 1.58)
	if glb != null:
		glb.rotation.y = MovementRules.MODEL_CHILD_YAW
	var parts := {"root": root, "glb": glb != null, "anim": _find_animation_player(glb),
		"model": glb, "model_child_yaw": MovementRules.MODEL_CHILD_YAW}
	# Weapon holder exists either way so every weapon stays playable.
	var holder := Node3D.new()
	holder.name = "WeaponHolder"
	holder.position = Vector3(0.34, 1.02, -0.25)
	root.add_child(holder)
	parts["weapon_holder"] = holder
	parts["facing_sign"] = -1.0
	if glb != null:
		var exclude := RID()
		if parent is CollisionObject3D:
			exclude = (parent as CollisionObject3D).get_rid()
		# One skinned mesh, canonical material groups. Hair, glasses,
		# scarf and backpack keep their colors as baked vertex color.
		Optimizer.merge_actor(root)
		setup_actor_visual(parts, {
			"secondary": [
				["Scarf", 1.0, 1.0], ["ScarfTip", 1.25, 1.2],
				["Backpack", 0.45, 0.55], ["Hair", 0.7, 0.8],
				["Ear.L", 0.55, 0.7], ["Ear.R", 0.55, 0.7],
				["Hand.L", 0.35, 0.4], ["Hand.R", 0.35, 0.4],
				["Spine", 0.16, 0.18], ["Chest", 0.20, 0.22],
				["Head", 0.10, 0.12],
			],
			"weapon_holder": holder,
			"weapon_bone": "Hand.R",
			"exclude_rid": exclude,
			"plant_scale": 1.0,
			"ankle_height": 0.08,
		})
		return parts

	# Procedural kid hero: spiky hair, cool glasses, teal jacket.
	var skin := Color(0.96, 0.76, 0.58)
	var jacket := Color(0.05, 0.55, 0.62)
	var pants := Color(0.16, 0.2, 0.42)
	var shoe := Color(0.95, 0.3, 0.25)
	var hair_color := Color(0.1, 0.1, 0.16)
	parts["torso"] = MF.capsule(root, 0.24, 0.72, Vector3(0, 0.95, 0), jacket)
	MF.box(root, Vector3(0.34, 0.16, 0.3), Vector3(0, 0.66, 0), pants)
	# Star emblem on the chest.
	var emblem := MF.cylinder(root, 0.11, 0.11, 0.04,
		Vector3(0, 1.05, -0.23), Color(1.0, 0.82, 0.2), 5, 0.8)
	emblem.rotation.x = PI * 0.5
	var head := MF.sphere(root, 0.24, Vector3(0, 1.52, 0), skin)
	parts["head"] = head
	# Spiky hair: a fan of cones leaning back.
	for i in 7:
		var t := float(i) / 6.0 - 0.5
		var spike := MF.cone(root, 0.1, 0.42,
			Vector3(t * 0.34, 1.78, 0.05 + absf(t) * 0.1), hair_color, 7)
		spike.rotation.z = -t * 0.9
		spike.rotation.x = 0.45
	var top_spike := MF.cone(root, 0.12, 0.5, Vector3(0, 1.86, 0.02), hair_color, 7)
	top_spike.rotation.x = 0.3
	# Glasses: two rings, a bridge and temples.
	for side in [-1.0, 1.0]:
		var lens := MF.torus(root, 0.085, 0.115,
			Vector3(side * 0.11, 1.54, -0.21), Color(0.08, 0.08, 0.1))
		lens.rotation.y = 0.0
		MF.box(root, Vector3(0.04, 0.03, 0.24),
			Vector3(side * 0.23, 1.56, -0.1), Color(0.08, 0.08, 0.1))
	MF.box(root, Vector3(0.08, 0.03, 0.03), Vector3(0, 1.56, -0.22),
		Color(0.08, 0.08, 0.1))
	# Arms and legs pivot at the shoulder and hip for the run cycle.
	for side_name in ["left", "right"]:
		var side := -1.0 if side_name == "left" else 1.0
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.3, 1.22, 0)
		root.add_child(arm)
		MF.capsule(arm, 0.09, 0.5, Vector3(0, -0.24, 0), jacket)
		MF.sphere(arm, 0.085, Vector3(0, -0.52, 0), skin)
		parts["arm_" + side_name] = arm
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.13, 0.62, 0)
		root.add_child(leg)
		MF.capsule(leg, 0.11, 0.52, Vector3(0, -0.28, 0), pants)
		MF.box(leg, Vector3(0.16, 0.1, 0.3), Vector3(0, -0.57, -0.05), shoe)
		parts["leg_" + side_name] = leg
	return parts

static func build_monster(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "GiantMonster"
	parent.add_child(root)
	var glb := MF.try_load_glb(root, "res://assets/models/giant_monster.glb", 20.0)
	if glb != null:
		_tame_monster_emission(glb)
		# Rest on the clip ground plane, not the bind pose AABB.
		# The AABB min sits 0.224 native units over the skinned
		# sole (sole min is -0.001 and every clip is ground
		# corrected to native y=0), so the generic AABB rest
		# offset buried the model 0.27 under the root at the
		# 1.20 game scale.
		glb.position.y = 0.0
	# No child flip: monster root, weak points and jaw all face +Z.
	var parts := {"root": root, "glb": glb != null, "anim": _find_animation_player(glb),
		"model": glb, "model_child_yaw": MovementRules.MONSTER_MODEL_CHILD_YAW}
	# Weak points exist even with a GLB body so the fight always works.
	parts["knee_left"] = _weak_point(root, Vector3(-2.6, 3.2, 4.2), 0.92)
	parts["knee_right"] = _weak_point(root, Vector3(2.6, 3.2, 4.2), 0.92)
	parts["core"] = _weak_point(root, Vector3(0, 7.2, 6.55), 0.88)
	parts["facing_sign"] = 1.0
	if glb != null:
		Optimizer.merge_actor(root)
		setup_actor_visual(parts, {
			"secondary": [
				["tail1", 0.5, 0.8], ["tail2", 0.7, 1.0],
				["tail3", 0.9, 1.2], ["wing_upper.L", 0.35, 0.5],
				["wing_upper.R", 0.35, 0.5], ["neck3", 0.10, 0.12],
			],
			"weak_point_bones": {
				"knee_left": "leg_front_lower.L", "knee_right": "leg_front_lower.R",
				"core": "neck1",
			},
			"plant_scale": 1.0,
			# Cethiel foot bone heads sit below the sole, not
			# above it. Measured on the shipped GLB at the 1.20
			# game scale: heads rest 0.60 to 0.93 units under
			# their foot sole verts, and the lowest head sits
			# about 0.85 under the lowest sole across Idle, Walk,
			# Hurt and Attack contact. A negative ankle height
			# raises the probe to the sole. The old positive drop
			# buried the probe about 1.5 under the road, where
			# its ray started below the surface and missed it.
			# There are no toe bones, so the toe probe, which
			# falls back to the foot head, uses the same rise.
			"ankle_height": -0.85,
			"toe_height": -0.85,
			# Offset limit is separate from probe scale. Plaza
			# surfaces sit up to 0.21 over the root and Roar
			# contact there needs about 0.49 of lift, past the
			# 0.42 human limit, while probe spacing stays human
			# scale because the bone heads already carry the
			# giant size. Scaling plant_scale instead would
			# spread the probes and deepen the toe probe.
			"plant_limit": 0.65,
			# Clips are ground corrected to native y=0 and the
			# root stays at y=0, so plant may only lift onto
			# raised surfaces. Aligning down chases the rising
			# stance head during Idle sway and Kneel, where the
			# sole stays planted, and sinks the model.
			"plant_lift_only": true,
		})
		return parts

	var hide := Color(0.32, 0.36, 0.34)
	var hide_dark := Color(0.22, 0.26, 0.25)
	var belly := Color(0.55, 0.56, 0.48)
	var bone := Color(0.88, 0.84, 0.72)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	parts["body"] = body
	# Torso: tapered rock-like trunk with a lighter belly plate.
	var torso := MF.cylinder(body, 3.4, 4.6, 11.0, Vector3(0, 16.5, 0), hide, 9)
	torso.scale = Vector3(1.15, 1.0, 0.82)
	MF.sphere(body, 3.6, Vector3(0, 14.8, 1.4), belly, 0.0,
		Vector3(0.95, 1.25, 0.62))
	MF.sphere(body, 4.3, Vector3(0, 21.5, 0), hide, 0.0,
		Vector3(1.25, 0.62, 0.85))
	# Chest plate that visually covers the core until it kneels.
	var plate := MF.box(body, Vector3(4.6, 5.2, 0.9), Vector3(0, 17.5, 3.15),
		hide_dark, 0.95)
	plate.rotation.x = 0.12
	parts["chest_plate"] = plate
	# Back spikes.
	for i in 6:
		var spike := MF.cone(body, 0.85 - float(i) * 0.07, 3.4 - float(i) * 0.25,
			Vector3(0, 23.5 - float(i) * 1.9, -2.6 - float(i) * 0.22), bone, 7)
		spike.rotation.x = -0.55
	# Head with jaw, horns and glowing eyes. Faces +Z, its walk direction.
	var head := Node3D.new()
	head.position = Vector3(0, 24.6, 1.2)
	body.add_child(head)
	parts["head"] = head
	MF.sphere(head, 2.5, Vector3.ZERO, hide, 0.0, Vector3(1.0, 0.9, 1.15))
	MF.box(head, Vector3(3.2, 1.1, 2.6), Vector3(0, -1.5, 1.4), hide_dark)
	for i in 5:
		var tooth := MF.cone(head, 0.22, 0.9,
			Vector3(-1.2 + float(i) * 0.6, -1.05, 2.55), bone, 6)
		tooth.rotation.x = PI
	for side in [-1.0, 1.0]:
		MF.sphere(head, 0.34, Vector3(side * 1.05, 0.55, 2.25),
			Color(1.0, 0.3, 0.15), 2.4)
		var horn := MF.cone(head, 0.55, 3.6,
			Vector3(side * 2.3, 1.5, -0.4), bone, 8)
		horn.rotation.z = -side * 0.75
		horn.rotation.x = -0.35
	# Long arms with claws, pivoting at the shoulder.
	for side_name in ["left", "right"]:
		var side := -1.0 if side_name == "left" else 1.0
		var arm := Node3D.new()
		arm.position = Vector3(side * 5.2, 21.0, 0)
		body.add_child(arm)
		MF.capsule(arm, 1.35, 8.5, Vector3(side * 0.8, -4.2, 0), hide)
		MF.sphere(arm, 1.7, Vector3(side * 1.5, -8.6, 0.3), hide_dark, 0.0,
			Vector3(1.0, 1.15, 1.0))
		for c in 3:
			var claw := MF.cone(arm, 0.34, 2.2,
				Vector3(side * 1.5 + (float(c) - 1.0) * 0.95, -10.6, 0.7), bone, 7)
			claw.rotation.x = PI - 0.35
		parts["arm_" + side_name] = arm
	# Legs pivot at the hip; knees carry the glowing weak points.
	for side_name in ["left", "right"]:
		var side := -1.0 if side_name == "left" else 1.0
		var leg := Node3D.new()
		leg.position = Vector3(side * 2.6, 11.5, 0)
		root.add_child(leg)
		MF.capsule(leg, 1.9, 6.5, Vector3(0, -2.8, 0), hide)
		MF.capsule(leg, 1.45, 5.5, Vector3(0, -7.6, -0.2), hide_dark)
		MF.box(leg, Vector3(3.0, 1.3, 4.6), Vector3(0, -10.9, 0.9), hide_dark)
		for c in 3:
			var toe := MF.cone(leg, 0.42, 1.7,
				Vector3((float(c) - 1.0) * 1.05, -11.1, 3.6), bone, 7)
			toe.rotation.x = PI * 0.5
		parts["leg_" + side_name] = leg
	# Attach weak points to the animated limbs so they track the walk cycle.
	var knee_left: Node3D = parts["knee_left"]
	knee_left.reparent(parts["leg_left"])
	knee_left.position = Vector3(0, -5.1, 1.4)
	var knee_right: Node3D = parts["knee_right"]
	knee_right.reparent(parts["leg_right"])
	knee_right.position = Vector3(0, -5.1, 1.4)
	var core: Node3D = parts["core"]
	core.reparent(body)
	# Tail dragging behind.
	var tail := MF.cylinder(root, 0.35, 1.7, 13.0, Vector3(0, 9.5, -8.5),
		hide, 8)
	tail.rotation.x = 1.15
	parts["tail"] = tail
	return parts

static func _tame_monster_emission(root: Node) -> void:
	# GLB weak point geometry gets the fissure crystal shader, so the
	# old sphere and torus silhouettes read as cracked glowing hide
	# instead of fried egg stickers. Eyes keep restrained emission.
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh == null:
				continue
			for surface in mesh_instance.mesh.get_surface_count():
				var mat := mesh_instance.get_surface_override_material(surface)
				if mat == null:
					mat = mesh_instance.mesh.surface_get_material(surface)
				if mat == null:
					continue
				if mat.resource_name in ["ChestCore", "WeakPoint"]:
					mesh_instance.set_surface_override_material(surface,
						RF.weak_point_material())
				elif mat is StandardMaterial3D \
						and mat.resource_name == "MonsterEye":
					var tuned := (mat as StandardMaterial3D).duplicate() \
						as StandardMaterial3D
					tuned.emission_energy_multiplier = 0.8
					tuned.roughness = 0.25
					mesh_instance.set_surface_override_material(surface, tuned)


## Organic weak point marker: recessed dark crater, emissive fissure
## crystal shards with Fresnel pulse, thin crack lines and a broken
## bone rim. No sphere, no torus. Gameplay radius lives in metadata
## and the BoneAttachment3D contract is unchanged.
static func _weak_point(parent: Node3D, pos: Vector3, radius: float) -> Node3D:
	var node := Node3D.new()
	node.name = "WeakPointFissure"
	node.position = pos
	parent.add_child(node)
	var crater_mat := RF.weak_point_crater_material()
	var crystal_mat := RF.weak_point_material()
	var crater := MeshInstance3D.new()
	crater.name = "RecessedCrater"
	var crater_mesh := CylinderMesh.new()
	crater_mesh.top_radius = radius * 0.46
	crater_mesh.bottom_radius = radius * 0.56
	crater_mesh.height = radius * 0.20
	crater_mesh.radial_segments = 18
	crater.mesh = crater_mesh
	crater.material_override = crater_mat
	crater.rotation.x = PI * 0.5
	crater.position.z = -radius * 0.04
	node.add_child(crater)
	# Central crystal plus a ring of smaller shards leaning outward.
	var shard_specs := [[0.0, 0.0, 1.0, 0.0]]
	for i in 7:
		var angle := TAU * float(i) / 7.0 + 0.22
		shard_specs.append([cos(angle) * 0.30, sin(angle) * 0.30,
			0.55 + 0.10 * float(i % 3), angle])
	for spec in shard_specs:
		var shard := MeshInstance3D.new()
		shard.name = "FissureCrystal"
		var cone := CylinderMesh.new()
		var scale_factor := float(spec[2])
		cone.top_radius = 0.0
		cone.bottom_radius = radius * 0.13 * scale_factor
		cone.height = radius * 0.78 * scale_factor
		cone.radial_segments = 6
		shard.mesh = cone
		shard.material_override = crystal_mat
		shard.position = Vector3(float(spec[0]) * radius,
			float(spec[1]) * radius, radius * 0.10)
		shard.rotation = Vector3(PI * 0.5 - float(spec[1]) * 0.55,
			float(spec[0]) * 0.55, 0.0)
		node.add_child(shard)
	# Thin emissive crack lines radiating through the crater.
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(1.0, 0.42, 0.08)
	crack_mat.emission_enabled = true
	crack_mat.emission = Color(1.0, 0.36, 0.05)
	crack_mat.emission_energy_multiplier = 1.05
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Vertical zigzag fissure, never a radial plus sign. Segments
	# alternate lean and offset like a split in hide over crystal.
	for i in 7:
		var crack := MeshInstance3D.new()
		crack.name = "FissureCrack"
		var box := BoxMesh.new()
		box.size = Vector3(radius * 0.04, radius * 0.26, radius * 0.04)
		crack.mesh = box
		crack.material_override = crack_mat
		var side_sign := 1.0 if i % 2 == 0 else -1.0
		crack.position = Vector3(side_sign * radius * 0.10,
			(-0.78 + float(i) * 0.26) * radius, radius * 0.075)
		crack.rotation.z = side_sign * 0.42
		node.add_child(crack)
	# Broken dark rim shards, like torn hide and bone around the wound.
	for i in 9:
		var angle := TAU * float(i) / 9.0 + 0.12
		var rim := MeshInstance3D.new()
		rim.name = "BrokenRim"
		var rim_cone := CylinderMesh.new()
		rim_cone.top_radius = 0.0
		rim_cone.bottom_radius = radius * 0.10
		rim_cone.height = radius * 0.42
		rim_cone.radial_segments = 5
		rim.mesh = rim_cone
		rim.material_override = crater_mat
		rim.position = Vector3(cos(angle) * radius * 0.52,
			sin(angle) * radius * 0.52, radius * 0.02)
		rim.rotation = Vector3(PI * 0.5 - sin(angle) * 0.7,
			cos(angle) * 0.7, 0.0)
		node.add_child(rim)
	node.set_meta("radius", radius)
	# Crater, crystal shards, cracks and rim collapse to about three
	# surfaces. The marker node, radius metadata and bone sync stay.
	Optimizer.merge_static_root(node,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	return node


static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node == null:
		return null
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

const LOOPING_CLIPS: Array = [
	"Idle", "Run", "Walk", "Kneel", "Aim", "StrafeLeft", "StrafeRight",
	"Backpedal", "Panic", "Stagger", "Phone", "Chat", "Wave", "Point",
	"Climb",
]


## Builds the AnimationTree upper and lower blend, BoneAttachment3D
## anchors and the secondary motion runtime for a GLB actor. Parts gain
## skeleton, anim_tree, weapon_attachment and rig_runtime entries.
## Actors without a GLB keep the procedural fallback untouched.
static func setup_actor_visual(parts: Dictionary, options: Dictionary) -> Dictionary:
	var model: Node3D = parts.get("model", null)
	var anim: AnimationPlayer = parts.get("anim", null)
	if model == null or anim == null:
		return parts
	var skeleton := _find_skeleton(model)
	parts["skeleton"] = skeleton
	if skeleton == null:
		return parts
	parts["lower_clip"] = ""
	parts["upper_clip"] = ""
	parts["lower_active_b"] = false
	parts["lower_blend"] = 0.0
	parts["lower_blend_target"] = 0.0
	parts["lower_blend_duration"] = 0.18
	parts["upper_active_b"] = false
	parts["upper_blend"] = 0.0
	parts["upper_blend_target"] = 0.0
	parts["upper_blend_duration"] = 0.10
	parts["blend_target"] = 0.0
	parts["upper_until_msec"] = 0
	parts["weapon_hand_weight"] = 0.62
	parts["grounded"] = true
	var tree := _build_animation_tree(model, anim, skeleton)
	parts["anim_tree"] = tree
	if tree != null and bool(options.get("manual_animation", false)):
		# NPCs advance on a distance cadence in the rig runtime with
		# accumulated delta, so far crowds cost a quarter of the
		# skeleton work without slowing their motion.
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		parts["manual_animation"] = true
	var runtime_options := options.duplicate()
	runtime_options["skeleton"] = skeleton
	runtime_options["model"] = model
	var weapon_bone := String(options.get("weapon_bone", ""))
	if weapon_bone != "" and options.get("weapon_holder", null) != null:
		var attachment := _bone_attachment(skeleton, weapon_bone,
			"WeaponHandAttachment")
		parts["weapon_attachment"] = attachment
		runtime_options["weapon_attachment"] = attachment
	var weak_points: Array = []
	var weak_bones: Dictionary = options.get("weak_point_bones", {})
	for key in weak_bones:
		var node: Node3D = parts.get(key, null)
		if node == null:
			continue
		var attachment := _bone_attachment(skeleton,
			String(weak_bones[key]), "WeakPointAttachment_" + String(key))
		if attachment != null:
			weak_points.append({"node": node, "attachment": attachment,
				"offset": Vector3.ZERO})
	if not weak_points.is_empty():
		runtime_options["weak_points"] = weak_points
		parts["weak_point_attachments"] = weak_points
	var runtime := RigRuntime.new()
	runtime.name = "ActorRigRuntime"
	var root: Node3D = parts.get("root", model)
	root.add_child(runtime)
	runtime.setup(parts, runtime_options)
	parts["rig_runtime"] = runtime
	if tree != null:
		play_clip(parts, "Idle", 1.0)
	return parts


static func _bone_attachment(skeleton: Skeleton3D, bone_name: String,
		attachment_name: String) -> BoneAttachment3D:
	var resolved := bone_name
	if skeleton.find_bone(resolved) < 0:
		# Older GLBs without hand bones still anchor to the forearm.
		for fallback in ["Hand.R", "Forearm.R", "Chest"]:
			if skeleton.find_bone(fallback) >= 0:
				resolved = fallback
				break
	if skeleton.find_bone(resolved) < 0:
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = attachment_name
	attachment.bone_name = resolved
	skeleton.add_child(attachment)
	return attachment


static func _build_animation_tree(model: Node3D, anim: AnimationPlayer,
		skeleton: Skeleton3D) -> AnimationTree:
	if anim.get_animation_list().is_empty():
		return null
	# Track path prefix, for example StarboyRig/Skeleton3D, taken from a
	# real animation track so filter paths match the imported rig.
	var prefix := ""
	for clip_name in anim.get_animation_list():
		var animation := anim.get_animation(clip_name)
		if animation != null and animation.get_track_count() > 0:
			var path := String(animation.track_get_path(0))
			if ":" in path:
				prefix = path.split(":")[0]
				break
	if prefix == "":
		return null
	var blend := AnimationNodeBlendTree.new()
	var idle_clip := "Idle" if anim.has_animation("Idle") else String(anim.get_animation_list()[0])
	# A and B slots for both layers. Switching clips crossfades the
	# hidden slot in instead of snapping the skeleton to a new pose,
	# which was a major source of the stiff blocky motion read.
	var lower_a := AnimationNodeAnimation.new()
	lower_a.animation = idle_clip
	var lower_b := AnimationNodeAnimation.new()
	lower_b.animation = idle_clip
	var upper_a := AnimationNodeAnimation.new()
	upper_a.animation = idle_clip
	var upper_b := AnimationNodeAnimation.new()
	upper_b.animation = idle_clip
	var lower_scale_a := AnimationNodeTimeScale.new()
	var lower_scale_b := AnimationNodeTimeScale.new()
	var upper_scale_a := AnimationNodeTimeScale.new()
	var upper_scale_b := AnimationNodeTimeScale.new()
	# Blend2 processes both A and B slots every frame, so a hidden
	# slot keeps advancing while another clip plays. Without a seek
	# on switch, a one shot attack assigned to that slot starts at
	# whatever time the slot had reached, which made swipe impact
	# timing random and could start the clip near its rest pose.
	# TimeSeek restarts the assigned clip at frame zero on switch.
	var lower_seek_a := AnimationNodeTimeSeek.new()
	var lower_seek_b := AnimationNodeTimeSeek.new()
	var upper_seek_a := AnimationNodeTimeSeek.new()
	var upper_seek_b := AnimationNodeTimeSeek.new()
	for seek_node in [lower_seek_a, lower_seek_b, upper_seek_a,
			upper_seek_b]:
		seek_node.explicit_elapse = false
	var lower_mix := AnimationNodeBlend2.new()
	var upper_mix := AnimationNodeBlend2.new()
	var mix := AnimationNodeBlend2.new()
	mix.filter_enabled = true
	for bone_name in UPPER_BONES:
		if skeleton.find_bone(bone_name) >= 0:
			mix.set_filter_path(NodePath(prefix + ":" + bone_name), true)
	blend.add_node("LowerA", lower_a, Vector2(-460, -150))
	blend.add_node("LowerB", lower_b, Vector2(-460, -40))
	blend.add_node("UpperA", upper_a, Vector2(-460, 90))
	blend.add_node("UpperB", upper_b, Vector2(-460, 200))
	blend.add_node("LowerScaleA", lower_scale_a, Vector2(-300, -150))
	blend.add_node("LowerScaleB", lower_scale_b, Vector2(-300, -40))
	blend.add_node("UpperScaleA", upper_scale_a, Vector2(-300, 90))
	blend.add_node("UpperScaleB", upper_scale_b, Vector2(-300, 200))
	blend.add_node("LowerSeekA", lower_seek_a, Vector2(-200, -150))
	blend.add_node("LowerSeekB", lower_seek_b, Vector2(-200, -40))
	blend.add_node("UpperSeekA", upper_seek_a, Vector2(-200, 90))
	blend.add_node("UpperSeekB", upper_seek_b, Vector2(-200, 200))
	blend.add_node("LowerMix", lower_mix, Vector2(-110, -95))
	blend.add_node("UpperMix", upper_mix, Vector2(-110, 145))
	blend.add_node("Mix", mix, Vector2(90, 25))
	blend.connect_node("LowerSeekA", 0, "LowerA")
	blend.connect_node("LowerSeekB", 0, "LowerB")
	blend.connect_node("UpperSeekA", 0, "UpperA")
	blend.connect_node("UpperSeekB", 0, "UpperB")
	blend.connect_node("LowerScaleA", 0, "LowerSeekA")
	blend.connect_node("LowerScaleB", 0, "LowerSeekB")
	blend.connect_node("UpperScaleA", 0, "UpperSeekA")
	blend.connect_node("UpperScaleB", 0, "UpperSeekB")
	blend.connect_node("LowerMix", 0, "LowerScaleA")
	blend.connect_node("LowerMix", 1, "LowerScaleB")
	blend.connect_node("UpperMix", 0, "UpperScaleA")
	blend.connect_node("UpperMix", 1, "UpperScaleB")
	blend.connect_node("Mix", 0, "LowerMix")
	blend.connect_node("Mix", 1, "UpperMix")
	blend.connect_node("output", 0, "Mix")
	var tree := AnimationTree.new()
	tree.name = "ActorAnimTree"
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = tree.get_path_to(anim)
	tree.tree_root = blend
	tree.process_priority = -20
	tree.active = true
	tree.set("parameters/Mix/blend_amount", 0.0)
	tree.set("parameters/LowerMix/blend_amount", 0.0)
	tree.set("parameters/UpperMix/blend_amount", 0.0)
	tree.set("parameters/LowerScaleA/scale", 1.0)
	tree.set("parameters/LowerScaleB/scale", 1.0)
	tree.set("parameters/UpperScaleA/scale", 1.0)
	tree.set("parameters/UpperScaleB/scale", 1.0)
	return tree


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


static func clip_length(parts: Dictionary, clip: String) -> float:
	var anim: AnimationPlayer = parts.get("anim", null)
	if anim == null or not anim.has_animation(clip):
		return 0.0
	return anim.get_animation(clip).length


## Plays a clip when the model has it. Missing clips fall back through a
## sensible chain, for example StrafeLeft to Walk to Run to Idle, so a
## model that only ships some clips still animates gracefully. Upper
## body clips such as Shoot, Reload and Equip overlay the current
## locomotion clip through the AnimationTree filter instead of
## replacing the legs.
static func play_clip(parts: Dictionary, clip: String, speed: float = 1.0) -> bool:
	if clip in UPPER_CLIPS:
		return play_upper(parts, clip, speed)
	var anim: AnimationPlayer = parts.get("anim", null)
	if anim == null:
		return false
	var chosen := _choose_clip(anim, clip)
	if chosen == "":
		return false
	_prepare_loop(anim, chosen)
	# Missing Idle must never freeze the previous attack clip. The
	# fallback chain lands on a slow Walk, and the controller adds a
	# breathing offset while this flag is set.
	parts["idle_fallback"] = clip == "Idle" and chosen != "Idle"
	if bool(parts["idle_fallback"]):
		speed = minf(speed, 0.12)
	var tree: AnimationTree = parts.get("anim_tree", null)
	if tree == null:
		parts["lower_clip"] = chosen
		if anim.current_animation != chosen:
			anim.play(chosen, 0.18, speed)
		else:
			anim.speed_scale = speed
		return true
	var blend: AnimationNodeBlendTree = tree.tree_root
	tree.set("parameters/LowerScaleA/scale", speed)
	tree.set("parameters/LowerScaleB/scale", speed)
	if String(parts.get("lower_clip", "")) != chosen:
		var use_b := not bool(parts.get("lower_active_b", false))
		var node_name := "LowerB" if use_b else "LowerA"
		var lower_node := blend.get_node(node_name) as AnimationNodeAnimation
		lower_node.animation = chosen
		tree.set("parameters/LowerSeek" + ("B" if use_b else "A")
			+ "/seek_request", 0.0)
		parts["lower_active_b"] = use_b
		parts["lower_blend_target"] = 1.0 if use_b else 0.0
		parts["lower_blend_duration"] = clip_blend_duration(
			String(parts.get("lower_clip", "")), chosen)
	parts["lower_clip"] = chosen
	if String(parts.get("upper_clip", "")) == "":
		parts["blend_target"] = 0.0
	return true


## Overlay an upper body clip on the current locomotion. Reload, Equip,
## Aim and Shoot keep the legs running, strafing or backpedalling.
## The overlay expires after the clip length unless refreshed, which
## suits Aim and Shoot being requested every frame while firing.
static func play_upper(parts: Dictionary, clip: String,
		speed: float = 1.0, hold_seconds: float = -1.0) -> bool:
	var anim: AnimationPlayer = parts.get("anim", null)
	if anim == null:
		return false
	var chosen := _choose_clip(anim, clip)
	if chosen == "":
		return false
	_prepare_loop(anim, chosen)
	var tree: AnimationTree = parts.get("anim_tree", null)
	if tree == null:
		if anim.current_animation != chosen:
			anim.play(chosen, 0.14, speed)
		else:
			anim.speed_scale = speed
		return true
	if String(parts.get("lower_clip", "")) == "":
		play_clip(parts, "Idle", 1.0)
	var blend: AnimationNodeBlendTree = tree.tree_root
	tree.set("parameters/UpperScaleA/scale", speed)
	tree.set("parameters/UpperScaleB/scale", speed)
	if String(parts.get("upper_clip", "")) != chosen:
		var use_b := not bool(parts.get("upper_active_b", false))
		var node_name := "UpperB" if use_b else "UpperA"
		var upper_node := blend.get_node(node_name) as AnimationNodeAnimation
		upper_node.animation = chosen
		tree.set("parameters/UpperSeek" + ("B" if use_b else "A")
			+ "/seek_request", 0.0)
		parts["upper_active_b"] = use_b
		parts["upper_blend_target"] = 1.0 if use_b else 0.0
		parts["upper_blend_duration"] = 0.10
	parts["upper_clip"] = chosen
	parts["blend_target"] = 1.0
	parts["weapon_hand_weight"] = 1.0
	var hold := hold_seconds
	if hold < 0.0:
		hold = clip_length(parts, chosen) / maxf(speed, 0.05)
		if chosen in ["Aim", "Shoot"]:
			hold = minf(hold, 0.42)
	parts["upper_until_msec"] = Time.get_ticks_msec() 		+ int(hold * 1000.0) + 60
	return true


static func clip_blend_duration(from_clip: String, to_clip: String) -> float:
	if to_clip in ["Hurt", "Stagger"]:
		return 0.09
	if to_clip in ["Attack", "Throw", "Bite", "Climb", "Enrage",
			"Attack_Swipe_L", "Attack_Swipe_R", "Attack_Stomp",
			"Attack_Bite", "Attack_TailSweep", "Roar"]:
		return 0.14
	if to_clip == "Idle" or from_clip == "Idle":
		return 0.24
	if to_clip in ["Walk", "Run", "StrafeLeft", "StrafeRight", "Backpedal", "Panic"]:
		return 0.18
	if to_clip in ["Death", "Fall", "Kneel"]:
		return 0.28
	return 0.16


static func clear_upper(parts: Dictionary) -> void:
	parts["upper_clip"] = ""
	parts["blend_target"] = 0.0
	parts["upper_until_msec"] = 0
	parts["weapon_hand_weight"] = 0.62


static func _choose_clip(anim: AnimationPlayer, clip: String) -> String:
	for candidate in _clip_fallbacks(clip):
		if anim.has_animation(candidate):
			return candidate
	return ""


static func _prepare_loop(anim: AnimationPlayer, chosen: String) -> void:
	var animation := anim.get_animation(chosen)
	if animation != null and chosen in LOOPING_CLIPS:
		animation.loop_mode = Animation.LOOP_LINEAR


static func has_clip(parts: Dictionary, clip: String) -> bool:
	var anim: AnimationPlayer = parts.get("anim", null)
	return anim != null and anim.has_animation(clip)


## True when the model ships the clip itself or any accepted alias,
## for example Swipe_L for Attack_Swipe_L. Tests use this to tell a
## real new clip from a fallback that merely animates.
static func has_clip_or_alias(parts: Dictionary, clip: String) -> bool:
	var anim: AnimationPlayer = parts.get("anim", null)
	if anim == null:
		return false
	for candidate in _clip_fallbacks(clip):
		if String(candidate) in ["Idle", "Walk", "Run", "Attack"] \
				and String(candidate) != clip:
			continue
		if anim.has_animation(String(candidate)):
			return true
	return false


static func _clip_fallbacks(clip: String) -> Array:
	match clip:
		"StrafeLeft", "StrafeRight", "Backpedal":
			return [clip, "Walk", "Run", "Idle"]
		"Walk":
			return ["Walk", "Run", "Idle"]
		"Run":
			return ["Run", "Walk", "Idle"]
		"Panic":
			return ["Panic", "Run", "Walk", "Idle"]
		"Shoot":
			return ["Shoot", "Aim", "Idle"]
		"Aim":
			return ["Aim", "Idle"]
		"Hurt":
			return ["Hurt", "Stagger", "Idle"]
		"Stagger":
			return ["Stagger", "Hurt", "Idle", "Walk"]
		"Kneel":
			return ["Kneel", "Stagger", "Idle"]
		"Attack":
			return ["Attack", "Walk", "Idle"]
		"Death":
			return ["Death", "Fall", "Hurt", "Idle"]
		"Fall":
			return ["Fall", "Hurt", "Idle"]
		"Jump":
			return ["Jump", "Idle"]
		"Dash":
			return ["Dash", "Run", "Idle"]
		"Reload", "Equip":
			return [clip, "Aim", "Shoot", "Idle"]
		"Landing":
			return ["Landing", "Jump", "Idle"]
		"TurnLeft", "TurnRight":
			return [clip, "Walk", "Idle"]
		"Phone", "Chat", "Wave", "Point":
			return [clip, "Idle"]
		"Attack_Swipe_L", "Attack_Swipe_R", "Attack_Stomp", "Attack_Bite":
			return [clip, "Attack", "Idle"]
		"Attack_TailSweep":
			return ["TailSweep", "Attack", "Idle"]
		"TailSweep", "Roar":
			return [clip, "Attack", "Idle"]
		"Enrage", "Climb":
			return [clip, "Roar", "Attack", "Idle"]
		"Throw":
			return ["Throw", "Attack", "Walk", "Idle"]
		"Idle":
			# Never leave a one shot attack looping because Idle is
			# absent. Slow Walk plus the controller breathing offset
			# reads as a heavy idle until the real clip ships.
			return ["Idle", "Walk", "Run"]
	return [clip, "Idle", "Walk"]
