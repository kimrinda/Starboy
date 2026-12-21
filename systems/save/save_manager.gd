class_name SaveManager
extends Node

const City := preload("res://world/city/city_builder.gd")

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
var monster_ai: Node
var player_combat: Node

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
	monster_ai = dependencies.get("monster_ai")
	player_combat = dependencies.get("player_combat")


const SAVE_PATH := "user://savegame.json"
const BACKUP_PATH := "user://savegame.json.bak"
const TEMP_PATH := "user://savegame.json.tmp"

## Additive state other systems register for the next save, for example
## the HUD build. Restored into loaded_additive_state on Continue.
var additive_state: Dictionary = {}
var loaded_additive_state: Dictionary = {}
var loaded_checkpoint: Dictionary = {}
var last_save_error := ""
var last_load_error := ""
var last_load_recovered_from_backup := false
var last_load_migrated := false
var _has_save_cache_key := ""
var _has_save_cache_value := false


func register_additive_state(key: String, value: Variant) -> void:
	additive_state[key] = value


func save_status() -> Dictionary:
	return {"has_save": _has_save(), "last_save_error": last_save_error,
		"last_load_error": last_load_error,
		"recovered_from_backup": last_load_recovered_from_backup,
		"migrated": last_load_migrated,
		"checkpoint": loaded_checkpoint}


func _file_stamp(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path):
		return path + ":missing"
	return "%s:%d:%d" % [path, FileAccess.get_modified_time(absolute),
		FileAccess.get_size(absolute)]


func _read_save_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}, "error": "No save file."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": {},
			"error": "Save file could not be opened."}
	return SaveFormat.deserialize_with_status(file.get_as_text())


func _has_save() -> bool:
	var key := _file_stamp(SAVE_PATH) + "|" + _file_stamp(BACKUP_PATH)
	if key == _has_save_cache_key:
		return _has_save_cache_value
	_has_save_cache_key = key
	_has_save_cache_value = bool(_read_save_file(SAVE_PATH)["ok"]) \
		or bool(_read_save_file(BACKUP_PATH)["ok"])
	return _has_save_cache_value


## Label for the Continue button, for example the checkpoint phase,
## time and score. Empty when there is no usable save.
func checkpoint_summary() -> String:
	var data := _load_run_data()
	if data.is_empty():
		return ""
	var checkpoint: Dictionary = data.get("checkpoint", {})
	return String(checkpoint.get("label", ""))


func _save_run() -> bool:
	if game_state.game_over or game_state.state in ["menu", "loading", "over"]:
		return false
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
		"weapon_index": weapon_manager.weapon_index,
		"ammo": weapon_manager.ammo.duplicate(),
		"player_hp": player_state.player_hp,
		"player_position": [player_state.player.position.x,
			player_state.player.position.y, player_state.player.position.z],
		"cam_yaw": player_state.cam_yaw,
		"monster_hp": monster_controller.monster_hp,
		"monster_position": [monster_controller.monster_root.position.x,
			monster_controller.monster_root.position.y,
			monster_controller.monster_root.position.z],
		"monster_state": monster_controller.monster_state,
		"staggers_done": monster_controller.staggers_done,
		"leg_damage": monster_controller.leg_damage,
		"kneel_timer": monster_controller.kneel_timer,
		"destruction_percent": destruction_manager.destruction_percent,
		"destructibles": damage_map,
		"npc_casualties": npc_controller.npc_casualties,
		"npc_rescued": npc_controller.npc_rescued,
		"npc_escaped": npc_controller.npc_escaped,
		"npc_states": npc_states, "car_states": car_states,
		"build": additive_state.get("build", {}),
		"reward_slot": int(additive_state.get("reward_slot", 0)),
		"phase_index": int(additive_state.get("phase_index", -1)),
		"extra": additive_state.duplicate(),
		"game_state": game_state.capture_state(),
		"weapons_state": weapon_manager.capture_state(),
		"monster_state_data": monster_controller.capture_state(),
		"player_state_data": player_state.capture_state(),
		"destruction_state": destruction_manager.capture_state(),
		"checkpoint": game_state.checkpoint.duplicate(true),
		"checkpoint_label": "Act %d %s - %d:%02d - Score %d" % [
			int(game_state.act_index) + 1,
			String(game_state.current_act().get("name", "Checkpoint")),
			int(game_state.elapsed) / 60, int(game_state.elapsed) % 60,
			int(game_state.score)],
	}
	data["checkpoint"] = {"label": data["checkpoint_label"],
		"act_index": int(game_state.act_index), "score": int(game_state.score),
		"run_checkpoint": data["checkpoint"]}
	if int(data["phase_index"]) < 0:
		data.erase("phase_index")
	return _write_save_atomic(SaveFormat.serialize_run(data))


## Atomic write: temp file, readback verification, rotate the current
## save to backup, then rename. A crash or power loss at any point
## leaves either the old save or the backup intact, never a torn file.
func _write_save_atomic(text: String) -> bool:
	last_save_error = ""
	var temp := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if temp == null:
		last_save_error = "Could not open the temporary save file."
		return false
	temp.store_string(text)
	temp.flush()
	temp.close()
	var verified := _read_save_file(TEMP_PATH)
	if not bool(verified["ok"]):
		last_save_error = "Save verification failed: " \
			+ String(verified["error"])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_PATH))
		return false
	var save_absolute := ProjectSettings.globalize_path(SAVE_PATH)
	var backup_absolute := ProjectSettings.globalize_path(BACKUP_PATH)
	var temp_absolute := ProjectSettings.globalize_path(TEMP_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		if FileAccess.file_exists(BACKUP_PATH):
			DirAccess.remove_absolute(backup_absolute)
		var rotate_error := DirAccess.rename_absolute(
			save_absolute, backup_absolute)
		if rotate_error != OK:
			# Rename can fail across filesystems; copy instead and keep
			# going, the temp file is already verified.
			var copy_error := DirAccess.copy_absolute(
				save_absolute, backup_absolute)
			if copy_error != OK:
				last_save_error = "Could not back up the previous save."
				return false
			DirAccess.remove_absolute(save_absolute)
	var rename_error := DirAccess.rename_absolute(
		temp_absolute, save_absolute)
	if rename_error != OK:
		# Roll back to the backup so Continue still works.
		if FileAccess.file_exists(BACKUP_PATH) \
				and not FileAccess.file_exists(SAVE_PATH):
			DirAccess.rename_absolute(backup_absolute, save_absolute)
		last_save_error = "Could not finish writing the save (error %d)." \
			% rename_error
		return false
	_has_save_cache_key = ""
	return true


func _load_run_data() -> Dictionary:
	last_load_error = ""
	last_load_recovered_from_backup = false
	last_load_migrated = false
	var main_result := _read_save_file(SAVE_PATH)
	if bool(main_result["ok"]):
		last_load_migrated = bool(main_result.get("migrated", false))
		_remember_loaded(main_result["data"])
		return main_result["data"]
	var backup_result := _read_save_file(BACKUP_PATH)
	if bool(backup_result["ok"]):
		last_load_error = String(main_result["error"])
		last_load_recovered_from_backup = true
		last_load_migrated = bool(backup_result.get("migrated", false))
		# Restore the backup as the main save for the next launch.
		var backup_file := FileAccess.open(BACKUP_PATH, FileAccess.READ)
		if backup_file != null:
			_write_save_atomic(backup_file.get_as_text())
		_remember_loaded(backup_result["data"])
		return backup_result["data"]
	if FileAccess.file_exists(SAVE_PATH) \
			or FileAccess.file_exists(BACKUP_PATH):
		last_load_error = String(main_result["error"])
	return {}


func _remember_loaded(data: Dictionary) -> void:
	loaded_checkpoint = data.get("checkpoint", {})
	loaded_additive_state = data.get("extra", {})
	if data.has("build"):
		loaded_additive_state["build"] = data["build"]
		loaded_additive_state["reward_slot"] = data.get("reward_slot", 0)
		additive_state["build"] = data["build"]
		additive_state["reward_slot"] = data.get("reward_slot", 0)


func _clear_save() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, TEMP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_has_save_cache_key = ""
	additive_state.clear()
	loaded_additive_state.clear()
	loaded_checkpoint.clear()


# --- Menu flow ---------------------------------------------------------------

func _apply_save(data: Dictionary) -> bool:
	if data.is_empty():
		last_load_error = "No usable save data to apply."
		return false
	_remember_loaded(data)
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
	monster_controller.kneel_timer = float(data.get("kneel_timer",
		MonsterCombatRules.KNEEL_TIME)) \
		if monster_controller.monster_state == "kneel" else 0.0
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
	# Authoritative 0.4.0 state overrides legacy fields when present.
	# Old saves simply skip these blocks and keep the legacy restore.
	if data.has("game_state"):
		game_state.restore_state(data["game_state"])
		var checkpoint_data: Dictionary = data.get("checkpoint", {})
		game_state.checkpoint = (checkpoint_data.get("run_checkpoint", {}) as Dictionary).duplicate(true)
	if data.has("weapons_state"):
		weapon_manager.restore_state(data["weapons_state"])
	if data.has("monster_state_data"):
		monster_controller.restore_state(data["monster_state_data"])
	if data.has("player_state_data"):
		player_state.restore_state(data["player_state_data"])
	if data.has("destruction_state"):
		destruction_manager.restore_state(data["destruction_state"])
	monster_controller._update_core_visual()
	return true
