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
	for wx in [-0.92, 0.92]:
		for wz in [-1.45, 1.45]:
			var pivot := Node3D.new()
			pivot.position = Vector3(wx, 0.38, wz)
			root.add_child(pivot)
			var wheel := MF.cylinder(pivot, 0.38, 0.38, 0.3,
				Vector3.ZERO, Color(0.07, 0.07, 0.08), 14)
			wheel.rotation.z = PI * 0.5
			MF.cylinder(pivot, 0.17, 0.17, 0.32, Vector3.ZERO,
				Color(0.62, 0.65, 0.7), 10).rotation.z = PI * 0.5
			wheels.append(pivot)
			if wz > 0.0:
				front_wheels.append(pivot)
	var alarm := MF.sphere(root, 0.13, Vector3(0, 1.72, -0.15),
		Color(1.0, 0.55, 0.15), 2.4)
	alarm.visible = false
	if piece != null:
		return {"root": root, "wheels": wheels,
			"front_wheels": front_wheels, "body": piece,
			"alarm": alarm, "variant": kit_name}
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
		"body": body, "alarm": alarm, "variant": "procedural"}
