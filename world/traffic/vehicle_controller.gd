class_name VehicleController
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")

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
