class_name MovementRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

static func facing_yaw(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


## Camera aim direction from yaw and pitch. Pitch positive looks up.

static func aim_direction(cam_yaw: float, cam_pitch: float) -> Vector3:
	return Vector3(-sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch),
		-cos(cam_yaw) * cos(cam_pitch)).normalized()

static func camera_forward(cam_yaw: float) -> Vector3:
	return Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))

static func camera_right(cam_yaw: float) -> Vector3:
	return Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))


## Pulls a desired camera position back along the pivot ray so it
## stops before a physics hit instead of entering a facade. The
## margin keeps the near plane out of the wall, and the minimum
## distance keeps the camera out of the hero head when a wall is
## right behind the pivot. A hit past the desired position, or no
## hit at all, leaves the desired position untouched.
static func camera_position_before_hit(pivot: Vector3, desired: Vector3,
		hit_point: Vector3, has_hit: bool, margin: float = 0.22,
		min_distance: float = 0.35) -> Vector3:
	if not has_hit:
		return desired
	var offset := desired - pivot
	var desired_distance := offset.length()
	if desired_distance < 0.001:
		return desired
	var hit_distance := pivot.distance_to(hit_point)
	if hit_distance >= desired_distance:
		return desired
	var clamped := clampf(hit_distance - margin, min_distance,
		desired_distance)
	return pivot + offset.normalized() * clamped


## Dynamic monster framing. Close to the giant, or pitching up at
## its head, the camera pulls back and widens a little so head and
## eyes stay in frame during combat inside 40 meters. Aiming keeps
## a strictly bounded version so scope and crosshair contracts hold.
## Pure math: returns pullback meters, FOV add and pivot lift.
static func monster_framing(monster_distance: float, cam_pitch: float,
		aiming: bool) -> Dictionary:
	var closeness := clampf((54.0 - monster_distance) / 36.0, 0.0, 1.0)
	var pitch_t := clampf((cam_pitch - 0.02) / 0.55, 0.0, 1.0)
	var t := clampf(closeness * 0.88 + pitch_t * closeness * 0.45,
		0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	if aiming:
		return {"pullback": t * 0.55, "fov_add": t * 2.0,
			"pivot_lift": t * 0.12}
	return {"pullback": t * 3.4, "fov_add": t * 8.0,
		"pivot_lift": t * 0.38}


## Rotational trauma shake from layered smooth sine noise. Returns
## pitch, yaw and roll radians. Smooth in time, so consecutive
## frames never jump like the old white noise look target jitter.
static func trauma_shake(trauma: float, time: float) -> Vector3:
	var amount := clampf(trauma, 0.0, 1.0)
	amount = amount * amount
	if amount <= 0.0001:
		return Vector3.ZERO
	var pitch := sin(time * 31.0) * 0.55 + sin(time * 47.0 + 1.7) * 0.30 \
		+ sin(time * 19.0 + 0.6) * 0.15
	var yaw := sin(time * 27.0 + 2.1) * 0.55 \
		+ sin(time * 43.0 + 0.4) * 0.30 + sin(time * 17.0 + 3.0) * 0.15
	var roll := sin(time * 23.0 + 1.2) * 0.60 \
		+ sin(time * 39.0 + 2.8) * 0.40
	return Vector3(pitch, yaw, roll) * amount * 0.045


## Stride length in meters for footstep timing, matched to the
## authored Walk and Run cycle speeds so steps land with the feet.
static func stride_length(speed: float) -> float:
	return lerpf(1.45, 2.35, clampf((speed - 2.2) / 2.4, 0.0, 1.0))


## Wish direction in world space from camera relative input. Input y is
## negative when pushing forward, matching screen space stick input.

static func wish_direction(input: Vector2, cam_yaw: float) -> Vector3:
	var wish := camera_right(cam_yaw) * input.x - camera_forward(cam_yaw) * input.y
	if wish.length() > 1.0:
		wish = wish.normalized()
	return wish


## Animation clip for the hero. While aiming the body faces the crosshair,
## so sideways input strafes and backward input backpedals. Without aim the
## body turns into the move direction and simply runs.

static func locomotion_clip(aiming: bool, input: Vector2, speed: float,
		airborne: bool, dashing: bool, shooting: bool) -> String:
	if dashing:
		return "Dash"
	if airborne:
		return "Jump"
	# Shoot and Aim are upper body overlays. They must never replace the
	# legs, or stopping while firing leaves Walk running in place.
	if speed < 0.4:
		return "Idle"
	if not aiming:
		return "Run" if speed > 4.2 else "Walk"
	if absf(input.x) > 0.45 and absf(input.x) >= absf(input.y):
		return "StrafeLeft" if input.x < 0.0 else "StrafeRight"
	if input.y > 0.4:
		return "Backpedal"
	return "Walk"


## Move a horizontal velocity toward its target with a bounded rate.
## Acceleration and braking are finite, so starts and stops have weight,
## but braking is fast enough that released input settles the feet.
static func accelerate_horizontal(current: Vector3, target: Vector3,
		rate: float, delta: float) -> Vector3:
	var flat_current := Vector3(current.x, 0.0, current.z)
	var flat_target := Vector3(target.x, 0.0, target.z)
	var delta_v := flat_target - flat_current
	var max_step := maxf(rate, 0.0) * maxf(delta, 0.0)
	if delta_v.length() <= max_step:
		return flat_target
	return flat_current + delta_v.normalized() * max_step


## Actual velocity in body space. X is right, Y is forward. Animation
## uses this after collision, never the wished input velocity, so
## running into a wall cannot keep the legs cycling.
static func local_velocity(velocity: Vector3, facing_yaw_value: float) -> Vector2:
	var forward := root_forward(facing_yaw_value)
	var right := Vector3(-forward.z, 0.0, forward.x)
	return Vector2(velocity.dot(right), velocity.dot(forward))


## Lower body clip from actual post collision velocity, with hysteresis
## at the idle boundary so a stop settles once instead of flickering.
static func lower_locomotion_clip(aiming: bool, local_vel: Vector2,
		airborne: bool, dashing: bool, previous_clip: String) -> String:
	if dashing:
		return "Dash"
	if airborne:
		return "Jump"
	var speed := local_vel.length()
	var idle_threshold := 0.48 if previous_clip in ["", "Idle"] else 0.24
	if speed < idle_threshold:
		return "Idle"
	if aiming:
		if absf(local_vel.x) > 0.55 and absf(local_vel.x) > absf(local_vel.y) * 1.12:
			return "StrafeLeft" if local_vel.x < 0.0 else "StrafeRight"
		if local_vel.y < -0.55:
			return "Backpedal"
		return "Walk" if speed < 4.4 else "Run"
	return "Run" if speed > 4.2 else "Walk"


## Upper body overlay, independent from the legs.
static func upper_overlay_clip(aiming: bool, shooting: bool,
		reloading: bool, equipping: bool) -> String:
	if reloading:
		return "Reload"
	if shooting:
		return "Shoot"
	if equipping:
		return "Equip"
	if aiming:
		return "Aim"
	return ""


## One crossfade step. Duration is seconds for a full A to B blend.
static func blend_step(current: float, target: float, delta: float,
		duration: float) -> float:
	if duration <= 0.001:
		return target
	var step := maxf(delta, 0.0) / duration
	return move_toward(current, target, step)


## Model Y shift that puts the measured lowest sole point on the
## ground. The measured sole already includes the current plant
## offset, so callers add this shift to that offset for the total.
## The clamp is generous enough for sidewalk and plaza steps, but
## bounded so a bad ray cannot launch or bury the actor. A positive
## limit_override separates the offset limit from probe scale for
## actors whose contact lift is larger than their probe spacing,
## for example the giant on plaza surfaces.
static func foot_plant_offset(ground_y: float, lowest_sole_y: float,
		plant_scale: float, limit_override: float = 0.0) -> float:
	var limit := limit_override if limit_override > 0.0 \
		else 0.42 * maxf(plant_scale, 0.2)
	return clampf(ground_y - lowest_sole_y, -limit, limit)


## Authored walkable surface heights, matching the road generator
## colliders. Pure data so acceptance tests can assert the hero root
## and foot bones rest on the surface the eye sees.
const SURFACE_HEIGHTS := {
	"asphalt": 0.03, "sidewalk": 0.10, "curb": 0.15,
	"cross_sidewalk": 0.095, "alley": 0.065, "alley_edge": 0.14,
	"plaza_disc": 0.14, "plaza_lawn": 0.19, "plaza_path": 0.21,
}


static func surface_height(surface: String) -> float:
	return float(SURFACE_HEIGHTS.get(surface, 0.0))


## Foot plant ray start height above the sole probe. High enough to
## see the tallest walkable step from a penetrated sole, low enough
## to never start above a car roof or awning.
static func foot_ray_start_offset(plant_scale: float) -> float:
	return 0.55 * maxf(plant_scale, 1.0)


## True when a target point sits inside the attack cone in front of the
## hero, used so melee and shots follow facing, including behind the
## starting camera.

static func in_attack_cone(from: Vector3, facing: Vector3, target: Vector3,
		reach: float, cone_degrees: float = 75.0) -> bool:
	var to_target := target - from
	to_target.y = 0.0
	var flat_facing := Vector3(facing.x, 0.0, facing.z)
	if to_target.length() > reach or flat_facing.length() < 0.01:
		return false
	if to_target.length() < 0.01:
		return true
	var angle := rad_to_deg(flat_facing.normalized().angle_to(to_target.normalized()))
	return angle <= cone_degrees


# --- NPC steering ---------------------------------------------------------
# Obstacles are dictionaries with "position" (Vector3) and "radius".

## Steering push away from nearby obstacles, strongest dead ahead. Returns
## a horizontal vector to add to the desired direction.

const MODEL_FORWARD := Vector3(0.0, 0.0, 1.0)

const MODEL_CHILD_YAW := PI

const MONSTER_MODEL_CHILD_YAW := 0.0

const WEAPON_CHILD_YAW := PI


## Forward of a gameplay root at the given yaw. Root faces -Z at yaw zero.

static func root_forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Forward of the monster root. The monster faces +Z at yaw zero.

static func monster_forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## Where the model face actually points in world space for a root yaw and
## the child yaw correction applied to the GLB node.

static func visual_forward(root_yaw: float, child_yaw: float = MODEL_CHILD_YAW) -> Vector3:
	return Vector3(sin(root_yaw + child_yaw), 0.0, cos(root_yaw + child_yaw))


# --- City palette -------------------------------------------------------------
# Asphalt is near black blue gray. Green must never dominate a road,
# sidewalk or plaza material.
