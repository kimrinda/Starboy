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

func burst(point: Vector3) -> void:
	burst_kind("fire", point)


## Typed pooled burst. Amount scales with the quality profile so Android
## low keeps the same read with fewer particles.

func burst_kind(kind: String, point: Vector3) -> void:
	for particles in particle_pool:
		var node := particles as GPUParticles3D
		if String(node.get_meta("kind", "")) == kind and not node.emitting:
			node.amount = maxi(int(34.0 * game_state.particle_scale), 8)
			node.global_position = point
			node.restart()
			return

func _flash(point: Vector3, color: Color, energy: float) -> void:
	flash_light.global_position = point
	flash_light.light_color = color
	flash_light.light_energy = energy

func _beam(from: Vector3, to: Vector3, color: Color, width: float, life: float) -> void:
	var node := Node3D.new()
	add_child(node)
	var length := from.distance_to(to)
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.material = MF.material(color, 0.4, 0.0, 2.4)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(instance)
	var dir := (to - from).normalized()
	var x_axis := Vector3.UP.cross(dir)
	if x_axis.length() < 0.01:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(dir).normalized()
	node.global_transform = Transform3D(
		Basis(x_axis, dir * length, z_axis), (from + to) * 0.5)
	_register_effect(node, "beam", life, 1.0, Vector3.ZERO, 0.0)


## Shaped cone flash aimed along a direction, for muzzles and backblast.

func _spawn_directional(kind: String, point: Vector3, dir: Vector3,
		color: Color, size: float, life: float) -> Node3D:
	var node := Node3D.new()
	node.position = point
	add_child(node)
	var cone := MF.cone(node, 0.32, 1.0, Vector3(0, 0, -0.5), color, 10)
	cone.rotation.x = -PI * 0.5
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MF.sphere(node, 0.22, Vector3.ZERO, Color(1.0, 0.9, 0.6), 2.6)
	if dir.length() > 0.01:
		node.look_at(point + dir, Vector3.UP)
	node.scale = Vector3.ONE * size
	_register_effect(node, kind, life, size, Vector3.ZERO, 0.0)
	return node


## One effect entry point for smoke, fireball, shockwave, sound rings,
## debris, shards, shells, blood, pools, scorch, glow and sword arcs.
## Each gets its own fading material so lifetimes never leak.

func _spawn_effect(kind: String, point: Vector3, color: Color,
		size: float, life: float) -> Node3D:
	var node := Node3D.new()
	node.position = point
	add_child(node)
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if color.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match kind:
		"shockwave", "sound_ring":
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 0.8
			ring_mesh.outer_radius = 1.0
			ring_mesh.rings = 28
			ring_mesh.ring_segments = 8
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.9
			ring_mesh.material = mat
			var ring := MeshInstance3D.new()
			ring.mesh = ring_mesh
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(ring)
			if kind == "shockwave":
				ring.rotation.x = PI * 0.5
		"fireball", "glow":
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 2.0
			var ball := MF.sphere(node, 0.5, Vector3.ZERO, color, 2.0)
			ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"scorch", "blood_pool":
			var disc := MF.cylinder(node, 0.5, 0.5, 0.03, Vector3.ZERO,
				color, 20)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"debris", "shard", "shell":
			var chunk := MF.box(node, Vector3.ONE * 0.32, Vector3.ZERO, color, 0.9)
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			velocity = Vector3(game_state.rng.randf_range(-4.5, 4.5),
				game_state.rng.randf_range(3.5, 8.5), game_state.rng.randf_range(-4.5, 4.5))
			if kind == "shell":
				velocity = MovementRules.camera_right(player_state.cam_yaw) * 2.2 \
					+ Vector3(0, 2.6, 0)
			gravity = 17.0
		"blood":
			var drop := MF.sphere(node, 0.3, Vector3.ZERO, color, 0.0,
				Vector3(1.0, 1.5, 1.0))
			drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			velocity = Vector3(game_state.rng.randf_range(-2.5, 2.5),
				game_state.rng.randf_range(0.5, 3.0), game_state.rng.randf_range(-2.5, 2.5))
			gravity = 15.0
		"arc":
			var arc_mesh := TorusMesh.new()
			arc_mesh.inner_radius = 0.72
			arc_mesh.outer_radius = 1.0
			arc_mesh.rings = 24
			arc_mesh.ring_segments = 6
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.6
			arc_mesh.material = mat
			var arc := MeshInstance3D.new()
			arc.mesh = arc_mesh
			arc.scale = Vector3(1.0, 1.0, 0.18)
			arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(arc)
		_: # smoke and puff
			var puff := MF.sphere(node, 0.42, Vector3.ZERO, color, 0.0,
				Vector3(1.15, 0.8, 1.15))
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			velocity = Vector3(game_state.rng.randf_range(-0.4, 0.4), 1.5,
				game_state.rng.randf_range(-0.4, 0.4))
	# Unique fading material on the visible mesh so smoke, rings and
	# fireballs dissolve instead of popping out at end of life.
	if kind in ["smoke", "puff", "fireball", "glow", "scorch", "blood_pool"]:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for child in node.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).material_override = mat
	node.scale = Vector3.ONE * 0.2
	_register_effect(node, kind, life, size, velocity, gravity)
	var entry: Dictionary = effects[effects.size() - 1]
	entry["fade_material"] = mat
	entry["base_alpha"] = color.a
	return node

func _register_effect(node: Node3D, kind: String, life: float, size: float,
		velocity: Vector3, gravity: float) -> void:
	if effects.size() >= game_state.effect_cap:
		var old: Dictionary = effects.pop_front()
		(old["node"] as Node).queue_free()
	effects.append({"node": node, "kind": kind, "timer": life, "life": life,
		"size": size, "velocity": velocity, "gravity": gravity,
		"spin": Vector3(game_state.rng.randf_range(-6.0, 6.0),
			game_state.rng.randf_range(-6.0, 6.0), game_state.rng.randf_range(-6.0, 6.0))})

func _update_effects(delta: float) -> void:
	flash_light.light_energy = maxf(flash_light.light_energy - delta * 26.0, 0.0)
	for i in range(effects.size() - 1, -1, -1):
		var effect: Dictionary = effects[i]
		var node: Node3D = effect["node"]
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
			node.queue_free()
			effects.remove_at(i)
	for entry in damage_labels:
		if float(entry["timer"]) > 0.0:
			entry["timer"] = float(entry["timer"]) - delta
			var label: Label3D = entry["node"]
			label.position.y += delta * 2.4
			if float(entry["timer"]) <= 0.0:
				label.visible = false

func _show_damage_number(point: Vector3, damage: float, zone: String) -> void:
	for entry in damage_labels:
		if float(entry["timer"]) <= 0.0:
			var label: Label3D = entry["node"]
			label.text = str(int(round(damage)))
			label.modulate = Color(1.0, 0.45, 0.2) if zone == "core" \
				else Color(1.0, 0.85, 0.35) if zone == "knee" else Color.WHITE
			label.position = point + Vector3(game_state.rng.randf_range(-0.8, 0.8), 1.2, 0)
			label.visible = true
			entry["timer"] = 0.85
			return


# --- HUD ---------------------------------------------------------------------------------
