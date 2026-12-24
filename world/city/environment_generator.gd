class_name EnvironmentGenerator
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")


var monster_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	monster_controller = dependencies["monster"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies.get("state")

var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var player_shadow: MeshInstance3D
var monster_shadow: MeshInstance3D
var cloud_layer: Node3D
var sky_material: ShaderMaterial
var reflection_probes: Array = []
var _act_time_current := 0.0
var _act_time_target := 0.0
var _quality_profile: Dictionary = {}

func _build_environment() -> void:
	# One sun, a downscaled 1K clean CC0 Poly Haven pure sky, depth
	# fog and AgX. The procedural sky shader remains the fallback if
	# the HDR ever fails to import. Depth fog starts past normal
	# combat range, which separates skyline and far avenue without
	# washing the hero or the monster.
	var profile: Dictionary = EnvironmentData.LIGHTING_PROFILE
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38.0, -38.0, 0.0)
	sun.light_energy = float(profile["sun_energy"])
	sun.light_color = profile["sun_color"]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.86
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 0.65
	sun.shadow_opacity = float(profile["shadow_opacity"])
	sun.shadow_blur = 1.15
	sun.shadow_contact_shadows_allow = true
	sun.shadow_contact_shadows_blur = 1.15
	add_child(sun)
	var env := Environment.new()
	var sky := Sky.new()
	sky_material = RF.sky_material()
	# Edenfall uses the original procedural dusk sky as the visible
	# sky. The daylight panorama remains credited in the asset ledger
	# but no longer fights the act lighting or reflection probes.
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3(0.0, -0.62, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(profile["ambient_energy"])
	env.ambient_light_color = Color(0.62, 0.76, 0.82)
	env.background_energy_multiplier = float(profile["background_energy"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = profile["fog_color"]
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = float(profile["fog_sun_scatter"])
	env.fog_density = float(profile["fog_density"])
	env.fog_depth_begin = float(profile["fog_begin"])
	env.fog_depth_end = float(profile["fog_end"])
	env.fog_depth_curve = 1.15
	env.fog_aerial_perspective = float(profile["fog_aerial_perspective"])
	env.fog_sky_affect = 0.35
	# AgX keeps saturated weapon and sign colors from clipping into neon
	# while skin, asphalt and glass stay natural. Exposure and contrast
	# stay close to neutral on purpose.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(profile["exposure"])
	env.tonemap_agx_white = 8.0
	env.tonemap_agx_contrast = 1.12
	env.adjustment_enabled = true
	env.adjustment_saturation = float(profile["saturation"])
	env.adjustment_contrast = float(profile["contrast"])
	env.glow_enabled = false
	env.glow_intensity = float(profile["glow_intensity"])
	env.glow_strength = 0.58
	env.glow_bloom = 0.015
	env.glow_hdr_threshold = float(profile["glow_threshold"])
	world_environment = WorldEnvironment.new()
	world_environment.environment = env
	add_child(world_environment)
	# Kept as an empty named node for scene contract checks. Clouds and
	# the sun now live in the sky shader, not in sphere meshes.
	cloud_layer = Node3D.new()
	cloud_layer.name = "CloudLayer"
	add_child(cloud_layer)
	_build_reflection_probes()
	# Soft radial contact shadows ground the hero and monster even where
	# the shadow map is coarse or quality scaling shortens its range.
	player_shadow = _contact_shadow(0.62)
	monster_shadow = _contact_shadow(7.2)
	_apply_act_time_of_day(0.0)


func _build_reflection_probes() -> void:
	# Static probes along the avenue. Update once keeps Android cost at
	# load time only; Medium enables the middle three, High all five,
	# Low none and falls back to sky reflection.
	reflection_probes.clear()
	for z in [-120.0, -60.0, 0.0, 60.0, 120.0]:
		var probe := ReflectionProbe.new()
		probe.name = "AvenueReflectionProbe"
		probe.position = Vector3(0.0, 7.0, z)
		probe.size = Vector3(42.0, 30.0, 72.0)
		probe.origin_offset = Vector3(0.0, 2.0, 0.0)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.intensity = 0.82
		probe.blend_distance = 10.0
		probe.max_distance = 180.0
		probe.box_projection = true
		probe.interior = false
		probe.enable_shadows = false
		probe.mesh_lod_threshold = 4.0
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		probe.visible = false
		add_child(probe)
		reflection_probes.append(probe)


func apply_quality_profile(profile: Dictionary) -> void:
	_quality_profile = profile.duplicate()
	if world_environment != null and world_environment.environment != null:
		world_environment.environment.glow_enabled = bool(profile.get("glow", false))
	var enabled := int(profile.get("reflection_probes", 0))
	var probe_order := [2, 1, 3, 0, 4]
	for i in reflection_probes.size():
		(reflection_probes[i] as ReflectionProbe).visible = false
	for order_i in mini(enabled, probe_order.size()):
		var probe_index := int(probe_order[order_i])
		if probe_index < reflection_probes.size():
			(reflection_probes[probe_index] as ReflectionProbe).visible = true
	if sky_material != null:
		sky_material.set_shader_parameter("cloud_coverage",
			float(profile.get("cloud_coverage", 0.46)))
	var wet_tier := int(profile.get("wet_reflection_tier", 1))
	for tier in 3:
		for node in get_tree().get_nodes_in_group(
				"wet_reflection_tier_%d" % tier):
			(node as Node3D).visible = tier <= wet_tier


func set_act_time_of_day(act_index: int, immediate: bool = false) -> void:
	_act_time_target = clampf(float(act_index), 0.0, 6.0)
	if immediate:
		_act_time_current = _act_time_target
		_apply_act_time_of_day(_act_time_current)


func _apply_act_time_of_day(value: float) -> void:
	if sun == null or world_environment == null:
		return
	var lower := int(floor(clampf(value, 0.0, 6.0)))
	var upper := mini(lower + 1, 6)
	var t := clampf(value - float(lower), 0.0, 1.0)
	var a: Dictionary = EnvironmentData.act_time_of_day(lower)
	var b: Dictionary = EnvironmentData.act_time_of_day(upper)
	sun.rotation_degrees = Vector3(
		lerpf(float(a["sun_pitch"]), float(b["sun_pitch"]), t),
		lerpf(float(a["sun_yaw"]), float(b["sun_yaw"]), t), 0.0)
	sun.light_energy = lerpf(float(a["sun_energy"]),
		float(b["sun_energy"]), t)
	sun.light_color = (a["sun_color"] as Color).lerp(b["sun_color"], t)
	var env := world_environment.environment
	env.ambient_light_energy = lerpf(float(a["ambient"]),
		float(b["ambient"]), t)
	env.background_energy_multiplier = lerpf(
		float(a.get("background_energy", 0.76)),
		float(b.get("background_energy", 0.52)), t)
	env.fog_light_color = (a["fog_color"] as Color).lerp(b["fog_color"], t)
	var act_t := clampf(value / 6.0, 0.0, 1.0)
	env.fog_density = lerpf(0.00042, 0.00052, act_t)
	env.glow_intensity = lerpf(0.12, 0.16, act_t)
	if sky_material != null:
		sky_material.set_shader_parameter("sky_top",
			(a["sky_top"] as Color).lerp(b["sky_top"], t))
		sky_material.set_shader_parameter("sky_horizon",
			(a["sky_horizon"] as Color).lerp(b["sky_horizon"], t))
		sky_material.set_shader_parameter("sun_color",
			sun.light_color)
		var dusk_t := clampf(value / 6.0, 0.0, 1.0)
		sky_material.set_shader_parameter("cloud_color",
			Color(0.64, 0.67, 0.70).lerp(Color(0.46, 0.50, 0.58), dusk_t))
		sky_material.set_shader_parameter("cloud_shadow",
			Color(0.30, 0.38, 0.46).lerp(Color(0.18, 0.25, 0.34), dusk_t))
		sky_material.set_shader_parameter("ground_horizon",
			Color(0.32, 0.40, 0.44).lerp(Color(0.20, 0.29, 0.34), dusk_t))
		sky_material.set_shader_parameter("energy",
			lerpf(1.02, 0.84, dusk_t))


func _contact_shadow(radius: float) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(radius * 2.0, radius * 2.0)
	mesh.orientation = QuadMesh.FACE_Y
	mesh.material = RF.contact_shadow_material()
	var node := MeshInstance3D.new()
	node.name = "SoftContactShadow"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _update_world_dressing(delta: float) -> void:
	# Foliage motion lives in the wind shader through baked COLOR.r
	# weights. Rotating whole canopies read as rigid rocking, so the
	# old canopy sine is gone.
	if game_state != null:
		set_act_time_of_day(int(game_state.act_index))
	if absf(_act_time_current - _act_time_target) > 0.001:
		_act_time_current = move_toward(_act_time_current,
			_act_time_target, delta * 0.035)
		_apply_act_time_of_day(_act_time_current)
	if player_shadow != null and player_state.player != null:
		player_shadow.global_position = Vector3(player_state.player.global_position.x,
			0.12, player_state.player.global_position.z)
		var air := clampf(player_state.player.global_position.y, 0.0, 4.0)
		var ground_scale := 1.0 - air * 0.07
		player_shadow.scale = Vector3(ground_scale, 1.0, ground_scale)
	if monster_shadow != null and monster_controller.monster_root != null:
		monster_shadow.global_position = Vector3(monster_controller.monster_root.position.x,
			0.11, monster_controller.monster_root.position.z)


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


## Kit prop in a ground origin holder. When obstacles and a kind are
## given, the obstacle dictionary carries the holder node and prop
## height so destruction topples the actual mesh along the impact
## vector instead of spawning a fake copy beside a standing prop.
static func _kit_prop(city: Node3D, piece_name: String, pos: Vector3,
		yaw: float, scale_factor: float = 1.0,
		visibility_end: float = 170.0, obstacles: Array = [],
		kind: String = "", radius: float = 0.4,
		height: float = 1.0) -> Node3D:
	var holder := Node3D.new()
	holder.name = piece_name + "Prop"
	holder.position = pos
	holder.rotation.y = yaw
	city.add_child(holder)
	var piece := MF.city_kit_piece(holder, piece_name, Vector3.ZERO,
		0.0, scale_factor, visibility_end, true)
	if piece == null:
		# Procedural stand in so the prop still exists to topple.
		MF.cylinder(holder, radius * 0.55, radius * 0.7, height,
			Vector3(0.0, height * 0.5, 0.0), Color(0.35, 0.38, 0.42), 8)
	if kind != "":
		obstacles.append({"position": pos, "radius": radius,
			"kind": kind, "node": holder, "height": height})
	return holder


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
				# Snapped trunk stub and soil mound, revealed when
				# the tree breaks. Parented to the city, not the
				# falling holder, so the stub stays standing.
				var stub := Node3D.new()
				stub.name = "SnapStub"
				stub.position = holder.position
				stub.visible = false
				city.add_child(stub)
				var stub_trunk := MF.cylinder(stub, 0.20, 0.34, 1.15,
					Vector3(0.0, 0.57, 0.0), Color(0.36, 0.26, 0.18), 9)
				stub_trunk.rotation.z = 0.14
				MF.cylinder(stub, 0.85, 1.05, 0.22,
					Vector3(0.0, 0.10, 0.0), Color(0.24, 0.18, 0.12), 12)
				registry.append({
					"id": "tree_%d" % tree_index, "kind": "tree",
					"node": holder, "collider": tree_collider, "weight": 3.0, "hp": 120.0,
					"stub_node": stub, "piece": piece,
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
	var lamp_obstacles: Array = []
	var z := -160.0
	while z <= 160.0:
		for side in [-1.0, 1.0]:
			var pole_index := lamp_poles.size()
			lamp_poles.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 10.1, 3.4, z)))
			var head := Transform3D(Basis.IDENTITY,
				Vector3(side * 9.4, 6.9, z))
			# Power outage event: downtown east lamps stay dark.
			var head_dark: bool = side > 0.0 and z < -105.0
			var head_index := dark_heads.size() if head_dark \
				else lamp_heads.size()
			if head_dark:
				dark_heads.append(head)
			else:
				lamp_heads.append(head)
			var obstacle := {"position": Vector3(side * 10.1, 0.0, z),
				"radius": 0.35, "kind": "lamp", "height": 6.8,
				"mm_pole_index": pole_index,
				"mm_head_index": head_index,
				"mm_head_dark": head_dark,
				"head_position": Vector3(side * 9.4, 6.9, z)}
			obstacles.append(obstacle)
			lamp_obstacles.append(obstacle)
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
	var pole_mm := MF.multimesh(city, pole_mesh, lamp_poles, true, 210.0)
	var head_mm := MF.multimesh(city,
		MF.box_mesh(Vector3(1.5, 0.18, 0.45), Color(1.0, 0.82, 0.52), 1.90),
		lamp_heads, false, 210.0)
	var dark_head_mm: MultiMeshInstance3D = null
	if not dark_heads.is_empty():
		dark_head_mm = MF.multimesh(city,
			MF.box_mesh(Vector3(1.5, 0.18, 0.45), Color(0.16, 0.17, 0.2)),
			dark_heads, false, 210.0)
	# Toppling a batched lamp hides its two instances and drops the
	# same pole and head as a fallen mesh, so the standing lamp is
	# gone from its spot rather than duplicated beside the wreck.
	for obstacle in lamp_obstacles:
		obstacle["mm_pole"] = pole_mm
		obstacle["mm_head"] = dark_head_mm \
			if bool(obstacle["mm_head_dark"]) else head_mm
	# Plaza and shelter lamps use the reprocessed clean curved lamp.
	# Its arm reaches toward local minus Z, so the yaw points the arm
	# back over the avenue from either sidewalk.
	for pos_yaw in [[Vector3(-11.5, 0, 38.0), -PI * 0.5],
			[Vector3(11.5, 0, 58.0), PI * 0.5],
			[Vector3(13.2, 0, -80.0), PI * 0.5],
			[Vector3(-13.2, 0, 156.0), -PI * 0.5]]:
		_kit_prop(city, "CurvedStreetLamp", pos_yaw[0], float(pos_yaw[1]),
			1.0, 190.0, obstacles, "lamp", 0.38, 6.0)
	# Utility poles line the side streets behind the hero frontage.
	# They stay sparse for the Android Low draw call budget and carry
	# the same topple obstacle contract as lamps.
	for i in 8:
		var side := 1.0 if i % 2 == 0 else -1.0
		_kit_prop(city, "ElectricityPole",
			Vector3(side * 27.0, 0.0, -140.0 + float(i) * 40.0),
			0.0, 1.0, 220.0, obstacles, "lamp", 0.5, 6.8)


static func _build_traffic_lights(city: Node3D, obstacles: Array,
		result: Dictionary) -> void:
	# One kit traffic light per intersection corner. Glow spheres carry
	# group metadata so TrafficManager drives the visible state.
	var lamp_colors := {
		"red": Color(0.92, 0.24, 0.16), "amber": Color(0.95, 0.58, 0.18),
		"green": Color(0.28, 0.78, 0.42),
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
					"kind": "traffic_light", "node": holder,
					"height": 5.6})


static func _build_district_props(city: Node3D, rng: RandomNumberGenerator,
		registry: Array, obstacles: Array, result: Dictionary) -> void:
	# District gateway signs at zone boundaries.
	for zone in EnvironmentData.ZONES:
		var z := float(zone["z_min"]) + 3.0
		if z < -165.0:
			continue
		for side in [-1.0, 1.0]:
			var sign_holder := _kit_prop(city, "CitySign",
				Vector3(side * 11.6, 0.0, z), -side * PI * 0.5, 1.0,
				180.0, obstacles, "sign", 0.42, 4.8)
			# Board and label ride the sign holder so the whole
			# assembly topples together, nothing floats behind.
			var zone_board := MF.box(sign_holder, Vector3(5.8, 1.05, 0.18),
				Vector3(0.0, 4.1, 0.15), Color(0.08, 0.12, 0.2), 0.55, 0.25)
			zone_board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			MF.sign_label(sign_holder, String(zone["display_name"]).to_upper(),
				Vector3(0.0, 4.1, 0.4), PI,
				(zone["accent"] as Color).lightened(0.3), 0.0085, 96)
	# Cross street name signs.
	for cross in EnvironmentData.CROSS_STREETS:
		var cross_z := float(cross["z"])
		for side in [-1.0, 1.0]:
			var cross_holder := _kit_prop(city, "CrosswalkSign",
				Vector3(side * 11.4, 0.0, cross_z - 10.5),
				-side * PI * 0.5, 1.0, 170.0, obstacles, "sign",
				0.38, 4.2)
			MF.box(cross_holder, Vector3(4.6, 0.82, 0.16),
				Vector3(0.0, 3.6, 0.15), Color(0.08, 0.12, 0.2), 0.55, 0.2)
			MF.sign_label(cross_holder, String(cross["name"]).to_upper(),
				Vector3(0.0, 3.6, 0.4), PI, Color.WHITE, 0.0075, 96)
	# Stop signs face avenue traffic at each cross street corner.
	for cross in EnvironmentData.CROSS_STREETS:
		var stop_z := float(cross["z"])
		for side in [-1.0, 1.0]:
			_kit_prop(city, "StopSign",
				Vector3(side * 11.3, 0.0, stop_z + side * 10.8),
				PI * 0.5, 1.0, 170.0, obstacles, "sign", 0.38, 2.4)
	# Transit: bus stops, taxi rank sign, benches, bins.
	for pos_yaw in [[Vector3(12.6, 0, -98.0), -PI * 0.5],
			[Vector3(-12.6, 0, -80.0), PI * 0.5],
			[Vector3(12.6, 0, 98.0), -PI * 0.5]]:
		_kit_prop(city, "BusStop", pos_yaw[0], float(pos_yaw[1]),
			1.0, 180.0, obstacles, "bus_stop", 1.4, 2.6)
	# Market stalls with striped canopies and crate stacks.
	var crate_transforms: Array = []
	var stall_colors := [Color(0.58, 0.40, 0.34), Color(0.36, 0.50, 0.52),
		Color(0.64, 0.52, 0.34), Color(0.42, 0.54, 0.42)]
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
			"kind": "market_stall", "node": stall, "height": 2.6})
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
			-PI * 0.5 if pos.x > 0.0 else PI * 0.5, 1.0, 160.0,
			obstacles, "bench", 0.9, 1.0)
	for pos in [Vector3(12.8, 0, -24.0), Vector3(-12.8, 0, 2.0),
			Vector3(12.8, 0, 56.0), Vector3(-12.8, 0, 118.0),
			Vector3(12.8, 0, 146.0), Vector3(-12.8, 0, -142.0)]:
		_kit_prop(city, "PlanterBox", pos,
			-PI * 0.5 if pos.x > 0.0 else PI * 0.5, 1.0, 160.0,
			obstacles, "planter", 1.0, 0.8)
	for i in 8:
		var side := 1.0 if i % 2 == 0 else -1.0
		var z := -140.0 + float(i) * 38.0
		_kit_prop(city, "FireHydrant", Vector3(side * 10.8, 0.0, z),
			0.0, 1.0, 140.0, obstacles, "hydrant", 0.34, 0.9)
		_kit_prop(city, "TrashBin", Vector3(-side * 11.2, 0.0, z + 9.0),
			0.0, 1.0, 140.0, obstacles, "bin", 0.42, 1.0)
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
				"radius": 1.1, "kind": "dumpster", "node": dumpster,
				"height": 1.25, "pivot_y": 0.65})
		_kit_prop(city, "RoadBarrier", Vector3(side * 15.8, 0.0, z + 2.9),
			PI * 0.5, 1.0, 150.0, obstacles, "barrier_z", 1.15, 1.05)
		var alley_sign := Node3D.new()
		alley_sign.name = "AlleyRouteSign"
		alley_sign.position = Vector3(side * 12.55, 0.0, z)
		alley_sign.rotation.y = -side * PI * 0.5
		city.add_child(alley_sign)
		obstacles.append({"position": alley_sign.position,
			"radius": 0.32, "kind": "sign", "node": alley_sign,
			"height": 3.5})
		MF.box(alley_sign, Vector3(3.8, 0.78, 0.16),
			Vector3(0.0, 3.1, 0.1), Color(0.08, 0.12, 0.2), 0.55, 0.2)
		MF.cylinder(alley_sign, 0.06, 0.08, 3.1, Vector3(0.0, 1.55, 0.0),
			Color(0.35, 0.38, 0.42), 8)
		MF.sign_label(alley_sign, "ALLEY ROUTE",
			Vector3(0.0, 3.1, 0.35), PI,
			Color(1.0, 0.85, 0.4), 0.0075, 96)
	# School yard fence and hospital queue barriers.
	var fence := Node3D.new()
	fence.name = "SchoolFence"
	fence.position = Vector3(-13.4, 0.0, 109.6)
	city.add_child(fence)
	for i in 7:
		MF.box(fence, Vector3(0.12, 1.15, 0.12),
			Vector3(0.0, 0.58, -9.6 + float(i) * 3.2),
			Color(0.55, 0.58, 0.62), 0.6)
	MF.box(fence, Vector3(0.08, 0.1, 20.0), Vector3(0.0, 1.12, 0.0),
		Color(0.55, 0.58, 0.62), 0.6)
	obstacles.append({"position": fence.position,
		"radius": 1.0, "kind": "fence_z", "node": fence,
		"height": 1.15})
	for i in 4:
		_kit_prop(city, "RoadBarrier",
			Vector3(12.9, 0.0, 103.0 + float(i) * 4.2), -PI * 0.5,
			1.0, 150.0, obstacles, "barrier_z", 1.15, 1.05)


static func _build_event_props(city: Node3D, rng: RandomNumberGenerator,
		obstacles: Array, result: Dictionary) -> void:
	var events: Dictionary = result["event_props"]
	# Evacuation bus on Station Row, doors facing the sidewalk queue.
	# Dedicated bus piece when the kit provides one, otherwise the
	# van at a sane uniform scale. Exactly four wheels either way,
	# and no runtime overlay wheel geometry.
	var bus := Node3D.new()
	bus.name = "EvacuationBus"
	bus.position = Vector3(24.0, 0.05, -85.6)
	bus.rotation.y = PI * 0.5
	city.add_child(bus)
	var bus_info := VehicleController.build_bus(bus)
	var bus_size: Vector3 = bus_info.get("size",
		Vector3(2.05, 1.55, 5.1))
	var sign_y := bus_size.y + 0.55
	MF.box(bus, Vector3(2.6, 0.7, 0.18),
		Vector3(0.0, sign_y, bus_size.z * 0.5 + 0.05),
		Color(0.1, 0.45, 0.95), 0.4, 0.8)
	MF.sign_label(bus, "EVAC BUS",
		Vector3(0.0, sign_y, bus_size.z * 0.5 + 0.2), PI,
		Color.WHITE, 0.01, 128)
	MF.box(bus, Vector3(0.14, 1.9, 1.1),
		Vector3(bus_size.x * 0.5 + 0.04, 1.15, 1.4),
		Color(0.75, 0.82, 0.9), 0.4)
	events["evacuation_bus"] = {
		"node": bus, "position": bus.position, "zone_id": "transit",
		"door": Vector3(24.0, 0.1, -82.6),
		"wheel_count": int(bus_info.get("wheel_count", 4)),
		"variant": String(bus_info.get("variant", ""))}
	bus.set_meta("no_merge", true)
	obstacles.append({"position": bus.position, "radius": 3.2,
		"kind": "evac_bus", "size": bus_size})
	for i in 4:
		_kit_prop(city, "ConstructionBarrier",
			Vector3(17.0 + float(i) * 4.6, 0.0, -79.8), PI * 0.5, 1.0,
			160.0, obstacles, "barrier_x", 1.15, 1.0)
	# Blocked road on Market Street: wrecked car, barriers and cones.
	var wreck := Node3D.new()
	wreck.name = "BlockedRoadWreck"
	wreck.rotation = Vector3(0.12, 0.7, 0.38)
	# Rest height from the tilted box so the low corner sits on the
	# asphalt instead of sinking through it.
	wreck.position = Vector3(21.0, VehicleController.tilted_rest_y(
		wreck.rotation, Vector3(1.95, 1.35, 4.65), 0.75), -25.4)
	city.add_child(wreck)
	MF.city_kit_piece(wreck, "Car", Vector3.ZERO, 0.0, 1.0, 190.0, true)
	events["blocked_road"] = {
		"node": wreck, "position": Vector3(21.0, 0.0, -25.4),
		"zone_id": "market"}
	wreck.set_meta("no_merge", true)
	obstacles.append({"position": wreck.position, "radius": 2.6,
		"kind": "wreck"})
	var cone_transforms: Array = []
	var cone_obstacles: Array = []
	for i in 7:
		cone_transforms.append(Transform3D(Basis.IDENTITY,
			Vector3(14.0 + float(i) * 2.4, 0.45, -21.8)))
		cone_transforms.append(Transform3D(Basis.IDENTITY,
			Vector3(14.0 + float(i) * 2.4, 0.45, -38.2)))
		_kit_prop(city, "TrafficCone",
			Vector3(-7.0 + float(i) * 2.3, 0.0, 39.5), 0.0, 1.0,
			150.0, obstacles, "cone", 0.34, 0.9)
		for cone_z in [-21.8, -38.2]:
			var cone_obstacle := {
				"position": Vector3(14.0 + float(i) * 2.4, 0.0, cone_z),
				"radius": 0.34, "kind": "cone", "height": 0.9,
				"mm_cone_index": cone_obstacles.size()}
			obstacles.append(cone_obstacle)
			cone_obstacles.append(cone_obstacle)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.05
	cone_mesh.bottom_radius = 0.34
	cone_mesh.height = 0.9
	cone_mesh.radial_segments = 10
	cone_mesh.material = MF.material(Color(1.0, 0.45, 0.12), 0.8)
	var cone_mm := MF.multimesh(city, cone_mesh, cone_transforms,
		false, 170.0)
	for cone_obstacle in cone_obstacles:
		cone_obstacle["mm_cone"] = cone_mm
	for i in 3:
		_kit_prop(city, "ConstructionBarrier",
			Vector3(16.0 + float(i) * 5.0, 0.0, -21.5), PI * 0.5, 1.0,
			160.0, obstacles, "barrier_x", 1.15, 1.0)
	# Construction dressing around the blocked road. Every visible
	# piece enters the obstacle registry so contact destruction can
	# topple it instead of leaving a ghost prop standing.
	for i in 3:
		_kit_prop(city, "ConstructionFence",
			Vector3(15.5 + float(i) * 3.1, 0.0, -39.2), PI * 0.5, 1.0,
			160.0, obstacles, "barrier_x", 1.5, 1.4)
	_kit_prop(city, "ConstructionLight", Vector3(13.6, 0.0, -20.6),
		0.0, 1.0, 160.0, obstacles, "sign", 0.4, 1.8)
	_kit_prop(city, "ConstructionLight", Vector3(28.4, 0.0, -39.4),
		PI, 1.0, 160.0, obstacles, "sign", 0.4, 1.8)
	for i in 5:
		_kit_prop(city, "ConstructionCone",
			Vector3(13.8 + float(i) * 3.4, 0.0, -19.7), 0.0, 1.0,
			150.0, obstacles, "cone", 0.34, 0.75)
	var blocked_sign := Node3D.new()
	blocked_sign.name = "RoadBlockedSign"
	blocked_sign.position = Vector3(21.0, 0.0, -21.4)
	city.add_child(blocked_sign)
	MF.box(blocked_sign, Vector3(5.2, 0.95, 0.18),
		Vector3(0.0, 3.4, 0.05), Color(0.16, 0.08, 0.06), 0.55, 0.25)
	for post_x in [-2.2, 2.2]:
		MF.cylinder(blocked_sign, 0.06, 0.08, 3.0,
			Vector3(post_x, 1.5, 0.0), Color(0.35, 0.38, 0.42), 8)
		obstacles.append({"position": Vector3(21.0 + post_x, 0.0, -21.4),
			"radius": 0.32, "kind": "sign", "node": blocked_sign,
			"height": 3.9})
	MF.sign_label(blocked_sign, "ROAD BLOCKED", Vector3(0.0, 3.4, 0.2),
		PI, Color(1.0, 0.55, 0.3), 0.009, 110)
	# Market fire: billboard flame and smoke emitters, ember sparks,
	# charred crates and a soft scorch stain. No flame cones and no
	# smoke spheres. The light flicker uses layered smooth noise in
	# CityBuilder instead of scale pulsing solid geometry.
	var fire := Node3D.new()
	fire.name = "MarketFire"
	fire.position = Vector3(13.4, 0.0, -4.0)
	city.add_child(fire)
	var scorch_mesh := QuadMesh.new()
	scorch_mesh.size = Vector2(5.6, 6.8)
	scorch_mesh.orientation = QuadMesh.FACE_Y
	scorch_mesh.material = RF.soft_disc_material("market_scorch",
		Color(0.035, 0.03, 0.028, 0.72), 1.0, 0.0, 0.22)
	var scorch := MeshInstance3D.new()
	scorch.name = "MarketScorch"
	scorch.mesh = scorch_mesh
	scorch.position = Vector3(0.0, 0.14, 0.0)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.add_child(scorch)
	for i in 5:
		var crate := MF.box(fire, Vector3(rng.randf_range(0.7, 1.15),
			rng.randf_range(0.45, 0.8), rng.randf_range(0.7, 1.1)),
			Vector3(rng.randf_range(-0.9, 0.9), 0.32,
				rng.randf_range(-1.5, 1.5)), Color(0.10, 0.075, 0.06), 0.98)
		crate.rotation.y = rng.randf_range(-0.7, 0.7)
		crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var flame := GPUParticles3D.new()
	flame.name = "MarketFlameBillboards"
	flame.amount = 42
	flame.lifetime = 0.78
	flame.local_coords = false
	flame.position = Vector3(0.0, 0.35, 0.0)
	flame.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 8, 10))
	var flame_process := ParticleProcessMaterial.new()
	flame_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flame_process.emission_box_extents = Vector3(0.85, 0.18, 1.55)
	flame_process.direction = Vector3(0.12, 1.0, 0.0)
	flame_process.spread = 13.0
	flame_process.initial_velocity_min = 2.3
	flame_process.initial_velocity_max = 3.9
	flame_process.gravity = Vector3(0.25, 1.35, 0.0)
	flame_process.damping_min = 0.4
	flame_process.damping_max = 0.9
	flame_process.scale_min = 0.62
	flame_process.scale_max = 1.08
	flame_process.scale_curve = RF.curve_texture("market_flame_scale",
		[[0.0, 0.72], [0.35, 1.0], [1.0, 0.18]])
	flame_process.color_ramp = RF.gradient_texture("market_flame",
		[[0.0, Color(1.0, 0.86, 0.42, 0.78)],
		[0.42, Color(1.0, 0.42, 0.10, 0.62)],
		[1.0, Color(0.55, 0.10, 0.03, 0.0)]])
	flame.process_material = flame_process
	var flame_mesh := QuadMesh.new()
	flame_mesh.size = Vector2(0.85, 1.55)
	flame_mesh.material = RF.particle_material("market_flame",
		RF.flame_texture(), Color.WHITE, 1.65, false)
	flame.draw_pass_1 = flame_mesh
	fire.add_child(flame)
	result["fire_nodes"].append(flame)
	var smoke := GPUParticles3D.new()
	smoke.name = "MarketSmokeBillboards"
	smoke.amount = 44
	smoke.lifetime = 3.4
	smoke.local_coords = false
	smoke.position = Vector3(0.0, 2.15, 0.0)
	smoke.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 14, 16))
	var smoke_process := ParticleProcessMaterial.new()
	smoke_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke_process.emission_box_extents = Vector3(0.75, 0.25, 1.35)
	smoke_process.direction = Vector3(0.22, 1.0, 0.05)
	smoke_process.spread = 10.0
	smoke_process.initial_velocity_min = 1.25
	smoke_process.initial_velocity_max = 2.15
	smoke_process.gravity = Vector3(0.34, 0.42, 0.0)
	smoke_process.damping_min = 0.08
	smoke_process.damping_max = 0.22
	smoke_process.scale_min = 0.85
	smoke_process.scale_max = 1.45
	smoke_process.scale_curve = RF.curve_texture("market_smoke_scale",
		[[0.0, 0.55], [0.45, 1.15], [1.0, 1.85]])
	smoke_process.color_ramp = RF.gradient_texture("market_smoke",
		[[0.0, Color(0.16, 0.16, 0.17, 0.0)],
		[0.18, Color(0.15, 0.15, 0.16, 0.58)],
		[1.0, Color(0.34, 0.35, 0.37, 0.0)]])
	smoke_process.anim_speed_min = 0.72
	smoke_process.anim_speed_max = 1.05
	smoke_process.anim_offset_min = 0.0
	smoke_process.anim_offset_max = 0.72
	smoke.process_material = smoke_process
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2(2.5, 2.5)
	smoke_mesh.material = RF.particle_material("market_smoke",
		RF.flipbook_texture(), Color.WHITE, 0.0, true)
	smoke.draw_pass_1 = smoke_mesh
	fire.add_child(smoke)
	result["fire_nodes"].append(smoke)
	var embers := GPUParticles3D.new()
	embers.name = "MarketEmbers"
	embers.amount = 34
	embers.lifetime = 1.15
	embers.local_coords = false
	embers.position = Vector3(0.0, 0.65, 0.0)
	embers.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 8, 10))
	var ember_process := ParticleProcessMaterial.new()
	ember_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ember_process.emission_box_extents = Vector3(0.8, 0.15, 1.45)
	ember_process.direction = Vector3(0.25, 1.0, 0.0)
	ember_process.spread = 24.0
	ember_process.initial_velocity_min = 2.8
	ember_process.initial_velocity_max = 5.2
	ember_process.gravity = Vector3(0.2, -2.4, 0.0)
	ember_process.scale_min = 0.55
	ember_process.scale_max = 1.0
	ember_process.color_ramp = RF.gradient_texture("market_embers",
		[[0.0, Color(1.0, 0.78, 0.30, 1.0)],
		[1.0, Color(1.0, 0.28, 0.05, 0.0)]])
	ember_process.particle_flag_align_y = true
	embers.process_material = ember_process
	var ember_mesh := QuadMesh.new()
	ember_mesh.size = Vector2(0.09, 0.42)
	ember_mesh.material = RF.particle_material("market_embers",
		RF.streak_texture(), Color.WHITE, 2.0, false)
	embers.draw_pass_1 = ember_mesh
	fire.add_child(embers)
	result["fire_nodes"].append(embers)
	var fire_light := OmniLight3D.new()
	fire_light.name = "MarketFireLight"
	fire_light.light_color = Color(1.0, 0.5, 0.18)
	fire_light.light_energy = 2.2
	fire_light.omni_range = 16.0
	fire_light.omni_attenuation = 1.35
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
		# Pickup bob and spin move the holder. Inside it, box, lid
		# and emissive mark collapse to two surfaces; label and area
		# are not mesh sources and stay live.
		var pickup_merge := Optimizer.merge_static_root(holder,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var pickup_mesh: Node3D = pickup_merge.get("node", null)
		if pickup_mesh is GeometryInstance3D:
			# Pickup label range is 90 m. The mesh follows it, so
			# roof and deck pickups across the avenue do not submit
			# two surfaces each from spawn.
			(pickup_mesh as GeometryInstance3D).visibility_range_end = 110.0
			pickup_mesh.set_meta("authored_visibility_end", 110.0)
		holder.set_meta("no_merge", true)
		result["pickups"].append({
			"id": String(data["id"]), "kind": kind,
			"zone_id": String(data["zone_id"]),
			"position": data["position"], "node": holder, "area": area,
			"base_y": float((data["position"] as Vector3).y),
		})
