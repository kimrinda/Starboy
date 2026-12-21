class_name MeshFactory
extends RefCounted
## Helpers for shaped procedural meshes, materials, MultiMesh batches and
## optional GLB models. Every GLB is optional: when a file is missing the
## caller builds a procedural fallback instead, so the game always runs.

static var _material_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}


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
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color, roughness, 0.0, emission)
	return _instance(parent, mesh, pos)


static func capsule(parent: Node3D, radius: float, height: float, pos: Vector3,
		color: Color, roughness: float = 0.8) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material(color, roughness)
	return _instance(parent, mesh, pos)


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color,
		emission: float = 0.0, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	mesh.material = material(color, 0.7, 0.0, emission)
	var node := _instance(parent, mesh, pos)
	node.scale = squash
	return node


static func cylinder(parent: Node3D, top_radius: float, bottom_radius: float,
		height: float, pos: Vector3, color: Color, sides: int = 14,
		emission: float = 0.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.material = material(color, 0.8, 0.0, emission)
	return _instance(parent, mesh, pos)


static func cone(parent: Node3D, radius: float, height: float, pos: Vector3,
		color: Color, sides: int = 10) -> MeshInstance3D:
	return cylinder(parent, 0.0, radius, height, pos, color, sides)


static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3,
		color: Color, emission: float = 0.0) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 20
	mesh.ring_segments = 8
	mesh.material = material(color, 0.5, 0.2, emission)
	return _instance(parent, mesh, pos)


static func _instance(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
	return node


## One draw call for many copies of the same mesh (windows, trees, lamps).
static func multimesh(parent: Node3D, mesh: Mesh, transforms: Array,
		cast_shadow: bool = false) -> MultiMeshInstance3D:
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
	return node


static func box_mesh(size: Vector3, color: Color, emission: float = 0.0) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color, 0.85, 0.0, emission)
	return mesh


static func static_box(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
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
	for y in size:
		for x in size:
			var coarse: float = cells[((y / 4) % 16) * 16 + ((x / 4) % 16)]
			var fine := rng.randf()
			var t := clampf((coarse * 0.65 + fine * 0.35 - 0.5) * contrast + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, base.lerp(speckle, t))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[key] = texture
	return texture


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
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.94)
	mat.metallic = 0.62
	mat.roughness = 0.24
	mat.metallic_specular = 0.9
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
	mesh.material = material(color, 0.92)
	var node := _instance(parent, mesh, pos)
	node.scale = squash
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node
