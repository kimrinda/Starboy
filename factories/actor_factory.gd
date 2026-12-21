class_name ActorFactory
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")

static func build_player(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "StarboyVisual"
	parent.add_child(root)
	var glb := MF.try_load_glb(root, "res://assets/models/starboy.glb", 1.4)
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
	if glb != null:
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
	var glb := MF.try_load_glb(root, "res://assets/models/giant_monster.glb", 27.0)
	if glb != null:
		_tame_monster_emission(glb)
	# No child flip: monster root, weak points and jaw all face +Z.
	var parts := {"root": root, "glb": glb != null, "anim": _find_animation_player(glb),
		"model": glb, "model_child_yaw": MovementRules.MONSTER_MODEL_CHILD_YAW}
	# Weak points exist even with a GLB body so the fight always works.
	parts["knee_left"] = _weak_point(root, Vector3(-3.3, 6.9, 2.0), 1.7)
	parts["knee_right"] = _weak_point(root, Vector3(3.3, 6.9, 2.0), 1.7)
	parts["core"] = _weak_point(root, Vector3(0, 18.1, 4.7), 2.1)
	if glb != null:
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
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			for surface in mesh_instance.mesh.get_surface_count():
				var mat := mesh_instance.get_surface_override_material(surface)
				if mat == null:
					mat = mesh_instance.mesh.surface_get_material(surface)
				if mat is StandardMaterial3D and mat.resource_name in [
						"ChestCore", "WeakPoint", "MonsterEye"]:
					var tuned := (mat as StandardMaterial3D).duplicate() \
						as StandardMaterial3D
					tuned.emission_energy_multiplier = 0.65
					mesh_instance.set_surface_override_material(surface, tuned)

static func _weak_point(parent: Node3D, pos: Vector3, radius: float) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	MF.sphere(node, radius * 0.38, Vector3.ZERO,
		Color(0.92, 0.42, 0.08), 0.55)
	var ring := MF.torus(node, radius * 0.52, radius * 0.62, Vector3.ZERO,
		Color(0.95, 0.66, 0.18), 0.45)
	ring.rotation.x = PI * 0.5
	node.set_meta("radius", radius)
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
	"Backpedal", "Panic", "Stagger",
]

## Plays a clip when the model has it. Missing clips fall back through a
## sensible chain, for example StrafeLeft to Walk to Run to Idle, so a
## model that only ships some clips still animates gracefully.

static func play_clip(parts: Dictionary, clip: String, speed: float = 1.0) -> bool:
	var anim: AnimationPlayer = parts.get("anim", null)
	if anim == null:
		return false
	var chosen := ""
	for candidate in _clip_fallbacks(clip):
		if anim.has_animation(candidate):
			chosen = candidate
			break
	if chosen == "":
		return false
	var animation := anim.get_animation(chosen)
	if animation != null and chosen in LOOPING_CLIPS:
		animation.loop_mode = Animation.LOOP_LINEAR
	if anim.current_animation != chosen:
		anim.play(chosen, 0.18, speed)
	else:
		anim.speed_scale = speed
	return true

static func has_clip(parts: Dictionary, clip: String) -> bool:
	var anim: AnimationPlayer = parts.get("anim", null)
	return anim != null and anim.has_animation(clip)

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
			return ["Stagger", "Hurt", "Walk", "Idle"]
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
	return [clip, "Idle"]
