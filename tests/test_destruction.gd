extends "res://tests/test_harness.gd"
## Destruction suite. Run with:
##   godot --headless --path . --script tests/test_destruction.gd

const City := preload("res://world/city/city_builder.gd")
const Edenfall := preload("res://world/city/edenfall_block.gd")

func _init() -> void:
	_test_destruction()
	_test_city_palette_and_trees()
	_test_hitscan_blocking()
	_test_monster_contact_rules()
	_test_realism_destruction()
	_test_spec_acceptance()
	_test_edenfall_fabric()
	finish("DESTRUCTION", 108)


func _test_destruction() -> void:
	var entries: Array = [
		{"kind": "building", "weight": 30.0, "damage": 1.0},
		{"kind": "building", "weight": 30.0, "damage": 0.5},
		{"kind": "tree", "weight": 3.0, "damage": 1.0},
		{"kind": "road", "weight": 8.0, "damage": 0.0},
	]
	# Damaged weight 30 + 15 + 3 = 48 of 71 total.
	check_near(DestructionCalculator.destruction_percent(entries), 48.0 / 71.0 * 100.0,
		"weighted destruction percent")
	check_near(DestructionCalculator.category_destruction_percent(entries, "building"), 75.0,
		"building category percent")
	check_near(DestructionCalculator.category_destruction_percent(entries, "car"), 0.0,
		"empty category is zero")
	check_near(DestructionCalculator.destruction_percent([]), 0.0, "empty registry is zero")
	# A building outweighs a tree and a car together.
	check(DestructionCalculator.destruction_weight("building") >
		DestructionCalculator.destruction_weight("tree") + DestructionCalculator.destruction_weight("car"),
		"building weight dominates")
	check(DestructionCalculator.destruction_weight("npc") > DestructionCalculator.destruction_weight("car"),
		"people outweigh cars")
	# Defeat threshold is exact and clear.
	check(not DestructionCalculator.destruction_defeat(59.9), "city survives below the limit")
	check(DestructionCalculator.destruction_defeat(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT),
		"defeat at the destruction limit")
	check(DestructionCalculator.DESTRUCTION_LIMIT_PERCENT == 60.0, "limit is sixty percent")
	# Partial damage counts proportionally and clamps.
	var partial: Array = [{"kind": "road", "weight": 10.0, "damage": 2.0}]
	check_near(DestructionCalculator.destruction_percent(partial), 100.0, "damage clamps to full")
	# Weapon collateral: splash chips, hitscan barely scratches.
	check(DestructionCalculator.collateral_damage("bazooka", 0.0, 7.0) > 0.25,
		"bazooka splash damages the city")
	check(DestructionCalculator.collateral_damage("bazooka", 7.0, 7.0) <
		DestructionCalculator.collateral_damage("bazooka", 0.0, 7.0),
		"collateral falls off with distance")
	check(DestructionCalculator.collateral_damage("laser", 0.0, 0.0) < 0.05,
		"laser collateral is tiny")
	check(MonsterCombatRules.monster_defeated(0.0), "zero monster HP is a win")
	check(not MonsterCombatRules.monster_defeated(1.0), "monster alive above zero HP")

func _test_city_palette_and_trees() -> void:
	check(EnvironmentData.is_asphalt(EnvironmentData.ASPHALT_COLOR), "asphalt is near black")
	check(not EnvironmentData.is_asphalt(Color(0.42, 0.5, 0.42)),
		"the old green ground is not asphalt")
	check(EnvironmentData.ASPHALT_COLOR.g <= EnvironmentData.ASPHALT_COLOR.b + 0.03,
		"asphalt green channel never dominates")
	check(not EnvironmentData.is_warm_dominant(EnvironmentData.URBAN_GROUND_COLOR),
		"urban ground is not warm")
	check(not EnvironmentData.is_warm_dominant(EnvironmentData.PLAZA_COLOR), "plaza is stone gray")
	for color in EnvironmentData.BUILDING_PALETTE:
		check(not EnvironmentData.is_warm_dominant(color),
			"facade palette has no orange or cream tower")
	for tint in EnvironmentData.GLASS_TINTS:
		check(tint.b > tint.r, "glass tints read blue")
	check(City.CROSSWALKS.size() == 4, "four crosswalks registered")
	check(EnvironmentData.TREE_SPECIES.size() >= 4, "at least four tree species")
	var species_names := {}
	for i in EnvironmentData.TREE_SPECIES.size():
		var species := EnvironmentData.tree_species(i)
		species_names[String(species["name"])] = true
		check(int(species["branches"]) >= 5,
			"%s has real branches" % species["name"])
		check(int(species["clusters"]) >= 6,
			"%s canopy is many clusters, not one ball" % species["name"])
	check(species_names.size() == EnvironmentData.TREE_SPECIES.size(),
		"tree species names are unique")

func _test_hitscan_blocking() -> void:
	var boxes: Array = [{"center": Vector3(20, 10, 0),
		"size": Vector3(14, 20, 15)}]
	var blocked := DestructionCalculator.ray_aabb_distance(Vector3.ZERO, Vector3(1, 0, 0),
		boxes, 200.0)
	check_near(blocked, 13.0, "hitscan stops at the facade")
	check(DestructionCalculator.ray_aabb_distance(Vector3.ZERO, Vector3(0, 0, -1),
		boxes, 200.0) < 0.0, "ray past the building misses")
	check(DestructionCalculator.ray_aabb_distance(Vector3.ZERO, Vector3(1, 0, 0),
		boxes, 10.0) < 0.0, "building beyond range does not block")
	check(DestructionCalculator.point_in_boxes(Vector3(20, 5, 0), boxes),
		"projectile inside facade box registers")
	check(not DestructionCalculator.point_in_boxes(Vector3(0, 5, 0), boxes),
		"projectile on the avenue is clear")


func _test_monster_contact_rules() -> void:
	var leg_a := Vector3(2.6, 6.0, 0.0)
	var leg_b := Vector3(2.6, 0.4, 1.2)
	var push := MonsterContactRules.capsule_push_xz(
		Vector3(2.6, 0.8, 0.6), 0.36, leg_a, leg_b, 1.28)
	check(push.length() > 0.8, "monster leg capsule blocks the hero")
	check(MonsterContactRules.capsule_push_xz(
		Vector3(0.0, 0.8, 0.6), 0.36, leg_a, leg_b, 1.28).length() < 0.01,
		"space between monster legs stays passable")
	var building := {"kind": "building", "position": Vector3(15.4, 0, 0),
		"footprint": Vector2(12.0, 18.0), "height": 42.0, "radius": 9.0}
	var bounds := MonsterContactRules.entry_bounds(building, building["position"])
	var far_contact := MonsterContactRules.segment_aabb_contact(
		Vector3(4.0, 14.0, 0.0), Vector3(6.0, 12.0, 0.0),
		bounds["center"], bounds["half"], 1.18)
	check(not MonsterContactRules.contact_accepted(
		float(far_contact["distance"]), 0.55),
		"claw short of the facade cannot damage the building")
	var near_contact := MonsterContactRules.segment_aabb_contact(
		Vector3(9.0, 15.0, 0.0), Vector3(13.4, 13.0, 0.0),
		bounds["center"], bounds["half"], 1.18)
	check(MonsterContactRules.contact_accepted(
		float(near_contact["distance"]), 0.55),
		"claw reaching the facade registers contact")
	var stance := MonsterContactRules.stance_point(
		building, building["position"], Vector3(0, 0, 20))
	check(absf(stance.x - 6.7) < 0.01, "building stance keeps hand reach honest")
	check(absf(stance.z) < 0.01,
		"building stance aligns along the facade")
	check(MonsterContactRules.facing_dot(PI * 0.5, Vector3.ZERO,
		Vector3(15.4, 0, 0)) > 0.99, "facing gate accepts a square approach")
	check(MonsterContactRules.facing_dot(-PI * 0.5, Vector3.ZERO,
		Vector3(15.4, 0, 0)) < -0.99, "facing gate rejects a backward smash")
	var car := {"kind": "car", "position": Vector3(4.0, 0.5, 8.0), "radius": 2.4}
	var car_bounds := MonsterContactRules.entry_bounds(car, car["position"])
	check(MonsterContactRules.segment_aabb_contact(
		Vector3(4.0, 1.0, 5.0), Vector3(4.0, 0.6, 7.2),
		car_bounds["center"], car_bounds["half"], 0.98)["distance"] <= 0.22,
		"foot segment overlapping a car registers crush contact")
	var tree := {"kind": "tree", "position": Vector3(-13.9, 0, -4.0), "radius": 1.2}
	var tree_stance := MonsterContactRules.stance_point(
		tree, tree["position"], Vector3(0, 0, 0))
	check(absf(tree_stance.x + 7.17) < 0.05,
		"tree stance is inside arm reach, not a remote touch")
	check(MonsterContactRules.contact_accepted(0.35, 0.35),
		"contact expansion boundary is inclusive")
	check(not MonsterContactRules.contact_accepted(0.36, 0.35),
		"contact past expansion is a whiff")
	check_near(MonsterContactRules.segment_point_distance(
		Vector3.ZERO, Vector3(0, 0, 10), Vector3(3, 0, 5)), 3.0,
		"segment distance measures to the limb, not the root")


func _test_realism_destruction() -> void:
	var dm = load("res://gameplay/destruction/destruction_manager.gd")
	var full: Dictionary = dm.visual_curve("building", 1.0, 24.0, 1.0, 1.0)
	check_near(float(full["scale_y"]), 1.0, "building never squashes Y")
	check(float(full["shell_t"]) > 0.99, "ruined shell fully revealed")
	check(float(full["sink"]) <= 2.4, "building settle stays masked")
	var half: Dictionary = dm.visual_curve("building", 0.5, 24.0, 1.0, 1.0)
	check(float(half["crack_t"]) > 0.9, "cracks grow in before collapse")
	check(float(half["rubble_t"]) > 0.3, "rubble grows in progressively")
	var prop: Dictionary = dm.visual_curve("prop", 1.0)
	check_near(float(prop["scale_y"]), 1.0, "prop topples without squash")
	check(float(prop["lean"]) > 0.9, "prop falls over")
	var car: Dictionary = dm.visual_curve("car", 1.0)
	check(float(car["scale_y"]) >= 0.9, "car keeps body height")
	var em = load("res://gameplay/effects/effect_manager.gd")
	check(em.PARTICLE_KINDS.has("debris"), "debris particle pool exists")
	check(em.VISUAL_POOL_CAPS.has("sparks"), "sparks visual pool exists")
	check(em.ground_height_fallback(Vector3(0, 0, 48))
		> em.ground_height_fallback(Vector3(0, 0, 0)),
		"debris ground height varies by zone")
	var building_source := FileAccess.get_file_as_string(
		"res://world/city/building_factory.gd")
	check(building_source.contains("RuinedShell"),
		"buildings carry a ruined shell")
	check(building_source.contains("BoxOccluder3D"),
		"buildings carry box occluders")


func _test_spec_acceptance() -> void:
	var vc = load("res://world/traffic/vehicle_controller.gd")
	check(vc.expected_wheel_count() == 4, "every vehicle has exactly four wheels")
	check(vc.normalized_wheel_name("Wheel_FL4") == "Wheel_FL", "importer wheel suffix normalizes")
	check(vc.wreck_lift(0.0, 0.0) == 0.0, "flat wreck needs no lift")
	check(vc.wreck_lift(0.2, 0.07) > 0.3, "rolled wreck lifts its low corner")
	var size := Vector3(1.95, 1.35, 4.65)
	var rot := Vector3(0.07, 0.0, 0.2)
	var rest_y: float = vc.tilted_rest_y(rot, size, 0.75)
	check(vc.lowest_corner_y(rest_y, rot, size, 0.75) >= -0.02, "wreck bbox rests on asphalt")
	var dm_source := FileAccess.get_file_as_string("res://gameplay/destruction/destruction_manager.gd")
	check(dm_source.contains('"sink": 0.0'), "car destruction sink is zero")
	check(dm_source.contains("hydrant_geyser"), "hydrant geyser exists")
	check(dm_source.contains("_schedule_vehicle_explosion"), "vehicle explosion stage exists")
	var clearance: Dictionary = MonsterContactRules.stance_clearance(MonsterContactRules.stance_distance_for_facade())
	check(bool(clearance["hand_contacts"]), "swipe hand contacts facade")
	check(float(clearance["jaw_clearance"]) >= 1.2, "jaw clears facade by 1.2 meters")
	check(bool(clearance["ok"]), "stance clearance passes")
	var mc = load("res://gameplay/monster/monster_controller.gd")
	var first: Dictionary = mc.whiff_update(0, "", "building_a")
	check(int(first["consecutive"]) == 1 and not bool(first["blacklist"]), "first whiff only counts")
	var second: Dictionary = mc.whiff_update(1, "building_a", "building_a")
	check(bool(second["blacklist"]), "second whiff blacklists target")
	var other: Dictionary = mc.whiff_update(1, "building_a", "building_b")
	check(not bool(other["blacklist"]), "new target restarts whiff count")
	check(mc.blacklist_active({"building_a": 20.0}, "building_a", 10.0), "blacklist active inside window")
	check(not mc.blacklist_active({"building_a": 20.0}, "building_a", 21.0), "blacklist expires")
	check(MovementRules.surface_height("sidewalk") == 0.10, "sidewalk surface height")
	check(MovementRules.surface_height("curb") == 0.15, "curb surface height")
	check(MovementRules.foot_ray_start_offset(1.0) >= 0.55, "foot ray starts above steps")
	var road_source := FileAccess.get_file_as_string("res://world/city/road_generator.gd")
	check(road_source.contains("StaticBody3D") or road_source.contains("static_box"), "raised surfaces carry colliders")


func _test_edenfall_fabric() -> void:
	var first := Edenfall.avenue_fabric(1.0, 4, "market")
	var second := Edenfall.avenue_fabric(1.0, 4, "market")
	check(first == second, "avenue fabric is deterministic per slot")
	check(int(first["sign_cell"]) >= 0 and int(first["sign_cell"]) < 16,
		"avenue fabric sign cell is inside the atlas")
	var variants := {}
	var cells := {}
	for side in [-1.0, 1.0]:
		for slot in EnvironmentData.BUILDING_SLOTS_Z.size():
			var cz := float(EnvironmentData.BUILDING_SLOTS_Z[slot])
			var fabric := Edenfall.avenue_fabric(side, slot,
				String(EnvironmentData.zone_at_z(cz)["id"]))
			variants[int(fabric["finish_variant"])] = true
			cells[int(fabric["sign_cell"])] = true
	check(variants.size() >= 3, "avenue fabric finish variants are not constant")
	check(cells.size() >= 6, "avenue fabric sign rhythm is varied")
	for accent in EnvironmentData.SIGN_ACCENTS:
		var spread: float = maxf(accent.r, maxf(accent.g, accent.b)) \
			- minf(accent.r, minf(accent.g, accent.b))
		check(spread <= 0.34, "sign accent stays muted, not crayon")
	var source := FileAccess.get_file_as_string(
		"res://world/city/edenfall_block.gd")
	check(source.contains("registry.append(entry)")
		and source.contains("MF.static_box(holder"),
		"Edenfall storefronts have collider and registry entries")
	check(source.contains("wet_reflection_tier_2"),
		"Edenfall wet reflection has a High tier")
