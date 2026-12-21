class_name RoadGenerator
extends RefCounted
## Ground, avenue, cross streets, side road, alleys and plaza.
## The avenue stays destructible in segments. Cross streets at Station
## Row, Market Street, Civic Avenue and Care Street open the corridor
## into districts, with a parallel east side road and west service lane
## so traffic and civilians can loop instead of vanishing at the ends.

const MF := preload("res://factories/mesh_factory.gd")


static func build_ground(city: Node3D, registry: Array) -> void:
	# Urban concrete base, never a green field under the avenue.
	MF.box_mat(city, Vector3(460.0, 0.2, 460.0), Vector3(0.0, -0.11, 0.0),
		MF.textured_material("urban_ground", EnvironmentData.URBAN_GROUND_COLOR,
			Color(0.38, 0.4, 0.42), 0.98, 0.08, 0.4))
	MF.static_box(city, Vector3(460.0, 1.0, 460.0), Vector3(0.0, -0.51, 0.0))
	var asphalt := MF.textured_material("asphalt", EnvironmentData.ASPHALT_COLOR,
		Color(0.15, 0.16, 0.19), 0.96, 0.22, 0.3)
	var asphalt_patch := MF.textured_material("asphalt_patch",
		EnvironmentData.ASPHALT_PATCH_COLOR, Color(0.17, 0.18, 0.2), 0.97, 0.18, 0.4)
	_build_avenue(city, registry, asphalt, asphalt_patch)
	_build_cross_streets(city, registry, asphalt)
	_build_side_roads(city, asphalt)
	_build_alleys(city)
	_build_sidewalks_and_markings(city)


static func _build_avenue(city: Node3D, registry: Array,
		asphalt: Material, asphalt_patch: Material) -> void:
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
		var crack_xf: Array = []
		for c in 6:
			var size := Vector3(crack_rng.randf_range(1.6, 4.2), 0.035, 0.22)
			crack_xf.append(Transform3D(
				Basis(Vector3.UP, crack_rng.randf_range(-1.2, 1.2)).scaled(size),
				Vector3(crack_rng.randf_range(-6.5, 6.5), 0.055,
					crack_rng.randf_range(-segment_length * 0.42,
						segment_length * 0.42))))
		MF.multimesh(cracks, MF.box_mesh(Vector3.ONE,
			Color(0.03, 0.03, 0.035)), crack_xf, false, 200.0)
		var rubble := Node3D.new()
		rubble.name = "Rubble"
		rubble.visible = false
		holder.add_child(rubble)
		var rubble_xf: Array = []
		for c in 5:
			var size := Vector3(crack_rng.randf_range(0.7, 1.7),
				crack_rng.randf_range(0.25, 0.7),
				crack_rng.randf_range(0.7, 1.5))
			rubble_xf.append(Transform3D(
				Basis.from_euler(Vector3(0, crack_rng.randf_range(0.0, TAU),
					crack_rng.randf_range(-0.3, 0.3))).scaled(size),
				Vector3(crack_rng.randf_range(-7.0, 7.0), 0.25,
					crack_rng.randf_range(-segment_length * 0.4,
						segment_length * 0.4))))
		MF.multimesh(rubble, MF.box_mesh(Vector3.ONE, Color(0.3, 0.3, 0.31)),
			rubble_xf, true, 200.0)
		var zone := EnvironmentData.zone_at_z(holder.position.z)
		registry.append({
			"id": "road_%d" % i, "kind": "road", "node": holder,
			"weight": 8.0, "hp": 260.0, "position": holder.position,
			"radius": segment_length * 0.55,
			"zone_id": String(zone["id"]),
		})


static func _build_cross_streets(city: Node3D, registry: Array,
		asphalt: Material) -> void:
	# Four named cross streets. The centre piece of each is destructible
	# so a monster crossing an intersection still tears up the road.
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for side in [-1.0, 1.0]:
			var strip := MF.box_mat(city, Vector3(62.0, 0.055, 14.0),
				Vector3(side * 40.0, 0.005, cross_z), asphalt)
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Cross street sidewalks and curbs.
			for edge in [-1.0, 1.0]:
				MF.box_mat(city, Vector3(62.0, 0.13, 3.2),
					Vector3(side * 40.0, 0.03, cross_z + edge * 8.6),
					MF.textured_material("sidewalk", EnvironmentData.SIDEWALK_COLOR,
						Color(0.48, 0.49, 0.51), 0.95, 0.28, 0.32))
				MF.box(city, Vector3(62.0, 0.2, 0.4),
					Vector3(side * 40.0, 0.05, cross_z + edge * 7.15),
					EnvironmentData.CURB_COLOR, 0.9)
		var holder := Node3D.new()
		holder.name = "CrossRoad_" + String(cross["name"]).replace(" ", "")
		holder.position = Vector3(0.0, 0.01, cross_z)
		city.add_child(holder)
		MF.box_mat(holder, Vector3(18.4, 0.06, 14.0), Vector3.ZERO, asphalt)
		var cracks := Node3D.new()
		cracks.name = "Cracks"
		cracks.visible = false
		holder.add_child(cracks)
		var rubble := Node3D.new()
		rubble.name = "Rubble"
		rubble.visible = false
		holder.add_child(rubble)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(cross_z * 13.0) + 9000
		var crack_xf: Array = []
		for c in 6:
			var size := Vector3(rng.randf_range(1.8, 4.5), 0.035, 0.24)
			crack_xf.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(-1.2, 1.2)).scaled(size),
				Vector3(rng.randf_range(-7.0, 7.0), 0.05,
					rng.randf_range(-5.5, 5.5))))
		MF.multimesh(cracks, MF.box_mesh(Vector3.ONE,
			Color(0.03, 0.03, 0.035)), crack_xf, false, 200.0)
		var rubble_xf: Array = []
		for c in 5:
			var size := Vector3(rng.randf_range(0.8, 1.8),
				rng.randf_range(0.3, 0.8), rng.randf_range(0.8, 1.6))
			rubble_xf.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(size),
				Vector3(rng.randf_range(-7.0, 7.0), 0.28,
					rng.randf_range(-5.5, 5.5))))
		MF.multimesh(rubble, MF.box_mesh(Vector3.ONE, Color(0.3, 0.3, 0.31)),
			rubble_xf, true, 200.0)
		registry.append({
			"id": "cross_road_%d" % int(cross_z), "kind": "road",
			"node": holder, "weight": 6.0, "hp": 240.0,
			"position": holder.position, "radius": 9.0,
			"zone_id": String(cross["zone_id"]),
			"display_name": String(cross["name"]),
		})


static func _build_side_roads(city: Node3D, asphalt: Material) -> void:
	# East side road carries the traffic loop. West service lane is
	# narrower and reads as a back street behind the west buildings.
	var east := MF.box_mat(city, Vector3(11.0, 0.055, 340.0),
		Vector3(38.0, 0.005, 0.0), asphalt)
	east.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var west := MF.box_mat(city, Vector3(7.0, 0.055, 340.0),
		Vector3(-36.5, 0.005, 0.0), asphalt)
	west.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [32.2, 43.8, -39.8, -33.2]:
		MF.box(city, Vector3(0.35, 0.18, 340.0), Vector3(x, 0.05, 0.0),
			EnvironmentData.CURB_COLOR, 0.9)
	# Side road lane dashes as one MultiMesh batch.
	var dashes: Array = []
	var z := -166.0
	while z < 166.0:
		dashes.append(Transform3D(Basis.IDENTITY, Vector3(38.0, 0.045, z)))
		dashes.append(Transform3D(Basis.IDENTITY, Vector3(-36.5, 0.045, z + 3.0)))
		z += 7.0
	MF.multimesh(city, MF.box_mesh(Vector3(0.26, 0.02, 2.6),
		EnvironmentData.ROAD_MARKING_WHITE), dashes, false, 220.0)


static func _build_alleys(city: Node3D) -> void:
	# Alley floors run from the avenue sidewalk to the side roads, so a
	# rescue route through an alley is walkable end to end.
	var alley_mat := MF.textured_material("alley_floor",
		Color(0.24, 0.24, 0.26), Color(0.32, 0.32, 0.34), 0.98, 0.3, 0.45)
	for alley in EnvironmentData.ALLEYS:
		var side := float(alley["side"])
		var floor := MF.box_mat(city, Vector3(24.0, 0.09, 4.6),
			Vector3(side * 26.5, 0.02, float(alley["z"])), alley_mat)
		floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for edge in [-1.0, 1.0]:
			MF.box(city, Vector3(24.0, 0.16, 0.3),
				Vector3(side * 26.5, 0.06, float(alley["z"]) + edge * 2.45),
				Color(0.42, 0.43, 0.45), 0.9)


static func _build_sidewalks_and_markings(city: Node3D) -> void:
	var sidewalk_mat := MF.textured_material("sidewalk", EnvironmentData.SIDEWALK_COLOR,
		Color(0.48, 0.49, 0.51), 0.95, 0.28, 0.32)
	var joints: Array = []
	var drains: Array = []
	for side in [-1.0, 1.0]:
		MF.box_mat(city, Vector3(6.4, 0.14, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 12.2, 0.03, 0.0), sidewalk_mat)
		MF.box(city, Vector3(0.4, 0.2, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 9.15, 0.05, 0.0), EnvironmentData.CURB_COLOR, 0.9)
		MF.box(city, Vector3(0.7, 0.03, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 8.6, 0.035, 0.0), Color(0.11, 0.115, 0.13), 0.97)
		# Parking lane paint where parked cars sit.
		MF.box(city, Vector3(0.18, 0.02, CityBuilder.AVENUE_LENGTH),
			Vector3(side * 6.1, 0.04, 0.0), EnvironmentData.ROAD_MARKING_WHITE, 0.9)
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
		Color(0.34, 0.35, 0.37)), joints, false, 200.0)
	MF.multimesh(city, MF.box_mesh(Vector3(0.62, 0.03, 1.1),
		Color(0.07, 0.075, 0.085)), drains, false, 160.0)
	# Manholes.
	var manhole_rng := RandomNumberGenerator.new()
	manhole_rng.seed = 4242
	for i in 14:
		var pos := Vector3(manhole_rng.randf_range(-6.5, 6.5), 0.045,
			-155.0 + float(i) * 23.0 + manhole_rng.randf_range(-5.0, 5.0))
		var disc := MF.cylinder(city, 0.55, 0.55, 0.03, pos,
			Color(0.16, 0.17, 0.19), 18)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Avenue lane dashes, edge lines and double yellow centre.
	var dashes: Array = []
	for lane_x in [-4.5, 4.5]:
		var z := -CityBuilder.AVENUE_LENGTH * 0.5
		while z < CityBuilder.AVENUE_LENGTH * 0.5:
			dashes.append(Transform3D(Basis.IDENTITY, Vector3(lane_x, 0.045, z)))
			z += 6.0
	# Cross street lane dashes, rotated to run along X.
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for lane_offset in [-4.5, 4.5]:
			var x := -68.0
			while x < 68.0:
				if absf(x) > 10.0:
					dashes.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
						Vector3(x, 0.045, cross_z + lane_offset)))
				x += 6.0
		for offset in [-0.35, 0.35]:
			MF.box(city, Vector3(136.0, 0.02, 0.22),
				Vector3(0.0, 0.04, cross_z + offset),
				EnvironmentData.ROAD_MARKING_YELLOW, 0.9)
	MF.multimesh(city, MF.box_mesh(Vector3(0.28, 0.02, 2.6),
		EnvironmentData.ROAD_MARKING_WHITE), dashes, false, 240.0)
	for edge_x in [-8.15, 8.15]:
		MF.box(city, Vector3(0.22, 0.02, CityBuilder.AVENUE_LENGTH),
			Vector3(edge_x, 0.04, 0.0), EnvironmentData.ROAD_MARKING_WHITE, 0.9)
	for offset in [-0.35, 0.35]:
		MF.box(city, Vector3(0.22, 0.02, CityBuilder.AVENUE_LENGTH),
			Vector3(offset, 0.04, 0.0), EnvironmentData.ROAD_MARKING_YELLOW, 0.9)
	# Crosswalks across the avenue and across each cross street, plus
	# stop lines. One MultiMesh batch for every stripe in the city.
	var stripes: Array = []
	for cross_z in CityBuilder.CROSSWALKS:
		for i in 7:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(-7.5 + float(i) * 2.5, 0.045, float(cross_z))))
		for stop_side in [-1.0, 1.0]:
			stripes.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(stop_side * 4.5, 0.045,
					float(cross_z) + stop_side * 9.2)))
		# Crossings over the cross street itself, on both avenue sides.
		for side in [-1.0, 1.0]:
			for i in 6:
				stripes.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
					Vector3(side * 12.4, 0.045,
						float(cross_z) - 6.25 + float(i) * 2.5)))
	MF.multimesh(city, MF.box_mesh(Vector3(1.5, 0.02, 3.4),
		EnvironmentData.ROAD_MARKING_WHITE), stripes, false, 220.0)


static func build_plaza(city: Node3D) -> void:
	# Paved stone plaza with benches and a fountain. Scenery the monster
	# can cross, not an objective to defend. Civic steps and flag poles
	# on the west edge face Civic Hall and mark the calm vista space.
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
	# Civic steps up to a viewing terrace on the plaza west edge.
	for step in 4:
		MF.box(city, Vector3(1.1, 0.22, 12.0),
			Vector3(-9.5 - float(step) * 0.85, 0.12 + float(step) * 0.22,
				CityBuilder.PLAZA_POSITION.z),
			Color(0.5, 0.52, 0.55), 0.9)
	MF.box(city, Vector3(2.4, 0.24, 12.0),
		Vector3(-13.6, 1.0, CityBuilder.PLAZA_POSITION.z),
		Color(0.46, 0.48, 0.52), 0.9)
	MF.static_box(city, Vector3(5.6, 1.05, 12.0),
		Vector3(-11.8, 0.5, CityBuilder.PLAZA_POSITION.z))
	for i in 3:
		var pole_z := CityBuilder.PLAZA_POSITION.z - 5.0 + float(i) * 5.0
		MF.cylinder(city, 0.05, 0.07, 7.5, Vector3(-13.8, 4.8, pole_z),
			Color(0.62, 0.65, 0.7), 8)
		var flag := MF.box(city, Vector3(0.06, 1.1, 2.0),
			Vector3(-13.8, 7.9, pole_z + 1.0),
			[Color(0.2, 0.55, 0.9), Color(1.0, 0.72, 0.15),
				Color(0.3, 0.8, 0.45)][i], 0.8)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
