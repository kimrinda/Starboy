class_name SaveFormat
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it
## directly.
##
## On disk format (schema 2) is an envelope:
##   {"schema": 2, "saved_at_unix": ..., "checksum": "<sha256 hex>",
##    "payload_json": "<the run dictionary as JSON text>"}
## The checksum covers payload_json exactly, so a torn or edited save is
## detected instead of half applied. Schema 1 was the plain run
## dictionary; it still loads and migrates to schema 2 on next save.

const Director := preload("res://systems/progression/run_director.gd")

const SCHEMA_VERSION := 2
const MONSTER_STATES: Array = ["walk", "kneel", "dead", "retreat"]


static func sha256_hex(text: String) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(text.to_utf8_buffer())
	return hashing.finish().hex_encode()


static func serialize_run(state: Dictionary) -> String:
	var payload_json := JSON.stringify(normalize_run(state))
	return JSON.stringify({
		"schema": SCHEMA_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"checksum": sha256_hex(payload_json),
		"payload_json": payload_json,
	})


## Compatibility entry point: normalized run data, or {} when invalid.
static func deserialize_run(text: String) -> Dictionary:
	var result := deserialize_with_status(text)
	return result["data"] if bool(result["ok"]) else {}


## Full result for callers that surface errors or fall back to a backup:
## {ok, data, migrated, schema, error}
static func deserialize_with_status(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {"ok": false, "data": {}, "migrated": false,
			"schema": 0, "error": "Save is not valid JSON."}
	var parsed: Dictionary = json.data
	if parsed.has("payload_json") or parsed.has("checksum"):
		var schema := int(_number(parsed.get("schema", 0), 0.0))
		if schema < 1 or schema > SCHEMA_VERSION:
			return {"ok": false, "data": {}, "migrated": false,
				"schema": schema,
				"error": "Save schema %d is not supported." % schema}
		var payload_json := String(parsed.get("payload_json", ""))
		var checksum := String(parsed.get("checksum", ""))
		if payload_json == "" or checksum != sha256_hex(payload_json):
			return {"ok": false, "data": {}, "migrated": false,
				"schema": schema,
				"error": "Save checksum mismatch. The file is corrupt."}
		var payload := JSON.new()
		if payload.parse(payload_json) != OK \
				or not (payload.data is Dictionary):
			return {"ok": false, "data": {}, "migrated": false,
				"schema": schema, "error": "Save payload is corrupt."}
		var checked := validate_run(payload.data)
		checked["migrated"] = schema < SCHEMA_VERSION
		checked["schema"] = schema
		return checked
	# Schema 1: plain run dictionary from before the envelope existed.
	var checked_plain := validate_run(parsed)
	checked_plain["migrated"] = true
	checked_plain["schema"] = 1
	return checked_plain


## Strict validation: a field that is present with the wrong type or an
## impossible value fails the whole save rather than being silently
## clamped into a different run. Missing fields fall back to defaults so
## older saves keep loading.
static func validate_run(raw: Dictionary) -> Dictionary:
	var errors: Array = []
	for key in ["timer", "player_hp", "cam_yaw", "monster_hp",
			"leg_damage", "destruction_percent"]:
		if raw.has(key) and not _is_finite_number(raw[key]):
			errors.append(key + " is not a finite number")
	for key in ["weapon_index", "staggers_done", "npc_casualties",
			"npc_rescued", "npc_escaped"]:
		if raw.has(key) and not _is_finite_number(raw[key]):
			errors.append(key + " is not a finite number")
	for key in ["player_position", "monster_position"]:
		if raw.has(key) and not _is_vec3(raw[key]):
			errors.append(key + " is not a position")
	if raw.has("monster_state") \
			and not MONSTER_STATES.has(String(raw["monster_state"])):
		errors.append("monster_state is unknown")
	if raw.has("ammo"):
		if not (raw["ammo"] is Array):
			errors.append("ammo is not a list")
		else:
			for value in raw["ammo"]:
				if not _is_finite_number(value) \
						or float(value) < 0.0 or float(value) > 9999.0:
					errors.append("ammo value out of range")
					break
	if raw.has("destructibles"):
		if not (raw["destructibles"] is Dictionary):
			errors.append("destructibles is not a map")
		else:
			for key in raw["destructibles"].keys():
				var value: Variant = raw["destructibles"][key]
				if not _is_finite_number(value) \
						or float(value) < -0.001 or float(value) > 1.001:
					errors.append("destructible damage out of range")
					break
	for key in ["npc_states", "car_states"]:
		if raw.has(key):
			if not (raw[key] is Array):
				errors.append(key + " is not a list")
			else:
				for entry in raw[key]:
					if not (entry is Dictionary) \
							or not _is_vec3(entry.get("position")):
						errors.append(key + " entry is invalid")
						break
	if raw.has("build") and not (raw["build"] is Dictionary):
		errors.append("build is not a map")
	if raw.has("extra") and not (raw["extra"] is Dictionary):
		errors.append("extra is not a map")
	if not errors.is_empty():
		return {"ok": false, "data": {}, "error": "; ".join(errors)}
	return {"ok": true, "data": normalize_run(raw), "error": ""}


static func _is_finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _is_vec3(value: Variant) -> bool:
	return value is Array and value.size() >= 3 \
		and _is_finite_number(value[0]) and _is_finite_number(value[1]) \
		and _is_finite_number(value[2])


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if _is_finite_number(value) else fallback


static func normalize_run(raw: Dictionary) -> Dictionary:
	var timer := maxf(_number(raw.get("timer", 0.0), 0.0), 0.0)
	var build: Dictionary = raw.get("build", {}) \
		if raw.get("build", {}) is Dictionary else {}
	var clean_build := {}
	for upgrade_id in build.keys():
		var upgrade := Director.upgrade_by_id(String(upgrade_id))
		if not upgrade.is_empty():
			clean_build[String(upgrade_id)] = clampi(
				int(_number(build[upgrade_id], 0.0)), 0,
				int(upgrade["max_picks"]))
	var destruction := clampf(
		_number(raw.get("destruction_percent", 0.0), 0.0), 0.0, 100.0)
	var monster_hp := clampf(_number(raw.get("monster_hp",
		MonsterCombatRules.MONSTER_MAX_HP), MonsterCombatRules.MONSTER_MAX_HP),
		1.0, MonsterCombatRules.MONSTER_MAX_HP)
	var score_stats := {
		"destruction_percent": destruction,
		"npc_rescued": maxi(int(_number(raw.get("npc_rescued", 0), 0.0)), 0),
		"npc_escaped": maxi(int(_number(raw.get("npc_escaped", 0), 0.0)), 0),
		"npc_casualties": maxi(
			int(_number(raw.get("npc_casualties", 0), 0.0)), 0),
		"staggers_done": maxi(
			int(_number(raw.get("staggers_done", 0), 0.0)), 0),
		"timer": timer,
		"won": bool(raw.get("won", false)),
		"monster_hp_fraction": monster_hp
			/ MonsterCombatRules.MONSTER_MAX_HP,
		"build": clean_build,
	}
	var score := Director.score_run(score_stats)
	var phase := Director.phase_for_elapsed(timer)
	var checkpoint: Dictionary = raw.get("checkpoint", {}) \
		if raw.get("checkpoint", {}) is Dictionary else {}
	return {
		"version": String(raw.get("version", GameStateRules.VERSION)),
		"schema": SCHEMA_VERSION,
		"timer": timer,
		"weapon_index": clampi(int(_number(raw.get("weapon_index", 0), 0.0)),
			0, WeaponData.WEAPONS.size() - 1),
		"ammo": raw.get("ammo", []) if raw.get("ammo", []) is Array else [],
		"player_hp": clampf(_number(raw.get("player_hp", 100.0), 100.0),
			1.0, 100.0),
		"player_position": _vec3_array(raw.get("player_position"),
			Vector3(0, 0.2, 64)),
		"cam_yaw": _number(raw.get("cam_yaw", 0.0), 0.0),
		"monster_hp": monster_hp,
		"monster_position": _vec3_array(raw.get("monster_position"),
			Vector3(0, 0, -152)),
		"monster_state": String(raw.get("monster_state", "walk")),
		"staggers_done": score_stats["staggers_done"],
		"leg_damage": maxf(_number(raw.get("leg_damage", 0.0), 0.0), 0.0),
		"kneel_timer": clampf(_number(raw.get("kneel_timer", 0.0), 0.0),
			0.0, MonsterCombatRules.KNEEL_TIME),
		"destruction_percent": destruction,
		"destructibles": raw.get("destructibles", {}) \
			if raw.get("destructibles", {}) is Dictionary else {},
		"npc_casualties": score_stats["npc_casualties"],
		"npc_rescued": score_stats["npc_rescued"],
		"npc_escaped": score_stats["npc_escaped"],
		"npc_states": raw.get("npc_states", []) \
			if raw.get("npc_states", []) is Array else [],
		"car_states": raw.get("car_states", []) \
			if raw.get("car_states", []) is Array else [],
		# Retention state: where the player is in the 30 minute run, what
		# they are chasing, what they have built, and what it is worth.
		"phase_index": int(_number(raw.get("phase_index",
			float(phase["index"])), float(phase["index"]))),
		"phase_id": String(raw.get("phase_id", String(phase["id"]))),
		"objective": String(raw.get("objective",
			String(phase["objective"]))),
		"build": clean_build,
		"reward_slot": maxi(int(_number(raw.get("reward_slot", 0), 0.0)), 0),
		"score": int(score["total"]),
		"grade": String(score["grade"]),
		"checkpoint": {
			"label": String(checkpoint.get("label",
				Director.checkpoint_label(timer, int(score["total"])))),
			"phase_id": String(checkpoint.get("phase_id",
				String(phase["id"]))),
			"timer": _number(checkpoint.get("timer", timer), timer),
			"score": int(_number(checkpoint.get("score",
				float(score["total"])), float(score["total"]))),
			"act_index": int(_number(checkpoint.get("act_index", 0), 0.0)),
			"run_checkpoint": checkpoint.get("run_checkpoint", {}) \
				if checkpoint.get("run_checkpoint", {}) is Dictionary else {},
		},
		"game_state": raw.get("game_state", {}) \
			if raw.get("game_state", {}) is Dictionary else {},
		"weapons_state": raw.get("weapons_state", {}) \
			if raw.get("weapons_state", {}) is Dictionary else {},
		"monster_state_data": raw.get("monster_state_data", {}) \
			if raw.get("monster_state_data", {}) is Dictionary else {},
		"player_state_data": raw.get("player_state_data", {}) \
			if raw.get("player_state_data", {}) is Dictionary else {},
		"destruction_state": raw.get("destruction_state", {}) \
			if raw.get("destruction_state", {}) is Dictionary else {},
		"extra": raw.get("extra", {}) \
			if raw.get("extra", {}) is Dictionary else {},
	}


static func _vec3_array(raw: Variant, fallback: Vector3) -> Array:
	if _is_vec3(raw):
		return [float(raw[0]), float(raw[1]), float(raw[2])]
	return [fallback.x, fallback.y, fallback.z]

static func array_to_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	var values := _vec3_array(raw, fallback)
	return Vector3(values[0], values[1], values[2])
