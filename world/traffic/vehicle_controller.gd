class_name VehicleController
extends RefCounted
## One vehicle visual. Kit Car, Taxi and Van pieces are extracted per
## node when available, with overlay wheels that can spin and steer.
## The procedural fallback keeps traffic working without the GLB.

const MF := preload("res://factories/mesh_factory.gd")

const KIT_VARIANTS: Array = ["Car", "Car_B_Taxi", "Car_C_Van"]


static func build_car(parent: Node3D, color: Color,
		variant_index: int = 0) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var kit_name: String = KIT_VARIANTS[abs(variant_index) % KIT_VARIANTS.size()]
	var piece := MF.city_kit_piece(root, kit_name, Vector3(0.0, 0.05, 0.0),
		0.0, 1.0, 230.0, true)
	var wheels: Array = []
	var front_wheels: Array = []
	var wheel_x := 0.94 if kit_name == "Car_C_Van" else (0.90 if kit_name == "Car_B_Taxi" else 0.88)
	var wheel_z := 1.68 if kit_name == "Car_C_Van" else (1.52 if kit_name == "Car_B_Taxi" else 1.42)
	var wheel_radius := 0.40 if kit_name == "Car_C_Van" else 0.36
	for wx in [-wheel_x, wheel_x]:
		for wz in [-wheel_z, wheel_z]:
			var steer_pivot := Node3D.new()
			steer_pivot.position = Vector3(wx, wheel_radius + 0.05, wz)
			root.add_child(steer_pivot)
			var spin_pivot := Node3D.new()
			steer_pivot.add_child(spin_pivot)
			if piece == null:
				var tire := MF.cylinder(spin_pivot, wheel_radius, wheel_radius,
					0.27, Vector3.ZERO, Color(0.07, 0.07, 0.08), 18)
				tire.rotation.z = PI * 0.5
			for spoke_index in 3:
				var spoke := MF.box(spin_pivot,
					Vector3(0.29, wheel_radius * 1.32, 0.07), Vector3.ZERO,
					Color(0.30, 0.33, 0.38), 0.5)
				spoke.rotation.x = float(spoke_index) * PI / 3.0
			var hub := MF.cylinder(spin_pivot, 0.11, 0.11, 0.31,
				Vector3.ZERO, Color(0.42, 0.46, 0.52), 12)
			hub.rotation.z = PI * 0.5
			wheels.append(spin_pivot)
			if wz > 0.0:
				front_wheels.append(steer_pivot)
	var collider_size := Vector3(2.05, 1.55, 5.1) if kit_name == "Car_C_Van" else Vector3(1.95, 1.35, 4.65)
	var collider := MF.animatable_box(root, collider_size,
		Vector3(0.0, collider_size.y * 0.5 + 0.08, 0.0))
	var alarm := MF.sphere(root, 0.13, Vector3(0, 2.38 if kit_name == "Car_C_Van" else 1.72, -0.15),
		Color(1.0, 0.55, 0.15), 2.4)
	alarm.visible = false
	if piece != null:
		return {"root": root, "wheels": wheels,
			"front_wheels": front_wheels, "body": piece,
			"alarm": alarm, "variant": kit_name, "collider": collider}
	# Procedural fallback body.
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
	return {"root": root, "wheels": wheels, "front_wheels": front_wheels,
		"body": body, "alarm": alarm, "variant": "procedural", "collider": collider}
