class_name ProjectileSystem
extends Node3D

const MF := preload("res://factories/mesh_factory.gd")

const MAX_PROJECTILES := 40
var audio_manager: Node
var destruction_manager: Node
var effect_manager: Node
var monster_controller: Node
var monster_combat: Node
var player_combat: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	effect_manager = dependencies["effects"]
	monster_controller = dependencies["monster"]
	monster_combat = dependencies["monster_combat"]
	player_combat = dependencies["player_combat"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]

var projectiles: Array = []
var _root_pool: Array = []

func _spawn_projectile(weapon: Dictionary, from: Vector3, dir: Vector3) -> void:
	if projectiles.size() >= MAX_PROJECTILES:
		var old: Dictionary = projectiles.pop_front()
		_release_projectile_node(old["node"])
	var node: Node3D = _root_pool.pop_back() if not _root_pool.is_empty() else Node3D.new()
	if node.get_parent() == null:
		add_child(node)
	node.position = from
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	node.visible = true
	var color: Color = weapon["color"]
	var flame: MeshInstance3D = null
	match String(weapon["id"]):
		"bazooka", "rocket":
			var body := MF.cylinder(node, 0.14, 0.16, 0.85, Vector3.ZERO,
				Color(0.32, 0.35, 0.3), 10)
			body.rotation.x = PI * 0.5
			MF.cone(node, 0.14, 0.32, Vector3(0, 0, -0.58), color, 10).rotation.x = -PI * 0.5
			for fin in 4:
				var angle := TAU * float(fin) / 4.0
				var fin_mesh := MF.box(node, Vector3(0.03, 0.34, 0.3),
					Vector3(sin(angle) * 0.16, cos(angle) * 0.16, 0.42),
					Color(0.25, 0.27, 0.25))
				fin_mesh.rotation.z = -angle
			flame = MF.cone(node, 0.17, 0.85, Vector3(0, 0, 0.85),
				Color(1.0, 0.6, 0.2), 10)
			flame.rotation.x = PI * 0.5
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"grenade":
			MF.sphere(node, 0.17, Vector3.ZERO, Color(0.22, 0.34, 0.2))
			MF.box(node, Vector3(0.08, 0.08, 0.2), Vector3(0, 0.14, 0.12), color, 0.4, 1.2)
			MF.cylinder(node, 0.05, 0.05, 0.16, Vector3(0, 0.18, -0.05), Color(0.65, 0.68, 0.7), 8)
		"bow":
			var shaft := MF.cylinder(node, 0.025, 0.025, 0.9, Vector3.ZERO,
				Color(0.7, 0.72, 0.75), 6)
			shaft.rotation.x = PI * 0.5
			MF.cone(node, 0.07, 0.2, Vector3(0, 0, -0.55), color, 8).rotation.x = -PI * 0.5
			for fletch in 3:
				var angle := TAU * float(fletch) / 3.0
				MF.box(node, Vector3(0.02, 0.16, 0.22),
					Vector3(sin(angle) * 0.07, cos(angle) * 0.07, 0.42), color)
	node.look_at(from + dir, Vector3.UP)
	projectiles.append({
		"node": node, "velocity": dir * float(weapon["projectile_speed"]),
		"weapon": weapon, "life": 6.0, "trail_timer": 0.0,
		"flame": flame, "roll": 0.0, "bounces": 0, "fuse": 2.2,
	})

func _update_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var proj: Dictionary = projectiles[i]
		var node: Node3D = proj["node"]
		var weapon: Dictionary = proj["weapon"]
		var weapon_id := String(weapon["id"])
		var velocity: Vector3 = proj["velocity"]
		if weapon_id == "grenade":
			velocity.y -= 18.0 * delta
			proj["fuse"] = float(proj.get("fuse", 2.2)) - delta
		elif weapon_id == "bazooka":
			velocity.y -= 3.2 * delta
		elif weapon_id == "bow":
			# A full draw flies flatter. Charge is stored on the weapon
			# dictionary the manager built for this shot.
			velocity.y -= lerpf(6.5, 2.2,
				float(weapon.get("charge_fraction", 0.0))) * delta
		elif weapon_id == "rocket" and monster_controller.monster_state != "dead":
			# Mild homing is the rocket identity against the dumbfire
			# bazooka: steer toward the nearest weak point, never snap.
			var best_center := Vector3.ZERO
			var best_dist := 1e9
			for zone in monster_combat._monster_zones():
				var center: Vector3 = zone["center"]
				var dist := node.position.distance_to(center)
				if dist < best_dist:
					best_dist = dist
					best_center = center
			if best_dist < 90.0 and best_dist > 4.0:
				var speed := velocity.length()
				var desired := (best_center - node.position).normalized() * speed
				velocity = velocity.lerp(desired, clampf(delta * 1.6, 0.0, 1.0))
		proj["velocity"] = velocity
		proj["life"] = float(proj["life"]) - delta
		node.position += velocity * delta
		if velocity.length() > 0.1:
			node.look_at(node.position + velocity, Vector3.UP)
			# Rockets roll around their flight axis, fins and all.
			if weapon_id in ["bazooka", "rocket"]:
				proj["roll"] = float(proj["roll"]) + delta * 9.0
				node.rotate_object_local(Vector3.FORWARD, delta * 9.0)
		var flame: MeshInstance3D = proj.get("flame")
		if flame != null:
			var flicker := 0.85 + 0.35 * sin(game_state.elapsed * 55.0 + float(i) * 2.0)
			flame.scale = Vector3(1.0, flicker, 1.0)
		proj["trail_timer"] = float(proj["trail_timer"]) - delta
		if float(proj["trail_timer"]) <= 0.0:
			# Trail density follows the quality particle budget, so
			# Android Low keeps the ribbon read with fewer segments.
			var budget: float = effect_manager.effect_budget_scale() \
				if effect_manager.has_method("effect_budget_scale") \
				else 1.0
			var interval_scale := lerpf(1.9, 1.0, budget)
			if weapon_id in ["bazooka", "rocket"]:
				proj["trail_timer"] = 0.045 * interval_scale
				var back := -velocity.normalized()
				# Spiral offset: rocket turbulence curls harder than
				# the heavier bazooka shell.
				var side := Vector3.UP.cross(velocity.normalized())
				if side.length() < 0.01:
					side = Vector3.RIGHT
				side = side.normalized()
				var curl := sin(float(proj["roll"]) * 2.0) \
					* (0.22 if weapon_id == "rocket" else 0.1)
				effect_manager.spawn_smoke_ribbon(
					node.position + back * 0.6 + side * curl
						+ Vector3(0, cos(float(proj["roll"]) * 2.0)
							* curl * 0.6, 0),
					back * 1.4 + Vector3(0, 0.55, 0),
					Color(0.68, 0.67, 0.64, 0.36),
					0.72 if weapon_id == "bazooka" else 0.55, 1.2)
				# Exhaust flare at the motor mouth.
				effect_manager._spawn_effect("glow",
					node.position + back * 0.75,
					Color(1.0, 0.62, 0.25),
					0.55 if weapon_id == "bazooka" else 0.45, 0.16)
			elif weapon_id == "grenade":
				proj["trail_timer"] = 0.07 * interval_scale
				effect_manager._spawn_effect("glow", node.position, Color(0.62, 1.0, 0.38), 0.28, 0.16)
				effect_manager._spawn_effect("sparks", node.position,
					Color(0.75, 1.0, 0.45), 0.22, 0.2)
			else:
				# Bow arrow energy trail, brighter at full draw.
				proj["trail_timer"] = 0.05 * interval_scale
				var charge := float(weapon.get("charge_fraction", 0.0))
				effect_manager._spawn_effect("puff",
					node.position - velocity.normalized() * 0.35,
					Color(0.65, 1.0, 0.55, 0.35 + charge * 0.3),
					0.3 + charge * 0.22, 0.38)
		var exploded := false
		if monster_controller.monster_state != "dead":
			for zone in monster_combat._monster_zones():
				var center: Vector3 = zone["center"]
				if node.position.distance_to(center) <= float(zone["radius"]) + 0.4:
					exploded = true
					break
		# Facades stop projectiles at the real building box.
		if not exploded and DestructionCalculator.point_in_boxes(node.position,
				destruction_registry.building_boxes, 0.25):
			exploded = true
			if weapon_id == "bow":
				audio_manager.play_sound("thock", -8.0)
			else:
				player_combat._glass_shatter_fx(node.position)
		if node.position.y <= 0.18:
			node.position.y = 0.18
			if weapon_id == "grenade" and int(proj.get("bounces", 0)) < 1 and velocity.y < -2.0:
				proj["bounces"] = int(proj.get("bounces", 0)) + 1
				velocity.y = -velocity.y * 0.42
				velocity.x *= 0.72
				velocity.z *= 0.72
				proj["velocity"] = velocity
				audio_manager.play_at("grenade_bounce", node.position,
					-9.0, 1.0, 0)
				effect_manager.burst_kind("dust", node.position)
			else:
				exploded = true
		if weapon_id == "grenade" and float(proj.get("fuse", 1.0)) <= 0.0:
			exploded = true
		if exploded or float(proj["life"]) <= 0.0:
			_explode(node.position, weapon)
			_release_projectile_node(node)
			projectiles.remove_at(i)

func _explode(point: Vector3, weapon: Dictionary) -> void:
	var splash := float(weapon["splash_radius"])
	if splash > 0.0:
		# Layered blast: fireball core, shockwave ring, debris chunks,
		# sparks, dust, ground scorch, flash, shake and a short hitstop
		# when the blast is close enough to feel.
		if audio_manager.has_method("play_at"):
			audio_manager.play_at("explosion", point, -3.0, 1.0, 3)
			audio_manager.play_at("debris", point, -8.0, 1.0, 1)
		else:
			audio_manager.play_sound("explosion", -3.0)
			audio_manager.play_sound("debris", -8.0)
		effect_manager.burst_kind("fire", point)
		effect_manager.burst_kind("sparks", point)
		effect_manager.burst_kind("dust", point + Vector3(0, 0.4, 0))
		effect_manager._spawn_effect("fireball", point, Color(1.0, 0.58, 0.2), splash * 0.85, 0.42)
		effect_manager._spawn_effect("shockwave", point, Color(1.0, 0.66, 0.3), splash, 0.5)
		for i in 8:
			effect_manager._spawn_effect("debris", point + Vector3(game_state.rng.randf_range(-0.5, 0.5),
				game_state.rng.randf_range(0.0, 0.8), game_state.rng.randf_range(-0.5, 0.5)),
				Color(0.3, 0.29, 0.28), game_state.rng.randf_range(0.3, 0.8), 1.15)
		for i in 4:
			effect_manager._spawn_effect("smoke", point + Vector3(game_state.rng.randf_range(-1.2, 1.2),
				game_state.rng.randf_range(0.5, 1.8), game_state.rng.randf_range(-1.2, 1.2)),
				Color(0.3, 0.29, 0.29, 0.42), 1.7, 1.8)
		effect_manager._spawn_effect("scorch", Vector3(point.x, 0.06, point.z),
			Color(0.04, 0.04, 0.04, 0.78), splash * 0.8, 9.0)
		effect_manager._flash(point, Color(1.0, 0.62, 0.3), 3.4)
		var player_dist = player_state.player.global_position.distance_to(point)
		effect_manager.add_shake(clampf(0.6 - player_dist * 0.008, 0.1, 0.55))
		if player_dist < 26.0:
			effect_manager._hitstop(0.045)
		var best_zone := ""
		var best_part := ""
		var best_point := point
		var best_dist := 1e9
		if monster_controller.monster_state != "dead":
			for zone in monster_combat._monster_zones():
				var center: Vector3 = zone["center"]
				var dist := point.distance_to(center) - float(zone["radius"])
				if dist < best_dist:
					best_dist = dist
					best_zone = String(zone["zone"])
					best_part = String(zone.get("part", ""))
					best_point = center
		if best_zone != "" and best_dist <= splash:
			var damage := MonsterCombatRules.splash_damage(float(weapon["damage"]),
				maxf(best_dist, 0.0), splash)
			monster_combat._damage_monster(damage, best_zone, point, String(weapon["id"]), best_part)
		_collateral_at(point, weapon, splash)
	else:
		effect_manager.burst_kind("sparks", point)
		var hit_monster := false
		if monster_controller.monster_state != "dead":
			for zone in monster_combat._monster_zones():
				var center: Vector3 = zone["center"]
				if point.distance_to(center) <= float(zone["radius"]) + 1.2:
					if String(zone["zone"]) == "armor":
						audio_manager.play_at("armor_hit", point,
							-8.0, 1.1, 1)
					else:
						audio_manager.play_at("flesh_hit", point,
							-7.0, 1.1, 1)
					if player_combat != null \
							and player_combat.has_method(
								"_weak_point_feedback"):
						player_combat._weak_point_feedback(weapon,
							point, String(zone["zone"]),
							String(zone.get("part", "")))
					monster_combat._damage_monster(float(weapon["damage"]), String(zone["zone"]), point, String(weapon["id"]), String(zone.get("part", "")))
					hit_monster = true
					break
		if not hit_monster:
			audio_manager.play_sound("thock", -6.0)
		if not hit_monster:
			_collateral_at(point, weapon, 1.6)


## Weapon collateral: entries near the impact take a small damage fraction.

func _collateral_at(point: Vector3, weapon: Dictionary, radius: float) -> void:
	var weapon_id := String(weapon["id"])
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) >= 1.0:
			continue
		var entry_pos: Vector3 = destruction_manager._entry_position(entry)
		var dist := Vector2(point.x - entry_pos.x, point.z - entry_pos.z).length()
		var reach := radius + float(entry.get("radius", 1.0)) * 0.6
		if dist > reach:
			continue
		var fraction := DestructionCalculator.collateral_damage(weapon_id, dist, reach)
		if String(entry["kind"]) == "npc":
			fraction *= 0.7
		if fraction > 0.003:
			destruction_manager._damage_entry(entry, fraction, point, false)


func _release_projectile_node(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()
	(node as Node3D).visible = false
	(node as Node3D).position = Vector3(0, -1000, 0)
	if _root_pool.size() < MAX_PROJECTILES and not _root_pool.has(node):
		_root_pool.append(node)
	else:
		node.queue_free()


func release_all_projectiles() -> void:
	for proj in projectiles:
		_release_projectile_node(proj["node"])
	projectiles.clear()
