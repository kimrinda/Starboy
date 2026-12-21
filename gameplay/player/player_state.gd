class_name PlayerState
extends Node

var player: CharacterBody3D
var player_parts: Dictionary = {}
var camera_rig: Node3D
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.16
var player_hp := 100.0
var velocity_y := 0.0
var dash_timer := 0.0
var dash_cooldown := 0.0
var dash_direction := Vector3.ZERO
var run_phase := 0.0
var aiming := false
var shoot_timer := 0.0
var hurt_timer := 0.0
var last_input := Vector2.ZERO

