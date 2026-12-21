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
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 0.08
	sun.shadow_opacity = float(profile["shadow_opacity"])
	sun.shadow_blur = 1.2
	add_child(sun)
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.44, 0.84)
	sky_mat.sky_horizon_color = Color(0.58, 0.72, 0.9)
	sky_mat.ground_bottom_color = Color(0.24, 0.26, 0.28)
	sky_mat.ground_horizon_color = Color(0.68, 0.78, 0.9)
	sky_mat.sun_angle_max = 16.0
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
	# Soft contact shadow discs ground the hero and monster even where the
	# shadow map is coarse or quality scaling shortens its range.
	player_shadow = _contact_shadow(0.55)
	monster_shadow = _contact_shadow(6.5)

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

func _update_world_dressing(_delta: float) -> void:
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
			var species := EnvironmentData.tree_species(tree_index)
			build_tree(holder, rng, species)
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
