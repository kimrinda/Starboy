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


# --- District route planning -------------------------------------------
# Pure corridor routing over avenue sidewalks, crosswalk crossings,
# cross street sidewalks, alleys and building doors. Nobody cuts
# through a facade or vanishes at a wall: beyond-avenue destinations
# are reached through their corridor entry point.

const CROSS_STREET_Z: Array = [-90.0, -30.0, 30.0, 90.0]
const ALLEY_Z: Array = [-62.5, -125.5, 57.5, 121.5, -2.5]
const SIDEWALK_X := 12.4


static func nearest_cross_z(z: float) -> float:
	var best := -90.0
	var best_dist := INF
	for cross_z in CROSS_STREET_Z:
		var dist := absf(z - float(cross_z))
		if dist < best_dist:
			best_dist = dist
			best = float(cross_z)
	return best


static func corridor_entry_z(pos: Vector3) -> float:
	# Cross street and alley corridors keep their own z; building doors
	# enter straight from the sidewalk at the door z.
	for cross_z in CROSS_STREET_Z:
		if absf(pos.z - float(cross_z)) < 9.5:
			return pos.z
	for alley_z in ALLEY_Z:
		if absf(pos.z - float(alley_z)) < 4.0:
			return float(alley_z)
	return pos.z


static func route_between(from: Vector3, to: Vector3) -> Array:
	var points: Array = []
	var from_side := signf(from.x)
	if from_side == 0.0:
		from_side = 1.0
	var to_side := signf(to.x)
	if to_side == 0.0:
		to_side = from_side
	var from_beyond := absf(from.x) > 15.5
	var to_beyond := absf(to.x) > 15.5
	var same_corridor := from_beyond and to_beyond \
		and from_side == to_side and absf(from.z - to.z) < 10.0
	if from_beyond and not same_corridor:
		points.append(Vector3(from_side * SIDEWALK_X, 0.1,
			corridor_entry_z(from)))
	if from_side != to_side and not same_corridor:
		var cross_z := nearest_cross_z((from.z + to.z) * 0.5)
		points.append(Vector3(from_side * SIDEWALK_X, 0.1, cross_z))
		points.append(Vector3(to_side * SIDEWALK_X, 0.1, cross_z))
	if to_beyond and not same_corridor:
		points.append(Vector3(to_side * SIDEWALK_X, 0.1,
			corridor_entry_z(to)))
		if absf(to.x) > 21.0:
			points.append(Vector3(to_side * 19.0, 0.1, to.z))
	points.append(Vector3(to.x, 0.1, to.z))
	var route: Array = []
	var last := from
	for point in points:
		if last.distance_to(point) > 1.1:
			route.append(point)
			last = point
	if route.is_empty():
		route.append(Vector3(to.x, 0.1, to.z))
	return route
