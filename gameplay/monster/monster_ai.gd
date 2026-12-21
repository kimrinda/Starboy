class_name MonsterAI
extends Node

const ActorKit := preload("res://factories/actor_factory.gd")

var audio_manager: Node
var destruction_manager: Node
var hud_controller: Node
var monster_controller: Node
var monster_combat: Node
var monster_destruction: Node
var player_controller: Node
var player_state: Node
var destruction_registry: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	destruction_manager = dependencies["destruction"]
	hud_controller = dependencies["hud"]
	monster_controller = dependencies["monster"]
	monster_combat = dependencies["monster_combat"]
	monster_destruction = dependencies["monster_destruction"]
	player_controller = dependencies["player"]
	player_state = dependencies["player_state"]
	destruction_registry = dependencies["registry"]
	game_state = dependencies["state"]


func _pick_monster_target() -> void:
	var best: Dictionary = {}
	var best_score := 1e9
	for entry in destruction_registry.destructibles:
		var kind := String(entry["kind"])
		if kind == "npc" or float(entry["damage"]) > 0.92:
			continue
		var pos = destruction_manager._entry_position(entry)
		var dist = monster_controller.monster_root.position.distance_to(pos)
		# Prefer targets near the avenue path ahead, buildings first.
		var score = dist
		if kind == "building":
			score -= 26.0
		elif kind == "car":
			score -= 8.0
		elif kind == "tree":
			score -= 4.0
		score += game_state.rng.randf_range(0.0, 14.0)
		if score < best_score:
			best_score = score
			best = entry
	monster_controller.monster_target = best

func _monster_attack_point(entry: Dictionary) -> Vector3:
	var pos = destruction_manager._entry_position(entry)
	return Vector3(clampf(pos.x, -8.5, 8.5), 0.0, pos.z)

func _update_monster(delta: float) -> void:
	if monster_controller.monster_state == "dead":
		monster_controller.death_timer += delta
		if monster_controller.monster.get("glb", false):
			ActorFactory.play_clip(monster_controller.monster, "Death", 0.8)
		monster_controller.monster_root.rotation.x = lerpf(monster_controller.monster_root.rotation.x, -1.25,
			1.0 - exp(-1.6 * delta))
		monster_controller.monster_root.position.y = lerpf(monster_controller.monster_root.position.y, -2.0,
			1.0 - exp(-1.2 * delta))
		return
	monster_controller.monster_hurt_timer = maxf(monster_controller.monster_hurt_timer - delta, 0.0)
	monster_controller.attack_timer = maxf(monster_controller.attack_timer - delta, 0.0)
	monster_controller.limp_timer = maxf(monster_controller.limp_timer - delta, 0.0)
	monster_controller.head_flinch_timer = maxf(monster_controller.head_flinch_timer - delta, 0.0)
	monster_controller.bite_timer = maxf(monster_controller.bite_timer - delta, 0.0)
	monster_controller.roar_cooldown = maxf(monster_controller.roar_cooldown - delta, 0.0)
	# Bite and swipe hooks: a hero standing in front of the jaws or arms
	# gets snapped at, with the Attack clip driving the motion.
	if game_state.state == "playing" and monster_controller.monster_state == "walk" and monster_controller.bite_timer <= 0.0:
		var to_player = player_state.player.global_position - monster_controller.monster_root.position
		to_player.y = 0.0
		var facing := MovementRules.monster_forward(monster_controller.monster_root.rotation.y)
		if to_player.length() < 13.0 and to_player.length() > 0.1 \
				and facing.dot(to_player.normalized()) > 0.55:
			monster_controller.bite_timer = 2.6
			monster_controller.attack_timer = 0.9
			audio_manager.play_sound("roar", -8.0, 1.35)
			if to_player.length() < 9.5:
				player_controller._hurt_player(12.0, monster_controller.monster_root.position)
	var core_pulse := 1.0 + sin(game_state.elapsed * 5.0) * 0.08
	var core: Node3D = monster_controller.monster["core"]
	core.scale = Vector3.ONE * (1.3 if monster_controller.monster_state == "kneel" else 0.55) * core_pulse
	for knee_name in ["knee_left", "knee_right"]:
		var knee: Node3D = monster_controller.monster[knee_name]
		knee.scale = Vector3.ONE * (1.0 + sin(game_state.elapsed * 4.0) * 0.07)
	if monster_controller.monster_state == "kneel":
		monster_controller.kneel_timer -= delta
		monster_controller._pose_monster(delta, true)
		if monster_controller.kneel_timer <= 0.0:
			monster_controller.monster_state = "walk"
			monster_controller._update_core_visual()
			monster_combat._monster_roar(0.7, "rise")
			hud_controller.show_message("It is back on its feet. Break its knees again!", 2.6)
		return
	if game_state.state != "playing":
		monster_controller._pose_monster(delta, false)
		return
	monster_controller.monster_target_timer -= delta
	if monster_controller.monster_target.is_empty() or float(monster_controller.monster_target.get("damage", 1.0)) > 0.92 \
			or monster_controller.monster_target_timer <= 0.0:
		_pick_monster_target()
		monster_controller.monster_target_timer = 6.0
	monster_controller.smash_timer -= delta
	var move_dir := Vector3(0, 0, monster_controller.monster_direction)
	var in_range := false
	if not monster_controller.monster_target.is_empty():
		var attack_point := _monster_attack_point(monster_controller.monster_target)
		var to_point = attack_point - monster_controller.monster_root.position
		to_point.y = 0.0
		var reach := 8.0 if String(monster_controller.monster_target["kind"]) == "building" else 5.5
		if to_point.length() <= reach:
			in_range = true
			var target_pos = destruction_manager._entry_position(monster_controller.monster_target)
			var face = target_pos - monster_controller.monster_root.position
			face.y = 0.0
			if face.length() > 0.5:
				monster_controller.monster_root.rotation.y = lerp_angle(monster_controller.monster_root.rotation.y,
					atan2(face.x, face.z), 1.0 - exp(-3.0 * delta))
		else:
			move_dir = to_point.normalized()
	if in_range:
		if monster_controller.smash_timer <= 0.0 and not game_state.game_over:
			monster_controller.smash_timer = game_state.rng.randf_range(1.5, 2.0)
			monster_controller.smash_anim = 1.0
			monster_controller.attack_timer = 0.9
			monster_destruction._monster_smash()
	else:
		var speed_scale := 0.52 if monster_controller.limp_timer > 0.0 else 1.0
		monster_controller.monster_root.position += move_dir * MonsterCombatRules.MONSTER_SPEED * speed_scale * delta
		monster_controller.monster_root.position.x = clampf(monster_controller.monster_root.position.x, -10.5, 10.5)
		monster_controller.monster_root.position.z = clampf(monster_controller.monster_root.position.z, -160.0, 160.0)
		if absf(monster_controller.monster_root.position.z) > 158.0:
			monster_controller.monster_direction = -signf(monster_controller.monster_root.position.z)
			monster_controller.monster_target = {}
		monster_controller.monster_root.rotation.y = lerp_angle(monster_controller.monster_root.rotation.y,
			atan2(move_dir.x, move_dir.z), 1.0 - exp(-2.6 * delta))
		monster_controller.walk_phase += delta * (0.85 if monster_controller.limp_timer > 0.0 else 1.55)
		var step_sign := signf(sin(monster_controller.walk_phase))
		if step_sign != monster_controller.last_step_sign:
			monster_controller.last_step_sign = step_sign
			monster_destruction._monster_step()
	monster_controller._pose_monster(delta, false)
	monster_controller.smash_anim = maxf(monster_controller.smash_anim - delta * 1.4, 0.0)
