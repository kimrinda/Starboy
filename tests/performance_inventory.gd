extends SceneTree
## Deterministic spawn inventory proxy. This is not a device draw call
## measurement: it counts visible mesh surfaces whose world AABB enters
## the fixed Edenfall camera frustum, plus shadow casters whose AABB
## center is inside the quality shadow distance from that camera.
## Usage:
## godot --headless --path . --script tests/performance_inventory.gd -- --quality=2

var _quality := 2
var _shadow_distance_override := -1.0


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			_quality = clampi(int(arg.trim_prefix("--quality=")), 0, 2)
		elif arg.begins_with("--shadow-distance="):
			_shadow_distance_override = float(arg.trim_prefix("--shadow-distance="))
	_run.call_deferred()


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main/main.tscn")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var deps: Dictionary = main.dependencies
	deps["settings"].settings["quality"] = _quality
	deps["settings"]._apply_settings()
	deps["manager"]._start_run(false)
	for i in 900:
		if String(deps["state"].state) == "playing":
			break
		await process_frame
	# Fixed Edenfall framing, matching the README staging route. Pause
	# ambient simulation after positioning so traffic and NPC placement
	# cannot drift between inventory runs.
	var player_state: Node = deps["player_state"]
	var monster: Node = deps["monster"]
	player_state.player.position = Vector3(1.7, 0.2, 22.0)
	player_state.cam_yaw = 0.04
	player_state.cam_pitch = 0.10
	monster.monster_root.position = Vector3(-1.2, 0.0, -36.0)
	monster.monster_root.rotation = Vector3.ZERO
	deps["state"].state = "paused"
	player_state.camera_rig.global_position = Vector3(2.5, 1.15, 28.4)
	player_state.camera.global_position = player_state.camera_rig.global_position
	player_state.camera.look_at(Vector3(0.4, 3.2, -30.0), Vector3.UP)
	player_state.camera.fov = 68.0
	player_state.camera.far = 520.0
	deps["settings"].current_visibility_distance = float(SettingsRules.quality_profile(_quality, "Android")["visibility_distance"])
	deps["settings"].apply_visibility_hooks()
	await process_frame
	player_state.player.position = Vector3(1.7, 0.2, 22.0)
	monster.monster_root.position = Vector3(-1.2, 0.0, -36.0)
	deps["movement"]._update_camera(1.0)
	var profile: Dictionary = SettingsRules.quality_profile(_quality, "Android")
	var shadow_distance := _shadow_distance_override if _shadow_distance_override > 0.0 else float(profile.get("shadow_distance", 115.0))
	var result := _inventory(main, player_state.camera, shadow_distance)
	result["shadow_distance"] = shadow_distance
	result["quality"] = _quality
	result["profile"] = profile
	result["camera_position"] = _vec(player_state.camera.global_position)
	result["method"] = "visible AABB frustum surfaces plus shadow casters inside shadow distance; MultiMesh counts one surface per batch and triangles per instance"
	print(JSON.stringify(result, "\t"))
	quit(0)


func _vec(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _inventory(main: Node, camera: Camera3D, shadow_distance: float) -> Dictionary:
	var totals := {
		"nodes": 0, "mesh_nodes": 0, "multimesh_nodes": 0,
		"multimesh_instances": 0, "surfaces": 0,
		"surface_instances": 0, "triangles": 0,
		"visible_mesh_nodes": 0, "visible_surfaces": 0,
		"frustum_nodes": 0, "frustum_surfaces": 0,
		"frustum_triangles": 0, "shadow_casters": 0,
		"shadow_surfaces": 0, "shadow_triangles": 0,
		"transparent_frustum_surfaces": 0, "label3d": 0,
		"label3d_visible": 0, "lights": 0, "probes": 0,
		"particles": 0, "particle_amount": 0, "colliders": 0,
		"bodies": 0, "areas": 0, "anim_players": 0,
		"anim_trees": 0, "skeletons": 0, "bones": 0,
		"occluders": 0,
	}
	var categories: Dictionary = {}
	var unique_meshes: Dictionary = {}
	var unique_materials: Dictionary = {}
	var unique_textures: Dictionary = {}
	var planes: Array[Plane] = camera.get_frustum()
	var stack: Array = [main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		totals["nodes"] += 1
		for child in node.get_children():
			stack.append(child)
		if node is CollisionShape3D:
			totals["colliders"] += 1
		elif node is PhysicsBody3D:
			totals["bodies"] += 1
		elif node is Area3D:
			totals["areas"] += 1
		elif node is Light3D:
			totals["lights"] += 1
		elif node is ReflectionProbe:
			if (node as ReflectionProbe).visible:
				totals["probes"] += 1
		elif node is GPUParticles3D:
			totals["particles"] += 1
			totals["particle_amount"] += (node as GPUParticles3D).amount
		elif node is AnimationPlayer:
			totals["anim_players"] += 1
		elif node is AnimationTree:
			totals["anim_trees"] += 1
		elif node is Skeleton3D:
			totals["skeletons"] += 1
			totals["bones"] += (node as Skeleton3D).get_bone_count()
		elif node is OccluderInstance3D:
			totals["occluders"] += 1
		elif node is Label3D:
			totals["label3d"] += 1
			if (node as Label3D).is_visible_in_tree():
				totals["label3d_visible"] += 1
		if not (node is MeshInstance3D or node is MultiMeshInstance3D):
			continue
		var geo := node as GeometryInstance3D
		var mesh: Mesh = null
		var instances := 1
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			totals["mesh_nodes"] += 1
		else:
			var mm_node := node as MultiMeshInstance3D
			totals["multimesh_nodes"] += 1
			if mm_node.multimesh != null:
				mesh = mm_node.multimesh.mesh
				instances = mm_node.multimesh.instance_count
				totals["multimesh_instances"] += instances
		if mesh == null:
			continue
		unique_meshes[mesh.get_instance_id()] = true
		var surfaces := mesh.get_surface_count()
		var triangles := 0
		var transparent_surfaces := 0
		for surface in surfaces:
			var material: Material = null
			if node is MeshInstance3D:
				material = (node as MeshInstance3D).material_override
				if material == null:
					material = (node as MeshInstance3D).get_surface_override_material(surface)
			elif node is MultiMeshInstance3D:
				material = (node as MultiMeshInstance3D).material_override
			if material == null:
				material = mesh.surface_get_material(surface)
			if material != null:
				unique_materials[material.get_instance_id()] = true
				_collect_textures(material, unique_textures)
				if _is_transparent(material):
					transparent_surfaces += 1
			triangles += _surface_triangles(mesh, surface)
		totals["surfaces"] += surfaces
		totals["surface_instances"] += surfaces * instances
		totals["triangles"] += triangles * instances
		var category := _category(node)
		if not categories.has(category):
			categories[category] = {
				"mesh_nodes": 0, "surfaces": 0, "frustum_surfaces": 0,
				"frustum_triangles": 0, "shadow_surfaces": 0,
				"shadow_triangles": 0, "transparent_frustum_surfaces": 0,
			}
		var cat: Dictionary = categories[category]
		cat["mesh_nodes"] += 1
		cat["surfaces"] += surfaces
		if not geo.is_visible_in_tree():
			continue
		totals["visible_mesh_nodes"] += 1
		totals["visible_surfaces"] += surfaces
		var world_aabb := geo.global_transform * geo.get_aabb()
		var center := world_aabb.get_center()
		var distance := camera.global_position.distance_to(center)
		var in_visibility := true
		if geo.visibility_range_end > 0.0:
			in_visibility = distance <= geo.visibility_range_end \
				+ geo.visibility_range_end_margin
		if geo.visibility_range_begin > 0.0:
			in_visibility = in_visibility and distance >= geo.visibility_range_begin \
				- geo.visibility_range_begin_margin
		if in_visibility and geo.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and _aabb_in_frustum(world_aabb, planes):
			totals["frustum_nodes"] += 1
			totals["frustum_surfaces"] += surfaces
			totals["frustum_triangles"] += triangles * instances
			totals["transparent_frustum_surfaces"] += transparent_surfaces
			cat["frustum_surfaces"] += surfaces
			cat["frustum_triangles"] += triangles * instances
			cat["transparent_frustum_surfaces"] += transparent_surfaces
		if geo.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			totals["shadow_casters"] += 1
			if distance <= shadow_distance:
				totals["shadow_surfaces"] += surfaces
				totals["shadow_triangles"] += triangles * instances
				cat["shadow_surfaces"] += surfaces
				cat["shadow_triangles"] += triangles * instances
	totals["unique_meshes"] = unique_meshes.size()
	totals["unique_materials"] = unique_materials.size()
	totals["unique_textures"] = unique_textures.size()
	totals["total_proxy_surfaces"] = int(totals["frustum_surfaces"]) \
		+ int(totals["shadow_surfaces"])
	totals["categories"] = categories
	return totals


func _collect_textures(material: Material, found: Dictionary) -> void:
	if material is StandardMaterial3D:
		var standard := material as StandardMaterial3D
		for texture in [standard.albedo_texture, standard.normal_texture,
				standard.roughness_texture, standard.metallic_texture,
				standard.emission_texture, standard.ao_texture]:
			if texture != null:
				found[texture.get_instance_id()] = true
	elif material is ShaderMaterial:
		var shader_material := material as ShaderMaterial
		for parameter in shader_material.shader.get_shader_uniform_list():
			var value: Variant = shader_material.get_shader_parameter(
				String(parameter.get("name", "")))
			if value is Texture2D:
				found[value.get_instance_id()] = true


func _is_transparent(material: Material) -> bool:
	if material is StandardMaterial3D:
		return (material as StandardMaterial3D).transparency \
			!= BaseMaterial3D.TRANSPARENCY_DISABLED
	if material is ShaderMaterial:
		var code := (material as ShaderMaterial).shader.code
		return code.contains("ALPHA =") \
			and not code.contains("depth_draw_opaque")
	return false


func _surface_triangles(mesh: Mesh, surface: int) -> int:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.is_empty():
		return 0
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and not indices.is_empty():
		return indices.size() / 3
	var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
	if vertices is PackedVector3Array:
		return vertices.size() / 3
	return 0


func _aabb_in_frustum(aabb: AABB, planes: Array[Plane]) -> bool:
	for plane in planes:
		var p := aabb.position
		var e := aabb.end
		# Godot frustum plane normals point outward, so the inside
		# half space has distance <= 0. Test the minimum-dot corner.
		var closest := Vector3(
			p.x if plane.normal.x >= 0.0 else e.x,
			p.y if plane.normal.y >= 0.0 else e.y,
			p.z if plane.normal.z >= 0.0 else e.z)
		if plane.distance_to(closest) > 0.0:
			return false
	return true


func _category(node: Node) -> String:
	var path := String(node.get_path()).to_lower()
	var node_name := String(node.name).to_lower()
	if "giantmonster" in path or "weakpoint" in path:
		return "Monster"
	if "starboyvisual" in path or "playercontroller" in path:
		return "Hero"
	if "npc" in path:
		return "NPC"
	if "vehicle" in path or "traffic" in path or node_name.begins_with("car"):
		return "Vehicles"
	if "edenfall" in path or "storefront" in path or "wetreflection" in path:
		return "Edenfall"
	if "building" in path or "skyline" in path:
		return "Buildings_skyline"
	if "road" in path or "plaza" in path or "fountain" in path:
		return "Road_plaza_fountain"
	if "effect" in path:
		return "Effects"
	if "city" in path:
		return "City_other"
	return "Other"
