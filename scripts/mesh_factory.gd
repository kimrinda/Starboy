class_name MeshFactory
extends RefCounted
## Helpers for shaped procedural meshes, materials, MultiMesh batches and
## optional GLB models. Every GLB is optional: when a file is missing the
## caller builds a procedural fallback instead, so the game always runs.

static var _material_cache: Dictionary = {}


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
	if not FileAccess.file_exists(path):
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
