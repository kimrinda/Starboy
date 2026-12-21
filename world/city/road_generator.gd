class_name RoadGenerator
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")

static func build_ground(city: Node3D, registry: Array) -> void:
	# Urban concrete base, never a green field under the avenue.
	MF.box_mat(city, Vector3(420.0, 0.2, 420.0), Vector3(0.0, -0.11, 0.0),
		MF.textured_material("urban_ground", EnvironmentData.URBAN_GROUND_COLOR,
			Color(0.38, 0.4, 0.42), 0.98, 0.08, 0.4))
	MF.static_box(city, Vector3(420.0, 1.0, 420.0), Vector3(0.0, -0.51, 0.0))
	var asphalt := MF.textured_material("asphalt", EnvironmentData.ASPHALT_COLOR,
		Color(0.15, 0.16, 0.19), 0.96, 0.22, 0.3)
	var asphalt_patch := MF.textured_material("asphalt_patch",
		EnvironmentData.ASPHALT_PATCH_COLOR, Color(0.17, 0.18, 0.2), 0.97, 0.18, 0.4)
	# Asphalt avenue in destructible segments with crack and rubble overlays.
	var segment_count := 17
	var segment_length := CityBuilder.AVENUE_LENGTH / float(segment_count)
	for i in segment_count:
		var holder := Node3D.new()
		holder.name = "RoadSegment%d" % i
		holder.position = Vector3(0.0, 0.0,
			-CityBuilder.AVENUE_LENGTH * 0.5 + segment_length * (float(i) + 0.5))
		city.add_child(holder)
		MF.box_mat(holder, Vector3(CityBuilder.ROAD_HALF * 2.0, 0.06, segment_length + 0.05),
			Vector3.ZERO, asphalt)
		var crack_rng := RandomNumberGenerator.new()
		crack_rng.seed = 7700 + i * 31
		# Worn repair patches and tar seams break up the asphalt.
		for c in 3:
			var patch := MF.box_mat(holder,
				Vector3(crack_rng.randf_range(1.6, 3.2), 0.02,
					crack_rng.randf_range(2.0, 3.6)),
				Vector3(crack_rng.randf_range(-6.0, 6.0), 0.04,
					crack_rng.randf_range(-segment_length * 0.4,
						segment_length * 0.4)), asphalt_patch)
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cracks := Node3D.new()
		cracks.name = "Cracks"
		cracks.visible = false
		holder.add_child(cracks)
		for c in 7:
			var crack := MF.box(cracks,
				Vector3(crack_rng.randf_range(1.6, 4.2), 0.035, 0.22),
				Vector3(crack_rng.randf_range(-6.5, 6.5), 0.055,
					crack_rng.randf_range(-segment_length * 0.42, segment_length * 0.42)),
				Color(0.03, 0.03, 0.035), 1.0)
			crack.rotation.y = crack_rng.randf_range(-1.2, 1.2)
		var rubble := Node3D.new()
		rubble.name = "Rubble"
		rubble.visible = false
		holder.add_child(rubble)
		for c in 6:
			var chunk := MF.box(rubble,
				Vector3(crack_rng.randf_range(0.7, 1.7), crack_rng.randf_range(0.25, 0.7),
					crack_rng.randf_range(0.7, 1.5)),
				Vector3(crack_rng.randf_range(-7.0, 7.0), 0.25,
					crack_rng.randf_range(-segment_length * 0.4, segment_length * 0.4)),
				Color(0.3, 0.3, 0.31), 1.0)
			chunk.rotation.y = crack_rng.randf_range(0.0, TAU)
			chunk.rotation.z = crack_rng.randf_range(-0.3, 0.3)
		registry.append({
			"id": "road_%d" % i, "kind": "road", "node": holder,
			"weight": 8.0, "hp": 260.0, "position": holder.position,
			"radius": segment_length * 0.55,
		})
	# Sidewalks with expansion joints, curbs and gutter drains.
	var sidewalk_mat := MF.textured_material("sidewalk", EnvironmentData.SIDEWALK_COLOR,
		Color(0.48, 0.49, 0.51), 0.95, 0.28, 0.32)
	var joints: Array = []
	var drains: Array = []
	for side in [-1.0, 1.0]:
		MF.box_mat(city, Vector3(6.4, 0.14, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 12.2, 0.03, 0.0), sidewalk_mat)
		MF.box(city, Vector3(0.4, 0.2, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 9.15, 0.05, 0.0), EnvironmentData.CURB_COLOR, 0.9)
		# Dark gutter strip between asphalt and curb.
		MF.box(city, Vector3(0.7, 0.03, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 8.6, 0.035, 0.0), Color(0.11, 0.115, 0.13), 0.97)
		var z := -CityBuilder.AVENUE_LENGTH * 0.5
		while z < CityBuilder.AVENUE_LENGTH * 0.5:
			joints.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 12.2, 0.105, z)))
			z += 4.0
		z = -160.0
		while z <= 160.0:
			drains.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 8.55, 0.055, z)))
			z += 20.0
	MF.multimesh(city, MF.box_mesh(Vector3(6.4, 0.015, 0.09),
		Color(0.34, 0.35, 0.37)), joints)
	MF.multimesh(city, MF.box_mesh(Vector3(0.62, 0.03, 1.1),
		Color(0.07, 0.075, 0.085)), drains)
	# Manholes: dark iron discs with a lighter rim ring.
	var manhole_rng := RandomNumberGenerator.new()
	manhole_rng.seed = 4242
	for i in 14:
		var pos := Vector3(manhole_rng.randf_range(-6.5, 6.5), 0.045,
			-155.0 + float(i) * 23.0 + manhole_rng.randf_range(-5.0, 5.0))
		var disc := MF.cylinder(city, 0.55, 0.55, 0.03, pos,
			Color(0.16, 0.17, 0.19), 18)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rim := MF.torus(city, 0.44, 0.56, pos + Vector3(0, 0.012, 0),
			Color(0.3, 0.31, 0.34))
		rim.rotation.x = PI * 0.5
		rim.scale = Vector3(1.0, 1.0, 0.3)
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Lane dashes, edge lines, double yellow center, crosswalks, stop lines.
	var dashes: Array = []
	for lane_x in [-4.5, 4.5]:
		var z := -CityBuilder.AVENUE_LENGTH * 0.5
		while z < CityBuilder.AVENUE_LENGTH * 0.5:
			dashes.append(Transform3D(Basis.IDENTITY, Vector3(lane_x, 0.045, z)))
			z += 6.0
	MF.multimesh(city, MF.box_mesh(Vector3(0.28, 0.02, 2.6),
		EnvironmentData.ROAD_MARKING_WHITE), dashes)
	for edge_x in [-8.15, 8.15]:
		MF.box(city, Vector3(0.22, 0.02, CityBuilder.AVENUE_LENGTH),
			Vector3(edge_x, 0.04, 0.0), EnvironmentData.ROAD_MARKING_WHITE, 0.9)
	for offset in [-0.35, 0.35]:
		MF.box(city, Vector3(0.22, 0.02, CityBuilder.AVENUE_LENGTH),
			Vector3(offset, 0.04, 0.0), EnvironmentData.ROAD_MARKING_YELLOW, 0.9)
	var stripes: Array = []
	for cross_z in CityBuilder.CROSSWALKS:
		for i in 7:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(-7.5 + float(i) * 2.5, 0.045, float(cross_z))))
		# Stop lines before each crosswalk.
		for stop_side in [-1.0, 1.0]:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(stop_side * 4.5, 0.045, float(cross_z) + stop_side * 3.4)))
	MF.multimesh(city, MF.box_mesh(Vector3(1.5, 0.02, 3.4),
		EnvironmentData.ROAD_MARKING_WHITE), stripes)

static func build_plaza(city: Node3D) -> void:
	# Paved stone plaza with benches and a fountain. Scenery the monster
	# can cross, not an objective to defend.
	var plaza := MF.cylinder(city, 10.5, 10.5, 0.16,
		CityBuilder.PLAZA_POSITION + Vector3(0.0, 0.06, 0.0), EnvironmentData.PLAZA_COLOR, 36)
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var basin := MF.cylinder(city, 3.2, 3.6, 0.7,
		CityBuilder.PLAZA_POSITION + Vector3(0.0, 0.35, 0.0), Color(0.5, 0.53, 0.57), 24)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.cylinder(city, 2.9, 2.9, 0.12,
		CityBuilder.PLAZA_POSITION + Vector3(0.0, 0.72, 0.0),
		Color(0.3, 0.58, 0.82), 24, 0.25)
	MF.cylinder(city, 0.28, 0.45, 1.8,
		CityBuilder.PLAZA_POSITION + Vector3(0.0, 1.4, 0.0), Color(0.52, 0.55, 0.59), 12)
	MF.sphere(city, 0.42, CityBuilder.PLAZA_POSITION + Vector3(0.0, 2.55, 0.0),
		Color(0.45, 0.72, 0.92), 0.4)
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var bench_pos := CityBuilder.PLAZA_POSITION + Vector3(sin(angle) * 7.6, 0.45,
			cos(angle) * 7.6)
		var bench := MF.box(city, Vector3(2.2, 0.14, 0.6), bench_pos,
			Color(0.45, 0.32, 0.2), 0.9)
		bench.rotation.y = angle
		var back := MF.box(city, Vector3(2.2, 0.55, 0.12),
			bench_pos + Vector3(sin(angle) * 0.3, 0.35, cos(angle) * 0.3),
			Color(0.45, 0.32, 0.2), 0.9)
		back.rotation.y = angle
