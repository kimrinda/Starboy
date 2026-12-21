class_name PlayerController
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")
const City := preload("res://world/city/city_builder.gd")

var audio_manager: Node
var effect_manager: Node
var hud_controller: Node
var player_state: Node
var game_state: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	hud_controller = dependencies["hud"]
	player_state = dependencies["player_state"]
	game_state = dependencies["state"]


func _build_player() -> void:
	player_state.player = CharacterBody3D.new()
	player_state.player.position = City.PLAYER_SPAWN
	player_state.player.floor_snap_length = 0.4
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.35
	shape.shape = capsule
	shape.position.y = 0.72
	player_state.player.add_child(shape)
	add_child(player_state.player)
	player_state.player_parts = ActorFactory.build_player(player_state.player)
	player_state.camera_rig = Node3D.new()
	add_child(player_state.camera_rig)
	player_state.camera = Camera3D.new()
	player_state.camera.fov = 68.0
	player_state.camera.near = 0.08
	player_state.camera.far = 520.0
	player_state.camera_rig.add_child(player_state.camera)

func _hurt_player(amount: float, from: Vector3) -> void:
	if game_state.game_over or game_state.state != "playing":
		return
	player_state.player_hp -= amount
	player_state.hurt_timer = 0.45
	effect_manager.add_shake(0.4)
	audio_manager.play_sound("hit", -6.0, 1.3)
	var push = player_state.player.global_position - from
	push.y = 0.0
	if push.length() > 0.1:
		player_state.player.position += push.normalized() * 2.2
	if player_state.player_hp <= 0.0:
		player_state.player_hp = 100.0
		player_state.player.position = City.PLAYER_SPAWN
		player_state.velocity_y = 0.0
		hud_controller.show_message("Starboy is down and back at the plaza. Keep fighting!", 2.6)


# --- Monster -----------------------------------------------------------------------
