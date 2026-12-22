class_name MonsterContactRules
extends RefCounted
## Pure contact geometry for the giant. Destruction and leg blocking
## both ask these functions whether a real body segment touched a real
## surface, so headless tests can prove no remote damage.

static func closest_point_on_segment(point: Vector3, a: Vector3,
		b: Vector3) -> Vector3:
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq < 0.000001:
		return a
	var t := clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
	return a + ab * t


static func segment_point_distance(a: Vector3, b: Vector3,
		point: Vector3) -> float:
	return closest_point_on_segment(point, a, b).distance_to(point)


## Horizontal push that moves a circle out of a capsule segment.
## Returns zero when there is no overlap. The push is the shortest
## way out, which lets the hero slide around a shin instead of being
## trapped inside it, and lets him pass between the legs when neither
## capsule overlaps.
static func capsule_push_xz(point: Vector3, point_radius: float,
		a: Vector3, b: Vector3, capsule_radius: float) -> Vector3:
	var flat_point := Vector3(point.x, 0.0, point.z)
	var flat_a := Vector3(a.x, 0.0, a.z)
	var flat_b := Vector3(b.x, 0.0, b.z)
	var closest := closest_point_on_segment(flat_point, flat_a, flat_b)
	var away := flat_point - closest
	var min_dist := point_radius + capsule_radius
	var dist := away.length()
	if dist >= min_dist:
		return Vector3.ZERO
	if dist < 0.001:
		var segment := flat_b - flat_a
		away = Vector3(-segment.z, 0.0, segment.x)
		if away.length() < 0.001:
			away = Vector3.RIGHT
		away = away.normalized()
		return away * min_dist
	return away.normalized() * (min_dist - dist)


static func point_aabb_distance(point: Vector3, center: Vector3,
		half_extents: Vector3) -> float:
	var delta := Vector3(
		maxf(absf(point.x - center.x) - half_extents.x, 0.0),
		maxf(absf(point.y - center.y) - half_extents.y, 0.0),
		maxf(absf(point.z - center.z) - half_extents.z, 0.0))
	return delta.length()


static func closest_point_on_aabb(point: Vector3, center: Vector3,
		half_extents: Vector3) -> Vector3:
	return Vector3(
		clampf(point.x, center.x - half_extents.x, center.x + half_extents.x),
		clampf(point.y, center.y - half_extents.y, center.y + half_extents.y),
		clampf(point.z, center.z - half_extents.z, center.z + half_extents.z))


## Distance from a body segment to an entry box, plus the surface
## point where contact would land. Sampling is dense enough for the
## long forearm and tail segments and stays deterministic.
static func segment_aabb_contact(a: Vector3, b: Vector3, center: Vector3,
		half_extents: Vector3, radius: float) -> Dictionary:
	var best_distance := INF
	var best_point := center
	var best_segment_point := a
	for i in 17:
		var t := float(i) / 16.0
		var sample := a.lerp(b, t)
		var surface := closest_point_on_aabb(sample, center, half_extents)
		var distance := sample.distance_to(surface) - radius
		if distance < best_distance:
			best_distance = distance
			best_point = surface
			best_segment_point = sample
	return {"distance": best_distance, "point": best_point,
		"segment_point": best_segment_point}


static func contact_accepted(distance: float, expansion: float = 0.35) -> bool:
	return distance <= expansion


## Bounds for a destruction entry. Buildings use their real footprint
## and height, cars and trees use authored extents, roads are flat
## slabs under the foot, and props use their registry radius.
static func entry_bounds(entry: Dictionary, live_position: Vector3) -> Dictionary:
	var kind := String(entry.get("kind", "prop"))
	match kind:
		"building":
			var footprint: Vector2 = entry.get("footprint", Vector2(12.0, 14.0))
			var height := float(entry.get("height", 24.0))
			var center: Vector3 = entry.get("center", live_position)
			return {"center": Vector3(center.x, height * 0.5, center.z),
				"half": Vector3(footprint.x * 0.5, height * 0.5,
					footprint.y * 0.5)}
		"car":
			return {"center": live_position + Vector3(0.0, 0.75, 0.0),
				"half": Vector3(1.05, 0.75, 2.35)}
		"tree":
			return {"center": live_position + Vector3(0.0, 3.4, 0.0),
				"half": Vector3(0.55, 3.4, 0.55)}
		"road":
			return {"center": Vector3(live_position.x, 0.0, live_position.z),
				"half": Vector3(9.2, 0.25, 10.0)}
		"npc":
			return {"center": live_position + Vector3(0.0, 0.85, 0.0),
				"half": Vector3(0.38, 0.85, 0.38)}
		_:
			var radius := float(entry.get("radius", 1.0))
			return {"center": live_position + Vector3(0.0, radius * 0.6, 0.0),
				"half": Vector3(radius, radius * 0.9, radius)}


## Strike geometry, measured from the monster root along its facing
## on the 0.8.0 clips at runtime scale. The swipe claw tip reaches
## about 14.8 forward at the strike frame, while the jaw segment
## reaches about 7.4. The old stance ignored both numbers: root 5.8
## from the facade put the jaw inside the glass while the
## synthesized forearm fell short, and a 10.3 stance let the real
## hand punch several meters through the facade.
const HAND_STRIKE_FORWARD := 14.8
const SNOUT_FORWARD := 7.4
const JAW_CLEARANCE_MIN := 1.2
const HAND_CONTACT_TOLERANCE := 0.3
const FACADE_X := 15.4


## Root distance from a facade where a swipe lands. Hand contact is
## the goal, jaw clearance is the hard floor: if a future clip ever
## shortens the hand reach below snout plus clearance, the stance
## backs off and the whiff blacklist breaks the loop instead of the
## mouth clipping through the building.
static func stance_distance_for_facade(
		hand_forward: float = HAND_STRIKE_FORWARD,
		snout_forward: float = SNOUT_FORWARD) -> float:
	return maxf(hand_forward + 0.2,
		snout_forward + JAW_CLEARANCE_MIN)


## Pure acceptance report for a stance distance from a facade.
static func stance_clearance(distance: float,
		hand_forward: float = HAND_STRIKE_FORWARD,
		snout_forward: float = SNOUT_FORWARD) -> Dictionary:
	var hand_gap := distance - hand_forward
	var jaw_clearance := distance - snout_forward
	return {
		"distance": distance,
		"hand_gap": hand_gap,
		"jaw_clearance": jaw_clearance,
		"hand_contacts": absf(hand_gap) <= HAND_CONTACT_TOLERANCE,
		"jaw_clear": jaw_clearance >= JAW_CLEARANCE_MIN,
		"ok": absf(hand_gap) <= HAND_CONTACT_TOLERANCE
			and jaw_clearance >= JAW_CLEARANCE_MIN,
	}


## Where the monster root must stand so a hand can truly reach the
## target surface. Buildings are approached from the avenue side at
## the hand reach distance, everything else from the monster side of
## the entry at stomp and swipe range for ground targets.
static func stance_point(entry: Dictionary, live_position: Vector3,
		monster_position: Vector3) -> Vector3:
	var kind := String(entry.get("kind", "prop"))
	if kind == "building":
		var side := float(entry.get("side", signf(live_position.x)))
		if side == 0.0:
			side = 1.0
		var facade_x := side * FACADE_X
		var root_x := facade_x - side * stance_distance_for_facade()
		return Vector3(root_x, 0.0, live_position.z)
	var to_monster := monster_position - live_position
	to_monster.y = 0.0
	if to_monster.length() < 0.1:
		to_monster = Vector3(0.0, 0.0, -1.0)
	var reach := 4.3
	if kind == "tree":
		reach = 4.0
	elif kind == "car":
		reach = 4.3
	elif kind == "prop":
		reach = 4.0 + float(entry.get("radius", 1.0)) * 0.3
	var stance := live_position + to_monster.normalized() * reach
	stance.x = clampf(stance.x, -11.5, 11.5)
	stance.y = 0.0
	stance.z = clampf(stance.z, -160.0, 160.0)
	return stance


static func facing_dot(root_yaw: float, from_position: Vector3,
		to_position: Vector3) -> float:
	var to_target := to_position - from_position
	to_target.y = 0.0
	if to_target.length() < 0.05:
		return 1.0
	return MovementRules.monster_forward(root_yaw).dot(to_target.normalized())
