class_name EnvironmentGenerator
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")

const MF := preload("res://factories/mesh_factory.gd")


var monster_controller: Node
var player_state: Node
var destruction_registry: Node

func setup(dependencies: Dictionary) -> void:
	monster_controller = dependencies["monster"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]

var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var player_shadow: MeshInstance3D
var monster_shadow: MeshInstance3D
var cloud_layer: Node3D

func _build_environment() -> void:
	# One sun with soft shadows, sky ambient and reflections, ACES at
	# natural exposure. Saturation near 1 keeps asphalt black, glass blue
	# and shade readable instead of washed or neon.
	var profile: Dictionary = EnvironmentData.LIGHTING_PROFILE
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_energy = float(profile["sun_energy"])
	sun.light_color = profile["sun_color"]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.14
	sun.shadow_normal_bias = 0.32
	sun.shadow_opacity = float(profile["shadow_opacity"])
	sun.shadow_blur = 1.8
	add_child(sun)
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.04, 0.27, 0.76)
	sky_mat.sky_horizon_color = Color(0.42, 0.66, 0.92)
	sky_mat.ground_bottom_color = Color(0.24, 0.26, 0.28)
	sky_mat.ground_horizon_color = Color(0.48, 0.66, 0.88)
	sky_mat.sun_angle_max = 4.5
	sky_mat.sun_curve = 0.08
	sky_mat.sky_energy_multiplier = 1.3
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(profile["ambient_energy"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = profile["fog_color"]
	env.fog_density = float(profile["fog_density"])
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(profile["exposure"])
	env.adjustment_enabled = true
	env.adjustment_saturation = float(profile["saturation"])
	env.adjustment_contrast = float(profile["contrast"])
	env.glow_enabled = true
	env.glow_intensity = float(profile["glow_intensity"])
	env.glow_strength = 0.7
	world_environment = WorldEnvironment.new()
	world_environment.environment = env
	add_child(world_environment)
	_build_sky_dressing()
	# Soft contact shadow discs ground the hero and monster even where the
	# shadow map is coarse or quality scaling shortens its range.
	player_shadow = _contact_shadow(0.55)
	monster_shadow = _contact_shadow(6.5)

func _build_sky_dressing() -> void:
	cloud_layer = Node3D.new()
	cloud_layer.name = "CloudLayer"
	add_child(cloud_layer)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var transforms: Array = []
	for i in 34:
		var angle := TAU * float(i) / 34.0 + rng.randf_range(-0.08, 0.08)
		var distance := rng.randf_range(240.0, 390.0)
		var base := Vector3(sin(angle) * distance, rng.randf_range(98.0, 150.0),
			cos(angle) * distance)
		for puff in 4:
			var scale := Vector3(rng.randf_range(18.0, 34.0),
				rng.randf_range(3.8, 6.8), rng.randf_range(8.0, 15.0))
			var pos := base + Vector3(rng.randf_range(-13.0, 13.0),
				rng.randf_range(-1.2, 1.8), rng.randf_range(-5.0, 5.0))
			transforms.append(Transform3D(Basis(Vector3.UP, angle).scaled(scale), pos))
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 2.0
	cloud_mesh.radial_segments = 12
	cloud_mesh.rings = 7
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(0.96, 0.98, 1.0, 0.66)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.no_depth_test = false
	cloud_mesh.material = cloud_mat
	var clouds := MF.multimesh(cloud_layer, cloud_mesh, transforms, false, 0.0)
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sun_basis := Basis.from_euler(Vector3(deg_to_rad(-52.0), deg_to_rad(-32.0), 0.0))
	var sun_pos := sun_basis.z * 360.0 + Vector3(0.0, 35.0, 0.0)
	var sun_disc := MF.sphere(self, 13.0, sun_pos, Color(1.0, 0.9, 0.62), 3.2)
	sun_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sun_glow := MF.sphere(self, 24.0, sun_pos, Color(1.0, 0.82, 0.45, 0.18), 1.4)
	sun_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _contact_shadow(radius: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.02
	mesh.radial_segments = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.02, 0.02, 0.03, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _update_world_dressing(delta: float) -> void:
	if cloud_layer != null:
		cloud_layer.rotation.y += delta * 0.0016
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "tree" or float(entry["damage"]) > 0.5:
			continue
		var canopy := (entry["node"] as Node3D).get_node_or_null("Canopy") as Node3D
		if canopy != null:
			var phase := float(entry.get("sway_phase", 0.0))
			canopy.rotation.z = sin(Time.get_ticks_msec() * 0.00115 + phase) * 0.028
			canopy.rotation.x = cos(Time.get_ticks_msec() * 0.0009 + phase * 1.7) * 0.02
	if player_shadow != null and player_state.player != null:
		player_shadow.global_position = Vector3(player_state.player.global_position.x,
			0.09, player_state.player.global_position.z)
		var air := clampf(player_state.player.global_position.y, 0.0, 4.0)
		player_shadow.scale = Vector3.ONE * (1.0 - air * 0.09)
	if monster_shadow != null and monster_controller.monster_root != null:
		monster_shadow.global_position = Vector3(monster_controller.monster_root.position.x,
			0.08, monster_controller.monster_root.position.z)

func _animate_idle_world(delta: float) -> void:
	# Menu backdrop: hero idles at the plaza, monster looms far away.
	ActorFactory.play_clip(player_state.player_parts, "Idle", 1.0)
	if monster_controller.monster.get("glb", false):
		ActorFactory.play_clip(monster_controller.monster, "Walk", 0.5)
	monster_controller.walk_phase += delta * 0.6
	monster_controller._pose_monster(delta, false)


# --- Player --------------------------------------------------------------------

static func build_tree(holder: Node3D, rng: RandomNumberGenerator,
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

static func build_street_props(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, obstacles: Array) -> Dictionary:
	# District dressing from extracted kit pieces plus MultiMesh batches
	# for lamps, cones and crates. Returns animated pickups and event
	# prop nodes for CityBuilder to pulse, flicker and spin.
	var result := {"pickups": [], "fire_nodes": [], "shelter_signs": [],
		"traffic_lights": [], "event_props": {}}
	_build_trees(city, rng, registry, obstacles)
	_build_lamps(city, obstacles)
	_build_traffic_lights(city, obstacles, result)
	_build_district_props(city, rng, registry, obstacles, result)
	_build_event_props(city, rng, obstacles, result)
	_build_pickups(city, result)
	return result


static func _kit_prop(city: Node3D, piece_name: String, pos: Vector3,
		yaw: float, scale_factor: float = 1.0,
		visibility_end: float = 170.0) -> Node3D:
	return MF.city_kit_piece(city, piece_name, pos, yaw, scale_factor,
		visibility_end, true)


static func _build_trees(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, obstacles: Array) -> void:
	var species := ["Tree", "Tree_B_Blossom", "Tree_C_Pine", "Tree_D_Palm"]
	var tree_index := 0
	for side in [-1.0, 1.0]:
		var z := -160.0
		while z <= 160.0:
			var skip := false
			for cross in EnvironmentData.CROSS_STREETS:
				if absf(z - float(cross["z"])) < 13.0:
					skip = true
			for alley in EnvironmentData.ALLEYS:
				if float(alley["side"]) == side \
						and absf(z - float(alley["z"])) < 5.0:
					skip = true
			if absf(z - CityBuilder.PLAZA_POSITION.z) < 9.0:
				skip = true
			if not skip:
				var holder := Node3D.new()
				holder.name = "Tree%d" % tree_index
				holder.position = Vector3(side * 13.9, 0.0, z)
				city.add_child(holder)
				var zone := EnvironmentData.zone_at_z(z)
				var piece_name: String = species[tree_index % species.size()]
				if String(zone["id"]) == "civic_plaza":
					piece_name = "Tree_B_Blossom"
				elif String(zone["id"]) == "south_shelter":
					piece_name = "Tree"
				var piece := MF.city_kit_piece(holder, piece_name,
					Vector3.ZERO, rng.randf_range(0.0, TAU),
					rng.randf_range(0.85, 1.18), 215.0, true)
				if piece == null:
					build_tree(holder, rng,
						EnvironmentData.tree_species(tree_index))
				var tree_collider := MF.static_cylinder(holder, 0.52, 4.2,
					Vector3(0.0, 2.1, 0.0))
				registry.append({
					"id": "tree_%d" % tree_index, "kind": "tree",
					"node": holder, "collider": tree_collider, "weight": 3.0, "hp": 120.0,
					"position": holder.position, "radius": 1.7,
					"species": piece_name,
					"zone_id": String(zone["id"]),
					"sway_phase": rng.randf_range(0.0, TAU),
				})
				obstacles.append({"position": holder.position, "radius": 0.6,
					"kind": "tree"})
				tree_index += 1
			z += 20.0


static func _build_lamps(city: Node3D, obstacles: Array) -> void:
	var lamp_poles: Array = []
	var lamp_heads: Array = []
	var dark_heads: Array = []
	var z := -160.0
	while z <= 160.0:
		for side in [-1.0, 1.0]:
			lamp_poles.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 10.1, 3.4, z)))
			var head := Transform3D(Basis.IDENTITY,
				Vector3(side * 9.4, 6.9, z))
			# Power outage event: downtown east lamps stay dark.
			if side > 0.0 and z < -105.0:
				dark_heads.append(head)
			else:
				lamp_heads.append(head)
			obstacles.append({"position": Vector3(side * 10.1, 0.0, z),
				"radius": 0.35, "kind": "lamp"})
		z += 20.0
	# Cross street lamps.
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for x in [-52.0, -34.0, -18.0, 18.0, 34.0, 52.0]:
			for edge in [-1.0, 1.0]:
				lamp_poles.append(Transform3D(Basis.IDENTITY,
					Vector3(x, 3.4, cross_z + edge * 8.2)))
				lamp_heads.append(Transform3D(Basis.IDENTITY,
					Vector3(x, 6.9, cross_z + edge * 7.6)))
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09
	pole_mesh.bottom_radius = 0.13
	pole_mesh.height = 6.8
	pole_mesh.radial_segments = 8
	pole_mesh.material = MF.material(Color(0.25, 0.27, 0.3), 0.6, 0.4)
	MF.multimesh(city, pole_mesh, lamp_poles, true, 210.0)
	MF.multimesh(city,
		MF.box_mesh(Vector3(1.5, 0.18, 0.45), Color(1.0, 0.9, 0.6), 1.2),
		lamp_heads, false, 210.0)
	if not dark_heads.is_empty():
		MF.multimesh(city,
			MF.box_mesh(Vector3(1.5, 0.18, 0.45), Color(0.16, 0.17, 0.2)),
			dark_heads, false, 210.0)
	# Plaza and shelter kit lamps as hero props.
	for pos_yaw in [[Vector3(-11.5, 0, 38.0), PI * 0.5],
			[Vector3(11.5, 0, 58.0), -PI * 0.5],
			[Vector3(13.2, 0, -80.0), -PI * 0.5],
			[Vector3(-13.2, 0, 156.0), PI * 0.5]]:
		_kit_prop(city, "StreetLamp", pos_yaw[0], float(pos_yaw[1]), 1.0, 190.0)
		obstacles.append({"position": pos_yaw[0], "radius": 0.38,
			"kind": "lamp"})


static func _build_traffic_lights(city: Node3D, obstacles: Array,
		result: Dictionary) -> void:
	# One kit traffic light per intersection corner. Glow spheres carry
	# group metadata so TrafficManager drives the visible state.
	var lamp_colors := {
		"red": Color(1.0, 0.16, 0.1), "amber": Color(1.0, 0.62, 0.08),
		"green": Color(0.15, 0.95, 0.35),
	}
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var pos := Vector3(sx * 10.6, 0.0, cross_z + sz * 9.4)
				# Face the traffic that must read this light: avenue
				# lights face along Z, cross lights face along X.
				var axis := "avenue" if sx * sz > 0.0 else "cross"
				var yaw := 0.0
				if axis == "avenue":
					yaw = PI if sz > 0.0 else 0.0
				else:
					yaw = -PI * 0.5 if sx > 0.0 else PI * 0.5
				var holder := Node3D.new()
				holder.name = "TrafficLight"
				holder.position = pos
				holder.rotation.y = yaw
				city.add_child(holder)
				MF.city_kit_piece(holder, "TrafficLight", Vector3.ZERO,
					0.0, 1.0, 190.0, true)
				for i in 3:
					var color_name: String = ["red", "amber", "green"][i]
					var glow := MF.sphere(holder, 0.17,
						Vector3(0.0, 5.22 - float(i) * 0.38, 3.38),
						lamp_colors[color_name], 2.6)
					glow.name = "Lamp_" + color_name
					glow.set_meta("cross_z", cross_z)
					glow.set_meta("axis", axis)
					glow.set_meta("color", color_name)
					glow.add_to_group("traffic_light_lamp")
					glow.visible = color_name == "red"
				result["traffic_lights"].append({
					"position": pos, "cross_z": cross_z, "axis": axis})
				obstacles.append({"position": pos, "radius": 0.4,
					"kind": "traffic_light"})


static func _build_district_props(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, obstacles: Array, result: Dictionary) -> void:
	# District gateway signs at zone boundaries.
	for zone in EnvironmentData.ZONES:
		var z := float(zone["z_min"]) + 3.0
		if z < -165.0:
			continue
		for side in [-1.0, 1.0]:
			_kit_prop(city, "CitySign", Vector3(side * 11.6, 0.0, z),
				-side * PI * 0.5, 1.0, 180.0)
			obstacles.append({"position": Vector3(side * 11.6, 0.0, z),
				"radius": 0.42, "kind": "sign"})
			var zone_board := MF.box(city, Vector3(0.18, 1.05, 5.8),
				Vector3(side * 11.45, 4.1, z), Color(0.08, 0.12, 0.2), 0.55, 0.25)
			zone_board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			MF.sign_label(city, String(zone["display_name"]).to_upper(),
				Vector3(side * 11.2, 4.1, z), -side * PI * 0.5,
				(zone["accent"] as Color).lightened(0.3), 0.0085, 96)
	# Cross street name signs.
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for side in [-1.0, 1.0]:
			_kit_prop(city, "CrosswalkSign",
				Vector3(side * 11.4, 0.0, cross_z - 10.5),
				-side * PI * 0.5, 1.0, 170.0)
			obstacles.append({"position": Vector3(side * 11.4, 0.0,
				cross_z - 10.5), "radius": 0.38, "kind": "sign"})
			MF.box(city, Vector3(0.16, 0.82, 4.6),
				Vector3(side * 11.25, 3.6, cross_z - 10.5),
				Color(0.08, 0.12, 0.2), 0.55, 0.2)
			MF.sign_label(city, String(cross["name"]).to_upper(),
				Vector3(side * 11.0, 3.6, cross_z - 10.5),
				-side * PI * 0.5, Color.WHITE, 0.0075, 96)
	# Transit: bus stops, taxi rank sign, benches, bins.
	for pos_yaw in [[Vector3(12.6, 0, -98.0), -PI * 0.5],
			[Vector3(-12.6, 0, -80.0), PI * 0.5],
			[Vector3(12.6, 0, 98.0), -PI * 0.5]]:
		_kit_prop(city, "BusStop", pos_yaw[0], float(pos_yaw[1]), 1.0, 180.0)
		obstacles.append({"position": pos_yaw[0], "radius": 1.4,
			"kind": "bus_stop"})
	# Market stalls with striped canopies and crate stacks.
	var crate_transforms: Array = []
	var stall_colors := [Color(0.95, 0.4, 0.3), Color(0.2, 0.65, 0.75),
		Color(1.0, 0.72, 0.2), Color(0.45, 0.8, 0.45)]
	for i in 8:
		var side := 1.0 if i % 2 == 0 else -1.0
		var z := -34.0 + float(i) * 6.5
		if absf(z + 30.0) < 5.0:
			z += 7.0
		var stall := Node3D.new()
		stall.name = "MarketStall"
		stall.position = Vector3(side * 12.7, 0.0, z)
		city.add_child(stall)
		MF.box(stall, Vector3(1.7, 0.95, 3.2), Vector3(0, 0.55, 0),
			Color(0.5, 0.36, 0.22), 0.9)
		var canopy := MF.box(stall, Vector3(2.5, 0.12, 3.8),
			Vector3(-side * 0.25, 2.55, 0), stall_colors[i % 4], 0.85)
		canopy.rotation.z = side * 0.16
		for post_z in [-1.6, 1.6]:
			MF.cylinder(stall, 0.045, 0.045, 2.5,
				Vector3(-side * 1.05, 1.25, post_z),
				Color(0.35, 0.28, 0.2), 7)
		for c in 4:
			crate_transforms.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)),
				Vector3(side * 11.4, 0.32 + float(c / 2) * 0.62,
					z - 1.1 + float(c % 2) * 1.15)))
		obstacles.append({"position": stall.position, "radius": 1.5,
			"kind": "market_stall"})
	MF.multimesh(city, MF.box_mesh(Vector3(0.62, 0.6, 0.62),
		Color(0.62, 0.46, 0.28)), crate_transforms, true, 170.0)
	for crate_transform in crate_transforms:
		var crate_pos: Vector3 = crate_transform.origin
		if crate_pos.y < 0.5:
			obstacles.append({"position": Vector3(crate_pos.x, 0.0, crate_pos.z),
				"radius": 0.48, "kind": "crate"})
	# Benches, planters, hydrants and bins by district.
	var bench_spots := [
		Vector3(12.5, 0, -60.0), Vector3(-12.5, 0, -18.0),
		Vector3(12.5, 0, 40.0), Vector3(-12.5, 0, 104.0),
		Vector3(12.5, 0, 140.0), Vector3(-12.5, 0, 156.0),
		Vector3(20.0, 0, -79.0), Vector3(-20.0, 0, 39.0)]
	for pos in bench_spots:
		_kit_prop(city, "Bench", pos,
			-PI * 0.5 if pos.x > 0.0 else PI * 0.5, 1.0, 160.0)
		obstacles.append({"position": pos, "radius": 0.9, "kind": "bench"})
	for pos in [Vector3(12.8, 0, -24.0), Vector3(-12.8, 0, 2.0),
			Vector3(12.8, 0, 56.0), Vector3(-12.8, 0, 118.0),
			Vector3(12.8, 0, 146.0), Vector3(-12.8, 0, -142.0)]:
		_kit_prop(city, "PlanterBox", pos,
			-PI * 0.5 if pos.x > 0.0 else PI * 0.5, 1.0, 160.0)
		obstacles.append({"position": pos, "radius": 1.0, "kind": "planter"})
	for i in 8:
		var side := 1.0 if i % 2 == 0 else -1.0
		var z := -140.0 + float(i) * 38.0
		_kit_prop(city, "FireHydrant", Vector3(side * 10.8, 0.0, z),
			0.0, 1.0, 140.0)
		obstacles.append({"position": Vector3(side * 10.8, 0.0, z),
			"radius": 0.34, "kind": "hydrant"})
		_kit_prop(city, "TrashBin", Vector3(-side * 11.2, 0.0, z + 9.0),
			0.0, 1.0, 140.0)
		obstacles.append({"position": Vector3(-side * 11.2, 0.0, z + 9.0),
			"radius": 0.42, "kind": "bin"})
	# Alley dressing: dumpsters, barriers, crates and route signs.
	for alley in EnvironmentData.ALLEYS:
		var side := float(alley["side"])
		var z := float(alley["z"])
		for i in 3:
			var dumpster := MF.box(city, Vector3(2.0, 1.25, 1.15),
				Vector3(side * (19.0 + float(i) * 6.0), 0.65,
					z + (1.55 if i % 2 == 0 else -1.55)),
				Color(0.18, 0.38, 0.3), 0.8)
			dumpster.rotation.y = rng.randf_range(-0.15, 0.15)
			obstacles.append({"position": dumpster.position,
				"radius": 1.1, "kind": "dumpster"})
		_kit_prop(city, "RoadBarrier", Vector3(side * 15.8, 0.0, z + 2.9),
			PI * 0.5, 1.0, 150.0)
		obstacles.append({"position": Vector3(side * 15.8, 0.0, z + 2.9),
			"radius": 1.15, "kind": "barrier_z"})
		obstacles.append({"position": Vector3(side * 12.55, 0.0, z),
			"radius": 0.32, "kind": "sign"})
		MF.box(city, Vector3(0.16, 0.78, 3.8),
			Vector3(side * 12.45, 3.1, z), Color(0.08, 0.12, 0.2), 0.55, 0.2)
		MF.cylinder(city, 0.06, 0.08, 3.1, Vector3(side * 12.55, 1.55, z),
			Color(0.35, 0.38, 0.42), 8)
		MF.sign_label(city, "ALLEY ROUTE",
			Vector3(side * 12.2, 3.1, z), -side * PI * 0.5,
			Color(1.0, 0.85, 0.4), 0.0075, 96)
	# School yard fence and hospital queue barriers.
	for i in 7:
		MF.box(city, Vector3(0.12, 1.15, 0.12),
			Vector3(-13.4, 0.58, 100.0 + float(i) * 3.2),
			Color(0.55, 0.58, 0.62), 0.6)
	MF.box(city, Vector3(0.08, 0.1, 20.0), Vector3(-13.4, 1.12, 109.6),
		Color(0.55, 0.58, 0.62), 0.6)
	obstacles.append({"position": Vector3(-13.4, 0.0, 109.6),
		"radius": 1.0, "kind": "fence_z"})
	for i in 4:
		_kit_prop(city, "RoadBarrier",
			Vector3(12.9, 0.0, 103.0 + float(i) * 4.2), -PI * 0.5,
			1.0, 150.0)
		obstacles.append({"position": Vector3(12.9, 0.0,
			103.0 + float(i) * 4.2), "radius": 1.15, "kind": "barrier_z"})


static func _build_event_props(city: Node3D, rng: RandomNumberGenerator,
		obstacles: Array, result: Dictionary) -> void:
	var events: Dictionary = result["event_props"]
	# Evacuation bus on Station Row, doors facing the sidewalk queue.
	var bus := Node3D.new()
	bus.name = "EvacuationBus"
	bus.position = Vector3(24.0, 0.05, -85.6)
	bus.rotation.y = PI * 0.5
	city.add_child(bus)
	MF.city_kit_piece(bus, "Car_C_Van", Vector3.ZERO, 0.0, 1.55, 210.0, true)
	MF.box(bus, Vector3(2.6, 0.7, 0.18), Vector3(0.0, 2.85, 2.6),
		Color(0.1, 0.45, 0.95), 0.4, 0.8)
	MF.sign_label(bus, "EVAC BUS", Vector3(0.0, 2.85, 2.75), PI,
		Color.WHITE, 0.01, 128)
	MF.box(bus, Vector3(0.14, 1.9, 1.1), Vector3(1.62, 1.15, 1.4),
		Color(0.75, 0.82, 0.9), 0.4)
	events["evacuation_bus"] = {
		"node": bus, "position": bus.position, "zone_id": "transit",
		"door": Vector3(24.0, 0.1, -82.6)}
	obstacles.append({"position": bus.position, "radius": 3.2,
		"kind": "evac_bus"})
	for i in 4:
		_kit_prop(city, "RoadBarrier",
			Vector3(17.0 + float(i) * 4.6, 0.0, -79.8), 0.0, 1.0, 160.0)
		obstacles.append({"position": Vector3(17.0 + float(i) * 4.6,
			0.0, -79.8), "radius": 1.15, "kind": "barrier_x"})
	# Blocked road on Market Street: wrecked car, barriers and cones.
	var wreck := Node3D.new()
	wreck.name = "BlockedRoadWreck"
	wreck.position = Vector3(21.0, 0.35, -25.4)
	wreck.rotation = Vector3(0.12, 0.7, 0.38)
	city.add_child(wreck)
	MF.city_kit_piece(wreck, "Car", Vector3.ZERO, 0.0, 1.0, 190.0, true)
	events["blocked_road"] = {
		"node": wreck, "position": Vector3(21.0, 0.0, -25.4),
		"zone_id": "market"}
	obstacles.append({"position": wreck.position, "radius": 2.6,
		"kind": "wreck"})
	var cone_transforms: Array = []
	for i in 7:
		cone_transforms.append(Transform3D(Basis.IDENTITY,
			Vector3(14.0 + float(i) * 2.4, 0.45, -21.8)))
		cone_transforms.append(Transform3D(Basis.IDENTITY,
			Vector3(14.0 + float(i) * 2.4, 0.45, -38.2)))
		_kit_prop(city, "TrafficCone",
			Vector3(-7.0 + float(i) * 2.3, 0.0, 39.5), 0.0, 1.0, 150.0)
		obstacles.append({"position": Vector3(-7.0 + float(i) * 2.3,
			0.0, 39.5), "radius": 0.34, "kind": "cone"})
		obstacles.append({"position": Vector3(14.0 + float(i) * 2.4,
			0.0, -21.8), "radius": 0.34, "kind": "cone"})
		obstacles.append({"position": Vector3(14.0 + float(i) * 2.4,
			0.0, -38.2), "radius": 0.34, "kind": "cone"})
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.05
	cone_mesh.bottom_radius = 0.34
	cone_mesh.height = 0.9
	cone_mesh.radial_segments = 10
	cone_mesh.material = MF.material(Color(1.0, 0.45, 0.12), 0.8)
	MF.multimesh(city, cone_mesh, cone_transforms, false, 170.0)
	for i in 3:
		_kit_prop(city, "RoadBarrier",
			Vector3(16.0 + float(i) * 5.0, 0.0, -21.5), 0.0, 1.0, 160.0)
		obstacles.append({"position": Vector3(16.0 + float(i) * 5.0,
			0.0, -21.5), "radius": 1.15, "kind": "barrier_x"})
	MF.box(city, Vector3(5.2, 0.95, 0.18), Vector3(21.0, 3.4, -21.35),
		Color(0.16, 0.08, 0.06), 0.55, 0.25)
	for sign_x in [18.8, 23.2]:
		MF.cylinder(city, 0.06, 0.08, 3.0, Vector3(sign_x, 1.5, -21.4),
			Color(0.35, 0.38, 0.42), 8)
		obstacles.append({"position": Vector3(sign_x, 0.0, -21.4),
			"radius": 0.32, "kind": "sign"})
	MF.sign_label(city, "ROAD BLOCKED", Vector3(21.0, 3.4, -21.2), PI,
		Color(1.0, 0.55, 0.3), 0.009, 110)
	# Market fire: flame cones, smoke, one flickering light.
	var fire := Node3D.new()
	fire.name = "MarketFire"
	fire.position = Vector3(13.4, 0.0, -4.0)
	city.add_child(fire)
	for i in 7:
		var flame := MF.cone(fire, rng.randf_range(0.35, 0.65),
			rng.randf_range(1.4, 2.6),
			Vector3(rng.randf_range(-0.7, 0.7),
				rng.randf_range(0.8, 1.4), rng.randf_range(-1.4, 1.4)),
			Color(1.0, 0.42, 0.1), 8)
		flame.material_override = MF.unique_material(
			Color(1.0, 0.42, 0.1), 0.4, 2.4)
		result["fire_nodes"].append(flame)
		var smoke := MF.sphere(fire, rng.randf_range(0.6, 1.0),
			Vector3(rng.randf_range(-0.5, 0.5), 3.0 + float(i) * 0.55,
				rng.randf_range(-1.0, 1.0)),
			Color(0.22, 0.22, 0.24, 0.42), 0.0,
			Vector3(1.0, 0.72, 1.0))
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		result["fire_nodes"].append(smoke)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.5, 0.18)
	fire_light.light_energy = 2.2
	fire_light.omni_range = 16.0
	fire_light.position = Vector3(0.0, 2.4, 0.0)
	fire.add_child(fire_light)
	result["fire_nodes"].append(fire_light)
	events["market_fire"] = {
		"node": fire, "position": fire.position, "zone_id": "market"}
	obstacles.append({"position": fire.position, "radius": 1.8,
		"kind": "fire"})
	# Power outage transformer with emergency red lamps downtown.
	var transformer := Node3D.new()
	transformer.name = "PowerOutage"
	transformer.position = Vector3(11.8, 0.0, -126.0)
	city.add_child(transformer)
	MF.cylinder(transformer, 0.14, 0.18, 7.6, Vector3(0, 3.8, 0),
		Color(0.3, 0.24, 0.18), 9)
	MF.box(transformer, Vector3(1.3, 1.5, 0.9), Vector3(0, 6.4, 0),
		Color(0.22, 0.3, 0.34), 0.6)
	for i in 3:
		var spark := MF.sphere(transformer, 0.13,
			Vector3(-0.5 + float(i) * 0.5, 7.35, 0.0),
			Color(0.65, 0.9, 1.0), 3.0)
		result["fire_nodes"].append(spark)
	MF.sign_label(transformer, "POWER OUT", Vector3(-0.4, 4.6, 0.0),
		-PI * 0.5, Color(1.0, 0.45, 0.35), 0.008, 96)
	events["power_outage"] = {
		"node": transformer, "position": transformer.position,
		"zone_id": "glass_downtown"}
	obstacles.append({"position": transformer.position, "radius": 0.8,
		"kind": "transformer"})
	# Calm vista garden at the south gate: planters, benches, arch sign.
	var garden := Node3D.new()
	garden.name = "SouthGardenVista"
	garden.position = Vector3(-12.5, 0.0, 158.0)
	city.add_child(garden)
	for i in 4:
		MF.city_kit_piece(garden, "PlanterBox",
			Vector3(0.0, 0.0, -6.0 + float(i) * 4.0), PI * 0.5,
			1.1, 170.0, true)
		obstacles.append({"position": garden.position +
			Vector3(0.0, 0.0, -6.0 + float(i) * 4.0),
			"radius": 1.0, "kind": "planter"})
	MF.box(garden, Vector3(0.18, 0.95, 5.2), Vector3(0.35, 3.6, 0.0),
		Color(0.08, 0.16, 0.1), 0.55, 0.2)
	for post_z in [-2.2, 2.2]:
		MF.cylinder(garden, 0.07, 0.09, 3.6, Vector3(0.25, 1.8, post_z),
			Color(0.35, 0.38, 0.42), 8)
		obstacles.append({"position": garden.position +
			Vector3(0.25, 0.0, post_z), "radius": 0.32, "kind": "sign"})
	MF.sign_label(garden, "SOUTH GARDEN", Vector3(0.6, 3.6, 0.0),
		PI * 0.5, Color(0.75, 0.95, 0.6), 0.009, 110)
	events["calm_vista"] = {
		"node": garden, "position": garden.position,
		"zone_id": "south_shelter"}


static func _build_pickups(city: Node3D, result: Dictionary) -> void:
	# Visible ammo, health and reward pickups. Each has an Area3D in the
	# pickup group with kind and id metadata for gameplay to consume.
	for data in EnvironmentData.PICKUP_LOCATIONS:
		var kind := String(data["kind"])
		var holder := Node3D.new()
		holder.name = "Pickup_" + String(data["id"])
		holder.position = data["position"]
		city.add_child(holder)
		if kind == "ammo":
			MF.box(holder, Vector3(0.85, 0.55, 0.6), Vector3.ZERO,
				Color(0.2, 0.42, 0.24), 0.7)
			MF.box(holder, Vector3(0.9, 0.14, 0.65), Vector3(0, 0.34, 0),
				Color(0.16, 0.32, 0.18), 0.7)
			MF.box(holder, Vector3(0.5, 0.2, 0.06), Vector3(0, 0.05, -0.33),
				Color(1.0, 0.72, 0.15), 0.5, 0.8)
			MF.sign_label(holder, "AMMO", Vector3(0, 0.95, 0), 0.0,
				Color(0.75, 1.0, 0.65), 0.006, 80, true)
		elif kind == "health":
			MF.box(holder, Vector3(0.8, 0.55, 0.55), Vector3.ZERO,
				Color(0.94, 0.95, 0.96), 0.6)
			MF.box(holder, Vector3(0.18, 0.44, 0.06), Vector3(0, 0, -0.3),
				Color(0.92, 0.16, 0.16), 0.5, 0.7)
			MF.box(holder, Vector3(0.44, 0.18, 0.06), Vector3(0, 0, -0.3),
				Color(0.92, 0.16, 0.16), 0.5, 0.7)
			MF.sign_label(holder, "MED", Vector3(0, 0.95, 0), 0.0,
				Color(1.0, 0.75, 0.75), 0.006, 80, true)
		else:
			var token := MF.cylinder(holder, 0.42, 0.42, 0.1,
				Vector3.ZERO, Color(1.0, 0.78, 0.18), 5, 1.6)
			token.rotation.x = PI * 0.5
			MF.sphere(holder, 0.16, Vector3.ZERO,
				Color(1.0, 0.9, 0.4), 2.0)
			MF.sign_label(holder, "STAR", Vector3(0, 0.95, 0), 0.0,
				Color(1.0, 0.88, 0.45), 0.006, 80, true)
		var area := Area3D.new()
		area.name = "PickupArea"
		area.set_meta("kind", kind)
		area.set_meta("pickup_id", String(data["id"]))
		area.set_meta("zone_id", String(data["zone_id"]))
		area.add_to_group("pickup")
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 1.35
		shape.shape = sphere
		area.add_child(shape)
		holder.add_child(area)
		result["pickups"].append({
			"id": String(data["id"]), "kind": kind,
			"zone_id": String(data["zone_id"]),
			"position": data["position"], "node": holder, "area": area,
			"base_y": float((data["position"] as Vector3).y),
		})
