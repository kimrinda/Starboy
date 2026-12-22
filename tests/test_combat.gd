extends "res://tests/test_harness.gd"
## Combat suite. Run with:
##   godot --headless --path . --script tests/test_combat.gd

const Synth := preload("res://systems/audio/synth_audio.gd")

func _init() -> void:
	_test_weapon_data()
	_test_damage_zones()
	_test_stagger()
	_test_splash()
	_test_weapon_feel_profiles()
	_test_wounds_and_roar()
	_test_aim_spread()
	_test_heavy_weapons()
	_test_weapon_four_layers()
	finish("COMBAT", 210)


func _test_weapon_data() -> void:
	check(WeaponData.weapon_count() == 11, "eleven weapons on the wheel")
	var expected_ids := ["bazooka", "laser", "rocket", "sniper", "shotgun", "bow", "sword", "minigun", "grenade", "railgun", "cryo"]
	for i in WeaponData.weapon_count():
		var weapon := WeaponData.weapon(i)
		check(String(weapon["id"]) == expected_ids[i],
			"weapon %d is %s" % [i + 1, expected_ids[i]])
		check(float(weapon["damage"]) > 0.0, "weapon %d deals damage" % (i + 1))
		check(float(weapon["fire_rate"]) > 0.0, "weapon %d has a fire rate" % (i + 1))
		check(float(weapon["range"]) > 0.0, "weapon %d has range" % (i + 1))
		check(WeaponData.weapon_dps(i) > 20.0, "weapon %d DPS is playable" % (i + 1))
	# Bazooka and laser are the fully featured starter pair.
	check(float(WeaponData.weapon(0)["splash_radius"]) > 0.0, "bazooka has splash")
	check(bool(WeaponData.weapon(1)["auto"]), "laser is automatic")
	check(int(WeaponData.weapon(4)["pellets"]) > 1, "shotgun fires pellets")
	check(float(WeaponData.weapon(3)["damage"]) >= 120.0, "sniper hits hard")
	check(float(WeaponData.weapon(6)["range"]) < 10.0, "sword is melee range")

func _test_damage_zones() -> void:
	check_near(MonsterCombatRules.apply_damage(100.0, "body", false), 100.0, "body damage is base")
	check_near(MonsterCombatRules.apply_damage(100.0, "knee", false), 150.0, "knee damage is boosted")
	check_near(MonsterCombatRules.apply_damage(100.0, "core", true), 300.0, "exposed core triples")
	check_near(MonsterCombatRules.apply_damage(100.0, "core", false), 40.0, "covered core is armored")
	check_near(MonsterCombatRules.apply_damage(100.0, "armor", false), 40.0, "armor resists")
	check_near(MonsterCombatRules.apply_damage(100.0, "head", false), 125.0, "head bonus")
	check_near(MonsterCombatRules.apply_damage(100.0, "unknown_zone", false), 100.0,
		"unknown zone falls back to body")

func _test_stagger() -> void:
	check(not MonsterCombatRules.should_stagger(0.0, 0), "no stagger at zero leg damage")
	check(not MonsterCombatRules.should_stagger(MonsterCombatRules.stagger_threshold(0) - 1.0, 0),
		"no stagger just below threshold")
	check(MonsterCombatRules.should_stagger(MonsterCombatRules.stagger_threshold(0), 0),
		"stagger at the first threshold")
	check(MonsterCombatRules.stagger_threshold(1) > MonsterCombatRules.stagger_threshold(0),
		"second stagger needs more leg damage")
	check(MonsterCombatRules.stagger_threshold(3) > MonsterCombatRules.stagger_threshold(2),
		"stagger cost keeps rising")
	# A few bazooka knee hits should kneel the monster the first time.
	var bazooka_knee := MonsterCombatRules.apply_damage(float(WeaponData.weapon(0)["damage"]), "knee", false)
	check(MonsterCombatRules.should_stagger(bazooka_knee * 3.0, 0),
		"three bazooka knee hits stagger once")

func _test_splash() -> void:
	check_near(MonsterCombatRules.splash_damage(100.0, 0.0, 7.0), 100.0, "splash center is full")
	check_near(MonsterCombatRules.splash_damage(100.0, 7.0, 7.0), 25.0, "splash edge is quarter")
	check_near(MonsterCombatRules.splash_damage(100.0, 3.5, 7.0), 62.5, "splash mid falloff")
	check_near(MonsterCombatRules.splash_damage(100.0, 99.0, 7.0), 25.0, "splash clamps past edge")
	check_near(MonsterCombatRules.splash_damage(55.0, 2.0, 0.0), 55.0, "no radius means direct hit")

func _test_weapon_feel_profiles() -> void:
	for i in WeaponData.weapon_count():
		var weapon_id := String(WeaponData.weapon(i)["id"])
		var fx := WeaponData.weapon_fx(weapon_id)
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
	var bazooka_visual: Array = WeaponData.weapon_fx("bazooka")["visual"]
	for layer in ["backblast", "smoke_trail", "motor_flame", "spin",
			"fireball", "shockwave", "debris", "scorch", "hitstop"]:
		check(layer in bazooka_visual, "bazooka has %s" % layer)
	check("core_beam" in WeaponData.weapon_fx("laser")["visual"]
		and "glow_beam" in WeaponData.weapon_fx("laser")["visual"],
		"laser has core and glow beams")
	check("tracer" in WeaponData.weapon_fx("sniper")["visual"],
		"sniper fires a tracer")
	check("arc_trail" in WeaponData.weapon_fx("sword")["visual"],
		"sword leaves an arc trail")

func _test_wounds_and_roar() -> void:
	check(MonsterCombatRules.classify_wound("head", 1.2, 25.8) == "eye",
		"high side head hit is an eye wound")
	check(MonsterCombatRules.classify_wound("head", 0.0, 23.2) == "jaw",
		"low head hit is a jaw wound")
	check(MonsterCombatRules.classify_wound("head", 0.0, 24.6) == "head",
		"center head hit stays head")
	check(MonsterCombatRules.classify_wound("body", -5.6, 15.5) == "arm_left",
		"left body hit is an arm wound")
	check(MonsterCombatRules.classify_wound("body", 5.6, 15.5) == "arm_right",
		"right body hit is an arm wound")
	check(MonsterCombatRules.classify_wound("knee", -2.6, 6.4) == "leg_left",
		"left knee hit is a leg wound")
	check(MonsterCombatRules.classify_wound("core", 0.0, 17.5) == "core",
		"core hit stays core")
	check(MonsterCombatRules.wound_reaction("eye") == "blind_flinch", "eye flinches")
	check(MonsterCombatRules.wound_reaction("jaw") == "bite_roar", "jaw bites and roars")
	check(MonsterCombatRules.wound_reaction("leg_left") == "limp", "leg wound limps")
	check(MonsterCombatRules.wound_reaction("core") == "core_crack", "core cracks")
	var roar: Dictionary = MonsterCombatRules.ROAR_PROFILE
	check(int(roar["rings"]) >= 3, "roar emits visible sound rings")
	check(float(roar["panic_radius"]) > 50.0, "roar panics the street")
	check(float(roar["alarm_radius"]) > 40.0, "roar sets off car alarms")
	check((roar["audio"] as Array).size() >= 4, "roar audio is layered")
	check(Synth.profile_layer_count("roar") >= 4, "roar synth is layered")

func _test_aim_spread() -> void:
	# Precision weapons land exactly on the crosshair while aiming.
	for weapon_id in ["sniper", "laser", "bow", "bazooka", "railgun"]:
		var weapon := WeaponData.weapon(
			WeaponData.weapon_index_for_id(weapon_id))
		check_near(WeaponData.effective_spread_deg(weapon, true), 0.0,
			"aimed %s has zero spread" % weapon_id)
	# Hip fire keeps the listed spread for the same weapons.
	var laser := WeaponData.weapon(WeaponData.weapon_index_for_id("laser"))
	check(WeaponData.effective_spread_deg(laser, false) > 0.0,
		"hip fire laser keeps its spread")
	var bazooka := WeaponData.weapon(
		WeaponData.weapon_index_for_id("bazooka"))
	check(WeaponData.effective_spread_deg(bazooka, false) > 0.0,
		"hip fire bazooka keeps its spread")
	# Shotgun pellets and the homing rocket keep spread while aiming.
	var shotgun := WeaponData.weapon(
		WeaponData.weapon_index_for_id("shotgun"))
	check_near(WeaponData.effective_spread_deg(shotgun, true),
		float(shotgun["spread_deg"]),
		"aimed shotgun keeps its pellet cone")
	var rocket := WeaponData.weapon(WeaponData.weapon_index_for_id("rocket"))
	check_near(WeaponData.effective_spread_deg(rocket, true),
		float(rocket["spread_deg"]),
		"aimed rocket keeps its launch wobble")
	check(WeaponData.effective_spread_deg({}, true) == 0.0,
		"missing weapon data spreads nothing")


func _test_heavy_weapons() -> void:
	for weapon_id in ["minigun", "grenade", "railgun", "cryo"]:
		var index := WeaponData.weapon_index_for_id(weapon_id)
		check(index >= 7, "%s appended after old save indexes" % weapon_id)
		check(not WeaponData.is_starter(weapon_id), "%s starts locked" % weapon_id)
		check(String(WeaponData.weapon(index).get("short_name", "")).length() <= 8,
			"%s radial label stays short" % weapon_id)
		check(WeaponData.sustained_dps(index) > 35.0,
			"%s sustained damage is worth a slot" % weapon_id)
	check(not WeaponData.minigun_ready(0.2), "minigun cannot fire before spin up")
	check(WeaponData.minigun_ready(WeaponData.MINIGUN_SPIN_TIME),
		"minigun fires after spin up")
	check(WeaponData.charge_multiplier("railgun", 0.0) < 0.7,
		"railgun tap shot is weak")
	check(WeaponData.charge_multiplier("railgun", 1.0) > 1.3,
		"railgun full charge pays off")
	check(WeaponData.chill_speed_multiplier(5) < 0.82,
		"full chill slows the monster")
	check(WeaponData.brittle_damage_multiplier(5) > 1.14,
		"full chill makes parts brittle")
	check(DestructionCalculator.collateral_damage("grenade", 0.0, 6.5) > 0.2,
		"grenade splash can hurt the city")
	check(DestructionCalculator.collateral_damage("cryo", 0.0, 1.4) < 0.02,
		"cryo collateral stays tiny")
	check(MonsterCombatRules.weapon_wound_multiplier("cryo", "leg_left") > 1.1,
		"cryo hunts legs")
	check(MonsterCombatRules.weapon_wound_multiplier("railgun", "eye") > 1.2,
		"railgun hunts weak points")
	var first_choices := GameStateRules.reward_choices("unlock_choice_1",
		["bazooka", "laser", "sword"])
	check("unlock_minigun" in first_choices and "unlock_grenade" in first_choices,
		"first reward offers new heavy weapons")
	var second_choices := GameStateRules.reward_choices("unlock_choice_2",
		["bazooka", "laser", "sword", "minigun"])
	check("unlock_railgun" in second_choices and "unlock_cryo" in second_choices,
		"second unlock offers railgun and cryo")
	var build_choices := GameStateRules.reward_choices("build_choice_1",
		["bazooka", "laser", "sword", "minigun", "grenade", "railgun"])
	check("unlock_cryo" in build_choices,
		"skipped heavy weapon returns in a build choice")
	check(MonsterCombatRules.adaptation_target({"minigun": 1600.0}) == "minigun",
		"monster can adapt to a new heavy weapon")


func _test_weapon_four_layers() -> void:
	for i in WeaponData.weapon_count():
		var weapon_id := String(WeaponData.weapon(i)["id"])
		var fx := WeaponData.weapon_fx(weapon_id)
		check((fx["visual"] as Array).size() >= 8 and (fx["audio"] as Array).size() >= 4, weapon_id + " visual and audio layers")
		var feel := WeaponData.weapon_feel(weapon_id)
		check(feel.has("holder_recoil") and feel.has("camera_kick"), weapon_id + " has recoil feel")
