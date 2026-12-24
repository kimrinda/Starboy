class_name VehicleController
extends RefCounted
## One vehicle visual. Kit pieces carry their own baked wheels, and the
## 0.8.0 kit exports them as separate Wheel_FL, Wheel_FR, Wheel_RL and
## Wheel_RR child nodes with hub origins. Runtime code spins and steers
## those exact nodes and never adds overlay spoke or hub wheels on top
## of a GLB piece, which was the 8 wheel taxi and 12 wheel bus bug.
## Only the procedural fallback, used when the kit piece is missing,
## builds wheels, and it builds exactly four.

const MF := preload("res://factories/mesh_factory.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

const KIT_VARIANTS: Array = [
	"Car", "Car_Hatchback", "Car_B_Taxi", "Car", "Car_Sports",
	"Car_C_Van", "Car_Delivery", "Car_B_Taxi", "Car_Truck",
	"Car_Police", "Car_Ambulance", "Car_Firetruck", "Car_Garbage",
	"Car",
]
const FLEET_VARIANTS: Array = [
	"Car", "Car_B_Taxi", "Car_C_Van", "Car_Police", "Car_Ambulance",
	"Car_Delivery", "Car_Firetruck", "Car_Garbage", "Car_Truck",
	"Car_Hatchback", "Car_Sports",
]
## Dedicated bus piece names the asset pass may provide, in preference
## order. The first one present in the kit wins. Without any of them
## the evac bus falls back to the van at a sane uniform scale.
const BUS_VARIANTS: Array = [
	"Car_D_Bus", "EvacuationBus", "Bus", "Car_D_EvacBus",
	"ShuttleBus", "Car_D_Shuttle",
]
const WHEEL_NAMES: Array = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]
const FRONT_WHEEL_NAMES: Array = ["Wheel_FL", "Wheel_FR"]
const EXPECTED_WHEEL_COUNT := 4
const BUS_FALLBACK_SCALE := 1.25


## Pure acceptance helper: every vehicle, kit or procedural, presents
## exactly this many wheels.
static func expected_wheel_count() -> int:
	return EXPECTED_WHEEL_COUNT


## The Godot importer deduplicates node names across the whole kit
## scene, so the taxi wheels arrive as Wheel_FL2, the van as
## Wheel_FL3 and the bus as Wheel_FL4. Normalize by stripping the
## numeric suffix before matching the exported names.
static func normalized_wheel_name(node_name: String) -> String:
	var trimmed := node_name
	while trimmed.length() > 0 \
			and trimmed[trimmed.length() - 1].is_valid_int():
		trimmed = trimmed.left(trimmed.length() - 1)
	return trimmed


## Counts named wheel nodes under a vehicle root: exported Wheel_XX
## nodes from the kit, or ProceduralWheel_XX pivots from the fallback.
## A joined kit piece with baked in wheels reports zero named nodes,
## which is why build_car also returns an explicit wheel_count.
static func wheel_mesh_count(root: Node) -> int:
	if root == null:
		return 0
	var count := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		var node_name := String(node.name)
		if normalized_wheel_name(node_name) in WHEEL_NAMES \
				or node_name.begins_with("ProceduralWheel_"):
			count += 1
	return count


## True when a node is a runtime overlay wheel part. Kit vehicles must
## contain none of these. The procedural fallback names its parts with
## the Procedural prefix so the distinction stays testable.
static func overlay_wheel_part_count(root: Node) -> int:
	if root == null:
		return 0
	var count := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		var node_name := String(node.name)
		if node_name.begins_with("OverlayWheel") \
				or node_name.begins_with("OverlaySpoke") \
				or node_name.begins_with("OverlayHub"):
			count += 1
	return count


## Finds the exported wheel child nodes of a kit piece by exact name,
## searching the whole subtree because the exporter may nest them
## under a body node. Returns a name to node dictionary.
static func find_wheel_nodes(piece: Node) -> Dictionary:
	var found: Dictionary = {}
	if piece == null:
		return found
	var stack: Array = [piece]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		var base_name := normalized_wheel_name(String(node.name))
		if base_name in WHEEL_NAMES and node is Node3D:
			found[base_name] = node
	return found


## Lift that keeps the lowest corner of a rolled and pitched wreck on
## the asphalt instead of under it. Half width and half length are the
## footprint half extents in meters.
static func wreck_lift(lean: float, pitch: float,
		half_width: float = 1.0, half_length: float = 2.35) -> float:
	return sin(absf(lean)) * half_width \
		+ sin(absf(pitch)) * half_length


## Root height at which a tilted vehicle box rests on the ground.
## Size is the full visual box, center_y its center height at rest.
## Thrown cars clamp to this instead of a hard coded 0.05, so a car
## landing on its side or roof edge never sinks a corner underground.
static func tilted_rest_y(rotation: Vector3, size: Vector3,
		center_y: float, ground_y: float = 0.05) -> float:
	var basis := Basis.from_euler(rotation)
	var half := size * 0.5
	var extent_y := absf(basis.x.y) * half.x \
		+ absf(basis.y.y) * half.y \
		+ absf(basis.z.y) * half.z
	var center_offset_y := basis.y.y * center_y
	return ground_y + maxf(extent_y - center_offset_y, 0.0)


## Lowest corner height of a vehicle box at a given root height.
## Acceptance checks assert this stays at or above -0.02.
static func lowest_corner_y(root_y: float, rotation: Vector3,
		size: Vector3, center_y: float) -> float:
	var basis := Basis.from_euler(rotation)
	var half := size * 0.5
	var extent_y := absf(basis.x.y) * half.x \
		+ absf(basis.y.y) * half.y \
		+ absf(basis.z.y) * half.z
	return root_y + basis.y.y * center_y - extent_y


static func set_collider_enabled(car: Dictionary, enabled: bool) -> void:
	var collider: Node = car.get("collider", null)
	if collider == null or not is_instance_valid(collider):
		return
	if collider.get_child_count() > 0:
		(collider.get_child(0) as CollisionShape3D).set_deferred(
			"disabled", not enabled)


## Spins and steers the exact wheel nodes captured at build time.
## Base bases are preserved, so an exported wheel whose rest transform
## carries an exporter rotation still rotates around its hub axle
## instead of wobbling. Front wheels get the steer yaw on top.
static func update_wheels(car: Dictionary, spin_delta: float,
		steer_angle: float) -> void:
	var wheels: Array = car.get("wheels", [])
	if wheels.is_empty():
		return
	car["wheel_spin"] = float(car.get("wheel_spin", 0.0)) + spin_delta
	var spin := float(car["wheel_spin"])
	var bases: Array = car.get("wheel_base_bases", [])
	var front: Array = car.get("front_wheels", [])
	for i in wheels.size():
		var wheel := wheels[i] as Node3D
		if wheel == null or not is_instance_valid(wheel):
			continue
		var base := Basis.IDENTITY
		if i < bases.size():
			base = bases[i]
		var steer := steer_angle if wheel in front else 0.0
		wheel.transform.basis = Basis(Vector3.UP, steer) \
			* Basis(Vector3.RIGHT, spin) * base


## Merge the body inside the vehicle root while preserving the four
## wheel nodes, alarm and collider. Wheels and alarm cast no shadow;
## paint and trim cast, glass and lamps do not.
static func _optimize_vehicle(root: Node3D, wheels: Array,
		alarm: Node3D, body_piece: Node3D = null) -> Node3D:
	var preserved: Array = wheels.duplicate()
	if alarm != null:
		preserved.append(alarm)
		alarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for wheel in wheels:
		var stack: Array = [wheel]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child in node.get_children():
				stack.append(child)
			if node is GeometryInstance3D:
				var geo := node as GeometryInstance3D
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Wheels spin and steer at near and mid distance.
				# Past 90 m a wheel is a few pixels and the body
				# plus contact shadow carry grounding, so far
				# traffic stops submitting four wheel surfaces.
				geo.visibility_range_end = 90.0
				geo.visibility_range_end_margin = 10.0
				geo.set_meta("authored_visibility_end", 90.0)
		# Procedural wheel pivots hold several parts. Merge inside the
		# pivot so spin and steer transforms stay exact.
		if wheel is Node3D and (wheel as Node).get_child_count() > 0:
			Optimizer.merge_static_root(wheel as Node3D,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# Merge inside the kit piece when there is one, so destruction
	# scorch traversal from car body finds the merged mesh and the
	# preserved wheels. Procedural bodies merge at the root and the
	# merged node becomes the body reference.
	var merge_root := body_piece if body_piece != null \
		and not (body_piece is MeshInstance3D) else root
	var result := Optimizer.merge_static_root(merge_root,
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON, preserved, "vehicle")
	var merged: Node3D = result.get("node", null)
	return merged if merged != null else body_piece


static func build_car(parent: Node3D, color: Color,
		variant_index: int = 0, forced_variant: String = "",
		uniform_scale: float = 1.0) -> Dictionary:
	var root := Node3D.new()
	root.name = "Vehicle"
	parent.add_child(root)
	var kit_name := forced_variant
	if kit_name == "":
		kit_name = KIT_VARIANTS[abs(variant_index) % KIT_VARIANTS.size()]
	var piece := MF.city_kit_piece(root, kit_name, Vector3(0.0, 0.05, 0.0),
		0.0, uniform_scale, 230.0, true)
	var wheels: Array = []
	var front_wheels: Array = []
	var wheel_base_bases: Array = []
	var wheel_count := EXPECTED_WHEEL_COUNT
	var wheel_source := "baked"
	if piece != null:
		var named := find_wheel_nodes(piece)
		if named.size() == EXPECTED_WHEEL_COUNT:
			# Spin and steer the exported nodes themselves. No overlay
			# geometry is created on this path, ever.
			wheel_source = "kit_nodes"
			for wheel_name in WHEEL_NAMES:
				var wheel := named[wheel_name] as Node3D
				wheel.name = wheel_name
				wheels.append(wheel)
				wheel_base_bases.append(wheel.transform.basis)
				if wheel_name in FRONT_WHEEL_NAMES:
					front_wheels.append(wheel)
		elif named.size() > 0:
			# Partial export is an asset bug. Report the honest count
			# and still refuse to paper over it with overlay wheels.
			wheel_source = "kit_nodes_partial"
			wheel_count = named.size()
			for wheel_name in WHEEL_NAMES:
				if named.has(wheel_name):
					var wheel := named[wheel_name] as Node3D
					wheel.name = wheel_name
					wheels.append(wheel)
					wheel_base_bases.append(wheel.transform.basis)
					if wheel_name in FRONT_WHEEL_NAMES:
						front_wheels.append(wheel)
		# Joined piece: the four wheels are baked into the mesh. They
		# cannot spin separately, but the count stays exactly four and
		# nothing floats on top of them.
	var is_van := kit_name in ["Car_C_Van", "Car_Ambulance",
		"Car_Delivery", "Car_Firetruck", "Car_Garbage", "Car_Truck"] \
		or kit_name in BUS_VARIANTS
	var collider_size := (Vector3(2.05, 1.55, 5.1) if is_van \
		else Vector3(1.95, 1.35, 4.65)) * uniform_scale
	if piece != null:
		# Real kit bounds drive every vehicle collider. The clean
		# fleet ranges from a sedan to a fire truck, so one fixed box
		# would either float around small cars or let the hero walk
		# through a long ambulance, garbage truck or bus.
		var body_aabb := MF.city_kit_aabb(kit_name)
		if body_aabb.size.length() > 0.5:
			collider_size = Vector3(
				clampf(body_aabb.size.x, 1.75, 2.65),
				clampf(body_aabb.size.y, 1.25, 3.25),
				clampf(body_aabb.size.z, 4.35, 8.6)) * uniform_scale
	var collider := MF.animatable_box(root, collider_size,
		Vector3(0.0, collider_size.y * 0.5 + 0.08, 0.0))
	var alarm := MF.sphere(root, 0.13,
		Vector3(0, collider_size.y + 0.16, -0.15),
		Color(1.0, 0.55, 0.15), 2.4)
	alarm.name = "AlarmLight"
	alarm.visible = false
	if piece != null:
		_optimize_vehicle(root, wheels, alarm, piece)
		return {"root": root, "wheels": wheels,
			"front_wheels": front_wheels, "body": piece,
			"alarm": alarm, "variant": kit_name, "collider": collider,
			"wheel_count": wheel_count, "wheel_source": wheel_source,
			"wheel_base_bases": wheel_base_bases, "wheel_spin": 0.0,
			"size": collider_size}
	# Procedural fallback body with exactly four built wheels. Spokes
	# and hubs exist only here, where there is no baked wheel under
	# them, and carry the Procedural name prefix.
	wheel_source = "procedural"
	var wheel_x := 0.88
	var wheel_z := 1.42
	var wheel_radius := 0.36
	var corner_names := ["FL", "FR", "RL", "RR"]
	var corner_index := 0
	for wz in [wheel_z, -wheel_z]:
		for wx in [-wheel_x, wheel_x]:
			var pivot := Node3D.new()
			pivot.name = "ProceduralWheel_" + corner_names[corner_index]
			pivot.position = Vector3(wx, wheel_radius + 0.05, wz)
			root.add_child(pivot)
			var tire := MF.cylinder(pivot, wheel_radius, wheel_radius,
				0.27, Vector3.ZERO, Color(0.07, 0.07, 0.08), 18)
			tire.name = "ProceduralTire"
			tire.rotation.z = PI * 0.5
			for spoke_index in 3:
				var spoke := MF.box(pivot,
					Vector3(0.29, wheel_radius * 1.32, 0.07), Vector3.ZERO,
					Color(0.30, 0.33, 0.38), 0.5)
				spoke.name = "ProceduralSpoke"
				spoke.rotation.x = float(spoke_index) * PI / 3.0
			var hub := MF.cylinder(pivot, 0.11, 0.11, 0.31,
				Vector3.ZERO, Color(0.42, 0.46, 0.52), 12)
			hub.name = "ProceduralHub"
			hub.rotation.z = PI * 0.5
			wheels.append(pivot)
			wheel_base_bases.append(pivot.transform.basis)
			if wz > 0.0:
				front_wheels.append(pivot)
			corner_index += 1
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
	var merged_body := _optimize_vehicle(root, wheels, alarm, body)
	return {"root": root, "wheels": wheels, "front_wheels": front_wheels,
		"body": merged_body if merged_body != null else body,
		"alarm": alarm, "variant": "procedural",
		"collider": collider, "wheel_count": wheels.size(),
		"wheel_source": wheel_source,
		"wheel_base_bases": wheel_base_bases, "wheel_spin": 0.0,
		"size": collider_size}


## Evacuation bus. Uses the dedicated bus piece when the kit provides
## one, otherwise the van at a sane uniform scale instead of the old
## 1.55 stretch that clustered three dark discs per corner. Either
## way the wheel count is exactly four and no overlay wheel exists.
static func build_bus(parent: Node3D) -> Dictionary:
	for bus_name in BUS_VARIANTS:
		if MF.city_kit_has_piece(bus_name):
			var dedicated := build_car(parent, Color(0.9, 0.9, 0.92),
				0, bus_name, 1.0)
			dedicated["is_bus"] = true
			return dedicated
	var fallback := build_car(parent, Color(0.9, 0.9, 0.92), 0,
		"Car_C_Van", BUS_FALLBACK_SCALE)
	fallback["is_bus"] = true
	return fallback
