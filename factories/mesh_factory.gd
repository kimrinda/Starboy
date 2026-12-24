class_name MeshFactory
extends RefCounted
## Helpers for shaped procedural meshes, materials, MultiMesh batches and
## optional GLB models. Every GLB is optional: when a file is missing the
## caller builds a procedural fallback instead, so the game always runs.

const RF := preload("res://factories/realism_factory.gd")

static var _material_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}
static var _tuned_city_materials: Dictionary = {}
static var _mesh_cache: Dictionary = {}


static func material(color: Color, roughness: float = 0.85, metallic: float = 0.0,
		emission: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f" % [color.to_html(), roughness, metallic, emission]
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	if color.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if emission > 0.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_material_cache[key] = mat
	return mat


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color,
		roughness: float = 0.85, emission: float = 0.0) -> MeshInstance3D:
	var mat := material(color, roughness, 0.0, emission)
	var key := "box|%s|%d" % [size, mat.get_instance_id()]
	var mesh: BoxMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		mesh.material = mat
		_mesh_cache[key] = mesh
	return _instance(parent, mesh, pos)


static func capsule(parent: Node3D, radius: float, height: float, pos: Vector3,
		color: Color, roughness: float = 0.8) -> MeshInstance3D:
	var mat := material(color, roughness)
	var key := "capsule|%.4f|%.4f|%d" % [radius, height, mat.get_instance_id()]
	var mesh: CapsuleMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = CapsuleMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 12
		mesh.rings = 6
		mesh.material = mat
		_mesh_cache[key] = mesh
	return _instance(parent, mesh, pos)


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color,
		emission: float = 0.0, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mat := material(color, 0.7, 0.0, emission)
	var key := "sphere|%.4f|%d" % [radius, mat.get_instance_id()]
	var mesh: SphereMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 16
		mesh.rings = 10
		mesh.material = mat
		_mesh_cache[key] = mesh
	var node := _instance(parent, mesh, pos)
	node.scale = squash
	return node


static func cylinder(parent: Node3D, top_radius: float, bottom_radius: float,
		height: float, pos: Vector3, color: Color, sides: int = 14,
		emission: float = 0.0) -> MeshInstance3D:
	var mat := material(color, 0.8, 0.0, emission)
	var key := "cylinder|%.4f|%.4f|%.4f|%d|%d" % [top_radius,
		bottom_radius, height, sides, mat.get_instance_id()]
	var mesh: CylinderMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.top_radius = top_radius
		mesh.bottom_radius = bottom_radius
		mesh.height = height
		mesh.radial_segments = sides
		mesh.material = mat
		_mesh_cache[key] = mesh
	return _instance(parent, mesh, pos)


static func cone(parent: Node3D, radius: float, height: float, pos: Vector3,
		color: Color, sides: int = 10) -> MeshInstance3D:
	return cylinder(parent, 0.0, radius, height, pos, color, sides)


static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3,
		color: Color, emission: float = 0.0) -> MeshInstance3D:
	var mat := material(color, 0.5, 0.2, emission)
	var key := "torus|%.4f|%.4f|%d" % [inner, outer, mat.get_instance_id()]
	var mesh: TorusMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 20
		mesh.ring_segments = 8
		mesh.material = mat
		_mesh_cache[key] = mesh
	return _instance(parent, mesh, pos)


static func _instance(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node


## One draw call for many copies of the same mesh (windows, trees, lamps).
static func multimesh(parent: Node3D, mesh: Mesh, transforms: Array,
		cast_shadow: bool = false,
		visibility_end: float = 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	apply_visibility(node, visibility_end)
	return node


static func box_mesh(size: Vector3, color: Color, emission: float = 0.0) -> BoxMesh:
	var mat := material(color, 0.85, 0.0, emission)
	var key := "box|%s|%d" % [size, mat.get_instance_id()]
	var mesh: BoxMesh = _mesh_cache.get(key, null)
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		mesh.material = mat
		_mesh_cache[key] = mesh
	return mesh


static func static_box(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	parent.add_child(body)
	return body


static func static_cylinder(parent: Node3D, radius: float, height: float,
		pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	shape.shape = cylinder
	body.add_child(shape)
	parent.add_child(body)
	return body


static func animatable_box(parent: Node3D, size: Vector3,
		pos: Vector3) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	# Wreck tilt, roll and thrown flight must move the collision box
	# with the visual root, or the hero walks through the wreck.
	body.sync_to_physics = true
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	parent.add_child(body)
	return body


## Loads a GLB if it exists and scales it so its height matches target_height,
## resting on y=0. Returns null when the file is missing or fails to load,
## which is the signal for the caller to build a procedural fallback.
static func try_load_glb(parent: Node3D, path: String, target_height: float) -> Node3D:
	return _load_glb_scaled(parent, path, target_height, false)


## Same as try_load_glb but scales by the longest dimension. Right for held
## weapons, whose length matters more than their height.
static func try_load_glb_sized(parent: Node3D, path: String, target_size: float) -> Node3D:
	return _load_glb_scaled(parent, path, target_size, true)


static func _load_glb_scaled(parent: Node3D, path: String, target: float,
		by_longest: bool) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var resource: Resource = load(path)
	if resource == null or not (resource is PackedScene):
		return null
	var instance: Node = (resource as PackedScene).instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return null
	var node := instance as Node3D
	parent.add_child(node)
	var bounds := _combined_aabb(node)
	var measure := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)) \
		if by_longest else bounds.size.y
	if measure > 0.001:
		var s := target / measure
		node.scale = Vector3.ONE * s
		if not by_longest:
			node.position.y = -bounds.position.y * s
	return node


static func _combined_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var local: AABB = mi.get_aabb()
			var xf: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			var world := xf * local
			if first:
				result = world
				first = false
			else:
				result = result.merge(world)
	return result

## Deterministic procedural texture: value noise speckle over a base tint.
## Used for asphalt, concrete and bark so big flat surfaces stop reading as
## one flat color under the sun. Generated once and cached.
static func noise_texture(key: String, base: Color, speckle: Color,
		contrast: float = 0.5, size: int = 512) -> ImageTexture:
	if _texture_cache.has(key):
		return _texture_cache[key]
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var cells: Array = []
	for i in 256:
		cells.append(rng.randf())
	var fine_cells: Array = []
	for i in 4096:
		fine_cells.append(rng.randf())
	for y in size:
		for x in size:
			var coarse := _smooth_cell_noise(cells, 16, float(x) / float(size) * 16.0,
				float(y) / float(size) * 16.0)
			var fine := _smooth_cell_noise(fine_cells, 64,
				float(x) / float(size) * 64.0, float(y) / float(size) * 64.0)
			var t := clampf((coarse * 0.78 + fine * 0.22 - 0.5) * contrast + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, base.lerp(speckle, t))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[key] = texture
	return texture


static func _smooth_cell_noise(cells: Array, grid: int, x: float, y: float) -> float:
	var x0 := int(floor(x)) % grid
	var y0 := int(floor(y)) % grid
	var x1 := (x0 + 1) % grid
	var y1 := (y0 + 1) % grid
	var fx: float = x - floor(x)
	var fy: float = y - floor(y)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var top := lerpf(float(cells[y0 * grid + x0]), float(cells[y0 * grid + x1]), fx)
	var bottom := lerpf(float(cells[y1 * grid + x0]), float(cells[y1 * grid + x1]), fx)
	return lerpf(top, bottom, fy)


static func textured_material(key: String, base: Color, speckle: Color,
		roughness: float = 0.95, uv_scale: float = 6.0,
		contrast: float = 0.55) -> StandardMaterial3D:
	var cache_key := "tex|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = noise_texture(key, base, speckle, contrast)
	mat.roughness = roughness
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


## Reflective facade glass. High metallic plus low roughness picks up the
## sky ambient and sun specular, so towers read as glass, not painted boxes.
static func glass_material(tint: Color, lit: bool = false) -> StandardMaterial3D:
	var key := "glass|%s|%s" % [tint.to_html(), str(lit)]
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.96)
	# Glass is a dielectric reflector, not chrome. Moderate metallic
	# response plus low roughness lets the sky and avenue probes read
	# in the facade without turning towers into mirrors.
	mat.metallic = 0.38
	mat.roughness = 0.18
	mat.metallic_specular = 0.85
	if lit:
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.82, 0.52)
		mat.emission_energy_multiplier = 0.55
	_material_cache[key] = mat
	return mat


static func box_mat(parent: Node3D, size: Vector3, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return _instance(parent, mesh, pos)


static func box_mesh_mat(size: Vector3, mat: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh


## Tapered limb between two points, for tree branches and roots.
static func limb(parent: Node3D, from: Vector3, to: Vector3,
		radius: float, color: Color) -> MeshInstance3D:
	var length := from.distance_to(to)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.55
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 7
	mesh.material = material(color, 0.95)
	var node := _instance(parent, mesh, (from + to) * 0.5)
	var dir := (to - from).normalized()
	if dir.length() > 0.01 and absf(dir.dot(Vector3.UP)) < 0.999:
		node.basis = Basis(Quaternion(Vector3.UP, dir))
	return node


## Flattened low segment leaf cluster. Several of these at varied offsets,
## scales and greens replace the single canopy ball.
static func leaf_cluster(parent: Node3D, pos: Vector3, radius: float,
		color: Color, squash: Vector3) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 9
	mesh.rings = 6
	mesh.material = RF.procedural_foliage_material(color)
	var node := _instance(parent, mesh, pos)
	node.scale = squash
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


# --- City kit extraction -----------------------------------------------------
# city_kit.glb holds named pieces in a preview grid. The kit scene is
# loaded once and each piece is duplicated out of it, so a building,
# tree, car or prop becomes one node with shared mesh and material
# resources instead of a whole preview grid instance per backdrop.

static var _city_kit_template: Node3D


static func city_kit_template() -> Node3D:
	if _city_kit_template != null:
		return _city_kit_template
	var path := "res://assets/models/city_kit.glb"
	if not ResourceLoader.exists(path):
		return null
	var resource: Resource = load(path)
	if resource == null or not (resource is PackedScene):
		return null
	var instance: Node = (resource as PackedScene).instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return null
	_city_kit_template = instance as Node3D
	return _city_kit_template


static func release_city_kit_template() -> void:
	if _city_kit_template != null and is_instance_valid(_city_kit_template):
		_city_kit_template.free()
	_city_kit_template = null


static func city_kit_has_piece(piece_name: String) -> bool:
	var template := city_kit_template()
	return template != null and template.has_node(piece_name)


static func city_kit_aabb(piece_name: String) -> AABB:
	var template := city_kit_template()
	if template == null or not template.has_node(piece_name):
		return AABB()
	var piece := template.get_node(piece_name) as Node3D
	if piece == null:
		return AABB()
	# Authored pieces are single joined meshes, while reprocessed
	# clean fleet and filler pieces keep body, wheel and prop child
	# nodes. Merge every mesh bound in piece local space so vehicle
	# colliders and building placement use the visible body.
	var result := AABB()
	var has_result := false
	var stack: Array = [piece]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			var local := mesh_instance.get_aabb()
			# Template is not inside the tree, so global_transform
			# errors. Accumulate local transforms up to the piece.
			var relative := Transform3D.IDENTITY
			var cursor: Node = mesh_instance
			while cursor != null and cursor != piece:
				if cursor is Node3D:
					relative = (cursor as Node3D).transform * relative
				cursor = cursor.get_parent()
			var transformed := relative * local
			if has_result:
				result = result.merge(transformed)
			else:
				result = transformed
				has_result = true
	return result if has_result else AABB()


static func _tuned_city_material(source: Material,
		piece_name: String) -> Material:
	if not (source is StandardMaterial3D):
		return source
	var standard := source as StandardMaterial3D
	var name := standard.resource_name
	var is_tree := piece_name.begins_with("Tree")
	if name in ["LeavesWindAlpha", "LeavesLightWindAlpha",
			"BlossomWindAlpha", "PineNeedlesWindAlpha",
			"PalmFrondsWindAlpha"]:
		return RF.foliage_material(standard, 1.0)
	if name == "LeafClump":
		return RF.foliage_material(standard, 0.42 if is_tree else 0.10)
	var is_car := piece_name.begins_with("Car") \
		or piece_name.contains("Bus")
	var tune_key := ""
	if name in ["GlassCurtainTower", "GlassCurtainMidrise"]:
		tune_key = "curtain_glass"
	elif name in ["StorefrontGlass", "BuildingGlass", "WindowCool"]:
		tune_key = "window_glass"
	elif name == "VehicleGlass":
		tune_key = "vehicle_glass"
	elif name == "CityMetal":
		tune_key = "city_metal"
	elif is_car and (name in ["CityCoral", "TaxiYellow", "VanWhite",
			"CityTeal", "BusWhite", "BusBlue", "EvacBusPaint"]
			or name.contains("Paint") or name.contains("CarBody")
			or name.contains("BusBody")):
		tune_key = "car_paint"
	if tune_key == "":
		tune_key = "palette_finish"
	var albedo_id := standard.albedo_texture.get_instance_id() \
		if standard.albedo_texture != null else 0
	var emission_id := standard.emission_texture.get_instance_id() \
		if standard.emission_texture != null else 0
	# Piece name is not part of material identity. The same named
	# material on forty props is one material; car and tree class
	# stay in the key because palette tuning differs for them.
	var cache_key := tune_key + "|" + name + "|" + str(is_car) + "|" \
		+ str(is_tree) + "|" + standard.albedo_color.to_html() + "|" \
		+ str(albedo_id) + "|" + str(emission_id) + "|" \
		+ standard.emission.to_html() + "|" \
		+ "%.3f|%.3f|%.3f|%.3f|%d|%d" % [standard.roughness,
			standard.metallic, standard.metallic_specular,
			standard.emission_energy_multiplier if standard.emission_enabled else 0.0,
			int(standard.transparency), int(standard.cull_mode)]
	if _tuned_city_materials.has(cache_key):
		return _tuned_city_materials[cache_key]
	var tuned := standard.duplicate() as StandardMaterial3D
	match tune_key:
		"curtain_glass":
			tuned.metallic = 0.36
			tuned.roughness = 0.42
			tuned.metallic_specular = 0.86
		"window_glass":
			tuned.metallic = 0.46
			tuned.roughness = 0.22
			tuned.metallic_specular = 0.88
		"vehicle_glass":
			tuned.albedo_color.a = 0.80
			tuned.metallic = 0.52
			tuned.roughness = 0.16
			tuned.metallic_specular = 0.9
		"city_metal":
			tuned.metallic = 0.82
			tuned.roughness = 0.30
			tuned.metallic_specular = 0.72
		"car_paint":
			# Real clearcoat over metallic flake plus panel seam
			# normals, so flanks stop reading as flat solid color.
			RF.apply_car_paint(tuned)
		"palette_finish":
			# One material language across reprocessed packs. Saturated
			# albedo is pulled toward its luminance, textured architecture
			# gets a cool dusk tint, and emissive survives only on named
			# lit elements. This is the guard against crayon facades.
			var albedo := tuned.albedo_color
			var luminance := albedo.r * 0.299 + albedo.g * 0.587 \
				+ albedo.b * 0.114
			var spread := maxf(albedo.r, maxf(albedo.g, albedo.b)) \
				- minf(albedo.r, minf(albedo.g, albedo.b))
			if spread > 0.20:
				var pull := clampf((spread - 0.20) * 1.15, 0.0, 0.42)
				albedo.r = lerpf(albedo.r, luminance, pull)
				albedo.g = lerpf(albedo.g, luminance, pull)
				albedo.b = lerpf(albedo.b, luminance, pull)
			if tuned.albedo_texture != null and not is_car and not is_tree:
				# Baked atlas color is the main crayon risk. A cool
				# blue gray multiplier desaturates yellow windows and
				# green panels without flattening texture detail.
				var tint := Color(0.66, 0.75, 0.86, 1.0)
				if name.contains("Window") or name.contains("Sign") \
						or name.contains("Lamp") or name.contains("Light"):
					tint = Color(0.88, 0.86, 0.82, 1.0)
				albedo = Color(albedo.r * tint.r, albedo.g * tint.g,
					albedo.b * tint.b, albedo.a)
			tuned.albedo_color = albedo
			var lit_name := name.contains("Sign") or name.contains("Window") \
				or name.contains("Lamp") or name.contains("Light") \
				or name.contains("Screen") or name.contains("Neon")
			if tuned.emission_enabled and not lit_name:
				tuned.emission_enabled = false
				tuned.emission_energy_multiplier = 0.0
			elif tuned.emission_enabled:
				tuned.emission_energy_multiplier = minf(
					tuned.emission_energy_multiplier, 0.72)
			if not is_car and not name.contains("Glass") \
					and not name.contains("Metal"):
				tuned.roughness = clampf(tuned.roughness, 0.58, 0.96)
				tuned.metallic = minf(tuned.metallic, 0.18)
	if tune_key in ["curtain_glass", "window_glass", "vehicle_glass"]:
		var glass_albedo := tuned.albedo_color
		var glass_lum := glass_albedo.r * 0.299 + glass_albedo.g * 0.587 \
			+ glass_albedo.b * 0.114
		tuned.albedo_color = Color(
			lerpf(glass_albedo.r, glass_lum, 0.30),
			lerpf(glass_albedo.g, glass_lum, 0.30),
			lerpf(glass_albedo.b, glass_lum, 0.30), glass_albedo.a)
		if tuned.emission_enabled:
			tuned.emission_energy_multiplier = minf(
				tuned.emission_energy_multiplier, 0.42)
	tuned.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_tuned_city_materials[cache_key] = tuned
	return tuned


static func _apply_city_realism(root: Node, piece_name: String) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh == null:
				continue
			for surface in mesh_instance.mesh.get_surface_count():
				var source := mesh_instance.get_surface_override_material(surface)
				if source == null:
					source = mesh_instance.mesh.surface_get_material(surface)
				var tuned := _tuned_city_material(source, piece_name)
				if tuned != source:
					mesh_instance.set_surface_override_material(surface, tuned)


## Duplicates one named kit piece under parent at a ground origin.
## Pieces face +Z in Godot: east side of a Z avenue yaw -PI/2, west
## side yaw +PI/2, traffic travelling +Z yaw 0.
static func city_kit_piece(parent: Node3D, piece_name: String,
		pos: Vector3 = Vector3.ZERO, yaw: float = 0.0,
		uniform_scale: float = 1.0, visibility_end: float = 0.0,
		cast_shadow: bool = true) -> Node3D:
	var template := city_kit_template()
	if template == null or not template.has_node(piece_name):
		return null
	var piece := template.get_node(piece_name).duplicate() as Node3D
	piece.name = piece_name
	piece.position = pos
	piece.rotation = Vector3(0.0, yaw, 0.0)
	piece.scale = Vector3.ONE * uniform_scale
	parent.add_child(piece)
	_apply_city_realism(piece, piece_name)
	apply_visibility(piece, visibility_end)
	apply_shadow(piece, cast_shadow)
	return piece


static func apply_visibility(root: Node, visibility_end: float,
		visibility_begin: float = 0.0) -> void:
	if visibility_end <= 0.0 and visibility_begin <= 0.0:
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is GeometryInstance3D:
			var geo := node as GeometryInstance3D
			geo.visibility_range_begin = visibility_begin
			geo.visibility_range_end = visibility_end
			geo.visibility_range_fade_mode = \
				GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func apply_shadow(root: Node, cast_shadow: bool) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			(node as MeshInstance3D).cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Static box collider with rotation, for stair ramps and roof decks.
static func static_box_rot(parent: Node3D, size: Vector3, pos: Vector3,
		rot: Vector3) -> StaticBody3D:
	var body := static_box(parent, size, pos)
	body.rotation = rot
	return body


## Fresh material that is never shared through the cache, for lamps and
## event props whose emission state changes at runtime.
static func unique_material(color: Color, roughness: float = 0.6,
		emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	if color.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


## Readable district, shelter and objective signage. Labels face -Z by
## default in Godot, so yaw PI faces +Z traffic and yaw -side*PI/2
## faces the avenue from a building on that side.
static func sign_label(parent: Node3D, text: String, pos: Vector3,
		yaw: float, color: Color = Color.WHITE,
		pixel_size: float = 0.01, font_size: int = 96,
		billboard: bool = false) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_size = 12
	label.outline_modulate = Color(0.04, 0.05, 0.08, 0.9)
	label.double_sided = billboard
	if billboard:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	label.rotation.y = yaw
	# Objective and shelter signs read far. Building names and
	# pickup labels are street furniture and cull with detail, which
	# removes dozens of Label3D draw calls from the avenue view.
	if text in ["SHELTER"]:
		label.visibility_range_end = 130.0
	elif text in ["EVAC BUS", "ROAD BLOCKED", "POWER OUT"] or font_size >= 120:
		label.visibility_range_end = 145.0
	elif font_size >= 110:
		label.visibility_range_end = 120.0
	elif billboard:
		label.visibility_range_end = 90.0
	else:
		label.visibility_range_end = 95.0
	label.visibility_range_end_margin = 6.0
	label.set_meta("authored_visibility_end", label.visibility_range_end)
	parent.add_child(label)
	return label
