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
	if shooting:
		return "Shoot"
	if speed < 0.4:
		return "Aim" if aiming else "Idle"
	if not aiming:
		return "Run" if speed > 4.2 else "Walk"
	if absf(input.x) > 0.45 and absf(input.x) >= absf(input.y):
		return "StrafeLeft" if input.x < 0.0 else "StrafeRight"
	if input.y > 0.4:
		return "Backpedal"
	return "Walk"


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
