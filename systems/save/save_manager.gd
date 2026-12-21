class_name SaveManager
extends Node

const City := preload("res://world/city/city_builder.gd")

const SAVE_PATH := "user://savegame.json"
var destruction_manager: Node
var game_manager: Node
var monster_controller: Node
var npc_controller: Node
var npc_ai: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node
var traffic_manager: Node
var weapon_manager: Node

func setup(dependencies: Dictionary) -> void:
	destruction_manager = dependencies["destruction"]
	game_manager = dependencies["manager"]
	monster_controller = dependencies["monster"]
	npc_controller = dependencies["npc"]
	npc_ai = dependencies["npc_ai"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]
	traffic_manager = dependencies["traffic"]
	weapon_manager = dependencies["weapons"]


func _has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func _save_run() -> void:
	if game_state.game_over or game_state.state in ["menu", "loading", "over"]:
		return
	var damage_map := {}
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) > 0.001:
			damage_map[String(entry["id"])] = float(entry["damage"])
	var npc_states: Array = []
	for npc in npc_controller.npcs:
		var root: Node3D = npc["root"]
		npc_states.append({
			"position": [root.position.x, root.position.y, root.position.z],
			"state": String(npc["state"]), "counted": bool(npc["counted"]),
		})
	var car_states: Array = []
	for car in traffic_manager.cars:
		var root: Node3D = car["root"]
		car_states.append({
			"position": [root.position.x, root.position.y, root.position.z],
			"rotation_y": root.rotation.y, "wrecked": bool(car["wrecked"]),
		})
	var data := {
		"version": GameStateRules.VERSION, "timer": game_state.elapsed,
		"weapon_index": weapon_manager.weapon_index, "ammo": weapon_manager.ammo.duplicate(),
		"player_hp": player_state.player_hp,
		"player_position": [player_state.player.position.x, player_state.player.position.y, player_state.player.position.z],
		"cam_yaw": player_state.cam_yaw, "monster_hp": monster_controller.monster_hp,
		"monster_position": [monster_controller.monster_root.position.x, monster_controller.monster_root.position.y,
			monster_controller.monster_root.position.z],
		"monster_state": monster_controller.monster_state, "staggers_done": monster_controller.staggers_done,
		"leg_damage": monster_controller.leg_damage, "destruction_percent": destruction_manager.destruction_percent,
		"destructibles": damage_map, "npc_casualties": npc_controller.npc_casualties,
		"npc_rescued": npc_controller.npc_rescued, "npc_escaped": npc_controller.npc_escaped,
		"npc_states": npc_states, "car_states": car_states,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(SaveFormat.serialize_run(data))

func _load_run_data() -> Dictionary:
	if not _has_save():
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	return SaveFormat.deserialize_run(file.get_as_text())

func _clear_save() -> void:
	if _has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# --- Menu flow ---------------------------------------------------------------

func _apply_save(data: Dictionary) -> void:
	game_manager._reset_run_state()
	game_state.elapsed = float(data["timer"])
	player_state.player_hp = float(data["player_hp"])
	player_state.player.position = SaveFormat.array_to_vec3(data["player_position"], City.PLAYER_SPAWN)
	player_state.cam_yaw = float(data["cam_yaw"])
	monster_controller.monster_hp = float(data["monster_hp"])
	monster_controller.monster_root.position = SaveFormat.array_to_vec3(data["monster_position"],
		City.MONSTER_SPAWN)
	monster_controller.monster_state = String(data["monster_state"])
	if monster_controller.monster_state == "dead":
		monster_controller.monster_state = "walk"
	monster_controller.kneel_timer = MonsterCombatRules.KNEEL_TIME if monster_controller.monster_state == "kneel" else 0.0
	monster_controller.staggers_done = int(data["staggers_done"])
	monster_controller.leg_damage = float(data["leg_damage"])
	npc_controller.npc_casualties = int(data["npc_casualties"])
	npc_controller.npc_rescued = int(data["npc_rescued"])
	npc_controller.npc_escaped = int(data["npc_escaped"])
	var damage_map: Dictionary = data.get("destructibles", {})
	for entry in destruction_registry.destructibles:
		var saved := float(damage_map.get(String(entry["id"]), 0.0))
		entry["damage"] = clampf(saved, 0.0, 1.0)
		destruction_manager._apply_entry_visual(entry)
		if String(entry["kind"]) == "car" and saved > 0.55:
			(entry["car"] as Dictionary)["wrecked"] = true
		if String(entry["kind"]) == "npc" and saved >= 1.0:
			var npc: Dictionary = entry["npc"]
			npc["state"] = "fallen"
			npc["counted"] = true
	var npc_states: Array = data.get("npc_states", [])
	for i in mini(npc_states.size(), npc_controller.npcs.size()):
		var saved_npc: Dictionary = npc_states[i]
		var npc: Dictionary = npc_controller.npcs[i]
		(npc["root"] as Node3D).position = SaveFormat.array_to_vec3(
			saved_npc.get("position"), (npc["root"] as Node3D).position)
		var saved_state := String(saved_npc.get("state", "walk"))
		npc["state"] = saved_state if saved_state in ["fallen", "escaped", "rescued"] else "walk"
		npc["counted"] = bool(saved_npc.get("counted", false))
		if npc["state"] in ["escaped", "rescued"]:
			(npc["root"] as Node3D).visible = false
		npc_ai._npc_pick_target(npc, true)
	var car_states: Array = data.get("car_states", [])
	for i in mini(car_states.size(), traffic_manager.cars.size()):
		var saved_car: Dictionary = car_states[i]
		var car: Dictionary = traffic_manager.cars[i]
		(car["root"] as Node3D).position = SaveFormat.array_to_vec3(
			saved_car.get("position"), (car["root"] as Node3D).position)
		(car["root"] as Node3D).rotation.y = float(saved_car.get("rotation_y", 0.0))
		car["wrecked"] = bool(saved_car.get("wrecked", false))
	var saved_ammo: Array = data.get("ammo", [])
	for i in mini(saved_ammo.size(), weapon_manager.ammo.size()):
		weapon_manager.ammo[i] = int(saved_ammo[i])
	weapon_manager.equip_weapon(int(data["weapon_index"]), true)
	monster_controller._update_core_visual()
