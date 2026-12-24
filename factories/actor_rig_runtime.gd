class_name ActorRigRuntime
extends Node3D
## Per actor runtime layer that runs after the AnimationTree each frame.
## It adds spring secondary motion to scarf, backpack, hair, ear, bag,
## jaw and tail bones, lightweight foot planting from a short raycast,
## weapon holder sync to the hand BoneAttachment3D, and weak point sync
## to monster bones. It only moves visual nodes, never gameplay bodies,
## so movement, combat and destruction stay exactly as authoritative
## code left them.

var parts: Dictionary = {}
var skeleton: Skeleton3D
var model: Node3D
var base_model_y := 0.0
var secondary: Array = []
var foot_indices: Array = []
var toe_indices: Array = []
var foot_plant_enabled := true
var ankle_height := 0.08
var toe_height := 0.06
var plant_scale := 1.0
var plant_limit := 0.0
var plant_lift_only := false
var plant_offset := 0.0
var exclude_rid := RID()
var weapon_holder: Node3D
var weapon_attachment: BoneAttachment3D
var weapon_anchor_local := Vector3(0.34, 1.02, -0.25)
var weapon_weight := 0.75
var weak_points: Array = []

var _last_global := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _last_yaw := 0.0
var _time := 0.0
var _frame := 0
var _ready_done := false
var _last_holder_local_y := 1.02
var _current_dip_y := 0.0
var _foot_last: Dictionary = {}
var _phase := 0
var _anim_accum := 0.0
var _bone_cache: Dictionary = {}
var _ray_query: PhysicsRayQueryParameters3D
var _ray_excludes: Array[RID] = []
var _sole_cache: Array = []


func setup(actor_parts: Dictionary, options: Dictionary) -> void:
	parts = actor_parts
	skeleton = options.get("skeleton", null)
	model = options.get("model", null)
	if model != null:
		base_model_y = model.position.y
	foot_plant_enabled = bool(options.get("foot_plant", true))
	plant_scale = float(options.get("plant_scale", 1.0))
	plant_limit = float(options.get("plant_limit", 0.0))
	plant_lift_only = bool(options.get("plant_lift_only", false))
	ankle_height = float(options.get("ankle_height", 0.08))
	toe_height = float(options.get("toe_height", ankle_height * 0.72))
	exclude_rid = options.get("exclude_rid", RID())
	weapon_holder = options.get("weapon_holder", null)
	weapon_attachment = options.get("weapon_attachment", null)
	weak_points = options.get("weak_points", [])
	_phase = int(options.get("phase_offset", 0)) % 4
	if skeleton != null:
		for spec in options.get("secondary", []):
			var idx := skeleton.find_bone(String(spec[0]))
			if idx >= 0:
				secondary.append({
					"idx": idx,
					"pitch_factor": float(spec[1]),
					"roll_factor": float(spec[2]),
					"phase": float(secondary.size()) * 1.37,
					"state": Vector2.ZERO,
					"velocity": Vector2.ZERO,
					"name": String(spec[0]),
					"last_offset": Quaternion.IDENTITY,
					"last_pose": Quaternion.IDENTITY,
					"has_last": false,
				})
		for bone_name in ["Foot.L", "Foot.R", "leg_front_foot.L",
				"leg_front_foot.R", "leg_back_foot.L", "leg_back_foot.R"]:
			var idx := skeleton.find_bone(bone_name)
			if idx >= 0:
				foot_indices.append(idx)
		for bone_name in ["Toe.L", "Toe.R"]:
			var toe_idx := skeleton.find_bone(bone_name)
			if toe_idx >= 0:
				toe_indices.append(toe_idx)


func _ready() -> void:
	process_priority = 90
	_last_global = global_position
	_last_yaw = global_rotation.y
	_ready_done = true


func _process(delta: float) -> void:
	if not _ready_done or delta <= 0.0 or skeleton == null:
		return
	_time += delta
	_frame += 1
	var velocity := (global_position - _last_global) / delta
	velocity.y = 0.0
	var accel := (velocity - _last_velocity) / delta
	accel = accel.limit_length(28.0)
	var yaw_rate := wrapf(global_rotation.y - _last_yaw, -PI, PI) / delta
	_last_global = global_position
	_last_velocity = velocity
	_last_yaw = global_rotation.y
	_update_blend(delta)
	var lod_band := int(parts.get("lod_band", 0)) \
		if bool(parts.get("manual_animation", false)) else 0
	if bool(parts.get("manual_animation", false)):
		# Distance cadence with accumulated delta. Motion speed is
		# unchanged; far skeletons simply pose at 30 or 15 Hz while
		# physics interpolation smooths the root between poses.
		_anim_accum += delta
		var cadence := 1 if lod_band == 0 else (2 if lod_band == 1 else 4)
		if (_frame + _phase) % cadence == 0:
			var tree: AnimationTree = parts.get("anim_tree", null)
			if tree != null:
				tree.advance(_anim_accum)
			_anim_accum = 0.0
	if lod_band < 2:
		_update_secondary(delta, accel, yaw_rate)
		_update_look_and_flinch(delta)
	elif (_frame + _phase) % 2 == 0:
		_update_secondary(delta * 2.0, accel, yaw_rate)
		_update_look_and_flinch(delta * 2.0)
	_update_foot_plant(delta)
	_sync_weapon(delta)
	_sync_weak_points()


func _update_blend(delta: float) -> void:
	var tree: AnimationTree = parts.get("anim_tree", null)
	if tree == null:
		return
	var upper_until := int(parts.get("upper_until_msec", 0))
	if String(parts.get("upper_clip", "")) != "" and upper_until > 0 \
			and Time.get_ticks_msec() > upper_until:
		parts["upper_clip"] = ""
		parts["blend_target"] = 0.0
		parts["weapon_hand_weight"] = 0.62
	# Lower and upper A/B crossfades advance here, after the tree, so
	# clip switches ease pose to pose instead of snapping.
	var lower_current := float(parts.get("lower_blend", 0.0))
	var lower_next := MovementRules.blend_step(lower_current,
		float(parts.get("lower_blend_target", 0.0)), delta,
		float(parts.get("lower_blend_duration", 0.18)))
	parts["lower_blend"] = lower_next
	tree.set("parameters/LowerMix/blend_amount", lower_next)
	var upper_current := float(parts.get("upper_blend", 0.0))
	var upper_next := MovementRules.blend_step(upper_current,
		float(parts.get("upper_blend_target", 0.0)), delta,
		float(parts.get("upper_blend_duration", 0.10)))
	parts["upper_blend"] = upper_next
	tree.set("parameters/UpperMix/blend_amount", upper_next)
	var target := float(parts.get("blend_target", 0.0))
	var current := float(tree.get("parameters/Mix/blend_amount"))
	var next := lerpf(current, target, 1.0 - exp(-14.0 * delta))
	tree.set("parameters/Mix/blend_amount", next)

func _joint_limits(bone_name: String) -> Vector4:
	# x min, x max, y min, y max in radians from the animated pose.
	match bone_name:
		"Jaw":
			return Vector4(-0.025, 0.11, -0.025, 0.025)
		"Tail":
			return Vector4(-0.07, 0.07, -0.15, 0.15)
		"TailMid":
			return Vector4(-0.08, 0.08, -0.19, 0.19)
		"TailTip":
			return Vector4(-0.09, 0.09, -0.23, 0.23)
		"Backpack":
			return Vector4(-0.10, 0.10, -0.09, 0.09)
		"Hair", "HairTail":
			return Vector4(-0.15, 0.15, -0.13, 0.13)
		"Scarf", "ScarfTip":
			return Vector4(-0.26, 0.26, -0.24, 0.24)
		"Toe.L", "Toe.R":
			return Vector4(-0.10, 0.12, -0.05, 0.05)
		"Spine", "Chest":
			return Vector4(-0.045, 0.045, -0.04, 0.04)
		"Head":
			return Vector4(-0.035, 0.035, -0.03, 0.03)
		"Hand.L", "Hand.R":
			return Vector4(-0.09, 0.09, -0.07, 0.07)
		_:
			return Vector4(-0.18, 0.18, -0.16, 0.16)


func _base_pose(entry: Dictionary, idx: int) -> Quaternion:
	var pose := skeleton.get_bone_pose_rotation(idx)
	if bool(entry.get("has_last", false)):
		var last_pose: Quaternion = entry["last_pose"]
		var dot := absf(pose.dot(last_pose))
		if dot > 0.9995:
			var last_offset: Quaternion = entry["last_offset"]
			return (pose * last_offset.inverse()).normalized()
	return pose


func _update_secondary(delta: float, accel: Vector3, yaw_rate: float) -> void:
	if secondary.is_empty():
		return
	var facing := float(parts.get("facing_sign", -1.0))
	var local_accel := global_transform.basis.inverse() * accel
	var forward_accel := local_accel.z * facing
	var target_pitch := clampf(-forward_accel * 0.010, -0.18, 0.18)
	var target_roll := clampf(local_accel.x * 0.008 - yaw_rate * 0.04,
		-0.20, 0.20)
	for entry in secondary:
		var limits := _joint_limits(String(entry.get("name", "")))
		var state: Vector2 = entry["state"]
		var spring_velocity: Vector2 = entry["velocity"]
		var goal := Vector2(
			target_pitch * float(entry["pitch_factor"])
				+ sin(_time * 2.1 + float(entry["phase"])) * 0.012,
			target_roll * float(entry["roll_factor"])
				+ cos(_time * 1.7 + float(entry["phase"])) * 0.010)
		goal.x = clampf(goal.x, limits.x, limits.y)
		goal.y = clampf(goal.y, limits.z, limits.w)
		var stiffness := 46.0
		var damping := 10.5
		spring_velocity += ((goal - state) * stiffness
			- spring_velocity * damping) * delta
		spring_velocity.x = clampf(spring_velocity.x, -1.8, 1.8)
		spring_velocity.y = clampf(spring_velocity.y, -1.8, 1.8)
		var next_state := state + spring_velocity * delta
		next_state.x = clampf(next_state.x, limits.x, limits.y)
		next_state.y = clampf(next_state.y, limits.z, limits.w)
		# Rate limit prevents one frame flips even if acceleration spikes.
		var max_step := 2.4 * delta
		next_state.x = state.x + clampf(next_state.x - state.x,
			-max_step, max_step)
		next_state.y = state.y + clampf(next_state.y - state.y,
			-max_step, max_step)
		state = next_state
		entry["state"] = state
		entry["velocity"] = spring_velocity
		var idx := int(entry["idx"])
		var base := _base_pose(entry, idx)
		var offset := (Quaternion(Vector3.RIGHT, state.x)
			* Quaternion(Vector3.BACK, state.y)).normalized()
		var applied := (base * offset).normalized()
		skeleton.set_bone_pose_rotation(idx, applied)
		entry["last_offset"] = offset
		entry["last_pose"] = applied
		entry["has_last"] = true

var _look_last: Dictionary = {}
var _flinch_last: Dictionary = {}


func _apply_bone_offset(store: Dictionary, bone_name: String,
		offset: Quaternion) -> void:
	var idx := int(_bone_cache.get(bone_name, -2))
	if idx == -2:
		idx = skeleton.find_bone(bone_name)
		_bone_cache[bone_name] = idx
	if idx < 0:
		return
	var pose := skeleton.get_bone_pose_rotation(idx)
	var base := pose
	if store.has(bone_name):
		var saved: Dictionary = store[bone_name]
		if absf(pose.dot(saved["pose"])) > 0.9995:
			base = (pose * (saved["offset"] as Quaternion).inverse()).normalized()
	var applied := (base * offset).normalized()
	skeleton.set_bone_pose_rotation(idx, applied)
	store[bone_name] = {"pose": applied, "offset": offset}


## Head tracking toward a world target plus a bounded flinch on the
## body part that was hit. Both remove their previous offset before
## applying the new one, so neither can accumulate or flip.
func _update_look_and_flinch(delta: float) -> void:
	var look_target: Vector3 = parts.get("look_target", Vector3.ZERO)
	if look_target != Vector3.ZERO:
		var to_target := look_target - global_position
		to_target.y = 0.0
		if to_target.length() > 1.0:
			var facing := float(parts.get("facing_sign", -1.0))
			var local := global_transform.basis.inverse() * to_target.normalized()
			var yaw := clampf(atan2(local.x, local.z * facing), -0.42, 0.42)
			var current: float = float(parts.get("look_yaw", 0.0))
			current = lerpf(current, yaw, 1.0 - exp(-5.0 * delta))
			parts["look_yaw"] = current
			_apply_bone_offset(_look_last, "Head",
				Quaternion(Vector3.UP, current * 0.55))
			_apply_bone_offset(_look_last, "Neck",
				Quaternion(Vector3.UP, current * 0.30))
	var flinch_part := String(parts.get("flinch_part", ""))
	var strength := float(parts.get("flinch_strength", 0.0))
	if flinch_part != "" and strength > 0.01:
		var bone := "Chest"
		match flinch_part:
			"eye", "head":
				bone = "Head"
			"jaw":
				bone = "Jaw"
			"arm_left":
				bone = "UpperArm.R"
			"arm_right":
				bone = "UpperArm.L"
			"leg_left":
				bone = "Thigh.R"
			"leg_right":
				bone = "Thigh.L"
			"core", "body":
				bone = "Chest"
		var shake := sin(_time * 34.0) * 0.055 * strength
		_apply_bone_offset(_flinch_last, bone,
			Quaternion(Vector3.RIGHT, -0.09 * strength + shake)
			* Quaternion(Vector3.BACK, shake * 0.7))


func _sole_points() -> Array:
	# Measured sole probes: heel, midfoot sides and toe tip for each
	# foot. The old code used the ankle bone origin minus a guessed
	# height, so toe pitch during gait buried or floated the shoe.
	# ankle_height and toe_height are drops from the bone head to
	# the sole and may be negative on rigs whose foot heads sit
	# below the sole, as Cethiel does: the probe then rises from
	# the head to the sole instead of dropping further.
	var points: Array = _sole_cache
	points.clear()
	var sole_drop := ankle_height
	var heel_len := 0.11 * plant_scale
	var toe_len := 0.16 * plant_scale
	var half_width := 0.07 * plant_scale
	for i in foot_indices.size():
		var idx := int(foot_indices[i])
		var foot_global: Vector3 = skeleton.global_transform \
			* skeleton.get_bone_global_pose(idx).origin
		var toe_global := foot_global
		if i < toe_indices.size():
			toe_global = skeleton.global_transform \
				* skeleton.get_bone_global_pose(int(toe_indices[i])).origin
		var forward := toe_global - foot_global
		forward.y = 0.0
		if forward.length() < 0.01:
			forward = -global_transform.basis.z
			forward.y = 0.0
		forward = forward.normalized()
		var right := Vector3(-forward.z, 0.0, forward.x)
		points.append(foot_global - forward * heel_len + Vector3.DOWN * sole_drop)
		points.append(foot_global + right * half_width + Vector3.DOWN * sole_drop)
		points.append(foot_global - right * half_width + Vector3.DOWN * sole_drop)
		points.append(toe_global + forward * toe_len + Vector3.DOWN * toe_height)
	return points


func _update_foot_plant(delta: float) -> void:
	if not foot_plant_enabled or model == null or foot_indices.is_empty():
		return
	if bool(parts.get("foot_plant_far_skip", false)):
		# Per actor phase spreads sole rays across frames. The old
		# shared frame modulo made every NPC raycast on the same
		# frame and none on the next two.
		var lod_band := int(parts.get("lod_band", 1))
		if lod_band >= 2:
			plant_offset = lerpf(plant_offset, 0.0, 1.0 - exp(-8.0 * delta))
			model.position.y = base_model_y + plant_offset
			return
		var cadence := 2 if lod_band == 0 else 3
		if (_frame + _phase) % cadence != 0:
			return
		delta *= float(cadence)
	var grounded := bool(parts.get("grounded", true))
	var clip := String(parts.get("lower_clip", ""))
	if clip in ["Jump", "Dash", "Death", "Fall"]:
		grounded = false
	var target_offset := 0.0
	var correction_rate := 9.0
	if grounded:
		var space := get_world_3d().direct_space_state
		var best_gap := INF
		var best_ground_y := -INF
		var best_sole_y := INF
		var ground_normal := Vector3.UP
		for sole in _sole_points():
			var sole_point: Vector3 = sole
			# Ray starts 0.55 above the sole probe, scaled for the
			# giant. That clears the tallest walkable step even when
			# the sole starts inside a curb, without starting above
			# car roofs the candidate filter would have to reject.
			var from := Vector3(sole_point.x,
				sole_point.y + MovementRules.foot_ray_start_offset(
					plant_scale), sole_point.z)
			var to := Vector3(sole_point.x,
				sole_point.y - 1.2 * plant_scale - 0.35, sole_point.z)
			if _ray_query == null:
				_ray_query = PhysicsRayQueryParameters3D.new()
				_ray_query.collision_mask = 1
			_ray_query.from = from
			_ray_query.to = to
			var query := _ray_query
			var excludes: Array[RID] = _ray_excludes
			excludes.clear()
			if exclude_rid.is_valid():
				excludes.append(exclude_rid)
			var hit := {}
			# Walk past car roofs, awnings and prop tops above the
			# actor root: the giant must plant on the road under a
			# car, not climb onto its roof, and the hero must not
			# plant on a sign over his head. Rooftop decks and ramps
			# sit at root height, so they still count.
			for attempt in 5:
				query.exclude = excludes
				hit = space.intersect_ray(query)
				if hit.is_empty():
					break
				var candidate_y := float(hit["position"].y)
				var candidate_normal: Vector3 = hit["normal"]
				if candidate_normal.y > 0.65 \
						and candidate_y <= global_position.y \
							+ 0.35 * plant_scale + 0.25 \
						and candidate_y >= global_position.y \
							- 0.85 * plant_scale - 0.45:
					break
				excludes.append(hit["collider"].get_rid())
				hit = {}
			if hit.is_empty():
				continue
			var hit_y := float(hit["position"].y)
			var gap := sole_point.y - hit_y
			if gap < best_gap:
				best_gap = gap
				best_ground_y = hit_y
				best_sole_y = sole_point.y
				ground_normal = hit["normal"]
		if best_ground_y > -INF:
			parts["foot_lowest_sole_y"] = best_sole_y
			parts["foot_ground_y"] = best_ground_y
			parts["foot_gap"] = best_gap
			var contact_band := 0.18 * plant_scale + 0.04
			var limit := plant_limit if plant_limit > 0.0 \
				else 0.42 * maxf(plant_scale, 0.2)
			# The measured sole already includes the current
			# plant_offset, so the shift from foot_plant_offset
			# is added to it for the total target. Using the
			# shift alone as the target halved the correction
			# every frame and left half the penetration in place.
			var shift := MovementRules.foot_plant_offset(
				best_ground_y, best_sole_y, plant_scale, plant_limit)
			if best_gap < 0.0:
				# Penetration always lifts, fast, on any surface.
				target_offset = clampf(plant_offset + shift,
					-limit, limit)
				correction_rate = 24.0
			elif best_gap <= contact_band and not plant_lift_only:
				# Stance foot near the surface aligns to it. A swinging
				# foot above the band is left alone, so run flight and
				# swing clearance survive. Lift only actors skip
				# this: their clips already rest the sole on the
				# ground plane, so aligning down only chases a
				# rising stance head and sinks the model.
				target_offset = clampf(plant_offset + shift,
					-limit, limit)
				correction_rate = 13.0
			_align_feet(ground_normal)
	if correction_rate >= 24.0 and target_offset - plant_offset > 0.06:
		# Deep penetration, for example stepping onto a curb mid
		# stride: snap most of the lift now so no rendered frame
		# shows the shoe inside the concrete, then ease the rest.
		plant_offset = lerpf(plant_offset, target_offset, 0.72)
	plant_offset = lerpf(plant_offset, target_offset,
		1.0 - exp(-correction_rate * delta))
	parts["foot_plant_offset"] = plant_offset
	model.position.y = base_model_y + plant_offset

func _align_feet(normal: Vector3) -> void:
	var pitch := clampf(asin(clampf(normal.z, -1.0, 1.0)), -0.18, 0.18)
	var roll := clampf(-asin(clampf(normal.x, -1.0, 1.0)), -0.18, 0.18)
	var facing := float(parts.get("facing_sign", -1.0))
	for idx in foot_indices:
		var key := str(idx)
		var pose := skeleton.get_bone_pose_rotation(idx)
		var base := pose
		if _foot_last.has(key):
			var saved: Dictionary = _foot_last[key]
			if absf(pose.dot(saved["pose"])) > 0.9995:
				base = (pose * (saved["offset"] as Quaternion).inverse()).normalized()
		var offset := (Quaternion(Vector3.RIGHT, pitch * facing * 0.45)
			* Quaternion(Vector3.BACK, roll * 0.45)).normalized()
		var applied := (base * offset).normalized()
		skeleton.set_bone_pose_rotation(idx, applied)
		_foot_last[key] = {"pose": applied, "offset": offset}

func _sync_weapon(delta: float) -> void:
	if weapon_holder == null or weapon_attachment == null:
		return
	var root_node := get_parent() as Node3D
	if root_node == null:
		return
	# Movement code writes dip and sword swing into the holder local
	# transform each physics frame. Read those, then place the holder
	# at the hand attachment with a stable aim orientation.
	# Only a fresh movement write changes the dip. Idle frames can run
	# several times per physics frame and must not accumulate it.
	if absf(weapon_holder.position.y - _last_holder_local_y) > 0.001:
		_current_dip_y = clampf(weapon_holder.position.y - 1.02,
			-0.5, 0.5)
	var dip_y := _current_dip_y
	var local_rotation := weapon_holder.rotation
	var target_weight := float(parts.get("weapon_hand_weight", 0.75))
	weapon_weight = lerpf(weapon_weight, target_weight,
		1.0 - exp(-10.0 * delta))
	var anchor_global: Vector3 = root_node.global_transform \
		* weapon_anchor_local
	var hand_global := weapon_attachment.global_position
	var pos := anchor_global.lerp(hand_global, weapon_weight)
	pos.y += dip_y
	var basis := root_node.global_transform.basis.orthonormalized() \
		* Basis.from_euler(local_rotation)
	weapon_holder.global_transform = Transform3D(basis, pos)
	_last_holder_local_y = weapon_holder.position.y


func _sync_weak_points() -> void:
	for entry in weak_points:
		var node: Node3D = entry.get("node", null)
		var attachment: BoneAttachment3D = entry.get("attachment", null)
		if node == null or attachment == null:
			continue
		var offset: Vector3 = entry.get("offset", Vector3.ZERO)
		node.global_position = attachment.global_position \
			+ global_transform.basis.orthonormalized() * offset
