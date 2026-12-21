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


func _monster_zones() -> Array:
	# Zones follow the monster +Z root convention. Small front zones (eye,
	# jaw) sit ahead of the body sphere so surface distance picks them.
	var zones: Array = []
	var knee_left: Node3D = monster_controller.monster["knee_left"]
	var knee_right: Node3D = monster_controller.monster["knee_right"]
	var core: Node3D = monster_controller.monster["core"]
	var facing := MovementRules.monster_forward(monster_controller.monster_root.rotation.y)
	var side := Vector3(cos(monster_controller.monster_root.rotation.y), 0.0,
		-sin(monster_controller.monster_root.rotation.y))
	var base = monster_controller.monster_root.global_position
	zones.append({"zone": "knee", "center": knee_left.global_position, "radius": 1.9})
	zones.append({"zone": "knee", "center": knee_right.global_position, "radius": 1.9})
	zones.append({"zone": "core", "center": core.global_position, "radius": 2.3})
	zones.append({"zone": "head",
		"center": base + Vector3(0, 24.6, 0) + facing * 1.2, "radius": 3.0})
	zones.append({"zone": "head",
		"center": base + Vector3(0, 25.7, 0) + facing * 2.6 + side * 1.05,
		"radius": 0.95})
	zones.append({"zone": "head",
		"center": base + Vector3(0, 23.2, 0) + facing * 2.7, "radius": 1.5})
	zones.append({"zone": "body",
		"center": base + Vector3(0, 15.5, 0) + side * 5.6, "radius": 2.6})
	zones.append({"zone": "body",
		"center": base + Vector3(0, 15.5, 0) - side * 5.6, "radius": 2.6})
	zones.append({"zone": "body",
		"center": base + Vector3(0, 16.5, 0), "radius": 5.6})
	zones.append({"zone": "armor",
		"center": base + Vector3(0, 21.5, 0) - facing, "radius": 4.6})
	return zones

func _raycast_monster(origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var best_t := max_range
	var best_zone := ""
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
			if miss <= radius:
				# Surface distance, so small front zones beat the body.
				var surface_t := t - sqrt(maxf(radius * radius - miss * miss, 0.0))
				if surface_t < best_t:
					best_t = surface_t
					best_zone = String(zone["zone"])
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
	return {"hit": best_zone != "", "zone": best_zone, "point": best_point,
		"distance": best_t, "blocked": blocked}

func _damage_monster(base_damage: float, zone: String, point: Vector3) -> void:
	if monster_controller.monster_state == "dead" or game_state.game_over:
		return
	var core_exposed = monster_controller.monster_state == "kneel"
	var damage := MonsterCombatRules.apply_damage(base_damage, zone, core_exposed)
	monster_controller.monster_hp = maxf(monster_controller.monster_hp - damage, 0.0)
	if event_bus != null:
		event_bus.monster_damaged.emit(zone, damage)
	# Local hit coordinates refine the wound: eye, jaw, arm or leg.
	var yaw = monster_controller.monster_root.rotation.y
	var rel = point - monster_controller.monster_root.global_position
	var local_x = rel.dot(Vector3(cos(yaw), 0.0, -sin(yaw)))
	var local_z = rel.dot(MovementRules.monster_forward(yaw))
	var wound := MonsterCombatRules.classify_wound(zone, local_x, point.y)
	monster_controller.wound_counts[wound] = int(monster_controller.wound_counts.get(wound, 0)) + 1
	effect_manager._show_damage_number(point, damage, zone)
	_wound_fx(wound, point, Vector3(local_x, point.y, local_z), damage)
	if monster_controller.monster_hurt_timer <= 0.0:
		monster_controller.monster_hurt_timer = 0.55
	match MonsterCombatRules.wound_reaction(wound):
		"blind_flinch", "flinch":
			monster_controller.head_flinch_timer = 0.7
			audio_manager.play_sound("flesh_hit", -5.0, 1.2)
		"bite_roar":
			monster_controller.bite_timer = 0.8
			monster_controller.attack_timer = maxf(monster_controller.attack_timer, 0.8)
			if monster_controller.roar_cooldown <= 0.0:
				_monster_roar(0.65, "jaw")
		"limp":
			audio_manager.play_sound("flesh_hit", -5.0, 0.85)
			monster_controller.leg_damage += damage
			if monster_controller.leg_damage > MonsterCombatRules.stagger_threshold(monster_controller.staggers_done) * 0.45:
				monster_controller.limp_timer = maxf(monster_controller.limp_timer, 4.0)
			if monster_controller.monster_state == "walk" and MonsterCombatRules.should_stagger(monster_controller.leg_damage, monster_controller.staggers_done):
				_start_kneel()
		"core_crack":
			if core_exposed:
				audio_manager.play_sound("core_hit", -4.0)
				effect_manager._hitstop(0.055)
				effect_manager.add_shake(0.22)
			else:
				audio_manager.play_sound("hit", -6.0, 0.7)
				effect_manager.burst_kind("sparks", point)
		"arm_guard":
			audio_manager.play_sound("flesh_hit", -6.0, 0.95)
			monster_controller.attack_timer = maxf(monster_controller.attack_timer, 0.5)
		_:
			audio_manager.play_sound("flesh_hit", -8.0)
	if MonsterCombatRules.monster_defeated(monster_controller.monster_hp):
		_kill_monster()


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
	monster_controller.wound_decals.append(decal)
	if wound == "core":
		var crack := MF.box(monster_controller.monster_root, Vector3(0.14, 2.6, 0.14),
			Vector3(local.x, local.y, local.z + 0.5),
			Color(1.0, 0.5, 0.15), 0.6, 1.8)
		crack.rotation.z = game_state.rng.randf_range(-0.7, 0.7)
		crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	audio_manager.play_sound("roar", -2.0, game_state.rng.randf_range(0.92, 1.05))
	audio_manager.play_sound("stomp", -7.0, 0.6)
	var head = monster_controller.monster_root.global_position + Vector3(0, 24.0, 0) \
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
				audio_manager.play_sound("car_alarm", -16.0, game_state.rng.randf_range(0.9, 1.12))

func _start_kneel() -> void:
	monster_controller.monster_state = "kneel"
	monster_controller.kneel_timer = MonsterCombatRules.KNEEL_TIME
	monster_controller.staggers_done += 1
	monster_controller.leg_damage = 0.0
	monster_controller.limp_timer = 0.0
	_monster_roar(0.9, "kneel")
	audio_manager.play_sound("stomp", -2.0)
	effect_manager.add_shake(0.65)
	effect_manager._hitstop(0.09)
	hud_controller.show_message("It kneels! The core is exposed. Hit it hard!", 3.2)
	monster_controller._update_core_visual()

func _kill_monster() -> void:
	monster_controller.monster_state = "dead"
	monster_controller.death_timer = 0.0
	_monster_roar(1.0, "death")
	audio_manager.play_sound("explosion", -2.0)
	effect_manager.burst_kind("fire", monster_controller.monster_root.global_position + Vector3(0, 17, 0))
	effect_manager.burst_kind("blood", monster_controller.monster_root.global_position + Vector3(0, 20, 0))
	effect_manager._spawn_effect("shockwave", monster_controller.monster_root.global_position + Vector3(0, 8, 0),
		Color(1.0, 0.75, 0.35), 16.0, 0.9)
	effect_manager.add_shake(0.9)
	effect_manager._hitstop(0.14)
	game_manager._end_game(true)
