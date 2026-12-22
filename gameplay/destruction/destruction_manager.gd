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
var player_state: Node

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
	player_state = dependencies.get("player_state")

var destruction_percent := 0.0
var _warned_thresholds: Dictionary = {}

func _prepare_destructibles() -> void:
	for entry in destruction_registry.destructibles:
		entry["damage"] = 0.0
		entry["visual_damage"] = 0.0
		entry["last_impact_point"] = Vector3.ZERO
		entry["fire_timer"] = game_state.rng.randf_range(0.0, 1.0)
		entry["dust_timer"] = game_state.rng.randf_range(0.0, 0.4)
		entry["creak_timer"] = game_state.rng.randf_range(1.0, 4.0)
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
		for threshold in [0.35, 0.55, 0.78, 1.0]:
			if before < threshold and after >= threshold:
				_spawn_collapse_plume(entry, threshold)
		if before < 0.5 and after >= 0.5:
			audio_manager.play_at("crumble", _entry_position(entry)
				+ Vector3(0.0, 5.0, 0.0), -4.0, 1.0, 3)
			_add_distance_shake(_entry_position(entry), 0.42)
			hud_controller.show_message("A building is coming down!", 2.2)
		if before < 1.0 and after >= 1.0:
			audio_manager.play_at("crumble", _entry_position(entry)
				+ Vector3(0.0, 4.0, 0.0), -1.0, 0.8, 3)
			_add_distance_shake(_entry_position(entry), 0.72)
	_apply_entry_visual(entry)
	_refresh_destruction()

static func _smooth01(value: float) -> float:
	var t := clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Pure destruction visual curve. Buildings lean, pancake through the
## ruined shell and settle into rubble. Scale Y stays at one: no squash
## and no visible sink seam. Props topple and crumple by rotation and
## footprint, cars tilt on crushed suspension instead of flattening.
static func visual_curve(kind: String, damage: float,
		height: float = 24.0, side: float = 1.0,
		fall_direction: float = 1.0) -> Dictionary:
	var d := clampf(damage, 0.0, 1.0)
	match kind:
		"building":
			var lean_t := _smooth01((d - 0.20) / 0.72)
			var shell_t := _smooth01((d - 0.46) / 0.42)
			var settle_t := _smooth01((d - 0.72) / 0.28)
			return {
				"lean": side * lean_t * 0.19,
				"pitch": fall_direction * shell_t * 0.035,
				"sink": settle_t * minf(height * 0.10, 2.4),
				"scale_y": 1.0,
				"shell_t": shell_t,
				"crack_t": _smooth01((d - 0.04) / 0.22),
				"rubble_t": _smooth01((d - 0.24) / 0.42),
			}
		"prop":
			var topple_t := _smooth01((d - 0.28) / 0.62)
			return {
				"lean": fall_direction * topple_t * 1.08,
				"pitch": topple_t * 0.18,
				"sink": d * 0.06,
				"scale_y": 1.0,
				"shell_t": topple_t,
				"crack_t": _smooth01(d / 0.3),
				"rubble_t": _smooth01((d - 0.3) / 0.5),
			}
		"car":
			var crush_t := _smooth01((d - 0.22) / 0.68)
			return {
				"lean": fall_direction * crush_t * 0.20,
				"pitch": crush_t * 0.07,
				"sink": crush_t * 0.16,
				"scale_y": 1.0 - crush_t * 0.10,
				"shell_t": crush_t,
				"crack_t": _smooth01(d / 0.35),
				"rubble_t": _smooth01((d - 0.35) / 0.5),
			}
		"road":
			return {"lean": 0.0, "pitch": 0.0, "sink": d * 0.035,
				"scale_y": 1.0, "shell_t": d,
				"crack_t": _smooth01(d / 0.25),
				"rubble_t": _smooth01((d - 0.3) / 0.55)}
		_:
			return {"lean": 0.0, "pitch": 0.0, "sink": 0.0,
				"scale_y": 1.0, "shell_t": d,
				"crack_t": d, "rubble_t": d}


func _add_distance_shake(point: Vector3, amount: float) -> void:
	var distance := 42.0
	if player_state != null and player_state.player != null:
		distance = player_state.player.global_position.distance_to(point)
	var attenuation := clampf(1.15 - distance / 95.0, 0.08, 1.0)
	effect_manager.add_shake(amount * attenuation)


func _spawn_collapse_plume(entry: Dictionary, threshold: float) -> void:
	var pos := _entry_position(entry)
	var side := float(entry.get("side", 1.0))
	var base := Vector3(pos.x - side * 1.2, 0.75, pos.z)
	var strength := lerpf(0.75, 1.55, threshold)
	for i in 5:
		var point := base + Vector3(
			game_state.rng.randf_range(-1.4, 1.4),
			game_state.rng.randf_range(0.0, 2.4),
			game_state.rng.randf_range(-6.5, 6.5))
		effect_manager.burst_kind("dust", point, Vector3.UP, strength)
		effect_manager._spawn_effect("puff", point + Vector3(0.0, 1.0, 0.0),
			Color(0.62, 0.58, 0.52, 0.62), 3.4 * strength, 1.65)
	effect_manager.burst_kind("debris", base + Vector3(0.0, 2.0, 0.0),
		Vector3(-side, 0.75, 0.0), strength)
	for i in 7:
		effect_manager._spawn_effect("debris",
			base + Vector3(game_state.rng.randf_range(-1.0, 1.0),
				game_state.rng.randf_range(1.0, 5.0),
				game_state.rng.randf_range(-5.5, 5.5)),
			Color(0.48, 0.47, 0.46), game_state.rng.randf_range(0.8, 1.7),
			1.45, Vector3.UP,
			Vector3(-side * game_state.rng.randf_range(2.0, 5.5),
				game_state.rng.randf_range(2.0, 6.0),
				game_state.rng.randf_range(-2.5, 2.5)))
	if threshold >= 0.78:
		effect_manager._spawn_effect("shockwave", base,
			Color(0.78, 0.72, 0.64, 0.55), 13.0, 0.85)


func _apply_entry_visual(entry: Dictionary) -> void:
	var node: Node3D = entry["node"]
	var damage := float(entry.get("visual_damage", entry["damage"]))
	var kind := String(entry["kind"])
	var base_position: Vector3 = entry.get("base_position", node.position)
	var base_rotation: Vector3 = entry.get("base_rotation", Vector3.ZERO)
	var base_scale: Vector3 = entry.get("base_scale", Vector3.ONE)
	var height := float(entry.get("height", 24.0))
	var side := float(entry.get("side", 1.0))
	var fall_direction := float(entry.get("fall_direction", 1.0))
	var curve := visual_curve(kind, damage, height, side, fall_direction)
	var cracks := node.get_node_or_null("Cracks") as Node3D
	var rubble := node.get_node_or_null("Rubble") as Node3D
	var shell := node.get_node_or_null("RuinedShell") as Node3D
	if cracks != null:
		var crack_t := float(curve["crack_t"])
		cracks.visible = crack_t > 0.015
		var crack_scale := lerpf(0.55, 1.0, crack_t)
		cracks.scale = Vector3.ONE * crack_scale
	if rubble != null:
		var rubble_t := float(curve["rubble_t"])
		rubble.visible = rubble_t > 0.015
		var rubble_scale := lerpf(0.45, 1.0, rubble_t)
		rubble.scale = Vector3(rubble_scale, lerpf(0.35, 1.0, rubble_t),
			rubble_scale)
	if shell != null:
		var shell_t := float(curve["shell_t"])
		shell.visible = shell_t > 0.015
		var shell_scale := lerpf(0.72, 1.0, shell_t)
		shell.scale = Vector3(shell_scale, lerpf(0.55, 1.0, shell_t),
			shell_scale)
	match kind:
		"building":
			# Lean plus ruined shell pancake. The holder settles only a
			# short distance into its own rubble skirt, scale stays one,
			# and base dust plumes mask the contact seam.
			node.rotation = Vector3(
				base_rotation.x + float(curve["pitch"]),
				base_rotation.y,
				base_rotation.z + float(curve["lean"]))
			node.position = Vector3(base_position.x,
				base_position.y - float(curve["sink"]), base_position.z)
			node.scale = base_scale
			_disable_collider(entry, damage > 0.88)
		"road":
			node.position = Vector3(base_position.x,
				base_position.y - float(curve["sink"]), base_position.z)
			node.scale = base_scale
		"tree":
			_disable_collider(entry, damage > 0.55)
			node.rotation = Vector3(base_rotation.x, base_rotation.y,
				base_rotation.z + fall_direction * damage * 1.32)
			var canopy := node.get_node_or_null("Canopy") as Node3D
			if canopy != null:
				canopy.visible = damage < 0.92
			node.position = Vector3(base_position.x,
				base_position.y - damage * 0.08, base_position.z)
			node.scale = base_scale
		"car":
			_disable_collider(entry, damage > 0.97)
			var car: Dictionary = entry.get("car", {})
			var moving := not car.is_empty() \
				and (car.get("velocity", Vector3.ZERO) as Vector3) != Vector3.ZERO
			if not moving:
				node.rotation = Vector3(
					base_rotation.x + float(curve["pitch"]),
					base_rotation.y,
					base_rotation.z + float(curve["lean"]))
				node.position.y = base_position.y - float(curve["sink"])
			# Crushed suspension only. The body shell keeps its height.
			node.scale = Vector3(base_scale.x,
				base_scale.y * float(curve["scale_y"]), base_scale.z)
		"prop":
			_disable_collider(entry, damage > 0.75)
			node.rotation = Vector3(
				base_rotation.x + float(curve["pitch"]),
				base_rotation.y,
				base_rotation.z + float(curve["lean"]))
			node.position = Vector3(base_position.x,
				base_position.y - float(curve["sink"]), base_position.z)
			node.scale = base_scale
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
		entry["visual_damage"] = entry["damage"]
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
			var rate := 0.42 if String(entry["kind"]) == "building" else 1.6
			entry["visual_damage"] = move_toward(visual, target, rate * delta)
			_apply_entry_visual(entry)
		var damage := float(entry["damage"])
		var kind := String(entry["kind"])
		if kind == "building" and damage >= 0.42 and damage < 1.0:
			entry["dust_timer"] = float(entry.get("dust_timer", 0.0)) - delta
			if float(entry["dust_timer"]) <= 0.0:
				entry["dust_timer"] = game_state.rng.randf_range(0.45, 0.9)
				var pos := _entry_position(entry)
				var side := float(entry.get("side", 1.0))
				var base := Vector3(pos.x - side * 1.1, 0.7,
					pos.z + game_state.rng.randf_range(-6.0, 6.0))
				effect_manager.burst_kind("dust", base, Vector3.UP,
					lerpf(0.65, 1.25, damage))
				effect_manager._spawn_effect("puff",
					base + Vector3(0.0, 1.2, 0.0),
					Color(0.62, 0.58, 0.52, 0.55), 3.0, 1.5)
			entry["creak_timer"] = float(entry.get("creak_timer", 2.0)) - delta
			if float(entry["creak_timer"]) <= 0.0:
				entry["creak_timer"] = game_state.rng.randf_range(2.2, 5.0)
				audio_manager.play_building_creak(
					_entry_position(entry) + Vector3(0.0, 7.0, 0.0), damage)
		if damage < 0.45 or kind == "npc":
			continue
		entry["fire_timer"] = float(entry["fire_timer"]) - delta
		if float(entry["fire_timer"]) > 0.0:
			continue
		entry["fire_timer"] = game_state.rng.randf_range(0.55, 1.25)
		var pos := _entry_position(entry)
		var height := 5.0
		if kind == "building":
			height = game_state.rng.randf_range(2.0,
				float(entry.get("height", 24.0)) * 0.42)
		elif kind == "tree":
			height = 3.4
		elif kind == "car":
			height = 1.1
		else:
			height = 0.5
		var fire_point := pos + Vector3(game_state.rng.randf_range(-2.0, 2.0),
			height, game_state.rng.randf_range(-3.0, 3.0))
		effect_manager._spawn_effect("puff", fire_point,
			Color(0.25, 0.24, 0.24, 0.72), 2.2, 1.35)
		if game_state.rng.randf() < 0.48:
			effect_manager.burst_kind("fire", fire_point)
