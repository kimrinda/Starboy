class_name Actors
extends RefCounted

const MF := preload("res://scripts/mesh_factory.gd")
const Rules := preload("res://scripts/game_rules.gd")
## Orientation contract: gameplay roots face -Z at yaw zero. Blender GLB
## characters face +Z after glTF export (lens at +Z, backpack at -Z), so
## every character and weapon GLB child is yawed PI. The monster root is
## +Z by design and its child yaw stays zero. See game_rules.gd.
## Procedural character, monster, car and NPC builders.
## Starboy and the monster first try their GLB files and fall back to shaped
## procedural meshes when the models are not present yet. Animation hooks
## (limbs, knees, core) are returned in a dictionary for main.gd to drive.


static func build_player(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "StarboyVisual"
	parent.add_child(root)
	var glb := MF.try_load_glb(root, "res://assets/models/starboy.glb", 1.4)
	if glb != null:
		glb.rotation.y = Rules.MODEL_CHILD_YAW
	var parts := {"root": root, "glb": glb != null, "anim": _find_animation_player(glb),
		"model": glb, "model_child_yaw": Rules.MODEL_CHILD_YAW}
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


static func build_weapon_visual(holder: Node3D, weapon_id: String) -> void:
	for child in holder.get_children():
		child.queue_free()
	var glb_holder := Node3D.new()
	# Weapon GLBs point their muzzle at +Z; the holder faces -Z.
	glb_holder.rotation.y = Rules.WEAPON_CHILD_YAW
	holder.add_child(glb_holder)
	# Prefer a per-weapon GLB, then one shared weapons GLB, and only shape
	# the selected weapon from primitives when neither file exists.
	var glb_paths := {
		"bazooka": "res://assets/models/weapons/bazooka.glb",
		"laser": "res://assets/models/weapons/laser.glb",
		"rocket": "res://assets/models/weapons/rocket_launcher.glb",
		"sniper": "res://assets/models/weapons/sniper.glb",
		"shotgun": "res://assets/models/weapons/shotgun.glb",
		"bow": "res://assets/models/weapons/bow.glb",
		"sword": "res://assets/models/weapons/sword.glb",
	}
	var glb_path := String(glb_paths.get(weapon_id, ""))
	if glb_path != "" and MF.try_load_glb_sized(glb_holder, glb_path, 0.85) != null:
		return
	if MF.try_load_glb_sized(glb_holder, "res://assets/models/weapons.glb", 0.85) != null:
		return
	glb_holder.queue_free()
	var dark := Color(0.16, 0.17, 0.2)
	var steel := Color(0.62, 0.66, 0.72)
	match weapon_id:
		"bazooka":
			var tube := MF.cylinder(holder, 0.11, 0.13, 1.05,
				Vector3(0, 0.05, -0.3), Color(0.3, 0.42, 0.28), 12)
			tube.rotation.x = PI * 0.5
			var bell := MF.cylinder(holder, 0.17, 0.12, 0.22,
				Vector3(0, 0.05, 0.28), dark, 12)
			bell.rotation.x = PI * 0.5
			MF.box(holder, Vector3(0.07, 0.16, 0.07), Vector3(0, -0.14, -0.15), dark)
			MF.box(holder, Vector3(0.05, 0.12, 0.16), Vector3(0, 0.2, -0.35), dark)
		"laser":
			MF.box(holder, Vector3(0.11, 0.16, 0.55), Vector3(0, 0, -0.18), steel)
			MF.box(holder, Vector3(0.08, 0.2, 0.1), Vector3(0, -0.16, 0.02), dark)
			MF.sphere(holder, 0.07, Vector3(0, 0.03, -0.48),
				Color(0.3, 0.95, 1.0), 2.2)
			MF.box(holder, Vector3(0.05, 0.05, 0.4), Vector3(0, 0.12, -0.15),
				Color(0.3, 0.95, 1.0), 0.5, 1.4)
		"rocket":
			var tube := MF.cylinder(holder, 0.1, 0.1, 0.95,
				Vector3(0, 0.04, -0.25), Color(0.55, 0.3, 0.22), 12)
			tube.rotation.x = PI * 0.5
			MF.box(holder, Vector3(0.16, 0.2, 0.3), Vector3(0, -0.05, 0.12), dark)
			MF.cone(holder, 0.09, 0.25, Vector3(0, 0.04, -0.8),
				Color(1.0, 0.4, 0.25), 10).rotation.x = -PI * 0.5
		"sniper":
			MF.box(holder, Vector3(0.09, 0.14, 0.8), Vector3(0, 0, -0.25), dark)
			var barrel := MF.cylinder(holder, 0.035, 0.035, 0.7,
				Vector3(0, 0.03, -0.85), steel, 8)
			barrel.rotation.x = PI * 0.5
			var scope := MF.cylinder(holder, 0.05, 0.05, 0.26,
				Vector3(0, 0.15, -0.3), dark, 10)
			scope.rotation.x = PI * 0.5
			MF.box(holder, Vector3(0.08, 0.22, 0.1), Vector3(0, -0.16, -0.05), dark)
		"shotgun":
			var barrel := MF.cylinder(holder, 0.055, 0.055, 0.75,
				Vector3(0, 0.04, -0.4), steel, 10)
			barrel.rotation.x = PI * 0.5
			MF.box(holder, Vector3(0.1, 0.13, 0.45), Vector3(0, -0.02, 0.05),
				Color(0.45, 0.28, 0.16))
			MF.box(holder, Vector3(0.09, 0.1, 0.22), Vector3(0, -0.06, -0.45),
				Color(0.45, 0.28, 0.16))
		"bow":
			var arc := MF.torus(holder, 0.42, 0.47, Vector3(0, 0.05, -0.25),
				Color(0.5, 0.32, 0.18))
			arc.rotation.y = PI * 0.5
			arc.scale = Vector3(1.0, 1.0, 0.55)
			var arrow := MF.cylinder(holder, 0.018, 0.018, 0.7,
				Vector3(0, 0.05, -0.3), steel, 6)
			arrow.rotation.x = PI * 0.5
			MF.cone(holder, 0.05, 0.14, Vector3(0, 0.05, -0.68),
				Color(0.6, 1.0, 0.55), 8).rotation.x = -PI * 0.5
		"sword":
			MF.box(holder, Vector3(0.035, 0.11, 0.85), Vector3(0, 0.02, -0.55),
				steel, 0.3)
			MF.box(holder, Vector3(0.2, 0.05, 0.06), Vector3(0, 0, -0.1),
				Color(0.85, 0.65, 0.25), 0.4)
			var grip := MF.cylinder(holder, 0.035, 0.035, 0.22,
				Vector3(0, 0, 0.03), Color(0.3, 0.18, 0.1), 8)
			grip.rotation.x = PI * 0.5
			MF.sphere(holder, 0.055, Vector3(0, 0, 0.16),
				Color(1.0, 0.82, 0.2), 0.9)


static func build_monster(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "GiantMonster"
	parent.add_child(root)
	var glb := MF.try_load_glb(root, "res://assets/models/giant_monster.glb", 27.0)
	if glb != null:
		_tame_monster_emission(glb)
	# No child flip: monster root, weak points and jaw all face +Z.
	var parts := {"root": root, "glb": glb != null, "anim": _find_animation_player(glb),
		"model": glb, "model_child_yaw": Rules.MONSTER_MODEL_CHILD_YAW}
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


static func build_car(parent: Node3D, color: Color) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var body := MF.box(root, Vector3(1.9, 0.62, 4.4), Vector3(0, 0.62, 0),
		color, 0.35)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.box_mat(root, Vector3(1.7, 0.58, 2.2), Vector3(0, 1.18, -0.15),
		MF.glass_material(Color(0.22, 0.36, 0.52)))
	MF.box(root, Vector3(1.94, 0.2, 0.5), Vector3(0, 0.45, 2.15),
		color.darkened(0.2), 0.5)
	for side in [-1.0, 1.0]:
		MF.box(root, Vector3(0.42, 0.18, 0.08),
			Vector3(side * 0.62, 0.72, 2.22), Color(1.0, 0.95, 0.7), 0.4, 1.6)
		MF.box(root, Vector3(0.42, 0.16, 0.08),
			Vector3(side * 0.62, 0.72, -2.22), Color(1.0, 0.2, 0.15), 0.4, 1.4)
	var wheels: Array = []
	for wx in [-0.85, 0.85]:
		for wz in [-1.45, 1.45]:
			var wheel := MF.cylinder(root, 0.37, 0.37, 0.28,
				Vector3(wx, 0.37, wz), Color(0.08, 0.08, 0.09), 14)
			wheel.rotation.z = PI * 0.5
			wheels.append(wheel)
	# Alarm beacon, flashed by main when the monster roars nearby.
	var alarm := MF.sphere(root, 0.13, Vector3(0, 1.62, -0.15),
		Color(1.0, 0.55, 0.15), 2.4)
	alarm.visible = false
	return {"root": root, "wheels": wheels, "body": body, "alarm": alarm}


const NPC_GLB_PATHS: Array = [
	"res://assets/models/npc_a.glb",
	"res://assets/models/npc_b.glb",
	"res://assets/models/npc_c.glb",
	"res://assets/models/npc.glb",
]


## Builds one pedestrian. Authored variants npc_a, npc_b and npc_c are
## tried in a per person order when the files exist; otherwise a varied
## procedural person is shaped, with its own colors, hair, bag or phone.
static func build_npc(parent: Node3D, rng: RandomNumberGenerator,
		variant_index: int = 0) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	for offset in NPC_GLB_PATHS.size():
		var path: String = NPC_GLB_PATHS[(variant_index + offset) % NPC_GLB_PATHS.size()]
		if not ResourceLoader.exists(path):
			continue
		var glb := MF.try_load_glb(root, path, rng.randf_range(1.58, 1.78))
		if glb != null:
			glb.rotation.y = Rules.MODEL_CHILD_YAW
			return {"root": root, "arms": [], "legs": [], "glb": true,
				"anim": _find_animation_player(glb), "variant": variant_index,
				"model": glb, "model_child_yaw": Rules.MODEL_CHILD_YAW}
	var palette: Array = [
		Color(0.85, 0.4, 0.35), Color(0.35, 0.55, 0.9), Color(0.95, 0.8, 0.3),
		Color(0.45, 0.8, 0.5), Color(0.8, 0.55, 0.9), Color(0.95, 0.95, 0.95),
		Color(0.2, 0.7, 0.75), Color(0.9, 0.55, 0.25), Color(0.4, 0.4, 0.75),
	]
	var pants_palette: Array = [
		Color(0.25, 0.27, 0.34), Color(0.45, 0.35, 0.25), Color(0.2, 0.3, 0.5),
		Color(0.55, 0.55, 0.58), Color(0.35, 0.2, 0.3),
	]
	var shirt: Color = palette[rng.randi() % palette.size()]
	var pants: Color = pants_palette[rng.randi() % pants_palette.size()]
	var skin_tones: Array = [
		Color(0.96, 0.76, 0.58), Color(0.8, 0.58, 0.4), Color(0.58, 0.4, 0.28),
		Color(0.42, 0.29, 0.2),
	]
	var skin: Color = skin_tones[rng.randi() % skin_tones.size()]
	var hair_colors: Array = [
		Color(0.12, 0.1, 0.09), Color(0.35, 0.22, 0.12), Color(0.75, 0.6, 0.35),
		Color(0.6, 0.6, 0.62), Color(0.7, 0.3, 0.2),
	]
	var hair: Color = hair_colors[rng.randi() % hair_colors.size()]
	MF.capsule(root, 0.21, 0.68, Vector3(0, 1.02, 0), shirt)
	MF.sphere(root, 0.2, Vector3(0, 1.58, 0), skin)
	var hair_style := rng.randi() % 3
	if hair_style == 0:
		MF.sphere(root, 0.21, Vector3(0, 1.66, 0.03), hair,
			0.0, Vector3(1.0, 0.72, 1.0))
	elif hair_style == 1:
		MF.sphere(root, 0.2, Vector3(0, 1.62, 0.08), hair,
			0.0, Vector3(0.95, 1.05, 0.95))
		MF.box(root, Vector3(0.3, 0.55, 0.12), Vector3(0, 1.3, 0.17), hair)
	else:
		var cap := MF.cylinder(root, 0.21, 0.23, 0.14, Vector3(0, 1.72, 0),
			palette[rng.randi() % palette.size()], 12)
		cap.rotation.x = 0.08
		MF.box(root, Vector3(0.3, 0.04, 0.24), Vector3(0, 1.68, -0.26),
			Color(0.15, 0.15, 0.18))
	var arms: Array = []
	var legs: Array = []
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.27, 1.28, 0)
		root.add_child(arm)
		MF.capsule(arm, 0.07, 0.46, Vector3(0, -0.22, 0), shirt)
		MF.sphere(arm, 0.065, Vector3(0, -0.47, 0), skin)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.72, 0)
		root.add_child(leg)
		MF.capsule(leg, 0.09, 0.62, Vector3(0, -0.34, 0), pants)
		MF.box(leg, Vector3(0.14, 0.09, 0.26), Vector3(0, -0.68, -0.04),
			Color(0.92, 0.92, 0.94))
		legs.append(leg)
	# Some people carry a bag or hold a phone, for idle gestures.
	var accessory := rng.randi() % 3
	var phone: Node3D = null
	if accessory == 0:
		MF.box(root, Vector3(0.3, 0.42, 0.16), Vector3(0.3, 0.95, 0.05),
			palette[rng.randi() % palette.size()])
	elif accessory == 1:
		phone = MF.box(arms[1], Vector3(0.09, 0.17, 0.03),
			Vector3(0, -0.5, -0.05), Color(0.1, 0.12, 0.16), 0.3, 0.7)
	return {"root": root, "arms": arms, "legs": legs, "glb": false,
		"anim": null, "variant": variant_index, "phone": phone}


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
