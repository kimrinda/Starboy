class_name BuildingFactory
extends RefCounted
## Main avenue buildings are extracted city_kit.glb nodes, one piece per
## building holder, so facade, windows, storefront and roof clutter all
## tilt and sink together when destruction moves the holder. District
## palettes, named protect buildings, shelter doors and rooftop fire
## escape routes come from EnvironmentData.

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")

const FRONT_X := 15.4
const KIT_PALETTES: Dictionary = {
	"glass_downtown": ["Building_A_Tower", "Building_D_GlassTower",
		"Building_D_GlassTower", "Building_A_Tower"],
	"transit": ["Building_B_Midrise", "Building_E_BrickWalkup",
		"Building_D_GlassTower", "Building_B_Midrise"],
	"market": ["Building_C_Shop", "Building_F_Cafe", "Building_B_Midrise",
		"Building_F_Cafe"],
	"civic_plaza": ["Building_B_Midrise", "Building_E_BrickWalkup",
		"Building_A_Tower", "Building_B_Midrise"],
	"hospital_school": ["Building_B_Midrise", "Building_E_BrickWalkup",
		"Building_B_Midrise", "Building_E_BrickWalkup"],
	"south_shelter": ["Building_E_BrickWalkup", "Building_B_Midrise",
		"Building_C_Shop", "Building_F_Cafe"],
}
const GENERIC_NAMES: Dictionary = {
	"glass_downtown": ["Nova Offices", "Glass Spire", "Meridian Suites",
		"Skyline Bank"],
	"transit": ["Station Hotel", "Metro Rooms", "Depot Offices",
		"Traveler Inn"],
	"market": ["Noodle House", "Toy Market", "Bakery", "Arcade Annex"],
	"civic_plaza": ["City Library Annex", "Plaza Rooms", "Civic Offices",
		"Moon Gallery"],
	"hospital_school": ["Care Clinic", "School Annex", "Nurse Housing",
		"Study Center"],
	"south_shelter": ["Garden Flats", "Shelter Annex", "Corner Shop",
		"Family Housing"],
}


static func build_buildings(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, building_boxes: Array, doors: Array) -> Array:
	var buildings: Array = []
	var building_index := 0
	for side in [-1.0, 1.0]:
		for slot_i in EnvironmentData.BUILDING_SLOTS_Z.size():
			var cz := float(EnvironmentData.BUILDING_SLOTS_Z[slot_i])
			var zone := EnvironmentData.zone_at_z(cz)
			var zone_id := String(zone["id"])
			var named: Dictionary = EnvironmentData.NAMED_BUILDINGS.get(
				"%d:%d" % [int(side), int(cz)], {})
			var palette: Array = KIT_PALETTES[zone_id]
			var kit_name := String(named.get("kit",
				palette[(slot_i + (1 if side > 0.0 else 0)) % palette.size()]))
			var scale_factor := float(named.get("scale",
				rng.randf_range(0.88, 1.16)))
			var display_name := String(named.get("name",
				GENERIC_NAMES[zone_id][slot_i % GENERIC_NAMES[zone_id].size()]))
			var protect := bool(named.get("protect", false))
			var shelter := bool(named.get("shelter", false))
			var entry := _build_one(city, rng, building_index, side, cz,
				kit_name, scale_factor, display_name, protect, shelter,
				zone, registry, building_boxes, doors)
			buildings.append(entry)
			building_index += 1
	# Rooftop fire escape routes with walkable ramps and decks.
	for route in EnvironmentData.ROOFTOP_ROUTES:
		buildings.append(_build_fire_escape(city, route))
	return buildings


static func _build_one(city: Node3D, rng: RandomNumberGenerator,
		index: int, side: float, cz: float, kit_name: String,
		scale_factor: float, display_name: String, protect: bool,
		shelter: bool, zone: Dictionary, registry: Array,
		building_boxes: Array, doors: Array) -> Dictionary:
	var aabb := MF.city_kit_aabb(kit_name)
	var width := aabb.size.x * scale_factor
	var depth := aabb.size.z * scale_factor
	var height := aabb.size.y * scale_factor
	var front_offset := (aabb.position.z + aabb.size.z) * scale_factor
	var cx := side * (FRONT_X + front_offset)
	var holder := Node3D.new()
	holder.name = "Building%d_%s" % [index,
		display_name.replace(" ", "").replace(".", "")]
	holder.position = Vector3(cx, 0.0, cz)
	city.add_child(holder)
	var yaw := -side * PI * 0.5
	var piece := MF.city_kit_piece(holder, kit_name, Vector3.ZERO, yaw,
		scale_factor, 340.0, true)
	if piece == null:
		# Procedural fallback keeps the slot solid if the kit is missing.
		MF.box(holder, Vector3(depth, height, width),
			Vector3(0.0, height * 0.5, 0.0), Color(0.36, 0.42, 0.52), 0.6)
	# Collider rides under the holder so tilt and sink move it too.
	var collider := MF.static_box(holder, Vector3(depth, height, width),
		Vector3(0.0, height * 0.5, 0.0))
	# Box occluder slightly inset from the facade. SettingsManager
	# enables viewport occlusion on Medium and High only, so Android
	# Low pays no occlusion build cost.
	var occluder_instance := OccluderInstance3D.new()
	occluder_instance.name = "BuildingOccluder"
	var box_occluder := BoxOccluder3D.new()
	box_occluder.size = Vector3(depth * 0.92, height * 0.96, width * 0.94)
	occluder_instance.occluder = box_occluder
	occluder_instance.position = Vector3(0.0, height * 0.48, 0.0)
	holder.add_child(occluder_instance)
	building_boxes.append({
		"id": "building_%d" % index,
		"center": Vector3(cx, height * 0.5, cz),
		"size": Vector3(depth, height, width),
		"display_name": display_name,
		"zone_id": String(zone["id"]),
		"protect": protect,
	})
	# Name sign facing the avenue. Protect and shelter buildings get a
	# larger board so objectives read from the street.
	var front_local_x := -side * (front_offset + 0.28)
	var sign_y := clampf(height * 0.42, 5.2, 13.0)
	var accent: Color = zone["accent"]
	if protect or shelter:
		MF.box(holder, Vector3(0.22, 1.5, minf(width - 1.0, 10.5)),
			Vector3(front_local_x, sign_y, 0.0),
			Color(0.08, 0.12, 0.2) if shelter else Color(0.16, 0.1, 0.08),
			0.5, 0.35)
		MF.sign_label(holder, display_name.to_upper(),
			Vector3(front_local_x - side * 0.16, sign_y, 0.0),
			-side * PI * 0.5, Color.WHITE, 0.011, 128)
		if shelter:
			MF.box(holder, Vector3(0.24, 0.62, 4.6),
				Vector3(front_local_x, sign_y - 1.25, 0.0),
				Color(0.1, 0.45, 0.95), 0.4, 0.9)
			MF.sign_label(holder, "SHELTER",
				Vector3(front_local_x - side * 0.18, sign_y - 1.25, 0.0),
				-side * PI * 0.5, Color.WHITE, 0.009, 96)
	else:
		MF.box(holder, Vector3(0.2, 1.05, minf(width - 1.0, 9.5)),
			Vector3(front_local_x, 4.9, 0.0), Color(0.08, 0.12, 0.2), 0.5, 0.28)
		MF.sign_label(holder, display_name.to_upper(),
			Vector3(front_local_x - side * 0.05, 4.9, 0.0),
			-side * PI * 0.5, accent.lightened(0.35), 0.008, 96)
	# Hospital cross and school flag read at a distance.
	if display_name == "St. Nova Hospital":
		MF.box(holder, Vector3(0.2, 2.2, 0.62),
			Vector3(front_local_x - side * 0.1, sign_y + 2.4, 0.0),
			Color(0.95, 0.16, 0.16), 0.35, 1.4)
		MF.box(holder, Vector3(0.2, 0.62, 2.2),
			Vector3(front_local_x - side * 0.1, sign_y + 2.4, 0.0),
			Color(0.95, 0.16, 0.16), 0.35, 1.4)
	if display_name == "Starboy School":
		MF.cylinder(holder, 0.045, 0.06, 6.5,
			Vector3(front_local_x - side * 1.2, 3.25, -4.2),
			Color(0.62, 0.65, 0.7), 8)
		MF.box(holder, Vector3(0.06, 1.0, 1.8),
			Vector3(front_local_x - side * 1.2, 6.0, -3.3),
			Color(1.0, 0.72, 0.15), 0.8)
	# Door canopy, steps and threshold at the storefront centre. The
	# door point is where civilians visibly enter and leave.
	var door_world := Vector3(side * (FRONT_X - 0.5), 0.1, cz)
	MF.box(holder, Vector3(1.7, 0.16, 3.4),
		Vector3(front_local_x - side * 0.55, 3.25, 0.0), accent.darkened(0.25), 0.7)
	MF.box(holder, Vector3(1.5, 0.18, 3.2),
		Vector3(front_local_x - side * 0.45, 0.09, 0.0),
		Color(0.5, 0.52, 0.55), 0.9)
	doors.append({
		"display_name": display_name, "zone_id": String(zone["id"]),
		"side": side, "door": door_world,
		"inside": Vector3(side * (FRONT_X + 1.8), 0.1, cz),
		"approach": Vector3(side * 12.4, 0.1, cz),
		"shelter": shelter, "protect": protect,
	})
	_add_damage_overlays(holder, rng, side, front_offset, width, height, depth)
	var entry := {
		"id": "building_%d" % index, "kind": "building",
		"node": holder, "collider": collider,
		"weight": 42.0 if protect else 30.0,
		"hp": (1250.0 if protect else 900.0) + height * 18.0,
		"position": Vector3(side * FRONT_X, 0.0, cz),
		"center": Vector3(cx, height * 0.45, cz),
		"radius": maxf(width, depth) * 0.52, "height": height,
		"side": side, "facade": kit_name,
		"display_name": display_name, "zone_id": String(zone["id"]),
		"protect": protect, "shelter": shelter,
		"door_position": door_world,
		"roof_y": height, "footprint": Vector2(depth, width),
	}
	registry.append(entry)
	return entry


static func _add_damage_overlays(holder: Node3D, rng: RandomNumberGenerator,
		side: float, front_offset: float, width: float,
		height: float, depth: float) -> void:
	# Cracks, shattered glass, scorch and rubble revealed as damage
	# grows. Four MultiMesh batches per building instead of dozens of
	# hidden box nodes, all children of the holder under the facade.
	var front := -side * (front_offset + 0.12)
	var cracks := Node3D.new()
	cracks.name = "Cracks"
	cracks.visible = false
	holder.add_child(cracks)
	var crack_xf: Array = []
	for c in 7:
		var size := Vector3(0.14, rng.randf_range(2.5, 7.0), 0.3)
		crack_xf.append(Transform3D(
			Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), 0, 0)).scaled(size),
			Vector3(front, rng.randf_range(3.0, height * 0.85),
				rng.randf_range(-width * 0.4, width * 0.4))))
	MF.multimesh(cracks, MF.box_mesh(Vector3.ONE, Color(0.08, 0.07, 0.07)),
		crack_xf, false, 240.0)
	var shard_xf: Array = []
	for c in 7:
		var size := Vector3(0.06, rng.randf_range(0.5, 1.4),
			rng.randf_range(0.4, 1.1))
		shard_xf.append(Transform3D(
			Basis.from_euler(Vector3(rng.randf_range(-0.8, 0.8),
				rng.randf_range(-0.5, 0.5),
				rng.randf_range(-0.8, 0.8))).scaled(size),
			Vector3(front - side * rng.randf_range(0.1, 0.5),
				rng.randf_range(1.0, height * 0.6),
				rng.randf_range(-width * 0.42, width * 0.42))))
	MF.multimesh(cracks, MF.box_mesh_mat(Vector3.ONE,
		MF.glass_material(Color(0.65, 0.82, 0.95))), shard_xf, false, 240.0)
	var scorch_xf: Array = []
	for c in 3:
		var size := Vector3(0.12, rng.randf_range(2.0, 4.5),
			rng.randf_range(1.5, 3.0))
		scorch_xf.append(Transform3D(Basis.IDENTITY.scaled(size),
			Vector3(front, rng.randf_range(2.5, 9.0),
				rng.randf_range(-width * 0.35, width * 0.35))))
	MF.multimesh(cracks, MF.box_mesh(Vector3.ONE, Color(0.12, 0.1, 0.09)),
		scorch_xf, false, 240.0)
	var rubble := Node3D.new()
	rubble.name = "Rubble"
	rubble.visible = false
	holder.add_child(rubble)
	var rubble_xf: Array = []
	for c in 8:
		var size := Vector3(rng.randf_range(1.0, 2.6),
			rng.randf_range(0.5, 1.6), rng.randf_range(1.0, 2.4))
		rubble_xf.append(Transform3D(
			Basis.from_euler(Vector3(0, rng.randf_range(0.0, TAU),
				rng.randf_range(-0.35, 0.35))).scaled(size),
			Vector3(front - side * rng.randf_range(0.5, 3.0),
				rng.randf_range(0.3, 1.0),
				rng.randf_range(-width * 0.45, width * 0.45))))
	MF.multimesh(rubble, MF.box_mesh(Vector3.ONE, Color(0.38, 0.4, 0.44)),
		rubble_xf, true, 240.0)

	# Ruined shell revealed during late collapse: pancaked floor slabs,
	# exposed columns, bent rebar and a rubble skirt at the base. This
	# replaces visible Y squash and hides the sink seam.
	# Interior breach revealed at structural damage: charred room
	# volume behind the facade line, flickering fire windows and
	# bent rebar stubs. Hidden until the destruction manager crosses
	# the breach stage, then it reads as exposed interior instead of
	# a flat cracked texture.
	var breach := Node3D.new()
	breach.name = "InteriorBreach"
	breach.visible = false
	holder.add_child(breach)
	var charred := MF.material(Color(0.05, 0.04, 0.04), 0.98)
	var breach_y := clampf(height * 0.34, 3.2, 9.0)
	var room := MF.box_mat(breach, Vector3(1.6, 5.2, width * 0.52),
		Vector3(front + side * 0.55, breach_y, 0.0), charred)
	room.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fire_mat := MF.unique_material(Color(1.0, 0.42, 0.10), 0.6, 2.2)
	for fire_i in 3:
		var fire_window := MF.box_mat(breach,
			Vector3(0.18, rng.randf_range(1.2, 2.2),
				rng.randf_range(1.4, 2.6)),
			Vector3(front - side * 0.18,
				breach_y + rng.randf_range(-1.4, 1.4),
				lerpf(-width * 0.18, width * 0.18, float(fire_i) / 2.0)),
			fire_mat)
		fire_window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var breach_rebar_mat := MF.material(Color(0.24, 0.16, 0.11), 0.52, 0.72)
	for rebar_i in 6:
		var stub := MF.cylinder(breach, 0.03, 0.04,
			rng.randf_range(0.9, 2.0),
			Vector3(front - side * rng.randf_range(0.1, 0.7),
				breach_y + rng.randf_range(-2.2, 2.2),
				rng.randf_range(-width * 0.24, width * 0.24)),
			Color(0.24, 0.16, 0.11), 6)
		stub.material_override = breach_rebar_mat
		stub.rotation = Vector3(rng.randf_range(-1.0, 1.0), 0.0,
			rng.randf_range(-1.2, 1.2))
	var shell := Node3D.new()
	shell.name = "RuinedShell"
	shell.visible = false
	holder.add_child(shell)
	var slab_mat := RF.dark_concrete_material("ruined_slab",
		Color(0.58, 0.59, 0.61), 3.4, 0.97)
	var column_mat := RF.concrete_material("ruined_column",
		Color(0.66, 0.67, 0.68), 2.8, 0.95)
	var floors := clampi(int(height / 4.2), 3, 7)
	for floor_i in floors:
		var floor_t := float(floor_i) / float(maxi(floors - 1, 1))
		var slab_y := lerpf(1.1, height * 0.62, floor_t)
		var slab := MF.box_mat(shell,
			Vector3(depth * rng.randf_range(0.34, 0.52), 0.30,
				width * rng.randf_range(0.62, 0.88)),
			Vector3(front + side * depth * rng.randf_range(0.16, 0.30),
				slab_y, rng.randf_range(-width * 0.08, width * 0.08)),
			slab_mat)
		slab.rotation = Vector3(rng.randf_range(-0.10, 0.10),
			rng.randf_range(-0.08, 0.08),
			side * rng.randf_range(0.04, 0.20))
		if floor_i > 0:
			var broken_edge := MF.box_mat(shell,
				Vector3(depth * 0.16, 0.22, width * 0.30),
				Vector3(front - side * depth * 0.05, slab_y - 0.55,
					rng.randf_range(-width * 0.28, width * 0.28)), slab_mat)
			broken_edge.rotation.z = side * rng.randf_range(0.35, 0.72)
	for column_i in 5:
		var column_z := lerpf(-width * 0.42, width * 0.42,
			float(column_i) / 4.0)
		var column_height := height * rng.randf_range(0.34, 0.68)
		var column := MF.box_mat(shell,
			Vector3(0.55, column_height, 0.55),
			Vector3(front + side * 0.35, column_height * 0.5, column_z),
			column_mat)
		column.rotation.z = side * rng.randf_range(-0.06, 0.14)
	var rebar_mat := MF.material(Color(0.24, 0.16, 0.11), 0.52, 0.72)
	for rebar_i in 14:
		var rebar := MF.cylinder(shell, 0.035, 0.045,
			rng.randf_range(1.2, 3.2),
			Vector3(front - side * rng.randf_range(0.2, 1.6),
				rng.randf_range(0.5, 2.2),
				rng.randf_range(-width * 0.46, width * 0.46)),
			Color(0.24, 0.16, 0.11), 6)
		rebar.material_override = rebar_mat
		rebar.rotation = Vector3(rng.randf_range(-0.9, 0.9),
			rng.randf_range(0.0, TAU), rng.randf_range(-1.1, 1.1))
	var skirt_xf: Array = []
	for skirt_i in 18:
		var skirt_size := Vector3(rng.randf_range(0.8, 2.4),
			rng.randf_range(0.35, 1.15), rng.randf_range(0.8, 2.2))
		skirt_xf.append(Transform3D(
			Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25),
				rng.randf_range(0.0, TAU),
				rng.randf_range(-0.3, 0.3))).scaled(skirt_size),
			Vector3(front - side * rng.randf_range(0.2, 3.4),
				rng.randf_range(0.22, 0.85),
				rng.randf_range(-width * 0.5, width * 0.5))))
	MF.multimesh(shell, MF.box_mesh_mat(Vector3.ONE, slab_mat),
		skirt_xf, true, 240.0)


static func _build_fire_escape(city: Node3D, route: Dictionary) -> Dictionary:
	# Two switchback ramp flights along the facade to a roof deck.
	# Steps are one MultiMesh, ramps are rotated static colliders, so
	# the hero climbs without teleporting or ladder code.
	var side := float(route["side"])
	var cz := float(route["z"])
	var deck_y := float(route["deck_y"])
	var holder := Node3D.new()
	holder.name = "FireEscape_" + String(route["id"])
	city.add_child(holder)
	var steel := MF.material(Color(0.22, 0.25, 0.3), 0.5, 0.55)
	var step_transforms: Array = []
	var flights := [
		{"x": side * 14.35, "z0": cz - 6.5, "z1": cz + 2.5,
			"y0": 0.15, "y1": deck_y * 0.5},
		{"x": side * 12.95, "z0": cz + 2.5, "z1": cz - 6.5,
			"y0": deck_y * 0.5, "y1": deck_y},
	]
	for flight in flights:
		var z0 := float(flight["z0"])
		var z1 := float(flight["z1"])
		var y0 := float(flight["y0"])
		var y1 := float(flight["y1"])
		var run := z1 - z0
		var rise := y1 - y0
		var length := sqrt(run * run + rise * rise)
		var angle := atan2(rise, absf(run)) * signf(run)
		var ramp := MF.box_mat(holder, Vector3(1.35, 0.14, length),
			Vector3(float(flight["x"]), (y0 + y1) * 0.5 - 0.12,
				(z0 + z1) * 0.5), steel)
		ramp.rotation.x = angle
		MF.static_box_rot(holder, Vector3(1.35, 0.18, length),
			Vector3(float(flight["x"]), (y0 + y1) * 0.5 - 0.1,
				(z0 + z1) * 0.5), Vector3(angle, 0.0, 0.0))
		var steps := 13
		for i in steps:
			var t := (float(i) + 0.5) / float(steps)
			step_transforms.append(Transform3D(Basis.IDENTITY,
				Vector3(float(flight["x"]), lerpf(y0, y1, t),
					lerpf(z0, z1, t))))
		# Outer railing posts and handrail.
		for i in 5:
			var t := float(i) / 4.0
			MF.cylinder(holder, 0.035, 0.035, 1.0,
				Vector3(float(flight["x"]) - side * 0.62,
					lerpf(y0, y1, t) + 0.5, lerpf(z0, z1, t)),
				Color(0.35, 0.38, 0.42), 6)
		var rail := MF.box_mat(holder, Vector3(0.07, 0.07, length),
			Vector3(float(flight["x"]) - side * 0.62,
				(y0 + y1) * 0.5 + 1.0, (z0 + z1) * 0.5), steel)
		rail.rotation.x = angle
	MF.multimesh(holder, MF.box_mesh(Vector3(1.3, 0.09, 0.62),
		Color(0.3, 0.33, 0.38)), step_transforms, true, 170.0)
	# Mid landing and roof deck with railing, crate and vista edge.
	MF.box_mat(holder, Vector3(2.9, 0.18, 2.2),
		Vector3(side * 13.65, deck_y * 0.5 - 0.05, cz + 3.4), steel)
	MF.static_box(holder, Vector3(2.9, 0.2, 2.2),
		Vector3(side * 13.65, deck_y * 0.5 - 0.08, cz + 3.4))
	var deck := MF.box_mat(holder, Vector3(3.6, 0.22, 8.6),
		Vector3(side * 13.7, deck_y - 0.08, cz - 2.0),
		MF.textured_material("roof_deck", Color(0.34, 0.36, 0.4),
			Color(0.42, 0.44, 0.48), 0.95, 0.2, 0.35))
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.static_box(holder, Vector3(3.6, 0.24, 8.6),
		Vector3(side * 13.7, deck_y - 0.12, cz - 2.0))
	for rail_z in [cz - 6.2, cz + 2.2]:
		MF.box_mat(holder, Vector3(3.6, 0.08, 0.08),
			Vector3(side * 13.7, deck_y + 1.0, rail_z), steel)
	MF.box_mat(holder, Vector3(0.08, 0.08, 8.6),
		Vector3(side * 11.95, deck_y + 1.0, cz - 2.0), steel)
	for i in 6:
		MF.cylinder(holder, 0.035, 0.035, 1.0,
			Vector3(side * 11.95, deck_y + 0.5,
				cz - 6.2 + float(i) * 1.68), Color(0.35, 0.38, 0.42), 6)
	# Ladder visual beside the first flight for the last stretch read.
	for i in 8:
		MF.box(holder, Vector3(0.55, 0.05, 0.05),
			Vector3(side * 15.05, 0.6 + float(i) * 0.42, cz + 5.2),
			Color(0.55, 0.58, 0.62), 0.5)
	for rail_x in [-0.3, 0.3]:
		MF.cylinder(holder, 0.035, 0.035, 3.6,
			Vector3(side * 15.05 + rail_x, 1.9, cz + 5.2),
			Color(0.55, 0.58, 0.62), 6)
	return {
		"id": "rooftop_" + String(route["id"]), "kind": "rooftop_route",
		"node": holder, "weight": 2.0, "hp": 100000.0,
		"position": Vector3(side * 13.7, deck_y, cz - 2.0),
		"radius": 4.5, "zone_id": String(route["zone_id"]),
		"display_name": String(route["id"]).replace("_", " "),
		"deck_y": deck_y, "side": side,
	}


static func build_skyline(city: Node3D, rng: RandomNumberGenerator) -> void:
	# Reprocessed clean CC0 filler carries the far city. It stays
	# behind the authored avenue frontage, muted and adult scaled,
	# so KayKit and Kenney never become the toy face of the street.
	# One material per filler piece keeps the skyline at one draw
	# call per tower, with shadows off and a long visibility range.
	var skyline := [
		"Filler_SkyscraperA", "Filler_SkyscraperB",
		"Filler_SkyscraperC", "Filler_SkyscraperD",
		"Filler_SkyscraperE", "Filler_LowA", "Filler_WideA",
	]
	for side in [-1.0, 1.0]:
		for i in 15:
			var x: float = side * rng.randf_range(68.0, 106.0)
			var z := -195.0 + float(i) * 27.0 + rng.randf_range(-6.0, 6.0)
			var piece_name: String = skyline[
				(i + (3 if side > 0.0 else 0)) % skyline.size()]
			var piece := MF.city_kit_piece(city, piece_name,
				Vector3(x, 0.0, z), -side * PI * 0.5,
				rng.randf_range(0.82, 1.42), 470.0, false)
			if piece != null:
				piece.name = "SkylineFiller"
			else:
				var height := rng.randf_range(30.0, 78.0)
				var tower := MF.box_mat(city,
					Vector3(rng.randf_range(16.0, 26.0), height,
						rng.randf_range(16.0, 26.0)),
					Vector3(x, height * 0.5, z),
					RF.skyline_material())
				tower.cast_shadow = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				MF.apply_visibility(tower, 470.0)
		var backdrop := [
			"Filler_KayKitA", "Filler_LowB", "Filler_KayKitC",
			"Filler_WideB", "Filler_KayKitE", "Filler_LowF",
			"Filler_KayKitG", "Filler_LowD",
		]
		for i in 8:
			var z := -140.0 + float(i) * 40.0 + rng.randf_range(-5.0, 5.0)
			var piece := MF.city_kit_piece(city,
				backdrop[(i + (4 if side > 0.0 else 0)) % backdrop.size()],
				Vector3(side * 52.0, 0.0, z), -side * PI * 0.5,
				rng.randf_range(0.9, 1.18), 320.0, false)
			if piece != null:
				piece.name = "SideRoadBackdrop"
	# Water tower landmark over the south shelter district.
	MF.city_kit_piece(city, "WaterTower", Vector3(-30.0, 0.0, 150.0),
		PI * 0.25, 1.15, 320.0, true)
