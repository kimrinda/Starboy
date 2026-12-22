class_name PlayerState
extends Node

var player: CharacterBody3D
var player_parts: Dictionary = {}
var camera_rig: Node3D
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.16
var player_hp := 100.0
var max_hp := 100.0
var velocity_y := 0.0
var dash_timer := 0.0
var dash_cooldown := 0.0
var dash_direction := Vector3.ZERO
var run_phase := 0.0
var aiming := false
var shoot_timer := 0.0
var hurt_timer := 0.0
var last_input := Vector2.ZERO
var horizontal_velocity := Vector3.ZERO
var actual_velocity := Vector3.ZERO
var ground_speed := 0.0
var locomotion_clip := "Idle"
var landing_timer := 0.0
var was_on_floor := true
# 0.4.0 risk state. Respawn downtime is when the monster eats the city,
# invulnerability stops one smash from chaining into a death spiral, and
# regeneration only starts after a clean break from damage.
var respawn_timer := 0.0
var invuln_timer := 0.0
var regen_delay := 0.0
var deaths := 0

func reset_run_state() -> void:
	player_hp = 100.0
	max_hp = 100.0
	respawn_timer = 0.0
	invuln_timer = 0.0
	regen_delay = 0.0
	deaths = 0
	hurt_timer = 0.0
	dash_timer = 0.0
	dash_cooldown = 0.0
	horizontal_velocity = Vector3.ZERO
	actual_velocity = Vector3.ZERO
	ground_speed = 0.0
	locomotion_clip = "Idle"
	landing_timer = 0.0

func capture_state() -> Dictionary:
	return {
		"player_hp": player_hp, "max_hp": max_hp, "deaths": deaths,
		"cam_yaw": cam_yaw, "cam_pitch": cam_pitch,
		"position": [player.position.x, player.position.y, player.position.z]
			if player != null else [0.0, 0.2, 64.0],
	}

func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	max_hp = clampf(float(data.get("max_hp", 100.0)), 50.0, 250.0)
	player_hp = clampf(float(data.get("player_hp", max_hp)), 1.0, max_hp)
	deaths = int(data.get("deaths", deaths))
	cam_yaw = float(data.get("cam_yaw", cam_yaw))
	cam_pitch = float(data.get("cam_pitch", cam_pitch))
	respawn_timer = 0.0
	invuln_timer = 1.5
	horizontal_velocity = Vector3.ZERO
	actual_velocity = Vector3.ZERO
	ground_speed = 0.0
	locomotion_clip = "Idle"
	var pos: Array = data.get("position", [])
	if player != null and pos.size() >= 3:
		player.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
