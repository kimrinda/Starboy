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
		player_state.horizontal_velocity = Vector3.ZERO
		player_state.actual_velocity = Vector3.ZERO
		player_state.ground_speed = 0.0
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
	var target_horizontal := wish * PLAYER_SPEED * speed_scale * float(game_state.build_modifiers.get("move_speed", 1.0))
	var accel_rate := 34.0
	if player_state.dash_timer > 0.0:
		player_state.dash_timer -= delta
		target_horizontal = player_state.dash_direction * 19.0
		accel_rate = 120.0
	elif wish.length() < 0.05:
		# Braking is firmer than starting, so released input plants the
		# feet and settles to Idle instead of skating or cycling.
		accel_rate = 46.0
	elif not player_state.player.is_on_floor():
		accel_rate = 11.0
	elif player_state.horizontal_velocity.length() > 1.0 and \
			player_state.horizontal_velocity.normalized().dot(wish.normalized()) < -0.35:
		accel_rate = 52.0
	player_state.horizontal_velocity = MovementRules.accelerate_horizontal(
		player_state.horizontal_velocity, target_horizontal, accel_rate, delta)
	var horizontal: Vector3 = player_state.horizontal_velocity
	var position_before: Vector3 = player_state.player.position
	var was_on_floor: bool = player_state.player.is_on_floor()
	player_state.player.velocity = Vector3(horizontal.x, player_state.velocity_y, horizontal.z)
	player_state.player.move_and_slide()
	_apply_actor_collision()
	# Animation reads displacement after collision. Pressing into a
	# wall, car, tree or monster leg therefore stops the legs even
	# while the input is still held.
	var displacement: Vector3 = player_state.player.position - position_before
	player_state.actual_velocity = displacement / maxf(delta, 0.001)
	player_state.actual_velocity.y = 0.0
	if player_state.actual_velocity.length() > 22.0:
		player_state.actual_velocity = player_state.actual_velocity.limit_length(22.0)
	player_state.ground_speed = player_state.actual_velocity.length()
	if not was_on_floor and player_state.player.is_on_floor():
		player_state.landing_timer = 0.22
	player_state.was_on_floor = player_state.player.is_on_floor()
	player_state.landing_timer = maxf(player_state.landing_timer - delta, 0.0)
	player_state.player.position.x = clampf(player_state.player.position.x, -46.0, 46.0)
	player_state.player.position.z = clampf(player_state.player.position.z, -166.0, 166.0)
	if player_state.player.position.y < -4.0:
		player_state.player.position = City.PLAYER_SPAWN
		player_state.velocity_y = 0.0
	# Facing: aim and shooting face the crosshair, free movement faces the
	# move direction, standing still keeps the last facing.
	var speed: float = player_state.ground_speed
	player_state.shoot_timer = maxf(player_state.shoot_timer - delta, 0.0)
	player_state.hurt_timer = maxf(player_state.hurt_timer - delta, 0.0)
	var face_dir := Vector3.ZERO
	if player_state.aiming or player_state.shoot_timer > 0.0:
		face_dir = forward
	elif speed > 0.5:
		face_dir = player_state.actual_velocity.normalized()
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
			and monster_controller.monster_state != "dead":
		# Capsules on the real thigh, shin and foot segments. The old
		# single root circle let the hero pass through visible legs
		# outside it and blocked the legal gap between the legs.
		var segments: Array = monster_controller.leg_segments()
		for segment in monster_controller.body_segments():
			if String(segment["name"]).begins_with("tail"):
				segments.append(segment)
		for pass_index in 3:
			var moved := false
			for segment in segments:
				var a: Vector3 = segment["a"]
				var b: Vector3 = segment["b"]
				var radius := float(segment["radius"])
				# Only segments that overlap the hero capsule height
				# block. A raised foot can pass overhead, a planted
				# shin cannot be walked through.
				if maxf(a.y, b.y) + radius < pos.y + 0.15:
					continue
				if minf(a.y, b.y) - radius > pos.y + 1.65:
					continue
				var push := MonsterContactRules.capsule_push_xz(
					pos, 0.36, a, b, radius)
				if push.length() > 0.001:
					pos += push
					moved = true
			if not moved:
				break
		pos.x = clampf(pos.x, -46.0, 46.0)
		pos.z = clampf(pos.z, -166.0, 166.0)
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
		var local_vel := MovementRules.local_velocity(
			player_state.actual_velocity, player_state.player.rotation.y)
		var clip := MovementRules.lower_locomotion_clip(player_state.aiming,
			local_vel, not player_state.player.is_on_floor(),
			player_state.dash_timer > 0.0, player_state.locomotion_clip)
		if player_state.landing_timer > 0.0 and speed < 1.2:
			clip = "Landing"
		if player_state.hurt_timer > 0.0:
			clip = "Hurt"
		player_state.locomotion_clip = clip
		player_state.player_parts["grounded"] = player_state.player.is_on_floor()
		var authored_speed := 4.6 if clip == "Run" else 2.2
		ActorFactory.play_clip(player_state.player_parts, clip,
			clampf(speed / authored_speed, 0.62, 1.55) if speed > 0.25 else 1.0)
		# Upper body stays alive on its own layer: Aim, Shoot, Reload
		# and Equip never freeze or replace the legs.
		var overlay := MovementRules.upper_overlay_clip(player_state.aiming,
			player_state.shoot_timer > 0.0,
			float(weapon_manager.get("reload_timer")) > 0.0,
			float(weapon_manager.get("equip_timer")) > 0.0)
		if overlay != "":
			ActorFactory.play_upper(player_state.player_parts, overlay,
				1.15 if overlay == "Shoot" else 1.0, 0.30)
		else:
			ActorFactory.clear_upper(player_state.player_parts)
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
	# Camera collision: clamp the smoothed rig position along the
	# pivot ray so the camera stops before building facades, cars and
	# street props (all on physics layer 1) instead of entering them
	# at tight angles. Clamping after the lerp also covers the
	# transition path, and storing the clamped position lets the rig
	# ease back out once the wall is gone.
	var rig_position: Vector3 = player_state.camera_rig.global_position
	if rig_position.distance_squared_to(pivot) > 0.0001:
		var query := PhysicsRayQueryParameters3D.create(pivot,
			rig_position, 1)
		query.exclude = [player_state.player.get_rid()]
		var hit: Dictionary = player_state.player.get_world_3d() \
			.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			player_state.camera_rig.global_position = \
				MovementRules.camera_position_before_hit(pivot,
					rig_position, hit["position"], true)
	player_state.camera.global_position = player_state.camera_rig.global_position
	var look_target = pivot + MovementRules.aim_direction(player_state.cam_yaw, player_state.cam_pitch) * 24.0 \
		+ right * shoulder
	effect_manager.shake_trauma = maxf(effect_manager.shake_trauma - delta * 1.7, 0.0)
	if effect_manager.shake_trauma > 0.001:
		var amount = effect_manager.shake_trauma * effect_manager.shake_trauma * 0.55
		look_target += Vector3(game_state.rng.randf_range(-amount, amount),
			game_state.rng.randf_range(-amount, amount), 0.0)
	player_state.camera.look_at(look_target, Vector3.UP)
