class_name CityBuilder
extends RefCounted

const MF := preload("res://scripts/mesh_factory.gd")
const Rules := preload("res://scripts/game_rules.gd")
## Builds the modern avenue: black asphalt road segments with markings,
## crosswalks, curbs, drains and manholes, concrete sidewalks, glass and
## steel facade towers with storefronts and doors, lamps, branched trees
## of several species and signs. Every building, road segment and tree is
## registered as a destructible so the monster and weapon splash can
## damage the city piece by piece. Building boxes are returned so hitscan
## and projectiles stop at facades.

const ROAD_HALF := 9.0
const AVENUE_LENGTH := 340.0
const PLAZA_POSITION := Vector3(0.0, 0.0, 48.0)
const MONSTER_SPAWN := Vector3(0.0, 0.0, -152.0)
const PLAYER_SPAWN := Vector3(0.0, 0.2, 64.0)
const MAX_WINDOW_INSTANCES := 1600
const CROSSWALKS: Array = [-90.0, -30.0, 30.0, 90.0]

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
	var building_boxes: Array = []
	_build_ground(city, registry)
	var glass_transforms: Array = []
	var lit_transforms: Array = []
	var mullion_transforms: Array = []
	_build_buildings(city, rng, glass_transforms, lit_transforms,
		mullion_transforms, registry, building_boxes)
	_build_skyline(city, rng)
	_build_street_props(city, rng, registry, obstacles)
	_build_plaza(city)

	# Facade glass as two MultiMesh batches: reflective day glass and a
	# smaller set of warm lit windows. Mullions are one dark batch.
	if glass_transforms.size() > MAX_WINDOW_INSTANCES:
		glass_transforms.resize(MAX_WINDOW_INSTANCES)
	MF.multimesh(city, MF.box_mesh_mat(Vector3(1.5, 2.0, 0.14),
		MF.glass_material(Rules.GLASS_TINTS[0])), glass_transforms)
	MF.multimesh(city, MF.box_mesh_mat(Vector3(1.5, 2.0, 0.14),
		MF.glass_material(Rules.GLASS_TINTS[2], true)), lit_transforms)
	MF.multimesh(city, MF.box_mesh(Vector3(0.16, 2.6, 0.2),
		Color(0.16, 0.18, 0.22)), mullion_transforms)

	# Optional authored city kit: extra backdrop towers when the GLB exists.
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
		"building_boxes": building_boxes,
		"crosswalks": CROSSWALKS.duplicate(),
	}


static func _build_ground(city: Node3D, registry: Array) -> void:
	# Urban concrete base, never a green field under the avenue.
	MF.box_mat(city, Vector3(420.0, 0.2, 420.0), Vector3(0.0, -0.11, 0.0),
		MF.textured_material("urban_ground", Rules.URBAN_GROUND_COLOR,
			Color(0.38, 0.4, 0.42), 0.98, 0.08, 0.4))
	MF.static_box(city, Vector3(420.0, 1.0, 420.0), Vector3(0.0, -0.51, 0.0))
	var asphalt := MF.textured_material("asphalt", Rules.ASPHALT_COLOR,
		Color(0.15, 0.16, 0.19), 0.96, 0.22, 0.3)
	var asphalt_patch := MF.textured_material("asphalt_patch",
		Rules.ASPHALT_PATCH_COLOR, Color(0.17, 0.18, 0.2), 0.97, 0.18, 0.4)
	# Asphalt avenue in destructible segments with crack and rubble overlays.
	var segment_count := 17
	var segment_length := AVENUE_LENGTH / float(segment_count)
	for i in segment_count:
		var holder := Node3D.new()
		holder.name = "RoadSegment%d" % i
		holder.position = Vector3(0.0, 0.0,
			-AVENUE_LENGTH * 0.5 + segment_length * (float(i) + 0.5))
		city.add_child(holder)
		MF.box_mat(holder, Vector3(ROAD_HALF * 2.0, 0.06, segment_length + 0.05),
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
	var sidewalk_mat := MF.textured_material("sidewalk", Rules.SIDEWALK_COLOR,
		Color(0.48, 0.49, 0.51), 0.95, 0.28, 0.32)
	var joints: Array = []
	var drains: Array = []
	for side in [-1.0, 1.0]:
		MF.box_mat(city, Vector3(6.4, 0.14, AVENUE_LENGTH),
			Vector3(side * 12.2, 0.03, 0.0), sidewalk_mat)
		MF.box(city, Vector3(0.4, 0.2, AVENUE_LENGTH),
			Vector3(side * 9.15, 0.05, 0.0), Rules.CURB_COLOR, 0.9)
		# Dark gutter strip between asphalt and curb.
		MF.box(city, Vector3(0.7, 0.03, AVENUE_LENGTH),
			Vector3(side * 8.6, 0.035, 0.0), Color(0.11, 0.115, 0.13), 0.97)
		var z := -AVENUE_LENGTH * 0.5
		while z < AVENUE_LENGTH * 0.5:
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
		var z := -AVENUE_LENGTH * 0.5
		while z < AVENUE_LENGTH * 0.5:
			dashes.append(Transform3D(Basis.IDENTITY, Vector3(lane_x, 0.045, z)))
			z += 6.0
	MF.multimesh(city, MF.box_mesh(Vector3(0.28, 0.02, 2.6),
		Rules.ROAD_MARKING_WHITE), dashes)
	for edge_x in [-8.15, 8.15]:
		MF.box(city, Vector3(0.22, 0.02, AVENUE_LENGTH),
			Vector3(edge_x, 0.04, 0.0), Rules.ROAD_MARKING_WHITE, 0.9)
	for offset in [-0.35, 0.35]:
		MF.box(city, Vector3(0.22, 0.02, AVENUE_LENGTH),
			Vector3(offset, 0.04, 0.0), Rules.ROAD_MARKING_YELLOW, 0.9)
	var stripes: Array = []
	for cross_z in CROSSWALKS:
		for i in 7:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(-7.5 + float(i) * 2.5, 0.045, float(cross_z))))
		# Stop lines before each crosswalk.
		for stop_side in [-1.0, 1.0]:
			stripes.append(Transform3D(Basis.IDENTITY,
				Vector3(stop_side * 4.5, 0.045, float(cross_z) + stop_side * 3.4)))
	MF.multimesh(city, MF.box_mesh(Vector3(1.5, 0.02, 3.4),
		Rules.ROAD_MARKING_WHITE), stripes)


static func _build_buildings(city: Node3D, rng: RandomNumberGenerator,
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
				var body_color: Color = Rules.BUILDING_PALETTE[
					rng.randi() % Rules.BUILDING_PALETTE.size()]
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
						MF.glass_material(Rules.GLASS_TINTS[
							building_index % Rules.GLASS_TINTS.size()]))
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
				var sign_color: Color = SIGN_COLORS[sign_index % SIGN_COLORS.size()]
				var awning := MF.box(holder, Vector3(2.2, 0.18, width - 4.0),
					Vector3(front - side * 1.0, 4.15, 0.0),
					sign_color.darkened(0.25), 0.8)
				awning.rotation.z = side * 0.22
				MF.box(holder, Vector3(0.35, 1.3, width - 5.0),
					Vector3(front - side * 0.15, 5.15, 0.0), sign_color, 0.5, 0.9)
				var label := Label3D.new()
				label.text = SIGN_TEXTS[sign_index % SIGN_TEXTS.size()]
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


static func _build_skyline(city: Node3D, rng: RandomNumberGenerator) -> void:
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


static func _build_tree(holder: Node3D, rng: RandomNumberGenerator,
		species: Dictionary) -> void:
	# Tapered leaning trunk with root flare, real branches and a canopy of
	# offset flattened leaf clusters. The canopy node is the wind sway and
	# destruction pivot; it is never one sphere.
	var trunk_color: Color = species["trunk"]
	var lean := float(species["lean"])
	var trunk_top := Vector3(lean * 3.2, 3.1, lean * 1.4)
	var trunk := MF.limb(holder, Vector3(0, -0.1, 0), trunk_top, 0.3,
		trunk_color)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in 4:
		var angle := TAU * float(i) / 4.0 + rng.randf_range(-0.3, 0.3)
		MF.limb(holder, Vector3(0, 0.55, 0),
			Vector3(sin(angle) * 0.75, 0.02, cos(angle) * 0.75), 0.13,
			trunk_color)
	var canopy := Node3D.new()
	canopy.name = "Canopy"
	canopy.position = trunk_top
	holder.add_child(canopy)
	var branch_count := int(species["branches"])
	var tips: Array = []
	for i in branch_count:
		var angle := TAU * float(i) / float(branch_count) \
			+ rng.randf_range(-0.45, 0.45)
		var reach := rng.randf_range(1.4, 2.4)
		var tip := Vector3(sin(angle) * reach,
			rng.randf_range(0.7, 1.9), cos(angle) * reach)
		MF.limb(canopy, Vector3.ZERO, tip, 0.11, trunk_color)
		var twig := tip + Vector3(sin(angle + 0.7) * 0.8,
			rng.randf_range(0.3, 0.8), cos(angle + 0.7) * 0.8)
		MF.limb(canopy, tip, twig, 0.05, trunk_color)
		tips.append(tip)
		tips.append(twig)
	var leaf: Color = species["leaf"]
	var leaf_light: Color = species["leaf_light"]
	var clusters := int(species["clusters"])
	for i in clusters:
		var anchor: Vector3 = tips[i % tips.size()]
		var pos := anchor + Vector3(rng.randf_range(-0.45, 0.45),
			rng.randf_range(0.15, 0.75), rng.randf_range(-0.45, 0.45))
		var color := leaf.lerp(leaf_light, rng.randf())
		var cluster := MF.leaf_cluster(canopy, pos,
			rng.randf_range(0.62, 1.0), color,
			Vector3(rng.randf_range(0.9, 1.35), rng.randf_range(0.55, 0.8),
				rng.randf_range(0.9, 1.35)))
		cluster.rotation.y = rng.randf_range(0.0, TAU)
	# Planter ring and soil at the base.
	var ring := MF.cylinder(holder, 0.95, 1.05, 0.28, Vector3(0, 0.14, 0),
		Color(0.42, 0.43, 0.45), 14)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.cylinder(holder, 0.85, 0.85, 0.06, Vector3(0, 0.3, 0),
		Color(0.24, 0.18, 0.13), 14)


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
			var tree_z := z + 10.0 * flip
			var holder := Node3D.new()
			holder.name = "Tree%d" % tree_index
			holder.position = Vector3(side * 13.9, 0.0, tree_z)
			holder.rotation.y = rng.randf_range(0.0, TAU)
			var scale := rng.randf_range(0.9, 1.3)
			holder.scale = Vector3.ONE * scale
			city.add_child(holder)
			var species := Rules.tree_species(tree_index)
			_build_tree(holder, rng, species)
			registry.append({
				"id": "tree_%d" % tree_index, "kind": "tree", "node": holder,
				"weight": 3.0, "hp": 120.0, "position": holder.position,
				"radius": 1.6, "species": String(species["name"]),
				"sway_phase": rng.randf_range(0.0, TAU),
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
	# Paved stone plaza with benches and a fountain. Scenery the monster
	# can cross, not an objective to defend.
	var plaza := MF.cylinder(city, 10.5, 10.5, 0.16,
		PLAZA_POSITION + Vector3(0.0, 0.06, 0.0), Rules.PLAZA_COLOR, 36)
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var basin := MF.cylinder(city, 3.2, 3.6, 0.7,
		PLAZA_POSITION + Vector3(0.0, 0.35, 0.0), Color(0.5, 0.53, 0.57), 24)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	MF.cylinder(city, 2.9, 2.9, 0.12,
		PLAZA_POSITION + Vector3(0.0, 0.72, 0.0),
		Color(0.3, 0.58, 0.82), 24, 0.25)
	MF.cylinder(city, 0.28, 0.45, 1.8,
		PLAZA_POSITION + Vector3(0.0, 1.4, 0.0), Color(0.52, 0.55, 0.59), 12)
	MF.sphere(city, 0.42, PLAZA_POSITION + Vector3(0.0, 2.55, 0.0),
		Color(0.45, 0.72, 0.92), 0.4)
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
