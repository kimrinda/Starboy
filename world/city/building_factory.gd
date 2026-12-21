class_name BuildingFactory
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")

static func build_buildings(city: Node3D, rng: RandomNumberGenerator,
		glass_transforms: Array, lit_transforms: Array,
		mullion_transforms: Array, registry: Array,
		building_boxes: Array) -> void:
	var block_z: Array = [-140.0, -105.0, -70.0, -35.0, 0.0, 35.0, 70.0, 105.0, 140.0]
	var sign_index := 0
	var building_index := 0
	var concrete := MF.textured_material("facade_concrete",
		Color(0.42, 0.45, 0.49), Color(0.5, 0.53, 0.57), 0.9, 0.12, 0.3)
	var steel := MF.material(Color(0.3, 0.34, 0.4), 0.45, 0.65)
	for side in [-1.0, 1.0]:
		for block in block_z.size():
			var zc: float = block_z[block]
			for half in [-1.0, 1.0]:
				var height := rng.randf_range(17.0, 42.0)
				var depth := rng.randf_range(12.0, 16.0)
				var width := 15.0
				var cx: float = side * (15.6 + depth * 0.5)
				var cz: float = zc + half * 8.6
				var body_color: Color = EnvironmentData.BUILDING_PALETTE[
					rng.randi() % EnvironmentData.BUILDING_PALETTE.size()]
				var glass_tower := building_index % 3 == 0
				var holder := Node3D.new()
				holder.name = "Building%d" % building_index
				holder.position = Vector3(cx, 0.0, cz)
				city.add_child(holder)
				var front: float = -side * (depth * 0.5)
				# Tower body: glass curtain towers get a reflective skin,
				# the rest cool concrete or steel panel tones.
				var tower: MeshInstance3D
				if glass_tower:
					tower = MF.box_mat(holder, Vector3(depth, height, width),
						Vector3(0.0, height * 0.5, 0.0),
						MF.glass_material(EnvironmentData.GLASS_TINTS[
							building_index % EnvironmentData.GLASS_TINTS.size()]))
				elif building_index % 3 == 1:
					tower = MF.box_mat(holder, Vector3(depth, height, width),
						Vector3(0.0, height * 0.5, 0.0), concrete)
				else:
					tower = MF.box(holder, Vector3(depth, height, width),
						Vector3(0.0, height * 0.5, 0.0), body_color, 0.55)
				tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var collider := MF.static_box(city, Vector3(depth, height, width),
					Vector3(cx, height * 0.5, cz))
				building_boxes.append({
					"id": "building_%d" % building_index,
					"center": Vector3(cx, height * 0.5, cz),
					"size": Vector3(depth, height, width),
				})
				# Floor slab bands and corner columns give the facade depth.
				var floors := int(height / 3.1)
				for floor_i in floors:
					if floor_i % 2 == 0:
						MF.box_mat(holder, Vector3(0.35, 0.28, width + 0.2),
							Vector3(front - side * 0.12,
								3.4 + float(floor_i) * 3.1, 0.0), steel)
				for corner_z in [-width * 0.5, width * 0.5]:
					MF.box_mat(holder, Vector3(0.5, height, 0.5),
						Vector3(front - side * 0.1, height * 0.5, corner_z), steel)
				# Roof parapet, plant room, vents and antenna.
				MF.box(holder, Vector3(depth + 0.5, 0.7, width + 0.5),
					Vector3(0.0, height + 0.3, 0.0),
					Color(0.34, 0.37, 0.42), 0.9)
				MF.box(holder, Vector3(2.4, 1.4, 3.0),
					Vector3(rng.randf_range(-2.0, 2.0), height + 1.3,
						rng.randf_range(-4.0, 4.0)), Color(0.5, 0.53, 0.57), 0.85)
				for vent in 2:
					MF.cylinder(holder, 0.35, 0.42, 0.9,
						Vector3(rng.randf_range(-3.0, 3.0), height + 1.0,
							rng.randf_range(-5.0, 5.0)),
						Color(0.55, 0.58, 0.62), 10)
				if rng.randf() < 0.4:
					MF.cylinder(holder, 0.06, 0.1, 6.0,
						Vector3(0.0, height + 3.6, 0.0), Color(0.3, 0.3, 0.34), 6)
					MF.sphere(holder, 0.22, Vector3(0.0, height + 6.6, 0.0),
						Color(1.0, 0.25, 0.2), 1.6)
				# Window grid with mullions on the avenue facing wall.
				var face_x: float = side * 15.45
				var rows := int((height - 5.0) / 3.1)
				for row in rows:
					for col in 4:
						if rng.randf() < 0.14:
							continue
						var wy := 5.2 + float(row) * 3.1
						var wz: float = cz - 5.4 + float(col) * 3.6
						var basis := Basis(Vector3.UP, PI * 0.5)
						var xf := Transform3D(basis, Vector3(face_x, wy, wz))
						if rng.randf() < 0.22:
							lit_transforms.append(xf)
						else:
							glass_transforms.append(xf)
						mullion_transforms.append(Transform3D(basis,
							Vector3(face_x - side * 0.04, wy, wz - 0.85)))
				# Storefront: glass panes, double doors with handles,
				# canopy, sign band and label.
				MF.box_mat(holder, Vector3(0.3, 3.4, width - 3.0),
					Vector3(front - side * 0.1, 1.8, 0.0),
					MF.glass_material(Color(0.26, 0.46, 0.66)))
				for door_side in [-1.0, 1.0]:
					MF.box_mat(holder, Vector3(0.16, 2.6, 1.05),
						Vector3(front - side * 0.3, 1.35, door_side * 0.56),
						MF.glass_material(Color(0.25, 0.42, 0.58)))
					MF.box(holder, Vector3(0.08, 0.9, 0.08),
						Vector3(front - side * 0.42, 1.3, door_side * 0.14),
						Color(0.75, 0.78, 0.82), 0.35)
				MF.box(holder, Vector3(0.24, 0.5, width - 2.6),
					Vector3(front - side * 0.16, 3.75, 0.0),
					Color(0.22, 0.25, 0.3), 0.6)
				var sign_color: Color = CityBuilder.SIGN_COLORS[sign_index % CityBuilder.SIGN_COLORS.size()]
				var awning := MF.box(holder, Vector3(2.2, 0.18, width - 4.0),
					Vector3(front - side * 1.0, 4.15, 0.0),
					sign_color.darkened(0.25), 0.8)
				awning.rotation.z = side * 0.22
				MF.box(holder, Vector3(0.35, 1.3, width - 5.0),
					Vector3(front - side * 0.15, 5.15, 0.0), sign_color, 0.5, 0.9)
				var label := Label3D.new()
				label.text = CityBuilder.SIGN_TEXTS[sign_index % CityBuilder.SIGN_TEXTS.size()]
				label.font_size = 128
				label.pixel_size = 0.008
				label.modulate = Color.WHITE
				label.outline_size = 10
				label.double_sided = false
				label.position = Vector3(front - side * 0.45, 5.15, 0.0)
				label.rotation.y = -side * PI * 0.5
				holder.add_child(label)
				sign_index += 1
				# Damage overlays: cracks, scorch, shattered glass shards
				# and rubble, revealed as damage grows.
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
				for c in 12:
					var shard := MF.box_mat(cracks,
						Vector3(0.06, rng.randf_range(0.5, 1.4),
							rng.randf_range(0.4, 1.1)),
						Vector3(front - side * rng.randf_range(0.25, 0.7),
							rng.randf_range(1.0, height * 0.6),
							rng.randf_range(-width * 0.42, width * 0.42)),
						MF.glass_material(Color(0.65, 0.82, 0.95)))
					shard.rotation = Vector3(rng.randf_range(-0.8, 0.8),
						rng.randf_range(-0.5, 0.5), rng.randf_range(-0.8, 0.8))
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
						Color(0.38, 0.4, 0.44), 1.0)
					chunk.rotation.y = rng.randf_range(0.0, TAU)
					chunk.rotation.z = rng.randf_range(-0.35, 0.35)
				registry.append({
					"id": "building_%d" % building_index, "kind": "building",
					"node": holder, "collider": collider, "weight": 30.0,
					"hp": 900.0 + height * 18.0,
					"position": Vector3(side * 15.6, 0.0, cz),
					"center": Vector3(cx, height * 0.45, cz),
					"radius": 9.0, "height": height, "side": side,
					"facade": "glass" if glass_tower else "concrete_steel",
				})
				building_index += 1

static func build_skyline(city: Node3D, rng: RandomNumberGenerator) -> void:
	# Far glass and steel silhouette towers behind the avenue blocks.
	for side in [-1.0, 1.0]:
		for i in 16:
			var height := rng.randf_range(30.0, 75.0)
			var x: float = side * rng.randf_range(58.0, 95.0)
			var z := -190.0 + float(i) * 25.0 + rng.randf_range(-6.0, 6.0)
			var shade := rng.randf_range(0.34, 0.52)
			var tower := MF.box_mat(city,
				Vector3(rng.randf_range(16.0, 26.0), height,
					rng.randf_range(16.0, 26.0)),
				Vector3(x, height * 0.5, z),
				MF.glass_material(Color(shade * 0.85, shade * 1.02,
					shade * 1.28)))
			tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
