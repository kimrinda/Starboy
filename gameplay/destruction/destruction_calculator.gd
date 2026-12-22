class_name DestructionCalculator
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

const DESTRUCTION_LIMIT_PERCENT := 60.0
# Relative weight of one fully destroyed entry per category. Buildings
# dominate the score, people matter more than a single tree or car.

const DESTRUCTION_WEIGHTS := {
	"building": 30.0,
	"road": 8.0,
	"tree": 3.0,
	"car": 5.0,
	"npc": 9.0,
}

static func destruction_weight(kind: String) -> float:
	return float(DESTRUCTION_WEIGHTS.get(kind, 1.0))

static func destruction_percent(entries: Array) -> float:
	var total := 0.0
	var damaged := 0.0
	for entry in entries:
		var weight := float(entry.get("weight", destruction_weight(String(entry.get("kind", "")))))
		total += weight
		damaged += weight * clampf(float(entry.get("damage", 0.0)), 0.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(damaged / total * 100.0, 0.0, 100.0)

static func category_destruction_percent(entries: Array, kind: String) -> float:
	var total := 0.0
	var damaged := 0.0
	for entry in entries:
		if String(entry.get("kind", "")) != kind:
			continue
		var weight := float(entry.get("weight", destruction_weight(kind)))
		total += weight
		damaged += weight * clampf(float(entry.get("damage", 0.0)), 0.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(damaged / total * 100.0, 0.0, 100.0)

static func destruction_defeat(percent: float) -> bool:
	return percent >= DESTRUCTION_LIMIT_PERCENT


## Fraction of one entry health removed by a weapon blast at a distance.
## Splash weapons chip the city, direct hits on a building hurt more, and
## hitscan or melee weapons barely scratch structures.

static func collateral_damage(weapon_id: String, distance: float, radius: float) -> float:
	var base := 0.0
	match weapon_id:
		"bazooka":
			base = 0.34
		"rocket":
			base = 0.26
		"shotgun":
			base = 0.05
		"sniper":
			base = 0.04
		"laser", "bow":
			base = 0.02
		"sword":
			base = 0.03
		"grenade":
			base = 0.28
		"railgun":
			base = 0.10
		"minigun":
			base = 0.012
		"cryo":
			base = 0.008
	if radius > 0.0:
		var t := clampf(distance / radius, 0.0, 1.0)
		return base * lerpf(1.0, 0.2, t)
	return base


# --- Facing, aim and locomotion ------------------------------------------

## Horizontal facing yaw for a direction, matching Node3D rotation.y where
## the character model faces -Z at yaw zero.

static func ray_aabb_distance(origin: Vector3, direction: Vector3,
		boxes: Array, max_range: float) -> float:
	var best := -1.0
	var dir := direction.normalized()
	for box in boxes:
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var half: Vector3 = Vector3(box.get("size", Vector3.ZERO)) * 0.5
		var t_min := 0.0
		var t_max := max_range
		var hit := true
		for axis in 3:
			var o := origin[axis]
			var d := dir[axis]
			var lo := center[axis] - half[axis]
			var hi := center[axis] + half[axis]
			if absf(d) < 0.00001:
				if o < lo or o > hi:
					hit = false
					break
			else:
				var t1 := (lo - o) / d
				var t2 := (hi - o) / d
				if t1 > t2:
					var swap := t1
					t1 = t2
					t2 = swap
				t_min = maxf(t_min, t1)
				t_max = minf(t_max, t2)
				if t_min > t_max:
					hit = false
					break
		if hit and t_min <= max_range and (best < 0.0 or t_min < best):
			best = t_min
	return best

static func point_in_boxes(point: Vector3, boxes: Array, pad: float = 0.0) -> bool:
	for box in boxes:
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var half: Vector3 = Vector3(box.get("size", Vector3.ZERO)) * 0.5 \
			+ Vector3.ONE * pad
		if absf(point.x - center.x) <= half.x \
				and absf(point.y - center.y) <= half.y \
				and absf(point.z - center.z) <= half.z:
			return true
	return false


# --- Version compare for the update notifier --------------------------------

# --- Districts and repair ---------------------------------------------------------
# The avenue is five named districts. Objectives defend them by name, the
# monster picks targets inside its act district, and repair rewards restore
# the worst one. Entry positions carry z, which is all a district needs.

static func district_damage_percent(entries: Array, district_name: String) -> float:
	var bounds := GameStateRules.district_bounds(district_name)
	var total := 0.0
	var damaged := 0.0
	for entry in entries:
		var pos: Vector3 = entry.get("position", Vector3.ZERO)
		if pos.z < float(bounds["z_min"]) or pos.z >= float(bounds["z_max"]):
			continue
		var weight := float(entry.get("weight",
			destruction_weight(String(entry.get("kind", "")))))
		total += weight
		damaged += weight * clampf(float(entry.get("damage", 0.0)), 0.0, 1.0)
	if total <= 0.0:
		return 0.0
	return clampf(damaged / total * 100.0, 0.0, 100.0)

static func worst_district(entries: Array) -> String:
	var worst := "Central Plaza"
	var worst_percent := -1.0
	for district in GameStateRules.DISTRICTS:
		var percent := district_damage_percent(entries, String(district["name"]))
		if percent > worst_percent:
			worst_percent = percent
			worst = String(district["name"])
	return worst

## Repair fraction for one entry from a crew budget. Buildings repair
## slower than roads and trees, people and wrecked cars never repair.
static func repair_fraction(kind: String, budget: float) -> float:
	match kind:
		"building":
			return budget * 0.55
		"road", "tree":
			return budget
	return 0.0
