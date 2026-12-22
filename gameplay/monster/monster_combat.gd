class_name MonsterCombat
extends Node3D

const MF := preload("res://factories/mesh_factory.gd")

var audio_manager: Node
var effect_manager: Node
var hud_controller: Node
var game_manager: Node
var monster_controller: Node
var npc_controller: Node
var npc_ai: Node
var player_combat: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var traffic_manager: Node
var weapon_manager: Node

var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	event_bus = dependencies.get("events")
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	hud_controller = dependencies["hud"]
	game_manager = dependencies["manager"]
	monster_controller = dependencies["monster"]
	npc_controller = dependencies["npc"]
	npc_ai = dependencies["npc_ai"]
	player_combat = dependencies["player_combat"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	traffic_manager = dependencies["traffic"]
	weapon_manager = dependencies.get("weapons")


func _monster_zones() -> Array:
	# Zones ride BoneAttachment3D weak point markers when the GLB skeleton
	# exists, authored offsets otherwise. Small front zones (eye, jaw) sit
	# ahead of the body sphere so surface distance picks them. Offsets are
	# world space along facing and side, tuned from the bone rest pose:
	# Head bone sits near y 21.7, Chest near y 17.1, Shin near y 6.6.
	var zones: Array = []
	var facing := MovementRules.monster_forward(monster_controller.monster_root.rotation.y)
	var side := Vector3(cos(monster_controller.monster_root.rotation.y), 0.0,
		-sin(monster_controller.monster_root.rotation.y))
	var base = monster_controller.monster_root.global_position
	var knee_left: Vector3 = monster_controller.marker_position("leg_left") + facing * 1.5 + Vector3(0, 0.3, 0)
	var knee_right: Vector3 = monster_controller.marker_position("leg_right") + facing * 1.5 + Vector3(0, 0.3, 0)
	var core: Vector3 = monster_controller.marker_position("core") + facing * 3.4 + Vector3(0, 1.0, 0)
	var head: Vector3 = monster_controller.marker_position("head") + facing * 1.0 + Vector3(0, 1.6, 0)
	var eye: Vector3 = monster_controller.marker_position("head") + facing * 2.4 + side * 1.05 + Vector3(0, 2.2, 0)
	var jaw: Vector3 = monster_controller.marker_position("jaw") + facing * 2.2 + Vector3(0, -0.2, 0)
	var arm_left: Vector3 = monster_controller.marker_position("arm_left")
	var arm_right: Vector3 = monster_controller.marker_position("arm_right")
	zones.append({"zone": "knee", "center": knee_left, "radius": 1.9, "part": "leg_left"})
	zones.append({"zone": "knee", "center": knee_right, "radius": 1.9, "part": "leg_right"})
	# Shin weak points glow too, so they carry hit zones on the same
	# leg part instead of letting direct shots pass through the glow.
	zones.append({"zone": "knee", "radius": 1.45, "part": "leg_left",
		"center": monster_controller.marker_position("leg_left")
			+ facing * 1.35 + Vector3(0, -3.0, 0)})
	zones.append({"zone": "knee", "radius": 1.45, "part": "leg_right",
		"center": monster_controller.marker_position("leg_right")
			+ facing * 1.35 + Vector3(0, -3.0, 0)})
	zones.append({"zone": "core", "center": core, "radius": 2.3, "part": "core"})
	zones.append({"zone": "head", "center": head, "radius": 3.0, "part": "head"})
	zones.append({"zone": "head", "center": eye, "radius": 0.95, "part": "eye"})
	zones.append({"zone": "head", "center": jaw, "radius": 1.5, "part": "jaw"})
	# Arm zones ride the real forearm segments toward the claws, and
	# body and armor follow Spine and Chest markers, so kneeling does
	# not leave invisible hit volume floating above the torso.
	var arm_zones_added := 0
	for segment in monster_controller.body_segments():
		if not String(segment["name"]).begins_with("forearm"):
			continue
		var mid: Vector3 = (segment["a"] + segment["b"]) * 0.5
		var local: Vector3 = monster_controller.monster_root.global_transform \
			.affine_inverse() * mid
		zones.append({"zone": "body", "center": mid, "radius": 2.5,
			"part": "arm_left" if local.x < 0.0 else "arm_right"})
		arm_zones_added += 1
	if arm_zones_added == 0:
		zones.append({"zone": "body", "center": arm_left, "radius": 2.6, "part": "arm_left"})
		zones.append({"zone": "body", "center": arm_right, "radius": 2.6, "part": "arm_right"})
	zones.append({"zone": "body", "radius": 5.4, "part": "body",
		"center": monster_controller.marker_position("body") + Vector3(0, 1.6, 0)})
	zones.append({"zone": "armor", "radius": 4.4, "part": "body",
		"center": monster_controller.marker_position("core")
			+ Vector3(0, 3.4, 0) - facing})
	return zones

func _raycast_monster(origin: Vector3, dir: Vector3, max_range: float, assist_radius: float = 0.0) -> Dictionary:
	var best_t := max_range
	var best_zone := ""
	var best_part := ""
	var best_point := origin + dir * max_range
	if monster_controller.monster_state != "dead":
		for zone in _monster_zones():
			var center: Vector3 = zone["center"]
			var radius := float(zone["radius"])
			var to_center := center - origin
			var t := to_center.dot(dir)
			if t < 0.0:
				continue
			var closest := origin + dir * t
			var miss := closest.distance_to(center)
			if miss <= radius + assist_radius:
				# Surface distance, so small front zones beat the body.
				var effective_radius := radius + assist_radius
				var surface_t := t - sqrt(maxf(effective_radius * effective_radius - miss * miss, 0.0))
				if surface_t < best_t:
					best_t = surface_t
					best_zone = String(zone["zone"])
					best_part = String(zone.get("part", ""))
					best_point = origin + dir * surface_t
	# Buildings block hitscan. A facade closer than the monster eats the
	# shot, shatters glass and takes collateral instead.
	var blocked := false
	var building_t := DestructionCalculator.ray_aabb_distance(origin, dir, destruction_registry.building_boxes,
		max_range)
	if building_t > 0.0 and building_t < best_t:
		best_t = building_t
		best_zone = ""
		best_point = origin + dir * building_t
		blocked = true
		player_combat._glass_shatter_fx(best_point)
	if dir.y < -0.001:
		var ground_t := -origin.y / dir.y
		if ground_t > 0.0 and ground_t < best_t:
			best_t = ground_t
			best_zone = ""
			best_point = origin + dir * ground_t
			blocked = false
	return {"hit": best_zone != "", "zone": best_zone, "part": best_part, "point": best_point,
		"distance": best_t, "blocked": blocked}

## Damage pipeline for the long run, in order: zone multiplier, weapon
## wound identity, act armor on lazy body fire, adaptation resistance,
## core crack and build bonuses, then the act HP gate. Overflow past a
## gate becomes score and stagger progress instead of a skipped act.
func _damage_monster(base_damage: float, zone: String, point: Vector3,
		weapon_id: String = "", part: String = "") -> void:
	if monster_controller.monster_state == "dead" or game_state.game_over:
		return
	var core_exposed = monster_controller.monster_state == "kneel"
	var yaw = monster_controller.monster_root.rotation.y
	var rel = point - monster_controller.monster_root.global_position
	var local_x = rel.dot(Vector3(cos(yaw), 0.0, -sin(yaw)))
	var local_z = rel.dot(MovementRules.monster_forward(yaw))
	var wound := MonsterCombatRules.classify_wound(zone, local_x, point.y)
	# Marker zones know their exact part. Classification from local space
	# stays as the fallback for splash and sword hits.
	if part != "":
		wound = part
	var damage := MonsterCombatRules.apply_damage(base_damage, zone, core_exposed)
	damage *= MonsterCombatRules.weapon_wound_multiplier(weapon_id, wound)
	damage *= MonsterCombatRules.act_armor_multiplier(zone, wound,
		game_state.act_index, core_exposed)
	damage *= MonsterCombatRules.adaptation_multiplier(weapon_id,
		monster_controller.adapted_weapon, monster_controller.adapt_timer)
	if weapon_id == "cryo":
		monster_controller.chill_stacks = mini(
			monster_controller.chill_stacks + 1, WeaponData.CRYO_MAX_STACKS)
		monster_controller.chill_timer = 4.5
	elif weapon_id != "":
		damage *= WeaponData.brittle_damage_multiplier(
			monster_controller.chill_stacks)
	if monster_controller.monster_state == "retreat":
		damage *= 0.15
	if zone == "core" and core_exposed:
		damage *= float(monster_controller.consequences()["core_damage_multiplier"])
		damage *= float(game_state.build_modifiers.get("core_damage", 1.0))
	# Legacy saves from before act gates can load with HP far below the
	# current floor. Those runs skip the gate instead of feeling immune.
	var gate_act: int = game_state.act_index
	if monster_controller.monster_hp \
			< MonsterCombatRules.act_hp_floor(gate_act) - 3000.0:
		gate_act = MonsterCombatRules.ACT_HP_FLOORS.size() - 1
	var gated := MonsterCombatRules.gated_damage(
		monster_controller.monster_hp, damage, gate_act)
	var overflow := damage - gated
	monster_controller.monster_hp = maxf(
		monster_controller.monster_hp - gated, 0.0)
	if overflow > 1.0:
		game_state.add_score(int(overflow * 0.6))
		if wound in ["leg_left", "leg_right"]:
			monster_controller.leg_damage += overflow * 0.5
	if event_bus != null:
		event_bus.monster_damaged.emit(zone, gated)
	monster_controller.wound_counts[wound] = int(monster_controller.wound_counts.get(wound, 0)) + 1
	monster_controller.recent_damage += gated
	if weapon_id != "":
		monster_controller.damage_history[weapon_id] = \
			float(monster_controller.damage_history.get(weapon_id, 0.0)) + gated
	_check_adaptation(weapon_id)
	_apply_body_part_damage(wound, gated, core_exposed)
	effect_manager._show_damage_number(point, gated, zone)
	if hud_controller != null and hud_controller.has_method("show_hit_marker"):
		hud_controller.show_hit_marker(zone in ["core", "knee", "head", "eye", "jaw"])
	_wound_fx(wound, point, Vector3(local_x, point.y, local_z), gated)
	if weapon_manager != null:
		weapon_manager.award_progress(gated, zone, core_exposed)
	game_state.add_score(int(gated * (0.35 if zone == "core" and core_exposed else 0.12)))
	if monster_controller.monster_hurt_timer <= 0.0:
		monster_controller.monster_hurt_timer = 0.55
	monster_controller.last_hurt_part = wound
	monster_controller.hurt_part_timer = 0.55
	match MonsterCombatRules.wound_reaction(wound):
		"blind_flinch", "flinch":
			monster_controller.head_flinch_timer = 0.7
			audio_manager.play_at("flesh_hit", point, -5.0, 1.2, 1)
		"bite_roar":
			monster_controller.bite_timer = maxf(monster_controller.bite_timer, 0.8)
			monster_controller.attack_timer = maxf(monster_controller.attack_timer, 0.8)
			if monster_controller.roar_cooldown <= 0.0:
				_monster_roar(0.65, "jaw")
		"limp":
			audio_manager.play_at("flesh_hit", point, -5.0, 0.85, 1)
			monster_controller.leg_damage += gated
			monster_controller.leg_damage_idle = 0.0
			var threshold := MonsterCombatRules.stagger_threshold(
				monster_controller.staggers_done) \
				* float(monster_controller.consequences()["stagger_threshold_multiplier"])
			if monster_controller.leg_damage > threshold * 0.45:
				monster_controller.limp_timer = maxf(monster_controller.limp_timer, 4.0)
			if monster_controller.monster_state == "walk" \
					and monster_controller.leg_damage >= threshold:
				_start_kneel()
		"core_crack":
			if core_exposed:
				audio_manager.play_at("core_hit", point, -4.0, 1.0, 1)
				effect_manager._hitstop(0.055)
				effect_manager.add_shake(0.22)
			else:
				audio_manager.play_at("hit", point, -6.0, 0.7, 1)
				effect_manager.burst_kind("sparks", point)
		"arm_guard":
			audio_manager.play_at("flesh_hit", point, -6.0, 0.95, 1)
			monster_controller.attack_timer = maxf(monster_controller.attack_timer, 0.5)
		_:
			audio_manager.play_at("flesh_hit", point, -8.0, 1.0, 1)
	_check_phase_transition()
	if MonsterCombatRules.monster_defeated(monster_controller.monster_hp):
		_kill_monster()

func _apply_body_part_damage(wound: String, damage: float,
		core_exposed: bool) -> void:
	var part := wound
	if part == "knee":
		part = "leg_left"
	if not monster_controller.body_parts.has(part):
		return
	var counted := damage
	if part == "core" and not core_exposed:
		counted *= 0.25
	var entry: Dictionary = monster_controller.body_parts[part]
	var before_stage := int(entry["stage"])
	entry["damage"] = float(entry["damage"]) + counted
	entry["stage"] = MonsterCombatRules.part_stage(part, float(entry["damage"]))
	monster_controller.body_parts[part] = entry
	if int(entry["stage"]) > before_stage:
		var stage := int(entry["stage"])
		var label := part.replace("_", " ").capitalize()
		hud_controller.show_message("%s %s!" % [label,
			"broken" if stage >= 2 else "hurt"], 2.6)
		audio_manager.play_at("roar", monster_controller.monster_root.global_position + Vector3(0, 23, 0), -5.0, 0.9, 3)
		effect_manager.add_shake(0.45)
		game_state.add_score(400 * stage)
		if weapon_manager != null:
			weapon_manager.award_upgrade_point(label + " " + ("broken" if stage >= 2 else "hurt"))
			weapon_manager.spawn_ammo_pickup(
				player_state.player.global_position + Vector3(3.0, 0, 2.0), 0.8)
		if event_bus != null:
			event_bus.body_part_stage.emit(part, stage)
		monster_controller._update_core_visual()

func _check_adaptation(weapon_id: String) -> void:
	if monster_controller.adapt_timer > 0.0 \
			or monster_controller.adapt_cooldown > 0.0:
		return
	if game_state.act_index < 3:
		return
	var target := MonsterCombatRules.adaptation_target(
		monster_controller.damage_history)
	if target == "":
		return
	monster_controller.adapted_weapon = target
	monster_controller.adapt_timer = MonsterCombatRules.ADAPT_DURATION
	monster_controller.damage_history = {}
	var index := WeaponData.weapon_index_for_id(target)
	var name := String(WeaponData.weapon(index)["name"]) if index >= 0 else target
	hud_controller.show_message(
		"It is adapting to your %s. Switch weapons!" % name, 3.0)
	_monster_roar(0.8, "adapt")
	if event_bus != null:
		event_bus.monster_adapted.emit(target)

func _check_phase_transition() -> void:
	var new_phase := MonsterCombatRules.phase_for_hp(monster_controller.monster_hp)
	if new_phase <= monster_controller.phase:
		return
	monster_controller.phase = new_phase
	monster_controller.stagger_clip_timer = 0.0
	monster_controller.action_clip = "Enrage"
	monster_controller.action_timer = 1.65
	_monster_roar(1.0, "phase")
	effect_manager.add_shake(0.7)
	hud_controller.show_message(
		"The monster is enraged. It moves and smashes faster."
		if new_phase >= 3 else
		"The monster is wounded. It throws cars and climbs buildings now.", 3.4)
	game_state.add_score(1000)
	if weapon_manager != null:
		weapon_manager.spawn_ammo_pickup(
			player_state.player.global_position + Vector3(-3.0, 0, 2.0), 1.0)
	if event_bus != null:
		event_bus.monster_phase_changed.emit(new_phase)


## Blood spray, a persistent wound mark on the body, a ground pool and
## zone dressing: eye spray, jaw blood, core crack glow.

func _wound_fx(wound: String, point: Vector3, local: Vector3,
		damage: float) -> void:
	effect_manager.burst_kind("blood", point)
	if wound in ["head", "eye", "jaw"]:
		for i in 3:
			effect_manager._spawn_effect("blood", point + Vector3(game_state.rng.randf_range(-0.6, 0.6),
				game_state.rng.randf_range(-0.3, 0.6), game_state.rng.randf_range(-0.6, 0.6)),
				Color(0.5, 0.04, 0.05, 0.9), game_state.rng.randf_range(0.35, 0.7), 0.85)
	# Wound decal rides the monster root so it tracks the walk.
	if monster_controller.wound_decals.size() >= 26:
		var old: Node = monster_controller.wound_decals.pop_front()
		old.queue_free()
	var decal := MF.sphere(monster_controller.monster_root, clampf(0.35 + damage * 0.008, 0.4, 1.15),
		Vector3(local.x, local.y, local.z + 0.25),
		Color(0.42, 0.03, 0.04, 0.92), 0.0, Vector3(1.0, 1.0, 0.35))
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.set_meta("wound_part", wound)
	decal.set_meta("wound_offset", Vector3(0, 0, 0.25))
	monster_controller.wound_decals.append(decal)
	if wound == "core":
		var crack := MF.box(monster_controller.monster_root, Vector3(0.14, 2.6, 0.14),
			Vector3(local.x, local.y, local.z + 0.5),
			Color(1.0, 0.5, 0.15), 0.6, 1.8)
		crack.rotation.z = game_state.rng.randf_range(-0.7, 0.7)
		crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crack.set_meta("wound_part", "core")
		crack.set_meta("wound_offset", Vector3(0, 0, 0.5))
		monster_controller.wound_decals.append(crack)
	# Blood reaches the street and pools there.
	effect_manager._spawn_effect("blood_pool", Vector3(point.x + game_state.rng.randf_range(-1.5, 1.5),
		0.07, point.z + game_state.rng.randf_range(-1.5, 1.5)),
		Color(0.4, 0.03, 0.04, 0.8), clampf(damage * 0.03, 0.8, 3.2), 10.0)


## Layered roar: growl audio, visible sound rings rolling out from the
## head, dust at the feet, camera shake, NPC panic and car alarms.

func _monster_roar(intensity: float, reason: String) -> void:
	if monster_controller.monster_state == "dead" and reason != "death":
		return
	monster_controller.roar_cooldown = 3.5
	var profile: Dictionary = MonsterCombatRules.ROAR_PROFILE
	var head_position: Vector3 = monster_controller.monster_root.global_position + Vector3(0, 24.0, 0)
	audio_manager.play_at("roar", head_position, -2.0, game_state.rng.randf_range(0.92, 1.05), 3)
	audio_manager.play_at("stomp", monster_controller.monster_root.global_position, -7.0, 0.6, 2)
	var head: Vector3 = monster_controller.monster_root.global_position + Vector3(0, 24.0, 0) \
		+ MovementRules.monster_forward(monster_controller.monster_root.rotation.y) * 3.0
	for i in int(profile["rings"]):
		var ring = effect_manager._spawn_effect("sound_ring", head,
			Color(0.65, 0.88, 1.0, 0.65), 17.0 + float(i) * 8.0, 1.15)
		ring.rotation.y = monster_controller.monster_root.rotation.y
		ring.set_meta("delay", float(i) * 0.16)
	for i in int(profile["dust_bursts"]):
		var angle := TAU * float(i) / float(profile["dust_bursts"])
		effect_manager.burst_kind("dust", monster_controller.monster_root.global_position
			+ Vector3(sin(angle) * 5.0, 0.6, cos(angle) * 5.0))
	var dist = player_state.player.global_position.distance_to(monster_controller.monster_root.global_position)
	effect_manager.add_shake(clampf(float(profile["shake"]) * intensity
		- dist * 0.004, 0.08, 0.7))
	for npc in npc_controller.npcs:
		var npc_pos: Vector3 = (npc["root"] as Node3D).position
		if npc_pos.distance_to(monster_controller.monster_root.position) < float(profile["panic_radius"]):
			npc_ai._npc_start_panic(npc, monster_controller.monster_root.position)
	for car in traffic_manager.cars:
		var car_pos: Vector3 = (car["root"] as Node3D).position
		if car_pos.distance_to(monster_controller.monster_root.position) < float(profile["alarm_radius"]) \
				and not bool(car["wrecked"]):
			car["alarm_timer"] = game_state.rng.randf_range(2.5, 5.0)
			if game_state.rng.randf() < 0.4:
				audio_manager.play_at("car_alarm", car_pos + Vector3(0, 1, 0), -16.0, game_state.rng.randf_range(0.9, 1.12), 0)

func _start_kneel() -> void:
	monster_controller.monster_state = "kneel"
	monster_controller.kneel_elapsed = 0.0
	monster_controller.kneel_timer = MonsterCombatRules.core_window(
		monster_controller.staggers_done, monster_controller.part_stage("core"))
	monster_controller.staggers_done += 1
	monster_controller.leg_damage = 0.0
	monster_controller.limp_timer = 0.0
	monster_controller.pending_impacts = []
	_monster_roar(0.9, "kneel")
	audio_manager.play_at("stomp", monster_controller.monster_root.global_position, -2.0, 1.0, 2)
	effect_manager.add_shake(0.65)
	effect_manager._hitstop(0.09)
	hud_controller.show_message("It kneels! The core is exposed. Hit it hard!", 3.2)
	game_state.add_score(500)
	if weapon_manager != null:
		weapon_manager.award_upgrade_point("stagger")
		# Stagger drops are the ammo economy heartbeat.
		var at: Vector3 = player_state.player.global_position
		weapon_manager.spawn_ammo_pickup(at + Vector3(3.5, 0, 1.5), 1.0)
		weapon_manager.spawn_ammo_pickup(at + Vector3(-3.5, 0, -1.5), 0.7)
	if event_bus != null:
		event_bus.monster_staggered.emit(monster_controller.staggers_done)
	monster_controller._update_core_visual()

func _kill_monster() -> void:
	monster_controller.monster_state = "dead"
	monster_controller.death_timer = 0.0
	monster_controller.pending_impacts = []
	game_state.replay_unlocked = true
	_monster_roar(1.0, "death")
	audio_manager.play_at("explosion", monster_controller.monster_root.global_position + Vector3(0, 14, 0), -2.0, 1.0, 3)
	effect_manager.burst_kind("fire", monster_controller.monster_root.global_position + Vector3(0, 17, 0))
	effect_manager.burst_kind("blood", monster_controller.monster_root.global_position + Vector3(0, 20, 0))
	effect_manager._spawn_effect("shockwave", monster_controller.monster_root.global_position + Vector3(0, 8, 0),
		Color(1.0, 0.75, 0.35), 16.0, 0.9)
	effect_manager.add_shake(0.9)
	effect_manager._hitstop(0.14)
	game_state.add_score(5000)
	game_manager._end_game(true)
