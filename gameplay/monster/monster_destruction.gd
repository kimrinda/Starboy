class_name MonsterDestruction
extends Node

var audio_manager: Node
var destruction_manager: Node
var effect_manager: Node
var monster_controller: Node
var player_controller: Node
var player_state: Node
var destruction_registry: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	effect_manager = dependencies["effects"]
	monster_controller = dependencies["monster"]
	player_controller = dependencies["player"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]


func _monster_smash() -> void:
	if monster_controller.monster_target.is_empty():
		return
	var target_pos = destruction_manager._entry_position(monster_controller.monster_target)
	var smash_point := Vector3(target_pos.x, 1.0, target_pos.z)
	audio_manager.play_sound("stomp", -1.0, 0.75)
	audio_manager.play_sound("crumble", -5.0)
	effect_manager.burst_kind("dust", smash_point + Vector3(0, 2.5, 0))
	effect_manager.burst_kind("sparks", smash_point + Vector3(0, 1.5, 0))
	effect_manager._spawn_effect("shockwave", smash_point, Color(0.8, 0.72, 0.6), 9.0, 0.55)
	effect_manager._flash(smash_point + Vector3(0, 3, 0), Color(1.0, 0.7, 0.4), 2.2)
	var player_dist = player_state.player.global_position.distance_to(smash_point)
	effect_manager.add_shake(clampf(0.85 - player_dist * 0.01, 0.15, 0.8))
	if player_dist < 10.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(14.0, smash_point)
	var kind := String(monster_controller.monster_target["kind"])
	var main_fraction := 0.42 if kind == "building" else 0.6
	destruction_manager._damage_entry(monster_controller.monster_target, main_fraction, monster_controller.monster_root.position, true)
	# The blast of rubble hurts everything nearby.
	for entry in destruction_registry.destructibles:
		if entry == monster_controller.monster_target or float(entry["damage"]) >= 1.0:
			continue
		var pos = destruction_manager._entry_position(entry)
		var dist := Vector2(pos.x - smash_point.x, pos.z - smash_point.z).length()
		if dist < 13.0:
			var fraction := lerpf(0.34, 0.05, dist / 13.0)
			if String(entry["kind"]) == "building":
				fraction *= 0.45
			destruction_manager._damage_entry(entry, fraction, smash_point, true)
	if float(monster_controller.monster_target.get("damage", 0.0)) > 0.92:
		monster_controller.monster_target = {}

func _monster_step() -> void:
	var side := Vector3(cos(monster_controller.monster_root.rotation.y), 0.0,
		-sin(monster_controller.monster_root.rotation.y))
	var foot = monster_controller.monster_root.global_position + side * 2.6 * monster_controller.last_step_sign \
		+ Vector3(sin(monster_controller.monster_root.rotation.y), 0, cos(monster_controller.monster_root.rotation.y)) * 1.5
	foot.y = 0.4
	effect_manager.burst_kind("dust", foot)
	effect_manager._spawn_effect("shockwave", foot, Color(0.75, 0.7, 0.62), 4.5, 0.5)
	var dist = player_state.player.global_position.distance_to(monster_controller.monster_root.global_position)
	audio_manager.play_sound("stomp", clampf(-16.0 + 26.0 / maxf(dist, 4.0), -16.0, -3.0))
	effect_manager.add_shake(clampf(0.5 - dist * 0.008, 0.0, 0.45))
	if dist < 11.0 and player_state.player.is_on_floor():
		player_controller._hurt_player(9.0, monster_controller.monster_root.global_position)
	# Footfalls crack the road and endanger anything underfoot.
	for entry in destruction_registry.destructibles:
		if float(entry["damage"]) >= 1.0:
			continue
		var pos = destruction_manager._entry_position(entry)
		var flat_dist := Vector2(pos.x - foot.x, pos.z - foot.z).length()
		match String(entry["kind"]):
			"road":
				if flat_dist < 11.0:
					destruction_manager._damage_entry(entry, 0.045, foot, true)
			"tree", "car":
				if flat_dist < 4.5:
					destruction_manager._damage_entry(entry, 0.5, foot, true)
			"npc":
				if flat_dist < 4.0:
					destruction_manager._damage_entry(entry, 0.85, foot, true)
