class_name CityBuilder
extends RefCounted

const MF := preload("res://scripts/mesh_factory.gd")
## Builds the modern avenue: road segments, sidewalks, building blocks,
## lamps, trees and signs. Every building, road segment and tree is
## registered as a destructible with a holder node, hidden crack and
## rubble overlays, and a weight, so the monster and weapon splash can
## damage the city piece by piece. Lamps and trees are also reported as
## steering obstacles for NPCs.

const ROAD_HALF := 9.0
const AVENUE_LENGTH := 340.0
const PLAZA_POSITION := Vector3(0.0, 0.0, 48.0)
const MONSTER_SPAWN := Vector3(0.0, 0.0, -152.0)
const PLAYER_SPAWN := Vector3(0.0, 0.2, 64.0)
const MAX_WINDOW_INSTANCES := 1400

const BUILDING_COLORS: Array = [
	Color(0.78, 0.72, 0.66), Color(0.62, 0.68, 0.76), Color(0.82, 0.62, 0.52),
	Color(0.55, 0.62, 0.58), Color(0.76, 0.68, 0.78), Color(0.68, 0.74, 0.82),
	Color(0.85, 0.76, 0.6), Color(0.6, 0.58, 0.66),
]
const SIGN_TEXTS: Array = [
	"STARBOY CITY", "RAMEN", "ARCADE", "HOTEL NOVA", "BOOKS", "CAFE MOON",
	"TOYS", "MART 24", "CINEMA", "BAKERY", "GYM", "PHARMACY", "SUSHI GO",
	"GAME ON",
]
const SIGN_COLORS: Array = [
	Color(1.0, 0.45, 0.3), Color(0.3, 0.85, 1.0), Color(1.0, 0.8, 0.25),
	Color(0.55, 1.0, 0.6), Color(1.0, 0.5, 0.85), Color(0.6, 0.65, 1.0),
]


static func build(parent: Node3D) -> Dictionary:
	var city := Node3D.new()
	city.name = "City"
	parent.add_child(city)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221

	var registry: Array = []
	var obstacles: Array = []
	_build_ground(city, registry)
	var window_transforms: Array = []
	_build_buildings(city, rng, window_transforms, registry)
	_build_skyline(city, rng)
	_build_street_props(city, rng, registry, obstacles)
	_build_plaza(city)

	if window_transforms.size() > MAX_WINDOW_INSTANCES:
		window_transforms.resize(MAX_WINDOW_INSTANCES)
	var window_mesh := MF.box_mesh(Vector3(1.25, 1.7, 0.12),
		Color(0.75, 0.88, 1.0), 0.55)
	MF.multimesh(city, window_mesh, window_transforms)

	# Optional authored city kit: extra backdrop towers when the GLB exists.
	# Missing file simply means the procedural skyline carries the scene.
	for side in [-1.0, 1.0]:
		for i in 2:
			var holder := Node3D.new()
			holder.position = Vector3(side * 46.0, 0.0, -70.0 + float(i) * 130.0)
			holder.rotation.y = -side * PI * 0.5
			city.add_child(holder)
			MF.try_load_glb(holder, "res://assets/models/city_kit.glb", 30.0)

	return {
		"plaza_position": PLAZA_POSITION,
		"root": city,
		"destructibles": registry,
		"obstacles": obstacles,
		"crosswalks": [-90.0, -30.0, 30.0, 90.0],
	}


static func _build_ground(city: Node3D, registry: Array) -> void:
	# Base ground and one big collider so the player can roam the avenue.
	MF.box(city, Vector3(420.0, 0.2, 420.0), Vector3(0.0, -0.11, 0.0),
		Color(0.42, 0.5, 0.42))
	MF.static_box(city, Vector3(420.0, 1.0, 420.0), Vector3(0.0, -0.51, 0.0))
	# Asphalt avenue in destructible segments with hidden crack overlays.
	var segment_count := 17
	var segment_length := AVENUE_LENGTH / float(segment_count)
	for i in segment_count:
		var holder := Node3D.new()
		holder.name = "RoadSegment%d" % i
		holder.position = Vector3(0.0, 0.0,
			-AVENUE_LENGTH * 0.5 + segment_length * (float(i) + 0.5))
		city.add_child(holder)
		MF.box(holder, Vector3(ROAD_HALF * 2.0, 0.06, segment_length + 0.05),
			Vector3.ZERO, Color(0.16, 0.17, 0.2), 0.95)
		var cracks := Node3D.new()
		cracks.name = "Cracks"
		cracks.visible = false
		holder.add_child(cracks)
		var crack_rng := RandomNumberGenerator.new()
		crack_rng.seed = 7700 + i * 31
		for c in 7:
			var crack := MF.box(cracks,
				Vector3(crack_rng.randf_range(1.6, 4.2), 0.035, 0.22),
				Vector3(crack_rng.randf_range(-6.5, 6.5), 0.055,
					crack_rng.randf_range(-segment_length * 0.42, segment_length * 0.42)),
				Color(0.05, 0.05, 0.06), 1.0)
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
				Color(0.32, 0.31, 0.3), 1.0)
			chunk.rotation.y = crack_rng.randf_range(0.0, TAU)
			chunk.rotation.z = crack_rng.randf_range(-0.3, 0.3)
		registry.append({
			"id": "road_%d" % i, "kind": "road", "node": holder,
			"weight": 8.0, "hp": 260.0, "position": holder.position,
			"radius": segment_length * 0.55,
		})
	# Sidewalks.
	for side in [-1.0, 1.0]:
		MF.box(city, Vector3(6.4, 0.14, AVENUE_LENGTH),
			Vector3(side * 12.2, 0.03, 0.0), Color(0.62, 0.63, 0.65), 0.95)
		MF.box(city, Vector3(0.35, 0.18, AVENUE_LENGTH),
			Vector3(side * 9.1, 0.04, 0.0), Color(0.85, 0.82, 0.7), 0.9)
	# Lane dashes and crosswalks as single MultiMesh batches.
	var dashes: Array = []
	for lane_x in [-4.5, 4.5]:
		var z := -AVENUE_LENGTH * 0.5
		while z < AVENUE_LENGTH * 0.5:
			dashes.append(Transform3D(Basis.IDENTITY, Vector3(lane_x, 0.045, z)))
			z += 6.0
	MF.multimesh(city,
		MF.box_mesh(Vector3(0.28, 0.02, 2.6), Color(0.95, 0.93, 0.85)), dashes)
	var stripes: Array = []
	for cross_z in [-90.0, -30.0, 30.0, 90.0]:
		for i in 7:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(-7.5 + float(i) * 2.5, 0.045, cross_z)))
	MF.multimesh(city,
		MF.box_mesh(Vector3(1.5, 0.02, 3.4), Color(0.92, 0.92, 0.9)), stripes)
	# Double yellow center line.
	for offset in [-0.35, 0.35]:
		MF.box(city, Vector3(0.22, 0.02, AVENUE_LENGTH),
			Vector3(offset, 0.04, 0.0), Color(0.95, 0.75, 0.2), 0.9)


static func _build_buildings(city: Node3D, rng: RandomNumberGenerator,
		window_transforms: Array, registry: Array) -> void:
	var block_z: Array = [-140.0, -105.0, -70.0, -35.0, 0.0, 35.0, 70.0, 105.0, 140.0]
	var sign_index := 0
	var building_index := 0
	for side in [-1.0, 1.0]:
		for block in block_z.size():
			var zc: float = block_z[block]
			# Two towers per block with a small alley gap.
			for half in [-1.0, 1.0]:
				var height := rng.randf_range(17.0, 42.0)
				var depth := rng.randf_range(12.0, 16.0)
				var width := 15.0
				var cx: float = side * (15.6 + depth * 0.5)
				var cz: float = zc + half * 8.6
				var color: Color = BUILDING_COLORS[rng.randi() % BUILDING_COLORS.size()].darkened(0.28)
				# Holder at street level so damage can tilt, sink and
				# collapse the whole tower as one piece.
				var holder := Node3D.new()
				holder.name = "Building%d" % building_index
				holder.position = Vector3(cx, 0.0, cz)
				city.add_child(holder)
				var tower := MF.box(holder, Vector3(depth, height, width),
					Vector3(0.0, height * 0.5, 0.0), color, 0.9)
				tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var collider := MF.static_box(city, Vector3(depth, height, width),
					Vector3(cx, height * 0.5, cz))
				# Roof cap, parapet and rooftop clutter.
				MF.box(holder, Vector3(depth + 0.5, 0.7, width + 0.5),
					Vector3(0.0, height + 0.3, 0.0), color.darkened(0.25), 0.95)
				MF.box(holder, Vector3(2.4, 1.4, 3.0),
					Vector3(rng.randf_range(-2.0, 2.0), height + 1.3,
						rng.randf_range(-4.0, 4.0)), Color(0.55, 0.57, 0.6), 0.9)
				if rng.randf() < 0.4:
					MF.cylinder(holder, 0.06, 0.1, 6.0,
						Vector3(0.0, height + 3.6, 0.0), Color(0.3, 0.3, 0.34), 6)
					MF.sphere(holder, 0.22, Vector3(0.0, height + 6.6, 0.0),
						Color(1.0, 0.25, 0.2), 1.6)
				# Window grid on the avenue-facing wall.
				var face_x: float = side * 15.45
				var rows := int((height - 5.0) / 3.1)
				for row in rows:
					for col in 4:
						if rng.randf() < 0.18:
							continue
						var wy := 5.2 + float(row) * 3.1
						var wz: float = cz - 5.4 + float(col) * 3.6
						var basis := Basis(Vector3.UP, PI * 0.5)
						window_transforms.append(Transform3D(basis, Vector3(face_x, wy, wz)))
				# Storefront glass, awning and a lit sign at street level.
				var front: float = -side * (depth * 0.5)
				MF.box(holder, Vector3(0.3, 3.4, width - 3.0),
					Vector3(front - side * 0.1, 1.8, 0.0),
					Color(0.35, 0.65, 0.8), 0.25, 0.35)
				var sign_color: Color = SIGN_COLORS[sign_index % SIGN_COLORS.size()]
				var awning := MF.box(holder, Vector3(2.2, 0.18, width - 4.0),
					Vector3(front - side * 1.0, 3.9, 0.0),
					sign_color.darkened(0.15), 0.8)
				awning.rotation.z = side * 0.22
				MF.box(holder, Vector3(0.35, 1.5, width - 5.0),
					Vector3(front - side * 0.15, 5.0, 0.0), sign_color, 0.5, 1.1)
				var label := Label3D.new()
				label.text = SIGN_TEXTS[sign_index % SIGN_TEXTS.size()]
				label.font_size = 128
				label.pixel_size = 0.008
				label.modulate = Color.WHITE
				label.outline_size = 10
				label.position = Vector3(front - side * 0.45, 5.0, 0.0)
				label.rotation.y = -side * PI * 0.5
				holder.add_child(label)
				sign_index += 1
				# Hidden damage overlays: facade cracks, scorch panels and
				# a rubble pile at the base, revealed as damage grows.
				var cracks := Node3D.new()
				cracks.name = "Cracks"
				cracks.visible = false
				holder.add_child(cracks)
				for c in 9:
					var crack := MF.box(cracks,
						Vector3(0.14, rng.randf_range(2.5, 7.0), 0.3),
						Vector3(front - side * 0.22,
							rng.randf_range(3.0, height * 0.85),
							rng.randf_range(-width * 0.4, width * 0.4)),
						Color(0.08, 0.07, 0.07), 1.0)
					crack.rotation.x = rng.randf_range(-0.5, 0.5)
				for c in 4:
					MF.box(cracks, Vector3(0.12, rng.randf_range(2.0, 4.5),
						rng.randf_range(1.5, 3.0)),
						Vector3(front - side * 0.2, rng.randf_range(2.5, 9.0),
							rng.randf_range(-width * 0.35, width * 0.35)),
						Color(0.12, 0.1, 0.09), 1.0)
				var rubble := Node3D.new()
				rubble.name = "Rubble"
				rubble.visible = false
				holder.add_child(rubble)
				for c in 10:
					var chunk := MF.box(rubble,
						Vector3(rng.randf_range(1.0, 2.6), rng.randf_range(0.5, 1.6),
							rng.randf_range(1.0, 2.4)),
						Vector3(front - side * rng.randf_range(0.5, 3.2),
							rng.randf_range(0.3, 1.0),
							rng.randf_range(-width * 0.45, width * 0.45)),
						color.darkened(0.45), 1.0)
					chunk.rotation.y = rng.randf_range(0.0, TAU)
					chunk.rotation.z = rng.randf_range(-0.35, 0.35)
				registry.append({
					"id": "building_%d" % building_index, "kind": "building",
					"node": holder, "collider": collider, "weight": 30.0,
					"hp": 900.0 + height * 18.0,
					"position": Vector3(side * 15.6, 0.0, cz),
					"center": Vector3(cx, height * 0.45, cz),
					"radius": 9.0, "height": height, "side": side,
				})
				building_index += 1


static func _build_skyline(city: Node3D, rng: RandomNumberGenerator) -> void:
	# Far silhouette towers so the avenue feels like a real downtown.
	for side in [-1.0, 1.0]:
		for i in 16:
			var height := rng.randf_range(30.0, 75.0)
			var x: float = side * rng.randf_range(58.0, 95.0)
			var z := -190.0 + float(i) * 25.0 + rng.randf_range(-6.0, 6.0)
			var shade := rng.randf_range(0.45, 0.68)
			MF.box(city, Vector3(rng.randf_range(16.0, 26.0), height,
				rng.randf_range(16.0, 26.0)), Vector3(x, height * 0.5, z),
				Color(shade * 0.9, shade * 0.97, shade * 1.1), 0.95)


static func _build_street_props(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, obstacles: Array) -> void:
	var lamp_poles: Array = []
	var lamp_heads: Array = []
	var cones: Array = []
	var z := -160.0
	var flip := 1.0
	var tree_index := 0
	while z <= 160.0:
		for side in [-1.0, 1.0]:
			lamp_poles.append(Transform3D(Basis.IDENTITY, Vector3(side * 10.1, 3.4, z)))
			lamp_heads.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 9.4, 6.9, z)))
			obstacles.append({"position": Vector3(side * 10.1, 0.0, z), "radius": 0.35})
			# Trees are individual holders so they can topple when smashed.
			var tree_z := z + 10.0 * flip
			var holder := Node3D.new()
			holder.name = "Tree%d" % tree_index
			holder.position = Vector3(side * 13.9, 0.0, tree_z)
			city.add_child(holder)
			var trunk := MF.cylinder(holder, 0.16, 0.26, 3.0,
				Vector3(0.0, 1.5, 0.0), Color(0.4, 0.28, 0.18), 8)
			trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var canopy_scale := rng.randf_range(0.85, 1.25)
			var canopy := MF.sphere(holder, 1.9, Vector3(0.0, 4.4, 0.0),
				Color(0.22, 0.55, 0.28).lightened(rng.randf_range(0.0, 0.12)))
			canopy.scale = Vector3.ONE * canopy_scale
			canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			MF.sphere(holder, 1.25, Vector3(0.9, 3.7, 0.4),
				Color(0.26, 0.6, 0.3))
			registry.append({
				"id": "tree_%d" % tree_index, "kind": "tree", "node": holder,
				"weight": 3.0, "hp": 120.0, "position": holder.position,
				"radius": 1.6,
			})
			obstacles.append({"position": holder.position, "radius": 0.55})
			tree_index += 1
		flip = -flip
		z += 20.0
	for i in 9:
		cones.append(Transform3D(Basis.IDENTITY,
			Vector3(-8.0 + float(i) * 2.0, 0.45, 40.0)))
		cones.append(Transform3D(Basis.IDENTITY,
			Vector3(-8.0 + float(i) * 2.0, 0.45, 56.0)))

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09
	pole_mesh.bottom_radius = 0.13
	pole_mesh.height = 6.8
	pole_mesh.radial_segments = 8
	pole_mesh.material = MF.material(Color(0.25, 0.27, 0.3), 0.6, 0.4)
	MF.multimesh(city, pole_mesh, lamp_poles, true)
	MF.multimesh(city,
		MF.box_mesh(Vector3(1.5, 0.18, 0.45), Color(1.0, 0.9, 0.6), 1.2),
		lamp_heads)

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.05
	cone_mesh.bottom_radius = 0.34
	cone_mesh.height = 0.9
	cone_mesh.radial_segments = 10
	cone_mesh.material = MF.material(Color(1.0, 0.45, 0.12), 0.8)
	MF.multimesh(city, cone_mesh, cones)


static func _build_plaza(city: Node3D) -> void:
	# A plain paved plaza with benches and a fountain. It is scenery the
	# monster can cross, not an objective to defend.
	var plaza := MF.cylinder(city, 10.5, 10.5, 0.16,
		PLAZA_POSITION + Vector3(0.0, 0.06, 0.0), Color(0.58, 0.6, 0.64), 36)
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var basin := MF.cylinder(city, 3.2, 3.6, 0.7,
		PLAZA_POSITION + Vector3(0.0, 0.35, 0.0), Color(0.5, 0.55, 0.62), 24)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.cylinder(city, 2.9, 2.9, 0.12,
		PLAZA_POSITION + Vector3(0.0, 0.72, 0.0),
		Color(0.3, 0.65, 0.9), 24, 0.25)
	MF.cylinder(city, 0.28, 0.45, 1.8,
		PLAZA_POSITION + Vector3(0.0, 1.4, 0.0), Color(0.55, 0.58, 0.64), 12)
	MF.sphere(city, 0.42, PLAZA_POSITION + Vector3(0.0, 2.55, 0.0),
		Color(0.45, 0.75, 0.95), 0.4)
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var bench_pos := PLAZA_POSITION + Vector3(sin(angle) * 7.6, 0.45,
			cos(angle) * 7.6)
		var bench := MF.box(city, Vector3(2.2, 0.14, 0.6), bench_pos,
			Color(0.45, 0.32, 0.2), 0.9)
		bench.rotation.y = angle
		var back := MF.box(city, Vector3(2.2, 0.55, 0.12),
			bench_pos + Vector3(sin(angle) * 0.3, 0.35, cos(angle) * 0.3),
			Color(0.45, 0.32, 0.2), 0.9)
		back.rotation.y = angle
