class_name WeaponBase
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

static func build_weapon_visual(holder: Node3D, weapon_id: String) -> void:
	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	var glb_holder := Node3D.new()
	# Weapon GLBs point their muzzle at +Z; the holder faces -Z.
	glb_holder.rotation.y = MovementRules.WEAPON_CHILD_YAW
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
		"minigun": "res://assets/models/weapons/minigun.glb",
		"grenade": "res://assets/models/weapons/grenade_launcher.glb",
		"railgun": "res://assets/models/weapons/railgun.glb",
		"cryo": "res://assets/models/weapons/cryo_cannon.glb",
	}
	var glb_path := String(glb_paths.get(weapon_id, ""))
	# Adult silhouettes, not one toy length for every weapon. The
	# clean bow and sword keep their full reach, heavy tubes stay
	# bulky, and compact blasters stay compact in the kid hand.
	var target_sizes := {
		"bazooka": 1.18, "laser": 0.92, "rocket": 1.22,
		"sniper": 1.28, "shotgun": 1.08, "bow": 1.43,
		"sword": 1.30, "minigun": 1.12, "grenade": 1.02,
		"railgun": 1.15, "cryo": 0.95,
	}
	var target_size := float(target_sizes.get(weapon_id, 0.95))
	if glb_path != "" and MF.try_load_glb_sized(
			glb_holder, glb_path, target_size) != null:
		Optimizer.merge_static_root(glb_holder,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		return
	if MF.try_load_glb_sized(glb_holder, "res://assets/models/weapons.glb", 0.85) != null:
		Optimizer.merge_static_root(glb_holder,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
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
		"minigun":
			MF.box(holder, Vector3(0.24, 0.28, 0.62), Vector3(0, 0, -0.05), dark)
			for i in 6:
				var angle := TAU * float(i) / 6.0
				var barrel := MF.cylinder(holder, 0.032, 0.032, 0.72, Vector3(sin(angle) * 0.11, cos(angle) * 0.11, -0.62), steel, 8)
				barrel.rotation.x = PI * 0.5
			MF.box(holder, Vector3(0.3, 0.34, 0.28), Vector3(0.24, -0.22, 0.05), Color(0.32, 0.36, 0.28))
		"grenade":
			var tube := MF.cylinder(holder, 0.13, 0.15, 0.78, Vector3(0, 0.03, -0.28), Color(0.28, 0.42, 0.3), 12)
			tube.rotation.x = PI * 0.5
			var drum := MF.cylinder(holder, 0.24, 0.24, 0.18, Vector3(0, -0.2, -0.05), dark, 14)
			drum.rotation.z = PI * 0.5
			MF.box(holder, Vector3(0.07, 0.2, 0.08), Vector3(0, -0.18, 0.22), dark)
		"railgun":
			MF.box(holder, Vector3(0.16, 0.2, 0.95), Vector3(0, 0, -0.28), dark)
			for i in 4:
				var coil := MF.torus(holder, 0.13, 0.19, Vector3(0, 0.02, -0.62 + float(i) * 0.24), Color(0.62, 0.42, 1.0), 1.5)
				coil.rotation.x = PI * 0.5
			MF.sphere(holder, 0.09, Vector3(0, 0.16, 0.12), Color(0.72, 0.55, 1.0), 1.8)
		"cryo":
			MF.box(holder, Vector3(0.2, 0.26, 0.68), Vector3(0, 0, -0.12), Color(0.72, 0.86, 0.94))
			var nozzle := MF.cylinder(holder, 0.16, 0.08, 0.34, Vector3(0, 0.02, -0.62), steel, 12)
			nozzle.rotation.x = PI * 0.5
			var tank := MF.cylinder(holder, 0.13, 0.13, 0.52, Vector3(0.2, -0.08, 0.08), Color(0.45, 0.85, 1.0), 12)
			tank.rotation.x = PI * 0.5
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
	Optimizer.merge_static_root(holder,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
