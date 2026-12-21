class_name EffectManager
extends Node3D

const MF := preload("res://factories/mesh_factory.gd")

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
	"shockwave": 8, "sound_ring": 6, "scorch": 10, "blood_pool": 8,
	"debris": 16, "shard": 12, "shell": 12, "blood": 16, "arc": 6,
	"beam": 12, "directional": 8, "projectile": 24,
}
var flash_light: OmniLight3D
var shake_trauma := 0.0
var hitstop_active := false

func _build_pools() -> void:
	flash_light = OmniLight3D.new()
	flash_light.light_energy = 0.0
	flash_light.omni_range = 16.0
	flash_light.shadow_enabled = false
	add_child(flash_light)
	# Typed particle pools: fire, dust and blood each own a shaped soft
	# sphere material, so bursts never read as square sprites.
	var pool_specs: Array = [
		["fire", Color(1.0, 0.58, 0.22), 1.5, 5.0, 12.0, -9.0],
		["dust", Color(0.72, 0.68, 0.6, 0.55), 0.0, 3.0, 7.0, -2.0],
		["blood", Color(0.55, 0.05, 0.06), 0.0, 4.0, 10.0, -18.0],
		["sparks", Color(1.0, 0.82, 0.35), 2.2, 7.0, 15.0, -14.0],
	]
	for spec in pool_specs:
		for i in 4:
			var particles := GPUParticles3D.new()
			particles.amount = 34
			particles.lifetime = 0.8
			particles.one_shot = true
			particles.explosiveness = 0.92
			particles.visibility_aabb = AABB(Vector3(-18, -18, -18),
				Vector3(36, 36, 36))
			var process := ParticleProcessMaterial.new()
			process.direction = Vector3(0, 1, 0)
			process.spread = 62.0
			process.initial_velocity_min = float(spec[3])
			process.initial_velocity_max = float(spec[4])
			process.gravity = Vector3(0, float(spec[5]), 0)
			process.scale_min = 0.55
			process.scale_max = 1.45
			process.damping_min = 1.2
			process.damping_max = 2.6
			particles.process_material = process
			var draw_mesh := SphereMesh.new()
			draw_mesh.radius = 0.13
			draw_mesh.height = 0.26
			draw_mesh.radial_segments = 8
			draw_mesh.rings = 5
			draw_mesh.material = MF.material(spec[1], 0.7, 0.0, float(spec[2]))
			particles.draw_pass_1 = draw_mesh
			particles.emitting = false
			particles.set_meta("kind", String(spec[0]))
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
		"ring":
			var torus := TorusMesh.new()
			torus.inner_radius = 0.8
			torus.outer_radius = 1.0
			torus.rings = 28
			torus.ring_segments = 8
			mesh = torus
		"arc":
			var torus := TorusMesh.new()
			torus.inner_radius = 0.72
			torus.outer_radius = 1.0
			torus.rings = 24
			torus.ring_segments = 6
			mesh = torus
		"disc":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 0.03
			cylinder.radial_segments = 20
			mesh = cylinder
		"box":
			var box := BoxMesh.new()
			box.size = Vector3.ONE * 0.32
			mesh = box
		"beam":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.0
			cylinder.bottom_radius = 1.0
			cylinder.height = 1.0
			cylinder.radial_segments = 8
			mesh = cylinder
		"cone":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.32
			cone.height = 1.0
			cone.radial_segments = 10
			mesh = cone
		_:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 12
			sphere.rings = 8
			mesh = sphere
	_shared_meshes[kind] = mesh
	return mesh


func _create_visual_node(kind: String) -> Node3D:
	var node := Node3D.new()
	node.set_meta("pool_kind", kind)
	add_child(node)
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.85
	node.set_meta("fade_material", mat)
	var instance := MeshInstance3D.new()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = mat
	match kind:
		"shockwave", "sound_ring":
			instance.mesh = _shared_mesh("ring")
			if kind == "shockwave":
				instance.rotation.x = PI * 0.5
		"arc":
			instance.mesh = _shared_mesh("arc")
			instance.scale = Vector3(1.0, 1.0, 0.18)
		"scorch", "blood_pool":
			instance.mesh = _shared_mesh("disc")
		"debris", "shard", "shell":
			instance.mesh = _shared_mesh("box")
		"beam":
			instance.mesh = _shared_mesh("beam")
		"directional":
			instance.mesh = _shared_mesh("cone")
			instance.position = Vector3(0, 0, -0.5)
			instance.rotation.x = -PI * 0.5
			var core := MeshInstance3D.new()
			core.mesh = _shared_mesh("sphere")
			core.scale = Vector3.ONE * 0.44
			core.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.material_override = mat
			node.add_child(core)
		"blood":
			instance.mesh = _shared_mesh("sphere")
			instance.scale = Vector3(0.6, 0.9, 0.6)
		"smoke", "puff":
			instance.mesh = _shared_mesh("sphere")
			instance.scale = Vector3(0.97, 0.67, 0.97)
		_:
			instance.mesh = _shared_mesh("sphere")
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
	var emissive := kind in ["fireball", "glow", "shockwave",
		"sound_ring", "arc", "beam", "directional", "projectile"]
	mat.emission_enabled = emissive
	if emissive:
		mat.emission = color
		mat.emission_energy_multiplier = 2.0 if kind in [
			"fireball", "glow", "beam"] else 1.2
	if color.a < 0.999 or kind in ["smoke", "puff", "fireball", "glow",
			"scorch", "blood_pool", "shockwave", "sound_ring", "arc"]:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return mat


func burst(point: Vector3) -> void:
	burst_kind("fire", point)


## Typed pooled burst. Amount scales with the quality profile so Android
## low keeps the same read with fewer particles.

func burst_kind(kind: String, point: Vector3) -> void:
	var candidates: Array = []
	for particles in particle_pool:
		if String(particles.get_meta("kind", "")) == kind:
			candidates.append(particles)
	if candidates.is_empty():
		return
	var cursor := int(_particle_cursor.get(kind, 0))
	for offset in candidates.size():
		var node: GPUParticles3D = candidates[
			(cursor + offset) % candidates.size()]
		if not node.emitting:
			_particle_cursor[kind] = cursor + offset + 1
			var amount := maxi(int(34.0 * game_state.particle_scale), 8)
			if node.amount != amount:
				node.amount = amount
			node.global_position = point
			node.restart()
			return
	# All busy: reuse the next in rotation instead of allocating.
	var node: GPUParticles3D = candidates[cursor % candidates.size()]
	_particle_cursor[kind] = cursor + 1
	node.global_position = point
	node.restart()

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
	_register_effect(node, "beam", life, 1.0, Vector3.ZERO, 0.0, "beam")


## Shaped cone flash aimed along a direction, for muzzles and backblast.

func _spawn_directional(kind: String, point: Vector3, dir: Vector3,
		color: Color, size: float, life: float) -> Node3D:
	var node := _acquire_visual("directional")
	_style_visual(node, "directional", color)
	node.position = point
	node.rotation = Vector3.ZERO
	if dir.length() > 0.01:
		node.look_at(point + dir, Vector3.UP)
	node.scale = Vector3.ONE * size
	_register_effect(node, kind, life, size, Vector3.ZERO, 0.0,
		"directional")
	return node


## One effect entry point for smoke, fireball, shockwave, sound rings,
## debris, shards, shells, blood, pools, scorch, glow and sword arcs.
## Each gets its own fading material so lifetimes never leak.

func _spawn_effect(kind: String, point: Vector3, color: Color,
		size: float, life: float) -> Node3D:
	var pool_kind := kind if VISUAL_POOL_CAPS.has(kind) else "puff"
	var node := _acquire_visual(pool_kind)
	var mat := _style_visual(node, kind, color)
	node.position = point
	node.rotation = Vector3.ZERO
	var velocity := Vector3.ZERO
	var gravity := 0.0
	match kind:
		"debris", "shard", "shell":
			velocity = Vector3(game_state.rng.randf_range(-4.5, 4.5),
				game_state.rng.randf_range(3.5, 8.5),
				game_state.rng.randf_range(-4.5, 4.5))
			if kind == "shell":
				velocity = MovementRules.camera_right(player_state.cam_yaw) \
					* 2.2 + Vector3(0, 2.6, 0)
			gravity = 17.0
		"blood":
			velocity = Vector3(game_state.rng.randf_range(-2.5, 2.5),
				game_state.rng.randf_range(0.5, 3.0),
				game_state.rng.randf_range(-2.5, 2.5))
			gravity = 15.0
		"smoke", "puff":
			velocity = Vector3(game_state.rng.randf_range(-0.4, 0.4), 1.5,
				game_state.rng.randf_range(-0.4, 0.4))
	node.scale = Vector3.ONE * 0.2
	_register_effect(node, kind, life, size, velocity, gravity, pool_kind)
	var entry: Dictionary = effects[effects.size() - 1]
	entry["fade_material"] = mat
	entry["base_alpha"] = color.a
	return node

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
		var t := 1.0 - float(effect["timer"]) / maxf(float(effect["life"]), 0.01)
		var size := float(effect["size"])
		var velocity: Vector3 = effect["velocity"]
		velocity.y -= float(effect["gravity"]) * delta
		effect["velocity"] = velocity
		node.position += velocity * delta
		match String(effect["kind"]):
			"shockwave", "sound_ring":
				node.scale = Vector3.ONE * lerpf(0.4, size, sqrt(t))
			"fireball":
				node.scale = Vector3.ONE * lerpf(0.5, size, sqrt(t))
			"glow":
				node.scale = Vector3.ONE * size * (1.0 - t * 0.5)
			"smoke", "puff":
				node.scale = Vector3.ONE * lerpf(0.5, size * 1.7, t)
			"scorch":
				node.scale = Vector3(size, 1.0, size)
			"blood_pool":
				var grow := size * minf(t * 3.0, 1.0)
				node.scale = Vector3(grow, 1.0, grow * 0.8)
			"debris", "shard", "shell", "blood":
				node.scale = Vector3.ONE * size
				var spin: Vector3 = effect["spin"]
				node.rotation += spin * delta
				if node.position.y < 0.12:
					node.position.y = 0.12
					velocity.y = absf(velocity.y) * 0.3
					effect["velocity"] = velocity
			"arc":
				node.scale = Vector3.ONE * lerpf(0.6, size, t)
				node.rotation.z -= delta * 7.0
			"muzzle":
				node.scale = Vector3.ONE * size * (1.0 + t * 0.8)
		var fade_mat: StandardMaterial3D = effect.get("fade_material")
		if fade_mat != null and String(effect["kind"]) in \
				["smoke", "puff", "fireball", "glow", "shockwave",
				"sound_ring", "arc"]:
			var c := fade_mat.albedo_color
			c.a = float(effect.get("base_alpha", 1.0)) * (1.0 - t * t)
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
