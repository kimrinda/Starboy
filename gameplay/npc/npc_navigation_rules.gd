class_name NpcNavigationRules
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

static func avoidance_vector(position: Vector3, desired: Vector3,
		obstacles: Array, personal_radius: float = 0.45) -> Vector3:
	var push := Vector3.ZERO
	var flat_desired := Vector3(desired.x, 0.0, desired.z)
	for obstacle in obstacles:
		var center: Vector3 = obstacle.get("position", Vector3.ZERO)
		var radius := float(obstacle.get("radius", 0.5)) + personal_radius
		var away := position - center
		away.y = 0.0
		var dist := away.length()
		if dist < 0.001 or dist > radius + 2.6:
			continue
		var strength := clampf(1.0 - (dist - radius) / 2.6, 0.0, 1.0)
		# Obstacles in the path push harder than ones already passed.
		if flat_desired.length() > 0.01:
			var ahead := flat_desired.normalized().dot(-away.normalized())
			strength *= clampf(0.45 + ahead, 0.15, 1.45)
		push += away.normalized() * strength * 1.8
		# Tangential slide so nobody grinds straight into a lamp post.
		var tangent := Vector3(-away.z, 0.0, away.x).normalized()
		if flat_desired.length() > 0.01 and tangent.dot(flat_desired) < 0.0:
			tangent = -tangent
		push += tangent * strength * 0.9
	return push


## An NPC counts as stuck when it wants to move but barely displaced over
## the sample window. The caller then picks an escape heading.

static func is_stuck(wants_move: bool, displacement: float, window: float) -> bool:
	return wants_move and window >= 0.9 and displacement < 0.18


## Deterministic sideways escape heading, alternating side by seed so a
## crowd does not all sidestep the same way.

static func unstuck_direction(desired: Vector3, seed_value: int) -> Vector3:
	var flat := Vector3(desired.x, 0.0, desired.z)
	if flat.length() < 0.01:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var side := 1.0 if seed_value % 2 == 0 else -1.0
	return (flat.rotated(Vector3.UP, side * deg_to_rad(115.0)) + flat * 0.25).normalized()


# --- Weapon wheel and shortcuts ------------------------------------------

## Only keys 1 to 4 are direct shortcuts. The rest live on the wheel.
