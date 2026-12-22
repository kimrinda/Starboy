class_name DestructionManager
extends Node3D


var audio_manager: Node
var effect_manager: Node
var hud_controller: Node
var game_manager: Node
var npc_controller: Node
var npc_ai: Node
var player_combat: Node
var destruction_registry: Node
var game_state: Node
var monster_ai: Node

var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	event_bus = dependencies.get("events")
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	hud_controller = dependencies["hud"]
	game_manager = dependencies["manager"]
	npc_controller = dependencies["npc"]
	npc_ai = dependencies["npc_ai"]
	player_combat = dependencies["player_combat"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	monster_ai = dependencies.get("monster_ai")

var destruction_percent := 0.0
var _warned_thresholds: Dictionary = {}

func _prepare_destructibles() -> void:
	for entry in destruction_registry.destructibles:
		entry["damage"] = 0.0
		entry["visual_damage"] = 0.0
		entry["last_impact_point"] = Vector3.ZERO
		entry["fire_timer"] = game_state.rng.randf_range(0.0, 1.0)
		entry["fall_direction"] = 1.0 if game_state.rng.randf() < 0.5 else -1.0
		var node: Node3D = entry["node"]
		entry["base_position"] = node.position
		entry["base_rotation"] = node.rotation
		entry["base_scale"] = node.scale
		if not entry.has("weight"):
			entry["weight"] = DestructionCalculator.destruction_weight(String(entry["kind"]))

func _entry_position(entry: Dictionary) -> Vector3:
	var node: Node3D = entry["node"]
	if String(entry["kind"]) in ["car", "npc"]:
		return node.global_position
	return entry.get("position", node.global_position)

func _damage_entry(entry: Dictionary, fraction: float, from: Vector3,
		by_monster: bool) -> void:
	if game_state.game_over or fraction <= 0.0:
		return
	var before := float(entry["damage"])
	if before >= 1.0:
		return
	entry["damage"] = clampf(before + fraction, 0.0, 1.0)
	entry["last_impact_point"] = from
	var after := float(entry["damage"])
	var kind := String(entry["kind"])
	if kind == "npc":
		var npc: Dictionary = entry["npc"]
		if after >= 0.6 and String(npc["state"]) not in ["fallen", "escaped", "rescued"]:
			npc_controller._npc_casualty(npc)
		elif after > before and String(npc["state"]) not in ["fallen", "escaped", "rescued"]:
			npc_ai._npc_start_panic(npc, from)
	elif kind == "car":
		var car: Dictionary = entry["car"]
		if after > 0.55 and not bool(car["wrecked"]):
			car["wrecked"] = true
			car["current_speed"] = 0.0
			if by_monster and after > 0.8:
				var away := (car["root"] as Node3D).global_position - from
				away.y = 0.0
				if away.length() < 0.1:
					away = Vector3(game_state.rng.randf_range(-1, 1), 0, game_state.rng.randf_range(-1, 1))
				car["velocity"] = away.normalized() * game_state.rng.randf_range(7.0, 13.0) \
					+ Vector3(0, game_state.rng.randf_range(5.0, 9.0), 0)
				car["spin"] = game_state.rng.randf_range(-3.5, 3.5)
	elif kind == "building":
		if before < 0.12 and after >= 0.12:
			player_combat._glass_shatter_fx(_entry_position(entry)
				+ Vector3(-float(entry.get("side", 1.0)) * 1.0,
					game_state.rng.randf_range(4.0, 10.0), game_state.rng.randf_range(-4.0, 4.0)))
		if before < 0.5 and after >= 0.5:
			audio_manager.play_sound("crumble", -4.0)
			effect_manager.add_shake(0.4)
			hud_controller.show_message("A building is coming down!", 2.2)
		if before < 1.0 and after >= 1.0:
			audio_manager.play_sound("crumble", -1.0, 0.8)
			effect_manager.burst_kind("dust", _entry_position(entry) + Vector3(0, 6, 0))
			effect_manager.add_shake(0.7)
	_apply_entry_visual(entry)
	_refresh_destruction()

func _apply_entry_visual(entry: Dictionary) -> void:
	var node: Node3D = entry["node"]
	var damage := float(entry.get("visual_damage", entry["damage"]))
	var kind := String(entry["kind"])
	var cracks := node.get_node_or_null("Cracks") as Node3D
	var rubble := node.get_node_or_null("Rubble") as Node3D
	if cracks != null:
		cracks.visible = damage > 0.06
	if rubble != null:
		rubble.visible = damage > 0.32
	match kind:
		"building":
			var side := float(entry.get("side", 1.0))
			var height := float(entry.get("height", 24.0))
			var base_rot: Vector3 = entry.get("base_rotation", Vector3.ZERO)
			# Progressive collapse: fracture first, lean as floors fail,
			# sink and compress only late. Visual damage trails real
			# damage in _update_destruction_fx, so one contact hit does
			# not teleport the whole tower into a ruin in one frame.
			var lean_t := clampf((damage - 0.22) / 0.68, 0.0, 1.0)
			lean_t = lean_t * lean_t * (3.0 - 2.0 * lean_t)
			node.rotation = Vector3(base_rot.x, base_rot.y,
				base_rot.z + side * lean_t * 0.16)
			node.position.y = -maxf(damage - 0.62, 0.0) * height * 0.55
			node.scale = Vector3(1.0, 1.0 - maxf(damage - 0.72, 0.0) * 1.05, 1.0)
			_disable_collider(entry, damage > 0.86)
		"road":
			node.position.y = -damage * 0.14
		"tree":
			_disable_collider(entry, damage > 0.55)
			var tree_base: Vector3 = entry.get("base_rotation", Vector3.ZERO)
			node.rotation = Vector3(tree_base.x, tree_base.y,
				tree_base.z + float(entry.get("fall_direction", 1.0))
					* damage * 1.32)
			var canopy := node.get_node_or_null("Canopy") as Node3D
			if canopy != null:
				canopy.visible = damage < 0.92
			node.position.y = -damage * 0.15
		"car":
			_disable_collider(entry, damage > 0.97)
			var base_scale: Vector3 = entry.get("base_scale", Vector3.ONE)
			node.scale = Vector3(base_scale.x, base_scale.y * (1.0 - damage * 0.5),
				base_scale.z)
			if damage > 0.3 and (entry["car"] as Dictionary)["velocity"] == Vector3.ZERO:
				node.rotation.z = damage * 0.22 * float(entry.get("fall_direction", 1.0))
		"prop":
			_disable_collider(entry, damage > 0.75)
			node.scale = Vector3(1.0, 1.0 - damage * 0.72, 1.0)
			node.position.y = -damage * 0.35
		"npc":
			if damage >= 0.6:
				node.rotation.x = -PI * 0.5
				node.position.y = 0.25
			elif damage <= 0.001:
				node.rotation.x = 0.0

func _disable_collider(entry: Dictionary, disabled: bool) -> void:
	var collider: Node = entry.get("collider")
	if collider != null and is_instance_valid(collider) and collider.get_child_count() > 0:
		(collider.get_child(0) as CollisionShape3D).set_deferred("disabled", disabled)


func _refresh_destruction() -> void:
	destruction_percent = DestructionCalculator.destruction_percent(destruction_registry.destructibles)
	if event_bus != null:
		event_bus.destruction_changed.emit(destruction_percent)
	for threshold in [30.0, 45.0, 52.0]:
		if destruction_percent >= threshold and not _warned_thresholds.has(threshold):
			_warned_thresholds[threshold] = true
			hud_controller.show_message(
				"City destruction at %d percent of the %d percent limit." % [
					int(destruction_percent),
					int(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT)], 2.6)
			audio_manager.play_sound("alarm", -8.0)
	if game_state.state == "playing" and not game_state.game_over \
			and DestructionCalculator.destruction_defeat(destruction_percent):
		# Checkpoint Continue: a casual run that loses the city mid act
		# rewinds to the act boundary instead of ending. Two restores per
		# act, grade pays for each, then the defeat is real.
		if game_state.checkpoint_available() and monster_ai != null \
				and monster_ai.has_method("restore_checkpoint"):
			monster_ai.restore_checkpoint("destruction")
		else:
			game_manager._end_game(false)

func district_damage(district_name: String) -> float:
	# Live positions for cars and people, authored positions for the rest.
	var entries: Array = []
	for entry in destruction_registry.destructibles:
		var copy: Dictionary = entry.duplicate()
		copy["position"] = _entry_position(entry)
		entries.append(copy)
	return DestructionCalculator.district_damage_percent(entries, district_name) / 100.0

func district_buildings(district_name: String) -> Array:
	var bounds := GameStateRules.district_bounds(district_name)
	var buildings: Array = []
	for entry in destruction_registry.destructibles:
		if String(entry["kind"]) != "building":
			continue
		var pos := _entry_position(entry)
		if pos.z >= float(bounds["z_min"]) and pos.z < float(bounds["z_max"]):
			buildings.append(entry)
	return buildings

## Repair crews restore a district or the worst one. Returns the percent
## of city destruction removed so rewards and rescues can report it.
func repair_district(district_name: String, budget: float = 0.22) -> float:
	var target := district_name
	if target == "":
		var entries: Array = []
		for entry in destruction_registry.destructibles:
			var copy: Dictionary = entry.duplicate()
			copy["position"] = _entry_position(entry)
			entries.append(copy)
		target = DestructionCalculator.worst_district(entries)
	var before := destruction_percent
	var bounds := GameStateRules.district_bounds(target)
	for entry in destruction_registry.destructibles:
		var pos := _entry_position(entry)
		if pos.z < float(bounds["z_min"]) or pos.z >= float(bounds["z_max"]):
			continue
		var repair := DestructionCalculator.repair_fraction(
			String(entry["kind"]), budget)
		if repair <= 0.0 or float(entry["damage"]) <= 0.0:
			continue
		entry["damage"] = clampf(float(entry["damage"]) - repair, 0.0, 1.0)
		_apply_entry_visual(entry)
	_refresh_destruction()
	return maxf(before - destruction_percent, 0.0)

func capture_state() -> Dictionary:
	var damage_map: Dictionary = {}
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) > 0.001:
			damage_map[String(entry["id"])] = float(entry["damage"])
	return {"destruction_percent": destruction_percent,
		"destructibles": damage_map}

func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var damage_map: Dictionary = data.get("destructibles", {})
	for entry in destruction_registry.destructibles:
		entry["damage"] = clampf(
			float(damage_map.get(String(entry["id"]), 0.0)), 0.0, 1.0)
		entry["visual_damage"] = entry["damage"]
		_apply_entry_visual(entry)
	_warned_thresholds = {}
	_refresh_destruction()

func _update_destruction_fx(delta: float) -> void:
	for entry in destruction_registry.destructibles:
		var visual := float(entry.get("visual_damage", entry["damage"]))
		var target := float(entry["damage"])
		if absf(visual - target) > 0.001:
			var rate := 0.55 if String(entry["kind"]) == "building" else 1.6
			entry["visual_damage"] = move_toward(visual, target, rate * delta)
			_apply_entry_visual(entry)
		var damage := float(entry["damage"])
		if damage < 0.45 or String(entry["kind"]) == "npc":
			continue
		entry["fire_timer"] = float(entry["fire_timer"]) - delta
		if float(entry["fire_timer"]) > 0.0:
			continue
		entry["fire_timer"] = game_state.rng.randf_range(0.35, 0.9)
		var pos := _entry_position(entry)
		var height := 5.0
		if String(entry["kind"]) == "building":
			height = game_state.rng.randf_range(2.0, float(entry.get("height", 24.0)) * 0.5)
		elif String(entry["kind"]) == "tree":
			height = 3.4
		elif String(entry["kind"]) == "car":
			height = 1.1
		else:
			height = 0.5
		var fire_point := pos + Vector3(game_state.rng.randf_range(-2.0, 2.0), height,
			game_state.rng.randf_range(-3.0, 3.0))
		effect_manager._spawn_effect("puff", fire_point, Color(0.25, 0.24, 0.24, 0.8), 2.2, 1.3)
		if game_state.rng.randf() < 0.55:
			effect_manager.burst_kind("fire", fire_point)
