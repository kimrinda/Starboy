class_name PlayerController
extends Node3D

const ActorKit := preload("res://factories/actor_factory.gd")
const City := preload("res://world/city/city_builder.gd")

var audio_manager: Node
var effect_manager: Node
var hud_controller: Node
var player_state: Node
var game_state: Node
var weapon_manager: Node
var monster_controller: Node
var monster_destruction: Node
var event_bus: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	hud_controller = dependencies["hud"]
	player_state = dependencies["player_state"]
	game_state = dependencies["state"]
	weapon_manager = dependencies.get("weapons")
	monster_controller = dependencies.get("monster")
	monster_destruction = dependencies.get("monster_destruction")
	event_bus = dependencies.get("events")


func _build_player() -> void:
	player_state.player = CharacterBody3D.new()
	player_state.player.position = City.PLAYER_SPAWN
	# Curb bevels and plaza steps are shallow ramps. A 46 degree
	# floor angle climbs them as floor, and 0.25 snap keeps the
	# capsule glued stepping down off a curb or path edge. The
	# capsule origin then rests at the real collider height:
	# asphalt, sidewalk, curb and plaza tops all differ now.
	player_state.player.floor_max_angle = deg_to_rad(46.0)
	player_state.player.floor_snap_length = 0.25
	player_state.player.floor_block_on_wall = true
	player_state.player.safe_margin = 0.04
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.52
	shape.shape = capsule
	shape.position.y = 0.80
	player_state.player.add_child(shape)
	add_child(player_state.player)
	player_state.player_parts = ActorFactory.build_player(player_state.player)
	player_state.camera_rig = Node3D.new()
	# Camera is authored every render frame in _update_camera.
	# Physics interpolation on the rig or camera would lag and swim
	# behind the manually smoothed transform.
	player_state.camera_rig.physics_interpolation_mode = \
		Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(player_state.camera_rig)
	player_state.camera = Camera3D.new()
	player_state.camera.physics_interpolation_mode = \
		Node.PHYSICS_INTERPOLATION_MODE_OFF
	player_state.camera.fov = 68.0
	player_state.camera.near = 0.08
	player_state.camera.far = 520.0
	player_state.camera_rig.add_child(player_state.camera)

func _hurt_player(amount: float, from: Vector3) -> void:
	if game_state.game_over or game_state.state != "playing":
		return
	if player_state.respawn_timer > 0.0 or player_state.invuln_timer > 0.0:
		return
	# Dashing through a hit halves it. Timing the dash is a skill, standing
	# in the smash is not.
	if player_state.dash_timer > 0.0:
		amount *= 0.5
	player_state.player_hp -= amount
	player_state.hurt_timer = 0.45
	player_state.invuln_timer = 0.65
	player_state.regen_delay = 6.0
	effect_manager.add_shake(0.4)
	audio_manager.play_sound("hit", -6.0, 1.3)
	var push = player_state.player.global_position - from
	push.y = 0.0
	if push.length() > 0.1:
		# Knockback as velocity, not a teleport into a wall.
		player_state.horizontal_velocity += push.normalized() * 9.0
		player_state.player.position += push.normalized() * 0.35
	if player_state.player_hp <= 0.0:
		_die()

## Death is downtime with teeth: four seconds out, score and reserve ammo
## taxed, one upgrade tier lost, and the monster advances and smashes
## while nobody is shooting at it. Checkpoint restores are for the city,
## not for personal deaths, so this penalty always applies.
func _die() -> void:
	player_state.deaths += 1
	game_state.deaths = player_state.deaths
	player_state.respawn_timer = 4.0
	player_state.player_hp = 0.0
	player_state.velocity_y = 0.0
	game_state.score = int(float(game_state.score) * 0.85)
	if weapon_manager != null:
		weapon_manager.apply_death_penalty()
	if monster_destruction != null \
			and monster_destruction.has_method("monster_advance_tick"):
		monster_destruction.monster_advance_tick()
	audio_manager.play_sound("roar", -6.0, 0.8)
	effect_manager.add_shake(0.7)
	hud_controller.show_message(
		"Starboy is down. The monster is smashing the avenue.", 3.4)
	if event_bus != null:
		event_bus.player_died.emit(player_state.deaths)
		event_bus.score_changed.emit(game_state.score)

func _update_respawn(delta: float) -> void:
	player_state.invuln_timer = maxf(player_state.invuln_timer - delta, 0.0)
	if player_state.respawn_timer <= 0.0:
		return
	player_state.respawn_timer -= delta
	if player_state.respawn_timer <= 0.0:
		player_state.player_hp = player_state.max_hp
		player_state.player.position = City.PLAYER_SPAWN
		player_state.velocity_y = 0.0
		player_state.invuln_timer = 2.0
		player_state.regen_delay = 0.0
		hud_controller.show_message("Back at the plaza. Keep fighting!", 2.2)
		if event_bus != null:
			event_bus.player_respawned.emit()
