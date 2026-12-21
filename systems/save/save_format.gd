class_name SaveFormat
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.


static func serialize_run(state: Dictionary) -> String:
	return JSON.stringify(normalize_run(state))

static func deserialize_run(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var parsed: Dictionary = json.data
	return normalize_run(parsed)

static func normalize_run(raw: Dictionary) -> Dictionary:
	var player_pos: Array = raw.get("player_position", [0.0, 0.2, 64.0])
	var monster_pos: Array = raw.get("monster_position", [0.0, 0.0, -152.0])
	return {
		"version": String(raw.get("version", GameStateRules.VERSION)),
		"timer": maxf(float(raw.get("timer", 0.0)), 0.0),
		"weapon_index": clampi(int(raw.get("weapon_index", 0)), 0, WeaponData.WEAPONS.size() - 1),
		"ammo": raw.get("ammo", []),
		"player_hp": clampf(float(raw.get("player_hp", 100.0)), 1.0, 100.0),
		"player_position": _vec3_array(player_pos, Vector3(0, 0.2, 64)),
		"cam_yaw": float(raw.get("cam_yaw", 0.0)),
		"monster_hp": clampf(float(raw.get("monster_hp", MonsterCombatRules.MONSTER_MAX_HP)), 1.0, MonsterCombatRules.MONSTER_MAX_HP),
		"monster_position": _vec3_array(monster_pos, Vector3(0, 0, -152)),
		"monster_state": String(raw.get("monster_state", "walk")),
		"staggers_done": maxi(int(raw.get("staggers_done", 0)), 0),
		"leg_damage": maxf(float(raw.get("leg_damage", 0.0)), 0.0),
		"destruction_percent": clampf(float(raw.get("destruction_percent", 0.0)), 0.0, 100.0),
		"destructibles": raw.get("destructibles", {}),
		"npc_casualties": maxi(int(raw.get("npc_casualties", 0)), 0),
		"npc_rescued": maxi(int(raw.get("npc_rescued", 0)), 0),
		"npc_escaped": maxi(int(raw.get("npc_escaped", 0)), 0),
		"npc_states": raw.get("npc_states", []),
		"car_states": raw.get("car_states", []),
	}

static func _vec3_array(raw: Variant, fallback: Vector3) -> Array:
	if raw is Array and raw.size() >= 3:
		return [float(raw[0]), float(raw[1]), float(raw[2])]
	return [fallback.x, fallback.y, fallback.z]

static func array_to_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	var values := _vec3_array(raw, fallback)
	return Vector3(values[0], values[1], values[2])


# --- Orientation contract -----------------------------------------------------
# Blender characters are authored facing -Y, which the glTF exporter maps to
# +Z in Godot. Evidence in starboy.glb: lens and mouth sit at positive Z,
# the backpack at negative Z. The gameplay root convention is the Godot
# standard: a root at yaw zero faces -Z, and facing_yaw() returns that yaw.
# GLB children therefore carry a PI child yaw so the visual face, the root
# forward, the velocity and the aim all agree. The monster is the exception
# by design: its root convention is +Z (weak points, jaw and core at +Z,
# tail at -Z), so its model child yaw is zero.
