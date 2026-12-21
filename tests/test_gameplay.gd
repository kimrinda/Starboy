extends SceneTree
## Headless gameplay rule tests. Run with:
##   godot --headless --path . --script tests/test_gameplay.gd
## Exits 0 when every check passes, 1 otherwise.

const Rules := preload("res://scripts/game_rules.gd")
const Synth := preload("res://scripts/synth_audio.gd")
const City := preload("res://scripts/city_builder.gd")

var failures := 0
var checks := 0


func _init() -> void:
	_test_weapon_data()
	_test_damage_zones()
	_test_stagger()
	_test_destruction()
	_test_splash()
	_test_npc_steering()
	_test_aim_and_facing()
	_test_pause_state()
	_test_radial_and_shortcuts()
	_test_save_roundtrip()
	_test_version_compare()
	_test_settings()
	_test_orientation_contract()
	_test_city_palette_and_trees()
	_test_weapon_feel_profiles()
	_test_wounds_and_roar()
	_test_lighting_quality()
	_test_hitscan_blocking()
	if failures == 0:
		print("STARBOY TESTS PASSED (%d checks)" % checks)
		quit(0)
	else:
		printerr("STARBOY TESTS FAILED (%d of %d checks)" % [failures, checks])
		quit(1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func check_near(actual: float, expected: float, message: String) -> void:
	check(absf(actual - expected) < 0.001,
		"%s (got %.3f, expected %.3f)" % [message, actual, expected])


func _test_weapon_data() -> void:
	check(Rules.weapon_count() == 7, "seven weapons on the wheel")
	var expected_ids := ["bazooka", "laser", "rocket", "sniper", "shotgun", "bow", "sword"]
	for i in Rules.weapon_count():
		var weapon := Rules.weapon(i)
		check(String(weapon["id"]) == expected_ids[i],
			"weapon %d is %s" % [i + 1, expected_ids[i]])
		check(float(weapon["damage"]) > 0.0, "weapon %d deals damage" % (i + 1))
		check(float(weapon["fire_rate"]) > 0.0, "weapon %d has a fire rate" % (i + 1))
		check(float(weapon["range"]) > 0.0, "weapon %d has range" % (i + 1))
		check(Rules.weapon_dps(i) > 20.0, "weapon %d DPS is playable" % (i + 1))
	# Bazooka and laser are the fully featured starter pair.
	check(float(Rules.weapon(0)["splash_radius"]) > 0.0, "bazooka has splash")
	check(bool(Rules.weapon(1)["auto"]), "laser is automatic")
	check(int(Rules.weapon(4)["pellets"]) > 1, "shotgun fires pellets")
	check(float(Rules.weapon(3)["damage"]) >= 120.0, "sniper hits hard")
	check(float(Rules.weapon(6)["range"]) < 10.0, "sword is melee range")


func _test_damage_zones() -> void:
	check_near(Rules.apply_damage(100.0, "body", false), 100.0, "body damage is base")
	check_near(Rules.apply_damage(100.0, "knee", false), 150.0, "knee damage is boosted")
	check_near(Rules.apply_damage(100.0, "core", true), 300.0, "exposed core triples")
	check_near(Rules.apply_damage(100.0, "core", false), 40.0, "covered core is armored")
	check_near(Rules.apply_damage(100.0, "armor", false), 40.0, "armor resists")
	check_near(Rules.apply_damage(100.0, "head", false), 125.0, "head bonus")
	check_near(Rules.apply_damage(100.0, "unknown_zone", false), 100.0,
		"unknown zone falls back to body")


func _test_stagger() -> void:
	check(not Rules.should_stagger(0.0, 0), "no stagger at zero leg damage")
	check(not Rules.should_stagger(Rules.stagger_threshold(0) - 1.0, 0),
		"no stagger just below threshold")
	check(Rules.should_stagger(Rules.stagger_threshold(0), 0),
		"stagger at the first threshold")
	check(Rules.stagger_threshold(1) > Rules.stagger_threshold(0),
		"second stagger needs more leg damage")
	check(Rules.stagger_threshold(3) > Rules.stagger_threshold(2),
		"stagger cost keeps rising")
	# A few bazooka knee hits should kneel the monster the first time.
	var bazooka_knee := Rules.apply_damage(float(Rules.weapon(0)["damage"]), "knee", false)
	check(Rules.should_stagger(bazooka_knee * 3.0, 0),
		"three bazooka knee hits stagger once")


func _test_splash() -> void:
	check_near(Rules.splash_damage(100.0, 0.0, 7.0), 100.0, "splash center is full")
	check_near(Rules.splash_damage(100.0, 7.0, 7.0), 25.0, "splash edge is quarter")
	check_near(Rules.splash_damage(100.0, 3.5, 7.0), 62.5, "splash mid falloff")
	check_near(Rules.splash_damage(100.0, 99.0, 7.0), 25.0, "splash clamps past edge")
	check_near(Rules.splash_damage(55.0, 2.0, 0.0), 55.0, "no radius means direct hit")


func _test_destruction() -> void:
	var entries: Array = [
		{"kind": "building", "weight": 30.0, "damage": 1.0},
		{"kind": "building", "weight": 30.0, "damage": 0.5},
		{"kind": "tree", "weight": 3.0, "damage": 1.0},
		{"kind": "road", "weight": 8.0, "damage": 0.0},
	]
	# Damaged weight 30 + 15 + 3 = 48 of 71 total.
	check_near(Rules.destruction_percent(entries), 48.0 / 71.0 * 100.0,
		"weighted destruction percent")
	check_near(Rules.category_destruction_percent(entries, "building"), 75.0,
		"building category percent")
	check_near(Rules.category_destruction_percent(entries, "car"), 0.0,
		"empty category is zero")
	check_near(Rules.destruction_percent([]), 0.0, "empty registry is zero")
	# A building outweighs a tree and a car together.
	check(Rules.destruction_weight("building") >
		Rules.destruction_weight("tree") + Rules.destruction_weight("car"),
		"building weight dominates")
	check(Rules.destruction_weight("npc") > Rules.destruction_weight("car"),
		"people outweigh cars")
	# Defeat threshold is exact and clear.
	check(not Rules.destruction_defeat(59.9), "city survives below the limit")
	check(Rules.destruction_defeat(Rules.DESTRUCTION_LIMIT_PERCENT),
		"defeat at the destruction limit")
	check(Rules.DESTRUCTION_LIMIT_PERCENT == 60.0, "limit is sixty percent")
	# Partial damage counts proportionally and clamps.
	var partial: Array = [{"kind": "road", "weight": 10.0, "damage": 2.0}]
	check_near(Rules.destruction_percent(partial), 100.0, "damage clamps to full")
	# Weapon collateral: splash chips, hitscan barely scratches.
	check(Rules.collateral_damage("bazooka", 0.0, 7.0) > 0.25,
		"bazooka splash damages the city")
	check(Rules.collateral_damage("bazooka", 7.0, 7.0) <
		Rules.collateral_damage("bazooka", 0.0, 7.0),
		"collateral falls off with distance")
	check(Rules.collateral_damage("laser", 0.0, 0.0) < 0.05,
		"laser collateral is tiny")
	check(Rules.monster_defeated(0.0), "zero monster HP is a win")
	check(not Rules.monster_defeated(1.0), "monster alive above zero HP")


func _test_npc_steering() -> void:
	var lamp := {"position": Vector3(0, 0, -3), "radius": 0.35}
	# Walking straight at a lamp produces a sideways push.
	var push := Rules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1), [lamp])
	check(push.length() > 0.2, "avoidance pushes away from a lamp ahead")
	check(absf(push.x) > 0.05, "avoidance slides tangentially, no grinding")
	# Far obstacles are ignored.
	var far := Rules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1),
		[{"position": Vector3(0, 0, -30), "radius": 0.35}])
	check_near(far.length(), 0.0, "far obstacles do not steer")
	# A crowd pushes apart.
	var crowd := Rules.avoidance_vector(Vector3.ZERO, Vector3(0, 0, -1),
		[{"position": Vector3(0.4, 0, -0.6), "radius": 0.42}])
	check(crowd.x < 0.0, "avoidance moves away from a nearby person")
	# Unstuck detection and escape headings.
	check(Rules.is_stuck(true, 0.05, 1.0), "barely moving counts as stuck")
	check(not Rules.is_stuck(true, 1.2, 1.0), "moving well is not stuck")
	check(not Rules.is_stuck(false, 0.0, 2.0), "standing still on purpose is fine")
	check(not Rules.is_stuck(true, 0.0, 0.4), "short window is not stuck yet")
	var escape_a := Rules.unstuck_direction(Vector3(0, 0, -1), 2)
	var escape_b := Rules.unstuck_direction(Vector3(0, 0, -1), 3)
	check(escape_a.x * escape_b.x < 0.0,
		"escape side alternates so crowds do not sidestep together")
	check(escape_a.length() > 0.99 and escape_a.length() < 1.01,
		"escape direction is normalized")


func _test_aim_and_facing() -> void:
	# Camera yaw zero aims down -Z, yaw PI aims back toward +Z, which is
	# behind the starting camera. Attacks must follow either way.
	var forward := Rules.aim_direction(0.0, 0.0)
	check_near(forward.z, -1.0, "aim forward at yaw zero")
	var backward := Rules.aim_direction(PI, 0.0)
	check_near(backward.z, 1.0, "aim backward at yaw PI")
	var side := Rules.aim_direction(PI * 0.5, 0.0)
	check_near(side.x, -1.0, "aim sideways at yaw half PI")
	check_near(Rules.facing_yaw(Vector3(0, 0, -1)), 0.0, "facing -Z is yaw zero")
	check_near(absf(Rules.facing_yaw(Vector3(0, 0, 1))), PI,
		"facing +Z is yaw PI")
	# Wish direction follows the camera, including backward input.
	var wish_back := Rules.wish_direction(Vector2(0, 1), 0.0)
	check_near(wish_back.z, 1.0, "S key walks toward the camera at yaw zero")
	var wish_turned := Rules.wish_direction(Vector2(0, -1), PI)
	check_near(wish_turned.z, 1.0, "W walks +Z after turning the camera around")
	# Sword cone respects facing behind the starting camera.
	check(Rules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, 4), 6.5), "attack cone hits behind starting camera")
	check(not Rules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, -4), 6.5), "attack cone misses the opposite side")
	check(not Rules.in_attack_cone(Vector3.ZERO, Vector3(0, 0, 1),
		Vector3(0, 0, 40), 6.5), "attack cone respects reach")
	# Locomotion clips: strafe and backpedal only while aiming.
	check(Rules.locomotion_clip(true, Vector2(-1, 0), 4.0, false, false, false)
		== "StrafeLeft", "aim plus left strafes left")
	check(Rules.locomotion_clip(true, Vector2(1, 0), 4.0, false, false, false)
		== "StrafeRight", "aim plus right strafes right")
	check(Rules.locomotion_clip(true, Vector2(0, 1), 3.0, false, false, false)
		== "Backpedal", "aim plus back backpedals")
	check(Rules.locomotion_clip(false, Vector2(-1, 0), 7.0, false, false, false)
		== "Run", "free movement runs into its direction")
	check(Rules.locomotion_clip(true, Vector2.ZERO, 0.0, false, false, false)
		== "Aim", "aiming still uses Aim")
	check(Rules.locomotion_clip(false, Vector2.ZERO, 0.0, false, false, false)
		== "Idle", "standing uses Idle")
	check(Rules.locomotion_clip(false, Vector2(0, -1), 2.0, false, false, false)
		== "Walk", "slow movement walks")


func _test_pause_state() -> void:
	check(Rules.pause_transition("playing", "pause") == "paused", "Esc pauses")
	check(Rules.pause_transition("paused", "resume") == "playing", "resume plays")
	check(Rules.pause_transition("playing", "toggle_pause") == "paused",
		"toggle pauses")
	check(Rules.pause_transition("paused", "toggle_pause") == "playing",
		"toggle resumes")
	check(Rules.pause_transition("menu", "pause") == "menu",
		"pause does nothing in the menu")
	check(Rules.pause_transition("paused", "open_settings") == "settings",
		"settings open from pause")
	check(Rules.pause_transition("menu", "start") == "loading",
		"new game goes through loading")
	check(Rules.pause_transition("loading", "loaded") == "playing",
		"loading finishes into play")
	check(Rules.pause_transition("paused", "quit_to_menu") == "menu",
		"quit to menu from pause")
	check(Rules.pause_transition("playing", "finish") == "over",
		"finish ends the run")


func _test_radial_and_shortcuts() -> void:
	# Only keys 1 to 4 are shortcuts; 5 to 7 live on the wheel.
	check(Rules.shortcut_weapon_index(1) == 0, "key 1 is the first weapon")
	check(Rules.shortcut_weapon_index(4) == 3, "key 4 is the fourth weapon")
	check(Rules.shortcut_weapon_index(5) == -1, "key 5 is not a shortcut")
	check(Rules.shortcut_weapon_index(7) == -1, "key 7 is not a shortcut")
	check(Rules.shortcut_weapon_index(0) == -1, "key 0 is not a shortcut")
	# Wheel sectors: up is zero, clockwise after that, center is dead zone.
	check(Rules.radial_index(Vector2(0, -100), 7) == 0, "wheel up is sector 0")
	check(Rules.radial_index(Vector2(100, 0), 7) == 2, "wheel right sector")
	check(Rules.radial_index(Vector2(0, 100), 7) == 4, "wheel down sector")
	check(Rules.radial_index(Vector2(-100, 0), 7) == 5, "wheel left sector")
	check(Rules.radial_index(Vector2(3, -4), 7) == -1, "wheel center is dead zone")
	for i in 7:
		var offset := Rules.radial_offset_for_index(i, 7, 120.0)
		check(Rules.radial_index(offset, 7) == i,
			"wheel sector %d round trips" % i)


func _test_save_roundtrip() -> void:
	var state := {
		"version": Rules.VERSION, "timer": 123.5, "weapon_index": 5,
		"ammo": [6, 40, 8, 5, 6, 9, 0], "player_hp": 72.0,
		"player_position": [3.5, 0.2, -40.0], "cam_yaw": 1.25,
		"monster_hp": 2100.0, "monster_position": [-2.0, 0.0, -60.0],
		"monster_state": "kneel", "staggers_done": 2, "leg_damage": 40.0,
		"destruction_percent": 23.4,
		"destructibles": {"building_3": 0.7, "tree_9": 1.0},
		"npc_casualties": 2, "npc_rescued": 3, "npc_escaped": 4,
		"npc_states": [{"position": [11.0, 0.1, 20.0], "state": "fallen",
			"counted": true}],
		"car_states": [{"position": [-4.4, 0.05, 10.0], "rotation_y": 0.5,
			"wrecked": true}],
	}
	var restored := Rules.deserialize_run(Rules.serialize_run(state))
	check(not restored.is_empty(), "save round trips through JSON")
	check_near(float(restored["timer"]), 123.5, "timer survives save")
	check(int(restored["weapon_index"]) == 5, "weapon survives save")
	check_near(float(restored["monster_hp"]), 2100.0, "monster HP survives")
	check(String(restored["monster_state"]) == "kneel", "monster state survives")
	check_near(float(restored["destruction_percent"]), 23.4,
		"destruction survives save")
	check(int(restored["npc_casualties"]) == 2, "casualties survive save")
	check(int(restored["npc_rescued"]) == 3, "rescued survive save")
	check(int(restored["npc_escaped"]) == 4, "escaped survive save")
	var pos := Rules.array_to_vec3(restored["player_position"], Vector3.ZERO)
	check_near(pos.x, 3.5, "player position x survives")
	check_near(pos.z, -40.0, "player position z survives")
	var damage: Dictionary = restored["destructibles"]
	check_near(float(damage["building_3"]), 0.7, "entry damage survives")
	check(Rules.deserialize_run("not json").is_empty(),
		"corrupt save loads as empty")
	check(Rules.deserialize_run("[1,2]").is_empty(),
		"non dictionary save loads as empty")
	var clamped := Rules.normalize_run({"weapon_index": 99, "player_hp": 500.0})
	check(int(clamped["weapon_index"]) == Rules.weapon_count() - 1,
		"weapon index clamps in save")
	check_near(float(clamped["player_hp"]), 100.0, "player HP clamps in save")


func _test_version_compare() -> void:
	check(Rules.VERSION == "0.3.0", "current version is 0.3.0")
	check(Rules.compare_versions("0.2.0", "0.2.0") == 0, "equal versions")
	check(Rules.compare_versions("v0.3.0", "0.2.0") == 1, "newer minor wins")
	check(Rules.compare_versions("0.2.0", "0.10.0") == -1,
		"numeric compare, not string compare")
	check(Rules.compare_versions("1.0.0", "0.9.9") == 1, "major wins")
	check(Rules.is_newer_version("v0.3.1", Rules.VERSION),
		"patch release is an update")
	check(not Rules.is_newer_version("v0.3.0", Rules.VERSION),
		"same release is not an update")
	check(not Rules.is_newer_version("v0.1.0", Rules.VERSION),
		"older release is not an update")
	check(Rules.parse_version("v1.2") == [1, 2, 0], "short version pads")


func _test_settings() -> void:
	var normalized := Rules.normalize_settings({
		"master_volume": 2.0, "music_volume": -1.0, "sensitivity": 99.0,
		"quality": 7, "fullscreen": true,
	})
	check_near(float(normalized["master_volume"]), 1.0, "volume clamps high")
	check_near(float(normalized["music_volume"]), 0.0, "volume clamps low")
	check_near(float(normalized["sensitivity"]), 2.5, "sensitivity clamps")
	check(int(normalized["quality"]) == 2, "quality clamps")
	check(bool(normalized["fullscreen"]), "fullscreen survives")
	var defaults := Rules.normalize_settings({})
	check(defaults.has("sfx_volume"), "missing settings get defaults")


func _test_orientation_contract() -> void:
	# Root cause of the 0.2.0 backward hero: GLB characters face +Z while
	# facing_yaw assumes a -Z root. The PI child yaw must make the visual
	# face agree with velocity for every move input and camera yaw.
	check_near(Rules.MODEL_CHILD_YAW, PI, "GLB child yaw correction is PI")
	check_near(Rules.WEAPON_CHILD_YAW, PI, "weapon child yaw correction is PI")
	check_near(Rules.MONSTER_MODEL_CHILD_YAW, 0.0, "monster child yaw is zero")
	var inputs := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1),
		Vector2(1, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1),
		Vector2(1, 1)]
	var names := ["W", "A", "S", "D", "W+A", "W+D", "S+A", "S+D"]
	for cam_yaw in [0.0, 0.7, PI, -2.1, 3.0]:
		for i in inputs.size():
			var wish := Rules.wish_direction(inputs[i], cam_yaw)
			var visual := Rules.visual_forward(Rules.facing_yaw(wish))
			check(visual.dot(wish.normalized()) > 0.999,
				"visual face matches velocity for %s at cam yaw %.2f"
					% [names[i], cam_yaw])
		# Aiming: body faces the crosshair while strafing or backpedaling.
		var aim_visual := Rules.visual_forward(
			Rules.facing_yaw(Rules.camera_forward(cam_yaw)))
		check(aim_visual.dot(Rules.camera_forward(cam_yaw)) > 0.999,
			"aim face matches camera forward at yaw %.2f" % cam_yaw)
		check(Rules.locomotion_clip(true, Vector2(-1, 0), 4.0, false,
			false, false) == "StrafeLeft", "strafe left clip while aiming")
		check(Rules.locomotion_clip(true, Vector2(0, 1), 4.0, false,
			false, false) == "Backpedal", "backpedal clip while aiming")
	# Dash, jump and shoot clips win over locomotion.
	check(Rules.locomotion_clip(false, Vector2(0, -1), 9.0, false, true,
		false) == "Dash", "dash clip")
	check(Rules.locomotion_clip(false, Vector2(0, -1), 7.0, true, false,
		false) == "Jump", "jump clip")
	check(Rules.locomotion_clip(true, Vector2.ZERO, 0.0, false, false,
		true) == "Shoot", "shoot clip")
	# Monster visual forward follows its +Z root with no child flip.
	for yaw in [0.0, 1.2, PI, -0.8]:
		var visual := Rules.visual_forward(yaw, Rules.MONSTER_MODEL_CHILD_YAW)
		check(visual.dot(Rules.monster_forward(yaw)) > 0.999,
			"monster face matches root forward at yaw %.2f" % yaw)
	# Without the correction the face would oppose velocity. This is the
	# regression guard for the exact 0.2.0 bug.
	var broken := Rules.visual_forward(Rules.facing_yaw(Vector3(0, 0, -1)), 0.0)
	check(broken.dot(Vector3(0, 0, -1)) < -0.999,
		"uncorrected GLB face opposes W velocity, the old bug")


func _test_city_palette_and_trees() -> void:
	check(Rules.is_asphalt(Rules.ASPHALT_COLOR), "asphalt is near black")
	check(not Rules.is_asphalt(Color(0.42, 0.5, 0.42)),
		"the old green ground is not asphalt")
	check(Rules.ASPHALT_COLOR.g <= Rules.ASPHALT_COLOR.b + 0.03,
		"asphalt green channel never dominates")
	check(not Rules.is_warm_dominant(Rules.URBAN_GROUND_COLOR),
		"urban ground is not warm")
	check(not Rules.is_warm_dominant(Rules.PLAZA_COLOR), "plaza is stone gray")
	for color in Rules.BUILDING_PALETTE:
		check(not Rules.is_warm_dominant(color),
			"facade palette has no orange or cream tower")
	for tint in Rules.GLASS_TINTS:
		check(tint.b > tint.r, "glass tints read blue")
	check(City.CROSSWALKS.size() == 4, "four crosswalks registered")
	check(Rules.TREE_SPECIES.size() >= 4, "at least four tree species")
	var species_names := {}
	for i in Rules.TREE_SPECIES.size():
		var species := Rules.tree_species(i)
		species_names[String(species["name"])] = true
		check(int(species["branches"]) >= 5,
			"%s has real branches" % species["name"])
		check(int(species["clusters"]) >= 6,
			"%s canopy is many clusters, not one ball" % species["name"])
	check(species_names.size() == Rules.TREE_SPECIES.size(),
		"tree species names are unique")


func _test_weapon_feel_profiles() -> void:
	for i in Rules.weapon_count():
		var weapon_id := String(Rules.weapon(i)["id"])
		var fx := Rules.weapon_fx(weapon_id)
		check((fx["visual"] as Array).size() >= 3,
			"%s has layered visual effects" % weapon_id)
		check((fx["audio"] as Array).size() >= 3,
			"%s declares layered audio" % weapon_id)
		check(Synth.profile_layer_count(weapon_id) >= 3,
			"%s synth profile has at least three layers" % weapon_id)
	for effect in ["explosion", "debris", "glass_shatter", "flesh_hit",
			"roar", "car_alarm", "thock", "sizzle"]:
		check(Synth.profile_layer_count(effect) >= 3,
			"%s synth profile is layered" % effect)
	var bazooka_visual: Array = Rules.weapon_fx("bazooka")["visual"]
	for layer in ["backblast", "smoke_trail", "motor_flame", "spin",
			"fireball", "shockwave", "debris", "scorch", "hitstop"]:
		check(layer in bazooka_visual, "bazooka has %s" % layer)
	check("core_beam" in Rules.weapon_fx("laser")["visual"]
		and "glow_beam" in Rules.weapon_fx("laser")["visual"],
		"laser has core and glow beams")
	check("tracer" in Rules.weapon_fx("sniper")["visual"],
		"sniper fires a tracer")
	check("arc_trail" in Rules.weapon_fx("sword")["visual"],
		"sword leaves an arc trail")


func _test_wounds_and_roar() -> void:
	check(Rules.classify_wound("head", 1.2, 25.8) == "eye",
		"high side head hit is an eye wound")
	check(Rules.classify_wound("head", 0.0, 23.2) == "jaw",
		"low head hit is a jaw wound")
	check(Rules.classify_wound("head", 0.0, 24.6) == "head",
		"center head hit stays head")
	check(Rules.classify_wound("body", -5.6, 15.5) == "arm_left",
		"left body hit is an arm wound")
	check(Rules.classify_wound("body", 5.6, 15.5) == "arm_right",
		"right body hit is an arm wound")
	check(Rules.classify_wound("knee", -2.6, 6.4) == "leg_left",
		"left knee hit is a leg wound")
	check(Rules.classify_wound("core", 0.0, 17.5) == "core",
		"core hit stays core")
	check(Rules.wound_reaction("eye") == "blind_flinch", "eye flinches")
	check(Rules.wound_reaction("jaw") == "bite_roar", "jaw bites and roars")
	check(Rules.wound_reaction("leg_left") == "limp", "leg wound limps")
	check(Rules.wound_reaction("core") == "core_crack", "core cracks")
	var roar: Dictionary = Rules.ROAR_PROFILE
	check(int(roar["rings"]) >= 3, "roar emits visible sound rings")
	check(float(roar["panic_radius"]) > 50.0, "roar panics the street")
	check(float(roar["alarm_radius"]) > 40.0, "roar sets off car alarms")
	check((roar["audio"] as Array).size() >= 4, "roar audio is layered")
	check(Synth.profile_layer_count("roar") >= 4, "roar synth is layered")


func _test_lighting_quality() -> void:
	var light: Dictionary = Rules.LIGHTING_PROFILE
	check(float(light["saturation"]) >= 0.95
		and float(light["saturation"]) <= 1.08,
		"saturation stays natural, not oversaturated")
	check(float(light["exposure"]) >= 0.9 and float(light["exposure"]) <= 1.1,
		"exposure stays natural, not washed")
	check(float(light["ambient_energy"]) > 0.25,
		"shade side stays readable")
	check(float(light["fog_density"]) < 0.0012, "fog stays light")
	var low := Rules.quality_profile(0)
	var mid := Rules.quality_profile(1)
	var high := Rules.quality_profile(2)
	check(float(low["scaling"]) < float(mid["scaling"])
		and float(mid["scaling"]) <= float(high["scaling"]),
		"render scaling rises with quality")
	check(float(low["particle_scale"]) < float(high["particle_scale"]),
		"particles scale with quality for Android")
	check(int(low["effect_cap"]) < int(high["effect_cap"]),
		"effect cap scales with quality")
	check(float(low["shadow_distance"]) > 60.0,
		"low quality keeps shadows at shorter range")


func _test_hitscan_blocking() -> void:
	var boxes: Array = [{"center": Vector3(20, 10, 0),
		"size": Vector3(14, 20, 15)}]
	var blocked := Rules.ray_aabb_distance(Vector3.ZERO, Vector3(1, 0, 0),
		boxes, 200.0)
	check_near(blocked, 13.0, "hitscan stops at the facade")
	check(Rules.ray_aabb_distance(Vector3.ZERO, Vector3(0, 0, -1),
		boxes, 200.0) < 0.0, "ray past the building misses")
	check(Rules.ray_aabb_distance(Vector3.ZERO, Vector3(1, 0, 0),
		boxes, 10.0) < 0.0, "building beyond range does not block")
	check(Rules.point_in_boxes(Vector3(20, 5, 0), boxes),
		"projectile inside facade box registers")
	check(not Rules.point_in_boxes(Vector3(0, 5, 0), boxes),
		"projectile on the avenue is clear")
