class_name DestructionManager
extends Node3D
## Destruction state, visual curves and stage choreography. Pooled
## local visuals live here where the effect manager API has no
## persistent option: rubble slabs, foot craters, hydrant geysers
## and toppling props, all ring buffered with hard caps so a long
## run cannot grow node count without bound.

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

const RUBBLE_POOL_CAP := 36
const CRATER_POOL_CAP := 40
const GEYSER_POOL_CAP := 4
const EXPLOSION_PENDING_CAP := 8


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
var _rubble_pool: Array = []
var _rubble_cursor := 0
var _crater_pool: Array = []
var _crater_cursor := 0
var _geyser_pool: Array = []
var _geysers: Array = []
var _toppling: Array = []
var _pending_explosions: Array = []
var _charred_material: StandardMaterial3D
var _scorch_overlay_material: StandardMaterial3D
var _fx_active: Dictionary = {}


func _mark_fx_active(entry: Dictionary) -> void:
	_fx_active[String(entry.get("id", ""))] = entry


func _fx_entry_active(entry: Dictionary) -> bool:
	var damage := float(entry["damage"])
	var kind := String(entry["kind"])
	if absf(float(entry.get("visual_damage", damage)) - damage) > 0.001:
		return true
	if kind == "car":
		return damage >= 0.25 and damage < 1.0
	if kind == "building":
		return damage >= 0.42 and damage < 1.0
	return damage >= 0.45 and kind not in ["npc", "car", "building"]

func _prepare_destructibles() -> void:
	for entry in destruction_registry.destructibles:
		entry["damage"] = 0.0
		entry["visual_damage"] = 0.0
		entry["last_impact_point"] = Vector3.ZERO
		entry["fire_timer"] = game_state.rng.randf_range(0.0, 1.0)
		entry["dust_timer"] = game_state.rng.randf_range(0.0, 0.4)
		entry["creak_timer"] = game_state.rng.randf_range(1.0, 4.0)
		entry["fall_direction"] = 1.0 if game_state.rng.randf() < 0.5 else -1.0
		entry["stage_flags"] = {}
		entry["steam_timer"] = game_state.rng.randf_range(0.0, 0.5)
		entry["doused_until"] = -1.0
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
	_mark_fx_active(entry)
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
	_stage_choreography(entry, before, after, from)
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
				"lift": 0.0,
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
				"sink": 0.0,
				"lift": _smooth01((d - 0.28) / 0.62) * 0.22,
				"scale_y": 1.0,
				"shell_t": topple_t,
				"crack_t": _smooth01(d / 0.3),
				"rubble_t": _smooth01((d - 0.3) / 0.5),
			}
		"car":
			var crush_t := _smooth01((d - 0.22) / 0.68)
			var lean := fall_direction * crush_t * 0.20
			var pitch := crush_t * 0.07
			return {
				"lean": lean,
				"pitch": pitch,
				# Sink is zero at every damage state. Roll and pitch
				# lift the root by the lowest corner drop instead,
				# so tires and chassis never go under the asphalt.
				"sink": 0.0,
				"lift": VehicleController.wreck_lift(lean, pitch),
				"scale_y": 1.0 - crush_t * 0.10,
				"shell_t": crush_t,
				"crack_t": _smooth01(d / 0.35),
				"rubble_t": _smooth01((d - 0.35) / 0.5),
			}
		"road":
			return {"lean": 0.0, "pitch": 0.0, "sink": d * 0.035,
				"lift": 0.0,
				"scale_y": 1.0, "shell_t": d,
				"crack_t": _smooth01(d / 0.25),
				"rubble_t": _smooth01((d - 0.3) / 0.55)}
		_:
			return {"lean": 0.0, "pitch": 0.0, "sink": 0.0,
				"lift": 0.0,
				"scale_y": 1.0, "shell_t": d,
				"crack_t": d, "rubble_t": d}


## Pure stage numbers for acceptance tests. Building stages are
## surface fracture, structural breach and collapse. Vehicle stages
## are steam and glass, smoke and fire, and explosion.
static func building_stage(damage: float) -> int:
	if damage >= 0.80:
		return 3
	if damage >= 0.45:
		return 2
	if damage >= 0.15:
		return 1
	return 0


static func vehicle_stage(damage: float) -> int:
	if damage >= 1.0:
		return 3
	if damage >= 0.55:
		return 2
	if damage >= 0.25:
		return 1
	return 0


static func stage_for(kind: String, damage: float) -> int:
	if kind == "building":
		return building_stage(damage)
	if kind == "car":
		return vehicle_stage(damage)
	return 0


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
	var breach := node.get_node_or_null("InteriorBreach") as Node3D
	if breach != null:
		# Structural breach stage: charred interior and fire windows
		# show through the facade from 0.45 damage onward.
		breach.visible = damage >= 0.45
		var breach_t := clampf((damage - 0.45) / 0.35, 0.0, 1.0)
		breach.scale = Vector3.ONE * lerpf(0.7, 1.0, breach_t)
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
			# Rubble stays solid. The collider shrinks to a low
			# mound instead of vanishing, so the hero climbs the
			# pile edge rather than walking through the ruin.
			_disable_collider(entry, false)
			_set_collider_height_scale(entry,
				0.22 if damage > 0.88 else 1.0)
		"road":
			node.position = Vector3(base_position.x,
				base_position.y - float(curve["sink"]), base_position.z)
			node.scale = base_scale
		"tree":
			# Snapped trunk: the holder falls, the city parented
			# stub and soil mound stay standing, and the canopy
			# rests on the ground flattened instead of sinking
			# halfway through the road. The collider shrinks to
			# the fallen trunk instead of disappearing.
			var snapped := damage >= 0.55
			_disable_collider(entry, false)
			_set_collider_height_scale(entry, 0.18 if snapped else 1.0)
			var fall_t := clampf((damage - 0.35) / 0.55, 0.0, 1.0)
			node.rotation = Vector3(base_rotation.x, base_rotation.y,
				base_rotation.z + fall_direction * fall_t * 1.28)
			var canopy := node.get_node_or_null("Canopy") as Node3D
			if canopy != null:
				canopy.visible = true
				canopy.scale = Vector3(1.0,
					lerpf(1.0, 0.72, fall_t), 1.0)
			var stub: Node3D = entry.get("stub_node", null)
			if stub != null and is_instance_valid(stub):
				stub.visible = snapped
			node.position = Vector3(base_position.x,
				base_position.y + fall_t * 0.55, base_position.z)
			node.scale = base_scale
		"car":
			var car: Dictionary = entry.get("car", {})
			var flying := not car.is_empty() \
				and (car.get("velocity", Vector3.ZERO) as Vector3) != Vector3.ZERO
			# Solid at every damage state. Only a car actively in
			# thrown flight stops blocking the hero, and traffic
			# re-enables it the moment the wreck rests.
			_disable_collider(entry, flying)
			if not flying:
				# Preserve live yaw: a car damaged while driving
				# must not snap back to its spawn heading. Lean
				# and pitch lift the root so the lowest corner
				# rests on the asphalt, sink stays zero.
				node.rotation = Vector3(float(curve["pitch"]),
					node.rotation.y, float(curve["lean"]))
				node.position.y = maxf(base_position.y, 0.05) \
					+ float(curve["lift"])
			# Crushed suspension only. The body shell keeps its height.
			node.scale = Vector3(base_scale.x,
				base_scale.y * float(curve["scale_y"]), base_scale.z)
			_apply_vehicle_scorch(entry, damage)
		"prop":
			_disable_collider(entry, false)
			_set_collider_height_scale(entry,
				0.3 if damage > 0.75 else 1.0)
			node.rotation = Vector3(
				base_rotation.x + float(curve["pitch"]),
				base_rotation.y,
				base_rotation.z + float(curve["lean"]))
			node.position = Vector3(base_position.x,
				base_position.y + float(curve["lift"]), base_position.z)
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


## Shrinks a collider shape vertically around its base, for rubble
## mounds and fallen trunks that should stay solid but low.
func _set_collider_height_scale(entry: Dictionary,
		height_scale: float) -> void:
	var collider: Node = entry.get("collider")
	if collider == null or not is_instance_valid(collider) \
			or collider.get_child_count() == 0:
		return
	var shape := collider.get_child(0) as CollisionShape3D
	if shape == null:
		return
	if not shape.has_meta("base_y"):
		shape.set_meta("base_y", shape.position.y)
	var base_y := float(shape.get_meta("base_y"))
	shape.scale = Vector3(1.0, height_scale, 1.0)
	shape.position.y = base_y * height_scale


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
		_reset_stage_flags(entry)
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
		_reset_stage_flags(entry)
		_apply_entry_visual(entry)
		if float(entry["damage"]) > 0.0:
			_mark_fx_active(entry)
	_warned_thresholds = {}
	_refresh_destruction()

func _update_destruction_fx(delta: float) -> void:
	_update_toppling(delta)
	_update_geysers(delta)
	for i in range(_pending_explosions.size() - 1, -1, -1):
		var pending: Dictionary = _pending_explosions[i]
		pending["timer"] = float(pending["timer"]) - delta
		if float(pending["timer"]) <= 0.0:
			_pending_explosions.remove_at(i)
			_explode_vehicle(pending["entry"])
	# Active set only. The old loop walked all 128 destructibles
	# every physics tick to discover almost all of them were idle.
	for entry_id in _fx_active.keys():
		var entry: Dictionary = _fx_active[entry_id]
		if not _fx_entry_active(entry):
			_fx_active.erase(entry_id)
			continue
		var visual := float(entry.get("visual_damage", entry["damage"]))
		var target := float(entry["damage"])
		if absf(visual - target) > 0.001:
			var rate := 0.42 if String(entry["kind"]) == "building" else 1.6
			entry["visual_damage"] = move_toward(visual, target, rate * delta)
			_apply_entry_visual(entry)
		var damage := float(entry["damage"])
		var kind := String(entry["kind"])
		var doused: bool = game_state.elapsed \
			< float(entry.get("doused_until", -1.0))
		if kind == "car" and damage >= 0.25 and damage < 1.0 \
				and not doused:
			# Stage 1 white steam, stage 2 black smoke and hood
			# fire, on a per car timer so the street does not pulse
			# in sync.
			entry["steam_timer"] = float(entry.get("steam_timer", 0.4)) - delta
			if float(entry["steam_timer"]) <= 0.0:
				entry["steam_timer"] = game_state.rng.randf_range(0.35, 0.8)
				var car_pos := _entry_position(entry)
				if damage < 0.55:
					effect_manager._spawn_effect("smoke",
						car_pos + Vector3(
							game_state.rng.randf_range(-0.4, 0.4), 1.05,
							game_state.rng.randf_range(0.8, 1.6)),
						Color(0.92, 0.94, 0.96, 0.5), 1.6, 1.6)
				else:
					effect_manager._spawn_effect("smoke",
						car_pos + Vector3(0.0, 1.25, 1.1),
						Color(0.15, 0.14, 0.14, 0.8), 2.4, 1.9)
					if game_state.rng.randf() < 0.65:
						effect_manager.burst_kind("fire",
							car_pos + Vector3(0.0, 1.0, 1.1),
							Vector3.UP, 0.85)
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
				if damage >= 0.45 and not doused:
					# Interior fire flicker and black smoke plume
					# from the breach while it burns.
					var breach_point := Vector3(pos.x - side * 0.9,
						clampf(float(entry.get("height", 24.0)) * 0.34,
							3.2, 9.0)
							+ game_state.rng.randf_range(-1.2, 1.2),
						pos.z + game_state.rng.randf_range(-3.0, 3.0))
					if game_state.rng.randf() < 0.7:
						effect_manager.burst_kind("fire", breach_point,
							Vector3(-side, 0.6, 0.0), 0.95)
					effect_manager._spawn_effect("smoke",
						breach_point + Vector3(0.0, 2.0, 0.0),
						Color(0.16, 0.15, 0.15, 0.72), 3.6, 2.2)
			entry["creak_timer"] = float(entry.get("creak_timer", 2.0)) - delta
			if float(entry["creak_timer"]) <= 0.0:
				entry["creak_timer"] = game_state.rng.randf_range(2.2, 5.0)
				audio_manager.play_building_creak(
					_entry_position(entry) + Vector3(0.0, 7.0, 0.0), damage)
		if damage < 0.45 or kind in ["npc", "car", "building"] or doused:
			continue
		entry["fire_timer"] = float(entry.get("fire_timer", 0.5)) - delta
		if float(entry["fire_timer"]) > 0.0:
			continue
		entry["fire_timer"] = game_state.rng.randf_range(0.55, 1.25)
		var pos := _entry_position(entry)
		var height := 3.4 if kind == "tree" else 0.5
		var fire_point := pos + Vector3(game_state.rng.randf_range(-2.0, 2.0),
			height, game_state.rng.randf_range(-3.0, 3.0))
		effect_manager._spawn_effect("puff", fire_point,
			Color(0.25, 0.24, 0.24, 0.72), 2.2, 1.35)
		if game_state.rng.randf() < 0.48:
			effect_manager.burst_kind("fire", fire_point)


# --- Stage choreography -------------------------------------------------------
# Threshold crossings spawn the visible story of the damage: glass
# rain and fracture at stage 1, interior fire and falling slabs at
# stage 2, dust wall and persistent rubble at stage 3 for buildings;
# steam, smoke and fire, then a warned explosion for vehicles. One
# shot bursts go through the effect manager pools. Anything that must
# persist uses the capped local pools below.

func _reset_stage_flags(entry: Dictionary) -> void:
	var damage := float(entry.get("damage", 0.0))
	var flags: Dictionary = entry.get("stage_flags", {})
	for key in flags.keys():
		if damage < float(key):
			flags.erase(key)
	entry["stage_flags"] = flags


func _stage_crossed(entry: Dictionary, threshold: float,
		before: float, after: float) -> bool:
	if before >= threshold or after < threshold:
		return false
	var flags: Dictionary = entry.get("stage_flags", {})
	if flags.has(str(threshold)):
		return false
	flags[str(threshold)] = true
	entry["stage_flags"] = flags
	return true


func _impact_point(entry: Dictionary, from: Vector3) -> Vector3:
	if from != Vector3.ZERO:
		return from
	return _entry_position(entry) + Vector3(0.0, 3.0, 0.0)


func _stage_choreography(entry: Dictionary, before: float,
		after: float, from: Vector3) -> void:
	var kind := String(entry["kind"])
	var point := _impact_point(entry, from)
	match kind:
		"building":
			var pos := _entry_position(entry)
			var side := float(entry.get("side", 1.0))
			if _stage_crossed(entry, 0.15, before, after):
				# Surface fracture at the exact impact point: glass
				# shards rain down, concrete dust puffs out.
				if player_combat != null:
					player_combat._glass_shatter_fx(point)
				for i in 6:
					effect_manager._spawn_effect("shard",
						point + Vector3(game_state.rng.randf_range(-1.6, 1.6),
							game_state.rng.randf_range(0.0, 2.4),
							game_state.rng.randf_range(-1.6, 1.6)),
						Color(0.65, 0.85, 0.98, 0.85),
						game_state.rng.randf_range(0.3, 0.7), 1.1,
						Vector3.UP,
						Vector3(-side * game_state.rng.randf_range(0.5, 2.0),
							-1.5, game_state.rng.randf_range(-0.8, 0.8)))
				effect_manager.burst_kind("dust", point,
					Vector3(-side, 0.4, 0.0), 0.9)
				audio_manager.play_at("debris", point, -8.0, 1.4, 2)
			if _stage_crossed(entry, 0.45, before, after):
				# Structural breach: interior fire and black smoke
				# start, slab debris drops and persists at the base.
				var breach_point := Vector3(pos.x - side * 0.8,
					clampf(float(entry.get("height", 24.0)) * 0.34,
						3.2, 9.0), pos.z)
				effect_manager.burst_kind("fire", breach_point,
					Vector3(-side, 0.6, 0.0), 1.3)
				effect_manager._spawn_effect("smoke",
					breach_point + Vector3(0.0, 1.6, 0.0),
					Color(0.16, 0.15, 0.15, 0.8), 4.2, 2.4)
				_spawn_rubble_slabs(Vector3(pos.x - side * 2.2, 0.0,
					pos.z), 4, side)
				for i in 5:
					effect_manager._spawn_effect("debris",
						breach_point + Vector3(-side * 0.6,
							game_state.rng.randf_range(-1.0, 1.0),
							game_state.rng.randf_range(-3.0, 3.0)),
						Color(0.45, 0.44, 0.43),
						game_state.rng.randf_range(0.8, 1.6), 1.6,
						Vector3.UP,
						Vector3(-side * game_state.rng.randf_range(1.5, 3.5),
							-0.5, game_state.rng.randf_range(-1.0, 1.0)))
				audio_manager.play_at("crumble", breach_point,
					-5.0, 0.9, 3)
			if _stage_crossed(entry, 0.80, before, after):
				# Collapse: dense dust wall along the facade width,
				# ground shake, persistent rubble field.
				_spawn_dust_wall(entry)
				_spawn_rubble_slabs(Vector3(pos.x - side * 2.6, 0.0,
					pos.z), 7, side)
				_add_distance_shake(pos, 0.6)
			if _stage_crossed(entry, 1.0, before, after):
				_spawn_dust_wall(entry)
				_spawn_rubble_slabs(Vector3(pos.x - side * 3.0, 0.0,
					pos.z), 6, side)
				stamp_foot_crater(Vector3(pos.x - side * 3.4, 0.05,
					pos.z), game_state.rng.randf_range(0.0, TAU))
		"car":
			var car: Dictionary = entry.get("car", {})
			var root_pos := _entry_position(entry)
			if _stage_crossed(entry, 0.25, before, after):
				# Window shatter, white hood steam, alarm and
				# headlight flicker through the alarm light.
				if player_combat != null:
					player_combat._glass_shatter_fx(
						root_pos + Vector3(0.0, 1.15, 0.0))
				for i in 3:
					effect_manager._spawn_effect("smoke",
						root_pos + Vector3(
							game_state.rng.randf_range(-0.4, 0.4), 1.0,
							game_state.rng.randf_range(0.8, 1.6)),
						Color(0.92, 0.94, 0.96, 0.55), 1.5, 1.5)
				if not car.is_empty():
					car["alarm_timer"] = 3.0
				audio_manager.play_at("car_alarm", root_pos, -14.0,
					game_state.rng.randf_range(0.95, 1.1), 1)
			if _stage_crossed(entry, 0.55, before, after):
				# Black engine smoke and flickering hood fire.
				effect_manager._spawn_effect("smoke",
					root_pos + Vector3(0.0, 1.2, 1.2),
					Color(0.14, 0.13, 0.13, 0.85), 2.6, 2.0)
				effect_manager.burst_kind("fire",
					root_pos + Vector3(0.0, 1.0, 1.2), Vector3.UP, 1.0)
				if not car.is_empty():
					car["alarm_timer"] = 2.0
			if _stage_crossed(entry, 1.0, before, after):
				_schedule_vehicle_explosion(entry)
		"tree":
			if _stage_crossed(entry, 0.55, before, after):
				# Trunk snap: leaf shower, soil and bark chunks.
				var pos := _entry_position(entry)
				for i in 7:
					effect_manager._spawn_effect("shard",
						pos + Vector3(game_state.rng.randf_range(-1.8, 1.8),
							game_state.rng.randf_range(2.4, 4.6),
							game_state.rng.randf_range(-1.8, 1.8)),
						Color(0.30, 0.55, 0.24, 0.9),
						game_state.rng.randf_range(0.35, 0.7), 1.4,
						Vector3.UP,
						Vector3(game_state.rng.randf_range(-1.6, 1.6),
							-0.8, game_state.rng.randf_range(-1.6, 1.6)))
				effect_manager.burst_kind("debris",
					pos + Vector3(0.0, 0.7, 0.0), Vector3.UP, 1.1)
				effect_manager._spawn_effect("puff",
					pos + Vector3(0.0, 0.5, 0.0),
					Color(0.36, 0.28, 0.20, 0.7), 2.2, 1.3)
				audio_manager.play_at("crumble", pos + Vector3(0, 2, 0),
					-7.0, 0.7, 2)
		"road":
			if _stage_crossed(entry, 0.45, before, after):
				stamp_foot_crater(_impact_point(entry, from)
					* Vector3(1.0, 0.0, 1.0) + Vector3(0.0, 0.05, 0.0),
					game_state.rng.randf_range(0.0, TAU))


## Dense billboard dust wall spanning the facade width at the base.
func _spawn_dust_wall(entry: Dictionary) -> void:
	var pos := _entry_position(entry)
	var side := float(entry.get("side", 1.0))
	var footprint: Vector2 = entry.get("footprint", Vector2(12.0, 14.0))
	var width := footprint.y
	for i in 9:
		var t := float(i) / 8.0
		var point := Vector3(pos.x - side * 1.6,
			0.8 + game_state.rng.randf_range(0.0, 1.8),
			pos.z + lerpf(-width * 0.48, width * 0.48, t))
		effect_manager._spawn_effect("puff", point,
			Color(0.64, 0.60, 0.54, 0.66),
			game_state.rng.randf_range(4.2, 6.4), 2.2)
		if i % 2 == 0:
			effect_manager.burst_kind("dust", point,
				Vector3(-side, 0.5, 0.0), 1.35)
	effect_manager._spawn_effect("shockwave",
		Vector3(pos.x - side * 2.0, 0.25, pos.z),
		Color(0.78, 0.72, 0.64, 0.55), 15.0, 0.9)


# --- Persistent pooled visuals ------------------------------------------------

func _acquire_rubble_slab() -> MeshInstance3D:
	if _rubble_pool.size() < RUBBLE_POOL_CAP:
		var slab := MeshInstance3D.new()
		slab.name = "PersistentRubbleSlab"
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = RF.rubble_material()
		slab.mesh = mesh
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(slab)
		_rubble_pool.append(slab)
		return slab
	var reused: MeshInstance3D = _rubble_pool[_rubble_cursor]
	_rubble_cursor = (_rubble_cursor + 1) % RUBBLE_POOL_CAP
	return reused


## Concrete slabs that drop at a building base and persist as street
## rubble. Ring buffer capped, oldest slabs recycle.
func _spawn_rubble_slabs(base: Vector3, count: int, side: float) -> void:
	for i in count:
		var slab := _acquire_rubble_slab()
		var size := Vector3(game_state.rng.randf_range(1.2, 2.8),
			game_state.rng.randf_range(0.35, 0.8),
			game_state.rng.randf_range(1.0, 2.4))
		slab.scale = size
		slab.position = base + Vector3(
			-side * game_state.rng.randf_range(0.0, 2.4),
			size.y * 0.42,
			game_state.rng.randf_range(-6.0, 6.0))
		slab.rotation = Vector3(game_state.rng.randf_range(-0.22, 0.22),
			game_state.rng.randf_range(0.0, TAU),
			game_state.rng.randf_range(-0.22, 0.22))
		slab.visible = true


func _acquire_crater() -> Node3D:
	if _crater_pool.size() < CRATER_POOL_CAP:
		var crater := Node3D.new()
		crater.name = "FootCrater"
		add_child(crater)
		var crack_mat := MF.material(Color(0.03, 0.03, 0.035), 0.98)
		# Radiating crack lines plus a raised crater ring read as a
		# foot shaped fracture stamp in the asphalt.
		for i in 7:
			var angle := TAU * float(i) / 7.0 + 0.2
			var crack := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.16, 0.03, 2.6)
			mesh.material = crack_mat
			crack.mesh = mesh
			crack.position = Vector3(sin(angle) * 1.7, 0.0,
				cos(angle) * 1.7)
			crack.rotation.y = angle
			crack.cast_shadow = \
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			crater.add_child(crack)
		var ring := MF.torus(crater, 1.55, 1.95, Vector3.ZERO,
			Color(0.16, 0.16, 0.17))
		ring.scale = Vector3(1.0, 0.16, 1.25)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var center := MF.cylinder(crater, 1.35, 1.55, 0.05,
			Vector3(0.0, -0.01, 0.0), Color(0.05, 0.05, 0.055), 18)
		center.scale = Vector3(1.0, 1.0, 1.25)
		center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Nine crack, ring and center nodes become one dark surface.
		# The stamp holder still moves and recycles as one pool item.
		Optimizer.merge_static_root(crater,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_crater_pool.append(crater)
		return crater
	var reused: Node3D = _crater_pool[_crater_cursor]
	_crater_cursor = (_crater_cursor + 1) % CRATER_POOL_CAP
	return reused


## Persistent foot crack and crater stamp under a monster stomp or
## explosion. Pooled ring buffer, oldest stamp recycles.
func stamp_foot_crater(point: Vector3, yaw: float) -> void:
	var crater := _acquire_crater()
	crater.position = Vector3(point.x, 0.055, point.z)
	crater.rotation = Vector3(0.0, yaw, 0.0)
	crater.visible = true
	if effect_manager != null:
		effect_manager.burst_kind("debris",
			Vector3(point.x, 0.35, point.z), Vector3.UP, 0.8)


# --- Vehicle scorch and explosion ----------------------------------------------

func _apply_vehicle_scorch(entry: Dictionary, damage: float) -> void:
	var car: Dictionary = entry.get("car", {})
	var body: Node = car.get("body", null)
	if body == null or not is_instance_valid(body):
		return
	if _charred_material == null:
		_charred_material = StandardMaterial3D.new()
		_charred_material.albedo_color = Color(0.045, 0.04, 0.04)
		_charred_material.roughness = 0.96
		_charred_material.metallic = 0.12
	if _scorch_overlay_material == null:
		_scorch_overlay_material = StandardMaterial3D.new()
		_scorch_overlay_material.albedo_color = Color(0.03, 0.03, 0.03, 0.42)
		_scorch_overlay_material.transparency = \
			BaseMaterial3D.TRANSPARENCY_ALPHA
		_scorch_overlay_material.roughness = 0.95
	var stack: Array = [body]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if damage >= 0.97:
				mesh_instance.material_override = _charred_material
				mesh_instance.material_overlay = null
			elif damage >= 0.55:
				if mesh_instance.material_override == _charred_material:
					mesh_instance.material_override = null
				mesh_instance.material_overlay = _scorch_overlay_material
			else:
				if mesh_instance.material_override == _charred_material:
					mesh_instance.material_override = null
				if mesh_instance.material_overlay == _scorch_overlay_material:
					mesh_instance.material_overlay = null


## Critical vehicle damage warns with sparks for 0.6 seconds, then
## explodes. The delay is the readable get clear beat.
func _schedule_vehicle_explosion(entry: Dictionary) -> void:
	if _pending_explosions.size() >= EXPLOSION_PENDING_CAP:
		_explode_vehicle(entry)
		return
	var point := _entry_position(entry) + Vector3(0.0, 0.9, 0.0)
	effect_manager.burst_kind("sparks", point, Vector3.UP, 1.3)
	audio_manager.play_at("car_alarm", point, -10.0, 1.25, 2)
	_pending_explosions.append({"entry": entry, "timer": 0.6})


func _explode_vehicle(entry: Dictionary) -> void:
	if float(entry.get("damage", 0.0)) < 0.97:
		return
	var point := _entry_position(entry) + Vector3(0.0, 0.9, 0.0)
	effect_manager._spawn_effect("fireball", point,
		Color(1.0, 0.55, 0.18, 0.95), 4.6, 0.75)
	effect_manager.burst_kind("fire", point, Vector3.UP, 1.5)
	effect_manager.burst_kind("sparks", point, Vector3.UP, 1.4)
	effect_manager._spawn_effect("shockwave",
		Vector3(point.x, 0.25, point.z), Color(0.85, 0.72, 0.55, 0.6),
		9.0, 0.65)
	effect_manager._flash(point + Vector3(0.0, 1.2, 0.0),
		Color(1.0, 0.62, 0.28), 3.2)
	for i in 6:
		effect_manager._spawn_effect("debris", point,
			Color(0.20, 0.18, 0.17), game_state.rng.randf_range(0.5, 1.1),
			1.5, Vector3.UP,
			Vector3(game_state.rng.randf_range(-4.0, 4.0),
				game_state.rng.randf_range(5.0, 9.0),
				game_state.rng.randf_range(-4.0, 4.0)))
	effect_manager._spawn_effect("scorch",
		Vector3(point.x, 0.06, point.z), Color(0.04, 0.04, 0.04, 0.8),
		4.4, 14.0)
	stamp_foot_crater(point, game_state.rng.randf_range(0.0, TAU))
	audio_manager.play_at("explosion", point, -4.0, 0.95, 3)
	_add_distance_shake(point, 0.55)
	_apply_vehicle_scorch(entry, 1.0)
	# Splash can chain a neighbouring wreck into its own warning.
	for other in destruction_registry.destructibles:
		if other == entry or float(other["damage"]) >= 1.0:
			continue
		if String(other["kind"]) not in ["car", "prop", "tree"]:
			continue
		var other_pos := _entry_position(other)
		if other_pos.distance_to(point) <= 6.5:
			_damage_entry(other, 0.16, point, false)


# --- Prop topple and hydrant geyser ---------------------------------------------

## Topples the actual prop mesh along the fall direction. Batched
## lamp and cone instances hide their MultiMesh instance and drop
## the same pole, head or cone as a fallen mesh. A bent stub stays
## at the base of pole props, electrical props spark, and hydrants
## burst into a water geyser instead of falling flat.
func topple_obstacle(obstacle: Dictionary, fall_dir: Vector3,
		impact_point: Vector3) -> void:
	var kind := String(obstacle.get("kind", ""))
	var pos: Vector3 = obstacle["position"]
	var height := float(obstacle.get("height", 1.0))
	if kind == "hydrant":
		hydrant_geyser(pos)
		var hydrant_node: Node3D = obstacle.get("node", null)
		if hydrant_node != null and is_instance_valid(hydrant_node):
			hydrant_node.rotation.z = 0.32 * signf(fall_dir.x + 0.01)
		return
	var node: Node3D = obstacle.get("node", null)
	if node != null and is_instance_valid(node) \
			and bool(node.get_meta("toppled", false)):
		return
	# Batched instances: hide the standing instance first.
	if obstacle.has("mm_pole"):
		_hide_mm_instance(obstacle["mm_pole"],
			int(obstacle["mm_pole_index"]))
		_hide_mm_instance(obstacle["mm_head"],
			int(obstacle["mm_head_index"]))
		node = Node3D.new()
		node.name = "FallenLamp"
		node.position = pos
		add_child(node)
		var pole := MF.cylinder(node, 0.09, 0.13, 6.8,
			Vector3(0.0, 3.4, 0.0), Color(0.25, 0.27, 0.3), 8)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var head_pos: Vector3 = obstacle.get("head_position",
			pos + Vector3(0.0, 6.9, 0.0))
		MF.box(node, Vector3(1.5, 0.18, 0.45),
			Vector3(head_pos.x - pos.x, 6.9, head_pos.z - pos.z),
			Color(1.0, 0.9, 0.6), 0.5, 0.7)
	elif obstacle.has("mm_cone"):
		_hide_mm_instance(obstacle["mm_cone"],
			int(obstacle["mm_cone_index"]))
		node = Node3D.new()
		node.name = "FallenCone"
		node.position = pos
		add_child(node)
		MF.cylinder(node, 0.05, 0.34, 0.9, Vector3(0.0, 0.45, 0.0),
			Color(1.0, 0.45, 0.12), 10)
	if node == null or not is_instance_valid(node):
		return
	node.set_meta("toppled", true)
	# Bent base stub for pole like props.
	if kind in ["lamp", "sign", "traffic_light", "fence_z"]:
		var stub := MF.cylinder(self, 0.07, 0.11, 0.85,
			pos + Vector3(0.0, 0.38, 0.0), Color(0.22, 0.24, 0.27), 8)
		stub.rotation = Vector3(fall_dir.z * 0.5, 0.0, -fall_dir.x * 0.5)
		stub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if kind in ["lamp", "traffic_light", "sign"]:
		effect_manager.burst_kind("sparks", pos + Vector3(0.0, 0.9, 0.0),
			Vector3.UP, 1.25)
		effect_manager.burst_kind("sparks",
			pos + fall_dir * height * 0.8 + Vector3(0.0, 0.5, 0.0),
			Vector3.UP, 0.9)
	# Tall collider off, low fallen collider along the fall line.
	var collider: Node = obstacle.get("collider", null)
	if collider != null and is_instance_valid(collider) \
			and collider.get_child_count() > 0:
		(collider.get_child(0) as CollisionShape3D).set_deferred(
			"disabled", true)
	var fallen_length := clampf(height * 0.75, 0.8, 5.2)
	var fallen_collider := MF.static_box(self,
		Vector3(0.55, 0.5, fallen_length),
		pos + fall_dir * fallen_length * 0.5 + Vector3(0.0, 0.25, 0.0))
	fallen_collider.rotation.y = atan2(fall_dir.x, fall_dir.z)
	_toppling.append({
		"node": node, "t": 0.0, "fall_dir": fall_dir,
		"base_basis": node.transform.basis,
		"base_position": node.position,
		"pivot_y": float(obstacle.get("pivot_y", 0.0)),
		"height": height,
	})
	effect_manager.burst_kind("dust", pos + Vector3(0.0, 0.4, 0.0),
		Vector3.UP, 0.7)


func _hide_mm_instance(mm_node: Node, index: int) -> void:
	if mm_node == null or not is_instance_valid(mm_node):
		return
	var instance := mm_node as MultiMeshInstance3D
	if instance == null or instance.multimesh == null:
		return
	if index < 0 or index >= instance.multimesh.instance_count:
		return
	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),
		Vector3(0.0, -50.0, 0.0))
	instance.multimesh.set_instance_transform(index, hidden)


func _update_toppling(delta: float) -> void:
	for i in range(_toppling.size() - 1, -1, -1):
		var item: Dictionary = _toppling[i]
		var node: Node3D = item["node"]
		if node == null or not is_instance_valid(node):
			_toppling.remove_at(i)
			continue
		item["t"] = float(item["t"]) + delta / 0.55
		var t := clampf(float(item["t"]), 0.0, 1.0)
		# Accelerating fall with a small settle bounce at the end.
		var angle := t * t * 1.42
		if t >= 1.0:
			angle = 1.42
		var fall_dir: Vector3 = item["fall_dir"]
		var axis := Vector3.UP.cross(fall_dir).normalized()
		if axis.length() < 0.01:
			axis = Vector3.RIGHT
		var pivot_y := float(item["pivot_y"])
		var base_position: Vector3 = item["base_position"]
		var pivot := base_position - Vector3(0.0, pivot_y, 0.0)
		var rotated := Basis(axis, angle) * (item["base_basis"] as Basis)
		node.transform.basis = rotated
		node.position = pivot + Basis(axis, angle) \
			* Vector3(0.0, pivot_y, 0.0) \
			+ Vector3(0.0, 0.06 * sin(t * PI), 0.0)
		if t >= 1.0:
			effect_manager.burst_kind("dust",
				node.position + fall_dir * float(item["height"]) * 0.7
					+ Vector3(0.0, 0.4, 0.0), Vector3.UP, 0.9)
			_toppling.remove_at(i)


## Pressurized water geyser from a burst hydrant. Pooled emitters,
## 16 seconds of spray, and nearby burning entries are doused so
## their fire and smoke pause while the water runs.
func hydrant_geyser(pos: Vector3) -> void:
	var emitter: GPUParticles3D = null
	for candidate in _geyser_pool:
		if not (candidate as GPUParticles3D).emitting:
			emitter = candidate
			break
	if emitter == null:
		if _geyser_pool.size() >= GEYSER_POOL_CAP:
			emitter = _geyser_pool[0]
		else:
			emitter = GPUParticles3D.new()
			emitter.name = "HydrantGeyser"
			emitter.amount = 150
			emitter.lifetime = 1.15
			emitter.local_coords = false
			emitter.visibility_aabb = AABB(Vector3(-6, -2, -6),
				Vector3(12, 14, 12))
			var process := ParticleProcessMaterial.new()
			process.emission_shape = \
				ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			process.emission_sphere_radius = 0.16
			process.direction = Vector3(0.0, 1.0, 0.0)
			process.spread = 13.0
			process.initial_velocity_min = 8.5
			process.initial_velocity_max = 12.5
			process.gravity = Vector3(0.0, -13.5, 0.0)
			process.damping_min = 0.05
			process.damping_max = 0.18
			process.scale_min = 0.5
			process.scale_max = 1.0
			process.color_ramp = RF.gradient_texture("geyser_water",
				[[0.0, Color(0.82, 0.94, 1.0, 0.92)],
				[0.7, Color(0.55, 0.80, 0.98, 0.65)],
				[1.0, Color(0.45, 0.72, 0.95, 0.0)]])
			process.particle_flag_align_y = true
			emitter.process_material = process
			var drop_mesh := QuadMesh.new()
			drop_mesh.size = Vector2(0.13, 0.55)
			drop_mesh.material = RF.particle_material("geyser_drops",
				RF.streak_texture(), Color(0.75, 0.92, 1.0, 0.85),
				0.3, false)
			emitter.draw_pass_1 = drop_mesh
			add_child(emitter)
			_geyser_pool.append(emitter)
	emitter.global_position = pos + Vector3(0.0, 0.75, 0.0)
	emitter.emitting = true
	emitter.restart()
	_geysers.append({"emitter": emitter, "timer": 16.0,
		"mist_timer": 0.0, "position": pos})
	audio_manager.play_at("debris", pos + Vector3(0, 1, 0), -6.0, 1.6, 2)
	effect_manager.burst_kind("sparks", pos + Vector3(0, 0.8, 0),
		Vector3.UP, 0.5)
	# Cooling: burning entries near the geyser stop flaming while
	# the water runs over them.
	if destruction_registry != null:
		for entry in destruction_registry.destructibles:
			if _entry_position(entry).distance_to(pos) <= 13.0:
				entry["doused_until"] = game_state.elapsed + 16.0


func _update_geysers(delta: float) -> void:
	for i in range(_geysers.size() - 1, -1, -1):
		var geyser: Dictionary = _geysers[i]
		geyser["timer"] = float(geyser["timer"]) - delta
		geyser["mist_timer"] = float(geyser["mist_timer"]) - delta
		if float(geyser["mist_timer"]) <= 0.0:
			geyser["mist_timer"] = 0.5
			var pos: Vector3 = geyser["position"]
			effect_manager._spawn_effect("puff",
				pos + Vector3(game_state.rng.randf_range(-1.2, 1.2),
					0.7, game_state.rng.randf_range(-1.2, 1.2)),
				Color(0.85, 0.93, 1.0, 0.4), 2.4, 1.2)
		if float(geyser["timer"]) <= 0.0:
			var emitter: GPUParticles3D = geyser["emitter"]
			if emitter != null and is_instance_valid(emitter):
				emitter.emitting = false
			_geysers.remove_at(i)
