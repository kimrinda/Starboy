class_name EffectManager
extends Node3D

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")

const MAX_EFFECTS := 56
var audio_manager: Node
var player_state: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	player_state = dependencies["player_state"]
	game_state = dependencies["state"]

var effects: Array = []
var damage_labels: Array = []
var particle_pool: Array = []
## Visual node pools keyed by effect kind. Effects recycle nodes and
## materials instead of allocating meshes per burst, which was the main
## allocation source during explosions on Android.
var visual_pool: Dictionary = {}
var _visual_created: Dictionary = {}
var _particle_cursor: Dictionary = {}
var _label_cursor := 0
const VISUAL_POOL_CAPS: Dictionary = {
	"smoke": 18, "puff": 12, "fireball": 8, "glow": 10,
	"shockwave": 8, "sound_ring": 6, "scorch": 12, "blood_pool": 10,
	"debris": 20, "shard": 12, "shell": 12, "blood": 16, "arc": 6,
	"beam": 12, "directional": 8, "projectile": 24, "sparks": 10,
	"tracer": 16, "charge_ring": 6,
}
const PARTICLE_KINDS: Array = ["fire", "dust", "blood", "sparks", "debris"]
var flash_light: OmniLight3D
var shake_trauma := 0.0
var hitstop_active := false

func _build_pools() -> void:
	flash_light = OmniLight3D.new()
	flash_light.light_energy = 0.0
	flash_light.omni_range = 16.0
	flash_light.shadow_enabled = false
	add_child(flash_light)
	# Typed billboard flipbook particle pools. Fire rises and shrinks,
	# smoke and dust expand and fade, blood falls as droplets, sparks
	# stretch along velocity, debris is the missing burst kind that
	# monster destruction already called. No sphere draw passes.
	var pool_specs: Array = [
		{"kind": "fire", "amount": 36, "lifetime": 0.72,
			"spread": 38.0, "vel_min": 3.0, "vel_max": 7.0,
			"gravity": 2.4, "damping": 1.15, "scale_min": 0.55,
			"scale_max": 1.08, "quad": Vector2(0.68, 0.68),
			"emission": 1.55, "flipbook": true, "align_y": false,
			"scale_curve": [[0.0, 0.72], [0.32, 1.0], [1.0, 0.16]],
			"ramp": [[0.0, Color(1.0, 0.90, 0.52, 0.96)],
				[0.38, Color(1.0, 0.48, 0.12, 0.90)],
				[1.0, Color(0.48, 0.08, 0.02, 0.0)]]},
		{"kind": "dust", "amount": 34, "lifetime": 1.05,
			"spread": 58.0, "vel_min": 2.0, "vel_max": 5.6,
			"gravity": -0.65, "damping": 1.75, "scale_min": 0.72,
			"scale_max": 1.5, "quad": Vector2(0.88, 0.88),
			"emission": 0.0, "flipbook": true, "align_y": false,
			"scale_curve": [[0.0, 0.55], [0.55, 1.15], [1.0, 1.65]],
			"ramp": [[0.0, Color(0.78, 0.72, 0.62, 0.52)],
				[0.55, Color(0.66, 0.61, 0.53, 0.34)],
				[1.0, Color(0.58, 0.54, 0.48, 0.0)]]},
		{"kind": "blood", "amount": 34, "lifetime": 0.68,
			"spread": 52.0, "vel_min": 3.4, "vel_max": 8.2,
			"gravity": -16.0, "damping": 0.18, "scale_min": 0.30,
			"scale_max": 0.68, "quad": Vector2(0.44, 0.56),
			"emission": 0.0, "flipbook": true, "align_y": true,
			"scale_curve": [[0.0, 1.0], [0.7, 0.82], [1.0, 0.45]],
			"ramp": [[0.0, Color(0.72, 0.08, 0.08, 0.96)],
				[0.65, Color(0.48, 0.035, 0.045, 0.92)],
				[1.0, Color(0.30, 0.02, 0.03, 0.0)]]},
		{"kind": "sparks", "amount": 38, "lifetime": 0.48,
			"spread": 64.0, "vel_min": 6.0, "vel_max": 14.0,
			"gravity": -13.0, "damping": 0.55, "scale_min": 0.55,
			"scale_max": 1.05, "quad": Vector2(0.075, 0.58),
			"emission": 2.2, "flipbook": false, "align_y": true,
			"scale_curve": [[0.0, 1.0], [1.0, 0.28]],
			"ramp": [[0.0, Color(1.0, 0.92, 0.58, 1.0)],
				[0.55, Color(1.0, 0.62, 0.18, 0.92)],
				[1.0, Color(0.85, 0.25, 0.05, 0.0)]]},
		{"kind": "debris", "amount": 32, "lifetime": 0.92,
			"spread": 60.0, "vel_min": 3.0, "vel_max": 8.0,
			"gravity": -14.5, "damping": 0.35, "scale_min": 0.38,
			"scale_max": 0.86, "quad": Vector2(0.46, 0.46),
			"emission": 0.0, "flipbook": true, "align_y": false,
			"scale_curve": [[0.0, 0.9], [1.0, 0.55]],
			"ramp": [[0.0, Color(0.62, 0.58, 0.52, 0.88)],
				[0.6, Color(0.46, 0.43, 0.40, 0.72)],
				[1.0, Color(0.36, 0.34, 0.32, 0.0)]]},
	]
	for spec in pool_specs:
		for i in 4:
			var kind := String(spec["kind"])
			var particles := GPUParticles3D.new()
			particles.name = "ParticlePool_" + kind
			particles.amount = int(spec["amount"])
			particles.lifetime = float(spec["lifetime"])
			particles.one_shot = true
			particles.explosiveness = 0.94
			particles.local_coords = false
			particles.visibility_aabb = AABB(Vector3(-20, -20, -20),
				Vector3(40, 40, 40))
			var process := ParticleProcessMaterial.new()
			process.emission_shape = \
				ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			process.emission_sphere_radius = 0.20
			process.direction = Vector3(0, 1, 0)
			process.spread = float(spec["spread"])
			process.initial_velocity_min = float(spec["vel_min"])
			process.initial_velocity_max = float(spec["vel_max"])
			process.gravity = Vector3(0, float(spec["gravity"]), 0)
			process.damping_min = float(spec["damping"]) * 0.75
			process.damping_max = float(spec["damping"]) * 1.3
			process.scale_min = float(spec["scale_min"])
			process.scale_max = float(spec["scale_max"])
			process.scale_curve = RF.curve_texture(
				"particle_scale_" + kind, spec["scale_curve"])
			process.color_ramp = RF.gradient_texture(
				"particle_ramp_" + kind, spec["ramp"])
			process.angular_velocity_min = -95.0
			process.angular_velocity_max = 95.0
			process.particle_flag_align_y = bool(spec["align_y"])
			if bool(spec["flipbook"]):
				process.anim_speed_min = 1.15
				process.anim_speed_max = 1.55
				process.anim_offset_min = 0.0
				process.anim_offset_max = 0.62
			particles.process_material = process
			var draw_mesh := QuadMesh.new()
			draw_mesh.size = spec["quad"]
			var texture := RF.flipbook_texture() if bool(spec["flipbook"]) \
				else RF.streak_texture()
			draw_mesh.material = RF.particle_material(
				"pool_" + kind, texture, Color.WHITE,
				float(spec["emission"]), bool(spec["flipbook"]))
			particles.draw_pass_1 = draw_mesh
			particles.emitting = false
			particles.set_meta("kind", kind)
			particles.set_meta("base_amount", int(spec["amount"]))
			particles.set_meta("base_vel_min", float(spec["vel_min"]))
			particles.set_meta("base_vel_max", float(spec["vel_max"]))
			add_child(particles)
			particle_pool.append(particles)
	for i in 16:
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 96
		label.pixel_size = 0.012
		label.outline_size = 16
		label.modulate = Color(1.0, 0.9, 0.4)
		label.visible = false
		add_child(label)
		damage_labels.append({"node": label, "timer": 0.0})
	# Prewarm two of each visual kind; pools grow lazily to their caps
	# and then recycle forever.
	for kind in VISUAL_POOL_CAPS.keys():
		visual_pool[kind] = []
		_visual_created[kind] = 0
		for i in 2:
			var node := _create_visual_node(kind)
			node.visible = false
			visual_pool[kind].append(node)

func add_shake(amount: float) -> void:
	shake_trauma = clampf(shake_trauma + amount, 0.0, 1.0)


# --- Weapons and combat ----------------------------------------------------------

func _hitstop(duration: float) -> void:
	if hitstop_active:
		return
	hitstop_active = true
	Engine.time_scale = 0.07
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	hitstop_active = false


# --- Destruction registry ---------------------------------------------------------


# --- Visual pooling -----------------------------------------------------------
# One template per kind: shared unit meshes, one unique fading material
# per pooled node. Acquire pops an idle node, grows to the cap, then
# steals the oldest active effect of the same kind.

var _shared_meshes: Dictionary = {}


func _shared_mesh(kind: String) -> Mesh:
	if _shared_meshes.has(kind):
		return _shared_meshes[kind]
	var mesh: Mesh
	match kind:
		"quad", "ring", "stain", "flame":
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE
			mesh = quad
		"box":
			var box := BoxMesh.new()
			box.size = Vector3.ONE * 0.32
			mesh = box
		"beam":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.0
			cylinder.bottom_radius = 1.0
			cylinder.height = 1.0
			cylinder.radial_segments = 10
			mesh = cylinder
		_:
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE
			mesh = quad
	_shared_meshes[kind] = mesh
	return mesh


func _create_visual_node(kind: String) -> Node3D:
	var node := Node3D.new()
	node.name = "PooledEffect_" + kind
	node.set_meta("pool_kind", kind)
	add_child(node)
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.9
	node.set_meta("fade_material", mat)
	var instance := MeshInstance3D.new()
	instance.name = "Visual"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Combat effects live near the hero and monster. Ambient gate
	# effects 180 m away should not submit transparent surfaces
	# from spawn; they appear as the player approaches.
	instance.visibility_range_end = 160.0
	instance.visibility_range_end_margin = 6.0
	instance.set_meta("authored_visibility_end", 160.0)
	instance.set_meta("authored_visibility_margin", 6.0)
	instance.material_override = mat
	match kind:
		"shockwave":
			instance.mesh = _shared_mesh("ring")
			instance.rotation.x = -PI * 0.5
		"sound_ring", "arc", "charge_ring":
			instance.mesh = _shared_mesh("ring")
		"scorch", "blood_pool":
			instance.mesh = _shared_mesh("stain")
			instance.rotation.x = -PI * 0.5
		"debris":
			instance.mesh = _shared_mesh("box")
			instance.scale = Vector3(1.25, 0.72, 1.0)
		"shard":
			instance.mesh = _shared_mesh("box")
			instance.scale = Vector3(0.42, 1.65, 0.42)
		"shell":
			instance.mesh = _shared_mesh("box")
			instance.scale = Vector3(0.55, 1.15, 0.55)
		"beam", "tracer":
			instance.mesh = _shared_mesh("beam")
			var halo := MeshInstance3D.new()
			halo.name = "BeamHalo"
			halo.mesh = _shared_mesh("beam")
			halo.scale = Vector3(1.85, 1.0, 1.85)
			halo.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.material_override = mat
			node.add_child(halo)
		"directional":
			instance.mesh = _shared_mesh("flame")
			instance.scale = Vector3(1.0, 1.65, 1.0)
			var core := MeshInstance3D.new()
			core.name = "FlameCore"
			core.mesh = _shared_mesh("quad")
			core.scale = Vector3.ONE * 0.58
			core.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.material_override = mat
			node.add_child(core)
		"projectile":
			instance.mesh = _shared_mesh("quad")
			var core := MeshInstance3D.new()
			core.name = "ProjectileCore"
			core.mesh = _shared_mesh("quad")
			core.scale = Vector3.ONE * 0.42
			core.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.material_override = mat
			node.add_child(core)
		"blood":
			instance.mesh = _shared_mesh("quad")
			instance.scale = Vector3(0.72, 1.05, 1.0)
		"sparks":
			instance.mesh = _shared_mesh("quad")
			instance.scale = Vector3(0.22, 1.35, 1.0)
		_:
			instance.mesh = _shared_mesh("quad")
	node.add_child(instance)
	_visual_created[kind] = int(_visual_created.get(kind, 0)) + 1
	return node


func _acquire_visual(kind: String) -> Node3D:
	if not visual_pool.has(kind):
		visual_pool[kind] = []
		_visual_created[kind] = 0
	var idle: Array = visual_pool[kind]
	while not idle.is_empty():
		var candidate: Node3D = idle.pop_back()
		if is_instance_valid(candidate):
			candidate.visible = true
			candidate.rotation = Vector3.ZERO
			candidate.set_meta("delay", 0.0)
			return candidate
		_visual_created[kind] = maxi(int(_visual_created[kind]) - 1, 0)
	if int(_visual_created[kind]) < int(VISUAL_POOL_CAPS.get(kind, 8)):
		return _create_visual_node(kind)
	# At cap: recycle the oldest active effect of this kind.
	for i in effects.size():
		var entry: Dictionary = effects[i]
		if String(entry.get("pool_kind", "")) == kind:
			var node: Node3D = entry["node"]
			effects.remove_at(i)
			node.rotation = Vector3.ZERO
			node.set_meta("delay", 0.0)
			return node
	return _create_visual_node(kind)


func _release_visual(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	var kind := String(node.get_meta("pool_kind", ""))
	node.visible = false
	node.position = Vector3(0, -1000, 0)
	if visual_pool.has(kind) and not visual_pool[kind].has(node):
		visual_pool[kind].append(node)


## Return every active effect to its pool. Callers resetting a run
## should use this instead of freeing effect nodes directly.
func release_all_effects() -> void:
	for entry in effects:
		_release_visual(entry["node"])
	effects.clear()
	for entry in damage_labels:
		entry["timer"] = 0.0
		(entry["node"] as Label3D).visible = false


func pool_stats() -> Dictionary:
	var idle := 0
	for kind in visual_pool.keys():
		idle += (visual_pool[kind] as Array).size()
	return {"active_effects": effects.size(), "idle_visuals": idle,
		"created": _visual_created.duplicate()}


## Pooled projectile visual for weapons integration: a glowing core the
## caller moves each frame, then releases. Kinds: orb, rocket, arrow.
func acquire_projectile_visual(color: Color, size: float = 1.0) -> Node3D:
	var node := _acquire_visual("projectile")
	node.scale = Vector3.ONE * size
	_style_visual(node, "glow", color)
	return node


func release_projectile_visual(node: Node3D) -> void:
	_release_visual(node)


func _style_visual(node: Node3D, kind: String, color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = node.get_meta("fade_material")
	mat.albedo_color = color
	mat.uv1_scale = Vector3.ONE
	mat.uv1_offset = Vector3.ZERO
	mat.render_priority = 0
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.metallic_specular = 0.38
	var texture: Texture2D = null
	var emissive := false
	var emission_energy := 0.0
	match kind:
		"smoke", "puff", "fireball":
			texture = RF.flipbook_texture()
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.uv1_scale = Vector3(0.25, 0.25, 1.0)
			var frame := int(game_state.rng.randi_range(0, 15)) \
				if game_state != null else 0
			mat.uv1_offset = Vector3(float(frame % 4) * 0.25,
				float(frame / 4) * 0.25, 0.0)
			emissive = kind == "fireball"
			emission_energy = 1.65
		"glow", "projectile", "blood":
			texture = RF.radial_texture("effect_soft", 0.08)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			emissive = kind != "blood"
			emission_energy = 1.9
		"shockwave", "sound_ring", "arc", "charge_ring":
			texture = RF.ring_texture()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if kind != "shockwave":
				mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			emissive = true
			emission_energy = 1.25
		"scorch", "blood_pool":
			texture = RF.radial_texture(
				"scorch_stain" if kind == "scorch" else "blood_stain",
				0.24 if kind == "scorch" else 0.18)
			mat.render_priority = 2
			mat.roughness = 0.96 if kind == "scorch" else 0.28
			mat.metallic_specular = 0.28 if kind == "scorch" else 0.72
		"directional", "muzzle":
			texture = RF.flame_texture()
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			emissive = true
			emission_energy = 1.8
		"sparks":
			texture = RF.streak_texture()
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			emissive = true
			emission_energy = 2.0
		"beam", "tracer":
			emissive = true
			emission_energy = 2.2
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"debris", "shard", "shell":
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
			mat.roughness = 0.82 if kind == "debris" else 0.42
			mat.metallic = 0.08 if kind == "shell" else 0.0
	mat.albedo_texture = texture
	mat.emission_enabled = emissive
	if emissive:
		mat.emission = color
		mat.emission_texture = texture
		mat.emission_energy_multiplier = emission_energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func burst(point: Vector3) -> void:
	burst_kind("fire", point)


## Typed pooled burst. Amount scales with the quality profile so Android
## low keeps the same read with fewer particles.

func burst_kind(kind: String, point: Vector3,
		normal: Vector3 = Vector3.UP, strength: float = 1.0) -> void:
	var pool_kind := kind if PARTICLE_KINDS.has(kind) else "dust"
	var candidates: Array = []
	for particles in particle_pool:
		if String(particles.get_meta("kind", "")) == pool_kind:
			candidates.append(particles)
	if candidates.is_empty():
		return
	var cursor := int(_particle_cursor.get(pool_kind, 0))
	var chosen: GPUParticles3D = null
	for offset in candidates.size():
		var node: GPUParticles3D = candidates[
			(cursor + offset) % candidates.size()]
		if not node.emitting:
			chosen = node
			_particle_cursor[pool_kind] = cursor + offset + 1
			break
	if chosen == null:
		chosen = candidates[cursor % candidates.size()]
		_particle_cursor[pool_kind] = cursor + 1
	var amount := maxi(int(float(chosen.get_meta("base_amount", 34)) \
		* game_state.particle_scale * clampf(strength, 0.45, 1.6)), 8)
	if chosen.amount != amount:
		chosen.amount = amount
	var process := chosen.process_material as ParticleProcessMaterial
	if process != null:
		var direction := normal.normalized() if normal.length() > 0.01 \
			else Vector3.UP
		if pool_kind in ["fire", "dust"]:
			direction = (direction * 0.72 + Vector3.UP * 0.72).normalized()
		process.direction = direction
		var speed_scale := clampf(strength, 0.55, 1.45)
		process.initial_velocity_min = float(
			chosen.get_meta("base_vel_min", 3.0)) * speed_scale
		process.initial_velocity_max = float(
			chosen.get_meta("base_vel_max", 7.0)) * speed_scale
	chosen.global_position = point
	chosen.rotation = Vector3.ZERO
	chosen.restart()


func _flash(point: Vector3, color: Color, energy: float) -> void:
	flash_light.global_position = point
	flash_light.light_color = color
	flash_light.light_energy = energy

func _beam(from: Vector3, to: Vector3, color: Color, width: float, life: float) -> void:
	var node := _acquire_visual("beam")
	_style_visual(node, "beam", color)
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var x_axis := Vector3.UP.cross(dir)
	if x_axis.length() < 0.01:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(dir).normalized()
	node.global_transform = Transform3D(
		Basis(x_axis * width, dir * length, z_axis * width),
		(from + to) * 0.5)
	var halo := node.get_node_or_null("BeamHalo") as MeshInstance3D
	if halo != null:
		halo.scale = Vector3(1.85, 1.0, 1.85)
	_register_effect(node, "beam", life, 1.0, Vector3.ZERO, 0.0, "beam")
	var beam_entry: Dictionary = effects[effects.size() - 1]
	beam_entry["fade_material"] = node.get_meta("fade_material")
	beam_entry["base_alpha"] = color.a


## Thin high velocity tracer: same pooled cylinder as a beam, slimmer
## halo, longer readable life. Sniper, shotgun pellets and minigun
## stream all share this so travel reads before impact lands.
func spawn_tracer(from: Vector3, to: Vector3, color: Color,
		width: float = 0.018, life: float = 0.18) -> void:
	var node := _acquire_visual("tracer")
	_style_visual(node, "tracer", color)
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var x_axis := Vector3.UP.cross(dir)
	if x_axis.length() < 0.01:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(dir).normalized()
	node.global_transform = Transform3D(
		Basis(x_axis * width, dir * length, z_axis * width),
		(from + to) * 0.5)
	var halo := node.get_node_or_null("BeamHalo") as MeshInstance3D
	if halo != null:
		halo.scale = Vector3(2.6, 1.0, 2.6)
	_register_effect(node, "tracer", life, 1.0, Vector3.ZERO, 0.0,
		"tracer")
	var entry: Dictionary = effects[effects.size() - 1]
	entry["fade_material"] = node.get_meta("fade_material")
	entry["base_alpha"] = color.a


## Core plus glow sleeve plus optional helical spark points spiralling
## around the beam axis. Laser and railgun travel layer.
func spawn_beam_layers(from: Vector3, to: Vector3, color: Color,
		core_width: float, glow_width: float, life: float,
		helix_points: int = 0) -> void:
	_beam(from, to, Color(0.94, 0.97, 1.0), core_width, life)
	_beam(from, to, color, glow_width, life + 0.04)
	if helix_points <= 0:
		return
	var dir := (to - from).normalized()
	var side := Vector3.UP.cross(dir)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	var budget := effect_budget_scale()
	var points := maxi(int(float(helix_points) * budget), 2)
	for i in points:
		var t := float(i + 1) / float(points + 1)
		var angle := t * TAU * 3.0
		var offset := (side * cos(angle) + up * sin(angle)) * 0.34
		_spawn_effect("sparks", from.lerp(to, t) + offset, color,
			0.3, life + 0.1)


## Tightening charge ring at the muzzle. Radius is set by charge
## fraction at spawn time and shrinks a little more over its short
## life, so holding a bow or railgun visibly winds up.
func spawn_charge_ring(point: Vector3, color: Color, radius: float,
		life: float = 0.22) -> void:
	var node := _spawn_effect("charge_ring", point, color, radius, life)
	node.rotation = Vector3.ZERO


## Helical charge sparks orbiting the barrel axis before a railgun or
## laser shot. Count scales with the quality particle budget.
func spawn_helical_sparks(center: Vector3, dir: Vector3, color: Color,
		count: int = 5, radius: float = 0.3) -> void:
	var axis := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var side := Vector3.UP.cross(axis)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(axis).normalized()
	var points := maxi(int(float(count) * effect_budget_scale()), 2)
	var phase: float = game_state.rng.randf() * TAU if game_state != null else 0.0
	for i in points:
		var angle := phase + TAU * float(i) / float(points)
		var offset := (side * cos(angle) + up * sin(angle)) * radius \
			+ axis * float(i) * 0.09
		_spawn_effect("sparks", center + offset, color, 0.26, 0.24)


## One segment of a curling smoke ribbon. World space velocity keeps
## the ribbon hanging where the rocket actually flew.
func spawn_smoke_ribbon(point: Vector3, velocity: Vector3,
		color: Color, size: float, life: float) -> void:
	_spawn_effect("smoke", point, color, size, life, Vector3.UP,
		velocity)


## Ejected brass with a real arc. The first ground bounce can clink
## through AudioManager, capped by the caller for minigun streams.
func spawn_shell_casing(point: Vector3, right: Vector3,
		size: float = 0.15, clink: bool = true) -> void:
	var velocity: Vector3 = right * game_state.rng.randf_range(1.7, 2.6) \
		+ Vector3(0, game_state.rng.randf_range(2.2, 3.1), 0)
	_spawn_effect("shell", point, Color(0.92, 0.72, 0.3), size, 0.85,
		Vector3.UP, velocity)
	var entry: Dictionary = effects[effects.size() - 1]
	entry["clink_on_bounce"] = clink
	entry["clinked"] = false


## Quality particle budget as a 0.45 to 1.0 scale for trail density.
func effect_budget_scale() -> float:
	if game_state == null:
		return 1.0
	return clampf(float(game_state.particle_scale), 0.35, 1.0)


## Shaped flame billboard aimed along a direction, for muzzles and backblast.

func _spawn_directional(kind: String, point: Vector3, dir: Vector3,
		color: Color, size: float, life: float) -> Node3D:
	var node := _acquire_visual("directional")
	var mat := _style_visual(node, "directional", color)
	var direction := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	node.position = point + direction * size * 0.22
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE * size
	_register_effect(node, kind, life, size, Vector3.ZERO, 0.0,
		"directional")
	var entry: Dictionary = effects[effects.size() - 1]
	entry["fade_material"] = mat
	entry["base_alpha"] = color.a
	return node


## One effect entry point for smoke, fireball, shockwave, sound rings,
## debris, shards, shells, blood, pools, scorch, glow and sword arcs.
## Each gets its own fading material so lifetimes never leak.

func _spawn_effect(kind: String, point: Vector3, color: Color,
		size: float, life: float, normal: Vector3 = Vector3.UP,
		velocity_hint: Vector3 = Vector3.ZERO) -> Node3D:
	var pool_kind := kind if VISUAL_POOL_CAPS.has(kind) else "puff"
	var node := _acquire_visual(pool_kind)
	var mat := _style_visual(node, kind, color)
	node.position = point
	node.rotation = Vector3.ZERO
	node.basis = Basis.IDENTITY
	if kind in ["scorch", "blood_pool"]:
		node.basis = _basis_from_normal(normal)
	var velocity := velocity_hint
	var gravity := 0.0
	match kind:
		"debris", "shard", "shell":
			if velocity == Vector3.ZERO:
				velocity = Vector3(game_state.rng.randf_range(-4.5, 4.5),
					game_state.rng.randf_range(3.5, 8.5),
					game_state.rng.randf_range(-4.5, 4.5))
			if kind == "shell" and velocity_hint == Vector3.ZERO:
				velocity = MovementRules.camera_right(player_state.cam_yaw) \
					* 2.2 + Vector3(0, 2.6, 0)
			gravity = 17.0
		"blood":
			if velocity == Vector3.ZERO:
				velocity = Vector3(game_state.rng.randf_range(-2.5, 2.5),
					game_state.rng.randf_range(0.5, 3.0),
					game_state.rng.randf_range(-2.5, 2.5))
			gravity = 15.0
		"smoke", "puff":
			if velocity == Vector3.ZERO:
				velocity = Vector3(game_state.rng.randf_range(-0.4, 0.4), 1.5,
					game_state.rng.randf_range(-0.4, 0.4))
	node.scale = Vector3.ONE * 0.2
	_register_effect(node, kind, life, size, velocity, gravity, pool_kind)
	var entry: Dictionary = effects[effects.size() - 1]
	entry["fade_material"] = mat
	entry["base_alpha"] = color.a
	entry["ground_y"] = _ground_height_at(point)
	entry["rested"] = false
	entry["splatted"] = false
	return node


static func _basis_from_normal(normal: Vector3) -> Basis:
	var y_axis := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var helper := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 \
		else Vector3.RIGHT
	var x_axis := helper.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


static func ground_height_fallback(point: Vector3) -> float:
	var plaza_distance := Vector2(point.x, point.z - 48.0).length()
	if plaza_distance < 11.5:
		return 0.18
	for cross_z in [-90.0, -30.0, 30.0, 90.0]:
		if absf(point.z - cross_z) < 7.0 and absf(point.x) < 71.0:
			return 0.07
	if absf(point.x) <= 9.15:
		return 0.06
	if absf(point.x) <= 15.4:
		return 0.10
	if (point.x >= 32.5 and point.x <= 43.5) \
			or (point.x >= -40.0 and point.x <= -33.0):
		return 0.06
	return 0.02


func _ground_height_at(point: Vector3) -> float:
	var fallback := ground_height_fallback(point)
	if not is_inside_tree():
		return fallback
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3(0.0, 2.5, 0.0),
		Vector3(point.x, -8.0, point.z), 1)
	if player_state != null and player_state.player != null:
		query.exclude = [player_state.player.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_y := float((hit["position"] as Vector3).y)
		if hit_y <= point.y + 0.65:
			return hit_y
	return fallback


func _register_effect(node: Node3D, kind: String, life: float, size: float,
		velocity: Vector3, gravity: float, pool_kind: String = "") -> void:
	if effects.size() >= game_state.effect_cap and not effects.is_empty():
		var old: Dictionary = effects.pop_front()
		_release_visual(old["node"])
	effects.append({"node": node, "kind": kind, "timer": life, "life": life,
		"size": size, "velocity": velocity, "gravity": gravity,
		"pool_kind": pool_kind,
		"spin": Vector3(game_state.rng.randf_range(-6.0, 6.0),
			game_state.rng.randf_range(-6.0, 6.0),
			game_state.rng.randf_range(-6.0, 6.0))})

func _update_effects(delta: float) -> void:
	flash_light.light_energy = maxf(flash_light.light_energy - delta * 26.0, 0.0)
	for i in range(effects.size() - 1, -1, -1):
		var effect: Dictionary = effects[i]
		var node: Node3D = effect["node"]
		if not is_instance_valid(node):
			effects.remove_at(i)
			continue
		var delay := float(node.get_meta("delay", 0.0))
		if delay > 0.0:
			node.set_meta("delay", delay - delta)
			node.visible = false
			continue
		node.visible = true
		effect["timer"] = float(effect["timer"]) - delta
		var t := clampf(1.0 - float(effect["timer"]) \
			/ maxf(float(effect["life"]), 0.01), 0.0, 1.0)
		var size := float(effect["size"])
		var kind := String(effect["kind"])
		var velocity: Vector3 = effect["velocity"]
		if not bool(effect.get("rested", false)):
			velocity.y -= float(effect["gravity"]) * delta
			effect["velocity"] = velocity
			node.position += velocity * delta
		match kind:
			"shockwave", "sound_ring":
				var ring_scale := lerpf(0.35, size, sqrt(t))
				node.scale = Vector3(ring_scale, ring_scale, ring_scale)
			"fireball":
				node.scale = Vector3.ONE * lerpf(0.45, size, sqrt(t))
				var fire_mat: StandardMaterial3D = effect.get("fade_material")
				if fire_mat != null:
					var frame := clampi(int(t * 15.0), 0, 15)
					fire_mat.uv1_offset = Vector3(
						float(frame % 4) * 0.25,
						float(frame / 4) * 0.25, 0.0)
			"glow", "projectile":
				node.scale = Vector3.ONE * size * (1.0 - t * 0.42)
			"smoke", "puff":
				node.scale = Vector3.ONE * lerpf(0.5, size * 1.75, t)
				velocity.y = lerpf(velocity.y, 1.15, delta * 1.8)
				velocity.x *= maxf(1.0 - delta * 1.4, 0.0)
				velocity.z *= maxf(1.0 - delta * 1.4, 0.0)
				effect["velocity"] = velocity
			"scorch":
				var scorch_grow := size * lerpf(0.72, 1.0, minf(t * 5.0, 1.0))
				node.scale = Vector3(scorch_grow, 1.0, scorch_grow)
			"blood_pool":
				var grow := size * minf(t * 3.0, 1.0)
				node.scale = Vector3(grow, 1.0, grow * 0.8)
			"debris", "shard", "shell", "blood":
				node.scale = Vector3.ONE * size
				var spin: Vector3 = effect["spin"]
				if not bool(effect.get("rested", false)):
					node.rotation += spin * delta
				var ground_y := float(effect.get("ground_y",
					ground_height_fallback(node.position)))
				var rest_y := ground_y + 0.10 * maxf(size, 0.25)
				if node.position.y <= rest_y and velocity.y <= 0.0:
					node.position.y = rest_y
					if kind == "blood" and not bool(effect.get("splatted", false)):
						effect["splatted"] = true
						_spawn_effect("blood_pool",
							Vector3(node.position.x, ground_y + 0.035,
								node.position.z),
							Color(0.34, 0.025, 0.035, 0.78),
							maxf(size * 1.35, 0.55), 5.5)
						velocity = Vector3.ZERO
						effect["velocity"] = velocity
						effect["rested"] = true
						effect["timer"] = minf(float(effect["timer"]), 0.18)
					elif absf(velocity.y) > 1.35:
						if kind == "shell" \
								and bool(effect.get("clink_on_bounce", false)) \
								and not bool(effect.get("clinked", false)) \
								and audio_manager != null \
								and audio_manager.has_method("play_at"):
							effect["clinked"] = true
							audio_manager.play_at("shell_clink",
								node.position, -16.0, 1.0, 0)
						velocity.y = absf(velocity.y) * 0.32
						velocity.x *= 0.68
						velocity.z *= 0.68
						spin *= 0.55
						effect["spin"] = spin
						effect["velocity"] = velocity
					else:
						velocity = Vector3.ZERO
						effect["velocity"] = velocity
						effect["spin"] = Vector3.ZERO
						effect["rested"] = true
						effect["timer"] = minf(float(effect["timer"]),
							0.55 if kind == "shell" else 0.85)
			"sparks":
				node.scale = Vector3.ONE * size * (1.0 - t * 0.45)
			"arc":
				node.scale = Vector3.ONE * lerpf(0.6, size, t)
				node.rotation.z -= delta * 7.0
			"charge_ring":
				var ring := lerpf(size, size * 0.52, t)
				node.scale = Vector3(ring, ring, ring)
				node.rotation.z += delta * 5.0
			"muzzle", "directional":
				node.scale = Vector3.ONE * size * (1.0 + t * 0.55)
		var fade_mat: StandardMaterial3D = effect.get("fade_material")
		if fade_mat != null:
			var base_alpha := float(effect.get("base_alpha", 1.0))
			var fade := 1.0
			if kind in ["scorch", "blood_pool"]:
				fade = 1.0 - smoothstep(0.72, 1.0, t)
			elif kind in ["debris", "shard", "shell"]:
				fade = 1.0 - smoothstep(0.78, 1.0, t)
			elif kind in ["beam", "tracer"]:
				fade = 1.0 - t
			else:
				fade = 1.0 - t * t
			var c := fade_mat.albedo_color
			c.a = base_alpha * clampf(fade, 0.0, 1.0)
			fade_mat.albedo_color = c
		if float(effect["timer"]) <= 0.0:
			_release_visual(node)
			effects.remove_at(i)
	for entry in damage_labels:
		if float(entry["timer"]) > 0.0:
			entry["timer"] = float(entry["timer"]) - delta
			var label: Label3D = entry["node"]
			label.position.y += delta * 2.4
			if float(entry["timer"]) <= 0.0:
				label.visible = false


func _show_damage_number(point: Vector3, damage: float, zone: String) -> void:
	for offset in damage_labels.size():
		var entry: Dictionary = damage_labels[
			(_label_cursor + offset) % damage_labels.size()]
		if float(entry["timer"]) <= 0.0:
			_label_cursor += offset + 1
			var label: Label3D = entry["node"]
			label.text = str(int(round(damage)))
			label.modulate = Color(1.0, 0.45, 0.2) if zone == "core" \
				else Color(1.0, 0.85, 0.35) if zone == "knee" else Color.WHITE
			label.position = point + Vector3(
				game_state.rng.randf_range(-0.8, 0.8), 1.2, 0)
			label.visible = true
			entry["timer"] = 0.85
			return


# --- HUD ---------------------------------------------------------------------------------
