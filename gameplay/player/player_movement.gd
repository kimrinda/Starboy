class_name PlayerMovement
extends Node

const ActorKit := preload("res://factories/actor_factory.gd")
const City := preload("res://world/city/city_builder.gd")

const PLAYER_SPEED := 6.2
const PLAYER_GRAVITY := 23.0
const MOUSE_SENSITIVITY := 0.0026
var audio_manager: Node
var effect_manager: Node
var player_state: Node
var game_state: Node
var touch_controller: Node
var weapon_manager: Node
var monster_controller: Node
var npc_controller: Node

func setup(dependencies: Dictionary) -> void:
	audio_manager = dependencies["audio"]
	effect_manager = dependencies["effects"]
	player_state = dependencies["player_state"]
	game_state = dependencies["state"]
	touch_controller = dependencies["touch"]
	weapon_manager = dependencies["weapons"]
	monster_controller = dependencies.get("monster")
	npc_controller = dependencies.get("npc")


func _move_input() -> Vector2:
	var input := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input.y += 1.0
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if joy.length() > 0.18:
		input = joy
	if touch_controller.joystick_vector.length() > 0.08:
		input = touch_controller.joystick_vector
	return input.limit_length(1.0)

func _update_player(delta: float) -> void:
	if player_state.respawn_timer > 0.0:
		# Down time: no input, no regen, camera stays where it fell.
		player_state.last_input = Vector2.ZERO
		player_state.hurt_timer = maxf(player_state.hurt_timer - delta, 0.0)
		_animate_player(0.0, delta)
		return
	var input := _move_input()
	player_state.last_input = input
	var forward := MovementRules.camera_forward(player_state.cam_yaw)
	var wish := MovementRules.wish_direction(input, player_state.cam_yaw)
	player_state.aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or touch_controller.touch_aim \
		or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.35
	player_state.dash_cooldown = maxf(player_state.dash_cooldown - delta, 0.0)
	var wants_dash = Input.is_key_pressed(KEY_SHIFT) or touch_controller.touch_dash \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_X)
	touch_controller.touch_dash = false
	if wants_dash and player_state.dash_cooldown <= 0.0 and player_state.dash_timer <= 0.0:
		player_state.dash_timer = 0.2
		player_state.dash_cooldown = 1.1 * float(game_state.build_modifiers.get("dash_cooldown", 1.0))
		player_state.dash_direction = wish if wish.length() > 0.1 else forward
		player_state.player.rotation.y = MovementRules.facing_yaw(player_state.dash_direction)
		audio_manager.play_sound("dash", -8.0)
		effect_manager.burst_kind("dust", player_state.player.global_position + Vector3(0, 0.4, 0))
	if player_state.player.is_on_floor():
		player_state.velocity_y = -1.0
		if Input.is_key_pressed(KEY_SPACE) or touch_controller.touch_jump \
				or Input.is_joy_button_pressed(0, JOY_BUTTON_A):
			player_state.velocity_y = 8.6
			audio_manager.play_sound("jump", -12.0)
	else:
		player_state.velocity_y -= PLAYER_GRAVITY * delta
	touch_controller.touch_jump = false
	var speed_scale := 0.62 if player_state.aiming else 1.0
	var horizontal := wish * PLAYER_SPEED * speed_scale * float(game_state.build_modifiers.get("move_speed", 1.0))
	if player_state.dash_timer > 0.0:
		player_state.dash_timer -= delta
		horizontal = player_state.dash_direction * 19.0
	player_state.player.velocity = Vector3(horizontal.x, player_state.velocity_y, horizontal.z)
	player_state.player.move_and_slide()
	_apply_actor_collision()
	player_state.player.position.x = clampf(player_state.player.position.x, -46.0, 46.0)
	player_state.player.position.z = clampf(player_state.player.position.z, -166.0, 166.0)
	if player_state.player.position.y < -4.0:
		player_state.player.position = City.PLAYER_SPAWN
		player_state.velocity_y = 0.0
	# Facing: aim and shooting face the crosshair, free movement faces the
	# move direction, standing still keeps the last facing.
	var speed := horizontal.length()
	player_state.shoot_timer = maxf(player_state.shoot_timer - delta, 0.0)
	player_state.hurt_timer = maxf(player_state.hurt_timer - delta, 0.0)
	var face_dir := Vector3.ZERO
	if player_state.aiming or player_state.shoot_timer > 0.0:
		face_dir = forward
	elif speed > 0.5:
		face_dir = wish.normalized()
	if face_dir.length() > 0.1:
		var target_yaw := MovementRules.facing_yaw(face_dir)
		var turn_rate := 22.0 if player_state.aiming else 14.0
		player_state.player.rotation.y = lerp_angle(player_state.player.rotation.y, target_yaw,
			1.0 - exp(-turn_rate * delta))
	player_state.run_phase += delta * (2.0 + speed * 1.55)
	_animate_player(speed, delta)
	player_state.regen_delay = maxf(player_state.regen_delay - delta, 0.0)
	if player_state.regen_delay <= 0.0:
		player_state.player_hp = minf(player_state.player_hp + delta * 3.0,
			player_state.max_hp)

func _apply_actor_collision() -> void:
	var pos: Vector3 = player_state.player.position
	if monster_controller != null and monster_controller.monster_root != null \
			and monster_controller.monster_state != "dead" and pos.y < 9.0:
		var monster_pos: Vector3 = monster_controller.monster_root.position
		var away := Vector2(pos.x - monster_pos.x, pos.z - monster_pos.z)
		var min_dist := 4.35
		if away.length() < min_dist:
			if away.length() < 0.01:
				away = Vector2(0.0, 1.0)
			away = away.normalized() * min_dist
			pos.x = monster_pos.x + away.x
			pos.z = monster_pos.z + away.y
	if npc_controller != null:
		for npc in npc_controller.npcs:
			if String(npc.get("state", "")) in ["fallen", "escaped", "rescued", "inside"]:
				continue
			var root: Node3D = npc.get("root", null)
			if root == null or not root.visible:
				continue
			var away := Vector2(pos.x - root.position.x, pos.z - root.position.z)
			var min_dist := 0.72
			if away.length() < min_dist:
				if away.length() < 0.01:
					away = Vector2(0.0, 1.0)
				away = away.normalized() * min_dist
				pos.x = root.position.x + away.x
				pos.z = root.position.z + away.y
	player_state.player.position = pos


func _animate_player(speed: float, delta: float) -> void:
	weapon_manager.holder_dip = maxf(weapon_manager.holder_dip - delta * 3.2, 0.0)
	var holder: Node3D = player_state.player_parts["weapon_holder"]
	holder.position.y = 1.02 - weapon_manager.holder_dip * 0.35 + (0.16 if player_state.aiming else 0.0)
	holder.rotation.x = weapon_manager.holder_dip * 0.7
	if weapon_manager.sword_swing > 0.0:
		weapon_manager.sword_swing = maxf(weapon_manager.sword_swing - delta * 3.4, 0.0)
		var t = 1.0 - weapon_manager.sword_swing
		holder.rotation.z = lerpf(1.5, -1.4, t)
		holder.rotation.y = lerpf(-0.7, 0.7, t)
	else:
		holder.rotation.z = 0.0
		holder.rotation.y = 0.0
	if player_state.player_parts.get("glb", false):
		var clip := MovementRules.locomotion_clip(player_state.aiming, player_state.last_input, speed,
			not player_state.player.is_on_floor(), player_state.dash_timer > 0.0, player_state.shoot_timer > 0.0)
		if player_state.hurt_timer > 0.0:
			clip = "Hurt"
		ActorFactory.play_clip(player_state.player_parts, clip,
			clampf(speed / 4.0, 0.65, 1.65))
		return
	var swing := sin(player_state.run_phase) * clampf(speed / PLAYER_SPEED, 0.0, 1.0) * 0.85
	var leg_left: Node3D = player_state.player_parts["leg_left"]
	var leg_right: Node3D = player_state.player_parts["leg_right"]
	var arm_left: Node3D = player_state.player_parts["arm_left"]
	var arm_right: Node3D = player_state.player_parts["arm_right"]
	# Procedural strafe and backpedal read through leg spread and swing.
	var strafe := 0.0
	if player_state.aiming and absf(player_state.last_input.x) > 0.45:
		strafe = signf(player_state.last_input.x) * 0.5
	leg_left.rotation.x = swing
	leg_right.rotation.x = -swing
	leg_left.rotation.z = strafe * 0.6
	leg_right.rotation.z = strafe * 0.6
	arm_left.rotation.x = -swing * 0.8
	if player_state.aiming or weapon_manager.fire_cooldown > 0.0 or player_state.shoot_timer > 0.0:
		arm_right.rotation.x = lerpf(arm_right.rotation.x, -1.45,
			1.0 - exp(-18.0 * delta))
	else:
		arm_right.rotation.x = swing * 0.8
	if not player_state.player.is_on_floor():
		leg_left.rotation.x = -0.55
		leg_right.rotation.x = 0.35
		arm_left.rotation.x = -2.4
	var visual: Node3D = player_state.player_parts["root"]
	visual.position.y = absf(cos(player_state.run_phase)) * 0.05 * clampf(speed / PLAYER_SPEED, 0.0, 1.0)

func _update_camera(delta: float) -> void:
	var weapon := WeaponData.weapon(weapon_manager.weapon_index)
	var target_fov := float(weapon["zoom_fov"]) if player_state.aiming else 68.0
	if player_state.dash_timer > 0.0:
		target_fov += 7.0
	player_state.camera.fov = lerpf(player_state.camera.fov, target_fov, 1.0 - exp(-10.0 * delta))
	var distance := 3.9 if player_state.aiming else 5.7
	var shoulder := 0.92 if player_state.aiming else 0.48
	var pivot = player_state.player.global_position + Vector3(0, 1.58, 0)
	var back := Vector3(sin(player_state.cam_yaw) * cos(player_state.cam_pitch), -sin(player_state.cam_pitch),
		cos(player_state.cam_yaw) * cos(player_state.cam_pitch))
	var right := MovementRules.camera_right(player_state.cam_yaw)
	var desired = pivot + back * distance + right * shoulder
	desired.y = maxf(desired.y, 0.55)
	player_state.camera_rig.global_position = player_state.camera_rig.global_position.lerp(desired,
		1.0 - exp(-22.0 * delta)) if player_state.camera_rig.global_position != Vector3.ZERO else desired
	player_state.camera.global_position = player_state.camera_rig.global_position
	var look_target = pivot + MovementRules.aim_direction(player_state.cam_yaw, player_state.cam_pitch) * 24.0 \
		+ right * shoulder
	effect_manager.shake_trauma = maxf(effect_manager.shake_trauma - delta * 1.7, 0.0)
	if effect_manager.shake_trauma > 0.001:
		var amount = effect_manager.shake_trauma * effect_manager.shake_trauma * 0.55
		look_target += Vector3(game_state.rng.randf_range(-amount, amount),
			game_state.rng.randf_range(-amount, amount), 0.0)
	player_state.camera.look_at(look_target, Vector3.UP)
