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
	var ground := MF.box_mat(city, Vector3(460.0, 0.2, 460.0), Vector3(0.0, -0.11, 0.0),
		MF.material(EnvironmentData.URBAN_GROUND_COLOR, 0.98))
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MF.static_box(city, Vector3(460.0, 1.0, 460.0), Vector3(0.0, -0.51, 0.0))
	var asphalt := MF.material(EnvironmentData.ASPHALT_COLOR, 0.96)
	var asphalt_patch := MF.material(EnvironmentData.ASPHALT_PATCH_COLOR, 0.97)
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
		var road_surface := MF.box_mat(holder, Vector3(CityBuilder.ROAD_HALF * 2.0, 0.06, segment_length + 0.05),
			Vector3.ZERO, asphalt)
		road_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
					MF.material(EnvironmentData.SIDEWALK_COLOR, 0.95))
				MF.box(city, Vector3(62.0, 0.2, 0.4),
					Vector3(side * 40.0, 0.05, cross_z + edge * 7.15),
					EnvironmentData.CURB_COLOR, 0.9)
		var holder := Node3D.new()
		holder.name = "CrossRoad_" + String(cross["name"]).replace(" ", "")
		holder.position = Vector3(0.0, 0.01, cross_z)
		city.add_child(holder)
		var cross_surface := MF.box_mat(holder, Vector3(18.4, 0.06, 14.0), Vector3.ZERO, asphalt)
		cross_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var alley_mat := MF.material(Color(0.24, 0.24, 0.26), 0.98)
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
	var sidewalk_mat := MF.material(EnvironmentData.SIDEWALK_COLOR, 0.95)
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


static func build_plaza(city: Node3D, registry: Array = []) -> void:
	# Tiered fountain in a small park plaza: grass quadrants, stone paths,
	# flower beds, benches with legs and backs, animated water spray.
	var center := CityBuilder.PLAZA_POSITION
	var stone := MF.material(Color(0.58, 0.59, 0.58), 0.94)
	var grass := MF.material(Color(0.24, 0.52, 0.24), 0.96)
	var plaza := MF.cylinder(city, 11.2, 11.5, 0.18,
		center + Vector3(0.0, 0.05, 0.0), EnvironmentData.PLAZA_COLOR, 40)
	plaza.material_override = stone
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lawn := MF.box_mat(city, Vector3(6.4, 0.12, 6.4),
				center + Vector3(sx * 6.1, 0.13, sz * 6.1), grass)
			lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for path_size in [Vector3(3.2, 0.1, 22.4), Vector3(22.4, 0.1, 3.2)]:
		var path := MF.box_mat(city, path_size, center + Vector3(0.0, 0.16, 0.0), stone)
		path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fountain := Node3D.new()
	fountain.name = "CivicFountain"
	fountain.position = center
	city.add_child(fountain)
	var rim := MF.torus(fountain, 3.25, 3.62, Vector3(0.0, 0.78, 0.0),
		Color(0.62, 0.64, 0.66))
	rim.rotation.x = 0.0
	MF.cylinder(fountain, 3.35, 3.75, 0.82, Vector3(0.0, 0.42, 0.0),
		Color(0.52, 0.55, 0.58), 32)
	var water_mat := MF.unique_material(Color(0.18, 0.52, 0.82, 0.82), 0.18, 0.35)
	var water := MF.cylinder(fountain, 3.12, 3.12, 0.1, Vector3(0.0, 0.82, 0.0),
		Color(0.2, 0.55, 0.85), 32, 0.3)
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MF.cylinder(fountain, 0.34, 0.58, 1.65, Vector3(0.0, 1.55, 0.0),
		Color(0.58, 0.6, 0.62), 16)
	MF.cylinder(fountain, 1.35, 0.72, 0.42, Vector3(0.0, 2.48, 0.0),
		Color(0.6, 0.62, 0.64), 24)
	var upper_water := MF.cylinder(fountain, 1.18, 1.18, 0.08,
		Vector3(0.0, 2.68, 0.0), Color(0.25, 0.62, 0.9), 24, 0.35)
	upper_water.material_override = water_mat
	MF.cylinder(fountain, 0.16, 0.28, 0.95, Vector3(0.0, 3.05, 0.0),
		Color(0.62, 0.64, 0.66), 12)
	MF.sphere(fountain, 0.34, Vector3(0.0, 3.72, 0.0),
		Color(0.35, 0.72, 0.95), 0.7)
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var spout_pos := Vector3(sin(angle) * 2.55, 1.18, cos(angle) * 2.55)
		var arc := MF.cylinder(fountain, 0.035, 0.075, 1.55, spout_pos,
			Color(0.55, 0.82, 1.0, 0.72), 7, 0.55)
		arc.material_override = water_mat
		arc.rotation = Vector3(cos(angle) * 0.72, 0.0, -sin(angle) * 0.72)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spray := GPUParticles3D.new()
	spray.name = "FountainSpray"
	spray.amount = 110
	spray.lifetime = 0.85
	spray.local_coords = false
	spray.position = Vector3(0.0, 3.55, 0.0)
	spray.visibility_aabb = AABB(Vector3(-5, -4, -5), Vector3(10, 8, 10))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 24.0
	process.initial_velocity_min = 2.2
	process.initial_velocity_max = 3.4
	process.gravity = Vector3(0.0, -6.5, 0.0)
	process.scale_min = 0.035
	process.scale_max = 0.085
	process.color = Color(0.65, 0.88, 1.0, 0.75)
	spray.process_material = process
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.07
	drop_mesh.height = 0.14
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 4
	drop_mesh.material = water_mat
	spray.draw_pass_1 = drop_mesh
	fountain.add_child(spray)
	var fountain_collider := MF.static_cylinder(fountain, 3.72, 1.05,
		Vector3(0.0, 0.52, 0.0))
	registry.append({
		"id": "civic_fountain", "kind": "prop", "node": fountain,
		"collider": fountain_collider, "weight": 4.0, "hp": 240.0,
		"position": center, "radius": 4.0, "zone_id": "civic_plaza",
		"display_name": "Civic Fountain",
	})
	var flower_transforms: Array = []
	var flower_rng := RandomNumberGenerator.new()
	flower_rng.seed = 481516
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var bed_pos := center + Vector3(sx * 6.1, 0.28, sz * 6.1)
			MF.box(city, Vector3(4.6, 0.34, 1.15), bed_pos,
				Color(0.42, 0.3, 0.2), 0.92)
			MF.static_box(city, Vector3(4.6, 0.55, 1.15),
				bed_pos + Vector3(0.0, 0.1, 0.0))
			for i in 26:
				flower_transforms.append(Transform3D(Basis.IDENTITY,
					bed_pos + Vector3(flower_rng.randf_range(-2.05, 2.05),
						0.34, flower_rng.randf_range(-0.38, 0.38))))
	var flower_mesh := SphereMesh.new()
	flower_mesh.radius = 0.11
	flower_mesh.height = 0.22
	flower_mesh.radial_segments = 7
	flower_mesh.rings = 5
	flower_mesh.material = MF.material(Color(0.95, 0.42, 0.55), 0.75)
	MF.multimesh(city, flower_mesh, flower_transforms, false, 150.0)
	for i in 6:
		var angle := TAU * float(i) / 6.0 + 0.26
		var bench := Node3D.new()
		bench.position = center + Vector3(sin(angle) * 8.15, 0.0, cos(angle) * 8.15)
		bench.rotation.y = angle
		city.add_child(bench)
		for slat in 3:
			MF.box(bench, Vector3(2.25, 0.09, 0.16),
				Vector3(0.0, 0.52, -0.22 + float(slat) * 0.22),
				Color(0.48, 0.32, 0.19), 0.9)
		for back_slat in 2:
			var back := MF.box(bench, Vector3(2.25, 0.16, 0.08),
				Vector3(0.0, 0.82 + float(back_slat) * 0.28, 0.34),
				Color(0.48, 0.32, 0.19), 0.9)
			back.rotation.x = -0.12
		for leg_x in [-0.92, 0.92]:
			MF.box(bench, Vector3(0.12, 0.52, 0.58),
				Vector3(leg_x, 0.26, 0.0), Color(0.18, 0.2, 0.23), 0.6)
		MF.static_box(bench, Vector3(2.3, 0.95, 0.78), Vector3(0.0, 0.48, 0.05))
	for step in 4:
		MF.box(city, Vector3(1.1, 0.22, 12.0),
			Vector3(-9.5 - float(step) * 0.85, 0.12 + float(step) * 0.22,
				center.z), Color(0.5, 0.52, 0.55), 0.9)
	MF.box(city, Vector3(2.4, 0.24, 12.0), Vector3(-13.6, 1.0, center.z),
		Color(0.46, 0.48, 0.52), 0.9)
	MF.static_box(city, Vector3(5.6, 1.05, 12.0), Vector3(-11.8, 0.5, center.z))
	for i in 3:
		var pole_z := center.z - 5.0 + float(i) * 5.0
		MF.cylinder(city, 0.05, 0.07, 7.5, Vector3(-13.8, 4.8, pole_z),
			Color(0.62, 0.65, 0.7), 8)
		MF.static_cylinder(city, 0.16, 7.5, Vector3(-13.8, 3.75, pole_z))
		var flag := MF.box(city, Vector3(0.06, 1.1, 2.0),
			Vector3(-13.8, 7.9, pole_z + 1.0),
			[Color(0.2, 0.55, 0.9), Color(1.0, 0.72, 0.15),
				Color(0.3, 0.8, 0.45)][i], 0.8)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
